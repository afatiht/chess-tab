import ChessCore
import ChessPlay
import SudokuCore
import SwiftUI

/// Bulmaca seçimi: günün sudokusu ya da dört düzeyden biri.
@MainActor struct SudokuHomeScreen: View {
    let store: SudokuStore
    let navigate: (Screen) -> Void
    let openChess: () -> Void

    private enum Choice: Hashable {
        case daily
        case level(SudokuLevel)
    }

    @State private var choice: Choice
    @Environment(\.boardTheme) private var theme

    init(store: SudokuStore, navigate: @escaping (Screen) -> Void, openChess: @escaping () -> Void) {
        self.store = store
        self.navigate = navigate
        self.openChess = openChess
        _choice = State(initialValue: store.isDailySolved ? .level(store.puzzle?.level ?? .easy) : .daily)
    }

    var body: some View {
        VStack(spacing: Gap.m) {
            ScreenHeader(title: "Sudoku", back: back) {
                if store.stats.solvedCount > 0 {
                    Text(verbatim: summary)
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: Gap.s) {
                    SudokuDailyCard(store: store, isSelected: choice == .daily) { choice = .daily }
                    ForEach(SudokuLevel.allCases, id: \.self) { level in
                        SudokuLevelCard(level: level, stats: store.stats, isSelected: choice == .level(level)) { choice = .level(level) }
                    }
                }
                .padding(1)
            }
            .frame(maxHeight: .infinity)
            footer
        }
    }

    private var summary: String {
        let flawless = store.stats.flawless
        return flawless > 0 ? "\(store.stats.solvedCount) çözüm · \(flawless) kusursuz" : "\(store.stats.solvedCount) çözüm"
    }

    /// Masada bulmaca varsa ona, yoksa satranca dönülür.
    private func back() {
        if store.puzzle != nil { navigate(.sudoku) } else { openChess() }
    }

    /// Seçilen bulmaca zaten masada, yarım duruyor.
    private var isContinuing: Bool { choice == .daily && store.isDailyOpen && !store.isSolved }

    private var footer: some View {
        VStack(spacing: Gap.s) {
            if store.hasProgress, !isContinuing {
                Label("Yarım kalan bulmacan silinecek.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(MoveQuality.mistake.panelTint(isDark: theme.isDark))
                    .frame(maxWidth: .infinity)
            }
            Button(action: start) {
                Text(verbatim: isContinuing ? "Kaldığın yerden sür" : "Başla")
                    .font(.system(size: 16, weight: .semibold, design: .serif))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Gap.xs)
            }
            .buttonStyle(ThemedButtonStyle(prominent: true))
            .keyboardShortcut(.defaultAction)
            .help(isContinuing ? "Günün sudokusuna dön" : "Seçtiğin bulmacayı aç")
        }
    }

    private func start() {
        switch choice {
        case .daily: store.startDaily()
        case .level(let level): store.start(level)
        }
        navigate(.sudoku)
    }
}

@MainActor private struct SudokuDailyCard: View {
    let store: SudokuStore
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.boardTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: Gap.m) {
                AvatarView(colors: ["D9A441", "8C4A1F"], symbol: store.isDailySolved ? "checkmark" : "calendar", size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Günün sudokusu")
                        .font(.system(size: 14.5, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.text)
                    Text(verbatim: detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                if store.dailyStreak > 0 {
                    Label("\(store.dailyStreak) gün", systemImage: "flame.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.accent)
                        .fixedSize()
                        .help("Aralıksız çözdüğün gün sayısı")
                }
            }
            .padding(Gap.s + 2)
            .background(shape.fill(theme.accent.opacity(isSelected ? 0.18 : 0.10)))
            .overlay(shape.strokeBorder(isSelected ? theme.accent : theme.accent.opacity(hovering ? 0.55 : 0.30), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: isSelected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    private var detail: String {
        if store.isDailySolved { return "Bugünkünü çözdün, yarın yenisi gelecek." }
        if store.isDailyOpen { return "Yarım duruyor · \(store.dailyLevel.name)" }
        return "Bugün: \(store.dailyLevel.name) · herkese aynı bulmaca"
    }
}

@MainActor private struct SudokuLevelCard: View {
    let level: SudokuLevel
    let stats: SudokuStats
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.boardTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: Gap.m) {
                badge
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: level.name)
                        .font(.system(size: 14.5, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.text)
                    Text(verbatim: level.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                    Text(verbatim: record)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(theme.text.opacity(0.85))
                        .padding(.top, 1)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Gap.s + 2)
            .background(shape.fill(isSelected ? theme.accent.opacity(0.14) : theme.surface))
            .overlay(shape.strokeBorder(isSelected ? theme.accent : theme.text.opacity(hovering ? 0.28 : 0.10), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: isSelected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    /// Düzeyin sırası: dolu kutular zorlukla artar.
    private var badge: some View {
        let colors = SudokuArt.colors(for: level).map { Color(hex: $0) }
        return Text(verbatim: "\(level.rawValue + 1)")
            .font(.system(size: 18, weight: .bold, design: .serif))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
            .frame(width: 38, height: 38)
            .background(Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
            .accessibilityHidden(true)
    }

    private var record: String {
        let solved = stats.solved[level.rawValue]
        guard solved > 0, let average = stats.average(level) else { return "Henüz çözmedin" }
        return "\(solved) çözüm · en iyi \(SudokuStore.clock(stats.best[level.rawValue])) · ortalama \(SudokuStore.clock(average))"
    }
}
