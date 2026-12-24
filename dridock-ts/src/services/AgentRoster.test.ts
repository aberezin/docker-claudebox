import { test, expect, describe } from "bun:test";
import {
  parseRoster,
  loadRoster,
  resolveSelfName,
  formatResolveError,
  soleAgentByEnvironment,
  rosterFingerprint,
} from "./AgentRoster.ts";
import { InMemoryFileSystem } from "../test/fakes/InMemoryFileSystem.ts";

// Spec: docs/design/agent-teams.md §1 (identity/roster).

describe("parseRoster — the canonical shape from spec §1", () => {
  test("full example from spec: Bear + Arfy + Alan the human", () => {
    const yaml = `# .dridock/agents.yml — the team working this project
team: t
agents:
  - name: Bear
    role: principal-engineer
    environment: container
  - name: Arfy
    role: senior-qa
    environment: host-macos
human: Alan
`;
    const r = parseRoster(yaml);
    expect(r).toEqual({
      team: "t",
      agents: [
        { name: "Bear", role: "principal-engineer", environment: "container" },
        { name: "Arfy", role: "senior-qa", environment: "host-macos" },
      ],
      human: "Alan",
    });
  });

  test("minimal roster: single agent, no human, no roles", () => {
    const r = parseRoster(`team: t\nagents:\n  - name: Solo\n`);
    expect(r).toEqual({ team: "t", agents: [{ name: "Solo" }] });
    expect(r.human).toBeUndefined();
  });

  test("role or environment can be omitted per-agent (both optional)", () => {
    const r = parseRoster(`team: t\nagents:\n  - name: Bear\n    role: eng\n  - name: Arfy\n    environment: host\n`);
    expect(r.agents).toEqual([
      { name: "Bear", role: "eng" },
      { name: "Arfy", environment: "host" },
    ]);
  });

  test("human can appear before or after agents block", () => {
    const before = parseRoster(`team: t\nhuman: Alan\nagents:\n  - name: Bear\n`);
    const after = parseRoster(`team: t\nagents:\n  - name: Bear\nhuman: Alan\n`);
    expect(before.human).toBe("Alan");
    expect(after.human).toBe("Alan");
  });

  test("blank lines and full-line comments are skipped", () => {
    const r = parseRoster(`# top comment
team: t
agents:

  # inline comment
  - name: Bear
    role: eng

  - name: Arfy
`);
    expect(r.agents).toEqual([{ name: "Bear", role: "eng" }, { name: "Arfy" }]);
  });

  test("inline # comments are stripped from values", () => {
    const r = parseRoster(`team: t\nagents:\n  - name: Bear # my name\n    role: eng # my role\nhuman: Alan  # the human\n`);
    expect(r.agents[0]).toEqual({ name: "Bear", role: "eng" });
    expect(r.human).toBe("Alan");
  });

  test("value-starting-with-# is treated as empty (bash-parity with parseNestedYaml)", () => {
    const r = parseRoster(`team: t\nagents:\n  - name: Bear\nhuman: # optional\n`);
    expect(r.human).toBeUndefined();
  });

  test("github_repo top-level key parses (added #46.d.3b for `team watch`)", () => {
    const r = parseRoster(`team: t\nagents:\n  - name: Bear\ngithub_repo: aberezin/docker-claudebox\n`);
    expect(r.githubRepo).toBe("aberezin/docker-claudebox");
  });

  test("github_repo can appear before or after agents, and is optional", () => {
    const before = parseRoster(`team: t\ngithub_repo: owner/name\nagents:\n  - name: Bear\n`);
    const after = parseRoster(`team: t\nagents:\n  - name: Bear\ngithub_repo: owner/name\n`);
    const none = parseRoster(`team: t\nagents:\n  - name: Bear\n`);
    expect(before.githubRepo).toBe("owner/name");
    expect(after.githubRepo).toBe("owner/name");
    expect(none.githubRepo).toBeUndefined();
  });
});

