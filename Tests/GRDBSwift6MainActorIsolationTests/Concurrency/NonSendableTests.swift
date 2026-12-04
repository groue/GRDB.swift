#if canImport(Combine)
import Combine
#endif
import GRDB
#if SWIFT_PACKAGE
import GRDBTestSupport
#endif
import Testing

nonisolated private class NonSendable {
    var value: Int
    
    init(value: Int) {
        self.value = value
    }
}
// MARK: - Non-Sendable inputs

@Suite struct NonSendableInputTests {
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_in_synchronous_database_access(kind: ReaderKind) throws {
        try withDatabaseReader(kind) { reader in
            let input = NonSendable(value: 0)
            let output = try reader.read { _ in
                input
            }
            #expect(input === output)
        }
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

// MARK: - Non-Sendable callbacks

@Suite struct NonSendableCallbackTests {
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_sent_to_databaseReader_asyncRead(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { reader in
            let value = try await withCheckedThrowingContinuation { continuation in
                let nonSendable = NonSendable(value: 0)
                reader.asyncRead { dbResult in
                    continuation.resume(with: dbResult.map { _ in nonSendable.value })
                }
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: ReaderKind.allCases)
    func non_sendable_type_sent_to_databaseReader_asyncUnsafeRead(kind: ReaderKind) async throws {
        try await withDatabaseReader(kind) { reader in
            let value = try await withCheckedThrowingContinuation { continuation in
                let nonSendable = NonSendable(value: 0)
                reader.asyncUnsafeRead { dbResult in
                    continuation.resume(with: dbResult.map { _ in nonSendable.value })
                }
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_asyncBarrierWriteWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let value = try await withCheckedThrowingContinuation { continuation in
                let nonSendable = NonSendable(value: 0)
                writer.asyncBarrierWriteWithoutTransaction { dbResult in
                    continuation.resume(with: dbResult.map { _ in nonSendable.value })
                }
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_asyncWriteWithoutTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let value = await withCheckedContinuation { continuation in
                let nonSendable = NonSendable(value: 0)
                writer.asyncWriteWithoutTransaction { _ in
                    continuation.resume(returning: nonSendable.value)
                }
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_asyncWrite(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let value = try await withCheckedThrowingContinuation { continuation in
                let input = NonSendable(value: 0)
                let output = NonSendable(value: 0)
                writer.asyncWrite { _ in
                    NonSendable(value: input.value + 1)
                } completion: { _, result in
                    continuation.resume(with: result.map { nonSendable in
                        output.value = nonSendable.value + 1
                        return output.value
                    })
                }
            }
            #expect(value == 2)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_spawnConcurrentRead(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let value = try await withCheckedThrowingContinuation { continuation in
                writer.asyncWriteWithoutTransaction { _ in
                    let nonSendable = NonSendable(value: 0)
                    writer.spawnConcurrentRead { dbResult in
                        continuation.resume(with: dbResult.map { _ in nonSendable.value })
                    }
                }
            }
            #expect(value == 0)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_database_afterNextTransaction(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let value = try await withCheckedThrowingContinuation { continuation in
                writer.asyncWriteWithoutTransaction { db in
                    let nonSendable = NonSendable(value: 0)
                    db.afterNextTransaction { _ in
                        nonSendable.value += 1
                        continuation.resume(returning: nonSendable.value)
                    }
                    do {
                        try db.inTransaction {
                            try db.execute(sql: "CREATE TABLE t(a)")
                            return .commit
                        }
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
            #expect(value == 1)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseRegionObservation_start(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            try await writer.write { db in
                try db.execute(sql: "CREATE TABLE t(a)")
            }
            var cancellable: AnyDatabaseCancellable?
            let value = try await withCheckedThrowingContinuation { continuation in
                let nonSendable = NonSendable(value: 0)
                let observation = DatabaseRegionObservation(tracking: .fullDatabase)
                cancellable = observation.start(in: writer) { error in
                    continuation.resume(throwing: error)
                } onChange: { _ in
                    nonSendable.value += 1
                    continuation.resume(returning: nonSendable.value)
                }
                writer.asyncWriteWithoutTransaction { db in
                    try? db.execute(sql: "INSERT INTO t VALUES (1)")
                }
            }
            cancellable?.cancel()
            #expect(value == 1)
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseMigrator_asyncMigrate(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let migrator = DatabaseMigrator()
            let value = try await withCheckedThrowingContinuation { continuation in
                let nonSendable = NonSendable(value: 0)
                migrator.asyncMigrate(writer) { dbResult in
                    continuation.resume(with: dbResult.map { _ in nonSendable.value })
                }
            }
            #expect(value == 0)
        }
    }
    
#if canImport(Combine)
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_sent_to_databaseWriter_writePublisher_updates(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let nonSendable = NonSendable(value: 0)
            let publisher = writer.writePublisher { _ in
                nonSendable.value += 1
                return nonSendable.value
            } thenRead: { _, value in
                value + 1
            }
            var values: [Int] = []
            for try await value in publisher.values {
                values.append(value)
            }
            #expect(values == [2])
        }
    }
    
    @Test(arguments: WriterKind.allCases)
    func non_sendable_type_returned_from_databaseWriter_writePublisher_updates(kind: WriterKind) async throws {
        try await withDatabaseWriter(kind) { writer in
            let publisher = writer.writePublisher { _ in
                NonSendable(value: 1)
            } thenRead: { _, nonSendable in
                nonSendable.value += 1
                return nonSendable.value
            }
            var values: [Int] = []
            for try await value in publisher.values {
                values.append(value)
            }
            #expect(values == [2])
        }
    }
#endif
}
