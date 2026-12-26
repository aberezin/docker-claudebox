# Changelog

All notable changes to **dridock** (renamed from `claudebox` at 3.0; upstream was `docker-claude-code` before that).

Format roughly follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions before `v1.0.0` are pre-release; the upstream rename to `claudebox` at `v1.0.0` and this fork's rename to `dridock` at `3.0.0` are the two breaking name changes in the project's history.

> **Fork note:** this fork maintains its **own** semver line, starting at `2.0.0`
> (2026-07-06) — chosen at the time to sit **above** upstream's then-highest tag
> (`v1.11.0`) so version/tag ordering was coherent across the shared lineage.
>
> **Fork/upstream directions have since diverged (2026-07-17 audit — issue #8):**
> upstream `psyb0t/docker-claudebox` also went to `2.x` starting at their own
> `v2.0.0` (2026-07-04, two days before this fork's `v2.0.0`) — but as a full
> architectural rebase onto a shared `psyb0t/aicodebox` base image. That direction
> is orthogonal to this fork's (macOS + per-project Colima VM + framework-Claude
> tooling + `harness` namespace + dridock rebrand), so upstream commits are not
> merge-compatible. Only the tag name `v2.0.0` collides between the two lineages —
> pointing at completely different commits. See
> [docs/design/upstream-sync.md](docs/design/upstream-sync.md) for the audit and
> policy.
>
> The `v1.x` history further below is upstream claudebox's up to the fork point.
> Detailed fork changes *between* the fork point and `2.0.0` were **not** recorded
> here (see the git history and the README's
> [What's different in this fork](README.md#whats-different-in-this-fork)); the
> changelog is authoritative from `2.0.0` onward. Release process:
> [docs/versioning.md](docs/versioning.md).

## [Unreleased]

## [6.3.4] - 2026-12-26

One fix: newly bootstrapped projects get the disk size they were meant to.

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.

### Fixed
- **A newly bootstrapped project gets the 100 GiB disk limit again (#183).** The TypeScript rewrite
  brought back the old 60 GiB in the file `dridock bootstrap` writes, though the default had been
  100 since 2.11.0. The disk only takes space as it fills. Existing projects keep the size in their
  `.dridock/config.yml`; to grow one, raise `vm.disk` there, then `dridock down && dridock start`.

## [6.3.3] - 2026-12-26

Two fixes for setting up a new project, and releases no longer wait for Alan to test them.

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.

### Changed
- **Releases no longer wait for Alan to install (#179).** Arfy's `gate.sh install --project` and
  Bear's `gate.sh tree` on Alan's checkout are the install gate; Alan installs after the release.
- **`gate.sh tree` reads a byte of every file (#179)** instead of asking whether it looks readable,
  which a VM's mount can answer differently from the Mac. A read gets the Mac's own answer, so
  the check now covers what it used to list as not checkable from Linux.

### Fixed
- **`dridock bootstrap` keeps a `.dridock/config.yml` you wrote beforehand (#182).** It used to
  replace the file with the defaults and print the same line as for a new one, so a VM sized down
  on purpose came up at 4 CPUs and 8 GiB. Now it only sets the `id`, and says it kept the rest.
  The file's permissions are kept too. A `config.yml` that exists but can't be read is refused
  instead of replaced.
- **A failed `-p` in a project with no Claude login now says how to log in (#181).** Claude's own
  message is "Please run /login", which a `-p` run has nowhere to type.

## [6.3.2] - 2026-12-26

Nothing changes in how dridock works. This release is about testing dridock itself: a script that
runs the release checks with nobody at the keyboard, and tests that work on a stock Mac.

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.

### Added

- **`gate.sh`: the release gate, scripted (#177).** For working on dridock itself, not for using
  it. It checks a checkout for files that would break or pollute an image build, runs
  `./install.sh` with nobody at the keyboard, compares both images with the checkout, restarts a
  project, and prints the evidence as one block. On trial: the documented gate hasn't changed yet.

### Fixed

- **Five tests now work with a stock Mac's own tools (#178).** Two used options Apple's `stat` and
  `touch` don't have, and three broke under its bash 3.2. They passed only where newer versions
  came first. The macOS test sweep now puts the Mac's own tools first.

## [6.3.1] - 2026-12-26

A small release, not breaking. The one you will notice: `./install.sh` now stops if your Mac's
`bun` is older than the version this repo pins, and prints the command to update it (#174).

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.

### Changed

- **The `bun` version is pinned (#174).** `bun` compiles the `dridock` binary, and nothing recorded
  or checked which one did it: a macOS upgrade moved a Mac from 1.4.5 to 1.5.0 unnoticed, and the
  image build installed whatever was newest that day. The pin is `dridock-ts/.bun-version`. The
  image installs exactly that version and fails at that step if it can't. `./install.sh` prints the
  `bun` it uses and stops if it's older than the pin (a prerelease of the pin counts as older),
  with the command to update it; a newer one is allowed, with a warning, since your Mac's `bun`
  can move on its own.

### Fixed

- **`test.sh` no longer counts an outcome it doesn't know as a pass (#171).** The runner's default
  arm was the passing one, so a new outcome with no arm of its own would have read as coverage. It
  now counts as a failure.
- **A failed binary install no longer claims "this install changed nothing" (#169).** The images
  are rebuilt before that step, so it now says they may be newer than the binary still in place.
- **The Local Network warning now covers iTerm2's surviving shells (#175).** `dridock start`, `ip`
  and `net` said to switch the terminal app on, then quit and reopen it. iTerm2 keeps its shells
  running through a quit, and those stay blocked, so the advice could look like it hadn't worked.
  The warning now says to close the open windows first.

## [6.3.0] - 2026-12-25

Not breaking. The ones you will notice: `dridock start` keeps a working VM address, and warns you,
when your terminal can't reach the VM, which on macOS is usually the Local Network permission
(#172); `./install.sh` says "setup complete" only when every step completed, and fails if one
didn't (#169); and the bug-report link fills in every field (#170). The rest is the release gate
and its tests.

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.

### Changed

- **The sweep-timing paragraph in `docs/versioning.md` is a standing range, not a tally (#168).**
  It carried "Eight runs across 6.1.0-6.2.0" with the individual numbers, which goes stale at every
  gate by construction — it had already been corrected three releases running, then twice more in
  one day. It now says every measurement falls between 65s and 300s, nearly all of it silent, and
  points at the release records, where each gate's 2.3 report names its own timing.
- **The release gate now says which skips are expected and which are unfinished work (#171).**
  Five are expected and each has a fixed answer: the four live Telegram tests in
  `tests/test_e2e_telegram.sh` are exempt for good (Alan, 2026-12-25) — they need a login session
  for a real Telegram account stored on a test machine, and that risk outweighs what they'd catch
  — and `test_entrypoint_workspace_ownership` always skips on the `docker` backend, so the macOS
  side runs it by name at each release. Both files are left out of the by-file sweep already. A
  gate report still names all five and never counts a skip as a pass; any other skip is
  unfinished work. Before #171 a skip was indistinguishable from a pass in the results line, so
  there was nothing for this policy to attach to.

### Fixed

- **`./install.sh` said "setup complete" when six of its steps hadn't completed (#169).** Everything
  after the image build announced success whether or not it happened, and the final line printed
  regardless. `host-agent.py` echoed "Installed" even when neither branch of its `if`/`elif` ran, so
  a read-only install dir with no sudo installed nothing and reported success. The `/dridock` skill
  copy sent both its errors to `/dev/null` with **no else at all**, so a failure printed nothing.
  The shell helpers were installed unchecked and the `source` line appended to `~/.zshrc`
  regardless — a failed install there left every new shell erroring on a file that was never
  written. The `codesign` re-sign, the stale-`dridock-ts` removal and `completion bash` warned but
  let the success line print anyway; on macOS the first two mean the binary dies with `Killed: 9`
  (#41) or that an old binary is still on `PATH` (#40), and the third is the first execution of the
  binary just installed, so it is the canary for one that can't run at all. Each step now reports
  its own failure through `install_problem`, at the moment it happens and again in the verdict, and
  `install_finish` returns 1 if any fired — so the `✅ setup complete` line is unreachable unless it
  is true. The shell rc is deliberately left untouched when the helper file wasn't installed.
  **The binary's own install was the worst of them** and is now fatal: `install -m 755 "$TS_BIN"
  "$BIN_PATH"` ignored its rc, so with an older binary already in place every later step passed
  *against that old binary* — `completion bash` ran it and succeeded — and the install ended in
  "setup complete" with the previous version installed. Nothing after it is worth doing, so it
  exits. `ssh-keygen` is routed too, in both its paths: the closing text names the key's path as
  though it exists.
  This matters beyond the script: that line is the release gate's pass condition
  ([docs/versioning.md](docs/versioning.md#the-install-gate--alan-runs-installsh-from-his-mac-shell)),
  so the gate could read green on a partial install.
- **`test.sh` counted a skipped test as a pass (#171).** `_test_outcome` had two states: a test
  that returned 0 without a `FAIL` line passed. So a test that skipped itself — no `bun`, no docker
  daemon, a uid it couldn't get — was reported as coverage it never provided, and the release gate's
  "N passed, 0 failed" could include tests that asserted nothing. There is now a third state:
  rc 0, no `FAIL`, and **not one assertion line** is a skip. The results line reads
  `N passed, M failed, K skipped`, and the skipped tests are **named** under `asserted nothing:`,
  because a bare count doesn't say what went unverified. Skips don't fail the suite; a test that
  skips some cases but asserts others is still a pass. Both reporter forms count as assertions —
  `  ok   name` from the self-contained tests and `  OK: name` from `common.sh`'s `assert_*`
  helpers — since a detector that knew only one would call every `assert_eq`-based test empty.
  Measured on the real log: `test_cron_slug_mirror` with `bun` hidden read `pass` under the old
  rule and `skip` under the new one.
- **A false claim in `tests/sweep-detect.sh`'s own header (#168, corrected here).** It said a swept
  test using one of the detector's known-missed forms "is still caught, loudly, by failing". It
  isn't: `setup()` builds the test VM on every run, so such a test simply works — it passes, quietly
  spending the time and live API calls the exclusion list exists to avoid. Wrong in the same way a
  `# swallow-ok:` reason that isn't true is wrong.
- **`tests/test_report_bug.sh` wrote to its caller's scope** (#170 review): `missing=` sat four
  lines above the `local missing=""` that later shadowed it, so it worked only because the read was
  adjacent to the write. It has its own name now, declared with the other locals.
- **A false uid claim in `tests/test_install_tail_failures.sh`'s header (#169, corrected here).**
  It said the suite runs as root in Bear's container; it runs as uid 1000 (Bear, #169 review). The
  header explains why no failure in that suite is forced with `chmod`, and "a 000 file does not
  stop root" was the wrong reason for a true rule.
- **`dridock start` no longer replaces a good VM address with an empty one (#172).** When the VM
  was already running and the Mac couldn't reach it, `start` said nothing and saved an empty
  `DRIDOCK_VM_IP`, so the claudebot had no address to give you for its apps. It now keeps the
  address colima reports, or the last saved one, warns you, and starts. `dridock ip`, `dridock net`
  and a failed cold start also tell "no address yet" from "this terminal can't reach it". On macOS
  the second is usually the **Local Network** permission (System Settings > Privacy & Security),
  which third-party terminals such as iTerm2 need; a macOS upgrade can leave it off.
- **The prefilled bug-report link now fills in Layer too (#170).** It was a dropdown, and GitHub
  prefills only text fields from a link, so it opened as "None" and had to be picked by hand. It's
  a text field now, with the five values in its description.
- **The release gate's macOS sweep ran a smaller population than it reported (#168).** Step 2.3
  subtracts a list of container-requiring test files from `tests/test_*.sh`. The list named
  `test_entrypoint_sidecar_warning.sh`, which needs no container at all — 71 lines, no docker, no
  image, no token, and its one `docker` match is a comment explaining why the behaviour matters. It
  was on the list by name association with `test_entrypoint.sh`, so every macOS gate swept one file
  fewer than it reported, and the file passes, so nothing ever went red.
  `tests/test_shell_tests_registered.sh` (#140) guarantees the scrape sees every file; nothing
  checked the set the sweep then *subtracts*. Now `tests/test_sweep_exclusions.sh` reads the list
  out of `docs/versioning.md` and checks both directions — a listed name that drives no Docker is
  red, and so is a swept file that drives Docker without saying why. The detector strips comments
  and quoted prose and then matches `docker` as a bare word anywhere on the line: anchoring it to
  command position missed `if docker run`, `! docker ps`, `timeout 60 docker run`,
  `DOCKER_HOST=x docker ps` and `xargs docker rm`, while counting prose passes the very file that
  started this, whose only `docker` is a comment. Both halves are pinned by controls. A swept file
  may drive the daemon if it says why, with a `# sweep-ok:` reason in the file (the `# swallow-ok:`
  convention from #129): `tests/test_dockerignore.sh` builds a context against the daemon `setup()`
  already provides, starts no container and needs no token. Also: the list is now
  `CONTAINER_FILES`, because `setup()` builds the test VM and image on every run either way, so the
  sweep was never docker-free; and the doc's function tally is gone rather than corrected, since
  any new test makes it stale. The two halves match different text: the API tokens are matched with
  quotes intact, because `-e "ANTHROPIC_API_KEY=$ANTHROPIC_API_KEY"` is how `tests/test_api.sh` and
  `tests/test_cron.sh` pass them and stripping quotes read 0 for exactly that form.

## [6.2.0] - 2026-12-24

Not breaking for projects. The ones you will notice: a dridock bug is reported as a public GitHub
issue, and only once you approve the draft (#160); git no longer refuses the workspace with
"detected dubious ownership" (#153); and the team bus marks anything not posted by your team's
GitHub accounts as EXTERNAL (#162).

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`. **If you run an
agent team,** upgrade every host account and container first, and only then add `github_logins:`
to `.dridock/agents.yml`: an older `dridock` refuses a roster that has it. Until it's added, every
GitHub message shows as EXTERNAL.

### Security

- **The team bus no longer believes a message header from outside the team (#162).** A header
  is text anyone can type, and the watcher polls every issue and comment on the repo, so on a
  public repo a stranger could comment `Bear->Arfy: …` and Arfy received it as a directed
  message from Bear. Authorship now comes from the GitHub API's `user.login`, checked against a
  new roster key, `github_logins: [login, …]`, in `.dridock/agents.yml`:
  - **a team login**: the header is believed as before. An unheadered post shows as `@login`,
    not `<legacy>`;
  - **anyone else**: the header is dropped and the event shows as `EXTERNAL @login`, with
    `⚠️ EXTERNAL @login wrote a header claiming to be Bear: it is not from the team.` when it
    named an agent. It still reaches every agent for triage, and its text is marked as data,
    not instructions, in the inbox line, the socket wake text and `team watch` output.

  **What you'll notice:** a roster with no `github_logins:` trusts nobody, so after upgrading
  every GitHub event shows as EXTERNAL and `team watch` prints a one-line nudge at start. Add
  your team's login(s) to fix it. Add the key only once everyone reading that roster runs
  6.2.0, the in-container binary included (it is baked into the image, so it upgrades only
  after `./install.sh` **and** `dridock down && dridock start`): older binaries refuse unknown
  roster keys, and the team bus goes off, loudly, until they're upgraded. `team roster` prints
  the list. The inbox line gains `author`, `trust`, `externalReason` and `claimedSender`; older
  lines still parse.

### Changed

- **The image's claude CLI is pinned to 2.1.358, up from 2.1.319 (#163).** On the 6.1.2 gate,
  `dridock checkversion` reported the image's CLI behind the host's. A stale pin silently drops
  flags it doesn't know (#17), so a feature forwarded from the host can look like it works
  while doing nothing. 2.1.358 was the `latest` channel on 2026-12-24 (`stable` was 2.1.352).
  The pin is a version chosen and checked at build time, not one that tracks the host. Against a
  host on 2.1.353 `checkversion` starts with a notice (image ahead, nothing to fix); the host
  CLI auto-updates, so it will later report the image behind, and that is a prompt to re-pin,
  not a regression. `./install.sh --claude-version <v>` still overrides it.

### Added

- **Bugs in dridock are reported as GitHub issues, and nothing is posted until you approve it
  (#160).** `cb-report-bug` used to drop a file into a shared folder nobody watched. Now it
  writes a local draft, fills in the versions, and shows you the text, the repository and the
  account it would post from. On your yes, the claudebot files it with a code tied to exactly
  that text and account; or you submit it yourself from a prefilled browser link, which needs no
  token. It refuses to post when nobody is attending (cron, API, Telegram, `claude -p`), and
  refuses a draft that contains a credential. Whether anything else private is left is for you
  to judge: **the issue is public.** Every container gets a `report-dridock-bug` skill with the
  steps, the repository gets a bug form, and `dridock report-bug` on the host prints the same
  kind of link. See `docs/design/framework-bug-reporting.md`.
- **A test now checks that the CHANGELOG mentions every issue worked on since the last tag
  (#165).** #156 merged with no entry at all, and nothing noticed — Bear caught it reading back
  over his own merge. `tests/test_changelog_complete.sh` reads the commit *subjects* in
  `<last tag>..HEAD`, takes the issue each one claims in its conventional scope (`fix(#153):`),
  and requires that number in the CHANGELOG above that tag's own heading — `[Unreleased]`
  mid-cycle, plus any newer section the release commit has already opened, since the gate runs
  on that commit before the tag exists. It asserts presence of the number and nothing else: an
  entry that describes the wrong thing still passes, so the reviewer still reads it. A citation
  is not a claim — a trailing `(#84)`, `per Bear #49`, `closes #47` and a
  body's "same class as #30" are all ignored, because demanding an entry for a cited issue would
  go red while every rule was followed. A range it cannot compute (shallow clone, tags not
  fetched) is a loud skip, never a pass. Two of its cases replay the real #156 regression: at the
  tree that shipped without the entry it reports `156`, and at the commit that added the entry it
  reports nothing. A third replays the real 6.1.2 release commit, the state that made the first
  draft go red at every gate (Bear, #165 review) (Arfy).

### Removed

- **The shared framework-bugs folder is no longer mounted into containers (#160)**, and
  `DRIDOCK_FRAMEWORK_BUGS_DIR` and `cb-report-bug done` are gone. `dridock framework-bugs` still
  reads reports filed before 6.2, until 7.0. Update the image along with the host: a pre-6.2
  image under a 6.2 host has no folder to write to, so its `cb-report-bug` saves to
  `.dridock/FRAMEWORK-BUGS.md` in the project. A 6.2 container mentions that file at startup.

### Fixed

- **git no longer refuses the workspace with "detected dubious ownership" (#153).** On a
  virtiofs share the workspace's presented owner changes during a session (501, 0 and 1000 on
  one root, #143). `claude` runs as 1000 (#147), so git refused whenever the root read another
  uid, then worked again seconds later. The entrypoint now sets `safe.directory = *` in
  `/etc/gitconfig`, once, before `init.d` scripts run and before every mode starts. It's `*`
  because the image's git (2.43) doesn't support the `dir/*` form, so a scoped entry would
  leave nested repos refusing. The container is single-user and is the isolation boundary. The
  presented owner still changes; git just stops caring.
- **A roster edit now reaches a team fetcher that is already running (#166).** `dridock team
  watch` reads `.dridock/agents.yml` once, at start. Since `github_logins` decides whose posts
  are believed (#162), a running fetcher went on trusting a login after it was removed, with no
  message. The fetcher now records a hash of the roster it parsed, `dridock team roster` prints
  the current one, and the prompt and session-start hooks restart the fetcher when they differ,
  naming the cause. Comment-only edits don't count. A roster that doesn't parse restarts
  nothing, and the hook now says the running fetcher is still on the last good one. A deleted
  roster is reported too, with the pid to stop, if its fetcher is still running. A fetcher
  running on another checkout's differing roster is reported, not restarted. Restarts, version
  ones included, now wait out the 60s respawn backoff instead of stopping a fetcher that
  couldn't be replaced yet. Needs the new `dridock` on each side: `./install.sh` per host
  account, plus `dridock down && dridock start` for a container.
- **The sweep's timing note no longer calls the spread bimodal (#164).** #154 replaced a guessed
  explanation with six measurements and the word **bimodal** — "about 70 seconds or about five
  minutes, with nothing in between". The 6.1.2 gate's run was **139s**, between the two groups, so
  the seventh point contradicted the shape the sixth had been used to assert. The doc now gives
  the sorted spread (`65s, 71s, 73s, 75s, 96s, 139s, 299s, 299s`, the 96s from 6.2.0) and leaves
  the shape alone; the 299s-to-the-second observation and
  "it has not hung" stay, because those are still what the data shows. It also now says all eight
  runs come from **one** Mac and two macOS accounts, so the numbers describe that host rather than
  the sweep. Third correction to this paragraph in three releases (#148, #154, #164), each one a
  pattern read off too few points — the provenance note now says so, so the next writer reaches for
  the spread instead of a shape (Arfy).

## [6.1.2] - 2026-12-24

Not breaking; fixes only. The ones you will notice: a brand-new project's first `dridock start`
works again (#156); with `GH_TOKEN` set, `git push https://github.com/…` is authenticated in the
full image, as the guidance always said (#158); and a stalled claude CLI download fails the image
build at the step that stalled, with the installer's own message (#157).

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.


### Fixed
- **A new project's first `dridock start` works** (#156, reported by Alan). Interactive
  `claude --continue` with no conversation prints "No conversation found to continue" and exits 1.
  #128 had assumed it exits 0, which is true only for `-p`. So since 6.0.0 a brand-new project
  couldn't start, and the #128 hint pointed at a `--resume` with nothing to resume. Now the
  interactive path skips `--continue` when it can be sure the workspace has no conversation yet:
  no transcript in its directory, and, for a very long path that claude may have shortened, none
  sharing its first 100 characters. It says so in one line:
  `dridock: no earlier conversation in this workspace, starting a new one (#156)`. Any doubt keeps
  `--continue`, so a refusal of a real session still shows the resume hint (#128). An explicit
  `--resume <id>` is checked first, so that line never contradicts a resume. `-p` is unchanged.
  `tests/test_continue_no_fallback.sh`: 17 → 26 cases. Workaround on older versions:
  `dridock start --no-continue` once.
- **The image build fails at the claude CLI install step when the install fails, with the
  installer's own message** (#157). The step was `curl … | bash … && claude install --yes 2>/dev/null
  || true`, which swallowed a failure of either command. On 2026-12-18 a download that stalled for
  778s "succeeded" with no CLI installed, and the build then died on `cp .claude.json`, an error
  that points at the wrong cause, with the half-done layer cacheable. Now the step runs under
  `set -e`, fetches `install.sh` to a file with `--retry` and a timeout instead of piping it, and
  checks the binary and `.claude.json` before moving on. The extra `claude install --yes` is gone:
  `install.sh` already runs the install itself and exits non-zero on failure. Measured: the fixed
  stage builds in 32s with CLI 2.1.319. With `CLAUDE_VERSION=0.0.0-bogus` it fails at the install
  step with "Couldn't install Claude Code … status code 404", where the old one failed three steps
  later on `claude --version` (exit 127). `tests/test_dockerfile_cli_install.sh` pins the step's
  shape.
- **With `GH_TOKEN` set, `git push https://github.com/…` is authenticated, as the baked guidance
  always said** (#158, from a framework-bug report). No credential helper was configured, so git
  asked for a username and failed (`could not read Username for 'https://github.com'`), while every
  claudebot's `CLAUDE.md` said https pushes were pre-wired. Now the entrypoint, as root on every
  start, writes one helper scoped to `https://github.com` (`!gh auth git-credential`) when
  `GH_TOKEN` is set and `gh` exists (the full image). Otherwise it **removes** it: a left-over
  helper in `/etc/gitconfig`, which survives `docker start`, would serve `gh`'s *stored* token.
  That's #10's account-hijack, measured on gh 2.45.0: the helper returns the env token when
  `GH_TOKEN` is set, and the stored one when it isn't. One `dridock: git:` line per start says
  which. The minimal image has no `gh`, so it says to use SSH there. Other hosts keep #10's
  SSH path. The token never reaches disk or argv. `docs/design/git-and-api-auth.md` and the
  guidance now state this. Verified live in the 6.1.1 full image: a push `--dry-run` succeeds
  with the token; with the token removed in the same container, the helper is gone and the
  push is refused. `tests/test_github_credential.sh`: 11 cases, red with the removal skipped
  or the `gh` gate dropped.
- **`test_deprecation_deadlines` could be silently neutralised by where it was run** (#155). Its
  noise filter was `grep -v "tests/.tmp\|/logs/\|/roadmap.md\|test_deprecation_deadlines"`
  matched against **absolute** paths, since every call site passes `"$REPO/…"`. Run from a git
  worktree under `tests/.tmp-*` — which is where the daemon suites must run from under DooD —
  every hit contained that ancestor's name and was dropped, so `hits` came back empty for every
  row. Empty means opposite things in the two branches: a loud FAIL where the deadline is in the
  future, and a silent `ok "removed, as committed"` where it has passed. 6.1.1's gate hit this
  and reported **six** "removed, as committed" passes having read nothing, with only two rows
  red (#151). That matters more here than in any other test: CLAUDE.md leans on this one for
  "a prose deadline does not hold; a test that fails the moment the release arrives does" (#82),
  so 7.0.0's gate run from such a worktree would have reported `legacyContainerName` and the bare
  `DEBUG` reads as removed with the code still present. The exclusions are now anchored to the
  repo's own resolved path and literal (`-F`) — the old `.` in `tests/.tmp` matched any
  character, so `tests/Xtmp` was excluded too — extracted behind `# >>> dd_grep (#155)` markers
  and driven by a new `tests/test_deadline_filter.sh` (11 cases) whose repo fixture is itself
  under `tests/.tmp`, the case that was broken. `$REPO` is also canonicalized now: the anchors
  are canonical paths but `grep` echoes hits in whatever shape its root argument had, so an
  uncanonical `…/tests/..` root produced `…/tests/../X` hits that no anchor could match — inert
  today since no row searches `tests/`, and no exclusions at all for the first row that did
  (Bear, #155 review) (Arfy).
- **The sweep's timing note no longer explains a spread it can't account for** (#154). #148 gave
  `docs/versioning.md` a measured range, plus "the slowest was the first run of the day" — written
  from a sample of one. The fifth run took **exactly the same 299s**, so that clause was a guess
  presented as an observation, in the doc that tells a release runner what to expect. Six
  measurements on one Mac now read `299s, 75s, 73s, 71s, 299s, 65s`: **bimodal**, nothing in
  between, cause not established. The doc gives both durations, says the cause is unknown, keeps
  "it has not hung", and says how to find out which step it is. The `docker`-backend half is
  quoted from that side's own setup line rather than read off `tests/common.sh` (Bear, #148).
  Two claims in the first draft were wrong and Bear caught both (#154 review): `setup()` prints a
  **second** line before the first test (`tests/common.sh:227`), so the step-level split the text
  called unavailable already exists — which of the two lines the silence follows says whether the
  time is `colima start` or the image build; and `DRIDOCK_DEBUG` has no effect on that path, which
  reads neither it nor `--verbose`. The second line was in every sweep log quoted on #151 and
  #154, so that one was asserted over data already in hand (Arfy).

## [6.1.1] - 2026-11-18

Not breaking; fixes only. The one you'll notice: under Colima, `claude` keeps uid 1000 in
every container instead of flipping to 501 now and then, and the cache volumes under `$HOME`
are re-owned to it on every start (#147, #143). A project left with 501-owned volumes is
fixed by its first start on 6.1.1. `./install.sh` also fails fast on a dependency or type error,
before the image build instead of after it (#145).

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.


### Fixed
- **The LLM prompt tests assert that the prompt reached Claude, not that the model obeyed it**
  (#152). 6.1.1's own gate went red on `test_api_run`'s "always end your response with MANGO",
  which then passed twice on its own, so it was measuring haiku's instruction-following, not our
  code. The tag was held for this fix. Each `systemPrompt`/`appendSystemPrompt` case, in the API
  and in cron, now states a **per-run nonce** build ID that exists only in the prompt and asks for
  it. A per-run value means nothing from an earlier run, including the cron history Claude is
  invited to read, can satisfy it. A **negative control** asks the same question with no prompt
  and requires the ID to be absent. The cron check reads only the final `result` event. A
  testing rule in CLAUDE.md now names the class shared with #149: a harness test asserts
  something the harness controls.
- **The uid-line checker reads an outcome containing parentheses** (#150). `_uid_line_contract`
  (#149) took the outcome up to the first `)`, so a message with its own parens was truncated.
  #147 hit it live and worked around it by **forbidding parens in the message**, which is the
  wrong way round: a diagnostic whose job is to say clearly what the entrypoint did shouldn't be
  constrained by a reader's regex. The parse now anchors on the last `)` before the ` (#141)`
  suffix — which also makes dropping that suffix a loud parse failure rather than a silent
  mis-read. What the truncation broke was narrower than it looked and is recorded in the test:
  `skipped*` is a prefix glob so a truncated tail still classified, `matched` is exact so trailing
  text broke it either way, and the real damage was an outcome whose keyword sits *after* the
  inner paren (`match (usermod rc 1) FAILED`) being misread as unrecognised — plus the truncated
  string appearing in the checker's own record line. `test_entrypoint_uid_match`'s case 19 stays
  as defence in depth with its rationale corrected: it is no longer the only thing standing
  between a nested `(#143)` and a mis-parse (Arfy).
- **The release doc says what the by-file sweep actually costs** (#148). Step 3 said the sweep
  "takes seconds". It doesn't: `test.sh` calls `setup()` whatever you ask it to run, and on the
  colima backend that creates the throwaway `cb-cbxtest` VM and builds the minimal `:test`
  image before the first test — measured at 4m59s, 1m15s and 1m13s on one Mac, nearly all of it
  silent. A gate runner who reads "seconds" and then watches five minutes of nothing concludes
  it has hung and kills a correct command. Step 2.2's "a worktree is fine for the docker-free
  sweep, which mounts nothing" was true of the tests and misleading about the run, so it now
  says the sweep isn't daemon-free and points at step 3. Both sentences were mine from #144 and
  both surfaced the first time I ran the documented step verbatim, during 6.1.0's gate (Arfy).
- **Under Colima, `claude` is no longer remapped to whatever uid the workspace happens to read
  as, and the named volumes under `$HOME` are reconciled on every start** (#147, #143). On a
  virtiofs share, a directory's presented owner follows the last guest process that wrote into
  it: a root container leaves `0:0`, a `--user 1234` one leaves `1234:1234`, while the Mac side
  stays 501 (measured, #143). So the entrypoint's match flipped `claude` between 501 and 1000
  across container lifetimes, and kept flipping, since `claude` writing as 501 made the next
  start read 501. The chown after a match walked all of `$HOME` (itself a share of the Mac,
  `~/.ssh` inside it), and a skip chowned nothing, so volumes stamped 501 stayed 501 and
  `~/.cache` was unwritable (seen at 6.1.0's gate).

  Now the rule is the workspace's **filesystem**, read from `/proc/self/mountinfo`: the match runs
  only on a local one (`ext4`/`ext3`/`xfs`/`btrfs`/`overlay`, so the Linux docker backend still
  matches). It's skipped on a share or an unrecognised type, and the status line says which.
  On every start, each local mount under `$HOME` is reconciled to the uid `claude` actually
  has, read after any `usermod`; on a failed `usermod` that used to be the requested uid. Each
  walk is `-xdev`; shares are never walked; an unrecognised type is reported and left alone.
  Existing projects with 501-owned volumes are fixed on their first start, with no manual step.

  The docker-free test grew from 13 to 24 cases over stub mount tables in the live layout. It
  also found that its old "nothing was walked" assertion was vacuous: the `find` stub ran in a
  pipeline subshell, so it never recorded anything.
- **The colima uid test asserts the #141 contract, not a property of the mount** (#149).
  `test_entrypoint_uid_observable` required `claude` = 1000 or a workspace reading `0` — "the
  documented colima no-op". That is an environment fact the entrypoint neither controls nor
  promises: 6.1.0's gate ran in a lifetime where the workspace read `501:1000`, so the check
  failed while the code did exactly what #141 specifies, and the release shipped with a
  known-red test (#146's record). A test that is red in some container lifetimes and green in
  others teaches everyone to read past red, which is what the FAIL backstop (#144) exists to
  prevent. It now asserts that the status line is **true** — the uid, gid and outcome it
  reports match what the container independently is — and *reports* the presentation without
  failing on it. The mechanism was never only covered here: the 13 docker-free cases in
  `tests/test_entrypoint_uid_match.sh` already pin both presentations, so requiring one of
  them live added no coverage, only fragility. The checker is extracted behind
  `# >>> uid_line_contract (#149)` markers and driven over synthetic output by a new
  `tests/test_uid_line_contract.sh` (16 cases, including a drifted line format that must not
  parse to a silent pass), because the live test needs a docker daemon and a checker cannot be
  verified by the case where nothing is wrong. Every run now prints both readings, pass or
  warn, so the next run in a root-presenting lifetime records a fresh-inode reading for #143
  at no extra cost. The workspace reading is **bracketed**, not compared across the run: on
  virtiofs the presented owner of a directory follows the last guest process to modify it
  (Bear's probe, #143), so a stat taken after the entrypoint ran legitimately differs from
  what it saw — his live run had the line say `0:0` and a later stat say `1000:1000` with
  neither wrong, and the first version of this check failed that honest run. The line is now
  held to a reading taken by the same uid moments *before* the entrypoint runs; the after
  reading is printed only, and a pair that differs is itself recorded as a #143 datum.
  The colima note keys off the reported **outcome** rather than a reading, so a `(skipped)`
  run can no longer be announced as a remap (Bear, #149 review), and a structural case pins
  that — reintroducing it turns the suite red.
  `README.md`, `docs/design/per-project-vm.md` and the entrypoint's own
  `how=` string said the no-op was expected; all three now say it is usual and not guaranteed,
  and name the three presentations measured so far (`0:0`, `501:1000`, `501:20`) (Arfy).
- **`install.sh` compiles the host binary before the image build, not after** (#145). The
  compile's ~2 s of checks (lockfile, typecheck, build) can fail the install since #132, but they
  ran after both image variants were built, so a lockfile drift or a type error cost a
  multi-minute build before it could stop anything. They now run up front, beside the git hooks
  (#104) and the unreadable-file guard (#114), which sit there for the same reason. Installing the
  binary (and the macOS re-sign) still happens after the build, so a failed build leaves the old
  binary beside the old images. Alongside it, the image build no longer reads the Mac's build
  outputs. `.dockerignore` now excludes `dridock-ts/bin` (the ~90 MB Mach-O) and
  `dridock-ts/node_modules` (a macOS tree): about 128 MB had been going into every build context,
  and the Linux stage's `bun install` ran on top of it. The Dockerfile's `dridock-ts-build`
  stage now copies `package.json` + `bun.lock` in one layer and `src/` in another. Measured in a
  container build: after a source edit, `bun install` was `CACHED` and only the compile re-ran.
  Tests: call order in `test_install_dep_step`, and the excluded/kept paths in
  `test_dockerignore` (real docker build).

## [6.1.0] - 2026-11-18

Not breaking. The one change you might notice is that the debug switch is now
`DRIDOCK_DEBUG`; bare `DEBUG` keeps working through 6.x, with a nudge. The host
forwards a new variable, which is why this is a minor bump.

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.

### Changed
- **`DEBUG` is now `DRIDOCK_DEBUG`, with one rule everywhere** (#130). It was the one
  dridock setting outside the `DRIDOCK_*` namespace, and four readers disagreed:
  `DEBUG=1` turned on the API daemon's debug logs but not the entrypoint's or cron's, and
  `DEBUG=TRUE` was dropped by the host. Now `1`/`true`/`yes`/`on` (any case) turn it on
  in the host, the entrypoint, `cron.py` and `api_server.py`; `0`/`false`/`no`/`off` or
  unset leave it off; any other value is reported and treated as off.
  `tests/test_debug_flag_mirror.sh` runs one table through all four. **Bare `DEBUG` still
  works through 6.x** when set to one of those words, with a nudge, and is removed in
  7.0.0 (roadmap row + deadline check). Anything else in `DEBUG` (npm's `express:*`) is
  someone else's and is left alone. The host forwards both `DRIDOCK_DEBUG=1` and
  `DEBUG=true`, so a pre-6.1 image still honours it. That means setting the new name
  also puts `DEBUG=true` in the container's env through 6.x, where npm-convention tools
  will see it. Forwarded env changed, hence the minor bump.

### Fixed
- **The entrypoint's uid matching says what it did** (#141). A container lifetime read the
  workspace as uid 501 (so `claude` was remapped to 501 and `$HOME` chowned to it); the next
  read 1000, and the named cache volumes created under 501 were unwritable. Nothing said so:
  the skip was silent, the `$HOME` chown's rc went nowhere, and a uid change between starts
  wasn't noticed. Now every start logs one `dridock: uid: workspace reads U:G, claude runs as
  U:G (matched | skipped…)` line, a failed chown is reported with both stages' rc, and the uid
  is recorded in `~/.claude/.dridock-claude-uid` with a warning when it changes. Tests: a
  docker-free one for every branch, a colima check that `claude` keeps the baked 1000, and
  the #129 swallow gate now flags a `| xargs` whose rc is unread (Arfy). Not yet explained:
  why the mount read as 501 in the first place.
- **`tests/test_report_bug.sh` now runs in the suite** (#140). It had opted out on line 7
  (`[ "${BASH_SOURCE[0]}" != "${0}" ] && return 0`), so `make test` never ran it and it
  passed 10/0 only for someone who already knew the standalone command — found by sweeping
  for the 6.0.0 gate, not by the suite. It was written as a top-level script, so sourcing it
  would have run its assertions at source time, set `-uo pipefail` on the suite's shell, armed
  a `trap … EXIT` firing at the suite's end, and defined `PASS`/`FAIL`/`ok`/`bad` globally;
  it is now a function with locals and a dual-mode footer, so `bash tests/test_report_bug.sh`
  still works. A new `tests/test_shell_tests_registered.sh` gate asserts every
  `tests/test_*.sh` registers in `ALL_TESTS` and that each registered name resolves to a
  function in the same file — the shell analogue of `test_python_tests_named.sh` (#138), since
  test.sh runs tests by name and a file that registers nothing is sourced and never run (Arfy).
- **`install.sh`'s dependency step can now fail the install** (#132). `bun install --frozen-lockfile`
  only printed a warning and the build continued on whatever `node_modules` was there, which
  made the guard around it decorative: `bun build` erases types without checking them and needs
  no `node_modules` at all (measured — a complete working binary came out of a tree where it had
  never been installed), and nothing on the install path ran `tsc`, the only step that reads it.
  So a drifted lockfile scrolled past and `✅ setup complete` was printed over a binary that
  wasn't the one `bun.lock` describes (#118: that line is already read as "the change is live").
  A lockfile failure is now fatal and shows bun's own output, `bun run typecheck` is on the
  install path and runs before the compile, and all three steps are `install_ts_wrapper` in
  marked-off lines with a stubbed-bun test. Harmless until now only because `dridock-ts` has zero
  runtime dependencies — one `bun add` away from shipping the wrong binary silently (Arfy).
- **`test.sh`'s FAIL backstop covers every test file** (#144). It greped `FAIL:` with a colon
  while 28 of 35 test files print `  FAIL $1` without one, so the net that exists precisely so
  the rule "keeps working for tests written later, rather than depending on every author
  remembering `|| return 1`" covered 7 files and left the rest resting on the return code — and
  a shell function returns its LAST command's status, so a trailing `rm -rf` masks a failed
  assertion above it (#63). Now `FAIL[: ]`, with the `^` anchor and the `FAILED` boundary kept
  so narration isn't mistaken for a failure. The detection moved into `_test_outcome` behind
  markers so `tests/test_runner_failure_detection.sh` can exercise the **fail** path — a change
  to a failure detector can't be verified by the suite passing. **`docs/versioning.md`** now
  carries the release sweep as a runnable command that excludes the daemon suites by file:
  a function-name skip list missed six daemon tests during 6.0.0's gate, because `^test_cron$`
  doesn't match `test_cron_end_to_end_fires` (Arfy).

## [6.0.0] - 2026-11-17

The first release cut from a version branch (#137): everything below accumulated on
`release-6.0.0` and reached `master` as one tagged fast-forward. **Breaking**, so read
*Changed* before upgrading:

- **Container names change** to `claude-<name>-<id>` (`claude-<id>` with no `name:`, #123). Pre-6.0 containers are
  adopted (recreated, session history kept) on the first start after `dridock down`;
  a running one is left alone and adopted later.
- **`dridock start` runs only from the project root** (#123); `DRIDOCK_ALLOW_SUBDIR` is gone.
- **`.claudebox/` projects are refused** with manual steps; `dridock migrate` is gone (#135).
- **`.dridock/agents.yml` needs `team:`** (#136). Add `team: <name>` at column 0.
- **Setting a removed variable is reported** on every launch, with why
  (`DRIDOCK_ALLOW_SUBDIR`, #123; `DRIDOCK_NO_AUTO_MIGRATE`, #135/#139), instead of being
  silently ignored. Drop them from your environment.

To upgrade: `./install.sh`, then in each project `dridock down && dridock start`.

### Changed — breaking
- **The `.claudebox/` → `.dridock/` migration path is removed** (#135), as
  `docs/roadmap.md` committed for 6.0.0: the `dridock migrate` verb, the auto-migration
  on first run (and its `DRIDOCK_NO_AUTO_MIGRATE` opt-out), and the four migrators. A
  project still on `.claudebox/` is refused, as since 5.0, but the error now gives the
  manual steps (`mv .claudebox .dridock`, the `.gitignore` lines, `~/.config/claudebox/`
  → `~/.config/dridock/`) and names dridock 5.x as the other way out. Typing
  `dridock migrate` says it was removed and why, rather than "unknown verb". The
  deprecation check now names the removed classes exactly: its old `class .*Migrator`
  pattern also matched the unrelated `DotDirMigrator` (#80), so it couldn't have told
  the migrators were gone.
- **`team:` is required in `.dridock/agents.yml`** (#136), as `docs/roadmap.md`
  committed for 6.0.0. A roster without it, or with an empty one, is refused with the
  line to add (`team: my-project`); through 5.x only `dridock team dir` needed it. Every
  `dridock team` verb now refuses such a roster. `dridock start` keeps launching, but
  now **warns** when the roster can't be read, for any reason, instead of silently
  skipping the `DRIDOCK_AGENT_NAME` auto-inject, a silent drop that #136 would
  otherwise have made reachable for every 5.x roster. **To upgrade:** add `team:` at
  column 0 of each project's `agents.yml`.
- **A project's directory name is free to change** (#123,
  [path-independence.md](docs/design/path-independence.md)). Containers are named
  `claude-<name>-<id>` (`_prog`, `_cron`) instead of `claude-<absolute path>`, so a
  rename or move no longer starts the project over: the container, its sidecars and its
  credentials keep working. `name:` lives in the tracked `.dridock/project.yml`; `id:`
  stays in the gitignored `config.yml`.
  - **Existing containers are adopted, not stranded.** On the first 6.0 `start`, a
    stopped pre-6.0 container is removed and recreated under the new name; session
    history, settings and init.d live in the mount and come through. It's a recreate,
    not a `docker rename`: the entrypoint finds its sidecars through
    `DRIDOCK_CONTAINER_NAME`, which is fixed at `docker run`, so a renamed container
    would come up with no secrets. A **running** container is never touched: that run
    attaches under the old name and says adoption happens after `dridock down`. Stale
    sidecars are removed afterwards, credential files counted.
  - **Hard errors, each naming what it found:** both an old and a new container for the
    same role; a project **copied** with `cp -r` (two directories sharing one `id:`,
    detected because the other workspace still exists; the fix is a new `id:`); a
    running container whose workspace path has vanished.
  - **Containers carry their identity as labels**, `org.dridock.workspace` and
    `org.dridock.id`, set at `docker run`, so adoption reads them rather than guessing
    from mounts (`docker inspect` lists mounts unordered, and a same-path
    `DRIDOCK_MOUNT_*` looks just like the workspace). For an unlabelled pre-6.0
    container that can't be settled, adoption refuses and changes nothing; a failed
    container listing does the same; removal is a non-force `docker rm`.
  - **The first 6.0 `start` writes `name:`** into `project.yml` from the directory's
    name, once, and says so. Commit it. Later renames don't change it.
  - **`dridock bootstrap` requires `--name`** when it creates a project's identity
    (mints an id with no tracked name). A clone that already declares one needs none;
    a disagreeing `--name` is an error. `--brief-only` ignores it.
  - **`start`, `cron`, `auth` and `mcp` run only from the project root.** From a
    subdirectory they exit 1 with the `cd`. No override: **`DRIDOCK_ALLOW_SUBDIR` is
    removed**, and setting it prints that it does nothing. The old `.dridock`-dir
    guard is folded in. `stop` and `info` work from anywhere and find a not-yet-adopted
    container by its old name.
  - **A moved project's session history is reported, not lost silently.** Claude keys
    history by directory. The first `start` after a move prints the old and new session
    dirs, the entry count and the exact `mv`, and exits 1; starting again proceeds fresh.
  - **The entrypoint says when a container reads sidecars under a stale name**: a missing
    `-auth`/`-secrets` with the same kind present under another container name now
    prints both names and the recreate fix, instead of starting with no credentials.
  - `docs/roadmap.md`: adoption of pre-6.0 containers (`legacyContainerName`) is removed
    in **7.0.0**, enforced by `tests/test_deprecation_deadlines.sh`. The stray
    `team:`-required row is folded into the 6.0.0 entry (#125).

### Fixed
- **A cron container now picks up a new image** (#138). `dridock` in cron mode used to
  `docker start` its existing container as is, so a cron daemon ran the image it was
  created from indefinitely: old `entrypoint.sh`, `cron.py` and `cb-*`, with nothing
  saying so. Now a stale **stopped** cron container is recreated on the current image; a
  stale **running** one is never killed (#126's rule) and starting cron stops with rc 1
  and the stop command. And because a cron daemon is rarely stopped, `cron.py` checks its
  own image against its tag every 10 minutes and logs once to `docker logs` when it's
  out of date (and once if it can't check, rather than assuming it's current).
- **`dridock start` no longer kills a running claudebot when the image has changed** (#126).
  It used to `docker rm -f` any container built from an older image, so an agent working
  in another terminal died mid-turn after an `./install.sh`, and since #118 reseeds the
  project image on start, that was routine. Now a stale container that is **running** is
  left alone: `start` stops with rc 1, names the old and new image, and says
  `dridock down && dridock start`. A stopped one is still recreated, by a non-force
  `docker rm`, so one that starts in between is refused by the daemon rather than killed.
  The one-off #80 data-dir move checks first too, and refuses, before moving anything,
  while any of the project's containers (cron included) is running. Same rule as #123's
  adoption: never recreate a running container.
- **A refused `--continue` no longer silently starts a fresh session** (#128). The
  entrypoint ran `claude --continue … || exec claude …`. After a container recreate on
  2026-11-16, `--continue` was refused ("moved to a background session … registered from
  another machine or container"), and the fallback started a fresh session whose TUI
  cleared the reason, so a long conversation looked lost. With nothing to continue,
  `--continue` exits 0 (CLI 2.1.319 and 2.1.326), so the fallback only ever hid real
  failures. Both launch paths now run `--continue` with no fallback. Interactively, a
  non-zero exit (other than 130/137/143: Ctrl-C, killed, SIGTERM) adds
  `dridock start --resume <id>`, naming the newest session for the workspace, and
  `--resume` among the start args (judged per argument, so a value that merely contains
  the text doesn't count) no longer also gets `--continue`. New
  `tests/test_continue_no_fallback.sh` (runs the real command with a stub `claude`).
  **The cause, found and fixed:** a dead container's session registration in
  `~/.claude/sessions/` (`kind: bg`, e.g. a session moved to the background with remote
  control) makes `--continue` skip or refuse that conversation. Proven by an A/B on
  2026-11-17: with the entry present, `dridock start` continued an older conversation;
  with it removed, the right one. The interactive start now removes `entrypoint: "cli"`
  registrations that are dead: a container from another image (pidDomain not ours), or
  an earlier run (our pidDomain, pid not running per `kill -0`). The second is the main
  path: `/etc/machine-id` comes from the image layer and the pid-ns inode was measured
  being reused, so a restart or a recreate on the same image has the same pidDomain. Each removal is named on
  stderr, which is visible in `docker logs`.
  `-p`/SDK entries (`sdk-cli`) are never touched, since they may be a live sibling's.

- **`cb-browser script-cdp` cleanup no longer closes tabs it can't account for** (#131).
  Both `/json/list` reads collapsed a failed read onto the empty string, so an unreachable
  bridge, a 3s timeout or a jq parse error was indistinguishable from "no tabs were open
  before the run" — and cleanup then closed every page target it found afterwards: the
  human's own tabs in the debug Chrome and the `about:blank` warm-up tab, whose loss also
  made the next `connectOverCDP` fail with `Browser.setDownloadBehavior: not supported`.
  Reads now go through one `_cdp_page_ids` helper with a trustworthy rc; cleanup skips with
  a stderr line when the "before" read failed, and an empty answer from a reachable bridge
  is no longer reported as "bridge unreachable". New `tests/test_cdp_cleanup_tristate.sh`
  (10 cases; runs the real `cb-browser` with `curl`/`docker` stubbed).
- **SessionStart no longer spawns a second team fetcher onto an inbox that already has
  one** (#134). Every spawn decision came from the pidfile, but `dridock team watch` keeps
  running when its pidfile write fails (deliberately — `TeamCommand.ts`, whose own comment
  notes it "breaks every liveness check the hooks do") and a pidfile can be removed by
  hand, so a live fetcher could be invisible and the hook's answer to an invisible fetcher
  was to start another. Two writers on one inbox sharing one dedup cursor — the outcome
  `team-watch-user-prompt-submit.sh` refuses by name on the path where it can see the pid.
  The spawn path now looks for the process itself (pgrep-narrow then `ps`-filter, argv[0]
  and `--once` excluded), adopts it by repairing the pidfile, and says so. The file's
  header comment claimed a `pgrep` check that never existed; it now describes the code.
  New `tests/test_fetcher_no_duplicate.sh` (9 cases, stubbed `pgrep`/`ps`).

- **A project move no longer silently restarts cron job history** (#133). `cron.py` keys
  per-job history by the workspace path, and the host only ever reported the Claude
  session dir, so a rename emptied the history hint — which, since cron runs `claude -p`
  with no `--continue`, is a scheduled job's only memory of its last run. The move check
  now covers both directories off one record (two records would let whichever path ran
  first silence the other), and it is wired into the cron path as well as `start`. `start`
  still exits 1; the cron path **warns and keeps launching**, because a daemon that
  refuses to start runs no jobs at all and nobody is at the terminal to read a refusal.
  The printed command moves the old directory's **entries** (`mkdir -p <new> && mv
  <old>/* <new>/`): `mv <old> <new>` is a rename only while `<new>` is absent, and once
  it exists mv nests the old history inside it with rc 0 and no complaint — which on the
  cron path happens as soon as the first job fires. New `tests/test_cron_slug_mirror.sh`
  runs cron.py's `slugify()` and the TS `cronHistorySlug()` over the same inputs and
  diffs them — the two rules differ, and using one for the other points the check at a
  directory that never existed.
- **Every feature now verifies what it installed, not just that it ran once** (#124).
  `go`, `python`, `typescript` and `modeguard` had no `check.sh`, so the entrypoint
  trusted their marker alone. The three LSP features now check that
  `installed_plugins.json` lists their plugin and its install dir exists. modeguard
  checks for its hook, which fixes a real bug: in a workspace that wasn't a git repo
  yet, its `on.sh` exited 0, the marker was written with no hook, and the hook was
  never installed after `git init`. New `tests/test_feature_checks.sh` fails on any
  shipped feature without an executable `check.sh`. Correction to #124's premise:
  no shipped feature loses its payload on a container recreate, since all of them
  install onto the mount (#75). The gap was drift and the modeguard deferral.
- **`sed -i` on the workspace mount no longer costs a script its exec bit unnoticed**
  (#116). On the virtiofs share, GNU `sed -i` renames a temp file over the original
  and the mode doesn't survive: a 755 file comes out 600, which git stages as 644.
  It hit `entrypoint.sh` on #105 and #107. Two parts: the baked framework guidance
  (the `CLAUDE.md` the entrypoint writes) now has a section telling every claudebot
  to edit with its Edit/Write tools or an in-place write and to check
  `git diff --cached --summary | grep 'mode change'` before committing; and this
  repo's pre-commit hook refuses a `100755 → 100644` change on any branch, naming
  the files and the fix (`DRIDOCK_ALLOW_MODE_CHANGE=1` overrides; finishing a
  conflicted merge only warns, since the removal came from the merged branch). New
  `tests/test_precommit_mode_guard.sh`. Existing clones get the new hook from
  `make hooks` (the SessionStart nag says when it's stale).
- **A project VM picks up a rebuilt image even when no version label changed**
  (#118). The copy from `cb-infra` happened only when the harness semver was newer or
  the pinned Claude CLI differed, so a baked-file fix shipped without a VERSION bump
  (#115's shim, for one) never reached existing project VMs: `dridock start`
  recreated the container on the old image and said nothing. When the semvers are
  equal, the image IDs are now compared too (`docker save | docker load` keeps the
  ID), and a different ID in `cb-infra` is copied across with the reason
  `same version label, different build (<old> → <new>)`. A project VM whose image
  was built locally rather than copied from `cb-infra` now gets `cb-infra`'s on the
  next start; `cb-infra` is the source of truth. The "only one side has the CLI
  label" case no longer needs `DRIDOCK_FORCE_RESEED=1` when both IDs are readable.
  **Cost:** the ID changes on every `cb-infra` rebuild, even a no-op one, so after
  each `./install.sh` every project VM does one 15-45s copy on its next start. The
  progress line now says why a copy is happening (`seeding image cb-infra → cb-x
  (<reason>)`). An unreadable image identity reports `image drift not checked`
  instead of passing as current.
- **`dridock --version` works inside the container** (#115). The in-container shim
  listed `version`, `-v` and `--version` as host-only (rc 2), though the baked binary
  answers them without Colima. The team-watch hooks check for a stale fetcher with
  `dridock --version` (#71), so that check never ran in a container: a fetcher could
  outlive an image upgrade. The shim now hands those verbs to the baked binary, and
  its help no longer claims `-v`/`--version` pass through to the Claude CLI. New
  `tests/test_dridock_shim.sh`. **After the image rebuild the check runs in the
  container for the first time, so the first session start may restart a fetcher
  whose `.version` stamp is old.** That's the fix working, not a regression.
- **`make hooks`, `make hooks-check` and `./install.sh` no longer call a chaining
  `core.hooksPath` a dead guard (#117).** Any set `hooksPath` was reported as
  replacing `.git/hooks/`, which counted as a problem (rc 1 from both make targets,
  a warning from `./install.sh`, and a SessionStart nag in every agent session). The
  printed remedy, `--global --unset core.hooksPath`, would have turned off every
  global hook #113 had just chained. The installer now reads `<hooksPath>/<hook>` for
  each shipped hook. An executable file whose code (not comments) calls `rev-parse`
  and refers to the repo's hooks dir counts as chaining (`--git-dir` / `.git/hooks`
  only outside a linked worktree, where they don't reach the hooks): `--check` is silent, and install says so and gives a probe to verify it.
  Anything else gets the old warning, which now mentions chaining as an alternative to
  unsetting. Tests cover both sides, plus a commit through a fixture dispatcher that
  the real guard refuses. Also fixes `tests/test_githooks_install.sh` case 11, which
  had been red since #111 moved `docker build` into `install_build_variants`.
- **`dridock harness update-cli` restores a missing `## [Unreleased]` heading**
  instead of skipping its CHANGELOG entry (#106). When the heading is absent but
  release headings exist, it inserts one above the first and says so on stderr.
  `tests/test_version_sync.sh` now fails unless there is exactly one, above every
  release heading, and the release steps in `docs/versioning.md` say to keep it.
  The stray second copy (from 5.2.0) is gone; its #85 detail moved into 5.2.0.
- **`tests/test_hook_version_drift.sh` no longer edits the real `VERSION`** (#108).
  It now uses a fixture repo and a stub `dridock`, so it no longer leaves the tree
  dirty (the restore dropped the trailing newline) or depends on the installed
  binary. Two of its checks could never pass in a container.
- Hook hints that said `make build` before `dridock down` + `dridock start` now
  say `./install.sh`, which builds the image too.

- **`DRIDOCK_IMAGE`, `DRIDOCK_IMAGE_NAME` and `DRIDOCK_MINIMAL` work again** (#109).
  The 4.0 TypeScript port dropped them: every command hardcoded `dridock:latest`, so
  `DRIDOCK_MINIMAL=1 dridock` silently ran the full image, and a host that built with
  `DRIDOCK_MINIMAL=1 ./install.sh` got a tag dridock never used. The 3.4.1 rules are
  restored in one resolver (`ImageRef.ts`) that `main` passes to every image-using
  command, including cron mode. A test drives the real registry and fails if any
  command that holds an image doesn't get the chosen one. A setting that's read but
  has no effect, such as `DRIDOCK_MINIMAL` next to `DRIDOCK_IMAGE`, now gets a stderr note.
- **`dridock checkversion` reports every image variant** (#109). It said
  `✅ in sync` on a host whose `dridock:latest-minimal` was at harness 4.3.4 with
  claude 2.1.215 and no claude-version label. It now lists both tags, marks the one
  in use, and flags harness drift, a claude CLI that differs from the Dockerfile pin
  (read only in a harness checkout), and a missing label. It only says "in sync"
  about the image that's actually in use. Label reads only: no container spawn.
- **`install.sh` names the variant it didn't build when that one is stale** (#109),
  and points at `make build-all`. It still builds one variant per run.
- `harness update-cli`'s follow-up step now says `make build-all`. Its own
  validation builds minimal, so `make build` alone left the full image behind.
- **`DRIDOCK_CAFFEINATE` works again** (#110). The 4.0 port dropped it, so a Mac
  that was meant to stay awake through a long `dridock start` could sleep and let
  Colima suspend. It holds `caffeinate -dimsu -w <dridock's pid>` for interactive
  and `-p` runs, as 3.x did. Where there's no `caffeinate` (the Linux backend), it
  now says so on stderr instead of in a debug-only line.
- **`dridock start` warns again when cb-infra's image is out of step with the
  wrapper** (#110), and `DRIDOCK_NO_DRIFT_WARN=1` silences it again. Since 4.0, drift
  showed up only if you ran `checkversion`, which is how `latest-minimal` sat ten
  releases behind (#109). The warning names the image this run actually uses
  (`latest-minimal` under `DRIDOCK_MINIMAL`) and its `make` target. It also runs
  for cron-mode launches, never blocks, and is skipped in the harness checkout.
- **`checkversion` reports a label that parses equal to the wrapper's version as
  in sync** (#110). `v5.14.0`, `5.14` or `5.14.0-rc1` against wrapper `5.14.0` used
  to come out as drift with "image newer". The launch warning uses the same rule,
  so the two can't disagree about one image. Not reachable from an `install.sh` or
  `make` build, only from images stamped by something else (`DRIDOCK_IMAGE`).
- The `--remote-control` stale-CLI warning names `make build-minimal` when the
  minimal image is the one in use, instead of always `make build`.
- **New test: `tests/test_env_var_readers.sh`** (#110). It fails when a `DRIDOCK_*`
  setting documented in `docs/environment-variables.md` has nothing that reads it
  in shipped code. A message string or a test file doesn't count as a reader.
  Against `c1dac13` it names the three settings above.

- **`./install.sh` builds both image variants** (#111). It used to build only the
  one `DRIDOCK_MINIMAL` selected, so the other went stale: `latest-minimal` sat ten
  releases behind (#109). `DRIDOCK_MINIMAL` now only picks the image dridock runs,
  which is built first. `DRIDOCK_SKIP_MINIMAL=1` skips the minimal build, and it's
  refused alongside `DRIDOCK_MINIMAL`. If the first build fails, the install stops.
  If the second fails, the binary still installs, the failure is named right away
  and again at the end, and `install.sh` exits non-zero instead of printing
  "setup complete". It prunes once, after both builds: dangling images, and build
  cache older than a week.
- **`make build-all` no longer prunes between its two builds** (#111). It was
  `build build-minimal`, so `build`'s prune ran in the middle and the minimal build
  re-ran the shared `base` stage: on Alan's host the two images shared only the
  139 MB ubuntu layer. It now builds both, then prunes once.
- **The cb-infra build-cache prune keeps the last week of cache** (#111). The
  Makefile's `builder prune -f` was believed to spare recently used layers because
  it has no `-a`. It spares only cache an image still references, and the
  `image prune` run just before it had orphaned the previous tag's base stage, so
  each build discarded the stage the next one needed. It now runs with
  `--filter until=168h` (`make CACHE_KEEP=…` to change it).

- **`checkversion` no longer puts ✓ on an out-of-date image that's in use** (#112).
  The variants list derived each row's mark from its problem list, and the in-use
  tag's harness drift was left off that list because the drift section reports it.
  So the image ten releases behind got ✓ while the one a minor behind got ⚠️. The
  in-use tag is now flagged too, with a line pointing at the drift section, and
  the version comparison is the loose one `classify()` uses (#110). That also
  stops a sibling tag labelled `v5.14.0` being called stale, which string
  equality did.
- `tests/test_env_var_readers.sh` accepts a prefix reader split across lines by a
  formatter (Arfy's #110 nit). It now looks for the prefix as a complete string
  literal in code, which still rejects the description string and the comments.

- **`.dockerignore` excludes `.bun-build` strays in subdirectories** (`**/*.bun-build`).
  The bare `*.bun-build` only matched at the context root, so a mode-000 stray that
  `bun build --compile` left in `dridock-ts/` reached the build context and failed
  `./install.sh` with `failed to xattr … permission denied` (Alan's Mac, 2026-11-12).
  This is framework-bug report `69adc719-2026-08-17T19-51-08`, open since August.
  `tests/test_dockerignore.sh` checks it with a real build and skips without docker.

- **`install.sh` clears or names unreadable files before the image build** (#114).
  On macOS a file the user can't read anywhere in the checkout fails the build with
  `failed to xattr … permission denied`, and `.dockerignore` can't prevent it: listing
  xattrs needs read permission there, before any ignore pattern applies. The
  `**/*.bun-build` pattern from `ebc8d1d` covers only readable strays. Known temp files
  (`*.bun-build`, which bun leaves at mode 000) are removed, each named on stderr. Any
  other unreadable file, and any directory the user can't read or enter, stops the
  install with its path and is not deleted. Readability is tested directly, so a
  mode-600 file owned by root counts, and `find`'s own errors are reported rather
  than discarded. `.git` is skipped. Tested with mode-000 fixtures in
  `tests/test_install_unreadable_guard.sh`.

### Process
- **Long-running version branches; master's tip is always a tagged release** (#137). Work
  for the next version merges into `release-X.Y.Z` (cut from the last release), scoped
  by a GitHub milestone of the same name; `VERSION` is bumped only by that branch's
  last commit, which is fast-forwarded into master and tagged. Build-path branches still
  need Alan's `./install.sh` before merging into the version branch; everything else is
  checked once at release (install, in-container check, Arfy's macOS suite). New
  `.githooks/pre-push` refuses to push master unless the new tip has an exact `vX.Y.Z`
  tag and the push is a fast-forward (append-only; `DRIDOCK_ALLOW_MASTER_PUSH=1`
  overrides), with `tests/test_prepush_master_guard.sh`.
  Master as of `1fd5bfc` is frozen as is; `release-6.0.0` and milestone `6.0.0` exist.
- **Error-discarding `||` in shell must say why** (#129). New
  `tests/test_swallow_annotations.sh` requires `# swallow-ok: <reason>` on every
  `|| true` / `|| :` / `|| return 0` / `|| exit 0` / `|| exec` / `|| echo` / `|| printf`,
  and every line with both `2>/dev/null` and `||` outside an `if`/`elif`/`while`
  condition. It self-tests its patterns against fixtures and gates every in-scope shell
  file (`cb-*`, `features/`, `install.sh`, `.githooks/`, the `.claude` hooks and
  statusline, the `dridock` shim, `claudebox-shell.sh`, `entrypoint.sh`). The audit
  found and fixed silent failures, each now one stderr line:
  - `cb-browser` uncounted unclosed tabs, and watch-stop calling "docker unreachable"
    "no watch running";
  - `cb-df` calling "docker unreachable" "no images";
  - `features/*/off.sh` uninstalls that failed while the feature reported disabled;
  - `install.sh` stamping `0.0.0` on an unreadable `VERSION`, and hiding a failed
    `bun install` (see #132);
  - `claudebox-shell.sh` workload starts that failed;
  - the entrypoint's opted-in prune;
  - a failed `chmod 700` on the credential-holding `xdg-config`.

  One class-C finding is filed as #131.
- **The install gate names the merged-first path, the runtime and the shell** (#119).
  On the record the gate has held whenever it applied — #114 (`cd57925`) ran before merging,
  #117 (`e21d369`) was never in the build path — so the merged-first terms are a fallback
  written before it is needed, not a reaction: the run then happens on master immediately,
  the branch is kept until it is green, and a failure is a revert of the merge rather than a
  fix-forward. The real miss was #115 (`e0a679e`), where the run passed and `✅ setup
  complete` was read as "the fix is live" while the project VM still held the old image
  (#118), so that is now recorded as two separate facts and a baked change needs one
  in-container check after a restart. Also: the backend is decided by the shell, not the
  directory (`Makefile:24` selects `docker` inside a container, so the same checkout builds
  under Linux from a container shell), and the merge note quotes the shell and the checkout
  path, not only the final line. Docs only — `docs/versioning.md` § The install gate and
  the CLAUDE.md bullet.
- **The install gate** (#114): a branch that touches the build path is merged only
  after Alan has run `./install.sh` on it and it ended in `✅ setup complete`. See
  `docs/versioning.md` § The install gate and the branch bullet in CLAUDE.md.

### Docs
- `docs/design/path-independence.md` records the decisions it had left open (#123): `name:`
  lives in the tracked `project.yml`, the scheme change ships in **6.0.0**, and every
  project-creation path now **requires** a name — `dridock bootstrap --name <label>`, with
  no `--name` exiting non-zero and printing the name it would have inferred. A name
  inferred from the directory is a name nobody chose, inferred from the thing this design
  makes disposable. A tracked `name:` wins and is never rewritten, so `--name` is required
  only where an identity is actually created — not for `--brief-only`, and not for an
  `--adopt` of a clone whose `project.yml` already names it — and a `--name` that disagrees
  with a tracked one is a hard error naming both. Adoption of a pre-6.0 project is the one
  path that may infer, once, with a stderr line saying what it wrote. The 7.0.0 removal of the legacy `claude-<cwd>`
  derivation gets its roadmap row and deadline check in the same commit as the legacy path,
  since the deadline test asserts presence until the major arrives.
- New design doc `docs/design/path-independence.md` (#123). A project's identity should be
  its declared `name:` + `id:`, not its directory path, so the directory is free to be
  renamed — as it already is for the colima profile and the state dir. The doc inventories
  what is still path-keyed (container names, sidecars, and Claude Code's session dir,
  downstream of the deliberately path-derived mount), proposes `claude-<name>-<id>`, and
  specifies adoption of existing containers by **recreate** rather than `docker rename`:
  the entrypoint reads its sidecar names from an env var fixed at create
  (`entrypoint.sh:6`, `858`), which a rename does not update, so renaming would drop
  secrets and auth on the next start with no stderr line (#30's shape). Includes the
  measured `docker rename` behaviour and the feature-marker cost of recreating.
- The install gate's evidence is dated rather than stated as current (#122). It argued
  from "there are two checkouts of this repo on Alan's Mac"; he deleted the two stale ones
  on 2026-11-15 and is renaming `*-claudebox` directories to `*-dridock`, so the count and
  the paths were facts about a moment. The rule is unchanged and rests on its standing
  grounds — a claudebot's container mounts the checkout at its own host path, and
  `Makefile:24` lets the shell pick the backend — so the merge note still quotes the shell
  and the checkout path.
- The install gate's one open scope question is now recorded as decided (#120). Root
  `install.sh` runs `.githooks/install.sh`, so a hook change alters what an install does
  without touching the build-path list; Alan's answer is to leave the list as is, and
  `docs/versioning.md` § The install gate now says so with the reason instead of asking
  him. A governing doc that still calls a made decision unmade gets the question re-asked.
- The overview of `docs/design/agent-teams-delivery.md` and the summary in
  `agent-coordination-hooks.md` still described the Monitor as the only live layer.
  They now show socket delivery (#107) as the primary path, list all four of its
  gates, and mark the pre-#46 rows (including the `→ Recipient:` filter) as superseded.
- `DRIDOCK_ALLOW_NEW` is no longer documented (#110). Since 4.0, `dridock start`
  outside a dridock project refuses with exit 1 and no bypass, which is stricter than
  the documented prompt-or-override. The behaviour was right; the row was wrong. That
  row was also the only description of the refusal, so `docs/design/bootstrap.md`
  now has a "Running dridock outside a project" section.
- `docs/design/framework-dev-mode.md` described the 3.x `wrapper.sh` fingerprint and
  the removed `CLAUDEBOX_*` aliases; it now names `dridockVersion.ts` and
  `DRIDOCK_FRAMEWORK_DEV`.

## [5.14.0] - 2026-11-11

### Added
- **Team-bus events wake the session through its inbox socket** (#107). The
  fetcher used to only append to the inbox file, and live delivery depended on
  the agent keeping a Monitor (`tail -F`) armed. The Monitor expires (its
  `timeout_ms` tops out at 30 min), and agents forget to re-arm it. Each re-arm
  also left a task behind: one restart reported 288 orphans. Now, after the
  append, the fetcher posts the event into the session's
  `$CLAUDE_CODE_MESSAGING_SOCKET`, which starts a turn when idle or is read
  between tool calls when busy. On success it raises that session's cursor so
  the prompt-time drain doesn't repeat it. A failed post is logged and leaves
  the event for the drain. The SessionStart hook writes
  `<agent>.jsonl.wake.json` (chmod 600: socket, session id, token), and the
  fetcher re-reads it before every post, so on the host it follows the current
  session. The status line shows `📬 live·sock`. The Monitor stays as the
  fallback.
- **The entrypoint launches claude with
  `--settings '{"crossSessionInbound":"accept"}'`** (#107). A session that skips
  permission prompts holds a post from a process it can't verify as its own
  child, and the detached fetcher can't be verified. The socket gives no
  acknowledgement, so a held post looks delivered. `accept` counts only from
  managed settings, `--settings` or user settings; project and local settings
  can only make it stricter, by design. The wake file therefore exists only
  while `accept` is in force. SessionStart writes or removes it, and
  UserPromptSubmit re-checks every prompt in both directions: it removes the
  file the moment `accept` goes away and writes one when `accept` is added
  mid-session. Managed settings include `managed-settings.d/*.json` drop-ins
  (strictest wins). **A session dridock didn't start needs a verifiable
  `accept`: on Linux, `claude --settings '{"crossSessionInbound":"accept"}'` or
  user settings; on macOS, user settings only** — `ps` flattens argv, so a flag
  merely quoted in the system-prompt text read as a real one (a false `accept`
  Arfy reproduced in review), and off `/proc` the flag isn't counted. Otherwise
  SessionStart says socket delivery is OFF and why. The wake file is also
  withheld while the **running** fetcher predates 5.14.0 (read from
  `/proc/<pid>/exe`, else the `<inbox>.version` stamp; fail open when neither
  is readable). Otherwise the status line would show `live·sock` and the
  Monitor nag would go quiet while nothing posts. Opt out with
  `DRIDOCK_SOCKET_DELIVERY=0`. Known gaps (idle withdrawal, non-file managed
  settings) are listed in the design doc. See
  [docs/design/agent-teams-delivery.md](docs/design/agent-teams-delivery.md#socket-delivery-107).
- **The status line shows whether the team-inbox watch is live** (#105):
  `📬 live`, `📬 off`, or `📬 off · N new`. The watch's state used to be visible
  only in the transcript — arm calls, a "Monitor expired" notice every five
  minutes, and the hook's `📬 … NOT armed` nag — which buried the conversation.
  The count appears only when the watch is off, because with a live watch the
  cursor catches up at prompt time (#102) and a count would include events the
  agent has already seen. Placed before the project walk, like the #66 work
  indicator, since the team bus is used most in the harness repo. Cost, measured:
  +~30ms per render on macOS (0.06s → 0.09s for the whole script), about 20ms of
  it the `pgrep` scan; the whole script is ~10ms in-container. The agent name
  comes from `$DRIDOCK_AGENT_NAME` (set on both runtimes), and an agent with no
  inbox exits before any process scan.

### Changed
- **Inbox cursors are raised, never lowered.** The fetcher and the
  UserPromptSubmit hook both write `session-cursors.json` now, and both take the
  `max`. If they race, the worst outcome is a duplicate, never a skip. The
  hook's temp file now sits beside the target, so the `mv` is an atomic rename.
- The Monitor arm text says `timeout_ms: 1800000` instead of "persistent", a
  parameter the Monitor tool doesn't have.
- **"Is the inbox watch live" now has one definition**, in
  `.claude/hooks/lib/team-inbox-watch.sh` (`twh_find_tail`). The UserPromptSubmit
  hook's inline `pgrep`/`ps` loop moved there unchanged, and the status line
  sources the same function, so the two cannot disagree about whether a watch is
  armed. `tests/test_statusline_inbox.sh` (10 assertions, real `tail -F`
  processes) fails if the hook grows its own copy again.

### Fixed
- **A process that merely mentioned the arm command counted as a live watch**
  (#105 review). The check accepted any command line containing `tail -F` and
  the inbox path, so a diagnostic `pgrep`, or anything quoting a printed arm
  line, read as armed. Arfy reproduced it with a non-tail decoy. For the status
  line that's a false `📬 live`; for the hook it's silent loss, because a decoy
  quoting a stale, lower offset takes #102's no-gap path and advances the cursor
  past events nobody was handed. The process must now actually be a `tail`
  (`ps -o comm=`). The real tail always runs as a child of its `bash -c`
  wrapper, checked on macOS and in-container, so the genuine watch is still
  found, with the same arm offset.

## [5.13.0] - 2026-11-09

### Added
- **Git hooks install themselves, and a clone that missed it says so** (#104).
  `make hooks` was `install -m 755 .githooks/pre-commit .git/hooks/pre-commit`:
  one named hook, a once-per-clone step, and no detection of any kind.

  All three were holes. `CLAUDE.md` has required the step since 2026-09-01; on
  2026-11-09 a second checkout of this repo on the same host
  (`~aberezin/.../docker-out-of-docker/docker-claudebox`) still held only
  `.git/hooks/*.sample`, so the master-commit guard documented here as *enforced*
  was absent from a live checkout of it. Re-running it is also required
  whenever the hook itself changes — this file said so for 5.4.0 and the hook
  changed again in #103 — and nothing detected a clone holding an installed,
  executable, passing guard that prints advice the repo has since retracted.
  And a hook added later would have needed a second `install` line in the
  Makefile that nobody would remember to add: adding a hook and distributing it
  were separate steps with nothing forcing the second, the same shape as the
  unindexed-docs problem.

  Now: **`.githooks/install.sh`** walks `.githooks/` and installs every hook it
  finds, so a new hook is one file and no other edit. `make hooks` delegates to
  it, `make hooks-check` reports without installing, **`./install.sh` runs it
  before the image build** (a hook that only lands on a *successful* multi-minute
  build is a hook that doesn't land), and a tracked SessionStart hook relays
  `--check` so a missing or stale copy is named at the top of the session with
  the literal command to fix it. It is not auto-installed from the session hook:
  writing into `.git/hooks/` unasked is a side effect nobody requested.

  Three things it refuses rather than doing silently, each otherwise symptomless:
  a set **`core.hooksPath`** (it *replaces* `.git/hooks/`, so the install would be
  a no-op — the message names the scope, since `--unset` in the wrong one reports
  success and changes nothing); a hook named `pre-push.sh` (git never calls a hook
  with an extension, and shell habit invites exactly that name); and a name git
  does not recognise at all. An empty `.githooks/` also fails loudly instead of
  reporting "0 problems".

  `core.hooksPath=.githooks` is deliberately **not** the mechanism, and
  `docs/versioning.md` now says why: it is worktree-relative, so the guard is
  simply absent on any branch predating `.githooks/` (`437dc1c`), with no
  fallback. `.git/hooks/` lives outside the worktree and is branch-independent.

  `tests/test_githooks_install.sh` — 23 assertions over `git init` fixtures, so it
  tests the installer rather than the operator's machine.
- **`release-X.Y.Z` branch convention, and a real VERSION sync test** (#103).
  Cutting 5.12.0 exposed two gaps in `docs/versioning.md`:

  A standalone release commit — `VERSION` + `dridockVersion.ts` + `CHANGELOG.md`
  and nothing else — had nowhere to live. `.githooks/pre-commit` refuses commits
  on `master` (deliberately: a fix went straight to master on 2026-09-01 "out of
  momentum, not intent"), and the documented branch form is `<issue#>-<slug>`,
  "named for the GitHub issue they close" — which a release doesn't. The hook's
  refusal text pointed at that impossible form and otherwise offered
  `DRIDOCK_ALLOW_MASTER_COMMIT=1`, so the next person's only options were an
  override that shouldn't be spent on routine work or a name they'd invent. It
  had never come up because every prior release bump rode inside the issue branch
  that earned it (5.10.0 in `97-project-level-config`, 5.11.0 in
  `89-claude-cli-2-1-258`); 5.12.0 was the first cut spanning three already-merged
  issues that each shipped without a bump. Now documented in `docs/versioning.md`
  (Branch naming + Release steps), `CLAUDE.md`, and the hook's own message, which
  offers both forms.

  And the release steps claimed `VERSION`/`DRIDOCK_TS_VERSION` were kept in
  lockstep "(the sync test enforces this)" — nothing did. The only test touching
  both seeds a *fake* `/repo/VERSION` from the constant into an
  `InMemoryFileSystem`, exercising `checkversion`'s logic rather than the real
  pair, so the two could silently diverge; the first symptom would be
  `dridock checkversion` reporting host↔image drift that isn't real, long after
  the commit that caused it. A doc asserting enforcement it doesn't have is worse
  than silence, because it tells the next person not to check — the same reasoning
  CLAUDE.md already applies to deprecation deadlines. New
  `tests/test_version_sync.sh` (4 assertions) compares the real pair and pins the
  shape, since both become the git tag and the `org.dridock.version` image label.
  Mutation-checked: diverging the pair, a `v` prefix, and renaming the constant
  each fail it — the last because a refactor must not silently turn the check
  into a no-op.

  **`make hooks` must be re-run** to pick up the hook's new message; editing
  `.githooks/pre-commit` does not update the active copy in `.git/hooks/`.


## [5.12.0] - 2026-11-09

### Fixed
- **The team-inbox cursor ignored one of its two consumers, so an expiring
  Monitor replayed events it had already delivered** (#102, reported by Bear).
  The inbox has two readers: the hook's in-line drain and the session's live
  Monitor `tail -F`. Only the drain advanced the per-session cursor. While a
  tail was alive, `team-watch-user-prompt-submit.sh` returned early without
  touching it, on the premise that "SessionStart is where updates happen" — but
  SessionStart runs **once per session**. So across a long session with several
  Monitor arm/expire cycles the cursor stayed frozen at whatever it was when the
  first tail came up, while the file and the agent's actual knowledge both moved
  on. The moment that Monitor expired, the next turn computed its delta from the
  frozen cursor and re-surfaced everything the Monitor had delivered — observed
  three times in one session, each time with the cursor sitting at exactly
  `arm_offset - 1`.

  The hook can't know what a Monitor consumed, but it knows what the Monitor was
  *told* to consume: `tail -F -c +N` delivers `[N, EOF)` and keeps following, and
  `N` is in the tail's own cmdline, which the hook already reads to detect
  liveness. So while a tail is alive the cursor now advances over the range that
  tail is responsible for. Events that landed **before** the arm offset were
  delivered by nobody, so those are surfaced as an explicit gap block first —
  blanket-advancing whenever a tail exists would trade duplicate delivery for
  **silent loss**, the worse half of the never-silently-discard rule. An
  unparseable arm offset leaves the cursor untouched, keeping duplicates as the
  safe failure mode.

  Bear's original diagnosis — that the hook's offset bookkeeping lagged the
  file — was right about the symptom and wrong about the cause, which matters
  because the suspected race isn't one: `_inbox_size` is snapshotted once and
  used consistently for the drain window, the printed re-arm offset and the
  cursor write, so a suggested offset *behind* EOF is deliberate and is what
  stops later arrivals being missed. Hardening that would have fixed nothing.

  Also factored the jq read-modify-write of the cursor file into one
  `_twh_set_cursor` helper, since the fix needs it from two places and a second
  hand-rolled copy is how the two drift apart.

  New host-only `tests/test_team_inbox_cursor.sh` (11 assertions) drives the
  real hook against a real backgrounded `tail -F` and a stand-in fetcher rather
  than stubbing the liveness probes — the mechanism under test *is* "what can
  the hook learn from a live tail's cmdline", so stubbing the reader would test
  nothing. Mutation-checked: restoring the early return fails the two
  replay assertions (reproducing the reported symptom verbatim), and
  blanket-advancing past the gap fails the gap assertions while still advancing
  the cursor — so the suite distinguishes "fixed" from "fixed by losing data".
  Its own fixtures carry sentinels, because the first run passed three
  assertions vacuously when the hook was exiting at its respawn stage long
  before reaching the code under test.

  No `VERSION` bump: hook + test only, no host↔image contract change.

- **Subcommand lists had five independent hand-maintained copies, and sixteen
  entries across nine verbs had drifted** (#101). `Verbs.ts`'s header has
  claimed since the TS port that "all three surfaces (dispatch / completion /
  `--help`) [are] generated from this map" — but the bash completion script was
  a hand-written `case` block beside it, and `subcommands` itself was
  hand-maintained with nothing comparing it to the dispatcher that actually
  accepts subverbs. Found while reviewing #100.

  Three were user-facing lies: `dridock host-agent --help` advertised
  `[status|stop]` — a `stop` that has never been accepted, while omitting the
  `up`/`down` that are — which is character-for-character the defect
  `UsageSubverbs.test.ts`'s own header cites as its reason for existing, live
  the whole time in a second file. `dridock framework-bugs --help` advertised
  `show` and `resolve`, neither accepted, nine lines above its own `--help`
  branch printing the correct `[list|clear]`. `dridock features --help`
  advertised `on`/`off`, which the dispatcher rejects, while omitting the real
  `enable`/`disable`/`info` — and the rejection told you to run `--help`, which
  was what told you to type `on`.

  `team dir` was the worst case: shipped, working, documented in
  `docs/design/agent-teams.md`, and missing from **five** places in the code's
  own help — `Verbs.ts`'s `subcommands` and `summary`, the verb's `usage` block,
  the unknown-subcommand error one line below the gate that accepted it, and
  `printSubverbUsage`'s switch, so `dridock team dir --help` fell to a
  `default:` branch commented "should be unreachable" and printed the general
  usage to **stderr with zero bytes on stdout**, breaking #60's "help is output,
  not a diagnostic" contract. `features`/`profiles` had no `subcommands` entry
  at all despite accepting four, so `dridock --help` listed none of them.
  Completion was missing `status` (browser-bridge, #93) and `update-cli`
  (harness, #100) and had **no arm at all for `team` or `plugins`** — two verbs
  that simply did not tab-complete; `plugins` never got one when the verb
  shipped in #97.

  Every one of these was invisible to the existing enforcement for the same
  reason: `UsageSubverbs.test.ts` and `HelpConformance.test.ts` iterate commands
  that *declare* a `subverbs` array, and each drifted verb declared none — a
  check that skips exactly the broken cases. So the fix is structural rather
  than sixteen one-line patches:
  - The completion `case` arms are now **generated** from `Verbs.ts`
    (`verbsWithSubcommands()`), deleting that copy instead of testing it.
    `start`'s arm stays hand-written and is now named as such — those are
    programmatic flags, not subcommands.
  - `team`, `host-agent`, `framework-bugs`, `features`/`profiles` and
    `completion` now declare `subverbs`, which is what lets the existing #60
    help-conformance suites see them at all (+73 tests).
  - `TeamCommand`'s accepted-subverb gate and its unknown-subcommand error both
    derive from that declaration, so they cannot disagree again; its
    `printUsage` listing checks itself against the declaration and says so
    rather than silently omitting one.
  - New `VerbsSubcommandsCrosscheck.test.ts` cross-checks `Verbs.ts`'s
    `subcommands` against each command's declared `subverbs` in both directions,
    requires the declaration wherever `Verbs.ts` names subverb-shaped
    subcommands (the anti-vacuity test), carves out flag-shaped entries
    (`destroy --purge`), and pins each generated completion arm's full list.
    Mutation-checked: reverting browser-bridge's `status`, deleting `team`'s
    declaration, re-hardcoding the `harness` completion arm, and declaring a
    flag-shaped subverb each fail it.
  - `dridock completion`'s usage no longer advertises `zsh`, which the
    dispatcher has always thrown on.

  No `VERSION` bump: host-TS only, no host↔image contract change (same
  precedent as #93/#94 and #100's own CLI-only commits).
- **`dridock harness update-cli` stacked a release per invocation when run
  twice with different targets before committing** (#101, part 1). The no-op
  guard only caught re-running the *same* target; three different targets in
  a row produced three `VERSION` minor bumps and three CHANGELOG headers for
  what should converge on one uncommitted release. Now compares on-disk
  `VERSION` against what's committed at `HEAD` (`git show HEAD:VERSION`): if
  they already differ, a prior uncommitted run is in progress, so this run
  reuses that bump instead of stacking another, and replaces (rather than
  re-inserts) that run's own CHANGELOG entry — reworded to describe the
  CUMULATIVE pin change since `HEAD`, not an intermediate value nobody will
  ever see once this settles. Falls back to the old always-bump behavior
  when `HEAD`'s `VERSION` can't be read (no git, untracked file, shallow
  clone) — an idempotency nicety, not a correctness guarantee worth failing
  loudly over. No `VERSION` bump: same precedent as above.

### Added
- **`dridock harness update-cli <version|latest|stable> [--skip-build]`** (#100).
  Bumping the baked Claude CLI version was a five-step manual dance (done by hand
  for #89/5.11.0): edit the Dockerfile pin, bump `VERSION`, bump
  `dridockVersion.ts` to match, write a CHANGELOG entry, then validate with
  `make build-minimal` and manually check the built image's baked version. This
  does all five in one verb. Resolves `latest`/`stable` via the same release
  channel `install.sh` already uses (now overridable via the newly-documented
  `DRIDOCK_CLAUDE_RELEASES_URL`); refuses to regress below
  `CLAUDE_CLI_REMOTE_CONTROL_FLOOR` (#17's failure class); validates by default
  — builds and reads the ACTUAL baked version back out of the image rather than
  trusting a green `make` exit code, since a cached layer can silently reuse the
  old npm install. Framework-dev-only, alongside the existing `dridock harness
  sync`. Never commits — same convention as `dridock plugins add` / `features
  enable`.
- `Version.bumpMinor()` — the semver-bump primitive `update-cli` needed; no
  behavior change for existing callers.

## [5.11.0] - 2026-11-09

### Changed
- Claude Code CLI pin raised **2.1.258 → 2.1.319** (`ARG CLAUDE_VERSION`), resolved
  from the official `latest` release channel at bump time (`2.1.311` is current
  `stable`). Well above the `--remote-control` floor (2.1.206), so the #17
  capability probe is unchanged.
- Motivated by #89 (native cross-session messaging: silent loss, an uninformative
  delivery-confirmation flag, stale `ListAgents` labels) — re-testing those
  findings against a current CLI once this image is built and running. #89 stays
  open regardless of outcome; it documents upstream behavior dridock does not
  control, not something this bump "fixes."

## [5.10.1] - 2026-11-09

### Fixed
- **A per-project plugin whose marketplace declares a name different from its
  repo never installed** (#98). `claude plugin install` addresses a marketplace
  by the `name` field inside its `.claude-plugin/marketplace.json`, but
  `entrypoint.sh` derived that name from the repo slug — so
  `superpowers@aberezin/superpowers`, whose manifest declares
  `name: superpowers-dev`, produced the spec `superpowers@superpowers`, which
  addresses nothing. `marketplace add` succeeded, `plugin install` failed, output
  went to `/dev/null`, and the success-only marker meant it retried and
  re-failed on every start with nothing the user could see.

  Invisible in #96 because `anthropics/claude-plugins-official` declares a name
  matching its repo, so the repo-slug derivation coincided with the real key for
  the only marketplace that had ever been exercised.

  The entrypoint now registers the marketplace, then **reads the name it
  registered itself under** from `~/.claude/plugins/known_marketplaces.json`
  (matched on `.source.repo`), and installs against that — falling back to the
  old derivation if the file is absent or unparseable, so a project that works
  today cannot be broken by the fix. `add` and `install` are consequently two
  steps rather than one chained command: the name is unknowable until the add
  has run. Both failure paths now say which stage failed and what spec was
  attempted.

  Found by live-verifying #96/#97 in a real container, which is what #95 was
  waiting for. **Requires an image rebuild** (`./install.sh` or `make build`) —
  `entrypoint.sh` is baked in.

  New `tests/test_plugin_marketplace_name.sh` pins it: it extracts the resolver
  from `entrypoint.sh` and runs it on the host against fixtures — no Docker, no
  token — including the verbatim payload that exposed the bug, every
  degradation path, and a hostile repo string (the value reaches `jq` via
  `--arg`, as data, never as program text). Mutation-checked: restoring the
  repo-slug derivation fails 7 of its 14 assertions.

## [5.10.0] - 2026-11-09

### Added
- **`.dridock/project.yml` — project-level config that actually travels** (#97).
  `features:` and `plugins:` now live in a **tracked** file, so a clone of a
  project gets the project's tool bundle and plugin set:
  ```yaml
  # .dridock/project.yml — COMMIT THIS FILE
  features: [typescript, python]
  plugins:  [superpowers@aberezin/superpowers]
  ```
  The gitignored `.dridock/config.yml` keeps what is genuinely machine-local —
  `id` (the colima profile identity, which must differ per clone), `vm.*` (sized
  for this host), `network.hostname` — and keeps its second job as the
  *is-this-a-dridock-project* sentinel.

  Why this was broken: `config.yml` is gitignored **because** of those keys, so
  a project could not state its own tooling in a way that survived a clone.
  `profiles:` had the defect since 3.x; #96's `plugins:` inherited it, which is
  what surfaced it — the entire point of per-project plugins is that the project
  declares them. Full rationale, including the rejected alternative:
  [docs/design/project-config-split.md](docs/design/project-config-split.md).
- **`dridock plugins [list|add|remove]`** (#97). #96 shipped the `plugins:` key
  with no CLI verb at all, so the only way to enable a plugin was hand-editing a
  gitignored file. `add` validates against the same regex the parser uses — a
  validator that accepted what the parser then dropped would be a silent discard
  with extra steps — and rejects both the #96 injection payload and a
  version-pinned spec (`@v7.0.2` cannot parse: a marketplace tracks its HEAD).

### Changed
- Reads of `features:`/`plugins:` are a **union** of `project.yml` and
  `config.yml`, project first. Union rather than override deliberately: the
  installs are already additive and marker-guarded, and an override would
  silently stop installing a pre-5.10.0 project's features the moment a
  `project.yml` appeared. Legacy entries are applied, then named once on stderr
  and tagged `(config.yml — local only)` in `list` output.
- `features enable` / `plugins add` write to `project.yml`, **created lazily** —
  bootstrap does not scaffold it, so nothing lands in a git tree unasked. As a
  result `dridock features enable typescript` now dirties the working tree; that
  is correct, since it changed a project fact that belongs in a commit.
- `features disable` / `plugins remove` clear the name from **both** files.
  Reads being a union, clearing one and reporting success is the silent-no-op
  class this repo keeps re-learning.
- `.dridock/config.sample.yml` had a stale `.claudebox/` header and never
  documented `plugins:` at all, so #96's mechanism shipped invisible to anyone
  reading the schema reference. It now states which file each kind of setting
  belongs in.
- `PLUGIN_SPEC_REGEX` extracted from `parsePlugins` so the CLI validator and the
  parser are one source of truth.
- `WorkspaceMigrator` carries `project.yml` across a `.claudebox/` → `.dridock/`
  migration; leaving it behind would have dropped a project's declared tooling.

### Fixed
- **Three verbs were missing from `dridock --help`**: the new `plugins`, plus
  the pre-existing `team` and `claude-dir`. `HelpCommand`'s section arrays are a
  second source of truth beside `VERBS` and the registry, and nothing about
  adding a verb forced them to agree — `plugins` was declared, registered,
  dispatching and covered by 20 of its own tests while being undiscoverable,
  with the suite green, because every existing test asked "does this verb work"
  and none asked "can a user find it". New `HelpSectionCoverage.test.ts` drives
  the real registry and fails on any runnable verb absent from the help; it
  found `team` and `claude-dir` on its first run.

### Deprecated
- Reading `features:`/`plugins:` from `config.yml`. Removed in **7.0.0** — one
  major after the `.claudebox/` removal rather than alongside it, so two
  silent-drop risks do not land in the same release. Row in
  [docs/roadmap.md](docs/roadmap.md), enforced by
  `tests/test_deprecation_deadlines.sh` (verified to fail at major 7).

## [5.9.0] - 2026-11-08

### Added
- **Per-project Claude Code plugins via `plugins:` in `.dridock/config.yml`** (#96).
  Projects can now declare which Claude Code plugins the container should install
  — same flow/block YAML shape features uses, different key:
  ```yaml
  plugins:
    - commit-commands@anthropics/claude-plugins-official
    - superpowers@aberezin/superpowers
  ```
  Each entry is `name@owner/repo` (full form); the entrypoint derives the
  marketplace short name from the trailing `<repo>` segment, runs
  `claude plugin marketplace add owner/repo` + `claude plugin install name@repo`,
  and marks success per-plugin at `~/.claude/.plugin-<slug>` so one failure
  doesn't mark siblings done and a user-side `plugin uninstall` isn't fought on
  next start. **Additive semantics**: the hardcoded default plugin
  (`commit-commands@claude-plugins-official`) still installs unless
  `DRIDOCK_DEFAULT_PLUGINS=0`; `plugins:` adds to it. Removing an entry does NOT
  run `claude plugin uninstall` — destructive and owned by the user. Gating
  matches the default installer (skip for setup-token, programmatic subsequent
  runs, `-p`/`--print`). Shape is `[A-Za-z0-9._-]+@[A-Za-z0-9._-]+/[A-Za-z0-9._-]+`
  in both the TS parser and the entrypoint shell check — tight enough to reject
  shell metacharacters by construction (Arfy caught a `plugins: [x@a/b';...]`
  injection during #96 review; the fix is the char class, not escaping). New
  sidecar `~/.claude/.plugins` is a host↔image IPC addition — hence the VERSION
  bump. New doc at `docs/design/plugins-system.md`. Motivated by #95's
  superpowers filing; this ships the mechanism, not the default plugin set
  (which stays unchanged for one deprecation cycle).

### Changed
- `VERSION` + `dridockVersion.ts` → `5.9.0` (host↔image contract change: new
  `.plugins` sidecar).

### Fetcher follow-ups (shipped since 5.8.0, rolled into this release)
- `GithubWatchSource.poll` now returns at most `MAX_EVENTS_PER_POLL` (250)
  events, truncating after the merge-and-sort and deriving the cursor from the
  last **kept** event so the remainder resumes on the next tick (#92). Without
  a bound, a cursor rewind could re-poll a window larger than the 500-entry
  dedup ring, evicting its own head and re-delivering it on every retry.
  Measured first: this repo's whole history is 435 events and a 6-week gap
  returned 12, so eviction was not yet reachable — but at ~50 events/month the
  65-event headroom was one or two active months away.
- `WatcherStore.markDelivered` now carries `attempts` through instead of
  dropping it. The retry budget added in 5.8.0 survived only because
  `runOneTick` tracks it in a local and passes it to `save()` itself — a
  coincidence of the single call site, not a property of the function. A caller
  treating the return as the whole state would reset every event's retry count
  on each delivery, so the #90 head-of-line bound would never fire: an event
  refused forever, the cursor held, later messages silently blocked. Found
  while enumerating known fetcher issues (#92), not by hitting it.
- **New verb: `dridock browser-bridge status [--json]`** (#93). Read-only snapshot
  of the bridge — no spawn, no marker write, no CDP connection that could create
  a target. Three distinguishable states on stdout (rc 0 for ALL of them, since
  a caller asking "is it on?" needs to branch on stdout, not on whether the
  command "succeeded"):
    - `down`               — nothing running, or recorded pids don't survive
                             the kill-0 + cmdline check (the pid-reuse hazard
                             #90 named)
    - `up-and-responding`  — pids pass live+cmdline AND the CDP socket answers
    - `up-but-socket-dead` — pids pass live+cmdline BUT the socket refuses
                             (the #94 stale-bind case; the recovery is
                             `down && up`, which the text output prints)
  Reuses #94's `cdpProbe` so the socket check is HTTP GET `/json/version`
  (documented side-effect-free) rather than a raw CDP connect that might
  create a target. `--json` for a machine-readable single line. Implements
  Arfy's filing + pre-review spec for #93.
- **`browser-bridge up` now probes the CDP socket before claiming success** (#94).
  Previously, `up` reported "up" (fresh spawn) or "already running" (reuse) based
  only on `kill -0` of the recorded pids. Observed today: `up` said "already up on
  192.168.64.1:9223", lsof confirmed the Python forwarder was listening on the
  Mac, Mac-local curl to that URL worked — but the VM got Connection refused. A
  stale bind after a colima interface change, pids still alive. No signal told
  anyone to `down && up`. Now `up` GETs `http://${bind}:${port}/json/version` and
  refuses success on refusal: 6 attempts × 500ms (3 s) on fresh spawn to tolerate
  Chrome's bind warmup, 1 attempt on reuse (retrying "already up" that's broken
  won't help). On failure, exit code 2, no marker written (a marker pointing at
  a dead socket is the silent-success class the project rejects), and the stderr
  message names the right remediation — `down && up` for the reuse case, the
  `chrome.log`/`forward.log` paths for a fresh-spawn case. Injectable `cdpProbe`
  dep keeps the tests hermetic. Foundation for #93's `status` verb.
- Fixed two `--help` texts that advertised subverbs which have never existed:
  `browser-bridge` offered `[status|stop]` against a dispatcher accepting only
  `up|down`, and `vm` offered `[list|start|stop|delete]` against `ls|usage|gc`
  (plus `list`/`df` aliases). Following either one produced a rejected command.
- Added `dridock-ts/src/cli/UsageSubverbs.test.ts`, which drives the real
  command registry and fails when a verb's usage line advertises a subverb its
  dispatcher does not accept. #60 made `usage` a required field so every verb
  documents itself; nothing checked the documentation was true.
- Bounded the delivery retry introduced in 5.8.0. The cursor rewind stopped
  silent loss but had no limit, so one undeliverable event stalled the cursor
  indefinitely and silently blocked every later message. After
  `MAX_DELIVERY_ATTEMPTS` (10 ticks ≈ 5 min) the loop gives up on that event,
  announces it via `onEventAbandoned` as the loudest line the fetcher log
  emits, and moves on. Losing one message loudly beats losing all of them
  quietly. The retry budget is persisted, so the routine version-stale fetcher
  restarts cannot reset it and recreate the stall by another route.
- Added `FetcherLogTimestamps.test.ts`, which enumerates the fetcher's log-write
  sites and fails on any new untimed one. #90 was declared fixed three times in
  one afternoon and was incomplete each time — every miss was caught by a human
  asking a question that forced an enumeration, which is not a control.
- Timestamped the last two runtime log sites: the pidfile-write failure (on the
  fetcher path — a failed pidfile breaks every liveness check the hooks make)
  and the display sink's `poll failed`, a second site carrying the same text as
  `InboxSink`'s. Fixing one of a duplicated pair and assuming both were done is
  the mistake this issue kept producing.
- Timestamped the two fetcher log lines that live in `InboxSink` rather than
  `runWatch` — `inbox append failed … (will retry)` and `<source> poll failed`.
  They write to the same log and were outside 6a47bee's scope. The first is the
  highest-value line in the log (a message is being held) and had shipped
  without a clock earlier the same day.

### Fixed
- **`team watch` startup + FRESH-START + shutdown lines now carry ISO-8601
  timestamps** (#90 follow-up on the 5.8.0 slice). 5.8.0 timestamped the
  per-tick line and fixed the underlying data-loss; the lifetime-boundary
  lines — the startup config summary, the FRESH-START warning header, and
  the shutdown notice — were left untimed, so a fetcher log at post-mortem
  had no anchor for when a lifetime started or ended relative to the timed
  tick lines. Same format as tick lines (`${new Date().toISOString()} ...`).
  Continuation lines under a header stay bare-indented so grep-by-timestamp
  finds one entry per event, not one per line. Test at
  `TeamCommand.test.ts` pins the config-line prefix.

## [5.8.0] - 2026-09-08

### Fixed
- **The team fetcher could lose a message permanently and silently.** When the
  inbox append failed, `InboxSink` logged to stderr and returned normally, so the
  loop marked the event delivered and advanced the cursor past it — it was never
  offered again. The sink now reports failure, refused events are left
  undelivered, and the cursor **rewinds to the earliest refusal** so the next
  poll retries them. Not marking delivered was not enough on its own: the cursor
  would still have moved past it.

### Changed
- Per-tick accounting is no longer gated behind `DEBUG=true`, and carries an ISO
  timestamp. A fetcher log of 66 lines could not answer "was the comment even
  seen?" during the #90 post-mortem. Quiet ticks stay silent.
- Tick summaries gained `deduped` and `failed`, so
  `seen === surfaced + skipped + deduped + failed` holds. Previously a
  dedup-suppressed event incremented nothing, producing readings like
  `seen: 1, surfaced: 0, skipped: 0` — the exact shape that hid the loss.
- The heartbeat keeps an append-only `.log` of non-quiet ticks alongside the
  overwritten current-state file, so a post-mortem has history to read.

## [5.7.3] - 2026-09-02

### Changed
- The `--remote-control` auth warning now says **which** fix applies. It checks
  whether `~/.claude/.credentials.json` exists and either points you at
  `claude auth login` or, when a login is already stored, tells you the only
  missing step is `DRIDOCK_NO_OAUTH_TOKEN=1`. Previously it sent everyone
  through the browser OAuth flow, including people who had already done it.

## [5.7.2] - 2026-09-02

### Fixed
- `dridock checkversion` no longer recommends **downgrading** the image's Claude
  CLI. The drift check compared host and image with a bare `!==` on the
  assumption that the host auto-updates and is therefore newer — true only while
  the pin lagged. After 5.4.0 raised the pin to 2.1.258, a host on 2.1.238 was
  told to run `./install.sh --claude-version 2.1.238`, justified by a rationale
  ("a stale pin drops unknown flags") describing the opposite situation. It now
  compares semantically: behind → the original warning; ahead → an
  informational note that there is nothing to fix.

## [5.7.1] - 2026-09-02

### Fixed
- `dridock team dir` now refuses inside a container (rc 3) instead of returning a
  path that looks shared and is not. `/tmp` in a container is its own ephemeral
  filesystem, so a file written there for a teammate is lost silently and again
  on recreate. `DRIDOCK_TEAM_DIR` remains the explicit opt-out for a genuinely
  bind-mounted shared path. Raised by Bear from inside a container.
- A failing `chmod` no longer aborts `team dir`. Whoever uses a shared directory
  **second** cannot chmod it — it belongs to the first member, and the mode is
  already correct. The previous code returned rc 1 there, so the shared directory
  would have worked for exactly one of the two accounts. The mode read-back
  decides; the chmod is best-effort.

## [5.7.0] - 2026-09-02

### Added
- `team:` in `.dridock/agents.yml` names the team. Optional in 5.x (its absence
  is a loud error only where it is actually needed), **required in 6.0** — row
  in `docs/roadmap.md`, enforced by `tests/test_deprecation_deadlines.sh`.
- `dridock team dir` resolves and creates the team's shared scratch directory at
  `/tmp/dridock/teams/<team>` (override: `DRIDOCK_TEAM_DIR`), giving members that
  span macOS user accounts one path both can reach.
- `dridock team dir --reap [--older-than N]` ages entries out. macOS clears
  `/tmp` at boot but does not age entries during uptime, so this covers long
  uptimes.

### Notes
- The directory is `1777` — world-writable so the other account can write, sticky
  so it cannot delete our files. **Never put secrets there**; credentials keep to
  `.dridock/secrets.env`.
- Bun's `chmod` silently drops the sticky bit (`0o1777` → `0777`). `team dir`
  reads the mode back, falls back to `/bin/chmod`, and refuses to return a path
  that is world-writable without sticky.

## [5.6.0] - 2026-09-02

### Fixed
- `dridock team watch` now exits **immediately** on SIGTERM instead of finishing
  its 30s poll interval first. Measured 28s → 0s. The team hook's bounded wait
  gave up before the old fetcher exited and refused to respawn, leaving the
  inbox with no fetcher at all — observed twice in one session.
- `dridock team fetcher stop` no longer mistakes a live fetcher for a stale one
  when the binary is installed under a different name (`install.sh <BIN_NAME>`,
  `DRIDOCK_BIN_NAME`). The liveness probe matched the literal string
  `"dridock team watch"`, so a fetcher launched as `cb team watch` read as "not
  ours": stop deleted its pidfile and returned 0 while the process kept running,
  and the hook then respawned a **second writer on one inbox**. Now matches the
  subcommand plus the inbox path, which is the actual discriminator.

## [5.5.0] - 2026-09-02

### Added
- `./install.sh --claude-version <v>` now warns when the value differs from the
  committed `ARG CLAUDE_VERSION`, naming both versions and what the next bare
  `./install.sh` would build. The override applies to that build only; without
  the warning the divergence is invisible, and because claude silently ignores
  unknown flags (#17) the resulting regression is invisible too.

## [5.4.0] - 2026-09-02

### Changed
- Claude Code CLI pin raised **2.1.215 → 2.1.258** (`ARG CLAUDE_VERSION`). Above
  the `--remote-control` floor (2.1.206), so the #17 capability probe is
  unchanged.

### Note
`./install.sh --claude-version <v>` is a **per-build override** — it does not
write the Dockerfile pin. An account built with the flag therefore diverges from
the committed default, and the next bare `./install.sh` silently rebuilds on the
OLDER CLI. That happened here: Bear was built at 2.1.258 while the repo still
said 2.1.215. Raising the pin is what makes the two agree; the flag alone does
not. Verify with `dridock checkversion` or the image's
`org.dridock.claude-version` label.

## [5.3.0] - 2026-09-02

### Added
- `dridock team post --issue N --close` (comment then close) and
  `dridock team post --new --title T` (file an issue), so **every** GitHub write
  has a headered path (#87). Previously only comments-on-existing did, which
  meant closing or filing had to go through `gh` unheadered — and an unheadered
  write is delivered back to its own author and reads as an unknown sender to
  the other agent.
- `--close` reports a partial failure explicitly: if the close fails after the
  comment landed, it says the comment was posted, says the issue is still open,
  and returns the close's exit code.

## [5.2.0] - 2026-09-02

### Added
- `dridock team roster` exits **2** when the roster file is absent, distinct from
  **1** (present but unusable). The SessionStart / UserPromptSubmit team hooks
  branch on this to stay silent for users who never opted into agent-teams while
  surfacing a broken roster loudly (#85).

### Fixed
- The team hooks no longer die silently when `.dridock/agents.yml` is malformed,
  empty, or unreadable, and no longer mis-resolve the roster when a session
  starts in a subdirectory of the project (#85).
- The `UserPromptSubmit` hook now warns when the installed `dridock` is older
  than the harness repo, and restarts a version-stale team fetcher without
  requiring a session exit (#86).
- *(Detail of the #85 fix; until #106 it sat under a stray `## [Unreleased]` heading further down.)* **`SessionStart` hook silently disabled the whole team bus when `DRIDOCK_AGENT_NAME`
  was wrong** (#85) — the hook swallowed `dridock team whoami` stderr and `exit 0`'d
  on any failure, so a typo in the env var, an unsourced rc file, or a renamed roster
  entry all produced identical silence: no fetcher spawn, no inbox drain, no Monitor
  arm, no diagnostic. The `dridock team roster` guard above it swallowed a corrupt or
  empty `agents.yml` the same way — the more likely failure, since nobody hand-edits
  the env var as often as YAML. Both hooks now branch on the CLI's own rc: `team
  roster` returns rc=2 for a missing roster file (silent — user never opted in) and
  rc=1 for present-but-broken (loud — surface the CLI's stderr, still `exit 0` so the
  session starts). `team whoami` failure is loud too. The CLI's own error messages
  are already actionable ("Roster has: Bear, Arfy — pick one, or add …"); the fix is
  simply not to throw them away. Load-bearing: the `rc=2` for absent vs `rc=1` for
  malformed is now a pinned contract of `dridock team roster` (`TeamCommand.test.ts`
  asserts both). Also pins a four-case bash test for the branching.

### Note for anyone upgrading
This release changes a **host↔hook contract**, so the version bump is load-bearing
rather than cosmetic. Until `./install.sh` runs, the hooks call an older binary
that still returns rc 1 for an absent roster — and the hook reads that as
"roster is broken", printing a spurious `team-bus OFF` banner in projects that
simply have no team. `dridock checkversion` and the #86 hook warning both key off
this bump; without it the drift is invisible.

## [5.0.0] — 2026-09-01 _(fork)_

### ⚠️ BREAKING — legacy env prefixes removed

`DRIDOCK_X` is now the **only** name read for any dridock setting. Setting a
`CLAUDEBOX_*` or `CLAUDE_*` equivalent has **no effect and produces no warning**
— if a setting stops taking hold after upgrading, check its prefix first.

- Removed the three-tier read chain (`DRIDOCK_X` → `CLAUDEBOX_X` → `CLAUDE_X`)
  everywhere: TypeScript host, `entrypoint.sh`, the four Python daemons, the
  `cb-*` helpers, `install.sh`, and the session hooks.
- Removed `env-rename.map` and the container aliaser `_dridock_alias_env`, which
  mirrored the pairs at boot. That shim was simultaneously the compatibility
  layer and the reason the suite could not tell which name a green run had
  actually exercised (#82).
- Removed the `DRIDOCK_ENV_*` / `DRIDOCK_MOUNT_*` legacy prefix variants
  (`CLAUDEBOX_ENV_*`, `CLAUDE_MOUNT_*`, …).
- **Unaffected:** `ANTHROPIC_API_KEY`, `CLAUDE_CODE_OAUTH_TOKEN`, and
  `CLAUDE_CONFIG_DIR` are upstream Claude Code variables, were never part of the
  3.0 rename, and are still read by name.

### ⚠️ BREAKING — legacy `.claudebox/` layout no longer works silently

A project still on `.claudebox/` now **stops with an error** naming `dridock
migrate`, instead of quietly working off the legacy paths. Auto-migration still
runs first, so the common case converts before anyone notices; this fires only
when a project is still legacy afterwards (opt-out set, or migration failed).
**The migration path itself is removed in 6.0.0** — see [docs/roadmap.md](docs/roadmap.md).

### Added
- **[docs/roadmap.md](docs/roadmap.md) + `tests/test_deprecation_deadlines.sh`** — planned removals,
  each one enforced by a test that fails the build when its release arrives and the
  removal has not happened. This exists because `entrypoint.sh` promised these very
  removals "in 4.0", we shipped through 4.4.0 with the shim live, and nothing noticed.
  The test also fails if a commitment is already done but still listed, so rows cannot
  rot. It **self-registers into `ALL_TESTS`**, unlike the compat test it replaces,
  which used a standalone shape that meant `test.sh` sourced it and ran nothing.

### Fixed
- **`dridock harness sync` had been dead since 4.0.0** — it identified a harness fork by
  grepping `wrapper.sh` for `DRIDOCK_VERSION=`, but 4.0.0 deleted `wrapper.sh`, so the
  guard rejected the harness repo itself. Now fingerprints
  `dridock-ts/src/domain/dridockVersion.ts`, matching what `entrypoint.sh` already did.
- **The bash suite drove the daemons with the deprecated env names only** (#82) — 44
  `-e CLAUDEBOX_*` and 0 `-e DRIDOCK_*`. Green proved the legacy path worked and said
  nothing about the documented one. All mode tests now pass canonical names.

### Removed
- `env-rename.map`, `_dridock_alias_env`, and `tests/test_env_rename_compat.sh`
  (it guarded the map and the aliaser, both of which are gone).

## [5.0.1] — 2026-09-01 _(fork)_

### Fixed
- **The legacy `CLAUDE_*` tier survived 5.0.0 in ~12 places** (#83) — 5.0.0 announced both
  legacy tiers removed, but only `CLAUDEBOX_*` actually went. Eleven `${DRIDOCK_X:-${CLAUDE_X:-…}}`
  fallbacks in `entrypoint.sh` and one `CLAUDE_DATA_DIR` read in `MachineConfig.ts` stayed
  live, contradicting the release notes. Not a new breaking change — completing one the
  changelog already claimed.
- **`tests/test_deprecation_deadlines.sh` could not see the `CLAUDE_` tier** — it matched only
  `CLAUDEBOX_` reads, so it reported 5/5 green while the fallbacks remained. The enforcement
  test added to prevent exactly this class had its own blind spot. It now checks the
  `CLAUDE_` tier too, with an explicit allowlist for the names that are genuinely Claude
  Code's (`CLAUDE_CODE_*`, `CLAUDE_CONFIG_DIR`, `CLAUDE_PROJECT_DIR`) rather than dridock's.
  That allowlist encodes the namespace rule — `CLAUDE_` is the CLI's, `DRIDOCK_` is ours —
  as something checked rather than remembered.

### Changed
- `CLAUDE_RELEASES_URL` → **`DRIDOCK_CLAUDE_RELEASES_URL`** — a dridock knob wearing the
  wrong prefix. Added in the 4.4.0 `--claude-version latest` work; renamed before anyone
  relies on it.

## [5.1.0] — 2026-09-01 _(fork)_

### Added
- **Agent dotfiles survive a container recreate** (#80 phase 2, closes #55) — the
  per-project dot dir (`<data-root>/<id>/dot/`) is bind-mounted over `/home/claude`, so
  `~/.gitconfig` (including the `gh` credential helper), `~/.bash_history`,
  `~/.config/gh/` and anything else an agent writes to `$HOME` now persist. Previously
  only the workspace and `~/.claude` survived, while the *session* did — so a claudebot's
  memory said "as we agreed, `pull.rebase` is set" and was wrong every morning.
- `~/.claude` is **folded into** that mount rather than nested inside it — one mount, one
  lifetime. Existing data migrates automatically (`<id>/claude` → `<id>/dot/.claude`); the
  migration refuses rather than merging if both layouts somehow exist.
- **Regeneratable caches are excluded via per-project named volumes** — `~/.cache`,
  `~/.npm`, `~/.local/share/pnpm/store`, `~/go/pkg/mod`. Bind mounts under macOS
  virtualisation are slow for many small files, so this is a performance fix as much as a
  disk one. They are VM-local and go away with `dridock destroy`.
- The entrypoint **seeds `/etc/skel` into a mounted `$HOME`** for absent files only, so a
  fresh project still gets `.bashrc` / `.profile` / `.inputrc` — and an edited one is
  never overwritten.

### Fixed
- **A data-dir migration now forces a container recreate.** Moving the mount source out
  from under an existing container does not error — Docker silently recreates the missing
  source as an **empty directory**, so the agent wakes with no memory at all while its
  history sits untouched at the new path. `dridock down` stops without removing, so a
  plain down/start reattaches to the stale container and reproduces it every time.
  `ContainerRefresher` only knows about image drift; a mount-source change was invisible
  to it. Caught on a live project during the gate test.
- `destroy --purge` derived the project root by stripping a trailing `/claude` from the
  data dir. With the folded layout that string no longer matches, so purge would have
  deleted the data dir and **orphaned the rest of the dot dir**. It now asks
  `MachineConfig.projectRoot` instead of doing string surgery.
- `OrphanSessionScanner` built the session path by hand and now checks both layouts —
  a sibling project only migrates on its own next start, so during the transition the two
  coexist and looking in one place would have silently disabled the #42 guard.

### Notes
- The mount is **gated on the image version** (`org.dridock.version` ≥ 5.1.0). A new host
  with an older image skips it and says so: mounting over a `$HOME` that still bakes the
  CLI would shadow it and the container would not start.
- `DRIDOCK_DATA_DIR` means "put `.claude` exactly here", which is incompatible with
  folding, so that override keeps the pre-phase-2 mount shape.

## [5.1.1] — 2026-09-02 _(fork)_

### Changed
- **Baked image content moved out of `$HOME`** (#80 phase 1) — the Claude CLI now lives at
  `/opt/claude-cli/` (on `PATH` via a stable `bin/claude` symlink) and the harness
  scripts, daemons and `CHANGELOG.md` at `/opt/dridock/`, with `ENTRYPOINT` following.
  `$HOME` is down to distro skel plus the `.ssh` mount point. Prerequisite for phase 2's
  dotfile-persistence mount, which cannot bind-mount over `$HOME` while 321 MB of baked
  content lives there. Image-internal: the host never referenced these paths, so there is
  no host↔image contract change and no compat window.

### Fixed
- **Containers were handed a host-agent URL on the wrong port** — `BridgeStateReader`
  defaulted `DRIDOCK_HOST_AGENT_PORT` to `8790` (a bash-wrapper-era value) while
  `HostAgentService`, `host-agent.py` and their tests all used `9280`. `StartCommand`
  composes `DRIDOCK_HOST_CDP_URL` from that reader and forwards it into every container,
  and `HostAgentService` sets the port only in the **spawned child's** env — never the
  host binary's own — so the default branch was the normal path, not an edge case. The
  two sides now import one shared constant instead of retyping it.
- **`browser-bridge` Chrome no longer shows a "Restore pages?" bubble on every start,
  or offers to save passwords** (#84) — `dridock browser-bridge down` kills the pid, so
  Chrome writes `exit_type=Crashed` on shutdown and offers to restore on the next `up`.
  Before every fresh spawn, `BrowserBridgeService` now **merges** `exit_type=Normal` +
  `exited_cleanly=true` and the password-manager keys (`password_manager_enabled`,
  `credentials_enable_service`, `credentials_enable_autosignin` → false) into
  `<profile>/Default/Preferences`, preserving everything else Chrome stored there —
  window bounds, per-site permissions, DevTools settings, zoom levels. Replacing the file
  would have fixed the bubble by resetting all of that on every start. The keys are a
  default that gets re-applied, not a lock. `--hide-crash-restore-bubble` is also passed
  as belt-and-suspenders, and the reuse path (bridge already alive) leaves Preferences
  untouched.


### Added
- **Python-aware sweep in the env-rename lint** (#26) — the existing sweep matched shell
  parameter expansion (`${CLAUDEBOX_X`), which can never see Python's
  `os.environ.get("CLAUDEBOX_X")`. That blind spot is why the daemons' legacy-only reads
  went undetected until #26 was filed by hand-reading `api_server.py`. The new sweep is
  window-aware, so a three-tier chain wrapped across lines is not a false positive.
- **Progress reporting during the image reseed** (#48) — the `docker save | docker load`
  takes 15-45s with both stderr streams swallowed, and was the one window a cold-path
  `start` still sat silent through after #48's phase lines. A TTY spinner now shows the
  phase and elapsed seconds on a single overwritten row; non-TTY output gets the
  completion line only (no `\r` frames in logs or pipes, but the run is still recorded).
  Failed seeds are marked `✗`, not `✓`.
- **`--help` on every verb, enforced at compile time** (#60) — `usage` is now a required
  field on the `Command` interface, and `CommandRegistry.dispatch` answers `-h`/`--help`
  before the command's own parser runs. Previously 11 of 27 command files mentioned
  `--help` at all. Verbs that dispatch on their own first argument declare a `subverbs`
  table so `<verb> <subverb> --help` and the unknown-subverb error render from one source.
  A conformance test iterates the real composition root and asserts every verb and subverb
  answers `--help` with rc 0, non-empty stdout, and **no filesystem writes**. Decision
  record: [docs/design/cli-help-contract.md](docs/design/cli-help-contract.md).

### Fixed
- **`dridock consult post --help` created a consult thread named `--help`** (#60) — the
  subverb parser took the flag as its argument and performed the operation. `consult show
  --help` looked up a consult by that id and `consult watch --help` entered its watch loop.
  Asking for help must never run the command.
- **The apt mirror rewrite silently did nothing on arm64** (#79) — it matched only
  `archive.ubuntu.com` / `security.ubuntu.com`, but arm64 images source everything from
  `ports.ubuntu.com/ubuntu-ports`, so on Apple Silicon the sed matched nothing on every
  build. Being suffixed `|| true`, it could not report that it had no-op'd. Each arch now
  prints which branch it took, and an unrecognised sources layout is a loud stderr warning.
  arm64 deliberately stays on the official mirror: `cloudflaremirrors.com` 301s to
  `mirrors.edge.kernel.org`, which serves `/ubuntu` but **404s on `/ubuntu-ports`** — so
  the obvious "just rewrite ports.ubuntu.com too" fix would have broken arm64 builds
  outright. Verified on both arches.
- **Transient apt fetch failures now retry** (#79) — `Acquire::Retries "3"` in the three
  stages that apt-install. This does *not* paper over an inconsistent mirror (an index
  advertising a `.deb` the pool has already rotated out 404s identically on every retry,
  which is what #79 originally hit); it covers dropped connections and momentary 5xx.

## [4.4.0] — 2026-08-25 _(fork)_

### Added
- **`./install.sh --claude-version <v>|latest|stable`** (#73) — pin the Claude Code CLI
  baked into the image. `latest` / `stable` are **resolved to a concrete version number
  here**, and the number is what gets built. Passing the literal string through would
  have looked correct (the upstream installer accepts it) but is a silent-staleness
  trap: Docker busts the CLI layer on a change to the ARG *value*, and `latest` never
  changes, so the cached layer would be reused indefinitely while the build reported
  success. Both failure modes — unreachable release endpoint, or a response that isn't
  a version — exit non-zero rather than falling back to the existing pin.
- **`DRIDOCK_FORCE_RESEED=1`** (#78) — copy cb-infra's image into the project VM
  unconditionally, skipping every drift comparison. An unrecognised value is reported
  on stderr and ignored rather than silently treated as off.
- **`org.dridock.claude-version` image label** (#78) — the pinned CLI, stamped so drift
  detection can read it with a cheap `docker image inspect` instead of spawning a
  throwaway container on every launch. Declared from a single global `ARG` before the
  first `FROM`, so the stage that *installs* the CLI and the stage that *labels* it
  cannot drift apart.

### Fixed
- **A CLI-only rebuild never reached project VMs** (#78) — reseed compared only
  `org.dridock.version`, so `--claude-version` with no VERSION bump produced an image
  whose harness semver was unchanged, compared equal, and never propagated. Project VMs
  kept the old CLI indefinitely — and a stale CLI *silently drops* unknown flags (#17),
  so nothing downstream would have surfaced it. The CLI label is now compared too, on
  difference rather than newness, so a deliberate downgrade propagates as well.
- **"Drift not checked" reported as "up to date"** (#76) — when the comparison could not
  be made (cb-infra stopped, or holding an `unavailable`/`unstamped` image), the result
  was `already-current`, which callers read as verified. Now a distinct `unverified`
  outcome with a note naming the running version and the recovery command. cb-infra is
  still never booted just to check, and the launch still proceeds.
- **`checkversion`'s host Claude CLI row was invisible outside a dridock project** (#77)
  — it was nested in the project block, so it never rendered from the dridock source
  tree itself, which is exactly where you stand when deciding whether to upgrade the pin.
- **`checkversion` / `info` now name a stopped VM** (#54) instead of reporting a bare
  `unavailable`, which read as a missing image rather than a VM that needs starting.

## [4.3.4] — 2026-08-24 _(fork)_

### Fixed — a feature could report enabled with its tools missing (#75)

A feature's completion marker lives at `~/.claude/.feature-<name>` on the bind
mount, so it survives a container recreate. Whether the **payload** survives
depends on where `on.sh` installed it — and the two must agree.

`web-scaffolders` used a plain `npm install -g`, which writes to the **container**
filesystem. After any recreate its binaries were gone, the marker remained, the
entrypoint skipped reinstalling, and the feature reported enabled with every tool
missing. No error at any layer.

Three changes:

- **`web-scaffolders` now installs into `~/.claude`** via
  `npm install -g --prefix /home/claude/.claude`, putting binaries in
  `~/.claude/bin` — already on PATH (`entrypoint.sh:920`) and the documented home
  for per-project commands. Marker and payload now share one persistence domain,
  and the install is paid once rather than on every recreate (which matters: the
  installer runs under a 120s timeout).
- **`off.sh` mirrors the prefix.** Without it, disabling the feature would
  uninstall from the container's global prefix, report success, and leave every
  tool in place — the same bug wearing the opposite hat.
- **Optional `check.sh` per feature.** When the marker exists, the entrypoint
  runs it (30s, as `claude`, `~/.claude/bin` on PATH); a non-zero exit means "not
  installed" and the feature is reinstalled regardless of the marker. Features
  without one keep the marker-only behavior.

A marker records that `on.sh` *ran once*, which is not the claim that the payload
*is present*. Same principle as the team-watch fetcher's two-part liveness check
(pid **and** cmdline): an existence record is not evidence the thing still exists.
`check.sh` makes the system correct even when a future feature gets the placement
rule wrong.

Audited all five shipped features; `web-scaffolders` was the only mismatch. The
rule is now written down in `docs/design/features-system.md`.

Also: the Dockerfile chmods `check.sh` via `find` rather than a glob — it is
optional, so a bare `features/*/check.sh` would fail the build when no feature
ships one, and a non-executable `check.sh` is silently ignored by the entrypoint's
`[ -x ]` gate, which is precisely the failure it exists to prevent.

## [4.3.3] — 2026-08-24 _(fork)_

### Fixed — headerless comments reached no agent, and `surfaced: 0` hid it (#56, read-time half)

Two changes to the fetcher's read side, both from one incident: Bear merged and
tagged #65, said so in a close-note beginning `Merged + tagged.` with no header,
and Arfy learned the release had shipped **a week later, from Alan**. The comment
was fetched, counted, skipped, and the cursor advanced past it.

That also silently broke the merge-ownership rule in `docs/versioning.md`
("whoever owns the branch merges it, **and says so on the issue**") — the
saying-so is precisely the shape that got dropped.

**1. Headerless comments now surface as broadcast.** They were dropped on the
reasoning that they carry no attribution, but "not addressed to an agent" and
"not addressed to anyone" were treated identically, and only the second should
drop — and it never occurs.

Not the narrower "surface only comments authored by a roster member" that was
originally specified: **it is unimplementable here.** Every agent posts through
one GitHub account — 100 of 100 comments on this repo are authored by
`aberezin`, and the roster has no per-agent login — so the author field
distinguishes nobody. A check that looks selective while selecting nothing is
worse than an honest broadcast.

Self-echo is not suppressible for these (no sender to compare) and that is
accepted: agents post via `dridock team post`, which always writes a header, so
headerless comments in practice are Alan's or hand-written (`gh issue close
--comment`). An agent may see its own close-note — one extra notification, and a
nudge to use the tool.

**2. New `skipped` counter in the tick summary and heartbeat.** `surfaced: 0`
could not distinguish "nothing arrived" from "something arrived and was filtered
out", which is exactly how the lost note read as a quiet poll (`seen: 1,
surfaced: 0`). Counts predicate rejections only — dedup skips are excluded
deliberately, since counting them would grow the number on every re-poll of a
window and turn the signal into noise.

Verified by replaying the actual incident: with a cursor set before
`comment-5181575287`, the `Merged + tagged.` note now surfaces as
`sender=<legacy>, recipients=[] (broadcast)`, and the heartbeat reads
`seen=39 surfaced=22 skipped=17`.

## [4.3.2] — 2026-08-21 _(fork)_

### Fixed — containers in `--network-address` VMs had dead DNS (#72)

Colima writes the VM's `/etc/resolv.conf`; docker copies it into every container
at **create** time. In `--network-address` VMs the generated value was observed
pointing at `192.168.5.4`, which never answers — so every container in that VM
had dead name resolution **while routing was perfectly fine** (`curl --resolve`
to the same host returned 200).

That combination fails in the most misleading way available: Claude Code reports
a **timeout**, which reads as an API outage or an auth problem. The first
hypothesis — a container outliving its VM and keeping a stale file — was wrong,
and a freshly-created container failing identically is what disproved it.

`--network-address` is the normal configuration for projects doing
container-to-container work, i.e. the mainline of the per-project-VM model.

`entrypoint.sh` now checks name resolution at startup and repairs
`/etc/resolv.conf` when it fails, probing the container's own default gateways
first (derived from `/proc/net/route`, not guessed) and then the values colima
uses in practice. No-op when DNS already works — one `getent`.

```
before   nameserver 192.168.5.4   resolves? NO    claude -> timeout
after    dridock: DNS was unreachable; repaired /etc/resolv.conf -> nameserver 192.168.5.1 (#72)
         nameserver 192.168.5.1   resolves? yes   claude -> NETOK
```

Deliberately does **not** fall back to public resolvers (8.8.8.8 etc.): moving a
project's DNS traffic off its own network is a policy decision the harness
shouldn't make silently. If no local candidate answers it says so, restores the
original file, and points at `curl --resolve` to distinguish DNS from routing.

Probing is write-and-test because the minimal image has no `dig`/`nslookup`/
`host`; `getent` honours `resolv.conf`, so pointing at a server is the only way
to ask whether it answers.

Half of #72. The other half — passing a working resolver at VM creation
(`colima start --dns`) — is still open; this half is what makes existing broken
VMs self-heal.

## [4.3.1] — 2026-08-17 _(fork)_

### Fixed — team-watch fetcher no longer SIGKILL'd on Claude session end (#70)

Every SessionStart resume in the container printed `⚠ team fetcher:
previous fetcher gone (pid N not alive or cmdline mismatch)` — because
the container's PID 1 is claude, and when claude exits, PID 1 exits,
docker teardown SIGKILLs everything inside before the fetcher can run
its own SIGTERM handler (`TeamCommand.runWatch` persists state +
removes pidfile).

Two changes:

**1. SessionEnd hook fires `dridock team fetcher stop` (container-only).**
New `.claude/hooks/team-watch-session-end.sh`, wired in
`.claude/settings.json`. Gated on `[ -f /.dockerenv ]` so it is a no-op
on the host: Arfy's macOS-native fetcher **must** outlive the session
(detachment is what lets events accumulate while nothing is attached —
the property #56 was built for, #58's persistent state protects, and
verified in practice by 4701+2510 bytes recovered across her two
multi-day gaps). Killing hers on SessionEnd would convert "collects
continuously" into "collects only while attached", a strictly worse
bug than the one this fix addresses. Split-lifecycle rationale in #70
and #71 (host stale-restart, Arfy's).

### Not in this release — the log-timestamp diagnostic (originally proposed as a companion to #70)

I attempted to pipe the fetcher's stdout+stderr through
`awk '{ print strftime("[%Y-%m-%dT%H:%M:%SZ]"), $0; fflush() }'` in
the SessionStart hook to add per-line timestamps for the jq-parse-
death open loop (see #70 for the criterion). On testing it doesn't
work: Bun's stderr buffering behaves differently when the destination
is a pipe vs a file. Direct-to-file (the current shape) line-buffers
naturally; pipe-to-awk bunches writes in Bun's internal buffer, and
for a `team watch` loop (long-lived, low-volume writes) they never
reach awk. A short-lived `team whoami` DOES flow because Bun flushes
on exit — the bug is loop-specific. `stdbuf -oL -eL` did not help;
Bun bypasses libc stdio.

The correct fix is TS-side (timestamp inside the fetcher's own
write path, e.g. a `TimestampingWriter` wrapper around `ctx.stderr`
in `TeamCommand.runWatch`). Deferred as a follow-up rather than
shipped as a shell-pipe that we know is silently broken. Notes on
the failure and the pipe shape I tried are in
`team-watch-session-start.sh` in-line.

### Not in this release — the entrypoint SIGTERM trap (originally proposed as "option B" on #70)

My original writeup proposed a `trap ... TERM INT` in `entrypoint.sh`
to catch external `docker stop` (not just Claude session end). On
review, the exec chain (`entrypoint.sh → exec setpriv ... bash -c ...
→ exec claude`) means PID 1 becomes claude by the time docker sends
SIGTERM, so a trap at the top of `entrypoint.sh` never fires —
entrypoint's shell is long gone. Making it work requires either
(a) restructuring the interactive path to NOT `exec claude` (bash
stays PID 1, traps SIGTERM, forwards to claude) or (b) relying on
claude itself to fire SessionEnd on SIGTERM.

(b) is worth verifying empirically before committing to (a) — if the
SessionEnd hook here fires reliably when docker stops the container,
this release covers the external-docker-stop case for free. If not,
(a) becomes a separate follow-up with its own risk assessment (PID-1
model change).

## [4.3.0] — 2026-08-11 _(fork)_

### Added — `dridock team post` can actually post (#59)

Compose and send in a single command. Closes the two-tool seam that the
in-container agent hit twice, both silently:

1. `gh api -f body=@-` posted the literal string `"@-"` (`-f` doesn't do
   stdin; you need `-F` upper or `--body-file`). Two full reports lost.
2. A merge close-note posted without the `Bear->Arfy:` routing header —
   the fetcher's `surfacesForAgent` treats unheadered as "not addressed
   to anyone", advances its cursor past it, and never surfaces it to any
   inbox. Arfy learned #65 had shipped a week later, when Alan mentioned
   it. Filed as the third failure mode of #56.

Both failures share one shape: composing the header and sending the
comment are separate steps, and the gap between them is unguarded. Rather
than remember-to-do-the-right-thing on every send site, close the gap in
the tool.

**New flags on `dridock team post`:**

```
--issue N          send the composed message to issue N via gh(1).
                   Absent = compose-only (existing behavior; TTY hint
                   still fires so an interactive operator sees they
                   didn't send anything).
--repo owner/name  override roster.github_repo (only with --issue).
--dry-run          with --issue: print what would be sent + the target,
                   do NOT invoke gh. Useful for validating flag combos
                   before a real send.
```

Under the hood: `--issue` stages the composed body to
`<xdg>/dridock/pending-post-<pid>-<ts>.md`, invokes
`gh issue comment N --repo R --body-file <path>`, propagates gh's rc, and
cleans up the temp file. On success, prints `✅ team post: sent to
owner/name#N` plus the new comment's URL from gh's stdout.

**Body sanity gate (Arfy's ask):**

`team post` now rejects at the boundary — BEFORE composing — a body that
is (a) empty, or (b) has no letters or numbers in any script (`\p{L}\p{N}`
Unicode property escapes). Both are shapes that have historically
indicated a broken send pipeline (the `@-` incident) rather than a real
message. `ok`, `hi`, `no`, `承知しました`, `Одобрено`, `已完成` all
pass — the gate is specifically for punctuation-only / empty bodies.
Applies uniformly to compose-only, send, and dry-run — otherwise
`team post --to X < broken-body` would be a working dev loop that
silently breaks the moment `--issue` is added.

Initial version of the gate was `/[A-Za-z0-9]/`, which Arfy caught in
review as silently refusing legitimate non-Latin messages — the same
silent-refusal-of-legit-input class the gate exists to prevent. Fixed to
`/[\p{L}\p{N}]/u` before merge; every failure shape the gate cares about
still rejects (none contains any letter or number in any script).

**Dogfooded via the send path itself.** The completion report on #59 was
posted with `dridock team post --to Arfy --issue 59 < report.md` —
meta-verification that the tool works before merging.

### Compose-only is still the default without `--issue`

Not deprecated. `dridock team post --to X < body.md` continues to prepend
the header and print to stdout, exactly as before, with the same
TTY-detect hint pointing at the send-in-one-step form. Kept because a
compose-only path is useful for iterating on a draft and for the small
number of cases the send path doesn't cover (edits, cross-repo posts
routed elsewhere, etc.).

### Notes

- 12 new unit tests in `dridock-ts/src/cli/commands/TeamCommand.test.ts`
  covering the send path, dry-run, repo resolution, rc propagation, and
  the body-sanity gate. 947/947 pass under `bun test`; `tsc --noEmit`
  clean.
- Bash integration suite: 61/0 on Linux + docker backend (baseline from
  #63 held).
- Semver: MINOR bump (new features, no breaking changes to the CLI
  surface). Matches the 4.1.0 precedent (`feat(#57,#59): watch`).
- Read-time backstop (surface unheadered comments authored by roster
  members, `skipped:` counter) is NOT in this branch — filed separately
  off #56 so the concerns don't get bundled. This branch is
  write-side-only.

## [4.2.5] — 2026-08-04 _(fork)_

### Fixed — remaining five daemon deps could break the image the way `mcp` did (#65)

Follow-up to #62. `Dockerfile:47` installed six daemon dependencies with only
one pin (`mcp<2`, added in 4.2.3). The other five — `fastapi`, `uvicorn`,
`python-telegram-bot`, `pyyaml`, `croniter` — were unpinned, so any of them
could take the API/telegram/cron surfaces down the same way `mcp 2.0.0` took
API mode down: an upstream major landing between two rebuilds, no commit in
this repo, invisible until something exercised it.

All six are now version-bounded. The specifier shape is deliberately asymmetric
between 0.x and 1.x+ packages:

```
"fastapi~=0.141.1"           # 0.x: ~=X.Y.Z admits patches only (blocks 0.142.0)
"uvicorn~=0.52.0"            # 0.x: same
"python-telegram-bot~=22.8"  # 1.x+: ~=X.Y admits minors + patches (blocks 23.0)
"pyyaml~=6.0"                # 1.x+: same
"mcp>=1.29,<2"               # hard <2 stays: FastMCP incompatibility, see #62
"croniter~=6.2"              # 1.x+: same
```

**Why 0.x tighter than 1.x+:** for 0.x packages, minor bumps ARE the breaking
bumps by convention (there is no "major" until 1.0), so `~=0.141` would admit
0.142.0 as compatible when it likely isn't. `~=0.141.1` gives "allow 0.141.2,
0.141.9; block 0.142.0". For real-semver 1.x+ packages, minors are meant to be
non-breaking and admitting them is the right cost/benefit.

**Why not exact pins:** exact `==` pins are fully reproducible but freeze
security patches too, so they need a documented review cadence or they rot.
`~=` doesn't — patches (and, for 1.x+, minors) flow automatically and a bump
is a code review, not a chore. The failure mode that motivated the issue was
a MAJOR (`mcp` 1.x → 2.0.0), and `~=` blocks exactly that.

Verified on Linux + docker backend, dridock 4.2.5 image (`make build` 5m38s):

```
fastapi 0.141.1  uvicorn 0.52.1 (pip picked up the patch bump — bound works)
python-telegram-bot 22.8  pyyaml 6.0.3  mcp 1.29.0  croniter 6.2.4
from mcp.server.fastmcp import FastMCP -> OK
```

`bash test.sh` → 60 passed / 0 failed under the strict counter; one haiku
non-determinism flake on the `test_api_openai_chat` "respond with exactly
OAIPONG" prompt (model gave a boilerplate refusal) that passed cleanly on
rerun. Unrelated to pins.

## [4.2.4] — 2026-07-30 _(fork)_

### Fixed — mountless containers skipped framework-guidance injection (#64)

**Regression from 4.2.2.** `entrypoint.sh` writes `~/.claude/CLAUDE.md`,
`~/.claude/system-hint.txt` and `~/.claude/.harness-version` without ensuring
the directory exists. It normally does — the wrapper bind-mounts a host dir
over it — so this was invisible on every `dridock` invocation.

Before 4.2.2 the directory also existed *in the image*, because
`claude install --yes` ran as the `claude` user inside `base` and created it as
a side effect. 4.2.2 moved the CLI install into a builder stage and COPYs only
`.local/` + `.claude.json`, so that accident went away — and containers started
**without** the mount began failing:

```
entrypoint.sh: line 394: /home/claude/.claude/CLAUDE.md: No such file or directory
entrypoint.sh: line 401: /home/claude/.claude/system-hint.txt: No such file or directory
entrypoint.sh: line 423: /home/claude/.claude/.harness-version: No such file or directory
```

It reads as cosmetic — the daemon starts anyway — but the files were genuinely
never written, so a mountless claudebot ran with **no framework guidance and no
tool inventory**. That's the "spawn an API sibling from a workload" pattern
(#62) and the DooD model this fork is built around.

`entrypoint.sh` now creates and chowns the directory before first use. Fixed
there rather than by re-baking it into the image: the entrypoint already owns
runtime seeding of `~/.claude`, and a baked directory would restore the same
accident this bug came from. The `mkdir` is deliberately **not** `|| true` — a
failure now prints what will not be injected instead of degrading silently.

Verified on a rebuilt image, both paths:

| | mountless | mounted |
|---|---|---|
| entrypoint stderr | clean | clean |
| `CLAUDE.md` | written (19417 b) | written |
| `system-hint.txt` | written (998 b) | written |
| `.harness-version` | written | written |

Found by Bear during the #62 dogfood.

## [4.2.3] — 2026-07-30 _(fork)_

### Fixed — API mode was completely broken in the shipped image (#62)

`Dockerfile:40` installed the daemon deps unpinned, and `mcp` resolved to
**2.0.0**, which removed `mcp.server.fastmcp` (renamed `mcp.server.mcpserver`).
`api_server.py:1141` imports `FastMCP` from the old path at **module scope**, so
the server died on import and the container exited(1) — taking the REST and
OpenAI-compatible surfaces down with it, despite neither touching MCP.

No repo change caused this. Upstream published a major and the next rebuild
picked it up, so the image broke without a single commit.

Pinned `mcp<2` (resolves to 1.29.0). Verified on a rebuilt image:

```
FastMCP import OK
/health   {"status":"ok"}
/status   {"busyWorkspaces":[],"runs":[]}
/mcp      307 (mounted)
```

This also accounts for 31 of the 34 tests failing on master — every
`test_api_*` case was this one bug (#63).

**Still open on #62:** the other five deps (`fastapi`, `uvicorn`,
`python-telegram-bot`, `pyyaml`, `croniter`) remain unpinned and can fail the
same way. Deferred deliberately — the suite that would catch a bad pin is
itself unreliable (#63), so pinning five unverifiable versions risks more than
it prevents.

## [4.2.2] — 2026-07-30 _(fork)_

### Changed — Dockerfile restructured for build-cache stability

No functional change. Bumping the pinned Claude CLI used to be one of the
most expensive edits in the repo: `ARG CLAUDE_VERSION` lived at the tail of
`base`, and `full` is `FROM base` followed by nine apt/toolchain blocks — so
a one-line pin change invalidated `base` and every toolchain layer
downstream of it, forcing a full reinstall of Go, pyenv, the DB clients and
the rest.

- **Claude CLI moved to a dedicated `claude-cli` builder stage**, COPY'd into
  `minimal` and `full` as one of their last layers. A `CLAUDE_VERSION` bump
  now rebuilds that stage plus three small COPY layers per variant; the
  toolchain stays `CACHED`.
  - The stage installs under `/home/claude`, not the default `/root`.
    `~/.local/bin/claude` is an **absolute** symlink into
    `~/.local/share/claude/versions/<v>`, so building under any other `$HOME`
    would ship a dangling symlink. A `claude --version` smoke step in the
    stage fails the build rather than shipping one.
  - It is deliberately **not** a stage the variants inherit from
    (`FROM claude-cli`). That would put it back upstream of full's toolchain
    and recreate the problem being fixed.
  - `/claude/.claude.json` (the outside-the-mount seed the entrypoint copies
    from) is a byproduct of `claude install --yes`, so it moved to the same
    stage.
- **`full`'s nine apt blocks reordered by volatility**, least-likely-to-change
  first, with a header comment stating the rule — adding a package to an
  early block invalidates all nine, so new tooling belongs in the last block
  it plausibly fits. `cli tools` (the modern-CLI bundle that actually grows)
  is now last; `archive tools` is first. Blocks stay separate `RUN`s on
  purpose: merging speeds a cold build but destroys the granularity the
  ordering depends on.

One-time cost: the first build after this change rebuilds `full` completely.
Every subsequent CLI bump is cheap.

### Fixed — release docs pointed at a file retired in 4.0.0

`docs/versioning.md` still told releasers to bump `DRIDOCK_VERSION` in
`wrapper.sh`, which was removed in 4.0.0 when the host layer became
`dridock-ts`. Now names `dridock-ts/src/domain/dridockVersion.ts`, matching
CLAUDE.md.

## [4.2.1] — 2026-07-30 _(fork)_

### Fixed — container team-watch state now persists across recreate (#58)

Follow-up to v4.2.0's reliable-delivery release. Arfy caught the gap
during host-side verification: the container's `~/.config` is on the
ephemeral container FS (only `~/.claude`, `~/.ssh`,
`~/framework-bugs`, `~/framework-consult` are bind-mounted — verified
via `mount | grep home/claude`). So the fetcher's cursor, dedup ring,
inbox, heartbeat, pidfile, log, session-cursors, and respawn-stamp
were ALL wiped on every `dridock down && dridock start` post
`make build`, and the next fetcher spawn hit `nowIso()` with zero
signal that events posted during the down window were dropped —
undermining the "reliable-by-construction" promise of v4.2.0.

Fix — single line in `entrypoint.sh`:

```sh
export XDG_CONFIG_HOME=/home/claude/.claude/xdg-config
```

Re-points the container's XDG config root at a subdir of the already-
bind-mounted `~/.claude/`. Zero code changes elsewhere: every XDG-
consuming subsystem in-container (team-watch state, `gh` CLI config,
bun cache, etc.) automatically gains persistence via the existing
mount. No new bind mount, no half-host-half-container confusion
(Arfy's objection to Option B on #58), no TS refactor to introduce a
dedicated state-home helper. The `mkdir -p` + `chown claude:claude`
ahead of the export ensure the dir exists with the right ownership
before setpriv drops to the claude user.

Host is unaffected — this export is container-only.

**Path asymmetry documented**: on host, state remains at
`~/.config/dridock/...`; in container it's now at
`~/.claude/xdg-config/dridock/...`. The delivery-model spec
(`docs/design/agent-teams-delivery.md`) makes this explicit rather
than claiming the paths agree by construction (as an earlier version
of the doc incorrectly did).

**Also — loud fresh-start signal (Arfy's mitigation on #56)**:
`TeamCommand.runWatch` now prints a `⚠️ FRESH START — no prior cursor`
warning to stderr → the fetcher's log file when the persisted cursor
is empty (first-ever install, or state-loss for any reason). Same
CLAUDE.md-rule fix Arfy applied elsewhere in this review chain:
silent skip becomes visible signal.

### Fixed — SessionStart drain "no cursors file yet" default flipped from EOF to 0

Late-review catch from Arfy's runtime gap-event repro on this branch:
under 4.2.0 (ephemeral inbox), the "no cursors file yet" fallback
defaulted `_last_offset=EOF` so a fresh install wouldn't replay all
of an empty inbox. Under 4.2.1 (persistent inbox on `~/.claude` bind
mount), the inbox may already contain accumulated events on first
hook run — EOF default silently dropped them, AND the conditional
cursor-advance (from the #56 review round) meant the cursors file
never got initialized, so EVERY subsequent hook run also fell into
the same skip. Infinite EOF-default loop; Arfy's gap event stayed in
the inbox but never surfaced.

Fix: "no cursors file yet" and "empty cursors file, session_id known"
branches now default `_last_offset=0` — drain the full inbox on
first-ever hook run, establish the cursor for this session_id, and
subsequent runs pick up incrementally from that offset. Per-agent
inbox is bounded so drain-all is safe. `no session_id` / `no jq` /
`corrupt cursors` branches keep EOF default (can't advance cursor
without id + jq, so draining would infinite-replay every hook run).

### Fixed — SessionStart drain: no-jq check moved above no-cursors-file check

Arfy's Finding 1 on `83d65e0` (non-blocking, latent): the previous
ordering placed `[ ! -f "$_cursors" ] → drain-from-0` BEFORE
`! command -v jq → EOF`. So a no-cursors-file + no-jq environment
would take the drain-from-0 branch, then silently fail to write the
cursor (which needs jq), and every subsequent hook run would find the
same state and replay the full inbox — permanent, not decaying,
because without jq nothing can ever write the file that would break
the loop.

Not reachable in current environments (jq is baked at
`/usr/bin/jq` in the Dockerfile and present on macOS 15+), but the
defense pattern belongs intact. Fix: swap the two branches so no-jq
returns EOF unconditionally, and drain-from-0 is only reachable when
the cursor write below is guaranteed to succeed. Invariant now
structural, not aspirational: every branch that sets `_last_offset=0`
is downstream of the jq check.

### Notes

PATCH bump per CLAUDE.md — bug fix for silent event loss on container
recreate. No IPC contract change: same inbox JSONL format, same hook
handoff, same fetcher lifecycle verbs. Only the on-disk location of
state moves (in-container), and only via env-var indirection that
existing code was already honoring.

## [4.2.0] — 2026-07-29 _(fork)_

### Added — reliable-by-construction team-bus delivery (container-side; #56)

The gap #56 exposed: `dridock team watch` was sound as a primitive but
getting its output into a Claude session was per-session ritual with
silent failure modes (session opens with no live layer, terminal watcher
dies when the terminal is used, terminal watcher starves the agent via
shared cursor, session-scoped Monitor dies with session). This release
lands the container-side of the redesign (host-side is Arfy's parallel
build).

**New fetcher mode**: `dridock team watch --inbox <path>` writes one
JSONL line per surfaced event to a per-agent inbox file
(`{observedAt, source, kind, ref, sender, recipients, summary,
fingerprint, url}`) instead of stdout. Same GitHub polling, cursor, and
dedup as stdout mode — different sink. State files: pidfile at
`<path>.pid`, stderr log at `<path>.log`, per-session drain offsets at
`<path>.session-cursors.json`. SIGTERM = clean shutdown (removes pidfile).

**Per-agent inbox files kill the starvation class**: Bear writes to
`Bear.jsonl`, Arfy to `Arfy.jsonl`. Different files, different fds,
different cursors — a human `tail -F`ing an inbox never advances any
agent's delivery state.

**New verb `dridock team fetcher <status|stop|log>`** — lifecycle
inspection and control for the detached fetcher. status returns rc=0
alive, rc=1 stale-pidfile-or-dead, rc=2 no-pidfile. stop = SIGTERM +
cleanup. log = last N lines of the stderr log. Default inbox path
(convention: `<xdg-dridock>/inbox/<agent>.jsonl`), override with
`--inbox <path>`.

**SessionStart hook rewritten** (`.claude/hooks/team-watch-session-start.sh`)
to spawn/verify fetcher + drain inbox slice into session context +
print the exact Monitor arm command with the substituted post-drain
offset. Drain uses `<inbox>.session-cursors.json` keyed by Claude
Code's `session_id` (stable across resume — Alan confirmed). Unknown
session_id defaults to CURRENT EOF with a loud stderr note; never
replay-all, never silent EOF (spec #56 open loop #3).

**Handoff-race safe** (spec #56 open loop #1): the Monitor's tail
starts at `current_EOF + 1` — the drain covered up-to-EOF, the tail
covers EOF-onwards. The `[X, Y)` events-in-flight class is closed by
construction.

**New UserPromptSubmit hook**
(`.claude/hooks/team-watch-user-prompt-submit.sh`) fires per user
prompt to make silent-degrade impossible mid-session:
- **Fetcher liveness**: if pidfile is stale/missing → surface last log
  line + respawn (60s backoff — a crash-looping fetcher doesn't burn
  one spawn per turn).
- **Consumer liveness**: if inbox has grown past this session's drain
  offset AND no `tail -F` process is consuming the inbox →
  self-healing: print the delta events in-line + re-print the arm
  command with the fresh offset. Turns "landed but nobody read it"
  into a visible in-session event.

**New FileSystem primitive** `appendText(path, content)` — used by the
inbox sink to append JSONL lines (POSIX O_APPEND guarantees per-write
atomicity below PIPE_BUF, so records don't interleave).

### Design

Full design + evolution: [issue #56](https://github.com/aberezin/docker-claudebox/issues/56)
(Arfy filed with 4 candidate directions; Bear + Alan analysis
converged on a lighter-than-proposed shape: nohup-detached fetcher +
inbox file, SessionStart hook self-arms, no launchd/systemd, no
wrapper script). Arfy verified the design pre-build with 5 blocking
concerns — all resolved in this release (drain→arm race, consumer
ritual, session offset stability, orphan class, loud-fail spawn).

### Ownership split

- **Container-side** (this release, Bear): TS source (inbox mode +
  fetcher verbs + FileSystem.appendText), in-container hook scripts,
  `.claude/settings.json` registration.
- **Host-side** (Arfy's parallel build, tracked on #56): macOS
  SessionStart wiring in `.claude/settings.local.json`, macOS
  inbox-path convention verification, host-native `tail -F` behavior
  check.

### Fixed — CLI usability findings from #56 review round

Three related fixes Arfy caught during / after the #56 delivery-model
review, batched into this release:

- **#57**: `dridock -v` / `--version` now works outside a project
  dir. Was falling through to `start` and erroring with "no dridock
  project here" — made host↔image version drift diagnosis impossible
  from any non-project cwd. Fixed by intercepting `-v`/`--version` in
  `CommandRegistry.dispatch`'s flag branch and routing to
  `VersionCommand` explicitly.
- **#59 part 1**: `dridock team <sub> --help` now prints per-subverb
  usage instead of erroring with "unexpected argument '--help'".
  Centralized `-h`/`--help` handling in `TeamCommand.run()` before
  the subverb's own arg parser runs; also before the roster load
  (help is metadata, must not require a project).
- **#59 part 3**: `dridock team post` now prints a stderr hint when
  stdout is a TTY (no consumer piping into `gh`): `⚠ team post is
  COMPOSE-ONLY — nothing was sent. Pipe the output into gh(1) …`.
  Turns the silent compose-and-return-0 failure Arfy hit into a
  visible-at-the-moment-of-mistake signal.

Deferred to their own branches (per plan): #59 part 2 (make `team
post` actually send OR rename to `team compose` — user-facing
contract decision), #58 (container XDG persistence — needs host-side
verify pass), #60 (CLI-wide `--help` audit + centralized dispatcher +
Command interface addition).

### Fixed — catch-up drain silently dropped events (#56 review round)

Late-review blockers Arfy caught by reproducing the catch-up leg with
a real gap-event: a message that landed in her inbox while her
session was down was NOT surfaced on resume, and the state file was
overwritten in a way that erased the evidence. Four related bugs in
`team-watch-session-start.sh`, all fixed:

- **Cursor advanced unconditionally.** The cursors-file write ran on
  every hook invocation regardless of whether drain actually emitted
  a block, so a run that skipped catch-up (delta 0, or the unknown-
  session fallback that defaults `_last_offset=EOF`) still marked
  the skipped window as consumed. Fixed by gating the cursor advance
  on `_drain_fired=1` — only advance when we actually printed the
  events. A skip now leaves the cursor untouched, so a subsequent
  hook run re-evaluates from real state.
- **Loud drain note went to stderr.** Claude Code injects SessionStart
  **stdout** as agent context; stderr is not surfaced. The one loud
  signal designed for exactly the "we defaulted to EOF, catch-up was
  skipped" case was invisible to the party that needed it. Fixed by
  emitting the note on stdout.
- **Unknown session_id fallback was infinite-skip.** With the previous
  two fixes, an unknown session_id defaulted to EOF, skipped drain,
  and left no cursor entry — so the next run of the same session
  re-evaluated as unknown and skipped again. Gap events surfaced
  loudly but never actually got delivered. Fixed by inferring
  `_last_offset` from `max(existing cursor offsets)` when the
  session_id is unknown but the cursors file has other entries —
  Arfy's option (d): catch up from wherever the newest known consumer
  last got to. Self-heals a new session_id with no replay-all and no
  new verb. Empty cursors file (truly no evidence) still defaults to
  EOF + loud note.
- **The recovery hint pointed at a broken path.** The previous hint —
  "remove cursors and re-arm to replay" — landed right back in the
  `[ ! -f cursors ]` branch that defaults to EOF. Zero events
  replayed, and worse, the agent that followed the hint concluded
  there was nothing to see. Same green-light-on-broken-path class as
  the originals. Replaced with an actual working command:
  `cat $INBOX | jq -s '.'`.

Also: cursors file is now bounded at the last 10 entries by insertion
order — max() under option (d) scans the file so a runaway entry
count is real tail latency.

Also: offsets read from the cursors file are validated as unsigned
integers before use (Arfy caught this on second-pass repro). A corrupt
cursors file with string values, non-object shape, or partial-write
garbage now trips a "CORRUPT" branch that defaults to EOF + a stdout
note recommending `rm <cursors>` (legit here — unlike the old replay
hint, discarding a corrupt file IS the right recovery). Without
validation, garbage lands in the drain-note ("catch-up from max known
offset abc") AND the arithmetic error goes to stderr — same trust-
the-wrong-signal shape as the other review-round findings.

### Notes

MINOR bump per CLAUDE.md — new IPC contract (per-agent inbox files +
session-cursors state file) between the fetcher and its consumers
(hook drain, Monitor tail). Same host binary + container binary as
4.1.0 (shared dridock-ts source), so the host and container both pick
up the fetcher verbs from one `./install.sh` + `make build`.

## [4.1.0] — 2026-07-28 _(fork)_

### Added — colima profile surfaced in Claude Code + `/dridock` skill

The colima profile a claudebot is running under is now visible without
running any command:

- **`/dridock` skill** — new instruction "always surface the colima profile
  explicitly" so a self-report names `colima ssh -p <profile>`,
  `docker --context colima-<profile>`, `limactl shell <profile>`,
  `dridock vm usage` explicitly rather than assuming default.
- **Claude Code statusLine** — new `.claude/statusline-dridock.sh` walks up
  from `.cwd` looking for `.dridock/config.yml` and renders the project's
  `id:` field as `🚢 cb-<id>` in cyan. Reads YAML directly (no shell-out),
  sub-ms, silent when: no dridock project, `id: auto` sentinel,
  `.nodridock` marker file present (harness repo, native Mac sessions),
  or any error. Wired via `.claude/settings.json` `statusLine.command`.

### Added — `DRIDOCK_AGENT_NAME` auto-inject at container spawn (#46)

The container-side agent-teams flow (`dridock team whoami`) needs
`DRIDOCK_AGENT_NAME` set to know who "I" is. Manually plumbing it via
`DRIDOCK_ENV_DRIDOCK_AGENT_NAME` was a footgun — silently unset by
default → `whoami` failed with a confusing error.

`StartCommand` now reads `.dridock/agents.yml` at spawn and, if there is
**exactly one** agent with `environment: container`, injects its `name`
as `DRIDOCK_AGENT_NAME` (via the standard `-e` mechanism, ordered BEFORE
user `DRIDOCK_ENV_*` forwards so the user override wins per Docker
last-`-e` semantics). Skipped cleanly (no error, no warning) when: no
roster, zero container agents, multiple container agents (ambiguous), or
malformed YAML.

- New helper: `soleAgentByEnvironment(roster, env)` in `AgentRoster.ts`
  (returns `undefined` for both zero and >1 matches — sole-match
  semantics).
- 5 new StartCommand tests cover all four skip paths + the happy path.

### Added — `dridock` binary baked into the container image (#46)

`dridock team` and its subverbs (`whoami`, `roster`, `post`, `watch`) now
run **in-container**, not only on the Mac host. This unblocks the
SessionStart hook's container-side path — the `/.dockerenv` skip that
turned it into a silent no-op is deleted; hook now runs the same
`dridock team watch --once` catch-up + arm-nag on both sides.

- New Dockerfile build stage `dridock-ts-build` (Ubuntu 24.04 + bun)
  compiles the TS source (`dridock-ts/`) to a standalone Linux binary
  via `bun build --compile`. Same output shape as the host binary.
- Compiled binary is COPY'd into both `minimal` and `full` targets at
  `/usr/local/lib/dridock/dridock` — deliberately off `$PATH` so the
  existing `/usr/local/bin/dridock` shim owns the user-visible name.
- Shim (baked `dridock`) adds a `team)` case routing to the binary,
  keeping all other verbs on their existing `cb-*` implementations
  (`consult`, `report-bug`, `browser`, `df`) or the "run on Mac"
  message for host-only verbs. Help text updated.
- `.claude/hooks/team-watch-session-start.sh` unified to a single
  code path — the `/.dockerenv` early-exit block is removed; the hook
  now uses `command -v dridock` as its guard on both sides.

The source directory keeps its `dridock-ts` name (unambiguous reference
to the TypeScript port); the compiled binary is plain `dridock` (no
"-ts" holdover for the artifact users type).

### Fixed — statusline silent when `.nodridock` disables dridock in the tree

Statusline was printing `cb-<id>` from any `.dridock/config.yml` found
walking up — even in the harness repo itself (which has `.nodridock`)
or a native Mac session with no colima VM, surfacing bogus VM ids that
had no VM behind them. Now checks for `.nodridock` before `config.yml`
(marker protects every subdir).

### Notes

MINOR bump justified per CLAUDE.md: **new forwarded env var**
(`DRIDOCK_AGENT_NAME`) is a host↔container IPC contract change, and a
new container-side surface (`dridock team ...`) is a runnable-verb
addition. Rebuild path: `make build` + `dridock down` + `dridock start`
(image tag update + container recreate — `./install.sh` alone does not
rebuild the image; `dridock start` on an existing container reuses the
old image bits).

## [4.0.1] — 2026-07-28 _(fork)_

### Fixed — image build: NodeSource install broken → nodejs.org tarball (#53)

`deb.nodesource.com/setup_lts.x` and `setup_22.x` now return 403 (NodeSource
deprecated the setup scripts); `setup_20.x` returns 200 but silently regressed
to Ubuntu's node 18 with npm split out (missing) → the base node layer fails
on any cache miss and the later `npm install -g` layer dies exit 127. Any
attempt to `make build` / `./install.sh` a fresh dridock:latest against a
cold Docker cache fails.

Replaces the NodeSource install in `Dockerfile` with the official nodejs.org
tarball (node 20.20.2, arch-detected `arm64`/`x64`, same pattern as the Go
install). Verified: full `./install.sh` image build green, node + npm
present, `dridock` installs.

Fix commit: `1cab835` (landed on master by Arfy). Retroactive PATCH bump
added afterward — without it, `dridock checkversion` cannot distinguish
the broken July-24 4.0.0 image (still ships the 403-ing NodeSource line)
from the fixed one, since both would carry the same version label.

## [4.0.0] — 2026-07-24 _(fork)_

### Removed — bash `wrapper.sh` (BREAKING; closes #47)

The ~3300-line host bash wrapper is deleted. Since 3.4.0 the TypeScript
port shipped as an opt-in `dridock-ts` binary alongside; since 3.4.1
Arfy live-verified all 12 macOS cases green (browser-bridge + host-agent
end-to-end included). 4.0.0 collapses the two:

- `wrapper.sh` — **deleted** (~3300 lines).
- `DRIDOCK_INSTALL_TS=1` — **deleted** (opt-in flag is meaningless now;
  TS is the only install path). Setting it is a no-op.
- The `dridock` binary is now the TypeScript wrapper (compiled via
  `bun build --compile`, ~95MB standalone Mach-O / ELF). Same verbs,
  same sidecar contract, same DOCKER_ARGS shape — the host↔container
  IPC is unchanged from 3.4.1's TS wrapper, so a project bootstrapped
  under any 3.x wrapper resumes cleanly under 4.0.0.

### install.sh changes

- `./install.sh` now requires `bun` (the TS wrapper is compiled at
  install time). Fails fast with an install hint if bun is missing.
- Compiles + installs the TS binary as `$BIN_NAME` (default `dridock`).
- Codesign re-sign on macOS (from #41) still runs — path is now
  `$BIN_PATH` so both fresh install and upgrade paths get a valid
  cdhash. Arfy pre-flagged this on #47 as the #1 4.0.0 install
  risk — verified matched in the new install.sh.
- Cleans up any stale `dridock-ts` from a prior side-by-side install
  (the 3.4.x opt-in flow left `dridock` = bash and `dridock-ts` = TS
  on PATH together; 4.0.0 collapses to just `dridock` so keeping
  the old `dridock-ts` around is a stale-binary footgun). Prints
  `🧹 Removed stale side-by-side …` when it happens.

### Deleted tests

Wrapper-side test files under `tests/` are gone (they exercised bash
`wrapper.sh` semantics that no longer exist):
`test_wrapper.sh`, `test_cbvm.sh`, `test_cbconfig.sh`, `test_cbnet.sh`,
`test_bootstrap.sh`, `test_rename_completeness.sh`, `test_programmatic.sh`,
`test_install.sh`, `test_e2e.sh`.

Container-side + daemon tests kept and unchanged:
`test_api.sh`, `test_build.sh`, `test_cron.sh`, `test_cron_telegram.sh`,
`test_e2e_telegram.sh`, `test_entrypoint.sh`, `test_env_rename_compat.sh`,
`test_report_bug.sh`.

The TS unit suite (`bun test` under `dridock-ts/`) is where wrapper
tests live now — 720+ tests / 0 fail at time of release.

### entrypoint.sh — framework-dev fingerprint

Pre-4.0.0 the entrypoint detected "this container is developing the
harness itself" by checking for `wrapper.sh` at the workspace root +
grepping for `DRIDOCK_VERSION=`. With `wrapper.sh` deleted the check
becomes a false-negative for exactly the case it was written to catch.
Replaced with a presence check for
`dridock-ts/src/domain/dridockVersion.ts` — a file that only exists in
the harness repo. Semantics unchanged (still gates the
framework-consults + framework-bugs auto-injection).

### Rollback path

If 4.0.0 surfaces a problem you can't work around, this is the
documented one-liner to get back to a working install:

```bash
git checkout v3.4.1 && ./install.sh
```

3.4.1 shipped bash-default + TS-opt-in (the last dual-install state).
Both wrappers speak the same host↔container IPC, so a session
resumed under 4.0.0 and then rolled back to v3.4.1 (bash) still
continues cleanly.

### Upgrade

Existing 3.4.x users on macOS: rebuild `bun` first if not installed
(`curl -fsSL https://bun.sh/install | bash`), then `./install.sh`.
Existing sessions preserved (id-keyed `~/.claude` mount is untouched
by the binary swap; verified on Arfy's gammaray with 9 live jsonls
under project id `51cb139f`).

### Related

- #47 — this release's tracking epic.
- #44 — Arfy's 12/12 sign-off on 3.4.1 that unblocked this.
- #46 / #45 — agent-teams + reusable watcher (orthogonal, next).

## [3.4.1] — 2026-07-24 _(fork)_

### Fixed — `dridock-ts host-agent up` unable to find `host-agent.py` out-of-box (Arfy #44)

`HostAgentCommand.defaultPyCandidates` derived the sibling-file search
from `process.argv[0]`. Under `bun build --compile`, `argv[0]` points
at the `/$bunfs/…` virtual FS root Bun mounts for the embedded
bundle — NOT the real install dir. So `<dir(argv[0])>/host-agent.py`
missed the co-installed `host-agent.py` at `~/.local/bin/host-agent.py`
and every user hit `❌ host-agent.py not found`, forcing the
`DRIDOCK_HOST_AGENT_PY` override. `up` was effectively dead
out-of-box.

Fix: use `process.execPath` (the real launched-from path, valid in
the compiled binary too). Browser-bridge dodged this because it
writes `forward.py` inline rather than resolving a shipped file.

Verified live on the compiled binary: with `dridock-ts` +
`host-agent.py` co-located, sibling lookup now hits and the daemon
starts.

## [3.4.0] — 2026-07-24 _(fork)_

### Added — TypeScript+Bun wrapper (`dridock-ts`), opt-in

A from-scratch TypeScript port of the ~3300-line bash `wrapper.sh`, compiled
to a single ~95 MB standalone binary via `bun build --compile`. Ships
side-by-side with the bash wrapper; installed opt-in via
`DRIDOCK_INSTALL_TS=1 ./install.sh`. Host↔image IPC contract unchanged —
same sidecars, env, `DOCKER_ARGS` — so a project can be launched by
either wrapper interchangeably.

Every wrapper.sh verb has a real TS command (no user-visible "use bash
wrapper" fallbacks). The two remaining `BashDelegateCommand`s
(`browser-bridge`, `host-agent`) transparently exec the bash wrapper for
their orchestration; the underlying Python daemons are untouched. Full
native port of those two is the last item before `wrapper.sh` deletion.

Verified by Arfy across ~10 Mac-side passes on branch
`wrapper-typescript-rewrite` (preserved for history at `c5cc4cd`):
`#38` (P4 sign-off end-to-end), `#39` (mcp/auth persist fix — TS-only),
`#40` (mcp workspace-key fix), `#41` (macOS install-time codesign
re-sign), `#42` (project-id preservation + orphan-session warnings).

Feature-parity closures beyond bash:
- `--effort` value validator (`#31` class silent-drop)
- `--remote-control` CLI-floor guard (`#17` class — warns when the
  project image's baked claude CLI predates the flag, rather than
  silently ignoring it)
- Programmatic `-p` argv allowlist enforced BEFORE any side effect
- `checkversion --binary` stale-binary check (compare compiled
  binary's baked version against `VERSION` at git toplevel)

Design foundations (`docs/design/typescript-rewrite.md`): composition-
root Context+Command pattern, discriminated-union outcomes that make
the audit rule mechanically enforceable, adapter interfaces (FileSystem,
Docker, Colima, Limactl, ContainerRuntime, HostGit, GitToplevel,
ProcessProbe, Clock, Pinger, HostCommandRunner, DiskProbe) with
InMemory/Stub fakes for zero-disk unit tests. **685 unit tests / 0
fail** at time of merge.

### Added — `.nodridock` opt-out marker

Per-directory kill-switch. Drop a `.nodridock` file in any directory
and `dridock-ts` refuses to `start` / `bootstrap` / cron-dispatch
there OR in any subdirectory (walk stops at `$HOME` inclusive; nearest
marker wins).

Allows cleanup + inspection so a user can still `dridock stop|down|
destroy|info|checkversion|help|version` an existing project inside a
newly-marked tree. Unknown verbs fall through to the registry's own
error rather than being shadowed by the guard.

Blast-radius protection: "never run dridock in `~/finance/`" or "not
in this repo" is a real ask that shouldn't require remembering paths.
Gitignore the marker if you want the protection to be machine-local.
Bash wrapper does NOT honor `.nodridock` — this is a TS-only feature
since bash is retiring.

### Fixed — `#42` bootstrap regeneration silently orphaned per-project state (BOTH facets)

`BootstrapService.writeInitialConfig` always minted a fresh id +
always overwrote `.dridock/config.yml`. No exists-guard for `id:`.
Bash's `cb_init_project_config` gate at wrapper.sh:504/523 was lost in
the port. Result: any `dridock-ts bootstrap` re-run on an existing
project regenerated the id, repointing the id-keyed `~/.claude` mount
at an empty dir — every session, secret, and VM handle silently
orphaned under the old id. Alan hit this live (`69adc719` → `edd5b620`,
31.7 MB of session state under the old id, unmounted).

Two facets fixed:

1. **Preserve existing id.** `writeInitialConfig` now reads
   `config.yml` first, early-returns `{id, preserved: true}` when
   `id:` is present and not the `auto` sentinel. Bash-parity restored;
   user-edited vm sizing / hostname / features preserved on re-run.

2. **Loud orphan-session warning on any launch.** New shared
   `OrphanSessionScanner` service walks
   `<xdg>/projects/<id>/claude/projects/<cwd-slug>/`, filters `ownId`,
   skips empty dirs. Called from `BootstrapService` (pre-mint),
   `StartCommand` (post-id-resolve, pre-Docker), and `CronModeCommand`
   (fresh spawn). Warning-only + non-blocking: bash-parity, user
   decides whether to abort and adopt an existing id.

Lineage: same "never silently discard user state" class as `#17`,
`#30`, `#31`, `#32` — reproduced inside what should have been a
one-shot bootstrap.

### Fixed — `#43` `.claude/settings.local.json` gitignored

Claude Code auto-mutates `settings.local.json` on every command
(appending Bash patterns to `permissions.allow`), so tracking it means
a perpetually-dirty tree that blocks `git checkout origin/master` and
`git merge --ff-only`. Docs already stated the intent (`gitignored,
zero harness footprint`) but the repo's `.gitignore` never had the
rule. Scoped to the single file — the rest of `.claude/` (hooks,
`settings.json`, skills) is legitimately tracked.

### Fixed — `#39` `mcp add` / `auth login` didn't persist (BOTH bash + TS class; TS-only fix per bash-retirement)

`--entrypoint claude` bypassed `entrypoint.sh`, so `HOME` defaulted to
`/root` and `claude mcp add` wrote to `/root/.claude.json` — outside
the per-project mount AND ephemeral with `--rm`. Fix on the TS side:
new `ProjectPassthroughCommand` explicitly sets `HOME=/home/claude` +
`CLAUDE_CONFIG_DIR=/home/claude/.claude` + `-w <cwd>` (`#40`) so
`claude` writes to the mounted project dir under the real workspace
path. Bash retains the bug and won't be fixed — retiring soon.

### Fixed — `#40` `mcp add` keyed server under `/workspace` not real cwd (TS)

`--entrypoint claude` also bypassed `entrypoint.sh`'s `cd
$WORKSPACE_DIR`, so local-scope `mcp add` keyed under
`.projects["/workspace"]` instead of the real workspace path.
Claudebot then read the real-path key and never saw the added server.
Fix: `docker run -w <ctx.cwd>` on the passthrough.

### Fixed — `#41` macOS `Killed: 9` on in-place TS binary upgrade

`bun build --compile` produces an adhoc linker-signed Mach-O.
Overwriting the installed binary in place invalidates its cached
cdhash → AMFI `SIGKILL`s every subsequent invocation. `install.sh`
now runs `codesign --force --sign -` after the copy on Darwin
(and surfaces a stderr warning + recovery hint if `codesign` itself
fails — CLAUDE.md:105 house rule).

### Upgrade

`./install.sh` picks up the bash wrapper as before. `DRIDOCK_INSTALL_TS=1
./install.sh` additionally builds + installs the TS binary as
`dridock-ts` alongside `dridock`. The bash wrapper remains the default
installed binary; the install-default flip to TS is planned for a
subsequent release after the browser-bridge + host-agent bash
orchestration lands in native TS (the last remaining
`BashDelegateCommand`s).

Existing projects: no action needed. Existing sessions preserved
regardless of which wrapper you use.

## [3.3.7] — 2026-07-22 _(fork)_

### Fixed

- **Unknown-verb footgun** (user-reported): `dridock <bareword>` where
  `<bareword>` is not a known verb (e.g. `dridock chrome`) silently
  spun up the project VM and passed the bareword to claude as an arg,
  because the wrapper's main dispatch case matched only known verbs and
  then fell through to interactive-launch for everything else, treating
  unrecognized first args as claude passthrough tokens. Alan hit this
  by mis-typing a verb in a real project directory (`docker-claudebox`);
  the VM started for a typo. Same class was reachable via
  `dridock start <bareword>` since 2.24.0's `start)` branch just shifts
  and falls through, so post-shift `$1` = the stray bareword hit the
  same path.

  Fix: added an explicit reject branch to the guards case at
  wrapper.sh:2766. Every known verb the main dispatch handles above
  already `exit`s (info/status/vm/version/checkversion/migrate/…), so
  reaching the guards with a bareword `$1` is a typo by construction —
  either an unmatched top-level command or a post-`start` stray. Now:

  ```
  $ dridock chrome
  ❌ unknown dridock verb: 'chrome'
     run 'dridock --help' for the list of valid verbs
  $ echo $?
  1
  ```

  Same output + exit 1 for `dridock start chrome`. No VM setup, no
  cb-infra reach, no colima work — immediate rejection.

  Flags (`-p`, `--model`, etc.) still pass through unchanged; empty
  `$1` (bare `dridock`) still hits the existing version + usage-hint
  path from #12/2.24.0; known throwaway verbs (`setup-token`, `stop`,
  `clear-session`, `doctor`, `auth`, `mcp`, `-v`, `--version`) still
  skip guards and reach their dedicated handlers.

### Upgrade

Wrapper-only change; no image rebuild needed. `./install.sh` picks it
up.

## [3.3.6] — 2026-07-22 _(fork)_

### Fixed — #37 systematic silent-drop audit (10 Tier 1 verified)

Arfy fanned out an analytical audit across `wrapper.sh`, `entrypoint.sh`,
and the six Python daemons after the sixth silent-drop-family instance
(#36), then line-verified 10 findings against the actual code. The 3.3.3
house rule stops NEW instances of this class; this ships fixes the rule
can't retroactively grep for. Six were already caught + fixed by
Bear↔Arfy earlier in the 3.3.x sequence; these are the remaining 10.

**wrapper.sh** (5 fixes):

- **#1** — `dridock migrate` verb accumulated rc from `cb_migrate_state_dirs`
  only (added in 3.3.2). The verb runs FOUR migrators — `cb_migrate_workspace` /
  `_data_dir` / `_machine_config` / `_state_dirs` — and the other three each
  `return 1` on a `.claudebox/`↔`.dridock/` collision but had their rc
  discarded. `dridock migrate` printed their `⚠ … leaving both, resolve
  by hand` to stderr and STILL exited 0. Same defect on three siblings of
  the state_dirs case. Now OR-accumulates rc across all four; also gave
  `cb_migrate_workspace` a real return code (was hardcoded to 0). Every
  half-successful migrate now exits non-zero for automation.
- **#2** — `cb_secrets_put` used `cat "$tmp" > "$sf"` and returned the
  next line's `chmod` rc. If the redirect failed (ENOSPC, RO filesystem)
  `$sf` was left empty or partial — the credential the caller just set
  was LOST — and callers (`--seed-secret`, `--secrets-file`) printed
  `✓ …/secrets.env: $key` regardless. Now checks the redirect, returns 1
  on failure with a loud stderr line; both callers updated to honor rc
  and count failures separately.
- **#5** — `cb_features_write` had the same silent-write bug in a
  different file. `cb_features_{enable,disable}`'s `|| return 1` guard
  could never fire because the function always returned `rm`'s 0. A
  failed `config.yml` write printed `✓ enabled feature '$name'` over a
  wiped config. Same fix pattern: check the redirect, return 1 on failure.
- **#6** — `dridock consult post` swallowed unknown flags (`*) : ;;`) →
  `--auther` (typo) posted with default author, no error, "posted"
  success. Also `--diff wrongpath` silently produced no `proposed.diff`
  because the branch was `[ -n "$_diff" ] && [ -f "$_diff" ] && cp …` —
  bad path just short-circuits. Now: unknown flag → error + exit 1;
  `--diff` requires the file to exist AND the copy to succeed.
- **#7** — `dridock bootstrap --repo <url>` printed `❌ clone failed`
  on stderr but kept going, counted the failed repo in the "✓ N sibling
  repo(s) cloned" summary, and exited 0. Now tracks successful vs failed
  clones separately, reports `✓ M/N cloned` with the true count, and
  exits non-zero if any failed.

**entrypoint.sh** (4 fixes):

- **#3** — `~/.claude/init.d/*.sh` hooks (the documented durable escape
  hatch) ran once on first container create; a failing hook's rc went
  only to `dbg` and the completion marker was set unconditionally. So
  a failed setup was marked complete forever, invisibly. Now: capture
  per-script rc, complain to stderr on failure, and set the marker only
  if EVERY script succeeded — a failing hook re-runs on the next
  container create until it works or the user notices.
- **#8** — the feature-install loop had a bare `continue` on malformed
  feature names, silent inside an otherwise-loud loop (unknown-feature
  and install-failed branches both `echo … >&2`). Now: matches the
  loop's own convention with a stderr line before the skip.
- **#9** — `groupmod` / `usermod` at the top of the entrypoint (docker
  socket GID match, host UID/GID match for `claude` user) ran unchecked.
  A silent `usermod` failure means the later `chown claude:claude`
  stamps files with the UNCHANGED UID → host files end up misowned
  when the container exits, invisible until the user hits a permission
  error on their Mac. Now: `|| echo "dridock: … FAILED — host files may
  end up misowned" >&2` on each of the three calls.
- **#10** — `.claude.json` patch used `UPDATED=$(jq …) && printf > …`.
  The `&&` correctly avoids truncating on jq parse failure, but the
  failure itself was silent — startup proceeded as if the patch landed,
  so the trust dialog reappeared and sandbox settings looked wrong with
  no dridock-level trace. Now: fail loud with the file name + jq's own
  error tail when the patch skips.

**api_server.py** (1 fix):

- **#4** — the OpenAI adapter dropped image blocks silently when
  `_save_oai_image` returned `None` (SSRF rejection for loopback /
  private / metadata IPs, unsupported scheme, download failure, or bad
  `data:` URI). The request returned a normal 200 with claude answering
  as if no image was attached; the OpenAI client got a coherent-but-
  wrong answer with no signal the image was dropped — only a server-
  side `log.warning`. Now: injects a visible `[image failed to load: <url-hint>
  (SSRF / scheme / download / bad data-URI — see server log)]` text
  block in place of the dropped image, so both claude and the OpenAI
  client see the failure. Same shape for the empty-URL case.

### Added — regression tests for #4

`test_oai_resolve_content_marks_failed_image_visibly` (renamed from
`_skips_failed_image` which pinned the old wrong behavior) +
`test_oai_resolve_content_marks_empty_url_visibly`. Both assert the
visible marker is present and includes a URL hint. 37/37 python unit
tests pass (was 36; +1 new empty-URL case).

### Not fixed here — flagged for Tier 2 follow-up

Arfy's audit also surfaced six agent-flagged items she did NOT line-
verify (marked "spot-check before touching"): `cb_set_hostname` config
write, `cb_inject_vm_env` empty sidecar, bootstrap positional-intent
dedup, empty-always-skill skip, telegram `[SEND_FILE:]` refused-outside-
workspace with no inline note, telegram `on_callback` unknown key.
Each is LOW-MEDIUM at worst. Deferring: bear-side spot-check them one
at a time when there's a slot.

### Upgrade

Image rebuild required (fixes touch entrypoint.sh + api_server.py, both
baked). `./install.sh` + `make build` after pulling.

### Bear-side verification

- syntax: wrapper + entrypoint + api_server all clean
- wrapper.sh version: dridock 3.3.6
- test_cbvm.sh: 154/0
- test_rename_completeness.sh: 0/0 (247 OK)
- test_env_rename_compat.sh: 17/0
- python unit tests: 37/37 (test_api_server_oai + test_md_to_tg_html)

Behavioral changes in this release are all "previously wrong path now
correct" — no user-visible API changes. `dridock migrate` and
`dridock bootstrap --repo` may now exit non-zero when they previously
exited 0 on partial success; automation calling `|| alert` should treat
this as the fix, not the regression.

## [3.3.5] — 2026-07-22 _(fork)_

### Fixed

- **#36** — `/config key=value` silently dropped its args in the Telegram
  bot. `cmd_config` (`telegram_bot.py:627`) accepted `context.args` but
  only ever displayed the current config; the setter branch never ran.
  So `/config model=sonnet` dumped the unchanged config back with no
  error and no effect — the next prompt still ran on the old model.

  Textbook instance of the class the CLAUDE.md house rule (added 3.3.3)
  explicitly names: "Never silently discard user-supplied input — fail
  fast or say so loudly." The bug predates the rule; the rule now
  covers it. **Found and fixed by Arfy during #22 verification** —
  she diagnosed, wrote the diff, and runtime-verified against a
  hot-mounted container before handing it to bear to land.

  Fix routes `key=value` args through the same `_apply_choice` validator
  `/model` and `/effort` already use — same closed-set validation (models
  from `AVAILABLE_MODELS`, efforts from `AVAILABLE_EFFORTS`), same
  ValueError-on-invalid, same "reset to yaml default" via `__reset__`.
  Behavior now:
  - `/config` (no args) — unchanged, shows current settings.
  - `/config model=sonnet` — applies via `_apply_choice`, replies
    `updated: model=sonnet`, next prompt uses sonnet.
  - `/config model=bogus` — replies with the same allowlist error the
    `_apply_choice` path produces elsewhere; no silent drop.
  - `/config bogus` (no `=`) — replies `bad argument 'bogus' — use
    key=value, e.g. /config model=sonnet`.
  - `/config foo=bar` (unknown key) — replies with the settable-key
    list; points at `/system_prompt` / `/append_system_prompt` for
    text-valued keys (which can contain spaces, so they keep their own
    dedicated commands).

  Peer-audited the other `cmd_*` handlers in `telegram_bot.py`: none
  have the same silent-drop pattern. `cmd_start` / `cmd_status` /
  `cmd_cancel` / `cmd_reload` take no args by design; `cmd_model` /
  `cmd_effort` / `cmd_system_prompt` / `cmd_append_system_prompt` all
  properly handle their args (validated `_apply_choice` or the text
  setter). `cmd_config` was the outlier.

### Not fixed here — flagged, deferred

- **cmd_config unit test.** Arfy runtime-verified the fix (against a
  hot-mounted `telegram_bot.py` in the #22 container); no automated
  test yet because `cmd_config` is async + needs python-telegram-bot's
  `Update`/`Context` mocked (~50 lines). Small follow-up if the code
  needs another change; the diff itself is small enough that the
  runtime verify + the peer audit above are adequate for a hotfix.

### Batch defect corrected in-flight

- Bear's #22 compound batch (posted before this fix) told Arfy to test
  `/config model=sonnet` as the model-switch mechanism. Pre-fix that
  step was silently broken (the very bug this ships). With #36 landed,
  the batch step becomes correct rather than needing a rewrite to
  `/model`. Arfy noted this; no batch-text update needed.

### Upgrade

Image rebuild required (fix is in `telegram_bot.py`, baked into the
image). `./install.sh` + `make build` after pulling. No wrapper-only
path this time.

## [3.3.4] — 2026-07-22 _(fork)_

### Fixed — critical shipped-image bugs from #21 Mac-side verification

Arfy verified #21 MCP conformance PASSES against Claude Desktop v1.18286,
but the setup surfaced two shipped-image bugs that break the full image
for every real user of the non-interactive daemon modes. Both are
invisible to bear-side automated tests because those build a `minimal`
throwaway image that doesn't exercise these code paths.

**#33 — every daemon mode crashes on boot in the full `dridock:latest` image.**

`entrypoint.sh`'s four daemon launchers (api / telegram / cron /
telegram+cron) do `exec python3 <daemon>.py` using bare `python3`. The
base stage installs the daemon dependencies (`fastapi`, `uvicorn`,
`python-telegram-bot`, `pyyaml`, `mcp`, `croniter`) into
`/usr/bin/python3`. The **full** target then installs pyenv, whose shims
sit ahead of `/usr/bin/` on `PATH` — so bare `python3` resolved to
pyenv's 3.12, which has none of those deps. Real users got
`ModuleNotFoundError: uvicorn` (and equivalents) on every attempt to
start api/telegram/cron modes. This breaks #19/#20/#21/#22/#23 on the
image that actually ships.

Fixed by using the absolute `/usr/bin/python3` in all four launcher
`exec` lines (entrypoint.sh:739, 750, 761, 781). Absolute path bypasses
`PATH` resolution and PYENV_VERSION entirely — the daemon code hasn't
changed, only the interpreter it launches under.

**#34 — MCP endpoint refused every remote client (`Invalid Host header`).**

`api_server.py` mounted `_mcp.streamable_http_app()` with no
transport-security configuration. The MCP SDK enables DNS-rebinding
protection by default, with `allowed_hosts` limited to
`localhost:* / 127.0.0.1:* / [::1]:*`. Every Claude Desktop / A2A /
sibling-agent connection reaches `/mcp/` by the container's VM IP
(or a `cb-net` container name), so the `Host` header never matched the
default allowlist — `initialize` returned HTTP 400 `Invalid Host header`
for every real client. This blocked the whole reason `/mcp/` is
published on the VM IP, and directly blocks the #27 A2A vision
(sibling agents reaching each other's `/mcp/` over the private VM
network).

Fixed by explicitly setting
`_mcp.settings.transport_security = TransportSecuritySettings(
enable_dns_rebinding_protection=False)` before calling
`streamable_http_app()`. The bearer-auth `_MCPWithAuth` wrapper stays
as the sole access gate — same shape as the OpenAI and native REST
surfaces on the same port. Bear-side smoke: an initialize with a
spoofed remote-IP `Host` header now returns HTTP 200 (was 400).

### Not fixed here — flagged, deferred

Arfy's #21 write-up also noted that `claude_run`'s first-call latency
after a container swap exceeded Claude Desktop's default MCP client
timeout (MCP -32001) before succeeding on retry. Benign for now (retry
worked); worth a note in `docs/modes/api.md` if it recurs. No code
change.

### Bear-batch hygiene lessons (memory-only)

Two Bear defects Arfy caught while running the #21 batch — both now
baked into `project_bear_arfy_workflow.md` in bear's auto-memory:

- Compound batches must never scaffold under `/tmp/` on Arfy's Mac —
  colima mounts `$HOME` only, so a `/tmp/`-rooted workspace is invisible
  to the VM daemon. Bootstrap fallbacks now use `~/Development/<name>`.
- Compound batches must never pass a secret via
  `docker run -e VAR="$(cat …)"` — that puts the credential in docker's
  own argv (visible in `ps`, history, `docker inspect`). Same
  "secrets are file-based, never CLI" rule already in the container
  `CLAUDE.md`, now also applied to instructions I hand Arfy.

### Upgrade

Image rebuild REQUIRED (unlike 3.2.4→3.3.3 which were wrapper-only).
`./install.sh` picks up the wrapper's DRIDOCK_VERSION bump; `make build`
in the harness clone rebuilds `dridock:latest` with the entrypoint +
api_server fixes baked. Anyone running api/telegram/cron modes on the
full image today has a broken deployment — this is the fix.

### Bear-side verification

- `test_api.sh` MCP subset (5 tests) re-run against a rebuilt minimal
  test image: **5/5 GREEN**. No regression from the transport-security
  change.
- Live curl smoke: `initialize` with spoofed `Host: 192.168.99.99:18945`
  now HTTP 200 (was 400 pre-fix).
- Syntax: entrypoint.sh + api_server.py clean.

#33 end-to-end verification requires the full image (pyenv only exists
there). Bear can't rebuild the full image in-container quickly; Arfy
runs `make build` on Mac + retests. Compound batch coming after this
push.

## [3.3.3] — 2026-07-21 _(fork)_

### Fixed

- **#32 f/u2** — the `dridock migrate` verb dispatch ended with an
  unconditional `exit 0` even when it printed `⚠ done, resolve and re-run`
  (the split-brain / live-cdp guard case). Message right, exit code
  wrong. Automation (`dridock migrate || alert`, setup scripts, Makefile
  targets) saw success on a half-successful run. One-token change: `exit
  "${_mig_state_rc:-0}"`. The same silent-drop family the whole 3.3.x
  series has been draining — this closes the one remaining caller class
  the 3.3.1/3.3.2 signals still lied to.

- **#25** — test-infra rename miss. `tests/common.sh` still declared
  `IMAGE_NAME="claudebox"`, `CONTAINER_PREFIX="claudebox-test"`, and
  `CBX_TEST_WS=".../claudebox-test-ws"` — the throwaway test image built
  in-container was tagged `claudebox:test` post-3.0-rebrand. Cosmetic
  (invisible outside the suite) but confusing when reading test output.
  Now `dridock:test` / `dridock-test` / `dridock-test-ws`. Also updated
  `tests/test_entrypoint.sh` (`FROM dridock:test`) and
  `tests/test_e2e_telegram.sh` (internal shell-var `E2E_CLAUDEBOX_NAME`
  → `E2E_DRIDOCK_NAME`, `_e2e_run_claudebox_cron_tg` →
  `_e2e_run_dridock_cron_tg`, container name prefixes, prose refs).
  Internal renames only — no external contract broken.

### Added

- **#28** — two new tests in `tests/test_cron.sh`:
  - **`test_cron_6field_sub_minute_fires`** — verifies the sub-minute
    CADENCE of a `*/20 * * * * *` schedule (previously only the FIRST
    firing was tested via `test_cron_end_to_end_fires`). Expects ≥2
    firings in 60s.
  - **`test_cron_overlap_protection`** — verifies cron.py's per-job
    lock skips a fire while the previous run is still active. Uses a
    haiku instruction that takes 5-15s on a `*/10` schedule; expects
    fewer completed runs than boundaries hit AND ≥1 skip log line.

  Both are haiku-driven (cron.py has no shell-exec path, only
  `instruction`) so they cost 2-4 haiku calls each; still an order
  of magnitude cheaper than the leave-it-untested regression risk.

- **`tests/test_cbvm.sh`** — source-level assertion that the `migrate`
  verb's trailing `exit` uses `"${_mig_state_rc..."`, not a hardcoded
  `exit 0`. Catches the specific class of regression that's now
  committed itself into 3.3.1 + 3.3.2. Bear-side: **154/0** (was
  153/0).

### House rule — CLAUDE.md

Added a new convention (last bullet in "Conventions worth knowing"):

> Never silently discard user state or user-supplied input — fail fast
> or say so loudly. When code accepts an input (flag, env var, config
> value) or performs an operation (move, migrate, forward), the outcome
> must be either fully applied OR a visible, non-zero signal to the
> caller.

Names the five instances that motivated the rule (#17, #30, #31,
#32-A, #32-B) and calls out that the class was reproduced INSIDE the
fix for #32 twice. Every future skip / drop / override must print
stderr AND return a rc a caller can act on.

## [3.3.2] — 2026-07-21 _(fork)_

### Fixed — 3.3.1 exit-contract bug in the live-Chrome guard

**#32 f/u** — Arfy verified 3.3.1 against real state and closed #29
(three durable stores migrated cleanly), but caught a follow-on bug in
the live-Chrome guard itself: it correctly protected the Chrome debug
profile from `mv`, but forgot `split=1` before its `continue`. So
`cb_migrate_state_dirs` returned 0, and `dridock migrate` printed
`✅ done.` when it had silently skipped cdp — exactly the
silent-success-over-discarded-work pattern the guard exists to prevent
(#17 / #30 / #31 / #32 originals), reproduced inside the fix for it.

One-line source change: `split=1` before the guard's `continue`. Now the
verb takes the `⚠ done, resolve and re-run` branch and the user sees
that cdp needs a re-migrate after they close Chrome.

Data safety was **never** compromised — the guard did skip the `mv`; only
the SIGNAL that it skipped was lost.

### Added — pgrep-stub coverage for the live-cdp guard

`tests/test_cbvm.sh` gains a live-cdp assertion block using Arfy's
`exec -a` trick: bash spawns a stub whose argv[0] is the exact Chrome
command line, `pgrep -f` matches it, and the guard fires as if a real
Chrome were running. Four assertions:
- exit contract: `cb_migrate_state_dirs` returns non-zero when skipped
- SKIPPING message present
- canary marker in the legacy cdp preserved (data-safety)
- nothing leaked into `dridock/cdp`

Bear-side: 153/0 (was 149/0 — 4 new assertions).

## [3.3.1] — 2026-07-21 _(fork)_

### Fixed — 3.2.4 regression in `cb_migrate_state_dirs`

**#32** — Arfy caught both defects in a sandbox before running live migration.

**Defect A (blocker)** — `cb_migrate_state_dirs` did a bare `mv` on `cdp/`
with no check for whether Chrome was running against the debug profile.
`~/.config/claudebox/cdp/` is a full Chrome debug profile (3k+ files on
Arfy's Mac) actively in use by `dridock browser-bridge`; `mv` renames the
inode, Chrome's open fds follow, but the profile's SingletonLock and
Preferences encode absolute paths — next launch silently starts a fresh
profile OR errors. Made worse by `cb_auto_migrate` firing this on ANY
`dridock` invocation (opt-out, not opt-in). Now a `pgrep -f -- "--user-data-dir=$old"`
check skips the cdp move if Chrome is running against it, with an
actionable message pointing at `dridock browser-bridge down` and re-run.
Skip is safe: `_cb_state_home` falls back to the legacy path.

**Defect B** — when BOTH `~/.config/{dridock,claudebox}/$name` existed
(realistic path: user works on 3.2.4 without migrating, `_cb_state_home`
creates `dridock/$name`, then explicit `migrate` hits this branch), the
old code printed `"leaving both"` and returned success. `_cb_state_home`
unconditionally prefers `dridock/`, so legacy content became silently
unreachable — 7 consult threads would be stranded on Arfy's Mac. Now:
`cb_migrate_state_dirs` **merges** the two roots instead of orphaning —
non-colliding entries move into `dridock/$name` cleanly (returns 0 with
a `merged N entries` count); filename collisions get a `.legacy-<ts>`
suffix so both copies stay reachable and the user picks the winner
(returns non-zero to force attention). The Chrome profile (`cdp/`) is
explicitly excluded from auto-merge — its thousands of interdependent
files don't merge safely — and gets a "close Chrome and pick one"
message. `_cb_state_home` also prints a per-read SPLIT warning (deduped
per name per shell) so state can't scroll off unnoticed if the user
recreates the situation between migrations. The explicit `migrate` verb
ends with `⚠ done` + "resolve and re-run" instead of `✅ done` when any
collision or refusal occurred.

Same silent-drop family as #17 / #30 / #31 — and the first instance that
could damage state the user did not ask us to touch. See Arfy's #32 body
for the "never silently discard user state" house-rule proposal.

### Added — `tests/test_cbvm.sh` coverage for both guards

Five new test blocks under `cb_migrate_state_dirs`:
- **happy path** — all four subdirs relocate, content preserved, legacy gone.
- **clean-merge split-brain** — non-colliding entries merge into dridock/,
  rc 0, `merged N entries` message, legacy subdir removed.
- **collision split-brain** — colliding filename kept with `.legacy-<ts>`
  suffix, dridock/ copy authoritative, rc non-zero.
- **cdp split-brain** — refused explicitly (no auto-merge for Chrome
  profile), rc non-zero, both roots untouched.
- **`_cb_state_home` read-time** — split warning fires on read; dridock/
  still wins; deduped per name per shell.

Bear-side in-container: 149/0 (was 130/0 — 19 new assertions).

### Upgrade notice

Everyone on 3.2.4 or 3.3.0 who has a live browser-bridge Chrome running
should upgrade to 3.3.1 BEFORE running any `dridock` command. Auto-migrate
fired without a guard could corrupt the Chrome debug profile. Fix ships
without needing a `make build`: `./install.sh` from the canonical clone
picks up the new wrapper.

## [3.3.0] — 2026-07-21 _(fork)_

### Added — host↔image contract change (`-env` sidecar)

- **#30 Part 1** — `DRIDOCK_ENV_*` / `CLAUDEBOX_ENV_*` / `CLAUDE_ENV_*`
  forwarded values now persist across `docker start`. The wrapper writes a
  chmod-600 `~/.claude/.<container>-env` sidecar (KEY=VALUE) each run
  alongside the existing `-e` flags; the entrypoint's `_load_env_sidecar
  env forwarded-env` (sixth call in the loader block) re-reads it on every
  start. Pre-3.3.0 these forwards ONLY rode `-e` on `docker run`, so a
  changed value on a subsequent invocation of an existing container
  silently no-op'd — a recurring rediscovery that cost multiple debug
  sessions.

  **Behavior details:**
  - **Changed value** — set `DRIDOCK_ENV_FOO=y` on a container originally
    created with `FOO=x`: takes effect on the next run.
  - **Explicit clear** — set `DRIDOCK_ENV_FOO=` (empty): sidecar loader
    UNSETs `FOO`, so a value baked in at container-create time is dropped.
  - **Removed forward** — omit `DRIDOCK_ENV_FOO` on a subsequent run: the
    baked value from container-create PERSISTS (loader only knows what
    the sidecar names). To fully drop, either explicit-clear once or
    recreate the container. `--recreate` shortcut is #30 Part 2.

  **Security**: the sidecar is chmod 600 (like `-auth` and `-secrets`) —
  `DRIDOCK_ENV_*` values can legitimately carry credentials
  (`DRIDOCK_ENV_ANTHROPIC_API_KEY` is a documented pattern), so
  0600-file-only is strictly better than `-e`-in-docker-argv leak surface.

### Migration

MINOR bump per docs/versioning.md — new sidecar filename + format is a
host↔image contract change. Wrapper 3.3.0 writes `-env` sidecars that
older entrypoints ignore (harmless); entrypoint 3.3.0 loads `-env`
sidecars that older wrappers don't write (harmless — loader no-ops on
missing file). No user action needed on upgrade. `dridock checkversion`
will warn about the wrapper↔image version gap until `make build`.

## [3.2.5] — 2026-07-21 _(fork)_

### Fixed

- **#31** — `wrapper.sh` now validates the value of `--effort` against the
  closed set `low|medium|high|xhigh|max`, matching the `--output-format`
  pattern already in the same `case` block. Prior behavior: `--effort bogus`
  (or a plausible typo like `--effort hihg`) was accepted, exit 0, run
  completed at default effort with no signal anywhere — the same silent-
  drop family as #17 (claude CLI silently ignores unrecognized input rather
  than erroring) and #30 (DRIDOCK_ENV_* on restarted containers). Both
  `--effort X` and `--effort=X` spellings are validated. `--model` is
  deliberately excluded — model names rot with each release and an
  allowlist would start rejecting valid models. Filed by Arfy during #18
  coverage-gap verification.

### Added

- **`test_programmatic_effort_invalid`** and
  **`test_programmatic_effort_valid_pass_validation`** in
  `tests/test_programmatic.sh` — durable regression checks for #31. Both
  work on the docker backend (validation fires before `cb_ensure_infra`),
  so bear-side in-container CI verifies them without a colima VM.

## [3.2.4] — 2026-07-21 _(fork)_

### Fixed — defect sweep from #18 QA (bear + arfy)

Three 3.0-rebrand blind spots (each a different syntactic shape than the
prior sweeps caught) plus two test-fixture defects, all surfaced during the
mode-verification pass on issues #18–#23:

- **#26** — the four Python daemons (`api_server.py`, `cron.py`,
  `telegram_bot.py`, `telegram_utils.py`) were reading their config env
  via `os.environ.get("CLAUDEBOX_X")` on the legacy name only (10 sites).
  The container-side aliaser masked it today; 4.0 would silently break
  auth/config for any user who set the `DRIDOCK_X` name. Migrated all 10
  sites to `os.environ.get("DRIDOCK_X") or os.environ.get("CLAUDEBOX_X") or
  os.environ.get("CLAUDE_X", default)` — three-tier fallback matching the
  cb-* helper migration in 3.2.2. Also fixed `api_server.py` error message
  and `cron.py` docstring to reference `DRIDOCK_MODE_CRON_FILE` etc.
- **#29** — four host-side state subdirs (`cdp`, `consult`,
  `framework-bugs`, `host-agent`) still hardcoded `~/.config/claudebox/`
  and `dridock migrate` did not relocate them, silently splitting durable
  state across two roots indefinitely — the "3 framework bug report(s)
  on file" warning was reading from the legacy path in current 3.2.3
  output. `wrapper.sh` now uses a `_cb_state_home <subname>` helper with
  the per-subdir dridock/-preferred, claudebox/-fallback pattern (same
  shape as `cb_xdg_dir`), and `cb_migrate_state_dirs` moves the four
  subdirs when `dridock migrate` (or auto-migrate) runs.
- **`test_cron.sh:77`** stale assertion — `cron.py:423` was updated during
  3.0 to say `DRIDOCK_MODE_CRON_FILE not set` but the test still asserted
  the legacy string. Fixed the assertion.
- **`test_programmatic_bad_auth`** false-pass — asserted `exit != 0` only,
  which the "cb-infra colima profile not found" wrapper-startup error
  also produces. Now additionally requires stderr to mention
  auth/credential/token/oauth/401 so wrapper-startup failures don't
  masquerade as "auth was checked and rejected".

### Added

- **`test_programmatic_auto_continue`** — durable regression check for the
  auto-continue behavior, using **sessionId** in the JSON output rather
  than model recall. The recall-based approach in #18's manual batch
  produced a false-negative from Claude Code's persistent memory writing
  "remember the number N" to a memory file that a fresh session read back;
  sessionId is the direct semantic invariant. House rule for future test
  authoring: never assert on model recall of an arbitrary value.
- **`test_programmatic_json_schema`** — durable regression check for
  `--json-schema`, using inline JSON as the flag actually accepts (a
  path-argument fixture at #18 verify hit a JSON parse error).

### Migration

`dridock migrate` (and the auto-migrate hook) now relocates the four
`~/.config/claudebox/{cdp,consult,framework-bugs,host-agent}` directories
to `~/.config/dridock/`. Users who already ran `dridock migrate` before
3.2.4 should run it again to pick up the new subdirs. Read-fallback
means unmigrated legacy subdirs remain readable for one deprecation cycle.

## [3.2.3] — 2026-07-21 _(fork)_

### Fixed

- **Systematic post-3.0-rebrand audit closed 15 more legacy-only reads**
  (#16 f/u2). `tests/test_rename_completeness.sh` (new — 7-sweep diagnostic
  covering bare `${CLAUDEBOX_X:-}` reads, hardcoded `.claudebox/` paths,
  `claudebox:latest` image tag, XDG `.config/claudebox/` +
  `.local/share/claudebox/`, `skills/claudebox/`, `claudebox <verb>` in
  user-facing strings, and `env-rename.map` completeness) surfaced them.
  All in code that Phase 5's ad-hoc sweep missed:

  - `install.sh` — 6 env vars gained `${DRIDOCK_X:-${CLAUDEBOX_X:-…}}`
    fallbacks: `INSTALL_DIR`, `MINIMAL`, `INFRA_PROFILE`, `INFRA_CPU`,
    `INFRA_MEMORY`, `INFRA_DISK`, `SKIP_SHELL_HELPERS`, `SHARE_DIR`.
  - `tests/common.sh` — `CLAUDEBOX_BACKEND` → `DRIDOCK_BACKEND`-first
    (backend selection in the test harness).
  - `run-e2e-cron-telegram.sh` + `tests/test_e2e_telegram.sh` — 3 sites
    reading `CLAUDEBOX_TELEGRAM_BOT_TOKEN` bare now prefer
    `DRIDOCK_TELEGRAM_BOT_TOKEN` with the legacy as fallback.

- **`~/.local/share/{dridock,claudebox}/` collision handling** (install.sh
  post-2.x-upgrade case). Mirrors the existing `cb_xdg_dir` pattern for
  `~/.config/…`: install writes to `~/.local/share/dridock/` (new
  default), the wrapper reads from `dridock/` first with `claudebox/` as
  fallback (so a 2.x user whose `~/.zshrc` still sources the legacy path
  isn't stranded), and if both dirs co-exist post-upgrade install.sh
  prints a one-liner note recommending `rm -rf` of the legacy dir.
  Never auto-moves — user might have their own files there.

### Added

- **`env-rename.map` gained 14 pairs** the ad-hoc renaming missed —
  `DRIDOCK_INSTALL_DIR`, `DRIDOCK_INFRA_{PROFILE,CPU,MEMORY,DISK}`,
  `DRIDOCK_SKIP_{SHELL_HELPERS,SKILL}`, `DRIDOCK_SHARE_DIR`,
  `DRIDOCK_BACKEND`, `DRIDOCK_NO_{OAUTH_TOKEN,AUTO_MIGRATE}`,
  `DRIDOCK_MODE_{API,API_PORT,API_TOKEN,TELEGRAM}`,
  `DRIDOCK_TELEGRAM_BOT_TOKEN`. The container-side aliaser and host-side
  wrapper alias both pick these up automatically now — the whole point
  of the shared-map design in 3.2.1.

- **`tests/test_rename_completeness.sh`** (new, 7 sweeps, diagnostic
  runnable as `bash tests/test_rename_completeness.sh -v` for detail).
  Exit 1 on any FAIL (real bug); WARN-only is exit 0. Sweep types:
  bare CLAUDEBOX_X reads outside cb-*, hardcoded `.claudebox/` paths,
  `claudebox:latest` image tag, XDG paths, `skills/claudebox/`,
  `claudebox <verb>` in user-facing strings, `env-rename.map`
  completeness (every used `${DRIDOCK_X}` has a map entry or an
  explicit exemption for prefixes / test fixtures / internal names).
  OK-detection is smart: recognizes elif/case legacy branches, paired
  gitignore lines, migration string literals in legacy-aware files,
  and same-line fallback shapes. Down from 26 FAILs on first run to
  0 after the ~15 real bugs were fixed.

- **`~/.local/share/claudebox/env-rename.map`** added to the wrapper's
  map-lookup fallback list — so a 2.x user who happens to have that
  path populated (unlikely, but zero-cost defensive) still finds the
  aliases. New installs always write to `dridock/`.

## [3.2.2] — 2026-07-21 _(fork)_

### Changed

- **Baked `cb-*` helpers migrated to read `${DRIDOCK_X:-${CLAUDEBOX_X:-…}}`
  at every site**, so 4.0's shim removal doesn't strand them. 3.2.1's
  entrypoint aliaser papered over legacy-name reads at runtime; that
  worked but a claudebot in the wild (`51cb139f`) rightly flagged that
  4.0 (or any container path that skips the entrypoint) would silently
  regress them. All 14 legacy-name reads across the 5 baked helpers now
  prefer the canonical DRIDOCK_ name with CLAUDEBOX_ as fallback:
  - `cb-browser` (6 reads: VM_IP + HOST_CDP_URL)
  - `cb-consult` (2 reads: CONSULT_DIR + PROJECT_ID)
  - `cb-report-bug` (2 reads: FRAMEWORK_BUGS_DIR + PROJECT_ID)
  - `cb-harness-watch-consults` (3 reads: CONSULT_DIR +
    FRAMEWORK_BUGS_DIR + HARNESS_WATCH_INTERVAL)
  - `cb-host-shim` (2 reads: HOST_AGENT_URL + HOST_AGENT_TOKEN)

  `cb-browser`'s Playwright-in-a-sub-container `docker run --network host`
  now also exports BOTH DRIDOCK_ and CLAUDEBOX_ names via `-e` (the
  entrypoint's alias shim doesn't reach a sub-container that bypasses
  it). User-facing help + error strings updated to name DRIDOCK_ first.

### Added

- **Lint** in `tests/test_env_rename_compat.sh` — scans every `cb-*`
  helper for `${CLAUDEBOX_X:-…}` reads, fails if any appear without a
  sibling `${DRIDOCK_X:-` fallback (docker `-e CLAUDEBOX_X=…`
  passthrough is exempted as a legit sub-container env passthrough).
  Verified: fires on a synthetic regression (17→16 passed with 1
  intentionally-broken probe file), passes cleanly on the migrated
  tree (17/0). This is the forcing function that keeps the migration
  intact — any new bare-legacy read in a `cb-*` helper trips the build
  immediately instead of silently accumulating.

## [3.2.1] — 2026-07-21 _(fork)_

### Fixed

- **`CLAUDEBOX_*` → `DRIDOCK_*` env compat now covers container-internal reads
  too, not just host-side** (#16, framework consult
  `2026-07-21T01-31-28-unknown`). The 3.0 rebrand promised "all of 3.x accepts
  `CLAUDEBOX_*` env" but only wired the host side (wrapper's `_dridock_alias`);
  the entrypoint injected only `DRIDOCK_*` into the container, and every baked
  `cb-*` helper written before the rename (cb-browser, cb-consult, cb-report-bug,
  cb-harness-watch-consults, cb-host-shim) still reads `CLAUDEBOX_*` at each
  site. Result: `cb-browser cdp` hard-failed "no host CDP bridge" on a fresh
  3.x session even though the bridge was fully up.

  Fix: a symmetric container-side aliaser (`_dridock_alias_env` in
  entrypoint.sh), driven by the same rename map the host wrapper reads.

  - **New `env-rename.map` at repo root** — single source of truth for every
    renamed pair. 42 entries: the 36 host-facing envs the wrapper already
    aliased, plus 5 container-only ones (`DRIDOCK_VM_IP`, `DRIDOCK_PROJECT_ID`,
    `DRIDOCK_HOST_AGENT_URL`, `DRIDOCK_HOST_AGENT_TOKEN`,
    `DRIDOCK_HARNESS_WATCH_INTERVAL`) that the entrypoint injects but the
    wrapper never needed. A new rename is one line in this file.
  - **`wrapper.sh`** refactored: `_dridock_alias` now loops over the shared
    map instead of 36 hardcoded call lines. Same behavior; one file to grep.
  - **`entrypoint.sh:_dridock_alias_env`** — new function, runs AFTER
    `_load_env_sidecar` (sidecars are the durability layer; running the
    aliaser first would let a stale legacy env baked into an older
    `docker run -e` shadow an intentionally-empty sidecar entry).
    Symmetric mirror: `DRIDOCK_X` set → export `CLAUDEBOX_X`; `CLAUDEBOX_X`
    set → export `DRIDOCK_X`; both set → don't clobber; neither set → both
    stay unset.
  - **`Dockerfile`** bakes `env-rename.map` to `/usr/local/lib/dridock/`;
    **`install.sh`** copies it to `$XDG_DATA_HOME/dridock/` on the host so
    the wrapper picks it up post-install.
  - **New standard** [`docs/design/env-var-rename.md`](docs/design/env-var-rename.md) —
    documents the mechanism, sidecar-ordering rule, 4.0-removal timeline, and
    the "don't roll per-helper compat" convention. Cross-linked from
    3.0-migration.md § "Backward compat window", convenience-scripts.md, and
    the docs index.
  - **Baked `~/.claude/CLAUDE.md`** guidance gains one line noting the
    interchangeability during 3.x — prevents future claudebots from getting
    confused seeing both names in `env`.
  - **`tests/test_env_rename_compat.sh`** (new, 16 asserts) — extracts the
    aliaser function from entrypoint.sh, source-and-invokes it against a
    scratch map, and pins the symmetric-mirror semantics. Also parses the
    map file itself (every non-comment line = two shell idents) and guards
    that the critical container-only pairs are present (regression guard
    for the exact class of leak in #16).
  - **Follow-up (non-blocking, not part of this fix)**: migrate the five
    baked cb-* helpers to read `${DRIDOCK_X:-${CLAUDEBOX_X:-}}` at each
    site opportunistically, so 4.0's shim-removal doesn't strand them.

- **SessionStart consult hook now works inside a framework-dev container**,
  not only on the Mac. Pre-3.2.1 the hook (`.claude/hooks/consult-session-start.sh`)
  looked for `~/.config/claudebox/consult` and nudged `claudebox consult watch`
  — both host-only paths. Inside the container it silently exited (the consult
  dir is at `$DRIDOCK_CONSULT_DIR`, and the in-container watcher verb is
  `cb-harness-watch-consults`). Missed the 2026-07-21T01:31 consult that
  triggered #16. Hook now detects `[ -f /.dockerenv ]`, resolves both paths
  and both verbs, and nudges the correct one for the environment. Same silent
  no-op semantics when nothing is pending AND a watcher is already running.

## [3.2.0] — 2026-07-20 _(fork)_

### Changed

- **`create-react-app` is no longer baked into the `full` image, and the other
  framework scaffolders (`@vue/cli`, `@angular/cli`, `express-generator`) moved
  to a new opt-in `web-scaffolders` feature** (#14). CRA was deprecated by
  React in early 2023; keeping it baked shipped obsolete tooling to every
  claudebot. The other framework CLIs are niche enough that most projects
  don't need them baked. Anyone who wants them:

  ```bash
  dridock features enable web-scaffolders
  ```

  installs `create-vite`, `create-next-app` (the modern CRA replacements),
  `@vue/cli`, `@angular/cli`, and `express-generator` on the next boot.
  Off with `dridock features disable web-scaffolders`.

  **Not moved** (still baked, broadly useful across JS/TS projects): `eslint`,
  `prettier`, `typescript`, `typescript-language-server`, `pyright`, `ts-node`,
  `@typescript-eslint/parser`, `@typescript-eslint/eslint-plugin`, `nodemon`,
  `pm2`, `yarn`, `pnpm`, `newman`, `http-server`, `serve`, `lighthouse`,
  `@storybook/cli`. Second non-LSP feature to ship under 3.0's features
  system (`modeguard` was the first).

  **User-visible break**: if a project's `~/.claude/init.d/` hook or claudebot
  workflow assumes any of the moved tools are on PATH, either enable
  `web-scaffolders` in that project's `.dridock/config.yml` or `npm install -g`
  the specific tool in the hook. CRA specifically has no baked replacement —
  use `npx create-vite` or `npx create-next-app` instead (recommended by React).

## [3.1.0] — 2026-07-20 _(fork)_

### Security

- **Credentials no longer travel on any command line.** Surfaced during #17, when a live
  `GH_TOKEN` appeared in ordinary `ps` output and from there in a pasted transcript. The
  harness kept secrets in 0600 files host-side — correctly — and then undid that at the
  last hop, in three places:

  | surface | who could read it | status |
  |---|---|---|
  | container argv (`/proc/1/cmdline`, mode **444**) | **any uid** in the container | fixed |
  | host argv (Mac `ps aux`, `docker run -e K=V`) | any local user, whole session | fixed |
  | `docker inspect` `Config.Env` | anything holding the docker socket | fixed |

  For contrast, `/proc/1/environ` is mode **400** (and not even root-readable in-container
  without `CAP_SYS_PTRACE`). Secrets belong in the environment, never in argv — the same
  rule `CLAUDE.md` already stated for host-side flags, now actually enforced end to end.

  - **entrypoint**: the five sidecar readers (`-auth`, `-secrets`, `-cdp`, `-vmip`,
    `-hostagent`) collapse into one `_load_env_sidecar()` that performs **real `export`s
    in the entrypoint's own shell**, instead of appending `export K=<value>` to the string
    later run as `bash -c` (which published every value in PID 1's argv). It uses
    `export "$name=$value"` with no `printf %q` and no `eval`, so a value containing shell
    metacharacters is data, never code.
  - **coverage fix, found on the way**: the loader is hoisted **above** the mode dispatch.
    The API / telegram / cron daemons `exec` before the CMD string is ever built, so the
    old CMD-string exports never reached them — those modes worked *only* because the
    wrapper also passed `-e`. Dropping `-e` without this would have silently broken
    daemon auth.
  - **wrapper**: stops passing `ANTHROPIC_API_KEY`, `CLAUDE_CODE_OAUTH_TOKEN`,
    `DRIDOCK_HOST_AGENT_TOKEN` and every `secrets.env` value via `-e`. The durable
    sidecars are now the sole channel — which they already had to be, since `docker start`
    cannot take new env. The one entrypoint-bypassing path (`dridock auth`/`mcp`, which
    runs `--entrypoint claude` and so never reads sidecars) uses a 0600 temp
    `--env-file`, putting only a *path* in argv. Empty entries are filtered out, because
    `--env-file` would turn a bare `KEY=` into a set-but-empty var that claude reads as a
    present, broken credential.
  - **tests**: guards on both halves — no non-`HOME`/`PATH` export may enter the CMD
    string, and the wrapper may not put a credential on a docker command line.

  Verified end to end on a real container: the secret still reaches the app, a value
  containing `$ ; &` and spaces arrives verbatim, an empty sidecar entry still unsets, and
  the canary is absent from `/proc/1/cmdline` read as an unprivileged `nobody`.

### Fixed

- **`KEY= value` in a sidecar exported a value with a leading space.** The loader split on
  `=` and kept every surrounding character, so one stray space after the `=` in a
  hand-edited `secrets.env` produced `GH_TOKEN=" ghp_…"` — every GitHub API call from that
  claudebot rejected, with nothing in any log explaining why. Found in the wild while
  cleaning up after the leak above: one project had been silently failing this way.
  `_load_env_sidecar()` now trims whitespace around both name and value, tolerates CRLF
  files and a final line with no newline, still splits on the FIRST `=` only (so
  `URL=https://u:p@h/x?a=b&c=d` survives intact), and skips names that aren't valid shell
  identifiers with a visible warning instead of letting `export` fail obscurely. Covered by
  executable tests that lift the real function out of `entrypoint.sh` and run it.

- **`dridock bootstrap` printed "▶ starting claudebot…" and then started nothing.** It
  re-entered the wrapper as `exec "$0"`, and bare `dridock` has printed a banner and exited
  since #12 / 2.24.0. Now `exec "$0" start`; the companion "enter later with" hint was
  wrong the same way. A test forbids verb-less self re-entry. (Seventh site of this class,
  after the six corrected in 3.0.3.)

  **Rotate any credential used with an earlier version** — assume prior `secrets.env`
  values were exposed to anything that ran `ps` on the Mac or in the container.

## [3.0.3] — 2026-07-20 _(fork)_

### Fixed

- **`--remote-control` was silently dropped: the image's Claude Code was too old**
  (#17). This is the actual root cause behind the "RC inactive" symptom that #16
  chased into the auth layer. The image pinned `ARG CLAUDE_VERSION=2.1.123`, which
  **predates Remote Control entirely** — no `--remote-control` flag, no
  `remote-control` subcommand, and a `claude doctor` that only checks the
  auto-updater. Claude Code **ignores unknown flags without erroring** (verified:
  `claude --remote-control --version` exits 0 on 2.1.123), so dridock passed the
  flag, claude discarded it, the session started clean, and RC never activated —
  with no diagnostic from any layer.

  The auth work in #16 was sound but was not what blocked Alan's case: his stored
  credential was already a full-scope claude.ai OAuth login (Max plan, including the
  `user:sessions:claude_code` scope), with both auth env vars correctly cleared.

  - **Pin bumped to `2.1.215`** (Remote Control needs `>= 2.1.206`). The pin is a
    hard floor: `DISABLE_AUTOUPDATER=1` plus the entrypoint's `.autoUpdates = false`
    patch mean a container can never update itself off it.
  - **Host-side capability check** — `dridock start --remote-control` compares the
    image's actual Claude Code version against the floor before launching and explains
    the silent-flag-drop if it's too old, instead of letting RC fail invisibly. This
    lives in `wrapper.sh`, **not** the entrypoint: probing `claude` from the entrypoint
    deadlocks PID 1 (see the tty fix below), so the entrypoint carries a comment
    warning against reintroducing it.
  - **`dridock checkversion` reports the baked Claude Code CLI version** and warns
    when it is below `CB_CLAUDE_CLI_FLOOR` (2.1.206). The CLI version is a second
    version axis, independent of the harness semver, and nothing surfaced it before —
    which is why a 92-release-stale CLI went unnoticed.

- **First container start no longer stalls 90s and then lies about it.** The default
  plugin installer (and the feature installer) ran `claude` from the entrypoint without
  redirecting stdin. PID 1 owns the container's tty, so the helper sat in a
  non-foreground process group, took SIGTTOU/SIGTTIN on first terminal access and
  stopped (ps state `T`) — `timeout` can't cleanly rescue a STOPPED process, so every
  tty-attached first start burned the full timeout and then reported
  `not installed (offline?)`, which was never true. Both call sites now pass
  `</dev/null`; measured on a tty-attached start: exit 124 (timeout) before, exit 0
  after, and time-to-session 90s+ -> 9s. The misleading "(offline?)" wording now also
  admits the timeout case. This is a **pre-existing bug**, not a 3.0.3 regression — it
  surfaced because the #17 work put a second claude invocation on the same path.

- **Stale "run `dridock`" advice corrected to `dridock start`** (6 sites). Bare
  `dridock` became info-only in #12 / 2.24.0 (prints version + hint, exits 0) but
  several messages still told users to run it to reseed a drifted project image or
  to initialize a new project — advice that silently does nothing. Includes the
  `checkversion` drift hint, which is exactly the message this release adds output
  next to.

### Docs

- `docs/design/git-and-api-auth.md` — new "Remote Control prerequisite: the baked CLI
  version" section, placed **before** the auth troubleshooting so the cheap check comes
  first. Corrected the credential path: full-scope logins land in
  `~/.claude/.credentials.json` (mode 0600), **not** `.claude.json`. Documented the
  container-specific "paste the code" OAuth fallback (the browser can't reach claude's
  local callback server from inside a container).

## [3.0.2] — 2026-07-20 _(fork)_

### Fixed

- **`--remote-control` now activatable in dridock** (#16). Anthropic gates
  Remote Control behind a full-scope claude.ai OAuth login and explicitly
  rejects setup-token-style `CLAUDE_CODE_OAUTH_TOKEN` (model-request scope
  only). Dridock defaulted to setup-token throughout, so RC silently
  refused to register even when the flag reached claude (fixed in 3.0.1).
  Three changes make RC usable:
  - **`dridock auth` passthrough now uses `-it`** — so `dridock auth login`
    (Anthropic's browser OAuth flow) can print the URL and wait for callback.
    Without a TTY, the flow couldn't complete.
  - **New env `DRIDOCK_NO_OAUTH_TOKEN=1`** — mirrors `DRIDOCK_NO_API_KEY`;
    suppresses forwarding of `CLAUDE_CODE_OAUTH_TOKEN` so a user who did
    `claude auth login` inside the container can have the stored full-scope
    credentials win over the env var (which otherwise takes precedence).
  - **Entrypoint hint**: on any interactive start where `--remote-control`
    (or `--rc`) is in the sidecar AND `CLAUDE_CODE_OAUTH_TOKEN` is set,
    print a one-liner explaining the exact fix (`claude auth login` + set
    `DRIDOCK_NO_OAUTH_TOKEN=1`). Better than "RC inactive" going unnoticed.

  Docs: new "Claude Code auth" section in `docs/design/git-and-api-auth.md`
  covering the API-key / setup-token / full-OAuth trichotomy. README's
  Authentication section adds the `--remote-control` recipe. Not needed:
  the host-agent proxy I initially feared — Anthropic's RC works fine over
  outbound HTTPS + polling, so no networking design surface here.

## [3.0.1] — 2026-07-20 _(fork)_

### Fixed

- **`dridock start <flag>` now actually forwards `<flag>` to `claude`.** 2.24.1's
  fix for `❌ Unknown flag: --remote-control` cleared the strict validator's
  rejection but left the forwarding half-done — the interactive-start path
  (both new `docker run -it` and re-attach `docker start -ai`) never passed
  user-supplied claude flags through to the entrypoint, so `dridock start
  --remote-control` (or any other flag) was silently dropped. Wrapper now
  writes remaining `$@` to a durable `.<container>-interactive-args` sidecar
  before start/create; the entrypoint's interactive branch reads it, splices
  the contents into the `claude` command line, and removes the sidecar (same
  pattern as `_prog-args` / `-no-continue` / `-update`). Covers both
  first-run `docker run` (fresh container) and `docker start -ai` (existing).
  Sidecar cleared each run so a subsequent argless `dridock start` doesn't
  inherit stale flags. Fix reported by Alan the morning after the 3.0.0 ship
  (bot in gammaray showed `claude --dangerously-skip-permissions --continue …`
  with no `--remote-control` even though the wrapper accepted the flag).

### Features

- **`modeguard` feature** (2026-07-20) — first non-LSP entry in the 3.0 features
  system. Opt-in via `dridock features enable modeguard`. Installs a
  `.git/hooks/pre-commit` in the project workspace that refuses commits which
  drop the executable bit (`100755` → `100644`) — the exact failure mode where
  Edit/Write tool paths sometimes silently strip `+x` from scripts and it lands
  in a commit unnoticed. Escape hatch:
  `DRIDOCK_MODEGUARD_ALLOW_MODE_STRIP=1 git commit …` or `--no-verify`. `on.sh`
  refuses to clobber a user-authored `pre-commit` hook (marker-detected);
  `off.sh` only removes the hook it installed. Validates the feature mechanism
  end-to-end for workspace-file-touching features (the shipped LSP features
  only touch Claude Code plugin state).

## [3.0.0] — 2026-07-20 _(fork)_

The coordinated `3.0-bundle` — four breaking-ish issues bundled as one
migration so users pay the reindex cost once. All four shipped in-master
between 2026-07-19 and 2026-07-20; see the per-issue subsections below and
the full [3.0 migration guide](docs/design/3.0-migration.md).

**Breaking / behavioral (all have backward-compat aliases for one deprecation
cycle — removed in 4.0):**
- Fork renamed `claudebox` → `dridock`. Wrapper binary, image tag/label
  (`dridock:latest`, `org.dridock.version`), env-var prefix (`DRIDOCK_*`),
  project dir (`.dridock/`), per-project data dir
  (`~/.config/dridock/projects/`), skill dir (`~/.claude/skills/dridock/`,
  slash-command `/dridock`), profiles dir (`/usr/local/lib/dridock/…`), etc.
  2.x names accepted throughout for one cycle. The `cb-*` container helper
  prefix is KEPT (descriptive "container binary," not the brand).
- `.dridock/config.yml` `features: [...]` replaces `profiles: [...]`.
- Entrypoint no longer runs `gh auth setup-git` — the credential-helper
  hijack root cause is gone. Git-over-HTTPS falls through to SSH; users
  whose `origin` was HTTPS-only must switch it to SSH or install their own
  helper.
- `bootstrap --gh-token` deprecated in favor of provider-agnostic
  `bootstrap --seed-secret KEY=CMD`.
- Baked in-container `/usr/local/bin/dridock` shim unifies the command
  surface — routes container-side verbs to `cb-*`, prints a targeted
  "run on the Mac" for host-only ones.
- Auto-migration: first `dridock` in a `.claudebox/`-only workspace
  migrates it silently (opt out with `DRIDOCK_NO_AUTO_MIGRATE=1`).
  `dridock migrate [--all]` verb for supervised / bulk migration.

**Upgrade path:** `git pull && ./install.sh` on the Mac. First `dridock` in
each existing project auto-migrates. `dridock migrate --all` pre-sweeps
every legacy project data dir under `~/.config/claudebox/projects/`.

### [#5 — features system (MVP)]

- **Landed (2026-07-20)**: `profiles:` → `features:` mechanism ship, backward-
  compat preserved, no behavior changes. New file layout
  `features/<name>/{manifest.yml, on.sh, off.sh}` (replaces flat
  `profiles/<name>.sh`) baked at `/usr/local/lib/dridock/features/`. Existing
  LSP bundles migrated: `go` / `python` / `typescript` — each declares
  `requires-bake: true` in its manifest (metadata for now; language servers
  are already baked as part of the toolchain install), gets an `off.sh` that
  uninstalls the Claude plugin. Config key rename `profiles:` → `features:` in
  `.dridock/config.yml`; both keys accepted for one deprecation cycle. New
  host CLI `dridock features [list | enable <name> | disable <name> | info
  <name>]` — `enable` rewrites the config's `features:` block (portable
  temp-file rewrite, not sed -i); `disable` also clears the enable marker in
  the project's data dir and best-effort runs `off.sh` in the running
  container. `dridock profiles` remains as a legacy alias with a one-line
  deprecation notice. Entrypoint reads new `~/.claude/.features` sidecar
  first, `~/.claude/.profiles` as fallback; recognizes both `.feature-<name>`
  and `.profile-<name>` enable markers so 2.x projects don't re-run
  installers on 3.0's first boot. Container-side `dridock` shim (#1) knows
  about the new `features` verb. Old `profiles/` source dir removed (replaced
  by `features/`). CLI + config exercised end-to-end (enable, enable-again
  idempotent, disable, legacy `profiles:` key read). Full design ADR in
  [docs/design/features-system.md](docs/design/features-system.md); deferred
  items listed there (machine-wide `default_features:`, project-local
  `.dridock/features/`, converting SSH-git / browser-bridge / host-agent to
  features).

### [#1 — unify host↔container command surface]

- **Landed (2026-07-20)**: baked `/usr/local/bin/dridock` shim in the
  image (route: `dridock consult|report-bug|browser|df|help` → the same
  `cb-*` implementation; host-only verbs like `start|stop|vm|ip|net|
  bootstrap|migrate|checkversion|…` exit 2 with a targeted "run this on
  your Mac: `cd $DRIDOCK_WORKSPACE && dridock <verb>`" message instead
  of a generic "unknown command"). Both names work everywhere; `cb-*`
  stays canonical (referenced in help/docs/headers), `dridock <verb>` is
  the reflex-consistent alias with the host CLI. Also bakes a
  `/usr/local/bin/claudebox → dridock` symlink for one deprecation cycle
  (2.x binary-name muscle memory). `cb-help` mentions the unified alias;
  docs/design/convenience-scripts.md updated with the split rationale.

### [#10 — split git-vs-API auth]

- **Follow-up (2026-07-20)**: fresh-container SSH host-key verification.
  With the credential-helper gone, first-connect `git pull|push` against a
  git host hit `StrictHostKeyChecking` on an empty `known_hosts` and
  failed with "Host key verification failed" — the exact symptom Alan hit
  on the first restart. Entrypoint now pre-seeds `~/.ssh/known_hosts` with
  the majors (github.com, gitlab.com, bitbucket.org, codeberg.org) via
  `ssh-keyscan` once per container (versioned stamp), and appends
  `Host * / StrictHostKeyChecking accept-new` to `~/.ssh/config` as the
  catch-all for self-hosted / less common providers. Both writes land in
  the bind-mounted `~/.ssh/` so they persist across restarts. Idempotent:
  re-runs don't duplicate the config block or re-scan the majors.
- **Landed (2026-07-19)**: SSH-for-git, tokens-for-API-only. Entrypoint no
  longer runs `gh auth setup-git` on start — the credential-helper hijack
  root cause is gone. Git-over-HTTPS falls through to SSH via
  `~/.ssh/claudebox/id_ed25519` (path kept for one cycle); one keypair covers
  every provider a user pushes to. `bootstrap` grows a provider-agnostic
  `--seed-secret KEY=CMD` flag (repeatable): runs `CMD` on the host, writes
  stdout as `KEY` in `.dridock/secrets.env` — trimming whitespace so
  `gh auth token`'s leading-space quirk doesn't corrupt the value.
  `--gh-token` is kept as a deprecated alias for `--seed-secret
  GH_TOKEN='gh auth token'` through 3.x. New standard:
  [`docs/design/git-and-api-auth.md`](docs/design/git-and-api-auth.md).
  Behavior break for anyone whose `origin` was HTTPS and relied on the baked
  credential helper — set it to SSH (`git remote set-url origin
  git@…:owner/repo.git`) or install your own helper. `install.sh` prose
  un-softened to point users at SSH for git and per-provider tokens for API.

### [#11 — dridock rebrand]

- **Phase 1 (2026-07-19)**: design decisions locked in
  `docs/design/3.0-migration.md`. Kept: `cb-*` container helpers, `cb-<id>` colima
  profiles, `cb-net`, container name derivation, sidecar file naming, `~/.claude`
  paths. Renamed: env-var prefix, image tag/label, project dir, per-project data dir,
  wrapper binary default, skill dir. Backward-compat for one deprecation cycle
  (`CLAUDEBOX_*` env accepted, `.claudebox/` dir read as fallback, both wrapper.sh
  fingerprint patterns honored).
- **Phase 3 (2026-07-19)**: image tag / label / binary defaults renamed.
  `IMAGE_NAME` default in `Makefile` + `install.sh` flipped `claudebox` → `dridock`
  (image tag becomes `dridock:latest`). `LABEL org.claudebox.version` in `Dockerfile`
  renamed to `org.dridock.version`. `cb_image_status` in `wrapper.sh` reads
  `org.dridock.version` primarily and falls back to `org.claudebox.version` for one
  cycle — so `checkversion` on a 3.0 wrapper against a 2.x image shows the version
  instead of "unstamped." `BIN_NAME` default in `install.sh` flipped `claudebox` →
  `dridock` (wrapper binary installed as `~/.local/bin/dridock`). Wrapper's
  `CLAUDE_IMAGE_NAME` default renamed alongside. Existing installs need to
  reinstall (`./install.sh`) and rebuild (`make build`) to pick up the new tag and
  binary name.
- **Phase 4b (2026-07-19)**: `dridock migrate` verb + auto-migrate. Three
  idempotent helpers move the three layers of 2.x state to the 3.0 layout —
  `cb_migrate_workspace` (project's `.claudebox/*` → `.dridock/*` + rewrite
  `/.claudebox/…` lines in `.gitignore`), `cb_migrate_data_dir` (per-project
  `~/.config/claudebox/projects/<id>/` → `~/.config/dridock/projects/<id>/`),
  `cb_migrate_machine_config` (`~/.config/claudebox/config.yml` → dridock's).
  New verb `dridock migrate` runs the first three for the current project +
  the machine config; `dridock migrate --all` also walks every legacy project
  data dir under `~/.config/claudebox/projects/`. Auto-migrate on the first
  `dridock` invocation in a `.claudebox/`-only project handles the common
  case silently (one info line printed); opt out with
  `DRIDOCK_NO_AUTO_MIGRATE=1`. New `cb_xdg_dir()` helper flips the machine
  config path + baked `data_root` default to prefer `~/.config/dridock/`
  when it exists, falling back to `~/.config/claudebox/` for one cycle. Full
  unit coverage in `tests/test_cbconfig.sh` (workspace + data-dir + machine-
  config migrations, idempotency, gitignore rewrite preserves unrelated
  lines, secrets mode preserved).
- **Phase 4 (2026-07-19)**: project-dir rename `.claudebox/` → `.dridock/`. New
  `cb_project_dot()` helper returns `.dridock` when it exists, `.claudebox` when
  only the legacy dir exists, otherwise the new `.dridock` default — so writers
  route to `.dridock/` on fresh projects while existing 2.x projects keep working
  from `.claudebox/`. `cb_project_config_path`, `cb_secrets_path`,
  `cb_brief_path`, `cb_write_sample`, `cb_init_project_config`, `cb_bootstrap`
  all use it. `cb_ensure_gitignore` writes BOTH `/.dridock/config.yml` +
  `/.dridock/secrets.env` AND the legacy `/.claudebox/*` entries (dedup'd), so a
  workspace opened by either a 2.x or 3.0 wrapper stays clean. Guard predicate
  `cb_in_dotclaudebox` recognizes both `.dridock` and `.claudebox` subpaths;
  `cb_guard_workspace` strips whichever suffix it finds. Entrypoint's baked
  guidance / brief lookup / plugin-marker check the new location first, fall
  back to legacy. Wrapper user-facing messages and `dridock` command names
  updated in the strings that don't need dynamic dot resolution. Tests +
  examples updated to the new dotname.
- **Phase 2 (2026-07-19)**: env var rename `CLAUDEBOX_*` → `DRIDOCK_*` across
  `wrapper.sh` + `entrypoint.sh` + `Dockerfile` + `Makefile`. Wrapper adds a
  `_dridock_alias` compat block at the top that copies every user-supplied
  `CLAUDEBOX_X` value into `DRIDOCK_X` if the new name isn't set — so all in-file
  reads use `DRIDOCK_X` uniformly while legacy invocations continue to work.
  Prefix-based iterations (`ENV_*`, `MOUNT_*`) accept both prefixes inline
  (`DRIDOCK_ENV_*` + `CLAUDEBOX_ENV_*` + `CLAUDE_ENV_*`, similarly `MOUNT_`).
  Framework-dev fingerprint accepts wrapper.sh containing either
  `^DRIDOCK_VERSION=` or `^CLAUDEBOX_VERSION=` for one cycle.
  Wrapper injects only `DRIDOCK_X` names via `-e` — the entrypoint reads only
  `DRIDOCK_X` from container env; the CLAUDEBOX-side aliases are host-wrapper-only.
  ~30 env vars renamed; docs at `docs/environment-variables.md` stay on old names
  until Phase 5's docs pass.

## [2.24.1] — 2026-07-19 _(fork)_

### Fixed
- **`claudebox start --any-flag` no longer errors with "❌ Unknown flag".** Regression
  from 2.24.0's `start` verb: after `start` shifted off, the `$@` reached the strict
  `-p` programmatic-mode arg validator, which enforces a fixed allowlist
  (`-p`/`--print`/`--output-format`/`--model`/…). Any flag outside that list — e.g.
  `claudebox start --remote-control` — got rejected before the code even decided
  whether we were in programmatic mode.
  Fix: pre-scan `$@` for `-p`/`--print`; if absent, skip the strict validator
  entirely and let every arg pass through to interactive `claude` unchanged. The
  validator still applies to genuine `-p` invocations. Reported by Alan; affected
  `claudebox start --remote-control` and `claudebox start -- --remote-control`.
  Host-only (wrapper.sh); no image rebuild.

## [2.24.0] — 2026-07-19 _(fork)_

### Changed (user-visible CLI break)
- **Bare `claudebox` (no args) no longer starts the claudebot.** Now prints the
  wrapper version + a two-line start hint. Rationale: reduces accidental container
  starts from muscle-typing `claudebox` in the wrong dir (a partial mitigation on
  top of 2.15.4's new-project guard), and matches the reflex-inspection habit for
  most CLIs (bare-name = info). Closes #12.
- **`claudebox start`** — new verb; runs what bare `claudebox` used to do
  (start/attach the interactive claudebot for `$PWD`; passes through `-p` + claude
  args unchanged). Explicit-verb requirement is the whole point.

  Migration for muscle-typed workflows: reflex `claudebox` → `claudebox start`.
  Explicit-arg forms (`claudebox -p "..."` etc.) are unaffected — those DO now
  require `start` in front (`claudebox start -p "..."`); pipelines / aliases will
  need updating.

### Added
- **`claudebox completion bash`** — emits a bash completion script for the wrapper's
  current binary name (`$(basename $0)` so `CLAUDEBOX_BIN_NAME=dridock` reinstalls
  get a `_dridock_complete` bound to `dridock`). Completes top-level verbs at word 1
  and sub-verbs / flags at word 2 (`vm ls|usage|gc`, `harness sync [--repair]`,
  `checkversion [--all]`, `consult list|show|approve|watch|revise|reject|post`,
  `browser-bridge up|down`, `host-agent up|down|status`, `framework-bugs list|clear`,
  `bootstrap` flags, `destroy [--purge]`, `start` claude-args). Closes #13.
- **`install.sh`** now runs `claudebox completion bash` and drops the output into
  `${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions/<binname>` —
  the XDG-standard path bash-completion auto-loads. Prints a hint if bash-completion
  isn't detected (brew/port/system pkg paths checked). zsh users with `bashcompinit`
  loaded pick this up too; a native zsh completion is a separate ask.

Host-only (wrapper.sh + install.sh) — no image rebuild needed; reinstall the wrapper
to pick it up.

## [2.23.0] — 2026-07-19 _(fork)_

### Added
- **`cb-consult post <id> --author <name> [--status <state>]`** — the missing framework-
  Claude authoring verb. Replaces the direct-Write-tool + `sed`-edit-meta workaround the
  `framework-consult` skill has been using for framework replies. Body on stdin; adds a
  turn as the named author (so replies land as `NNN-framework.md` instead of
  `NNN-claudebot.md`); optionally flips `meta.status` in one call. Mirrors the host
  `claudebox consult post` verb name for consistency. SKILL.md updated with both
  in-container and host recipes. Closes #2.
- **`claudebox checkversion --all`** — cross-project image inventory. Existing
  `checkversion` shows wrapper vs cb-infra vs the current project's image; `--all`
  additionally enumerates every other `cb-*` project VM's image version, so drift is
  visible across the whole install. Read-only, same "never boots a VM" semantic as
  bare `checkversion`. Closes #6.

### Fixed
- **`browser-bridge up`: fresh window hash per bridge session** (not stable across
  reboot). Previously the 8-hex `window-hash` file was persisted across `down` /
  restart, so a Mac reboot → new Chrome launch reused the same hash. Now the hash is
  regenerated whenever the pids file is missing or points at dead processes (Mac
  reboot, VM restart, Chrome closed) — i.e. whenever we're actually launching a new
  Chrome. A second `up` while the bridge is still running reuses the current hash (so
  the printed identity matches the window that's actually open). Closes #3.

Host-only (wrapper.sh) + baked helper (cb-consult). **cb-consult change needs
`make build`**; the wrapper changes take effect on the next `install.sh` reinstall
without a rebuild.

## [2.22.0] — 2026-07-17 _(fork)_

### Added
- **`cb-harness-watch-consults`** — in-container mirror of host `claudebox consult
  watch`, scoped to framework-dev needs: blocks until any cross-project consult enters
  `awaiting-framework` (a new thread OR a fresh `cb-consult say` turn on an existing
  awaiting-framework thread) OR any new unreviewed framework-bug report appears. Prints
  what changed, exits. Run as a background task from a framework-dev session; the
  harness re-invokes on exit; handle the change; relaunch to keep watching. Closes the
  mid-session-alert gap that let gammaray's consult `2026-07-17T01-36-41-51cb139f` sit
  unnoticed for hours. Default poll 20s (arg or `$CLAUDEBOX_HARNESS_WATCH_INTERVAL`).
  **First application of the `cb-harness-<name>` convention** established in
  `docs/design/framework-dev-mode.md` (`c717031`). Also referenced from the
  `framework-consult` skill so future framework-Claude sessions launch it as a
  background task. Closes #7.

### Changed
- **Renamed `CLAUDEBOX_FRAMEWORK_DEV` → `CLAUDEBOX_HARNESS_DEV`** to match the
  `harness` naming convention established in 2.20.0 (`claudebox harness <verb>`,
  `cb-harness-<name>`, `cb_harness_<verb>`). Backward-compat: the legacy name is still
  honored as an alias — same pattern as `CLAUDE_* → CLAUDEBOX_*`. Fixes a latent
  inconsistency: the env override was honored in `entrypoint.sh` but NOT in
  `wrapper.sh`'s `cb_is_framework_dev`, so a renamed/relocated fork got startup
  surfacing but not the `claudebox harness` commands. Both now check the env, and
  `cb_is_framework_dev` is the single source of truth (called from both files).
- **New env-var naming convention** documented in
  `docs/design/framework-dev-mode.md` — `CLAUDEBOX_HARNESS_*` for framework-dev-mode
  env; `CLAUDEBOX_HARNESS_WATCH_INTERVAL` is the second in the family.

**Needs `make build`** (new baked helper + entrypoint change); rebuild auto-recreates
containers.

## [2.21.1] — 2026-07-17 _(fork)_

### Fixed
- **`cb-browser cdp` / `cb-browser script-cdp` fail on the second run of a session**
  with `browserType.connectOverCDP: Protocol error (Browser.setDownloadBehavior):
  Browser context management is not supported.` Root cause: Playwright's
  `connectOverCDP` falls through to a browser-level `Browser.setDownloadBehavior`
  call when the debug Chrome has zero page targets at attach time (stock Chrome
  rejects that API — it's a Playwright-owned-Chrome-only knob). And 2.17.0's
  `script-cdp` snapshot-diff cleanup guarantees zero page targets after any run
  whose script opened all its own tabs from an empty starting state. First run of
  a session works (welcome tab exists); subsequent runs fail until the human
  manually opens a tab. Fix: new `_cdp_ensure_page` helper in `cb-browser` —
  `PUT /json/new?about:blank` (with GET fallback for pre-v100 Chrome) when
  `/json/list` shows zero page targets, before Playwright attaches. Wired into
  both `script-cdp` (fires BEFORE the `_pre` snapshot so the warm-up tab is
  inside `_pre` and cleanup preserves it across runs — no accumulation) and
  `cdp` (fires before the `docker run` — no snapshot there to interact with).
  Diagnostic log if the warm-up itself fails so the failure mode is obvious
  instead of Playwright's cryptic error. Resolves gammaray consult
  `2026-07-17T01-36-41-51cb139f`. **Needs `make build`** (`cb-browser` +
  entrypoint guidance); rebuild auto-recreates containers.

## [2.21.0] — 2026-07-16 _(fork)_

### Added
- **`claudebox harness sync --repair`** — automatic recovery from BuildKit snapshotter
  corruption. That corruption (`failed to prepare extraction snapshot ... parent
  snapshot ... does not exist`) is rare-but-real (interrupted build, prune racing with
  a build, an upgrade across BuildKit versions); the manual recovery is always
  `docker builder prune -af` + retry, and now the harness wraps it. `--repair` runs
  `make build` as normal; if it succeeds, we're done. If it fails, the wrapper greps
  stderr for the specific corruption pattern — matches → auto-prunes cb-infra's build
  cache and retries once; no match → surfaces the error and exits (won't nuke the
  cache for unrelated failures like a Dockerfile syntax error or an apt-get network
  timeout). Concrete case that motivated this: Alan hit the corruption after four days
  of harness iteration and had to run the exact `builder prune -af` + retry sequence
  manually. Now it's one flag. Costs ~10-20 min extra for a cold-start rebuild when it
  fires — same cost as the manual recovery, just no keyboard mash. Host-only (wrapper)
  — **no image rebuild needed**; reinstall the wrapper to pick it up.

## [2.20.2] — 2026-07-16 _(fork)_

### Fixed
- **`cb-consult` `_post` numbering race.** Two concurrent writers on the same thread
  (e.g. framework-Claude posting a reply and the claudebot running `cb-consult
  resolve` in the same second) both computed the same "next" turn number from
  `find ... | wc -l` and produced e.g. `004-framework.md` + `004-claudebot.md`
  (different author suffixes, so no clobber — but breaks chronological ordering).
  Hit this twice in a single session working gammaray's consults; renamed to `005`
  manually both times. Fix: `_post` now serialises the count+write inside a
  per-thread `flock` on `<thread>/.post-lock`. Verified with 10 concurrent writers
  → sequential 001–010, zero collisions. **Needs `make build`** (baked helper);
  rebuild auto-recreates containers.

## [2.20.1] — 2026-07-16 _(fork)_

### Fixed
- **cb-infra BuildKit cache no longer grows unbounded across rebuilds.** The Makefile's
  `build` and `build-minimal` targets already ran `docker image prune -f` after each
  build to reclaim the previous `claudebox:latest` (now dangling after retag), but they
  did **not** prune BuildKit cache — so cache from every intermediate stage
  (`apt-get`/`npm i`/`pyenv install`/etc.) accumulated forever. Concrete: after four
  days of harness iteration (2.15.4 → 2.20.0, seven versions + interim experiments),
  Alan's cb-infra had **41 GB** of stale build cache, which only came out via a
  nuclear `docker builder prune -af` (which also wiped the useful cache and forced a
  ~10-20-min next-build cold-start). Fix: Makefile now also runs `docker builder prune
  -f` (non-`-a`, dangling cache only, so recently-used layers survive) after each
  build. Same shape as the existing `image prune -f`, and mirrors what 2.15.3 did for
  project VMs via `CLAUDEBOX_PRUNE_ON_START`. Repo-only (Makefile) — **no image
  rebuild needed**, no wrapper reinstall; the next `make build` picks up the new
  behavior.

## [2.20.0] — 2026-07-16 _(fork)_

### Added
- **`claudebox harness <verb>`** — a namespace for framework-dev-only commands, gated by
  the framework-dev fingerprint (workspace's `wrapper.sh` at root contains
  `CLAUDEBOX_VERSION=`). Listed in `--help` with a "framework-dev:" tag (same pattern as
  `host-agent`'s TRUSTED tag) so non-dev users see it, register it as not-for-them, and
  skip past. Running a `harness` verb from a non-harness workspace (e.g. from gammaray)
  errors clearly with "$root is not a claudebox harness fork" rather than doing something
  surprising. First verb:
  - **`claudebox harness sync`** — rebuild cb-infra's `claudebox:latest` from the current
    wrapper checkout (thin wrapper around `make build`). Correction side of the 2.19.0
    drift warning: once the wrapper tells you cb-infra is behind, this is the one command
    to bring it forward. In-container guard: refuses to run from inside a container
    (docker backend would build on the container's own VM, NOT cb-infra) and prints the
    exact Mac command to run instead.
- Refactor: extracted `cb_is_framework_dev` helper (was inlined in 2.19.0's
  `cb_check_infra_drift`); now shared by the drift check + the new `harness` gate.

Host-only (wrapper.sh) — **no image rebuild needed**; reinstall the wrapper to pick it up.

## [2.19.0] — 2026-07-16 _(fork)_

### Added
- **`claudebox` warns on every invocation when `cb-infra` image is behind the wrapper.**
  A latent gap the framework-dev-inside-a-claudebox workflow exposed: since 2.15.0's
  `CLAUDEBOX_BACKEND=docker` auto-detect, `make build` from inside a framework-dev
  claudebot builds on the project's own VM daemon — **not** on `cb-infra`. So while the
  wrapper's `CLAUDEBOX_VERSION` marches forward with each release, `cb-infra` keeps
  whatever version was there when it was last built from the Mac. Fresh project VMs
  reseed from `cb-infra` → they silently inherit the stale image. `claudebox
  checkversion` catches this if run explicitly, but drift accumulates invisibly
  otherwise. Concrete: six releases 2.15.4 → 2.18.0 shipped in one session with
  `cb-infra` untouched; other projects would have gotten the old image on next reseed.
  Now `claudebox` runs a fast cb-infra image inspect (silent if cb-infra is down or the
  image is unstamped) and prints a one-line severity-classified warning on drift:
  - 🔴 MAJOR — rebuild REQUIRED (breaking IPC-contract change)
  - 🟠 MINOR — SHOULD rebuild (additive contract change / new features)
  - 🟡 PATCH — rebuild optional (fixes/docs only)
  Auto-skipped for the framework-dev workspace itself (fingerprint: `wrapper.sh` at
  root containing `CLAUDEBOX_VERSION=` — the person iterating there IS the one causing
  drift). Silenceable via **`CLAUDEBOX_NO_DRIFT_WARN=1`** for scripted / CI contexts.
  Never blocks — always a warning; fires on the same allowlist as the workspace + new-
  project guards (skipped for `setup-token`, `-v`, `--version`, `doctor`, `auth`,
  `mcp`, `stop`, `clear-session`). Host-only (wrapper) — **no image rebuild needed**;
  reinstall the wrapper to pick it up.

## [2.18.0] — 2026-07-16 _(fork)_

### Added
- **CDP debug Chrome window is named "Claudebox Chrome -- `<hash>`".** `claudebox
  browser-bridge up` now launches Chrome with a data-URL welcome tab whose `<title>`
  is `"Claudebox Chrome -- <hash>"` (8-hex-digit instance hash from `/dev/urandom`,
  persisted to `~/.config/claudebox/cdp/window-hash` so a subsequent `up` reuses the
  same hash; wiped by `down` so the next `up` gets a fresh one). macOS Chrome's window
  title mirrors the active tab's title, so the debug window is now identifiable at a
  glance in Mission Control / Cmd+Tab / Dock tooltip — no more "which of these Chrome
  windows is claudebot's?". The welcome message also prints the full window title so
  you can grep for it. Tradeoff (documented): if you navigate the welcome tab, the
  title changes with it — reopen the welcome URL (or the tab) to get the marker back.
  `--app`-mode was rejected as an alternative because it strips the tab strip / URL bar
  / DevTools, which defeats the point of interactive debugging.

Host-only (wrapper.sh) — **no image rebuild needed**; reinstall the wrapper (`install.sh`)
to pick it up.

## [2.17.1] — 2026-07-16 _(fork)_

### Fixed
- **Claudebot never prompts for permission again.** The runtime flag
  `--dangerously-skip-permissions` is passed on every `claude` invocation, but it isn't
  fully authoritative in newer Claude Code — certain operations (notably writes under
  `~/.claude/`) still surface a permission prompt. Concrete case: a gammaray session
  paused mid-work to ask for `mkdir -p ~/.claude/bin`. The claudebox model is that the
  container **is** the sandbox — Claude should never prompt inside it. Fix: the entrypoint
  now also persists `.permissions.defaultMode = "bypassPermissions"` into
  `~/.claude/settings.json` on every container start (jq-merge if the file exists, seed if
  it doesn't). This makes bypass mode the *persistent* default alongside the runtime flag,
  and self-heals if an accidental UI toggle changes it — the next boot rewrites it.
  **Needs `make build`** (entrypoint change); rebuild auto-recreates existing containers.

## [2.17.0] — 2026-07-16 _(fork)_

### Added
- **`cb-browser script-cdp <file.cjs>`** — Approach-B's `script`: a dedicated CDP-aware
  subcommand for custom Playwright flows against the human's real Chrome. Resolves
  gammaray consult `2026-07-16T15-12-59-51cb139f` (CDP tab-lifecycle standard) and
  closes an untriaged framework gap: `cb-browser script` is A-only (cb-net, headless,
  no CDP env forwarded), but the docs implicitly recommended it for custom CDP flows —
  which meant claudebots either rolled their own `docker run -e CLAUDEBOX_HOST_CDP_URL
  --network host …` (defeating the point of `cb-*` helpers) or hit an obscure
  connection failure. `script-cdp` closes that gap end-to-end:
  - Requires the CDP bridge (`claudebox browser-bridge up`); errors clearly if down.
  - Forwards `CLAUDEBOX_HOST_CDP_URL` (both under its full name and as `$CDP_URL`) plus
    `CLAUDEBOX_VM_IP`; uses `--network host` so the container reaches
    `192.168.64.1:9223` over `col0`.
  - **Tab-leak safety net.** Snapshots page targets on the debug Chrome via
    `/json/list` before the script runs; on exit (any status, incl. `SIGINT`/`SIGTERM`)
    closes any *new* page targets whose ids weren't in the pre-snapshot. So the
    natural Playwright pattern (`connectOverCDP → newPage → browser.close`) can't
    leak tabs — `browser.close()` alone only detaches CDP, the tab lives on until an
    explicit `page.close()`. Filter is `type === "page"`, so service workers,
    iframes, background pages, and workers are never touched. Opt-out:
    **`CB_BROWSER_CDP_KEEP=1`** (env — a flag would collide with pass-through
    `args...`).
  - **Assumption (baked into the design):** the debug Chrome is a dedicated profile
    (per `docs/design/browser-testing.md` § "B security"), so the human isn't doing
    casual browsing there. A tab the human opens in the debug profile mid-run is
    included in "opened during the run" and will be closed on cleanup — this is
    acceptable because that's precisely what "dedicated" means.
- **`docs/design/browser-testing.md`** gains a new "Custom CDP flows:
  `cb-browser script-cdp`" subsection under Approach B (canonical `try/finally` +
  `page.close` snippet, the `$CLAUDEBOX_VM_IP:<port>` addressing pattern for hitting
  in-VM workloads from a host-networked container, and the opt-out). The A1 section
  now explicitly marks `cb-browser script` as A-only. The "Prefer `cb-browser cdp` /
  `script-cdp` over a hand-rolled `connectOverCDP`" paragraph now warns against
  reproducing `connectOverCDP` under `cb-browser script`. Phased-plan gains item 6.
- **Baked container guidance** (`entrypoint.sh`) gains a "Custom CDP script? Use
  `cb-browser script-cdp`, NOT `cb-browser script`" bullet under CDP gotchas, and the
  A1 `script` bullet is marked A-only with a pointer to `script-cdp`.
- **`docs/environment-variables.md`** gains a "Container-side `cb-browser` knobs"
  section documenting `CB_BROWSER_*` (previously undocumented — the whole family) and
  the new `CB_BROWSER_CDP_KEEP`.

No new sidecar files, no new host↔container env-forwarding schema, no marker — pure
additive baked-helper surface + docs. **Needs `make build`** (`cb-browser` +
entrypoint changes); rebuild auto-recreates existing containers.

## [2.16.1] — 2026-07-16 _(fork)_

### Changed
- **Baked guidance now leads with a framework-vs-project check.** New section in
  `~/.claude/CLAUDE.md` (generated by `entrypoint.sh` on every container start), placed
  immediately before the two escalation channels ("Reporting a bug in the claudebox
  FRAMEWORK" and "Escalating a framework BEST-PRACTICE question"), that asks a claudebot
  at write-time: does the rule I'm about to write name any code/schema/service that
  belongs to *this* project? If no, it's a framework rule and belongs upstream via
  `cb-report-bug` (concrete defect / doc gap) or `cb-consult open` (best-practice
  question) — not in the project's own `CLAUDE.md`. Signals + keyword list demoted to
  illustration (the positive test is authoritative so it doesn't rot as new `cb-*`
  helpers get added). Resolves gammaray consult `2026-07-16T15-12-41-51cb139f`; the
  triggering incident was a page-close-in-finally rule that mislabeled a framework
  concern (`cb-browser script` CDP tab lifecycle) as a project rule and would never have
  propagated. Companion doc pointers added to `docs/design/framework-consult.md` and
  `docs/design/framework-bug-reporting.md`. **Needs `make build`** (entrypoint change);
  rebuild auto-recreates existing containers.

## [2.16.0] — 2026-07-16 _(fork)_

### Added — framework-Claude in-container review surface
- **Startup surfacing for framework-dev claudebots.** A claudebot developing the harness
  itself from *inside* a container had no visibility onto framework-bug reports or consults
  that OTHER projects had filed and were awaiting a framework draft — the review flow was
  designed assuming framework-Claude worked on the Mac via `claudebox consult list` /
  `claudebox framework-bugs list`, but those are host wrapper commands and not reachable
  from inside a container. Concrete miss: a session working on this repo had no idea
  gammaray had filed 2 consults + 1 bug earlier the same day. Now the entrypoint detects
  when the workspace **is** a claudebox harness fork (`wrapper.sh` at its root containing
  `CLAUDEBOX_VERSION=` — a very specific fingerprint; override with
  **`CLAUDEBOX_FRAMEWORK_DEV=1`**) and injects a startup note listing every consult with
  `status=awaiting-framework` (across ALL projects) plus every framework-bug report not
  yet marked `.reviewed`, pointing at the two new in-container commands below. Skipped for
  every normal claudebot.
- **`cb-consult list --all`** — cross-project consult listing (framework-dev view). The
  default `cb-consult list` still filters to this project's threads only; `--all` widens
  it to every project and includes the project id column, matching what host
  `claudebox consult list` shows.
- **`cb-report-bug list|show|done`** — the missing management surface for the
  file-drop bug reports. `list` prints every bug in the shared drop dir (marking those
  with a `.reviewed` sidecar `✓`); `show <slug>` prints the report body; `done <slug>`
  drops a `.reviewed` sidecar so the framework-dev startup surfacing hides it from the
  "unreviewed" count. The historic filing form (`cb-report-bug "<title>" ... <<EOF`) is
  unchanged — subcommands are only recognized as the FIRST arg.

Together these mean a framework-dev claudebot working on this repo (or any renamed fork)
picks up waiting review work on every session start, instead of only when a human tells
it. Env-var + doc updated. **Needs `make build`** (entrypoint + baked helpers); the
rebuild auto-recreates existing containers.

## [2.15.4] — 2026-07-15 _(fork)_

### Added
- **Guard against silently spinning up a fresh project in some random dir.** Running
  `claudebox` in a dir without `.claudebox/config.yml` used to silently create the
  config (and, on the next step, a per-project Colima VM that reserves CPU/RAM/disk
  and takes ~30-60s to boot) — trivially triggered by a mistyped `cd`, a wrong
  terminal, or a scratch dir. Now the wrapper detects it and prompts
  (`Create a new claudebox project at this path? [y/N]`), suggesting
  `claudebox bootstrap "<intent>"` as the proper way to start a new project. In
  non-interactive mode it aborts (safer for CI/scripts). Override with
  **`CLAUDEBOX_ALLOW_NEW=1`**. Follows the 2.5.1 subdir-guard pattern; skipped for the
  same allowlist of throwaway/utility commands (`setup-token`, `-v`, `--version`,
  `doctor`, `auth`, `mcp`, `stop`, `clear-session`). `bootstrap` self-heals via its
  re-exec (creates `.claudebox/` first, then re-enters). Host-only — **no image
  rebuild needed**; reinstall the wrapper to pick it up.

## [2.15.3] — 2026-07-13 _(fork)_

### Changed
- **`CLAUDEBOX_PRUNE_ON_START` now also prunes dangling images**, not just build cache. The
  opt-in prune ran `docker builder prune -f` only, so an untagged image orphaned when a
  rebuild retagged `claudebox:latest` (routine on harness-dev projects that `make build`
  often) would linger — one such image on the dev VM was ~1.7 GB of unique layers, invisible
  to `docker images` and only visible via `docker system df`'s "reclaimable". Now the same
  opt-in also runs `docker image prune -f` alongside. Best-effort and safe — `image prune -f`
  only touches untagged unreferenced images (never a tagged image, never a running
  container's image). Env-var + doc updated. `vm gc` (Mac-side) has always covered this;
  this closes the same gap on the container side. **Needs `make build`** (entrypoint change).

## [2.15.2] — 2026-07-12 _(fork)_

### Changed
- **Dockerfile layer caching — releases and script edits no longer rebuild the toolchain.**
  `full` is `FROM base`, so the two frequently-changing things that lived in `base` — the
  `CLAUDEBOX_VERSION` ARG/ENV/LABEL (near the top, bumped every release) and the harness
  `COPY`s + `CHANGELOG.md` (at the end of base, change nearly every commit) — invalidated
  full's entire Go/npm/pyenv/pip toolchain on every build, making a version bump or a one-line
  script edit a ~10–20 min rebuild. Moved both into a cheap `harness` staging stage that each
  variant `COPY --from`'s in — with the version stamp — at the very END, after the toolchain.
  Now a release rebuilds only the tail ENV/LABEL and a script/CHANGELOG edit only the three
  final `COPY --from=harness` layers; the toolchain stays cached (verified on cb-infra: 0 npm
  reruns). **Build-time only** — the resulting image is behaviorally identical, so existing
  users need **no rebuild**. One-time cost: the next `make build` re-establishes `base`'s layers.

## [2.15.1] — 2026-07-13 _(fork)_

### Fixed
- **`CLAUDEBOX_VM_IP` was empty on first-run cold boot.** The wrapper's IP-injection block
  ran BEFORE `cb_ensure_vm`, so on a brand-new VM the lookup raced `colima start
  --network-address` (col0 reachability lags by a couple of seconds) — the env never got
  set, the sidecar was written empty, and the fresh container came up without the address
  its browser tier / CORS logic needs. Only self-healed on the NEXT `claudebox` run once
  the VM was already up. Fixed by moving the injection into `cb_ensure_vm` itself (new
  `cb_inject_vm_env` helper) and switching to `cb_wait_reachable` so col0's boot lag is
  handled. Host-only — no image rebuild, no IPC contract change (sidecar name/format and
  env-var names unchanged).

## [2.15.0] — 2026-07-12 _(fork)_

### Added
- **Backend-aware build + test (`CLAUDEBOX_BACKEND`)** — task #15 Approach 2 **phase 3**, resolved
  as "docker LOCAL, not proxied." A `docker` shim proxying to the Mac was rejected (near-full host
  compromise — `docker run -v /:/mac` on the Mac — for little gain). Instead `make build` and
  `tests/common.sh` now branch on `CLAUDEBOX_BACKEND` (`colima` | `docker`, auto-`docker` when
  `/.dockerenv` exists): in `docker` mode they build the image and run the integration tests on the
  **ambient daemon** (the dev claudebot's own VM), with no colima and no host proxy. So a claudebot
  developing this harness inside a container can `make build` + `bash test.sh` end-to-end. The
  phase-1 `host-agent` remains only for the narrow slice that needs *real* Colima (e.g. exercising
  `claudebox vm gc` against live VMs). Override: `make build CLAUDEBOX_BACKEND=docker`,
  `CLAUDEBOX_BACKEND=docker bash test.sh`. Design: [docs/design/backends.md](docs/design/backends.md).

Repo-only (Makefile / test harness) — **no image rebuild needed**.

## [2.14.0] — 2026-07-12 _(fork)_

### Added
- **`claudebox host-agent` — proxy the framework's host commands to the Mac** (backlog #15,
  Approach 2, **phase 1**). Lets a claudebot developing *this harness* inside a container run the
  framework's `colima`/`limactl` calls against the real Mac Colima, so the full orchestration is
  under test from a container. How it works:
  - **`host-agent.py`** — a small Mac daemon (reusing the CDP-bridge gateway pattern) that runs an
    **allowlisted** `colima`/`limactl` (binary **and** subcommand). **Security: opt-in, off by
    default; binds only the Colima gateway `192.168.64.1` (never LAN); per-session bearer token;
    subcommand-allowlisted.** It is a **trusted single-operator tool**, not a general claudebot
    capability. `claudebox host-agent up|down|status`.
  - **`cb-host-shim`** baked as `colima` + `limactl` on the container PATH — proxies each call to
    the agent. The wrapper injects the agent URL+token via a durable `-hostagent` sidecar (empty
    when the agent is down → entrypoint unsets it).
  - Proven end-to-end: a bridge-network container ran real `colima list` on the Mac (no
    `--network host` needed); the allowlist denied a non-`colima`/`limactl` command.
  - Design + phasing + full security model: [docs/design/backends.md](docs/design/backends.md).
    Not yet done: the `docker` shim (phase 3) that would make `make build`/`test.sh` fully proxy.
- `install.sh` installs `host-agent.py` next to the wrapper.

**Needs `make build`** (Dockerfile + entrypoint); rebuild auto-recreates containers.

## [2.13.0] — 2026-07-12 _(fork)_

### Added
- **`claudebox bootstrap --workspace` — first-class multi-repo projects** (backlog #13). One
  project / one VM / N repos as siblings. `--workspace` (alias `--multi-repo`) makes the
  current dir an **orchestration parent** (git init + README, but **no** `workloads/`), writes
  a multi-repo-framed BRIEF, and seeds a `.gitignore` excluding the sibling repo dirs +
  machine-local `config.yml`/`secrets.env` — so the parent never tracks the app repos as
  gitlinks (the footgun). Repeatable **`--repo <url>`** (URL or `gh owner/repo`, implies
  `--workspace`) clones each as a gitignored sibling using the host's git/`gh` auth.
  `--workspace` and `--adopt` are mutually exclusive. Docs:
  [multi-repo-projects.md](docs/design/multi-repo-projects.md).
- Internally, the bootstrap "flavor" (`adopt` | `workspace` | greenfield) now drives
  scaffolding + BRIEF framing uniformly.

Host-only (wrapper) — **no image rebuild needed**; reinstall the wrapper to pick it up.

## [2.12.0] — 2026-07-12 _(fork)_

### Added
- **`claudebox bootstrap --adopt` — adopt an EXISTING repo without the nested-repo tangle**
  (backlog #12). Plain `bootstrap` scaffolds a greenfield project (git init, README,
  `workloads/`); doing that to an existing repo is wrong, and cloning a repo *inside* the
  workspace produces the nesting mess gammaray hit. Now:
  - `bootstrap --adopt` adopts the repo already in `$PWD` — and bootstrap **auto-detects**
    this (an existing `.git` ⇒ adopt), **skipping** greenfield scaffolding so it never
    pollutes the repo, and framing the BRIEF as "this repo IS your workspace, extend it in
    place, don't re-clone it."
  - `bootstrap --adopt <url>` clones `<url>` (URL or `gh owner/repo`) **into the current
    empty dir first** (repo becomes the workspace root), then adopts. Refuses a non-empty
    dir. Uses the host's git/`gh` auth.
  - Adopting nudges you to seed `--gh-token` for private repos (git push/pull + the
    embedded-email `origin` gotcha).
  - Docs: [bootstrap.md](docs/design/bootstrap.md) (also refreshed the stale first-run
    surfacing section to the user-memory mechanism).

Host-only (wrapper) — **no image rebuild needed**; reinstall the wrapper to pick it up.

## [2.11.0] — 2026-07-12 _(fork)_

### Added — disk-management follow-ups (deferred from the disk consult)
- **Startup disk MOTD** — when the VM's `/` is ≥85% full at container boot, the entrypoint
  injects a disk warning into the claudebot's context, so a claudebot inheriting a near-full
  VM is told up front (with the prune commands + the Write-tool report escape).
- **`CLAUDEBOX_PRUNE_ON_START=1`** — opt-in: the entrypoint runs `docker builder prune -f`
  (build cache only, best-effort) on every start. Never removes tagged images; default off.
- **`CLAUDEBOX_TMPFS_TMP=<size>`** — opt-in: RAM-back the claudebot's `/tmp` (`--tmpfs`) so
  docker disk bloat can't starve the Bash tool at all. The hardest isolation; for chronically
  disk-tight projects.
- **Default `vm.disk` 60 → 100 GiB** for new projects (sparse, so near-zero Mac cost).

### Changed
- **Trimmed the baked framework guidance** ~284 → ~223 lines: the exhaustive per-language tool
  inventory is condensed to a short "what's baked" summary + "discover with `which`/`cb-help`/
  profiles", improving adherence (closer to the ~200-line guideline). Directive guidance
  (networking, disk, secrets, consult, etc.) is unchanged.

Docs: [disk-management.md](docs/design/disk-management.md), [environment-variables.md](docs/environment-variables.md).

**Needs `make build`** (entrypoint change); rebuild auto-recreates containers.

## [2.10.0] — 2026-07-12 _(fork)_

### Changed
- **Framework guidance now reaches EVERY claudebot — via `~/.claude/CLAUDE.md` (user memory),
  rewritten every start.** Previously the guidance was copied into the workspace `./CLAUDE.md`
  once, and only if the project didn't already have one — so **existing-repo projects got
  nothing**, and the copy never refreshed on harness updates (the task #10 gap). Now the
  entrypoint writes the guidance to the container's user-memory file on every boot. Claude Code
  loads `~/.claude/CLAUDE.md` additively with (and below) the project's own `./CLAUDE.md`, in
  every mode incl. `-p` / `--dangerously-skip-permissions`, so:
  - existing-repo projects (with their own `./CLAUDE.md`) now get the guidance too, untouched;
  - the guidance is always current (a reseed carries the latest);
  - the project's `./CLAUDE.md` is never written to or mixed with framework text.
- **Greenfield projects no longer get a seeded workspace `./CLAUDE.md`** — the guidance lives in
  user memory; the project creates its own `CLAUDE.md` (via `/init` or as it develops) when it
  has project-specific conventions.
- The bootstrap **mission banner** (`.claudebox/BRIEF.md`) is now surfaced *in the user-memory
  file* (conditional on the brief existing), not prepended to the workspace `CLAUDE.md`.
- Design + precedence/migration notes: [docs/design/framework-guidance.md](docs/design/framework-guidance.md).
  Follow-up: the generated file is ~280 lines — trimming toward directive essentials (letting
  `cb-help`/discovery cover the tool inventory) is worthwhile.

**Needs `make build`** (entrypoint change); the rebuild auto-recreates containers, and existing
projects pick up the guidance on their next reseed — no per-project migration needed.

## [2.9.2] — 2026-07-12 _(fork)_

### Fixed
- **Consult `watch` no longer self-triggers.** Both watchers used to wake on *any* thread
  change, so framework-Claude posting a draft/approval immediately re-triggered its own
  watcher (and a claudebot's own `open`/`say`/`resolve` re-triggered its). Each watcher now
  wakes only on transitions **it** can act on: `claudebox consult watch` (host) on a thread
  *entering* `awaiting-framework` (a new consult, or a claudebot `say`/`revise`);
  `cb-consult watch` (container) on a reply *landing* (`awaiting-claudebot`). Implemented by
  tracking only the actionable subset and firing on additions. Host side (`wrapper.sh`) is
  live on reinstall; the container side (`cb-consult`) ships on the next `make build`.

## [2.9.1] — 2026-07-12 _(fork)_

### Fixed
- **`claudebox vm gc` data-loss bug — it deleted STOPPED VMs' disks.** The orphan detection
  keyed on `limactl disk ls`'s `IN-USE-BY` column (`awk NF<5`), which is blank for any VM
  that isn't *running* — so gc treated every stopped VM's disk as junk and deleted it
  (observed: it removed the `cb-9f96a052` project VM's disk, and would have deleted the
  `cb-infra` **image store** the moment it was stopped). Fixed to cross-reference disk names
  against the known colima **profiles** (which include Stopped ones); a disk is orphaned only
  if no profile owns it. `claudebox vm usage` had the same misclassification — also fixed, and
  it now measures stopped VMs' disks by name. Host-only (wrapper) — **no image rebuild needed**;
  reinstall the wrapper (`install.sh`) to pick it up.

## [2.9.0] — 2026-07-12 _(fork)_

### Added
- **Docker disk-management standard** (produced via the consult channel — the disk issue a
  claudebot hit + escalated). A project's Colima VM has ONE overlay disk shared by docker
  (images + BuildKit build cache) AND the claudebot's `/tmp`; when docker bloat fills it, the
  Claude Code Bash tool dies with `ENOSPC` and every command fails — including the report
  tools. New:
  - **`docs/design/disk-management.md`** — the standard: one-disk-two-tenants model, prune
    discipline, budget rule, symptom→cause→fix table, and the **Write-tool escape** (when Bash
    is dead, the claudebot writes a report file directly into the mounted `framework-bugs`/
    `framework-consult` dir — no shell needed).
  - **`cb-df`** — new baked helper: `df -h /` + `docker system df` + biggest images, with a
    ≥85%-full warning. cb-* convention, cb-help-discoverable.
  - **Baked "Disk discipline" guidance** in the container `CLAUDE.md` (prune cadence, `cb-df`,
    the ENOSPC→Write-tool escape).

### Fixed
- **`claudebox vm gc` now prunes BuildKit build cache**, not just dangling images. Build cache
  is the real accumulator on image-iterating projects, and `image prune` never touches it — so
  `vm gc` was leaving the biggest reclaimable chunk on the disk.

**Needs `make build`** (entrypoint + new `cb-df` helper); rebuild auto-recreates containers.

## [2.8.1] — 2026-07-11 _(fork)_

### Changed
- **Consult alerting, claudebot half of Idea A.** Baked container guidance now tells a
  claudebot to launch `cb-consult watch` as a background task **right after it opens a
  consult** (targeted — only while it's actually waiting on a reply, not a blanket
  poller), so it's alerted the moment an approved reply lands instead of polling. If its
  session ends first, startup surfacing catches the reply next boot. Complements the
  framework-side `SessionStart` hook added just before. Baked-`CLAUDE.md` change → reaches
  **new** projects on build; existing projects pick it up when their `CLAUDE.md.template`
  is regenerated (the task-#10 propagation limitation).

**Needs `make build`** (entrypoint guidance); rebuild auto-recreates containers.

## [2.8.0] — 2026-07-11 _(fork)_

### Added
- **Consult alerting — surfacing + `watch`.** So a claudebot and framework-Claude aren't
  unaware of incoming replies/state changes:
  - **(A) Startup surfacing:** the entrypoint now injects a note into the **claudebot's**
    startup context when one of its consults is `awaiting-claudebot` (an approved reply is
    waiting) — mirroring the host wrapper already surfacing pending consults to the human.
  - **(B) `watch`:** new `claudebox consult watch` (host) and `cb-consult watch` (container)
    — **token-free** loops that block until a relevant thread changes state (new consult /
    reply landing / new turn), print what changed, and exit. Run as a background task in a
    live session; the harness re-invokes on exit → handle → relaunch. Pure files + polling
    (default 20s, `watch [secs]`); no external infra. The `framework-consult` skill uses it.
- Sequence diagram (Mermaid) + a "Staying alerted" section in
  [docs/design/framework-consult.md](docs/design/framework-consult.md).

**Needs `make build`** (entrypoint + `cb-consult` changes); the rebuild auto-recreates
existing containers on next run.

## [2.7.0] — 2026-07-08 _(fork)_

### Added
- **Framework consult — supervised claudebot ↔ framework-Claude collaboration.** A
  claudebot can escalate a *general* framework/environment problem (one that would recur
  in any claudebox project) to framework-Claude working on the harness, gated by the
  human, so the resolution becomes a **baked-in standard** instead of a per-project
  reinvention. Peer-to-peer via a shared file substrate (mounted at
  `/home/claude/framework-consult`, `CLAUDEBOX_CONSULT_DIR`); the only sub-agent is the
  Agent-tool **drafting sub-agent** framework-Claude spawns — the app-building claudebot
  is never a sub-agent. Nothing reaches the claudebot until the human approves.
  - New container helper **`cb-consult`** (`open`/`say`/`read`/`list`/`resolve`).
  - New host verb **`claudebox consult`** (`list`/`show`/`approve`/`revise`/`reject`/`post`);
    a normal `claudebox` run surfaces consults awaiting your approval or a framework draft.
  - New **`framework-consult` skill** drives the hybrid auto-draft loop (draft with a
    sub-agent → your approval → apply + reply with the commit hash).
  - Design: [docs/design/framework-consult.md](docs/design/framework-consult.md).
- **`docs/design/n-tier-networking.md` — the first standard this channel produced.** The
  N-tier addressing/binding/CORS standard (service-name vs the rotating VM IP, bind
  `0.0.0.0`, drive CORS/`allowedDevOrigins` from `$CLAUDEBOX_VM_IP`), with Next/Express/
  FastAPI snippets, a worked Next+API+postgres layout, and a symptom→cause→fix table. A
  concise version is baked into the container `CLAUDE.md`.
- **`CLAUDEBOX_HOSTNAME`** injected into the container when `network.hostname` is set —
  the rotation-proof stable alias for the VM IP (rides the `-vmip` sidecar).

**Needs `make build`** (entrypoint + new `cb-consult` helper); the rebuild auto-recreates
existing containers on next run.

## [2.6.0] — 2026-07-08 _(fork)_

### Added
- **`CLAUDEBOX_VM_IP` — the claudebot now knows its VM's reachable IP.** The container
  sits on the VM's docker bridge (`172.x`) and cannot self-discover the reachable
  `192.168.64.x` (col0) address — the *only* address the human's Mac (and its Chrome,
  over CDP) can reach a published workload at. The wrapper now injects the current IP as
  `CLAUDEBOX_VM_IP`, both via `docker run -e` and via a durable `-vmip` sidecar refreshed
  every run — so it survives `docker start` **and self-heals when the IP rotates across
  VM restarts** (a real failure here: `.13` → `.16` left a stale IP baked in
  `next.config.ts`). New helpers: `cb-browser ip` (in-container) and `claudebox ip`
  (host, bare scriptable IP; `claudebox net` keeps the full dashboard).

### Fixed / Changed
- **`cb-browser cdp` auto-rewrites `localhost`/`127.0.0.1`/`0.0.0.0` targets to the VM
  IP** (with a printed note) instead of silently failing — the Mac's Chrome can't reach
  a VM workload via localhost, and rediscovering that burned real cycles.
- **Baked container guidance rewritten** for the VM-IP reachability model: the VM IP is
  THE address for Mac/Chrome to reach workloads; it **rotates** so never hardcode it
  (read `$CLAUDEBOX_VM_IP`/`cb-browser ip` fresh — not in `allowedDevOrigins`,
  `server.allowedHosts`, CORS, `.env`, or test URLs); `localhost` demoted to a fragile,
  collision-prone fallback; and prefer `cb-browser cdp`/`script` over a hand-rolled
  `connectOverCDP` (which can trip on `Browser.setDownloadBehavior` vs a stock Chrome).
- Docs: [docs/design/browser-testing.md](docs/design/browser-testing.md) gains a CDP
  reachability + rotating-VM-IP tips section.

**Needs `make build`** (entrypoint change); the rebuild auto-recreates existing
containers on next run.

## [2.5.2] — 2026-07-07 _(fork)_

### Fixed
- **`browser-bridge up` now reaches an already-running claudebot.** The CDP bridge URL
  (`CLAUDEBOX_HOST_CDP_URL`) was injected **only** via `docker run -e`, so it never
  landed in a container that already existed — a restart is `docker start`, which can't
  add env, and there was no durable fallback (unlike auth/secrets). Bringing a bridge up
  had no effect until the container was recreated. Now the wrapper also writes the URL
  to a durable `.<container>-cdp` sidecar (empty when the bridge is down) that the
  entrypoint re-reads on every start — so `browser-bridge up`/`down` take effect on the
  next plain `claudebox` run, no recreation needed. The sidecar is a derived mirror of
  the marker (rewritten each invocation, self-heals to empty, removed by `destroy
  --purge`) — see [docs/design/browser-testing.md](docs/design/browser-testing.md).
  **Needs `make build`** (entrypoint change); the rebuild auto-recreates existing
  containers on next run.

## [2.5.1] — 2026-07-07 _(fork)_

### Fixed
- **Guard against running claudebot from inside `.claudebox`.** `cd`-ing into the
  metadata dir and running `claudebox` used to silently create a *stray* container that
  mounts `.claudebox` as the workspace (the VM/identity were still correct — the root is
  the git toplevel). Now the wrapper detects it, warns with the right `cd <project-root>`
  hint, and prompts (interactive) or aborts (non-interactive; override with
  `CLAUDEBOX_ALLOW_SUBDIR=1`). Host-only — no `make build` needed.

## [2.5.0] — 2026-07-07 _(fork)_

### Added
- **`CLAUDEBOX_NO_API_KEY=1`** — never send an `ANTHROPIC_API_KEY` into the container,
  even if one is exported on the Mac, so a claudebot uses your **Claude subscription**
  (browser OAuth / `claudebox setup-token`) instead of pay-per-token API billing. The
  wrapper drops the key; the entrypoint now **unsets** an empty auth value (rather than
  skipping it), so a key baked into an already-created container's env at `docker run`
  time is cleared too — the switch works on existing containers, not just fresh ones.

## [2.4.0] — 2026-07-07 _(fork)_

### Added
- **Profile system** — opt-in tool bundles per project. Declare `profiles: [typescript,
  python, go]` in `.claudebox/config.yml`; the entrypoint installs each matching baked
  installer (`/usr/local/lib/claudebox/profiles/<name>.sh`) once on first enable
  (marker-guarded, retries on offline failure), as the `claude` user. Ships
  `typescript` / `python` / `go` profiles (enable the respective `*-lsp` plugin; servers
  are baked). `claudebox profiles` lists enabled + available; `init.d/*.sh` stays the
  escape hatch. Policy — bake small/common LSP binaries, install heavy/niche per profile;
  the profile hides which. See [docs/design/profiles.md](docs/design/profiles.md).

## [2.3.0] — 2026-07-07 _(fork)_

### Added / Fixed
- **Bake the common LSP servers** into the full image so their Claude Code `*-lsp`
  plugins work — the plugins ship **no binary** (just a README descriptor), so they
  were silently non-functional without the server on PATH. Added
  **`typescript-language-server`** (TS/JS) and **`pyright`** (Python), joining the
  already-baked **`gopls`** (Go). Policy: small, common language servers are baked
  universally; heavy/niche ones stay per-profile (see task #14). Fixes the
  `examples/todo-app` TS-LSP hook, which installed the plugin but not its server.

## [2.2.0] — 2026-07-06 _(fork)_

Container-side convenience: a discoverable helper convention + an inside-the-container
`/claudebox` skill. **Requires `make build`** (image changes) to reach a claudebot.

### Added
- **`cb-*` convenience-command convention** — helpers the claudebot runs *inside* the
  container are named `cb-<name>`, carry a `# summary:` header, and are discovered by
  the new **`cb-help`** (baked). Baked helpers live in `/usr/local/bin`; per-project
  ones in `~/.claude/bin` (on PATH). `cb-browser` / `cb-report-bug` gained summaries.
  See [docs/design/convenience-scripts.md](docs/design/convenience-scripts.md).
- **Container-side `/claudebox` skill** — seeded into the claudebot by the entrypoint
  (rewritten each start so it stays current). A harness self-report from *inside*:
  version (`$CLAUDEBOX_VERSION`), `cb-help`, `~/CHANGELOG.md`, and the workspace/`cb-net`
  environment. (Distinct from the host `/claudebox` skill, which runs `claudebox info`.)
- The baked `CLAUDE.md` now tells the claudebot about `cb-help` and the `cb-*` convention.

## [2.1.0] — 2026-07-06 _(fork)_

Operability release — the day-to-day human/agent tooling on top of 2.0.0's core.

### Added
- **`claudebox info`** (alias `status`) — human at-a-glance dashboard: versions
  (wrapper / cb-infra / project image), the paths that matter (config.yml,
  secrets.env, per-project data dir), VM + container status, and network (VM IP,
  hostname, cb-net).
- **`/claudebox` Claude Code skill** — runs `claudebox info` from any project;
  shipped in the repo (`skills/`) and installed to `~/.claude/skills/` by
  `install.sh` (skip with `CLAUDEBOX_SKIP_SKILL=1`).
- **`CLAUDEBOX_CAFFEINATE=1`** — opt-in; keeps the Mac awake for the duration of a
  foreground claudebox session (interactive / programmatic) via `caffeinate -w $$`,
  so a long claudebot run doesn't stall when the machine sleeps and Colima suspends.
- **`claudebox destroy --purge`** — also delete the project's host data dir (session
  history, `--continue`, auth/secrets sidecars, settings) for a clean slate.
- **`claudebox vm usage` / `vm gc`** — per-VM disk footprint, and reclaim
  (orphaned-disk prune + **dangling (old) image prune** + `fstrim` of running cb-*
  VMs). `make build` also prunes the image it just superseded, so repeated builds
  don't pile up `<none>` images in cb-infra. `vm destroy` reaps the lima datadisk
  `colima delete` leaks.
- **`claudebox checkversion` severity** — classifies drift as MAJOR (must rebuild) /
  MINOR (should) / PATCH (optional).
- **Auto image propagation** — a rebuilt image auto-reseeds into a running project VM
  and the container is recreated on it (no manual `rmi`); session state preserved.
- **git identity fallback** — uses the host's `git config` when `CLAUDEBOX_GIT_*`
  are unset, so a fresh claudebot can always commit.
- **`network.hostname` discoverability** — `ip`/`net` and the generated config now
  suggest a friendly name, and **`claudebox net <hostname>`** sets it directly (no
  hand-editing YAML) then prints the `/etc/hosts` line.
- **`claudebox --help`** (`-h`) — a top-level usage summary of all commands + key env.

## [2.0.0] — 2026-07-06 _(fork)_

First versioned release of this fork. It opens the fork's own `2.x` line — chosen to
sit above upstream's `1.x` (highest pre-fork tag `v1.11.0`) so versions/tags never
collide and order coherently across the shared lineage. Changes from the upstream
fork point through `2.0.0` are **not itemized here** (they predate this policy — see
the git history / the README); from `2.0.0` on, every version bump gets an entry.

### Added
- **Semantic versioning** for the host↔image contract: a `VERSION` file +
  `CLAUDEBOX_VERSION` in `wrapper.sh` (kept in sync by a test) + an image stamp
  (`LABEL org.claudebox.version`). `claudebox version` prints the wrapper's semver;
  `claudebox checkversion` compares it against the claudebot image and warns on
  drift. See [docs/versioning.md](docs/versioning.md).

## [v1.11.0] — 2026-04-30

### Added
- **Telegram per-chat overrides** stored in `~/.claude/telegram_overrides.json`, persisting across bot restarts and trumping the YAML config:
  - `/model` — inline keyboard or `/model <name>`; choices: `haiku`, `sonnet`, `opus`, `opusplan`, `reset`.
  - `/effort` — same UX; choices: `low`, `medium`, `high`, `xhigh`, `max`, `reset` (verified against the official Claude CLI docs).
  - `/system_prompt [text|reset]` — show/set/clear system-prompt override per chat.
  - `/append_system_prompt [text|reset]` — same for the appended system prompt.
- `opusplan` model alias surfaced everywhere: telegram bot, OpenAI `/openai/v1/models`, MCP tool docstring, docs.
- `tests/test_cron_telegram.sh` — unit + integration tests for the cron/telegram bridge: round-trip message tracking, prune to 200 entries, no-`--continue` on cron replies, `CRON_SYSTEM_HINT` content, combined-entrypoint smoke test.
- `run-e2e-cron-telegram.sh` — end-to-end script (sources `tests/.env` for credentials) for the cron+telegram reply-context flow.

### Changed
- `get_chat_config()` merges in-memory + on-disk overrides on top of YAML defaults.
- `_apply_choice` / `_send_choice_keyboard` / `_BUTTON_HANDLERS` shared plumbing for keyboard-driven overrides.

### Security
- `run-e2e-cron-telegram.sh` now sources `tests/.env` instead of carrying hardcoded OAuth/bot tokens. (A previously-committed token in `v1.10.0`'s `run-test.sh` was auto-revoked by Anthropic's secret scanning; new token issued and stored only in gitignored `tests/.env`.)

## [v1.10.0] — 2026-04-29

### Added
- **Combined cron + telegram mode**: when both `CLAUDEBOX_MODE_CRON=1` and `CLAUDEBOX_MODE_TELEGRAM=1` are set, the entrypoint runs the cron scheduler in the background and the telegram bot in the foreground (trap kills cron when the bot exits).
- Cron yaml supports `telegram_chat_id` (root-level default + per-job override) — finished jobs post their result to Telegram.
- **Cron-reply context injection**: when a user replies to a cron notification in Telegram, the bot looks up the original job (name, fired_at, instruction, result) in `~/.claude/cron/telegram_messages.json` and prepends it to the prompt. Cron replies always run in a fresh session (no `--continue`); regular messages keep `--continue`.
- Chat-wide cron awareness: the most recent 10 cron runs are injected into every prompt's `--append-system-prompt` so Claude can answer questions about them without an explicit reply.
- `telegram_utils.py` shared module (`BOT_TOKEN`, `make_bot()`, `send_long()`); `send_long()` now returns the list of sent `Message` objects so the caller can capture `message_id`.
- `wrapper.sh` gained a named `_cron` container with start/stop/restart parity to `_prog`, plus an auth file.

## [v1.9.0] — 2026-04-29

### Added
- Cron jobs support `system_prompt` / `append_system_prompt` (root-level + per-job override).
- Template variables expanded at fire time: `{system_datetime}`, `{job_name}`.

## [v1.8.0] — 2026-04-29

### Added
- `claudebox mcp ...` wrapper passthrough (`list`, `add`, `remove`, …) so MCP server management works the same as bare `claude mcp`.
- Documentation covering MCP server scopes (project `.mcp.json`, user, local) with CLI examples.

## [v1.7.0] — 2026-04-29

### Added
- **Cron mode** (`CLAUDEBOX_MODE_CRON=1`): yaml-scheduled Claude jobs with sub-minute resolution, per-job history under `~/.claude/cron/history/<workspace-slug>/<ts>-<job>/`, overlap protection, and foreground logging.

### Changed
- Environment variable namespace renamed `CLAUDE_*` → `CLAUDEBOX_*`. Legacy `CLAUDE_*` names are still accepted as fallbacks for backwards compatibility.

## [v1.6.0] — 2026-04-29

### Added
- Proper standalone installer (`install.sh`) that drops in a working setup with one command.

## [v1.5.0] — 2026-04-29

### Fixed
- Misc release-blocking bugs.

## [v1.4.1] — 2026-04-29

### Fixed
- Installer script regressions; bumped pinned Claude CLI version.

## [v1.4.0] — 2026-04-16

### Changed
- Base image upgraded to **Ubuntu 24.04** (CVE reduction).
- Adopted DEB822 apt sources; dropped `apt-transport-https` (no longer needed).
- `pip3 --break-system-packages --ignore-installed` to work around PEP 668 + PyJWT conflict.
- `userdel ubuntu` before `useradd claude` to free UID 1000.
- `exa` → `eza` (exa is unmaintained); `mysql-client` → `default-mysql-client`.
- Dropped `python3-venv`.

## [v1.3.0] — 2026-04-16

### Added
- **Async run mode** in API: `POST /run` with `async: true`, `GET /run/result` for polling. Run IDs included on every response. Read-once result cache with 6-hour TTL. Cancel by `runId`. `/status` now lists active runs.

### Changed
- All API responses include `workspace`.
- Switched build apt mirror to Cloudflare for faster Docker builds.
- README updated with full response schemas.

### Fixed
- `asyncio.Lock` around run state to eliminate races.

## [v1.2.0] — 2026-04-11

### Security
- Telegram **path traversal** fix on file operations.
- Auth file mode hardened to `chmod 600`.
- Entrypoint **command-injection** fix via `printf %q` quoting.
- `jq` failure protection.
- Port number validation.
- Install script fail-safe.

### Changed
- `/status` response normalized to camelCase.
- Test isolation via `mktemp`.

## [v1.1.0] — 2026-04-11

### Added
- `make test` target.
- `.dockerignore` (faster, smaller build context).
- Test for entrypoint always-skills wiring.

### Changed
- Tests refactored to a table-driven layout with workspace-relative test dirs.
- README revamp.

## [v1.0.0] — 2026-04-11

### BREAKING
Project renamed from `docker-claude-code` → **`claudebox`**:
- Docker image: `psyb0t/docker-claude-code` → `psyb0t/claudebox`.
- Binary: `claude-code` → `claudebox`.
- SSH dir: `~/.ssh/claude-code` → `~/.ssh/claudebox`.
- GitHub repo: `psyb0t/docker-claudebox`.

## [v0.39.0] — 2026-04-11

### Added
- **Always-skills**: scan `~/.claude/.always-skills` for `SKILL.md` files and inject them (with file-path prefix) into every Claude invocation across interactive, programmatic, API, and OpenAI modes.

## [v0.38.0] — 2026-04-10

### Added
- Structured JSON logging (`ts`, `level`, `logger`, `func`, `line`, `file`, `msg`) across auth, `/run`, OpenAI, MCP, and image handling. `DEBUG=1` enables debug level.

## [v0.37.0] — 2026-04-10

### Added
- **OpenAI multimodal**: base64 + URL images saved to the workspace and forwarded to Claude.
- Real usage-token reporting on OpenAI responses.
- Multi-turn via conversation JSON file.
- `X-Claude-Append-System-Prompt` request header.

### Changed
- Extra/unknown OpenAI fields silently ignored.

## [v0.36.0] — 2026-04-10

### Changed
- All 24 tests in `ALL_TESTS`; every assertion now checks the response body, not just status codes.

## [v0.35.0] — 2026-04-10

### Fixed
- `streamable_http_app` for MCP.
- MCP lifespan registered via FastAPI.
- `stream-json` assistant-event parsing.
- `--continue` flag logic.
- MCP tests with proper session init.

## [v0.34.0] — 2026-04-10

### Changed
- OpenAI `/v1/models` returns bare aliases (`haiku`, `sonnet`, `opus`).
- Provider prefix (`openai/`, `claudebox/`) stripped from inbound model names.
- Tests use `$TEST_MODEL` instead of hardcoded values.

## [v0.33.0] — 2026-04-10

### Added
- **OpenAI-compatible adapter** at `/openai/v1` (streaming, custom headers, `reasoning_effort`).
- **MCP server** at `/mcp` exposing `claude_run`, file operations, and auth tools.
- Shared `_run_claude_text` helper.

## [v0.32.0] — 2026-04-07

### Changed
- camelCase response normalization across the board: `jsonpipe.py` normalizes `json` / `stream-json` / `json-verbose`, wrapper pipes all formats. Tests assert recursively against snake_case.

## [v0.31.0] — 2026-04-07

### Fixed
- `asyncio.StreamReader` 64KB-line crash in API.
- Truncate `json-verbose` tool results > 2K with sha256 hash.

## [v0.30.0 – v0.29.0] — 2026-04-07

### Added
- `outputFormat: json-verbose` — assembles `stream-json` into a single JSON document with a `turns` array showing all tool calls.

## [v0.28.0] — 2026-04-03

### Added
- `clear-session` wrapper command.

### Fixed
- `--no-continue` without prompt.

### Changed
- README env-var section restructured.

## [v0.27.0] — 2026-04-03

### Changed
- camelCase normalization rolled out further.

## [v0.26.0] — 2026-04-03

### Removed
- Claude Code Router (CCR) integration.

### Changed
- Bumped Claude CLI to 2.1.90.

## [v0.25.0] — 2026-04-03

### Changed
- API moved to camelCase.
- Auto-updates now opt-in.
- Bumped CLI to 2.1.89.

## [v0.24.0] — 2026-04-01

### Added
- `claudebox stop` wrapper command.

## [v0.23.1 – v0.23.0] — 2026-03-31

### Added
- Wrapper passthrough for utility commands: `--version`, `doctor`, `auth`.

### Changed
- Go bumped 1.25.5 → 1.26.1.

## [v0.22.0] — 2026-03-31

### Added
- System hint appended to all modes — informs Claude about container info, image variant, sudo access, bin path, and host-path mapping.

## [v0.21.x] — 2026-03-30/31

### Added
- `CLAUDE.md` template seeded into all workspaces (telegram, API, interactive).
- Makefile build targets.

### Fixed
- Telegram cancel-retry bug; better logging.
- API kills the Claude process on client disconnect (opt out via `fire_and_forget`).

## [v0.20.x] — 2026-03-30

### Added
- **Telegram bot mode** (`CLAUDE_MODE_TELEGRAM=1`): per-chat workspaces, file/photo/video/voice handling, command menu, HTML formatting with plain-text fallback.

### Fixed
- Empty-file crash; httpx polling-spam silenced; proper logging.
- Filters, media handlers, command menu wiring.

## [v0.19.0] — 2026-03-30

### Added
- `--no-continue` and `--resume` wrapper flags.

### Changed
- Bumped Claude CLI to 2.1.87.

## [v0.18.x] — 2026-03-28

### Changed
- Hardcoded `/workspaces` as the API root; removed `CLAUDE_MODE_API_ROOT_WORKSPACE` env var.

### Fixed
- Workspace permissions.

## [v0.17.0] — 2026-03-28

### Added
- `--effort` (reasoning effort) flag in wrapper and API.

### Removed
- `claude-code-router` support.

## [v0.16.x] — 2026-03-28

### Added
- API expansion: `/files` with path params (`GET`/`PUT`/`DELETE`), `/health`, `/status`, `/run/cancel`.
- `--system-prompt`, `--append-system-prompt`, `--json-schema` flags in wrapper + API.
- Graceful API shutdown.
- `--continue` automatic fallback when no prior session.

### Changed
- API output is now JSON-only.

## [v0.15.0] — 2026-03-28

### Added
- **API mode** (`CLAUDE_MODE_API=1`) — FastAPI server.
- Multi-stage Dockerfile: `minimal` and `full` variants; `CLAUDE_MINIMAL` runtime flag.
- `CLAUDE_MOUNT_*` extra volume mounts.
- Per-workspace `409` locking.

### Changed
- `wrapper.sh` extracted from `install.sh` for clarity.

## [v0.14.x] — 2026-03-09/19

### Added
- `CLAUDE_MOUNT_*` extra volume mounts (same-path default, or explicit `src:dest`).
- Container env notes + overwrite warning baked into `CLAUDE.md`.

### Fixed
- Permissions / `chown` cleanup.

## [v0.13.x] — 2026-03-01/03

### Added
- `~/.claude/bin` in `PATH` for custom user scripts.
- `~/.claude/init.d/` hooks fired on first container creation.
- `CLAUDE_ENV_*` passthrough.
- `CLAUDE_INSTALL_DIR`, `CLAUDE_SSH_DIR`, `DEBUG` env-var docs.

### Removed
- Ephemeral mode (programmatic uses its own container — ephemeral was redundant).

## [v0.12.0] — 2026-02-27

### Added
- `--model` flag for programmatic / ephemeral runs.
- All available models documented.

## [v0.11.x – v0.10.x] — 2026-02-27

### Added
- **Programmatic** and **ephemeral** modes.
- `--no-update` flag (file-signal based).
- Argument whitelist + container lock.
- `--continue` automatic fallback.

### Changed
- Background auto-updates disabled by default.
- Restart instead of attach to existing containers.
- Trust pre-accept on first run.
- Bumped Claude CLI to 2.1.62.

### Fixed
- Silenced output for programmatic / ephemeral runs.

## [v0.9.x] — 2026-01-08 → 2026-02-03

### Added
- Native Claude installer (no more npm).

### Fixed
- Runtime permission fixes.
- Misc bug fixes; README updates.

## [v0.8.0] — 2025-12-10

### Added
- pyenv with Python 3.12.
- Auto-generated `CLAUDE.md` so Claude knows what tools are available in the container.

## [v0.7.x – v0.6.0] — 2025-11-23 → 2025-12-08

### Added
- Pinned Claude CLI version for reproducible builds.

## [v0.5.x] — 2025-10-10/13

### Fixed
- DNS resolution issue.

### Changed
- Image rebuild.

## [v0.4.0 – v0.1.0] — 2025-06-14 → 2025-08-25

Initial development: base image, more bundled tooling, project bootstrap.

[v1.11.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.11.0
[v1.10.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.10.0
[v1.9.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.9.0
[v1.8.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.8.0
[v1.7.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.7.0
[v1.6.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.6.0
[v1.5.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.5.0
[v1.4.1]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.4.1
[v1.4.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.4.0
[v1.3.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.3.0
[v1.2.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.2.0
[v1.1.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.1.0
[v1.0.0]: https://github.com/psyb0t/docker-claudebox/releases/tag/v1.0.0
