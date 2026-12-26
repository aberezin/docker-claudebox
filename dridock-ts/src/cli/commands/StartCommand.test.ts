import { test, expect, describe } from "bun:test";
import { StartCommand, shellQuote } from "./StartCommand.ts";
import { InMemoryFileSystem } from "../../test/fakes/InMemoryFileSystem.ts";
import { InMemoryColima } from "../../test/fakes/InMemoryColima.ts";
import { InMemoryContainerRuntime } from "../../test/fakes/InMemoryContainerRuntime.ts";
import { InMemoryDocker } from "../../test/fakes/InMemoryDocker.ts";
import { StubGitToplevel } from "../../test/fakes/StubGitToplevel.ts";
import { StubHostGit } from "../../test/fakes/StubHostGit.ts";
import { StubProcessProbe } from "../../infra/ProcessProbe.ts";
import { StringWriter } from "../Context.ts";
import type { Context } from "../Context.ts";
import { EnvResolver } from "../../domain/EnvResolver.ts";
import { DridockError } from "../../domain/errors.ts";
import { infraContext } from "../../infra/Docker.ts";

function makeCtx(fs: InMemoryFileSystem, opts: string | { cwd?: string; env?: Record<string, string | undefined> } = {}): { ctx: Context; stdout: StringWriter; stderr: StringWriter } {
  // Back-compat: `makeCtx(fs, "/custom-cwd")` still works (arg was a
  // plain string before the #51 env-through-ctx refactor).
  const o = typeof opts === "string" ? { cwd: opts } : opts;
  const stdout = new StringWriter();
  const stderr = new StringWriter();
  return {
    stdout, stderr,
    ctx: { fs, env: new EnvResolver(o.env ?? {}), cwd: o.cwd ?? "/p", home: "/home/alan", binName: "dridock", stdout, stderr },
  };
}

/** Standard fixture: project + cb-infra + image seeded, VM absent. */
function seedProjectWithInfra(): {
  fs: InMemoryFileSystem; colima: InMemoryColima; docker: InMemoryDocker; runtime: InMemoryContainerRuntime;
  cmd: StartCommand;
} {
  const fs = new InMemoryFileSystem();
  fs.seed("/p/.dridock/config.yml", "id: abc\n");
  const colima = new InMemoryColima();
  colima.seedVm({ name: "cb-infra", status: "Running", address: "" });
  const docker = new InMemoryDocker();
  docker.seedImage(infraContext(), "dridock:latest", "3.3.7");
  docker.seedImageIdentity(infraContext(), "dridock:latest", { id: "sha256:infra-1", labels: {} });
  const runtime = new InMemoryContainerRuntime();
  const cmd = new StartCommand("dridock:latest", {
    colima, docker, runtime,
    git: new StubGitToplevel("/p"),
    hostGit: new StubHostGit(),
    probe: new StubProcessProbe(),
  });
  return { fs, colima, docker, runtime, cmd };
}

/** Same but with the project VM ALREADY running (no cold-start needed). */
function seedProjectVmRunning(): ReturnType<typeof seedProjectWithInfra> {
  const b = seedProjectWithInfra();
  b.colima.seedVm({ name: "cb-abc", status: "Running", address: "192.168.64.13" });
  b.docker.seedImage("colima-cb-abc", "dridock:latest", "3.3.7");
  b.docker.seedImageIdentity("colima-cb-abc", "dridock:latest", { id: "sha256:infra-1", labels: {} });
  return b;
}

describe("StartCommand — the Mac can't reach a running VM (#172)", () => {
  const DOT = "/home/alan/.config/dridock/projects/abc/dot/.claude";
  const start = async (address: string, saved?: string) => {
    const { fs, cmd, colima, runtime } = seedProjectVmRunning();
    colima.seedVm({ name: "cb-abc", status: "Running", address });
    colima.nextWaitReachableSuccess = false;
    if (saved !== undefined) fs.seed(`${DOT}/.claude-p-abc-vmip`, `DRIDOCK_VM_IP=${saved}\nDRIDOCK_HOSTNAME=\n`);
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    const ips = await Promise.all(["", "_prog", "_cron"].map(async (r) =>
      /^DRIDOCK_VM_IP=(.*)$/m.exec((await fs.readTextOrUndefined(`${DOT}/.claude-p-abc${r}-vmip`)) ?? "")?.[1]));
    return { rc, err: stderr.text(), ips, env: runtime.runs[0]?.env.find((e) => e.key === "DRIDOCK_VM_IP")?.value };
  };

  test("colima reports the address → it is saved for every role, with a warning, and it still starts", async () => {
    const { rc, err, ips, env } = await start("192.168.64.17", "192.168.64.13");
    expect(rc).toBe(0);
    expect(ips).toEqual(["192.168.64.17", "192.168.64.17", "192.168.64.17"]);
    expect(env).toBe("192.168.64.17");
    expect(err).toContain("192.168.64.17, but this terminal can't reach it");
    expect(err).toContain("Starting anyway");
  });

  test("colima reports none → the last saved address is kept, and said to be old", async () => {
    const { ips, env, err } = await start("", "192.168.64.13");
    expect(ips).toEqual(["192.168.64.13", "192.168.64.13", "192.168.64.13"]);
    expect(env).toBe("192.168.64.13");
    expect(err).toContain("Keeping the last known address, 192.168.64.13");
  });

  test("none reported and none saved → blank, but not silently", async () => {
    const { rc, ips, env, err } = await start("");
    expect(rc).toBe(0);
    expect(ips).toEqual(["", "", ""]);
    expect(env).toBeUndefined();
    expect(err).toContain("no reachable IP yet");
    expect(err).not.toContain("Keeping");
  });

  test("control: a reachable VM says none of this", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    const { ctx, stderr } = makeCtx(fs);
    await cmd.run([], ctx);
    expect(stderr.text()).not.toContain("reach");
  });
});

