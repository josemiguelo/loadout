import { expect, test } from "bun:test";
import { mkdtempSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { fileToRun } from "./run.ts";

const dir = mkdtempSync(tmpdir() + "/loadout-run-");
const file = dir + "/x.ts";
writeFileSync(file, "");
symlinkSync(file, dir + "/link");
for (const name of ["x.mts", "x.cts", "x.js", "x.mjs", "x.cjs", "noext", "x.sh", "x.tsx", "x.json", "upper.TS"]) writeFileSync(dir + "/" + name, "");
symlinkSync(dir + "/x.sh", dir + "/shlink.ts");
symlinkSync(dir + "/x.ts", dir + "/tslink.sh");

test("bun and a regular file is a file to run, linked or not", () => {
  expect(fileToRun(["bun", file])).toBe(file);
  expect(fileToRun(["bun", file, "-v", "--", "a"])).toBe(file);
  expect(fileToRun(["bun", dir + "/link"])).toBe(dir + "/link");
});

test("a script's extensions, or none, run in-process; a link's are its real path's", () => {
  for (const name of ["x.mts", "x.cts", "x.js", "x.mjs", "x.cjs", "noext", "tslink.sh"]) expect(fileToRun(["bun", dir + "/" + name])).toBe(dir + "/" + name);
  for (const name of ["x.sh", "x.tsx", "x.json", "upper.TS", "shlink.ts"]) expect(fileToRun(["bun", dir + "/" + name])).toBeUndefined();
});

test("anything else is the CLI's", () => {
  expect(fileToRun(["bun"])).toBeUndefined();
  expect(fileToRun(["bun", "--watch", file])).toBeUndefined();
  expect(fileToRun(["bun", "-e", "1"])).toBeUndefined();
  expect(fileToRun(["bun", "test"])).toBeUndefined();
  expect(fileToRun(["bun", dir])).toBeUndefined();
  expect(fileToRun(["bun", dir + "/missing.ts"])).toBeUndefined();
  expect(fileToRun(["--repo", "r", "bun", file])).toBeUndefined();
  expect(fileToRun(["script", file])).toBeUndefined();
});
