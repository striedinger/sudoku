// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SudokuCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "SudokuCore",
            targets: ["SudokuCore"]
        )
    ],
    targets: [
        .target(
            name: "SudokuCore",
            path: "Sudoku/Core"
        ),
        .testTarget(
            name: "SudokuCoreTests",
            dependencies: ["SudokuCore"],
            path: "Tests/SudokuCoreTests"
        )
    ]
)
