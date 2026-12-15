# Observing, running and versions

How loadout observes, converges, upgrades and versions.

## Intent and observation

> **Decided.** Manifests are authored. The lock, state files, types and
> chezmoi's data and builds are generated, and nothing hand-edited goes in
> them. loadout never writes authored files, except `init` scaffolding and
> what a `loadout chezmoi` command the user ran wrote into a build.

The TypeScript manifests are authored;
`loadout.lock.json` is generated from them and committed (`loadout
repo compile` writes it, and only when its content changed); the
state directory is generated and disposable. With configs,
compile also writes `<configs>/.chezmoidata/loadout.json` and the
`<configs>/.chezmoitemplates/loadout/machine` partial ([configs](configs.md)),
generated and committed like the lock. It also writes
`node_modules/@types/loadout`, the types of the SDKs the manifests
(`"loadout"`) and TypeScript scripts (`"loadout/script"`) import, which
are the binary's own: for the editor, never committed, and refreshed
by every command that reads the repo, so they're never older than the
loadout that last touched it; a child's also refreshes its parent's. A repo with [tool folders](configs.md)
also gets chezmoi's sources built from them (`layout configs` and
`root-configs`: symlinks to the tool folders' files, with the
templates' data): derived, never committed (the repo ignores them),
and rewritten like the types by every command that reads the repo,
since chezmoi must never read one behind its folders. What a `loadout chezmoi` command wrote into a build is carried over to the
tool folder: chezmoi would have written the source itself.

## Execution order and phases

> **Decided.**
>
> - Two phases: core, then what says `canWait`, so a slow, optional step never
>   holds up the rest. A core step waiting on a later one is refused, never
>   moved.
> - In each, programs before scripts, ordered by dependencies and `runAfter`,
>   ties by name: where a declaration sits means nothing. `runAfter` orders but
>   never pulls in; dependencies do.
> - An install whose dependency failed is skipped, and the run says so and
>   fails.
> - Only read-only checks run concurrently.

