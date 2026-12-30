import ChessCore
import ChessPlay
import SwiftUI

/// "Defter": derece, gelişim, geçmiş oyunlar ve sonuçlar.
@MainActor struct StatsScreen: View {
    let store: GameStore
    /// Defter başka cihazlarla ortak
    let isShared: Bool
    let navigate: (Screen) -> Void

    var body: some View {
        VStack(spacing: Gap.m) {
            ScreenHeader(title: "Defter") { navigate(.game) }
            ScrollView(.vertical, showsIndicators: false) {
                StatsCards(store: store, isShared: isShared) { navigate(.settings) }
                    .padding(1)
            }
        }
    }
}

@MainActor struct StatsCards: View {
    let store: GameStore
    let isShared: Bool
    let openSettings: () -> Void

    var body: some View {
        let progress = store.progress
        VStack(spacing: Gap.m) {
            RankCard(progress: progress)
            GrowthCard(progress: progress)
            HistoryCard(progress: progress, isShared: isShared, openSettings: openSettings)
            RecordCard(stats: store.stats, puzzleStreak: DailyPuzzleInfo(store: store).streak)
            RivalsCard(progress: progress)
            ResetRow(isShared: isShared) { store.resetStats() }
        }
    }
}

// MARK: Derece

/// Dereceyi gösteren altın taç
@MainActor struct RankAvatar: View {
    let size: CGFloat
    var body: some View { AvatarView(colors: ["D9A441", "8C4A1F"], symbol: "crown.fill", size: size) }
}

@MainActor struct RankCard: View {
    let progress: PlayerProgress
    @State private var showsAll: Bool
    @Environment(\.boardTheme) private var theme

    init(progress: PlayerProgress, showsAll: Bool = false) {
        self.progress = progress
        _showsAll = State(initialValue: showsAll)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s + 2) {
            HStack(alignment: .top, spacing: Gap.m) {
                RankAvatar(size: 42)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: progress.rank.name)
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundStyle(theme.text)
                    HStack(alignment: .firstTextBaseline, spacing: Gap.xs) {
                        Text(verbatim: "\(progress.stats.rating)").fontWeight(.semibold).foregroundStyle(theme.text)
                        Text(verbatim: "puan")
                    }
                    .font(.system(size: 13))
                }
                Spacer(minLength: 0)
                Text(verbatim: "En yüksek \(progress.best)")
                    .font(.system(size: 12))
                    .padding(.top, 6)
            }
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(theme.secondaryText)
            .accessibilityElement(children: .combine)
            if let next = progress.rank.next { climb(to: next) }
            Text(verbatim: [progress.rankNote, progress.settlingNote].compactMap { $0 }.joined(separator: " "))
                .font(.system(size: 12))
                .foregroundStyle(theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if showsAll { steps }
            Button(showsAll ? "Dereceleri gizle" : "Bütün dereceler") { showsAll.toggle() }
                .buttonStyle(CompactButtonStyle())
        }
        .padding(Gap.m)
        .card()
        .animation(.easeInOut(duration: 0.18), value: showsAll)
    }

    private func climb(to next: Rank) -> some View {
        HStack(spacing: Gap.s) {
            Text(verbatim: "\(progress.rank.floor)")
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.accent.opacity(0.2))
                    Capsule().fill(theme.accent)
                        .frame(width: max(6, geometry.size.width * progress.rank.progress(at: progress.stats.rating)))
                }
            }
            .frame(height: 6)
            Text(verbatim: "\(next.name) \(next.floor)")
        }
        .font(.system(size: 11.5))
        .monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(theme.secondaryText)
        .accessibilityHidden(true)
    }

    private var steps: some View {
        VStack(spacing: 0) {
            ForEach(Rank.all) { rank in
                let isMine = rank == progress.rank
                HStack(alignment: .firstTextBaseline, spacing: Gap.s) {
                    Text(verbatim: rank.name)
                        .font(.system(size: 13.5, weight: .semibold, design: .serif))
                    Spacer(minLength: 0)
                    Text(verbatim: "\(rank.floor)+").font(.system(size: 12.5)).monospacedDigit()
                    Text(verbatim: isMine ? "Buradasın" : rank.regular?.name ?? "Boş sandalye")
                        .font(.system(size: 11.5, weight: isMine ? .semibold : .regular))
                        .foregroundStyle(isMine ? theme.text : theme.secondaryText)
                        .frame(width: 100, alignment: .leading)
                }
                .foregroundStyle(theme.text)
                .lineLimit(1)
                .padding(.vertical, 5)
                .padding(.horizontal, Gap.s)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.accent.opacity(isMine ? 0.16 : 0)))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Geçmiş oyunlar

@MainActor private struct HistoryCard: View {
    let progress: PlayerProgress
    let isShared: Bool
    let openSettings: () -> Void
    @State private var limit = 8
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s) {
            SectionTitle("Geçmiş oyunların")
            if progress.games.isEmpty {
                Text(verbatim: "Müdavimlerle bitirdiğin maçlar burada sıralanacak.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.secondaryText)
                if !isShared {
                    Button("Başka cihazdaki defterini getir", action: openSettings).buttonStyle(CompactButtonStyle())
                }
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(progress.games.suffix(limit).reversed()) { game in
                        GameRow(game: game)
                        if game.id != progress.games.suffix(limit).first?.id {
                            Rectangle().fill(theme.text.opacity(0.10)).frame(height: 1)
                        }
                    }
                }
                if progress.games.count > limit {
                    Button("Daha eskiler (\(progress.games.count - limit))") { limit += 25 }.buttonStyle(CompactButtonStyle())
                }
            }
        }
        .padding(Gap.m)
        .card()
    }
}

