import ChessCore
import ChessPlay
import FoundationEssentials
import WASILibc

// Sayfanın çizeceği her şey. Metinler Mac ekranlarındakiyle aynıdır; sayfa yalnız çizer.

struct Snapshot: Encodable {
    struct Settings: Encodable {
        var theme, pieces: String
        var sound, evalBar, targets, coordinates, coach, detailed, chatter, sudokuChecks: Bool
        var volume: Double
    }
    struct Side: Encodable {
        var opponent, detail: String
        var time: Double
    }
    struct SyncView: Encodable {
        var status: String
        var devices: Int
        var key, problem: String?
        var local, remote: Side?
    }
    struct Row: Encodable {
        var id, summary: String
        var nick: String?
        var mine, rival: Int
        var played, online, myTurn, news: Bool
    }
    struct HubView: Encodable {
        var nick: String
        var tables: [Row]
        var turns: Int
        var searching: Bool
        var searchProblem, saveProblem, matched: String?
        var newsTable, newsText: String?
    }
    struct Stats: Encodable {
        var rating, games, wins, draws, losses, streak, bestStreak, solved, puzzleStreak: Int
        var beaten: [String: Int]
        var matched: String?
        var rank: String
        /// Defter değişince artar; `progress` komutunun cevabı o zaman eskir.
        var version: Int
    }
    struct Daily: Encodable {
        var goal: String
        var solved, open: Bool
    }

    var settings: Settings
    /// Açık duran oyun: "chess", "sudoku"
    var active: String
    var game: StoreView
    var sudoku: SudokuView
    var duel: DuelView?
    var sync: SyncView
    var hub: HubView
    var stats: Stats
    var daily: Daily
    var notice: String?
    /// "loss", "discarded"
    var abandonment: String?
    var untouched: Bool
}

/// Tek tahta: maç, bulmaca ya da masa
struct StoreView: Encodable {
    struct Coach: Encodable {
        /// Yorumsuz bilgi
        var icon: String?
        var san, quality, title: String?
        var text: String
    }
    struct Badge: Encodable {
        var square: Int
        var quality: String
        var ply: Int
    }
    struct Ending: Encodable {
        var title, reason, winner: String
        var isWin: Bool
        var note: String?
        var change: Int?
        var fallen: Int?
    }
    struct Event: Encodable {
        var id: Int
        var name: String
    }

    var isMatch: Bool
    var opponent: String
    var puzzleTitle, puzzleGoal, puzzleStatus: String?
    var status: String
    var speech, opening: String?
    var accuracy: Int?
    /// a1…h8, boş kare "."
    var board: String
    var player, bottom, turn: String
    var ply, count: Int
    var live, thinking, hinting, playerTurn, canUndo, canHint: Bool
    var last, hint, premove, promotion: [Int]?
    var check, selected: Int?
    var targets, movable: [Int]
    var share: Double
    var evaluation: String
    /// Üstteki ve alttaki tarafın aldıkları, taş farkı
    var taken: [String]
    var lead: [Int]
    var coach: Coach?
    var badge: Badge?
    var moves: [String]
    /// Hamle sırası → "4." ya da "4…"
    var numbers: [String?]
    var qualities: [String: String]
    /// yarım hamle, alttaki tarafın kazanma olasılığı
    var graph: [[Double]]
    var ending: Ending?
    var event: Event?
    /// Rakibin son hamlesinin okunuşu
    var spoken: String?
}

struct DuelView: Encodable {
    var id: String
    var nick: String?
    var presence, status: String
    var problem, remark, code, invitation, waitingTitle, waitingNote: String?
    var leaving: String
    var online, hasBoard, running, drawOffer, canOfferDraw, rivalGone, wantsRematch, rematchAsked: Bool
    var color, score: String?
    var mine, rival, draws, played, number: Int
    var store: StoreView
}

/// Defter ekranının grafikleri ve geçmiş oyunları. Yalnız o ekran açıkken `progress` komutuyla istenir.
struct ProgressView: Encodable {
    struct Step: Encodable {
        var name: String
        var floor: Int
        var regular: String?
    }
    struct Point: Encodable {
        var rating: Int
        var caption: String
        var change: Int?
        var accuracy: Int?
        var trend: Double?
    }
    struct Line: Encodable {
        var name: String
        var floor: Int
        var isTrailing: Bool
    }
    struct Row: Encodable {
        var id, opponent, outcome, letter, title, when, detail: String
        var change, accuracy: Int?
        var rating: Int
    }
    struct Rivalry: Encodable {
        var opponent: String
        var wins, draws, losses: Int
    }

