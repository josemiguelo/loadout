# loadout is the bun: a `bun` wrapper (BUN_BE_BUN=1 exec <loadout>) in
# $XDG_DATA_HOME/loadout/bin, first on PATH for every manifest command and
# for compile's run of loadout.ts, ahead of a `provides … at` folder. It
# preloads the SDKs for a file. `loadout bun` is that bun; with $LOADOUT_BUN
# the wrapper execs that bun instead, preloading the same way.
# run-tests.sh leaves LOADOUT_BUN unset, so the suite runs this way throughout.

mkdir -p otherbin
printf '#!/bin/sh\necho "the other bun ran: $*"\n' > otherbin/bun
chmod +x otherbin/bun

ts_root repo <<TS
// Compile runs loadout.ts with loadout itself, whatever bun PATH holds.
if (process.execPath !== "$BIN") throw new Error("loadout.ts ran with " + process.execPath);

// A program whose provides folder holds a bun of its own, as brew's bin can.
const brewish = program("brewish", {
  installWith: [custom({ installCommand: "true", addsToPath: { brewish: "$PWD/otherbin" } })],
  versionCommand: "echo 1.0",
});

const hello = script("hello", { runCommand: runFile("hello.ts") });

const inline = script("inline", { runCommand: "bun inline.ts" });

const env = script("env", { runCommand: "echo \"bun dir=[\$LOADOUT_BUN_DIR]\"" });

machine("m1", { install: [brewish], run: [hello, inline, env] });
TS
# What a script starts is itself, not bun: BUN_BE_BUN doesn't reach it.
STARTS='console.log("it started " + require("node:child_process").execFileSync(process.execPath, ["--version"]).toString().trim())'
printf '#!/usr/bin/env bun\nconsole.log("hello ran with " + process.execPath + " as bun " + Bun.version)\n%s\n' "$STARTS" > repo/hello.ts
printf 'console.log("inline ran with " + process.execPath)\n%s\n' "$STARTS" > repo/inline.ts
PATH="$PWD/otherbin:$PATH" compile_repo repo
grep -q '"bun"' repo/loadout.lock.json && fail "the lock records no bun"
ok "compile runs loadout.ts with loadout itself as bun, even with another bun first on PATH"

VERSION=$("$BIN" bun --version) || fail "loadout bun --version: $VERSION"
echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || fail "loadout bun --version prints bun's version: $VERSION"
[ "$("$BIN" bun -e 'console.log(Bun.version)')" = "$VERSION" ] || fail "loadout bun is the bun it says it is"
ok "loadout bun --version prints the bun loadout was built with"

"$BIN" bun -e 'process.exit(3)' && fail "loadout bun passes the exit code through"
[ $? -eq 3 ] || fail "loadout bun exits with bun's code"
[ "$(echo piped | "$BIN" bun -e 'process.stdin.pipe(process.stdout)')" = "piped" ] || fail "loadout bun passes stdin and stdout through"
OUT=$("$BIN" bun --help) || fail "loadout bun --help: $OUT"
echo "$OUT" | grep -q "Usage: bun <command>" || fail "loadout bun --help is bun's help: $OUT"
OUT=$("$BIN" bun) || fail "loadout bun: $OUT"
echo "$OUT" | grep -q "Usage: loadout bun \[<args>\]" || fail "bare loadout bun is its own help: $OUT"
"$BIN" --help | grep -q "Run the bun built into loadout ($VERSION)" || fail "help lists loadout bun"
ok "loadout bun passes arguments, stdio and the exit code through, and has help of its own"

OUT=$("$BIN" --repo repo --machine m1 script run hello 2>&1) || fail "run hello: $OUT"
echo "$OUT" | grep -q "hello ran with $BIN as bun $VERSION" || fail "the script ran with loadout as bun, not the provides folder's: $OUT"
WRAPPER=$XDG_DATA_HOME/loadout/bin/bun
echo "$OUT" | grep -q "it started loadout version" || fail "the loadout a script started was loadout, not bun: $OUT"
[ -x "$WRAPPER" ] || fail "the wrapper is in XDG_DATA_HOME/loadout/bin"
grep -q "BUN_BE_BUN=1 exec '$BIN'" "$WRAPPER" || fail "the wrapper runs this loadout as bun: $(cat "$WRAPPER")"
ok "a #!/usr/bin/env bun script runs with loadout as bun, ahead of a provides folder"

