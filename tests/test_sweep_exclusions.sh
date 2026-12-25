#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# #168: the release gate's sweep excludes a list of test files. Nothing checked
# that the list was the set it claims to be.
#
# WHY: docs/versioning.md step 2.3 sweeps every docker-free test by subtracting a
# hardcoded list from tests/test_*.sh. The list named
# test_entrypoint_sidecar_warning.sh, which needs no container at all — 71 lines,
# no docker, no image, no token; its one `docker` match is a comment explaining
# why the behaviour matters. It was on the list by name association with
# test_entrypoint.sh. So every macOS gate ran a quietly smaller population than it
# reported, and the file passes, so nothing went red.
#
# test_shell_tests_registered.sh (#140) guarantees the ALL_TESTS scrape sees every
# FILE, which is what makes the sweep enumerate the runner's population. Nothing
# checked the set the sweep then SUBTRACTS. This closes that from the other side:
# a name on the list that doesn't launch a container is red, and so is a file that
# launches one without being on it.
#
# The detector deliberately only VALIDATES the list; it does not compute it. A
# heuristic that decided the population would reshape the sweep silently the day
# it misread a file — the same failure with an extra step. An explicit list that
# goes red when it drifts leaves a human to look.

_SX_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_sweep_exclusions() {
local REPO="$_SX_DIR/.."
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- the sweep's exclusion list is the set that really needs a container (#168) ---"

local tmp; tmp="$(mktemp -d)"

# The detector is container_test_hits() in tests/common.sh, defined there rather
# than here because naming the tokens it matches would make THIS file match them,
# and case 5 below asserts that no swept test file does. Standalone runs need it
# sourced; under test.sh common.sh is already in scope.
if ! declare -F container_test_hits >/dev/null 2>&1; then
    # shellcheck disable=SC1091
    . "$_SX_DIR/common.sh"
fi
_sx_hits() { container_test_hits "$1"; }

# ── 1. The list, read from the doc that the gate is copy-pasted from ──────────
local blk="$tmp/list.sh"
awk '/# >>> sweep_exclusions/,/# <<< sweep_exclusions/' "$REPO/docs/versioning.md" \
    | sed 's/^[[:space:]]*//' > "$blk"
# shellcheck disable=SC1090
. "$blk" 2>/dev/null
local listed; listed="$(printf '%s\n' ${CONTAINER_FILES:-} | grep -cE '^test_.*\.sh$' || true)"
if [ "${listed:-0}" -lt 2 ]; then
    bad "no CONTAINER_FILES list between the markers in docs/versioning.md: every case below would test nothing"
    rm -rf "$tmp"; echo "  sweep exclusions: $PASS passed, $FAIL failed"; return 1
fi
ok "the exclusion list extracts from docs/versioning.md ($listed files)"

# ── 2. Every listed name is a real file, and listed once ──────────────────────
local missing="" b
for b in $CONTAINER_FILES; do
    [ -f "$REPO/tests/$b" ] || missing="$missing $b"
done
[ -z "$missing" ] && ok "every listed name is a file under tests/" \
    || bad "listed but absent (a typo excludes nothing and is invisible):$missing"

local dupes; dupes="$(printf '%s\n' $CONTAINER_FILES | sort | uniq -d | tr '\n' ' ')"
[ -z "${dupes// /}" ] && ok "no name is listed twice" || bad "listed twice: $dupes"

# ── 3. Both directions, against what the files actually do ────────────────────
local wrongly_listed="" wrongly_swept="" n
for b in $CONTAINER_FILES; do
    [ -f "$REPO/tests/$b" ] || continue
    n="$(_sx_hits "$REPO/tests/$b")"
    [ "$n" -gt 0 ] || wrongly_listed="$wrongly_listed $b"
done
[ -z "$wrongly_listed" ] \
    && ok "every excluded file really launches a container or needs the token" \
    || bad "excluded but needs no container, so the sweep is smaller than it reports:$wrongly_listed (#168)"

local f swept=0
for f in "$REPO"/tests/test_*.sh; do
    b="$(basename "$f")"
    case " $CONTAINER_FILES " in *" $b "*) continue ;; esac
    swept=$((swept + 1))
    n="$(_sx_hits "$f")"
    [ "$n" -eq 0 ] || wrongly_swept="$wrongly_swept $b"
done
[ -z "$wrongly_swept" ] \
    && ok "no swept file launches a container (the sweep stays docker-free: $swept files)" \
    || bad "swept but launches a container, so the macOS sweep would try to run it:$wrongly_swept"

# ── 4. The two sets account for every test file, exactly once ─────────────────
local all; all="$(ls "$REPO"/tests/test_*.sh | wc -l | tr -d ' ')"
[ "$((swept + listed))" -eq "$all" ] \
    && ok "swept + excluded = every tests/test_*.sh ($swept + $listed = $all)" \
    || bad "$swept swept + $listed excluded != $all files: a file is in neither set or in both"

# ── 5. The detector itself, since a blind one is what hid #168 ────────────────
# Every way the motivating file mentioned docker, and nothing it did.
{
    echo '# docker run --rm -it thing'
    echo '#   docker build -t x .'
    echo 'echo "the name is fixed at '"'"'docker run'"'"'"   # docker compose up'
    echo 'printf "%s\n" "see docker build"'
} > "$tmp/comments_only.sh"
[ "$(_sx_hits "$tmp/comments_only.sh")" -eq 0 ] \
    && ok "control: docker in comments and strings only reads as 0 (the #168 blind spot)" \
    || bad "control: the detector counts prose, so it would pass a misfiled name"

{ echo 'set -u'; echo 'docker ps -a >/dev/null'; } > "$tmp/real.sh"
[ "$(_sx_hits "$tmp/real.sh")" -gt 0 ] \
    && ok "control: a real docker invocation reads as >0" \
    || bad "control: the detector misses a real docker call, so it can't police the list"

# Built by concatenation on purpose: if this file held the literal token, the
# detector would be right to count THIS file, and the honest fix is not to write
# it rather than to teach the check an exception for its own fixtures (#155).
printf 'start%scontainer "$IMAGE"\n' _ > "$tmp/helper.sh"
[ "$(_sx_hits "$tmp/helper.sh")" -gt 0 ] \
    && ok "control: common.sh's container launcher counts too" \
    || bad "control: the container launcher is missed"

rm -rf "$tmp"
echo "  sweep exclusions: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_sweep_exclusions)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_sweep_exclusions
fi
