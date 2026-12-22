public enum MoveQuality: String, Codable, Sendable, CaseIterable {
    case brilliant, best, good, book, inaccuracy, mistake, blunder
    /// "!!", "★", "✓", "≡", "?!", "?", "??"
    public var symbol: String { ["!!", "★", "✓", "≡", "?!", "?", "??"][Self.allCases.firstIndex(of: self)!] }
    public var title: String { ["Muhteşem", "En iyi", "İyi", "Kitap", "Şüpheli", "Hata", "Ağır hata"][Self.allCases.firstIndex(of: self)!] }
}

public struct MoveReview: Codable, Sendable, Hashable {
    public var quality: MoveQuality
    /// Kazanma olasılığı kaybı, 0...100
    public var loss: Double
    public var bestUCI: String?
    public var bestSAN: String?
    /// Kısa, somut Türkçe açıklama
    public var comment: String
    /// Hamleden sonra BEYAZ gözünden santipiyon
    public var evaluation: Int
    public init(quality: MoveQuality, loss: Double, bestUCI: String?, bestSAN: String?, comment: String, evaluation: Int) {
        self.quality = quality; self.loss = loss; self.bestUCI = bestUCI; self.bestSAN = bestSAN; self.comment = comment; self.evaluation = evaluation
    }
}

public enum Coach {
    /// Beyaz gözünden santipiyon → beyazın kazanma olasılığı 0...1
    public static func winProbability(_ centipawns: Int) -> Double { 0.5 }
    /// `game`in son hamlesini değerlendirir. Bloklar; iptalde nil.
    public static func reviewLastMove(of game: Game, engine: ChessEngine, moveTime: Double = 0.4,
                                      isCancelled: @escaping @Sendable () -> Bool = { false }) -> MoveReview? { nil }
    /// Hamle kayıplarından isabet yüzdesi 0...100
    public static func accuracy(losses: [Double]) -> Double { 100 }
}