    var rank, rankNote: String
    var settlingNote, rivalryNote: String?
    var best: Int
    var ratio: Double
    var next: Step?
    var floor: Int
    var steps: [Step]

    /// Bakılabilecek dönemler ve gösterilen; 0: bütün maçlar
    var spans: [Int]
    var span: Int
    var points: [Point]
    var first, last: Int
    var low, high: Int
    var ticks: [Int]
    var lines: [Line]
    var accuracyLow: Int
    var accuracyTicks: [Int]
    var change: Int
    var score, accuracy, moves: Int?

    var rows: [Row]
    var known: Int
    var rivalries: [Rivalry]
}

@MainActor func makeProgressView(_ store: GameStore, span: Int?, rows: Int) -> ProgressView {
    let progress = store.progress, rank = progress.rank
    let span = span.map { $0 > 0 ? $0 : nil }.flatMap { progress.spans.contains($0) ? .some($0) : .none } ?? progress.usualSpan
    let slice = progress.slice(span)
    func step(_ rank: Rank) -> ProgressView.Step { .init(name: rank.name, floor: rank.floor, regular: rank.regular?.id) }
    let accuracies = Dictionary(uniqueKeysWithValues: slice.accuracies.map { ($0.id, $0) })
    return ProgressView(
        rank: rank.name, rankNote: progress.rankNote, settlingNote: progress.settlingNote, rivalryNote: progress.rivalryNote,
        best: progress.best, ratio: rank.progress(at: progress.stats.rating), next: rank.next.map(step), floor: rank.floor, steps: Rank.all.map(step),
        spans: progress.spans.map { $0 ?? 0 }, span: span ?? 0,
        points: slice.points.map {
            .init(rating: $0.rating, caption: $0.caption, change: $0.game?.change, accuracy: accuracies[$0.id]?.value, trend: accuracies[$0.id]?.trend)
        },
        first: slice.first, last: slice.last, low: slice.range.lowerBound, high: slice.range.upperBound, ticks: slice.ticks,
        lines: slice.thresholds.map { .init(name: $0.rank.name, floor: $0.rank.floor, isTrailing: $0.isTrailing) },
        accuracyLow: slice.accuracyRange.lowerBound, accuracyTicks: slice.accuracyTicks, change: slice.change,
        score: slice.score, accuracy: slice.averageAccuracy, moves: slice.averageMoves,
        rows: progress.games.suffix(rows).reversed().map {
            .init(id: $0.id, opponent: $0.opponent.id, outcome: $0.outcome.rawValue, letter: $0.outcome.letter, title: $0.outcome.title,
                  when: $0.when, detail: $0.detail, change: $0.change, accuracy: $0.accuracy, rating: $0.rating)
        },
        known: progress.games.count,
        rivalries: progress.rivalries.map { .init(opponent: $0.id, wins: $0.wins, draws: $0.draws, losses: $0.losses) })
}

extension PieceColor { var code: String { self == .white ? "w" : "b" } }

private func moveCode(_ move: Move?) -> [Int]? { move.map { [$0.from.index, $0.to.index] } }

