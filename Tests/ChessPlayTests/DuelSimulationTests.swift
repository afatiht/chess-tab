@testable import ChessCore
@testable import ChessPlay
import XCTest

/// Kusurlu ağda iki dürüst oyuncu: iletiler gecikir, onaylar kaybolur, uygulamalar kapanır, röle odayı siler.
/// Hiçbir masa durmamalı; sonunda iki taraf da aynı tahtayı ve skoru görmeli.
@MainActor final class DuelSimulationTests: XCTestCase {
    func testHonestTablesNeverStop() async { run(seeds: 1...200, expires: false) }
    func testHonestTablesSurviveExpiredRooms() async { run(seeds: 1001...1200, expires: true) }

    private func run(seeds: ClosedRange<UInt64>, expires: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "duel-sim-\(UUID().uuidString)")!)
        var totals: [String: Int] = [:], failures: [String] = []
        for seed in seeds {
            let table = SimulatedTable(seed: seed, expires: expires, settings: settings)
            if let failure = table.play(&totals) { failures.append("tohum \(seed): \(failure) \(table.log.suffix(20))") }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.count) hata; ilki \(failures.first ?? "")", file: file, line: line)
        // Deneme gerçekten ilginç yerlerden geçmiş olmalı.
        for event in ["hamle", "kopma", "açılış", "terk", "beraberlik", "rövanş", "oyun"] + (expires ? ["silinme"] : []) {
            XCTAssertGreaterThan(totals[event] ?? 0, 10, event, file: file, line: line)
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Röle: `worker.js` gibi tek yük ve `rev` tutar; iletiler istemcilerin kuyruğuna girer.
@MainActor private final class SimulatedRoom {
    var rev = 0
    var blob: Data?
    var players: [SimulatedPlayer] = []
    var state: DuelState? { blob.map { try! DuelState(data: $0) } }

    func put(from sender: SimulatedPlayer, base: Int, _ data: Data) {
        guard base == rev else {
            let (rev, state) = (rev, state)
            return sender.push { $0.received(rev: rev, payload: state, rejectingPut: true) }
        }
        rev += 1
        blob = data
        let (rev, state) = (rev, state)
        sender.push { $0.acknowledged(rev: rev) }
        for other in players where other !== sender { other.push { $0.received(rev: rev, payload: state) } }
    }
}

@MainActor private final class SimulatedPlayer {
    let name: String
    let room: SimulatedRoom
    let settings: AppSettings
    private(set) var session: DuelSession
    private(set) var isOnline = false
    /// Diskteki kayıt
    private var saved: Data
    private var inbox: [(DuelSession) -> Void] = []
    private var outbox: [(base: Int, data: Data)] = []

    init(_ name: String, _ room: SimulatedRoom, _ code: FriendCode, _ settings: AppSettings) {
        self.name = name
        self.room = room
        self.settings = settings
        session = DuelSession(code: code, kind: .friend, nick: name, settings: settings)
        saved = try! JSONEncoder().encode(session.record)
        room.players.append(self)
        watch()
    }

    private func watch() {
        session.onChange = { [weak self] in
            guard let self else { return }
            self.saved = try! JSONEncoder().encode(self.session.record)
        }
    }

    func push(_ event: @escaping (DuelSession) -> Void) { if isOnline { inbox.append(event) } }

    func connect() {
        guard !isOnline, session.problem == nil else { return }
        isOnline = true
        let (rev, state) = (room.rev, room.state)
        inbox = [{ $0.received(rev: rev, payload: state) }]
    }

    /// `delivers`: yoldaki yazma röleye ulaşır ama onayı kaybolur.
    func drop(delivers: Bool) {
        guard isOnline else { return }
        isOnline = false
        if delivers, let last = outbox.first { room.put(from: self, base: last.base, last.data) }
        inbox = []
        outbox = []
        session.disconnected()
    }

    func restart(delivers: Bool) {
        drop(delivers: delivers)
        session.onChange = nil
        session = DuelSession(record: try! JSONDecoder().decode(DuelRecord.self, from: saved), settings: settings)!
        watch()
    }

    func read() -> Bool {
        guard !inbox.isEmpty else { return false }
        inbox.removeFirst()(session)
        return true
    }
    func write() -> Bool {
        guard isOnline, let put = session.takePut() else { return false }
        outbox.append((put.base, try! put.state.encoded()))
        return true
    }
    func deliver() -> Bool {
        guard isOnline, !outbox.isEmpty else { return false }
        let next = outbox.removeFirst()
        room.put(from: self, base: next.base, next.data)
        return true
    }
}

@MainActor private final class SimulatedTable {
    private(set) var log: [String] = []
    private var random: SeededGenerator
    private let room = SimulatedRoom()
    private let players: [SimulatedPlayer]
    private let expires: Bool

    init(seed: UInt64, expires: Bool, settings: AppSettings) {
        random = SeededGenerator(state: seed)
        self.expires = expires
        let code = FriendCode()
        players = ["Ali", "Bora"].map { [room] in SimulatedPlayer($0, room, code, settings) }
    }

    private func chance(_ probability: Double) -> Bool { Double.random(in: 0..<1, using: &random) < probability }

    /// Hata yoksa nil.
    func play(_ totals: inout [String: Int]) -> String? {
        for _ in 0..<Int.random(in: 150...500, using: &random) {
            let player = players[chance(0.5) ? 0 : 1]
            step(player, &totals)
            if let problem = player.session.problem { return "\(player.name) durdu: \(problem)" }
        }
        let before = players.map(\.session.state.game)
        guard settle() else { return "eşitlenme bitmedi" }
        for player in players {
            if let problem = player.session.problem { return "\(player.name) sonda durdu: \(problem)" }
            guard player.session.isSettled, player.session.state == room.state ?? player.session.state else { return "\(player.name) ayrıştı" }
        }
        let state = players[0].session.state
        guard state == players[1].session.state else { return "haller farklı" }
        guard players[0].session.store.game == players[1].session.store.game else { return "tahtalar farklı" }
        guard let game = state.game else { return "oyun kurulmadı" }
        totals["oyun", default: 0] += game.number
        let finished = game.number - (game.game?.result == nil ? 1 : 0)
        guard state.wins.values.reduce(0, +) + state.draws == finished else { return "skor \(state.wins) \(state.draws), biten oyun \(finished)" }
        // Oda silinmedikçe kabul edilmiş hamle kaybolmaz.
        for old in before.compactMap({ $0 }) where !expires {
            guard game.number > old.number || game.moves.starts(with: old.moves) || game.declared != nil else { return "hamle kayboldu" }
        }
        return nil
    }

    private func settle() -> Bool {
        for _ in 0..<2_000 {
            players.forEach { $0.connect() }
            var isBusy = false
            for player in players {
                if player.read() { isBusy = true }
                if player.write() { isBusy = true }
                if player.deliver() { isBusy = true }
            }
            if !isBusy { return true }
        }
        return false
    }

    private func step(_ player: SimulatedPlayer, _ totals: inout [String: Int]) {
        let session = player.session
        func note(_ event: String, _ detail: String = "") {
            log.append("\(player.name) \(event)\(detail)")
            totals[event, default: 0] += 1
        }
        if !player.isOnline, chance(0.08) { player.connect() }
        if session.hasDrawOffer, chance(0.3) {
            let accepts = chance(0.6)
            session.answerDraw(accept: accepts)
            return note("beraberlik", accepts ? " kabul" : " ret")
        }
        switch Int.random(in: 0..<100, using: &random) {
        case 0..<22: _ = player.read()
        case 22..<37: _ = player.write()
        case 37..<52: _ = player.deliver()
        case 52..<78:
            guard session.isMyTurn, let move = session.store.game.position.legalMoves().randomElement(using: &random) else { return }
            guard session.store.drop(from: move.from, to: move.to) else { return }
            if let promotion = move.promotion { session.store.choosePromotion(promotion) }
            note("hamle", " \(move.uci)")
        case 78..<80:
            guard session.isRunning, session.moveCount > 0, chance(0.35) else { return }
            session.resign()
            note("terk")
        case 80..<83:
            guard session.canOfferDraw else { return }
            session.offerDraw()
            note("öneri")
        case 83..<86: session.say(Int.random(in: DuelRemark.lines.indices, using: &random)); note("laf")
        case 86..<91:
            guard !session.isRunning, !session.isWaitingForRival else { return }
            session.askRematch()
            note("rövanş")
        case 91..<93: session.rename(Nickname.random())
        case 93..<96:
            guard player.isOnline, chance(0.5) else { return }
            player.drop(delivers: chance(0.6))
            note("kopma")
        case 96:
            guard chance(0.4) else { return }
            player.restart(delivers: chance(0.6))
            note("açılış")
        case 97:
            guard expires, chance(0.4) else { return }
            // Kayıt 180 gün kimse yazmayınca silinir: yolda ileti yoktur, röle bağlıları da kapatır.
            while players.contains(where: { $0.read() || $0.deliver() }) {}
            players.forEach { $0.drop(delivers: false) }
            room.rev = 0
            room.blob = nil
            note("silinme")
        default: player.connect()
        }
    }
}
