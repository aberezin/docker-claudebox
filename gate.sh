#!/usr/bin/env bash
# The release gate's checks, with the evidence printed as one block (#177).
#
#   bash gate.sh tree                     check this checkout for what breaks or
#                                         pollutes a build and no diff shows
#   bash gate.sh stock-path               print a PATH with this Mac's own tools
#                                         first, for running the test sweep
#   bash gate.sh install [--project DIR]  macOS: run ./install.sh with no keyboard,
#                                         then check what it produced; with
#                                         --project, also restart that project and
#                                         check what it now runs
#
# rc 0 only when every check passed. Every check prints a line either way, and
# nothing here deletes anything in the checkout.
#
# `install --project` runs `dridock down` in DIR, which stops a session running
# there, then one headless prompt, which needs that project's Claude login. The
# prompt starts a new session, and the next `dridock start` there may continue
# that one: use a project whose conversation you don't need.
#
# Works under macOS's /bin/bash 3.2 and BSD tools. tests/test_gate_script.sh
# sources this file and runs it against stub docker, dridock and install.sh.

GATE_ROOT="${GATE_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
GATE_PASS=0
GATE_FAIL=0

gate_note() { printf -- '- %s\n' "$1"; }
gate_ok()   { GATE_PASS=$((GATE_PASS + 1)); printf -- '- ok: %s\n' "$1"; }
gate_bad()  { GATE_FAIL=$((GATE_FAIL + 1)); printf -- '- **FAIL**: %s\n' "$1"; }
gate_list() { sed 's/^/    /'; }

gate_sha256() {
	if command -v sha256sum >/dev/null 2>&1; then sha256sum "$@"; else shasum -a 256 "$@"; fi
}

# Put the Mac's own tools first, whatever this account's PATH prefers: a run that
# leans on Homebrew's or MacPorts' GNU tools says nothing about a stock Mac
# (#178). docker, colima and bun aren't in these directories, so they still come
# from the caller's PATH.
#
# Apple's git, make and python3 are stubs that refuse to run until Xcode's licence
# is accepted, which takes sudo. When one refuses and the caller's PATH has a
# working one, that one is used, and said. Otherwise it's in GATE_TOOLS_BROKEN,
# as " name name ".
#
# The replacements are small wrappers in one fixed directory, not a temp one: the
# PATH that stock-path prints is only good while they exist.
GATE_SHIMS="${XDG_CACHE_HOME:-$HOME/.cache}/dridock/gate-shims"
GATE_TOOLS_NOTES=""
GATE_TOOLS_BROKEN=" "
gate_use_stock_tools() {
	local caller="" t first alt d out used="" dirs=()
	# Drop wrapper directories an earlier stock-path put on this PATH, whoever's
	# they are: a wrapper must never be found again and wrapped (Arfy, #177).
	IFS=: read -ra dirs <<< "$PATH"
	for d in ${dirs[@]+"${dirs[@]}"}; do
		case "$d" in */dridock/gate-shims) ;; *) caller="$caller${caller:+:}$d" ;; esac
	done
	for t in git make python3; do rm -f "${GATE_SHIMS:?}/$t"; done   # an earlier run's may not be needed now
	PATH="${GATE_STOCK_PATH:-/usr/bin:/bin:/usr/sbin:/sbin}:$caller"; export PATH; hash -r
	IFS=: read -ra dirs <<< "$caller"
	for t in git make python3; do
		if ! first="$(command -v "$t")"; then
			GATE_TOOLS_BROKEN="$GATE_TOOLS_BROKEN$t "
			GATE_TOOLS_NOTES="$GATE_TOOLS_NOTES$t isn't installed"$'\n'
			continue
		fi
		if out="$("$first" --version 2>&1 < /dev/null)"; then continue; fi
		alt=""
		for d in ${dirs[@]+"${dirs[@]}"}; do
			if [ "$d/$t" != "$first" ] && [ -x "$d/$t" ] && "$d/$t" --version >/dev/null 2>&1 < /dev/null; then alt="$d/$t"; break; fi
		done
		if [ -n "$alt" ] && mkdir -p "$GATE_SHIMS" \
			&& printf '#!/bin/sh\nexec "%s" "$@"\n' "$alt" > "$GATE_SHIMS/$t" && chmod +x "$GATE_SHIMS/$t"; then
			used=1
			GATE_TOOLS_NOTES="$GATE_TOOLS_NOTES$first won't run, so $alt is used instead. It said: ${out%%$'\n'*}"$'\n'
		else
			GATE_TOOLS_BROKEN="$GATE_TOOLS_BROKEN$t "
			GATE_TOOLS_NOTES="$GATE_TOOLS_NOTES$first won't run, and there's no other $t on PATH. It said: ${out%%$'\n'*}"$'\n'
		fi
	done
	if [ -n "$used" ]; then PATH="$GATE_SHIMS:$PATH"; hash -r; fi
}

