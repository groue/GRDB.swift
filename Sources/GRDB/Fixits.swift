// Fixits for changes introduced by GRDB 8.0.0
// swiftlint:disable all

import Dispatch
import Foundation

@available(*, unavailable, renamed: "DispatchQueueValueObservationScheduler")
public typealias AsyncValueObservationScheduler = DispatchQueueValueObservationScheduler

@available(*, unavailable, renamed: "SendableMetatype")
public typealias GRDBSendableMetatype = SendableMetatype

extension ValueObservationScheduling {
    @available(*, unavailable, message: "Remove the scheduling argument.")
    public static func async(onQueue queue: DispatchQueue) -> Self { preconditionFailure() }
    
    @available(*, unavailable, message: "ValueObservation always notifies fresh values on the actor that starts the observation. Remove this scheduling, or start the observation from the main actor.")
    public static var mainActor: Self { preconditionFailure() }
    
    @available(*, unavailable, message: "Remove the scheduling argument.")
    public static var task: Self { preconditionFailure() }
    
    @available(*, unavailable, message: "Remove the scheduling argument.")
    public static func task(priority: TaskPriority) -> Self { preconditionFailure() }
}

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

extension ValueObservation {
    @available(*, unavailable, message: "Remove the scheduling argument. The scheduling of values and errors is now specified when the shared observation starts.")
    public func shared(
        in reader: any DatabaseReader,
        scheduling scheduler: some ValueObservationScheduler,
        extent: SharedValueObservationExtent = .whileObserved)
    -> SharedValueObservation<Reducer.Value>
    where Reducer: ValueReducer
    { preconditionFailure() }
    
    @available(*, unavailable, message: "ValueObservation must be started from an actor, and must use a valid scheduling parameter.")
    @preconcurrency public func start(
        in reader: any DatabaseReader,
        scheduling: some ValueObservationScheduler,
        onError: @escaping @Sendable (_ error: Error) -> Void,
        onChange: @escaping @Sendable (Reducer.Value) -> Void)
    -> AnyDatabaseCancellable
    where Reducer: ValueReducer
    { preconditionFailure() }

    @available(*, unavailable, message: "Remove the scheduling argument.")
    public func values(
        in reader: any DatabaseReader,
        scheduling scheduler: some ValueObservationScheduler,
        bufferingPolicy: AsyncValueObservation<Reducer.Value>.BufferingPolicy = .unbounded)
    -> AsyncValueObservation<Reducer.Value>
    where Reducer: ValueReducer
    { preconditionFailure() }
}

extension ValueObservationScheduler {
    @available(*, unavailable, message: "Use the isImmediate property instead")
    public func immediateInitialValue() -> Bool { preconditionFailure() }
}

public struct _UnavailableValueObservationScheduler: ValueObservationScheduler {
    public var isImmediate: Bool { preconditionFailure() }
    public func schedule(_ action: @escaping @Sendable () -> Void) { preconditionFailure() }
}

extension ValueObservationScheduler where Self == _UnavailableValueObservationScheduler {
    @available(*, unavailable, message: "No longer supported, without replacement.")
    public static var task: Self { preconditionFailure() }
    
    @available(*, unavailable, message: "No longer supported, without replacement.")
    public static func task(priority: TaskPriority) -> Self { preconditionFailure() }
}

// swiftlint:enable all
