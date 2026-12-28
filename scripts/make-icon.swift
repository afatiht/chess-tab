// ChessTab simgesini çizer ve .icns üretir.
// Kullanım: swift scripts/make-icon.swift <çıktı.icns>
// Bütün ölçüler sol üst köşesi (0,0) olan 1024×1024'lük tuvale göredir.
//
// Simge "renk değiştiren at"tır: ceviz ve akçaağaçtan dört karelik tahtaya kakılmış at, bastığı karenin
// karşı rengini alır. Satrançta at da her hamlede kare rengi değiştirir.
import AppKit

enum Shape {
    // Baş sola bakacak biçimde çizilmiştir; `placement` onu sağa çevirip tahtaya oturtur.
    static let head = "M 402 706 C 398 630 470 588 494 500 C 462 522 436 520 414 536 C 396 562 356 574 330 552 C 304 536 294 506 308 480 C 332 436 362 400 376 352 C 384 318 404 292 432 276 C 428 246 434 218 450 194 C 478 206 500 228 512 258 C 634 274 716 384 714 524 C 713 596 690 652 676 706 L 682 750 L 396 750 Z"
    static let mane = "M 512 258 C 634 274 716 384 714 524 C 713 596 690 652 676 706 L 682 750 L 606 750 L 604 706 C 626 664 640 622 644 582 C 628 586 612 584 600 576 C 620 556 630 530 632 502 C 616 508 600 506 588 498 C 606 478 612 452 610 426 C 594 434 578 432 566 424 C 580 402 582 378 574 356 C 560 362 546 360 536 352 C 540 318 530 286 512 258 Z"
    /// Yele tutamlarını ayıran oyuklar: iç uçtan dış kenara
    static let grooves = "M 536 352 C 556 338 566 312 560 268 M 566 424 C 604 404 626 364 622 300 M 588 498 C 640 478 676 430 680 372 M 600 576 C 658 556 700 512 712 452"
    /// Birer atlayarak ikinci tonda kakılan tutamlar; dışa taşan kısımlarını yele kırpar
    static let locks = "M 536 352 C 556 338 566 312 560 268 L 549 189 L 617 220 L 622 300 C 626 364 604 404 566 424 Z M 588 498 C 640 478 676 430 680 372 L 686 292 L 728 374 L 712 452 C 700 512 658 556 600 576 Z"
    static let cheek = "M 494 500 C 516 478 526 446 516 414"
    static let brow = "M 404 352 C 420 338 444 336 462 346"
    static let ear = "M 452 218 C 442 238 438 256 440 274 C 452 272 464 274 474 278 C 474 256 466 234 452 218 Z"
    static let eye = "M 408 372 C 420 356 442 352 458 364 C 450 382 426 388 408 372 Z"
    static let nostril = "M 330 508 C 334 496 346 492 354 498 C 352 510 342 516 330 508 Z"
    static let mouth = "M 330 552 C 352 540 366 536 392 528"

    /// Özgün çizimde x=539 tahtanın dikey derzine, kulağın ucu (y=194) üst kenarın altına gelir.
    /// Baş bütünüyle üst yarıda kalır: yatay derz çenenin hemen altından geçer, ağzı kesmez.
    static let placement = CGAffineTransform(translationX: 512, y: 140)
        .scaledBy(x: -1.09, y: 0.96)
        .translatedBy(x: -539, y: -194)

    // Tornadan çıkmış kaide: dikey derz tam ortasından geçer.
    static let collar = "M 359 664 L 665 664 C 672 664 678 670 678 677 C 678 684 672 690 665 690 L 359 690 C 352 690 346 684 346 677 C 346 670 352 664 359 664 Z"
    static let stem = "M 376 690 C 376 730 350 758 320 782 L 704 782 C 674 758 648 730 648 690 Z"
    static let bead = "M 321 778 L 703 778 C 710 778 716 784 716 791 C 716 798 710 804 703 804 L 321 804 C 314 804 308 798 308 791 C 308 784 314 778 321 778 Z"
    static let plinth = "M 308 802 L 716 802 C 727 802 734 810 734 820 L 734 844 C 734 857 725 866 712 866 L 312 866 C 299 866 290 857 290 844 L 290 820 C 290 810 297 802 308 802 Z"
}

