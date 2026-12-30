@testable import ChessCore
import XCTest
@testable import ChessPlay

@MainActor final class GameStoreTests: XCTestCase {
    private var directory: URL!
    private var settings: AppSettings!
    private var suite = ""
    private var clock = Date(timeIntervalSince1970: 1_790_000_000)

    private static let quick = Timing(thinking: 0.01...0.02, premove: 0.01, puzzleReply: 0.02, speech: 0.2,
                                      idle: 60, evaluation: 0.03, review: 0.05, hint: 0.05)

    override func setUp() async throws {
        suite = "chesstab-\(UUID().uuidString)"
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        settings = AppSettings(defaults: UserDefaults(suiteName: suite)!)
    }
    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    // MARK: Yardımcılar
    private func makeStore(_ change: (inout Timing) -> Void = { _ in }) -> GameStore {
        var t = Self.quick
        change(&t)
        return GameStore(settings: settings, directory: directory, timing: t, now: { [unowned self] in MainActor.assumeIsolated { self.clock } })
    }
    /// Rakibin test süresince cevap vermediği oyun
    private func makeSlowStore() -> GameStore { makeStore { $0.thinking = 30...31 } }

    private func wait(_ what: String = "", file: StaticString = #filePath, line: UInt = #line, for condition: () -> Bool) async {
        let limit = Date().addingTimeInterval(20)
        while !condition() {
            guard Date() < limit else { XCTFail("Zaman aşımı \(what)", file: file, line: line); return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
    private func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
    private func sq(_ name: String) -> Square { Square(name)! }

    @discardableResult private func play(_ s: GameStore, _ uci: String) -> Bool {
        let m = Move(uci: uci)!
        return s.drop(from: m.from, to: m.to)
    }
    /// Sırası gelen oyuncu için terfisiz bir yasal hamle oynar.
    private func playAny(_ s: GameStore) {
        let m = s.game.position.legalMoves().first { $0.promotion == nil }!
        XCTAssertTrue(s.drop(from: m.from, to: m.to))
    }
    /// Verilen hamlelerin oynandığı bir maçla açılmış masa
    private func seat(_ moves: [String], color: PieceColor = .white, opponent: String = "cirak", ledger: SyncLedger = SyncLedger(),
                      _ change: (inout Match) -> Void = { _ in }) -> GameStore {
        var match = Match(game: Game(startFEN: Position.startFEN, uciMoves: moves)!, playerColor: color, opponentID: opponent, startedAt: clock)
        change(&match)
        // Önceki masanın sıradaki kaydı bu dosyanın üstüne yazmasın.
        directory = directory.appendingPathComponent("masa")
        let file = StateFile(directory: directory)
        file.save(SavedState(match: match, puzzle: nil, stats: PlayerStats(), ledger: ledger,
                             device: DeviceIdentity(id: "test", host: nil), syncBase: nil))
        file.flush()
        return makeSlowStore()
    }
    /// Beyazın sıradaki hamlesi (h5f7) çoban matıdır.
    private let beforeScholarsMate = ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"]

    private func record(_ s: GameStore) -> () -> [GameEvent] {
        let box = Box()
        s.onEvent = { box.events.append($0) }
        return { box.events }
    }
    private final class Box { var events: [GameEvent] = [] }

    // MARK: Seçim ve hamle
    /// Koç son hamleyi bitişten sonra yorumlar; isabet geçmişe o zaman girer ve yeniden açılınca da durur.
    func testFinishedGameEntersHistoryWithAccuracy() async {
        settings.coachOn = true
        let s = seat(beforeScholarsMate) { match in
            for i in [0, 2, 4] { match.reviews[i] = MoveReview(quality: .good, loss: 1, bestUCI: "e2e4", bestSAN: nil, comment: "", evaluation: 20) }
        }
        XCTAssertEqual(s.progress.games, [])
        play(s, "h5f7")
        XCTAssertEqual(s.progress.games.count, 1)
        await wait("isabet") { s.progress.games.first?.accuracy != nil }
        let game = s.progress.games[0]
        XCTAssertEqual(game.accuracy, s.accuracy.map { Int($0.rounded()) })
        XCTAssertEqual(game.outcome, .win); XCTAssertEqual(game.moves, 4); XCTAssertEqual(game.change, s.ratingChange); XCTAssertEqual(game.rating, s.stats.rating)
        XCTAssertTrue(game.detail.hasSuffix("4 hamle · mat"), game.detail)
        s.saveNow()
        XCTAssertEqual(makeSlowStore().progress, s.progress)
        s.resetStats()
        XCTAssertEqual(s.progress.games, [])
    }

    /// Koç yetişmeden yeni oyuna geçilirse o ana dek yorumlanan hamlelerin isabeti yazılır.
    func testLeavingEarlyStillKeepsAccuracy() async {
        settings.coachOn = true
        let s = seat(beforeScholarsMate) { match in
            for i in [0, 2, 4] { match.reviews[i] = MoveReview(quality: .good, loss: 1, bestUCI: "e2e4", bestSAN: nil, comment: "", evaluation: 20) }
        }
        play(s, "h5f7")
        s.newGame(color: .white, opponent: Opponent.all[1])
        XCTAssertNotNil(s.progress.games.first?.accuracy)
    }

    func testShowcaseHistoryIsConsistent() async {
        let s = makeSlowStore()
        s.showcaseHistory()
        XCTAssertEqual(s.progress.games.count, s.stats.games); XCTAssertEqual(s.progress.games.last?.rating, s.stats.rating)
        XCTAssertNil(s.progress.rivalryNote); XCTAssertGreaterThan(s.progress.slice(nil).accuracies.count, 50)
    }

    func testPromotionIsAnnounced() async {
        func finish(after wins: Int) -> GameStore {
            var ledger = SyncLedger()
            for i in 0..<wins { _ = ledger.record(id: "\(i)", score: 1, against: Opponent.all.last!, device: "test", now: clock) }
            let s = seat(beforeScholarsMate, opponent: Opponent.all.last!.id, ledger: ledger)
            XCTAssertNil(s.promotion)
            play(s, "h5f7")
            return s
        }
        XCTAssertNil(finish(after: 1).promotion)
        let s = finish(after: 2)
        XCTAssertGreaterThanOrEqual(s.stats.rating, 900)
        XCTAssertEqual(s.promotion?.name, "Başkalfa"); XCTAssertEqual(s.resultNote, "Derecen yükseldi: Başkalfa.")
        XCTAssertNil(finish(after: 3).promotion)
    }

    func testInitialState() async {
        let s = makeStore()
        XCTAssertEqual(s.ply, 0)
        XCTAssertTrue(s.isPlayerTurn)
        XCTAssertFalse(s.canUndo)
        XCTAssertNil(s.accuracy)
        XCTAssertNil(s.displayedReview)
    }

    func testTapSelectSwitchAndMove() async {
        let s = makeSlowStore()
        s.tap(sq("e7")); XCTAssertNil(s.selected)
        s.tap(sq("b1")); XCTAssertEqual(s.targets, [sq("a3"), sq("c3")])
        s.tap(sq("e2")); XCTAssertEqual(s.selected, sq("e2"))
        s.tap(sq("e2")); XCTAssertNil(s.selected)
        s.tap(sq("e2")); s.tap(sq("e4"))
        XCTAssertEqual(s.game.sans, ["e4"])
        XCTAssertNil(s.selected)
        XCTAssertTrue(s.targets.isEmpty)
        XCTAssertTrue(s.isThinking)
        XCTAssertEqual(s.lastEvent?.event, .move)
    }

    func testDragAndIllegalDrop() async {
        let s = makeSlowStore(), events = record(s)
        XCTAssertTrue(s.canDrag(from: sq("g1")))
        XCTAssertFalse(s.canDrag(from: sq("g8")))
        XCTAssertFalse(s.canDrag(from: sq("e5")))
        s.beginDrag(from: sq("g1"))
        XCTAssertEqual(s.selected, sq("g1"))
        XCTAssertFalse(play(s, "g1g1")); XCTAssertEqual(s.selected, sq("g1"))
        XCTAssertFalse(play(s, "g1g4")); XCTAssertNil(s.selected)
        XCTAssertTrue(play(s, "g1f3"))
        XCTAssertEqual(events(), [.illegal, .move])
    }

    func testEventsAreEmittedOncePerPly() async {
        let s = makeSlowStore()
        for (fen, move, event) in [
            ("4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1", "e4d5", GameEvent.capture),
            ("4k3/8/8/8/8/8/8/4K2R w K - 0 1", "e1g1", .castle),
            ("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", "a1a8", .check),
        ] {
            XCTAssertTrue(s.load(fen: fen))
            let events = record(s), id = s.lastEvent!.id
            XCTAssertTrue(play(s, move))
            XCTAssertEqual(events(), [event], fen)
            XCTAssertEqual(s.lastEvent?.id, id + 1)
        }
    }

    // MARK: Rakip
    func testOpponentRepliesForBothColours() async {
        let s = makeStore()
        play(s, "e2e4")
        await wait { s.game.moves.count == 2 }
        XCTAssertTrue(s.isPlayerTurn); XCTAssertFalse(s.isThinking)

        s.newGame(color: .black, opponent: Opponent.all.last!)
        XCTAssertEqual(s.playerColor, .black); XCTAssertEqual(s.bottomColor, .black)
        XCTAssertTrue(s.isThinking)
        await wait { s.game.moves.count == 1 }
        XCTAssertTrue(s.isPlayerTurn)
        XCTAssertFalse(s.canUndo)
        playAny(s)
        await wait { s.game.moves.count == 3 }
        s.manualFlip = true
        XCTAssertEqual(s.bottomColor, .white)
    }

    func testMinimumThinkingDelay() async {
        let s = makeStore { $0.thinking = 0.4...0.4 }
        play(s, "e2e4")
        await pause(0.2)
        XCTAssertEqual(s.game.moves.count, 1)
        await wait { s.game.moves.count == 2 }
    }

    func testStaleReplyNeverAppliesAfterUndoOrNewGame() async {
        let s = makeStore { $0.thinking = 0.15...0.15 }
        play(s, "e2e4")
        s.undo()
        XCTAssertFalse(s.isThinking); XCTAssertEqual(s.game.moves.count, 0)
        await pause(0.5)
        XCTAssertEqual(s.game.moves.count, 0)

        play(s, "d2d4")
        s.newGame(color: .white, opponent: Opponent.all[0])
        await pause(0.5)
        XCTAssertEqual(s.game.moves.count, 0)

        play(s, "d2d4"); s.undo(); play(s, "c2c4")
        await wait { s.game.moves.count == 2 }
        XCTAssertEqual(s.game.sans[0], "c4")
        await pause(0.4)
        XCTAssertEqual(s.game.moves.count, 2)
    }

    func testUndoRemovesMoveAndReply() async {
        let s = makeStore()
        play(s, "e2e4"); await wait { s.game.moves.count == 2 }
        playAny(s); await wait { s.game.moves.count == 4 }
        s.undo(); XCTAssertEqual(s.game.moves.count, 2)
        XCTAssertEqual(s.lastEvent?.event, .undo)
        s.undo(); XCTAssertEqual(s.game.moves.count, 0)
        s.undo(); XCTAssertEqual(s.game.moves.count, 0)
        XCTAssertTrue(s.reviews.isEmpty)
    }

    // MARK: Terfi
    func testPromotionFlow() async {
        let s = makeSlowStore()
        XCTAssertTrue(s.load(fen: "8/P6k/8/8/8/8/7P/K7 w - - 0 1"))
        s.tap(sq("a7")); s.tap(sq("a8"))
        XCTAssertEqual(s.pendingPromotion, Move(uci: "a7a8"))
        XCTAssertFalse(s.canDrag(from: sq("a1")))
        s.cancelPromotion()
        XCTAssertNil(s.pendingPromotion); XCTAssertEqual(s.game.moves.count, 0)
        XCTAssertTrue(play(s, "a7a8"))
        s.choosePromotion(.king); XCTAssertNotNil(s.pendingPromotion)
        s.choosePromotion(.knight)
        XCTAssertEqual(s.game.moves, [Move(uci: "a7a8n")!])
        XCTAssertEqual(s.lastEvent?.event, .promotion)
    }

    // MARK: Ön hamle
    func testPremoveIsPlayed() async {
        let s = makeStore { $0.thinking = 0.1...0.1 }
        play(s, "e2e4")
        s.tap(sq("g1")); XCTAssertTrue(s.targets.contains(sq("f3")))
        s.tap(sq("f3"))
        XCTAssertEqual(s.premove, Move(uci: "g1f3"))
        await wait { s.game.moves.count >= 3 }
        XCTAssertEqual(s.game.moves[2], Move(uci: "g1f3"))
        XCTAssertNil(s.premove)
    }

    func testPremoveCancelledByTapAndWhenIllegal() async {
        let s = makeStore { $0.thinking = 0.1...0.1 }
        play(s, "e2e4")
        XCTAssertTrue(play(s, "g1f3"))
        s.tap(sq("e5")); XCTAssertNil(s.premove)
        XCTAssertTrue(play(s, "e4d5"))   // d5'te alınacak taş ancak ...d5 oynanırsa olur
        await wait { s.game.moves.count == 2 }
        await pause(0.1)
        XCTAssertEqual(s.game.moves.count, s.game.moves[1].uci == "d7d5" ? 3 : 2)
        XCTAssertNil(s.premove)
    }

    func testPromotionPremoveBecomesQueen() async {
        let s = makeStore()
        XCTAssertTrue(s.load(fen: "8/8/P6k/8/8/8/7p/K7 w - - 0 1"))
        play(s, "a6a7")
        XCTAssertTrue(play(s, "a7a8"))
        await wait { s.game.moves.count >= 3 || (s.premove == nil && s.game.moves.count == 2) }
        if s.game.moves.count >= 3 { XCTAssertEqual(s.game.moves[2], Move(uci: "a7a8q")) }
        else { XCTAssertFalse(s.game.position.isLegal(Move(uci: "a7a8q")!)) }
        XCTAssertNil(s.pendingPromotion)
    }

    func testSelectionSurvivesReply() async {
        let s = makeStore { $0.thinking = 0.1...0.1 }
        play(s, "e2e4")
        s.beginDrag(from: sq("b1"))
        XCTAssertTrue(s.targets.contains(sq("d2")))
        await wait { s.game.moves.count == 2 }
        XCTAssertEqual(s.selected, sq("b1"))
        XCTAssertEqual(s.targets, [sq("a3"), sq("c3")])
    }

    // MARK: Zaman makinesi
    func testHistoryBlocksMovesUntilLive() async {
        let s = makeStore()
        play(s, "e2e4"); await wait { s.game.moves.count == 2 }
        s.stepBack(); s.stepBack()
        XCTAssertEqual(s.ply, 0); XCTAssertFalse(s.isLive)
        XCTAssertEqual(s.displayedPosition, .start); XCTAssertNil(s.displayedLastMove)
        XCTAssertFalse(s.canDrag(from: sq("d2"))); XCTAssertFalse(play(s, "d2d4"))
        s.stepBack(); XCTAssertEqual(s.ply, 0)
        s.stepForward(); XCTAssertEqual(s.ply, 1)
        s.tap(sq("d2"))
        XCTAssertTrue(s.isLive); XCTAssertNil(s.selected)
        s.view(ply: 99); XCTAssertTrue(s.isLive)
        s.view(ply: 1); s.undo()
        XCTAssertTrue(s.isLive); XCTAssertEqual(s.ply, 0)
    }

    // MARK: Sonuç ve istatistik
    func testMateWinCountsOnceEvenAfterUndo() async {
        let s = seat(beforeScholarsMate)
        let events = record(s)
        play(s, "h5f7")
        XCTAssertEqual(s.result, .checkmate(winner: .white))
        XCTAssertEqual(events(), [.check, .win])
        XCTAssertEqual(s.stats.wins, 1); XCTAssertEqual(s.stats.streak, 1)
        XCTAssertEqual(s.ratingChange, s.stats.rating - 800)
        XCTAssertEqual(s.resultNote, "Hiç yardım almadan kazandın.")
        XCTAssertGreaterThan(s.evaluation, 90_000)
        XCTAssertFalse(s.isThinking)
        s.undo()
        XCTAssertNil(s.result); XCTAssertTrue(s.isPlayerTurn)
        play(s, "h5f7")
        XCTAssertEqual(s.stats.games, 1)
        XCTAssertNil(s.ratingChange); XCTAssertEqual(s.resultNote, "Bu oyun ilk bitişiyle deftere geçti.")
        s.newGame(color: .white, opponent: s.opponent)
        XCTAssertEqual(s.stats.games, 1)
    }

    func testBlackPlayerWins() async {
        let s = makeSlowStore()
        XCTAssertTrue(s.load(fen: "r5k1/8/8/8/8/8/5PPP/6K1 b - - 0 1"))
        XCTAssertEqual(s.playerColor, .black)
        play(s, "a8a1")
        XCTAssertEqual(s.lastEvent?.event, .win)
        XCTAssertLessThan(s.evaluation, -90_000)
    }

    func testStalemateIsDraw() async {
        let s = makeSlowStore()
        XCTAssertTrue(s.load(fen: "7k/8/6K1/8/8/8/8/5Q2 w - - 0 1"))
        play(s, "f1f7")
        XCTAssertEqual(s.result, .draw(.stalemate))
        XCTAssertEqual(s.lastEvent?.event, .draw)
    }

    func testResignCountsOnlyAfterTwoMovesAndUndoDoesNotDoubleCount() async {
        let s = makeStore()
        play(s, "e2e4"); await wait { s.game.moves.count == 2 }
        s.resign()
        XCTAssertEqual(s.result, .resignation(winner: .black))
        XCTAssertEqual(s.lastEvent?.event, .loss)
        XCTAssertEqual(s.stats.games, 0)

        s.newGame(color: .white, opponent: Opponent.all[0])
        play(s, "e2e4"); await wait { s.game.moves.count == 2 }
        playAny(s); await wait { s.game.moves.count == 4 }
        s.resign()
        XCTAssertEqual(s.stats.losses, 1)
        let rating = s.stats.rating
        XCTAssertLessThan(rating, 800)
        XCTAssertEqual(s.ratingChange, rating - 800)
        XCTAssertEqual(s.stats.ratingHistory, [800, rating])
        s.resign(); s.undo()
        XCTAssertNil(s.result); XCTAssertEqual(s.game.moves.count, 2)
        playAny(s)
        s.resign()
        XCTAssertEqual(s.stats.games, 1); XCTAssertEqual(s.stats.rating, rating)
        XCTAssertFalse(s.isThinking)
        s.resetStats()
        XCTAssertEqual(s.stats, PlayerStats())
    }

    func testCustomPositionStaysOutOfTheLedger() async {
        let s = makeSlowStore()
        XCTAssertTrue(s.load(fen: "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"))
        play(s, "a1a8")
        XCTAssertEqual(s.lastEvent?.event, .win)
        XCTAssertEqual(s.stats, PlayerStats()); XCTAssertNil(s.ratingChange)
        XCTAssertEqual(s.resultNote, "Kendi konumundan başladığı için deftere yazılmadı.")
    }

    func testHelpedWinGivesNoPoints() async {
        let once = seat(beforeScholarsMate) { $0.helpCount = 1 }
        play(once, "h5f7")
        XCTAssertGreaterThan(once.ratingChange ?? 0, 0); XCTAssertNil(once.resultNote)
        let twice = seat(beforeScholarsMate) { $0.helpCount = 1 }
        twice.undo(); XCTAssertEqual(twice.helpCount, 2)
        play(twice, "d1h5"); twice.saveNow()
        XCTAssertEqual(makeSlowStore().helpCount, 2, "Yardım sayısı kayıtta kalır")
        let won = seat(beforeScholarsMate) { $0.helpCount = 2 }
        play(won, "h5f7")
        XCTAssertEqual(won.stats.wins, 1); XCTAssertEqual(won.ratingChange, 0); XCTAssertEqual(won.stats.rating, 800)
        XCTAssertNotNil(won.resultNote)
        let lost = seat(beforeScholarsMate) { $0.helpCount = 2 }
        lost.resign()
        XCTAssertLessThan(lost.ratingChange ?? 0, 0, "Yardım yenilgiyi silmez")
        lost.newGame(color: .white, opponent: Opponent.all[0])
        XCTAssertEqual(lost.helpCount, 0)
    }

    func testAbandoningALostGameCountsAsLoss() async {
        let even = seat(beforeScholarsMate)
        XCTAssertEqual(even.abandonment, .discarded)
        even.newGame(color: .white, opponent: Opponent.all[0])
        XCTAssertEqual(even.stats.games, 0); XCTAssertNil(even.abandonment)

        let losing = seat(beforeScholarsMate) { $0.evaluation = -900 }
        XCTAssertEqual(losing.abandonment, .loss)
        losing.startPuzzle(twoMover)
        XCTAssertEqual(losing.abandonment, .loss, "Bulmaca ardında bekleyen maç da söylenir")
        losing.newGame(color: .white, opponent: Opponent.all[0])
        XCTAssertEqual(losing.stats.losses, 1); XCTAssertLessThan(losing.stats.rating, 800)
        XCTAssertNil(losing.ratingChange); XCTAssertNil(losing.abandonment)

        let black = seat(["e2e4", "e7e5", "g1f3", "b8c6"], color: .black) { $0.evaluation = -900 }
        XCTAssertEqual(black.abandonment, .discarded, "Siyah kazanıyor")
    }

    func testRatingMath() async {
        var stats = PlayerStats()
        let rival = Opponent.all[0]
        stats.rating = rival.rating
        XCTAssertEqual(stats.record(score: 1, against: rival, rated: true), 20)
        stats.rating = rival.rating
        XCTAssertEqual(stats.record(score: 0.5, against: rival, rated: true), 0)
        XCTAssertEqual(stats.streak, 0); XCTAssertEqual(stats.bestStreak, 1)
        stats.rating = 3000
        XCTAssertEqual(stats.record(score: 1, against: rival, rated: true), 1)
        stats.rating = PlayerStats.minimumRating
        _ = stats.record(score: 0, against: rival, rated: true)
        XCTAssertEqual(stats.rating, PlayerStats.minimumRating)
        XCTAssertEqual(stats.winsByOpponent[rival.id], 2)
    }

    func testDrawOffer() async {
        let s = makeSlowStore()
        let events = record(s)
        s.offerDraw()
        XCTAssertNil(s.result, "Oyunun başında kabul edilmez")
        XCTAssertNotNil(s.speech)
        XCTAssertEqual(events(), [])
    }

    func testEveryoneAcceptsADeadDraw() async {
        // Atlar yirmi hamle boyunca gidip geliyor; tekrar olmasın diye sonuç ilan edilmeden önce durulur.
        let shuffle = Self.quietMoves
        for id in Opponent.all.map(\.id) {
            let s = seat(shuffle, opponent: id)
            XCTAssertNil(s.result); XCTAssertGreaterThanOrEqual(s.game.position.halfmoveClock, 30)
            s.offerDraw()
            XCTAssertEqual(s.result, .draw(.agreement), id)
        }
        let tense = seat(shuffle, opponent: "gokbilimci") { $0.evaluation = -90 }
        tense.offerDraw(); XCTAssertNil(tense.result)
    }

    /// Dört piyon hamlesinden sonra aynı konumu iki kereden çok yinelemeyen kale ve at gezintileri
    private static let quietMoves: [String] = {
        var game = Game(startFEN: Position.startFEN, uciMoves: ["a2a4", "a7a5", "h2h4", "h7h5"])!
        while game.moves.count < 44 {
            let known = Set(game.positions.map(\.repetitionKey)), position = game.position
            game.play(position.legalMoves().first {
                position[$0.from]?.kind != .pawn && position.capturedPiece(by: $0) == nil && !known.contains(position.applying($0).repetitionKey)
            }!)
        }
        return game.moves.map(\.uci)
    }()

    // MARK: İpucu ve koç
    func testHint() async {
        let s = makeStore()
        let events = record(s)
        s.requestHint(); XCTAssertTrue(s.isHinting)
        await wait { s.hint != nil }
        XCTAssertFalse(s.isHinting)
        XCTAssertTrue(s.game.position.isLegal(s.hint!))
        s.requestHint()
        XCTAssertEqual(events(), [.hint])
        playAny(s)
        XCTAssertNil(s.hint)
        await wait { s.game.moves.count == 2 }
        s.requestHint(); playAny(s)
        XCTAssertFalse(s.isHinting)
        await pause(0.3)
        XCTAssertNil(s.hint)
    }

    func testReviewsOnlyForPlayerMoves() async {
        settings.coachOn = true
        let s = makeStore()
        play(s, "e2e4"); await wait { s.game.moves.count == 2 }
        playAny(s); await wait { s.game.moves.count == 4 }
        await pause(1)
        XCTAssertTrue(s.reviews.keys.allSatisfy { $0 % 2 == 0 && $0 < 4 })
        XCTAssertEqual(s.displayedReview, s.reviews[2])
        s.view(ply: 1)
        XCTAssertEqual(s.displayedReview, s.reviews[0])
        s.undo()
        XCTAssertTrue(s.reviews.keys.allSatisfy { $0 < 2 })
    }

    func testSpeechClears() async {
        let s = makeSlowStore()
        s.offerDraw(); XCTAssertNotNil(s.speech)
        await wait { s.speech == nil }
    }

    // MARK: FEN ve PGN
    func testLoadRejectsBadPositions() async {
        let s = makeSlowStore()
        play(s, "e2e4")
        XCTAssertFalse(s.load(fen: "saçma"))
        XCTAssertFalse(s.load(fen: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1"), "Bitmiş konum")
        XCTAssertEqual(GameStore.problem(withFEN: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1"), "Panodaki konumda oyun zaten bitmiş.")
        XCTAssertNotEqual(GameStore.problem(withFEN: "saçma"), GameStore.problem(withFEN: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1"))
        XCTAssertNil(GameStore.problem(withFEN: Position.startFEN))
        XCTAssertEqual(s.game.sans, ["e4"])
    }

    func testPGN() async {
        let s = makeSlowStore()
        play(s, "e2e4")
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: clock)
        XCTAssertTrue(s.pgn.contains("[White \"Sen\"]"))
        XCTAssertTrue(s.pgn.contains("[Black \"\(s.opponent.name)\"]"))
        XCTAssertTrue(s.pgn.contains(String(format: "[Date \"%04d.%02d.%02d\"]", c.year!, c.month!, c.day!)))
        XCTAssertTrue(s.pgn.hasSuffix("1. e4 *"))
        s.newGame(color: .black, opponent: s.opponent)
        XCTAssertTrue(s.pgn.contains("[Black \"Sen\"]"))
    }

    // MARK: Kayıt
    func testRelaunchMidThink() async {
        let s = makeSlowStore()
        s.newGame(color: .white, opponent: Opponent.all.last!)
        s.manualFlip = true
        play(s, "e2e4")
        // saveNow yok: uygulama aniden öldürülmüş gibi. Kayıt arka planda yazılır, yavaş makinede ne kadar süreceği belli olmaz.
        let file = StateFile(directory: directory)
        await wait("kayıt") { file.load().state?.match?.game == s.game }
        let r = makeStore()
        XCTAssertEqual(r.game, s.game)
        XCTAssertEqual(r.opponent, s.opponent)
        XCTAssertTrue(r.manualFlip)
        XCTAssertFalse(r.isThinking)
        r.resume(); r.resume()
        XCTAssertTrue(r.isThinking)
        await wait { r.game.moves.count == 2 }
        await pause(0.2)
        XCTAssertEqual(r.game.moves.count, 2)
        r.undo(); XCTAssertEqual(r.game.moves.count, 0)
    }

    func testRelaunchAsBlackBeforeFirstMove() async {
        let s = makeSlowStore()
        s.newGame(color: .black, opponent: Opponent.all[0]); s.saveNow()
        let r = makeStore()
        XCTAssertEqual(r.playerColor, .black)
        r.resume()
        await wait { r.game.moves.count == 1 }
    }

    func testFinishedGameSurvivesRelaunch() async {
        let s = makeStore()
        play(s, "e2e4"); await wait { s.game.moves.count == 2 }
        playAny(s); s.resign(); s.saveNow()
        let r = makeStore()
        XCTAssertEqual(r.result, .resignation(winner: .black))
        XCTAssertEqual(r.stats, s.stats)
        XCTAssertEqual(r.ratingChange, s.ratingChange)
        r.resume(); XCTAssertFalse(r.isThinking)
        r.undo(); playAny(r); r.resign()
        XCTAssertEqual(r.stats.games, 1)
    }

    func testCorruptedStateFallsBackToBackup() async throws {
        let s = makeSlowStore()
        play(s, "e2e4"); s.saveNow()
        let file = StateFile(directory: directory)
        try Data("{\"version\":1,\"mat".utf8).write(to: file.url)
        XCTAssertEqual(makeStore().game.sans, ["e4"])
        try Data("çöp".utf8).write(to: file.url)
        try Data().write(to: file.backupURL)
        let recovered = makeSlowStore()
        XCTAssertEqual(recovered.game.sans, ["e4"], "Günlük yedek")
        XCTAssertNotNil(recovered.storageNotice)
        recovered.dismissStorageNotice(); XCTAssertNil(recovered.storageNotice)
        try Data().write(to: file.dailyURL)
        let fresh = makeSlowStore()
        XCTAssertEqual(fresh.game, Game())
        play(fresh, "d2d4"); fresh.saveNow()
        XCTAssertEqual(makeStore().game.sans, ["d4"])
    }

    func testUnreadableFileIsSetAside() async throws {
        let s = makeSlowStore()
        play(s, "e2e4"); s.saveNow()
        XCTAssertNil(makeSlowStore().storageNotice)
        let file = StateFile(directory: directory)
        func copies(_ reason: String) throws -> [Data] {
            try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("state.\(reason)-") }.map { try Data(contentsOf: $0) }
        }
        XCTAssertEqual(try copies("bozuk"), [])
        let broken = Data("çöp".utf8)
        for _ in 0..<8 { clock += 60; try broken.write(to: file.url); _ = makeSlowStore() }
        XCTAssertEqual(try copies("bozuk"), Array(repeating: broken, count: 5))
        // Gelecekteki bir sürümün kaydı üstüne yazılmadan önce saklanır.
        let newer = Data(String(decoding: try Data(contentsOf: file.backupURL), as: UTF8.self)
            .replacingOccurrences(of: "\"version\":1", with: "\"version\":2").utf8)
        try newer.write(to: file.url)
        let r = makeSlowStore()
        XCTAssertEqual(r.game.sans, ["e4"]); XCTAssertNil(r.storageNotice)
        r.saveNow()
        XCTAssertEqual(try copies("surum2"), [newer])
    }

    func testDailyBackupLagsBehind() async throws {
        let s = makeSlowStore()
        play(s, "e2e4"); s.saveNow()
        s.newGame(color: .white, opponent: Opponent.all[0]); play(s, "d2d4"); s.saveNow()
        let file = StateFile(directory: directory)
        func sans(_ url: URL) throws -> [String]? { try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: url)).match?.game.sans }
        let kept = try sans(file.dailyURL)
        XCTAssertNotEqual(kept, ["d4"]); XCTAssertEqual(try sans(file.backupURL), ["d4"])
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-90_000)], ofItemAtPath: file.dailyURL.path)
        s.newGame(color: .white, opponent: Opponent.all[0]); s.saveNow()
        XCTAssertEqual(try sans(file.dailyURL), ["d4"])
    }

    func testFailedSaveIsReportedAndRetried() async throws {
        // Klasörün yerinde bir dosya duruyor: yazılamaz.
        try Data().write(to: directory)
        let s = makeStore { $0.thinking = 30...31; $0.saveRetry = 0.05 }
        play(s, "e2e4")
        await wait { s.storageNotice != nil }
        try FileManager.default.removeItem(at: directory)
        await wait { s.storageNotice == nil }
        s.saveNow()
        XCTAssertEqual(makeSlowStore().game.sans, ["e4"])
    }

    func testDamagedMatchKeepsStats() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let json = #"{"version":1,"match":{"startFEN":"bozuk","moves":[],"playerColor":0},"stats":{"wins":7,"rating":"x"}}"#
        try Data(json.utf8).write(to: StateFile(directory: directory).url)
        let s = makeStore()
        XCTAssertEqual(s.stats.wins, 7); XCTAssertEqual(s.stats.rating, 800)
        XCTAssertEqual(s.game, Game())
    }

    // MARK: Bulmaca
    private let twoMover = Puzzle(id: 9_001, fen: "k7/8/2K5/8/8/8/8/1Q6 w - - 0 1", solution: ["c6c7", "a8a7", "b1b7"], goal: "", difficulty: 1)

    func testPuzzleRoundTripKeepsMatch() async {
        let s = makeSlowStore()
        play(s, "e2e4"); s.manualFlip = true
        let match = s.game
        s.startPuzzle(twoMover)
        XCTAssertEqual(s.mode, .puzzle(twoMover))
        XCTAssertFalse(s.isThinking); XCTAssertFalse(s.manualFlip); XCTAssertTrue(s.reviews.isEmpty)

        s.requestHint(); XCTAssertEqual(s.hint, Move(uci: "c6c7"))
        XCTAssertTrue(play(s, "b1b2"))
        XCTAssertEqual(s.puzzleStatus, .wrong); XCTAssertEqual(s.lastEvent?.event, .puzzleFailed)
        XCTAssertFalse(play(s, "c6c7"))
        s.retryPuzzle()
        XCTAssertEqual(s.puzzleStatus, .solving); XCTAssertEqual(s.game.moves.count, 0)

        play(s, "c6c7")
        XCTAssertFalse(s.canDrag(from: sq("b1")), "Bulmacada ön hamle yok")
        await wait { s.game.moves.count == 2 }
        play(s, "b1b7")
        XCTAssertEqual(s.puzzleStatus, .solved)
        XCTAssertEqual(s.lastEvent?.event, .puzzleSolved)
        XCTAssertEqual(s.stats.solvedPuzzles, [twoMover.id])
        XCTAssertEqual(s.stats.games, 0)
        XCTAssertFalse(s.isDailySolved)

        s.undo(); XCTAssertEqual(s.puzzleStatus, .solving); XCTAssertEqual(s.game.moves.count, 0)
        s.exitPuzzle()
        XCTAssertEqual(s.mode, .match); XCTAssertEqual(s.game, match)
        XCTAssertTrue(s.manualFlip); XCTAssertTrue(s.isThinking)
    }

    func testDailyPuzzleSolvedAfterMidnightCountsForItsDay() async {
        let s = makeSlowStore()
        let yesterdays = s.dailyPuzzle
        s.startPuzzle(yesterdays); s.saveNow()
        clock += 86_400
        let r = makeStore()
        r.resume()
        XCTAssertNotEqual(r.dailyPuzzle.id, yesterdays.id)
        await solve(yesterdays, on: r)
        XCTAssertFalse(r.isDailySolved)
        XCTAssertEqual(r.stats.puzzleStreak, 1, "Dünün bulmacası düne yazılır")
        r.startPuzzle(r.dailyPuzzle); await solve(r.dailyPuzzle, on: r)
        XCTAssertTrue(r.isDailySolved); XCTAssertEqual(r.stats.puzzleStreak, 2)
        // Batıya uçunca yerel gün geri gelir; dünkü çözüm yine sayılır.
        clock -= 86_400
        r.resume()
        XCTAssertTrue(r.isDailySolved); XCTAssertEqual(r.stats.puzzleStreak, 2)
    }

    private func solve(_ p: Puzzle, on s: GameStore) async {
        for i in stride(from: 0, to: p.solution.count, by: 2) {
            await wait { s.game.moves.count == i }
            let m = Move(uci: p.solution[i])!
            XCTAssertTrue(s.drop(from: m.from, to: m.to))
            if let kind = m.promotion { s.choosePromotion(kind) }
        }
        XCTAssertEqual(s.puzzleStatus, .solved, "bulmaca \(p.id)")
    }

    func testAnyCheckmateSolves() async {
        let s = makeSlowStore()
        s.startPuzzle(Puzzle(id: 9_002, fen: "6k1/5ppp/8/8/8/8/8/R3R1K1 w - - 0 1", solution: ["a1a8"], goal: "", difficulty: 1))
        play(s, "e1e8")
        XCTAssertEqual(s.puzzleStatus, .solved)
    }

    func testRetryCancelsScriptedReply() async {
        let s = makeStore { $0.puzzleReply = 0.1 }
        s.startPuzzle(twoMover)
        play(s, "c6c7"); s.undo()
        await pause(0.3)
        XCTAssertEqual(s.game.moves.count, 0)
        play(s, "c6c7"); s.exitPuzzle()
        await pause(0.3)
        XCTAssertEqual(s.game.moves.count, 0); XCTAssertEqual(s.mode, .match)
    }

    func testLibraryPuzzleSurvivesRelaunchAndNewGameLeavesIt() async {
        let s = makeSlowStore()
        play(s, "e2e4")
        let puzzle = PuzzleLibrary.all.first { $0.solution.count > 1 } ?? PuzzleLibrary.all[0]
        s.startPuzzle(puzzle)
        if puzzle.solution.count > 1 {
            play(s, puzzle.solution[0])
            if let kind = Move(uci: puzzle.solution[0])?.promotion { s.choosePromotion(kind) }
        }
        s.saveNow()
        let r = makeSlowStore()
        XCTAssertEqual(r.mode, .puzzle(puzzle))
        XCTAssertEqual(r.game, s.game)
        r.resume()
        await wait { r.isPlayerTurn }
        r.exitPuzzle()
        XCTAssertEqual(r.game.sans, ["e4"])
        r.startPuzzle(puzzle)
        r.newGame(color: .white, opponent: Opponent.all[0])
        XCTAssertEqual(r.mode, .match); XCTAssertEqual(r.game, Game())
        r.saveNow()
        XCTAssertEqual(makeStore().mode, .match)
    }

    func testDailyStreak() async {
        let s = makeStore()
        func solveDaily() async {
            s.startPuzzle(s.dailyPuzzle)
            await solve(s.dailyPuzzle, on: s)
        }
        await solveDaily(); await solveDaily()
        XCTAssertTrue(s.isDailySolved); XCTAssertEqual(s.stats.puzzleStreak, 1)
        clock += 86_400
        XCTAssertFalse(s.isDailySolved)
        await solveDaily(); XCTAssertEqual(s.stats.puzzleStreak, 2)
        clock += 3 * 86_400
        s.resume(); XCTAssertEqual(s.stats.puzzleStreak, 0)
        await solveDaily(); XCTAssertEqual(s.stats.puzzleStreak, 1)
    }
}
