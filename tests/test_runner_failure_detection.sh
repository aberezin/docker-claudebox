#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# The single-quoted strings are literal patterns; _test_outcome is stubbed for
# test.sh's own case block, which shellcheck can't see calling it (SC2317 in 0.9.0, SC2329 in 0.12.0).
# shellcheck disable=SC2015,SC2016,SC2317,SC2329
# #144: test.sh counts a test as failed when it prints a FAIL line, whichever
# form the file uses.
#
# WHY: test.sh's backstop exists because a shell function returns the status of
# its LAST command, so a trailing `rm -rf "$tmpdir"` masks a failed assertion
# above it and a visibly-failing test is counted as PASSED (#63). The comment
# on it says it "keeps working for tests written later, rather than depending
# on every author remembering `|| return 1`" — but it greped `FAIL:` with a
# colon, and 28 of 35 test files print `  FAIL $1` without one. So the backstop
# covered 7 files and every other author was back to remembering (Arfy, #144).
#
# A change to a failure DETECTOR cannot be verified by "the suite still
# passes": that exercises only the pass path. This runs the real _test_outcome,
# extracted from test.sh between its markers, over synthetic logs — including
# the ones that must NOT count as failures.

_RFD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_runner_failure_detection() {
local REPO="$_RFD_DIR/.."
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- test.sh: the FAIL backstop catches every reporter form (#144) ---"

local tmp; tmp="$(mktemp -d)"
local fn="$tmp/fn.sh"
sed -n '/^# >>> test_outcome/,/^# <<< test_outcome/p' "$REPO/test.sh" > "$fn"
if ! grep -q '^_test_outcome()' "$fn"; then
    bad "_test_outcome not found between the markers in test.sh: the cases below would test nothing"
    rm -rf "$tmp"; echo "  runner failure detection: $PASS passed, $FAIL failed"; return 1
fi
# shellcheck disable=SC1090
. "$fn"

# verdict <expected> <rc> <log line…>
local n=0
verdict() {
    local want="$1" rc="$2"; shift 2
    local log="$tmp/log.$((n++))"
    printf '%s\n' "$@" > "$log"
    local got; got="$(_test_outcome "$rc" "$log")"
    [ "$got" = "$want" ] && ok "$want: rc=$rc, log: $*" \
        || bad "expected $want, got $got — rc=$rc, log: $*"
}

# ── the pass path ────────────────────────────────────────────────────────────
verdict pass 0 "  ok   everything fine" "  thing: 3 passed, 0 failed"

# ── rc alone still fails a test ──────────────────────────────────────────────
verdict fail 1 "  ok   everything fine"

# ── the colon form, which already worked (common.sh's assert_*) ──────────────
verdict fail 0 "  FAIL: name: expected 'a', got 'b'"

# ── the form 28 of 35 files use, and the whole point of #144 ────────────────
verdict fail 0 "  FAIL no report file"
verdict fail 0 "	FAIL tab-indented reporter"
verdict fail 0 "FAIL unindented reporter"

# ── and it fails even when the function returned 0: the #63 masking case ────
verdict fail 0 "  ok   first assertion" "  FAIL second assertion" "  thing: 1 passed, 1 failed"

# ── things that must NOT count as failures ───────────────────────────────────
# The ^ anchor: a test may print the word mid-line while passing.
verdict pass 0 "  ok   expected FAIL for a bad input"
verdict pass 0 "  ok   self-test: flags  x || true"
# FAILED is narration, not a reporter: the char after FAIL must be : or space.
# "FAILED to" must not read as a FAIL assertion. Paired with an ok line so this
# case tests the FAIL boundary ALONE: on its own the log asserts nothing, which
# since #171 is a skip, and the two concerns would otherwise be entangled.
verdict pass 0 "  ok   the real assertion" "  FAILED to reach the host, retrying"
verdict skip 0 "  FAILED to reach the host, retrying"
verdict pass 0 "  ok   0 FAILures"
# An empty log from a test that returned 0 is a pass, not a false alarm.
: > "$tmp/empty"
# An empty log used to be a pass. It is a SKIP now: rc 0 with not one assertion
# means the test verified nothing, and calling that a pass is #171 exactly. The
# original point of this case still holds — an empty log is not a FAILURE — so
# what changed is pass→skip, not pass→fail.
[ "$(_test_outcome 0 "$tmp/empty")" = skip ] && ok "skip: rc=0 with an empty log asserted nothing" \
    || bad "empty log is '$(_test_outcome 0 "$tmp/empty")'; expected skip (#171)"

# --- the three-state contract (#171) ---
# A test that skips itself for a missing tool returns 0 and prints no assertion.
verdict skip 0 "  SKIP cron slug mirror: needs python3 and bun (have bun=no)" "  cron slug mirror: 0 passed, 0 failed (skipped)"
# Both reporter forms are assertions: "  ok   x" (self-contained) and "  OK: x"
# (common.sh's assert_* helpers). A detector that knew only one would report
# every assert_eq-based test as having asserted nothing.
verdict pass 0 "  OK: assert_eq style"
verdict pass 0 "  ok   plain style"
# A test that skips SOME cases but asserts others is a pass, not a skip: it did
# verify something, and the skip lines stay visible in its own output.
verdict pass 0 "  SKIP one case: needs sudo" "  ok   the other case"
# Skip never outranks a real failure.
verdict fail 0 "  SKIP needs bun" "  FAIL: something broke"
verdict fail 1 "  SKIP needs bun"
# The runner must own the three names it branches on.
grep -qE 'skip\)' "$REPO/test.sh" && ok "test.sh branches on the skip outcome" \
    || bad "test.sh ignores 'skip', so a skipped test is counted as something else"
grep -q 'passed, \$FAILED failed, \$SKIPPED skipped' "$REPO/test.sh" \
    && ok "the results line reports the skip count" || bad "the results line has no skip column"
grep -q 'asserted nothing:\$SKIPPED_NAMES' "$REPO/test.sh" \
    && ok "skipped tests are named, not just counted" || bad "a skip count with no names says nothing actionable"
# An outcome the runner has no arm for must never read as coverage: run the real
# case block with a _test_outcome that invents a fourth state, and with "pass"
# as the control that the block still counts one.
local arms="$tmp/arms.sh"
sed -n '/^    case "\$(_test_outcome /,/^    esac/p' "$REPO/test.sh" > "$arms"
count_for() (   # $1 = the outcome to feed it; echoes PASSED/FAILED/SKIPPED
    OUTCOME="$1"
    _test_outcome() { echo "$OUTCOME"; }
    # shellcheck disable=SC2030,SC2034  # read by the sourced case block
    PASSED=0 FAILED=0 SKIPPED=0 SKIPPED_NAMES="" t=x rc_first=0 log_file=/dev/null
    # shellcheck disable=SC1090
    . "$arms" >/dev/null
    echo "$PASSED/$FAILED/$SKIPPED"
)
[ "$(count_for pass)" = 1/0/0 ] && ok "the runner counts a pass as a pass" || bad "pass counted as $(count_for pass)"
[ "$(count_for newstate)" = 0/1/0 ] && ok "an outcome with no arm counts as FAILED, never as a pass" \
    || bad "an unknown outcome counted as $(count_for newstate) (passed/failed/skipped)"

# ── the regression this replaces: the old pattern missed the common form ────
grep -qE '\^\[\[:space:\]\]\*FAIL\[: \]' "$REPO/test.sh" \
    && ok "test.sh greps FAIL[: ], so every reporter form is covered" \
    || bad "test.sh no longer greps FAIL[: ]: the backstop is back to covering only the colon form"

rm -rf "$tmp"
echo "  runner failure detection: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_runner_failure_detection)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_runner_failure_detection
fi
