// configbuild builds chezmoi's sources from a repo's tool folders
// (`repo({ dotfiles: { tools, home, root, from } })`, docs/agents/configs.md): every
// folder tools matches is a tool, named after its folder; its `home/` is
// chezmoi source rooted at $HOME and goes into the home build, its `root/`
// chezmoi source rooted at / and goes into the root build, and `from` (an
// authored chezmoi tree) is merged into the home build as it stands.
//
// A build is real folders and relative symlinks to the files it's built
// from: chezmoi follows a symlinked file but not a symlinked folder. Each
// part's `.chezmoiignore` and `.chezmoiremove` are joined into one file.
// The root build links the templates' data written into the home build, so
// a template reads the same machine on both sides. Builds are derived, never
// committed (a repo ignores them): compile writes them, and so does every
// command that reads the repo (refreshBuilds), as it writes the SDKs' types.
// A child repo builds its parent's tool folders into its own
// .loadout-parent/, since nothing but the SDK types writes under the parent
// (docs/agents/child-repos.md).
//
// A repo's commands (`dotfiles: { commands: { files, into } }`) are shims
// in the home build: a small sh script per command file, a real file
// loadout writes (never a symlink), at `into`, that runs the file with
// `loadout bun` from the repo's main checkout. A file at a shim's path is
// loadout's when it is a shim for that command (shimCommand): it keeps the
// loadout it names while that is an executable file (shimLoadout), so a
// dev build run against a checkout doesn't take its shims over; one whose
// loadout is gone, or one not executable, is behind and rewritten; anything
// else there is chezmoi's write, never overwritten.
//
// chezmoi commands that write their source (re-add, merge, chattr, forget,
// add) write into a build: a symlink becomes a file, is renamed or removed,
// or a file appears. drift() tells those apart from a build that's just
// behind its tool folders; `loadout chezmoi` carries them over (snapshot()).

import * as fs from "node:fs";
import * as path from "node:path";
import { mainCheckout } from "./checkout.ts";
import {
  chezmoiDataFiles,
  chezmoiDataPath,
  chezmoiPartialPath,
  globMatches,
  type Manifest,
  ManifestException,
  newRepoLayout,
  type RepoLayout,
  sortStrings,
} from "../../model/index.ts";

/** Entry is one path in a build: a folder, a symlink to a repo file, or a joined file. */
export type Entry =
  | { kind: "dir" }
  | { kind: "link"; source: string; generated: boolean }
  | { kind: "joined"; text: string }
  | { kind: "shim"; command: string; source: string; text: string };

/** Build is one chezmoi source to write: out is its folder; paths are relative to it. */
export interface Build {
  side: "home" | "root";
  out: string;
  entries: Map<string, Entry>;
  /** keep is what compile writes into the build itself (the templates' data): never touched here. */
  keep: string[];
}

/** Tool is one tool folder: its name, its folder, and which of home/ and root/ it has. */
export interface Tool {
  name: string;
  dir: string;
  home: boolean;
  root: boolean;
}

/** Plan is both builds for a repo, its tools, and what compile warns about. */
export interface Plan {
  home: Build;
  root: Build | undefined;
  tools: Tool[];
  warnings: string[];
  /** parts is every folder a build is made from (each tool's home/ and root/, and from): carryOver never removes one. */
  parts: string[];
  /** commands is the repo's commands, by name, each a shim in the home build. */
  commands: Command[];
}

/** Command is one of a repo's commands: its name, its file (repo-relative), where it lands, and its shim's path in the home build. */
export interface Command {
  name: string;
  source: string;
  target: string;
  path: string;
}

/** keepsOwn is what loadout writes into a home build itself: no tool may have it. */
const keepsOwn = [".chezmoidata/loadout.json", ".chezmoitemplates/loadout/machine"];

/** joined is the special files each part may have, joined into one per build. */
const joined = [".chezmoiignore", ".chezmoiremove"];

/** Outs is where a plan's builds go, relative to the repo built from (a child's builds of its parent's folders: `../child/.loadout-parent/home`). */
export interface Outs {
  home: string;
  root?: string;
}

/** parentBuilds is the folder, in a child repo, its parent's builds go in. */
export const parentBuilds = ".loadout-parent";

/**
 * planBuild is what compile builds for layout in the repo at root, into
 * layout's folders or outs; undefined when layout has no tool folders.
 * self is the loadout a new shim runs, and one whose loadout is gone.
 * Throws a ManifestException.
 */
