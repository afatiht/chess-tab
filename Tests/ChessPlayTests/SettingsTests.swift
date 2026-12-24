import XCTest
@testable import ChessPlay

final class SettingsTests: XCTestCase {
    @MainActor private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let suite = "ChessTab.ayar.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    @MainActor func testBoardShrinksToScreenWithoutTouchingPreference() async {
        withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            XCTAssertEqual(settings.boardSize, 400)
            settings.fitBoard(height: 682, rest: 326)
            XCTAssertEqual(settings.boardSize, 352)
            // Bant açıldı: en küçük boyun altına inilmez
            settings.fitBoard(height: 500, rest: 465)
            XCTAssertEqual(settings.boardSize, AppSettings.smallestBoard)
            XCTAssertEqual(AppSettings(defaults: defaults).boardSize, 400)
            settings.fitBoard(height: 1000, rest: 326)
            XCTAssertEqual(settings.boardSize, 400)
            settings.preferredBoardSize = 480
            XCTAssertEqual(settings.boardSize, 480)
            XCTAssertEqual(AppSettings(defaults: defaults).preferredBoardSize, 480)
        }
    }

    @MainActor func testShortcutIsStored() async {
        withDefaults { defaults in
            let settings = AppSettings(defaults: defaults)
            XCTAssertEqual(settings.hotkey, .standard)
            XCTAssertEqual(settings.hotkey.label, "⌥⌘S")
            let other = PanelShortcut(keyCode: 40, key: "K", control: true, shift: true)
            settings.hotkey = other
            XCTAssertEqual(AppSettings(defaults: defaults).hotkey, other)
            XCTAssertEqual(other.label, "⌃⇧K")
            settings.hotkey = .standard
            XCTAssertNil(defaults.object(forKey: "hotkey"))
            defaults.set(Data("bozuk".utf8), forKey: "hotkey")
            XCTAssertEqual(AppSettings(defaults: defaults).hotkey, .standard)
        }
    }

    func testShortcutNeedsModifier() {
        XCTAssertNil(PanelShortcut.standard.problem)
        XCTAssertNotNil(PanelShortcut(keyCode: 1, key: "S").problem)
        XCTAssertNotNil(PanelShortcut(keyCode: 1, key: "S", shift: true).problem)
        XCTAssertNotNil(PanelShortcut(keyCode: 8, key: "C", command: true).problem)
        XCTAssertNil(PanelShortcut(keyCode: 8, key: "C", option: true, command: true).problem)
    }
}