/// Yalnızca mutlak M, L, C ve Z komutlarını okur.
func path(_ data: String, _ transform: CGAffineTransform = .identity) -> CGPath {
    let path = CGMutablePath()
    let tokens = data.split(separator: " ").map(String.init)
    var i = 0
    func point() -> CGPoint {
        defer { i += 2 }
        return CGPoint(x: Double(tokens[i])!, y: Double(tokens[i + 1])!).applying(transform)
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

func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    let parts: [CGFloat] = [
        CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, CGFloat(alpha),
    ]
    return CGColor(colorSpace: space, components: parts)!
}

typealias Stops = [(CGFloat, CGColor)]

func gradient(_ stops: Stops) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
}

enum Tone {
    /// Parçaların arasındaki derz, açık ağaca kakılan abanoz ayrıntılar
    static let ink: UInt32 = 0x27130A
    /// Karonun kenar bandı
    static let band: UInt32 = 0x2A160C
    /// Pirinç tel
    static let brass: Stops = [(0, color(0xFBE7A8)), (0.35, color(0xD9A94E)), (0.6, color(0xF3D588)), (1, color(0xA87830))]
    static let brassFrom = CGPoint(x: 140, y: 140), brassTo = CGPoint(x: 884, y: 884)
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

    func stroke(_ path: CGPath, _ color: CGColor, width: Double) {
        ctx.setStrokeColor(color)
        ctx.setLineWidth(CGFloat(width))
        ctx.addPath(path)
        ctx.strokePath()
    }

    /// `body` içindeki çizim `path`'in dışına taşmaz; iç içe çağrılar kesişimi alır.
    func clipped(to path: CGPath, _ body: () -> Void) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        body()
        ctx.restoreGState()
    }

    func fill(_ path: CGPath, from: CGPoint, to: CGPoint, _ stops: Stops) {
        clipped(to: path) {
            ctx.drawLinearGradient(gradient(stops), start: from, end: to,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    /// Son renk yarıçapın dışında da sürer.
    func fill(_ path: CGPath, center: CGPoint, radius: CGFloat, _ stops: Stops) {
        clipped(to: path) {
            ctx.drawRadialGradient(gradient(stops), startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: radius, options: [.drawsAfterEndLocation])
        }
    }

    /// Geçişli renkle çizgi: çizginin kapladığı alan yola çevrilip doldurulur.
    func stroke(_ path: CGPath, width: CGFloat, from: CGPoint, to: CGPoint, _ stops: Stops) {
        let outline = path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10)
        fill(outline, from: from, to: to, stops)
    }

    /// Gölge ölçüleri dönüşümden etkilenmez; piksele elle çevrilir.
    func shadowed(_ color: CGColor, blur: CGFloat, drop: CGFloat, _ body: () -> Void) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: color)
        body()
        ctx.restoreGState()
    }
}

/// Damarlar her derlemede aynı çıksın diye tohumlu sayı üreteci.
struct Random {
    var state: UInt32

    mutating func next(_ range: ClosedRange<Double>) -> Double {
        state = state &* 1_664_525 &+ 1_013_904_223
        return range.lowerBound + (range.upperBound - range.lowerBound) * (Double(state) / 4_294_967_296)
    }
}

/// Bir ağaç türü: taban rengi ve üstüne çekilen damarlar.
struct Wood {
    /// 300 birimlik yarıçap başına damar sayısı, kalınlık ve saydamlık aralığı, renk
    typealias Grain = (count: Double, width: ClosedRange<Double>, alpha: ClosedRange<Double>, tint: UInt32)

    let base: UInt32
    /// Damarın dalga genliği
    let wave: Double
    let grains: [Grain]

