# Declarations: machines, scripts, installers

How what a repo declares is read and resolved.

## No package-manager auto-detection

> **Decided.** The machine and the profiles it extends are the only source of
> how a program installs (`dnfInstaller(curl)` in an `install` names the
> program's variant). No `--pm` flag, no env override.

## Mapping and membership

> **Decided.** A program it doesn't install is not in its loadout: converge
> skips it, status doesn't observe it, diff shows "-".
>
> - Nothing is chosen for you. A program with several ways to install named
>   without one, one installed twice, a script run twice, an unmapped
>   dependency or a missing package manager is an error before anything runs.
>   No automatic `script` fallback.
> - Profiles only shorten machines: flattened, validated, then dropped. Two of
>   one `extends` list disagreeing is an error, so their order never changes the
>   result. No subtraction: a profile's entry is a promise every machine
>   extending it keeps.
> - `data` is a typed schema: an unknown key or a wrong type is an error.
> - A machine is named by its hostname, or by `LOADOUT_MACHINE` where the
>   hostname can't or shouldn't be the name.
> - Where a tool lands is declared (`addsToPath`), never inferred or searched
>   for.

- **Declarations** (a `machines/` folder, a file per machine and per
  profile, or one `machines.loadout.ts`): `profile("name", { … })` and
  `machine("hostname", { … })`, each with two verbs. `install: [...]`
  takes programs with exactly ONE variant (more is a compile error
  naming them: no choosing for you), named variants (`setupBrew("linux")`) and `brewInstaller(programs…)`, which maps each program
  to that installer's variant, mixed. `run: [...]` opts scripts
  in, `x` or with options `x({ … })`; Lists of
  references are flattened, so a shared list sits in either. A program
  installed twice or a script run twice in one machine is an error. A machine is named by its
  hostname, so the lock (and chezmoi templates reading it) find it; a
  host whose hostname can't or shouldn't be the name (proot's
  `localhost`, a work laptop's asset tag) sets `LOADOUT_MACHINE`, which
  both `--machine` and the partial read first.
- **Profiles**: `extends: [x]` names profiles only (a machine
  is never extended); profiles may extend profiles (cycles are errors).
  A machine's profiles are combined first: two of one `extends` list
  setting a program's variant, a script's arguments or variant, or a data
  key differently is an error (equal values are fine). Then the machine overrides them (mapping per
  program, scripts by name, `data` table by table, lists replace).
  Profiles are flattened, validated, then dropped: never observed,
  diffed or converged.
- **`data`** is a typed schema: `repo({ data })` declares every key with
  its default (`work: false`, a nested `kitty: { opacity:
  0.85 }` for a table; plain values: the default's type is the key's). Its type (`typeof schema`) checks every `machine<Data>` and
  `profile<Data>` in the editor, and assembly checks a machine's or
  profile's `data: { work: true }` against the defaults again (an
  unknown key, a wrong type or a table given a non-object is an error
  naming the machine and key), recorded as written, which keeps the
  profile-conflict error. Every machine ends up with all
  declared keys (model/machinedata.ts; `machine explain` shows them); the
  lock holds each machine's merged table.

`machine new` refuses (ResolutionException) before
executing anything if the machine isn't declared, an EXPLICITLY
requested program is unmapped, a mapped program's dependency is
unmapped, or a mapped known PM's binary is absent (probed). A variant with `addsToPath: { flatpak: true }` vouches for
that binary to whatever installs AFTER it in the same plan (flatpak
before every flatpak on Omarchy); one ordered after its dependents is
refused, naming the fix. `addsToPath: { brew: "/opt/homebrew/bin" }`
also says where it lands when a fresh shell doesn't have it on PATH:
the probe counts as present there, and `forMachine` records the mapped
variants' folders in `toolPaths`, which `resolveInstall`
(install, check, outdated, batch oracle), the upgrade planner (`toolPathOf`)
and the status's tool question put first on PATH for every command
probed through that binary. On the variant, not the program: where a
tool lands depends on how it was installed. Declared, never inferred
from a program's name or searched for.

## Scripts and paths

> **Decided.** A TypeScript module exports `check` and `install`; a script in
> any language is a command. Compile never runs the module. Every path is
> relative to the declaring file's folder, so moving a file with its scripts
> needs no edit, and is checked at compile and at every load to exist inside
> the repo.

A `module` is a TypeScript
module exporting `check(options)` and `install(options)`, run by
`core/bun`'s module runner, with the options as one JSON argument. One that
takes options has `rules: () => import("./x.rules.ts")`, a file exporting
`validate(options)`: compile runs it on every call (it's a source of the
lock) and the runner before `check` and `install`. The manifest names it `module: () =>
import("./x.ts")`: compile calls that with every import caught by a
plugin, so the path is Bun's own resolution of the import and the
module never runs at compile, nor is it a source of the lock. `updates` on a script
(`listOutdated`, `update(item)`) or a program (`newerVersion`, `update`) is a module the same way. A script in any other language is
`runCommand: runFile("x.sh")`. `runCommand` and `checkCommand` take a string or a list of
commands, joined with `&&` (allOf); one holding `||` or `;` is grouped in
`{ …; }` first, so the join can't change what it means (a single string
goes through the same rule). Variant commands, installer patterns,
oracles, `outdated` commands (program and custom source) and all check
commands may name a repo script: `runFile("x.sh", "args…")` (stored with
the `file:` prefix), so a
manifest never writes `file:` itself. Every path is relative to the
directory of the file that declared it (its `origin`; "" = the repo
root, also for a parent's installers): a declaration's origin is its
file's folder, and file names need not be unique. What must run from the repo root is declared
in `loadout.ts`. Paths are kept as written, and validated at compile
AND at every lock load to exist without leaving the repo (`..` inside
one is fine: a shared helper). Expansion is centralized in
model.expandFilePrefix/shellLine, applied at the execution sites. Tokens
after the first space are arguments, so script paths can't contain
spaces. A file runs like an executable (`model.fileLine`): with the
interpreter its `#!` line names (`#!/usr/bin/env bun`), else `sh`; a
command in TypeScript can use `"loadout/script"` (`runStep`, `env`), never
required. The
line is read by the shell when the command runs, never by loadout, and
the file needn't be executable; what's shown to the user is the script
and its arguments (`model.shownLine`), not that launcher. Every script
command and custom `outdated` source gets the machine's `addsToPath`
folders first on PATH (`ScriptStep.path`, set by `forMachine`), so a
script's interpreter is found where its program put it (bun from brew
on a fresh Mac) before any shell profile adds that folder. A variant's param value
given as `repoFile("repos/x.repo")` (`dnfRepoInstaller({ repofile: repoFile(…) })`) is a
path too, relative to the program's directory and validated the same
way; it is substituted as `$LOADOUT_REPO/<repo path>` because the
installer pattern it lands in runs in the installer's directory.
Plain values (a URL) pass through.

