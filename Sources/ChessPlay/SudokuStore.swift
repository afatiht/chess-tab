import SudokuCore
#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import Observation

/// Panelde açık duran oyun
public enum GameKind: String, Codable, Sendable, CaseIterable { case chess, sudoku }

extension SudokuLevel {
    /// Düzey rozetinin renkleri
    public var colors: [String] {
        [["6FA66B", "2F6A3A"], ["D9A441", "8C5A1F"], ["C96A4A", "7A2A1F"], ["7A6AB8", "2E2560"]][rawValue]
    }
}

/// Sudokunun simge renkleri
public enum SudokuBadge {
    public static let colors = ["4E8F8A", "1F4F52"]
}

/// Çözülen sudokuların özeti. Dizilerde sıra `SudokuLevel` sırasıdır.
public struct SudokuStats: Codable, Sendable, Equatable {
    public var solved = [0, 0, 0, 0]
    /// En kısa çözüm, saniye; henüz yoksa 0
    public var best = [0, 0, 0, 0]
    /// Çözümlerin toplam süresi, saniye
    public var total = [0, 0, 0, 0]
    /// Günün sudokusunun çözüldüğü gün aralıkları [ilk, son], artan sırada
    public var days: [[Int]] = []
    /// Hatasız ve ipuçsuz çözülenler
    public var flawless = 0

    public init() {}

    /// Eksik ya da bozuk alan varsayılana düşer; gerisi korunur.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func four(_ key: CodingKeys) -> [Int] {
            let values = ((try? c.decodeIfPresent([Int].self, forKey: key)) ?? []).map { max(0, $0) }
            return Array((values + [0, 0, 0, 0]).prefix(4))
        }
        solved = four(.solved); best = four(.best); total = four(.total)
        days = Self.union((try? c.decodeIfPresent([[Int]].self, forKey: .days)) ?? [])
        flawless = max(0, (try? c.decodeIfPresent(Int.self, forKey: .flawless)) ?? 0)
    }

    public var solvedCount: Int { solved.reduce(0, +) }

    /// Düzeydeki ortalama çözüm süresi, saniye
    public func average(_ level: SudokuLevel) -> Int? {
        solved[level.rawValue] > 0 ? total[level.rawValue] / solved[level.rawValue] : nil
    }

    mutating func record(_ level: SudokuLevel, seconds: Int, isFlawless: Bool, day: Int?) {
        let i = level.rawValue
        solved[i] += 1
        total[i] += seconds
        best[i] = best[i] == 0 ? seconds : min(best[i], seconds)
        if isFlawless { flawless += 1 }
        if let day { days = Self.union(days + [[day, day]]) }
    }

    /// Bitişik günleri tek aralıkta toplar.
    static func union(_ runs: [[Int]]) -> [[Int]] {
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
}

/// sudoku.json: açık bulmaca ve istatistik. Satranç kaydından ayrıdır; eski sürümler bu dosyayı görmez.
struct SudokuRecord: Codable, Sendable {
    static let currentVersion = 1
    var version = SudokuRecord.currentVersion
    /// Verilen rakamlar (81 hane); açık bulmaca yoksa nil
    var puzzle: String?
    var level = 0
    var day: Int?
    var entries = ""
    var notes: [Int] = []
    var elapsed = 0.0
    var mistakes = 0
    var hints = 0
    /// Çözüm istatistiğe işlendi.
    var counted = false
    var stats = SudokuStats()

    init() {}

    /// Bölümler birbirinden bağımsız okunur: bozuk bulmaca istatistiği götürmez.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 0
        puzzle = try? c.decodeIfPresent(String.self, forKey: .puzzle)
        level = (try? c.decode(Int.self, forKey: .level)) ?? 0
        day = try? c.decodeIfPresent(Int.self, forKey: .day)
        entries = (try? c.decode(String.self, forKey: .entries)) ?? ""
        notes = (try? c.decode([Int].self, forKey: .notes)) ?? []
        elapsed = max(0, (try? c.decode(Double.self, forKey: .elapsed)) ?? 0)
        mistakes = max(0, (try? c.decode(Int.self, forKey: .mistakes)) ?? 0)
        hints = max(0, (try? c.decode(Int.self, forKey: .hints)) ?? 0)
        counted = (try? c.decode(Bool.self, forKey: .counted)) ?? false
        stats = (try? c.decode(SudokuStats.self, forKey: .stats)) ?? SudokuStats()
    }
}

