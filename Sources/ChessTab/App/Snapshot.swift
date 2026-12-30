import AppKit
import ChessCore
import ChessPlay
import SwiftUI

/// `ChessTab --snapshot <klasör>`: ekranları PNG olarak çizer. Gerçek kayıt ve ayarlara dokunmaz.
@MainActor enum Snapshot {
    private static let scale: CGFloat = 2

    static func run(directory: URL) -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()

        let files = FileManager.default
        let id = UUID().uuidString
        let scratch = files.temporaryDirectory.appendingPathComponent("ChessTab-snapshot-\(id)", isDirectory: true)
        let suite = "ChessTab.snapshot.\(id)"
        guard let defaults = UserDefaults(suiteName: suite) else { return fail("Geçici ayarlar açılamadı.") }
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? files.removeItem(at: scratch)
        }

        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            try renderAll(to: directory, scratch: scratch, defaults: defaults)
            return 0
        } catch {
            return fail(error.localizedDescription)
        }
    }

    private static func fail(_ message: String) -> Int32 {
        FileHandle.standardError.write(Data("Görüntü alınamadı: \(message)\n".utf8))
        return 1
    }

    private static func renderAll(to directory: URL, scratch: URL, defaults: UserDefaults) throws {
        let settings = AppSettings(defaults: defaults)
        settings.soundOn = false
        settings.preferredBoardSize = 400
        let state = PanelState(defaults: defaults)

        func makeStore(_ name: String) throws -> GameStore {
            let folder = scratch.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return GameStore(settings: settings, directory: folder)
        }
        func shoot(_ name: String, _ store: GameStore, _ screen: Screen = .game) throws {
            let view = RootView(store: store, settings: settings, panel: state, initialScreen: screen)
            try render(view, to: directory.appendingPathComponent(name + ".png"))
        }

        let white = try makeStore("beyaz")
        play(white, as: .white, moves: ["e2e4", "g1f3", "f1c4", "e1g1", "d2d3", "b1c3", "c1e3", "h2h3"], count: 6)
        for theme in BoardTheme.all {
            settings.themeID = theme.id
            try shoot("oyun-\(theme.id)", white)
        }
        settings.themeID = "ceviz"
        settings.coachDetailOn = true
        try shoot("oyun-detayli", white)
        settings.coachDetailOn = false
        try shoot("yeni-oyun", white, .newGame)
        try shoot("ayarlar", white, .settings)
        settings.pieceSetID = "selcuklu"
        try shoot("taslar-selcuklu", white)
        settings.pieceSetID = "klasik"

        let broken = scratch.appendingPathComponent("bozuk", isDirectory: true)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data("bozuk".utf8).write(to: broken.appendingPathComponent("state.json"))
        try shoot("kayit-uyarisi", try makeStore("bozuk"))

        let puzzles = try makeStore("bulmaca")
        puzzles.startPuzzle(PuzzleLibrary.daily(day: 0))
        try shoot("bulmaca", puzzles)

        let one = try makeStore("senkron-1"), two = try makeStore("senkron-2")
        play(one, as: .white, moves: ["d2d4", "g1f3", "c2c4", "b1c3"], count: 3)
        play(two, as: .white, moves: ["e2e4", "g1f3", "f1c4", "d2d3"], count: 2)
        /// Ekranın bir parçasını, kaydırma alanına sığmasa da bütünüyle çizer.
        func shootPart(_ name: String, _ part: some View) throws {
            let theme = BoardTheme.with(id: settings.themeID)
            let card = part
                .frame(width: PanelMetrics.contentWidth(settings))
                .padding(PanelMetrics.padding)
                .background(theme.background)
                .tint(theme.accent)
                .environment(\.boardTheme, theme)
                .environment(\.colorScheme, theme.isDark ? .dark : .light)
                .environment(\.locale, Locale(identifier: "tr_TR"))
            try render(card, to: directory.appendingPathComponent(name + ".png"))
        }
        // Hiçbiri ağa bağlanmaz: `start` çağrılmaz, durum elle verilir.
        let sync = SyncClient(store: one, directory: scratch.appendingPathComponent("senkron-1"))
        try shootPart("senkron-kapali", SyncSettingsCard(sync: sync))
        sync.showcase(key: SyncKey(), deviceCount: 2, room: nil)
        try shootPart("senkron-acik", SyncSettingsCard(sync: sync))
        state.sync = sync
        try shoot("senkron-oyun", one)
        sync.showcase(key: SyncKey(), deviceCount: 2, room: two.syncPayload)
        try shoot("senkron-secim", one)
        state.sync = nil

        try renderDuels(to: directory, scratch: scratch, settings: settings, state: state, store: white)

        settings.preferredBoardSize = 400
        let regular = try makeStore("gecmis")
        try shootPart("istatistik-bos", StatsCards(store: regular, isShared: false) {})
        regular.showcaseHistory()
        try shoot("istatistik", regular, .stats)
        for theme in BoardTheme.all {
            settings.themeID = theme.id
            try shootPart("istatistik-\(theme.id)", StatsCards(store: regular, isShared: false) {})
        }
        settings.themeID = "ceviz"
        try shootPart("istatistik-acik", VStack(spacing: Gap.m) {
            RankCard(progress: regular.progress, showsAll: true)
            GrowthCard(progress: regular.progress, span: 0, pick: 30)
        })
        play(regular, as: .white, moves: ["e2e4", "g1f3", "f1c4", "d2d3"], count: 4)
        regular.resign()
        try shoot("sonuc", regular)

        settings.preferredBoardSize = 320
        try shootPart("istatistik-320", StatsCards(store: regular, isShared: false) {})
        try shoot("yeni-oyun-320", regular, .newGame)
        try shoot("sonuc-320", regular)
        let black = try makeStore("siyah")
        play(black, as: .black, moves: ["e7e5", "b8c6", "g8f6", "f8e7", "e8g8", "d7d6", "c8e6", "h7h6"], count: 4)
        try shoot("siyah-320", black)
    }

    // MARK: Gerçek rakip

    /// İki oyuncu ağ olmadan, halleri elden ele vererek oynar.
    private static func renderDuels(to directory: URL, scratch: URL, settings: AppSettings, state: PanelState, store: GameStore) throws {
        let mine = DuelHub(settings: settings, directory: scratch.appendingPathComponent("masa-1"), server: nil)
        let other = DuelHub(settings: settings, directory: scratch.appendingPathComponent("masa-2"), server: nil)
        mine.setNick("Uykusuz Vezir")
        other.setNick("Demli Fil")
        state.duels = mine
        defer { state.duels = nil }
        func shoot(_ name: String, _ screen: Screen) throws {
            let view = RootView(store: store, settings: settings, panel: state, initialScreen: screen)
            try render(view, to: directory.appendingPathComponent(name + ".png"))
        }
        try shoot("rakip-bos", .tables)
        let id = try mine.invite()
        guard let table = mine.table(id) else { throw RenderError(errorDescription: "Masa açılmadı") }
        table.showcase()
        try shoot("rakip-davet", .duel(id))

        guard let guest = other.table(try other.join(table.session.code.invitation)) else { throw RenderError(errorDescription: "Masaya oturulamadı") }
        guest.showcase()
        let (a, b) = (table.session, guest.session)
        a.received(rev: 0, payload: nil)
        var rev = 0
        var room: DuelState?
        func exchange() {
            var isBusy = true
            while isBusy {
                isBusy = false
                for (one, two) in [(a, b), (b, a)] {
                    guard let put = one.takePut() else { continue }
                    isBusy = true
                    if put.base == rev {
                        rev += 1
                        room = put.state
                        one.acknowledged(rev: rev)
                        two.received(rev: rev, payload: room)
                    } else {
                        one.received(rev: rev, payload: room, rejectingPut: true)
                    }
                }
            }
        }
        exchange()
        b.received(rev: rev, payload: room)
        exchange()
        table.showcase()
        func play(_ moves: [String]) {
            for uci in moves {
                guard let move = Move(uci: uci) else { continue }
                for session in [a, b] where session.isMyTurn && session.store.game.position.sideToMove == session.myColor {
                    _ = session.store.drop(from: move.from, to: move.to)
                    break
                }
                exchange()
            }
        }
        play(["e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6", "d2d3", "f8c5"])
        b.say(1)
        exchange()
        _ = try mine.invite()
        try shoot("rakip-oyun", .duel(id))
        b.offerDraw()
        exchange()
        try shoot("rakip-masalar", .tables)
        try shoot("rakip-kapi", .newGame)
        b.resign()
        exchange()
        try shoot("rakip-sonuc", .duel(id))
        settings.preferredBoardSize = 320
        settings.themeID = BoardTheme.all.first { $0.isDark }?.id ?? settings.themeID
        try shoot("rakip-320", .duel(id))
        try shoot("rakip-320-masalar", .tables)
        settings.themeID = "ceviz"
    }

    // MARK: Oyun

    /// Oyuncu sakin gelişim hamleleri yapar; cevapları gerçek rakip verir.
    private static func play(_ store: GameStore, as color: ColorChoice, moves: [String], count: Int) {
        let opponents = Opponent.all
        store.newGame(color: color, opponent: opponents[min(2, opponents.count - 1)])
        var plan = moves.compactMap { Move(uci: $0) }
        for _ in 0..<count {
            wait(upTo: 12) { store.isPlayerTurn || store.result != nil }
            guard store.isPlayerTurn, let move = nextMove(in: store.game.position, plan: plan) else { break }
            plan.removeAll { $0 == move }
            store.beginDrag(from: move.from)
            guard store.drop(from: move.from, to: move.to) else { break }
            if store.pendingPromotion != nil { store.choosePromotion(.queen) }
        }
        wait(upTo: 12) { !store.isThinking && (store.isPlayerTurn || store.result != nil) }
        // Koçun son değerlendirmesi yetişsin.
        spin(1.5)
    }

    /// Plandaki ilk güvenli hamle; hiçbiri uymuyorsa taş kaybettirmeyen herhangi bir hamle.
    private nonisolated static func nextMove(in position: Position, plan: [Move]) -> Move? {
        let legal = position.legalMoves()
        func isSafe(_ move: Move) -> Bool {
            guard let piece = position[move.from] else { return false }
            let next = position.applying(move)
            return piece.kind == .king || !next.isAttacked(move.to, by: piece.color.opposite)
                || next.isAttacked(move.to, by: piece.color)
        }
        return plan.first { legal.contains($0) && isSafe($0) } ?? legal.first(where: isSafe) ?? legal.first
    }

    // MARK: Çizim

    /// Ekran 1x olsa da (CI) SwiftUI içeriği 2x hazırlansın.
    private final class RetinaWindow: NSWindow {
        override var backingScaleFactor: CGFloat { 2 }
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }

    private struct RenderError: LocalizedError {
        let errorDescription: String?
    }

    private static func render(_ root: some View, to file: URL) throws {
        let content = root.fixedSize().environment(\.displayScale, scale)
        let hosting = NSHostingView(rootView: content)
        let start = hosting.fittingSize
        guard start.width > 1, start.height > 1 else { throw RenderError(errorDescription: "\(file.lastPathComponent): boş görünüm") }

        let window = RetinaWindow(contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: start),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.colorSpace = .sRGB
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil }

        spin(1.2)
        let size = hosting.fittingSize
        if size != hosting.frame.size, size.width > 1, size.height > 1 {
            window.setContentSize(size)
            spin(0.3)
        }
        hosting.layoutSubtreeIfNeeded()

        let bounds = hosting.bounds
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int((bounds.width * scale).rounded(.up)),
            pixelsHigh: Int((bounds.height * scale).rounded(.up)), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            throw RenderError(errorDescription: "\(file.lastPathComponent): bellek ayrılamadı")
        }
        bitmap.size = bounds.size
        hosting.cacheDisplay(in: bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw RenderError(errorDescription: "\(file.lastPathComponent): PNG üretilemedi")
        }
        try png.write(to: file)
        print("\(file.lastPathComponent): \(bitmap.pixelsWide)x\(bitmap.pixelsHigh) px")
    }

    private static func spin(_ seconds: TimeInterval) {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end {
            autoreleasepool { _ = RunLoop.main.run(mode: .default, before: min(end, Date(timeIntervalSinceNow: 0.05))) }
        }
    }

    private static func wait(upTo seconds: TimeInterval, until isReady: () -> Bool) {
        let end = Date(timeIntervalSinceNow: seconds)
        while !isReady(), Date() < end { spin(0.05) }
    }
}
