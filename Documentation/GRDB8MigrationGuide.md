Migrating From GRDB 7 to GRDB 8
===============================

**This guide helps you upgrade your applications from GRDB 7 to GRDB 8.**

- [Preparing the Migration to GRDB 8](#preparing-the-migration-to-grdb-8)
- [New requirements](#new-requirements)
- [CocoaPods is no Longer Supported](#cocoapods-is-no-longer-supported)
- [SQLCipher](#sqlcipher)
- [Starting Value Observations](#starting-value-observations)
- [Shorthand Closure Notation in Asynchronous Database Accesses](#shorthand-closure-notation-in-asynchronous-database-accesses)
- [Decoding Prefetched Associations](#decoding-prefetched-associations)
- [Removing Duplicate Observed Values](#removing-duplicate-observed-values)
- [Cached Statements](#cached-statements)
- [WAL Mode and In-Memory Databases](#wal-mode-and-in-memory-databases)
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
- **SQLCipher 4.5.1+** (was SQLCipher 3.4+)

## CocoaPods is no Longer Supported

GRDB 8 is no longer distributed with CocoaPods. Install it with the Swift Package Manager, or manually. See [Installation](../README.md#installation).

## SQLCipher

To use GRDB with SQLCipher, enable the `SQLCipher` trait of the GRDB package. There is no longer any need to fork GRDB. See [Encryption](../README.md#encryption).

When GRDB uses SQLCipher, access SQLite C functions with `import SQLCipher` only. Importing `SQLite3` or `GRDBSQLite` can link the system SQLite next to SQLCipher, which creates undefined behavior.

## Starting Value Observations

In GRDB 7, `ValueObservation` notifies fresh values on the main actor, or on a `DispatchQueue`. In GRDB 8, the `start` method must be called from an actor, and always notifies fresh values on this actor. Its `onError` and `onChange` closures no longer have to be `Sendable`.

Observations started from the main actor, without any `scheduling` argument or with the `.immediate` scheduling, are not affected.

```swift
// GRDB 7+8
@MainActor func start() {
    cancellable = observation.start(in: dbQueue) { error in
        // Handle error
    } onChange: { (players: [Player]) in
        self.players = players
    }
}
```

When application code starts observation from nonisolated code, or provides an explicit `DispatchQueue`, the compiler reports some errors:

```swift
// GRDB 8
nonisolated func start() {
    // ❌ call to actor-isolated instance method
    // 'start(in:scheduling:isolation:onError:onChange:)' in a
    // synchronous nonisolated context
    // ❌ 'nil' is not compatible with expected argument type
    // 'any Actor'
    cancellable = observation.start(
        in: dbQueue,
        // ❌ 'async(onQueue:)' is unavailable: Remove the scheduling argument.
        scheduling: .async(onQueue: .main),
    ) { error in
        // Handle error
    } onChange: { (players: [Player]) in
        print("Fresh players: \(players)")
    }
}
```

To fix those errors, isolate the code in an actor, such as the main actor, and remove the `scheduling` argument:

```swift
// GRDB 8
@MainActor func start() {
    cancellable = observation.start(in: dbQueue) { error in
        // Handle error
    } onChange: { (players: [Player]) in
        print("Fresh players: \(players)")
    }
}
```

Nonisolated code that is asynchronous can also iterate the asynchronous sequence returned by `values(in:)`.

`SharedValueObservation` follows the same rules: its `start` method must be called from an actor, and notifies fresh values on this actor.

## Shorthand Closure Notation in Asynchronous Database Accesses

In applications compiled in the Swift 5 language mode, an asynchronous database access that uses the shorthand closure notation triggers a compiler warning with GRDB 8:

```swift
// GRDB 8, application in Swift 5 language mode
// ⚠️ Converting a value of type '(Database) throws -> [Player]' to
// type '(Database) throws -> sending [Player]' risks causing
// data races; this is an error in the Swift 6 language mode
let players = try await dbQueue.read(Player.fetchAll)
```

Fix this warning by writing a regular closure:

```swift
// GRDB 8, application in Swift 5 language mode
let players = try await dbQueue.read { db in
    try Player.fetchAll(db)
}
```

Applications compiled in the Swift 6 language mode do not need to adapt their usages of the shorthand closure notation.

Synchronous database accesses are not affected, and still accept the shorthand closure notation in all language modes.

## Decoding Prefetched Associations

In GRDB 8, records decode the properties that hold values prefetched by `including(all:)`, using the `FetchableRecord` or `DatabaseValueConvertible` conformance of those values, when available, instead of `Decodable`. Columns and other associated records were already decoded this way.

This fixes an unexpected GRDB 7 behavior, which would ignore those `FetchableRecord` or `DatabaseValueConvertible` conformances, and consider the `Decodable` conformance only.

For example, a `DatabaseValueConvertible` type that wraps a `UUID` would fail to decode a database blob, because the `Decodable` conformance of `UUID` only accepts strings. If such a type implements `init(from decoder: any Decoder)` with a workaround for this problem, this workaround can be removed (see [#1802](https://github.com/groue/GRDB.swift/discussions/1802)).

This change impacts prefetched dates that are decoded from numerical values in the database. GRDB 7 decodes seconds since 2001 (the `Decodable` implementation of `Date`). GRDB 8 decodes seconds since 1970 (the `DatabaseValueConvertible` implementation of `Date`). No error is thrown, but the decoded dates are 31 years off:

```swift
struct PlayerInfo: Decodable, FetchableRecord {
    var player: Player
    // GRDB 7: Decodes numerical values as seconds since 2001
    // GRDB 8: Decodes numerical values as seconds since 1970
    var scoreDates: [Date]
}

let request = Player.including(all: Player.scores
    .select(Column("date"))
    .forKey("scoreDates"))
let playerInfos = try PlayerInfo.fetchAll(db, request)
```

To preserve the old behavior with GRDB 8, declare the `.timeIntervalSinceReferenceDate` date decoding strategy in the record that prefetches those dates:

```swift
// GRDB 8 (same behavior as GRDB 7)
struct PlayerInfo: Decodable, FetchableRecord {
    static func databaseDateDecodingStrategy(
        for column: String
    ) -> DatabaseDateDecodingStrategy {
        .timeIntervalSinceReferenceDate
    }

    var player: Player
    var scoreDates: [Date]
}
```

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

## WAL Mode and In-Memory Databases

In GRDB 7, an in-memory `DatabaseQueue` ignores `Configuration.journalMode`. In GRDB 8, it fails to open when `journalMode` is `.wal`, because in-memory SQLite databases do not currently support the WAL mode.

Applications that share a WAL configuration between their database file and in-memory databases, such as databases for tests or SwiftUI previews, need to reset the journal mode for in-memory databases:

```swift
// GRDB 8
var config: Configuration = ...
config.journalMode = .default
let memoryQueue = try DatabaseQueue(configuration: config)
```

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
