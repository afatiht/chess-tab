import Accessibility
import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// VoiceOver metinleri.
enum BoardSpeech {
    static func name(_ kind: PieceKind) -> String {
        switch kind {
        case .pawn: return "piyon"
        case .knight: return "at"
        case .bishop: return "fil"
        case .rook: return "kale"
        case .queen: return "vezir"
        case .king: return "şah"
        }
    }
    static func capitalizedName(_ kind: PieceKind) -> String {
        switch kind {
        case .pawn: return "Piyon"
        case .knight: return "At"
        case .bishop: return "Fil"
        case .rook: return "Kale"
        case .queen: return "Vezir"
        case .king: return "Şah"
        }
    }
    static func name(_ piece: Piece) -> String { (piece.color == .white ? "beyaz " : "siyah ") + name(piece.kind) }

    static func label(_ square: Square, in position: Position) -> String {
        square.name + ", " + (position[square].map { name($0) } ?? "boş")
    }

    /// "Siyah at, b8, c6, piyon alır, şah"
    static func describe(_ m: Move, from before: Position, to after: Position) -> String {
        guard let piece = before[m.from] else { return m.uci }
        var parts: [String]
        if before.isCastling(m) {
            parts = [(piece.color == .white ? "Beyaz " : "Siyah ") + (m.to.file == 6 ? "kısa rok" : "uzun rok")]
        } else {
            parts = [(piece.color == .white ? "Beyaz " : "Siyah ") + name(piece.kind), m.from.name, m.to.name]
            if let taken = before.capturedPiece(by: m) { parts.append(name(taken.kind) + " alır") }
            if let k = m.promotion { parts.append("terfi: " + name(k)) }
        }
        if after.isCheck { parts.append(after.hasLegalMove ? "şah" : "şah mat") }
        return parts.joined(separator: ", ")
    }

    static func outcome(_ result: GameResult, for player: PieceColor) -> String {
        switch result {
        case .checkmate(let winner): return winner == player ? "Mat! Kazandın." : "Mat oldun. Kaybettin."
        case .resignation(let winner): return winner == player ? "Rakibin terk etti. Kazandın." : "Oyunu terk ettin. Kaybettin."
        case .draw(.stalemate): return "Pat. Oyun berabere."
        case .draw(.repetition): return "Konum üç kez tekrarlandı. Oyun berabere."
        case .draw(.fiftyMoves): return "Elli hamle kuralı. Oyun berabere."
        case .draw(.insufficientMaterial): return "Mat edecek taş kalmadı. Oyun berabere."
        case .draw(.agreement): return "Rakibin beraberliği kabul etti. Oyun berabere."
        }
    }

    /// VoiceOver açıksa okutur. `queued`: süren sözü kesmez, bitmesini bekler.
    @MainActor static func announce(_ text: String, queued: Bool = false) {
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        var words = AttributedString(text)
        if queued { words.accessibilitySpeechAnnouncementPriority = .low }
        AccessibilityNotification.Announcement(words).post()
    }
}

/// Ekrandaki okuma sırasıyla (sol üstten sağ alta) 64 erişilebilir kare.
@MainActor struct BoardAccessibilityLayer: View {
    let store: GameStore
    let geometry: BoardGeometry

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { column in
                        cell(geometry.square(column: column, row: row) ?? Square(0), order: row * 8 + column)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Satranç tahtası")
    }

    private func cell(_ s: Square, order: Int) -> some View {
        Color.clear
            .frame(width: geometry.square, height: geometry.square)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BoardSpeech.label(s, in: store.displayedPosition))
            .accessibilityValue(value(s))
            .accessibilityAddTraits(store.selected == s ? [.isButton, .isSelected] : [.isButton])
            .accessibilitySortPriority(Double(64 - order))
            .accessibilityAction { store.tap(s) }
            .accessibilityAction(named: Text("Seçimi temizle")) { store.clearSelection() }
    }

    private func value(_ s: Square) -> String {
        let position = store.displayedPosition
        var parts: [String] = []
        if store.isLive && store.targets.contains(s) { parts.append(position[s] == nil ? "gidilebilir" : "alınabilir") }
        if position.isCheck && position.kingSquare(position.sideToMove) == s { parts.append("şah altında") }
        if let m = store.displayedLastMove, m.to == s { parts.append("son hamle") }
        if store.isLive, let m = store.hint, m.from == s || m.to == s { parts.append("ipucu") }
        return parts.joined(separator: ", ")
    }
}
