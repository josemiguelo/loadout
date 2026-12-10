# A config repo's commands: `dotfiles: { commands: { files, into } }`. Every
# file the glob matches is a command, written into the home build as a sh
# shim at into that runs the file with `loadout bun` from the repo's main
# checkout. Every command keeps the shims current; what chezmoi writes over
# one is never overwritten; what can't be a command is refused.

HERE_C=$(pwd -P)
COMMANDS='dotfiles: { tools: "loadouts/*", home: ".home", commands: { files: "loadouts/*/.loadout/bin/*.ts", into: ".local/bin" } }'

# <dir>: basic_repo with tool folders and one command, tmux-goto, which
# prints its arguments, import.meta.main and a `#` import from the repo's
# package.json.
commands_repo() {
    basic_repo "$1"
    repo_opt "$1/loadout.ts" "$COMMANDS"
    mkdir -p "$1/loadouts/tmux/home/private_dot_local/bin" "$1/loadouts/tmux/.loadout/bin" "$1/lib"
    echo 'other' > "$1/loadouts/tmux/home/private_dot_local/bin/executable_other"
    printf '{ "imports": { "#greet": "./lib/greet.ts" } }\n' > "$1/package.json"
    printf 'export const greet = (who: string): string => "hi " + who;\n' > "$1/lib/greet.ts"
    cat > "$1/loadouts/tmux/.loadout/bin/tmux-goto.ts" <<'TS'
import { greet } from "#greet";
console.log(greet("there"), import.meta.main, process.argv.slice(2).join("|"));
TS
}

# --- the shim -------------------------------------------------------------------
commands_repo repo
OUT=$("$BIN" --repo repo repo compile 2>&1) || fail "a repo with commands compiles: $OUT"
SHIM=repo/.home/private_dot_local/bin/executable_tmux-goto
[ -f "$SHIM" ] && [ ! -L "$SHIM" ] && [ -x "$SHIM" ] || fail "the shim is an executable file in the build: $(ls -la repo/.home/private_dot_local/bin)"
EXPECTED=$(printf '%s\n' '#!/bin/sh' \
    "# Written by loadout for the command tmux-goto from loadouts/tmux/.loadout/bin/tmux-goto.ts; don't edit." \
    "exec '$BIN' bun '$HERE_C/repo/loadouts/tmux/.loadout/bin/tmux-goto.ts' \"\$@\"")
[ "$(cat "$SHIM")" = "$EXPECTED" ] || fail "the shim runs the file with loadout bun: $(cat "$SHIM")"
[ -L repo/.home/private_dot_local/bin/executable_other ] || fail "the tool's own file beside it is still a link"
grep -q '"files": "loadouts/\*/.loadout/bin/\*.ts"' repo/loadout.lock.json && grep -q '"into": ".local/bin"' repo/loadout.lock.json ||
    fail "the lock records the declaration: $(cat repo/loadout.lock.json)"
grep -q "$HERE_C" repo/loadout.lock.json && fail "the lock holds no machine's paths"
ok "compile writes each command as an executable shim into the home build, under the tool's own folder names; the lock holds only the declaration"

OUT=$("$SHIM" "a b" c) || fail "the shim runs: $OUT"
[ "$OUT" = "hi there true a b|c" ] || fail "the file runs through loadout bun, as its main module, with the repo's imports: $OUT"
ok "running a shim runs its file as the main module, with its arguments and the repo's package.json imports"

