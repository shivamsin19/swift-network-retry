// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NetworkRetry",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "NetworkRetry", targets: ["NetworkRetry"])
    ],
    targets: [
        .target(name: "NetworkRetry"),
        .testTarget(name: "NetworkRetryTests", dependencies: ["NetworkRetry"])
    ]
)
