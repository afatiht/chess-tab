import ChessCore
#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// Senkronun ağdan ve şifrelemeden bağımsız çekirdeği: anahtar, taşınan içerik, birleştirme, röle iletileri.

/// Karıştırılması zor 32 harf (Crockford): I, L, O ve U yoktur.
enum Base32 {
    static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    static func random(_ count: Int) -> String {
        var generator = SystemRandomNumberGenerator()
        return String((0..<count).map { _ in alphabet[Int.random(in: 0..<32, using: &generator)] })
    }

    /// Elle yazarken karışan harfler: O → 0, I ve L → 1.
    static func value(of character: Character) -> UInt8? {
        let plain: Character = character == "O" ? "0" : "IİL".contains(character) ? "1" : character
        return alphabet.firstIndex(of: plain).map(UInt8.init)
    }

    static func bytes(from digits: some Sequence<UInt8>) -> [UInt8] {
        var bytes: [UInt8] = []
        var buffer = 0, bits = 0
        for digit in digits {
            buffer = (buffer << 5 | Int(digit)) & 0xFFF
            bits += 5
            if bits >= 8 { bits -= 8; bytes.append(UInt8(buffer >> bits & 0xFF)) }
        }
        return bytes
    }

    static func digits(from bytes: [UInt8]) -> [UInt8] {
        var digits: [UInt8] = []
        var buffer = 0, bits = 0
        for byte in bytes {
            buffer = (buffer << 8 | Int(byte)) & 0xFFFF
            bits += 8
            while bits >= 5 { bits -= 5; digits.append(UInt8(buffer >> bits & 31)) }
        }
        return digits
    }

    /// CRC-32'nin 20 biti: tek harf yanlışını ve yer değiştirmeyi yakalar.
    static func checksum(_ bytes: [UInt8]) -> [UInt8] {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc >> 1 ^ (crc & 1 == 1 ? 0xEDB8_8320 : 0) }
        }
        return (0..<4).map { UInt8(~crc >> UInt32(15 - 5 * $0) & 31) }
    }
}

// MARK: Anahtar

/// Odaya giriş ve şifreleme anahtarlarının türetildiği 160 rastgele bit.
public struct SyncKey: Hashable, Sendable {
    public enum ParseError: Error, Equatable { case badLength(Int), badCharacter(Character), badChecksum }

    public let bytes: [UInt8]

    public init() {
        var generator = SystemRandomNumberGenerator()
        bytes = (0..<20).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    }

    /// Büyük/küçük harf, boşluk ve tire fark etmez; O → 0, I ve L → 1 okunur.
    public init(parsing text: String) throws {
        var digits: [UInt8] = []
        for character in text.uppercased() where character.isLetter || character.isNumber {
            guard let value = Base32.value(of: character) else { throw ParseError.badCharacter(character) }
            digits.append(value)
        }
        // "CT" öneki de alfabenin harfleridir; yalnız uzunluk onu ele verir.
        if digits.count == 38, digits[0] == 12, digits[1] == 26 { digits.removeFirst(2) }
        guard digits.count == 36 else { throw ParseError.badLength(digits.count) }
        let bytes = Base32.bytes(from: digits.prefix(32))
        guard Base32.checksum(bytes) == Array(digits.suffix(4)) else { throw ParseError.badChecksum }
        self.bytes = bytes
    }

    /// "CT-XXXX-XXXX-…": dokuz dörtlü, sonuncusu denetim.
    public var text: String {
        let letters = (Base32.digits(from: bytes) + Base32.checksum(bytes)).map { Base32.alphabet[Int($0)] }
        return "CT-" + stride(from: 0, to: 36, by: 4).map { String(letters[$0..<$0 + 4]) }.joined(separator: "-")
    }
}

extension SyncKey.ParseError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .badLength(let count):
            return count == 0 ? "Diğer cihazındaki anahtarı buraya yapıştır." : "Anahtar eksik ya da fazla: CT’den sonra 36 harf ve rakam olmalı."
        case .badCharacter(let character): return "Anahtarda “\(character)” olamaz. Yeniden bak."
        case .badChecksum: return "Anahtarda bir yanlışlık var. Harfleri yeniden denetle."
        }
    }
}

