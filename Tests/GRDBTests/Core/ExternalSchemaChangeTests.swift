import XCTest
import GRDB

/// Tests for schema changes performed by another connection.
class ExternalSchemaChangeTests: GRDBTestCase {
    private func columnNames(_ db: Database) throws -> [String] {
        try db.columns(in: "t").map(\.name)
    }
    
    /// Creates table t(a), warms the caches of `writer`, then adds
    /// column b from another connection.
    private func setUpExternalColumnAddition(_ writer: some DatabaseWriter) throws {
        try writer.write { db in
            try db.execute(sql: "CREATE TABLE t(a)")
            XCTAssertEqual(try columnNames(db), ["a"])
            _ = try Row.fetchAll(db.cachedStatement(sql: "SELECT * FROM t"))
        }
        let otherQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try otherQueue.write { db in
            try db.execute(sql: "ALTER TABLE t ADD COLUMN b")
        }
    }
    
    // MARK: - DatabaseQueue
    
    func testDatabaseQueueWrite() throws {
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbQueue)
        try dbQueue.write { db in
            let statement = try db.cachedStatement(sql: "SELECT * FROM t")
            XCTAssertEqual(statement.databaseRegion.description, "t(a,b)")
            XCTAssertEqual(try columnNames(db), ["a", "b"])
        }
    }
    
    func testDatabaseQueueAsyncWrite() async throws {
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbQueue)
        let columnNames = try await dbQueue.write { db in
            try self.columnNames(db)
        }
        XCTAssertEqual(columnNames, ["a", "b"])
    }
    
    func testDatabaseQueueInTransaction() throws {
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbQueue)
        try dbQueue.inTransaction { db in
            XCTAssertEqual(try columnNames(db), ["a", "b"])
            return .commit
        }
    }
    
    func testDatabaseQueueRead() throws {
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbQueue)
        try dbQueue.read { db in
            let statement = try db.cachedStatement(sql: "SELECT * FROM t")
            XCTAssertEqual(statement.databaseRegion.description, "t(a,b)")
            XCTAssertEqual(try columnNames(db), ["a", "b"])
        }
    }
    
    func testDatabaseQueueAsyncAwaitRead() async throws {
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbQueue)
        let columnNames = try await dbQueue.read { db in
            try self.columnNames(db)
        }
        XCTAssertEqual(columnNames, ["a", "b"])
    }
    
    func testDatabaseQueueAsyncRead() throws {
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbQueue)
        let expectation = self.expectation(description: "read")
        dbQueue.asyncRead { dbResult in
            do {
                let db = try dbResult.get()
                XCTAssertEqual(try self.columnNames(db), ["a", "b"])
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
            expectation.fulfill()
        }
        waitForExpectations(timeout: 5)
    }
    
    func testDatabaseQueueSpawnConcurrentRead() throws {
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbQueue)
        let expectation = self.expectation(description: "read")
        try dbQueue.writeWithoutTransaction { _ in
            dbQueue.spawnConcurrentRead { dbResult in
                do {
                    let db = try dbResult.get()
                    XCTAssertEqual(try self.columnNames(db), ["a", "b"])
                } catch {
                    XCTFail("Unexpected error: \(error)")
                }
                expectation.fulfill()
            }
        }
        waitForExpectations(timeout: 5)
    }
    
    func testDatabaseQueueTransactionObserverAndExternalTrigger() throws {
        final class Observer: TransactionObserver {
            var events: [String] = []
            func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool {
                eventKind.tableName == "u"
            }
            func databaseDidChange(with event: DatabaseEvent) {
                events.append("\(event.kind) \(event.tableName)")
            }
            func databaseDidCommit(_ db: Database) { }
            func databaseDidRollback(_ db: Database) { }
        }
        
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try dbQueue.write { db in
            try db.execute(sql: "CREATE TABLE t(a); CREATE TABLE u(a)")
            try db.cachedStatement(sql: "INSERT INTO t VALUES (1)").execute()
        }
        
        let otherQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try otherQueue.write { db in
            try db.execute(sql: """
                CREATE TRIGGER tr AFTER INSERT ON t BEGIN
                  INSERT INTO u VALUES (new.a);
                END
                """)
        }
        
        let observer = Observer()
        dbQueue.add(transactionObserver: observer)
        try dbQueue.write { db in
            try db.cachedStatement(sql: "INSERT INTO t VALUES (1)").execute()
        }
        XCTAssertEqual(observer.events, ["insert u"])
    }
    
    // MARK: - DatabasePool
    
    func testDatabasePoolWrite() throws {
        let dbPool = try makeDatabasePool(filename: "test.sqlite")
        try setUpExternalColumnAddition(dbPool)
        try dbPool.write { db in
            let statement = try db.cachedStatement(sql: "SELECT * FROM t")
            XCTAssertEqual(statement.databaseRegion.description, "t(a,b)")
            XCTAssertEqual(try columnNames(db), ["a", "b"])
        }
    }
    
    func testDatabasePoolRead() throws {
        let dbPool = try makeDatabasePool(filename: "test.sqlite")
        try dbPool.write { db in
            try db.execute(sql: "CREATE TABLE t(a)")
        }
        try dbPool.read { db in
            // Warm the reader caches
            XCTAssertEqual(try columnNames(db), ["a"])
            _ = try Row.fetchAll(db.cachedStatement(sql: "SELECT * FROM t"))
        }
        let otherQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try otherQueue.write { db in
            try db.execute(sql: "ALTER TABLE t ADD COLUMN b")
        }
        try dbPool.read { db in
            let statement = try db.cachedStatement(sql: "SELECT * FROM t")
            XCTAssertEqual(statement.databaseRegion.description, "t(a,b)")
            XCTAssertEqual(try columnNames(db), ["a", "b"])
        }
    }
}
