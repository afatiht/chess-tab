/// Değerlendirmeyi Türkçe koç cümlesine çevirir: tek satırlık kısa hali ve notasyon bilmeyenler için ayrıntılı hali.
/// Her cümle tahtadan ya da motorun devamından doğrulanır.
struct Commentary {
    static let limit = 110
    static let detailLimit = 200

    let game: Game
    let move: Move
    let before: Position
    let after: Position
    let best: Move
    /// Hamleyi yapanın gözünden, hamleden önceki köke göre
    let bestScore: Int
    let playedScore: Int
    let reply: Move?
    var quality: MoveQuality
    let loss: Double
    let ending: GameResult?
    let sacrifice: PieceKind?
    /// Ayrıntılı anlatım: hamleler sözcüklerle, terimler açıklamasıyla.
    var detailed = false

    /// Aynı değerlendirmenin ayrıntılı anlatımı.
    var explained: Commentary {
        var copy = self
        copy.detailed = true
        return copy
    }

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
    /// Kısa anlatımda notasyon, ayrıntılıda sözcükler: "d6" / "d5’teki piyonu d6’ya sürmek (d6)"
    private var bestText: String { detailed ? MoveWords.describe(best, in: before) : bestSAN }
    private var replyText: String { reply.map { detailed ? MoveWords.describe($0, in: after) : turkishSAN(after.san($0)) } ?? "" }
    /// Kısa ve ayrıntılı anlatımdan geçerli olanı.
    private func say(_ short: String, _ long: @autoclosure () -> String) -> String { detailed ? long() : short }
    private var kind: PieceKind { before[move.from]!.kind }
    private var beforeChance: Double { Coach.winProbability(bestScore) }
    private var chance: Double { Coach.winProbability(playedScore) }

    private var limit: Int { detailed ? Self.detailLimit : Self.limit }

