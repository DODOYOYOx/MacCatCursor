// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacCatCursor",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "CatCursorCore",
            targets: ["CatCursorCore"]
        ),
        .executable(
            name: "MacCatCursor",
            targets: ["MacCatCursor"]
        )
    ],
    targets: [
        .target(
            name: "CatCursorCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "MacCatCursor",
            dependencies: ["CatCursorCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "CatCursorCoreTests",
            dependencies: ["CatCursorCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