@MainActor func makeStoreView(_ store: GameStore, settings: AppSettings, rival: String? = nil) -> StoreView {
    let position = store.displayedPosition
    let bottom = store.bottomColor
    let isMatch = store.mode == .match
    let game = store.game

    func captured(by color: PieceColor) -> String {
        let pieces = zip(game.moves.prefix(store.ply), game.positions)
            .compactMap { move, before in before.sideToMove == color ? before.capturedPiece(by: move) : nil }
            .sorted { $0.kind.rawValue > $1.kind.rawValue }
        return String(pieces.map(\.fenCharacter))
    }
    let material = position.board.reduce(0) { sum, piece in
        piece.map { sum + ($0.color == bottom ? $0.kind.value : -$0.kind.value) } ?? sum
    }

    // Beyaz gözünden değer; geçmişte en yakın değerlendirme
    var centipawns = store.evaluation
    if !store.isLive {
        let known = stride(from: store.ply - 1, through: 0, by: -1).lazy.compactMap { store.reviews[$0]?.evaluation }.first
        centipawns = known ?? ChessEngine.evaluate(position) * (position.sideToMove == .white ? 1 : -1)
    }
    var white = Coach.winProbability(centipawns)
    var evaluation = evaluationText(centipawns)
    if store.isLive, let result = store.result {
        white = result.winner.map { $0 == .white ? 1 : 0 } ?? 0.5
        evaluation = result.winner.map { ($0 == .white ? "Beyaz" : "Siyah") + " kazandı" } ?? "Berabere"
    }
    let clamped = min(1, max(0, white))

    var qualities: [String: String] = [:], graph: [[Double]] = []
    for index in store.reviews.keys.sorted() where index < game.moves.count {
        guard let review = store.reviews[index] else { continue }
        if settings.coachOn { qualities[String(index)] = review.quality.rawValue }
        let chance = Coach.winProbability(review.evaluation)
        graph.append([Double(index + 1), bottom == .white ? chance : 1 - chance])
    }

    let numbers: [String?] = game.moves.indices.map { index in
        let before = game.positions[index]
        if before.sideToMove == .white { return "\(before.fullmoveNumber)." }
        return index == 0 ? "\(before.fullmoveNumber)…" : nil
    }

    var badge: StoreView.Badge?
    if settings.coachOn, let review = store.displayedReview,
       let ply = (0..<store.ply).last(where: { game.positions[$0].sideToMove == store.playerColor }) {
        badge = .init(square: game.moves[ply].to.index, quality: review.quality.rawValue, ply: ply)
    }

    var puzzleTitle: String?, puzzleGoal: String?
    if case .puzzle(let puzzle) = store.mode {
        puzzleTitle = store.dailyPuzzle.id == puzzle.id ? "Günün bulmacası" : "Bulmaca"
        puzzleGoal = puzzle.goal
    }

    var spoken: String?
    if let move = game.lastMove, game.positions[game.moves.count - 1].sideToMove != store.playerColor {
        spoken = describe(move, from: game.positions[game.moves.count - 1], to: game.position)
    }

    return StoreView(
        isMatch: isMatch, opponent: store.opponent.id, puzzleTitle: puzzleTitle, puzzleGoal: puzzleGoal,
        puzzleStatus: isMatch ? nil : "\(store.puzzleStatus)", status: isMatch ? matchStatus(store) : puzzleStatus(store),
        speech: isMatch ? store.speech : nil, opening: isMatch ? store.openingName : nil,
        accuracy: settings.coachOn && isMatch ? store.accuracy.map { Int($0.rounded()) } : nil,
        board: String(position.board.map { $0?.fenCharacter ?? "." }),
        player: store.playerColor.code, bottom: bottom.code, turn: position.sideToMove.code,
        ply: store.ply, count: game.moves.count,
        live: store.isLive, thinking: store.isThinking, hinting: store.isHinting, playerTurn: store.isPlayerTurn, canUndo: store.canUndo,
        canHint: store.isPlayerTurn && store.isLive && !store.isHinting && store.hint == nil && store.pendingPromotion == nil,
        last: moveCode(store.displayedLastMove), hint: store.isLive ? moveCode(store.hint) : nil,
        premove: store.isLive ? moveCode(store.premove) : nil, promotion: store.isLive ? moveCode(store.pendingPromotion) : nil,
        check: position.isCheck ? position.kingSquare(position.sideToMove).index : nil,
        selected: store.isLive ? store.selected?.index : nil, targets: store.isLive ? store.targets.map(\.index).sorted() : [],
        movable: Square.all.filter { store.canDrag(from: $0) }.map(\.index),
        share: bottom == .white ? clamped : 1 - clamped, evaluation: evaluation,
        taken: [captured(by: bottom.opposite), captured(by: bottom)], lead: isMatch ? [-material, material] : [0, 0],
        coach: coach(store, settings: settings), badge: badge,
        moves: game.sans.map(turkishSAN), numbers: numbers, qualities: qualities, graph: settings.coachOn && isMatch ? graph : [],
        ending: ending(store, rival: rival), event: store.lastEvent.map { .init(id: $0.id, name: "\($0.event)") }, spoken: spoken)
}

@MainActor private func matchStatus(_ store: GameStore) -> String {
    if !store.isLive { return "Geçmişe bakıyorsun: \(store.ply)/\(store.game.moves.count)" }
    if store.result != nil { return "Oyun bitti." }
    if store.isThinking { return "Rakibin düşünüyor…" }
    if !store.isPlayerTurn { return "Sıra rakibinde." }
    return store.displayedPosition.isCheck ? "Şah! Sıra sende." : "Sıra sende."
}

@MainActor private func puzzleStatus(_ store: GameStore) -> String {
    switch store.puzzleStatus {
    case .solving: return "En güçlü hamleyi bul."
    case .wrong: return "Bu değil. Bir daha dene."
    case .solved: return store.puzzleStreak > 1 ? "Çözdün! \(store.puzzleStreak) gündür aralıksız." : "Çözdün! Eline sağlık."
    }
}

