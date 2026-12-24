#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# #165: every issue a commit SUBJECT claims as its scope, since the last release
# tag, appears in the CHANGELOG above that tag's own heading -- i.e. in
# [Unreleased], or in a newer release section the release commit has already
# opened. See the WHY NOT under _cc_window for why it is not [Unreleased] alone.
#
# WHY: #156 merged with no CHANGELOG entry at all. Nothing noticed; Bear caught
# it reading back over his own merge, after the fact. The release process says
# to add an entry and a prose instruction does not hold (the same reasoning that
# put deprecation deadlines under test, #82).
#
# WHAT IT ASSERTS, and nothing more: presence of the NUMBER. It cannot tell
# whether the entry describes the change -- #156's entry could have said anything
# and this would pass. The reviewer still reads the entry.
#
# SUBJECTS, NOT BODIES, and only the CONVENTIONAL SCOPE within a subject:
# `fix(#153): …` claims #153. A trailing `(#84)`, a `per Bear #49`, a `closes
# #47`, a body's "same class as #30" are CITATIONS -- the issue is mentioned, not
# worked on -- and demanding a changelog entry for a cited issue would go red
# while every rule was being followed. Measured over this repo's whole history:
# 308 `#N` occurrences in subjects, 244 in the conventional scope, and the 64 the
# scope form ignores are all citations (release commits naming their headline
# issue, docs cross-refs, "per Bear #NN"). The cost is a commit that references
# its issue OUTSIDE the scope is not counted; the convention in CLAUDE.md is the
# scope form, so that is the side to err on.
#
# NOT ASSERTED (deliberately, each one a thing this will not catch):
#   - an entry whose text is wrong, or describes the wrong change;
#   - an entry with no commit (a forward-looking note would go red);
#   - a change committed with no issue in its scope at all.
#
# If a change genuinely warrants no entry, the honest move is a one-line entry
# saying so -- not an exemption list here. An exemption list is where this test
# would go to die.
#
# A RANGE IT CANNOT COMPUTE IS A LOUD SKIP, NEVER A PASS (shallow clone, fresh
# fork, tags not fetched): a green from a test that did nothing is worse than no
# test at all.

_CC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ─── pure helpers: file in, lines out, so cases can drive them with fixtures ───

# Issue numbers claimed by the conventional scope of each subject on stdin.
# `fix(#153): …` and `feat(#82)!: …` claim theirs; `chore(release): … (#84)`
# claims nothing, because its leading scope is `release`.
_cc_scope_issues() {
	sed -nE 's/^[a-z]+\(([^)]*)\)!?:.*/\1/p' | grep -oE '#[0-9]+' | tr -d '#' | sort -un
}

# The CHANGELOG window that counts as "written since tag $2": from the
# [Unreleased] heading down to, but NOT including, that tag's own heading
# (`## [6.1.2]` for `v6.1.2`). Exact string match at column 1, no regex, so a
# version's dots can't act as wildcards.
#
# WHY NOT just [Unreleased] (Bear, #165 review): the release commit moves the
# entries under `## [X.Y.Z]` and leaves [Unreleased] empty (docs/versioning.md:71),
# and the whole gate then runs on that commit BEFORE the tag exists. So
# `git describe` still finds the PREVIOUS tag, every issue of the release is
# claimed, and [Unreleased] holds none of them. Measured on the two real release
# commits: 70fcf70 reported 145 147 148 149 150 152 missing and 7c4497e reported
# 154 155 156 157 158 -- every claimed issue, both times, with every rule being
# followed. That is the #149/#152 failure mode, in the test written to prevent
# this class. The window above the last tag's heading is the same range the
# commits come from, and covers both states.
#
# Prints the window; exits 2 if there is no [Unreleased] heading, 3 if the tag's
# own heading is absent. Without 3 the window would silently become the whole
# file, and any released mention would satisfy a current claim.
_cc_window() {
	awk -v stop="## [${2#v}]" '
		index($0, "## [Unreleased]") == 1 { seen_unrel = 1; f = 1; next }
		index($0, stop) == 1             { seen_stop = 1; f = 0 }
		f { print }
		END { if (!seen_unrel) exit 2; if (!seen_stop) exit 3 }
	' "$1"
}

# $1 = file of commit subjects, $2 = CHANGELOG file, $3 = the tag the range
# starts at. Prints the claimed issue numbers absent from the window, one per
# line, or a single `WINDOW-ERROR:<rc>` line if the window couldn't be cut --
# never silence, which would read as "nothing missing".
_cc_missing() {
	local win rc n
	win="$(_cc_window "$2" "$3")"; rc=$?
	if [ "$rc" -ne 0 ]; then echo "WINDOW-ERROR:$rc"; return 0; fi
	while read -r n; do
		[ -n "$n" ] || continue
		# `#15` must not be satisfied by `#153`: require a non-digit or EOL after.
		printf '%s\n' "$win" | grep -qE "#$n([^0-9]|\$)" || echo "$n"
	done < <(_cc_scope_issues < "$1")
}