    // Tahtanın kareleri
    static let maple = Wood(base: 0xEBD2A2, wave: 2.6, grains: [
        (46, 0.8...2.4, 0.10...0.30, 0xB98A52), (14, 6...22, 0.05...0.12, 0xC99C62), (20, 0.8...2.0, 0.14...0.34, 0xFFF4DC),
    ])
    static let walnut = Wood(base: 0x5C3521, wave: 3.4, grains: [
        (52, 0.9...3.2, 0.18...0.50, 0x2A140B), (12, 8...28, 0.07...0.16, 0x2A140B), (26, 0.8...2.2, 0.10...0.26, 0x9A6740),
    ])
    // Atın gövdesi: koyu karede şimşir, açık karede koyu ceviz
    static let boxwood = Wood(base: 0xF4E4C1, wave: 2.2, grains: [
        (40, 0.8...2.0, 0.08...0.22, 0xC2975C), (10, 6...20, 0.04...0.10, 0xD2A970), (18, 0.8...1.8, 0.16...0.36, 0xFFFAEA),
    ])
    static let darkWalnut = Wood(base: 0x472616, wave: 3.0, grains: [
        (48, 0.9...3.0, 0.20...0.52, 0x1D0C06), (10, 8...26, 0.08...0.16, 0x1D0C06), (22, 0.8...2.0, 0.10...0.24, 0x8A5634),
    ])
    // Yele: kiraz ve maun; araya giren tutamlar armut ve gül ağacı
    static let cherry = Wood(base: 0xC68B4C, wave: 2.4, grains: [
        (40, 0.9...2.6, 0.14...0.38, 0x7E4A1E), (16, 0.8...2.0, 0.12...0.30, 0xF0C080),
    ])
    static let mahogany = Wood(base: 0x8A4A2A, wave: 2.6, grains: [
        (40, 0.9...2.8, 0.16...0.42, 0x3E1A0C), (16, 0.8...2.0, 0.10...0.26, 0xC98454),
    ])
    static let pear = Wood(base: 0xE0AE6C, wave: 2.4, grains: [
        (40, 0.9...2.4, 0.12...0.34, 0x96602C), (16, 0.8...2.0, 0.14...0.32, 0xFBDDA6),
    ])
    static let rosewood = Wood(base: 0x632A1A, wave: 2.6, grains: [
        (40, 0.9...2.8, 0.18...0.44, 0x2E1108), (16, 0.8...2.0, 0.10...0.24, 0xB06A48),
    ])
}

/// `box`'ı ağaçla kaplar: taban rengin üstüne `angle` yönünde uzanan dalgalı damarlar.
/// Damarlar kutunun dışına taşar; sınırı çağıranın kırpması belirler.
func drawWood(_ p: Painter, _ wood: Wood, in box: CGRect, angle: Double, seed: UInt32, grained: Bool) {
    p.fill(CGPath(rect: box, transform: nil), color(wood.base))
    guard grained else { return }
    let centerX = Double(box.midX), centerY = Double(box.midY)
    let reach = Double((box.width * box.width + box.height * box.height).squareRoot()) / 2 + 12
    let alongX = cos(angle), alongY = sin(angle)
    var random = Random(state: seed)
    for grain in wood.grains {
        let count = max(3, Int((grain.count * reach / 300).rounded()))
        for _ in 0..<count {
            let offset = random.next(-reach...reach)
            let width = random.next(grain.width)
            let alpha = random.next(grain.alpha)
            let slowRate = random.next(0.004...0.011), slowPhase = random.next(0...6.2832)
            let fastRate = random.next(0.016...0.034), fastPhase = random.next(0...6.2832)
            let swing = wood.wave * random.next(0.5...1.6)
            var points: [CGPoint] = []
            var t = -reach
            while t <= reach + 1 {
                let drift = offset + swing * (2.2 * sin(slowRate * t + slowPhase) + 0.35 * sin(fastRate * t + fastPhase))
                points.append(CGPoint(x: centerX + alongX * t - alongY * drift, y: centerY + alongY * t + alongX * drift))
                t += 18
            }
            let streak = CGMutablePath()
            streak.addLines(between: points)
            p.stroke(streak, color(grain.tint, alpha), width: width)
        }
    }
}

enum Board {
    /// Kareler karonun dışına taşar, köşelerini karo yuvarlar. Satranç kuralı: sağ alt köşe açık karedir.
    static let squares: [(rect: CGRect, isLight: Bool)] = [
        (CGRect(x: 60, y: 60, width: 452, height: 452), true),
        (CGRect(x: 512, y: 60, width: 452, height: 452), false),
        (CGRect(x: 60, y: 512, width: 452, height: 452), false),
        (CGRect(x: 512, y: 512, width: 452, height: 452), true),
    ]
    static let seams = "M 512 100 L 512 924 M 100 512 L 924 512"

    /// Aynı renkteki iki kare
    static func squares(light: Bool) -> CGPath {
        let both = CGMutablePath()
        for square in squares where square.isLight == light { both.addRect(square.rect) }
        return both
    }
}

