import ChessCore
import ChessPlay
import SwiftUI

/// Rakip ve renk seçimi.
@MainActor struct NewGameScreen: View {
    let store: GameStore
    let sudoku: SudokuStore
    let settings: AppSettings
    let duels: DuelHub?
    let navigate: (Screen) -> Void

    @State private var opponentID: String
    @AppStorage("colorChoice") private var colorChoice = ColorChoice.white
    @Environment(\.boardTheme) private var theme

    init(store: GameStore, sudoku: SudokuStore, settings: AppSettings, duels: DuelHub?, navigate: @escaping (Screen) -> Void) {
        self.store = store
        self.sudoku = sudoku
        self.settings = settings
        self.duels = duels
        self.navigate = navigate
        _opponentID = State(initialValue: store.opponent.id)
    }

    var body: some View {
        VStack(spacing: Gap.m) {
            ScreenHeader(title: "Müdavimler", back: { navigate(.game) }) {
                RankButton(rating: store.stats.rating) { navigate(.stats) }
            }
            // Listenin dışında: seçili rakibe kaydırınca gözden kaybolmasın.
            if let duels { DuelEntryCard(hub: duels) { navigate(.tables) } }
            opponentList
            footer
        }
    }

    private var opponentList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: Gap.s) {
                    DailyPuzzleCard(info: DailyPuzzleInfo(store: store)) { puzzle in
                        store.startPuzzle(puzzle)
                        navigate(.game)
                    }
                    SudokuEntryCard(store: sudoku) { navigate(.sudoku) }
                    ForEach(Opponent.all) { opponent in
                        OpponentCard(opponent: opponent,
                                     wins: store.stats.winsByOpponent[opponent.id] ?? 0,
                                     isMatched: opponent.id == matchedID,
                                     isSelected: opponent.id == opponentID) { opponentID = opponent.id }
                            .id(opponent.id)
                    }
                }
                .padding(1)
            }
            .onAppear {
                if opponentID != Opponent.all.first?.id { proxy.scrollTo(opponentID, anchor: .center) }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var footer: some View {
        VStack(spacing: Gap.s) {
            HStack(spacing: Gap.s) {
                ForEach(ColorChoice.allCases, id: \.self) { choice in
                    ColorTile(choice: choice, setID: settings.pieceSetID, isSelected: choice == colorChoice) {
                        colorChoice = choice
                    }
                }
            }
            if let abandonment = store.abandonment {
                Label(abandonment == .loss ? "Kaybettiğin oyunu bırakırsan yenilgi sayılacak." : "Rakibinle süren oyunun silinecek.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(MoveQuality.mistake.panelTint(isDark: theme.isDark))
                    .frame(maxWidth: .infinity)
            }
            Button(action: start) {
                Text(verbatim: "Masaya otur")
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Gap.xs)
            }
            .buttonStyle(ThemedButtonStyle(prominent: true))
            .keyboardShortcut(.defaultAction)
            .help("Yeni oyunu başlat")
        }
    }

    /// Oyuncunun puanına en yakın rakip.
    private var matchedID: String? {
        Opponent.all.min { abs($0.rating - store.stats.rating) < abs($1.rating - store.stats.rating) }?.id
    }

    private func start() {
        store.newGame(color: colorChoice, opponent: Opponent.with(id: opponentID))
        navigate(.game)
    }
}

/// Oyuncunun derecesi ve puanı; deftere açılır.
@MainActor private struct RankButton: View {
    let rating: Int
    let open: () -> Void
    @Environment(\.boardTheme) private var theme
    @State private var hovering = false

    var body: some View {
        let rank = Rank.of(rating).name
        // Dar pencerede kısalır.
        ViewThatFits(in: .horizontal) {
            button("\(rank) · \(rating) puan")
            button("\(rank) · \(rating)")
            button("\(rating) puan")
        }
    }

