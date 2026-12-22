// swift-tools-version: 6.2

import Foundation
import PackageDescription

let useDufap = ProcessInfo.processInfo.environment["BENCH_DUFAP"] == "1"
let package = Package(
    name: "ScreenBench",
    platforms: [.macOS(.v13)],
    dependencies: useDufap ? [.package(name: "Dufap", path: "..")] : [],
    targets: [
        .executableTarget(
            name: "ScreenBench",
            dependencies: useDufap ? [.product(name: "Dufap", package: "Dufap")] : [],
            swiftSettings: useDufap ? [.define("DUFAP")] : []
        )
    ]
)
