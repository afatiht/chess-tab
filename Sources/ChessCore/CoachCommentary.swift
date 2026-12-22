/// Değerlendirmeyi tek satırlık Türkçe koç cümlesine çevirir. Her cümle tahtadan ya da motorun devamından doğrulanır.
struct Commentary {
    static let limit = 110

    let game: Game
    let move: Move
    let before: Position
    let after: Position
    let best: Move
    /// Hamleyi yapanın gözünden, hamleden önceki köke göre
    let bestScore: Int
    let playedScore: Int
    let reply: Move?
    let quality: MoveQuality
    let loss: Double
    let ending: GameResult?
    let sacrifice: PieceKind?

    var text: String {
        if let ending { return drawComment(ending) }
        switch quality {
        case .book: return book
        case .brilliant: return brilliant
        case .best, .good: return praise
        case .inaccuracy, .mistake, .blunder: return criticism
        }
    }

    // MARK: Sözcükler (sıra: piyon, at, fil, kale, vezir, şah)

    private static func plain(_ k: PieceKind) -> String { ["piyon", "at", "fil", "kale", "vezir", "şah"][k.rawValue] }
    private static func object(_ k: PieceKind) -> String { ["piyonu", "atı", "fili", "kaleyi", "veziri", "şahı"][k.rawValue] }
    private static func your(_ k: PieceKind) -> String { ["piyonun", "atın", "filin", "kalen", "vezirin", "şahın"][k.rawValue] }
    private static func yourObject(_ k: PieceKind) -> String {
        ["piyonunu", "atını", "filini", "kaleni", "vezirini", "şahını"][k.rawValue]
    }
    private static func their(_ k: PieceKind) -> String { ["piyonu", "atı", "fili", "kalesi", "veziri", "şahı"][k.rawValue] }
    private static func capital(_ s: String) -> String {
        guard let first = s.first else { return s }
        return (first == "i" ? "İ" : first.uppercased()) + s.dropFirst()
    }
    /// "şahı ve kaleyi" / "iki kaleyi"
    private static func pair(_ kinds: (PieceKind, PieceKind), _ form: (PieceKind) -> String) -> String {
        kinds.0 == kinds.1 ? "iki \(form(kinds.0))" : "\(form(kinds.0)) ve \(form(kinds.1))"
    }

    private var bestSAN: String { turkishSAN(before.san(best)) }
    private var replySAN: String { reply.map { turkishSAN(after.san($0)) } ?? "" }
    private var kind: PieceKind { before[move.from]!.kind }
    private var beforeChance: Double { Coach.winProbability(bestScore) }
    private var chance: Double { Coach.winProbability(playedScore) }

    /// Sığdığı sürece cümle ekler.
    private func join(_ parts: String...) -> String {
        parts.dropFirst().reduce(parts[0]) { text, part in
            part.isEmpty || text.count + part.count + 1 > Self.limit ? text : (text.isEmpty ? part : text + " " + part)
        }
    }

    // MARK: Özel durumlar

    private func drawComment(_ result: GameResult) -> String {
        guard loss >= 5 else { return Coach.drawText(result) }
        let start: String
        switch result {
        case .draw(.stalemate): start = "Pat! Rakibin yasal hamlesi kalmadı, oyun berabere bitti."
        case .draw(.repetition): start = "Üçüncü tekrarla oyun berabere bitti; oysa öndeydin."
        case .draw(.fiftyMoves): start = "Elli hamle kuralıyla berabere bitti; oysa öndeydin."
        default: start = Coach.drawText(result)
        }
        return join(start, "Daha iyisi: \(bestSAN).")
    }

    private var book: String {
        if let name = OpeningBook.name(for: game) {
            let text = "Açılış kitabından bir hamle: \(name)."
            if text.count <= Self.limit { return text }
        }
        return "Açılış kitabından, iyi bilinen bir devam yolu."
    }

