#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
        Disk.read(url).flatMap { try? JSONDecoder().decode(FriendBook.self, from: $0) } ?? FriendBook()
    }

    public func save(_ book: FriendBook) throws { try Disk.writePrivately(JSONEncoder().encode(book), to: url) }
}
