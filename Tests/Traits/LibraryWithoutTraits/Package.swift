// swift-tools-version:6.4

import PackageDescription

// A library that does not specify GRDB traits.
let package = Package(
    name: "LibraryWithoutTraits",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "LibraryWithoutTraits", targets: ["LibraryWithoutTraits"])],
    dependencies: [.package(name: "GRDB.swift", path: "../../..")],
    targets: [
        .target(name: "LibraryWithoutTraits", dependencies: [.product(name: "GRDB", package: "GRDB.swift")]),
    ]
)