## How commands run

> **Decided.** Every manifest command runs via `sh -c` there, wherever loadout
> was started, with the `LOADOUT_*` environment and loadout's own bun first on
> PATH. A command belongs to the file that wrote it.

Manifest commands are installs, scripts, version checks, `check`s, oracles
and upgrades. Their environment: `LOADOUT_REPO`,
`LOADOUT_FRAGMENT_DIR` (= that directory), `LOADOUT_MACHINE`,
`LOADOUT_OS` (`linux`/`macos`) and, with configs,
`LOADOUT_CONFIGS`, all absolute (`exec.frameOf`, via
`AppContext.frame`). So an installer pattern runs in the installer's directory, a variant's
own `installCommand`/`versionCommand`/`newerVersionCommand` in
the program's (`resolveInstall`).
In a [child repo](child-repos.md) a parent's declaration runs in the
parent's checkout with the parent's `LOADOUT_REPO`/`LOADOUT_CONFIGS`,
and every command sees `LOADOUT_PARENT` (the parent's root).
Every one of them gets loadout's bun folder first on PATH, and in
`LOADOUT_BUN_DIR`, which `model.shellLine` puts ahead of the `addsToPath` folders (brew's bin may hold a bun of its own);
`model.shownLine` leaves it out. The folder holds a `bun` wrapper
(`BUN_BE_BUN=1 exec <loadout> "$@"`): loadout is the bun its scripts
run with, the one it was built with, and the wrapper's preload gives
every file it runs the SDKs as modules. `AppContext.bunDir` writes it
once per process (`core/bun` `ensure`: `$XDG_DATA_HOME/loadout/bin`,
only when missing or different, through a rename). With `$LOADOUT_BUN`
(a bun binary) the wrapper execs that bun instead, with the same
preload; the folder on PATH stays the wrapper's.

## Scripts are opt-in

> **Decided.** Only what a machine or its profiles `run` converges and is
> observed. Nothing applies implicitly, and no OS detection decides
> membership. `setupOnly` and `notDuringSetup` limit when a script runs, never
> whether it's observed.

`run: [x, y({ … })]` in a
machine or profile. A run is its script's name and, for a module, its `options` (any
JSON); the shell text is made, quoted, only when it runs
(`model.optionsWord`).
`script run` and `script check` refuse others.
A module's `check` and `install` get the options; a `runCommand` script takes
none. No bootc detection decides membership either. A script's modes (`setupOnly: true`,
`notDuringSetup: true`, default both) scope EXECUTION only:
machine new converges setup-mode scripts, the home screen's
scripts picker lists maintain-mode ones; status observes all opted-in
scripts and `script run` ignores modes.

