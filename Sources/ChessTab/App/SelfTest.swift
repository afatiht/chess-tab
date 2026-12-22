import ChessPlay
import Foundation

/// Canlı röle denemelerinin ortak iskeleti: geçici klasör ve ayar, adım çıktısı, süre sınırı.
@MainActor enum SelfTest {
    struct Failure: LocalizedError { let errorDescription: String? }

    private static let start = Date()
    private static let timeLimit = 48.0

    static func run(_ steps: @escaping @MainActor (AppSettings, URL) async throws -> Void) -> Int32 {
        setvbuf(stdout, nil, _IOLBF, 0)
        _ = start
        let id = UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ChessTab-deneme-\(id)", isDirectory: true)
        let suite = "ChessTab.deneme.\(id)"
        guard let defaults = UserDefaults(suiteName: suite) else { print("HATA: geçici ayarlar açılamadı"); return 1 }
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let settings = AppSettings(defaults: defaults)
        settings.soundOn = false
        settings.coachOn = false

        var outcome: Int32?
        Task { @MainActor in
            do {
                try await steps(settings, folder)
                print("TAMAM (\(elapsed) sn)")
                outcome = 0
            } catch {
                print("HATA (\(elapsed) sn): \(error.localizedDescription)")
                outcome = 1
            }
        }
        while outcome == nil, Date().timeIntervalSince(start) < timeLimit {
            autoreleasepool { _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05)) }
        }
        if outcome == nil { print("HATA: süre doldu") }
        return outcome ?? 1
    }

    private static var elapsed: String { String(format: "%.1f", Date().timeIntervalSince(start)) }
    static func pass(_ text: String) { print("✓ \(elapsed) sn  \(text)") }

    static func wait(_ what: String, upTo seconds: Double = 8, until isReady: () -> Bool) async throws {
        let limit = Date(timeIntervalSinceNow: seconds)
        while !isReady() {
            guard Date() < limit else { throw Failure(errorDescription: "\(what): beklenen olmadı") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    static func check(_ condition: Bool, _ what: String) throws {
        if !condition { throw Failure(errorDescription: what) }
    }
}
