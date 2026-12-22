public enum OpponentEvent: String, CaseIterable, Sendable {
    case greeting, playerCapture, ownCapture, playerBlunder, playerBrilliant, givesCheck, inCheck
    case winning, losing, undo, hint, win, loss, draw, idle, castle, promotion, drawAccepted, drawDeclined
}

/// Kıraathanenin müdavimlerinden bir rakip.
public struct Opponent: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: String
    /// "Çırak", "Emekli Öğretmen" gibi
    public let title: String
    public let rating: Int
    /// 1-2 cümle tanıtım
    public let bio: String
    /// Oyun tarzının 2-4 kelimelik özeti
    public let style: String
    /// Avatar için iki hex renk ("RRGGBB") ve SF Symbol adı
    public let colors: [String]
    public let symbol: String

    public static let all: [Opponent] = [
        Opponent(id: "cirak", name: "Çırak Efe", title: "Çaycı çırağı", rating: 500, bio: "Taşları yeni öğrendi.", style: "Acemi ama cesur", colors: ["E0A458", "9C5B2E"], symbol: "cup.and.saucer.fill"),
    ]
    public static func with(id: String) -> Opponent { all.first { $0.id == id } ?? all[0] }

    /// Bloklayan çağrı. Oyun bitmişse veya iptal edildiyse nil.
    public func chooseMove(in game: Game, engine: ChessEngine, seed: UInt64,
                           isCancelled: @escaping @Sendable () -> Bool = { false }) -> Move? {
        engine.search(game.position, limits: SearchLimits(moveTime: 0.2), isCancelled: isCancelled).best?.move
    }
    /// Olaya uygun kısa Türkçe replik; karakter susmayı seçebilir (nil).
    public func line(for event: OpponentEvent, seed: UInt64) -> String? { nil }
}
