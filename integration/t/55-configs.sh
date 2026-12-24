# Configs: chezmoi's units observed by status, compared by diff, written by
# apply and sync. A stub chezmoi answers from files in $CZ, so no real
# dotfiles are read or written.

CZ=$PWD/cz
mkdir -p "$CZ/bin" "$CZ/home"
cat > "$CZ/bin/chezmoi" <<'SH'
#!/bin/sh
# Stub: logs every call; answers managed/status/target-path from $CZ files
# (it manages no folders: `managed --include dirs` is {});
# `apply` empties the status (everything applied) unless told to fail. A
# source folder that isn't there fails, as chezmoi's stat does.
echo "$*" >> "$CZ/log"
[ -f "$CZ/absent" ] && { echo "sh: chezmoi: not found" >&2; exit 127; }
while [ $# -gt 0 ]; do
    case "$1" in
    --source) [ -d "$2" ] || { echo "chezmoi: stat $2: no such file or directory" >&2; exit 1; }; shift 2 ;;
    --no-pager) shift ;;
    *) break ;;
    esac
done
case "$1" in
managed) case "$*" in *"--include dirs"*) echo '{}' ;; *) cat "$CZ/managed" ;; esac ;;
status) cat "$CZ/status" ;;
target-path) echo "$CZ/home" ;;
apply)
    [ -f "$CZ/apply-fails" ] && { echo "chezmoi: .zshrc: template: boom" >&2; exit 1; }
    : > "$CZ/status" ;;
*) echo "stub chezmoi: unexpected $*" >&2; exit 2 ;;
esac
SH
chmod +x "$CZ/bin/chezmoi"
export CZ
cz_loadout() { LOADOUT_CHEZMOI="$CZ/bin/chezmoi" "$BIN" "$@"; }

printf '.config/zsh/.zshrc\n.config/zsh/conf.d/a.zsh\n.config/tmux/tmux.conf\n.zshenv\n' > "$CZ/managed"
printf ' M .config/zsh/.zshrc\n' > "$CZ/status"

basic_repo repo
repo_opt repo/loadout.ts 'dotfiles: "configs"'
grep -q 'dotfiles: "configs"' repo/loadout.ts || fail "the fixture declares configs"
mkdir -p repo/configs
compile_repo repo

# --- the templates' data ------------------------------------------------------
DATA=repo/configs/.chezmoidata/loadout.json
[ -f "$DATA" ] || fail "compile writes the chezmoi data beside the configs"
grep -q '"machines"' "$DATA" && grep -q '"m1"' "$DATA" && grep -q '"defaults"' "$DATA" ||
    fail "the data holds the defaults and every machine's table: $(cat "$DATA")"
cp "$DATA" data.bak
printf '{"loadout": {}}\n' > "$DATA"
OUT=$(cz_loadout --repo repo --machine m1 machine status 2>&1) && fail "edited chezmoi data must be refused"
echo "$OUT" | grep -q "configs/.chezmoidata/loadout.json doesn't match loadout.lock.json — run: loadout repo compile" ||
    fail "the edited data is named: $OUT"
rm "$DATA"
OUT=$(cz_loadout --repo repo --machine m1 machine status 2>&1) && fail "missing chezmoi data must be refused"
echo "$OUT" | grep -q "configs/.chezmoidata/loadout.json is missing" || fail "the missing data is named: $OUT"
cp data.bak "$DATA"
PARTIAL=repo/configs/.chezmoitemplates/loadout/machine
grep -qF '$name := env "LOADOUT_MACHINE" | default .chezmoi.hostname' "$PARTIAL" && grep -qF 'joinPath $repo "loadout.lock.json"' "$PARTIAL" ||
    fail "compile writes the loadout/machine partial: $(cat "$PARTIAL" 2>&1)"
cp "$PARTIAL" partial.bak
printf '{{ .chezmoi.hostname }}\n' > "$PARTIAL"
OUT=$(cz_loadout --repo repo --machine m1 machine status 2>&1) && fail "an edited partial must be refused"
echo "$OUT" | grep -q "configs/.chezmoitemplates/loadout/machine doesn't match loadout.lock.json — run: loadout repo compile" ||
    fail "the edited partial is named: $OUT"
cp partial.bak "$PARTIAL"
ok "compile writes the templates' data and partial, and a status refuses them edited or missing"

# --- status ---------------------------------------------------------------
OUT=$(cz_loadout --repo repo --machine m1 machine status) || fail "status exits 0 with configs"
echo "$OUT" | grep -q "CONFIG" || fail "status has a configs section: $OUT"
echo "$OUT" | grep -qE "zsh +drifted" || fail "a unit with a file apply would change is drifted: $OUT"
echo "$OUT" | grep -q "\.config/zsh/\.zshrc" || fail "the drifted file is named: $OUT"
echo "$OUT" | grep -qE "tmux +applied" || fail "a unit with nothing to apply is applied: $OUT"
echo "$OUT" | grep -qE "\.zshenv +applied" || fail "a home-level file is its own unit: $OUT"
grep -q '"drifted"' repo/machines/state/m1.json || fail "configs are written to the state file"
grep -q -- "--source $(cd repo && pwd -P)/configs" "$CZ/log" || fail "chezmoi reads the layout's configs as its source"
ok "status observes each config unit through chezmoi and writes it to state"

