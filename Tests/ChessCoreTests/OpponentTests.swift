import XCTest
@testable import ChessCore

final class OpponentTests: XCTestCase {
    private let positions = [
        "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5Q2/PPPP1PPP/RNB1K1NR w KQkq - 4 4",
        "r2q1rk1/pp2bppp/2n1bn2/3p4/3N4/2N1B3/PPP1BPPP/R2Q1RK1 b - - 3 11",
        "8/5pk1/6p1/3P4/5PK1/8/8/8 w - - 0 1",
        "4k3/P7/8/8/8/8/8/4K3 w - - 0 1",
        "rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2",
        "r3k2r/8/8/8/4q3/8/8/R3K2R w KQkq - 0 1",
    ]

    private func game(_ fen: String) throws -> Game { Game(position: try XCTUnwrap(Position(fen: fen))) }

    func testRoster() {
        let all = Opponent.all
        XCTAssertEqual(all.count, 7)
        XCTAssertEqual(all.first?.id, "cirak")
        XCTAssertEqual(all.map(\.rating), all.map(\.rating).sorted())
        XCTAssertEqual(Set(all.map(\.rating)).count, 7)
        XCTAssertGreaterThanOrEqual(all.last?.rating ?? 0, 2200)
        XCTAssertEqual(Set(all.map(\.id)), Set(OpponentMind.all.keys))
        XCTAssertEqual(Set(all.map(\.id)), Set(OpponentVoice.all.keys))
        XCTAssertEqual(Set(all.map(\.symbol)).count, 7)
        for o in all {
            XCTAssertEqual(o.colors.count, 2)
            for c in o.colors { XCTAssertTrue(c.count == 6 && UInt32(c, radix: 16) != nil, c) }
            XCTAssertTrue((2...4).contains(o.style.split(separator: " ").count), o.style)
            XCTAssertFalse(o.bio.isEmpty)
        }
        XCTAssertEqual(Opponent.with(id: "yok").id, "cirak")
    }

    func testVoicesAreCompleteShortAndDistinct() {
        let frequent: Set<OpponentEvent> = [.greeting, .playerCapture, .ownCapture, .playerBlunder, .playerBrilliant,
                                            .givesCheck, .inCheck, .win, .loss]
        var seen: Set<String> = []
        for (id, voice) in OpponentVoice.all {
            for event in OpponentEvent.allCases {
                let lines = voice.lines[event] ?? []
                XCTAssertGreaterThanOrEqual(lines.count, frequent.contains(event) ? 4 : 2, "\(id) \(event)")
                for line in lines {
                    XCTAssertLessThanOrEqual(line.count, 70, line)
                    XCTAssertTrue(seen.insert(line).inserted, "Yinelenen replik: \(line)")
                }
            }
        }
    }

    func testSilenceAndDeterminismOfLines() {
        let always: Set<OpponentEvent> = [.greeting, .win, .loss, .draw, .drawAccepted, .drawDeclined]
        for o in Opponent.all {
            for event in OpponentEvent.allCases {
                let spoken = (0..<300).compactMap { o.line(for: event, seed: $0) }
                XCTAssertEqual(spoken, (0..<300).compactMap { o.line(for: event, seed: $0) })
                if always.contains(event) {
                    XCTAssertEqual(spoken.count, 300, "\(o.id) \(event)")
                } else {
                    XCTAssertTrue((30...280).contains(spoken.count), "\(o.id) \(event): \(spoken.count)")
                }
                XCTAssertEqual(Set(spoken), Set(OpponentVoice.with(id: o.id).lines[event] ?? []))
            }
        }
    }

    func testLinesFitTheMoment() {
        let short = LineContext(plies: 12), long = LineContext(plies: 90), drop = LineContext(plies: 12, isMaterialLost: true)
        for o in Opponent.all {
            for event in OpponentEvent.allCases {
                for context in [short, long, drop] {
                    let spoken = Set((0..<200).compactMap { o.line(for: event, seed: $0, context: context) })
                    XCTAssertFalse(spoken.isEmpty, "\(o.id) \(event) susup kaldı")
                    for line in spoken { XCTAssertTrue(OpponentVoice.needs[line]?.isMet(by: context) ?? true, line) }
                }
                let all = OpponentVoice.with(id: o.id).lines[event] ?? []
                guard all.count > 1 else { continue }
                for seed in 0..<100 as Range<UInt64> { XCTAssertNotEqual(o.line(for: event, seed: seed, avoiding: [all[0]]), all[0]) }
            }
        }
        // Tablodaki her replik gerçekten var.
        let known = Set(Opponent.all.flatMap { OpponentVoice.with(id: $0.id).lines.values.flatMap { $0 } })
        XCTAssertEqual(Set(OpponentVoice.needs.keys).subtracting(known), [])
    }

    func testGambitTasteLooksAhead() throws {
        var g = Game(); g.play(Move(uci: "e2e4")!); g.play(Move(uci: "c7c5")!)
        XCTAssertGreaterThan(OpeningBook.sharpness(of: Move(uci: "d2d4")!, in: g.position), 0.9, "Smith-Morra yolu")
        g = Game()
        XCTAssertLessThan(OpeningBook.sharpness(of: Move(uci: "c2c4")!, in: Position(fen: "rnbqkbnr/ppp1pppp/8/3p4/3P4/8/PPP1PPPP/RNBQKBNR w KQkq - 0 2")!), 0.3,
                          "Vezir Gambiti sakin bir açılıştır")
    }

