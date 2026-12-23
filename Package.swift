// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EveningJournal",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "JournalCore"),
        .executableTarget(name: "EveningJournal", dependencies: ["JournalCore"]),
        .testTarget(name: "JournalCoreTests", dependencies: ["JournalCore"]),
    ]
)
