import type { Command } from "../Command.ts";
import type { Context } from "../Context.ts";
import { DridockError } from "../../domain/errors.ts";
import { BUG_REPO } from "../../domain/BugReport.ts";
import { stateHome } from "../../domain/paths.ts";

/**
 * RETIRED as a channel (#160): new reports are GitHub issues, and nothing writes
 * here since 6.2. Kept through 6.x so reports filed before that can still be
 * read; removed at 7.0 (docs/roadmap.md).
 *
 * `dridock framework-bugs [list|clear]` — review + prune cross-project
 * framework bug reports. Ports wrapper.sh's framework-bugs case + related
 * helpers. Reports are markdown files written by cb-report-bug from inside
 * the container; they land in `<xdg>/framework-bugs/`.
 */
export class FrameworkBugsCommand implements Command {
  readonly verb = "framework-bugs" as const;
  readonly usage = `dridock framework-bugs <subverb>

Harness-dev mode: bug reports filed locally before 6.2. New ones are GitHub issues
(https://github.com/${BUG_REPO}/issues); this verb goes away in 7.0.

  list    show the pending reports (the default with no subverb)
  clear   discard them all

\`dridock framework-bugs <subverb> --help\` for one subverb.`;

  // #101: advertised `show` and `resolve`, neither of which has ever been
  // accepted, and omitted `clear`, which has. The verb's own `--help` branch
  // printed the correct `[list|clear]` nine lines below the wrong usage
  // string — two copies in one file, disagreeing.
  readonly subverbs = [
    {
      name: "list",
      synopsis: `dridock framework-bugs list

Show pending cross-project framework bug reports. This is the default when
no subverb is given.`,
    },
    {
      name: "clear",
      synopsis: `dridock framework-bugs clear

Discard every pending framework bug report. Not undoable — the reports are
the only record.`,
    },
  ] as const;

  async run(args: readonly string[], ctx: Context): Promise<number> {
    const sub = args[0] ?? "list";
    if (sub === "list") return await this.list(ctx);
    if (sub === "clear") return await this.clear(ctx);
    if (sub === "-h" || sub === "--help") {
      ctx.stdout.write(`usage: ${ctx.binName} framework-bugs [list|clear]\n`);
      return 0;
    }
    throw new DridockError(`framework-bugs: unknown sub-verb '${sub}' (allowed: list, clear)`);
  }

  private async list(ctx: Context): Promise<number> {
    ctx.stdout.write(`Bug reports are GitHub issues since 6.2: https://github.com/${BUG_REPO}/issues\n`);
    ctx.stdout.write(`This lists local reports from before that.\n`);
    const home = await stateHome(ctx.fs, ctx.env.raw(), ctx.home, "framework-bugs");
    if (!(await ctx.fs.isDirectory(home))) {
      ctx.stdout.write(`no framework bug reports (${home} doesn't exist)\n`);
      return 0;
    }
    const entries = await ctx.fs.listDir(home);
    const mds = entries.filter((n) => n.endsWith(".md")).sort();
    if (mds.length === 0) {
      ctx.stdout.write(`no framework bug reports in ${home}\n`);
      return 0;
    }
    ctx.stdout.write(`framework bugs (${mds.length}) in ${home}:\n`);
    for (const name of mds) {
      // First line of each report is `# Title` — surface it for quick scan.
      const text = await ctx.fs.readTextOrUndefined(`${home}/${name}`);
      const title = text?.split("\n").find((l) => l.startsWith("# "))?.replace(/^#\s*/, "") ?? "(no title)";
      ctx.stdout.write(`  ${name}   ${title}\n`);
    }
    ctx.stdout.write(`\nread with: cat ${home}/<name>.md   clear: ${ctx.binName} framework-bugs clear\n`);
    return 0;
  }

  private async clear(ctx: Context): Promise<number> {
    const home = await stateHome(ctx.fs, ctx.env.raw(), ctx.home, "framework-bugs");
    if (!(await ctx.fs.isDirectory(home))) return 0;
    const entries = await ctx.fs.listDir(home);
    let n = 0;
    for (const name of entries) {
      if (name.endsWith(".md")) {
        await ctx.fs.removeFile(`${home}/${name}`);
        n++;
      }
    }
    ctx.stdout.write(`cleared ${n} framework bug report(s) in ${home}\n`);
    return 0;
  }
}
