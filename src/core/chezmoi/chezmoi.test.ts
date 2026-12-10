import { afterEach, beforeEach, expect, test } from "bun:test";
import { existsSync, mkdtempSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { bin, binaryName, binVar, ensure, version, wrapper } from "./chezmoi.ts";
import release from "./release.json";

const saved = process.env[binVar];
let folder: string;

beforeEach(() => {
  folder = mkdtempSync(tmpdir() + "/loadout-chezmoi-") + "/bin";
  delete process.env[binVar];
});

afterEach(() => {
  if (saved === undefined) delete process.env[binVar];
  else process.env[binVar] = saved;
});

const run = async (file: string, ...args: string[]) => {
  const proc = Bun.spawn([file, ...args], { stdout: "pipe", env: { ...process.env } });
  return (await new Response(proc.stdout).text()).trim();
};

test("version is release.json's, and the binary is named by it", () => {
  expect(version).toBe(release.version);
  expect(binaryName).toBe(".chezmoi-" + release.version);
});

test("ensure writes the carried chezmoi and its wrapper, which run that version", async () => {
  const binary = ensure(folder);
  expect(binary).toBe(folder + "/" + binaryName);
  expect(statSync(binary).mode & 0o777).toBe(0o755);
  expect(await run(binary, "--version")).toContain("chezmoi version v" + version + ",");
  expect(readFileSync(folder + "/chezmoi", "utf8")).toBe(wrapper(binary));
  expect(await run(folder + "/chezmoi", "--version")).toContain("chezmoi version v" + version + ",");
  expect(readdirSync(folder).sort()).toEqual([binaryName, "chezmoi"].sort());
});

test("ensure leaves a binary that's there alone, and removes other versions'", () => {
  ensure(folder);
  const before = statSync(folder + "/" + binaryName).mtimeMs;
  writeFileSync(folder + "/.chezmoi-0.0.1", "old", { mode: 0o755 });
  ensure(folder);
  expect(statSync(folder + "/" + binaryName).mtimeMs).toBe(before);
  expect(existsSync(folder + "/.chezmoi-0.0.1")).toBe(true);
  // A missing binary is written again, and then the old one goes.
  Bun.spawnSync(["rm", folder + "/" + binaryName]);
  ensure(folder);
  expect(existsSync(folder + "/.chezmoi-0.0.1")).toBe(false);
});

test("the wrapper runs the binary, quoted, or $LOADOUT_CHEZMOI", async () => {
  expect(wrapper("/d/it's/.chezmoi-1")).toBe(
    "#!/bin/sh\n" + 'if [ -n "$LOADOUT_CHEZMOI" ]; then exec "$LOADOUT_CHEZMOI" "$@"; fi\n' + "exec '/d/it'\\''s/.chezmoi-1' \"$@\"\n",
  );
  ensure(folder);
  const stub = folder + "/../stub";
  writeFileSync(stub, '#!/bin/sh\necho stub "$@"\n', { mode: 0o755 });
  process.env[binVar] = stub;
  expect(await run(folder + "/chezmoi", "a", "b c")).toBe("stub a b c");
});

test("bin is $LOADOUT_CHEZMOI when set, refused when it isn't an executable, else the carried one", () => {
  expect(bin(folder)).toBe(folder + "/" + binaryName);
  const stub = folder + "/../stub";
  writeFileSync(stub, "#!/bin/sh\n", { mode: 0o755 });
  process.env[binVar] = stub;
  expect(bin(folder)).toBe(stub);
  process.env[binVar] = folder + "/../missing";
  expect(() => bin(folder)).toThrow("LOADOUT_CHEZMOI=" + folder + "/../missing isn't an executable chezmoi");
});
