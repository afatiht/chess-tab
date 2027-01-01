import AppKit
import ChessCore
import ChessPlay
import SwiftUI

@MainActor struct GameScreen: View {
    let store: GameStore
    let settings: AppSettings
    let panel: PanelState
    @Binding var resultCard: ResultCardState
    let navigate: (Screen) -> Void

    var body: some View {
        VStack(spacing: Gap.s) {
            PanelHeader(store: store, panel: panel, navigate: navigate)
                .frame(height: PanelMetrics.header)
                .background(WindowDragHandle())
            MessageSlot(store: store)
                .frame(height: PanelMetrics.message)
            HStack(spacing: Gap.s) {
                CapturedPieces(store: store, setID: settings.pieceSetID, color: store.bottomColor.opposite)
                Spacer(minLength: 0)
                OpeningLabel(name: store.mode == .match ? store.openingName : nil)
            }
            .frame(height: PanelMetrics.captured)
            boardRow
            HStack(spacing: Gap.s) {
                CapturedPieces(store: store, setID: settings.pieceSetID, color: store.bottomColor)
                Spacer(minLength: 0)
                if settings.coachOn, store.mode == .match, let accuracy = store.accuracy {
                    AccuracyLabel(accuracy: accuracy)
                }
            }
            .frame(height: PanelMetrics.captured)
            CoachLine(store: store, settings: settings)
                .frame(height: PanelMetrics.coachHeight(settings))
            VStack(spacing: Gap.xs) {
                MoveStrip(store: store, showsQuality: settings.coachOn)
                    .frame(height: PanelMetrics.strip)
                TimeMachineBar(store: store, showsGraph: settings.coachOn && store.mode == .match)
                    .frame(height: PanelMetrics.scrubber)
            }
            ActionRow(store: store, navigate: navigate)
                .frame(height: PanelMetrics.actions)
        }
        // Odak tahtadadır; tahtada gezinilmiyorken ←/→ buraya kadar gelir ve geçmişte dolaşır.
        .onKeyPress(.leftArrow) { store.stepBack(); return .handled }
        .onKeyPress(.rightArrow) { store.stepForward(); return .handled }
    }

    private var boardRow: some View {
        HStack(spacing: Gap.s) {
            BoardView(store: store, settings: settings, size: CGFloat(settings.boardSize), takesFocus: panel.isVisible)
                .frame(width: CGFloat(settings.boardSize), height: CGFloat(settings.boardSize))
                .overlay { gameOverOverlay }
            if settings.showEvalBar {
                EvalBar(store: store)
                    .frame(width: PanelMetrics.evalBar, height: CGFloat(settings.boardSize))
                    .opacity(store.mode == .match ? 1 : 0)
                    .accessibilityHidden(store.mode != .match)
            }
        }
    }

    @ViewBuilder private var gameOverOverlay: some View {
        if resultCard.isVisible, store.mode == .match, store.isLive, let result = store.result {
            GameOverCard(store: store, result: result,
                         newGame: { navigate(.newGame) },
                         openStats: { navigate(.stats) },
                         dismiss: { withAnimation(.easeOut(duration: 0.2)) { resultCard.isVisible = false } })
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
    }
}

// MARK: Başlık

@MainActor private struct PanelHeader: View {
    let store: GameStore
    let panel: PanelState
    let navigate: (Screen) -> Void

    var body: some View {
        HStack(spacing: Gap.xs) {
            identity.allowsHitTesting(false)
            Spacer(minLength: Gap.xs)
            TeaGlassView(isBrewing: store.isThinking, size: 30)
                .frame(width: 30, height: 34)
                .opacity(store.isThinking ? 1 : 0)
                .animation(.easeInOut(duration: 0.3), value: store.isThinking)
                .help("Rakibin düşünüyor")
                .accessibilityLabel("Rakibin düşünüyor")
                .accessibilityHidden(!store.isThinking)
            if let duels = panel.duels, duels.hasNews || duels.turnCount > 0 {
                IconButton(symbol: "person.2.fill",
                           label: duels.headline?.text ?? "Gerçek rakibinle masada sıra sende", isActive: true) {
                    navigate(duels.headline.map { .duel($0.id) } ?? .tables)
                }
            }
            if let sync = panel.sync { SyncIndicator(sync: sync) { navigate(.settings) } }
            IconButton(symbol: "square.grid.3x3", label: "Sudoku’ya geç") { navigate(.sudoku) }
            IconButton(symbol: panel.isPinned ? "pin.fill" : "pin",
                       label: panel.isPinned ? "Sabitlemeyi kaldır (⌘P)" : "Sabitle (⌘P)",
                       isActive: panel.isPinned) { panel.togglePin() }
            PanelMenu(store: store, navigate: navigate)
        }
    }

