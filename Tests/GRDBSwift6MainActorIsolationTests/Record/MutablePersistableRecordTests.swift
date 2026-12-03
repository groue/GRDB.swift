import GRDB
import Testing

// Declare a nonisolated record
nonisolated private struct Player {
    var id: Int64?
    var name: String
}

// Check the minimum amount of code required to add each
// conformance in a dedicated extension.
extension Player: Codable { }
extension Player: Identifiable { }
extension Player: MutablePersistableRecord {
    nonisolated mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

@Suite struct MutablePersistableRecordTests {
    @Test func insert_record() async throws {
        let dbQueue = try DatabaseQueue()
        try await dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
            }
            
            var player = Player(name: "Arthur")
            try player.insert(db)
            #expect(player.id == 1)
            
            let playerCount = try Player.fetchCount(db)
            #expect(playerCount == 1)
        }
    }
}
