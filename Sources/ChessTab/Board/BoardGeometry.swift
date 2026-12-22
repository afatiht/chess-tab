import ChessCore
import Foundation

/// Kare ↔ nokta dönüşümleri. Noktalar 8×8 alanın sol üst köşesine göredir (y aşağı doğru artar).
struct BoardGeometry: Equatable {
    /// Çerçeve dahil toplam kenar
    let size: CGFloat
    /// Çerçeve kalınlığı
    let margin: CGFloat
    /// Tek karenin kenarı
    let square: CGFloat
    let bottom: PieceColor

    init(size: CGFloat, bottom: PieceColor, showsCoordinates: Bool) {
        let wanted = size * (showsCoordinates ? 0.046 : 0.026)
        self.size = size
        self.bottom = bottom
        square = max(1, ((size - 2 * wanted) / 8 * 2).rounded(.down) / 2) // yarım noktaya oturur, Retina'da keskin
        margin = (size - square * 8) / 2
    }

    var side: CGFloat { square * 8 }

    func column(of s: Square) -> Int { bottom == .white ? s.file : 7 - s.file }
    /// 0 = en üst satır
    func row(of s: Square) -> Int { bottom == .white ? 7 - s.rank : s.rank }
    func square(column: Int, row: Int) -> Square? {
        guard (0..<8).contains(column), (0..<8).contains(row) else { return nil }
        return bottom == .white ? Square(file: column, rank: 7 - row) : Square(file: 7 - column, rank: row)
    }

    func center(of s: Square) -> CGPoint {
        CGPoint(x: (CGFloat(column(of: s)) + 0.5) * square, y: (CGFloat(row(of: s)) + 0.5) * square)
    }
    func square(at p: CGPoint) -> Square? {
        square(column: Int((p.x / square).rounded(.down)), row: Int((p.y / square).rounded(.down)))
    }
    /// Ekrandaki yöne göre komşu kare; kenarda aynı kare.
    func neighbor(of s: Square, dx: Int, dy: Int) -> Square {
        square(column: column(of: s) + dx, row: row(of: s) + dy) ?? s
    }
}
