/// 0-5 kaynak, 6-11 hedef, 12-14 terfi türü (0 = yok), 15 rok/geçerken alma.
typealias EngineMove = UInt16

extension UInt16 {
    @inline(__always) var fromSquare: Int { Int(self & 63) }
    @inline(__always) var toSquare: Int { Int((self >> 6) & 63) }
    @inline(__always) var promotionKind: Int { Int((self >> 12) & 7) }
    @inline(__always) var isSpecial: Bool { self & 0x8000 != 0 }
    @inline(__always) init(from: Int, to: Int, promotion: Int = 0, special: Bool = false) {
        self = UInt16(truncatingIfNeeded: from | to << 6 | promotion << 12 | (special ? 0x8000 : 0))
    }
    var publicMove: Move {
        Move(from: Square(fromSquare), to: Square(toSquare), promotion: promotionKind == 0 ? nil : PieceKind(rawValue: promotionKind))
    }
}

/// Geri alınamayan bilgiler; her hamlede yığına yenisi eklenir.
struct BoardState {
    var key: UInt64 = 0
    var pawnKey: UInt64 = 0
    var middle = 0
    var end = 0
    var phase = 0
    var castling = 0
    var enPassant = -1
    var halfmoves = 0
    /// Boş hamleden (veya bilinen geçmişin başından) beri yarım hamle sayısı
    var reversible = 0
    var captured = 12
}

/// Bitboard + posta kutusu tahta. Taş kodu: renk * 6 + tür, boş = 12.
/// Yalnızca sabit işaretçiler taşır; kopyası aynı tahtayı gösterir. Sahibi `free()` çağırır.
struct EngineBoard {
    static let maxPly = 128
    /// Tek konumda üretilebilecek hamle sayısının güvenli üst sınırı (olağandışı FEN'ler dahil)
    static let maxMoves = 1200
    static let maxHistory = 256
    static let empty = 12

    let t = EngineTables.shared
    let pieces: UnsafeMutablePointer<Bitboard>
    let colors: UnsafeMutablePointer<Bitboard>
    let squares: UnsafeMutablePointer<Int>
    let states: UnsafeMutablePointer<BoardState>
    /// Oyun geçmişi + arama yolu anahtarları
    let keys: UnsafeMutablePointer<UInt64>
    /// [0] hamle sırası, [1] yığın tepesi, [2] kökün `keys` içindeki yeri
    let registers: UnsafeMutablePointer<Int>

    init() {
        pieces = .allocate(capacity: 13); pieces.initialize(repeating: 0, count: 13)
        colors = .allocate(capacity: 2); colors.initialize(repeating: 0, count: 2)
        squares = .allocate(capacity: 64); squares.initialize(repeating: Self.empty, count: 64)
        states = .allocate(capacity: Self.maxPly + 2); states.initialize(repeating: BoardState(), count: Self.maxPly + 2)
        let n = Self.maxHistory + Self.maxPly + 2
        keys = .allocate(capacity: n); keys.initialize(repeating: 0, count: n)
        registers = .allocate(capacity: 3); registers.initialize(repeating: 0, count: 3)
    }
    func free() {
        pieces.deallocate(); colors.deallocate(); squares.deallocate()
        states.deallocate(); keys.deallocate(); registers.deallocate()
    }

    @inline(__always) var side: Int { registers[0] }
    @inline(__always) var state: BoardState { states[registers[1]] }
    @inline(__always) var occupied: Bitboard { colors[0] | colors[1] }
    @inline(__always) func kingSquare(_ c: Int) -> Int { pieces[c * 6 + 5].trailingZeroBitCount & 63 }
    /// Piyon ve şah dışında taşı var mı
    @inline(__always) func hasPieces(_ c: Int) -> Bool { colors[c] & ~(pieces[c * 6] | pieces[c * 6 + 5]) != 0 }

    // MARK: Kurulum

