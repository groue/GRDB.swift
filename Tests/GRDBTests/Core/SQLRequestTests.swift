import XCTest
import GRDB

class SQLRequestTests: GRDBTestCase {
    
    func testSQLRequest() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let request = SQLRequest(sql: "SELECT 1")
            let preparedRequest = try request.makePreparedRequest(db, forSingleResult: false)
            XCTAssertEqual(preparedRequest.statement.sql, "SELECT 1")
            XCTAssertNil(preparedRequest.adapter)
            let row = try request.fetchOne(db)
            XCTAssertEqual(row, ["1": 1])
        }
    }
    
    func testSQLRequestWithArgumentsAndAdapter() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let request = SQLRequest<Int>(sql: "SELECT ?, ?", arguments: [1, 2], adapter: SuffixRowAdapter(fromIndex: 1))
            let preparedRequest = try request.makePreparedRequest(db, forSingleResult: false)
            XCTAssertEqual(preparedRequest.statement.sql, "SELECT ?, ?")
            XCTAssertNotNil(preparedRequest.adapter)
            let int = try request.fetchOne(db)!
            XCTAssertEqual(int, 2)
        }
    }
    
    func testNotCachedSQLRequest() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let request = SQLRequest(sql: "SELECT 1")
            let preparedRequest1 = try request.makePreparedRequest(db, forSingleResult: false)
            let preparedRequest2 = try request.makePreparedRequest(db, forSingleResult: false)
            XCTAssertTrue(preparedRequest1.statement !== preparedRequest2.statement)
        }
    }
    
    func testCachedSQLRequest() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let request = SQLRequest(sql: "SELECT 1", cached: true)
            let preparedRequest1 = try request.makePreparedRequest(db, forSingleResult: false)
            let preparedRequest2 = try request.makePreparedRequest(db, forSingleResult: false)
            XCTAssertTrue(preparedRequest1.statement === preparedRequest2.statement)
        }
    }

    func testCachedSQLRequestDistinguishesCanonicallyEquivalentSQL() throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"

        for order in [[composed, decomposed], [decomposed, composed]] {
            let dbQueue = try makeDatabaseQueue()
            try dbQueue.inDatabase { database in
                for value in order {
                    let request = SQLRequest<String>(sql: "SELECT '\(value)'", cached: true)
                    let result = try request.fetchOne(database)!
                    XCTAssertEqual(Array(result.utf8), Array(value.utf8))
                }
            }
        }

        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { database in
            for value in [composed, decomposed] {
                let request = SQLRequest<String>(sql: "SELECT '\(value)'")
                let result = try request.fetchOne(database)!
                XCTAssertEqual(Array(result.utf8), Array(value.utf8))
            }
        }
    }

    func testCachedSQLRequestRebindsUnicodeArguments() throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { database in
            for value in [composed, decomposed, composed] {
                let request = SQLRequest<String>(sql: "SELECT ?", arguments: [value], cached: true)
                let result = try request.fetchOne(database)!
                XCTAssertEqual(Array(result.utf8), Array(value.utf8))
            }
        }
    }
    
    func testCachedSQLRequestAfterSchemaChange() throws {
        // SQLite recompiles statements after a schema change, and this can
        // change the result columns.
        let dbQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try dbQueue.write { db in
            try db.execute(sql: """
                CREATE TABLE t(a);
                INSERT INTO t VALUES (1);
                """)
        }
        
        let request = SQLRequest(sql: "SELECT * FROM t", cached: true)
        try dbQueue.read { db in
            XCTAssertEqual(try request.fetchAll(db), [["a": 1]])
        }
        
        // Schema change performed by another connection
        let otherQueue = try makeDatabaseQueue(filename: "test.sqlite")
        try otherQueue.write { db in
            try db.execute(sql: "ALTER TABLE t ADD COLUMN b DEFAULT 2")
        }
        
        try dbQueue.inDatabase { db in
            XCTAssertEqual(try request.fetchAll(db), [["a": 1, "b": 2]])
        }
    }
    
    func testSQLLiteralInitializer() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let request = SQLRequest<String>(literal: SQL(sql: """
                SELECT ?
                """, arguments: ["O'Brien"]))
            
            let (sql, arguments) = try request.build(db)
            XCTAssertEqual(sql, """
                SELECT ?
                """)
            XCTAssertEqual(arguments, ["O'Brien"])
            
            let string = try request.fetchOne(db)!
            XCTAssertEqual(string, "O'Brien")
        }
    }
    
    func testLiteralInitializer() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let request = SQLRequest<String>("""
                SELECT \("O'Brien")
                """)
            
            let (sql, arguments) = try request.build(db)
            XCTAssertEqual(sql, """
                SELECT ?
                """)
            XCTAssertEqual(arguments, ["O'Brien"])
            
            let string = try request.fetchOne(db)!
            XCTAssertEqual(string, "O'Brien")
        }
    }
    
    func testSQLLiteralInitializerWithInterpolation() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            let request = SQLRequest<String>(literal: """
                SELECT \("O'Brien")
                """)
            
            let (sql, arguments) = try request.build(db)
            XCTAssertEqual(sql, """
                SELECT ?
                """)
            XCTAssertEqual(arguments, ["O'Brien"])
            
            let string = try request.fetchOne(db)!
            XCTAssertEqual(string, "O'Brien")
        }
    }
    
    func testSQLInterpolation() throws {
        // This test assumes SQLRequest interpolation is based on
        // SQLInterpolation, just like `SQL` literal. We thus test much less
        // cases.
        struct Player: Codable, TableRecord, FetchableRecord, PersistableRecord {
            var id: Int64
            var name: String
            
            static func filter(id: Int64) -> SQLRequest<Player> {
                """
                SELECT *
                FROM \(self)
                WHERE \(CodingKeys.id) = \(id)
                """
            }

            static func filter(ids: [Int64]) -> SQLRequest<Player> {
                """
                SELECT *
                FROM \(self)
                WHERE \(CodingKeys.id) IN \(ids)
                """
            }

            static func filter<IDS>(excludedIds: IDS) -> SQLRequest<Player>
            where IDS: Sequence, IDS.Element == Int64
            {
                """
                SELECT *
                FROM \(self)
                WHERE \(CodingKeys.id) NOT IN \(excludedIds)
                """
            }
            
            // The test pass if this method compiles.
            static func complexRequest() -> SQLRequest<Player> {
                let query: SQL = "SELECT * FROM \(self)"
                return SQLRequest(literal: query)
            }
        }
        
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.inDatabase { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text)
            }
            
            try Player(id: 1, name: "Arthur").insert(db)
            try Player(id: 42, name: "Barbara").insert(db)
            
            do {
                let request = Player.filter(id: 42)
                
                let (sql, arguments) = try request.build(db)
                XCTAssertEqual(sql, """
                    SELECT *
                    FROM "player"
                    WHERE "id" = ?
                    """)
                XCTAssertEqual(arguments, [42])
                
                let player = try request.fetchOne(db)!
                XCTAssertEqual(player.name, "Barbara")
            }
            
            do {
                let request = Player.filter(ids: [1, 2, 3])
                
                let (sql, arguments) = try request.build(db)
                XCTAssertEqual(sql, """
                    SELECT *
                    FROM "player"
                    WHERE "id" IN (?,?,?)
                    """)
                XCTAssertEqual(arguments, [1, 2, 3])
                
                let players = try request.fetchAll(db)
                XCTAssertEqual(players.count, 1)
                XCTAssertEqual(players[0].name, "Arthur")
            }
            
            do {
                let request = Player.filter(ids: [])
                
                let (sql, arguments) = try request.build(db)
                XCTAssertEqual(sql, """
                    SELECT *
                    FROM "player"
                    WHERE "id" IN (SELECT NULL WHERE NULL)
                    """)
                XCTAssert(arguments.isEmpty)
                
                let players = try request.fetchAll(db)
                XCTAssert(players.isEmpty)
            }
            
            do {
                let request = Player.filter(excludedIds: [42, 666])
                
                let (sql, arguments) = try request.build(db)
                XCTAssertEqual(sql, """
                    SELECT *
                    FROM "player"
                    WHERE "id" NOT IN (?,?)
                    """)
                XCTAssertEqual(arguments, [42, 666])
                
                let players = try request.fetchAll(db)
                XCTAssertEqual(players.count, 1)
                XCTAssertEqual(players[0].name, "Arthur")
            }
            
            do {
                let request = Player.filter(excludedIds: [])
                
                let (sql, arguments) = try request.build(db)
                XCTAssertEqual(sql, """
                    SELECT *
                    FROM "player"
                    WHERE "id" NOT IN (SELECT NULL WHERE NULL)
                    """)
                XCTAssert(arguments.isEmpty)
                
                let players = try request.fetchAll(db)
                XCTAssertEqual(players.count, 2)
            }
        }
    }
}
