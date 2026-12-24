#!/usr/bin/env bash
# Enforcement for the commitments in docs/roadmap.md.
#
# WHY THIS EXISTS: entrypoint.sh told every claudebot that legacy CLAUDEBOX_*
# names would "go away in 4.0". We shipped 4.0, 4.1, 4.2, 4.3 and 4.4 with the
# aliaser still live and the promise still printed. Nobody noticed until a
# namespace sweep (#82). Prose deadlines do not hold; a failing test does.
#
# Each commitment is checked in BOTH directions:
#   - deadline reached  -> the thing MUST be gone
#   - deadline future   -> the thing MUST still be here
# The second direction matters as much as the first: without it a row can rot
# into a stale entry describing code that was already deleted, and the file
# stops describing reality.
#
# Self-registers into ALL_TESTS so `bash test.sh` actually runs it. The old
# env-rename compat test used the standalone `return 0 when sourced` shape,
# which meant test.sh sourced it and ran NOTHING — a lint nobody was running.
# Also directly runnable: `bash tests/test_deprecation_deadlines.sh`.
_DD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_deprecation_deadlines() {
# CANONICAL, not "$_DD_DIR/.." (#155, Bear's review). Every row passes
# "$REPO/..." to grep, so grep echoes the hits back with whatever shape $REPO
# has: an uncanonical "…/tests/.." makes every hit "…/tests/../X", which the
# anchored exclusions below can never match. No row searches tests/ today, so
# nothing was wrong yet — but the first row to search "$REPO" whole would have
# got no exclusions at all, silently including the test's own file and
# tests/logs/.
local REPO; REPO="$(cd "$_DD_DIR/.." && pwd)"
local PASS=0 FAIL=0
# The anchor the exclusions compare against. Same value as $REPO; it has its
# own name so the extracted-block test can point the filter at a fixture repo
# without clobbering its own $REPO.
local RREAL="$REPO"
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL $1"; FAIL=$((FAIL + 1)); }

local MAJOR
MAJOR="$(cut -d. -f1 < "$REPO/VERSION")"
echo "--- deprecation deadlines (current major: $MAJOR) ---"

# >>> dd_grep (#155) -- tests/test_deadline_filter.sh runs this block
# The hits for one row, with THIS REPO's own noise excluded.
#
# WHY anchored (#155): the exclusions used to be plain substrings —
# `grep -v "tests/.tmp\|/logs/\|/roadmap.md\|test_deprecation_deadlines"` —
# matched against paths that are absolute, because every call site passes
# "$REPO/...". Run from a git worktree under tests/.tmp-* (which is where the
# daemon suites must run from under DooD), EVERY hit contains that ancestor
# directory's name, so `hits` came back empty for every row. Empty then means
# opposite things in the two branches: a loud FAIL for a row whose deadline is
# future, and a silent `ok "removed, as committed"` for one whose deadline has
# passed. 6.1.1's gate hit this and reported six "removed" passes having read
# nothing (#151). Anchoring each exclusion to $RREAL makes an ancestor of that
# name irrelevant, and -F makes them literal (the old `.` in "tests/.tmp"
# matched any character).
_dd_grep() {
	grep -rl "$@" 2>/dev/null \
		| grep -vF -e "$RREAL/tests/.tmp" -e "$RREAL/tests/logs/" \
		            -e "$RREAL/docs/roadmap.md" -e "$RREAL/tests/test_deprecation_deadlines.sh" \
		| head -5
}
# <<< dd_grep

# deadline <label> <deadline-major> <grep-args...>
#   Asserts the pattern is ABSENT once $MAJOR >= deadline, PRESENT before it.
deadline() {
    local label="$1" due="$2"; shift 2
    local hits
    hits=$(_dd_grep "$@")
    if [ "$MAJOR" -ge "$due" ]; then
        if [ -z "$hits" ]; then
            ok "$label — removed, as committed for ${due}.0.0"
        else
            bad "$label — ${due}.0.0 committed its removal in docs/roadmap.md, but it is STILL PRESENT:"
            printf '         %s\n' $hits >&2
        fi
    else
        if [ -n "$hits" ]; then
            ok "$label — still present (due ${due}.0.0, not yet reached)"
        else
            bad "$label — already gone, but docs/roadmap.md still promises it for ${due}.0.0 (stale row — update the roadmap)"
        fi
    fi
}

# removed <label> <due-major> <grep-args...>
#   For a commitment delivered EARLY, on the version branch before VERSION
#   reaches <due-major>: asserts the pattern is ABSENT whatever $MAJOR is.
removed() {
    local label="$1" due="$2"; shift 2
    [[ "$due" == *.* ]] || due="$due.0"   # a minor release may remove things too (6.2)
    local hits
    hits=$(_dd_grep "$@")
    if [ -z "$hits" ]; then
        ok "$label — removed (committed for ${due}.0)"
    else
        bad "$label — marked done for ${due}.0 in docs/roadmap.md, but it is PRESENT again:"
        printf '         %s\n' $hits >&2
    fi
}

# ── 5.0.0: legacy env tiers + the container aliaser ────────────────────────
# Match a READ, not a mention. Tests must still NAME the legacy variable in
# order to assert it is ignored (`{ CLAUDEBOX_X: "v" }` as input, expecting no
# effect), and comments describe the removal. Grepping the bare name would flag
# all of that and the check would be permanently red — i.e. useless.
# A read is language-specific syntax:
#   shell   ${CLAUDEBOX_X…             python  environ.get("CLAUDEBOX_X"…
#   ts      env["CLAUDEBOX_X"]  /  env[`CLAUDEBOX_${…}`]
# Note the TS pattern requires the opening BRACKET: prose in a JSDoc block
# writes `CLAUDEBOX_X` in markdown backticks, and matching a bare backtick
# flagged this file's own explanation of the removal.
deadline "legacy CLAUDEBOX_* env READS (shell)" 5 \
    --include=*.sh -e '\${CLAUDEBOX_[A-Z_]' "$REPO/entrypoint.sh" "$REPO/install.sh" "$REPO/.claude/hooks"
deadline "legacy CLAUDEBOX_* env READS (python)" 5 \
    -e 'environ\.get("CLAUDEBOX_\|environ\["CLAUDEBOX_' "$REPO"/*.py
deadline "legacy CLAUDEBOX_* env READS (typescript)" 5 \
    --include=*.ts -e '\["CLAUDEBOX_\|\[`CLAUDEBOX_' "$REPO/dridock-ts/src"
deadline "container env aliaser (_dridock_alias_env)" 5 \
    -e '_dridock_alias_env' "$REPO/entrypoint.sh"

# The CLAUDE_ tier, which 5.0.0 also declared removed. This check did not exist
# in 5.0.0 and ~12 fallbacks survived the release unnoticed (#83) — the
# enforcement test had its own blind spot.
#
# CLAUDE_ is TWO namespaces and only one is ours:
#   (a) Claude Code CLI's own — CLAUDE_CODE_*, CLAUDE_CONFIG_DIR,
#       CLAUDE_PROJECT_DIR. Never part of the 3.0 rename, must survive forever.
#       Dropping these breaks auth outright.
#   (b) dridock's own settings under the upstream-1.x prefix, from when this
#       project was docker-claude-code — CLAUDE_WORKSPACE, CLAUDE_MODE_*, etc.
#
# So this cannot be a bare grep: it excludes (a) by name. That allowlist IS the
# namespace rule — CLAUDE_ means "the Claude CLI's", DRIDOCK_ means "ours" —
# made machine-checkable instead of a convention someone has to remember.
# Adding a genuinely-upstream variable means adding it here, deliberately.
_UPSTREAM_CLAUDE='CLAUDE_CODE_|CLAUDE_CONFIG_DIR|CLAUDE_PROJECT_DIR'
deadline_claude_tier() {
    local due=5 hits
    hits=$(grep -rnE '\$\{DRIDOCK_[A-Z_]+:-\$\{CLAUDE_|\?\? *[a-zA-Z.]*\["CLAUDE_[A-Z_]+"\]|or os\.environ\.get\("CLAUDE_[A-Z_]+"' \
        --include=*.sh --include=*.py --include=*.ts \
        "$REPO/entrypoint.sh" "$REPO/install.sh" "$REPO/dridock-ts/src" "$REPO"/*.py 2>/dev/null \
        | grep -vE "$_UPSTREAM_CLAUDE" | head -5)
    if [ "$MAJOR" -ge "$due" ]; then
        if [ -z "$hits" ]; then
            ok "legacy CLAUDE_* env tier (dridock settings) — removed, as committed for ${due}.0.0"
        else
            bad "legacy CLAUDE_* env tier — ${due}.0.0 committed its removal, but fallbacks remain:"
            printf '         %s\n' "$hits" >&2
        fi
    else
        ok "legacy CLAUDE_* env tier — due ${due}.0.0, not yet reached"
    fi
}
deadline_claude_tier

# ── 6.0.0: the .claudebox -> .dridock migration path ───────────────────────
# Removed by #135 on release-6.0.0, ahead of the VERSION bump that makes 6.0
# official, so this asserts ABSENCE regardless of $MAJOR (a `deadline` would
# read "gone before 6" as a stale row). The legacy-layout error that used to
# point at `dridock migrate` now gives the manual steps (src/services/LegacyLayout.ts).
#
# The pattern names the removed classes exactly. Until #135 it was
# `class .*Migrator`, which also matches DotDirMigrator (#80's ~/.claude fold,
# unrelated and staying), so the "still present" check passed for the wrong
# reason and would have kept passing after the real migrators were deleted.
removed "migrate verb + migrators (#135)" 6 \
    --include=*.ts -e 'autoMigrateIfNeeded\|class \(Workspace\|DataDir\|MachineConfig\|StateDirs\)Migrator\|class MigrateCommand' "$REPO/dridock-ts/src"

# ── 7.0.0: adoption of pre-6.0 containers (#123) ───────────────────────────
# 6.0 names containers by declared identity and adopts `claude-_<path>` ones by
# recreate. The legacy name computation exists only for that adoption; one
# major of overlap, then it goes. Added in the same commit as the code, since
# this check asserts presence until the deadline.
deadline "pre-6.0 container adoption (legacyContainerName)" 7 \
    --include=*.ts -e 'export function legacyContainerName' "$REPO/dridock-ts/src"

echo ""

# --- 6.0.0: `team:` is REQUIRED in .dridock/agents.yml (#136) ----------
# Delivered on release-6.0.0 ahead of the VERSION bump, so this asserts it
# regardless of $MAJOR: going back to optional is a regression at any version.
# Two probes, because the type alone could be made required while the parser
# still let a missing team through.
_ar="$REPO/dridock-ts/src/services/AgentRoster.ts"
if grep -q "readonly team?: string" "$_ar" 2>/dev/null; then
    bad "'team:' is OPTIONAL again in AgentRoster.ts (required since 6.0, #136)"
elif ! grep -q "'team:' is required since dridock 6.0" "$_ar" 2>/dev/null; then
    bad "AgentRoster.ts no longer refuses a roster without 'team:' (#136)"
else
    ok "6.0: 'team:' is required in the roster (#136)"
fi

# --- 7.0.0: `features:`/`plugins:` no longer read from config.yml (#97) ------
# They moved to the tracked .dridock/project.yml in 5.10.0. The union with the
# legacy location is what keeps pre-5.10 projects working; at 7.0 it goes, and
# ProjectConfig must stop consulting configPath for these two keys.
#
# Probe: the resolvers take BOTH paths today. When the deadline lands they
# should take only the project path -- so the two-argument signature is the
# thing that must disappear.
_pc="$REPO/dridock-ts/src/services/ProjectConfig.ts"
if [ "$MAJOR" -ge 7 ]; then
    if grep -q "featuresResolved(configPath: string, projectPath: string)" "$_pc" 2>/dev/null; then
        bad "7.0 reached ($MAJOR.x) but ProjectConfig still unions features:/plugins: out of config.yml — drop the legacy read (#97)"
    else
        ok "7.0: features:/plugins: are read only from project.yml"
    fi
else
    if grep -q "featuresResolved(configPath: string, projectPath: string)" "$_pc" 2>/dev/null; then
        ok "pre-7.0 ($MAJOR.x): config.yml still unioned in for features:/plugins:, as documented"
    else
        bad "the config.yml union for features:/plugins: vanished before its 7.0 deadline (#97) — pre-5.10 projects would silently lose their tooling"
    fi
fi

# 7.0.0: bare DEBUG as the debug switch (#130). DRIDOCK_DEBUG is the setting since
# 6.1; the legacy READS (host env["DEBUG"], entrypoint "${DEBUG:-}", the daemons'
# environ.get("DEBUG") fallback) and the host's extra DEBUG=true forward go at 7.0.
deadline "legacy bare DEBUG reads (#130)" 7 \
    -e 'env\["DEBUG"\]' -e '"\${DEBUG:-}"' -e 'os.environ.get("DEBUG"' -e 'key: "DEBUG"' \
    "$REPO/entrypoint.sh" "$REPO/cron.py" "$REPO/api_server.py" "$REPO/dridock-ts/src/domain/DebugFlag.ts"

# 6.2.0: the framework-bugs drop folder stopped being a channel (#160). Aimed at
# the code that mounted, exported, wrote and surfaced it, never at prose, so the
# row can't pass because only the roadmap mentions it.
removed "framework-bugs drop dir: mount, env, writer, surfacing (#160)" 6.2 \
    -e '/home/claude/framework-bugs' -e 'DRIDOCK_FRAMEWORK_BUGS_DIR' \
    "$REPO/dridock-ts/src/cli/commands/StartCommand.ts" "$REPO/dridock-ts/src/cli/commands/CronModeCommand.ts" \
    "$REPO/entrypoint.sh" "$REPO/cb-report-bug" "$REPO/cb-harness-watch-consults"
# 7.0.0: the verb that still reads pre-6.2 reports out of it.
deadline "dridock framework-bugs verb (#160)" 7 \
    -e 'class FrameworkBugsCommand' "$REPO/dridock-ts/src/cli/commands"

echo ""

echo "  deprecation deadlines: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_deprecation_deadlines)

# Direct invocation (not sourced by test.sh) → run it now.
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_deprecation_deadlines
fi
