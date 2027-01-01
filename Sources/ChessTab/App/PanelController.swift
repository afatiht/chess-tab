import AppKit
import ChessPlay
import SwiftUI

/// Tek paneli açar, kapatır, yerleştirir; sabitli ve sabitsiz davranışı ayırır.
@MainActor final class PanelController: NSObject, NSWindowDelegate {
    private let settings: AppSettings
    private let state: PanelState
    /// Menü çubuğu simgesinin ekran çerçevesi; görünmüyorsa nil
    private let statusFrame: @MainActor () -> NSRect?
    private let panel: FloatingPanel
    private let container = NSView()
    private var contentSize = CGSize(width: 440, height: 640)

    private var outsideClickMonitor: Any?
    private var appearanceLoop: ObservationLoop?
    private var fitLoop: ObservationLoop?
    /// Kod kaynaklı taşımalar kullanıcının konumu sayılmaz.
    private var isAdjusting = false
    private var isGliding = false
    /// Son yerleşik ekran düzeni; düzen değişirken AppKit'in yaptığı taşımalar kaydedilmez.
    private var settledScreens = NSScreen.screens.map(\.frame)
    /// Üst üste binen açma/kapama animasyonlarında yalnız sonuncusu geçerlidir.
    private var transition = 0

    init(store: GameStore, sudoku: SudokuStore, settings: AppSettings, state: PanelState, statusFrame: @escaping @MainActor () -> NSRect?) {
        self.settings = settings
        self.state = state
        self.statusFrame = statusFrame
        panel = FloatingPanel(size: CGSize(width: 440, height: 640))
        super.init()

        fitBoard()
        installContent(store: store, sudoku: sudoku, settings: settings)
        panel.delegate = self
        panel.onEscape = { [weak self] in self?.dismissIfUnpinned() }
        panel.onDragStart = { [weak self] in self?.detach() }
        state.onClose = { [weak self] in self?.hide() }
        state.onPinChange = { [weak self] pinned in self?.pinChanged(pinned) }
        applyLevel()

        appearanceLoop = ObservationLoop { [weak self] in
            self?.applyTheme(BoardTheme.with(id: settings.themeID))
        }
        // Şerit açılıp kapandıkça ve koç satırının boyu değiştikçe
        fitLoop = ObservationLoop { [weak self] in
            _ = PanelMetrics.panelSize(settings, banner: state.bannerHeight)
            // Yükseklik SwiftUI yerleşimi sürerken bildirilir; boy bir tur sonra değişir.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.fitBoard() }
            }
        }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(applicationActivated(_:)),
                              name: NSWorkspace.didActivateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(spaceChanged(_:)),
                              name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged(_:)),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    // MARK: İçerik

    private func installContent(store: GameStore, sudoku: SudokuStore, settings: AppSettings) {
        let content = PanelContent(store: store, sudoku: sudoku, settings: settings, panel: state) { [weak self] size in
            // SwiftUI yerleşimi sürerken pencere boyutu değiştirilmez.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.contentResized(to: size) }
            }
        }
        let hosting = PanelHostingView(rootView: content)
        hosting.sizingOptions = [.intrinsicContentSize]
        let ideal = hosting.fittingSize
        if ideal.width > 50, ideal.height > 50 { contentSize = ideal }
        // Bundan sonra boyutu PanelContent bildirir; Auto Layout pencereyi alttan büyütmesin.
        hosting.sizingOptions = []

        container.wantsLayer = true
        container.layer?.cornerRadius = 16
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        container.layer?.borderWidth = 0.5
        container.frame = NSRect(origin: .zero, size: contentSize)
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container
        panel.setContentSize(contentSize)
    }

    private func applyTheme(_ theme: BoardTheme) {
        panel.appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        container.layer?.backgroundColor = NSColor(theme.background).cgColor
        container.layer?.borderColor = NSColor(theme.text).withAlphaComponent(0.18).cgColor
    }

    private func contentResized(to size: CGSize) {
        let next = CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
        guard next.width > 1, next.height > 1, next != contentSize else { return }
        contentSize = next
        guard state.isVisible, !isGliding else { return }
        if state.isPinned {
            setFrame(PanelPlacement.resized(panel.frame, to: next, screens: visibleFrames))
            // Geçici küçülme kullanıcının seçtiği yeri değiştirmesin.
            if screensAreSettled, settings.boardSize == settings.preferredBoardSize { savePosition() }
        } else {
            setFrame(homeFrame())
        }
    }

    // MARK: Aç / kapat

    func toggle() { state.isVisible ? hide() : show() }

    /// `takingFocus`: açılışta sabitli panel, kullanıcının yazdığı uygulamadan odağı çalmaz.
    func show(takingFocus: Bool = true) {
        if state.isVisible {
            panel.orderFrontRegardless()
            if takingFocus { panel.makeKey() }
            return
        }
        transition += 1
        isGliding = false
        state.refreshLaunchAtLogin()
        fitBoard()
        // Gizli panel yeni yerleşimi ancak açılınca bildirir; yer baştan doğru hesaplansın.
        contentSize = PanelMetrics.panelSize(settings, banner: state.bannerHeight)
        state.setVisible(true)

        let target = restingFrame()
        let rise: CGFloat = reduceMotion ? 0 : 8
        if panel.isVisible {
            setFrame(target)
        } else {
            panel.alphaValue = 0
            setFrame(target.offsetBy(dx: 0, dy: rise))
        }
        panel.orderFrontRegardless()
        if takingFocus { panel.makeKey() }
        animate(to: target, alpha: 1, duration: 0.18) { controller in
            controller.setFrame(controller.restingFrame())
            controller.panel.invalidateShadow()
        }
        updateOutsideClickMonitor()
    }

    func hide() {
        guard state.isVisible else { return }
        transition += 1
        isGliding = false
        state.setVisible(false)
        updateOutsideClickMonitor()
        animate(to: panel.frame, alpha: 0, duration: 0.12) { controller in
            controller.panel.orderOut(nil)
        }
    }

    private func dismissIfUnpinned() {
        if !state.isPinned { hide() }
    }

    // MARK: Sabitleme

    /// Başlıktan çekilen panel olduğu yerde sabitlenir.
    private func detach() {
        if !state.isPinned { state.togglePin() }
    }

    private func pinChanged(_ pinned: Bool) {
        applyLevel()
        updateOutsideClickMonitor()
        guard state.isVisible else { return }
        if pinned {
            savePosition()
        } else {
            glideHome()
        }
    }

    private func glideHome() {
        transition += 1
        isGliding = true
        fitBoard()
        contentSize = PanelMetrics.panelSize(settings, banner: state.bannerHeight)
        animate(to: homeFrame(), alpha: 1, duration: 0.32) { controller in
            controller.isGliding = false
            controller.setFrame(controller.restingFrame())
            controller.panel.invalidateShadow()
        }
    }

    private func applyLevel() {
        panel.level = state.isPinned ? .floating : .statusBar
    }

    // MARK: Yerleşim

    private var visibleFrames: [NSRect] { NSScreen.screens.map(\.visibleFrame) }

    private func restingFrame() -> NSRect {
        if state.isPinned, let point = state.savedTopLeft,
           let frame = PanelPlacement.restored(topLeft: point, size: contentSize, screens: visibleFrames) {
            return frame
        }
        return homeFrame()
    }

    private func homeFrame() -> NSRect {
        guard let (anchor, area) = home() else { return NSRect(origin: .zero, size: contentSize) }
        return PanelPlacement.below(anchor: anchor, size: contentSize, visible: area)
    }

    /// Simgenin altı. Simge gizliyse (çentik, tam ekran, menü çubuğu düzenleyicileri) sağ üst köşe.
    private func home() -> (anchor: NSRect, visible: NSRect)? {
        if let anchor = statusFrame(), let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) {
            return (anchor, screen.visibleFrame)
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return nil }
        let area = screen.visibleFrame
        return (NSRect(x: area.maxX, y: area.maxY, width: 0, height: 0), area)
    }

    /// Panelin durduğu ya da açılacağı ekranın görünür alanı
    private var panelArea: NSRect? {
        if state.isPinned {
            let saved = state.savedTopLeft.map {
                NSRect(x: $0.x, y: $0.y - contentSize.height, width: contentSize.width, height: contentSize.height)
            }
            if let frame = state.isVisible ? panel.frame : saved,
               let area = PanelPlacement.bestScreen(for: frame, in: visibleFrames) { return area }
        }
        return home()?.visible
    }

    /// Tahtayı ekrana sığan en büyük boya indirir. Yeni boyutu yerleşimden sonra `contentResized` alır.
    /// Daralan panelde şerit yazısı ancak uzar, genişleyende ancak kısalır; bu yüzden boy ileri geri gidip gelmez.
    private func fitBoard() {
        guard let area = panelArea else { return }
        let rest = PanelMetrics.panelSize(settings, banner: state.bannerHeight).height - CGFloat(settings.boardSize)
        settings.fitBoard(height: area.height - PanelPlacement.gap - PanelPlacement.margin, rest: rest)
    }

    private func setFrame(_ frame: NSRect) {
        guard panel.frame != frame else { return }
        let wasAdjusting = isAdjusting
        isAdjusting = true
        panel.setFrame(frame, display: true)
        isAdjusting = wasAdjusting
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.panel.invalidateShadow() }
        }
    }

    private func savePosition() {
        state.savedTopLeft = CGPoint(x: panel.frame.minX, y: panel.frame.maxY)
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func animate(to frame: NSRect, alpha: CGFloat, duration: TimeInterval,
                         completion: @escaping @MainActor (PanelController) -> Void) {
        let current = transition
        let moves = !reduceMotion && panel.frame != frame
        isAdjusting = true
        if !moves { setFrame(frame) }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.panel.animator().alphaValue = alpha
            if moves { self.panel.animator().setFrame(frame, display: true) }
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.transition == current else { return }
                completion(self)
                self.isAdjusting = false
            }
        })
    }

    // MARK: Olaylar

    func windowDidMove(_ notification: Notification) {
        if state.isPinned, state.isVisible, !isAdjusting, screensAreSettled { savePosition() }
    }

    /// Sabitli panel başka ekrana taşındı; tahta sürükleme bitince o ekrana uydurulur.
    func windowDidChangeScreen(_ notification: Notification) {
        guard state.isVisible else { return }
        Task { [weak self] in
            while NSEvent.pressedMouseButtons != 0 { try? await Task.sleep(for: .milliseconds(100)) }
            self?.fitBoard()
        }
    }

    private var screensAreSettled: Bool { NSScreen.screens.map(\.frame) == settledScreens }

    @objc private func applicationActivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if let app, app != NSRunningApplication.current { dismissIfUnpinned() }
    }

    @objc private func spaceChanged(_ notification: Notification) { dismissIfUnpinned() }

    /// Ekran takılıp çıkarılınca kayıtlı yer yeniden denenir; kayıt değişmez.
    @objc private func screensChanged(_ notification: Notification) {
        if state.isVisible, !isGliding { setFrame(restingFrame()) }
        fitBoard()
        // AppKit pencereyi bu bildirimden sonra da taşıyabilir.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self else { return }
            self.settledScreens = NSScreen.screens.map(\.frame)
            if self.state.isVisible, !self.isGliding { self.setFrame(self.restingFrame()) }
            self.fitBoard()
        }
    }

    private func updateOutsideClickMonitor() {
        let needed = state.isVisible && !state.isPinned
        if needed, outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.clickedOutside() }
            }
        } else if !needed, let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    private func clickedOutside() {
        // Simgeye tıklama zaten aç/kapat yapar; burada da kapatmak paneli geri açtırırdı.
        if let anchor = statusFrame(), anchor.contains(NSEvent.mouseLocation) { return }
        dismissIfUnpinned()
    }
}

/// RootView'u doğal boyutunda tutar ve bu boyutu pencereye bildirir.
private struct PanelContent: View {
    let store: GameStore
    let sudoku: SudokuStore
    let settings: AppSettings
    let panel: PanelState
    let onResize: (CGSize) -> Void

    var body: some View {
        RootView(store: store, sudoku: sudoku, settings: settings, panel: panel)
            .fixedSize()
            .background(sizeReader)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var sizeReader: some View {
        GeometryReader { geometry in
            Color.clear
                .onAppear { onResize(geometry.size) }
                .onChange(of: geometry.size) { _, size in onResize(size) }
        }
    }
}
