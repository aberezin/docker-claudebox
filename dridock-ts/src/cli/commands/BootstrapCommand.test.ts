import { test, expect, describe } from "bun:test";
import { BootstrapCommand } from "./BootstrapCommand.ts";
import { InMemoryFileSystem } from "../../test/fakes/InMemoryFileSystem.ts";
import { StubHostCommandRunner } from "../../infra/HostCommandRunner.ts";
import { StringWriter } from "../Context.ts";
import type { Context } from "../Context.ts";
import { EnvResolver } from "../../domain/EnvResolver.ts";
import { DridockError } from "../../domain/errors.ts";
import { ProjectConfig } from "../../services/ProjectConfig.ts";

function makeCtx(fs: InMemoryFileSystem, opts: string | { cwd?: string; env?: Record<string, string | undefined> } = {}): { ctx: Context; stdout: StringWriter; stderr: StringWriter } {
  // Back-compat: `makeCtx(fs, "/custom-cwd")` still works (arg was a
  // plain string before #51's env-through-ctx refactor).
  const o = typeof opts === "string" ? { cwd: opts } : opts;
  const stdout = new StringWriter();
  const stderr = new StringWriter();
  return {
    stdout, stderr,
    ctx: { fs, env: new EnvResolver(o.env ?? {}), cwd: o.cwd ?? "/repo", home: "/home/alan", binName: "dridock", stdout, stderr },
  };
}

describe("BootstrapCommand — greenfield", () => {
  test("empty dir → scaffolds .dridock/config.yml + BRIEF.md + README.md + workloads/ + gitignore", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stdout } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "build the thing"], ctx);
    expect(rc).toBe(0);
    expect(stdout.text()).toContain("🚀 bootstrapped");
    // Files present
    expect(await fs.exists("/repo/.dridock/config.yml")).toBe(true);
    expect(await fs.exists("/repo/.dridock/BRIEF.md")).toBe(true);
    expect(await fs.exists("/repo/README.md")).toBe(true);
    expect(await fs.exists("/repo/workloads/.gitkeep")).toBe(true);
    // Config has id + defaults
    const cfg = await fs.readText("/repo/.dridock/config.yml");
    expect(cfg).toMatch(/^id: [a-f0-9]{8}$/m);
    expect(cfg).toContain("cpu:");
    // Brief includes the intent
    expect(await fs.readText("/repo/.dridock/BRIEF.md")).toContain("build the thing");
  });

  test("intent via --brief-file", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/tmp/brief.txt", "the intent from a file\n");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--brief-file", "/tmp/brief.txt"], ctx);
    expect(await fs.readText("/repo/.dridock/BRIEF.md")).toContain("the intent from a file");
  });

  test("intent via stdin when no arg + no --brief-file", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "piped intent\n");
    const { ctx } = makeCtx(fs);
    await cmd.run(["--name", "repo"], ctx);
    expect(await fs.readText("/repo/.dridock/BRIEF.md")).toContain("piped intent");
  });

  test("existing BRIEF.md + no --force → rc 1", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/repo/.dridock/BRIEF.md", "# existing\n");
    const host = new StubHostCommandRunner();
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "intent"], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("already exists");
  });

  test("existing BRIEF.md + --force → overwrites", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/repo/.dridock/BRIEF.md", "# old\n");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "--force", "new intent"], ctx);
    expect(rc).toBe(0);
    expect(await fs.readText("/repo/.dridock/BRIEF.md")).toContain("new intent");
  });

  test("--brief-only skips file-scaffolding but still writes BRIEF + config", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--brief-only", "intent"], ctx);
    expect(await fs.exists("/repo/.dridock/BRIEF.md")).toBe(true);
    expect(await fs.exists("/repo/.dridock/config.yml")).toBe(true);
    // But NO greenfield artifacts
    expect(await fs.exists("/repo/README.md")).toBe(false);
    expect(await fs.exists("/repo/workloads/.gitkeep")).toBe(false);
    // No git init either
    expect(host.calls.some((c) => c.includes("git -C"))).toBe(false);
  });
});

