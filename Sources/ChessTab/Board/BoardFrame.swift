import ChessCore
import SwiftUI

/// Tahtanın ahşap/taş çerçevesi: pahlı kenar, ince kakma çizgisi ve koordinatlar.
@MainActor struct BoardFrame: View {
    let theme: BoardTheme
    let geometry: BoardGeometry
    let showsCoordinates: Bool

    var body: some View {
        ZStack {
            plate
            inlay
            if showsCoordinates { coordinates }
        }
        .frame(width: geometry.size, height: geometry.size)
    }

    private var radius: CGFloat { geometry.size * 0.022 }

    private var plate: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(theme.frame)
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.13), Color.clear, Color.black.opacity(0.2)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.28), Color.black.opacity(0.35)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
    }

    /// Kareleri çevreleyen oluk: dışta ince vurgu, içte gölge.
    private var inlay: some View {
        ZStack {
            Rectangle()
                .strokeBorder(theme.frameText.opacity(0.45), lineWidth: 1)
                .frame(width: geometry.side + 5, height: geometry.side + 5)
            Rectangle()
                .fill(Color.black.opacity(0.45))
                .frame(width: geometry.side + 2, height: geometry.side + 2)
        }
    }

    private var coordinates: some View {
        ForEach(0..<8, id: \.self) { i in
            label(geometry.square(column: i, row: 7).map { String($0.name.prefix(1)) } ?? "")
                .position(x: geometry.margin + (CGFloat(i) + 0.5) * geometry.square,
                          y: geometry.size - geometry.margin * 0.46)
            label(geometry.square(column: 0, row: i).map { String($0.name.suffix(1)) } ?? "")
                .position(x: geometry.margin * 0.46,
                          y: geometry.margin + (CGFloat(i) + 0.5) * geometry.square)
        }
    }

    private func label(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: geometry.margin * 0.6, weight: .semibold, design: .serif))
            .foregroundStyle(theme.frameText)
    }
}

/// Zaman makinesindeyken üst çerçevede duran, canlı oyuna döndüren etiket.
@MainActor struct BoardPastTag: View {
    let theme: BoardTheme
    let height: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "clock.arrow.circlepath")
                Text("Geçmişe bakıyorsun")
            }
            .font(.system(size: max(9, height * 0.55), weight: .semibold))
            .foregroundStyle(theme.text)
            .padding(.horizontal, 9)
            .frame(height: max(16, height))
            .background(Capsule().fill(theme.surface))
            .overlay(Capsule().strokeBorder(theme.accent.opacity(0.7), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Canlı konuma dön")
        .accessibilityHint("Canlı konuma döner")
    }
}