/// Anahtarın diskteki yeri. Varlığı senkronun açık olduğu anlamına gelir; yalnız kullanıcı okuyabilir (0600).
public struct SyncKeyFile: Sendable {
    let url: URL

    public init(directory: URL? = nil) {
        url = (directory ?? StateFile.defaultDirectory).appendingPathComponent("sync-key")
    }

    public func load() -> SyncKey? {
        Disk.read(url).flatMap { try? SyncKey(parsing: String(decoding: $0, as: UTF8.self)) }
    }

    public func save(_ key: SyncKey) throws {
        try Disk.writePrivately(Data(key.text.utf8), to: url)
    }

    public func delete() throws {
        if Disk.read(url) != nil { try Disk.remove(url) }
    }
}

// MARK: Maç

/// Anlam taşıyan en büyük an (yaklaşık 5138 yılı). Dışarıdan gelen sayılar bununla sınırlanır; toplama hiç taşmaz.
let latestInstant: Milliseconds = 100_000_000_000_000

func milliseconds(_ date: Date) -> Milliseconds {
    let value = (date.timeIntervalSince1970 * 1000).rounded()
    return value.isNaN ? 0 : Milliseconds(min(max(value, 0), Double(latestInstant)))
}

/// Değişikliklerin kimliği. Yalnız rakip cevabı olan değişiklikler yarışta sessizce bırakılabilir.
/// `start` yeni maçın, `help` ipucu ve geri almanın izidir.
enum EditKind: String {
    case player = "p", reply = "r", join = "j", start = "n", help = "h"
    func newID() -> String { rawValue + Base32.random(7) }
}

/// Mac'ler arasında taşınan maç. `trail`, bu hale gelirken yapılmış değişikliklerin sıralı kimlikleridir
/// (geri alma ve yeni oyun da bir değişikliktir); bir maçın ötekinden türeyip türemediği buradan anlaşılır.
public struct SyncGame: Codable, Sendable, Equatable {
    static let trailLimit = 120

    public var id: String
    public var startFEN: String
    /// UCI
    public var moves: [String]
    public var declared: GameResult?
    public var playerColor: PieceColor
    public var opponentID: String
    public var reviews: [Int: MoveReview]
    /// 1970'ten beri milisaniye
    public var startedAt: Milliseconds
    public var updatedAt: Milliseconds
    /// Son değişikliği yapan cihaz: sıra rakipteyse cevabı o hesaplar.
    public var writer: String
    public var trail: [String]

    var edit: String { trail.last ?? "" }

    /// İzde görünen, bu maçta alınmış yardımlar
    var helpCount: Int {
        let start = trail.lastIndex { $0.hasPrefix(EditKind.start.rawValue) } ?? 0
        return trail[start...].filter { $0.hasPrefix(EditKind.help.rawValue) }.count
    }

    private enum CodingKeys: String, CodingKey {
        case id = "i", startFEN = "f", moves = "m", declared = "d", playerColor = "c", opponentID = "o", reviews = "r"
        case startedAt = "s", updatedAt = "u", writer = "w", trail = "t"
    }
}

/// Dizi olarak yazılan koç yorumu; yük küçük kalır.
private struct PackedReview: Codable {
    var index: Int
    var review: MoveReview

    init(index: Int, review: MoveReview) { self.index = index; self.review = review }

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(index)
        try c.encode(review.quality)
        try c.encode(Int((review.loss * 10).rounded()))
        try c.encode(review.bestUCI ?? "")
        try c.encode(review.bestSAN ?? "")
        try c.encode(review.comment)
        try c.encode(review.evaluation)
        // Sonda ve isteğe bağlı: eski sürümler ilk yedi alanı okur, gerisine bakmaz.
        if let detail = review.detail, !detail.isEmpty { try c.encode(detail) }
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        index = try c.decode(Int.self)
        let quality = try c.decode(MoveQuality.self), loss = min(max(try c.decode(Int.self), 0), 1000)
        let uci = try c.decode(String.self), san = try c.decode(String.self)
        review = MoveReview(quality: quality, loss: Double(loss) / 10, bestUCI: uci.isEmpty ? nil : uci, bestSAN: san.isEmpty ? nil : san,
                            comment: try c.decode(String.self),
                            evaluation: min(max(try c.decode(Int.self), -1_000_000), 1_000_000))
        if !c.isAtEnd, case let detail = try c.decode(String.self), !detail.isEmpty { review.detail = detail }
    }
}