# stdout is only the PATH, so it can be captured; everything else is on stderr.
gate_stock_path() {
	gate_use_stock_tools
	if [ -n "$GATE_TOOLS_NOTES" ]; then printf '%s' "$GATE_TOOLS_NOTES" | sed 's/^/gate.sh: /' >&2; fi
	if [ "$GATE_TOOLS_BROKEN" != " " ]; then
		echo "gate.sh: no usable PATH: the sweep needs$GATE_TOOLS_BROKEN" >&2
		return 1
	fi
	printf '%s\n' "$PATH"
}

# What the image takes straight from the checkout, read from the Dockerfile's
# harness stage so a file added there is covered without editing this script:
# one "<checkout path>|<image path>" per line. features/ is a directory.
gate_baked_map() {
	awk '
		/^FROM .* AS harness$/ { on = 1; next }
		/^FROM / { on = 0 }
		on && /^COPY / {
			dest = $NF
			sub("^/h/opt/", "/opt/dridock/", dest)
			sub("^/h/bin/", "/usr/local/bin/", dest)
			sub("^/h/features/", "/usr/local/lib/dridock/features/", dest)
			for (i = 2; i < NF; i++) {
				if (dest ~ /\/$/ && $i !~ /\/$/) print $i "|" dest $i
				else print $i "|" dest
			}
		}' "$GATE_ROOT/Dockerfile"
}

