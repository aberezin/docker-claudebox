#!/usr/bin/env bash

# ── flags ────────────────────────────────────────────────────────────────────
# BIN_NAME stays POSITIONAL for backwards compat (`./install.sh myname`), so
# flags are stripped out first and the positional args put back.
CLAUDE_VERSION_OVERRIDE=""
_rest=()
while [ $# -gt 0 ]; do
	case "$1" in
		--claude-version)   CLAUDE_VERSION_OVERRIDE="${2:-}"; shift 2 || shift ;;
		--claude-version=*) CLAUDE_VERSION_OVERRIDE="${1#*=}"; shift ;;
		-h|--help)
			cat <<'USAGE'
usage: ./install.sh [BIN_NAME] [--claude-version <v>|latest|stable]

  BIN_NAME              install the host binary under this name (default: dridock)
  --claude-version <v>  build the image with this Claude Code CLI version,
                        overriding the Dockerfile's ARG CLAUDE_VERSION pin.
                        `latest` / `stable` are RESOLVED to a concrete version
                        here and the number is what gets built, so the build
                        stays reproducible and Docker's layer cache still busts
                        (the literal string `latest` never changes, so passing
                        it through would silently reuse a stale cached CLI).

⚠️  Raising the CLI floor is not purely mechanical. Claude Code SILENTLY IGNORES
    unknown flags (exit 0, no warning — see #17), so a too-old pin accepts
    feature flags dridock forwards and drops them without complaint. When you
    raise it, re-check the entrypoint's `--remote-control` capability probe.
    Run `dridock checkversion` afterwards to confirm what landed.
USAGE
			exit 0 ;;
		*) _rest+=("$1"); shift ;;
	esac
done
set -- "${_rest[@]+"${_rest[@]}"}"

# ── resolve latest/stable to a concrete version ──────────────────────────────
# Passing the literal `latest` to the Dockerfile ARG would be a silent trap: the
# ARG VALUE is what busts Docker's layer cache, and `latest` is a string that
# never changes — so the CLI layer would be reused indefinitely and you'd get a
# stale CLI while believing you'd asked for the newest. Resolve it up front, and
# fail loudly rather than falling back to a guess (repo rule: never silently
# discard user-supplied input).
DRIDOCK_CLAUDE_RELEASES_URL="${DRIDOCK_CLAUDE_RELEASES_URL:-https://downloads.claude.ai/claude-code-releases}"
case "$CLAUDE_VERSION_OVERRIDE" in
	latest|stable)
		_channel="$CLAUDE_VERSION_OVERRIDE"
		_resolved=$(curl -fsSL --max-time 20 "$DRIDOCK_CLAUDE_RELEASES_URL/$_channel" 2>/dev/null | head -1 | tr -d '\r')
		if [ -z "$_resolved" ]; then
			echo "install.sh: could not reach $DRIDOCK_CLAUDE_RELEASES_URL/$_channel to resolve '$_channel'." >&2
			echo "            Pass an explicit version instead: --claude-version 2.1.243" >&2
			exit 1
		fi
		# Reject anything that isn't a version (an HTML error page, a redirect
		# notice) before it becomes a build arg.
		if ! printf '%s' "$_resolved" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[^[:space:]]+)?$'; then
			echo "install.sh: '$_channel' resolved to something that is not a version: $_resolved" >&2
			exit 1
		fi
		echo "==> claude CLI: $_channel resolves to $_resolved (pinning that, not '$_channel')"
		CLAUDE_VERSION_OVERRIDE="$_resolved"
		;;
esac

# The override applies to THIS BUILD ONLY -- it never writes the Dockerfile's
# `ARG CLAUDE_VERSION`. So an account built with the flag diverges from the
# committed default, and the next bare `./install.sh` (here or in another
# account) silently rebuilds on the OLDER CLI.
#
# That is not a cosmetic drift. claude SILENTLY IGNORES unknown flags (#17):
# a too-old CLI accepts the flags dridock forwards and drops them, exit 0, no
# warning. "Older than intended" never announces itself.
#
# Happened for real on 2026-09-02: Bear was rebuilt at 2.1.258 while the pin
# still said 2.1.215, and nothing anywhere said so.
if [ -n "$CLAUDE_VERSION_OVERRIDE" ]; then
	# NB: SCRIPT_DIR is not defined this early in the script, so resolve the
	# Dockerfile independently. Using it here would read a nonexistent path,
	# leave _pin empty, and make this warning silently never fire -- which is
	# the exact failure class it exists to catch.
	_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)"
	_pin="$(sed -n 's/^ARG CLAUDE_VERSION=\([^ ]*\).*/\1/p' "$_here/Dockerfile" 2>/dev/null | head -1)"
	if [ -n "$_pin" ] && [ "$_pin" != "$CLAUDE_VERSION_OVERRIDE" ]; then
		echo ""
		echo "⚠️  --claude-version $CLAUDE_VERSION_OVERRIDE does NOT update the committed pin"
		echo "    (Dockerfile: ARG CLAUDE_VERSION=$_pin). This build gets $CLAUDE_VERSION_OVERRIDE;"
		echo "    the NEXT bare './install.sh' -- here or in another account -- gets $_pin."
		echo "    claude ignores unknown flags silently (#17), so that regression is invisible."
		echo ""
		echo "    To make it stick, commit the pin:"
		echo "        ARG CLAUDE_VERSION=$CLAUDE_VERSION_OVERRIDE"
		echo ""
	fi
fi

BIN_NAME="${1:-${DRIDOCK_BIN_NAME:-dridock}}"
# Default to a user-writable dir so install needs no sudo (this fork avoids macOS
# sudo). Override with DRIDOCK_INSTALL_DIR
# still accepted for one deprecation cycle).
INSTALL_DIR="${DRIDOCK_INSTALL_DIR:-$HOME/.local/bin}"
BIN_PATH="$INSTALL_DIR/$BIN_NAME"

echo "🚀 Starting dridock setup (binary: $BIN_NAME)..."

