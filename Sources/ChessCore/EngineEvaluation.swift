/// Piyon yapısı önbelleği. Yalnızca piyon anahtarına bağlı terimleri tutar.
struct PawnEntry {
    var key: UInt64 = 0
    var middle = 0
    var end = 0
    var passed: Bitboard = 0
}

/// Kademeli (orta oyun → oyun sonu) durağan değerlendirme.
/// Eşzamanlı kullanım çağıranın kilidiyle korunur.
struct EngineEvaluator: @unchecked Sendable {
    private static let pawnSlots = 1 << 14
    /// Mat skorlarıyla karışmaması için üst sınır
    static let limit = 30_000

    let board: EngineBoard
    private let pawnTable: UnsafeMutablePointer<PawnEntry>
    private let mobility: UnsafeMutablePointer<Int>

    init(board: EngineBoard) {
        self.board = board
        // Anahtar 0 piyonsuz konuma karşılık gelir; boş kayıt onun için de doğrudur.
        pawnTable = .allocate(capacity: Self.pawnSlots)
        pawnTable.initialize(repeating: PawnEntry(), count: Self.pawnSlots)
        // [tür * 64 + kare sayısı * 2] = orta oyun, oyun sonu
        mobility = .allocate(capacity: 5 * 64)
        mobility.initialize(repeating: 0, count: 5 * 64)
        for (kind, base, m, e) in [(1, 4, 5, 5), (2, 6, 5, 5), (3, 7, 3, 5), (4, 13, 1, 3)] {
            for n in 0..<32 {
                // İlk kareler daha değerlidir: sıkışmış taş ağır cezalanır.
                let cramped = n < 3 ? (3 - n) * 6 : 0
                mobility[kind * 64 + n * 2] = (n - base) * m - cramped
                mobility[kind * 64 + n * 2 + 1] = (n - base) * e - cramped
            }
        }
    }
    func free() { pawnTable.deallocate(); mobility.deallocate() }

