// fetch puts the chezmoi release.json pins, for one build target, at
// build/chezmoi/chezmoi, the file chezmoi.ts embeds: `bun
// src/core/chezmoi/fetch.ts [bun-target]`, the target as `bun build
// --target=bun-<target>` names it (linux-x64-baseline, linux-arm64,
// darwin-arm64, darwin-x64), this host's when left out. The release archive
// is downloaded once into build/chezmoi/cache and checked against its pinned
// sha256 every time. `bun install` runs it for this host (postinstall), `bun
// run build` again, and CI and releases before each target's build. Never
// part of the binary.

import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import release from "./release.json";

/** checkout is this source tree's root. */
const checkout = join(import.meta.dir, "..", "..", "..");

/** folder holds the embedded binary and the downloaded archives. */
const folder = join(checkout, "build", "chezmoi");

/** assets is each bun target's chezmoi release asset (its os_arch). */
const assets: Record<string, keyof typeof release.sha256> = {
  "linux-x64": "linux_amd64",
  "linux-x64-baseline": "linux_amd64",
  "linux-arm64": "linux_arm64",
  "darwin-arm64": "darwin_arm64",
  "darwin-x64": "darwin_amd64",
};

function hostTarget(): string {
  return process.platform + "-" + process.arch;
}

function fail(message: string): never {
  console.error("fetch chezmoi: " + message);
  process.exit(1);
}

async function main() {
  const target = process.argv[2] ?? hostTarget();
  const asset = assets[target];
  if (asset === undefined) fail("no chezmoi for target " + target + " (one of: " + Object.keys(assets).join(", ") + ")");
  const name = "chezmoi_" + release.version + "_" + asset + ".tar.gz";
  const cache = join(folder, "cache");
  const archive = join(cache, name);
  mkdirSync(cache, { recursive: true });

  if (!existsSync(archive)) {
    const url = "https://github.com/twpayne/chezmoi/releases/download/v" + release.version + "/" + name;
    const res = await fetch(url);
    if (!res.ok) fail(url + ": HTTP " + res.status);
    const temp = archive + ".part";
    writeFileSync(temp, new Uint8Array(await res.arrayBuffer()));
    renameSync(temp, archive);
  }
  const sum = new Bun.CryptoHasher("sha256").update(readFileSync(archive)).digest("hex");
  if (sum !== release.sha256[asset]) {
    rmSync(archive, { force: true });
    fail(name + " has sha256 " + sum + ", release.json pins " + release.sha256[asset] + " (the download is deleted)");
  }

  const unpack = mkdtempSync(join(folder, ".unpack-"));
  try {
    const tar = Bun.spawnSync(["tar", "-xzf", archive, "-C", unpack, "chezmoi"], { stderr: "pipe" });
    if (tar.exitCode !== 0) fail("tar " + archive + ": " + tar.stderr.toString().trim());
    chmodSync(join(unpack, "chezmoi"), 0o755);
    renameSync(join(unpack, "chezmoi"), join(folder, "chezmoi"));
  } finally {
    rmSync(unpack, { recursive: true, force: true });
  }
  console.log("chezmoi " + release.version + " (" + asset + ") at build/chezmoi/chezmoi");
}

main();
