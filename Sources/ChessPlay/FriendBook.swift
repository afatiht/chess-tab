import Foundation

/// friends.json: takma ad ve masalar. Davet kodlarını da taşıdığından yalnız kullanıcı okuyabilir (0600).
public struct FriendBook: Codable, Sendable, Equatable {
    public var nick: String
    public var tables: [DuelRecord]

    public init(nick: String = Nickname.random(), tables: [DuelRecord] = []) { self.nick = nick; self.tables = tables }

    /// Bozuk bir masa diğerlerini götürmez.
    public init(from decoder: Decoder) throws {
        struct Lenient: Decodable {
            let record: DuelRecord?
            init(from decoder: Decoder) throws { record = try? DuelRecord(from: decoder) }
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nick = (try? c.decode(String.self, forKey: .nick)).flatMap(Nickname.clean) ?? Nickname.random()
        tables = ((try? c.decode([Lenient].self, forKey: .tables)) ?? []).compactMap(\.record)
    }
}

public struct FriendFile: Sendable {
    let url: URL
    public init(directory: URL? = nil) {
        url = (directory ?? StateFile.defaultDirectory).appendingPathComponent("friends.json")
    }

    /// Dosya yoksa yeni bir takma adla başlar.
    public func load() -> FriendBook {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(FriendBook.self, from: $0) } ?? FriendBook()
    }

    public func save(_ book: FriendBook) throws { try PrivateFile.write(JSONEncoder().encode(book), to: url) }
}

enum PrivateFile {
    /// Dosya hiçbir an başkasına açık görünmesin: önce kısıtlı kopya, sonra yerine taşıma.
    static func write(_ data: Data, to url: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let draft = url.appendingPathExtension(Base32.random(6))
        guard files.createFile(atPath: draft.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        guard rename(draft.path, url.path) == 0 else {
            try? files.removeItem(at: draft)
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
