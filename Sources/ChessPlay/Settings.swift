import Foundation
import Observation

/// UserDefaults'a yazılan tercihler. Görünümler doğrudan bağlanır (@Bindable).
@MainActor @Observable public final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults

    public var themeID: String { didSet { defaults.set(themeID, forKey: "themeID") } }
    public var pieceSetID: String { didSet { defaults.set(pieceSetID, forKey: "pieceSetID") } }
    public var soundOn: Bool { didSet { defaults.set(soundOn, forKey: "soundOn") } }
    public var volume: Double { didSet { defaults.set(volume, forKey: "volume") } }
    public var showEvalBar: Bool { didSet { defaults.set(showEvalBar, forKey: "showEvalBar") } }
    public var showLegalMoves: Bool { didSet { defaults.set(showLegalMoves, forKey: "showLegalMoves") } }
    public var showCoordinates: Bool { didSet { defaults.set(showCoordinates, forKey: "showCoordinates") } }
    /// Hamle kalitesi rozetleri ve koç yorumları
    public var coachOn: Bool { didSet { defaults.set(coachOn, forKey: "coachOn") } }
    /// Koç yorumlarının notasyon bilmeyenler için ayrıntılı hali
    public var coachDetailOn: Bool { didSet { defaults.set(coachDetailOn, forKey: "coachDetailOn") } }
    /// Rakip konuşma balonları
    public var chatterOn: Bool { didSet { defaults.set(chatterOn, forKey: "chatterOn") } }
    /// Menü çubuğunda son hamleyi yaz
    public var showMoveInMenuBar: Bool { didSet { defaults.set(showMoveInMenuBar, forKey: "showMoveInMenuBar") } }
    /// ⌥⌘S ile her yerden aç/kapat
    public var hotkeyOn: Bool { didSet { defaults.set(hotkeyOn, forKey: "hotkeyOn") } }
    /// Tahta kenarı (pt): 320, 400, 480
    public var boardSize: Double { didSet { defaults.set(boardSize, forKey: "boardSize") } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func b(_ k: String, _ d: Bool) -> Bool { defaults.object(forKey: k) == nil ? d : defaults.bool(forKey: k) }
        func n(_ k: String, _ d: Double) -> Double { defaults.object(forKey: k) == nil ? d : defaults.double(forKey: k) }
        themeID = defaults.string(forKey: "themeID") ?? "ceviz"
        pieceSetID = defaults.string(forKey: "pieceSetID") ?? "klasik"
        soundOn = b("soundOn", true); volume = n("volume", 0.6)
        showEvalBar = b("showEvalBar", true); showLegalMoves = b("showLegalMoves", true)
        showCoordinates = b("showCoordinates", true); coachOn = b("coachOn", true)
        coachDetailOn = b("coachDetailOn", false)
        chatterOn = b("chatterOn", true); showMoveInMenuBar = b("showMoveInMenuBar", true)
        hotkeyOn = b("hotkeyOn", true); boardSize = n("boardSize", 400)
    }
}
