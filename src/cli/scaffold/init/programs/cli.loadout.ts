// Programs. A program says which installers can install it; a machine
// picks one. `loadout program explain ripgrep` shows what it resolves to. Paths a
// file names (scripts, `runFile()` commands) are relative to its folder.
// The built-in installers come from "loadout" (`loadout installer list` lists
// them all).
import { aptInstaller, brewInstaller, dnfInstaller, pacmanInstaller, program } from "loadout";

export const ripgrep = program("ripgrep", {
  description: "fast grep",
  installWith: [dnfInstaller, aptInstaller, pacmanInstaller, brewInstaller],
});
