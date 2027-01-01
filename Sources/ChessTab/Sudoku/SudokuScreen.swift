import AppKit
import ChessCore
import ChessPlay
import SudokuCore
import SwiftUI

/// Sudoku masası: satranç ekranıyla aynı yeri kaplar, tablo tahtanın boyundadır.
@MainActor struct SudokuScreen: View {
    let store: SudokuStore
    let settings: AppSettings
    let panel: PanelState
    let navigate: (Screen) -> Void
    let openChess: () -> Void

    /// Çözüm kartı kapatılıp tabloya bakılıyor.
    @State private var hidesCard = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let padHeight: CGFloat = 56

    var body: some View {
        VStack(spacing: Gap.s) {
            SudokuHeader(store: store, panel: panel, navigate: navigate, openChess: openChess)
                .frame(height: PanelMetrics.header)
                .background(WindowDragHandle())
            SudokuGridView(store: store, size: CGFloat(settings.boardSize), takesFocus: panel.isVisible)
                .frame(width: CGFloat(settings.boardSize), height: CGFloat(settings.boardSize))
                .overlay { solvedOverlay }
            SudokuInfoSlot(store: store, showsMistakes: settings.sudokuChecksOn)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            SudokuNumberPad(store: store)
                .frame(height: Self.padHeight)
            SudokuActionRow(store: store, navigate: navigate, openChess: openChess)
                .frame(height: PanelMetrics.actions)
        }
        .onChange(of: store.puzzle) { hidesCard = false }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.2), value: store.isSolved)
    }

    @ViewBuilder private var solvedOverlay: some View {
        if store.isSolved, !hidesCard, let puzzle = store.puzzle {
            SudokuSolvedCard(store: store, level: puzzle.level,
                             next: { store.start(puzzle.level) },
                             chooseLevel: { navigate(.sudokuHome) },
                             dismiss: { withAnimation(.easeOut(duration: 0.2)) { hidesCard = true } })
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
    }
}

// MARK: Başlık

@MainActor private struct SudokuHeader: View {
    let store: SudokuStore
    let panel: PanelState
    let navigate: (Screen) -> Void
    let openChess: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        HStack(spacing: Gap.xs) {
            IdentityLabel(colors: SudokuArt.colors, symbol: "square.grid.3x3.fill", name: store.title, detail: detail, rating: nil)
                .allowsHitTesting(false)
            Spacer(minLength: Gap.xs)
            IconButton(symbol: "checkerboard.rectangle", label: "Satranca geç", action: openChess)
            IconButton(symbol: panel.isPinned ? "pin.fill" : "pin",
                       label: panel.isPinned ? "Sabitlemeyi kaldır (⌘P)" : "Sabitle (⌘P)",
                       isActive: panel.isPinned) { panel.togglePin() }
            menu
        }
    }

    private var detail: String {
        guard let puzzle = store.puzzle else { return store.status }
        return "\(puzzle.level.name) · \(store.status)"
    }

    private var menu: some View {
        Menu {
            Button("Yeni sudoku…") { navigate(.sudokuHome) }
            Button("Baştan başla") { store.restart() }
                .disabled(!store.hasProgress)
            Divider()
            Button("Satranca geç", action: openChess)
            Divider()
            Button("Ayarlar…") { navigate(.settings) }
            Button("ChessTab’dan çık") { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.text)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Menü")
        .accessibilityLabel("Menü")
    }
}

enum SudokuArt {
    /// Sudokunun simge renkleri
    static let colors = ["4E8F8A", "1F4F52"]

    static func colors(for level: SudokuLevel) -> [String] {
        switch level {
        case .easy: return ["6FA66B", "2F6A3A"]
        case .medium: return ["D9A441", "8C5A1F"]
        case .hard: return ["C96A4A", "7A2A1F"]
        case .expert: return ["7A6AB8", "2E2560"]
        }
    }
}

// MARK: Süre, sayaçlar ve ipucu

@MainActor private struct SudokuInfoSlot: View {
    let store: SudokuStore
    let showsMistakes: Bool
    @Environment(\.boardTheme) private var theme

