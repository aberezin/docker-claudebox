#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms; the
# single-quoted strings are the stubs' source.
# shellcheck disable=SC2015,SC2016
# #177: gate.sh, the release gate that runs without Alan.
#
# WHY: a gate script that passes when it shouldn't is worse than no gate. So
# most cases here break one thing in a fixture and require exactly that to be
# reported, with rc 1.
#
# Runs the real gate.sh against a small fixture repo, with stub docker, uname,
# sw_vers and dridock. No docker, no network, no macOS needed.

_GS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_gate_script() {
local REPO="$_GS_DIR/.."
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- gate.sh: the release gate's checks (#177) ---"

local tmp n=0 fx img stub proj home alt realgit
realgit="$(command -v git)"
tmp="$(mktemp -d)" && tmp="$(cd "$tmp" && pwd -P)" || { bad "mktemp failed"; return 1; }

# A fresh fixture in its own directory: a committed repo, an "image" holding its
# baked files, a project, and stubs that behave like a good install. Each case
# then breaks one part.
fixture() {
    n=$((n + 1))
    local d="$tmp/$n"
    fx="$d/repo" img="$d/image" stub="$d/stub" proj="$d/proj" home="$d/home" alt="$d/alt"
    mkdir -p "$alt" "$fx/features/go" "$fx/dridock-ts/src" "$stub" "$proj/.dridock" "$home/.local/bin" \
        "$img/opt/dridock" "$img/usr/local/bin" "$img/usr/local/lib/dridock/features/go"
    echo 9.9.9 > "$fx/VERSION"
    echo entry > "$fx/entrypoint.sh"; echo shim > "$fx/cb-host-shim"; echo on > "$fx/features/go/on.sh"
    echo src > "$fx/dridock-ts/src/main.ts"
    printf '%s\n' 'FROM x AS base' 'COPY skel/not-baked /etc/' 'FROM x AS harness' \
        'COPY entrypoint.sh /h/opt/' 'COPY cb-host-shim /h/bin/colima' 'COPY features/ /h/features/' \
        'FROM base AS minimal' 'COPY --from=harness /h/opt/ /opt/dridock/' > "$fx/Dockerfile"
    echo 'features/ignored-by-git' > "$fx/.gitignore"
    printf '%s\n' '#!/usr/bin/env bash' 'read -rp "Replace existing key? " a; echo "key answer: [$a]"' \
        'echo "🥟 bun 1.5.0 (/x/bun); pinned: 1.5.0"' 'echo "✅ dridock (Claude Code) setup complete!"' > "$fx/install.sh"
    chmod +x "$fx/install.sh"
    cp "$fx/entrypoint.sh" "$img/opt/dridock/"; cp "$fx/cb-host-shim" "$img/usr/local/bin/colima"
    cp "$fx/features/go/on.sh" "$img/usr/local/lib/dridock/features/go/"
    (cd "$fx" && git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -qm x)
    echo 'id: "abc123"' > "$proj/.dridock/config.yml"

    printf '%s\n' '#!/usr/bin/env bash' 'case "$1" in -m) echo arm64 ;; *) echo "${FAKE_OS:-Darwin}" ;; esac' > "$stub/uname"
    printf '%s\n' '#!/usr/bin/env bash' 'echo 26.0' > "$stub/sw_vers"
    # docker --context CTX …; the image script's `cd /` is pointed at the fake image.
    printf '%s\n' '#!/usr/bin/env bash' 'shift 2' \
        'case "$1" in' \
        '  image) case "$*" in *Labels*) echo "sha256:0123456789abcdef ${FAKE_LABEL:-9.9.9}" ;; *) echo sha256:0123456789abcdef ;; esac ;;' \
        '  run) for a; do s="$a"; done; sh -c "cd \"$FAKE_IMG\"; ${s#*exit 1}" ;;' \
        '  ps) echo claude-x_prog ;;' \
        '  inspect) echo "${FAKE_RUNNING:-sha256:0123456789abcdef}" ;;' \
        'esac' > "$stub/docker"
    printf '%s\n' '#!/usr/bin/env bash' 'echo "$1" >> "$FAKE_CALLS"' \
        'case "$1" in' \
        '  --version) echo "dridock ${FAKE_BIN:-9.9.9}" ;;' \
        '  down) exit "${FAKE_DOWN_RC:-0}" ;;' \
        '  -p) [ "${FAKE_P_RC:-0}" -eq 0 ] && echo hello; exit "${FAKE_P_RC:-0}" ;;' \
        '  checkversion) echo "${FAKE_SYNC:-✅ in sync — both 9.9.9.}" ;;' \
        'esac' > "$home/.local/bin/dridock"
    if ! command -v sha256sum >/dev/null 2>&1; then
        # The image has sha256sum; a Mac running this stub may not.
        printf '%s\n' '#!/usr/bin/env bash' 'exec shasum -a 256 "$@"' > "$stub/sha256sum"
    fi
    # The three tools gate.sh tries out, so this machine's own never decide a case.
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$realgit" | tee "$stub/git" > "$alt/git"
    printf '#!/bin/sh\n' | tee "$stub/make" > "$stub/python3"
    chmod +x "$alt/git" "$stub"/* "$home/.local/bin/dridock"
    : > "$tmp/$n/calls"
}
commit_fx() { (cd "$fx" && git add -A && git -c user.name=t -c user.email=t@t commit -qm y); }
# gate [VAR=value …] -- args…: sets $out and $rc.
local out rc
gate() {
    local env=()
    while [ "$1" != -- ]; do env+=("$1"); shift; done; shift
    rc=0
    out="$(env -u XDG_CACHE_HOME -u DRIDOCK_INSTALL_DIR -u DRIDOCK_BIN_NAME -u DRIDOCK_IMAGE_NAME -u DRIDOCK_INFRA_PROFILE \
        PATH="$stub:$PATH" GATE_STOCK_PATH="$stub" HOME="$home" TMPDIR="$tmp/$n" GATE_ROOT="$fx" FAKE_IMG="$img" FAKE_CALLS="$tmp/$n/calls" \
        ${env[@]+"${env[@]}"} "$BASH" "$REPO/gate.sh" "$@" 2>&1)" || rc=$?
}
# red <name> <text the report must contain after a FAIL>
red() { [ "$rc" -eq 1 ] && [[ "$out" == *"**FAIL**"*"$2"* ]] && ok "$1" || bad "$1 (rc=$rc): $out"; }

# ── tree ──
fixture; gate -- tree
[ "$rc" -eq 0 ] && [[ "$out" == *"4 passed, 0 failed"* ]] && ok "tree: a clean checkout passes" || bad "clean tree (rc=$rc): $out"
# #179: a file whose mode says readable and whose read is refused, as a mount can
# present one. The stub stands in for the refusal; `[ -r ]` would pass this file.
fixture; echo x > "$fx/looks-fine"
printf '%s\n' '#!/usr/bin/env bash' 'rc=0' 'for a; do case "$a" in */looks-fine) echo "head: $a: Permission denied" >&2; rc=1 ;; esac; done' 'exit $rc' > "$stub/head"
chmod +x "$stub/head"; gate FAKE_OS=Linux -- tree
[ -r "$fx/looks-fine" ] && red "tree: a file that looks readable and refuses the read (#179)" "looks-fine"
fixture; echo x > "$fx/a file with spaces"; : > "$fx/empty"; gate -- tree
[ "$rc" -eq 0 ] && ok "tree: an empty file and a name with spaces are read, not reported" || bad "odd names (rc=$rc): $out"
echo changed >> "$fx/entrypoint.sh"; gate -- tree
red "tree: a tracked file that differs from the commit" "entrypoint.sh"
fixture; : > "$fx/dridock-ts/src/.x.bun-build"; gate -- tree
red "tree: a leftover bun temp file" ".x.bun-build"
fixture; echo x > "$fx/features/go/stray"; gate -- tree
red "tree: an untracked file the image would copy" "features/go/stray"
fixture; echo x > "$fx/features/ignored-by-git"; gate -- tree
red "tree: a gitignored file the image would copy" "features/ignored-by-git"
fixture; echo x > "$fx/notes.txt"; gate -- tree
[ "$rc" -eq 0 ] && ok "tree: an untracked file the image doesn't copy is fine" || bad "harmless untracked (rc=$rc): $out"
fixture; sed 's/^FROM x AS harness/FROM x AS renamed/' "$fx/Dockerfile" > "$tmp/$n/D"; cat "$tmp/$n/D" > "$fx/Dockerfile"; commit_fx; gate -- tree
red "tree: no copy rules found is a failure, not an empty pass" "tested nothing"
if [ "$(id -u)" -ne 0 ]; then
    # #114 itself: the file bun leaves, and one nobody recognises. Red, then green once cleared.
    fixture; : > "$fx/dridock-ts/.y.bun-build"; echo x > "$fx/locked"; chmod 000 "$fx/dridock-ts/.y.bun-build" "$fx/locked"; gate -- tree
    red "tree: the mode-000 bun file that broke the install (#114)" ".y.bun-build"
    red "tree: an unreadable file nobody recognises" "locked"
    [ -e "$fx/locked" ] && [ -e "$fx/dridock-ts/.y.bun-build" ] && ok "tree: it reports them and deletes neither" || bad "gate.sh deleted something"
    rm -f "$fx/locked" "$fx/dridock-ts/.y.bun-build"; gate -- tree
    [ "$rc" -eq 0 ] && ok "tree: and passes once they're gone" || bad "still red after clearing (rc=$rc): $out"
    fixture; mkdir "$fx/shut"; chmod 000 "$fx/shut"; gate -- tree
    red "tree: a directory nobody can enter" "shut"
    chmod 700 "$fx/shut"
else
    echo "  (not run: root can read everything, so the unreadable cases can't fail)"
fi

# ── install ──
fixture; gate -- install --project "$proj"
[ "$rc" -eq 0 ] && [[ "$out" == *", 0 failed**"* && "$out" == *"project VM: all 3 baked files"* && "$out" == *"bun 1.5.0"* ]] \
    && ok "install: a good install and restart passes, and prints its evidence" || bad "good install (rc=$rc): $out"
[ "$(tr '\n' ' ' < "$tmp/$n/calls")" = "--version down -p checkversion " ] \
    && ok "install: the restart is down, then a headless prompt, then checkversion" || bad "calls: $(cat "$tmp/$n/calls")"
grep -q 'key answer: \[\]$' "$tmp/$n"/gate-install.* \
    && ok "install: with no keyboard, the SSH-key question gets an empty answer" || bad "install.sh read something from stdin"
fixture; gate -- install
[ "$rc" -eq 0 ] && [[ "$out" == *"not checked: a project restart"* ]] && ! grep -q down "$tmp/$n/calls" \
    && ok "install: without --project nothing is restarted, and it says so" || bad "no project (rc=$rc): $out"

# #178: an account whose PATH puts other tools first must not decide the result.
fixture; mkdir "$tmp/$n/gnu"; printf '%s\n' '#!/usr/bin/env bash' 'echo WRONG-TOOL; exit 1' > "$tmp/$n/gnu/sw_vers"; chmod +x "$tmp/$n/gnu/sw_vers"
gate PATH="$tmp/$n/gnu:$stub:$PATH" -- install
[ "$rc" -eq 0 ] && [[ "$out" != *WRONG-TOOL* && "$out" == *"- used: "*"$stub/docker"* ]] \
    && ok "install: the system's own tools win over the account's, and are listed (#178)" || bad "PATH order (rc=$rc): $out"

# Apple's git refuses to run until Xcode's licence is accepted (Arfy's trial, #177).
refusing() { local x; for x in "$@"; do printf '%s\n' '#!/usr/bin/env bash' 'echo "You have not agreed to the Xcode license agreements." >&2; exit 69' > "$stub/$x"; chmod +x "$stub/$x"; done; }
fixture; refusing git; gate PATH="$stub:$alt:$PATH" -- install
[ "$rc" -eq 0 ] && [[ "$out" == *"used: "*" $alt/git "*"$stub/git won't run, so $alt/git is used instead. It said: You have not agreed"* ]] \
    && ok "install: a git that won't run is replaced by one that does, and said" || bad "refusing git, another on PATH (rc=$rc): $out"
fixture; refusing git; mkdir "$tmp/$n/min"
local x; for x in bash env cat sed grep id dirname mktemp chmod mkdir rm; do ln -s "$(command -v "$x")" "$tmp/$n/min/$x"; done
gate PATH="$stub:$tmp/$n/min" -- install
red "install: with no git that runs, it stops and says why" "no git that runs"
[[ "$out" == "**Tools**"*"no other git on PATH. It said: You have not agreed"*"**FAIL**"* && "$out" != *"at \`\`"* ]] && [ ! -s "$tmp/$n/calls" ] \
    && ok "install: the tool list and the reason come before the failure" || bad "order: $out"
gate PATH="$stub:$tmp/$n/min" -- stock-path
[ "$rc" -eq 1 ] && [[ "$out" == *"no usable PATH"*git* ]] && ok "stock-path: fails when a tool the sweep needs won't run" || bad "stock-path broken (rc=$rc): $out"
fixture; refusing git
# Looked up in a fresh shell: this one may have hashed docker, and bash 3.2's
# command -v then answers from the hash, whatever PATH says (Arfy, #177).
local shims="$home/.cache/dridock/gate-shims"
sp() { env -u XDG_CACHE_HOME PATH="$1" HOME="$home" GATE_STOCK_PATH="$stub" "$BASH" "$REPO/gate.sh" stock-path 2>/dev/null; }
rc=0; out="$(sp "$alt:$PATH")" || rc=$?
[ "$rc" -eq 0 ] && [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && env PATH="$out" bash -c 'git --version' >/dev/null 2>&1 \
    && [ "$(env PATH="$out" bash -c 'command -v docker')" = "$stub/docker" ] \
    && ok "stock-path: prints one PATH, stock tools first, with a git that works" || bad "stock-path (rc=$rc): $out"
# Its own earlier output, and another account's or cache's: neither may be wrapped again.
mkdir -p "$tmp/$n/other/dridock/gate-shims"; cp "$alt/git" "$tmp/$n/other/dridock/gate-shims/git"
rc=0; out="$(sp "$tmp/$n/other/dridock/gate-shims:$out")" || rc=$?
[ "$rc" -eq 0 ] && grep -qF "exec \"$alt/git\"" "$shims/git" && [[ ":$out:" != *"/other/dridock/gate-shims:"* ]] \
    && ok "stock-path: run again on its own output, it wraps the real git, not a wrapper" || bad "stock-path twice (rc=$rc): $(cat "$shims/git") $out"
[ "$(ls "$shims")" = git ] && ok "stock-path: one fixed directory, holding only what was needed" || bad "shims: $(ls "$shims")"
cp "$alt/git" "$stub/git"; out="$(sp "$out")"
[[ ":$out:" != *":$shims:"* ]] && [ ! -e "$shims/git" ] \
    && ok "stock-path: once git runs again, its old wrapper is gone" || bad "stale shim: $out"
fixture; gate -- tree; chmod -R u+w "$fx/.git"; mv "$fx/.git" "$fx/not-git"; gate GIT_CEILING_DIRECTORIES="$tmp" -- tree
red "tree: a checkout git can't read is one named failure" "can't read this checkout"

fixture; gate FAKE_OS=Linux -- install
[ "$rc" -eq 2 ] && [[ "$out" == *"macOS only"* ]] && ok "install: refuses to run anywhere but macOS" || bad "linux (rc=$rc): $out"
fixture; gate -- install --project "$home"
[ "$rc" -eq 2 ] && ok "install: refuses a --project that isn't a dridock project" || bad "bad project (rc=$rc): $out"
fixture; echo x > "$fx/features/go/stray"; gate -- install
red "install: a checkout problem stops it before ./install.sh" "not installing"
[ ! -s "$tmp/$n/calls" ] && ! ls "$tmp/$n"/gate-install.* >/dev/null 2>&1 && ok "install: and nothing was run" || bad "ran after a tree failure"

fixture; echo 'exit 3' >> "$fx/install.sh"; commit_fx; gate -- install
red "install: ./install.sh failing, even after printing success" "exited 3"
fixture; grep -v 'setup complete' "$fx/install.sh" > "$tmp/$n/i"; cat "$tmp/$n/i" > "$fx/install.sh"; commit_fx; gate -- install
red "install: rc 0 without 'setup complete'" "never said"
fixture; gate FAKE_BIN=9.9.8 -- install
red "install: an old dridock binary" "not dridock 9.9.9"
fixture; gate FAKE_LABEL=9.9.8 -- install
red "install: an image with the old version label" "labelled '9.9.8'"
fixture; echo old > "$img/opt/dridock/entrypoint.sh"; gate -- install
red "install: a right label over an old baked file (#118)" "/opt/dridock/entrypoint.sh"
fixture; echo x > "$img/usr/local/lib/dridock/features/go/extra"; gate -- install
red "install: a feature file in the image that isn't in the checkout" "features/go/extra"
fixture; rm "$img/usr/local/bin/colima"; gate -- install
red "install: a baked file missing from the image" "/usr/local/bin/colima"

fixture; gate FAKE_DOWN_RC=1 -- install --project "$proj"
red "restart: dridock down failing" "down\` exited 1"
fixture; gate FAKE_P_RC=1 -- install --project "$proj"
red "restart: Claude not starting" "-p\` exited 1"
fixture; gate FAKE_RUNNING=sha256:old -- install --project "$proj"
red "restart: the project still on the old image" "runs sha256:old"
fixture; gate FAKE_SYNC="⚠️ drift" -- install --project "$proj"
red "restart: checkversion reporting drift" "isn't in sync"

# ── what "no keyboard" relies on in the real install.sh (Arfy, #177 review) ──
# Every prompt must be listed here with a case below showing that end-of-file
# takes its safe branch, and `set -e` would abort at the prompt instead.
local prompts; prompts="$(grep -E '^([^#]*[^#a-zA-Z_])?read +-[a-zA-Z]*p' "$REPO/install.sh" | sed 's/^[[:space:]]*//')"
[ "$prompts" = 'read -rp "   Replace existing key? [y/N] " response' ] \
    && ok "install.sh asks exactly one question, the SSH key" || bad "install.sh's prompts changed; add a no-keyboard case for each: $prompts"
! grep -qE '^[[:space:]]*set +(-[a-zA-Z]*e|-o +errexit)' "$REPO/install.sh" \
    && ok "install.sh has no set -e, which would abort at that question" || bad "install.sh uses set -e: end-of-file at the prompt now aborts it"
fixture; mkdir -p "$home/.ssh/claudebox"; echo OLDKEY > "$home/.ssh/claudebox/id_ed25519"
sed -n '/^if \[ -f "\$HOME\/.ssh\/claudebox\/id_ed25519" \]; then$/,/^fi$/p' "$REPO/install.sh" > "$tmp/$n/key.sh"
out="$(HOME="$home" "$BASH" "$tmp/$n/key.sh" < /dev/null 2>&1)"
[[ "$out" == *"Keeping existing key"* ]] && [ "$(cat "$home/.ssh/claudebox/id_ed25519")" = OLDKEY ] \
    && ok "with no keyboard, the real SSH-key step keeps the existing key" || bad "SSH-key step: $out"

# ── the real Dockerfile ──
out="$(GATE_ROOT="$REPO" "$BASH" -c '. "$1"; gate_baked_map' _ "$REPO/gate.sh")"
[[ "$out" == *"entrypoint.sh|/opt/dridock/entrypoint.sh"* && "$out" == *"cb-host-shim|/usr/local/bin/colima"* \
    && "$out" == *"features/|/usr/local/lib/dridock/features/"* && "$out" != *"/h/"* ]] \
    && ok "the real Dockerfile's copy rules are understood ($(printf '%s\n' "$out" | grep -c .) paths)" || bad "map: $out"
local missing="" l
while IFS= read -r l; do [ -e "$REPO/${l%%|*}" ] || missing="$missing ${l%%|*}"; done <<< "$out"
[ -z "$missing" ] && ok "and every path they name exists" || bad "no such file:$missing"

rm -rf "${tmp:?}"
echo "  gate script: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_gate_script)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_gate_script
fi
