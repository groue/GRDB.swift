import Foundation

/// The extent of the shared subscription to a ``SharedValueObservation``.
public enum SharedValueObservationExtent: Sendable {
    /// The ``SharedValueObservation`` starts a single database observation,
    /// which stops when the `SharedValueObservation` is deallocated and all
    /// subscriptions terminated.
    ///
    /// This extent prevents the shared observation from recovering from
    /// database errors. To recover from database errors, you must create a new
    /// shared `SharedValueObservation` instance.
    case observationLifetime
    
    /// The ``SharedValueObservation`` stops database observation when the
    /// number of subscriptions drops down to zero. Database observation
    /// restarts on the next subscription.
    ///
    /// Database errors can be recovered by resubscribing to the
    /// shared observation.
    case whileObserved
}

/// A shared value observation saves database resources by sharing a single
/// underlying ``ValueObservation`` subscription.
///
/// - note: [**🔥 EXPERIMENTAL**](https://github.com/groue/GRDB.swift/blob/master/README.md#what-are-experimental-features)
///
/// You build a `SharedValueObservation` with the ``ValueObservation`` method
/// ``ValueObservation/shared(in:extent:)``. For example:
///
/// ```swift
/// let observation = ValueObservation.tracking { db in
///     try Player.fetchAll(db)
/// }
///
/// let sharedObservation = observation.shared(in: dbQueue)
///
/// let cancellable = sharedObservation.start { error in
///     // handle error
/// } onChange: { (players: [Player]) in
///     print("Fresh players: \(players)")
/// }
/// ```
///
/// The underlying subscription is shared if and only if you start observing
/// the database from the same `SharedValueObservation` instance:
///
/// ```swift
/// // Shared
/// let sharedObservation = ValueObservation
///     .tracking { db in ... }
///     .shared(in: dbQueue)
/// let cancellable1 = sharedObservation.start(...)
/// let cancellable2 = sharedObservation.start(...)
///
/// // NOT shared
/// let cancellable1 = ValueObservation
///     .tracking { db in ... }
///     .shared(in: dbQueue)
///     .start(...)
/// let cancellable2 = ValueObservation
///     .tracking { db in ... }
///     .shared(in: dbQueue)
///     .start(...)
/// ```
public final class SharedValueObservation<Element: Sendable>: Sendable {
    /// A client of the shared observation.
    private final class Client: DatabaseCancellable, @unchecked Sendable {
        // @unchecked Sendable because `lastSequence` is protected
        // by `notificationLock`.
        private let scheduler: AnyValueObservationScheduler
        private let onError: @Sendable (_ error: Error) -> Void
        private let onChange: @Sendable (Element) -> Void
        
        /// Cancellation does not acquire `notificationLock`, so that a client
        /// can be cancelled from any thread during a notification
        /// without deadlock.
        private let isCancelled = Mutex(false)
        
        /// Serializes notifications, so that a client that is notified from
        /// several threads (with the `unsafeDirect` scheduler) never
        /// notifies a result after a fresher one.
        ///
        /// The lock is recursive, so that a client can be notified from
        /// one of its notifications.
        private let notificationLock = NSRecursiveLock()
        
        /// The sequence number of the last notified result.
        ///
        /// Protected by `notificationLock`.
        private var lastSequence: UInt64?
        
        init(
            scheduler: AnyValueObservationScheduler,
            onError: @escaping @Sendable (_ error: Error) -> Void,
            onChange: @escaping @Sendable (Element) -> Void,
        ) {
            self.scheduler = scheduler
            self.onError = onError
            self.onChange = onChange
        }
        
        /// Notifies a result, unless the client is cancelled, or a
        /// fresher result was already notified.
        ///
        /// A notified error cancels the client, because an error
        /// is terminal.
        func receive(_ result: Result<Element, Error>, sequence: UInt64) {
            scheduler.schedule { [self] in
                notify(result, sequence: sequence)
            }
        }
        
        /// Notifies the initial result, unless the client is cancelled, or
        /// a fresher result was already notified.
        ///
        /// With an immediate scheduler, the result is notified before
        /// this method returns.
        func receiveInitial(_ result: Result<Element, Error>, sequence: UInt64) {
            scheduler.scheduleInitial { [self] in
                notify(result, sequence: sequence)
            }
        }
        
