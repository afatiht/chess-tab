import ChessCore
#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Deftere geçen bir maç.
struct FinishedGame: Codable, Sendable, Hashable {
    var id: String
    /// 1970'ten beri milisaniye
    var at: Milliseconds
    var opponentID: String
    var opponentRating: Int
    /// 2 galibiyet, 1 beraberlik, 0 yenilgi
    var points: Int
    /// Puan değişimi; puansız maçta nil
    var delta: Int?

    init(id: String, at: Milliseconds, opponent: Opponent, score: Double, delta: Int?) {
        self.id = id; self.at = at; opponentID = opponent.id; opponentRating = opponent.rating
        points = Int(score * 2); self.delta = delta
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(id); try c.encode(at); try c.encode(opponentID); try c.encode(opponentRating); try c.encode(points)
        try c.encode(delta)
    }
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        id = try c.decode(String.self); at = min(max(try c.decode(Milliseconds.self), 0), latestInstant); opponentID = try c.decode(String.self)
        opponentRating = try c.decode(Int.self); points = try c.decode(Int.self); delta = try c.decode(Int?.self)
    }
}

/// Tek tek tutulmayan maçların toplamı.
struct Totals: Codable, Sendable, Equatable {
    var wins = 0, losses = 0, draws = 0
    var beaten: [String: Int] = [:]
    var streak = 0, bestStreak = 0
    /// Senkron öncesi toplamda puanın kendisi, sonradan katlananlarda yalnız değişimi
    var rating = 0
    var history: [Int] = []
    /// Kapsadığı son an
    var at: Milliseconds = 0
    var games: Int { wins + losses + draws }

    mutating func add(_ game: FinishedGame) {
        switch game.points {
        case 2: wins += 1; beaten[game.opponentID, default: 0] += 1
        case 1: draws += 1
        default: losses += 1
        }
        rating += game.delta ?? 0
    }

    private enum CodingKeys: String, CodingKey {
        case wins = "w", losses = "l", draws = "d", beaten = "o", streak = "s", bestStreak = "b", rating = "r", history = "h", at = "t"
    }
}

/// Bir cihazın kendi yazdığı bölüm. Yalnız sahibi değiştirir; bu yüzden yüksek `version` ötekini bütünüyle kapsar
/// ve eski maçları katlamak hiçbir maçı iki kez saydırmaz ya da kaybettirmez.
struct DeviceLog: Codable, Sendable, Equatable {
    static let keep = 25

    var version = 0
    /// Senkron açılmadan önceki toplam; cihaz başına bir kez
    var solo: Totals?
    var folded: Totals?
    var foldedIDs: [String] = []
    var games: [FinishedGame] = []

    private enum CodingKeys: String, CodingKey { case version = "v", solo = "s", folded = "f", foldedIDs = "x", games = "g" }
}

/// Bütün Mac'lerin ortak defteri. Birleştirme sırasız ve tekrarlanabilirdir; istatistikler her zaman buradan türetilir.
public struct SyncLedger: Codable, Sendable, Equatable {
    /// "Defteri sıfırla": büyük olan önceki her şeyi geçersiz kılar.
    struct Reset: Codable, Sendable, Equatable, Comparable {
        var count = 0, at: Milliseconds = 0
        var id = ""
        static func < (a: Reset, b: Reset) -> Bool { (a.count, a.at, a.id) < (b.count, b.at, b.id) }
    }

    var logs: [String: DeviceLog] = [:]
    var reset = Reset()
    /// Çözülen bulmacalar, artan sırada
    var solved: [Int] = []
    /// Günün bulmacasının çözüldüğü gün aralıkları [ilk, son], artan sırada
    var days: [[Int]] = []
    /// Maç maç geçmiş: kimlik → maç. Toplamlara karışmaz.
    var history: [String: HistoryEntry] = [:]

    init() {}

