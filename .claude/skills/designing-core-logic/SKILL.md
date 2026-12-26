---
name: designing-core-logic
description: >
  Covers how logic in MyAppCore is shaped: time, the current date, Locale, and
  randomness injected rather than read (Clock, any Clock<Duration>, Date.now,
  Locale.current, SystemRandomNumberGenerator), tunable numbers gathered in one Tuning
  type, action-shaped methods on @MainActor @Observable view models, and the patterns
  this template deliberately does not adopt. Use when adding a type, a view model, a
  timer, a debounce, overlapping reads, LatestLoad, a formatted string, a threshold, or randomness to
  MyAppCore, or when reaching for a repository, a coordinator, a use-case class, or an
  event bus.
---

# Designing Core Logic

**Owns:** how a type or view model in `MyAppCore` is shaped so its logic stays
deterministic under `swift test` — what it is handed rather than reads, where tunable
numbers live, what its entry points look like, and which patterns are not adopted.
**Does not own:** the test-first loop itself (`tdd`); an OS integration behind a port
(`integrating-system-apis` and its `references/ports-and-adapters.md`); recording a
decision to adopt a new pattern (`AGENTS.md`'s "Before changing the architecture"); the module
boundaries and import rules (`AGENTS.md` › Architecture, `writing-swift`).

## Why this exists

The 80% coverage floor on `MyAppCore` only means something if a test can reach every
branch without waiting, without depending on the machine's clock, language, or luck.
Anything Core would read from the world — the time, the locale, a random number — is
therefore an input, the same way `FrontmostAppViewModel` is handed an
`any FrontmostAppProviding` instead of asking `NSWorkspace`.

These are standard-library and Foundation values, not OS integrations, so they are
injected as plain parameters. They do not need a port in `MyAppPlatform`; add a port
only when the answer really comes from an OS framework Core may not import.

## Inject time

- **Waiting** (a delay, a debounce, a timeout, a periodic tick): take a clock, not
  `Task.sleep(for:)` against the real one. `platforms: [.macOS(.v14)]` in
  `Packages/MyAppKit/Package.swift` makes `Clock`, `ContinuousClock`, and
  `SuspendingClock` available without an availability check.

  ```swift
  @MainActor @Observable
  public final class AutosaveViewModel {
      private let clock: any Clock<Duration>
      private let tuning: Tuning

      public init(clock: any Clock<Duration> = ContinuousClock(), tuning: Tuning = .default) {
          self.clock = clock
          self.tuning = tuning
      }

      public func textChanged() async throws {
          try await clock.sleep(for: tuning.autosaveDelay)
          // ...
      }
  }
  ```

  Use a generic `C: Clock` parameter instead of `any Clock<Duration>` only when a
  profiler shows the existential matters; the existential keeps the type's signature
  readable.
- **"Now"** (a timestamp, "is this older than a day", a date to format): take
  `now: @Sendable () -> Date` defaulting to `{ Date.now }`, or accept the `Date` as an
  argument to the method that needs it. A pure function over a value (`Counter`-style)
  should take the `Date` as an argument; a long-lived view model takes the closure.
  Never call `Date()` or `Date.now` inside a branch.
- **Calendar and time zone** travel with "now": take a `Calendar` (which carries its
  `timeZone`) rather than reading `Calendar.current`, because "today" depends on it.
- **Tests:** pass a fixed date, `{ Date(timeIntervalSince1970: 1_700_000_000) }`, and a
  `Calendar(identifier: .gregorian)` with an explicit `TimeZone(identifier: "UTC")`.
  For a clock, the test target defines its own manually advanced `Clock` (the standard
  library ships none); keep it in `Tests/MyAppCoreTests/`, never in `Sources/`. Passing
  a zero `Duration` through `Tuning` is often enough and needs no fake clock at all.

## Inject locale

- Anything that formats or compares human-facing text — a number, a date, a
  case-insensitive sort, a plural — takes a `Locale` (default `.current` at the
  composition root or the initializer's default argument), and passes it on explicitly:
  `value.formatted(.number.locale(locale))`, `date.formatted(.dateTime.locale(locale))`.
- Keep the user-visible *wording* in Core where the coverage floor sees it, as a
  `LocalizedStringResource` like `FrontmostAppViewModel.label`; the view only renders it.
  How one is declared and kept in the String Catalog is `localizing-the-app`.
- **Tests:** `Locale(identifier: "en_US_POSIX")` for a stable expected string, plus a
  second locale (`"de_DE"`, `"ja_JP"`) when the behavior under test *is* the
  localization.

## Inject randomness

- Take the generator as a parameter: a method that draws takes
  `using generator: inout some RandomNumberGenerator`, mirroring the standard library's
  own `shuffled(using:)` and `Int.random(in:using:)`. A `@MainActor` view model that owns
  one stores it as `private var generator: any RandomNumberGenerator`, defaulting to
  `SystemRandomNumberGenerator()`; the actor isolation already keeps it race-free.
- **Tests:** Swift's standard library has no seeded generator, so the test target
  defines one — a few lines of SplitMix64 conforming to `RandomNumberGenerator` — and
  asserts on the exact sequence a given seed produces. It lives in
  `Tests/MyAppCoreTests/`; shipping code never needs it.

## One `Tuning` type

- Every number someone might want to tweak — a delay, a threshold, a limit, a retry
  count — lives in one `public struct Tuning: Sendable, Equatable` in `MyAppCore` with a
  `` static let `default` `` (the backticks are required: `default` is a keyword), never
  as a literal scattered through method bodies.
- Types take a `Tuning` in their initializer (defaulting to `.default`), so a test
  passes a tiny delay or a low limit to reach a boundary quickly.
- Durations are `Duration`, not `TimeInterval`; counts are `Int`. A doc comment on each
  property says why it has that value.
- A domain *invariant* is not a tunable: `Counter`'s default `-100 ... 100` range is a
  parameter of the model, validated by its throwing initializer, not a `Tuning` entry.
  The test: would changing it be a product tweak (Tuning) or change what the type means
  (a parameter or a constant)?
- Split `Tuning` into nested structs by feature once it grows past a screenful; keep it
  one root type so there is one place to look.

## Action-shaped view models

- A view model is `@MainActor @Observable public final class`, importing `Observation`
  and, for its wording, `Foundation` (`CounterViewModel`, `FrontmostAppViewModel`). It
  is the one place a view reads state from and sends intent to.
- State is `public private(set) var`; derived state is a computed property
  (`canIncrement`, `label`). A view never mutates state directly.
- Entry points are **actions named for what the user did or the app saw**:
  `increment()`, `reset()`, `refresh()`, `textChanged()` — not setters, and not a
  generic `send(_ action:)` reducer. Each action is a method a test can call and then
  assert on the resulting state.
- An action that waits is `async` and the view calls it from `.task` or `Task { }`;
  the view model does not spawn untracked tasks from an initializer. Construction has
  no side effects (see `FrontmostAppViewModel.init`).
- Domain rules live in value types (`Counter`) that the view model holds and delegates
  to; the view model translates between them and what the view shows.

## Choose the smallest state model

| What can happen | Starting point | First failure to test |
|---|---|---|
| A synchronous rule updates a value | A struct with actions and derived properties | A repeated action at the limit, including integer overflow |
| A snapshot can be absent | An optional value when every absence looks the same | A later empty answer must clear an earlier value |
| Several states require different UI | One enum with payloads for each valid state | A failed attempt followed by a successful retry |
| A search or selection replaces an unfinished read | One `LatestLoad<Value, Failure>` per independent result | The earlier answer finishes last |
| A save, purchase or delete can be repeated | Serialize writes or reject duplicates in the action itself | Two calls before the first completes |

**Replaceable reads.** Keep the loader private in the Core view model. Expose its
phase through a read-only computed property or derive feature-specific display state.
The loader replaces the visible answer with `.loading` and finishes with `.loaded`
(including empty results) or `.failed`. Use a feature enum if a refresh must retain
the previous value or append a page.

```swift
private let results = LatestLoad<[String], SearchError> { error in
    error as? SearchError ?? .unavailable
}

func search(for query: String) async throws(CancellationError) {
    guard !query.isEmpty else {
        results.reset()
        return
    }
    try await results.run { try await index.matches(for: query) }
}
```

A new run invalidates the old answer. The caller owns cancellation and the operation
returns a value without updating other visible state. Keep the error mapper pure.
Reset on clear, including when no new request starts. The current cancellation
returns the phase to idle and propagates to the caller. Discarding a result cannot
undo a write. **BACKGROUND:** `tdd`'s `references/writing-tests.md` › Overlapping reads.

## Deliberately not adopted

Each row is a pattern an implementer may reach for out of habit, with the reason it is
not adopted and where the reasoning behind that lives. This table is the present-state
record for these patterns; there is no other one to keep in step (`updating-docs` ›
"Design lives in the skills").

| Pattern | Why not | Reasoning |
|---|---|---|
| A third-party architecture framework (TCA, a Redux store, an MVVM kit) | Zero dependencies; `@Observable` plus actions already gives testable state | `integrating-system-apis`' `references/optional-dependencies.md` |
| A generic `send(_ action:)` reducer on every view model | Methods are discoverable, typed, and testable one at a time | this skill |
| Use-case / interactor classes, presenters, per-layer DTOs | The view model's action *is* the use case; copies between layers add no consumer | `AGENTS.md` › Architecture |
| A repository or protocol per type "for testability" | A port exists only where an OS or I/O boundary does; a pure rule is tested directly | `integrating-system-apis`' `references/ports-and-adapters.md` |
| A dependency-injection container or service locator | `App/` is the composition root; initializer parameters with defaults are enough | `integrating-system-apis`' `references/ports-and-adapters.md` › "The composition root" |
| Coordinators / routers as separate objects | SwiftUI's own navigation state, owned by a view model, suffices at this size | this skill |
| An event bus or `NotificationCenter` between Core types | Direct calls; an OS notification is observed through a port instead | `FrontmostAppViewModel.refresh()`'s doc comment |

An app cut from this template that adopts one of these rewrites this table in the same
pull request — and `AGENTS.md`'s Architecture section if a layer rule moves — naming the
problem the current shape cannot solve (`AGENTS.md`'s "Before changing the
architecture").