## Installers and variants

> **Decided.** A repo has the installers it and its parent declare, so
> whatever one needs is a public setting. `repo init` writes two to start
> from, which are the user's from then on. Variants refine them. Everything is
> declared, never inferred:
>
> - nothing probes the machine to pick an installer;
> - a missing or undeclared parameter is an error, so an unfilled
>   `{placeholder}` never reaches a shell;
> - naming one installer twice is an error: no hidden merge;
> - a command that needs sudo without saying so declares `needsSudo`.

An installer
(`neededBinary`, `installCommand`, `checkCommand`, `versionRegex`, `newerVersionCommand`, `listOutdatedCommand`,
`upgradeCommand`, `needsSudo`, `installerParams`; `{packageName}` substituted) defines a
mechanism once, repo-unique. The engine knows no installer of its own. `repo init`'s two
(`src/cli/scaffold/*/…installers/`: brew, apt) explain every setting. A lock from a loadout
that shipped installers still names them (`builtinInstallers`): read,
dropped. `x.needs(programs…)` adds to an installer apart from its
declaration, which spares an import cycle.
A program lists its variants in `installWith: [...]`: an installer as it
is (`brewInstaller`), `brewInstaller({ packageName: "vim" })` for one configured where it's
named (`brewTap({ tap: "x/y" })`, `dnfInstaller({
module: () => import("./x.ts") })`), so a variant never reads like a command being
run, and `custom("linux", { … })`, the variant with no installer: a
command of its own (`custom({ … })` is named "custom", for a program
with one). Variants keep their order. Every field is optional and defaults from the installer;
`packageName` defaults to the program name. An installer may declare `installerParams:
["tap"]`: values a variant supplies (`brewTap({ tap: … })`),
substituted like `{packageName}`.
Resolution (`resolveInstall`/`checkFor`, used by every
engine/UI): command → installer install pattern (else error); check →
variant check → installer check (else program `version`); probe →
installer probe (else none); outdated → variant override, else
installer `listOutdatedCommand` (one batch command per installer, per-program
regex extracts; binaries that don't know it fall back to per-pkg), else
installer per-pkg pattern, else no oracle (`outdated` skips and says
so). These oracles' exit codes are always ignored. A program's
`searchPath: [...]` puts directories first on PATH for its commands
(`shellLine`), so a check never needs `tool || $HOME/.local/bin/tool`.
Repos may also declare custom `outdated` sources: on the script they're
about (`outdated: [{ … }]` in `script()`, named after it unless it
says `name`) or alone (`outdated("name", { command: … })`). The usual
form is `updates: () => import("./x.ts")`, whose `listOutdated()` lists and
`update(item)` updates one row (on a program, `newerVersion()` gives the newest
version and `update()` updates it; a script with several sources names
each: `updates: { name: () => import(…) }`); `command`/`upgradeCommand` is the long form for
anything else, a read-only source included (`<item> <current>
<candidate> [note…]` lines; a URL in the note becomes the row's link,
opened with `K`; `runFile(…)` allowed, repo-unique). Unlike
installer oracles, a source's exit code is NOT ignored: non-zero
surfaces as `outdated source [name] failed: ...`, so a crashing oracle
can't hide updates.
Installers may declare `upgradeCommand`: the ONE command that moves everything
the mechanism manages, with no `{pkgs}` placeholder
([converging and upgrading](runs.md#converging-and-upgrading)).
Never write cross-variant `||` chains in checks.
`needsSudo: true` (installer, variant, script, `outdated` source)
declares a command that needs sudo's password without saying `sudo`
itself (`omarchy pkg add`, a repo script); a variant's replaces its
installer's. `machine new`, `program install`, `script run` and `installer upgrade` ask
for the password once, after the confirmation and before the first
step (`askForSudoUpfront` in cli/converge.ts), when their plan holds a
step that needs it: declared, or a command matching `commandNeedsSudo`
(core/engine/sudo.ts: the word sudo, not "pseudo"). Scripts count only
while pending (`ScriptRunner.pending` asks the check, which `script run` asks
again). Valid credentials ask nothing; a refusal stops the run before
any step. A background shell loop then runs `sudo -n -v` every 50s
while loadout's pid lives, checked every second (`sudoKeepalive`), so
a step an hour in finds them valid. Never inferred from a script's
content: an undeclared sudo inside a repo script still prompts
mid-run, on the terminal, as before. Home-screen runs get this for
free: each runs one of these subcommands, in the run panel.
