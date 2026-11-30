import type { Command } from "./args.ts";
import { usageErr } from "./errors.ts";
import { echoLabelled, type Row } from "./explain.ts";
import { commandHelp } from "./help.ts";
import { appCtx, subcommand } from "./root.ts";
import { echo } from "./spinner.ts";
import { sortedKeys } from "./status.ts";
import { Style } from "./style.ts";
import { padEnd, codePointCount } from "./table.ts";

/**
 * newInstallersCmd is what `installWith: [brewInstaller]` actually means: the
 * installers the repo declares, and what each one runs.
 */
export function newInstallersCmd(): Command {
  return subcommand(
    "list",
    commandHelp(
      "Show the installers this repo declares.",
      "[name]     print one installer's full definition",
    ),
    [{ name: "name", help: "Installer to describe", optional: true }],
    (_cmd, args) => runInstallers(args),
  );
}

async function runInstallers(args: string[]): Promise<void> {
  const manifest = appCtx().loadManifest();
  if (args.length === 1) {
    const single = args[0]!;
    const installer = manifest.installers.get(single);
    if (installer === undefined) throw usageErr("Unknown installer '" + single + "' (see: loadout installer list)");
    echo(Style.header("installer ") + Style.bold(single));
    const rows: Row[] = [];
    const add = (label: string, value: string | undefined) => {
      if (value !== undefined) rows.push({ label, value });
    };
    add("neededBinary", installer.probe);
    if (installer.params.length > 0) rows.push({ label: "installerParams", value: installer.params.join(", ") });
    add("installCommand", installer.install);
    add("upgradeCommand", installer.upgrade);
    if (installer.sudo) rows.push({ label: "needsSudo", value: "yes — a run that installs or upgrades through it asks for the password first" });
    add("checkCommand", installer.check);
    add("versionRegex", installer.regex === undefined ? undefined : "/" + installer.regex + "/");
    add("newerVersionCommand", installer.outdated);
    add("listOutdatedCommand", installer.outdatedAll);
    if (installer.requires.length > 0) rows.push({ label: "needs", value: installer.requires.join(", ") });
    echoLabelled(rows);
    return;
  }

  const names = sortedKeys(manifest.installers);
  if (names.length === 0) {
    echo("No installers.");
    return;
  }
  let nameWidth = 9;
  for (const n of names) nameWidth = Math.max(nameWidth, codePointCount(n));
  nameWidth += 2;
  echo(Style.header("  " + padEnd("INSTALLER", nameWidth) + "INSTALL"));
  for (const key of names) {
    const install = manifest.installers.get(key)!.install ?? "(no install command)";
    echo("  " + padEnd(key, nameWidth) + Style.dim(install));
  }
}