    private var brilliant: String {
        let piece = Self.capital(Self.plain(sacrifice ?? kind))
        if let mate = matesIn { return "\(piece) fedası matı zorluyor: en geç \(mate) hamlede mat." }
        if chance >= 0.6 { return "\(piece) fedası sağlam: rakip alsa da üstünlük sende kalıyor." }
        return "\(piece) fedası sağlam: rakip alsa da konumun ayakta kalıyor."
    }

    /// Bu hamleden sonra mat için kalan hamle sayısı.
    private var matesIn: Int? {
        ChessEngine.mateDistance(Coach.later(playedScore)).flatMap { $0 > 0 ? $0 : nil }
    }
    /// Rakibin sıradaki hamlesi dahil matına kalan hamle sayısı.
    private var matedIn: Int? {
        ChessEngine.mateDistance(Coach.later(playedScore)).flatMap { $0 < 0 ? -$0 : nil }
    }

    // MARK: İyi hamleler

    private var praise: String {
        let better = quality == .good && loss >= 1.5 ? "Bir tık iyisi: \(bestSAN)." : ""
        if let mate = matesIn {
            if best != move, let shorter = ChessEngine.mateDistance(bestScore), shorter > 0, shorter <= mate {
                return "Mat yolundasın, ama daha kısası vardı: \(bestSAN)."
            }
            return mate == 1 ? "Mat kapıda: rakip ne oynarsa oynasın sıradaki hamlen mat."
                : "Mat yolundasın: en geç \(mate) hamlede zorunlu mat var."
        }
        if let mate = matedIn {
            return mate == 1 ? "Konum artık kurtarılamıyor: rakip tek hamlede mat ediyor."
                : "Konum çok zor: rakibin en geç \(mate) hamlede matı var."
        }
        return join(achievement ?? standing, better)
    }

    private var achievement: String? {
        if let text = captureAchievement { return text }
        if let promoted = move.promotion, Tactics.exchange(on: move.to, in: after) == 0 {
            return "Piyonun son yataya ulaştı ve \(Self.plain(promoted)) oldu."
        }
        if let fork = Tactics.fork(at: move.to, in: after) {
            return "Güzel çatal: rakibin \(Self.pair(fork, Self.their)) aynı anda tehdit altında."
        }
        if before.isCastling(move) { return "Rok tamam: şahın merkezden uzaklaştı, kalen oyuna yaklaştı." }
        if kind != .king, kind != .pawn, let idle = Tactics.passing(before),
           Tactics.exchange(on: move.from, in: idle) >= 2, Tactics.exchange(on: move.to, in: after) == 0 {
            return "Tehdit altındaki \(Self.yourObject(kind)) güvene aldın."
        }
        if let pinned = Tactics.pin(by: move.to, in: after) {
            return "Açmaz: \(pinned) karesindeki \(Self.plain(after[pinned]!.kind)) şahını korumak zorunda."
        }
        if after.isCheck { return "Şah! Rakip önce buna yanıt vermek zorunda." }
        if move.promotion == nil, let target = Tactics.threats(from: move.to, in: after).first {
            return "\(Self.capital(Self.your(kind))) \(target) karesindeki \(Self.object(after[target]!.kind)) tehdit ediyor."
        }
        return plan
    }

    private var captureAchievement: String? {
        guard let taken = before.capturedPiece(by: move)?.kind else { return nil }
        let gain = Tactics.gain(move, in: before)
        let free = !Tactics.canRecapture(after: move, in: before)
        if let lost = lostOnPreviousMove(at: move.to), gain - lost.value < 2 {
            return "Geri aldın, bu karedeki değişim tamamlandı."
        }
        if free, taken != .pawn { return "Rakibin savunmasız \(Self.object(taken, possessive: true)) bedavaya aldın." }
        if free { return "Rakibin korumasız kalan bir piyonunu aldın." }
        if gain >= 2 { return "Kârlı değişim: rakibin \(Self.object(taken, possessive: true)) aldın." }
        if gain == 0, taken != .pawn { return "Dengeli bir değişim: iki taraf da eşit materyal veriyor." }
        return nil
    }
    private static func object(_ k: PieceKind, possessive: Bool) -> String {
        ["piyonunu", "atını", "filini", "kalesini", "vezirini", "şahını"][k.rawValue]
    }

