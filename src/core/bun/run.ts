// run is `loadout bun <file> [args…]` without starting bun again: the file
// runs in this process, as bun would run it. Through the wrapper the same
// line costs a shell, the CLI's own start (most of it) and loadout started
// again as bun (BUN_BE_BUN=1); here it's loadout's start alone. And no
// BUN_BE_BUN is ever set, so nothing the file starts can inherit it: bun
// hands Bun.spawn without `env` the environment the process started with,
// whatever the preload deletes from process.env.
//
// Only this module and sdk.ts load before the file: main.ts imports the CLI
// only when the arguments aren't a file to run.

import { realpathSync, statSync } from "node:fs";
import { resolve } from "node:path";
import { sdkModules } from "./sdk.ts";

/**
 * fileToRun is the file `loadout bun` runs in-process: args is `bun <file>
 * [args…]` and <file> is a regular file (followed through links), the
 * wrapper's own test for a file. Anything else (a bun option or subcommand
 * first, a root option before `bun`) is undefined: the CLI and the wrapper
 * run it.
 */
export function fileToRun(args: readonly string[]): string | undefined {
  if (args[0] !== "bun" || args.length < 2) return undefined;
  const file = args[1]!;
  try {
    return statSync(file).isFile() ? file : undefined;
  } catch {
    return undefined;
  }
}

/**
 * runFile runs file with args as bun runs `bun <file> [args…]`: the SDKs as
 * modules (what the wrapper's preload registers), process.argv and Bun.main
 * as bun sets them (so the file's import.meta.main is true), and package.json
 * imports and tsconfig read from disk (the build's
 * --compile-autoload-package-json and --compile-autoload-tsconfig). It
 * returns once the file's top level has run; the process lives on while the
 * file's work does, and exits with its code. A throw from its top level
 * rejects, and bun reports it as it would the file's own.
 */
export async function runFile(file: string, args: readonly string[]): Promise<void> {
  Bun.plugin({
    name: "loadout",
    setup(build) {
      for (const [name, contents] of sdkModules) build.module(name, () => ({ contents, loader: "ts" }));
    },
  });
  // bun names a linked file by its real path, in argv and Bun.main alike.
  const path = realpathSync(resolve(file));
  process.argv.splice(1, process.argv.length - 1, path, ...args);
  (Bun as { main: string }).main = path;
  await import(path);
}
