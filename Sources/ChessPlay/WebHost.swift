#if os(WASI)
import FoundationEssentials

/// Web sayfasının oyuna sağladıkları. Sayfa açılırken, oyun kurulmadan önce atanır.
/// WebAssembly'de tek iş parçacığı olduğundan korunmaları gerekmez.
public enum WebHost {
    /// Tarayıcının kalıcı deposu
    nonisolated(unsafe) public static var read: (String) -> String? = { _ in nil }
    /// nil siler. Depo doluysa ya da kapalıysa false.
    nonisolated(unsafe) public static var write: (String, String?) -> Bool = { _, _ in false }
    nonisolated(unsafe) public static var names: () -> [String] = { [] }
    /// Oyuncunun saat diliminin o andaki farkı
    nonisolated(unsafe) public static var secondsFromGMT: (Date) -> Int = { _ in 0 }
    /// Aramayı yapan işçi: rakibin mi, JSON soru, vazgeçildi mi → JSON cevap
    nonisolated(unsafe) public static var ask: (Bool, String, @escaping () -> Bool) async -> String? = { _, _, _ in nil }
}

struct WebStorageError: LocalizedError {
    var errorDescription: String? { "tarayıcının deposu dolu ya da kapalı" }
}

/// Dosyaların yerine tarayıcı deposu; anahtar, dosyanın adıdır.
enum Disk {
    static var applicationSupport: URL { URL(filePath: "/") }
    static func read(_ url: URL) -> Data? { WebHost.read(url.lastPathComponent).map { Data($0.utf8) } }
    static func write(_ data: Data, to url: URL) throws {
        guard WebHost.write(url.lastPathComponent, String(decoding: data, as: UTF8.self)) else { throw WebStorageError() }
        // Depo değişiklik anı tutmaz; yalnız günlük yedeğinki sorulur.
        if url.lastPathComponent.contains("gunluk") {
            _ = WebHost.write(url.lastPathComponent + ".an", String(Date().timeIntervalSince1970))
        }
    }
    static func writePrivately(_ data: Data, to url: URL) throws { try write(data, to: url) }
    static func copy(_ url: URL, to other: URL) { if let data = read(url) { try? write(data, to: other) } }
    static func remove(_ url: URL) throws { _ = WebHost.write(url.lastPathComponent, nil) }
    static func names(in directory: URL) -> [String] { WebHost.names() }
    static func modificationDate(of url: URL) -> Date? {
        WebHost.read(url.lastPathComponent + ".an").flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    }
}

/// Arka arkaya gelen kayıtlardan yalnız sonuncusu, o anki iş bitince yazılır.
final class SaveQueue: @unchecked Sendable {
    private var work: (@Sendable () -> Void)?
    func async(_ work: @escaping @Sendable () -> Void) {
        let isWaiting = self.work != nil
        self.work = work
        if !isWaiting { Task { self.flush() } }
    }
    func flush() {
        let work = work
        self.work = nil
        work?()
    }
}

final class NSLock: @unchecked Sendable {
    func lock() {}
    func unlock() {}
}

/// `AppSettings`in kullandığı kadarıyla
public final class UserDefaults: @unchecked Sendable {
    public static let standard = UserDefaults()
    private var values: [String: String]
    private static let key = "ayarlar.json"

    init() {
        values = WebHost.read(Self.key).flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) } ?? [:]
    }

    func object(forKey key: String) -> String? { values[key] }
    func string(forKey key: String) -> String? { values[key] }
    func bool(forKey key: String) -> Bool { values[key] == "true" }
    func double(forKey key: String) -> Double { values[key].flatMap(Double.init) ?? 0 }
    func data(forKey key: String) -> Data? { values[key].map { Data($0.utf8) } }
    func set(_ value: String, forKey key: String) { store(value, key) }
    func set(_ value: Bool, forKey key: String) { store(String(value), key) }
    func set(_ value: Double, forKey key: String) { store(String(value), key) }
    func set(_ value: Data?, forKey key: String) { store(value.map { String(decoding: $0, as: UTF8.self) }, key) }

    private func store(_ value: String?, _ key: String) {
        values[key] = value
        guard let data = try? JSONEncoder().encode(values) else { return }
        _ = WebHost.write(Self.key, String(decoding: data, as: UTF8.self))
    }
}
#endif