# ── tree ─────────────────────────────────────────────────────────────────────
gate_tree() {
	local out f bad srcs=() line
	if ! out="$(git -C "$GATE_ROOT" rev-parse --short HEAD 2>&1)"; then
		echo "**Checkout** \`$GATE_ROOT\` ($(uname -s), $(id -un))"
		gate_bad "$(command -v git || echo git) can't read this checkout:"; printf '%s\n' "$out" | gate_list  # swallow-ok: only names the tool in a failure already being reported
		return
	fi
	echo "**Checkout** \`$GATE_ROOT\` at \`$out\` ($(uname -s), $(id -un))"

	# Tracked files as committed: an install tests the commit only if they are.
	if ! out="$(git -C "$GATE_ROOT" status --porcelain --untracked-files=no)"; then
		gate_bad "git status failed, so the checkout's state is unknown"
	elif [ -n "$out" ]; then
		gate_bad "tracked files differ from the commit:"; printf '%s\n' "$out" | gate_list
	else
		gate_ok "every tracked file matches the commit"
	fi

	# Unreadable files fail the macOS build even when .dockerignore names them
	# (#114). install.sh's install_clear_unreadable guards the same class but
	# deletes bun's temp files as it goes; this only reports, so it can be run on
	# someone else's checkout. find's -perm narrows the list; [ -r ] decides. A path find itself
	# couldn't enter is on its stderr, which counts as a failure too.
	bad=""
	if ! out="$(find "$GATE_ROOT" -path "$GATE_ROOT/.git" -prune -o \( -type f -o -type d \) \
		\( ! -perm -u+r -o ! -user "$(id -u)" -o -type d ! -perm -u+x \) -print 2>&1)"; then
		bad="(find could not walk the whole checkout)"$'\n'
	fi
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		if [ -d "$f" ]; then [ -r "$f" ] && [ -x "$f" ] && continue
		elif [ -r "$f" ]; then continue; fi
		bad="$bad$f"$'\n'
	done <<< "$out"
	if [ -n "$bad" ]; then
		gate_bad "unreadable by $(id -un); the macOS image build would fail on these:"
		printf '%s' "$bad" | gate_list
	else
		gate_ok "no unreadable file or directory"
	fi
	# Seen through the VM's mount, modes are the Mac's (a mode-000 file shows, and
	# reads fail), but owners are not: every file looks like ours (#149).
	[ "$(uname -s)" = Darwin ] || gate_note "not checkable from $(uname -s): a file another macOS account owns and this one can't read"

	if ! out="$(find "$GATE_ROOT" -path "$GATE_ROOT/.git" -prune -o -name '*.bun-build' -print 2>/dev/null)"; then
		gate_bad "couldn't look everywhere for bun temp files"
	elif [ -n "$out" ]; then
		gate_bad "bun build temp files left behind:"; printf '%s\n' "$out" | gate_list
	else
		gate_ok "no bun build temp files"
	fi

	# A file git doesn't track, inside a path the image copies, is baked into
	# this machine's image and nobody else's.
	while IFS= read -r line; do [ -n "$line" ] && srcs+=("${line%%|*}"); done <<< "$(gate_baked_map)"
	if [ "${#srcs[@]}" -eq 0 ]; then
		gate_bad "found no COPY lines in the Dockerfile's harness stage; the untracked-file check tested nothing"
		return
	fi
	if ! out="$(git -C "$GATE_ROOT" status --porcelain --ignored --untracked-files=all -- "${srcs[@]}" dridock-ts/src)"; then
		gate_bad "git status failed on the paths the image copies"
	elif out="$(printf '%s\n' "$out" | grep -E '^(\?\?|!!)')"; then
		gate_bad "not tracked by git, but the image build would copy them:"; printf '%s\n' "$out" | gate_list
	else
		gate_ok "nothing untracked in the ${#srcs[@]} paths the image copies, or in dridock-ts/src"
	fi
}

# ── install ──────────────────────────────────────────────────────────────────
# "<sha256>  <image path>" for every baked file, from the checkout.
gate_expected_files() {
	local line src dest f sum
	while IFS= read -r line; do
		src="${line%%|*}"; dest="${line#*|}"
		if [ -d "$GATE_ROOT/$src" ]; then
			while IFS= read -r f; do
				sum="$(gate_sha256 "$GATE_ROOT/$src$f")" || return 1
				printf '%s  %s\n' "${sum%% *}" "$dest$f"
			done <<< "$(cd "$GATE_ROOT/$src" && find . -type f | sed 's|^\./||')"
		else
			sum="$(gate_sha256 "$GATE_ROOT/$src")" || return 1
			printf '%s  %s\n' "${sum%% *}" "$dest"
		fi
	done <<< "$(gate_baked_map)" | LC_ALL=C sort -k 2
}

