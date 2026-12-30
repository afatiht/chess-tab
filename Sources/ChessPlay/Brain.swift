import ChessCore

/// Satranç aramaları. Mac'te çağıran arka plan görevinde bloklayarak, web'de sayfayı dondurmasın diye ayrı bir işçide yapılır.
enum Brain {
    static func move(of opponent: Opponent, in game: Game, engine: ChessEngine, seed: UInt64,
                     isCancelled: @escaping @Sendable () -> Bool) async -> Move? {
        #if os(WASI)
        return await ask(.move(opponentID: opponent.id, seed: seed), about: game, isCancelled)?.move
        #else
        return opponent.chooseMove(in: game, engine: engine, seed: seed, isCancelled: isCancelled)
        #endif
    }

    static func review(of game: Game, engine: ChessEngine, moveTime: Double,
                       isCancelled: @escaping @Sendable () -> Bool) async -> MoveReview? {
        #if os(WASI)
        return await ask(.review(moveTime: moveTime), about: game, isCancelled)?.review
        #else
        return Coach.reviewLastMove(of: game, engine: engine, moveTime: moveTime, isCancelled: isCancelled)
        #endif
    }

    static func best(in game: Game, engine: ChessEngine, moveTime: Double,
                     isCancelled: @escaping @Sendable () -> Bool) async -> ScoredMove? {
        #if os(WASI)
        guard let answer = await ask(.best(moveTime: moveTime), about: game, isCancelled), let move = answer.move else { return nil }
        return ScoredMove(move: move, score: answer.score ?? 0, pv: [move])
        #else
        return engine.search(game.position, history: Array(game.positions.dropLast()),
                             limits: SearchLimits(moveTime: moveTime), isCancelled: isCancelled).best
        #endif
    }
}

#if os(WASI)
import FoundationEssentials

/// İşçiye giden soru ve dönen cevap
struct BrainRequest: Codable {
    enum Kind: Codable {
        case move(opponentID: String, seed: UInt64)
        case review(moveTime: Double)
        case best(moveTime: Double)
    }
    var kind: Kind
    var startFEN: String
    var moves: [String]
    var declared: GameResult?
}

struct BrainAnswer: Codable {
    var uci: String?
    var score: Int?
    var review: MoveReview?
    var move: Move? { uci.flatMap(Move.init(uci:)) }
}

extension Brain {
    private static func ask(_ kind: BrainRequest.Kind, about game: Game, _ isCancelled: @escaping () -> Bool) async -> BrainAnswer? {
        let request = BrainRequest(kind: kind, startFEN: game.startFEN, moves: game.moves.map(\.uci), declared: game.declared)
        guard let data = try? JSONEncoder().encode(request) else { return nil }
        var isOpponent = false
        if case .move = kind { isOpponent = true }
        guard let answer = await WebHost.ask(isOpponent, String(decoding: data, as: UTF8.self), isCancelled) else { return nil }
        return try? JSONDecoder().decode(BrainAnswer.self, from: Data(answer.utf8))
    }
}

/// İşçinin içinde çalışan taraf. Sorular sırayla gelir.
public final class BrainWorker {
    private let engine = ChessEngine(hashMB: 16)
    public init() {}

    public func answer(_ text: String) -> String {
        guard let request = try? JSONDecoder().decode(BrainRequest.self, from: Data(text.utf8)),
              let game = Game(startFEN: request.startFEN, uciMoves: request.moves, declared: request.declared) else { return "{}" }
        var answer = BrainAnswer()
        switch request.kind {
        case .move(let id, let seed):
            answer.uci = Opponent.with(id: id).chooseMove(in: game, engine: engine, seed: seed)?.uci
        case .review(let time):
            answer.review = Coach.reviewLastMove(of: game, engine: engine, moveTime: time)
        case .best(let time):
            let best = engine.search(game.position, history: Array(game.positions.dropLast()), limits: SearchLimits(moveTime: time)).best
            answer.uci = best?.move.uci
            answer.score = best?.score
        }
        return (try? JSONEncoder().encode(answer)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}
#endif
