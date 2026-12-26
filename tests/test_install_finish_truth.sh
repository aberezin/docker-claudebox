#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# The single-quoted strings are literal: grep patterns and stub source, never
# anything this file wants expanded.
# shellcheck disable=SC2015,SC2016
# #169 — "✅ setup complete" must not print when a post-build step didn't happen.
#
# install.sh used to announce six things it had not necessarily done: host-agent.py
# was echoed as installed even when no branch of its if/elif ran, the skills copy
# sent both its errors to /dev/null with no else at all, the shell helpers were
# installed unchecked AND a `source` line appended to the user's rc regardless, and
# the codesign / completion / stale-binary steps warned but let the success line
# print anyway. Every one of those ended in "✅ dridock (Claude Code) setup complete!".
#
# These assertions are about the VERDICT, which the harness owns, not about whether
# any particular directory happens to be writable here (#149): we drive
# install_problem directly and check what install_finish then says and returns.
_IFT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_install_finish_truth() {
local INSTALL="$_IFT_DIR/../install.sh"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- install.sh: \"setup complete\" only when it is (#169) ---"
local tmp; tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' RETURN
local fn="$tmp/finish.sh"
{ sed -n '/^# >>> install_problem/,/^# <<< install_problem/p' "$INSTALL"
  sed -n '/^# >>> install_build_variants/,/^# <<< install_build_variants/p' "$INSTALL"; } > "$fn"
[ -s "$fn" ] && ok "extracted the install_finish block" || { bad "marker block missing from install.sh"; return 1; }
grep -q 'install_problem()' "$fn" && ok "install_problem is inside the extracted block" || bad "install_problem not in the marker block (the test can't reach it)"

local out
# --- the verdict itself ---
out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_finish ''; echo rc=\$?" 2>&1 )"
[ "$out" = "rc=0" ] && ok "clean install: silent, rc 0" || bad "spoke or failed on a clean install: $out"

out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_problem 'widget was NOT installed' 'do the thing'; install_finish ''; echo rc=\$?" 2>&1 )"
case "$out" in
    *"widget was NOT installed"*"INCOMPLETE"*"do the thing"*"rc=1") ok "one problem: named, with its fix, rc 1" ;;
    *) bad "a recorded problem didn't reach the verdict: $out" ;;
esac
# the point of the issue: the caller must never reach the success line
grep -q '^install_finish "\$INSTALL_SECONDARY_FAILED" || exit 1$' "$INSTALL" \
    && ok "install.sh still exits via install_finish before the success line" \
    || bad "install.sh no longer gates the success line on install_finish"

# --- the real final sequence, lifted from install.sh, not a paraphrase of it ---
# This is the user-visible claim: with a problem recorded, the actual last two
# lines of install.sh must not reach "setup complete".
local final; final="$(grep -A1 '^install_finish "\$INSTALL_SECONDARY_FAILED" || exit 1$' "$INSTALL")"
case "$final" in
    *"setup complete"*) ok "lifted install.sh's real final sequence (gate + success line)" ;;
    *) bad "couldn't find the gate followed by the success line in install.sh: $final"; return 1 ;;
esac
printf '%s\n' ". '$fn'" "BIN_NAME=dridock" "INSTALL_SECONDARY_FAILED=''" > "$tmp/clean.sh"
printf '%s\n' "$final" >> "$tmp/clean.sh"
out="$( bash "$tmp/clean.sh" 2>&1; echo "rc=$?" )"
case "$out" in
    *"setup complete"*"rc=0") ok "a clean install still prints the success line" ;;
    *) bad "the success line stopped printing on a clean install: $out" ;;
esac
printf '%s\n' ". '$fn'" "BIN_NAME=dridock" "INSTALL_SECONDARY_FAILED=''" \
    "install_problem 'the skill was NOT installed' 'fix it'" > "$tmp/broken.sh"
printf '%s\n' "$final" >> "$tmp/broken.sh"
out="$( bash "$tmp/broken.sh" 2>&1; echo "rc=$?" )"
case "$out" in
    *"setup complete"*) bad "STILL claims setup complete with a failed step — this is #169: $out" ;;
    *"the skill was NOT installed"*"rc=1") ok "a failed step: no success line, rc 1 (#169)" ;;
    *) bad "unexpected verdict on a failed step: $out" ;;
esac

# --- several problems are all reported, not just the first ---
out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_problem 'alpha failed'; install_problem 'beta failed'; install_problem 'gamma failed'; install_finish ''; echo rc=\$?" 2>&1 )"
local n=0
for w in alpha beta gamma; do case "$out" in *"$w failed"*) n=$((n+1)) ;; esac; done
[ "$n" -eq 3 ] && ok "all three problems are listed, not just the first" || bad "only $n/3 problems survived: $out"

