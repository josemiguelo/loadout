// Made-up installers for tests that build drafts by hand: the shapes tests
// need (a parameter, a shared upgrade, a batch oracle, none at all), with
// commands no package manager has. TEST-ONLY.

import { type Installer, mapOf, newInstaller } from "../../model/index.ts";
import { defaultRegex } from "./coretest.ts";

function fake(tool: string, more: Partial<Installer> = {}): Installer {
  return newInstaller({
    probe: tool,
    install: tool + " add {packageName}",
    check: tool + " show {packageName}",
    upgrade: tool + " upgrade",
    outdatedAll: tool + " outdated",
    regex: defaultRegex,
    ...more,
  });
}

/** testInstallers is a fresh map of them. */
export function testInstallers(): Map<string, Installer> {
  return mapOf(
    ["dnf", fake("dnf")],
    ["dnf-repo", fake("dnf", { params: ["repofile"], install: "dnf add --repo={repofile} {packageName}" })],
    ["dnf-copr", fake("dnf", { params: ["copr"], install: "dnf add --copr={copr} {packageName}" })],
    ["brew", fake("brew")],
    ["flatpak", fake("flatpak")],
    ["apt", fake("apt-get", { outdatedAll: undefined })],
  );
}
