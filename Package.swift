// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KikuEngine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KikuEngine", targets: ["KikuEngine"])],
    targets: [.target(name: "KikuEngine", path: "ios/Sources", swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals")]),
              .testTarget(name: "PersonTests", dependencies: ["KikuEngine"], path: "ios/PersonTests")],
    swiftLanguageModes: [.v5]
)
