/// Değer tipli, tam kurallı satranç konumu. Okunabilirlik önceliklidir;
/// arama motoru kendi hızlı temsilini kullanabilir.
public struct Position: Hashable, Sendable {
    public private(set) var board: [Piece?]
    public private(set) var sideToMove: PieceColor
    public private(set) var castling: CastlingRights
    /// Yalnızca geçerken alma gerçekten yasalsa dolu; üç tekrar kuralı da böyle sayar.
    public private(set) var enPassant: Square?
    public private(set) var halfmoveClock: Int
    public private(set) var fullmoveNumber: Int

    public static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    public static let start = Position(fen: startFEN)!

    public subscript(_ s: Square) -> Piece? { board[s.index] }

    // MARK: FEN

    public init?(fen: String) {
        let parts = fen.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init)
        guard parts.count >= 2 else { return nil }
        var b = [Piece?](repeating: nil, count: 64)
        let rows = parts[0].split(separator: "/", omittingEmptySubsequences: false)
        guard rows.count == 8 else { return nil }
        for (i, row) in rows.enumerated() {
            var f = 0
            for ch in row {
                if let n = ch.wholeNumberValue, ch.isASCII {
                    guard (1...8).contains(n) else { return nil }
                    f += n
                } else {
                    guard f < 8, let p = Piece(fenCharacter: ch) else { return nil }
                    b[(7 - i) * 8 + f] = p
                    f += 1
                }
            }
            guard f == 8 else { return nil }
        }
        guard b.filter({ $0 == Piece(.white, .king) }).count == 1,
              b.filter({ $0 == Piece(.black, .king) }).count == 1,
              !(0..<8).contains(where: { b[$0]?.kind == .pawn || b[56 + $0]?.kind == .pawn }) else { return nil }
        guard parts[1] == "w" || parts[1] == "b" else { return nil }
        board = b
        sideToMove = parts[1] == "w" ? .white : .black
        var c: CastlingRights = []
        if parts.count > 2 {
            func has(_ k: Int, _ r: Int, _ color: PieceColor) -> Bool {
                b[k] == Piece(color, .king) && b[r] == Piece(color, .rook)
            }
            if parts[2].contains("K"), has(4, 7, .white) { c.insert(.whiteKing) }
            if parts[2].contains("Q"), has(4, 0, .white) { c.insert(.whiteQueen) }
            if parts[2].contains("k"), has(60, 63, .black) { c.insert(.blackKing) }
            if parts[2].contains("q"), has(60, 56, .black) { c.insert(.blackQueen) }
        }
        castling = c
        enPassant = nil
        // Üst sınırlar, bozuk bir FEN'in sayaçları taşırmasını önler.
        halfmoveClock = parts.count > 4 ? min(max(0, Int(parts[4]) ?? 0), 999) : 0
        fullmoveNumber = parts.count > 5 ? min(max(1, Int(parts[5]) ?? 1), 9_999) : 1
        if parts.count > 3, let ep = Square(parts[3]) {
            let us = sideToMove
            let pushed = ep.index + (us == .white ? -8 : 8)
            if ep.rank == (us == .white ? 5 : 2), b[ep.index] == nil,
               b[pushed] == Piece(us.opposite, .pawn), canCaptureEnPassant(on: ep, by: us) {
                enPassant = ep
            }
        }
        // Hamle sırası olmayan taraf şah altında olamaz.
        if isInCheck(sideToMove.opposite) { return nil }
    }

    public var fen: String {
        var s = ""
        for r in (0..<8).reversed() {
            var empty = 0
            for f in 0..<8 {
                if let p = board[r * 8 + f] {
                    if empty > 0 { s += String(empty); empty = 0 }
                    s.append(p.fenCharacter)
                } else { empty += 1 }
            }
            if empty > 0 { s += String(empty) }
            if r > 0 { s += "/" }
        }
        var c = ""
        if castling.contains(.whiteKing) { c += "K" }
        if castling.contains(.whiteQueen) { c += "Q" }
        if castling.contains(.blackKing) { c += "k" }
        if castling.contains(.blackQueen) { c += "q" }
        return "\(s) \(sideToMove == .white ? "w" : "b") \(c.isEmpty ? "-" : c) \(enPassant?.name ?? "-") \(halfmoveClock) \(fullmoveNumber)"
    }

    /// Üç tekrar kuralı için anahtar (sayaçlar hariç FEN).
    public var repetitionKey: String { fen.split(separator: " ").prefix(4).joined(separator: " ") }
    /// `repetitionKey` eşitliğinin metin üretmeyen hali
    func repeats(_ other: Position) -> Bool {
        sideToMove == other.sideToMove && castling == other.castling && enPassant == other.enPassant && board == other.board
    }

    // MARK: Saldırılar

    private static let knightSteps = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
    private static let diagonals = [(1, 1), (1, -1), (-1, 1), (-1, -1)]
    private static let straights = [(1, 0), (-1, 0), (0, 1), (0, -1)]

    private static func offset(_ s: Square, _ d: (Int, Int)) -> Square? {
        let f = s.file + d.0, r = s.rank + d.1
        return (0..<8).contains(f) && (0..<8).contains(r) ? Square(file: f, rank: r) : nil
    }

    private func canCaptureEnPassant(on ep: Square, by us: PieceColor) -> Bool {
        let dr = us == .white ? -1 : 1
        return [-1, 1].contains { d in
            guard let s = Self.offset(ep, (d, dr)), board[s.index] == Piece(us, .pawn) else { return false }
            return !applying(Move(from: s, to: ep)).isInCheck(us)
        }
    }

    public func kingSquare(_ color: PieceColor) -> Square {
        Square(board.firstIndex(of: Piece(color, .king))!)
    }

    public func isAttacked(_ s: Square, by color: PieceColor) -> Bool {
        let dr = color == .white ? -1 : 1
        for d in [-1, 1] {
            if let q = Self.offset(s, (d, dr)), board[q.index] == Piece(color, .pawn) { return true }
        }
        for d in Self.knightSteps {
            if let q = Self.offset(s, d), board[q.index] == Piece(color, .knight) { return true }
        }
        for (dirs, slider) in [(Self.diagonals, PieceKind.bishop), (Self.straights, PieceKind.rook)] {
            for d in dirs {
                var cur = Self.offset(s, d), first = true
                while let q = cur {
                    if let p = board[q.index] {
                        if p.color == color, p.kind == slider || p.kind == .queen || (first && p.kind == .king) { return true }
                        break
                    }
                    first = false
                    cur = Self.offset(q, d)
                }
            }
        }
        return false
    }

    public func isInCheck(_ color: PieceColor) -> Bool { isAttacked(kingSquare(color), by: color.opposite) }
    public var isCheck: Bool { isInCheck(sideToMove) }

    // MARK: Hamle üretimi

    private func pseudoMoves(from s: Square) -> [Move] {
        guard let p = board[s.index], p.color == sideToMove else { return [] }
        var out: [Move] = []
        func add(_ t: Square) { out.append(Move(from: s, to: t)) }
        func step(_ dirs: [(Int, Int)], slide: Bool) {
            for d in dirs {
                var cur = Self.offset(s, d)
                while let q = cur {
                    if let o = board[q.index] { if o.color != p.color { add(q) }; break }
                    add(q)
                    cur = slide ? Self.offset(q, d) : nil
                }
            }
        }
        switch p.kind {
        case .pawn:
            let up = p.color == .white ? 1 : -1
            func addPawn(_ t: Square) {
                if t.rank == 0 || t.rank == 7 {
                    for k in [PieceKind.queen, .rook, .bishop, .knight] { out.append(Move(from: s, to: t, promotion: k)) }
                } else { add(t) }
            }
            if let one = Self.offset(s, (0, up)), board[one.index] == nil {
                addPawn(one)
                if s.rank == (p.color == .white ? 1 : 6), let two = Self.offset(one, (0, up)), board[two.index] == nil { add(two) }
            }
            for d in [-1, 1] {
                if let t = Self.offset(s, (d, up)) {
                    if let o = board[t.index] { if o.color != p.color { addPawn(t) } }
                    else if t == enPassant { add(t) }
                }
            }
        case .knight: step(Self.knightSteps, slide: false)
        case .bishop: step(Self.diagonals, slide: true)
        case .rook: step(Self.straights, slide: true)
        case .queen: step(Self.diagonals + Self.straights, slide: true)
        case .king:
            step(Self.diagonals + Self.straights, slide: false)
            let foe = p.color.opposite
            let base = p.color == .white ? 0 : 56
            let (ks, qs): (CastlingRights, CastlingRights) = p.color == .white ? (.whiteKing, .whiteQueen) : (.blackKing, .blackQueen)
            func empty(_ i: [Int]) -> Bool { i.allSatisfy { board[base + $0] == nil } }
            func safe(_ i: [Int]) -> Bool { i.allSatisfy { !isAttacked(Square(base + $0), by: foe) } }
            if castling.contains(ks), empty([5, 6]), safe([4, 5, 6]) { add(Square(base + 6)) }
            if castling.contains(qs), empty([1, 2, 3]), safe([4, 3, 2]) { add(Square(base + 2)) }
        }
        return out
    }

    public func legalMoves(from s: Square) -> [Move] {
        pseudoMoves(from: s).filter { !applying($0).isInCheck(sideToMove) }
    }
    public func legalMoves() -> [Move] { Square.all.flatMap { legalMoves(from: $0) } }
    public var hasLegalMove: Bool { Square.all.contains { !legalMoves(from: $0).isEmpty } }
    public func isLegal(_ m: Move) -> Bool { legalMoves(from: m.from).contains(m) }

    /// Hamlede alınan taş (geçerken alma dahil).
    public func capturedPiece(by m: Move) -> Piece? {
        if let p = board[m.to.index] { return p }
        if board[m.from.index]?.kind == .pawn, m.from.file != m.to.file { return Piece(sideToMove.opposite, .pawn) }
        return nil
    }
    public func isCastling(_ m: Move) -> Bool {
        board[m.from.index]?.kind == .king && abs(m.from.file - m.to.file) == 2
    }

    /// Hamleyi uygular. Yasallığı denetlemez; `m.from` dolu olmalıdır.
    public func applying(_ m: Move) -> Position {
        var n = self
        let p = board[m.from.index]!
        let capture = capturedPiece(by: m) != nil
        n.board[m.from.index] = nil
        if p.kind == .pawn, capture, board[m.to.index] == nil {
            n.board[m.from.rank * 8 + m.to.file] = nil
        }
        n.board[m.to.index] = m.promotion.map { Piece(p.color, $0) } ?? p
        if isCastling(m) {
            let base = m.from.rank * 8
            let (rf, rt) = m.to.file == 6 ? (7, 5) : (0, 3)
            n.board[base + rt] = n.board[base + rf]
            n.board[base + rf] = nil
        }
        for s in [m.from.index, m.to.index] {
            switch s {
            case 0: n.castling.remove(.whiteQueen)
            case 7: n.castling.remove(.whiteKing)
            case 4: n.castling.subtract([.whiteKing, .whiteQueen])
            case 56: n.castling.remove(.blackQueen)
            case 63: n.castling.remove(.blackKing)
            case 60: n.castling.subtract([.blackKing, .blackQueen])
            default: break
            }
        }
        n.enPassant = nil
        n.sideToMove = sideToMove.opposite
        if p.kind == .pawn, abs(m.from.rank - m.to.rank) == 2 {
            let ep = Square(file: m.from.file, rank: (m.from.rank + m.to.rank) / 2)
            if n.canCaptureEnPassant(on: ep, by: n.sideToMove) { n.enPassant = ep }
        }
        n.halfmoveClock = p.kind == .pawn || capture ? 0 : halfmoveClock + 1
        if sideToMove == .black { n.fullmoveNumber += 1 }
        return n
    }

    /// Mat için yetersiz materyal (K-K, K+hafif-K, aynı renkte filler).
    public var isInsufficientMaterial: Bool {
        var minors: [(PieceKind, Bool)] = []
        for s in Square.all {
            guard let p = board[s.index], p.kind != .king else { continue }
            guard p.kind == .knight || p.kind == .bishop else { return false }
            minors.append((p.kind, s.isLight))
        }
        if minors.count <= 1 { return true }
        return minors.allSatisfy { $0.0 == .bishop && $0.1 == minors[0].1 }
    }

    // MARK: SAN

    /// Standart İngilizce SAN: "Nf3", "exd5", "O-O", "e8=Q#"
    public func san(_ m: Move) -> String {
        guard let p = board[m.from.index] else { return m.uci }
        var s: String
        if isCastling(m) { s = m.to.file == 6 ? "O-O" : "O-O-O" }
        else {
            let x = capturedPiece(by: m) != nil
            s = p.kind.letter
            if p.kind == .pawn { if x { s += String(m.from.name.prefix(1)) } }
            else {
                let rivals = legalMoves().filter { $0.to == m.to && $0.from != m.from && board[$0.from.index] == p }
                if !rivals.isEmpty {
                    if !rivals.contains(where: { $0.from.file == m.from.file }) { s += String(m.from.name.prefix(1)) }
                    else if !rivals.contains(where: { $0.from.rank == m.from.rank }) { s += String(m.from.name.suffix(1)) }
                    else { s += m.from.name }
                }
            }
            if x { s += "x" }
            s += m.to.name
            if let q = m.promotion { s += "=" + q.letter }
        }
        let n = applying(m)
        if n.isCheck { s += n.hasLegalMove ? "+" : "#" }
        return s
    }

    /// SAN ya da UCI metnini yasal hamleye çevirir ("Nf3", "0-0", "e2e4", "e8=Q").
    public func move(parsing text: String) -> Move? {
        func norm(_ t: String) -> String {
            String(t.replacingZeros().filter { !"+#!?=x ".contains($0) })
        }
        let legal = legalMoves()
        if let u = Move(uci: text.lowercased()) {
            if legal.contains(u) { return u }
        }
        let t = norm(text)
        guard !t.isEmpty else { return nil }
        if let exact = legal.first(where: { norm(san($0)) == t }) { return exact }
        // Fazladan belirtilmiş kaynak kare: "Ngf3", "N1f3", "Ng1f3"
        let hits = legal.filter { m in
            guard let p = board[m.from.index], p.kind != .pawn, !isCastling(m) else { return false }
            let f = String(m.from.name.prefix(1)), r = String(m.from.name.suffix(1))
            return [f, r, f + r].contains { p.kind.letter + $0 + m.to.name == t }
        }
        return hits.count == 1 ? hits[0] : nil
    }
}

private extension String {
    func replacingZeros() -> String { hasPrefix("0-0") ? String(map { $0 == "0" ? "O" : $0 }) : self }
}