# Check for Docker + Colima (this fork runs under colima with per-project VMs)
if ! command -v docker &>/dev/null; then
	echo "❌ Docker is not installed. Please install Docker first."
	exit 1
fi
if ! command -v colima &>/dev/null; then
	echo "❌ Colima is not installed. This fork builds and runs under colima."
	echo "   Install it (e.g. 'brew install colima') and retry."
	exit 1
fi

# This fork builds the image LOCALLY and never pulls from a registry. It must be
# run from a checkout of the repo (the Dockerfile and dridock-ts/ live next to it).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-/dev/null}")" 2>/dev/null && pwd)"

IMAGE_NAME="${DRIDOCK_IMAGE_NAME:-dridock}"

if [ ! -f "$SCRIPT_DIR/Dockerfile" ]; then
	echo "❌ Dockerfile not found in $SCRIPT_DIR."
	echo "   This fork builds a local image and does not pull from Docker Hub —"
	echo "   run install.sh from a checkout of the repo, not piped from curl."
	exit 1
fi

if [ ! -d "$SCRIPT_DIR/dridock-ts" ]; then
	echo "❌ dridock-ts/ not found in $SCRIPT_DIR — is this a valid dridock checkout?"
	exit 1
fi

# Bun is required — the wrapper is now a bun-compiled TypeScript binary as of 4.0.0.
# (Pre-4.0.0 shipped a bash `wrapper.sh` as the default and TS was opt-in via
# DRIDOCK_INSTALL_TS=1. See CHANGELOG for 4.0.0 for the retirement + rollback path.)
# >>> install_check_bun (#174) -- tests/test_bun_pin.sh runs this block
# bun is the compiler, so its version is part of what gets installed. The pin is
# dridock-ts/.bun-version, and the image build installs exactly that version.
# On the host: older than the pin is fatal. Newer is allowed, because bun can't
# be expected to stand still on someone's Mac, but it is said out loud, since
# this binary then comes from a different compiler than the image's.
install_check_bun() {
	local pin_file="$1" pin have i p h
	local -a pv hv
	pin="$(cat "$pin_file")" || pin=""
	if ! [[ "$pin" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
		echo "❌ $pin_file doesn't hold a bun version (read: '$pin')." >&2
		return 1
	fi
	local get="curl -fsSL https://bun.sh/install | bash -s bun-v$pin"
	if ! command -v bun >/dev/null 2>&1; then
		echo "❌ bun is not installed — required to build the dridock binary from source." >&2
		echo "   Install it ($get), open a new shell, and re-run install.sh." >&2
		return 1
	fi
	have="$(bun --version)" || have=""
	if ! [[ "$have" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]]; then
		echo "❌ $(command -v bun) didn't report a version (got: '$have')." >&2
		echo "   Reinstall it: $get" >&2
		return 1
	fi
	echo "🥟 bun $have ($(command -v bun)); pinned: $pin"
	IFS=. read -ra pv <<< "$pin"
	IFS=. read -ra hv <<< "${have%%[-+]*}"
	# Same numbers but a prerelease ("1.5.0-canary.1"): it comes BEFORE the pinned
	# release, so the fourth field ranks it older. "+build" alone is not one.
	pv[3]=1; hv[3]=1
	case "${have%%+*}" in *-*) hv[3]=0 ;; esac
	for i in 0 1 2 3; do
		p=$((10#${pv[i]})); h=$((10#${hv[i]}))
		if [ "$h" -lt "$p" ]; then
			echo "❌ bun $have is older than the $pin this repo builds with (#174)." >&2
			echo "   Update it: $get" >&2
			echo "   If the version doesn't change, another bun comes first on your PATH: $(command -v bun)" >&2
			return 1
		elif [ "$h" -gt "$p" ]; then
			echo "⚠️  bun $have is newer than the pinned $pin: continuing, but the image is built with $pin." >&2
			echo "   To move the pin, edit dridock-ts/.bun-version and run the tests." >&2
			return 0
		fi
	done
	return 0
}
# <<< install_check_bun
install_check_bun "$SCRIPT_DIR/dridock-ts/.bun-version" || exit 1

echo "📁 Creating ~/.claude directory..."
mkdir -p ~/.claude

echo "🔐 Creating SSH directory for Claude Code..."
mkdir -p "$HOME/.ssh/claudebox"

# >>> install_problem (#169) -- tests/test_install_finish_truth.sh runs this block
# Steps that did NOT do what the script told the user they did. One per line,
# "what|how to fix it". Read only by install_finish, which lives further down in
# the install_build_variants block. Defined up here because the first thing that
# can lie is the ssh-keygen below, long before the build (#169).
INSTALL_PROBLEMS=""

# install_problem <what-did-not-happen> [how-to-fix]: say so NOW, on stderr, and
# record it so the final verdict can't contradict it (#169). Every step that can
# fail routes here instead of printing its success line anyway.
install_problem() {
	echo "⚠️  $1" >&2
	if [ -n "${2:-}" ]; then echo "   $2" >&2; fi
	INSTALL_PROBLEMS="${INSTALL_PROBLEMS}$1|${2:-}
"
}
# <<< install_problem

if [ -f "$HOME/.ssh/claudebox/id_ed25519" ]; then
	echo "🔑 SSH key already exists at $HOME/.ssh/claudebox/id_ed25519"
	read -rp "   Replace existing key? [y/N] " response
	if [[ "$response" =~ ^[Yy]$ ]]; then
		echo "🗝️ Generating new SSH key for Claude..."
		if ! ssh-keygen -t ed25519 -C "claude@claude.ai" -f "$HOME/.ssh/claudebox/id_ed25519" -N ""; then
			install_problem "the replacement SSH key was NOT generated at $HOME/.ssh/claudebox/id_ed25519 — the OLD key is still there" \
				"The closing text names that path either way. Generate it yourself, or git-over-SSH from the container will use the old key."
		fi
	else
		echo "   Keeping existing key."
	fi
else
	echo "🗝️ Generating SSH key for Claude..."
	if ! ssh-keygen -t ed25519 -C "claude@claude.ai" -f "$HOME/.ssh/claudebox/id_ed25519" -N ""; then
		install_problem "no SSH key was generated at $HOME/.ssh/claudebox/id_ed25519" \
			"The closing text names that path as though it exists. git-over-SSH from the container needs it: generate it yourself and re-run, or ignore this if you only use HTTPS."
	fi
fi

# ── git hooks (#104) ─────────────────────────────────────────────────────────
# CLAUDE.md has required `make hooks` once per clone since 2026-09-01, and it is
# a step people skip: on 2026-11-09 the checkout at
# `~aberezin/.../docker-out-of-docker/docker-claudebox` on this host still held
# only `.git/hooks/*.sample`, so the master-commit guard this repo documents as
# ENFORCED was absent from a live checkout of it. install.sh is the command
# everyone actually runs, so the guard rides along with it.
#
# Deliberately BEFORE the image build: the build takes minutes and can fail, and
# a hook that only lands on a successful build is a hook that doesn't land.
# Non-fatal — a missing hook must not stop someone installing the harness — but
# it says so out loud rather than skipping in silence (CLAUDE.md house rule).
if [ -f "$SCRIPT_DIR/.githooks/install.sh" ] && git -C "$SCRIPT_DIR" rev-parse --git-dir >/dev/null 2>&1; then
	echo "🪝 Installing this repo's git hooks..."
	if ! bash "$SCRIPT_DIR/.githooks/install.sh"; then
		echo "⚠️  git hook install reported problems (above). Continuing the install —"
		echo "    but the pre-commit guard may not be active in this clone."
	fi
fi

# ── compile the host binary, BEFORE the image build (#145) ─────────────────────
# install_ts_wrapper's three steps take ~2 s and can each fail the install
# (#132); the image build takes minutes. A cheap check that can stop the
# install runs before the expensive thing it would stop — the same reason the
# git hooks (#104) and the unreadable-file guard (#114) sit up here. Before
# #145 a lockfile drift or a type error was found only after both image
# variants had been built.
#
# Only the COMPILE moves. Installing the binary to $BIN_PATH (and the codesign)
# stays after the image build, so a failed build leaves the previously
# installed binary next to the previously built images: a failed install
# changes nothing that's installed.
#
# It also runs before install_clear_unreadable, which matters only for some
# filesystems (measured 2026-11-18): bun 1.4.4 on macOS (APFS) and bun 1.4.0 on
# a Linux overlay fs leave no *.bun-build stray, but bun 1.4.0 compiling onto a
# virtiofs share from a container leaves one, mode 000. #114's strays came from
# that case. A stray already present doesn't stop the compile (bun 1.4.4,
# macOS, rc 0, Arfy), so this order is insurance: whatever the compile leaves,
# the guard sweeps before the build context is read.
#
# The image build doesn't use this binary (the Dockerfile compiles its own in
# the dridock-ts-build stage), and .dockerignore keeps dridock-ts/bin and
# dridock-ts/node_modules out of that stage's context (#145).
# Compile the dridock TypeScript wrapper (a single ~95MB standalone binary via
# `bun build --compile`) and install it as `$BIN_NAME`. Since 4.0.0 this IS the
# dridock wrapper — the bash wrapper.sh has been removed (see #47 + CHANGELOG for
# rollback path via v3.4.1).
echo "🔨 Compiling dridock (TypeScript wrapper) → single binary..."

# >>> install_ts_wrapper (#132) -- tests/test_install_dep_step.sh runs this block
# Install deps, typecheck, build — three steps, each able to fail the install on
# its own. They used to be one pipeline, which could only report the last rc.
#
# WHY each one is separate and fatal (#132):
#
# 1. #129 (B) made a lost `bun install` audible; this makes it fatal. During an
#    INSTALL, `--frozen-lockfile` failing means the tree doesn't match
#    `bun.lock`, so the build isn't reproducible — and the old code continued
#    and printed `✅ setup complete` over a binary that is not the one the
#    lockfile describes (#118: that line already gets read as "the change is
#    live"). Bun's own output is shown, not discarded behind "run it yourself".
#
# 2. `bun build` erases types without checking them and needs no node_modules
#    at all: measured, a complete working binary came out of a tree where
#    node_modules had never been installed. So the build CANNOT detect a
#    dependency problem and the `|| { exit 1; }` around it never could. `tsc`
#    is the only step that reads node_modules, which makes it both the
#    typecheck and the real check that the tree is usable for this source.
#    `tsc` comes from `typescript` in dridock-ts's devDependencies, so step 1
#    always installs it. It used to be a peerDependency and worked only because
#    bun installs peers by default — a default this step would have been
#    silently relying on (Bear, #132 review), so it was moved.
#
# Today dridock-ts has zero runtime dependencies, so step 1 failing costs only
# @types/bun. The point is that this stops being true at the first `bun add`,
# and nothing would have failed when it did.
install_ts_wrapper() {
	local dir="$1" out
	if ! out="$(cd "$dir" && bun install --frozen-lockfile 2>&1)"; then
		echo "❌ bun install --frozen-lockfile failed in dridock-ts/:" >&2
		printf '%s\n' "$out" >&2
		echo "   The dependency tree doesn't match bun.lock, so this build would not be reproducible." >&2
		echo "   Relock with 'bun install' in dridock-ts/, then re-run ./install.sh." >&2
		return 1
	fi
	if ! out="$(cd "$dir" && bun run typecheck 2>&1)"; then
		echo "❌ typecheck (tsc --noEmit) failed in dridock-ts/:" >&2
		printf '%s\n' "$out" >&2
		echo "   Not installing a binary built from source that doesn't typecheck." >&2
		echo "   If tsc itself is missing the dependency tree is incomplete: run 'bun install' in dridock-ts/." >&2
		return 1
	fi
	if ! out="$(cd "$dir" && bun run build 2>&1)"; then
		echo "❌ dridock TS build failed:" >&2
		printf '%s\n' "$out" >&2
		return 1
	fi
	return 0
}
# <<< install_ts_wrapper

install_ts_wrapper "$SCRIPT_DIR/dridock-ts" || exit 1
TS_BIN="$SCRIPT_DIR/dridock-ts/bin/dridock"
if [ ! -x "$TS_BIN" ]; then
	echo "❌ dridock binary not found at $TS_BIN after build."
	exit 1
fi

# >>> install_clear_unreadable (#114) -- tests/test_install_unreadable_guard.sh runs this block
# A file or directory the current user can't read anywhere in the checkout fails
# the docker build on macOS with "failed to xattr …: permission denied", and
# .dockerignore can't prevent it: the sender lists each entry's xattrs, which on
# macOS needs read permission, before the ignore patterns apply. (Linux doesn't
# need it, which is why no container-side check saw this.) `bun build --compile`
# run in the container leaves exactly such files, mode 000, in dridock-ts/. One
# broke ./install.sh on 2026-11-12 (#114).
#
# Known temp shapes (*.bun-build files) are removed, each one named. Anything
# else unreadable is NOT deleted: it might be the user's (a locked file, a
# root-owned file a container left), so the install stops and names it. That
# includes directories: never rm -rf a directory we don't recognise.
#
# Readability is tested with [ -r ] (and [ -x ] for a directory, which the
# walk must enter), not a mode bit: a mode-600 file owned by someone else has
# u+r and is still unreadable to us. find's own errors (a directory it couldn't
# enter) are reported, not discarded: they are the guard's blind spots.
#
# Deliberately stricter than the build: .dockerignore's directory excludes
# (tests/, base/, …) prune the sender's walk, so an unreadable file under one
# wouldn't break the build, but it stops the install here. That's on purpose;
# the guard doesn't try to replicate .dockerignore. .git is skipped.
#   install_clear_unreadable <dir>   rc 1 when something unreadable remains
install_clear_unreadable() {
	local dir="$1" f rc=0 err
	err="$(mktemp)" || { echo "❌ install_clear_unreadable: mktemp failed" >&2; return 1; }
	while IFS= read -r f; do
		if [ -d "$f" ]; then
			[ -r "$f" ] && [ -x "$f" ] && continue
			echo "❌ $f is a directory $(id -un) can't read or enter; the docker build would fail on it." >&2
			echo "   install.sh doesn't delete directories. Fix its permissions (chmod u+rx) or remove it." >&2
			rc=1; continue
		fi
		[ -r "$f" ] && continue
		case "$f" in
			*.bun-build)
				if rm -f "$f" 2>/dev/null && [ ! -e "$f" ]; then
					echo "🧹 removed an unreadable bun build temp file (it would fail the docker build): $f" >&2
				else
					echo "❌ $f is unreadable and couldn't be removed; the docker build would fail on it." >&2
					echo "   Remove it yourself: rm -f '$f'" >&2
					rc=1
				fi ;;
			*)
				echo "❌ $f is unreadable by $(id -un); the docker build would fail on it." >&2
				echo "   install.sh doesn't delete files it doesn't recognise. Make it readable (chmod u+r) or remove it." >&2
				rc=1 ;;
		esac
	done < <(find "$dir" -path "$dir/.git" -prune -o \( -type f -o -type d \) -print 2>"$err")
	if [ -s "$err" ]; then
		echo "❌ couldn't check everything in $dir; find reported:" >&2
		sed 's/^/   /' "$err" >&2
		rc=1
	fi
	rm -f "$err"
	return "$rc"
}
# <<< install_clear_unreadable

if ! install_clear_unreadable "$SCRIPT_DIR"; then
	echo "❌ Unreadable files in the checkout (listed above); not starting the image build." >&2
	exit 1
fi

# Build into a dedicated cb-infra colima profile (never the human's default VM).
# Project VMs are seeded from it via save|load at run time. See
# docs/design/per-project-vm.md.
CB_INFRA_PROFILE="${DRIDOCK_INFRA_PROFILE:-cb-infra}"
CB_INFRA_CTX="colima-$CB_INFRA_PROFILE"
if ! colima status -p "$CB_INFRA_PROFILE" >/dev/null 2>&1; then
	echo "🟢 Starting '$CB_INFRA_PROFILE' colima VM (image store, one-time)..."
	# cb-infra only builds + serves the image (via save|load); it runs no workloads,
	# so it stays light. Idle use is ~430MB. Bump DRIDOCK_INFRA_MEMORY (e.g. 6) if
	# building the heavier `full` image ever runs short on memory. Legacy
	if ! colima start -p "$CB_INFRA_PROFILE" \
		--cpu "${DRIDOCK_INFRA_CPU:-2}" --memory "${DRIDOCK_INFRA_MEMORY:-4}" --disk "${DRIDOCK_INFRA_DISK:-40}"; then
		echo "❌ Failed to start the $CB_INFRA_PROFILE colima VM."
		exit 1
	fi
fi

# stamp the fork semver into the image (LABEL + ENV); `dridock checkversion` reads it
# #129 (B): an unreadable VERSION used to stamp the image 0.0.0 silently, which
# then shows up only as baffling checkversion drift.
if ! DRIDOCK_VERSION="$(cat "$SCRIPT_DIR/VERSION" 2>/dev/null)" || [ -z "$DRIDOCK_VERSION" ]; then
	DRIDOCK_VERSION=0.0.0
	echo "⚠️  couldn't read $SCRIPT_DIR/VERSION; stamping the image 0.0.0 (dridock checkversion will report drift)." >&2
fi
# Only pass --build-arg CLAUDE_VERSION when explicitly overridden, so the
# Dockerfile's ARG default stays the single source of truth otherwise (#73).
_build_args=(--build-arg "DRIDOCK_VERSION=$DRIDOCK_VERSION")
if [ -n "$CLAUDE_VERSION_OVERRIDE" ]; then
	_build_args+=(--build-arg "CLAUDE_VERSION=$CLAUDE_VERSION_OVERRIDE")
	echo "   claude CLI pinned to $CLAUDE_VERSION_OVERRIDE for this build (overriding the Dockerfile ARG)."
	echo "   ⚠️  re-check the entrypoint's --remote-control capability probe — a too-old CLI"
	echo "      silently ignores unknown flags (#17)."
fi

# >>> install_report_other_variant (#109) -- tests/test_install_variant_check.sh runs this block
# Since #111 this script builds BOTH variants, so this runs only when
# DRIDOCK_SKIP_MINIMAL=1 left latest-minimal unbuilt: a tag from an earlier
# run may still be there and stale, and nothing else would say so (#109: a
# host had dridock:latest-minimal ten releases behind a fresh full image).
# Silent when the other tag is absent or current. Never fails the install.
#   install_report_other_variant <ctx> <built-tag> <other-tag> <want-version> <want-claude>
install_report_other_variant() {
	local ctx="$1" built="$2" other="$3" want_v="$4" want_c="$5" labels v c why="" runs fix
	labels="$(docker --context "$ctx" image inspect "$other" \
		--format '{{ index .Config.Labels "org.dridock.version" }}|{{ index .Config.Labels "org.dridock.claude-version" }}' 2>/dev/null)" || return 0  # swallow-ok: the other variant isn't built, so there's nothing to report on
	v="${labels%%|*}"; c="${labels#*|}"
	[ "$v" = "<no value>" ] && v=""
	[ "$c" = "<no value>" ] && c=""
	[ "$v" != "$want_v" ] && why="harness ${v:-unstamped}, not $want_v"
	if [ -z "$c" ]; then
		why="${why:+$why; }no claude-version label (built before #78)"
	elif [ -n "$want_c" ] && [ "$c" != "$want_c" ]; then
		why="${why:+$why; }claude $c, not $want_c"
	fi
	[ -z "$why" ] && return 0
	case "$other" in
		*:latest-minimal) runs="dridock runs it when DRIDOCK_MINIMAL is set"; fix="make build-minimal (or re-run ./install.sh without DRIDOCK_SKIP_MINIMAL)" ;;
		*)                runs="dridock runs it when DRIDOCK_MINIMAL is unset"; fix="make build" ;;
	esac
	echo "⚠️  Built $built. $other in the same store is stale: $why." >&2
	echo "    $runs. Rebuild it with: $fix" >&2
}
# <<< install_report_other_variant

