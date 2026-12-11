# Architecture

TypeScript under `src/`, compiled by `bun build --compile` into one
executable per target (`package.json`'s build; release.yml for linux-x64,
linux-arm64, macos-arm64 and macos-x64, all cross-compiled from one Linux
runner). The executable carries its bun runtime, about 70–90 MB, and is
also the bun its manifests and scripts run with; and chezmoi, about 40 MB
more. Imports are relative,
with the `.ts` extension. The modules depend downwards: model ← assemble ←
core and compile; core ← app ← cli and tui; only cli (`compile`) imports
compile, and cli and tui never import each other (they meet in app).

```
src/
  main.ts      the entry: `loadout bun <file>` runs the file in-process
               (core/bun/run.ts) before anything else loads; every other
               command imports loadout.ts
  loadout.ts   dispatch to cli's execute; LOADOUT_THEME checked first,
               LOADOUT_HANDOFF's SIGINT trap; every error -> "error: ..." +
               exit 1 (errors are one line, below), Ctrl-C (InterruptedByUser) -> 130;
               imports tui, which registers the home screen
  version.ts   VERSION (the ONE place it's written), installCommand, atLeast
  model/       a config repo, resolved: what the lock holds and engines read
    refusal.ts     Refusal, the Error subclass every refusal extends;
                   ManifestException, ToolTooOldException; isRefusal
    manifest.ts    Manifest and its types; resolveInstall/checkFor/
                   dependenciesOf/forMachine (variant × installer resolution),
                   shellLine (file: + PATH prefix), expandFilePrefix, scriptEntry
    lock.ts        Lock, encodeLock/decodeLock (format check), sourcesHash
    draft.ts       encodeDraft/decodeDraft: a manifest before assembly in the
                   lock's own shapes, what loadout.ts prints for compile
    codec.ts json.ts map.ts  the lock's JSON field by field, ordered JSON
                   (parseJSON, prettyJSON) and Map helpers: byte-identical
                   outputs
    stdlib.ts      UTF-8 byte string order, Unicode whitespace, `/` path
                   cleaning and joining, and OS error wording (fileError)
    fsys.ts        RepoFS: dirFS(root), mapFS({...}) for tests
    chezmoidata.ts the templates' data file and partial (chezmoiPartial)
    machinedata.ts data merged, validated, compared; glob.ts: globMatches, globExpand
  assemble/    ManifestDraft -> Manifest: installer
               requires applied, profiles flattened (declarations.md), validated,
               file: paths checked through a RepoFS, maps sorted;
               installOrder/scriptOrder (ties by name). assembleWithoutFiles is
               TEST-ONLY. draftover.ts: a child's draft over its parent's
               (child-repos.md)
  compile/     `loadout repo compile`: the TypeScript manifests
    sdk/loadout.sdk.ts  the SDK, imported as "loadout" (embedded by
                   core/bun, a module of the wrapper's preload): the manifest
                   language, its references, the language's own rules
                   (fail(): file, line, column), the draft repo() prints,
                   include(), the import-graph sources
    sdk/loadout.script.ts  the script SDK, imported as "loadout/script"
                   (the same way): runStep (a command's step), outdated rows (
                   OutdatedItem/formatOutdatedItem, update), env (LOADOUT_*),
                   clonesBehind/fastForward, Bun Shell helpers
    sdk/loadout.d.ts  GENERATED (sdktypes.ts, committed): both SDKs'
                   declarations as `declare module` blocks, which compile
                   and init write into every repo's node_modules/@types/loadout
    sdktypes.ts    makes it with the pinned tsc (`bun run sdk-types`, and
                   `bun run build`); never in the binary. sdktypes.test.ts
                   fails when it drifts from the sources, and type-checks a
                   fixture repo against it alone
    compile.ts     compile: refuses a repo without loadout.ts, writes
                   the SDKs' types, runs loadout.ts (and a child's parent as a parent)
                   with loadout as bun, decodeDraft, draftOver, assemble,
                   writes the lock (and, with configs, the chezmoi data and
                   partial) only when changed; doneScripts, writeIfChanged
    unused.ts      unusedWarnings, transitionalWarnings
  core/
    configbuild/   chezmoi's sources built from tool folders (configs.md):
                   planBuild (both builds, clashes refused, warnings),
                   writeBuild, refreshBuilds (every command, from
                   AppContext.layout; a child's builds of its parent's
                   folders: parentPlan, .loadout-parent/), drift (chezmoi's
                   writes, strays, stale) and driftMessage, snapshot and
                   carryOver (what `loadout chezmoi` carries from a build to
                   the tool folders), the commands' shims (configs.md#commands);
                   checkout.ts: mainCheckout, from git's own files
    loader/        loadRepo: reads the lock: missing/newer/stale/floor
                   refusals, file: paths re-checked; readLayout reads it
                   alone; toolTooOld
    state/         StateStore: <state>/<machine>.json; pretty JSON, stable
                   order, writeIfChanged; lastWarnings
    coremodel/     what the binary observes: MachineState and its parts, SystemInfo
    bun/           the `bun` wrapper (see "loadout is the bun")
    chezmoi/       the chezmoi loadout carries (see "loadout carries chezmoi"):
                   release.json pins it, fetch.ts (build-time) puts it at
                   build/chezmoi/chezmoi, chezmoi.ts embeds and writes it
    exec/          ProcessRunner + ShellRunner; ALL process use goes through
                   it (tests use fakeexec). capture and inherit (sudo,
                   progress), each taking a ShellCommand (line, cwd, env), run
                   as `sh -c`; manifest commands build one through
                   CommandFrame (declarations.md, how commands run); exec.line is for
                   git/probes/self-version. A child killed by a signal reports
                   -1; Ctrl-C in a LOADOUT_HANDOFF child (a home-screen
                   run) rejects with InterruptedByUser once the child exits
    detect/        Detection: os/distro/hostname + binary availability (`command -v`)
    engine/        VersionChecker (concurrent checks), UpdateChecker (outdated
                   oracles; exit code deliberately ignored), InstallEngine
                   (plan/execute), upgradeengine.ts (planner only: which mechanisms
                   this machine can upgrade, one step per command, refusals;
                   `installer upgrade` runs and verifies, the home screen plans with it to
                   describe steps and refuse early), ScriptRunner, ConfigEngine
                   (chezmoi over the repo's configs dir, and root sources
                   applied to / in two passes: units, drift, edited files,
                   the apply command; configs.md), StatusEngine
                   (observes programs, scripts AND configs; all checks
                   concurrent, at most 8, read-only), sudo.ts (commandNeedsSudo,
                   the keepalive), text.ts (compileRegex: a manifest's RE2 regex
                   as a JS RegExp), errors.ts (the engines' refusals)
    diff/          the diff engine: pure, manifest × states -> DiffReport
    git/           GitClient: shells out to `git`, cwd = repo root
    platform/      hostname, isStdoutTty, uname, nowIso, envVar,
                   selfExecutable, terminalRows/Columns,
                   terminalBackgroundLuma (OSC 11; termios.ts through bun:ffi),
                   trapInterrupts/takeInterrupt; clock.ts: nanosecond wall
                   time (clock_gettime through bun:ffi)
    coretest/      manifestOf/example for core's tests (TEST-ONLY)
  app/         what the CLI and the home screen share: AppContext (shared
               services, refreshAndWriteState; loadManifest() is the lock as
               this machine sees it; reloadLayout), outdatedReport,
               explain (explain's answer as data: the CLI prints it, the
               home screen's inspector shows it), runCommand (the child
               loadout a home-screen run starts), the self-version check
               (latestRelease: status footer, 6h cache, fail-soft;
               outdated's self-row, fresh), and screen.ts: the Screen
               interface (run → Ended), HomeAction, Handoff, closedCommand
               (what a confirmed action runs), registerScreen/newScreen
  cli/         one file per subcommand (status/explain/installers/
               machine/program/script/config/installer/self (groups of verbs), outdated/
               apply/diff/sync/init/compile/bun/chezmoi); args.ts (the command line:
               commands, flags, help),
               root.ts (bare invocation without a TTY prints help), home.ts
               (starts the screen, prints what it ended with), style.ts,
               table.ts, spinner.ts, help.ts, errors.ts (usage errors),
               converge.ts; scaffold.ts embeds
               scaffold/, `init`'s templates. `self upgrade` shells to
               installCommand and needs no repo, so it works under a
               min-tool-version refusal (which points at it)
  theme/       Tokyo Night / Day palettes, detectDarkTerminal, forcedDark
  tui/         the home screen; registers itself with app.registerScreen.
               homemodel.ts (ALL state + the domain-facing builders, no
               rendering), keys.ts (reducers, dialogs, toasts), lists.ts
               (each subject's list, filter), runs.ts (the run panel's
               lifecycle), inspect.ts, view.ts (layout + rendering),
               program.ts (the loop, keys/mouse, the screen dump), jobs.ts
               (background checks), renderer.ts (frames on the alternate
               screen), input.ts (the tty's bytes as keys, pastes, mouse),
               messages.ts and key.ts (messages, commands and key bindings)
    style/     the look: Charmtone themes, rows, dialogs, toasts, the busy
               clock; style.ts is Style (attributes, padding, borders,
               widths, joins, colour blends), its bytes pinned by
               testdata/golden.json
    term/      the run panel: one command in a PTY (Bun.Terminal), its
               screen kept by @xterm/headless
```

