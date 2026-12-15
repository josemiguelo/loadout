# diff compares the fleet; sync publishes this machine's state.

basic_repo repo
"$BIN" --repo repo --machine m1 script run marker >/dev/null
"$BIN" --repo repo --machine m1 machine status >/dev/null
"$BIN" --repo repo --machine m2 machine status >/dev/null
"$BIN" --repo repo machine diff >/dev/null || fail "diff exits 0 when in sync"
ok "diff exits 0 when machines agree"

# A program in a file of its own, installed on both machines.
ts_file repo/programs/missing.loadout.ts <<'TS'
import { git, marker } from "../root.loadout.ts";

const missing = program("definitely-not-installed-xyz", {
  versionCommand: "definitely-not-installed-xyz --version",
  versionRegex: /([0-9.]+)/,
  installWith: [custom("manual", { installCommand: "false" })],
});

machine("m1", {
  install: [git("manual"), missing],
  run: [marker],
});

machine("m2", {
  install: [git("manual"), missing],
});
TS
: > repo/machines/machines.loadout.ts
compile_repo repo
"$BIN" --repo repo --machine m1 machine status >/dev/null
"$BIN" --repo repo --machine m2 machine status >/dev/null
"$BIN" --repo repo machine diff >/dev/null 2>&1 && fail "diff should exit 1 on missing" || true
OUT=$("$BIN" --repo repo machine diff || true)
echo "$OUT" | grep -q "missing" || fail "diff shows missing"
ok "diff exits 1 and reports missing programs"

OUT=$("$BIN" --repo repo machine diff --machines m1 || true)
echo "$OUT" | grep -q "m2" && fail "--machines filter leaked m2" || true
ok "diff --machines filters columns"

# --- sync ---------------------------------------------------------------
git -C repo add -A && git -C repo commit -qm "manifest + state"
git init -q --bare origin.git
git -C repo remote add origin "$PWD/origin.git"
git -C repo push -qu origin HEAD 2>/dev/null

"$BIN" --repo repo --machine m1 machine sync -m "m1: test sync" >/dev/null || fail "sync exits 0"
git -C origin.git log --oneline | grep -q "m1: test sync" && ok "sync commits and pushes state" || {
    # State may have been unchanged; force a change and retry.
    rm repo/machines/state/m1.json
    "$BIN" --repo repo --machine m1 machine sync -m "m1: test sync 2" >/dev/null || fail "sync exits 0 (retry)"
    git -C origin.git log --oneline | grep -q "m1: test sync 2" || fail "sync pushed to remote"
    ok "sync commits and pushes state"
}

OUT=$("$BIN" --repo repo --machine m1 machine sync)
echo "$OUT" | grep -q "nothing to commit" || fail "unchanged sync is a no-op"
ok "sync with unchanged state commits nothing"
echo "$OUT" | grep -q "1 program missing" || fail "sync names what's left to do: $OUT"
ok "sync ends naming what this machine still lacks"

# --- a machine the repo doesn't declare gets nothing written -------------
# The wrong --repo with another repo's machine name (a child's machine on its
# parent): no state file, no commit, no push, no configs applied.
LOCAL_HEAD=$(git -C repo rev-parse HEAD)
REMOTE_HEAD=$(git -C origin.git rev-parse HEAD)
for cmd in "machine status" "machine sync"; do
    OUT=$("$BIN" --repo repo --machine ghost $cmd 2>&1) && fail "$cmd must refuse an undeclared machine: $OUT"
    echo "$OUT" | grep -q "machine 'ghost' is not declared in the repo .* (it declares: m1, m2): nothing was written" || fail "$cmd names the machine, the repo and what it declares: $OUT"
done
[ ! -e repo/machines/state/ghost.json ] || fail "no state file for an undeclared machine"
[ "$(git -C repo rev-parse HEAD)" = "$LOCAL_HEAD" ] || fail "sync committed for an undeclared machine"
[ "$(git -C origin.git rev-parse HEAD)" = "$REMOTE_HEAD" ] || fail "sync pushed for an undeclared machine"
OUT=$("$BIN" --repo repo --machine ghost machine status --no-write 2>&1) || fail "status --no-write only observes: $OUT"
echo "$OUT" | grep -q "warning: machine 'ghost' is not declared in the repo" || fail "status --no-write warns about the machine: $OUT"
[ ! -e repo/machines/state/ghost.json ] || fail "status --no-write wrote a state file"
ok "an undeclared machine is refused where it would write, and warned about where it only observes"

