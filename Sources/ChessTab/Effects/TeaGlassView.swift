import SwiftUI

/// Rakibin çayı: ince belli bardak, tabağı ve şekeriyle. Rakip düşünürken boşalıp ağır ağır dolar
/// ve tüter; hamle yapılınca tamamlanıp durulur. Boştayken zamanlayıcı çalışmaz.
struct TeaGlassView: View {
    let isBrewing: Bool
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.boardTheme) private var theme
    @State private var pour: TeaPour?

    init(isBrewing: Bool, size: CGFloat) {
        self.isBrewing = isBrewing
        self.size = size
    }

    var body: some View {
        content
            .frame(width: size, height: size)
            .onAppear {
                if isBrewing { pour = TeaPour(kind: .brewing, start: Date(), level: 1, steam: 0) }
            }
            .onChange(of: isBrewing) { _, brewing in
                change(brewing: brewing)
            }
            .task(id: pour) {
                guard let pour, pour.kind == .settling else { return }
                try? await Task.sleep(for: .seconds(TeaPour.settleTime))
                if !Task.isCancelled { self.pour = nil }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rakip düşünüyor")
            .accessibilityHidden(!isBrewing)
    }

    @ViewBuilder private var content: some View {
        if reduceMotion {
            // Hareket yok: yarım, tüten bardak "düşünüyor"; dolu bardak "sıra sende".
            glass(level: isBrewing ? 0.55 : 1, steam: isBrewing ? 1 : 0, time: 0.8)
        } else if let pour {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(pour.start))
                glass(level: pour.level(after: elapsed), steam: pour.steam(after: elapsed),
                      time: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600))
            }
        } else {
            glass(level: 1, steam: 0, time: 0)
        }
    }

    private func glass(level: Double, steam: Double, time: Double) -> some View {
        let isDark = theme.isDark
        return Canvas { context, canvasSize in
            TeaGlassDrawing(isDark: isDark, level: level, steam: steam, time: time)
                .draw(in: context, side: min(canvasSize.width, canvasSize.height))
        }
    }

    private func change(brewing: Bool) {
        let now = Date()
        let elapsed = pour.map { max(0, now.timeIntervalSince($0.start)) } ?? 0
        let level = pour?.level(after: elapsed) ?? 1
        let steam = pour?.steam(after: elapsed) ?? 0
        pour = TeaPour(kind: brewing ? .brewing : .settling, start: now, level: level, steam: steam)
    }
}

/// Bardağın zamana bağlı hâli; bulunduğu düzeyden başladığı için ani sıçrama olmaz.
private struct TeaPour: Equatable {
    enum Kind { case brewing, settling }
    static let settleTime = 1.5

    let kind: Kind
    let start: Date
    let level: Double
    let steam: Double

    func level(after time: Double) -> Double {
        switch kind {
        case .brewing:
            let drain = 0.45, bottom = 0.08
            if time < drain { return level + (bottom - level) * Self.smooth(time / drain) }
            return bottom + 0.82 * (1 - exp(-(time - drain) / 2.4))
        case .settling:
            return level + (1 - level) * Self.smooth(time / 0.8)
        }
    }

    func steam(after time: Double) -> Double {
        switch kind {
        case .brewing: return steam + (1 - steam) * Self.smooth(time / 0.9)
        case .settling: return steam * (1 - Self.smooth(time / (Self.settleTime - 0.1)))
        }
    }

    private static func smooth(_ value: Double) -> Double {
        let clamped = min(max(value, 0), 1)
        return clamped * clamped * (3 - 2 * clamped)
    }
}

/// Çizim 100×100 birimlik düzlemdedir. Küçük boyda çizgiler en az yaklaşık bir nokta kalınlığında tutulur.
private struct TeaGlassDrawing {
    let isDark: Bool
    let level: Double
    let steam: Double
    let time: Double

    func draw(in base: GraphicsContext, side: CGFloat) {
        guard side > 0 else { return }
        var context = base
        context.scaleBy(x: side / 100, y: side / 100)
        let point = 100 / side

        drawSaucer(in: context, point: point)
        drawGlass(in: context, point: point)
        drawSugar(in: context, point: point)
        if steam > 0.01 { drawSteam(in: context, point: point) }
    }

