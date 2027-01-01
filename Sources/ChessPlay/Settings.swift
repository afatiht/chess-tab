#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import Observation

/// Paneli her yerden açıp kapatan kısayol.
public struct PanelShortcut: Codable, Equatable, Sendable {
    /// Klavyedeki tuşun kodu; nil ise etkin klavye düzeninde `key` harfini yazan tuş
    public var keyCode: Int?
    /// Tuşun ekrandaki adı: "S", "F5", "↑"
    public var key: String
    public var control, option, shift, command: Bool

    public init(keyCode: Int?, key: String, control: Bool = false, option: Bool = false, shift: Bool = false, command: Bool = false) {
        self.keyCode = keyCode; self.key = key
        self.control = control; self.option = option; self.shift = shift; self.command = command
    }

    public static let standard = PanelShortcut(keyCode: nil, key: "S", option: true, command: true)

    /// "⌥⌘S"
    public var label: String {
        (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + key
    }

    /// Sistem genelinde alınamayacak kısayolun nedeni; uygunsa nil. Yalın harf yazı yazmayı, ⌘C gibiler düzenlemeyi bozardı.
    public var problem: String? {
        guard control || option || command else { return "Kısayolda ⌘, ⌥ ya da ⌃ da olmalı." }
        guard control || option || !["A", "C", "Q", "V", "W", "X", "Z"].contains(key) else {
            return "\(label) her uygulamada kullanılıyor; başka bir kısayol dene."
        }
        return nil
    }
}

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
    /// Klavye kısayoluyla her yerden aç/kapat
    public var hotkeyOn: Bool { didSet { defaults.set(hotkeyOn, forKey: "hotkeyOn") } }
    /// Bu kısayol; varsayılan ⌥⌘S
    public var hotkey: PanelShortcut {
        didSet { defaults.set(hotkey == .standard ? nil : try? JSONEncoder().encode(hotkey), forKey: "hotkey") }
    }
    /// Panelde açık duran oyun; panel kapanıp açılınca oyuncu bıraktığı yerde bulur.
    public var activeGame: GameKind { didSet { defaults.set(activeGame.rawValue, forKey: "activeGame") } }
    /// Sudokuda yanlış rakamı girildiği anda göster ve say
    public var sudokuChecksOn: Bool { didSet { defaults.set(sudokuChecksOn, forKey: "sudokuChecksOn") } }
    /// Kullanıcının seçtiği tahta kenarı (pt): 320, 400, 480
    public var preferredBoardSize: Double { didSet { defaults.set(preferredBoardSize, forKey: "boardSize") } }
    /// Panelin ekranına sığan en büyük kenar; kaydedilmez
    public private(set) var boardLimit = Double.infinity
    /// Gösterilen kenar: ekran darsa tercihten küçüktür
    public var boardSize: Double { min(preferredBoardSize, boardLimit) }

    public static let smallestBoard = 240.0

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
        hotkeyOn = b("hotkeyOn", true); preferredBoardSize = n("boardSize", 400)
        activeGame = defaults.string(forKey: "activeGame").flatMap(GameKind.init(rawValue:)) ?? .chess
        sudokuChecksOn = b("sudokuChecksOn", true)
        let saved = defaults.data(forKey: "hotkey").flatMap { try? JSONDecoder().decode(PanelShortcut.self, from: $0) }
        hotkey = saved.flatMap { $0.problem == nil ? $0 : nil } ?? .standard
    }

    /// Tahtayı `height` yüksekliğine sığdırır. `rest`: tahta dışındaki her şeyin yüksekliği.
    public func fitBoard(height: Double, rest: Double) {
        // 8 kare: basamaklı değişim, bant yüksekliği bir iki nokta oynadığında tahtayı titretmez.
        let limit = max(Self.smallestBoard, ((height - rest) / 8).rounded(.down) * 8)
        if limit != boardLimit { boardLimit = limit }
    }
}
