#if os(WASI)
import FoundationEssentials
#else
import Foundation
#endif

// Mac'te ve web'de (WebAssembly) farklı olan ne varsa burada toplanır; oyunun geri kalanı platformu bilmez.

/// 1970'ten beri milisaniye. WebAssembly'de `Int` 32 bittir ve bu sayıya yetmez.
#if os(WASI)
public typealias Milliseconds = Int64
#else
public typealias Milliseconds = Int
#endif

extension Error {
    /// Oyuncuya gösterilecek açıklama
    public var explanation: String {
        #if os(WASI)
        return (self as? LocalizedError)?.errorDescription ?? "\(self)"
        #else
        return localizedDescription
        #endif
    }
}

/// Oyuncunun bulunduğu yerin takvimi
enum LocalTime {
    static func zone(at date: Date) -> TimeZone {
        #if os(WASI)
        return TimeZone(secondsFromGMT: WebHost.secondsFromGMT(date)) ?? .gmt
        #else
        return .current
        #endif
    }

    /// PGN'deki "2026.03.09" yazımı
    static func pgnDate(_ date: Date) -> String {
        let c = parts(of: date)
        return "\(padded(c.year, 4)).\(padded(c.month, 2)).\(padded(c.day, 2))"
    }

    private static let months = ["Oca", "Şub", "Mar", "Nis", "May", "Haz", "Tem", "Ağu", "Eyl", "Eki", "Kas", "Ara"]

    /// "28 Ara 21:40"; `year`dan başka yıldaysa "28 Ara 2025"
    static func stamp(_ date: Date, year: Int) -> String {
        let c = parts(of: date), day = "\(c.day ?? 1) \(months[((c.month ?? 1) - 1) % 12])"
        return c.year == year ? "\(day) \(padded(c.hour, 2)):\(padded(c.minute, 2))" : "\(day) \(c.year ?? 0)"
    }

    static func year(of date: Date) -> Int { parts(of: date).year ?? 0 }

    private static func parts(of date: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone(at: date)
        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }

    private static func padded(_ value: Int?, _ width: Int) -> String {
        let digits = String(value ?? 0)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}

#if !os(WASI)

/// Kayıt dosyaları
enum Disk {
    static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
    }

    static func read(_ url: URL) -> Data? { try? Data(contentsOf: url) }

    static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// Yalnız kullanıcının okuyabileceği dosya (0600). Hiçbir an başkasına açık görünmesin:
    /// önce kısıtlı kopya, sonra yerine taşıma.
    static func writePrivately(_ data: Data, to url: URL) throws {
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

    static func copy(_ url: URL, to other: URL) { try? FileManager.default.copyItem(at: url, to: other) }
    static func remove(_ url: URL) throws { try FileManager.default.removeItem(at: url) }
    static func names(in directory: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    }
    static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}

/// Kayıtları arka planda, istek sırasıyla yapar.
final class SaveQueue: Sendable {
    private let queue = DispatchQueue(label: "ChessTab.kayit", qos: .userInitiated)
    func async(_ work: @escaping @Sendable () -> Void) { queue.async(execute: work) }
    /// Sıradakilerin bitmesini bekler.
    func flush() { queue.sync {} }
}

#endif
