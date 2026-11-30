// apt, on Debian and Ubuntu: the smallest useful installer. Every setting is
// described in brew.loadout.ts, and the ones neither uses are below.
import { installer } from "loadout";

export const aptInstaller = installer("apt", {
  neededBinary: "apt-get",
  // A command that says `sudo` has loadout ask for the password up front.
  installCommand: "sudo apt-get install -y {packageName}",
  checkCommand: "dpkg-query -W {packageName}",
  upgradeCommand: "sudo apt-get upgrade -y",
  // With no command that looks for newer versions, `loadout machine outdated`
  // can't ask about these programs, and says so.
});

// Other settings an installer can have:
//
//   // Prints one package's newer version, and nothing when it's current. For
//   // a tool that can't list them all: listOutdatedCommand wins over it.
//   newerVersionCommand: "mytool latest {packageName}",
//
//   // For commands that run sudo from inside without saying `sudo`: loadout
//   // asks for the password before the run starts.
//   needsSudo: true,
//
//   // Values a program must give when it uses the installer, filled into the
//   // commands like {packageName}. With this one, a program says
//   // `myInstaller({ channel: "beta" })` and a command can say {channel}.
//   installerParams: ["channel"],
//
//   // Keeps an installer nothing uses yet, and stops compile warning about it.
//   keepUnused: "for the Linux machine I set up twice a year",
//
// When every program installed this way needs another one first, say so beside
// that program: `myInstaller.needs(myPackageManager)`.
