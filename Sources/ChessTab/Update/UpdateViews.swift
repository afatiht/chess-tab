import ChessPlay
import SwiftUI

/// Panelin ince güncelleme şeridi. Gösterecek bir şey yoksa yer kaplamaz.
@MainActor
struct UpdateBanner: View {
    let updater: Updater
    @Environment(\.boardTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(updater: Updater) { self.updater = updater }

    var body: some View {
        VStack(spacing: 0) {
            if let notice = updater.notice {
                strip { warning(notice) }
            } else if let release = visibleRelease {
                strip { content(release) }
            }
        }
        .animation(.easeOut(duration: 0.22), value: visibleRelease)
        .animation(.easeOut(duration: 0.22), value: updater.notice)
    }

    private func strip(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(.bottom, 8)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
    }

    private var visibleRelease: UpdateRelease? {
        guard !updater.isBannerHidden, let release = updater.release else { return nil }
        switch updater.state {
        case .available, .downloading, .installing, .failed: return release
        case .checking: return updater.isRefreshing ? release : nil
        case .idle, .upToDate: return nil
        }
    }

    @ViewBuilder
    private func content(_ release: UpdateRelease) -> some View {
        switch updater.state {
        case .downloading(let value):
            progressRow("Sürüm \(release.version.description) indiriliyor", value: value)
        case .checking:
            progressRow("Sürüm bilgisi yenileniyor", value: nil)
        case .installing:
            progressRow("Kuruluyor, ChessTab yeniden açılacak", value: nil)
        case .failed(let message):
            failure(message, release)
        default:
            offer(release)
        }
    }

    private func offer(_ release: UpdateRelease) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Sürüm \(release.version.description) hazır")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(1)
                if let first = release.notes?.components(separatedBy: "\n").first {
                    Text(first.hasPrefix("• ") ? String(first.dropFirst(2)) : first)
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                        .truncationMode(.tail)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .help(release.notes ?? "")
            Spacer(minLength: 8)
            Button("Sonra") { updater.later() }
                .buttonStyle(ThemedButtonStyle(prominent: false))
            Button("Güncelle") { updater.install() }
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .help("İndirir, doğrular ve ChessTab’ı yeniden açar. Oyunun kaldığı yerden sürer.")
        }
        .contextMenu {
            Button("Bu sürümü atla") { updater.skipVersion() }
            Link("Sürüm notları", destination: release.pageURL)
        }
    }

    private func progressRow(_ title: String, value: Double?) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.text)
                    Spacer(minLength: 8)
                    if let value {
                        Text("%\(Int(value * 100))")
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(theme.secondaryText)
                    }
                }
                .lineLimit(1)
                UpdateProgressBar(value: value ?? 1)
            }
            if value != nil {
                Button("Vazgeç") { updater.cancelDownload() }
                    .buttonStyle(ThemedButtonStyle(prominent: false))
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func warning(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Kapat") { updater.later() }
                .buttonStyle(ThemedButtonStyle(prominent: false))
        }
    }

    private func failure(_ message: String, _ release: UpdateRelease) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Link("GitHub’dan indir", destination: release.pageURL)
                    .font(.system(size: 12))
                    .tint(theme.accent)
                Spacer(minLength: 8)
                Button("Kapat") { updater.later() }
                    .buttonStyle(ThemedButtonStyle(prominent: false))
                Button("Yeniden dene") { updater.retry() }
                    .buttonStyle(ThemedButtonStyle(prominent: true))
            }
        }
    }
}

private struct UpdateProgressBar: View {
    let value: Double
    @Environment(\.boardTheme) private var theme

    var body: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(theme.text.opacity(0.14))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(theme.accent)
                        .frame(width: max(3, geometry.size.width * CGFloat(min(1, max(0, value)))))
                }
        }
        .frame(height: 3)
        .animation(.linear(duration: 0.15), value: value)
        .accessibilityHidden(true)
    }
}

/// Ayarlardaki güncelleme bölümü.
@MainActor
struct UpdateSettingsRow: View {
    @Bindable var updater: Updater
    @Environment(\.boardTheme) private var theme

    init(updater: Updater) { self.updater = updater }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(theme.text)
                    if let status {
                        Text(status)
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                action
            }
            if updater.isEnabled {
                Toggle(isOn: $updater.autoCheck) {
                    Text("Güncellemeleri günde bir denetle")
                        .font(.system(size: 12.5))
                        .foregroundStyle(theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(theme.accent)
            }
            HStack(spacing: 14) {
                Link("Sürüm notları", destination: updater.release?.pageURL ?? UpdateCore.releasesPageURL)
                    .font(.system(size: 12))
                    .tint(theme.accent)
                if case .available = updater.state {
                    Button("Bu sürümü atla") { updater.skipVersion() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.secondaryText)
                }
            }
        }
    }

    private var title: String {
        updater.currentVersion.map { "ChessTab \($0.description)" } ?? "ChessTab geliştirme derlemesi"
    }

    private var status: String? {
        guard updater.isEnabled else { return "Güncelleme yalnızca paketlenmiş uygulamada çalışır." }
        switch updater.state {
        case .idle: return nil
        case .checking: return "Denetleniyor…"
        case .upToDate: return "Güncel sürümü kullanıyorsun."
        case .available(let release): return "Sürüm \(release.version.description) hazır."
        case .downloading(let value): return "İndiriliyor: %\(Int(value * 100))"
        case .installing: return "Kuruluyor, ChessTab yeniden açılacak."
        case .failed(let message): return message
        }
    }

    @ViewBuilder
    private var action: some View {
        switch updater.state {
        case .available:
            Button("Güncelle") { updater.install() }
                .buttonStyle(ThemedButtonStyle(prominent: true))
        case .checking, .installing:
            ProgressView().controlSize(.small)
        case .downloading:
            Button("Vazgeç") { updater.cancelDownload() }
                .buttonStyle(ThemedButtonStyle(prominent: false))
        case .idle, .upToDate, .failed:
            Button("Şimdi denetle") { updater.checkNow() }
                .buttonStyle(ThemedButtonStyle(prominent: false))
                .disabled(!updater.isEnabled)
        }
    }
}
