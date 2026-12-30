import ChessCore
#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// Gerçek rakiple oyunun ağdan ve şifrelemeden bağımsız çekirdeği: davet kodu, masa, eylemler, denetim.

// MARK: Davet kodu

/// İki kişilik bir masanın gizli anahtarı: 80 rastgele bit + 20 bit denetim. Her arkadaşlığın kodu ayrıdır.
public struct FriendCode: Hashable, Sendable {
    public enum ParseError: Error, Equatable { case badLength(Int), badCharacter(Character), badChecksum }

    static let prefix = "KAHVE"
    public let bytes: [UInt8]

    public init() {
        var generator = SystemRandomNumberGenerator()
        bytes = (0..<10).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    }

    /// Salonun iki oyuncuya verdiği onaltılık sır
    public init?(hex: String) {
        let characters = Array(hex.utf8)
        guard characters.count == 20 else { return nil }
        let bytes = stride(from: 0, to: 20, by: 2).compactMap { UInt8(String(decoding: characters[$0..<$0 + 2], as: UTF8.self), radix: 16) }
        guard bytes.count == 10 else { return nil }
        self.bytes = bytes
    }

    /// Kodu bütün davet iletisinin içinden de bulur. Büyük/küçük harf, boşluk ve tire fark etmez.
    public init(parsing text: String) throws {
        // Türkçe küçük harfle yazılmış önek de tanınsın diye dilden bağımsız çevrilir.
        var source = Substring(text.uppercased())
        if let start = source.indices.last(where: { source[$0...].hasPrefix(Self.prefix) }) {
            source = source[start...].dropFirst(Self.prefix.count)
            // Koddan sonra gelen yazı koda karışmasın.
            var taken = 0
            let end = source.firstIndex { character in
                if taken == 20 { return true }
                if character.isLetter || character.isNumber { taken += 1 }
                return false
            }
            source = source[..<(end ?? source.endIndex)]
        }
        var digits: [UInt8] = []
        for character in source where character.isLetter || character.isNumber {
            digits.append(try Base32.value(of: character) ?? { throw ParseError.badCharacter(character) }())
        }
        guard digits.count == 20 else { throw ParseError.badLength(digits.count) }
        let bytes = Base32.bytes(from: digits.prefix(16))
        guard Base32.checksum(bytes) == Array(digits.suffix(4)) else { throw ParseError.badChecksum }
        self.bytes = bytes
    }

    /// "KAHVE-XXXX-XXXX-XXXX-XXXX-XXXX"
    public var text: String {
        let letters = (Base32.digits(from: bytes) + Base32.checksum(bytes)).map { Base32.alphabet[Int($0)] }
        return Self.prefix + "-" + stride(from: 0, to: 20, by: 4).map { String(letters[$0..<$0 + 4]) }.joined(separator: "-")
    }

    public var invitation: String {
        "Kıraathanede sana bir masa ayırdım, satranç oynayalım. ChessTab’da Gerçek rakip › Kodum var de ve bunu yapıştır:\n\(text)"
    }
}

extension FriendCode.ParseError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .badLength(let count):
            return count == 0 ? "Arkadaşının gönderdiği kodu buraya yapıştır." : "Kod eksik ya da fazla: KAHVE’den sonra 20 harf ve rakam olmalı."
        case .badCharacter(let character): return "Kodda “\(character)” olamaz. Yeniden bak."
        case .badChecksum: return "Kodda bir yanlışlık var. Harfleri yeniden denetle."
        }
    }
}

// MARK: Masa

public enum DuelKind: String, Codable, Sendable { case friend, stranger }

