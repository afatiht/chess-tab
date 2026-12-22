import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Ayarlardaki "Bilgisayarlar arası senkron" bölümü.
@MainActor struct SyncSettingsCard: View {
    let sync: SyncClient
    @State private var isEntering = false
    @State private var entry = ""
    @State private var isKeyVisible = false
    @State private var isConfirmingEnd = false
    @State private var message: String?
    @Environment(\.boardTheme) private var theme

    var body: some View {
        SettingsCard(title: "Bilgisayarlar arası senkron") {
            if let key = sync.key { enabled(key) } else { disabled }
            if let message {
                Text(verbatim: message)
                    .font(.system(size: 12))
                    .foregroundStyle(warningTint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isEntering)
        .animation(.easeInOut(duration: 0.18), value: isConfirmingEnd)
        .animation(.easeInOut(duration: 0.18), value: sync.isEnabled)
    }

    private var warningTint: Color { MoveQuality.mistake.panelTint(isDark: theme.isDark) }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12))
            .foregroundStyle(theme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Kapalı

    @ViewBuilder private var disabled: some View {
        note("Aynı oyuna bütün Mac’lerinden devam et; hamlelerin anında diğerinde görünür. "
            + "Bir Mac’te anahtar oluştur, ötekilere aynı anahtarı gir. Oyun şifrelenerek taşınır.")
        if isEntering {
            TextField("CT-XXXX-XXXX-…", text: $entry, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, design: .monospaced))
                .lineLimit(1...3)
                .autocorrectionDisabled()
                .foregroundStyle(theme.text)
                .padding(Gap.s)
                .background(fieldShape.fill(theme.text.opacity(0.06)))
                .overlay(fieldShape.strokeBorder(theme.text.opacity(0.18), lineWidth: 1))
                .onSubmit(join)
                .onChange(of: entry) { _, _ in message = nil }
                .accessibilityLabel("Senkron anahtarı")
            HStack(spacing: Gap.s) {
                Button("Vazgeç") { isEntering = false; entry = ""; message = nil }
                    .buttonStyle(CompactButtonStyle())
                Button("Yapıştır") {
                    entry = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                }
                .buttonStyle(CompactButtonStyle())
                Button("Bağlan", action: join)
                    .buttonStyle(CompactButtonStyle(prominent: true))
            }
        } else {
            HStack(spacing: Gap.s) {
                Button("Anahtar oluştur") {
                    enable(SyncKey())
                    // Yeni anahtar hemen diğer Mac'e taşınacak.
                    isKeyVisible = sync.isEnabled
                }
                .buttonStyle(CompactButtonStyle(prominent: true))
                Button("Anahtarım var") { isEntering = true; message = nil }
                    .buttonStyle(CompactButtonStyle())
            }
        }
    }

    private func join() {
        do { enable(try SyncKey(parsing: entry)) } catch { message = error.localizedDescription }
    }

    private func enable(_ key: SyncKey) {
        do {
            try sync.enable(key)
            message = nil
            entry = ""
            isEntering = false
            isKeyVisible = false
        } catch {
            message = "Anahtar kaydedilemedi: \(error.localizedDescription)"
        }
    }

    // MARK: Açık

    @ViewBuilder private func enabled(_ key: SyncKey) -> some View {
        HStack(spacing: Gap.s) {
            SyncDot(status: sync.status)
            Text(verbatim: statusText)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.text)
            Spacer(minLength: 0)
            if sync.status == .offline || isHalted {
                Button("Yeniden dene") { sync.retryNow() }
                    .buttonStyle(ThemedButtonStyle(prominent: false))
            }
        }
        .accessibilityElement(children: .contain)
        if let problem = sync.problem {
            Text(verbatim: problem)
                .font(.system(size: 12))
                .foregroundStyle(warningTint)
                .fixedSize(horizontal: false, vertical: true)
        }

