import AppKit
import ChessPlay
import SudokuCore
import SwiftUI

/// Sudoku tablosunun ölçüleri. `size` çerçeve dahil toplam kenardır; satranç tahtasıyla aynı yeri kaplar.
struct SudokuGeometry: Equatable {
    let size: CGFloat
    /// Çerçeve kalınlığı
    let margin: CGFloat
    /// Tek kutunun kenarı
    let cell: CGFloat

    init(size: CGFloat) {
        self.size = size
        cell = max(1, ((size - 2 * size * 0.026) / 9 * 2).rounded(.down) / 2) // yarım noktaya oturur, Retina'da keskin
        margin = (size - cell * 9) / 2
    }

    var side: CGFloat { cell * 9 }

    func rect(of index: Int) -> CGRect {
        CGRect(x: CGFloat(index % 9) * cell, y: CGFloat(index / 9) * cell, width: cell, height: cell)
    }

    /// Tablonun içindeki noktanın kutusu
    func index(at point: CGPoint) -> Int? {
        let column = Int((point.x / cell).rounded(.down)), row = Int((point.y / cell).rounded(.down))
        guard (0..<9).contains(column), (0..<9).contains(row) else { return nil }
        return row * 9 + column
    }
}

/// Tablonun çizilecek hali. Çizim `body` dışında çalışır; gözlenen değerler burada okunur.
struct SudokuPaperModel: Equatable {
    var entries: [Int]
    var notes: [UInt16]
    var given: [Bool]
    var wrong: [Bool]
    var selected: Int?
    var hintCell: Int?
    var hintCells: [Int]

    @MainActor init(store: SudokuStore) {
        entries = store.entries
        notes = store.notes
        given = (0..<81).map { store.isGiven($0) }
        wrong = (0..<81).map { store.isWrong($0) }
        selected = store.selected
        hintCell = store.hint?.cell
        hintCells = store.hint?.cells ?? []
    }
}

/// Oynanabilir sudoku tablosu.
@MainActor struct SudokuGridView: View {
    let store: SudokuStore
    let size: CGFloat
    /// Panel açılır açılmaz rakam ve ok tuşları tabloya gitsin.
    var takesFocus = false
    @Environment(\.boardTheme) private var theme
    @FocusState private var isFocused: Bool

    var body: some View {
        let geometry = SudokuGeometry(size: size)
        ZStack {
            plate(geometry)
            ZStack {
                SudokuPaper(model: SudokuPaperModel(store: store), geometry: geometry, theme: theme)
                    .accessibilityHidden(true)
                SudokuAccessibilityLayer(store: store, geometry: geometry)
                SudokuInputView(geometry: geometry) { index in
                    isFocused = true
                    store.select(index)
                }
                .accessibilityHidden(true)
            }
            .frame(width: geometry.side, height: geometry.side)
        }
        .frame(width: size, height: size)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: { press in handle(press) })
        .onAppear { if takesFocus { isFocused = true } }
        .onChange(of: takesFocus) { _, takes in if takes { isFocused = true } }
        .onChange(of: store.lastEvent?.id) { announce() }
    }

    /// Satranç tahtasının çerçevesiyle aynı pahlı levha
    private func plate(_ geometry: SudokuGeometry) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.022, style: .continuous)
        return ZStack {
            shape.fill(theme.frame)
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.13), Color.clear, Color.black.opacity(0.2)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.28), Color.black.opacity(0.35)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1)
            Rectangle()
                .strokeBorder(theme.frameText.opacity(0.45), lineWidth: 1)
                .frame(width: geometry.side + 5, height: geometry.side + 5)
        }
        .accessibilityHidden(true)
    }

    // MARK: Klavye

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .option, .control]) else { return .ignored }
        switch press.key {
        case .upArrow: store.moveSelection(dx: 0, dy: -1)
        case .downArrow: store.moveSelection(dx: 0, dy: 1)
        case .leftArrow: store.moveSelection(dx: -1, dy: 0)
        case .rightArrow: store.moveSelection(dx: 1, dy: 0)
        case .delete, .deleteForward, .space: store.erase()
        default:
            let typed = press.characters.lowercased()
            if let digit = Int(typed), (1...9).contains(digit) {
                store.enter(digit)
            } else if typed == "0" {
                store.erase()
            } else if typed == "n" {
                store.isNoting.toggle()
            } else {
                return .ignored
            }
        }
        return .handled
    }

    // MARK: VoiceOver

    private func announce() {
        guard let event = store.lastEvent?.event else { return }
        switch event {
        case .hint: if let hint = store.hint { BoardSpeech.announce("\(hint.title). \(hint.text)") }
        case .illegal: BoardSpeech.announce("Bu rakam buraya uymuyor.")
        case .puzzleSolved: BoardSpeech.announce("Çözdün! Süre \(SudokuStore.clock(store.elapsed)).")
        default: break
        }
    }
}

