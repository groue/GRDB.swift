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
/// ``ValueObservation/shared(in:scheduling:extent:)``. For example:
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
/// let sharedObservation = ValueObservation.tracking { db in ... }.shared(in: dbQueue)
/// let cancellable1 = sharedObservation.start(...)
/// let cancellable2 = sharedObservation.start(...)
///
/// // NOT shared
/// let cancellable1 = ValueObservation.tracking { db in ... }.shared(in: dbQueue).start(...)
/// let cancellable2 = ValueObservation.tracking { db in ... }.shared(in: dbQueue).start(...)
/// ```
public final class SharedValueObservation<Element: Sendable>: @unchecked Sendable {
    // @unchecked Sendable because state is protected by `condition`.
    private let scheduling: ValueObservationScheduling
    private let extent: SharedValueObservationExtent
    private let startObservation: SharedValueObservationStart<Element>
    
    // Protects the state below. Clients are notified outside of the
    // lock, so that a client can be cancelled from any thread during a
    // notification without deadlock.
    //
    // A condition lets a client that needs an immediate initial value
    // wait until the upstream observation, started by another client
    // from another thread, has fetched its initial value.
    private let condition = NSCondition()
    
    // protected by condition
    private var clients: [Client]
    private var currentSubscription: ValueObservationSubscription? // nil when not observing
    private var lastResult: Result<Element, Error>?
    
    /// A subscription to the upstream ValueObservation.
    ///
    /// Events and cancellables of a subscription that is no longer
    /// the current one are ignored.
    private final class ValueObservationSubscription: @unchecked Sendable {
        // @unchecked Sendable because state is protected by
        // the lock of SharedValueObservation.
        var cancellable: AnyDatabaseCancellable?
    }
    
    /// A client receives the events of the shared observation, and
    /// notifies them with its own scheduler.
    ///
    /// The events received while the client is starting are notified
    /// when the client finishes starting, so that the first one can be
    /// notified synchronously, from the caller of `start`.
    private final class Client: Sendable {
        private let scheduler: any ValueObservationScheduler
        private let onError: @Sendable (Error) -> Void
        private let onChange: @Sendable (Element) -> Void
        private let stateMutex = Mutex(State())
        
        private struct State {
            var isCancelled = false
            var isStarting = true
            /// The events received while the client is starting.
            var pendingEvents: [Result<Element, Error>] = []
        }
        
        init(
            scheduler: some ValueObservationScheduler,
            onError: @escaping @Sendable (Error) -> Void,
            onChange: @escaping @Sendable (Element) -> Void
        ) {
            self.scheduler = scheduler
            self.onError = onError
            self.onChange = onChange
        }
        
        /// Notifies an event, unless the client is starting. In this case,
        /// the event is notified when the client finishes starting.
        func receive(_ result: Result<Element, Error>) {
            let shouldSchedule = stateMutex.withLock { state in
                if state.isCancelled {
                    return false
                }
                if state.isStarting {
                    state.pendingEvents.append(result)
                    return false
                }
                return true
            }
            if shouldSchedule {
                scheduler.schedule { self.notify(result) }
            }
        }
        
        /// Notifies the events received while the client was starting.
        /// The first one is the initial event of the client.
        ///
        /// After this method returns, events are notified as soon as they
        /// are received.
        func finishStart() {
            var isInitialEvent = true
            while let result = nextPendingEvent() {
                if isInitialEvent {
                    isInitialEvent = false
                    scheduler.scheduleInitial { self.notify(result) }
                } else {
                    scheduler.schedule { self.notify(result) }
                }
            }
        }
        
        /// After this method returns, no new notification starts.
        func cancel() {
            stateMutex.withLock { $0.isCancelled = true }
        }
        
        /// Returns the next pending event, or stops the starting phase
        /// if there is none.
        private func nextPendingEvent() -> Result<Element, Error>? {
            stateMutex.withLock { state in
                if state.pendingEvents.isEmpty {
                    state.isStarting = false
                    return nil
                }
                return state.pendingEvents.removeFirst()
            }
        }
        
        private func notify(_ result: Result<Element, Error>) {
            if stateMutex.withLock({ $0.isCancelled }) { return }
            switch result {
            case let .failure(error):
                onError(error)
            case let .success(value):
                onChange(value)
            }
        }
    }
    
    init(
        scheduling: ValueObservationScheduling,
        extent: SharedValueObservationExtent,
        startObservation: @escaping SharedValueObservationStart<Element>)
    {
        self.scheduling = scheduling
        self.extent = extent
        self.startObservation = startObservation
        self.clients = []
    }
    
