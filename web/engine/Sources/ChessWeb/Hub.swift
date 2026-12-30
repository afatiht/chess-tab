import CHost
import ChessPlay
import FoundationEssentials

/// Tek bir masanın odaya bağlantısı
@MainActor final class Table {
    let session: DuelSession
    private(set) var isOnline = false
    private var room: Room!

    init(session: DuelSession) {
        self.session = session
        room = Room(secret: session.code.bytes, salt: "ChessTab arkadaş v1", putDelay: 60) { [weak self] in self?.handle($0) }
        session.needsPut = { [weak room, weak session] in
            room?.schedulePut {
                guard let (base, state) = session?.takePut(), let data = try? state.encoded() else { return nil }
                return (base, data)
            }
        }
    }

    func connect() { if session.problem == nil { room.open() } }

    func disconnect() {
        room.close()
        isOnline = false
        session.disconnected()
    }

    func reconnect() {
        room.forgetFailures()
        disconnect()
        connect()
    }

    private func handle(_ event: Room.Event) {
        switch event {
        case .closed:
            isOnline = false
            session.disconnected()
        case .ack(let rev): session.acknowledged(rev: rev)
        case .peers(let count): session.peers(count)
        case .unreadable: session.halt("Masanın kaydı okunamadı.")
        case .state(let rev, let data, let isRejection):
            do {
                let state = try data.map(DuelState.init(data:))
                isOnline = true
                session.received(rev: rev, payload: state, rejectingPut: isRejection)
            } catch DuelState.ReadError.needsUpdate {
                session.halt("Rakibinde daha yeni bir ChessTab var. Bu sayfayı kapatıp yeniden aç.")
            } catch {
                session.halt("Masanın kaydı okunamadı.")
            }
        }
        if session.problem != nil { disconnect() }
    }
}

/// Mac'teki `DuelHub`ın web karşılığı: takma ad, masalar ve tanımadık rakip arama.
@MainActor final class Hub {
    struct Refusal: LocalizedError {
        let errorDescription: String?
        static let ownInvitation = Refusal(errorDescription: "Bu senin davetin. Kodu arkadaşın girmeli.")
        static let tooMany = Refusal(errorDescription: "En çok \(maxTables) masan olabilir. Önce birinden kalk.")
    }
    nonisolated static let maxTables = 16

    private(set) var nick: String
    private(set) var isSearching = false
    private(set) var searchProblem: String?
    private(set) var saveProblem: String?
    /// Rakip bulundu: sayfa masasını açsın. Her eşleşmede değişir.
    private(set) var matched: String?
    private var all: [Table] = []
    private var news: (id: String, text: String)?
    private var search: Task<Void, Never>?
    private var isInLobby = false
    private var lobby: Int32 = 0
    private let settings: AppSettings
    private let file = FriendFile()
    private let onEvent: (GameEvent) -> Void

    init(settings: AppSettings, onEvent: @escaping (GameEvent) -> Void) {
        self.settings = settings
        self.onEvent = onEvent
        let book = file.load()
        nick = book.nick
        for record in book.tables {
            guard let session = DuelSession(record: record, settings: settings), !session.isDone else { continue }
            if session.kind == .stranger {
                // Dağılmış yabancı masaları birikmesin.
                if session.isRivalGone || (session.isWaitingForRival && session.problem != nil) { continue }
                // Rakip gelmeden kapanmıştık. Kalktığımız bildirilir ki geç gelen boş masada beklemesin.
                if session.isWaitingForRival, !session.hasLeft { session.leave() }
            }
            add(session)
        }
        save()
    }

    func start() { all.forEach { $0.connect() } }

    /// Kalkılan masalar, haberi karşıya ulaşana dek arkada bekler.
    var tables: [Table] {
        all.filter { !$0.session.hasLeft }.sorted {
            let (a, b) = ($0.session, $1.session)
            return a.isMyTurn != b.isMyTurn ? a.isMyTurn : a.touchedAt > b.touchedAt
        }
    }
    func table(_ id: String?) -> Table? { all.first { $0.session.id == id && !$0.session.hasLeft } }
    var headline: (id: String, text: String)? {
        guard let news, table(news.id)?.session.hasNews == true else { return nil }
        return news
    }

    // MARK: Takma ad

    func rerollNick() { rename(Nickname.random(differentFrom: nick)) }

    func setNick(_ text: String) -> Bool {
        guard let name = Nickname.clean(text) else { return false }
        rename(name)
        return true
    }