@MainActor private struct GameRow: View {
    let game: PlayedGame
    @Environment(\.boardTheme) private var theme

    var body: some View {
        HStack(spacing: Gap.s + 2) {
            Text(verbatim: game.outcome.letter)
                .font(.system(size: 12, weight: .bold, design: .serif))
                .foregroundStyle(theme.text)
                .frame(width: 24, height: 24)
                .background(shape.fill(tone.opacity(0.22)))
                .overlay(shape.strokeBorder(tone, lineWidth: 1.5))
                .accessibilityLabel(game.outcome.title)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: game.opponent.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.text)
                Text(verbatim: [game.when, game.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondaryText)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: Gap.xs)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: game.change.map(PanelText.signed) ?? "–")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.text)
                if let accuracy = game.accuracy {
                    Text(verbatim: "isabet %\(accuracy)")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .fixedSize()
        }
        .monospacedDigit()
        .lineLimit(1)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 7, style: .continuous) }
    private var tone: Color {
        switch game.outcome {
        case .win: return MoveQuality.best.panelTint(isDark: theme.isDark)
        case .draw: return theme.secondaryText
        case .loss: return MoveQuality.blunder.panelTint(isDark: theme.isDark)
        }
    }
}

// MARK: Sonuçlar

/// Galibiyet, beraberlik ve mağlubiyetin payları
@MainActor private struct SharesBar: View {
    let wins, draws, losses: Int
    let height: CGFloat
    @Environment(\.boardTheme) private var theme

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                segment(wins, MoveQuality.best.panelTint(isDark: theme.isDark), geometry.size.width)
                segment(draws, theme.secondaryText.opacity(0.8), geometry.size.width)
                segment(losses, MoveQuality.blunder.panelTint(isDark: theme.isDark), geometry.size.width)
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    @ViewBuilder private func segment(_ count: Int, _ color: Color, _ width: CGFloat) -> some View {
        let parts = [wins, draws, losses].filter { $0 > 0 }.count
        if count > 0 {
            Rectangle().fill(color)
                .frame(width: max(2, (width - 2 * CGFloat(parts - 1)) * CGFloat(count) / CGFloat(wins + draws + losses)))
        }
    }
}

@MainActor private struct RecordCard: View {
    let stats: PlayerStats
    let puzzleStreak: Int

    var body: some View {
        VStack(spacing: Gap.s + 2) {
            SectionTitle("Sonuçların")
            HStack(spacing: 0) {
                Figure(value: "\(stats.games)", caption: "oyun")
                Figure(value: "\(stats.wins)", caption: "galibiyet")
                Figure(value: "\(stats.draws)", caption: "beraberlik")
                Figure(value: "\(stats.losses)", caption: "mağlubiyet")
            }
            if stats.games > 0 { SharesBar(wins: stats.wins, draws: stats.draws, losses: stats.losses, height: 6) }
            HStack(spacing: 0) {
                Figure(value: "\(stats.streak)", caption: "galibiyet serisi")
                Figure(value: "\(stats.bestStreak)", caption: "en iyi seri")
                Figure(value: "\(Set(stats.solvedPuzzles).count)", caption: "bulmaca")
                Figure(value: "\(puzzleStreak)", caption: "bulmaca serisi")
            }
        }
        .padding(Gap.m)
        .card()
    }
}

@MainActor private struct RivalsCard: View {
    let progress: PlayerProgress
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s) {
            SectionTitle("Müdavimlere karşı")
            ForEach(progress.rivalries) { row($0) }
            if let note = progress.rivalryNote {
                Text(verbatim: note)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Gap.m)
        .card()
    }

    private func row(_ rivalry: PlayerProgress.Rivalry) -> some View {
        HStack(spacing: Gap.s) {
            AvatarView(colors: rivalry.opponent.colors, symbol: rivalry.opponent.symbol, size: 24)
                .saturation(rivalry.games > 0 ? 1 : 0.15)
                .opacity(rivalry.games > 0 ? 1 : 0.6)
            Text(verbatim: rivalry.opponent.name)
                .font(.system(size: 13, design: .serif))
                .foregroundStyle(theme.text)
            Spacer(minLength: 0)
            if rivalry.games > 0 {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(verbatim: "\(rivalry.wins) G · \(rivalry.draws) B · \(rivalry.losses) M")
                        .accessibilityLabel("\(rivalry.wins) galibiyet, \(rivalry.draws) beraberlik, \(rivalry.losses) mağlubiyet")
                    SharesBar(wins: rivalry.wins, draws: rivalry.draws, losses: rivalry.losses, height: 4)
                }
                .frame(width: 104)
            } else {
                Text(verbatim: "Henüz oynamadın")
            }
        }
        .font(.system(size: 11.5))
        .monospacedDigit()
        .foregroundStyle(theme.secondaryText)
        .frame(minHeight: 26)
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
                    ? "Puanın, geçmişin ve serilerin bütün cihazlarında silinecek. Bu geri alınamaz."
                    : "Puanın, geçmişin ve serilerin silinecek. Bu geri alınamaz.")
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
