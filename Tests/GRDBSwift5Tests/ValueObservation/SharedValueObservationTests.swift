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
            .shared(in: dbQueue, extent: .observationLifetime)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            do {
                var value: Int?
                let cancellable = sharedObservation!.start(
                    scheduling: .immediate,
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
                    scheduling: .immediate,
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
            .shared(in: dbQueue, extent: .observationLifetime)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            do {
                var value1: Int?
                var value2: Int?
                let cancellable1 = sharedObservation!.start(
                    scheduling: .immediate,
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { value in
                        value1 = value
                        _ = sharedObservation!.start(
                            scheduling: .immediate,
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
            .shared(in: dbQueue)
            .publisher(scheduling: .immediate)
        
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
            .shared(in: dbQueue, extent: .whileObserved)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            do {
                var value: Int?
                let cancellable = sharedObservation!.start(
                    scheduling: .immediate,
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
                    scheduling: .immediate,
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
            .shared(in: dbQueue, extent: .whileObserved)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        withExtendedLifetime(sharedObservation) { sharedObservation in
            var value1: Int?
            var value2: Int?
            let cancellable1 = sharedObservation!.start(
                scheduling: .immediate,
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    value1 = value
                    _ = sharedObservation!.start(
                        scheduling: .immediate,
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
    
    func test_deferred_observationLifetime() throws {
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
            .shared(in: dbQueue, extent: .observationLifetime)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        try withExtendedLifetime(sharedObservation) { sharedObservation in
            // --- Start observation 1
            var values1: [Int] = []
            let exp1 = expectation(description: "")
            exp1.expectedFulfillmentCount = 2
            exp1.assertForOverFulfill = false
            let cancellable1 = sharedObservation!.start(
                scheduling: .deferred,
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
            exp2.assertForOverFulfill = false
            let cancellable2 = sharedObservation!.start(
                scheduling: .deferred,
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values2.append(value)
                    if value == 2 {
                        exp2.fulfill()
                    }
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp2], timeout: 1)
            XCTAssertEqual(values1.max(), 2)
            XCTAssertEqual(values2.max(), 2)
            XCTAssertEqual(values1.sorted(), values1)
            XCTAssertEqual(values2.sorted(), values2)
            XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 2"])
            
            // --- Stop observation 1
            cancellable1.cancel()
            XCTAssertEqual(log.flush(), [])
            
            // --- Start observation 3
            var values3: [Int] = []
            let exp3 = expectation(description: "")
            exp3.assertForOverFulfill = false
            let cancellable3 = sharedObservation!.start(
                scheduling: .deferred,
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values3.append(value)
                    if value == 3 {
                        exp3.fulfill()
                    }
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp3], timeout: 1)
            XCTAssertEqual(values1.max(), 2)
            XCTAssertEqual(values2.max(), 3)
            XCTAssertEqual(values3.max(), 3)
            XCTAssertEqual(values1.sorted(), values1)
            XCTAssertEqual(values2.sorted(), values2)
            XCTAssertEqual(values3.sorted(), values3)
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
    
    func test_deferred_then_immediate() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue)
        
        var values1: [Int] = []
        let exp1 = expectation(description: "")
        let cancellable1 = sharedObservation?.start(
            scheduling: .deferred,
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { value in
                values1.append(value)
                if value == 1 {
                    exp1.fulfill()
                }
            })
        
        try dbQueue.write { db in
            try db.execute(sql: "INSERT INTO player DEFAULT VALUES")
        }
        
        var values2: [Int] = []
        let exp2 = expectation(description: "")
        let cancellable2 = sharedObservation?.start(
            scheduling: .immediate,
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { value in
                values2.append(value)
                if value == 1 {
                    exp2.fulfill()
                }
            })
        XCTAssertFalse(values2.isEmpty)
        
        withExtendedLifetime(cancellable1) {
            wait(for: [exp1], timeout: 1)
            XCTAssertEqual(values1.sorted(), values1)
        }
        
        withExtendedLifetime(cancellable2) {
            wait(for: [exp2], timeout: 1)
            XCTAssertEqual(values2.sorted(), values2)
        }
    }
    
    func test_deferred_then_immediate_then_change() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let sharedObservation = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue)
        
        // A deferred client starts...
        let exp = expectation(description: "")
        let cancellable1 = sharedObservation.start(
            scheduling: .deferred,
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { value in
                if value == 1 {
                    exp.fulfill()
                }
            })
        
        // ...and an immediate client starts before the deferred initial
        // value is fetched.
        let cancellable2 = sharedObservation.start(
            scheduling: .immediate,
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { _ in })
        
        // The deferred client must be notified of this change.
        try dbQueue.write { db in
            try db.execute(sql: "INSERT INTO player DEFAULT VALUES")
        }
        
        withExtendedLifetime((cancellable1, cancellable2)) {
            wait(for: [exp], timeout: 5)
        }
    }
    
    func test_immediate_then_deferred() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let sharedObservation: SharedValueObservation<Int>? = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue)
        
        var value1: Int?
        _ = sharedObservation?.start(
            scheduling: .immediate,
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: { value1 = $0 })
        XCTAssertEqual(value1, 0)

        var value2: Int?
        let exp2 = expectation(description: "")
        let cancellable2 = sharedObservation?.start(
            scheduling: .deferred,
            onError: { XCTFail("Unexpected error \($0)") },
            onChange: {
                value2 = $0
                exp2.fulfill()
            })
        
        withExtendedLifetime(cancellable2) {
            wait(for: [exp2], timeout: 5)
            XCTAssertEqual(value2, 0)
        }
    }

//    func test_deferred_observationLifetime_early_release() throws {
//        let dbQueue = try makeDatabaseQueue()
//        try dbQueue.write { db in
//            try db.create(table: "player") { t in
//                t.autoIncrementedPrimaryKey("id")
//            }
//        }
//        
//        let log = Log()
//        nonisolated(unsafe) var sharedObservation: SharedValueObservation<Int>? = ValueObservation
//            .tracking(Table("player").fetchCount)
//            .print(to: log)
//            .shared(in: dbQueue, extent: .observationLifetime)
//        XCTAssertEqual(log.flush(), [])
//        
//        // ---
//        let exp = expectation(description: "")
//        exp.expectedFulfillmentCount = 3
//        let cancellable = sharedObservation!.start(
//            scheduling: .deferred,
//            onError: { XCTFail("Unexpected error \($0)") },
//            onChange: { value in
//                // Early release
//                sharedObservation = nil
//                
//                switch value {
//                case 0:
//                    XCTAssertEqual(log.flush(), ["start", "fetch", "tracked region: player(*)", "value: 0"])
//                case 1:
//                    XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 1"])
//                case 2:
//                    XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 2"])
//                default:
//                    print("NOOO")
//                    break
//                }
//                
//                exp.fulfill()
//                
//                try! dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
//            })
//        
//        wait(for: [exp], timeout: 1)
//        
//        cancellable.cancel()
//        XCTAssertTrue(log.flush().contains("cancel")) // Ignore eventual notification of value: 3
//    }
    
#if canImport(Combine)
    func test_mainActor_publisher() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let publisher = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(in: dbQueue)
            .publisher(scheduling: .mainActor)
        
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
    
    func test_deferred_whileObserved() throws {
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
            .shared(in: dbQueue, extent: .whileObserved)
        XCTAssertEqual(log.flush(), [])
        
        // We want to control when the shared observation is deallocated
        try withExtendedLifetime(sharedObservation) { sharedObservation in
            // --- Start observation 1
            var values1: [Int] = []
            let exp1 = expectation(description: "")
            exp1.expectedFulfillmentCount = 2
            exp1.assertForOverFulfill = false
            let cancellable1 = sharedObservation!.start(
                scheduling: .deferred,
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
            exp2.assertForOverFulfill = false
            let cancellable2 = sharedObservation!.start(
                scheduling: .deferred,
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values2.append(value)
                    if value == 2 {
                        exp2.fulfill()
                    }
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp2], timeout: 1)
            XCTAssertEqual(values1.max(), 2)
            XCTAssertEqual(values2.max(), 2)
            XCTAssertEqual(values1.sorted(), values1)
            XCTAssertEqual(values2.sorted(), values2)
            XCTAssertEqual(log.flush(), ["database did change", "fetch", "value: 2"])
            
            // --- Stop observation 1
            cancellable1.cancel()
            XCTAssertEqual(log.flush(), [])
            
            // --- Start observation 3
            var values3: [Int] = []
            let exp3 = expectation(description: "")
            exp3.assertForOverFulfill = false
            let cancellable3 = sharedObservation!.start(
                scheduling: .deferred,
                onError: { XCTFail("Unexpected error \($0)") },
                onChange: { value in
                    values3.append(value)
                    if value == 3 {
                        exp3.fulfill()
                    }
                })
            
            try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES")}
            wait(for: [exp3], timeout: 1)
            XCTAssertEqual(values1.max(), 2)
            XCTAssertEqual(values2.max(), 3)
            XCTAssertEqual(values3.max(), 3)
            XCTAssertEqual(values1.sorted(), values1)
            XCTAssertEqual(values2.sorted(), values2)
            XCTAssertEqual(values3.sorted(), values3)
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
    
    func test_immediate_initial_error_observationLifetime() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        let fetchErrorMutex: Mutex<Error?> = Mutex(TestError())
        let sharedObservation = ValueObservation
            .tracking { db -> Int in
                try fetchErrorMutex.withLock { error in
                    if let error { throw error }
                }
                return try Table("player").fetchCount(db)
            }
            .shared(in: dbQueue, extent: .observationLifetime)
        
        // The initial fetch fails
        do {
            var error: Error?
            let cancellable = sharedObservation.start(
                scheduling: .immediate,
                onError: { error = $0 },
                onChange: { XCTFail("Unexpected value \($0)") })
            
            XCTAssertTrue(error is TestError)
            cancellable.cancel()
        }
        
        // The observationLifetime extent does not recover from errors
        do {
            fetchErrorMutex.withLock { $0 = nil }
            var error: Error?
            let cancellable = sharedObservation.start(
                scheduling: .immediate,
                onError: { error = $0 },
                onChange: { XCTFail("Unexpected value \($0)") })
            
            XCTAssertTrue(error is TestError)
            cancellable.cancel()
        }
    }
    
    // TODO: this is a real deadlock that can happen on observation failure. Fix eventually.
    func test_immediate_start_during_deferred_error_notification_from_writer_queue() async throws {
        actor ImmediateStarter {
            var cancellable: AnyDatabaseCancellable?
            
            func start(_ sharedObservation: SharedValueObservation<Int>) {
                cancellable = sharedObservation.start(
                    scheduling: .immediate,
                    onError: { _ in },
                    onChange: { _ in })
            }
        }
        
        let dbQueue = try makeDatabaseQueue()
        
        // The first fetch fails, on the writer queue.
        let fetchCountMutex = Mutex(0)
        
        // Steer the timing: the error notification of the deferred
        // subscription waits until the immediate subscription starts.
        let startCountMutex = Mutex(0)
        let deferredDidFail = DispatchSemaphore(value: 0)
        let immediateWillStart = DispatchSemaphore(value: 0)
        
        let sharedObservation = ValueObservation
            .tracking { _ -> Int in
                let fetchCount = fetchCountMutex.withLock { count in
                    count += 1
                    return count
                }
                if fetchCount == 1 { throw TestError() }
                return 0
            }
            .handleEvents(
                willStart: {
                    let startCount = startCountMutex.withLock { count in
                        count += 1
                        return count
                    }
                    if startCount == 2 { immediateWillStart.signal() }
                },
                didFail: { _ in
                    deferredDidFail.signal()
                    _ = immediateWillStart.wait(timeout: .now() + 1)
                })
            .shared(in: dbQueue)
        
        // Deferred subscription, whose initial fetch fails
        let deferredCancellable = sharedObservation.start(
            scheduling: .deferred,
            onError: { _ in },
            onChange: { _ in })
        XCTAssertEqual(deferredDidFail.wait(timeout: .now() + 1), .success)
        
        // Immediate subscription, from an actor that is not blocked
        // by this test.
        let immediateDidStart = expectation(description: "immediate start")
        let starter = ImmediateStarter()
        Task {
            await starter.start(sharedObservation)
            immediateDidStart.fulfill()
        }
        
        await fulfillment(of: [immediateDidStart], timeout: 2)
        withExtendedLifetime(deferredCancellable) { }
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
            .publisher(scheduling: .mainActor)
        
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
            .publisher(scheduling: .mainActor)
        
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
    
    func test_values() async throws {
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
        
        var expectedValue = 0
        for try await value in values {
            XCTAssertEqual(value, expectedValue)
            expectedValue += 1
            if expectedValue > 3 {
                break
            }
            try await dbQueue.write { db in
                try db.execute(sql: "INSERT INTO player DEFAULT VALUES")
            }
        }
    }
    
    // Regression test: a client can be cancelled from another thread while
    // the shared observation is notifying a fresh value.
    //
    // Notifying clients and cancelling clients must not happen under the
    // same lock. Otherwise, a notification that waits for a resource held by
    // the cancelling thread deadlocks. This happens in practice when a client
    // feeds an AsyncThrowingStream: `yield` waits for the consumer task's
    // status record lock, while `swift_task_cancel` holds that lock and runs
    // the stream's `onTermination` handler, which cancels the client.
    func test_cancellation_from_other_thread_during_value_notification() async throws {
        let dbQueue = try makeDatabaseQueue()
        try await dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }
        
        actor MyActor {
            func start(
                observing sharedObservation: SharedValueObservation<Int>,
                onChange: @escaping (Int) -> Void,
            ) -> AnyDatabaseCancellable {
                sharedObservation.start(
                    scheduling: .deferred,
                    onError: { XCTFail("Unexpected error \($0)") },
                    onChange: { onChange($0) })
            }
        }
        
        let sharedObservation = ValueObservation
            .tracking(Table("player").fetchCount)
            .shared(
                in: dbQueue,
                extent: .observationLifetime)

        let cancellableMutex: Mutex<AnyDatabaseCancellable?> = Mutex(nil)
        let cancellationDidCompleteMutex: Mutex<Bool?> = Mutex(nil)
        let exp = expectation(description: "")
        let actor = MyActor()
        let cancellable = await actor.start(observing: sharedObservation) { value in
            guard value == 1 else { return }
            cancellationDidCompleteMutex.store(Self.cancelFromOtherThreadAndWait(cancellableMutex.load()))
            exp.fulfill()
        }
        cancellableMutex.store(cancellable)

        try await dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        await fulfillment(of: [exp], timeout: 5)
        XCTAssertEqual(cancellationDidCompleteMutex.load(), true)
    }

    // Regression test: a client can be cancelled from another thread while
    // the shared observation is notifying an error.
    //
    // See test_cancellation_from_other_thread_during_value_notification.
    func test_cancellation_from_other_thread_during_error_notification() async throws {
        let dbQueue = try makeDatabaseQueue()
        try await dbQueue.write { db in
            try db.create(table: "player") { t in
                t.autoIncrementedPrimaryKey("id")
            }
        }

        actor MyActor {
            func start(
                observing sharedObservation: SharedValueObservation<Int>,
                onError: @escaping (Error) -> Void,
                onChange: @escaping (Int) -> Void,
            ) -> AnyDatabaseCancellable {
                sharedObservation.start(
                    scheduling: .deferred,
                    onError: { onError($0) },
                    onChange: { onChange($0) })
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
            .shared(in: dbQueue,extent: .observationLifetime)

        let cancellableMutex: Mutex<AnyDatabaseCancellable?> = Mutex(nil)
        let cancellationDidCompleteMutex: Mutex<Bool?> = Mutex(nil)
        let initialValueExp = expectation(description: "initial value")
        let errorExp = expectation(description: "error")
        let actor = MyActor()
        let cancellable = await actor.start(
            observing: sharedObservation,
            onError: { _ in
                cancellationDidCompleteMutex.store(Self.cancelFromOtherThreadAndWait(cancellableMutex.load()))
                errorExp.fulfill()
            },
            onChange: { _ in
                initialValueExp.fulfill()
            })
        cancellableMutex.store(cancellable)
        await fulfillment(of: [initialValueExp], timeout: 5)
        
        fetchErrorMutex.store(TestError())
        try await dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        await fulfillment(of: [errorExp], timeout: 5)
        XCTAssertEqual(cancellationDidCompleteMutex.load(), true)
    }

//    // Regression test: a client cancelled from another thread is not
//    // notified of a value that is being notified to other clients.
//    func test_no_value_notification_after_cancellation_from_other_thread() throws {
//        let dbQueue = try makeDatabaseQueue()
//        try dbQueue.write { db in
//            try db.create(table: "player") { t in
//                t.autoIncrementedPrimaryKey("id")
//            }
//        }
//        
//        let queue = DispatchQueue(label: "SharedValueObservationTests")
//        let sharedObservation = ValueObservation
//            .tracking(Table("player").fetchCount)
//            .shared(
//                in: dbQueue,
//                scheduling: .async(onQueue: queue),
//                extent: .observationLifetime)
//        
//        let initialValuesExp = expectation(description: "initial values")
//        initialValuesExp.expectedFulfillmentCount = 2
//        let notificationDidStartSemaphore = DispatchSemaphore(value: 0)
//        let cancellationDidCompleteSemaphore = DispatchSemaphore(value: 0)
//        
//        // Client 1 blocks the notification of the second value until
//        // client 2 is cancelled.
//        let cancellable1 = sharedObservation.start(
//            onError: { XCTFail("Unexpected error \($0)") },
//            onChange: { value in
//                if value == 0 {
//                    initialValuesExp.fulfill()
//                } else {
//                    notificationDidStartSemaphore.signal()
//                    _ = cancellationDidCompleteSemaphore.wait(timeout: .now() + 5)
//                }
//            })
//        
//        var values2: [Int] = []
//        let cancellable2 = sharedObservation.start(
//            onError: { XCTFail("Unexpected error \($0)") },
//            onChange: { value in
//                values2.append(value)
//                if value == 0 {
//                    initialValuesExp.fulfill()
//                }
//            })
//        wait(for: [initialValuesExp], timeout: 5)
//        
//        try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
//        XCTAssertEqual(notificationDidStartSemaphore.wait(timeout: .now() + 5), .success)
//        cancellable2.cancel()
//        cancellationDidCompleteSemaphore.signal()
//        queue.sync { }
//        
//        XCTAssertEqual(values2, [0])
//        withExtendedLifetime(cancellable1) { }
//    }
    
//    // Regression test: a client cancelled from another thread is not
//    // notified of an error that is being notified to other clients.
//    func test_no_error_notification_after_cancellation_from_other_thread() throws {
//        let dbQueue = try makeDatabaseQueue()
//        try dbQueue.write { db in
//            try db.create(table: "player") { t in
//                t.autoIncrementedPrimaryKey("id")
//            }
//        }
//        
//        let fetchErrorMutex: Mutex<Error?> = Mutex(nil)
//        let queue = DispatchQueue(label: "SharedValueObservationTests")
//        let sharedObservation = ValueObservation
//            .tracking { db -> Int in
//                try fetchErrorMutex.withLock { error in
//                    if let error { throw error }
//                }
//                return try Table("player").fetchCount(db)
//            }
//            .shared(
//                in: dbQueue,
//                scheduling: .async(onQueue: queue),
//                extent: .observationLifetime)
//        
//        let initialValuesExp = expectation(description: "initial values")
//        initialValuesExp.expectedFulfillmentCount = 2
//        let notificationDidStartSemaphore = DispatchSemaphore(value: 0)
//        let cancellationDidCompleteSemaphore = DispatchSemaphore(value: 0)
//        
//        // Client 1 blocks the notification of the error until
//        // client 2 is cancelled.
//        let cancellable1 = sharedObservation.start(
//            onError: { _ in
//                notificationDidStartSemaphore.signal()
//                _ = cancellationDidCompleteSemaphore.wait(timeout: .now() + 5)
//            },
//            onChange: { _ in
//                initialValuesExp.fulfill()
//            })
//        
//        var error2: Error?
//        let cancellable2 = sharedObservation.start(
//            onError: { error in
//                error2 = error
//            },
//            onChange: { _ in
//                initialValuesExp.fulfill()
//            })
//        wait(for: [initialValuesExp], timeout: 5)
//        
//        fetchErrorMutex.store(TestError())
//        try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
//        XCTAssertEqual(notificationDidStartSemaphore.wait(timeout: .now() + 5), .success)
//        cancellable2.cancel()
//        cancellationDidCompleteSemaphore.signal()
//        queue.sync { }
//        
//        XCTAssertNil(error2)
//        withExtendedLifetime(cancellable1) { }
//    }
    
//    // Regression test: a client cancelled before the last value is
//    // notified as its initial value is not notified.
//    func test_no_initial_value_notification_after_cancellation() throws {
//        let dbQueue = try makeDatabaseQueue()
//        try dbQueue.write { db in
//            try db.create(table: "player") { t in
//                t.autoIncrementedPrimaryKey("id")
//            }
//        }
//        
//        let queue = DispatchQueue(label: "SharedValueObservationTests")
//        let sharedObservation = ValueObservation
//            .tracking(Table("player").fetchCount)
//            .shared(
//                in: dbQueue,
//                scheduling: .async(onQueue: queue),
//                extent: .observationLifetime)
//        
//        let initialValueExp = expectation(description: "initial value")
//        let cancellable1 = sharedObservation.start(
//            onError: { XCTFail("Unexpected error \($0)") },
//            onChange: { _ in initialValueExp.fulfill() })
//        wait(for: [initialValueExp], timeout: 5)
//        
//        // Block the queue until client 2 is cancelled.
//        let cancellationDidCompleteSemaphore = DispatchSemaphore(value: 0)
//        queue.async {
//            _ = cancellationDidCompleteSemaphore.wait(timeout: .now() + 5)
//        }
//        
//        var values2: [Int] = []
//        let cancellable2 = sharedObservation.start(
//            onError: { XCTFail("Unexpected error \($0)") },
//            onChange: { value in
//                values2.append(value)
//            })
//        cancellable2.cancel()
//        cancellationDidCompleteSemaphore.signal()
//        queue.sync { }
//        
//        XCTAssertEqual(values2, [])
//        withExtendedLifetime(cancellable1) { }
//    }
    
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
            .shared(in: dbQueue, extent: .whileObserved)
        
        let cancellable2Mutex: Mutex<AnyDatabaseCancellable?> = Mutex(nil)
        var values2: [Int] = []
        let value2Exp = expectation(description: "value")
        let cancellable1 = sharedObservation.start(
            scheduling: .immediate,
            onError: { _ in
                // Restart the shared observation from the immediate
                // error notification, before the failed upstream
                // observation has returned its cancellable.
                let cancellable2 = sharedObservation.start(
                    scheduling: .immediate,
                    onError: {
                        XCTFail("Unexpected error \($0)")
                    },
                    onChange: { value in
                        values2.append(value)
                        if value == 1 {
                            value2Exp.fulfill()
                        }
                    })
                cancellable2Mutex.store(cancellable2)
            },
            onChange: { _ in XCTFail("Unexpected value") })
        XCTAssertEqual(values2, [0])
        
        try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
        wait(for: [value2Exp], timeout: 5)
        XCTAssertEqual(values2, [0, 1])
        withExtendedLifetime(cancellable1) { }
        withExtendedLifetime(cancellable2Mutex) { }
    }
    
//    // Regression test: the last value, notified as the initial value of a
//    // new client, is not notified after a fresher value.
//    func test_initial_value_is_not_notified_after_fresher_value() throws {
//        let dbQueue = try makeDatabaseQueue()
//        try dbQueue.write { db in
//            try db.create(table: "player") { t in
//                t.autoIncrementedPrimaryKey("id")
//            }
//        }
//        
//        let scheduler = ManualScheduler()
//        let sharedObservation = ValueObservation
//            .tracking(Table("player").fetchCount)
//            .shared(
//                in: dbQueue,
//                scheduling: scheduler,
//                extent: .observationLifetime)
//        
//        // Client 1 makes 0 the last value.
//        var values1: [Int] = []
//        let cancellable1 = sharedObservation.start(
//            onError: { XCTFail("Unexpected error \($0)") },
//            onChange: { value in values1.append(value) })
//        XCTAssertTrue(scheduler.waitForScheduledActions(count: 1))
//        scheduler.runScheduledActions()
//        XCTAssertEqual(values1, [0])
//        
//        // The fresh value 1 is scheduled, but not notified yet.
//        try dbQueue.write { try $0.execute(sql: "INSERT INTO player DEFAULT VALUES") }
//        XCTAssertTrue(scheduler.waitForScheduledActions(count: 1))
//        
//        // Client 2 starts. The last value 0 is scheduled as its initial
//        // value, after the fresh value 1.
//        var values2: [Int] = []
//        let cancellable2 = sharedObservation.start(
//            onError: { XCTFail("Unexpected error \($0)") },
//            onChange: { value in values2.append(value) })
//        XCTAssertTrue(scheduler.waitForScheduledActions(count: 2))
//        scheduler.runScheduledActions()
//        
//        XCTAssertEqual(values1, [0, 1])
//        XCTAssertEqual(values2, [1])
//        withExtendedLifetime((cancellable1, cancellable2)) { }
//    }
    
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

///// A scheduler that runs scheduled actions on demand.
//private final class ManualScheduler: ValueObservationScheduler, @unchecked Sendable {
//    private let condition = NSCondition()
//    private var actions: [@Sendable () -> Void] = [] // protected by condition
//    
//    func immediateInitialValue() -> Bool { false }
//    
//    func schedule(_ action: @escaping @Sendable () -> Void) {
//        condition.lock()
//        actions.append(action)
//        condition.broadcast()
//        condition.unlock()
//    }
//    
//    /// Waits until `count` actions are scheduled, and returns whether
//    /// they were scheduled before a timeout.
//    func waitForScheduledActions(count: Int) -> Bool {
//        let deadline = Date(timeIntervalSinceNow: 5)
//        condition.lock()
//        defer { condition.unlock() }
//        while actions.count < count {
//            if !condition.wait(until: deadline) { return false }
//        }
//        return true
//    }
//    
//    /// Runs scheduled actions, in order.
//    func runScheduledActions() {
//        condition.lock()
//        let actions = self.actions
//        self.actions = []
//        condition.unlock()
//        for action in actions {
//            action()
//        }
//    }
//}
