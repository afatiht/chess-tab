#if os(WASI)
import WASILibc
#else
import Dispatch
import Foundation
#endif

/// 0...1 aralığında sRGB renk; doku matematiği bununla yapılır.
struct RGB: Sendable {
    var r: Float, g: Float, b: Float

    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }

    /// "RRGGBB" ya da "#RRGGBB"; geçersizse siyah.
    init(hex: String) {
        let v = UInt32(hex.hasPrefix("#") ? String(hex.dropFirst()) : hex, radix: 16) ?? 0
        self.init(Float((v >> 16) & 255) / 255, Float((v >> 8) & 255) / 255, Float(v & 255) / 255)
    }

    @inline(__always) func mixed(_ o: RGB, _ t: Float) -> RGB {
        RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t)
    }
    @inline(__always) func scaled(_ k: Float) -> RGB { RGB(r * k, g * k, b * k) }
}

/// Tahta malzemeleri. Dokular yalnızca kare koordinatından hesaplanır: aynı boyutta hep aynı piksel.
enum SurfaceMaterial: String, Sendable {
    case walnut, tile, leather, marble, paper
}

/// Kareleri RGBA (8 bit, opak) piksellere boyar. Arayüzden bağımsızdır.
struct SurfaceTexture: Sendable {
    let material: SurfaceMaterial
    let light: RGB
    let dark: RGB

    /// `side`: kenar uzunluğu (piksel). Sonuç side*side*4 bayt.
    func pixels(side: Int) -> [UInt8] {
        // Küçük önizlemelerde ince doku titreşmesin diye üst örnekleme yapılır.
        let samples = side < 200 ? 3 : (side < 480 ? 2 : 1)
        let step = 8 / Float(side), sub = step / Float(samples)
        let weight = 1 / Float(samples * samples)
        var out = [UInt8](repeating: 255, count: side * side * 4)
        out.withUnsafeMutableBufferPointer { buffer in
            let target = PixelTarget(base: buffer.baseAddress!)
            forEachRow(side) { y in
                for x in 0..<side {
                    var c = RGB(0, 0, 0)
                    for j in 0..<samples {
                        for i in 0..<samples {
                            let s = color(Float(x) * step + (Float(i) + 0.5) * sub,
                                          Float(y) * step + (Float(j) + 0.5) * sub, pixel: sub)
                            c.r += s.r; c.g += s.g; c.b += s.b
                        }
                    }
                    let p = target.base + (y * side + x) * 4
                    p[0] = byte(c.r * weight); p[1] = byte(c.g * weight); p[2] = byte(c.b * weight)
                }
            }
        }
        return out
    }

    /// u, v: sol üstten kare biriminde konum (0..<8). `pixel`: bir örneğin kare birimindeki eni.
    private func color(_ u: Float, _ v: Float, pixel: Float) -> RGB {
        let col = min(7, Int(u)), row = min(7, Int(v))
        let s = Cell(x: u - Float(col) - 0.5, y: v - Float(row) - 0.5, u: u, v: v,
                     isLight: (col + row) % 2 == 0, seed: Int32(row * 8 + col), pixel: pixel)
        var c: RGB
        switch material {
        case .walnut: c = walnut(s)
        case .tile: c = tile(s)
        case .leather: c = leather(s)
        case .marble: c = marble(s)
        case .paper: c = paper(s)
        }
        // Sol üstten düşen çok hafif ortak ışık
        c = c.scaled(1.025 - 0.05 * (u + v) / 16)
        return c
    }

    // MARK: Ceviz ve akçaağaç kakma

    private func walnut(_ s: Cell) -> RGB {
        let k = s.random(1), k2 = s.random(2)
        // Açık parçaların damarı yatay, koyularınki dikey; her parça tomruğun başka yerinden.
        let a = (k - 0.5) * 0.22, cs = cos(a), sn = sin(a)
        let px = s.x * cs - s.y * sn, py = s.x * sn + s.y * cs
        let along = (s.isLight ? px : py) + k * 37, across = (s.isLight ? py : px) + k2 * 23
        let warp = noise(along * 0.62, across * 1.3, 11) * 0.42 + noise(along * 1.7, across * 2.6, 12) * 0.05
        let ring = (across + warp) * (s.isLight ? 5 : 6)
        let phase = ring - ring.rounded(.down)
        // Yıllık halka: yavaş koyulur, birden açılır
        let grain = phase * phase * (1 - smooth(0.86, 1, phase))
        let fibre = noise(along * 3.2, across * 46, 13)
        let pores = smooth(0.24, 0.55, noise(along * 5, across * 34, 14))
        let figure = noise(along * 0.8, across * 1.1, 15)
        let base = s.isLight ? light : dark
        let deep = s.isLight ? RGB(hex: "B98A52") : RGB(hex: "5A3520")
        let strength: Float = s.isLight ? 0.34 : 0.42
        var c = base.mixed(deep, grain * strength + pores * (s.isLight ? 0.10 : 0.26))
        c = c.scaled(1 + fibre * 0.075 + figure * 0.09 + (k - 0.5) * 0.09)
        return inlaid(c, s, seam: RGB(hex: "2C180D"), width: 0.010, amount: 0.75)
    }

