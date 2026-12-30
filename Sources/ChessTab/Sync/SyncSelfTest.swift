import AppKit
import ChessCore
import ChessPlay
import Foundation

/// `ChessTab --sync-selftest`: aynı süreçte iki Mac'i gerçek röle üzerinden eşitler.
/// Rastgele anahtar ve geçici klasör kullanır; kullanıcının kaydına, anahtarına ve ayarlarına dokunmaz.
@MainActor enum SyncSelfTest {
    @MainActor private struct Mac {
        let name: String
        let store: GameStore
        let sync: SyncClient
    }

    static func run() -> Int32 { SelfTest.run(steps) }

    /// Terfisiz ilk yasal hamlelerden biri; `skip` iki Mac'in farklı oynamasını sağlar.
    private static func play(_ mac: Mac, skip: Int = 0) throws {
        let moves = mac.store.game.position.legalMoves().filter { $0.promotion == nil }
        guard mac.store.isPlayerTurn, !moves.isEmpty else { throw SelfTest.Failure(errorDescription: "\(mac.name): sıra oyuncuda değil") }
        let move = moves[min(skip, moves.count - 1)]
        try SelfTest.check(mac.store.drop(from: move.from, to: move.to), "\(mac.name): hamle oynanamadı")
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
        try SelfTest.check(try SyncKey(parsing: key.text.lowercased()) == key, "Anahtar yazılıp okunamadı")
        let crypto = SyncCrypto(key: key), sample = Data("deneme".utf8)
        try SelfTest.check(crypto.room.count == 64 && crypto.room != SyncCrypto(key: SyncKey()).room, "Oda kimliği hatalı")
        try SelfTest.check(try crypto.open(crypto.seal(sample)) == sample, "Şifre çözülemedi")
        try SelfTest.check((try? SyncCrypto(key: SyncKey()).open(crypto.seal(sample))) == nil, "Yanlış anahtar yükü açtı")
        // Web sürümünün (web/site/relay.js) ürettiği örnek: ikisi aynı odada buluşmalı ve birbirini okuyabilmeli
        let web = SyncCrypto(key: try SyncKey(parsing: "CT-JJM8-SSX0-1BD3-8JXS-ZYQ5-3AC6-88SQ-F3JK-27BJ"))
        try SelfTest.check(web.room == "e2ee54f689679701d243134610e0e6c6252c59fc3b2f7a0d17e8e1f3f52e685f", "Web sürümüyle oda kimliği tutmuyor")
        try SelfTest.check(try Data(base64Encoded: "AQIDBAUGBwgJCgsMxl7RqUMe/Y8q9N4nWVF9DqIYoJ9A+g==").map(web.open) == sample, "Web sürümünün yükü açılamadı")
        SelfTest.pass("anahtar ve şifreleme")

        a.store.newGame(color: .white, opponent: Opponent.all[0])
        try a.sync.enable(key)
        try await SelfTest.wait("A bağlanıyor", upTo: 12) { a.sync.isSettled }
        SelfTest.pass("A anahtarı oluşturdu ve bağlandı")
        try b.sync.enable(SyncKey(parsing: key.text))
        try await SelfTest.wait("B katılıyor", upTo: 12) { isEven(a, b) && b.sync.deviceCount == 2 }
        SelfTest.pass("B katıldı, iki Mac bağlı")

        let sent = Date()
        try play(a, skip: 8)
        let first = a.store.game.moves
        try await SelfTest.wait("A'nın hamlesi B'de") { b.store.game.moves.starts(with: first) }
        SelfTest.pass("A'nın hamlesi B'de göründü (\(Int(Date().timeIntervalSince(sent) * 1000)) ms)")
        try await SelfTest.wait("rakibin cevabı") { a.store.game.moves.count == 2 && isEven(a, b) }
        try await Task.sleep(for: .milliseconds(700))
        try SelfTest.check(a.store.game.moves.count == 2 && isEven(a, b), "Cevap birden çok kez hesaplandı")
        SelfTest.pass("rakibin cevabı bir kez hesaplandı")

        try play(b, skip: 4)
        try await SelfTest.wait("B'nin hamlesi A'da") { a.store.game.moves.count == 4 && isEven(a, b) }
        SelfTest.pass("B'nin hamlesi ve cevabı A'da")

        a.store.undo()
        try await SelfTest.wait("geri alma") { b.store.game.moves.count == 2 && isEven(a, b) }
        SelfTest.pass("geri alma B'ye ulaştı")

        b.sync.setPaused(true)
        try play(a, skip: 1)
        try play(b, skip: 6)
        try await SelfTest.wait("çevrimdışı hamleler") { a.store.game.moves.count == 4 && b.store.game.moves.count == 4 && a.sync.isSettled }
        let chosen = b.store.game
        b.sync.setPaused(false)
        try await SelfTest.wait("çakışma", upTo: 12) { b.sync.conflict != nil }
        try SelfTest.check(b.store.game == chosen && a.store.game != chosen && a.sync.conflict == nil, "Çakışma bir oyunu ezdi")
        SelfTest.pass("ayrı düşen oyunlar soruldu")
        b.sync.resolve(keepingLocal: true)
        try await SelfTest.wait("çakışmanın çözümü") { isEven(a, b) && a.store.game == chosen && b.sync.conflict == nil }
        SelfTest.pass("seçilen oyun iki Mac'te")

        a.store.resign()
        try await SelfTest.wait("sonuç") { isEven(a, b) && b.store.result != nil }
        try SelfTest.check(a.store.stats == b.store.stats && b.store.stats.losses == 1, "Sonuç defterlere bir kez geçmedi")
        SelfTest.pass("sonuç iki defterde birer kez")
    }
}
