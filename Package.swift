// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sudhar",
    platforms: [.macOS(.v14)],
    targets: [
        // Everything that can be tested without a running app: providers,
        // prompts, key storage, history and the shortcut model.
        .target(name: "SudharCore"),
        // The menu bar app itself: AppKit and SwiftUI.
        .executableTarget(name: "Sudhar", dependencies: ["SudharCore"]),
        .testTarget(name: "SudharCoreTests", dependencies: ["SudharCore"]),
    ]
)