/// Karşıdan gelen ya da diskten okunan sayıların kabul aralıkları. Dürüst bir masa bunlara yaklaşmaz;
/// dışarıda kalan yük hiç okunmaz ki tarih çevirme ve sayaç artırma taşmasın.
enum DuelLimits {
    static let moves = 1200
    static let games = 1...100_000
    static let score = 0...100_000
    static let serials = 1...1_000_000_000
    static let lines = 0...9_999
    /// 1970–9999 (ms). Saati yanlış bir Mac masasını kaybetmesin diye geniştir.
    static let times: ClosedRange<Milliseconds> = 0...253_402_300_799_000
    static func time(_ value: Milliseconds) -> Milliseconds { min(max(value, times.lowerBound), times.upperBound) }
}

extension Int {
    /// Taşmada uçta kalır.
    func adding(_ other: Int) -> Int {
        let (sum, overflows) = addingReportingOverflow(other)
        return overflows ? (other < 0 ? .min : .max) : sum
    }
}

public struct DuelPlayer: Codable, Sendable, Equatable {
    public var id: String
    public var nick: String

    private enum CodingKeys: String, CodingKey { case id = "i", nick = "n" }

    public init(id: String, nick: String) { self.id = id; self.nick = nick }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        guard (4...32).contains(id.utf8.count) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Geçersiz oyuncu")
        }
        nick = Nickname.clean(try c.decode(String.self, forKey: .nick)) ?? Nickname.seeded(id)
    }
}

public struct DuelGame: Codable, Sendable, Equatable {
    /// 1'den başlar; her rövanşta artar.
    public var number: Int
    /// Beyazın oyuncu kimliği
    public var white: String
    /// UCI
    public var moves: [String] = []
    public var declared: GameResult?
    /// Cevap bekleyen beraberlik önerisinin sahibi
    public var drawOffer: String?
    /// Oyuncunun son önerdiği hamle sayısı; öneri yağmurunu önler.
    var offeredAt: [String: Int] = [:]
    public var startedAt: Milliseconds

    private enum CodingKeys: String, CodingKey {
        case number = "n", white = "w", moves = "m", declared = "d", drawOffer = "o", offeredAt = "a", startedAt = "s"
    }

    /// Beraberlik önerileri arasındaki en az yarım hamle
    static let drawOfferGap = 10

    func color(of id: String) -> PieceColor { id == white ? .white : .black }
    /// Yalnız öneri sırasına bakar; oyunun sürdüğünü çağıran bilir.
    func canOfferDraw(by id: String) -> Bool {
        let ply = moves.count
        return drawOffer == nil && ply >= 2 && (offeredAt[id].map { $0 <= ply - Self.drawOfferGap } ?? true)
    }
    /// Hamleler yasal değilse ya da beyan tahtaya uymuyorsa nil. Mat ve pat tahtadan okunur, beyan edilmez.
    var game: Game? {
        guard var game = Replays.game(moves) else { return nil }
        switch declared {
        case nil: return game
        case .resignation(let winner)? where game.result == nil: game.resign(winner.opposite)
        case .draw(.agreement)? where game.result == nil: game.agreeDraw()
        default: return nil
        }
        return game
    }
}

/// Aynı hamle listesi her denetimde baştan oynanmasın diye son oyunlar akılda tutulur.
private enum Replays {
    private static let lock = NSLock()
    private static var recent: [(moves: [String], game: Game)] = []

    static func game(_ moves: [String]) -> Game? {
        lock.lock()
        defer { lock.unlock() }
        let known = recent.last { moves.starts(with: $0.moves) }
        if let known, known.moves.count == moves.count { return known.game }
        var game = known?.game ?? Game()
        for uci in moves.dropFirst(game.moves.count) { guard let move = Move(uci: uci), game.play(move) else { return nil } }
        recent.append((moves, game))
        if recent.count > 8 { recent.removeFirst() }
        return game
    }
}

