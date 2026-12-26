#!/usr/bin/env bash
# ok() always returns 0, so `[ … ] && ok … || bad …` can't take both arms; the
# single-quoted patterns are literal lines of install.sh and the Dockerfile.
# shellcheck disable=SC2015,SC2016
# #174: one bun version, pinned in dridock-ts/.bun-version, that install.sh
# checks the host against and the image build installs exactly.
#
# WHY: bun is the compiler, and install.sh only asked whether one existed. A
# macOS upgrade moved a Mac from 1.4.5 to 1.5.0 and nothing noticed, and the
# Dockerfile installed whatever was newest that day.
#
# Runs the real install_check_bun, extracted between its markers, against a stub
# bun. No bun, no docker, no network.

_BP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

test_bun_pin() {
local REPO="$_BP_DIR/.."
local PASS=0 FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS + 1)); }
bad() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }
echo "--- bun is pinned, on the host and in the image (#174) ---"

local tmp; tmp="$(mktemp -d)"
local fn="$tmp/fn.sh"
sed -n '/^# >>> install_check_bun/,/^# <<< install_check_bun/p' "$REPO/install.sh" > "$fn"
if ! grep -q '^install_check_bun()' "$fn"; then
    bad "install_check_bun not found between the markers in install.sh: the cases below would test nothing"
    rm -rf "$tmp"; echo "  bun pin: $PASS passed, $FAIL failed"; return 1
fi

local pin; pin="$(cat "$REPO/dridock-ts/.bun-version")"
[[ "$pin" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && ok "dridock-ts/.bun-version holds one exact version ($pin)" \
    || bad "dridock-ts/.bun-version isn't a bare X.Y.Z: '$pin'"

mkdir -p "$tmp/bin" "$tmp/nobun"
printf '#!/usr/bin/env bash\necho "$BUN_SAYS"\n' > "$tmp/bin/bun"; chmod +x "$tmp/bin/bun"
ln -s "$(command -v cat)" "$tmp/nobun/cat"

# $1 = pin, $2 = what bun reports ("none" = no bun on PATH). Output, then RC:<rc>.
check() {
    (
        printf '%s\n' "$1" > "$tmp/pin"
        export BUN_SAYS="$2"
        # shellcheck disable=SC1090
        . "$fn"
        # shellcheck disable=SC2123  # emptying PATH is the case under test
        if [ "$2" = none ]; then PATH="$tmp/nobun"; else PATH="$tmp/bin:$PATH"; fi
        rc=0; install_check_bun "$tmp/pin" 2>&1 || rc=$?
        echo "RC:$rc"
    )
}
local out v
out="$(check 1.5.0 1.5.0)"
[[ "$out" == *"RC:0"* && "$out" == *"bun 1.5.0"* && "$out" != *"⚠️"* ]] \
    && ok "the pinned version passes, and is printed for the gate record" || bad "exact match: $out"
# A dash inside the build metadata doesn't make it a prerelease (Arfy, #174 review).
for v in 1.5.0+9749a871a 1.5.0+20261225-g9749a87; do
    out="$(check 1.5.0 "$v")"
    [[ "$out" == *"RC:0"* && "$out" != *"⚠️"* ]] \
        && ok "the pinned version with build metadata ($v) is still the pinned version" || bad "build metadata ($v): $out"
done
# Compared as numbers: as text, 1.10.0 sorts before 1.9.0. A prerelease OF the
# pin comes before it, so it's older too (Arfy, #174 review).
for v in "1.5.0 1.4.5" "1.5.0 0.9.9" "1.5.2 1.5.1" "1.10.0 1.9.9" "2.0.0 1.99.99" \
         "1.5.0 1.5.0-canary.1" "1.5.0 1.5.0-canary.1+abc"; do
    out="$(check "${v% *}" "${v#* }")"
    [[ "$out" == *"RC:1"* && "$out" == *"older than"* && "$out" == *"bun-v${v% *}"* ]] \
        && ok "pin ${v% *}, bun ${v#* }: stops, with the command that installs the pin" || bad "older ($v): $out"
done
for v in "1.5.0 1.5.1" "1.9.0 1.10.0" "1.5.9 2.0.0" "1.5.0 1.6.0-canary.3+abc"; do
    out="$(check "${v% *}" "${v#* }")"
    [[ "$out" == *"RC:0"* && "$out" == *"newer than the pinned ${v% *}"* ]] \
        && ok "pin ${v% *}, bun ${v#* }: continues, and says so" || bad "newer ($v): $out"
done
out="$(check 1.5.0 none)"
[[ "$out" == *"RC:1"* && "$out" == *"not installed"* && "$out" == *"bun-v1.5.0"* ]] \
    && ok "no bun: stops, with the command that installs the pin" || bad "missing bun: $out"
out="$(check 1.5.0 "")"
[[ "$out" == *"RC:1"* && "$out" == *"didn't report a version"* ]] \
    && ok "a bun that reports nothing stops the install" || bad "silent bun: $out"
out="$(check "" 1.5.0)"
[[ "$out" == *"RC:1"* && "$out" == *"doesn't hold a bun version"* ]] \
    && ok "an empty pin file stops the install, it isn't read as 'any version'" || bad "empty pin: $out"

# install.sh calls it, fatally, and before the compile.
local l_dir l_call l_ts
lineof() { grep -nE "$1" "$REPO/install.sh" | head -1 | cut -d: -f1; }
l_dir="$(lineof '^SCRIPT_DIR=')"
l_call="$(lineof '^install_check_bun "\$SCRIPT_DIR/dridock-ts/\.bun-version" \|\| exit 1$')"
l_ts="$(lineof '^install_ts_wrapper "\$SCRIPT_DIR')"
[ -n "$l_dir" ] && [ -n "$l_call" ] && [ -n "$l_ts" ] && [ "$l_dir" -lt "$l_call" ] && [ "$l_call" -lt "$l_ts" ] \
    && ok "install.sh runs the check after SCRIPT_DIR is set and before the compile, and stops on a failure" \
    || bad "order in install.sh: SCRIPT_DIR=$l_dir check=$l_call compile=$l_ts"

# The image: the pin file is what reaches the installer, and nothing is swallowed.
local stage run
stage="$(awk '/^FROM .* AS dridock-ts-build$/{f=1; print; next} f && /^FROM /{exit} f' "$REPO/Dockerfile")"
run="$(printf '%s\n' "$stage" | awk '/^RUN /{c=1; r=""} c{r=r $0 "\n"} c && !/\\$/{if (r ~ /bun\.sh\/install/) {printf "%s", r; exit} c=0}')"
if [ -z "$run" ]; then
    bad "couldn't find the bun install step in the dridock-ts-build stage: the checks below would test nothing"
else
    [[ "$run" == *'cat /build/dridock-ts/.bun-version'* && "$run" == *'"bun-v$pin"'* ]] \
        && ok "the image installs the version in .bun-version" || bad "the image's bun isn't pinned: $run"
    [[ "$run" == "RUN set -e;"* && "$run" != *"| bash"* && "$run" != *"|| true"* && "$run" == *'timeout "$_t"'* ]] \
        && ok "the step fails on its own error, isn't piped into bash, and is bounded" || bad "the step can hide a failure: $run"
    [[ "$run" == *'[ "$got" = "$pin" ]'* && "$run" == *"exit 1"* ]] \
        && ok "it checks the bun it got is the pinned one" || bad "nothing checks which bun was installed"
fi

rm -rf "$tmp"
echo "  bun pin: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
}

ALL_TESTS+=(test_bun_pin)

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    ALL_TESTS=()
    test_bun_pin
fi
