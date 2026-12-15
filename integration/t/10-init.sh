# init scaffolding, compile, and what a scaffolded repo already knows.

OUT=$("$BIN" repo init repo) || fail "init exits 0"
for f in loadout.ts node_modules/@types/loadout/index.d.ts node_modules/@types/loadout/package.json tsconfig.json package.json .gitignore machines/machines.loadout.ts machines/data.ts installers/apt.loadout.ts installers/brew.loadout.ts programs/cli.loadout.ts machines/state/.gitkeep maintenance/.gitkeep; do
    [ -f "repo/$f" ] || fail "init creates $f"
done
[ -d repo/maintenance ] && [ -d repo/machines/state ] || fail "init creates dirs"
[ "$(ls repo/node_modules)" = "@types" ] && [ "$(ls repo/node_modules/@types)" = "loadout" ] || fail "init installs nothing, only writes the SDKs' types: $(ls -R repo/node_modules)"
for g in 'installers/**/*.loadout.ts' 'programs/**/*.loadout.ts' 'maintenance/**/*.loadout.ts' 'machines/**/*.loadout.ts'; do
    grep -qF "\"$g\"" repo/loadout.ts || fail "init includes $g: $(cat repo/loadout.ts)"
done
grep -q "paths" repo/tsconfig.json && fail "tsconfig.json maps nothing: the SDKs are loadout's: $(cat repo/tsconfig.json)"
grep -q '^declare module "loadout" {' repo/node_modules/@types/loadout/index.d.ts || fail "the types are the manifests' SDK's: $(head -20 repo/node_modules/@types/loadout/index.d.ts)"
grep -qx 'node_modules/' repo/.gitignore || fail "the SDKs' types stay out of git"
[ -e repo/loadout.sdk.ts ] || [ -e repo/loadout.script.ts ] && fail "init writes only the SDKs' types"
grep -qE '^machine<Data>\("[^"]+", \{' repo/machines/machines.loadout.ts || fail "init declares this machine: $(cat repo/machines/machines.loadout.ts)"
git -C repo rev-parse --is-inside-work-tree >/dev/null || fail "init git-inits"
echo "$OUT" | grep -q "^Created repo: loadout.ts, installers/, programs/, maintenance/, machines/ (machines.loadout.ts, data.ts, state/), tsconfig.json" ||
    fail "init says what it created: $OUT"
echo "$OUT" | grep -q "^Next steps:" && echo "$OUT" | grep -q "beside programs/cli.loadout.ts" &&
    echo "$OUT" | grep -q "machines/machines.loadout.ts" && echo "$OUT" | grep -q "loadout --repo repo repo compile" ||
    fail "init's next steps name the scaffold's files: $OUT"
ok "init scaffolds a TypeScript repo: loadout.ts, tsconfig.json, the SDKs' types and example *.loadout.ts files"

"$BIN" repo init repo >/dev/null 2>&1 && fail "init refuses to overwrite" || true
ok "init refuses to overwrite an existing repo"

# --configs: a repo that holds dotfiles; compile gives its templates data
# and the partial that picks this machine's.
OUT=$("$BIN" repo init --configs dots) || fail "init --configs exits 0"
echo "$OUT" | grep -q "beside loadouts/private_dot_config/.ripgrep.loadout.ts" && echo "$OUT" | grep -q "loadouts/.etc/<concern>/" &&
    echo "$OUT" | grep -qF "loadouts/.installers/ says how each package manager works" ||
    fail "init --configs's next steps name its layout: $OUT"
[ "$(cat dots/.chezmoiroot)" = loadouts ] || fail "init --configs points chezmoi at loadouts/"
[ -d dots/loadouts ] || fail "init --configs creates loadouts/"
grep -q 'dotfiles: "loadouts"' dots/loadout.ts || fail "init --configs declares configs in loadout.ts"
[ ! -e repo/.chezmoiroot ] && ! grep -q 'dotfiles:' repo/loadout.ts || fail "plain init has no configs"
"$BIN" --repo dots repo compile >/dev/null 2>&1 || fail "init --configs compiles"
[ -f dots/loadouts/.chezmoidata/loadout.json ] || fail "compile writes the templates' data"
grep -qF '$table := get .loadout.machines $name' dots/loadouts/.chezmoitemplates/loadout/machine ||
    fail "compile writes the loadout/machine partial"