# >>> install_build_variants (#111) -- tests/test_install_build_variants.sh runs this block
# install.sh builds BOTH image variants (#111). Through 5.14.0 it built one,
# chosen by DRIDOCK_MINIMAL, and the other rotted: minimal sat ten releases
# behind (#109). DRIDOCK_MINIMAL now only says which image dridock RUNS, and
# that one is built first, as the primary. DRIDOCK_SKIP_MINIMAL=1 opts out of
# the minimal build.
#
# Both targets are `FROM base`, and nothing is pruned between the two builds
# (one prune runs after both, as in `make build-all`), so the second build
# reuses the base stage and costs only its own layers.
#
# A failed primary build fails the install. A failed secondary build doesn't
# stop the binary install, because the image dridock runs is fine, but it is
# reported now and again at the end, and the install exits non-zero.

# install_variant_plan <DRIDOCK_MINIMAL> <DRIDOCK_SKIP_MINIMAL>
#   Sets INSTALL_PRIMARY / INSTALL_SECONDARY to "target:tag-suffix"
#   (INSTALL_SECONDARY empty when skipped). rc 1 on a contradiction.
install_variant_plan() {
	local minimal="$1" skip_raw="$2" skip=""
	case "$(printf '%s' "$skip_raw" | tr '[:upper:]' '[:lower:]')" in
		1|true|yes|on) skip=1 ;;
		""|0|false|no|off) ;;
		*) echo "⚠️  DRIDOCK_SKIP_MINIMAL=\"$skip_raw\" isn't a recognised value (1/true/yes/on to skip): building the minimal image anyway." >&2 ;;
	esac
	# Same rule as dridock's ImageRef: any non-empty value selects minimal.
	if [ -n "$minimal" ]; then
		if [ -n "$skip" ]; then
			echo "❌ DRIDOCK_SKIP_MINIMAL is set, but DRIDOCK_MINIMAL=\"$minimal\" says dridock runs the minimal image." >&2
			echo "   Unset one of them: skipping the image dridock runs would leave nothing to run." >&2
			return 1
		fi
		INSTALL_PRIMARY="minimal:latest-minimal"; INSTALL_SECONDARY="full:latest"
	else
		INSTALL_PRIMARY="full:latest"
		if [ -n "$skip" ]; then INSTALL_SECONDARY=""; else INSTALL_SECONDARY="minimal:latest-minimal"; fi
	fi
	return 0
}