Programs are ordered topologically by dependencies, ties broken by NAME (installOrder sorts;
where a declaration sits carries no meaning: files decode in glob order,
but a reference is an identity, never a position); scripts by
`runAfter` edges, ties by name. Dependencies pull in transitively. A program's dependencies (`dependenciesOf`) are
its own `dependsOn`, the mapped variant's (a COPR's dnf-plugins-core
never lands on a pacman machine), and what the variant's INSTALLER
`requires` of everything it installs (`brewInstaller.needs(setupBrew)`; the required program is exempt from its own
installer's rule). Validation and cycle detection count every variant's
edges. An install whose dependency failed (or was itself skipped) is
skipped, not tried (`InstallOutcome.skippedFor`), and counts as a
failure: the run says what it skipped and why, and exits 1.
**Phases**: `canWait: "why"` on a program or script (the declaration, so
every machine; never a variant) puts it in machine new's later
phase, after every core program and script (the prompts a setup asks are all in core
steps). The reason is required and lands in the lock. A core step that
depends on or runs after a later one (any variant's edge, an
installer's `requires` included) is refused at assembly, never moved;
a later step after a core one is the point. "Programs before scripts"
holds within a phase only: a core script runs before every later
program, so a script that acts on whatever installs leave (not one
program) belongs in the later phase. A later install whose
dependency failed in the core phase is skipped
(`InstallEngine.executeAfter`). `--skip-later` stops after the core
phase; `program install`, `script run` and `status` ignore phases. `canWait` on a
`notDuringSetup` script is refused: it isn't part of setup.

## Observation

> **Decided.** Every refresh re-runs every check; past runs are only history.
> An install succeeded when its command did and the check agrees. A check that
> couldn't run is `unknown`, never "missing", so a tool off PATH doesn't
> report all its programs missing.

Every refresh re-runs each `check`
(exit 0 => `done`, else `pending`), even right after a run; `lastRun`/
`exitCode` are only history of tool-run executions. Check-less scripts
carry only run history. `script check` asks the same checks for the
scripts it names, with the machine's options, and writes nothing.
Install success = exit 0 AND a re-run version check no longer says
missing. **A check that couldn't run is not
"missing"**: a check that goes THROUGH a tool (`VersionCheck.probe`, from
the installer's/variant's probe) and dies with the shell's 127/126 is
`unknown`, with `ProgramState.reason` set to the shell's line; a check
with no probe IS the program, so its 127 means missing. The refresh groups unknown
rows by tool and asks about each ONCE (`command -v`):
`StatusEngine.lastToolsDown` — `status` reports it once after the table,
the home screen in a toast, and affected programs are never
offered for install. Ceiling: a pipeline check (`tool | grep …`) exits
with the LAST command's code and hides the tool's absence; write
`x=$(tool …) && printf '%s\n' "$x" | grep …` so the failure propagates.
A **yes/no check** (`isInstalled: "…"`, a `module` without a `versionRegex`)
has no regex: exit 0 is installed with no version recorded, so a setup
step that is a program (setup-dnf, a flatpak remote) needs no fake
version string.

## State files

> **Decided.** loadout writes only this machine's, and bumps `updatedAt` only
> when the content changed: clean git history, and `sync` is a no-op when
> idle. Unknown JSON keys are ignored on read.

> **Decided.** Only a machine the repo declares gets a state file, and only
> one it declares has its configs applied. `AppContext.requireDeclared`
> refuses first (`UndeclaredMachineException`, naming the repo and the
> machines it declares): every state write goes through it
> (`refreshAndWriteStateParts`), and `machine sync`, `config apply` and
> `installer upgrade` call it before anything else changes (upgrade, before it
> plans: `--item` doesn't depend on the machine). The wrong `--repo`
> with a machine name from the shell (`$LOADOUT_MACHINE`) otherwise leaves a
> state file, or a sync's commit and push, in a repo that must not hold it.
> `machine status --no-write` only observes, with a warning; `machine status`
> and `machine diff` warn about a state file in this repo's folder for a
> machine it doesn't declare (`orphanStates`; a parent's machines aren't the
> child's orphans). `loadout chezmoi` never writes state and isn't guarded:
> `bootstrap.sh` applies a parent's configs under the child's machine name.

## Converging and upgrading

> **Decided.** `machine new` and `program install` add what's missing and
> never touch an installed version. `installer upgrade` moves a whole
> mechanism, never single packages, and only one the machine uses. A program
> with an upgrade of its own moves alone, and custom sources move item by
> item. Only `sync` upgrades loadout by itself, because it is the command that
> pulls.

The verb is `loadout installer upgrade <installers…>|--all`
(core/engine/upgradeengine.ts). Naming a program is an error pointing at its mechanism, unless the program declares
an upgrade of its own, which runs for it alone (`planProgramUpgrades`). Mechanisms sharing a
command (dnf, dnf-repo, dnf-copr all run `dnf upgrade -y`; omarchy and
omarchy-aur both `omarchy update -y`) are ONE step,
deduped by command; the UI groups by the TOOL they drive (their probe),
so ticking a brew row ticks casks too. `planUpgrade` refuses an
installer this machine doesn't map, so a repo mapping nothing to brew
can't sweep it.
Custom `outdated` sources upgrade per item: their update command
(`update(item)` of its `updates` module, or `upgradeCommand: "…
{item}"`) runs once per row (`installer upgrade --item <source>/<name>`),
since items (a pin, a clone) are independent and one failure shouldn't
stop the rest; a source without it is read-only (`[–]`). Afterwards
EVERY mapped program is re-checked, since the transaction can move
packages loadout doesn't declare. The binary's own update is
`self upgrade`, which needs no repo, so it survives a version-floor
refusal. Both refusals of a too-old binary (floor, newer minor) are
`model.ToolTooOldException`, carrying the version needed. `sync`
catches it after its pull: it refuses when the latest release is still
below it, else runs the install and then the same sync with the binary
it was started from (its path read BEFORE the install: Linux names a
replaced `/proc/self/exe` "(deleted)"), under `LOADOUT_SYNC_UPGRADED=1`,
which turns a second refusal into an error instead of another upgrade.
A child's sync that compiled before the refusal also passes
`LOADOUT_SYNC_RECOMPILED=1`: the sync it starts finds the lock already
compiled (the parent unchanged since) and must still commit it. The
home screen ends after an S whose repo now refuses its binary
(`loader.toolTooOld`), like after U.

## Versioning

> **Decided.** A removal is decided once, loudly, in the release notes. The
> manifest language and the binary are one version. A binary refuses, by name,
> a lock it could misread (a newer format or minor); patch releases never
> change what a lock means; new fields are additive, with defaults. Commands
> are a noun and its verb; only `chezmoi` and `bun`, passed through, stand
> alone.

Manifests are
TypeScript, run by loadout itself as bun, the one it was built with;
the TypeScript language server gives editors completion,
hover and errors. Compile is the binary's own, so a repo
compiles against exactly the installed binary. The lock carries
`format` (bumped only when an older binary could misread a lock; a
newer one is refused by name before anything else is read) and the
`toolVersion` that wrote it: a binary refuses a lock from a newer MINOR, naming
`self upgrade`. `minLoadoutVersion` (`repo({ minLoadoutVersion: … })`)
is a floor the repo declares on top.
New lock fields are additive with defaults. State files with
`schemaVersion > coremodel.schemaVersion` are skipped with a warning
(`StateStore.lastWarnings`; new read paths must echo/log them). Bump
SchemaVersion only for a real schema break; handle older schemas via
defaults. Commands are a noun and its verb (root.ts's groups):
`machine` (new, status, outdated, sync, diff, explain), `repo` (init,
compile), `program` (install, explain), `script` (run, check,
explain), `config` (apply, explain), `installer` (list, upgrade),
`self` (upgrade); only `chezmoi` and `bun`, other tools' command lines
passed through, stand alone. No command name is a compound. A bare
group prints its verbs; a verb it doesn't have is refused; each kind's
`explain` points a name of another kind at its own.
