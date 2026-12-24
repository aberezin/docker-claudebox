import { createHash } from "node:crypto";
import type { FileSystem } from "../infra/FileSystem.ts";

/**
 * Roster loader for `.dridock/agents.yml` — the per-project team
 * declaration per agent-teams.md §1.
 *
 * Zero-dep hand-rolled YAML parser for THIS specific shape only (list
 * of agent maps + optional scalar `human:`). Matches the parser
 * philosophy already used in `ProjectConfig.ts` (parseTopLevelString /
 * parseNestedYaml) rather than pulling in js-yaml. If the schema grows
 * beyond what a 40-line parser can handle, switch to `Bun.YAML.parse`
 * or `js-yaml` — both fit; the interface stays.
 *
 * Expected on-disk shape (per spec §1):
 * ```yaml
 * agents:
 *   - name: Bear
 *     role: principal-engineer
 *     environment: container
 *   - name: Arfy
 *     role: senior-qa
 *     environment: host-macos
 * human: Alan
 * ```
 */

export interface Agent {
  readonly name: string;
  readonly role?: string;
  readonly environment?: string;
}

export interface Roster {
  readonly agents: readonly Agent[];
  /** Team name. REQUIRED since 6.0 (#136; optional through 5.x).
   *  Names the team's shared scratch dir and namespaces it, so two teams
   *  on one machine can't collide. Slug-shaped because it becomes a path
   *  segment. */
  readonly team: string;
  readonly human?: string;
  /** Optional watch config — the GitHub repo `dridock team watch`
   *  polls for this team's messages. Format: `owner/name`. If unset,
   *  `team watch` requires `--repo` on the command line. Added for
   *  #46.d.3b; distinct from `.dridock/config.yml` `id`/`vm`/etc. */
  readonly githubRepo?: string;
  /** `github_logins: [login, …]` (#162) — the GitHub accounts whose posts
   *  count as the TEAM's. `team watch` believes a message header only from
   *  one of these; any other author is shown as EXTERNAL, whatever its header
   *  claims, because a header is text anyone can type on a public repo.
   *  Absent = no account is trusted (every GitHub event is external, with a
   *  nudge naming this field) — failing safe rather than trusting the world.
   *  Several agents may share one login (Bear and Arfy both post as Alan's
   *  account): the login separates the team from everyone else, the header
   *  separates agents within it. Stored lowercased; GitHub logins are
   *  case-insensitive. */
  readonly githubLogins?: readonly string[];
}

export interface RosterResolveResult {
  readonly selfName: string;
  /** Where the name came from — for diagnostics + audit-rule logging. */
  readonly source: "env" | "roster-single-agent";
}

export type RosterResolveError =
  | { readonly kind: "roster-missing"; readonly configPath: string }
  | { readonly kind: "no-env-and-multi-agent"; readonly candidates: readonly string[] }
  | { readonly kind: "env-not-in-roster"; readonly envValue: string; readonly rosterNames: readonly string[] };

/** Load and parse `.dridock/agents.yml` at `configPath`. Returns
 *  `undefined` if the file doesn't exist. Throws on malformed content
 *  (fail-loud — a mis-authored roster is a user-input error the caller
 *  needs to surface, not paper over). */
export async function loadRoster(fs: FileSystem, configPath: string): Promise<Roster | undefined> {
  const text = await fs.readTextOrUndefined(configPath);
  if (text === undefined) return undefined;
  return parseRoster(text);
}

/**
 * Short hash of what a roster MEANS (#166): two files that parse to the same
 * roster hash the same, so a comment or whitespace edit is not a change.
 *
 * Covers every field of the parsed `Roster`, by construction rather than by a
 * list: the fetcher's stamp exists to notice a roster it is no longer running
 * with, and a field someone adds later must not be silently left out of it.
 * `github_logins: []` and an absent key hash differently (JSON drops
 * `undefined`), as they should: one is a decision, the other gets a nudge.
 */