describe("parseRoster — fail-loud on malformed input", () => {
  test("empty roster (no agents) → throws", () => {
    expect(() => parseRoster(`human: Alan\n`)).toThrow("at least one agent");
  });

  test("agent item without a 'name:' field → throws with line info missing? (just needs the name error)", () => {
    expect(() => parseRoster(`team: t\nagents:\n  - role: eng\n`)).toThrow("without a 'name:' field");
  });

  test("unknown top-level key → throws", () => {
    expect(() => parseRoster(`bogus: value\nagents:\n  - name: Bear\n`)).toThrow("unknown top-level key 'bogus'");
  });

  test("unknown agent field → throws with line info", () => {
    expect(() => parseRoster(`team: t\nagents:\n  - name: Bear\n    handle: bear1\n`)).toThrow(/line 4.*unknown agent field 'handle'/);
  });

  test("duplicate agent names → throws (spec §1: names are the identity)", () => {
    expect(() => parseRoster(`team: t\nagents:\n  - name: Bear\n  - name: Bear\n`)).toThrow("duplicate agent name 'Bear'");
  });

  test("#136: no 'team:' → throws, naming the line to add (required since 6.0)", () => {
    expect(() => parseRoster(`agents:\n  - name: Bear\n`)).toThrow("'team:' is required since dridock 6.0 (#136)");
    expect(() => parseRoster(`agents:\n  - name: Bear\n`)).toThrow("team: my-project");
  });

  test("#136: an EMPTY 'team:' counts as missing, not as a team called ''", () => {
    expect(() => parseRoster(`team:\nagents:\n  - name: Bear\n`)).toThrow("'team:' is required");
    expect(() => parseRoster(`team: # todo\nagents:\n  - name: Bear\n`)).toThrow("'team:' is required");
  });

  test("#136: 'team:' may come after agents:", () => {
    expect(parseRoster(`agents:\n  - name: Bear\nteam: dridock\n`).team).toBe("dridock");
  });

  test("agents: with an inline value → throws (must open a list)", () => {
    expect(() => parseRoster(`team: t\nagents: [Bear, Arfy]\n`)).toThrow("must open a list");
  });

  test("garbage at column 0 → throws", () => {
    expect(() => parseRoster(`this is not yaml at all\n`)).toThrow(/expected 'key: value'/);
  });

  test("indented content outside agents: → throws", () => {
    expect(() => parseRoster(`  - name: Bear\n`)).toThrow("unexpected indent");
  });

  test("continuation field before any list item → throws", () => {
    expect(() => parseRoster(`team: t\nagents:\n    role: orphan\n`)).toThrow(/expected list item/);
  });
});

describe("loadRoster — filesystem-integrated", () => {
  test("file present → parsed roster", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/proj/.dridock/agents.yml", `team: t\nagents:\n  - name: Bear\n    environment: container\n`);
    const r = await loadRoster(fs, "/proj/.dridock/agents.yml");
    expect(r).toEqual({ team: "t", agents: [{ name: "Bear", environment: "container" }] });
  });

  test("file absent → undefined (caller decides what to do)", async () => {
    const fs = new InMemoryFileSystem();
    const r = await loadRoster(fs, "/proj/.dridock/agents.yml");
    expect(r).toBeUndefined();
  });
});

describe("resolveSelfName — env-first with single-agent fallback", () => {
  const roster = {
    team: "t",
    agents: [
      { name: "Bear", environment: "container" as const },
      { name: "Arfy", environment: "host-macos" as const },
    ],
  };
  const soloRoster = { team: "t", agents: [{ name: "Solo" }] };

  test("env is set + in roster → returns env value, source='env'", () => {
    const r = resolveSelfName({ DRIDOCK_AGENT_NAME: "Bear" }, roster);
    expect(r).toEqual({ selfName: "Bear", source: "env" });
  });

  test("env unset + single-agent roster → returns that name, source='roster-single-agent'", () => {
    const r = resolveSelfName({}, soloRoster);
    expect(r).toEqual({ selfName: "Solo", source: "roster-single-agent" });
  });

  test("env unset + multi-agent roster → error (ambiguous, must be explicit)", () => {
    const r = resolveSelfName({}, roster);
    expect(r).toEqual({ kind: "no-env-and-multi-agent", candidates: ["Bear", "Arfy"] });
  });

  test("env EMPTY string + single-agent roster → uses fallback (empty is treated as unset)", () => {
    const r = resolveSelfName({ DRIDOCK_AGENT_NAME: "" }, soloRoster);
    expect(r).toEqual({ selfName: "Solo", source: "roster-single-agent" });
  });

  test("env set but NOT in roster → error listing valid names", () => {
    const r = resolveSelfName({ DRIDOCK_AGENT_NAME: "Ghost" }, roster);
    expect(r).toEqual({ kind: "env-not-in-roster", envValue: "Ghost", rosterNames: ["Bear", "Arfy"] });
  });
});

describe("soleAgentByEnvironment — for StartCommand auto-inject", () => {
  test("single agent with matching environment → returns that name", () => {
    const r = {
      team: "t",
      agents: [
        { name: "Bear", environment: "container" as const },
        { name: "Arfy", environment: "host-macos" as const },
      ],
    };
    expect(soleAgentByEnvironment(r, "container")).toBe("Bear");
    expect(soleAgentByEnvironment(r, "host-macos")).toBe("Arfy");
  });

  test("zero matches → undefined", () => {
    const r = { team: "t", agents: [{ name: "Solo", environment: "container" as const }] };
    expect(soleAgentByEnvironment(r, "does-not-exist")).toBeUndefined();
  });

  test("multiple matches → undefined (ambiguous, skip auto-inject)", () => {
    const r = {
      team: "t",
      agents: [
        { name: "Bear1", environment: "container" as const },
        { name: "Bear2", environment: "container" as const },
      ],
    };
    expect(soleAgentByEnvironment(r, "container")).toBeUndefined();
  });

  test("agents with no environment field → not counted", () => {
    const r = {
      team: "t",
      agents: [
        { name: "Bear", environment: "container" as const },
        { name: "Anon" }, // no environment
      ],
    };
    expect(soleAgentByEnvironment(r, "container")).toBe("Bear");
  });
});