# --- a problem with no fix hint must not print an empty bullet line ---
out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_problem 'solo failed'; install_finish ''" 2>&1 )"
case "$out" in
    *"• solo failed"*) ok "a problem with no fix hint still reports cleanly" ;;
    *) bad "no-hint problem mangled: $out" ;;
esac
[ "$(printf '%s\n' "$out" | grep -c '^     *$')" -eq 0 ] && ok "no blank continuation line when there's no hint" || bad "blank hint line printed: $out"

# --- a build failure AND a step problem both appear ---
out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_problem 'delta failed'; install_finish dridock:latest-minimal; echo rc=\$?" 2>&1 )"
case "$out" in
    *"did not build"*"delta failed"*"rc=1") ok "a failed build and a failed step are both reported" ;;
    *) bad "build failure hid the step problem (or vice versa): $out" ;;
esac

# --- install_problem speaks immediately, not only at the end (fail fast) ---
out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_problem 'epsilon failed' 'fix epsilon'" 2>&1 )"
case "$out" in
    *"epsilon failed"*"fix epsilon"*) ok "install_problem reports at the moment of failure too" ;;
    *) bad "install_problem stayed silent until the verdict: $out" ;;
esac
out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_problem 'zeta failed' 2>/dev/null; echo rc=\$?" )"
[ "$out" = "rc=0" ] && ok "install_problem itself returns 0 (it records, it doesn't abort)" || bad "install_problem returned non-zero: $out"
out="$( bash -c ". '$fn'; BIN_NAME=dridock; install_problem 'eta failed' 2>/dev/null; echo OUT" )"
[ "$out" = "OUT" ] && ok "install_problem writes to stderr, not stdout" || bad "install_problem wrote to stdout: $out"

# --- every post-build step that can fail is routed (the regression that started #169) ---
local tail_src; tail_src="$(sed -n '/^echo "📝 Installing \$BIN_NAME/,$p' "$INSTALL")"
local site missing=""
for site in host-agent.py skills claudebox-shell.sh codesign completion dridock-ts; do
    printf '%s\n' "$tail_src" | grep -qF "$site" || { missing="$missing $site"; continue; }
done
[ -z "$missing" ] && ok "all six post-build steps are still in the tail:$([ -z "$missing" ] && echo ' yes')" || bad "a step vanished from the tail:$missing"
# Each step must route its OWN failure. A count would pass with one step's
# routing deleted, so each is pinned by the message only that step emits.
local want unrouted=""
while IFS='|' read -r want site; do
    [ -z "$want" ] && continue
    printf '%s\n' "$tail_src" | grep -q "install_problem \"$want" || unrouted="$unrouted $site"
done <<-STEPS
	host-agent.py was NOT installed|host-agent
	the /dridock Claude Code skill was NOT installed|skills
	the shell helpers were NOT installed|shell-helpers
	codesign re-sign failed|codesign
	'\$BIN_NAME completion bash' failed|completion
	could not remove the stale|stale-binary
STEPS
[ -z "$unrouted" ] && ok "all six post-build steps route their own failure into the verdict" || bad "these steps fail silently again:$unrouted"

# ssh-keygen runs long BEFORE the tail, and the closing text names the key's path
# as though it exists, so it is checked against the whole script (#169, Bear's
# "your call" -- included because it is the same claim-without-checking).
local keygen=0
grep -q 'install_problem "no SSH key was generated' "$INSTALL" && keygen=$((keygen + 1))
grep -q 'install_problem "the replacement SSH key was NOT generated' "$INSTALL" && keygen=$((keygen + 1))
[ "$keygen" -eq 2 ] && ok "both ssh-keygen paths route their failure (fresh key and replacement)" \
    || bad "only $keygen/2 ssh-keygen failures are routed; the closing text still claims the key is there"
grep -q '^# >>> install_problem' "$INSTALL" \
    && ok "install_problem has its own marked block, so it is defined before ssh-keygen uses it" \
    || bad "install_problem is not in a marked block above its first use"
# and none of them may announce success unconditionally again
printf '%s\n' "$tail_src" | grep -q 'echo "📝 Installed host-agent.py' \
    && printf '%s\n' "$tail_src" | grep -B3 'echo "📝 Installed host-agent.py' | grep -q '_ha_rc" -eq 0' \
    && ok "host-agent.py's success line is conditional on its rc" \
    || bad "host-agent.py announces success unconditionally again (the original #169 bug)"
# the rc-append must stay behind the did-we-install-it guard
printf '%s\n' "$tail_src" | grep -q 'never write a source line for a file we didn.t install' \
    && ok "the shell rc is not touched when the helper file wasn't installed" \
    || bad "the rc-append guard is gone — a failed install can leave 'source <missing file>' in the user's rc"

echo "  install_finish truth: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_install_finish_truth)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_install_finish_truth
fi