# --- every command keeps the shims current ----------------------------------------------
printf 'console.log("fix")\n' > repo/loadouts/tmux/.loadout/bin/tmux-fix.ts
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "a new command file isn't refused"
[ -x repo/.home/private_dot_local/bin/executable_tmux-fix ] || fail "any command adds a command's shim"
rm repo/loadouts/tmux/.loadout/bin/tmux-fix.ts
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "a removed command file isn't refused"
[ ! -e repo/.home/private_dot_local/bin/executable_tmux-fix ] || fail "any command removes the shim of a command gone"
sed 's/^exec .* bun /exec '"'"'\/old\/loadout'"'"' bun /' "$SHIM" > shim.tmp && cat shim.tmp > "$SHIM"
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "another loadout's shim isn't refused"
[ "$(cat "$SHIM")" = "$EXPECTED" ] || fail "another loadout's shim is rewritten: $(cat "$SHIM")"
printf '#!/bin/sh\necho "other loadout: $*"\n' > otherloadout && chmod +x otherloadout
sed 's|^exec .* bun |exec '"'$HERE_C/otherloadout'"' bun |' "$SHIM" > shim.tmp && cat shim.tmp > "$SHIM"
OTHER_SHIM=$(cat "$SHIM")
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "a shim of another loadout that exists isn't refused"
[ "$(cat "$SHIM")" = "$OTHER_SHIM" ] || fail "a shim naming another loadout that exists keeps it: $(cat "$SHIM")"
[ "$("$SHIM" a)" = "other loadout: bun $HERE_C/repo/loadouts/tmux/.loadout/bin/tmux-goto.ts a" ] || fail "and runs it: $("$SHIM" a)"
chmod -x otherloadout
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "a shim of a loadout not executable isn't refused"
[ "$(cat "$SHIM")" = "$EXPECTED" ] || fail "a shim naming a loadout that isn't executable is rewritten: $(cat "$SHIM")"
ok "every command adds, removes and rewrites the shims as the command files change; a shim keeps a loadout that's still there, and names this one when its own is gone"

# --- what chezmoi writes over a shim -----------------------------------------------------
printf '#!/bin/sh\necho edited\n' > "$SHIM"
OUT=$("$BIN" --repo repo --machine m1 program explain git 2>&1) && fail "chezmoi's write over a shim must be refused"
echo "$OUT" | grep -q "chezmoi wrote .home/private_dot_local/bin/executable_tmux-goto, where loadout keeps the command tmux-goto — drop it by deleting" ||
    fail "the refusal names the build's file and the way out: $OUT"
grep -q 'echo edited' "$SHIM" || fail "chezmoi's write over a shim is never overwritten"
OUT=$("$BIN" --repo repo repo compile 2>&1) && fail "compile refuses it too"
rm "$SHIM"
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "deleting it is the way out"
[ "$(cat "$SHIM")" = "$EXPECTED" ] || fail "and the shim comes back"
ok "what chezmoi writes over a shim is kept and refused until deleted, then the shim comes back"

printf 'console.log("fix")\n' > repo/loadouts/tmux/.loadout/bin/tmux-fix.ts
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "a new command file isn't refused"
FIX_SHIM=repo/.home/private_dot_local/bin/executable_tmux-fix
printf '#!/bin/sh\necho old goto\n' > "$SHIM"
printf '#!/bin/sh\necho old fix\n' > "$FIX_SHIM"
for run in "--machine m1 program explain git" "repo compile"; do
    # shellcheck disable=SC2086
    OUT=$("$BIN" --repo repo $run 2>&1) && fail "$run: chezmoi's writes over two shims must be refused"
    echo "$OUT" | grep -q "chezmoi wrote 2 files where loadout keeps commands — drop them by deleting them" || fail "$run: one refusal for both: $OUT"
    echo "$OUT" | grep -qxF "  - .home/private_dot_local/bin/executable_tmux-fix: the command tmux-fix, from loadouts/tmux/.loadout/bin/tmux-fix.ts" &&
        echo "$OUT" | grep -qxF "  - .home/private_dot_local/bin/executable_tmux-goto: the command tmux-goto, from loadouts/tmux/.loadout/bin/tmux-goto.ts" ||
        fail "$run: naming each file and its command: $OUT"
done
rm "$SHIM" "$FIX_SHIM" repo/loadouts/tmux/.loadout/bin/tmux-fix.ts
"$BIN" --repo repo --machine m1 program explain git >/dev/null 2>&1 || fail "deleting them is the way out"
ok "what chezmoi writes over several shims is refused once, naming every file"

# --- a glob matching nothing ------------------------------------------------------------
basic_repo empty
repo_opt empty/loadout.ts "$COMMANDS"
mkdir -p empty/loadouts/tmux
: > empty/loadouts/tmux/tmux.loadout.ts
OUT=$("$BIN" --repo empty repo compile 2>&1) || fail "a commands glob matching nothing compiles: $OUT"
echo "$OUT" | grep -q "! *commands' files loadouts/\*/.loadout/bin/\*.ts match no file" || fail "and warns: $OUT"
ok "a commands glob matching nothing is a compile warning"