# install_build_variants <ctx> <image-name> <context-dir> [build args...]
#   Builds the plan from install_variant_plan. rc 1 when the primary build
#   fails. Sets INSTALL_SECONDARY_FAILED to the tag that didn't build, or "".
install_build_variants() {
	local ctx="$1" name="$2" dir="$3"; shift 3
	local target tag spec rc
	INSTALL_SECONDARY_FAILED=""
	for spec in "$INSTALL_PRIMARY" "$INSTALL_SECONDARY"; do
		[ -z "$spec" ] && continue
		target="${spec%%:*}"; tag="$name:${spec#*:}"
		echo "🔨 Building $tag (target: $target) into ${ctx#colima-}..."
		rc=0
		docker --context "$ctx" build "$@" --target "$target" -t "$tag" "$dir" || rc=$?
		[ "$rc" -eq 0 ] && continue
		if [ "$spec" = "$INSTALL_PRIMARY" ]; then
			echo "❌ Image build failed for $tag (rc=$rc). It's the image dridock runs, so the install stops here." >&2
			return 1
		fi
		INSTALL_SECONDARY_FAILED="$tag"
		echo "❌ The second image, $tag, failed to build (rc=$rc; the build output above has the error)." >&2
		echo "   Continuing: $name:${INSTALL_PRIMARY#*:}, the image dridock runs, built fine. Retry with: $(install_make_target "$tag")" >&2
	done
	return 0
}

