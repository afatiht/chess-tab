import ChessCore
import Foundation

/// Yazıların zeminle karşıtlığı (WCAG AA: küçük yazıda en az 4.5). `ChessTab --contrast-check` ile denetlenir.
enum Contrast {
    static let minimum = 4.5
    /// Vurgulu küçük düğmenin zeminindeki vurgu rengi payı; daha koyusu Mermer'de yazıyı okunmaz kılar.
    static let button = 0.08, buttonHover = 0.11

    static func ratio(_ a: RGB, _ b: RGB) -> Double {
        func light(_ c: RGB) -> Double {
            func linear(_ v: Float) -> Double { v <= 0.04045 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
        }
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// Sınırın altında kalan çiftler; boşsa bütün temalar okunaklıdır.
    static func problems() -> [String] {
        var found: [String] = []
        for palette in BoardPalette.all {
            func check(_ what: String, _ text: RGB, on ground: RGB) {
                let value = ratio(text, ground)
                if value < minimum { found.append("\(palette.name), \(what): \(String(format: "%.2f", value))") }
            }
            let accent = RGB(hex: palette.accent)
            for (place, hex) in [("zemin", palette.background), ("kart", palette.surface)] {
                let ground = RGB(hex: hex)
                check("yazı, \(place)", RGB(hex: palette.text), on: ground)
                check("ikincil yazı, \(place)", RGB(hex: palette.secondaryText), on: ground)
                check("vurgu, \(place)", accent, on: ground)
                for quality in MoveQuality.allCases {
                    check("\(quality.title), \(place)", RGB(hex: BoardPalette.qualityHex(quality, isDark: palette.isDark)), on: ground)
                }
                for share in [button, buttonHover] {
                    check("vurgulu düğme, \(place)", accent, on: ground.mixed(accent, Float(share)))
                }
            }
            // Sudoku kâğıdındaki basılı ve elle yazılmış rakamlar
            check("sudoku rakamı", RGB(hex: palette.frame), on: RGB(hex: palette.light))
            check("sudoku kalemi", RGB(hex: palette.pen), on: RGB(hex: palette.light))
            // Dolu düğme: olağan, fare üstünde, basılı (ThemedButtonStyle)
            let label = RGB(hex: palette.onAccent)
            for (shade, share) in [(RGB(1, 1, 1), 0), (RGB(1, 1, 1), 0.12), (RGB(0, 0, 0), 0.14)] as [(RGB, Float)] {
                check("dolu düğme", label, on: accent.mixed(shade, share))
            }
        }
        return found
    }

    static func run() -> Int32 {
        let problems = problems()
        print(problems.isEmpty ? "TAMAM: \(BoardPalette.all.count) temanın yazıları okunaklı" : problems.joined(separator: "\n"))
        return problems.isEmpty ? 0 : 1
    }
}
