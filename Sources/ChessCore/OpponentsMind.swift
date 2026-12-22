import Foundation

/// Hamle seçerken santipiyon cinsinden eklenen kişisel tercihler. 0 = ilgisiz, eksi = kaçınır.
struct OpponentTaste {
    var checks = 0.0
    /// Veziri erkenden dolaştırma
    var queenOuting = 0.0
    /// Eşit taş değişimi
    var trades = 0.0
    /// Savunmasız taşlara saldırma
    var threats = 0.0
    /// Rakip şaha yaklaşma
    var kingHunt = 0.0
    /// Rok, gelişim, korunan kareler, şahın önünü bozmama
    var solidity = 0.0
    /// Vezir değişimi, şahı ortaya getirme, geçer piyon sürme
    var endgame = 0.0
    /// Rakibin hamle sayısını azaltma
    var squeeze = 0.0
    /// Kitapta gambit ve ataklara verilen ağırlık çarpanı
    var gambits = 1.0
}

/// Rakibin gücü ve hamle seçme biçimi. Zayıflık rastgele hamleden değil, insan gibi
/// "görmemekten" gelir: gözden kaçan cevap, hamlenin ilk bakıştaki değeriyle yargılanmasına yol açar.
struct OpponentMind {
    /// Arama derinliği ve sınırları. Düğüm sınırı kararlılık, süre sınırı yavaş makine içindir.
    var depth: Int
    var nodes: Int
    var time: Double
    /// Tartılan aday hamle sayısı
    var candidates: Int
    /// Kararsızlık (santipiyon): büyüdükçe yakın değerli hamleler karışır.
    var temperature: Double
    /// Sıradan bir cevabı gözden kaçırma olasılığı
    var oversight: Double
    /// Tek hamlelik matı görme olasılığı
    var mateVision: Double
    /// Ezberindeki açılışın uzunluğu (yarım hamle)
    var bookPlies: Int
    var taste: OpponentTaste

    static func with(id: String) -> OpponentMind { all[id] ?? all["cirak"]! }

    static let all: [String: OpponentMind] = [
        "cirak": OpponentMind(
            depth: 2, nodes: 20_000, time: 0.3, candidates: 256, temperature: 75, oversight: 0.42,
            mateVision: 0.6, bookPlies: 2, taste: OpponentTaste(checks: 60, queenOuting: 35, kingHunt: 20)),
        "taksici": OpponentMind(
            depth: 2, nodes: 30_000, time: 0.4, candidates: 256, temperature: 46, oversight: 0.21,
            mateVision: 0.85, bookPlies: 4, taste: OpponentTaste(checks: 10, trades: 60)),
        "balikci": OpponentMind(
            depth: 3, nodes: 50_000, time: 0.5, candidates: 256, temperature: 40, oversight: 0.18,
            mateVision: 0.97, bookPlies: 6, taste: OpponentTaste(checks: 8, trades: -15, threats: 45, gambits: 2)),
        "tiyatrocu": OpponentMind(
            depth: 4, nodes: 90_000, time: 0.7, candidates: 256, temperature: 25, oversight: 0.1,
            mateVision: 1, bookPlies: 10, taste: OpponentTaste(checks: 18, trades: -25, threats: 12, kingHunt: 35, gambits: 12)),
        "saatci": OpponentMind(
            depth: 5, nodes: 150_000, time: 0.9, candidates: 256, temperature: 23, oversight: 0.08,
            mateVision: 1, bookPlies: 12, taste: OpponentTaste(solidity: 26, squeeze: 6, gambits: 0.15)),
        "ogretmen": OpponentMind(
            depth: 6, nodes: 200_000, time: 1.1, candidates: 256, temperature: 16, oversight: 0.042,
            mateVision: 1, bookPlies: 16, taste: OpponentTaste(trades: 10, solidity: 6, endgame: 24, gambits: 0.3)),
        "gokbilimci": OpponentMind(
            depth: 64, nodes: 500_000, time: 1.3, candidates: 3, temperature: 3, oversight: 0,
            mateVision: 1, bookPlies: 24, taste: OpponentTaste(kingHunt: 3, squeeze: 14)),
    ]

    // MARK: Seçim

