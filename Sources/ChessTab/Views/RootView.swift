import AppKit
import ChessCore
import ChessPlay
import SudokuCore
import SwiftUI

/// `game` satranç masasıdır; `sudoku` ve `sudokuHome` sudokunun masası ve bulmaca seçimi.
enum Screen: Hashable { case game, newGame, settings, stats, tables, duel(String), sudoku, sudokuHome }

@MainActor struct RootView: View {
    let store: GameStore
    let sudoku: SudokuStore
    let settings: AppSettings
    let panel: PanelState

    @State private var screen: Screen
    @State private var celebrations = 0
    @State private var resultCard: ResultCardState
    /// Açılıştaki rakip seçimi kendiliğinden gösterildi; diğer Mac'ten oyun gelirse masaya geçilir.
    @State private var isWelcoming: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: GameStore, sudoku: SudokuStore, settings: AppSettings, panel: PanelState, initialScreen: Screen? = nil) {
        self.store = store
        self.sudoku = sudoku
        self.settings = settings
        self.panel = panel
        let isUntouched = store.mode == .match && store.game.moves.isEmpty
            && store.game.startFEN == Position.startFEN && store.result == nil
        // Panel, oyuncunun bıraktığı oyunda açılır.
        let resumesSudoku = settings.activeGame == .sudoku
        _isWelcoming = State(initialValue: initialScreen == nil && isUntouched && !resumesSudoku)
        _screen = State(initialValue: initialScreen ?? (resumesSudoku ? .sudoku : isUntouched ? .newGame : .game))
        _resultCard = State(initialValue: ResultCardState(store: store))
    }

    var body: some View {
        let theme = BoardTheme.with(id: settings.themeID)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                StorageBanner(notice: store.storageNotice) { store.dismissStorageNotice() }
                StorageBanner(notice: sudoku.storageNotice) { sudoku.dismissStorageNotice() }
                UpdateBanner(updater: panel.updater)
                if let sync = panel.sync { SyncConflictBanner(sync: sync) }
            }
            .background(bannerReader)
            ZStack(alignment: .top) {
                currentScreen
                    .transition(screenTransition)
            }
            .frame(height: PanelMetrics.contentHeight(settings), alignment: .top)
        }
        .frame(width: PanelMetrics.contentWidth(settings))
        .padding(PanelMetrics.padding)
        .background(theme.background)
        .overlay {
            CelebrationView(trigger: celebrations).allowsHitTesting(false)
        }
        .background { shortcuts }
        .foregroundStyle(theme.text)
        .tint(theme.accent)
        .environment(\.boardTheme, theme)
        .environment(\.colorScheme, theme.isDark ? .dark : .light)
        .environment(\.locale, Locale(identifier: "tr_TR"))
        .onChange(of: store.lastEvent?.id) { _, _ in
            guard let event = store.lastEvent?.event else { return }
            if isWelcoming, panel.sync?.isEnabled == true, !store.game.moves.isEmpty { navigate(.game) }
            if event == .win || event == .puzzleSolved { celebrations += 1 }
        }
        .onChange(of: sudoku.lastEvent?.id) { _, _ in
            if sudoku.lastEvent?.event == .puzzleSolved { celebrations += 1 }
        }
        // Sudokunun saati yalnız masası görünürken işler.
        .onChange(of: screen == .sudoku && panel.isVisible, initial: true) { _, isPlaying in sudoku.setActive(isPlaying) }
        .onChange(of: panel.requestedScreen, initial: true) { _, requested in
            guard let requested else { return }
            navigate(requested)
            panel.requestedScreen = nil
        }
        .task(id: matchOutcome) { await presentResult() }
    }

    /// Şeritler tahtadan yer alır; yüksekliklerini `PanelController` hesaba katar.
    private var bannerReader: some View {
        GeometryReader { geometry in
            Color.clear.onChange(of: geometry.size.height, initial: true) { _, height in panel.bannerHeight = height }
        }
    }

    // MARK: Ekranlar

    @ViewBuilder private var currentScreen: some View {
        switch screen {
        case .game:
            GameScreen(store: store, settings: settings, panel: panel, resultCard: $resultCard, navigate: navigate)
        case .newGame:
            NewGameScreen(store: store, sudoku: sudoku, settings: settings, duels: panel.duels, navigate: navigate)
        case .settings:
            SettingsScreen(store: store, settings: settings, panel: panel, navigate: navigate)
        case .stats:
            StatsScreen(store: store, isShared: panel.sync?.isEnabled == true, navigate: navigate)
        case .tables:
            if let hub = panel.duels { TablesScreen(hub: hub, navigate: navigate) }
        case .duel(let id):
            if let hub = panel.duels {
                if let link = hub.table(id) {
                    DuelScreen(link: link, hub: hub, settings: settings, panel: panel, navigate: navigate).id(id)
                } else {
                    TablesScreen(hub: hub, navigate: navigate)
                }
            }
        case .sudoku:
            if sudoku.puzzle != nil {
                SudokuScreen(store: sudoku, settings: settings, panel: panel, navigate: navigate, openChess: openChess)
            } else {
                SudokuHomeScreen(store: sudoku, navigate: navigate, openChess: openChess)
            }
        case .sudokuHome:
            SudokuHomeScreen(store: sudoku, navigate: navigate, openChess: openChess)
        }
    }

    /// Sudokudan satranca geçiş
    private func openChess() {
        settings.activeGame = .chess
        navigate(.game)
    }

    private var screenTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .offset(x: 0, y: 10)), removal: .opacity)
    }

    private func navigate(_ requested: Screen) {
        // Ayarlar gibi ortak ekranlardan "oyuna dön", açık olan oyuna döner.
        let target: Screen = requested == .game && settings.activeGame == .sudoku ? .sudoku : requested
        switch target {
        case .sudoku, .sudokuHome: settings.activeGame = .sudoku
        case .settings: break
        default: settings.activeGame = .chess
        }
        // Yeni oyun ekranı maçın durumunu gösterir; bulmacadaysak önce masaya döneriz.
        if target == .newGame, store.mode != .match { store.exitPuzzle() }
        isWelcoming = false
        withAnimation(.easeInOut(duration: 0.24)) { screen = target }
    }

    // MARK: Oyun sonu kartı

    private var matchOutcome: MatchOutcome {
        MatchOutcome(isMatch: store.mode == .match, result: store.result)
    }

    private func presentResult() async {
        guard store.mode == .match else { return }
        guard let result = store.result else {
            resultCard = ResultCardState(store: store)
            return
        }
        guard resultCard.presented != result else { return }
        resultCard.presented = result
        // Son hamlenin tahtada görülmesine izin ver.
        try? await Task.sleep(for: .seconds(1.1))
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.2)) {
            resultCard.isVisible = true
        }
    }

    // MARK: Klavye

    private var shortcuts: some View {
        ZStack {
            KeyCommand("Yeni oyun", key: "n") { navigate(settings.activeGame == .sudoku ? .sudokuHome : .newGame) }
            KeyCommand("Sabitle", key: "p") { panel.togglePin() }
            KeyCommand("Ayarlar", key: ",") { navigate(.settings) }
            KeyCommand("Kapat", key: "w") { panel.close() }
            KeyCommand("Çık", key: "q") { NSApplication.shared.terminate(nil) }
            if screen == .game { gameShortcuts }
            if screen == .sudoku, sudoku.puzzle != nil { sudokuShortcuts }
            if case .duel(let id) = screen, let store = panel.duels?.table(id)?.session.store { duelShortcuts(store) }
        }
        .accessibilityHidden(true)
    }

    private func duelShortcuts(_ store: GameStore) -> some View {
        Group {
            KeyCommand("Tahtayı çevir", key: "f") { store.manualFlip.toggle() }
            KeyCommand("Önceki hamle", key: "[") { store.stepBack() }
            KeyCommand("Sonraki hamle", key: "]") { store.stepForward() }
            KeyCommand("Canlı konum", key: "l") { store.goLive() }
        }
    }

    private var sudokuShortcuts: some View {
        Group {
            KeyCommand("Geri al", key: "z") { sudoku.undo() }
            KeyCommand("İpucu", key: "i") { sudoku.requestHint() }
        }
    }

    private var gameShortcuts: some View {
        Group {
            KeyCommand("Geri al", key: "z") { if store.canUndo { store.undo() } }
            KeyCommand("İpucu", key: "i") { if store.isPlayerTurn && store.isLive { store.requestHint() } }
            KeyCommand("Tahtayı çevir", key: "f") { store.manualFlip.toggle() }
            KeyCommand("Önceki hamle", key: "[") { store.stepBack() }
            KeyCommand("Sonraki hamle", key: "]") { store.stepForward() }
            KeyCommand("Canlı konum", key: "l") { store.goLive() }
        }
    }
}

struct ResultCardState {
    var isVisible: Bool
    var presented: GameResult?

    @MainActor init(store: GameStore) {
        let result = store.mode == .match ? store.result : nil
        isVisible = result != nil
        presented = result
    }
}

private struct MatchOutcome: Equatable {
    let isMatch: Bool
    let result: GameResult?
}

/// Görünmeyen ⌘ kısayolu.
@MainActor private struct KeyCommand: View {
    let title: String
    let key: KeyEquivalent
    let action: () -> Void

    init(_ title: String, key: KeyEquivalent, action: @escaping () -> Void) {
        self.title = title
        self.key = key
        self.action = action
    }

    var body: some View {
        Button(title, action: action)
            .keyboardShortcut(key, modifiers: .command)
            .buttonStyle(.plain)
            .frame(width: 0, height: 0)
            .opacity(0)
    }
}
