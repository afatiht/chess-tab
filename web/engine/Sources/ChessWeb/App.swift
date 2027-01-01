import CHost
import ChessCore
import ChessPlay
import FoundationEssentials
import SudokuCore

/// Sayfanın arkasındaki oyun: maç, senkron ve masalar.
@MainActor final class App {
    static let shared = App()

    private let settings = AppSettings()
    private let store: GameStore
    private let sudoku: SudokuStore
    private let sync: Sync
    private let hub: Hub

    private init() {
        let announce: (GameEvent) -> Void = { event in _ = "\(event)".withBytes { host_event($0, $1) } }
        store = GameStore(settings: settings)
        store.onEvent = announce
        sudoku = SudokuStore(settings: settings)
        sudoku.onEvent = announce
        sync = Sync(store: store)
        hub = Hub(settings: settings, onEvent: announce)
    }

    func start() {
        sync.start()
        hub.start()
        store.resume()
    }

    func networkChanged(isReachable: Bool) {
        sync.networkChanged(isReachable: isReachable)
        hub.networkChanged(isReachable: isReachable)
    }

    func lobbyAnswered(_ id: Int32, secret: String?) { hub.lobbyAnswered(id, secret: secret) }

    // MARK: Görüntü

    func snapshot(table id: String?) -> Snapshot {
        let stats = store.stats
        func side(_ side: SyncConflict.Side) -> Snapshot.Side {
            .init(opponent: side.opponent.id, detail: side.isFinished ? "bitti" : "\(side.moveCount) hamle",
                  time: side.updatedAt.timeIntervalSince1970 * 1000)
        }
        let headline = hub.headline
        let daily = store.dailyPuzzle
        return Snapshot(
            settings: .init(theme: settings.themeID, pieces: settings.pieceSetID, sound: settings.soundOn, evalBar: settings.showEvalBar,
                            targets: settings.showLegalMoves, coordinates: settings.showCoordinates, coach: settings.coachOn,
                            detailed: settings.coachDetailOn, chatter: settings.chatterOn, sudokuChecks: settings.sudokuChecksOn,
                            volume: settings.volume),
            active: settings.activeGame.rawValue,
            game: makeStoreView(store, settings: settings),
            sudoku: makeSudokuView(sudoku),
            duel: hub.table(id).map { makeDuelView($0, settings: settings) },
            sync: .init(status: sync.status.rawValue, devices: sync.deviceCount, key: sync.key?.text, problem: sync.problem,
                        local: sync.conflict.map { side($0.local) }, remote: sync.conflict.map { side($0.remote) }),
            hub: .init(nick: hub.nick, tables: hub.tables.map { table in
                let s = table.session
                return .init(id: s.id, summary: s.summary, nick: s.rivalNick, mine: s.myWins, rival: s.rivalWins, played: s.gamesPlayed > 0,
                             online: s.isRivalOnline, myTurn: s.isMyTurn, news: s.hasNews)
            }, turns: hub.tables.filter(\.session.isMyTurn).count, searching: hub.isSearching, searchProblem: hub.searchProblem,
                       saveProblem: hub.saveProblem, matched: hub.matched, newsTable: headline?.id, newsText: headline?.text),
            stats: .init(rating: stats.rating, games: stats.games, wins: stats.wins, draws: stats.draws, losses: stats.losses,
                         streak: stats.streak, bestStreak: stats.bestStreak, solved: Set(stats.solvedPuzzles).count, puzzleStreak: store.puzzleStreak,
                         beaten: stats.winsByOpponent,
                         matched: Opponent.all.min { abs($0.rating - stats.rating) < abs($1.rating - stats.rating) }?.id,
                         rank: Rank.of(stats.rating).name, version: store.progressVersion),
            daily: .init(goal: daily.goal, solved: store.isDailySolved, open: store.mode == .puzzle(daily)),
            notice: store.storageNotice, abandonment: store.abandonment.map { "\($0)" },
            untouched: store.mode == .match && store.game.moves.isEmpty && store.game.startFEN == Position.startFEN && store.result == nil)
    }

    // MARK: Eylemler

    struct Command: Decodable {
        var name: String
        /// Verilirse o masanın tahtası, yoksa maç
        var table: String?
        var square, other, number: Int?
        var text: String?
        var isOn: Bool?
        var value: Double?
    }
    struct Reply: Encodable {
        var ok = true
        var text, problem: String?
    }

