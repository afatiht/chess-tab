import ChessCore
#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import Observation

public enum ColorChoice: String, Codable, Sendable, CaseIterable { case white, black, random }

/// Ses, efekt ve menü çubuğu için olaylar.
public enum GameEvent: Sendable, Hashable {
    case started, move, capture, castle, check, promotion, illegal
    case win, loss, draw
    case hint, undo, puzzleSolved, puzzleFailed
}

public enum PlayMode: Hashable, Sendable { case match, puzzle(Puzzle) }

public enum PuzzleStatus: Hashable, Sendable { case solving, wrong, solved }

/// Bekleme ve arama süreleri (saniye); testler kısaltır.
struct Timing: Sendable {
    var thinking: ClosedRange<Double> = 0.5...1.2
    var premove = 0.2
    var puzzleReply = 0.55
    var speech = 6.0
    var idle = 60.0
    var evaluation = 0.35
    var review = 0.4
    var hint = 0.8
    /// Cevabı hesaplaması gereken Mac'e tanınan süre
    var takeover = 12.0
    /// Başarısız kaydın yeniden deneneceği ara
    var saveRetry = 20.0
}

/// Yeni bir maça başlamanın süren maça etkisi
public enum Abandonment: Sendable, Hashable {
    /// Maç sayılmadan silinir.
    case discarded
    /// Oyuncu açıkça kaybediyor; bırakmak terk etmek sayılır.
    case loss
}

/// Arka plandaki aramayı durdurur. İptal ana aktörde verilir; bu yüzden iptal edilen işin
/// sonucu, arama o anda bitmiş olsa bile uygulanmaz.
private final class CancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
}

@MainActor @Observable public final class GameStore {
    // MARK: Durum (görünümler okur)
    /// Bulmaca modunda bulmacanın oyunu, aksi halde maç.
    public private(set) var game = Game()
    public private(set) var mode: PlayMode = .match
    public private(set) var puzzleStatus: PuzzleStatus = .solving
    public private(set) var playerColor: PieceColor = .white
    public private(set) var opponent: Opponent = Opponent.all[0]
    public private(set) var isThinking = false
    public private(set) var isHinting = false
    public private(set) var hint: Move?
    public private(set) var selected: Square?
    /// Seçili taşın gidebileceği kareler
    public private(set) var targets: Set<Square> = []
    /// Dolu ise terfi seçici gösterilir (hamle promotion'sız tutulur)
    public private(set) var pendingPromotion: Move?
    /// Rakip düşünürken kurulan ön hamle
    public private(set) var premove: Move?
    /// Beyaz gözünden santipiyon, canlı konum için
    public private(set) var evaluation: Int = 0
    /// Hamle dizini (0 tabanlı) → değerlendirme; yalnız oyuncunun hamleleri
    public private(set) var reviews: [Int: MoveReview] = [:]
    /// Rakibin konuşma balonu
    public private(set) var speech: String?
    public private(set) var openingName: String?
    public private(set) var stats = PlayerStats()
    /// Zaman makinesi: nil = canlı; aksi halde gösterilen konum dizini 0...moves.count
    public private(set) var viewedPly: Int?
    /// Tahtayı elle çevirme
    public var manualFlip = false { didSet { if isReady, manualFlip != oldValue { save() } } }
    /// Son değerlendirilen event sayacı; efekt görünümleri `lastEvent`i izler
    public private(set) var lastEvent: (id: Int, event: GameEvent)?
    /// Oyunun sonucu. Hesabı pahalı olduğundan yalnız oyun değişince yenilenir.
    public private(set) var result: GameResult?
    /// Biten maçın puana etkisi; puansızsa veya maç sürüyorsa nil
    public private(set) var ratingChange: Int?
    /// Bu maçta alınan yardım: ipucu ve geri alma
    public private(set) var helpCount = 0
    /// Kayıtla ilgili, oyuncunun bilmesi gereken bir sorun; yoksa nil
    public private(set) var storageNotice: String?
    /// Günün bulmacasının çözüldüğü gün aralıkları
    private var solvedDays: [[Int]] = []
    /// `progress`in dayandığı defter her değişince artar.
    public private(set) var progressVersion = 0
    @ObservationIgnored private var progressCache: (version: Int, value: PlayerProgress)?

    // MARK: Türetilenler
    public var ply: Int { viewedPly ?? game.moves.count }
    public var isLive: Bool { viewedPly == nil }
    public var displayedPosition: Position { game.positions[ply] }
    public var displayedLastMove: Move? { ply > 0 ? game.moves[ply - 1] : nil }
    /// Tahtanın altındaki taraf
    public var bottomColor: PieceColor { manualFlip ? playerColor.opposite : playerColor }
    public var isPlayerTurn: Bool { game.position.sideToMove == playerColor && result == nil }
    public var canUndo: Bool { isDuel ? false : isPuzzle ? !game.moves.isEmpty : undoCount > 0 }
    /// Oyuncunun isabeti; yeterli veri yoksa nil
    public var accuracy: Double? { Self.accuracy(in: game, reviews: reviews, color: playerColor) }

    private static func accuracy(in game: Game, reviews: [Int: MoveReview], color: PieceColor) -> Double? {
        // Tek yasal hamle ustalık göstermez.
        let judged = reviews.filter { game.moves.indices.contains($0.key) && game.positions[$0.key].legalMoves().count > 1 }
        guard judged.count >= 3 else { return nil }
        let sign = color == .white ? 1 : -1
        return Coach.accuracy(of: judged.sorted { $0.key < $1.key }.map { _, review in
            (review.loss, Coach.winProbability(review.evaluation * sign) + review.loss / 100)
        })
    }

    /// Derece, puan ve isabet seyri, geçmiş oyunlar. Yalnız gösterilirken hesaplanır.
    public var progress: PlayerProgress {
        if let progressCache, progressCache.version == progressVersion { return progressCache.value }
        let value = PlayerProgress(stats: stats, games: ledger.playedGames, now: now())
        progressCache = (progressVersion, value)
        return value
    }
    /// Son biten maç oyuncuyu yeni bir dereceye çıkardıysa o derece
    public var promotion: Rank? {
        guard result != nil, let ratingChange, ratingChange > 0 else { return nil }
        let rank = Rank.of(stats.rating)
        return rank.floor > stats.rating - ratingChange ? rank : nil
    }
    /// Gösterilen konuma götüren son oyuncu hamlesinin dizini (rakibin cevabı ekrandayken bir önceki hamle)
    public var displayedReviewIndex: Int? {
        guard !isPuzzle, let index = [ply - 1, ply - 2].first(where: isPlayerMove), reviews[index] != nil else { return nil }
        return index
    }
    /// `displayedReviewIndex` hamlesinin koç yorumu
    public var displayedReview: MoveReview? { displayedReviewIndex.flatMap { reviews[$0] } }
    public var dailyPuzzle: Puzzle { PuzzleLibrary.daily(day: today) }
    public var isDailySolved: Bool { solvedDays.contains { $0[0] <= today && today <= $0[1] } }

