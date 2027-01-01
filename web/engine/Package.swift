// swift-tools-version:5.9
import PackageDescription

// Oyunun kendisi ana pakettedir; burada yalnız onu tarayıcıya bağlayan katman durur.
let package = Package(
    name: "ChessWeb",
    dependencies: [.package(name: "ChessTab", path: "../..")],
    targets: [
        .target(name: "CHost"),
        .executableTarget(
            name: "ChessWeb",
            dependencies: [
                "CHost",
                .product(name: "ChessCore", package: "ChessTab"),
                .product(name: "ChessPlay", package: "ChessTab"),
                .product(name: "SudokuCore", package: "ChessTab"),
            ],
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-mexec-model=reactor", "-Xlinker", "-z", "-Xlinker", "stack-size=1048576", "-Xlinker", "--gc-sections"])]
        ),
    ]
)
