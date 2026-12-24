import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// Takma addan hep aynı renk ve simgeyi çıkarır.
@MainActor struct NickAvatar: View {
    let nick: String
    let size: CGFloat

    private static let palettes = [
        ["C2683A", "7A2E1D"], ["2F7F86", "14464F"], ["7B5EA7", "3E2A63"], ["4E8F5B", "234C31"], ["B8497A", "64203F"],
        ["3F6DB5", "1D355F"], ["C79A2E", "7A5510"], ["6B7A8F", "343E4D"],
    ]
    private static let symbols = [
        "cup.and.saucer.fill", "crown.fill", "hare.fill", "tortoise.fill", "bird.fill", "fish.fill", "leaf.fill",
        "moon.stars.fill", "umbrella.fill", "ferry.fill", "tram.fill", "pawprint.fill", "flame.fill", "key.fill", "lightbulb.fill",
    ]

    var body: some View {
        let hash = nick.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1.value) }
        AvatarView(colors: Self.palettes[Int(hash % UInt64(Self.palettes.count))],
                   symbol: Self.symbols[Int((hash >> 5) % UInt64(Self.symbols.count))], size: size)
    }
}

/// Takma ad, arkadaş çağırma, rakip bulma ve süren masalar.
@MainActor struct TablesScreen: View {
    let hub: DuelHub
    let navigate: (Screen) -> Void
    @State private var isEntering = false
    @State private var entry = ""
    @State private var message: String?
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(spacing: Gap.m) {
            ScreenHeader(title: "Gerçek rakip") { navigate(.game) }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: Gap.m) {
                    NickCard(hub: hub)
                    tableList
                    invitation
                    SearchCard(hub: hub)
                }
                .padding(1)
            }
            .frame(maxHeight: .infinity)
        }
        .animation(.easeInOut(duration: 0.18), value: isEntering)
    }

    // MARK: Arkadaş

    private var invitation: some View {
        VStack(alignment: .leading, spacing: Gap.s) {
            SectionTitle("Arkadaşınla oyna")
            DuelNote("Bir davet kodu oluşturup arkadaşına gönder. Kodu girince masa kurulur, sonraki oyunlarda koda gerek kalmaz.")
            if isEntering {
                DuelField(prompt: "KAHVE-XXXX-XXXX-…", label: "Davet kodu", text: $entry, isCode: true, submit: join)
                    .onChange(of: entry) { _, _ in message = nil }
                HStack(spacing: Gap.s) {
                    Button("Vazgeç") { isEntering = false; entry = ""; message = nil }
                        .buttonStyle(CompactButtonStyle())
                    Button("Yapıştır") {
                        entry = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    .buttonStyle(CompactButtonStyle())
                    Button("Masaya otur", action: join)
                        .buttonStyle(CompactButtonStyle(prominent: true))
                }
            } else {
                HStack(spacing: Gap.s) {
                    Button { attempt { try hub.invite() } } label: { Label("Arkadaş çağır", systemImage: "person.badge.plus") }
                        .buttonStyle(CompactButtonStyle(prominent: true))
                    Button { isEntering = true; message = nil } label: { Label("Kodum var", systemImage: "key") }
                        .buttonStyle(CompactButtonStyle())
                }
            }
            if let message { DuelNote(message, isWarning: true) }
        }
        .padding(Gap.m)
        .card()
    }

    private func join() { attempt { try hub.join(entry) } }

    private func attempt(_ open: () throws -> String) {
        do {
            let id = try open()
            message = nil
            entry = ""
            isEntering = false
            navigate(.duel(id))
        } catch {
            message = error.localizedDescription
        }
    }

    // MARK: Masalar

    @ViewBuilder private var tableList: some View {
        let tables = hub.tables
        if let problem = hub.saveProblem { DuelNote(problem, isWarning: true) }
        if !tables.isEmpty {
            VStack(spacing: Gap.s) {
                SectionTitle("Masaların")
                ForEach(tables) { link in
                    TableRow(link: link) { navigate(.duel(link.id)) }
                }
            }
        }
    }
}

@MainActor private struct NickCard: View {
    let hub: DuelHub
    @State private var draft: String?
    @State private var isTooShort = false
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s) {
            HStack(spacing: Gap.m) {
                NickAvatar(nick: hub.nick, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: hub.nick)
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(verbatim: "Kıraathanede seni böyle tanırlar")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            if let draft {
                DuelField(prompt: "Takma adın", label: "Takma ad",
                          text: Binding(get: { draft }, set: { self.draft = $0; isTooShort = false }), submit: save)
                HStack(spacing: Gap.s) {
                    Button("Vazgeç") { self.draft = nil; isTooShort = false }
                        .buttonStyle(CompactButtonStyle())
                    Button("Kaydet", action: save)
                        .buttonStyle(CompactButtonStyle(prominent: true))
                }
                DuelNote(isTooShort ? "En az iki harf yaz." : "Yalnız arkadaşların görür. Tanımadığın rakiplere, elle yazdığın ad yerine kıraathanenin verdiği bir ad gösterilir.",
                         isWarning: isTooShort)
            } else {
                HStack(spacing: Gap.s) {
                    Button { hub.rerollNick() } label: { Label("Başka ad ver", systemImage: "dice") }
                        .buttonStyle(CompactButtonStyle())
                        .help("Rastgele yeni bir takma ad")
                    Button { draft = hub.nick } label: { Label("Kendim yazayım", systemImage: "pencil") }
                        .buttonStyle(CompactButtonStyle())
                }
            }
        }
        .padding(Gap.m)
        .card()
    }

    private func save() {
        guard let draft else { return }
        if hub.setNick(draft) { self.draft = nil } else { isTooShort = true }
    }
}