    // MARK: İznik çinisi

    private func tile(_ s: Cell) -> RGB {
        let edge = s.edge
        let glaze = noise(s.u * 1.7, s.v * 1.7, 21) + 0.5 * noise(s.u * 4.1, s.v * 4.1, 22)
        var c: RGB
        if s.isLight {
            c = light.mixed(RGB(hex: "BFD3E2"), clamp(0.08 + glaze * 0.13 + (1 - smooth(0, 0.14, edge)) * 0.32))
            // Kare içine çekilmiş ince kobalt kontur
            c = c.mixed(dark, s.line(edge - 0.065, 0.007) * 0.42)
        } else {
            c = dark.mixed(RGB(hex: "23498C"), clamp(0.10 + glaze * 0.28 + (1 - smooth(0, 0.16, edge)) * 0.45))
            c = c.mixed(RGB(hex: "E6F0F6"), ornament(s) * 0.31)
        }
        // Sır yüzeyindeki kabarık kenar: üst-sol parlar, alt-sağ gölgelenir
        let bevel = (1 - smooth(0.012, 0.045, edge))
        let lit: Float = (-s.x - s.y) > 0 ? 1 : -1
        c = c.scaled(1 + bevel * lit * 0.055)
        return inlaid(c, s, seam: RGB(hex: "DDE3E2"), width: 0.012, amount: 0.9)
    }

    /// Koyu çinide sekiz kollu yıldız çerçevesi ve köşelerde lale.
    private func ornament(_ s: Cell) -> Float {
        let ax = abs(s.x), ay = abs(s.y)
        let star = min(max(ax, ay), (ax + ay) * 0.70711)
        var m = s.line(star - 0.285, 0.0085)
        m = max(m, s.line(star - 0.255, 0.004) * 0.6)
        // Köşegen eksende: t köşeden merkeze, q yanlara
        let cx = 0.5 - ax, cy = 0.5 - ay
        let t = (cx + cy) * 0.70711, q = abs(cx - cy) * 0.70711
        let bud = q - petal(t, from: 0.085, to: 0.235, width: 0.030)
        let bend = q - 0.022 - (t - 0.075) * 0.42
        let side = abs(bend) - petal(t, from: 0.075, to: 0.215, width: 0.019)
        m = max(m, s.fill(bud))
        m = max(m, s.fill(side) * 0.8 * smooth(-0.002, 0.006, bud))
        return m
    }

    private func petal(_ t: Float, from a: Float, to b: Float, width: Float) -> Float {
        let k = (t - a) / (b - a)
        return k > 0 && k < 1 ? width * sin(.pi * k.squareRoot()) : -0.02
    }

    // MARK: Gece Kahvesi: deri ve pirinç

    private func leather(_ s: Cell) -> RGB {
        let bend = noise(s.u * 5, s.v * 5, 36) * 0.5
        let (near, second) = cells(s.u * 17 + bend, s.v * 17 - bend, 31)
        let crease = 1 - smooth(0.02, 0.26, second - near)
        let dome = 1 - near
        let worn = noise(s.u * 0.9, s.v * 0.9, 32) + 0.5 * noise(s.u * 2.6, s.v * 2.6, 33)
        let grit = noise(s.u * 52, s.v * 52, 34)
        let base = s.isLight ? light : dark
        var c = base.scaled(1 + dome * 0.045 - crease * (s.isLight ? 0.065 : 0.11) + worn * 0.10 + grit * 0.03 + (s.random(3) - 0.5) * 0.04)
        // Kenara doğru koyulan boya
        c = c.scaled(1 - (1 - smooth(0.0, 0.17, s.edge)) * 0.16)
        // Pirinç kakma şerit ve kesişimlerde küçük baklava
        let brush = noise((s.u + s.v) * 3, (s.u - s.v) * 26, 35)
        let brass = RGB(hex: "B8934F").scaled(1 + brush * 0.22)
        let corner = (0.5 - abs(s.x)) + (0.5 - abs(s.y)) - 0.062
        let inlay = max(s.fill(s.edge - 0.011), s.fill(corner))
        let shadow = max(1 - smooth(0.011, 0.034, s.edge), 1 - smooth(0, 0.035, corner))
        return c.scaled(1 - shadow * 0.30).mixed(brass, inlay * 0.92)
    }

