/// Koçun söylediği her şeyin tahtadaki dayanağı: değişim hesabı, çatal, açmaz, feda.
enum Tactics {
    private static let knight = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
    private static let diagonal = [(1, 1), (1, -1), (-1, 1), (-1, -1)]
    private static let straight = [(1, 0), (-1, 0), (0, 1), (0, -1)]

    private static func offset(_ s: Square, _ d: (Int, Int)) -> Square? {
        let f = s.file + d.0, r = s.rank + d.1
        return (0..<8).contains(f) && (0..<8).contains(r) ? Square(file: f, rank: r) : nil
    }

    /// `from`daki taşın bastığı kareler (dolu olanlar dahil).
    static func attacks(from s: Square, in p: Position) -> [Square] {
        guard let piece = p[s] else { return [] }
        func slide(_ dirs: [(Int, Int)]) -> [Square] {
            var out: [Square] = []
            for d in dirs {
                var next = offset(s, d)
                while let q = next {
                    out.append(q)
                    next = p[q] == nil ? offset(q, d) : nil
                }
            }
            return out
        }
        switch piece.kind {
        case .pawn: return [-1, 1].compactMap { offset(s, ($0, piece.color == .white ? 1 : -1)) }
        case .knight: return knight.compactMap { offset(s, $0) }
        case .bishop: return slide(diagonal)
        case .rook: return slide(straight)
        case .queen: return slide(diagonal + straight)
        case .king: return (diagonal + straight).compactMap { offset(s, $0) }
        }
    }

    // MARK: Değişim

    /// Hamle sırası olan taraf `target`taki taşı almaya başlarsa net kazancı (piyon birimi, en az 0).
    static func exchange(on target: Square, in p: Position) -> Int {
        guard let victim = p[target], victim.color != p.sideToMove else { return 0 }
        let attackers = Square.all.filter { s in
            p[s]?.color == p.sideToMove && attacks(from: s, in: p).contains(target)
        }.sorted { rank(p[$0]!.kind) < rank(p[$1]!.kind) }
        for s in attackers {
            // Terfi seçenekleri üretilirken vezir ilk sıradadır.
            guard let m = p.legalMoves(from: s).first(where: { $0.to == target }) else { continue }
            return max(0, gain(m, in: p))
        }
        return 0
    }
    private static func rank(_ kind: PieceKind) -> Int { kind == .king ? 100 : kind.value }

    /// Hamlenin aldığı materyal eksi rakibin aynı karedeki en iyi geri alışı.
    static func gain(_ m: Move, in p: Position) -> Int {
        let promotion = m.promotion.map { $0.value - 1 } ?? 0
        return (p.capturedPiece(by: m)?.kind.value ?? 0) + promotion - exchange(on: m.to, in: p.applying(m))
    }

    /// Hamleden sonra rakip o karede yasal olarak geri alabiliyor mu?
    static func canRecapture(after m: Move, in p: Position) -> Bool {
        let next = p.applying(m)
        return next.legalMoves().contains { $0.to == m.to }
    }

    /// Aynı konum, sıra diğer tarafta; diğer tarafın beklemesi yasal değilse (şah altında) nil.
    static func passing(_ p: Position) -> Position? {
        var parts = p.fen.split(separator: " ").map(String.init)
        parts[1] = p.sideToMove == .white ? "b" : "w"
        parts[3] = "-"
        return p.isCheck ? nil : Position(fen: parts.joined(separator: " "))
    }

    // MARK: Motifler

    /// Sırası olmayan tarafın `s`teki taşının gerçekten kazanabileceği hedefler; değere göre azalan, şah en önde.
    static func threats(from s: Square, in p: Position) -> [Square] {
        guard let piece = p[s], piece.color != p.sideToMove, exchange(on: s, in: p) == 0 else { return [] }
        return attacks(from: s, in: p).filter { t in
            guard let target = p[t], target.color == p.sideToMove, target.kind != .pawn else { return false }
            if target.kind == .king { return true }
            let next = p.applying(Move(from: s, to: t))
            guard !next.isInCheck(piece.color) else { return false }
            return target.kind.value > piece.kind.value || !next.isAttacked(t, by: target.color)
        }.sorted { (rank(p[$0]!.kind), $1.index) > (rank(p[$1]!.kind), $0.index) }
    }

    /// Hamlenin kurduğu çatalın iki büyük hedefi. `after`: hamleden sonraki konum.
    static func fork(at s: Square, in after: Position) -> (PieceKind, PieceKind)? {
        let targets = threats(from: s, in: after)
        guard targets.count >= 2 else { return nil }
        return (after[targets[0]]!.kind, after[targets[1]]!.kind)
    }

    /// `s`teki taşın rakip şaha açmaza aldığı taşın karesi.
    static func pin(by s: Square, in after: Position) -> Square? {
        guard let piece = after[s], piece.color != after.sideToMove, exchange(on: s, in: after) == 0 else { return nil }
        var dirs: [(Int, Int)] = []
        if piece.kind == .bishop || piece.kind == .queen { dirs += diagonal }
        if piece.kind == .rook || piece.kind == .queen { dirs += straight }
        for d in dirs {
            var pinned: Square?
            var next = offset(s, d)
            while let q = next {
                if let found = after[q] {
                    if found.color == piece.color { break }
                    if let pinned {
                        if found.kind == .king { return pinned }
                        break
                    }
                    guard found.kind != .pawn, found.kind != .king else { break }
                    pinned = q
                }
                next = offset(q, d)
            }
        }
        return nil
    }

    /// Rakibin kabul edip materyal kazanabileceği gerçek bir taş fedası mı?
    static func sacrifice(_ m: Move, in before: Position, after: Position) -> (kind: PieceKind, wasHanging: Bool)? {
        let taken = (before.capturedPiece(by: m)?.kind.value ?? 0) + (m.promotion.map { $0.value - 1 } ?? 0)
        var offer: (move: Move, kind: PieceKind, net: Int)?
        for reply in after.legalMoves() {
            guard let piece = after.capturedPiece(by: reply), piece.kind != .pawn, reply.promotion == nil else { continue }
            let net = gain(reply, in: after) - taken
            if net >= 2, net > (offer?.net ?? 0) { offer = (reply, piece.kind, net) }
        }
        guard let offer else { return nil }
        // Hemen geri kazanılan materyal feda sayılmaz.
        let accepted = after.applying(offer.move)
        let regained = accepted.legalMoves().filter { accepted.capturedPiece(by: $0) != nil }
            .map { gain($0, in: accepted) }.max() ?? 0
        guard offer.net - max(0, regained) >= 2 else { return nil }
        let square = offer.move.to == m.to ? m.from : offer.move.to
        return (offer.kind, passing(before).map { exchange(on: square, in: $0) >= 2 } ?? true)
    }
}