describe("StartCommand — guards", () => {
  test("cwd inside .dridock/ is a subdirectory → rc 1 with cd advice (#123)", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/proj/.dridock/config.yml", "id: abc\n");
    const cmd = new StartCommand("dridock:latest", {
      colima: new InMemoryColima(), docker: new InMemoryDocker(), runtime: new InMemoryContainerRuntime(),
      git: new StubGitToplevel("/proj"), hostGit: new StubHostGit(), probe: new StubProcessProbe(),
    });
    const { ctx, stderr } = makeCtx(fs, "/proj/.dridock");
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("runs from the project root, not a subdirectory");
    expect(stderr.text()).toContain("cd /proj && dridock start");
  });

  test("no config.yml → rc 1 + bootstrap hint", async () => {
    const fs = new InMemoryFileSystem();
    const cmd = new StartCommand("dridock:latest", {
      colima: new InMemoryColima(), docker: new InMemoryDocker(), runtime: new InMemoryContainerRuntime(),
      git: new StubGitToplevel("/p"), hostGit: new StubHostGit(), probe: new StubProcessProbe(),
    });
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("no dridock project here");
  });
});

describe("StartCommand — #42 tightening: pre-launch orphan-session sanity check", () => {
  test("current id owns dir + no orphans → NO warning, launch proceeds", async () => {
    const savedXdg = process.env["XDG_CONFIG_HOME"];
    process.env["XDG_CONFIG_HOME"] = "/home/alan/.config";
    try {
      const { fs, runtime, cmd } = seedProjectVmRunning();
      // Seed only the OWN dir — that's not an orphan of itself.
      fs.seed("/home/alan/.config/dridock/projects/abc/dot/.claude/projects/-p/session.jsonl", "{}");
      const { ctx, stderr } = makeCtx(fs);
      const rc = await cmd.run([], ctx);
      expect(rc).toBe(0);
      // #48 status lines write to stderr on every launch; assert no
      // orphan warning fired rather than expecting stderr fully empty.
      expect(stderr.text()).not.toContain("you're launching id");
      expect(stderr.text()).not.toContain("session state under OTHER project id");
      expect(runtime.runs.length).toBe(1);
    } finally {
      if (savedXdg === undefined) delete process.env["XDG_CONFIG_HOME"];
      else process.env["XDG_CONFIG_HOME"] = savedXdg;
    }
  });

  test("foreign id has sessions for this cwd → stderr warning + launch STILL proceeds (bash-parity, no block)", async () => {
    const savedXdg = process.env["XDG_CONFIG_HOME"];
    process.env["XDG_CONFIG_HOME"] = "/home/alan/.config";
    try {
      const { fs, runtime, cmd } = seedProjectVmRunning();
      // Own id: abc. Foreign id 69adc719 has sessions for /p.
      fs.seed("/home/alan/.config/dridock/projects/69adc719/dot/.claude/projects/-p/leftover.jsonl", "{}");
      fs.seed("/home/alan/.config/dridock/projects/69adc719/dot/.claude/projects/-p/leftover2.jsonl", "{}");
      const { ctx, stderr } = makeCtx(fs);
      const rc = await cmd.run([], ctx);
      expect(rc).toBe(0); // NOT blocked
      const warn = stderr.text();
      expect(warn).toContain(`you're launching id abc`);
      expect(warn).toContain(`/home/alan/.config/dridock/projects/69adc719/dot/.claude/projects/-p`);
      expect(warn).toContain(`(2 entries)`);
      expect(warn).toContain(`Continuing with id abc anyway`);
      expect(runtime.runs.length).toBe(1);
    } finally {
      if (savedXdg === undefined) delete process.env["XDG_CONFIG_HOME"];
      else process.env["XDG_CONFIG_HOME"] = savedXdg;
    }
  });

  test("foreign dir exists but is empty → NO warning (clobber-remnant not signal)", async () => {
    const savedXdg = process.env["XDG_CONFIG_HOME"];
    process.env["XDG_CONFIG_HOME"] = "/home/alan/.config";
    try {
      const { fs, cmd } = seedProjectVmRunning();
      // Empty dir under a foreign id — should be skipped by the scanner.
      await fs.mkdirRecursive("/home/alan/.config/dridock/projects/deadbeef/dot/.claude/projects/-p");
      const { ctx, stderr } = makeCtx(fs);
      const rc = await cmd.run([], ctx);
      expect(rc).toBe(0);
      // #48 status lines write to stderr; assert no orphan warning fired.
      expect(stderr.text()).not.toContain("session state under OTHER project id");
    } finally {
      if (savedXdg === undefined) delete process.env["XDG_CONFIG_HOME"];
      else process.env["XDG_CONFIG_HOME"] = savedXdg;
    }
  });
});

describe("StartCommand — #48 liveness status lines on stderr", () => {
  test("warm-path (VM up, container exists) → 🚀 entry + 🔄 attach lines", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    // Seed the interactive container as already-present so runInteractive
    // hits the attach branch (not the fresh-run branch).
    runtime.seedPs("claude-p-abc", { name: "claude-p-abc", status: "Exited (0) 2 hours ago", image: "dridock:latest" });
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(0);
    const err = stderr.text();
    expect(err).toContain(`🚀 dridock start (project: abc)`);
    expect(err).toContain(`🔄 attaching to container claude-p-abc`);
    // Warm-path skips the "VM ready" line to avoid narration noise.
    expect(err).not.toContain(`VM cb-abc ready`);
    // Attach branch — startAttached called, no fresh run.
    expect(runtime.runs).toEqual([]);
    expect(runtime.starts).toHaveLength(1);
  });

  test("cold-path (VM absent) → 🚀 entry + ✓ VM ready + 🔧 starting", async () => {
    const { colima, runtime, cmd, fs } = seedProjectWithInfra();
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(0);
    // Confirm colima did start (cold path).
    expect(colima.starts.map((s) => s.profile)).toContain("cb-abc");
    const err = stderr.text();
    expect(err).toContain(`🚀 dridock start (project: abc)`);
    expect(err).toContain(`✓ VM cb-abc ready`);
    expect(err).toContain(`🔧 starting container claude-p-abc`);
    expect(runtime.runs).toHaveLength(1);
  });

  test("programmatic (-p) fresh spawn → 🔧 with '-p mode' suffix", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run(["-p", "hello"], ctx);
    expect(rc).toBe(0);
    const err = stderr.text();
    expect(err).toContain(`🚀 dridock start (project: abc)`);
    expect(err).toContain(`🔧 starting container claude-p-abc_prog (-p mode)`);
    expect(runtime.runs).toHaveLength(1);
  });
});

