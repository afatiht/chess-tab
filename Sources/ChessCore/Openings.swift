public struct BookMove: Sendable, Hashable {
    public var move: Move
    public var weight: Int
    public init(move: Move, weight: Int) { self.move = move; self.weight = weight }
}

public enum OpeningBook {
    /// Oynanan hamlelerde ulaşılan en derin bilinen açılışın Türkçe adı.
    public static func name(for game: Game) -> String? { nil }
    /// Konumdaki kitap hamleleri (hamle sırası değişimlerini tanır).
    public static func moves(for position: Position) -> [BookMove] { [] }
}
