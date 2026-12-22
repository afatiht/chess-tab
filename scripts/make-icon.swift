// ChessTab simgesini çizer ve .icns üretir.
// Kullanım: swift scripts/make-icon.swift <çıktı.icns>
// Bütün ölçüler sol üst köşesi (0,0) olan 1024×1024'lük tuvale göredir.
import AppKit

enum Shape {
    static let head = "M 402 706 C 398 630 470 588 494 500 C 462 522 436 520 414 536 C 396 562 356 574 330 552 C 304 536 294 506 308 480 C 332 436 362 400 376 352 C 384 318 404 292 432 276 C 428 246 434 218 450 194 C 478 206 500 228 512 258 C 634 274 716 384 714 524 C 713 596 690 652 676 706 Z"
    static let mane = "M 512 258 C 634 274 716 384 714 524 C 713 596 690 652 676 706 L 604 706 C 626 664 640 622 644 582 C 628 586 612 584 600 576 C 620 556 630 530 632 502 C 616 508 600 506 588 498 C 606 478 612 452 610 426 C 594 434 578 432 566 424 C 580 402 582 378 574 356 C 560 362 546 360 536 352 C 540 318 530 286 512 258 Z"
    static let grooves = "M 536 352 C 556 338 562 318 556 292 M 566 424 C 602 404 618 372 612 330 M 588 498 C 636 478 664 440 664 392 M 600 576 C 654 556 688 520 696 466"
    static let cheek = "M 494 500 C 516 478 526 446 516 414"
    static let base = "M 384 700 C 384 686 392 680 404 680 L 676 680 C 688 680 696 686 696 700 C 696 712 688 720 678 722 C 684 742 704 752 722 762 C 738 771 746 784 746 802 L 746 822 C 746 834 738 842 726 842 L 354 842 C 342 842 334 834 334 822 L 334 802 C 334 784 342 771 358 762 C 376 752 396 742 402 722 C 392 720 384 712 384 700 Z"
    static let ear = "M 452 218 C 442 238 438 256 440 274 C 452 272 464 274 474 278 C 474 256 466 234 452 218 Z"
    static let eye = "M 408 372 C 420 356 442 352 458 364 C 450 382 426 388 408 372 Z"
    static let nostril = "M 330 508 C 334 496 346 492 354 498 C 352 510 342 516 330 508 Z"
    static let mouth = "M 330 552 C 352 540 366 536 392 528"
    static let baseLines = "M 404 722 L 676 722 M 340 794 L 740 794"
}

/// Yalnızca mutlak M, L, C ve Z komutlarını okur.
func path(_ data: String) -> CGPath {
    let path = CGMutablePath()
    let tokens = data.split(separator: " ").map(String.init)
    var i = 0
    func point() -> CGPoint {
        defer { i += 2 }
        return CGPoint(x: Double(tokens[i])!, y: Double(tokens[i + 1])!)
    }
    while i < tokens.count {
        let command = tokens[i]
        i += 1
        switch command {
        case "M": path.move(to: point())
        case "L": path.addLine(to: point())
        case "C":
            let c1 = point(), c2 = point(), end = point()
            path.addCurve(to: end, control1: c1, control2: c2)
        case "Z": path.closeSubpath()
        default: fatalError("Bilinmeyen yol komutu: \(command)")
        }
    }
    return path
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    let parts: [CGFloat] = [
        CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha,
    ]
    return CGColor(colorSpace: space, components: parts)!
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
}

struct Painter {
    let ctx: CGContext
    /// 1024'lük tuvalden piksele oran
    let scale: CGFloat

    func fill(_ path: CGPath, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.addPath(path)
        ctx.fillPath()
    }

    func fill(_ path: CGPath, from: CGPoint, to: CGPoint, _ stops: [(CGFloat, CGColor)]) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(gradient(stops), start: from, end: to,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    func glow(center: CGPoint, radius: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        ctx.drawRadialGradient(gradient(stops), startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: radius, options: [])
    }

    func stroke(_ path: CGPath, _ color: CGColor, width: CGFloat) {
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.addPath(path)
        ctx.strokePath()
    }

    /// Gölge ölçüleri dönüşümden etkilenmez; piksele elle çevrilir.
    func shadowed(_ color: CGColor, blur: CGFloat, drop: CGFloat, _ body: () -> Void) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: color)
        body()
        ctx.restoreGState()
    }
}

/// Tahta düzlemi: u soldan sağa, v arkadan öne 0...1.
func boardPoint(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
    let depth: CGFloat = 1 / (1 + (1 - v) * 1.15)
    return CGPoint(x: 512 + (u - 0.5) * 1120 * depth, y: 330 + 538 * depth)
}

func boardQuad(_ u0: CGFloat, _ v0: CGFloat, _ u1: CGFloat, _ v1: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: [boardPoint(u0, v0), boardPoint(u1, v0), boardPoint(u1, v1), boardPoint(u0, v1)])
    path.closeSubpath()
    return path
}

func drawBackdrop(_ p: Painter, tile: CGPath) {
    p.fill(tile, from: CGPoint(x: 0, y: 100), to: CGPoint(x: 0, y: 924), [(0, color(0x2C7A80)), (1, color(0x0C2B34))])
    p.glow(center: CGPoint(x: 512, y: 330), radius: 470, [(0, color(0x96D6C4, 0.55)), (1, color(0x96D6C4, 0))])
}