install_make_target() {
	case "$1" in *:latest-minimal) echo "make build-minimal" ;; *) echo "make build" ;; esac
}

# install_prune <ctx> <profile>: once, after both builds. Each rebuild leaves
# the previous tag as a dangling image (8.5GB for full), and two builds per run
# fill cb-infra's 40GB disk twice as fast, so dangling images go. Build cache
# goes only once it's a week old. A plain `builder prune -f` (no -a) spares
# only cache an image still references, and the `image prune` before it has
# just orphaned the previous tag's base stage, so unfiltered the NEXT install
# would re-run that stage (Arfy measured it, #111 review). The age filter still
# bounds the accumulation that motivated the prune (2.20.1).
# Never fails the install.
INSTALL_CACHE_KEEP="168h"
install_prune() {
	local ctx="$1" profile="$2"
	echo "🧹 Pruning dangling images, and build cache older than $INSTALL_CACHE_KEEP, in $profile..."
	if ! { docker --context "$ctx" image prune -f >/dev/null \
		&& docker --context "$ctx" builder prune -f --filter "until=$INSTALL_CACHE_KEEP" >/dev/null; }; then
		echo "⚠️  prune in $profile failed (the images are built). Reclaim space later with: docker --context $ctx image prune -f" >&2
	fi
	return 0
}