describe("StartCommand — VM cold-start (P4b — no more bash stub)", () => {
  test("VM absent + cb-infra ready → colima start invoked, image seeded, container run", async () => {
    const { colima, docker, runtime, cmd, fs } = seedProjectWithInfra();
    const { ctx } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(0);
    // Colima started the project VM
    expect(colima.starts.map((s) => s.profile)).toContain("cb-abc");
    // Image was seeded from cb-infra to the project context
    expect(docker.saves).toContainEqual({ source: infraContext(), image: "dridock:latest", target: "colima-cb-abc" });
    // Container run happened
    expect(runtime.runs.length).toBe(1);
  });

  test("VM absent + cb-infra NOT seeded → rc 1 with 'build the image' hint (no docker run)", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/p/.dridock/config.yml", "id: abc\n");
    const runtime = new InMemoryContainerRuntime();
    const cmd = new StartCommand("dridock:latest", {
      colima: new InMemoryColima(), docker: new InMemoryDocker(), runtime,
      git: new StubGitToplevel("/p"), hostGit: new StubHostGit(), probe: new StubProcessProbe(),
    });
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("VM start failed");
    expect(runtime.runs).toEqual([]);
  });

  test("VM already running → no colima start, container runs directly", async () => {
    const { colima, runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(0);
    // No `colima start cb-abc` — VM was already up
    expect(colima.starts.map((s) => s.profile)).not.toContain("cb-abc");
    expect(runtime.runs.length).toBe(1);
  });
});