OUT=$("$BIN" --repo repo --machine m1 script run inline env 2>&1) || fail "run inline env: $OUT"
echo "$OUT" | grep -q "inline ran with $BIN" || fail "an inline line finds loadout's bun first on PATH: $OUT"
echo "$OUT" | grep -q "it started loadout version" || fail "the loadout an inline bun started was loadout, not bun: $OUT"
echo "$OUT" | grep -q "bun dir=\[$XDG_DATA_HOME/loadout/bin\]" || fail "LOADOUT_BUN_DIR is the wrapper's folder: $OUT"
OUT=$("$BIN" bun repo/inline.ts) || fail "loadout bun inline.ts: $OUT"
echo "$OUT" | grep -q "it started loadout version" || fail "the loadout a file run by loadout bun started was loadout: $OUT"
ok "an inline command finds loadout's bun first on PATH"

# loadout bun <file> runs the file in loadout's own process, as bun would:
# the SDKs, package.json imports and tsconfig, argv and import.meta.main as
# bun sets them (a link named by its real path), the exit code, and nothing
# it starts gets BUN_BE_BUN, not even a Bun.spawn without env.
mkdir -p cmd/lib cmd/bin
printf '{ "imports": { "#greet": "./lib/greet.ts" } }\n' > cmd/package.json
printf 'export const greet = (who: string): string => "hi " + who;\n' > cmd/lib/greet.ts
cat > cmd/bin/hello.ts <<'TSEOF'
#!/bin/sh
// 2>/dev/null; exec "$LOADOUT_BIN" bun "$0" "$@"
import { greet } from "#greet";
import { isOnPath } from "loadout/script";
const child = Bun.spawnSync(["sh", "-c", "echo ${BUN_BE_BUN-unset}"]).stdout.toString().trim();
console.log(greet("there"), typeof isOnPath, import.meta.main, process.argv.slice(1).join("|"), "child=" + child);
process.exitCode = 7;
TSEOF
chmod +x cmd/bin/hello.ts
ln -s "$PWD/cmd/bin/hello.ts" linked-hello
CODE=0; OUT=$(LOADOUT_BIN="$BIN" ./linked-hello "a b" c) || CODE=$?
[ $CODE -eq 7 ] || fail "the file's exit code passes through: $CODE"
[ "$OUT" = "hi there function true $(pwd -P)/cmd/bin/hello.ts|a b|c child=unset" ] || fail "the file ran in-process as bun runs it: $OUT"
ok "loadout bun <file> runs the file as bun would, through a link, starting nothing as bun"

printf 'throw new Error("boom")\n' > cmd/throws.ts
OUT=$("$BIN" bun cmd/throws.ts 2>&1) && fail "a file that throws exits 0"
echo "$OUT" | grep -q "error: boom" || fail "bun reports the file's throw: $OUT"
ok "loadout bun <file> reports a throw from the file and exits 1"

printf 'console.log(process.argv[0] === process.execPath, process.argv[0])\n' > cmd/argv0.ts
OUT=$("$BIN" bun cmd/argv0.ts) || fail "loadout bun argv0.ts: $OUT"
[ "$OUT" = "true $("$BIN" bun -e 'console.log(process.argv[0])')" ] || fail "argv[0] is loadout's path, as bun's is bun's: $OUT"
ok "loadout bun <file> sets process.argv[0] to its own path, as bun does"

printf 'echo "sh: $1"\n' > cmd/x.sh
OUT=$("$BIN" bun cmd/x.sh arg 2>&1) || fail "loadout bun x.sh: $OUT"
[ "$OUT" = "sh: arg" ] || fail "a .sh runs as bun runs it, not imported in-process: $OUT"
ok "loadout bun runs a file that isn't a script (a .sh) as bun does"

# A bun project's bunfig.toml and .env in the current folder reach neither
# loadout nor a file it runs.
mkdir -p proj
printf 'preload = ["./setup.ts"]\n' > proj/bunfig.toml
printf 'console.log("preloaded")\n' > proj/setup.ts
printf 'MYVAR=x\n' > proj/.env
printf 'console.log("MYVAR=" + (process.env.MYVAR ?? "unset"))\n' > cmd/env.ts
OUT=$(cd proj && "$BIN" bun ../cmd/env.ts 2>&1) || fail "loadout bun from a bun project: $OUT"
[ "$OUT" = "MYVAR=unset" ] || fail "loadout bun <file> reads no bunfig.toml or .env from the current folder: $OUT"
OUT=$(cd proj && "$BIN" --help 2>&1) || fail "loadout --help from a bun project: $OUT"
echo "$OUT" | grep -q preloaded && fail "the CLI runs no bunfig.toml preload from the current folder: $OUT"
ok "neither loadout nor a file loadout bun runs reads bunfig.toml or .env from the current folder"

