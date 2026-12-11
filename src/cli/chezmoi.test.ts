import { afterAll, expect, test } from "bun:test";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { targetPath } from "./chezmoi.ts";

// A home reached through a symlink, as macOS's /var is /private/var: the
// working directory comes resolved, $HOME as written.
const tmp = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), "loadout-target-")));
const real = path.join(tmp, "real-home");
const home = path.join(tmp, "home");
fs.mkdirSync(path.join(real, ".config"), { recursive: true });
fs.symlinkSync(real, home);
afterAll(() => fs.rmSync(tmp, { recursive: true, force: true }));

test("a target argument is a full path: ~ under $HOME, a relative one from the working directory", () => {
  expect(targetPath("~", "/anywhere", home)).toBe(home);
  expect(targetPath("~/.zshrc", "/anywhere", home)).toBe(path.join(home, ".zshrc"));
  expect(targetPath("udev", "/etc", home)).toBe("/etc/udev");
  expect(targetPath("/etc/udev", "/anywhere", home)).toBe("/etc/udev");
});

test("a path under $HOME's real path is put back under $HOME as written", () => {
  expect(targetPath("zsh", path.join(real, ".config"), home)).toBe(path.join(home, ".config", "zsh"));
  expect(targetPath(".", real, home)).toBe(home);
  expect(targetPath(path.join(real, ".zshrc"), "/anywhere", home)).toBe(path.join(home, ".zshrc"));
  // A sibling whose name starts like the real home's isn't under it.
  expect(targetPath(real + "-other", "/anywhere", home)).toBe(real + "-other");
});

test("a $HOME that's no symlink, or isn't there, changes nothing", () => {
  expect(targetPath("zsh", path.join(real, ".config"), real)).toBe(path.join(real, ".config", "zsh"));
  expect(targetPath("x", "/etc", path.join(tmp, "missing"))).toBe("/etc/x");
  expect(targetPath("x", "/etc", "")).toBe("/etc/x");
});
