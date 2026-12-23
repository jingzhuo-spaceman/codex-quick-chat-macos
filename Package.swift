// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CodexQuickChat",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "CodexQuickChat", targets: ["CodexQuickChat"])
    ],
    targets: [
        .executableTarget(name: "CodexQuickChat")
    ]
)
