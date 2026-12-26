#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# shellcheck disable=SC1091
source "$SCRIPT_DIR/tests/common.sh"

# shellcheck disable=SC1090
for f in "$SCRIPT_DIR"/tests/test_*.sh; do
    source "$f"
done

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
    usage
    exit 0
fi

TESTS_TO_RUN=("${@}")
if [ ${#TESTS_TO_RUN[@]} -eq 0 ]; then
    TESTS_TO_RUN=("${ALL_TESTS[@]}")
fi

for t in "${TESTS_TO_RUN[@]}"; do
    if ! declare -f "$t" >/dev/null 2>&1; then
        echo "unknown test: $t"
        echo ""
        usage
        exit 1
    fi
done

# >>> test_outcome (#144) -- tests/test_runner_failure_detection.sh runs this block
# A test passes only if it BOTH returned 0 AND printed no FAIL line.
#
# Return code alone is not sufficient: a shell function exits with the status
# of its LAST command, so a trailing cleanup line masks a failed assertion
# above it —
#
#     assert_eq "$owner" "$host_uid" "..."   # prints FAIL, returns 1
#     rm -rf "$tmpdir"                       # returns 0  <- function returns 0
#
# the runner then counts a visibly-failing test as PASSED. Bear caught this on
# #63 (test_entrypoint_workspace_ownership, docker backend). At least 11 tests
# end with cleanup after their last assert, so this was never one test's bug.
#
# Checking the log closes the whole class at once and keeps working for tests
# written later, rather than depending on every author remembering
# `|| return 1`. It is also the same rule this suite is being fixed to
# enforce elsewhere: a failure must not be silently discarded.
#
# #144: the pattern was `FAIL:` with the colon, and most test files print
# `  FAIL $1` without one — so the backstop covered 7 of 35 files and the rest
# were back to resting on the rc, which is the thing this exists to stop being
# necessary. `FAIL[: ]` covers every file. The rule's edges, pinned by the test:
#   * the `^` anchor matters — a test may legitimately print the word mid-line
#     ("expected FAIL for bad input"), and that is not a failure;
#   * `FAILED` is deliberately NOT matched (the character after FAIL must be a
#     colon or a space), so narration like "  FAILED to reach the host" doesn't
#     fail a passing test. A reporter that wants to be caught prints FAIL: or
#     FAIL followed by a space.
_test_outcome() {   # $1 = the test's own rc, $2 = its log file; echoes pass|fail|skip
    if [ "$1" -ne 0 ] || grep -qE "^[[:space:]]*FAIL[: ]" "$2"; then
        echo fail
    elif ! grep -qE "^[[:space:]]*(ok|OK)[: ]" "$2"; then
        # rc 0, no FAIL, and not one assertion: this test asserted NOTHING. It was
        # counted as a pass, so a test that skipped itself -- for a missing bun, an
        # absent docker daemon, a uid it couldn't get -- was reported as coverage
        # it never provided (#171). Both reporter forms count: the self-contained
        # tests print "  ok   name", common.sh's assert_* helpers print "  OK: name",
        # and a detector that knew only one would call every assert_eq-based test
        # empty.
        echo skip
    else
        echo pass
    fi
}
# <<< test_outcome

trap cleanup EXIT
setup

# Per-test logs: stdout+stderr of every test goes to tests/logs/<testname>.log
# (overwritten each run). The new e2e tests also dump container logs into this
# dir so a failure has all the evidence in one place.
export TEST_LOG_DIR="$SCRIPT_DIR/tests/logs"
mkdir -p "$TEST_LOG_DIR"

echo ""
echo "=== running ${#TESTS_TO_RUN[@]} test(s) ==="
echo "    per-test logs: $TEST_LOG_DIR/<testname>.log"
echo ""

FAILED=0
PASSED=0
SKIPPED=0
SKIPPED_NAMES=""

for t in "${TESTS_TO_RUN[@]}"; do
    echo "--- $t ---"
    test_setup
    log_file="$TEST_LOG_DIR/$t.log"
    : > "$log_file"   # truncate for this run
    # Run the test, tee its output into the per-test log, recover the test's
    # own exit code (not tee's) via PIPESTATUS. The `if` form exempts the
    # pipeline from `set -e` so a failing test doesn't kill the runner.
    if $t 2>&1 | tee "$log_file"; then
        rc_first=0
    else
        rc_first=${PIPESTATUS[0]}
    fi
    case "$(_test_outcome "$rc_first" "$log_file")" in
        fail)
            FAILED=$((FAILED + 1))
            [ "$rc_first" -eq 0 ] && echo "  ^^ counted FAILED: assertion failed but the test function returned 0"
            ;;
        skip)
            SKIPPED=$((SKIPPED + 1))
            SKIPPED_NAMES="$SKIPPED_NAMES $t"
            echo "  ^^ counted SKIPPED: returned 0 without asserting anything — this test verified NOTHING"
            ;;
        pass)
            PASSED=$((PASSED + 1))
            ;;
        *)  # an outcome nobody added an arm for is never coverage (#171)
            FAILED=$((FAILED + 1))
            echo "  ^^ counted FAILED: _test_outcome returned a value the runner doesn't know"
            ;;
    esac
    test_teardown
done

echo ""
echo "=== results: $PASSED passed, $FAILED failed, $SKIPPED skipped ==="
if [ "$SKIPPED" -gt 0 ]; then
    # Named, because "3 skipped" doesn't tell you what went unverified. A skip is
    # not a failure and does not fail the suite -- but a release gate run with any
    # skips is not a clean sweep, and the gate's report says which (#171).
    echo "    asserted nothing:$SKIPPED_NAMES"
fi

if [ "$FAILED" -gt 0 ]; then
    exit 1
fi
