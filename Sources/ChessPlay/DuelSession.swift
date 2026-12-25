import ChessCore
import Foundation
import Observation

/// Bir masanın diske yazılan hali.
public struct DuelRecord: Codable, Sendable, Equatable {
    /// Bu Mac'teki kimlik
    public var id: String
    var code: String
    public var kind: DuelKind
    /// Bizim masadaki kimliğimiz. Her masada ayrıdır; arkadaşların seni birbirine bağlayamaz.
    var me: String
    var known: DuelState
    var pending: [DuelAction]
    var createdAt: Date
    /// Son hareketin anı; liste buna göre sıralanır.
    var touchedAt: Date
    /// Başkasının koduyla oturduk. 1.3.0 ve öncesinin kayıtlarında yoktur.
    var isGuest: Bool?
    /// Silinmiş odayı biz yeniden kurduk ve rakip henüz üstüne yazmadı.
    var isReseeded: Bool?

    init(code: FriendCode, kind: DuelKind, isGuest: Bool, now: Date) {
        id = Base32.random(10)
        self.code = code.text
        self.kind = kind
        me = Base32.random(10)
        known = DuelState()
        pending = []
        createdAt = now
        touchedAt = now
        self.isGuest = isGuest
    }
}

/// Bir masanın ağdan habersiz durum makinesi. Bilinen ortak hal + henüz onaylanmamış eylemlerimiz = görünen hal.
/// Röle yazmayı geri çevirirse eylemler yeni halin üstüne yeniden uygulanır; geçersiz kalanlar düşer.
@MainActor @Observable public final class DuelSession: Identifiable {
    public nonisolated let id: String
    public let kind: DuelKind
    public let code: FriendCode
    public private(set) var state: DuelState
    /// Karşı taraf şu an bağlı mı
    public var isRivalOnline: Bool { connections > 1 && !isWaitingForRival }
    /// Odadaki açık bağlantı sayısı, bizimki dahil. Rakibin oturduğu haberinden önce de gelebilir.
    private var connections = 0
    /// Masanın ilerleyemediği kalıcı durum
    public private(set) var problem: String?
    /// Rakibin henüz görülmemiş hareketi (hamle, öneri, laf, yeni oyun)
    public private(set) var hasNews = false
    /// Rakibin son lafı; okunacak kadar durur.
    public private(set) var remark: String?
    /// Kullanıcı masayı görüyor
    @ObservationIgnored public var isWatched = false { didSet { if isWatched { hasNews = false } } }

    @ObservationIgnored public let store: GameStore
    @ObservationIgnored public private(set) var record: DuelRecord
    /// Gönderilecek bir şey var; `takePut` ile alınır.
    @ObservationIgnored public var needsPut: (() -> Void)?
    @ObservationIgnored public var onChange: (() -> Void)?
    /// Rakip bir şey yaptı: menü çubuğunda gösterilecek kısa yazı
    @ObservationIgnored public var onNews: ((String) -> Void)?

    @ObservationIgnored private var rev: Int?
    /// Yanıtı beklenen yazma. `isStale`: yanıttan önce rakibin yazdığı geldi; olağan yanıt artık rettir.
    @ObservationIgnored private var inFlight: (count: Int, state: DuelState, isStale: Bool)?
    /// Röledeki kayıt silinmiş ya da eksik; elimizdeki hal yeniden konur.
    @ObservationIgnored private var needsReseed = false
    /// Rakip araya yazmadan üst üste kaç kez düzelttik; bozuk bir istemciyle sonsuza dek yazışmayı önler.
    @ObservationIgnored private var repairs = 0
    /// Kalktık ve rölede söylenecek bir şey kalmadı.
    private var isClosed = false
    @ObservationIgnored private var remarkTask: Task<Void, Never>?
    @ObservationIgnored private let now: () -> Date

    var me: String { record.me }

    public init?(record: DuelRecord, settings: AppSettings, now: @escaping () -> Date = { Date() }) {
        guard let code = try? FriendCode(parsing: record.code) else { return nil }
        id = record.id
        kind = record.kind
        self.code = code
        self.record = record
        self.now = now
        state = record.known
        store = GameStore(duel: settings)
        guard record.known.isSound else {
            // Eski bir sürümün kabul ettiği bozuk yük: oyun gösterilmez, masadan kalkılabilir.
            problem = "Masanın kaydı bozuk, oyun açılamıyor. Masadan kalkıp yeni bir masa kurabilirsin."
            state = DuelState()
            state.players = Array(record.known.players.prefix(2))
            isClosed = record.pending.contains(.leave)
            return
        }
        store.onDuelMove = { [weak self] ply, move in
            guard let self, let game = self.state.game else { return }
            self.perform(.move(game: game.number, ply: ply, uci: move.uci))
        }
        replay()
        refreshBoard(silently: true)
        if !state.players.isEmpty, !state.isSeated(me) { turnAway() }
    }

