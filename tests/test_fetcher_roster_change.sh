#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# #166: a roster edit reaches a fetcher that is already running.
#
# WHY: `dridock team watch` parses .dridock/agents.yml once, at start. The roster
# decides whose posts are believed (github_logins, #162), so a fetcher that
# outlives an edit keeps trusting a login that was removed. Nothing compared the
# two; both agents hit it live when the key landed (2bd9fa2).
#
# Runs the REAL hooks against a stub `dridock` whose `team watch` is a real
# long-lived process that stamps the roster it read, as the real one does. The
# stub hashes the raw file; that the real binary hashes the PARSED roster, and
# prints and stamps this exact format, is pinned in TeamCommand.test.ts. Temp
# XDG root, no socket, no GitHub: the runner's own inbox is never touched.

_FRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_fetcher_roster_change() {
local HOOKS="$_FRC_DIR/../.claude/hooks"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL $1"; FAIL=$((FAIL + 1)); }
echo "--- team fetcher: a roster change restarts it (#166) ---"

local tmp; tmp="$(mktemp -d)"
local proj="$tmp/proj" other="$tmp/other" xdg="$tmp/xdg"
local inbox="$xdg/dridock/inbox/Tester.jsonl"
mkdir -p "$tmp/bin" "$proj/.dridock" "$other/.dridock" "$(dirname "$inbox")"
( cd "$proj" && git init -q . ); ( cd "$other" && git init -q . )

cat > "$tmp/bin/dridock" <<'STUB'
#!/usr/bin/env bash
# The roster is $PWD/.dridock/agents.yml; BROKEN in it means "doesn't parse".
r="$PWD/.dridock/agents.yml"
fp() { cksum < "$r" | tr -d ' '; }
inbox=""; once=0; prev=""
for a in "$@"; do [ "$prev" = --inbox ] && inbox="$a"; [ "$a" = --once ] && once=1; prev="$a"; done
case "${1:-} ${2:-}" in
    "--version ")  echo "dridock 9.9.9" ;;
    "team roster") if [ ! -e "$r" ]; then echo "❌ agent-teams: no roster at $r" >&2; exit 2; fi
                   if grep -q BROKEN "$r"; then echo "malformed roster at $r" >&2; exit 1; fi
                   echo "team roster:"
                   [ -n "${STUB_OLD:-}" ] || echo "  fingerprint: $(fp) $r" ;;
    "team whoami") echo Tester ;;
    "team fetcher") [ "${3:-}" = stop ] && kill "$(cat "$inbox.pid")" ;;
    "team watch")  [ "$once" = 1 ] && exit 0
                   rm -f "$inbox.roster"
                   [ -n "${STUB_NO_STAMP:-}" ] || echo "$(fp) $r" > "$inbox.roster"
                   echo $$ > "$inbox.pid"; echo $$ >> "$STUB_PIDS"
                   trap 'rm -f "$inbox.pid"; exit 0' TERM
                   while :; do sleep 0.2; done ;;
esac
exit 0
STUB
chmod +x "$tmp/bin/dridock"