export function rosterFingerprint(roster: Roster): string {
  const sortKeys = (_k: string, v: unknown): unknown =>
    v !== null && typeof v === "object" && !Array.isArray(v)
      ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => (a < b ? -1 : 1)))
      : v;
  return createHash("sha256").update(JSON.stringify(roster, sortKeys)).digest("hex").slice(0, 16);
}

/**
 * Return the sole agent whose `environment` matches `env`, or `undefined`
 * if zero or more than one match. Used by `StartCommand` to auto-inject
 * `DRIDOCK_AGENT_NAME` at container spawn time when the roster has a
 * single `environment: container` agent (spec §1's canonical shape for
 * Bear+Arfy-style teams). Zero or multiple → skip auto-inject; the user
 * has to set `DRIDOCK_ENV_DRIDOCK_AGENT_NAME` explicitly.
 */
export function soleAgentByEnvironment(roster: Roster, env: string): string | undefined {
  const matches = roster.agents.filter((a) => a.environment === env);
  return matches.length === 1 ? matches[0]!.name : undefined;
}

/**
 * Resolve the agent name for THIS runtime — either from
 * `DRIDOCK_AGENT_NAME` env (authoritative when set) or by falling back
 * to a single-agent roster (unambiguous).
 *
 * Precedence:
 *   1. `DRIDOCK_AGENT_NAME` env is set + non-empty → validate against
 *      roster (must exist) → return.
 *   2. Env unset AND roster has exactly one agent → use that agent.
 *   3. Anything else → error (multi-agent roster + no env = ambiguous
 *      by construction; user must be explicit).
 *
 * "Set the env" is the answer for both Arfy (shell rc, macOS-host) and
 * Bear (container entrypoint / sidecar). The single-agent fallback is
 * for solo projects that don't feel the need to declare the env yet.
 */
export function resolveSelfName(
  env: Record<string, string | undefined>,
  roster: Roster,
): RosterResolveResult | RosterResolveError {
  const envValue = env["DRIDOCK_AGENT_NAME"];
  if (envValue !== undefined && envValue !== "") {
    if (!roster.agents.some((a) => a.name === envValue)) {
      return {
        kind: "env-not-in-roster",
        envValue,
        rosterNames: roster.agents.map((a) => a.name),
      };
    }
    return { selfName: envValue, source: "env" };
  }
  if (roster.agents.length === 1) {
    return { selfName: roster.agents[0]!.name, source: "roster-single-agent" };
  }
  return {
    kind: "no-env-and-multi-agent",
    candidates: roster.agents.map((a) => a.name),
  };
}

/**
 * Format a `RosterResolveError` as a human-facing multi-line message
 * for stderr. Callers pass this to `ctx.stderr.write` when they hit
 * the error branch. Kept out of `resolveSelfName` so the pure function
 * stays testable + composable.
 */
export function formatResolveError(err: RosterResolveError, configPath: string): string[] {
  switch (err.kind) {
    case "roster-missing":
      return [
        `❌ agent-teams: no roster at ${err.configPath}\n`,
        `   Create .dridock/agents.yml declaring your team (see docs/design/agent-teams.md §1).\n`,
      ];
    case "no-env-and-multi-agent":
      return [
        `❌ agent-teams: DRIDOCK_AGENT_NAME is unset and the roster has multiple agents:\n`,
        `     ${err.candidates.join(", ")}\n`,
        `   Set DRIDOCK_AGENT_NAME to one of the above so this runtime knows which agent it is.\n`,
        `   (Host: export DRIDOCK_AGENT_NAME=<name> in ~/.zshrc or ~/.bashrc.\n`,
        `    Container: set it in the entrypoint or via DRIDOCK_ENV_DRIDOCK_AGENT_NAME on start.)\n`,
      ];
    case "env-not-in-roster":
      return [
        `❌ agent-teams: DRIDOCK_AGENT_NAME='${err.envValue}' isn't in the roster.\n`,
        `   Roster has: ${err.rosterNames.join(", ")} — pick one, or add '${err.envValue}' to ${configPath}.\n`,
      ];
  }
}

