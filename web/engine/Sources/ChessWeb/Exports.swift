import CHost
import ChessCore
import ChessPlay
import FoundationEssentials
import SudokuCore
import WASILibc

// Sayfanın çağırdığı işlevler. Yazı alan işlevler belleği `ct_alloc` ile ayrılmış sayar ve kendileri bırakır.

@_expose(wasm, "ct_alloc") @_cdecl("ct_alloc") public func ctAlloc(_ count: Int32) -> UnsafeMutableRawPointer? { malloc(Int(max(count, 1))) }
@_expose(wasm, "ct_free") @_cdecl("ct_free") public func ctFree(_ pointer: UnsafeMutableRawPointer?) { free(pointer) }

// MARK: Sayfa

@_expose(wasm, "ct_start") @_cdecl("ct_start") @MainActor public func ctStart() {
    Loop.install()
    installHost()
    App.shared.start()
}

@_expose(wasm, "ct_run") @_cdecl("ct_run") @MainActor public func ctRun() { Loop.shared.run(); Asks.sweep() }
@_expose(wasm, "ct_fire") @_cdecl("ct_fire") @MainActor public func ctFire(_ job: UnsafeRawPointer) { Loop.shared.fire(job); Asks.sweep() }

@_expose(wasm, "ct_command") @_cdecl("ct_command")
@MainActor public func ctCommand(_ pointer: UnsafeMutablePointer<UInt8>?, _ count: Int32) -> UnsafeMutablePointer<UInt8>? {
    defer { Asks.sweep() }
    guard let data = Wire.take(pointer, count), let command = try? JSONDecoder().decode(App.Command.self, from: data) else {
        return Wire.json(App.Reply(ok: false))
    }
    return Wire.json(App.shared.perform(command))
}

/// `pointer`: ekrandaki masanın kimliği ya da nil
@_expose(wasm, "ct_snapshot") @_cdecl("ct_snapshot")
@MainActor public func ctSnapshot(_ pointer: UnsafeMutablePointer<UInt8>?, _ count: Int32) -> UnsafeMutablePointer<UInt8>? {
    let id = Wire.take(pointer, count).map { String(decoding: $0, as: UTF8.self) }
    return Wire.json(App.shared.snapshot(table: id))
}

@_expose(wasm, "ct_network") @_cdecl("ct_network") @MainActor public func ctNetwork(_ isReachable: Int32) {
    App.shared.networkChanged(isReachable: isReachable != 0)
}

@_expose(wasm, "ct_answer") @_cdecl("ct_answer")
@MainActor public func ctAnswer(_ id: Int32, _ pointer: UnsafeMutablePointer<UInt8>?, _ count: Int32) {
    let text = Wire.take(pointer, count).map { String(decoding: $0, as: UTF8.self) }
    Asks.answer(id, text)
}

/// 0 durum, 1 reddedilen yazmanın cevabı, 2 yazıldı, 3 bağlı cihaz sayısı, 4 koptu, 5 çözülemedi. `number`: sürüm ya da sayı.
@_expose(wasm, "ct_room") @_cdecl("ct_room")
@MainActor public func ctRoom(_ id: Int32, _ kind: Int32, _ number: Int32, _ pointer: UnsafeMutablePointer<UInt8>?, _ count: Int32) {
    let data = Wire.take(pointer, count)
    let event: Room.Event
    switch kind {
    case 0, 1: event = .state(rev: Int(number), data: data, isRejection: kind == 1)
    case 2: event = .ack(rev: Int(number))
    case 3: event = .peers(Int(number))
    case 4: event = .closed
    default: event = .unreadable
    }
    Room.handle(id, event)
}

@_expose(wasm, "ct_lobby") @_cdecl("ct_lobby")
@MainActor public func ctLobby(_ id: Int32, _ pointer: UnsafeMutablePointer<UInt8>?, _ count: Int32) {
    let secret = Wire.take(pointer, count).map { String(decoding: $0, as: UTF8.self) }
    App.shared.lobbyAnswered(id, secret: secret)
}

// MARK: İşçi

nonisolated(unsafe) private let brain = BrainWorker()

@_expose(wasm, "ct_think") @_cdecl("ct_think")
public func ctThink(_ pointer: UnsafeMutablePointer<UInt8>?, _ count: Int32) -> UnsafeMutablePointer<UInt8>? {
    guard let data = Wire.take(pointer, count) else { return nil }
    return Wire.give(Array(brain.answer(String(decoding: data, as: UTF8.self)).utf8))
}

