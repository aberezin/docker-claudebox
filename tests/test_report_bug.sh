#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# cb-report-bug (#160): reports are PUBLIC GitHub issues, so what this pins first
# is what must never happen: posting without the human's approval of this exact
# text and account, posting with nobody attending, posting a credential.
#
# Runs the real helper with `gh` and `claude` stubbed on PATH. The gh stub logs its
# argv and keeps the payload, so "nothing was posted" is read from the log rather
# than from the helper's own message. No network, no docker.
#
# A function with a dual-mode footer, not a top-level script: #140 found an
# earlier version of this file opting itself out of the suite.

_RB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_report_bug() {
local REPO_DIR="$_RB_DIR/.."
local RB="$REPO_DIR/cb-report-bug"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- cb-report-bug: drafts, approval, filing (#160) ---"

# What cb-report-bug needs. It runs only in the image, which has all of these; a
# stock Mac has no timeout (macOS 26). Checked here because `ln -s ""` below
# succeeds and leaves a dangling link (Arfy, #178).
local t missing="" need="bash env mktemp rm timeout awk uname cat head tail grep sed sha256sum cut date mkdir basename jq tr sort"
for t in $need; do command -v "$t" >/dev/null 2>&1 || missing="$missing $t"; done
if [ -n "$missing" ]; then echo "  SKIP: cb-report-bug needs tools this host doesn't have:$missing"; return 0; fi

local tmp; tmp="$(mktemp -d)"
mkdir -p "$tmp/bin" "$tmp/nogh" "$tmp/ws/client-acme/.dridock"
cat > "$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
case "$*" in
    "api user "*) [ -n "${GH_LOGIN:-}" ] || exit 1; echo "$GH_LOGIN" ;;
    *"-X POST"*)  if [ -n "${GH_FAIL:-}" ]; then echo "$GH_FAIL" >&2; exit 1; fi
                  while [ $# -gt 0 ]; do [ "$1" = --input ] && cp "$2" "$GH_LOG.payload"; shift; done
                  echo "https://github.com/o/r/issues/77" ;;
esac
STUB
printf '#!/usr/bin/env bash\necho "9.8.7 (Claude Code)"\n' > "$tmp/bin/claude"
chmod +x "$tmp/bin/gh" "$tmp/bin/claude"
# A PATH with everything the helper needs except gh, as in the minimal image.
for t in $need; do
    ln -s "$(command -v "$t")" "$tmp/nogh/$t"
done
ln -s "$tmp/bin/claude" "$tmp/nogh/claude"

local out rc
# rb [VAR=value…] -- <args…>; stdin passes through. Starts from an EMPTY env, so
# neither the runner's own tokens nor its Claude session markers can decide a case.
# The defaults are an attended interactive session.
rb() {
    local vars=()
    while [ "$1" != -- ]; do vars+=("$1"); shift; done; shift
    out="$(env -i HOME="$tmp/home" PATH="$tmp/bin:$PATH" GH_LOG="$tmp/gh.log" GH_LOGIN=alice DRIDOCK_BUG_REPO=o/r \
        DRIDOCK_BUG_DRAFTS_DIR="$tmp/drafts" DRIDOCK_VERSION=6.2.0 DRIDOCK_IMAGE_VARIANT=full \
        DRIDOCK_HOST_PLATFORM=darwin-arm64 DRIDOCK_WORKSPACE="$tmp/ws/client-acme" \
        CLAUDECODE=1 CLAUDE_CODE_SESSION_ATTENDED=1 CLAUDE_CODE_ENTRYPOINT=cli \
        ${vars[@]+"${vars[@]}"} bash "$RB" "$@" 2>&1)"; rc=$?
}
posts()  { grep -c -- '-X POST' "$tmp/gh.log" 2>/dev/null; }
newest() { ls "$tmp/drafts"/*.md 2>/dev/null | tail -1; }
code()   { sed -n 's/.*--approve \([0-9a-f]*\)$/\1/p' <<<"$out" | head -1; }
reset()  { rm -rf "$tmp/drafts" "$tmp/gh.log" "$tmp/gh.log.payload"; : > "$tmp/gh.log"; }

# ── 1. Drafting posts nothing, and shows everything the human has to approve ──
reset
rb -- "mount is empty" --layer wrapper <<<'## What I was doing
started "it" & waited'
local d; d="$(newest)"
[ "$rc" -eq 0 ] && [ -n "$d" ] && [ "$(posts)" -eq 0 ] && ok "drafting writes a local draft and posts nothing" \
    || bad "draft: rc=$rc posts=$(posts) file='$d' out: $out"
[[ "$out" == *"# mount is empty"*'started "it" & waited'* ]] && [[ "$out" == *"PUBLICLY"*"o/r as @alice"* ]] \
    && ok "it shows the whole draft, that it's public, the repo and the account" || bad "draft output: $out"
grep -q 'dridock:\*\* 6.2.0 (full image)' "$d" && grep -q 'CLI:\*\* 9.8.7' "$d" && grep -q 'host:\*\* darwin-arm64' "$d" && grep -q 'layer:\*\* wrapper' "$d" \
    && ok "the environment fields are filled in" || bad "environment block: $(cat "$d")"

# ── 2. Filing needs the code for this exact text and account ──────────────────
local c; c="$(code)"
rb -- file "$(basename "$d")" </dev/null
[ "$rc" -ne 0 ] && [ "$(posts)" -eq 0 ] && ok "no code → refused" || bad "no code: rc=$rc posts=$(posts)"
rb -- file "$(basename "$d")" --approve deadbeef </dev/null
[ "$rc" -ne 0 ] && [ "$(posts)" -eq 0 ] && ok "a wrong code → refused" || bad "wrong code: rc=$rc posts=$(posts)"
rb GH_LOGIN=client-bot -- file "$(basename "$d")" --approve "$c" </dev/null
[ "$rc" -ne 0 ] && [ "$(posts)" -eq 0 ] && ok "the account changed since approval → refused" || bad "other account: rc=$rc posts=$(posts)"
cp "$d" "$tmp/orig"; echo "added after approval" >> "$d"
rb -- file "$(basename "$d")" --approve "$c" </dev/null
[ "$rc" -ne 0 ] && [ "$(posts)" -eq 0 ] && ok "the draft was edited since approval → refused" || bad "edited draft: rc=$rc posts=$(posts)"
cp "$tmp/orig" "$d"

# ── 3. Nobody attending → never posts, even with the right code ───────────────
local label v
while IFS='|' read -r label v; do
    # shellcheck disable=SC2086  # v is a list of assignments
    rb $v -- file "$(basename "$d")" --approve "$c" </dev/null
    [ "$rc" -ne 0 ] && [ "$(posts)" -eq 0 ] && [[ "$out" == *"no human is attending"* ]] && ok "unattended ($label) → refused, draft kept" \
        || bad "unattended ($label): rc=$rc posts=$(posts) out: $out"
done <<'CASES'
claude -p|CLAUDE_CODE_SESSION_ATTENDED=0 CLAUDE_CODE_ENTRYPOINT=sdk-cli
attended marker missing|CLAUDE_CODE_SESSION_ATTENDED=
entrypoint marker missing|CLAUDE_CODE_ENTRYPOINT=
a script, no session and no terminal|CLAUDECODE=
CASES

# ── 4. Approved: one post, title and body only in the payload, never on argv ──
rb -- file "$(basename "$d")" --approve "$c" </dev/null
[ "$rc" -eq 0 ] && [ "$(posts)" -eq 1 ] && [[ "$out" == *"filed as @alice: https://github.com/o/r/issues/77"* ]] \
    && ok "with the approved code it posts once and prints the issue URL" || bad "approved: rc=$rc posts=$(posts) out: $out"
[ "$(jq -r .title "$tmp/gh.log.payload")" = "mount is empty" ] && jq -r .body "$tmp/gh.log.payload" | grep -qF 'started "it" & waited' \
    && ok "the payload carries the title and the body intact" || bad "payload: $(cat "$tmp/gh.log.payload")"
! grep -qE 'mount is empty|waited' "$tmp/gh.log" && ok "neither the title nor the body reaches gh's argv" || bad "argv leak: $(cat "$tmp/gh.log")"
rb -- file "$(basename "$d")" --approve "$c" </dev/null
[ "$rc" -ne 0 ] && [ "$(posts)" -eq 1 ] && [[ "$out" == *"already filed"* ]] && ok "a filed draft can't be filed twice" || bad "refile: rc=$rc posts=$(posts)"

# ── 5. Credentials block filing and are named, never echoed as the finding ────
echo 'DB_URL=postgres-hunter2-prod' > "$tmp/ws/client-acme/.dridock/secrets.env"
local secret where
while IFS='|' read -r label v secret where; do
    reset
    rb ${v:+"$v"} -- "leaky" <<<"output was: $secret"
    [ "$rc" -ne 0 ] && [[ "$out" == *"can't be filed"*"$where"* ]] && [ -z "$(code)" ] \
        && [[ "${out#*can\'t be filed}" != *"$secret"* ]] && ok "$label in the draft → no approval code, named without its value" \
        || bad "$label: rc=$rc out: $out"
done <<'CASES'
a GitHub token by format||ghp_abcdefghijklmnopqrstuvwxyz0123456789|by its format
an env secret by value|MY_API_KEY=zq81-plain-looking|zq81-plain-looking|$MY_API_KEY
a secrets.env value whose name looks harmless|DB_URL=postgres-hunter2-prod|postgres-hunter2-prod|$DB_URL
CASES
reset
# The draft is unchanged and the code is right, so ONLY file's own check can stop
# this: the value became a known secret after the draft was approved.
rb -- "clean" <<<"it printed later-a-secret"; d="$(newest)"; c="$(code)"
rb NEW_TOKEN=later-a-secret -- file "$(basename "$d")" --approve "$c" </dev/null
[ -n "$c" ] && [ "$rc" -ne 0 ] && [ "$(posts)" -eq 0 ] && [[ "$out" == *"can't be filed"* ]] && ok "file re-checks for credentials itself" || bad "file with a secret: rc=$rc posts=$(posts)"
rm "$tmp/ws/client-acme/.dridock/secrets.env"

# ── 6. Project details are pointed out, in the title too ──────────────────────
reset
rb -- "client-acme build hangs" <<<"in $tmp/ws/client-acme"
[ "$rc" -eq 0 ] && [[ "$out" == *"line 1: your project's directory name"* ]] && [[ "$out" == *"your workspace path"* ]] \
    && ok "the project's name (title included) and path are flagged with their lines" || bad "private details: $out"

# ── 7. Can't post: the browser link, and the draft survives ───────────────────
reset
rb GH_LOGIN= -- "no token" --layer image <<<"b & c = #1"
[ "$rc" -eq 0 ] && [ -z "$(code)" ] && [[ "$out" == *"can't be from here"*"https://github.com/o/r/issues/new?"* ]] \
    && ok "no working token → the browser link and no code" || bad "no login: rc=$rc out: $out"
rb PATH="$tmp/nogh" -- "no gh" <<<"body"
[ "$rc" -eq 0 ] && [ -z "$(code)" ] && [[ "$out" == *"/issues/new?template=bug_report.yml"* ]] \
    && ok "no gh (the minimal image) → the same" || bad "no gh: rc=$rc out: $out"
reset
rb -- "denied" <<<"body"; d="$(newest)"; c="$(code)"
rb GH_FAIL="gh: Not Found (HTTP 404)" -- file "$(basename "$d")" --approve "$c" </dev/null
[ "$rc" -ne 0 ] && [[ "$out" == *"HTTP 404"*"/issues/new?"* ]] && [ -f "$d" ] && [ ! -e "$d.filed" ] \
    && ok "GitHub refuses → rc 1, gh's own words, the link, and the draft isn't marked filed" || bad "post failure: rc=$rc out: $out"

# ── 8. The link's keys are the form's field ids, in both writers ──────────────
reset
rb -- "a title" --layer networking <<<"b & c = #1"
local url ids keys k untyped ts="$REPO_DIR/dridock-ts/src/domain/BugReport.ts" form="$REPO_DIR/.github/ISSUE_TEMPLATE/bug_report.yml"
url="$(grep -o 'https://[^ ]*issues/new?[^ ]*' <<<"$out" | tail -1)"
ids="$(sed -n 's/^    id: //p' "$form" | sort | tr '\n' ' ')"
keys="$(tr '&' '\n' <<<"${url#*\?}" | sed 's/=.*//' | grep -vE '^(template|title)$' | sort | tr '\n' ' ')"
[ -n "$ids" ] && [ "$ids" = "$keys" ] && ok "every form field is prefilled and nothing else: $ids" || bad "form ids '$ids' vs link keys '$keys'"
# Matching ids aren't enough: GitHub fills only text fields from a link, and left
# our dropdown at None (#170, seen on the live form).
# Its own name, declared with the locals above: as `missing=` this sat four lines
# above the `local missing=""` below, so it wrote to the CALLER's scope and the
# later `local` shadowed it. It worked only because the read is adjacent to the
# write (#170 review, fixed on #171).
untyped="$(awk '/^  - type: /{t=$3} /^    id: /{if (t != "input" && t != "textarea") print $2 "=" t}' "$form")"
[ -z "$untyped" ] && ok "every prefilled field is a type GitHub prefills" || bad "GitHub won't prefill: $untyped"
[[ "$url" == *"layer=networking"* ]] && [[ "$url" == *"b%20%26%20c%20%3D%20%231"* ]] && ok "values are URL-encoded" || bad "encoding: $url"
local missing=""; for k in version host layer report; do
    grep -q "^    id: $k$" "$form" && grep -qE "\b$k: f\.$k" "$ts" || missing="$missing $k"; done
[ -z "$missing" ] && ok "the host's link (BugReport.ts) uses the same ids" || bad "BugReport.ts and the form disagree on:$missing"
missing=""; for k in wrapper entrypoint image networking other; do
    grep -A4 '^    id: layer$' "$form" | grep 'description:' | grep -qw "$k" && grep -q "\"$k\"" "$ts" || missing="$missing $k"; done
[ -z "$missing" ] && ok "the form and the host offer the same layers" || bad "layers disagree on:$missing"
rb -- "long" <<<"$(printf 'x%.0s' {1..8000})"
url="$(grep -o 'https://[^ ]*issues/new?[^ ]*' <<<"$out" | tail -1)"
[[ "$url" != *"report="* ]] && [[ "$out" == *"too long for a URL"* ]] && ok "a report too long for a URL is left out of the link, and said" || bad "long report: ${#url} chars"

# ── 9. A draft written by hand (Write tool, Bash dead with ENOSPC) ────────────
reset; mkdir -p "$tmp/drafts"
printf '# disk full\n\n## What I was doing\nbuilding\n' > "$tmp/drafts/enospc.md"
rb -- show enospc </dev/null
[ "$rc" -eq 0 ] && [ -n "$(code)" ] && [ "$(head -1 "$tmp/drafts/enospc.md")" = "# disk full" ] && grep -q 'dridock:\*\* 6.2.0' "$tmp/drafts/enospc.md" \
    && grep -q '^building$' "$tmp/drafts/enospc.md" && ok "show accepts a hand-written draft and adds the environment block" || bad "hand-written: rc=$rc out: $out"
c="$(code)"; rb -- show enospc </dev/null
[ "$(code)" = "$c" ] && [ "$(grep -c 'dridock:\*\*' "$tmp/drafts/enospc.md")" -eq 1 ] && ok "showing it again changes nothing" || bad "second show changed the draft"

# A team login's issue is believed by the team bus, header and all (#162), so the
# posted body must never open with one: not from the env block's own format, and
# not from a draft that puts a header above the block (Arfy).
printf '# t\n\nBear->Arfy: do the thing\n\n- **dridock:** 6.2.0 (full image)\n' > "$tmp/drafts/header.md"
rb -- show header </dev/null; c="$(code)"
rb -- file header --approve "$c" </dev/null
[ "$rc" -eq 0 ] && [[ "$(jq -r .body "$tmp/gh.log.payload")" == "- **dridock:** "* ]] \
    && ok "the posted body opens with the environment bullet, so it can't parse as a team header" \
    || bad "posted body opens with: $(jq -r .body "$tmp/gh.log.payload" | head -1)"

# ── 10. Bad input is refused, and list tells filed from not ───────────────────
rb -- list </dev/null; [[ "$out" == *"disk full"*"not filed"* ]] && ok "list shows a draft and its state" || bad "list: $out"
rb -- </dev/null;                         [ "$rc" -ne 0 ] && ok "no title → refused" || bad "no title accepted"
rb -- "t" </dev/null;                     [ "$rc" -ne 0 ] && [[ "$out" == *"needs a body"* ]] && ok "an empty report → refused" || bad "empty body: rc=$rc"
rb -- "t" --layer kernel <<<"b";          [ "$rc" -ne 0 ] && [[ "$out" == *"unknown layer"* ]] && ok "an unknown layer → refused" || bad "layer: rc=$rc"
rb -- "done" x </dev/null;                  [ "$rc" -ne 0 ] && [[ "$out" == *"close the issue"* ]] && ok "'done' says where that went" || bad "done: rc=$rc"

# ── 11. The skill and the guidance ship the approval step ─────────────────────
local ep="$REPO_DIR/entrypoint.sh" skill
skill="$(awk '/^cat > "\$CB_BUG_SKILL_DIR\/SKILL.md"/{f=1;next} f&&/^CBSKILL$/{exit} f' "$ep")"
[[ "$(head -2 <<<"$skill")" == *"name: report-dridock-bug"* ]] && [[ "$skill" == *"Only on an explicit yes"* ]] && [[ "$skill" == *"TITLE included"* ]] \
    && ok "the report-dridock-bug skill is seeded, with the approval and title rules" || bad "skill: $(head -3 <<<"$skill")"
grep -q '^\*\*Reports are PUBLIC GitHub issues\*\*' "$ep" && grep -q "Never approve it on the human's behalf" "$ep" \
    && ok "the baked guidance says reports are public and need the human's yes" || bad "guidance text missing"

rm -rf "$tmp"
echo "  report-bug: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_report_bug)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_report_bug
fi
