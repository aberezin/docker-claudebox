#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# The single-quoted strings are literal: grep patterns and stub source, never
# anything this file wants expanded.
# shellcheck disable=SC2015,SC2016
# #169 — run install.sh's REAL post-build tail and make each step fail.
#
# The companion test (tests/test_install_finish_truth.sh) checks the verdict
# helpers and greps the tail for routing. Grepping could not have found the
# blocker Bear caught: `install -m 755 "$TS_BIN" "$BIN_PATH"` ignored its rc, so
# with an older binary already in place every later step PASSED against it --
# `completion bash` ran the OLD binary and succeeded -- and the install ended in
# "✅ setup complete" with the previous version installed. Only executing it finds
# that, so this test executes it.
#
# No Docker, no network, no token: the two marked blocks plus the tail are run
# with a temp HOME and INSTALL_DIR, a fake binary, and stubs for install, sudo,
# uname and codesign.
#
# Every failure is forced by FILESYSTEM SHAPE (a file where a dir must be, a dir
# where a file must be, a non-empty dir passed to `rm -f`) or by a stub, never by
# chmod: the uid differs by side -- 1000 in Bear's container, a normal user on
# Arfy's Mac, root for anyone who runs it that way -- and a 000 file stops some
# of those and not others (#149 -- assert what the harness controls, not what the
# environment happens to allow).

_ITF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_install_tail_failures() {
local INSTALL="$_ITF_DIR/../install.sh"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- install.sh: the real tail, with each step made to fail (#169) ---"

local tmp; tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' RETURN

# ---- the script under test: the two marked blocks + the real tail ----
local tailsrc="$tmp/tail.sh"
{
    echo 'set -u'
    sed -n '/^# >>> install_problem/,/^# <<< install_problem/p' "$INSTALL"
    sed -n '/^# >>> install_build_variants/,/^# <<< install_build_variants/p' "$INSTALL"
    echo 'INSTALL_SECONDARY_FAILED=""'
    sed -n '/^echo "📝 Installing \$BIN_NAME/,$p' "$INSTALL"
} > "$tailsrc"
grep -q 'setup complete' "$tailsrc" && ok "assembled the real tail (ends at the success line)" \
    || { bad "could not slice install.sh's tail"; echo "  install_tail failures: $PASS passed, $((FAIL+1)) failed"; return 1; }
grep -q 'install_problem()' "$tailsrc" && grep -q 'install_finish()' "$tailsrc" \
    && ok "both marked blocks are in it" || bad "a marked block is missing from the slice"

# ---- stubs ----
local stub="$tmp/stub"; mkdir -p "$stub"
cat > "$stub/install" <<'EOS'
#!/usr/bin/env bash
for a in "$@"; do :; done
dst="$a"
if [ -n "${FAIL_INSTALL:-}" ] && case "$dst" in *"$FAIL_INSTALL") true ;; *) false ;; esac; then
    echo "install: simulated failure: $dst" >&2; exit 7
