// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KikuEngine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KikuEngine", targets: ["KikuEngine"]),
               // The music screens too, for an app that lends its look.
               .library(name: "KikuMusic", targets: ["KikuMusic"])],
    targets: [.target(name: "KikuEngine", path: "ios/Sources", swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals")]),
              .target(name: "KikuMusic", dependencies: ["KikuEngine"], path: "ios/Music"),
              .testTarget(name: "PersonTests", dependencies: ["KikuEngine"], path: "ios/PersonTests")],
    swiftLanguageModes: [.v5]
)
