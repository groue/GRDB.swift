import XCTest
import GRDB

@MainActor class SharedValueObservationTests: GRDBTestCase {
    // Test passes if it compiles.
    // See <https://github.com/groue/GRDB.swift/issues/1541>
    func testInitFromAnyDatabaseReader(reader: any DatabaseReader) {
        _ = ValueObservation
            .trackingConstantRegion { _ in }
            .shared(in: reader)
    }
    
    // Test passes if it compiles.
    // See <https://github.com/groue/GRDB.swift/issues/1541>
    func testInitFromAnyDatabaseWriter(writer: any DatabaseWriter) {
        _ = ValueObservation
            .trackingConstantRegion { _ in }
            .shared(in: writer)
    }
    
    // Test passes if it compiles.
    // See <https://github.com/groue/GRDB.swift/issues/1541>
    func testValuesFromAnyDatabaseWriter(writer: any DatabaseWriter) {
        func observe<T>(
            fetch: @escaping @Sendable (Database) throws -> T
        ) throws -> AsyncValueObservation<T> {
            ValueObservation.tracking(fetch).shared(in: writer).values()
        }
    }
    
    // Test passes if it compiles.
    nonisolated func testNonIsolatedStartFromAnyDatabaseReader(reader: any DatabaseReader) {
        MainActor.assumeIsolated {
            _ = ValueObservation
                .trackingConstantRegion { _ in }
                .shared(in: reader)
                .start(onError: { _ in }, onChange: { })
        }
    }
    
    // Test passes if it compiles.
    nonisolated func testNonIsolatedIterationFromAnyDatabaseReader(reader: any DatabaseReader) async throws {
        let values = ValueObservation
            .trackingConstantRegion { _ in }
            .shared(in: reader)
            .values()
        for try await _ in values { }
    }
    
    func test_immediate_observationLifetime() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        var sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .print(to: log)
            .shared(
                in: dbQueue,
                scheduling: .immediate,
                extent: .observationLifetime)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            do {
                var value: Int?
                let cancellable = sharedObservation!.start(
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { value = $0 })
                
                XCTAssertEqual(value, 0)
                XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 0"])
                
                cancellable.cancel()
                XCTAssertEqual(log.flush(), [])
            }
            
            do {
                var value: Int?
                let cancellable = sharedObservation!.start(
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { value = $0 })
                
                XCTAssertEqual(value, 0)
                XCTAssertEqual(log.flush(), [])
                
                cancellable.cancel()
                XCTAssertEqual(log.flush(), [])
            }
        }
        
        // Deallocate the shared observation
        sharedObservation = nil
        XCTAssertEqual(log.flush(), ["cancel"])
    }
    
    func test_immediate_observationLifetime_reentrancy() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        var sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .print(to: log)
            .shared(
                in: dbQueue,
                scheduling: .immediate,
                extent: .observationLifetime)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            do {
                var value1: Int?
                var value2: Int?
                let cancellable1 = sharedObservation!.start(
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { value in
                        value1 = value
                        _ = sharedObservation!.start(
                            onError: { XCTFail("Unexpected error \($0)") },
                            onChange: { value in
                                value2 = value
                            })
                    })
                
                XCTAssertEqual(value1, 0)
                XCTAssertEqual(value2, 0)
                XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 0"])
                
                cancellable1.cancel()
                XCTAssertEqual(log.flush(), [])
            }
        }
        
        // Deallocate the shared observation
        sharedObservation = nil
        XCTAssertEqual(log.flush(), ["cancel"])
    }
    
#if canImport(Combine)
    func test_immediate_publisher() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let publisher = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(
                in: dbQueue,
                scheduling: .immediate)
            .publisher()
        
        do {
            let recorder = publisher.record()
            try XCTAssertEqual(recorder.next().get(), 0)
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            try XCTAssertEqual(wait(for: recorder.next(), timeout: 1), 1)
        }
        
        do {
            let recorder = publisher.record()
            try XCTAssertEqual(recorder.next().get(), 1)
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            try XCTAssertEqual(wait(for: recorder.next(), timeout: 1), 2)
        }
    }
