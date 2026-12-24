# Roadmap — planned removals and breaking changes

Dridock's forward commitments. This file exists because a deprecation promise
written in prose **does not hold on its own**: `entrypoint.sh` told every
claudebot that legacy `CLAUDEBOX_*` names would "go away in 4.0", we shipped
4.0 through 4.4.0 with the aliaser still live, and nothing noticed until a
namespace sweep found it ([#82](https://github.com/aberezin/docker-claudebox/issues/82)).

So every commitment here carries an **enforcing test**. The test fails the build
when the release that was supposed to do the removal arrives and the removal has
not happened. A deadline nobody can miss beats a deadline everybody means to keep.

## Committed removals

| Release | What goes away | Enforced by |
|---|---|---|
| **5.0.0** ✅ done | Legacy `CLAUDEBOX_*` / `CLAUDE_*` env tiers, the container env aliaser, and silent `.claudebox/` directory fallbacks. | `tests/test_deprecation_deadlines.sh` |
| **6.0.0** | ✅ **done (#135, on `release-6.0.0`)** — The `.claudebox/` → `.dridock/` migration path: the `dridock migrate` verb, `autoMigrateIfNeeded`, and the migrators under `dridock-ts/src/services/migrators/` (four, not the five this row once said). A `.claudebox/` project is now refused with the manual steps. **Also:** ✅ **done (#136, on `release-6.0.0`)** — `team:` is **required** in `.dridock/agents.yml` (optional through 5.x, where only `dridock team dir` errored without it); a roster without it no longer loads. | `tests/test_deprecation_deadlines.sh` |
| **7.0.0** | Adoption of pre-6.0 containers: `legacyContainerName` (the `claude-_<path>` form) and the `claude-_` branch of `AdoptionService`. 6.0 names containers `claude-<name>-<id>` and adopts the old ones on their next stopped start (#123); a project not started once in all of 6.x keeps an orphan container in its VM, which `dridock vm gc` / `destroy` still clears. | `tests/test_deprecation_deadlines.sh` |
| **7.0.0** | Reading `features:` / `plugins:` from `.dridock/config.yml`. They moved to the tracked `.dridock/project.yml` in 5.10.0 (#97); until 7.0 the old location is unioned in and nudged about. | `tests/test_deprecation_deadlines.sh` |
| **7.0.0** | Bare `DEBUG` as the debug switch. It became `DRIDOCK_DEBUG` in 6.1 (#130); through 6.x a `DEBUG` set to a boolean word is still honoured with a nudge (host, entrypoint, cron.py, api_server.py), and the host also forwards `DEBUG=true` so a pre-6.1 image still sees it. At 7.0 every legacy read and that extra forward go. | `tests/test_deprecation_deadlines.sh` |
| **6.2.0** ✅ done | The framework-bugs drop folder as a channel (#160): its mount, `DRIDOCK_FRAMEWORK_BUGS_DIR` and the startup note. Bug reports are GitHub issues. | `tests/test_deprecation_deadlines.sh` |
| **7.0.0** | The `dridock framework-bugs` verb, kept through 6.x only to read reports filed before 6.2 (#160). | `tests/test_deprecation_deadlines.sh` |

### Why 7.0 and not 6.0 for the config.yml project keys

`features:` lived in `config.yml` since 3.x and `plugins:` since 5.9.0, in
projects that had no reason to expect either to move. Dropping the old location
would silently stop installing a project's tooling — the entries would parse as
unknown keys and vanish — which is precisely the failure the split exists to
prevent.

6.0 is already carrying the `.claudebox/` removal. Stacking a second silent-drop
risk into the same release is how a migration gets blamed for a defect it did not
cause, so the two are kept one major apart.

### Why 6.0 and not 5.0 for the migrators

5.0 stops *silently* honouring legacy paths — a `.claudebox/`-only project now
gets a loud error naming `dridock migrate` instead of quietly working. The
migrators are what that error points at, so removing them in the same release
would delete the bridge and the destination together, stranding anyone who had
not migrated yet.

One major version of overlap gives every project a release in which the old
layout is clearly broken **and** the fix is one documented command. At 6.0 the
assumption is that anything still on `.claudebox/` is abandoned.

## How the enforcement works

`tests/test_deprecation_deadlines.sh` reads `VERSION`, and for each commitment
whose deadline major has been reached, asserts the thing is actually gone. While
the deadline is in the future it asserts the opposite — that the code being
promised for removal still exists — so a commitment cannot rot into a stale
entry describing something already deleted.

Adding a commitment means adding a row above **and** a check in that test. A row
without a check is the failure mode this whole file exists to prevent.

## See also

- [versioning.md](versioning.md) — semver rules and the release process.
- [design/env-var-rename.md](design/env-var-rename.md) — the 3.0 rename these removals conclude.
- [../CHANGELOG.md](../CHANGELOG.md) — what actually shipped.
