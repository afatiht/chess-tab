import ChessCore

/// Tahtada çizilen tek bir taş. `id` hamleler boyunca sabittir; taş bu sayede kayarak gider.
struct TrackedPiece: Identifiable, Equatable {
    let id: Int
    var piece: Piece
    var square: Square
    /// Alınan taş solarken bir konum boyunca listede kalır.
    var isCaptured = false
    /// Son değişiklikte yer değiştirdi (üstte çizilir).
    var hasMoved = false
}

/// İki konum arasındaki farkı taş kimliklerini koruyarak uygular.
/// Yalnızca tahtalara baktığı için hamle, rok, geçerken alma, terfi, geri alma ve konum atlama aynı yoldan geçer.
struct PieceTracker: Equatable {
    private(set) var pieces: [TrackedPiece] = []
    private var nextID = 0

    init(board: [Piece?]) { sync(to: board) }

    func live(at square: Square) -> TrackedPiece? { pieces.first { !$0.isCaptured && $0.square == square } }
    func live(id: Int) -> TrackedPiece? { pieces.first { !$0.isCaptured && $0.id == id } }

    private var liveBoard: [Piece?] {
        var board = [Piece?](repeating: nil, count: 64)
        for p in pieces where !p.isCaptured { board[p.square.index] = p.piece }
        return board
    }

    /// Tahta gerçekten değiştiyse true.
    @discardableResult
    mutating func sync(to board: [Piece?]) -> Bool {
        guard liveBoard != board else { return false }
        var open: [Square: Piece] = [:]
        for s in Square.all { if let p = board[s.index] { open[s] = p } }
        var placed: [TrackedPiece] = []
        var free: [TrackedPiece] = []

        // 1. Yerinde duranlar
        for var p in pieces where !p.isCaptured {
            p.hasMoved = false
            if open[p.square] == p.piece {
                open[p.square] = nil
                placed.append(p)
            } else { free.append(p) }
        }

        // 2. Aynı taşın en yakın yeni karesi, 3. terfi (veya terfinin geri alınması)
        func pair(_ fits: (TrackedPiece, Square, Piece) -> Bool) {
            var pairs: [(distance: Int, id: Int, square: Square)] = []
            for p in free {
                for (s, target) in open where fits(p, s, target) {
                    let df = p.square.file - s.file, dr = p.square.rank - s.rank
                    pairs.append((df * df + dr * dr, p.id, s))
                }
            }
            pairs.sort { ($0.distance, $0.id, $0.square.index) < ($1.distance, $1.id, $1.square.index) }
            for candidate in pairs {
                guard let target = open[candidate.square],
                      let i = free.firstIndex(where: { $0.id == candidate.id }) else { continue }
                var p = free.remove(at: i)
                p.piece = target
                p.square = candidate.square
                p.hasMoved = true
                open[candidate.square] = nil
                placed.append(p)
            }
        }
        pair { p, _, target in p.piece == target }
        pair { p, s, target in Self.isPromotion(from: p.square, p.piece, to: s, target) || Self.isPromotion(from: s, target, to: p.square, p.piece) }

        // 4. Geri alınan hamlede, az önce alınan taş kaldığı yerden geri gelir
        for var ghost in pieces where ghost.isCaptured && open[ghost.square] == ghost.piece {
            open[ghost.square] = nil
            ghost.isCaptured = false
            ghost.hasMoved = false
            placed.append(ghost)
        }

        // 5. Kalanlar: alınanlar solar, yeniler belirir
        for var p in free {
            p.isCaptured = true
            placed.append(p)
        }
        for s in open.keys.sorted() {
            placed.append(TrackedPiece(id: nextID, piece: open[s]!, square: s))
            nextID += 1
        }
        pieces = placed.sorted { $0.id < $1.id }
        return true
    }

    private static func isPromotion(from: Square, _ pawn: Piece, to: Square, _ promoted: Piece) -> Bool {
        pawn.kind == .pawn && promoted.kind != .pawn && promoted.kind != .king && pawn.color == promoted.color
            && from.rank == (pawn.color == .white ? 6 : 1) && to.rank == (pawn.color == .white ? 7 : 0)
            && abs(from.file - to.file) <= 1
    }
}
