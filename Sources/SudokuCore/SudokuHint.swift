/// Sıradaki adımı gerekçesiyle söyleyen ipucu.
public struct SudokuHint: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// Kutuya girecek rakam mantıkla bulundu
        case place
        /// Önce silinmesi gereken yanlış bir rakam var
        case fix
        /// Bilinen teknikler yetmedi; rakam doğrudan söylenir
        case reveal
    }
    public let kind: Kind
    public let cell: Int
    public let digit: Int
    /// Gerekçede adı geçen kutular
    public let cells: [Int]
    public let title: String
    public let text: String
}

extension SudokuPuzzle {
    /// `entries`: tablonun şimdiki hali (verilenler dahil). Tablo bittiyse nil.
    public func hint(for entries: [Int]) -> SudokuHint? {
        if let wrong = (0..<81).first(where: { entries[$0] != 0 && entries[$0] != solution[$0] }) {
            return SudokuHint(kind: .fix, cell: wrong, digit: entries[wrong], cells: [], title: "Önce düzelt",
                              text: "İşaretli kutudaki \(entries[wrong]) yanlış yerde. Onu silince yol açılır.")
        }
        var logic = SudokuLogic(entries), eliminations: [SudokuStep] = []
        while let step = logic.next() {
            guard let cell = step.cell else {
                eliminations.append(step)
                logic.apply(step)
                continue
            }
            return Self.explain(step, at: cell, after: eliminations)
        }
        // En az seçeneği kalan kutu: söylenen rakam en çok işi görür.
        guard let cell = (0..<81).filter({ entries[$0] == 0 }).min(by: { logic.candidates[$0].nonzeroBitCount < logic.candidates[$1].nonzeroBitCount }) else { return nil }
        return SudokuHint(kind: .reveal, cell: cell, digit: solution[cell], cells: [], title: "İleri teknik",
                          text: "Burada bildiğim yollar tükeniyor. İşaretli kutunun rakamı \(solution[cell]).")
    }

    private static func explain(_ step: SudokuStep, at cell: Int, after eliminations: [SudokuStep]) -> SudokuHint {
        let digit = step.digit, bit = Grid.bit(digit)
        // Yalnız bu adımı mümkün kılan elemeler anlatılır.
        let scope = step.technique == .hiddenSingle ? Grid.units[step.units[0]] : [cell]
        let causes = eliminations.filter { elimination in
            elimination.removals.contains { removal in
                scope.contains(removal.cell) && (step.technique == .nakedSingle || removal.mask & bit != 0)
            }
        }.suffix(2)
        let reasons = causes.map(sentence).joined(separator: " ")
        var cells = causes.flatMap(\.pattern)
        let title: String, text: String
        if step.technique == .hiddenSingle {
            let unit = step.units[0]
            cells += Grid.units[unit]
            title = "Tek yer"
            text = reasons.isEmpty
                ? "\(capitalized(place(unit))) \(digit) rakamının girebileceği tek kutu burası."
                : "\(reasons) Böylece \(place(unit)) \(digit) rakamına tek kutu kalıyor."
        } else {
            title = "Tek aday"
            text = reasons.isEmpty
                ? "Bu kutunun satırında, sütununda ve kutusunda öbür sekiz rakam var; geriye yalnız \(digit) kalıyor."
                : "\(reasons) Böylece bu kutuya yalnız \(digit) kalıyor."
        }
        return SudokuHint(kind: .place, cell: cell, digit: digit, cells: cells.filter { $0 != cell }, title: title, text: text)
    }

    /// Eleme adımının bir cümlelik anlatımı
    private static func sentence(_ step: SudokuStep) -> String {
        let digits = Grid.digits(in: step.digits).map(String.init)
        let list = digits.count > 1 ? digits.dropLast().joined(separator: ", ") + " ve " + digits.last! : digits[0]
        switch step.technique {
        case .locked:
            return "\(capitalized(place(step.units[0]))) \(list) yalnız \(place(step.units[1])) durabiliyor; orada başka kutuya \(list) girmez."
        case .nakedPair, .nakedTriple:
            return "\(capitalized(place(step.units[0]))) \(digits.count == 2 ? "iki" : "üç") kutuya yalnız \(list) girebiliyor; öbür kutularda bu rakamlar olamaz."
        case .hiddenPair:
            return "\(capitalized(place(step.units[0]))) \(list) yalnız aynı iki kutuya girebiliyor; o kutularda başka rakam olamaz."
        default:
            return "\(list) rakamı \(name(step.units[0])) ile \(name(step.units[1])) üzerinde aynı iki hizaya sıkışmış (X kanadı); o hizaların öbür kutularına \(list) girmez."
        }
    }

    private static let boxes = ["sol üst", "üst orta", "sağ üst", "sol orta", "orta", "sağ orta", "sol alt", "alt orta", "sağ alt"]

    /// "3. satır", "5. sütun", "sol üst kutu"
    private static func name(_ unit: Int) -> String {
        unit < 9 ? "\(unit + 1). satır" : unit < 18 ? "\(unit - 8). sütun" : "\(boxes[unit - 18]) kutu"
    }
    /// "3. satırda", "5. sütunda", "sol üst kutuda"
    private static func place(_ unit: Int) -> String { name(unit) + "da" }

    private static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
}