describe("BootstrapCommand — adopt", () => {
  test("--adopt (no url) with existing .git → skips greenfield scaffolding", async () => {
    const fs = new InMemoryFileSystem();
    fs.seedDir("/repo/.git");
    const host = new StubHostCommandRunner();
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stdout } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--adopt", "intent"], ctx);
    expect(stdout.text()).toContain("🚀 adopted");
    // No README written, no workloads
    expect(await fs.exists("/repo/README.md")).toBe(false);
    expect(await fs.exists("/repo/workloads/.gitkeep")).toBe(false);
    // But BRIEF + config still there
    expect(await fs.exists("/repo/.dridock/BRIEF.md")).toBe(true);
  });

  test("--adopt (no url) without existing .git → rc 1", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "--adopt"], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("no git repo");
  });

  test("--adopt <url> → clones via gh-then-git fallback, then adopts", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    // gh clone succeeds
    host.seedCommand(`command -v gh >/dev/null 2>&1 && gh repo clone 'https://github.com/x/y.git' '/repo' 2>/dev/null`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stdout } = makeCtx(fs);
    // Simulate that the clone created .git after cloning
    fs.seedDir("/repo/.git");
    const rc = await cmd.run(["--name", "repo", "--adopt", "https://github.com/x/y.git"], ctx);
    expect(rc).toBe(0);
    expect(stdout.text()).toContain("cloned y");
    expect(stdout.text()).toContain("🚀 adopted");
  });

  test("--adopt <url> gh fails, git succeeds", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`command -v gh >/dev/null 2>&1 && gh repo clone 'https://github.com/x/y.git' '/repo' 2>/dev/null`, 1, "");
    host.seedCommand(`git clone -q 'https://github.com/x/y.git' '/repo'`, 0, "");
    fs.seedDir("/repo/.git");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stdout } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--adopt", "https://github.com/x/y.git"], ctx);
    expect(stdout.text()).toContain("cloned y");
  });

  test("--adopt <url> both fail → rc 1", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    // Both unseeded → both rc 127 (fake default)
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "--adopt", "https://github.com/private/repo.git"], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("clone failed");
  });
});

describe("BootstrapCommand — workspace + repos", () => {
  test("--workspace → 'multi-repo workspace' banner + parent gitignores machine-local files", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stdout } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--workspace", "intent"], ctx);
    expect(stdout.text()).toContain("🚀 multi-repo workspace");
    const gi = await fs.readText("/repo/.gitignore");
    expect(gi).toContain("/.dridock/config.yml");
    expect(gi).toContain("/.dridock/secrets.env");
  });

  test("--repo clones sibling + gitignores it (implies --workspace)", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    host.seedCommand(`command -v gh >/dev/null 2>&1 && gh repo clone 'https://github.com/x/y.git' '/repo/y' 2>/dev/null`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stdout } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--repo", "https://github.com/x/y.git", "intent"], ctx);
    expect(stdout.text()).toContain("cloned + gitignored");
    expect(await fs.readText("/repo/.gitignore")).toContain("/y/");
  });

  test("--repo clone failure → rc 1 (bootstrap partial)", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    // Both clone commands unseeded → both fail
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "--repo", "https://github.com/x/y.git"], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("clone failed");
    expect(stderr.text()).toContain("bootstrap partial");
  });

  test("--adopt + --workspace mutually exclusive → DridockError", async () => {
    const fs = new InMemoryFileSystem();
    fs.seedDir("/repo/.git");
    const cmd = new BootstrapCommand(new StubHostCommandRunner(), async () => "");
    const { ctx } = makeCtx(fs);
    try {
      await cmd.run(["--name", "repo", "--adopt", "--workspace"], ctx);
      throw new Error("expected DridockError");
    } catch (e) { expect(e).toBeInstanceOf(DridockError); }
  });
});

