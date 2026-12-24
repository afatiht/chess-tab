import XCTest
import Foundation
@testable import ChessCore

final class EngineTests: XCTestCase {
    private struct Random: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
    private final class Box<T>: @unchecked Sendable {
        var value: T
        init(_ v: T) { value = v }
    }

    private static let crowded = [
        Position.startFEN,
        "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1",
        "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1",
        "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1",
        "R6R/3Q4/1Q4Q1/4Q3/2Q4Q/Q4Q2/pp1Q4/kBNN1KB1 w - - 0 1",
        "kbQQQQQQ/ppQQQQQQ/8/8/8/8/QQQQQQQQ/KQQQQQQQ w - - 0 1", // elle yapıştırılmış, olağandışı FEN
    ]
    private func position(_ fen: String, line: UInt = #line) throws -> Position {
        try XCTUnwrap(Position(fen: fen), fen, line: line)
    }
    /// Renkleri ve yönü değiştirilmiş konum
    private func flipped(_ p: Position) -> Position {
        let f = p.fen.split(separator: " ").map(String.init)
        func swapCase(_ s: String) -> String { String(s.map { $0.isUppercase ? Character($0.lowercased()) : Character($0.uppercased()) }) }
        let board = f[0].split(separator: "/").reversed().map { swapCase(String($0)) }.joined(separator: "/")
        let ep = f[3] == "-" ? "-" : String(f[3].prefix(1)) + (f[3].hasSuffix("3") ? "6" : "3")
        return Position(fen: "\(board) \(f[1] == "w" ? "b" : "w") \(f[2] == "-" ? "-" : swapCase(f[2])) \(ep) \(f[4]) \(f[5])")!
    }
    private func assertSane(_ r: SearchResult, _ p: Position, count: Int, line: UInt = #line) {
        XCTAssertEqual(r.lines.count, min(count, p.legalMoves().count), line: line)
        XCTAssertEqual(Set(r.lines.map(\.move)).count, r.lines.count, line: line)
        XCTAssertEqual(r.lines.map(\.score), r.lines.map(\.score).sorted(by: >), line: line)
        for l in r.lines {
            XCTAssertEqual(l.pv.first, l.move, line: line)
            XCTAssertLessThan(abs(l.score), 100_000, line: line)
            var q = p
            for m in l.pv {
                guard q.isLegal(m) else { return XCTFail("yasadışı devam \(m) \(q.fen)", line: line) }
                q = q.applying(m)
            }
        }
    }

    // MARK: İç tahta

