#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# #165: every issue a commit SUBJECT claims as its scope, since the last release
# tag, appears in the CHANGELOG's [Unreleased] section.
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

# The [Unreleased] section of the CHANGELOG on stdin (exclusive of the next
# `## [` heading, so a released section can never satisfy an assertion).
_cc_unreleased() {
	awk '/^## \[Unreleased\]/{f=1;next} /^## \[/{f=0} f'
}

# $1 = file of commit subjects, $2 = CHANGELOG file. Prints the claimed issue
# numbers absent from [Unreleased], one per line.
_cc_missing() {
	local unrel n
	unrel="$(_cc_unreleased < "$2")"
	while read -r n; do
		[ -n "$n" ] || continue
		# `#15` must not be satisfied by `#153`: require a non-digit or EOL after.
		printf '%s\n' "$unrel" | grep -qE "#$n([^0-9]|\$)" || echo "$n"
	done < <(_cc_scope_issues < "$1")
}

# The subjects this test actually reads, for repo $1. --format=%s is what keeps
# bodies out; --no-merges keeps a merge commit's boilerplate subject out.
_cc_subjects_since() {
	git -C "$1" log --no-merges --format='%s' "$2"..HEAD
}

# Most recent reachable vX.Y.Z tag for repo $1, or nothing.
_cc_last_tag() {
	git -C "$1" describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null
}

