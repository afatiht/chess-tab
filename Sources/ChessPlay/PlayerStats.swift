import ChessCore
import Foundation

public struct PlayerStats: Codable, Sendable, Hashable {
    public var wins = 0, losses = 0, draws = 0
    public var streak = 0, bestStreak = 0
    public var rating = 800
    public var ratingHistory: [Int] = [800]
    /// opponent.id → galibiyet sayısı
    public var winsByOpponent: [String: Int] = [:]
    public var solvedPuzzles: [Int] = []
    public var puzzleStreak = 0
    /// Bulmacanın en son çözüldüğü gün (1970'ten beri)
    public var lastPuzzleDay: Int?
    public var games: Int { wins + losses + draws }
    public init() {}

    /// Eksik veya bozuk alanlar varsayılana düşer; geri kalan istatistik korunur.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        wins = max(0, get(.wins, 0)); losses = max(0, get(.losses, 0)); draws = max(0, get(.draws, 0))
        streak = max(0, get(.streak, 0)); bestStreak = max(streak, get(.bestStreak, 0))
        rating = max(Self.minimumRating, get(.rating, 800))
        ratingHistory = get(.ratingHistory, [])
        if ratingHistory.isEmpty { ratingHistory = [rating] }
        winsByOpponent = get(.winsByOpponent, [:])
        solvedPuzzles = get(.solvedPuzzles, [])
        puzzleStreak = max(0, get(.puzzleStreak, 0))
        lastPuzzleDay = get(.lastPuzzleDay, nil)
    }
}

extension PlayerStats {
    static let minimumRating = 100

    /// Biten maçı işler, puan değişimini döndürür. `score`: 1 galibiyet, 0.5 beraberlik, 0 yenilgi.
    mutating func record(score: Double, against opponent: Opponent, rated: Bool) -> Int? {
        // İlk maçlarda puan hızlı oturur, sonra yavaşlar.
        let k = games < 20 ? 40.0 : 20.0
        if score == 1 {
            wins += 1; streak += 1; bestStreak = max(bestStreak, streak)
            winsByOpponent[opponent.id, default: 0] += 1
        } else {
            if score == 0 { losses += 1 } else { draws += 1 }
            streak = 0
        }
        guard rated else { return nil }
        let expected = 1 / (1 + pow(10, Double(opponent.rating - rating) / 400))
        var delta = Int((k * (score - expected)).rounded())
        if score == 1 { delta = max(1, delta) }
        let new = max(Self.minimumRating, rating + delta)
        defer { rating = new }
        ratingHistory.append(new)
        if ratingHistory.count > 500 { ratingHistory.removeFirst(ratingHistory.count - 500) }
        return new - rating
    }

    /// Günün bulmacası çözüldü. Aynı gün ikinci kez sayılmaz.
    mutating func recordDaily(day: Int) {
        guard lastPuzzleDay != day else { return }
        puzzleStreak = lastPuzzleDay == day - 1 ? puzzleStreak + 1 : 1
        lastPuzzleDay = day
    }

    /// Bir gün atlandıysa seri sıfırlanır.
    mutating func expireStreak(today: Int) {
        if let last = lastPuzzleDay, last < today - 1 { puzzleStreak = 0 }
    }
}