extension SyncGame {
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        if startFEN != Position.startFEN { try c.encode(startFEN, forKey: .startFEN) }
        try c.encode(moves.joined(separator: " "), forKey: .moves)
        try c.encodeIfPresent(declared, forKey: .declared)
        try c.encode(playerColor, forKey: .playerColor)
        try c.encode(opponentID, forKey: .opponentID)
        try c.encode(reviews.sorted { $0.key < $1.key }.map { PackedReview(index: $0.key, review: $0.value) }, forKey: .reviews)
        try c.encode(startedAt, forKey: .startedAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(writer, forKey: .writer)
        try c.encode(trail.joined(separator: " "), forKey: .trail)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func words(_ key: CodingKeys) throws -> [String] { try c.decode(String.self, forKey: key).split(separator: " ").map(String.init) }
        id = try c.decode(String.self, forKey: .id)
        startFEN = try c.decodeIfPresent(String.self, forKey: .startFEN) ?? Position.startFEN
        moves = try words(.moves)
        declared = try c.decodeIfPresent(GameResult.self, forKey: .declared)
        playerColor = try c.decode(PieceColor.self, forKey: .playerColor)
        opponentID = try c.decode(String.self, forKey: .opponentID)
        let packed = try c.decode([PackedReview].self, forKey: .reviews)
        reviews = Dictionary(packed.map { ($0.index, $0.review) }, uniquingKeysWith: { $1 })
        startedAt = min(max(try c.decode(Milliseconds.self, forKey: .startedAt), 0), latestInstant)
        updatedAt = min(max(try c.decode(Milliseconds.self, forKey: .updatedAt), 0), latestInstant)
        writer = try c.decode(String.self, forKey: .writer)
        trail = try words(.trail)
        guard !trail.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .trail, in: c, debugDescription: "Boş iz")
        }
    }

    init(_ match: Match) {
        id = match.id
        startFEN = match.game.startFEN
        moves = match.game.moves.map(\.uci)
        declared = match.game.declared
        playerColor = match.playerColor
        opponentID = match.opponentID
        reviews = match.reviews.mapValues {
            var review = $0
            review.loss = Double(Int((review.loss * 10).rounded())) / 10
            return review
        }
        startedAt = milliseconds(match.startedAt)
        updatedAt = match.updatedAt
        writer = match.writer
        trail = match.trail
    }

    /// Hamleler baştan sona yasal değilse ya da rakip bu sürümde yoksa nil.
    var match: Match? {
        guard Opponent.all.contains(where: { $0.id == opponentID }),
              let game = Game(startFEN: startFEN, uciMoves: moves, declared: declared), game.moves.count == moves.count else { return nil }
        var match = Match(game: game, playerColor: playerColor, opponentID: opponentID,
                          startedAt: Date(timeIntervalSince1970: Double(startedAt) / 1000))
        match.id = id
        match.trail = trail
        match.updatedAt = updatedAt
        match.writer = writer
        match.helpCount = helpCount
        match.reviews = reviews.filter { moves.indices.contains($0.key) }
        return match
    }

    /// Oyuncu bu maçta henüz hiçbir şey yapmadı.
    var isUntouched: Bool {
        // Siyahla başlayan oyunda bilgisayarın ilk hamlesi oyuncunun emeği değildir.
        let startsWithWhite = startFEN.split(separator: " ").dropFirst().first != "b"
        let playerIsFirst = startsWithWhite == (playerColor == .white)
        return declared == nil && moves.count < (playerIsFirst ? 1 : 2)
    }

    var isFinished: Bool { declared != nil || match?.game.result != nil }

    func descends(from other: SyncGame) -> Bool { trail.contains(other.edit) }

    /// Aynı hamlelere ait koç yorumlarını birleştirir. Sonuç, birleştirme sırasından bağımsızdır.
    func absorbingReviews(of other: SyncGame) -> SyncGame {
        guard other.id == id, other.startFEN == startFEN else { return self }
        let shared = zip(moves, other.moves).prefix { $0 == $1 }.count
        var merged = self
        for (index, theirs) in other.reviews where index < shared {
            guard let mine = merged.reviews[index] else { merged.reviews[index] = theirs; continue }
            func rank(_ r: MoveReview) -> (Int, String, String, Double, Int) {
                (r.comment.isEmpty ? 0 : 1, r.comment, r.detail ?? "", r.loss, r.evaluation)
            }
            if rank(theirs) > rank(mine) { merged.reviews[index] = theirs }
        }
        return merged
    }

    /// İki izi de kapsayan yeni bir iz: iki taraftan da ileri sarılabilir.
    func joined(with other: SyncGame) -> SyncGame {
        let half = Self.trailLimit / 2 - 1
        let theirs = other.trail.suffix(half), mine = trail.suffix(half).filter { !theirs.contains($0) }
        var game = self
        game.trail = theirs + mine + [EditKind.join.newID()]
        return game
    }
}

