// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ScoreFinder",
    platforms: [
        .macOS(.v15),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "ScoreFinderCore",
            targets: ["ScoreFinderCore"]
        ),
        .executable(
            name: "ScoreFinder",
            targets: ["ScoreFinderApp"]
        )
    ],
    targets: [
        .target(
            name: "ScoreFinderCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "ScoreFinderApp",
            dependencies: ["ScoreFinderCore"],
            exclude: ["Resources"],
            swiftSettings: [
                .defaultIsolation(MainActor.self)
            ]
        ),
        .testTarget(
            name: "ScoreFinderCoreTests",
            dependencies: ["ScoreFinderCore"]
        )
    ]
)
