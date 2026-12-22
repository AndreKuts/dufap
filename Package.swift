// swift-tools-version: 6.2

import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "Dufap",

    platforms: [
        .iOS(.v15),
        .macOS(.v13),
        .tvOS(.v15),
        .watchOS(.v8),
        .macCatalyst(.v15),
    ],

    products: [
        .library(
            name: "Dufap",
            targets: ["Dufap"]
        )
    ],

    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax", "602.0.0"..<"605.0.0")
    ],

    targets: [
        .macro(
            name: "DufapMacros",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),

        .target(name: "Dufap", dependencies: ["DufapMacros"]),

        .target(
            name: "DufapExamples",
            dependencies: ["Dufap"],
            path: "Examples",
            exclude: ["README.md"]
        ),

        // Compile the demo in the same graph so its tests reuse the macro build.
        .target(
            name: "Fieldnotes",
            dependencies: ["Dufap"],
            path: "Demo/Sources/Fieldnotes",
            exclude: ["FieldnotesApp.swift"]
        ),

        .testTarget(
            name: "FieldnotesTests",
            dependencies: ["Fieldnotes", "Dufap"],
            path: "Demo/Tests/FieldnotesTests"
        ),

        .testTarget(
            name: "DufapTests",
            dependencies: [
                "Dufap",
                "DufapExamples",
                "DufapMacros",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
    ]
)