    /// Starts observing the database.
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
    ///     print("fresh players: \(players)")
    /// }
    /// ```
    ///
    /// The `onError` and `onChange` closures are called on the actor that
    /// starts the observation: they can access the state of this actor.
    ///
    /// The first value is notified immediately, before this method returns,
    /// if the shared observation was created with the
    /// ``ValueObservationScheduling/immediate`` scheduling.
    ///
    /// This method must be called from an actor. Calling it from
    /// a nonisolated context triggers a compiler error:
    ///
    /// ```swift
    /// nonisolated func start() {
    ///     let observation = ValueObservation
    ///         .tracking { ... }
    ///         .shared(in: dbQueue)
    ///     // ❌ Call to actor-isolated instance method
    ///     // 'start(isolation:onError:onChange:)' in a
    ///     // synchronous nonisolated context.
    ///     let cancellable = observation.start(onError: ..., onChange: ...)
    /// }
    ///
    /// nonisolated func start() async {
    ///     let observation = ValueObservation
    ///         .tracking { ... }
    ///         .shared(in: dbQueue)
    ///     // ❌ Actor-isolated instance method
    ///     // 'start(isolation:onError:onChange:)' cannot be
    ///     // called from outside of the actor.
    ///     let cancellable = observation.start(onError: ..., onChange: ...)
    /// }
    /// ```
    ///
    /// To solve those errors, isolate the code in an actor such as
    /// `MainActor`. Code that runs on the main thread can also use
    /// `MainActor.assumeIsolated`. Other code can iterate the asynchronous
    /// sequence returned by ``values(bufferingPolicy:)``:
    ///
    /// ```swift
    /// @MainActor func start() {
    ///     // OK
    ///     let observation = ValueObservation
    ///         .tracking { ... }
    ///         .shared(in: dbQueue)
    ///     let cancellable = observation.start(onError: ..., onChange: ...)
    /// }
    ///
    /// nonisolated func start() async {
    ///     // OK
    ///     let values = ValueObservation
    ///         .tracking { ... }
    ///         .shared(in: dbQueue)
    ///         .values()
    ///     for try await value in values { ... }
    /// }
    /// ```
    ///
    /// - parameter isolation: The actor on which `onError` and `onChange`
    ///   are called. By default, it is the caller's actor.
    /// - parameter onError: The closure to execute when the observation fails.
    /// - parameter onChange: The closure to execute on receipt of a
    ///   fresh value.
    /// - returns: A DatabaseCancellable that can stop the observation.
    public func start(
        isolation: isolated any Actor = #isolation,
        onError: @escaping (Error) -> Void,
        onChange: @escaping (Element) -> Void)
    -> AnyDatabaseCancellable
    {
        let scheduler: ValueObservationScheduler = .isolated(
            immediate: scheduling.isImmediate,
            isolation: isolation)
        
        // Safe because the scheduler calls the closures on the actor.
        nonisolated(unsafe) let onError = onError
        nonisolated(unsafe) let onChange = onChange
        return start(
            scheduler: scheduler,
            needsImmediateInitialResult: scheduling.isImmediate,
            onError: { error in
                onError(error)
            },
            onChange: { value in
                onChange(value)
            })
    }
    