    /// Rakip bir önceki hamlede bu karede taş aldıysa aldığı taş.
    private func lostOnPreviousMove(at square: Square) -> PieceKind? {
        let index = game.moves.count - 2
        guard index >= 0, game.moves[index].to == square else { return nil }
        return game.positions[index].capturedPiece(by: game.moves[index])?.kind
    }

    private var plan: String? {
        let color = before.sideToMove
        let homeRank = color == .white ? 0 : 7
        if Tactics.exchange(on: move.to, in: after) > 0 { return nil }
        switch kind {
        case .knight, .bishop:
            let files = kind == .knight ? [1, 6] : [2, 5]
            if before.fullmoveNumber <= 15, move.from.rank == homeRank, files.contains(move.from.file) {
                return "\(Self.capital(Self.your(kind))) oyuna katıldı, gelişimin ilerliyor."
            }
        case .pawn:
            if before.fullmoveNumber <= 12, [3, 4].contains(move.to.file), [3, 4].contains(move.to.rank) {
                return "Piyonun merkeze yerleşti ve sana alan açtı."
            }
            if isPassed(move.to, color) { return "Geçer piyonun terfiye bir adım daha yaklaştı." }
        case .rook:
            let pawns = (0..<8).contains { after[Square(file: move.to.file, rank: $0)]?.kind == .pawn }
            if !pawns, move.from.file != move.to.file {
                return "Kalen açık \(String(move.to.name.prefix(1))) hattına yerleşti."
            }
        default: break
        }
        return nil
    }

    private func isPassed(_ s: Square, _ color: PieceColor) -> Bool {
        let enemy = Piece(color.opposite, .pawn)
        return !Square.all.contains { q in
            after[q] == enemy && abs(q.file - s.file) <= 1 && (color == .white ? q.rank > s.rank : q.rank < s.rank)
        }
    }

    private var standing: String {
        let start = quality == .best ? "En güçlü devamı buldun" : "Makul bir hamle"
        if chance >= 0.9 { return "\(start); kazanca yakınsın." }
        if chance >= 0.62 { return "\(start); üstünlük sende." }
        if chance > 0.38 { return "\(start); denge korunuyor." }
        return quality == .best ? "Zor konumda en dirençli devamı buldun." : "Konumun zor, ama bu hamle direnci sürdürüyor."
    }

    // MARK: Hatalar

    private var criticism: String {
        let better = "Daha iyisi: \(bestSAN)."
        if let mate = matedIn {
            if mate == 1 { return join("Rakibe tek hamlede mat fırsatı verdin\(replySAN.isEmpty ? "" : ": \(replySAN)").", better) }
            return join("Rakibe \(mate) hamlede mat fırsatı verdin\(replySAN.isEmpty ? "" : ": \(replySAN) ile başlıyor").", better)
        }
        if let mate = ChessEngine.mateDistance(bestScore), mate > 0, matesIn == nil {
            return mate == 1 ? "Tek hamlede mat kaçtı: \(bestSAN)." : "\(mate) hamlede mat kaçtı: \(bestSAN) ile başlıyordu."
        }
        // Ağır hatayı tek piyonla açıklamak yanıltır; o durumda rakibin yanıtı gösterilir.
        let threat = danger.flatMap { quality == .blunder && $0.cost < 2 ? nil : $0 }
        if let missed = missedCapture, missed.gain > (threat?.cost ?? 0), missed.gain >= 3 || missedFork == nil {
            return missed.text
        }
        if let threat { return join(threat.text, better) }
        if let text = missedIdea { return text }
        let answer = replySAN.isEmpty ? "" : "Rakibin en güçlü yanıtı: \(replySAN)."
        return join(swing, better, answer)
    }

