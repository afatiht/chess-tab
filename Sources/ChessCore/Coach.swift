#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
    /// Aynı açıklamanın notasyon bilmeyenler için ayrıntılı hali; kısasından farkı yoksa nil
    public var detail: String?
    /// Hamleden sonra BEYAZ gözünden santipiyon
    public var evaluation: Int
    public init(quality: MoveQuality, loss: Double, bestUCI: String?, bestSAN: String?, comment: String, detail: String? = nil,
                evaluation: Int) {
        self.quality = quality; self.loss = loss; self.bestUCI = bestUCI; self.bestSAN = bestSAN
        self.comment = comment; self.detail = detail; self.evaluation = evaluation
    }

    /// Gösterilecek açıklama; ayrıntılısı yoksa (eski kayıt) kısası.
    public func text(detailed: Bool) -> String { detailed ? detail ?? comment : comment }
}

/// İngilizce SAN'daki taş harflerini Türkçeye çevirir: "Nf3" → "Af3", "e8=Q#" → "e8=V#".
public func turkishSAN(_ san: String) -> String {
    let letters: [Character: Character] = ["K": "Ş", "Q": "V", "R": "K", "B": "F", "N": "A"]
    return String(san.map { letters[$0] ?? $0 })
}

public enum Coach {
    /// Beyaz gözünden santipiyon → beyazın kazanma olasılığı 0...1
    public static func winProbability(_ centipawns: Int) -> Double {
        if isMate(centipawns) { return centipawns > 0 ? 1 : 0 }
        return 1 / (1 + exp(-0.003_682_08 * Double(centipawns)))
    }

    /// `game`in son hamlesini değerlendirir. Bloklar; iptalde nil.
    public static func reviewLastMove(of game: Game, engine: ChessEngine, moveTime: Double = 0.4,
                                      isCancelled: @escaping @Sendable () -> Bool = { false }) -> MoveReview? {
        guard let move = game.lastMove, !isCancelled() else { return nil }
        let index = game.moves.count - 1
        let before = game.positions[index], after = game.position
        let past = Array(game.positions[..<index])
        let sign = before.sideToMove == .white ? 1 : -1

        func search(_ position: Position, _ history: [Position], _ share: Double, _ multiPV: Int = 1) -> SearchResult {
            engine.search(position, history: history, limits: SearchLimits(moveTime: moveTime * share),
                          multiPV: multiPV, isCancelled: isCancelled)
        }
        /// `position`daki rakibin aramasını, bir hamle öncesindeki oyuncunun gözüne çevirir.
        func reply(to position: Position, _ share: Double) -> (score: Int, pv: [Move])? {
            search(position, past + [before], share).best.map { (closer(-$0.score), $0.pv) }
        }

        // Oyunu bitiren hamleler: sonuç aramasız bellidir.
        let ending = boardResult(of: game)
        if case .checkmate = ending {
            let san = game.sans[index]
            return MoveReview(quality: .best, loss: 0, bestUCI: move.uci, bestSAN: san,
                              comment: "Mat! Oyunu bitiren hamleyi buldun.",
                              detail: "Mat! Rakibin şahı tehdit altında ve onu kurtaracak hamlesi yok; oyunu kazandın.",
                              evaluation: sign * ChessEngine.mateScore)
        }

        let legal = before.legalMoves()
        if legal.count == 1 {
            var score = 0
            if ending == nil {
                guard let answer = reply(to: after, 1), !isCancelled() else { return nil }
                score = answer.score
            }
            return MoveReview(quality: .good, loss: 0, bestUCI: move.uci, bestSAN: game.sans[index],
                              comment: ending.map(drawText) ?? "Tek yasal hamle buydu; başka seçeneğin yoktu.",
                              detail: ending == nil ? "Kurallara göre yapabileceğin tek hamle buydu; başka seçeneğin yoktu." : nil,
                              evaluation: sign * later(score))
        }

        let result = search(before, past, 0.4, 2)
        guard var best = result.best, !isCancelled() else { return nil }
        let second = result.lines.count > 1 ? result.lines[1] : nil

        // Oynanan hamlenin değeri ve beklenen cevap
        var played: (score: Int, replies: [Move])
        if ending != nil {
            played = (0, [])
        } else if let line = result.lines.first(where: { $0.move == move }) {
            played = (line.score, Array(line.pv.dropFirst()))
        } else {
            guard let answer = reply(to: after, 0.3), !isCancelled() else { return nil }
            played = (answer.score, answer.pv)
            // Kötü görünen hamlede en iyi seçenek de aynı süreyle sınanır; derinlik farkı haksızlık yapmasın.
            if loss(best.score, played.score) >= 5, !isMate(best.score) {
                let other = before.applying(best.move)
                if other.hasLegalMove, let answer = reply(to: other, 0.3) { best.score = answer.score }
                if isCancelled() { return nil }
            }
        }

        var lost = loss(best.score, played.score)
        // Kısa bir matı kaçırmak, konum hâlâ kazanç olsa da işaretlenmeye değer.
        if let mate = ChessEngine.mateDistance(best.score), (1...3).contains(mate), !isWinningMate(played.score) { lost = max(lost, 5) }
        if move == best.move || played.score >= best.score {
            lost = 0
            best = ScoredMove(move: move, score: played.score, pv: [move] + played.replies)
        }

        var quality: MoveQuality
        switch lost {
        case ..<5: quality = move == best.move ? .best : .good
        case ..<10: quality = .inaccuracy
        case ..<20: quality = .mistake
        default: quality = .blunder
        }

        var sacrifice: PieceKind?
        if OpeningBook.moves(for: before).contains(where: { $0.move == move }) {
            quality = .book
            lost = 0
        } else if ending == nil, move == result.best?.move, let second,
                  let offer = Tactics.sacrifice(move, in: before, after: after) {
            let gap = winProbability(played.score) - winProbability(second.score)
            if winProbability(second.score) <= 0.8, gap >= (offer.wasHanging ? 0.1 : 0.02) {
                // Feda ancak ikinci, bağımsız aramada da ayakta kalırsa övülür.
                guard let answer = reply(to: after, 0.6), !isCancelled() else { return nil }
                let checked = winProbability(answer.score)
                if checked >= 0.45, checked >= winProbability(second.score), checked >= winProbability(played.score) - 0.07 {
                    quality = .brilliant
                    sacrifice = offer.kind
                    played = (answer.score, answer.pv)
                }
            }
        }

        var facts = Commentary(game: game, move: move, before: before, after: after, best: best.move,
                               bestScore: best.score, playedScore: played.score, reply: played.replies.first,
                               quality: quality, loss: lost, ending: ending, sacrifice: sacrifice)
        // Zaten kötü konumda olasılık farkı küçük kalır; yine de taş veren hamle övülmez.
        if quality == .good, ending == nil, !isMate(best.score), !isMate(played.score) {
            let drop = best.score - played.score
            if drop >= 150 && facts.losesMaterial || drop >= 250 && best.score <= -150 {
                quality = .inaccuracy
                facts.quality = quality
            }
        }
        let comment = facts.text, detail = facts.explained.text
        return MoveReview(quality: quality, loss: lost, bestUCI: best.move.uci, bestSAN: before.san(best.move),
                          comment: comment, detail: detail == comment ? nil : detail, evaluation: sign * later(played.score))
    }