    func chooseMove(in game: Game, engine: ChessEngine, seed: UInt64,
                    isCancelled: @escaping @Sendable () -> Bool) -> Move? {
        guard game.result == nil, !isCancelled() else { return nil }
        let position = game.position
        let legal = position.legalMoves()
        if legal.count == 1 { return legal[0] }
        var random = SeededRandom(seed: seed)
        if let move = bookMove(in: game, random: &random) { return move }

        // Az taş kalınca hesap kolaylaşır: herkes biraz daha derin görür.
        let isSparse = position.board.lazy.compactMap { $0 }.count <= 8
        let limits = SearchLimits(maxDepth: min(depth + (isSparse ? 2 : 0), 64), moveTime: time, maxNodes: nodes)
        let lines = engine.search(position, history: Array(game.positions.dropLast()), limits: limits,
                                  multiPV: candidates, isCancelled: isCancelled).lines
        guard !isCancelled() else { return nil }

        let analyst = TasteAnalyst(position: position, taste: taste)
        // Bir tehdit ya görülür ya görülmez; her aday hamle için ayrı zar atılmaz.
        var noticed: [Move: Bool] = [:]
        var choice: Move?
        var highest = -Double.infinity
        for line in lines {
            let after = position.applying(line.move)
            var value = Self.humanScore(line.score)
            if line.score == ChessEngine.mateScore - 1 {
                if random.unit() >= mateVision { value = Self.humanScore(-ChessEngine.evaluate(after)) }
            } else if oversight > 0, line.pv.count > 1 {
                let reply = line.pv[1]
                let chance = missChance(of: reply, after: line, in: after) * (isSparse ? 0.5 : 1)
                let sees = noticed[reply] ?? (random.unit() >= chance)
                noticed[reply] = sees
                if !sees { value = Self.humanScore(-ChessEngine.evaluate(after)) }
            }
            value += analyst.bonus(for: line.move, after: after)
            // Gumbel gürültüsüyle en büyüğü almak, softmax örneklemesine denktir.
            value -= temperature * log(-log(max(random.unit(), 1e-12)))
            if value > highest { (choice, highest) = (line.move, value) }
        }
        return choice ?? legal.first
    }

    /// Kesin kazanç ve kayıpları insan ölçeğine sıkıştırır; yakın mat her zaman daha değerlidir.
    private static func humanScore(_ score: Int) -> Double {
        guard let mate = ChessEngine.mateDistance(score) else { return Double(max(-2_500, min(2_500, score))) }
        let value = 4_000 - 60 * Double(min(abs(mate), 20))
        return mate > 0 ? value : -value
    }

    /// Rakibin `reply` cevabını kaçırma olasılığı. Uzun çaprazlar, geri dönen taşlar ve sessiz hamleler
    /// zor görülür; piyon alışları ve az önce oynanan taşa yönelen tehditler kolay.
    private func missChance(of reply: Move, after line: ScoredMove, in position: Position) -> Double {
        guard let piece = position[reply.from] else { return 0 }
        let files = abs(reply.from.file - reply.to.file), ranks = abs(reply.from.rank - reply.to.rank)
        var chance = oversight
        if let victim = position.capturedPiece(by: reply) {
            if piece.kind == .pawn { chance *= 0.4 }
            if reply.to == line.move.to { chance *= 0.5 }
            if victim.kind == .queen { chance *= oversight < 0.2 ? 0.08 : 0.5 }
            let backwards = piece.color == .white ? reply.to.rank < reply.from.rank : reply.to.rank > reply.from.rank
            if backwards { chance *= 1.4 }
        } else {
            chance *= 1.6
        }
        if max(files, ranks) >= 4 { chance *= files == ranks ? 2 : 1.3 }
        if line.score == -(ChessEngine.mateScore - 2) { chance *= oversight < 0.2 ? 0.25 : 0.7 }
        return min(chance, 0.85)
    }

    private func bookMove(in game: Game, random: inout SeededRandom) -> Move? {
        guard game.moves.count < bookPlies, game.startFEN == Position.startFEN else { return nil }
        let choices = OpeningBook.moves(for: game.position).filter { $0.weight > 0 && game.position.isLegal($0.move) }
        let weights = choices.map { choice -> Double in
            guard taste.gambits != 1 else { return Double(choice.weight) }
            var next = game
            next.play(choice.move)
            let name = OpeningBook.name(for: next) ?? ""
            return Double(choice.weight) * (name.contains("Gambit") || name.contains("Ata") ? taste.gambits : 1)
        }
        var ticket = random.unit() * weights.reduce(0, +)
        for (choice, weight) in zip(choices, weights) {
            ticket -= weight
            if ticket < 0 { return choice.move }
        }
        return choices.last?.move
    }
}

