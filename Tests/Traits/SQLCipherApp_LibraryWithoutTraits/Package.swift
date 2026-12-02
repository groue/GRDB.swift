// swift-tools-version:6.4

import PackageDescription

// An app that enables the SQLCipher trait of GRDB, and uses a library that does not specify GRDB traits.
let package = Package(
    name: "SQLCipherApp_LibraryWithoutTraits",
    platforms: [.iOS(.v15), .macOS(.v12)],
    dependencies: [
        .package(name: "GRDB.swift", path: "../../..", traits: ["SQLCipher"]),
        .package(path: "../LibraryWithoutTraits"),
    ],
    targets: [
        .executableTarget(name: "SQLCipherApp_LibraryWithoutTraits", dependencies: [
            .product(name: "GRDB", package: "GRDB.swift"),
            .product(name: "LibraryWithoutTraits", package: "LibraryWithoutTraits"),
        ]),
    ]
)