describe("BootstrapCommand — secrets", () => {
  test("--seed-secret runs CMD + writes KEY=<stdout> to secrets.env, chmod 600", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    host.seedCommand("gh auth token", 0, "ghp_test-token\n");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--seed-secret", "GH_TOKEN=gh auth token"], ctx);
    const secrets = await fs.readText("/repo/.dridock/secrets.env");
    expect(secrets).toContain("GH_TOKEN=ghp_test-token");
    expect(fs.modeOf("/repo/.dridock/secrets.env")).toBe(0o600);
  });

  test("--gh-token is a shorthand for --seed-secret GH_TOKEN='gh auth token'", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    host.seedCommand("gh auth token", 0, "ghp_test-abc\n");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--gh-token"], ctx);
    expect(await fs.readText("/repo/.dridock/secrets.env")).toContain("GH_TOKEN=ghp_test-abc");
  });

  test("--seed-secret command fails → skipped with warning, other secrets still land", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    host.seedCommand("gh auth token", 1, "");
    host.seedCommand("cat token.txt", 0, "another-token\n");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--seed-secret", "GH_TOKEN=gh auth token", "--seed-secret", "OTHER=cat token.txt"], ctx);
    expect(stderr.text()).toContain("seed-secret GH_TOKEN: command failed");
    const secrets = await fs.readText("/repo/.dridock/secrets.env");
    expect(secrets).not.toContain("GH_TOKEN=");
    expect(secrets).toContain("OTHER=another-token");
  });

  test("--secrets-file merges KEY=VALUE lines", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/tmp/merge.env", "A=1\nB=2\n# comment ignored\nnotakey\n");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--secrets-file", "/tmp/merge.env"], ctx);
    const secrets = await fs.readText("/repo/.dridock/secrets.env");
    expect(secrets).toContain("A=1");
    expect(secrets).toContain("B=2");
    expect(secrets).not.toContain("notakey");
    expect(secrets).not.toContain("comment");
  });

  test("--secrets-file not found → rc 1", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "--secrets-file", "/tmp/missing.env"], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("--secrets-file not found");
  });

  test("--seed-secret with bad KEY=CMD → DridockError", async () => {
    const fs = new InMemoryFileSystem();
    const { ctx } = makeCtx(fs);
    try {
      await new BootstrapCommand(new StubHostCommandRunner(), async () => "").run(["--name", "repo", "--seed-secret", "NO_EQUALS_HERE"], ctx);
      throw new Error("expected DridockError");
    } catch (e) { expect(e).toBeInstanceOf(DridockError); }
  });
});

describe("BootstrapCommand — misc flags", () => {
  test("unknown flag → DridockError", async () => {
    const { ctx } = makeCtx(new InMemoryFileSystem());
    try {
      await new BootstrapCommand(new StubHostCommandRunner(), async () => "").run(["--name", "repo", "--nonsense"], ctx);
      throw new Error("expected DridockError");
    } catch (e) { expect(e).toBeInstanceOf(DridockError); }
  });

  test("--help prints usage + rc 1 (usage returns undefined → 1)", async () => {
    const { ctx, stdout } = makeCtx(new InMemoryFileSystem());
    const rc = await new BootstrapCommand(new StubHostCommandRunner(), async () => "").run(["--name", "repo", "--help"], ctx);
    expect(rc).toBe(1);
    expect(stdout.text()).toContain("usage: dridock bootstrap");
  });
});

/**
 * #42 — `dridock-ts start` (indirectly, via a bootstrap re-run) regenerated
 * the project id and clobbered `.dridock/config.yml`, silently orphaning
 * the id-keyed `~/.claude` mount. Root cause: writeInitialConfig always
 * minted + always overwrote, with no exists-guard for `id:`. Bash-parity
 * requires preserving any existing real id (cb_project_id gate at
 * wrapper.sh:504/523).
 *
 * Two tested facets:
 *   1. Preserve existing id — the actual regression.
 *   2. Loud orphan warning when a fresh id WILL discard sibling sessions.
 */
describe("BootstrapCommand — #42 facet 1: preserve existing project id", () => {
  test("existing config.yml with real id → id preserved, config NOT overwritten", async () => {
    const fs = new InMemoryFileSystem();
    // Pre-existing config (as if bootstrap was already run once) — INCL.
    // a user-edited hostname the re-run must not lose.
    const preExisting = `# .dridock/config.yml — generated by the wrapper; edit to taste. Gitignored.
id: 69adc719
vm:
  cpu: 8
  memory: 16GiB
  disk: 100GiB
network:
  hostname: myproj-hand-set
`;
    fs.seed("/repo/.dridock/config.yml", preExisting);
    fs.seed("/repo/.dridock/BRIEF.md", "# existing brief\n");   // present but --force overrides it
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stdout } = makeCtx(fs);
    // --force lets the BRIEF check pass so we exercise the config write path
    const rc = await cmd.run(["--name", "repo", "--force", "rebootstrap intent"], ctx);
    expect(rc).toBe(0);
    // Config.yml is byte-identical to what we seeded — nothing rewritten.
    expect(await fs.readText("/repo/.dridock/config.yml")).toBe(preExisting);
    // And the notice reflects preservation, not fresh minting.
    expect(stdout.text()).toContain("preserved existing id 69adc719");
  });

  test("existing config.yml with id: auto → treated as unbootstrapped, mints fresh", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/repo/.dridock/config.yml", "id: auto\nvm:\n  cpu: 4\n");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "fresh intent"], ctx);
    expect(rc).toBe(0);
    // A real id was minted (matches [a-f0-9]{8}) — replaced "auto".
    const cfg = await fs.readText("/repo/.dridock/config.yml");
    expect(cfg).toMatch(/^id: [a-f0-9]{8}$/m);
    expect(cfg).not.toContain("id: auto");
  });

  test("no config.yml at all → mints fresh (regression-safe: preserve doesn't accidentally create empty files)", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "intent"], ctx);
    expect(rc).toBe(0);
    const cfg = await fs.readText("/repo/.dridock/config.yml");
    expect(cfg).toMatch(/^id: [a-f0-9]{8}$/m);
  });

  test("existing config.yml with empty id: value → treated as fresh (not preserved as \"\")", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/repo/.dridock/config.yml", "id:\nvm:\n  cpu: 4\n");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx } = makeCtx(fs);
    await cmd.run(["--name", "repo", "intent"], ctx);
    const cfg = await fs.readText("/repo/.dridock/config.yml");
    expect(cfg).toMatch(/^id: [a-f0-9]{8}$/m);
  });
});

