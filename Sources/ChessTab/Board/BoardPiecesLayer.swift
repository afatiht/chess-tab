import ChessCore
import ChessPlay
import SwiftUI

@MainActor struct BoardPiecesLayer: View {
    let store: GameStore
    let model: BoardInteraction
    let geometry: BoardGeometry
    let setID: String

    var body: some View {
        let promotion = store.isLive ? store.pendingPromotion : nil
        let fallen = fallenKing
        ZStack {
            ForEach(model.tracker.pieces) { p in
                slot(p, promotion: promotion, fallen: fallen)
                    .position(location(of: p, promotion: promotion))
                    .zIndex(depth(of: p))
                    // Belirme/kaybolma tahtanın ortasına göre ölçeklenmesin diye yalnızca saydamlık.
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
            premoveGhost
        }
        .frame(width: geometry.side, height: geometry.side)
        .animation(model.reducesMotion ? nil : .smooth(duration: 0.45), value: geometry.bottom)
        .animation(model.reducesMotion ? nil : .snappy(duration: 0.16), value: promotion)
    }

    private func slot(_ p: TrackedPiece, promotion: Move?, fallen: Square?) -> some View {
        BoardPieceSlot(piece: p.piece, setID: setID, size: geometry.square,
                       isLifted: model.drag?.id == p.id,
                       isCaptured: p.isCaptured,
                       isHidden: p.square == promotion?.to,
                       isFallen: !p.isCaptured && p.square == fallen,
                       animates: !model.reducesMotion)
            .equatable()
    }

    private func location(of p: TrackedPiece, promotion: Move?) -> CGPoint {
        if let d = model.drag, d.id == p.id { return d.location }
        // Terfi seçilirken piyon son yatayda bekler.
        if let promotion, !p.isCaptured, p.square == promotion.from { return geometry.center(of: promotion.to) }
        return geometry.center(of: p.square)
    }

    private func depth(of p: TrackedPiece) -> Double {
        if model.drag?.id == p.id { return 3 }
        if p.isCaptured { return 0 }
        return p.hasMoved ? 2 : 1
    }

    /// Mat olan veya terk eden tarafın şahı devrilir.
    private var fallenKing: Square? {
        guard store.ply == store.game.moves.count, let winner = store.result?.winner else { return nil }
        return store.displayedPosition.kingSquare(winner.opposite)
    }

    @ViewBuilder private var premoveGhost: some View {
        if store.isLive, let m = store.premove, let piece = store.displayedPosition[m.from] {
            PieceView(piece: m.promotion.map { Piece(piece.color, $0) } ?? piece, setID: setID, size: geometry.square)
                .opacity(0.45)
                .position(geometry.center(of: m.to))
                .zIndex(2)
        }
    }
}

/// Tek taşın görünümü. Konumu dışarıdan verilir; sürükleme sırasında yeniden çizilmez.
@MainActor struct BoardPieceSlot: View, Equatable {
    let piece: Piece
    let setID: String
    let size: CGFloat
    let isLifted: Bool
    let isCaptured: Bool
    let isHidden: Bool
    let isFallen: Bool
    let animates: Bool

    var body: some View {
        ZStack {
            PieceView(piece: piece, setID: setID, size: size)
                .id(piece) // terfide eski biçim yenisine karışarak geçer
                .transition(.opacity)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(isFallen ? 84 : 0))
        .offset(y: isFallen ? size * 0.12 : 0)
        .animation(animates ? .spring(duration: 0.75, bounce: 0.35).delay(isFallen ? 0.35 : 0) : nil, value: isFallen)
        .scaleEffect(isCaptured ? 0.55 : 1)
        .opacity(isCaptured || isHidden ? 0 : 1)
        .animation(animates ? .easeIn(duration: 0.18).delay(isCaptured ? 0.12 : 0) : nil, value: isCaptured)
        .scaleEffect(isLifted ? 1.18 : 1)
        .shadow(color: .black.opacity(isLifted ? 0.38 : 0), radius: isLifted ? size * 0.12 : 0, y: isLifted ? size * 0.12 : 0)
        .animation(animates ? .spring(duration: 0.22, bounce: 0.25) : nil, value: isLifted)
    }
}
