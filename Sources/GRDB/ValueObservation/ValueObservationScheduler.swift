import Dispatch
import Foundation

/// A type that determines when `ValueObservation` notifies its fresh values.
///
/// ## Topics
///
/// ### Built-In Schedulers
///
/// - ``async(onQueue:)``
/// - ``immediate``
/// - ``mainActor``
/// - ``DispatchQueueValueObservationScheduler``
/// - ``MainQueueValueObservationScheduler``
public protocol ValueObservationScheduler: Sendable {
    /// A Boolean value indicating whether the initial value is notified
    /// synchronously, when the observation starts.
    ///
    /// When the result is true, this property was called in an isolation
    /// context that allows notifying the initial value.
    var isImmediate: Bool { get }
    
    func schedule(_ action: @escaping @Sendable () -> Void)
}

extension ValueObservationScheduler {
    func scheduleInitial(_ action: @escaping @Sendable () -> Void) {
        if isImmediate {
            // Safe, because the `isImmediate` documentation specifies that
            // when its value is true, it is called in an isolation context
            // that allows notifying the initial value.
            action()
        } else {
            schedule(action)
        }
    }
}

// MARK: - AnyValueObservationScheduler

struct AnyValueObservationScheduler: ValueObservationScheduler {
    private let _isImmediate: @Sendable () -> Bool
    private let _schedule: @Sendable (@escaping @Sendable () -> Void) -> Void
    
    init(_ base: some ValueObservationScheduler) {
        _isImmediate = { base.isImmediate }
        _schedule = { base.schedule($0) }
    }
    
    var isImmediate: Bool {
        _isImmediate()
    }
    
    func schedule(_ action: @escaping @Sendable () -> Void) {
        _schedule(action)
    }
}

// MARK: - DispatchQueueValueObservationScheduler

/// A scheduler that asynchronously notifies fresh values on a `DispatchQueue`.
public struct DispatchQueueValueObservationScheduler: ValueObservationScheduler {
    var queue: DispatchQueue
    
    public init(queue: DispatchQueue) {
        self.queue = queue
    }
    
    public var isImmediate: Bool { false }
    
    public func schedule(_ action: @escaping @Sendable () -> Void) {
        queue.async(execute: action)
    }
}

extension ValueObservationScheduler where Self == DispatchQueueValueObservationScheduler {
    /// A scheduler that asynchronously notifies fresh values on the
    /// given `DispatchQueue`.
    ///
    /// For example:
    ///
    /// ```swift
    /// let observation = ValueObservation.tracking { db in
    ///     try Player.fetchAll(db)
    /// }
    ///
    /// let publisher = observation.publisher(
    ///     in: dbQueue,
    ///     scheduling: .async(onQueue: .main))
    ///
    /// let cancellable = publisher.sink { completion in
    ///     // handle completion
    /// } receiveValue: { (players: [Player]) in
    ///     print("Fresh players: \(players)")
    /// }
    /// ```
    ///
    /// - warning: Make sure you provide a serial queue, because a
    ///   concurrent one such as `DispatchQueue.global(qos: .default)` would
    ///   mess with the ordering of fresh value notifications.
    public static func async(onQueue queue: DispatchQueue) -> Self {
        DispatchQueueValueObservationScheduler(queue: queue)
    }

    /// A scheduler that asynchronously notifies all values on the
    /// main actor.
    ///
    /// For example:
    ///
    /// ```swift
    /// let observation = ValueObservation.tracking { db in
    ///     try Player.fetchAll(db)
    /// }
    ///
    /// let publisher = observation.publisher(
    ///     in: dbQueue,
    ///     scheduling: .mainActor)
    ///
    /// let cancellable = publisher.sink { completion in
    ///     MainActor.assumeIsolated {
    ///         // handle completion
    ///     }
    /// } receiveValue: { (players: [Player]) in
    ///     MainActor.assumeIsolated {
    ///         print("Fresh players: \(players)")
    ///     }
    /// }
    /// ```
    public static var mainActor: Self {
        DispatchQueueValueObservationScheduler(queue: .main)
    }
}

// MARK: - IsolatedValueObservationScheduler