    /// Yeni masa: kodu üreten de giren de aynı eylemle oturur.
    public convenience init(code: FriendCode, kind: DuelKind, nick: String, isGuest: Bool = false, settings: AppSettings,
                            now: @escaping () -> Date = { Date() }) {
        self.init(record: DuelRecord(code: code, kind: kind, isGuest: isGuest, now: now()), settings: settings, now: now)!
        perform(.join(nick: nick, coin: Bool.random(), at: milliseconds(now())))
    }

    // MARK: Görünen
    public var rival: DuelPlayer? { state.other(than: me) }
    /// Tanımadığın birinin elle yazdığı ad gösterilmez; yerine üretilmiş bir ad geçer.
    public var rivalNick: String? {
        rival.map { kind == .friend || Nickname.isGenerated($0.nick) ? $0.nick : Nickname.seeded($0.id) }
    }
    public var isWaitingForRival: Bool { state.players.count < 2 }
    /// Masaya arkadaşımızın koduyla oturduk; davet onun.
    public var isGuest: Bool { record.isGuest ?? false }
    /// Biz kalktık; karşı tarafa ulaşınca masa silinir.
    public var hasLeft: Bool { isClosed || state.gone == me }
    /// Kalkış tamam: haberi ulaştı ya da ulaştırmanın gereği kalmadı. Masa silinebilir.
    public var isDone: Bool { isClosed || (hasLeft && (isSettled || problem != nil)) }
    public var isRivalGone: Bool { state.gone != nil && state.gone != me }
    public var myColor: PieceColor? { state.game?.color(of: me) }
    public var isRunning: Bool { state.game != nil && store.result == nil && state.gone == nil }
    public var isMyTurn: Bool { isRunning && store.isPlayerTurn }
    public var hasDrawOffer: Bool { isRunning && state.game?.drawOffer != nil && state.game?.drawOffer != me }
    public var hasOfferedDraw: Bool { isRunning && state.game?.drawOffer == me }
    public var canOfferDraw: Bool {
        guard isRunning, let game = state.game else { return false }
        return game.canOfferDraw(by: me)
    }
    public var wantsRematch: Bool { state.rematch == me }
    public var isRematchAsked: Bool { state.rematch != nil && state.rematch != me && !isRivalGone }
    public var myWins: Int { state.wins[me] ?? 0 }
    public var rivalWins: Int { rival.flatMap { state.wins[$0.id] } ?? 0 }
    public var gamesPlayed: Int { myWins.adding(rivalWins).adding(state.draws) }
    public var moveCount: Int { state.game?.moves.count ?? 0 }
    public var touchedAt: Date { record.touchedAt }
    /// Bütün eylemlerimiz ortak halde
    public var isSettled: Bool { rev != nil && record.pending.isEmpty && !needsReseed }

    // MARK: Oyuncunun yaptıkları
    public func resign() { if let game = state.game { perform(.resign(game: game.number)) } }
    public func offerDraw() { if let game = state.game { perform(.offerDraw(game: game.number, ply: game.moves.count)) } }
    public func answerDraw(accept: Bool) {
        if let game = state.game { perform(.answerDraw(game: game.number, ply: game.moves.count, accept: accept)) }
    }
    public func askRematch() { if let game = state.game { perform(.rematch(after: game.number, at: milliseconds(now()))) } }
    public func say(_ line: Int) { perform(.say(DuelRemark(line: line, serial: (state.remarks[me]?.serial ?? 0).adding(1)))) }
    public func leave() { perform(.leave) }
    public func rename(_ nick: String) { perform(.join(nick: nick, coin: false, at: milliseconds(now()))) }