private func evaluationText(_ centipawns: Int) -> String {
    if let mate = ChessEngine.mateDistance(centipawns) {
        return "\(mate > 0 ? "Beyaz" : "Siyah") \(max(1, abs(mate))) hamlede mat ediyor"
    }
    if abs(centipawns) < 30 { return "Konum dengede" }
    let tenths = Int((Double(abs(centipawns)) / 10).rounded())
    return "\(centipawns > 0 ? "Beyaz" : "Siyah") \(tenths / 10),\(tenths % 10) piyon önde"
}

@MainActor private func coach(_ store: GameStore, settings: AppSettings) -> StoreView.Coach? {
    if store.isHinting { return .init(icon: "lightbulb", text: "Koç tahtaya bakıyor…") }
    if store.isLive, let hint = store.hint {
        let position = store.displayedPosition
        let words = settings.coachDetailOn ? MoveWords.describe(hint, in: position) : turkishSAN(position.san(hint))
        return .init(icon: "lightbulb.fill", text: "İpucu: \(words)")
    }
    if store.isLive, store.premove != nil { return .init(icon: "forward.fill", text: "Ön hamlen hazır, sıra sana gelince oynanacak.") }
    guard store.mode == .match else { return nil }
    if store.game.moves.isEmpty { return .init(icon: "hand.tap", text: "Oynamak için bir taşa dokun ya da onu sürükle.") }
    guard settings.coachOn else { return nil }
    for index in [store.ply - 1, store.ply - 2] {
        guard let review = store.reviews[index] else { continue }
        return .init(san: index < store.game.sans.count ? turkishSAN(store.game.sans[index]) : "", quality: review.quality.rawValue,
                     title: review.quality.title, text: review.text(detailed: settings.coachDetailOn))
    }
    return nil
}

/// `rival`: gerçek rakibin adı; nil ise müdavimle oynanan maç
@MainActor private func ending(_ store: GameStore, rival: String?) -> StoreView.Ending? {
    guard let result = store.result, store.mode == .match else { return nil }
    let isWin = result.winner == store.playerColor
    let name = rival ?? store.opponent.name
    let reason: String
    switch result {
    case .checkmate:
        reason = !isWin ? "Şah mat. Bu eli \(name) aldı." : rival == nil ? "Şah mat. \(name) seni tebrik ediyor." : "Şah mat. Eline sağlık!"
    case .resignation:
        reason = !isWin ? "Oyunu terk ettin." : rival.map { "\($0) oyunu terk etti." } ?? "Rakibin oyunu terk etti."
    case .draw(let why):
        switch why {
        case .stalemate: reason = "Pat: şah tehdit altında değil ama oynanacak hamle yok."
        case .repetition: reason = "Aynı konum üç kez tekrarlandı."
        case .fiftyMoves: reason = "Elli hamle kuralı: taş alınmadı, piyon sürülmedi."
        case .insufficientMaterial: reason = "Mat etmeye yetecek taş kalmadı."
        case .agreement: reason = "Beraberlikte anlaştınız."
        }
    }
    return .init(title: result.winner == nil ? "Berabere" : isWin ? "Kazandın!" : "Kaybettin", reason: reason,
                 winner: result.winner?.code ?? "", isWin: isWin, note: store.resultNote, change: store.ratingChange,
                 fallen: store.isLive ? result.winner.map { store.displayedPosition.kingSquare($0.opposite).index } : nil)
}

/// "Siyah at, b8, c6, piyon alır, şah"
private func describe(_ move: Move, from before: Position, to after: Position) -> String? {
    guard let piece = before[move.from] else { return nil }
    func name(_ kind: PieceKind) -> String { ["piyon", "at", "fil", "kale", "vezir", "şah"][kind.rawValue] }
    let side = piece.color == .white ? "Beyaz " : "Siyah "
    var parts: [String]
    if before.isCastling(move) {
        parts = [side + (move.to.file == 6 ? "kısa rok" : "uzun rok")]
    } else {
        parts = [side + name(piece.kind), move.from.name, move.to.name]
        if let taken = before.capturedPiece(by: move) { parts.append(name(taken.kind) + " alır") }
        if let kind = move.promotion { parts.append("terfi: " + name(kind)) }
    }
    if after.isCheck { parts.append(after.hasLegalMove ? "şah" : "şah mat") }
    return parts.joined(separator: ", ")
}

// MARK: Masalar

