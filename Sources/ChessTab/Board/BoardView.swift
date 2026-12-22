import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Oynanabilir tahta. `size` çerçeve dahil toplam kenardır.
@MainActor struct BoardView: View {
    private let store: GameStore
    private let settings: AppSettings
    private let size: CGFloat
    @State private var model: BoardInteraction
    @FocusState private var isFocused: Bool

    init(store: GameStore, settings: AppSettings, size: CGFloat) {
        self.store = store
        self.settings = settings
        self.size = size
        _model = State(initialValue: BoardInteraction(store: store))
    }

    private var theme: BoardTheme { BoardTheme.with(id: settings.themeID) }
    private var geometry: BoardGeometry {
        BoardGeometry(size: size, bottom: store.bottomColor, showsCoordinates: settings.showCoordinates)
    }

    var body: some View {
        ZStack {
            scene
                .saturation(store.isLive ? 1 : 0.5)
                .animation(model.reducesMotion ? nil : .easeInOut(duration: 0.25), value: store.isLive)
                .accessibilityHidden(true)
            controls
        }
        .frame(width: size, height: size)
        .overlay(alignment: .top) {
            ZStack { pastTag }
                .animation(model.reducesMotion ? nil : .easeOut(duration: 0.2), value: store.isLive)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: { press in handle(press) })
        .onChange(of: store.displayedPosition.board, initial: true) { model.syncPosition() }
        .onChange(of: store.pendingPromotion) { model.promotionIndex = 0 }
        .onChange(of: store.game.moves.count) { old, new in announce(old, new) }
    }

    // MARK: Çizim

    private var scene: some View {
        ZStack {
            BoardFrame(theme: theme, geometry: geometry, showsCoordinates: settings.showCoordinates)
            ZStack {
                BoardSurface(theme: theme)
                    .frame(width: geometry.side, height: geometry.side)
                BoardMarksLayer(store: store, model: model, geometry: geometry, theme: theme,
                                showsTargets: settings.showLegalMoves)
                BoardPiecesLayer(store: store, model: model, geometry: geometry, setID: settings.pieceSetID)
                BoardArrowsLayer(store: store, model: model, geometry: geometry, theme: theme)
                badge
                cursor
            }
            .frame(width: geometry.side, height: geometry.side)
        }
    }

    @ViewBuilder private var badge: some View {
        if settings.coachOn, let review = store.displayedReview, let ply = lastPlayerPly {
            let square = store.game.moves[ply].to
            let center = geometry.center(of: square)
            BoardQualityBadge(quality: review.quality, size: geometry.square * 0.42)
                .modifier(BoardPopIn(animates: !model.reducesMotion))
                .id("\(ply)-\(review.quality.rawValue)")
                .position(x: center.x + geometry.square * 0.36, y: center.y - geometry.square * 0.36)
        }
    }

    /// Gösterilen konuma dek oyuncunun yaptığı son hamlenin dizini.
    private var lastPlayerPly: Int? {
        (0..<store.ply).last { store.game.positions[$0].sideToMove == store.playerColor }
    }

    @ViewBuilder private var cursor: some View {
        if isFocused, let s = model.cursor {
            BoardCursorMark(square: geometry.square, color: theme.accent)
                .position(geometry.center(of: s))
        }
    }

    @ViewBuilder private var pastTag: some View {
        if !store.isLive {
            BoardPastTag(theme: theme, height: geometry.margin) { store.goLive() }
                .transition(.opacity)
        }
    }

    // MARK: Girdi

    private var controls: some View {
        ZStack {
            BoardAccessibilityLayer(store: store, geometry: geometry)
                .accessibilityHidden(store.pendingPromotion != nil)
            BoardInputView(model: model, geometry: geometry) { isFocused = true }
                .accessibilityHidden(true)
            if store.isLive, let move = store.pendingPromotion { picker(move) }
        }
        .frame(width: geometry.side, height: geometry.side)
    }

    private func picker(_ move: Move) -> some View {
        BoardPromotionPicker(move: move, color: store.displayedPosition[move.from]?.color ?? store.playerColor,
                             geometry: geometry, theme: theme, setID: settings.pieceSetID,
                             selectedIndex: model.promotionIndex, animates: !model.reducesMotion,
                             onHover: { model.promotionIndex = $0 },
                             onChoose: { model.choosePromotion($0) },
                             onCancel: { store.cancelPromotion() })
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else { return .ignored }
        return model.handleKey(press.key, in: geometry) ? .handled : .ignored
    }

    /// Rakibin hamlesini VoiceOver'a okutur.
    private func announce(_ old: Int, _ new: Int) {
        guard new > old, NSWorkspace.shared.isVoiceOverEnabled, let m = store.game.lastMove else { return }
        let before = store.game.positions[new - 1]
        guard before.sideToMove != store.playerColor else { return }
        AccessibilityNotification.Announcement(BoardSpeech.describe(m, from: before, to: store.game.position)).post()
    }
}
