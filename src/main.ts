// loadout sets up a machine from a shared config repo and tracks installed
// program versions. Compiled by bun into one executable per target
// (package.json's build, release.yml), which is also the bun its manifests
// and scripts run with. `loadout bun <file>` runs the file here, before the
// CLI loads (core/bun/run.ts); every other command is the CLI's
// (loadout.ts). No top-level await: the build is CommonJS, for bytecode.

import { fileToRun, runFile } from "./core/bun/run.ts";

const args = process.argv.slice(2);
const file = fileToRun(args);
if (file !== undefined) {
  // A throw from the file's top level is left unhandled, so bun reports it
  // as it would the file's own and exits 1.
  void runFile(file, args.slice(2));
} else {
  void import("./loadout.ts").then(async ({ main }) => process.exit(await main(args)));
}
