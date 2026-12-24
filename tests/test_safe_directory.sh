#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms.
# shellcheck disable=SC2015
# #153: git trusts every repo in the container (safe.directory = *), whatever
# owner the virtiofs mount presents at the moment.
#
# WHY: the workspace root's presented owner flips (501, 0, 1000 in one session,
# #143), claude is always 1000 (#147), so git refused with "detected dubious
# ownership" in every window where the root read another uid.
#
# Takes _configure_safe_directory out of entrypoint.sh and runs it with REAL
# git against a throwaway system config (GIT_CONFIG_SYSTEM). The contract is
# asserted with git's own switch GIT_TEST_ASSUME_DIFFERENT_OWNER=1, which takes
# the "not owned by me" branch and then consults safe.directory exactly as a
# foreign owner does, so no root and no chown are needed.
#
# DO NOT set GIT_CONFIG_NOSYSTEM here, as three neighbouring tests do for their
# own reasons: it blinds git to the very file this fix writes, and every case
# would then pass while asserting nothing (Arfy, #153).

_SD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_safe_directory() {
local EP="$_SD_DIR/../entrypoint.sh"
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- entrypoint: git safe.directory for the workspace (#153) ---"

local tmp; tmp="$(mktemp -d)"
awk '/^# >>> safe_directory/,/^# <<< safe_directory/' "$EP" > "$tmp/fn.sh"
if ! grep -q '^_configure_safe_directory()' "$tmp/fn.sh"; then
    bad "couldn't extract _configure_safe_directory from entrypoint.sh: the cases below would test nothing"
    rm -rf "$tmp"; echo "  safe directory: $PASS passed, $FAIL failed"; return 1
fi

# A workspace repo with a nested repo (a multi-repo project), plus a repo
# outside the workspace (a DRIDOCK_MOUNT_* path or a later clone).
local ws="$tmp/ws" other="$tmp/elsewhere"
mkdir -p "$ws" "$other"
local r
for r in "$ws" "$ws/nested" "$other"; do
    git -C "$(dirname "$r")" init -q "$(basename "$r")" 2>/dev/null || git init -q "$r"
    git -C "$r" -c user.email=t@t -c user.name=t commit -q --allow-empty -m x
done

local sys="$tmp/gitconfig"
# Global config isolated too, so a developer's own ~/.gitconfig safe.directory
# can't make a case pass.
local glob="$tmp/global"; : > "$glob"
foreign() { GIT_CONFIG_SYSTEM="$sys" GIT_CONFIG_GLOBAL="$glob" GIT_TEST_ASSUME_DIFFERENT_OWNER=1 git -C "$1" rev-parse --short HEAD 2>&1; }
runfn() { GIT_CONFIG_SYSTEM="$sys" GIT_CONFIG_GLOBAL="$glob" bash -c ". '$tmp/fn.sh'; _configure_safe_directory" 2>&1; }
entries() { GIT_CONFIG_SYSTEM="$sys" git config --system --get-all safe.directory 2>/dev/null; }
all_ok() { for r in "$ws" "$ws/nested" "$other"; do [[ "$(foreign "$r")" == *dubious* ]] && return 1; done; return 0; }
all_refuse() { for r in "$ws" "$ws/nested" "$other"; do [[ "$(foreign "$r")" == *dubious* ]] || return 1; done; return 0; }

# 0. Negative control: before the fix, all three refuse. Without this, a git
#    that never checks ownership (or a leaked config) would pass every case.
: > "$sys"
all_refuse && ok "control: with no entries, the workspace, a nested repo and an outside repo all refuse as a foreign owner" \
    || bad "control didn't refuse (ws: '$(foreign "$ws")'): the cases below would prove nothing"

# 1. First start: one entry, all three repos accepted, one line said.
local out; out="$(runfn)"
[ "$(entries)" = "*" ] && ok "first start writes exactly one entry: *" || bad "entries after first start: '$(entries)'"
all_ok && ok "contract: as a foreign owner, git now runs in the workspace, a nested repo and an outside repo" \
    || bad "still refused: ws '$(foreign "$ws")' nested '$(foreign "$ws/nested")' other '$(foreign "$other")'"
[[ "$out" == *"dridock: git: trusting every repo in the container"* ]] && [[ "$out" == *"(#153)"* ]] \
    && ok "first start says what it did, on one line" || bad "first-start message: '$out'"

# 2. Idempotent: restarting (the file survives `docker start`) adds nothing and
#    says nothing. A bare --add would make this 3 entries after three starts.
local out2; runfn >/dev/null; out2="$(runfn)"
[ "$(entries | wc -l)" -eq 1 ] && ok "three starts → still 1 entry (check-then-add, not a bare --add)" \
    || bad "entries after three starts: $(entries | wc -l)"
[ -z "$out2" ] && ok "a start with nothing to add prints nothing" || bad "repeat start printed: '$out2'"

# 3. Why `*` and not "$ws" + "$ws/*": the scoped pair admits the workspace but
#    not a nested repo on this git. If a future git honours `/*`, this case is
#    the one that says the comment's reason has gone stale (it then reports the
#    pair as sufficient, and the `*` choice can be revisited).
#    This case REPORTS and must never fail, so both branches call ok on purpose:
#    failing would assert which git the environment ships (#149, #152).
printf '[safe]\n\tdirectory = %s\n\tdirectory = %s/*\n' "$ws" "$ws" > "$sys"
if [[ "$(foreign "$ws/nested")" == *dubious* ]]; then
    ok "\$ws + \$ws/* still refuses a nested repo on git $(git --version | awk '{print $3}'), which is why the entry is *"
else
    ok "NOTE: git $(git --version | awk '{print $3}') honours \$ws/*, so the scoped pair would now suffice; the * choice in entrypoint.sh can be revisited"
fi

# 4. Someone else's entry is kept (no --replace-all), and * is added beside it.
printf '[safe]\n\tdirectory = /somewhere/else\n' > "$sys"
runfn >/dev/null
entries | grep -qxF /somewhere/else && entries | grep -qxF '*' && [ "$(entries | wc -l)" -eq 2 ] \
    && ok "an existing unrelated entry is kept alongside *" || bad "entries: '$(entries)'"

# 5. A write failure is said, and the start goes on (rc 0).
local ro="$tmp/ro"; mkdir -p "$ro"; : > "$ro/gitconfig"; chmod 400 "$ro/gitconfig"; chmod 500 "$ro"
if [ "$(id -u)" -ne 0 ]; then
    local out5 rc5
    out5="$(GIT_CONFIG_SYSTEM="$ro/gitconfig" GIT_CONFIG_GLOBAL="$glob" bash -c ". '$tmp/fn.sh'; _configure_safe_directory" 2>&1)"; rc5=$?
    [ "$rc5" -eq 0 ] && [[ "$out5" == *"couldn't add safe.directory = * to /etc/gitconfig"* ]] && [[ "$out5" != *"trusting every repo"* ]] \
        && ok "an unwritable /etc/gitconfig is reported, claims nothing, and doesn't stop the start" \
        || bad "unwritable case rc=$rc5 out='$out5'"
else
    ok "unwritable-config case skipped: running as root, chmod can't make the file unwritable"
fi
chmod 700 "$ro"

# 6. Structure: defined, then called once at top level, BEFORE init.d (a
#    first-create init script may run git in the workspace) and before the mode
#    dispatch's first exec (#158's placement lesson). The definition is checked
#    too: bash can't call a function it hasn't reached, so moving the call up
#    alone would be "command not found" on every start. Not inside CMD.
local ldef lcall linit lexec
ldef="$(grep -nE '^_configure_safe_directory\(\)' "$EP" | cut -d: -f1)"
lcall="$(grep -nE '^_configure_safe_directory$' "$EP" | cut -d: -f1)"
linit="$(grep -nE '^INIT_MARKER=' "$EP" | cut -d: -f1)"
lexec="$(grep -nE '^[[:space:]]*exec setpriv' "$EP" | head -1 | cut -d: -f1)"
[[ "$ldef" =~ ^[0-9]+$ && "$lcall" =~ ^[0-9]+$ && "$linit" =~ ^[0-9]+$ && "$lexec" =~ ^[0-9]+$ ]] \
    && ok "found one definition, one call, one init.d block and the first exec" \
    || bad "couldn't locate them once each: def='$ldef' call='$lcall' init.d='$linit' first-exec='$lexec'"
[ "${ldef:-0}" -lt "${lcall:-0}" ] 2>/dev/null \
    && ok "defined (line $ldef) before it is called (line $lcall)" || bad "called at '$lcall' but defined at '$ldef'"
[ "${lcall:-0}" -lt "${linit:-0}" ] 2>/dev/null \
    && ok "called before init.d (line $linit), so a first-create init script using git is covered" \
    || bad "called at '$lcall', after init.d ('$linit'): a first-create init script using git still hits the refusal"
[ "${lcall:-0}" -lt "${lexec:-0}" ] 2>/dev/null \
    && ok "called before the first exec (line $lexec), so every mode gets it" || bad "called at '$lcall', first exec at '$lexec'"
grep -qE 'CMD="\$CMD.*safe\.directory' "$EP" \
    && bad "safe.directory is configured inside CMD (runs as claude, can't write /etc/gitconfig)" \
    || ok "nothing safe.directory-related is appended to CMD"

rm -rf "$tmp"
echo "  safe directory: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_safe_directory)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_safe_directory
fi