# install_finish <secondary-failed-tag>: the end-of-install verdict. rc 1 if a
# build failed OR any post-build step reported a problem, so a scripted install
# can't mistake a partial one for done, and so the caller never reaches the
# "setup complete" line on an install that isn't (#169).
install_finish() {
	local rc=0
	if [ -n "$1" ]; then
		echo "⚠️  dridock is installed, but $1 did not build, so this install is INCOMPLETE." >&2
		echo "   Retry it with: $(install_make_target "$1")" >&2
		rc=1
	fi
	if [ -n "${INSTALL_PROBLEMS:-}" ]; then
		echo "❌ this install is INCOMPLETE — these steps did not do what they said:" >&2
		while IFS='|' read -r _what _fix; do
			if [ -n "$_what" ]; then
				echo "   • $_what" >&2
				if [ -n "$_fix" ]; then echo "     $_fix" >&2; fi
			fi
		done <<-PROBLEMS
			${INSTALL_PROBLEMS}
		PROBLEMS
		echo "   The '$BIN_NAME' binary itself is installed; the items above need fixing." >&2
		rc=1
	fi
	return $rc
}
# <<< install_build_variants

install_variant_plan "${DRIDOCK_MINIMAL:-}" "${DRIDOCK_SKIP_MINIMAL:-}" || exit 1
echo "🔨 Building the local Claude Code images into $CB_INFRA_PROFILE (v$DRIDOCK_VERSION): $IMAGE_NAME:${INSTALL_PRIMARY#*:}${INSTALL_SECONDARY:+ and $IMAGE_NAME:${INSTALL_SECONDARY#*:}}"
install_build_variants "$CB_INFRA_CTX" "$IMAGE_NAME" "$SCRIPT_DIR" "${_build_args[@]}" || exit 1
install_prune "$CB_INFRA_CTX" "$CB_INFRA_PROFILE"
if [ -z "$INSTALL_SECONDARY" ]; then
	echo "   (DRIDOCK_SKIP_MINIMAL: not building $IMAGE_NAME:latest-minimal)"
	_want_claude="${CLAUDE_VERSION_OVERRIDE:-$(sed -n 's/^ARG CLAUDE_VERSION=\([^ ]*\).*/\1/p' "$SCRIPT_DIR/Dockerfile" 2>/dev/null | head -1)}"
	install_report_other_variant "$CB_INFRA_CTX" "$IMAGE_NAME:latest" "$IMAGE_NAME:latest-minimal" "$DRIDOCK_VERSION" "$_want_claude"
fi

echo "📝 Installing $BIN_NAME to $BIN_PATH..."
mkdir -p "$INSTALL_DIR" 2>/dev/null
_bin_rc=0
if [ -w "$INSTALL_DIR" ]; then
	install -m 755 "$TS_BIN" "$BIN_PATH" || _bin_rc=$?
elif command -v sudo >/dev/null 2>&1; then
	echo "⚠️  $INSTALL_DIR isn't writable; falling back to sudo."
	echo "    (set DRIDOCK_INSTALL_DIR to a user-writable dir like ~/.local/bin to avoid sudo)"
	{ sudo mkdir -p "$INSTALL_DIR" && sudo install -m 755 "$TS_BIN" "$BIN_PATH"; } || _bin_rc=$?
else
	echo "❌ $INSTALL_DIR isn't writable and sudo is unavailable."
	echo "   Set DRIDOCK_INSTALL_DIR to a writable directory and re-run."
	exit 1
fi
# Fatal, not a recorded problem: nothing after this is worth doing, and with an
# older binary already at $BIN_PATH every later step PASSES against it — the
# completion step runs that old binary and succeeds, so the install used to end
# in "setup complete" with the previous version in place (#169, Bear).
if [ "$_bin_rc" -ne 0 ]; then
	echo "❌ could not install $BIN_NAME to $BIN_PATH (rc=$_bin_rc)." >&2
	echo "   If an older $BIN_NAME is already there, it is still the one that runs. The images were rebuilt, so they may be newer than it." >&2
	exit 1
fi
unset _bin_rc

# #41 — on macOS, `bun build --compile` produces an adhoc linker-signed Mach-O.
# Overwriting the installed binary in place (upgrade path) invalidates the cached
# cdhash for that inode → AMFI SIGKILLs every subsequent invocation with rc 137
# ("Killed: 9"). First-install to a fresh path is fine; it's the SECOND install.sh
# run that breaks. Re-signing ad-hoc restores a valid signature. No cert, no sudo —
# same signature type bun emits.
if [ "$(uname -s)" = "Darwin" ] && command -v codesign >/dev/null 2>&1; then
	# House rule (CLAUDE.md:105): a step that skips or fails silently must print a
	# stderr line the user will see AND surface a rc a caller can act on. Bare
	# `|| true` would swallow both; here we let codesign's own stderr through (so
	# the user sees "codesign: ...") and follow with a one-liner recovery hint.
	_cs_rc=0
	if [ -w "$BIN_PATH" ]; then
		codesign --force --sign - "$BIN_PATH" || _cs_rc=$?
	elif command -v sudo >/dev/null 2>&1; then
		sudo codesign --force --sign - "$BIN_PATH" || _cs_rc=$?
	fi
	if [ "$_cs_rc" -ne 0 ]; then
		# #169: this warned and the install still ended in "setup complete". On an
		# upgrade an unsigned binary is SIGKILLed on every run (#41) — the install
		# has not succeeded in any sense the user cares about.
		install_problem "codesign re-sign failed (rc=$_cs_rc), so $BIN_NAME may die with 'Killed: 9' on every run (#41)" \
			"Re-sign it with:  codesign --force --sign - $BIN_PATH"
	fi
	unset _cs_rc
