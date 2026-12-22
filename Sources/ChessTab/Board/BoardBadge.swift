import ChessCore
import SwiftUI

/// Belirirken küçükten yerine oturan görünüm.
struct BoardPopIn: ViewModifier {
    var anchor: UnitPoint = .center
    var scale: CGFloat = 0.3
    let animates: Bool
    @State private var hasAppeared = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hasAppeared ? 1 : scale, anchor: anchor)
            .onAppear {
                withAnimation(animates ? .spring(duration: 0.32, bounce: 0.35) : nil) { hasAppeared = true }
            }
    }
}

/// Koçun hamle kalitesi rozeti.
@MainActor struct BoardQualityBadge: View {
    let quality: MoveQuality
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(color)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: max(1, size * 0.07)))
            .overlay(
                Text(verbatim: quality.symbol)
                    .font(.system(size: size * 0.54, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
            )
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
    }

    private var color: Color {
        switch quality {
        case .brilliant: return Color(hex: "1F8A8C")
        case .best: return Color(hex: "3F7D3E")
        case .good: return Color(hex: "6B8E3A")
        case .book: return Color(hex: "8A6A45")
        case .inaccuracy: return Color(hex: "C98A1B")
        case .mistake: return Color(hex: "CC6426")
        case .blunder: return Color(hex: "B3322B")
        }
    }
}
