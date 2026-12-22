import ChessCore
import SwiftUI

/// Terfi karesinden tahtanın içine doğru açılan seçici.
@MainActor struct BoardPromotionPicker: View {
    let move: Move
    let color: PieceColor
    let geometry: BoardGeometry
    let theme: BoardTheme
    let setID: String
    let selectedIndex: Int
    let animates: Bool
    let onHover: (Int) -> Void
    let onChoose: (PieceKind) -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.black.opacity(0.34))
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)
            column
                .modifier(BoardPopIn(anchor: opensDown ? .top : .bottom, scale: 0.8, animates: animates))
                .position(x: geometry.center(of: move.to).x,
                          y: opensDown ? geometry.square * 2 : geometry.side - geometry.square * 2)
        }
        .frame(width: geometry.side, height: geometry.side)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Terfi seçimi")
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onCancel)
    }

    private var opensDown: Bool { geometry.row(of: move.to) == 0 }

    /// Vezir her zaman terfi karesinin üstünde durur.
    private var order: [Int] {
        let indices = Array(BoardInteraction.promotionKinds.indices)
        return opensDown ? indices : indices.reversed()
    }

    private var column: some View {
        VStack(spacing: 0) {
            ForEach(order, id: \.self) { cell($0) }
        }
        .background(RoundedRectangle(cornerRadius: geometry.square * 0.14, style: .continuous).fill(theme.surface))
        .overlay(
            RoundedRectangle(cornerRadius: geometry.square * 0.14, style: .continuous)
                .strokeBorder(theme.accent, lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
    }

    private func cell(_ index: Int) -> some View {
        let kind = BoardInteraction.promotionKinds[index]
        let isSelected = index == selectedIndex
        return Button {
            onChoose(kind)
        } label: {
            PieceView(piece: Piece(color, kind), setID: setID, size: geometry.square * 0.88)
                .scaleEffect(isSelected ? 1.06 : 0.94)
                .frame(width: geometry.square, height: geometry.square)
                .background(
                    RoundedRectangle(cornerRadius: geometry.square * 0.1, style: .continuous)
                        .fill(theme.accent.opacity(isSelected ? 0.35 : 0))
                        .padding(3)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in if inside { onHover(index) } }
        .accessibilityLabel(BoardSpeech.capitalizedName(kind))
        .accessibilityHint("Piyonu bu taşa terfi ettirir")
    }
}