# The current folder's package.json and tsconfig.json aren't the file's: a
# malformed pair there makes bun warn, loadout bun <file> says nothing. The
# file's own (package.json imports, tsconfig paths) still resolve, and the
# file sees the caller's folder.
mkdir -p broken
printf '{ not json\n' > broken/package.json
printf '{ "compilerOptions": { "paths": 5 }, oops\n' > broken/tsconfig.json
printf '{ "compilerOptions": { "paths": { "@lib/*": ["./lib/*"] } } }\n' > cmd/tsconfig.json
cat > cmd/own.ts <<'TSEOF'
import { greet } from "#greet";
import { greet as again } from "@lib/greet.ts";
console.log(greet("a"), again("b"), process.cwd());
TSEOF
ERR=$(cd broken && "$BIN" bun ../cmd/own.ts 2>&1 >../own.out) || fail "loadout bun from a folder with a malformed package.json and tsconfig.json: $ERR"
[ -z "$ERR" ] || fail "loadout bun <file> reads no package.json or tsconfig.json from the current folder: $ERR"
[ "$(cat own.out)" = "hi a hi b $(cd broken && pwd -P)" ] || fail "the file's own imports and paths resolve, from the caller's folder: $(cat own.out)"
cp cmd/own.ts broken/own.ts
ERR=$(cd broken && "$BIN" bun own.ts 2>&1 >/dev/null) && fail "a file in the folder with a malformed package.json imports through it: $ERR"
ok "loadout bun <file> reads no package.json or tsconfig.json from the current folder, only the file's own"

printf '#!/bin/sh\necho stale\n' > "$WRAPPER"
"$BIN" --repo repo --machine m1 script run hello >/dev/null 2>&1 || fail "run with a stale wrapper"
grep -q "BUN_BE_BUN=1 exec '$BIN'" "$WRAPPER" || fail "a wrapper that differs is rewritten: $(cat "$WRAPPER")"
ok "a wrapper for another loadout is rewritten"

OUT=$(LOADOUT_BUN="$PWD/otherbin/bun" "$BIN" --repo repo --machine m1 script run hello env 2>&1) || fail "run with LOADOUT_BUN: $OUT"
echo "$OUT" | grep -qF "the other bun ran: --preload $XDG_DATA_HOME/loadout/bin/.preload.js hello.ts" ||
    fail "LOADOUT_BUN runs the scripts, through the wrapper's preload: $OUT"
echo "$OUT" | grep -q "bun dir=\[$XDG_DATA_HOME/loadout/bin\]" || fail "with LOADOUT_BUN, the wrapper's folder is still LOADOUT_BUN_DIR: $OUT"
mkdir -p logbin
printf '#!/bin/sh\necho "ran[$BUN_BE_BUN] $*" >> "%s/logbin/log"\nBUN_BE_BUN=1 exec "%s" "$@"\n' "$PWD" "$BIN" > logbin/bun
chmod +x logbin/bun
sed -i.bak '/process.execPath !==/d' repo/root.loadout.ts && rm repo/root.loadout.ts.bak
OUT=$(LOADOUT_BUN="$PWD/logbin/bun" "$BIN" --repo repo repo compile 2>&1) || fail "compile with LOADOUT_BUN: $OUT"
grep -qxF "ran[] run --preload $XDG_DATA_HOME/loadout/bin/.preload.js loadout.ts" logbin/log ||
    fail "compile ran loadout.ts with LOADOUT_BUN, through the wrapper's preload, without BUN_BE_BUN: $(cat logbin/log)"
OUT=$(LOADOUT_BUN="$PWD/nope" "$BIN" --repo repo --machine m1 script run hello 2>&1) && fail "a LOADOUT_BUN that isn't there runs: $OUT"
echo "$OUT" | grep -q "error: LOADOUT_BUN=$PWD/nope isn't an executable bun" || fail "the refusal names it: $OUT"
[ "$(LOADOUT_BUN="$PWD/otherbin/bun" "$BIN" bun --version)" = "$VERSION" ] || fail "loadout bun is loadout's own bun, whatever LOADOUT_BUN says"
ok "LOADOUT_BUN overrides loadout's bun, for compile and scripts"

repo_opt repo/loadout.ts 'colour: "blue"'
OUT=$("$BIN" --repo repo repo compile 2>&1) && fail "a repo with an unknown setting compiles: $OUT"
echo "$OUT" | grep -q "error: loadout.ts:[0-9]*,[0-9]*: repo has no setting 'colour' (its settings: name, stateFolder, dotfiles, minLoadoutVersion, data, parent)" ||
    fail "the refusal names the setting and lists the real ones: $OUT"
ok "compile refuses a repo setting that doesn't exist"
