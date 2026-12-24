@testable import ChessCore
@testable import ChessPlay
import XCTest

/// Karşıdan gelen her şey düşmanca olabilir: hiçbir yük uygulamayı çökertmemeli, kaydı bozulmuş masadan da kalkılabilmeli.
@MainActor final class DuelHostileTests: XCTestCase {
    private var settings: AppSettings!
    override func setUp() async throws { settings = AppSettings(defaults: UserDefaults(suiteName: "duel-\(UUID().uuidString)")!) }

    private let me = "aaaa", rival = "bbbb"
    private let numbers: [Any] = [Int.max, Int.min, Int.max - 1, -1, 0, 2, 1_300, 4_000_000_000, 1e300, -1e300, 9.3e18, 0.5, true]
    private let texts: [Any] = ["", "e2e4", "e2e9", "e7e8q", "a1a1", "☃️☃️", "\u{0}\u{202E}", "0000", "aaaa", "bbbb",
                               String(repeating: "x", count: 5_000), String(repeating: "\u{0301}", count: 500)]
    private let shapes: [Any] = [NSNull(), [Any](), [String: Any](), ["i", 1] as [Any], ["aaaa": Int.max, "bbbb": Int.max, "cccc": 1]]

    /// Bütün alanları dolu, geçerli haller: süren ikinci oyun ve bitmiş ikinci oyun
    private func states() throws -> [DuelState] {
        var s = DuelState().applying(.join(nick: "Ali", coin: false, at: 1_800_000_000_000), by: me)!
        s = s.applying(.join(nick: "Bora", coin: false, at: 1_800_000_000_000), by: rival)!
        for (ply, uci) in ["e2e4", "e7e5"].enumerated() { s = s.applying(.move(game: 1, ply: ply, uci: uci), by: ply == 0 ? me : rival)! }
        for id in [me, rival] { s = s.applying(.say(DuelRemark(line: 1, serial: 1)), by: id)! }
        let first = s
        s = s.applying(.resign(game: 1), by: me)!
        for id in [me, rival] { s = s.applying(.rematch(after: 1, at: 1_800_000_100_000), by: id)! }
        for (ply, uci) in ["d2d4", "d7d5"].enumerated() { s = s.applying(.move(game: 2, ply: ply, uci: uci), by: ply == 0 ? rival : me)! }
        let second = s.applying(.offerDraw(game: 2, ply: 2), by: rival)!
        let ended = second.applying(.answerDraw(game: 2, ply: 2, accept: true), by: me)!.applying(.rematch(after: 2, at: 5), by: rival)!
        return [first, second, ended.applying(.leave, by: rival)!]
    }

    /// `value` içindeki her düğümü sırayla bozar.
    private func mutations(of value: Any) -> [Any] {
        var all: [Any]
        switch value {
        case is String: all = texts + numbers.prefix(3)
        case is NSNumber: all = numbers + [texts[1]]
        default: all = []
        }
        all += shapes
        if let map = value as? [String: Any] {
            for (key, child) in map {
                for changed in mutations(of: child) { all.append(map.merging([key: changed]) { $1 }) }
                all.append(map.filter { $0.key != key })
            }
            for key in ["cccc", "bbbb", "aaaa", "", "x", "g", "o", "d"] where map[key] == nil {
                for extra in [Int.max, "cccc", "bbbb"] as [Any] { all.append(map.merging([key: extra]) { $1 }) }
            }
        } else if let list = value as? [Any] {
            for (index, child) in list.enumerated() {
                for changed in mutations(of: child) { var copy = list; copy[index] = changed; all.append(copy) }
            }
            if let last = list.last { all.append(Array(repeating: last, count: 3_000)); all.append(list + [last]) }
        }
        return all
    }

    private func data(_ json: Any) throws -> Data? {
        guard JSONSerialization.isValidJSONObject(json) else { return nil }
        return try JSONSerialization.data(withJSONObject: json)
    }

    /// Masadaki `known` hali verilen yük olan kayıt
    private func record(knowing payload: Data, pending: [DuelAction] = []) throws -> Data {
        var record = DuelRecord(code: FriendCode(), kind: .friend, isGuest: false, now: Date(timeIntervalSince1970: 1_800_000_000))
        record.me = me
        record.pending = pending
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        json["known"] = try JSONSerialization.jsonObject(with: payload)
        return try JSONSerialization.data(withJSONObject: ["nick": "Ali", "tables": [json]])
    }

    /// Kullanıcının masada yapabileceği her şey
    private func exercise(_ session: DuelSession) {
        session.say(1); session.askRematch(); session.offerDraw(); session.answerDraw(accept: true); session.resign()
        session.rename("Can"); _ = session.takePut(); session.disconnected()
        _ = (session.pgn(myNick: "Ali"), session.gamesPlayed, session.rivalNick, session.canOfferDraw, session.moveCount, session.isSettled)
        session.leave()
        // Arayüz bu dört durumda masayı kaldırabilir.
        XCTAssertTrue(session.hasLeft || session.problem != nil || session.isRivalGone || !session.state.isSeated(me))
    }