"$BIN" --repo dots machine explain >/dev/null || fail "the configs scaffold loads"
ok "init --configs scaffolds a dotfiles repo whose compile writes the templates' data and partial"

# Its layout: everything in loadouts/, a tool's file where its files land.
[ -f dots/loadouts/private_dot_config/.ripgrep.loadout.ts ] || fail "init --configs puts ripgrep where its files land"
[ ! -e dots/system ] && [ ! -e dots/programs ] && [ ! -e dots/maintenance ] || fail "init --configs has only loadouts/, not system/, programs/ or maintenance/"
for g in 'loadouts/**/*.loadout.ts' 'machines/**/*.loadout.ts'; do
    grep -qF "\"$g\"" dots/loadout.ts || fail "init --configs includes $g: $(cat dots/loadout.ts)"
done
"$BIN" --repo dots program explain ripgrep | grep -q "sudo apt-get install -y ripgrep" || fail "the dot-file manifest compiles"
[ -d repo/programs ] && [ -d repo/maintenance ] && [ ! -e repo/system ] || fail "plain init keeps programs/ and maintenance/"
ok "init --configs lays manifests out in loadouts/, where their files land"

# A tool with scripts and no dotfiles: a dot-folder (chezmoi deploys none of
# it), which include()'s glob finds (it matches dot files and folders), its
# script running from its folder.
ts_file dots/loadouts/private_dot_config/.tool/.tool.loadout.ts <<'TS'
const tool = script("tool", {
  description: "sets the tool up",
  runCommand: runFile(".loadout/setup.sh"),
  checkCommand: "test -f setup-ran.txt",
});

machine("m1", { run: [tool] });
TS
mkdir -p dots/loadouts/private_dot_config/.tool/.loadout
printf '#!/bin/sh\ntouch setup-ran.txt\n' > dots/loadouts/private_dot_config/.tool/.loadout/setup.sh
OUT=$("$BIN" --repo dots repo compile 2>&1) || fail "a dot-folder manifest compiles: $OUT"
"$BIN" --repo dots --machine m1 script run tool >/dev/null || fail "the dot-folder's script runs"
[ -f dots/loadouts/private_dot_config/.tool/setup-ran.txt ] || fail "the dot-folder's script ran in its file's folder"
ok "a tool's dot-folder compiles, and its script runs from that folder"

# --- compile: the lock every other command reads ----------------------------
OUT=$("$BIN" --repo repo machine status 2>&1) && fail "a repo never compiled has no lock to read"
echo "$OUT" | grep -q "no loadout.lock.json in repo — run: loadout repo compile" || fail "the missing lock is named: $OUT"
ok "a repo without a lock is refused, pointing at compile"

repo_files() { (cd repo && find . -path ./.git -prune -o -print | LC_ALL=C sort); }
repo_files > files.before
OUT=$("$BIN" --repo repo repo compile 2>&1) || fail "the scaffold compiles: $OUT"
repo_files > files.after
echo "$OUT" | grep -q "wrote loadout.lock.json" || fail "compile says what it wrote: $OUT"
[ -f repo/loadout.lock.json ] || fail "compile writes the lock"
# The scaffold declares this machine by its hostname: status needs a declared machine.
M=$(sed -nE 's/^machine<Data>\("([^"]+)".*/\1/p' repo/machines/machines.loadout.ts | head -1)
[ -n "$M" ] || fail "the scaffold declares a machine"
"$BIN" --repo repo --machine "$M" machine status >/dev/null || fail "status reads the compiled scaffold"
ok "init's scaffold compiles and status reads it"

# Compile is the binary's own: no build folder, no cache, nothing in the
# repo but the lock.
[ "$(LC_ALL=C comm -13 files.before files.after)" = ./loadout.lock.json ] ||
    fail "compile adds only the lock to the repo: $(LC_ALL=C comm -13 files.before files.after)"
[ -z "$(LC_ALL=C comm -23 files.before files.after)" ] || fail "compile removes nothing: $(LC_ALL=C comm -23 files.before files.after)"
ok "compile writes the lock and nothing else into the repo"