/// Hazır laf; masada serbest yazı yoktur.
public struct DuelRemark: Codable, Sendable, Equatable {
    public static let lines = [
        "Selam, kolay gelsin!", "Bir çay söyleyeyim mi?", "Güzel hamle!", "Bunu görmemiştim…", "Acele etme, çay sıcak.",
        "Dur, düşünüyorum.", "Eline sağlık!", "Eyvah, vezirim!", "Şansına küs!", "Birazdan döneceğim.", "Bir el daha?", "Görüşürüz!",
    ]
    public var line: Int
    /// Aynı lafın yeniden söylendiği anlaşılsın diye artar.
    public var serial: Int

    private enum CodingKeys: String, CodingKey { case line = "l", serial = "s" }

    public var text: String? { Self.lines.indices.contains(line) ? Self.lines[line] : nil }
}

/// Şifrelenip röleye konan, iki tarafın ortak gördüğü her şey.
public struct DuelState: Codable, Sendable, Equatable {
    public enum ReadError: Error, Equatable { case needsUpdate, damaged }
    static let currentVersion = 1

    var version = DuelState.currentVersion
    public internal(set) var players: [DuelPlayer] = []
    public internal(set) var game: DuelGame?
    /// Rövanş isteyen oyuncu
    public internal(set) var rematch: String?
    public internal(set) var wins: [String: Int] = [:]
    public internal(set) var draws = 0
    public internal(set) var remarks: [String: DuelRemark] = [:]
    /// Masadan kalkan oyuncu
    public internal(set) var gone: String?

    private enum CodingKeys: String, CodingKey {
        case version = "v", players = "p", game = "g", rematch = "r", wins = "w", draws = "d", remarks = "l", gone = "x"
    }

    init() {}

    public init(data: Data) throws {
        struct Header: Decodable { var v: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { throw ReadError.damaged }
        guard header.v <= Self.currentVersion else { throw ReadError.needsUpdate }
        guard let state = try? JSONDecoder().decode(DuelState.self, from: data), state.isSound else { throw ReadError.damaged }
        self = state
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Kurallara uygun bir masadan çıkmış olabilir mi? Kimden geldiğine bakmaz; onu `isPlausible` sınar.
    var isSound: Bool {
        let ids = Set(players.map(\.id))
        func isKnown(_ id: String?) -> Bool { id.map(ids.contains) ?? true }
        guard version >= 1, players.count <= 2, ids.count == players.count,
              ids.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) } }),
              isKnown(gone), isKnown(rematch), wins.keys.allSatisfy(isKnown), remarks.keys.allSatisfy(isKnown),
              wins.values.allSatisfy(DuelLimits.score.contains), DuelLimits.score.contains(draws),
              remarks.values.allSatisfy({ DuelLimits.serials.contains($0.serial) && DuelLimits.lines.contains($0.line) }) else { return false }
        guard let table = game else { return players.count < 2 && rematch == nil && draws == 0 && wins.values.allSatisfy { $0 == 0 } }
        guard players.count == 2, isKnown(table.white), isKnown(table.drawOffer), table.offeredAt.keys.allSatisfy(isKnown),
              table.offeredAt.values.allSatisfy((0...DuelLimits.moves).contains),
              DuelLimits.games.contains(table.number), DuelLimits.times.contains(table.startedAt),
              table.moves.count <= DuelLimits.moves, let result = table.game.map(\.result) else { return false }
        return result != nil || (gone == nil && rematch == nil)
    }

    func isSeated(_ id: String) -> Bool { players.contains { $0.id == id } }
    func other(than id: String) -> DuelPlayer? { players.first { $0.id != id } }
}

// MARK: Eylemler

/// Oyuncunun yaptığı tek bir şey. Röle yazmayı geri çevirirse yeni halin üstüne yeniden uygulanır;
/// bu yüzden her eylem, zaten işlenmişse ya da anı geçmişse geçersiz sayılacak bilgiyi taşır.
enum DuelAction: Codable, Sendable, Equatable {
    /// `coin`: ikinci gelen buysa ilk oyunda beyaz kendisi mi. `at`: oyunun başlangıcı (ms)
    case join(nick: String, coin: Bool, at: Milliseconds)
    case move(game: Int, ply: Int, uci: String)
    case resign(game: Int)
    case offerDraw(game: Int, ply: Int)
    case answerDraw(game: Int, ply: Int, accept: Bool)
    case rematch(after: Int, at: Milliseconds)
    case say(DuelRemark)
    case leave
}

