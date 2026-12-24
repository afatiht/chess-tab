import AppKit
import ChessPlay
import Foundation
import Network
import Observation

/// Gerçek rakipler: takma ad, masalar ve tanımadık rakip arama.
/// Masa açılmadıkça ve rakip aranmadıkça hiçbir bağlantı kurulmaz.
@MainActor @Observable final class DuelHub {
    enum Search: Equatable { case idle, searching, failed(String) }
    enum JoinError: LocalizedError {
        case ownInvitation, tooMany
        var errorDescription: String? {
            switch self {
            case .ownInvitation: return "Bu senin davetin. Kodu arkadaşın girmeli."
            case .tooMany: return "En çok \(DuelHub.maxTables) masan olabilir. Önce birinden kalk."
            }
        }
    }

    nonisolated static let maxTables = 16
    nonisolated static let defaultServer = URL(string: "wss://chesstab-sync.afatiht.workers.dev/v1/")!

    private(set) var nick: String
    private(set) var links: [DuelLink] = []
    private(set) var search: Search = .idle
    /// Masalar diske yazılamadı
    private(set) var saveProblem: String?
    private var news: (id: String, text: String)?

    /// Rakip bulundu: masası gösterilsin.
    @ObservationIgnored var onMatch: ((String) -> Void)?
    @ObservationIgnored var onEvent: ((GameEvent) -> Void)?

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let file: FriendFile
    @ObservationIgnored private let server: URL?
    @ObservationIgnored private let hall: String
    @ObservationIgnored private var lobby: SyncSocket?
    @ObservationIgnored private var lobbyTask: Task<Void, Never>?
    @ObservationIgnored private var searchEnd = Date.distantPast
    @ObservationIgnored private var guest = ""
    @ObservationIgnored private var path: NWPathMonitor?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    /// `hall`: denemeler gerçek oyuncularla eşleşmesin diye ayrı salon kullanır.
    init(settings: AppSettings, directory: URL? = nil, server: URL? = DuelHub.defaultServer, hall: String = "v1") {
        self.settings = settings
        self.server = server
        self.hall = hall
        file = FriendFile(directory: directory)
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

    /// Açılışta kayıtlı masalara bağlanır.
    func start() { links.forEach { $0.connect() } }

    // MARK: Görünen

    /// Kalkılan masalar, haberi karşıya ulaşana dek arkada bekler.
    var tables: [DuelLink] {
        links.filter { !$0.session.hasLeft }.sorted {
            let (a, b) = ($0.session, $1.session)
            return a.isMyTurn != b.isMyTurn ? a.isMyTurn : a.touchedAt > b.touchedAt
        }
    }
    func table(_ id: String) -> DuelLink? { links.first { $0.id == id && !$0.session.hasLeft } }
    /// Görülmemiş son haber
    var headline: (id: String, text: String)? {
        guard let news, table(news.id)?.session.hasNews == true else { return nil }
        return news
    }
    var hasNews: Bool { tables.contains { $0.session.hasNews } }
    var turnCount: Int { tables.filter { $0.session.isMyTurn }.count }

    // MARK: Takma ad

    func rerollNick() { rename(Nickname.random(differentFrom: nick)) }

    /// Yazı ad olamayacak kadar kısaysa false.
    @discardableResult func setNick(_ text: String) -> Bool {
        guard let name = Nickname.clean(text) else { return false }
        rename(name)
        return true
    }

    private func rename(_ name: String) {
        nick = name
        links.filter { !$0.session.hasLeft }.forEach { $0.session.rename(name) }
        save()
    }

    // MARK: Masalar

    /// Arkadaş için yeni masa ve davet kodu
    func invite() throws -> String { try open(FriendCode(), kind: .friend) }

    /// Arkadaştan gelen kod
    func join(_ text: String) throws -> String {
        let code = try FriendCode(parsing: text)
        if let link = links.first(where: { $0.session.code == code && !$0.session.hasLeft }) {
            guard link.session.isGuest || !link.session.isWaitingForRival else { throw JoinError.ownInvitation }
            return link.id
        }
        return try open(code, kind: .friend, isGuest: true)
    }

    private func open(_ code: FriendCode, kind: DuelKind, isGuest: Bool = false) throws -> String {
        guard tables.count < Self.maxTables else { throw JoinError.tooMany }
        let link = add(DuelSession(code: code, kind: kind, nick: nick, isGuest: isGuest, settings: settings))
        save()
        watchEnvironment()
        link.connect()
        return link.id
    }

    @discardableResult private func add(_ session: DuelSession) -> DuelLink {
        let link = DuelLink(session: session, server: server)
        session.onChange = { [weak self, weak link] in
            guard let self, let link else { return }
            self.save()
            if link.session.isDone {
                // Oturum hâlâ iletiyi işliyor; silme bir tur sonra.
                Task { @MainActor [weak self] in self?.delete(link) }
            }
        }
        session.onNews = { [weak self, id = session.id] text in self?.news = (id, text) }
        session.store.onEvent = { [weak self] event in self?.onEvent?(event) }
        links.append(link)
        if path == nil { watchEnvironment() }
        return link
    }

    /// Masadan kalkar. Süren oyun terk edilmiş sayılır.
    func leave(_ id: String) {
        guard let link = links.first(where: { $0.id == id }) else { return }
        if link.session.problem != nil || link.session.isRivalGone {
            delete(link)
        } else {
            link.session.leave()
        }
    }

    private func delete(_ link: DuelLink) {
        link.disconnect()
        links.removeAll { $0 === link }
        save()
    }

    private func save() {
        do {
            try file.save(FriendBook(nick: nick, tables: links.map(\.session.record)))
            saveProblem = nil
        } catch {
            saveProblem = "Masaların kaydedilemedi: \(error.localizedDescription)"
        }
    }

    // MARK: Rakip bul

    func startSearch() {
        guard search != .searching else { return }
        guard tables.count < Self.maxTables else {
            search = .failed(JoinError.tooMany.localizedDescription)
            return
        }
        search = .searching
        searchEnd = Date(timeIntervalSinceNow: 300)
        guest = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        enterLobby()
        lobbyTask = Task { [weak self] in
            while !Task.isCancelled, let self, self.search == .searching {
                if Date() > self.searchEnd {
                    self.stopSearch()
                    self.search = .failed("Şu an salonda bekleyen başka kimse yok. Biraz sonra yeniden dene ya da bir arkadaşını çağır.")
                    return
                }
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled, self.lobby == nil, self.search == .searching { self.enterLobby() }
            }
        }
    }

    func stopSearch() {
        lobbyTask?.cancel()
        lobbyTask = nil
        lobby?.close()
        lobby = nil
        search = .idle
    }

    private func enterLobby() {
        guard let server else { return }
        let url = server.appendingPathComponent("lobby").appendingPathComponent(hall)
            .appending(queryItems: [URLQueryItem(name: "id", value: guest)])
        lobby = SyncSocket(url: url) { [weak self] event in
            guard let self else { return }
            switch event {
            case .closed: self.lobby = nil
            case .text(let text):
                struct Match: Decodable { var type: String; var secret: String? }
                guard let match = try? JSONDecoder().decode(Match.self, from: Data(text.utf8)), match.type == "match",
                      let code = match.secret.flatMap(FriendCode.init(hex:)) else { return }
                self.stopSearch()
                self.sit(code)
            }
        }
    }

    private func sit(_ code: FriendCode) {
        do {
            let id = try open(code, kind: .stranger)
            onMatch?(id)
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
            search = .failed(error.localizedDescription)
        }
    }

    /// Bütün bağlantıları kapatır; masalar kayıtta kalır.
    func stop() {
        stopSearch()
        path?.cancel()
        path = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        links.forEach { $0.disconnect() }
    }

    // MARK: Ağ ve uyku

    private func watchEnvironment() {
        guard path == nil, server != nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let isReachable = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                if isReachable { self.links.forEach { $0.connect() } } else { self.links.forEach { $0.disconnect() } }
            }
        }
        monitor.start(queue: DispatchQueue(label: "ChessTab.masa.ag"))
        path = monitor
        // Uyku boyunca soketler ölmüştür ama bunu geç fark ederler.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.links.forEach { $0.reconnect() } }
        }
    }
}