local out=""
# hook <session-start|user-prompt-submit> <dir> [VAR=value…]
hook() {
    local h="$1" d="$2"; shift 2
    out="$(cd "$d" && echo '{"session_id":"s1"}' | env -u CLAUDE_CODE_MESSAGING_SOCKET -u CLAUDE_CODE_MESSAGING_TOKEN \
        PATH="$tmp/bin:$PATH" XDG_CONFIG_HOME="$xdg" STUB_PIDS="$tmp/pids" "$@" bash "$HOOKS/team-watch-$h.sh" 2>&1)"
}
pid()     { cat "$inbox.pid" 2>/dev/null; }
alive()   { [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }
settle()  { rm -f "$inbox.respawn-stamp"; }   # as if the 60s respawn backoff had passed
roster()  { printf 'team: t\ngithub_logins: [%s]\n' "$2" > "$1/.dridock/agents.yml"; }

roster "$proj" "aberezin, removed-later"
hook session-start "$proj"
local p1; p1="$(pid)"
if ! alive "$p1"; then
    bad "setup: SessionStart didn't start the stub fetcher, so the cases below would test nothing: $out"
    rm -rf "$tmp"; echo "  roster change: $PASS passed, $FAIL failed"; return 1
fi

# 1. Negative control: nothing changed, so nothing restarts.
settle; hook user-prompt-submit "$proj"
[ "$(pid)" = "$p1" ] && [[ "$out" != *"♻"* ]] && ok "an unchanged roster doesn't restart the fetcher" \
    || bad "unchanged roster: pid $p1 → $(pid); $out"

# 2. The issue: a login is removed while the fetcher runs.
roster "$proj" "aberezin"
hook user-prompt-submit "$proj"
local p2; p2="$(pid)"
alive "$p2" && [ "$p2" != "$p1" ] && ! alive "$p1" \
    && ok "a changed roster replaces the fetcher: one stopped, one running" || bad "changed roster: pid $p1 → '$p2'; $out"
[[ "$out" == *"♻ team fetcher: the roster changed since it started"* ]] \
    && ok "the restart line names the cause" || bad "restart line: $out"

# 3. The restart settles it: no loop on the next prompt.
settle; hook user-prompt-submit "$proj"
[ "$(pid)" = "$p2" ] && [[ "$out" != *"♻"* ]] && ok "the next prompt sees the new stamp and leaves it alone" \
    || bad "restarted again: $p2 → $(pid); $out"

# 4. A second edit inside the 60s respawn backoff. Stopping it would leave NO
#    fetcher, since the respawn would refuse.
date +%s > "$inbox.respawn-stamp"
roster "$proj" "aberezin, third"
hook user-prompt-submit "$proj"
[ "$(pid)" = "$p2" ] && alive "$p2" && [[ "$out" == *"needs a restart"*"leaving it running"* ]] \
    && ok "inside the respawn backoff the restart is deferred, and said" || bad "backoff: $p2 → $(pid); $out"
settle; hook user-prompt-submit "$proj"
local p3; p3="$(pid)"
alive "$p3" && [ "$p3" != "$p2" ] && ok "after the backoff the deferred restart happens" || bad "deferred restart: $p2 → $p3; $out"

# 5. An edit that doesn't parse: loud, no restart loop, and honest that the
#    running fetcher still acts on the old roster.
settle; echo BROKEN > "$proj/.dridock/agents.yml"
hook user-prompt-submit "$proj"; local out_a="$out"; hook user-prompt-submit "$proj"
[ "$(pid)" = "$p3" ] && alive "$p3" && [[ "$out_a" == *"roster is broken"*"malformed roster"* ]] && [[ "$out" != *"♻"* ]] \
    && ok "a broken roster is reported and doesn't restart the fetcher" || bad "broken: $p3 → $(pid); $out"
[[ "$out" == *"already running keeps the last roster it read"* ]] \
    && ok "the broken-roster message says what a running fetcher still uses" || bad "broken message: $out"
hook session-start "$proj"
[[ "$out" == *"already running keeps the last roster it read"* ]] \
    && ok "SessionStart says the same" || bad "SessionStart broken message: $out"

# 6. Two checkouts, one inbox: warn, don't let each restart the other's.
roster "$proj" "aberezin, third"; roster "$other" "someone-else"
hook user-prompt-submit "$other"
[ "$(pid)" = "$p3" ] && [[ "$out" == *"another checkout's roster ($proj/.dridock/agents.yml)"* ]] \
    && ok "a fetcher on another checkout's roster is left running, with a warning" || bad "elsewhere: $p3 → $(pid); $out"
roster "$other" "aberezin, third"
hook user-prompt-submit "$other"
[ "$(pid)" = "$p3" ] && [[ "$out" != *"another checkout"* ]] \
    && ok "another checkout with an identical roster is no mismatch" || bad "identical elsewhere: $out"

# 7. A dridock that prints no fingerprint: nothing to compare, so no churn.
roster "$proj" "changed-again"
hook user-prompt-submit "$proj" STUB_OLD=1
[ "$(pid)" = "$p3" ] && [[ "$out" != *"♻"* ]] && ok "an older dridock without the fingerprint doesn't trigger a restart" \
    || bad "old dridock: $p3 → $(pid); $out"
hook session-start "$proj" STUB_OLD=1
[ "$(pid)" = "$p3" ] && [[ "$out" == *"prints no roster fingerprint"* ]] \
    && ok "SessionStart says the check is unavailable" || bad "old dridock at SessionStart: $out"

# 8. SessionStart restarts on a change too.
hook session-start "$proj"
local p4; p4="$(pid)"
alive "$p4" && [ "$p4" != "$p3" ] && ! alive "$p3" && [[ "$out" == *"the roster changed since it started"* ]] \
    && ok "SessionStart restarts on a changed roster" || bad "SessionStart change: $p3 → $p4; $out"

# 9. No stamp (a pre-#166 fetcher, or a failed write). Per prompt: leave it, or
#    an unwritable stamp would restart forever. Per session: once.
rm -f "$inbox.roster"; settle
hook user-prompt-submit "$proj"
[ "$(pid)" = "$p4" ] && [[ "$out" != *"♻"* ]] && ok "a missing stamp doesn't restart it on a prompt" || bad "unstamped prompt: $out"
hook session-start "$proj"
local p5; p5="$(pid)"
alive "$p5" && [ "$p5" != "$p4" ] && [[ "$out" == *"no roster stamp"* ]] && [ -s "$inbox.roster" ] \
    && ok "SessionStart restarts an unstamped fetcher once and gets a stamp" || bad "unstamped session: $p4 → $p5; $out"
hook session-start "$proj"
[ "$(pid)" = "$p5" ] && ok "and not again on the next session" || bad "restarted again: $p5 → $(pid)"

# 10. The roster is deleted: the most complete edit there is. rc 2 is normally
#     silent ("never opted in"), so only THIS project's live fetcher breaks that.
rm "$proj/.dridock/agents.yml"
hook user-prompt-submit "$proj"
[ "$(pid)" = "$p5" ] && [[ "$out" == *"$proj/.dridock/agents.yml was deleted"*"kill $p5"* ]] \
    && ok "a deleted roster with its fetcher still running is reported, with the pid to stop" || bad "deleted roster: $out"
hook session-start "$proj"
[[ "$out" == *"was deleted"*"kill $p5"* ]] && ok "SessionStart reports it too" || bad "deleted roster at SessionStart: $out"
local plain="$tmp/plain"; mkdir -p "$plain/.dridock"; ( cd "$plain" && git init -q . )
hook user-prompt-submit "$plain"
[ -z "$out" ] && ok "a project that never had a roster stays silent, even with another project's fetcher running" \
    || bad "an ordinary project was warned: $out"
mv "$inbox.pid" "$inbox.pid.away"; hook user-prompt-submit "$proj"; mv "$inbox.pid.away" "$inbox.pid"
[ -z "$out" ] && ok "no pidfile → silent" || bad "missing pidfile: $out"
# $$ is alive and isn't a fetcher, so only the command-line guard can reject it (Arfy).
echo $$ > "$inbox.pid"; hook user-prompt-submit "$proj"; echo "$p5" > "$inbox.pid"
[ -z "$out" ] && ok "a live pid that isn't a fetcher isn't reported" || bad "a live non-fetcher pid was reported: $out"

# 11. The stub above IMITATES two lines of the real CLI. Tie the lib's parsers to
#     the code that prints them, or a reworded line leaves this suite green (Arfy).
grep -qF '`  fingerprint: ${' "$_FRC_DIR/../dridock-ts/src/cli/commands/TeamCommand.ts" \
    && ok "TeamCommand.ts prints the '  fingerprint: ' prefix the lib parses" || bad "TeamCommand.ts no longer prints '  fingerprint: '"
grep -qF 'no roster at ${' "$_FRC_DIR/../dridock-ts/src/services/AgentRoster.ts" \
    && ok "AgentRoster.ts prints the 'no roster at <path>' the lib parses" || bad "AgentRoster.ts no longer prints 'no roster at <path>'"

# 12. Across all of it, never two writers on one inbox.
local n=0 q
while read -r q; do alive "$q" && n=$((n + 1)); done < "$tmp/pids"
[ "$n" -eq 1 ] && ok "exactly one fetcher is running after every restart above" || bad "$n fetchers running"

while read -r q; do kill "$q" 2>/dev/null; done < "$tmp/pids"
sleep 0.5
rm -rf "$tmp"
echo "  roster change: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_fetcher_roster_change)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_fetcher_roster_change
fi
