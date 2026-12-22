import Dispatch

private struct TableEntry {
    var key: UInt64 = 0
    var score: Int32 = 0
    var move: EngineMove = 0
    var depth: Int8 = 0
    /// (nesil << 2) | sınır türü
    var tag: UInt8 = 0
}

/// Yinelemeli derinleşen PVS araması. Tek iş parçacığında çalışır; tahsisler nesneyle birlikte yaşar.
final class EngineSearcher {
    private static let infinity = 200_000
    private static let mate = ChessEngine.mateScore
    private static let mateBound = 99_000
    private static let plyLimit = EngineBoard.maxPly - 2
    private static let stackSize = 1 << 16
    private static let upper: UInt8 = 1, lower: UInt8 = 2, exact: UInt8 = 3

    private struct RootMove {
        var move: EngineMove
        var score: Int
        var pv: [EngineMove]
    }
    /// Sıcak döngüde değişen sayaçlar (sınıf alanı erişim denetiminden kaçınmak için işaretçide).
    private struct Counters {
        var nodes = 0
        var nextCheck = 0
        var stopped = false
        var rootDepth = 0
    }

    private let board = EngineBoard()
    private let evaluator: EngineEvaluator
    private let table: UnsafeMutablePointer<TableEntry>
    private let tableMask: Int
    private var generation: UInt8 = 0

    private let counters = UnsafeMutablePointer<Counters>.allocate(capacity: 1)
    private let moves = UnsafeMutablePointer<EngineMove>.allocate(capacity: stackSize)
    private let ranks = UnsafeMutablePointer<Int32>.allocate(capacity: stackSize)
    private let killers = UnsafeMutablePointer<EngineMove>.allocate(capacity: 2 * EngineBoard.maxPly)
    /// [taş * 64 + hedef] → karşı hamle
    private let replies = UnsafeMutablePointer<EngineMove>.allocate(capacity: 13 * 64)
    /// [renk * 4096 + kaynak * 64 + hedef]
    private let history = UnsafeMutablePointer<Int32>.allocate(capacity: 8192)
    private let evals = UnsafeMutablePointer<Int>.allocate(capacity: EngineBoard.maxPly)
    private let pv = UnsafeMutablePointer<EngineMove>.allocate(capacity: EngineBoard.maxPly * EngineBoard.maxPly)
    private let pvLength = UnsafeMutablePointer<Int>.allocate(capacity: EngineBoard.maxPly)

    private var deadline: UInt64 = 0
    private var nodeLimit = Int.max
    private var isCancelled: () -> Bool = { false }

    init(hashMB: Int) {
        evaluator = EngineEvaluator(board: board)
        let wanted = min(max(hashMB, 1), 1024) << 20 / MemoryLayout<TableEntry>.stride
        var size = 1024
        while size * 2 <= wanted { size *= 2 }
        table = .allocate(capacity: size)
        table.initialize(repeating: TableEntry(), count: size)
        tableMask = size - 1
        counters.initialize(to: Counters())
        moves.initialize(repeating: 0, count: Self.stackSize)
        ranks.initialize(repeating: 0, count: Self.stackSize)
        evals.initialize(repeating: 0, count: EngineBoard.maxPly)
        pv.initialize(repeating: 0, count: EngineBoard.maxPly * EngineBoard.maxPly)
        pvLength.initialize(repeating: 0, count: EngineBoard.maxPly)
        killers.initialize(repeating: 0, count: 2 * EngineBoard.maxPly)
        replies.initialize(repeating: 0, count: 13 * 64)
        history.initialize(repeating: 0, count: 8192)
    }
    deinit {
        board.free(); evaluator.free()
        table.deallocate(); counters.deallocate(); moves.deallocate(); ranks.deallocate()
        killers.deallocate(); replies.deallocate(); history.deallocate()
        evals.deallocate(); pv.deallocate(); pvLength.deallocate()
    }

