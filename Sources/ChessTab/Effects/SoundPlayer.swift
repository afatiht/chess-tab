import AVFoundation
import ChessPlay
import CoreAudio
import Foundation
import Observation

/// Oyun olaylarını sese çevirir. Ana iş parçacığında yalnızca istek kuyruğa atılır;
/// sentez, motor kurulumu ve çalma `AudioRig` kuyruğunda yapılır.
@MainActor final class SoundPlayer {
    private let settings: AppSettings
    private let rig = AudioRig()

    init(settings: AppSettings) {
        self.settings = settings
        trackVolume()
        if settings.soundOn { rig.prepare() }
    }

    func play(_ event: GameEvent) {
        guard settings.soundOn, settings.volume > 0.001 else { return }
        rig.play(event)
    }

    /// Ses ayarı değiştiğinde çalmakta olan ses de anında uyar.
    private func trackVolume() {
        let level = withObservationTracking {
            settings.soundOn ? settings.volume : 0
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.trackVolume() }
        }
        // Kulağa doğrusal gelsin diye hafif eğri
        rig.setGain(Float(pow(min(max(level, 0), 1), 1.5)))
    }
}

/// Bütün değişken durum yalnızca `queue` üzerinde okunup yazılır.
private final class AudioRig: @unchecked Sendable {
    private struct Session {
        let engine: AVAudioEngine
        let players: [AVAudioPlayerNode]
        let observer: NSObjectProtocol
    }

    private static let voiceCount = 6
    private static let idleSeconds = 12.0
    /// Motor geç açılırsa (uykudan dönüş vb.) bayatlamış sesler çalınmaz.
    private static let staleSeconds = 0.6

    private let queue = DispatchQueue(label: "ChessTab.ses", qos: .userInitiated)
    private let format = AVAudioFormat(standardFormatWithSampleRate: SoundSynth.sampleRate, channels: 2)
    private var clips: [GameEvent: [AVAudioPCMBuffer]] = [:]
    private var lastVariant: [GameEvent: Int] = [:]
    private var session: Session?
    private var nextVoice = 0
    private var gain: Float = 0
    private var idleTimer: DispatchWorkItem?

    /// Sesleri sık kullanılandan başlayarak önceden hazırlar; her biri ayrı iş olduğundan araya çalma girebilir.
    func prepare() {
        let order: [GameEvent] = [
            .move, .capture, .check, .castle, .started, .illegal, .hint, .undo,
            .promotion, .win, .loss, .draw, .puzzleSolved, .puzzleFailed,
        ]
        for event in order {
            queue.async(qos: .utility) { _ = self.buffers(for: event) }
        }
    }

    func setGain(_ value: Float) {
        queue.async {
            self.gain = value
            self.session?.engine.mainMixerNode.outputVolume = value
        }
    }

    func play(_ event: GameEvent) {
        let asked = DispatchTime.now()
        queue.async {
            let variants = self.buffers(for: event)
            guard !variants.isEmpty, let session = self.openSession() else { return }
            let waited = Double(DispatchTime.now().uptimeNanoseconds - asked.uptimeNanoseconds) / 1e9
            guard waited < Self.staleSeconds else { return self.scheduleIdle(after: 0) }

            let index = self.pickVariant(for: event, count: variants.count)
            let buffer = variants[index]
            let player = session.players[self.nextVoice]
            self.nextVoice = (self.nextVoice + 1) % session.players.count
            player.volume = Float.random(in: 0.9...1)
            player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
            // Çalışmayan motorda play() istisna fırlatır.
            guard session.engine.isRunning else { return self.closeSession() }
            player.play()
            self.scheduleIdle(after: Double(buffer.frameLength) / SoundSynth.sampleRate)
        }
    }

    // MARK: Yalnızca kuyrukta

    /// Aynı çeşit art arda gelmez.
    private func pickVariant(for event: GameEvent, count: Int) -> Int {
        guard count > 1 else { return 0 }
        var index = Int.random(in: 0..<count)
        if index == lastVariant[event] { index = (index + 1) % count }
        lastVariant[event] = index
        return index
    }

    private func buffers(for event: GameEvent) -> [AVAudioPCMBuffer] {
        if let ready = clips[event] { return ready }
        let made = (0..<SoundSynth.variantCount(for: event)).compactMap { variant in
            makeBuffer(SoundSynth.render(event, variant: variant))
        }
        clips[event] = made
        return made
    }

    private func makeBuffer(_ clip: SoundSynth.Clip) -> AVAudioPCMBuffer? {
        let count = clip.left.count
        guard let format, count > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let channels = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        for index in 0..<count {
            channels[0][index] = clip.left[index]
            channels[1][index] = clip.right[index]
        }
        return buffer
    }

    private func openSession() -> Session? {
        if let session {
            if session.engine.isRunning { return session }
            closeSession()
        }
        // Çıkış aygıtı yokken motorun karıştırıcısına dokunmak bile istisna fırlatabilir.
        guard let format, Self.hasOutputDevice() else { return nil }
        let engine = AVAudioEngine()
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        guard hardware.sampleRate > 0, hardware.channelCount > 0 else { return nil }

        let players = (0..<Self.voiceCount).map { _ in AVAudioPlayerNode() }
        for player in players {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
        engine.mainMixerNode.outputVolume = gain
        engine.prepare()
        do { try engine.start() } catch { return nil }

        // Kulaklık takılınca/çıkınca motor durur: oturum atılır, sıradaki ses yeni aygıtta kurulur.
        // Motor bildirim içinde serbest bırakılamaz; bu yüzden iş kuyruğa ertelenir.
        let observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] note in
            guard let self, let changed = note.object as? AVAudioEngine else { return }
            let identity = ObjectIdentifier(changed)
            self.queue.async {
                guard let current = self.session, ObjectIdentifier(current.engine) == identity else { return }
                self.closeSession()
            }
        }
        let opened = Session(engine: engine, players: players, observer: observer)
        session = opened
        return opened
    }

    private func closeSession() {
        idleTimer?.cancel()
        idleTimer = nil
        guard let session else { return }
        self.session = nil
        NotificationCenter.default.removeObserver(session.observer)
        session.players.forEach { $0.stop() }
        session.engine.stop()
    }

    /// Sessizlik uzayınca ses donanımı bırakılır; menü çubuğunda bekleyen uygulama güç harcamaz.
    private func scheduleIdle(after length: Double) {
        idleTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.closeSession() }
        idleTimer = work
        queue.asyncAfter(deadline: .now() + length + Self.idleSeconds, execute: work)
    }

    private static func hasOutputDevice() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device
        )
        return status == noErr && device != AudioObjectID(kAudioObjectUnknown)
    }
}