    /// Geçmiş, sonradan eklenmiş bir bölümdür: yoksa ya da okunamıyorsa defterin gerisi yine okunur.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        logs = try c.decode([String: DeviceLog].self, forKey: .logs)
        reset = try c.decode(Reset.self, forKey: .reset)
        solved = try c.decode([Int].self, forKey: .solved)
        days = try c.decode([[Int]].self, forKey: .days)
        history = (try? c.decodeIfPresent([String: HistoryEntry].self, forKey: .history)) ?? [:]
    }

    /// 1.0.0 kaydı: eldeki toplam bu cihazın tabanı olur.
    /// `isProvisional`: sonraki bir sürümden 1.0.0'a dönülmüş; toplam, senkrondaki bütün Mac'lerin toplamı olabilir.
    /// Eksi sürüm bunu işaretler: ortak defterle ilk karşılaşmada taban bırakılır, yoksa her şey iki kez sayılırdı.
    init(migrating stats: PlayerStats, device: String, isProvisional: Bool = false, now: Date) {
        guard stats != PlayerStats() else { return }
        logs[device] = DeviceLog(version: isProvisional ? -1_000_000_000 : 1, solo: Self.totals(of: stats, at: milliseconds(now)))
        solved = Set(stats.solvedPuzzles).sorted()
        if let last = stats.lastPuzzleDay { days = [[last - max(0, stats.puzzleStreak - 1), last]] }
    }

    private static func totals(of s: PlayerStats, at: Milliseconds) -> Totals {
        Totals(wins: s.wins, losses: s.losses, draws: s.draws, beaten: s.winsByOpponent, streak: s.streak, bestStreak: s.bestStreak,
               rating: s.rating, history: s.ratingHistory, at: at)
    }

    /// Grafiğin gösterdiği son kısım; tepe değer dışarıda kaldıysa başa eklenir.
    private static func trimmed(_ history: [Int]) -> [Int] {
        let tail = Array(history.suffix(60))
        guard let peak = history.max(), let shown = tail.max(), peak > shown else { return tail }
        return [peak] + tail
    }

    // MARK: Okuma

    /// Sayılan maçlar, oynanış sırasıyla. İki Mac aynı maçı ayrı ayrı bitirdiyse kimliği küçük olanınki sayılır.
    private var liveGames: [FinishedGame] {
        var games: [String: FinishedGame] = [:]
        for (device, log) in logs.sorted(by: { $0.key < $1.key }) {
            for game in log.games where games[game.id] == nil && !isFolded(game.id, except: device) { games[game.id] = game }
        }
        return games.values.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    private func isFolded(_ id: String, except device: String) -> Bool {
        logs.contains { $0.key != device && $0.value.foldedIDs.contains(id) }
    }

    func contains(_ id: String) -> Bool {
        logs.values.contains { log in log.foldedIDs.contains(id) || log.games.contains { $0.id == id } }
    }

    /// Bilinen bütün maçlar, oynanış sırasıyla. Sayılan maçta defterin kendi kaydı geçerlidir.
    var playedGames: [(id: String, entry: HistoryEntry)] {
        var games = history
        for game in liveGames { games[game.id] = Self.entry(for: game, known: history[game.id]) }
        return games.filter { !$0.value.isVoid }.newestFirst.reversed().map { ($0.key, $0.value) }
    }

    private static func entry(for game: FinishedGame, known: HistoryEntry?) -> HistoryEntry {
        var entry = HistoryEntry(game)
        if let known, !known.isVoid {
            (entry.color, entry.moves, entry.ending, entry.accuracy) = (known.color, known.moves, known.ending, known.accuracy)
        }
        return entry
    }

    func ratingChange(of id: String) -> Int? { liveGames.first { $0.id == id }?.delta }

    /// `until`: yalnız bu maça kadar (dahil).
    private func replay(until: String? = nil) -> PlayerStats {
        var s = PlayerStats()
        let solos = logs.sorted { $0.key < $1.key }.compactMap(\.value.solo)
        let folds = logs.sorted { $0.key < $1.key }.compactMap(\.value.folded)
        for t in solos + folds {
            s.wins += t.wins; s.losses += t.losses; s.draws += t.draws
            s.winsByOpponent.merge(t.beaten, uniquingKeysWith: +)
            s.bestStreak = max(s.bestStreak, t.bestStreak)
        }
        // Ayrı ayrı kazanılmış puanlar toplanmaz: ikisi de aynı oyuncunun tahminidir, maç sayısıyla tartılır.
        let weights = solos.map { $0.games > 0 ? $0.games : $0.rating == 800 ? 0 : 1 }
        let weight = weights.reduce(0, +)
        var rating = weight == 0 ? 800 : Int((Double(zip(solos, weights).reduce(0) { $0 + $1.0.rating * $1.1 }) / Double(weight)).rounded())
        rating += folds.reduce(0) { $0 + $1.rating }
        func shown(_ value: Int) -> Int { max(PlayerStats.minimumRating, value) }
        if let latest = (solos + folds).max(by: { $0.at < $1.at }) {
            s.streak = latest.streak
            if !latest.history.isEmpty { s.ratingHistory = latest.history }
            if s.ratingHistory.last != shown(rating) { s.ratingHistory.append(shown(rating)) }
        }
        for game in liveGames {
            var one = Totals()
            one.add(game)
            s.wins += one.wins; s.losses += one.losses; s.draws += one.draws
            s.winsByOpponent.merge(one.beaten, uniquingKeysWith: +)
            s.streak = game.points == 2 ? s.streak + 1 : 0
            s.bestStreak = max(s.bestStreak, s.streak)
            if let delta = game.delta {
                rating += delta
                s.ratingHistory.append(shown(rating))
            }
            if game.id == until { break }
        }
        s.rating = shown(rating)
        if s.ratingHistory.count > 500 { s.ratingHistory.removeFirst(s.ratingHistory.count - 500) }
        return s
    }

    /// Yerel takvimde `today` günü geçerli olan istatistikler.
    func stats(today: Int) -> PlayerStats {
        var s = replay()
        s.solvedPuzzles = solved
        // Saat dilimi değişince son gün yarın olabilir; bugüne dek başlayan son seri geçerlidir.
        if let run = days.last(where: { $0[0] <= today }) {
            s.lastPuzzleDay = run[1]
            s.puzzleStreak = run[1] >= today - 1 ? run[1] - run[0] + 1 : 0
        }
        return s
    }

    // MARK: Yazma

    /// Biten maçı işler ve puan değişimini döndürür. Aynı maç ikinci kez sayılmaz.
    /// `isAssisted`: yardımla oynanan maç puan kazandırmaz ama kaybettirebilir.
    /// `match`: geçmişte gösterilecek ayrıntılar.
    mutating func record(id: String, score: Double, against opponent: Opponent, rated: Bool = true, isAssisted: Bool = false,
                         match: Match? = nil, device: String, now: Date) -> Int? {
        guard !contains(id) else { return ratingChange(of: id) }
        var stats = replay()
        let change = stats.record(score: score, against: opponent, rated: rated)
        let delta = isAssisted ? change.map { min(0, $0) } : change
        // Saatler uyuşmasa da yeni maç en sona yazılır.
        let latest = logs.values.flatMap { log in log.games.map(\.at) + [log.solo?.at, log.folded?.at].compactMap { $0 } }.max() ?? 0
        let past = (history[id]?.at ?? 0) + 1
        let game = FinishedGame(id: id, at: max(milliseconds(now), latest + 1, past), opponent: opponent, score: score, delta: delta)
        logs[device, default: DeviceLog()].games.append(game)
        logs[device]!.version += 1
        var entry = HistoryEntry(game)
        if let match { entry.describe(match) }
        history[id] = entry
        limitHistory()
        fold(device)
        return delta
    }

    /// Bu cihazın yazdığı bir bitiş hiç yaşanmamış sayılır (oyun, sonucu taşımayan haliyle sürdürülünce).
    mutating func retract(_ id: String, device: String) {
        guard logs[device]?.games.contains(where: { $0.id == id }) == true else { return }
        let at = logs[device]!.games.first { $0.id == id }!.at
        logs[device]!.games.removeAll { $0.id == id }
        logs[device]!.version += 1
        if let entry = history[id] { history[id] = HistoryEntry(voiding: entry, at: at) }
    }

    /// Oyuncunun o maçtaki isabeti; maç geçmişte yoksa ya da isabeti yazılmışsa bir şey yapmaz.
    @discardableResult mutating func note(accuracy: Int, of id: String) -> Bool {
        guard let entry = history[id], !entry.isVoid, entry.accuracy == nil else { return false }
        history[id]!.accuracy = accuracy
        return true
    }

    /// Maçlar katlanınca ya da başka cihazın bölümü yenilenince tek tek görünmez olur; öncesinde geçmişe geçerler.
    private mutating func archive() {
        for game in liveGames where history[game.id]?.isVoid ?? true {
            var entry = HistoryEntry(game)
            if let void = history[game.id] { entry.at = max(entry.at, void.at + 1) }
            history[game.id] = entry
        }
        limitHistory()
    }

    private mutating func limitHistory() { history = history.newest(HistoryEntry.limit) }

    /// En eski kendi maçlarını toplamlara katar; yük böylece sınırlı kalır.
    private mutating func fold(_ device: String) {
        guard let log = logs[device], log.games.count >= DeviceLog.keep * 2 else { return }
        archive()
        let old = log.games.prefix(DeviceLog.keep)
        let view = replay(until: old.last!.id)
        var next = log, totals = log.folded ?? Totals()
        for game in old { totals.add(game) }
        totals.streak = view.streak
        totals.bestStreak = max(totals.bestStreak, view.bestStreak)
        totals.history = Self.trimmed(view.ratingHistory)
        totals.at = old.last!.at
        next.folded = totals
        next.games.removeFirst(old.count)
        next.foldedIDs = Array((log.foldedIDs + old.map(\.id)).suffix(100))
        next.version += 1
        logs[device] = next
    }

    mutating func recordPuzzle(_ id: Int) {
        if !solved.contains(id) { solved = (solved + [id]).sorted() }
    }

    mutating func recordDaily(day: Int) { days = Self.union(days + [[day, day]]) }

    /// Maçı sayılmış işaretler; toplamlara dokunmaz.
    mutating func markCounted(_ id: String, device: String) {
        logs[device, default: DeviceLog()].foldedIDs.append(id)
        logs[device]!.version += 1
    }

    /// `counted`: masadaki maç sayıldıysa kimliği; sıfırlamadan sonra yeniden sayılmaz.
    mutating func clear(counted: String?, device: String, now: Date) {
        let version = max(0, logs[device]?.version ?? 0) + 1
        logs = [device: DeviceLog(version: version, foldedIDs: counted.map { [$0] } ?? [])]
        reset = Reset(count: reset.count + 1, at: milliseconds(now), id: Base32.random(4))
        solved = []
        days = []
        history = [:]
    }

    /// Senkron ilk açılırken: o ana dek tek başına kazanılanlar cihazın tabanına yazılır.
    mutating func share(device: String, now: Date) {
        guard logs.keys.allSatisfy({ $0 == device }), let log = logs[device] else { return }
        let stats = replay()
        guard stats != PlayerStats() else { return }
        archive()
        var totals = Self.totals(of: stats, at: max(milliseconds(now), log.games.last?.at ?? 0))
        totals.history = Self.trimmed(totals.history)
        logs[device] = DeviceLog(version: max(0, log.version) + 1, solo: totals,
                                 foldedIDs: Array((log.foldedIDs + log.games.map(\.id)).suffix(100)))
    }

    // MARK: Birleştirme

    /// Diğer defteri katar. Bu cihazın bölümü dışarıda daha yeniyse (kayıt yedekten dönmüş ya da kopyalanmış)
    /// cihaz yeni bir kimlik alır; eski bölüm olduğu gibi yaşar.
    mutating func merge(_ other: SyncLedger, device: inout String) {
        if other.reset < reset { return }
        if reset < other.reset {
            // Sıfırlamadan sonra burada biten maçlar korunur; öncekiler yalnız "sayıldı" diye anılır.
            let mine = logs[device], known = history
            self = other
            defer { archive() }
            guard let mine else { return }
            let unseen = mine.games.filter { !other.contains($0.id) }
            var log = logs[device] ?? DeviceLog()
            log.version = max(log.version, mine.version) + 1
            log.games += unseen.filter { $0.at > other.reset.at }
            log.foldedIDs = Array((mine.foldedIDs + unseen.filter { $0.at <= other.reset.at }.map(\.id)).suffix(100))
            logs[device] = log
            for game in log.games where history[game.id] == nil { history[game.id] = known[game.id] }
            return
        }
        archive()
        defer { archive() }
        history.merge(other.history) { $0.merged(with: $1) }
        if let mine = logs[device], mine.version < 0, other.logs[device] == nil, !other.logs.isEmpty {
            logs[device]!.solo = nil
            logs[device]!.version = 1
        }
        for (owner, theirs) in other.logs {
            guard let mine = logs[owner] else {
                logs[owner] = theirs
                if owner == device { device = Base32.random(10) }
                continue
            }
            guard owner == device else {
                if theirs.version > mine.version { logs[owner] = theirs }
                continue
            }
            guard theirs != mine, theirs.version >= mine.version else { continue }
            logs[owner] = theirs
            let extra = mine.games.filter { !other.contains($0.id) }
            device = Base32.random(10)
            if !extra.isEmpty { logs[device] = DeviceLog(version: 1, games: extra) }
        }
        solved = Set(solved).union(other.solved).sorted()
        days = Self.union(days + other.days)
        dropDuplicates(of: device)
    }

    private mutating func dropDuplicates(of device: String) {
        guard let log = logs[device] else { return }
        let earlier = Set(logs.filter { $0.key < device }.values.flatMap { $0.games.map(\.id) })
        let games = log.games.filter { !earlier.contains($0.id) && !isFolded($0.id, except: device) }
        guard games.count < log.games.count else { return }
        logs[device]!.games = games
        logs[device]!.version += 1
    }

    private static func union(_ runs: [[Int]]) -> [[Int]] {
        var merged: [[Int]] = []
        for run in runs.filter({ $0.count == 2 && $0[0] <= $0[1] }).sorted(by: { ($0[0], $0[1]) < ($1[0], $1[1]) }) {
            if let last = merged.last, run[0] <= last[1] + 1 {
                merged[merged.count - 1][1] = max(last[1], run[1])
            } else {
                merged.append(run)
            }
        }
        return Array(merged.suffix(40))
    }

    private enum CodingKeys: String, CodingKey { case logs = "g", reset = "r", solved = "p", days = "d", history = "h" }
}