extension DuelState {
    /// Geçersiz ya da hiçbir şeyi değiştirmeyen eylemde nil.
    func applying(_ action: DuelAction, by me: String) -> DuelState? {
        var next = self
        if case .join(let nick, let coin, let at) = action {
            if let index = players.firstIndex(where: { $0.id == me }) {
                guard players[index].nick != nick else { return nil }
                next.players[index].nick = nick
                return next
            }
            guard players.count < 2, gone == nil else { return nil }
            let at = DuelLimits.time(at)
            next.players.append(DuelPlayer(id: me, nick: nick))
            if next.players.count == 2 {
                next.game = DuelGame(number: 1, white: coin ? me : next.players[0].id, startedAt: at)
            }
            return next
        }
        guard players.contains(where: { $0.id == me }), gone == nil else { return nil }

        /// Süren oyun
        func running(_ number: Int, ply: Int? = nil) -> (DuelGame, Game)? {
            guard let table = self.game, table.number == number, let game = table.game, game.result == nil,
                  ply == nil || ply == table.moves.count else { return nil }
            return (table, game)
        }

        switch action {
        case .join: return nil
        case .move(let number, let ply, let uci):
            guard ply < DuelLimits.moves, var (table, game) = running(number, ply: ply), game.position.sideToMove == table.color(of: me),
                  let move = Move(uci: uci), game.play(move) else { return nil }
            table.moves.append(uci)
            // Hamle, rakibin önerisini geri çevirmek demektir.
            if table.drawOffer != me { table.drawOffer = nil }
            next.game = table
        case .resign(let number):
            guard var (table, _) = running(number) else { return nil }
            table.declared = .resignation(winner: table.color(of: me).opposite)
            table.drawOffer = nil
            next.game = table
        case .offerDraw(let number, let ply):
            guard var (table, _) = running(number, ply: ply), table.canOfferDraw(by: me) else { return nil }
            table.drawOffer = me
            table.offeredAt[me] = ply
            next.game = table
        case .answerDraw(let number, let ply, let accept):
            guard var (table, _) = running(number, ply: ply), let offer = table.drawOffer, offer != me else { return nil }
            table.drawOffer = nil
            if accept { table.declared = .draw(.agreement) }
            next.game = table
        case .rematch(let number, let at):
            guard let table = game, table.number == number, table.game?.result != nil, rematch != me,
                  let other = other(than: me) else { return nil }
            if rematch == other.id {
                next.rematch = nil
                next.game = DuelGame(number: number.adding(1), white: table.white == me ? other.id : me, startedAt: DuelLimits.time(at))
            } else {
                next.rematch = me
            }
        case .say(let remark):
            guard remark.text != nil, DuelLimits.serials.contains(remark.serial),
                  remark.serial > remarks[me]?.serial ?? 0 else { return nil }
            next.remarks[me] = remark
        case .leave:
            if let number = game?.number, let resigned = applying(.resign(game: number), by: me) { next = resigned }
            next.gone = me
            next.rematch = nil
            // Terk zaten skora işlendi.
            return next
        }
        next.countResult(since: self)
        return next
    }

    /// Bu eylemle biten oyunu skora işler.
    private mutating func countResult(since old: DuelState) {
        guard let table = game, let result = table.game?.result, old.game?.number == table.number, old.game?.game?.result == nil else { return }
        count(result, in: table)
    }

    fileprivate mutating func count(_ result: GameResult, in table: DuelGame) {
        guard let winner = result.winner else { draws = draws.adding(1); return }
        guard let id = players.first(where: { table.color(of: $0.id) == winner })?.id else { return }
        wins[id] = (wins[id] ?? 0).adding(1)
    }