    @ViewBuilder private var identity: some View {
        if case .puzzle(let puzzle) = store.mode {
            IdentityLabel(colors: ["D9A441", "8C4A1F"], symbol: "puzzlepiece.fill",
                          name: DailyPuzzleInfo(store: store).puzzle.id == puzzle.id ? "Günün bulmacası" : "Bulmaca",
                          detail: puzzle.goal, rating: nil)
        } else {
            IdentityLabel(colors: store.opponent.colors, symbol: store.opponent.symbol,
                          name: store.opponent.name, detail: store.opponent.title, rating: store.opponent.rating)
        }
    }
}

@MainActor struct IdentityLabel: View {
    let colors: [String]
    let symbol: String
    let name: String
    let detail: String
    let rating: Int?
    @Environment(\.boardTheme) private var theme

    var body: some View {
        HStack(spacing: Gap.s + 2) {
            AvatarView(colors: colors, symbol: symbol, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name)
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.text)
                HStack(spacing: Gap.xs) {
                    Text(verbatim: detail)
                    if let rating {
                        Text(verbatim: "· \(rating)").monospacedDigit().layoutPriority(1)
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(theme.secondaryText)
            }
            .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rating.map { "\(name), \(detail), puanı \($0)" } ?? "\(name), \(detail)")
    }
}

@MainActor private struct PanelMenu: View {
    let store: GameStore
    let navigate: (Screen) -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Menu {
            Button("Yeni oyun…") { navigate(.newGame) }
            Button("Gerçek rakip…") { navigate(.tables) }
            Button("Günün bulmacası") {
                let puzzle = DailyPuzzleInfo(store: store).puzzle
                if store.mode != .puzzle(puzzle) { store.startPuzzle(puzzle) }
            }
            Button("Defter ve istatistikler") { navigate(.stats) }
            Divider()
            Button("Sudoku’ya geç") { navigate(.sudoku) }
            Divider()
            Button("PGN kopyala") { PanelText.copy(store.pgn) }
                .disabled(store.mode != .match || store.game.moves.isEmpty)
            Button("Konumu kopyala (FEN)") { PanelText.copy(store.fen) }
            Divider()
            Button("Ayarlar…") { navigate(.settings) }
            Button("ChessTab’dan çık") { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.text)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Menü")
        .accessibilityLabel("Menü")
    }
}

// MARK: Konuşma balonu ve durum satırı

@MainActor private struct MessageSlot: View {
    let store: GameStore
    @Environment(\.boardTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            if store.mode != .match {
                puzzleStatus.transition(.opacity)
            } else if let speech = store.speech {
                SpeechBubble(text: speech)
                    .id(speech)
                    .transition(bubbleTransition)
            } else {
                statusText(status).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.25), value: store.speech)
        .animation(.easeOut(duration: 0.25), value: store.puzzleStatus)
    }

    private var bubbleTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.92, anchor: .topLeading)), removal: .opacity)
    }

    private func statusText(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12.5))
            .foregroundStyle(theme.secondaryText)
            .lineLimit(2)
    }

    private var status: String {
        if !store.isLive { return "Geçmişe bakıyorsun: \(store.ply)/\(store.game.moves.count)" }
        if store.result != nil { return "Oyun bitti." }
        if store.isThinking { return "Rakibin düşünüyor…" }
        if !store.isPlayerTurn { return "Sıra rakibinde." }
        return store.displayedPosition.isCheck ? "Şah! Sıra sende." : "Sıra sende."
    }

    private var puzzleStatus: some View {
        HStack(spacing: Gap.s) {
            Image(systemName: puzzleSymbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(puzzleTint)
            Text(verbatim: puzzleText)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.text)
                .lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }

    private var puzzleSymbol: String {
        switch store.puzzleStatus {
        case .solving: return "eye"
        case .wrong: return "xmark.circle.fill"
        case .solved: return "checkmark.seal.fill"
        }
    }
    private var puzzleTint: Color {
        switch store.puzzleStatus {
        case .solving: return theme.secondaryText
        case .wrong: return MoveQuality.blunder.panelTint(isDark: theme.isDark)
        case .solved: return MoveQuality.best.panelTint(isDark: theme.isDark)
        }
    }
    private var puzzleText: String {
        switch store.puzzleStatus {
        case .solving: return "En güçlü hamleyi bul."
        case .wrong: return "Bu değil. Bir daha dene."
        case .solved:
            let streak = DailyPuzzleInfo(store: store).streak
            return streak > 1 ? "Çözdün! \(streak) gündür aralıksız." : "Çözdün! Eline sağlık."
        }
    }
}

