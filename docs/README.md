# dridock documentation

Documentation for this fork of claudebox — Claude Code in a per-project Colima VM.
(The fork was rebranded from `claudebox` to `dridock` in 3.0; canonical layout is
`.dridock/` project dirs and `DRIDOCK_*` env vars, with legacy `.dridock/` ← `.claudebox/`
project dirs + `CLAUDEBOX_*` env vars still read for one deprecation cycle.
See [design/3.0-migration.md](design/3.0-migration.md) for the migration.)
New here? Start with the top-level [README](../README.md) for install + quick start,
and [`CLAUDE.md`](../CLAUDE.md) for the repo conventions.

## Reference  

| Doc | What it covers |
|---|---|
| [environment-variables.md](environment-variables.md) | Every `DRIDOCK_*` setting (legacy `CLAUDEBOX_*` accepted); `DRIDOCK_ENV_*` (forward vars), `DRIDOCK_MOUNT_*` (extra mounts), secrets, caffeinate. |
| [customization.md](customization.md) | `~/.claude/bin` scripts, `init.d` hooks, always-active skills, MCP servers, plugins, and **profiles**. |
| [versioning.md](versioning.md) | Semver, the host↔image contract, release steps, and `dridock checkversion`. |
| [roadmap.md](roadmap.md) | Committed removals and breaking changes, each enforced by a test that fails when its release arrives with the removal undone. |
| [marketing/landing.md](marketing/landing.md) | The public pitch — what dridock is, how it compares to the alternatives, and when it is the wrong choice. Rendered as the GitHub Pages site via `docs/index.html`. |
| [documentation.md](documentation.md) | How to document this framework — house style, the `See also` rule, and the Mermaid convention (+ the `;` gotcha). |

## Modes

| Mode | What it covers |
|---|---|
| [interactive](modes/interactive.md) | The default TTY session. |
| [programmatic](modes/programmatic.md) | One-shot `-p` runs (JSON output). |
| [api](modes/api.md) | The HTTP server — native REST, OpenAI-compatible, and MCP surfaces. |
| [telegram](modes/telegram.md) | The Telegram bot. |
| [cron](modes/cron.md) | The scheduler daemon. |

## Design

