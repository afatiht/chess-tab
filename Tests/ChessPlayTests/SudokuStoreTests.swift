@testable import ChessPlay
import SudokuCore
import XCTest

@MainActor final class SudokuStoreTests: XCTestCase {
    private var directory: URL!
    private var settings: AppSettings!
    private var suite = ""
    /// 2 Ocak 2027 cumartesi, öğlen (UTC)
    private var clock = Date(timeIntervalSince1970: 20_820 * 86_400 + 43_200)

    override func setUp() async throws {
        suite = "chesstab-sudoku-\(UUID().uuidString)"
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        settings = AppSettings(defaults: UserDefaults(suiteName: suite)!)
    }
    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func makeStore() -> SudokuStore {
        SudokuStore(settings: settings, directory: directory, now: { [unowned self] in MainActor.assumeIsolated { self.clock } })
    }
    private var today: Int {
        Int(((clock.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: clock))) / 86_400).rounded(.down))
    }
    private func firstEmpty(_ store: SudokuStore) -> Int { store.entries.firstIndex(of: 0)! }
    private func wrongDigit(_ store: SudokuStore, at cell: Int) -> Int { store.puzzle!.solution[cell] % 9 + 1 }
    /// Son kutu dışında hepsini doğru doldurur; son boş kutuyu döndürür.
    private func fillAllButOne(_ store: SudokuStore) -> Int {
        let empty = (0..<81).filter { store.entries[$0] == 0 }
        for cell in empty.dropLast() {
            store.select(cell)
            store.enter(store.puzzle!.solution[cell])
        }
        return empty.last!
    }

    func testStartsEmptyAndPicksAPuzzle() {
        let store = makeStore()
        XCTAssertNil(store.puzzle)
        XCTAssertEqual(store.status, "Bir bulmaca seç.")
        store.enter(5)
        store.requestHint()
        XCTAssertNil(store.puzzle)

        store.start(.easy, seed: 1)
        XCTAssertEqual(store.puzzle?.level, .easy)
        XCTAssertEqual(store.entries, store.puzzle?.givens)
        XCTAssertFalse(store.hasProgress)
        XCTAssertEqual(store.title, "Sudoku")
        XCTAssertEqual(store.status, "\(store.emptyCount) kutu kaldı")
        XCTAssertEqual(store.lastEvent?.event, .started)
    }

    func testEnteringTogglingAndErasing() {
        let store = makeStore()
        store.start(.easy, seed: 1)
        let cell = firstEmpty(store), digit = store.puzzle!.solution[cell]
        store.enter(digit)
        XCTAssertEqual(store.entries[cell], 0, "kutu seçilmeden rakam girilmez")

        store.select(cell)
        store.enter(digit)
        XCTAssertEqual(store.entries[cell], digit)
        XCTAssertTrue(store.hasProgress)
        XCTAssertEqual(store.remaining(digit), 9 - store.entries.filter { $0 == digit }.count)
        store.enter(digit)
        XCTAssertEqual(store.entries[cell], 0, "aynı rakam ikinci kez silinir")
        store.enter(digit)
        store.erase()
        XCTAssertEqual(store.entries[cell], 0)

        let given = store.puzzle!.givens.firstIndex { $0 != 0 }!
        store.select(given)
        store.enter(store.puzzle!.givens[given] % 9 + 1)
        store.erase()
        XCTAssertEqual(store.entries[given], store.puzzle!.givens[given], "verilen rakam değişmez")
        XCTAssertTrue(store.isGiven(given))
    }

    func testArrowKeysStayOnTheGrid() {
        let store = makeStore()
        store.start(.easy, seed: 1)
        store.moveSelection(dx: 1, dy: 0)
        XCTAssertEqual(store.selected, 40, "ilk tuş ortadan başlar")
        store.moveSelection(dx: 1, dy: -1)
        XCTAssertEqual(store.selected, 32)
        for _ in 0..<12 { store.moveSelection(dx: 1, dy: -1) }
        XCTAssertEqual(store.selected, 8)
        for _ in 0..<12 { store.moveSelection(dx: -1, dy: 1) }
        XCTAssertEqual(store.selected, 72)
    }

    func testNotesAreClearedByPlacedDigits() {
        let store = makeStore()
        store.start(.medium, seed: 2)
        let cell = firstEmpty(store), digit = store.puzzle!.solution[cell]
        let peer = SudokuPuzzle.peers(of: cell).first { store.entries[$0] == 0 }!
        store.isNoting = true
        store.select(peer)
        store.enter(digit)
        store.enter(digit == 9 ? 1 : digit + 1)
        XCTAssertEqual(store.notes[peer].nonzeroBitCount, 2)
        XCTAssertEqual(store.entries[peer], 0)
        store.enter(digit == 9 ? 1 : digit + 1)
        XCTAssertEqual(store.notes[peer], 1 << UInt16(digit), "aynı not ikinci kez silinir")

        store.isNoting = false
        store.select(cell)
        store.enter(digit)
        XCTAssertEqual(store.notes[peer], 0, "yerleşen rakam komşu notlardan düşer")
        store.undo()
        XCTAssertEqual(store.entries[cell], 0)
        XCTAssertEqual(store.notes[peer], 1 << UInt16(digit), "geri alma notları da geri getirir")

        store.select(peer)
        store.erase()
        XCTAssertEqual(store.notes[peer], 0)
    }

    func testMistakesAreCountedOnlyWhenChecksAreOn() {
        let store = makeStore()
        store.start(.easy, seed: 3)
        let cell = firstEmpty(store)
        store.select(cell)
        store.enter(wrongDigit(store, at: cell))
        XCTAssertEqual(store.mistakes, 1)
        XCTAssertTrue(store.isWrong(cell))
        XCTAssertEqual(store.lastEvent?.event, .illegal)
        store.enter(store.puzzle!.solution[cell])
        XCTAssertFalse(store.isWrong(cell))
        XCTAssertEqual(store.mistakes, 1)

        settings.sudokuChecksOn = false
        let next = firstEmpty(store), wrong = wrongDigit(store, at: next)
        store.select(next)
        store.enter(wrong)
        XCTAssertEqual(store.mistakes, 1, "denetim kapalıyken hata sayılmaz")
        XCTAssertEqual(store.isWrong(next), SudokuPuzzle.peers(of: next).contains { store.entries[$0] == wrong },
                       "denetim kapalıyken yalnız göze görünen yineleme işaretlenir")
    }

    func testFullButWrongGridSaysSo() {
        settings.sudokuChecksOn = false
        let store = makeStore()
        store.start(.easy, seed: 4)
        let last = fillAllButOne(store)
        store.select(last)
        store.enter(wrongDigit(store, at: last))
        XCTAssertTrue(store.isFull)
        XCTAssertFalse(store.isSolved)
        XCTAssertEqual(store.status, "Bir yerde hata var; rakamları gözden geçir.")
        XCTAssertEqual(store.stats.solvedCount, 0)
    }

    func testSolvingRecordsStatsOnce() {
        let store = makeStore()
        store.setActive(true)
        store.start(.medium, seed: 5)
        let last = fillAllButOne(store)
        clock += 90
        store.select(last)
        store.enter(store.puzzle!.solution[last])
        XCTAssertTrue(store.isSolved)
        XCTAssertFalse(store.isRunning)
        XCTAssertEqual(store.lastEvent?.event, .puzzleSolved)
        XCTAssertEqual(store.stats.solved, [0, 1, 0, 0])
        XCTAssertEqual(store.stats.best[1], 90)
        XCTAssertEqual(store.stats.average(.medium), 90)
        XCTAssertNil(store.stats.average(.hard))
        XCTAssertEqual(store.stats.flawless, 1)
        XCTAssertEqual(store.status, "Çözüldü · 1:30")
        XCTAssertFalse(store.canUndo, "çözülen bulmaca geri alınmaz")
        store.enter(3)
        store.erase()
        store.requestHint()
        XCTAssertTrue(store.isSolved)
        XCTAssertEqual(store.stats.solvedCount, 1)

        store.start(.medium, seed: 6)
        let other = fillAllButOne(store)
        clock += 30
        store.requestHint()
        store.requestHint()
        XCTAssertTrue(store.isSolved, "ipucunu yinelemek adımı uygular")
        XCTAssertEqual(store.entries[other], store.puzzle!.solution[other])
        XCTAssertEqual(store.stats.solved[1], 2)
        XCTAssertEqual(store.stats.best[1], 30)
        XCTAssertEqual(store.stats.average(.medium), 60)
        XCTAssertEqual(store.stats.flawless, 1, "ipuçlu çözüm kusursuz sayılmaz")
    }

    func testClockStopsWhenHiddenAndWhenIdle() {
        let store = makeStore()
        store.start(.easy, seed: 7)
        clock += 50
        XCTAssertEqual(store.elapsed, 0, "ekran görünmüyorken süre işlemez")
        store.setActive(true)
        XCTAssertTrue(store.isRunning)
        clock += 40
        XCTAssertEqual(store.elapsed, 40)
        store.setActive(false)
        clock += 500
        XCTAssertEqual(store.elapsed, 40)

        store.setActive(true)
        clock += 1000
        XCTAssertEqual(store.elapsed, 160, "iki dakika dokunulmayınca saat bekler")
        XCTAssertEqual(store.idleLeft, 0)
        store.select(3)
        clock += 10
        XCTAssertEqual(store.elapsed, 170, "dokununca yeniden işler")
        XCTAssertEqual(store.idleLeft, 110)
        XCTAssertEqual(SudokuStore.clock(170), "2:50")
        XCTAssertEqual(SudokuStore.clock(3845), "1:04:05")
    }

    func testHintShowsThenApplies() {
        let store = makeStore()
        store.start(.hard, seed: 8)
        store.requestHint()
        let hint = store.hint!
        XCTAssertEqual(hint.kind, .place)
        XCTAssertEqual(store.selected, hint.cell)
        XCTAssertEqual(store.entries[hint.cell], 0, "ilk istek yalnız gösterir")
        XCTAssertEqual(store.hintCount, 1)
        XCTAssertEqual(store.lastEvent?.event, .hint)
        store.requestHint()
        XCTAssertEqual(store.entries[hint.cell], hint.digit)
        XCTAssertNil(store.hint)
        XCTAssertEqual(store.hintCount, 1)

        let cell = firstEmpty(store)
        store.select(cell)
        store.enter(wrongDigit(store, at: cell))
        store.requestHint()
        XCTAssertEqual(store.hint?.kind, .fix)
        XCTAssertEqual(store.hint?.cell, cell)
        store.requestHint()
        XCTAssertEqual(store.entries[cell], 0, "yinelenen düzeltme ipucu yanlışı siler")

        store.requestHint()
        XCTAssertNotNil(store.hint)
        store.select(firstEmpty(store))
        store.enter(1)
        XCTAssertNil(store.hint, "oyuncu oynayınca ipucu kalkar")
    }

    func testRestartKeepsTheClockAndMistakes() {
        let store = makeStore()
        store.setActive(true)
        store.start(.easy, seed: 9)
        let cell = firstEmpty(store)
        store.select(cell)
        store.enter(wrongDigit(store, at: cell))
        clock += 25
        store.restart()
        XCTAssertEqual(store.entries, store.puzzle!.givens)
        XCTAssertEqual(store.mistakes, 1)
        XCTAssertEqual(store.elapsed, 25)
        XCTAssertFalse(store.canUndo)
    }

    func testReopeningRestoresEverything() {
        var store = makeStore()
        store.setActive(true)
        store.start(.hard, seed: 10)
        let puzzle = store.puzzle!
        let cell = firstEmpty(store)
        store.select(cell)
        store.enter(puzzle.solution[cell])
        let noted = firstEmpty(store)
        store.isNoting = true
        store.select(noted)
        store.enter(4)
        store.enter(7)
        clock += 33
        store.requestHint()
        store.saveNow()

        store = makeStore()
        XCTAssertEqual(store.puzzle, puzzle)
        XCTAssertEqual(store.entries[cell], puzzle.solution[cell])
        XCTAssertEqual(store.notes[noted], (1 << 4) | (1 << 7))
        XCTAssertEqual(store.elapsed, 33)
        XCTAssertEqual(store.hintCount, 1)
        XCTAssertFalse(store.isRunning)
        XCTAssertFalse(store.isNoting)
        XCTAssertTrue(store.hasProgress)
    }

    func testDamagedFileFallsBackToTheBackup() throws {
        var store = makeStore()
        store.start(.easy, seed: 11)
        let puzzle = store.puzzle!
        store.saveNow()
        try Data("{bozuk".utf8).write(to: directory.appendingPathComponent("sudoku.json"))
        store = makeStore()
        XCTAssertEqual(store.puzzle, puzzle)

        // Bulmacası bozuk kayıt istatistiği götürmez.
        try Data(#"{"version":1,"puzzle":"123","stats":{"solved":[3,1],"best":[200],"days":[[5,6],[7,9]]}}"#.utf8)
            .write(to: directory.appendingPathComponent("sudoku.json"))
        store = makeStore()
        XCTAssertNil(store.puzzle)
        XCTAssertEqual(store.stats.solved, [3, 1, 0, 0])
        XCTAssertEqual(store.stats.best, [200, 0, 0, 0])
        XCTAssertEqual(store.stats.days, [[5, 9]])
    }

    func testNewerFileIsSetAsideNotOverwritten() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"version":9,"stats":{"solved":[1,0,0,0]}}"#.utf8).write(to: directory.appendingPathComponent("sudoku.json"))
        let store = makeStore()
        XCTAssertEqual(store.stats.solvedCount, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("sudoku.surum9.json").path))
    }

    func testDailyIsTheSameForEveryoneAndBuildsAStreak() {
        let store = makeStore()
        store.setActive(true)
        XCTAssertFalse(store.isDailyOpen)
        store.startDaily()
        XCTAssertEqual(store.puzzle, SudokuGenerator.daily(day: today))
        XCTAssertEqual(store.puzzle?.level, store.dailyLevel)
        XCTAssertEqual(store.title, "Günün sudokusu")
        XCTAssertTrue(store.isDailyOpen)

        let cell = firstEmpty(store)
        store.select(cell)
        store.enter(store.puzzle!.solution[cell])
        store.startDaily()
        XCTAssertEqual(store.entries[cell], store.puzzle!.solution[cell], "açık olan günün bulmacası baştan başlamaz")

        var last = fillAllButOne(store)
        store.select(last)
        store.enter(store.puzzle!.solution[last])
        XCTAssertTrue(store.isDailySolved)
        XCTAssertEqual(store.dailyStreak, 1)

        // Aynı günü ikinci kez çözmek sayılmaz.
        store.start(.easy, seed: 1)
        store.startDaily()
        last = fillAllButOne(store)
        store.select(last)
        store.enter(store.puzzle!.solution[last])
        XCTAssertEqual(store.stats.solvedCount, 1)

        clock += 86_400
        XCTAssertFalse(store.isDailySolved)
        XCTAssertFalse(store.isDailyOpen)
        XCTAssertEqual(store.dailyStreak, 1, "dünkü seri bugün çözülene dek geçerlidir")
        store.startDaily()
        last = fillAllButOne(store)
        store.select(last)
        store.enter(store.puzzle!.solution[last])
        XCTAssertEqual(store.dailyStreak, 2)
        clock += 86_400 * 2
        XCTAssertEqual(store.dailyStreak, 0)
    }

    func testSettingsRememberTheActiveGame() {
        XCTAssertEqual(settings.activeGame, .chess)
        XCTAssertTrue(settings.sudokuChecksOn)
        settings.activeGame = .sudoku
        settings.sudokuChecksOn = false
        let reopened = AppSettings(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(reopened.activeGame, .sudoku)
        XCTAssertFalse(reopened.sudokuChecksOn)
    }
}
