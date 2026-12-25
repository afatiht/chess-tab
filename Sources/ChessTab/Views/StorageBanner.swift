import ChessCore
import ChessPlay
import SwiftUI

/// Oyun diske yazılamıyorsa ya da kayıt dosyası okunamadıysa panelin üstünde görünür.
@MainActor struct StorageBanner: View {
    let store: GameStore
    @Environment(\.boardTheme) private var theme

    var body: some View {
        if let notice = store.storageNotice {
            HStack(spacing: Gap.s) {
                Label {
                    Text(verbatim: notice)
                        .foregroundStyle(theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .foregroundStyle(MoveQuality.mistake.panelTint(isDark: theme.isDark))
                }
                .font(.system(size: 12))
                Spacer(minLength: Gap.s)
                IconButton(symbol: "xmark", label: "Uyarıyı kapat") { store.dismissStorageNotice() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(.bottom, 8)
        }
    }
}