# A repo without loadout.ts is refused, and nothing is written.
mkdir -p bare/machines/state
OUT=$("$BIN" --repo bare repo compile 2>&1) && fail "a repo without loadout.ts must not compile"
echo "$OUT" | grep -q "^error: .* has no loadout.ts — a config repo starts there (see: loadout repo init)" || fail "the missing loadout.ts is named: $OUT"
[ -e bare/loadout.lock.json ] && fail "nothing is written for a repo without loadout.ts" || true
ok "compile refuses a repo without loadout.ts"

# Unchanged sources: the lock is left as it was (no new write, nothing in git).
touch -t 200001010000 repo/loadout.lock.json lock-ref
"$BIN" --repo repo repo compile >/dev/null || fail "a second compile exits 0"
[ repo/loadout.lock.json -nt lock-ref ] && fail "an unchanged compile must not rewrite the lock" || true
ok "compile leaves an unchanged lock alone"

# An edit the lock hasn't seen is refused until the next compile.
printf '\n// edited\n' >> repo/programs/cli.loadout.ts
OUT=$("$BIN" --repo repo --machine m1 machine status 2>&1) && fail "a stale lock must be refused"
echo "$OUT" | grep -q "the manifests changed since loadout.lock.json was written — run: loadout repo compile" || fail "the stale lock is named: $OUT"
"$BIN" --repo repo repo compile >/dev/null || fail "recompile exits 0"
"$BIN" --repo repo --machine "$M" machine status >/dev/null || fail "status reads the fresh lock"
ok "a lock older than its sources is refused until compiled again"

# A module a manifest imports is a source too, though no include() names it:
# editing a helper makes the lock stale.
mkdir -p repo/programs/lib
printf 'export const fdDescription = "find files";\n' > repo/programs/lib/fd.ts
ts_file repo/programs/fd.loadout.ts <<'TS'
import { fdDescription } from "./lib/fd.ts";

program("fd", { description: fdDescription, installWith: [dnfInstaller], keepUnused: "an example" });
TS
"$BIN" --repo repo repo compile >/dev/null || fail "a manifest importing a helper compiles"
grep -q '"programs/lib/fd.ts"' repo/loadout.lock.json || fail "the helper is among the lock's sources"
"$BIN" --repo repo program explain fd | grep -q "find files" || fail "the helper's value reaches the manifest"
printf 'export const fdDescription = "find files fast";\n' > repo/programs/lib/fd.ts
OUT=$("$BIN" --repo repo --machine m1 machine status 2>&1) && fail "a helper edit the lock hasn't seen must be refused"
echo "$OUT" | grep -q "the manifests changed since loadout.lock.json was written — run: loadout repo compile" || fail "the stale lock is named: $OUT"
rm -r repo/programs/lib repo/programs/fd.loadout.ts
"$BIN" --repo repo repo compile >/dev/null || fail "recompile exits 0"
ok "a helper module a manifest imports is a source: editing it makes the lock stale"

# --- an unreadable state file is a warning, not a crash ------------------
printf '{ this is not json' > repo/machines/state/$M.json
OUT=$("$BIN" --repo repo --machine "$M" machine status --no-write 2>&1) || fail "status survives a corrupt state file"
echo "$OUT" | grep -q "not readable state" || fail "a corrupt state file warns"
echo "$OUT" | grep -qE '^ +at .+:[0-9]+:[0-9]+\)?$' && fail "a corrupt state file must not crash" || true
OUT=$("$BIN" --repo repo --machine "$M" machine diff 2>&1 || true)
echo "$OUT" | grep -q "not readable state" || fail "diff warns about a corrupt state file instead of hiding it"
rm -f repo/machines/state/$M.json
"$BIN" --repo repo --machine "$M" machine status >/dev/null || fail "status rewrites the state file"
ok "an unreadable state file warns and is skipped, never a stack trace"