/// sudoku.json ve eşi. Yazmalar arka planda, istek sırasıyla ve atomiktir.
final class SudokuFile: Sendable {
    let url: URL
    /// Son kaydın eşi: yarım kalan ya da bozulan ana dosyanın yerine geçer.
    let backupURL: URL
    private let directory: URL
    private let queue = SaveQueue()

    init(directory: URL) {
        self.directory = directory
        url = directory.appendingPathComponent("sudoku.json")
        backupURL = directory.appendingPathComponent("sudoku.backup.json")
    }

    /// Daha yeni bir sürümün dosyası kenara ayrılır; üstüne yazılınca kaybolmasın.
    func load() -> SudokuRecord? {
        for file in [url, backupURL] {
            guard let data = Disk.read(file), let record = try? JSONDecoder().decode(SudokuRecord.self, from: data) else { continue }
            if record.version > SudokuRecord.currentVersion {
                Disk.copy(file, to: directory.appendingPathComponent("sudoku.surum\(record.version).json"))
                continue
            }
            return record
        }
        return nil
    }

    func save(_ record: SudokuRecord, completion: @escaping @Sendable (Error?) -> Void) {
        queue.async { [self] in
            do {
                let data = try JSONEncoder().encode(record)
                try Disk.write(data, to: url)
                try? Disk.write(data, to: backupURL)
                completion(nil)
            } catch {
                completion(error)
            }
        }
    }

    func flush() { queue.flush() }
}

/// Sudokunun akışı: açık bulmaca, notlar, süre, ipucu ve istatistik. Görünümler okur, yalnız niyetlerle değişir.
@MainActor @Observable public final class SudokuStore {
    // MARK: Durum (görünümler okur)
    public private(set) var puzzle: SudokuPuzzle?
    /// Tablonun şimdiki hali, verilenler dahil; boş kutu 0
    public private(set) var entries = [Int](repeating: 0, count: 81)
    /// Kutulara alınan notlar: rakamın biti açıksa not alınmış
    public private(set) var notes = [UInt16](repeating: 0, count: 81)
    public private(set) var selected: Int?
    /// Açıkken girilen rakam kutuya not olarak düşer.
    public var isNoting = false
    public private(set) var mistakes = 0
    public private(set) var hintCount = 0
    public private(set) var hint: SudokuHint?
    /// Günün sudokusu olarak başladıysa o gün (1970'ten beri)
    public private(set) var day: Int?
    public private(set) var stats = SudokuStats()
    public private(set) var lastEvent: (id: Int, event: GameEvent)?
    /// Kayıtla ilgili, oyuncunun bilmesi gereken bir sorun; yoksa nil
    public private(set) var storageNotice: String?

    // MARK: Türetilenler
    public var isSolved: Bool { puzzle.map { $0.solution == entries } ?? false }
    public var isFull: Bool { puzzle != nil && !entries.contains(0) }
    public var canUndo: Bool { !undoStack.isEmpty && !isSolved }
    /// Süre işliyor mu
    public var isRunning: Bool { resumedAt != nil }
    /// Yeni bulmaca başlatılırsa kaybolacak bir emek var mı
    public var hasProgress: Bool { puzzle.map { !isSolved && $0.givens != entries } ?? false }
    public var emptyCount: Int { entries.filter { $0 == 0 }.count }

    public func isGiven(_ cell: Int) -> Bool { puzzle?.givens[cell] != 0 }

    /// Denetim açıkken çözüme uymayan, kapalıyken aynı satır, sütun ya da kutuda yinelenen rakam
    public func isWrong(_ cell: Int) -> Bool {
        guard let puzzle, entries[cell] != 0, puzzle.givens[cell] == 0 else { return false }
        if settings.sudokuChecksOn { return entries[cell] != puzzle.solution[cell] }
        return SudokuPuzzle.peers(of: cell).contains { entries[$0] == entries[cell] }
    }

    /// Tabloya daha kaç tane girecek
    public func remaining(_ digit: Int) -> Int { 9 - entries.filter { $0 == digit }.count }