        /// After this method returns, no new notification starts.
        func cancel() {
            isCancelled.store(true)
        }
        
        private func notify(_ result: Result<Element, Error>, sequence: UInt64) {
            notificationLock.withLock {
                if let lastSequence, sequence <= lastSequence {
                    // A fresher result was already notified.
                    return
                }
                
                let shouldNotify = isCancelled.withLock { isCancelled in
                    if isCancelled { return false }
                    if case .failure = result {
                        // An error is terminal.
                        isCancelled = true
                    }
                    return true
                }
                guard shouldNotify else { return }
                lastSequence = sequence
                
                switch result {
                case .success(let value):
                    onChange(value)
                case .failure(let error):
                    onError(error)
                }
            }
        }
    }
    
    /// A subscription to the upstream ValueObservation.
    ///
    /// The identity of a subscription makes it possible to ignore the
    /// events of subscriptions that were replaced or ended.
    private final class Subscription: Sendable {
        private enum Phase {
            /// The subscription is starting with an immediate scheduler:
            /// its initial result is recorded, instead of being forwarded.
            case recording(Result<Element, Error>?)
            
            /// Results are forwarded.
            case forwarding
        }
        
        let isImmediate: Bool
        private let phase: Mutex<Phase>
        
        init(immediate: Bool) {
            self.isImmediate = immediate
            self.phase = Mutex(immediate ? .recording(nil) : .forwarding)
        }
        
        /// Returns true if the result was recorded as the initial result
        /// of an immediate subscription, and must not be forwarded.
        func record(_ result: Result<Element, Error>) -> Bool {
            phase.withLock { phase in
                if case .recording(.none) = phase {
                    phase = .recording(result)
                    return true
                }
                return false
            }
        }
        
        /// Stops recording, and returns the recorded initial result.
        func stopRecording() -> Result<Element, Error>? {
            phase.withLock { phase in
                defer { phase = .forwarding }
                if case .recording(let result) = phase {
                    return result
                }
                return nil
            }
        }
    }
    
    private struct SharedObservation: CustomStringConvertible {
        /// The current upstream subscription.
        var subscription: Subscription
        
        /// The cancellable of the upstream subscription, nil while the
        /// subscription is starting.
        var cancellable: AnyDatabaseCancellable?
        
        /// The latest value, and its sequence number.
        var latestValue: (value: Element, sequence: UInt64)?
        
        var clients: [ObjectIdentifier: Client]
        
        var description: String {
            let latestValue = latestValue.map { "\($0.value)" } ?? "nil"
            return "<SharedObservation latestValue:\(latestValue), clients:\(clients.count)>"
        }
    }
    
    private enum State: CustomStringConvertible {
        case notObserving
        case observing(SharedObservation)
        case completed(any Error, sequence: UInt64)
        
        var description: String {
            switch self {
            case .notObserving:
                return "notObserving"
            case .observing(let observation):
                return "observing(\(observation))"
            case .completed(let error, _):
                return "completed(\(error))"
            }
        }
    }
    
    private struct Storage {
        var state = State.notObserving
        
        /// The sequence number of the latest result. Sequence numbers make
        /// sure clients never notify a result after a fresher one.
        var sequence: UInt64 = 0
        
        mutating func nextSequence() -> UInt64 {
            sequence += 1
            return sequence
        }
    }
    
    /// What `start` does after it has registered a client.
    private enum StartAction {
        /// Waits for the initial value of the current subscription.
        case wait
        
        /// Notifies the initial result to the client.
        case notifyInitial(Result<Element, Error>, sequence: UInt64)
        
        /// Cancels the replaced subscription, if any, and starts a
        /// new one.
        case subscribe(Subscription, replacedCancellable: AnyDatabaseCancellable?)
    }
    
    private let extent: SharedValueObservationExtent
    private let startObservation: SharedValueObservationStart<Element>
    
    // Clients are notified, and subscriptions are started and cancelled,
    // outside of the lock, so that no user code and no database access runs
    // while the lock is held.
    private let storage = Mutex(Storage())
    
    init(
        extent: SharedValueObservationExtent,
        startObservation: @escaping SharedValueObservationStart<Element>,
    ) {
        self.extent = extent
        self.startObservation = startObservation
    }
    