    func testInternalPerft() throws {
        let cases: [(String, [Int])] = [
            (Position.startFEN, [20, 400, 8902, 197_281]),
            ("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039, 97_862]),
            ("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812, 43_238]),
            ("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]),
            ("rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486, 62_379]),
            ("r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", [46, 2079, 89_890]),
        ]
        let board = EngineBoard()
        defer { board.free() }
        for (fen, counts) in cases {
            board.load(try position(fen))
            for (i, c) in counts.enumerated() { XCTAssertEqual(board.perft(i + 1), c, "\(fen) d\(i + 1)") }
        }
    }

    func testRandomPlayoutsAgreeWithRules() throws {
        var random = Random(state: 7)
        let board = EngineBoard(), fresh = EngineBoard()
        let list = UnsafeMutablePointer<EngineMove>.allocate(capacity: EngineBoard.maxMoves)
        defer { board.free(); fresh.free(); list.deallocate() }
        for game in 0..<12 {
            var p = try position(Self.crowded[game % 4])
            for _ in 0..<70 {
                let legal = p.legalMoves()
                board.load(p)
                let checkers = board.checkers()
                XCTAssertEqual(checkers != 0, p.isCheck)
                XCTAssertEqual(board.isInsufficientMaterial(), p.isInsufficientMaterial)
                let n = board.generate(list, checkers: checkers, noisy: false)
                XCTAssertEqual(Set((0..<n).map { list[$0].publicMove }), Set(legal), p.fen)
                XCTAssertEqual(n, legal.count, p.fen)
                XCTAssertEqual(ChessEngine.evaluate(p), ChessEngine.evaluate(flipped(p)), p.fen)
                guard let move = legal.randomElement(using: &random) else { break }

                // Artımlı durum, sıfırdan kurulanla aynı olmalı; geri alma eksiksiz olmalı.
                let next = p.applying(move)
                fresh.load(next)
                let before = (0..<64).map { board.squares[$0] }, key = board.state.key
                let m = try XCTUnwrap((0..<n).map { list[$0] }.first { $0.publicMove == move })
                board.make(m)
                XCTAssertEqual(board.state.key, fresh.state.key, "\(p.fen) \(move)")
                XCTAssertEqual(board.state.pawnKey, fresh.state.pawnKey)
                XCTAssertEqual(board.state.middle, fresh.state.middle)
                XCTAssertEqual(board.state.end, fresh.state.end)
                XCTAssertEqual(board.state.phase, fresh.state.phase)
                XCTAssertEqual(board.state.halfmoves, fresh.state.halfmoves)
                for i in 0..<12 { XCTAssertEqual(board.pieces[i], fresh.pieces[i]) }
                board.unmake(m)
                XCTAssertEqual((0..<64).map { board.squares[$0] }, before)
                XCTAssertEqual(board.state.key, key)
                p = next
            }
        }
    }

    // MARK: Arama

    func testFindsMates() throws {
        let cases: [(String, Int)] = [
            ("6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1", 1),
            ("3r2k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1", 1),
            ("kbK5/pp6/1P6/8/8/8/8/R7 w - - 0 1", 2),
            ("r5rk/5p1p/5R2/4B3/8/8/7P/7K w - - 0 1", 3),
        ]
        for (fen, n) in cases {
            let p = try position(fen)
            let r = ChessEngine(hashMB: 4).search(p, limits: SearchLimits(maxDepth: 10, moveTime: 20))
            XCTAssertEqual(r.best.flatMap { ChessEngine.mateDistance($0.score) }, n, fen)
            assertSane(r, p, count: 1)
        }
        // Mat yiyen taraf
        let lost = try position("7k/8/5K2/8/8/8/8/R7 b - - 0 1")
        let r = ChessEngine(hashMB: 4).search(lost, limits: SearchLimits(maxDepth: 8, moveTime: 20))
        XCTAssertEqual(r.best.flatMap { ChessEngine.mateDistance($0.score) }, -2)
    }

    func testFindsTactics() throws {
        let cases: [(String, Set<String>)] = [
            ("r3k3/pp6/8/3N4/8/8/PP6/4K3 w q - 0 1", ["d5c7"]),                                     // çatal
            ("3q2k1/5ppp/8/8/8/8/3R1PPP/3R2K1 w - - 0 1", ["d2d8"]),                                 // savunmasız vezir
            ("4k3/8/8/4q3/8/8/PP3PPP/R4RK1 w - - 0 1", ["f1e1", "a1e1"]),                            // açmaz
            ("r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5Q2/PPPP1PPP/RNB1K1NR w KQkq - 0 1", ["f3f7"]),       // çoban matı
            ("8/5P1k/5K2/8/8/8/8/8 w - - 0 1", ["f7f8r"]),                                           // pat olmasın diye kale
        ]
        for (fen, best) in cases {
            for p in [try position(fen), flipped(try position(fen))] {
                let r = ChessEngine(hashMB: 4).search(p, limits: SearchLimits(maxDepth: 7, moveTime: 20))
                let uci = r.best!.move.uci
                let mirrored = String(uci.enumerated().map { $0 == 1 || $0 == 3 ? Character(String(9 - $1.wholeNumberValue!)) : $1 })
                XCTAssertTrue(best.contains(p.sideToMove == .white ? uci : mirrored), "\(p.fen) \(uci)")
            }
        }
    }

    func testConvertsWinsWithoutStalemate() throws {
        for fen in ["8/8/8/3k4/8/8/8/KQ6 w - - 0 1", "8/8/8/3k4/8/8/8/KR6 w - - 0 1", "4k3/8/4K3/4P3/8/8/8/8 w - - 0 1"] {
            let engine = ChessEngine(hashMB: 8)
            var g = Game(position: try position(fen))
            while g.result == nil, g.moves.count < 160 {
                let r = engine.search(g.position, history: g.positions.dropLast(), limits: SearchLimits(moveTime: 20, maxNodes: 4000))
                XCTAssertTrue(g.play(r.best!.move))
            }
            XCTAssertEqual(g.result, .checkmate(winner: .white), g.sans.joined(separator: " "))
        }
    }

    func testRepetitionAndFiftyMoves() throws {
        // Üçüncü tekrarı tamamlayan hamle 0, en iyi hamle hâlâ kazanç
        var g = Game(position: try position("7k/8/8/8/8/4Q3/8/K7 b - - 0 1"))
        for u in ["h8h7", "e3e2", "h7h8", "e2e3", "h8h7", "e3e2", "h7h8"] { XCTAssertTrue(g.play(Move(uci: u)!)) }
        XCTAssertNil(g.result)
        for past in [Array(g.positions.dropLast()), g.positions] { // geçerli konum geçmişe katılsa da bozulmaz
            let r = ChessEngine(hashMB: 4).search(g.position, history: past, limits: SearchLimits(maxDepth: 3, moveTime: 20), multiPV: 99)
            XCTAssertEqual(r.lines.first { $0.move.uci == "e2e3" }?.score, 0)
            XCTAssertGreaterThan(r.best!.score, 700)
        }
        let fresh = ChessEngine(hashMB: 4).search(g.position, limits: SearchLimits(maxDepth: 3, moveTime: 20), multiPV: 99)
        XCTAssertGreaterThan(fresh.lines.first { $0.move.uci == "e2e3" }!.score, 700)

        // Sürekli şah: geri kalan taraf beraberliği bulur.
        let escape = try position("6k1/6p1/8/6Q1/8/8/1r4PP/q5BK w - - 0 1")
        let r = ChessEngine(hashMB: 4).search(escape, limits: SearchLimits(maxDepth: 8, moveTime: 20))
        XCTAssertEqual(r.best!.score, 0, r.best!.pv.map(\.uci).joined(separator: " "))
        // 50 hamle: tek ilerleme piyon sürmek ya da almak
        let stale = try position("7k/8/8/8/8/4P3/2Q5/K7 w - - 99 90")
        let s = ChessEngine(hashMB: 4).search(stale, limits: SearchLimits(maxDepth: 3, moveTime: 20), multiPV: 99)
        XCTAssertEqual(s.best!.move.uci, "e3e4")
        XCTAssertGreaterThan(s.best!.score, 500)
        XCTAssertEqual(s.lines[1].score, 0)
    }

    func testMultiPVIsExact() throws {
        for fen in [Self.crowded[1], Self.crowded[3], "6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1"] {
            let p = try position(fen)
            let r = ChessEngine(hashMB: 4).search(p, limits: SearchLimits(maxDepth: 3, moveTime: 30), multiPV: 500)
            assertSane(r, p, count: 500)
            XCTAssertEqual(r.depth, 3)
            assertSane(ChessEngine(hashMB: 4).search(p, limits: SearchLimits(maxDepth: 4, moveTime: 30), multiPV: 3), p, count: 3)
        }
    }

    func testLimits() throws {
        let engine = ChessEngine(hashMB: 8)
        for (seconds, lines) in [(0.05, 1), (0.3, 1), (0.3, 5)] {
            for fen in Self.crowded.prefix(5) {
                let p = try position(fen)
                let start = Date()
                let r = engine.search(p, limits: SearchLimits(moveTime: seconds), multiPV: lines)
                let elapsed = Date().timeIntervalSince(start)
                assertSane(r, p, count: lines)
                // Paylaşılan makinede pay bırakılır; yayın derlemesinde sapma birkaç ms'dir.
                XCTAssertLessThan(elapsed, seconds + 0.25, fen)
            }
        }
        let nodes = engine.search(.start, limits: SearchLimits(moveTime: 20, maxNodes: 3000))
        XCTAssertLessThanOrEqual(nodes.nodes, 3000)
        for bad in [0, -1, Double.nan] {
            assertSane(engine.search(.start, limits: SearchLimits(maxDepth: 0, moveTime: bad, maxNodes: -5), multiPV: 0), .start, count: 1)
        }
    }

    func testCancellation() throws {
        for fen in Self.crowded {
            let p = try position(fen)
            assertSane(ChessEngine(hashMB: 1).search(p, limits: SearchLimits(), multiPV: 4, isCancelled: { true }), p, count: 4)
        }
        // İptalde bile bedava veziri alır, tek hamlelik matı görür.
        let mate = try position("6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1")
        XCTAssertEqual(ChessEngine(hashMB: 1).search(mate, limits: SearchLimits(moveTime: 0)).best?.move.uci, "d1d8")

        let engine = ChessEngine(hashMB: 1), cancelled = Box(false), done = expectation(description: "iptal")
        Thread.detachNewThread {
            let r = engine.search(.start, limits: SearchLimits(moveTime: 30), isCancelled: { cancelled.value })
            XCTAssertNotNil(r.best)
            done.fulfill()
        }
        Thread.sleep(forTimeInterval: 0.1)
        cancelled.value = true
        wait(for: [done], timeout: 3)
    }

    func testFinishedGamesAndDeterminism() throws {
        for fen in ["7k/5Q2/6K1/8/8/8/8/8 b - - 0 1", "R5k1/5ppp/8/8/8/8/8/6K1 b - - 0 1"] {
            XCTAssertTrue(ChessEngine(hashMB: 1).search(try position(fen), limits: SearchLimits()).lines.isEmpty)
        }
        let p = try position(Self.crowded[1])
        let a = ChessEngine(hashMB: 2).search(p, limits: SearchLimits(moveTime: 30, maxNodes: 20_000), multiPV: 2)
        let b = ChessEngine(hashMB: 2).search(p, limits: SearchLimits(moveTime: 30, maxNodes: 20_000), multiPV: 2)
        XCTAssertEqual(a.lines, b.lines)
        XCTAssertEqual(a.nodes, b.nodes)
    }

    /// Kalabalık konumlar ve derin oyun sonları, macOS arka plan iş parçacığı yığını (512 KB) içinde taşmamalı.
    func testSurvivesExtremePositionsOnSmallStack() throws {
        let done = expectation(description: "yığın")
        let extremes = try (Self.crowded + ["8/8/8/8/8/2k5/8/K6R w - - 95 80", "8/k7/3p4/p2P1p2/P2P1P2/8/8/K7 w - - 0 1"]).map { try position($0) }
        let thread = Thread {
            let engine = ChessEngine(hashMB: 4)
            for p in extremes {
                _ = engine.search(p, limits: SearchLimits(moveTime: 0.6))
                _ = engine.search(p, limits: SearchLimits(moveTime: 0.2), multiPV: 300)
            }
            done.fulfill()
        }
        thread.stackSize = 512 << 10
        thread.start()
        wait(for: [done], timeout: 60)
    }

    /// Taş üstünlüğü olan ama kazanılamayan sonlar
    func testKnownDrawnEndgames() throws {
        for fen in ["k7/8/1K6/P7/8/4B3/8/8 w - - 0 1", "8/8/8/8/p7/1k6/8/K2b4 b - - 0 1", "7k/8/6K1/7P/8/3B4/8/8 w - - 0 1"] {
            XCTAssertLessThan(abs(ChessEngine.evaluate(Position(fen: fen)!)), 60, fen)
        }
        // Doğru renkteki fil ve köşeye varamamış şah kazanır.
        XCTAssertGreaterThan(ChessEngine.evaluate(Position(fen: "k7/8/1K6/P7/8/3B4/8/8 w - - 0 1")!), 300)
        XCTAssertGreaterThan(ChessEngine.evaluate(Position(fen: "8/8/1K6/P7/8/4B1k1/8/8 w - - 0 1")!), 300)
        // Vezire karşı yedinci yataydaki kale piyonu tutar, at piyonu tutmaz.
        XCTAssertLessThan(abs(ChessEngine.evaluate(Position(fen: "8/8/8/8/3QK3/8/p7/1k6 w - - 0 1")!)), 250)
        XCTAssertGreaterThan(ChessEngine.evaluate(Position(fen: "8/8/8/8/3QK3/8/1p6/k7 w - - 0 1")!), 400)
        let engine = ChessEngine(hashMB: 8)
        let push = engine.search(Position(fen: "8/6k1/8/7p/6P1/4K3/4B3/8 w - - 0 1")!, limits: SearchLimits(maxDepth: 12, maxNodes: 2_000_000))
        XCTAssertEqual(push.best?.move, Move(uci: "g4g5"), "gxh5 yanlış renkli fille berabere kalır")
    }

    func testEvaluation() throws {
        XCTAssertEqual(ChessEngine.evaluate(.start), ChessEngine.evaluate(try position("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1")))
        XCTAssertGreaterThan(ChessEngine.evaluate(try position("4k3/8/8/8/8/8/8/Q3K3 w - - 0 1")), 700)
        XCTAssertLessThan(ChessEngine.evaluate(try position("4k3/8/8/8/8/8/8/Q3K3 b - - 0 1")), -700)
        // Tek hafif taş kazandırmaz
        XCTAssertLessThan(abs(ChessEngine.evaluate(try position("4k3/8/8/8/8/8/8/B3K3 w - - 0 1"))), 60)
        for fen in Self.crowded {
            let p = try position(fen)
            XCTAssertEqual(ChessEngine.evaluate(p), ChessEngine.evaluate(flipped(p)), fen)
        }
    }
}