export function planBuild(root: string, layout: RepoLayout, outs?: Outs, self: string = process.execPath): Plan | undefined {
  const build = layout.build;
  if (build === undefined || layout.configs === undefined) return undefined;
  const homeOut = outs?.home ?? layout.configs;
  const rootOut = outs !== undefined ? outs.root : layout.rootConfigs;
  const problems: string[] = [];
  const warnings: string[] = [];
  const tools: Tool[] = [];
  const others: string[] = [];
  for (const dir of globDirs(root, build.tools)) {
    const name = path.posix.basename(dir);
    const home = isDir(root, dir + "/home");
    const rootDir = isDir(root, dir + "/root");
    const other = tools.find((t) => t.name === name);
    if (other !== undefined) problems.push("tools " + other.dir + " and " + dir + " share the name " + name);
    tools.push({ name, dir, home, root: rootDir });
    for (const e of fs.readdirSync(path.join(root, dir), { withFileTypes: true })) {
      if (e.isDirectory() && !e.name.startsWith(".") && e.name !== "home" && e.name !== "root") {
        others.push(dir + "/" + e.name);
      }
    }
  }
  const from = build.from;
  if (from !== undefined) {
    for (const t of tools) {
      if (inside(t.dir, from) || inside(from, t.dir)) problems.push("tool " + t.dir + " overlaps from " + from + ": keep the tool folders apart from it");
    }
    if (!isDir(root, from)) problems.push("from " + from + " is not a folder");
  }
  const roots = tools.filter((t) => t.root);
  if (roots.length > 0 && layout.rootConfigs === undefined) {
    problems.push("tool " + roots[0]!.name + " has root/, and dotfiles has no root to build it into");
  }
  const folderProblems = problems.length;
  const files = build.commands === undefined ? [] : commandFiles(root, build.commands.files, problems, warnings);
  // A folder holding commands is what it's for.
  for (const o of others) {
    if (!files.some((f) => f.source.startsWith(o + "/"))) warnings.push(o + " is in a tool folder but isn't home/ or root/");
  }
  // Folders that can't be built stop here. A file that can't be a command is left out and the rest are planned, so the refusal names what they clash with too.
  if (folderProblems > 0) throw unbuildable(problems);
  // A shim runs the file from the main checkout: a feature worktree's copy dies with the worktree.
  const main = files.length > 0 ? mainCheckout(path.resolve(root)) : undefined;
  const shims = files.map(({ name, source }) => {
    const inMain = main === undefined ? undefined : path.join(main, source);
    const file = inMain !== undefined && isFile(inMain) ? inMain : path.resolve(root, source);
    return { name, source, file };
  });

  const compiled = [chezmoiDataPath(""), chezmoiPartialPath("")].map((p) => p.replace(/^\//, ""));
  const homeParts: Part[] = [];
  if (from !== undefined) homeParts.push({ label: from, dir: from, skip: compiled });
  for (const t of tools) if (t.home) homeParts.push({ label: t.name, dir: t.dir + "/home", skip: [] });
  const commands: Command[] = [];
  const into = build.commands?.into ?? "";
  const home = plan(root, "home", homeOut, homeParts, compiled, new Map(), undefined, problems, { into, shims, self, out: commands });
  let rootBuild: Build | undefined;
  if (rootOut !== undefined) {
    const links = new Map(compiled.map((c) => [c, homeOut + "/" + c]));
    const parts = roots.map((t) => ({ label: t.name, dir: t.dir + "/root", skip: [] }));
    rootBuild = plan(root, "root", rootOut, parts, [], links, (target) => (/^(home|Users)(\/|$)/.test(target) ? "is in a home: it goes in home/" : undefined), problems);
  }
  if (problems.length > 0) throw unbuildable(problems);
  const parts = [...homeParts.map((pt) => pt.dir), ...roots.map((t) => t.dir + "/root")];
  return { home, root: rootBuild, tools, warnings, parts, commands };
}

/** unbuildable is the refusal of a build with problems, each named. */
function unbuildable(problems: readonly string[]): ManifestException {
  return new ManifestException(listed("dotfiles can't be built", problems));
}

/** listed is one item as it is, several under header, one per line, as loadout lists them. */
function listed(header: string, items: readonly string[]): string {
  return items.length === 1 ? items[0]! : header + ":" + items.map((i) => "\n  - " + i).join("");
}

/** nameRule is what a command's name may be: something every shell and chezmoi carry as it is. */
const nameRule = /^[A-Za-z0-9][A-Za-z0-9._+-]*$/;

/**
 * commandFiles is the files the commands' glob matches, each with its
 * command's name, path-sorted. What can't be a command (not a regular file,
 * a name nothing carries, two files for one name) is a problem; a glob that
 * matches nothing a warning.
 */
function commandFiles(root: string, glob: string, problems: string[], warnings: string[]): { name: string; source: string }[] {
  const found: { name: string; source: string }[] = [];
  const pattern = glob.split("/");
  const walk = (rel: string) => {
    let names: string[];
    try {
      names = sortStrings(fs.readdirSync(path.join(root, rel)));
    } catch {
      return;
    }
    for (const name of names) {
      if (name === ".git" || name === "node_modules") continue;
      const r = rel === "" ? name : rel + "/" + name;
      const st = fs.lstatSync(path.join(root, r));
      if (globMatches(glob, r)) {
        if (!st.isFile()) {
          problems.push("command " + r + " (commands' files " + glob + ") isn't a regular file");
          continue;
        }
        const dot = name.lastIndexOf(".");
        const command = dot > 0 ? name.slice(0, dot) : name;
        if (!nameRule.test(command)) {
          problems.push("command " + r + " is named '" + command + "', and a command's name is letters, digits and . _ + -, starting with a letter or digit");
          continue;
        }
        if (/[\n\r]/.test(r)) {
          problems.push("command " + JSON.stringify(r) + " has a line break in its path");
          continue;
        }
        const other = found.find((f) => f.name === command);
        if (other !== undefined) problems.push("commands " + other.source + " and " + r + " share the name " + command);
        else found.push({ name: command, source: r });
      } else if (st.isDirectory() && couldHold(pattern, r.split("/"))) walk(r);
    }
  };
  walk("");
  if (found.length === 0 && problems.length === 0) warnings.push("commands' files " + glob + " match no file");
  return found;
}

/** couldHold says whether a path under the folder p could match pattern (its segments). */
function couldHold(pattern: string[], p: string[]): boolean {
  if (p.length === 0) return true;
  if (pattern.length === 0) return false;
  if (pattern[0] === "**") return true;
  return globMatches(pattern[0]!, p[0]!) && couldHold(pattern.slice(1), p.slice(1));
}

/** shimHead is the line after `#!/bin/sh` that marks a shim as loadout's, for command from source. */
function shimHead(command: string, source: string): string {
  return "# Written by loadout for the command " + command + " from " + source + "; don't edit.";
}

/** shimText is command's shim: loadout runs file (absolute) with `loadout bun`, passing every argument on. */
export function shimText(command: string, source: string, loadout: string, file: string): string {
  return "#!/bin/sh\n" + shimHead(command, source) + "\nexec " + quote(loadout) + " bun " + quote(file) + ' "$@"\n';
}

const shimPattern = /^#!\/bin\/sh\n# Written by loadout for the command ([A-Za-z0-9._+-]+) from [^\n]+; don't edit\.\nexec '((?:[^']|'\\'')*)' bun '(?:[^']|'\\'')*' "\$@"\n$/;

/**
 * shimCommand is the command text is loadout's shim for (any loadout's, to
 * any file), or undefined when it isn't one: what chezmoi wrote, or the
 * user did.
 */
export function shimCommand(text: string): string | undefined {
  return shimPattern.exec(text)?.[1];
}

/** shimLoadout is the loadout a shim for command runs, or undefined when text isn't one. */
export function shimLoadout(text: string, command: string): string | undefined {
  const m = shimPattern.exec(text);
  return m?.[1] === command ? m[2]!.replaceAll(`'\\''`, "'") : undefined;
}

/**
 * loadoutOf is the loadout command's shim at full runs: the one the shim
 * there names while that is an executable file (an upgrade in place keeps
 * it), else self (a new shim, or its loadout moved or gone).
 */
function loadoutOf(full: string, command: string, self: string): string {
  let named: string | undefined;
  try {
    named = shimLoadout(fs.readFileSync(full, "utf8"), command);
  } catch {
    return self;
  }
  return named !== undefined && isExecutableFile(named) ? named : self;
}

function isExecutableFile(full: string): boolean {
  try {
    if (!fs.statSync(full).isFile()) return false;
    fs.accessSync(full, fs.constants.X_OK);
    return true;
  } catch {
    return false;
  }
}

/**
 * sourceName is the chezmoi source name of the executable file command:
 * `executable_<command>`, with literal_ before a name chezmoi would read as
 * a prefix and .literal after one it would read as a suffix.
 */
export function sourceName(command: string): string {
  const prefix = command.startsWith("dot_") || command.startsWith("literal_") ? "literal_" : "";
  const suffix = command.endsWith(".tmpl") || command.endsWith(".literal") ? ".literal" : "";
  return "executable_" + prefix + command + suffix;
}

/** dirSourceName is the plain chezmoi source name of a folder that lands as name (`.local` → `dot_local`). */
export function dirSourceName(name: string): string {
  if (name.startsWith(".")) return "dot_" + name.slice(1);
  return targetName(name, true) === name ? name : "literal_" + name;
}

/** quote is s as one sh word. */
function quote(s: string): string {
  return "'" + s.replaceAll("'", `'\\''`) + "'";
}

/** Shims is a home build's commands to plan: the folder they land in, each command's file (absolute), the loadout a new shim runs, and where the planned commands go. */
interface Shims {
  into: string;
  shims: { name: string; source: string; file: string }[];
  self: string;
  out: Command[];
}

interface Part {
  label: string;
  dir: string;
  skip: string[];
}

function plan(
  root: string,
  side: "home" | "root",
  out: string,
  parts: Part[],
  keep: string[],
  links: Map<string, string>,
  refuse: ((target: string) => string | undefined) | undefined,
  problems: string[],
  commands?: Shims,
): Build {
  const entries = new Map<string, Entry>();
  const owner = new Map<string, string>();
  const targets = new Map<string, { path: string; label: string }>();
  const joinedText = new Map<string, string[]>();
  const walk = (part: Part, rel: string, target: string) => {
    for (const name of sortStrings(fs.readdirSync(path.join(root, part.dir, rel)))) {
      const relPath = rel === "" ? name : rel + "/" + name;
      if (!chezmoiReads(name) || part.skip.includes(relPath)) continue;
      const src = part.dir + "/" + relPath;
      let stat: fs.Stats;
      try {
        stat = fs.statSync(path.join(root, src));
      } catch {
        problems.push(src + " is a symlink to nothing");
        continue;
      }
      if (part.label !== part.dir && keepsOwn.includes(relPath)) {
        problems.push(src + " is loadout's own (the templates' data): rename it");
        continue;
      }
      if (rel === "" && joined.includes(name)) {
        const list = joinedText.get(name) ?? [];
        list.push("# " + src + "\n" + fs.readFileSync(path.join(root, src), "utf8").replace(/\n?$/, "\n"));
        joinedText.set(name, list);
        continue;
      }
      const tPath = (target === "" ? "" : target + "/") + targetName(name, stat.isDirectory());
      const why = name.startsWith(".chezmoi") ? undefined : refuse?.(tPath);
      if (why !== undefined) {
        problems.push(part.label + ": /" + tPath + " " + why);
        continue;
      }
      const claim = targets.get(tPath);
      if (claim !== undefined && claim.path !== relPath) {
        problems.push(display(side, tPath) + " is " + claim.path + " in " + claim.label + " and " + relPath + " in " + part.label);
        continue;
      }
      targets.set(tPath, { path: relPath, label: part.label });
      const prev = entries.get(relPath);
      if (stat.isDirectory()) {
        if (prev !== undefined && prev.kind !== "dir") problems.push(relPath + " is a file in " + owner.get(relPath) + " and a folder in " + part.label);
        entries.set(relPath, { kind: "dir" });
        owner.set(relPath, part.label);
        walk(part, relPath, tPath);
      } else if (prev !== undefined) {
        problems.push((name.startsWith(".chezmoi") ? relPath : display(side, tPath)) + " is in both " + owner.get(relPath) + " and " + part.label + (name.startsWith(".chezmoi") ? ": one tool keeps it" : ""));
      } else {
        entries.set(relPath, { kind: "link", source: src, generated: false });
        owner.set(relPath, part.label);
      }
    }
  };
  for (const p of parts) walk(p, "", "");
  if (commands !== undefined && commands.shims.length > 0) {
    // into's folders under the names the build already has for them (one per target, or it's refused above), else plain ones.
    let rel = "";
    let target = "";
    let fits = true;
    for (const seg of commands.into.split("/")) {
      target = target === "" ? seg : target + "/" + seg;
      const claim = targets.get(target);
      if (claim === undefined) {
        rel = rel === "" ? dirSourceName(seg) : rel + "/" + dirSourceName(seg);
        targets.set(target, { path: rel, label: "commands" });
        entries.set(rel, { kind: "dir" });
      } else if (entries.get(claim.path)?.kind !== "dir") {
        problems.push(display(side, target) + " is " + claim.path + " in " + claim.label + ", and the commands go into " + display(side, commands.into));
        fits = false;
        break;
      } else rel = claim.path;
    }
    for (const shim of fits ? commands.shims : []) {
      const tPath = commands.into + "/" + shim.name;
      const claim = targets.get(tPath);
      if (claim !== undefined) {
        problems.push(display(side, tPath) + " is " + claim.path + " in " + claim.label + " and the command " + shim.source);
        continue;
      }
      const relPath = rel + "/" + sourceName(shim.name);
      targets.set(tPath, { path: relPath, label: "the command " + shim.source });
      const text = shimText(shim.name, shim.source, loadoutOf(path.join(root, out, relPath), shim.name, commands.self), shim.file);
      entries.set(relPath, { kind: "shim", command: shim.name, source: shim.source, text });
      commands.out.push({ name: shim.name, source: shim.source, target: display(side, tPath), path: relPath });
    }
  }
  for (const k of keep) parentsOf(k, entries);
  for (const [p, source] of links) {
    parentsOf(p, entries);
    entries.set(p, { kind: "link", source, generated: true });
  }
  for (const [name, list] of joinedText) {
    entries.set(name, { kind: "joined", text: "# Written by loadout repo compile from these; don't edit.\n" + list.join("\n") });
  }
  return { side, out, entries, keep };
}

/**
 * parentPlan is a child repo's build of its parent's tool folders, into the
 * child's .loadout-parent/; undefined when the parent has none. root is
 * the parent's checkout, childRoot the child's.
 */
export function parentPlan(manifest: Manifest, root: string, childRoot: string): Plan | undefined {
  const p = manifest.layout.parent;
  if (p === undefined || p.build === undefined || root === "") return undefined;
  const there = path.relative(root, childRoot) + "/" + parentBuilds;
  const layout = newRepoLayout({ state: p.state, configs: p.configs, rootConfigs: p.rootConfigs, build: p.build });
  return planBuild(root, layout, { home: there + "/home", root: p.rootConfigs !== undefined ? there + "/root" : undefined });
}

/**
 * refreshBuilds brings a repo's builds (and, in a child, its builds of the
 * parent's folders) up to date with their tool folders, with the
 * templates' data in each home build: every command that reads the repo
 * does, so chezmoi never reads a stale one. A build holding what a chezmoi
 * command wrote is left as it is (the load refuses it, naming the way
 * out). Best effort: what can't be planned or written is the load's to
 * report.
 */
export function refreshBuilds(repoRoot: string, manifest: Manifest, parentRoot: string): void {
  const jobs: [string, Plan | undefined][] = [];
  try {
    jobs.push([repoRoot, planBuild(repoRoot, manifest.layout)]);
  } catch {
    // The load says what's wrong.
  }
  try {
    jobs.push([parentRoot, parentPlan(manifest, parentRoot, repoRoot)]);
  } catch {
    // The load says what's wrong.
  }
  for (const [root, plan] of jobs) {
    if (plan === undefined) continue;
    try {
      const d = drift(root, plan);
      if (d.writes.length > 0 || d.commands.length > 0 || d.strays.length > 0) continue;
      writeBuild(root, plan);
      for (const [p, text] of chezmoiDataFiles(manifest, plan.home.out)) writeChanged(path.join(root, p), text);
    } catch {
      // A checkout that can't be written: the load says what's behind.
    }
  }
}

function writeChanged(target: string, text: string): void {
  try {
    if (fs.readFileSync(target, "utf8") === text) return;
  } catch {
    // Not there yet.
  }
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.writeFileSync(target, text);
}

/** writeBuild brings every build in p to what it plans, keeping what compile writes into it. */
export function writeBuild(root: string, p: Plan): void {
  for (const b of [p.home, p.root]) {
    if (b === undefined) continue;
    const have = current(root, b);
    for (const rel of [...have.keys()].reverse()) {
      if (!fits(root, b, rel, have.get(rel)!)) {
        const full = path.join(root, b.out, rel);
        if (have.get(rel)!.kind === "dir") {
          if (fs.readdirSync(full).length === 0) fs.rmdirSync(full);
        } else fs.unlinkSync(full);
      }
    }
    fs.mkdirSync(path.join(root, b.out), { recursive: true });
    for (const [rel, e] of b.entries) {
      const full = path.join(root, b.out, rel);
      if (e.kind === "dir") fs.mkdirSync(full, { recursive: true });
      else if (!exists(full)) {
        fs.mkdirSync(path.dirname(full), { recursive: true });
        if (e.kind === "link") fs.symlinkSync(linkText(root, b, rel, e.source), full);
        else if (e.kind === "shim") {
          fs.writeFileSync(full, e.text, { mode: 0o755 });
          fs.chmodSync(full, 0o755);
        } else fs.writeFileSync(full, e.text);
      }
    }
  }
}

/** Write is a file chezmoi wrote into a build where a symlink belongs: build and source repo-relative, target as the user names it. */
export interface Write {
  build: string;
  source: string;
  target: string;
}

/** CommandWrite is a file chezmoi wrote into a build where loadout keeps a command's shim: build and source repo-relative. */
export interface CommandWrite {
  build: string;
  command: string;
  source: string;
}

/** Drift is how builds differ from their plan: chezmoi's writes (over a tool's file, over a command's shim), files from no tool, and what's merely behind. */
export interface Drift {
  writes: Write[];
  commands: CommandWrite[];
  strays: string[];
  stale: string[];
}

/** drift is how p's builds differ from what writeBuild would make them. */
export function drift(root: string, p: Plan): Drift {
  const out: Drift = { writes: [], commands: [], strays: [], stale: [] };
  for (const b of [p.home, p.root]) {
    if (b === undefined) continue;
    const have = current(root, b);
    for (const [rel, h] of have) {
      const e = b.entries.get(rel);
      if (h.kind === "file" && e?.kind === "link" && !e.generated) {
        out.writes.push({ build: b.out + "/" + rel, source: e.source, target: targetOf(b, rel) });
      } else if (h.kind === "file" && e?.kind === "shim" && shimCommand(readText(root, b, rel)) !== e.command) {
        // A shim for this command is behind, never chezmoi's: anything else there is.
        out.commands.push({ build: b.out + "/" + rel, command: e.command, source: e.source });
      } else if (h.kind === "file" && e === undefined && !joined.includes(rel) && !leftoverShim(root, b, rel)) {
        // A joined file no part has any more is compile's leftover, not a stray; so is a shim no command has.
        out.strays.push(b.out + "/" + rel);
      } else if (!fits(root, b, rel, h)) {
        out.stale.push(b.out + "/" + rel);
      }
    }
    for (const rel of b.entries.keys()) if (!have.has(rel)) out.stale.push(b.out + "/" + rel);
  }
  return out;
}

/** driftMessage is what a load or compile says about d, undefined when there's nothing to say. */
export function driftMessage(d: Drift): string | undefined {
  if (d.writes.length > 0) {
    const w = d.writes[0]!;
    const more = d.writes.length > 1 ? " (and " + (d.writes.length - 1) + " more)" : "";
    return (
      "chezmoi wrote " + w.build + more + ", not " + w.source + " — keep it with `loadout chezmoi re-add " + w.target + "` " +
      "(or copy it over " + w.source + "), or drop it by deleting " + w.build
    );
  }
  if (d.strays.length > 0) {
    return (
      d.strays[0] + " is from no tool (chezmoi add writes there) — add it again with `loadout chezmoi add --tool <tool> …`, " +
      "move it into a tool's home/ or root/, or delete it"
    );
  }
  if (d.commands.length === 1) {
    const c = d.commands[0]!;
    return "chezmoi wrote " + c.build + ", where loadout keeps the command " + c.command + " — drop it by deleting " + c.build + " (the command is " + c.source + ": change that)";
  }
  if (d.commands.length > 1) {
    return listed(
      "chezmoi wrote " + d.commands.length + " files where loadout keeps commands — drop them by deleting them (each command is its file in the repo: change that)",
      d.commands.map((c) => c.build + ": the command " + c.command + ", from " + c.source),
    );
  }
  if (d.stale.length > 0) return d.stale[0] + " doesn't match the tool folders — run: loadout repo compile";
  return undefined;
}

/** Snapshot is what a build holds: per path, a folder, a file, or a symlink and what it points to (repo-relative). */
export type Snapshot = Map<string, { kind: "dir" } | { kind: "file" } | { kind: "link"; source: string }>;

/** snapshot is what the build at out (repo-relative) holds now, compile's own files aside. */
export function snapshot(root: string, b: Build): Snapshot {
  const out: Snapshot = new Map();
  for (const [rel, h] of current(root, b)) {
    if (h.kind === "link") out.set(rel, { kind: "link", source: path.relative(root, path.resolve(root, b.out, path.dirname(rel), h.text)) });
    else out.set(rel, { kind: h.kind });
  }
  return out;
}

/** Carried is what carryOver did, as lines for the user, and the files it couldn't place (from no tool). */
export interface Carried {
  done: string[];
  homeless: string[];
}

/**
 * carryOver brings what a chezmoi command did to p's builds over to the
 * tool folders: loadout writes authored files only for a command the user ran
 * (docs/agents/runs.md#intent-and-observation). before is each
 * build's snapshot from before the command. A symlink turned file is the
 * tool file's new content (re-add, merge, an editor that replaces files),
 * also when chezmoi wrote it before this command (a plain `chezmoi
 * re-add`); a symlink renamed is the tool file renamed (chattr, a folder's
 * too); one gone is the tool file deleted (forget); a new file goes into
 * tool's folder (add). Every change is worked out before any is made: a
 * new file with no tool to go to leaves everything as it is (homeless).
 * Folders a rename or deletion empties in a tool folder are removed, or
 * they'd still be chezmoi source. The caller rebuilds afterwards.
 */
export function carryOver(root: string, p: Plan, before: ReadonlyMap<"home" | "root", Snapshot>, tool: string | undefined): Carried {
  type Change = { kind: "write" | "move" | "delete" | "add"; from: string; to: string; say: string };
  const changes: Change[] = [];
  const homeless: string[] = [];
  const owner = tool === undefined ? undefined : p.tools.find((t) => t.name === tool);
  if (tool !== undefined && owner === undefined) throw new ManifestException("no tool folder " + tool);
  for (const b of [p.home, p.root]) {
    if (b === undefined) continue;
    const was = before.get(b.side) ?? new Map();
    const now = snapshot(root, b);
    const nowSources = new Map<string, string>();
    for (const [rel, e] of now) if (e.kind === "link") nowSources.set(e.source, rel);
    for (const [rel, e] of now) {
      const planned = b.entries.get(rel);
      if (e.kind !== "file") continue;
      if (planned?.kind === "link" && !planned.generated) {
        changes.push({ kind: "write", from: b.out + "/" + rel, to: planned.source, say: targetOf(b, rel) + " → " + planned.source });
      } else if (planned === undefined && !joined.includes(rel) && !leftoverShim(root, b, rel)) {
        if (owner === undefined) homeless.push(b.out + "/" + rel);
        else {
          const to = owner.dir + "/" + b.side + "/" + rel;
          changes.push({ kind: "add", from: b.out + "/" + rel, to, say: targetOf(b, rel) + " → " + to });
        }
      }
    }
    for (const [rel, e] of was) {
      if (e.kind !== "link") continue;
      const n = now.get(rel);
      if (n?.kind === "file" || (n?.kind === "link" && n.source === e.source)) continue;
      const movedTo = nowSources.get(e.source);
      if (movedTo !== undefined && movedTo !== rel) {
        const partRoot = e.source.slice(0, e.source.length - rel.length - 1);
        const to = partRoot + "/" + movedTo;
        changes.push({ kind: "move", from: e.source, to, say: e.source + " → " + to });
      } else if (n === undefined) {
        changes.push({ kind: "delete", from: e.source, to: "", say: "removed " + e.source });
      }
    }
  }
  if (homeless.length > 0) return { done: [], homeless };
  const emptied = new Set<string>();
  for (const c of changes) {
    const from = path.join(root, c.from);
    const to = path.join(root, c.to);
    if (c.kind === "write") fs.copyFileSync(from, to);
    else if (c.kind === "delete") fs.rmSync(from, { force: true });
    else {
      fs.mkdirSync(path.dirname(to), { recursive: true });
      fs.renameSync(from, to);
    }
    if (c.kind === "move" || c.kind === "delete") emptied.add(path.dirname(c.from));
  }
  // Folders left empty in a tool folder, up to its home/ or root/ (or from).
  for (const start of emptied) {
    for (let d = start; ; d = path.posix.dirname(d)) {
      if (p.parts.includes(d) || d === "." || !p.parts.some((pt) => d.startsWith(pt + "/")) || !fs.existsSync(path.join(root, d))) break;
      if (fs.readdirSync(path.join(root, d)).length > 0) break;
      fs.rmdirSync(path.join(root, d));
    }
  }
  return { done: changes.map((c) => c.say), homeless: [] };
}

/** targetOf is where a build path lands, as the user names it: `~/.zshrc`, `/etc/x`. */
export function targetOf(b: Build, rel: string): string {
  return display(b.side, rel.split("/").map((seg, i, all) => targetName(seg, i < all.length - 1)).join("/"));
}

function display(side: "home" | "root", target: string): string {
  return (side === "home" ? "~/" : "/") + target;
}

type Have = { kind: "dir" } | { kind: "file" } | { kind: "link"; text: string };

function current(root: string, b: Build): Map<string, Have> {
  const have = new Map<string, Have>();
  const base = path.join(root, b.out);
  if (!exists(base)) return have;
  const walk = (rel: string) => {
    for (const name of sortStrings(fs.readdirSync(path.join(base, rel)))) {
      const r = rel === "" ? name : rel + "/" + name;
      if (b.keep.includes(r)) continue;
      const st = fs.lstatSync(path.join(base, r));
      if (st.isSymbolicLink()) have.set(r, { kind: "link", text: fs.readlinkSync(path.join(base, r)) });
      else if (st.isDirectory()) {
        have.set(r, { kind: "dir" });
        walk(r);
      } else have.set(r, { kind: "file" });
    }
  };
  walk("");
  return have;
}

function fits(root: string, b: Build, rel: string, h: Have): boolean {
  const e = b.entries.get(rel);
  if (e === undefined) return false;
  if (e.kind === "dir") return h.kind === "dir";
  if (e.kind === "link") return h.kind === "link" && h.text === linkText(root, b, rel, e.source);
  if (h.kind !== "file" || readText(root, b, rel) !== e.text) return false;
  return e.kind !== "shim" || (fs.statSync(path.join(root, b.out, rel)).mode & 0o111) !== 0;
}

function readText(root: string, b: Build, rel: string): string {
  return fs.readFileSync(path.join(root, b.out, rel), "utf8");
}

/** leftoverShim says whether the build's file at rel is a shim for a command no longer there: the refresh removes it. */
function leftoverShim(root: string, b: Build, rel: string): boolean {
  if (b.side !== "home") return false;
  const command = shimCommand(readText(root, b, rel));
  return command !== undefined && targetName(path.posix.basename(rel), false) === command;
}

/**
 * commandClash is the commands of a child repo's that land where its
 * parent's do, as a refusal's text naming each; undefined when there's
 * none. Either plan may be undefined.
 */
export function commandClash(child: Plan | undefined, parent: Plan | undefined, parentName: string): string | undefined {
  const clashes: string[] = [];
  for (const c of child?.commands ?? []) {
    const p = parent?.commands.find((x) => x.target === c.target);
    if (p !== undefined) clashes.push(c.target + " is the command " + c.source + " here and " + p.source + " in parent " + parentName);
  }
  return clashes.length === 0 ? undefined : listed("commands here and in parent " + parentName + " land on the same files", clashes);
}

/** linkText is a build symlink's target: relative, both ends resolved in the repo at root (a child's build of its parent's folders is outside it). */
function linkText(root: string, b: Build, rel: string, source: string): string {
  return path.relative(path.dirname(path.resolve(root, b.out, rel)), path.resolve(root, source));
}

function parentsOf(p: string, entries: Map<string, Entry>): void {
  for (let d = path.posix.dirname(p); d !== "."; d = path.posix.dirname(d)) if (!entries.has(d)) entries.set(d, { kind: "dir" });
}

/** chezmoiReads says whether chezmoi reads an entry so named: its own dot entries only (a manifest and .loadout/ stay out). */
function chezmoiReads(name: string): boolean {
  return !name.startsWith(".") || name.startsWith(".chezmoi");
}

/**
 * targetName is the name a source entry lands as, as chezmoi parses it
 * (internal/chezmoi/attr.go): a folder's remove_, external_, exact_,
 * private_, readonly_, each at most once in that order, then dot_ or
 * literal_; a file's create_, remove_, run_ (once_/onchange_, then
 * before_/after_), symlink_ or modify_, or else encrypted_, private_,
 * readonly_, empty_, executable_, each with the prefixes it takes, in
 * order; then dot_ or literal_, and a .literal or else .tmpl suffix taken
 * off. An encrypted file keeps its suffix: it goes only with an encryption
 * set in chezmoi's config, which loadout doesn't read.
 */
export function targetName(name: string, isDirectory: boolean): string {
  let n = name;
  const take = (prefix: string) => {
    if (!n.startsWith(prefix)) return false;
    n = n.slice(prefix.length);
    return true;
  };
  const inOrder = (...prefixes: string[]) => {
    for (const p of prefixes) take(p);
  };
  if (isDirectory) inOrder("remove_", "external_", "exact_", "private_", "readonly_");
  else if (take("create_")) inOrder("encrypted_", "private_", "readonly_", "empty_", "executable_");
  else if (take("remove_")) {
    // A file to remove: no other attributes.
  } else if (take("run_")) {
    if (!take("once_")) take("onchange_");
    if (!take("before_")) take("after_");
  } else if (take("symlink_")) {
    // A symlink: no other attributes.
  } else if (take("modify_")) inOrder("encrypted_", "private_", "readonly_", "executable_");
  else inOrder("encrypted_", "private_", "readonly_", "empty_", "executable_");
  if (n.startsWith("dot_")) n = "." + n.slice(4);
  else take("literal_");
  if (!isDirectory) {
    if (n.endsWith(".literal")) n = n.slice(0, -".literal".length);
    else if (n.endsWith(".tmpl")) n = n.slice(0, -".tmpl".length);
  }
  return n;
}

/** globDirs is the repo folders pattern matches, path-sorted (`.git` and `node_modules` never entered). */
export function globDirs(root: string, pattern: string): string[] {
  const segments = pattern.split("/");
  const deep = segments.includes("**");
  const out: string[] = [];
  const walk = (rel: string, depth: number) => {
    if (!deep && depth >= segments.length) return;
    let names: fs.Dirent[];
    try {
      names = fs.readdirSync(path.join(root, rel), { withFileTypes: true });
    } catch {
      return;
    }
    for (const e of names) {
      if (!e.isDirectory() || e.name === ".git" || e.name === "node_modules") continue;
      const r = rel === "" ? e.name : rel + "/" + e.name;
      if (globMatches(pattern, r)) out.push(r);
      walk(r, depth + 1);
    }
  };
  walk("", 0);
  return sortStrings(out);
}

function inside(child: string, parent: string): boolean {
  return child === parent || child.startsWith(parent + "/");
}

function isFile(full: string): boolean {
  try {
    return fs.statSync(full).isFile();
  } catch {
    return false;
  }
}

function isDir(root: string, rel: string): boolean {
  try {
    return fs.statSync(path.join(root, rel)).isDirectory();
  } catch {
    return false;
  }
}

function exists(full: string): boolean {
  try {
    fs.lstatSync(full);
    return true;
  } catch {
    return false;
  }
}