func drawBoard(_ p: Painter, squares: Int) {
    let frame = boardQuad(-0.12, -0.12, 1.12, 1.3)
    p.fill(frame, color(0x4A2413))
    p.fill(boardQuad(-0.025, -0.025, 1.025, 1.025), color(0xE0B565))
    let side = 1 / CGFloat(squares)
    for row in 0..<squares {
        for column in 0..<squares {
            let u = CGFloat(column) * side, v = CGFloat(row) * side
            let isLight = (row + column) % 2 == 1
            p.fill(boardQuad(u, v, u + side, v + side), color(isLight ? 0xD9A468 : 0x6E3A20))
        }
    }
    // Arkaya doğru kararan ışık
    p.fill(frame, from: CGPoint(x: 0, y: boardPoint(0, -0.12).y), to: CGPoint(x: 0, y: 924),
           [(0, color(0x180C08, 0.55)), (0.6, color(0x180C08, 0))])
    // Taşın zemine düşen gölgesi
    p.ctx.saveGState()
    p.ctx.translateBy(x: 0, y: 842 * 0.72)
    p.ctx.scaleBy(x: 1, y: 0.28)
    p.glow(center: CGPoint(x: 540, y: 842), radius: 300, [(0, color(0x140600, 0.6)), (1, color(0x140600, 0))])
    p.ctx.restoreGState()
}

func drawKnight(_ p: Painter, detailed: Bool) {
    let head = path(Shape.head), base = path(Shape.base)
    let ink: UInt32 = 0x4A2412
    p.ctx.saveGState()
    p.ctx.translateBy(x: -8, y: -20)
    if !detailed {
        p.ctx.translateBy(x: 520, y: 842)
        p.ctx.scaleBy(x: 1.1, y: 1.1)
        p.ctx.translateBy(x: -520, y: -842)
    }
    let silhouette = CGMutablePath()
    silhouette.addPath(head)
    silhouette.addPath(base)
    p.shadowed(color(0x190800, 0.55), blur: 36, drop: 14) { p.fill(silhouette, color(0xE9D6B4)) }

    p.fill(head, from: CGPoint(x: 300, y: 200), to: CGPoint(x: 720, y: 720),
           [(0, color(0xFFF8E8)), (0.55, color(0xF3E2C2)), (1, color(0xD2AE7C))])
    p.fill(path(Shape.mane), from: CGPoint(x: 520, y: 260), to: CGPoint(x: 720, y: 700),
           [(0, color(0xE2C08C)), (1, color(0xA87643))])
    p.fill(base, from: CGPoint(x: 336, y: 0), to: CGPoint(x: 742, y: 0),
           [(0, color(0xFFF6E2)), (0.5, color(0xF0DCB8)), (1, color(0xB98A55))])
    p.fill(path(Shape.eye), color(ink))
    p.ctx.setLineCap(.round)
    p.ctx.setLineJoin(.round)
    if detailed {
        p.fill(path(Shape.ear), color(0xA0683A, 0.45))
        p.fill(CGPath(ellipseIn: CGRect(x: 435, y: 359, width: 10, height: 10), transform: nil), color(0xFFF8E8))
        p.fill(path(Shape.nostril), color(ink))
        p.stroke(path(Shape.mouth), color(ink, 0.7), width: 7)
        p.stroke(path(Shape.grooves), color(0x5A3016, 0.5), width: 7)
        p.stroke(path(Shape.cheek), color(0x784824, 0.3), width: 8)
    }
    p.stroke(path(Shape.baseLines), color(ink, 0.4), width: 6)
    p.ctx.restoreGState()
}

/// 32 piksel ve altında ayrıntı azaltılır, at büyütülür.
func drawIcon(pixels: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: scale, y: -scale)
    let p = Painter(ctx: ctx, scale: scale)
    let detailed = pixels > 32
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 186, cornerHeight: 186, transform: nil)

    p.shadowed(color(0x000000, 0.35), blur: 28, drop: 12) { p.fill(tile, color(0x3A1F12)) }
    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()
    drawBackdrop(p, tile: tile)
    drawBoard(p, squares: detailed ? 5 : 3)
    ctx.restoreGState()

    drawKnight(p, detailed: detailed)

    // Üstten ışık alan ince kenar
    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()
    let rim = tile.copy(strokingWithWidth: 10, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
    p.fill(rim, from: CGPoint(x: 0, y: 100), to: CGPoint(x: 0, y: 924),
           [(0, color(0xFFE1B4, 0.7)), (0.5, color(0xFFE1B4, 0.12)), (1, color(0x000000, 0.3))])
    ctx.restoreGState()
    return ctx.makeImage()!
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("HATA: \(message)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else { fail("Kullanım: swift make-icon.swift <çıktı.icns>") }
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let work = FileManager.default.temporaryDirectory.appendingPathComponent("ChessTab-\(UUID().uuidString)")
let iconset = work.appendingPathComponent("AppIcon.iconset")

do {
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: work) }
    for points in [16, 32, 128, 256, 512] {
        for factor in [1, 2] {
            let bitmap = NSBitmapImageRep(cgImage: drawIcon(pixels: points * factor))
            guard let png = bitmap.representation(using: .png, properties: [:]) else { fail("PNG oluşturulamadı.") }
            let suffix = factor == 2 ? "@2x" : ""
            try png.write(to: iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
        }
    }
    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
    try iconutil.run()
    iconutil.waitUntilExit()
    if iconutil.terminationStatus != 0 { fail("iconutil simgeyi paketleyemedi.") }
} catch {
    fail(error.localizedDescription)
}