/// A scheduler that notifies values on the actor it is created from.
final class IsolatedValueObservationScheduler: ValueObservationScheduler {
    typealias Action = @Sendable () -> Void
    
    var isImmediate: Bool {
        if immediate {
            isolation.preconditionIsolated()
        }
        return immediate
    }
    
    private let immediate: Bool
    private weak let isolation: any Actor!
    private let continuation: AsyncStream<Action>.Continuation
    
    init(
        immediate: Bool,
        isolation: isolated any Actor)
    {
        self.immediate = immediate
        self.isolation = isolation
        let (actions, continuation) = AsyncStream.makeStream(of: Action.self)
        Task { [weak isolation] in
            for await action in actions {
                guard let isolation else {
                    // The actor has been deallocated: drain the stream to release memory.
                    continue
                }
                await Self.perform(action, isolation: isolation)
            }
        }
        self.continuation = continuation
    }
    
    deinit {
        continuation.finish()
    }
    
    func schedule(_ action: @escaping @Sendable () -> Void) {
        // Don't buffer actions that would never be performed.
        guard isolation != nil else { return }
        continuation.yield(action)
    }
    
    private static func perform(
        _ action: Action,
        isolation: isolated any Actor
    ) async {
        action()
    }
}

extension ValueObservationScheduler where Self == IsolatedValueObservationScheduler {
    static func isolated(
        immediate: Bool,
        isolation: isolated any Actor
    ) -> Self {
        IsolatedValueObservationScheduler(immediate: immediate, isolation: isolation)
    }
}

// MARK: - MainQueueValueObservationScheduler

/// A scheduler that notifies all values on the main dispatch queue.
public struct MainQueueValueObservationScheduler: ValueObservationScheduler {
    let immediate: Bool
    
    public var isImmediate: Bool {
        if immediate {
            GRDBPrecondition(
                Thread.isMainThread,
                "ValueObservation must be started from the main thread.")
        }
        return immediate
    }
    
    public func schedule(_ action: @escaping @Sendable () -> Void) {
        DispatchQueue.main.async(execute: action)
    }
}

extension ValueObservationScheduler where Self == MainQueueValueObservationScheduler {
    /// A scheduler that notifies all values on the main dispatch queue. The
    /// first value is immediately notified when the `ValueObservation`
    /// is started.
    ///
    /// For example:
    ///
    /// ```swift
    /// let observation = ValueObservation.tracking { db in
    ///     try Player.fetchAll(db)
    /// }
    ///
    /// let publisher = observation.publisher(
    ///     in: dbQueue,
    ///     scheduling: .immediate)
    ///
    /// let cancellable = publisher.sink { completion in
    ///     MainActor.assumeIsolated {
    ///         // handle completion
    ///     }
    /// } receiveValue: { (players: [Player]) in
    ///     MainActor.assumeIsolated {
    ///         print("Fresh players: \(players)")
    ///     }
    /// }
    /// // <- here "Fresh players" is already printed.
    /// ```
    ///
    /// - important: this scheduler requires that the observation is started
    ///  from the main dispatch queue. A fatal error is raised otherwise.
    public static var immediate: Self {
        MainQueueValueObservationScheduler(immediate: true)
    }

    static func mainQueue(immediate: Bool) -> Self {
        MainQueueValueObservationScheduler(immediate: immediate)
    }
}

// MARK: - UnsafeDirectValueObservationScheduler

/// A scheduler that performs actions on the thread that schedules them.
///
/// This scheduler is only suitable for actions that are thread-safe. It
/// avoids a thread hop between the observer and the consumer of values.
struct UnsafeDirectValueObservationScheduler: ValueObservationScheduler {
    var isImmediate: Bool
    
    func schedule(_ action: @escaping @Sendable () -> Void) {
        action()
    }
}

extension ValueObservationScheduler where Self == UnsafeDirectValueObservationScheduler {
    static var unsafeDirect: Self {
        UnsafeDirectValueObservationScheduler(isImmediate: false)
    }
    
    static func unsafeDirect(immediate: Bool) -> Self {
        UnsafeDirectValueObservationScheduler(isImmediate: immediate)
    }
}