    func load(_ p: Position, history: [Position] = []) {
        pieces.update(repeating: 0, count: 13)
        colors.update(repeating: 0, count: 2)
        squares.update(repeating: Self.empty, count: 64)
        var s = BoardState()
        for (i, piece) in p.board.enumerated() {
            if let piece { place(piece.color.rawValue * 6 + piece.kind.rawValue, i, &s) }
        }
        s.castling = p.castling.rawValue
        s.enPassant = p.enPassant?.index ?? -1
        s.halfmoves = p.halfmoveClock
        s.key = Self.key(p, t)
        let past = history.last == p ? history.dropLast() : history[...]
        let known = past.suffix(min(p.halfmoveClock, Self.maxHistory))
        for (i, h) in known.enumerated() { keys[i] = Self.key(h, t) }
        s.reversible = known.count
        keys[known.count] = s.key
        states[0] = s
        registers[0] = p.sideToMove.rawValue
        registers[1] = 0
        registers[2] = known.count
    }

    static func key(_ p: Position, _ t: EngineTables) -> UInt64 {
        var k = t.castlingKeys[p.castling.rawValue]
        for (i, piece) in p.board.enumerated() {
            if let piece { k ^= t.pieceKeys[(piece.color.rawValue * 6 + piece.kind.rawValue) * 64 + i] }
        }
        if let e = p.enPassant { k ^= t.enPassantKeys[e.file] }
        return p.sideToMove == .black ? k ^ t.sideKey : k
    }

    @inline(__always) private func toggle(_ piece: Int, _ mask: Bitboard) {
        pieces[piece] ^= mask
        colors[piece >= 6 ? 1 : 0] ^= mask
    }
    @inline(__always) private func account(_ piece: Int, _ i: Int, _ sign: Int, _ s: inout BoardState) {
        let k = t.pieceKeys[piece * 64 + i]
        s.key ^= k
        if piece == 0 || piece == 6 { s.pawnKey ^= k }
        s.middle &+= sign &* t.middle[piece * 64 + i]
        s.end &+= sign &* t.end[piece * 64 + i]
        s.phase &+= sign &* Self.phaseWeight(piece)
    }
    @inline(__always) private static func phaseWeight(_ piece: Int) -> Int {
        // P N B R Q K → 0 1 1 2 4 0
        (0x042110 &>> ((piece >= 6 ? piece - 6 : piece) &* 4)) & 15
    }
    @inline(__always) private func place(_ piece: Int, _ i: Int, _ s: inout BoardState) {
        toggle(piece, bit(i)); squares[i] = piece
        account(piece, i, 1, &s)
    }
    @inline(__always) private func lift(_ piece: Int, _ i: Int, _ s: inout BoardState) {
        toggle(piece, bit(i)); squares[i] = Self.empty
        account(piece, i, -1, &s)
    }

    // MARK: Hamle yap / geri al

    func make(_ m: EngineMove) {
        let us = registers[0], top = registers[1]
        var s = states[top]
        let from = m.fromSquare, to = m.toSquare
        let piece = squares[from], captured = squares[to]
        if s.enPassant >= 0 { s.key ^= t.enPassantKeys[s.enPassant & 7]; s.enPassant = -1 }
        s.halfmoves &+= 1
        s.reversible &+= 1
        s.captured = captured
        if captured != Self.empty { lift(captured, to, &s); s.halfmoves = 0 }
        lift(piece, from, &s)
        place(m.promotionKind == 0 ? piece : us * 6 + m.promotionKind, to, &s)
        if piece == us * 6 {
            s.halfmoves = 0
            if m.isSpecial {
                lift((1 - us) * 6, to ^ 8, &s)
            } else if abs(from - to) == 16 {
                let ep = (from + to) >> 1
                // Position ile aynı: yalnızca yasal bir geçerken alma varsa
                if canCaptureEnPassant(on: ep, by: 1 - us) {
                    s.enPassant = ep
                    s.key ^= t.enPassantKeys[ep & 7]
                }
            }
        } else if m.isSpecial {
            let (a, b) = to > from ? (to + 1, to - 1) : (to - 2, to + 1)
            lift(us * 6 + 3, a, &s); place(us * 6 + 3, b, &s)
        }
        let rights = s.castling & t.castlingMask[from] & t.castlingMask[to]
        if rights != s.castling {
            s.key ^= t.castlingKeys[s.castling] ^ t.castlingKeys[rights]
            s.castling = rights
        }
        s.key ^= t.sideKey
        push(s)
    }

