// Checks that an application can use GRDB.xcframework.
// See the test_universal_xcframework target of the Makefile.
import GRDB

let dbQueue = try DatabaseQueue()
try dbQueue.read { db in
    print(try String.fetchOne(db, sql: "SELECT sqlite_version()")!)
}