# --- installers are the repo's own ---------------------------------------
# loadout ships none: init writes two, each setting explained, and a repo has
# exactly the ones its manifests declare.
OUT=$("$BIN" --repo repo installer list) || fail "installers exits 0"
echo "$OUT" | grep -qE "^ +apt +sudo apt-get install -y" || fail "the scaffold's apt is listed: $OUT"
echo "$OUT" | grep -qE "^ +brew +HOMEBREW_NO_ASK=1 brew install" || fail "the scaffold's brew is listed: $OUT"
echo "$OUT" | grep -qE "dnf|pacman|omarchy|flatpak|built-in" && fail "nothing the repo didn't declare: $OUT" || true
OUT=$("$BIN" --repo repo installer list brew)
for line in "neededBinary +brew" "checkCommand +brew list --versions" "listOutdatedCommand +HOMEBREW_NO_AUTO_UPDATE=1 brew outdated" "upgradeCommand +brew upgrade"; do
    echo "$OUT" | grep -qE "$line" || fail "installers <name> shows the definition ($line): $OUT"
done
"$BIN" --repo repo installer list dnf >/dev/null 2>&1 && fail "an installer the repo doesn't declare is unknown" || true
OUT=$("$BIN" --repo repo program explain ripgrep)
echo "$OUT" | grep -q "sudo apt-get install -y ripgrep" || fail "a program resolves through the scaffold's installer: $OUT"
echo "$OUT" | grep -qF "installer: apt (repo)" || fail "explain says whose installer it is: $OUT"
# What the machine file says to uncomment compiles as it's written.
sed -e 's|^// import|import|' -e 's|^  // install:|  install:|' repo/machines/machines.loadout.ts > uncommented.ts
cp repo/machines/machines.loadout.ts machines.saved
cp uncommented.ts repo/machines/machines.loadout.ts
OUT=$("$BIN" --repo repo repo compile 2>&1) || fail "the machine file's example compiles once uncommented: $OUT"
cp machines.saved repo/machines/machines.loadout.ts
"$BIN" --repo repo repo compile >/dev/null 2>&1 || fail "the scaffold compiles again"
ok "init writes the installers a repo starts with, and loadout adds none"

# The brew example's update listing runs with this system's awk (macOS's is
# strict, and a listing command that fails reads as nothing outdated).
cp uncommented.ts repo/machines/machines.loadout.ts
"$BIN" --repo repo repo compile >/dev/null 2>&1 || fail "a machine installing through brew compiles"
mkdir -p brewbin
cat > brewbin/brew <<'SH'
#!/bin/sh
[ "$1" = list ] && { echo "ripgrep 14.0.0"; exit 0; }
[ "$1" = outdated ] && { echo "some/tap/ripgrep (14.0.0) < 14.1.0"; exit 0; }
exit 1
SH
chmod +x brewbin/brew
MACHINE=$(sed -n 's/^machine<Data>("\([^"]*\)".*/\1/p' repo/machines/machines.loadout.ts)
PATH="$PWD/brewbin:$PATH" "$BIN" --repo repo --machine "$MACHINE" machine status >/dev/null || fail "status through the brew example"
OUT=$(PATH="$PWD/brewbin:$PATH" "$BIN" --repo repo --machine "$MACHINE" machine outdated) || fail "outdated through the brew example"
echo "$OUT" | grep -qE "ripgrep +14.0.0 +-> 14.1.0" || fail "the brew example lists what's outdated: $OUT"
cp machines.saved repo/machines/machines.loadout.ts
rm -f "repo/machines/state/$MACHINE.json"
"$BIN" --repo repo repo compile >/dev/null 2>&1 || fail "the scaffold compiles again"
ok "init's brew example reports what brew says is outdated"

# --- init --parent: a child repo (docs/agents/child-repos.md) -----------------
"$BIN" repo init dad >/dev/null || fail "a parent scaffolds"
OUT=$("$BIN" repo init --parent "$PWD/dad" --name dad kid 2>&1) && fail "a parent without a lock must be refused"
echo "$OUT" | grep -q "has no loadout.lock.json — compile it first" || fail "the uncompiled parent is named: $OUT"
"$BIN" --repo dad repo compile >/dev/null 2>&1 || fail "the parent scaffold compiles"
OUT=$("$BIN" --machine kidbox repo init --parent "$PWD/dad" --name dad kid) || fail "init --parent scaffolds a child"
echo "$OUT" | grep -q "^Next steps:" && echo "$OUT" | grep -qF "machines/kidbox.loadout.ts (import dad's from \"parent/…\")" ||
    fail "init --parent's next steps name the machine's file: $OUT"
