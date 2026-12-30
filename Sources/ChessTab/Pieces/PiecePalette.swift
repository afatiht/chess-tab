import ChessCore
#if canImport(SwiftUI)
import SwiftUI
#endif

/// Bir takımın tek renginin malzemesi: gövde geçişi, dış çizgi ve ayrıntı tonları.
struct PiecePalette {
    let gradient: Gradient
    /// Geçişin, parça genişliğine oranla düşey eğimi
    let tilt: CGFloat
    let outline: Color
    let outlineWidth: CGFloat
    /// Koyu karelerde silüeti ayıran ince ışık çizgisi
    let halo: Color?
    let seam: Color
    private let tones: [PieceShape.Tone: Color]

    private init(stops: [(CGFloat, UInt32)], tilt: CGFloat, outline: Color, outlineWidth: CGFloat,
                 halo: Color?, seam: Color, tones: [PieceShape.Tone: Color]) {
        gradient = Gradient(stops: stops.map { Gradient.Stop(color: Self.hex($0.1), location: $0.0) })
        self.tilt = tilt
        self.outline = outline
        self.outlineWidth = outlineWidth
        self.halo = halo
        self.seam = seam
        self.tones = tones
    }

    func color(_ tone: PieceShape.Tone) -> Color { tones[tone] ?? outline }

    static func with(setID: String, color: PieceColor) -> PiecePalette {
        switch (setID, color) {
        case ("selcuklu", .white): return selcukluWhite
        case ("selcuklu", .black): return selcukluBlack
        case (_, .white): return klasikWhite
        case (_, .black): return klasikBlack
        }
    }

    private static func hex(_ value: UInt32, _ opacity: Double = 1) -> Color {
        Color(.sRGB,
              red: Double((value >> 16) & 0xFF) / 255,
              green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255,
              opacity: opacity)
    }

    static let klasikWhite = PiecePalette(
        stops: [(0, 0xDDC69A), (0.1, 0xF1E2C2), (0.32, 0xFFFBF0), (0.6, 0xF2E2C0), (0.9, 0xBE9C68), (1, 0xD0B282)],
        tilt: 0.12,
        outline: hex(0x3B2414), outlineWidth: 3.4,
        halo: nil,
        seam: hex(0x3B2414, 0.6),
        tones: [
            .shade: hex(0x7A4F26, 0.26),
            .gleam: hex(0xFFFFFF, 0.7),
            .ink: hex(0x3B2414),
            .accent: hex(0xB98A3E),
            .carve: hex(0x3B2414),
            .eye: hex(0x3B2414),
            .pupil: hex(0xFFFFFF, 0.9),
        ]
    )

    static let klasikBlack = PiecePalette(
        stops: [(0, 0x33251F), (0.1, 0x48362E), (0.32, 0x75594C), (0.6, 0x35261F), (0.9, 0x140C0A), (1, 0x33241E)],
        tilt: 0.12,
        outline: hex(0x0C0706), outlineWidth: 3.2,
        halo: hex(0xF3DFC0, 0.5),
        seam: hex(0x0C0706, 0.8),
        tones: [
            .shade: hex(0x050302, 0.42),
            .gleam: hex(0xFFE9D2, 0.36),
            .ink: hex(0x0C0706),
            .accent: hex(0xD8AE62),
            .carve: hex(0xB8937A, 0.75),
            .eye: hex(0xF0D3AE, 0.95),
            .pupil: hex(0x0C0706),
        ]
    )

    static let selcukluWhite = PiecePalette(
        stops: [(0, 0xFFFDF5), (0.3, 0xFFFDF5), (0.3, 0xF1E8D3), (0.7, 0xF1E8D3), (0.7, 0xCFBF9C), (1, 0xCFBF9C)],
        tilt: 0,
        outline: hex(0x17333B), outlineWidth: 3.4,
        halo: nil,
        seam: hex(0x17333B, 0.75),
        tones: [
            .shade: hex(0x6D5730, 0.22),
            .gleam: hex(0xFFFFFF, 0.9),
            .ink: hex(0x17333B),
            .accent: hex(0x1F97A0),
            .carve: hex(0x17333B),
            .eye: hex(0x17333B),
            .pupil: hex(0xFFFFFF, 0.95),
        ]
    )

    static let selcukluBlack = PiecePalette(
        stops: [(0, 0x46527A), (0.3, 0x46527A), (0.3, 0x2B3557), (0.7, 0x2B3557), (0.7, 0x171D34), (1, 0x171D34)],
        tilt: 0,
        outline: hex(0x070B14), outlineWidth: 3.2,
        halo: hex(0xE9DCC0, 0.52),
        seam: hex(0x070B14, 0.85),
        tones: [
            .shade: hex(0x04060D, 0.35),
            .gleam: hex(0xFFE9BE, 0.9),
            .ink: hex(0x070B14),
            .accent: hex(0xD9A441),
            .carve: hex(0xD9A441),
            .eye: hex(0xD9A441),
            .pupil: hex(0x070B14),
        ]
    )
}