    /// Oyuncunun hamlelerinden isabet yüzdesi 0...100. `loss`: hamlenin kaybı 0...100,
    /// `chance`: hamleden önceki kazanma olasılığı 0...1.
    /// Kararı verilmiş konumda hata yapmak zordur, bu yüzden az tartılır. Harmonik ortalama
    /// tek tük ağır hatanın iyi hamleler arasında kaybolmasını önler.
    public static func accuracy(of moves: [(loss: Double, chance: Double)]) -> Double {
        var weights = 0.0, sum = 0.0, inverse = 0.0
        for move in moves {
            let x = min(100, max(0, move.loss)), p = min(1, max(0, move.chance))
            let value = min(100, max(0, 103.1669 * exp(-0.04354 * x) - 3.1669))
            let weight = max(0.1, 4 * p * (1 - p))
            weights += weight
            sum += weight * value
            inverse += weight / max(value, 5)
        }
        guard weights > 0 else { return 100 }
        return min(sum / weights, weights / inverse)
    }

    /// `index`teki hamleden sonra rakip hemen en az bir hafif taş kazanabiliyor mu?
    public static func leavesMaterial(in game: Game, at index: Int) -> Bool {
        guard game.moves.indices.contains(index) else { return false }
        let taken = game.positions[index].capturedPiece(by: game.moves[index])?.kind.value ?? 0
        let after = game.positions[index + 1]
        return after.legalMoves().contains { after.capturedPiece(by: $0) != nil && Tactics.gain($0, in: after) - taken >= 2 }
    }

    // MARK: Yardımcılar

    static func isMate(_ score: Int) -> Bool { ChessEngine.mateDistance(score) != nil }
    static func isWinningMate(_ score: Int) -> Bool { score > 0 && isMate(score) }

    /// Aynı tarafın gözünden iki değer arasındaki kazanma olasılığı kaybı, 0...100
    private static func loss(_ best: Int, _ played: Int) -> Double {
        min(100, max(0, (winProbability(best) - winProbability(played)) * 100))
    }
    /// Mat skorunu yarım hamle öncesine / sonrasına taşır.
    private static func closer(_ score: Int) -> Int { isMate(score) ? score - score.signum() : score }
    static func later(_ score: Int) -> Int { isMate(score) ? score + score.signum() : score }

    /// Terk ve anlaşma hamlenin değerini etkilemez; yalnızca tahtadaki bitiş sayılır.
    private static func boardResult(of game: Game) -> GameResult? {
        switch game.result {
        case .resignation, .draw(.agreement), nil: return nil
        case let result: return result
        }
    }

    static func drawText(_ result: GameResult) -> String {
        switch result {
        case .draw(.stalemate): return "Pat: rakibin yasal hamlesi kalmadı, oyun berabere bitti."
        case .draw(.repetition): return "Aynı konum üçüncü kez oluştu, oyun berabere bitti."
        case .draw(.fiftyMoves): return "Elli hamle kuralı devreye girdi, oyun berabere bitti."
        default: return "Mat için yeterli taş kalmadı, oyun berabere bitti."
        }
    }
}
