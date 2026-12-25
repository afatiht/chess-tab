import ChessCore
import Foundation

/// Bir maçın kaydedilen her şeyi. Bulmaca sırasında da bellekte bu haliyle bekler.
struct Match: Codable, Sendable {
    var game: Game
    var playerColor: PieceColor
    var opponentID: String
    var reviews: [Int: MoveReview] = [:]
    var evaluation = 0
    var manualFlip = false
    /// Sonuç istatistiğe işlendi; geri alınıp yeniden bitse de bir daha sayılmaz.
    var counted = false
    var ratingChange: Int?
    /// İpucu ve geri alma sayısı
    var helpCount = 0
    var startedAt: Date
    /// Senkron: maçın kimliği, yapılan değişikliklerin izi, son değişikliğin anı (ms) ve cihazı
    var id = Base32.random(12)
    var trail: [String] = []
    var updatedAt: Int
    var writer = ""

    init(game: Game, playerColor: PieceColor, opponentID: String, startedAt: Date) {
        self.game = game; self.playerColor = playerColor
        self.opponentID = opponentID; self.startedAt = startedAt
        updatedAt = milliseconds(startedAt)
    }

    private enum Keys: String, CodingKey {
        case startFEN, moves, declared, playerColor, opponentID, reviews, evaluation, manualFlip, counted, ratingChange, startedAt
        case id, trail, updatedAt, writer, helpCount
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(game.startFEN, forKey: .startFEN)
        try c.encode(game.moves.map(\.uci), forKey: .moves)
        try c.encodeIfPresent(game.declared, forKey: .declared)
        try c.encode(playerColor, forKey: .playerColor)
        try c.encode(opponentID, forKey: .opponentID)
        try c.encode(reviews, forKey: .reviews)
        try c.encode(evaluation, forKey: .evaluation)
        try c.encode(manualFlip, forKey: .manualFlip)
        try c.encode(counted, forKey: .counted)
        try c.encodeIfPresent(ratingChange, forKey: .ratingChange)
        try c.encode(startedAt, forKey: .startedAt)
        try c.encode(id, forKey: .id)
        try c.encode(trail, forKey: .trail)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(writer, forKey: .writer)
        try c.encode(helpCount, forKey: .helpCount)
    }

    /// Konum, hamleler ve renk zorunludur; diğer alanlar bozuksa varsayılana döner.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let declared = try? c.decodeIfPresent(GameResult.self, forKey: .declared)
        guard let game = Game(startFEN: try c.decode(String.self, forKey: .startFEN),
                              uciMoves: try c.decode([String].self, forKey: .moves), declared: declared) else {
            throw DecodingError.dataCorruptedError(forKey: .startFEN, in: c, debugDescription: "Geçersiz konum")
        }
        self.game = game
        playerColor = try c.decode(PieceColor.self, forKey: .playerColor)
        opponentID = (try? c.decode(String.self, forKey: .opponentID)) ?? ""
        reviews = ((try? c.decode([Int: MoveReview].self, forKey: .reviews)) ?? [:]).filter { game.moves.indices.contains($0.key) }
        evaluation = (try? c.decode(Int.self, forKey: .evaluation)) ?? 0
        manualFlip = (try? c.decode(Bool.self, forKey: .manualFlip)) ?? false
        counted = (try? c.decode(Bool.self, forKey: .counted)) ?? (game.result != nil)
        ratingChange = try? c.decodeIfPresent(Int.self, forKey: .ratingChange)
        startedAt = (try? c.decode(Date.self, forKey: .startedAt)) ?? Date()
        id = (try? c.decode(String.self, forKey: .id)) ?? Base32.random(12)
        trail = (try? c.decode([String].self, forKey: .trail)) ?? []
        updatedAt = (try? c.decode(Int.self, forKey: .updatedAt)) ?? milliseconds(startedAt)
        writer = (try? c.decode(String.self, forKey: .writer)) ?? ""
        helpCount = max(0, (try? c.decode(Int.self, forKey: .helpCount)) ?? 0)
    }
}

/// Yarım kalan bulmaca.
struct PuzzleProgress: Codable, Sendable {
    var id: Int
    var moves: [String]
    /// Günün bulmacası olarak başladıysa o gün
    var day: Int?
}

/// Defterdeki bölümün sahibi. `host` başka bir Mac'i gösteriyorsa kayıt kopyalanmıştır.
struct DeviceIdentity: Codable, Sendable, Equatable {
    var id: String
    var host: String?
}

struct SavedState: Codable, Sendable {
    static let currentVersion = 1
    var version = SavedState.currentVersion
    var match: Match?
    var puzzle: PuzzleProgress?
    /// Defterin özeti; 1.0.0 yalnız bunu tanır ve defter okunamazsa buradan başlanır.
    var stats: PlayerStats?
    var ledger: SyncLedger?
    var device: DeviceIdentity?
    /// Diğer Mac'lerle aynı olduğu bilinen son değişiklik
    var syncBase: String?

    init(match: Match, puzzle: PuzzleProgress?, stats: PlayerStats, ledger: SyncLedger, device: DeviceIdentity, syncBase: String?) {
        self.match = match; self.puzzle = puzzle; self.stats = stats
        self.ledger = ledger; self.device = device; self.syncBase = syncBase
    }

