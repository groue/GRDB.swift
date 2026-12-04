// This file is compiled with the GRDBTestSupport target of the GRDB Swift
// package, but also with test targets of Xcode projects. Because those
// Xcode test targets may have varying settings regarding default isolation
// and approachable concurrency, we declare explicitly methods as
// `nonisolated` and closure arguments as `nonisolated(nonsending)`.
import Foundation
import GRDB

/// The kinds of database readers available for tests
nonisolated public enum ReaderKind: CaseIterable, Sendable {
    case queue
    case pool
    case snapshot
    case snapshotPool
}

/// The kinds of database writers available for tests
nonisolated public enum WriterKind: CaseIterable, Sendable {
    case queue
    case pool
}

nonisolated public func withTemporaryDirectory(
    _ body: (URL) throws -> Void
) throws {
    let directoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("GRDBTestSupport-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directoryURL) }
    try body(directoryURL)
}

nonisolated(nonsending) public func withTemporaryDirectory(
    _ body: nonisolated(nonsending) (URL) async throws -> Void
) async throws {
    let directoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("GRDBTestSupport-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directoryURL) }
    try await body(directoryURL)
}

nonisolated public func withDatabaseWriter(
    _ kind: WriterKind,
    setup: (any DatabaseWriter) throws -> Void = { _ in },
    test: (any DatabaseWriter) throws -> Void
) throws {
    try withTemporaryDirectory { directoryURL in
        let dbWriter: any DatabaseWriter = switch kind {
        case .queue: try makeDatabaseQueue(in: directoryURL)
        case .pool: try makeDatabasePool(in: directoryURL)
        }
        try setup(dbWriter)
        try test(dbWriter)
    }
}

nonisolated(nonsending) public func withDatabaseWriter(
    _ kind: WriterKind,
    setup: nonisolated(nonsending) (any DatabaseWriter) async throws -> Void = { _ in },
    test: nonisolated(nonsending) (any DatabaseWriter) async throws -> Void
) async throws {
    try await withTemporaryDirectory { directoryURL in
        let dbWriter: any DatabaseWriter = switch kind {
        case .queue: try makeDatabaseQueue(in: directoryURL)
        case .pool: try makeDatabasePool(in: directoryURL)
        }
        try await setup(dbWriter)
        try await test(dbWriter)
    }
}

nonisolated public func withDatabaseReader(
    _ kind: ReaderKind,
    setup: (any DatabaseWriter) throws -> Void = { _ in },
    test: (any DatabaseReader) throws -> Void
) throws {
    try withTemporaryDirectory { directoryURL in
        switch kind {
        case .queue:
            let dbQueue = try makeDatabaseQueue(in: directoryURL)
            try setup(dbQueue)
            try test(dbQueue)
        case .pool:
            let dbPool = try makeDatabasePool(in: directoryURL)
            try setup(dbPool)
            try test(dbPool)
        case .snapshot:
            let dbPool = try makeDatabasePool(in: directoryURL)
            try setup(dbPool)
            try test(dbPool.makeSnapshot())
        case .snapshotPool:
            let dbPool = try makeDatabasePool(in: directoryURL)
            try setup(dbPool)
            try test(dbPool.makeSnapshotPool())
        }
    }
}

nonisolated(nonsending) public func withDatabaseReader(
    _ kind: ReaderKind,
    setup: nonisolated(nonsending) (any DatabaseWriter) async throws -> Void = { _ in },
    test: nonisolated(nonsending) (any DatabaseReader) async throws -> Void
) async throws {
    try await withTemporaryDirectory { directoryURL in
        switch kind {
        case .queue:
            let dbQueue = try makeDatabaseQueue(in: directoryURL)
            try await setup(dbQueue)
            try await test(dbQueue)
        case .pool:
            let dbPool = try makeDatabasePool(in: directoryURL)
            try await setup(dbPool)
            try await test(dbPool)
        case .snapshot:
            let dbPool = try makeDatabasePool(in: directoryURL)
            try await setup(dbPool)
            try await test(dbPool.makeSnapshot())
        case .snapshotPool:
            let dbPool = try makeDatabasePool(in: directoryURL)
            try await setup(dbPool)
            try await test(dbPool.makeSnapshotPool())
        }
    }
}

// MARK: - Private

/// The configuration of test databases.
///
/// When `GRDBCIPHER_USE_ENCRYPTION` is set, databases are encrypted.
nonisolated private func makeConfiguration() -> Configuration {
    var config = Configuration()
#if GRDBCIPHER_USE_ENCRYPTION
    config.prepareDatabase { db in
        try db.usePassphrase("secret")
    }
#endif
    return config
}

nonisolated private func makeDatabaseQueue(in directoryURL: URL) throws -> DatabaseQueue {
    try DatabaseQueue(
        path: directoryURL.appendingPathComponent("db.sqlite").path,
        configuration: makeConfiguration())
}

nonisolated private func makeDatabasePool(in directoryURL: URL) throws -> DatabasePool {
    try DatabasePool(
        path: directoryURL.appendingPathComponent("db.sqlite").path,
        configuration: makeConfiguration())
}
