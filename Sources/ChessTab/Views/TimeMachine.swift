import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Türkçe notasyonla yatay hamle şeridi.
@MainActor struct MoveStrip: View {
    let store: GameStore
    let showsQuality: Bool
    @Environment(\.boardTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 1) {
                    StartChip(isCurrent: store.ply == 0) { store.show(ply: 0) }.id(0)
                    ForEach(Array(store.game.sans.enumerated()), id: \.offset) { item in
                        chip(at: item.offset, san: item.element).id(item.offset + 1)
                    }
                    if let result = store.result { resultLabel(result) }
                }
                .padding(.horizontal, Gap.xs)
            }
            .onAppear { proxy.scrollTo(store.ply, anchor: .center) }
            .onChange(of: store.ply) { _, ply in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                    proxy.scrollTo(ply, anchor: .center)
                }
            }
        }
        .frame(maxHeight: .infinity)
        .background(shape.fill(theme.surface))
        .clipShape(shape)
        .accessibilityLabel("Hamle listesi")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    private func chip(at index: Int, san: String) -> some View {
        MoveChip(number: numberLabel(index),
                 san: turkishSAN(san),
                 quality: showsQuality ? store.reviews[index]?.quality : nil,
                 isCurrent: store.ply == index + 1) { store.show(ply: index + 1) }
    }

    /// Beyazın hamlesinde "4.", siyahla başlayan konumda ilk hamlede "4…"
    private func numberLabel(_ index: Int) -> String? {
        guard index < store.game.positions.count else { return nil }
        let position = store.game.positions[index]
        if position.sideToMove == .white { return "\(position.fullmoveNumber)." }
        return index == 0 ? "\(position.fullmoveNumber)…" : nil
    }

    private func resultLabel(_ result: GameResult) -> some View {
        Text(verbatim: result.winner == nil ? "½–½" : (result.winner == .white ? "1–0" : "0–1"))
            .font(.system(size: 12, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(theme.accent)
            .padding(.horizontal, Gap.xs)
            .fixedSize()
    }
}

@MainActor private struct StartChip: View {
    let isCurrent: Bool
    let action: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: "house")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(isCurrent ? theme.text : theme.secondaryText)
                .frame(width: 22, height: 20)
                .background(RoundedRectangle(cornerRadius: 5).fill(theme.accent.opacity(isCurrent ? 0.26 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Başlangıç konumu")
        .accessibilityLabel("Başlangıç konumu")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

@MainActor private struct MoveChip: View {
    let number: String?
    let san: String
    let quality: MoveQuality?
    let isCurrent: Bool
    let action: () -> Void
    @Environment(\.boardTheme) private var theme
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 1) {
            if let number {
                Text(verbatim: number)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryText)
                    .padding(.leading, Gap.xs)
                    .accessibilityHidden(true)
            }
            Button(action: action) { label }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .help(quality?.title ?? "Bu konuma git")
                .accessibilityLabel(accessibilityText)
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
        }
        .fixedSize()
    }

    private var label: some View {
        HStack(spacing: 2) {
            Text(verbatim: san)
                .font(.system(size: 12, weight: isCurrent ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(theme.text)
            if let quality, quality != .good, quality != .book {
                Text(verbatim: quality.symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(quality.panelTint(isDark: theme.isDark))
            }
        }
        .padding(.horizontal, 5)
        .frame(height: 20)
        .background(RoundedRectangle(cornerRadius: 5).fill(background))
        .contentShape(Rectangle())
    }

    private var background: Color {
        if isCurrent { return theme.accent.opacity(0.26) }
        return theme.text.opacity(hovering ? 0.08 : 0)
    }
    private var accessibilityText: String {
        [number, san, quality?.title].compactMap { $0 }.joined(separator: " ")
    }
}

/// Geri / kaydırıcı / ileri / canlı.
@MainActor struct TimeMachineBar: View {
    let store: GameStore
    let showsGraph: Bool

    var body: some View {
        HStack(spacing: Gap.xs) {
            IconButton(symbol: "backward.frame.fill", label: "Önceki hamle (⌘[)") { store.stepBack() }
                .disabled(store.ply == 0)
            Scrubber(store: store, showsGraph: showsGraph)
                .disabled(store.game.moves.isEmpty)
            IconButton(symbol: "forward.frame.fill", label: "Sonraki hamle (⌘])") { store.stepForward() }
                .disabled(store.isLive)
            LiveButton(isLive: store.isLive) { store.goLive() }
        }
    }
}

@MainActor private struct LiveButton: View {
    let isLive: Bool
    let action: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: Gap.xs) {
                Circle()
                    .fill(isLive ? MoveQuality.best.panelTint(isDark: theme.isDark) : theme.accent)
                    .frame(width: 6, height: 6)
                Text(verbatim: "Canlı").font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(isLive ? theme.secondaryText : theme.text)
            .frame(width: 56, height: 22)
            .background(Capsule().fill(theme.accent.opacity(isLive ? 0 : 0.24)))
            .overlay(Capsule().strokeBorder(theme.text.opacity(0.14), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isLive)
        .help(isLive ? "Güncel konumdasın" : "Güncel konuma dön (⌘L)")
        .accessibilityLabel(isLive ? "Güncel konumdasın" : "Güncel konuma dön")
    }
}

/// Oyunun üstünde gezinme çubuğu; arkasında oyunun gidişatı (yukarısı alttaki tarafın lehine).
@MainActor private struct Scrubber: View {
    let store: GameStore
    let showsGraph: Bool
    @Environment(\.boardTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let count = store.game.moves.count
        let ply = store.ply
        GeometryReader { geometry in
            let width = max(1, geometry.size.width - Self.inset * 2)
            let height = geometry.size.height
            ZStack(alignment: .topLeading) {
                if showsGraph { graph(width: width, height: height, count: count) }
                track(width: width, height: height, count: count, ply: ply)
            }
            .frame(width: geometry.size.width, height: height, alignment: .topLeading)
            .overlay {
                HorizontalDragArea { location in
                    guard isEnabled, count > 0 else { return }
                    let fraction = min(1, max(0, (location - Self.inset) / width))
                    let target = Int((fraction * CGFloat(count)).rounded())
                    if target != store.ply { store.show(ply: target) }
                }
            }
        }
        .opacity(isEnabled ? 1 : 0.4)
        .help("Oyunun geçmişinde gezin")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Zaman makinesi")
        .accessibilityValue("\(ply). hamle, toplam \(count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: store.stepForward()
            case .decrement: store.stepBack()
            @unknown default: break
            }
        }
    }

    private static let inset: CGFloat = 6
    private static let trackOffset: CGFloat = 6

    private func x(_ ply: Int, width: CGFloat, count: Int) -> CGFloat {
        count == 0 ? Self.inset : Self.inset + width * CGFloat(ply) / CGFloat(count)
    }

    private func track(width: CGFloat, height: CGFloat, count: Int, ply: Int) -> some View {
        let thumbX = count == 0 ? Self.inset + width : x(ply, width: width, count: count)
        let y = height - Self.trackOffset
        return ZStack(alignment: .topLeading) {
            Capsule()
                .fill(theme.text.opacity(0.18))
                .frame(width: width, height: 3)
                .offset(x: Self.inset, y: y - 1.5)
            Capsule()
                .fill(theme.accent)
                .frame(width: max(0, thumbX - Self.inset), height: 3)
                .offset(x: Self.inset, y: y - 1.5)
            Circle()
                .fill(theme.accent)
                .overlay(Circle().strokeBorder(theme.background, lineWidth: 1.5))
                .frame(width: 12, height: 12)
                .offset(x: thumbX - 6, y: y - 6)
        }
    }

    /// (yarım hamle, alttaki tarafın kazanma olasılığı)
    private var samples: [(ply: Int, value: CGFloat)] {
        store.reviews.keys.sorted().compactMap { index in
            guard let review = store.reviews[index], index < store.game.moves.count else { return nil }
            let white = CGFloat(Coach.winProbability(review.evaluation))
            return (index + 1, store.bottomColor == .white ? white : 1 - white)
        }
    }

    private func graph(width: CGFloat, height: CGFloat, count: Int) -> some View {
        let baseline = height - Self.trackOffset
        let top: CGFloat = 2
        var points: [CGPoint] = []
        if count > 0, let last = samples.last {
            points.append(CGPoint(x: Self.inset, y: baseline - (baseline - top) * 0.5))
            for sample in samples {
                points.append(CGPoint(x: x(sample.ply, width: width, count: count),
                                      y: baseline - (baseline - top) * min(1, max(0, sample.value))))
            }
            points.append(CGPoint(x: Self.inset + width, y: baseline - (baseline - top) * min(1, max(0, last.value))))
        }
        return ZStack(alignment: .topLeading) {
            GraphShape(points: points, baseline: baseline, isClosed: true)
                .fill(theme.accent.opacity(0.16))
            GraphShape(points: points, baseline: baseline, isClosed: false)
                .stroke(theme.accent.opacity(0.55), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// AppKit girdisi: arka planından taşınabilen panelde sürükleme pencereyi oynatmaz, ilk tıklama da işler.
private struct HorizontalDragArea: NSViewRepresentable {
    let onDrag: (CGFloat) -> Void

    func makeNSView(context: Context) -> DragAreaView {
        let view = DragAreaView()
        view.setAccessibilityElement(false)
        view.onDrag = onDrag
        return view
    }
    func updateNSView(_ view: DragAreaView, context: Context) { view.onDrag = onDrag }
}

private final class DragAreaView: NSView {
    var onDrag: ((CGFloat) -> Void)?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { report(event) }
    override func mouseDragged(with event: NSEvent) { report(event) }
    private func report(_ event: NSEvent) { onDrag?(convert(event.locationInWindow, from: nil).x) }
}

private struct GraphShape: Shape {
    let points: [CGPoint]
    let baseline: CGFloat
    let isClosed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first, let last = points.last, points.count > 1 else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        if isClosed {
            path.addLine(to: CGPoint(x: last.x, y: baseline))
            path.addLine(to: CGPoint(x: first.x, y: baseline))
            path.closeSubpath()
        }
        return path
    }
}

private extension GameStore {
    /// Son konum canlıdır; diğerleri geçmiş olarak gösterilir.
    func show(ply: Int) {
        if ply >= game.moves.count { goLive() } else { view(ply: ply) }
    }
}
