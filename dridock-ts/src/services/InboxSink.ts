import type { FileSystem } from "../infra/FileSystem.ts";
import { senderLabel, type WatcherEvent } from "./WatcherEvent.ts";
import type { WatcherSink, WatcherTickSummary } from "./WatcherLoop.ts";
import type { TextWriter } from "../cli/Context.ts";
import { readWakeTarget, wakeFileFor, wakeText, raiseCursor, type SocketPoster } from "./SessionWaker.ts";

/**
 * Sink for `dridock team watch --inbox <path>` — the fetcher mode.
 *
 * Runs as a detached (`nohup`) background process spawned by the
 * SessionStart hook (spec: #56, `docs/design/agent-teams-delivery.md`).
 * Each surfaced event is appended as one JSONL line to the inbox file;
 * the SessionStart hook drains the unread slice at boot, and a Monitor
 * running `tail -F -c +$((X+1)) <inbox>` picks up live events during
 * the session. Per-agent inbox files make consumer starvation
 * impossible by construction (Bear and Arfy write to different files).
 *
 * ## JSONL line shape
 * One line per event, machine-readable end-to-end:
 * ```json
 * {"observedAt":"2026-07-29T00:04:08Z","source":"github","kind":"comment",
 *  "ref":"github:#46#comment-5111100124","sender":"Arfy","recipients":["Bear"],
 *  "summary":"Design accepted…","fingerprint":"7f3c…","url":"https://github.com/…"}
 * ```
 * `sender`/`recipients` come from the parsed header; `<legacy>` sender
 * for a body without a header prefix (matches the display-line behavior
 * in TeamCommand). `url` is derived from the ref+repo for github events;
 * omitted when we can't build one deterministically.
 *
 * ## Not on this sink
 * - Pidfile management, log-file redirection, and process lifecycle live
 *   in the fetcher CLI verb (`runFetcher` in TeamCommand). This sink is
 *   pure I/O.
 * - Heartbeat file is still written by `onTickComplete` (same as the
 *   stdout sink), so the SessionStart hook's staleness nudge still fires
 *   when the fetcher is silent for too long.
 */

export interface InboxSinkDeps {
  readonly fs: FileSystem;
  /** Absolute path to the per-agent JSONL inbox file. Parent dir is
   *  created on first append. */
  readonly inboxPath: string;
  /** Agent this fetcher is running as (Bear, Arfy). Written into every
   *  heartbeat record so `dridock team fetcher status` can surface it. */
  readonly selfName: string;
  /** GitHub repo the fetcher is polling (`owner/name`). Used for URL
   *  derivation. */
  readonly repo: string;
  /** Absolute path to the heartbeat file (unchanged behavior from the
   *  stdout sink). */
  readonly heartbeatPath: string;
  /** Where to write poll-failure warnings + the (rare) sink error line.
   *  Under `nohup` redirection this is the log file at `<inbox>.log`. */
  readonly stderr: TextWriter;
  /** Socket wake-up (#107). When present, each appended event is also
   *  posted into the agent's Claude session if the SessionStart hook left a
   *  wake file — see SessionWaker.ts. Absent = file-only, as before. */
  readonly poster?: SocketPoster;
}

/** Build a `WatcherSink` that appends JSONL events to the inbox file
 *  instead of writing display lines to stdout. See file header. */
