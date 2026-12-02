import GRDB
import LibraryWithoutTraits

let dbQueue = try openDatabase()
try dbQueue.read { db in
    print(try String.fetchOne(db, sql: "SELECT sqlite_version()")!)
}
