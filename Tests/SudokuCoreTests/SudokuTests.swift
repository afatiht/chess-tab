import XCTest
@testable import SudokuCore

final class SudokuTests: XCTestCase {
    private let classic = "530070000600195000098000060800060003400803001700020006060000280000419005000080079"

    private func cells(_ text: String) -> [Int] { text.utf8.map { Int($0) - 48 } }

    // MARK: Çözücü

    func testSolverFindsTheOnlySolution() {
        XCTAssertEqual(SudokuSolver.count(cells(classic), limit: 2), 1)
        let solution = SudokuSolver.solve(cells(classic))!
        XCTAssertEqual(solution.map(String.init).joined(), "534678912672195348198342567859761423426853791713924856961537284287419635345286179")
    }

    func testSolverCountsAmbiguousAndBrokenGrids() {
        XCTAssertEqual(SudokuSolver.count(Array(repeating: 0, count: 81), limit: 2), 2)
        var broken = cells(classic)
        broken[2] = 5
        XCTAssertEqual(SudokuSolver.count(broken, limit: 2), 0)
        XCTAssertNil(SudokuSolver.solve(broken))
    }

    func testPuzzleTextRoundTrip() {
        let puzzle = SudokuPuzzle(text: classic, level: .medium)!
        XCTAssertEqual(puzzle.text, classic)
        XCTAssertEqual(puzzle.solution, SudokuSolver.solve(cells(classic)))
        XCTAssertNil(SudokuPuzzle(text: String(repeating: "0", count: 81), level: .easy), "çok çözümlü tablo bulmaca değildir")
        XCTAssertNil(SudokuPuzzle(text: "12345", level: .easy))
        XCTAssertNil(SudokuPuzzle(text: classic.replacingOccurrences(of: "5", with: "x"), level: .easy))
    }

    // MARK: Üreteç

    func testGeneratorIsDeterministic() {
        // Günün sudokusu her cihazda aynı olmalı; web testi de aynı tabloyu bekler.
        XCTAssertEqual(SudokuGenerator.daily(day: 20_820).text, Self.day20820)
        XCTAssertEqual(SudokuGenerator.make(level: .hard, seed: 7), SudokuGenerator.make(level: .hard, seed: 7))
        XCTAssertNotEqual(SudokuGenerator.make(level: .easy, seed: 7).givens, SudokuGenerator.make(level: .easy, seed: 8).givens)
    }

    static let day20820 = "030047000405600007000090500008009001040062070700000800009050000000004105000130080"

    func testEveryLevelIsUniqueAndAsHardAsPromised() {
        let needs: [SudokuLevel: ClosedRange<SudokuTechnique>] = [
            .easy: .hiddenSingle ... .nakedSingle, .medium: .hiddenSingle ... .nakedSingle,
            .hard: .locked ... .locked, .expert: .nakedPair ... .xWing,
        ]
        for level in SudokuLevel.allCases {
            for seed in 0..<4 as Range<UInt64> {
                let puzzle = SudokuGenerator.make(level: level, seed: seed)
                XCTAssertEqual(puzzle.level, level)
                XCTAssertEqual(SudokuSolver.count(puzzle.givens, limit: 2), 1, "\(level) \(seed)")
                XCTAssertEqual(SudokuSolver.solve(puzzle.givens), puzzle.solution)
                let grade = SudokuLogic.grade(puzzle.givens)
                XCTAssertTrue(grade.isSolved, "\(level) \(seed) mantıkla çözülmeli")
                XCTAssertTrue(needs[level]!.contains(grade.hardest), "\(level) \(seed): \(grade.hardest)")
                let count = puzzle.givens.filter { $0 != 0 }.count
                switch level {
                case .easy: XCTAssertTrue((38...40).contains(count), "\(count)")
                case .medium: XCTAssertTrue((30...33).contains(count), "\(count)")
                default: XCTAssertTrue((17...32).contains(count), "\(count)")
                }
            }
        }
    }

