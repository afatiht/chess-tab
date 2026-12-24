import ChessPlay
import Foundation
import Observation

/// Tek bir masanın röleye bağlantısı: `DuelSession`ın hallerini şifreleyip taşır.
@MainActor @Observable final class DuelLink: Identifiable {
    enum Status { case connecting, online, offline }

    nonisolated let id: String
    let session: DuelSession
    private(set) var status: Status = .offline

    @ObservationIgnored private let crypto: SyncCrypto
    @ObservationIgnored private let server: URL?
    @ObservationIgnored private var socket: SyncSocket?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var put: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var recentPuts: [Date] = []
    @ObservationIgnored private var isPaused = false
    /// Röle, uykudan ya da ağ değişiminden kalan eski bağlantımızı bununla tanıyıp kapatır; onu rakip sanmayız.
    /// Her açılışta ve her masada rastgeledir.
    @ObservationIgnored private let connection = UUID().uuidString.replacingOccurrences(of: "-", with: "")

    /// `server` nil: ağa hiç dokunmaz (ekran görüntüleri).
    init(session: DuelSession, server: URL?) {
        id = session.id
        self.session = session
        self.server = server
        crypto = SyncCrypto(code: session.code)
        session.needsPut = { [weak self] in self?.schedulePut() }
    }

    func connect() {
        guard let server, socket == nil, !isPaused, session.problem == nil else { return }
        retry?.cancel()
        retry = nil
        status = .connecting
        let url = server.appendingPathComponent("rooms").appendingPathComponent(crypto.room)
            .appending(queryItems: [URLQueryItem(name: "id", value: connection)])
        socket = SyncSocket(url: url) { [weak self] event in self?.handle(event) }
    }

    func disconnect() {
        retry?.cancel()
        retry = nil
        put?.cancel()
        put = nil
        socket?.close()
        socket = nil
        status = .offline
        session.disconnected()
    }

    func reconnect() {
        failures = 0
        disconnect()
        connect()
    }

    /// Deneme amaçlı: ağ kesintisi taklidi.
    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused { disconnect() } else { reconnect() }
    }

    private func handle(_ event: SyncSocket.Event) {
        switch event {
        case .closed(let code):
            disconnect()
            if code == 429 { failures = max(failures, 5) }
            scheduleRetry()
        case .text(let text):
            guard let message = SyncMessage(text: text) else { return }
            switch message {
            case .state(let rev, let blob): receive(rev: rev, blob: blob, rejectingPut: false)
            case .conflict(let rev, let blob): receive(rev: rev, blob: blob, rejectingPut: true)
            case .ack(let rev): session.acknowledged(rev: rev)
            case .peers(let count): session.peers(count)
            case .pong: break
            }
        }
    }

    private func receive(rev: Int, blob: Data?, rejectingPut: Bool) {
        do {
            let payload = try blob.map { try DuelState(data: crypto.open($0)) }
            failures = 0
            status = .online
            session.received(rev: rev, payload: payload, rejectingPut: rejectingPut)
        } catch DuelState.ReadError.needsUpdate {
            session.halt("Rakibinde daha yeni bir ChessTab var. Buradakini güncelleyip yeniden aç.")
        } catch {
            session.halt("Masanın kaydı okunamadı.")
        }
        if session.problem != nil { disconnect() }
    }

    private func scheduleRetry() {
        let delay = min(60, pow(2, Double(min(failures, 6)))) * Double.random(in: 0.5...1)
        failures += 1
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.connect()
        }
    }

    /// Arka arkaya eylemler tek yazmada birleşir; rölenin hız sınırının altında kalınır.
    private func schedulePut() {
        guard put == nil else { return }
        recentPuts.removeAll { $0.timeIntervalSinceNow < -10 }
        let delay = recentPuts.count >= 15 ? 700 : 60
        put = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled, let self else { return }
            self.put = nil
            self.flush()
        }
    }

    private func flush() {
        guard let socket, let (base, state) = session.takePut() else { return }
        do {
            let blob = try crypto.seal(state.encoded())
            recentPuts.append(Date())
            socket.send(SyncMessage.put(base: base, blob: blob))
        } catch {
            session.halt("Hamle şifrelenemedi, gönderilmedi.")
            disconnect()
        }
    }

    /// Yalnız `Snapshot` için.
    func showcase() { status = .online; session.peers(2) }
}