// MARK: Çizim

@MainActor private struct SudokuPaper: View {
    let model: SudokuPaperModel
    let geometry: SudokuGeometry
    let theme: BoardTheme

    var body: some View {
        Canvas { context, _ in
            drawGround(&context)
            drawLines(&context)
            drawDigits(&context)
            drawMarks(&context)
        }
        .frame(width: geometry.side, height: geometry.side)
    }

    private var ink: Color { theme.frame }

    private func drawGround(_ context: inout GraphicsContext) {
        let side = geometry.side
        context.fill(Path(CGRect(x: 0, y: 0, width: side, height: side)), with: .color(theme.lightSquare))
        let selectedDigit = model.selected.map { model.entries[$0] } ?? 0
        let peers = Set(model.selected.map { SudokuPuzzle.peers(of: $0) } ?? [])
        for index in 0..<81 {
            let tint: Color?
            if index == model.selected {
                tint = theme.pen.opacity(0.24)
            } else if model.wrong[index] {
                tint = theme.check.opacity(0.22)
            } else if index == model.hintCell {
                tint = theme.hint.opacity(0.40)
            } else if model.hintCells.contains(index) {
                tint = theme.hint.opacity(0.18)
            } else if selectedDigit != 0, model.entries[index] == selectedDigit {
                tint = ink.opacity(0.18)
            } else if peers.contains(index) {
                tint = ink.opacity(0.08)
            } else {
                tint = nil
            }
            if let tint { context.fill(Path(geometry.rect(of: index)), with: .color(tint)) }
        }
    }

    private func drawLines(_ context: inout GraphicsContext) {
        let side = geometry.side
        var thin = Path(), thick = Path()
        for i in 1..<9 {
            let p = CGFloat(i) * geometry.cell
            if i % 3 == 0 {
                thick.move(to: CGPoint(x: p, y: 0)); thick.addLine(to: CGPoint(x: p, y: side))
                thick.move(to: CGPoint(x: 0, y: p)); thick.addLine(to: CGPoint(x: side, y: p))
            } else {
                thin.move(to: CGPoint(x: p, y: 0)); thin.addLine(to: CGPoint(x: p, y: side))
                thin.move(to: CGPoint(x: 0, y: p)); thin.addLine(to: CGPoint(x: side, y: p))
            }
        }
        context.stroke(thin, with: .color(ink.opacity(0.28)), lineWidth: 1)
        context.stroke(thick, with: .color(ink.opacity(0.9)), lineWidth: 2)
    }

