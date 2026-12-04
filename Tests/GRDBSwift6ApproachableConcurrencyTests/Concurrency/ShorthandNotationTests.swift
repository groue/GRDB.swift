import Foundation
import GRDB
#if SWIFT_PACKAGE
import GRDBTestSupport
#endif
import Testing

// Tests for the shorthand notation in asynchronous database accesses,
// such as `try await reader.read(Player.fetchCount)`.
//
// In the Swift 6 language mode, the compiler would silently select a
// synchronous database access if the shorthand notation were not supported
// by an asynchronous database access. To make sure the asynchronous access
// is selected, tests check that a cancelled task throws `CancellationError`.
// Synchronous database accesses ignore task cancellation.

nonisolated private struct Player: TableRecord {
    static func createTable(_ db: Database) throws {
        try db.create(table: "player") { t in
            t.autoIncrementedPrimaryKey("id")
        }
    }
}

/// Runs `operation` in a cancelled task, and expects a `CancellationError`.
private func expectCancellationError(
    _ operation: @escaping @Sendable () async throws -> Void
) async {
    let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        try await operation()
    }
    await #expect(throws: CancellationError.self) {
        try await task.value
    }
}

/// Reads from a generic database reader.
private func fetchCount(_ reader: some DatabaseReader) async throws -> Int {
    try await reader.read(Player.fetchCount)
}

// MARK: - Tests

@Suite struct ShorthandNotationTests {
    @Test(arguments: ReaderKind.allCases)
    func databaseReader_read(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { writer in
            try await writer.write(Player.createTable)
        } test: { reader in
            let count = try await reader.read(Player.fetchCount)
            #expect(count == 0)
            
            // If this fails, the synchronous overload is selected by the compiler
            await expectCancellationError {
                _ = try await reader.read(Player.fetchCount)
            }
        }
    }
    
    @Test(arguments: ReaderKind.allCases)
    func databaseReader_unsafeRead(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { writer in
            try await writer.write(Player.createTable)
        } test: { reader in
            let count = try await reader.unsafeRead(Player.fetchCount)
            #expect(count == 0)
            
            // If this fails, the synchronous overload is selected by the compiler
            await expectCancellationError {
                _ = try await reader.unsafeRead(Player.fetchCount)
            }
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func databaseWriter_write(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            try await writer.write(Player.createTable)
        } test: { writer in
            let deletedCount = try await writer.write(Player.deleteAll)
            #expect(deletedCount == 0)
            
            // If this fails, the synchronous overload is selected by the compiler
            await expectCancellationError {
                _ = try await writer.write(Player.deleteAll)
            }
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func databaseWriter_writeWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            try await writer.write(Player.createTable)
        } test: { writer in
            let count = try await writer.writeWithoutTransaction(Player.fetchCount)
            #expect(count == 0)
            
            // If this fails, the synchronous overload is selected by the compiler
            await expectCancellationError {
                _ = try await writer.writeWithoutTransaction(Player.fetchCount)
            }
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func databaseWriter_barrierWriteWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            try await writer.write(Player.createTable)
        } test: { writer in
            let count = try await writer.barrierWriteWithoutTransaction(Player.fetchCount)
            #expect(count == 0)
            
            // If this fails, the synchronous overload is selected by the compiler
            await expectCancellationError {
                _ = try await writer.barrierWriteWithoutTransaction(Player.fetchCount)
            }
        }
    }
    
    @Test func concrete_and_generic_database_accesses() async throws {
        let dbQueue = try DatabaseQueue()
        try await dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let count1 = try await dbQueue.read(Player.fetchCount)
        let count2 = try await fetchCount(dbQueue)
        #expect(count1 == 0)
        #expect(count2 == 0)
        
        // If this fails, the synchronous overload is selected by the compiler
        await expectCancellationError {
            _ = try await dbQueue.read(Player.fetchCount)
        }
        await expectCancellationError {
            _ = try await fetchCount(dbQueue)
        }
    }
}