describe("StartCommand — full argv-parity (all P4b sidecars + mounts + env)", () => {
  test("run recorded with host network, per-project data-dir mount, all essential env", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    const run = runtime.runs[0]!;
    expect(run.network).toBe("host");
    // Per-project data dir mount
    expect(run.mounts).toContainEqual({ host: "/home/alan/.config/dridock/projects/abc/dot/.claude", container: "/home/claude/.claude" });
    // NOT host global
    expect(run.mounts).not.toContainEqual({ host: "/home/alan/.claude", container: "/home/claude/.claude" });
    // Consult mount; the framework-bugs drop dir is gone (#160)
    expect(run.mounts.some((m) => m.container.includes("framework-bugs"))).toBe(false);
    expect(run.mounts).toContainEqual({ host: "/home/alan/.config/dridock/consult", container: "/home/claude/framework-consult" });
    // Essential env
    expect(run.env).toContainEqual({ key: "DRIDOCK_WORKSPACE", value: "/p" });
    expect(run.env).toContainEqual({ key: "DRIDOCK_PROJECT_ID", value: "abc" });
    expect(run.env).toContainEqual({ key: "DRIDOCK_CONTAINER_NAME", value: "claude-p-abc" });
    expect(run.env.some((e) => e.key === "DRIDOCK_FRAMEWORK_BUGS_DIR")).toBe(false);
    expect(run.env).toContainEqual({ key: "DRIDOCK_HOST_PLATFORM", value: `${process.platform}-${process.arch}` });
    expect(run.env).toContainEqual({ key: "DRIDOCK_CONSULT_DIR", value: "/home/claude/framework-consult" });
    expect(run.env).toContainEqual({ key: "DRIDOCK_VM_IP", value: "192.168.64.13" });
    // Command is bare (entrypoint prepends `claude`)
    expect(run.cmd).not.toContain("claude");
  });

  test("auth sidecars written for all three roles under the data dir", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    // #51: inject the auth values via ctx.env instead of process.env.
    // Pre-fix leak (caught by Arfy on the #51 re-verify): a real host
    // env with CLAUDEBOX_NO_API_KEY=1 (dridock-dev machines set this
    // so an ANTHROPIC_API_KEY doesn't shadow the claude.ai OAuth
    // login) would blank the field before writing, failing the
    // assertion. Isolated env kills the leak.
    const { ctx } = makeCtx(fs, {
      env: {
        ANTHROPIC_API_KEY: "sk-ant-test-abc",
        CLAUDE_CODE_OAUTH_TOKEN: "oauth-test-xyz",
      },
    });
    await cmd.run([], ctx);
    for (const suffix of ["", "_prog", "_cron"]) {
      const path = `/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc${suffix}-auth`;
      expect(await fs.readText(path)).toContain("ANTHROPIC_API_KEY=sk-ant-test-abc");
      expect(await fs.readText(path)).toContain("CLAUDE_CODE_OAUTH_TOKEN=oauth-test-xyz");
      expect(fs.modeOf(path)).toBe(0o600);
    }
  });

  test("secrets sidecars copy .dridock/secrets.env into all three roles", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    fs.seed("/p/.dridock/secrets.env", "GH_TOKEN=ghp_test\n", { mode: 0o600 });
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    for (const suffix of ["", "_prog", "_cron"]) {
      const path = `/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc${suffix}-secrets`;
      expect(await fs.readText(path)).toBe("GH_TOKEN=ghp_test\n");
      expect(fs.modeOf(path)).toBe(0o600);
    }
  });

  test("VM-IP sidecar written with the wait-reachable IP", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    const path = "/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc_prog-vmip";
    expect(await fs.readText(path)).toContain("DRIDOCK_VM_IP=192.168.64.13");
    expect(fs.modeOf(path)).toBe(0o644);
  });

  test("network.hostname from config.yml surfaces in vmip sidecar + DRIDOCK_HOSTNAME env", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    // Replace project config with hostname
    fs.seed("/p/.dridock/config.yml", "id: abc\nnetwork:\n  hostname: my-project\n");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    const path = "/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc-vmip";
    expect(await fs.readText(path)).toContain("DRIDOCK_HOSTNAME=my-project");
    expect(runtime.runs[0]!.env).toContainEqual({ key: "DRIDOCK_HOSTNAME", value: "my-project" });
  });

  test("empty CDP + hostagent sidecars written when bridges are down (bash 'always write' pattern)", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    for (const suffix of ["", "_prog", "_cron"]) {
      expect(await fs.readText(`/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc${suffix}-cdp`)).toBe("");
      // host-agent sidecar always has the two vars, empty when down
      expect(await fs.readText(`/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc${suffix}-hostagent`))
        .toBe("DRIDOCK_HOST_AGENT_URL=\nDRIDOCK_HOST_AGENT_TOKEN=\n");
    }
  });

  test("CDP marker present → cdp sidecar populated + DRIDOCK_HOST_CDP_URL env", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    fs.seed("/home/alan/.config/dridock/projects/abc/.cdp-url", "http://192.168.64.1:9223\n");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    expect(await fs.readText("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc-cdp")).toContain("DRIDOCK_HOST_CDP_URL=http://192.168.64.1:9223");
    expect(runtime.runs[0]!.env).toContainEqual({ key: "DRIDOCK_HOST_CDP_URL", value: "http://192.168.64.1:9223" });
  });

  test("DRIDOCK_ENV_FOO=bar → -e FOO=bar + entry in -env sidecar", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs, { env: { DRIDOCK_ENV_MY_VAR: "hello" } });
    await cmd.run([], ctx);
    expect(runtime.runs[0]!.env).toContainEqual({ key: "MY_VAR", value: "hello" });
    expect(await fs.readText("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc_prog-env")).toBe("MY_VAR=hello\n");
  });

  test("DRIDOCK_MOUNT_SCRATCH=/opt → -v /opt:/opt added to mounts", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs, { env: { DRIDOCK_MOUNT_SCRATCH: "/opt/scratch" } });
    await cmd.run([], ctx);
    expect(runtime.runs[0]!.mounts).toContainEqual({ host: "/opt/scratch", container: "/opt/scratch" });
  });

  test("DRIDOCK_GIT_NAME/EMAIL sourced from HostGit config", async () => {
    const { colima, docker, runtime, fs } = seedProjectVmRunning();
    const hostGit = new StubHostGit();
    hostGit.seedConfig("user.name", "Alan Berezin");
    hostGit.seedConfig("user.email", "alan@example.com");
    const cmd = new StartCommand("dridock:latest", {
      colima, docker, runtime,
      git: new StubGitToplevel("/p"), hostGit, probe: new StubProcessProbe(),
    });
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    expect(runtime.runs[0]!.env).toContainEqual({ key: "DRIDOCK_GIT_NAME", value: "Alan Berezin" });
    expect(runtime.runs[0]!.env).toContainEqual({ key: "DRIDOCK_GIT_EMAIL", value: "alan@example.com" });
  });

  test("DRIDOCK_TMPFS_TMP=2g → --tmpfs /tmp:size=2g,exec,mode=1777", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs, { env: { DRIDOCK_TMPFS_TMP: "2g" } });
    await cmd.run([], ctx);
    expect(runtime.runs[0]!.tmpfs).toContain("/tmp:size=2g,exec,mode=1777");
  });

  test("DRIDOCK_TMPFS_TMP=1 → shorthand expands to 2g", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs, { env: { DRIDOCK_TMPFS_TMP: "1" } });
    await cmd.run([], ctx);
    expect(runtime.runs[0]!.tmpfs).toContain("/tmp:size=2g,exec,mode=1777");
  });

  test("features list from config.yml → written to .features sidecar", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    fs.seed("/p/.dridock/config.yml", "id: abc\nfeatures: [typescript, python]\n");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    expect(await fs.readText("/home/alan/.config/dridock/projects/abc/dot/.claude/.features"))
      .toBe("typescript python\n");
  });
});

describe("StartCommand — programmatic path with all fidelity", () => {
  test("valid -p reaches _prog container with validated args, DRIDOCK_CONTAINER_NAME per-role", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    const rc = await cmd.run(["-p", "hello world"], ctx);
    expect(rc).toBe(0);
    const run = runtime.runs[0]!;
    expect(run.containerName).toBe("claude-p-abc_prog");
    expect(run.mode).toBe("attached");
    // Bare cmd (entrypoint prepends claude)
    expect(run.cmd).not.toContain("claude");
    expect(run.cmd).toContain("-p");
    expect(run.cmd).toContain("hello world");
    // DRIDOCK_CONTAINER_NAME set to the _prog variant. Only ONE entry
    // (baseRunArgs uses the role's cname directly — no need for the
    // per-run override bash has at :3288 since bash's DOCKER_ARGS uses
    // the interactive name).
    const containerNameEntries = run.env.filter((e) => e.key === "DRIDOCK_CONTAINER_NAME");
    expect(containerNameEntries).toHaveLength(1);
    expect(containerNameEntries[0]!.value).toBe("claude-p-abc_prog");
  });

  test("second -p reuses via _prog args sidecar + startAttached (no name collision)", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    runtime.seedPs("claude-p-abc_prog", { name: "claude-p-abc_prog", status: "Exited (0) 3m", image: "dridock:latest" });
    const { ctx } = makeCtx(fs);
    await cmd.run(["-p", "hi again"], ctx);
    expect(runtime.runs).toEqual([]);
    expect(runtime.starts).toEqual([{ context: "colima-cb-abc", container: "claude-p-abc_prog" }]);
    const argsFile = await fs.readText("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc_prog-args");
    expect(argsFile).toContain("hi again");
  });

  test("-p --update → writes _prog-update sidecar", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    await cmd.run(["-p", "hi", "--update"], ctx);
    expect(await fs.exists("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc_prog-update")).toBe(true);
  });
});

