// swift-tools-version:6.4

import PackageDescription

// An app that enables the SystemSQLite trait of GRDB, and uses a library that enables the SQLCipher trait of GRDB.
let package = Package(
    name: "SystemSQLiteApp_LibraryWithSQLCipher",
    platforms: [.iOS(.v15), .macOS(.v12)],
    dependencies: [
        .package(name: "GRDB.swift", path: "../../..", traits: ["SystemSQLite"]),
        .package(path: "../LibraryWithSQLCipher"),
        // Explicit dependency is necessary in order to avoid a SwiftPM
        // resolution failure ("exhausted attempts to resolve the
        // dependencies graph") when only a dependency enables the
        // SQLCipher trait of GRDB.
        .package(url: "https://github.com/sqlcipher/SQLCipher.swift", from: "4.11.0"),
    ],
    targets: [
        .executableTarget(name: "SystemSQLiteApp_LibraryWithSQLCipher", dependencies: [
            .product(name: "GRDB", package: "GRDB.swift"),
            .product(name: "LibraryWithSQLCipher", package: "LibraryWithSQLCipher"),
        ]),
    ]
)
