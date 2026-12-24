#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# The single-quoted patterns are literal Dockerfile text, not expansions.
# shellcheck disable=SC2015,SC2016
# #157: the Dockerfile's claude CLI install fails at its own step, with the
# installer's own message.
#
# WHY: the step was `curl … | bash -s -- $CLAUDE_VERSION && claude install
# --yes 2>/dev/null || true`. `a && b || true` swallows a failure of either
# command, so on 2026-12-18 a download that stalled for 778s "succeeded" with
# no CLI installed, and the build died later on `cp .claude.json`, whose error
# points at the wrong cause. Verified both ways with a real build: with
# CLAUDE_VERSION=0.0.0-bogus the old step fails three steps later on
# `claude --version` (exit 127); the new one fails at the install step with
# "Couldn't install Claude Code … Request failed with status code 404".
#
# Docker-free: reads the claude-cli stage out of the Dockerfile and checks the
# install RUN's shape. The behaviour itself is checked by a real build at the
# install gate, which every Dockerfile change needs anyway.

_DCI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_dockerfile_cli_install() {
local DF="$_DCI_DIR/../Dockerfile"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- Dockerfile: the claude CLI install fails at its own step (#157) ---"

# The claude-cli stage, from its FROM to the next FROM.
local stage
stage="$(awk '/^FROM .* AS claude-cli$/{f=1; print; next} f && /^FROM /{exit} f' "$DF")"
# The install RUN: from the RUN line naming install.sh, joined across its
# backslash continuations.
local run
run="$(printf '%s\n' "$stage" | awk '/^RUN .*/{r=""} /^RUN /{c=1} c{r=r $0 "\n"} c && !/\\$/{if (r ~ /install\.sh/) {printf "%s", r; exit} c=0; r=""}')"
if [ -z "$stage" ] || [ -z "$run" ]; then
    bad "couldn't find the claude-cli stage or its install.sh RUN in the Dockerfile: the checks below would test nothing"
    echo "  dockerfile cli install: $PASS passed, $FAIL failed"; return 1
fi

[[ "$run" != *"|| true"* && "$run" != *"|| :"* ]] \
    && ok "no '|| true' on the install step (it swallowed a failure of either command)" \
    || bad "the install step swallows its failure again: $(printf '%s' "$run" | tr '\n' ' ')"
[[ "$run" != *"2>/dev/null"* ]] \
    && ok "the installer's stderr isn't discarded" || bad "the install step discards stderr"
[[ "$run" == "RUN set -e;"* ]] \
    && ok "the step runs under set -e, so the curl or the installer stops it with its own rc" \
    || bad "the install step doesn't start with 'set -e;'"
[[ "$run" != *"| bash"* ]] \
    && ok "install.sh is fetched to a file, not piped (a truncated download can't run as a partial script)" \
    || bad "install.sh is piped into bash"
[[ "$run" == *"/opt/claude-cli/.local/bin/claude"* && "$run" == *"/opt/claude-cli/.claude.json"* && "$run" == *"exit 1"* ]] \
    && ok "it checks, at this step, the two files later steps rely on (the binary and .claude.json)" \
    || bad "the install step doesn't check for the binary and .claude.json"
[[ "$run" == *'"$CLAUDE_VERSION"'* ]] \
    && ok "the pinned version reaches the installer" || bad "CLAUDE_VERSION isn't passed to the installer"
# Bounded, not just failing (Arfy, #157 review). The property, not the numbers:
# curl resets --max-time per retry, so only --retry-max-time caps the fetch; and
# the Dec 18 stall was inside install.sh's own unbounded downloads, so only a
# timeout around the installer run bounds that.
[[ "$run" == *"--retry-max-time"* || "$run" != *"--retry"* ]] \
    && ok "the installer fetch is bounded in total (--retry-max-time, since curl resets --max-time on each retry)" \
    || bad "the installer fetch retries without --retry-max-time: its worst case is unbounded by --max-time"
[[ "$run" =~ timeout\ \"\$_t\"\ bash\ /tmp/claude-install\.sh ]] && [[ "$run" =~ _t=[0-9]+ ]] \
    && ok "the installer run itself is bounded by timeout (its own downloads have no timeout)" \
    || bad "the installer run isn't wrapped in 'timeout \"\$_t\"' with _t set: a stall inside install.sh waits indefinitely"
# The duration is written ONCE: the message reports the same variable the
# timeout uses, so editing the number can't make the message lie (Arfy).
[[ "$run" == *'within ${_t}s'* ]] && [[ ! "$run" =~ within\ [0-9]+s ]] \
    && ok "the timeout message reports \$_t, the value the timeout actually used" \
    || bad "the timeout message hard-codes a duration instead of reporting \$_t"

echo "  dockerfile cli install: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_dockerfile_cli_install)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_dockerfile_cli_install
fi