describe("StartCommand — interactive path with sidecars", () => {
  test("interactive with --no-continue writes the sidecar; without removes it", async () => {
    const { fs, cmd } = seedProjectVmRunning();
    // Seed a stale sidecar to prove we remove it on the no-flag path
    fs.seed("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc-no-continue", "");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);   // no --no-continue → removed
    expect(await fs.exists("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc-no-continue")).toBe(false);
    // With --no-continue → written
    await cmd.run(["--no-continue"], ctx);
    expect(await fs.exists("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc-no-continue")).toBe(true);
  });

  test("interactive extra args written to sidecar (excluding wrapper-only flags)", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    await cmd.run(["--resume", "--update"], ctx);
    const sidecar = await fs.readText("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-p-abc-interactive-args");
    expect(sidecar).toContain("--resume");
    expect(sidecar).not.toContain("--update"); // wrapper flag, not passed to claude
    // Container CMD stays bare
    expect(runtime.runs[0]!.cmd).not.toContain("--resume");
  });
});

describe("StartCommand — validator rejections still fire before any side effect", () => {
  test("VM down + invalid --effort → rc 1 rejection (validator runs BEFORE ensure)", async () => {
    const fs = new InMemoryFileSystem();
    fs.seed("/p/.dridock/config.yml", "id: abc\n");
    const cmd = new StartCommand("dridock:latest", {
      colima: new InMemoryColima(), docker: new InMemoryDocker(), runtime: new InMemoryContainerRuntime(),
      git: new StubGitToplevel("/p"), hostGit: new StubHostGit(), probe: new StubProcessProbe(),
    });
    const { ctx } = makeCtx(fs);
    try {
      await cmd.run(["-p", "hi", "--effort", "hihg"], ctx);
      throw new Error("expected DridockError");
    } catch (e) {
      expect(e).toBeInstanceOf(DridockError);
      expect((e as DridockError).exitCode).toBe(1);
      expect((e as Error).message).toContain("Invalid effort");
    }
  });
});

describe("StartCommand — DRIDOCK_AGENT_NAME auto-inject from agents.yml", () => {
  test("roster with sole `environment: container` agent → injected as -e DRIDOCK_AGENT_NAME", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    fs.seed("/p/.dridock/agents.yml",
      "team: t\nagents:\n  - name: Bear\n    environment: container\n  - name: Arfy\n    environment: host-macos\nhuman: Alan\n");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    const run = runtime.runs[0]!;
    expect(run.env).toContainEqual({ key: "DRIDOCK_AGENT_NAME", value: "Bear" });
  });

  test("no roster (non-team project) → no DRIDOCK_AGENT_NAME injected (silent skip)", async () => {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    // No agents.yml seeded → soleAgentByEnvironment can't find one.
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    const run = runtime.runs[0]!;
    expect(run.env.some((e) => e.key === "DRIDOCK_AGENT_NAME")).toBe(false);
  });

  test("multiple container agents in roster → skip auto-inject (ambiguous)", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    fs.seed("/p/.dridock/agents.yml",
      "team: t\nagents:\n  - name: Bear1\n    environment: container\n  - name: Bear2\n    environment: container\n");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    const run = runtime.runs[0]!;
    // Zero DRIDOCK_AGENT_NAME entries from auto-inject; user must set
    // DRIDOCK_ENV_DRIDOCK_AGENT_NAME explicitly in the multi-container-agent case.
    expect(run.env.some((e) => e.key === "DRIDOCK_AGENT_NAME")).toBe(false);
  });

  test("roster with zero container agents → skip auto-inject", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    fs.seed("/p/.dridock/agents.yml", "team: t\nagents:\n  - name: Arfy\n    environment: host-macos\n");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    const run = runtime.runs[0]!;
    expect(run.env.some((e) => e.key === "DRIDOCK_AGENT_NAME")).toBe(false);
  });

  test("malformed agents.yml → start still succeeds, auto-inject skipped, and it SAYS so", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    // Missing 'name:' on the agent item → parseRoster throws.
    fs.seed("/p/.dridock/agents.yml", "team: t\nagents:\n  - role: eng\n");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(0);   // start doesn't die on a bad roster
    const run = runtime.runs[0]!;
    expect(run.env.some((e) => e.key === "DRIDOCK_AGENT_NAME")).toBe(false);
    expect(stderr.text()).toContain("DRIDOCK_AGENT_NAME isn't set from it");
  });

  test("#136: a 5.x roster with no 'team:' → start warns with the fix instead of silently dropping the name", async () => {
    const { fs, runtime, cmd } = seedProjectVmRunning();
    fs.seed("/p/.dridock/agents.yml", "agents:\n  - name: Bear\n    environment: container\n");
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(0);
    expect(runtime.runs[0]!.env.some((e) => e.key === "DRIDOCK_AGENT_NAME")).toBe(false);
    expect(stderr.text()).toContain("'team:' is required since dridock 6.0 (#136)");
  });
});

describe("shellQuote — bash %q parity", () => {
  test("simple args", () => expect(shellQuote(["-p", "hello"])).toBe("'-p' 'hello'"));
  test("embedded single quote", () => expect(shellQuote(["it's"])).toBe(`'it'\\''s'`));
  test("empty", () => expect(shellQuote(["a", "", "b"])).toBe("'a' '' 'b'"));
});


/* ── #80: a data-dir migration must force a container recreate ────────────── */

