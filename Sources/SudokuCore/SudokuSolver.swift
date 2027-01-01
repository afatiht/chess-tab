/// Geri izlemeli çözücü: çözüm sayar (teklik denetimi) ve rastgele dolu tablo üretir.
enum SudokuSolver {
    /// Çözüm sayısı; `limit`e varınca durur. Çelişkili tabloda 0.
    static func count(_ cells: [Int], limit: Int) -> Int {
        guard var search = Search(cells, limit: limit) else { return 0 }
        search.run()
        return search.found
    }

    static func solve(_ cells: [Int]) -> [Int]? {
        guard var search = Search(cells, limit: 1) else { return nil }
        search.run()
        return search.first
    }

    /// Kurallara uyan, rastgele doldurulmuş bir tablo
    static func filled(using random: inout SeededGenerator) -> [Int] {
        var search = Search(Array(repeating: 0, count: 81), limit: 1)!
        search.random = random
        search.run()
        random = search.random!
        return search.first!
    }
}

private struct Search {
    var cells: [Int]
    /// Satır, sütun ve kutularda kullanılmış rakamlar
    var used = [UInt16](repeating: 0, count: 27)
    var found = 0
    var first: [Int]?
    let limit: Int
    var random: SeededGenerator?

    init?(_ cells: [Int], limit: Int) {
        self.cells = cells
        self.limit = limit
        for (cell, digit) in cells.enumerated() where digit != 0 {
            let bit = Grid.bit(digit)
            for unit in Grid.units(of: cell) {
                if used[unit] & bit != 0 { return nil }
                used[unit] |= bit
            }
        }
    }

    private func open(_ cell: Int) -> UInt16 {
        Grid.all & ~(used[Grid.row(cell)] | used[9 + Grid.column(cell)] | used[18 + Grid.box(cell)])
    }

    mutating func run() {
        // En az seçeneği olan kutu: arama ağacı dar kalır.
        var best = -1, bestMask: UInt16 = 0, bestCount = 10
        for cell in 0..<81 where cells[cell] == 0 {
            let mask = open(cell), count = mask.nonzeroBitCount
            if count < bestCount {
                (best, bestMask, bestCount) = (cell, mask, count)
                if count <= 1 { break }
            }
        }
        if best < 0 {
            found += 1
            if first == nil { first = cells }
            return
        }
        if bestCount == 0 { return }
        var digits = Grid.digits(in: bestMask)
        if random != nil { digits = random!.shuffled(digits) }
        let units = Grid.units(of: best)
        for digit in digits {
            let bit = Grid.bit(digit)
            cells[best] = digit
            for unit in units { used[unit] |= bit }
            run()
            for unit in units { used[unit] &= ~bit }
            cells[best] = 0
            if found >= limit { return }
        }
    }
}
