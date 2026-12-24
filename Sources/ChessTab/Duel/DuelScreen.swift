import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Gerçek rakiple oynanan masa.
@MainActor struct DuelScreen: View {
    let link: DuelLink
    let hub: DuelHub
    let settings: AppSettings
    let panel: PanelState
    let navigate: (Screen) -> Void

    @State private var card: DuelCardState
    @State private var celebrations = 0
    @State private var isLeaving = false
    @FocusState private var hasFocus: Bool
    @FocusState private var boardHasFocus: Bool
    @Environment(\.boardTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(link: DuelLink, hub: DuelHub, settings: AppSettings, panel: PanelState, navigate: @escaping (Screen) -> Void) {
        self.link = link
        self.hub = hub
        self.settings = settings
        self.panel = panel
        self.navigate = navigate
        let isOver = link.session.state.game != nil && link.session.store.result != nil
        _card = State(initialValue: DuelCardState(game: link.session.state.game?.number ?? 0, isVisible: isOver, isShown: isOver))
    }

    private var session: DuelSession { link.session }
    private var store: GameStore { link.session.store }
    private var hasBoard: Bool { session.state.game != nil }
    private var boardSize: CGFloat { CGFloat(settings.boardSize) }

    var body: some View {
        VStack(spacing: Gap.s) {
            header
                .frame(height: PanelMetrics.header)
                .background(WindowDragHandle())
            message.frame(height: PanelMetrics.message)
            if hasBoard { table } else { waiting }
        }
        .overlay { CelebrationView(trigger: celebrations).allowsHitTesting(false) }
        .focusable()
        .focusEffectDisabled()
        .focused($hasFocus)
        .onKeyPress(.leftArrow) { store.stepBack(); return .handled }
        .onKeyPress(.rightArrow) { store.stepForward(); return .handled }
        // Odak henüz tahtada değilse ilk basış onu tahtaya geçirir.
        .onKeyPress(keys: [.upArrow, .downArrow]) { _ in
            guard hasBoard, !boardHasFocus else { return .ignored }
            boardHasFocus = true
            return .handled
        }
        .onAppear { takeFocus() }
        .onChange(of: hasBoard) { _, _ in takeFocus() }
        .onChange(of: panel.isVisible, initial: true) { _, visible in session.isWatched = visible }
        .onDisappear { session.isWatched = false }
        .onChange(of: store.lastEvent?.id) { _, _ in
            if store.lastEvent?.event == .win { celebrations += 1 }
        }
        .task(id: outcome) { await presentResult() }
    }

    /// Tahta odaktayken ↑/↓ klavye imlecini açar; tahtanın almadığı ←/→ dıştaki görünüme düşer.
    private func takeFocus() {
        hasFocus = true
        guard hasBoard else { return }
        Task { @MainActor in boardHasFocus = true }
    }

    // MARK: Başlık

    private var header: some View {
        HStack(spacing: Gap.xs) {
            IconButton(symbol: "chevron.left", label: "Masalara dön") { navigate(.tables) }
                .keyboardShortcut(.cancelAction)
            identity.allowsHitTesting(false)
            Spacer(minLength: Gap.xs)
            IconButton(symbol: panel.isPinned ? "pin.fill" : "pin",
                       label: panel.isPinned ? "Sabitlemeyi kaldır (⌘P)" : "Sabitle (⌘P)",
                       isActive: panel.isPinned) { panel.togglePin() }
            menu
        }
    }

    @ViewBuilder private var identity: some View {
        HStack(spacing: Gap.s + 2) {
            Group {
                if let nick = session.rivalNick {
                    NickAvatar(nick: nick, size: 38)
                } else {
                    AvatarView(colors: ["8A8A8A", "4A4A4A"], symbol: "envelope.fill", size: 38)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if session.isRivalOnline { OnlineDot().offset(x: 2, y: 2) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: session.rivalNick ?? "Boş sandalye")
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.text)
                Text(verbatim: presence)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.secondaryText)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    private var presence: String {
        if session.isWaitingForRival { return session.summary }
        if session.isRivalGone { return "Masadan kalktı" }
        return session.isRivalOnline ? "Masada" : "Şu an çevrimdışı"
    }

    private var menu: some View {
        Menu {
            Button("Tahtayı çevir") { store.manualFlip.toggle() }.disabled(!hasBoard)
            Button("PGN kopyala") { PanelText.copy(session.pgn(myNick: hub.nick)) }.disabled(store.game.moves.isEmpty)
            Divider()
            Button("Masadan kalk…") { isLeaving = true }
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

    // MARK: Durum satırı

    private var message: some View {
        ZStack(alignment: .leading) {
            if isLeaving {
                HStack(spacing: Gap.s) {
                    Text(verbatim: leavingText)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Vazgeç") { isLeaving = false }
                        .buttonStyle(CompactButtonStyle()).frame(width: 72)
                    Button("Kalk") {
                        hub.leave(link.id)
                        navigate(.tables)
                    }
                    .buttonStyle(CompactButtonStyle(prominent: true)).frame(width: 60)
                }
            } else if let problem = session.problem {
                status(problem, isWarning: true)
            } else if session.hasDrawOffer, store.isLive {
                // Laf öneriyi örtmesin: hamle yapmak öneriyi geri çevirir.
                HStack(spacing: Gap.s) {
                    status("\(session.rivalNick ?? "Rakibin") beraberlik öneriyor.")
                    Button("Oynayalım") { session.answerDraw(accept: false) }
                        .buttonStyle(CompactButtonStyle()).frame(width: 84)
                    Button("Kabul") { session.answerDraw(accept: true) }
                        .buttonStyle(CompactButtonStyle(prominent: true)).frame(width: 66)
                }
            } else if let remark = session.remark {
                SpeechBubble(text: remark).id(remark).transition(.opacity)
            } else {
                status(statusText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.2), value: session.remark)
        .animation(.easeOut(duration: 0.2), value: isLeaving)
    }

    private var leavingText: String {
        if session.isRunning, !store.game.moves.isEmpty { return "Süren oyunu terk etmiş sayılırsın. Kalkıyor musun?" }
        if session.problem != nil || !session.isWaitingForRival { return "Masa ve skor silinir. Kalkıyor musun?" }
        return session.isGuest || session.kind == .stranger ? "Masa listenden silinir. Vazgeçiyor musun?" : "Davet kodu geçersiz olur. Vazgeçiyor musun?"
    }

    private func status(_ text: String, isWarning: Bool = false) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12.5))
            .foregroundStyle(isWarning ? MoveQuality.mistake.panelTint(isDark: theme.isDark) : theme.secondaryText)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusText: String {
        if link.status == .offline {
            return session.isSettled || session.isWaitingForRival ? "Bağlantı yok, yeniden deneniyor." : "Bağlantı yok. Hamlen bağlanınca gönderilecek."
        }
        // Başlıkta ve masanın ortasında zaten yazıyor.
        if session.isWaitingForRival { return "" }
        if !store.isLive { return "Geçmişe bakıyorsun: \(store.ply)/\(store.game.moves.count)" }
        if session.isRivalGone { return "Rakibin masadan kalktı." }
        if store.result != nil {
            if session.isRematchAsked { return "Rövanş istiyor." }
            return session.wantsRematch ? "Rövanş istedin, cevabı bekleniyor." : "Oyun bitti."
        }
        if store.premove != nil { return "Ön hamlen hazır, sıra sana gelince oynanacak." }
        if session.isMyTurn { return store.displayedPosition.isCheck ? "Şah! Sıra sende." : "Sıra sende." }
        return session.hasOfferedDraw ? "Beraberlik önerdin. Sıra rakibinde." : "Sıra rakibinde."
    }

    // MARK: Boş sandalye

    private var waiting: some View {
        VStack(spacing: Gap.l) {
            Spacer(minLength: 0)
            if session.problem == nil {
                WaitingGlass(size: 64, isVisible: panel.isVisible)
                    .frame(width: 64, height: 72)
            }
            Text(verbatim: waitingTitle)
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if session.problem != nil || session.kind == .stranger {
                EmptyView()
            } else if session.isGuest {
                DuelNote(link.status == .online
                    ? "Masaya oturdun; arkadaşının daveti henüz ulaşmamış. O bağlanınca oyun kendiliğinden başlar. Paneli kapatabilirsin, menü çubuğunda haber verilir."
                    : "Bağlantı kurulunca masaya oturacaksın. Kodu yeniden girmen gerekmez.")
            } else {
                Text(verbatim: session.code.text)
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.text)
                    .textSelection(.enabled)
                    .multilineTextAlignment(.center)
                    .padding(Gap.m)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.accent.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(theme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                HStack(spacing: Gap.s) {
                    CopyButton(title: "Daveti kopyala") { session.code.invitation }
                    CopyButton(title: "Yalnız kodu") { session.code.text }
                }
                DuelNote("Bu kod yalnız bir arkadaşın içindir ve ilk giren oturur. Paneli kapatabilirsin; arkadaşın gelince menü çubuğunda haber verilir.")
            }
            Spacer(minLength: 0)
            Button(session.problem == nil ? "Vazgeç" : "Masadan kalk") { isLeaving = true }
                .buttonStyle(CompactButtonStyle())
        }
        .padding(.horizontal, Gap.s)
        .frame(maxHeight: .infinity)
    }

    private var waitingTitle: String {
        if session.problem != nil { return "Bu masada oynanamıyor" }
        if session.kind == .stranger { return "Rakibin masaya geliyor…" }
        guard session.isGuest else { return "Masan hazır, arkadaşını çağır" }
        return link.status == .online ? "Arkadaşın bekleniyor" : "Masaya bağlanılıyor…"
    }

    // MARK: Tahta

    @ViewBuilder private var table: some View {
        CapturedPieces(store: store, setID: settings.pieceSetID, color: store.bottomColor.opposite)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: PanelMetrics.captured)
        BoardView(store: store, settings: settings, size: boardSize)
            .focused($boardHasFocus)
            .frame(width: boardSize, height: boardSize)
            .overlay { resultOverlay }
        CapturedPieces(store: store, setID: settings.pieceSetID, color: store.bottomColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: PanelMetrics.captured)
        ScoreLine(session: session, nick: hub.nick)
            .frame(height: PanelMetrics.coachHeight(settings))
        VStack(spacing: Gap.xs) {
            MoveStrip(store: store, showsQuality: false)
                .frame(height: PanelMetrics.strip)
            TimeMachineBar(store: store, showsGraph: false)
                .frame(height: PanelMetrics.scrubber)
        }
        DuelActions(session: session)
            .frame(height: PanelMetrics.actions)
    }

    // MARK: Sonuç

    private struct Outcome: Equatable { let game: Int; let result: GameResult? }
    private var outcome: Outcome { Outcome(game: session.state.game?.number ?? 0, result: hasBoard ? store.result : nil) }

    private func presentResult() async {
        let outcome = outcome
        guard outcome.result != nil else {
            card = DuelCardState(game: outcome.game, isVisible: false, isShown: false)
            return
        }
        guard !card.isShown || card.game != outcome.game else { return }
        card = DuelCardState(game: outcome.game, isVisible: false, isShown: true)
        // Son hamlenin tahtada görülmesine izin ver.
        try? await Task.sleep(for: .seconds(1.1))
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.2)) { card.isVisible = true }
    }

    @ViewBuilder private var resultOverlay: some View {
        if card.isVisible, store.isLive, let result = store.result {
            DuelResultCard(session: session, result: result) {
                withAnimation(.easeOut(duration: 0.2)) { card.isVisible = false }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
    }
}

struct DuelCardState {
    var game: Int
    var isVisible: Bool
    /// Bu oyunun kartı bir kez gösterildi
    var isShown: Bool
}

@MainActor private struct ScoreLine: View {
    let session: DuelSession
    let nick: String
    @Environment(\.boardTheme) private var theme

    var body: some View {
        HStack(spacing: Gap.s) {
            NickAvatar(nick: nick, size: 24)
            Text(verbatim: nick)
                .font(.system(size: 13, weight: .semibold, design: .serif))
                .foregroundStyle(theme.text)
            Text(verbatim: session.myColor == .white ? "· beyaz" : "· siyah")
                .font(.system(size: 12))
                .foregroundStyle(theme.secondaryText)
            Spacer(minLength: Gap.xs)
            if session.gamesPlayed > 0 {
                Text(verbatim: score)
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryText)
                    .layoutPriority(1)
            }
        }
        .lineLimit(1)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var score: String {
        let base = "Sen \(session.myWins) · Rakip \(session.rivalWins)"
        return session.state.draws > 0 ? base + " · Berabere \(session.state.draws)" : base
    }
}

@MainActor private struct DuelActions: View {
    let session: DuelSession
    @State private var isResigning = false

    var body: some View {
        HStack(spacing: Gap.s - 2) {
            if !session.isRunning {
                if !session.isRivalGone, session.problem == nil { RematchButton(session: session) }
                remarks
            } else if isResigning {
                Button { isResigning = false; session.resign() } label: { Label("Terk et", systemImage: "flag.fill") }
                    .buttonStyle(CompactButtonStyle(prominent: true))
                Button { isResigning = false } label: { Label("Vazgeç", systemImage: "xmark") }
                    .buttonStyle(CompactButtonStyle())
            } else {
                remarks
                Button { session.offerDraw() } label: { Label("Berabere", systemImage: "equal.circle") }
                    .buttonStyle(CompactButtonStyle())
                    .disabled(!session.canOfferDraw)
                    .help("Rakibine beraberlik öner")
                Button { isResigning = true } label: { Label("Terk et", systemImage: "flag") }
                    .buttonStyle(CompactButtonStyle())
                    .disabled(session.store.game.moves.isEmpty)
                    .help("Oyunu terk et: kaybetmiş sayılırsın")
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isResigning)
        .onChange(of: session.isRunning) { _, _ in isResigning = false }
    }

    private var remarks: some View {
        Menu {
            ForEach(Array(DuelRemark.lines.enumerated()), id: \.offset) { item in
                Button(item.element) { session.say(item.offset) }
            }
        } label: {
            Label("Laf at", systemImage: "bubble.left")
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(CompactButtonStyle())
        .disabled(session.isRivalGone || session.problem != nil)
        .help("Rakibine hazır bir söz söyle")
    }
}

@MainActor private struct RematchButton: View {
    let session: DuelSession

    var body: some View {
        Button { session.askRematch() } label: {
            Label(session.wantsRematch ? "Cevap bekleniyor" : session.isRematchAsked ? "Rövanşı kabul et" : "Rövanş",
                  systemImage: "arrow.2.squarepath")
        }
        .buttonStyle(CompactButtonStyle(prominent: true))
        .disabled(session.wantsRematch)
        .help("Aynı rakiple, renkleri değiştirerek")
    }
}

@MainActor private struct DuelResultCard: View {
    let session: DuelSession
    let result: GameResult
    let dismiss: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.background.opacity(0.5))
                .onTapGesture(perform: dismiss)
            VStack(spacing: Gap.m) {
                VStack(spacing: Gap.xs) {
                    Text(verbatim: title)
                        .font(.system(size: 28, weight: .bold, design: .serif))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: reason)
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                HStack(spacing: 0) {
                    Figure(value: "\(session.myWins)", caption: "sen")
                    Figure(value: "\(session.state.draws)", caption: "berabere")
                    Figure(value: "\(session.rivalWins)", caption: "rakip")
                }
                if !session.isRivalGone { RematchButton(session: session) }
            }
            .overlay(alignment: .topTrailing) {
                IconButton(symbol: "xmark", label: "Tahtaya bak", action: dismiss)
                    .offset(x: Gap.s, y: -Gap.s)
            }
            .padding(Gap.l)
            .frame(width: 284)
            .background(shape.fill(theme.background))
            .overlay(shape.strokeBorder(theme.accent.opacity(0.55), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }
    private var isMine: Bool { result.winner == session.myColor }

    private var title: String { result.winner == nil ? "Berabere" : isMine ? "Kazandın!" : "Kaybettin" }

    private var reason: String {
        let name = session.rivalNick ?? "Rakibin"
        switch result {
        case .checkmate: return isMine ? "Şah mat. Eline sağlık!" : "Şah mat. Bu eli \(name) aldı."
        case .resignation: return isMine ? "\(name) oyunu terk etti." : "Oyunu terk ettin."
        case .draw(let reason):
            switch reason {
            case .stalemate: return "Pat: şah tehdit altında değil ama oynanacak hamle yok."
            case .repetition: return "Aynı konum üç kez tekrarlandı."
            case .fiftyMoves: return "Elli hamle kuralı: taş alınmadı, piyon sürülmedi."
            case .insufficientMaterial: return "Mat etmeye yetecek taş kalmadı."
            case .agreement: return "Beraberlikte anlaştınız."
            }
        }
    }
}
