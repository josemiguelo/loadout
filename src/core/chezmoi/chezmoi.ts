// The chezmoi module is the chezmoi loadout carries: the release
// release.json pins, for the target the executable was built for
// (fetch.ts puts it at build/chezmoi/chezmoi, which bun embeds). loadout
// writes it once into the bun wrapper's folder ($XDG_DATA_HOME/loadout/bin)
// as `.chezmoi-<version>` and runs it from there; that folder also gets a
// `chezmoi` wrapper, so manifest commands, whose PATH starts there, find
// the same one. Nothing is looked up on PATH: $LOADOUT_CHEZMOI names
// another chezmoi (a test's stub), and it's refused when it isn't an
// executable.

import { chmodSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import embedded from "../../../build/chezmoi/chezmoi" with { type: "file" };
import { fileError, joinPath } from "../../model/index.ts";
import { envVar } from "../platform/platform.ts";
import release from "./release.json";

/** binVar names a chezmoi to run instead of loadout's own. */
export const binVar = "LOADOUT_CHEZMOI";

/** version is the chezmoi loadout carries. */
export const version: string = release.version;

/** binaryName is the carried chezmoi's file in the folder: one per version. */
export const binaryName = ".chezmoi-" + version;

/**
 * bin is the chezmoi loadout runs: $LOADOUT_CHEZMOI when set, else its own,
 * written into folder (the bun wrapper's) when it isn't there yet.
 */
export function bin(folder: string): string {
  const other = envVar(binVar);
  if (other !== undefined && other !== "") {
    if (!isExecutable(other)) throw new Error(binVar + "=" + other + " isn't an executable chezmoi");
    return other;
  }
  return ensure(folder);
}

/**
 * ensure is folder's binaryName, written from the embedded file when it's
 * missing, with the `chezmoi` wrapper beside it. Writing one removes other
 * versions' binaries: a chezmoi still running from one keeps its file
 * until it exits.
 */
export function ensure(folder: string): string {
  const target = joinPath(folder, binaryName);
  if (isExecutable(target) && readText(joinPath(folder, "chezmoi")) === wrapper(target)) return target;
  try {
    mkdirSync(folder, { recursive: true, mode: 0o755 });
    if (!isExecutable(target)) {
      put(folder, binaryName, readFileSync(embedded));
      for (const name of readdirSync(folder)) {
        if (name.startsWith(".chezmoi-") && name !== binaryName && !name.startsWith(".chezmoi-tmp-")) rmSync(joinPath(folder, name), { force: true });
      }
    }
    put(folder, "chezmoi", wrapper(target));
  } catch (e) {
    throw new Error("couldn't set up chezmoi in " + folder + ": " + fileError(e).message);
  }
  return target;
}

/**
 * wrapper is the `chezmoi` script manifest commands find on PATH: binary,
 * or $LOADOUT_CHEZMOI when it's set.
 */
export function wrapper(binary: string): string {
  return "#!/bin/sh\n" + 'if [ -n "$' + binVar + '" ]; then exec "$' + binVar + '" "$@"; fi\n' + "exec " + quote(binary) + ' "$@"\n';
}

/** put writes name in folder through a rename, so a loadout running at the same time never sees half a file. */
function put(folder: string, name: string, data: string | Uint8Array) {
  const temp = joinPath(folder, ".chezmoi-tmp-" + process.pid + "-" + Math.random().toString(36).slice(2));
  try {
    writeFileSync(temp, data, { mode: 0o755 });
    chmodSync(temp, 0o755);
    renameSync(temp, joinPath(folder, name));
  } catch (e) {
    rmSync(temp, { force: true });
    throw e;
  }
}

function readText(file: string): string | undefined {
  try {
    return readFileSync(file, "utf8");
  } catch {
    return undefined;
  }
}

function isExecutable(file: string): boolean {
  try {
    const st = statSync(file);
    return st.isFile() && (st.mode & 0o111) !== 0;
  } catch {
    return false;
  }
}

/** quote is s as one sh word. */
function quote(s: string): string {
  return "'" + s.replaceAll("'", `'\\''`) + "'";
}
