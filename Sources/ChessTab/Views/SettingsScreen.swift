import AppKit
import ChessCore
import ChessPlay
import SwiftUI

@MainActor struct SettingsScreen: View {
    let store: GameStore
    @Bindable var settings: AppSettings
    @Bindable var panel: PanelState
    let navigate: (Screen) -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(spacing: Gap.m) {
            ScreenHeader(title: "Ayarlar") { navigate(.game) }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: Gap.m) {
                    appearance
                    sound
                    play
                    sudoku
                    system
                    if let sync = panel.sync { SyncSettingsCard(sync: sync) }
                    SettingsCard(title: "Güncelleme") { UpdateSettingsRow(updater: panel.updater) }
                    // Yüklenen konum satranç masasında açılır.
                    GameTransferCard(store: store, navigate: { screen in
                        if screen == .game { settings.activeGame = .chess }
                        navigate(screen)
                    })
                    Button { NSApplication.shared.terminate(nil) } label: {
                        Label("ChessTab’dan çık", systemImage: "power")
                    }
                    .buttonStyle(CompactButtonStyle())
                    .help("Oyunun kaydedilir, sonra kaldığın yerden sürer (⌘Q)")
                }
                .padding(1)
            }
        }
    }

    private var appearance: some View {
        SettingsCard(title: "Görünüm") {
            HStack(spacing: Gap.xs) {
                ForEach(BoardTheme.all) { item in
                    ThemeSwatch(item: item, setID: settings.pieceSetID, isSelected: item.id == settings.themeID) {
                        withAnimation(.easeInOut(duration: 0.25)) { settings.themeID = item.id }
                    }
                }
            }
            HStack(spacing: Gap.s) {
                ForEach(PieceSets.all, id: \.id) { set in
                    PieceSetTile(id: set.id, name: set.name, isSelected: set.id == settings.pieceSetID) {
                        settings.pieceSetID = set.id
                    }
                }
            }
            BoardSizePicker(size: $settings.preferredBoardSize, limit: settings.boardLimit)
        }
    }

    private var sound: some View {
        SettingsCard(title: "Ses") {
            SettingToggle("Ses efektleri", isOn: $settings.soundOn)
            HStack(spacing: Gap.s) {
                Image(systemName: "speaker.fill").accessibilityHidden(true)
                Slider(value: $settings.volume, in: 0...1)
                    .controlSize(.small)
                    .accessibilityLabel("Ses düzeyi")
                Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
            }
            .font(.system(size: 11))
            .disabled(!settings.soundOn)
            .opacity(settings.soundOn ? 1 : 0.45)
        }
    }

    private var play: some View {
        SettingsCard(title: "Oyun") {
            SettingToggle("Koç", detail: "Hamle rozetleri ve yorumlar", isOn: $settings.coachOn)
            SettingToggle("Detaylı açıklama", detail: "Koç, hamleleri notasyonla değil sözcüklerle anlatır", isOn: $settings.coachDetailOn)
            SettingToggle("Rakibin sohbeti", detail: "Konuşma balonları", isOn: $settings.chatterOn)
            SettingToggle("Değerlendirme çubuğu", isOn: $settings.showEvalBar)
            SettingToggle("Gidilebilecek kareler", isOn: $settings.showLegalMoves)
            SettingToggle("Koordinatlar", isOn: $settings.showCoordinates)
        }
    }

    private var sudoku: some View {
        SettingsCard(title: "Sudoku") {
            SettingToggle("Hataları göster", detail: "Yanlış rakam yazıldığı anda işaretlenir ve sayılır", isOn: $settings.sudokuChecksOn)
        }
    }

    private var system: some View {
        SettingsCard(title: "Menü çubuğu") {
            SettingToggle("Son hamleyi göster", detail: "Simgenin yanında", isOn: $settings.showMoveInMenuBar)
            SettingToggle("Klavye kısayolu \(settings.hotkey.label)", detail: "Her yerden açar ve kapatır", isOn: $settings.hotkeyOn)
            if settings.hotkeyOn { ShortcutRecorder(settings: settings, panel: panel) }
            SettingToggle("Oturum açılınca başlat", isOn: $panel.launchAtLogin)
            if let message = panel.launchAtLoginMessage {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: Parçalar

@MainActor struct SettingsCard<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.m) {
            SectionTitle(title)
            content
        }
        .padding(Gap.m)
        .card()
    }
}

@MainActor private struct SettingToggle: View {
    let title: String
    let detail: String?
    @Binding var isOn: Bool
    @Environment(\.boardTheme) private var theme

    init(_ title: String, detail: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = isOn
    }

    var body: some View {
        HStack(spacing: Gap.s) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.text)
                if let detail {
                    Text(verbatim: detail)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: Gap.s)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(theme.accent)
                .accessibilityLabel(title)
                .accessibilityHint(detail ?? "")
        }
    }
}

