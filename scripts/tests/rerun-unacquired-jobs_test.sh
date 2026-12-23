#!/usr/bin/env bash
# Tests for scripts/rerun-unacquired-jobs.sh. `gh` is stubbed: each GET prints a
# fixture file from ${CASE_DIR} holding what the script's --jq filter would print,
# and every call is logged to ${STUB_BIN}/gh.log.
set -euo pipefail
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
trap cleanup_temp EXIT

SCRIPT="${REPO_ROOT}/scripts/rerun-unacquired-jobs.sh"
UNACQUIRED='The job was not acquired by Runner of type hosted even after multiple attempts'
RERUN='api --method POST repos/{owner}/{repo}/actions/runs/100/rerun-failed-jobs'

stub_gh() { # stub_gh [POST_EXIT] — fixtures: jobs, run, newest, annotations.<job id>
    : >>"${CASE_DIR}/jobs"
    stub_command gh "case \"\$*\" in
    *'/rerun-failed-jobs') exit ${1:-0} ;;
    *'/attempts/'*) cat '${CASE_DIR}/jobs' ;;
    *'/annotations '*) id=\"\${3%/annotations}\"; cat '${CASE_DIR}'/annotations.\"\${id##*/}\" ;;
    *'/actions/workflows/'*) cat '${CASE_DIR}/newest' ;;
    *'/actions/runs/'*) cat '${CASE_DIR}/run' ;;
    *) exit 3 ;;
esac"
}

job() { # job ID CONCLUSION STEPS [ANNOTATION...]
    local id="$1"
    printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"${CASE_DIR}/jobs"
    shift 3
    : >"${CASE_DIR}/annotations.${id}"
    [ $# -eq 0 ] || printf '%s\n' "$@" >"${CASE_DIR}/annotations.${id}"
}

run_is() { # run_is EVENT NEWEST_RUN_NUMBER — the run under test is run number 5
    printf '%s\t77\t5\t42\tfeature/x\n' "$1" >"${CASE_DIR}/run"
    echo "$2" >"${CASE_DIR}/newest"
}

expect_rerun() {
    assert_exit 0
    grep -qxF -- "${RERUN}" "${STUB_BIN}/gh.log" || _fail "the failed jobs were not re-run"
}

expect_kept() { # expect_kept REASON
    assert_exit 0
    assert_stdout_contains "Not re-running run 100: $1"
    ! grep -qF -- "rerun-failed-jobs" "${STUB_BIN}/gh.log" 2>/dev/null || _fail "a re-run was requested"
}

case_push_rerun() {
    job 1 cancelled 0 "${UNACQUIRED}"
    run_is push 5
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_rerun
}

case_second_attempt() {
    job 1 cancelled 0 "${UNACQUIRED}"
    job 2 cancelled 0 "${UNACQUIRED}"
    run_is push 5
    stub_gh
    capture "${SCRIPT}" 100 2
    expect_rerun
}

case_last_attempt() {
    job 1 cancelled 0 "${UNACQUIRED}"
    stub_gh
    capture "${SCRIPT}" 100 3
    expect_kept "attempt 3 of 3 was the last."
}

case_real_failure() {
    job 1 failure 8 "Process completed with exit code 1."
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "job 1 ended 'failure' after 8 step(s)"
}

case_mixed() {
    job 1 cancelled 0 "${UNACQUIRED}"
    job 2 failure 8 "Process completed with exit code 1."
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "job 2 ended 'failure'"
}

case_timed_out() {
    job 1 timed_out 4
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "job 1 ended 'timed_out'"
}

case_cancelled_mid_run() {
    job 1 cancelled 3 "${UNACQUIRED}"
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "job 1 ended 'cancelled' after 3 step(s)"
}

case_superseded() {
    job 1 cancelled 0 "Canceling since a higher priority waiting request for CI-refs/pull/1/merge exists"
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "job 1 was cancelled for another reason."
}

case_quoted_message() {
    job 1 cancelled 0 "Note: ${UNACQUIRED}"
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "job 1 was cancelled for another reason."
}

case_all_green() {
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "every job succeeded or was skipped."
}

case_pr_newest() {
    job 1 cancelled 0 "${UNACQUIRED}"
    run_is pull_request 5
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_rerun
    grep -qF -- "-f branch=feature/x" "${STUB_BIN}/gh.log" || _fail "the branch was not queried"
}

case_pr_outdated() {
    job 1 cancelled 0 "${UNACQUIRED}"
    run_is pull_request 6
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "its branch has a newer run of this workflow."
}

case_pr_unknown_head() {
    job 1 cancelled 0 "${UNACQUIRED}"
    run_is pull_request null
    stub_gh
    capture "${SCRIPT}" 100 1
    expect_kept "its branch has a newer run of this workflow."
}

case_rerun_fails() {
    job 1 cancelled 0 "${UNACQUIRED}"
    run_is push 5
    stub_gh 1
    capture "${SCRIPT}" 100 1
    assert_exit 1
    assert_stderr_contains "ERR_RERUN_GH_FAILED"
}

case_list_fails() {
    stub_command gh "exit 1"
    capture "${SCRIPT}" 100 1
    assert_exit 1
    assert_stderr_contains "ERR_RERUN_GH_FAILED"
    assert_stderr_contains "Next:"
}

case_usage() {
    capture "${SCRIPT}" 100
    assert_exit 1
    assert_stderr_contains "ERR_RERUN_USAGE"
    capture "${SCRIPT}" 100 one
    assert_exit 1
    assert_stderr_contains "ERR_RERUN_USAGE"
}

run_case "a job that never got a runner is re-run" case_push_rerun
run_case "attempt 2 may still be re-run" case_second_attempt
run_case "attempt 3 is the last" case_last_attempt
run_case "a failed job is never re-run" case_real_failure
run_case "one real failure keeps the whole run" case_mixed
run_case "a timed-out job is never re-run" case_timed_out
run_case "a job that ran a step is never re-run" case_cancelled_mid_run
run_case "a superseded job is never re-run" case_superseded
run_case "the annotation must match exactly" case_quoted_message
run_case "a green run is left alone" case_all_green
run_case "the newest pull request run is re-run" case_pr_newest
run_case "an outdated pull request run is left alone" case_pr_outdated
run_case "a pull request run with no known head is left alone" case_pr_unknown_head
run_case "a rejected re-run fails" case_rerun_fails
run_case "a failed job listing fails" case_list_fails
run_case "bad arguments fail with usage" case_usage
finish
