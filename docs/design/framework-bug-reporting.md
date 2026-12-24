# Framework bug reporting

Bugs in dridock itself are **public GitHub issues** on
[aberezin/docker-claudebox](https://github.com/aberezin/docker-claudebox/issues), as in any
open-source project (6.2.0, #160). A claudebot drafts the report; a human approves it before
anything is posted.

## The problem

A claudebot building a project may find a bug in the **framework**: the wrapper, the
entrypoint, the image, or the networking. It can't fix that from inside a project, and a
mention in its final message is lost when the session ends.

Friction it can **work around** is easier still to lose. One claudebot hit `EROFS` writing
screenshots to `cb-browser`'s read-only `/work`, rewrote its test without screenshots, and
said nothing. So the baked guidance asks for a report **even when a workaround was found**.

## How it works

```mermaid
flowchart LR
    A["cb-report-bug #quot;title#quot;"] --> B["local draft"]
    B --> C["the human reads the draft<br/>and the posting account"]
    C -->|yes| D["cb-report-bug file<br/>--approve CODE"]
    C -->|"does it themselves"| E["prefilled browser link"]
    C -->|no| F["draft stays local"]
    D --> G["GitHub issue"]
    E --> G
```

1. **Draft.** `cb-report-bug "<title>" --layer … <<'EOF'` writes a Markdown file to
   `~/.claude/framework-bug-drafts/` (it survives a container recreate) and shows it. It fills
   in the dridock version, image variant, claude CLI version and host. It posts nothing.
2. **Strip.** The claudebot removes project names, paths, code and hostnames, from the title
   too. The command points out the ones it can recognise: the workspace path and name, project
   id, git email, VM IP. It can't recognise a client's name or a piece of their code.
3. **Approve.** The human sees the draft, the repository, and the account it would post from.
   That account owns the project's `GH_TOKEN`, which may not be who they want posting.
4. **File.** `cb-report-bug file <draft> --approve <code>` posts it. Or the human opens the
   printed link and submits the prefilled form as themselves, which needs no token. That is
   the only way in the minimal image, which has no `gh`.

The `report-dridock-bug` skill, seeded into every container, walks a claudebot through this.
On the host, `dridock report-bug "<title>"` prints the same kind of link and never posts.

## What is enforced, and what isn't

| Rule | How |
|---|---|
| What's posted is what was shown | The code is a hash of the draft, the account and the repository. Change any of them and it's refused. |
| Nothing is posted unattended | `file` needs Claude Code's own markers for an attended session (`CLAUDE_CODE_SESSION_ATTENDED=1` and `CLAUDE_CODE_ENTRYPOINT=cli`; `claude -p` sets `0` and `sdk-cli`, measured on 2.1.358). If either is missing it refuses. Cron, the API and Telegram all run `claude -p`. |
| No credentials | A draft holding a known token format, or the value of a secret in the environment or `.dridock/secrets.env`, gets no code. The finding names the variable, not the value. |
| Nothing on argv | Title and body reach `gh` as JSON through `--input`. |
| **A human really said yes** | **Not enforced.** An attended claudebot could run `file` without asking. The guidance and the skill forbid it. |
| **Everything private is gone** | **Not enforced.** The human's read is the check. |

If Claude Code renames those markers, filing stops working rather than becoming unattended.
The browser link still works.

## Receiving reports

- The maintainer team's `dridock team watch` surfaces every issue. A stranger's arrives marked
  `EXTERNAL @login`, its text to be read as data
  ([agent-teams.md](agent-teams.md), #162).
- A report filed from one of the team's own logins arrives **trusted**, so a team header on its
  first line would be believed. `cb-report-bug` therefore always puts the environment block
  first: its `- **dridock:**` bullet can't be read as a header.
- The form is `.github/ISSUE_TEMPLATE/bug_report.yml`. Its field ids are the link's query keys,
  in both `cb-report-bug` and `dridock-ts/src/domain/BugReport.ts`; `tests/test_report_bug.sh`
  checks that all three agree.
- `DRIDOCK_BUG_REPO` points `cb-report-bug` at another repository, for a fork.

## The old drop folder

Until 6.2 reports were files in `~/.config/dridock/framework-bugs/`, mounted into every
container. Nobody watched it, and the reporter never heard back. In 6.2 the mount,
`DRIDOCK_FRAMEWORK_BUGS_DIR` and the startup note are gone.

- `dridock framework-bugs list` still reads old reports, until 7.0
  ([roadmap](../roadmap.md)).
- A pre-6.2 image under a 6.2 host has no mount, so its `cb-report-bug` falls back to
  `.dridock/FRAMEWORK-BUGS.md` in the workspace. A 6.2 container that finds that file tells its
  claudebot at startup, so those reports aren't lost.

## See also

- [convenience-scripts.md](convenience-scripts.md) — `cb-report-bug` and the `cb-*` convention.
- [framework-consult.md](framework-consult.md) — for "what's the right pattern?" questions.
- [disk-management.md](disk-management.md) — reporting when Bash is dead with ENOSPC.
- [browser-testing.md](browser-testing.md) — a common source of reportable tool friction.