    private func drawDigits(_ context: inout GraphicsContext) {
        let cell = geometry.cell
        let selectedDigit = model.selected.map { model.entries[$0] } ?? 0
        for index in 0..<81 {
            let rect = geometry.rect(of: index)
            let digit = model.entries[index]
            if digit != 0 {
                let isGiven = model.given[index]
                let color = isGiven ? ink : (model.wrong[index] ? theme.wrongInk : theme.pen)
                let text = Text(verbatim: "\(digit)")
                    .font(.system(size: cell * 0.6, weight: isGiven ? .bold : .medium, design: .serif))
                    .foregroundColor(color)
                context.draw(text, at: CGPoint(x: rect.midX, y: rect.midY))
                // Yanlış rakam renkten başka bir işaretle de ayrılır.
                if model.wrong[index] {
                    let bar = CGRect(x: rect.midX - cell * 0.2, y: rect.maxY - cell * 0.16, width: cell * 0.4, height: max(1.5, cell * 0.05))
                    context.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(theme.wrongInk))
                }
            } else if model.notes[index] != 0 {
                let step = (cell - 4) / 3
                for note in 1...9 where model.notes[index] & (UInt16(1) << UInt16(note)) != 0 {
                    let isEchoed = note == selectedDigit
                    let text = Text(verbatim: "\(note)")
                        .font(.system(size: cell * 0.27, weight: isEchoed ? .bold : .medium))
                        .foregroundColor(ink.opacity(isEchoed ? 1 : 0.78))
                    context.draw(text, at: CGPoint(x: rect.minX + 2 + (CGFloat((note - 1) % 3) + 0.5) * step,
                                                   y: rect.minY + 2 + (CGFloat((note - 1) / 3) + 0.5) * step))
                }
            }
        }
    }

    /// Seçili kutunun ve ipucunun çerçevesi
    private func drawMarks(_ context: inout GraphicsContext) {
        if let hint = model.hintCell, hint != model.selected {
            context.stroke(Path(geometry.rect(of: hint).insetBy(dx: 1.5, dy: 1.5)), with: .color(theme.hint), lineWidth: 2)
        }
        if let selected = model.selected {
            let color = selected == model.hintCell ? theme.hint : theme.pen
            context.stroke(Path(geometry.rect(of: selected).insetBy(dx: 1.5, dy: 1.5)), with: .color(color), lineWidth: 2.5)
        }
    }
}

// MARK: Erişilebilirlik

/// Okuma sırasıyla (sol üstten sağ alta) 81 erişilebilir kutu.
@MainActor private struct SudokuAccessibilityLayer: View {
    let store: SudokuStore
    let geometry: SudokuGeometry

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<9, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { column in cell(row * 9 + column) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sudoku tablosu")
    }

    private func cell(_ index: Int) -> some View {
        Color.clear
            .frame(width: geometry.cell, height: geometry.cell)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(index / 9 + 1). satır, \(index % 9 + 1). sütun, \(content(index))")
            .accessibilityValue(value(index))
            .accessibilityAddTraits(store.selected == index ? [.isButton, .isSelected] : [.isButton])
            .accessibilitySortPriority(Double(81 - index))
            .accessibilityAction { store.select(index) }
    }

    private func content(_ index: Int) -> String {
        let digit = store.entries[index]
        if digit != 0 { return store.isGiven(index) ? "\(digit), verilmiş" : "\(digit)" }
        let notes = (1...9).filter { store.notes[index] & (UInt16(1) << UInt16($0)) != 0 }
        return notes.isEmpty ? "boş" : "boş, notlar: " + notes.map(String.init).joined(separator: ", ")
    }

    private func value(_ index: Int) -> String {
        var parts: [String] = []
        if store.isWrong(index) { parts.append("yanlış") }
        if store.hint?.cell == index { parts.append("ipucu") }
        return parts.joined(separator: ", ")
    }
}

// MARK: Fare

/// Tıklamalar AppKit'ten alınır: etkin olmayan panelde ilk tıklama da sayılır, tablo tutulup pencere taşınmaz.
private struct SudokuInputView: NSViewRepresentable {
    let geometry: SudokuGeometry
    let onPress: (Int) -> Void

    func makeNSView(context: Context) -> SudokuInputNSView {
        let view = SudokuInputNSView()
        view.setAccessibilityElement(false)
        configure(view)
        return view
    }
    func updateNSView(_ view: SudokuInputNSView, context: Context) { configure(view) }

    private func configure(_ view: SudokuInputNSView) {
        view.geometry = geometry
        view.onPress = onPress
    }
}

private final class SudokuInputNSView: NSView {
    var geometry: SudokuGeometry?
    var onPress: ((Int) -> Void)?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { press(event) }
    /// Basılı tutup gezdirince seçim fareyi izler.
    override func mouseDragged(with event: NSEvent) { press(event) }

    private func press(_ event: NSEvent) {
        guard let index = geometry?.index(at: convert(event.locationInWindow, from: nil)) else { return }
        onPress?(index)
    }
}