    /// Bugün geçerli olan bulmaca serisi. `stats` gece yarısından sonra bir süre dünden kalabilir.
    public var puzzleStreak: Int {
        guard let run = solvedDays.last(where: { $0[0] <= today }), run[1] >= today - 1 else { return 0 }
        return run[1] - run[0] + 1
    }

    /// Biten maçın deftere neden işlenmediği ya da puanı neden değiştirmediği; olağan durumda nil
    public var resultNote: String? {
        guard !isPuzzle, !isDuel, let result else { return nil }
        if !isStandard(game) { return "Kendi konumundan başladığı için deftere yazılmadı." }
        guard let ratingChange else {
            return ledger.contains(gameID) ? "Bu oyun ilk bitişiyle deftere geçti." : "Çok kısa sürdüğü için deftere yazılmadı."
        }
        if helpCount > Self.freeHelps, ratingChange == 0, result.winner != playerColor.opposite {
            return "Birden çok yardım aldığın için puan kazandırmadı."
        }
        if let promotion { return "Derecen yükseldi: \(promotion.name)." }
        return result.winner == playerColor && helpCount == 0 ? "Hiç yardım almadan kazandın." : nil
    }

    /// Yeni maç başlatılırsa masadaki (ya da bulmaca ardında bekleyen) maça ne olacağı; kaybedilecek bir şey yoksa nil
    public var abandonment: Abandonment? {
        guard !isDuel else { return nil }
        let match = parkedMatch ?? currentMatch
        guard match.game.result == nil, !match.game.moves.isEmpty else { return nil }
        let score = match.playerColor == .white ? match.evaluation : -match.evaluation
        let isCounted = isStandard(match.game) && !ledger.contains(match.id)
        return isCounted && playerMoves(in: match) >= 2 && score <= -400 ? .loss : .discarded
    }

    /// Puan kazancını düşürmeyen yardım sayısı
    static let freeHelps = 1

    /// Gerçek rakiple oynanan masa. Motor, koç, ipucu, geri alma, konuşma, defter ve kayıt kapalıdır; hamleler `DuelSession`dan gelir.
    @ObservationIgnored public let isDuel: Bool
    /// Masada süren bir oyun var mı (yoksa tahtaya dokunulamaz)
    private var isDuelOpen = false
    /// Oyuncu masada bir hamle yaptı.
    @ObservationIgnored var onDuelMove: ((_ ply: Int, Move) -> Void)?

    // MARK: Kurulum
    /// Olay başına bir kez çağrılır (ses, menü çubuğu).
    @ObservationIgnored public var onEvent: ((GameEvent) -> Void)?
    @ObservationIgnored public let settings: AppSettings

    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let file: StateFile
    @ObservationIgnored private let hostTag: String?
    @ObservationIgnored private lazy var opponentEngine = ChessEngine(hashMB: 32)
    @ObservationIgnored private lazy var analysisEngine = ChessEngine(hashMB: 32)

    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var gameID = Base32.random(12)
    @ObservationIgnored private var trail: [String] = []
    @ObservationIgnored private var updatedAt: Milliseconds = 0
    @ObservationIgnored private var writer = ""
    /// Bulmaca süresince bekletilen maç
    private var parkedMatch: Match?
    /// Açık bulmaca günün bulmacası olarak başladıysa o gün
    @ObservationIgnored private var puzzleDay: Int?
    /// Rakibin son replikleri; hemen yinelenmesinler
    @ObservationIgnored private var recentLines: [String] = []
    @ObservationIgnored private var saveRetryTask: Task<Void, Never>?
    @ObservationIgnored private var isSaveFailing = false

    @ObservationIgnored private var thinking: CancelToken?
    @ObservationIgnored private var analysis: CancelToken?
    @ObservationIgnored private var pendingReviews: Set<Int> = []
    /// `evaluation`ın ait olduğu hamle sayısı; eskiyse nil
    @ObservationIgnored private var evaluatedPly: Int?

    @ObservationIgnored private var speechTask: Task<Void, Never>?
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private var premoveTask: Task<Void, Never>?
    @ObservationIgnored private var replyTask: Task<Void, Never>?
    /// Diğer Mac'in cevabı beklenirken kurulu devralma zamanlayıcısı
    @ObservationIgnored private var takeoverTask: Task<Void, Never>?

    // MARK: Senkron durumu
    @ObservationIgnored private(set) var ledger = SyncLedger()
    @ObservationIgnored private(set) var deviceID = Base32.random(10)
    @ObservationIgnored private(set) var syncBase: String?
    /// Kayda giren her değişiklikten sonra çağrılır.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Açıkken rakibin cevabını yalnız son hamlenin yapıldığı Mac hesaplar.
    @ObservationIgnored public private(set) var isSyncing = false
    /// Rakibin ruh hali: 1 kazanıyor, -1 kaybediyor. Aynı durum için bir kez konuşur.
    @ObservationIgnored private var mood = 0

    /// `directory`: state.json konumu (testte geçici klasör). Kayıtlı oyunu geri yükler;
    /// sıra bilgisayardaysa `resume()` düşünmeyi başlatır.
    /// `hostTag`: bu Mac'e özgü işaret; kayıt başka Mac'e kopyalandıysa cihaz yeni kimlik alır.
    public convenience init(settings: AppSettings, directory: URL? = nil, hostTag: String? = nil) {
        self.init(settings: settings, directory: directory, hostTag: hostTag, timing: Timing(), now: { Date() })
    }

    init(settings: AppSettings, directory: URL?, hostTag: String? = nil, timing: Timing, now: @escaping () -> Date) {
        isDuel = false
        self.hostTag = hostTag
        self.settings = settings
        self.timing = timing
        self.now = now
        file = StateFile(directory: directory ?? StateFile.defaultDirectory)
        startedAt = now()
        restore()
        if trail.isEmpty { trail = [EditKind.join.newID()]; updatedAt = milliseconds(startedAt) }
        if writer.isEmpty { writer = deviceID }
        isReady = true
    }

