# loadout carries chezmoi: written into $XDG_DATA_HOME/loadout/bin as
# .chezmoi-<version> with a `chezmoi` wrapper beside it, which every
# manifest command finds first on PATH, whatever chezmoi PATH holds.
# $LOADOUT_CHEZMOI names another one, for the wrapper and loadout alike.

mkdir -p otherbin
printf '#!/bin/sh\necho "the other chezmoi ran"\n' > otherbin/chezmoi
chmod +x otherbin/chezmoi

ts_root repo <<TS
const which = script("which", { runCommand: "command -v chezmoi && chezmoi --version" });

machine("m1", { run: [which] });
TS
compile_repo repo

OUT=$(PATH="$PWD/otherbin:$PATH" "$BIN" --repo repo --machine m1 script run which 2>&1) || fail "run which: $OUT"
echo "$OUT" | grep -qF "$XDG_DATA_HOME/loadout/bin/chezmoi" || fail "the command finds loadout's chezmoi first: $OUT"
echo "$OUT" | grep -q "chezmoi version v[0-9]" || fail "and it's the real chezmoi: $OUT"
echo "$OUT" | grep -q "the other chezmoi ran" && fail "never PATH's: $OUT"
VERSION=$(echo "$OUT" | sed -nE 's/.*chezmoi version v([0-9.]+),.*/\1/p')
[ -x "$XDG_DATA_HOME/loadout/bin/.chezmoi-$VERSION" ] || fail "the binary is named by its version: $(ls -a "$XDG_DATA_HOME/loadout/bin")"
"$BIN" --help chezmoi | grep -q "Run the chezmoi built into loadout ($VERSION)" || fail "loadout chezmoi's help names the version it carries"
ok "a manifest command runs the chezmoi loadout carries, ahead of PATH's"

OUT=$(LOADOUT_CHEZMOI="$PWD/otherbin/chezmoi" "$BIN" --repo repo --machine m1 script run which 2>&1) || fail "run which with LOADOUT_CHEZMOI: $OUT"
echo "$OUT" | grep -q "the other chezmoi ran" || fail "LOADOUT_CHEZMOI is the chezmoi the wrapper runs: $OUT"
ok "with LOADOUT_CHEZMOI the wrapper runs that chezmoi"
