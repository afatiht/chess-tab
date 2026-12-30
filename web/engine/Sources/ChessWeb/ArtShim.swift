import ChessCore

// `Art` klasöründekiler Mac uygulamasının dosyalarıdır (sembolik bağ): taşlar, renkler, doku ve sesler tek yerde durur.
// Burada, onların SwiftUI'den kullandığı birkaç tür SVG karşılığıyla yer alır.

typealias CGFloat = Double

struct Color {
    enum Space { case sRGB }
    let css: String

    init(_ space: Space, red: Double, green: Double, blue: Double, opacity: Double) {
        func byte(_ v: Double) -> Int { Int((v * 255).rounded()) }
        css = "rgb(\(byte(red)) \(byte(green)) \(byte(blue)) / \(opacity))"
    }
}

struct Gradient {
    struct Stop {
        let color: Color
        let location: Double
    }
    let stops: [Stop]
}

/// Bir taşın SVG'ye çevrilmeye hazır hali
struct PieceShape {
    enum Tone { case shade, gleam, ink, accent, carve, eye, pupil }
    enum Source {
        case part(String)
        case fill(Tone, String)
        case line(Tone, CGFloat, String)
    }
    let layers: [Source]
    init(_ layers: [Source]) { self.layers = layers }

    /// Gölge → ışık çizgisi → dış çizgi → katmanlar; `PieceArtist.draw` ile aynı sıra.
    func svg(_ palette: PiecePalette, id: String) -> String {
        var parts: [String] = []
        for case .part(let path) in layers { parts.append(path) }
        let silhouette = parts.joined(separator: " ")
        var defs = "<radialGradient id=\"\(id)g\" gradientUnits=\"userSpaceOnUse\" cx=\"0\" cy=\"0\" r=\"34\">"
            + "<stop offset=\"0\" stop-opacity=\".42\"/><stop offset=\".55\" stop-opacity=\".26\"/><stop offset=\"1\" stop-opacity=\"0\"/></radialGradient>"
        var body = "<circle r=\"34\" transform=\"translate(52 90.5) scale(1 .22)\" fill=\"url(#\(id)g)\"/>"
        if let halo = palette.halo {
            body += "<path d=\"\(silhouette)\" fill=\"none\" stroke=\"\(halo.css)\" stroke-width=\"\(palette.outlineWidth + 2.6)\"/>"
        }
        body += "<path d=\"\(silhouette)\" fill=\"none\" stroke=\"\(palette.outline.css)\" stroke-width=\"\(palette.outlineWidth)\"/>"
        let stops = palette.gradient.stops.map { "<stop offset=\"\($0.location)\" stop-color=\"\($0.color.css)\"/>" }.joined()
        for (index, layer) in layers.enumerated() {
            switch layer {
            case .part(let path):
                let box = Self.bounds(path)
                let rise = (box.maxX - box.minX) * palette.tilt, middle = (box.minY + box.maxY) / 2
                defs += "<linearGradient id=\"\(id)\(index)\" gradientUnits=\"userSpaceOnUse\" x1=\"\(box.minX)\" y1=\"\(middle - rise)\" x2=\"\(box.maxX)\" y2=\"\(middle + rise)\">\(stops)</linearGradient>"
                body += "<path d=\"\(path)\" fill=\"url(#\(id)\(index))\" stroke=\"\(palette.seam.css)\" stroke-width=\"1\"/>"
            case .fill(let tone, let path):
                body += "<path d=\"\(path)\" fill=\"\(palette.color(tone).css)\"/>"
            case .line(let tone, let width, let path):
                body += "<path d=\"\(path)\" fill=\"none\" stroke=\"\(palette.color(tone).css)\" stroke-width=\"\(width)\"/>"
            }
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 100 100\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><defs>\(defs)</defs>\(body)</svg>"
    }

    /// Eğrilerin gerçek sınırları (denetim noktalarınınki değil); geçiş buna göre yerleşir.
    static func bounds(_ path: String) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        var box = (minX: Double.infinity, minY: Double.infinity, maxX: -Double.infinity, maxY: -Double.infinity)
        func add(_ x: Double, _ y: Double) {
            box = (min(box.minX, x), min(box.minY, y), max(box.maxX, x), max(box.maxY, y))
        }
        var command: Character = "Z", values: [Double] = [], number = "", last = (0.0, 0.0)
        func flush() {
            if let value = Double(number) { values.append(value) }
            number = ""
            switch (command, values.count) {
            case ("M", 2), ("L", 2):
                last = (values[0], values[1])
                add(last.0, last.1)
                if command == "M" { command = "L" }
            case ("Q", 4), ("C", 6):
                let from = last, v = values
                for step in 1...24 {
                    let t = Double(step) / 24, u = 1 - t
                    if command == "Q" {
                        add(u * u * from.0 + 2 * u * t * v[0] + t * t * v[2], u * u * from.1 + 2 * u * t * v[1] + t * t * v[3])
                    } else {
                        let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                        add(a * from.0 + b * v[0] + c * v[2] + d * v[4], a * from.1 + b * v[1] + c * v[3] + d * v[5])
                    }
                }
                last = (v[v.count - 2], v[v.count - 1])
            default: return
            }
            values = []
        }
        for ch in path {
            switch ch {
            case "M", "L", "C", "Q", "Z": flush(); values = []; command = ch
            case " ", ",": flush()
            case "-": flush(); number = "-"
            default: number.append(ch)
            }
        }
        flush()
        return box
    }
}

enum PieceSets {
    static let all: [(id: String, name: String, shapes: [PieceKind: PieceShape])] = [
        ("klasik", "Klasik", KlasikPieces.set), ("selcuklu", "Selçuklu", SelcukluPieces.set),
    ]
}