/** #182: bootstrap replaced a config.yml written beforehand with the defaults, silently. */
describe("BootstrapCommand — #182: a config.yml written before bootstrap is kept", () => {
  async function bootstrapOver(config: string): Promise<{ cfg: string; out: string; fs: InMemoryFileSystem }> {
    const fs = new InMemoryFileSystem();
    fs.seed("/repo/.dridock/config.yml", config);
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const { ctx, stdout } = makeCtx(fs);
    expect(await new BootstrapCommand(host, async () => "").run(["--name", "repo", "intent"], ctx)).toBe(0);
    return { cfg: await fs.readText("/repo/.dridock/config.yml"), out: stdout.text(), fs };
  }
  const SIZED = "vm:\n  cpu: 2\n  memory: 2GiB   # small laptop\n  disk: 20GiB\n  autostop: true\nnetwork:\n  hostname: tiny\n";

  test("id: auto → only that line changes, and the output says the rest was kept", async () => {
    const { cfg, out } = await bootstrapOver(`# mine\nid: auto\n${SIZED}`);
    const id = /^id: ([a-f0-9]{8})$/m.exec(cfg)![1];
    expect(cfg).toBe(`# mine\nid: ${id}\n${SIZED}`);
    expect(out).toContain(`kept what you wrote, set id: ${id}`);
  });

  test("no id line at all → one is added above, and the VM is sized as written", async () => {
    const { cfg, fs } = await bootstrapOver(SIZED);
    expect(cfg).toMatch(/^id: [a-f0-9]{8}\n/);
    expect(cfg.replace(/^id: .*\n/, "")).toBe(SIZED);
    const read = new ProjectConfig(fs);
    expect(await read.projectId("/repo/.dridock/config.yml")).toMatch(/^[a-f0-9]{8}$/);
    expect(await read.vmSize("/repo/.dridock/config.yml", "cpu")).toBe(2);
    expect(await read.vmSize("/repo/.dridock/config.yml", "memory")).toBe(2);
    expect(await read.vmSize("/repo/.dridock/config.yml", "disk")).toBe(20);
  });

  test("a file kept private stays private", async () => {
    const fs = new InMemoryFileSystem();
    await fs.writeTextAtomic("/repo/.dridock/config.yml", SIZED, { mode: 0o600 });
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    expect(await new BootstrapCommand(host, async () => "").run(["--name", "repo", "intent"], makeCtx(fs).ctx)).toBe(0);
    expect(await fs.readText("/repo/.dridock/config.yml")).toMatch(/^id: [a-f0-9]{8}\n/);
    expect(await fs.statMode("/repo/.dridock/config.yml")).toBe(0o600);
  });

  test("a file that isn't valid config keeps its text and still gets an id", async () => {
    const { cfg } = await bootstrapOver("cpu 2, please\n");
    expect(cfg).toMatch(/^id: [a-f0-9]{8}\ncpu 2, please\n$/);
  });

  test("a config.yml that exists but can't be read → refused, nothing written", async () => {
    const fs = new InMemoryFileSystem();
    fs.seedDir("/repo/.dridock/config.yml");   // exists, and reading it fails
    const { ctx } = makeCtx(fs);
    await expect(new BootstrapCommand(new StubHostCommandRunner(), async () => "").run(["--name", "repo", "intent"], ctx))
      .rejects.toThrow("exists but can't be read");
    expect(await fs.exists("/repo/.dridock/BRIEF.md")).toBe(false);
  });

  test("a blank file is nothing to keep → the generated template", async () => {
    const { cfg, out } = await bootstrapOver("\n  \n");
    expect(cfg).toContain("generated by the wrapper");
    expect(out).not.toContain("kept what you wrote");
  });
});