# --- what can't be a command -----------------------------------------------------------
refused() { # <dir> <expected text>: compile fails saying it.
    OUT=$("$BIN" --repo "$1" repo compile 2>&1) && fail "$1 must be refused"
    echo "$OUT" | grep -qF -- "$2" || fail "$1: $OUT"
}
commands_repo twice
mkdir -p twice/loadouts/zsh/.loadout/bin
: > twice/loadouts/zsh/.loadout/bin/tmux-goto.ts
refused twice "commands loadouts/tmux/.loadout/bin/tmux-goto.ts and loadouts/zsh/.loadout/bin/tmux-goto.ts share the name tmux-goto"
commands_repo shipped
echo old > shipped/loadouts/tmux/home/private_dot_local/bin/executable_tmux-goto
refused shipped "~/.local/bin/tmux-goto is private_dot_local/bin/executable_tmux-goto in tmux and the command loadouts/tmux/.loadout/bin/tmux-goto.ts"
commands_repo badname
: > "badname/loadouts/tmux/.loadout/bin/.hidden.ts"
refused badname "command loadouts/tmux/.loadout/bin/.hidden.ts is named '.hidden', and a command's name is letters, digits and . _ + -"
commands_repo notfile
mkdir notfile/loadouts/tmux/.loadout/bin/dir.ts
refused notfile "command loadouts/tmux/.loadout/bin/dir.ts (commands' files loadouts/*/.loadout/bin/*.ts) isn't a regular file"
basic_repo badinto
repo_opt badinto/loadout.ts 'dotfiles: { tools: "loadouts/*", home: ".home", commands: { files: "bin/*.ts", into: "/usr/bin" } }'
refused badinto "loadout.ts:5,1: repo's dotfiles.commands.into '/usr/bin' is absolute: it's a folder relative to \$HOME"
basic_repo badkey
repo_opt badkey/loadout.ts 'dotfiles: { tools: "loadouts/*", home: ".home", commands: { files: "bin/*.ts", into: ".local/bin", mode: 1 } }'
refused badkey "repo's dotfiles.commands has no setting 'mode' (its settings: files, into)"
ok "two commands of one name, a command a tool also lands, a name a shell can't carry, a match that isn't a file and a bad declaration are refused"

commands_repo many
mkdir -p many/loadouts/zsh/.loadout/bin
: > many/loadouts/zsh/.loadout/bin/tmux-goto.ts
: > many/loadouts/tmux/.loadout/bin/zsh-fix.ts
: > many/loadouts/zsh/.loadout/bin/zsh-fix.ts
: > many/loadouts/tmux/.loadout/bin/other.ts
: > many/loadouts/tmux/.loadout/bin/shipped.ts
echo old > many/loadouts/tmux/home/private_dot_local/bin/executable_shipped
OUT=$("$BIN" --repo many repo compile 2>&1) && fail "many must be refused"
echo "$OUT" | grep -q "^error: dotfiles can't be built:$" || fail "one refusal for all of them: $OUT"
for line in \
    "  - commands loadouts/tmux/.loadout/bin/tmux-goto.ts and loadouts/zsh/.loadout/bin/tmux-goto.ts share the name tmux-goto" \
    "  - commands loadouts/tmux/.loadout/bin/zsh-fix.ts and loadouts/zsh/.loadout/bin/zsh-fix.ts share the name zsh-fix" \
    "  - ~/.local/bin/other is private_dot_local/bin/executable_other in tmux and the command loadouts/tmux/.loadout/bin/other.ts" \
    "  - ~/.local/bin/shipped is private_dot_local/bin/executable_shipped in tmux and the command loadouts/tmux/.loadout/bin/shipped.ts"; do
    echo "$OUT" | grep -qxF -- "$line" || fail "naming each: $line: $OUT"
done
ok "every command that can't be one is named in one refusal, with every clash of the rest"

