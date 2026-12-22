import XCTest
@testable import ChessPlay

final class GameStoreTests: XCTestCase {
    @MainActor func testInitialState() {
        let s = GameStore(settings: AppSettings(defaults: UserDefaults(suiteName: "chesstab-tests")!))
        XCTAssertEqual(s.ply, 0)
    }
}
