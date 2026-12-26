# Versioning & releases

This fork uses [semantic versioning](https://semver.org) on its **own** version
line, starting at **2.0.0** (2026-07-06). We deliberately start **above** upstream
claudebox's highest pre-fork tag (`v1.11.0`) so the fork's versions and tags never
collide with the inherited upstream history and sort cleanly above it — which also
keeps things coherent if upstream ever pulls from us or we pull from them. Upstream's
`1.x` history is preserved in `CHANGELOG.md` below the fork's entries.

## Why a version matters here

The host wrapper (`wrapper.sh`, installed as `dridock` in 3.0+ — was `claudebox` in 2.x) and the built image
(entrypoint + baked helpers like `cb-browser`) share an **IPC contract**: sidecar
filenames/formats (`.<container>-auth` / `-secrets` / `-args` / …), forwarded env,
the `cb-browser` `/out` convention, secrets injection. If they drift — you update
one but not the other — you get subtle, confusing breakage. The version makes drift
**detectable**.

## Source of truth

- **`VERSION`** (repo root) holds the current semver — the single source of truth.
- **`wrapper.sh`** embeds it as `DRIDOCK_VERSION` (3.0+; was `CLAUDEBOX_VERSION` in
  2.x); a unit test (`tests/test_cbvm.sh`) asserts the two match, so they can't
  silently diverge.
- The **image** stamps it at build time via `Dockerfile` `ARG`/`ENV`/`LABEL
  org.dridock.version` (3.0+; the `checkversion` reader still falls back to the
  legacy `org.claudebox.version` label for one deprecation cycle), passed by
  `make` / `install.sh` as `--build-arg DRIDOCK_VERSION=…`.

## Checking for drift

- `dridock version` — print the host wrapper's semver.
- `dridock checkversion` — compare the wrapper against the version baked into the
  claudebot image (both the `cb-infra` build/store image and this project's VM), and
  warn on drift with direction-specific guidance (rebuild the image / reinstall the
  wrapper). Read-only; never boots a VM. Images built before versioning read as
  `unstamped` until the next `make build`.
  It also lists **every variant tag** in cb-infra (`latest` and `latest-minimal`),
  marks the one dridock runs, and flags any whose harness version lags the wrapper or
  whose `org.dridock.claude-version` differs from the checkout's `ARG CLAUDE_VERSION`,
  or is missing, which means the image predates #78. Before #109 it looked at
  `dridock:latest` only, and said "in sync" on a host whose minimal image was ten
  releases behind.

## When to bump (semver)

- **PATCH** (`2.0.0 → 2.0.1`) — fixes/docs, no contract change.
- **MINOR** (`2.0.0 → 2.1.0`) — new features, **or a backward-compatible (additive)
  change to the host↔container IPC contract**: a new sidecar file / forwarded env /
  baked helper that a newer peer adds and an older peer safely ignores (e.g. adding
  the `-secrets` sidecar).
- **MAJOR** (`2.0.0 → 3.0.0`) — a **breaking** contract change: a renamed/removed
  sidecar, or a changed format/semantics an older peer would misread. This is what
  `checkversion`'s drift warning most wants to catch.

## Release steps

How a version branch becomes a release. This is the order 6.0.0 ran (#137, #142); the
model behind it is in [Version branches](#version-branches--release-xyz-137). The
version branch's owner drives it, Alan runs the Mac steps, Arfy runs the macOS suite.

**0. Ready:** the milestone's open count is 0, and every issue branch is merged into
`release-X.Y.Z`.

**1. The release commit**, on the version branch tip. It goes **first**, so every check
below runs against the exact commit that will be tagged, with the new version in force
(`test_deprecation_deadlines` reads its rows from `VERSION`'s major).
- Bump **`VERSION`** and **`DRIDOCK_TS_VERSION`** in `dridock-ts/src/domain/dridockVersion.ts`
  together; `tests/test_version_sync.sh` enforces it (until #103 nothing did, and the
  first symptom of a mismatch was `dridock checkversion` reporting drift at runtime).
- **`CHANGELOG.md`:** move the `## [Unreleased]` entries under a new
  `## [X.Y.Z] - <date>` heading directly **below** it, and **keep `## [Unreleased]`**, empty
  (`dridock harness update-cli` writes under it; renaming it broke 5.13.0, #105/#106).
  Open with a short upgrade summary when anything is breaking; merge duplicate `###`
  headings; count the entries before and after.
- Run **every** docker-free test function before pushing it: loop over each
  `tests/test_*.sh`'s `ALL_TESTS+=(…)` names (skipping only the daemon/token suites, a
  property of what the function needs, not a list anyone picks), **plus any
  `tests/test_*.sh` that doesn't register** (#140: the loop can't see those by
  construction; `test_report_bug.sh` is one), plus `bun test` and `tsc --noEmit`. **Not a
  hand-picked list**: 6.0.0's picked list missed `test_env_var_readers`, and #139 was found
  only at step 3. Read each rc **directly, never through a pipe**: `cmd | tail` reports
  `tail`'s rc, which produced a false tsc result during 6.0.0.

**2. The gate**, all against that tip:
1. **Install (Alan, Mac shell):** `./install.sh` on the tip, ending in `✅ setup complete`
   ([the install gate](#the-install-gate--alan-runs-installsh-from-his-mac-shell)), then
   `dridock down && dridock start` in the harness project; `dridock checkversion` then
   reads **in sync for both variants**, full and minimal (#111: a minimal image once sat
   ten releases behind a fresh full one, and the release record is where both are
   confirmed). If the export fails with
   `parent snapshot … does not exist`, run `docker --context colima-cb-infra builder prune -af`
   and install again (cb-infra's image store, not the code; seen at 6.0.0).
2. **In-container (Bear):** the container runs the new image (its `.Image` is the
   `dridock:latest` id, label `X.Y.Z`); the baked files are the new ones; the **full
   `bash test.sh` with no arguments** (it takes *function* names, not file names: 6.0.0's
   first run passed file names and ran nothing); and every `tests/test_*.py` (CLAUDE.md
   names them). **Run this from the real workspace checkout, never from a git worktree
   outside it.** Under docker-out-of-docker only the workspace path is shared with the VM,
   so a suite's `-v "$WORKDIR/tests/.tmp…"` mounts nothing from a worktree elsewhere and the
   daemon suites fail on empty bind mounts — `78 passed, 18 failed` from `~/.claude/tmp`,
   all 17 real failures environmental, where the same tip gave 89/0 from the workspace
   (Bear, #144). A worktree is fine for the sweep in step 3 — the tests it selects mount
   nothing — but the sweep is **not** daemon-free: `test.sh` runs `setup()` first whatever you
   ask it to run, and on macOS that creates a VM (see step 3).
3. **macOS (Arfy):** the sweep below, `bun test`, and `tsc --noEmit`, each rc read directly.

   **Put the Mac's own tools first**, before the sweep:
   `p="$(bash gate.sh stock-path)" && export PATH="$p"`. Arfy's account has GNU
   tools ahead of Apple's, and the container has only GNU ones, so a test that needed GNU `stat`
   passed on both and failed on a stock Mac (#178). With this line the run answers for the Mac
   everyone else has, `/bin/bash` 3.2 included. Apple's `git`, `make` and `python3` refuse to
   run until Xcode's licence is accepted; `stock-path` then uses your `PATH`'s own and says so,
   where a plain `export` turned 11 of 43 files red (#177).
   **Treat a red here as a bug until it's shown to be the environment**, not the reverse: the
   first run turned up four, two of them were first put down to the environment, and all four
   were bugs in the tests.

   Exclude the daemon suites **by file**, not by function name. A skip list of function
   names looks more precise and isn't: `^test_cron$` doesn't match `test_cron_end_to_end_fires`,
   so six daemon tests ran without a daemon and reported `45 passed, 6 failed` during 6.0.0's
   gate (#144). One invocation, not one per function — 51 separate `bash test.sh <fn>` calls
   each re-source every test file and the sweep ran past ten minutes.

   **It is not instant, and the wait comes before any test output.** `test.sh` calls `setup()`
   unconditionally, and on the colima backend that creates the throwaway `cb-cbxtest` VM and
   builds the minimal `:test` image before the first test runs; on the `docker` backend
   (in-container) it only builds the image — confirmed from that side by its own setup line,
   `docker backend: building the test image on the ambient daemon (no test VM)...` — which is why
   this step is cheap for Bear and not for Arfy. **Every measurement so far falls between 65s and
   300s, nearly all of it silent. It has not hung.** **The cause is not established**: the two
   slowest were 299s to the second, which looks like a fixed timeout rather than a variable cost.
   The individual timings live in the **release records** — each gate's 2.3 report names its own —
   so this paragraph carries the range and not a tally. That is deliberate: a count here goes
   stale at every gate by construction, and three releases running corrected a shape read off too
   few points. The numbers also come from **one** Mac and two macOS accounts, now across two macOS
   versions, so they describe that host rather than the sweep: another machine could be tighter or
   worse.

   **Two `test.sh` runs cannot overlap on a Mac.** Both use the same throwaway VM profile
   (`cb-cbxtest`), so a second invocation started while a sweep is running dies on a
   `lima.yaml` the first has already cleaned up — and the message blames colima, not the
   collision. Run them one at a time; the sweep already running is the one to wait for.
   (#171, after exactly this on the #168 gate. The sweep itself was unaffected: it had
   finished.)

   **`shellcheck` differs by side, so a clean run on one does not cover the other.** The
   container has 0.9.0 and Arfy's Mac has 0.12.0, and each has checks the other
   lacks: 0.9.0 has flagged SC2120 on a no-op `||` and SC2320 on reading `$?` after a compound
   command, which 0.12.0 passes, and only 0.12.0 has SC2329, a function never invoked (#174).
   A branch whose shell changes are checked on only one side is checked on only one side — say
   which in the report (#171).

   **Read the runner's rc, not your filter of its output.** `bash test.sh <name>` with a
   name that doesn't exist prints a usage message and exits 1 — and a `grep -E 'FAIL|passed,'`
   over that output shows *nothing*, which reads exactly like a clean run. A filtered run
   that produced no lines at all has not passed; it has not run (#171, after a force-push
   off the back of one).

   **To find out which step it is**, on the next slow run: `setup()` prints two lines before the
   first test (`tests/common.sh:221,227`) — `creating throwaway test VM (cb-cbxtest)...` then
   `building dridock test image (dridock:test) into cb-cbxtest...` — so *which of those the long
   silence follows* already says whether the time goes to `colima start` or to the image build.
   `_setup_step` captures each command's output and discards it on success, so nothing is written
   down: read it live, or timestamp the stream
   (`bash test.sh … | while IFS= read -r l; do printf '%s %s\n' "$(date +%T)" "$l"; done`).
   If it is `colima start`, then `colima start -p cb-cbxtest --verbose` by hand, or
   `~/.colima/_lima/colima-cb-cbxtest/ha.stderr.log` read **before** `cleanup()` deletes the
   profile, is where to look. (#148 replaced "takes seconds" with a range; #154 removed the
   "slowest was the first run of the day" explanation, which the fifth run contradicted at exactly
   the same 299s; #164 dropped "bimodal", which the seventh run contradicted with a 139s between
   the two groups — each of these described a pattern drawn from too few points. #168 then dropped
   the tally itself: it had already gone stale twice more, at the 6.2.0 gate and again on the first
   run after a macOS upgrade, so the text now gives a range and points at the release records.)

   ```sh
   # >>> sweep_exclusions (#168) -- tests/test_sweep_exclusions.sh reads this list
   CONTAINER_FILES="test_api.sh test_build.sh test_cron.sh test_cron_telegram.sh \
                    test_e2e_telegram.sh test_entrypoint.sh"
   # <<< sweep_exclusions
   run=""
   for f in tests/test_*.sh; do
       b=$(basename "$f")
       case " $CONTAINER_FILES " in *" $b "*) continue ;; esac
       run="$run $(awk 'BEGIN{x=0}{l=$0;sub(/#.*/,"",l);
           if(x==0){if(l~/ALL_TESTS\+=\(/){sub(/.*ALL_TESTS\+=\(/,"",l);x=1}else next}
           if(l~/\)/){sub(/\).*/,"",l);x=0} print l}' "$f" \
           | tr -s ' \t' '\n\n' | grep -E '^[A-Za-z_][A-Za-z0-9_]*$' | tr '\n' ' ')"
   done
   bash test.sh $run
   ```

   `tests/test_shell_tests_registered.sh` (#140) guarantees the `ALL_TESTS` scrape sees every
   file, so this enumerates the same population the runner does, and
   `tests/test_sweep_exclusions.sh` (#168) guarantees the list above is the set that really
   needs one — a listed name that drives no Docker is red, and so is a swept file that drives
   Docker without saying why. Report the **file** count with the function count, both measured
   on the day ("26 suites" in the 6.0.0 record meant files); don't carry a written-down total,
   which goes stale at the next test anyone adds.

   **Report the skip count too, and treat any skip as unfinished gate work (#171).** Since #171
   the results line is `N passed, M failed, K skipped`, and a skipped test is one that returned
   0 **without asserting anything** — a missing `bun`, an unreachable docker daemon, a uid it
   couldn't get. Those used to count as passes, so a sweep could report full coverage it never
   provided. Skips don't fail the suite, and `test.sh` names them under `asserted nothing:`;
   a gate report that shows skips has to say which tool was missing and what went unverified,
   because on that run the thing those tests check was not checked at all. A test that skips
   *some* cases but asserts others is a pass, by design — its own SKIP lines stay visible.

   **Five skips are expected, and each has a fixed answer.** The four tests in
   `tests/test_e2e_telegram.sh` are exempt from the gate for good (Alan, 2026-12-25): they need a
   login session for a real Telegram account stored on a test machine, and that risk outweighs
   what they'd catch. `test_entrypoint_workspace_ownership` always skips on the docker backend, so
   the macOS side runs it by name at each release (`bash test.sh test_entrypoint_workspace_ownership`);
   the sweep above leaves its file out. A gate report still names all five, and never counts a
   skip as a pass. Any other skip is unfinished work.

   **The list is not about whether Docker exists, and the sweep is not docker-free.** `setup()`
   creates the test VM and builds the `:test` image on *every* run, this sweep included, on both
   backends — that cost is paid either way. These six are held back because they **start
   containers and call the live API**, which is time and money per test. A swept file may still
   drive the daemon if it says why: `tests/test_dockerignore.sh` carries a `# sweep-ok:` line
   (the `# swallow-ok:` convention from #129), because a `docker build` against the daemon
   `setup()` already provides is a different, bounded cost. The old name `DOCKER_FILES` invited
   the mistake #168 fixed — a file was on the list for being called
   `test_entrypoint_sidecar_warning.sh`, not for needing anything.

4. **Hands-on checks**, listed on the release issue: the behaviours no test can show,
   usually "a second live process survives" (6.0.0: #126's refusal with the first
   session still alive, #138's cron refresh). Before any check that retags
   `dridock:latest`, **keep a name on the original**
   (`docker --context colima-cb-infra tag dridock:latest dridock:gate-backup`): in a
   containerd image store an untagged image is dropped, and 6.0.0 had to restore it with a
   `save | load` from the project VM.

A failure is fixed on an issue branch, reviewed, and merged **on top** of the release
commit (don't rebase under a branch others have pulled). It adds its CHANGELOG line to the
release's section, and the gate re-runs on the new tip.

**3. Tag and fast-forward:**
```sh
git tag -a vX.Y.Z -m vX.Y.Z <tip>          # check it's free first: see the fork gotcha
git push <remote> vX.Y.Z                   # tag first, so the remote never has an untagged master tip
git push <remote> <tip>:refs/heads/master  # refused unless a fast-forward onto an exact vX.Y.Z
```
The pre-push guard reads **local** tags (`git tag --points-at`), so it's the `tag -a`
that satisfies it; if a master push is refused, look at your local tags, not the remote's.

**Fork gotcha:** the clone inherited upstream's `v0.x`–`v1.x` tags locally, so a tag name
may already exist pointing at an ancient upstream commit. Check `git rev-list -n1 vX.Y.Z`
first. If it resolves to an upstream commit, replace it:
`git tag -f -a vX.Y.Z <tip>`, then `git push --force <remote> vX.Y.Z`. The remote fork
only carries the tags we push.

**4. Close out:** close the milestone; post the release record on the release issue (the
tag, the master range, and each gate step with its evidence and environment); delete
`release-X.Y.Z` (the tag marks the commit; a hotfix branches from the tag); cut the next
`release-X.Y.(Z+1)` or `release-X.(Y+1).0` from master, with a milestone of the same name.

## Branch naming — `<issue#>-<slug>`

Work branches are named for the **GitHub issue they close**, issue number first:

```
62-mcp-pin-api-mode
58-container-xdg-persistence
56-container-side
46-agent-teams
```

The number goes first so `git branch -r` sorts and greps by issue, and so anyone
looking at a branch can find the *why* without reading the diff. The slug is a short
kebab-case hint, not a description — the issue holds the detail.

Rules:

- **One issue per branch.** If a fix spans two issues, either they're really one issue
  (merge them) or they're really two branches. Bundling means neither issue's history
  is reviewable on its own.
- **File the issue first.** A branch with no issue number has nowhere to record the
  problem statement, the options considered, or the verification — see
  [Filing an issue](#filing-an-issue) below.
- **Reference the issue in every commit** on the branch (`fix(#62): …`), so the fix is
  traceable from `git log` alone once the branch is gone.

Two pre-3.0 branches (`wrapper-typescript-rewrite`, `dridock-skill-statusline`) predate
this convention. Don't take them as precedent.

### Version branches — `release-X.Y.Z` (#137)

**Work for the next version accumulates on a long-running branch named for it, and
`master`'s tip is always a tagged release: master only ever moves forward, by a
fast-forward, onto one.** (Not "every master commit is a release": an ff-merge of the
version branch brings all its commits, and only the tip carries the tag.) Decided by Alan on 2026-11-17, after master
ended up carrying #123's breaking 6.0 change under the label 5.14.0 while 6.0.0 itself
couldn't ship: merging each finished issue straight to master put half-finished work
there, and its problems surfaced later.

```
master ── v5.14.0 ────────────────────────────── v6.0.0
              \                                  /
               release-6.0.0 ──●──●──●──●── release commit (VERSION, CHANGELOG, tag)
                              /  /     \
                  129-swallow-audit     135-remove-migrators …
```

- **One version branch per upcoming release, `release-X.Y.Z`, cut from master** (the
  last release) when work for that version starts. It is the integration branch: Alan and
  the agents run its tip day to day, so problems show up there and not after release.
  Don't name it `vX.Y.Z`: that's the tag's name, and git would make the two ambiguous.
- **Issue branches start from the version branch and merge back into it.** Naming
  (`<issue#>-<slug>`), sign-off and "the owner merges" are unchanged; only the target
  differs. Fast-forward where possible, and rebase onto the version branch when it has
  moved.
- **Scope is a GitHub milestone named for the version** (`6.0.0`): every issue that will
  ship in it, open or closed. "Is 6.0 done?" is "is the milestone's open count 0?".
- **`VERSION` is bumped only by the release commit**, the last commit on the branch
  (`VERSION` + `dridockVersion.ts` + the CHANGELOG heading, nothing else). Until then the
  branch name says what's coming, and `VERSION` still names the last release. A `-dev`
  label isn't a substitute: `Version.parseLoose` reads `6.0.0-dev` as `6.0.0`, the strict
  parser rejects it, and bumping early would also turn `test_deprecation_deadlines` red on
  every commit until the version's removals have landed.
- **The tag goes on the branch tip, and the tip's CHANGELOG must describe the tip.** That
  is the invariant; "the bump is the last commit" is only the usual way to get it. A fix
  found by the release gate after the release commit lands *on top* (don't rebase under a
  version branch others have pulled), and that same fix adds its CHANGELOG line to the
  release's section. 6.0.0 did exactly this: #139 landed after `603ca8d` (Arfy, #139).
- **Releasing** follows [Release steps](#release-steps): the release commit first, then the
  gate against it (install, in-container, macOS, hands-on), then tag, fast-forward master,
  close out. Baked files (`entrypoint.sh`, `cb-*`, `features/`, the shim) reach a container
  only after `dridock down && dridock start`, which is why the gate has an in-container step (#118).
- **Hotfixes** to the released version: `release-X.Y.(Z+1)` from the last tag, released
  to master the same way, then **merged forward** into the open version branch so the
  fix isn't lost at the next release.
- **Enforced, not trusted:** `.githooks/pre-push` refuses to push `master` (or `main`)
  unless its new tip carries an exact `vX.Y.Z` tag (not `v6`, not `-rc1`), refuses a
  push that isn't a fast-forward of the remote's master (a rewritten history re-tagged
  would otherwise pass), and refuses deleting it. Override for a genuine one-off:
  `DRIDOCK_ALLOW_MASTER_PUSH=1 git push …`. A fast-forward merge runs no hook at all, so
  push is the one place a check can sit, which is why the guard lives there and not
  beside the pre-commit one.
- **The hook's limit (Arfy):** it guards only clones that have it installed, and unlike
  the pre-commit guard it protects a SHARED resource. A clone that never ran `make hooks`
  pushes master freely (#104 is a second checkout that went two months without it).
  The real boundary is GitHub branch protection on `master` (restrict who can push,
  require linear history), which Alan sets in the repo settings; the hook complements
  it, it doesn't replace it.

**The first one:** `release-6.0.0` was cut from master `1fd5bfc`, which had been frozen as
is (Alan, option A: it held #123's 6.0 change under the 5.14.0 label and wasn't rewritten).
It released as `v6.0.0` → `3afe3db` on 2026-11-17, with #139 found and fixed by the gate.
`release-6.1.0` was cut from that.

#### History: the standalone release commit (#103)

Before #137, `release-X.Y.Z` named a short-lived branch carrying only a release commit
(`VERSION` + `dridockVersion.ts` + `CHANGELOG.md`) for a cut spanning work that had
already merged to master, as 5.12.0 did. That commit is now simply the **last commit on
the version branch**, so the name keeps its meaning (the branch whose tip becomes
X.Y.Z) and gains a lifetime. Two rules from #103 still hold: a release closes no issue,
so its CHANGELOG entry is its record; and don't reach for `DRIDOCK_ALLOW_MASTER_COMMIT=1`
instead of a branch.

### Installing the guard — `make hooks`

The pre-commit guard lives in `.githooks/`, which git does not read. It has to be
copied into `.git/hooks/`, and that is what **`make hooks`** does — once per clone:

```bash
make hooks          # install / refresh every hook in .githooks/
make hooks-check    # report missing, stale, or shadowed hooks; silent when clean
```

Since #104 you get it for free: `./install.sh` runs the installer before the image
build, and a SessionStart hook nags when this clone's copies are missing or stale.
Three layers because one wasn't enough — on 2026-11-09, two months after this file
started requiring the step, a second checkout of this repo on the same host
(`~aberezin/.../docker-out-of-docker/docker-claudebox`, since deleted — 2026-11-15) still
held only `.git/hooks/*.sample`. The guard was documented as enforced and was absent from a
live checkout. Name the path, not the owner: the first draft of these comments
attributed that checkout to Bear, and Bear disproved it — its workspace is a
*different* directory (`docker-claudebox-in-claudebox`, still the one as of 2026-11-15)
and `docker-claudebox` was never mounted into its container at all.

**Staleness is the quieter half.** `.githooks/pre-commit` has changed twice (5.4.0
reworded its refusal, #103 added the release-branch advice). A clone that installed
the old copy has a guard that is present, executable, passing, and handing out advice
this repo has retracted. `make hooks-check` is what notices.

**The guard also refuses a lost exec bit (#116), on every branch.** A commit that
takes a tracked file from `100755` to `100644` is refused with the file named and a
`chmod +x … && git add …` line to fix it. Override for a deliberate removal:
`DRIDOCK_ALLOW_MODE_CHANGE=1 git commit …` (it doesn't bypass the master check).
Finishing a conflicted merge by hand only warns: the removal came from the merged
branch, and `chmod +x` there would undo it. A brand-new script has no mode change to
catch, so the guidance says to `chmod +x` after any `sed -i` and check `git ls-files -s`. The
usual cause is GNU `sed -i` on the virtiofs workspace mount: it renames a temp file
over the original and the mode doesn't survive, so a 755 script comes out 600 and git
stages it as 644. `entrypoint.sh` lost its bit that way on #105 and #107, and review
caught it both times. The baked framework guidance tells every claudebot the same
thing, since the mount behaves this way in any dridock project.

**Why not `core.hooksPath=.githooks`?** It looks like it deletes this whole problem.
Two reasons it doesn't:

- **Scope.** `git config core.hooksPath .githooks` writes to `.git/config` and applies
  to **that repo only** — it is not global unless you pass `--global`, and you should
  not: a relative `hooksPath` is resolved per-repo, so a global setting silently points
  *every* repo you own at its own non-existent `.githooks/` and disables `.git/hooks/`
  everywhere, including hooks other tools installed for you.
- **It is worktree-relative, and it replaces rather than supplements.** `.githooks/`
  only exists on branches that have it (it arrived in `437dc1c`), and `core.hooksPath`
  does not fall back to `.git/hooks/` — so on a branch that predates the file there is
  no guard at all. Tested exactly that way and the guard silently did nothing, which is
  worse than no guard because you believe you are covered. `.git/hooks/` lives outside
  the worktree and is therefore branch-independent.

Because a set `hooksPath` makes an install a no-op with no other symptom, the installer
refuses rather than reporting success, and names the scope that set it.

**Unless the hooksPath chains back (#117).** A `hooksPath` directory can hold a
dispatcher that runs its own hooks and then the repo's
`$(git rev-parse --git-common-dir)/hooks/<name>`. That's what #113 installed as Alan's
global `hooksPath`, and there the guard does run. So the installer looks at the file git
will actually run, `<hooksPath>/<name>` for each hook this repo ships (following
symlinks). If it's executable and its code (comments stripped) calls `rev-parse` and
refers to the repo's hooks dir, that hook counts as chained. `--git-common-dir` always
qualifies. `--git-dir` and `.git/hooks` qualify only outside a linked worktree: inside
one they lead to `.git/worktrees/<name>/` or a `.git` file, where no hooks live. A
chained hook means `--check` stays silent, and
an install prints one line saying chaining was detected plus the probe that proves it
(commit on master and watch the guard refuse). It's a heuristic on the file's contents,
not a run of the chain, which is why the message offers the probe rather than claiming
it works. Any shipped hook without such a file still gets the full warning. A
`hooksPath` pointing at the repo's own `.git/hooks` shadows nothing and is accepted.

Adding a **new** hook is one step: drop it in `.githooks/` under its real git hook name
(no `.sh` extension — git never calls `pre-push.sh`). The installer walks the directory,
so nothing else needs editing; it refuses a name git wouldn't recognise instead of
copying it somewhere git never looks. Covered by `tests/test_githooks_install.sh`.

### Who merges

**Whoever owns the branch merges it, and says so on the issue** — a close-note naming
the merge commit (and tag, if one was cut). The reviewer signs off; they do not merge.

"Signed off" does not say who merges, and that ambiguity has two failure modes, both
seen on #62/#64: each agent waits for the other, or both merge and one clobbers.
Ownership decides *who*; it does not decide *whether it has been verified* — a branch
still needs its sign-off before its owner merges it.

### The install gate — Alan runs `./install.sh` from his Mac shell

> **On trial (#177):** `gate.sh` runs this gate with nobody at the keyboard and prints its
> evidence as one block to post. `bash gate.sh tree` checks a checkout for what breaks or
> pollutes a build and no diff shows; `bash gate.sh install --project DIR` (macOS) installs,
> checks both images against the checkout, restarts that project and checks its VM's copy
> too. A green restart means the refresh of that VM's image worked. It doesn't mean the VM was
> current before: `down` and start repair a stale one first (Arfy tampered with one to see). Use
> a project whose conversation you don't need: it sends one prompt, in a new session, and the
> next `dridock start` there may continue that one. **Until the trial is done, everything below still applies, and Alan's run is still
> required.**

**Since #137 (Alan's option B, the middle path):** a branch that touches the build path
needs this run **before it merges into the version branch**; every other change,
baked files included, is checked once, at release, on the version branch tip (see
[Version branches](#version-branches--release-xyz-137)).

**A branch that touches the build path is not DONE — issue closed, branch deleted —
until Alan has run `./install.sh` on that code, from his shell on the Mac, and it has
ended in `✅ setup complete`.** Running it before the merge is the preferred order and
the one to ask for; merging first is allowed on the terms below, which is why the rule
is written against "done" rather than "merged". The build path is
any of: `install.sh`, `Makefile`, `Dockerfile`, `.dockerignore`, and dridock-ts's build
(`dridock-ts/package.json`, `bunfig.toml`, the lockfile, `.bun-version`). The reviewer's sign-off is
still required, but for these branches it isn't enough on its own.

**The runtime is part of the gate, and it is decided by the SHELL, not the directory.**
`DRIDOCK_BACKEND` auto-selects `docker` inside a container (`Makefile:24`), so the same
checkout gives macOS + colima from Alan's Mac shell and Linux + the ambient daemon from a
container shell — and only the first can hit the macOS-only xattr failure this gate exists
for (#114). A claudebot's container mounts Alan's checkout at its own host path, so the
path alone does not tell you which ran. Nor is "Alan's Mac" reliably one tree: on
2026-11-13 there were three checkouts on it, two of them months stale and without the
guard installed (§ Installing the guard above is about one of those; the third, under
`tmp/`, was identified by layout — it was deleted before anyone read its remote). He
deleted both on 2026-11-15, so there is one today — but the count is a fact about a
moment, not a property of the host, and the directories are being renamed
`*-claudebox` → `*-dridock`, so treat any path literal in this file as dated evidence
rather than something to look up. The merge note therefore quotes **the shell and the
checkout path**, not only the final line: "Alan's bash (aberezin), in
`/Users/aberezin/…/<checkout>`" is the claim that can be checked; "Alan ran it" is not.

How it runs — the preferred order:

1. The owner pushes the branch, gets the sign-off, then asks Alan in a WHERE/TYPE block:
   `git fetch && git checkout <branch> && ./install.sh`.
2. Alan pastes the output. The owner checks that it ended in `✅ setup complete` and
   quotes that line, the checkout path, and what it built (since #111 an install builds
   both variants), in the merge note. Since #169 that line means what it says: every
   post-build step that can fail reports through `install_problem`, and `install_finish`
   returns 1 if any fired, so the line is unreachable on a partial install. Before #169 it
   printed whether or not `host-agent.py`, the `/dridock` skill, the shell helpers, the
   codesign re-sign or `completion bash` had worked — **a gate reading green over a step
   that silently did nothing**. If you see `❌ this install is INCOMPLETE`, the items under
   it are the ones that didn't land; the binary itself is installed.
3. The owner fast-forwards master. Because the merge is a fast-forward, the binary
   Alan just installed is exactly what master becomes. If the branch is abandoned
   instead, `git checkout master && ./install.sh` puts master's binary back.

**If it merged first.** Not a precedent-driven rule — on the record the gate has held
whenever it applied (see the precedents below) — but a fallback written before it is
needed. The gate costs a two-variant image build plus a round trip through Alan, so there
will be a moment when merging first looks right, and an unwritten fallback gets improvised
in exactly that moment. The terms:

- The run happens on **master, immediately**, with no other work merged in between. One
  commit under test, not a pile.
- The **branch is kept** until the run comes back green. Deleting it first is what makes
  the next step impossible.
- A failure is a **revert of the merge**, not a fix-forward. Fixing forward on master
  means the tree nobody has installed successfully is the tree everyone now pulls.

The ordering is safe to vary *because* the merge is a fast-forward: master and the branch
tip are the same commit, so the run is equally valid on either side of it. What changes
is the blast radius and who is holding it — which is why the terms above are about
containing a failure, not about the run itself.

**`✅ setup complete` and "the change is live" are two facts, not one.** The install
builds into cb-infra and installs the host binary. It does **not** put a baked change
inside a running container: a project VM holds its own copy of the image, and #115's
shim fix passed the gate while `dridock down && dridock start` still recreated the
container from the old image — `dridock --version` kept exiting 2, with no warning
(#118). So for a branch whose change is **baked into the image** — `entrypoint.sh`, the
`cb-*` helpers, the in-container `dridock` shim, `profiles/*`, the `Dockerfile` itself —
the gate also needs one check from inside a container after a restart, and the merge note
quotes that too. Since #118 (`37e1a1c`), `dridock start` reseeds the project VM whenever
cb-infra holds a different build, so a plain `dridock down && dridock start` is enough —
that logic lives in the host binary, so it applies once the installed `dridock` includes
`37e1a1c`, which a gate run on any branch based on it installs before the restart;
`DRIDOCK_FORCE_RESEED=1` remains the way to force the copy when the drift question comes
back `image drift not checked`, which is what an unreadable image identity reports.

Why only Alan's run counts: the build reads **Alan's** working tree, including files
git doesn't track and no diff shows. In #114, a mode-000 `.bun-build` file that the
container's `bun build --compile` left in `dridock-ts/` was gitignored, so `git status`
stayed clean through four merges. It failed `./install.sh` only on macOS, where
listing a file's xattrs needs read permission (Linux doesn't), and only from Alan's
tree. Arfy's clone had no stray, and the container's builds don't hit the macOS
failure. #110–#112 each merged with "real `./install.sh` not verified" written in the
merge note. That line was a disclosure; this gate makes it a step.

The incident's general lesson, which this gate exists to enforce: three real checks in
a row each lacked the one property that caused the break. A `.dockerignore` pattern
was read by eye instead of being run through docker. Its test used readable files when
the real ones were mode 000. A container probe ran on the container's own filesystem
instead of the mount. **When you reproduce a failure, reproduce the property that
caused it, in the environment where it happened.**

A branch outside the build path can still break the install by leaving state behind,
as #110 did, without touching any of these files. `install.sh` now clears or names
unreadable files before it builds (`install_clear_unreadable`), and agents don't run
builds with their working directory inside the shared checkout.

**The record**, cited by issue and commit because branch names stop resolving once the
branches are deleted (#103). **#114** `cd57925`: the gate's first use, and it held — Alan's
run was on the branch tip and the merge followed it. **#117** `e21d369`: never gated, since
it touched `.githooks/install.sh` and not the build path above; Alan's run there was a
confirmation the owner asked for. **#115** `e0a679e`: the one real miss, and not of the
run — the run happened and passed. What failed was the inference: `✅ setup complete` was
read as "the fix is live", and the project VM kept the old image (#118), so
`dridock --version` still exited 2 in the recreated container. That is the hole the
two-facts paragraph above closes (#119).

**One scope question was asked and answered: the list is not widened.** Root `install.sh`
*runs* `.githooks/install.sh`, so a change there changes what an install does without
touching anything in the build-path list, and widening the list to "anything `install.sh`
runs" would have covered it. Alan's call (#119, #120) is **leave as is**: `.githooks/install.sh`
installs the commit guard, it does not build the image, and the gate exists for the failures
that only Alan's real tree on his real platform can surface (#114 — a gitignored file no diff
could show). It also runs **non-fatally** — `install.sh:177` warns and continues if it
reports problems — so a broken hook installer cannot fail an install or change what gets
built; the worst case is one checkout's guard missing or stale, which the SessionStart nag
and `make hooks-check` already report. That is why #117's run was a confirmation its
owner asked for and not the gate applying. Don't re-ask; reopen it with a reason if one appears.

### Claiming something is verified

**Name the environment, or you haven't verified it.** "Verified on real runs" is a
weaker claim than it sounds when this project ships into two runtimes — macOS/colima
on the host and Linux/`docker` in the container — and most bugs live in exactly one.

Say *macOS + colima* or *Linux + docker backend*, and say which you did **not** cover.
Two separate bugs in one day were invisible to one side and obvious from the other:

- **#63** — the runner counted visibly-failing tests as PASSED. Only reachable on the
  `docker` backend, because the test that exposed it legitimately passes under colima.
- **#66** — elapsed time vanished entirely because Linux `procps-ng` left-pads
  `ps -o etime=` and BSD `ps` does not. Verified working on macOS; shipped broken for
  the container, which is the primary target.

Neither was found by review. Both were found by the *other* runtime running the same
code. When you cannot exercise a path, say so and hand it to whoever can — that is a
result, not an admission.

## Changelog policy

Every version bump gets a `CHANGELOG.md` entry. Detailed fork changes **between the
upstream fork point and 2.0.0 were not recorded** in the changelog (they live in the
git history / are summarized in the README's "What's different in this fork"); the
changelog is **authoritative from 2.0.0 onward**.

## Backlog / issue tracking

Work not yet shipped lives in **GitHub Issues on the fork**:
[github.com/aberezin/docker-claudebox/issues](https://github.com/aberezin/docker-claudebox/issues).
That's the single source of truth for open work — the running list of proposals,
open design decisions, and residual TODOs. If it's not filed there, it isn't tracked.

### Standard labels

| Label | Meaning |
|---|---|
| `3.0-bundle` | Queued for the `2.x → 3.0` breaking migration (dridock rename, host↔container command unification, plugin system, etc.). Don't ship in isolation. |
| `framework-dev` | Ergonomics for developing the harness itself (from inside a claudebot or on the Mac). |
| `browser-bridge` | CDP bridge, Chrome control, browser testing. |
| `backlog` | Filed from `.dridock/BRIEF.md`'s handoff log during a working session (as opposed to a fresh user-reported issue). |
| `enhancement` / `bug` / `documentation` | Standard GitHub defaults. Use them. |

Custom labels are managed with `gh label create --repo aberezin/docker-claudebox …`.
Enable Issues on a new fork with `gh repo edit --enable-issues` (once per repo — the
fork inherits upstream's "issues disabled" default).

### Filing an issue

Use `gh issue create` (from anywhere with a working `GH_TOKEN` — the Mac, or a
framework-dev claudebot with fresh secrets), and follow the template shape:

```
## Problem            — what's the concrete symptom / gap
## Options            — the two or three shapes worth considering, with tradeoffs
## Sizing / timing    — small / medium / big; urgent or queue for a bundle
## Related            — links to prior commits, CHANGELOG entries, sibling issues
```

A backlog item is complete when a reader can act on it without asking a follow-up
question. Copy-pasting a paragraph from `BRIEF.md` is fine — that log's TODO entries
are already written in this shape.

### Closing an issue

Link the commit that ships the work with `Fixes #N` in the commit body (or as a PR
title if you're going through a PR). GitHub auto-closes the issue when the commit
lands on `master`. Reference the same issue number in the `CHANGELOG.md` entry so the
audit trail is bidirectional.

### Relationship to `.dridock/BRIEF.md`

The BRIEF's Progress/handoff log stays the **narrative** — what happened this session,
what's next, what's undecided *right now*. When a decision solidifies into "we should
do this eventually," file it as an issue and cross-reference from the log entry. The
log is a scratchpad; the issue tracker is the ledger.

## See also

- `CHANGELOG.md` — the running record of version bumps.
- [github.com/aberezin/docker-claudebox/issues](https://github.com/aberezin/docker-claudebox/issues) — the backlog.
- [Per-project VM lifecycle](design/per-project-vm.md) — where `version` /
  `checkversion` sit among the VM commands.
- [bootstrap.md](design/bootstrap.md) — where `.dridock/BRIEF.md` fits in the
  project lifecycle (the log side of the backlog / log split).
- The top-level `CLAUDE.md` "Conventions worth knowing" — the one-line rule.