func drawBoard(_ p: Painter, detailed: Bool) {
    for (index, square) in Board.squares.enumerated() {
        let rect = CGPath(rect: square.rect, transform: nil)
        guard detailed else {
            p.fill(rect, color(square.isLight ? 0xECD4A6 : 0x55301D))
            continue
        }
        // Komşu karelerin damarı birbirine dik: açıklarınki yatay, koyularınki dikey
        p.clipped(to: rect) {
            drawWood(p, square.isLight ? .maple : .walnut, in: square.rect, angle: square.isLight ? 0.02 : 1.59,
                     seed: UInt32(18 + 7 * index), grained: true)
        }
    }
}

/// Kakma parçası. At karşı renge geçer: parça koyu karelerde `light`, açık karelerde `dark` ağaçtan kesilir.
func inlay(_ p: Painter, _ shape: CGPath, _ light: Wood, _ dark: Wood, box: CGRect, angle: Double, seed: UInt32,
           grained: Bool) {
    for (wood, onLightSquares) in [(light, false), (dark, true)] {
        p.clipped(to: Board.squares(light: onLightSquares)) {
            p.clipped(to: shape) {
                drawWood(p, wood, in: box, angle: angle, seed: onLightSquares ? seed + 50 : seed, grained: grained)
            }
        }
    }
}

/// Kakmacının kum gölgesi: parçanın kenarı içe doğru sönerek kararır.
func scorch(_ p: Painter, _ shape: CGPath, widths: [Double], alpha: Double) {
    p.clipped(to: shape) {
        for width in widths { p.stroke(shape, color(0x3A1A08, alpha), width: width) }
    }
}

func drawKnight(_ p: Painter, detailed: Bool) {
    let head = path(Shape.head, Shape.placement), mane = path(Shape.mane, Shape.placement)
    let collar = path(Shape.collar), stem = path(Shape.stem), bead = path(Shape.bead), plinth = path(Shape.plinth)
    let headBox = CGRect(x: 300, y: 110, width: 500, height: 590)
    // Başın damarı boyun boyunca yukarı akar; yele ve tutamları ondan biraz sapar
    let neck = Double.pi - 1.12

    func body(_ shape: CGPath, box: CGRect, angle: Double, seed: UInt32) {
        inlay(p, shape, .boxwood, .darkWalnut, box: box, angle: angle, seed: seed, grained: detailed)
    }
    body(stem, box: CGRect(x: 300, y: 680, width: 424, height: 110), angle: 0, seed: 201)
    body(plinth, box: CGRect(x: 280, y: 795, width: 464, height: 77), angle: 0, seed: 211)
    body(bead, box: CGRect(x: 300, y: 772, width: 424, height: 38), angle: 0, seed: 221)
    body(head, box: headBox, angle: neck, seed: 231)
    inlay(p, mane, .cherry, .mahogany, box: headBox, angle: neck - 0.55, seed: 241, grained: detailed)
    p.clipped(to: mane) {
        inlay(p, path(Shape.locks, Shape.placement), .pear, .rosewood, box: headBox, angle: neck - 0.75, seed: 261,
              grained: detailed)
    }
    if detailed {
        // Başın hacmi: yanak aydınlık, kenarlara doğru kararır
        p.fill(head, center: CGPoint(x: 640, y: 330), radius: 330,
               [(0, color(0xFFF6DE, 0.14)), (0.45, color(0x6A3A16, 0)), (1, color(0x6A3A16, 0.36))])
        scorch(p, head, widths: [34, 24, 14, 7], alpha: 0.055)
        scorch(p, mane, widths: [22, 14, 7], alpha: 0.06)
    }
    body(collar, box: CGRect(x: 340, y: 660, width: 344, height: 34), angle: 0, seed: 251)
    guard detailed else {
        p.fill(path(Shape.eye, Shape.placement), color(Tone.ink))
        return
    }

    // Kaidenin yuvarlaklığı: solda ışık, kenarlarda gölge
    let turned: Stops = [
        (0, color(0x6A3A16, 0.30)), (0.2, color(0x5A2E12, 0.07)), (0.36, color(0xFFF3D8, 0.16)),
        (0.62, color(0x5A2E12, 0.05)), (1, color(0x5A2E12, 0.46)),
    ]
    for part in [stem, plinth, bead, collar] {
        p.fill(part, from: CGPoint(x: 290, y: 0), to: CGPoint(x: 734, y: 0), turned)
    }
    scorch(p, stem, widths: [20, 12, 6], alpha: 0.05)

    // Yelenin oyukları da karşı renge geçer: açık ağaçta abanoz, koyu ağaçta pirinç tel
    let grooves = path(Shape.grooves, Shape.placement)
    p.clipped(to: mane) {
        p.clipped(to: Board.squares(light: false)) { p.stroke(grooves, color(Tone.ink), width: 3) }
        p.clipped(to: Board.squares(light: true)) {
            p.stroke(grooves, width: 3.2, from: Tone.brassFrom, to: Tone.brassTo, Tone.brass)
        }
    }
    // Yüz bütünüyle koyu karede, yani şimşirdedir: ayrıntıları abanoz
    p.stroke(path(Shape.cheek, Shape.placement), color(Tone.ink, 0.7), width: 5)
    p.stroke(path(Shape.mouth, Shape.placement), color(Tone.ink), width: 5.5)
    p.stroke(path(Shape.brow, Shape.placement), color(Tone.ink, 0.55), width: 4)
    p.fill(path(Shape.nostril, Shape.placement), color(Tone.ink))
    p.fill(path(Shape.ear, Shape.placement), color(Tone.ink, 0.5))
    p.fill(path(Shape.eye, Shape.placement), color(Tone.ink))
    // Gözdeki ışık
    p.fill(CGPath(ellipseIn: CGRect(x: 617.7, y: 297, width: 10.4, height: 10.4), transform: nil), color(0xFFF6E0))

    // Derzler: parçaların arasındaki ince koyu çizgi
    let seam = color(Tone.ink, 0.85)
    for part in [stem, plinth, bead, collar, head] { p.stroke(part, seam, width: 3.2) }
    p.stroke(mane, seam, width: 2.4)
}

