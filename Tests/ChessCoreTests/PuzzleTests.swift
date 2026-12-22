import XCTest
@testable import ChessCore

final class PuzzleTests: XCTestCase {
    func testLibraryShape() {
        let all = PuzzleLibrary.all
        XCTAssertGreaterThanOrEqual(all.count, 60)
        XCTAssertEqual(all.map(\.id), Array(1...all.count))
        XCTAssertEqual(Set(all.map(\.fen)).count, all.count)
        XCTAssertEqual(all.map(\.difficulty), all.map(\.difficulty).sorted())
        XCTAssertEqual(Set(all.map(\.difficulty)), [1, 2, 3])
        let white = all.filter { $0.goal.hasPrefix("Beyaz oynar, ") }.count
        XCTAssertGreaterThan(white, all.count / 3)
        XCTAssertLessThan(white, all.count * 2 / 3)
    }

    func testNoNearDuplicates() {
        let boards = PuzzleLibrary.all.map { Position(fen: $0.fen)!.board }
        for i in boards.indices {
            for j in 0..<i {
                let difference = zip(boards[i], boards[j]).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
                XCTAssertGreaterThanOrEqual(difference, 10, "\(i + 1) ve \(j + 1) çok benzer")
            }
        }
    }

    /// Çözüm, kuralların asıl kaynağı `Game` üzerinde baştan sona oynanır.
    func testSolutionsPlayOutToMate() {
        for puzzle in PuzzleLibrary.all {
            guard let start = Position(fen: puzzle.fen) else { XCTFail("#\(puzzle.id): geçersiz FEN"); continue }
            XCTAssertEqual(start.fen, puzzle.fen, "#\(puzzle.id)")
            XCTAssertEqual(puzzle.solution.count % 2, 1, "#\(puzzle.id)")
            var game = Game(position: start)
            for uci in puzzle.solution {
                XCTAssertNil(game.result, "#\(puzzle.id)")
                XCTAssertTrue(Move(uci: uci).map { game.play($0) } ?? false, "#\(puzzle.id): \(uci)")
            }
            XCTAssertEqual(game.result, .checkmate(winner: start.sideToMove), "#\(puzzle.id)")
            let side = start.sideToMove == .white ? "Beyaz" : "Siyah"
            XCTAssertEqual(puzzle.goal, "\(side) oynar, \((puzzle.solution.count + 1) / 2) hamlede mat")
        }
    }

    /// Bütün hamleler denenerek: daha kısa mat yok, çözenin hamlesi tek, rakip en uzun direnişi seçiyor.
    func testSolutionsAreProven() {
        let prover = MateProver()
        for puzzle in PuzzleLibrary.all {
            var position = Position(fen: puzzle.fen)!
            var length = (puzzle.solution.count + 1) / 2
            for (i, uci) in puzzle.solution.enumerated() {
                prover.load(position)
                if i % 2 == 0 {
                    if length > 1 { XCTAssertFalse(prover.canMate(in: length - 1), "#\(puzzle.id): daha kısa mat var") }
                    let winners = prover.matingMoves(in: length)
                    XCTAssertTrue(winners.contains(uci), "#\(puzzle.id): \(uci) mat etmiyor")
                    if length > 1 || puzzle.solution.count == 1 { XCTAssertEqual(winners, [uci], "#\(puzzle.id): çözüm tek değil") }
                    length -= 1
                }
                position = position.applying(Move(uci: uci)!)
            }
        }
    }

    func testDailyVisitsEveryPuzzleBeforeRepeating() {
        let n = PuzzleLibrary.all.count
        for start in [0, -n / 2, -10 * n - 7, 20_000] {
            XCTAssertEqual(Set((start..<start + n).map { PuzzleLibrary.daily(day: $0).id }).count, n)
        }
        for day in [-400, -1, 0, 1, 20_809] {
            XCTAssertEqual(PuzzleLibrary.daily(day: day), PuzzleLibrary.daily(day: day + n))
        }
        // Sabit değerler: sürümden sürüme günün bulmacası değişmemeli
        XCTAssertEqual([-1, 0, 1].map { PuzzleLibrary.daily(day: $0).id }, [77, 30, 103])
        _ = PuzzleLibrary.daily(day: .min)
        _ = PuzzleLibrary.daily(day: .max)
    }

    func testDailyMixesDifficulties() {
        for start in stride(from: -70, to: 210, by: 7) {
            let week = (start..<start + 7).map { PuzzleLibrary.daily(day: $0).difficulty }
            XCTAssertGreaterThanOrEqual(Set(week).count, 2, "\(start). günden başlayan hafta tekdüze")
        }
    }
}

/// Budamasız mat ispatı; hız için motorun tahtasını kullanır, aramasını kullanmaz.
private final class MateProver {
    private let board = EngineBoard()
    private var known: [UInt64: Bool] = [:]
    /// Mat tehdidini en son çürüten savunma: önce o denenir.
    private var refutations = [EngineMove](repeating: 0, count: 8)
    deinit { board.free() }

    func load(_ position: Position) {
        board.load(position)
        known.removeAll(keepingCapacity: true)
    }
    func matingMoves(in n: Int) -> [String] {
        legalMoves().filter { mates($0, in: n) }.map(\.publicMove.uci)
    }
    func canMate(in n: Int) -> Bool {
        let key = board.state.key ^ (UInt64(n) &* 0x9E37_79B9_7F4A_7C15)
        if let answer = known[key] { return answer }
        let answer = legalMoves().contains { mates($0, in: n) }
        known[key] = answer
        return answer
    }

    private func legalMoves() -> [EngineMove] {
        withUnsafeTemporaryAllocation(of: EngineMove.self, capacity: EngineBoard.maxMoves) { list in
            let n = board.generate(list.baseAddress!, checkers: board.checkers(), noisy: false)
            return Array(list[..<n])
        }
    }
    private func mates(_ move: EngineMove, in n: Int) -> Bool {
        board.make(move)
        defer { board.unmake(move) }
        if n == 1, board.checkers() == 0 { return false }
        var replies = legalMoves()
        if replies.isEmpty { return board.checkers() != 0 }
        if n == 1 { return false }
        if let i = replies.firstIndex(of: refutations[n]) { replies.swapAt(0, i) }
        for reply in replies {
            board.make(reply)
            let lost = canMate(in: n - 1)
            board.unmake(reply)
            if !lost { refutations[n] = reply; return false }
        }
        return true
    }
}