/// Bir hamlenin karakterin zevkine ne kadar uyduğunu ölçer.
private struct TasteAnalyst {
    let position: Position
    let taste: OpponentTaste
    private let side: PieceColor
    private let foe: PieceColor
    private let foeKing: Square
    private let threatsBefore: Double
    private let isEndgame: Bool

    init(position: Position, taste: OpponentTaste) {
        self.position = position
        self.taste = taste
        side = position.sideToMove
        foe = side.opposite
        foeKing = position.kingSquare(side.opposite)
        threatsBefore = taste.threats == 0 ? 0 : Self.threats(in: position, by: side)
        let heavy = position.board.reduce(0) { $0 + ($1.map { $0.kind == .pawn ? 0 : $0.kind.value } ?? 0) }
        isEndgame = heavy <= 26
    }

    func bonus(for move: Move, after: Position) -> Double {
        guard let piece = position[move.from] else { return 0 }
        let victim = position.capturedPiece(by: move)
        var total = 0.0
        if taste.checks != 0, after.isCheck { total += taste.checks }
        if taste.queenOuting != 0, piece.kind == .queen, victim == nil, position.fullmoveNumber <= 12 { total += taste.queenOuting }
        if taste.trades != 0 { total += taste.trades * trade(piece, victim) }
        if taste.threats != 0 { total += taste.threats * (Self.threats(in: after, by: side) - threatsBefore) }
        if taste.kingHunt != 0 { total += taste.kingHunt * hunt(piece, move) }
        if taste.solidity != 0 { total += taste.solidity * solidity(piece, move, victim, after) }
        if taste.endgame != 0 { total += taste.endgame * endgame(piece, move, victim) }
        // Şah altındaki az cevap, sıkıştırma değildir.
        if taste.squeeze != 0, !after.isCheck { total -= taste.squeeze * Double(after.legalMoves().count) / 15 }
        return total
    }

    private func trade(_ piece: Piece, _ victim: Piece?) -> Double {
        guard let victim, victim.kind != .pawn, abs(victim.kind.value - piece.kind.value) <= 1 else { return 0 }
        return 1
    }

    private func hunt(_ piece: Piece, _ move: Move) -> Double {
        func distance(_ s: Square) -> Int { max(abs(s.file - foeKing.file), abs(s.rank - foeKing.rank)) }
        switch piece.kind {
        case .king: return 0
        case .pawn: return abs(move.to.file - foeKing.file) <= 1 && position.fullmoveNumber > 8 ? 0.4 : 0
        default: return Double(distance(move.from) - distance(move.to)) / 4
        }
    }

    private func solidity(_ piece: Piece, _ move: Move, _ victim: Piece?, _ after: Position) -> Double {
        if position.isCastling(move) { return 1.5 }
        var value = after.isAttacked(move.to, by: side) ? 0.3 : -0.3
        let home = side == .white ? 0 : 7
        switch piece.kind {
        case .king where !isEndgame: value -= 1
        case .knight, .bishop: if move.from.rank == home, move.to.rank != home { value += 0.5 }
        case .pawn where victim == nil && !isEndgame:
            let king = position.kingSquare(side)
            if king.rank == home, king.file != 4, abs(king.file - move.from.file) <= 1 { value -= 0.8 }
        default: break
        }
        return value
    }

    private func endgame(_ piece: Piece, _ move: Move, _ victim: Piece?) -> Double {
        if piece.kind == .queen, victim?.kind == .queen { return 1.5 }
        guard isEndgame else { return 0 }
        func offCentre(_ s: Square) -> Double { max(abs(Double(s.file) - 3.5), abs(Double(s.rank) - 3.5)) }
        switch piece.kind {
        case .king: return (offCentre(move.from) - offCentre(move.to)) * 0.6
        case .pawn: return isPassed(move.from) ? 0.6 : 0
        default: return 0
        }
    }

    private func isPassed(_ pawn: Square) -> Bool {
        !Square.all.contains { s in
            position[s] == Piece(foe, .pawn) && abs(s.file - pawn.file) <= 1
                && (side == .white ? s.rank > pawn.rank : s.rank < pawn.rank)
        }
    }

    /// `side` tarafının saldırdığı savunmasız taşların toplam değeri (vezir ≈ 1), en çok 1,5
    private static func threats(in position: Position, by side: PieceColor) -> Double {
        var total = 0.0
        for s in Square.all {
            guard let piece = position[s], piece.color != side, piece.kind != .king,
                  position.isAttacked(s, by: side), !position.isAttacked(s, by: side.opposite) else { continue }
            total += Double(piece.kind.value) / 9
        }
        return min(total, 1.5)
    }
}