    /// İki kare süren piyon tahtadayken `them` onu yasal olarak geçerken alabilir mi?
    private func canCaptureEnPassant(on ep: Int, by them: Int) -> Bool {
        var takers = t.pawn[(1 - them) * 64 + ep] & pieces[them * 6]
        let king = kingSquare(them), victim = bit(ep ^ 8)
        while takers != 0 {
            let after = (occupied ^ bit(popSquare(&takers)) ^ victim) | bit(ep)
            if attackers(king, after) & colors[1 - them] & ~victim == 0 { return true }
        }
        return false
    }

    func unmake(_ m: EngineMove) {
        let captured = states[registers[1]].captured
        registers[1] -= 1
        registers[0] ^= 1
        let us = registers[0], from = m.fromSquare, to = m.toSquare
        let now = squares[to]
        let piece = m.promotionKind == 0 ? now : us * 6
        toggle(now, bit(to)); toggle(piece, bit(from))
        squares[from] = piece
        squares[to] = captured
        if captured != Self.empty { toggle(captured, bit(to)) }
        guard m.isSpecial else { return }
        if piece == us * 6 {
            let pawn = (1 - us) * 6
            toggle(pawn, bit(to ^ 8)); squares[to ^ 8] = pawn
        } else {
            let (a, b) = to > from ? (to + 1, to - 1) : (to - 2, to + 1)
            toggle(us * 6 + 3, bit(a) | bit(b))
            squares[a] = us * 6 + 3; squares[b] = Self.empty
        }
    }

    func makeNull() {
        var s = states[registers[1]]
        if s.enPassant >= 0 { s.key ^= t.enPassantKeys[s.enPassant & 7]; s.enPassant = -1 }
        s.key ^= t.sideKey
        s.halfmoves &+= 1
        s.reversible = 0
        s.captured = Self.empty
        push(s)
    }
    func unmakeNull() { registers[1] -= 1; registers[0] ^= 1 }

    @inline(__always) private func push(_ s: BoardState) {
        registers[1] += 1
        registers[0] ^= 1
        states[registers[1]] = s
        keys[registers[2] + registers[1]] = s.key
    }

    // MARK: Beraberlik

    /// Arama yolundaki ilk tekrar ya da oyun geçmişiyle birlikte üçüncü tekrar.
    func isRepetition() -> Bool {
        let s = state
        let span = min(s.halfmoves, s.reversible)
        if span < 4 { return false }
        let root = registers[2], now = root + registers[1]
        var seen = 0, i = now - 4
        let last = max(0, now - span)
        while i >= last {
            if keys[i] == s.key {
                seen += 1
                if i > root || seen == 2 { return true }
            }
            i -= 2
        }
        return false
    }

    /// Position.isInsufficientMaterial ile aynı kural.
    @inline(__always) func isInsufficientMaterial() -> Bool {
        if pieces[0] | pieces[6] | pieces[3] | pieces[9] | pieces[4] | pieces[10] != 0 { return false }
        let minors = occupied & ~(pieces[5] | pieces[11])
        if minors & (minors &- 1) == 0 { return true }
        if pieces[1] | pieces[7] != 0 { return false }
        let light: Bitboard = 0x55AA_55AA_55AA_55AA
        return minors & light == 0 || minors & ~light == 0
    }

    // MARK: Saldırılar

