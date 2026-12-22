/// Satranç çekirdeğinin temel tipleri.

public enum PieceColor: Int, Codable, Sendable, CaseIterable, Hashable {
    case white = 0, black = 1
    public var opposite: PieceColor { self == .white ? .black : .white }
}

public enum PieceKind: Int, Codable, Sendable, CaseIterable, Hashable {
    case pawn = 0, knight, bishop, rook, queen, king

    /// SAN harfi (piyon için boş).
    public var letter: String { ["", "N", "B", "R", "Q", "K"][rawValue] }
    /// Piyon birimi cinsinden değer (şah 0).
    public var value: Int { [1, 3, 3, 5, 9, 0][rawValue] }
}

public struct Piece: Hashable, Codable, Sendable {
    public var color: PieceColor
    public var kind: PieceKind
    public init(_ color: PieceColor, _ kind: PieceKind) { self.color = color; self.kind = kind }

    public var fenCharacter: Character {
        let c = Array("pnbrqk")[kind.rawValue]
        return color == .white ? Character(c.uppercased()) : c
    }
    public init?(fenCharacter: Character) {
        guard fenCharacter.isASCII,
              let i = Array("pnbrqk").firstIndex(of: Character(fenCharacter.lowercased())) else { return nil }
        self.init(fenCharacter.isUppercase ? .white : .black, PieceKind(rawValue: i)!)
    }
}

/// a1 = 0, b1 = 1, … h8 = 63.
public struct Square: Hashable, Codable, Sendable, Comparable, CustomStringConvertible {
    public let index: Int
    public init(_ index: Int) { self.index = index }
    public init(file: Int, rank: Int) { index = rank * 8 + file }
    public init?(_ name: String) {
        let c = Array(name.utf8)
        guard c.count == 2, (97...104).contains(c[0]), (49...56).contains(c[1]) else { return nil }
        index = Int(c[1] - 49) * 8 + Int(c[0] - 97)
    }
    /// 0 = a … 7 = h
    public var file: Int { index & 7 }
    /// 0 = 1. yatay … 7 = 8. yatay
    public var rank: Int { index >> 3 }
    public var name: String { String(Array("abcdefgh")[file]) + String(rank + 1) }
    public var description: String { name }
    /// a1 koyudur.
    public var isLight: Bool { (file + rank) % 2 == 1 }
    public static func < (a: Square, b: Square) -> Bool { a.index < b.index }
    public static let all: [Square] = (0..<64).map(Square.init)
}

/// Rok, şahın iki karelik hamlesi olarak ifade edilir (e1g1).
public struct Move: Hashable, Codable, Sendable, CustomStringConvertible {
    public var from: Square
    public var to: Square
    public var promotion: PieceKind?
    public init(from: Square, to: Square, promotion: PieceKind? = nil) {
        self.from = from; self.to = to; self.promotion = promotion
    }
    /// "e2e4", "e7e8q"
    public init?(uci: String) {
        guard uci.utf8.count == 4 || uci.utf8.count == 5,
              let f = Square(String(uci.prefix(2))),
              let t = Square(String(uci.dropFirst(2).prefix(2))) else { return nil }
        var promo: PieceKind?
        if uci.utf8.count == 5 {
            guard let k = ["n": PieceKind.knight, "b": .bishop, "r": .rook, "q": .queen][String(uci.suffix(1))] else { return nil }
            promo = k
        }
        self.init(from: f, to: t, promotion: promo)
    }
    public var uci: String { from.name + to.name + (promotion?.letter.lowercased() ?? "") }
    public var description: String { uci }
}

public struct CastlingRights: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let whiteKing = CastlingRights(rawValue: 1)
    public static let whiteQueen = CastlingRights(rawValue: 2)
    public static let blackKing = CastlingRights(rawValue: 4)
    public static let blackQueen = CastlingRights(rawValue: 8)
    public static let all: CastlingRights = [.whiteKing, .whiteQueen, .blackKing, .blackQueen]
}
