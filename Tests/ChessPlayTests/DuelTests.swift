@testable import ChessCore
@testable import ChessPlay
import XCTest

final class NicknameTests: XCTestCase {
    func testLists() {
        XCTAssertEqual(Set(Nickname.traits).count, Nickname.traits.count)
        XCTAssertEqual(Set(Nickname.figures).count, Nickname.figures.count)
        XCTAssertGreaterThan(Nickname.count, 1900)
        for trait in Nickname.traits { for figure in Nickname.figures { XCTAssertEqual(Nickname.clean("\(trait) \(figure)"), "\(trait) \(figure)") } }
        for name in Nickname.specials { XCTAssertEqual(Nickname.clean(name), name) }
    }

    func testRandomAndSeeded() {
        var last = Nickname.random()
        for _ in 0..<300 {
            let next = Nickname.random(differentFrom: last)
            XCTAssertNotEqual(next, last)
            XCTAssertTrue(Nickname.isGenerated(next))
            last = next
        }
        XCTAssertEqual(Nickname.seeded("abc"), Nickname.seeded("abc"))
        XCTAssertTrue((0..<50).allSatisfy { Nickname.isGenerated(Nickname.seeded("\($0)")) })
        XCTAssertGreaterThan(Set((0..<50).map { Nickname.seeded("\($0)") }).count, 40)
    }

    func testClean() {
        XCTAssertEqual(Nickname.clean("  Şahbaz \n Vezir\u{202E}  "), "Şahbaz Vezir")
        XCTAssertNil(Nickname.clean(" \u{200B}a "))
        XCTAssertEqual(Nickname.clean(String(repeating: "x", count: 90))?.count, Nickname.maxLength)
        XCTAssertEqual(Nickname.clean("a" + String(repeating: "\u{0301}", count: 40) + "bc"), "·bc")
    }
}

final class FriendCodeTests: XCTestCase {
    func testRoundTrip() throws {
        for _ in 0..<200 {
            let code = FriendCode()
            XCTAssertEqual(code.text.count, 30)
            XCTAssertEqual(try FriendCode(parsing: code.text), code)
            XCTAssertEqual(try FriendCode(parsing: code.text.lowercased().replacingOccurrences(of: "-", with: " ")), code)
            XCTAssertEqual(try FriendCode(parsing: code.invitation), code)
            XCTAssertEqual(try FriendCode(parsing: "bak: \(code.text) hadi gel 2 el oynayalım"), code)
            XCTAssertEqual(try FriendCode(parsing: String(code.text.dropFirst(6))), code)
        }
    }

