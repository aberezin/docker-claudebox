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

# The detector is sweep_docker_hits() in tests/sweep-detect.sh. It is sourced from
# there, never from common.sh: common.sh exits without a token (common.sh:33), and
# a check about which tests need Docker must not need a credential to run. The
# library also can't live in a tests/test_*.sh file, because naming the tokens it
# matches would make that file match them, and case 5 asserts that no swept file
# does (#168, Bear's review).
# shellcheck source=tests/sweep-detect.sh
. "$_SX_DIR/sweep-detect.sh"
_sx_hits() { sweep_docker_hits "$1"; }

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

local f swept=0 excused=""
for f in "$REPO"/tests/test_*.sh; do
    b="$(basename "$f")"
    case " $CONTAINER_FILES " in *" $b "*) continue ;; esac
    swept=$((swept + 1))
    n="$(_sx_hits "$f")"
    [ "$n" -eq 0 ] && continue
    # It drives Docker. That is allowed in the sweep only with a stated reason.
    if [ -n "$(sweep_ok_reason "$f")" ]; then excused="$excused $b"; else wrongly_swept="$wrongly_swept $b"; fi
done
[ -z "$wrongly_swept" ] \
    && ok "every swept file that drives Docker says why ($swept swept,${excused:- none} excused)" \
    || bad "swept and drives Docker with no '# sweep-ok:' reason:$wrongly_swept"

# The excuse must be a reason, not a bare marker: an empty one is how this
# becomes a rubber stamp.
local bad_excuse=""
for b in $excused; do
    case "$(sweep_ok_reason "$REPO/tests/$b")" in
        ?????????*) ;;
        *) bad_excuse="$bad_excuse $b" ;;
    esac
done
[ -z "$bad_excuse" ] && ok "each '# sweep-ok:' carries an actual reason" \
    || bad "'# sweep-ok:' with no usable reason:$bad_excuse"

# ── 4. The two sets account for every test file, exactly once ─────────────────
local all; all="$(ls "$REPO"/tests/test_*.sh | wc -l | tr -d ' ')"
[ "$((swept + listed))" -eq "$all" ] \
    && ok "swept + excluded = every tests/test_*.sh ($swept + $listed = $all)" \
    || bad "$swept swept + $listed excluded != $all files: a file is in neither set or in both"

# ── 5. The detector itself, since a blind one is what hid #168 ────────────────
# Each of these ran Docker and read ZERO under the first, anchored pattern
# (Bear's table). They are the regression set: if the detector narrows again,
# one of them goes red rather than a real test quietly leaving the sweep.
local form
for form in 'docker run x' 'out="$''(docker ps)"' 'echo a; docker rm x' \
            'if docker run x; then' '! docker ps' 'timeout 60 docker run x' \
            'DOCKER_HOST=x docker ps' 'xargs docker rm' 'n=${#a}; docker run x' \
            '-e "K=$ANTHROPIC_''API_KEY"' '-e "K=$CLAUDE_CODE_''OAUTH_TOKEN"'; do
    printf '%s\n' "$form" > "$tmp/form.sh"
    [ "$(_sx_hits "$tmp/form.sh")" -gt 0 ] \
        && ok "detects: $form" \
        || bad "MISSED a real invocation, so a container test could sit in the sweep unseen: $form"
done

# And prose must not count, which is the blind spot that hid #168: the file that
# started it mentions docker only in a comment. A detector that counts prose
# passes that file, and one that counts assertion text flags every test that
# merely talks about docker — including this one.
for form in '# docker run --rm -it thing' 'echo "see docker build"' \
            "echo 'docker ps -a'" 'foo bar   # docker compose up' \
            'fix="make build-minimal"'; do
    printf '%s\n' "$form" > "$tmp/form.sh"
    [ "$(_sx_hits "$tmp/form.sh")" -eq 0 ] \
        && ok "ignores prose: $form" \
        || bad "counts prose, so a misfiled name passes and every mention needs an excuse: $form"
done

# Built by concatenation on purpose: with the literal token in it, this file
# would match itself and case 3 would fire on its own fixtures. Not writing it
# beats teaching the check an exception for its own text (#155).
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
