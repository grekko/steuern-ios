// swift-tools-version: 6.2
import PackageDescription

// Everything of the Steuern-App that isn't UIKit, WebKit or WidgetKit glue, so `swift test` runs it on macOS.
let package = Package(
    name: "SteuernKit",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [.library(name: "SteuernKit", targets: ["SteuernKit"])],
    targets: [
        .target(name: "SteuernKit"),
        .testTarget(name: "SteuernKitTests", dependencies: ["SteuernKit"]),
    ]
)
