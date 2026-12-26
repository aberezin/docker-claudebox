import { describe, expect, test } from "bun:test";
import { savedVmIp, vmUnreachableLines } from "./VmReach.ts";

describe("vmUnreachableLines (#172)", () => {
  test("no address yet: waiting helps, and nothing blames a permission", () => {
    const t = vmUnreachableLines("cb-abc", "", "darwin").join("\n");
    expect(t).toContain("no reachable IP yet");
    expect(t).not.toContain("Local Network");
  });
  test("an address this Mac can't reach: names it and the macOS setting, never 'try again'", () => {
    const t = vmUnreachableLines("cb-abc", "192.168.64.17", "darwin").join("\n");
    expect(t).toContain("192.168.64.17");
    expect(t).toContain("Local Network");
    expect(t).not.toContain("try again");
    // Quitting iTerm2 isn't enough: its shells outlive the app (#175).
    expect(t).toMatch(/close its open windows, quit it and reopen it: in iTerm2/);
  });
  test("off macOS the setting doesn't exist, so it isn't mentioned", () => {
    const t = vmUnreachableLines("cb-abc", "192.168.64.17", "linux").join("\n");
    expect(t).not.toContain("Local Network");
    expect(t).not.toContain("iTerm2");
  });
});

test("savedVmIp reads the sidecar; blank, missing and malformed are ''", () => {
  expect(savedVmIp("DRIDOCK_VM_IP=192.168.64.17\nDRIDOCK_HOSTNAME=x\n")).toBe("192.168.64.17");
  for (const s of [undefined, "", "DRIDOCK_VM_IP=\nDRIDOCK_HOSTNAME=x\n", "junk"]) expect(savedVmIp(s)).toBe("");
});
