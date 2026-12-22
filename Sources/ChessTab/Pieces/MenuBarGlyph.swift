import SwiftUI

/// Durum çubuğu ve uygulama simgesi için tek renk at silüeti (göz, ters sarımla boşluktur).
enum MenuBarGlyph {
    /// `rect` içine oranı korunarak ortalanır. Koordinat düzeni y aşağı doğrudur.
    static func knightPath(in rect: CGRect) -> Path {
        let box = source.boundingRect
        let scale = min(rect.width / box.width, rect.height / box.height)
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -box.midX, y: -box.midY)
        return source.applying(transform)
    }

    private static let source = Path(svg: [
        "M31.86 76.94 C28.61 67.39 33.77 60.13 40.45 54.4 C43.31 51.91 45.23 49.62 45.7 46.85 C42.36 50.19 38.54 50.58 35.29 51.53 C32.24 52.49 31.47 54.97 29.56 57.26 C27.46 59.74 23.83 60.32 21.35 58.41 C18.49 56.12 17.15 52.49 18.1 49.43 C19.63 45.23 24.21 41.6 26.13 35.3 C27.46 30.9 29.56 27.27 33.19 24.22 C32.43 20.4 32.62 16.2 33.77 12.38 C38.16 14.67 41.41 17.72 42.93 21.35 C49.43 18.87 56.11 20.97 59.17 26.32 C64.9 27.66 69.1 32.43 69.67 38.54 C74.07 41.98 76.17 47.33 75.4 53.06 C78.27 58.41 78.46 64.52 76.36 69.68 C75.59 72.16 74.64 74.64 72.35 76.94 Z",
        "M38.3 32.6 C38.3 30.78 36.82 29.3 35 29.3 C33.18 29.3 31.7 30.78 31.7 32.6 C31.7 34.42 33.18 35.9 35 35.9 C36.82 35.9 38.3 34.42 38.3 32.6 Z",
        "M29 80.4 L71 80.4 C76 80.4 78 83 78 86.4 C78 90 76 92 72 92 L28 92 C24 92 22 90 22 86.4 C22 83 24 80.4 29 80.4 Z",
    ].joined(separator: " "))
}
