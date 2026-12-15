# upgrade: whole mechanisms only, deduped by command; converge never upgrades.

ts_repo uprepo
ts_file uprepo/programs/up.loadout.ts <<'TS'
const pm = installer("pm", {
  installCommand: "echo installing {packageName}",
  upgradeCommand: "echo upgrading all pm",
  checkCommand: "echo {packageName} 1.0",
  versionRegex: /([0-9.]+)/,
});

const pmExtra = installer("pm-extra", {
  installCommand: "echo installing {packageName}",
  upgradeCommand: "echo upgrading all pm",
  checkCommand: "echo {packageName} 1.0",
  versionRegex: /([0-9.]+)/,
});

const byhand = installer("byhand", {
  installCommand: "echo installing {packageName}",
  checkCommand: "echo {packageName} 1.0",
  versionRegex: /([0-9.]+)/,
});

const alpha = program("alpha", { installWith: [pm] });
const bravo = program("bravo", { installWith: [pmExtra] });
const charlie = program("charlie", { installWith: [byhand] });

machine("m1", { install: [alpha, bravo, charlie] });
TS
compile_repo uprepo
OUT=$("$BIN" --repo uprepo --machine m1 installer upgrade --all --dry-run)
# Mechanisms sharing a command are ONE transaction, not one per installer.
[ "$(echo "$OUT" | grep -c "echo upgrading all pm")" = "1" ] || fail "mechanisms sharing a command run once"
echo "$OUT" | grep -q "pm, pm-extra" || fail "the shared step names every mechanism it covers"
echo "$OUT" | grep -q "byhand" && fail "an installer with no upgrade command must not be planned" || true
OUT=$("$BIN" --repo uprepo --machine m1 installer upgrade alpha --dry-run 2>&1 || true)
echo "$OUT" | grep -q "upgrades are whole-mechanism" || fail "naming a program points at its mechanism"
"$BIN" --repo uprepo --machine m1 installer upgrade >/dev/null 2>&1 && fail "upgrade with no target should fail" || true
# Converge still never upgrades: that separation is the whole point.
"$BIN" --repo uprepo --machine m1 machine status >/dev/null
OUT=$("$BIN" --repo uprepo --machine m1 program install --all --dry-run)
echo "$OUT" | grep -qi "upgrad" && fail "install must not mention upgrading" || true
ok "upgrade runs whole mechanisms, deduped by command; converge still doesn't"

# --item: one item of a custom outdated source at a time — what the home
# screen hands off when you tick a tmux plugin or a pinned tool. Alone, or
# beside whole mechanisms in the same run.
ts_root irepo <<'TS'
const pm = installer("pm", {
  installCommand: "echo installing {packageName}",
  upgradeCommand: "echo swept > swept.txt",
  checkCommand: "echo {packageName} 1.0",
  versionRegex: /([0-9.]+)/,
});

const alpha = program("alpha", { installWith: [pm] });

outdated("plugins", {
  command: "echo 'tpack aaa bbb'",
  upgradeCommand: "echo pulled > pulled-{item}.txt",
});

outdated("readonly", { command: "echo 'x 1 2'" });

machine("m1", { install: [alpha] });
TS
compile_repo irepo
"$BIN" --repo irepo --machine m1 installer upgrade --item plugins/tpack --item plugins/other --yes >/dev/null
[ -f irepo/pulled-tpack.txt ] && [ -f irepo/pulled-other.txt ] || fail "--item upgrades each named item of its source"
[ -f irepo/swept.txt ] && fail "--item alone must not sweep any mechanism" || true
"$BIN" --repo irepo --machine m1 installer upgrade pm --item plugins/tpack --yes >/dev/null
[ -f irepo/swept.txt ] || fail "installers and items run together"
OUT=$("$BIN" --repo irepo --machine m1 installer upgrade --item nosuch/x --yes 2>&1 || true)
echo "$OUT" | grep -q "Unknown outdated source 'nosuch'" || fail "an unknown source is refused by name"
OUT=$("$BIN" --repo irepo --machine m1 installer upgrade --item tpack --yes 2>&1 || true)
echo "$OUT" | grep -q "<source>/<name>" || fail "--item without a source says the form"
OUT=$("$BIN" --repo irepo --machine m1 installer upgrade --item readonly/x --yes 2>&1 || true)
echo "$OUT" | grep -q "declares no upgrade command" || fail "a read-only source is refused"
ok "upgrade --item moves single items of a custom source, alone or beside mechanisms"

# A machine the repo doesn't declare: every kind of target is refused before a
# step runs (--item doesn't depend on the machine, --all would find nothing).
rm -f irepo/pulled-*.txt irepo/swept.txt
for args in "--all" "pm" "--item plugins/tpack --yes" "--item plugins/tpack --dry-run" "pm --item plugins/tpack --yes"; do
    OUT=$("$BIN" --repo irepo --machine ghost installer upgrade $args 2>&1) && fail "upgrade $args must refuse an undeclared machine: $OUT"
    echo "$OUT" | grep -q "machine 'ghost' is not declared in the repo .* (it declares: m1): nothing was written" || fail "upgrade $args names the machine and the repo: $OUT"
done
[ ! -e irepo/pulled-tpack.txt ] && [ ! -e irepo/swept.txt ] || fail "an upgrade step ran for an undeclared machine"
[ -z "$(find irepo -name ghost.json)" ] || fail "a state file for an undeclared machine"
ok "upgrade refuses a machine the repo doesn't declare, for every kind of target, before anything runs"