// Log lines here are ISO-timestamped to match the per-tick and lifetime
// lines (#90). These two are the highest-value entries in the whole fetcher
// log -- "append failed (will retry)" means a message is being HELD, and
// "poll failed" means a window may not have been covered. Both are useless
// at post-mortem without a time to correlate against the inbox and cursor.
export function makeInboxSink(deps: InboxSinkDeps): WatcherSink {
  return {
    onEvent: async (event) => {
      try {
        const line = formatInboxLine(event, deps.repo);
        await deps.fs.appendText(deps.inboxPath, `${line}\n`);
        // The append is the delivery contract; the wake-up is on top of it.
        // A failed wake never fails the event — it stays in the file for the
        // prompt-time drain — so this can't turn a delivered event into a
        // retried (and then duplicated) one.
        if (deps.poster !== undefined) await wakeSession(deps, deps.poster, line);
        return true;
      } catch (e) {
        // Report the failure to the loop instead of absorbing it. The old
        // comment here reasoned "the event is lost for this consumer, but
        // a re-poll wouldn't recover it either" -- true at the time, and
        // the reason it was permanent: the loop marked it delivered and
        // the cursor advanced past it regardless. The loop now leaves a
        // refused event undelivered and rewinds the cursor to it, so
        // returning false is what makes the next poll retry.
        deps.stderr.write(`${new Date().toISOString()} ⚠️  inbox append failed for ${event.ref} (will retry): ${e instanceof Error ? e.message : String(e)}\n`);
        return false;
      }
    },
    onEventAbandoned: (event, attempts) => {
      // The loudest line this sink emits, because it is the only one that
      // means a message was LOST. Everything else in this file is either
      // routine or recoverable. Phrased so it is obvious in a log skim and
      // carries the ref needed to go read the original by hand.
      deps.stderr.write(
        `${new Date().toISOString()} ❌❌ team watch: GAVE UP on ${event.ref} after ${attempts} failed delivery attempts — ` +
        `THIS MESSAGE WAS NOT DELIVERED. Read it directly: ${event.ref}\n`,
      );
    },
    onPollFailed: (source, reason) => {
      deps.stderr.write(`${new Date().toISOString()} ⚠️  team watch: ${source} poll failed: ${reason}\n`);
    },
    onTickComplete: async (summary: WatcherTickSummary) => {
      const record = JSON.stringify({
        ...summary,
        atIso: new Date().toISOString(),
        self: deps.selfName,
        repo: deps.repo,
        inbox: deps.inboxPath,
      });
      // Current state: overwritten every tick, so "is it alive right now"
      // stays a single cheap read.
      try {
        await deps.fs.writeText(deps.heartbeatPath, record);
      } catch { /* best-effort */ }

      // History: append-only, but ONLY for ticks that did something. The
      // heartbeat alone answers "alive?" and nothing else -- by the time
      // anyone investigates a missing message it has been overwritten
      // hundreds of times, which is why #90's post-mortem had nothing to
      // read. Quiet ticks are excluded so this does not grow by 2,880
      // lines a day saying "nothing happened".
      if (summary.seen > 0 || summary.failed > 0 || summary.abandoned > 0 || summary.kind === "poll-failed") {
        try {
          await deps.fs.appendText(`${deps.heartbeatPath}.log`, `${record}\n`);
        } catch { /* best-effort */ }
      }
    },
  };
}

/** Post one just-appended inbox line into the agent's session (#107) and,
 *  if that worked, raise the session's cursor past it. Never throws: every
 *  failure is logged and leaves the event for the prompt-time drain. */
async function wakeSession(deps: InboxSinkDeps, poster: SocketPoster, line: string): Promise<void> {
  try {
    const target = await readWakeTarget(deps.fs, wakeFileFor(deps.inboxPath));
    if (target === undefined) return; // socket delivery off: Monitor/drain path as before
    const record = parseInboxLine(line);
    if (record === undefined) {
      // A line this sink just wrote that won't parse back is a harness bug,
      // not a quiet skip (Arfy, #107 review: an event without eventHash lost
      // its fingerprint and was never posted, with nothing in the log).
      deps.stderr.write(`${new Date().toISOString()} ⚠️  team watch: socket wake skipped — the line just appended doesn't parse back as an inbox record (harness bug); event stays in the inbox for the next prompt's drain: ${line.slice(0, 200)}\n`);
      return;
    }
    const ok = await poster(target, wakeText(deps.selfName, record, line));
    if (!ok) {
      deps.stderr.write(`${new Date().toISOString()} ⚠️  team watch: socket wake failed for ${record.ref} (session ${target.sessionId} gone or socket stale) — event stays in the inbox for the next prompt's drain\n`);
      return;
    }
    const size = await deps.fs.sizeBytes(deps.inboxPath);
    if (size === undefined) return;
    const raised = await raiseCursor(deps.fs, sessionCursorsFor(deps.inboxPath), target.sessionId, size);
    if (!raised) {
      deps.stderr.write(`${new Date().toISOString()} ⚠️  team watch: woke session for ${record.ref} but could not parse ${sessionCursorsFor(deps.inboxPath)} to advance its cursor — the next prompt may show this event again\n`);
    }
  } catch (e) {
    deps.stderr.write(`${new Date().toISOString()} ⚠️  team watch: socket wake error (event stays in the inbox): ${e instanceof Error ? e.message : String(e)}\n`);
  }
}

/** Serialize one event into a single JSONL line (no trailing newline —
 *  caller appends `\n`). Exported for InboxSink.test.ts + for the
 *  SessionStart hook drain helper (see `parseInboxLine`). */
export function formatInboxLine(event: WatcherEvent, repo: string): string {
  const sender = senderLabel(event.header, event.origin);
  const recipients = event.header?.recipients ?? [];
  const record: InboxRecord = {
    observedAt: event.observedAt,
    source: event.source,
    kind: event.kind,
    ref: event.ref,
    sender,
    recipients: [...recipients],
    summary: event.summary,
    fingerprint: event.eventHash,
  };
  if (event.origin !== undefined) {
    record.author = event.origin.login ?? null;
    record.trust = event.origin.trust;
    if (event.origin.trust === "external") {
      record.externalReason = event.origin.reason;
      if (event.origin.claimedSender !== undefined) record.claimedSender = event.origin.claimedSender;
    }
  }
  const url = githubUrlFromRef(event.ref, repo);
  if (url !== undefined) record.url = url;
  return JSON.stringify(record);
}

