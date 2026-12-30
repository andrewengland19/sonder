// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Sonder",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "JournalCore"),
        .executableTarget(name: "Sonder", dependencies: ["JournalCore"]),
        .testTarget(name: "JournalCoreTests", dependencies: ["JournalCore"], exclude: ["questions-1.0.md"]),
    ]
)
