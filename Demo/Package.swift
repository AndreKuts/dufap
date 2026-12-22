// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Fieldnotes",
    platforms: [.macOS(.v13), .iOS(.v16)],
    dependencies: [.package(name: "Dufap", path: "..")],
    targets: [
        .executableTarget(name: "Fieldnotes", dependencies: [.product(name: "Dufap", package: "Dufap")]),
        .testTarget(name: "FieldnotesTests", dependencies: ["Fieldnotes"]),
    ]
)
