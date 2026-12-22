import SwiftUI

extension Path {
    /// Mutlak M, L, C, Q, Z komutlarından oluşan SVG yol verisini çözer.
    /// Komut harfi yinelenmeden art arda gelen koordinatlar da geçerlidir; bozuk veri görüldüğü yerde kesilir.
    init(svg: String) {
        self.init()
        var command: Character = "Z"
        var number = ""
        var values: [CGFloat] = []

        func point(_ i: Int) -> CGPoint { CGPoint(x: values[i], y: values[i + 1]) }

        func flushNumber() {
            if let value = Double(number) { values.append(CGFloat(value)) }
            number = ""
            switch (command, values.count) {
            case ("M", 2):
                move(to: point(0))
                command = "L"
            case ("L", 2):
                addLine(to: point(0))
            case ("Q", 4):
                addQuadCurve(to: point(2), control: point(0))
            case ("C", 6):
                addCurve(to: point(4), control1: point(0), control2: point(2))
            default:
                return
            }
            values.removeAll(keepingCapacity: true)
        }

        for ch in svg {
            switch ch {
            case "M", "L", "C", "Q", "Z":
                flushNumber()
                values.removeAll(keepingCapacity: true)
                command = ch
                if ch == "Z", !isEmpty { closeSubpath() }
            case "0"..."9", ".":
                number.append(ch)
            case "-":
                flushNumber()
                number = "-"
            case " ", ",", "\n", "\t":
                flushNumber()
            default:
                assertionFailure("Desteklenmeyen yol komutu: \(ch)")
                return
            }
        }
        flushNumber()
    }
}
