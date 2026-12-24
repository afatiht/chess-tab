import AppKit
import ChessCore
import ChessPlay

/// Menü çubuğundaki at simgesi ve yanındaki son hamle.
@MainActor final class StatusItemController: NSObject {
    private enum Mood { case resting, playerTurn, thinking }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let onToggle: @MainActor () -> Void
    private let menu: @MainActor () -> NSMenu
    private var mood: Mood?
    private var loops: [ObservationLoop] = []

    init(store: GameStore, settings: AppSettings, state: PanelState, duels: DuelHub,
         onToggle: @escaping @MainActor () -> Void, menu: @escaping @MainActor () -> NSMenu) {
        self.onToggle = onToggle
        self.menu = menu
        super.init()

        item.autosaveName = "ChessTab"
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.imageHugsTitle = true
            button.alignment = .left
            button.imagePosition = .imageOnly
        }
        loops = [
            ObservationLoop { [weak self] in self?.update(store: store, settings: settings, duels: duels) },
            ObservationLoop { [weak self] in self?.highlight(state.isVisible) },
        ]
    }

    /// Simgenin ekran çerçevesi; gizli ya da henüz yerleşmemişse nil
    var screenFrame: NSRect? {
        guard let button = item.button, let window = button.window else { return nil }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard frame.width > 0, NSScreen.screens.contains(where: { $0.frame.intersects(frame) }) else { return nil }
        return frame
    }

    @objc private func clicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            // Menü yalnızca bu tıklama için takılır; sol tıklama panele kalır.
            item.menu = menu()
            item.button?.performClick(nil)
            item.menu = nil
        } else {
            onToggle()
        }
    }

    /// AppKit tıklama bitince vurguyu siler; bir tur sonra yeniden uygulanır.
    private func highlight(_ visible: Bool) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.item.button?.highlight(visible) }
        }
    }

    private func update(store: GameStore, settings: AppSettings, duels: DuelHub) {
        guard let button = item.button else { return }

        let next: Mood
        let headline = duels.headline?.text
        if headline != nil || duels.turnCount > 0 {
            next = .playerTurn
        } else if store.isThinking {
            next = .thinking
        } else if store.isPlayerTurn {
            next = .playerTurn
        } else {
            next = .resting
        }
        if next != mood {
            mood = next
            button.image = Self.image(for: next)
        }

        var title = ""
        if settings.showMoveInMenuBar, store.mode == .match, let last = store.game.sans.last {
            title = turkishSAN(last)
        }
        // Gerçek rakipten gelen haber her zaman görünür; panel o masayı gösterince silinir.
        // Çentikli Mac'te uzun başlık simgeyi gizletebilir; tamamı ipucunda ve VoiceOver'da.
        if let headline { title = headline.count > 18 ? headline.prefix(17).trimmingCharacters(in: .whitespaces) + "…" : headline }
        if button.title != title {
            button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
            if headline == nil, !title.isEmpty {
                // Genişlik hamleden hamleye oynarsa komşu simgeler kayar; en geniş olağan hamle kadar yer ayrılır.
                button.title = "Axe7+"
                let usual = button.intrinsicContentSize.width
                button.title = title
                item.length = (max(usual, button.intrinsicContentSize.width) + 4).rounded(.up)
            } else {
                button.title = title
                item.length = NSStatusItem.variableLength
            }
        }

        let status: String
        if let headline {
            status = headline
        } else if duels.turnCount > 0 {
            status = "Gerçek rakibinle masada sıra sende"
        } else { switch next {
        case .thinking: status = "\(store.opponent.name) düşünüyor"
        case .playerTurn: status = "Sıra sende"
        case .resting: status = store.result == nil ? "Satranç" : "Oyun bitti"
        } }
        button.toolTip = settings.hotkeyOn ? "ChessTab: \(status) (\(settings.hotkey.label))" : "ChessTab: \(status)"
        button.setAccessibilityLabel(title.isEmpty || headline != nil ? "ChessTab, \(status)" : "ChessTab, \(status), son hamle \(title)")
    }

    /// Sıra oyuncudaysa küçük bir nokta, rakip düşünürken soluk at. Genişlik hep aynıdır.
    private static func image(for mood: Mood) -> NSImage {
        let knight = MenuBarGlyph.knightPath(in: CGRect(x: 2, y: 1, width: 14, height: 16)).cgPath
        let alpha: CGFloat = mood == .thinking ? 0.5 : 1
        let hasDot = mood == .playerTurn
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(CGColor(gray: 0, alpha: alpha))
            context.addPath(knight)
            context.fillPath(using: .winding)
            if hasDot { context.fillEllipse(in: CGRect(x: 14, y: 1.5, width: 3.6, height: 3.6)) }
            return true
        }
        image.isTemplate = true
        return image
    }
}