extension DuelSession {
    /// Listede ve başlıkta tek satırlık durum
    var summary: String {
        if problem != nil { return "Masa durduruldu" }
        if isWaitingForRival { return kind == .stranger ? "Rakibin geliyor…" : isGuest ? "Arkadaşın bekleniyor" : "Davet bekliyor" }
        if isRivalGone { return "Masadan kalktı" }
        if isRematchAsked { return "Rövanş istiyor" }
        if !isRunning { return wantsRematch ? "Rövanş cevabı bekleniyor" : "Oyun bitti" }
        if hasDrawOffer { return "Beraberlik öneriyor" }
        return isMyTurn ? "Sıra sende" : "Sıra onda"
    }
}

@MainActor func makeDuelView(_ table: Table, settings: AppSettings) -> DuelView {
    let session = table.session, store = session.store
    let hasBoard = session.state.game != nil
    var status = ""
    if hasBoard && !store.isLive {
        status = "Geçmişe bakıyorsun: \(store.ply)/\(store.game.moves.count)"
    } else if !table.isOnline && session.problem == nil {
        status = session.isSettled || session.isWaitingForRival ? "Bağlantı yok, yeniden deneniyor." : "Bağlantı yok. Hamlen bağlanınca gönderilecek."
    } else if session.isWaitingForRival {
        status = ""
    } else if session.isRivalGone {
        status = "Rakibin masadan kalktı."
    } else if store.result != nil {
        status = session.isRematchAsked ? "Rövanş istiyor." : session.wantsRematch ? "Rövanş istedin, cevabı bekleniyor." : "Oyun bitti."
    } else if store.premove != nil {
        status = "Ön hamlen hazır, sıra sana gelince oynanacak."
    } else if session.isMyTurn {
        status = store.displayedPosition.isCheck ? "Şah! Sıra sende." : "Sıra sende."
    } else {
        status = session.hasOfferedDraw ? "Beraberlik önerdin. Sıra rakibinde." : "Sıra rakibinde."
    }

    var leaving = "Masa ve skor silinir. Kalkıyor musun?"
    if session.isRunning, !store.game.moves.isEmpty {
        leaving = "Süren oyunu terk etmiş sayılırsın. Kalkıyor musun?"
    } else if session.problem == nil, session.isWaitingForRival {
        leaving = session.isGuest || session.kind == .stranger ? "Masa listenden silinir. Vazgeçiyor musun?" : "Davet kodu geçersiz olur. Vazgeçiyor musun?"
    }

    var title: String?, note: String?, code: String?
    if !hasBoard {
        if session.problem != nil {
            title = "Bu masada oynanamıyor"
        } else if session.kind == .stranger {
            title = "Rakibin masaya geliyor…"
        } else if session.isGuest {
            title = table.isOnline ? "Arkadaşın bekleniyor" : "Masaya bağlanılıyor…"
            note = table.isOnline
                ? "Masaya oturdun; arkadaşının daveti henüz ulaşmamış. O bağlanınca oyun kendiliğinden başlar."
                : "Bağlantı kurulunca masaya oturacaksın. Kodu yeniden girmen gerekmez."
        } else {
            title = "Masan hazır, arkadaşını çağır"
            code = session.code.text
            note = "Bu kod yalnız bir arkadaşın içindir ve ilk giren oturur. Sayfayı kapatabilirsin; masan burada seni bekler."
        }
    }

    let base = "Sen \(session.myWins) · Rakip \(session.rivalWins)"
    return DuelView(
        id: session.id, nick: session.rivalNick,
        presence: session.isWaitingForRival ? session.summary : session.isRivalGone ? "Masadan kalktı" : session.isRivalOnline ? "Masada" : "Şu an çevrimdışı",
        status: status, problem: session.problem, remark: session.remark, code: code, invitation: code == nil ? nil : session.code.invitation,
        waitingTitle: title, waitingNote: note, leaving: leaving, online: session.isRivalOnline, hasBoard: hasBoard,
        running: session.isRunning, drawOffer: session.hasDrawOffer && store.isLive, canOfferDraw: session.canOfferDraw,
        rivalGone: session.isRivalGone, wantsRematch: session.wantsRematch, rematchAsked: session.isRematchAsked,
        color: session.myColor.map { $0 == .white ? "beyaz" : "siyah" },
        score: session.gamesPlayed == 0 ? nil : session.state.draws > 0 ? base + " · Berabere \(session.state.draws)" : base,
        mine: session.myWins, rival: session.rivalWins, draws: session.state.draws, played: session.gamesPlayed,
        number: session.state.game?.number ?? 0, store: makeStoreView(store, settings: settings, rival: session.rivalNick ?? "Rakibin"))
}
