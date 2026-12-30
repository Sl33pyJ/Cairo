// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "AniFlow", platforms: [.macOS(.v14)], products: [.executable(name: "AniFlow", targets: ["AniFlow"])], dependencies: [.package(path: "Vendor/GMPlayer/Packages/GMPlayerKit")], targets: [.executableTarget(name: "AniFlow", dependencies: [.product(name: "GMPlayerKit", package: "GMPlayerKit")]), .testTarget(name: "AniFlowTests", dependencies: ["AniFlow"])], swiftLanguageModes: [.v5])
