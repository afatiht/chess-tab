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
    /// Kolaydan zora sıralı. Her bulmaca zorunlu mattır; son hamle dışında çözenin her hamlesi tektir.
    public static let all: [Puzzle] = lines.split(separator: "\n").enumerated().map { i, line in
        let parts = line.split(separator: "|").map { $0.split(separator: " ").map(String.init) }
        let side = parts[1][1] == "w" ? "Beyaz" : "Siyah"
        return Puzzle(id: i + 1, fen: parts[1].joined(separator: " "), solution: parts[2],
                      goal: "\(side) oynar, \((parts[2].count + 1) / 2) hamlede mat", difficulty: Int(parts[0][0])!)
    }

    /// `day`: 1970'ten beri gün sayısı. Aynı gün hep aynı bulmaca.
    /// Bulmaca sayısıyla aralarında asal bir adımla gezer: zorluklar karışır, hepsi bitmeden tekrar etmez.
    public static func daily(day: Int) -> Puzzle {
        let n = all.count
        let d = ((day % n) + n) % n
        return all[(d * 73 + 29) % n]
    }
}
