import ChessCore
import Foundation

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
        if let range = source.range(of: Self.prefix, options: .backwards) {
            source = source[range.upperBound...]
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
    public var startedAt: Int

    private enum CodingKeys: String, CodingKey {
        case number = "n", white = "w", moves = "m", declared = "d", drawOffer = "o", offeredAt = "a", startedAt = "s"
    }

    func color(of id: String) -> PieceColor { id == white ? .white : .black }
    /// Hamleler yasal değilse nil
    var game: Game? {
        guard let game = Game(startFEN: Position.startFEN, uciMoves: moves, declared: declared), game.moves.count == moves.count else { return nil }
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

    private var isSound: Bool {
        guard players.count <= 2, Set(players.map(\.id)).count == players.count else { return false }
        guard let game else { return true }
        return players.count == 2 && players.contains { $0.id == game.white } && game.number > 0
            && game.moves.count <= 1200 && game.game != nil
    }

    func other(than id: String) -> DuelPlayer? { players.first { $0.id != id } }
}

// MARK: Eylemler

/// Oyuncunun yaptığı tek bir şey. Röle yazmayı geri çevirirse yeni halin üstüne yeniden uygulanır;
/// bu yüzden her eylem, zaten işlenmişse ya da anı geçmişse geçersiz sayılacak bilgiyi taşır.
enum DuelAction: Codable, Sendable, Equatable {
    /// `coin`: ikinci gelen buysa ilk oyunda beyaz kendisi mi. `at`: oyunun başlangıcı (ms)
    case join(nick: String, coin: Bool, at: Int)
    case move(game: Int, ply: Int, uci: String)
    case resign(game: Int)
    case offerDraw(game: Int, ply: Int)
    case answerDraw(game: Int, ply: Int, accept: Bool)
    case rematch(after: Int, at: Int)
    case say(DuelRemark)
    case leave
}

extension DuelState {
    static let drawOfferGap = 10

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
            guard var (table, game) = running(number, ply: ply), game.position.sideToMove == table.color(of: me),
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
            guard var (table, _) = running(number, ply: ply), table.drawOffer == nil, ply >= 2,
                  table.offeredAt[me].map({ ply - $0 >= Self.drawOfferGap }) ?? true else { return nil }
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
                next.game = DuelGame(number: number + 1, white: table.white == me ? other.id : me, startedAt: at)
            } else {
                next.rematch = me
            }
        case .say(let remark):
            guard remark.text != nil, remark.serial > remarks[me]?.serial ?? 0 else { return nil }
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
        guard let winner = result.winner else { draws += 1; return }
        guard let id = players.first(where: { table.color(of: $0.id) == winner })?.id else { return }
        wins[id, default: 0] += 1
    }
}

// MARK: Denetim

extension DuelState {
    /// Uzaktan gelen hal, bilinen halden kurallara uygun biçimde doğmuş olabilir mi?
    /// Rakibin (ya da kodu ele geçirenin) bizim adımıza oynamasını, terk etmesini ve geçmişi değiştirmesini engeller.
    /// `mine`: gönderilmiş ama onayı gelmemiş olabilecek eylemlerimiz
    func isPlausible(after known: DuelState, me: String, mine: [DuelAction]) -> Bool {
        guard players.count >= known.players.count, zip(players, known.players).allSatisfy({ $0.id == $1.id }) else { return false }
        if gone == me, known.gone != me, !mine.contains(.leave) { return false }
        if let gone = known.gone, gone != self.gone { return false }
        guard let old = known.game else { return true }
        guard let new = game else { return false }
        let oldResult = old.game?.result
        if new.number != old.number {
            let iAsked = known.rematch == me || mine.contains { if case .rematch(old.number, _) = $0 { return true } else { return false } }
            // Oyunu bitiren hamlemizin onayı yolda kaybolmuş olabilir.
            let isOver = mine.reduce(known) { $0.applying($1, by: me) ?? $0 }.game?.game?.result != nil
            guard new.number == old.number + 1, isOver, iAsked, new.white != old.white else { return false }
            return new.isMine(since: 0, me: me, mine: mine, offered: false)
        }
        guard new.white == old.white, new.moves.starts(with: old.moves) else { return false }
        if oldResult != nil { return new.moves == old.moves && new.declared == old.declared }
        return new.isMine(since: old.moves.count, me: me, mine: mine, offered: old.drawOffer == me)
    }
}

extension DuelState {
    /// Bildiğimizin geçmişteki hali mi? Röle kaydı silinip karşı taraf eski kopyasını koymuş olabilir; o zaman bizimki yeniden yazılır.
    func isEarlier(than known: DuelState) -> Bool {
        guard players.count <= known.players.count, zip(players, known.players).allSatisfy({ $0.id == $1.id }),
              gone == nil || gone == known.gone, let current = known.game else { return false }
        guard let past = game else { return true }
        if past.number != current.number { return past.number < current.number }
        guard past.white == current.white, current.moves.starts(with: past.moves) else { return false }
        if past.moves.count == current.moves.count { return past.declared == nil && current.declared != nil }
        return past.declared == nil
    }
}

private extension DuelGame {
    /// `since`ten beri bize ait her hamle ve karar gerçekten bizden mi çıktı
    func isMine(since: Int, me: String, mine: [DuelAction], offered: Bool) -> Bool {
        let myParity = color(of: me) == .white ? 0 : 1
        for ply in since..<max(since, moves.count) where ply % 2 == myParity {
            guard mine.contains(.move(game: number, ply: ply, uci: moves[ply])) else { return false }
        }
        switch declared {
        case nil: return true
        case .resignation(let winner)?:
            return winner == color(of: me) || mine.contains(.resign(game: number)) || mine.contains(.leave)
        case .draw(.agreement)?:
            return offered || mine.contains { action in
                switch action {
                case .offerDraw(number, _), .answerDraw(number, _, true): return true
                default: return false
                }
            }
        // Mat ve pat tahtadan okunur, beyan edilmez.
        default: return false
        }
    }
}
