import MyAppCore

/// The one fake of ``MyAppCore/FrontmostAppProviding``, shared by every test target.
///
/// A fake, not a mock (`tdd`'s `references/writing-tests.md` › Fakes, not mocks): a real conforming
/// implementation whose answers are data the test hands it, and whose calls are recorded
/// in a value the test reads afterwards. No expectations are declared up front.
/// `FrontmostAppProvidingContract` holds it to the same promises as the real adapter.
package final class FakeFrontmostAppProvider: FrontmostAppProviding {
    package var callCount: Int {
        responses.callCount
    }

    private let responses: ScriptedResponses<FrontmostApp?>

    package init(answering answers: [FrontmostApp?]) {
        responses = ScriptedResponses(answers, fallback: nil)
    }

    package func currentFrontmostApp() -> FrontmostApp? {
        responses.next()
    }
}