[ -f kid/loadout.ts ] && [ -f kid/tsconfig.json ] && [ -f kid/node_modules/@types/loadout/index.d.ts ] || fail "the child's root file is loadout.ts, beside tsconfig.json and the SDKs' types"
grep -qx '.loadout-parent/' kid/.gitignore || fail "a child keeps its build of the parent's tool folders out of git: $(cat kid/.gitignore)"
grep -qF "name: \"dad\"" kid/loadout.ts && grep -qF "path: \"$PWD/dad\"" kid/loadout.ts ||
    fail "the child's repo() names its parent: $(cat kid/loadout.ts)"
grep -q '^  parent: {' kid/loadout.ts || fail "as its parent: $(cat kid/loadout.ts)"
grep -qF '"parent/*": ["../dad/*"]' kid/tsconfig.json || fail "tsconfig.json maps parent/… to the parent's checkout: $(cat kid/tsconfig.json)"
[ -f kid/machines/kidbox.loadout.ts ] || fail "the child's machine is in machines/"
grep -qF 'machine("kidbox"' kid/machines/kidbox.loadout.ts || fail "named by its hostname: $(cat kid/machines/kidbox.loadout.ts)"
[ -d kid/programs ] && [ -d kid/maintenance ] && [ ! -e kid/programs/cli.loadout.ts ] || fail "the child has the folders, and no example that could clash"
OUT=$("$BIN" --repo kid repo compile 2>&1) || fail "the child scaffold compiles against its parent: $OUT"
grep -q '"parent": {' kid/loadout.lock.json || fail "and its lock names the parent"
# Its machine imports the parent's declarations through parent/….
cat > kid/machines/kidbox.loadout.ts <<'TS'
import { machine } from "loadout";
import { aptInstaller } from "parent/installers/apt.loadout.ts";
import { ripgrep } from "parent/programs/cli.loadout.ts";

machine("kidbox", { install: [aptInstaller(ripgrep)] });
TS
OUT=$("$BIN" --repo kid repo compile 2>&1) || fail "a child machine importing from parent/… compiles: $OUT"
"$BIN" --repo kid --machine kidbox program explain ripgrep | grep -qE "installCommand\.apt +sudo apt-get install -y ripgrep .*<- kidbox" || fail "the child installs the parent's program"
ok "init --parent scaffolds a child repo that compiles against its parent"

"$BIN" --machine kidbox repo init --parent "$PWD/dad" --name dad --configs kiddots >/dev/null || fail "init --parent --configs scaffolds"
[ "$(cat kiddots/.chezmoiroot)" = loadouts ] && [ -d kiddots/loadouts ] && [ ! -e kiddots/system ] && [ ! -e kiddots/programs ] || fail "a configs child has loadouts/ only"
grep -qF '"loadouts/**/*.loadout.ts"' kiddots/loadout.ts || fail "a configs child includes loadouts/: $(cat kiddots/loadout.ts)"
grep -q 'dotfiles: "loadouts"' kiddots/loadout.ts || fail "a configs child declares configs: $(cat kiddots/loadout.ts)"
OUT=$("$BIN" --repo kiddots repo compile 2>&1) || fail "the configs child compiles: $OUT"
ok "init --parent --configs scaffolds a child laid out where files land"

# --- a new manifest is a change too ------------------------------------------
# A file include()'s globs pick up that the lock has never seen makes it
# stale, like an edit: status must not read a lock that misses it.
ts_file repo/programs/fd.loadout.ts <<'TS'
program("fd", { installWith: [dnfInstaller], keepUnused: "an example" });
TS
OUT=$("$BIN" --repo repo --machine m1 machine status 2>&1) && fail "a manifest the lock hasn't seen must be refused: $OUT"
echo "$OUT" | grep -q "the manifests changed since loadout.lock.json was written — run: loadout repo compile" || fail "the stale lock is named: $OUT"
rm repo/programs/fd.loadout.ts
ok "a new manifest include() picks up makes the lock stale"
