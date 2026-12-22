import ChessCore
import Foundation
import Observation

public enum ColorChoice: String, Codable, Sendable, CaseIterable { case white, black, random }

/// Ses, efekt ve menü çubuğu için olaylar.
public enum GameEvent: Sendable, Hashable {
    case started, move, capture, castle, check, promotion, illegal
    case win, loss, draw
    case hint, undo, puzzleSolved, puzzleFailed
}

public struct PlayerStats: Codable, Sendable, Hashable {
    public var wins = 0, losses = 0, draws = 0
    public var streak = 0, bestStreak = 0
    public var rating = 800
    public var ratingHistory: [Int] = [800]
    /// opponent.id → galibiyet sayısı
    public var winsByOpponent: [String: Int] = [:]
    public var solvedPuzzles: [Int] = []
    public var puzzleStreak = 0
    /// Bulmacanın en son çözüldüğü gün (1970'ten beri)
    public var lastPuzzleDay: Int?
    public var games: Int { wins + losses + draws }
    public init() {}
}

public enum PlayMode: Hashable, Sendable { case match, puzzle(Puzzle) }

public enum PuzzleStatus: Hashable, Sendable { case solving, wrong, solved }

@MainActor @Observable public final class GameStore {
    // MARK: Durum (görünümler okur)
    /// Bulmaca modunda bulmacanın oyunu, aksi halde maç.
    public private(set) var game = Game()
    public private(set) var mode: PlayMode = .match
    public private(set) var puzzleStatus: PuzzleStatus = .solving
    public private(set) var playerColor: PieceColor = .white
    public private(set) var opponent: Opponent = Opponent.all[0]
    public private(set) var isThinking = false
    public private(set) var isHinting = false
    public private(set) var hint: Move?
    public private(set) var selected: Square?
    /// Seçili taşın gidebileceği kareler
    public private(set) var targets: Set<Square> = []
    /// Dolu ise terfi seçici gösterilir (hamle promotion'sız tutulur)
    public private(set) var pendingPromotion: Move?
    /// Rakip düşünürken kurulan ön hamle
    public private(set) var premove: Move?
    /// Beyaz gözünden santipiyon, canlı konum için
    public private(set) var evaluation: Int = 0
    /// Hamle dizini (0 tabanlı) → değerlendirme; yalnız oyuncunun hamleleri
    public private(set) var reviews: [Int: MoveReview] = [:]
    /// Rakibin konuşma balonu
    public private(set) var speech: String?
    public private(set) var openingName: String?
    public private(set) var stats = PlayerStats()
    /// Zaman makinesi: nil = canlı; aksi halde gösterilen konum dizini 0...moves.count
    public private(set) var viewedPly: Int?
    /// Tahtayı elle çevirme
    public var manualFlip = false
    /// Son değerlendirilen event sayacı; efekt görünümleri `lastEvent`i izler
    public private(set) var lastEvent: (id: Int, event: GameEvent)?

    // MARK: Türetilenler
    public var ply: Int { viewedPly ?? game.moves.count }
    public var isLive: Bool { viewedPly == nil }
    public var displayedPosition: Position { game.positions[ply] }
    public var displayedLastMove: Move? { ply > 0 ? game.moves[ply - 1] : nil }
    /// Tahtanın altındaki taraf
    public var bottomColor: PieceColor { manualFlip ? playerColor.opposite : playerColor }
    public var result: GameResult? { game.result }
    public var isPlayerTurn: Bool { game.position.sideToMove == playerColor && result == nil }
    public var canUndo: Bool { false }
    /// Oyuncunun isabeti; yeterli veri yoksa nil
    public var accuracy: Double? { nil }

    // MARK: Kurulum
    /// Olay başına bir kez çağrılır (ses, menü çubuğu).
    @ObservationIgnored public var onEvent: ((GameEvent) -> Void)?
    @ObservationIgnored public let settings: AppSettings

    /// `directory`: state.json konumu (testte geçici klasör). Kayıtlı oyunu geri yükler;
    /// sıra bilgisayardaysa `resume()` düşünmeyi başlatır.
    public init(settings: AppSettings, directory: URL? = nil) { self.settings = settings }
    public func resume() {}
    /// Bekleyen kaydı hemen diske yazar (uygulama kapanırken).
    public func saveNow() {}

    // MARK: Niyetler
    public func newGame(color: ColorChoice, opponent: Opponent) {}
    /// Seç / oyna / seçimi değiştir / ön hamle
    public func tap(_ square: Square) {}
    public func canDrag(from square: Square) -> Bool { false }
    public func beginDrag(from square: Square) {}
    /// Hamle kabul edildiyse (veya terfi/ön hamle kurulduysa) true
    @discardableResult public func drop(from: Square, to: Square) -> Bool { false }
    public func choosePromotion(_ kind: PieceKind) {}
    public func cancelPromotion() {}
    public func clearSelection() {}
    public func undo() {}
    public func requestHint() {}
    public func resign() {}
    /// Rakip kabul ederse oyun biter
    public func offerDraw() {}
    public func view(ply: Int) {}
    public func stepBack() {}
    public func stepForward() {}
    public func goLive() {}
    public func startPuzzle(_ puzzle: Puzzle) {}
    public func retryPuzzle() {}
    public func exitPuzzle() {}
    public func resetStats() {}
    public var pgn: String { game.pgn(white: "", black: "", date: "") }
    public var fen: String { displayedPosition.fen }
    /// Panodan FEN yükler; geçersizse false. Oyuncu, sırası gelen taraf olur.
    @discardableResult public func load(fen: String) -> Bool { false }
}
