#!/usr/bin/env bash
# Both tool invocations are stubs. No Xcode, package or git checkout required.
set -euo pipefail
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
trap cleanup_temp EXIT

unset DEV_JOBS CI
JOBS_SRC="${REPO_ROOT}/scripts/dev-jobs.sh"

invoke_tools() (
    # shellcheck source=scripts/dev-jobs.sh
    . "${JOBS_SRC}"
    run_swift_tests --filter "two words"
    run_xcodebuild build
)

check_tools() {
    stub_command swift 'exit 0'
    stub_command xcodebuild 'exit 0'
    capture invoke_tools
    assert_exit 0
    grep -qxF "test $1--filter two words" "${STUB_BIN}/swift.log" || _fail "wrong Swift flags"
    grep -qxF -- "$2build" "${STUB_BIN}/xcodebuild.log" || _fail "wrong Xcode flags"
}

case_default() { check_tools '--jobs 3 ' '-jobs 3 '; }
case_serial() { DEV_JOBS=1 check_tools '--jobs 1 --no-parallel ' '-jobs 1 '; }
case_ci() { CI=true check_tools '' ''; }
case_override() { CI=true DEV_JOBS=5 check_tools '--jobs 5 ' '-jobs 5 '; }
case_invalid() {
    local value
    for value in '' 0 01 -1 100 '1+1' '2 --skip-build'; do
        capture env DEV_JOBS="${value}" "${BASH}" -eu "${JOBS_SRC}"
        assert_exit 1
        head -n 1 "${CASE_DIR}/stderr" | grep -q '^ERR_JOBS_INVALID: ' || _fail "invalid budget accepted"
        assert_stderr_contains "Expected:"
        assert_stderr_contains "Actual:"
        assert_stderr_contains "Next:"
    done
}

run_case "local builds default to three jobs" case_default
run_case "one job serializes Swift tests too" case_serial
run_case "CI keeps its tool defaults" case_ci
run_case "explicit jobs take precedence in CI" case_override
run_case "malformed job counts fail before reaching a tool" case_invalid
finish