## Errors are one line

> **Decided.** `error: ...`, never a stack trace or a panic. Every refusal
> extends `model.Refusal`, and `src/loadout.ts` prints any error that reaches it
> that way (an OS error too), so a new failure type needs no new case. A test
> asserts that every refusal type extends it (`loader.test.ts`).

## One way to load manifests

> **Decided.** Product code loads them with `loader.loadRepo` (the lock,
> checked) and sees them through `forMachine` (its script variants picked);
> `AppContext.loadManifest` does both. `assemble.assembleWithoutFiles` and
> `coretest.manifestOf` are for tests only: they skip the `file:` checks, and
> everything else is the production path.

## Dependencies and encoding

- **bun, per package.json's `packageManager`** (CI and releases read it).
  The bun that builds a release is the bun that release's scripts run with:
  bumping it is a user-visible change. One runtime dependency,
  `@xterm/headless`; ask before adding another. No `Bun.spawn` outside
  core/exec and tui/term.
- **Every build is CommonJS with bytecode** (`--format=cjs --bytecode`,
  package.json's build, ci.yml, release.yml): JSC starts from precompiled
  bytecode instead of parsing the bundle, which takes a command's start
  from about 38 ms to 12, and `loadout bun <file>`'s to 6. So no top-level
  `await` anywhere under `src/` (CommonJS has none: the build fails), and
  no `import.meta` in loadout's own code (a file `loadout bun` runs is
  ESM as usual).