    /// Starts observing the database and notifies fresh values on the
    /// actor that starts the observation.
    ///
    /// The observation lasts until the returned cancellable is cancelled
    /// or deallocated.
    ///
    /// For example:
    ///
    /// ```swift
    /// let sharedObservation = ValueObservation
    ///     .tracking { db in try Player.fetchAll(db) }
    ///     .shared(in: dbQueue)
    ///
    /// let cancellable = sharedObservation.start { error in
    ///     // handle error
    /// } onChange: { (players: [Player]) in
    ///     print("Fresh players: \(players)")
    /// }
    /// ```
    ///
    /// The `onError` and `onChange` closures are called on the actor that
    /// starts the observation: they can access the state of this actor.
    ///
    /// By default, fresh values are notified asynchronously. Pass
    /// `.immediate` if the first value should be notified immediately,
    /// before this method returns:
    ///
    /// ```swift
    /// let cancellable = sharedObservation.start(
    ///     scheduling: .immediate
    /// ) { error in
    ///     // handle error
    /// } onChange: { (players: [Player]) in
    ///     print("Fresh players: \(players)")
    /// }
    /// // <- here "Fresh players" is already printed.
    /// ```
    ///
    /// This method must be called from an actor. Calling it from
    /// a nonisolated context triggers a compiler error. See
    /// ``ValueObservation/start(in:scheduling:isolation:onError:onChange:)``
    /// for more information.
    ///
    /// - parameter scheduling: Determines when fresh values are notified.
    ///   By default, they are notified asynchronously.
    /// - parameter isolation: The actor on which `onError` and `onChange`
    ///   are called. By default, it is the caller's actor.
    /// - parameter onError: The closure to execute when the observation fails.
    /// - parameter onChange: The closure to execute on receipt of a
    ///   fresh value.
    /// - returns: A DatabaseCancellable that can stop the observation.
    public func start(
        scheduling: ValueObservationScheduling = .deferred,
        isolation: isolated any Actor = #isolation,
        onError: @escaping (_ error: Error) -> Void,
        onChange: @escaping (Element) -> Void)
    -> AnyDatabaseCancellable
    {
        let scheduler: ValueObservationScheduler = .isolated(
            immediate: scheduling.isImmediate,
            isolation: isolation)
        
        // The callbacks are only called from the actor: either
        // synchronously, from this method (immediate scheduling), or
        // from the actions of the scheduler.
        nonisolated(unsafe) let onError = onError
        nonisolated(unsafe) let onChange = onChange
        
        return start(
            scheduler: scheduler,
            onError: { error in
                onError(error)
            },
            onChange: { value in
                onChange(value)
            })
    }
    
    private func start(
        scheduler: some ValueObservationScheduler,
        onError: @escaping @Sendable (_ error: Error) -> Void,
        onChange: @escaping @Sendable (Element) -> Void)
    -> AnyDatabaseCancellable
    {
        let client = Client(
            scheduler: AnyValueObservationScheduler(scheduler),
            onError: onError,
            onChange: onChange)
        let clientID = ObjectIdentifier(client)
        let isImmediate = scheduler.isImmediate
        
        let action: StartAction = storage.withLock { storage in
            switch storage.state {
            case .notObserving:
                let subscription = Subscription(immediate: isImmediate)
                storage.state = .observing(SharedObservation(
                    subscription: subscription,
                    cancellable: nil,
                    latestValue: nil,
                    clients: [clientID: client]))
                return .subscribe(subscription, replacedCancellable: nil)
                
            case .observing(var observation):
                observation.clients[clientID] = client
                
                if let latestValue = observation.latestValue {
                    storage.state = .observing(observation)
                    return .notifyInitial(.success(latestValue.value), sequence: latestValue.sequence)
                }
                
                if isImmediate {
                    // The current subscription has not produced its
                    // initial value yet, and the client needs one right
                    // now: replace the subscription with an immediate one.
                    let replacedCancellable = observation.cancellable
                    let subscription = Subscription(immediate: true)
                    observation.subscription = subscription
                    observation.cancellable = nil
                    storage.state = .observing(observation)
                    return .subscribe(subscription, replacedCancellable: replacedCancellable)
                }
                
                storage.state = .observing(observation)
                return .wait
                
            case let .completed(error, sequence: sequence):
                return .notifyInitial(.failure(error), sequence: sequence)
            }
        }
        
        switch action {
        case .wait:
            break
            
        case let .notifyInitial(result, sequence: sequence):
            client.receiveInitial(result, sequence: sequence)
            
        case let .subscribe(subscription, replacedCancellable: replacedCancellable):
            replacedCancellable?.cancel()
            subscribe(subscription, initialClient: client)
        }
        
        return AnyDatabaseCancellable {
            client.cancel()
            self.dropClient(client)
        }
    }
    