#endif
    
    func test_immediate_whileObserved() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        var sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .print(to: log)
            .shared(
                in: dbQueue,
                scheduling: .immediate,
                extent: .whileObserved)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            do {
                var value: Int?
                let cancellable = sharedObservation!.start(
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { value = $0 })
                
                XCTAssertEqual(value, 0)
                XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 0"])
                
                cancellable.cancel()
                XCTAssertEqual(log.flush(), ["cancel"])
            }
            
            do {
                var value: Int?
                let cancellable = sharedObservation!.start(
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { value = $0 })
                
                XCTAssertEqual(value, 0)
                XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 0"])
                
                cancellable.cancel()
                XCTAssertEqual(log.flush(), ["cancel"])
            }
        }
        
        // Deallocate the shared observation
        sharedObservation = nil
        XCTAssertEqual(log.flush(), [])
    }
    
    func test_immediate_whileObserved_reentrancy() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        var sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .print(to: log)
            .shared(
                in: dbQueue,
                scheduling: .immediate,
                extent: .whileObserved)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            var value1: Int?
            var value2: Int?
            let cancellable1 = sharedObservation!.start(
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    value1 = value
                    _ = sharedObservation!.start(
                        onError: { XCTFail("Unexpected error \($0)") },
                        onChange: { value in
                            value2 = value
                        })
                })
            
            XCTAssertEqual(value1, 0)
            XCTAssertEqual(value2, 0)
            XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 0"])
            
            cancellable1.cancel()
            XCTAssertEqual(log.flush(), ["cancel"])
        }
        
        // Deallocate the shared observation
        sharedObservation = nil
        XCTAssertEqual(log.flush(), [])
    }
    
    func test_async_observationLifetime() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        var sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .print(to: log)
            .shared(
                in: dbQueue,
                scheduling: .deferred,
                extent: .observationLifetime)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        try withExtendedLifetime(sharedObservation) { sharedObservation in
            // --- Start observation 1
            var values1: [Int] = []
            let exp1 = expectation(description: "")
            exp1.expectedFulfillmentCount = 2
            exp1.assertForOverFulfill = false
            let cancellable1 = sharedObservation!.start(
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values1.append(value)
                    exp1.fulfill()
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp1], timeout: 1)
            XCTAssertEqual(values1, [0, 1])
            XCTAssertEqual(log.flush(), [
                "start", "fetch", "tracked region: player(*)", "value: 0",
                "database did change", "fetch", "value: 1"])
            
            // --- Start observation 2
            var values2: [Int] = []
            let exp2 = expectation(description: "")
            exp2.expectedFulfillmentCount = 2
            exp2.assertForOverFulfill = false
            let cancellable2 = sharedObservation!.start(
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values2.append(value)
                    exp2.fulfill()
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp2], timeout: 1)
            XCTAssertEqual(values1, [0, 1, 2])
            XCTAssertEqual(values2, [1, 2])
            XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 2"])
            
            // --- Stop observation 1
            cancellable1.cancel()
            XCTAssertEqual(log.flush(), [])
            
            // --- Start observation 3
            var values3: [Int] = []
            let exp3 = expectation(description: "")
            exp3.expectedFulfillmentCount = 2
            exp3.assertForOverFulfill = false
            let cancellable3 = sharedObservation!.start(
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values3.append(value)
                    exp3.fulfill()
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp3], timeout: 1)
            XCTAssertEqual(values1, [0, 1, 2])
            XCTAssertEqual(values2, [1, 2, 3])
            XCTAssertEqual(values3, [2, 3])
            XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 3"])
            
            // --- Stop observation 2
            cancellable2.cancel()
            XCTAssertEqual(log.flush(), [])
            
            // --- Stop observation 3
            cancellable3.cancel()
            XCTAssertEqual(log.flush(), [])
        }
        
        // --- Release shared observation
        sharedObservation = nil
        XCTAssertEqual(log.flush(), ["cancel"])
    }
    
    func test_async_observationLifetime_early_release() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        nonisolated(unsafe) var sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .print(to: log)
            .shared(
                in: dbQueue,
                scheduling: .deferred,
                extent: .observationLifetime)
        XCTAssertEqual(log.flush(), [])
        
        // ---
        let exp = expectation(description: "")
        exp.expectedFulfillmentCount = 3
        let cancellable = sharedObservation!.start(
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { value in
                // Early release
                sharedObservation = nil
                
                switch value {
                case 0:
                    XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 0"])
                case 1:
                    XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 1"])
                case 2:
                    XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 2"])
                default:
                    break
                }
                
                exp.fulfill()
                
                try! dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            })
        
        wait(for: [exp], timeout: 1)
        
        cancellable.cancel()
        XCTAssertTrue(log.flush().contains("cancel")) // Ignore eventual notification of value: 3
    }
    