    // MARK: Tabak

    private func drawSaucer(in context: GraphicsContext, point: CGFloat) {
        let plate = Self.ellipse(x: 50, y: 86, rx: 43, ry: 9)
        context.fill(Self.ellipse(x: 50, y: 91, rx: 38, ry: 6), with: .color(.black.opacity(0.18)))
        context.fill(plate, with: .linearGradient(
            Gradient(colors: [Self.rgb(255, 253, 247), Self.rgb(241, 231, 214), Self.rgb(213, 196, 170)]),
            startPoint: CGPoint(x: 8, y: 80), endPoint: CGPoint(x: 92, y: 94)
        ))
        context.stroke(Self.ellipse(x: 50, y: 85.6, rx: 37.5, ry: 7),
                       with: .color(Self.rgb(181, 50, 42)), lineWidth: max(1.2, 0.6 * point))
        let edge = isDark ? Color.black.opacity(0.15) : Self.rgb(90, 62, 44).opacity(0.45)
        context.stroke(plate, with: .color(edge), lineWidth: max(1, 0.5 * point))
        context.fill(Self.ellipse(x: 52, y: 86.5, rx: 20, ry: 4), with: .color(Self.rgb(110, 40, 15).opacity(0.28)))
    }

    // MARK: Bardak ve çay