    /// Gerçek rakiple oynanan masanın tahtası; diske dokunmaz.
    init(duel settings: AppSettings, premoveDelay: Double = Timing().premove) {
        isDuel = true
        hostTag = nil
        self.settings = settings
        var timing = Timing()
        timing.premove = premoveDelay
        self.timing = timing
        now = { Date() }
        file = StateFile(directory: StateFile.defaultDirectory)
        isReady = true
    }

    /// Yarım kalan işi sürdürür: rakibin hamlesi, bulmaca cevabı, eksik değerlendirme.
    public func resume() {
        guard !isDuel else { return }
        refreshStats()
        if isPuzzle {
            schedulePuzzleReply()
        } else {
            if let last = lastPlayerMoveIndex, reviews[last] == nil { enqueueReview(last) }
            if game.moves.isEmpty, result == nil, speech == nil { say(.greeting) }
            beginTurn()
        }
        runAnalysis()
    }

    /// Bekleyen kaydı hemen diske yazar (uygulama kapanırken).
    public func saveNow() {
        guard !isDuel else { return }
        save()
        file.flush()
    }

    // MARK: Oyun yönetimi
    public func newGame(color: ColorChoice, opponent: Opponent) {
        let side: PieceColor
        switch color {
        case .white: side = .white
        case .black: side = .black
        case .random: side = Bool.random() ? .white : .black
        }
        begin(Match(game: Game(), playerColor: side, opponentID: opponent.id, startedAt: now()), against: opponent)
        say(.greeting)
    }

    /// FEN'in yüklenememe nedeni; yüklenebiliyorsa nil
    public static func problem(withFEN fen: String) -> String? {
        guard let position = Position(fen: fen) else { return "Panoda geçerli bir FEN konumu bulunamadı." }
        return Game(position: position).result == nil ? nil : "Panodaki konumda oyun zaten bitmiş."
    }

    /// Panodan FEN yükler; geçersizse false. Oyuncu, sırası gelen taraf olur.
    @discardableResult public func load(fen: String) -> Bool {
        guard let position = Position(fen: fen) else { return false }
        let game = Game(position: position)
        guard game.result == nil else { return false }
        var match = Match(game: game, playerColor: position.sideToMove, opponentID: opponent.id, startedAt: now())
        match.evaluation = ChessEngine.evaluate(position) * (position.sideToMove == .white ? 1 : -1)
        begin(match, against: opponent)
        return true
    }

    private func begin(_ match: Match, against opponent: Opponent) {
        if abandonment == .loss {
            var lost = parkedMatch ?? currentMatch
            lost.game.resign(lost.playerColor)
            _ = recordResult(of: lost)
            noteAccuracy(of: lost)
        }
        stopEverything()
        silence()
        // İz maçtan maça sürer: yeni oyun da öncekinden türemiş bir değişikliktir.
        var match = match
        match.trail = (parkedMatch ?? currentMatch).trail
        parkedMatch = nil
        adopt(match, opponent: opponent)
        note(.start)
        save()
        emit(.started)
        beginTurn()
        runAnalysis()
    }

    public func resign() {
        guard !isPuzzle, !isDuel, result == nil else { return }
        goLive()
        changeGame { $0.resign(playerColor) }
        note(.player)
        finish()
    }

    /// Rakip kabul ederse oyun biter
    public func offerDraw() {
        guard !isPuzzle, !isDuel, result == nil else { return }
        goLive()
        guard acceptsDraw else {
            // Doğrudan sorulan sorunun cevabı, sohbet kapalıyken de gösterilir.
            say(.drawDeclined, fallback: "Beraberlik için erken. Devam edelim.")
            return
        }
        changeGame { $0.agreeDraw() }
        note(.player)
        finish(speaking: false)
        say(.drawAccepted, fallback: "Olur, berabere bitsin. Eline sağlık.")
    }

    /// Kötü durumdaki rakip razı olur; dengede usta olan daha isteksizdir.
    private var acceptsDraw: Bool {
        let score = playerColor == .white ? -evaluation : evaluation
        if score <= -200 { return true }
        // Kimsenin ilerleyemediği ölü denge: usta da uzatmaz.
        let isQuiet = game.position.halfmoveClock >= 30 || game.position.board.compactMap({ $0 }).count <= 8
        if game.moves.count >= 40, isQuiet, abs(score) <= 20 { return true }
        let tolerance = max(-60, 60 - opponent.rating / 20)
        return game.moves.count >= 30 && score <= tolerance
    }

    /// Oyuncunun son hamlesini ve varsa cevabını siler.
    private var undoCount: Int {
        let count = game.position.sideToMove == playerColor ? 2 : 1
        return game.moves.count >= count ? count : 0
    }

    public func undo() {
        guard !isDuel else { return }
        if isPuzzle { retryPuzzle(); return }
        let count = undoCount
        guard count > 0 else { return }
        stopEverything()
        viewedPly = nil
        changeGame { $0.undo(count) }
        noteHelp()
        ratingChange = nil
        reviews = reviews.filter { $0.key < game.moves.count }
        pendingReviews = pendingReviews.filter { $0 < game.moves.count }
        openingName = OpeningBook.name(for: game)
        save()
        emit(.undo)
        say(.undo, minor: true)
        beginTurn()
        runAnalysis()
    }

    public func requestHint() {
        guard !isDuel, isPlayerTurn, !isHinting, pendingPromotion == nil else { return }
        goLive()
        guard hint == nil else { return }
        if case .puzzle(let puzzle) = mode {
            guard puzzleStatus == .solving, game.moves.count < puzzle.solution.count,
                  let move = Move(uci: puzzle.solution[game.moves.count]) else { return }
            hint = move
            emit(.hint)
        } else {
            isHinting = true
            runAnalysis()
        }
    }

    /// Ekran görüntüleri için deftere örnek maçlar yazar (`Snapshot`). Oyunda çağrılmaz.
    public func showcaseHistory() {
        for i in 0..<72 {
            let near = Opponent.all.sorted { abs($0.rating - stats.rating) < abs($1.rating - stats.rating) }
            let score = [1, 0, 1, 1, 0.5, 1, 0, 1, 1][i % 9], id = "ornek-\(i)"
            _ = ledger.record(id: id, score: score, against: near[i * 5 % 3], device: deviceID, now: now().addingTimeInterval(Double(i - 72) * 40_000))
            ledger.history[id]?.color = i % 2 == 0 ? .white : .black
            ledger.history[id]?.moves = 18 + i * 7 % 31
            ledger.history[id]?.ending = score == 0.5 ? .repetition : i % 4 == 0 ? .resignation : .checkmate
            ledger.history[id]?.accuracy = i % 8 == 3 ? nil : 58 + i / 4 + i * 11 % 17
            refreshStats()
        }
    }