#if canImport(Combine)
    func test_async_publisher() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let publisher = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue) // default async
            .publisher()
        
        do {
            let recorder = publisher.record()
            try XCTAssert(recorder.availableElements.get().isEmpty)
            try XCTAssertEqual(wait(for: recorder.next(), timeout: 1), 0)
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            try XCTAssertEqual(wait(for: recorder.next(), timeout: 1), 1)
        }
        
        do {
            let recorder = publisher.record()
            try XCTAssert(recorder.availableElements.get().isEmpty)
            try XCTAssertEqual(wait(for: recorder.next(), timeout: 1), 1)
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            try XCTAssertEqual(wait(for: recorder.next(), timeout: 1), 2)
        }
    }
#endif
    
    func test_async_whileObserved() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        var sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .print(to: log)
            .shared(
                in: dbQueue,
                scheduling: .deferred,
                extent: .whileObserved)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        try withExtendedLifetime(sharedObservation) { sharedObservation in
            // --- Start observation 1
            var values1: [Int] = []
            let exp1 = expectation(description: "")
            exp1.expectedFulfillmentCount = 2
            exp1.assertForOverFulfill = false
            let cancellable1 = sharedObservation!.start(
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values1.append(value)
                    exp1.fulfill()
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp1], timeout: 1)
            XCTAssertEqual(values1, [0, 1])
            XCTAssertEqual(log.flush(), [
                "start", "fetch", "tracked region: player(*)", "value: 0",
                "database did change", "fetch", "value: 1"])
            
            // --- Start observation 2
            var values2: [Int] = []
            let exp2 = expectation(description: "")
            exp2.expectedFulfillmentCount = 2
            exp2.assertForOverFulfill = false
            let cancellable2 = sharedObservation!.start(
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values2.append(value)
                    exp2.fulfill()
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp2], timeout: 1)
            XCTAssertEqual(values1, [0, 1, 2])
            XCTAssertEqual(values2, [1, 2])
            XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 2"])
            
            // --- Stop observation 1
            cancellable1.cancel()
            XCTAssertEqual(log.flush(), [])
            
            // --- Start observation 3
            var values3: [Int] = []
            let exp3 = expectation(description: "")
            exp3.expectedFulfillmentCount = 2
            exp3.assertForOverFulfill = false
            let cancellable3 = sharedObservation!.start(
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values3.append(value)
                    exp3.fulfill()
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp3], timeout: 1)
            XCTAssertEqual(values1, [0, 1, 2])
            XCTAssertEqual(values2, [1, 2, 3])
            XCTAssertEqual(values3, [2, 3])
            XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 3"])
            
            // --- Stop observation 2
            cancellable2.cancel()
            XCTAssertEqual(log.flush(), [])
            
            // --- Stop observation 3
            cancellable3.cancel()
            XCTAssertEqual(log.flush(), ["cancel"])
        }
        
        // --- Release shared observation
        sharedObservation = nil
        XCTAssertEqual(log.flush(), [])
    }
    
#if canImport(Combine)
    func test_error_recovery_observationLifetime() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        let fetchErrorMutex: Mutex<Error?> = Mutex(nil)
        let publisher = ValueObservation
            .tracking { db -> Int in
                try fetchErrorMutex.withLock { error in
                    if let error { throw error }
                }
                return try Table("player").fetchCount(db)
            }
            .print(to: log)
            .shared(in: dbQueue, extent: .observationLifetime)
            .publisher()
        
        do {
            let recorder1 = publisher.record()
            let recorder2 = publisher.record()
            
            try XCTAssertEqual(wait(for: recorder1.next(), timeout: 1), 0)
            try XCTAssertEqual(wait(for: recorder2.next(), timeout: 1), 0)
            
            fetchErrorMutex.store(TestError())
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            
            if case .finished = try wait(for: recorder1.completion, timeout: 1) { XCTFail("Expected error") }
            if case .finished = try wait(for: recorder2.completion, timeout: 1) { XCTFail("Expected error") }
            XCTAssertEqual(log.flush(), [
                "start", "fetch", "tracked region: player(*)", "value: 0",
                "database did change", "fetch", "failure: TestError()"])
        }
        
        do {
            let recorder = publisher.record()
            if case .finished = try wait(for: recorder.completion, timeout: 1) { XCTFail("Expected error") }
            XCTAssertEqual(log.flush(), [])
        }
        
        do {
            fetchErrorMutex.store(nil)
            let recorder = publisher.record()
            if case .finished = try wait(for: recorder.completion, timeout: 1) { XCTFail("Expected error") }
            XCTAssertEqual(log.flush(), [])
        }
    }