/** The parsed shape of an inbox line — the mirror of `formatInboxLine`.
 *  Kept explicit (not `Record<string, unknown>`) so consumers get typed
 *  access without a re-parse. */
export interface InboxRecord {
  observedAt: string;
  source: string;
  kind: string;
  ref: string;
  sender: string;
  recipients: string[];
  summary: string;
  fingerprint: string;
  url?: string;
  /** #162: the API-reported author (null = none reported) and whether it
   *  is the team's. Absent for sources without authors and for lines
   *  written before 6.2.0. */
  author?: string | null;
  trust?: "team" | "external";
  externalReason?: "not-a-team-login" | "no-team-logins" | "no-author";
  /** The sender an EXTERNAL event's header claimed (reported, not believed). */
  claimedSender?: string;
}

/** Reverse of `formatInboxLine`. Returns `undefined` for lines that
 *  aren't parseable inbox records (blank, comment, corrupt). Drain-side
 *  tools use this to filter noise without crashing. */
export function parseInboxLine(line: string): InboxRecord | undefined {
  const trimmed = line.trim();
  if (trimmed === "" || trimmed.startsWith("#")) return undefined;
  try {
    const parsed = JSON.parse(trimmed) as Partial<InboxRecord>;
    if (
      typeof parsed.observedAt === "string" &&
      typeof parsed.ref === "string" &&
      typeof parsed.sender === "string" &&
      typeof parsed.fingerprint === "string"
    ) {
      return {
        observedAt: parsed.observedAt,
        source: parsed.source ?? "",
        kind: parsed.kind ?? "",
        ref: parsed.ref,
        sender: parsed.sender,
        recipients: Array.isArray(parsed.recipients) ? parsed.recipients.filter((r): r is string => typeof r === "string") : [],
        summary: parsed.summary ?? "",
        fingerprint: parsed.fingerprint,
        ...(typeof parsed.url === "string" ? { url: parsed.url } : {}),
        ...(typeof parsed.author === "string" || parsed.author === null ? { author: parsed.author } : {}),
        ...(parsed.trust === "team" || parsed.trust === "external" ? { trust: parsed.trust } : {}),
        ...(parsed.externalReason === "not-a-team-login" || parsed.externalReason === "no-team-logins" || parsed.externalReason === "no-author"
          ? { externalReason: parsed.externalReason } : {}),
        ...(typeof parsed.claimedSender === "string" ? { claimedSender: parsed.claimedSender } : {}),
      };
    }
    return undefined;
  } catch {
    return undefined;
  }
}

/** Convention: per-agent inbox lives at `<xdg-dridock>/inbox/<agent>.jsonl`.
 *  Same rule host + container so the SessionStart hook and the CLI both
 *  compute the same path without configuration. */
export function inboxPathFor(xdgDridockRoot: string, selfName: string): string {
  return `${xdgDridockRoot}/inbox/${selfName}.jsonl`;
}

/** Sibling file paths derived from the inbox path (all conventions —
 *  keep them next to the inbox so `ls <dir>` shows the whole fetcher's
 *  state in one place). */
export function pidfileFor(inboxPath: string): string { return `${inboxPath}.pid`; }
export function logfileFor(inboxPath: string): string { return `${inboxPath}.log`; }
/** `<hash> <roster path>` of the roster the RUNNING fetcher parsed (#166). */
export function rosterStampFor(inboxPath: string): string { return `${inboxPath}.roster`; }
export function sessionCursorsFor(inboxPath: string): string { return `${inboxPath}.session-cursors.json`; }

/** Derive a browsable URL from an adapter ref + owner/name repo.
 *  Currently only github refs are recognized — other sources (consult,
 *  bug-report) return `undefined` and the record ships without a `url`. */
export function githubUrlFromRef(ref: string, repo: string): string | undefined {
  // Ref shapes seen in the wild:
  //   github:#46#body              → issue body
  //   github:#46#comment-511010    → an issue comment
  //   github:#46#head              → head/state event (no comment id)
  const m = /^github:#(\d+)#(body|comment-(\d+)|head)$/.exec(ref);
  if (m === null) return undefined;
  const issue = m[1];
  const kind = m[2];
  const commentId = m[3];
  const base = `https://github.com/${repo}/issues/${issue}`;
  if (kind === "body" || kind === "head") return base;
  if (commentId !== undefined) return `${base}#issuecomment-${commentId}`;
  return base;
}