basic_repo plain
"$BIN" --repo plain --machine m1 machine status | grep -q "CONFIG" && fail "no configs section without the layout's configs" || true
grep -q '"configs"' plain/machines/state/m1.json && fail "no configs key without the layout's configs" || true
ok "a repo without configs never asks chezmoi and writes no configs"

OUT=$(cz_loadout --repo repo --machine m1 config explain zsh) || fail "explain a config exits 0"
echo "$OUT" | grep -q "config zsh" || fail "explain names the config: $OUT"
echo "$OUT" | grep -q "\.config/zsh/conf.d/a.zsh" || fail "explain lists its targets: $OUT"
ok "explain shows a config's targets and last verdict"

touch "$CZ/absent"
OUT=$(cz_loadout --repo repo --machine m1 machine status) || fail "status exits 0 when chezmoi can't run"
echo "$OUT" | grep -qE "zsh +not checked" || fail "units last seen are not checked: $OUT"
echo "$OUT" | grep -q "configs not checked: chezmoi isn't there: $CZ/bin/chezmoi" || fail "says why, once: $OUT"
rm "$CZ/absent"
ok "when chezmoi can't run the configs are not checked, and status says why"

# --- diff -----------------------------------------------------------------
cz_loadout --repo repo --machine m1 machine status >/dev/null
: > "$CZ/status"
cz_loadout --repo repo --machine m2 machine status >/dev/null
OUT=$(cz_loadout --repo repo machine diff) && fail "diff exits 1 when a config drifted"
echo "$OUT" | grep -qE "zsh +drifted \(1\) +applied" || fail "diff shows each machine's config verdict: $OUT"
echo "$OUT" | grep -q "1 config(s) drifted" || fail "diff counts drifted configs: $OUT"
ok "diff compares configs per machine and exits 1 on drift"

# --- apply ----------------------------------------------------------------
printf 'MM .config/zsh/.zshrc\n M .zshenv\n' > "$CZ/status"
: > "$CZ/log"
OUT=$(cz_loadout --repo repo --machine m1 config apply 2>&1) && fail "apply refuses files edited here"
echo "$OUT" | grep -q "edited on this machine: .config/zsh/.zshrc" || fail "the edited file is named: $OUT"
grep -q " apply" "$CZ/log" && fail "nothing is applied after a refusal"
ok "apply stops on files edited on this machine, naming them"

OUT=$(cz_loadout --repo repo --machine m1 config apply nope 2>&1) && fail "an unknown config is refused"
echo "$OUT" | grep -q "Unknown configs: nope" || fail "says which: $OUT"
ok "apply refuses a config that doesn't exist"

OUT=$(cz_loadout --repo repo --machine m1 config apply --force zsh) || fail "apply --force exits 0: $OUT"
grep -q "apply --no-tty --force $CZ/home/.config/zsh/.zshrc $CZ/home/.config/zsh/conf.d/a.zsh$" "$CZ/log" ||
    fail "apply hands chezmoi the unit's targets: $(cat "$CZ/log")"
echo "$OUT" | grep -q "applied zsh" || fail "apply says what it applied: $OUT"
grep -q '"drifted"' repo/machines/state/m1.json && fail "state is refreshed after apply"
ok "apply --force writes the named configs and refreshes state"

printf ' M .zshenv\n' > "$CZ/status"
touch "$CZ/apply-fails"
OUT=$(cz_loadout --repo repo --machine m1 config apply 2>&1) && fail "a failing chezmoi apply exits 1"
echo "$OUT" | grep -q "error: chezmoi apply failed" || fail "says chezmoi failed: $OUT"
rm "$CZ/apply-fails"
ok "a failing chezmoi apply is an error"

# --- sync -----------------------------------------------------------------
# Committed while .zshenv is drifted, so the sync's apply changes the state.
cz_loadout --repo repo --machine m1 machine status >/dev/null
git -C repo add -A && git -C repo commit -qm "fixture"
printf 'MM .config/zsh/.zshrc\n' > "$CZ/status"
OUT=$(cz_loadout --repo repo --machine m1 machine sync 2>&1) && fail "sync stops on files edited here"
echo "$OUT" | grep -q "edited on this machine" || fail "sync says why: $OUT"
[ "$(git -C repo log --oneline | wc -l)" -eq 1 ] || fail "sync commits nothing after stopping"
ok "sync stops before committing when a config file was edited here"

