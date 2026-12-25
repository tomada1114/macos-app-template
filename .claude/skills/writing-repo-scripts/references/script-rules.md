# Script Rules

Every script under `scripts/` follows these rules, whoever writes it
(`scripts/tests/lib.sh`, `scripts/checks/lib.sh`, and the `scripts/guard/*.sh`
libraries are sourced, so they carry no shebang or `set` line of their own). The
reasons behind them, with worked examples, are in [SKILL.md](../SKILL.md):

- `#!/usr/bin/env bash` and `set -euo pipefail`, and bash 3.2-compatible (macOS
  `/bin/bash`): no associative arrays, no `mapfile`/`readarray`, no `${var,,}`, and no
  `"${arr[@]}"` on a possibly empty array under `set -u` (use `${arr[@]+"${arr[@]}"}`).
  Under `pipefail`, never pipe into a reader that exits early (`grep -q`, `head`): feed
  it a here-string, `grep -qxF -- "${x}" <<<"${list}"`.
- `shellcheck`-clean — `scripts/lint.sh` checks every tracked `*.sh`.
- Pinned tools are called by bare name; the caller provides PATH (`mise exec -- …`
  locally and in `just` recipes, `jdx/mise-action` in CI). Beyond that, assume only
  `git` and POSIX utilities, and no GNU- or BSD-only flag (`sed -i`, `readlink -f`,
  `mktemp -t`) — the scripts run on macOS and on CI's Ubuntu. A script whose job is
  a GitHub write (`scripts/sync-labels.sh`, `scripts/apply-ruleset.sh`) may also
  depend on `gh`: like `git`, it is assumed on PATH rather than routed through
  `mise exec --`, since it is not a mise tool (see `mise.toml`) — its tests stub it
  out, so `just check` never needs the real binary.
- Failure contract: the first stderr line is `ERR_<STAGE>_<WHAT>: <what failed>`, then
  `Expected:`, `Actual:`, and `Next:` lines (the next safe command); exit 1. List the
  codes in the script's header comment. Never print a secret value.
- Never assume the checkout is the only repository on the machine. A script that
  enumerates or rewrites tracked files refuses to run outside a git work tree (the
  `scripts/bootstrap.sh` pattern); a check that is meaningless outside one skips with a
  one-line notice instead. Each script's header states which it does.
- Every script directly under `scripts/` has a test file `scripts/tests/<script-name>_test.sh`
  built on `scripts/tests/lib.sh`, and `scripts/tests/run.sh` (`just test-scripts`,
  part of `just check` and CI's lint job) runs them all — concurrently, so a test file
  must share no state with any other: its own throwaway repository or temp directory,
  its own stubs, and only read-only use of the checkout. The runner itself is covered
  by `scripts/tests/run_test.sh`. A test works in a throwaway
  repository or temp directory, never the real checkout, and fakes external commands
  with `stub_command`. A sourced library under `scripts/guard/` gets its own test file
  too, `scripts/tests/guard-<library>_test.sh` (`guard-paths_test.sh`,
  `guard-credentials_test.sh`). The harness checks under `scripts/checks/`, their
  runner `run-all.sh`, and their sourced `lib.sh` share one test file,
  `scripts/tests/checks_test.sh`, which builds a fixture tree per failure mode and
  points each check at it with `--root`. Known exceptions, each with its reason:
  `bootstrap.sh` (exercised end to end by CI's `bootstrap-smoke` job); `coverage.sh`,
  `smoke_launch.sh`, and `package_dmg.sh` (need Xcode and a build; exercised by the
  `test`, `app`, and `release` jobs) — `coverage.sh` still has a partial test file,
  `scripts/tests/coverage_test.sh`, which stubs `swift` to cover its rejection of the
  removed environment override and its line- and function-floor comparisons, but not
  a real coverage run.
  `bootstrap.sh` also predates the failure contract and does not follow it yet, and
  neither does `coverage.sh`'s below-the-line-floor failure (its function-floor
  failure, `ERR_COVERAGE_FUNCTIONS_BELOW_FLOOR`, does).