describe("StartCommand — migration invalidates existing containers", () => {
  test("after moving the data dir, stale containers are REMOVED so their mounts are rebuilt", async () => {
    const { fs, runtime, cmd, docker } = seedProjectVmRunning();
    // Pre-phase-2 layout: the project's data still lives at <root>/claude, so
    // this start will migrate it.
    fs.seed("/home/alan/.config/dridock/projects/abc/claude/history.jsonl", "session\n");
    for (const n of ["claude-p-abc", "claude-p-abc_prog", "claude-p-abc_cron"]) {
      docker.seedContainer("colima-cb-abc", n, { name: n, imageId: "sha256:infra-1", status: "exited" });
    }
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);

    // Docker does NOT error when a bind source disappears — it recreates the
    // path as an EMPTY dir and the agent wakes with no memory. The only way a
    // container picks up the new source is being recreated, and `dridock down`
    // does not remove. Found on a live project during the #80 gate test.
    const removed = docker.removals.map((r) => r.name);
    expect(removed).toContain("claude-p-abc");
    expect(removed).toContain("claude-p-abc_prog");
    expect(removed).toContain("claude-p-abc_cron");
    void runtime;
  });

  test("#126: a RUNNING container (cron included) → refuse BEFORE moving anything", async () => {
    const { fs, runtime, cmd, docker } = seedProjectVmRunning();
    fs.seed("/home/alan/.config/dridock/projects/abc/claude/history.jsonl", "session\n");
    docker.seedContainerSummary("colima-cb-abc", { name: "claude-p-abc_cron", state: "running", sameBinds: [] });
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(1);
    expect(stderr.text()).toContain("claude-p-abc_cron is running on it");
    expect(stderr.text()).toContain("nothing was changed");
    // The data stayed put, nothing was removed, nothing launched.
    expect(await fs.exists("/home/alan/.config/dridock/projects/abc/claude/history.jsonl")).toBe(true);
    expect(docker.removals).toEqual([]);
    expect(runtime.runs).toEqual([]);
  });

  test("#126: docker can't be asked whether one is running → refuse, nothing moved", async () => {
    const { fs, cmd, docker } = seedProjectVmRunning();
    fs.seed("/home/alan/.config/dridock/projects/abc/claude/history.jsonl", "session\n");
    docker.listFails = true;
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run([], ctx)).toBe(1);
    expect(stderr.text()).toContain("docker couldn't be asked");
    expect(await fs.exists("/home/alan/.config/dridock/projects/abc/claude/history.jsonl")).toBe(true);
  });

  test("with nothing to migrate, no containers are removed", async () => {
    const { fs, cmd, docker } = seedProjectVmRunning();
    // Already on the new layout — a start must not gratuitously destroy
    // containers, which would throw away every unmounted thing in them.
    fs.seed("/home/alan/.config/dridock/projects/abc/dot/.claude/history.jsonl", "session\n");
    const { ctx } = makeCtx(fs);
    await cmd.run([], ctx);
    expect(docker.removals.map((r) => r.name)).toEqual([]);
  });
});

describe("StartCommand — #110 launch-time wiring", () => {
  function fixture(image: string, variant: "full" | "minimal", keepAwake?: { available(): boolean; hold(pid: number): void }) {
    const b = seedProjectVmRunning();
    // Fixture's cb-infra is 3.3.7, far behind any current wrapper.
    b.docker.seedImage(infraContext(), image, "3.3.7");
    b.docker.seedImage("colima-cb-abc", image, "3.3.7");
    const cmd = new StartCommand(image, {
      colima: b.colima, docker: b.docker, runtime: b.runtime,
      git: new StubGitToplevel("/p"), hostGit: new StubHostGit(), probe: new StubProcessProbe(),
      ...(keepAwake ? { keepAwake } : {}),
    }, variant);
    return { ...b, cmd };
  }

  test("drift warning names the image start runs and its make target", async () => {
    const { fs, cmd } = fixture("dridock:latest-minimal", "minimal");
    const { ctx, stderr } = makeCtx(fs, { env: { XDG_CONFIG_HOME: "/home/alan/.config" } });
    expect(await cmd.run([], ctx)).toBe(0);
    expect(stderr.text()).toContain("cb-infra image dridock:latest-minimal (3.3.7)");
    expect(stderr.text()).toContain("make build-minimal");
  });

  test("DRIDOCK_NO_DRIFT_WARN=1 → no drift line", async () => {
    const { fs, cmd } = fixture("dridock:latest", "full");
    const { ctx, stderr } = makeCtx(fs, { env: { XDG_CONFIG_HOME: "/home/alan/.config", DRIDOCK_NO_DRIFT_WARN: "1" } });
    expect(await cmd.run([], ctx)).toBe(0);
    expect(stderr.text()).not.toContain("cb-infra image");
  });

  test("DRIDOCK_CAFFEINATE=1 → holds the dridock process's own pid before attaching", async () => {
    const holds: number[] = [];
    const { fs, cmd, runtime } = fixture("dridock:latest", "full", { available: () => true, hold: (p) => { holds.push(p); } });
    const { ctx } = makeCtx(fs, { env: { XDG_CONFIG_HOME: "/home/alan/.config", DRIDOCK_CAFFEINATE: "1" } });
    expect(await cmd.run([], ctx)).toBe(0);
    expect(holds).toEqual([process.pid]);
    expect(runtime.runs.length).toBe(1);
  });

  test("-p mode is covered too (3.x held for both foreground paths)", async () => {
    const holds: number[] = [];
    const { fs, cmd } = fixture("dridock:latest", "full", { available: () => true, hold: (p) => { holds.push(p); } });
    const { ctx } = makeCtx(fs, { env: { XDG_CONFIG_HOME: "/home/alan/.config", DRIDOCK_CAFFEINATE: "1" } });
    await cmd.run(["-p", "hi"], ctx);
    expect(holds).toEqual([process.pid]);
  });
});

