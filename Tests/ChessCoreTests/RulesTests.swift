import XCTest
@testable import ChessCore

final class RulesTests: XCTestCase {
    func perft(_ p: Position, _ d: Int) -> Int {
        let ms = p.legalMoves()
        return d == 1 ? ms.count : ms.reduce(0) { $0 + perft(p.applying($1), d - 1) }
    }
    func testPerft() {
        let cases: [(String, [Int])] = [
            (Position.startFEN, [20, 400, 8902]),
            ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039]),
            ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812]),
            ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]),
            ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486]),
        ]
        for (fen, counts) in cases {
            let p = Position(fen: fen)!
            for (i, c) in counts.enumerated() { XCTAssertEqual(perft(p, i + 1), c, "\(fen) d\(i + 1)") }
        }
    }
    func testMateSANAndPGN() {
        var g = Game()
        for s in ["f3", "e5", "g4", "Qh4#"] { XCTAssertTrue(g.play(g.position.move(parsing: s)!)) }
        XCTAssertEqual(g.result, .checkmate(winner: .black))
        XCTAssertEqual(g.sans.last, "Qh4#")
        XCTAssertTrue(g.pgn(white: "a", black: "b", date: "2026.01.01").hasSuffix("1. f3 e5 2. g4 Qh4# 0-1"))
        g.undo(); XCTAssertNil(g.result)
    }
    func testRepetitionAndRestore() {
        var g = Game()
        for _ in 0..<2 { for s in ["Nf3", "Nf6", "Ng1", "Ng8"] { g.play(g.position.move(parsing: s)!) } }
        XCTAssertEqual(g.result, .draw(.repetition))
        XCTAssertEqual(Game(startFEN: g.startFEN, uciMoves: g.moves.map(\.uci)), g)
    }
    func testDrawsAndDisambiguation() {
        XCTAssertEqual(Game(position: Position(fen: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")!).result, .draw(.stalemate))
        XCTAssertEqual(Game(position: Position(fen: "7k/8/6K1/8/8/8/8/6B1 b - - 0 1")!).result, .draw(.insufficientMaterial))
        let p = Position(fen: "4k3/8/8/8/8/8/4K3/R6R w - - 0 1")!
        XCTAssertEqual(p.san(Move(uci: "a1d1")!), "Rad1")
        XCTAssertEqual(p.move(parsing: "Rhd1")?.uci, "h1d1")
        XCTAssertNil(Position(fen: "nonsense"))
        XCTAssertNil(Position(fen: "9/8/8/8/8/8/8/8 w - - 0 1"))
    }
}