    func testEasyPuzzlesAreSymmetric() {
        let givens = SudokuGenerator.make(level: .easy, seed: 3).givens
        for cell in 0..<81 { XCTAssertEqual(givens[cell] == 0, givens[80 - cell] == 0) }
    }

    func testDailyLevelFollowsTheWeek() {
        // 5 Ocak 1970 pazartesiydi.
        XCTAssertEqual((4...10).map { SudokuGenerator.dailyLevel(day: $0) }, [.easy, .easy, .medium, .medium, .hard, .hard, .expert])
        XCTAssertEqual(SudokuGenerator.dailyLevel(day: -4), .expert)
        XCTAssertEqual(SudokuGenerator.daily(day: 20_820).level, SudokuGenerator.dailyLevel(day: 20_820))
        XCTAssertNotEqual(SudokuGenerator.daily(day: 20_820).givens, SudokuGenerator.daily(day: 20_827).givens)
    }

    // MARK: İpucu

    func testHintsAloneSolveEveryLevel() {
        for level in SudokuLevel.allCases {
            let puzzle = SudokuGenerator.make(level: level, seed: 11)
            var entries = puzzle.givens, titles = Set<String>()
            while let hint = puzzle.hint(for: entries) {
                XCTAssertEqual(hint.kind, .place, "\(level): \(hint.text)")
                XCTAssertEqual(entries[hint.cell], 0)
                XCTAssertEqual(hint.digit, puzzle.solution[hint.cell], hint.text)
                XCTAssertFalse(hint.cells.contains(hint.cell))
                XCTAssertFalse(hint.text.isEmpty)
                titles.insert(hint.title)
                entries[hint.cell] = hint.digit
            }
            XCTAssertEqual(entries, puzzle.solution)
            XCTAssertTrue(titles.isSubset(of: ["Tek yer", "Tek aday"]))
        }
    }

    func testHardHintsExplainTheElimination() {
        let puzzle = SudokuGenerator.make(level: .hard, seed: 11)
        var entries = puzzle.givens, explained = 0
        while let hint = puzzle.hint(for: entries) {
            if hint.text.contains("Böylece") {
                explained += 1
                XCTAssertTrue(hint.text.contains("yalnız"), hint.text)
                XCTAssertFalse(hint.cells.isEmpty)
            }
            entries[hint.cell] = hint.digit
        }
        XCTAssertGreaterThan(explained, 0, "zor bulmacada en az bir adım eleme ister")
    }

    func testHintPointsAtAMistakeFirst() {
        let puzzle = SudokuPuzzle(text: classic, level: .medium)!
        var entries = puzzle.givens
        let cell = entries.firstIndex(of: 0)!
        entries[cell] = puzzle.solution[cell] % 9 + 1
        let hint = puzzle.hint(for: entries)!
        XCTAssertEqual(hint.kind, .fix)
        XCTAssertEqual(hint.cell, cell)
        XCTAssertNil(puzzle.hint(for: puzzle.solution))
    }

    func testHintRevealsWhenLogicRunsOut() {
        // Bilinen en zor bulmacalardan biri: buradaki teknikler yetmez.
        let puzzle = SudokuPuzzle(text: "800000000003600000070090200050007000000045700000100030001000068008500010090000400", level: .expert)!
        var entries = puzzle.givens, reveals = 0
        while let hint = puzzle.hint(for: entries) {
            if hint.kind == .reveal { reveals += 1 }
            XCTAssertEqual(hint.digit, puzzle.solution[hint.cell])
            entries[hint.cell] = hint.digit
        }
        XCTAssertEqual(entries, puzzle.solution)
        XCTAssertGreaterThan(reveals, 0)
    }

    func testFirstHintOfAClassicPuzzleReadsNaturally() {
        let hint = SudokuPuzzle(text: classic, level: .medium)!.hint(for: cells(classic))!
        XCTAssertEqual(hint.title, "Tek yer")
        XCTAssertTrue(hint.text.hasSuffix("tek kutu burası."), hint.text)
    }
}
