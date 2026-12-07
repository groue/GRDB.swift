import GRDB
import Testing

@Suite struct ValueObservationConcurrencyTests {
    // Test passes if it compiles.
    @MainActor func test_isolated_start_sync(
        reader: some DatabaseReader
    ) throws {
        var value = 0
        var error: Error?
        _ = ValueObservation
            .trackingConstantRegion { _ in 0 }
            .start(
                in: reader,
                onError: { error = $0 },
                onChange: { value = $0 })
        _ = (value, error)
    }
    
    // Test passes if it compiles.
    @MainActor func test_isolated_start_async(
        reader: some DatabaseReader
    ) async throws {
        var value = 0
        var error: Error?
        _ = ValueObservation
            .trackingConstantRegion { _ in 0 }
            .start(
                in: reader,
                onError: { error = $0 },
                onChange: { value = $0 })
        _ = (value, error)
    }
    
    // Test passes if it compiles.
    func test_iteration_of_AsyncValueObservation(
        reader: some DatabaseReader
    ) async throws {
        let values = ValueObservation
            .trackingConstantRegion { _ in }
            .values(in: reader)
        for try await _ in values { }
    }
    
    // Test passes if it compiles.
    nonisolated(nonsending) func test_nonisolated_nonsending_iteration_of_AsyncValueObservation(
        reader: some DatabaseReader
    ) async throws {
        let values = ValueObservation
            .trackingConstantRegion { _ in }
            .values(in: reader)
        for try await _ in values { }
    }
    
    // Test passes if it compiles.
    @concurrent func test_concurrent_iteration_of_AsyncValueObservation(
        reader: some DatabaseReader
    ) async throws {
        let values = ValueObservation
            .trackingConstantRegion { _ in }
            .values(in: reader)
        for try await _ in values { }
    }
}