# A state file already there for such a machine is named by status and diff.
sed 's/"m1"/"ghost"/' repo/machines/state/m1.json > repo/machines/state/ghost.json
for cmd in "machine diff" "machine status --no-write"; do
    OUT=$("$BIN" --repo repo --machine m1 $cmd 2>&1 || true)
    echo "$OUT" | grep -q "warning: machines/state/ghost.json is for a machine this repo doesn't declare" || fail "$cmd warns about the orphan state file: $OUT"
done
rm repo/machines/state/ghost.json
OUT=$("$BIN" --repo repo --machine m1 machine diff 2>&1 || true)
echo "$OUT" | grep -q "doesn't declare" && fail "a declared machine's state file is no orphan: $OUT" || true
ok "a state file for a machine the repo doesn't declare is warned about"

# A machine still on the lock an older loadout wrote, when the remote has
# this loadout's: sync pulls before it reads the lock, so the upgrade path
# (self upgrade, then sync) works.
sed -i.bak 's/"format": 2,/"format": 1,/' repo/loadout.lock.json && rm repo/loadout.lock.json.bak
git -C repo commit -qam "an older loadout's lock" && git -C repo push -q
git -C repo revert --no-edit HEAD >/dev/null && git -C repo push -q
git -C repo reset -q --hard HEAD~1
grep -q '"format": 1,' repo/loadout.lock.json || fail "the test starts from the older lock"
OUT=$("$BIN" --repo repo --machine m1 machine sync 2>&1) || fail "sync pulls the lock it can read before reading it: $OUT"
grep -q '"format": 2,' repo/loadout.lock.json || fail "sync pulled this loadout's lock"
ok "sync on a machine still holding an older loadout's lock pulls before reading it"

# --- sync upgrades loadout when the pulled repo needs a newer one --------
# Offline: a fake curl answers the release check and the install script.
# The install replaces a copy of the binary with a stub that says how it
# was run, which is how the second sync is seen.
grep -q 'minLoadoutVersion' repo/loadout.ts && fail "fixture already declares a floor"
repo_opt repo/loadout.ts 'minLoadoutVersion: "999.0.0"'
grep -q 'minLoadoutVersion: "999.0.0"' repo/loadout.ts || fail "fixture floor not set"
compile_repo repo
git -C repo add -A && git -C repo commit -qm "floor" && git -C repo push -q 2>/dev/null
mkdir -p self fakecurl
cp "$BIN" self/loadout
cat > fakecurl/curl <<EOF2
#!/bin/sh
case "\$*" in
    *api.github.com*) printf '"tag_name": "v%s"\n' "\$(cat "$PWD/fakecurl/latest")" ;;
    *install.sh*) printf '%s\n' 'printf "#!/bin/sh\necho \\"new loadout: \\\$LOADOUT_SYNC_UPGRADED \\\$*\\"\n" > "$PWD/self/new" && chmod +x "$PWD/self/new" && mv "$PWD/self/new" "$PWD/self/loadout"' ;;
    *) exit 22 ;;
esac
EOF2
chmod +x fakecurl/curl
echo 998.0.0 > fakecurl/latest
OUT=$(PATH="$PWD/fakecurl:$PATH" self/loadout --repo repo --machine m1 machine sync -m "after floor" 2>&1) && fail "an unreleased floor can't be upgraded to"
echo "$OUT" | grep -q "requires loadout >= 999.0.0, but the latest release is 998.0.0" || fail "names the floor and the latest release: $OUT"
cmp -s self/loadout "$BIN" || fail "nothing is installed when no release is new enough"
ok "sync refuses a floor no release meets, installing nothing"

echo 999.0.0 > fakecurl/latest
OUT=$(PATH="$PWD/fakecurl:$PATH" self/loadout --repo repo --machine m1 machine sync -m "after floor" 2>&1) || fail "sync upgrades and carries on: $OUT"
echo "$OUT" | grep -q "needs loadout >= 999.0.0" || fail "says why it upgrades: $OUT"
echo "$OUT" | grep -q "new loadout: 1 --repo repo --machine m1 machine sync --message after floor" || fail "the new loadout runs the same sync: $OUT"
ok "sync upgrades loadout when the pulled repo needs it, then syncs with the new one"

OUT=$(LOADOUT_SYNC_UPGRADED=1 "$BIN" --repo repo --machine m1 machine sync 2>&1) && fail "a second upgrade must not start"
echo "$OUT" | grep -q "loadout was upgraded, but .* is still" || fail "says the upgrade didn't take: $OUT"
ok "a sync started by an upgrade never upgrades again"