@MainActor private struct SearchCard: View {
    let hub: DuelHub

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s) {
            SectionTitle("Tanımadığın biriyle oyna")
            if hub.search == .searching {
                HStack(spacing: Gap.m) {
                    WaitingGlass(size: 30)
                        .frame(width: 30, height: 34)
                    DuelNote("Salona bakılıyor… Paneli kapatabilirsin; rakip gelince menü çubuğunda haber verilir.")
                }
                Button("Aramayı bırak") { hub.stopSearch() }
                    .buttonStyle(CompactButtonStyle())
            } else {
                DuelNote("O an rakip arayan biriyle eşleşirsin.")
                Button { hub.startSearch() } label: { Label("Rakip bul", systemImage: "person.2") }
                    .buttonStyle(CompactButtonStyle(prominent: true))
                if case .failed(let reason) = hub.search { DuelNote(reason, isWarning: true) }
            }
        }
        .padding(Gap.m)
        .card()
    }
}

@MainActor private struct TableRow: View {
    let link: DuelLink
    let open: () -> Void
    @State private var isHovering = false
    @Environment(\.boardTheme) private var theme

    var body: some View {
        let session = link.session
        Button(action: open) {
            HStack(spacing: Gap.m) {
                Group {
                    if let nick = session.rivalNick {
                        NickAvatar(nick: nick, size: 34)
                    } else {
                        AvatarView(colors: ["8A8A8A", "4A4A4A"], symbol: "envelope.fill", size: 34)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if session.isRivalOnline { OnlineDot().offset(x: 2, y: 2) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: session.rivalNick ?? "Boş sandalye")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .foregroundStyle(theme.text)
                    Text(verbatim: session.summary)
                        .font(.system(size: 11.5, weight: session.isMyTurn ? .semibold : .regular))
                        .foregroundStyle(session.isMyTurn ? theme.accent : theme.secondaryText)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if session.gamesPlayed > 0 {
                    Text(verbatim: "\(session.myWins)–\(session.rivalWins)")
                        .font(.system(size: 14, weight: .semibold, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(theme.text)
                        .fixedSize()
                        .accessibilityLabel("\(session.myWins) galibiyet, \(session.rivalWins) yenilgi")
                }
                if session.hasNews { Circle().fill(theme.accent).frame(width: 8, height: 8).accessibilityLabel("Yeni haber") }
            }
            .padding(Gap.s + 2)
            .background(shape.fill(isHovering ? theme.text.opacity(0.08) : theme.surface))
            .overlay(shape.strokeBorder(session.isMyTurn ? theme.accent.opacity(0.6) : theme.text.opacity(0.10), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }
}

extension DuelSession {
    /// Listede ve başlıkta tek satırlık durum
    var summary: String {
        if problem != nil { return "Masa durduruldu" }
        if isWaitingForRival { return kind == .stranger ? "Rakibin geliyor…" : isGuest ? "Arkadaşın bekleniyor" : "Davet bekliyor" }
        if isRivalGone { return "Masadan kalktı" }
        if isRematchAsked { return "Rövanş istiyor" }
        if !isRunning { return wantsRematch ? "Rövanş cevabı bekleniyor" : "Oyun bitti" }
        if hasDrawOffer { return "Beraberlik öneriyor" }
        return isMyTurn ? "Sıra sende" : "Sıra onda"
    }
}

// MARK: Ortak parçalar

/// Beklerken demlenen bardak. Pil harcamasın diye iki dakika sonra ve panel kapalıyken durur.
@MainActor struct WaitingGlass: View {
    let size: CGFloat
    var isVisible = true
    @State private var isBrewing = true

    var body: some View {
        TeaGlassView(isBrewing: isBrewing, size: size)
            .accessibilityHidden(true)
            .task(id: isVisible) {
                isBrewing = isVisible
                guard isVisible else { return }
                try? await Task.sleep(for: .seconds(120))
                if !Task.isCancelled { isBrewing = false }
            }
    }
}

@MainActor struct OnlineDot: View {
    @Environment(\.boardTheme) private var theme
    var body: some View {
        Circle()
            .fill(MoveQuality.best.panelTint(isDark: theme.isDark))
            .frame(width: 9, height: 9)
            .overlay(Circle().strokeBorder(theme.background, lineWidth: 1.5))
            .accessibilityLabel("Bağlı")
    }
}

@MainActor struct DuelNote: View {
    let text: String
    let isWarning: Bool
    @Environment(\.boardTheme) private var theme

    init(_ text: String, isWarning: Bool = false) { self.text = text; self.isWarning = isWarning }

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 12))
            .foregroundStyle(isWarning ? MoveQuality.mistake.panelTint(isDark: theme.isDark) : theme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor private struct DuelField: View {
    let prompt: String
    let label: String
    @Binding var text: String
    var isCode = false
    let submit: () -> Void
    @FocusState private var hasFocus: Bool
    @Environment(\.boardTheme) private var theme

    var body: some View {
        TextField(prompt, text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .font(isCode ? .system(size: 12.5, design: .monospaced) : .system(size: 14, design: .serif))
            .lineLimit(1...3)
            .autocorrectionDisabled()
            .foregroundStyle(theme.text)
            .padding(Gap.s)
            .background(shape.fill(theme.text.opacity(0.06)))
            .overlay(shape.strokeBorder(theme.text.opacity(0.18), lineWidth: 1))
            .focused($hasFocus)
            .onSubmit(submit)
            .onAppear { hasFocus = true }
            .accessibilityLabel(label)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 7, style: .continuous) }
}
