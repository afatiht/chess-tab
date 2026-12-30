#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
    private let lock = NSLock()
    private let hashMB: Int
    /// İlk aramada, kilit altında ve arka planda ayrılır.
    private lazy var searcher = EngineSearcher(hashMB: hashMB)
    public init(hashMB: Int = 32) { self.hashMB = hashMB }

    /// `history`: position'dan önceki konumlar (tekrar tespiti için).
    public func search(_ position: Position, history: [Position] = [], limits: SearchLimits, multiPV: Int = 1,
                       isCancelled: @escaping @Sendable () -> Bool = { false }) -> SearchResult {
        lock.lock()
        defer { lock.unlock() }
        return searcher.run(position, history: history, limits: limits, multiPV: multiPV, isCancelled: isCancelled)
    }
    /// Hamle sırası olan tarafın gözünden durağan değerlendirme (santipiyon).
    public static func evaluate(_ position: Position) -> Int {
        evaluationLock.lock()
        defer { evaluationLock.unlock() }
        evaluator.board.load(position)
        return evaluator.evaluate()
    }
    private static let evaluationLock = NSLock()
    private static let evaluator = EngineEvaluator(board: EngineBoard())
    /// Mat skoruysa tam hamle sayısı; mat eden için +, yenen için -.
    public static func mateDistance(_ score: Int) -> Int? {
        guard abs(score) > mateScore - 1000 else { return nil }
        let n = (mateScore - abs(score) + 1) / 2
        return score > 0 ? n : -n
    }
}
