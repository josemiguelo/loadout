// An installer says how one package manager works: how to install a package,
// check it, find newer versions and upgrade. You declare it once. Programs
// list the installers that have them (`installWith`), and each machine picks
// one. `loadout installer list brew` shows what loadout will run.
//
// In every command, {packageName} is the package's name: the program's name,
// unless the program gives another with `packageName`.
import { installer } from "loadout";

// Homebrew, on macOS and Linux.
export const brewInstaller = installer("brew", {
  // The command that must exist before anything can be installed this way.
  neededBinary: "brew",

  // Installs one package. HOMEBREW_NO_ASK keeps brew from stopping to ask.
  installCommand: "HOMEBREW_NO_ASK=1 brew install {packageName}",

  // Prints the installed version, and fails when the package isn't installed.
  checkCommand: "brew list --versions {packageName}",

  // Finds the version in what the commands print: the part in ( ) is kept.
  // This is also the default, the first dotted number, so you can leave it out.
  versionRegex: /([0-9]+\.[0-9][0-9.]*)/,

  // Lists every outdated package, one "<package> <newer version>" line each.
  // awk turns brew's "<package> (<old>) < <new>" lines into that, dropping a
  // tap's prefix from the name.
  listOutdatedCommand:
    `HOMEBREW_NO_AUTO_UPDATE=1 brew outdated --verbose | awk '{name=$1; sub(/.*\\//, "", name); version=$NF; gsub(/[()]/, "", version); print name, version}'`,

  // Upgrades everything installed this way, never a single package.
  // Installers with the same upgradeCommand upgrade once.
  upgradeCommand: "brew upgrade",
});
