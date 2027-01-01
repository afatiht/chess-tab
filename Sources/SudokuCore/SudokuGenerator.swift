/// Tek çözümlü bulmaca üretir. Aynı tohum ve düzey her platformda aynı bulmacayı verir.
public enum SudokuGenerator {
    /// Düzeyin silme aşamaları (her aşamada izin verilen en zor teknik), en az ipucu sayısı ve gerektirmesi beklenen teknik
    private static func rules(for level: SudokuLevel) -> (phases: [SudokuTechnique], fewest: Int, needs: SudokuTechnique) {
        switch level {
        case .easy: return ([.nakedSingle], 38, .hiddenSingle)
        case .medium: return ([.nakedSingle], 30, .hiddenSingle)
        case .hard: return ([.nakedSingle, .locked], 0, .locked)
        case .expert: return ([.locked, .xWing], 0, .nakedPair)
        }
    }

    public static func make(level: SudokuLevel, seed: UInt64) -> SudokuPuzzle {
        var random = SeededGenerator(seed: seed ^ (UInt64(level.rawValue + 1) &* 0x9E37_79B9_7F4A_7C15))
        let rules = rules(for: level)
        var best: (puzzle: SudokuPuzzle, hardest: SudokuTechnique)?
        for _ in 0..<40 {
            let solution = SudokuSolver.filled(using: &random)
            var givens = solution
            // Önce kolay tekniklerle silinebilen her şey silinir; sonraki aşamada silinen her rakam daha zor bir tekniği zorunlu kılar.
            for (phase, limit) in rules.phases.enumerated() {
                dig(&givens, from: solution, limit: limit, fewest: rules.fewest, inPairs: phase == 0, random: &random)
            }
            let hardest = SudokuLogic.grade(givens, upTo: rules.phases.last!).hardest
            let puzzle = SudokuPuzzle(givens: givens, solution: solution, level: level)
            if hardest >= rules.needs { return puzzle }
            // İstenen tekniği gerektiren çıkmazsa en zoru verilir.
            if best.map({ hardest > $0.hardest }) ?? true { best = (puzzle, hardest) }
        }
        return best!.puzzle
    }

    /// Bulmaca `limit`e kadarki tekniklerle çözülebildiği sürece rakam siler. `inPairs`: silinenler merkeze göre simetriktir.
    /// Mantıkla çözülebilen tablonun çözümü tektir; ayrıca denetlemek gerekmez.
    private static func dig(_ cells: inout [Int], from solution: [Int], limit: SudokuTechnique, fewest: Int, inPairs: Bool, random: inout SeededGenerator) {
        var count = cells.filter { $0 != 0 }.count
        for cell in random.shuffled(Array(0...(inPairs ? 40 : 80))) where cells[cell] != 0 {
            let twin = inPairs ? 80 - cell : cell, removed = cell == twin ? 1 : 2
            guard count - removed >= fewest else { continue }
            cells[cell] = 0; cells[twin] = 0
            if SudokuLogic.grade(cells, upTo: limit).isSolved {
                count -= removed
            } else {
                cells[cell] = solution[cell]; cells[twin] = solution[twin]
            }
        }
    }

    // MARK: Günün sudokusu

    /// `day`: 1970'ten beri gün sayısı. Hafta kolay başlar, pazar günü en zoru gelir.
    public static func dailyLevel(day: Int) -> SudokuLevel {
        // 1 Ocak 1970 perşembeydi.
        let weekday = ((day + 3) % 7 + 7) % 7
        return [.easy, .easy, .medium, .medium, .hard, .hard, .expert][weekday]
    }

    /// Aynı gün herkese aynı bulmaca
    public static func daily(day: Int) -> SudokuPuzzle {
        make(level: dailyLevel(day: day), seed: UInt64(bitPattern: Int64(day)) &* 0xD1B5_4A32_D192_ED03 &+ 0x5D0C)
    }
}
