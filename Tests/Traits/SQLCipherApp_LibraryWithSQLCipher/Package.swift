// swift-tools-version:6.4

import PackageDescription

// An app that enables the SQLCipher trait of GRDB, and uses a library that also enables it.
let package = Package(
    name: "SQLCipherApp_LibraryWithSQLCipher",
    platforms: [.iOS(.v15), .macOS(.v12)],
    dependencies: [
        .package(name: "GRDB.swift", path: "../../..", traits: ["SQLCipher"]),
        .package(path: "../LibraryWithSQLCipher"),
    ],
    targets: [
        .executableTarget(name: "SQLCipherApp_LibraryWithSQLCipher", dependencies: [
            .product(name: "GRDB", package: "GRDB.swift"),
            .product(name: "LibraryWithSQLCipher", package: "LibraryWithSQLCipher"),
        ]),
    ]
)
