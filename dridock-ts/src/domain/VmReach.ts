/**
 * What to say when the Mac can't reach a project VM (#172). Two different
 * problems used to share one message, "no reachable IP yet, try again":
 * colima has no address yet (waiting helps), and colima has one that this
 * terminal can't reach (waiting never helps).
 *
 * On macOS the usual cause of the second is the Local Network permission, which
 * is per app. Apple's TN3179 exempts Terminal and SSH sessions; third-party
 * terminals such as iTerm2 need it, and a macOS upgrade can leave it off.
 * iTerm2 runs its shells under a separate server that outlives the app, so a
 * quit alone leaves them as they were; ending the session works (#175).
 */
export function vmUnreachableLines(profile: string, address: string, platform: string = process.platform): readonly string[] {
  if (address === "") {
    return [`VM ${profile} has no reachable IP yet (try again in a moment).`];
  }
  const lines = [`VM ${profile} has the address ${address}, but this terminal can't reach it.`];
  if (platform === "darwin") {
    lines.push(
      "   Most likely macOS is blocking this terminal app: System Settings > Privacy & Security >",
      "   Local Network, switch the app on. Then close its open windows, quit it and reopen it: in iTerm2,",
      "   shells in windows left open survive a quit and stay blocked. (Apple's Terminal is always allowed.)",
    );
  }
  return lines;
}

/** The address in a saved `vmip` sidecar, or "" if there's none. */
export function savedVmIp(sidecar: string | undefined): string {
  return /^DRIDOCK_VM_IP=(.*)$/m.exec(sidecar ?? "")?.[1]?.trim() ?? "";
}
