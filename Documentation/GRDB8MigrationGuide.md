Migrating From GRDB 7 to GRDB 8
===============================

**This guide helps you upgrade your applications from GRDB 7 to GRDB 8.**

- [Preparing the Migration to GRDB 8](#preparing-the-migration-to-grdb-8)
- [New requirements](#new-requirements)
- [CocoaPods is no Longer Supported](#cocoapods-is-no-longer-supported)
- [SQLCipher](#sqlcipher)
- [Shorthand Closure Notation in Asynchronous Database Accesses](#shorthand-closure-notation-in-asynchronous-database-accesses)
- [Removing Duplicate Observed Values](#removing-duplicate-observed-values)
- [Cached Statements](#cached-statements)
- [JSON User Info](#json-user-info)

## Preparing the Migration to GRDB 8

Before upgrading, ensure you are using the [latest GRDB 7 release](https://github.com/groue/GRDB.swift/tags) and address any deprecation warnings. Once this is done, proceed with upgrading to GRDB 8. Due to breaking changes, your application may no longer compile. Follow the fix-it suggestions, and review the specific modifications described below.

## New requirements

GRDB requirements have been bumped:

- **Swift Compiler 6.4+** (was Swift 6.1+)
- **Xcode 27.0+** (was Xcode 16.3+)
- **iOS 15.0+** (was iOS 13.0+)
- **macOS 12.0+** (was macOS 10.15+)
- **tvOS 15.0+** (was tvOS 13.0+)
- **watchOS 9.0+** (was watchOS 7.0+)
- **SQLite 3.36.0+** (was SQLite 3.20.0+)
- **SQLCipher 4.5+** (was SQLCipher 3.4+)

## CocoaPods is no Longer Supported

GRDB 8 is no longer distributed with CocoaPods. Install it with the Swift Package Manager, or manually. See [Installation](../README.md#installation).

## SQLCipher

To use GRDB with SQLCipher, enable the `SQLCipher` trait of the GRDB package. There is no longer any need to fork GRDB. See [Encryption](../README.md#encryption).

When GRDB uses SQLCipher, access SQLite C functions with `import SQLCipher` only. Importing `SQLite3` or `GRDBSQLite` can link the system SQLite next to SQLCipher, which creates undefined behavior.

## Shorthand Closure Notation in Asynchronous Database Accesses

If your application uses the shorthand closure notation in asynchronous database accesses, you must rewrite those accesses with standard closures:

```swift
// GRDB 7
let players = try await writer.read(Player.fetchAll)

// GRDB 8
let players = try await writer.read { db in
    try Player.fetchAll(db)
}
```

To find the accesses to rewrite, look for these compiler warnings:

- In the Swift 6 language mode, the compiler selects the synchronous database access instead of the intended asynchronous one, and emits the warning "No 'async' operations occur within 'await' expression".
- In the Swift 5 language mode, the compiler emits the warning "Converting a value of type '(Database) throws -> [Player]' to type '(Database) throws -> sending [Player]' risks causing data races; this is an error in the Swift 6 language mode".

Synchronous database accesses are not affected: `try writer.read(Player.fetchAll)` is still supported.

## Removing Duplicate Observed Values

The `ValueObservation.removeDuplicates(by:)` method now requires a `Sendable` predicate closure. If the compiler reports that your predicate is not `Sendable`, make it `Sendable`, for example by capturing only `Sendable` values.

`ValueObservation.removeDuplicates()`, which compares `Equatable` values, is not affected.

## Cached Statements

The statements returned by `Database.cachedStatement(sql:)` and `Database.cachedStatement(literal:)` no longer preserve their arguments between two calls. You must set the arguments of a cached statement each time you load it from the cache:

```swift
// GRDB 7: relies on the arguments set by the first call.
try db.cachedStatement(sql: "INSERT INTO player (name) VALUES (?)")
    .setArguments(["Arthur"])
try db.cachedStatement(sql: "INSERT INTO player (name) VALUES (?)")
    .execute()

// GRDB 8: set arguments each time.
try db.cachedStatement(sql: "INSERT INTO player (name) VALUES (?)")
    .execute(arguments: ["Arthur"])
```

Two calls with the same SQL no longer return the same statement when the first one is still in use (held by the application or by a cursor). This allows nested iterations of the same cached SQL.

## JSON User Info

The `databaseDecodingUserInfo` and `databaseEncodingUserInfo` properties of record types are now declared as `[CodingUserInfoKey: any Sendable]`, like `JSONDecoder.userInfo` and `JSONEncoder.userInfo`.

Update the declarations of these properties in your record types, as below. In the Swift 6 language mode, a property declared as `[CodingUserInfoKey: Any]` no longer matches the protocol requirement, and is ignored by GRDB. The compiler does not emit any diagnostic.

```swift
// GRDB 7
struct Player: FetchableRecord, Decodable {
    static var databaseDecodingUserInfo: [CodingUserInfoKey: Any] { ... }
}

// GRDB 8
struct Player: FetchableRecord, Decodable {
    static var databaseDecodingUserInfo: [CodingUserInfoKey: any Sendable] { ... }
}
```
