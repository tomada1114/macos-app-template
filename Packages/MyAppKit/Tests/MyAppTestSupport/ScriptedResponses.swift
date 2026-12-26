import os

/// Each fake owns a script. Calls consume answers in order, repeating the last one.
/// The fallback applies only to an empty script, so an explicit nil stays meaningful.
package final class ScriptedResponses<Answer: Sendable>: Sendable {
    package var callCount: Int {
        calls.withLock { $0 }
    }

    private let answers: [Answer]
    private let calls = OSAllocatedUnfairLock(initialState: 0)

    package init(_ answers: [Answer], fallback: Answer) {
        self.answers = answers.isEmpty ? [fallback] : answers
    }

    package func next() -> Answer {
        let index = calls.withLock { count in
            defer { count += 1 }
            return min(count, answers.count - 1)
        }
        return answers[index]
    }
}
