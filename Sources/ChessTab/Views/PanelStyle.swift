import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Boşluk ölçeği.
enum Gap {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
}

/// Panel ölçüleri. Satır yükseklikleri sabittir; oyun sırasında hiçbir şey zıplamaz.
@MainActor enum PanelMetrics {
    static let header: CGFloat = 40
    static let message: CGFloat = 38
    static let captured: CGFloat = 18
    static let coach: CGFloat = 34
    /// Ayrıntılı koç yorumu dört satır tutar.
    static let coachDetailed: CGFloat = 64
    static let strip: CGFloat = 26
    static let scrubber: CGFloat = 28
    static let actions: CGFloat = 32
    static let padding: CGFloat = 14
    static let evalBar: CGFloat = 8

    /// Tahta dar ekranda daha da küçülse bile satırlar bu genişliği korur; tahta ortalanır.
    static let narrowest: CGFloat = 320

    static func contentWidth(_ settings: AppSettings) -> CGFloat {
        max(narrowest, CGFloat(settings.boardSize)) + (settings.showEvalBar ? evalBar + Gap.s : 0)
    }
    static func coachHeight(_ settings: AppSettings) -> CGFloat {
        settings.coachOn && settings.coachDetailOn ? coachDetailed : coach
    }
    /// Tahta dışındaki satırların toplamı.
    static func rowsHeight(_ settings: AppSettings) -> CGFloat {
        header + message + captured * 2 + coachHeight(settings) + strip + scrubber + actions + Gap.s * 8
    }
    static func contentHeight(_ settings: AppSettings) -> CGFloat {
        CGFloat(settings.boardSize) + rowsHeight(settings)
    }
    /// Panelin tamamı. `banner`: üstteki şeritlerin yüksekliği.
    static func panelSize(_ settings: AppSettings, banner: CGFloat) -> CGSize {
        CGSize(width: contentWidth(settings) + padding * 2, height: (contentHeight(settings) + padding * 2 + banner).rounded(.up))
    }
}

// MARK: Metin yardımcıları

enum PanelText {
    static func colorName(_ color: PieceColor) -> String { color == .white ? "Beyaz" : "Siyah" }

    static func evaluation(_ centipawns: Int) -> String {
        if let mate = ChessEngine.mateDistance(centipawns) {
            return "\(mate > 0 ? "Beyaz" : "Siyah") \(max(1, abs(mate))) hamlede mat ediyor"
        }
        if abs(centipawns) < 30 { return "Konum dengede" }
        let pawns = String(format: "%.1f", Double(abs(centipawns)) / 100).replacingOccurrences(of: ".", with: ",")
        return "\(centipawns > 0 ? "Beyaz" : "Siyah") \(pawns) piyon önde"
    }

    static func signed(_ n: Int) -> String { n > 0 ? "+\(n)" : (n < 0 ? "−\(-n)" : "0") }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// Günün bulmacasıyla ilgili gösterim bilgileri.
@MainActor struct DailyPuzzleInfo {
    let puzzle: Puzzle
    let isSolved: Bool
    let streak: Int

    init(store: GameStore) {
        puzzle = store.dailyPuzzle
        isSolved = store.isDailySolved
        streak = store.puzzleStreak
    }
}

extension MoveQuality {
    func panelTint(isDark: Bool) -> Color { Color(hex: BoardPalette.qualityHex(self, isDark: isDark)) }
}

// MARK: Ortak parçalar

@MainActor struct IconButton: View {
    let symbol: String
    let label: String
    var isActive = false
    let action: () -> Void
    @Environment(\.boardTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isActive ? theme.accent : theme.text)
                .frame(width: 28, height: 28)
                .background(Circle().fill(theme.text.opacity(hovering && isEnabled ? 0.10 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.35)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Dar satırlar için küçük düğme.
@MainActor struct CompactButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        CompactButtonBody(configuration: configuration, prominent: prominent)
    }
}

@MainActor private struct CompactButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @Environment(\.boardTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(prominent ? theme.accent : theme.text)
            .padding(.horizontal, Gap.s)
            .frame(maxWidth: .infinity)
            .frame(height: PanelMetrics.actions)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(prominent ? theme.accent.opacity(hovering ? 1 : 0.7) : theme.text.opacity(0.10), lineWidth: 1))
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }
    private var fill: Color {
        if prominent { return theme.accent.opacity(hovering ? Contrast.buttonHover : Contrast.button) }
        return hovering && isEnabled ? theme.text.opacity(0.08) : theme.surface
    }
}

@MainActor struct AvatarView: View {
    let colors: [String]
    let symbol: String
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
            .frame(width: size, height: size)
            .background(Circle().fill(gradient))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
            .accessibilityHidden(true)
    }

    private var gradient: LinearGradient {
        LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

@MainActor struct SectionTitle: View {
    let text: String
    @Environment(\.boardTheme) private var theme
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 14, weight: .semibold, design: .serif))
            .foregroundStyle(theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Alt ekranların başlığı: geri düğmesi + ad, istenirse sağda bir düğme.
@MainActor struct ScreenHeader<Accessory: View>: View {
    let title: String
    let back: () -> Void
    @ViewBuilder let accessory: Accessory
    @Environment(\.boardTheme) private var theme

    var body: some View {
        HStack(spacing: Gap.s) {
            IconButton(symbol: "chevron.left", label: "Oyuna dön", action: back)
                .keyboardShortcut(.cancelAction)
            Text(verbatim: title)
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
                .allowsHitTesting(false)
                .fixedSize()
            Spacer(minLength: 0)
            // Başlıktan kalan bütün yer önce ona sorulur.
            accessory.layoutPriority(1)
        }
        .frame(height: PanelMetrics.header)
        .background(WindowDragHandle())
    }
}

extension ScreenHeader where Accessory == EmptyView {
    init(title: String, back: @escaping () -> Void) { self.init(title: title, back: back) { EmptyView() } }
}

/// Panoya kopyalar ve bunu düğmenin üstünde bildirir.
@MainActor struct CopyButton: View {
    let title: String
    var doneTitle = "Kopyalandı"
    let text: () -> String
    @State private var copies = 0
    @State private var showsDone = false

    var body: some View {
        Button {
            PanelText.copy(text())
            showsDone = true
            copies += 1
        } label: {
            Label(showsDone ? doneTitle : title, systemImage: showsDone ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(CompactButtonStyle())
        .task(id: copies) {
            guard copies > 0 else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { showsDone = false }
        }
    }
}
