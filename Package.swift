// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TradeNames",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "TradeNamesCore", targets: ["TradeNamesCore"]),
        .library(name: "TradeNamesBots", targets: ["TradeNamesBots"]),
        .library(name: "TradeNamesTable", targets: ["TradeNamesTable"]),
    ],
    dependencies: [.package(path: "Packages/ColorBook")],
    targets: [
        // The rules: shelves, hands, names, guesses, and points. Integers and seeded randomness only.
        .target(name: "TradeNamesCore", dependencies: ["ColorBook"], resources: [.process("Resources")]),
        // Players for empty seats. They see only what a person in the same seat would see.
        .target(name: "TradeNamesBots", dependencies: ["TradeNamesCore", "ColorBook"]),
        // One device passed round a table: whose turn it is, what they may see, and saving.
        .target(name: "TradeNamesTable", dependencies: ["TradeNamesCore", "TradeNamesBots", "ColorBook"]),
        .executableTarget(name: "trade-names-sim", dependencies: ["TradeNamesCore", "TradeNamesBots"]),
        .testTarget(name: "TradeNamesCoreTests", dependencies: ["TradeNamesCore", "ColorBook"]),
        .testTarget(name: "TradeNamesBotsTests", dependencies: ["TradeNamesBots", "TradeNamesCore"]),
        .testTarget(name: "TradeNamesTableTests", dependencies: ["TradeNamesTable", "TradeNamesCore"]),
    ]
)
