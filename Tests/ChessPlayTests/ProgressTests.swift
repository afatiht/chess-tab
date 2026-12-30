@testable import ChessCore
import XCTest
@testable import ChessPlay

final class ProgressTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    private func match(_ moves: [String], color: PieceColor = .white, resigned: PieceColor? = nil) -> Match {
        var game = Game(startFEN: Position.startFEN, uciMoves: moves)!
        if let resigned { game.resign(resigned) }
        return Match(game: game, playerColor: color, opponentID: "cirak", startedAt: start)
    }
    /// `count` maçlık defter; her maç bir saat arayla biter.
    private func ledger(_ count: Int, device: String = "A", prefix: String = "", from offset: Int = 0) -> SyncLedger {
        var l = SyncLedger()
        for i in 0..<count { add(i, to: &l, device: device, prefix: prefix, offset: offset) }
        return l
    }
    private func add(_ i: Int, to l: inout SyncLedger, device: String = "A", prefix: String = "", offset: Int = 0) {
        let id = "\(prefix)\(i)"
        _ = l.record(id: id, score: [1, 0, 0.5, 1][i % 4], against: Opponent.all[i % 3], match: match(["e2e4", "e7e5", "g1f3"], resigned: .black),
                     device: device, now: start.addingTimeInterval(Double(offset + i) * 3600))
        l.note(accuracy: 60 + i % 30, of: id)
    }
    private func progress(_ l: SyncLedger) -> PlayerProgress {
        PlayerProgress(stats: l.stats(today: 0), games: l.playedGames, now: start)
    }
    /// 1.3.2'nin yazdığı: geçmiş bölümü yok.
    private func withoutHistory(_ l: SyncLedger) throws -> SyncLedger {
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(l)) as! [String: Any]
        object["h"] = nil
        return try JSONDecoder().decode(SyncLedger.self, from: JSONSerialization.data(withJSONObject: object))
    }

    // MARK: Derece
    func testRanks() {
        XCTAssertEqual(Rank.all.map(\.floor), Rank.all.map(\.floor).sorted())
        XCTAssertEqual(Rank.of(PlayerStats().rating).name, "Kalfa")
        XCTAssertEqual(Rank.of(100).name, "Çırak"); XCTAssertEqual(Rank.of(-5).name, "Çırak")
        XCTAssertEqual(Rank.of(899).name, "Kalfa"); XCTAssertEqual(Rank.of(900).name, "Başkalfa"); XCTAssertEqual(Rank.of(9999).name, "Efsane")
        XCTAssertEqual(Rank.of(1050).progress(at: 1050), 0.5); XCTAssertEqual(Rank.of(2500).progress(at: 2500), 1)
        XCTAssertNil(Rank.of(2400).next)
        XCTAssertEqual(Rank.all.dropLast().compactMap(\.regular), Opponent.all); XCTAssertNil(Rank.all.last?.regular)
        var stats = PlayerStats(); stats.rating = 850
        XCTAssertEqual(PlayerProgress(stats: stats, games: [], now: start).rankNote, "Başkalfa için 50 puan daha gerekiyor.")
    }

    // MARK: Geçmiş
    func testEveryGameStaysInHistoryAfterFolding() {
        let l = ledger(130), p = progress(l)
        XCTAssertLessThan(l.logs["A"]!.games.count, 50)
        XCTAssertEqual(p.games.map(\.id), (0..<130).map(String.init))
        XCTAssertEqual(p.games.map(\.number), Array(1...130))
        XCTAssertEqual(p.games.last?.rating, l.stats(today: 0).rating)
        XCTAssertEqual(p.earlier, [800])
        // Seyir, puanı baştan sona aynı adımlarla izler.
        for (before, after) in zip(p.games, p.games.dropFirst()) { XCTAssertEqual(before.rating + after.change!, after.rating) }
        XCTAssertEqual(p.games[0].detail, "Beyaz · 2 hamle · terk"); XCTAssertEqual(p.games[5].accuracy, 65)
        XCTAssertNil(p.rivalryNote)
        XCTAssertEqual(p.rivalries.reduce(0) { $0 + $1.games }, 130)
    }

    func testOldSaveShowsWhatItKnows() throws {
        let old = try withoutHistory(ledger(130)), p = progress(old), stats = old.stats(today: 0)
        XCTAssertEqual(old.history, [:])
        // Katlanmış maçların yalnız puanı bilinir; tek tek duranlar ayrıntısız görünür.
        XCTAssertEqual(p.games.count, old.logs["A"]!.games.count)
        XCTAssertEqual(p.games.last?.number, 130); XCTAssertEqual(p.games.last?.detail, ""); XCTAssertNil(p.games.last?.accuracy)
        XCTAssertEqual(p.earlier.last! + p.games[0].change!, p.games[0].rating)
        XCTAssertGreaterThan(p.earlier.count, 10)
        XCTAssertNotNil(p.rivalryNote)
        let all = p.slice(nil)
        XCTAssertEqual([all.wins, all.draws, all.losses], [stats.wins, stats.draws, stats.losses])
        XCTAssertEqual(all.points.last?.rating, stats.rating); XCTAssertEqual(all.change, stats.rating - 800)
        XCTAssertEqual(all.accuracies, [])
        // Yeni sürümde oynanmaya devam edilince eldekiler katlanırken geçmişe geçer.
        var next = old
        for i in 130..<200 { add(i, to: &next) }
        XCTAssertEqual(progress(next).games.count, p.games.count + 70)
    }

    func testDamagedHistoryDoesNotTakeTheLedger() throws {
        let text = String(decoding: try JSONEncoder().encode(ledger(3)), as: UTF8.self)
        let range = text.range(of: #""h":{"#)!
        let broken = try JSONDecoder().decode(SyncLedger.self, from: Data(text.replacingCharacters(in: range, with: #""h":{"x":7,"#).utf8))
        XCTAssertEqual(broken.stats(today: 0).games, 3); XCTAssertEqual(progress(broken).games.count, 3)
    }

    func testRetractedGameLeavesHistoryForGood() {
        var a = ledger(2), b = a, device = "A", other = "B"
        a.retract("1", device: "A")
        XCTAssertEqual(progress(a).games.map(\.id), ["0"])
        // Eski hali bilen taraf onu geri getirmez, kendisi de unutur.
        a.merge(b, device: &device); b.merge(a, device: &other)
        XCTAssertEqual(progress(a).games.map(\.id), ["0"]); XCTAssertEqual(progress(b).games.map(\.id), ["0"]); XCTAssertEqual(a, b)
        // Sürdürülüp yeniden biten oyun son haliyle görünür.
        _ = a.record(id: "1", score: 1, against: Opponent.all[4], match: match(["e2e4"], color: .black, resigned: .white), device: "A", now: start)
        b.merge(a, device: &other)
        XCTAssertEqual(progress(b).games.last?.opponent, Opponent.all[4]); XCTAssertEqual(progress(b).games.last?.detail, "Siyah · 1 hamle · terk")
        XCTAssertEqual(a, b)
    }

    func testMergingWithOldVersionKeepsDetails() throws {
        var mine = ledger(5), device = "A"
        // Eski sürümlü cihaz deftere kendi maçını ekler ve geçmişi yazmadan geri gönderir.
        var theirs = try withoutHistory(mine)
        _ = theirs.record(id: "eski", score: 1, against: Opponent.all[1], device: "B", now: start.addingTimeInterval(90_000))
        theirs = try withoutHistory(theirs)
        mine.merge(theirs, device: &device)
        XCTAssertEqual(device, "A")
        XCTAssertEqual(progress(mine).games.map(\.id), ["0", "1", "2", "3", "4", "eski"])
        XCTAssertEqual(progress(mine).games.map(\.accuracy), [60, 61, 62, 63, 64, nil])
        let settled = mine
        mine.merge(theirs, device: &device); XCTAssertEqual(mine, settled)
        // Eski sürüm sonra bölümünü katlasa da maçı burada kalır.
        for i in 0..<60 { _ = theirs.record(id: "e\(i)", score: 1, against: Opponent.all[1], device: "B", now: start.addingTimeInterval(100_000 + Double(i))) }
        mine.merge(try withoutHistory(theirs), device: &device)
        XCTAssertTrue(progress(mine).games.contains { $0.id == "eski" })
        XCTAssertEqual(mine.stats(today: 0).games, 66)
    }

    func testMergeOrderDoesNotMatter() {
        for _ in 0..<200 {
            let entries = (0..<3).map { _ in
                var e = HistoryEntry(FinishedGame(id: "x", at: Milliseconds.random(in: 1...2), opponent: Opponent.all[0], score: [0, 1].randomElement()!, delta: Bool.random() ? 5 : nil))
                e.accuracy = [nil, 70, 80].randomElement()!; e.moves = [nil, 30, 31].randomElement()!; e.color = [nil, .white].randomElement()!
                return Bool.random() ? e : HistoryEntry(voiding: e, at: e.at)
            }
            let (a, b, c) = (entries[0], entries[1], entries[2])
            XCTAssertEqual(a.merged(with: b), b.merged(with: a)); XCTAssertEqual(a.merged(with: a), a)
            // Kim kimden önce duyarsa duysun, hepsi birbirini duyunca aynı yere varılır.
            var one = a.merged(with: b).merged(with: c), two = c.merged(with: b).merged(with: a)
            (one, two) = (one.merged(with: two), two.merged(with: one))
            XCTAssertEqual(one, two)
        }
    }

    func testResetClearsHistoryEverywhere() {
        var a = ledger(4), b = a, device = "A", other = "B"
        a.clear(counted: nil, device: "A", now: start.addingTimeInterval(200_000))
        XCTAssertEqual(a.history, [:])
        _ = b.record(id: "sonra", score: 1, against: Opponent.all[0], match: match(["e2e4"], resigned: .black), device: "B", now: start.addingTimeInterval(300_000))
        b.merge(a, device: &other); a.merge(b, device: &device)
        XCTAssertEqual(progress(a).games.map(\.id), ["sonra"]); XCTAssertEqual(progress(a).games.first?.moves, 1); XCTAssertEqual(a, b)
    }

    func testStartingToShareKeepsHistory() {
        var a = ledger(30), b = ledger(10, device: "B", prefix: "b", from: 5), deviceA = "A", deviceB = "B"
        a.share(device: "A", now: start.addingTimeInterval(500_000)); b.share(device: "B", now: start.addingTimeInterval(500_000))
        a.merge(b, device: &deviceA); b.merge(a, device: &deviceB)
        XCTAssertEqual(a, b)
        let p = progress(a)
        XCTAssertEqual(p.games.count, 40); XCTAssertEqual(p.stats.games, 40)
        XCTAssertEqual(p.games.map(\.number), Array(1...40)); XCTAssertEqual(p.games.last?.rating, p.stats.rating)
    }

    // MARK: Yük
    func testHistoryYieldsToSizeLimitWithoutEndlessCorrections() throws {
        var a = ledger(260), b = ledger(150, device: "B", prefix: "b", from: 60), deviceA = "A", deviceB = "B"
        func payload(_ l: SyncLedger) -> SyncPayload { SyncPayload(game: SyncGame(match(["e2e4"])), ledger: l) }
        let game = payload(a).game
        func sent(_ l: SyncLedger, _ limit: Int) throws -> SyncPayload { try XCTUnwrap(SyncPayload(game: game, ledger: l).fitted(to: limit)) }

        XCTAssertEqual(try sent(a, 60_000).ledger.history.count, 200)
        for limit in [60_000, 14_000, 12_345, 11_000] {
            var (x, y) = (a, b), writes = 0
            // Röleye sırayla yazarlar; kimse karşısındakini düzeltmiyorsa durulur.
            var room: SyncPayload?
            for turn in 0..<20 {
                let isA = turn % 2 == 0
                if let room { if isA { x.merge(room.ledger, device: &deviceA) } else { y.merge(room.ledger, device: &deviceB) } }
                let mine = try sent(isA ? x : y, limit)
                XCTAssertLessThanOrEqual(try mine.encoded().count, limit)
                if mine != room { room = mine; writes += 1 }
            }
            XCTAssertLessThanOrEqual(writes, 5, "\(limit)")
            XCTAssertEqual(try sent(x, limit), try sent(y, limit))
        }
        XCTAssertEqual(progress(a).games.count, 260)
        a.merge(b, device: &deviceA); b.merge(a, device: &deviceB); XCTAssertEqual(a, b)
    }

    func testHistoryIsBounded() {
        var l = SyncLedger()
        for i in 0..<HistoryEntry.limit + 50 {
            var e = HistoryEntry(FinishedGame(id: "\(i)", at: Milliseconds(i), opponent: Opponent.all[0], score: 1, delta: 1)); e.accuracy = 90
            l.history["\(i)"] = e
        }
        _ = l.record(id: "son", score: 1, against: Opponent.all[0], device: "A", now: start)
        XCTAssertEqual(l.history.count, HistoryEntry.limit); XCTAssertNotNil(l.history["son"]); XCTAssertNil(l.history["0"])
    }

    // MARK: Gelişim
    func testSlices() {
        let p = progress(ledger(45))
        let ten = p.slice(10)
        XCTAssertEqual(ten.points.count, 11); XCTAssertEqual(ten.games, 10); XCTAssertEqual(ten.points.map(\.id), Array(0...10))
        XCTAssertEqual(ten.change, p.stats.rating - p.games[34].rating)
        XCTAssertEqual(ten.accuracies.count, 10); XCTAssertEqual(ten.accuracies.first?.id, 1)
        XCTAssertEqual(ten.accuracies.last!.trend, Double((40..<45).reduce(0) { $0 + 60 + $1 % 30 }) / 5, accuracy: 0.001)
        XCTAssertEqual(ten.averageMoves, 2)
        let all = p.slice(nil), hundred = p.slice(100)
        XCTAssertEqual(all.points.count, 46); XCTAssertEqual(all, hundred)
        XCTAssertEqual([all.wins, all.draws, all.losses], [p.stats.wins, p.stats.draws, p.stats.losses])
        for rating in all.points.map(\.rating) { XCTAssertTrue(all.range.contains(rating)) }
        for line in all.thresholds { XCTAssertTrue(all.range.contains(line.rank.floor)) }
        // Eğri sınırı solda aşıyorsa ad sağa, sağda aşıyorsa sola yazılır.
        func trailing(_ ratings: [Int]) -> [Bool] {
            var stats = PlayerStats(); stats.ratingHistory = ratings; stats.rating = ratings.last!; stats.wins = ratings.count - 1
            return PlayerProgress(stats: stats, games: [], now: start).slice(nil).thresholds.map(\.isTrailing)
        }
        XCTAssertEqual(trailing([890, 905, 910, 930, 950, 970, 990, 1010, 1030, 1050]), [true])
        XCTAssertEqual(trailing([800, 810, 820, 830, 840, 850, 860, 880, 900, 910]), [false])
        XCTAssertEqual(p.spans, [10, 30, nil]); XCTAssertEqual(p.usualSpan, 30); XCTAssertEqual(progress(ledger(10)).spans, [nil])
        XCTAssertEqual([ten.first, ten.last, all.first, all.last], [36, 45, 1, 45])
        for slice in [ten, all, progress(ledger(3)).slice(nil)] {
            XCTAssertTrue((2...5).contains(slice.ticks.count), "\(slice.range) \(slice.ticks)")
            for tick in slice.ticks { XCTAssertTrue(slice.range.contains(tick)) }
            XCTAssertEqual(slice.accuracyRange, slice == ten ? 60...100 : 50...100); XCTAssertEqual(slice.accuracyTicks, [60, 80, 100])
        }
        let empty = PlayerProgress().slice(nil)
        XCTAssertEqual(empty.points.count, 1); XCTAssertNil(empty.score); XCTAssertNil(empty.averageAccuracy)
    }

    func testDates() {
        let late = Date(timeIntervalSince1970: 1_798_580_400), year = LocalTime.year(of: late)
        XCTAssertNotNil(LocalTime.stamp(late, year: year).range(of: #"^\d{1,2} Ara \d\d:\d\d$"#, options: .regularExpression), LocalTime.stamp(late, year: year))
        XCTAssertNotNil(LocalTime.stamp(late, year: year + 1).range(of: #"^\d{1,2} Ara 20\d\d$"#, options: .regularExpression))
    }
}
