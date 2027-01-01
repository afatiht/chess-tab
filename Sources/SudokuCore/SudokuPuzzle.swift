/// Sudoku çekirdeğinin temel tipleri. Kutular soldan sağa, yukarıdan aşağıya 0...80 sayılır; 0 boş demektir.

public enum SudokuLevel: Int, CaseIterable, Codable, Sendable, Hashable {
    case easy = 0, medium, hard, expert

    public var name: String { ["Kolay", "Orta", "Zor", "Usta"][rawValue] }
    /// Çözmek için gerekenin kısa tarifi
    public var detail: String {
        ["Bol ipucu, tek bakışta bulunan rakamlar", "Daha az ipucu, yine de adım adım çözülür",
         "Adayları not almak gerekir", "Çiftler ve daha ince teknikler ister"][rawValue]
    }
}

public struct SudokuPuzzle: Sendable, Hashable {
    /// Verilen rakamlar; boş kutu 0
    public let givens: [Int]
    public let solution: [Int]
    public let level: SudokuLevel

    init(givens: [Int], solution: [Int], level: SudokuLevel) {
        self.givens = givens; self.solution = solution; self.level = level
    }

    /// Kayıttan geri yükler. Tek çözümü olmayan ya da bozuk bir tablo nil verir.
    public init?(text: String, level: SudokuLevel) {
        let cells = text.utf8.map { Int($0) - 48 }
        guard cells.count == 81, cells.allSatisfy({ (0...9).contains($0) }),
              SudokuSolver.count(cells, limit: 2) == 1, let solution = SudokuSolver.solve(cells) else { return nil }
        self.init(givens: cells, solution: solution, level: level)
    }

    /// 81 rakam; boş kutu "0"
    public var text: String { String(decoding: givens.map { UInt8($0 + 48) }, as: UTF8.self) }

    /// Kutuyla aynı satır, sütun ya da 3×3 kutudaki öbür 20 kutu
    public static func peers(of cell: Int) -> [Int] { Grid.peers[cell] }
}

/// Tablonun değişmeyen geometrisi
enum Grid {
    static func row(_ cell: Int) -> Int { cell / 9 }
    static func column(_ cell: Int) -> Int { cell % 9 }
    static func box(_ cell: Int) -> Int { cell / 27 * 3 + cell % 9 / 3 }

    /// 0...8 satırlar, 9...17 sütunlar, 18...26 kutular
    static let units: [[Int]] = (0..<9).map { r in (0..<9).map { r * 9 + $0 } }
        + (0..<9).map { c in (0..<9).map { $0 * 9 + c } }
        + (0..<9).map { b in (0..<9).map { (b / 3 * 3 + $0 / 3) * 9 + b % 3 * 3 + $0 % 3 } }

    /// Kutunun satırı, sütunu ve 3×3 kutusu (`units` dizinleri)
    static func units(of cell: Int) -> [Int] { [row(cell), 9 + column(cell), 18 + box(cell)] }

    /// Aynı satır, sütun ya da kutudaki öbür 20 kutu
    static let peers: [[Int]] = (0..<81).map { cell in
        var seen = Set<Int>()
        return units(of: cell).flatMap { units[$0] }.filter { $0 != cell && seen.insert($0).inserted }
    }

    static let all: UInt16 = 0x3FE
    static func bit(_ digit: Int) -> UInt16 { 1 << UInt16(digit) }
    static func digits(in mask: UInt16) -> [Int] { (1...9).filter { mask & bit($0) != 0 } }
}

/// Aynı tohumdan her platformda aynı diziyi üreten küçük üreteç (SplitMix64). Günün sudokusu Mac'te ve web'de aynı çıkar.
struct SeededGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func index(_ count: Int) -> Int { Int(next() % UInt64(count)) }
    mutating func shuffled<T>(_ items: [T]) -> [T] {
        var items = items
        for i in stride(from: items.count - 1, to: 0, by: -1) { items.swapAt(i, index(i + 1)) }
        return items
    }
}
