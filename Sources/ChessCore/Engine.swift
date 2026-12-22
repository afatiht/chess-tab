public struct SearchLimits: Sendable {
    public var maxDepth: Int
    public var moveTime: Double
    public var maxNodes: Int?
    public init(maxDepth: Int = 64, moveTime: Double = 1, maxNodes: Int? = nil) {
        self.maxDepth = maxDepth; self.moveTime = moveTime; self.maxNodes = maxNodes
    }
}

public struct ScoredMove: Sendable, Hashable {
    public var move: Move
    /// Hamle sırası olan tarafın gözünden santipiyon. Mat = ±(100_000 - yarım hamle).
    public var score: Int
    public var pv: [Move]
    public init(move: Move, score: Int, pv: [Move]) { self.move = move; self.score = score; self.pv = pv }
}

public struct SearchResult: Sendable {
    /// En iyiden kötüye. Yasal hamle yoksa boş.
    public var lines: [ScoredMove]
    public var depth: Int
    public var nodes: Int
    public var best: ScoredMove? { lines.first }
    public init(lines: [ScoredMove], depth: Int, nodes: Int) { self.lines = lines; self.depth = depth; self.nodes = nodes }
}

/// Eşzamanlı (bloklayan) arama; çağıran arka planda çalıştırır. Bir örnek aynı anda tek arama yapar (içeride kilitli).
public final class ChessEngine: @unchecked Sendable {
    public static let mateScore = 100_000
    public init(hashMB: Int = 32) {}

    /// `history`: position'dan önceki konumlar (tekrar tespiti için).
    public func search(_ position: Position, history: [Position] = [], limits: SearchLimits, multiPV: Int = 1,
                       isCancelled: @escaping @Sendable () -> Bool = { false }) -> SearchResult {
        SearchResult(lines: position.legalMoves().prefix(multiPV).map { ScoredMove(move: $0, score: 0, pv: [$0]) }, depth: 1, nodes: 1)
    }
    /// Hamle sırası olan tarafın gözünden durağan değerlendirme (santipiyon).
    public static func evaluate(_ position: Position) -> Int { 0 }
    /// Mat skoruysa tam hamle sayısı; mat eden için +, yenen için -.
    public static func mateDistance(_ score: Int) -> Int? {
        guard abs(score) > mateScore - 1000 else { return nil }
        let n = (mateScore - abs(score) + 1) / 2
        return score > 0 ? n : -n
    }
}
