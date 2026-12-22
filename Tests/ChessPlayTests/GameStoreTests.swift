import XCTest
@testable import ChessPlay

final class GameStoreTests: XCTestCase {
    @MainActor func testInitialState() async {
        let s = GameStore(settings: AppSettings(defaults: UserDefaults(suiteName: "chesstab-tests")!))
        XCTAssertEqual(s.ply, 0)
    }
}
