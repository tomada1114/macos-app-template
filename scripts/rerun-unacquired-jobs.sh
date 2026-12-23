#!/usr/bin/env bash
# Re-runs a workflow run's failed jobs when GitHub never gave them a runner. Such a
# job ends `cancelled` after about 15 minutes with no step run, which blocks a
# required check although nothing was tested. Run by
# .github/workflows/rerun-unacquired-jobs.yml from a checkout of the default branch.
#
#   scripts/rerun-unacquired-jobs.sh RUN_ID RUN_ATTEMPT
#
# It re-runs only when every job of that attempt that did not succeed or skip is one
# that never got a runner: `cancelled`, zero steps, and GitHub's own failure
# annotation saying so. One job that ran and failed, timed out, or was cancelled for
# another reason keeps the whole run as it is, because GitHub's "re-run failed jobs"
# would run that one again too. Attempt 3 is the last: nothing re-runs it.
#
# A pull request run is also left alone when its branch has a newer run of the same
# workflow: re-running the old one would join its concurrency group and cancel the
# newer run.
#
# `gh` comes from the caller's PATH, authenticated, with GH_REPO or a git remote
# naming the repository. Git work tree: not required.
#
# Errors (each followed by Expected:/Actual:/Next: lines, exit 1):
#   ERR_RERUN_USAGE      wrong arguments
#   ERR_RERUN_GH_FAILED  a GitHub API call failed, so nothing was decided or re-run
set -euo pipefail

USAGE='usage: scripts/rerun-unacquired-jobs.sh RUN_ID RUN_ATTEMPT'
MAX_ATTEMPTS=3
UNACQUIRED='The job was not acquired by Runner of type hosted even after multiple attempts'
REPO_API='repos/{owner}/{repo}'

fail() { # fail <code> <what failed> <expected> <actual> <next>
    echo "$1: $2" >&2
    echo "Expected: $3" >&2
    echo "Actual: $4" >&2
    echo "Next: $5" >&2
    exit 1
}

gh_failed() { # gh_failed <what failed>
    fail ERR_RERUN_GH_FAILED "$1" "gh api to succeed" "gh exited non-zero" \
        "check the token's permissions and GH_REPO, then re-run the failed jobs by hand if needed"
}

keep() { # keep <reason>
    echo "Not re-running run ${RUN_ID}: $1"
    exit 0
}

[ $# -eq 2 ] || fail ERR_RERUN_USAGE "expected a run id and an attempt number" "2 arguments" "$# argument(s)" "${USAGE}"
RUN_ID="$1"
ATTEMPT="$2"
for value in "${RUN_ID}" "${ATTEMPT}"; do
    case "${value}" in
        '' | *[!0-9]*) fail ERR_RERUN_USAGE "argument is not a number" "digits only" "'${value}'" "${USAGE}" ;;
    esac
done

[ "${ATTEMPT}" -lt "${MAX_ATTEMPTS}" ] || keep "attempt ${ATTEMPT} of ${MAX_ATTEMPTS} was the last."

jobs=$(gh api --paginate "${REPO_API}/actions/runs/${RUN_ID}/attempts/${ATTEMPT}/jobs?per_page=100" \
    --jq '.jobs[] | select(.conclusion != "success" and .conclusion != "skipped")
        | [.id, (.conclusion // "none"), (.steps // [] | length)] | @tsv') ||
    gh_failed "could not list the jobs of run ${RUN_ID} attempt ${ATTEMPT}"
[ -n "${jobs}" ] || keep "every job succeeded or was skipped."

while IFS=$'\t' read -r job_id conclusion steps; do
    [ "${conclusion}" = cancelled ] && [ "${steps}" = 0 ] ||
        keep "job ${job_id} ended '${conclusion}' after ${steps} step(s), a result of its own."
    messages=$(gh api --paginate "${REPO_API}/check-runs/${job_id}/annotations" \
        --jq '.[] | select(.annotation_level == "failure") | .message') ||
        gh_failed "could not read the annotations of job ${job_id}"
    grep -qxF -- "${UNACQUIRED}" <<<"${messages}" ||
        keep "job ${job_id} was cancelled for another reason."
done <<<"${jobs}"

run=$(gh api "${REPO_API}/actions/runs/${RUN_ID}" \
    --jq '[.event, .workflow_id, .run_number, (.head_repository.id // 0), .head_branch] | @tsv') ||
    gh_failed "could not read run ${RUN_ID}"
IFS=$'\t' read -r event workflow_id run_number head_repo_id head_branch <<<"${run}"

if [ "${event}" = pull_request ]; then
    # The branch name is a contributor's text: it travels as a request field only.
    newest=$(gh api --method GET "${REPO_API}/actions/workflows/${workflow_id}/runs" \
        -f event=pull_request -f branch="${head_branch}" -f per_page=100 \
        --jq "[.workflow_runs[] | select(.head_repository.id == ${head_repo_id}) | .run_number] | max") ||
        gh_failed "could not list the runs of workflow ${workflow_id}"
    [ "${newest}" = "${run_number}" ] || keep "its branch has a newer run of this workflow."
fi

gh api --method POST "${REPO_API}/actions/runs/${RUN_ID}/rerun-failed-jobs" >/dev/null ||
    gh_failed "could not re-run the failed jobs of run ${RUN_ID}"
echo "::notice::Re-running the jobs of run ${RUN_ID} that never got a runner (after attempt ${ATTEMPT} of ${MAX_ATTEMPTS})."