    public func resetStats() {
        let id = (parkedMatch ?? currentMatch).id
        ledger.clear(counted: ledger.contains(id) ? id : nil, device: deviceID, now: now())
        refreshStats()
        save()
    }

    public var pgn: String {
        let you = "Sen", rival = isPuzzle ? "Bulmaca" : opponent.name
        let date = LocalTime.pgnDate(isPuzzle ? now() : startedAt)
        return game.pgn(white: playerColor == .white ? you : rival, black: playerColor == .white ? rival : you, date: date)
    }
    public var fen: String { displayedPosition.fen }

    // MARK: Tahta
    /// Seç / oyna / seçimi değiştir / ön hamle
    public func tap(_ square: Square) {
        if !isLive { goLive(); return }
        if pendingPromotion != nil { cancelPromotion(); return }
        if isPuzzle, puzzleStatus == .wrong { retryPuzzle(); return }
        guard canAct else { return }
        premove = nil
        guard let from = selected, from != square else {
            if selected == nil { select(square) } else { clearSelection() }
            return
        }
        if targets.contains(square) {
            propose(from: from, to: square)
        } else if owns(square) {
            select(square)
        } else {
            clearSelection()
            // Taş oraya giderdi ama açmazda, şah altında veya yolu kapalı.
            if isPlayerTurn, reach(from: from).contains(square) { emit(.illegal) }
        }
    }

    public func canDrag(from square: Square) -> Bool {
        isLive && pendingPromotion == nil && canAct && owns(square)
    }

    public func beginDrag(from square: Square) {
        guard canDrag(from: square) else { return }
        premove = nil
        select(square)
    }

    /// Hamle kabul edildiyse (veya terfi/ön hamle kurulduysa) true
    @discardableResult public func drop(from: Square, to: Square) -> Bool {
        guard from != to, canDrag(from: from) else { return false }
        premove = nil
        select(from)
        guard targets.contains(to) else {
            clearSelection()
            if isPlayerTurn { emit(.illegal) }
            return false
        }
        propose(from: from, to: to)
        return true
    }

    public func choosePromotion(_ kind: PieceKind) {
        guard var move = pendingPromotion, [.queen, .rook, .bishop, .knight].contains(kind) else { return }
        pendingPromotion = nil
        move.promotion = kind
        playAsPlayer(move)
    }

    public func cancelPromotion() { pendingPromotion = nil }

    public func clearSelection() {
        selected = nil
        targets = []
    }

    private var isPuzzle: Bool { mode != .match }

    /// Oyuncu tahtaya dokunabilir mi (maçta rakibin sırasında ön hamle için de evet)
    private var canAct: Bool {
        result == nil && (!isDuel || isDuelOpen) && (!isPuzzle || (puzzleStatus == .solving && isPlayerTurn))
    }

    private func owns(_ square: Square) -> Bool { game.position[square]?.color == playerColor }

    private func select(_ square: Square) {
        guard owns(square) else { clearSelection(); return }
        selected = square
        targets = isPlayerTurn ? Set(game.position.legalMoves(from: square).map(\.to)) : reach(from: square)
    }

    private func propose(from: Square, to: Square) {
        clearSelection()
        let move = Move(from: from, to: to)
        if !isPlayerTurn {
            premove = move
        } else if isPromotion(move) {
            pendingPromotion = move
        } else {
            playAsPlayer(move)
        }
    }

    private func isPromotion(_ move: Move) -> Bool {
        game.position[move.from]?.kind == .pawn && (move.to.rank == 0 || move.to.rank == 7)
    }

    /// Ön hamle için taşın boş tahtadaki erişimi: engeller rakibin hamlesiyle kalkabilir.
    private func reach(from s: Square) -> Set<Square> {
        guard let piece = game.position[s] else { return [] }
        return Set(Square.all.filter { t in
            let df = t.file - s.file, dr = t.rank - s.rank
            guard df != 0 || dr != 0 else { return false }
            let straight = df == 0 || dr == 0, diagonal = abs(df) == abs(dr)
            switch piece.kind {
            case .pawn:
                let up = piece.color == .white ? 1 : -1, home = piece.color == .white ? 1 : 6
                return (dr == up && abs(df) <= 1) || (df == 0 && dr == 2 * up && s.rank == home)
            case .knight: return abs(df * dr) == 2
            case .bishop: return diagonal
            case .rook: return straight
            case .queen: return straight || diagonal
            case .king:
                let onHome = s == Square(piece.color == .white ? "e1" : "e8")
                return max(abs(df), abs(dr)) == 1 || (onHome && dr == 0 && abs(df) == 2)
            }
        })
    }

    // MARK: Zaman makinesi
    public func view(ply: Int) {
        let target = min(max(ply, 0), game.moves.count)
        guard target != self.ply else { return }
        clearSelection()
        pendingPromotion = nil
        dropHint()
        viewedPly = target == game.moves.count ? nil : target
    }
    public func stepBack() { view(ply: ply - 1) }
    public func stepForward() { view(ply: ply + 1) }
    public func goLive() { viewedPly = nil }

    // MARK: Hamle akışı
    private func changeGame(_ change: (inout Game) -> Void) {
        var next = game
        change(&next)
        result = next.result
        game = next
    }

    /// Hamleyi oynar ve olayını döndürür; yasadışıysa nil.
    private func apply(_ move: Move) -> GameEvent? {
        let before = game.position
        let count = game.moves.count
        changeGame { $0.play(move) }
        guard game.moves.count == count + 1 else { return nil }
        if game.position.isCheck { return .check }
        if move.promotion != nil { return .promotion }
        if before.isCastling(move) { return .castle }
        return before.capturedPiece(by: move) != nil ? .capture : .move
    }

    private func playAsPlayer(_ move: Move) {
        guard isPlayerTurn else { return }
        goLive()
        if case .puzzle(let puzzle) = mode { playPuzzleMove(move, in: puzzle); return }
        let captured = game.position.capturedPiece(by: move) != nil
        guard let event = apply(move) else { emit(.illegal); return }
        note(.player)
        stopEverything()
        updateOpening()
        enqueueReview(game.moves.count - 1)
        completePly(event)
        onDuelMove?(game.moves.count - 1, move)
        guard result == nil else { return }
        if event == .check { say(.inCheck, minor: true) } else if captured { say(.playerCapture, minor: true) }
    }

