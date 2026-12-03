import Foundation
import GRDB
import Testing

private class NonSendable {
    var value: Int
    
    init(value: Int) {
        self.value = value
    }
}

private class NonSendableRecord:
    Codable, Identifiable,
    FetchableRecord, PersistableRecord
{
    var id: Int64
    
    init(id: Int64) {
        self.id = id
    }
    
    static func createTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.autoIncrementedPrimaryKey("id")
        }
    }
}

// MARK: - Database readers and writers

/// The kinds of database readers whose async methods are tested.
enum ReaderKind: CaseIterable {
    case queue
    case pool
    case snapshot
    case snapshotPool
}

/// The kinds of database writers whose async methods are tested.
enum WriterKind: CaseIterable {
    case queue
    case pool
}

private func withTemporaryDirectory(
    _ body: (URL) async throws -> Void
) async throws {
    let directoryURL = URL.temporaryDirectory
        .appending(path: "GRDBNonSendableTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directoryURL) }
    try await body(directoryURL)
}

private func withDatabaseReader(
    _ kind: ReaderKind,
    setup: (any DatabaseWriter) async throws -> Void = { _ in },
    test: (any DatabaseReader) async throws -> Void
) async throws {
    switch kind {
    case .queue:
        let dbQueue = try DatabaseQueue()
        try await setup(dbQueue)
        try await test(dbQueue)
    case .pool, .snapshot, .snapshotPool:
        try await withTemporaryDirectory { directoryURL in
            let dbPool = try DatabasePool(path: directoryURL.appending(path: "db.sqlite").path)
            try await setup(dbPool)
            switch kind {
            case .pool:
                try await test(dbPool)
            case .snapshot:
                try await test(dbPool.makeSnapshot())
            case .snapshotPool:
                try await test(dbPool.makeSnapshotPool())
            case .queue:
                fatalError()
            }
        }
    }
}

private func withDatabaseWriter(
    _ kind: WriterKind,
    _ body: (any DatabaseWriter) async throws -> Void
) async throws {
    switch kind {
    case .queue:
        try await body(DatabaseQueue())
    case .pool:
        try await withTemporaryDirectory { directoryURL in
            try await body(DatabasePool(path: directoryURL.appending(path: "db.sqlite").path))
        }
    }
}

// MARK: - Non-Sendable inputs

@Suite struct NonSendableInputTests {
    @Test func non_sendable_type_in_synchronous_database_access() throws {
        let dbQueue = try DatabaseQueue()
        let input = NonSendable(value: 0)
        let output = try dbQueue.read { _ in
            input
        }
        #expect(input === output)
    }
    
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_sent_to_databaseReader_read(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { reader in
            let nonSendable = NonSendable(value: 0)
            let value = try await reader.read { _ in
                nonSendable.value
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_sent_to_databaseReader_unsafeRead(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { reader in
            let nonSendable = NonSendable(value: 0)
            let value = try await reader.unsafeRead { _ in
                nonSendable.value
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_barrierWriteWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let nonSendable = NonSendable(value: 0)
            let value = try await writer.barrierWriteWithoutTransaction { _ in
                nonSendable.value
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_write(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let nonSendable = NonSendable(value: 0)
            let value = try await writer.write { _ in
                nonSendable.value
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_writeWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let nonSendable = NonSendable(value: 0)
            let value = try await writer.writeWithoutTransaction { _ in
                nonSendable.value
            }
            #expect(value == 0)
        }
    }
}

// MARK: - Non-Sendable results

@Suite struct NonSendableResultTests {
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_returned_from_databaseReader_read(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { reader in
            let nonSendable = try await reader.read { _ in
                NonSendable(value: 0)
            }
            nonSendable.value += 1
            #expect(nonSendable.value == 1)
        }
    }
    
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_returned_from_databaseReader_unsafeRead(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { reader in
            let nonSendable = try await reader.unsafeRead { _ in
                NonSendable(value: 0)
            }
            nonSendable.value += 1
            #expect(nonSendable.value == 1)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_returned_from_databaseWriter_barrierWriteWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let nonSendable = try await writer.barrierWriteWithoutTransaction { _ in
                NonSendable(value: 0)
            }
            nonSendable.value += 1
            #expect(nonSendable.value == 1)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_returned_from_databaseWriter_write(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let nonSendable = try await writer.write { _ in
                NonSendable(value: 0)
            }
            nonSendable.value += 1
            #expect(nonSendable.value == 1)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_returned_from_databaseWriter_writeWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let nonSendable = try await writer.writeWithoutTransaction { _ in
                NonSendable(value: 0)
            }
            nonSendable.value += 1
            #expect(nonSendable.value == 1)
        }
    }
    
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_sent_to_and_returned_from_databaseReader_read(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { reader in
            let input = NonSendable(value: 0)
            let output = try await reader.read { _ in
                NonSendable(value: input.value + 1)
            }
            #expect(output.value == 1)
        }
    }
}

// MARK: - Non-Sendable record results

@Suite struct NonSendableRecordResultTests {
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_record_returned_from_read(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { writer in
            try await writer.write { db in
                try NonSendableRecord.createTable(db)
                try NonSendableRecord(id: 1).insert(db)
            }
        } test: { reader in
            let record = try await reader.read { db in
                try NonSendableRecord.find(db, id: 1)
            }
            #expect(record.id == 1)
        }
    }
}
