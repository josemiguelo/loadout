// Machines, by hostname, and the profiles they share. A machine installs only
// what it (or a profile it extends) names, and runs only the scripts it names.
import { machine } from "loadout";
import type { Data } from "./data.ts";
// import { brewInstaller } from "../loadouts/.installers/brew.loadout.ts";
// import { ripgrep } from "../loadouts/private_dot_config/.ripgrep.loadout.ts";

machine<Data>("{{.Hostname}}", {
  // The programs it has, each through the installer called with it. Pick yours
  // (brewInstaller or aptInstaller), then uncomment this and the imports:
  // install: [brewInstaller(ripgrep)],
  //
  // The scripts it runs:
  // run: [],
  //
  // Its own settings, over the defaults in data.ts:
  // data: { work: true },
  //
  // Profiles it builds on (`profile("name", { … })`):
  // extends: [],
});
