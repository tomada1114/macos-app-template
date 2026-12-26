# Enforcement Layers

The rules in `AGENTS.md` are enforced by these layers, from mechanical to procedural:

| Layer | Fires on | Applies to | Holds |
|---|---|---|---|
| `.githooks/pre-commit` | `git commit` | anyone who ran `just install` | `scripts/lint.sh --staged-tree` — `swiftformat --lint` and `swiftlint --strict` on the staged Swift files |
| `.swiftlint.yml`'s `no_ui_import_in_core` custom rule and `ArchitectureBoundaryTests` (`Packages/MyAppKit/Tests/MyAppCoreTests/`) | the lint rule: `git commit` (via the hook's `swiftlint --strict`), `just lint`, and CI's `lint` job; the test: `just test` and CI's `test` job | every author | `MyAppCore` imports none of SwiftUI, AppKit, UIKit, Cocoa, ApplicationServices, Carbon, or ServiceManagement, including imports with access modifiers, attributes, kind qualifiers and escaped module names — enforced twice, so removing either mechanism leaves the other. The test alone also holds the sibling boundary: `MyAppUI` and `MyAppPlatform` never import each other |
| `.swiftlint.yml`'s `no_print_in_sources` custom rule | `git commit` (via the hook's `swiftlint --strict`), `just lint`, and CI's `lint` job | every author | no `print(`, `debugPrint(`, or `NSLog(` call site under `Packages/*/Sources/` or `App/` — shipped code logs through `MyAppCore`'s `AppLog` (`os.Logger`), whose output survives an `open`-launched `.app` and is what `just logs` streams. A mention inside a comment or a string literal does not count, and test targets are exempt |
| `scripts/verify-hooks.sh` (`just install`'s last step, and `just check`'s first) | `just install` and `just check` | anyone who runs either | git resolves the hooks directory to `.githooks/` and `.githooks/pre-commit` is executable — skips under CI or the `ALLOW_MISSING_GIT_HOOKS` opt-out |
| `scripts/check-staged.sh` (the hook's "Staged guard" section; the rules live in `scripts/guard/`) | `git commit` when any change is staged, with or without a Swift file | anyone who ran `just install` | no obviously secret-shaped path (`.env*`, `.envrc.*`, `secrets/`, signing material, `Config/Local.xcconfig`, `.claude/settings.local.json`) or credential-shaped content (private-key header, GitHub token, AWS access key id, AWS secret access key next to its variable name, Anthropic or OpenAI API key, Slack token, Google API key, Stripe live key, JWT) lands in a commit; staged deletions are never inspected |
| `scripts/checks/run-all.sh` (`just check-harness`, part of `just check` before `just test`) | `just check-harness`, `just check`, and CI's `lint` job | every author | the harness's claims about itself stay true — every `just <recipe>` in `AGENTS.md` exists, every workflow has a top-level `permissions:` and every non-local `uses:` (workflows and composite actions) is pinned to a full SHA with a `# v…` comment, no workflow grants a `write` scope or a `read-all`/`write-all` shorthand at the top level (a write goes on the job that needs it, and no job takes a shorthand), every workflow triggered on `pull_request` declares a top-level `concurrency:`, and every declared group varies per run, is unique to its workflow unless it names `github.workflow`, and never cancels in progress on a `push` except through a `github.event_name` expression, every `run:` step (composite actions included) resolves to `shell: bash` (`-eo pipefail`) or opens with a `set` carrying `-e` and `pipefail`, every Dependabot entry's and Renovate's commit prefix is set to a type the PR-title check's `types` accepts and their release cooldowns are set and agree, every skill's frontmatter is exactly a matching `name` and a `description`, no `SKILL.md` sits below a skill's top directory and every skill's `description` is printable ASCII, at most 1,024 characters, and free of unquoted values a strict YAML parser rejects, the Skills table matches `.claude/skills/`, every `Bash(just <recipe>…)` rule in `.claude/settings.json` names a recipe the justfile defines, every required status-check context in `.github/rulesets/main.json` matches a job `name:` (or id) in a workflow triggered on `pull_request`, `.swiftlint.yml`'s `no_ui_import_in_core` regex and `ArchitectureBoundaryTests.forbiddenModules` ban the same modules, the gates `just check` runs and the `run:` steps of `.github/workflows/ci.yml` match in both directions apart from the reasoned exception list in `scripts/checks/just-check-matches-ci.sh`, every label an issue form, a workflow, Dependabot (including its implied `dependencies` label), Renovate, or `scripts/label-pr.sh`'s type-to-label mapping applies is declared in `.github/labels.yml` and no label is declared there twice, and `AGENTS.md`'s `## Product` section stays a `TODO:` skeleton here while `project.yml` still names the template's app-name placeholder and holds no `TODO:` marker once `scripts/bootstrap.sh` has renamed this into an app |
| `.claude/settings.json` — its only two top-level keys, `permissions` and `hooks` | every tool call Claude Code makes in this checkout | Claude Code only — a human reads nothing here | the routine local loop runs without a prompt: the `just` recipes that read, build, or test, `swift build`/`swift test`, and read-only `gh` (`gh issue view`/`list`, `gh pr view`/`list`/`checks`/`diff`, `gh run view`/`list`). Everything that writes beyond the working tree is deliberately absent from `allow` — `just labels`, `just ruleset`, `just release-prep`, `just reset-permissions`, `just install` (it writes `core.hooksPath` and installs tools), `just clean` (it deletes the generated project and the build artifacts), `git push`, `gh pr create`, `gh pr merge`, `gh issue create` — so it still stops for the sign-off "Security and human approval" asks for; `just logs` is absent for a different reason, that it streams until Ctrl-C and would hang an unattended call. `deny` refuses `git commit --no-verify`/`-n`, a force push, and an edit to `App/*.entitlements`; JSON carries no comments, so read the deny list as five groups — `--no-verify`, `-n`, `--force`/`-f`, `--force-with-lease` with and without `=<ref>`, and a `+refspec` push, each written in the leading, trailing, and mid-command position. It is a prompt policy, not a boundary: a deny rule matches the command text Claude Code writes, so another spelling — `git -C . push --force`, `bash -c '…'`, or a bundled short flag such as `git commit -anm "…"`, which no text rule can decompose — is not stopped by it, and none of this constrains a human at a shell. `hooks` holds one `PostToolUse` hook, `scripts/format-edited-file.sh`, that runs `swiftformat` on the one `.swift` file an `Edit`/`Write`/`MultiEdit` touched inside the checkout (any other path is skipped) and reports a swiftformat failure back to the agent (exit 2) instead of hiding it, a convenience that formats an agent's edit on this host only — the git hook, not it, is the gate. The file registers no plugin marketplace and enables no plugin: skills ship in-repo under `.claude/skills/` |
| CI's `lint`, `test`, and `app` jobs (`.github/workflows/ci.yml`) | push to `main` and every pull request | everyone | the full gate: `scripts/lint.sh` (format, lint, shellcheck, actionlint, typos), the script tests (`scripts/tests/run.sh`), the harness checks (`scripts/checks/run-all.sh`), tests with the coverage floor, build, UI test, and Release smoke |
| `AGENTS.md` | read at session start | every agent | everything else — the reasons behind the rules above |

These gaps are deliberate. Closing one means adding a mechanism that enforces it —
a hook, a harness check, or a CI job — and then updating its row in the table above and
removing or narrowing its bullet here:

- **`git commit --no-verify` bypasses the hook**, and nothing in this repository blocks
  it for every author. `.claude/settings.json`'s `deny` list refuses the usual spellings
  on Claude Code alone, and only as written — `git -C . commit --no-verify` or the same
  command inside `bash -c` is not matched. "Never bypass the hooks" therefore still holds
  as an instruction, and CI is the backstop — except for the staged guard, which no CI
  job reruns over a pull request's diff: GitHub push protection and secret scanning are
  the server-side layer for secrets, and `.github/workflows/gitleaks.yml` scans the full
  git history weekly with a pinned, checksum-verified gitleaks, so a secret that slipped
  past both is found after the fact rather than never.
- **Hooks are absent on a bare clone until `just install` runs**, because
  `core.hooksPath` is set by that recipe. `scripts/verify-hooks.sh` narrows this: it
  fails loudly at `just install` and `just check` time when git does not resolve the
  hooks directory to `.githooks/` or `.githooks/pre-commit` is not executable, so a
  clone whose hook silently failed to install no longer looks identical to one that
  succeeded. It does not close the gap — a contributor who runs neither `just install`
  nor `just check` still commits without hooks — so CI stays the backstop.
  `ALLOW_MISSING_GIT_HOOKS=1` opts out for an environment that genuinely cannot have
  git hooks (e.g. a read-only or sandboxed checkout); every failure names it.
- **Whether `main`'s ruleset is actually in force is invisible from the checkout.**
  The intended ruleset — PR required, checks green, no force-push or deletion — is
  defined as code in `.github/rulesets/main.json`; `just ruleset`
  (`scripts/apply-ruleset.sh`) creates or updates it via the GitHub API for whoever
  runs it as a repository admin. Nothing in the checkout verifies that it was
  actually applied to the live repository — that is visible only via
  `gh api repos/{owner}/{repo}/rulesets`, never from a git checkout. "Use this
  template" does not copy rulesets, so every repository created from this template
  still needs its own admin to run `just ruleset` once.
- **Everything in `.claude/settings.json` applies to Claude Code only.** The
  `PostToolUse` swiftformat hook formats the Swift file an agent edited on that one host; the git
  hook, not this hook, is the real gate. The `permissions` block decides which commands
  that host runs without stopping to ask, so it shapes where a human is consulted rather
  than what is possible: another agent and a human at a shell are bound by
  the instructions in `AGENTS.md` and by the gates above, not by that file.
- **Nothing runs `Tests/MyAppPlatformTests` for you.** A CI runner has no logged-in GUI
  session and cannot be granted Accessibility, Input Monitoring, or Screen Recording, so
  those tests carry `.requiresLocalMachine` and are reported as skipped in `just test`
  and in CI. That is deliberate — a skip is visible where a missing test is not — and it
  leaves the run itself procedural: a change to an adapter is expected to come with
  `just test-local` output in the PR, and review is what notices when it does not.

## What no local gate sees

Every local layer can be skipped, so these reach `main` only if CI or GitHub stops them
(the gaps above say why):

- `git commit --no-verify`, a clone where `just install` never ran, or a commit made
  outside this checkout's hooks — the pre-commit hook and staged guard never run.
- An edit made through GitHub's web UI or API, which touches no local hook.
- A secret inside a file whose path and content pattern the guard does not know.
- Any tool other than Claude Code: `.claude/settings.json` binds nothing else.