    func testMutatedPayloadsNeverCrash() async throws {
        let known = try states()
        var accepted = 0, refused = 0
        for (index, state) in known.enumerated() {
            let all = mutations(of: try JSONSerialization.jsonObject(with: state.encoded()))
            for (turn, json) in all.enumerated() {
                guard let payload = try data(json), let changed = try? DuelState(data: payload) else { refused += 1; continue }
                accepted += 1
                // Sınırdan geçen yük üç yoldan gelir: ilk hal, sonraki hal, yazmamızın geri çevrilmesi.
                let base = known[turn % 3 == 0 ? index : 0]
                for (start, rejects) in [(DuelState(), false), (base, false), (base, true)] {
                    let book = try JSONDecoder().decode(FriendBook.self, from: record(knowing: start.encoded(), pending: [.say(DuelRemark(line: 3, serial: 7))]))
                    let session = try XCTUnwrap(DuelSession(record: book.tables[0], settings: settings))
                    session.received(rev: 4, payload: changed, rejectingPut: rejects)
                    exercise(session)
                }
            }
        }
        XCTAssertGreaterThan(refused, 1_000)
        XCTAssertGreaterThan(accepted, 10)
    }

    /// Eski sürümün diske yazdığı bozuk kayıt: uygulama açılır, masa sorunu söyler, kalkınca silinebilir.
    func testPoisonedRecordsStillOpen() async throws {
        var stopped = 0
        for state in try states() {
            for json in mutations(of: try JSONSerialization.jsonObject(with: state.encoded())) {
                guard let payload = try data(json) else { continue }
                let book = try JSONDecoder().decode(FriendBook.self, from: record(knowing: payload))
                guard let table = book.tables.first else { continue }
                let session = try XCTUnwrap(DuelSession(record: table, settings: settings))
                if session.problem != nil { stopped += 1 } else { XCTAssertTrue(session.state.isSound) }
                exercise(session)
            }
        }
        XCTAssertGreaterThan(stopped, 100)
    }

    /// Her sayı alanı tek tek: aralık dışı değer çözümlemede reddedilir.
    func testNumbersAreBounded() async throws {
        let state = try states()[1]
        let source = try XCTUnwrap(JSONSerialization.jsonObject(with: state.encoded()) as? [String: Any])
        let game = try XCTUnwrap(source["g"] as? [String: Any]), remarks = try XCTUnwrap(source["l"] as? [String: Any])
        let bad = [Int.max, Int.min, -1, 1_000_000_000_000_000_000]
        for value in bad {
            var payloads = [source.merging(["d": value]) { $1 }, source.merging(["w": [rival: value]]) { $1 }]
            for key in ["n", "s"] { payloads.append(source.merging(["g": game.merging([key: value]) { $1 }]) { $1 }) }
            payloads.append(source.merging(["g": game.merging(["a": [rival: value]]) { $1 }]) { $1 })
            for key in ["l", "s"] {
                let said = try XCTUnwrap(remarks[rival] as? [String: Any]).merging([key: value]) { $1 }
                payloads.append(source.merging(["l": remarks.merging([rival: said]) { $1 }]) { $1 })
            }
            for payload in payloads { XCTAssertThrowsError(try DuelState(data: JSONSerialization.data(withJSONObject: payload)), "\(payload)") }
        }
        // Sürüm alanı büyükse güncelleme istenir, küçükse bozuktur.
        for (version, error) in [(Int.max, DuelState.ReadError.needsUpdate), (Int.min, .damaged), (0, .damaged)] {
            let payload = try JSONSerialization.data(withJSONObject: source.merging(["v": version]) { $1 })
            XCTAssertThrowsError(try DuelState(data: payload)) { XCTAssertEqual($0 as? DuelState.ReadError, error) }
        }
        XCTAssertEqual(Int.max.adding(1), .max)
        XCTAssertEqual(Int.min.adding(-1), .min)
    }

    func testBoundsStopTheTableNotTheApp() async throws {
        var state = try states()[1].applying(.resign(game: 2), by: rival)!
        state.game?.number = DuelLimits.games.upperBound
        state.remarks[me]?.serial = DuelLimits.serials.upperBound
        state.wins[rival] = DuelLimits.score.upperBound
        let book = try JSONDecoder().decode(FriendBook.self, from: record(knowing: state.encoded()))
        let session = try XCTUnwrap(DuelSession(record: book.tables[0], settings: settings))
        XCTAssertNil(session.problem)
        session.received(rev: 1, payload: state)
        exercise(session)
    }

    func testLobbySecrets() async {
        for secret in ["", "zz", String(repeating: "f", count: 19), String(repeating: "f", count: 100_000), String(repeating: "☃", count: 20),
                       String(repeating: "é", count: 10), "+1+1+1+1+1+1+1+1+1+1", String(repeating: " ", count: 20)] {
            if let code = FriendCode(hex: secret) { XCTAssertEqual(code.bytes.count, 10) }
        }
    }

    /// Kendi adımız röleden geri geldiğinde aynen eşleşmeli.
    func testNicknamesSurviveTheRoundTrip() async {
        var seed = SystemRandomNumberGenerator()
        let odd: [UInt32] = [0x20, 0xA0, 0x0301, 0x200D, 0x202E, 0xFE0F, 0x1F468, 0x1F469, 0x1F1F9, 0x1F1F7, 0x1100, 0x1161, 0x11A8, 0x0D, 0x0A,
                             0x61, 0x49, 0x130, 0xFB01, 0x1F3FD, 0x0915, 0x094D, 0xE0061, 0xB7]
        for _ in 0..<20_000 {
            let scalars = (0..<Int.random(in: 0...40, using: &seed)).map { _ in Unicode.Scalar(odd.randomElement(using: &seed)!)! }
            let typed = String(String.UnicodeScalarView(scalars))
            guard let once = Nickname.clean(typed) else { continue }
            guard Nickname.clean(once) == once else { return XCTFail(scalars.map { String($0.value, radix: 16) }.joined(separator: " ")) }
        }
    }
}
