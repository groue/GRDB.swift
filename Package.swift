// swift-tools-version:6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import Foundation
import PackageDescription

let darwinPlatforms: [Platform] = [
    .iOS,
    .macOS,
    .macCatalyst,
    .tvOS,
    .visionOS,
    .watchOS,
]
var swiftSettings: [SwiftSetting] = [
    .define("SQLITE_ENABLE_FTS5"),
    .define("SQLITE_ENABLE_SNAPSHOT"),
    // Not all Linux distributions have support for WAL snapshots.
    .define("SQLITE_DISABLE_SNAPSHOT", .when(platforms: [.linux])),
    .define("SQLITE_HAS_CODEC", .when(traits: ["SQLCipher"])),
]
var cSettings: [CSetting] = [
    .define("SQLITE_HAS_CODEC", .when(traits: ["SQLCipher"])),
]
var dependencies: [PackageDescription.Package.Dependency] = [
    .package(url: "https://github.com/sqlcipher/SQLCipher.swift", from: "4.11.0"),
]

// Don't rely on those environment variables. They are ONLY testing conveniences:
// $ SQLITE_ENABLE_PREUPDATE_HOOK=1 make test_SPM
if ProcessInfo.processInfo.environment["SQLITE_ENABLE_PREUPDATE_HOOK"] == "1" {
    swiftSettings.append(.define("SQLITE_ENABLE_PREUPDATE_HOOK"))
    cSettings.append(.define("GRDB_SQLITE_ENABLE_PREUPDATE_HOOK"))
}

// The SPI_BUILDER environment variable enables documentation building
// on <https://swiftpackageindex.com/groue/GRDB.swift>. See
// <https://github.com/SwiftPackageIndex/SwiftPackageIndex-Server/issues/2122>
// for more information.
//
// SPI_BUILDER also enables the `make docs-localhost` command.
if ProcessInfo.processInfo.environment["SPI_BUILDER"] == "1" {
    dependencies.append(.package(url: "https://github.com/apple/swift-docc-plugin", from: "1.0.0"))
}

let package = Package(
    name: "GRDB",
    defaultLocalization: "en", // for tests
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
        .tvOS(.v15),
        .watchOS(.v9),
    ],
    products: [
        .library(name: "GRDBSQLite", targets: ["GRDBSQLite"]),
        .library(name: "GRDB", targets: ["GRDB"]),
        .library(name: "GRDB-dynamic", type: .dynamic, targets: ["GRDB"]),
    ],
    traits: [
        .default(enabledTraits: ["SystemSQLite"]),
        .trait(
            name: "SystemSQLite",
            description: "Use the SQLite library installed on the system, unless overridden by another trait.",
        ),
        .trait(
            name: "SQLCipher",
            description: "Use SQLCipher instead of the SQLite library installed on the system.",
        ),
    ],
    dependencies: dependencies,
    targets: [
        .systemLibrary(
            name: "GRDBSQLite",
            providers: [.apt(["libsqlite3-dev"])]),
        .target(
            name: "GRDBSQLCipher",
            dependencies: [
                .product(name: "SQLCipher", package: "SQLCipher.swift", condition: .when(traits: ["SQLCipher"])),
            ]
        ),
        .target(
            name: "GRDB",
            dependencies: [
                .target(name: "GRDBSQLite", condition: .when(traits: ["SystemSQLite"])),
                .product(name: "SQLCipher", package: "SQLCipher.swift", condition: .when(traits: ["SQLCipher"])),
                .target(name: "GRDBSQLCipher", condition: .when(traits: ["SQLCipher"])),
            ],
            resources: [.copy("PrivacyInfo.xcprivacy")],
            cSettings: cSettings,
            swiftSettings: swiftSettings + [
                .enableUpcomingFeature("MemberImportVisibility"),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
            ]),
        .target(
            name: "GRDBTestSupport",
            dependencies: ["GRDB"],
            path: "Tests/GRDBTestSupport",
            cSettings: cSettings,
            swiftSettings: swiftSettings + [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .target(
            name: "GRDBTestSupportC",
            path: "Tests/GRDBTestSupportC",
        ),
        .testTarget(
            name: "GRDBSwift5Tests",
            dependencies: ["GRDB", "GRDBTestSupportC"],
            resources: [
                .copy("Betty.jpeg"),
                .copy("Private/InflectionsTests.json"),
                .copy("ValueObservation/Issue1383.sqlite"),
                .copy("GRDBCipher/db.SQLCipher3"),
            ],
            cSettings: cSettings,
            swiftSettings: swiftSettings + [
                .swiftLanguageMode(.v5),
                .enableUpcomingFeature("InferSendableFromCaptures"),
                .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
            ],
        ),
        .testTarget(
            name: "GRDBSwift6ApproachableConcurrencyTests",
            dependencies: ["GRDB", "GRDBTestSupport"],
            cSettings: cSettings,
            swiftSettings: swiftSettings + [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .testTarget(
            name: "GRDBSwift6MainActorIsolationTests",
            dependencies: ["GRDB", "GRDBTestSupport"],
            cSettings: cSettings,
            swiftSettings: swiftSettings + [
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .testTarget(
            name: "GRDBSwift6Tests",
            dependencies: ["GRDB", "GRDBTestSupport"],
            cSettings: cSettings,
            swiftSettings: swiftSettings,
        ),
    ]
)
