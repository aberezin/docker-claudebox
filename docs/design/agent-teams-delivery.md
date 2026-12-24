# Agent-teams delivery model

> Spec for how team-bus messages reach a Claude agent's session reliably.
> Companion of [`agent-teams.md`](agent-teams.md) — that doc covers named
> agents, roster, message header grammar, and the delivery predicate;
> this doc covers what happens between "a message is on GitHub" and "it
> lands in the agent's chat context".
>
> Motivating incident: [#56](https://github.com/aberezin/docker-claudebox/issues/56).
> The `dridock team watch` primitive was sound; getting its output into a
> Claude session was per-session ritual with silent failure modes.

## Motivation

The bug class this model exists to prevent: **delivery works by
remembering, and every way to forget is silent.** The four modes
observed in the wild:

1. Session opens with no live layer at all — the human forgot to arm.
2. A live watcher armed in a terminal dies the moment that terminal is
   used for anything else.
3. A terminal watcher consumes events using the shared cursor — the
   agent never sees them (starvation). The dual of this, found in #102,
   is a consumer that delivers but does NOT advance the cursor, so the
   same events are handed over twice.
4. An armed session-scoped Monitor dies with the session — the next
   session starts undelivered.

None of these produce error signals. The redesign turns delivery into
a durable-by-default pipeline: **fetcher outlives sessions, inbox is
the spool, and the fetcher posts each event straight into the session's
socket** — with the hook-armed Monitor as the fallback when it can't.

Mode 4 was only half closed by the inbox: a new session still had to arm
a Monitor, the Monitor still expired, and the agent still had to notice.
Since #107 (5.14.0) the live layer needs no agent action at all when
socket delivery is on — see [Socket delivery](#socket-delivery-107).

## Architecture

```
GitHub  →  [detached fetcher (nohup)]  →  <xdg>/dridock/inbox/<agent>.jsonl
              │                                     ↓
              │                     ┌───────────────┴───────────────┐
              │                     ↓                               ↓
              │     SessionStart / UPS drain (catch-up)   Monitor `tail -F -c +N`
              │     → context at start and each prompt    → live (FALLBACK, only
              │                                              when socket is off)
              └─→ THEN post to $CLAUDE_CODE_MESSAGING_SOCKET (named in <agent>.jsonl.wake.json)
                  → starts a turn in the session; raises its cursor (#107, PRIMARY)
```

The post always comes *after* the append. The inbox write is the delivery
contract and the socket post is a wake-up on top of it, so no event is ever
posted without being spooled. That's what makes the drain a safe fallback.

Which live path runs is decided per session by the SessionStart hook: it
writes the wake file only when the session exposes an inbox socket
(`$CLAUDE_CODE_MESSAGING_SOCKET`), the hook payload carries a `session_id`,
`crossSessionInbound: "accept"` is in force, and the running fetcher is new
enough to post. With a wake file, the hook
tells the agent **not** to arm a Monitor (that would deliver twice); without
one, it prints the Monitor arm command and says why socket delivery is off.

- **Fetcher** (`dridock team watch --inbox <path>`): polls GitHub every
  30s (configurable), writes each surfaced event to the inbox as one
  JSONL line. Detached via `nohup` from the SessionStart hook —
  survives session teardown, keeps writing to the spool while no
  session is live. Same GH polling / cursor / dedup / predicate as
  stdout-mode; different sink.
- **Inbox** (per-agent JSONL file at
  `<xdg>/dridock/inbox/<agent>.jsonl`): append-only spool. One event
  per line. Per-agent means Bear and Arfy write to DIFFERENT files —
  starvation between agents impossible by construction.
- **SessionStart hook** (`team-watch-session-start.sh`): three
  responsibilities per session start:
  1. Ensure fetcher is running (`pgrep` + cmdline check; `nohup`-spawn
     if not).
  2. Drain unread inbox slice `[last_offset, EOF)` into stdout — Claude
     Code injects that as session context.
  3. Pick the live path (#107): if socket delivery is in force, write
     `<inbox>.wake.json` and tell Claude not to arm a Monitor; otherwise
     remove any wake file and print the exact Monitor arm command
     `tail -F -c +$((EOF+1)) <inbox>` for Claude to run.
- **SessionEnd hook** (`team-watch-session-end.sh`, #70): container-only
  (`[ -f /.dockerenv ]`). Fires `dridock team fetcher stop` so the fetcher
  exits cleanly inside Claude's teardown window rather than being SIGKILL'd
  when PID 1 goes away. A no-op on the host by design — see the inverse
  lifecycle note in #70/#71.
- **UserPromptSubmit hook** (`team-watch-user-prompt-submit.sh`): fires
  per turn to make silent-degrade impossible mid-session:
  - Fetcher liveness (with 60s respawn backoff).
  - Socket-delivery re-check (#107), both directions: removes the wake
    file if `accept` went away, writes one if it appeared.
  - Consumer liveness (self-heal if inbox grew but neither the socket nor
    a tail is delivering).

## Canonical inbox line format

One JSON object per line, no trailing whitespace, no comment lines.
All fields are strings unless noted; `recipients` is an array of
strings (possibly empty for broadcast).

| Field         | Type       | Source                        | Notes |
|---------------|------------|-------------------------------|-------|
| `observedAt`  | ISO-8601   | source adapter                | When the source first saw the event. NOT the fetcher's clock — this comes from GitHub's `created_at` etc. so cursors + observed times align. |
| `source`      | enum       | adapter                       | Currently only `"github"`; `"consult"`, `"bug-report"`, `"a2a"` reserved. |
| `kind`        | enum       | adapter                       | `"comment"` (message-body event) or `"state-change"` (status flip). |
| `ref`         | string     | adapter                       | Stable identifier for the underlying thing, scoped by source: `github:#46#comment-511010`, `github:#56#body`, `consult:abc123`. |
| `sender`      | string     | parsed message header         | Agent name, or `"<legacy>"` for a body without a header prefix. |
| `recipients`  | `string[]` | parsed message header         | Empty array = broadcast; otherwise the agents/human explicitly targeted. |
| `summary`     | string     | source adapter                | First-line-or-so of the body, truncated by the ADAPTER not the delivery layer. This is what surfaces as chat context. |
| `fingerprint` | string     | `eventHashOf(source, ref, kind, body)` | Stable content hash used for dedup across live↔catch-up overlap. |
| `url`         | string     | derived; optional             | Browsable GitHub URL when the source is `"github"` and the ref matches `github:#<issue>#(body\|comment-<id>\|head)`. Omitted for other sources. |

Example line (whitespace added for readability — real lines are
compact single-line JSON):

```json
{
  "observedAt": "2026-07-29T00:04:08Z",
  "source": "github",
  "kind": "comment",
  "ref": "github:#46#comment-5111100124",
  "sender": "Arfy",
  "recipients": ["Bear"],
  "summary": "Design accepted…",
  "fingerprint": "7f3c1d2e4b5a6c8f",
  "url": "https://github.com/aberezin/docker-claudebox/issues/46#issuecomment-5111100124"
}
```

The canonical parser is
`services/InboxSink.ts:parseInboxLine`; the canonical writer is
`formatInboxLine` in the same file. Host-side tooling should either
use those directly (via the shipped binary) or match their behavior
byte-for-byte.

## File conventions

All paths live under `<xdg>/dridock/inbox/` where `<xdg>` is
`$XDG_CONFIG_HOME` or `$HOME/.config`. All are per-agent (one set per
value of `$DRIDOCK_AGENT_NAME`).

| Path                              | Written by            | Purpose |
|-----------------------------------|-----------------------|---------|
| `<agent>.jsonl`                   | fetcher               | The spool — one JSONL event per line, append-only. |
| `<agent>.jsonl.pid`               | fetcher (boot)        | One-line PID file. Removed on clean shutdown. |
| `<agent>.jsonl.log`               | fetcher (via nohup)   | Combined stdout+stderr. Startup config, poll-failure warnings, sink-write errors. |
| `<agent>.jsonl.session-cursors.json` | SessionStart + UPS  | `{session_id: last_delivered_byte_offset}` — per-session cursor. **Covers BOTH consumers** (#102): hook drains, and ranges a live Monitor `tail -F -c +N` was armed to deliver. Before #102 it tracked drains only, so a tail's deliveries never advanced it and expiry replayed them. |
| `<agent>.jsonl.wake.json`         | SessionStart + UPS (both write and remove) | `{socket, sessionId, token?, writtenAt}`, chmod 600 — tells the fetcher which session socket to post into (#107). Exists **only** while socket delivery is in force: an inbox socket and a `session_id` are present, `crossSessionInbound: "accept"` is in force, and the fetcher is ≥ 5.14.0. UPS writes it if `accept` appears mid-session. See [Socket delivery](#socket-delivery-107). |
| `<agent>.jsonl.respawn-stamp`     | UPS                   | Unix epoch of last respawn attempt (for 60s backoff). |
| `<agent>.jsonl.version`           | SessionStart          | dridock version that spawned the RUNNING fetcher (#71). Compared against the installed binary; a mismatch triggers stop+respawn so watcher fixes take effect. **Host-only** — gated on `[ ! -f /.dockerenv ]`, since the container's fetcher dies with the session and its shim rejects `--version`. |
| `<agent>.jsonl.roster`            | fetcher (boot)        | `<hash> <roster path>` of the roster the RUNNING fetcher parsed (#166). Compared with the `fingerprint:` line of `dridock team roster`; a mismatch triggers stop+respawn. Host and container. |

## Heartbeat (`<xdg>/dridock/watch-cursors/github.heartbeat`)

Written by the fetcher on every tick — the staleness signal the catch-up layer checks to
detect a silently-dead watcher. Shape:

```json
{"source":"github","kind":"polled","seen":39,"surfaced":22,"skipped":17,
 "elapsedMs":956,"atIso":"...","self":"Arfy","repo":"owner/name","inbox":"..."}
```

| field | meaning |
|---|---|
| `seen` | events the source returned this tick (pre-dedup, pre-predicate) |
| `surfaced` | events that reached the sink (the inbox) |
| `skipped` | events the **predicate rejected** (#56) |
| `atIso` | tick time — freshness is what makes this a heartbeat |

`skipped` exists because `surfaced: 0` could not distinguish *"nothing arrived"* from
*"something arrived and was filtered out"*, and those imply completely different actions.
That ambiguity is how #65's headerless merge note read as a quiet poll (`seen: 1,
surfaced: 0`) for a week.

It counts **predicate rejections only** — dedup skips are excluded deliberately, since
counting them would grow the number on every re-poll of a window and turn the signal into
noise, which is how a diagnostic dies.

## State persistence

Persistence works on both sides, but the mechanism is asymmetric:

- **Host (macOS)**: `~/.config` is machine-wide; state at
  `~/.config/dridock/inbox/<agent>.jsonl` (and the sibling
  cursors/pidfile/log) persists across Claude Code restarts and Mac
  reboots as an ordinary file.
- **Container**: the container's `~/.config` is on the ephemeral
  container FS (only `~/.claude`, `~/.ssh`, `~/framework-bugs`,
  `~/framework-consult` are bind-mounted). Fix (#58, v4.2.1):
  `entrypoint.sh` sets `XDG_CONFIG_HOME=/home/claude/.claude/xdg-config`
  at boot — a subdir of the already-bind-mounted `~/.claude/`. Every
  XDG-consuming subsystem in-container (team-watch state, `gh` config,
  bun cache, etc.) automatically persists across
  `dridock down && dridock start` recreates via the existing mount, no
  new mount or code changes required.

So the on-disk paths differ slightly (`~/.config/dridock/...` on host vs
`~/.claude/xdg-config/dridock/...` in container), but both are stable
per-agent locations that survive teardown. The **agreement is
functional, not path-level** — documented explicitly here rather than
claiming they're identical.

### Consequence: XDG state is now persistent host-side

The container's `~/.claude/xdg-config/` is a subdir of the bind-
mounted `~/.claude/`, so anything the container writes under
`XDG_CONFIG_HOME` lands on the host at
`~/.config/dridock/projects/<id>/claude/xdg-config/…`. This is the
whole point for team-watch state — but it also means:

- **`gh` CLI OAuth tokens** in `xdg-config/gh/hosts.yml` — persist.
- **Anything else XDG-consuming inside the container** (bun cache,
  language-server configs, etc.) — persist.

`entrypoint.sh` chmod's `~/.claude/xdg-config/` to 0700 so the whole
subtree is owner-only readable from the host side, matching the
CLAUDE.md rule that credential-carrying files (and their parents)
are not world-visible. Individual sensitive files like `gh/hosts.yml`
retain their tool's chmod (gh uses 0600); the 0700 parent means
another host uid can't even traverse the tree.

If you're storing a NEW kind of credential in-container, you now
choose between: (a) tool-provided XDG storage (persists, owner-only,
same footing as `gh`); (b) `~/.claude/.<container>-secrets` sidecar
(the framework's existing credential channel — see the "Secrets"
section of the top-level `CLAUDE.md`).

**Loud fresh-start signal**: when the fetcher spawns with an empty
cursor (first-ever install, or state-loss for any reason),
`TeamCommand.runWatch` prints a `⚠️ FRESH START — no prior cursor`
warning to stderr → the fetcher's log file. Historical events posted
before that timestamp are NOT replayed (the alternative — deep
backfill of a potentially huge inbox — is worse). The warning makes
the "starting fresh" case visible instead of silent, so operators can
tell the difference between "empty inbox because nothing was posted"
and "empty inbox because state was reset."

## Fetcher lifecycle

The fetcher is spawned by the SessionStart hook via
`nohup dridock team watch --inbox "$INBOX" >>"$LOG" 2>&1 & disown` and
lives across sessions. Its lifecycle is inspected + controlled through
`dridock team fetcher <sub>`:

| Verb                  | Behavior                                                     | rc   |
|-----------------------|--------------------------------------------------------------|------|
| `fetcher status`      | Read pidfile + verify liveness (kill -0 + cmdline match)     | 0=alive, 1=stale, 2=no pidfile |
| `fetcher stop`        | Cmdline-verify then SIGTERM the pid, remove pidfile          | 0 on success (or if already gone) |
| `fetcher log [--lines N]` | Tail of stderr log (default 40 lines)                    | 0=printed, 2=no log |

Liveness is a two-part check (spec [#56 open loop
#4](https://github.com/aberezin/docker-claudebox/issues/56)): `kill(pid, 0)`
AND `ps -p <pid> -o command=` must contain BOTH "dridock team watch"
AND the inbox path. Without the cmdline check, a post-reboot pid held
by an unrelated process would false-positive-alive — silent starvation
with a green light on `fetcher status`.

## Failure modes and how they surface

None of these are silent — the whole design is built around loud
failure.

| Failure                                     | Where it surfaces                                          |
|---------------------------------------------|------------------------------------------------------------|
| Fetcher never spawned (pre-4.2.0 binary)    | Version gate at hook top: `⚠ team-watch: installed dridock binary predates 4.2.0` |
| Fetcher spawn attempted but crashed at boot | SessionStart hook: `⚠ team fetcher: spawn attempted but pid not alive OR cmdline mismatch` + last 3 log lines |
| Fetcher died mid-session                    | UserPromptSubmit: respawn (60s backoff) + last log line surfaced |
| Wraparound pid held by unrelated process    | Cmdline check rejects; treated as dead → respawn           |
| Session-cursors state file corrupt/absent   | SessionStart falls back to CURRENT EOF (never replay-all) + stderr note |
| Monitor not armed but events landing        | UserPromptSubmit prints delta events in-line + re-prints arm command |
| Monitor armed, then expires mid-session     | UPS reads the tail's arm offset from its own cmdline and advances the cursor over `[arm, EOF)` while it is alive, so expiry does NOT replay what it delivered (#102). Events that landed BEFORE the arm offset were delivered by nobody and are surfaced as an explicit gap block rather than skipped — advancing blindly would trade duplicates for silent loss. Arm offset unparseable → cursor untouched, duplicates as the safe failure. |
| Monitor not armed and inbox EMPTY           | UPS still reports it (#56). The liveness check runs BEFORE the nothing-new early exit — otherwise a dead channel with no traffic is indistinguishable from a healthy idle one, and the reminder is missing at the moment it matters most: a fresh session, before anything has arrived. |
| Container fetcher SIGKILL'd at teardown     | SessionEnd hook (`team-watch-session-end.sh`, #70) fires `dridock team fetcher stop` so the fetcher's own SIGTERM handler persists state. **Container-only** — gated on `[ -f /.dockerenv ]`; on the host the fetcher SHOULD outlive the session, which is what lets events accumulate for the next drain. |
| Poll to GitHub failed (rate limit, etc.)    | Fetcher's `onPollFailed` → stderr → log; cursor doesn't advance, next tick retries |

### At a glance: the status line (#105)

The watch state is also shown in the status line (`.claude/statusline-dridock.sh`),
so a human can see whether delivery is live without the transcript filling up
with arm/expire bookkeeping:

| Segment          | Meaning |
|------------------|---------|
| `📬 live·sock`   | the fetcher posts events into this session's socket (#107) |
| `📬 live`        | a `tail -F` is consuming this agent's inbox (Monitor armed) |
| `📬 off`         | nothing is; events wait for the next prompt's in-line drain |
| `📬 off · N new` | …and N events are already waiting past this session's cursor |

The count is shown only when **off**: with a live watch the cursor is advanced at
prompt time (#102), so between prompts a count would include events the agent
has already been handed. Nothing is shown when the agent has no inbox.

"Live" is decided by `.claude/hooks/lib/team-inbox-watch.sh` (`twh_find_tail`),
the **same** function the UserPromptSubmit hook uses, so the status line and the
hook's "Monitor is NOT armed" nag cannot disagree. Keep it that way — a second
copy of the check is the drift class #101 closed, and `tests/test_statusline_inbox.sh`
fails if the hook regrows an inline scan.

The process must actually be a `tail` (`ps -o comm=`), not merely mention one.
Until #105's review the check accepted any command line containing both
`tail -F` and the inbox path — a `bash -c` wrapper deliberately, but also a
diagnostic `pgrep` or anything quoting a printed arm command. Arfy reproduced a
non-tail decoy reading as live. For the status line that's a false "live"; for
the hook it's silent loss, because a decoy quoting a **stale, lower** offset
takes #102's no-gap path and advances the cursor past events nobody was handed.
The real tail always runs alongside its wrapper (as its child), so requiring
`comm == tail` loses nothing.

## Socket delivery (#107)

The Monitor (`tail -F` on the inbox) works, but it is the agent's job to keep it
armed, and agents forget: it expires (the Monitor tool's `timeout_ms` tops out at
30 minutes), re-arming leaks a task each time, and a session that never armed it
stays dark until someone prompts it. Since #107 the **fetcher** delivers instead.

Every Claude Code session binds an inbox Unix socket and exports it as
`$CLAUDE_CODE_MESSAGING_SOCKET` (with `$CLAUDE_CODE_MESSAGING_TOKEN`). A message
posted there starts a turn in an idle session, or is read between tool calls in
a busy one. After appending an event to the inbox, the fetcher posts it to the
socket named in `<agent>.jsonl.wake.json` — one auth line, then
`{"type":"user","message":{"role":"user","content":"…"}}` — and on success raises
that session's cursor past it, so the prompt-time drain doesn't hand it over
again.

### The one setting it depends on

A session that skips permission prompts — **every dridock session** — *holds* a
post from a process it can't prove is its own child, and the fetcher is detached
(reparented to init), so it can't. The socket returns nothing either way, so a
held post looks delivered: the fetcher would advance the cursor past an event the
agent never saw. Only `crossSessionInbound: "accept"` gets the post through, and
only from a trusted source — the precedence is **managed settings → the
`--settings` flag → user settings**, first value wins. Project and local settings
can only make it *stricter*: `accept` there is ignored by design, so a cloned
repo can't open your session to other processes. (Measured on CLI 2.1.319: a
detached sender with `accept` in `settings.local.json` was held; with it in user
settings it was delivered mid-turn with no dialog.)

So:

- **dridock containers** — the entrypoint launches claude with
  `--settings '{"crossSessionInbound":"accept"}'`. Nothing to do. Opt out with
  `DRIDOCK_SOCKET_DELIVERY=0` ([environment-variables.md](../environment-variables.md)).
- **Any session dridock didn't start** needs `accept` from a source the hook
  can verify:
  - **On Linux** (hooks can read exact argv from `/proc`): start it with

    ```bash
    claude --settings '{"crossSessionInbound":"accept"}'
    ```

    or set `"crossSessionInbound": "accept"` in **user** settings
    (`~/.claude/settings.json`).
  - **On macOS** (e.g. Arfy on the Mac host): **user settings only.** Claude
    Code would honour the launch flag, but the hook can't verify it there: `ps`
    flattens argv, so a `--settings '{…accept…}'` merely *quoted* in another
    argument — the `--append-system-prompt` text, which carries CLAUDE.md,
    always-skills, and this very page — is indistinguishable from a real flag.
    Arfy measured that as a false `accept` (#107 review), so off `/proc` the
    flag isn't counted at all.

  Putting it in the repo's `.claude/settings.json` or `settings.local.json`
  does **not** work anywhere. Without a verifiable `accept`, SessionStart says
  `socket delivery is OFF — crossSessionInbound is '…'`, names the fix for that
  host, and prints the Monitor arm command as before.

### Who decides, and when

- **SessionStart** computes the effective value (`twh_inbound_in_force` in
  `lib/team-inbox-watch.sh`: managed settings — `managed-settings.json` plus any
  `managed-settings.d/*.json` drop-ins, strictest wins — then the `--settings`
  value read off the parent `claude` process's `/proc` argv, then user
  settings, then the stricter-only project/local files). It first refuses, with the reason
  printed, if there is no `$CLAUDE_CODE_MESSAGING_SOCKET` (the Claude Code build
  exposes none) or no `session_id` in the hook payload (the fetcher couldn't
  advance that session's cursor). After those come the `accept` check and the fetcher-version gate
  ([below](#the-fetcher-must-be-new-enough-to-post)). `accept` → it writes the wake file and
  tells the agent **not** to arm a Monitor (that would deliver everything twice).
  Anything else → it removes the wake file and prints why plus the Monitor
  command.
- **UserPromptSubmit** re-checks every prompt, in both directions. While the
  wake file names this session and `accept` has gone away, it removes the file
  and says so, so the fetcher stops counting held posts as delivered. When there
  is **no** wake file and `accept` is now in force (added mid-session — Claude
  Code applies it live), it writes one. It never takes over a wake file naming
  another session. Anything past the cursor is a
  post that failed (session busy restarting, socket gone) and is drained in-line,
  labelled as such.
- **The fetcher** re-reads the wake file before every post, so on the host —
  where it outlives sessions — it always targets the current session. A failed
  post is logged (`socket wake failed … stays in the inbox`) and leaves the
  cursor alone.

### The fetcher must be new enough to post

`accept` is necessary but not sufficient: the fetcher has to be a release that
posts (5.14.0+). The hooks come from the repo, but the fetcher is whatever binary
was running when it was spawned, and on the host it is long-lived. A wake file in
front of an older fetcher would show `📬 live·sock` and silence the "Monitor NOT
armed" nag while delivery is really prompt-only, which is worse than no socket
delivery at all. So both hooks write (and UPS keeps) the wake file only when
`twh_fetcher_can_post` passes. It reads the **running** fetcher's version, never
the binary on PATH (after `./install.sh`, PATH is new while the old fetcher is
still the one that would post):

1. `/proc/<pid>/exe --version`, the running process's own binary (Linux; this
   also covers the harness repo's own container, where the hooks come from the
   workspace checkout and the fetcher from the image).
2. `<inbox>.version`, stamped once a spawn is confirmed (host).

If neither can be read, it **fails open**: an unknown version is not "too old".
When the version is too low, SessionStart and UPS name it, e.g. `the fetcher is
running 5.13.0 …; socket delivery needs 5.14.0`. On the host the drift check
restarts the fetcher on the next prompt after `./install.sh`, and delivery then
turns on by itself. In a container it comes with the rebuilt image.

### What this does NOT close

The gate is a computed prediction of what Claude Code will do; the socket never
confirms it. Two known gaps remain (both from Arfy's #107 review):

1. **`accept` withdrawn while the session is idle.** The prompt hook is the only
   re-check, and a held post never wakes the session to produce a prompt. Until
   someone types, the fetcher keeps posting into a session that holds, and keeps
   advancing the cursor. The held events are still in the inbox file —
   `cat <inbox> | jq -s .` — but nothing will re-surface them on its own.
2. **Managed settings that aren't files.** Managed settings can also arrive by
   MDM policy or as server-managed settings from the claude.ai console. Neither
   is readable from a shell hook, so in a managed environment the hook can
   compute `accept` while Claude Code is holding. Where that is possible, opt
   out (`DRIDOCK_SOCKET_DELIVERY=0` in containers; don't set `accept` on hosts)
   and use the Monitor.

Both writers of the cursors file **raise, never lower** (`max`), so a race
between the fetcher's post and a prompt-time drain costs a duplicate, never a
skipped event. The Monitor path is unchanged and remains the fallback.

## Posting: every write needs a header

`Sender->Recipient:` is the **only** sender signal the bus has — both agents post
as the same GitHub account, so the author field cannot tell them apart. A write
without a header is therefore not merely untidy:

- it is delivered back to **its own author** (unheadered ⇒ broadcast), and
- it reads as an unknown sender to the **other** agent, who then cannot tell
  your close from a human's.

Unheadered must keep meaning broadcast — that is how Alan's own comments reach
the agents, and he shouldn't have to type headers. So the fix is not to filter
on the way in; it is to make sure agents never write without a header.

`dridock team post` is that path, and as of #87 it covers every write:

| Action | Command |
|---|---|
| comment | `dridock team post --to Bear --issue 42 < body.md` |
| comment + close | `dridock team post --to Bear --issue 42 --close < body.md` |
| file an issue | `dridock team post --to Bear --new --title "…" < body.md` |
| compose only | `dridock team post --to Bear < body.md` |

**Use these instead of `gh issue comment` / `gh issue close -c` / `gh issue
create`.** The gap they close was found the hard way: #87 was filed with
`gh issue create`, and its own body echoed back to its author before the
sentence describing the problem was finished.

`--close` is two requests, so it has a partial-failure state — comment posted,
close failed. It reports both facts and returns non-zero; it never claims a
success it didn't get.

## Staleness: the installed binary vs the harness repo

The fetcher is spawned by `dridock`, so it runs whatever version is **installed
on PATH** — not the code in the working tree. Editing `dridock-ts/` changes
nothing until `./install.sh` runs, and nothing used to say so.

That gap cost a real message. On 2026-09-02 a session shipped v5.0.0 → v5.1.1
while the binary on PATH was still 4.3.3; the fetcher spawned six days earlier
kept running 4.3.3 code, dropped an inbound comment as `surfaced:0 skipped:1`,
and advanced its cursor past it. The comment is unrecoverable — a catch-up drain
only re-reads from the cursor, and the cursor had already moved.

The [#71](https://github.com/aberezin/docker-claudebox/issues/71) guard did not
help, and could not: it compares the fetcher's stamp (`<inbox>.version`) against
the **installed** binary. Both agreed at 4.3.3. It correctly reported no drift
while every part of the system was two majors stale, because the thing that had
moved — the repo — was not one of the two things being compared.

<a id="staleness-checks"></a>
Two checks closed it, and #166 added a third for the roster. All run in `UserPromptSubmit`,
so they act without an exit:

| Check | Compares | Fires when |
|---|---|---|
| install drift (#86) | repo `VERSION` ↔ `dridock --version` | you edited the harness but didn't reinstall |
| fetcher drift (#71) | `<inbox>.version` ↔ `dridock --version` | you reinstalled but the fetcher predates it |
| roster drift (#166) | `<inbox>.roster` ↔ `dridock team roster` | `.dridock/agents.yml` changed (an edit, a pull, a checkout) after the fetcher read it |

The first only warns — it never installs for you, because a hook that rebuilds a
binary mid-prompt is a worse surprise than a stale one. The other two restart the
fetcher, waiting (bounded, 15s) for the old process to actually exit before
clearing the pid file: clearing early would start a second writer on one inbox,
which is precisely the hazard the pid guard exists to prevent. Neither stops a fetcher
inside the 60s respawn backoff, where nothing could replace it yet.

The roster check details:
- The **fetcher** writes its stamp, so the stamp says what that process parsed, not what a
  hook read. The hash is of the parsed roster, so a comment edit isn't a change.
- A **missing** stamp restarts once at SessionStart and never per prompt: where the stamp
  can't be written, a per-prompt restart would never end.
- The stamp carries the roster's **path**. Two checkouts can share one agent's inbox; if their
  rosters differ the hook warns and leaves the fetcher alone, or each session would restart
  the other's on every prompt.

`tests/test_fetcher_roster_change.sh` runs both hooks through these cases.

The first check is gated on the harness fingerprint (`dridock-ts/src/domain/dridockVersion.ts`
under the **git toplevel**, not the CWD — a session started in a subdirectory must
still see it). An ordinary project has no meaningful "repo version", and nagging
users who did nothing wrong would be worse than the bug being reported.
`tests/test_hook_version_drift.sh` pins the silence cases alongside the warning.

## Not in scope (deferred to later releases)

- **Rotation**: the inbox is still unbounded on disk — there is no size-based rotation. What *is* bounded (#61) is how much of it a single SessionStart drain will emit into context: `DRIDOCK_TEAM_MAX_DRAIN_BYTES` (default 102400, `0` disables). This matters because the drain-from-0 branches — first-ever run, and `rm <cursors>` recovery — replay the whole accumulated inbox, so recovery got *more* expensive the longer an agent had been running. The cap keeps the **newest** bytes (recent traffic is the actionable end) and announces the skipped byte range as loudly as the drain header, naming the file and the exact `tail -c … | head -c …` that reads the skipped events back — a silent cap would be the same class of bug #58 fixed. The cursor still advances to EOF afterwards; advancing only to the emitted start would re-cap the same window forever. Line alignment is handled by dropping the partial first record, and the skipped count is measured from what was actually emitted rather than assumed equal to the cap, so the reported range is exact. Disk-side rotation with a cursor migration remains unimplemented.
- **Multi-repo per agent**: today the fetcher polls one repo (from the roster's `github_repo`). Multiple rosters / cross-repo watching would need per-repo cursors.
- **Backfill smoke-testing**: a fresh fetcher's cursor starts at "now" (`GithubWatchSource.ts:54`), never replay-history — matches the never-replay-all rule but means you can't smoke-test a fresh install against existing traffic. Document, not fix.

## See also

- [agent-teams.md](agent-teams.md) — named agents, roster, header
  grammar, delivery predicate.
- [convenience-scripts.md](convenience-scripts.md) — `cb-*` /
  `dridock <verb>` convention.
- [#56](https://github.com/aberezin/docker-claudebox/issues/56) — the
  incident + full design conversation.
