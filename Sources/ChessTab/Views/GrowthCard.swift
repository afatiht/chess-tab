import ChessPlay
import SwiftUI

/// "Gelişimin": seçilen dönemde puanın ve isabetin seyri. Fare grafikte gezdikçe o maç yazılır.
@MainActor struct GrowthCard: View {
    let progress: PlayerProgress
    /// Son kaç maç; 0: hepsi, nil: seçilmedi
    @State private var chosenSpan: Int?
    @State private var pick: Int?
    @Environment(\.boardTheme) private var theme

    init(progress: PlayerProgress, span: Int? = nil, pick: Int? = nil) {
        self.progress = progress
        _chosenSpan = State(initialValue: span)
        _pick = State(initialValue: pick)
    }

    var body: some View {
        let slice = progress.slice(span)
        VStack(alignment: .leading, spacing: Gap.s) {
            SectionTitle("Gelişimin")
            if slice.points.count > 1 {
                if progress.spans.count > 1 { spanPicker }
                readout(slice)
                ratingPlot(slice)
                ends(slice)
                figures(slice)
                if slice.accuracies.count > 1 {
                    accuracyTitle
                    accuracyPlot(slice)
                } else {
                    note("Koç açıkken oynadığın maçlarda hamlelerinin isabeti de burada görünür.")
                }
            } else {
                note("İlk maçını bitirince puanının ve isabetinin seyri burada görünecek.")
            }
        }
        .padding(Gap.m)
        .card()
    }