#endif
    
#if canImport(Combine)
    func test_error_recovery_whileObserved() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let log = Log()
        let fetchErrorMutex: Mutex<Error?> = Mutex(nil)
        let publisher = ValueObservation
            .tracking { db -> Int in
                try fetchErrorMutex.withLock { error in
                    if let error { throw error }
                }
                return try Table("player").fetchCount(db)
            }
            .print(to: log)
            .shared(in: dbQueue, extent: .whileObserved)
            .publisher()
        
        do {
            let recorder1 = publisher.record()
            let recorder2 = publisher.record()
            
            try XCTAssertEqual(wait(for: recorder1.next(), timeout: 1), 0)
            try XCTAssertEqual(wait(for: recorder2.next(), timeout: 1), 0)
            
            fetchErrorMutex.store(TestError())
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            
            if case .finished = try wait(for: recorder1.completion, timeout: 1) { XCTFail("Expected error") }
            if case .finished = try wait(for: recorder2.completion, timeout: 1) { XCTFail("Expected error") }
            XCTAssertEqual(log.flush(), [
                "start", "fetch", "tracked region: player(*)", "value: 0",
                "database did change", "fetch", "failure: TestError()"])
        }
        
        do {
            let recorder = publisher.record()
            if case .finished = try wait(for: recorder.completion, timeout: 1) { XCTFail("Expected error") }
            XCTAssertEqual(log.flush(), ["start", "fetch", "failure: TestError()"])
        }
        
        do {
            fetchErrorMutex.store(nil)
            let recorder = publisher.record()
            try XCTAssertEqual(wait(for: recorder.next(), timeout: 1), 1)
            XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 1"])
        }
    }