    func hasSameScore(as other: DuelState) -> Bool {
        draws == other.draws && players.allSatisfy { wins[$0.id] ?? 0 == other.wins[$0.id] ?? 0 }
    }
}

// MARK: Denetim

/// Rakip (ya da kodu ele geçiren) bizim adımıza oynayamaz, konuşamaz, öneremez, kabul edemez, terk edemez; skoru ve geçmişi değiştiremez.
///
/// Yazmamız hep bilinen halin üstüne bekleyen eylemlerin tümünü koyar. Onayı kaybolmuş olabileceğinden, dürüst bir hal
/// "bilinen hal + bekleyen eylemlerimizin ilk n tanesi" noktalarından birinden yalnız rakibin eylemleriyle doğmuş olmalıdır.
extension DuelState {
    /// `mine`: gönderilmiş ama onayı gelmemiş olabilecek eylemlerimiz
    func isPlausible(after known: DuelState, me: String, mine: [DuelAction]) -> Bool { origin(after: known, me: me, mine: mine) != nil }

    /// Bu halin rakibin eylemlerinden önceki, bizim bildiğimiz çıkış noktası. Yoksa nil.
    func origin(after known: DuelState, me: String, mine: [DuelAction]) -> DuelState? {
        known.steps(mine, by: me).first { isReachable(from: $0, me: me) }
    }

    /// Kendisi ve eylemler sırayla işlendikçe aldığı haller
    private func steps(_ actions: [DuelAction], by me: String) -> [DuelState] {
        var steps = [self]
        for action in actions {
            if let next = steps[steps.count - 1].applying(action, by: me) { steps.append(next) }
        }
        return steps
    }

    /// `old`dan buraya yalnız rakibin eylemleriyle gelinebilir mi?
    private func isReachable(from old: DuelState, me: String) -> Bool {
        // Oturmadığımız masada olup bitenler bizi bağlamaz.
        guard old.isSeated(me) else { return !isSeated(me) }
        guard players.count >= old.players.count, zip(players, old.players).allSatisfy({ $0.id == $1.id && ($0.id != me || $0.nick == $1.nick) }),
              remarks[me] == old.remarks[me] else { return false }
        guard let rival = other(than: me)?.id else { return self == old }
        // Rakibin adı ve lafı kendisinindir, ne yazdıysa odur.
        if old.gone != nil {
            return gone == old.gone && game == old.game && rematch == old.rematch && hasSameScore(as: old)
        }
        guard gone == nil || gone == rival, let new = game else { return false }

        var past = old
        if let last = old.game {
            if old.rematch == me, new.number == last.number.adding(1), last.game?.result != nil {
                past.game = DuelGame(number: new.number, white: last.white == me ? rival : me, startedAt: new.startedAt)
                past.rematch = nil
            }
        } else {
            // Rakip şimdi oturdu.
            past.game = DuelGame(number: 1, white: new.white, startedAt: new.startedAt)
        }
        guard let table = past.game, new.number == table.number, new.white == table.white, new.startedAt == table.startedAt,
              new.moves.starts(with: table.moves), let start = table.game, let result = new.game.map(\.result) else { return false }

        if start.result != nil {
            guard new.moves == table.moves, new.declared == table.declared, hasSameScore(as: past) else { return false }
            return rematch == past.rematch || (rematch == nil && gone == rival) || (rematch == rival && past.rematch == nil)
        }
        guard new.offeredAt[me] == table.offeredAt[me] else { return false }
        let played = new.moves.count - table.moves.count
        guard played == 0 || (played == 1 && start.position.sideToMove != table.color(of: me)) else { return false }
        let offered = new.offeredAt[rival]
        let hasNewOffer = offered != table.offeredAt[rival]
        if hasNewOffer {
            guard let offered, offered >= 2, (table.moves.count...new.moves.count).contains(offered),
                  table.offeredAt[rival].map({ $0 <= offered - DuelGame.drawOfferGap }) ?? true else { return false }
        }
        switch new.drawOffer {
        case nil: break
        case me?: guard table.drawOffer == me, played == 0, new.declared == nil else { return false }
        default: guard hasNewOffer || table.drawOffer == rival else { return false }
        }
        switch new.declared {
        case nil: break
        case .resignation(table.color(of: me))?: break
        case .draw(.agreement)?: guard table.drawOffer == me, played == 0 else { return false }
        default: return false
        }
        if let result { past.count(result, in: new) }
        guard hasSameScore(as: past), rematch != me else { return false }
        return result != nil || (rematch == nil && gone == nil)
    }

