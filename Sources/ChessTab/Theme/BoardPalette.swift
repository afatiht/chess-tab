import ChessCore

/// Temaların ham renkleri ("RRGGBB"). Yazı ve hamle kalitesi renkleri hem zeminde hem kartta en az 4.5:1 karşıtlık verir;
/// `Contrast` bunu derleme akışında denetler.
struct BoardPalette: Sendable {
    let id, name: String
    let material: SurfaceMaterial
    let isDark: Bool
    let light, dark: String
    let frame, frameText: String
    let background, surface: String
    let text, secondaryText: String
    let accent, onAccent: String
    let lastMove, selection, target, check, hint: String

    /// Sudoku kâğıdında (`light`) oyuncunun yazdığı rakamların mürekkebi; basılı rakamlardan (`frame`) rengiyle ayrılır.
    var pen: String {
        switch id {
        case "iznik": return "0B756D"
        case "gece": return "164548"
        case "mermer": return "25639A"
        case "ebru": return "1F6670"
        default: return "17505A"
        }
    }
    /// Sudokuda yanlış rakamın mürekkebi
    static let wrongInk = "8A1710"

    /// Uyarı yazısı ve kalite rozeti; koyu ve açık temalarda ayrı tonlar
    static func qualityHex(_ quality: MoveQuality, isDark: Bool) -> String {
        switch quality {
        case .brilliant: return isDark ? "4FC3C7" : "0D6E75"
        case .best: return isDark ? "7CC58A" : "2A703F"
        case .good: return isDark ? "9DBB8C" : "4D6D39"
        case .book: return isDark ? "C9A77C" : "815D38"
        case .inaccuracy: return isDark ? "E6BE4E" : "815F00"
        case .mistake: return isDark ? "EF9A56" : "9E4D0E"
        case .blunder: return isDark ? "F07A6C" : "B3281E"
        }
    }

    static let all: [BoardPalette] = [
        BoardPalette(id: "ceviz", name: "Ceviz", material: .walnut, isDark: true,
                     light: "E2BE8A", dark: "9E6A45",
                     frame: "2E1A10", frameText: "D9B788",
                     background: "38231A", surface: "482F23",
                     text: "F8ECDA", secondaryText: "D3B696",
                     accent: "E9AE55", onAccent: "2B180D",
                     lastMove: "E8B93C", selection: "F3CF63", target: "24311B", check: "C8321F", hint: "2F8F83"),
        BoardPalette(id: "iznik", name: "İznik", material: .tile, isDark: false,
                     light: "F4F7F5", dark: "4776B8",
                     frame: "173A72", frameText: "DCE9F2",
                     background: "E4ECEF", surface: "FAFCFB",
                     text: "14284A", secondaryText: "4A5F7C",
                     accent: "1D559F", onAccent: "FFFFFF",
                     lastMove: "3FB0A6", selection: "2FA79C", target: "10264F", check: "C9301F", hint: "D9652B"),
        BoardPalette(id: "gece", name: "Gece Kahvesi", material: .leather, isDark: true,
                     light: "CDAA7E", dark: "8C654B",
                     frame: "120D0B", frameText: "C7A25C",
                     background: "17110F", surface: "261C18",
                     text: "F2E7D8", secondaryText: "B7A28C",
                     accent: "D2A955", onAccent: "1A120D",
                     lastMove: "D9AE45", selection: "EBC765", target: "1F1410", check: "C4331F", hint: "5FA79A"),
        BoardPalette(id: "mermer", name: "Mermer", material: .marble, isDark: false,
                     light: "F0EFEC", dark: "678576",
                     frame: "2C3B34", frameText: "D5DED7",
                     background: "E3E4E0", surface: "F7F7F4",
                     text: "1F2A26", secondaryText: "52605A",
                     accent: "2F6650", onAccent: "FFFFFF",
                     lastMove: "C9A23A", selection: "D8AE3C", target: "1E3A30", check: "B92F26", hint: "2D6FA8"),
        BoardPalette(id: "ebru", name: "Ebru", material: .paper, isDark: false,
                     light: "F2E3CB", dark: "AE6A66",
                     frame: "4A2230", frameText: "F0D9C0",
                     background: "EFE2D3", surface: "FBF4EA",
                     text: "3A1C28", secondaryText: "72505A",
                     accent: "97303F", onAccent: "FFF8F0",
                     lastMove: "D79A2E", selection: "E2AA3A", target: "331522", check: "C0202A", hint: "2D7C86"),
    ]
}
