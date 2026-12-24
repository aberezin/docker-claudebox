#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# #158: with GH_TOKEN set, git over https to github.com authenticates (through
# gh), and the helper is REMOVED whenever it would be unsafe.
#
# WHY: the baked CLAUDE.md told every claudebot that with GH_TOKEN set, `git
# push https://…` was authenticated, but no credential helper was configured, so
# git asked for a username and failed. And #10's lesson: gh's helper serves the
# token STORED in hosts.yml when GH_TOKEN is unset (measured on gh 2.45.0), so a
# helper left in /etc/gitconfig (which survives `docker start`) after the token
# is pulled would push as whatever account gh last logged in as.
#
# Takes _configure_github_credential out of entrypoint.sh and runs it with a
# stub git that records its argv and a PATH that controls whether gh exists.
# No root, no image, no network.

_GHC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_github_credential() {
local EP="$_GHC_DIR/../entrypoint.sh"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- entrypoint: github.com https credential helper, set and unset (#158) ---"

local tmp; tmp="$(mktemp -d)"
awk '/^# >>> github_credential/,/^# <<< github_credential/' "$EP" > "$tmp/fn.sh"
if ! grep -q '^_configure_github_credential()' "$tmp/fn.sh"; then
    bad "couldn't extract _configure_github_credential from entrypoint.sh: the cases below would test nothing"
    rm -rf "$tmp"; echo "  github credential: $PASS passed, $FAIL failed"; return 1
fi
mkdir -p "$tmp/withgh" "$tmp/nogh"
# The stub git: records argv, exits with $GIT_RC_SET for writes and
# $GIT_RC_UNSET for --unset-all.
# /bin/bash, not /usr/bin/env: PATH is only the stub dir, so env couldn't find bash.
cat > "$tmp/git" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$GIT_LOG"
case "$*" in *--unset-all*) exit "${GIT_RC_UNSET:-0}" ;; *) exit "${GIT_RC_SET:-0}" ;; esac
STUB
chmod 755 "$tmp/git"
cp "$tmp/git" "$tmp/withgh/git"; cp "$tmp/git" "$tmp/nogh/git"
printf '#!/bin/sh\nexit 0\n' > "$tmp/withgh/gh"; chmod 755 "$tmp/withgh/gh"

local TOKEN="ghp_TESTTOKENvalue0000000000000000000000"
# run <gh: yes|no> <GH_TOKEN or ""> [GIT_RC_SET] [GIT_RC_UNSET] [GITHUB_TOKEN].
# PATH is ONLY the stub dir, so this container's real gh can't leak in. Both
# token names are always passed (empty = unset) so the caller's env can't
# leak a GITHUB_TOKEN in either. Sets out, log.
run() {
    local dir="$tmp/nogh"; [ "$1" = yes ] && dir="$tmp/withgh"
    : > "$tmp/log"
    out="$(GH_TOKEN="$2" GITHUB_TOKEN="${5:-}" GIT_LOG="$tmp/log" GIT_RC_SET="${3:-0}" GIT_RC_UNSET="${4:-0}" PATH="$dir" \
        /bin/bash -c ". '$tmp/fn.sh'; _configure_github_credential" 2>&1)"
    log="$(cat "$tmp/log")"
}
local out log KEY="credential.https://github.com.helper"

# 1. Token + gh → the scoped helper is written, and said.
run yes "$TOKEN"
[[ "$log" == "config --system --replace-all $KEY !gh auth git-credential" ]] \
    && ok "GH_TOKEN set, gh present → '$KEY = !gh auth git-credential' written to /etc/gitconfig" \
    || bad "write case, git was called with: '$log'"
[[ "$out" == *"dridock: git: https to github.com authenticates with GH_TOKEN (through gh) (#158)"* ]] \
    && ok "and it says so on one line" || bad "write case said: '$out'"
[[ "$log" != *"$TOKEN"* && "$out" != *"$TOKEN"* ]] \
    && ok "the token appears in no argv and no output (gh reads it from the env)" \
    || bad "the token leaked into argv or output"

# 2. The write fails → said, not silently assumed.
run yes "$TOKEN" 1
[[ "$out" == *"couldn't set the github.com credential helper"* ]] \
    && ok "a failed write is reported" || bad "failed write silent: '$out'"

