#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# #128: a refused `--continue` is no longer silently replaced by a fresh session.
#
# WHY: entrypoint.sh ran `claude --continue … || exec claude …`. On 2026-11-16 a
# recreated container's `--continue` was REFUSED ("moved to a background session
# … registered from another machine or container"), and the fallback started a
# fresh session whose TUI cleared the refusal off the screen, so a 99 MB
# conversation looked lost. #128 assumed "with nothing to continue, `--continue`
# exits 0". That's true for -p only: INTERACTIVE --continue exits 1 with "No
# conversation found to continue", so a new project's first start failed (#156).
# The entrypoint now skips --continue when it can be sure there's no session.
#
# Takes the interactive command string straight out of entrypoint.sh and runs it
# under `bash -c` with a stub `claude`, so it needs no image and no API.

_CNF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_continue_no_fallback() {
local REPO="$_CNF_DIR/.."
local EP="$REPO/entrypoint.sh"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL $1"; FAIL=$((FAIL + 1)); }
echo "--- entrypoint: no silent fresh-session fallback for --continue (#128) ---"

# 1. Structural: no `|| exec claude` anywhere (both launch paths had one).
# Code only: the comments explaining the removal quote the old shape.
local hits; hits="$(grep -n '|| exec claude' "$EP" | grep -vE '^[0-9]+:[[:space:]]*#')"
if [ -n "$hits" ]; then
    bad "entrypoint.sh still has a '|| exec claude' fallback: $(printf '%s' "$hits" | head -2 | tr '\n' ' ')"
else
    ok "no '|| exec claude' fallback left in entrypoint.sh"
fi

# 2. Behaviour of the interactive command, with a stub claude that records each
#    invocation and exits with $STUB_RC.
# The $CMD below is literal text to find, not an expansion.
local line
# shellcheck disable=SC2016
line="$(grep -n 'CMD="\$CMD && { claude --dangerously-skip-permissions --continue' "$EP" | head -1 | cut -d: -f1)"
if [ -z "$line" ]; then
    bad "couldn't find the interactive --continue command in entrypoint.sh: the cases below would test nothing"
    echo "  continue no-fallback: $PASS passed, $FAIL failed"; return 1
fi
local tmp; tmp="$(mktemp -d)"
mkdir -p "$tmp/bin"
cat > "$tmp/bin/claude" <<'STUB'
#!/usr/bin/env bash
echo "claude $*" >> "$STUB_LOG"
exit "${STUB_RC:-0}"
STUB
chmod 755 "$tmp/bin/claude"
local assign; assign="$(sed -n "${line}p" "$EP" | sed 's/^[[:space:]]*//')"
build() {
    # Read by the eval'd assignment below.
    # shellcheck disable=SC2034
    local CMD="true" SYSTEM_HINT_FLAG="" INTERACTIVE_EXTRA="'--remote-control'" _RESUME_HINT="dridock start --resume 0c5e5f31-test-sid"
    eval "$assign"
    printf '%s' "$CMD"
}
local cmd; cmd="$(build)"
runit() {   # $1 = rc the stub returns; sets out, rc, calls
    : > "$tmp/log"
    out="$(STUB_RC="$1" STUB_LOG="$tmp/log" PATH="$tmp/bin:$PATH" bash -c "$cmd" 2>&1)"; rc=$?
    calls="$(wc -l < "$tmp/log" | tr -d ' ')"
}
local out rc calls

runit 0
[ "$rc" -eq 0 ] && [ "$calls" -eq 1 ] && [ -z "$out" ] && grep -q -- '--continue' "$tmp/log" \
    && ok "rc 0 (normal exit, or nothing to continue): one run, with --continue, nothing printed" \
    || bad "rc 0 case: rc=$rc calls=$calls out=$out"

runit 1
if [ "$rc" -eq 1 ] && [ "$calls" -eq 1 ] && [[ "$out" == *"dridock start --resume 0c5e5f31-test-sid"* ]]; then
    ok "refused (rc 1): NOT followed by a fresh run, rc kept, and the way back is printed with the id"
else
    bad "refusal case: rc=$rc calls=$calls out=$out"
fi

local k
for k in 130 137 143; do
    runit "$k"
    [ "$rc" -eq "$k" ] && [ "$calls" -eq 1 ] && [ -z "$out" ] \
        && ok "rc $k (Ctrl-C / killed / SIGTERM): exit kept, no misleading hint" || bad "rc $k case: rc=$rc calls=$calls out=$out"
done

# 3. The helpers, taken from entrypoint.sh: --resume is judged on argv
#    elements, and the hint names the newest session for the workspace.
awk '/^\t_has_resume\(\) \{/,/^\t\}/' "$EP" > "$tmp/fns.sh"
awk '/^\t_last_session_id\(\) \{/,/^\t\}/' "$EP" | sed "s#/home/claude/.claude#$tmp/c#g" >> "$tmp/fns.sh"
if ! grep -q '_has_resume()' "$tmp/fns.sh" || ! grep -q '_last_session_id()' "$tmp/fns.sh"; then
    bad "couldn't extract _has_resume/_last_session_id from entrypoint.sh"
else
    # shellcheck disable=SC1091
    . "$tmp/fns.sh"
    _has_resume "'--resume' 'abc'" && _has_resume "'--resume=abc'" && _has_resume "'--remote-control' '--resume' 'x'" \
        && ok "--resume (separate or =value, anywhere in the args) skips --continue" \
        || bad "--resume not detected"
    ! _has_resume "'--remote-control'" && ! _has_resume "'--resumex'" \
        && ! _has_resume "'--append-system-prompt' 'prefer --resume over restarting'" \
        && ok "--remote-control, --resumex, and --resume inside a VALUE don't count" \
        || bad "false --resume match"
    # Read by the sourced _last_session_id.
    # shellcheck disable=SC2034
    local WORKSPACE_DIR="/u/my_proj.v2" d
    d="$tmp/c/projects/-u-my-proj-v2"
    mkdir -p "$d"
    [ -z "$(_last_session_id)" ] && ok "no transcripts → no id (the hint falls back to the placeholder)" || bad "id from an empty dir"
    : > "$d/old-1111.jsonl"; touch -d '2 hours ago' "$d/old-1111.jsonl"; : > "$d/new-2222.jsonl"
    [ "$(_last_session_id)" = "new-2222" ] && ok "the newest transcript's id, under Claude's slug for the path" || bad "wrong id: '$(_last_session_id)'"
fi

# 3b. #156: --continue is skipped only when there is surely no session.
awk '/^\t_workspace_has_no_session\(\) \{/,/^\t\}/' "$EP" | sed "s#/home/claude/.claude#$tmp/n#g" > "$tmp/nosess.sh"
if ! grep -q '_workspace_has_no_session()' "$tmp/nosess.sh"; then
    bad "couldn't extract _workspace_has_no_session from entrypoint.sh: the #156 cases would test nothing"
else
    # WORKSPACE_DIR is read by the sourced helper.
    # shellcheck disable=SC2034,SC1091
    nosess() { ( WORKSPACE_DIR="$1"; . "$tmp/nosess.sh"; _workspace_has_no_session ); }
    local P="$tmp/n/projects" short="/u/new_proj" long
    long="/Users/someone/$(printf 'deep/%.0s' $(seq 1 25))workspace"   # slug > 100 chars
    nosess "$short" && ok "no projects dir at all (a brand-new project) → no session, --continue skipped" \
        || bad "brand-new project read as having a session"
    mkdir -p "$P/-u-new-proj"
    nosess "$short" && ok "its transcript dir exists but holds no *.jsonl → no session" || bad "empty dir read as a session"
    : > "$P/-u-new-proj/abc.jsonl"
    ! nosess "$short" && ok "a transcript for this workspace → session, --continue kept" || bad "existing session missed"
    nosess "$long" && ok "a long path with nothing under its prefix → no session" || bad "long path, nothing there, read as a session"
    local lslug; lslug="$(printf '%s' "$long" | sed 's/[^a-zA-Z0-9]/-/g')"
    mkdir -p "$P/${lslug:0:100}-h4sh"; : > "$P/${lslug:0:100}-h4sh/x.jsonl"
    ! nosess "$long" && ok "a long path whose name claude may have shortened (shared 100-char prefix + hash) → treated as a session, --continue kept" \
        || bad "a possibly-shortened transcript dir was ignored: this would start a fresh conversation over a real one (#128)"
fi

# 3c. #156's branch: no session → claude WITHOUT --continue, said once; and it
#     sits after the no-continue file check and before the --continue launch.
local nline
# The $CMD below is literal text to find, not an expansion.
# shellcheck disable=SC2016
nline="$(grep -n 'elif _workspace_has_no_session; then' "$EP" | cut -d: -f1)"
if [ -z "$nline" ]; then
    bad "the #156 branch (elif _workspace_has_no_session) is missing from entrypoint.sh"
else
    local nassign ncmd
    nassign="$(sed -n "$((nline + 1)),$((nline + 5))p" "$EP" | grep -m1 'CMD="\$CMD && exec claude' | sed 's/^[[:space:]]*//')"
    # Read by the eval'd assignment.
    # shellcheck disable=SC2034
    ncmd="$( local CMD="true" SYSTEM_HINT_FLAG="" INTERACTIVE_EXTRA="'--remote-control'"; eval "$nassign"; printf '%s' "$CMD" )"
    : > "$tmp/log"
    out="$(STUB_RC=0 STUB_LOG="$tmp/log" PATH="$tmp/bin:$PATH" bash -c "$ncmd" 2>&1)"; rc=$?
    [ "$rc" -eq 0 ] && grep -q -- '--remote-control' "$tmp/log" && ! grep -q -- '--continue' "$tmp/log" \
        && ok "no session → claude runs WITHOUT --continue, the user's args kept" || bad "#156 branch ran: $(cat "$tmp/log") rc=$rc"
    sed -n "${nline},$((nline + 4))p" "$EP" | grep -q 'no earlier conversation in this workspace, starting a new one (#156)' \
        && ok "and it says so on one line" || bad "the #156 branch starts fresh silently"
    local fline rline
    fline="$(grep -n 'if \[ -f "\$NO_CONTINUE_FILE" \]' "$EP" | cut -d: -f1)"
    rline="$(grep -n 'elif _has_resume "\$INTERACTIVE_EXTRA"; then' "$EP" | cut -d: -f1)"
    [ -n "$fline" ] && [ "$fline" -lt "$nline" ] && [ "$nline" -lt "$line" ] \
        && ok "order: no-continue file, then the #156 check, then the --continue launch" \
        || bad "branch order wrong: no-continue=$fline #156=$nline continue=$line"
    # --resume wins over the #156 check: in a workspace with no transcripts,
    # `dridock start --resume <id>` must not print "starting a new one"
    # (it resumes <id>, or claude says it can't; Arfy, #156 review).
    [ -n "$rline" ] && [ "$rline" -lt "$nline" ] \
        && ok "order: --resume is checked BEFORE the no-session check, so the #156 line can't contradict a resume" \
        || bad "the #156 check comes before --resume (resume=$rline #156=$nline): --resume <id> in an empty workspace prints 'starting a new one'"
fi

# 4. The stale-registration prune (proven on 2026-11-17: with a dead
#    container's `kind: bg` entry present, --continue picked an older
#    conversation; with it removed, the right one).
awk '/^\t_prune_foreign_cli_sessions\(\) \{/,/^\t\}/' "$EP" > "$tmp/prune.sh"
if ! grep -q '_prune_foreign_cli_sessions()' "$tmp/prune.sh"; then
    bad "couldn't extract _prune_foreign_cli_sessions from entrypoint.sh"
else
    local S="$tmp/sessions" MINE="linux:aaaa:pid:[1]" OTHER="linux:bbbb:pid:[1]"
    mkdir -p "$S"
    printf '{"pid":11,"sessionId":"dead-bg","entrypoint":"cli","kind":"bg","pidDomain":"%s"}' "$OTHER" > "$S/11.json"
    : > "$S/11.abc.key"
    # Our domain, LIVE pid (this test shell): a running session, kept.
    printf '{"pid":%s,"sessionId":"live-me","entrypoint":"cli","kind":"interactive","pidDomain":"%s"}' "$$" "$MINE" > "$S/12.json"
    : > "$S/12.def.key"
    # Our domain, DEAD pid: an earlier run of this container (a `docker start`
    # restart keeps the machine-id and gets the same pid-ns inode), removed.
    printf '{"pid":999999,"sessionId":"dead-me","entrypoint":"cli","kind":"bg","pidDomain":"%s"}' "$MINE" > "$S/15.json"
    : > "$S/15.ghi.key"
    printf '{"pid":13,"sessionId":"sibling-p","entrypoint":"sdk-cli","kind":"interactive","pidDomain":"%s"}' "$OTHER" > "$S/13.json"
    printf 'not json' > "$S/14.json"
    out="$(bash -c ". '$tmp/prune.sh'; _prune_foreign_cli_sessions '$S' '$MINE'" 2>&1)"
    [ ! -e "$S/11.json" ] && [ ! -e "$S/11.abc.key" ] && [[ "$out" == *"session dead-bg left by a container from another image"* ]] \
        && ok "a dead container's cli entry (and its .key) is removed, and named on stderr" \
        || bad "foreign cli entry not pruned as expected: $(ls "$S") / $out"
    [ -e "$S/12.json" ] && [ -e "$S/12.def.key" ] && ok "our domain with a LIVE pid is kept" || bad "live own entry removed"
    [ ! -e "$S/15.json" ] && [ ! -e "$S/15.ghi.key" ] && [[ "$out" == *"session dead-me left by an earlier run (pid 999999 is gone)"* ]] \
        && ok "our domain with a DEAD pid (an earlier run, same machine-id + pid ns) is removed, said as such" \
        || bad "dead own-domain entry not pruned: $(ls "$S") / $out"
    [ -e "$S/13.json" ] && ok "a foreign sdk-cli (-p) entry is kept: it may be a live sibling" || bad "sdk-cli entry removed"
    [ -e "$S/14.json" ] && ok "an unreadable entry is left alone" || bad "malformed entry removed"
    [ "$(printf '%s' "$out" | grep -c 'removed a stale')" -eq 2 ] && ok "exactly two removals reported" || bad "removal lines: $out"
fi
# LOAD-BEARING tie: the prune is safe only while one data dir has one
# interactive container, which #123's copy refusal enforces. If that refusal
# is ever removed, this fails, and the prune has to be reconsidered with it.
if grep -q "looks like a COPY" "$REPO/dridock-ts/src/services/AdoptionService.ts" 2>/dev/null; then  # swallow-ok: a missing file is a FAIL below
    ok "#123's copy refusal still exists (the prune's one-interactive-container invariant)"
else
    bad "AdoptionService no longer refuses a copied project: the #128 prune may now delete a LIVE sibling's registration"
fi

rm -rf "$tmp"
echo "  continue no-fallback: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_continue_no_fallback)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_continue_no_fallback
fi
