/// İnsanın kullandığı tekniklerle çözen çözücü. Bulmacanın zorluğunu ölçer ve ipuçlarının gerekçesini verir.

public enum SudokuTechnique: Int, Sendable, Comparable, CaseIterable {
    /// Bir satır, sütun ya da kutuda rakamın girebileceği tek kutu
    case hiddenSingle
    /// Kutuya girebilecek tek rakam
    case nakedSingle
    /// Bir kutudaki adaylar tek çizgide (ya da çizgidekiler tek kutuda)
    case locked
    case nakedPair, hiddenPair
    case nakedTriple, xWing

    public static func < (a: SudokuTechnique, b: SudokuTechnique) -> Bool { a.rawValue < b.rawValue }
}

/// Çözümde tek adım: ya bir rakam yerleşir ya da adaylar elenir.
struct SudokuStep {
    var technique: SudokuTechnique
    /// Yerleşen rakamın kutusu; eleme adımında nil
    var cell: Int?
    /// Adımın rakamları
    var digits: UInt16
    /// Deseni oluşturan kutular
    var pattern: [Int] = []
    /// Desenin bulunduğu ve elemenin yapıldığı birimler (`Grid.units` dizinleri)
    var units: [Int] = []
    var removals: [(cell: Int, mask: UInt16)] = []

    var digit: Int { Grid.digits(in: digits)[0] }
}

struct SudokuLogic {
    private(set) var cells: [Int]
    /// Boş kutulara girebilecek rakamlar
    private(set) var candidates: [UInt16]

    init(_ cells: [Int]) {
        self.cells = cells
        candidates = Array(repeating: 0, count: 81)
        for cell in 0..<81 where cells[cell] == 0 {
            var mask = Grid.all
            for peer in Grid.peers[cell] where cells[peer] != 0 { mask &= ~Grid.bit(cells[peer]) }
            candidates[cell] = mask
        }
    }

    var isSolved: Bool { !cells.contains(0) }

    mutating func apply(_ step: SudokuStep) {
        if let cell = step.cell {
            let digit = step.digit
            cells[cell] = digit
            candidates[cell] = 0
            for peer in Grid.peers[cell] { candidates[peer] &= ~Grid.bit(digit) }
        }
        for removal in step.removals { candidates[removal.cell] &= ~removal.mask }
    }

    /// Sıradaki en kolay adım; `limit`ten zor tekniğe bakılmaz.
    func next(upTo limit: SudokuTechnique = .xWing) -> SudokuStep? {
        if let step = hiddenSingle() { return step }
        if limit >= .nakedSingle, let step = nakedSingle() { return step }
        if limit >= .locked, let step = locked() { return step }
        if limit >= .nakedPair, let step = nakedSubset(size: 2) { return step }
        if limit >= .hiddenPair, let step = hiddenPair() { return step }
        if limit >= .nakedTriple, let step = nakedSubset(size: 3) { return step }
        if limit >= .xWing, let step = xWing() { return step }
        return nil
    }

    /// Tabloyu `limit`e kadarki tekniklerle çözer; gereken en zor tekniği döndürür.
    static func grade(_ cells: [Int], upTo limit: SudokuTechnique = .xWing) -> (isSolved: Bool, hardest: SudokuTechnique) {
        var logic = SudokuLogic(cells), hardest = SudokuTechnique.hiddenSingle
        while !logic.isSolved {
            guard let step = logic.next(upTo: limit) else { return (false, hardest) }
            hardest = max(hardest, step.technique)
            logic.apply(step)
        }
        return (true, hardest)
    }

    // MARK: Teknikler

    private func spots(of digit: Int, in unit: Int) -> [Int] {
        let bit = Grid.bit(digit)
        return Grid.units[unit].filter { candidates[$0] & bit != 0 }
    }

    /// Kutular önce: göz en kolay onları tarar.
    private static let singleOrder = Array(18..<27) + Array(0..<18)

    private func hiddenSingle() -> SudokuStep? {
        for unit in Self.singleOrder {
            // Birimde tam bir kutuda geçen rakamlar
            var once: UInt16 = 0, twice: UInt16 = 0
            for cell in Grid.units[unit] {
                twice |= once & candidates[cell]
                once |= candidates[cell]
            }
            let single = once & ~twice
            guard single != 0 else { continue }
            let bit = Grid.bit(single.trailingZeroBitCount)
            if let cell = Grid.units[unit].first(where: { candidates[$0] & bit != 0 }) {
                return SudokuStep(technique: .hiddenSingle, cell: cell, digits: bit, units: [unit])
            }
        }
        return nil
    }

    private func nakedSingle() -> SudokuStep? {
        for cell in 0..<81 where candidates[cell].nonzeroBitCount == 1 {
            return SudokuStep(technique: .nakedSingle, cell: cell, digits: candidates[cell])
        }
        return nil
    }

