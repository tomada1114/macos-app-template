import Foundation
import MyAppCore
import MyAppTestSupport
import MyAppUI
import Testing

@MainActor
@Suite(
    "Offscreen views",
    .enabled(if: ProcessInfo.processInfo.environment["PREVIEW_OUTPUT"] != nil),
)
struct ContentViewRenderingTests {
    @Test
    func `render each state in both appearances`() throws {
        let directory = try #require(ProcessInfo.processInfo.environment["PREVIEW_OUTPUT"])
        let output = URL(filePath: directory, directoryHint: .isDirectory)
        let frontmost = FrontmostAppViewModel(
            provider: FakeFrontmostAppProvider(answering: [FrontmostApp(name: "Finder")]),
        )
        frontmost.refresh()
        let upper = try CounterViewModel(counter: Counter(value: 100))
        let normal = try OffscreenPreview.write(
            ContentView(frontmostApp: frontmost),
            named: "default",
            to: output,
        )
        let limit = try OffscreenPreview.write(
            ContentView(model: upper, frontmostApp: frontmost),
            named: "upper",
            to: output,
        )
        #expect(normal != limit, "The counter states rendered identically")
    }
}
