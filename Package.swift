// swift-tools-version: 5.10
import PackageDescription
import Foundation

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let rustReleaseDir = "\(packageRoot)/rust/target/release"

let package = Package(
    name: "Modiv",
    defaultLocalization: "ko",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ModivCore", targets: ["ModivCore"]),
        .executable(name: "Modiv", targets: ["Modiv"])
    ],
    targets: [
        .target(
            name: "CModivRuntime",
            path: "Sources/CModivRuntime",
            publicHeadersPath: "."
        ),
        .target(
            name: "ModivBrokers",
            dependencies: [],
            path: "Sources/ModivBrokers",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .target(
            name: "ModivCore",
            dependencies: ["CModivRuntime", "ModivBrokers"],
            path: "Sources/ModivCore",
            linkerSettings: [
                .unsafeFlags(["-L\(rustReleaseDir)"]),
                .linkedLibrary("modiv_runtime"),
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "Modiv",
            dependencies: ["ModivCore", "ModivBrokers"],
            path: "Sources/Modiv",
            linkerSettings: [
                .unsafeFlags(["-L\(rustReleaseDir)"]),
                .linkedLibrary("modiv_runtime"),
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "ModivCoreTests",
            dependencies: ["ModivCore", "ModivBrokers"],
            path: "Tests/ModivCoreTests",
            linkerSettings: [
                .unsafeFlags(["-L\(rustReleaseDir)"]),
                .linkedLibrary("modiv_runtime"),
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
