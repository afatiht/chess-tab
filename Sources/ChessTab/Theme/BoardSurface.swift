import CoreGraphics
import SwiftUI

/// Tahtanın kareleri ve malzemesi. Doku bir kez çizilir, sonra hazır görüntü olarak kullanılır.
@MainActor
struct BoardSurface: View {
    let theme: BoardTheme
    @Environment(\.displayScale) private var displayScale

    init(theme: BoardTheme) { self.theme = theme }

    var body: some View {
        GeometryReader { geometry in
            surface(side: min(geometry.size.width, geometry.size.height))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func surface(side: CGFloat) -> some View {
        if let image = SurfaceCache.image(for: theme, pixels: Int((side * displayScale).rounded())) {
            Image(decorative: image, scale: displayScale)
                .resizable()
                .interpolation(.high)
                .frame(width: side, height: side)
        } else {
            plain.frame(width: side, height: side)
        }
    }

    /// Görüntü üretilemezse dokusuz kareler
    private var plain: some View {
        Canvas { context, size in
            let cell = size.width / 8
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(theme.lightSquare))
            var squares = Path()
            for row in 0..<8 {
                for column in 0..<8 where (row + column) % 2 == 1 {
                    squares.addRect(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                }
            }
            context.fill(squares, with: .color(theme.darkSquare))
        }
    }
}

/// Tema + piksel boyutuna göre çizilmiş dokular.
@MainActor
private enum SurfaceCache {
    private static var images: [String: CGImage] = [:]
    private static var order: [String] = []
    private static let limit = 16

    static func image(for theme: BoardTheme, pixels: Int) -> CGImage? {
        guard pixels >= 8 else { return nil }
        let side = min(pixels, 2048)
        let key = "\(theme.id)-\(side)"
        if let hit = images[key] { return hit }
        guard let image = render(theme.texture, side: side) else { return nil }
        if order.count >= limit { images[order.removeFirst()] = nil }
        images[key] = image
        order.append(key)
        return image
    }

    private static func render(_ texture: SurfaceTexture, side: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(texture.pixels(side: side)) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