    private func drawGlass(in context: GraphicsContext, point: CGFloat) {
        let glassTint = Color.white.opacity(isDark ? 0.13 : 0.5)
        context.fill(Self.silhouette(inset: 0, closed: true), with: .color(glassTint))
        drawTea(in: context)

        let edge = isDark ? Self.rgb(255, 248, 235).opacity(0.78) : Self.rgb(70, 48, 36).opacity(0.62)
        context.stroke(Self.silhouette(inset: 0, closed: false), with: .color(edge),
                       style: StrokeStyle(lineWidth: max(1.3, 0.85 * point), lineCap: .round, lineJoin: .round))
        context.stroke(Self.foot, with: .color(Self.rgb(90, 40, 20).opacity(0.45)), lineWidth: max(1, 0.6 * point))
        context.stroke(Self.ellipse(x: 50, y: 23, rx: 21, ry: 2.8),
                       with: .color(Self.rgb(217, 164, 65)), lineWidth: max(1.3, 0.8 * point))
        context.stroke(Self.shine, with: .color(.white.opacity(0.75)),
                       style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private func drawTea(in context: GraphicsContext) {
        let top = 80 - min(max(level, 0), 1) * 49
        let body = Path(CGRect(x: 20, y: top, width: 60, height: 90 - top))
        var tea = context
        tea.clip(to: Self.silhouette(inset: 2, closed: true))
        // Tavşan kanı
        tea.fill(body, with: .linearGradient(
            Gradient(stops: [
                .init(color: Self.rgb(217, 88, 28), location: 0),
                .init(color: Self.rgb(181, 48, 15), location: 0.45),
                .init(color: Self.rgb(124, 21, 8), location: 1),
            ]),
            startPoint: CGPoint(x: 50, y: 30), endPoint: CGPoint(x: 50, y: 82)
        ))
        // Camın yuvarlaklığı: kenarlar koyu, solda ışık
        tea.fill(body, with: .linearGradient(
            Gradient(stops: [
                .init(color: Self.rgb(60, 5, 0).opacity(0.35), location: 0),
                .init(color: Self.rgb(255, 170, 70).opacity(0.28), location: 0.3),
                .init(color: Self.rgb(255, 120, 40).opacity(0), location: 0.6),
                .init(color: Self.rgb(60, 5, 0).opacity(0.4), location: 1),
            ]),
            startPoint: CGPoint(x: 28, y: 50), endPoint: CGPoint(x: 72, y: 50)
        ))
        tea.fill(Self.ellipse(x: 50, y: top, rx: 20, ry: 2.2), with: .color(Self.rgb(240, 138, 60)))
    }

    // MARK: Şeker ve buhar

    private func drawSugar(in context: GraphicsContext, point: CGFloat) {
        let cube = Self.polygon([(74, 80), (82, 78.5), (86, 80.5), (86, 87), (78, 88.5), (74, 86.5)])
        context.fill(cube, with: .color(.white))
        context.stroke(cube, with: .color(Self.rgb(90, 62, 44).opacity(0.5)), lineWidth: max(0.8, 0.4 * point))
        context.fill(Self.polygon([(78, 82), (86, 80.5), (86, 87), (78, 88.5)]),
                     with: .color(Self.rgb(150, 120, 90).opacity(0.25)))
    }

    private func drawSteam(in context: GraphicsContext, point: CGFloat) {
        for index in 0..<3 {
            let offset = Double(index)
            let phase = (time * 0.45 + offset * 0.37).truncatingRemainder(dividingBy: 1)
            let sway = sin(time * 1.7 + offset * 2) * 1.5
            let x = 41 + offset * 9, y = 20 - phase * 6
            var wisp = Path()
            wisp.move(to: CGPoint(x: x, y: y))
            wisp.addCurve(to: CGPoint(x: x + sway, y: y - 13),
                          control1: CGPoint(x: x - 5 + sway, y: y - 4),
                          control2: CGPoint(x: x + 5 + sway, y: y - 9))
            let strength = sin(.pi * phase) * steam * (isDark ? 0.75 : 0.6)
            let color = isDark ? Self.rgb(255, 250, 240) : Self.rgb(110, 85, 70)
            context.stroke(wisp, with: .color(color.opacity(strength)),
                           style: StrokeStyle(lineWidth: max(1.8, point), lineCap: .round))
        }
    }

    // MARK: Biçimler

    /// İnce belli siluet. `inset` cam kalınlığı kadar içeri çeker; `closed` değilse ağzı açık bırakılır.
    private static func silhouette(inset: CGFloat, closed: Bool) -> Path {
        let middle: CGFloat = 50, top: CGFloat = 23, bottom = 84 - inset * 1.6
        let rim = 21 - inset, waist = 12 - inset, belly = 20 - inset, base = 11.5 - inset
        var path = Path()
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: middle + x, y: y) }

        path.move(to: point(-rim, top))
        path.addCurve(to: point(-waist, top + 22),
                      control1: point(1.5 - rim, top + 10), control2: point(-waist, top + 13))
        path.addCurve(to: point(-belly, top + 42),
                      control1: point(-waist, top + 30), control2: point(-belly, top + 32))
        path.addCurve(to: point(-base, bottom - 2.5),
                      control1: point(-belly, top + 50), control2: point(-base - 2.5, bottom - 7))
        path.addQuadCurve(to: point(4 - base, bottom + 0.4), control: point(0.6 - base, bottom))
        path.addQuadCurve(to: point(base - 4, bottom + 0.4), control: point(0, bottom + 1.4))
        path.addQuadCurve(to: point(base, bottom - 2.5), control: point(base - 0.6, bottom))
        path.addCurve(to: point(belly, top + 42),
                      control1: point(base + 2.5, bottom - 7), control2: point(belly, top + 50))
        path.addCurve(to: point(waist, top + 22),
                      control1: point(belly, top + 32), control2: point(waist, top + 30))
        path.addCurve(to: point(rim, top),
                      control1: point(waist, top + 13), control2: point(rim - 1.5, top + 10))
        if closed { path.closeSubpath() }
        return path
    }

    private static let foot: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 38.5, y: 82))
        path.addQuadCurve(to: CGPoint(x: 42.5, y: 84.6), control: CGPoint(x: 39, y: 84.4))
        path.addQuadCurve(to: CGPoint(x: 57.5, y: 84.6), control: CGPoint(x: 50, y: 85.4))
        path.addQuadCurve(to: CGPoint(x: 61.5, y: 82), control: CGPoint(x: 61, y: 84.4))
        return path
    }()

    private static let shine: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 35.5, y: 30))
        path.addQuadCurve(to: CGPoint(x: 41.5, y: 43), control: CGPoint(x: 40, y: 36))
        path.move(to: CGPoint(x: 35, y: 59))
        path.addQuadCurve(to: CGPoint(x: 36.5, y: 72), control: CGPoint(x: 33.6, y: 66))
        return path
    }()

    private static func ellipse(x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }

    private static func polygon(_ corners: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.addLines(corners.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
    }
}