    /// Geçen süre, saniye. Oyuncu iki dakika dokunmazsa saat bekler.
    public var elapsed: Int { Int(elapsedBase + stretch) }
    /// Saatin kendiliğinden duracağı ana kalan süre, saniye
    public var idleLeft: Double { resumedAt.map { max(0, Self.idleLimit - now().timeIntervalSince($0)) } ?? 0 }

    public var title: String { day == nil ? "Sudoku" : "Günün sudokusu" }

    public var status: String {
        guard puzzle != nil else { return "Bir bulmaca seç." }
        if isSolved { return "Çözüldü · \(Self.clock(elapsed))" }
        if isFull { return "Bir yerde hata var; rakamları gözden geçir." }
        return "\(emptyCount) kutu kaldı"
    }

    public var dailyLevel: SudokuLevel { SudokuGenerator.dailyLevel(day: today) }
    public var isDailySolved: Bool { stats.days.contains { $0[0] <= today && today <= $0[1] } }
    /// Bugünkü bulmaca masada mı
    public var isDailyOpen: Bool { day == today && puzzle != nil }
    /// Bugün geçerli olan seri
    public var dailyStreak: Int {
        guard let run = stats.days.last(where: { $0[0] <= today }), run[1] >= today - 1 else { return 0 }
        return run[1] - run[0] + 1
    }

    // MARK: Ekran metinleri (Mac ve web aynı sözleri gösterir)

    /// Başlığın altındaki satır
    public var detail: String { puzzle.map { "\($0.level.name) · \(status)" } ?? status }

    /// Seçili kutuda silinecek bir rakam ya da not var mı
    public var canErase: Bool {
        guard let cell = selected, !isGiven(cell) else { return false }
        return entries[cell] != 0 || notes[cell] != 0
    }

    /// Çözüm kartındaki not
    public var solvedNote: String {
        guard let level = puzzle?.level else { return "" }
        var parts = [day == nil ? "\(level.name) bulmaca tamam." : "Günün sudokusu tamam."]
        if day != nil, dailyStreak > 1 { parts.append("Serin \(dailyStreak) gün oldu.") }
        if stats.solved[level.rawValue] > 1, stats.best[level.rawValue] == elapsed { parts.append("Bu düzeydeki en iyi süren!") }
        if mistakes == 0, hintCount == 0 { parts.append("Hatasız ve ipuçsuz.") }
        return parts.joined(separator: " ")
    }

    /// Seçim ekranında düzeyin özeti
    public func record(_ level: SudokuLevel) -> String {
        let solved = stats.solved[level.rawValue]
        guard solved > 0, let average = stats.average(level) else { return "Henüz çözmedin" }
        return "\(solved) çözüm · en iyi \(Self.clock(stats.best[level.rawValue])) · ortalama \(Self.clock(average))"
    }

    /// Günün sudokusu kartının alt satırı
    public var dailyDetail: String {
        if isDailySolved { return "Bugünkünü çözdün, yarın yenisi gelecek." }
        if isDailyOpen { return "Yarım duruyor · \(dailyLevel.name)" }
        return "Bugün: \(dailyLevel.name) · herkese aynı bulmaca"
    }

    /// "12 çözüm · 3 kusursuz"; henüz çözüm yoksa nil
    public var summary: String? {
        guard stats.solvedCount > 0 else { return nil }
        return stats.flawless > 0 ? "\(stats.solvedCount) çözüm · \(stats.flawless) kusursuz" : "\(stats.solvedCount) çözüm"
    }

    /// Satranç tarafındaki giriş kartının alt satırı
    public var invitation: String {
        if hasProgress { return "Yarım kalan bulmacan duruyor" }
        if !isDailySolved { return "Günün sudokusu seni bekliyor" }
        return "Satranca ara ver, bir bulmaca çöz"
    }

