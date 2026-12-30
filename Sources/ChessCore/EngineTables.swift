#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

typealias Bitboard = UInt64

/// En düşük biti çıkarıp karesini verir. Bitboard boş olmamalıdır.
@inline(__always) func popSquare(_ b: inout Bitboard) -> Int {
    let s = b.trailingZeroBitCount
    b &= b &- 1
    return s
}
@inline(__always) func bit(_ s: Int) -> Bitboard { 1 &<< UInt64(truncatingIfNeeded: s) }

/// Motorun bir kez hesaplanan, salt okunur tabloları. Süreç boyunca yaşar.
struct EngineTables: @unchecked Sendable {
    static let shared = EngineTables()

    let knight: UnsafeMutablePointer<Bitboard>
    let king: UnsafeMutablePointer<Bitboard>
    /// [renk * 64 + kare]
    let pawn: UnsafeMutablePointer<Bitboard>
    // Kayan taş hatları, karenin kendisi hariç
    let fileLine: UnsafeMutablePointer<Bitboard>
    let diagonal: UnsafeMutablePointer<Bitboard>
    let antiDiagonal: UnsafeMutablePointer<Bitboard>
    /// [dikey * 64 + iç altı karenin doluluğu]
    let rankAttacks: UnsafeMutablePointer<UInt8>
    /// [a * 64 + b]: aradaki kareler / iki kareden geçen tam hat
    let between: UnsafeMutablePointer<Bitboard>
    let line: UnsafeMutablePointer<Bitboard>
    /// [renk * 64 + kare]: geçer piyonu durdurabilecek rakip piyon kareleri
    let passedMask: UnsafeMutablePointer<Bitboard>
    let adjacentFiles: UnsafeMutablePointer<Bitboard>

    let pieceKeys: UnsafeMutablePointer<UInt64>
    let castlingKeys: UnsafeMutablePointer<UInt64>
    let enPassantKeys: UnsafeMutablePointer<UInt64>
    let sideKey: UInt64
    /// Kareye dokunan hamleden sonra kalan rok hakları
    let castlingMask: UnsafeMutablePointer<Int>

    /// [taş * 64 + kare], materyal dahil, beyaz lehine artı
    let middle: UnsafeMutablePointer<Int>
    let end: UnsafeMutablePointer<Int>
    /// [derinlik * 64 + hamle sırası]
    let reductions: UnsafeMutablePointer<Int>

    private init() {
        func table<T>(_ n: Int, _ zero: T) -> UnsafeMutablePointer<T> {
            let p = UnsafeMutablePointer<T>.allocate(capacity: n)
            p.initialize(repeating: zero, count: n)
            return p
        }
        func at(_ f: Int, _ r: Int) -> Bitboard { (0..<8).contains(f) && (0..<8).contains(r) ? bit(r * 8 + f) : 0 }
        func ray(_ s: Int, _ df: Int, _ dr: Int) -> Bitboard {
            (1..<8).reduce(0) { $0 | at(s & 7 + $1 * df, s >> 3 + $1 * dr) }
        }

        knight = table(64, 0); king = table(64, 0); pawn = table(128, 0)
        fileLine = table(64, 0); diagonal = table(64, 0); antiDiagonal = table(64, 0)
        rankAttacks = table(512, 0); between = table(4096, 0); line = table(4096, 0)
        passedMask = table(128, 0); adjacentFiles = table(8, 0)
        for f in 0..<8 {
            adjacentFiles[f] = (0..<8).reduce(0) { $0 | at(f - 1, $1) | at(f + 1, $1) }
        }
        for s in 0..<64 {
            let f = s & 7, r = s >> 3
            for (a, b) in [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)] { knight[s] |= at(f + a, r + b) }
            for a in -1...1 { for b in -1...1 where (a, b) != (0, 0) { king[s] |= at(f + a, r + b) } }
            pawn[s] = at(f - 1, r + 1) | at(f + 1, r + 1)
            pawn[64 + s] = at(f - 1, r - 1) | at(f + 1, r - 1)
            fileLine[s] = ray(s, 0, 1) | ray(s, 0, -1)
            diagonal[s] = ray(s, 1, 1) | ray(s, -1, -1)
            antiDiagonal[s] = ray(s, -1, 1) | ray(s, 1, -1)
            for c in 0..<2 {
                let step = c == 0 ? 1 : -1
                var q = r + step
                while (0..<8).contains(q) {
                    passedMask[c * 64 + s] |= at(f - 1, q) | at(f, q) | at(f + 1, q)
                    q += step
                }
            }
            for (a, b) in [(1, 0), (0, 1), (1, 1), (1, -1), (-1, 0), (0, -1), (-1, -1), (-1, 1)] {
                let whole = ray(s, a, b) | ray(s, -a, -b) | bit(s)
                var path: Bitboard = 0
                for n in 1..<8 {
                    let t = at(f + a * n, r + b * n)
                    if t == 0 { break }
                    let i = s * 64 + t.trailingZeroBitCount
                    between[i] = path; line[i] = whole
                    path |= t
                }
            }
        }
        for f in 0..<8 {
            for inner in 0..<64 {
                let occupied = inner << 1
                var attacks = 0
                for d in [-1, 1] {
                    var q = f + d
                    while (0..<8).contains(q) {
                        attacks |= 1 << q
                        if occupied >> q & 1 == 1 { break }
                        q += d
                    }
                }
                rankAttacks[f * 64 + inner] = UInt8(attacks)
            }
        }

