import ChessCore

/// Puanın kıraathanedeki karşılığı. Yeni oyuncu 800 puanla, Kalfa olarak başlar.
public struct Rank: Identifiable, Sendable, Hashable {
    public let name: String
    /// Bu dereceye girilen puan
    public let floor: Int
    public var id: Int { floor }

    public static let all: [Rank] = [
        Rank(name: "Çırak", floor: PlayerStats.minimumRating), Rank(name: "Kalfa", floor: 600), Rank(name: "Başkalfa", floor: 900),
        Rank(name: "Usta adayı", floor: 1200), Rank(name: "Usta", floor: 1500), Rank(name: "Başusta", floor: 1800),
        Rank(name: "Üstat", floor: 2100), Rank(name: "Efsane", floor: 2400),
    ]

    public static func of(_ rating: Int) -> Rank { all.last { $0.floor <= rating } ?? all[0] }

    /// Bu derecedeki müdavim; her derecede bir tane oturur, en üstteki sandalye boştur.
    public var regular: Opponent? { Opponent.all.first { Rank.of($0.rating) == self } }

    /// Bir üst derece; en üsttekinde nil
    public var next: Rank? { Self.all.first { $0.floor > floor } }

    /// `rating`in bu derecede ne kadar ilerlediği, 0...1
    public func progress(at rating: Int) -> Double {
        guard let next else { return 1 }
        return min(1, max(0, Double(rating - floor) / Double(next.floor - floor)))
    }
}