/** #183: bootstrap wrote disk: 60GiB while a config without the key got 100GiB. */
describe("BootstrapCommand — #183: a generated config has the built-in sizes", () => {
  test("cpu, memory and disk match a config.yml that leaves them out", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/bare/config.yml", "id: abc\n");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    expect(await new BootstrapCommand(host, async () => "").run(["--name", "repo", "intent"], makeCtx(fs).ctx)).toBe(0);
    const read = new ProjectConfig(fs);
    for (const field of ["cpu", "memory", "disk"] as const) {
      expect([field, await read.vmSize("/repo/.dridock/config.yml", field)])
        .toEqual([field, await read.vmSize("/bare/config.yml", field)]);
    }
    expect(await fs.readText("/repo/.dridock/config.yml")).toContain("  disk: 100GiB\n");
  });
});

describe("BootstrapCommand — #42 facet 2: orphan-session warning on mint", () => {
  test("fresh bootstrap + sibling sessions exist under other id → stderr warning + list of orphaned dirs", async () => {
    const fs = new InMemoryFileSystem();
    // XDG projects tree with sessions belonging to a different id, keyed on
    // OUR cwd's slug (/repo → -repo). The bug turns those into orphans.
    fs.seed("/home/alan/.config/dridock/projects/69adc719/dot/.claude/projects/-repo/session-a.jsonl", "{}");
    fs.seed("/home/alan/.config/dridock/projects/aabbccdd/dot/.claude/projects/-repo/session-b.jsonl", "{}");
    // And an UNRELATED slug that must NOT trigger a warning.
    fs.seed("/home/alan/.config/dridock/projects/ff00ff00/dot/.claude/projects/-other-workspace/x.jsonl", "{}");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run(["--name", "repo", "intent"], ctx);
    expect(rc).toBe(0);
    const warn = stderr.text();
    expect(warn).toContain(`⚠️  bootstrap: minting a NEW project id will silently orphan`);
    expect(warn).toContain(`/home/alan/.config/dridock/projects/69adc719/dot/.claude/projects/-repo`);
    expect(warn).toContain(`/home/alan/.config/dridock/projects/aabbccdd/dot/.claude/projects/-repo`);
    // The unrelated project must NOT appear.
    expect(warn).not.toContain(`ff00ff00`);
    // Recovery instructions present.
    expect(warn).toContain(`id: <one-of-the-above>`);
    expect(warn).toContain(`Continuing with a fresh id anyway`);
  });

  test("fresh bootstrap + no sibling sessions → NO warning (silent happy path)", async () => {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    await cmd.run(["--name", "repo", "intent"], ctx);
    expect(stderr.text()).toBe("");
  });

  test("PRESERVED-id path does NOT emit orphan warning (no mint = no orphan risk)", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/repo/.dridock/config.yml", "id: 69adc719\n");
    fs.seed("/repo/.dridock/BRIEF.md", "existing\n");
    // Even a HUGE sibling-session forest — since we're preserving the id
    // that owns them, they're not orphans.
    fs.seed("/home/alan/.config/dridock/projects/deadbeef/dot/.claude/projects/-repo/leftover.jsonl", "{}");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    const { ctx, stderr } = makeCtx(fs);
    await cmd.run(["--name", "repo", "--force", "rebootstrap"], ctx);
    expect(stderr.text()).toBe("");
  });

  test("XDG_CONFIG_HOME override respected (scanner reads the same root MachineConfig writes to)", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/custom/xdg/dridock/projects/aa112233/dot/.claude/projects/-repo/s.jsonl", "{}");
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    const cmd = new BootstrapCommand(host, async () => "");
    // #51: env now flows through ctx, not process.env. No more
    // snapshot/restore dance — pass XDG_CONFIG_HOME in via makeCtx.
    const { ctx, stderr } = makeCtx(fs, { env: { XDG_CONFIG_HOME: "/custom/xdg" } });
    await cmd.run(["--name", "repo", "intent"], ctx);
    expect(stderr.text()).toContain(`/custom/xdg/dridock/projects/aa112233/dot/.claude/projects/-repo`);
  });
});

