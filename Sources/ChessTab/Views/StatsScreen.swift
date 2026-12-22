import Charts
import ChessCore
import ChessPlay
import SwiftUI

/// "Defter": puan, sonuçlar ve seriler.
@MainActor struct StatsScreen: View {
    let store: GameStore
    /// Defter başka Mac'lerle ortak
    let isShared: Bool
    let navigate: (Screen) -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(spacing: Gap.m) {
            ScreenHeader(title: "Defter") { navigate(.game) }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: Gap.m) {
                    RatingCard(stats: store.stats)
                    RecordCard(stats: store.stats)
                    streaks
                    OpponentRecord(wins: store.stats.winsByOpponent)
                    ResetRow(isShared: isShared) { store.resetStats() }
                }
                .padding(1)
            }
        }
    }

    private var streaks: some View {
        HStack(spacing: 0) {
            Figure(value: "\(store.stats.streak)", caption: "galibiyet serisi")
            Figure(value: "\(store.stats.bestStreak)", caption: "en iyi seri")
            Figure(value: "\(Set(store.stats.solvedPuzzles).count)", caption: "bulmaca")
            Figure(value: "\(DailyPuzzleInfo(stats: store.stats).streak)", caption: "bulmaca serisi")
        }
        .padding(.vertical, Gap.m)
        .padding(.horizontal, Gap.xs)
        .card()
    }
}

@MainActor private struct RatingCard: View {
    let stats: PlayerStats
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.s) {
                Text(verbatim: "\(stats.rating)")
                    .font(.system(size: 34, weight: .bold, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(theme.text)
                Text(verbatim: "puan")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryText)
                Spacer(minLength: 0)
                Text(verbatim: "En yüksek \(max(stats.rating, stats.ratingHistory.max() ?? 0))")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryText)
            }
            if stats.ratingHistory.count > 1 {
                chart.frame(height: 84)
            } else {
                Text(verbatim: "İlk oyununu bitirince puanının seyri burada görünecek.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            }
        }
        .padding(Gap.m)
        .card()
    }

    private struct Entry: Identifiable {
        let id: Int
        let rating: Int
    }

    private var entries: [Entry] {
        stats.ratingHistory.suffix(60).enumerated().map { Entry(id: $0.offset, rating: $0.element) }
    }

    private var chart: some View {
        let points = entries
        let low = (points.map(\.rating).min() ?? 0) - 20
        let high = (points.map(\.rating).max() ?? 0) + 20
        let accent = theme.accent
        return Chart(points) { point in
            AreaMark(x: .value("Oyun", point.id), yStart: .value("Taban", low), yEnd: .value("Puan", point.rating))
                .foregroundStyle(accent.opacity(0.16))
            LineMark(x: .value("Oyun", point.id), y: .value("Puan", point.rating))
                .foregroundStyle(accent)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .chartYScale(domain: low...high)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(theme.text.opacity(0.10))
                AxisValueLabel {
                    if let rating = value.as(Int.self) {
                        Text(verbatim: "\(rating)")
                            .font(.system(size: 10))
                            .foregroundStyle(theme.secondaryText)
                    }
                }
            }
        }
        .accessibilityLabel("Puanının seyri")
    }
}

@MainActor private struct RecordCard: View {
    let stats: PlayerStats
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(spacing: Gap.s + 2) {
            HStack(spacing: 0) {
                Figure(value: "\(stats.games)", caption: "oyun")
                Figure(value: "\(stats.wins)", caption: "galibiyet")
                Figure(value: "\(stats.draws)", caption: "beraberlik")
                Figure(value: "\(stats.losses)", caption: "mağlubiyet")
            }
            if stats.games > 0 { bar }
        }
        .padding(Gap.m)
        .card()
    }

    private var bar: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                segment(stats.wins, MoveQuality.best.panelTint(isDark: theme.isDark), geometry.size.width)
                segment(stats.draws, theme.secondaryText.opacity(0.6), geometry.size.width)
                segment(stats.losses, MoveQuality.blunder.panelTint(isDark: theme.isDark), geometry.size.width)
            }
        }
        .frame(height: 6)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    @ViewBuilder private func segment(_ count: Int, _ color: Color, _ width: CGFloat) -> some View {
        if count > 0 {
            Rectangle().fill(color).frame(width: max(2, (width - 4) * CGFloat(count) / CGFloat(stats.games)))
        }
    }
}

@MainActor private struct OpponentRecord: View {
    let wins: [String: Int]
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(spacing: Gap.s) {
            SectionTitle("Yendiğin müdavimler")
            ForEach(Opponent.all) { opponent in
                row(opponent, count: wins[opponent.id] ?? 0)
            }
        }
        .padding(Gap.m)
        .card()
    }

    private func row(_ opponent: Opponent, count: Int) -> some View {
        HStack(spacing: Gap.s) {
            AvatarView(colors: opponent.colors, symbol: opponent.symbol, size: 24)
                .saturation(count > 0 ? 1 : 0.15)
                .opacity(count > 0 ? 1 : 0.6)
            Text(verbatim: opponent.name)
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(theme.text)
            Spacer(minLength: 0)
            Text(verbatim: count > 0 ? "\(count) kez" : "Henüz değil")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(theme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor private struct ResetRow: View {
    let isShared: Bool
    let reset: () -> Void
    @State private var isConfirming = false
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(spacing: Gap.s) {
            if isConfirming {
                Text(verbatim: isShared
                    ? "Puanın, sonuçların ve serilerin bütün Mac’lerinde silinecek. Bu geri alınamaz."
                    : "Puanın, sonuçların ve serilerin silinecek. Bu geri alınamaz.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.secondaryText)
                    .multilineTextAlignment(.center)
                HStack(spacing: Gap.s) {
                    Button("Vazgeç") { isConfirming = false }
                        .buttonStyle(CompactButtonStyle())
                    Button("Defteri sil") {
                        reset()
                        isConfirming = false
                    }
                    .buttonStyle(CompactButtonStyle(prominent: true))
                }
            } else {
                Button("Defteri sıfırla…") { isConfirming = true }
                    .buttonStyle(CompactButtonStyle())
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isConfirming)
    }
}