    private func playAsOpponent(_ move: Move) {
        let captured = game.position.capturedPiece(by: move) != nil
        let castled = game.position.isCastling(move)
        guard let event = apply(move) else { return }
        note(.reply)
        dropHint()
        updateOpening()
        // Oyuncu bu sırada bir taşı tutuyor olabilir: seçim korunur, kareler yenilenir.
        if let square = selected { select(square) }
        completePly(event)
        guard result == nil else { return }
        if event == .check { say(.givesCheck, minor: true) }
        else if move.promotion != nil { say(.promotion, minor: true) }
        else if castled { say(.castle, minor: true) }
        else if captured { say(.ownCapture, minor: true) }
    }

    private func completePly(_ event: GameEvent) {
        if result != nil {
            emit(event)
            finish()
        } else {
            save()
            emit(event)
            beginTurn()
        }
        runAnalysis()
    }

    private func updateOpening() {
        // Açılış kuramı bu derinlikte çoktan biter; son bulunan ad kalır.
        if game.moves.count <= 40 { openingName = OpeningBook.name(for: game) ?? openingName }
    }

    /// Sırası gelen tarafın işini başlatır.
    private func beginTurn() {
        idleTask?.cancel()
        guard !isPuzzle, result == nil else { return }
        guard isPlayerTurn else {
            if !isDuel { startOpponent() }
            return
        }
        idleTask = later(timing.idle) { $0.say(.idle, minor: true) }
        playPremove()
    }

    private func playPremove() {
        guard var move = premove else { return }
        if isPromotion(move) { move.promotion = .queen }
        guard game.position.isLegal(move) else { premove = nil; return }
        // Rakibin hamlesi görünsün diye kısa bir nefes payı.
        premoveTask?.cancel()
        premoveTask = later(timing.premove) { store in
            guard store.premove != nil else { return }
            store.playAsPlayer(move)
        }
    }

    /// Hamle başka Mac'te yapıldıysa cevabı orada hesaplanır. O Mac susarsa iş devralınır.
    private func startOpponent() {
        guard isSyncing, writer != deviceID else { think(); return }
        guard thinking == nil, takeoverTask == nil else { return }
        isThinking = true
        takeoverTask = later(timing.takeover) { $0.think() }
    }

    private func think() {
        takeoverTask?.cancel(); takeoverTask = nil
        guard thinking == nil else { return }
        let token = CancelToken()
        thinking = token
        isThinking = true
        let game = game, opponent = opponent, engine = opponentEngine
        let seed = UInt64.random(in: .min ... .max)
        let pause = Double.random(in: timing.thinking)
        Task.detached(priority: .userInitiated) { [weak self] in
            let start = Date()
            let choice = await Brain.move(of: opponent, in: game, engine: engine, seed: seed, isCancelled: { token.isCancelled })
            let rest = pause - Date().timeIntervalSince(start)
            if rest > 0, !token.isCancelled { try? await Task.sleep(nanoseconds: UInt64(rest * 1e9)) }
            await self?.finishThinking(token, move: choice)
        }
    }

    private func finishThinking(_ token: CancelToken, move: Move?) {
        guard !token.isCancelled, thinking === token else { return }
        thinking = nil
        isThinking = false
        // Motor cevapsız kalsa da oyun kilitlenmez.
        let legal = game.position.legalMoves()
        guard let choice = move.flatMap({ legal.contains($0) ? $0 : nil }) ?? legal.randomElement() else { return }
        playAsOpponent(choice)
    }

    private func finish(speaking: Bool = true) {
        stopEverything()
        guard let result else { return }
        let score = result.winner.map { $0 == playerColor ? 1.0 : 0.0 } ?? 0.5
        if !isDuel, !ledger.contains(gameID) { ratingChange = recordResult(of: currentMatch) }
        noteAccuracy()
        if game.declared == nil {
            evaluation = result.winner.map { $0 == .white ? ChessEngine.mateScore : -ChessEngine.mateScore } ?? 0
            evaluatedPly = game.moves.count
        }
        save()
        emit(score == 1 ? .win : score == 0 ? .loss : .draw)
        // Replikler rakibin ağzındandır: oyuncu kazandıysa rakip kaybetmiştir.
        if speaking { say(score == 1 ? .loss : score == 0 ? .win : .draw) }
        runAnalysis()
    }

    /// Biten maçı deftere işler, puan değişimini döndürür. Birkaç hamle bile oynanmadan bırakılan oyun sayılmaz.
    /// Oyuncunun kurduğu konumdan başlayan maçlar da deftere girmez.
    private func recordResult(of match: Match) -> Int? {
        guard let result = match.game.result, isStandard(match.game) else { return nil }
        guard match.game.declared == nil || playerMoves(in: match) >= 2 else { return nil }
        let score = result.winner.map { $0 == match.playerColor ? 1.0 : 0.0 } ?? 0.5
        let change = ledger.record(id: match.id, score: score, against: Opponent.with(id: match.opponentID),
                                   isAssisted: match.helpCount > Self.freeHelps, match: match, device: deviceID, now: now())
        refreshStats()
        return change
    }

    /// Biten maçın isabetini geçmişe yazar. Koç son hamleleri bitişten sonra da yorumlar; `isLeaving`: beklenmez, masadan kalkılıyor.
    private func noteAccuracy(isLeaving: Bool = false) {
        guard !isPuzzle, !isDuel, result != nil, isLeaving || pendingReviews.isEmpty else { return }
        noteAccuracy(of: currentMatch)
    }

    private func noteAccuracy(of match: Match) {
        guard let accuracy = Self.accuracy(in: match.game, reviews: match.reviews, color: match.playerColor),
              ledger.note(accuracy: Int(accuracy.rounded()), of: match.id) else { return }
        progressVersion += 1
    }

    private func isStandard(_ game: Game) -> Bool { game.startFEN == Position.startFEN }

    private func playerMoves(in match: Match) -> Int {
        match.game.positions.dropLast().filter { $0.sideToMove == match.playerColor }.count
    }