    /// Rakibin beklenen cevabının somut kazancı.
    private var danger: (cost: Int, text: String)? {
        guard let reply else { return nil }
        let taken = before.capturedPiece(by: move)?.kind
        if let lost = after.capturedPiece(by: reply)?.kind {
            let cost = Tactics.gain(reply, in: after) - (taken?.value ?? 0)
            if cost >= 1 {
                if reply.to == move.to, let taken {
                    return (cost, "Değişim zararına: bir \(Self.plain(taken)) alıp \(Self.yourObject(lost)) veriyorsun.")
                }
                let square = reply.to
                // Geçerken almada taş, varış karesinde durmaz.
                let enPassant = after[square] == nil
                if !enPassant, !Tactics.canRecapture(after: reply, in: after), !after.isAttacked(square, by: before.sideToMove) {
                    return (cost, "\(Self.capital(Self.your(lost))) \(square) karesinde savunmasız kaldı.")
                }
                return (cost, "Rakip \(replySAN) ile kârlı çıkıyor: \(Self.your(lost)) yeterince korunmuyor.")
            }
        }
        let next = after.applying(reply)
        if let promoted = reply.promotion, Tactics.exchange(on: reply.to, in: next) == 0 {
            return (promoted.value - 1, "Rakibin piyonu \(replySAN) ile terfi ediyor.")
        }
        if let fork = Tactics.fork(at: reply.to, in: next) {
            return (2, "\(replySAN) çatalına izin verdin: \(Self.pair(fork, Self.yourObject)) birden vuruyor.")
        }
        return nil
    }

    private var missedCapture: (gain: Int, text: String)? {
        guard best != move, let target = before.capturedPiece(by: best)?.kind else { return nil }
        let gain = Tactics.gain(best, in: before)
        guard gain >= 1 else { return nil }
        if lostOnPreviousMove(at: best.to) != nil { return (gain, "Önce geri alman gerekiyordu: \(bestSAN).") }
        if before[best.to] != nil, !Tactics.canRecapture(after: best, in: before) {
            return (gain, "\(best.to) karesindeki \(Self.plain(target)) bedavaydı: \(bestSAN).")
        }
        return (gain, "Kârlı bir alış kaçtı: \(bestSAN) materyal kazandırıyordu.")
    }

    private var missedFork: String? {
        guard best != move, let fork = Tactics.fork(at: best.to, in: before.applying(best)) else { return nil }
        return "Şu daha iyiydi: \(bestSAN), \(Self.pair(fork, Self.object)) birden vuran bir çatal kuruyordu."
    }

    private var missedIdea: String? {
        guard best != move else { return nil }
        let next = before.applying(best)
        if best.promotion != nil, Tactics.exchange(on: best.to, in: next) == 0 { return "Terfi fırsatı kaçtı: \(bestSAN)." }
        if let missedFork { return missedFork }
        if let pinned = Tactics.pin(by: best.to, in: next) {
            return "Şu daha iyiydi: \(bestSAN), \(pinned) karesindeki \(Self.object(next[pinned]!.kind)) açmaza alıyordu."
        }
        if before.isCastling(best) { return "Rok daha iyiydi: \(bestSAN) şahını merkezden uzaklaştırıyordu." }
        if best.promotion == nil, let target = Tactics.threats(from: best.to, in: next).first(where: { next[$0]!.kind != .king }) {
            return "Şu daha iyiydi: \(bestSAN), \(target) karesindeki \(Self.object(next[target]!.kind)) tehdit ediyordu."
        }
        return nil
    }

    private var swing: String {
        if beforeChance >= 0.65, chance <= 0.55, chance >= 0.4 { return "Üstünlüğün eridi." }
        if beforeChance >= 0.4, chance <= 0.3 { return "Rakip belirgin biçimde öne geçti." }
        return ""
    }
}