/* ─────────────────────────────────────────────────────────────────────
 * Internals — the hand-rolled YAML parser for THIS shape only.
 * ─────────────────────────────────────────────────────────────────────
 */

/**
 * Parse the `.dridock/agents.yml` text. Extracted from `loadRoster`
 * for direct unit-testing without needing to seed a FileSystem.
 *
 * Grammar covered (deliberately narrow):
 *   - `key: value` at column 0 (top-level scalar OR container header)
 *   - `agents:` opens a list; items start with `  - key: value` and
 *     continue with `    key: value` at deeper indent
 *   - values with a leading `#` are treated as empty (matches
 *     ProjectConfig's parseNestedYaml convention)
 *   - blank + comment lines skipped
 *
 * Anything else (nested containers other than agents/agent-items,
 * flow-style, multi-line strings) throws — spec §1 doesn't need them
 * and silently accepting would hide typos.
 */
export function parseRoster(text: string): Roster {
  const lines = text.split(/\r?\n/);
  const agents: Agent[] = [];
  let human: string | undefined;
  let team: string | undefined;
  let githubRepo: string | undefined;
  let githubLogins: string[] | undefined;
  let inAgents = false;
  let currentAgent: Partial<Agent> | undefined;

  const finishAgent = (): void => {
    if (currentAgent !== undefined) {
      if (currentAgent.name === undefined || currentAgent.name === "") {
        throw new Error(`agents.yml: agent item without a 'name:' field`);
      }
      agents.push(currentAgent as Agent);
      currentAgent = undefined;
    }
  };

  for (let i = 0; i < lines.length; i++) {
    const raw = lines[i] ?? "";
    const trimmed = raw.trim();
    // Skip blank + full-line comments.
    if (trimmed === "" || trimmed.startsWith("#")) continue;

    const indent = raw.length - raw.trimStart().length;

    // Top-level key (column 0).
    if (indent === 0) {
      finishAgent();
      const m = /^([A-Za-z_][\w-]*):\s*(.*)$/.exec(raw);
      if (m === null) {
        throw new Error(`agents.yml: line ${i + 1}: expected 'key: value' at column 0, got: ${raw}`);
      }
      const key = m[1]!;
      const value = stripInlineComment(m[2]!);
      if (key === "agents") {
        if (value !== "") {
          throw new Error(`agents.yml: line ${i + 1}: 'agents:' must open a list on subsequent lines, not have an inline value`);
        }
        inAgents = true;
      } else if (key === "team") {
        if (value !== "" && !/^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/.test(value)) {
          // It becomes a path segment; reject traversal and separators at
          // the parse boundary rather than sanitizing downstream, where a
          // missed call site turns into an escape.
          throw new Error(`agents.yml: line ${i + 1}: invalid team name '${value}' — use letters, digits, dot, dash or underscore (1-64 chars, starting alphanumeric)`);
        }
        team = value === "" ? undefined : value;
        inAgents = false;
      } else if (key === "human") {
        human = value === "" ? undefined : value;
        inAgents = false;
      } else if (key === "github_repo") {
        githubRepo = value === "" ? undefined : value;
        inAgents = false;
      } else if (key === "github_logins") {
        githubLogins = parseLoginList(value, i + 1);
        inAgents = false;
      } else {
        throw new Error(`agents.yml: line ${i + 1}: unknown top-level key '${key}' (allowed: agents, team, human, github_repo, github_logins)`);
      }
      continue;
    }

    // Indented — only meaningful inside 'agents:'.
    if (!inAgents) {
      throw new Error(`agents.yml: line ${i + 1}: unexpected indent outside 'agents:'`);
    }

    // List-item start: '  - key: value'
    const itemMatch = /^\s+-\s+([A-Za-z_][\w-]*):\s*(.*)$/.exec(raw);
    if (itemMatch !== null) {
      finishAgent();
      currentAgent = {};
      setAgentField(currentAgent, itemMatch[1]!, stripInlineComment(itemMatch[2]!), i + 1);
      continue;
    }

    // Continuation of current item: '    key: value'
    if (currentAgent === undefined) {
      throw new Error(`agents.yml: line ${i + 1}: expected list item ('  - name: X') before continuation fields`);
    }
    const contMatch = /^\s+([A-Za-z_][\w-]*):\s*(.*)$/.exec(raw);
    if (contMatch === null) {
      throw new Error(`agents.yml: line ${i + 1}: expected 'key: value' agent field, got: ${raw}`);
    }
    setAgentField(currentAgent, contMatch[1]!, stripInlineComment(contMatch[2]!), i + 1);
  }
  finishAgent();

  if (agents.length === 0) {
    throw new Error(`agents.yml: roster must declare at least one agent under 'agents:'`);
  }
  // 6.0 (#136): required. It names the team's shared dir and namespaces it,
  // so a roster without one has nothing to key that on. Through 5.x only
  // `team dir` refused; now the whole roster does, with the line to add.
  if (team === undefined) {
    throw new Error(
      `agents.yml: 'team:' is required since dridock 6.0 (#136). Add a line at column 0, e.g.\n`
      + `       team: my-project\n`
      + `   It names the team's shared scratch dir (\`dridock team dir\`). See docs/design/agent-teams.md.`,
    );
  }
  // Deduplication check — same name twice is almost certainly a user error.
  const seen = new Set<string>();
  for (const a of agents) {
    if (seen.has(a.name)) {
      throw new Error(`agents.yml: duplicate agent name '${a.name}'`);
    }
    seen.add(a.name);
  }
  return {
    agents,
    team,
    ...(human !== undefined ? { human } : {}),
    ...(githubRepo !== undefined ? { githubRepo } : {}),
    ...(githubLogins !== undefined ? { githubLogins } : {}),
  };
}