    var body: some View {
        ZStack {
            if let hint = store.hint {
                hintCard(hint).transition(.opacity)
            } else {
                summary.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card()
        .animation(.easeOut(duration: 0.2), value: store.hint)
    }

    private var summary: some View {
        VStack(spacing: Gap.s) {
            HStack(spacing: 0) {
                // Saat her saniye yeniden okunur.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Figure(value: SudokuStore.clock(store.elapsed), caption: store.isSolved || store.idleLeft > 0 ? "süre" : "saat duruyor")
                }
                Figure(value: "\(store.emptyCount)", caption: "boş kutu")
                if showsMistakes { Figure(value: "\(store.mistakes)", caption: "hata") }
                Figure(value: "\(store.hintCount)", caption: "ipucu")
            }
            Text(verbatim: tip)
                .font(.system(size: 11.5))
                .foregroundStyle(store.isFull && !store.isSolved ? MoveQuality.mistake.panelTint(isDark: theme.isDark) : theme.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, Gap.m)
    }

    private var tip: String {
        if store.isSolved { return "Eline sağlık. Yeni bir bulmacaya ne dersin?" }
        if store.isFull { return store.status }
        if store.isNoting { return "Not kipi açık: rakamlar kutuya küçük not olarak düşer." }
        return "Kutuyu seç, rakamı yaz. N not kipini açar, ok tuşları tabloda gezdirir."
    }

    private func hintCard(_ hint: SudokuHint) -> some View {
        VStack(alignment: .leading, spacing: Gap.xs) {
            HStack(spacing: Gap.s) {
                Image(systemName: hint.kind == .fix ? "exclamationmark.triangle.fill" : "lightbulb.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .accessibilityHidden(true)
                Text(verbatim: hint.title)
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                IconButton(symbol: "xmark", label: "İpucunu kapat") { store.dismissHint() }
            }
            .frame(height: 24)
            Text(verbatim: hint.text)
                .font(.system(size: 12.5))
                .foregroundStyle(theme.text)
                .lineLimit(5)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            Text(verbatim: hint.kind == .fix ? "İpucu’na yeniden basarsan yanlış rakamı silerim." : "İpucu’na yeniden basarsan rakamı yerleştiririm.")
                .font(.system(size: 11))
                .foregroundStyle(theme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, Gap.m)
        .padding(.vertical, Gap.s)
    }
}

// MARK: Rakamlar

@MainActor private struct SudokuNumberPad: View {
    let store: SudokuStore

    var body: some View {
        HStack(spacing: Gap.xs) {
            ForEach(1...9, id: \.self) { digit in
                SudokuPadButton(digit: digit, remaining: max(0, store.remaining(digit)), isNoted: isNoted(digit), isNoting: store.isNoting) {
                    store.enter(digit)
                }
            }
        }
        .disabled(store.isSolved)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(store.isNoting ? "Rakamlar, not kipi" : "Rakamlar")
    }

    /// Seçili kutuda bu rakam not alınmış mı
    private func isNoted(_ digit: Int) -> Bool {
        guard store.isNoting, let cell = store.selected else { return false }
        return store.notes[cell] & (UInt16(1) << UInt16(digit)) != 0
    }
}

@MainActor private struct SudokuPadButton: View {
    let digit: Int
    let remaining: Int
    let isNoted: Bool
    let isNoting: Bool
    let action: () -> Void
    @Environment(\.boardTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(verbatim: "\(digit)")
                    .font(.system(size: isNoting ? 17 : 21, weight: .semibold, design: .serif))
                    .foregroundStyle(isNoting ? theme.accent : theme.text)
                    .frame(height: 26)
                Text(verbatim: remaining > 0 ? "\(remaining)" : "✓")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(shape.fill(isNoted ? theme.accent.opacity(0.18) : (hovering && isEnabled ? theme.text.opacity(0.08) : theme.surface)))
            .overlay(shape.strokeBorder(isNoting ? theme.accent.opacity(isNoted ? 1 : 0.5) : theme.text.opacity(0.10), lineWidth: isNoted ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? (remaining == 0 && !isNoting ? 0.45 : 1) : 0.4)
        .onHover { hovering = $0 }
        .help(remaining > 0 ? "\(digit): tabloya \(remaining) tane daha girecek" : "\(digit): hepsi yerinde")
        .accessibilityLabel(remaining > 0 ? "\(digit), \(remaining) tane kaldı" : "\(digit), tamamlandı")
        .accessibilityAddTraits(isNoted ? .isSelected : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }
}

// MARK: Eylemler

@MainActor private struct SudokuActionRow: View {
    let store: SudokuStore
    let navigate: (Screen) -> Void
    let openChess: () -> Void

    var body: some View {
        HStack(spacing: Gap.s) {
            if store.isSolved { finishedActions } else { playActions }
        }
    }

    @ViewBuilder private var playActions: some View {
        action("Geri al", "arrow.uturn.backward", help: "Son yaptığını geri al (⌘Z)") { store.undo() }
            .disabled(!store.canUndo)
        action("Sil", "eraser", help: "Seçili kutuyu boşalt (⌫)") { store.erase() }
            .disabled(!canErase)
        Button { store.isNoting.toggle() } label: { Label("Not", systemImage: store.isNoting ? "pencil.circle.fill" : "pencil") }
            .buttonStyle(CompactButtonStyle(prominent: store.isNoting))
            .help(store.isNoting ? "Not kipini kapat (N)" : "Rakamları küçük not olarak yaz (N)")
            .accessibilityAddTraits(store.isNoting ? .isSelected : [])
        Button { store.requestHint() } label: { Label(hintTitle, systemImage: "lightbulb") }
            .buttonStyle(CompactButtonStyle(prominent: store.hint != nil))
            .help(store.hint == nil ? "Sıradaki adımı gerekçesiyle göster (⌘I)" : "İpucunu uygula (⌘I)")
    }

    @ViewBuilder private var finishedActions: some View {
        Button { if let level = store.puzzle?.level { store.start(level) } } label: { Label("Yeni bulmaca", systemImage: "plus") }
            .buttonStyle(CompactButtonStyle(prominent: true))
            .help("Aynı düzeyde yeni bir bulmaca")
        action("Düzey seç", "slider.horizontal.3", help: "Başka bir düzey ya da günün sudokusu (⌘N)") { navigate(.sudokuHome) }
        action("Satranç", "checkerboard.rectangle", help: "Satranca geç", perform: openChess)
    }

    private var hintTitle: String {
        guard let hint = store.hint else { return "İpucu" }
        return hint.kind == .fix ? "Sil" : "Yerleştir"
    }

    private var canErase: Bool {
        guard let cell = store.selected, !store.isGiven(cell) else { return false }
        return store.entries[cell] != 0 || store.notes[cell] != 0
    }

    private func action(_ title: String, _ symbol: String, help: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Label(title, systemImage: symbol) }
            .buttonStyle(CompactButtonStyle())
            .help(help)
    }
}

// MARK: Çözüm kartı

/// Bulmaca çözülünce tablonun üstünde beliren kart.
@MainActor private struct SudokuSolvedCard: View {
    let store: SudokuStore
    let level: SudokuLevel
    let next: () -> Void
    let chooseLevel: () -> Void
    let dismiss: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.background.opacity(0.5))
                .onTapGesture(perform: dismiss)
            content
                .padding(Gap.l)
                .frame(width: 284)
                .background(shape.fill(theme.background))
                .overlay(shape.strokeBorder(theme.accent.opacity(0.55), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    private var content: some View {
        VStack(spacing: Gap.m) {
            VStack(spacing: Gap.xs) {
                Text(verbatim: "Çözdün!")
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .foregroundStyle(theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: note)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 0) {
                Figure(value: SudokuStore.clock(store.elapsed), caption: "süre")
                Figure(value: "\(store.mistakes)", caption: "hata")
                Figure(value: "\(store.hintCount)", caption: "ipucu")
            }
            VStack(spacing: Gap.s) {
                Button(action: next) {
                    Label("Yeni bulmaca: \(level.name)", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ThemedButtonStyle(prominent: true))
                Button("Düzey seç", action: chooseLevel)
                    .buttonStyle(CompactButtonStyle())
                    .help("Başka bir düzey ya da günün sudokusu")
            }
        }
        .overlay(alignment: .topTrailing) {
            IconButton(symbol: "xmark", label: "Tabloya bak", action: dismiss)
                .offset(x: Gap.s, y: -Gap.s)
        }
    }

    private var note: String {
        var parts = [store.day == nil ? "\(level.name) bulmaca tamam." : "Günün sudokusu tamam."]
        if store.day != nil, store.dailyStreak > 1 { parts.append("Serin \(store.dailyStreak) gün oldu.") }
        let best = store.stats.best[level.rawValue]
        if store.stats.solved[level.rawValue] > 1, best == store.elapsed { parts.append("Bu düzeydeki en iyi süren!") }
        if store.mistakes == 0, store.hintCount == 0 { parts.append("Hatasız ve ipuçsuz.") }
        return parts.joined(separator: " ")
    }
}