@MainActor struct SpeechBubble: View {
    let text: String
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 12.5, design: .serif))
            .italic()
            .foregroundStyle(theme.text)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, Gap.m)
            .padding(.vertical, 3)
            .frame(maxHeight: .infinity)
            .background(BubbleShape().fill(theme.surface))
            .overlay(BubbleShape().stroke(theme.text.opacity(0.14), lineWidth: 1))
            .help(text)
            .accessibilityLabel("Rakibin diyor ki: \(text)")
    }
}

/// Kuyruğu yukarıdaki avatara uzanan balon.
private struct BubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: 10, style: .continuous)
        var tail = Path()
        tail.move(to: CGPoint(x: rect.minX + 13, y: rect.minY + 1))
        tail.addLine(to: CGPoint(x: rect.minX + 18, y: rect.minY - 5))
        tail.addLine(to: CGPoint(x: rect.minX + 24, y: rect.minY + 1))
        tail.closeSubpath()
        path = path.union(tail)
        return path
    }
}

// MARK: Alınan taşlar, açılış, isabet

@MainActor struct CapturedPieces: View {
    let store: GameStore
    let setID: String
    /// Taşları alan taraf
    let color: PieceColor
    @Environment(\.boardTheme) private var theme

    var body: some View {
        let pieces = captured
        let lead = store.mode == .match ? materialLead : 0
        // Koyu temada siyah taşlar zeminde seçilmez; altlarına tahtanın açık karesinden bir şerit konur.
        let needsStrip = theme.isDark && color == .white && !pieces.isEmpty
        HStack(spacing: Gap.xs) {
            HStack(spacing: -7) {
                ForEach(Array(pieces.enumerated()), id: \.offset) { item in
                    PieceView(piece: item.element, setID: setID, size: 18)
                }
            }
            .padding(.horizontal, needsStrip ? 5 : 0)
            .background { if needsStrip { Capsule().fill(theme.lightSquare.opacity(0.65)) } }
            if lead > 0 {
                Text(verbatim: "+\(lead)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(count: pieces.count, lead: lead))
        .accessibilityHidden(pieces.isEmpty && lead <= 0)
    }

    private var captured: [Piece] {
        let game = store.game
        return zip(game.moves.prefix(store.ply), game.positions)
            .compactMap { move, position in position.sideToMove == color ? position.capturedPiece(by: move) : nil }
            .sorted { $0.kind.rawValue > $1.kind.rawValue }
    }

    private var materialLead: Int {
        store.displayedPosition.board.reduce(0) { sum, piece in
            guard let piece else { return sum }
            return sum + (piece.color == color ? piece.kind.value : -piece.kind.value)
        }
    }

    private func label(count: Int, lead: Int) -> String {
        let base = "\(PanelText.colorName(color)) \(count) taş aldı"
        return lead > 0 ? base + ", \(lead) puan önde" : base
    }
}

@MainActor private struct OpeningLabel: View {
    let name: String?
    @Environment(\.boardTheme) private var theme

    var body: some View {
        if let name {
            Text(verbatim: name)
                .font(.system(size: 11.5, design: .serif))
                .italic()
                .foregroundStyle(theme.secondaryText)
                .lineLimit(1)
                .truncationMode(.middle)
                .help("Açılış: \(name)")
                .accessibilityLabel("Açılış: \(name)")
        }
    }
}

@MainActor private struct AccuracyLabel: View {
    let accuracy: Double
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Text(verbatim: "İsabet %\(Int(accuracy.rounded()))")
            .font(.system(size: 11.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(theme.secondaryText)
            .fixedSize()
            .help("Hamlelerinin en iyi hamlelere yakınlığı")
    }
}

// MARK: Değerlendirme çubuğu

@MainActor private struct EvalBar: View {
    let store: GameStore
    @Environment(\.boardTheme) private var theme

    var body: some View {
        let bottomShare = share
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                fill(for: store.bottomColor.opposite)
                fill(for: store.bottomColor)
                    .frame(height: geometry.size.height * bottomShare)
                Rectangle()
                    .fill(theme.accent)
                    .frame(height: 2)
                    .offset(y: -geometry.size.height / 2 + 1)
            }
        }
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(theme.text.opacity(0.25), lineWidth: 0.5))
        .animation(.easeInOut(duration: 0.6), value: bottomShare)
        .help(description)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Değerlendirme")
        .accessibilityValue(description)
    }

    private func fill(for color: PieceColor) -> Color {
        color == .white ? Color(white: 0.94) : Color(white: 0.17)
    }

    /// Gösterilen konumun beyaz gözünden değeri; geçmişte en yakın değerlendirme.
    private var centipawns: Int {
        if store.isLive { return store.evaluation }
        for index in stride(from: store.ply - 1, through: 0, by: -1) {
            if let review = store.reviews[index] { return review.evaluation }
        }
        let position = store.displayedPosition
        let score = ChessEngine.evaluate(position)
        return position.sideToMove == .white ? score : -score
    }

    private var share: CGFloat {
        var white = Coach.winProbability(centipawns)
        if store.isLive, let result = store.result {
            white = result.winner.map { $0 == .white ? 1.0 : 0.0 } ?? 0.5
        }
        let clamped = min(1, max(0, white))
        return CGFloat(store.bottomColor == .white ? clamped : 1 - clamped)
    }

    private var description: String {
        if store.isLive, let result = store.result {
            return result.winner.map { "\(PanelText.colorName($0)) kazandı" } ?? "Berabere"
        }
        return PanelText.evaluation(centipawns)
    }
}

// MARK: Koç

@MainActor private struct CoachLine: View {
    let store: GameStore
    let settings: AppSettings
    @Environment(\.boardTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: Gap.s) {
            if let note {
                Image(systemName: note.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 22)
                message(note.text)
            } else if let (index, review) = shownReview {
                QualityBadge(quality: review.quality)
                reviewText(index: index, review: review)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func message(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12))
            .foregroundStyle(theme.secondaryText)
            .lineLimit(lineLimit)
    }