/** GitHub's login grammar: alphanumerics and single inner hyphens, 1-39. */
const GITHUB_LOGIN = /^[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38}$/;

/**
 * Parse `github_logins:`'s value — a flow list, `[aberezin, other-login]`.
 * `[]` is allowed and means "no account is the team" (same effect as
 * omitting the key, but said on purpose). Anything else throws: this list
 * decides whose messages an agent believes, so a typo must not quietly
 * shrink or widen it.
 */
function parseLoginList(value: string, lineNum: number): string[] {
  const m = /^\[(.*)\]$/.exec(value);
  if (m === null) {
    throw new Error(`agents.yml: line ${lineNum}: 'github_logins:' must be a list on one line, e.g. github_logins: [octocat]`);
  }
  const inner = m[1]!.trim();
  if (inner === "") return [];
  const out: string[] = [];
  for (const part of inner.split(",")) {
    const login = part.trim();
    if (!GITHUB_LOGIN.test(login)) {
      throw new Error(`agents.yml: line ${lineNum}: '${login}' in github_logins is not a GitHub login (letters, digits, single hyphens, 1-39 chars)`);
    }
    const lower = login.toLowerCase();
    if (!out.includes(lower)) out.push(lower);
  }
  return out;
}

function setAgentField(agent: Partial<Agent>, key: string, value: string, lineNum: number): void {
  switch (key) {
    case "name": (agent as { name?: string }).name = value; break;
    case "role": (agent as { role?: string }).role = value; break;
    case "environment": (agent as { environment?: string }).environment = value; break;
    default:
      throw new Error(`agents.yml: line ${lineNum}: unknown agent field '${key}' (allowed: name, role, environment)`);
  }
}

/**
 * Strip an inline `# comment` from a value. Mirrors ProjectConfig's
 * `parseNestedYaml` behavior — a value starting with `#` is treated
 * as empty (matches the `hostname: # optional` convention). Trailing
 * whitespace also trimmed.
 */
function stripInlineComment(value: string): string {
  const trimmed = value.trim();
  if (trimmed.startsWith("#")) return "";
  const hashAt = trimmed.indexOf(" #");
  return (hashAt === -1 ? trimmed : trimmed.substring(0, hashAt)).trim();
}