    /// `cells` dışında, `unit` içindeki kutulardan `mask` rakamlarını eler.
    private func removals(of mask: UInt16, in unit: Int, except cells: [Int]) -> [(cell: Int, mask: UInt16)] {
        Grid.units[unit].compactMap { cell in
            let hit = candidates[cell] & mask
            return hit != 0 && !cells.contains(cell) ? (cell, hit) : nil
        }
    }

    private func locked() -> SudokuStep? {
        for digit in 1...9 {
            let bit = Grid.bit(digit)
            // Kutudaki adaylar tek satır ya da sütunda: çizginin geri kalanından elenir.
            for box in 18..<27 {
                let spots = spots(of: digit, in: box)
                guard spots.count >= 2 else { continue }
                for line in [Grid.row(spots[0]), 9 + Grid.column(spots[0])] where spots.allSatisfy({ Grid.units(of: $0).contains(line) }) {
                    let removals = self.removals(of: bit, in: line, except: spots)
                    if !removals.isEmpty {
                        return SudokuStep(technique: .locked, digits: bit, pattern: spots, units: [box, line], removals: removals)
                    }
                }
            }
            // Çizgideki adaylar tek kutuda: kutunun geri kalanından elenir.
            for line in 0..<18 {
                let spots = spots(of: digit, in: line)
                guard spots.count >= 2 else { continue }
                let box = 18 + Grid.box(spots[0])
                guard spots.allSatisfy({ 18 + Grid.box($0) == box }) else { continue }
                let removals = self.removals(of: bit, in: box, except: spots)
                if !removals.isEmpty {
                    return SudokuStep(technique: .locked, digits: bit, pattern: spots, units: [line, box], removals: removals)
                }
            }
        }
        return nil
    }

    /// Aynı birimde `size` kutu yalnız `size` rakam alabiliyor: o rakamlar birimin geri kalanından elenir.
    private func nakedSubset(size: Int) -> SudokuStep? {
        for unit in 0..<27 {
            let open = Grid.units[unit].filter { (2...size).contains(candidates[$0].nonzeroBitCount) }
            guard open.count >= size else { continue }
            for a in 0..<open.count {
                for b in (a + 1)..<open.count {
                    if size == 2 {
                        if let step = subset([open[a], open[b]], in: unit) { return step }
                    } else {
                        for c in (b + 1)..<open.count {
                            if let step = subset([open[a], open[b], open[c]], in: unit) { return step }
                        }
                    }
                }
            }
        }
        return nil
    }

    private func subset(_ cells: [Int], in unit: Int) -> SudokuStep? {
        let mask = cells.reduce(UInt16(0)) { $0 | candidates[$1] }
        guard mask.nonzeroBitCount == cells.count else { return nil }
        let removals = self.removals(of: mask, in: unit, except: cells)
        guard !removals.isEmpty else { return nil }
        return SudokuStep(technique: cells.count == 2 ? .nakedPair : .nakedTriple, digits: mask, pattern: cells, units: [unit], removals: removals)
    }

    /// Bir birimde iki rakam yalnız aynı iki kutuya girebiliyor: o kutulardaki öbür adaylar elenir.
    private func hiddenPair() -> SudokuStep? {
        for unit in 0..<27 {
            let spots: [[Int]] = (0...9).map { $0 == 0 ? [] : self.spots(of: $0, in: unit) }
            for a in 1...8 where spots[a].count == 2 {
                for b in (a + 1)...9 where spots[b] == spots[a] {
                    let pair = Grid.bit(a) | Grid.bit(b)
                    let removals = spots[a].compactMap { cell -> (cell: Int, mask: UInt16)? in
                        let extra = candidates[cell] & ~pair
                        return extra != 0 ? (cell, extra) : nil
                    }
                    if !removals.isEmpty {
                        return SudokuStep(technique: .hiddenPair, digits: pair, pattern: spots[a], units: [unit], removals: removals)
                    }
                }
            }
        }
        return nil
    }

    /// Rakam iki satırda aynı iki sütuna sıkışmış: o sütunların öbür satırlarından elenir (sütunlar için de aynısı).
    private func xWing() -> SudokuStep? {
        for digit in 1...9 {
            let bit = Grid.bit(digit)
            for (lines, crossing) in [(0..<9, 9), (9..<18, 0)] {
                let spots = lines.map { self.spots(of: digit, in: $0) }
                for a in 0..<8 where spots[a].count == 2 {
                    for b in (a + 1)..<9 where spots[b].count == 2 {
                        // Karşı yöndeki iki çizgi aynı olmalı.
                        let cross = { (cell: Int) in crossing == 9 ? Grid.column(cell) : Grid.row(cell) }
                        guard spots[a].map(cross) == spots[b].map(cross) else { continue }
                        let corners = spots[a] + spots[b]
                        let across = spots[a].map { crossing + cross($0) }
                        let removals = across.flatMap { self.removals(of: bit, in: $0, except: corners) }
                        if !removals.isEmpty {
                            return SudokuStep(technique: .xWing, digits: bit, pattern: corners,
                                              units: [lines.lowerBound + a, lines.lowerBound + b] + across, removals: removals)
                        }
                    }
                }
            }
        }
        return nil
    }
}
