public enum GameResult: Hashable, Codable, Sendable {
    public enum DrawReason: String, Codable, Sendable { case stalemate, repetition, fiftyMoves, insufficientMaterial, agreement }
    case checkmate(winner: PieceColor)
    case resignation(winner: PieceColor)
    case draw(DrawReason)

    public var winner: PieceColor? {
        switch self {
        case .checkmate(let w), .resignation(let w): return w
        case .draw: return nil
        }
    }
    public var pgn: String { winner.map { $0 == .white ? "1-0" : "0-1" } ?? "1/2-1/2" }
}

/// Başlangıç konumu + hamleler. Kaydedilen tek gerçek kaynak budur.
public struct Game: Sendable, Equatable {
    public let startFEN: String
    public private(set) var moves: [Move] = []
    public private(set) var sans: [String] = []
    /// positions.count == moves.count + 1
    public private(set) var positions: [Position]
    /// Terk veya anlaşma ile verilen sonuç.
    public private(set) var declared: GameResult?

    public init(position: Position = .start) { startFEN = position.fen; positions = [position] }

    /// Kayıttan geri yükler; yasadışı ilk hamlede durur.
    public init?(startFEN: String, uciMoves: [String], declared: GameResult? = nil) {
        guard let p = Position(fen: startFEN) else { return nil }
        self.init(position: p)
        for u in uciMoves { guard let m = Move(uci: u), play(m) else { break } }
        if moves.count == uciMoves.count { self.declared = declared }
    }

    public var position: Position { positions[positions.count - 1] }
    public var lastMove: Move? { moves.last }

    @discardableResult
    public mutating func play(_ m: Move) -> Bool {
        guard result == nil, position.isLegal(m) else { return false }
        sans.append(position.san(m))
        positions.append(position.applying(m))
        moves.append(m)
        return true
    }
    public mutating func undo(_ count: Int = 1) {
        let n = min(count, moves.count)
        guard n > 0 else { return }
        moves.removeLast(n); sans.removeLast(n); positions.removeLast(n)
        declared = nil
    }
    public mutating func resign(_ color: PieceColor) { if result == nil { declared = .resignation(winner: color.opposite) } }
    public mutating func agreeDraw() { if result == nil { declared = .draw(.agreement) } }

    public var result: GameResult? {
        if let declared { return declared }
        let p = position
        if !p.hasLegalMove { return p.isCheck ? .checkmate(winner: p.sideToMove.opposite) : .draw(.stalemate) }
        if p.isInsufficientMaterial { return .draw(.insufficientMaterial) }
        if p.halfmoveClock >= 100 { return .draw(.fiftyMoves) }
        // Tekrar, son geri dönüşsüz hamleden sonra aranır.
        if p.halfmoveClock >= 8, positions.suffix(p.halfmoveClock + 1).reduce(0, { $0 + ($1.repeats(p) ? 1 : 0) }) >= 3 {
            return .draw(.repetition)
        }
        return nil
    }

    /// `color` tarafının ALDIĞI taşlar (rakip renkte), değere göre azalan.
    public func captured(by color: PieceColor) -> [Piece] {
        zip(moves, positions).compactMap { m, p in p.sideToMove == color ? p.capturedPiece(by: m) : nil }
            .sorted { $0.kind.rawValue > $1.kind.rawValue }
    }

    public func pgn(white: String, black: String, date: String) -> String {
        let r = result?.pgn ?? "*"
        #if os(WASI)
        let site = "Web"
        #else
        let site = "macOS"
        #endif
        var s = "[Event \"ChessTab\"]\n[Site \"\(site)\"]\n[Date \"\(date)\"]\n[White \"\(white)\"]\n[Black \"\(black)\"]\n[Result \"\(r)\"]\n"
        if startFEN != Position.startFEN { s += "[SetUp \"1\"]\n[FEN \"\(startFEN)\"]\n" }
        s += "\n"
        var n = positions[0].fullmoveNumber
        var white = positions[0].sideToMove == .white
        for (i, san) in sans.enumerated() {
            if white { s += "\(n). " } else if i == 0 { s += "\(n)... " }
            s += san + " "
            if !white { n += 1 }
            white.toggle()
        }
        return s + r
    }
}
