// mainCheckout is the script SDK's mainCheckoutPath (loadout/script) for a
// folder, worked out from git's own files instead of git commands: builds
// are planned synchronously, by every command, and a shim must never point
// into a feature worktree, which dies once the feature merges.

import * as fs from "node:fs";
import * as path from "node:path";

/**
 * mainCheckout is dir (absolute, canonical) in its repo's main checkout: the
 * folder holding the repo's .git, or in a bare repo the worktree of the
 * branch its HEAD names (the default branch). undefined when dir isn't in a
 * git repo, or the repo has no main checkout (a bare repo whose default
 * branch isn't checked out, a detached HEAD, a submodule).
 */
export function mainCheckout(dir: string): string | undefined {
  const top = gitTop(dir);
  if (top === undefined) return undefined;
  const dotGit = path.join(top, ".git");
  let main: string | undefined;
  if (fs.statSync(dotGit).isDirectory()) main = top;
  else {
    const gitDir = gitdirOf(dotGit, top);
    if (gitDir === undefined) return undefined;
    const commonFile = read(path.join(gitDir, "commondir"));
    const common = commonFile === undefined ? gitDir : path.resolve(gitDir, commonFile.trim());
    main = path.basename(common) === ".git" ? path.dirname(common) : bareMain(common);
  }
  if (main === undefined) return undefined;
  try {
    return fs.realpathSync(main) + dir.slice(top.length);
  } catch {
    return undefined;
  }
}

/** gitTop is the nearest folder from dir up that holds a .git (a folder or a worktree's file). */
function gitTop(dir: string): string | undefined {
  for (let d = dir; ; d = path.dirname(d)) {
    try {
      fs.statSync(path.join(d, ".git"));
      return d;
    } catch {
      // Not here.
    }
    if (path.dirname(d) === d) return undefined;
  }
}

/** gitdirOf is the git dir a `.git` file (`gitdir: <path>`) names, resolved from base. */
function gitdirOf(file: string, base: string): string | undefined {
  const m = /^gitdir: (.+)$/m.exec(read(file) ?? "");
  return m === null ? undefined : path.resolve(base, m[1]!.trim());
}

/** bareMain is the worktree of a bare repo's default branch (its HEAD's), or undefined. */
function bareMain(common: string): string | undefined {
  if (!isBare(read(path.join(common, "config")) ?? "")) return undefined;
  const head = read(path.join(common, "HEAD"))?.trim();
  if (head === undefined || !head.startsWith("ref: ")) return undefined;
  let names: string[];
  try {
    names = fs.readdirSync(path.join(common, "worktrees")).sort();
  } catch {
    return undefined;
  }
  for (const name of names) {
    const admin = path.join(common, "worktrees", name);
    if (read(path.join(admin, "HEAD"))?.trim() !== head) continue;
    // gitdir is the worktree's .git file: absolute, or relative to admin (worktree.useRelativePaths).
    const gitFile = read(path.join(admin, "gitdir"))?.trim();
    if (gitFile !== undefined && gitFile !== "") return path.dirname(path.resolve(admin, gitFile));
  }
  return undefined;
}

/** isBare says whether a git config file sets core.bare. */
function isBare(config: string): boolean {
  let section = "";
  for (const raw of config.split("\n")) {
    const line = raw.trim();
    const s = /^\[\s*([A-Za-z0-9.-]+)\s*\]$/.exec(line);
    if (s !== null) section = s[1]!.toLowerCase();
    else if (section === "core") {
      const m = /^bare\s*=\s*(\S+)$/i.exec(line);
      if (m !== null) return ["true", "yes", "on", "1"].includes(m[1]!.toLowerCase());
    }
  }
  return false;
}

function read(file: string): string | undefined {
  try {
    return fs.readFileSync(file, "utf8");
  } catch {
    return undefined;
  }
}