# The subjects this test actually reads, for repo $1. --format=%s is what keeps
# bodies out; --no-merges keeps a merge commit's boilerplate subject out.
_cc_subjects_since() {
	git -C "$1" log --no-merges --format='%s' "$2"..HEAD
}

# Most recent reachable vX.Y.Z tag for repo $1, or `ERR:<git's own message>`.
# Carrying git's words matters (Bear, #165 review): discarding stderr and
# advising "fetch tags" would give that advice for "dubious ownership" too,
# which is the wrong fix and sends the reader somewhere useless.
_cc_last_tag() {
	local out
	if out="$(git -C "$1" describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' 2>&1)"; then
		printf '%s\n' "$out"
	else
		printf 'ERR:%s\n' "$(printf '%s' "$out" | head -1)"
	fi
}

test_changelog_complete() {
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- CHANGELOG completeness since the last tag (#165) ---"

local tmp; tmp="$(mktemp -d)"
local repo="$_CC_DIR/.."
local miss

cat > "$tmp/subj" <<'SUBJ'
fix(#901): a thing
docs(#902): another thing
SUBJ

# ── 1. Negative control: the detector fires when entries are absent. Without
#       this, every case below could pass on a detector that never reports.
printf '## [Unreleased]\n\n### Fixed\n\n- nothing to do with either.\n\n## [1.0.0] - 2020-01-01\n' > "$tmp/cl"
miss="$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0 | tr '\n' ' ')"
[ "$miss" = "901 902 " ] && ok "control: two claimed issues, neither in the window → both reported" \
	|| bad "control reported '$miss', expected '901 902 '"

# ── 2. The pass case.
printf '## [Unreleased]\n\n### Fixed\n\n- a thing (#901).\n- another thing (#902).\n\n## [1.0.0] - 2020-01-01\n' > "$tmp/cl"
[ -z "$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0)" ] && ok "both present in the window → nothing reported" \
	|| bad "reported '$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0 | tr '\n' ' ')' when both were present"

# ── 3. The last tag's own section cannot satisfy it: the window stops above it.
printf '## [Unreleased]\n\n## [1.0.0] - 2020-01-01\n\n- a thing (#901).\n- another (#902).\n' > "$tmp/cl"
miss="$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0 | tr '\n' ' ')"
[ "$miss" = "901 902 " ] && ok "entries in the LAST TAG's own section don't count — the window ends above its heading" \
	|| bad "the tag's own section satisfied the check: '$miss'"

# ── 4. The release-commit state: entries moved into a NEW section that is still
#       above the last tag's heading DO count, with [Unreleased] left empty.
#       This is the state the whole release gate runs in, before the tag exists.
printf '## [Unreleased]\n\n## [1.1.0] - 2020-06-01\n\n- a thing (#901).\n- another (#902).\n\n## [1.0.0] - 2020-01-01\n' > "$tmp/cl"
[ -z "$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0)" ] \
	&& ok "release-commit state: an empty [Unreleased] plus a new section above the tag's heading passes" \
	|| bad "the release-commit state reported '$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0 | tr '\n' ' ')'"

# ── 5. Citations are not claims. Every form measured in this repo's history.
cat > "$tmp/subj-cite" <<'SUBJ'
chore(release): 5.1.1 — browser-bridge Chrome quiet-profile fix (#901)
docs(spec): agent-teams §3 — a boundary (per Bear #902)
chore(release)!: 4.0.0 — retire the bash wrapper (BREAKING; closes #903)
docs: cross-ref the surrounding docs to #904's mechanism
release: 6.1.2
SUBJ
[ -z "$(_cc_scope_issues < "$tmp/subj-cite")" ] \
	&& ok "a cited issue claims nothing: trailing (#N), 'per Bear #N', 'closes #N', a scopeless subject" \
	|| bad "citations were read as claims: $(_cc_scope_issues < "$tmp/subj-cite" | tr '\n' ' ')"

# ── 6. Both conventional spellings ARE claims, including the breaking `!`.
printf 'feat(#905)!: a breaking thing\nfix(#906): a fix\n' > "$tmp/subj-claim"
[ "$(_cc_scope_issues < "$tmp/subj-claim" | tr '\n' ' ')" = "905 906 " ] \
	&& ok "'feat(#905)!:' and 'fix(#906):' both claim their issue" \
	|| bad "claims read as '$(_cc_scope_issues < "$tmp/subj-claim" | tr '\n' ' ')'"

# ── 7. #15 is not satisfied by #153 (substring).
printf 'fix(#15): a thing\n' > "$tmp/subj-sub"
printf '## [Unreleased]\n\n- unrelated (#153).\n\n## [1.0.0] - 2020-01-01\n' > "$tmp/cl"
[ "$(_cc_missing "$tmp/subj-sub" "$tmp/cl" v1.0.0)" = "15" ] \
	&& ok "#15 is not satisfied by a mention of #153" \
	|| bad "#15 was satisfied by #153 (reported '$(_cc_missing "$tmp/subj-sub" "$tmp/cl" v1.0.0)')"

# ── 8. A version's dots are not wildcards: `## [1X0X0]` must not stop the window.
printf '## [Unreleased]\n\n## [1X0X0] - 2020-01-01\n\n- a thing (#901).\n- another (#902).\n\n## [1.0.0] - 2020-02-02\n' > "$tmp/cl"
[ -z "$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0)" ] \
	&& ok "the stop heading is matched literally, so '1X0X0' doesn't end the window for tag v1.0.0" \
	|| bad "a dotted version behaved as a regex: '$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0 | tr '\n' ' ')'"

# ── 9. No [Unreleased] heading → loud, not a pass. Silence would read as
#       "nothing missing", which is the never-silently-discard class.
printf '## [1.0.0] - 2020-01-01\n\n- a thing (#901).\n' > "$tmp/cl"
[ "$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0)" = "WINDOW-ERROR:2" ] \
	&& ok "a CHANGELOG with no [Unreleased] heading is reported, not passed" \
	|| bad "missing [Unreleased] gave '$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0)'"

# ── 10. The tag's own heading absent → loud. Otherwise the window would be the
#        whole file and any released mention would satisfy a current claim.
printf '## [Unreleased]\n\n## [2.0.0] - 2021-01-01\n\n- a thing (#901).\n- another (#902).\n' > "$tmp/cl"
[ "$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0)" = "WINDOW-ERROR:3" ] \
	&& ok "a CHANGELOG with no heading for the last tag is reported, not passed" \
	|| bad "missing tag heading gave '$(_cc_missing "$tmp/subj" "$tmp/cl" v1.0.0)'"

# ── 11. The live reader keeps bodies and merge subjects out. Asserted on the
#        function that runs, not on a comment claiming it does.
local src; src="$(declare -f _cc_subjects_since)"
[[ "$src" == *"--format='%s'"* ]] && [[ "$src" == *"--no-merges"* ]] \
	&& ok "the live reader uses --format='%s' (no bodies) and --no-merges" \
	|| bad "_cc_subjects_since no longer restricts to subjects or excludes merges: $src"

# ── 12. No reachable tag → the reason is carried, in git's own words.
local bare="$tmp/bare"; mkdir -p "$bare"
# swallow-ok: some git versions refuse `init -q <dir>` from inside another repo and some refuse the `.` form; whichever fails, the other runs, and a real failure surfaces as the commit on the next line failing
git -C "$bare" init -q . 2>/dev/null || git init -q "$bare"
git -C "$bare" -c user.email=t@t -c user.name=t commit -q --allow-empty -m "fix(#907): untagged"
local notag; notag="$(_cc_last_tag "$bare")"
[[ "$notag" == ERR:* ]] && [ "$notag" != "ERR:" ] \
	&& ok "a repo with no vX.Y.Z tag reports git's own reason: '${notag#ERR:}'" \
	|| bad "_cc_last_tag returned '$notag' in a repo with no tags (expected ERR: plus git's message)"

# ── 13. Not a git repo at all → also carried, and distinguishable from the above.
local norepo; norepo="$(_cc_last_tag "$tmp")"
[[ "$norepo" == ERR:* ]] && [ "$norepo" != "$notag" ] \
	&& ok "outside a git repo the reason differs from 'no tags': '${norepo#ERR:}'" \
	|| bad "_cc_last_tag outside a repo gave '$norepo'"

# ── 14. REPLAY of the regression this exists for, against real history rather
#        than a fixture written to match the detector. #156 merged with no entry;
#        `6f47918` added it. Unreachable commits (shallow clone) are a loud skip.
#        Guard on every commit the replays actually READ, and assert each one's
#        claimed set is non-empty before asserting on it: an unreachable rev
#        makes `git show` write an empty file and `git log` print nothing, and a
#        replay over two empty files passes while testing nothing (Bear, #165
#        review -- the first guard checked three revs, two of which the body
#        never used, and missed two it did).
local r_before="371f553" r_after="6f47918" base="v6.1.1" gate="7c4497e"
local have=1 rev
for rev in "$r_before" "$r_after" "$base" "$gate"; do
	git -C "$repo" rev-parse -q --verify "$rev^{commit}" >/dev/null 2>&1 || have=0
done
if [ "$have" -eq 1 ]; then
	git -C "$repo" log --no-merges --format='%s' "$base".."$r_before" > "$tmp/h1-subj"
	git -C "$repo" show "$r_before":CHANGELOG.md > "$tmp/h1-cl"
	[ -n "$(_cc_scope_issues < "$tmp/h1-subj")" ] && [ -s "$tmp/h1-cl" ] \
		&& ok "replay inputs at $r_before are non-empty, so the two cases below assert on something" \
		|| bad "replay inputs at $r_before are empty: subjects claim '$(_cc_scope_issues < "$tmp/h1-subj" | tr '\n' ' ')', CHANGELOG $(wc -c < "$tmp/h1-cl") bytes"
	[ "$(_cc_missing "$tmp/h1-subj" "$tmp/h1-cl" "$base" | tr -d '\n')" = "156" ] \
		&& ok "replay: at $r_before, the real tree that shipped #156 with no entry, it reports exactly 156" \
		|| bad "replay at $r_before reported '$(_cc_missing "$tmp/h1-subj" "$tmp/h1-cl" "$base" | tr '\n' ' ')', expected 156"
	git -C "$repo" log --no-merges --format='%s' "$base".."$r_after" > "$tmp/h2-subj"
	git -C "$repo" show "$r_after":CHANGELOG.md > "$tmp/h2-cl"
	[ -z "$(_cc_missing "$tmp/h2-subj" "$tmp/h2-cl" "$base")" ] \
		&& ok "replay: at $r_after, the commit that added the entry, it reports nothing" \
		|| bad "replay at $r_after reported '$(_cc_missing "$tmp/h2-subj" "$tmp/h2-cl" "$base" | tr '\n' ' ')'"
	# 14b. The release-gate state, on the real commit the 6.1.2 gate ran against:
	#      [Unreleased] empty, every issue under the new `## [6.1.2]` heading, and
	#      the tag not yet created, so the range still starts at v6.1.1.
	git -C "$repo" log --no-merges --format='%s' "$base".."$gate" > "$tmp/h3-subj"
	git -C "$repo" show "$gate":CHANGELOG.md > "$tmp/h3-cl"
	[ -n "$(_cc_scope_issues < "$tmp/h3-subj")" ] && [ -s "$tmp/h3-cl" ] \
		&& ok "replay inputs at $gate are non-empty, so the gate case below asserts on something" \
		|| bad "replay inputs at $gate are empty: subjects claim '$(_cc_scope_issues < "$tmp/h3-subj" | tr '\n' ' ')', CHANGELOG $(wc -c < "$tmp/h3-cl") bytes"
	[ -z "$(_cc_missing "$tmp/h3-subj" "$tmp/h3-cl" "$base")" ] \
		&& ok "replay: the real 6.1.2 release commit ($gate, pre-tag) passes — the gate state is not a failure" \
		|| bad "the 6.1.2 release commit reported '$(_cc_missing "$tmp/h3-subj" "$tmp/h3-cl" "$base" | tr '\n' ' ')' (Bear's #165 blocker)"
else
	ok "NOTE: replay skipped — one of $base $r_before $r_after $gate is not reachable here (a shallow clone has none); the cases above still hold"
fi

# ── 15. LIVE: this repo, this CHANGELOG.
local tag; tag="$(_cc_last_tag "$repo")"
if [ -z "$tag" ] || [[ "$tag" == ERR:* ]]; then
	bad "SKIP: no reachable vX.Y.Z tag from HEAD, so the range can't be computed. git said: '${tag#ERR:}'. Not asserting anything."
else
	_cc_subjects_since "$repo" "$tag" > "$tmp/live-subj"
	local claimed; claimed="$(_cc_scope_issues < "$tmp/live-subj" | tr '\n' ' ')"
	if [ -z "$claimed" ]; then
		ok "NOTE: no commit since $tag claims an issue in its scope, so there is nothing to require (a just-tagged tip looks like this)"
	else
		miss="$(_cc_missing "$tmp/live-subj" "$repo/CHANGELOG.md" "$tag" | tr '\n' ' ')"
		[ -z "$miss" ] \
			&& ok "every issue claimed since $tag is in the CHANGELOG above its heading: $claimed" \
			|| bad "claimed since $tag but missing: $miss (add an entry; if the change truly warrants none, say that in a one-line entry)"
	fi
fi

rm -rf "$tmp"
echo "  changelog completeness: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_changelog_complete)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
	ALL_TESTS=()
	test_changelog_complete
fi
