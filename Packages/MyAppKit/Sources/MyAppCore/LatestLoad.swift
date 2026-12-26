import Observation

/// One replaceable read per view model field. The caller owns the task and its lifetime.
/// Use a different policy for writes, where an older operation can still change the world.
@MainActor
@Observable
package final class LatestLoad<Value: Sendable, Failure: Error> {
    package enum Phase: Sendable {
        case idle
        case loading
        case loaded(Value)
        case failed(Failure)
    }

    /// Identity survives suspension without storing a task or recycling a sequence number.
    private final class Request {}

    package private(set) var phase = Phase.idle

    @ObservationIgnored private var current: Request?
    private let mapError: (any Error) -> Failure

    /// Translate failures once per feature. Cancellation never reaches this closure.
    package init(mapError: @escaping (any Error) -> Failure) {
        self.mapError = mapError
    }

    /// Discard any pending answer immediately, including one that ignores cancellation.
    package func reset() {
        current = nil
        phase = .idle
    }

    /// Replace the visible result. Only the latest run may finish or clear the loading phase.
    package func run(
        _ operation: @MainActor () async throws -> Value,
    ) async throws(CancellationError) {
        guard !Task.isCancelled else {
            throw CancellationError()
        }
        let request = Request()
        current = request
        phase = .loading

        do {
            let value = try await operation()
            try Task.checkCancellation()
            if current === request {
                phase = .loaded(value)
            }
        } catch {
            let cancelled = error is CancellationError || Task.isCancelled
            if current === request {
                phase = cancelled ? .idle : .failed(mapError(error))
            }
            if cancelled {
                throw CancellationError()
            }
        }
    }
}

extension LatestLoad.Phase: Equatable where Value: Equatable, Failure: Equatable {}