/* ── #123: identity, root-only start, adoption wiring ──────────────────── */
describe("StartCommand — #123 path independence", () => {
  test("first 6.0 start writes the inferred name once and names the container by it", async () => {
    const { fs, cmd, runtime } = seedProjectVmRunning();
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run([], ctx)).toBe(0);
    expect(await fs.readText("/p/.dridock/project.yml")).toContain("\nname: p\n");
    expect(stderr.text()).toContain("wrote  name: p  to .dridock/project.yml");
    expect(runtime.runs[0]!.containerName).toBe("claude-p-abc");
  });

  test("the container is labelled with its workspace and id, so adoption never has to infer them", async () => {
    const { fs, cmd, runtime } = seedProjectVmRunning();
    const { ctx } = makeCtx(fs);
    expect(await cmd.run([], ctx)).toBe(0);
    expect(runtime.runs[0]!.labels).toEqual([
      { key: "org.dridock.workspace", value: "/p" },
      { key: "org.dridock.id", value: "abc" },
    ]);
  });

  test("a git subdirectory that isn't a dridock project gets 'no dridock project', not a bogus root", async () => {
    const fs = new InMemoryFileSystem();
    const cmd = new StartCommand("dridock:latest", {
      colima: new InMemoryColima(), docker: new InMemoryDocker(), runtime: new InMemoryContainerRuntime(),
      git: new StubGitToplevel("/repo"), hostGit: new StubHostGit(), probe: new StubProcessProbe(),
    });
    const { ctx, stderr } = makeCtx(fs, { cwd: "/repo/src" });
    expect(await cmd.run([], ctx)).toBe(1);
    expect(stderr.text()).toContain("no dridock project here");
    expect(stderr.text()).not.toContain("runs from the project root");
  });

  test("a declared name wins over the directory, so a rename changes nothing", async () => {
    const { fs, cmd, runtime } = seedProjectVmRunning();
    fs.seed("/p/.dridock/project.yml", "name: stable\n");
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run([], ctx)).toBe(0);
    expect(runtime.runs[0]!.containerName).toBe("claude-stable-abc");
    expect(stderr.text()).not.toContain("wrote  name:");
  });

  test("from a subdirectory → refused before any VM or container work", async () => {
    const { fs, cmd, colima, runtime } = seedProjectWithInfra();
    const { ctx, stderr } = makeCtx(fs, { cwd: "/p/src" });
    expect(await cmd.run([], ctx)).toBe(1);
    expect(stderr.text()).toContain("cd /p && dridock start");
    expect(runtime.runs).toEqual([]);
    expect(colima.starts).toEqual([]);
  });

  test("DRIDOCK_ALLOW_SUBDIR is reported as dead, and doesn't bypass the refusal", async () => {
    const { fs, cmd } = seedProjectWithInfra();
    const { ctx, stderr } = makeCtx(fs, { cwd: "/p/src", env: { DRIDOCK_ALLOW_SUBDIR: "1" } });
    expect(await cmd.run([], ctx)).toBe(1);
    expect(stderr.text()).toContain("DRIDOCK_ALLOW_SUBDIR=1 no longer does anything");
  });

  test("a stopped pre-6.0 container is adopted: removed, then created under the new name", async () => {
    const { fs, cmd, docker, runtime } = seedProjectVmRunning();
    docker.seedContainerSummary("colima-cb-abc", { name: "claude-_p", state: "exited", sameBinds: ["/p"] });
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run([], ctx)).toBe(0);
    expect(docker.removals.map((r) => r.name)).toContain("claude-_p");
    expect(stderr.text()).toContain("adopting claude-_p → claude-p-abc");
    expect(runtime.runs[0]!.containerName).toBe("claude-p-abc");
    expect(runtime.runs[0]!.env).toContainEqual({ key: "DRIDOCK_CONTAINER_NAME", value: "claude-p-abc" });
  });

  test("a RUNNING pre-6.0 container: nothing removed, this run attaches to it under its old name", async () => {
    const { fs, cmd, docker, runtime } = seedProjectVmRunning();
    docker.seedContainerSummary("colima-cb-abc", { name: "claude-_p", state: "running", sameBinds: ["/p"] });
    runtime.seedPs("claude-_p", { name: "claude-_p", status: "Up 2 hours", image: "dridock:latest" });
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run([], ctx)).toBe(0);
    expect(docker.removals).toEqual([]);
    expect(stderr.text()).toContain("dridock down");
    expect(stderr.text()).toContain("attaching to container claude-_p");
    // Its sidecars are refreshed under the name it actually reads.
    expect(await fs.exists("/home/alan/.config/dridock/projects/abc/dot/.claude/.claude-_p-auth")).toBe(true);
  });

  test("adoption refused (a copy) → rc 1, no container started", async () => {
    const { fs, cmd, docker, runtime } = seedProjectVmRunning();
    fs.seedDir("/p-copy");
    docker.seedContainerSummary("colima-cb-abc", { name: "claude-_p-copy", state: "exited", sameBinds: ["/p-copy"] });
    const { ctx, stderr } = makeCtx(fs);
    expect(await cmd.run([], ctx)).toBe(1);
    expect(stderr.text()).toContain("COPY");
    expect(runtime.runs).toEqual([]);
  });
});

test("#123: first start after a move → rc 1 with the session-history mv; the next start proceeds", async () => {
  const { fs, cmd, runtime } = seedProjectVmRunning();
  fs.seed("/home/alan/.config/dridock/projects/abc/last-workspace", "/old\n");
  fs.seed("/home/alan/.config/dridock/projects/abc/dot/.claude/projects/-old/s.jsonl", "{}");
  const first = makeCtx(fs);
  expect(await cmd.run([], first.ctx)).toBe(1);
  expect(first.stderr.text()).toContain("this project moved: /old → /p");
  expect(first.stderr.text()).toContain("mv '/home/alan/.config/dridock/projects/abc/dot/.claude/projects/-old'");
  expect(runtime.runs).toEqual([]);
  const second = makeCtx(fs);
  expect(await cmd.run([], second.ctx)).toBe(0);
});