/// Dört kareyi ayıran derz, koyu kenar bandı ve içindeki pirinç tel.
func drawFrame(_ p: Painter, tile: CGPath, detailed: Bool) {
    guard detailed else {
        p.stroke(path(Board.seams), color(Tone.ink, 0.45), width: 5)
        p.stroke(tile, color(Tone.band), width: 40)
        return
    }
    p.stroke(path(Board.seams), color(Tone.ink, 0.85), width: 3.2)
    // Çizginin dış yarısı karonun dışında kalır
    p.stroke(tile, color(Tone.band), width: 44)
    let wire = CGPath(roundedRect: CGRect(x: 126, y: 126, width: 772, height: 772),
                      cornerWidth: 160, cornerHeight: 160, transform: nil)
    p.stroke(wire, width: 5, from: Tone.brassFrom, to: Tone.brassTo, Tone.brass)
}

/// Cila: sol üstten vuran ışık, alta doğru sıcak gölge ve üstten ışık alan ince kenar.
func drawLacquer(_ p: Painter, tile: CGPath) {
    p.fill(tile, center: CGPoint(x: 330, y: 200), radius: 660,
           [(0, color(0xFFFFFF, 0.24)), (0.55, color(0xFFFFFF, 0.05)), (1, color(0xFFFFFF, 0))])
    p.fill(tile, from: CGPoint(x: 0, y: 420), to: CGPoint(x: 0, y: 924),
           [(0, color(0x2A1206, 0)), (1, color(0x2A1206, 0.30))])
    p.stroke(tile, width: 10, from: CGPoint(x: 0, y: 100), to: CGPoint(x: 0, y: 924),
             [(0, color(0xFFE9C4, 0.8)), (0.5, color(0xFFE9C4, 0.10)), (1, color(0x000000, 0.4))])
}

/// 32 piksel ve altında damar, ayrıntı çizgileri ve pirinç tel çizilmez; düz renkler kalır.
func drawIcon(pixels: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: scale, y: -scale)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let p = Painter(ctx: ctx, scale: scale)
    let detailed = pixels > 32
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 186, cornerHeight: 186, transform: nil)

    p.shadowed(color(0x000000, 0.38), blur: 28, drop: 12) { p.fill(tile, color(Tone.band)) }
    p.clipped(to: tile) {
        drawBoard(p, detailed: detailed)
        drawKnight(p, detailed: detailed)
        drawFrame(p, tile: tile, detailed: detailed)
        drawLacquer(p, tile: tile)
    }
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
