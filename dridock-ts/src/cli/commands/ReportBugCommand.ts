import type { Command } from "../Command.ts";
import type { Context } from "../Context.ts";
import { DridockError } from "../../domain/errors.ts";
import { BUG_LAYERS, BUG_REPO, bugReportUrl, hostPlatform } from "../../domain/BugReport.ts";
import { DRIDOCK_TS_VERSION } from "../../domain/dridockVersion.ts";

/**
 * `dridock report-bug "<title>"` — report a bug in dridock from the host.
 *
 * Prints a link to the prefilled public issue form (#160) and posts nothing:
 * whoever opens the link reviews and submits it as themselves. Until 6.2 this
 * wrote a file into a shared drop dir. Body arrives on stdin:
 *
 *   dridock report-bug "title" --layer wrapper << 'EOF'
 *   ## What I was doing
 *   EOF
 */
export class ReportBugCommand implements Command {
  readonly verb = "report-bug" as const;
  readonly usage = `dridock report-bug "<title>" [--layer <layer>] < body

Report a bug in dridock itself. Prints a link to a prefilled PUBLIC GitHub issue;
nothing is posted until you submit it in the browser.`;

  constructor(private readonly readStdin: () => Promise<string> = defaultReadStdin) {}

  async run(args: readonly string[], ctx: Context): Promise<number> {
    let title = "";
    let layer = "other";
    for (let i = 0; i < args.length; i++) {
      const a = args[i]!;
      if (a === "--layer") {
        layer = args[++i] ?? "";
      } else if (a === "-h" || a === "--help") {
        ctx.stdout.write(`usage: ${ctx.binName} report-bug "<title>" [--layer ${BUG_LAYERS.join("|")}] < body-on-stdin\n`);
        return 0;
      } else if (title === "") {
        title = a;
      } else {
        throw new DridockError(`report-bug: extra positional after title: '${a}'`);
      }
    }
    if (title === "") {
      ctx.stderr.write(`usage: ${ctx.binName} report-bug "<title>" [--layer <layer>] < body-on-stdin\n`);
      return 1;
    }
    if (!(BUG_LAYERS as readonly string[]).includes(layer)) {
      throw new DridockError(`report-bug: unknown layer '${layer}' (allowed: ${BUG_LAYERS.join(", ")})`);
    }
    const report = await this.readStdin();
    const { url, truncated } = bugReportUrl({ title, version: DRIDOCK_TS_VERSION, host: hostPlatform(), layer, report });
    ctx.stdout.write(`Nothing is posted yet. This opens a PUBLIC issue on ${BUG_REPO}: remove project names,\n`);
    ctx.stdout.write(`paths, code and credentials, then submit it.\n\n  ${url}\n`);
    if (truncated) {
      ctx.stdout.write(`\nThe report is too long for a link. Paste this into its Report field:\n\n${report}\n`);
    }
    return 0;
  }
}

async function defaultReadStdin(): Promise<string> {
  // A terminal has no body to offer, and reading it would look like a hang.
  if (process.stdin.isTTY) return "";
  try {
    return await new Response(Bun.stdin.stream()).text();
  } catch { return ""; }
}