    /// Sığdığı sürece cümle ekler.
    private func join(_ parts: String...) -> String {
        parts.dropFirst().reduce(parts[0]) { text, part in
            part.isEmpty || text.count + part.count + 1 > limit ? text : (text.isEmpty ? part : text + " " + part)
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
        return join(start, "Daha iyisi: \(bestText).")
    }

    private var book: String {
        let known = detailed ? "Ustaların oyunlarında çokça denenmiş, bilinen bir devam yolu." : ""
        if let name = OpeningBook.name(for: game) {
            let text = "Açılış kitabından bir hamle: \(name)."
            if text.count <= limit { return join(text, known) }
        }
        return say("Açılış kitabından, iyi bilinen bir devam yolu.",
                   "Açılış kitabından bir hamle: ustaların oyunlarında çokça denenmiş, bilinen bir devam yolu.")
    }

    private var brilliant: String {
        let piece = Self.capital(Self.plain(sacrifice ?? kind))
        let offer = "\(piece) fedası: taşını bilerek rakibe sunuyorsun"
        if let mate = matesIn {
            return say("\(piece) fedası matı zorluyor: en geç \(mate) hamlede mat.",
                       "\(offer), çünkü rakip ne yaparsa yapsın \(mate == 1 ? "sıradaki hamlende" : "en geç \(mate) hamlede") mat ediyorsun.")
        }
        if chance >= 0.6 {
            return say("\(piece) fedası sağlam: rakip alsa da üstünlük sende kalıyor.", "\(offer); rakip alsa da üstünlük sende kalıyor.")
        }
        return say("\(piece) fedası sağlam: rakip alsa da konumun ayakta kalıyor.", "\(offer); rakip alsa da konumun ayakta kalıyor.")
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
        let better = quality == .good && loss >= 1.5 ? "Bir tık iyisi: \(bestText)." : ""
        if let mate = matesIn {
            if best != move, let shorter = ChessEngine.mateDistance(bestScore), shorter > 0, shorter <= mate {
                return say("Mat yolundasın, ama daha kısası vardı: \(bestSAN).", "Mat yolundasın, ama daha kısa bir yol vardı: \(bestText).")
            }
            if mate == 1 { return "Mat kapıda: rakip ne oynarsa oynasın sıradaki hamlen mat." }
            return say("Mat yolundasın: en geç \(mate) hamlede zorunlu mat var.",
                       "Mat yolundasın: doğru oynarsan rakip ne yaparsa yapsın en geç \(mate) hamlede mat ediyorsun.")
        }
        if let mate = matedIn {
            if mate == 1 {
                return say("Konum artık kurtarılamıyor: rakip tek hamlede mat ediyor.",
                           "Konum artık kurtarılamıyor: ne oynarsan oyna rakip bir sonraki hamlesinde mat ediyor.")
            }
            return say("Konum çok zor: rakibin en geç \(mate) hamlede matı var.",
                       "Konum çok zor: rakip doğru oynarsa en geç \(mate) hamlede mat ediyor.")
        }
        // Ayrıntılı anlatımda hamlenin getirdiğinin ardından genel durum da söylenir.
        if detailed, let achievement { return join(achievement, better, outlook) }
        return join(achievement ?? standing, better)
    }

    private var outlook: String {
        if chance >= 0.9 { return "Kazanmaya çok yakınsın." }
        if chance >= 0.62 { return "Üstünlük sende." }
        return chance > 0.38 ? "Konum dengede." : "Konumun yine de zor."
    }

    private var achievement: String? {
        if let text = captureAchievement { return text }
        if let promoted = move.promotion, Tactics.exchange(on: move.to, in: after) == 0 {
            return say("Piyonun son yataya ulaştı ve \(Self.plain(promoted)) oldu.",
                       "Piyonun tahtanın son sırasına ulaştı ve \(Self.plain(promoted)) oldu.")
        }
        if let fork = Tactics.fork(at: move.to, in: after) {
            return say("Güzel çatal: rakibin \(Self.pair(fork, Self.their)) aynı anda tehdit altında.",
                       "Güzel çatal: tek taşla rakibin \(Self.pair(fork, Self.theirObject)) aynı anda tehdit ediyorsun; ikisini birden kurtarması zor.")
        }
        if before.isCastling(move) {
            return say("Rok tamam: şahın merkezden uzaklaştı, kalen oyuna yaklaştı.",
                       "Rok yaptın: şahın köşeye çekilip güvene girdi, kalen de merkeze yaklaştı.")
        }
        if kind != .king, kind != .pawn, let idle = Tactics.passing(before),
           Tactics.exchange(on: move.from, in: idle) >= 2, Tactics.exchange(on: move.to, in: after) == 0 {
            return say("Tehdit altındaki \(Self.yourObject(kind)) güvene aldın.",
                       "\(Self.capital(Self.your(kind))) tehdit altındaydı; onu güvenli bir kareye çektin.")
        }
        if let pinned = Tactics.pin(by: move.to, in: after) {
            let piece = Self.plain(after[pinned]!.kind)
            return say("Açmaz: \(pinned) karesindeki \(piece) şahını korumak zorunda.",
                       "Açmaz: \(pinned) karesindeki \(piece) yerinden kolayca oynayamaz; çekilirse arkasındaki şah açıkta kalır.")
        }
        if after.isCheck {
            return say("Şah! Rakip önce buna yanıt vermek zorunda.",
                       "Şah çektin: rakibin şahı tehdit altında, sıradaki hamlesinde onu kurtarmak zorunda.")
        }
        if move.promotion == nil, let target = Tactics.threats(from: move.to, in: after).first {
            let threat = "\(Self.capital(Self.your(kind))) \(target) karesindeki \(Self.object(after[target]!.kind)) tehdit ediyor"
            return say("\(threat).", "\(threat); rakibin buna bir çare bulması gerek.")
        }
        return plan
    }

    private var captureAchievement: String? {
        guard let taken = before.capturedPiece(by: move)?.kind else { return nil }
        let gain = Tactics.gain(move, in: before)
        let free = !Tactics.canRecapture(after: move, in: before)
        if let lost = lostOnPreviousMove(at: move.to) {
            if gain - lost.value >= 2 {
                return say("Kârlı değişim: bir \(Self.plain(lost)) verip rakibin \(Self.theirObject(taken)) aldın.",
                           "Kârlı değişim: rakip az önce bir \(Self.plain(lost)) almıştı, sen de karşılığında daha değerli olan \(Self.theirObject(taken)) aldın.")
            }
            if !free, Tactics.exchange(on: move.to, in: after) > 0 {
                return say("Geri aldın; rakip aynı karede bir kez daha alabilir.",
                           "Rakibin az önce aldığı taşın karşılığını geri aldın; alışveriş bitmedi, rakip aynı karede bir kez daha alabilir.")
            }
            return say("Geri aldın, bu karedeki değişim tamamlandı.",
                       "Rakibin az önce aldığı taşın karşılığını geri aldın; bu karedeki alışveriş tamamlandı.")
        }
        if free, before[move.to] == nil {
            return say("Rakibin bir piyonunu geçerken aldın.",
                       "Rakibin iki kare süren piyonunu geçerken aldın; karşılığında bir şey vermedin.")
        }
        if free, isGuarded(move.to) {
            return say("Rakibin \(Self.theirObject(taken)) aldın; koruyan taş geri alamıyor.",
                       "Rakibin \(Self.theirObject(taken)) aldın. Onu koruyan taş geri alamıyor, çünkü alırsa kendi şahı tehlikede kalır.")
        }
        if free, taken != .pawn {
            return say("Rakibin savunmasız \(Self.theirObject(taken)) bedavaya aldın.",
                       "Rakibin \(Self.theirObject(taken)) hiçbir taş korumuyordu; karşılığında bir şey vermeden aldın.")
        }
        if free {
            return say("Rakibin korumasız kalan bir piyonunu aldın.",
                       "Rakibin bir piyonunu hiçbir taş korumuyordu; karşılığında bir şey vermeden aldın.")
        }
        if gain >= 2 {
            return say("Kârlı değişim: rakibin \(Self.theirObject(taken)) aldın.",
                       "Kârlı değişim: rakibin \(Self.theirObject(taken)) aldın; rakip geri alsa bile daha değerli taşı sen kazanıyorsun.")
        }
        if gain == 0, taken != .pawn {
            return say("Dengeli bir değişim: iki taraf da eşit materyal veriyor.",
                       "Dengeli bir değişim: aldığın taşla karşılığında verdiğin aynı değerde; bu alışverişten kimse kârlı çıkmıyor.")
        }
        return nil
    }
    /// Rakibin `square`deki taşını başka bir taşı tutuyor mu? (Yasal olarak geri alamasa da.)
    private func isGuarded(_ square: Square) -> Bool { before.isAttacked(square, by: before.sideToMove.opposite) }

    private static func theirObject(_ k: PieceKind) -> String {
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
                return say("\(Self.capital(Self.your(kind))) oyuna katıldı, gelişimin ilerliyor.",
                           "\(Self.capital(Self.your(kind))) başlangıç karesinden çıkıp oyuna katıldı. Açılışta taşları erken çıkarmak önemlidir.")
            }
        case .pawn:
            if before.fullmoveNumber <= 12, [3, 4].contains(move.to.file), [3, 4].contains(move.to.rank) {
                return say("Piyonun merkeze yerleşti ve sana alan açtı.",
                           "Piyonun tahtanın merkezine yerleşti. Merkezi tutmak taşlarına hareket alanı kazandırır.")
            }
            if isPassed(move.to, color) {
                return say("Geçer piyonun terfiye bir adım daha yaklaştı.",
                           "Önünde onu durduracak rakip piyon kalmayan piyonun, son sıraya varıp vezir olmaya bir adım daha yaklaştı.")
            }
        case .rook:
            let pawns = (0..<8).contains { after[Square(file: move.to.file, rank: $0)]?.kind == .pawn }
            if !pawns, move.from.file != move.to.file {
                let file = String(move.to.name.prefix(1))
                return say("Kalen açık \(file) hattına yerleşti.",
                           "Kalen, üzerinde hiç piyon olmayan \(file) sütununa yerleşti; kaleler böyle açık sütunlarda en etkilidir.")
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
        let start = quality == .best ? say("En güçlü devamı buldun", "Bu konumdaki en güçlü hamleyi buldun")
            : say("Makul bir hamle", "Sağlam bir hamle, konumunu bozmuyor")
        if chance >= 0.9 { return say("\(start); kazanca yakınsın.", "\(start); kazanmaya çok yakınsın.") }
        if chance >= 0.62 { return say("\(start); üstünlük sende.", "\(start); konumun rakibinkinden daha iyi.") }
        if chance > 0.38 { return say("\(start); denge korunuyor.", "\(start); iki tarafın şansı da eşit.") }
        return quality == .best ? say("Zor konumda en dirençli devamı buldun.", "Konumun zor, ama en çok direnen hamleyi buldun.")
            : say("Konumun zor, ama bu hamle direnci sürdürüyor.", "Konumun zor, ama bu hamle direnmeni sağlıyor.")
    }

    // MARK: Hatalar

    private var criticism: String {
        let better = "Daha iyisi: \(bestText)."
        if let mate = matedIn {
            let first = replySAN.isEmpty ? "" : say(mate == 1 ? ": \(replySAN)" : ": \(replySAN) ile başlıyor",
                                                    mate == 1 ? ": \(replyText)" : "; ilk hamlesi: \(replyText)")
            if mate == 1 { return join(say("Rakibe tek hamlede mat fırsatı verdin", "Bu hamle rakibe tek hamlede mat fırsatı verdi") + first + ".", better) }
            return join(say("Rakibe \(mate) hamlede mat fırsatı verdin", "Bu hamle rakibe en geç \(mate) hamlede mat fırsatı verdi") + first + ".", better)
        }
        if let mate = ChessEngine.mateDistance(bestScore), mate > 0, matesIn == nil {
            if mate == 1 { return say("Tek hamlede mat kaçtı: \(bestSAN).", "Tek hamlede mat edebilirdin: \(bestText).") }
            return say("\(mate) hamlede mat kaçtı: \(bestSAN) ile başlıyordu.", "\(mate) hamlede zorunlu bir mat vardı; ilk hamlesi: \(bestText).")
        }
        // Ağır hatayı tek piyonla açıklamak yanıltır; o durumda rakibin yanıtı gösterilir.
        let threat = danger.flatMap { quality == .blunder && $0.cost < 2 ? nil : $0 }
        if let missed = missedCapture, missed.gain > (threat?.cost ?? 0), missed.gain >= 3 || missedFork == nil {
            return missed.text
        }
        if let threat { return join(threat.text, better) }
        if let text = missedIdea { return text }
        let answer = replySAN.isEmpty ? "" : "Rakibin en güçlü yanıtı: \(replyText)."
        return join(swing, better, answer)
    }

    /// Rakibin beklenen cevabı en az bir hafif taş kazandırıyor mu?
    var losesMaterial: Bool { (danger?.cost ?? 0) >= 2 }

    /// Rakibin beklenen cevabının somut kazancı.
    private var danger: (cost: Int, text: String)? {
        guard let reply else { return nil }
        let taken = before.capturedPiece(by: move)?.kind
        if let lost = after.capturedPiece(by: reply)?.kind {
            let cost = Tactics.gain(reply, in: after) - (taken?.value ?? 0)
            if cost >= 1 {
                if reply.to == move.to, let taken {
                    return (cost, say("Değişim zararına: bir \(Self.plain(taken)) alıp \(Self.yourObject(lost)) veriyorsun.",
                                      "Bu alış zararına: bir \(Self.plain(taken)) aldın, ama rakip geri alınca daha değerli olan \(Self.yourObject(lost)) kaybediyorsun."))
                }
                let square = reply.to
                // Geçerken almada taş, varış karesinde durmaz.
                let enPassant = after[square] == nil
                if !enPassant, !Tactics.canRecapture(after: reply, in: after), !after.isAttacked(square, by: before.sideToMove) {
                    return (cost, say("\(Self.capital(Self.your(lost))) \(square) karesinde savunmasız kaldı.",
                                      "\(Self.capital(Self.your(lost))) \(square) karesinde korumasız kaldı; rakip onu karşılıksız alabiliyor: \(replyText)."))
                }
                return (cost, say("Rakip \(replySAN) ile kârlı çıkıyor: \(Self.your(lost)) yeterince korunmuyor.",
                                  "\(Self.capital(Self.your(lost))) yeterince korunmuyor; rakip şu hamleyle kârlı çıkıyor: \(replyText)."))
            }
        }
        let next = after.applying(reply)
        if let promoted = reply.promotion, Tactics.exchange(on: reply.to, in: next) == 0 {
            return (promoted.value - 1, say("Rakibin piyonu \(replySAN) ile terfi ediyor.",
                                            "Rakibin piyonu son sıraya ulaşıp \(Self.plain(promoted)) oluyor: \(replyText)."))
        }
        if let fork = Tactics.fork(at: reply.to, in: next) {
            return (2, say("\(replySAN) çatalına izin verdin: \(Self.pair(fork, Self.yourObject)) birden vuruyor.",
                           "Rakibe çatal fırsatı verdin; tek hamleyle \(Self.pair(fork, Self.yourObject)) aynı anda tehdit ediyor: \(replyText)."))
        }
        return nil
    }

    private var missedCapture: (gain: Int, text: String)? {
        guard best != move, let target = before.capturedPiece(by: best)?.kind else { return nil }
        let gain = Tactics.gain(best, in: before)
        guard gain >= 1 else { return nil }
        if lostOnPreviousMove(at: best.to) != nil {
            return (gain, say("Önce geri alman gerekiyordu: \(bestSAN).",
                              "Rakip az önce bir taşını aldı; önce karşılığını alman gerekiyordu: \(bestText)."))
        }
        if before[best.to] != nil, !Tactics.canRecapture(after: best, in: before) {
            return (gain, say("\(best.to) karesindeki \(Self.plain(target)) bedavaydı: \(bestSAN).",
                              "\(best.to) karesindeki \(Self.plain(target)) \(isGuarded(best.to) ? "geri alınamıyordu" : "korunmuyordu"), karşılıksız alabilirdin: \(bestText)."))
        }
        return (gain, say("Kârlı bir alış kaçtı: \(bestSAN) materyal kazandırıyordu.", "Taş kazandıran bir alış kaçtı: \(bestText)."))
    }

    private var missedFork: String? {
        guard best != move, let fork = Tactics.fork(at: best.to, in: before.applying(best)) else { return nil }
        return say("Şu daha iyiydi: \(bestSAN), \(Self.pair(fork, Self.object)) birden vuran bir çatal kuruyordu.",
                   "Daha iyisi: \(bestText). Bu hamle \(Self.pair(fork, Self.object)) aynı anda tehdit eden bir çatal kuruyordu.")
    }

    private var missedIdea: String? {
        guard best != move else { return nil }
        let next = before.applying(best)
        if best.promotion != nil, Tactics.exchange(on: best.to, in: next) == 0 { return "Terfi fırsatı kaçtı: \(bestText)." }
        if let missedFork { return missedFork }
        if let pinned = Tactics.pin(by: best.to, in: next) {
            let piece = Self.object(next[pinned]!.kind)
            return say("Şu daha iyiydi: \(bestSAN), \(pinned) karesindeki \(piece) açmaza alıyordu.",
                       "Daha iyisi: \(bestText). Bu hamle \(pinned) karesindeki \(piece) açmaza alıyordu: o taş çekilirse arkasındaki şah açıkta kalırdı.")
        }
        if before.isCastling(best) {
            return say("Rok daha iyiydi: \(bestSAN) şahını merkezden uzaklaştırıyordu.",
                       "Daha iyisi: \(bestText). Rok şahını merkezden uzaklaştırıp güvene alırdı.")
        }
        if best.promotion == nil, let target = Tactics.threats(from: best.to, in: next).first(where: { next[$0]!.kind != .king }) {
            let piece = Self.object(next[target]!.kind)
            return say("Şu daha iyiydi: \(bestSAN), \(target) karesindeki \(piece) tehdit ediyordu.",
                       "Daha iyisi: \(bestText). Bu hamle \(target) karesindeki \(piece) tehdit ediyordu.")
        }
        return nil
    }

    private var swing: String {
        if beforeChance >= 0.65, chance <= 0.55, chance >= 0.4 {
            return say("Üstünlüğün eridi.", "Bu hamleden önce öndeydin; şimdi konum dengelendi.")
        }
        if beforeChance >= 0.4, chance <= 0.3 {
            return say("Rakip belirgin biçimde öne geçti.", "Bu hamleyle rakip belirgin biçimde öne geçti.")
        }
        // Ayrıntılı anlatımda kaybın büyüklüğü her zaman söylenir.
        guard detailed else { return "" }
        switch quality {
        case .inaccuracy: return "Küçük bir kayıp: konumun biraz zayıfladı."
        case .mistake: return "Bu hamleyle konumun belirgin biçimde zayıfladı."
        default: return "Bu hamleyle konumun ciddi biçimde kötüleşti."
        }
    }
}
