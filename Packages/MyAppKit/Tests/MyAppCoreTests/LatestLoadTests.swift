import MyAppCore
import MyAppTestSupport
import Testing

@MainActor
@Suite("Latest load")
struct LatestLoadTests {
    enum ReadError: Error, Equatable, Sendable {
        case unavailable
        case denied
    }

    private func makeLoad() -> LatestLoad<String, ReadError> {
        LatestLoad { $0 as? ReadError ?? .unavailable }
    }

    @Test
    func `a failure can be retried and an empty result is still a success`() async throws {
        let load = makeLoad()
        let responses = ScriptedResponses<Result<String, ReadError>>(
            [.failure(.denied), .success("")],
            fallback: .failure(.unavailable),
        )
        #expect(load.phase == .idle)
        try await load.run {
            #expect(load.phase == .loading)
            return try responses.next().get()
        }
        #expect(load.phase == .failed(.denied))
        try await load.run { try responses.next().get() }
        #expect(load.phase == .loaded(""))
        load.reset()
        #expect(load.phase == .idle)
    }

    @Test(arguments: [true, false])
    func `late success and failure cannot overwrite the newer answer`(fails: Bool) async throws {
        let load = makeLoad()
        try await load.run {
            try await load.run { "new" }
            if fails {
                throw ReadError.denied
            }
            return "old"
        }
        #expect(load.phase == .loaded("new"))
    }

    @Test
    func `clearing input invalidates the pending answer`() async throws {
        let load = makeLoad()
        try await load.run {
            load.reset()
            return "old"
        }
        #expect(load.phase == .idle)
    }

    @Test
    func `operation cancellation propagates without showing a failure`() async {
        let load = makeLoad()
        await #expect(throws: CancellationError.self) {
            try await load.run { throw CancellationError() }
        }
        #expect(load.phase == .idle)
    }

    @Test
    func `stale cancellation leaves a newer failure intact`() async {
        let load = makeLoad()
        await #expect(throws: CancellationError.self) {
            try await load.run {
                try await load.run { throw ReadError.denied }
                throw CancellationError()
            }
        }
        #expect(load.phase == .failed(.denied))
    }

    @Test(arguments: [true, false])
    func `cancelled work cannot publish even if it ignores cancellation`(fails: Bool) async {
        let load = makeLoad()
        let task = Task {
            try await load.run {
                withUnsafeCurrentTask { $0?.cancel() }
                if fails {
                    throw ReadError.denied
                }
                return "discard"
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(load.phase == .idle)
    }

    @Test
    func `already cancelled work leaves the visible answer alone`() async throws {
        let load = makeLoad()
        try await load.run { "keep" }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await load.run {
                Issue.record("An already cancelled operation started")
                return "discard"
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(load.phase == .loaded("keep"))
    }
}
