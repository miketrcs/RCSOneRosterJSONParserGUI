// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "RCSOneRosterJSONParser",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "OneRosterParserCore",
            targets: ["OneRosterParserCore"]
        ),
        .executable(
            name: "RCSOneRosterJSONParser",
            targets: ["RCSOneRosterJSONParser"]
        ),
        .executable(
            name: "RCSOneRosterJSONParserGUI",
            targets: ["RCSOneRosterJSONParserGUI"]
        ),
    ],
    targets: [
        .target(
            name: "OneRosterParserCore"
        ),
        .executableTarget(
            name: "RCSOneRosterJSONParser",
            dependencies: ["OneRosterParserCore"]
        ),
        .executableTarget(
            name: "RCSOneRosterJSONParserGUI",
            dependencies: ["OneRosterParserCore"]
        ),
        .testTarget(
            name: "RCSOneRosterJSONParserTests",
            dependencies: ["OneRosterParserCore"]
        ),
    ]
)
