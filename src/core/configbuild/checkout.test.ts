import { afterEach, expect, test } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { mainCheckout } from "./checkout.ts";

// git's own files, as git writes them, without running git.
const roots: string[] = [];
afterEach(() => {
  for (const r of roots.splice(0)) fs.rmSync(r, { recursive: true, force: true });
});

function tree(files: Record<string, string>): string {
  const root = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "checkout-")));
  roots.push(root);
  for (const [p, text] of Object.entries(files)) {
    fs.mkdirSync(path.dirname(path.join(root, p)), { recursive: true });
    fs.writeFileSync(path.join(root, p), text.replaceAll("$ROOT", root));
  }
  return root;
}

test("a clone is its own main checkout, a folder in it the same folder", () => {
  const root = tree({ "clone/.git/HEAD": "ref: refs/heads/main\n", "clone/sub/x": "" });
  expect(mainCheckout(root + "/clone")).toBe(root + "/clone");
  expect(mainCheckout(root + "/clone/sub")).toBe(root + "/clone/sub");
});

test("a clone's linked worktree points at the clone", () => {
  const root = tree({
    "clone/.git/HEAD": "ref: refs/heads/main\n",
    "clone/.git/worktrees/feat/commondir": "../..\n",
    "clone/.git/worktrees/feat/HEAD": "ref: refs/heads/feat\n",
    "feat/.git": "gitdir: $ROOT/clone/.git/worktrees/feat\n",
  });
  expect(mainCheckout(root + "/feat")).toBe(root + "/clone");
});

test("a bare repo's worktree points at the worktree of the bare repo's HEAD branch", () => {
  const bare = {
    "repo.git/HEAD": "ref: refs/heads/master\n",
    "repo.git/config": "[core]\n\trepositoryformatversion = 0\n\tbare = true\n",
    "repo.git/worktrees/feat/commondir": "../..\n",
    "repo.git/worktrees/feat/HEAD": "ref: refs/heads/feat\n",
    "repo.git/worktrees/feat/gitdir": "$ROOT/wt/feat/.git\n",
    "wt/feat/.git": "gitdir: ../../repo.git/worktrees/feat\n",
  };
  const root = tree({
    ...bare,
    "repo.git/worktrees/master/commondir": "../..\n",
    "repo.git/worktrees/master/HEAD": "ref: refs/heads/master\n",
    // A relative gitdir (worktree.useRelativePaths).
    "repo.git/worktrees/master/gitdir": "../../../wt/master/.git\n",
    "wt/master/.git": "gitdir: $ROOT/repo.git/worktrees/master\n",
  });
  expect(mainCheckout(root + "/wt/feat")).toBe(root + "/wt/master");
  expect(mainCheckout(root + "/wt/master")).toBe(root + "/wt/master");
  // The default branch checked out nowhere: no main checkout.
  expect(mainCheckout(tree(bare) + "/wt/feat")).toBeUndefined();
});

test("outside git, or in a repo that's neither a clone nor bare, there's no main checkout", () => {
  const root = tree({
    "plain/x": "",
    "odd.git/HEAD": "ref: refs/heads/main\n",
    "odd.git/config": "[core]\n\tbare = false\n",
    "sub/.git": "gitdir: $ROOT/odd.git\n",
  });
  expect(mainCheckout(root + "/plain")).toBeUndefined();
  expect(mainCheckout(root + "/sub")).toBeUndefined();
});