    /// Bölümler birbirinden bağımsız okunur: bozuk maç istatistikleri götürmez.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 0
        match = try? c.decode(Match.self, forKey: .match)
        puzzle = try? c.decode(PuzzleProgress.self, forKey: .puzzle)
        stats = try? c.decode(PlayerStats.self, forKey: .stats)
        ledger = try? c.decode(SyncLedger.self, forKey: .ledger)
        device = try? c.decode(DeviceIdentity.self, forKey: .device)
        syncBase = try? c.decode(String.self, forKey: .syncBase)
    }

    /// Dosyada bulunan ama okunamayan bir bölüm var mı
    func isIncomplete(comparedTo data: Data) -> Bool {
        guard let keys = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) else { return true }
        return (match == nil && keys["match"] != nil) || (ledger == nil && keys["ledger"] != nil) || (stats == nil && keys["stats"] != nil)
    }
}

/// state.json ve yedekleri. Yazmalar arka planda, istek sırasıyla ve atomiktir.
final class StateFile: Sendable {
    struct Loaded {
        var state: SavedState?
        /// 1.0.0'ın tanımadığı, bu yüzden silmediği ayrı dosyadaki kimlik
        var device: DeviceIdentity?
        /// Okunamayan bir dosya kenara ayrıldıysa oyuncuya söylenecek söz
        var notice: String?
    }

    let url: URL
    /// Son kaydın eşi: yarım kalan ya da bozulan ana dosyanın yerine geçer.
    let backupURL: URL
    /// En az bir gün önceki hal: yanlış ama okunabilir bir kayıt iki dosyaya birden yazılmışsa elde bu kalır.
    let dailyURL: URL
    let deviceURL: URL
    private let directory: URL
    private let queue = DispatchQueue(label: "ChessTab.kayit", qos: .userInitiated)

    init(directory: URL) {
        self.directory = directory
        url = directory.appendingPathComponent("state.json")
        backupURL = directory.appendingPathComponent("state.backup.json")
        dailyURL = directory.appendingPathComponent("state.gunluk.json")
        deviceURL = directory.appendingPathComponent("cihaz.json")
    }

    static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return base.appendingPathComponent("ChessTab", isDirectory: true)
    }

    /// Ana dosyada okunamayan bölüm yedeklerden tamamlanır; okunamayan dosyanın kendisi kenara ayrılır.
    func load(now: Date = Date()) -> Loaded {
        var loaded = Loaded()
        loaded.device = (try? Data(contentsOf: deviceURL)).flatMap { try? JSONDecoder().decode(DeviceIdentity.self, from: $0) }
        var found: [SavedState] = [], isDamaged = false
        for file in [url, backupURL, dailyURL] {
            guard let data = try? Data(contentsOf: file) else { continue }
            let state = try? JSONDecoder().decode(SavedState.self, from: data)
            if let state { found.append(state) }
            guard file == url else { continue }
            if let state, state.version > SavedState.currentVersion {
                setAside(file, as: "surum\(state.version)", now: now)
            } else if state.map({ $0.isIncomplete(comparedTo: data) }) ?? true {
                setAside(file, as: "bozuk", now: now)
                isDamaged = true
            }
        }
        guard var state = found.first else {
            if isDamaged { loaded.notice = "Kayıt dosyası okunamadı; yeni bir defter açıldı. Eski dosya veri klasöründe duruyor." }
            return loaded
        }
        if state.match == nil, let other = found.first(where: { $0.match != nil }) {
            state.match = other.match; state.puzzle = other.puzzle
        }
        if state.stats == nil, state.ledger == nil, let other = found.first(where: { $0.stats != nil || $0.ledger != nil }) {
            state.stats = other.stats; state.ledger = other.ledger; state.device = state.device ?? other.device
        }
        if isDamaged { loaded.notice = "Kayıt dosyasının bir bölümü okunamadı; kalanı ve yedekler kullanıldı." }
        loaded.state = state
        return loaded
    }

    private func setAside(_ file: URL, as reason: String, now: Date) {
        let stamp = Int(now.timeIntervalSince1970)
        try? FileManager.default.copyItem(at: file, to: directory.appendingPathComponent("state.\(reason)-\(stamp).json"))
        // Her açılışta bir yenisi eklenmesin: en yeni beşi kalır.
        let old = ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            .filter { $0.hasPrefix("state.\(reason)-") }.sorted().dropLast(5)
        for name in old { try? FileManager.default.removeItem(at: directory.appendingPathComponent(name)) }
    }

    /// `completion` arka planda, yazma bitince çağrılır.
    func save(_ state: SavedState, completion: @escaping @Sendable (Error?) -> Void = { _ in }) {
        queue.async { [self] in
            do {
                let data = try JSONEncoder().encode(state)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                rotate()
                try data.write(to: url, options: .atomic)
                // Yedek ancak ana dosya sağlam yazıldıysa yenilenir.
                try? data.write(to: backupURL, options: .atomic)
                if let device = state.device, let identity = try? JSONEncoder().encode(device),
                   (try? JSONDecoder().decode(DeviceIdentity.self, from: Data(contentsOf: deviceURL))) != device {
                    try? identity.write(to: deviceURL, options: .atomic)
                }
                completion(nil)
            } catch {
                completion(error)
            }
        }
    }

    /// Günlük yedek bir günü doldurduysa, üstüne yazılmak üzere olan sağlam kaydı onun yerine koyar.
    private func rotate() {
        let written = (try? FileManager.default.attributesOfItem(atPath: dailyURL.path))?[.modificationDate] as? Date
        if let written, abs(written.timeIntervalSinceNow) < 86_400 { return }
        guard let data = try? Data(contentsOf: url), (try? JSONDecoder().decode(SavedState.self, from: data)) != nil else { return }
        try? data.write(to: dailyURL, options: .atomic)
    }

    /// Sıradaki yazmaların bitmesini bekler.
    func flush() { queue.sync {} }
}
