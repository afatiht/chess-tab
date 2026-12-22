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
    var startedAt: Date

    init(game: Game, playerColor: PieceColor, opponentID: String, startedAt: Date) {
        self.game = game; self.playerColor = playerColor
        self.opponentID = opponentID; self.startedAt = startedAt
    }

    private enum Keys: String, CodingKey {
        case startFEN, moves, declared, playerColor, opponentID, reviews, evaluation, manualFlip, counted, ratingChange, startedAt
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
    }
}

/// Yarım kalan bulmaca.
struct PuzzleProgress: Codable, Sendable {
    var id: Int
    var moves: [String]
}

struct SavedState: Codable, Sendable {
    static let currentVersion = 1
    var version = SavedState.currentVersion
    var match: Match?
    var puzzle: PuzzleProgress?
    var stats: PlayerStats?

    init(match: Match, puzzle: PuzzleProgress?, stats: PlayerStats) {
        self.match = match; self.puzzle = puzzle; self.stats = stats
    }

    /// Bölümler birbirinden bağımsız okunur: bozuk maç istatistikleri götürmez.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 0
        match = try? c.decode(Match.self, forKey: .match)
        puzzle = try? c.decode(PuzzleProgress.self, forKey: .puzzle)
        stats = try? c.decode(PlayerStats.self, forKey: .stats)
    }
}

/// state.json ve yedeği. Yazmalar arka planda, istek sırasıyla ve atomiktir.
final class StateFile: Sendable {
    let url: URL
    let backupURL: URL
    private let queue = DispatchQueue(label: "ChessTab.kayit", qos: .userInitiated)

    init(directory: URL) {
        url = directory.appendingPathComponent("state.json")
        backupURL = directory.appendingPathComponent("state.backup.json")
    }

    static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return base.appendingPathComponent("ChessTab", isDirectory: true)
    }

    /// Ana dosyada okunamayan bölüm yedekten tamamlanır.
    func load() -> SavedState? {
        let found = [url, backupURL].compactMap { u in
            (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode(SavedState.self, from: $0) }
        }
        guard var state = found.first else { return nil }
        if state.match == nil, let other = found.first(where: { $0.match != nil }) {
            state.match = other.match; state.puzzle = other.puzzle
        }
        if state.stats == nil { state.stats = found.lazy.compactMap(\.stats).first }
        return state
    }

    func save(_ state: SavedState) {
        queue.async { [url, backupURL] in
            guard let data = try? JSONEncoder().encode(state) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Yedek ancak ana dosya sağlam yazıldıysa yenilenir.
            guard (try? data.write(to: url, options: .atomic)) != nil else { return }
            try? data.write(to: backupURL, options: .atomic)
        }
    }

    /// Sıradaki yazmaların bitmesini bekler.
    func flush() { queue.sync {} }
}
