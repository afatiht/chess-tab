import ChessPlay
import FoundationEssentials

/// Mac'teki `SyncClient`ın web karşılığı: anahtarı saklar, `SyncSession`ın yükünü odaya taşır.
@MainActor final class Sync {
    enum Status: String { case off, connecting, online, offline, halted }

    private(set) var status = Status.off
    private(set) var deviceCount = 0
    private(set) var key: SyncKey?
    private var haltReason: String?
    private var session: SyncSession?
    private var room: Room?
    private let store: GameStore
    private let keyFile = SyncKeyFile()

    var conflict: SyncConflict? { session?.conflict }
    var problem: String? { haltReason ?? session?.problem }

    init(store: GameStore) { self.store = store }

    /// Açılışta: kayıtlı anahtar varsa bağlanır.
    func start() { if key == nil, let saved = keyFile.load() { open(saved, sharing: false) } }

    func enable(_ key: SyncKey) throws {
        try keyFile.save(key)
        close()
        open(key, sharing: true)
    }

    func disable() throws {
        try keyFile.delete()
        close()
    }

    func resolve(keepingLocal: Bool) { session?.resolve(keepingLocal: keepingLocal) }

    func reconnect() {
        guard let room else { return }
        drop()
        haltReason = nil
        room.forgetFailures()
        connect()
    }

    /// `isReachable`: tarayıcı ağın geldiğini ya da gittiğini bildirdi.
    func networkChanged(isReachable: Bool) {
        guard key != nil, status != .halted else { return }
        if isReachable {
            if room?.isOpen != true { reconnect() }
        } else {
            drop()
            status = .offline
        }
    }

    func wokeUp() { if status != .halted { reconnect() } }

    private func open(_ key: SyncKey, sharing: Bool) {
        self.key = key
        let session = SyncSession(store: store, sharing: sharing)
        self.session = session
        let room = Room(secret: key.bytes, salt: "ChessTab senkron v1", putDelay: 150) { [weak self] in self?.handle($0) }
        self.room = room
        session.needsPut = { [weak room, weak session] in
            room?.schedulePut {
                guard let (base, payload) = session?.takePut(), let data = try? payload.encoded() else { return nil }
                return (base, data)
            }
        }
        connect()
    }

    private func connect() {
        status = .connecting
        room?.open()
    }

    private func drop() {
        room?.close()
        deviceCount = 0
        session?.disconnected()
    }

    private func close() {
        drop()
        session?.end()
        session = nil
        room = nil
        key = nil
        haltReason = nil
        status = .off
    }

    private func handle(_ event: Room.Event) {
        switch event {
        case .closed:
            deviceCount = 0
            session?.disconnected()
            status = .offline
        case .ack(let rev): session?.acknowledged(rev: rev)
        case .peers(let count): deviceCount = count
        case .unreadable: halt("Ortak kayıt bu anahtarla okunamadı. Üstüne yazılmadı.")
        case .state(let rev, let data, let isRejection):
            do {
                let payload = try data.map(SyncPayload.init(data:))
                status = .online
                session?.received(rev: rev, payload: payload, rejectingPut: isRejection)
            } catch SyncPayload.ReadError.needsUpdate {
                halt("Diğer cihazında daha yeni bir ChessTab var. Bu sayfayı kapatıp yeniden aç.")
            } catch {
                halt("Ortak kayıt bu anahtarla okunamadı. Üstüne yazılmadı.")
            }
        }
    }

    /// Okunamayan yükün üstüne yazmamak için kullanıcı isteyene dek denenmez.
    private func halt(_ message: String) {
        drop()
        haltReason = message
        status = .halted
    }
}