    /// Hamle sırası olan tarafın gözünden santipiyon.
    func evaluate() -> Int {
        let b = board, t = b.t, s = b.state
        let pawns = pawnEntry(s.pawnKey)
        var mg = s.middle + pawns.middle, eg = s.end + pawns.end
        let occ = b.occupied
        let whitePawns = b.pieces[0], blackPawns = b.pieces[6]
        let whitePawnAttacks = (whitePawns & Self.notA) &<< 7 | (whitePawns & Self.notH) &<< 9
        let blackPawnAttacks = (blackPawns & Self.notA) &>> 9 | (blackPawns & Self.notH) &>> 7

        for us in 0..<2 {
            let sign = us == 0 ? 1 : -1
            let them = 1 - us, o = us * 6
            let ownPawns = b.pieces[o], foePawns = b.pieces[them * 6]
            let ownGuard = us == 0 ? whitePawnAttacks : blackPawnAttacks
            let foeGuard = us == 0 ? blackPawnAttacks : whitePawnAttacks
            let foeKing = b.kingSquare(them)
            let zone = t.king[foeKing] | bit(foeKing)
            let area = ~(ownPawns | b.pieces[o + 5] | foeGuard)
            var m = 0, e = 0, danger = 0, attackers = 0

            var set = b.pieces[o + 1]
            while set != 0 {
                let q = popSquare(&set)
                let a = t.knight[q]
                let n = (a & area).nonzeroBitCount
                m &+= mobility[64 + n * 2]; e &+= mobility[64 + n * 2 + 1]
                let hits = (a & zone).nonzeroBitCount
                if hits > 0 { danger &+= hits &* 3; attackers &+= 1 }
                // İleri karakol: piyonla korunan, piyonla kovulamayan at
                let rank = us == 0 ? q >> 3 : 7 - q >> 3
                if rank >= 3, rank <= 5, ownGuard & bit(q) != 0, t.passedMask[us * 64 + q] & t.adjacentFiles[q & 7] & foePawns == 0 {
                    m &+= 22; e &+= 12
                }
            }
            set = b.pieces[o + 2]
            if set & (set &- 1) != 0 { m &+= 26; e &+= 46 }
            while set != 0 {
                let q = popSquare(&set)
                // Vezirin arkasındaki açı da sayılır
                let a = b.bishopAttacks(q, occ ^ b.pieces[o + 4])
                let n = (a & area).nonzeroBitCount
                m &+= mobility[128 + n * 2]; e &+= mobility[128 + n * 2 + 1]
                let hits = (a & zone).nonzeroBitCount
                if hits > 0 { danger &+= hits &* 3; attackers &+= 1 }
            }
            set = b.pieces[o + 3]
            while set != 0 {
                let q = popSquare(&set)
                let a = b.rookAttacks(q, occ ^ b.pieces[o + 3] ^ b.pieces[o + 4] | bit(q))
                let n = (a & area).nonzeroBitCount
                m &+= mobility[192 + n * 2]; e &+= mobility[192 + n * 2 + 1]
                let hits = (a & zone).nonzeroBitCount
                if hits > 0 { danger &+= hits &* 4; attackers &+= 1 }
                let file = Self.fileA &<< UInt64(truncatingIfNeeded: q & 7)
                if ownPawns & file == 0 {
                    if foePawns & file == 0 { m &+= 26; e &+= 12 } else { m &+= 12; e &+= 8 }
                }
            }
            set = b.pieces[o + 4]
            while set != 0 {
                let q = popSquare(&set)
                let a = b.bishopAttacks(q, occ) | b.rookAttacks(q, occ)
                let n = (a & area).nonzeroBitCount
                m &+= mobility[256 + n * 2]; e &+= mobility[256 + n * 2 + 1]
                let hits = (a & zone).nonzeroBitCount
                if hits > 0 { danger &+= hits &* 6; attackers &+= 1 }
            }

            // Rakip şahın güvenliği: saldırı + eksik piyon kalkanı
            let foeQueenless = b.pieces[o + 4] == 0
            let exposure = shieldGaps(them, king: foeKing, pawns: foePawns)
            m &+= exposure &* (foeQueenless ? 4 : 11)
            if attackers > 1 {
                let units = danger &+ exposure &* 2
                m &+= min(units &* units / (foeQueenless ? 12 : 5), 520)
            }

            // Piyon tehdidi altındaki taşlar
            let threatened = ownGuard & b.colors[them] & ~(foePawns | b.pieces[them * 6 + 5])
            let n = threatened.nonzeroBitCount
            m &+= n &* 38; e &+= n &* 30

            // Geçer piyonlar: şah yakınlığı ve durak karesi
            var passed = pawns.passed & ownPawns
            let ownKing = b.kingSquare(us)
            while passed != 0 {
                let q = popSquare(&passed)
                let rank = us == 0 ? q >> 3 : 7 - q >> 3
                guard rank >= 3 else { continue }
                let stop = us == 0 ? q + 8 : q - 8
                let w = rank - 2
                e &+= (Self.distance(foeKing, stop) &* 5 &- Self.distance(ownKing, stop) &* 2) &* w
                if occ & bit(stop) != 0 { m &-= 5 &* w; e &-= 11 &* w }
                // Arkasında kendi kalesi
                if b.pieces[o + 3] & Self.fileA &<< UInt64(truncatingIfNeeded: q & 7) != 0 { e &+= 8 &* w }
            }
            mg &+= sign &* m; eg &+= sign &* e
        }

        eg = adjustEndgame(eg)
        let phase = min(s.phase, 24)
        // Sıfıra doğru yuvarlama renk simetrisini korur.
        var score = (mg &* phase &+ eg &* (24 - phase)) / 24
        if b.side == 1 { score = -score }
        return max(-Self.limit, min(Self.limit, score + 12))
    }