    private func button(_ text: String) -> some View {
        Button(action: open) {
            HStack(spacing: Gap.xs + 2) {
                RankAvatar(size: 22)
                Text(verbatim: text)
                    .font(.system(size: 12.5, weight: .semibold, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(theme.text)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
            }
            .fixedSize()
            .padding(.leading, 5)
            .padding(.trailing, Gap.s + 2)
            .padding(.vertical, 4)
            .background(Capsule().fill(theme.surface))
            .overlay(Capsule().strokeBorder(theme.text.opacity(hovering ? 0.28 : 0.10), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Gelişimin, geçmiş oyunların ve derecen")
    }
}

/// Gerçek rakiplere açılan kapı.
@MainActor private struct DuelEntryCard: View {
    let hub: DuelHub
    let open: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Button(action: open) {
            HStack(spacing: Gap.m) {
                AvatarView(colors: ["2F7F86", "14464F"], symbol: "person.2.fill", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Gerçek rakiple oyna")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.text)
                    Text(verbatim: detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
            }
            .padding(Gap.s + 2)
            .background(shape.fill(theme.accent.opacity(0.12)))
            .overlay(shape.strokeBorder(theme.accent.opacity(0.35), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    private var detail: String {
        if hub.turnCount > 0 { return hub.turnCount == 1 ? "Bir masada sıra sende" : "\(hub.turnCount) masada sıra sende" }
        return hub.tables.isEmpty ? "Arkadaşını davet et ya da rakip bul" : "\(hub.tables.count) masan var"
    }
}

/// Sudokuya açılan kapı.
@MainActor private struct SudokuEntryCard: View {
    let store: SudokuStore
    let open: () -> Void
    @Environment(\.boardTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: Gap.m) {
                AvatarView(colors: SudokuArt.colors, symbol: "square.grid.3x3.fill", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Sudoku")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.text)
                    Text(verbatim: detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
            }
            .padding(Gap.s + 2)
            .background(shape.fill(theme.surface))
            .overlay(shape.strokeBorder(theme.text.opacity(hovering ? 0.28 : 0.10), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    private var detail: String {
        if store.hasProgress { return "Yarım kalan bulmacan duruyor" }
        if !store.isDailySolved { return "Günün sudokusu seni bekliyor" }
        return "Satranca ara ver, bir bulmaca çöz"
    }
}

@MainActor private struct DailyPuzzleCard: View {
    let info: DailyPuzzleInfo
    let start: (Puzzle) -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Button { start(info.puzzle) } label: {
            HStack(spacing: Gap.m) {
                AvatarView(colors: ["D9A441", "8C4A1F"], symbol: info.isSolved ? "checkmark" : "puzzlepiece.fill", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Günün bulmacası")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.text)
                    Text(verbatim: info.isSolved ? "Bugünkünü çözdün, yarın yenisi gelecek." : info.puzzle.goal)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                trailing
            }
            .padding(Gap.s + 2)
            .background(shape.fill(theme.accent.opacity(0.12)))
            .overlay(shape.strokeBorder(theme.accent.opacity(0.35), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    @ViewBuilder private var trailing: some View {
        if info.streak > 0 {
            Label("\(info.streak) gün", systemImage: "flame.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(theme.accent)
                .fixedSize()
                .help("Aralıksız çözdüğün gün sayısı")
        } else {
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.secondaryText)
        }
    }
}

@MainActor private struct OpponentCard: View {
    let opponent: Opponent
    let wins: Int
    let isMatched: Bool
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.boardTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: select) {
            HStack(alignment: .top, spacing: Gap.m) {
                AvatarView(colors: opponent.colors, symbol: opponent.symbol, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    titleRow
                    Text(verbatim: opponent.bio)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(isSelected ? 4 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    tagRow
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
            }
            .padding(Gap.s + 2)
            .background(shape.fill(isSelected ? theme.accent.opacity(0.14) : theme.surface))
            .overlay(shape.strokeBorder(border, lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: isSelected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }
    private var border: Color {
        isSelected ? theme.accent : theme.text.opacity(hovering ? 0.28 : 0.10)
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.xs) {
            Text(verbatim: opponent.name)
                .font(.system(size: 14.5, weight: .semibold, design: .serif))
                .foregroundStyle(theme.text)
                .layoutPriority(1)
            Text(verbatim: opponent.title)
                .font(.system(size: 11))
                .foregroundStyle(theme.secondaryText)
            Spacer(minLength: Gap.xs)
            Text(verbatim: "\(opponent.rating)")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(theme.text)
                .fixedSize()
        }
        .lineLimit(1)
    }

    private var tagRow: some View {
        HStack(spacing: Gap.xs) {
            Text(verbatim: opponent.style)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.text.opacity(0.85))
            Spacer(minLength: Gap.xs)
            if wins > 0 {
                Text(verbatim: "\(wins) kez yendin")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(MoveQuality.best.panelTint(isDark: theme.isDark))
                    .fixedSize()
            } else if isMatched {
                Text(verbatim: "Tam dengin")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .fixedSize()
                    .help("Puanı seninkine en yakın rakip")
            }
        }
        .lineLimit(1)
        .padding(.top, 1)
    }
}

@MainActor private struct ColorTile: View {
    let choice: ColorChoice
    let setID: String
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.boardTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: select) {
            VStack(spacing: 2) {
                king.frame(width: 44, height: 44)
                Text(verbatim: title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(theme.text)
            }
            .padding(.vertical, Gap.xs + 2)
            .frame(maxWidth: .infinity)
            .background(shape.fill(isSelected ? theme.accent.opacity(0.18) : theme.surface))
            .overlay(shape.strokeBorder(border, lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }
    private var border: Color { isSelected ? theme.accent : theme.text.opacity(hovering ? 0.28 : 0.10) }

    @ViewBuilder private var king: some View {
        switch choice {
        case .white: PieceView(piece: Piece(.white, .king), setID: setID, size: 44)
        case .black: PieceView(piece: Piece(.black, .king), setID: setID, size: 44)
        case .random:
            // Yarısı beyaz, yarısı siyah şah.
            ZStack {
                PieceView(piece: Piece(.white, .king), setID: setID, size: 44)
                    .mask(alignment: .leading) { Rectangle().frame(width: 22) }
                PieceView(piece: Piece(.black, .king), setID: setID, size: 44)
                    .mask(alignment: .trailing) { Rectangle().frame(width: 22) }
            }
        }
    }

    private var title: String {
        switch choice {
        case .white: return "Beyaz"
        case .black: return "Siyah"
        case .random: return "Rastgele"
        }
    }
    private var help: String {
        switch choice {
        case .white: return "Beyazla oyna, ilk hamle senin"
        case .black: return "Siyahla oyna, ilk hamle rakibin"
        case .random: return "Rengi kura belirlesin"
        }
    }
}
