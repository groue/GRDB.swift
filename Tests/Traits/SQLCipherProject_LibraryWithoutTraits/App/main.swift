// An Xcode app project that enables the SQLCipher trait of GRDB (see the
// package dependencies of the project), and uses a library that does not
// specify GRDB traits.

import GRDB
import LibraryWithoutTraits

let dbQueue = try openDatabase()
try dbQueue.read { db in
    print(try String.fetchOne(db, sql: "SELECT sqlite_version()")!)
}
