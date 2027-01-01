// swift-tools-version:5.9
import PackageDescription

var products: [Product] = [.library(name: "ChessCore", targets: ["ChessCore"]), .library(name: "ChessPlay", targets: ["ChessPlay"]),
                          .library(name: "SudokuCore", targets: ["SudokuCore"])]
var targets: [Target] = [
    .target(name: "ChessCore"),
    .target(name: "SudokuCore"),
    .target(name: "ChessPlay", dependencies: ["ChessCore", "SudokuCore"]),
    .testTarget(name: "ChessCoreTests", dependencies: ["ChessCore"]),
    .testTarget(name: "SudokuCoreTests", dependencies: ["SudokuCore"]),
    .testTarget(name: "ChessPlayTests", dependencies: ["ChessPlay"]),
]

// Arayüz yalnızca macOS'ta derlenir; çekirdek ve oyun mantığı her platformda test edilebilir.
#if os(macOS)
products.append(.executable(name: "ChessTab", targets: ["ChessTab"]))
targets.append(.executableTarget(name: "ChessTab", dependencies: ["ChessCore", "ChessPlay", "SudokuCore"]))
#endif

let package = Package(name: "ChessTab", platforms: [.macOS(.v14)], products: products, targets: targets)
