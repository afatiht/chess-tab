import ChessCore
import ChessPlay
import SwiftUI

/// Oyun bitince tahtanın üstünde beliren sonuç kartı.
@MainActor struct GameOverCard: View {
    let store: GameStore
    let result: GameResult
    let newGame: () -> Void
    let openStats: () -> Void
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
                Text(verbatim: title)
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .foregroundStyle(theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: reason)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.secondaryText)
                    .multilineTextAlignment(.center)
                if let note = store.resultNote {
                    Text(verbatim: note)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            figures
            VStack(spacing: Gap.s) {
                Button { store.rematch() } label: {
                    Label("Rövanş: bu kez \(rematchColor)", systemImage: "arrow.2.squarepath")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ThemedButtonStyle(prominent: true))
                HStack(spacing: Gap.s) {
                    Button("Yeni oyun", action: newGame)
                        .buttonStyle(CompactButtonStyle())
                    Button("Gelişimin", action: openStats)
                        .buttonStyle(CompactButtonStyle())
                        .help("Dereceni, gelişim grafiğini ve geçmiş oyunlarını aç")
                    CopyButton(title: "PGN", doneTitle: "Tamam") { store.pgn }
                        .help("Oyunun kaydını panoya kopyala")
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            IconButton(symbol: "xmark", label: "Tahtaya bak", action: dismiss)
                .offset(x: Gap.s, y: -Gap.s)
        }
    }

    private var figures: some View {
        HStack(spacing: 0) {
            Figure(value: "\((store.game.moves.count + 1) / 2)", caption: "hamle")
            if let accuracy = store.accuracy {
                Figure(value: "%\(Int(accuracy.rounded()))", caption: "isabet")
            }
            Figure(value: "\(store.stats.rating)", caption: ratingCaption)
        }
    }

    private var ratingCaption: String { store.ratingChange.map { "puan (\(PanelText.signed($0)))" } ?? "puanın" }
    private var rematchColor: String { store.playerColor == .white ? "siyahla" : "beyazla" }

    private var title: String {
        guard let winner = result.winner else { return "Berabere" }
        return winner == store.playerColor ? "Kazandın!" : "Kaybettin"
    }

    private var reason: String {
        switch result {
        case .checkmate(let winner):
            return winner == store.playerColor ? "Şah mat. \(store.opponent.name) seni tebrik ediyor." : "Şah mat. Bu eli \(store.opponent.name) aldı."
        case .resignation(let winner):
            return winner == store.playerColor ? "Rakibin oyunu terk etti." : "Oyunu terk ettin."
        case .draw(let reason):
            switch reason {
            case .stalemate: return "Pat: şah tehdit altında değil ama oynanacak hamle yok."
            case .repetition: return "Aynı konum üç kez tekrarlandı."
            case .fiftyMoves: return "Elli hamle kuralı: taş alınmadı, piyon sürülmedi."
            case .insufficientMaterial: return "Mat etmeye yetecek taş kalmadı."
            case .agreement: return "Beraberlikte anlaştınız."
            }
        }
    }
}

/// Büyük rakam + altında küçük açıklama.
@MainActor struct Figure: View {
    let value: String
    let caption: String
    @Environment(\.boardTheme) private var theme

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: value)
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .monospacedDigit()
                .foregroundStyle(theme.text)
            Text(verbatim: caption)
                .font(.system(size: 11))
                .foregroundStyle(theme.secondaryText)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