    @inline(__always) private func slide(_ s: Int, _ occ: Bitboard, _ mask: Bitboard) -> Bitboard {
        let o = occ & mask, b = bit(s)
        let up = o &- (b &<< 1)
        let down = (o.byteSwapped &- (b.byteSwapped &<< 1)).byteSwapped
        return (up ^ down) & mask
    }
    @inline(__always) func bishopAttacks(_ s: Int, _ occ: Bitboard) -> Bitboard {
        slide(s, occ, t.diagonal[s]) | slide(s, occ, t.antiDiagonal[s])
    }
    @inline(__always) func rookAttacks(_ s: Int, _ occ: Bitboard) -> Bitboard {
        let shift = UInt64(truncatingIfNeeded: s & 56)
        let inner = Int(truncatingIfNeeded: (occ &>> (shift &+ 1)) & 63)
        return slide(s, occ, t.fileLine[s]) | Bitboard(t.rankAttacks[(s & 7) &* 64 &+ inner]) &<< shift
    }
    /// Verilen dolulukla kareye saldıran iki renkten tüm taşlar
    @inline(__always) func attackers(_ s: Int, _ occ: Bitboard) -> Bitboard {
        let queens = pieces[4] | pieces[10]
        return t.pawn[64 + s] & pieces[0] | t.pawn[s] & pieces[6]
            | t.knight[s] & (pieces[1] | pieces[7])
            | t.king[s] & (pieces[5] | pieces[11])
            | bishopAttacks(s, occ) & (pieces[2] | pieces[8] | queens)
            | rookAttacks(s, occ) & (pieces[3] | pieces[9] | queens)
    }
    /// Sırası gelen tarafın şahına şah çeken taşlar
    @inline(__always) func checkers() -> Bitboard { attackers(kingSquare(side), occupied) & colors[1 - side] }

    // MARK: Hamle üretimi (tamamen yasal)

    /// `noisy`: yalnızca almalar ve vezire terfi. `out` en az `maxMoves` kapasiteli olmalı.
    func generate(_ out: UnsafeMutablePointer<EngineMove>, checkers: Bitboard, noisy: Bool) -> Int {
        let us = side, them = 1 - us, occ = occupied, foes = colors[them]
        let ksq = kingSquare(us)
        var n = 0
        @inline(__always) func add(_ from: Int, _ targets: Bitboard) {
            var b = targets
            while b != 0 { out[n] = EngineMove(from: from, to: popSquare(&b)); n &+= 1 }
        }
        let wanted = noisy ? foes : ~colors[us]

        var steps = t.king[ksq] & wanted
        let withoutKing = occ ^ bit(ksq)
        while steps != 0 {
            let to = popSquare(&steps)
            if attackers(to, withoutKing) & foes == 0 { out[n] = EngineMove(from: ksq, to: to); n &+= 1 }
        }
        if checkers & (checkers &- 1) != 0 { return n }

        // Şah altındaysa: şah çekeni al ya da araya gir
        let evasion = checkers == 0 ? ~0 : checkers | t.between[ksq * 64 + checkers.trailingZeroBitCount]

        // Açmazdaki taşlar
        var pinned: Bitboard = 0
        let queens = pieces[them * 6 + 4]
        var snipers = bishopAttacks(ksq, foes) & (pieces[them * 6 + 2] | queens)
            | rookAttacks(ksq, foes) & (pieces[them * 6 + 3] | queens)
        while snipers != 0 {
            let blockers = t.between[ksq * 64 + popSquare(&snipers)] & occ
            if blockers & (blockers &- 1) == 0 { pinned |= blockers & colors[us] }
        }
        @inline(__always) func pinMask(_ from: Int) -> Bitboard { pinned & bit(from) == 0 ? ~0 : t.line[ksq * 64 + from] }

        let targets = wanted & evasion
        var b = pieces[us * 6 + 1] & ~pinned
        while b != 0 { let s = popSquare(&b); add(s, t.knight[s] & targets) }
        b = pieces[us * 6 + 2] | pieces[us * 6 + 4]
        while b != 0 { let s = popSquare(&b); add(s, bishopAttacks(s, occ) & targets & pinMask(s)) }
        b = pieces[us * 6 + 3] | pieces[us * 6 + 4]
        while b != 0 { let s = popSquare(&b); add(s, rookAttacks(s, occ) & targets & pinMask(s)) }

        // Piyonlar
        let up = us == 0 ? 8 : -8, startRank = us == 0 ? 1 : 6, lastRank = us == 0 ? 6 : 1
        let ep = state.enPassant
        b = pieces[us * 6]
        while b != 0 {
            let s = popSquare(&b), rank = s >> 3
            let allowed = evasion & pinMask(s)
            var to = t.pawn[us * 64 + s] & foes & allowed
            let one = s + up
            if occ & bit(one) == 0 {
                if !noisy || rank == lastRank { to |= bit(one) & allowed }
                if !noisy, rank == startRank, occ & bit(one + up) == 0 { to |= bit(one + up) & allowed }
            }
            if rank == lastRank {
                while to != 0 {
                    let q = popSquare(&to)
                    out[n] = EngineMove(from: s, to: q, promotion: 4); n &+= 1
                    if !noisy {
                        for k in 1...3 { out[n] = EngineMove(from: s, to: q, promotion: k); n &+= 1 }
                    }
                }
            } else { add(s, to) }
            if ep >= 0, t.pawn[us * 64 + s] & bit(ep) != 0 {
                let victim = bit(ep ^ 8)
                let after = (occ ^ bit(s) ^ victim) | bit(ep)
                if attackers(ksq, after) & foes & ~victim == 0 {
                    out[n] = EngineMove(from: s, to: ep, special: true); n &+= 1
                }
            }
        }

        if !noisy, checkers == 0 {
            let rights = state.castling >> (us * 2)
            if rights & 1 != 0, occ & (bit(ksq + 1) | bit(ksq + 2)) == 0,
               attackers(ksq + 1, occ) & foes == 0, attackers(ksq + 2, occ) & foes == 0 {
                out[n] = EngineMove(from: ksq, to: ksq + 2, special: true); n &+= 1
            }
            if rights & 2 != 0, occ & (bit(ksq - 1) | bit(ksq - 2) | bit(ksq - 3)) == 0,
               attackers(ksq - 1, occ) & foes == 0, attackers(ksq - 2, occ) & foes == 0 {
                out[n] = EngineMove(from: ksq, to: ksq - 2, special: true); n &+= 1
            }
        }
        return n
    }

