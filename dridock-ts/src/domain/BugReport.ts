/**
 * Bug reports are public GitHub issues (#160). The host never posts: it builds a
 * link to the prefilled issue form, so it needs no token, and the human pressing
 * Submit is the approval. The container's `cb-report-bug` builds the same link in
 * bash; the query keys are the field ids in .github/ISSUE_TEMPLATE/bug_report.yml
 * (tests/test_report_bug.sh checks all three agree).
 */
export const BUG_REPO = "aberezin/docker-claudebox";
export const BUG_LAYERS = ["wrapper", "entrypoint", "image", "networking", "other"] as const;
/** GitHub answers 414 a little above 8k. */
export const BUG_URL_MAX = 7000;

/** e.g. "darwin-arm64". Also passed to containers as DRIDOCK_HOST_PLATFORM. */
export function hostPlatform(): string { return `${process.platform}-${process.arch}`; }

export interface BugFields {
  readonly title: string;
  readonly version: string;
  readonly host: string;
  readonly layer: string;
  readonly report: string;
}

/** `truncated` = the report didn't fit and was left out of the link. */
export function bugReportUrl(f: BugFields, repo: string = BUG_REPO): { url: string; truncated: boolean } {
  const query = (withReport: boolean): string =>
    Object.entries({ template: "bug_report.yml", title: f.title, version: f.version, host: f.host, layer: f.layer, ...(withReport ? { report: f.report } : {}) })
      .map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join("&");
  const full = query(true);
  const truncated = full.length > BUG_URL_MAX;
  return { url: `https://github.com/${repo}/issues/new?${truncated ? query(false) : full}`, truncated };
}
