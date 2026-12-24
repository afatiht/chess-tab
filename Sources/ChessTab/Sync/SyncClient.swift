import AppKit
import ChessPlay
import Foundation
import Network
import Observation

/// Canlı senkron: anahtarı saklar, röleye bağlı kalır, `SyncSession`ın yükünü şifreleyip taşır.
/// Kullanıcı anahtar oluşturmadıkça ya da girmedikçe hiçbir bağlantı kurulmaz.
@MainActor @Observable final class SyncClient {
    enum Status: Equatable {
        case off, connecting, online, offline
        /// Odadaki yük okunamadı. Üstüne yazmamak için bağlantı kesilir ve kullanıcı isteyene dek denenmez.
        case halted(String)
    }

    private(set) var status: Status = .off
    /// Bu Mac dahil, o an bağlı olanlar
    private(set) var deviceCount = 0
    private(set) var key: SyncKey?
    /// Çevrimdışı kalmanın bilinen nedeni
    private(set) var reason: String?
    private var session: SyncSession?

    var isEnabled: Bool { key != nil }
    var conflict: SyncConflict? { session?.conflict }
    var problem: String? {
        if case .halted(let message) = status { return message }
        return session?.problem ?? reason
    }
    /// Buradaki her şey diğer Mac'lerin alabileceği yerde
    var isSettled: Bool { status == .online && session?.isSettled == true }

    @ObservationIgnored private let store: GameStore
    @ObservationIgnored private let keyFile: SyncKeyFile
    @ObservationIgnored private let server: URL
    /// Röle, uykudan kalan eski bağlantımızı bununla tanır ve ikinci Mac sanmaz. Her açılışta rastgeledir.
    @ObservationIgnored private let connection = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    @ObservationIgnored private var crypto: SyncCrypto?
    @ObservationIgnored private var socket: SyncSocket?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var put: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var recentPuts: [Date] = []
    @ObservationIgnored private var isPaused = false
    @ObservationIgnored private var path: NWPathMonitor?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    nonisolated static let defaultServer = URL(string: "wss://chesstab-sync.afatiht.workers.dev/v1/rooms/")!

    init(store: GameStore, directory: URL? = nil, server: URL = SyncClient.defaultServer) {
        self.store = store
        self.server = server
        keyFile = SyncKeyFile(directory: directory)
    }

    // MARK: Aç / kapat

    /// Açılışta: kayıtlı anahtar varsa bağlanır.
    func start() {
        guard key == nil, let saved = keyFile.load() else { return }
        open(saved, sharing: false)
    }

    func enable(_ key: SyncKey) throws {
        try keyFile.save(key)
        close()
        open(key, sharing: true)
    }

    func disable() throws {
        try keyFile.delete()
        close()
    }

    private func open(_ key: SyncKey, sharing: Bool) {
        self.key = key
        crypto = SyncCrypto(key: key)
        session = makeSession(sharing: sharing)
        watchEnvironment()
        connect()
    }

    private func makeSession(sharing: Bool) -> SyncSession {
        let session = SyncSession(store: store, sharing: sharing)
        session.needsPut = { [weak self] in self?.schedulePut() }
        return session
    }

    private func close() {
        path?.cancel()
        path = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        dropConnection()
        session?.end()
        session = nil
        crypto = nil
        key = nil
        status = .off
        reason = nil
        failures = 0
    }

    // MARK: Kullanıcı kararları

    func resolve(keepingLocal: Bool) { session?.resolve(keepingLocal: keepingLocal) }

    func retryNow() {
        guard isEnabled else { return }
        failures = 0
        dropConnection()
        connect()
    }

    /// Deneme amaçlı: ağ kesintisi taklidi.
    func setPaused(_ paused: Bool) {
        isPaused = paused
        dropConnection()
        if paused { status = .offline } else { connect() }
    }

    // MARK: Bağlantı

    private func connect() {
        guard let crypto, socket == nil, !isPaused else { return }
        retry?.cancel()
        retry = nil
        status = .connecting
        let url = server.appendingPathComponent(crypto.room).appending(queryItems: [URLQueryItem(name: "id", value: connection)])
        socket = SyncSocket(url: url) { [weak self] event in self?.handle(event) }
    }

