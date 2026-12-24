import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Paneli açıp kapatan kısayolu gösterir; "Değiştir"den sonra basılan ilk uygun tuşu alır.
@MainActor struct ShortcutRecorder: View {
    let settings: AppSettings
    let panel: PanelState
    @State private var monitor: Any?
    /// Basılan kısayolun neden olmadığı
    @State private var problem: String?
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.xs) {
            HStack(spacing: Gap.s) {
                Button(isRecording ? "Yeni kısayola bas…" : "Değiştir: \(settings.hotkey.label)") {
                    if isRecording { stop() } else { start() }
                }
                .buttonStyle(CompactButtonStyle(prominent: isRecording))
                .help(isRecording ? "Vazgeçmek için Esc" : "Başka bir kısayol seç")
                .accessibilityLabel(isRecording ? "Yeni kısayola bas, vazgeçmek için Esc" : "Kısayolu değiştir, şimdiki \(settings.hotkey.spoken)")
                if settings.hotkey != .standard {
                    Button("Varsayılana dön") { stop(); settings.hotkey = .standard }
                        .buttonStyle(CompactButtonStyle())
                        .help("\(PanelShortcut.standard.label) kısayoluna dön")
                }
            }
            if let message = problem ?? panel.shortcutMessage {
                Text(verbatim: message)
                    .font(.system(size: 11))
                    .foregroundStyle(MoveQuality.mistake.panelTint(isDark: theme.isDark))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear { stop() }
        .onChange(of: panel.isVisible) { _, visible in if !visible { stop() } }
    }

    private var isRecording: Bool { monitor != nil }

    private func start() {
        problem = nil
        // Şimdiki kısayola yeniden basmak paneli kapatmasın.
        panel.isRecordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { record(event) }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panel.isRecordingShortcut = false
    }

    private func record(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == 53, modifiers.isEmpty { problem = nil; stop(); return }
        guard let key = Self.name(of: event) else { return }
        let shortcut = PanelShortcut(keyCode: Int(event.keyCode), key: key,
                                     control: modifiers.contains(.control), option: modifiers.contains(.option),
                                     shift: modifiers.contains(.shift), command: modifiers.contains(.command))
        problem = shortcut.problem
        guard problem == nil else { return }
        settings.hotkey = shortcut.label == PanelShortcut.standard.label ? .standard : shortcut
        stop()
    }

    /// Tuşun yalın adı: "S", "Boşluk", "F5"
    private static func name(of event: NSEvent) -> String? {
        if let name = names[Int(event.keyCode)] { return name }
        guard let text = event.characters(byApplyingModifiers: []), text.count == 1,
              let scalar = text.unicodeScalars.first, scalar.value > 32, !(0xF700...0xF8FF).contains(scalar.value) else { return nil }
        return text.uppercased(with: Locale(identifier: "tr_TR"))
    }

    private static let names: [Int: String] = [
        36: "↩", 48: "⇥", 49: "Boşluk", 51: "⌫", 53: "⎋", 76: "⌤", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
}

private extension PanelShortcut {
    /// VoiceOver için: "Option Command S"
    var spoken: String {
        [control ? "Control" : nil, option ? "Option" : nil, shift ? "Shift" : nil, command ? "Command" : nil, key]
            .compactMap { $0 }.joined(separator: " ")
    }
}
