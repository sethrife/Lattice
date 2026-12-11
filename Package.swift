// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Lattice",
    platforms: [.macOS(.v26)],
    targets: [
        // Rules and data logic with no SwiftUI, so tests run without the app.
        .target(name: "LatticeKit"),
        .executableTarget(
            name: "Lattice",
            dependencies: ["LatticeKit"],
            // App code runs on the main thread unless you say otherwise.
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "LatticeKitTests", dependencies: ["LatticeKit"]),
    ]
)
