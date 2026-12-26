import MyAppTestSupport
import Testing

@Suite("Scripted responses")
struct ScriptedResponsesTests {
    @Test
    func `an empty script always returns the fallback`() {
        let answers = ScriptedResponses<Int?>([], fallback: nil)
        #expect(answers.callCount == 0)
        #expect(answers.next() == nil)
        #expect(answers.next() == nil)
        #expect(answers.callCount == 2)
    }

    @Test
    func `nil is an answer and the final answer repeats`() {
        let answers = ScriptedResponses<Int?>([1, nil], fallback: 0)
        #expect(answers.next() == 1)
        #expect(answers.next() == nil)
        #expect(answers.next() == nil)
        #expect(answers.callCount == 3)
    }

    @Test
    func `concurrent callers consume each entry once`() async {
        let expected = Array(0 ..< 32)
        let answers = ScriptedResponses(expected, fallback: -1)
        let received = await withTaskGroup(of: Int.self) { group in
            for _ in expected {
                group.addTask { answers.next() }
            }
            var values: [Int] = []
            for await value in group {
                values.append(value)
            }
            return values
        }
        #expect(received.sorted() == expected)
        #expect(answers.callCount == expected.count)
    }
}
