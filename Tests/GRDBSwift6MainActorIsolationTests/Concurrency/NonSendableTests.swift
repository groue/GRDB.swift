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