# --- built from a feature worktree -------------------------------------------------------
worktree_repo bare.git main
repo_opt main/loadout.ts "$COMMANDS"
mkdir -p main/loadouts/tmux/.loadout/bin
printf 'console.log("from", import.meta.dir)\n' > main/loadouts/tmux/.loadout/bin/tmux-goto.ts
printf '.home/\nnode_modules/\n' > main/.gitignore
compile_repo main
git -C main add -A && git -C main commit -qm commands
git -C bare.git worktree add -q "$HERE_C/feat" -b feat
printf 'console.log("new")\n' > feat/loadouts/tmux/.loadout/bin/tmux-new.ts
compile_repo feat
FEAT_SHIM=feat/.home/dot_local/bin/executable_tmux-goto
grep -q "bun '$HERE_C/main/loadouts/tmux/.loadout/bin/tmux-goto.ts'" "$FEAT_SHIM" || fail "a worktree's shim runs the main checkout's file: $(cat "$FEAT_SHIM")"
grep -q "from loadouts/tmux/.loadout/bin/tmux-goto.ts;" "$FEAT_SHIM" || fail "and names its source in the repo"
grep -q "bun '$HERE_C/feat/loadouts/tmux/.loadout/bin/tmux-new.ts'" feat/.home/dot_local/bin/executable_tmux-new ||
    fail "a command the main checkout hasn't got yet runs the worktree's file: $(cat feat/.home/dot_local/bin/executable_tmux-new)"
[ "$("$FEAT_SHIM")" = "from $HERE_C/main/loadouts/tmux/.loadout/bin" ] || fail "and runs from there"
ok "built in a feature worktree of a bare repo, a shim runs the main checkout's file (the worktree's own only for a command new to it), so removing the worktree breaks nothing"

# --- child repos -------------------------------------------------------------------------
commands_repo dots
compile_repo dots
PARENT=$(cd dots && pwd -P)
ts_repo work "parent: { name: \"dots\", path: \"$PARENT\" }" \
    'dotfiles: { tools: "tools/*", home: ".home", commands: { files: "tools/*/bin/*.ts", into: ".local/bin" } }'
ts_file work/machines/work.loadout.ts <<'TS'
machine("work", {});
TS
mkdir -p work/tools/vpn/bin
printf 'console.log("vpn")\n' > work/tools/vpn/bin/vpn-up.ts
OUT=$("$BIN" --repo work repo compile 2>&1) || fail "a child with commands compiles: $OUT"
echo "$OUT" | grep -q "tools/vpn/bin is in a tool folder" && fail "a tool's folder of commands is no stray folder: $OUT"
OUT=$("$BIN" --repo work --machine work program explain git 2>&1) || fail "the child loads: $OUT"
grep -q "bun '$HERE_C/work/tools/vpn/bin/vpn-up.ts'" work/.home/dot_local/bin/executable_vpn-up || fail "the child's own command runs from the child"
grep -q "bun '$PARENT/loadouts/tmux/.loadout/bin/tmux-goto.ts'" work/.loadout-parent/home/private_dot_local/bin/executable_tmux-goto ||
    fail "the parent's command is in the child's build of the parent, from the parent: $(ls -R work/.loadout-parent/home)"
[ ! -e dots/.home/dot_local/bin/executable_vpn-up ] || fail "nothing of the child's lands in the parent"
mv work/tools/vpn/bin/vpn-up.ts work/tools/vpn/bin/tmux-goto.ts
refused work "~/.local/bin/tmux-goto is the command tools/vpn/bin/tmux-goto.ts here and loadouts/tmux/.loadout/bin/tmux-goto.ts in parent dots"
printf 'console.log("fix")\n' > dots/loadouts/tmux/.loadout/bin/tmux-fix.ts
compile_repo dots
: > work/tools/vpn/bin/tmux-fix.ts
OUT=$("$BIN" --repo work repo compile 2>&1) && fail "two commands landing where the parent's do must be refused"
echo "$OUT" | grep -q "^error: commands here and in parent dots land on the same files:$" || fail "one refusal for both: $OUT"
echo "$OUT" | grep -qxF "  - ~/.local/bin/tmux-fix is the command tools/vpn/bin/tmux-fix.ts here and loadouts/tmux/.loadout/bin/tmux-fix.ts in parent dots" &&
    echo "$OUT" | grep -qxF "  - ~/.local/bin/tmux-goto is the command tools/vpn/bin/tmux-goto.ts here and loadouts/tmux/.loadout/bin/tmux-goto.ts in parent dots" ||
    fail "naming each: $OUT"
ok "a child's commands run from the child, its parent's from the parent, and those landing where the parent's do are refused, all at once"
