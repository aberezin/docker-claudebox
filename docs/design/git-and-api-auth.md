# Git-vs-API auth (SSH for git, per-provider tokens for API)

**Status:** design (2026-07-19, 3.0-bundle). Shipped by issue [#10](https://github.com/aberezin/docker-claudebox/issues/10).

## Summary

Two roles, two mechanisms, kept apart:

1. **Git operations** (clone / fetch / pull / push): **SSH only**, via the container's
   `~/.ssh/claudebox/id_ed25519` key. One keypair, added to each git host you use.
   Works uniformly across GitHub, GitLab, Bitbucket, Gitea, self-hosted, air-gapped —
   any provider that speaks SSH-git. The harness installs **one** git credential helper:
   for `https://github.com` only, only while `GH_TOKEN` is set, in the full image (#158,
   below). Every other host's git-over-HTTPS falls through to SSH.
2. **API operations** (`gh issue`, `glab mr`, `gh api`, any provider REST/GraphQL):
   **per-provider tokens** in `.dridock/secrets.env`
   (`GH_TOKEN`, `GITLAB_TOKEN`, `BITBUCKET_TOKEN`, `GITEA_TOKEN`, …). Each provider CLI
   picks up its own env var; the harness stays provider-agnostic.

## Why the split

The 2.x behavior — a single `GH_TOKEN` in `.claudebox/secrets.env` + the entrypoint
running `gh auth setup-git` on every start so `git push https://…` "just works" — has
four failure modes:

- **Snapshot staleness.** `secrets.env` is read on `docker run`/`docker start`;
  mid-session rotation on the Mac never reaches a running container. The user
  regenerates a token, updates the file, keeps hitting stale-auth errors.
- **Credential-helper hijack.** `gh auth setup-git` installs `git-credential-gh`,
  which reads `gh`'s stored auth (`~/.config/gh/hosts.yml`) — not the env `GH_TOKEN`
  the wrapper injected. When those diverge (host `gh` logged in as user-A, container
  env `GH_TOKEN` is user-B), `git push` uses A while `gh api` uses B — silently. Full
  debugging session on 2026-07-17, commit `1d6e79e`.
- **Multiple competing paths, different refresh semantics.** Env `GH_TOKEN`, `gh`'s
  stored token, the credential helper, embedded `user:token@host/...` URL creds all
  work at different points; a rotation touches some but not others.
- **GitHub-only.** `gh` is a GitHub CLI. `glab` (GitLab), Bitbucket (no first-party
  CLI), self-hosted forges each need their own tool. Baking `gh auth setup-git` into
  the boot path locks the harness to one provider.

Splitting removes the credential helper from the picture entirely, and each provider
gets one obvious place for its API token.

## What the wrapper does

`dridock bootstrap --seed-secret KEY=CMD` (repeatable) runs `CMD` on the host, writes
its stdout into `.dridock/secrets.env` as `KEY=<value>`:

```bash
dridock bootstrap --name my-proj --seed-secret GH_TOKEN='gh auth token' \
                  --seed-secret GITLAB_TOKEN='glab auth token' \
                  "build project-A"
```

The value never touches the command line — only the *command that fetches it* does.
`--gh-token` is kept as a deprecated alias for `--seed-secret GH_TOKEN='gh auth token'`
through the 3.x line; removed in 4.0.

`.dridock/secrets.env` is gitignored, chmod 600, `KEY=VALUE` per line — the same file
`--secrets-file F` merges into. The wrapper still injects it on every invocation and
persists it to a per-container sidecar that the entrypoint re-reads on each start
(so secrets survive `docker start` — which can't take new `-e`).

## What the entrypoint does (and no longer does)

- **Exports each `KEY=VALUE` from the secrets sidecar into the environment.** Provider
  CLIs (`gh`, `glab`, `hub`) pick up their own env var automatically.
- **Does NOT run `gh auth setup-git`.** This was the credential-helper hijack root
  cause: an unscoped helper that served whatever token `gh` had stored.
- **Sets exactly one helper, `credential.https://github.com.helper = !gh auth git-credential`,
  and only while it's safe (#158).** The baked guidance always told claudebots that with
  `GH_TOKEN` set, `git push https://…` was authenticated, and with no helper it wasn't
  ("could not read Username"). The hijack was `gh`'s helper serving the token stored in
  `~/.config/gh/hosts.yml` while `gh api` used the env one. Measured on gh 2.45.0 (the
  image's), with a decoy token stored in `hosts.yml`: with `GH_TOKEN` set, the helper
  returns the **env** token; with it unset, it returns the stored decoy. So the
  entrypoint, as root, on every start:
  - **with `GH_TOKEN` set and `gh` present (the full image):** writes the github.com-scoped
    helper to `/etc/gitconfig`;
  - **otherwise:** actively removes it, since `/etc/gitconfig` survives `docker start` and a
    left-over helper would serve the stored token after `GH_TOKEN` is pulled. With
    `GH_TOKEN` set but no `gh` (the minimal image), it says https to github.com isn't
    authenticated there.

  One `dridock: git:` line per start says which. The token never reaches disk or argv:
  `gh` reads it from the env when git asks. Other hosts are untouched, so the
  SSH-for-git rule stands.
- **Sets `safe.directory = *` in `/etc/gitconfig` (#153).** On virtiofs the workspace's
  *presented* owner changes during a session: 501, 0 and 1000 on one root (#143). `claude`
  runs as 1000 (#147), so git refused with "detected dubious ownership" in each window where
  the root read another uid. The ownership check guards against another *user* owning a
  repo you enter, and the container is single-user and is the isolation boundary, so
  trusting every path is safe here. In git's words, `*` "completely opt[s] out of this
  security check": it isn't scoped trust. What that gives up: the check stops git from
  reading config or running hooks from a repo another user owns. With `*`, git does both
  for any repo reachable in the container, `DRIDOCK_MOUNT_*` paths included. That is the
  same trust the harness already gives the workspace it runs code from.
  - **It's `*`, not `$ws` plus `$ws/*`:** the image's git (2.43, ubuntu 24.04) matches only
    an exact path or a bare `*`. The trailing `/*` form came in a later git. On 2.43 the
    scoped pair still refuses every nested repo.
  - **Writes:** check-then-add, so a start adds nothing when the entry is there, and other
    entries are kept. One `dridock: git:` line says when it was added.
  - **When:** as root, before `init.d` and before every mode starts, so an init script
    that runs git is covered too.
  - **What it doesn't do:** it doesn't make the presented owner stable. Anything else that
    reads ownership is unaffected.
  - **The git version:** the trailing `/*` form arrived in git **2.46**. If the base image
    reaches it, the scoped form becomes possible, but `*` would still be needed for later
    clones and `DRIDOCK_MOUNT_*` paths.
  - **To get the check back** in a project: removing the entry isn't enough if any scope
    sets `*`. Start the list with an empty `directory =`, then name the safe repos, as
    git's docs describe.
  - **Two keys, two idioms:** these are the harness's only `/etc/gitconfig` writes.
    The credential helper is single-valued (`--replace-all`), and `safe.directory` is
    multi-valued (check, then `--add`).
- **Pre-seeds `~/.ssh/known_hosts`** with `github.com`, `gitlab.com`, `bitbucket.org`,
  `codeberg.org` via `ssh-keyscan` on the first container start (versioned stamp
  `~/.ssh/.dridock-known-hosts-seeded-v1`). Best-effort — a network failure at boot
  is silent, and the next fallback (below) will still cover the connection.
- **Appends `Host *` / `StrictHostKeyChecking accept-new`** to `~/.ssh/config` as a
  fallback for self-hosted / less common providers: first connect is trusted and
  recorded in `known_hosts`; any subsequent key change fails loudly (MITM detection
  preserved). Placed *after* any existing config so specific `Host <name>` blocks
  the user configured take precedence.

Both writes land in the bind-mounted `~/.ssh/` (mapped from the host's
`~/.ssh/claudebox/`) so they persist across container restarts and rebuilds. To
opt out of accept-new: hand-edit `~/.ssh/config` to remove the block and restart the
container.

## The SSH key

`install.sh` generates `~/.ssh/claudebox/id_ed25519` on the host (path kept from 2.x
for one deprecation cycle) and the wrapper bind-mounts it into the container at the
same path. The installer prints the public-key path and instructs the user to add it
to each git host — that's the one-time setup for git ops. SSH agent forwarding is not
used (the key lives in the container).

## Adding an API token later

Two supported paths (both file-based — never on the command line):

```bash
# from any dir inside the project workspace, seed a single provider:
dridock bootstrap --name my-proj --seed-secret GH_TOKEN='gh auth token'
# (--seed-secret runs 'gh auth token' on the HOST, stores the output in secrets.env)

# or merge a whole file:
dridock bootstrap --name my-proj --secrets-file ./api-tokens.env
```

`.dridock/secrets.env` can also be edited by hand — the wrapper picks it up on the
next invocation.

## Rotating a token

Same recipe as adding one — `--seed-secret` overwrites an existing key of the same
name. Mid-session containers see the new value on the next `dridock` invocation (the
wrapper re-writes the sidecar every run and the entrypoint re-reads it on every
start, so a running container picks up rotations without a rebuild).

## Migration from 2.x

- Existing `.claudebox/secrets.env` files were read by the 3.0 wrapper (backward-compat
  via `cb_project_dot`), and dridock 5.x's `dridock migrate` moved them to
  `.dridock/secrets.env`. The verb was removed in 6.0.0 (#135).
- Existing `GH_TOKEN` entries keep working — the token is still injected into env; only
  the `gh auth setup-git` boot step goes away.
- `git push https://github.com/…` with `GH_TOKEN` set works again from 6.1.2 in the full
  image, through the scoped helper above (#158). In the minimal image, or for any other
  host, use SSH (`git remote set-url origin git@github.com:owner/repo.git`).

## Secret handling: never on a command line

**Rule: a credential value may appear in a file or an environment variable. It may never
appear in any process's argv** — not the container's, not the docker CLI's on the Mac.

This is not a style preference. Measured on a running container:

| location | mode | who can read it |
|---|---|---|
| `/proc/1/cmdline` (argv) | `444` | **any uid in the container**, plus every `ps` that ever gets pasted somewhere |
| `/proc/1/environ` (env) | `400` | the owning uid only — and not even root without `CAP_SYS_PTRACE` |

Argv is the leaky one, and it leaks *sideways*: into logs, `docker logs`, bug reports and
chat transcripts, long after the process is gone. A real `GH_TOKEN` escaped exactly this
way during #17 and had to be rotated.

How the harness satisfies the rule:

- **Host → container**: the wrapper writes 0600 per-role sidecars (`.<container>-auth`,
  `-secrets`, `-hostagent`, …) under the project data dir. It does **not** pass them with
  `docker run -e KEY=<value>`, which would put the value in the docker CLI's own argv —
  visible in `ps aux` to every local Mac user for the entire life of an interactive
  session — and pin it into `Config.Env` for anyone with the docker socket.
- **Inside the container**: `entrypoint.sh` `_load_env_sidecar()` re-reads those sidecars
  on **every** start (this is also what makes them survive `docker start`, which cannot
  take new env) and performs real `export`s in its own shell. It must stay **above** the
  mode dispatch, because the API/telegram/cron daemons `exec` before the interactive
  command string is built and would otherwise never see the values.
- **Never** build `export KEY=<value>` into a string that later runs as `bash -c` — that
  is precisely how values land in PID 1's argv.
- The one path that legitimately still needs env on the command line is the
  entrypoint-*bypassing* passthrough (`dridock auth`/`mcp` run `--entrypoint claude`, so
  no entrypoint, so no sidecar read). It uses a 0600 temp **`--env-file`**: a path in
  argv, never a value.
- Values are exported with `export "$name=$value"` — no `printf %q`, no `eval` — so a
  secret containing shell metacharacters is treated as data.

Tests in `tests/test_cbvm.sh` guard both halves; if you add a new credential, route it
through a sidecar and it inherits all of this for free.

## Claude Code auth (distinct from git/API auth above)

This doc's original scope was **git-vs-third-party-API auth** (GitHub, GitLab, etc.).
Claude Code's OWN auth is a separate story with its own two-tier split — kept here
because it's the same shape (two mechanisms, different scopes) and users ask about it
in the same breath.

Claude Code accepts three auth kinds, with different capabilities:

| Set up with | Env var forwarded | Scope | Use when |
|---|---|---|---|
| `ANTHROPIC_API_KEY` | `ANTHROPIC_API_KEY` | API billing, model requests only | You pay per-token; no subscription features. |
| `dridock setup-token` | `CLAUDE_CODE_OAUTH_TOKEN` | Subscription, model requests only | You have a Claude subscription; long-lived token; simple flow. |
| `claude auth login` (inside the container) | Stored in `~/.claude/.credentials.json`, mode `0600` (bind-mounted, persists) | Subscription, **full-scope** (Remote Control, mobile push, etc.) | You want claude.ai features that need a full OAuth login — the biggest one being **`--remote-control`** and mobile push notifications. |

### Remote Control prerequisite: the baked CLI version (#17)

**Check this before you debug credentials.** Remote Control did not exist in Claude
Code before ~`2.1.206`, and **claude silently ignores unknown flags** — it exits 0
with no warning. So passing `--remote-control` to an older CLI starts a perfectly
healthy session in which RC is simply never active, with no error anywhere. That
looks identical to an auth failure, which is what made #17 hard to see: the account
was a Max plan with a valid full-scope login the whole time.

The CLI version is **baked into the image** (`Dockerfile` `ARG CLAUDE_VERSION`) and
the container cannot self-update out of it — `DISABLE_AUTOUPDATER=1` plus the
entrypoint's `.autoUpdates = false` patch are both deliberate. An image built long
ago keeps its old claude forever.

```bash
dridock checkversion     # reports "claude CLI (in image): X.Y.Z" and warns below the floor
```

If it's below the floor, bump `ARG CLAUDE_VERSION` in the `Dockerfile` and
`make build`. `dridock start` also probes the image's `claude --version` HOST-SIDE
(in `wrapper.sh`) whenever `--remote-control` or `--rc` is on the command line, and
prints this explanation when the CLI is too old — so a stale image announces itself
instead of failing silently. The probe deliberately lives host-side, NOT in the
entrypoint: running `claude --help` from PID 1 in the container deadlocks on the
tty (SIGTTOU/SIGTTIN → process stops → `timeout` can't reap it), so the entrypoint
carries a comment forbidding reintroduction.

To verify by hand what kind of credential you actually have (this is ground truth,
not `.claude.json`):

```bash
# on the Mac — ~/.claude is bind-mounted, no container needed
python3 -c 'import json;d=json.load(open("PATH/TO/claude/.credentials.json"));
print(d["claudeAiOauth"]["subscriptionType"], d["claudeAiOauth"]["scopes"])'
# full-scope login includes: user:sessions:claude_code   <- the Remote Control scope
```

`dridock info` prints the per-project data dir that `PATH/TO` refers to.

### The env-var precedence gotcha (#16)

**Order of operations for Remote Control debugging:** first rule out the image floor
(#17 above) — a stale image is silent and far more common; the auth-precedence issue
below only bites projects that have BOTH a `dridock setup-token`-produced token AND
a `claude auth login` full-scope login stored. Alan's actual case in #17 turned out
to be the image, not the env var; the fix below is real, but not the first thing to
suspect.

**When both `CLAUDE_CODE_OAUTH_TOKEN` (from setup-token) and a stored full-scope
login exist, the env var wins.** Anthropic's model-request-only token gets picked
up and Remote Control quietly refuses to activate ("RC inactive" — no loud error,
session runs fine without RC). Fix: opt out of the env forwarding for that project.

Recipe:

```bash
# 0. Confirm the image's claude is new enough to HAVE the flag (see above).
dridock checkversion

# 1. One time per project: full-scope OAuth. Run INSIDE the container.
dridock            # boot a session
claude auth login  # browser flow — opens on your Mac, complete + Ctrl+C back
                   # (credentials land in ~/.claude/.credentials.json, bind-mounted,
                   #  so they persist across container recreate)
                   # If the browser shows a CODE instead of redirecting, paste it at
                   # the "Paste code here if prompted" prompt — expected in containers,
                   # where the browser can't reach claude's local callback server.
exit               # leave the session

# 2. From then on, launch with the env-var forwarding OFF so the stored login wins:
DRIDOCK_NO_OAUTH_TOKEN=1 dridock start --remote-control
```

The entrypoint's warning tells you **which** of these two situations you are in:
it checks whether `~/.claude/.credentials.json` exists (a file test only — never a
`claude` invocation, which deadlocks from PID 1) and says either "no stored login
found, run `claude auth login` first" or "you ALREADY have a stored login, it is
only the env var shadowing it — one step, no re-login". Before that, it sent
everyone through the browser OAuth flow, including people who had completed it.


`DRIDOCK_NO_OAUTH_TOKEN=1` mirrors the existing `DRIDOCK_NO_API_KEY=1` (which does
the same thing for `ANTHROPIC_API_KEY`). Set it once in `~/.zshrc` if you want RC
by default across sessions.

The entrypoint prints a hint on any interactive start where `--remote-control` is
present AND `CLAUDE_CODE_OAUTH_TOKEN` is set — so if you set up RC without setting
`DRIDOCK_NO_OAUTH_TOKEN=1`, the container tells you what to fix, not you having to
find the "RC inactive" needle in claude's UI.

Reference: [Anthropic's Remote Control docs](https://code.claude.com/docs/en/remote-control)
(look for "Remote Control requires a full-scope login token"). Full ADR + design
notes on the dridock side: [Issue #16](https://github.com/aberezin/docker-claudebox/issues/16).

## See also

- Issue [#10](https://github.com/aberezin/docker-claudebox/issues/10) — the git-vs-API split (top of this doc).
- Issue [#16](https://github.com/aberezin/docker-claudebox/issues/16) — the Claude-Code Remote Control auth section above.
- Issue [#17](https://github.com/aberezin/docker-claudebox/issues/17) — the baked-CLI-version prerequisite; why RC stayed inactive on a valid full-scope login, and the argv secret leak it exposed (see [Secret handling](#secret-handling-never-on-a-command-line)).
- [bootstrap.md](bootstrap.md) — the `dridock bootstrap` verb and its secrets flags.
- [../environment-variables.md](../environment-variables.md) — the `.dridock/secrets.env` reference and `DRIDOCK_NO_*_TOKEN`/`_KEY` envs.
- [3.0-migration.md](3.0-migration.md) — where this split lands in the 3.0 bundle.
