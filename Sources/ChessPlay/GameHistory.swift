import ChessCore
#if os(WASI)
import FoundationEssentials
#else
import Foundation
#endif

/// Defterin "geçmiş oyunlar" bölümünde bir maç. Yalnız gösterilir: puan ve toplamlar `DeviceLog`dan gelir,
/// bu yüzden bu bölümü tanımayan eski sürümler defteri bozmaz.
struct HistoryEntry: Codable, Sendable, Equatable {
    /// Maçın nasıl bittiği (`GameResult`ın galipsiz hali)
    enum Ending: String, Sendable { case checkmate = "m", resignation = "t", stalemate = "p", repetition = "k", fiftyMoves = "e", insufficientMaterial = "y", agreement = "a" }

    /// Bunca maç cihazda tutulur; daha eskileri yalnız toplamlarda yaşar.
    static let limit = 1000

    /// 1970'ten beri milisaniye. Aynı maçın iki hali varsa sonraki geçerlidir.
    var at: Milliseconds
    var opponentID: String
    /// 2 galibiyet, 1 beraberlik, 0 yenilgi, -1 geri alınmış bitiş
    var points: Int
    var delta: Int?
    // Eski sürümün yazdığı maçta bunlar bilinmez.
    var color: PieceColor?
    var moves: Int?
    var ending: Ending?
    /// Yüzde
    var accuracy: Int?

    var isVoid: Bool { points < 0 }

    init(_ game: FinishedGame) {
        at = game.at; opponentID = game.opponentID; points = game.points; delta = game.delta
    }

    /// Bitişi geri alınan maç; birleştirmede eski halinin geri gelmesini önler.
    init(voiding entry: HistoryEntry, at: Milliseconds) {
        self = entry
        self.at = max(at, entry.at + 1)
        points = -1
        (delta, color, moves, ending, accuracy) = (nil, nil, nil, nil, nil)
    }

    mutating func describe(_ match: Match) {
        color = match.playerColor
        moves = (match.game.moves.count + 1) / 2
        ending = match.game.result.map(Ending.init)
    }

    // MARK: Birleştirme

    /// Sırası ve tekrarı önemsizdir: sonraki hal geçerlidir, onun bilmediğini öteki tamamlar.
    func merged(with other: HistoryEntry) -> HistoryEntry {
        let isNewer = (at, points, delta ?? .min, opponentID) > (other.at, other.points, other.delta ?? .min, other.opponentID)
        let isSame = at == other.at && points == other.points && delta == other.delta && opponentID == other.opponentID
        var winner = isNewer ? self : other
        let rest = isNewer ? other : self
        guard !winner.isVoid else { return winner }
        winner.color = isSame ? [winner.color, rest.color].compactMap { $0 }.min { $0.rawValue < $1.rawValue } : winner.color ?? rest.color
        winner.moves = isSame ? [winner.moves, rest.moves].compactMap { $0 }.max() : winner.moves ?? rest.moves
        winner.ending = isSame ? [winner.ending, rest.ending].compactMap { $0 }.max { $0.rawValue < $1.rawValue } : winner.ending ?? rest.ending
        winner.accuracy = isSame ? [winner.accuracy, rest.accuracy].compactMap { $0 }.max() : winner.accuracy ?? rest.accuracy
        return winner
    }

    // MARK: Kayıt (sıralı dizi; sona eklenen alanı eski sürüm okumaz)

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(at); try c.encode(opponentID); try c.encode(points); try c.encode(delta)
        try c.encode(color.map { $0 == .white ? "w" : "b" }); try c.encode(moves); try c.encode(ending?.rawValue); try c.encode(accuracy)
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        at = min(max(try c.decode(Milliseconds.self), 0), latestInstant)
        opponentID = try c.decode(String.self)
        points = min(2, max(-1, try c.decode(Int.self)))
        delta = try c.decode(Int?.self).map { min(1000, max(-1000, $0)) }
        color = try c.decode(String?.self).flatMap { $0 == "w" ? .white : $0 == "b" ? .black : nil }
        moves = try c.decode(Int?.self).map { min(10_000, max(0, $0)) }
        ending = try c.decode(String?.self).flatMap(Ending.init(rawValue:))
        accuracy = try c.decode(Int?.self).map { min(100, max(0, $0)) }
    }
}

extension HistoryEntry.Ending {
    init(_ result: GameResult) {
        switch result {
        case .checkmate: self = .checkmate
        case .resignation: self = .resignation
        case .draw(let reason):
            switch reason {
            case .stalemate: self = .stalemate
            case .repetition: self = .repetition
            case .fiftyMoves: self = .fiftyMoves
            case .insufficientMaterial: self = .insufficientMaterial
            case .agreement: self = .agreement
            }
        }
    }

    var text: String {
        switch self {
        case .checkmate: return "mat"
        case .resignation: return "terk"
        case .stalemate: return "pat"
        case .repetition: return "üç tekrar"
        case .fiftyMoves: return "elli hamle"
        case .insufficientMaterial: return "taş yetmedi"
        case .agreement: return "anlaşma"
        }
    }
}

extension Dictionary where Key == String, Value == HistoryEntry {
    /// Yeniden eskiye
    var newestFirst: [Element] { sorted { ($0.value.at, $0.key) > ($1.value.at, $1.key) } }

    /// En yeni `count` maç
    func newest(_ count: Int) -> [String: HistoryEntry] {
        self.count <= count ? self : Dictionary(uniqueKeysWithValues: newestFirst.prefix(count).map { ($0.key, $0.value) })
    }
}