fi

# Clean up the pre-4.0.0 side-by-side `dridock-ts` binary if it exists at a
# different path than the new canonical `$BIN_PATH`. Pre-4.0.0 install.sh
# installed `dridock` (bash) + optionally `dridock-ts` (TS) side-by-side; 4.0.0
# collapses to just `$BIN_NAME` (TS binary, default `dridock`). Leaving the
# stale `dridock-ts` on PATH is the exact stale-binary footgun that bit Arfy
# on #40 — same binary name, different age, silent divergence. Removing it
# forces muscle memory (and any scripts) to update to the canonical name.
# Arfy called this out on #47 pre-build.
_STALE_TS="$INSTALL_DIR/dridock-ts"
if [ -e "$_STALE_TS" ] && [ "$_STALE_TS" != "$BIN_PATH" ]; then
	if [ -w "$_STALE_TS" ] || [ -w "$INSTALL_DIR" ]; then rm -f "$_STALE_TS"
	elif command -v sudo >/dev/null 2>&1; then sudo rm -f "$_STALE_TS"; fi
	if [ ! -e "$_STALE_TS" ]; then
		echo "🧹 Removed stale side-by-side $_STALE_TS (4.0.0 collapses to just '$BIN_NAME')."
	else
		install_problem "could not remove the stale $_STALE_TS, so an old binary is still on your PATH (#40)" \
			"Remove it yourself:  rm -f $_STALE_TS"
	fi
fi
unset _STALE_TS

# Install host-agent.py next to the wrapper (`dridock host-agent` resolves it there via
# process.execPath — see #44). The opt-in Mac agent for `dridock host-agent up`
# (Approach 2). Best-effort; skip if absent.
if [ -f "$SCRIPT_DIR/host-agent.py" ]; then
	# The echo used to be unconditional, and there was no else: a read-only
	# INSTALL_DIR with no sudo installed nothing and still reported success (#169).
	_ha_rc=0
	if [ -w "$INSTALL_DIR" ]; then
		install -m 755 "$SCRIPT_DIR/host-agent.py" "$INSTALL_DIR/host-agent.py" || _ha_rc=$?
	elif command -v sudo >/dev/null 2>&1; then
		sudo install -m 755 "$SCRIPT_DIR/host-agent.py" "$INSTALL_DIR/host-agent.py" || _ha_rc=$?
	else
		_ha_rc=126
	fi
	if [ "$_ha_rc" -eq 0 ]; then
		echo "📝 Installed host-agent.py to $INSTALL_DIR (for '$BIN_NAME host-agent')"
	else
		install_problem "host-agent.py was NOT installed to $INSTALL_DIR (rc=$_ha_rc)" \
			"'$BIN_NAME host-agent up' needs it. Make that directory writable, or set DRIDOCK_INSTALL_DIR to one that is, and re-run."
	fi
	unset _ha_rc
fi


# Install the /dridock Claude Code skill (human status glance) into the user's global
# skills dir, so /dridock works in any project. Skip with DRIDOCK_SKIP_SKILL=1
#
if [ -z "${DRIDOCK_SKIP_SKILL:-}" ] && [ -d "$SCRIPT_DIR/skills" ]; then
	SKILLS_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
	# Both errors used to go to /dev/null with no else, so a failure here printed
	# NOTHING and the install still ended in "setup complete" (#169). The real
	# error is left on stderr now: it names the path and the reason.
	if mkdir -p "$SKILLS_DIR" && cp -R "$SCRIPT_DIR/skills/." "$SKILLS_DIR/"; then
		echo "📝 Installed Claude Code skill(s) to $SKILLS_DIR (use /dridock in a project)"
	else
		install_problem "the /dridock Claude Code skill was NOT installed to $SKILLS_DIR" \
			"/dridock won't work in your projects. Fix that directory, or re-run with DRIDOCK_SKIP_SKILL=1 to skip it deliberately."
	fi
fi

