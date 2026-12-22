import ChessCore
import SwiftUI

enum PieceSets {
    static let all: [(id: String, name: String)] = [
        (id: "klasik", name: "Klasik"),
        (id: "selcuklu", name: "Selçuklu"),
    ]
}

/// Tek taş. `size` karenin kenarıdır; taş ve yumuşak gölgesi bu kareye sığar.
/// Yeniden çizim yalnızca taş, takım veya boyut değişince yapılır; konum canlandırması çizimi tetiklemez.
struct PieceView: View {
    let piece: Piece
    let setID: String
    let size: CGFloat

    init(piece: Piece, setID: String, size: CGFloat) {
        self.piece = piece
        self.setID = setID
        self.size = size
    }

    var body: some View {
        let shape = PieceShape.with(setID: setID, kind: piece.kind)
        let palette = PiecePalette.with(setID: setID, color: piece.color)
        Canvas { context, canvasSize in
            guard let shape else { return }
            PieceArtist.draw(shape, palette: palette, side: min(canvasSize.width, canvasSize.height), in: context)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

enum PieceArtist {
    static func draw(_ shape: PieceShape, palette: PiecePalette, side: CGFloat, in base: GraphicsContext) {
        var context = base
        context.scaleBy(x: side / 100, y: side / 100)
        drawContactShadow(in: context)

        if let halo = palette.halo {
            context.stroke(shape.silhouette, with: .color(halo), style: stroke(palette.outlineWidth + 2.6))
        }
        context.stroke(shape.silhouette, with: .color(palette.outline), style: stroke(palette.outlineWidth))

        for layer in shape.layers {
            switch layer {
            case .part(let path, let bounds):
                let rise = bounds.width * palette.tilt
                let start = CGPoint(x: bounds.minX, y: bounds.midY - rise)
                let end = CGPoint(x: bounds.maxX, y: bounds.midY + rise)
                context.fill(path, with: .linearGradient(palette.gradient, startPoint: start, endPoint: end))
                context.stroke(path, with: .color(palette.seam), style: stroke(1))
            case .fill(let tone, let path):
                context.fill(path, with: .color(palette.color(tone)))
            case .line(let tone, let width, let path):
                context.stroke(path, with: .color(palette.color(tone)), style: stroke(width))
            }
        }
    }

    private static func stroke(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }

    /// Bulanıklık süzgeci yerine yassıltılmış ışınsal geçiş.
    private static func drawContactShadow(in base: GraphicsContext) {
        var context = base
        context.translateBy(x: 52, y: 90.5)
        context.scaleBy(x: 1, y: 0.22)
        let disc = Path(ellipseIn: CGRect(x: -34, y: -34, width: 68, height: 68))
        context.fill(disc, with: .radialGradient(shadow, center: .zero, startRadius: 0, endRadius: 34))
    }

    private static let shadow = Gradient(stops: [
        Gradient.Stop(color: Color.black.opacity(0.42), location: 0),
        Gradient.Stop(color: Color.black.opacity(0.26), location: 0.55),
        Gradient.Stop(color: Color.black.opacity(0), location: 1),
    ])
}
