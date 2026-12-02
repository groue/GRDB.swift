Migrating From GRDB 7 to GRDB 8
===============================

**This guide helps you upgrade your applications from GRDB 7 to GRDB 8.**

- [Preparing the Migration to GRDB 8](#preparing-the-migration-to-grdb-8)
- [New requirements](#new-requirements)
- [CocoaPods is no Longer Supported](#cocoapods-is-no-longer-supported)
- [SQLCipher](#sqlcipher)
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

## JSON User Info

The `databaseDecodingUserInfo` and `databaseEncodingUserInfo` properties of record types are now declared as `[CodingUserInfoKey: any Sendable]`, like `JSONDecoder.userInfo` and `JSONEncoder.userInfo`.

**Update the declarations of these properties in your record types.** In the Swift 6 language mode, a property declared as `[CodingUserInfoKey: Any]` no longer matches the protocol requirement, and is ignored by GRDB. The compiler does not emit any diagnostic.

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