    /// Starts an upstream subscription.
    ///
    /// When the subscription is immediate, `initialClient` is notified
    /// of the initial result before this method returns.
    private func subscribe(_ subscription: Subscription, initialClient: Client) {
        // Self retains the cancellable, so don't have the
        // cancellable retain self.
        let cancellable = startObservation(
            subscription.isImmediate,
            { [weak self] error in
                if subscription.record(.failure(error)) { return }
                self?.receive(.failure(error), from: subscription)
            },
            { [weak self] value in
                if subscription.record(.success(value)) { return }
                self?.receive(.success(value), from: subscription)
            })
        
        if subscription.isImmediate {
            guard let initialResult = subscription.stopRecording() else {
                fatalError("Immediate scheduling did not produce the expected initial value")
            }
            receiveInitial(initialResult, from: subscription, for: initialClient)
        }
        
        // The subscription may have been replaced or ended while it was
        // starting. In this case, discard its cancellable.
        let discardedCancellable: AnyDatabaseCancellable? = storage.withLock { storage in
            guard case .observing(var observation) = storage.state,
                  observation.subscription === subscription
            else {
                return cancellable
            }
            observation.cancellable = cancellable
            storage.state = .observing(observation)
            return nil
        }
        discardedCancellable?.cancel()
    }
    
    /// Handles the initial result of an immediate subscription, and
    /// notifies `initialClient` before this method returns.
    private func receiveInitial(
        _ result: Result<Element, Error>,
        from subscription: Subscription,
        for initialClient: Client)
    {
        let (initialResult, sequence, notifiedClients): (Result<Element, Error>, UInt64, [Client])
        (initialResult, sequence, notifiedClients) = storage.withLock { storage in
            guard case .observing(var observation) = storage.state,
                  observation.subscription === subscription
            else {
                // The subscription was replaced or ended. The initial
                // client did not get any result yet: its initial result
                // is notified with the lowest sequence number, before the
                // fresher ones it is already scheduled to receive.
                return (result, 0, [])
            }
            
            if let latestValue = observation.latestValue {
                // A fresher value was already received.
                return (.success(latestValue.value), latestValue.sequence, [])
            }
            
            let sequence = storage.nextSequence()
            let notifiedClients = observation.clients.values.filter { $0 !== initialClient }
            switch result {
            case .success(let value):
                observation.latestValue = (value, sequence)
                storage.state = .observing(observation)
            case .failure(let error):
                // The cancellable is not stored yet: `subscribe` discards it.
                storage.state = endedState(error, sequence: sequence)
            }
            return (result, sequence, notifiedClients)
        }
        
        for client in notifiedClients {
            client.receive(initialResult, sequence: sequence)
        }
        initialClient.receiveInitial(initialResult, sequence: sequence)
        
        if case .failure = initialResult {
            // The error has cancelled the initial client. When the
            // subscription was replaced, the client is still registered
            // in the current subscription: drop it.
            dropClient(initialClient)
        }
    }
    
    /// Handles a result of an upstream subscription.
    private func receive(_ result: Result<Element, Error>, from subscription: Subscription) {
        let (sequence, notifiedClients, endedCancellable): (UInt64, [Client], AnyDatabaseCancellable?)
        (sequence, notifiedClients, endedCancellable) = storage.withLock { storage in
            guard case .observing(var observation) = storage.state,
                  observation.subscription === subscription
            else {
                // Ignore results of a subscription that was replaced
                // or ended.
                return (0, [], nil)
            }
            
            let sequence = storage.nextSequence()
            let notifiedClients = Array(observation.clients.values)
            switch result {
            case .success(let value):
                observation.latestValue = (value, sequence)
                storage.state = .observing(observation)
                return (sequence, notifiedClients, nil)
            case .failure(let error):
                storage.state = endedState(error, sequence: sequence)
                return (sequence, notifiedClients, observation.cancellable)
            }
        }
        
        endedCancellable?.cancel()
        for client in notifiedClients {
            client.receive(result, sequence: sequence)
        }
    }
    
