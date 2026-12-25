@testable import ChessCore
@testable import ChessPlay
import XCTest

/// sync-server/worker.js'in bellek içi eşi: tek yazma sırası, rev denetimi, diğerlerine yayın.
@MainActor private final class FakeRelay {
    var rev = 0
    var blob: Data?
    var clients: [FakeClient] = []
    private(set) var puts = 0

    func current() -> SyncPayload? { blob.map { try! SyncPayload(data: $0) } }

    func put(_ client: FakeClient, base: Int, blob: Data) {
        guard base == rev else {
            let (rev, payload) = (rev, current())
            client.deliver { $0.received(rev: rev, payload: payload, rejectingPut: true) }
            return
        }
        puts += 1
        rev += 1
        self.blob = blob
        let (rev, payload) = (rev, current())
        client.deliver { $0.acknowledged(rev: rev) }
        for other in clients where other !== client && other.isOnline { other.deliver { $0.received(rev: rev, payload: payload) } }
    }
}

/// Bir Mac: gerçek GameStore + SyncSession, gecikmeli iletim.
@MainActor private final class FakeClient {
    let relay: FakeRelay
    let store: GameStore
    private(set) var session: SyncSession
    private(set) var isOnline = false
    private var inbox: [(SyncSession) -> Void] = []
    private var outbox: [(Int, Data)] = []
    private var wantsPut = false

    init(relay: FakeRelay, store: GameStore, sharing: Bool = true) {
        self.relay = relay; self.store = store
        session = SyncSession(store: store, sharing: sharing)
        relay.clients.append(self)
        session.needsPut = { [weak self] in self?.wantsPut = true }
    }

    func connect() {
        guard !isOnline else { return }
        isOnline = true
        let (rev, payload) = (relay.rev, relay.current())
        inbox = [{ $0.received(rev: rev, payload: payload) }]
    }
    /// `losingAck`: yazma röleye ulaşır, cevabı ulaşmaz.
    func disconnect(losingAck: Bool = false) {
        guard isOnline else { return }
        if losingAck, let (base, blob) = outbox.first { relay.put(self, base: base, blob: blob) }
        isOnline = false
        inbox = []; outbox = []
        session.disconnected()
    }
    func deliver(_ message: @escaping (SyncSession) -> Void) { if isOnline { inbox.append(message) } }

    /// Tek adım; iş kalmadıysa false.
    @discardableResult func step() -> Bool {
        session.flush()
        if !inbox.isEmpty { inbox.removeFirst()(session); return true }
        if !outbox.isEmpty { let (base, blob) = outbox.removeFirst(); relay.put(self, base: base, blob: blob); return true }
        if wantsPut, isOnline {
            wantsPut = false
            if let (base, payload) = session.takePut() { outbox.append((base, try! payload.encoded())) }
            return true
        }
        return false
    }
    func close() { disconnect(); relay.clients.removeAll { $0 === self }; session.end() }
}

@MainActor final class SyncSessionTests: XCTestCase {
    private var root: URL!
    private var settings: AppSettings!
    private var suite = ""

    override func setUp() async throws {
        suite = "chesstab-\(UUID().uuidString)"
        root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        settings = AppSettings(defaults: UserDefaults(suiteName: suite)!)
        settings.chatterOn = false
    }
    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    // MARK: Yardımcılar
    private func makeStore(_ name: String, thinking: ClosedRange<Double> = 0...0, takeover: Double = 30, now: @escaping () -> Date = { Date() }) -> GameStore {
        let timing = Timing(thinking: thinking, premove: 0.001, puzzleReply: 0.01, speech: 0.1, idle: 60, evaluation: 0.005, review: 0.01, hint: 0.01, takeover: takeover)
        return GameStore(settings: settings, directory: root.appendingPathComponent(name), timing: timing, now: now)
    }
    private func pump(_ clients: [FakeClient]) {
        for _ in 0..<2_000 where clients.map({ $0.step() }).contains(true) {}
    }
    private func wait(_ clients: [FakeClient], _ what: String = "", file: StaticString = #filePath, line: UInt = #line, for condition: () -> Bool) async {
        let limit = Date().addingTimeInterval(15)
        repeat {
            pump(clients)
            if condition() { return }
            try? await Task.sleep(nanoseconds: 2_000_000)
        } while Date() < limit
        XCTFail("Zaman aşımı \(what)", file: file, line: line)
    }
    private func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
    @discardableResult private func play(_ s: GameStore, _ uci: String) -> Bool {
        let m = Move(uci: uci)!
        return s.drop(from: m.from, to: m.to)
    }
    private func playAny(_ s: GameStore) {
        let m = s.game.position.legalMoves().first { $0.promotion == nil && $0.from != Square("h2") }!
        XCTAssertTrue(s.drop(from: m.from, to: m.to))
    }
    private func pair(_ a: GameStore, _ b: GameStore) -> (FakeRelay, FakeClient, FakeClient) {
        let relay = FakeRelay()
        let one = FakeClient(relay: relay, store: a)
        one.connect(); pump([one])
        let two = FakeClient(relay: relay, store: b)
        two.connect(); pump([one, two])
        return (relay, one, two)
    }
    private func record(_ s: GameStore) -> () -> [GameEvent] {
        final class Box { var events: [GameEvent] = [] }
        let box = Box()
        s.onEvent = { box.events.append($0) }
        return { box.events }
    }