    // MARK: Silinen oda

    /// Röle kaydı silinince masayı, geride kalmış ya da bizden habersiz eylemleri olan rakip yeniden kurmuş olabilir. Bu hal bizim
    /// bildiğimizdir; rakibinkini onunla birleştirir. Bize ait hiçbir şey ve biten oyunun sonucu değişmez, rakibin yalnız
    /// kendi adına yapabildikleri alınır. Birleşmeyen (uydurma) halde nil.
    /// `yields`: odayı biz yeniden kurmuştuk ve rakip henüz yazmamıştı. Geride kalan biz olabiliriz; bir hamlelik fark kabul edilir.
    func merged(with theirs: DuelState, me: String, mine: [DuelAction], yields: Bool, at: Milliseconds) -> DuelState? {
        guard isSeated(me) else { return joined(to: theirs, me: me, mine: mine) }
        guard zip(players, theirs.players).allSatisfy({ $0.id == $1.id }) else { return nil }
        // Rakibin kopyasında yalnız adlar, laflar ya da önerimizin kaydı eskiyse onları yerine koymak yeter.
        for step in steps(mine, by: me) {
            let state = theirs.restoring(step, me: me)
            if state.isReachable(from: step, me: me) { return state }
        }
        guard let rival = theirs.other(than: me)?.id, isSeated(rival) else { return theirs.isSeated(me) ? self : nil }
        if yields, case let restored = theirs.restoring(self, me: me), restored.isBranch(of: self, me: me) { return restored }

        var next = self
        next.copyNick(of: rival, from: theirs)
        next.remarks[rival] = theirs.remarks[rival]
        if let new = theirs.game, new.number >= game?.number ?? 0 {
            guard next.absorb(new, of: theirs, me: me, rival: rival, at: at) else { return nil }
        }
        if gone == nil, theirs.gone == rival, let left = next.applying(.leave, by: rival) { next = left }
        return next
    }

    /// Kendi adımızı, lafımızı ve önerimizin kaydını `known`dakiyle değiştirir.
    private func restoring(_ known: DuelState, me: String) -> DuelState {
        var next = self
        next.copyNick(of: me, from: known)
        next.remarks[me] = known.remarks[me]
        if next.game?.number == known.game?.number { next.game?.offeredAt[me] = known.game?.offeredAt[me] }
        return next
    }

    /// Daha yeni kaydımız yokken, rakibin eski davetimizle kurduğu masa. Oturuşumuz bekleyen eylemlerin başındadır;
    /// rölede bize ait görünen ad ve laf eski bir bağlantıdan kalmış olabilir.
    private func joined(to theirs: DuelState, me: String, mine: [DuelAction]) -> DuelState? {
        guard let seat = theirs.players.firstIndex(where: { $0.id == me }) else { return nil }
        var start = DuelState()
        start.players = Array(theirs.players.prefix(seat))
        return start.steps(mine, by: me).lazy.filter { $0.isSeated(me) }
            .map { (step: $0, state: theirs.restoring($0, me: me)) }
            .first { $0.state.isReachable(from: $0.step, me: me) }?.state
    }