    private func dropClient(_ client: Client) {
        let stoppedCancellable: AnyDatabaseCancellable? = storage.withLock { storage in
            guard case .observing(var observation) = storage.state else {
                return nil
            }
            
            observation.clients.removeValue(forKey: ObjectIdentifier(client))
            if extent == .whileObserved && observation.clients.isEmpty {
                // When the subscription is still starting, its cancellable
                // is nil: `subscribe` discards it.
                storage.state = .notObserving
                return observation.cancellable
            }
            
            storage.state = .observing(observation)
            return nil
        }
        
        stoppedCancellable?.cancel()
    }
    
    /// The state after a subscription has failed.
    private func endedState(_ error: Error, sequence: UInt64) -> State {
        switch extent {
        case .observationLifetime:
            return .completed(error, sequence: sequence)
        case .whileObserved:
            return .notObserving
        }
    }
}

typealias SharedValueObservationStart<T> = @Sendable (
    _ immediate: Bool,
    _ onError: @escaping @Sendable (_ error: Error) -> Void,
    _ onChange: @escaping @Sendable (T) -> Void)
-> AnyDatabaseCancellable

// MARK: - Publishing Observed Values

extension SharedValueObservation {
#if canImport(Combine)
    /// Returns a publisher of observed values.
    ///
    /// For example:
    ///
    /// ```swift
    /// let observation = ValueObservation
    ///     .tracking { db in try Player.fetchAll(db) }
    ///     .shared(in: dbQueue)
    ///
    /// let publisher = observation.publisher()
    ///
    /// let cancellable = publisher.sink { completion in
    ///     // handle completion
    /// } receiveValue: { (players: [Player]) in
    ///     print("Fresh players: \(players)")
    /// }
    /// ```
    ///
    /// By default, fresh values are dispatched asynchronously on the
    /// main dispatch queue. You can change this behavior by providing a
    /// scheduler.
    ///
    /// For example, the ``ValueObservationScheduler/immediate``
    /// scheduler notifies all values on the main dispatch queue, and
    /// notifies the first one immediately when the observation starts. The
    /// `immediate` scheduling requires that the observation starts from the
    /// main dispatch queue (a fatal error is raised otherwise):
    ///
    /// ```swift
    /// let publisher = observation.publisher(scheduling: .immediate)
    ///
    /// let cancellable = publisher.sink { completion in
    ///     // handle completion
    /// } receiveValue: { (players: [Player]) in
    ///     print("Fresh players: \(players)")
    /// }
    /// // <- here "Fresh players" is already printed.
    /// ```
    ///
    /// - parameter scheduler: A ValueObservationScheduler. By default, fresh
    ///   values are dispatched asynchronously on the main dispatch queue.
    /// - returns: A Combine publisher
    public func publisher(
        scheduling scheduler: some ValueObservationScheduler = .mainActor,
    ) -> DatabasePublishers.Value<Element> {
        DatabasePublishers.Value { (onError, onChange) in
            self.start(
                scheduler: scheduler,
                onError: onError,
                onChange: onChange)
        }
    }
#endif
}

// MARK: - AsyncSequence

extension SharedValueObservation {
    /// Returns an asynchronous sequence of observed values.
    ///
    /// For example:
    ///
    /// ```swift
    /// let sharedObservation = ValueObservation
    ///     .tracking { db in try Player.fetchAll(db) }
    ///     .shared(in: dbQueue)
    ///
    /// for try await players in sharedObservation.values() {
    ///     print("Fresh players: \(players)")
    /// }
    /// ```
    public func values(
        bufferingPolicy: AsyncValueObservation<Element>.BufferingPolicy = .unbounded
    )
    -> AsyncValueObservation<Element>
    {
        AsyncValueObservation(bufferingPolicy: bufferingPolicy) { onError, onChange in
            // The callbacks only feed an AsyncThrowingStream: perform
            // them directly, without any extra thread hop.
            self.start(
                scheduler: .unsafeDirect,
                onError: onError,
                onChange: onChange)
        }
    }
}
