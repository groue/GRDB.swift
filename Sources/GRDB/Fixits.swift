// Fixits for changes introduced by GRDB 8.0.0
// swiftlint:disable all

import Foundation

@available(*, unavailable, renamed: "SendableMetatype")
public typealias GRDBSendableMetatype = SendableMetatype

@available(*, unavailable, renamed: "RecordError")
public typealias PersistenceError = RecordError

extension Row {
    @available(*, unavailable, message: "Use withUnsafeData(atIndex:_:) instead.")
    public func dataNoCopy(atIndex index: Int) -> Data? { preconditionFailure() }
    
    @available(*, unavailable, message: "Use withUnsafeData(named:_:) instead.")
    public func dataNoCopy(named columnName: String) -> Data? { preconditionFailure() }
    
    @available(*, unavailable, message: "Use withUnsafeData(at:_:) instead.")
    public func dataNoCopy(_ column: some ColumnExpression) -> Data? { preconditionFailure() }
}

extension TableDefinition {
    @available(*, unavailable, message: "Use check(sql:) for raw SQL, or provide an SQL expression such as Column(\"a\") < Column(\"b\").")
    public func check(_ condition: some SQLExpressible) { preconditionFailure() }
}

// swiftlint:enable all
