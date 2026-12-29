#if canImport(Combine)
import Combine
import GRDB
import XCTest

private struct Player: Codable, FetchableRecord, PersistableRecord {
    var id: Int64
    var name: String
    var score: Int?
    
    static func createTable(_ db: Database) throws {
        try db.create(table: "player") { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("name", .text).notNull()
            t.column("score", .integer)
        }
    }
}

private struct IdentifierRecordingPublisher: Publisher {
    typealias Output = Int
    typealias Failure = Never

    let receiveIdentifier: (CombineIdentifier) -> Void

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        receiveIdentifier(subscriber.combineIdentifier)
        Empty<Output, Failure>(completeImmediately: false).receive(subscriber: subscriber)
    }
}

class DatabaseRegionObservationPublisherTests : XCTestCase {
    
    func testRecorderCancelsSubscriptionOnDeinitialization() throws {
        let writer = try DatabaseQueue()
        try writer.write(Player.createTable)

        var didCancel = false
        let publisher = DatabaseRegionObservation(tracking: Player.all())
            .publisher(in: writer)
            .tryMap(Player.fetchCount)
            .handleEvents(receiveCancel: { didCancel = true })
        var recorder: Recorder<Int, Error>? = publisher.record()
        weak var weakRecorder: Recorder<Int, Error>?
        weakRecorder = recorder
        XCTAssertNotNil(weakRecorder)

        recorder = nil
        XCTAssertNil(weakRecorder)
        XCTAssertTrue(didCancel)
    }

    func testRecorderPreservesCombineIdentifier() {
        var receivedIdentifier: CombineIdentifier?
        let recorder = IdentifierRecordingPublisher {
            receivedIdentifier = $0
        }.record()

        XCTAssertEqual(receivedIdentifier, recorder.combineIdentifier)
    }

    func testRecorderCancelsDelayedSubscriptionAfterDeallocation() {
        let queue = DispatchQueue(label: "GRDBTests.Recorder.delayed")
        let semaphore = DispatchSemaphore(value: 0)
        queue.async {
            semaphore.wait()
        }

        let subscriptionExpectation = expectation(description: "receiveSubscription")
        let cancelExpectation = expectation(description: "receiveCancel")
        let subject = PassthroughSubject<Int, Never>()

        var recorder: Recorder<Int, Never>? = subject
            .handleEvents(
                receiveSubscription: { _ in subscriptionExpectation.fulfill() },
                receiveCancel: { cancelExpectation.fulfill() })
            .subscribe(on: queue)
            .record()
        weak var weakRecorder = recorder
        XCTAssertNotNil(weakRecorder)

        recorder = nil
        XCTAssertNil(weakRecorder)
        semaphore.signal()
        wait(for: [subscriptionExpectation, cancelExpectation], timeout: 5, enforceOrder: true)
    }

    func testChangesNotifications() throws {
        func setUp<Writer: DatabaseWriter>(_ writer: Writer) throws -> Writer {
            try writer.write(Player.createTable)
            return writer
        }
        
        func test(writer: some DatabaseWriter) throws {
            let publisher = DatabaseRegionObservation(tracking: Player.all())
                .publisher(in: writer)
                .tryMap(Player.fetchCount)
            let recorder = publisher.record()
            
            try writer.writeWithoutTransaction { db in
                try Player(id: 1, name: "Arthur", score: 1000).insert(db)
                
                try db.inTransaction {
                    try Player(id: 2, name: "Barbara", score: 750).insert(db)
                    try Player(id: 3, name: "Craig", score: 500).insert(db)
                    return .commit
                }
            }
            
            let elements = try wait(for: recorder.next(2), timeout: 1)
            XCTAssertEqual(elements, [1, 3])
        }
        
        try Test(test).run { try setUp(DatabaseQueue()) }
        try Test(test).runAtTemporaryDatabasePath { try setUp(DatabaseQueue(path: $0)) }
        try Test(test).runAtTemporaryDatabasePath { try setUp(DatabasePool(path: $0)) }
    }
    
    // This is an usage test. Do the available APIs allow to prepend a
    // database connection synchronously, with the guarantee that no race can
    // have the subscriber miss an impactful change?
    //
    // TODO: do the same, but asynchronously. If this is too hard, update the
    // public API so that users can easily do it.
    func testPrependInitialDatabaseSync() throws {
        func setUp<Writer: DatabaseWriter>(_ writer: Writer) throws -> Writer {
            try writer.write(Player.createTable)
            return writer
        }
        
        func test(writer: some DatabaseWriter) throws {
            let expectation = self.expectation(description: "")
            let testSubject = PassthroughSubject<Database, Error>()
            let testCancellable = testSubject
                .tryMap(Player.fetchCount)
                .collect(3)
                .sink(
                    receiveCompletion: { completion in
                        assertNoFailure(completion)
                },
                    receiveValue: { value in
                        XCTAssertEqual(value, [0, 1, 3])
                        expectation.fulfill()
                })
            
            let observationCancellable = try writer.write { db in
                DatabaseRegionObservation(tracking: Player.all())
                    .publisher(in: writer)
                    .prepend(db)
                    .subscribe(testSubject)
            }
            
            try writer.writeWithoutTransaction { db in
                try Player(id: 1, name: "Arthur", score: 1000).insert(db)
                
                try db.inTransaction {
                    try Player(id: 2, name: "Barbara", score: 750).insert(db)
                    try Player(id: 3, name: "Craig", score: 500).insert(db)
                    return .commit
                }
            }
            
            waitForExpectations(timeout: 1, handler: nil)
            testCancellable.cancel()
            observationCancellable.cancel()
        }
        
        try Test(test).run { try setUp(DatabaseQueue()) }
        try Test(test).runAtTemporaryDatabasePath { try setUp(DatabaseQueue(path: $0)) }
        try Test(test).runAtTemporaryDatabasePath { try setUp(DatabasePool(path: $0)) }
    }
}
#endif

