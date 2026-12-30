@testable import ChessCore
@testable import ChessPlay
import XCTest

final class SyncCoreTests: XCTestCase {
    // MARK: Anahtar
    func testKeyRoundTripAndShape() throws {
        var seen: Set<SyncKey> = []
        for _ in 0..<200 {
            let key = SyncKey()
            XCTAssertEqual(key.bytes.count, 20)
            XCTAssertNotNil(key.text.range(of: "^CT(-[0-9A-HJKMNP-TV-Z]{4}){9}$", options: .regularExpression), key.text)
            XCTAssertEqual(try SyncKey(parsing: key.text), key)
            seen.insert(key)
        }
        XCTAssertEqual(seen.count, 200)
    }

    func testKeyParserIsTolerant() throws {
        for _ in 0..<100 {
            let key = SyncKey()
            let bare = key.text.replacingOccurrences(of: "-", with: "").dropFirst(2)
            let sloppy = String(bare.map { c -> Character in
                switch c { case "0": return "o"; case "1": return ["i", "l", "I", "ı", "İ"].randomElement()!; default: return Character(c.lowercased()) }
            })
            XCTAssertEqual(try SyncKey(parsing: sloppy), key)
            XCTAssertEqual(try SyncKey(parsing: "  ct – " + sloppy.prefix(10) + " \n" + sloppy.dropFirst(10) + "\t"), key)
            XCTAssertEqual(try SyncKey(parsing: String(bare)), key)
        }
    }

    func testKeyParserRejectsMistakes() throws {
        XCTAssertThrowsError(try SyncKey(parsing: "")) { XCTAssertEqual($0 as? SyncKey.ParseError, .badLength(0)) }
        for _ in 0..<50 {
            let text = SyncKey().text
            XCTAssertThrowsError(try SyncKey(parsing: String(text.dropLast())))
            XCTAssertThrowsError(try SyncKey(parsing: text + "7"))
            var characters = Array(text)
            let i = Int.random(in: 3..<characters.count - 1)
            guard characters[i] != "-" else { continue }
            let old = characters[i]
            characters[i] = "U"
            XCTAssertThrowsError(try SyncKey(parsing: String(characters))) { XCTAssertEqual($0 as? SyncKey.ParseError, .badCharacter("U")) }
            characters[i] = Base32.alphabet.first { $0 != old }!
            XCTAssertThrowsError(try SyncKey(parsing: String(characters))) { XCTAssertEqual($0 as? SyncKey.ParseError, .badChecksum) }
            characters[i] = old
            if characters[i + 1] != "-", characters[i + 1] != old {
                characters.swapAt(i, i + 1)
                XCTAssertThrowsError(try SyncKey(parsing: String(characters)))
            }
        }
    }

    func testKeyFileIsPrivate() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("anahtar-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = SyncKeyFile(directory: directory), key = SyncKey(), next = SyncKey()
        XCTAssertNil(file.load())
        XCTAssertNoThrow(try file.delete())
        try file.save(key)
        XCTAssertEqual(file.load(), key)
        try file.save(next)
        XCTAssertEqual(file.load(), next)
        let mode = try FileManager.default.attributesOfItem(atPath: file.url.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["sync-key"])
        try file.delete()
        XCTAssertNil(file.load())
    }

