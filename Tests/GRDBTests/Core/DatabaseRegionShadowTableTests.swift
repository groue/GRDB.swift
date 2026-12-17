import XCTest
@testable import GRDB

/// Unannounced writes to virtual table shadow tables only impact the regions
/// that track the owning virtual table.
class DatabaseRegionShadowTableTests: GRDBTestCase {
    private func setUpSchema(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE chat(id INTEGER PRIMARY KEY, title TEXT, lastMsgId INTEGER);
            CREATE TABLE message(id INTEGER PRIMARY KEY, chatId INTEGER NOT NULL, text TEXT);
            CREATE VIRTUAL TABLE messageFts USING fts5(text, content='message', content_rowid='id');
            CREATE TRIGGER message_ai AFTER INSERT ON message BEGIN
              INSERT INTO messageFts(rowid, text) VALUES (NEW.id, NEW.text);
              UPDATE chat SET lastMsgId = NEW.id WHERE id = NEW.chatId;
            END;
            CREATE TRIGGER message_ad AFTER DELETE ON message BEGIN
              INSERT INTO messageFts(messageFts, rowid, text) VALUES ('delete', OLD.id, OLD.text);
            END;
            INSERT INTO chat(id, title) VALUES (1, 'one'), (2, 'two');
            """)
    }

    private func countChanges(
        _ dbQueue: DatabaseQueue,
        tracking region: some DatabaseRegionConvertible,
        during writes: () throws -> Void
    ) throws -> Int {
        let count = Mutex(0)
        let cancellable = DatabaseRegionObservation(tracking: region).start(
            in: dbQueue,
            onError: { XCTFail("Unexpected error: \($0)") },
            onChange: { _ in count.increment() })
        try withExtendedLifetime(cancellable) { try writes() }
        return count.load()
    }

    func testShadowTableOwner() {
        XCTAssertEqual(DatabaseRegion.shadowTableOwner("messageFts_docsize"), "messageFts")
        XCTAssertEqual(DatabaseRegion.shadowTableOwner("doc_text_fts_data"), "doc_text_fts")
        XCTAssertEqual(DatabaseRegion.shadowTableOwner("document_content"), "document")
        XCTAssertEqual(DatabaseRegion.shadowTableOwner("places_node"), "places")
        XCTAssertNil(DatabaseRegion.shadowTableOwner("message"))
        XCTAssertNil(DatabaseRegion.shadowTableOwner("_data"))
    }

    func testFTS5ShadowWritesDoNotImpactAnotherChatRow() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write(setUpSchema)

        // The insert announces a chat update (trigger), so the chat row
        // observer sees its events, including the unannounced FTS5 shadow
        // table writes. Only a change to chat 1 itself may notify it.
        let count = try countChanges(dbQueue, tracking: Table("chat").filter(key: 1)) {
            try dbQueue.write { db in
                try db.execute(sql: "INSERT INTO message(id, chatId, text) VALUES (1, 2, 'hello world')")
            }
            try dbQueue.write { db in
                try db.execute(sql: "DELETE FROM message WHERE id = 1")
            }
        }
        XCTAssertEqual(count, 0)
    }

    func testRealChangeStillImpactsChatRow() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write(setUpSchema)

        let count = try countChanges(dbQueue, tracking: Table("chat").filter(key: 1)) {
            try dbQueue.write { db in
                try db.execute(sql: "INSERT INTO message(id, chatId, text) VALUES (1, 1, 'hello world')")
            }
        }
        XCTAssertEqual(count, 1)
    }

    func testFTS5RegionStillImpactedByIndexedWrites() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write(setUpSchema)

        let count = try countChanges(dbQueue, tracking: Table("messageFts")) {
            try dbQueue.write { db in
                try db.execute(sql: "INSERT INTO message(id, chatId, text) VALUES (1, 2, 'hello world')")
            }
            try dbQueue.write { db in
                try db.execute(sql: "DELETE FROM message WHERE id = 1")
            }
        }
        XCTAssertEqual(count, 2)
    }

    func testFTS4RegionStillImpactedByShadowWrites() throws {
        // https://github.com/groue/GRDB.swift/issues/620
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.execute(sql: "CREATE VIRTUAL TABLE document USING fts4(content)")
        }
        let count = try countChanges(dbQueue, tracking: Table("document")) {
            try dbQueue.write { db in
                try db.execute(sql: "INSERT INTO document(content) VALUES ('foo')")
            }
        }
        XCTAssertEqual(count, 1)
    }

    func testFTS5FlushDuringAnotherChatUpdateDoesNotImpactChatRow() throws {
        // FTS5 buffers index writes in memory and flushes them into
        // `<fts>_data` when a later statement in the same transaction opens
        // a statement journal. That later statement here only announces
        // `UPDATE chat`, so the chat row observer sees all of its events,
        // including the unannounced flush.
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.execute(sql: """
                CREATE TABLE message(id INTEGER PRIMARY KEY, chatId INTEGER NOT NULL, text TEXT);
                CREATE TABLE chat(id INTEGER PRIMARY KEY, title TEXT,
                  lastMsgId INTEGER REFERENCES message(id) ON DELETE SET NULL);
                CREATE VIRTUAL TABLE messageFts USING fts5(text, content='message', content_rowid='id');
                CREATE TRIGGER message_ai AFTER INSERT ON message BEGIN
                  INSERT INTO messageFts(rowid, text) VALUES (NEW.id, NEW.text);
                END;
                INSERT INTO chat(id, title) VALUES (1, 'one'), (2, 'two'), (3, 'three');
                """)
        }
        let count = try countChanges(dbQueue, tracking: Table("chat").filter(key: 1)) {
            try dbQueue.write { db in
                for id in 1...50 {
                    try db.execute(
                        sql: "INSERT INTO message(id, chatId, text) VALUES (?, 2, ?)",
                        arguments: [id, "hello world \(id) lorem ipsum dolor sit amet"])
                }
                try db.execute(sql: "UPDATE chat SET lastMsgId = 50 WHERE id >= 2")
            }
        }
        XCTAssertEqual(count, 0)
    }

    func testUnannouncedChangeAttribution() {
        let chatRow = DatabaseRegion(table: "chat")
        XCTAssertFalse(chatRow.isImpactedByUnannouncedChange(in: "documentFts_data"))
        XCTAssertFalse(chatRow.isImpactedByUnannouncedChange(in: "documentFts_docsize"))
        // Not a known shadow table: conservative, as in issue 620.
        XCTAssertTrue(chatRow.isImpactedByUnannouncedChange(in: "audit"))
        // The owning virtual table is tracked.
        let fts = DatabaseRegion(table: "documentFts")
        XCTAssertTrue(fts.isImpactedByUnannouncedChange(in: "DOCUMENTFTS_data"))
        // A shadow-looking table named after a tracked table still counts.
        let docs = DatabaseRegion(table: "docs")
        XCTAssertTrue(docs.isImpactedByUnannouncedChange(in: "docs_vec_data"))
        XCTAssertTrue(DatabaseRegion.fullDatabase.isImpactedByUnannouncedChange(in: "x_data"))
    }
}
