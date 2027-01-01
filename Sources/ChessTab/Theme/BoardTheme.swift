import SwiftUI

struct BoardTheme: Identifiable {
    let id: String
    let name: String
    let lightSquare, darkSquare: Color
    /// Çerçeve ve koordinatlar
    let frame, frameText: Color
    /// Panel zemini, kart zemini
    let background, surface: Color
    let text, secondaryText, accent: Color
    /// Vurgu rengiyle dolu alanların üstündeki yazı
    let onAccent: Color
    let lastMove, selection, target, check, hint: Color
    /// Sudokuda oyuncunun rakamları ve yanlış rakam
    let pen, wrongInk: Color
    let isDark: Bool
    let texture: SurfaceTexture

    static let all: [BoardTheme] = BoardPalette.all.map(BoardTheme.init(palette:))
    static func with(id: String) -> BoardTheme { all.first { $0.id == id } ?? all[0] }

    private init(palette p: BoardPalette) {
        id = p.id
        name = p.name
        lightSquare = Color(hex: p.light)
        darkSquare = Color(hex: p.dark)
        frame = Color(hex: p.frame)
        frameText = Color(hex: p.frameText)
        background = Color(hex: p.background)
        surface = Color(hex: p.surface)
        text = Color(hex: p.text)
        secondaryText = Color(hex: p.secondaryText)
        accent = Color(hex: p.accent)
        onAccent = Color(hex: p.onAccent)
        lastMove = Color(hex: p.lastMove)
        selection = Color(hex: p.selection)
        target = Color(hex: p.target)
        check = Color(hex: p.check)
        hint = Color(hex: p.hint)
        pen = Color(hex: p.pen)
        wrongInk = Color(hex: BoardPalette.wrongInk)
        isDark = p.isDark
        texture = SurfaceTexture(material: p.material, light: RGB(hex: p.light), dark: RGB(hex: p.dark))
    }
}

private struct BoardThemeKey: EnvironmentKey {
    static let defaultValue: BoardTheme = BoardTheme.all[0]
}

extension EnvironmentValues {
    var boardTheme: BoardTheme {
        get { self[BoardThemeKey.self] }
        set { self[BoardThemeKey.self] = newValue }
    }
}

extension Color {
    /// "RRGGBB" ya da "#RRGGBB"
    init(hex: String) {
        let c = RGB(hex: hex)
        self.init(.sRGB, red: Double(c.r), green: Double(c.g), blue: Double(c.b), opacity: 1)
    }
}