# Install the shell helpers (cbx-ps / cbx-sh / cbx-vm / cbx-claude + tab-completion)
# and source them from your rc. Skip with DRIDOCK_SKIP_SHELL_HELPERS=1 (legacy
#
if [ -z "${DRIDOCK_SKIP_SHELL_HELPERS:-}" ] && [ -f "$SCRIPT_DIR/claudebox-shell.sh" ]; then
	# Prefer the DRIDOCK_ override, else the default
	# ~/.local/share/dridock/. Legacy ~/.local/share/claudebox/ is NEVER
	# auto-migrated. If both dirs co-exist post-upgrade, we install to dridock/
	# and print a one-liner recommending cleanup.
	_LEGACY_SHARE="$HOME/.local/share/claudebox"
	SHARE_DIR="${DRIDOCK_SHARE_DIR:-$HOME/.local/share/dridock}"
	# Both were unchecked, and the rc-append below ran anyway: a failed install
	# here left `source <a file that does not exist>` in the user's ~/.zshrc, so
	# EVERY new shell printed an error (#169). Nothing touches the rc now unless
	# the file it would source is actually there.
	_sh_rc=0
	mkdir -p "$SHARE_DIR" || _sh_rc=$?
	if [ "$_sh_rc" -eq 0 ]; then
		install -m 644 "$SCRIPT_DIR/claudebox-shell.sh" "$SHARE_DIR/claudebox-shell.sh" || _sh_rc=$?
	fi
	if [ "$_sh_rc" -ne 0 ]; then
		install_problem "the shell helpers were NOT installed to $SHARE_DIR (rc=$_sh_rc)" \
			"Your shell rc was deliberately left untouched: sourcing a file that isn't there would error in every new shell. cbx-ps, cbx-sh, cbx-logs, cbx-vm and cbx-claude are unavailable."
	fi
	if [ "$_sh_rc" -eq 0 ] && [ "$SHARE_DIR" != "$_LEGACY_SHARE" ] && [ -e "$_LEGACY_SHARE/claudebox-shell.sh" ]; then
		echo "🧹 note: legacy $_LEGACY_SHARE/claudebox-shell.sh still present. Safe to remove"
		echo "   after confirming your ~/.zshrc / ~/.bashrc \`source\` line points at $SHARE_DIR."
	fi
	MARKER="# claudebox-shell helpers"
	case "${SHELL##*/}" in
		zsh) RC="$HOME/.zshrc" ;;
		*)   RC="$HOME/.bashrc" ;;
	esac
	if [ "$_sh_rc" -ne 0 ]; then
		: # already reported; never write a source line for a file we didn't install
	elif [ -f "$RC" ] && grep -qF "$MARKER" "$RC"; then
		echo "🐚 Shell helpers already sourced from $RC (updated $SHARE_DIR/claudebox-shell.sh)"
	else
		# The `if` form, not `|| _rc=$?`: shellcheck 0.9.0 (the container's) raises
		# SC2320 on reading $? after a compound command, and the gate's shellcheck
		# version differs by side (#169, Bear).
		if { echo ""; echo "$MARKER"; echo "source \"$SHARE_DIR/claudebox-shell.sh\""; } >> "$RC"; then
			echo "🐚 Installed shell helpers -> $SHARE_DIR/claudebox-shell.sh (sourced from $RC)"
			echo "   new commands: cbx-ps, cbx-sh, cbx-logs, cbx-vm, cbx-claude"
			echo "   run 'source $RC' or open a new shell to use them."
		else
			install_problem "the shell helpers are installed, but $RC could not be updated" \
				"Add this line to it yourself:  source \"$SHARE_DIR/claudebox-shell.sh\""
		fi
	fi
	unset _sh_rc
fi

# Bash completion (#13, 2.24.0). Drop the completion script into the XDG-standard
# path where bash-completion picks it up automatically. Non-fatal.
COMPLETION_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions"
# #169: a failure anywhere below used to print a soft note on stdout (or nothing,
# when the mkdir failed) and the install still ended in "setup complete". Running
# `$BIN_PATH completion bash` is also the first time the freshly installed binary
# is EXECUTED, so a failure here is the canary for a binary that cannot run at all.
_comp_rc=0
if mkdir -p "$COMPLETION_DIR"; then
	# Run the binary FIRST and write the file second, so the two failures are
	# told apart: a failed redirect used to be reported as "the binary may not be
	# executable at all" (#169, Bear). The binary's own stderr is left visible.
	if _comp_out="$("$BIN_PATH" completion bash)"; then
		if printf '%s\n' "$_comp_out" > "$COMPLETION_DIR/$BIN_NAME"; then
		echo "🐚 Installed bash completion -> $COMPLETION_DIR/$BIN_NAME"
		if [ -z "${BASH_COMPLETION_VERSINFO:-}" ] && ! [ -r /usr/local/etc/profile.d/bash_completion.sh ] && ! [ -r /opt/homebrew/etc/profile.d/bash_completion.sh ] && ! [ -r /opt/local/etc/bash_completion ]; then
			echo "   ℹ️  bash-completion not detected — install it (e.g. 'brew install bash-completion') for auto-loading,"
			echo "      or source the file yourself:  source $COMPLETION_DIR/$BIN_NAME"
		fi
		else
			install_problem "bash completion could not be written to $COMPLETION_DIR/$BIN_NAME" \
				"Tab-completion for '$BIN_NAME' is unavailable; nothing else is affected."
		fi
	else
		_comp_rc=$?
		install_problem "'$BIN_NAME completion bash' failed (rc=$_comp_rc) — this is the first run of the binary just installed, so it may not be executable at all" \
			"Check it with:  $BIN_PATH --version    (on macOS a 'Killed: 9' means the signature, see above)"
	fi
else
	install_problem "could not create $COMPLETION_DIR, so bash completion was NOT installed" \
		"Tab-completion for '$BIN_NAME' is unavailable; nothing else is affected."
fi
unset _comp_rc _comp_out

install_finish "$INSTALL_SECONDARY_FAILED" || exit 1
echo "✅ dridock (Claude Code) setup complete! You can now use '$BIN_NAME' command from any directory."

# Nudge if the install dir isn't on PATH (common for ~/.local/bin on macOS)
case ":$PATH:" in
	*":$INSTALL_DIR:"*) ;;
	*)
		echo ""
		echo "ℹ️  $INSTALL_DIR is not on your PATH. Add it, e.g.:"
		echo "     echo 'export PATH=\"$INSTALL_DIR:\$PATH\"' >> ~/.zshrc && exec \$SHELL"
		;;
esac

echo ""
echo "🔑 SSH key for git auth INSIDE the container is at:"
echo "   $HOME/.ssh/claudebox/id_ed25519.pub"
echo "   Add it to EACH git host you push/pull from inside claudebot (GitHub, GitLab,"
echo "   Bitbucket, Gitea, self-hosted — one key covers them all). This is the harness's"
echo "   provider-agnostic path for git ops (see docs/design/git-and-api-auth.md)."
echo ""
echo "   Per-provider API tokens (for gh/glab/… inside the container, NOT for git):"
echo "     $BIN_NAME bootstrap --seed-secret GH_TOKEN='gh auth token'      # GitHub"
echo "     $BIN_NAME bootstrap --seed-secret GITLAB_TOKEN='glab auth token'  # GitLab"
echo "   secrets.env stores them per-project (gitignored, chmod 600)."
