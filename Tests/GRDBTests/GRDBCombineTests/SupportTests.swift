#if canImport(Combine)
import Combine
import GRDB
import XCTest

class SupportTests: XCTestCase {
    func testRunAtTemporaryDatabasePathClosesReaderAndTupleContexts() throws {
        var retainedDirectPool: DatabasePool?
        try Test { (dbPool: DatabasePool) in
            retainedDirectPool = dbPool
            try dbPool.read { _ in }
        }.runAtTemporaryDatabasePath {
            try DatabasePool(path: $0)
        }
        let directPool = try XCTUnwrap(retainedDirectPool)
        do {
            try directPool.read { _ in }
            XCTFail("Expected DatabaseError.SQLITE_MISUSE")
        } catch DatabaseError.SQLITE_MISUSE { }
        
        var retainedTuplePool: DatabasePool?
        try Test { (context: (dbPool: DatabasePool, label: String)) in
            retainedTuplePool = context.dbPool
            XCTAssertEqual(context.label, "tuple")
            try context.dbPool.read { _ in }
        }.runAtTemporaryDatabasePath {
            try (DatabasePool(path: $0), "tuple")
        }
        let tuplePool = try XCTUnwrap(retainedTuplePool)
        do {
            try tuplePool.read { _ in }
            XCTFail("Expected DatabaseError.SQLITE_MISUSE")
        } catch DatabaseError.SQLITE_MISUSE { }
    }
    
    func testAsyncRunAtTemporaryDatabasePathClosesReaderAndTupleContexts() async throws {
        var retainedAsyncPool: DatabasePool?
        try await AsyncTest { (context: (dbPool: DatabasePool, label: String)) in
            retainedAsyncPool = context.dbPool
            XCTAssertEqual(context.label, "asyncTuple")
            try await context.dbPool.read { _ in }
        }.runAtTemporaryDatabasePath {
            try (DatabasePool(path: $0), "asyncTuple")
        }
        let asyncPool = try XCTUnwrap(retainedAsyncPool)
        do {
            try await asyncPool.read { _ in }
            XCTFail("Expected DatabaseError.SQLITE_MISUSE")
        } catch DatabaseError.SQLITE_MISUSE { }
    }
}
#endif