    private var span: Int? {
        guard let chosenSpan else { return progress.usualSpan }
        let span = chosenSpan > 0 ? chosenSpan : nil
        return progress.spans.contains(span) ? span : progress.usualSpan
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12))
            .foregroundStyle(theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var spanPicker: some View {
        HStack(spacing: Gap.xs) {
            ForEach(progress.spans, id: \.self) { option in
                Button(PlayerProgress.title(of: option)) {
                    chosenSpan = option ?? 0
                    pick = nil
                }
                .buttonStyle(CompactButtonStyle(prominent: option == span))
                .accessibilityAddTraits(option == span ? .isSelected : [])
            }
        }
    }

    // MARK: Okunan maç

    /// Üstünde durulan maç; yoksa sonuncusu
    private func point(_ slice: PlayerProgress.Slice) -> PlayerProgress.Slice.Point {
        slice.points[min(pick ?? slice.points.count - 1, slice.points.count - 1)]
    }

    private func readout(_ slice: PlayerProgress.Slice) -> some View {
        let point = point(slice)
        return VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.xs + 2) {
                Text(verbatim: "\(point.rating)")
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.text)
                Text(verbatim: "puan")
                if let change = point.game?.change {
                    Text(verbatim: PanelText.signed(change)).fontWeight(.semibold).foregroundStyle(theme.text)
                }
                if let accuracy = point.game?.accuracy { Text(verbatim: "isabet %\(accuracy)") }
            }
            Text(verbatim: point.caption).font(.system(size: 11))
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(theme.secondaryText)
        .accessibilityHidden(true)
    }

    private func spoken(_ slice: PlayerProgress.Slice) -> String {
        let point = point(slice)
        return ["\(point.rating) puan", point.game?.change.map(PanelText.signed), point.game?.accuracy.map { "isabet %\($0)" }, point.caption]
            .compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Grafikler

    private func ratingPlot(_ slice: PlayerProgress.Slice) -> some View {
        let last = slice.points.count - 1
        return Plot(label: "Puanının seyri", value: spoken(slice), ticks: slice.ticks, range: slice.range, lines: slice.thresholds,
                    count: slice.points.count, pick: $pick, mark: (min(pick ?? last, last), point(slice).rating)) { scale in
            let curve = slice.points.map { scale.point($0.id, Double($0.rating)) }
            Path { path in
                path.addLines(curve)
                path.addLine(to: CGPoint(x: scale.size.width, y: scale.size.height))
                path.addLine(to: CGPoint(x: 0, y: scale.size.height))
                path.closeSubpath()
            }
            .fill(theme.accent.opacity(0.10))
            Path { $0.addLines(curve) }.stroke(theme.accent, style: Self.curveStyle)
        }
        .frame(height: 140)
        .padding(.top, Gap.xs)
    }

    private func accuracyPlot(_ slice: PlayerProgress.Slice) -> some View {
        let mark = pick.flatMap { index in slice.accuracies.first { $0.id == index } }.map { ($0.id, $0.value) }
        return Plot(label: "İsabetinin seyri", value: spoken(slice), ticks: slice.accuracyTicks, range: slice.accuracyRange, lines: [],
                    count: slice.points.count, pick: $pick, mark: mark) { scale in
            Path { path in
                for item in slice.accuracies {
                    let center = scale.point(item.id, Double(item.value))
                    path.addEllipse(in: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5))
                }
            }
            .fill(theme.secondaryText.opacity(0.75))
            Path { $0.addLines(slice.accuracies.map { scale.point($0.id, $0.trend) }) }.stroke(theme.accent, style: Self.curveStyle)
        }
        .frame(height: 88)
        .padding(.vertical, Gap.xs)
    }

    private static let curveStyle = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)

    private func ends(_ slice: PlayerProgress.Slice) -> some View {
        HStack {
            Text(verbatim: "\(slice.first). maç")
            Spacer(minLength: 0)
            if slice.last > slice.first { Text(verbatim: "\(slice.last). maç") }
        }
        .font(.system(size: 10.5))
        .monospacedDigit()
        .foregroundStyle(theme.secondaryText)
        .padding(.leading, PlotScale.gutter)
        .accessibilityHidden(true)
    }

    private func figures(_ slice: PlayerProgress.Slice) -> some View {
        HStack(spacing: 0) {
            Figure(value: PanelText.signed(slice.change), caption: "puan")
            Figure(value: slice.score.map { "%\($0)" } ?? "–", caption: "başarı")
            Figure(value: slice.averageAccuracy.map { "%\($0)" } ?? "–", caption: "isabet")
            Figure(value: slice.averageMoves.map { "\($0)" } ?? "–", caption: "hamle")
        }
        .padding(.vertical, Gap.xs)
        .help("Seçili dönemde puanının değişimi, başarı oranın, ortalama isabetin ve maç başına hamle sayısı")
    }

    private var accuracyTitle: some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.xs + 1) {
            Text(verbatim: "Hamlelerinin isabeti")
                .font(.system(size: 13, weight: .semibold, design: .serif))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Gap.xs)
            Circle().fill(theme.secondaryText).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 2 }
            Text(verbatim: "maç")
            Capsule().fill(theme.accent).frame(width: 14, height: 2).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
            Text(verbatim: "son 5 maçın ortalaması")
        }
        .font(.system(size: 10.5))
        .foregroundStyle(theme.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

// MARK: Grafik çerçevesi

/// Maç sırasını ve değeri çizim alanındaki yere çevirir.
struct PlotScale {
    /// Eksen sayılarının yeri
    static let gutter: CGFloat = 32

    let size: CGSize
    let range: ClosedRange<Int>
    let count: Int

    func x(_ index: Int) -> CGFloat { size.width * CGFloat(index) / CGFloat(max(1, count - 1)) }
    func y(_ value: Double) -> CGFloat {
        size.height * (1 - CGFloat(value - Double(range.lowerBound)) / CGFloat(max(1, range.upperBound - range.lowerBound)))
    }
    func point(_ index: Int, _ value: Double) -> CGPoint { CGPoint(x: x(index), y: y(value)) }
    func index(at x: CGFloat) -> Int {
        let share = min(1, max(0, x / max(1, size.width)))
        return Int((share * CGFloat(count - 1)).rounded())
    }
}

/// Izgara, eksen sayıları, derece sınırları ve seçili maçın çizgisi. Web'deki karşılığı `stats.js` içindeki `Plot`tur.
@MainActor private struct Plot<Ink: View>: View {
    let label: String
    let value: String
    let ticks: [Int]
    let range: ClosedRange<Int>
    let lines: [PlayerProgress.Slice.Threshold]
    let count: Int
    @Binding var pick: Int?
    /// Noktayla gösterilen maç ve değeri
    let mark: (index: Int, value: Int)?
    @ViewBuilder let ink: (PlotScale) -> Ink
    @Environment(\.boardTheme) private var theme

    var body: some View {
        GeometryReader { geometry in
            let size = CGSize(width: max(1, geometry.size.width - PlotScale.gutter), height: geometry.size.height)
            let scale = PlotScale(size: size, range: range, count: count)
            ZStack(alignment: .topLeading) {
                ForEach(ticks, id: \.self) { tick in
                    Text(verbatim: "\(tick)")
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize()
                        .frame(width: PlotScale.gutter, height: 12, alignment: .leading)
                        .offset(y: scale.y(Double(tick)) - 6)
                }
                canvas(scale)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location): pick = scale.index(at: location.x)
                        case .ended: pick = nil
                        }
                    }
                    .offset(x: PlotScale.gutter)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            let now = pick ?? count - 1
            pick = min(count - 1, max(0, direction == .increment ? now + 1 : now - 1))
        }
    }

    private func canvas(_ scale: PlotScale) -> some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                for tick in ticks {
                    path.move(to: CGPoint(x: 0, y: scale.y(Double(tick))))
                    path.addLine(to: CGPoint(x: scale.size.width, y: scale.y(Double(tick))))
                }
            }
            .stroke(theme.text.opacity(0.10), lineWidth: 1)
            ink(scale)
            ForEach(lines) { line in threshold(line, y: scale.y(Double(line.rank.floor)), scale) }
            if let pick {
                Rectangle()
                    .fill(theme.text.opacity(0.5))
                    .frame(width: 1, height: scale.size.height)
                    .offset(x: scale.x(min(pick, count - 1)))
            }
            if let mark {
                Circle()
                    .fill(theme.accent)
                    .overlay(Circle().strokeBorder(theme.surface, lineWidth: 2))
                    .frame(width: 12, height: 12)
                    .offset(x: scale.x(mark.index) - 6, y: scale.y(Double(mark.value)) - 6)
            }
        }
    }

    /// Kesik çizgi ve derecenin adı; tepeye yakınsa ad çizginin altına iner.
    @ViewBuilder private func threshold(_ line: PlayerProgress.Slice.Threshold, y: CGFloat, _ scale: PlotScale) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: scale.size.width, y: y))
        }
        .stroke(theme.text.opacity(0.42), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        Text(verbatim: "\(line.rank.name) \(line.rank.floor)")
            .font(.system(size: 10))
            .foregroundStyle(theme.text)
            .fixedSize()
            .shadow(color: theme.surface, radius: 1.5)
            .shadow(color: theme.surface, radius: 1.5)
            .padding(.horizontal, 4)
            .frame(width: scale.size.width, alignment: line.isTrailing ? .trailing : .leading)
            .offset(y: y < 16 ? y + 2 : y - 15)
    }
}