test("#133: start reports the orphaned CRON history too — it never used to mention it", async () => {
  const { fs, cmd, runtime } = seedProjectVmRunning();
  fs.seed("/home/alan/.config/dridock/projects/abc/last-workspace", "/old\n");
  fs.seed("/home/alan/.config/dridock/projects/abc/dot/.claude/projects/-old/s.jsonl", "{}");
  fs.seed("/home/alan/.config/dridock/projects/abc/dot/.claude/cron/history/old/run1/activity.jsonl", "{}");
  const { ctx, stderr } = makeCtx(fs);
  expect(await cmd.run([], ctx)).toBe(1);
  // Both, in one message, each with its own slug rule.
  expect(stderr.text()).toContain("mv '/home/alan/.config/dridock/projects/abc/dot/.claude/projects/-old'");
  expect(stderr.text()).toContain("mv '/home/alan/.config/dridock/projects/abc/dot/.claude/cron/history/old'");
  expect(runtime.runs).toEqual([]);
});


/* ── #126: image drift never kills a running container ────────────────────── */

describe("StartCommand — image drift (#126)", () => {
  test("stale and STOPPED → recreated, as before", async () => {
    const { fs, runtime, cmd, docker } = seedProjectVmRunning();
    docker.seedContainer("colima-cb-abc", "claude-p-abc", { name: "claude-p-abc", imageId: "sha256:OLD", status: "exited" });
    const { ctx, stderr } = makeCtx(fs);
    await cmd.run([], ctx);
    expect(docker.removals.map((r) => r.name)).toEqual(["claude-p-abc"]);
    expect(stderr.text()).toContain("recreating container claude-p-abc (image drifted)");
    expect(runtime.runs.length).toBe(1);
  });

  test("stale but RUNNING → rc 1, left alone, nothing launched, the way forward printed", async () => {
    const { fs, runtime, cmd, docker } = seedProjectVmRunning();
    docker.seedContainer("colima-cb-abc", "claude-p-abc", { name: "claude-p-abc", imageId: "sha256:OLD", status: "running" });
    const { ctx, stderr } = makeCtx(fs);
    const rc = await cmd.run([], ctx);
    expect(rc).toBe(1);
    expect(docker.removals).toEqual([]);
    expect(runtime.runs).toEqual([]);
    expect(stderr.text()).toContain("claude-p-abc is running on an older image");
    expect(stderr.text()).toContain("dridock down && dridock start");
  });

  test("same image and RUNNING → no refusal (the drift check is what refuses, not 'running')", async () => {
    const { fs, cmd, docker } = seedProjectVmRunning();
    docker.seedContainer("colima-cb-abc", "claude-p-abc", { name: "claude-p-abc", imageId: "sha256:infra-1", status: "running" });
    const { ctx, stderr } = makeCtx(fs);
    await cmd.run([], ctx);
    expect(docker.removals).toEqual([]);
    expect(stderr.text()).not.toContain("older image");
  });
});

/* ── #181: a failed -p in a project with no login says how to log in ──────── */
describe("StartCommand — no Claude login (#181)", () => {
  const DATA = "/home/alan/.config/dridock/projects/abc/dot/.claude";
  async function failP(o: { env?: Record<string, string>; files?: Record<string, string>; rc?: number; reuse?: boolean } = {}): Promise<{ rc: number; err: string; out: string }> {
    const { runtime, cmd, fs } = seedProjectVmRunning();
    for (const [p, c] of Object.entries(o.files ?? {})) fs.seed(p, c);
    if (o.reuse === true) runtime.seedPs("claude-p-abc_prog", { name: "claude-p-abc_prog", status: "Exited (1) 3m", image: "dridock:latest" });
    runtime.nextRc.set(`${o.reuse === true ? "start" : "run"}:claude-p-abc_prog`, o.rc ?? 1);
    const { ctx, stderr, stdout } = makeCtx(fs, { env: o.env ?? {} });
    return { rc: await cmd.run(["-p", "hi"], ctx), err: stderr.text(), out: stdout.text() };
  }
  const HINT = "this project has no Claude login yet";

  test("nothing to log in with → claude's rc is kept, and stderr says what works", async () => {
    const r = await failP({ rc: 1 });
    expect(r.rc).toBe(1);
    expect(r.err).toContain(HINT);
    expect(r.err).toContain("dridock start   then type /login");
    expect(r.err).toContain("dridock setup-token");
    expect(r.err).toContain("chmod 600 .dridock/secrets.env");
    expect(r.out).not.toContain(HINT);   // stdout is the caller's JSON
  });
  test("also on a reused container", async () => expect((await failP({ reuse: true })).err).toContain(HINT));
  test("a run that worked says nothing", async () => expect((await failP({ rc: 0 })).err).not.toContain(HINT));
  test("a token the user opted out of forwarding doesn't count as a login", async () =>
    expect((await failP({ env: { CLAUDE_CODE_OAUTH_TOKEN: "t", DRIDOCK_NO_OAUTH_TOKEN: "1" } })).err).toContain(HINT));
  test("an empty value in secrets.env, or an unrelated secret, doesn't count either", async () =>
    expect((await failP({ files: { "/p/.dridock/secrets.env": "CLAUDE_CODE_OAUTH_TOKEN=\nGH_TOKEN=x\n" } })).err).toContain(HINT));

  // With any possible credential the failure is something else: don't blame the login.
  const possible: [string, Parameters<typeof failP>[0]][] = [
    ["a stored login", { files: { [`${DATA}/.credentials.json`]: "{}" } }],
    ["an API key in the environment", { env: { ANTHROPIC_API_KEY: "k" } }],
    ["a setup-token in the environment", { env: { CLAUDE_CODE_OAUTH_TOKEN: "t" } }],
    ["a token in secrets.env", { files: { "/p/.dridock/secrets.env": "GH_TOKEN=x\nCLAUDE_CODE_OAUTH_TOKEN=t\n" } }],
    ["a forwarded provider setting", { env: { DRIDOCK_ENV_CLAUDE_CODE_USE_BEDROCK: "1" } }],
  ];
  for (const [name, o] of possible) {
    test(`${name} → no hint`, async () => {
      const r = await failP(o);
      expect(r.rc).toBe(1);
      expect(r.err).not.toContain(HINT);
    });
  }
});
