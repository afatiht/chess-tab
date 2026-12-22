import ChessCore
import ChessPlay
import Foundation

/// `ChessTab --duel-selftest`: iki oyuncuyu gerçek röle üzerinden aynı masaya oturtur.
/// Kendine ait salonu kullanır; gerçek oyuncularla eşleşmez, kullanıcının masalarına dokunmaz.
@MainActor enum DuelSelfTest {
    static func run() -> Int32 { SelfTest.run(steps) }

    private static func play(_ link: DuelLink, _ uci: String) throws {
        guard let move = Move(uci: uci), link.session.store.drop(from: move.from, to: move.to) else {
            throw SelfTest.Failure(errorDescription: "\(uci) oynanamadı")
        }
    }

    private static func steps(settings: AppSettings, folder: URL) async throws {
        let hall = "deneme" + String(UUID().uuidString.lowercased().filter(\.isNumber).prefix(12))
        func hub(_ name: String) -> DuelHub { DuelHub(settings: settings, directory: folder.appendingPathComponent(name), hall: hall) }
        let a = hub("A"), b = hub("B")
        defer { a.stop(); b.stop() }
        try SelfTest.check(a.nick != b.nick || a.nick.count > 1, "Takma ad üretilmedi")

        // Davet
        let invited = try a.invite()
        guard let one = a.table(invited) else { throw SelfTest.Failure(errorDescription: "Masa açılmadı") }
        guard let two = b.table(try b.join(one.session.code.invitation.lowercased())) else { throw SelfTest.Failure(errorDescription: "Koda oturulamadı") }
        func isEven() -> Bool { one.session.isSettled && two.session.isSettled && one.session.state == two.session.state }
        try await SelfTest.wait("iki oyuncu masada", upTo: 14) { isEven() && one.session.isRunning && one.session.isRivalOnline && two.session.isRivalOnline }
        try SelfTest.check(one.session.rivalNick == b.nick && two.session.rivalNick == a.nick, "Takma adlar yanlış")
        SelfTest.pass("davet koduyla masaya oturuldu (\(a.nick) – \(b.nick))")

        let (white, black) = one.session.myColor == .white ? (one, two) : (two, one)
        let sent = Date()
        try play(white, "f2f3")
        try await SelfTest.wait("hamle") { black.session.moveCount == 1 }
        SelfTest.pass("hamle karşıda (\(Int(Date().timeIntervalSince(sent) * 1000)) ms)")

        black.setPaused(true)
        try play(black, "e7e5")
        black.session.say(1)
        try SelfTest.check(white.session.moveCount == 1, "Çevrimdışı hamle sızdı")
        black.setPaused(false)
        try await SelfTest.wait("çevrimdışı hamle", upTo: 12) { isEven() && white.session.moveCount == 2 && white.session.remark != nil }
        SelfTest.pass("çevrimdışı hamle ve laf bağlanınca ulaştı")

        try play(white, "g2g4")
        try await SelfTest.wait("üçüncü hamle") { black.session.isMyTurn }
        try play(black, "d8h4")
        try await SelfTest.wait("mat") { isEven() && white.session.store.result == .checkmate(winner: .black) }
        try SelfTest.check(black.session.myWins == 1 && white.session.rivalWins == 1, "Skor yanlış")
        SelfTest.pass("mat ve skor iki tarafta aynı")

        white.session.askRematch()
        black.session.askRematch()
        try await SelfTest.wait("rövanş") { isEven() && one.session.state.game?.number == 2 && black.session.isMyTurn }
        SelfTest.pass("rövanş, renkler değişti")

        // Kayıttan dönüş
        b.stop()
        let again = hub("B")
        defer { again.stop() }
        guard let restored = again.tables.first else { throw SelfTest.Failure(errorDescription: "Masa kayıttan okunamadı") }
        again.start()
        try await SelfTest.wait("yeniden açılış", upTo: 12) { restored.session.isSettled && restored.session.state == one.session.state }
        a.leave(invited)
        try await SelfTest.wait("masadan kalkış") { restored.session.isRivalGone && a.links.isEmpty }
        SelfTest.pass("yeniden açılış ve masadan kalkış")

        // Tanımadık rakip
        a.setNick("elle yazılmış ad")
        a.startSearch()
        again.startSearch()
        try await SelfTest.wait("eşleşme", upTo: 14) {
            a.tables.first?.session.isRunning == true && again.tables.contains { $0.session.kind == .stranger && $0.session.isRunning }
        }
        let shown = again.tables.first { $0.session.kind == .stranger }?.session.rivalNick
        try SelfTest.check(shown != nil && shown != a.nick, "Yabancının elle yazdığı ad göründü")
        SelfTest.pass("salonda rakip bulundu")
        a.tables.forEach { a.leave($0.id) }
        try await SelfTest.wait("salon masası kapandı") { a.links.isEmpty }
    }
}
