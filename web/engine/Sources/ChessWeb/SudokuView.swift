import ChessPlay
import SudokuCore

/// Sudoku masası ve bulmaca seçimi. Metinler Mac ekranlarındakiyle aynı yerden, `SudokuStore`dan gelir.
struct SudokuView: Encodable {
    struct Hint: Encodable {
        /// "place", "fix", "reveal"
        var kind: String
        var cell: Int
        /// Gerekçede adı geçen kutular
        var cells: [Int]
        /// `next`: İpucu'na yeniden basılınca ne olacağı
        var title, text, next: String
    }
    struct Daily: Encodable {
        var level: Int
        var detail: String
        var solved, open: Bool
        var streak: Int
    }

    /// Masada bulmaca var mı
    var open: Bool
    var title, detail, tip, invitation: String
    var level: Int
    /// 81 hane; boş kutu "0"
    var givens, entries: String
    /// Rakamın biti açıksa kutuda o not var
    var notes: [Int]
    /// Yanlış işaretlenen kutular
    var wrong: [Int]
    var selected: Int?
    var noting, solved, full, canUndo, canErase, hasProgress: Bool
    var mistakes, hints, empty: Int
    /// Görüntünün alındığı andaki süre, saniye. Sayfa üstüne en çok `idle` saniye sayar; sonra saat bekler.
    var elapsed: Int
    var idle: Double
    /// 1…9 rakamlarından tabloya daha kaçar tane girecek
    var remaining: [Int]
    var hint: Hint?
    /// Çözüm kartının notu
    var note: String
    var daily: Daily
    /// Düzeylerin özetleri, `SudokuLevel` sırasıyla
    var records: [String]
    var summary, notice: String?
}

@MainActor func makeSudokuView(_ store: SudokuStore) -> SudokuView {
    func digits(_ cells: [Int]) -> String { String(decoding: cells.map { UInt8($0 + 48) }, as: UTF8.self) }
    let tip: String
    if store.isSolved {
        tip = "Eline sağlık. Yeni bir bulmacaya ne dersin?"
    } else if store.isFull {
        tip = store.status
    } else if store.isNoting {
        tip = "Not kipi açık: rakamlar kutuya küçük not olarak düşer."
    } else {
        tip = "Kutuya dokun, rakamı seç. Not, rakamları kutuya küçük yazar."
    }
    let hint = store.hint.map { hint in
        let kind: String
        switch hint.kind {
        case .place: kind = "place"
        case .fix: kind = "fix"
        case .reveal: kind = "reveal"
        }
        return SudokuView.Hint(kind: kind, cell: hint.cell, cells: hint.cells, title: hint.title, text: hint.text,
                               next: hint.kind == .fix ? "İpucu’na yeniden basarsan yanlış rakamı silerim." : "İpucu’na yeniden basarsan rakamı yerleştiririm.")
    }
    return SudokuView(
        open: store.puzzle != nil, title: store.title, detail: store.detail, tip: tip, invitation: store.invitation,
        level: store.puzzle?.level.rawValue ?? 0,
        givens: digits(store.puzzle?.givens ?? []), entries: digits(store.puzzle == nil ? [] : store.entries),
        notes: store.notes.map(Int.init), wrong: (0..<81).filter(store.isWrong),
        selected: store.selected, noting: store.isNoting, solved: store.isSolved, full: store.isFull, canUndo: store.canUndo,
        canErase: store.canErase && !store.isSolved, hasProgress: store.hasProgress,
        mistakes: store.mistakes, hints: store.hintCount, empty: store.emptyCount,
        elapsed: store.elapsed, idle: store.idleLeft,
        remaining: (1...9).map { max(0, store.remaining($0)) },
        hint: hint, note: store.solvedNote,
        daily: .init(level: store.dailyLevel.rawValue, detail: store.dailyDetail, solved: store.isDailySolved, open: store.isDailyOpen && !store.isSolved,
                     streak: store.dailyStreak),
        records: SudokuLevel.allCases.map(store.record), summary: store.summary, notice: store.storageNotice)
}