    /// Süren düşünme, ön hamle, ipucu, seçim ve zamanlayıcıları bırakır.
    private func stopEverything() {
        thinking?.cancel(); thinking = nil
        isThinking = false
        analysis?.cancel(); analysis = nil
        takeoverTask?.cancel(); takeoverTask = nil
        for task in [idleTask, premoveTask, replyTask] { task?.cancel() }
        evaluatedPly = nil
        premove = nil
        pendingPromotion = nil
        hint = nil
        isHinting = false
        clearSelection()
    }

    private func dropHint() {
        hint = nil
        isHinting = false
    }

    private func isPlayerMove(_ index: Int) -> Bool {
        game.positions.indices.contains(index) && game.positions[index].sideToMove == playerColor
    }
    private var lastPlayerMoveIndex: Int? { game.moves.indices.last(where: isPlayerMove) }

    // MARK: Çözümleme (koç, değerlendirme çubuğu, ipucu)
    private enum Finding: Sendable {
        case hint(Move?)
        case review(Int, MoveReview?)
        case evaluation(Int, Int?)
    }

    private func enqueueReview(_ index: Int) {
        if settings.coachOn, !isDuel { pendingReviews.insert(index) }
    }

    /// Tek motorla sırayla çalışır; öncelik ipucu, koç, değerlendirme. Her iş bitince sonraki başlar.
    private func runAnalysis() {
        guard analysis == nil, !isPuzzle, !isDuel else { return }
        let game = game, engine = analysisEngine, timing = timing, count = game.moves.count
        let token = CancelToken()
        let isCancelled: @Sendable () -> Bool = { token.isCancelled }
        let job: @Sendable () async -> Finding
        if isHinting {
            job = {
                .hint(await Brain.best(in: game, engine: engine, moveTime: timing.hint, isCancelled: isCancelled)?.move)
            }
        } else if let index = pendingReviews.min() {
            job = {
                var past = game
                past.undo(count - index - 1)
                return .review(index, await Brain.review(of: past, engine: engine, moveTime: timing.review, isCancelled: isCancelled))
            }
        } else if result == nil, evaluatedPly != count {
            job = {
                let best = await Brain.best(in: game, engine: engine, moveTime: timing.evaluation, isCancelled: isCancelled)
                let sign = game.position.sideToMove == .white ? 1 : -1
                return .evaluation(count, best.map { $0.score * sign })
            }
        } else { return }
        analysis = token
        Task.detached(priority: .utility) { [weak self] in
            let finding = await job()
            await self?.finishAnalysis(token, finding)
        }
    }

    private func finishAnalysis(_ token: CancelToken, _ finding: Finding) {
        guard !token.isCancelled, analysis === token else { return }
        analysis = nil
        switch finding {
        case .hint(let move):
            guard isHinting else { break }
            isHinting = false
            guard isPlayerTurn, let move, game.position.isLegal(move) else { break }
            hint = move
            noteHelp()
            save()
            emit(.hint)
            say(.hint, minor: true)
        case .review(let index, let review):
            pendingReviews.remove(index)
            guard let review else { break }
            reviews[index] = review
            noteAccuracy()
            if index == game.moves.count - 1, result == nil { updateEvaluation(review.evaluation) }
            save()
            guard result == nil else { break }
            if review.quality == .blunder { say(.playerBlunder) }
            if review.quality == .brilliant { say(.playerBrilliant) }
        case .evaluation(let count, let score):
            guard count == game.moves.count else { break }
            updateEvaluation(score ?? evaluation)
        }
        runAnalysis()
    }

    private func updateEvaluation(_ value: Int) {
        evaluation = value
        evaluatedPly = game.moves.count
        let old = mood
        mood = currentMood
        guard mood != old, mood != 0 else { return }
        say(mood > 0 ? .winning : .losing, minor: true)
    }

    private var currentMood: Int {
        let score = playerColor == .white ? -evaluation : evaluation
        if abs(score) >= 300 { return score > 0 ? 1 : -1 }
        return abs(score) < 150 ? 0 : mood
    }

    // MARK: Bulmaca
    public func startPuzzle(_ puzzle: Puzzle) {
        startPuzzle(puzzle, moves: [], day: puzzle.id == dailyPuzzle.id ? today : nil)
    }

    private func startPuzzle(_ puzzle: Puzzle, moves: [String], day: Int?) {
        guard let puzzleGame = Game(startFEN: puzzle.fen, uciMoves: moves) else { return }
        noteAccuracy(isLeaving: true)
        stopEverything()
        silence()
        if !isPuzzle { parkedMatch = currentMatch }
        mode = .puzzle(puzzle)
        puzzleDay = day
        puzzleStatus = .solving
        viewedPly = nil
        playerColor = puzzleGame.positions[0].sideToMove
        reviews = [:]
        pendingReviews = []
        evaluation = 0
        openingName = nil
        changeGame { $0 = puzzleGame }
        ratingChange = nil
        manualFlip = false
        guard isReady else { return }
        refreshStats()
        save()
        emit(.started)
    }

    private func playPuzzleMove(_ move: Move, in puzzle: Puzzle) {
        let index = game.moves.count
        guard puzzleStatus == .solving, let event = apply(move) else { return }
        dropHint()
        clearSelection()
        var isMate = false
        if case .checkmate = result { isMate = true }
        let isExpected = index < puzzle.solution.count && puzzle.solution[index] == move.uci
        if isMate || (isExpected && index + 1 >= puzzle.solution.count) {
            puzzleStatus = .solved
            ledger.recordPuzzle(puzzle.id)
            // Gece yarısından önce başlanan bulmaca kendi gününe yazılır.
            if puzzle.id == dailyPuzzle.id {
                ledger.recordDaily(day: today)
            } else if let day = puzzleDay, day == today - 1 {
                ledger.recordDaily(day: day)
            }
            refreshStats()
        } else if !isExpected {
            puzzleStatus = .wrong
        }
        save()
        emit(event)
        switch puzzleStatus {
        case .solved: emit(.puzzleSolved)
        case .wrong: emit(.puzzleFailed)
        case .solving: schedulePuzzleReply()
        }
    }

    private func schedulePuzzleReply() {
        guard case .puzzle(let puzzle) = mode, puzzleStatus == .solving, result == nil, !isPlayerTurn else { return }
        replyTask?.cancel()
        replyTask = later(timing.puzzleReply) { store in
            let index = store.game.moves.count
            guard index < puzzle.solution.count, let move = Move(uci: puzzle.solution[index]),
                  let event = store.apply(move) else { return }
            store.save()
            store.emit(event)
        }
    }

