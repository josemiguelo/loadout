// ripgrep, where its files would land (~/.config): a dot file chezmoi never
// deploys. One with scripts gets a dot folder (.ripgrep/, its scripts in
// .loadout/); one with dotfiles sits beside them
// (ripgrep/.ripgrep.loadout.ts). A program says which installers can install
// it; a machine picks one. `loadout program explain ripgrep` shows what it
// resolves to. Paths a file names (scripts, `runFile()` commands) are
// relative to its folder.
import { program } from "loadout";
import { aptInstaller } from "../.installers/apt.loadout.ts";
import { brewInstaller } from "../.installers/brew.loadout.ts";

// The name is the package's name too.
export const ripgrep = program("ripgrep", {
  // Shown by `loadout program explain` and the home screen.
  description: "fast grep",
  // Every installer that really has it. When one calls the package something
  // else: `aptInstaller({ packageName: "other-name" })`.
  installWith: [brewInstaller, aptInstaller],
});