| Doc | What it covers |
|---|---|
| [3.0-migration.md](design/3.0-migration.md) | The `dridock` rebrand + coordinated 3.0 migration guide. |
| [per-project-vm.md](design/per-project-vm.md) | The core: one isolated Colima VM per project, identity, image seeding, VM lifecycle. |
| [home-persistence.md](design/home-persistence.md) | How agent-written dotfiles survive a container recreate: the per-project `dot/` mount over `$HOME`, `.claude` folded into it, cache exclusions as named volumes, and the image-version gate. |
| [framework-dev-mode.md](design/framework-dev-mode.md) | Harness-dev mode — how a claudebot working on dridock itself gets the extra `dridock harness` verbs and startup surfacing of waiting consults and bug reports. |
| [upstream-sync.md](design/upstream-sync.md) | Keeping the fork current against `psyb0t/docker-claudebox` — what to pull, what has diverged permanently, and why. |
| [cli-help-contract.md](design/cli-help-contract.md) | Why there is no CLI framework, and the contract that replaces one: `usage` required on every command, `--help` answered by the dispatcher, and a conformance test asserting every verb answers it with no side effects. |
| [bootstrap.md](design/bootstrap.md) | `dridock bootstrap` — scaffolding a project + the durable `BRIEF.md`; secrets. |
| [multi-repo-projects.md](design/multi-repo-projects.md) | One project/VM spanning several repos. |
| [features-system.md](design/features-system.md) | 3.0 (#5): opt-in bundles via `features: [...]` — manifest, on/off scripts, CLI. Supersedes profiles. |
| [plugins-system.md](design/plugins-system.md) | 5.9.0 (#96): per-project Claude Code plugins via `plugins: [name@owner/repo, ...]` — additive to the hardcoded default, marker-guarded per plugin, mirrors the features sidecar pattern. |
| [project-config-split.md](design/project-config-split.md) | 5.10.0 (#97): why `features:`/`plugins:` moved to the tracked `project.yml` while `id`/`vm.*` stay in the gitignored `config.yml` — union resolution, lazy creation, the 7.0.0 removal. |
| [path-independence.md](design/path-independence.md) | Design (#123): a project's identity is its declared `name:`+`id:`, not its directory — what a rename breaks today, why the mount stays path-derived, and how adoption recreates a container instead of stranding it. |
| [profiles.md](design/profiles.md) | Legacy 2.x profile system (superseded by features; kept for backward-compat read). |
| [convenience-scripts.md](design/convenience-scripts.md) | The container-side `cb-*` command convention + `cb-help`. |
| [browser-testing.md](design/browser-testing.md) | `cb-browser` (headless/noVNC) and the opt-in CDP bridge to your real Chrome. |
| [n-tier-networking.md](design/n-tier-networking.md) | The standard for addressing/binding/CORS in multi-tier apps (service-name vs rotating VM IP). |
| [host-mcp-servers.md](design/host-mcp-servers.md) | Reaching an MCP server on the Mac host (IDE MCP servers) — the DNS-rebinding `Host`-header 403 and the L7 rewrite-proxy fix. |
| [agent-to-agent.md](design/agent-to-agent.md) | The standard for agent↔agent comms — why **A2A** (not MCP, not ACP), and the waker problem it doesn't solve. |
| [agent-teams.md](design/agent-teams.md) | Spec for teams of **named** agents — the `Sender:` / `Sender->Recipient:` message header, identity/roster, the watcher delivery predicate, and channel routing. |
| [agent-coordination-hooks.md](design/agent-coordination-hooks.md) | The interim two-layer hook pattern (SessionStart catch-up + persistent Monitor) that carries Bear↔Arfy coordination via GitHub-as-bus until A2A + waker land. Protocol-agnostic. |
| [agent-teams-delivery.md](design/agent-teams-delivery.md) | How a message actually reaches an agent: the detached fetcher, the per-agent JSONL inbox, the SessionStart drain (and its byte cap), socket delivery straight into the session (#107) and the `crossSessionInbound` setting it depends on, and the failure modes — what happens when the fetcher dies, the cursor is corrupt, or a session is armed but no longer receiving. |
| [disk-management.md](design/disk-management.md) | The standard for docker-disk under the per-project VM — prune discipline, `cb-df`, the ENOSPC/Write-tool escape. |
| [git-and-api-auth.md](design/git-and-api-auth.md) | The SSH-for-git / tokens-for-API-only split (#10) — provider-agnostic, no credential-helper hijack. |
| [env-var-rename.md](design/env-var-rename.md) | 3.x compat standard for CLAUDEBOX_* ↔ DRIDOCK_* env vars — the shared `env-rename.map` + symmetric aliaser on both sides (host wrapper + container entrypoint). Removed in 4.0. |
| [framework-guidance.md](design/framework-guidance.md) | How framework guidance reaches every claudebot — `~/.claude/CLAUDE.md` (user memory), rewritten each start. |
| [framework-consult.md](design/framework-consult.md) | Supervised claudebot ↔ framework-Claude threads that turn recurring problems into baked standards. |
| [backends.md](design/backends.md) | Developing/testing the harness off the Mac — the docker backend + the host-agent proxy, and the security model. |
| [developing-in-a-claudebox.md](design/developing-in-a-claudebox.md) | Runbook: the dev loop for editing/building/testing the harness *inside* a dridock container (dogfooding). |
| [framework-bug-reporting.md](design/framework-bug-reporting.md) | `cb-report-bug` — claudebot drafts a dridock bug report; a human approves it as a GitHub issue. |

## Historical

Records of completed work, kept for archaeology rather than guidance. They
describe how something was done, not how it currently behaves — check the live
docs above before trusting a detail here.

| Doc | What it is |
|---|---|
| [typescript-rewrite.md](design/typescript-rewrite.md) | The plan and phasing for replacing `wrapper.sh` with the TypeScript host binary, completed in 4.0.0. |
| [ts-argv-diff-p4b.md](design/ts-argv-diff-p4b.md) | The argv-parity audit used to verify that port — bash vs TS, flag by flag. |

## Decision records (ADR)

| ADR | Decision |
|---|---|
| [adr/0001-watcher-delivery-layer.md](adr/0001-watcher-delivery-layer.md) | Watcher delivery layer: ship polling now, **defer Claude Code Channels** until GA (preserves the #49 Channels analysis + the remaining tests to run before adoption). |

## See also

- [README](../README.md) — install, quick start, what's inside the image.
- [CLAUDE.md](../CLAUDE.md) — repo conventions (architecture, versioning, `cb-*`, profiles).
- [CHANGELOG.md](../CHANGELOG.md) — the fork's release history.