    // MARK: Mermer

    private func marble(_ s: Cell) -> RGB {
        // Her kare başka bir levhadan kesilmiş gibi: kaydırılmış ve döndürülmüş alan
        let a = 0.5 + (s.random(4) - 0.5) * 0.9 + (s.random(7) > 0.5 ? 3.1416 : 0), cs = cos(a), sn = sin(a)
        let x = s.x * cs - s.y * sn + s.random(5) * 90, y = s.x * sn + s.y * cs + s.random(6) * 90
        let wx = noise(x * 1.3, y * 1.3, 41) + 0.5 * noise(x * 3, y * 3, 42)
        let wy = noise(x * 1.3, y * 1.3, 43) + 0.5 * noise(x * 3, y * 3, 44)
        let main = vein(noise(x * 0.55 + wx * 0.45, y * 2.1 + wy * 0.6, 45), 0.055)
        let fine = vein(noise(x * 1.2 + wx * 0.8, y * 4.2 + wy * 1.0, 46), 0.045)
        let cloud = noise(x * 1.1 + wx * 0.7, y * 1.1 + wy * 0.7, 47)
        // Damarlar kesintisiz değil, yer yer kaybolur
        let fade = smooth(-0.35, 0.35, noise(x * 1.6, y * 1.6, 48))
        var c: RGB
        if s.isLight {
            c = light.mixed(RGB(hex: "C9CCCB"), clamp(0.18 + cloud * 0.60))
            c = c.mixed(RGB(hex: "7F8685"), main * (0.12 + 0.30 * fade) + fine * 0.13 * fade)
        } else {
            c = dark.mixed(RGB(hex: "3C5A4D"), clamp(0.16 + cloud * 0.65))
            c = c.mixed(RGB(hex: "D5E0D6"), main * (0.10 + 0.28 * fade) + fine * 0.13 * fade)
        }
        let bevel = 1 - smooth(0.006, 0.028, s.edge)
        c = c.scaled(1 + bevel * ((-s.x - s.y) > 0 ? 0.05 : -0.06))
        return inlaid(c, s, seam: RGB(hex: "4A5550"), width: 0.007, amount: 0.55)
    }

    private func vein(_ n: Float, _ width: Float) -> Float {
        let k = clamp(1 - abs(n) / width)
        return k * k * (3 - 2 * k)
    }

    // MARK: Ebru kâğıdı

    private func paper(_ s: Cell) -> RGB {
        // Desen bütün tahtada kesintisiz akar; kareler aynı kâğıdın iki boyası.
        let x = s.u * 0.46, y = s.v * 0.46
        let ax = noise(x * 0.9, y * 0.9, 51), ay = noise(x * 0.9, y * 0.9, 52)
        let bx = noise(x * 1.3 + ax * 2.2, y * 1.3 + ay * 2.2, 53)
        let by = noise(x * 1.3 + ay * 2.2 + 7, y * 1.3 + ax * 2.2 + 3, 54)
        let field = noise(x * 0.8 + bx * 1.7, y * 0.8 + by * 1.7, 55) * 5.2 + bx * 1.2
        let index = field.rounded(.down), f = field - index
        // Boya halkaları: düz ton + birbirine değdiği yerde ince kontur
        let tone = hash(Int32(index), 0, 56)
        let border = min(f, 1 - f)
        let ink = 1 - smooth(0.010, 0.060, border)
        let fibre = noise(s.u * 30, s.v * 30, 57) + 0.6 * noise(s.u * 7, s.v * 60, 58)
        var c: RGB
        if s.isLight {
            c = light.mixed(RGB(hex: "DDB98F"), tone * 0.36).mixed(RGB(hex: "7D8CA3"), tone > 0.72 ? 0.11 : 0)
            c = c.mixed(RGB(hex: "A8685C"), ink * 0.20)
        } else {
            c = dark.mixed(RGB(hex: "7C3340"), tone * 0.42).mixed(RGB(hex: "4C5E7E"), tone > 0.72 ? 0.20 : 0)
            c = c.mixed(RGB(hex: "F0D5B4"), ink * 0.24)
        }
        c = c.scaled(1 + fibre * 0.028)
        return inlaid(c, s, seam: RGB(hex: "5B2A30"), width: 0.005, amount: 0.45)
    }