    // MARK: Canlı akış
    func testSecondMacAdoptsAndFollows() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        a.newGame(color: .white, opponent: Opponent.all[2])
        play(a, "e2e4")
        let (relay, one, two) = pair(a, b)
        XCTAssertEqual(b.game, a.game); XCTAssertEqual(b.opponent, a.opponent)
        XCTAssertTrue(b.isThinking, "Diğer Mac'in cevabı düşünme olarak görünür")
        XCTAssertTrue(one.session.isSettled && two.session.isSettled)
        XCTAssertEqual(relay.rev, relay.puts)

        let events = record(b)
        a.undo(); pump([one, two])
        XCTAssertEqual(b.game.moves.count, 0); XCTAssertFalse(b.isThinking); XCTAssertEqual(events(), [.undo])
        play(b, "d2d4"); pump([one, two])
        XCTAssertEqual(a.game.sans, ["d4"]); XCTAssertTrue(b.isThinking); XCTAssertTrue(a.isThinking)
        a.newGame(color: .black, opponent: Opponent.all[4]); pump([one, two])
        XCTAssertEqual(b.playerColor, .black); XCTAssertEqual(b.opponent, Opponent.all[4]); XCTAssertEqual(events().last, .started)
    }

    func testReplyIsComputedOnlyByTheWriter() async {
        let a = makeStore("a", thinking: 0.05...0.05), b = makeStore("b", thinking: 0...0)
        let (_, one, two) = pair(a, b)
        let events = record(b)
        play(a, "e2e4"); pump([one, two])
        await wait([one, two]) { b.game.moves.count == 2 }
        XCTAssertEqual(a.game, b.game); XCTAssertFalse(b.isThinking); XCTAssertTrue(b.isPlayerTurn)
        XCTAssertEqual(a.syncGame.trail.filter { $0.hasPrefix("r") }.count, 1)
        XCTAssertEqual(a.syncGame.trail, b.syncGame.trail)
        XCTAssertEqual(events().count, 2); XCTAssertFalse(events().contains(.undo))
        await pause(0.1); pump([one, two])
        XCTAssertEqual(b.game.moves.count, 2)
    }

    func testTakeoverWhenWriterIsSilentAndRaceLoserAdopts() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", takeover: 0.2)
        let (_, one, two) = pair(a, b)
        play(a, "e2e4"); pump([one, two])
        one.disconnect()
        await pause(0.05)
        XCTAssertEqual(b.game.moves.count, 1)
        await wait([two]) { b.game.moves.count == 2 }
        // A geri gelir; kendisi hâlâ düşünüyordur ve sessizce uyar.
        one.connect(); pump([one, two])
        XCTAssertEqual(a.game, b.game); XCTAssertFalse(a.isThinking); XCTAssertNil(one.session.conflict)
    }

    func testBothComputedReplyLoserAdoptsSilently() async {
        let a = makeStore("a"), b = makeStore("b", takeover: 0.01)
        let (_, one, two) = pair(a, b)
        play(a, "e2e4"); one.step(); one.step(); one.step(); two.step()
        XCTAssertEqual(b.game.moves.count, 1)
        one.disconnect()
        await wait([two]) { a.game.moves.count == 2 && b.game.moves.count == 2 }
        one.connect(); pump([one, two])
        XCTAssertEqual(a.game, b.game); XCTAssertNil(one.session.conflict); XCTAssertNil(two.session.conflict)
        XCTAssertTrue(one.session.isSettled)
    }

    func testRelaunchedWriterResumesButReaderWaits() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        let (relay, one, two) = pair(a, b)
        play(a, "e2e4"); pump([one, two])
        a.saveNow(); b.saveNow(); one.close(); two.close()
        let a2 = makeStore("a"), b2 = makeStore("b", takeover: 30)
        let three = FakeClient(relay: relay, store: a2, sharing: false), four = FakeClient(relay: relay, store: b2, sharing: false)
        b2.resume(); four.connect(); pump([four])
        await pause(0.1)
        XCTAssertEqual(b2.game.moves.count, 1); XCTAssertTrue(b2.isThinking)
        a2.resume(); three.connect()
        await wait([three, four]) { b2.game.moves.count == 2 }
        XCTAssertEqual(a2.game, b2.game)
        // Senkron kapanınca bekleyen Mac cevabı kendisi hesaplar.
        a2.undo(); pump([three, four]); three.disconnect()
        play(a2, "d2d4")
        four.close()
        play(b2, "e2e4")
        await wait([]) { b2.game.moves.count == 2 }
    }

    func testDisablingWhileWaitingTakesOver() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b")
        let (_, one, two) = pair(a, b)
        play(a, "e2e4"); pump([one, two])
        XCTAssertTrue(b.isThinking)
        two.close()
        await wait([]) { b.game.moves.count == 2 }
        XCTAssertFalse(b.isThinking)
    }

    // MARK: Çakışma
    func testOfflineDivergenceAsksAndResolves() async {
        for keepLocal in [true, false] {
            let a = makeStore("a\(keepLocal)"), b = makeStore("b\(keepLocal)")
            let (_, one, two) = pair(a, b)
            play(a, "e2e4")
            await wait([one, two]) { b.game.moves.count == 2 }
            two.disconnect()
            play(a, "d2d4"); play(b, "b1c3")
            await wait([one, two]) { a.game.moves.count == 4 && b.game.moves.count == 4 }
            let (mine, theirs) = (b.game, a.game)
            // Çakışma yeniden açılıştan sonra da anlaşılır.
            b.saveNow(); two.close()
            let b2 = makeStore("b\(keepLocal)")
            let three = FakeClient(relay: one.relay, store: b2, sharing: false)
            b2.resume(); three.connect(); pump([one, three])
            XCTAssertNil(one.session.conflict)
            let conflict = three.session.conflict
            XCTAssertEqual(conflict?.local.moveCount, 2); XCTAssertEqual(conflict?.remote.moveCount, 2)
            XCTAssertEqual(conflict?.local.opponent, b2.opponent)
            XCTAssertEqual(b2.game, mine); XCTAssertEqual(a.game, theirs)

            three.session.resolve(keepingLocal: keepLocal); pump([one, three])
            XCTAssertNil(three.session.conflict); XCTAssertNil(one.session.conflict)
            XCTAssertEqual(a.game, keepLocal ? mine : theirs); XCTAssertEqual(b2.game, a.game)
            XCTAssertTrue(one.session.isSettled && three.session.isSettled)
            playAny(b2); await wait([one, three]) { a.game.moves.count == 6 }
        }
    }

    func testJoiningWithTwoRunningGamesAsks() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        play(a, "e2e4"); play(b, "d2d4")
        let (_, one, two) = pair(a, b)
        XCTAssertEqual(two.session.conflict?.local.moveCount, 1)
        XCTAssertEqual(b.game.sans, ["d4"]); XCTAssertEqual(a.game.sans, ["e4"])
        // Karar beklerken defter yine paylaşılır.
        b.startPuzzle(PuzzleLibrary.all.first { $0.solution.count == 1 }!)
        play(b, String(b.dailyPuzzle.solution[0].prefix(4)))
        b.exitPuzzle(); pump([one, two])
        XCTAssertEqual(a.game.sans, ["e4"])
        two.session.resolve(keepingLocal: true); pump([one, two])
        XCTAssertEqual(a.game.sans, ["d4"]); XCTAssertNil(two.session.conflict)
    }

    func testLostAckIsNotAConflict() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        let (relay, one, two) = pair(a, b)
        play(a, "e2e4"); a.undo()
        one.step()
        let puts = relay.puts
        one.disconnect(losingAck: true)
        XCTAssertEqual(relay.puts, puts + 1)
        play(a, "c2c4")
        one.connect(); pump([one, two])
        XCTAssertNil(one.session.conflict); XCTAssertEqual(b.game.sans, ["c4"])
    }

    func testExpiredRoomIsRefilled() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        let (relay, one, two) = pair(a, b)
        play(a, "e2e4"); pump([one, two])
        one.disconnect(); two.disconnect(); relay.rev = 0; relay.blob = nil
        one.connect(); two.connect(); pump([one, two])
        XCTAssertEqual(relay.current()?.game.moves, ["e2e4"]); XCTAssertNil(two.session.conflict)
    }

    func testUnplayableRemoteIsNeverOverwritten() async throws {
        let a = makeStore("a", thinking: 30...31), relay = FakeRelay()
        play(a, "e2e4")
        var foreign = SyncPayload(game: a.syncGame, ledger: SyncLedger())
        foreign.game.opponentID = "gelecekten"; foreign.game.trail = ["pyeni"]
        relay.rev = 9; relay.blob = try foreign.encoded()
        let one = FakeClient(relay: relay, store: a)
        one.connect(); pump([one])
        XCTAssertNotNil(one.session.problem)
        a.undo(); pump([one])
        XCTAssertEqual(relay.rev, 9); XCTAssertEqual(relay.blob, try foreign.encoded())
    }

    // MARK: Sonuç ve defter
    func testResultIsCountedOnce() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        var match = Match(game: Game(startFEN: Position.startFEN, uciMoves: ["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"])!,
                          playerColor: .white, opponentID: a.opponent.id, startedAt: Date())
        match.trail = [EditKind.start.newID()]
        XCTAssertTrue(a.apply(SyncGame(match)))
        let (_, one, two) = pair(a, b)
        XCTAssertEqual(b.game.moves, a.game.moves)
        let events = record(b)
        play(a, "h5f7"); pump([one, two])
        XCTAssertEqual(events(), [.check, .win])
        for s in [a, b] { XCTAssertEqual(s.stats.wins, 1); XCTAssertEqual(s.result, .checkmate(winner: .white)); XCTAssertGreaterThan(s.evaluation, 90_000) }
        b.undo(); pump([one, two]); XCTAssertNil(a.result)
        XCTAssertEqual(a.helpCount, 1, "Yardım diğer Mac'e de geçer")
        play(b, "h5f7"); pump([one, two])
        XCTAssertEqual(a.stats.games, 1); XCTAssertEqual(a.stats, b.stats)
        XCTAssertTrue(one.session.isSettled && two.session.isSettled)
        b.resetStats(); pump([one, two])
        XCTAssertEqual(a.stats, PlayerStats())
        b.newGame(color: .white, opponent: Opponent.all[0]); pump([one, two])
        XCTAssertEqual(a.stats, PlayerStats()); XCTAssertNil(a.result)
    }

    func testOpponentSurvivesPuzzleDuringSync() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        let (relay, one, two) = pair(a, b)
        b.startPuzzle(PuzzleLibrary.all[0])
        a.newGame(color: .white, opponent: Opponent.with(id: "ogretmen")); play(a, "e2e4"); pump([one, two])
        b.exitPuzzle(); pump([one, two])
        XCTAssertEqual(b.opponent.id, "ogretmen"); XCTAssertEqual(a.syncGame, b.syncGame)
        let puts = relay.puts
        pump([one, two]); XCTAssertEqual(relay.puts, puts)
    }

    /// Eski sürümün yanlış yazdığı rakip: iki Mac aynı değişiklikte ayrı alanlarla kalsa da yazışma biter.
    func testSameEditWithDifferentFieldsSettles() async throws {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        let (relay, one, two) = pair(a, b)
        play(a, "e2e4"); pump([one, two])
        one.disconnect()
        var payload = try XCTUnwrap(relay.current())
        payload.game.opponentID = "saatci"
        relay.rev += 1; relay.blob = try payload.encoded()
        two.disconnect(); two.connect(); one.connect()
        pump([one, two])
        XCTAssertEqual(a.opponent.id, "saatci"); XCTAssertEqual(b.opponent.id, "saatci")
        XCTAssertTrue(one.session.isSettled && two.session.isSettled)
        XCTAssertEqual(a.syncGame, b.syncGame)
    }

    /// 1.0.0 defteri tanımaz; ona dönüp yeniden güncellemek geçmişi ikiye katlamamalı.
    func testDowngradeDoesNotDoubleTheLedger() async throws {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        let (relay, one, two) = pair(a, b)
        var stats = PlayerStats()
        for _ in 0..<4 { _ = stats.record(score: 1, against: Opponent.all[0], rated: true) }
        a.merge(SyncLedger(migrating: stats, device: "eski", now: Date())); pump([one, two])
        XCTAssertEqual(b.stats.wins, 4)
        b.saveNow(); two.close()
        // 1.0.0'ın yazdığı dosya: defter ve cihaz alanları yok.
        let url = StateFile(directory: root.appendingPathComponent("b")).url
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        for key in ["ledger", "device", "syncBase"] { old[key] = nil }
        try JSONSerialization.data(withJSONObject: old).write(to: url)
        let again = makeStore("b", thinking: 30...31)
        XCTAssertEqual(again.stats.wins, 4)
        let three = FakeClient(relay: relay, store: again, sharing: false)
        three.connect(); pump([one, three])
        XCTAssertEqual(again.stats.wins, 4); XCTAssertEqual(a.stats.wins, 4)
    }

    func testHostileNumbersAreClamped() async throws {
        let a = makeStore("a", thinking: 30...31)
        play(a, "e2e4")
        let text = String(decoding: try a.syncPayload.encoded(), as: UTF8.self)
        for key in ["\"s\":", "\"u\":"] {
            for value in [Int.max, Int.min] {
                let start = try XCTUnwrap(text.range(of: key)?.upperBound), end = text[start...].firstIndex { $0 == "," || $0 == "}" }!
                let payload = try SyncPayload(data: Data(text.replacingCharacters(in: start..<end, with: "\(value)").utf8))
                let b = makeStore("b\(key)\(value)", thinking: 30...31)
                XCTAssertTrue(b.apply(payload.game))
                _ = b.syncPayload; _ = b.pgn; b.undo()
            }
        }
    }

    func testPuzzleIsNotDisturbed() async {
        let a = makeStore("a", thinking: 30...31), b = makeStore("b", thinking: 30...31)
        let (_, one, two) = pair(a, b)
        let puzzle = PuzzleLibrary.all.first { $0.solution.count > 1 }!
        b.startPuzzle(puzzle)
        let events = record(b)
        play(a, "e2e4"); pump([one, two])
        XCTAssertEqual(b.mode, .puzzle(puzzle)); XCTAssertEqual(b.game.moves.count, 0); XCTAssertEqual(events(), [])
        b.saveNow()
        XCTAssertEqual(makeStore("b").mode, .puzzle(puzzle))
        b.exitPuzzle()
        XCTAssertEqual(b.game.sans, ["e4"])
        pump([one, two]); XCTAssertTrue(two.session.isSettled)
        // Bulmacadan yeni oyuna geçişte de iz kopmaz.
        b.startPuzzle(puzzle); b.newGame(color: .white, opponent: Opponent.all[1]); pump([one, two])
        XCTAssertEqual(a.opponent, Opponent.all[1]); XCTAssertNil(two.session.conflict)
    }

    func testSelectionPremoveAndHistoryOnTheFollowingMac() async {
        let a = makeStore("a", thinking: 0.05...0.05), b = makeStore("b")
        let (_, one, two) = pair(a, b)
        play(a, "e2e4"); pump([one, two])
        XCTAssertTrue(play(b, "d2d3")); XCTAssertNotNil(b.premove)
        await wait([one, two]) { a.game.moves.count == 4 && b.game.moves.count == 4 }
        XCTAssertEqual(a.game, b.game); XCTAssertEqual(a.game.sans[2], "d3")
        b.view(ply: 1)
        b.manualFlip = true
        playAny(a); await wait([one, two]) { b.game.moves.count == 6 }
        XCTAssertEqual(b.viewedPly, 1); XCTAssertTrue(b.manualFlip); XCTAssertFalse(a.manualFlip)
        b.goLive(); b.tap(Square("h2")!)
        playAny(a); pump([one, two])
        XCTAssertNil(b.selected)
        await wait([one, two]) { b.game.moves.count == 8 }
        b.saveNow()
        XCTAssertEqual(makeStore("b").game, a.game)
    }

    // MARK: 1.0.0 kaydı
    func testReleasedStateMigrates() async throws {
        let json = #"""
        {"version":1,"match":{"startFEN":"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1","moves":["e2e4","e7e5"],"playerColor":0,
        "opponentID":"saatci","reviews":{"0":{"quality":"book","loss":0,"bestUCI":"e2e4","bestSAN":"e4","comment":"Kitap","evaluation":30}},
        "evaluation":25,"manualFlip":true,"counted":false,"startedAt":811000000.5},
        "stats":{"wins":3,"losses":2,"draws":1,"streak":2,"bestStreak":2,"rating":845,"ratingHistory":[800,820,805,790,810,828,845],
        "winsByOpponent":{"cirak":2,"taksici":1},"solvedPuzzles":[7,3],"puzzleStreak":2,"lastPuzzleDay":20000}}
        """#
        let folder = root.appendingPathComponent("eski")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: folder.appendingPathComponent("state.json"))
        let day = Date(timeIntervalSince1970: 20_001 * 86_400 + 43_200)
        let s = makeStore("eski", thinking: 30...31, now: { day })
        XCTAssertEqual(s.game.sans, ["e4", "e5"]); XCTAssertEqual(s.opponent.id, "saatci"); XCTAssertTrue(s.manualFlip)
        XCTAssertEqual(s.reviews[0]?.comment, "Kitap")
        XCTAssertEqual([s.stats.wins, s.stats.losses, s.stats.draws, s.stats.streak, s.stats.bestStreak, s.stats.rating], [3, 2, 1, 2, 2, 845])
        XCTAssertEqual(s.stats.ratingHistory, [800, 820, 805, 790, 810, 828, 845])
        XCTAssertEqual(s.stats.winsByOpponent, ["cirak": 2, "taksici": 1]); XCTAssertEqual(s.stats.solvedPuzzles, [3, 7])
        XCTAssertEqual(s.stats.puzzleStreak, 2); XCTAssertEqual(s.stats.lastPuzzleDay, 20_000)
        s.saveNow()
        let again = makeStore("eski", now: { day })
        XCTAssertEqual(again.stats, s.stats); XCTAssertEqual(again.deviceID, s.deviceID); XCTAssertEqual(again.syncGame, s.syncGame)
        // 1.0.0'ın okuduğu alanlar yerinde durur.
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("state.json"))) as! [String: Any]
        XCTAssertEqual((raw["stats"] as? [String: Any])?["rating"] as? Int, 845)
        XCTAssertEqual((raw["match"] as? [String: Any])?["moves"] as? [String], ["e2e4", "e7e5"])

        // Boş ikinci Mac katılınca toplamlar bir kez taşınır, kopup bağlanmak bir şey değiştirmez.
        let b = makeStore("yeni", thinking: 30...31, now: { day })
        let (_, one, two) = pair(s, b)
        XCTAssertEqual(b.stats, s.stats); XCTAssertEqual(b.stats.wins, 3); XCTAssertEqual(b.game, s.game)
        two.disconnect(); two.connect(); pump([one, two])
        XCTAssertEqual(b.stats.games, 6)
    }

    func testCopiedStateGetsItsOwnIdentity() async {
        func open(_ host: String) -> GameStore { GameStore(settings: settings, directory: root.appendingPathComponent("k"), hostTag: host) }
        let first = open("mac-1"), id = first.deviceID
        first.saveNow()
        XCTAssertEqual(open("mac-1").deviceID, id)
        XCTAssertNotEqual(open("mac-2").deviceID, id)
    }

    // MARK: Rastgele yakınsama
    func testRandomizedConvergence() async throws {
        let limit = Date().addingTimeInterval(45)
        var rounds = 0, conflicts = 0, finishedTotal = 0
        while rounds < 14, Date() < limit {
            rounds += 1
            let relay = FakeRelay()
            var clock = 1_790_000_000.0
            let stores = (0..<3).map { i in makeStore("r\(rounds)-\(i)", takeover: 0.01, now: { Date(timeIntervalSince1970: clock + Double(i) * 40) }) }
            let clients = stores.map { FakeClient(relay: relay, store: $0) }
            /// Biten ve sonradan vazgeçilmeyen maçlar
            var finished: Set<String> = []
            func observe(_ i: Int, _ action: () -> Void) {
                let before = stores.map { (id: $0.syncGame.id, isFinished: $0.result != nil) }
                action()
                for (store, old) in zip(stores, before) {
                    let new = (id: store.syncGame.id, isFinished: store.result != nil)
                    if new.isFinished, old.id != new.id || !old.isFinished, store.ledger.contains(new.id) { finished.insert(new.id) }
                    // Aynı oyunun başka kolu sürdürüldü: o bitiş hiç olmamış sayılır.
                    if old.id == new.id, old.isFinished, !new.isFinished, !store.ledger.contains(new.id) { finished.remove(new.id) }
                }
            }
            for _ in 0..<130 {
                clock += 5
                let i = Int.random(in: 0..<3), store = stores[i], client = clients[i]
                observe(i) {
                    switch Int.random(in: 0..<100) {
                    case 0..<45:
                        if store.isPlayerTurn, let m = store.game.position.legalMoves().filter({ $0.promotion == nil }).randomElement() { store.drop(from: m.from, to: m.to) }
                    case 45..<50: store.undo()
                    case 50..<53: store.newGame(color: .random, opponent: Opponent.all[Int.random(in: 0..<2)])
                    case 53..<56: _ = store.load(fen: "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1")
                    case 56..<62: play(store, "a1a8")
                    case 62..<66: if store.game.moves.count > 4 { store.resign() }
                    case 66..<76: client.disconnect(losingAck: Bool.random())
                    case 76..<90: client.connect()
                    default: if client.session.conflict != nil { conflicts += 1; client.session.resolve(keepingLocal: Bool.random()) }
                    }
                }
                for _ in 0..<Int.random(in: 0..<12) { observe(i) { clients.randomElement()!.step() } }
                await Task.yield()
                if Int.random(in: 0..<4) == 0 { observe(i) {}; await pause(0.004); observe(i) {} }
            }
            clients.forEach { $0.connect() }
            await wait(clients, "yakınsama, tur \(rounds)") {
                observe(0) {}
                for client in clients where client.session.conflict != nil { conflicts += 1; observe(0) { client.session.resolve(keepingLocal: Bool.random()) } }
                observe(0) { pump(clients) }
                return clients.allSatisfy { $0.session.isSettled } && stores.allSatisfy { !$0.isThinking && $0.syncGame.trail == stores[0].syncGame.trail }
            }
            // Koç yorumları da yerine otursun.
            await pause(0.05); await wait(clients) { clients.allSatisfy { $0.session.isSettled } && stores.allSatisfy { !$0.isThinking } }
            for store in stores.dropFirst() {
                XCTAssertEqual(store.game, stores[0].game); XCTAssertEqual(store.ledger, stores[0].ledger); XCTAssertEqual(store.stats, stores[0].stats)
                XCTAssertEqual(store.syncGame, stores[0].syncGame)
            }
            for id in finished { XCTAssertTrue(stores[0].ledger.contains(id), "Biten maç kayboldu") }
            let recorded = stores[0].ledger.logs.values.flatMap { $0.games.map(\.id) + $0.foldedIDs }
            XCTAssertEqual(recorded.count, Set(recorded).count, "Maç iki kez yazıldı")
            XCTAssertEqual(stores[0].stats.games, recorded.count)
            let last = stores[0].syncGame
            if last.isFinished, last.declared == nil, last.startFEN == Position.startFEN { XCTAssertTrue(recorded.contains(last.id), "Son maç deftere geçmedi") }
            XCTAssertLessThan(relay.puts, 1_500)
            finishedTotal += finished.count
            clients.forEach { $0.close() }
        }
        XCTAssertGreaterThan(conflicts, 0); XCTAssertGreaterThan(finishedTotal, 0)
        print("yakınsama: \(rounds) tur, \(conflicts) çakışma, \(finishedTotal) biten maç")
    }
}