    func perform(_ command: Command) -> Reply {
        let board = hub.table(command.table)?.session.store ?? store
        let duel = hub.table(command.table)?.session
        func square(_ index: Int?) -> Square? { index.flatMap { (0..<64).contains($0) ? Square($0) : nil } }
        func attempt(_ body: () throws -> String?) -> Reply {
            do { return Reply(text: try body()) } catch {
                return Reply(ok: false, problem: (error as? LocalizedError)?.errorDescription ?? "Bir şey ters gitti.")
            }
        }
        let isOn = command.isOn ?? false

        switch command.name {
        // Tahta
        case "tap": square(command.square).map(board.tap)
        case "beginDrag": square(command.square).map(board.beginDrag(from:))
        case "drop":
            guard let from = square(command.square), let to = square(command.other) else { break }
            return Reply(ok: board.drop(from: from, to: to))
        case "promote": command.number.flatMap(PieceKind.init(rawValue:)).map(board.choosePromotion)
        case "cancelPromotion": board.cancelPromotion()
        case "clearSelection":
            board.clearSelection()
            if let move = board.premove {
                // Tahtaya dokunmak ön hamleyi bozar; dokunuşun yaptığı seçim de geri bırakılır.
                board.tap(move.from)
                board.clearSelection()
            }
        case "view":
            guard let ply = command.number else { break }
            if ply >= board.game.moves.count { board.goLive() } else { board.view(ply: max(0, ply)) }
        case "back": board.stepBack()
        case "forward": board.stepForward()
        case "live": board.goLive()
        case "flip": board.manualFlip.toggle()
        // Maç
        case "newGame":
            store.newGame(color: command.text.flatMap(ColorChoice.init(rawValue:)) ?? .white,
                          opponent: Opponent.all[min(max(command.number ?? 0, 0), Opponent.all.count - 1)])
        case "rematch": store.newGame(color: store.playerColor == .white ? .black : .white, opponent: store.opponent)
        case "undo": if store.canUndo { store.undo() }
        case "hint": store.requestHint()
        case "resign": store.resign()
        case "offerDraw": store.offerDraw()
        case "dailyPuzzle": if store.mode != .puzzle(store.dailyPuzzle) { store.startPuzzle(store.dailyPuzzle) }
        case "retryPuzzle": store.retryPuzzle()
        case "exitPuzzle": if store.mode != .match { store.exitPuzzle() }
        case "resetStats": store.resetStats()
        // `number`: son kaç maç (0: hepsi, yoksa olağan dönem), `other`: geçmişten kaç satır
        case "progress":
            let view = makeProgressView(store, span: command.number, rows: max(0, command.other ?? 0))
            return Reply(text: (try? JSONEncoder().encode(view)).map { String(decoding: $0, as: UTF8.self) })
        case "dismissNotice": store.dismissStorageNotice()
        case "pgn": return Reply(text: duel.map { $0.pgn(myNick: hub.nick) } ?? store.pgn)
        case "fen": return Reply(text: board.fen)
        case "checkFEN": return Reply(problem: GameStore.problem(withFEN: command.text ?? ""))
        case "loadFEN": return Reply(ok: store.load(fen: command.text ?? ""))
        case "save":
            store.saveNow()
            sudoku.saveNow()
        // Sudoku
        case "game": if let kind = command.text.flatMap(GameKind.init(rawValue:)) { settings.activeGame = kind }
        case "sudokuNew": sudoku.start(SudokuLevel(rawValue: command.number ?? 0) ?? .easy)
        case "sudokuDaily": sudoku.startDaily()
        case "sudokuRestart": sudoku.restart()
        case "sudokuSelect": command.square.map(sudoku.select)
        // `number`: sağa, `other`: aşağı
        case "sudokuMove": sudoku.moveSelection(dx: command.number ?? 0, dy: command.other ?? 0)
        case "sudokuEnter": command.number.map(sudoku.enter)
        case "sudokuErase": sudoku.erase()
        case "sudokuNotes": sudoku.isNoting = isOn
        case "sudokuUndo": sudoku.undo()
        case "sudokuHint": sudoku.requestHint()
        case "sudokuDismissHint": sudoku.dismissHint()
        // Süre yalnız sudoku ekranı göz önündeyken işler.
        case "sudokuActive": sudoku.setActive(isOn)
        case "sudokuChecks": settings.sudokuChecksOn = isOn
        case "dismissSudokuNotice": sudoku.dismissStorageNotice()
        // Ayarlar
        case "theme": if let id = command.text { settings.themeID = id }
        case "pieces": if let id = command.text { settings.pieceSetID = id }
        case "sound": settings.soundOn = isOn
        case "volume": settings.volume = min(1, max(0, command.value ?? 0.6))
        case "evalBar": settings.showEvalBar = isOn
        case "targets": settings.showLegalMoves = isOn
        case "coordinates": settings.showCoordinates = isOn
        case "coach": settings.coachOn = isOn
        case "detailed": settings.coachDetailOn = isOn
        case "chatter": settings.chatterOn = isOn
        // Senkron
        case "createKey": return attempt { try sync.enable(SyncKey()); return nil }
        case "enterKey": return attempt { try sync.enable(SyncKey(parsing: command.text ?? "")); return nil }
        case "endSync": return attempt { try sync.disable(); return nil }
        case "retrySync": sync.reconnect()
        case "resolve": sync.resolve(keepingLocal: isOn)
        // Masalar
        case "reroll": hub.rerollNick()
        case "nick": return Reply(ok: hub.setNick(command.text ?? ""))
        case "invite": return attempt { try hub.invite() }
        case "join": return attempt { try hub.join(command.text ?? "") }
        case "leave": hub.leave(command.table)
        case "search": if isOn { hub.startSearch() } else { hub.stopSearch() }
        case "watch": hub.watch(command.table)
        case "duelResign": duel?.resign()
        case "duelDraw": duel?.offerDraw()
        case "duelAnswer": duel?.answerDraw(accept: isOn)
        case "duelRematch": duel?.askRematch()
        case "say": command.number.map { duel?.say($0) }
        // Ortam
        case "woke":
            sync.wokeUp()
            hub.wokeUp()
        default: return Reply(ok: false, problem: "Bilinmeyen komut: \(command.name)")
        }
        return Reply()
    }
}
