# shellcheck shell=sh
# Sourced by test and build commands. No git checkout required.
# ERR_JOBS_INVALID: reject malformed counts before starting any work.
if [ "${CI:-}" = true ] && [ -z "${DEV_JOBS+x}" ]; then
    JOB_LIMIT=""
else
    JOB_LIMIT=${DEV_JOBS-3}
    case "${JOB_LIMIT}" in
        [1-9]|[1-9][0-9]) ;;
        *)
            echo "ERR_JOBS_INVALID: invalid DEV_JOBS" >&2
            echo "Expected: an integer from 1 to 99" >&2
            echo "Actual: DEV_JOBS is empty, malformed or out of range" >&2
            echo "Next: unset DEV_JOBS or try DEV_JOBS=1 just test" >&2
            exit 1
            ;;
    esac
fi

run_swift_tests() {
    if [ "${JOB_LIMIT}" = 1 ]; then
        set -- --no-parallel "$@"
    fi
    if [ -n "${JOB_LIMIT}" ]; then
        set -- --jobs "${JOB_LIMIT}" "$@"
    fi
    swift test "$@"
}

run_xcodebuild() {
    if [ -n "${JOB_LIMIT}" ]; then
        set -- -jobs "${JOB_LIMIT}" "$@"
    fi
    xcodebuild "$@"
}
