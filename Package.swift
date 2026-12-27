// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "AniFlow", platforms: [.macOS(.v14)], products: [.executable(name: "AniFlow", targets: ["AniFlow"])], targets: [.executableTarget(name: "AniFlow"), .testTarget(name: "AniFlowTests", dependencies: ["AniFlow"])], swiftLanguageModes: [.v5])