// MARK: Birleştirme

enum SyncMerge {
    enum Verdict: Equatable {
        case same
        /// Uzaktaki alınır.
        case remote
        /// Buradaki kalır; `join` ise ötekinin yerini aldığı izde görünmelidir.
        case local(join: Bool)
        case conflict
    }

    /// `base`: iki tarafın en son aynı olduğu bilinen değişiklik (iz kısaltılmışsa gerekir).
    static func verdict(local: SyncGame, remote: SyncGame, base: String?) -> Verdict {
        if local.edit == remote.edit { return .same }
        if local.descends(from: remote) || base == remote.edit { return .local(join: false) }
        if remote.descends(from: local) || base == local.edit { return .remote }

        // İkisi de değişmiş.
        let isSameGame = local.id == remote.id
        if isSameGame, local.startFEN == remote.startFEN, local.moves == remote.moves, local.declared == remote.declared { return .remote }
        if onlyReplies(in: local, since: remote) { return .remote }
        if onlyReplies(in: remote, since: local) { return .local(join: true) }
        if local.isUntouched { return .remote }
        if remote.isUntouched { return .local(join: true) }
        guard !isSameGame else { return .conflict }
        // Biten oyun defterde yaşar; süren oyun masada kalır.
        switch (local.isFinished, remote.isFinished) {
        case (true, false): return .remote
        case (false, true): return .local(join: true)
        case (true, true): return remote.updatedAt >= local.updatedAt ? .remote : .local(join: true)
        case (false, false): return .conflict
        }
    }

    /// Ortak noktadan beri yalnız bilgisayar mı oynadı (iki Mac aynı cevabı ayrı ayrı hesaplamış olabilir)
    private static func onlyReplies(in game: SyncGame, since other: SyncGame) -> Bool {
        let known = Set(other.trail)
        guard let last = game.trail.lastIndex(where: known.contains) else { return false }
        return game.trail[(last + 1)...].allSatisfy { $0.hasPrefix(EditKind.reply.rawValue) }
    }
}

// MARK: Yük

/// Şifrelenip röleye konan her şey. Yarım bulmaca ve arayüz ayarları taşınmaz.
public struct SyncPayload: Codable, Sendable, Equatable {
    public enum ReadError: Error, Equatable { case needsUpdate, damaged }

    static let currentVersion = 1
    static let sizeLimit = 60_000
    /// Geçmişten taşınan en yeni maçlar; yer daralınca en az `leastHistory` kadarı kalır.
    static let mostHistory = 200, leastHistory = 40

    var version = SyncPayload.currentVersion
    public var game: SyncGame
    public var ledger: SyncLedger

    private enum CodingKeys: String, CodingKey { case version = "v", game, ledger }

    init(game: SyncGame, ledger: SyncLedger) { self.game = game; self.ledger = ledger }

