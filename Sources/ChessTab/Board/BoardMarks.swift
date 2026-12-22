import ChessCore
import ChessPlay
import SwiftUI

/// Taşların altındaki kare işaretleri.
@MainActor struct BoardMarksLayer: View {
    let store: GameStore
    let model: BoardInteraction
    let geometry: BoardGeometry
    let theme: BoardTheme
    let showsTargets: Bool

    var body: some View {
        ZStack {
            tints
            checkGlow
            if showsTargets && store.isLive { targets }
            hover
            rings
        }
        .frame(width: geometry.side, height: geometry.side)
    }

    // MARK: Renk tonları

    @ViewBuilder private var tints: some View {
        if let m = store.displayedLastMove {
            tint(m.from, theme.lastMove.opacity(0.42))
            tint(m.to, theme.lastMove.opacity(0.55))
        }
        if store.isLive {
            if let m = store.hint {
                tint(m.from, theme.hint.opacity(0.35))
                tint(m.to, theme.hint.opacity(0.35))
            }
            if let m = store.premove { premove(m) }
            if let s = store.selected { tint(s, theme.selection.opacity(0.68)) }
        }
    }

    private func tint(_ s: Square, _ color: Color) -> some View {
        Rectangle()
            .fill(color)
            .frame(width: geometry.square, height: geometry.square)
            .position(geometry.center(of: s))
    }

    private func premove(_ m: Move) -> some View {
        ForEach([m.from, m.to], id: \.self) { s in
            Rectangle()
                .fill(theme.accent.opacity(0.38))
                .overlay(
                    Rectangle().strokeBorder(theme.accent.opacity(0.9),
                                             style: StrokeStyle(lineWidth: max(1.5, geometry.square * 0.04), dash: [5, 4]))
                )
                .frame(width: geometry.square, height: geometry.square)
                .position(geometry.center(of: s))
        }
    }

    // MARK: Şah

    @ViewBuilder private var checkGlow: some View {
        let position = store.displayedPosition
        if position.isCheck {
            Rectangle()
                .fill(RadialGradient(colors: [theme.check, theme.check.opacity(0.7), theme.check.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: geometry.square * 0.7))
                .frame(width: geometry.square, height: geometry.square)
                .position(geometry.center(of: position.kingSquare(position.sideToMove)))
        }
    }

    // MARK: Gidilebilir kareler

    private var targets: some View {
        ForEach(store.targets.sorted(), id: \.self) { s in
            targetMark(isCapture: isCapture(s))
                .position(geometry.center(of: s))
        }
    }

    private func isCapture(_ s: Square) -> Bool {
        let position = store.displayedPosition
        if position[s] != nil { return true }
        guard let from = store.selected, position[from]?.kind == .pawn else { return false }
        return from.file != s.file
    }

    @ViewBuilder private func targetMark(isCapture: Bool) -> some View {
        if isCapture {
            Circle()
                .strokeBorder(theme.target.opacity(0.5), lineWidth: geometry.square * 0.09)
                .frame(width: geometry.square * 0.95, height: geometry.square * 0.95)
        } else {
            Circle()
                .fill(theme.target.opacity(0.5))
                .frame(width: geometry.square * 0.29, height: geometry.square * 0.29)
        }
    }

    // MARK: Sürükleme ve çizimler

    @ViewBuilder private var hover: some View {
        if let s = model.hover, s != model.drag?.from {
            let isLegal = store.targets.contains(s)
            Rectangle()
                .fill(isLegal ? theme.selection.opacity(0.65) : Color.clear)
                .overlay(Rectangle().strokeBorder(Color.white.opacity(isLegal ? 0.85 : 0.3), lineWidth: geometry.square * 0.05))
                .frame(width: geometry.square, height: geometry.square)
                .position(geometry.center(of: s))
        }
    }

    private var rings: some View {
        ForEach(model.annotations.filter { $0.from == $0.to }, id: \.self) { ring($0.from).opacity(0.85) }
    }

    private func ring(_ s: Square) -> some View {
        Circle()
            .strokeBorder(theme.accent, lineWidth: geometry.square * 0.07)
            .frame(width: geometry.square * 0.93, height: geometry.square * 0.93)
            .position(geometry.center(of: s))
    }
}

/// Klavye imleci; hem açık hem koyu karede seçilsin diye çift çizgi.
@MainActor struct BoardCursorMark: View {
    let square: CGFloat
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: square * 0.08)
            .strokeBorder(Color.black.opacity(0.55), lineWidth: square * 0.1)
            .overlay(
                RoundedRectangle(cornerRadius: square * 0.08)
                    .inset(by: square * 0.018)
                    .strokeBorder(color, lineWidth: square * 0.06)
            )
            .frame(width: square, height: square)
    }
}