    // MARK: Kök

    func run(_ position: Position, history past: [Position], limits: SearchLimits, multiPV: Int,
             isCancelled: @escaping () -> Bool) -> SearchResult {
        let start = DispatchTime.now().uptimeNanoseconds
        let seconds = limits.moveTime > 0 ? min(limits.moveTime, 1e6) : 0
        deadline = start + UInt64(seconds * 1e9)
        nodeLimit = max(0, limits.maxNodes ?? Int.max)
        self.isCancelled = isCancelled
        defer { self.isCancelled = { false } }
        generation = (generation + 1) & 63
        counters.pointee = Counters()
        killers.update(repeating: 0, count: 2 * EngineBoard.maxPly)
        replies.update(repeating: 0, count: 13 * 64)
        history.update(repeating: 0, count: 8192)
        board.load(position, history: past)

        var roots = quickRoots()
        guard !roots.isEmpty else { return SearchResult(lines: [], depth: 0, nodes: 0) }
        let wanted = min(max(multiPV, 1), roots.count)
        var reached = 0
        var depth = 1
        let maxDepth = min(max(limits.maxDepth, 1), 100)
        while depth <= maxDepth {
            check()
            if counters.pointee.stopped { break }
            counters.pointee.rootDepth = depth
            guard iterate(&roots, wanted: wanted, depth: depth) else { break }
            reached = depth
            if wanted == 1 {
                // Tek yasal hamle ya da kesinleşmiş mat: fazla düşünmeye gerek yok
                if roots.count == 1, depth >= 10 { break }
                let best = abs(roots[0].score)
                if best > Self.mateBound, depth > Self.mate - best + 3 { break }
            }
            depth += 1
        }
        let lines = roots.prefix(wanted).map {
            ScoredMove(move: $0.move.publicMove, score: $0.score, pv: $0.pv.map(\.publicMove))
        }
        return SearchResult(lines: lines, depth: reached, nodes: min(counters.pointee.nodes, nodeLimit))
    }

