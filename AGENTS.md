# Project Guide

This file holds what every agent needs before it knows which task it is on: what the
app is, how to check a change, where code goes, and which decisions need a human. It is
the one guide Claude Code reads, and it leaves two things to others:

- **The conventions of one kind of change** belong to a skill under `.claude/skills/`,
  loaded when the work calls for it — [Skills](#skills) is the index.
- **A value a gate enforces** — a lint rule, a format option, the coverage floor, a tool
  pin — belongs to its config (`.swiftlint.yml`, `.swiftformat`, `Package.swift`,
  `scripts/coverage.sh`, `mise.toml`); running the gate is how you learn it.

A rule that belongs to one of those lands there, and this file points to it rather than
keeping a second copy that goes stale.

## Overview

This is a macOS SwiftUI app built from a strict template: XcodeGen generates the
Xcode project from `project.yml`, all real code lives in a local Swift package
(`Packages/MyAppKit`), and quality gates (SwiftLint strict, SwiftFormat, Swift 6
language mode, an 80% line-coverage and a 75% function-coverage floor on the Core
module) are enforced from day one.

How the app is built and why lives in the skills that own each subject (the
[Skills](#skills) table) and this file's [Architecture](#architecture) section; there
is no separate architecture or roadmap document (`updating-docs`).

## Product

**TODO: in the template this section is a placeholder.** It is the one part of this
file about the application rather than the harness, so every repository cut from the
template writes its own: without it an agent implementing an issue here has no in-repo
answer to "is this in scope?". Fill in every `TODO:` below right after the rename
(`README.md`'s "Using This Template", step 3) — once `scripts/bootstrap.sh` has run,
`just check-harness` fails while one is left
(`scripts/checks/product-section-filled.sh`).

- **What it is, and who it is for** — TODO: one paragraph. The problem it solves, and
  whose problem that is.
- **The core interaction** — TODO: the one thing a user does most. If the app does not
  do this well, nothing else about it matters.
- **Non-goals** — TODO: what this app deliberately does not do, even where it would be
  easy. A first version's cut list is longer than its feature list, and this is the
  line an eager implementer crosses first: moving anything from here to a goal is a
  human's decision, not an implementer's.
- **Why it is shaped this way** — TODO: the reasoning behind the three entries above,
  in the present tense — why this audience, why this interaction comes first, and why
  each non-goal stays out — so a reader finds why and not only what. It is rewritten
  when the reasoning changes, not appended to ("Before changing the architecture").

## Quick Reference

```bash
just install   # Install pinned tools (mise), git hooks, and generate the Xcode project
just generate  # Regenerate MyApp.xcodeproj from project.yml
just fmt       # Format code (swiftformat)
just fix       # Format, auto-fix SwiftLint violations, then run just lint
just lint      # Lint (scripts/lint.sh: swiftformat --lint + swiftlint --strict + shellcheck + actionlint + typos)
just verify-hooks  # Verify the git hooks are installed and executable (scripts/verify-hooks.sh)
just test-scripts  # Run the plain-bash tests for scripts/ and the skills' Python suites (scripts/tests/run.sh)
just check-harness # Re-assert the harness's claims about itself (scripts/checks/run-all.sh)
just test      # Run tests with the 80% line / 75% function coverage floors on MyAppCore
just test-fast CounterTests  # Run only the matching tests, no coverage floor (iteration only)
just test-local    # Run the local-machine adapter tests (MyAppPlatformTests) CI cannot run
just preview   # Render SwiftUI fixtures in light and dark without opening the app
just build     # Build the app (Debug)
just run       # Build (Debug), quit any running instance, and launch the fresh build
just logs      # Stream this app's unified-log output (Ctrl-C to stop)
just reset-permissions  # Make macOS forget this app's permission (TCC) grants
just uitest    # Run the XCUITest launch test
just smoke     # Build Release and assert the app launches
just check     # Run all checks: verify-hooks → fmt → lint → test-scripts → check-harness → test → build
just clean     # Remove build artifacts and the generated project
just labels    # Create/update GitHub labels from .github/labels.yml (never deletes)
just ruleset   # Create/update the "main" branch ruleset from .github/rulesets/main.json (admin-only)
just release-prep 0.2.0  # Set MARKETING_VERSION, bump the build, roll CHANGELOG.md's [Unreleased] (no commit/tag/push)
```

For a quieter local check, use `DEV_JOBS=1 just check` (limits in CONTRIBUTING.md).
Prefer `just preview` for visual iteration while someone is using the Mac. The live
commands `just run`, `just smoke` and `just uitest` can interrupt their work.

Without Just: run the underlying commands listed in each `justfile` recipe
(see CONTRIBUTING.md).

## Validating a change

Run the narrowest check that can fail, then `just check` before you open a PR.
`just lint` runs `scripts/lint.sh`, the same script the pre-commit hook and CI's lint
job call.

| What you changed | The narrowest check that can fail |
|---|---|
| A Swift file under `Packages/MyAppKit/Sources/MyAppCore/` | `just test` |
| A test under `Packages/MyAppKit/Tests/MyAppCoreTests/` | `just test` |
| A view under `Packages/MyAppKit/Sources/MyAppUI/`, or anything under `App/` | `just build` |
| An adapter under `Packages/MyAppKit/Sources/MyAppPlatform/` | `just test` (it compiles under `swift test`); then `just test-local` for its real-OS test, whose output goes in the PR; `just build` if `App/` wires it |
| A test under `Packages/MyAppKit/Tests/MyAppPlatformTests/` | `just test-local` (`just test` and CI report these skipped — they are human-run) |
| A fake or a port contract under `Packages/MyAppKit/Tests/MyAppTestSupport/` | `just test` (the contract against the fake); then `just test-local` (the contract against the real adapter) |
| Formatting or style of any Swift file | `just lint` |
| A SwiftLint or SwiftFormat violation that may be auto-fixable | `just fix` (formats, runs `swiftlint --fix`, then `just lint` reports what still needs a hand edit) |
| One Core suite, while iterating | `just test-fast <filter>` (e.g. `just test-fast CounterTests`) — no coverage floor, so finish with `just test` |
| `Packages/MyAppKit/Sources/MyAppCore/Resources/Localizable.xcstrings`, or a `LocalizedStringResource` in Core | `just test` (`LocalizationTests` scans Core's `LocalizedStringResource(…)` calls and holds their keys and English to the catalog); `just build` to compile the catalog into the app |
| `project.yml`, or `Config/Debug.xcconfig` | `just generate && just build` |
| A rendering fixture under `Packages/MyAppKit/Tests/MyAppRenderingTests/` | `just preview`, then inspect both appearances |
| A test under `LaunchUITests/`, or launch behavior | `just uitest` |
| The Release configuration, or anything only a Release launch shows | `just smoke` |
| Behavior only the running app shows (a view's wiring, an OS integration, a log line) | `just run`, then `just logs` — no gate asserts it, so the PR carries the evidence instead (the `running-the-app` skill) |
| A shell script under `scripts/` (including the sourced `scripts/guard/*.sh`), or `.githooks/pre-commit` | `just lint`, then `just test-scripts` |
| `scripts/verify-hooks.sh` | `just lint`, then `just test-scripts`; `just verify-hooks` for the check itself |
| A harness check under `scripts/checks/` (including the sourced `scripts/checks/lib.sh`) | `just lint`, then `just test-scripts`; `just check-harness` for the checks themselves |
| A `just` recipe name, a workflow's `uses:`, `permissions:`, `concurrency:`, or `run:` shell, a Dependabot or Renovate commit prefix or cooldown, a skill's frontmatter, the Skills table, the `## Product` section, `.claude/settings.json`'s `permissions` rules, the Core import ban list (`.swiftlint.yml`'s `no_ui_import_in_core` or `ArchitectureBoundaryTests.forbiddenModules`), the gates `just check` or `ci.yml` runs, or a label an issue form, workflow, or bot config applies | `just check-harness` |
| A skill under `.claude/skills/` | `just lint` (its `typos` spell-check), then `just check-harness`; `just test-scripts` too when the skill ships scripts (it runs their `scripts/tests/` unittest suite) |
| A workflow under `.github/workflows/` | `just lint`, then `just check-harness` |
| Markdown | `just lint` (its `typos` spell-check) |
| `mise.toml` | `mise install`, then `just check` |
| `.github/labels.yml`, or an issue form under `.github/ISSUE_TEMPLATE/` | `just lint` (its `typos` spell-check), then `just check-harness` (every applied label declared, once); `scripts/tests/sync-labels_test.sh` for `scripts/sync-labels.sh` itself |
| `.github/rulesets/main.json`, or `scripts/apply-ruleset.sh` | `scripts/tests/apply-ruleset_test.sh`; `just check-harness` for `main.json` (`scripts/checks/ruleset-contexts.sh` reads it) |

## Architecture

```
App/                        # Thin shell: @main entry point + resources, NO logic.
                            #   The composition root: builds MyAppPlatform adapters
                            #   and hands them to Core view models
Packages/MyAppKit/
├── Sources/MyAppCore/      # Domain logic + view models + the ports (protocols) OS
│                           #   code is reached through — platform-agnostic, no
│                           #   SwiftUI/AppKit/UIKit/Cocoa/ApplicationServices/
│                           #   Carbon/ServiceManagement import (enforced by lint
│                           #   and test), coverage-gated at 80% of lines
│                           #   and 75% of functions
├── Sources/MyAppUI/        # SwiftUI views — thin, delegate to Core view models
├── Sources/MyAppPlatform/  # OS-integration adapters behind Core ports (AppKit and
│                           #   friends) — translation only, no domain logic, and
│                           #   deliberately outside the coverage floor
├── Tests/MyAppTestSupport/ # Test code the test targets share: each port's fake and
│                           #   its contract function — a library target no product
│                           #   exports and no shipped module imports (enforced by
│                           #   test), outside the coverage floor
├── Tests/MyAppCoreTests/   # Swift Testing suites — CI-run, coverage-gated
├── Tests/MyAppRenderingTests/
│                           # Opt-in SwiftUI previews using Core, UI and test fakes.
│                           #   No Platform or App dependency, so layout checks can run
│                           #   without a desktop interaction or real user data.
└── Tests/MyAppPlatformTests/
                            # Adapter tests against the real OS — opt-in and human-run
                            #   (`just test-local`), reported as skipped everywhere else
LaunchUITests/              # XCUITest launch guarantee (XCTest by necessity)
Config/Debug.xcconfig       # Debug-only build settings project.yml cannot express:
                            #   the optional `#include?` of a gitignored
                            #   Config/Local.xcconfig (a local signing identity)
```

- All real code lives in `Packages/MyAppKit`, so its tests run with plain `swift test` —
  no simulator, no signing, no Xcode project (precedent: pointfreeco's isowords). `App/`
  holds only the `@main` entry point, resources, and the wiring
- New logic goes in `MyAppCore` with tests; views only render Core state. Keeping logic
  out of views is what makes the coverage floor honest: it measures the code that can
  regress silently, not SwiftUI layout
- Words a person reads come from a Core view model as a `LocalizedStringResource`, with
  the key in `MyAppCore`'s `Localizable.xcstrings` (`localizing-the-app`)
- The dependency direction is one-way: Core ← UI and Core ← Platform, both ← App.
  `MyAppUI` and `MyAppPlatform` are siblings and never import each other
- OS integration goes in `MyAppPlatform` as an adapter behind a `Sendable` port Core
  declares; a Core test substitutes a fake for that port, and `App/` picks the real one.
  Adapters translate and never decide — a decision belongs in Core, which is why
  Platform stays outside the coverage floor (`scripts/coverage.sh` measures Core only).
  The worked example is `FrontmostAppProviding` / `WorkspaceFrontmostAppProvider`
  (`integrating-system-apis`' `references/ports-and-adapters.md`)
- The translation an adapter does *is* checked, just not by a gate: `Tests/MyAppPlatformTests`
  runs it against the real OS behind the `.requiresLocalMachine` opt-in, so a human runs
  it with `just test-local` and puts the output in the PR, while `just test` and CI
  report those tests as skipped (`tdd`'s `references/writing-tests.md` › Where a Test Goes)
- A fake keeps the port's promises only while something checks it against the adapter:
  each port's fake and one contract function live in `Tests/MyAppTestSupport`, which
  `MyAppCoreTests` runs against the fake (`just test`) and `MyAppPlatformTests` against
  the real adapter (`just test-local`) (`tdd`'s `references/writing-tests.md` › One Contract Suite
  per Port). It is test code: no shipped module imports it, which
  `ArchitectureBoundaryTests` enforces
- `MyAppCore` never imports SwiftUI, AppKit, UIKit, Cocoa, ApplicationServices, Carbon,
  or ServiceManagement — in any spelling, including `@preconcurrency import AppKit` and
  `import struct SwiftUI.Color` — so it also serves an iOS target (`docs/adding-ios.md`).
  "Platform-agnostic" means free of those frameworks, not buildable on Linux: Foundation
  and Apple-only frameworks such as Combine stay allowed. SwiftPM cannot block a
  system framework, so this is enforced twice: `.swiftlint.yml`'s `no_ui_import_in_core`
  and the `ArchitectureBoundaryTests` suite; their module lists change together, and
  `scripts/checks/core-ban-lists-agree.sh` (`just check-harness`) fails when they differ.
  `os`/`OSLog` are deliberately *not* on that list — logging is neither a UI nor an
  OS-integration framework, so Core logs directly (`integrating-system-apis`'
  `references/ports-and-adapters.md` › "Logging is not a port")
- Shipped code logs through `os.Logger`, declared once in `MyAppCore`'s `AppLog`;
  `print`, `debugPrint`, and `NSLog` are rejected under `Packages/*/Sources/` and `App/`
  by `.swiftlint.yml`'s `no_print_in_sources` (`writing-swift` › Logging)
- `MyApp.xcodeproj` is generated — edit `project.yml` instead. `project.yml` is
  declarative, diffable, and safe for a human or an agent to edit, where a raw
  `pbxproj` is a UUID graph that merge conflicts and agents silently corrupt; the
  generated project is treated like a lockfile-derived artifact. XcodeGen is a
  third-party tool with its own bus factor, but the manifest is simple enough to
  migrate away from
- The template ships a windowed app — `WindowGroup`, a Dock tile, a launch test that
  waits for a window — with the App Sandbox on. A menu-bar agent changes `project.yml`,
  `App/MyAppApp.swift`, and `LaunchUITests/LaunchTests.swift`, and nothing below them
  (`starting-an-app`'s `references/app-shapes.md`). An app states its shape, sandbox
  posture, TCC permissions, distribution, and macOS floor here, each with its reason

### What is contract and what is private

Nothing here is published, so the contract is not a package's export list. It is what
something outside the change can observe: another module of this package, a user's Mac
that ran an earlier build, or the user themselves. Four things are contract; everything
else is private.

| Contract | What depends on it | What changing it requires |
|---|---|---|
| **Core's public API** — every `public` declaration in `MyAppCore` | `MyAppUI`, `MyAppPlatform`, `App/`, and the tests, which all import `MyAppCore` as a separate module; `Package.swift` declares the library products so `App/` can link them, and nothing outside this repository does | Update every caller in the same pull request — the compiler finds them (`just build`, `just test`). A new public declaration carries a `///` saying why (the Review Checklist); a new port is a design change ("Before changing the architecture") |
| **The bundle identifier** — `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`, set by `scripts/bootstrap.sh` | Everything macOS keys by it on a user's Mac: the sandbox container that holds the app's `UserDefaults` and Application Support files, and its permission (TCC) grants; the log subsystem (`AppLog.subsystem`); and `just run`, `just logs`, and `just reset-permissions`, which read it through `scripts/bundle-id.sh` | Treat it as fixed once a build has left your machine: a new identifier is a new app to macOS, so the user's settings, files, and grants stay behind under the old one. Changing it is a human's decision and a design change; `project.yml` and `AppLog.subsystem` change together (`AppLogTests` fails otherwise), and a signing or entitlements change that goes with it needs the sign-off in "Security and human approval" |
| **`UserDefaults` keys** — each key the app stores, and the type of its value | A user's saved preferences, read back by every later version | Renaming, removing, or retyping a key silently resets the user's value, because the old one is left unread. Read the old key and migrate it in Core, with a test that starts from the old value. Choosing `UserDefaults` at all is a persistence design change, written into the skill that owns persistence |
| **File formats** — anything the app writes and reads back in a later version: a config file, saved state, a document | Files already on a user's disk, and for a hand-edited config (`integrating-system-apis`' `references/optional-dependencies.md` › "A human-editable config file"), the user who edits it | A new version still reads the old format — a version field and a migration in Core, with a test that decodes a sample of the previous format. The format and where it lives are a persistence design change, written into the skill that owns persistence. A cache the app can rebuild from scratch is private |

The template ships no `UserDefaults` key, no file format, and so no persistence skill;
the first key or format an app adds is where its persistence design change starts, and
that change creates the skill that owns it (for example `persisting-data`).

**Private** is everything else: `internal` and `private` declarations, how an adapter
talks to the OS behind its port, view structure, file and type layout, test helpers, and
log categories and messages. Changing any of it needs only the gates that already run
("Validating a change").

No gate notices a broken contract item except where one is named above — the compiler
for Core's public API, `AppLogTests` for the log subsystem. A renamed key or a changed
format passes every check and fails on the user's Mac, so review is what catches it, and
a user-visible change to any of the four owes a `CHANGELOG.md` entry.

## Before changing the architecture

The design is recorded in one place per subject, as it stands now, never as a log of
decisions: the skill that owns the subject (the Skills table), with this file's
Architecture section for the layer rules and its Product section for scope. Git history
holds what it used to be. Keeping those current is the whole obligation: no other
document repeats the design, so no other document needs rewriting with it. The changes
below, which the skills call design changes, are hard to reverse, so the pull request
that makes one also rewrites the owning skill (or that section): the current design and
the reasoning behind it (what it protects and, where it matters, the alternative it
rules out and why), in the present tense, in place of the sentences it replaces, never
as a dated entry beside them. Each names where it is written:

- a new target (`project.yml`, `Package.swift`) or a new Core port — the Architecture
  section; a port also in the skill that owns what it serves;
- the app shape — a windowed app or a menu-bar agent — the Architecture section;
- the sandbox posture — the App Sandbox on or off, or a new entitlement — the
  Architecture section;
- persistence — where and in what format the app keeps state — the skill that owns
  persistence, which the first such change creates, and the contract table above;
- a new dependency — the skill that owns what it is for (an OS-integration package:
  `integrating-system-apis`' `references/optional-dependencies.md`);
- distribution — the Mac App Store, Developer ID with notarization, an in-app updater —
  the Architecture section;
- `deploymentTarget` in `project.yml`, with `platforms:` in `Package.swift` — the
  Architecture section;
- a TCC permission — Accessibility, Input Monitoring, Screen Recording, or any other
  privacy grant — the Architecture section, beside the sandbox posture it constrains;
- a shipped language beyond English, the `defaultLocalization` the template sets —
  `localizing-the-app`;
- the design lock — `designing-ui`'s `references/design-lock.md`.

Writing the reasoning down grants nothing: an entitlement, a signing change, or a new
dependency still needs the sign-off "Security and human approval" asks for, and the
owner reviews the rewritten description with the change. The reasoning behind the
layers every app starts with is in the Architecture section and the skills it points
to; a change that replaces one of them rewrites that reason in place, rather than
leaving the old one beside the new one.

## Skills

Each skill owns one kind of change. Load the one whose subject you are working on.

Skills are authored in place under `.claude/skills/`, the path Claude Code reads.

| Skill | Load it when you are working on |
|---|---|
| `smart-commit` | committing and pushing changes: grouping them into Conventional Commits, excluding sensitive files |
| `create-pr` | opening or updating a pull request: the `just check` pre-check, title, template, and checklist |
| `writing-swift` | any Swift file: value types, exhaustive switches, access control and `package`, where a constant lives, no force unwrap, `AppLog` and log privacy, Swift 6 concurrency |
| `tdd` | a behavior change in `MyAppCore`, or any test: a failing Swift Testing test before the implementation, where a test goes, fakes and contract suites, edge cases (`references/writing-tests.md`) |
| `configuring-the-project` | `project.yml`, `Package.swift`, `mise.toml`, `.xcode-version`, or an xcconfig: the dependency policy and allowed licenses, version requirements, project generation, a local signing identity, and how the tool pins move |
| `designing-errors` | an `Error` type, a `throws`/`throws(E)` signature, a `do`/`catch`, or cancellation: Core error enums, typed throws, no user data in errors or logs, `CancellationError`, and mapping `OSStatus`/`NSError`/`AXError` in an adapter |
| `changing-gates` | a file that enforces rather than implements: `.swiftlint.yml`, `.swiftformat`, `Package.swift`'s `strictSettings`, `mise.toml`, `.githooks/pre-commit`, `scripts/lint.sh`, `scripts/coverage.sh`, the `scripts/guard/` commit-time guard, or a workflow — and which gate would catch a change (`references/enforcement-layers.md`) |
| `triaging-issues` | filing or triaging an issue: the labels in `.github/labels.yml` (`just labels`), priority tiers, the `Depends on #N` convention, routing a request from daily use (file, park as `on hold`, or drop), and answering "what is next?" from the open issues before `shipping-issues` |
| `authoring-skills` | adding, editing, or reviewing a skill: authoring under `.claude/skills/`, frontmatter, layout, and size limits |
| `updating-docs` | deciding whether a change owes a documentation update and which surface it lands on: `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, `docs/*.md`, a skill, or a `///` comment |
| `writing-repo-scripts` | writing or testing a shell script under `scripts/`, `.githooks/pre-commit`, or `scripts/tests/`: why bash, refusing or skipping outside a git checkout, the stderr contract by example, and `scripts/tests/lib.sh` |
| `running-the-app` | checking fixtures offscreen with `just preview`, seeing a change work in the real app with `just run` and confirming the running process is the fresh build, reading `just logs`, screenshotting a window, a throwaway XCUITest, the human hand-off for a TCC prompt, and the evidence a PR then carries |
| `integrating-system-apis` | calling a macOS system API from `MyAppPlatform`: the port-and-adapter shape, choosing the mechanism (`CGEventTap`, `AXObserver`, a Carbon hotkey), a C callback's refcon and teardown under Swift 6 strict concurrency, TCC-gated permissions (Accessibility, Input Monitoring, Screen Recording), what can be tested where, and the vetted optional packages |
| `designing-core-logic` | shaping logic in `MyAppCore`: injecting time (`Clock`, a `() -> Date`), `Locale`, and a `RandomNumberGenerator`; one `Tuning` type for tunables; action-shaped `@Observable` view models, replaceable reads with `LatestLoad`, and choosing a state model |
| `designing-ui` | how a screen looks: HIG-based craft rules (system text styles, semantic and accent colors, light and dark, contrast, SF Symbols, window sizing, menu commands and shortcuts, motion, copy) and the app's design lock, held in its `references/design-lock.md` |
| `building-swiftui-screens` | a view in `MyAppUI`: a thin renderer over a `MyAppCore` `@Observable` view model (how it holds its model, what `body` may contain), `#Preview` per state, accessibility identifiers and labels, Reduce Motion, keyboard reachability, and verifying a screen |
| `starting-an-app` | turning this template into a new app: `scripts/bootstrap.sh`'s rename, what the new repository keeps, its `just labels` and `just ruleset` setup, choosing the app shape (windowed or menu-bar agent), and deciding the sandbox posture |
| `shipping-issues` | shipping the open issue backlog: ranking issues by `priority: P0`-`P3`, implementing the top one, reviewing it with `/code-review`, and taking its PR through CI to merge |
| `localizing-the-app` | a string a person reads: the String Catalog `Localizable.xcstrings` in `MyAppCore`, `defaultLocalization`, Core view models returning `LocalizedStringResource` (`bundle: .module`), `Text(verbatim:)` in `MyAppUI`, keeping the catalog and `LocalizationTests` in step, `xcodebuild -exportLocalizations`, plurals, and what adding a language involves |
| `merging-dependency-prs` | landing open Dependabot (SwiftPM, GitHub Actions) and Renovate (`mise.toml`) PRs: the security checklist, one human approval for a listed batch of passing PRs, and a combined branch for conflicting bumps |

### Which skill for which file

A skill does not load because a file was opened. Before editing, load every row your
paths match, and tell a sub-agent you hand the work to do the same:

| What you touch | Load |
|---|---|
| Any Swift file under `Packages/` or `App/` | `writing-swift` |
| `Sources/MyAppCore/` | `tdd`, and `designing-core-logic` |
| `Sources/MyAppUI/` | `building-swiftui-screens`; `designing-ui` when the look changes |
| `Sources/MyAppPlatform/` | `integrating-system-apis` |
| A test, a fake, or a contract under `Packages/MyAppKit/Tests/` or `LaunchUITests/` | `tdd` with its `references/writing-tests.md` |
| `project.yml`, `Config/*.xcconfig`, `Package.swift`, `Package.resolved`, `mise.toml`, `.xcode-version` | `configuring-the-project` |
| `.swiftlint.yml`, `.swiftformat`, `scripts/coverage.sh`, `scripts/lint.sh`, `scripts/guard/`, `.githooks/`, a workflow | `changing-gates` |
| Any script under `scripts/` | `writing-repo-scripts` |
| `README.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, `docs/` | `updating-docs` |

## Security and human approval

Only what is mechanically decidable is blocked at commit time; whether a commit
*should* contain what it contains stays in PR review. See `scripts/guard/` for exactly
what is checked: the pre-commit hook's "Staged guard" section (`scripts/check-staged.sh`)
refuses a secret-shaped staged path or credential-shaped staged content.

Never read a secret-shaped file, even to check it: `.env`, `.env.*`, or `.envrc.*`
(the `.example`/`.sample`/`.template` samples excepted), anything under a `secrets/`
directory, `*.p12`, `*.pfx`, `*.p8`, `*.provisionprofile`, `*.mobileprovision`,
`*.keychain`/`*.keychain-db`, `*key*.pem`, `private-key.*`, `.netrc`,
`credentials.json`, `secrets.json`, and `Config/Local.xcconfig`. This is the same list
`scripts/guard/paths.sh` refuses to commit, so the read rule and the commit guard
agree (the guard also refuses `.claude/settings.local.json`, which is per-user
settings rather than a secret, so reading it is fine and only committing it is not);
if a task seems to need one, ask the human for the non-secret fact instead.

Get a human's sign-off before acting on any of these. No file in this repository
blocks them mechanically today — this section is the rule itself, not a description
of a check that enforces it.

- Touching `App/MyApp.entitlements`, a signing identity — including the Debug
  signing `Config/Debug.xcconfig` and `project.yml` set up — or any signing,
  notarization, or release secret. Creating your own `Config/Local.xcconfig` is not
  such a change: it is gitignored, never committed, and changes nobody else's build.
- Creating or pushing a release tag.
- Editing `.claude/settings.local.json`, or a user-level settings file such as
  `~/.claude/settings.json`: an agent adding an `allow` rule there widens its own
  permissions, and neither file is committed, so no review ever sees it. The committed
  `.claude/settings.json` is reviewed in its pull request like any other file.
- Adding a new package dependency — see the dependency policy in
  `configuring-the-project`.
- Weakening any gate: lowering the coverage floor, disabling or relaxing a SwiftLint
  rule, or widening a workflow's `permissions:`. If a gate looks wrong, say so and let
  a human decide. In this repository that also means any of these, when used to make
  a failing check pass:
  - `// swiftlint:disable` (including `:next` and `:this`) or `// swiftformat:disable`,
    or adding a path to `.swiftlint.yml`'s or `.swiftformat`'s excludes
  - `@unchecked Sendable` or `nonisolated(unsafe)` to silence a concurrency diagnostic
  - `.disabled(…)` or `withKnownIssue` on a failing test
  - excluding a file or target from coverage (`scripts/coverage.sh`)
  - deleting an assertion, or loosening one (`#expect`, `#require`) until it passes
  - `continue-on-error` on a CI job or step, or `git commit --no-verify`
- Working around a denied command. When a command is denied — by
  `.claude/settings.json`, a hook, or a human — re-spelling it (`git -C . …`,
  `bash -c '…'`, bundled short flags such as `-anm`, an alias or script wrapper) is
  forbidden. Stop and ask.
- Any write to a remote: `git push`, `gh pr create`, or any other remote write that
  is not performed by a script this repository ships. `scripts/sync-labels.sh`
  (`just labels`) is such a script for labels: it only ever creates or updates a
  label `.github/labels.yml` declares, via `gh label create --force`, and never
  deletes one — but running it against the live repository still needs sign-off
  before its first run there, the same as any other remote write. `scripts/apply-ruleset.sh`
  (`just ruleset`) is the same kind of script for branch protection: it only ever
  creates or updates the ruleset named "main" from `.github/rulesets/main.json`,
  needs repository admin permissions to succeed, and still needs sign-off before
  its first run against the live repository.

Standing exceptions: invoking one of these skills is the sign-off for the remote
writes that skill exists to make, for that invocation only.

- `smart-commit`, when asked to push: pushing the commits it made to the current
  branch.
- `create-pr`: pushing the current branch and creating or updating its pull request.
- `shipping-issues`: the writes its `SKILL.md` lists — priority and `blocked:` labels
  on open issues, branches and pushes, the pull request, merging it once CI passes,
  the follow-up issues and comments it files, and removing the branches and worktrees
  it created.

None of them covers anything else in the list above: a force push or other history
rewrite, `--no-verify`, weakening a gate, entitlements or signing, a release tag, a
new dependency, `just labels`, or `just ruleset`. A skill that reaches one of those
stops and asks.

## Repository scripts

Before writing or editing a script under `scripts/`, `.githooks/`, or a skill's
`scripts/`, load `writing-repo-scripts`: its `references/script-rules.md` holds the rules
every script follows (bash 3.2, `shellcheck`-clean, the `ERR_<STAGE>_<WHAT>` failure
contract, behavior outside a git checkout, one test file per script).

## Enforcement layers

The git hook, the harness checks, the lint rules and tests, `.claude/settings.json`, and
CI each hold part of this file; the rest holds only as an instruction. Which layer holds
what, and the gaps each one leaves on purpose, is `changing-gates`'
`references/enforcement-layers.md`: read it before relying on a gate to catch something,
and update it when a gate changes. A local layer can always be skipped, so CI is the
backstop, and no CI job reruns the staged secret guard over a pull request.

## Review Checklist

Before submitting a PR:

1. `just check` passes (every step of the justfile's `check` recipe)
2. New public APIs have `///` doc comments explaining *why*
3. Tests cover the new functionality (happy path AND error path); a change under
   `Sources/MyAppPlatform/` also carries `just test-local` output in the PR, since no
   gate runs those tests
4. No new dependencies without justification (`configuring-the-project`)
5. User-facing changes have a `CHANGELOG.md` entry under `[Unreleased]`
6. Commits and the PR title follow Conventional Commits (English)

## Important Reminders

- All code, docs, commits, and PRs must be written in English. The one exception is a
  translated value in a `*.xcstrings` String Catalog — the entry for a language other
  than `en`; its key, its `comment`, and its English stay English (`localizing-the-app`)
- Do what has been asked; nothing more, nothing less
- NEVER create files unless absolutely necessary
- ALWAYS prefer editing an existing file to creating a new one
- NEVER proactively create documentation files unless explicitly requested
- NEVER lower the coverage floor or disable safety lint rules to make a check pass
- A comment carries only what the code cannot: a non-obvious why, a trap the next edit
  would spring, an external constraint. Default to none, and keep the rest to a line or
  two — restating the code, or narrating how it came to be, is what the code and git
  already do. A `///` on public API is its contract and stays (`writing-swift`)
- A problem you find outside the task is recorded, not fixed: file it as an issue with
  what `triaging-issues` asks of a body — a type label, a `path:line`, and an observable
  close condition — or, where filing is not yours to do (it is a remote write; see
  "Security and human approval"), list it in the pull request description. Never widen
  the pull request to fix it
- Keep `.githooks/pre-commit` to what is mechanically decidable (lint, the
  staged guard); a judgement call — a relaxed config, a deleted workflow, a
  lowered threshold — is weighed in PR review, not blocked by the hook.
  `changing-gates` › `.githooks/pre-commit` records why