    private func dropConnection() {
        retry?.cancel()
        retry = nil
        put?.cancel()
        put = nil
        socket?.close()
        socket = nil
        deviceCount = 0
        session?.disconnected()
    }

    private func handle(_ event: SyncSocket.Event) {
        switch event {
        case .closed(let code):
            dropConnection()
            reason = code == 409 ? "Aynı anda en çok 8 Mac bağlanabilir." : nil
            if code == 429 { failures = max(failures, 5) }
            status = .offline
            scheduleRetry()
        case .text(let text):
            guard let message = SyncMessage(text: text) else { return }
            switch message {
            case .state(let rev, let blob): receive(rev: rev, blob: blob, rejectingPut: false)
            case .conflict(let rev, let blob): receive(rev: rev, blob: blob, rejectingPut: true)
            case .ack(let rev): session?.acknowledged(rev: rev)
            case .peers(let count): deviceCount = count
            case .pong: break
            }
        }
    }

    private func receive(rev: Int, blob: Data?, rejectingPut: Bool) {
        guard let crypto, let session else { return }
        do {
            let payload = try blob.map { try SyncPayload(data: crypto.open($0)) }
            failures = 0
            reason = nil
            status = .online
            session.received(rev: rev, payload: payload, rejectingPut: rejectingPut)
        } catch SyncPayload.ReadError.needsUpdate {
            halt("Diğer Mac’te daha yeni bir ChessTab var. Buradakini de güncelle.")
        } catch {
            halt("Ortak kayıt bu anahtarla okunamadı. Üstüne yazılmadı.")
        }
    }

    private func halt(_ message: String) {
        dropConnection()
        status = .halted(message)
    }

    /// 1, 2, 4… en çok 60 saniye; herkes aynı anda dönmesin diye dağıtılır.
    private func scheduleRetry() {
        let delay = min(60, pow(2, Double(min(failures, 6)))) * Double.random(in: 0.5...1)
        failures += 1
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.connect()
        }
    }

    private func watchEnvironment() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let isReachable = path.status == .satisfied
            Task { @MainActor [weak self] in self?.networkChanged(isReachable: isReachable) }
        }
        monitor.start(queue: DispatchQueue(label: "ChessTab.senkron.ag"))
        path = monitor
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.wokeUp() }
        }
    }

    private var isHalted: Bool {
        if case .halted = status { return true }
        return false
    }

    private func networkChanged(isReachable: Bool) {
        guard isEnabled, !isHalted, !isPaused else { return }
        if isReachable {
            guard socket == nil else { return }
            failures = 0
            connect()
        } else {
            dropConnection()
            status = .offline
            scheduleRetry()
        }
    }

    /// Uyku boyunca soket ölmüştür ama bunu geç fark eder.
    private func wokeUp() {
        guard isEnabled, !isHalted, !isPaused else { return }
        retryNow()
    }

    // MARK: Gönderme

    /// Arka arkaya değişiklikler tek yazmada birleşir. Uzun süren yoğunlukta rölenin sınırının altında kalınır.
    private func schedulePut() {
        guard put == nil else { return }
        recentPuts.removeAll { $0.timeIntervalSinceNow < -10 }
        let delay = recentPuts.count >= 15 ? 700 : 150
        put = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled, let self else { return }
            self.put = nil
            self.flush()
        }
    }

    private func flush() {
        guard let socket, let crypto, let (base, payload) = session?.takePut() else { return }
        do {
            let blob = try crypto.seal(payload.encoded())
            recentPuts.append(Date())
            socket.send(SyncMessage.put(base: base, blob: blob))
        } catch {
            halt("Oyun şifrelenemedi, gönderilmedi.")
        }
    }

    // MARK: Ekran görüntüsü

    /// Yalnız `Snapshot` için: ağa hiç dokunmadan açık durumu, `room` verilirse çakışmayı gösterir.
    func showcase(key: SyncKey, deviceCount: Int, room: SyncPayload?) {
        close()
        self.key = key
        let session = makeSession(sharing: true)
        self.session = session
        session.needsPut = nil
        session.received(rev: room == nil ? 0 : 1, payload: room)
        self.deviceCount = deviceCount
        status = .online
    }
}