    /// Arama hiç başlayamasa bile makul bir sıralama: durağan değer eksi rakibin en iyi alışı.
    private func quickRoots() -> [RootMove] {
        let n = board.generate(moves, checkers: board.checkers(), noisy: false)
        var out: [RootMove] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            let m = moves[i]
            board.make(m)
            let checkers = board.checkers()
            let replies = moves + n
            let count = board.generate(replies, checkers: checkers, noisy: false)
            let score: Int
            if count == 0 { score = checkers != 0 ? Self.mate - 1 : 0 }
            else if isDraw(checkers) { score = 0 }
            else {
                var threat = 0
                for j in 0..<count where isNoisy(replies[j]) { threat = max(threat, board.exchange(replies[j])) }
                score = -evaluator.evaluate() - threat
            }
            board.unmake(m)
            out.append(RootMove(move: m, score: score, pv: [m]))
        }
        return sorted(out)
    }

    private func sorted(_ roots: [RootMove]) -> [RootMove] {
        roots.enumerated().sorted { ($0.element.score, $1.offset) > ($1.element.score, $0.offset) }.map(\.element)
    }

    /// Bir derinliği arar; tamamlanırsa true. Yarım kalan yinelemeden yalnızca güvenilir sonuçlar alınır.
    private func iterate(_ roots: inout [RootMove], wanted: Int, depth: Int) -> Bool {
        var done: [RootMove] = [], rest: [RootMove] = []
        for (i, root) in roots.enumerated() {
            var result = root
            board.make(root.move)
            let checkers = board.checkers()
            var isLine = true
            if i < wanted {
                // Kesin skor gereken satır: önceki skorun çevresinde daralan pencere
                var delta = 30
                let narrow = depth >= 5 && abs(root.score) < 5_000
                var low = narrow ? root.score - delta : -Self.infinity
                var high = narrow ? root.score + delta : Self.infinity
                while true {
                    result.score = -negamax(-high, -low, depth - 1, 1, checkers, root.move, true)
                    if counters.pointee.stopped { break }
                    delta *= 4
                    if result.score <= low, low > -Self.infinity { low = delta > 1000 ? -Self.infinity : result.score - delta }
                    else if result.score >= high, high < Self.infinity { high = delta > 1000 ? Self.infinity : result.score + delta }
                    else { break }
                }
            } else {
                let bound = done[wanted - 1].score
                var reduction = 0
                if depth >= 3, checkers == 0, !isNoisy(root.move, made: true) {
                    reduction = max(0, board.t.reductions[min(depth, 63) * 64 + min(i, 63)] - 1)
                }
                var score = -negamax(-bound - 1, -bound, depth - 1 - reduction, 1, checkers, root.move, true)
                if score > bound, reduction > 0, !counters.pointee.stopped {
                    score = -negamax(-bound - 1, -bound, depth - 1, 1, checkers, root.move, true)
                }
                isLine = score > bound
                if isLine, !counters.pointee.stopped {
                    score = -negamax(-Self.infinity, -bound, depth - 1, 1, checkers, root.move, true)
                    isLine = score > bound
                }
                if isLine { result.score = score }
            }
            board.unmake(root.move)
            if counters.pointee.stopped {
                if wanted == 1, let best = done.first {
                    roots = [best] + roots.filter { $0.move != best.move }
                }
                return false
            }
            if isLine {
                result.pv = [root.move] + (0..<pvLength[1]).map { pv[EngineBoard.maxPly + $0] }
                let at = done.firstIndex { $0.score < result.score } ?? done.count
                done.insert(result, at: at)
                if done.count > wanted { rest.insert(done.removeLast(), at: 0) }
            } else { rest.append(result) }
        }
        roots = done + rest
        return true
    }

    // MARK: Yardımcılar

    private func check() {
        let c = counters
        if c.pointee.nodes >= nodeLimit || DispatchTime.now().uptimeNanoseconds >= deadline || isCancelled() {
            c.pointee.stopped = true
        }
        c.pointee.nextCheck = min(c.pointee.nodes + 1024, nodeLimit)
    }

    @inline(__always) private func isNoisy(_ m: EngineMove) -> Bool {
        board.squares[m.toSquare] != EngineBoard.empty || m.promotionKind == 4 || (m.isSpecial && (m.fromSquare ^ m.toSquare) & 1 == 1)
    }
    /// Hamle tahtada yapılmışken
    private func isNoisy(_ m: EngineMove, made: Bool) -> Bool {
        board.state.captured != EngineBoard.empty || m.promotionKind == 4 || (m.isSpecial && (m.fromSquare ^ m.toSquare) & 1 == 1)
    }

    private func isDraw(_ checkers: Bitboard) -> Bool {
        if board.isInsufficientMaterial() || board.isRepetition() { return true }
        guard board.state.halfmoves >= 100 else { return false }
        // 50 hamle dolduğunda mat önceliklidir.
        return checkers == 0 || hasLegalMove(checkers)
    }
    private func hasLegalMove(_ checkers: Bitboard) -> Bool {
        withUnsafeTemporaryAllocation(of: EngineMove.self, capacity: EngineBoard.maxMoves) {
            board.generate($0.baseAddress!, checkers: checkers, noisy: false) > 0
        }
    }

    @inline(__always) private func probe(_ key: UInt64) -> TableEntry? {
        let i = Int(truncatingIfNeeded: key) & tableMask & ~1
        if table[i].key == key, table[i].tag != 0 { return table[i] }
        if table[i + 1].key == key, table[i + 1].tag != 0 { return table[i + 1] }
        return nil
    }
    @inline(__always) private func store(_ key: UInt64, _ score: Int, _ move: EngineMove, _ depth: Int, _ bound: UInt8, _ ply: Int) {
        var slot = table + (Int(truncatingIfNeeded: key) & tableMask & ~1)
        // İlk yuva derinliği korur, ikincisi hep yazılır.
        let first = slot.pointee
        if first.key != key, first.tag >> 2 == generation, Int(first.depth) > depth { slot += 1 }
        var kept = move
        if kept == 0, slot.pointee.key == key { kept = slot.pointee.move }
        let stored = score > Self.mateBound ? score + ply : score < -Self.mateBound ? score - ply : score
        slot.pointee = TableEntry(key: key, score: Int32(truncatingIfNeeded: stored), move: kept,
                                  depth: Int8(truncatingIfNeeded: max(0, min(depth, 127))), tag: generation << 2 | bound)
    }
    @inline(__always) private func fromTable(_ score: Int32, _ ply: Int) -> Int {
        let s = Int(score)
        return s > Self.mateBound ? s - ply : s < -Self.mateBound ? s + ply : s
    }

    /// Kalan hamlelerden en yüksek puanlısını `i` konumuna getirir.
    @inline(__always) private func pick(_ i: Int, _ end: Int) -> EngineMove {
        var best = i, value = ranks[i], j = i + 1
        while j < end {
            if ranks[j] > value { value = ranks[j]; best = j }
            j &+= 1
        }
        if best != i {
            let m = moves[best]
            moves[best] = moves[i]; ranks[best] = ranks[i]
            moves[i] = m; ranks[i] = value
        }
        return moves[i]
    }

    /// En değerli kurban, en ucuz saldıran
    @inline(__always) private func captureRank(_ m: EngineMove) -> Int32 {
        let victim = board.squares[m.toSquare]
        let gain = EngineBoard.exchangeValue(victim) + EngineBoard.exchangeValue(m.promotionKind)
            + (m.isSpecial ? 100 : 0)
        let mover = board.squares[m.fromSquare]
        return Int32(truncatingIfNeeded: gain * 8 - (mover >= 6 ? mover - 6 : mover) * 10)
    }

    @inline(__always) private func adjustHistory(_ index: Int, _ bonus: Int32) {
        history[index] += bonus - history[index] * abs(bonus) / 16_384
    }

    // MARK: Arama

    /// `checkers`: sırası gelen tarafa şah çeken taşlar. `last`: konuma getiren hamle (0 = boş hamle).
    private func negamax(_ alphaIn: Int, _ betaIn: Int, _ depthIn: Int, _ ply: Int, _ checkers: Bitboard,
                         _ last: EngineMove, _ allowNull: Bool, _ base: Int = 512) -> Int {
        pvLength[ply] = 0
        let c = counters
        let inCheck = checkers != 0
        var depth = depthIn
        if inCheck, ply < 2 * c.pointee.rootDepth { depth = max(depth, 0) + 1 }
        if depth <= 0 { return quiesce(alphaIn, betaIn, ply, checkers, base) }

        c.pointee.nodes &+= 1
        if c.pointee.nodes >= c.pointee.nextCheck { check() }
        if c.pointee.stopped { return 0 }
        if isDraw(checkers) { return 0 }
        if ply >= Self.plyLimit || base + EngineBoard.maxMoves > Self.stackSize { return evaluator.evaluate() }

        // Daha kısa mat bilindikten sonra daha uzunu aranmaz.
        var alpha = max(alphaIn, -Self.mate + ply)
        let beta = min(betaIn, Self.mate - ply - 1)
        if alpha >= beta { return alpha }
        let isPV = beta - alpha > 1

        let state = board.state
        let key = state.key
        let entry = probe(key)
        let tableMove = entry?.move ?? 0
        if let entry, !isPV, Int(entry.depth) >= depth, state.halfmoves < 90 {
            let s = fromTable(entry.score, ply), bound = entry.tag & 3
            if bound == Self.exact || (bound == Self.lower && s >= beta) || (bound == Self.upper && s <= alpha) { return s }
        }

        let us = board.side
        let standing = inCheck ? -Self.infinity : evaluator.evaluate()
        evals[ply] = standing
        let improving = !inCheck && (ply < 2 || standing > evals[ply - 2])

        if !isPV, !inCheck, abs(beta) < Self.mateBound {
            // Ters boşluk budaması
            if depth <= 6, standing - 85 * (depth - (improving ? 1 : 0)) >= beta { return standing }
            // Boş hamle: rakibe bedava hamle versek bile iyiyse kes
            if allowNull, depth >= 3, standing >= beta, board.hasPieces(us) {
                let r = 3 + depth / 4 + min((standing - beta) / 200, 2)
                board.makeNull()
                let score = -negamax(-beta, -beta + 1, depth - 1 - r, ply + 1, 0, 0, false, base)
                board.unmakeNull()
                if c.pointee.stopped { return 0 }
                if score >= beta { return score > Self.mateBound ? beta : score }
            }
        }
        // Yön gösterecek hamle yoksa önce sığ ara
        if tableMove == 0, depth >= 5 { depth -= 1 }

        let end = base + board.generate(moves + base, checkers: checkers, noisy: false)
        if end == base { return inCheck ? -Self.mate + ply : 0 }

        let killer1 = killers[2 * ply], killer2 = killers[2 * ply + 1]
        let replySlot = last == 0 ? 12 * 64 : board.squares[last.toSquare] * 64 + last.toSquare
        let reply = last == 0 ? 0 : replies[replySlot]
        for i in base..<end {
            let m = moves[i]
            let rank: Int32
            if m == tableMove { rank = .max }
            else if isNoisy(m) { rank = captureRank(m) + (board.exchange(m) >= 0 ? 1_000_000 : -1_000_000) }
            else if m == killer1 { rank = 900_000 }
            else if m == killer2 { rank = 800_000 }
            else if m == reply { rank = 700_000 }
            else { rank = history[us * 4096 + Int(m & 4095)] - (m.promotionKind != 0 ? 500_000 : 0) }
            ranks[i] = rank
        }

        var best = -Self.infinity, bestMove: EngineMove = 0
        var bound = Self.upper
        var searched = 0
        for i in base..<end {
            let m = pick(i, end)
            let rank = ranks[i]
            let noisy = isNoisy(m)
            board.make(m)
            let gives = board.checkers()

            if searched > 0, !isPV, !inCheck, gives == 0, best > -Self.mateBound {
                var prune = false
                if noisy {
                    prune = depth <= 4 && rank < -900_000
                } else {
                    prune = (depth <= 6 && searched >= 4 + depth * depth / (improving ? 1 : 2))
                        || (depth <= 5 && standing + 90 + 95 * depth <= alpha)
                }
                if prune { board.unmake(m); searched += 1; continue }
            }

            var score: Int
            if searched == 0 {
                score = -negamax(-beta, -alpha, depth - 1, ply + 1, gives, m, true, end)
            } else {
                var r = 0
                if depth >= 3, searched >= 2, gives == 0, !noisy || rank < 0 {
                    r = board.t.reductions[min(depth, 63) * 64 + min(searched, 63)]
                    if isPV { r -= 1 }
                    if improving { r -= 1 }
                    if inCheck { r -= 1 }
                    if !noisy { r -= rank >= 700_000 ? 1 : Int(rank) / 7_000 }
                    r = min(max(r, 0), depth - 2)
                }
                score = -negamax(-alpha - 1, -alpha, depth - 1 - r, ply + 1, gives, m, true, end)
                if r > 0, score > alpha {
                    score = -negamax(-alpha - 1, -alpha, depth - 1, ply + 1, gives, m, true, end)
                }
                if score > alpha, score < beta {
                    score = -negamax(-beta, -alpha, depth - 1, ply + 1, gives, m, true, end)
                }
            }
            board.unmake(m)
            if c.pointee.stopped { return 0 }
            searched += 1

            if score > best {
                best = score
                if score > alpha {
                    alpha = score
                    bestMove = m
                    bound = Self.exact
                    if isPV { extendPV(m, ply) }
                    if score >= beta {
                        bound = Self.lower
                        if !noisy {
                            if killer1 != m { killers[2 * ply + 1] = killer1; killers[2 * ply] = m }
                            replies[replySlot] = m
                            let bonus = Int32(min(depth * depth * 16, 1600))
                            adjustHistory(us * 4096 + Int(m & 4095), bonus)
                            for j in base..<i where !isNoisy(moves[j]) {
                                adjustHistory(us * 4096 + Int(moves[j] & 4095), -bonus)
                            }
                        }
                        break
                    }
                }
            }
        }
        store(key, best, bestMove, depth, bound, ply)
        return best
    }

    @inline(__always) private func extendPV(_ m: EngineMove, _ ply: Int) {
        let row = pv + ply * EngineBoard.maxPly, next = row + EngineBoard.maxPly
        let n = min(pvLength[ply + 1], EngineBoard.maxPly - 1)
        row[0] = m
        for j in 0..<n { row[j + 1] = next[j] }
        pvLength[ply] = n + 1
    }

    /// Yalnızca almalar ve terfiler; şah altındaysa bütün kaçışlar.
    private func quiesce(_ alphaIn: Int, _ beta: Int, _ ply: Int, _ checkers: Bitboard, _ base: Int) -> Int {
        pvLength[ply] = 0
        let c = counters
        c.pointee.nodes &+= 1
        if c.pointee.nodes >= c.pointee.nextCheck { check() }
        if c.pointee.stopped || isDraw(checkers) { return 0 }
        if ply >= Self.plyLimit || base + EngineBoard.maxMoves > Self.stackSize { return evaluator.evaluate() }

        let isPV = beta - alphaIn > 1
        let state = board.state
        let entry = probe(state.key)
        if let entry, !isPV, state.halfmoves < 90 {
            let s = fromTable(entry.score, ply), kind = entry.tag & 3
            if kind == Self.exact || (kind == Self.lower && s >= beta) || (kind == Self.upper && s <= alphaIn) { return s }
        }

        var alpha = alphaIn
        let inCheck = checkers != 0
        var best = -Self.mate + ply
        var standing = best
        if !inCheck {
            standing = evaluator.evaluate()
            best = standing
            if best >= beta { return best }
            alpha = max(alpha, best)
        }
        let end = base + board.generate(moves + base, checkers: checkers, noisy: !inCheck)
        let tableMove = entry?.move ?? 0
        for i in base..<end {
            let m = moves[i]
            ranks[i] = m == tableMove ? .max : isNoisy(m) ? 1_000_000 + captureRank(m)
                : history[board.side * 4096 + Int(m & 4095)]
        }
        var bestMove: EngineMove = 0
        for i in base..<end {
            let m = pick(i, end)
            if !inCheck {
                // Kazancı alfa'ya yetişmeyecek ya da zarar ettiren almalar
                let gain = EngineBoard.exchangeValue(board.squares[m.toSquare]) + (m.isSpecial ? 100 : 0)
                    + (m.promotionKind != 0 ? 850 : 0)
                if standing + gain + 180 <= alpha { best = max(best, standing + gain + 180); continue }
                if board.exchange(m) < 0 { continue }
            }
            board.make(m)
            let score = -quiesce(-beta, -alpha, ply + 1, board.checkers(), end)
            board.unmake(m)
            if c.pointee.stopped { return 0 }
            if score > best {
                best = score
                if score > alpha {
                    alpha = score
                    bestMove = m
                    if isPV { extendPV(m, ply) }
                    if score >= beta { break }
                }
            }
        }
        store(state.key, best, bestMove, 0, best >= beta ? Self.lower : best > alphaIn ? Self.exact : Self.upper, ply)
        return best
    }
}