    /// Starts observing the database, and notifies events with
    /// the provided scheduler.
    ///
    /// - parameter needsImmediateInitialResult: Whether the client must
    ///   be able to notify its initial event before this method returns.
    private func start(
        scheduler: some ValueObservationScheduler,
        needsImmediateInitialResult: Bool,
        onError: @escaping @Sendable (Error) -> Void,
        onChange: @escaping @Sendable (Element) -> Void)
    -> AnyDatabaseCancellable
    {
        let client = Client(scheduler: scheduler, onError: onError, onChange: onChange)
        let newSubscription: ValueObservationSubscription? = condition.withLock {
            // An immediate initial value requires the result of the initial
            // fetch. When the upstream observation is being started by
            // another thread, wait for this result. Other clients do not
            // wait: they receive the initial result when it is fetched.
            //
            // The upstream observation is never being started by the
            // current thread, because clients are not notified until the
            // upstream observation has started.
            while needsImmediateInitialResult
                    && currentSubscription != nil
                    && lastResult == nil
            {
                condition.wait()
            }
            
            // State change
            clients.append(client)
            
            if currentSubscription != nil {
                // Notify the last result as the initial event, if any.
                if let lastResult {
                    client.receive(lastResult)
                }
                return nil
            }
            let newSubscription = ValueObservationSubscription()
            currentSubscription = newSubscription
            return newSubscription
        }
        
        // Side effect
        if let newSubscription {
            // Self retains the subscription and its cancellable, so don't have
            // the cancellable retain self or the subscription.
            // Only start the upstream observation synchronously if
            // this client needs an immediate initial result.
            let cancellable = startObservation(
                needsImmediateInitialResult,
                // onError
                { [weak self, weak newSubscription] error in
                    guard let newSubscription else { return }
                    self?.handleError(error, from: newSubscription)
                },
                // onChange
                { [weak self, weak newSubscription] element in
                    guard let newSubscription else { return }
                    self?.handleChange(element, from: newSubscription)
                })
            
            // The upstream observation may have been stopped, and maybe
            // replaced, while it was starting (for example, if the initial
            // fetch fails). In this case, discard its cancellable.
            let discardedCancellable: AnyDatabaseCancellable? = condition.withLock {
                // Wake up clients that wait for the initial result.
                defer { condition.broadcast() }
                guard currentSubscription === newSubscription else {
                    return cancellable
                }
                newSubscription.cancellable = cancellable
                return nil
            }
            discardedCancellable?.cancel()
        }
        
        client.finishStart()
        
        return AnyDatabaseCancellable {
            // Retain shared observation (self) until client cancels
            self.handleCancel(client)
        }
    }
    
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
    ///     print("fresh players: \(players)")
    /// }
    /// ```
    ///
    /// The publisher notifies values on the main dispatch queue.
    ///
    /// When the shared observation was created with the
    /// ``ValueObservationScheduling/immediate`` scheduling, the
    /// first value is notified immediately, on subscription. In this case,
    /// the publisher must be subscribed from the main thread. A fatal
    /// error is raised otherwise.
    public func publisher() -> DatabasePublishers.Value<Element> {
        let scheduler: ValueObservationScheduler = .mainQueue(immediate: scheduling.isImmediate)
        return DatabasePublishers.Value { onError, onChange in
            self.start(
                scheduler: scheduler,
                needsImmediateInitialResult: self.scheduling.isImmediate,
                onError: onError,
                onChange: onChange)
        }
    }
#endif
    
    private func handleError(_ error: Error, from source: ValueObservationSubscription) {
        let (notifiedClients, stoppedCancellable) = condition.withLock {
            guard source === currentSubscription else {
                return ([Client](), AnyDatabaseCancellable?.none)
            }
            
            // State change
            let notifiedClients = clients
            var stoppedCancellable: AnyDatabaseCancellable?
            clients = []
            if extent == .whileObserved {
                stoppedCancellable = stopObservation()
            } else {
                lastResult = .failure(error)
            }
            
            return (notifiedClients, stoppedCancellable)
        }
        
        // Side effects
        stoppedCancellable?.cancel()
        for client in notifiedClients {
            client.receive(.failure(error))
        }
    }
    
    private func handleChange(_ value: Element, from source: ValueObservationSubscription) {
        let notifiedClients = condition.withLock {
            guard source === currentSubscription else {
                return [Client]()
            }
            
            // State change
            lastResult = .success(value)
            return clients
        }
        
        // Side effect
        for client in notifiedClients {
            client.receive(.success(value))
        }
    }
    
    private func handleCancel(_ client: Client) {
        // Prevent the client from being notified, even if a notification
        // is currently in progress.
        client.cancel()
        
        let stoppedCancellable = condition.withLock {
            // State change
            clients.removeFirst(where: { $0 === client })
            if clients.isEmpty && extent == .whileObserved {
                return stopObservation()
            }
            return nil
        }
        
        // Side effect
        stoppedCancellable?.cancel()
    }
    
    /// Stops the current upstream observation, and returns its cancellable,
    /// so that it can be cancelled outside of the lock.
    ///
    /// Must be called with the lock held.
    private func stopObservation() -> AnyDatabaseCancellable? {
        let stoppedCancellable = currentSubscription?.cancellable
        currentSubscription = nil
        lastResult = nil
        return stoppedCancellable
    }
}

extension SharedValueObservation {
    // MARK: - Asynchronous Observation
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
    public func values(bufferingPolicy: AsyncValueObservation<Element>.BufferingPolicy = .unbounded)
    -> AsyncValueObservation<Element>
    {
        AsyncValueObservation(bufferingPolicy: bufferingPolicy) { onError, onChange in
            // The callbacks only feed an AsyncThrowingStream: perform
            // them directly, without any extra thread hop.
            self.start(
                scheduler: .unsafeDirect,
                needsImmediateInitialResult: false,
                onError: onError,
                onChange: onChange)
        }
    }
}