printf ' M .zshenv\n' > "$CZ/status"
: > "$CZ/log"
cz_loadout --repo repo --machine m1 machine sync -m "m1: synced" >/dev/null || fail "sync exits 0"
sed -nE 's/^--source [^ ]+ --no-pager ([a-z-]+).*/\1/p' "$CZ/log" | tr '\n' ' ' | grep -q "^status apply managed status" ||
    fail "sync checks, applies, then observes: $(cat "$CZ/log")"
git -C repo log --oneline | grep -q "m1: synced" || fail "sync commits the state"
grep -q '"drifted"' repo/machines/state/m1.json && fail "the committed state is after the apply"
ok "sync applies configs before refreshing and committing state"

# A pull that renames the configs folder: sync applies from the new one, not
# from the folder the lock named before the pull.
git init -q --bare origin.git
git -C repo remote add origin "$PWD/origin.git"
git -C repo push -qu origin HEAD 2>/dev/null
git clone -q origin.git elsewhere
git -C elsewhere config user.email test@example.com && git -C elsewhere config user.name "Integration Test"
git -C elsewhere mv configs dots
sed -i.bak 's|dotfiles: "configs"|dotfiles: "dots"|' elsewhere/loadout.ts && rm elsewhere/loadout.ts.bak
compile_repo elsewhere
git -C elsewhere add -A && git -C elsewhere commit -qm "configs is dots now" && git -C elsewhere push -q 2>/dev/null
printf ' M .zshenv\n' > "$CZ/status"
: > "$CZ/log"
OUT=$(cz_loadout --repo repo --machine m1 machine sync 2>&1) || fail "sync applies from the folder its pull renamed: $OUT"
grep -q "^--source [^ ]*/repo/dots --no-pager apply" "$CZ/log" || fail "the apply's source is the renamed folder: $(cat "$CZ/log")"
grep -q "/repo/configs " "$CZ/log" && fail "nothing reads the old folder: $(cat "$CZ/log")"
ok "sync applies from a configs folder its own pull renamed"

# --- the home screen's configs subject --------------------------------------
# The stub goes on PATH in a subshell: an assignment in front of a shell
# function may outlive the call, and the next test file must not see it.
if has_pty; then
    fake_release_cache
    printf ' M .config/zsh/.zshrc\n' > "$CZ/status"
    cz_loadout --repo repo --machine m1 machine status >/dev/null
    # 3 shows the configs (programs, scripts, configs), l goes into the list
    # with the drifted one ticked, enter asks, enter applies in the panel.
    { wait_settled tui-configs; wait_frame tui-configs 'configs +1 drifted' && cp tui-configs.screen tui-configs.first
      printf '3'; sleep 0.3; printf 'l'; wait_frame tui-configs '◉ ● zsh +\.config/zsh/\.zshrc +drifted' && cp tui-configs.screen tui-configs.list
      printf '\r'; wait_frame tui-configs 'These configs will be written'
      printf '\r'; wait_done tui-configs; wait_frame tui-configs 'configs +[0-9]+ applied' && cp tui-configs.screen tui-configs.done
      printf 'q'; sleep 1; } |
        (LOADOUT_CHEZMOI="$CZ/bin/chezmoi" XDG_CACHE_HOME=$FAKE_CACHE; export LOADOUT_CHEZMOI; screen_run tui-configs --repo repo --machine m1)
    [ -f tui-configs.first ] || fail_frame tui-configs "the configs subject counts what drifted"
    [ -f tui-configs.list ] || fail_frame tui-configs "the list ticks the drifted config, naming its file"
    grep -qE 'Run .*loadout config apply zsh' tui-configs.done || fail_frame tui-configs "enter runs apply on the ticked configs"
    grep -q " apply" "$CZ/log" || fail "chezmoi applied"
    ok "the home screen's configs subject applies drifted configs in the run panel"

    printf 'MM .config/zsh/.zshrc\n' > "$CZ/status"
    cz_loadout --repo repo --machine m1 machine status >/dev/null
    : > "$CZ/log"
    { wait_settled tui-edited; wait_frame tui-edited 'configs +1 drifted'
      printf '3'; sleep 0.3; printf 'l'; sleep 0.3; printf '\r'; wait_frame tui-edited 'edited on this machine' 'Edited here' && cp tui-edited.screen tui-edited.refused
      printf '\033'; sleep 0.4; printf 'q'; sleep 1; } |
        (LOADOUT_CHEZMOI="$CZ/bin/chezmoi" XDG_CACHE_HOME=$FAKE_CACHE; export LOADOUT_CHEZMOI; screen_run tui-edited --repo repo --machine m1)
    # The card wraps its message: its title, then the words across lines.
    grep -q "× Error" tui-edited.refused && grep -q "edited on this machine" tui-edited.refused \
        && grep -q "zshrc" tui-edited.refused || fail_frame tui-edited "a toast names the edited file"
    grep -qE '│ +\.config/zsh/\.zshrc' tui-edited.refused || fail "and a dialog lists it"
    grep -q " apply" "$CZ/log" && fail "nothing is applied from the screen over an edit"
    ok "the configs subject refuses a file edited on this machine before anything runs"
fi
