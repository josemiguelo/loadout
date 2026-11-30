# AGENTS.md — loadout

`loadout` is one executable, TypeScript compiled by bun (`src/`, bun inside, so it is also its own bun), that sets up unix-like machines from a shared git "config repo" and tracks installed versions across them. Users declare installers, programs (install variants over those installers) and scripts in TypeScript manifests (`loadout.ts`, importing the SDK built into loadout as `"loadout"`, typed by the `node_modules/@types/loadout` loadout writes into the repo); each machine picks its variants and scripts. `loadout repo compile` runs them with loadout itself as bun and turns them into the committed `loadout.lock.json`, which every other command reads. A CLI plus ONE full-screen terminal UI, the home screen (bare `loadout`), which runs every action as the matching subcommand and owns no domain logic.

## Build, run, test

```sh
bun install --frozen-lockfile                        # deps (@xterm/headless; types, typescript)
bun run build                                        # build/loadout, this host's executable (sdk-types first)
bun run sdk-types                                    # src/compile/sdk/loadout.d.ts from the SDK sources
bunx tsc --noEmit -p .                               # types
bun test src                                         # unit tests (<name>.test.ts beside the code)
./integration/run-tests.sh [path-to-binary] [pattern] # black-box suite; builds nothing, default build/loadout
```

Cross-compile a release target: `bun build --compile --minify --target=bun-<linux-x64-baseline|linux-arm64|darwin-arm64|darwin-x64> src/main.ts --outfile <path>`. The bun version is package.json's `packageManager`.

All suites pass before work is called done. Manual target: the user's live config repo (`$LOADOUT_REPO`, `~/.local/share/chezmoi`). `machine status`, `machine diff` and `--dry-run` against it are fine; installing or removing packages or pushing git needs the user's OK. Opening the home screen writes the machine's state file there.

## Decisions

A **Decided** block in `docs/agents/` is an explicit user decision: don't revert it or "improve" it away, and change what it says only with the user's OK, in the same change. Read the topic's doc before changing what it covers.

## More, when the task needs it

- Declaring and resolving machines, scripts and installers, how commands run: `docs/agents/declarations.md`.
- Observing, execution order, state files, upgrading and versions: `docs/agents/runs.md`.
- Dotfiles through chezmoi: `docs/agents/configs.md`. Child repos: `docs/agents/child-repos.md`.
- Errors, loading manifests, module layout and dependency direction, byte-identical outputs, TypeScript conventions, loadout as bun: `docs/agents/architecture.md`.
- The TypeScript manifests: the SDK, compile, its warnings, gotchas and house style: `docs/agents/typescript.md`.
- CLI presentation (theme, terminal queries, boxed tables, spinner, the converge pipeline): `docs/agents/cli-output.md`.
- The home screen, and driving it without a human: `docs/agents/home-screen.md`.
- Unit, integration and PTY test conventions: `docs/agents/testing.md`.
- CI, releases, the version line and `install.sh`: `docs/agents/release.md`.
- Declaring a program in a config repo: `docs/agents/manifest-recipe.md`.

## Writing this knowledge down

Update this knowledge in the same change that makes it true. Add an entry only when it stops a future agent from reverting a deliberate decision (a **Decided** block) or rediscovering a costly failure; everything else belongs in the commit message. Put it in the file of its topic, the decision and its reason in a **Decided** block above how it works, state what is true now, and write a past incident as the rule it produced. Style everywhere (comments, docs, README, wiki): succinct, direct, present tense, no important detail dropped.

## Working agreements

- **Everything works on Linux AND macOS** (the user runs both), the TypeScript and the shell, here and in config repos. macOS ships BSD tools: no `\|` in a BRE (`sed -nE` with `|`); `cat -A`, bare `sed -i`, `timeout` and GNU `readlink -f` are absent or differ; `script` takes its arguments the other way round. BSD failures tend to be silent. Test here and reason about the other platform before claiming done.
- **The manifest language is the SDK** (`src/compile/sdk/loadout.sdk.ts`): a new or changed setting is a typed field there, documented in its doc comment (that's the user's completion and hover, through the generated `src/compile/sdk/loadout.d.ts`: `bun run sdk-types`), desugared into the draft exactly as the lock reads it, and caught where it's declared when it's a mistake (`fail()`: one line, the file, line and column). Test it end to end in the integration suite (a TS fixture, `compile_repo`). Details in `docs/agents/typescript.md`.
- **Close your tmux test windows**: a real-terminal check is `tmux new-window -d -n ldtest` + `send-keys` + `capture-pane`, then `tmux kill-window -t ldtest`.
- After any phase or feature, end with a **"Try it"** section: exact commands, binary path, expected output.
- **Docs split**: README is the front door (concept, command table, quickstart, links); the GitHub wiki holds the guides, cloned at `../loadout.wiki`, a separate repo with its own commits. A change isn't done until the wiki, README and these files have been re-read against it: grep them for the screen text, keys and output the change touches. The wiki links into josemiguelo/.dotfiles, so renames there can break it.
- **Wiki voice**: friendly, direct, concise, for a user getting work done; an example wherever one fits. Reasons true only because of how loadout is built belong here, not there.
- **User-visible strings speak to the user**: say what to do or what happened, never why the implementation needs it ("a step needs your sudo password", not "sudo's cache is cold"). Cache, stamp, mechanism, oracle, transaction are contributor words.
- The user prefers explicit over implicit at every design fork: no auto-detection, no fallbacks, no heuristics; errors over guesses. A question ("is this ok?") means assess first and propose, don't jump to code.
