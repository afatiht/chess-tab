import AppKit
import ChessCore
import ChessPlay

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let state = PanelState()
    private lazy var store = GameStore(settings: settings, directory: DataFolder.current, hostTag: HostTag.current)
    private lazy var sudoku = SudokuStore(settings: settings, directory: DataFolder.current)
    private lazy var sound = SoundPlayer(settings: settings)
    private lazy var hotKey = HotKey { [weak self] in self?.panelController?.toggle() }

    private var statusItem: StatusItemController?
    private var panelController: PanelController?
    private var hotKeyLoop: ObservationLoop?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        let sync = SyncClient(store: store, directory: DataFolder.current)
        state.sync = sync
        let duels = DuelHub(settings: settings, directory: DataFolder.current)
        state.duels = duels

        let status = StatusItemController(
            store: store, settings: settings, state: state, duels: duels,
            onToggle: { [weak self] in self?.statusClicked() },
            menu: { [weak self] in self?.makeStatusMenu() ?? NSMenu() })
        statusItem = status
        panelController = PanelController(store: store, sudoku: sudoku, settings: settings, state: state,
                                          statusFrame: { [weak status] in status?.screenFrame })

        store.onEvent = { [sound] event in sound.play(event) }
        sudoku.onEvent = { [sound] event in sound.play(event) }
        // Önce senkron: cevabı başka Mac'in hesapladığı oyunda `resume` beklemeyi bilsin.
        sync.start()
        duels.onEvent = { [sound] event in sound.play(event) }
        duels.onMatch = { [state] id in state.requestedScreen = .duel(id) }
        duels.start()
        store.resume()

        hotKeyLoop = ObservationLoop { [settings, state, hotKey] in
            let isRegistered = hotKey.use(settings.hotkeyOn && !state.isRecordingShortcut ? settings.hotkey : nil)
            let message = isRegistered ? nil : "\(settings.hotkey.label) alınamadı; başka bir uygulama kullanıyor olabilir. Başka bir kısayol dene."
            if state.shortcutMessage != message { state.shortcutMessage = message }
        }

        state.updater.willRelaunch = { [store, sudoku] in
            store.saveNow()
            sudoku.saveNow()
        }
        state.updater.start()

        if let name = SingleInstance.showRequest {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(showRequested(_:)), name: name, object: nil,
                suspensionBehavior: .deliverImmediately)
        }
        openAtLaunch()
    }

    /// Sabitli panel kaldığı yerde açılır. İlk açılışta da panel gösterilir ki uygulama fark edilsin.
    private func openAtLaunch() {
        let defaults = UserDefaults.standard
        let isFirstLaunch = !defaults.bool(forKey: "hasLaunched")
        defaults.set(true, forKey: "hasLaunched")
        guard state.isPinned || isFirstLaunch else { return }
        // Durum simgesinin ekrandaki yeri ancak biraz sonra kesinleşir.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            self?.panelController?.show(takingFocus: isFirstLaunch)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
        sudoku.saveNow()
        // Güncellemeden hemen sonra kapatılan sürüm açılamamış sayılmasın.
        state.updater.confirmLaunch()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Çalışırken Finder'dan ya da Launchpad'den yeniden açma
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController?.show()
        return false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    @objc private func showRequested(_ notification: Notification) { panelController?.show() }

    // MARK: Eylemler

    private func open(_ screen: Screen) {
        state.requestedScreen = screen
        panelController?.show()
    }

    /// Bekleyen haber varken simgeye tıklamak o masayı açar.
    private func statusClicked() {
        if !state.isVisible, let news = state.duels?.headline { open(.duel(news.id)) } else { panelController?.toggle() }
    }

    @objc private func openTables(_ sender: Any?) { open(.tables) }
    @objc private func togglePanel(_ sender: Any?) { panelController?.toggle() }
    @objc private func closePanel(_ sender: Any?) { panelController?.hide() }
    @objc private func openNewGame(_ sender: Any?) { open(.newGame) }
    @objc private func openSudoku(_ sender: Any?) { open(.sudoku) }
    @objc private func openSettings(_ sender: Any?) { open(.settings) }

    /// ⌘N açık olan oyunun seçim ekranını açar.
    @objc private func openNewGameForActiveGame(_ sender: Any?) { open(settings.activeGame == .sudoku ? .sudokuHome : .newGame) }

    @objc private func togglePin(_ sender: Any?) {
        state.togglePin()
        // Sabitleme panel kapalıyken istenmişse sonucu görünür olsun.
        if state.isPinned { panelController?.show() }
    }

    @objc private func openDailyPuzzle(_ sender: Any?) {
        let puzzle = store.dailyPuzzle
        if store.mode != .puzzle(puzzle) { store.startPuzzle(puzzle) }
        settings.activeGame = .chess
        open(.game)
    }

    // MARK: Menüler

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    /// Sağ tıklama menüsü; her açılışta güncel durumla kurulur.
    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()

        let toggle = item(state.isVisible ? "Kapat" : "Aç", #selector(togglePanel(_:)))
        let shortcut = settings.hotkey
        if settings.hotkeyOn, shortcut.key.count == 1 {
            toggle.keyEquivalent = shortcut.key.lowercased()
            toggle.keyEquivalentModifierMask = [
                shortcut.control ? .control : [], shortcut.option ? .option : [],
                shortcut.shift ? .shift : [], shortcut.command ? .command : [],
            ]
        }
        menu.addItem(toggle)

        let pin = item("Sabitle", #selector(togglePin(_:)))
        pin.state = state.isPinned ? .on : .off
        menu.addItem(pin)

        menu.addItem(.separator())
        menu.addItem(item("Yeni oyun…", #selector(openNewGame(_:))))
        menu.addItem(item("Gerçek rakip…", #selector(openTables(_:))))
        let puzzle = item("Günün bulmacası", #selector(openDailyPuzzle(_:)))
        puzzle.state = store.isDailySolved ? .on : .off
        menu.addItem(puzzle)
        let sudokuItem = item("Sudoku", #selector(openSudoku(_:)))
        sudokuItem.state = settings.activeGame == .sudoku ? .on : .off
        menu.addItem(sudokuItem)

        menu.addItem(.separator())
        menu.addItem(item("Ayarlar…", #selector(openSettings(_:))))
        menu.addItem(NSMenuItem(title: "Çıkış", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        return menu
    }

    /// Dock'suz uygulamada görünmez; panel odaktayken klavye kısayollarını taşır.
    private func makeMainMenu() -> NSMenu {
        let app = NSMenu(title: "ChessTab")
        app.addItem(item("Ayarlar…", #selector(openSettings(_:)), key: ","))
        app.addItem(item("Kapat", #selector(closePanel(_:)), key: "w"))
        app.addItem(NSMenuItem(title: "Çıkış", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        let game = NSMenu(title: "Oyun")
        game.addItem(item("Yeni oyun…", #selector(openNewGameForActiveGame(_:)), key: "n"))

        // Metin kutuları için. Oyun ekranında ⌘Z'yi önce panelin kendi kısayolu alır: hamleyi geri alır, buraya ulaşmaz.
        let edit = NSMenu(title: "Düzen")
        edit.addItem(NSMenuItem(title: "Geri al", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Yinele", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "Kes", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Kopyala", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Yapıştır", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Tümünü seç", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))

        let main = NSMenu()
        for menu in [app, game, edit] {
            let holder = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            holder.submenu = menu
            main.addItem(holder)
        }
        return main
    }
}