    // MARK: Takas hesabı

    @inline(__always) static func exchangeValue(_ piece: Int) -> Int {
        switch piece >= 6 && piece < 12 ? piece - 6 : piece {
        case 0: return 100
        case 1: return 320
        case 2: return 330
        case 3: return 500
        case 4: return 950
        case 5: return 20_000
        default: return 0
        }
    }

    /// Hedef karedeki takasların net kazancı (santipiyon).
    func exchange(_ m: EngineMove) -> Int {
        let from = m.fromSquare, to = m.toSquare
        var mover = squares[from]
        if m.isSpecial { return mover == side * 6 ? 100 : 0 }
        var occ = occupied ^ bit(from)
        var first = Self.exchangeValue(squares[to])
        if m.promotionKind != 0 {
            first += Self.exchangeValue(m.promotionKind) - 100
            mover = side * 6 + m.promotionKind
        }
        let diagonals = pieces[2] | pieces[8] | pieces[4] | pieces[10]
        let straights = pieces[3] | pieces[9] | pieces[4] | pieces[10]
        // En fazla 32 taş aynı kareye saldırabilir; olağandışı konumlarda döngü erken biter.
        return withUnsafeTemporaryAllocation(of: Int.self, capacity: 34) { gain in
            gain[0] = first
            var depth = 0, turn = 1 - side
            var on = Self.exchangeValue(mover)
            var all = attackers(to, occ) & occ
            while depth < 32 {
                let own = all & colors[turn]
                if own == 0 { break }
                var kind = 0
                while kind < 5, own & pieces[turn * 6 + kind] == 0 { kind += 1 }
                let set = own & pieces[turn * 6 + kind]
                // Şah, savunulan taşı alamaz
                if kind == 5, all & colors[1 - turn] != 0 { break }
                depth += 1
                gain[depth] = on - gain[depth - 1]
                on = Self.exchangeValue(kind)
                occ ^= set & (~set &+ 1)
                all |= bishopAttacks(to, occ) & diagonals | rookAttacks(to, occ) & straights
                all &= occ
                turn = 1 - turn
            }
            while depth > 0 {
                gain[depth - 1] = -max(-gain[depth - 1], gain[depth])
                depth -= 1
            }
            return gain[0]
        }
    }

    // MARK: Sınama

    func perft(_ depth: Int) -> Int {
        let list = UnsafeMutablePointer<EngineMove>.allocate(capacity: Self.maxMoves)
        defer { list.deallocate() }
        let n = generate(list, checkers: checkers(), noisy: false)
        if depth <= 1 { return n }
        var total = 0
        for i in 0..<n { make(list[i]); total += perft(depth - 1); unmake(list[i]) }
        return total
    }
}
