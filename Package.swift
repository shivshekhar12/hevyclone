// swift-tools-version: 5.9
import PackageDescription

// SwiftPM manifest for WorkoutTracker.
//
// This builds the app's code as an iOS library plus a test target, and pins the
// GRDB dependency. Open this file directly in Xcode (File ▸ Open ▸ Package.swift)
// to resolve GRDB, build against an iOS Simulator, and run the unit tests (⌘U).
//
// NOTE: the UI uses iOS-only SwiftUI APIs, so this package builds for an *iOS*
// destination only — `swift build`/`swift test` from the macOS command line will
// not work. Use Xcode with an iOS Simulator selected.
//
// The exact resolved GRDB version is locked in Package.resolved once Xcode
// resolves the dependency.
let package = Package(
    name: "WorkoutTracker",
    platforms: [
        .iOS(.v17)   // see CLAUDE.md §5: code currently uses iOS 17 SwiftUI APIs
    ],
    products: [
        .library(name: "WorkoutTracker", targets: ["WorkoutTracker"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/groue/GRDB.swift.git",
            .upToNextMajor(from: "6.29.0")
        )
    ],
    targets: [
        .target(
            name: "WorkoutTracker",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "WorkoutTracker"
        ),
        .testTarget(
            name: "WorkoutTrackerTests",
            dependencies: ["WorkoutTracker"],
            path: "WorkoutTrackerTests"
        )
    ]
)
