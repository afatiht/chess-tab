import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Oynanabilir tahta. `size` çerçeve dahil toplam kenardır.
@MainActor struct BoardView: View {
    private let store: GameStore
    private let settings: AppSettings
    private let size: CGFloat
    /// Panel açılır açılmaz ok tuşları tahtada gezinsin; tahtanın kullanmadığı tuşlar üst görünüme kalır.
    private let takesFocus: Bool
    @State private var model: BoardInteraction
    @FocusState private var isFocused: Bool

    init(store: GameStore, settings: AppSettings, size: CGFloat, takesFocus: Bool = false) {
        self.store = store
        self.settings = settings
        self.size = size
        self.takesFocus = takesFocus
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
        .onAppear { if takesFocus { isFocused = true } }
        .onChange(of: takesFocus) { _, takes in if takes { isFocused = true } }
        .onChange(of: store.displayedPosition.board, initial: true) { model.syncPosition() }
        .onChange(of: store.pendingPromotion) { model.promotionIndex = 0 }
        .onChange(of: store.game.moves.count) { old, new in announceMove(old, new) }
        .onChange(of: store.lastEvent?.id) { announceEvent() }
        .onChange(of: store.reviews.count) { old, new in if new == old + 1 { announceReview() } }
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

    // MARK: VoiceOver duyuruları

    /// Rakibin hamlesi. Oyunu bitiren hamleyi sonuç duyurusu söyler.
    private func announceMove(_ old: Int, _ new: Int) {
        guard new > old, store.isDuel || store.result == nil, let move = rivalMove else { return }
        BoardSpeech.announce(move)
    }

    /// Bulmaca, ipucu ve oyun sonu. Gerçek rakip masasında bunları masa kendi duyurur.
    private func announceEvent() {
        guard !store.isDuel, let event = store.lastEvent?.event else { return }
        switch event {
        case .hint:
            guard let hint = store.hint else { return }
            let position = store.game.position
            BoardSpeech.announce("İpucu: " + BoardSpeech.describe(hint, from: position, to: position.applying(hint)))
        case .puzzleSolved: BoardSpeech.announce("Çözdün! Eline sağlık.")
        case .puzzleFailed: BoardSpeech.announce("Bu değil. Bir daha dene.")
        case .win, .loss, .draw:
            guard let result = store.result else { return }
            let last = store.game.declared == nil ? rivalMove.map { $0 + ". " } ?? "" : ""
            BoardSpeech.announce(last + BoardSpeech.outcome(result, for: store.playerColor))
        default: break
        }
    }

    /// Koçun uyarısı rakibin hamlesinin sözünü kesmez, sırasını bekler.
    private func announceReview() {
        guard !store.isDuel, settings.coachOn, let index = store.reviews.keys.max(), let review = store.reviews[index],
              [.inaccuracy, .mistake, .blunder].contains(review.quality), store.game.moves.indices.contains(index) else { return }
        let move = BoardSpeech.describe(store.game.moves[index], from: store.game.positions[index], to: store.game.positions[index + 1])
        BoardSpeech.announce("\(review.quality.title): \(move). \(review.text(detailed: settings.coachDetailOn))", queued: true)
    }

    /// Son hamleyi rakip yaptıysa okunuşu
    private var rivalMove: String? {
        guard let move = store.game.lastMove else { return nil }
        let before = store.game.positions[store.game.moves.count - 1]
        return before.sideToMove == store.playerColor ? nil : BoardSpeech.describe(move, from: before, to: store.game.position)
    }
}