/* ── #123: a name is required where an identity is created ─────────────── */
describe("BootstrapCommand — --name (#123)", () => {
  function fresh(): { fs: InMemoryFileSystem; cmd: BootstrapCommand; host: StubHostCommandRunner } {
    const fs = new InMemoryFileSystem();
    const host = new StubHostCommandRunner();
    host.seedCommand(`git -C '/repo' init -q`, 0, "");
    return { fs, host, cmd: new BootstrapCommand(host, async () => "") };
  }

  test("new project, no --name → refused, suggesting the directory's name, nothing written", async () => {
    const { fs, cmd } = fresh();
    const { ctx, stderr } = makeCtx(fs, "/home/a/My_Proj");
    const rc = await cmd.run(["intent"], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("--name is required");
    expect(stderr.text()).toContain("suggested from this directory:  --name my-proj");
    expect(await fs.exists("/home/a/My_Proj/.dridock/config.yml")).toBe(false);
  });

  test("new project with --name → written to the tracked project.yml", async () => {
    const { fs, cmd } = fresh();
    const { ctx } = makeCtx(fs);
    expect(await cmd.run(["--name", "my-proj", "intent"], ctx)).toBe(0);
    expect(await fs.readText("/repo/.dridock/project.yml")).toContain("\nname: my-proj\n");
  });

  test("--name is sanitized, and both forms are shown", async () => {
    const { fs, cmd } = fresh();
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run(["--name", "My Proj", "intent"], ctx)).toBe(0);
    expect(stderr.text()).toContain("--name 'My Proj' is used as 'my-proj'");
    expect(await fs.readText("/repo/.dridock/project.yml")).toContain("\nname: my-proj\n");
  });

  test("--name with nothing usable → refused", async () => {
    const { fs, cmd } = fresh();
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run(["--name", "___", "intent"], ctx)).toBe(1);
    expect(stderr.text()).toContain("no usable characters");
  });

  test("a repo that already declares a name (a clone) needs no --name, and keeps it", async () => {
    const { fs, cmd } = fresh();
    fs.seedDir("/repo/.git");
    fs.seed("/repo/.dridock/project.yml", "name: upstream-name\n");
    const { ctx } = makeCtx(fs);
    expect(await cmd.run(["--adopt", "intent"], ctx)).toBe(0);
    expect(await fs.readText("/repo/.dridock/project.yml")).toBe("name: upstream-name\n");
  });

  test("a --name that disagrees with the tracked name → refused naming both, project.yml untouched", async () => {
    const { fs, cmd } = fresh();
    fs.seedDir("/repo/.git");
    fs.seed("/repo/.dridock/project.yml", "name: upstream-name\n");
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run(["--adopt", "--name", "mine", "intent"], ctx)).toBe(1);
    expect(stderr.text()).toContain("--name mine disagrees");
    expect(stderr.text()).toContain("name: upstream-name");
    expect(await fs.readText("/repo/.dridock/project.yml")).toBe("name: upstream-name\n");
  });

  test("the same name as tracked is fine", async () => {
    const { fs, cmd } = fresh();
    fs.seedDir("/repo/.git");
    fs.seed("/repo/.dridock/project.yml", "name: upstream-name\n");
    const { ctx } = makeCtx(fs);
    expect(await cmd.run(["--adopt", "--name", "upstream-name", "intent"], ctx)).toBe(0);
  });

  test("re-run on a project with an id but no name → not a creation: allowed (start adopts it)", async () => {
    const { fs, cmd } = fresh();
    fs.seed("/repo/.dridock/config.yml", "id: abc12345\n");
    const { ctx } = makeCtx(fs);
    expect(await cmd.run(["intent"], ctx)).toBe(0);
    expect(await fs.exists("/repo/.dridock/project.yml")).toBe(false);
  });

  test("--brief-only creates no identity: needs no --name, and ignores one with a note", async () => {
    const { fs, cmd } = fresh();
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run(["--brief-only", "--name", "x", "intent"], ctx)).toBe(0);
    expect(stderr.text()).toContain("--name ignored with --brief-only");
    expect(await fs.exists("/repo/.dridock/project.yml")).toBe(false);
  });
});