    /// Kareler arasındaki ek yeri.
    @inline(__always)
    private func inlaid(_ c: RGB, _ s: Cell, seam: RGB, width: Float, amount: Float) -> RGB {
        c.mixed(seam, s.fill(s.edge - width) * amount)
    }
}

/// Satırları çekirdeklere böler; WebAssembly tek çekirdektir.
private func forEachRow(_ count: Int, _ body: @Sendable (Int) -> Void) {
    #if os(WASI)
    for row in 0..<count { body(row) }
    #else
    DispatchQueue.concurrentPerform(iterations: count, execute: body)
    #endif
}

/// Örneklenen noktanın karesi; x, y merkezden -0.5...0.5.
private struct Cell {
    let x, y, u, v: Float
    let isLight: Bool
    let seed: Int32
    let pixel: Float

    var edge: Float { 0.5 - max(abs(x), abs(y)) }
    @inline(__always) func random(_ salt: Int32) -> Float { hash(seed, salt, 77) }
    /// İşaretli uzaklıktan kenarı yumuşatılmış dolgu / çizgi
    @inline(__always) func fill(_ d: Float) -> Float { clamp(0.5 - d / pixel) }
    @inline(__always) func line(_ d: Float, _ halfWidth: Float) -> Float { fill(abs(d) - halfWidth) }
}

/// Satırlar ayrık olduğundan iş parçacıkları aynı belleği güvenle paylaşır.
private struct PixelTarget: @unchecked Sendable { let base: UnsafeMutablePointer<UInt8> }

// MARK: Gürültü

@inline(__always) private func clamp(_ x: Float) -> Float { min(1, max(0, x)) }
@inline(__always) private func byte(_ x: Float) -> UInt8 { UInt8(clamp(x) * 255 + 0.5) }
@inline(__always) private func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}

@inline(__always) private func scramble(_ x: Int32, _ y: Int32, _ seed: Int32) -> UInt32 {
    var h = UInt32(bitPattern: x) &* 0x9E37_79B1 ^ UInt32(bitPattern: y) &* 0x85EB_CA77 ^ UInt32(bitPattern: seed) &* 0xC2B2_AE3D
    h = (h ^ (h >> 15)) &* 0x2C1B_3C6D
    h = (h ^ (h >> 12)) &* 0x297A_2D39
    return h ^ (h >> 15)
}
/// 0...1
@inline(__always) private func hash(_ x: Int32, _ y: Int32, _ seed: Int32) -> Float {
    Float(scramble(x, y, seed) >> 8) / 16_777_216
}

@inline(__always) private func slope(_ x: Int32, _ y: Int32, _ seed: Int32, _ dx: Float, _ dy: Float) -> Float {
    let h = scramble(x, y, seed)
    let a = h & 1 == 0 ? dx : -dx, b = h & 2 == 0 ? dy : -dy
    // Sekiz yön: köşegenler ve bir ekseni baskın olanlar
    return h & 4 == 0 ? a + b * 0.4142 : a * 0.4142 + b
}

/// Gradyan gürültüsü, yaklaşık -0.7...0.7
private func noise(_ x: Float, _ y: Float, _ seed: Int32) -> Float {
    let fx = x.rounded(.down), fy = y.rounded(.down)
    let ix = Int32(fx), iy = Int32(fy), dx = x - fx, dy = y - fy
    let u = dx * dx * dx * (dx * (dx * 6 - 15) + 10), v = dy * dy * dy * (dy * (dy * 6 - 15) + 10)
    let a = slope(ix, iy, seed, dx, dy), b = slope(ix &+ 1, iy, seed, dx - 1, dy)
    let c = slope(ix, iy &+ 1, seed, dx, dy - 1), d = slope(ix &+ 1, iy &+ 1, seed, dx - 1, dy - 1)
    let top = a + (b - a) * u, bottom = c + (d - c) * u
    return top + (bottom - top) * v
}

/// Hücresel gürültü: en yakın iki tohuma uzaklık (deri taneleri).
private func cells(_ x: Float, _ y: Float, _ seed: Int32) -> (Float, Float) {
    let ix = Int32(x.rounded(.down)), iy = Int32(y.rounded(.down))
    var near: Float = 9, second: Float = 9
    for j in Int32(-1)...1 {
        for i in Int32(-1)...1 {
            let cx = ix &+ i, cy = iy &+ j
            let dx = Float(cx) + hash(cx, cy, seed) - x, dy = Float(cy) + hash(cx, cy, seed &+ 500) - y
            let d = dx * dx + dy * dy
            if d < near { second = near; near = d } else if d < second { second = d }
        }
    }
    return (near.squareRoot(), second.squareRoot())
}