    private func rename(_ name: String) {
        nick = name
        tables.forEach { $0.session.rename(name) }
        save()
    }

    // MARK: Masalar

    func invite() throws -> String { try open(FriendCode(), kind: .friend) }

    func join(_ text: String) throws -> String {
        let code = try FriendCode(parsing: text)
        if let table = tables.first(where: { $0.session.code == code }) {
            guard table.session.isGuest || !table.session.isWaitingForRival else { throw Refusal.ownInvitation }
            return table.session.id
        }
        return try open(code, kind: .friend, isGuest: true)
    }

    private func open(_ code: FriendCode, kind: DuelKind, isGuest: Bool = false) throws -> String {
        guard tables.count < Self.maxTables else { throw Refusal.tooMany }
        let table = add(DuelSession(code: code, kind: kind, nick: nick, isGuest: isGuest, settings: settings))
        save()
        table.connect()
        return table.session.id
    }

    @discardableResult private func add(_ session: DuelSession) -> Table {
        let table = Table(session: session)
        session.onChange = { [weak self, weak table] in
            guard let self, let table else { return }
            self.save()
            // Oturum hâlâ iletiyi işliyor; silme bir tur sonra.
            if table.session.isDone { Task { self.delete(table) } }
        }
        session.onNews = { [weak self, id = session.id] text in self?.news = (id, text) }
        session.store.onEvent = onEvent
        all.append(table)
        return table
    }

    /// Masadan kalkar. Süren oyun terk edilmiş sayılır.
    func leave(_ id: String?) {
        guard let table = table(id) else { return }
        if table.session.problem != nil || table.session.isRivalGone { delete(table) } else { table.session.leave() }
    }

    private func delete(_ table: Table) {
        table.disconnect()
        all.removeAll { $0 === table }
        save()
    }

    private func save() {
        do {
            try file.save(FriendBook(nick: nick, tables: all.map(\.session.record)))
            saveProblem = nil
        } catch {
            saveProblem = "Masaların kaydedilemedi: tarayıcının deposu dolu ya da kapalı."
        }
    }

    /// Ekrandaki masa; diğerlerinin haberleri birikir.
    func watch(_ id: String?) { for table in all { table.session.isWatched = table.session.id == id } }

    // MARK: Rakip bul

    func startSearch() {
        guard !isSearching else { return }
        guard tables.count < Self.maxTables else { searchProblem = Refusal.tooMany.errorDescription; return }
        isSearching = true
        searchProblem = nil
        let end = Date(timeIntervalSinceNow: 300)
        enterLobby(isNew: true)
        search = Task { [weak self] in
            while !Task.isCancelled, let self, self.isSearching {
                if Date() > end {
                    self.stopSearch()
                    self.searchProblem = "Şu an salonda bekleyen başka kimse yok. Biraz sonra yeniden dene ya da bir arkadaşını çağır."
                    return
                }
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled, !self.isInLobby, self.isSearching { self.enterLobby(isNew: false) }
            }
        }
    }

    func stopSearch() {
        search?.cancel()
        search = nil
        if isInLobby { host_lobby_close(lobby) }
        isInLobby = false
        isSearching = false
        searchProblem = nil
    }

    private func enterLobby(isNew: Bool) {
        lobby += 1
        isInLobby = true
        host_lobby_open(lobby, isNew ? 1 : 0)
    }

    /// `secret` nil: salonla bağlantı koptu.
    func lobbyAnswered(_ id: Int32, secret: String?) {
        guard id == lobby, isInLobby else { return }
        isInLobby = false
        guard let code = secret.flatMap(FriendCode.init(hex:)) else { return }
        stopSearch()
        do {
            let id = try open(code, kind: .stranger)
            matched = id
            Task { [weak self] in
                for _ in 0..<20 {
                    try? await Task.sleep(for: .seconds(1))
                    guard let session = self?.table(id)?.session else { return }
                    if session.problem != nil { break }
                    if !session.isWaitingForRival { return }
                }
                // Karşı taraf bu arada vazgeçmiş. Kalktığımız bildirilir; geç gelirse masanın kapandığını görür.
                self?.leave(id)
                self?.startSearch()
            }
        } catch {
            searchProblem = (error as? LocalizedError)?.errorDescription
        }
    }

    // MARK: Ağ

    func networkChanged(isReachable: Bool) { all.forEach { isReachable ? $0.connect() : $0.disconnect() } }
    func wokeUp() { all.forEach { $0.reconnect() } }
}