    // MARK: İletiler
    func testMessages() throws {
        XCTAssertEqual(SyncMessage(text: #"{"type":"state","rev":0,"blob":null}"#), .state(rev: 0, blob: nil))
        XCTAssertEqual(SyncMessage(text: #"{"type":"state","rev":4,"blob":"AQI="}"#), .state(rev: 4, blob: Data([1, 2])))
        XCTAssertEqual(SyncMessage(text: #"{"type":"conflict","rev":4,"blob":"??"}"#), .conflict(rev: 4, blob: Data()))
        XCTAssertEqual(SyncMessage(text: #"{"type":"ack","rev":5}"#), .ack(rev: 5))
        XCTAssertEqual(SyncMessage(text: #"{"type":"peers","count":2}"#), .peers(2))
        XCTAssertEqual(SyncMessage(text: "pong"), .pong)
        XCTAssertNil(SyncMessage(text: "{}")); XCTAssertNil(SyncMessage(text: #"{"type":"yeni"}"#))
        let put = try JSONSerialization.jsonObject(with: Data(SyncMessage.put(base: 7, blob: Data([255, 254, 253])).utf8)) as? [String: Any]
        XCTAssertEqual(put?["type"] as? String, "put"); XCTAssertEqual(put?["base"] as? Int, 7); XCTAssertEqual(put?["blob"] as? String, "//79")
    }

    // MARK: Yük
    private func game(_ moves: [String], id: String = "oyun", trail: [String], opponent: String = "cirak") -> SyncGame {
        var match = Match(game: Game(startFEN: Position.startFEN, uciMoves: moves)!, playerColor: .white, opponentID: opponent,
                          startedAt: Date(timeIntervalSince1970: 1_790_000_000.123))
        match.id = id; match.trail = trail; match.writer = "A"
        return SyncGame(match)
    }
    private func review(_ comment: String, detail: String? = nil, loss: Double = 1.23) -> MoveReview {
        MoveReview(quality: .good, loss: loss, bestUCI: "e2e4", bestSAN: nil, comment: comment, detail: detail, evaluation: 20)
    }

    func testPayloadRoundTrip() throws {
        var g = game(["e2e4", "e7e5"], trail: ["pA", "rB"])
        g.reviews = [0: MoveReview(quality: .book, loss: 0.3, bestUCI: "e2e4", bestSAN: "e4", comment: "İyi / \"güzel\" ş", evaluation: -5)]
        g.declared = .draw(.agreement)
        var ledger = SyncLedger()
        _ = ledger.record(id: "x", score: 1, against: Opponent.all[2], rated: true, device: "A", now: Date())
        _ = ledger.record(id: "y", score: 0.5, against: Opponent.all[2], rated: false, device: "A", now: Date())
        ledger.recordDaily(day: 20_000); ledger.recordPuzzle(3)
        let payload = SyncPayload(game: g, ledger: ledger)
        XCTAssertEqual(try SyncPayload(data: payload.encoded()), payload)
        XCTAssertEqual(SyncGame(try XCTUnwrap(g.match)), g)
    }

    func testDetailTravelsAndOldPayloadsStillRead() throws {
        var g = game(["e2e4", "e7e5"], trail: ["pA", "rB"])
        g.reviews = [0: review("Kısa.", detail: "Uzun uzun “anlatım”.", loss: 1.2)]
        let payload = SyncPayload(game: g, ledger: SyncLedger())
        let data = try payload.encoded()
        XCTAssertEqual(try SyncPayload(data: data), payload)
        XCTAssertEqual(SyncGame(try XCTUnwrap(g.match)), g)
        // Ayrıntı yorum dizisinin sonuna eklenir; onu yazmayan sürümün yükü de okunur.
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        let suffix = #","Uzun uzun “anlatım”."]"#
        XCTAssertTrue(text.contains(suffix), text)
        let old = try SyncPayload(data: Data(text.replacingOccurrences(of: suffix, with: "]").utf8))
        XCTAssertEqual(old.game.reviews, [0: review("Kısa.", loss: 1.2)])
        // Ayrıntısı olan yorum, aynı hamlenin ayrıntısız halinin önüne geçer; sıra fark etmez.
        XCTAssertEqual(old.game.absorbingReviews(of: g).reviews, g.reviews)
        XCTAssertEqual(g.absorbingReviews(of: old.game).reviews, g.reviews)
    }

    func testUnreadablePayloads() {
        XCTAssertThrowsError(try SyncPayload(data: Data())) { XCTAssertEqual($0 as? SyncPayload.ReadError, .damaged) }
        XCTAssertThrowsError(try SyncPayload(data: Data(#"{"v":2,"oyun":{}}"#.utf8))) { XCTAssertEqual($0 as? SyncPayload.ReadError, .needsUpdate) }
        XCTAssertThrowsError(try SyncPayload(data: Data(#"{"v":1}"#.utf8))) { XCTAssertEqual($0 as? SyncPayload.ReadError, .damaged) }
        XCTAssertNil(game(["e2e4", "e2e4"], trail: ["pA"]).match.map(\.game.moves.count).flatMap { $0 == 2 ? 2 : nil })
        var broken = game(["e2e4"], trail: ["pA"]); broken.moves = ["e2e5"]
        XCTAssertNil(broken.match)
        broken = game(["e2e4"], trail: ["pA"], opponent: "gelecekten")
        XCTAssertNil(broken.match)
    }

    func testHugePayloadIsTrimmedAndStable() throws {
        var g = game([], trail: (0..<120).map { "p\($0)xxxxx" })
        g.moves = (0..<600).map { ["g1f3", "g8f6", "f3g1", "f6g8"][$0 % 4] }
        for i in stride(from: 0, to: 600, by: 2) { g.reviews[i] = review(String(repeating: "Uzunca bir koç açıklaması. ", count: 9)) }
        var ledger = SyncLedger()
        for device in 0..<8 {
            for i in 0..<140 {
                _ = ledger.record(id: "abcdefgh\(device)-\(i)", score: 1, against: Opponent.all[5], rated: true, device: "cihaz-000\(device)", now: Date())
            }
        }
        let payload = SyncPayload(game: g, ledger: ledger)
        XCTAssertGreaterThan(try payload.encoded().count, SyncPayload.sizeLimit)
        let fitted = try XCTUnwrap(payload.fitted())
        XCTAssertLessThanOrEqual(try fitted.encoded().count, SyncPayload.sizeLimit)
        XCTAssertEqual(fitted.game.moves, g.moves); XCTAssertEqual(fitted.ledger.logs, ledger.logs)
        XCTAssertGreaterThanOrEqual(fitted.ledger.history.count, SyncPayload.leastHistory)
        // Şifreli hali (28 bayt ek, base64, zarf) rölenin 96 KB sınırına sığar.
        XCTAssertLessThan((SyncPayload.sizeLimit + 28) * 4 / 3 + 100, 96 * 1024)
        // Kısaltılmışı alan taraf, uzunu bilen tarafla sonsuz atışmaya girmez.
        let refilled = SyncPayload(game: fitted.game.absorbingReviews(of: g), ledger: ledger)
        XCTAssertEqual(refilled.fitted(), fitted)
        XCTAssertNil(payload.fitted(to: 2_000))
    }

    func testDetailIsTrimmedBeforeComments() throws {
        var g = game([], trail: ["p1"])
        g.moves = (0..<400).map { ["g1f3", "g8f6", "f3g1", "f6g8"][$0 % 4] }
        let long = String(repeating: "Ayrıntılı bir koç açıklaması. ", count: 6)
        for i in stride(from: 0, to: 400, by: 2) { g.reviews[i] = review("Kısa bir koç açıklaması.", detail: long) }
        let payload = SyncPayload(game: g, ledger: SyncLedger())
        let size = try payload.encoded().count
        // Ayrıntıların yarısı kadar yer açmak gerekince yalnız en eski ayrıntılar düşer; kısa yorumlar yerinde kalır.
        let limit = size - 100 * long.utf8.count
        let fitted = try XCTUnwrap(payload.fitted(to: limit))
        XCTAssertLessThanOrEqual(try fitted.encoded().count, limit)
        XCTAssertEqual(fitted.game.reviews.count, 200)
        XCTAssertTrue(fitted.game.reviews.values.allSatisfy { $0.comment == "Kısa bir koç açıklaması." })
        let kept = fitted.game.reviews.filter { $0.value.detail != nil }.keys.sorted()
        XCTAssertFalse(kept.isEmpty)
        XCTAssertLessThan(kept.count, 200)
        XCTAssertEqual(kept, Array(stride(from: 400 - 2 * kept.count, to: 400, by: 2)))
        // Kısaltılmışı alan taraf, uzunu bilen tarafla sonsuz atışmaya girmez.
        let refilled = SyncPayload(game: fitted.game.absorbingReviews(of: g), ledger: SyncLedger())
        XCTAssertEqual(refilled.fitted(to: limit), fitted)
    }

    // MARK: Karar
    private func verdict(_ a: SyncGame, _ b: SyncGame, base: String? = nil) -> SyncMerge.Verdict { SyncMerge.verdict(local: a, remote: b, base: base) }

    func testVerdicts() {
        let root = game(["e2e4", "e7e5"], trail: ["p1", "r1"])
        let ahead = game(["e2e4", "e7e5", "g1f3"], trail: ["p1", "r1", "p2"])
        XCTAssertEqual(verdict(root, root), .same)
        XCTAssertEqual(verdict(ahead, root), .local(join: false)); XCTAssertEqual(verdict(root, ahead), .remote)
        // Geri alma: hamle sayısı azalsa da daha yeni.
        let undone = game([], trail: ["p1", "r1", "p2", "p3"])
        XCTAssertEqual(verdict(ahead, undone), .remote); XCTAssertEqual(verdict(undone, ahead), .local(join: false))

        let other = game(["e2e4", "e7e5", "d2d4"], trail: ["p1", "r1", "p9"])
        XCTAssertEqual(verdict(ahead, other), .conflict); XCTAssertEqual(verdict(other, ahead), .conflict)
        // Yarış: iki Mac aynı cevabı ayrı hesapladı.
        let replyA = game(["e2e4", "e7e5", "g1f3", "b8c6"], trail: ["p1", "r1", "p2", "r2"])
        let replyB = game(["e2e4", "e7e5", "g1f3", "g8f6"], trail: ["p1", "r1", "p2", "r3"])
        XCTAssertEqual(verdict(replyA, replyB), .remote); XCTAssertEqual(verdict(replyB, replyA), .remote)
        let playedOn = game(["e2e4", "e7e5", "g1f3", "g8f6", "f3e5"], trail: ["p1", "r1", "p2", "r3", "p4"])
        XCTAssertEqual(verdict(replyA, playedOn), .remote); XCTAssertEqual(verdict(playedOn, replyA), .local(join: true))
        // Aynı hamle iki yerde de oynandı.
        XCTAssertEqual(verdict(ahead, game(ahead.moves, trail: ["p1", "r1", "p7"])), .remote)
    }

    func testVerdictsForUnrelatedGames() {
        let mine = game(["e2e4"], id: "a", trail: ["pa"]), theirs = game(["d2d4"], id: "b", trail: ["pb"])
        let empty = game([], id: "c", trail: ["pc"])
        XCTAssertEqual(verdict(mine, theirs), .conflict)
        XCTAssertEqual(verdict(empty, theirs), .remote); XCTAssertEqual(verdict(theirs, empty), .local(join: true))
        var done = mine; done.declared = .resignation(winner: .black)
        XCTAssertEqual(verdict(done, theirs), .remote); XCTAssertEqual(verdict(theirs, done), .local(join: true))
        var blackStart = game(["e2e4"], id: "d", trail: ["pd"]); blackStart.playerColor = .black
        XCTAssertTrue(blackStart.isUntouched); XCTAssertFalse(mine.isUntouched)
    }

    func testTruncatedTrailUsesBase() {
        let old = game(["e2e4"], trail: ["p1"]), long = game(["e2e4", "e7e5", "g1f3"], trail: ["p8", "p9"])
        XCTAssertEqual(verdict(long, old), .conflict)
        XCTAssertEqual(verdict(long, old, base: "p1"), .local(join: false)); XCTAssertEqual(verdict(old, long, base: "p1"), .remote)
    }

    func testJoinDescendsFromBothAndStaysBounded() {
        let a = game(["e2e4"], trail: (0..<120).map { "pa\($0)" }), b = game(["d2d4"], id: "b", trail: (0..<120).map { "pb\($0)" })
        let joined = a.joined(with: b)
        XCTAssertEqual(verdict(a, joined), .remote); XCTAssertEqual(verdict(b, joined), .remote)
        XCTAssertLessThanOrEqual(joined.trail.count, SyncGame.trailLimit); XCTAssertEqual(joined.moves, a.moves)
    }

    func testReviewsMergeOnlyForSharedMoves() {
        var a = game(["e2e4", "e7e5", "g1f3"], trail: ["p1"]), b = game(["e2e4", "e7e5", "d2d4"], trail: ["p2"])
        a.reviews = [0: review("a")]; b.reviews = [0: review("b"), 2: review("başka hamle")]
        XCTAssertEqual(a.absorbingReviews(of: b).reviews, [0: review("b")])
        XCTAssertEqual(b.absorbingReviews(of: a).reviews, b.reviews)
        a.reviews = [:]
        XCTAssertEqual(a.absorbingReviews(of: b).reviews.keys.sorted(), [0])
    }

    // MARK: Defter
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    func testLedgerMatchesPlainStats() {
        var ledger = SyncLedger(), plain = PlayerStats()
        for i in 0..<400 {
            let opponent = Opponent.all.randomElement()!, score = [0, 0.5, 1, 1].randomElement()!, rated = Int.random(in: 0..<5) > 0
            let a = ledger.record(id: "\(i)", score: score, against: opponent, rated: rated, device: "A", now: start)
            XCTAssertEqual(a, plain.record(score: score, against: opponent, rated: rated))
            let s = ledger.stats(today: 0)
            XCTAssertEqual([s.wins, s.losses, s.draws, s.streak, s.bestStreak, s.rating], [plain.wins, plain.losses, plain.draws, plain.streak, plain.bestStreak, plain.rating])
            XCTAssertEqual(s.winsByOpponent, plain.winsByOpponent)
            XCTAssertEqual(s.ratingHistory.suffix(60), plain.ratingHistory.suffix(60))
            XCTAssertEqual(s.ratingHistory.max(), plain.ratingHistory.max())
            XCTAssertLessThan(ledger.logs["A"]!.games.count, 50)
        }
        _ = (ledger.record(id: "399", score: 1, against: Opponent.all[0], rated: true, device: "A", now: start))
        XCTAssertEqual(ledger.stats(today: 0).games, 400)
    }

    func testMergeIsUnionAndIdempotent() {
        var a = SyncLedger(), b = SyncLedger(), deviceA = "A", deviceB = "B"
        for i in 0..<70 {
            _ = a.record(id: "a\(i)", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
            _ = b.record(id: "b\(i)", score: 0, against: Opponent.all[1], rated: true, device: "B", now: start)
        }
        // Aynı maç iki yerde bitmiş: bir kez sayılır.
        _ = a.record(id: "ortak", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        _ = b.record(id: "ortak", score: 1, against: Opponent.all[1], rated: true, device: "B", now: start)
        a.recordPuzzle(5); b.recordPuzzle(2); b.recordPuzzle(5)
        a.recordDaily(day: 10); b.recordDaily(day: 11); a.recordDaily(day: 12)
        let before = a
        a.merge(b, device: &deviceA); b.merge(before, device: &deviceB); a.merge(b, device: &deviceA)
        XCTAssertEqual(a, b); XCTAssertEqual(deviceA, "A"); XCTAssertEqual(deviceB, "B")
        let s = a.stats(today: 13)
        XCTAssertEqual([s.wins, s.losses, s.games], [71, 70, 141])
        XCTAssertEqual(s.solvedPuzzles, [2, 5]); XCTAssertEqual(s.puzzleStreak, 3); XCTAssertEqual(s.lastPuzzleDay, 12)
        XCTAssertEqual(a.stats(today: 14).puzzleStreak, 0)
        let same = a
        a.merge(b, device: &deviceA); XCTAssertEqual(a, same)
    }

    func testDuplicateFoldedElsewhereIsNotCountedAgain() {
        var a = SyncLedger(), b = SyncLedger(), deviceB = "B"
        _ = b.record(id: "ortak", score: 1, against: Opponent.all[1], rated: true, device: "B", now: start)
        _ = a.record(id: "ortak", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        for i in 0..<60 { _ = a.record(id: "\(i)", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start) }
        XCTAssertFalse(a.logs["A"]!.games.contains { $0.id == "ortak" })
        b.merge(a, device: &deviceB)
        XCTAssertEqual(b.stats(today: 0).games, 61)
    }

    func testSoloHistoriesMergeOnce() {
        func solo(_ rating: Int, _ wins: Int, _ device: String) -> SyncLedger {
            var s = PlayerStats(); s.rating = rating; s.wins = wins; s.ratingHistory = [800, rating]; s.bestStreak = 3; s.winsByOpponent = ["cirak": wins]
            var l = SyncLedger(migrating: s, device: device, now: start)
            XCTAssertEqual(l.stats(today: 0), s)
            l.share(device: device, now: start)
            return l
        }
        var a = solo(1200, 30, "A"), device = "A"
        let b = solo(1000, 10, "B")
        a.merge(b, device: &device); a.merge(b, device: &device)
        let s = a.stats(today: 0)
        XCTAssertEqual(s.wins, 40); XCTAssertEqual(s.rating, 1150); XCTAssertEqual(s.winsByOpponent, ["cirak": 40]); XCTAssertEqual(s.bestStreak, 3)
        XCTAssertEqual(s.ratingHistory.last, 1150)
        let delta = a.record(id: "yeni", score: 1, against: Opponent.all[3], rated: true, device: device, now: start)!
        XCTAssertEqual(a.stats(today: 0).rating, 1150 + delta)
        // İkinci kez paylaşma ortak defteri bozmaz.
        let shared = a; a.share(device: device, now: start); XCTAssertEqual(a, shared)
    }

    func testReset() {
        var a = SyncLedger(), b = SyncLedger(), deviceA = "A", deviceB = "B"
        _ = a.record(id: "1", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        _ = b.record(id: "2", score: 1, against: Opponent.all[1], rated: true, device: "B", now: start)
        b.recordPuzzle(4)
        b.merge(a, device: &deviceB); a = b
        a.clear(counted: "1", device: deviceA, now: start.addingTimeInterval(100))
        XCTAssertEqual(a.stats(today: 0), PlayerStats())
        // B sıfırlamadan habersiz, sonra bir oyun daha bitirdi.
        _ = b.record(id: "3", score: 0, against: Opponent.all[1], rated: true, device: "B", now: start.addingTimeInterval(200))
        var early = a; early.merge(b, device: &deviceA); XCTAssertEqual(early, a)
        b.merge(a, device: &deviceB)
        XCTAssertEqual(b.stats(today: 0).games, 1); XCTAssertEqual(b.stats(today: 0).losses, 1); XCTAssertEqual(b.solved, [])
        XCTAssertTrue(b.contains("2")); XCTAssertTrue(b.contains("1"))
        a.merge(b, device: &deviceA); XCTAssertEqual(a, b)
    }

    func testRestoredBackupKeepsBothHistories() {
        var live = SyncLedger(), device = "A"
        _ = live.record(id: "1", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        var restored = live
        _ = live.record(id: "2", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        _ = live.record(id: "3", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        _ = restored.record(id: "4", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        restored.merge(live, device: &device)
        XCTAssertNotEqual(device, "A")
        XCTAssertEqual(restored.stats(today: 0).games, 4)
        var other = "Z"
        live.merge(restored, device: &other); XCTAssertEqual(live, restored)
    }

    func testRetract() {
        var a = SyncLedger()
        _ = a.record(id: "1", score: 1, against: Opponent.all[1], rated: true, device: "A", now: start)
        a.retract("1", device: "B"); XCTAssertTrue(a.contains("1"))
        a.retract("1", device: "A"); XCTAssertFalse(a.contains("1")); XCTAssertEqual(a.stats(today: 0), PlayerStats())
    }
}