    private static let fileA: Bitboard = 0x0101_0101_0101_0101
    private static let notA: Bitboard = ~0x0101_0101_0101_0101
    private static let notH: Bitboard = ~0x8080_8080_8080_8080

    @inline(__always) private static func distance(_ a: Int, _ b: Int) -> Int {
        max(abs(a & 7 - b & 7), abs(a >> 3 - b >> 3))
    }

    /// 0 = sağlam kalkan; şah önündeki eksik piyonlar ve açık dikeylerle artar.
    @inline(__always) private func shieldGaps(_ c: Int, king: Int, pawns: Bitboard) -> Int {
        let file = min(max(king & 7, 1), 6), rank = king >> 3
        var gaps = 0
        for f in file - 1...file + 1 {
            let column = pawns & Self.fileA &<< UInt64(truncatingIfNeeded: f)
            let near = c == 0 ? column & ~0 &<< UInt64(truncatingIfNeeded: (rank &* 8) & 63)
                : column & ~0 &>> UInt64(truncatingIfNeeded: ((7 - rank) &* 8) & 63)
            if near == 0 { gaps &+= 3; continue }
            let closest = c == 0 ? near.trailingZeroBitCount >> 3 - rank : rank - (63 - near.leadingZeroBitCount) >> 3
            if closest > 1 { gaps &+= min(closest - 1, 2) }
        }
        return gaps
    }

    private func pawnEntry(_ key: UInt64) -> PawnEntry {
        let slot = pawnTable + Int(truncatingIfNeeded: key & UInt64(Self.pawnSlots - 1))
        if slot.pointee.key == key { return slot.pointee }
        var out = PawnEntry(key: key)
        let t = board.t
        for us in 0..<2 {
            let own = board.pieces[us * 6], foe = board.pieces[(1 - us) * 6]
            var m = 0, e = 0
            var set = own
            while set != 0 {
                let q = popSquare(&set), f = q & 7
                let rank = us == 0 ? q >> 3 : 7 - q >> 3
                let front = t.passedMask[us * 64 + q]
                let column = Self.fileA &<< UInt64(truncatingIfNeeded: f)
                let neighbours = own & t.adjacentFiles[f]
                let supported = t.pawn[(1 - us) * 64 + q] & own != 0
                let phalanx = neighbours & 0xFF &<< UInt64(truncatingIfNeeded: q & 56) != 0
                if own & front & column != 0 { m -= 9; e -= 20 }
                if neighbours == 0 { m -= foe & column == 0 ? 20 : 12; e -= 14 }
                else if supported || phalanx { m += 4 + 3 * rank; e += 2 + 3 * rank }
                else if neighbours & ~front & ~(0xFF &<< UInt64(truncatingIfNeeded: q & 56)) == 0 {
                    // Geri kalmış: arkasında destek verecek komşu yok
                    m -= foe & column == 0 ? 15 : 7; e -= 9
                }
                if foe & front == 0, own & front & column == 0 {
                    out.passed |= bit(q)
                    m += Self.passedMiddle[rank]; e += Self.passedEnd[rank]
                    if supported { e += 4 * rank }
                }
            }
            out.middle += us == 0 ? m : -m
            out.end += us == 0 ? e : -e
        }
        slot.pointee = out
        return out
    }
    private static let passedMiddle = [0, 2, 4, 10, 26, 55, 95, 0]
    private static let passedEnd = [0, 8, 14, 30, 58, 105, 165, 0]