- **No build reads the current folder's `bunfig.toml` or `.env`**
  (`--no-compile-autoload-bunfig --no-compile-autoload-dotenv`, every build
  line): a standalone executable loads both by default, and loadout runs
  from any folder, a config repo's commands most of all. In a bun project
  its `bunfig.toml` `preload` would run first (and fail the command when it
  fails) and its `.env` would enter the command and everything it starts.
  Nothing in loadout reads either. Started as bun (`BUN_BE_BUN`, the
  wrapper) loadout is bun's CLI and reads both, as bun does.
- **Linux binaries link glibc** (bun's runtime does): no musl targets.
  macOS binaries come out of the cross-compile ad-hoc signed.
- **Outputs are byte-identical across versions**: the lock, state files,
  `.chezmoidata/loadout.json` and the partial are written field by field in
  one fixed order and format (model/codec.ts, json.ts, core/state/codec.ts:
  key order, defaults dropped, only JSON's required escapes, a `number`
  always written with a fraction or exponent: `1.0`), so a lock or state
  file an earlier loadout wrote decodes and re-encodes to the same bytes
  (the `testdata/` files) and a fleet mixing versions commits no noise.
  Keep it that way when adding a field. Help and usage errors keep one
  fixed layout too (help.ts, errors.ts).
- **The lock always says its format**: defaults are dropped, but
  `encodeLock` writes `format` always; without it an old binary couldn't
  refuse a newer lock by name.

## Conventions

Where JavaScript's defaults differ from what loadout's files and messages
need (sort order, whitespace, paths, OS error wording, nanosecond
timestamps), src carries its own helpers on purpose: the files every
loadout wrote stay byte-identical.

- **Plain data**: interfaces built with `newProgram({...})`,
  `newManifest`, … (unset fields empty), copied with spreads,
  never mutated once shared. Operations are functions taking the value
  first (`resolveInstall(m, p, k)`, `forMachine(m, h)`). An optional field
  is `undefined` when unset; arrays are always present, except
  `ScriptStep.modes` (undefined = default, `[]` = empty, refused).
- **Maps are JS `Map`s** (insertion order is the output's order); helpers
  in model/map.ts. Sort with `compareStrings`/`sortStrings` (model/stdlib.ts:
  UTF-8 byte order), never bare `.sort()`.
- **JSON**: `JSONValue` = null | boolean | string | `JSONNumber` (the
  literal) | array | `JSONObject` (a `Map`). `parseJSON` keeps key order and
  number literals (JSON.parse loses both); `prettyJSON` is the only writer
  of the lock, state and chezmoi files, and takes a JS number only as an
  integer (a float is `floatNumber(f)`, written `1.0`, `0.85`, `1.0E7`). `ObjWriter`/`ObjReader`
  (codec.ts) are the field-by-field codec for other files (core/state).
- **Files** go through `RepoFS` in model and assemble. OS errors are
  wrapped with `fileError(e, op?, path?)`: "open /x: permission denied",
  "read /x: is a directory". Warnings and `error: ` lines that carry one
  depend on it.
- **Refusals** extend `Refusal` and are thrown; a new refusal joins
  loader.test.ts's "every loadout failure reports as a clean one-liner"
  list.
- **Processes are async**: `capture(cmd): Promise<ExecResult>`,
  `inherit(cmd): Promise<number>`; the only rejection is
  `InterruptedByUser`. Anything that runs a command is async in turn; file
  work stays synchronous and throws. fakeexec:
  `newRunner().onCommand(line, exit(n), stdout(s), stderr(s))`,
  `received()`, `executed()`; a call is recorded when it is made, and an
  unregistered line exits 127.
- **Laziness**: AppContext computes layout, state store, parent root,
  parent store and configs on first use (a `Lazy` per value), and every
  later use gets that value or throws that error again; `reloadLayout()`
  drops them all at once.
- **`undefined` vs `[]`** stay apart where the API tells them apart:
  `InstallEngine.plan(requested)` (undefined = nothing asked),
  `ConfigEngine.edited(targets)` and `applyCommand(targets)` (undefined =
  every target, `[]` = none).
- **Regexes** from manifests (version, oracle) go through `compileRegex`: RE2
  syntax read as a JS RegExp, a leading `(?i)`/`(?s)`/`(?m)` as flags,
  `\A`/`\z` as anchors; one that doesn't compile matches nothing.
- **Timestamps** come from `platform.nowIso()` (9 fraction digits), never
  `new Date().toISOString()`.
- **The command line** is args.ts, no dependency: interspersed flags,
  `--`, `-abc`, `-f=v`, persistent flags, and usage errors as
  `Error: <message>` under the command's usage line. A command is `subcommand(name,
  commandHelp(…), args, run)` plus `boolFlag`/`stringFlag`/`stringsFlag`;
  a `passArgs` command (`loadout bun`) gets every argument after its name
  as it is. Writes go through `echo`/`echoErr` (spinner.ts), synchronous on
  fds 1 and 2.
- **The scaffolds, the SDKs and their types are text imports** (`import t
  from "…" with { type: "text" }`), inlined by `bun build --compile`.
  scaffold.test.ts checks scaffold.ts's table against the folder: a file
  added there is added to the table too. tsc checks the scaffolds' .ts
  files against the generated `src/compile/sdk/loadout.d.ts` (no `paths`),
  as a repo's editor does, and scaffold.test.ts type-checks each rendered
  scaffold on its own. bun's build warns about the child scaffolds'
  templated tsconfig.json (`{{.ParentImport}}/*`): harmless.
- **The SDKs' types are an @types package**: `node_modules/@types/loadout`
  (index.d.ts and a package.json), which TypeScript resolves for
  `import … from "loadout"` with no tsconfig entry, and which stays out of
  git with the rest of node_modules. compile and init write it, and so
  does every command that reads the repo's lock (`refreshTypes`, from
  `AppContext.layout`), only where it differs and never failing for it:
  after an upgrade or on a fresh clone, the first command puts this
  loadout's types there. A child's compile and commands write them into
  its parent's checkout too ([child repos](child-repos.md)).

## loadout is the bun

- **core/bun is the wrapper**: `wrapperDir()` writes `bun` (`#!/bin/sh` +
  `BUN_BE_BUN=1 exec '<process.execPath>' "$@"`, with `--preload
  <folder>/.preload.js` when it runs a file) and that preload into
  `$XDG_DATA_HOME/loadout/bin` (else `~/.local/share/loadout/bin`) when
  missing, not executable or different, through a temp file and a rename.
  `ensure()` is that folder, always. `AppContext.bunDir()` (once per
  process) feeds it to `frameOf`, which puts it first on PATH and sets
  `LOADOUT_BUN_DIR`; `model.shellLine` puts it ahead of a `addsToPath`
  folder.
- **The SDKs live only in the binary**: the preload registers
  `"loadout"` and `"loadout/script"` as virtual modules (`Bun.plugin`,
  `build.module(name, () => ({ contents, loader: "ts" }))`, the sources'
  text inlined in the preload), so every file the wrapper runs, a parent's
  included, imports the one module. A virtual module's stack frames name
  it (`loadout:61:20`), never a path: the SDK's `caller()` takes the first
  frame with a path. `import.meta.url` is `file:///loadout`, so the SDK
  never resolves anything against its own location, and `sourcesFrom`
  skips the two names (bun would look for an npm package). A repo holds
  no SDK code, and its types only in node_modules.
- **`$LOADOUT_BUN`** (a bun binary, for tests and developers): the
  wrapper, still what's on PATH, execs it instead of loadout, without
  `BUN_BE_BUN` and with the same preload; `ensure()` refuses one that isn't
  executable. The wrapper reads it when it runs, so one wrapper serves
  every loadout running at once.
- **compile runs loadout.ts in a child process**, the wrapper as bun
  (`bun run loadout.ts`, so the preload too), with a cleared environment
  plus that folder first on PATH and `$LOADOUT_BUN` when set: isolation and
  determinism, not in-process.
- **One bun**: every repo runs the bun this loadout was built with
  (`Bun.version`).
- **`loadout bun <file> [args…]` runs the file in this process**
  (core/bun/run.ts, from main.ts before the CLI loads): the SDKs registered
  as the preload registers them, `process.argv` and `Bun.main` set as bun
  sets them (`argv[0]` loadout's path, as bun's is bun's; the file's
  `import.meta.main` is true), package.json imports
  and tsconfig read from disk (every build passes
  `--compile-autoload-package-json --compile-autoload-tsconfig`; a
  standalone executable reads neither by default). It's what a config
  repo's [commands](configs.md#commands) run through (each shim's `exec
  '<loadout>' bun '<file>' "$@"`, or a file's own two-line `#!/bin/sh`
  header), so its cost is theirs: about 6 ms, against 50 through the CLI
  and the wrapper. Unlike bun, no `bunfig.toml` or `.env` (above). bun's
  first resolution still reads the current folder's `package.json` and
  `tsconfig.json` wherever the file is (the autoload flags), but never
  applies them to a file outside it (its imports and `paths` resolve from
  its own), and with `.env` autoloading off a malformed pair there prints
  nothing (t/42 checks both). Only
  `bun` first and a regular file second (the wrapper's own test) whose real
  path ends in `.ts`, `.mts`, `.cts`, `.js`, `.mjs` or `.cjs`, or has no
  extension: bun runs others its own way (a `.sh` with Bun Shell, a `.tsx`
  with the JSX runtime), which an import doesn't, so they and anything
  else (`bun -e`, `bun test`, `bun --watch x.ts`, a root option before
  `bun`) are the CLI's.
- **`loadout bun [args…]`** otherwise (cli/bun.ts) runs the wrapper (with
  `$LOADOUT_BUN` cleared: always loadout's own bun) with stdio inherited, exits with its code, and needs no
  repo.
- **`BUN_BE_BUN` must not reach what a script starts**: bun leaves it set,
  so loadout itself, or any bun-compiled executable a script runs, would
  act as bun. The preload (`delete process.env.BUN_BE_BUN`) drops it from
  `process.env` when bun runs a file (`bun x.ts`, a shebang, `bun run
  x.ts`), which covers Bun Shell, `node:child_process` and a `Bun.spawn`
  given `env: process.env`. A `Bun.spawn` without `env` still passes it
  on: bun gives it the environment the process started with, whatever was
  deleted since (`unsetenv` through ffi doesn't reach it either). Only a
  file `loadout bun <file>` runs in-process never has it. Not through
  `BUN_OPTIONS`: a `--preload` there makes every subcommand parse as `bun
  run` (`bun install` becomes "Script not found"). Other subcommands (`bun
  test`, `bun install`'s lifecycle scripts) still pass it on.


## loadout carries chezmoi

> **Decided.** chezmoi is part of the loadout binary, never looked up on
> PATH: a new machine needs only loadout, and every machine runs the one
> chezmoi version loadout was built and tested with (its output is parsed:
> `status` columns, `managed` JSON, known flags and commands). A chezmoi
> upgrade is a loadout release.

- **Pinned in `src/core/chezmoi/release.json`**: the version and each
  release asset's sha256 (from chezmoi's `checksums.txt`). A bump edits
  both; `fetch.ts` refuses an archive whose sha256 differs.
- **Embedded per target**: `bun run fetch-chezmoi [bun-target]` puts that
  target's binary at `build/chezmoi/chezmoi` (git-ignored; archives cached
  in `build/chezmoi/cache`), which `chezmoi.ts` imports `with { type:
  "file" }`, so bun embeds it. One fixed path, so every cross-build fetches
  its target's right before compiling it (ci.yml, release.yml).
  `postinstall` fetches this host's, so `bun install` is enough for the
  tests and tsc (`embedded.d.ts` types the import); a build fails when the
  file is missing.
- **Written once per version**: `ensure(folder)` writes
  `<folder>/.chezmoi-<version>` from the embedded file when it isn't there
  (temp file and rename), removing other versions' binaries, and a
  `chezmoi` wrapper (`#!/bin/sh`, `$LOADOUT_CHEZMOI` when set, else `exec
  '<binary>'`). The folder is the bun wrapper's, so manifest commands find
  that `chezmoi` first on PATH (`AppContext.bunDir()`).
- **loadout's own calls** (`ConfigEngine`, `loadout chezmoi`) run
  `bin(folder)`: the binary's absolute path (sudo's `secure_path` needn't
  have it), or `$LOADOUT_CHEZMOI` (the integration suite's stubs), refused
  when it isn't an executable. chezmoi's licence ships inside it: `chezmoi
  license`.
## The home screen's machinery

- **Its own renderer** (tui/renderer.ts): the alternate screen, changed
  rows only, synchronized output, the command's cursor. Rows are compared
  and written as strings, never re-parsed into cells: the busy spinner
  redraws twelve times a second, and the run panel must answer a
  command's terminal queries without delay (sudo reads a late reply as its
  password).
- **Width is the hot path**: `stringWidth`/`strip` (style/ansi.ts) skip
  segmentation for styled ASCII and symbol-only text; about 1.5 ms for a
  197×51 frame.
- **What a reducer asks of the engines is a promise** (explain, the
  configs' `edited`, the install plan): `later(m, value, then, failed)`
  finishes the reducer at once when the answer is already there (tests'
  fakes), else queues a command whose message the program applies.
- **State is replaced, never mutated in place**: sets are `Set`s,
  per-subject maps `Map`s (`withKeys`, `without`, `withValue`); a Dialog or
  Inspector is copied before it changes.
