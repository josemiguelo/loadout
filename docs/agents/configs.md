# Configs

How loadout observes and applies dotfiles through chezmoi.

## Configs

> **Decided.** loadout calls chezmoi only for a repo that declares dotfiles,
> always with that repo's source, so a worktree is observed and applied from
> the worktree. Drift is observation. loadout never silently overwrites a file
> edited on the machine, or what chezmoi wrote into a build. Tool folders keep
> a tool's manifest, scripts and files together; their builds are derived and
> never committed.

`repo({ dotfiles: "<folder>" })` names chezmoi's source directory
inside the repo; unset,
there is no configs concept and chezmoi is never called. Every chezmoi
call is `<chezmoi> --source <repo>/<configs> --no-pager …`
(`ConfigEngine`), never from chezmoi's own configured source; `<chezmoi>`
is the one loadout carries ([architecture](architecture.md#loadout-carries-chezmoi)),
by its absolute path.
- **Units**: `.config/<name>/…` is unit `<name>`, any other target its
  first path segment (`.zshenv`, `.local`), from one `chezmoi managed
  --include files,symlinks` per refresh. Not opted in: `.chezmoiignore`
  is chezmoi's membership. A unit may share a program's name (tmux);
  `config explain <name>` shows both.
- **Drift is [observation](runs.md#observation)**: one `chezmoi status --include
  files,symlinks` per refresh. Its second column is what `config apply` would
  change (the same answer as `chezmoi verify`, in one call); a unit with
  any such file is `drifted`, with them in `ConfigState.files`. Its
  first column marks a file edited since chezmoi last wrote it.
- **chezmoi can't answer** (`$LOADOUT_CHEZMOI` gone: exit 127; a template error): the
  units last seen are `unknown` with chezmoi's line as the reason, and
  `status` says it once (`StatusEngine.lastConfigsDown`); never a
  refusal for status.
- **Writing**: `config apply [unit…]` and `machine sync` run `chezmoi apply --no-tty`
  (a unit = its targets, absolute via `chezmoi target-path`). chezmoi
  writes a file it's given only into a folder that's there (`stat …: no
  such file or directory` otherwise), so a named unit's apply first
  applies the managed folders on the way to its targets that aren't
  there yet, each alone (`--include dirs --recursive=false`, `homeApply`);
  folders already there are left alone. Without a
  terminal chezmoi aborts the whole apply on a file edited in place
  (it would ask), so both refuse first when a file they'd replace is
  edited AND drifted (`refuseEdited`, cli/apply-config.ts), naming the files:
  keep them with `loadout chezmoi re-add`, or replace them with `apply
  --force`. `sync` = pull → ([upgrade loadout](runs.md#converging-and-upgrading)) → refuse
  edited → apply → refresh → name what's left (missing programs,
  scripts not done) → commit → push; nothing is committed after a
  refusal or a failed apply. It never installs or runs scripts itself.
  Its pull (or a parent's, through the child's compile) can rename the
  repo's folders, so `sync` calls `AppContext.reloadLayout()` after
  them: everything read from the layout (configs and state folders, the
  parent, chezmoi's sources) is read again, never kept from before the
  pull.
- **State**: `MachineState.configs`, left out of the file when empty,
  so repos without configs write what they always did and older
  readers ignore it (schema stays 1). `diff` shows a CONFIG table (`-` =
  the machine doesn't report that unit) and exits 1 on config drift.
- **Templates' data**: `loadout repo compile` writes `<configs>/
  .chezmoidata/loadout.json` (`model.chezmoiDataFiles`), which chezmoi
  loads into every template as `.loadout`: `loadout.defaults` (every
  declared key) and `loadout.machines.<hostname>` (each machine's
  merged table). That shape is what templates rely on; the lock's
  layout stays loadout's own (templates reading the lock broke on any
  change to it). Compile also writes the partial that picks this host's
  table, `<configs>/.chezmoitemplates/loadout/machine`
  (`model.chezmoiPartial`): the machine loadout runs as
  (`LOADOUT_MACHINE`, else the hostname, so a plain `chezmoi apply`
  agrees with `--machine`); for a machine this repo's data lacks, its
  table from the lock of `LOADOUT_REPO` (a [child repo](child-repos.md)
  declaring it), else the defaults. The partial reads loadout's lock
  because compile writes both and every load checks the partial; no
  user template may. So a repo's templates read their machine with
  `includeTemplate "loadout/machine" . | fromJson` and the partial
  always matches the data's shape. The `loadout/` folder keeps it apart
  from the repo's own templates. Every load re-renders both from the
  lock and refuses a missing or different file ("run: loadout repo
  compile"), so dotfiles never render from data the manifests don't
  say. `init --configs` scaffolds such a repo (`dotfiles: "loadouts"`, a `.chezmoiroot`, `loadouts/`), every manifest in
  `loadouts/`, laid out where files land: a tool's manifest sits at its
  destination (beside its dotfiles; with none, a dot-file, or a
  dot-folder for one with scripts, since chezmoi deploys no dot entry
  and a plain folder holding only a manifest would land empty in
  `$HOME`), and what lands outside `$HOME` and belongs to no tool
  (system packages, hardware) is a folder per concern in `.etc/`
  (`.etc/dnf/`).
  No `system/` beside it: one folder holds the whole loadout, and
  `include("loadouts/**/*.loadout.ts")` finds a manifest in any dot
  folder. Plain `init` keeps `programs/` and `maintenance/`.
- **Tool folders** (`repo({ dotfiles: { tools, home, root, from, commands } })`,
  core/configbuild): every folder `tools` matches is a tool, named
  after its folder; its `home/` is chezmoi source rooted at `$HOME`,
  its `root/` chezmoi source rooted at `/`, both optional, so a tool's
  manifest, scripts and files sit in one folder. A non-dot folder in
  a tool that isn't `home/` or `root/` is a compile warning (a
  misspelling would otherwise deploy nothing). Compile builds every
  `home/` (and `from`, an authored chezmoi tree merged as it stands,
  apart from every tool folder) into `home` (`layout configs`, what
  everything else here reads) and every `root/` into `root`
  (`layout root-configs`): real folders and relative symlinks to the
  files (chezmoi follows a symlinked file, not a symlinked folder),
  each part's `.chezmoiignore`/`.chezmoiremove` joined into one, the
  root build linking the templates' data from the home build. A
  target two tools land, two names for one target, a tool's `root/`
  under `/home` or `/Users`, `from` overlapping a tool, a build inside
  `from`, the state folder or a tool folder (it would build itself), a
  dangling symlink and a tool shipping loadout's own data are refused.
  Names are read as chezmoi reads them (attr.go: each prefix once, in
  its order, `run_`'s and `create_`'s only after them; the encrypted
  suffix kept, since it goes only with an encryption loadout doesn't
  read), so a clash is a real one. The builds and their data are never committed: compile
  writes them, and so does every command as it reads the layout
  (`AppContext.layout`, configbuild.refreshBuilds), so a fresh
  checkout or a pulled change needs no step of its own, and plain
  chezmoi works once any loadout command has run there (a repo's
  bootstrap runs one before `chezmoi init --apply`). What a chezmoi
  command wrote into a build (a symlink turned file: re-add, merge;
  a file from no tool: add) is never overwritten: the refresh leaves
  that build alone and every load refuses it, naming `loadout chezmoi
  re-add <target>` (which carries it, from the plan, even when chezmoi
  wrote it before this command) or deleting the build's file (the next
  command relinks it; never `git restore`: builds aren't tracked);
  compile refuses it too. A joined `.chezmoiignore`/`.chezmoiremove` no
  part has any more is a leftover the refresh removes, never a stray.
  A build left behind (a checkout loadout can't write) is refused with
  "run: loadout repo compile". The home build also holds the repo's
  [commands](#commands), loadout's own shims. The loader compares builds from the canonical
  repo root, as the refresh makes them, so a checkout reached through a
  symlink loads.
- **Root configs**: a root build is one more `ConfigEngine` source
  (the parent's, then the child's), after `$HOME`'s. Its targets are
  absolute (`/etc/…`) and its units are the tools they came from
  (`/keychron`). Observing runs chezmoi as the user with an empty
  config and root's state (left readable) and cache (`/var/lib/loadout`,
  `/var/cache/loadout`; macOS `/var/db/loadout`, `/Library/Caches/loadout`),
  retrying with `sudo -n` for a target the user can't read, else
  `unknown`; only a `permission denied` is retried as root (a template
  error is chezmoi's answer, never re-run as root), and when sudo wants
  a password the source is `unknown` with "(it needs sudo)"
  (`ConfigNeedsSudoException`): one source chezmoi can't answer for takes
  down its own units only. A command that applies (`config apply`,
  `sync`, setup) asks for the password on that and tries again
  (`withSudo`). Both sides run under `umask 022`, since chezmoi computes
  a file's mode from the umask: an observer with another umask would
  see every file drifted. Applying runs it as root (`sudo sh -c 'umask
  022 && exec env HOME=… LOADOUT_* chezmoi …'`, so `.chezmoi.homeDir` is
  the user's) in two passes: chezmoi sets every
  folder in its source to its own mode and replaces a symlinked
  folder (macOS `/etc`), so pass one applies only the folders not
  there yet and those whose source name carries an attribute, pass
  two everything else with `--exclude dirs`. Pass 1 takes only the
  folders on the way to the targets asked for (another tool's aren't
  this apply's), each with `--recursive=false` (chezmoi would descend
  into folders already there); a folder this user can't look at counts
  as there (`pathThere`), so it's left alone, never applied as root.
  chezmoi runs by its absolute path, since sudo's `secure_path` may not
  have its folder. Both sides get `LOADOUT_USER`, so a
  `root/` template names the user the same applied (as root) and
  observed (as the user), which `.chezmoi.username` doesn't. The two
  passes run in a subshell that leaves
  root's state (and its folder) readable whatever the passes did. A
  root source with
  nothing pending isn't applied, so nothing asks for sudo;
  `config apply` and `sync` ask once, first (askForSudoUpfront).
  `machine new` applies drifted root configs after the core
  programs (no package overwrites them) and before the core scripts
  (which may read them), shown as `config` rows in its plan; when the
  plan can't read them (chezmoi can't run, or sudo needed) they
  are one "configs outside $HOME" row, worked out after the core
  programs, and sudo is asked up front. Every
  machine gets them; a tool's `.chezmoiignore` keeps them off one.
  `LOADOUT_ROOT_DESTINATION` stands a folder in for `/`, applied
  without sudo: for the integration suite.
- **`loadout chezmoi <command> [args…]`** (cli/chezmoi.ts): chezmoi
  over this repo's own sources (never a parent's), with the source,
  `LOADOUT_REPO` and `LOADOUT_MACHINE` given, so a worktree works as
  everywhere else. Its arguments are read knowing chezmoi's flags that
  take a value, so a value is never the command or a path (`--color off
  update` is refused as update). A target argument of a command that
  takes them is a path, `~/` and relative ones resolved from the
  working directory: outside `$HOME` it goes to the root source, inside
  to `$HOME`'s (a path under `$HOME`'s real path counts as inside, put
  back under `$HOME` as written: the working directory comes with its
  symlinks resolved, as macOS's `/var` is `/private/var`); with none, the commands about every target (apply,
  diff, status, managed, verify, re-add, merge-all…) run over both. The
  flags that point chezmoi elsewhere (`--source`, `--config`,
  `--persistent-state`, `--cache`, `--working-tree`, `--destination`)
  are loadout's and refused. A path to `/` names a target or a folder of
  them, on the destination (a stand-in's too); one that names none is
  refused. Other commands on `/` run as the user over a temporary copy of
  root's state, which isn't the user's to write; `edit` runs with
  `--hardlink=false` (a hard link to a build's relative symlink dangles
  in chezmoi's temporary folder). `manage` and `unmanage` are add's and
  forget's aliases, carried the same way.
  `apply` to `/` goes through `applyCommand` (two passes, sudo first),
  with the user's flags (`--dry-run`, `--verbose`, `--force`) on both;
  `--include`/`--exclude` are refused there, the passes choose. re-add,
  add, merge, merge-all, chattr, forget and edit are wrapped: each build
  is snapshotted before and compared after (configbuild.carryOver), and
  what chezmoi did is carried over (a file where the plan has a symlink
  is the tool file's content, a symlink renamed is the tool file renamed,
  gone is the tool file deleted, a new file goes into `--tool <name>`'s
  folder, checked before chezmoi runs), every change worked out before
  any is made: a new file with no tool leaves everything as it is.
  Folders a rename or deletion empties are pruned up to the tool's
  `home/`/`root/` (or `from`); then the builds are rewritten. `source-path`
  prints the tool's file, `cd` opens the tools' folder. init, update,
  upgrade, purge, git, push, destroy and import are refused, each with
  what to run instead (push would commit and push from a build). Every
  scaffold has a `tsconfig.json`, the SDKs' types (`node_modules/@types/loadout`), a `.gitignore` for node_modules, and a
  `package.json` whose `@types/bun` only the editor needs.

## Commands

> **Decided.** A config repo's commands are declared once, by a glob in
> `repo({ dotfiles: { commands: { files, into } } })`: every file it matches
> is a command named after its file without the extension. Each becomes a
> loadout-owned sh shim in the home build at `into`, which runs the file
> with `loadout bun <file>` (the in-process fast path) from the repo's main
> checkout, so the files need no `#!` line and a removed worktree breaks no
> command. The lock records only the declaration; the shims, which name
> this machine's paths, live only in the uncommitted builds. A shim keeps
> the loadout it names while that is an executable file; only a new shim,
> or one whose loadout is gone or not executable, names the loadout
> building it: a dev build run against a checkout must not point its shims
> at a binary that dies with its worktree.

- **Planned with the build** (configbuild.planBuild, so compile, every
  command's refreshBuilds, the load's check and `loadout chezmoi` agree):
  `commandFiles` walks the glob (model/glob.ts's matching, `.git` and
  `node_modules` never entered). Refused, naming both sides, every one
  in one refusal (`dotfiles can't be built:`, a line each; a file that
  can't be a command is left out of the plan, so what the rest clash with
  is named with it):
  two files for one name, a name outside `[A-Za-z0-9][A-Za-z0-9._+-]*`, a
  match that isn't a regular file (a symlink or folder too), a path with a
  line break, a target a tool's `home/` or `from` also lands, a file where
  `into` needs a folder, and (loader and compile, `commandClash`) a child's
  command where its parent's lands (all of them at once too). A glob matching nothing is a compile
  warning (a misspelt glob would otherwise land nothing); a tool's non-dot
  folder holding a command is no stray folder.
- **Source names**: `into`'s folders take the source names the build
  already has for them (`private_dot_local/bin/` from a tool), so a shim
  never makes two names for one target; a folder no part has gets the plain
  name (`dot_local`, `literal_` before a name chezmoi would read as a
  prefix). The shim is `executable_<name>`, with `literal_`/`.literal`
  where chezmoi would read the name as a prefix or suffix (`sourceName`).
- **The shim**: `#!/bin/sh`, `# Written by loadout for the command <name>
  from <repo-relative file>; don't edit.`, `exec '<loadout>' bun
  '<file>' "$@"` (one sh word each), mode 0755. `<file>` is the command's
  file in the main checkout (checkout.ts's `mainCheckout`: the script SDK's
  `mainCheckoutPath` read from git's own files, since builds are planned
  synchronously): a clone's own folder, a bare repo's default branch's
  worktree. As `mainCheckoutPath` does, the build's own copy when there's no
  main checkout or it hasn't the file yet (a command new to a feature). A
  child's commands point at the child's checkout, its parent's (built into
  `.loadout-parent/home` like the parent's tool files) at the parent's.
  `<loadout>` is the one the shim already there names while that's an
  executable file (`shimLoadout`), else `process.execPath`: an upgrade in
  place keeps it, a loadout moved or deleted is replaced at the next
  command, and another loadout run against the checkout leaves it.
- **Shims vs chezmoi's writes**: a file at a shim's path is loadout's when
  its text is a shim for that command (`shimCommand`: exactly the three
  lines, any loadout, any file): one naming a loadout that's gone, or
  another file, or one not executable, is behind and rewritten. Anything else there is what chezmoi wrote
  (`re-add`/`merge` of an edited target): `Drift.commands`, never
  overwritten, the refresh leaves the build alone and every load and
  compile refuses it, naming the build's file to delete (every such file,
  a line each: a `chezmoi re-add` writes over them all at once); `loadout chezmoi`
  carries nothing over it. A shim with no command any more (its text names
  the command its file name lands as) is a leftover the refresh removes,
  never a stray, and carryOver never treats it as a new file. chezmoi's
  `re-add` writes an unedited target's text back, so an old shim re-added
  is still loadout's.
