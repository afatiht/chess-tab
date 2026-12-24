public enum OpponentEvent: String, CaseIterable, Sendable {
    case greeting, playerCapture, ownCapture, playerBlunder, playerBrilliant, givesCheck, inCheck
    case winning, losing, undo, hint, win, loss, draw, idle, castle, promotion, drawAccepted, drawDeclined
}

/// Repliğin söylendiği an: oynanan yarım hamle ve oyuncunun son hatasının taş kaybettirip kaybettirmediği.
public struct LineContext: Sendable, Hashable {
    public var plies: Int
    public var isMaterialLost: Bool
    public init(plies: Int, isMaterialLost: Bool = false) { self.plies = plies; self.isMaterialLost = isMaterialLost }
}

/// Kıraathanenin müdavimlerinden bir rakip.
public struct Opponent: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: String
    /// "Çırak", "Emekli Öğretmen" gibi
    public let title: String
    public let rating: Int
    /// 1-2 cümle tanıtım
    public let bio: String
    /// Oyun tarzının 2-4 kelimelik özeti
    public let style: String
    /// Avatar için iki hex renk ("RRGGBB") ve SF Symbol adı
    public let colors: [String]
    public let symbol: String

    public static let all: [Opponent] = [
        Opponent(id: "cirak", name: "Çırak Efe", title: "Çaycı çırağı", rating: 400,
                 bio: "On yedisinde, tepsiyi masaya bırakıp taşlara koşar. Öğrendiği her numarayı ilk fırsatta dener.",
                 style: "Acemi ama cesur",
                 colors: ["E0A458", "9C5B2E"], symbol: "cup.and.saucer.fill"),
        Opponent(id: "taksici", name: "Taksici Rıza", title: "Gececi şoför", rating: 700,
                 bio: "Yolcu arası bir el atar, uzun plana gelemez. Ona göre en kısa yol değiş tokuştur.",
                 style: "Aceleci, takasa bayılır",
                 colors: ["F2C230", "7A5A10"], symbol: "car.fill"),
        Opponent(id: "balikci", name: "Balıkçı Sevim", title: "Tekne sahibi", rating: 1000,
                 bio: "Denizden döner, oltasını bu kez tahtaya atar. Bedava görünen piyona iki kere bak.",
                 style: "Kurnaz, tuzak kurar",
                 colors: ["3E8E9E", "173F55"], symbol: "fish.fill"),
        Opponent(id: "tiyatrocu", name: "Tiyatrocu Cem", title: "Sahne oyuncusu", rating: 1300,
                 bio: "Gambitsiz perde açmaz, şahına doğru yürür. Yenilse bile alkışlanacak bir final arar.",
                 style: "Gambitçi, hep hücumda",
                 colors: ["C4453C", "5E1626"], symbol: "theatermasks.fill"),
        Opponent(id: "saatci", name: "Halim Usta", title: "Saat tamircisi", rating: 1600,
                 bio: "Kırk yıldır dişli ayarlar, taşlarını da öyle yerleştirir. Acele etmez, açık da vermez.",
                 style: "Sağlam ve sabırlı",
                 colors: ["B08D57", "4A3B28"], symbol: "clock.fill"),
        Opponent(id: "ogretmen", name: "Müzeyyen Hoca", title: "Emekli matematik öğretmeni", rating: 1900,
                 bio: "Tahtayı sadeleştirir, sonucu sonda bulur. Bir piyon fazlası ona ispat için yeter.",
                 style: "Oyun sonu ustası",
                 colors: ["5F7F5A", "26402F"], symbol: "graduationcap.fill"),
        Opponent(id: "gokbilimci", name: "Leyla", title: "Gökbilimci", rating: 2300,
                 bio: "Gözlemevinden çıkınca köşe masaya oturur. Az konuşur, taşlarını yavaş yavaş nefessiz bırakır.",
                 style: "Çok yönlü, amansız",
                 colors: ["4B5D94", "161C3A"], symbol: "moon.stars.fill"),
    ]
    public static func with(id: String) -> Opponent { all.first { $0.id == id } ?? all[0] }

    /// Bloklayan çağrı. Oyun bitmişse veya iptal edildiyse nil.
    public func chooseMove(in game: Game, engine: ChessEngine, seed: UInt64,
                           isCancelled: @escaping @Sendable () -> Bool = { false }) -> Move? {
        OpponentMind.with(id: id).chooseMove(in: game, engine: engine, seed: seed, isCancelled: isCancelled)
    }

    /// Olaya uygun kısa Türkçe replik; karakter susmayı seçebilir (nil).
    /// `context` verilirse duruma uymayan replikler elenir; `recent`teki replikler başka seçenek varken yinelenmez.
    public func line(for event: OpponentEvent, seed: UInt64, context: LineContext? = nil, avoiding recent: [String] = []) -> String? {
        let voice = OpponentVoice.with(id: id)
        let fitting = (voice.lines[event] ?? []).filter { line in
            context.map { OpponentVoice.needs[line]?.isMet(by: $0) ?? true } ?? true
        }
        let fresh = fitting.filter { !recent.contains($0) }
        let lines = fresh.isEmpty ? fitting : fresh
        guard !lines.isEmpty else { return nil }
        var random = SeededRandom(seed: seed)
        if random.unit() < voice.silence(on: event) { return nil }
        return lines[random.index(lines.count)]
    }
}

/// Aynı tohumdan her platformda aynı diziyi üreten küçük üreteç (SplitMix64).
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// 0 ile 1 arasında (1 hariç)
    mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }
    mutating func index(_ count: Int) -> Int { Int(next() % UInt64(count)) }
}