    func testHex() {
        XCTAssertEqual(FriendCode(hex: "00ff0102030405060708")?.bytes, [0, 255, 1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertNil(FriendCode(hex: "00ff01020304050607"))
        XCTAssertNil(FriendCode(hex: "zzff0102030405060708"))
    }

    func testMistakes() {
        let text = FriendCode().text
        XCTAssertThrowsError(try FriendCode(parsing: "")) { XCTAssertEqual($0 as? FriendCode.ParseError, .badLength(0)) }
        XCTAssertThrowsError(try FriendCode(parsing: String(text.dropLast())))
        let last = text.last! == "7" ? "8" : "7"
        XCTAssertThrowsError(try FriendCode(parsing: text.dropLast() + last)) { XCTAssertEqual($0 as? FriendCode.ParseError, .badChecksum) }
        XCTAssertThrowsError(try FriendCode(parsing: SyncKey().text))
    }
}

final class DuelStateTests: XCTestCase {
    /// "aaaa" beyaz, "bbbb" siyah
    private func table(_ moves: [String] = []) -> DuelState {
        var s = DuelState().applying(.join(nick: "Ali", coin: false, at: 1), by: "aaaa")!
        s = s.applying(.join(nick: "Bora", coin: false, at: 2), by: "bbbb")!
        for (ply, uci) in moves.enumerated() { s = s.applying(.move(game: 1, ply: ply, uci: uci), by: ply % 2 == 0 ? "aaaa" : "bbbb")! }
        return s
    }
    private let mate = ["f2f3", "e7e5", "g2g4", "d8h4"]

    func testJoining() {
        let s = table()
        XCTAssertEqual(s.game, DuelGame(number: 1, white: "aaaa", startedAt: 2))
        XCTAssertNil(s.applying(.join(nick: "Can", coin: true, at: 3), by: "cccc"))
        XCTAssertNil(s.applying(.join(nick: "Ali", coin: true, at: 3), by: "aaaa"))
        XCTAssertEqual(s.applying(.join(nick: "Ayla", coin: true, at: 3), by: "aaaa")?.players[0].nick, "Ayla")
        XCTAssertNil(DuelState().applying(.leave, by: "aaaa"))
    }

    func testMovesAreIdempotentAndOrdered() {
        let s = table(["e2e4"])
        XCTAssertNil(s.applying(.move(game: 1, ply: 0, uci: "e2e4"), by: "aaaa"))
        XCTAssertNil(s.applying(.move(game: 1, ply: 1, uci: "e7e5"), by: "aaaa"))
        XCTAssertNil(s.applying(.move(game: 1, ply: 1, uci: "e7e3"), by: "bbbb"))
        XCTAssertNil(s.applying(.move(game: 2, ply: 1, uci: "e7e5"), by: "bbbb"))
        XCTAssertNotNil(s.applying(.move(game: 1, ply: 1, uci: "e7e5"), by: "bbbb"))
    }

    func testScoreAndRematch() {
        let s = table(mate)
        XCTAssertEqual(s.wins, ["bbbb": 1])
        XCTAssertNil(s.applying(.resign(game: 1), by: "aaaa"))
        let asked = s.applying(.rematch(after: 1, at: 9), by: "aaaa")!
        XCTAssertEqual(asked.rematch, "aaaa")
        XCTAssertNil(asked.applying(.rematch(after: 1, at: 9), by: "aaaa"))
        let next = asked.applying(.rematch(after: 1, at: 9), by: "bbbb")!
        XCTAssertEqual(next.game, DuelGame(number: 2, white: "bbbb", startedAt: 9))
        XCTAssertNil(next.rematch)
        XCTAssertNil(table().applying(.rematch(after: 1, at: 9), by: "aaaa"))
    }

    func testDrawOffers() {
        var s = table(["e2e4", "e7e5"])
        s = s.applying(.offerDraw(game: 1, ply: 2), by: "aaaa")!
        XCTAssertNil(s.applying(.answerDraw(game: 1, ply: 2, accept: true), by: "aaaa"))
        XCTAssertEqual(s.applying(.answerDraw(game: 1, ply: 2, accept: true), by: "bbbb")?.draws, 1)
        let declined = s.applying(.answerDraw(game: 1, ply: 2, accept: false), by: "bbbb")!
        XCTAssertNil(declined.applying(.offerDraw(game: 1, ply: 2), by: "aaaa"))
        let moved = s.applying(.move(game: 1, ply: 2, uci: "g1f3"), by: "aaaa")!
        XCTAssertEqual(moved.game?.drawOffer, "aaaa")
        XCTAssertNil(moved.applying(.move(game: 1, ply: 3, uci: "b8c6"), by: "bbbb")!.game?.drawOffer)
    }

    func testLeavingResignsARunningGame() {
        let s = table(["e2e4"]).applying(.leave, by: "aaaa")!
        XCTAssertEqual(s.game?.declared, .resignation(winner: .black))
        XCTAssertEqual(s.wins, ["bbbb": 1])
        XCTAssertNil(s.applying(.leave, by: "bbbb"))
    }

    func testPlausibility() {
        let s = table(["e2e4", "e7e5"])
        func ok(_ next: DuelState?, _ me: String, _ mine: [DuelAction] = []) -> Bool { next!.isPlausible(after: s, me: me, mine: mine) }
        let move = DuelAction.move(game: 1, ply: 2, uci: "g1f3")
        let moved = s.applying(move, by: "aaaa")
        XCTAssertTrue(ok(moved, "bbbb"))
        XCTAssertFalse(ok(moved, "aaaa"))
        XCTAssertTrue(ok(moved, "aaaa", [move]))
        XCTAssertFalse(ok(moved, "aaaa", [.move(game: 1, ply: 2, uci: "b1c3")]))
        let resigned = s.applying(.resign(game: 1), by: "aaaa")
        XCTAssertTrue(ok(resigned, "bbbb"))
        XCTAssertFalse(ok(resigned, "aaaa"))
        let offered = s.applying(.offerDraw(game: 1, ply: 2), by: "aaaa")!
        let agreed = offered.applying(.answerDraw(game: 1, ply: 2, accept: true), by: "bbbb")!
        XCTAssertTrue(agreed.isPlausible(after: offered, me: "aaaa", mine: []))
        XCTAssertFalse(agreed.isPlausible(after: s, me: "bbbb", mine: []))
        XCTAssertFalse(ok(table(["e2e4"]), "aaaa"))
        XCTAssertFalse(ok(table(["d2d4", "e7e5"]), "aaaa"))
        XCTAssertFalse(ok(DuelState(), "aaaa"))
        // Geride kalmış kopya bizimkiyle birleşir, başka bir oyun birleşmez.
        XCTAssertEqual(s.merged(with: table(["e2e4"]), me: "aaaa", mine: [], yields: false, at: 5), s)
        XCTAssertNil(s.merged(with: table(["d2d4"]), me: "aaaa", mine: [], yields: false, at: 5))
        XCTAssertNil(s.merged(with: table(["d2d4"]), me: "aaaa", mine: [], yields: true, at: 5))
        var forged = s
        forged.game?.declared = .checkmate(winner: .black)
        XCTAssertFalse(ok(forged, "aaaa"))
        XCTAssertFalse(ok(forged, "bbbb"))
    }

    func testCoding() throws {
        let s = table(mate).applying(.say(DuelRemark(line: 6, serial: 1)), by: "bbbb")!
        XCTAssertEqual(try DuelState(data: s.encoded()), s)
        XCTAssertThrowsError(try DuelState(data: Data(#"{"v":2}"#.utf8))) { XCTAssertEqual($0 as? DuelState.ReadError, .needsUpdate) }
        XCTAssertThrowsError(try DuelState(data: Data("x".utf8))) { XCTAssertEqual($0 as? DuelState.ReadError, .damaged) }
        var broken = s
        broken.game?.moves = ["e2e5"]
        XCTAssertThrowsError(try DuelState(data: broken.encoded()))
    }
}

// MARK: İki Mac, bir röle

@MainActor private final class Relay {
    var rev = 0
    var blob: Data?
    var clients: [Client] = []
    func state() -> DuelState? { blob.map { try! DuelState(data: $0) } }
}

@MainActor private final class Client {
    let relay: Relay
    let session: DuelSession
    var isOnline = false
    var news: [String] = []
    /// Yazma işlenir ama onayı yolda kaybolur
    var losesAcks = false

    init(_ relay: Relay, _ session: DuelSession) {
        self.relay = relay
        self.session = session
        relay.clients.append(self)
        session.onNews = { [weak self] in self?.news.append($0) }
    }
    func connect() {
        isOnline = true
        session.received(rev: relay.rev, payload: relay.state())
        flush()
    }
    func drop() { isOnline = false; session.disconnected() }
    func flush() {
        while isOnline, let (base, state) = session.takePut() {
            guard base == relay.rev else {
                session.received(rev: relay.rev, payload: relay.state(), rejectingPut: true)
                continue
            }
            relay.rev += 1
            relay.blob = try! state.encoded()
            if losesAcks { drop() } else { session.acknowledged(rev: relay.rev) }
            for other in relay.clients where other !== self && other.isOnline {
                other.session.received(rev: relay.rev, payload: relay.state())
                other.flush()
            }
        }
    }
}

@MainActor final class DuelSessionTests: XCTestCase {
    private var settings: AppSettings!
    override func setUp() async throws { settings = AppSettings(defaults: UserDefaults(suiteName: "duel-\(UUID().uuidString)")!) }

    private func pair(_ kind: DuelKind = .friend, nicks: (String, String) = ("Ali", "Bora")) -> (Relay, Client, Client) {
        let relay = Relay(), code = FriendCode()
        let a = Client(relay, DuelSession(code: code, kind: kind, nick: nicks.0, settings: settings))
        let b = Client(relay, DuelSession(code: code, kind: kind, nick: nicks.1, settings: settings))
        a.connect()
        XCTAssertTrue(a.session.isWaitingForRival)
        a.session.peers(2)
        XCTAssertFalse(a.session.isRivalOnline)
        b.connect()
        XCTAssertTrue(a.session.isRivalOnline)
        return (relay, a, b)
    }
    private func ordered(_ a: Client, _ b: Client) -> (white: Client, black: Client) { a.session.myColor == .white ? (a, b) : (b, a) }
    private func play(_ client: Client, _ uci: String, file: StaticString = #filePath, line: UInt = #line) {
        let move = Move(uci: uci)!
        XCTAssertTrue(client.session.store.drop(from: move.from, to: move.to), uci, file: file, line: line)
        client.flush()
    }

    func testWholeGameScoreAndRematch() async {
        let (_, a, b) = pair()
        XCTAssertEqual(a.session.rivalNick, "Bora")
        XCTAssertEqual(b.session.rivalNick, "Ali")
        let (white, black) = ordered(a, b)
        XCTAssertTrue(white.session.isMyTurn)
        XCTAssertFalse(black.session.isMyTurn)
        play(white, "f2f3"); play(black, "e7e5"); play(white, "g2g4"); play(black, "d8h4")
        XCTAssertEqual(white.session.store.game, black.session.store.game)
        XCTAssertEqual(white.session.store.result, .checkmate(winner: .black))
        XCTAssertEqual(black.session.myWins, 1)
        XCTAssertEqual(white.session.rivalWins, 1)
        XCTAssertTrue(a.session.isSettled && b.session.isSettled)
        XCTAssertEqual(white.session.store.stats, PlayerStats())

        white.session.askRematch(); white.flush()
        XCTAssertTrue(black.session.isRematchAsked)
        black.session.askRematch(); black.flush()
        XCTAssertEqual(black.session.myColor, .white)
        XCTAssertTrue(black.session.isMyTurn)
        XCTAssertTrue(white.session.store.game.moves.isEmpty)
        play(black, "e2e4")
        XCTAssertEqual(white.session.store.game.moves.count, 1)
        XCTAssertTrue(white.session.hasNews)
        white.session.isWatched = true
        XCTAssertFalse(white.session.hasNews)
    }

    func testBothArriveAtOnce() async {
        let relay = Relay(), code = FriendCode()
        let a = Client(relay, DuelSession(code: code, kind: .friend, nick: "Ali", settings: settings))
        let b = Client(relay, DuelSession(code: code, kind: .friend, nick: "Bora", settings: settings))
        a.isOnline = true; b.isOnline = true
        a.session.received(rev: 0, payload: nil)
        b.session.received(rev: 0, payload: nil)
        a.flush(); b.flush(); a.flush()
        XCTAssertEqual(a.session.state, b.session.state)
        XCTAssertNotNil(a.session.state.game)
    }

    func testOfflineMoveAndLostAck() async {
        let (_, a, b) = pair()
        let (white, black) = ordered(a, b)
        white.drop()
        play(white, "e2e4")
        XCTAssertFalse(white.session.isSettled)
        XCTAssertTrue(black.session.store.game.moves.isEmpty)
        white.losesAcks = true
        white.connect()
        XCTAssertEqual(black.session.store.game.moves.count, 1)
        play(black, "e7e5")
        white.losesAcks = false
        white.connect()
        XCTAssertEqual(white.session.store.game.moves.map(\.uci), ["e2e4", "e7e5"])
        XCTAssertTrue(white.session.isSettled)
        XCTAssertNil(white.session.problem)
    }

    func testRematchAfterLostMateAck() async {
        let (_, a, b) = pair()
        let (white, black) = ordered(a, b)
        play(white, "f2f3"); play(black, "e7e5"); play(white, "g2g4")
        black.isOnline = false
        play(black, "d8h4")
        black.session.askRematch()
        black.isOnline = true
        black.losesAcks = true
        black.flush()
        white.session.askRematch(); white.flush()
        XCTAssertEqual(white.session.state.game?.number, 2)
        black.losesAcks = false
        black.connect()
        XCTAssertNil(black.session.problem)
        XCTAssertTrue(black.session.isMyTurn)
        XCTAssertEqual(black.session.state, white.session.state)
    }

    func testSimultaneousRemarkAndMove() async {
        let (_, a, b) = pair()
        let (white, black) = ordered(a, b)
        white.isOnline = false; black.isOnline = false
        black.session.say(1)
        play(white, "e2e4")
        white.isOnline = true; black.isOnline = true
        white.flush(); black.flush()
        XCTAssertEqual(a.session.state, b.session.state)
        XCTAssertEqual(white.session.remark, DuelRemark.lines[1])
        XCTAssertEqual(black.session.moveCount, 1)
    }

    func testThirdPersonIsTurnedAway() async {
        let (relay, a, _) = pair()
        let c = Client(relay, DuelSession(code: a.session.code, kind: .friend, nick: "Can", settings: settings))
        c.connect()
        XCTAssertNotNil(c.session.problem)
        XCTAssertEqual(a.session.state.players.count, 2)
    }

    func testClosedInvitationIsReported() async {
        let relay = Relay(), code = FriendCode()
        let a = Client(relay, DuelSession(code: code, kind: .friend, nick: "Ali", settings: settings))
        a.connect()
        a.session.leave(); a.flush()
        XCTAssertTrue(a.session.hasLeft && a.session.isSettled)
        let b = Client(relay, DuelSession(code: code, kind: .friend, nick: "Bora", settings: settings))
        b.connect()
        XCTAssertNotNil(b.session.problem)
    }

    func testForgedMoveStopsTheGame() async throws {
        let (relay, a, b) = pair()
        let (white, black) = ordered(a, b)
        _ = black
        let forged = try XCTUnwrap(relay.state()?.applying(.move(game: 1, ply: 0, uci: "a2a3"), by: white.session.me))
        white.session.received(rev: 99, payload: forged)
        XCTAssertNotNil(white.session.problem)
        XCTAssertTrue(white.session.store.game.moves.isEmpty)
        XCTAssertFalse(white.session.store.canDrag(from: Square("e2")!))
    }

    /// Karşı taraf bizim adımıza hiçbir şey yapamaz, skoru değiştiremez.
    func testForgeriesStopTheGame() async throws {
        typealias Forgery = (_ state: inout DuelState, _ me: String, _ rival: String) -> Void
        let running: [(String, Forgery)] = [
            ("öneri", { s, me, _ in s.game?.drawOffer = me; s.game?.offeredAt[me] = 2 }),
            ("anlaşma", { s, _, _ in s.game?.declared = .draw(.agreement); s.draws = 1 }),
            ("terk", { s, me, _ in s = s.applying(.resign(game: 1), by: me)! }),
            ("hamle", { s, me, _ in s = s.applying(.move(game: 1, ply: 2, uci: "g1f3"), by: me)! }),
            ("laf", { s, me, _ in s = s.applying(.say(DuelRemark(line: 7, serial: 1)), by: me)! }),
            ("ad", { s, me, _ in s = s.applying(.join(nick: "Kötü Ad", coin: false, at: 0), by: me)! }),
            ("kalkma", { s, me, _ in s = s.applying(.leave, by: me)! }),
            ("skor", { s, _, rival in s.wins[rival] = 3 }),
            ("renk", { s, _, rival in s.game?.white = rival }),
            ("başlangıç", { s, _, _ in s.game?.startedAt += 1 }),
        ]
        let ended: [(String, Forgery)] = [
            ("rövanş", { s, me, _ in s.rematch = me }),
            ("yeni oyun", { s, me, rival in s = s.applying(.rematch(after: 1, at: 9), by: me)!.applying(.rematch(after: 1, at: 9), by: rival)! }),
            ("sonuç", { s, _, _ in s.game?.declared = nil; s.wins = [:] }),
            ("bitmiş skor", { s, _, rival in s.wins[rival] = 1 }),
            ("beraberlik", { s, _, _ in s.draws = 1 }),
        ]
        for (name, forge) in running + ended {
            for isReseeded in [false, true] {
                let (relay, a, b) = pair()
                let (white, black) = ordered(a, b)
                play(white, "e2e4"); play(black, "e7e5")
                if ended.contains(where: { $0.0 == name }) { black.session.resign(); black.flush() }
                var state = try XCTUnwrap(relay.state())
                forge(&state, white.session.me, black.session.me)
                // Oda silinip bizce yeniden kurulduysa sonuç ayrılabilir; geri kalanı yine uydurulamaz.
                if isReseeded {
                    if ["terk", "sonuç", "skor", "bitmiş skor", "beraberlik", "anlaşma"].contains(name) { continue }
                    white.session.received(rev: 0, payload: nil)
                }
                let before = white.session.state
                white.session.received(rev: 90, payload: state)
                if white.session.problem == nil {
                    // Birleştirme uydurmayı atıp bizimkini korumuş olabilir.
                    XCTAssertEqual(white.session.state, before, "\(name), \(isReseeded)")
                }
            }
        }
    }

    /// İlk gördüğümüz halde bizim adımıza oynanmış oyun olamaz.
    func testForgedFirstStateStops() async throws {
        for coin in [false, true] {
            let relay = Relay(), code = FriendCode()
            let a = Client(relay, DuelSession(code: code, kind: .friend, nick: "Ali", settings: settings))
            a.connect()
            let b = DuelSession(code: code, kind: .friend, nick: "Bora", settings: settings)
            var state = try XCTUnwrap(relay.state()?.applying(.join(nick: "Bora", coin: coin, at: 5), by: b.me))
            let white = state.game?.white == b.me ? b.me : a.session.me, black = white == b.me ? a.session.me : b.me
            for (ply, uci) in ["f2f3", "e7e5", "g2g4", "d8h4"].enumerated() {
                state = try XCTUnwrap(state.applying(.move(game: 1, ply: ply, uci: uci), by: ply % 2 == 0 ? white : black))
            }
            b.received(rev: 7, payload: state)
            XCTAssertNotNil(b.problem)
            XCTAssertEqual(b.gamesPlayed, 0)
        }
    }

    /// Rakip rövanşı önce istedi, biz kabul ettik, onayımız kayboldu: 1.3.0 bu masayı kalıcı olarak durduruyordu.
    func testRematchAcceptedWithLostAck() async throws {
        let (_, a, b) = pair()
        let (white, black) = ordered(a, b)
        play(white, "e2e4")
        black.session.resign(); black.flush()
        black.session.askRematch(); black.flush()
        white.losesAcks = true
        white.session.askRematch(); white.flush()
        XCTAssertFalse(white.isOnline)
        play(black, "d2d4")
        // Takılmış masanın diskteki kaydı da güncellemeden sonra kurtulur.
        let saved = try JSONDecoder().decode(DuelRecord.self, from: JSONEncoder().encode(white.session.record))
        let again = try XCTUnwrap(DuelSession(record: saved, settings: settings))
        for session in [white.session, again] {
            session.received(rev: 50, payload: black.session.state)
            XCTAssertNil(session.problem)
            XCTAssertEqual(session.state, black.session.state)
            XCTAssertTrue(session.isMyTurn)
        }
    }

    func testGuestAndOldRecords() async throws {
        let code = FriendCode()
        let guest = DuelSession(code: code, kind: .friend, nick: "Bora", isGuest: true, settings: settings)
        XCTAssertTrue(guest.isGuest)
        XCTAssertTrue(try XCTUnwrap(DuelSession(record: guest.record, settings: settings)).isGuest)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(guest.record)) as? [String: Any])
        json["isGuest"] = nil
        json["isReseeded"] = nil
        let old = try JSONDecoder().decode(DuelRecord.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(try XCTUnwrap(DuelSession(record: old, settings: settings)).isGuest)
    }

    /// Eşleşip hiç gelmeyen rakip: masadan kalkarız, sonradan gelen boş masada beklemez.
    func testLateStrangerIsTurnedAway() async {
        let relay = Relay(), code = FriendCode()
        let a = Client(relay, DuelSession(code: code, kind: .stranger, nick: "Ali", settings: settings))
        a.connect()
        a.session.leave(); a.flush()
        XCTAssertTrue(a.session.isDone)
        let b = Client(relay, DuelSession(code: code, kind: .stranger, nick: "Bora", settings: settings))
        b.connect()
        XCTAssertNotNil(b.session.problem)
        // Hiç bağlanamadan kalkan masa da biter.
        let c = Client(Relay(), DuelSession(code: code, kind: .stranger, nick: "Can", settings: settings))
        c.session.leave()
        c.connect()
        XCTAssertTrue(c.session.isDone)
    }

    /// İki taraf aynı anda kalkarsa ikisi de masasını silebilir.
    func testBothLeaveAtOnce() async {
        let (_, a, b) = pair()
        a.drop(); b.drop()
        a.session.leave(); b.session.leave()
        XCTAssertFalse(a.session.isDone || b.session.isDone)
        a.connect(); b.connect()
        XCTAssertTrue(a.session.isDone && b.session.isDone)
    }

    /// Davet rölede silindikten sonra arkadaş gelirse masayı o kurar, biz yanına otururuz.
    func testInvitationOutlivesItsRoom() async {
        let relay = Relay(), code = FriendCode()
        let a = Client(relay, DuelSession(code: code, kind: .friend, nick: "Ali", settings: settings))
        a.connect(); a.drop()
        relay.rev = 0; relay.blob = nil
        let b = Client(relay, DuelSession(code: code, kind: .friend, nick: "Bora", settings: settings))
        b.connect()
        a.connect()
        XCTAssertNil(a.session.problem)
        XCTAssertNotNil(a.session.state.game)
        XCTAssertEqual(a.session.state, b.session.state)
    }

    func testExpiredRoomIsRestored() async {
        let (relay, a, b) = pair()
        let (white, black) = ordered(a, b)
        let early = relay.blob
        play(white, "e2e4"); play(black, "e7e5")
        a.drop(); b.drop()
        relay.rev = 0; relay.blob = nil
        a.connect(); b.connect()
        XCTAssertEqual(relay.state()?.game?.moves.count, 2)
        a.drop(); b.drop()
        relay.rev = 1; relay.blob = early
        a.connect(); b.connect()
        XCTAssertEqual(relay.state()?.game?.moves.count, 2)
        XCTAssertNil(a.session.problem); XCTAssertNil(b.session.problem)
    }

    func testRecordRestoresTheTable() async throws {
        let (_, a, b) = pair()
        let (white, black) = ordered(a, b)
        play(white, "e2e4"); play(black, "c7c5")
        white.drop()
        play(white, "g1f3")
        let book = FriendBook(nick: "Ali", tables: [white.session.record])
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = FriendFile(directory: folder)
        try file.save(book)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: file.url.path)[.posixPermissions] as? Int, 0o600)
        let loaded = file.load()
        XCTAssertEqual(loaded, book)
        let again = try XCTUnwrap(DuelSession(record: loaded.tables[0], settings: settings))
        XCTAssertEqual(again.store.game, white.session.store.game)
        XCTAssertFalse(again.isSettled)
        XCTAssertTrue(again.isRunning)
        XCTAssertFalse(again.isMyTurn)
    }

    func testDrawResignLeave() async {
        let (_, a, b) = pair()
        let (white, black) = ordered(a, b)
        play(white, "e2e4"); play(black, "e7e5")
        white.session.offerDraw(); white.flush()
        XCTAssertTrue(black.session.hasDrawOffer)
        XCTAssertFalse(white.session.canOfferDraw)
        black.session.answerDraw(accept: true); black.flush()
        XCTAssertEqual(white.session.store.result, .draw(.agreement))
        XCTAssertEqual(white.session.state.draws, 1)
        white.session.askRematch(); white.flush(); black.session.askRematch(); black.flush()
        black.session.leave(); black.flush()
        XCTAssertTrue(white.session.isRivalGone)
        XCTAssertEqual(white.session.myWins, 1)
        XCTAssertTrue(white.news.contains { $0.contains("masadan kalktı") })
    }

    func testStrangersTypedNickIsHidden() async {
        let (_, a, b) = pair(.stranger, nicks: ("Şahbaz Vezir", "kötü bir yazı"))
        XCTAssertEqual(b.session.rivalNick, "Şahbaz Vezir")
        XCTAssertTrue(Nickname.isGenerated(a.session.rivalNick!))
    }

    func testNoHelpInDuels() async {
        let (_, a, b) = pair()
        let (white, _) = ordered(a, b)
        play(white, "e2e4")
        XCTAssertFalse(white.session.store.canUndo)
        white.session.store.undo(); white.session.store.requestHint(); white.session.store.resign()
        XCTAssertEqual(white.session.store.game.moves.count, 1)
        XCTAssertNil(white.session.store.result)
        XCTAssertFalse(white.session.store.isThinking || white.session.store.isHinting)
    }

    func testPremove() async throws {
        let (_, a, b) = pair()
        let (white, black) = ordered(a, b)
        XCTAssertTrue(black.session.store.drop(from: Square("e7")!, to: Square("e5")!))
        XCTAssertNotNil(black.session.store.premove)
        play(white, "e2e4")
        try await Task.sleep(nanoseconds: 600_000_000)
        black.flush()
        XCTAssertEqual(white.session.store.game.moves.map(\.uci), ["e2e4", "e7e5"])
    }
}