    public func pgn(myNick: String) -> String {
        let rival = rivalNick ?? "Rakip"
        let c = Calendar(identifier: .gregorian).dateComponents(
            [.year, .month, .day], from: startDate(state.game))
        let date = String(format: "%04d.%02d.%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        func tag(_ name: String) -> String { name.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "'") }
        return store.game.pgn(white: tag(myColor == .white ? myNick : rival), black: tag(myColor == .white ? rival : myNick), date: date)
    }

    private func perform(_ action: DuelAction) {
        guard problem == nil, !isClosed, let next = state.applying(action, by: me) else {
            refreshBoard()
            return
        }
        record.pending.append(action)
        state = next
        touch()
        refreshBoard()
        onChange?()
        needsPut?()
    }

    // MARK: Röle
    /// Gönderilecek hal ve dayandığı sürüm. Yanıt gelmeden ikincisi verilmez.
    public func takePut() -> (base: Int, state: DuelState)? {
        guard problem == nil, !isClosed, let rev, inFlight == nil, !record.pending.isEmpty || needsReseed else { return nil }
        inFlight = (record.pending.count, state, false)
        return (rev, state)
    }

    public func acknowledged(rev: Int) {
        guard let sent = inFlight else { return }
        inFlight = nil
        if sent.isStale {
            // Oda bu arada silinip numaralar baştan başladıysa yazmamız rakibinkinin üstüne konmuştur.
            if sent.state.isPlausible(after: record.known, me: me, mine: record.pending) { return received(rev: rev, payload: sent.state) }
            self.rev = rev
            needsReseed = true
            needsPut?()
            return
        }
        self.rev = rev
        needsReseed = false
        record.known = sent.state
        record.pending.removeFirst(min(sent.count, record.pending.count))
        onChange?()
        if !record.pending.isEmpty { needsPut?() }
    }

    /// Bağlanınca, diğer taraf yazınca ya da yazmamız geri çevrilince. `payload` nil: oda boş.
    public func received(rev: Int, payload: DuelState?, rejectingPut: Bool = false) {
        guard problem == nil, !isClosed else { return }
        if rejectingPut { inFlight = nil } else { inFlight?.isStale = true }
        let before = state, wasLeaving = hasLeft
        let known = record.known
        guard payload?.isSeated(me) == true || known.isSeated(me) || !wasLeaving else { return close() } // Hiç oturmadan vazgeçtik.
        guard let payload else {
            self.rev = rev
            needsReseed = !known.players.isEmpty
            if needsReseed, record.isReseeded != true {
                record.isReseeded = true
                onChange?()
            }
            if needsReseed || !record.pending.isEmpty { needsPut?() }
            return
        }
        if let origin = payload.origin(after: known, me: me, mine: record.pending) {
            record.known = payload
            needsReseed = false
            if origin != payload {
                record.isReseeded = nil
                repairs = 0
            }
        } else if known.isSeated(me), known.game == nil, !payload.isSeated(me) {
            // Davetimiz rölede silinmiş, arkadaşımız masayı bizden önce yeniden kurmuş.
            if wasLeaving { return close() }
            let nick = known.players.first { $0.id == me }?.nick ?? ""
            record.pending.insert(.join(nick: nick, coin: Bool.random(), at: milliseconds(now())), at: 0)
            record.known = payload
        } else if repairs < 30, let merged = known.merged(
            with: payload, me: me, mine: record.pending, yields: record.isReseeded == true, at: milliseconds(now())) {
            record.known = merged
            needsReseed = merged != payload
            repairs += 1
            if merged == payload { record.isReseeded = nil }
        } else {
            return halt("Karşı taraftan kurallara uymayan bir değişiklik geldi. Oyun korunmak için durduruldu.")
        }
        self.rev = rev
        replay()
        // Biz kalkarken rakip de kalkmış ya da masa bizsiz dolmuş.
        if wasLeaving, state.gone != me { return close() }
        guard state.isSeated(me) else { return turnAway() }
        refreshBoard()
        if state != before {
            touch()
            announce(since: before)
        }
        onChange?()
        if needsReseed || !record.pending.isEmpty { needsPut?() }
    }

    private func turnAway() {
        halt(state.gone == nil ? "Bu masa dolu: kod başka biri tarafından kullanılmış."
            : kind == .friend ? "Bu masa kapanmış. Arkadaşından yeni bir kod iste." : "Rakibin bu arada masadan kalktı.")
    }

    private func close() {
        isClosed = true
        record.pending = []
        needsReseed = false
        onChange?()
    }

    public func disconnected() {
        rev = nil
        inFlight = nil
        connections = 0
    }

    public func peers(_ count: Int) { connections = count }

    /// Yük okunamadı; üstüne yazılmaz.
    public func halt(_ message: String) {
        problem = message
        store.closeDuel()
        onChange?()
    }

    private func replay() {
        var next = record.known
        record.pending = record.pending.filter { action in
            guard let changed = next.applying(action, by: record.me) else { return false }
            next = changed
            return true
        }
        state = next
    }

    private func startDate(_ table: DuelGame?) -> Date {
        Date(timeIntervalSince1970: Double(DuelLimits.time(table?.startedAt ?? 0)) / 1000)
    }

    private func touch() { record.touchedAt = now() }

    private func refreshBoard(silently: Bool = false) {
        guard let table = state.game, let game = table.game, problem == nil else { return }
        store.showDuel(game, id: "\(id)-\(table.number)", color: table.color(of: me),
                       startedAt: startDate(table), silently: silently)
        if state.gone != nil { store.closeDuel() }
    }

    /// Rakibin yaptığını duyurur.
    private func announce(since old: DuelState) {
        let name = rivalNick ?? "Rakibin"
        var news: String?
        if let rival, let said = state.remarks[rival.id], said != old.remarks[rival.id], let text = said.text {
            remark = text
            remarkTask?.cancel()
            remarkTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(9))
                if !Task.isCancelled { self?.remark = nil }
            }
            news = "\(name): \(text)"
        }
        if isRivalGone, old.gone == nil {
            news = "\(name) masadan kalktı"
        } else if old.players.count < 2, state.players.count == 2 {
            news = "\(name) masaya oturdu"
        } else if isRematchAsked, old.rematch != state.rematch {
            news = "\(name) rövanş istiyor"
        } else if let game = state.game, let past = old.game {
            if game.number != past.number {
                news = "Rövanş başladı"
            } else if store.result != nil, past.game?.result == nil {
                news = "\(name) ile oyun bitti"
            } else if game.moves.count > past.moves.count, let last = store.game.sans.last {
                news = "\(name): \(turkishSAN(last))"
            } else if hasDrawOffer, past.drawOffer != game.drawOffer {
                news = "\(name) beraberlik öneriyor"
            }
        }
        guard let news else { return }
        if !isWatched { hasNews = true }
        onNews?(news)
    }
}