@MainActor private struct ThemeSwatch: View {
    let item: BoardTheme
    let setID: String
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Button(action: select) {
            VStack(spacing: Gap.xs) {
                miniBoard
                Text(verbatim: item.name)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? theme.text : theme.secondaryText)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Tema: \(item.name)")
        .accessibilityLabel("Tema: \(item.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var miniBoard: some View {
        // Tahtanın sol üst dörtlüğü: kareler tanınacak kadar iri kalır.
        BoardSurface(theme: item)
            .frame(width: 96, height: 96)
            .frame(width: 48, height: 48, alignment: .topLeading)
            .clipped()
            .overlay(alignment: .bottomLeading) {
                PieceView(piece: Piece(.white, .knight), setID: setID, size: 26)
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isSelected ? theme.accent : theme.text.opacity(0.12), lineWidth: isSelected ? 2 : 1)
            )
    }
}

@MainActor private struct PieceSetTile: View {
    let id: String
    let name: String
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.boardTheme) private var theme

    var body: some View {
        Button(action: select) {
            VStack(spacing: 2) {
                HStack(spacing: -4) {
                    PieceView(piece: Piece(.white, .king), setID: id, size: 32)
                    PieceView(piece: Piece(.black, .knight), setID: id, size: 32)
                    PieceView(piece: Piece(.white, .rook), setID: id, size: 32)
                }
                Text(verbatim: name)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(theme.text)
            }
            .padding(.vertical, Gap.s - 2)
            .frame(maxWidth: .infinity)
            .background(shape.fill(theme.accent.opacity(isSelected ? 0.16 : 0)))
            .overlay(shape.strokeBorder(isSelected ? theme.accent : theme.text.opacity(0.12), lineWidth: isSelected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Taş takımı: \(name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 9, style: .continuous) }
}

@MainActor private struct BoardSizePicker: View {
    @Binding var size: Double
    /// Panelin ekranına sığan en büyük kenar
    let limit: Double
    @Environment(\.boardTheme) private var theme
    private let options: [(size: Double, name: String)] = [(320, "Küçük"), (400, "Orta"), (480, "Büyük")]

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.xs) {
            picker
            if size > limit {
                Text(verbatim: "Bu ekrana sığmadığı için tahta şimdilik daha küçük gösteriliyor.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Daha küçük bir seçenek de ekranı dolduruyorsa bunu seçmek bir şey değiştirmez.
    private func isPointless(_ option: Double) -> Bool {
        option != size && option > limit && options.contains { $0.size < option && $0.size >= limit }
    }

    private var picker: some View {
        HStack(spacing: Gap.s) {
            Text(verbatim: "Tahta")
                .font(.system(size: 13))
                .foregroundStyle(theme.text)
            HStack(spacing: Gap.xs) {
                ForEach(options, id: \.size) { option in
                    Button(option.name) { size = option.size }
                        .buttonStyle(CompactButtonStyle(prominent: option.size == size))
                        .disabled(isPointless(option.size))
                        .accessibilityLabel("Tahta boyu: \(option.name)")
                        .accessibilityAddTraits(option.size == size ? .isSelected : [])
                }
            }
        }
    }
}

/// PGN kopyalama ve panodan FEN yükleme.
@MainActor private struct GameTransferCard: View {
    let store: GameStore
    let navigate: (Screen) -> Void
    @State private var pendingFEN: String?
    @State private var problem: String?
    @Environment(\.boardTheme) private var theme

    var body: some View {
        SettingsCard(title: "Konum ve kayıt") {
            if let fen = pendingFEN {
                note(store.abandonment == .loss ? "Panodaki konum yüklenirse kaybettiğin oyun yenilgi sayılacak."
                                               : "Panodaki konum yüklenirse süren oyunun silinecek.")
                HStack(spacing: Gap.s) {
                    Button("Vazgeç") { pendingFEN = nil }
                        .buttonStyle(CompactButtonStyle())
                    Button("Konumu yükle") { load(fen) }
                        .buttonStyle(CompactButtonStyle(prominent: true))
                }
            } else {
                HStack(spacing: Gap.s) {
                    Button(action: paste) { Label("Panodan FEN yükle", systemImage: "doc.on.clipboard") }
                        .buttonStyle(CompactButtonStyle())
                        .help("Panodaki FEN konumundan yeni oyun başlat")
                    CopyButton(title: "PGN kopyala") { store.pgn }
                        .disabled(store.mode != .match || store.game.moves.isEmpty)
                }
                if let problem { note(problem) }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12))
            .foregroundStyle(MoveQuality.mistake.panelTint(isDark: theme.isDark))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func paste() {
        let text = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        problem = GameStore.problem(withFEN: text)
        guard problem == nil else { return }
        if store.abandonment != nil { pendingFEN = text } else { load(text) }
    }

    private func load(_ fen: String) {
        pendingFEN = nil
        if store.load(fen: fen) { navigate(.game) } else { problem = GameStore.problem(withFEN: fen) }
    }
}