    /// Yanlış hamleden sonra yalnız o hamle geri alınır; diğer durumlarda bulmaca baştan başlar.
    public func retryPuzzle() {
        guard isPuzzle, !game.moves.isEmpty else { return }
        let count = puzzleStatus == .wrong ? 1 : game.moves.count
        stopEverything()
        viewedPly = nil
        changeGame { $0.undo(count) }
        puzzleStatus = .solving
        save()
        emit(.undo)
    }

    public func exitPuzzle() {
        guard isPuzzle, let match = parkedMatch else { return }
        stopEverything()
        parkedMatch = nil
        // Bulmaca sürerken diğer Mac'ten başka rakipli bir maç gelmiş olabilir.
        adopt(match, opponent: Opponent.with(id: match.opponentID))
        save()
        resume()
    }

    /// Yerel takvime göre 1970'ten beri gün
    private var today: Int {
        let date = now()
        let seconds = date.timeIntervalSince1970 + Double(LocalTime.zone(at: date).secondsFromGMT(for: date))
        return Int((seconds / 86_400).rounded(.down))
    }

    // MARK: Olay ve konuşma
    private func emit(_ event: GameEvent) {
        lastEvent = ((lastEvent?.id ?? 0) + 1, event)
        onEvent?(event)
    }

    /// `minor` replikler ekrandaki balonu bölmez. `fallback` varsa rakip susamaz.
    private func say(_ event: OpponentEvent, minor: Bool = false, fallback: String? = nil) {
        guard !isPuzzle, !isDuel, settings.chatterOn || fallback != nil, !minor || speech == nil,
              let line = opponent.line(for: event, seed: .random(in: .min ... .max), context: lineContext, avoiding: recentLines) ?? fallback
        else { return }
        speech = line
        recentLines = (recentLines + [line]).suffix(6)
        speechTask?.cancel()
        speechTask = later(timing.speech) { $0.speech = nil }
    }

    private var lineContext: LineContext {
        LineContext(plies: game.moves.count, isMaterialLost: lastPlayerMoveIndex.map { Coach.leavesMaterial(in: game, at: $0) } ?? false)
    }

    private func silence() {
        speechTask?.cancel()
        speech = nil
    }