test_changelog_complete() {
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- CHANGELOG completeness since the last tag (#165) ---"

local tmp; tmp="$(mktemp -d)"
local repo="$_CC_DIR/.."

# ── 1. Negative control: the detector fires when entries are absent. Without
#       this, every case below could pass on a detector that never reports.
cat > "$tmp/subj" <<'SUBJ'
fix(#901): a thing
docs(#902): another thing
SUBJ
printf '## [Unreleased]\n\n### Fixed\n\n- nothing to do with either.\n\n## [1.0.0] - 2020-01-01\n' > "$tmp/cl"
[ "$(_cc_missing "$tmp/subj" "$tmp/cl" | tr '\n' ' ')" = "901 902 " ] \
	&& ok "control: two claimed issues, neither in [Unreleased] → both reported" \
	|| bad "control reported '$(_cc_missing "$tmp/subj" "$tmp/cl" | tr '\n' ' ')', expected '901 902 '"

# ── 2. The pass case.
printf '## [Unreleased]\n\n### Fixed\n\n- a thing (#901).\n- another thing (#902).\n\n## [1.0.0] - 2020-01-01\n' > "$tmp/cl"
[ -z "$(_cc_missing "$tmp/subj" "$tmp/cl")" ] \
	&& ok "both present in [Unreleased] → nothing reported" \
	|| bad "reported '$(_cc_missing "$tmp/subj" "$tmp/cl" | tr '\n' ' ')' when both were present"

# ── 3. A released section cannot satisfy it: the same numbers, one heading down.
printf '## [Unreleased]\n\n## [1.0.0] - 2020-01-01\n\n- a thing (#901).\n- another (#902).\n' > "$tmp/cl"
[ "$(_cc_missing "$tmp/subj" "$tmp/cl" | tr '\n' ' ')" = "901 902 " ] \
	&& ok "entries under a RELEASED heading don't count — [Unreleased] ends at the next '## ['" \
	|| bad "a released section satisfied the check: '$(_cc_missing "$tmp/subj" "$tmp/cl" | tr '\n' ' ')'"

# ── 4. Citations are not claims. Every form measured in this repo's history.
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

# ── 5. Both conventional spellings ARE claims, including the breaking `!`.
printf 'feat(#905)!: a breaking thing\nfix(#906): a fix\n' > "$tmp/subj-claim"
[ "$(_cc_scope_issues < "$tmp/subj-claim" | tr '\n' ' ')" = "905 906 " ] \
	&& ok "'feat(#905)!:' and 'fix(#906):' both claim their issue" \
	|| bad "claims read as '$(_cc_scope_issues < "$tmp/subj-claim" | tr '\n' ' ')'"

# ── 6. #15 is not satisfied by #153 (substring).
printf 'fix(#15): a thing\n' > "$tmp/subj-sub"
printf '## [Unreleased]\n\n- unrelated (#153).\n\n## [1.0.0] - 2020-01-01\n' > "$tmp/cl"
[ "$(_cc_missing "$tmp/subj-sub" "$tmp/cl")" = "15" ] \
	&& ok "#15 is not satisfied by a mention of #153" \
	|| bad "#15 was satisfied by #153 (reported '$(_cc_missing "$tmp/subj-sub" "$tmp/cl")')"

# ── 7. The live reader keeps bodies and merge subjects out. Asserted on the
#       function that runs, not on a comment claiming it does.
local src; src="$(declare -f _cc_subjects_since)"
[[ "$src" == *"--format='%s'"* ]] && [[ "$src" == *"--no-merges"* ]] \
	&& ok "the live reader uses --format='%s' (no bodies) and --no-merges" \
	|| bad "_cc_subjects_since no longer restricts to subjects or excludes merges: $src"

# ── 8. No reachable tag → a loud skip, never a pass.
local bare="$tmp/bare"; mkdir -p "$bare"
# swallow-ok: some git versions refuse `init -q <dir>` from inside another repo and some refuse the `.` form; whichever fails, the other runs, and a real failure surfaces as the commit on the next line failing
git -C "$bare" init -q . 2>/dev/null || git init -q "$bare"
git -C "$bare" -c user.email=t@t -c user.name=t commit -q --allow-empty -m "fix(#907): untagged"
[ -z "$(_cc_last_tag "$bare")" ] \
	&& ok "a repo with no vX.Y.Z tag resolves no range (the live case below skips loudly on this)" \
	|| bad "_cc_last_tag found '$(_cc_last_tag "$bare")' in a repo with no tags"

# ── 9. Not a git repo at all → also no range.
[ -z "$(_cc_last_tag "$tmp")" ] \
	&& ok "outside a git repo, no range is resolved" \
	|| bad "_cc_last_tag resolved '$(_cc_last_tag "$tmp")' outside a repo"

# ── 10. REPLAY of the regression this exists for, against real history rather
#       than a fixture I wrote to match my own detector. #156 merged with no
#       entry; `6f47918` added it. So at its parent the check must report 156,
#       and at `6f47918` it must report nothing. Unreachable commits (shallow
#       clone) are a loud skip, not a pass.
local r_before="371f553" r_after="6f47918" base="v6.1.1"
if git -C "$repo" rev-parse -q --verify "$r_after^{commit}" >/dev/null 2>&1 \
	&& git -C "$repo" rev-parse -q --verify "$base^{commit}" >/dev/null 2>&1; then
	git -C "$repo" log --no-merges --format='%s' "$base".."$r_before" > "$tmp/h1-subj"
	git -C "$repo" show "$r_before":CHANGELOG.md > "$tmp/h1-cl"
	[ "$(_cc_missing "$tmp/h1-subj" "$tmp/h1-cl" | tr -d '\n')" = "156" ] \
		&& ok "replay: at $r_before, the real tree that shipped #156 with no entry, it reports exactly 156" \
		|| bad "replay at $r_before reported '$(_cc_missing "$tmp/h1-subj" "$tmp/h1-cl" | tr '\n' ' ')', expected 156"
	git -C "$repo" log --no-merges --format='%s' "$base".."$r_after" > "$tmp/h2-subj"
	git -C "$repo" show "$r_after":CHANGELOG.md > "$tmp/h2-cl"
	[ -z "$(_cc_missing "$tmp/h2-subj" "$tmp/h2-cl")" ] \
		&& ok "replay: at $r_after, the commit that added the entry, it reports nothing" \
		|| bad "replay at $r_after reported '$(_cc_missing "$tmp/h2-subj" "$tmp/h2-cl" | tr '\n' ' ')'"
else
	ok "NOTE: replay skipped — $base or $r_after is not reachable here (a shallow clone has neither); the cases above still hold"
fi

# ── 11. LIVE: this repo, this CHANGELOG.
local tag; tag="$(_cc_last_tag "$repo")"
if [ -z "$tag" ]; then
	bad "SKIP: no reachable vX.Y.Z tag from HEAD — cannot compute the range. Fetch tags (git fetch --tags); a shallow clone has none. Not asserting anything."
else
	_cc_subjects_since "$repo" "$tag" > "$tmp/live-subj"
	local claimed; claimed="$(_cc_scope_issues < "$tmp/live-subj" | tr '\n' ' ')"
	if [ -z "$claimed" ]; then
		ok "NOTE: no commit since $tag claims an issue in its scope, so there is nothing to require (a just-tagged tip looks like this)"
	else
		local miss; miss="$(_cc_missing "$tmp/live-subj" "$repo/CHANGELOG.md" | tr '\n' ' ')"
		[ -z "$miss" ] \
			&& ok "every issue claimed since $tag is in [Unreleased]: $claimed" \
			|| bad "claimed since $tag but missing from [Unreleased]: $miss (add an entry; if the change truly warrants none, say that in a one-line entry)"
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