fi
src=""; mode=""
while [ $# -gt 1 ]; do case "$1" in -m) shift; mode="$1" ;; -*) : ;; *) src="$1" ;; esac; shift; done
mkdir -p "$(dirname "$dst")" 2>/dev/null
cp "$src" "$dst" || exit 1
[ -n "$mode" ] && chmod "$mode" "$dst"
exit 0
EOS
cat > "$stub/sudo" <<'EOS'
#!/usr/bin/env bash
exec "$@"
EOS
cat > "$stub/uname" <<'EOS'
#!/usr/bin/env bash
[ "${1:-}" = "-s" ] && { echo Darwin; exit 0; }
exec /usr/bin/uname "$@"
EOS
cat > "$stub/codesign" <<'EOS'
#!/usr/bin/env bash
if [ -n "${FAIL_CODESIGN:-}" ]; then echo "codesign: simulated failure" >&2; exit 3; fi
exit 0
EOS
chmod +x "$stub"/*

# ---- one run of the tail in a fresh sandbox ----
# _run <label> ; the caller pre-seeds $tmp/case for the shape it wants to break
_run() {
    local case_dir="$tmp/case"
    ( set +u
      export PATH="$stub:$PATH"
      export HOME="$case_dir/home"
      export SHELL=/bin/bash
      export CLAUDE_CONFIG_DIR="${CASE_CLAUDE_CONFIG_DIR:-$case_dir/home/.claude}"
      export XDG_DATA_HOME="${CASE_XDG:-$case_dir/share}"
      export DRIDOCK_SHARE_DIR="${CASE_SHARE_DIR:-$case_dir/share/dridock}"
      export BIN_NAME=dridock
      export INSTALL_DIR="$case_dir/bin"
      export BIN_PATH="$case_dir/bin/dridock"
      export TS_BIN="$case_dir/ts/dridock"
      export SCRIPT_DIR="$case_dir/src"
      bash "$tailsrc" 2>&1
      echo "rc=$?"
    )
}
# a fresh sandbox: a repo-ish SCRIPT_DIR, a fake compiled binary, empty HOME
_seed() {
    rm -rf "$tmp/case"
    mkdir -p "$tmp/case"/{bin,ts,src/skills,home,share}
    printf '%s\n' '#!/usr/bin/env bash' \
        'if [ "${1:-}" = completion ]; then' \
        '  [ -n "${FAIL_NEW_BINARY:-}" ] && { echo "Killed: 9" >&2; exit 137; }' \
        '  echo "# completion for dridock"; exit 0' \
        'fi' \
        'echo dridock 6.3.0' > "$tmp/case/ts/dridock"
    chmod +x "$tmp/case/ts/dridock"
    printf 'print("host agent")\n' > "$tmp/case/src/host-agent.py"
    printf '# a skill\n' > "$tmp/case/src/skills/SKILL.md"
    printf '# shell helpers\n' > "$tmp/case/src/claudebox-shell.sh"
    printf '' > "$tmp/case/home/.bashrc"
}
_verdict() {   # <output> -> "ok0" | "ok1" | "bad"
    case "$1" in
        *"setup complete"*"rc=0"*) echo green ;;
        *"setup complete"*)        echo "green-but-rc-nonzero" ;;
        *"rc=1"*)                  echo red ;;
        *)                         echo other ;;
    esac
}

local out v

# ---- 1. the clean case must still succeed ----
_seed; out="$(_run)"
v="$(_verdict "$out")"
[ "$v" = green ] && ok "clean tail: every step runs, rc 0, success line printed" \
    || bad "a clean install no longer succeeds ($v): $out"
[ -x "$tmp/case/bin/dridock" ] && ok "clean tail: the binary really landed at BIN_PATH" || bad "clean tail installed no binary"
grep -qF 'source "'"$tmp/case/share/dridock"'/claudebox-shell.sh' "$tmp/case/home/.bashrc" \
    && ok "clean tail: the rc file got its source line" || bad "clean tail didn't update the rc file"

# ---- 2. THE BLOCKER: the binary copy fails with an older binary already there ----
_seed
printf '%s\n' '#!/usr/bin/env bash' 'echo dridock 6.0.0-OLD' > "$tmp/case/bin/dridock"
chmod +x "$tmp/case/bin/dridock"
out="$( FAIL_INSTALL="bin/dridock" _run )"
v="$(_verdict "$out")"
case "$v" in
    red|other) ok "binary copy fails: no success line, non-zero (#169 blocker)" ;;
    *) bad "STILL ends in 'setup complete' with the OLD binary in place: $out" ;;
esac
case "$out" in
    *"still the one that runs"*) ok "binary copy fails: says the old binary is the one that runs" ;;
    *) bad "binary failure didn't explain the consequence: $out" ;;
esac
case "$out" in
    *"Installed bash completion"*) bad "kept going after the binary failed — completion ran the OLD binary" ;;
    *) ok "binary copy fails: stops at once, later steps never run" ;;
esac
grep -q 'OLD' "$tmp/case/bin/dridock" && ok "binary copy fails: the old binary is left untouched, not half-replaced" || bad "the old binary was modified"

# ---- 3. each remaining step: fails loudly, no success line ----
# label | how to break it | a phrase the verdict must contain
while IFS='|' read -r label breaker want; do
    [ -z "$label" ] && continue
    _seed
    case "$breaker" in
        install-hostagent) out="$( FAIL_INSTALL="host-agent.py" _run )" ;;
        install-helpers)   out="$( FAIL_INSTALL="claudebox-shell.sh" _run )" ;;
        skill-dir-is-file) : > "$tmp/case/home/.claude"; out="$(_run)" ;;
        rc-is-a-dir)       rm -f "$tmp/case/home/.bashrc"; mkdir -p "$tmp/case/home/.bashrc"; out="$(_run)" ;;
        codesign)          out="$( FAIL_CODESIGN=1 _run )" ;;
        stale-is-a-dir)    mkdir -p "$tmp/case/bin/dridock-ts/keep"; : > "$tmp/case/bin/dridock-ts/keep/f"; out="$(_run)" ;;
        broken-binary)     out="$( FAIL_NEW_BINARY=1 _run )" ;;
        comp-dir-is-file)  mkdir -p "$tmp/case/share"; : > "$tmp/case/share/bash-completion"; out="$(_run)" ;;
        comp-file-is-dir)  mkdir -p "$tmp/case/share/bash-completion/completions/dridock/x"; out="$(_run)" ;;
    esac
    v="$(_verdict "$out")"
    if [ "$v" = red ]; then ok "$label: reported, rc 1, no success line"; else bad "$label: verdict was '$v' — $out"; fi
    case "$out" in
        *"$want"*) ok "$label: the message names it ($want)" ;;
        *) bad "$label: nothing in the output named '$want': $out" ;;
    esac
done <<-CASES
	host-agent.py|install-hostagent|host-agent.py was NOT installed
	/dridock skill|skill-dir-is-file|skill was NOT installed
	shell helpers|install-helpers|shell helpers were NOT installed
	shell rc file|rc-is-a-dir|could not be updated
	codesign|codesign|Killed: 9
	stale dridock-ts|stale-is-a-dir|still on your PATH
	broken new binary|broken-binary|may not be executable at all
	completion dir|comp-dir-is-file|could not create
	completion file|comp-file-is-dir|could not be written
CASES

# ---- 4. a failed helper install must NOT touch the user's rc ----
_seed
out="$( FAIL_INSTALL="claudebox-shell.sh" _run )"
if grep -q 'claudebox-shell' "$tmp/case/home/.bashrc" 2>/dev/null; then
    bad "the rc file got 'source <a file that was never installed>' — every new shell would error"
else
    ok "helpers failed: the rc file was left alone, as the message promises"
fi
case "$out" in
    *"deliberately left untouched"*) ok "helpers failed: the message says the rc was left alone" ;;
    *) bad "helpers failed: didn't say the rc was untouched: $out" ;;
esac

# ---- 5. the completion-file failure must not blame the binary (Bear) ----
_seed
mkdir -p "$tmp/case/share/bash-completion/completions/dridock/x"
out="$(_run)"
case "$out" in
    *"may not be executable at all"*) bad "a failed file write is still reported as a broken binary" ;;
    *) ok "a failed completion WRITE doesn't blame the binary" ;;
esac

# ---- 6. several failures at once are all listed ----
_seed; : > "$tmp/case/home/.claude"
out="$( FAIL_CODESIGN=1 _run )"
local hits=0
case "$out" in *"skill was NOT installed"*) hits=$((hits+1)) ;; esac
case "$out" in *"codesign re-sign failed"*)  hits=$((hits+1)) ;; esac
[ "$hits" -eq 2 ] && ok "two independent failures are both in the verdict" || bad "only $hits/2 failures listed: $out"

echo "  install_tail failures: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_install_tail_failures)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_install_tail_failures
fi
