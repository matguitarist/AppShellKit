// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AppShellKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        // The app's language, its Settings picker, and window behavior. No Sparkle.
        .library(name: "AppShellKit", targets: ["AppShellKit"]),
        // Sparkle updates, the Updates section and the menu item. Re-exports AppShellKit.
        .library(name: "AppShellUpdates", targets: ["AppShellUpdates"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .target(name: "AppShellKit", resources: [.process("Resources")]),
        .target(name: "AppShellUpdates",
                dependencies: ["AppShellKit", .product(name: "Sparkle", package: "Sparkle")],
                resources: [.process("Resources")]),
        .testTarget(name: "AppShellKitTests", dependencies: ["AppShellKit", "AppShellUpdates"]),
    ]
)
