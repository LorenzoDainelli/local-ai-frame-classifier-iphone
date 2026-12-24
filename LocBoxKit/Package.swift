// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LocBoxKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "LocBoxKit", targets: ["LocBoxKit"])],
    targets: [
        .target(name: "LocBoxKit", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "LocBoxKitTests", dependencies: ["LocBoxKit"],
                    resources: [.copy("Vettori")]),
    ]
)
