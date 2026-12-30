import CHost
import ChessPlay
import FoundationEssentials

/// Röledeki bir odaya bağlantı: koptukça yeniden kurar, arka arkaya yazmaları birleştirir.
/// Soketi ve uçtan uca şifrelemeyi sayfa yürütür; buraya çözülmüş içerik gelir.
@MainActor final class Room {
    enum Event {
        /// `data` nil: oda boş
        case state(rev: Int, data: Data?, isRejection: Bool)
        case unreadable, ack(rev: Int), peers(Int)
        /// Bağlantı koptu; yeniden denenecek.
        case closed
    }

    private static var rooms: [Int32: Room] = [:]
    private static var last: Int32 = 0
    static func handle(_ id: Int32, _ event: Event) { rooms[id]?.handle(event) }

    private let id: Int32
    private let secret: [UInt8]
    private let salt: String
    private let putDelay: Int
    private let onEvent: (Event) -> Void
    private var retry: Task<Void, Never>?
    private var put: Task<Void, Never>?
    private var recentPuts: [Date] = []
    private var failures = 0
    private(set) var isOpen = false

    init(secret: [UInt8], salt: String, putDelay: Int, onEvent: @escaping (Event) -> Void) {
        Self.last += 1
        id = Self.last
        self.secret = secret
        self.salt = salt
        self.putDelay = putDelay
        self.onEvent = onEvent
    }

    func open() {
        retry?.cancel()
        retry = nil
        guard !isOpen else { return }
        isOpen = true
        Self.rooms[id] = self
        secret.withUnsafeBufferPointer { bytes in
            salt.withBytes { host_room_open(id, bytes.baseAddress, Int32(bytes.count), $0, $1) }
        }
    }

    /// Haber vermeden kapatır.
    func close() {
        retry?.cancel()
        retry = nil
        put?.cancel()
        put = nil
        Self.rooms[id] = nil
        if isOpen { host_room_close(id) }
        isOpen = false
    }

    func forgetFailures() { failures = 0 }

    private func handle(_ event: Event) {
        switch event {
        case .closed:
            close()
            onEvent(.closed)
            scheduleRetry()
        case .state:
            failures = 0
            onEvent(event)
        default: onEvent(event)
        }
    }

    /// 1, 2, 4… en çok 60 saniye; herkes aynı anda dönmesin diye dağıtılır.
    private func scheduleRetry() {
        let delay = min(60, Double(1 << min(failures, 6))) * Double.random(in: 0.5...1)
        failures += 1
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            if !Task.isCancelled { self?.open() }
        }
    }

    /// Arka arkaya değişiklikler tek yazmada birleşir; rölenin hız sınırının altında kalınır.
    func schedulePut(_ take: @escaping () -> (base: Int, data: Data)?) {
        guard put == nil else { return }
        recentPuts.removeAll { $0.timeIntervalSinceNow < -10 }
        let delay = recentPuts.count >= 15 ? 700 : putDelay
        put = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled, let self else { return }
            self.put = nil
            guard self.isOpen, let (base, data) = take() else { return }
            self.recentPuts.append(Date())
            Array(data).withUnsafeBufferPointer { host_room_put(self.id, Int32(base), $0.baseAddress, Int32($0.count)) }
        }
    }
}
