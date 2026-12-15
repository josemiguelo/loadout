# Child repos

How a private repo builds on a public one.

## Child repos

> **Decided.** One level, one parent, which knows none of its children. A name
> both declare is an error. Nothing a command run on a child does writes under
> the parent: the child is private, the parent public. One exception: the SDK
> types (`node_modules/@types/loadout`), which compile and every command that
> reads the child write into the parent's checkout too. git ignores them and
> they're loadout's own text, the same in every repo, so nothing of the child
> reaches the parent; without them, the parent's checkout on a machine whose
> loadout is the child has no types for its editor.

A private repo
names a public one in its `loadout.ts`, `repo({ parent: { name, path }
})` (`~/…`, absolute, or relative to the child), and its manifests
import the parent's installers, programs, scripts, profiles and data
schema from the parent's checkout (tsconfig's `"parent/*"` alias, which
`init --parent` writes), typed like its own. Any number of children can share a parent.
- **Compile** (compile/compile.ts): compile refuses a parent that
  has no lock, whose lock is stale (its sources' hash differs), that is
  itself a child, or whose manifests aren't TypeScript. It runs the
  parent's loadout.ts as a parent (`LOADOUT_AS_PARENT`: every origin
  `parent:`) and the child's, whose SDK records only declarations in
  the child's own files (what it imports from the parent are
  references; the parent's modules import the same SDK module, whose
  state is on `globalThis`: one set of variants),
  and merges them (`assemble.draftOver`): the
  parent's machines, meta and layout stay out; a name both declare, a
  machine in both and a child data schema are errors; the floor is the higher `minLoadoutVersion`. A parent's mistakes are reported prefixed
  `parent <name>: `. Unused and transitional warnings are the child's
  own declarations' only.
- **Lock**: `layout.parent` (name, path as written, state, configs,
  sources, hash of the parent's manifests); a parent declaration's origin
  is `parent:<folder>` (`Origin`), its `file` values `$LOADOUT_PARENT/…`
  (a parent's installer that takes them runs in the child). A repo
  without a parent writes exactly what it did. A parent edit the child
  hasn't compiled is refused at load like a stale lock, and a missing
  parent by name and path.
- **Runtime**: commands [run as any other](declarations.md#how-commands-run); configs are two chezmoi
  sources, the parent's then the child's (`ConfigEngine`). A parent
  with tool folders (`layout.parent.build`) has no committed build to
  read, so the child builds the parent's tool folders into its own
  `.loadout-parent/home` and `/root` (ignored, refreshed as its own
  builds are), and its scripts' `LOADOUT_CONFIGS` points there. The
  parent's [commands](configs.md#commands) go into that build too, run
  from the parent's checkout; a child command where a parent's lands is
  refused. Units span
  both, a target both manage is `unknown` and refused by `config apply`, and
  chezmoi runs with `LOADOUT_REPO` (the child) and `LOADOUT_MACHINE` so
  the parent's partial finds the child's machine. `diff` and the fleet
  row are the parent's machines and the child's (the parent's state
  read-only). `sync` pulls the parent, never commits or pushes it, and
  when the parent's manifests changed compiles the child and commits its
  lock with the state.
- **Privacy** is enforced (compile's and the state store's `writeIfChanged` assert the
  child root, except `refreshTypes` on the parent's; the parent's `StateStore` is
  read-only; its git only pulls). `integration/t/110-parent-repo.sh` checksums
  the parent, its types aside, around every command, and checks the types
  are there. A child's machine name against the parent's repo (the wrong
  `--repo`) is refused before it writes (`runs.md`, "State files"). `init --parent <path> [--name n]` scaffolds a
  child.
