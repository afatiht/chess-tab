import SwiftUI

/// Galibiyet kutlaması: çini yıldızları, minik karolar, lale yaprakları ve kâğıt şeritler.
/// Boştayken hiçbir şey çizmez; Reduce Motion açıkken yalnızca ılık bir ışıltı belirip söner.
struct CelebrationView: View {
    let trigger: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.boardTheme) private var theme
    @State private var startedAt: Date?

    init(trigger: Int) {
        self.trigger = trigger
    }

    var body: some View {
        ZStack {
            if let startedAt {
                TimelineView(.animation) { timeline in
                    scene(at: timeline.date.timeIntervalSince(startedAt))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { oldValue, newValue in
            if newValue > oldValue { startedAt = Date() }
        }
        .task(id: startedAt) {
            guard startedAt != nil else { return }
            try? await Task.sleep(for: .seconds(Confetti.duration))
            // Yeni bir kutlama başladıysa bu görev iptal edilmiştir.
            if !Task.isCancelled { startedAt = nil }
        }
    }

    @ViewBuilder private func scene(at time: TimeInterval) -> some View {
        if reduceMotion {
            CelebrationGlow(color: theme.accent, time: time)
        } else {
            Canvas { context, size in
                Confetti.draw(in: context, size: size, time: max(0, time))
            }
        }
    }
}

private struct CelebrationGlow: View {
    let color: Color
    let time: TimeInterval

    private var strength: Double {
        let progress = min(max(time / Confetti.duration, 0), 1)
        return pow(sin(.pi * progress), 2) * 0.38
    }

    var body: some View {
        GeometryReader { proxy in
            RadialGradient(
                colors: [color, color.opacity(0.35), color.opacity(0)],
                center: .center,
                startRadius: 0,
                endRadius: max(proxy.size.width, proxy.size.height) * 0.62
            )
        }
        .opacity(strength)
    }
}

private struct Confetti {
    static let duration: TimeInterval = 2.6

    private enum Kind: Int { case star, tile, petal, strip }

    private let kind: Kind
    private let color: Color
    private let back: Color
    private let origin: (x: Double, y: Double)
    private let velocity: (dx: Double, dy: Double)
    private let side: Double
    private let delay: Double
    private let phase: Double
    private let spin: Double
    private let flip: Double

    // MARK: Çizim

    static func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        let fade = min(1, max(0, (duration - time) / 0.6))
        guard fade > 0 else { return }
        for piece in pieces {
            piece.draw(in: context, size: size, time: time - piece.delay, fade: fade)
        }
    }

    private func draw(in context: GraphicsContext, size: CGSize, time: Double, fade: Double) {
        guard time > 0 else { return }
        // Hava direnci altında hareketin kapalı çözümü: kare hızından bağımsız, durum tutmaz.
        let drag = 2.2, fall = 0.64
        let eased = (1 - exp(-drag * time)) / drag
        let sway = sin(time * 3.1 + phase) * 0.018 * min(1, time)
        let across = origin.x + velocity.dx * eased + sway
        let down = origin.y + fall * time + (velocity.dy - fall) * eased
        guard (-0.05...1.05).contains(across), (-0.05...1.05).contains(down) else { return }

        let turn = cos(flip * time + phase)
        var layer = context
        layer.opacity = fade
        layer.translateBy(x: CGFloat(across) * size.width, y: CGFloat(down) * size.height)
        layer.rotate(by: .radians(phase + spin * time))
        // Havada dönen kâğıt: ince kenarı görünür ama kaybolmaz.
        layer.scaleBy(x: CGFloat(side), y: CGFloat(side * max(abs(turn), 0.12)))
        paint(in: layer, face: turn >= 0 ? color : back)
    }

    private func paint(in layer: GraphicsContext, face: Color) {
        switch kind {
        case .star:
            layer.fill(Self.star, with: .color(face))
            layer.fill(Self.core, with: .color(Self.cream))
        case .tile:
            layer.fill(Path(CGRect(x: -0.44, y: -0.44, width: 0.88, height: 0.88)), with: .color(Self.cream))
            layer.fill(Self.star.applying(CGAffineTransform(scaleX: 0.72, y: 0.72)), with: .color(face))
        case .petal:
            layer.fill(Self.petal, with: .color(face))
        case .strip:
            layer.fill(Path(CGRect(x: -0.6, y: -0.17, width: 1.2, height: 0.34)), with: .color(face))
        }
    }

    // MARK: Biçimler (birim ölçek)

    private static let cream = Color(red: 0.98, green: 0.95, blue: 0.88)

    /// Sekiz köşeli Selçuklu yıldızı
    private static let star: Path = {
        var path = Path()
        for index in 0..<16 {
            let angle = Double(index) * .pi / 8
            let radius = index.isMultiple(of: 2) ? 0.56 : 0.43
            let point = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }()

    private static let core = Path(ellipseIn: CGRect(x: -0.17, y: -0.17, width: 0.34, height: 0.34))

    private static let petal: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -0.62))
        path.addCurve(to: CGPoint(x: 0, y: 0.55),
                      control1: CGPoint(x: 0.52, y: -0.12), control2: CGPoint(x: 0.36, y: 0.5))
        path.addCurve(to: CGPoint(x: 0, y: -0.62),
                      control1: CGPoint(x: -0.36, y: 0.5), control2: CGPoint(x: -0.52, y: -0.12))
        path.closeSubpath()
        return path
    }()

    // MARK: Parçalar

    /// Ön ve arka yüz renkleri: turkuaz, kobalt, mercan, altın, zümrüt
    private static let palette: [(front: Color, back: Color)] = [
        (Color(red: 0.11, green: 0.62, blue: 0.66), Color(red: 0.07, green: 0.45, blue: 0.50)),
        (Color(red: 0.13, green: 0.29, blue: 0.60), Color(red: 0.09, green: 0.20, blue: 0.44)),
        (Color(red: 0.82, green: 0.26, blue: 0.18), Color(red: 0.62, green: 0.17, blue: 0.12)),
        (Color(red: 0.88, green: 0.66, blue: 0.26), Color(red: 0.70, green: 0.49, blue: 0.16)),
        (Color(red: 0.16, green: 0.49, blue: 0.36), Color(red: 0.10, green: 0.36, blue: 0.26)),
    ]

    private static let pieces: [Confetti] = (0..<96).map { Confetti(index: $0) }

    private init(index: Int) {
        /// Dizine bağlı, tekrarlanabilir 0..<1 değeri
        func value(_ salt: Int) -> Double {
            let raw = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43_758.5453
            return raw - raw.rounded(.down)
        }
        let fromLeft = index.isMultiple(of: 2)
        let colors = Self.palette[Int(value(1) * 5) % 5]
        kind = Kind(rawValue: index / 2 % 4) ?? .strip
        color = colors.front
        back = colors.back
        origin = (fromLeft ? 0.03 : 0.97, 0.97)
        let inward = 0.15 + 1.75 * value(2)
        velocity = (fromLeft ? inward : -inward, -1.5 - 1.6 * value(3))
        side = 10 + 9 * value(4)
        delay = 0.22 * value(5)
        phase = 2 * .pi * value(6)
        spin = (value(7) - 0.5) * 5
        flip = 4 + 5 * value(8)
    }
}
