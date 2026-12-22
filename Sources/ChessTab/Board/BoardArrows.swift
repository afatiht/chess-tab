import ChessCore
import ChessPlay
import SwiftUI

/// Kuyruğu ince, ucu sivri dolu ok. `progress` ile çizilerek uzar.
struct BoardArrowShape: Shape {
    var from: CGPoint
    var to: CGPoint
    var square: CGFloat
    var progress: CGFloat = 1

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let dx = to.x - from.x, dy = to.y - from.y
        let distance = hypot(dx, dy)
        guard distance > 1, progress > 0 else { return Path() }
        let ux = dx / distance, uy = dy / distance
        let start = square * 0.24
        let length = max(0, distance - start - square * 0.08) * progress
        let head = min(square * 0.4, length)
        // Ok ekseni boyunca `along`, ona dik `side` kadar ötedeki nokta
        func at(_ along: CGFloat, _ side: CGFloat) -> CGPoint {
            CGPoint(x: from.x + ux * (start + along) - uy * side, y: from.y + uy * (start + along) + ux * side)
        }
        let neck = length - head
        var p = Path()
        p.move(to: at(0, square * 0.045))
        p.addLine(to: at(neck + head * 0.14, square * 0.085))
        p.addLine(to: at(neck, square * 0.24))
        p.addLine(to: at(length, 0))
        p.addLine(to: at(neck, -square * 0.24))
        p.addLine(to: at(neck + head * 0.14, -square * 0.085))
        p.addLine(to: at(0, -square * 0.045))
        p.closeSubpath()
        return p
    }
}

/// İpucu oku; belirirken kaynaktan hedefe doğru çizilir.
@MainActor struct BoardHintArrow: View {
    let from: CGPoint
    let to: CGPoint
    let square: CGFloat
    let color: Color
    let animates: Bool
    @State private var progress: CGFloat = 0

    var body: some View {
        let shape = BoardArrowShape(from: from, to: to, square: square, progress: progress)
        shape
            .fill(color)
            .overlay(shape.stroke(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: 1, lineJoin: .round)))
            .compositingGroup()
            .opacity(0.9)
            .shadow(color: .black.opacity(0.35), radius: square * 0.05, y: square * 0.03)
            .onAppear {
                withAnimation(animates ? .easeInOut(duration: 0.5) : nil) { progress = 1 }
            }
    }
}

/// Taşların üstündeki oklar: ipucu ve oyuncunun kendi çizimleri.
@MainActor struct BoardArrowsLayer: View {
    let store: GameStore
    let model: BoardInteraction
    let geometry: BoardGeometry
    let theme: BoardTheme

    var body: some View {
        ZStack {
            ForEach(model.annotations.filter { $0.from != $0.to }, id: \.self) { arrow($0).opacity(0.8) }
            draft
            if store.isLive, let m = store.hint {
                BoardHintArrow(from: geometry.center(of: m.from), to: geometry.center(of: m.to),
                               square: geometry.square, color: theme.hint, animates: !model.reducesMotion)
                    .id(m)
            }
        }
        .frame(width: geometry.side, height: geometry.side)
    }

    @ViewBuilder private var draft: some View {
        if let d = model.draft {
            if d.from == d.to {
                Circle()
                    .strokeBorder(theme.accent, lineWidth: geometry.square * 0.07)
                    .frame(width: geometry.square * 0.93, height: geometry.square * 0.93)
                    .position(geometry.center(of: d.from))
                    .opacity(0.5)
            } else {
                arrow(d).opacity(0.55)
            }
        }
    }

    private func arrow(_ a: BoardAnnotation) -> some View {
        BoardArrowShape(from: geometry.center(of: a.from), to: geometry.center(of: a.to), square: geometry.square)
            .fill(theme.accent)
    }
}