    private func later(_ seconds: Double, _ action: @escaping @MainActor (GameStore) -> Void) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }

    private func refreshStats() {
        progressVersion += 1
        let fresh = ledger.stats(today: today)
        if fresh != stats { stats = fresh }
        if solvedDays != ledger.days { solvedDays = ledger.days }
    }

    // MARK: Senkron
    /// Maçta yapılan her değişiklik ize yeni bir kimlik ekler.
    private func note(_ kind: EditKind) {
        trail = trail.suffix(SyncGame.trailLimit - 1) + [kind.newID()]
        updatedAt = max(updatedAt, milliseconds(now()))
        writer = deviceID
    }

    /// Yardımın izi de senkronla taşınır: ötekiler sayıyı izden çıkarır.
    private func noteHelp() {
        helpCount += 1
        note(.help)
    }

    var syncGame: SyncGame { SyncGame(parkedMatch ?? currentMatch) }
    /// Diğer Mac'lerle paylaşılan her şey
    public var syncPayload: SyncPayload { SyncPayload(game: syncGame, ledger: ledger) }

    /// `sharing`: anahtar az önce girildi; bu Mac'in geçmişi ortak deftere taban olarak yazılır.
    func startSyncing(sharing: Bool) {
        isSyncing = true
        guard sharing else { return }
        syncBase = nil
        ledger.share(device: deviceID, now: now())
        refreshStats()
        save()
    }

    func stopSyncing() {
        isSyncing = false
        // Cevap artık başka yerden gelmez.
        if takeoverTask != nil { think() }
    }

    func markSynced(_ edit: String) {
        guard syncBase != edit else { return }
        syncBase = edit
        save()
    }

    func merge(_ other: SyncLedger) {
        let before = ledger
        ledger.merge(other, device: &deviceID)
        guard ledger != before else { return }
        refreshStats()
        save()
    }

    /// Kullanıcı ortak maç olarak bu Mac'tekini seçti.
    func keepLocal(over other: SyncGame) {
        var game = syncGame.joined(with: other)
        game.writer = deviceID
        apply(game)
    }

    /// Diğer Mac'ten gelen maçı masaya koyar. Maçın kendisi geçersizse hiçbir şeyi değiştirmeden false döner.
    @discardableResult func apply(_ incoming: SyncGame) -> Bool {
        let old = parkedMatch ?? currentMatch
        guard incoming != SyncGame(old) else { return true }
        guard var match = incoming.match else { return false }
        let isSameGame = match.id == old.id
        if isSameGame, old.game.result != nil, match.game.result == nil, !match.trail.contains(old.trail.last ?? "") {
            // Buradaki bitiş, oyunun sürdürülen kolunda hiç olmadı.
            ledger.retract(match.id, device: deviceID)
            refreshStats()
        }
        if match.game.result != nil {
            match.ratingChange = ledger.ratingChange(of: match.id) ?? (isSameGame && match.game == old.game ? old.ratingChange : nil)
        }
        match.helpCount = max(match.helpCount, isSameGame ? old.helpCount : 0)
        match.manualFlip = isSameGame && match.playerColor == old.playerColor && old.manualFlip
        // Gerisini bu Mac'in kendi çözümlemesi tamamlar.
        match.evaluation = isSameGame ? old.evaluation : match.reviews.max { $0.key < $1.key }?.value.evaluation ?? 0
        if match.game.declared == nil, let result = match.game.result {
            match.evaluation = result.winner.map { $0 == .white ? ChessEngine.mateScore : -ChessEngine.mateScore } ?? 0
        }

        if parkedMatch != nil {
            parkedMatch = match
            save()
        } else if isSameGame, match.game == old.game, match.playerColor == old.playerColor, match.opponentID == old.opponentID {
            adoptDetails(of: match)
            save()
            // Sırayı bekleyen bu Mac artık yazan taraf olabilir.
            if result == nil, !isPlayerTurn { beginTurn() }
        } else {
            place(match, over: old)
        }
        return true
    }

    /// Ortak maç bitmiş ama hiçbir Mac deftere yazmamışsa (bitişi yazan vazgeçmiş olabilir) burada yazılır.
    func recordMissingResult() {
        let match = parkedMatch ?? currentMatch
        guard match.game.result != nil, !ledger.contains(match.id) else { return }
        let change = recordResult(of: match)
        guard ledger.contains(match.id) else { return }
        if parkedMatch != nil { parkedMatch?.ratingChange = change } else { ratingChange = change }
        save()
    }

    /// Tahtadaki maçı `match` haline getirir; son hamle olağan olayıyla oynanır.
    private func place(_ match: Match, over old: Match) {
        let held = (selected: selected, premove: premove, viewed: viewedPly)
        let before = old.game, after = match.game
        let isSameGame = match.id == old.id && match.playerColor == old.playerColor && match.opponentID == old.opponentID
        let extra = isSameGame && before.result == nil && before.startFEN == after.startFEN && after.moves.starts(with: before.moves)
            ? after.moves.dropFirst(before.moves.count) : []
        stopEverything()

        let event: GameEvent?
        if let last = extra.last {
            if extra.count > 1 { changeGame { game in for move in extra.dropLast() { game.play(move) } } }
            event = apply(last)
            changeGame { $0 = after }
            adoptDetails(of: match)
            evaluation = match.evaluation
            updateOpening()
            if let viewed = held.viewed { viewedPly = viewed }
            // Beklenen cevap geldi: oyuncunun elindeki taş ve ön hamlesi geçerli kalır.
            if extra.count == 1, isPlayerTurn {
                if let square = held.selected { select(square) }
                premove = held.premove
            }
        } else {
            if !isSameGame { silence() }
            adopt(match, opponent: Opponent.with(id: match.opponentID))
            event = !isSameGame ? .started : before.moves == after.moves ? nil : .undo
        }
        save()
        if let event { emit(event) }
        if let result {
            emit(result.winner.map { $0 == playerColor ? .win : .loss } ?? .draw)
        } else {
            beginTurn()
        }
        runAnalysis()
    }

    private func adoptDetails(of match: Match) {
        reviews = match.reviews
        ratingChange = match.ratingChange
        helpCount = match.helpCount
        startedAt = match.startedAt
        trail = match.trail
        updatedAt = match.updatedAt
        writer = match.writer
    }

    // MARK: Gerçek rakip
    /// Masadaki oyunu tahtaya koyar. Yeni hamle olağan olayıyla oynanır; oyuncunun elindeki taş ve ön hamlesi korunur.
    func showDuel(_ game: Game, id: String, color: PieceColor, startedAt: Date, silently: Bool = false) {
        isDuelOpen = true
        let old = currentMatch
        guard old.id != id || old.game != game || old.playerColor != color else { return }
        var match = Match(game: game, playerColor: color, opponentID: opponent.id, startedAt: startedAt)
        match.id = id
        match.manualFlip = old.id == id && old.manualFlip
        if silently { stopEverything(); adopt(match, opponent: opponent) } else { place(match, over: old) }
    }

    func closeDuel() {
        isDuelOpen = false
        stopEverything()
    }

    // MARK: Kayıt
    private var currentMatch: Match {
        var m = Match(game: game, playerColor: playerColor, opponentID: opponent.id, startedAt: startedAt)
        m.reviews = reviews
        m.evaluation = evaluation
        m.manualFlip = manualFlip
        m.counted = ledger.contains(gameID)
        m.ratingChange = ratingChange
        m.helpCount = helpCount
        m.id = gameID
        m.trail = trail
        m.updatedAt = updatedAt
        m.writer = writer
        return m
    }

    /// Maçı tahtaya koyar; bulmaca modundaysa çıkar.
    private func adopt(_ match: Match, opponent: Opponent) {
        if isReady, match.id != gameID { noteAccuracy(isLeaving: true) }
        mode = .match
        puzzleStatus = .solving
        viewedPly = nil
        playerColor = match.playerColor
        self.opponent = opponent
        changeGame { $0 = match.game }
        gameID = match.id
        adoptDetails(of: match)
        pendingReviews = []
        evaluation = match.evaluation
        evaluatedPly = nil
        mood = 0
        mood = currentMood
        openingName = OpeningBook.name(for: game)
        // `didSet` kaydı tetikleyebilir; bu yüzden diğer her şeyden sonra.
        manualFlip = match.manualFlip
    }

    private func save() {
        guard !isDuel else { return }
        var progress: PuzzleProgress?
        if case .puzzle(let puzzle) = mode, puzzleStatus != .solved {
            let moves = puzzleStatus == .wrong ? game.moves.dropLast() : game.moves[...]
            progress = PuzzleProgress(id: puzzle.id, moves: moves.map(\.uci), day: puzzleDay)
        }
        let state = SavedState(match: parkedMatch ?? currentMatch, puzzle: progress, stats: stats, ledger: ledger,
                               device: DeviceIdentity(id: deviceID, host: hostTag), syncBase: syncBase)
        file.save(state) { [weak self] error in
            Task { @MainActor [weak self] in self?.saved(error) }
        }
        onChange?()
    }

    /// Yazılamayan kayıt panelde söylenir ve aralıklarla yeniden denenir.
    private func saved(_ error: Error?) {
        guard let error else {
            guard isSaveFailing else { return }
            isSaveFailing = false
            saveRetryTask?.cancel()
            storageNotice = nil
            return
        }
        isSaveFailing = true
        storageNotice = "Oyun kaydedilemiyor: \(error.explanation)"
        saveRetryTask?.cancel()
        saveRetryTask = later(timing.saveRetry) { $0.save() }
    }

    /// Oyuncu uyarıyı okudu; kayıt hâlâ başarısızsa uyarı sonraki denemede geri gelir.
    public func dismissStorageNotice() { storageNotice = nil }

    private func restore() {
        let loaded = file.load(now: now())
        storageNotice = loaded.notice
        guard let state = loaded.state else { return }
        // 1.0.0'a dönülüp gelindiyse kimlik kayıtta yoktur ama yanındaki dosyada durur.
        let known = state.device ?? loaded.device
        if let device = known, device.host == nil || hostTag == nil || device.host == hostTag { deviceID = device.id }
        let isDowngraded = state.device == nil && deviceID == loaded.device?.id
        ledger = state.ledger ?? SyncLedger(migrating: state.stats ?? PlayerStats(), device: deviceID, isProvisional: isDowngraded, now: now())
        syncBase = state.syncBase
        refreshStats()
        guard let match = state.match else { return }
        if state.ledger == nil, match.counted { ledger.markCounted(match.id, device: deviceID) }
        adopt(match, opponent: Opponent.with(id: match.opponentID))
        if let progress = state.puzzle, let puzzle = PuzzleLibrary.all.first(where: { $0.id == progress.id }) {
            startPuzzle(puzzle, moves: progress.moves, day: progress.day)
        }
    }
}
