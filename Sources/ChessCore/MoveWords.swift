/// Hamleyi notasyon bilmeyen birinin de anlayacağı sözcüklerle anlatır; notasyon parantez içinde kalır.
public enum MoveWords {
    // Sıra: piyon, at, fil, kale, vezir, şah
    private static func object(_ k: PieceKind) -> String { ["piyonu", "atı", "fili", "kaleyi", "veziri", "şahı"][k.rawValue] }
    private static func with(_ k: PieceKind) -> String { ["piyonla", "atla", "fille", "kaleyle", "vezirle", "şahla"][k.rawValue] }
    private static func plain(_ k: PieceKind) -> String { ["piyon", "at", "fil", "kale", "vezir", "şah"][k.rawValue] }

    // Ekler yatay numarasının okunuşuna uyar: "bir’deki", "üç’teki", "altı’daki"; "bir’e", "iki’ye", "altı’ya".
    private static let locative = ["deki", "deki", "teki", "teki", "teki", "daki", "deki", "deki"]
    private static let dative = ["e", "ye", "e", "e", "e", "ya", "ye", "e"]

    /// "f4’teki"
    public static func at(_ s: Square) -> String { "\(s.name)’\(locative[s.rank])" }
    /// "d6’ya"
    public static func to(_ s: Square) -> String { "\(s.name)’\(dative[s.rank])" }

    /// "d5’teki piyonu d6’ya sürmek (d6)", "g4’teki vezirle f4’teki piyonu almak (Vxf4)",
    /// "şahı g1’e, kaleyi f1’e geçirerek kısa rok yapmak (O-O)".
    /// `move`, `position`da yasal olmalıdır.
    public static func describe(_ move: Move, in position: Position) -> String {
        let san = turkishSAN(position.san(move))
        guard let piece = position[move.from] else { return san }

        // Her adım: (bağlaç hali, mastar hali). Sonuncusu dışındakiler bağlaçla eklenir.
        var steps: [(String, String)] = []
        if position.isCastling(move) {
            let isShort = move.to.file > move.from.file
            let rook = Square(file: isShort ? 5 : 3, rank: move.from.rank)
            let name = "şahı \(to(move.to)), kaleyi \(to(rook)) geçirerek \(isShort ? "kısa" : "uzun") rok"
            steps.append(("\(name) yapıp", "\(name) yapmak"))
        } else if let taken = position.capturedPiece(by: move) {
            // Geçerken almada alınan piyon varış karesinde durmaz.
            let isEnPassant = position[move.to] == nil
            let target = isEnPassant ? Square(file: move.to.file, rank: move.from.rank) : move.to
            let start = "\(at(move.from)) \(with(piece.kind)) \(at(target)) \(object(taken.kind))\(isEnPassant ? " geçerken" : "")"
            steps.append(("\(start) alıp", "\(start) almak"))
        } else {
            let start = "\(at(move.from)) \(object(piece.kind)) \(to(move.to))"
            steps.append(piece.kind == .pawn ? ("\(start) sürüp", "\(start) sürmek") : ("\(start) oynayıp", "\(start) oynamak"))
        }
        if let promoted = move.promotion {
            steps.append(("\(plain(promoted)) yapıp", "\(plain(promoted)) yapmak"))
        }
        let after = position.applying(move)
        if after.isCheck {
            steps.append(after.hasLegalMove ? ("şah çekip", "şah çekmek") : ("mat edip", "mat etmek"))
        }
        let words = steps.dropLast().map(\.0) + [steps[steps.count - 1].1]
        return "\(words.joined(separator: " ")) (\(san))"
    }
}
