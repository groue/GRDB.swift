// Import C SQLite functions
#if GRDBCIPHER // CocoaPods (SQLCipher subspec)
import SQLCipher
#elseif GRDBFRAMEWORK // GRDB.xcodeproj or CocoaPods (standard subspec)
import SQLite3
#elseif GRDBCUSTOMSQLITE // GRDBCustom Framework
#else // SPM
    #if SQLCipher // Takes precedence over SystemSQLite
    import SQLCipher
    #elseif SystemSQLite
    import GRDBSQLite
    #else
    #error("Enable a GRDB trait that provides SQLite.")
    #endif
#endif

import Foundation

/// NSUUID adopts DatabaseValueConvertible
extension NSUUID: DatabaseValueConvertible {
    /// Returns a BLOB database value containing the uuid bytes.
    public var databaseValue: DatabaseValue {
        var uuidBytes = ContiguousArray(repeating: UInt8(0), count: 16)
        return uuidBytes.withUnsafeMutableBufferPointer { buffer in
            getBytes(buffer.baseAddress!)
            return Data(bytes: buffer.baseAddress!, count: 16).databaseValue
        }
    }
    
    /// Returns an `NSUUID` from the specified database value.
    ///
    /// If the database value contains a string, parses this string as a uuid.
    ///
    /// If the database value contains a data blob that contains 16 bytes,
    /// returns a uuid from those bytes.
    ///
    /// Otherwise, returns nil.
    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> Self? {
        switch dbValue.storage {
        case .blob(let data) where data.count == 16:
            return data.withUnsafeBytes {
                #if canImport(Darwin)
                    self.init(uuidBytes: $0.bindMemory(to: UInt8.self).baseAddress)
                #else
                    guard let uuidBytes = $0.bindMemory(to: UInt8.self).baseAddress else {
                        return nil as Self?
                    }
                    return NSUUID(uuidBytes: uuidBytes) as? Self
                #endif
            }
        case .string(let string):
            return NSUUID(uuidString: string) as? Self
        default:
            return nil
        }
    }
}

/// UUID adopts DatabaseValueConvertible
extension UUID: DatabaseValueConvertible {
    /// Returns a BLOB database value containing the uuid bytes.
    public var databaseValue: DatabaseValue {
        withUnsafeBytes(of: uuid) {
            Data(bytes: $0.baseAddress!, count: $0.count).databaseValue
        }
    }
    
    /// Returns a `UUID` from the specified database value.
    ///
    /// If the database value contains a string, parses this string as a uuid.
    ///
    /// If the database value contains a data blob that contains 16 bytes,
    /// returns a uuid from those bytes.
    ///
    /// Otherwise, returns nil.
    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> UUID? {
        switch dbValue.storage {
        case .blob(let data) where data.count == 16:
            return data.withUnsafeBytes {
                UUID(uuid: $0.bindMemory(to: uuid_t.self).first!)
            }
        case .string(let string):
            return UUID(uuidString: string)
        default:
            return nil
        }
    }
}

extension UUID: StatementColumnConvertible {
    @inline(always)
    @inlinable
    public init?(sqliteStatement: SQLiteStatement, index: CInt) {
        switch sqlite3_column_type(sqliteStatement, index) {
        case SQLITE_TEXT:
            let string = String(sqliteStatement: sqliteStatement, index: index)
            guard let uuid = UUID(uuidString: string) else {
                return nil
            }
            self.init(uuid: uuid.uuid)
        case SQLITE_BLOB:
            guard sqlite3_column_bytes(sqliteStatement, index) == 16,
                  let blob = sqlite3_column_blob(sqliteStatement, index)
            else {
                return nil
            }
            self.init(uuid: blob.assumingMemoryBound(to: uuid_t.self).pointee)
        default:
            return nil
        }
    }
}
