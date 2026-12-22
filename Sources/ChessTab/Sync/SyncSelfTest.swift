import AppKit
import ChessCore
import ChessPlay
import Foundation

/// `ChessTab --sync-selftest`: aynı süreçte iki Mac'i gerçek röle üzerinden eşitler.
/// Rastgele anahtar ve geçici klasör kullanır; kullanıcının kaydına, anahtarına ve ayarlarına dokunmaz.
@MainActor enum SyncSelfTest {
    private struct Failure: LocalizedError { let errorDescription: String? }

    @MainActor private struct Mac {
        let name: String
        let store: GameStore
        let sync: SyncClient
    }

    private static let start = Date()
    private static let timeLimit = 48.0

    static func run() -> Int32 {
        setvbuf(stdout, nil, _IOLBF, 0)
        let id = UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ChessTab-senkron-\(id)", isDirectory: true)
        let suite = "ChessTab.senkron.\(id)"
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
                try await steps(settings: settings, folder: folder)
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
    private static func pass(_ text: String) { print("✓ \(elapsed) sn  \(text)") }

    private static func wait(_ what: String, upTo seconds: Double = 8, until isReady: () -> Bool) async throws {
        let limit = Date(timeIntervalSinceNow: seconds)
        while !isReady() {
            guard Date() < limit else { throw Failure(errorDescription: "\(what): beklenen olmadı") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private static func check(_ condition: Bool, _ what: String) throws {
        if !condition { throw Failure(errorDescription: what) }
    }

    /// Terfisiz ilk yasal hamlelerden biri; `skip` iki Mac'in farklı oynamasını sağlar.
    private static func play(_ mac: Mac, skip: Int = 0) throws {
        let moves = mac.store.game.position.legalMoves().filter { $0.promotion == nil }
        guard mac.store.isPlayerTurn, !moves.isEmpty else { throw Failure(errorDescription: "\(mac.name): sıra oyuncuda değil") }
        let move = moves[min(skip, moves.count - 1)]
        try check(mac.store.drop(from: move.from, to: move.to), "\(mac.name): hamle oynanamadı")
    }

    private static func isEven(_ a: Mac, _ b: Mac) -> Bool {
        a.sync.isSettled && b.sync.isSettled && a.store.game == b.store.game && !a.store.isThinking && !b.store.isThinking
            && a.store.syncPayload == b.store.syncPayload
    }

    private static func steps(settings: AppSettings, folder: URL) async throws {
        func mac(_ name: String) -> Mac {
            let directory = folder.appendingPathComponent(name, isDirectory: true)
            let store = GameStore(settings: settings, directory: directory)
            return Mac(name: name, store: store, sync: SyncClient(store: store, directory: directory))
        }
        let a = mac("A"), b = mac("B")
        defer {
            try? a.sync.disable()
            try? b.sync.disable()
            a.store.saveNow()
            b.store.saveNow()
        }

        let key = SyncKey()
        try check(try SyncKey(parsing: key.text.lowercased()) == key, "Anahtar yazılıp okunamadı")
        let crypto = SyncCrypto(key: key), sample = Data("deneme".utf8)
        try check(crypto.room.count == 64 && crypto.room != SyncCrypto(key: SyncKey()).room, "Oda kimliği hatalı")
        try check(try crypto.open(crypto.seal(sample)) == sample, "Şifre çözülemedi")
        try check((try? SyncCrypto(key: SyncKey()).open(crypto.seal(sample))) == nil, "Yanlış anahtar yükü açtı")
        pass("anahtar ve şifreleme")

        a.store.newGame(color: .white, opponent: Opponent.all[0])
        try a.sync.enable(key)
        try await wait("A bağlanıyor", upTo: 12) { a.sync.isSettled }
        pass("A anahtarı oluşturdu ve bağlandı")
        try b.sync.enable(SyncKey(parsing: key.text))
        try await wait("B katılıyor", upTo: 12) { isEven(a, b) && b.sync.deviceCount == 2 }
        pass("B katıldı, iki Mac bağlı")

        let sent = Date()
        try play(a, skip: 8)
        let first = a.store.game.moves
        try await wait("A'nın hamlesi B'de") { b.store.game.moves.starts(with: first) }
        pass("A'nın hamlesi B'de göründü (\(Int(Date().timeIntervalSince(sent) * 1000)) ms)")
        try await wait("rakibin cevabı") { a.store.game.moves.count == 2 && isEven(a, b) }
        try await Task.sleep(for: .milliseconds(700))
        try check(a.store.game.moves.count == 2 && isEven(a, b), "Cevap birden çok kez hesaplandı")
        pass("rakibin cevabı bir kez hesaplandı")

        try play(b, skip: 4)
        try await wait("B'nin hamlesi A'da") { a.store.game.moves.count == 4 && isEven(a, b) }
        pass("B'nin hamlesi ve cevabı A'da")

        a.store.undo()
        try await wait("geri alma") { b.store.game.moves.count == 2 && isEven(a, b) }
        pass("geri alma B'ye ulaştı")

        b.sync.setPaused(true)
        try play(a, skip: 1)
        try play(b, skip: 6)
        try await wait("çevrimdışı hamleler") { a.store.game.moves.count == 4 && b.store.game.moves.count == 4 && a.sync.isSettled }
        let chosen = b.store.game
        b.sync.setPaused(false)
        try await wait("çakışma", upTo: 12) { b.sync.conflict != nil }
        try check(b.store.game == chosen && a.store.game != chosen && a.sync.conflict == nil, "Çakışma bir oyunu ezdi")
        pass("ayrı düşen oyunlar soruldu")
        b.sync.resolve(keepingLocal: true)
        try await wait("çakışmanın çözümü") { isEven(a, b) && a.store.game == chosen && b.sync.conflict == nil }
        pass("seçilen oyun iki Mac'te")

        a.store.resign()
        try await wait("sonuç") { isEven(a, b) && b.store.result != nil }
        try check(a.store.stats == b.store.stats && b.store.stats.losses == 1, "Sonuç defterlere bir kez geçmedi")
        pass("sonuç iki defterde birer kez")
    }
}