        VStack(alignment: .leading, spacing: Gap.s) {
            Text(verbatim: isKeyVisible ? key.text : "CT-••••-••••-••••-••••-••••-••••-••••-••••-••••")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Gap.s)
                .background(fieldShape.fill(theme.text.opacity(0.06)))
                .accessibilityLabel(isKeyVisible ? "Senkron anahtarı \(key.text)" : "Senkron anahtarı gizli")
            HStack(spacing: Gap.s) {
                Button { isKeyVisible.toggle() } label: {
                    Label(isKeyVisible ? "Gizle" : "Göster", systemImage: isKeyVisible ? "eye.slash" : "eye")
                }
                .buttonStyle(CompactButtonStyle())
                CopyButton(title: "Kopyala") { key.text }
            }
            note("Bu anahtarı diğer Mac’indeki ChessTab’a gir. Anahtarı bilen herkes oyununu görür ve senin yerine oynayabilir; başkasıyla paylaşma.")
        }

        if isConfirmingEnd {
            note("Bu Mac ayrılacak. Oyunun ve defterin burada kalır. Yeniden bağlanmak için anahtarı saklamalısın.")
            HStack(spacing: Gap.s) {
                Button("Vazgeç") { isConfirmingEnd = false }
                    .buttonStyle(CompactButtonStyle())
                Button("Kapat", action: end)
                    .buttonStyle(CompactButtonStyle(prominent: true))
            }
        } else {
            Button("Senkronu kapat…") { isConfirmingEnd = true }
                .buttonStyle(CompactButtonStyle())
        }
    }

    private func end() {
        do {
            try sync.disable()
            message = nil
        } catch {
            message = "Anahtar silinemedi: \(error.localizedDescription)"
        }
        isConfirmingEnd = false
        isKeyVisible = false
    }

    private var isHalted: Bool {
        if case .halted = sync.status { return true }
        return false
    }

    private var statusText: String {
        switch sync.status {
        case .off: return "Kapalı"
        case .connecting: return "Bağlanıyor…"
        case .online: return sync.deviceCount > 1 ? "Bağlı · \(sync.deviceCount) Mac açık" : "Bağlı · yalnız bu Mac açık"
        case .offline: return "Çevrimdışı"
        case .halted: return "Durduruldu"
        }
    }

    private var fieldShape: RoundedRectangle { RoundedRectangle(cornerRadius: 7, style: .continuous) }
}

@MainActor private struct SyncDot: View {
    let status: SyncClient.Status
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Circle()
            .fill(tint)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }

    private var tint: Color {
        switch status {
        case .online: return MoveQuality.best.panelTint(isDark: theme.isDark)
        case .connecting: return MoveQuality.inaccuracy.panelTint(isDark: theme.isDark)
        case .halted: return MoveQuality.blunder.panelTint(isDark: theme.isDark)
        case .off, .offline: return theme.secondaryText
        }
    }
}

/// Oyun başlığındaki küçük işaret; senkron kapalıyken yer kaplamaz.
@MainActor struct SyncIndicator: View {
    let sync: SyncClient
    let open: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        if sync.isEnabled {
            Button(action: open) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.secondaryText)
                    .overlay(alignment: .bottomTrailing) {
                        SyncDot(status: sync.status)
                            .scaleEffect(0.75)
                            .offset(x: 4, y: 2)
                    }
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(label)
            .accessibilityLabel(label)
        }
    }

    private var label: String {
        if let problem = sync.problem { return "Senkron: \(problem)" }
        switch sync.status {
        case .online: return sync.deviceCount > 1 ? "Senkron bağlı, \(sync.deviceCount) Mac açık" : "Senkron bağlı"
        case .connecting: return "Senkron bağlanıyor"
        default: return "Senkron çevrimdışı; hamlelerin bağlanınca gönderilecek"
        }
    }
}

/// İki Mac'te ayrı oyunlar ilerlemişse hangisinin süreceğini sorar. Seçilene kadar ikisi de olduğu gibi durur.
@MainActor struct SyncConflictBanner: View {
    let sync: SyncClient
    @Environment(\.boardTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if let conflict = sync.conflict {
                VStack(alignment: .leading, spacing: Gap.s) {
                    Text(verbatim: "İki Mac’te farklı oyun var. Hangisi sürsün?")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.text)
                        .accessibilityAddTraits(.isHeader)
                    HStack(alignment: .top, spacing: Gap.s) {
                        SyncChoice(title: "Bu Mac’teki oyun", side: conflict.local) { choose(true) }
                        SyncChoice(title: "Diğer Mac’teki oyun", side: conflict.remote) { choose(false) }
                    }
                    Text(verbatim: "Seçmediğin oyun bırakılır, defterine dokunulmaz.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondaryText)
                }
                .padding(Gap.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                .padding(.bottom, Gap.s)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeOut(duration: 0.22), value: sync.conflict == nil)
    }

    private func choose(_ local: Bool) { sync.resolve(keepingLocal: local) }
}

@MainActor private struct SyncChoice: View {
    let title: String
    let side: SyncConflict.Side
    let choose: () -> Void
    @State private var isHovering = false
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Button(action: choose) {
            HStack(spacing: Gap.s) {
                AvatarView(colors: side.opponent.colors, symbol: side.opponent.symbol, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.text)
                    Text(verbatim: side.opponent.name)
                        .font(.system(size: 12, design: .serif))
                        .foregroundStyle(theme.text)
                    Text(verbatim: detail)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondaryText)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(Gap.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(theme.accent.opacity(isHovering ? 0.18 : 0.07)))
            .overlay(shape.strokeBorder(theme.accent.opacity(0.45), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(side.opponent.name), \(detail)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose() }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    private var detail: String {
        let state = side.isFinished ? "bitti" : "\(side.moveCount) hamle"
        return "\(state) · \(Self.time(side.updatedAt))"
    }

    private static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.setLocalizedDateFormatFromTemplate(Calendar.current.isDateInToday(date) ? "HHmm" : "dMMMHHmm")
        return formatter.string(from: date)
    }
}