        // Zobrist anahtarları: sabit tohumlu splitmix64
        var seed: UInt64 = 0x5A7A_4C1E_55AB_2026
        func random() -> UInt64 {
            seed &+= 0x9E37_79B9_7F4A_7C15
            var z = seed
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        pieceKeys = table(13 * 64, 0); castlingKeys = table(16, 0); enPassantKeys = table(8, 0)
        for i in 0..<12 * 64 { pieceKeys[i] = random() }
        for i in 0..<16 { castlingKeys[i] = random() }
        for i in 0..<8 { enPassantKeys[i] = random() }
        sideKey = random()
        castlingMask = table(64, 15)
        castlingMask[0] = 13; castlingMask[4] = 12; castlingMask[7] = 14
        castlingMask[56] = 7; castlingMask[60] = 3; castlingMask[63] = 11

        middle = table(12 * 64, 0); end = table(12 * 64, 0)
        for kind in 0..<6 {
            for s in 0..<64 {
                let (m, e) = Self.pieceSquare(kind, file: s & 7, rank: s >> 3)
                middle[kind * 64 + s] = m; end[kind * 64 + s] = e
                middle[(kind + 6) * 64 + (s ^ 56)] = -m; end[(kind + 6) * 64 + (s ^ 56)] = -e
            }
        }
        reductions = table(64 * 64, 0)
        for d in 1..<64 {
            for m in 1..<64 { reductions[d * 64 + m] = Int(0.6 + log(Double(d)) * log(Double(m)) / 2.3) }
        }
    }

    /// Beyaz gözünden taş + kare değeri (orta oyun, oyun sonu).
    private static func pieceSquare(_ kind: Int, file f: Int, rank r: Int) -> (Int, Int) {
        let cf = min(f, 7 - f), cr = min(r, 7 - r), c = cf + cr
        switch kind {
        case 0:
            guard (1...6).contains(r) else { return (0, 0) }
            var m = [0, 0, 2, 6, 14, 28, 45][r]
            if cf == 3 { m += [0, -16, 8, 20, 22, 20, 15][r] }
            if cf == 2 { m += [0, -4, 2, 9, 10, 10, 8][r] }
            if cf == 0 { m -= 4 }
            return (84 + m, 100 + [0, 0, 2, 8, 20, 40, 65][r])
        case 1: return (322 - 42 + 9 * c + (r >= 3 && r <= 5 ? 6 : 0), 300 - 32 + 8 * c)
        case 2: return (334 - 14 + 5 * c - (r == 0 ? 6 : 0), 312 - 12 + 4 * c)
        case 3: return (480 - 5 + 4 * cf + (r == 6 ? 12 : 0), 520 + (r >= 4 ? 6 : 0))
        case 4: return (985 - 6 + 2 * c - (r > 1 && r < 5 ? 3 : 0), 950 - 20 + 8 * c)
        default:
            let home = [22, 34, 16, -6, 0, -4, 36, 24][f]
            let m = r == 0 ? home : r == 1 ? home / 2 - 18 : -30 - 9 * min(r, 5) - 3 * cf
            return (m, -44 + 13 * c)
        }
    }
}