    /// Satırın yüksekliğine sığan satır sayısı.
    private var lineLimit: Int { PanelMetrics.coachHeight(settings) > PanelMetrics.coach ? 4 : 2 }

    private func reviewText(index: Int, review: MoveReview) -> some View {
        let san = index < store.game.sans.count ? turkishSAN(store.game.sans[index]) : ""
        let title = Text(verbatim: "\(san) · \(review.quality.title). ")
            .fontWeight(.semibold)
            .foregroundColor(theme.text)
        let text = review.text(detailed: settings.coachDetailOn)
        let comment = Text(verbatim: text).foregroundColor(theme.secondaryText)
        return (title + comment)
            .font(.system(size: 12))
            .lineLimit(lineLimit)
            .minimumScaleFactor(0.88)
            .help(text)
    }

    /// Koç yorumunun yerine geçen anlık bilgi.
    private var note: (symbol: String, text: String)? {
        if store.isHinting { return ("lightbulb", "Koç tahtaya bakıyor…") }
        if store.isLive, let hint = store.hint {
            let position = store.displayedPosition
            let words = settings.coachDetailOn ? MoveWords.describe(hint, in: position) : turkishSAN(position.san(hint))
            return ("lightbulb.fill", "İpucu: \(words)")
        }
        if store.isLive, store.premove != nil {
            return ("forward.fill", "Ön hamlen hazır, sıra sana gelince oynanacak.")
        }
        if store.mode == .match, store.game.moves.isEmpty {
            return ("hand.tap", "Oynamak için bir taşa tıkla ya da onu sürükle.")
        }
        return nil
    }