# gate_image_files <context> <image>: the same list, read from the image. The
# features directory is listed from the image's side, so an extra file shows.
gate_image_files() {
	gate_baked_map | cut -d'|' -f2 | docker --context "$1" run --rm -i --entrypoint sh "$2" -c '
		cd / || exit 1
		while IFS= read -r p; do
			if [ -d ".$p" ]; then find ".$p" -type f -exec sha256sum {} +
			else sha256sum ".$p"; fi
		done' | sed 's|  \./*|  /|; s|//*|/|g' | LC_ALL=C sort -k 2
}

# gate_image <context> <image> <version> <label for the report>
gate_image() {
	local id want got n
	if ! id="$(docker --context "$1" image inspect "$2" --format '{{.Id}} {{index .Config.Labels "org.dridock.version"}}' 2>&1)"; then
		gate_bad "$4: $2 isn't there: $id"; return
	fi
	if [ "${id#* }" = "$3" ]; then gate_ok "$4: \`$2\` is labelled $3 (\`${id:7:12}\`)"
	else gate_bad "$4: \`$2\` is labelled '${id#* }', not $3"; fi
	want="$(gate_expected_files)"; got="$(gate_image_files "$1" "$2")"
	n="$(printf '%s\n' "$want" | grep -c .)"
	if [ "$n" -eq 0 ]; then gate_bad "$4: no baked files to compare; this check tested nothing"
	elif [ "$want" = "$got" ]; then gate_ok "$4: all $n baked files in \`$2\` match the checkout"
	else
		gate_bad "$4: baked files in \`$2\` differ from the checkout:"
		# Not diff: its output format isn't the same everywhere (busybox).
		printf '%s\n' "$want" | grep -Fxv -e "$got" | sed 's/^/checkout: /' | gate_list
		printf '%s\n' "$got" | grep -Fxv -e "$want" | sed 's/^/image:    /' | gate_list
	fi
}

gate_install() {
	local project="$1" version bin log rc line infra="colima-${DRIDOCK_INFRA_PROFILE:-cb-infra}" name="${DRIDOCK_IMAGE_NAME:-dridock}"
	if [ "$(uname -s)" != Darwin ]; then
		echo "gate.sh install: macOS only. This is $(uname -s), where the build takes a different path (#119)." >&2
		return 2
	fi
	if [ -n "$project" ] && [ ! -f "$project/.dridock/config.yml" ]; then
		echo "gate.sh install: $project isn't a dridock project (no .dridock/config.yml)." >&2
		return 2
	fi
	# Printed before anything can fail: it's what explains a failure (#177).
	local tool tools=""
	gate_use_stock_tools
	for tool in bash git stat sed find docker colima bun; do
		line="$(command -v "$tool" || echo "$tool:MISSING")"  # swallow-ok: the miss is what gets reported
		case "$line" in "$GATE_SHIMS"/*) line="$(sed -n 's/^exec "\(.*\)" "$@"$/\1/p' "$line")" ;; esac   # what the wrapper runs
		tools="$tools $line"
	done
	echo "**Tools**"
	gate_note "used:$tools"
	if [ -n "$GATE_TOOLS_NOTES" ]; then
		while IFS= read -r line; do gate_note "$line"; done <<< "${GATE_TOOLS_NOTES%$'\n'}"
	fi
	case "$GATE_TOOLS_BROKEN" in
		*" git "*) gate_bad "not installing: there is no git that runs, so the checkout can't be checked"; return ;;
	esac
	echo
	gate_tree
	if [ "$GATE_FAIL" -gt 0 ]; then
		gate_bad "not installing: the checkout has the problems above"
		return
	fi
	version="$(cat "$GATE_ROOT/VERSION")"
	echo
	echo "**Install** of $version on macOS $(sw_vers -productVersion), $(uname -m), as $(id -un)"
	log="${TMPDIR:-/tmp}"   # macOS's ends in a slash
	log="$(mktemp "${log%/}/gate-install.XXXXXX")" || { gate_bad "mktemp failed"; return; }
	echo "gate.sh: running ./install.sh; full output in $log" >&2
	rc=0
	# No keyboard: the SSH-key question reads end-of-file, which keeps the key.
	(cd "$GATE_ROOT" && ./install.sh) < /dev/null > "$log" 2>&1 || rc=$?
	if [ "$rc" -ne 0 ]; then
		gate_bad "./install.sh exited $rc; the end of its output:"; tail -20 "$log" | gate_list
		return
	fi
	gate_ok "./install.sh exited 0"
	if line="$(grep '^🥟' "$log")"; then gate_note "\`$line\`"; else gate_bad "the install didn't print which bun it used"; fi
	if line="$(grep '^✅.*setup complete' "$log")"; then gate_ok "\`$line\`"; else gate_bad "the install never said 'setup complete'"; fi

	bin="${DRIDOCK_INSTALL_DIR:-$HOME/.local/bin}/${DRIDOCK_BIN_NAME:-dridock}"
	line="$("$bin" --version 2>&1)" || line="failed: $line"
	if [ "$line" = "dridock $version" ]; then gate_ok "\`$bin --version\` says $version"
	else gate_bad "\`$bin --version\` says '$line', not dridock $version"; fi
	gate_image "$infra" "$name:latest" "$version" "cb-infra"
	gate_image "$infra" "$name:latest-minimal" "$version" "cb-infra"

	if [ -z "$project" ]; then
		gate_note "not checked: a project restart (no --project given)"
	else
		gate_restart "$project" "$bin" "$infra" "$name:latest" "$version"
	fi
}

# "setup complete" isn't "live": a project's VM keeps its own copy of the image
# until the next start refreshes it (#118).
gate_restart() {
	local project="$1" bin="$2" infra="$3" image="$4" version="$5" id ctx out rc=0 want got c
	id="$(sed -n 's/^id:[[:space:]]*//p' "$project/.dridock/config.yml" | tr -d "\"' " | head -1)"
	if [ -z "$id" ]; then gate_bad "no id: in $project/.dridock/config.yml"; return; fi
	ctx="colima-cb-$id"
	echo
	echo "**Restart** of project \`$id\`, with no terminal"
	out="$(cd "$project" && "$bin" down < /dev/null 2>&1)" || rc=$?
	if [ "$rc" -ne 0 ]; then gate_bad "\`dridock down\` exited $rc:"; printf '%s\n' "$out" | tail -10 | gate_list; return; fi
	gate_ok "\`dridock down\` exited 0"
	# The answer's content is the model's business, not ours (#152): this asks
	# only that the container started and Claude answered.
	out="$(cd "$project" && "$bin" -p 'Reply with one word: ready' --no-continue < /dev/null 2>&1)" || rc=$?
	if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
		gate_bad "\`dridock -p\` exited $rc after the restart:"; printf '%s\n' "$out" | tail -10 | gate_list
	else
		gate_ok "\`dridock -p\` started the container and Claude answered"
	fi
	gate_image "$ctx" "$image" "$version" "project VM"
	want="$(docker --context "$infra" image inspect "$image" --format '{{.Id}}' 2>&1)"
	c="$(docker --context "$ctx" ps -a --format '{{.Names}}' | grep '_prog$' | head -1)"
	if [ -z "$c" ]; then gate_bad "no headless container in the project's VM to inspect"; return; fi
	got="$(docker --context "$ctx" inspect "$c" --format '{{.Image}}' 2>&1)"
	if [ "$want" = "$got" ]; then gate_ok "the project's container runs the image just built"
	else gate_bad "the project's container runs $got, but the image just built is $want"; fi
	out="$(cd "$project" && "$bin" checkversion 2>&1)" || rc=$?
	if printf '%s\n' "$out" | grep -q '^✅ in sync'; then gate_ok "\`$(printf '%s\n' "$out" | grep '^✅ in sync')\`"
	else gate_bad "\`dridock checkversion\` isn't in sync:"; printf '%s\n' "$out" | gate_list; fi
}

gate_main() {
	local mode="${1:-}" project="" rc=0
	[ $# -gt 0 ] && shift
	while [ $# -gt 0 ]; do
		case "$1" in
			--project)
				if [ "$mode" != install ] || [ -z "${2:-}" ]; then echo "gate.sh: --project DIR goes with install" >&2; return 2; fi
				project="$(cd "$2" && pwd)" || return 2
				shift 2 ;;
			*) echo "gate.sh: unknown argument: $1" >&2; return 2 ;;
		esac
	done
	case "$mode" in
		tree)    gate_tree ;;
		stock-path) gate_stock_path; return ;;
		install) gate_install "$project" || rc=$? ;;
		*) echo "usage: bash gate.sh tree | stock-path | install [--project DIR]" >&2; return 2 ;;
	esac
	[ "$rc" -eq 0 ] || return "$rc"
	echo
	echo "**gate.sh $mode: $GATE_PASS passed, $GATE_FAIL failed**"
	[ "$GATE_FAIL" -eq 0 ] && [ "$GATE_PASS" -gt 0 ]
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then gate_main "$@"; fi