/// Temanın tahtası: `side`×`side` RGBA
@_expose(wasm, "ct_texture") @_cdecl("ct_texture")
public func ctTexture(_ theme: Int32, _ side: Int32) -> UnsafeMutablePointer<UInt8>? {
    let palette = BoardPalette.all[Int(theme)]
    return Wire.give(SurfaceTexture(material: palette.material, light: RGB(hex: palette.light), dark: RGB(hex: palette.dark)).pixels(side: Int(side)))
}

/// Olayın sesi: sol kanal, ardından sağ kanal (Float32)
@_expose(wasm, "ct_sound") @_cdecl("ct_sound")
public func ctSound(_ index: Int32, _ variant: Int32) -> UnsafeMutablePointer<UInt8>? {
    let clip = SoundSynth.render(sounds[Int(index)], variant: Int(variant))
    return (clip.left + clip.right).withUnsafeBytes { Wire.give($0) }
}

/// Sık duyulandan başlayarak
private let sounds: [GameEvent] = [.move, .capture, .check, .castle, .started, .illegal, .hint, .undo,
                                   .promotion, .win, .loss, .draw, .puzzleSolved, .puzzleFailed]

// MARK: Değişmeyenler

/// Temalar, taşlar, müdavimler, sesler ve hazır laflar. Derlemede bir kez alınıp sayfaya gömülür.
@_expose(wasm, "ct_catalog") @_cdecl("ct_catalog") public func ctCatalog() -> UnsafeMutablePointer<UInt8>? {
    struct Theme: Encodable {
        var id, name: String
        var isDark: Bool
        var colors: [String: String]
        var qualities: [String: String]
    }
    struct Person: Encodable {
        var id, name, title, bio, style, symbol: String
        var rating: Int
        var colors: [String]
    }
    struct Set: Encodable {
        var id, name: String
        /// FEN harfi → SVG
        var pieces: [String: String]
    }
    struct Quality: Encodable { var id, symbol, title: String }
    struct Sound: Encodable {
        var name: String
        var variants: Int
    }
    struct Level: Encodable {
        var name, detail: String
        var colors: [String]
    }
    struct Sudoku: Encodable {
        var colors: [String]
        var levels: [Level]
    }
    struct Catalog: Encodable {
        var sudoku: Sudoku
        var themes: [Theme]
        var people: [Person]
        var sets: [Set]
        var qualities: [Quality]
        var sounds: [Sound]
        var remarks: [String]
    }
    return Wire.json(Catalog(
        sudoku: Sudoku(colors: SudokuBadge.colors, levels: SudokuLevel.allCases.map { Level(name: $0.name, detail: $0.detail, colors: $0.colors) }),
        themes: BoardPalette.all.map { p in
            Theme(id: p.id, name: p.name, isDark: p.isDark, colors: [
                "light": p.light, "dark": p.dark, "frame": p.frame, "frame-text": p.frameText, "background": p.background,
                "surface": p.surface, "text": p.text, "secondary": p.secondaryText, "accent": p.accent, "on-accent": p.onAccent,
                "last": p.lastMove, "selection": p.selection, "target": p.target, "check": p.check, "hint": p.hint,
                "pen": p.pen, "wrong": BoardPalette.wrongInk,
            ], qualities: Dictionary(uniqueKeysWithValues: MoveQuality.allCases.map { ($0.rawValue, BoardPalette.qualityHex($0, isDark: p.isDark)) }))
        },
        people: Opponent.all.map {
            Person(id: $0.id, name: $0.name, title: $0.title, bio: $0.bio, style: $0.style, symbol: $0.symbol, rating: $0.rating, colors: $0.colors)
        },
        sets: PieceSets.all.map { set in
            var pieces: [String: String] = [:]
            for color in PieceColor.allCases {
                for kind in PieceKind.allCases {
                    let letter = String(Piece(color, kind).fenCharacter)
                    pieces[letter] = set.shapes[kind]?.svg(PiecePalette.with(setID: set.id, color: color), id: set.id.prefix(1) + letter)
                }
            }
            return Set(id: set.id, name: set.name, pieces: pieces)
        },
        qualities: MoveQuality.allCases.map { Quality(id: $0.rawValue, symbol: $0.symbol, title: $0.title) },
        sounds: sounds.map { Sound(name: "\($0)", variants: SoundSynth.variantCount(for: $0)) },
        remarks: DuelRemark.lines))
}