    public init(data: Data) throws {
        struct Header: Decodable { var v: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { throw ReadError.damaged }
        guard header.v <= Self.currentVersion else { throw ReadError.needsUpdate }
        guard let payload = try? JSONDecoder().decode(SyncPayload.self, from: data) else { throw ReadError.damaged }
        self = payload
    }

    public func encoded() throws -> Data { try Self.encoder.encode(self) }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    /// Sınıra sığan hali. Önce geçmişin en eski maçları, sonra koç yorumları azalır; yine sığmazsa nil.
    /// İki taraf aynı defteri ve maçı biliyorsa aynı sonucu bulur, yoksa birbirlerinin yazdığını sonsuza dek düzeltirlerdi.
    func fitted(to limit: Int = SyncPayload.sizeLimit) -> SyncPayload? {
        var whole = self
        whole.ledger.history = ledger.history.newest(Self.mostHistory)
        guard let size = try? whole.encoded().count else { return nil }
        if size <= limit { return whole }

        // Her maçın yükteki payı: kendisi ve ayıracı
        let encoder = Self.encoder
        let games = whole.ledger.history.newestFirst.map { ($0.key, $0.value, ((try? encoder.encode([$0.key: $0.value]).count) ?? 0) - 1) }
        let least = games.prefix(Self.leastHistory).reduce(0) { $0 + $1.2 }
        var bare = self
        bare.ledger.history = [:]
        guard var payload = bare.withFewerReviews(limit: limit - least) ?? bare.withFewerReviews(limit: limit),
              let used = try? payload.encoded().count else { return nil }
        var room = limit - used
        for (id, entry, size) in games {
            room -= size
            guard room >= 0 else { break }
            payload.ledger.history[id] = entry
        }
        return payload
    }

    /// Önce en eski koç yorumlarının ayrıntılı metni, sonra kısa metni, en son yorumların kendisi düşer.
    private func withFewerReviews(limit: Int) -> SyncPayload? {
        var payload = self
        while let size = try? payload.encoded().count {
            if size <= limit { return payload }
            var excess = size - limit
            let order = payload.game.reviews.keys.sorted()
            guard !order.isEmpty else { return nil }
            let detailed = order.filter { payload.game.reviews[$0]?.detail != nil }
            for index in detailed where excess > 0 {
                excess -= payload.game.reviews[index]?.detail?.utf8.count ?? 0
                payload.game.reviews[index]?.detail = nil
            }
            guard detailed.isEmpty else { continue }
            let written = order.filter { payload.game.reviews[$0]?.comment.isEmpty == false }
            for index in written where excess > 0 {
                excess -= payload.game.reviews[index]?.comment.utf8.count ?? 0
                payload.game.reviews[index]?.comment = ""
            }
            guard written.isEmpty else { continue }
            for index in order where excess > 0 {
                payload.game.reviews[index] = nil
                excess -= 20
            }
        }
        return nil
    }
}

// MARK: Röle iletileri

public enum SyncMessage: Equatable, Sendable {
    /// `blob` nil: oda boş
    case state(rev: Int, blob: Data?)
    case conflict(rev: Int, blob: Data?)
    case ack(rev: Int)
    case peers(Int)
    case pong

    /// Tanınmayan ileti nil.
    public init?(text: String) {
        if text == "pong" { self = .pong; return }
        struct Wire: Decodable { var type: String; var rev: Int?; var blob: String?; var count: Int? }
        guard let wire = try? JSONDecoder().decode(Wire.self, from: Data(text.utf8)) else { return nil }
        switch (wire.type, wire.rev, wire.count) {
        case ("state", let rev?, _), ("conflict", let rev?, _):
            // Bozuk base64 "boş oda" sayılmaz; şifre çözülemez ve üstüne yazılmaz.
            let blob = wire.blob.map { Data(base64Encoded: $0) ?? Data() }
            self = wire.type == "state" ? .state(rev: rev, blob: blob) : .conflict(rev: rev, blob: blob)
        case ("ack", let rev?, _): self = .ack(rev: rev)
        case ("peers", _, let count?): self = .peers(count)
        default: return nil
        }
    }

    public static let ping = "ping"

    public static func put(base: Int, blob: Data) -> String {
        "{\"type\":\"put\",\"base\":\(base),\"blob\":\"\(blob.base64EncodedString())\"}"
    }
}