    func testMovesAreLegalAcrossSeeds() throws {
        let engine = ChessEngine(hashMB: 4)
        for o in Opponent.all {
            var mind = OpponentMind.with(id: o.id)
            mind.nodes = min(mind.nodes, 3_000)
            for fen in positions {
                let g = try game(fen)
                for seed in UInt64(0)..<3 {
                    let move = mind.chooseMove(in: g, engine: engine, seed: seed, isCancelled: { false })
                    XCTAssertTrue(move.map(g.position.isLegal) ?? false, "\(o.id) \(fen)")
                }
            }
        }
    }

    func testSameSeedSameMove() throws {
        let g = try game(positions[1])
        for o in Opponent.all {
            var mind = OpponentMind.with(id: o.id)
            mind.nodes = 3_000
            mind.time = 30
            let picks = (0..<2).map { _ in
                mind.chooseMove(in: g, engine: ChessEngine(hashMB: 4), seed: 42, isCancelled: { false })
            }
            XCTAssertNotNil(picks[0])
            XCTAssertEqual(picks[0], picks[1], o.id)
        }
    }

    func testNoMoveWhenCancelledOrOver() throws {
        let engine = ChessEngine(hashMB: 4)
        let mated = Game(startFEN: Position.startFEN, uciMoves: ["f2f3", "e7e5", "g2g4", "d8h4"])!
        var resigned = Game()
        resigned.resign(.white)
        for o in Opponent.all {
            XCTAssertNil(o.chooseMove(in: Game(), engine: engine, seed: 1, isCancelled: { true }))
            XCTAssertNil(o.chooseMove(in: try game(positions[1]), engine: engine, seed: 1, isCancelled: { true }))
            XCTAssertNil(o.chooseMove(in: mated, engine: engine, seed: 1))
            XCTAssertNil(o.chooseMove(in: resigned, engine: engine, seed: 1))
        }
    }

    /// Açılışta aynı oyun tekrar tekrar oynanmaz.
    func testOpeningsVary() {
        let engine = ChessEngine(hashMB: 4)
        for o in Opponent.all {
            let firsts = Set((0..<12).compactMap { o.chooseMove(in: Game(), engine: engine, seed: $0) })
            XCTAssertGreaterThan(firsts.count, 1, o.id)
        }
    }

    func testStrongerPlayersDoNotMissMateOrHangTheQueen() throws {
        let engine = ChessEngine(hashMB: 4)
        let mate = try game("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1")
        // Siyah kale e2'deki veziri tehdit ediyor.
        let attacked = try game("4r1k1/pp3ppp/2n5/3p4/3P4/2N5/PP2QPPP/6K1 w - - 0 1")
        for o in Opponent.all where o.rating >= 1000 {
            var mind = OpponentMind.with(id: o.id)
            mind.nodes = min(mind.nodes, 10_000)
            let choose = { (g: Game, seed: UInt64) in mind.chooseMove(in: g, engine: engine, seed: seed, isCancelled: { false }) }
            let mates = (0..<10).filter { choose(mate, $0)?.uci == "a1a8" }.count
            XCTAssertGreaterThanOrEqual(mates, 8, o.id)
            var hung = 0
            for seed in UInt64(0)..<6 {
                let move = try XCTUnwrap(choose(attacked, seed))
                var next = attacked
                next.play(move)
                let best = engine.search(next.position, limits: SearchLimits(maxDepth: 2, moveTime: 5)).best?.move
                if best.flatMap(next.position.capturedPiece)?.kind == .queen { hung += 1 }
            }
            XCTAssertLessThanOrEqual(hung, 1, o.id)
        }
    }

    /// Tarzlar tahtada görünür: Rıza takası Cem'den, Cem gambiti Halim Usta'dan daha çok sever.
    func testStylesShowOnTheBoard() throws {
        let engine = ChessEngine(hashMB: 4)
        let spanish = try game("r1bqkb1r/pppp1ppp/2n2n2/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4")
        func trades(_ id: String) -> Int {
            (0..<16).filter { Opponent.with(id: id).chooseMove(in: spanish, engine: engine, seed: $0)?.uci == "b5c6" }.count
        }
        XCTAssertGreaterThan(trades("taksici"), trades("tiyatrocu"))
        let kingPawn = Game(startFEN: Position.startFEN, uciMoves: ["e2e4", "e7e5"])!
        func gambits(_ id: String) -> Int {
            (0..<100).filter { Opponent.with(id: id).chooseMove(in: kingPawn, engine: engine, seed: $0)?.uci == "f2f4" }.count
        }
        XCTAssertGreaterThan(gambits("tiyatrocu"), gambits("saatci"))
    }

    /// Kısa bir güç denemesi: bir üst müdavim, iki alttakini açık farkla geçmeli.
    func testStrongerBeatsWeaker() {
        let white = ChessEngine(hashMB: 4), black = ChessEngine(hashMB: 4)
        let ids = ["cirak", "balikci"]
        var points = 0.0
        for round in 0..<4 {
            let strongIsWhite = round % 2 == 0
            var game = Game()
            while game.result == nil, game.moves.count < 90 {
                let isStrong = (game.position.sideToMove == .white) == strongIsWhite
                let engine = isStrong ? white : black
                let seed = UInt64(round * 1_000 + game.moves.count)
                guard let move = Opponent.with(id: ids[isStrong ? 1 : 0]).chooseMove(in: game, engine: engine, seed: seed)
                else { break }
                game.play(move)
            }
            let strong: PieceColor = strongIsWhite ? .white : .black
            if let result = game.result {
                points += result.winner == nil ? 0.5 : result.winner == strong ? 1 : 0
            } else {
                let score = ChessEngine.evaluate(game.position) * (game.position.sideToMove == strong ? 1 : -1)
                points += score > 200 ? 1 : score < -200 ? 0 : 0.5
            }
        }
        XCTAssertGreaterThanOrEqual(points, 3)
    }
}