    /// Kazanılamayan üstünlükleri küçültür, çıplak şahı kenara sürer.
    private func adjustEndgame(_ eg: Int) -> Int {
        let b = board
        if b.state.phase > 12 { return eg }
        let strong = eg >= 0 ? 0 : 1, weak = 1 - strong
        let sign = strong == 0 ? 1 : -1
        let so = strong * 6, wo = weak * 6
        func material(_ o: Int) -> Int {
            (b.pieces[o + 1].nonzeroBitCount + b.pieces[o + 2].nonzeroBitCount) * 3
                + b.pieces[o + 3].nonzeroBitCount * 5 + b.pieces[o + 4].nonzeroBitCount * 9
        }
        let mine = material(so), theirs = material(wo)
        if isWrongBishop(strong, mine: mine, theirs: theirs) { return eg / 64 }
        if b.pieces[so] == 0 {
            if mine <= 3 { return eg / 16 }
            // İki at tek başına mat edemez; piyona karşı da kazanç çok seyrektir
            let twoKnights = mine == 6 && b.pieces[so + 1].nonzeroBitCount == 2
            if twoKnights && theirs == 0 { return eg / 16 }
            if theirs == 0, isStalemateDefence(strong, mine: mine) { return eg / 16 }
            if mine - theirs <= 3 { return eg / 5 }
            if theirs == 0, b.pieces[wo] == 0 {
                let k = b.kingSquare(weak), own = b.kingSquare(strong)
                let f = k & 7, r = k >> 3
                var bonus = 200 + 8 * (14 - abs(f - own & 7) - abs(r - own >> 3))
                if mine == 6, b.pieces[so + 2].nonzeroBitCount == 1 {
                    // At + fil: fil renginin köşesi
                    let light = b.pieces[so + 2] & 0x55AA_55AA_55AA_55AA != 0
                    let a = light ? f + 7 - r : f + r
                    bonus += 24 * (7 - min(a, 14 - a))
                } else {
                    bonus += 12 * (max(3 - f, f - 4) + max(3 - r, r - 4))
                }
                return eg + sign * bonus
            }
        } else if mine == 3, theirs == 3, b.pieces[2] | b.pieces[8] != 0 {
            // Ters renkli filler
            let light: Bitboard = 0x55AA_55AA_55AA_55AA
            let all = b.pieces[2] | b.pieces[8]
            if b.pieces[2] != 0, b.pieces[8] != 0, all & light != 0, all & ~light != 0 { return eg / 2 }
        }
        return eg
    }

    /// Yalnız kale piyonları ve terfi köşesini tutamayan fil: savunan şah köşedeyse kazanç yoktur.
    private func isWrongBishop(_ strong: Int, mine: Int, theirs: Int) -> Bool {
        let b = board, o = strong * 6, pawns = b.pieces[o], bishops = b.pieces[o + 2]
        guard pawns != 0, theirs == 0, b.pieces[(1 - strong) * 6] == 0,
              bishops != 0, mine == bishops.nonzeroBitCount * 3 else { return false }
        let file = pawns & ~Self.fileA == 0 ? 0 : pawns & ~(Self.fileA << 7) == 0 ? 7 : -1
        guard file >= 0 else { return false }
        let corner = (strong == 0 ? 56 : 0) + file
        let light: Bitboard = 0x55AA_55AA_55AA_55AA
        let holdsCorner = bishops & (light & bit(corner) != 0 ? light : ~light) != 0
        return !holdsCorner && Self.distance(b.kingSquare(1 - strong), corner) <= 1
    }

    /// Yalnız vezire karşı, terfiye bir adım kalmış a, c, f ya da h piyonu: şahı yanında, saldıran şah uzaksa pat kurtarır.
    private func isStalemateDefence(_ strong: Int, mine: Int) -> Bool {
        let b = board, weak = 1 - strong, pawns = b.pieces[weak * 6]
        guard mine == 9, b.pieces[strong * 6 + 4] != 0, pawns.nonzeroBitCount == 1 else { return false }
        let pawn = pawns.trailingZeroBitCount
        guard pawn >> 3 == (weak == 0 ? 6 : 1), [0, 2, 5, 7].contains(pawn & 7) else { return false }
        return Self.distance(b.kingSquare(weak), pawn) <= 1 && Self.distance(b.kingSquare(strong), pawn) > 3
    }
}