    /// "4:05", bir saati geçince "1:04:05"
    public static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds), two = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return s >= 3600 ? "\(s / 3600):\(two(s / 60 % 60)):\(two(s % 60))" : "\(s / 60):\(two(s % 60))"
    }

    // MARK: Kurulum
    /// Olay başına bir kez çağrılır (ses).
    @ObservationIgnored public var onEvent: ((GameEvent) -> Void)?
    @ObservationIgnored public let settings: AppSettings
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let file: SudokuFile

    static let idleLimit = 120.0
    private var elapsedBase = 0.0
    /// Saatin son başladığı ya da oyuncunun son dokunduğu an; saat duruyorsa nil
    private var resumedAt: Date?
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var counted = false
    private var undoStack: [(entries: [Int], notes: [UInt16])] = []

    private var stretch: Double { resumedAt.map { min(max(0, now().timeIntervalSince($0)), Self.idleLimit) } ?? 0 }

    private var today: Int {
        let date = now()
        let seconds = date.timeIntervalSince1970 + Double(LocalTime.zone(at: date).secondsFromGMT(for: date))
        return Int((seconds / 86_400).rounded(.down))
    }

    /// `directory`: sudoku.json konumu (testte geçici klasör). Kayıtlı bulmacayı geri yükler.
    public convenience init(settings: AppSettings, directory: URL? = nil) {
        self.init(settings: settings, directory: directory, now: { Date() })
    }

    init(settings: AppSettings, directory: URL?, now: @escaping () -> Date) {
        self.settings = settings
        self.now = now
        file = SudokuFile(directory: directory ?? StateFile.defaultDirectory)
        restore()
    }

    // MARK: Bulmaca seçimi

    /// `seed` verilmezse rastgele bir bulmaca
    public func start(_ level: SudokuLevel, seed: UInt64? = nil) {
        begin(SudokuGenerator.make(level: level, seed: seed ?? .random(in: .min ... .max)), day: nil)
    }

    /// Bugünkü bulmaca masadaysa kaldığı yerden sürer.
    public func startDaily() {
        guard !isDailyOpen else { return }
        let wasSolved = isDailySolved
        begin(SudokuGenerator.daily(day: today), day: today)
        // Bugün çözülmüş olanı yeniden çözmek ikinci kez sayılmaz.
        counted = wasSolved
    }

    /// Süre ve hata sayısı kalır: baştan başlamak dereceyi düzeltmez.
    public func restart() {
        guard let puzzle, !isSolved else { return }
        touch()
        entries = puzzle.givens
        notes = Array(repeating: 0, count: 81)
        undoStack = []
        hint = nil
        save()
    }

    private func begin(_ puzzle: SudokuPuzzle, day: Int?) {
        self.puzzle = puzzle
        self.day = day
        entries = puzzle.givens
        notes = Array(repeating: 0, count: 81)
        selected = nil
        (mistakes, hintCount, hint, counted, undoStack) = (0, 0, nil, false, [])
        elapsedBase = 0
        resumedAt = isActive ? now() : nil
        emit(.started)
        save()
    }

    // MARK: Tablo

    public func select(_ cell: Int) {
        guard (0..<81).contains(cell), puzzle != nil else { return }
        touch()
        selected = cell
    }

    /// Ok tuşları: seçim tablonun kenarında durur.
    public func moveSelection(dx: Int, dy: Int) {
        guard puzzle != nil else { return }
        guard let cell = selected else { return select(40) }
        select(min(8, max(0, cell / 9 + dy)) * 9 + min(8, max(0, cell % 9 + dx)))
    }

    /// Seçili kutuya rakam yazar; aynı rakam ikinci kez yazılırsa silinir. Not kipinde notu açıp kapatır.
    public func enter(_ digit: Int) {
        guard let puzzle, !isSolved, let cell = selected, (1...9).contains(digit), puzzle.givens[cell] == 0 else { return }
        touch()
        let bit = UInt16(1) << UInt16(digit)
        if isNoting {
            guard entries[cell] == 0 else { return }
            remember()
            notes[cell] ^= bit
        } else if entries[cell] == digit {
            remember()
            entries[cell] = 0
        } else {
            remember()
            let isRight = digit == puzzle.solution[cell]
            place(digit, at: cell, clearsNotes: isRight || !settings.sudokuChecksOn)
            if !isRight, settings.sudokuChecksOn {
                mistakes += 1
                emit(.illegal)
            } else {
                emit(.move)
            }
        }
        hint = nil
        finishIfSolved()
        save()
    }

    /// Seçili kutudaki rakamı, yoksa notları siler.
    public func erase() {
        guard let puzzle, !isSolved, let cell = selected, puzzle.givens[cell] == 0, entries[cell] != 0 || notes[cell] != 0 else { return }
        touch()
        remember()
        if entries[cell] != 0 { entries[cell] = 0 } else { notes[cell] = 0 }
        hint = nil
        save()
    }

    public func undo() {
        guard canUndo, let last = undoStack.popLast() else { return }
        touch()
        (entries, notes) = last
        hint = nil
        emit(.undo)
        save()
    }

    /// İlk istekte sıradaki adımı gerekçesiyle gösterir; ipucu ekrandayken yinelenirse adımı uygular.
    public func requestHint() {
        guard let puzzle, !isSolved else { return }
        touch()
        if let hint {
            remember()
            if hint.kind == .fix { entries[hint.cell] = 0 } else { place(hint.digit, at: hint.cell, clearsNotes: true) }
            self.hint = nil
            emit(.move)
            finishIfSolved()
        } else if let next = puzzle.hint(for: entries) {
            hint = next
            selected = next.cell
            hintCount += 1
            emit(.hint)
        }
        save()
    }

    public func dismissHint() { hint = nil }

    private func place(_ digit: Int, at cell: Int, clearsNotes: Bool) {
        entries[cell] = digit
        notes[cell] = 0
        guard clearsNotes else { return }
        let bit = UInt16(1) << UInt16(digit)
        for peer in SudokuPuzzle.peers(of: cell) { notes[peer] &= ~bit }
    }

    private func remember() {
        undoStack.append((entries, notes))
        if undoStack.count > 300 { undoStack.removeFirst(undoStack.count - 300) }
    }

    private func finishIfSolved() {
        guard let puzzle, isSolved else { return }
        elapsedBase += stretch
        resumedAt = nil
        if !counted {
            counted = true
            stats.record(puzzle.level, seconds: Int(elapsedBase), isFlawless: mistakes == 0 && hintCount == 0, day: day)
        }
        emit(.puzzleSolved)
    }

    // MARK: Süre

    /// Sudoku ekranı görünürken süre işler; panel kapanınca ya da başka ekrana geçilince durur.
    public func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        if active {
            if puzzle != nil, !isSolved { resumedAt = now() }
        } else if resumedAt != nil {
            elapsedBase += stretch
            resumedAt = nil
            save()
        }
    }

    /// Oyuncu bir şey yaptı: bekleyen saat yeniden işlemeye başlar.
    private func touch() {
        guard isActive, puzzle != nil, !isSolved else { return }
        elapsedBase += stretch
        resumedAt = now()
    }

    private func emit(_ event: GameEvent) {
        lastEvent = ((lastEvent?.id ?? 0) + 1, event)
        onEvent?(event)
    }

    // MARK: Kalıcılık

    /// Bekleyen kaydı hemen diske yazar (uygulama kapanırken).
    public func saveNow() {
        save()
        file.flush()
    }

    public func dismissStorageNotice() { storageNotice = nil }

    private func save() {
        var record = SudokuRecord()
        if let puzzle {
            record.puzzle = puzzle.text
            record.level = puzzle.level.rawValue
            record.entries = String(decoding: entries.map { UInt8($0 + 48) }, as: UTF8.self)
            record.notes = notes.map(Int.init)
        }
        record.day = day
        record.elapsed = elapsedBase + stretch
        (record.mistakes, record.hints, record.counted, record.stats) = (mistakes, hintCount, counted, stats)
        file.save(record) { [weak self] error in
            Task { @MainActor [weak self] in
                self?.storageNotice = error.map { "Sudoku kaydedilemiyor: \($0.explanation)" }
            }
        }
    }

    private func restore() {
        guard let record = file.load() else { return }
        stats = record.stats
        guard let text = record.puzzle, let puzzle = SudokuPuzzle(text: text, level: SudokuLevel(rawValue: record.level) ?? .easy) else { return }
        self.puzzle = puzzle
        day = record.day
        // Verilen rakamlar kayıtta ne yazarsa yazsın yerinde kalır.
        let saved = record.entries.utf8.map { Int($0) - 48 }
        entries = (0..<81).map { cell in
            puzzle.givens[cell] != 0 ? puzzle.givens[cell] : saved.count == 81 && (1...9).contains(saved[cell]) ? saved[cell] : 0
        }
        notes = (0..<81).map { cell in
            entries[cell] == 0 && record.notes.count == 81 ? UInt16(truncatingIfNeeded: record.notes[cell]) & 0x3FE : 0
        }
        (elapsedBase, mistakes, hintCount) = (record.elapsed, record.mistakes, record.hints)
        counted = record.counted || isSolved
    }
}