describe("formatResolveError — stderr messages", () => {
  test("no-env-and-multi-agent lists candidates and points at both host + container fix paths", () => {
    const lines = formatResolveError(
      { kind: "no-env-and-multi-agent", candidates: ["Bear", "Arfy"] },
      "/proj/.dridock/agents.yml",
    );
    const text = lines.join("");
    expect(text).toContain("DRIDOCK_AGENT_NAME is unset");
    expect(text).toContain("Bear, Arfy");
    expect(text).toContain("~/.zshrc");     // host fix path
    expect(text).toContain("DRIDOCK_ENV_"); // container fix path
  });

  test("env-not-in-roster lists valid names and where to add if intended", () => {
    const lines = formatResolveError(
      { kind: "env-not-in-roster", envValue: "Ghost", rosterNames: ["Bear", "Arfy"] },
      "/proj/.dridock/agents.yml",
    );
    const text = lines.join("");
    expect(text).toContain("'Ghost' isn't in the roster");
    expect(text).toContain("Bear, Arfy");
    expect(text).toContain("/proj/.dridock/agents.yml");
  });

  test("roster-missing points at spec §1 for the schema", () => {
    const lines = formatResolveError(
      { kind: "roster-missing", configPath: "/proj/.dridock/agents.yml" },
      "/proj/.dridock/agents.yml",
    );
    const text = lines.join("");
    expect(text).toContain("no roster at /proj/.dridock/agents.yml");
    expect(text).toContain("agent-teams.md §1");
  });
});

describe("parseRoster — github_logins (#162)", () => {
  const base = "team: t\nagents:\n  - name: Bear\n";
  test("absent → undefined (nobody is trusted as team)", () => {
    expect(parseRoster(base).githubLogins).toBeUndefined();
  });
  test("flow list → lowercased, deduplicated", () => {
    expect(parseRoster(`${base}github_logins: [ABerezin, octo-cat, aberezin]\n`).githubLogins).toEqual(["aberezin", "octo-cat"]);
  });
  test("[] → an explicit empty list", () => {
    expect(parseRoster(`${base}github_logins: []\n`).githubLogins).toEqual([]);
  });
  test("a trailing comment is allowed", () => {
    expect(parseRoster(`${base}github_logins: [aberezin]  # Alan's account\n`).githubLogins).toEqual(["aberezin"]);
  });
  test("a bare scalar is refused (a typo must not change whom we trust)", () => {
    expect(() => parseRoster(`${base}github_logins: aberezin\n`)).toThrow(/must be a list on one line/);
  });
  test("something that isn't a GitHub login is refused", () => {
    expect(() => parseRoster(`${base}github_logins: [ok, not a login]\n`)).toThrow(/not a GitHub login/);
    expect(() => parseRoster(`${base}github_logins: [bad--hyphens]\n`)).toThrow(/not a GitHub login/);
    expect(() => parseRoster(`${base}github_logins: [ok,]\n`)).toThrow(/not a GitHub login/);
  });
});

describe("rosterFingerprint — has the roster changed MEANING? (#166)", () => {
  const BASE = "team: t\nagents:\n  - name: Bear\n    role: eng\nhuman: Alan\ngithub_repo: o/r\ngithub_logins: [a, b]\n";
  const fp = (yaml: string): string => rosterFingerprint(parseRoster(yaml));

  test("comments and key order don't change it", () => {
    expect(fp(`# a note\n${BASE}`)).toBe(fp(BASE));
    expect(fp("github_logins: [a, b]\ngithub_repo: o/r\nhuman: Alan\nteam: t\nagents:\n  - name: Bear\n    role: eng\n")).toBe(fp(BASE));
  });

  test("every field changes it, a removed login above all", () => {
    const edits = [
      BASE.replace("[a, b]", "[a]"),
      BASE.replace("[a, b]", "[]"),
      BASE.replace("github_logins: [a, b]\n", ""),
      BASE.replace("o/r", "o/other"),
      BASE.replace("Alan", "Someone"),
      BASE.replace("role: eng", "role: qa"),
      BASE.replace("team: t", "team: u"),
    ];
    // All distinct from the base AND from each other ([] is not "absent").
    expect(new Set([BASE, ...edits].map(fp)).size).toBe(edits.length + 1);
  });
});