#endif
    
    func testAsyncAwait_current_actor() async throws {
        let dbQueue = try makeDatabaseQueue()
        try await dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let values = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue)
            .values()
        
        for try await value in values {
            XCTAssertEqual(value, 0)
            break
        }
    }
    
    // Test that a client can be cancelled from another thread while its
    // `onChange` callback is running, and waiting for this cancellation
    // to complete.
    //
    // The cancellation must not wait for the actor that runs the callback,
    // or for the end of the callback. Otherwise, the callback and the
    // cancellation wait for each other, and deadlock.
    func test_cancellation_from_other_thread_during_value_notification() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let sharedObservation = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue, extent: .observationLifetime)
        
        var cancellable: AnyDatabaseCancellable?
        var cancellationDidComplete: Bool?
        let exp = expectation(description: "")
        cancellable = sharedObservation.start(
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { value in
                guard value == 1 else { return }
                cancellationDidComplete = Self.cancelFromOtherThreadAndWait(cancellable)
                exp.fulfill()
            })
        
        try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        wait(for: [exp], timeout: 5)
        XCTAssertEqual(cancellationDidComplete, true)
    }
    
    // Test that a client can be cancelled from another thread while its
    // `onError` callback is running, and waiting for this cancellation
    // to complete.
    //
    // See test_cancellation_from_other_thread_during_value_notification.
    func test_cancellation_from_other_thread_during_error_notification() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let fetchErrorMutex: Mutex<Error?> = Mutex(nil)
        let sharedObservation = ValueObservation
            .tracking { db -> Int in
                try fetchErrorMutex.withLock { error in
                    if let error { throw error }
                }
                return try Table("player").fetchCount(db)
            }
            .shared(in: dbQueue, extent: .observationLifetime)
        
        var cancellable: AnyDatabaseCancellable?
        var cancellationDidComplete: Bool?
        let initialValueExp = expectation(description: "initial value")
        let errorExp = expectation(description: "error")
        cancellable = sharedObservation.start(
            onError: { _ in
                cancellationDidComplete = Self.cancelFromOtherThreadAndWait(cancellable)
                errorExp.fulfill()
            },
            onChange: { _ in
                initialValueExp.fulfill()
            })
        wait(for: [initialValueExp], timeout: 5)
        
        fetchErrorMutex.store(TestError())
        try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        wait(for: [errorExp], timeout: 5)
        XCTAssertEqual(cancellationDidComplete, true)
    }
    
    // Regression test: a client cancelled from another thread is not
    // notified of a value that is being notified to other clients.
    func test_no_value_notification_after_cancellation_from_other_thread() async throws {
        let dbQueue = try makeDatabaseQueue()
        try await dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let sharedObservation = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue, extent: .observationLifetime)
        
        // Client 1 is notified on this actor, which is not the main actor,
        // so that the test can block the actor and cancel client 1.
        let notificationActor = NotificationActor()
        let initialValueExp = expectation(description: "initial value")
        let cancellable1 = await notificationActor.start(
            sharedObservation,
            onError: { _, error in XCTFail("Unexpected error \(error)") },
            onChange: { actor, value in
                actor.values.append(value)
                if value == 0 {
                    initialValueExp.fulfill()
                }
            })
        await fulfillment(of: [initialValueExp], timeout: 5)
        
        // Client 2 is notified after client 1.
        var values2 = sharedObservation.values().makeAsyncIterator()
        let initialValue2 = try await values2.next()
        XCTAssertEqual(initialValue2, 0)
        
        // Block the actor, so that client 1 can not be notified.
        let unblockSemaphore = DispatchSemaphore(value: 0)
        let didBlockExp = expectation(description: "did block")
        Task { await notificationActor.block(until: unblockSemaphore, didBlock: didBlockExp) }
        await fulfillment(of: [didBlockExp], timeout: 5)
        
        // When client 2 is notified, the fresh value is being notified
        // to client 1.
        try await dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        let value2 = try await values2.next()
        XCTAssertEqual(value2, 1)
        
        cancellable1.cancel()
        unblockSemaphore.signal()
        await notificationActor.waitForPendingNotifications()
        
        let values1 = await notificationActor.values
        XCTAssertEqual(values1, [0])
    }
    
    // Regression test: a client cancelled from another thread is not
    // notified of an error that is being notified to other clients.
    func test_no_error_notification_after_cancellation_from_other_thread() async throws {
        let dbQueue = try makeDatabaseQueue()
        try await dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let fetchErrorMutex: Mutex<Error?> = Mutex(nil)
        let sharedObservation = ValueObservation
            .tracking { db -> Int in
                try fetchErrorMutex.withLock { error in
                    if let error { throw error }
                }
                return try Table("player").fetchCount(db)
            }
            .shared(in: dbQueue, extent: .observationLifetime)
        
        // Client 1 is notified on this actor, which is not the main actor,
        // so that the test can block the actor and cancel client 1.
        let notificationActor = NotificationActor()
        let initialValueExp = expectation(description: "initial value")
        let cancellable1 = await notificationActor.start(
            sharedObservation,
            onError: { actor, error in
                actor.errors.append(error)
            },
            onChange: { _, _ in
                initialValueExp.fulfill()
            })
        await fulfillment(of: [initialValueExp], timeout: 5)
        
        // Client 2 is notified after client 1.
        var values2 = sharedObservation.values().makeAsyncIterator()
        let initialValue2 = try await values2.next()
        XCTAssertEqual(initialValue2, 0)
        
        // Block the actor, so that client 1 can not be notified.
        let unblockSemaphore = DispatchSemaphore(value: 0)
        let didBlockExp = expectation(description: "did block")
        Task { await notificationActor.block(until: unblockSemaphore, didBlock: didBlockExp) }
        await fulfillment(of: [didBlockExp], timeout: 5)
        
        // When client 2 is notified, the error is being notified
        // to client 1.
        fetchErrorMutex.store(TestError())
        try await dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        do {
            _ = try await values2.next()
            XCTFail("Expected error")
        } catch is TestError { }
        
        cancellable1.cancel()
        unblockSemaphore.signal()
        await notificationActor.waitForPendingNotifications()
        
        let errors1 = await notificationActor.errors
        XCTAssertTrue(errors1.isEmpty)
    }
    
    // Regression test: a client cancelled before the last value is
    // notified as its initial value is not notified.
    func test_no_initial_value_notification_after_cancellation() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let sharedObservation = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue, extent: .observationLifetime)
        
        let initialValueExp = expectation(description: "initial value")
        let cancellable1 = sharedObservation.start(
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { _ in initialValueExp.fulfill() })
        wait(for: [initialValueExp], timeout: 5)
        
        // The last value is scheduled as the initial value of client 2,
        // and can not be notified before client 2 is cancelled, because
        // the main actor is busy.
        var values2: [Int] = []
        let cancellable2 = sharedObservation.start(
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { value in
                values2.append(value)
            })
        cancellable2.cancel()
        
        // Client 3 is notified of its initial value after client 2 would
        // have been: when client 3 is notified, the initial value of
        // client 2 has been discarded.
        let flushExp = expectation(description: "flush")
        let cancellable3 = sharedObservation.start(
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { _ in flushExp.fulfill() })
        wait(for: [flushExp], timeout: 5)
        
        XCTAssertEqual(values2, [])
        withExtendedLifetime((cancellable1, cancellable3)) { }
    }
    
    // Regression test: a shared observation that is restarted while the
    // failed upstream observation is starting keeps on observing
    // the database.
    func test_restart_during_failed_start_whileObserved() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        // The first fetch fails
        let fetchCountMutex = Mutex(0)
        let sharedObservation = ValueObservation
            .tracking { db -> Int in
                if fetchCountMutex.increment() == 1 {
                    throw TestError()
                }
                return try Table("player").fetchCount(db)
            }
            .shared(
                in: dbQueue,
                scheduling: .immediate,
                extent: .whileObserved)
        
        var cancellable2: AnyDatabaseCancellable?
        var values2: [Int] = []
        let value2Exp = expectation(description: "value")
        let cancellable1 = sharedObservation.start(
            onError: { _ in
                // Restart the shared observation from the immediate
                // error notification, before the failed upstream
                // observation has returned its cancellable.
                cancellable2 = sharedObservation.start(
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { value in
                        values2.append(value)
                        if value == 1 {
                            value2Exp.fulfill()
                        }
                    })
            },
            onChange: { _ in XCTFail("Unexpected value") })
        XCTAssertEqual(values2, [0])
        
        try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        wait(for: [value2Exp], timeout: 5)
        XCTAssertEqual(values2, [0, 1])
        withExtendedLifetime(cancellable1) { }
        withExtendedLifetime(cancellable2) { }
    }
    
    /// Cancels `cancellable` from another thread, and returns whether the
    /// cancellation completed before a timeout.
    ///
    /// Waiting for the other thread models a notification callback that
    /// waits for a resource held by a thread that is cancelling the client.
    /// A timeout reveals a deadlock, without hanging the test suite.
    private static func cancelFromOtherThreadAndWait(_ cancellable: AnyDatabaseCancellable?) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            cancellable?.cancel()
            semaphore.signal()
        }
        return semaphore.wait(timeout: .now() + 1) == .success
    }
}

