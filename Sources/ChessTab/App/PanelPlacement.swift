import Foundation

/// Panelin ekrandaki yeri. Koordinatlar AppKit düzeninde: y yukarı doğru artar.
enum PanelPlacement {
    static let margin: CGFloat = 8
    static let gap: CGFloat = 6

    /// Menü çubuğu simgesinin altı; panel ekrana sığmıyorsa üst kenarı görünür kalır.
    static func below(anchor: CGRect, size: CGSize, visible: CGRect) -> CGRect {
        let top = min(anchor.minY, visible.maxY) - gap
        return clamp(CGRect(x: anchor.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height),
                     to: visible)
    }

    /// Kaydedilmiş sol üst köşe hâlâ bir ekrandaysa oradaki çerçeve, değilse nil.
    static func restored(topLeft: CGPoint, size: CGSize, screens: [CGRect]) -> CGRect? {
        let frame = CGRect(x: topLeft.x, y: topLeft.y - size.height, width: size.width, height: size.height)
        guard let visible = bestScreen(for: frame, in: screens) else { return nil }
        return clamp(frame, to: visible)
    }

    /// Boyut değişince üst kenar ve yatay orta sabit kalır.
    static func resized(_ frame: CGRect, to size: CGSize, screens: [CGRect]) -> CGRect {
        let next = CGRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height, width: size.width, height: size.height)
        guard let visible = bestScreen(for: frame, in: screens) else { return next }
        return clamp(next, to: visible)
    }

    static func bestScreen(for frame: CGRect, in screens: [CGRect]) -> CGRect? {
        func overlap(_ screen: CGRect) -> CGFloat {
            let part = screen.intersection(frame)
            return part.isNull ? 0 : part.width * part.height
        }
        return screens.max { overlap($0) < overlap($1) }.flatMap { overlap($0) > 0 ? $0 : nil }
    }

    static func clamp(_ frame: CGRect, to visible: CGRect) -> CGRect {
        var result = frame
        result.origin.x = max(visible.minX + margin, min(frame.minX, visible.maxX - margin - frame.width))
        // Önce alt kenar, sonra üst kenar: çakışırsa üst kazanır.
        result.origin.y = min(max(frame.minY, visible.minY + margin), visible.maxY - frame.height)
        result.origin.x.round()
        result.origin.y.round()
        return result
    }
}