    /// Gösterilen konumdaki son oyuncu hamlesinin değerlendirmesi.
    private var shownReview: (Int, MoveReview)? {
        guard settings.coachOn, store.mode == .match else { return nil }
        for index in [store.ply - 1, store.ply - 2] {
            if let review = store.reviews[index] { return (index, review) }
        }
        return nil
    }
}

@MainActor private struct QualityBadge: View {
    let quality: MoveQuality
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Text(verbatim: quality.symbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(theme.isDark ? Color.black.opacity(0.85) : Color.white)
            .frame(width: 22, height: 22)
            .background(Circle().fill(quality.panelTint(isDark: theme.isDark)))
            .accessibilityHidden(true)
    }
}

// MARK: Eylemler

@MainActor private struct ActionRow: View {
    let store: GameStore
    let navigate: (Screen) -> Void
    @State private var isEnding = false

    var body: some View {
        HStack(spacing: Gap.s - 2) {
            if store.mode != .match {
                puzzleActions
            } else if store.result != nil {
                finishedActions
            } else if isEnding {
                endingActions
            } else {
                matchActions
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isEnding)
        .onChange(of: store.result) { _, _ in isEnding = false }
        .onChange(of: store.game.moves.isEmpty) { _, isEmpty in if isEmpty { isEnding = false } }
    }

    @ViewBuilder private var matchActions: some View {
        undoButton
        hintButton
        action("Bitir", "flag", help: "Beraberlik öner veya oyunu terk et") { isEnding = true }
            .disabled(store.game.moves.isEmpty)
        flipButton
    }

    @ViewBuilder private var endingActions: some View {
        action("Terk et", "flag.fill", help: "Oyunu terk et: kaybetmiş sayılırsın") {
            isEnding = false
            store.resign()
        }
        // Ortada: "Bitir"e çift tıklama yanlışlıkla terk ettirmesin.
        action("Vazgeç", "xmark", help: "Oyuna devam et") { isEnding = false }
        action("Berabere", "equal.circle", help: "Rakibine beraberlik öner") {
            isEnding = false
            store.offerDraw()
            // Kabulü oyun sonu duyurusu söyler.
            if store.result == nil, let answer = store.speech { BoardSpeech.announce("Rakibin diyor ki: \(answer)") }
        }
    }

    @ViewBuilder private var finishedActions: some View {
        Button { store.rematch() } label: { Label("Rövanş", systemImage: "arrow.2.squarepath") }
            .buttonStyle(CompactButtonStyle(prominent: true))
            .help("Aynı rakiple, renkleri değiştirerek")
        action("Yeni oyun", "plus", help: "Rakip ve renk seç (⌘N)") { navigate(.newGame) }
        flipButton
    }

    @ViewBuilder private var puzzleActions: some View {
        if store.puzzleStatus == .wrong {
            Button { store.retryPuzzle() } label: { Label("Tekrar dene", systemImage: "arrow.counterclockwise") }
                .buttonStyle(CompactButtonStyle(prominent: true))
        } else {
            action("Baştan", "arrow.counterclockwise", help: "Bulmacaya baştan başla") { store.retryPuzzle() }
                .disabled(store.game.moves.isEmpty)
            hintButton
        }
        flipButton
        Button { store.exitPuzzle() } label: { Label("Maç", systemImage: "arrow.uturn.left") }
            .buttonStyle(CompactButtonStyle(prominent: store.puzzleStatus == .solved))
            .help("Bulmacadan çık, kaldığın maça dön")
    }

    private var undoButton: some View {
        action("Geri al", "arrow.uturn.backward", help: "Son hamleni geri al (⌘Z)") { store.undo() }
            .disabled(!store.canUndo)
    }
    private var hintButton: some View {
        action("İpucu", "lightbulb", help: "Koçtan bir hamle iste (⌘I)") { store.requestHint() }
            .disabled(!store.isPlayerTurn || !store.isLive || store.isHinting || store.hint != nil || store.pendingPromotion != nil)
    }
    private var flipButton: some View {
        action("Çevir", "arrow.up.arrow.down", help: "Tahtayı çevir (⌘F)") { store.manualFlip.toggle() }
    }

    private func action(_ title: String, _ symbol: String, help: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Label(title, systemImage: symbol) }
            .buttonStyle(CompactButtonStyle())
            .help(help)
    }
}

extension GameStore {
    /// Aynı rakip, ters renk.
    func rematch() {
        newGame(color: playerColor == .white ? .black : .white, opponent: opponent)
    }
}
