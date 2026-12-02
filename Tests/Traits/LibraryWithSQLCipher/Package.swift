// swift-tools-version:6.4

import PackageDescription

// A library that enables the SQLCipher trait of GRDB.
let package = Package(
    name: "LibraryWithSQLCipher",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "LibraryWithSQLCipher", targets: ["LibraryWithSQLCipher"])],
    dependencies: [.package(name: "GRDB.swift", path: "../../..", traits: ["SQLCipher"])],
    targets: [
        .target(name: "LibraryWithSQLCipher", dependencies: [.product(name: "GRDB", package: "GRDB.swift")]),
    ]
)
