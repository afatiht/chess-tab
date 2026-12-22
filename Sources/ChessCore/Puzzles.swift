public struct Puzzle: Identifiable, Sendable, Hashable {
    public let id: Int
    public let fen: String
    /// Çözen tarafın hamlesiyle başlar, rakip cevaplarıyla dönüşümlü UCI.
    public let solution: [String]
    /// "Beyaz oynar, 2 hamlede mat"
    public let goal: String
    /// 1...3
    public let difficulty: Int
}

public enum PuzzleLibrary {
    public static let all: [Puzzle] = [
        Puzzle(id: 1, fen: "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", solution: ["a1a8"], goal: "Beyaz oynar, 1 hamlede mat", difficulty: 1),
    ]
    /// `day`: 1970'ten beri gün sayısı. Aynı gün hep aynı bulmaca.
    public static func daily(day: Int) -> Puzzle { all[((day % all.count) + all.count) % all.count] }
}