private class Log: TextOutputStream {
    var strings: [String] = []
    let lock = NSLock()
    
    func write(_ string: String) {
        lock.lock()
        strings.append(string)
        lock.unlock()
    }
    
    @discardableResult
    func flush() -> [String] {
        lock.lock()
        let result = strings
        strings = []
        lock.unlock()
        return result
    }
}

private struct TestError: Error { }

/// An actor that starts shared observations, and notifies their values.
private actor NotificationActor {
    var values: [Int] = []
    var errors: [Error] = []
    
    func start<Element>(
        _ observation: SharedValueObservation<Element>,
        onError: @escaping @Sendable (_ actor: isolated NotificationActor, _ error: Error) -> Void,
        onChange: @escaping @Sendable (_ actor: isolated NotificationActor, _ value: Element) -> Void)
    -> AnyDatabaseCancellable
    {
        observation.start(
            onError: { error in onError(self, error) },
            onChange: { value in onChange(self, value) })
    }
    
    /// Blocks the actor until the semaphore is signaled.
    func block(until semaphore: DispatchSemaphore, didBlock: XCTestExpectation) {
        didBlock.fulfill()
        _ = semaphore.wait(timeout: .now() + 5)
    }
    
    /// Returns after the notifications that were scheduled before this
    /// method was called have been processed.
    func waitForPendingNotifications() { }
}
