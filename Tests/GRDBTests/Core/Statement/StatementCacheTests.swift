import XCTest
import GRDB

class StatementCacheTests : GRDBTestCase {
    
    func testCachedStatementIsReusedWhenNotHeld() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            weak let statement = try db.cachedStatement(sql: "SELECT 1")
            XCTAssertNotNil(statement)
            
            // Reused after a plain call
            XCTAssertTrue(try db.cachedStatement(sql: "SELECT 1") === statement)
            
            // Reused after a full iteration
            _ = try Int.fetchAll(db.cachedStatement(sql: "SELECT 1"))
            XCTAssertTrue(try db.cachedStatement(sql: "SELECT 1") === statement)
            
            // Reused after an iteration that was not completed
            do {
                let cursor = try Int.fetchCursor(db.cachedStatement(sql: "SELECT 1"))
                _ = try cursor.next()
            }
            XCTAssertTrue(try db.cachedStatement(sql: "SELECT 1") === statement)
            
            // Reused after a cached request
            _ = try SQLRequest<Int>(sql: "SELECT 1", cached: true).fetchAll(db)
            XCTAssertTrue(try db.cachedStatement(sql: "SELECT 1") === statement)
        }
    }
    
    func testCachedStatementIsNotReusedWhileHeld() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let statement1 = try db.cachedStatement(sql: "SELECT 1")
            let statement2 = try db.cachedStatement(sql: "SELECT 1")
            let statement3 = try db.cachedStatement(sql: "SELECT 1")
            XCTAssertTrue(statement1 !== statement2)
            XCTAssertTrue(statement1 !== statement3)
            XCTAssertTrue(statement2 !== statement3)
        }
    }
    
    func testCachedStatementIsReusedAfterRelease() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            weak var weakStatement: Statement?
            do {
                let statement = try db.cachedStatement(sql: "SELECT 1")
                weakStatement = statement
                XCTAssertTrue(try db.cachedStatement(sql: "SELECT 1") !== statement)
            }
            XCTAssertNotNil(weakStatement)
            XCTAssertTrue(try db.cachedStatement(sql: "SELECT 1") === weakStatement)
        }
    }
    
    func testNestedIterationOfCachedStatement() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            try db.execute(sql: """
                CREATE TABLE t(a INTEGER);
                INSERT INTO t VALUES (1), (2), (3);
                """)
            let sql = "SELECT a FROM t WHERE a > ? ORDER BY a"
            
            var pairs: [[Int]] = []
            let cursor = try Int.fetchCursor(db.cachedStatement(sql: sql), arguments: [0])
            while let a = try cursor.next() {
                let values = try Int.fetchAll(db.cachedStatement(sql: sql), arguments: [a])
                pairs.append([a] + values)
            }
            XCTAssertEqual(pairs, [[1, 2, 3], [2, 3], [3]])
        }
    }
    
    func testNestedIterationOfCachedRequest() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            try db.execute(sql: """
                CREATE TABLE t(a INTEGER);
                INSERT INTO t VALUES (1), (2), (3);
                """)
            func request(_ a: Int) -> SQLRequest<Int> {
                SQLRequest(literal: "SELECT a FROM t WHERE a > \(a) ORDER BY a", cached: true)
            }
            
            var pairs: [[Int]] = []
            let cursor = try request(0).fetchCursor(db)
            while let a = try cursor.next() {
                let values = try request(a).fetchAll(db)
                pairs.append([a] + values)
            }
            XCTAssertEqual(pairs, [[1, 2, 3], [2, 3], [3]])
        }
    }
    
    func testCachedStatementArgumentsAreClearedWhenReused() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            do {
                let statement = try db.cachedStatement(sql: "SELECT ?")
                try statement.setArguments([1])
            }
            do {
                let statement = try db.cachedStatement(sql: "SELECT ?")
                XCTAssertTrue(statement.arguments.isEmpty)
                XCTAssertThrowsError(try Int.fetchOne(statement))
            }
            
            _ = try db.cachedStatement(literal: "SELECT \(1)")
            do {
                let statement = try db.cachedStatement(sql: "SELECT ?")
                XCTAssertTrue(statement.arguments.isEmpty)
                XCTAssertThrowsError(try Int.fetchOne(statement))
            }
            
            _ = try Int.fetchOne(db.cachedStatement(sql: "SELECT ?"), arguments: [1])
            do {
                let statement = try db.cachedStatement(sql: "SELECT ?")
                XCTAssertTrue(statement.arguments.isEmpty)
                XCTAssertThrowsError(try Int.fetchOne(statement))
            }
        }
    }
    
    func testFailedCachedStatementIsNotReused() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let needsThrowMutex = Mutex(false)
            db.add(function: DatabaseFunction("bomb", argumentCount: 0, pure: false) { _ in
                if needsThrowMutex.load() {
                    throw DatabaseError(message: "boom")
                }
                return "success"
            })
            let sql = "SELECT bomb()"
            
            weak var failedStatement: Statement?
            do {
                let statement = try db.cachedStatement(sql: sql)
                failedStatement = statement
                needsThrowMutex.store(true)
                XCTAssertThrowsError(try String.fetchAll(statement))
                needsThrowMutex.store(false)
            }
            XCTAssertNil(failedStatement)
            XCTAssertEqual(try String.fetchAll(db.cachedStatement(sql: sql)), ["success"])
        }
    }
    
    func testFailedFreshStatementDoesNotEvictCachedStatement() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let needsThrowMutex = Mutex(false)
            db.add(function: DatabaseFunction("bomb", argumentCount: 0, pure: false) { _ in
                if needsThrowMutex.load() {
                    throw DatabaseError(message: "boom")
                }
                return "success"
            })
            let sql = "SELECT bomb()"
            
            weak var cachedStatement: Statement?
            do {
                let statement = try db.cachedStatement(sql: sql)
                cachedStatement = statement
                
                // Fail a fresh statement while the cached one is held
                let freshStatement = try db.cachedStatement(sql: sql)
                XCTAssertTrue(freshStatement !== statement)
                needsThrowMutex.store(true)
                XCTAssertThrowsError(try String.fetchAll(freshStatement))
                needsThrowMutex.store(false)
            }
            XCTAssertNotNil(cachedStatement)
            XCTAssertTrue(try db.cachedStatement(sql: sql) === cachedStatement)
            XCTAssertEqual(try String.fetchAll(db.cachedStatement(sql: sql)), ["success"])
        }
    }
}