    private mutating func copyNick(of id: String, from other: DuelState) {
        guard let index = players.firstIndex(where: { $0.id == id }), let source = other.players.first(where: { $0.id == id }) else { return }
        players[index].nick = source.nick
    }

    /// Aynı oyunun rakip hamlesiyle ötesi ya da istediğimiz rövanş mı? Oyunun nasıl bittiğinde iki kopya ayrılabilir.
    private func isBranch(of known: DuelState, me: String) -> Bool {
        guard let new = game, let old = known.game, let start = old.game,
              known.gone == nil ? gone != me : gone == known.gone else { return false }
        let played = new.moves.count - old.moves.count, ends = new.number == old.number ? 1 : 2
        guard draws.adding(-known.draws) <= ends, players.allSatisfy({ (wins[$0.id] ?? 0).adding(-(known.wins[$0.id] ?? 0)) <= ends }) else { return false }
        if new.number != old.number {
            return known.rematch == me && new.number == old.number.adding(1) && new.white != old.white
                && (new.moves.isEmpty || (new.moves.count == 1 && new.white != me))
        }
        guard rematch != me || known.rematch == me, new.drawOffer != me || old.drawOffer == me else { return false }
        return new.white == old.white && new.startedAt == old.startedAt && new.moves.starts(with: old.moves)
            && (played == 0 || (played == 1 && start.position.sideToMove != old.color(of: me)))
    }

    /// Rakibin kopyasındaki aynı numaralı oyundan onun kararlarını alır. Uydurma ise false.
    private mutating func absorb(_ new: DuelGame, of theirs: DuelState, me: String, rival: String, at: Milliseconds) -> Bool {
        guard let table = game, new.number == table.number, new.white == table.white, new.startedAt == table.startedAt,
              let start = table.game, let theirResult = new.game.map(\.result) else { return false }
        let extra = new.moves.count - table.moves.count
        // Bizim bilmediğimiz tek hamle, sırası gelmiş rakibinki olabilir.
        guard extra <= 0 ? table.moves.starts(with: new.moves)
            : extra == 1 && new.moves.starts(with: table.moves) && start.position.sideToMove != table.color(of: me) else { return false }
        guard gone != nil || theirs.rematch != me || rematch == me else { return false }

        /// Rakibin kopyasındaki oyunu, skoru burada sayarak alır.
        func adopt(from base: DuelState) -> DuelState {
            var next = base
            next.game = new
            next.game?.offeredAt[me] = table.offeredAt[me]
            if let theirResult { next.count(theirResult, in: new) }
            return next
        }
        if start.result == nil {
            switch new.declared {
            case .resignation(table.color(of: me))?:
                self = adopt(from: self)
            case .draw(.agreement)? where table.drawOffer == me:
                self = adopt(from: self)
            case nil where theirResult == nil && extra <= 0:
                guard new.drawOffer != me || table.drawOffer == me || extra < 0 else { return false }
                guard let ply = new.offeredAt[rival], ply > table.offeredAt[rival] ?? 0 else { return true }
                game?.offeredAt[rival] = ply
                if extra == 0, new.drawOffer == rival, table.drawOffer == nil { game?.drawOffer = rival }
            default: return false
            }
            return true
        }
        if gone == nil, extra == 1, new.declared == nil, table.declared != nil {
            if theirResult == nil {
                // Biz bitirirken rakip bir hamle daha yapmış; sonuç durur.
                game?.moves = new.moves
            } else if case .resignation? = table.declared, theirResult?.winner != table.color(of: me) {
                // Terk ettiğimiz oyunu rakip son hamlesiyle zaten bitirmiş.
                var before = self
                before.wins[rival] = (wins[rival] ?? 0).adding(-1)
                self = adopt(from: before)
            }
        }
        if theirs.rematch == rival, let asked = applying(.rematch(after: table.number, at: at), by: rival) { self = asked }
        return true
    }
}