# 3. No token → the helper is ACTIVELY removed (rc 5 = nothing to remove, quiet).
run yes "" 0 5
[[ "$log" == "config --system --unset-all $KEY" ]] && [ -z "$out" ] \
    && ok "GH_TOKEN unset → --unset-all (never just skipped), quietly when there was nothing" \
    || bad "unset case, git: '$log' out: '$out'"
run yes "" 0 0
[[ "$log" == "config --system --unset-all $KEY" ]] \
    && ok "GH_TOKEN unset after a start that had one → the stale helper is removed (it would serve gh's STORED token)" \
    || bad "stale helper not removed: '$log'"

# 4. The removal fails (not rc 5) → said, naming why it matters.
run yes "" 0 1
[[ "$out" == *"couldn't remove a stale github.com credential helper"*"STORED token"* ]] \
    && ok "a failed removal is reported, with the risk" || bad "failed removal silent: '$out'"

# 5. Token but no gh (the minimal image) → no helper naming a missing gh, and said.
run no "$TOKEN" 0 5
[[ "$log" == "config --system --unset-all $KEY" ]] && [[ "$log" != *replace-all* ]] \
    && ok "GH_TOKEN set but no gh → no helper written (it would only add 'gh: not found')" \
    || bad "no-gh case, git: '$log'"
[[ "$out" == *"GH_TOKEN is set but this image has no gh"*"use SSH"* ]] \
    && ok "and it says https to github.com isn't authenticated here, and what to use" \
    || bad "no-gh case said: '$out'"

# 5b. GITHUB_TOKEN only: gh honours it (after GH_TOKEN), so the helper must too,
#     and the line names which variable it used (Arfy, #158 review).
run yes "" 0 5 "$TOKEN"
[[ "$log" == "config --system --replace-all $KEY !gh auth git-credential" ]] \
    && [[ "$out" == *"authenticates with GITHUB_TOKEN (through gh)"* ]] \
    && ok "only GITHUB_TOKEN set → the helper is written, and the line names GITHUB_TOKEN" \
    || bad "GITHUB_TOKEN-only case: git '$log' out '$out'"
run no "" 0 5 "$TOKEN"
[[ "$out" == *"GITHUB_TOKEN is set but this image has no gh"* ]] \
    && ok "only GITHUB_TOKEN set, no gh → said, naming GITHUB_TOKEN" || bad "GITHUB_TOKEN no-gh case said: '$out'"
run yes "$TOKEN" 0 5 "ghp_other"
[[ "$out" == *"authenticates with GH_TOKEN"* ]] \
    && ok "both set → GH_TOKEN is named, matching gh's own precedence" || bad "both-set case said: '$out'"

# 6. Structure: called once at top level, AFTER every env sidecar (GH_TOKEN can
#    come from -secrets or as a DRIDOCK_ENV_ forward from -env) and BEFORE the
#    first `exec setpriv`, i.e. the mode dispatch. API/Telegram/cron exec there,
#    so a call after it never runs in those modes. The first version checked only
#    the first half and stayed green while unreachable in four of five modes.
local lcall lenv lexec
lcall="$(grep -nE '^_configure_github_credential$' "$EP" | cut -d: -f1)"
lenv="$(grep -nE '^_load_env_sidecar env ' "$EP" | cut -d: -f1)"
lexec="$(grep -nE '^[[:space:]]*exec setpriv' "$EP" | head -1 | cut -d: -f1)"
[ -n "$lcall" ] && [ -n "$lenv" ] && [ -n "$lexec" ] && [ "$lcall" -gt "$lenv" ] && [ "$lcall" -lt "$lexec" ] \
    && ok "called after every env sidecar (line $lenv) and before the mode dispatch's first exec (line $lexec), so it runs in every mode" \
    || bad "call placement: call=$lcall env-sidecar=$lenv first-exec=$lexec (must be between)"
grep -qE 'CMD="\$CMD.*credential' "$EP" \
    && bad "a credential helper is configured inside CMD (runs as claude, can't write /etc/gitconfig)" \
    || ok "nothing credential-related is appended to CMD"

rm -rf "$tmp"
echo "  github credential: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_github_credential)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_github_credential
fi
