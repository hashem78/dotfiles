#!/usr/bin/env bash
# Exercise ai-fan-out against a scratch HOME and project directory. Touches nothing real.
#
#   test/ai-fan-out.sh
#   BASH_UNDER_TEST=/bin/bash test/ai-fan-out.sh   # macOS: the bash 3.2 launchd gets
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/home/dot_local/scripts/ai-fan-out"
# Resolved, because macOS mktemp answers under /var, a link to /private/var, and the
# script reports the resolved workspace paths.
S=$(cd -P "$(mktemp -d)" && pwd)
trap '[ -n "${KEEP:-}" ] && echo "kept $S" || { chmod -R u+w "$S" 2>/dev/null; rm -rf "$S"; }' EXIT
export HOME="$S/home" XDG_STATE_HOME="$S/state" AI_DEV_ROOT="$S/development"
W=$AI_DEV_ROOT
AI=$HOME/.config/ai
fails=0

ok() { printf '  ok    %s\n' "$1"; }
bad() {
	printf '  FAIL  %s\n' "$1"
	fails=$((fails + 1))
}
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
run() { "${BASH_UNDER_TEST:-bash}" "$SCRIPT" "$@"; }

# --- fixtures --------------------------------------------------------------
# Canonical files are symlinks into a fake source, as chezmoi symlink mode makes them.
SRC=$S/source
skill() { # skill <canonical root> <name> [extra file]
	mkdir -p "$SRC/${1##*/}/$2" "$1/$2"
	printf -- '---\nname: %s\n---\nbody\n' "$2" >"$SRC/${1##*/}/$2/SKILL.md"
	ln -s "$SRC/${1##*/}/$2/SKILL.md" "$1/$2/SKILL.md"
}
mkdir -p "$AI/rules" "$HOME/.claude" "$HOME/.codex/skills/.system"
echo "# rule" >"$AI/rules/a.md"
skill "$AI/skills" global-one
skill "$AI/workspace-skills" alpha
skill "$AI/workspace-skills" shared
skill "$AI/workspace-skills" kit
printf '#!/bin/sh\n' >"$SRC/workspace-skills/kit/run.sh"
chmod +x "$SRC/workspace-skills/kit/run.sh"
ln -s "$SRC/workspace-skills/kit/run.sh" "$AI/workspace-skills/kit/run.sh"
echo '{}' >"$SRC/workspace-skills/kit/package.json"
ln -s "$SRC/workspace-skills/kit/package.json" "$AI/workspace-skills/kit/package.json"
mkdir -p "$SRC/workspace-skills/kit/node_modules/dep"
cat >"$AI/workspace-skills/placements" <<'EOF'
# skill   workspaces
alpha     WsA            # trailing comment
shared    WsA WsB
kit       WsA/src/Pkg
EOF
printf '#!/bin/sh\n' >"$SRC/workspace-skills/kit/tool.sh"
ln -s "$SRC/workspace-skills/kit/tool.sh" "$AI/workspace-skills/kit/tool.sh"
cat >"$AI/workspace-skills/links" <<'EOF'
# skill  file      destination
kit      run.sh    WsA/src/Pkg
kit      nope.sh   WsA/src/Pkg       # missing from the skill
kit      run.sh    /absolute         # rejected
kit      tool.sh   WsA/src/Pkg       # a foreign regular file is already there
kit      run.sh    WsA/src/Gone      # workspace is here, this dir is not: must be reported
kit      run.sh    WsZ/src/Pkg       # whole workspace absent: must stay silent
EOF
cat >"$AI/workspace-skills/excludes" <<'EOF'
# pattern            workspaces
/generated-*.local   WsA/src/Pkg
/generated-*.local   WsA               # a stub .git, so skipped quietly
/bad/../thing        WsA/src/Pkg       # rejected
/abs.local           /absolute         # rejected
/orphan.local                          # names no workspace
EOF

mkdir -p "$W/WsA/.git/info" "$W/WsB/.claude/skills/shared" "$W/WsA/src/Pkg"
echo "different" >"$W/WsB/.claude/skills/shared/SKILL.md"
git -C "$W/WsA/src/Pkg" init -q
echo ".claude" >"$W/WsA/src/Pkg/.gitignore"
# Tracked and foreign: a links entry names it, so the fan-out must leave it alone.
printf 'mine\n' >"$W/WsA/src/Pkg/tool.sh"
# Generated at runtime, named by no links entry: only an excludes pattern can hide it.
printf 'secret\n' >"$W/WsA/src/Pkg/generated-cookie.local"
git -C "$W/WsA/src/Pkg" add .gitignore tool.sh
git -C "$W/WsA/src/Pkg" -c user.name=t -c user.email=t@t commit -qm init
# A Codex mirror made before markers named their root.
mkdir -p "$HOME/.codex/skills/global-one"
cp "$SRC/skills/global-one/SKILL.md" "$HOME/.codex/skills/global-one/"
touch "$HOME/.codex/skills/global-one/.managed-by-dotfiles"
chmod -R a-w "$HOME/.codex/skills/global-one"
ln -s /nowhere "$W/WsA/.git/info/foreign" # stub .git, as Claude Code leaves one

# --- first run ---------------------------------------------------------------
echo "== first run"
out=$(run)
check "global skill linked for claude" '[ "$(readlink "$HOME/.claude/skills/global-one")" = "$AI/skills/global-one" ]'
check "legacy codex mirror refreshed with its root" '[ "$(sed -n 1p "$HOME/.codex/skills/global-one/.managed-by-dotfiles")" = "$AI/skills" ]'
check ".system untouched" '[ -d "$HOME/.codex/skills/.system" ]'
check "AGENTS.md written" 'grep -q "# rule" "$HOME/.codex/AGENTS.md"'
check "alpha linked into WsA for claude" '[ "$(readlink "$W/WsA/.claude/skills/alpha")" = "$AI/workspace-skills/alpha" ]'
check "alpha copied into WsA for codex" '[ -f "$W/WsA/.codex/skills/alpha/SKILL.md" ] && [ ! -L "$W/WsA/.codex/skills/alpha" ]'
check "codex copy is read-only" '[ ! -w "$W/WsA/.codex/skills/alpha/SKILL.md" ]'
check "foreign slot in WsB left in place" '[ "$(cat "$W/WsB/.claude/skills/shared/SKILL.md")" = different ]'
check "foreign slot reported" 'grep -q "not ours, skipped: $W/WsB/.claude/skills/shared" <<<"$out"'
check "WsB codex still gets shared" '[ -f "$W/WsB/.codex/skills/shared/SKILL.md" ]'
check "package dir gets kit" '[ -L "$W/WsA/src/Pkg/.claude/skills/kit" ]'
check "kit copy keeps exec bit" '[ -x "$W/WsA/src/Pkg/.codex/skills/kit/run.sh" ]'
check "kit copy links node_modules to the real source" '[ "$(readlink "$W/WsA/src/Pkg/.codex/skills/kit/node_modules")" = "$SRC/workspace-skills/kit/node_modules" ]'
check "package repo stays clean" '[ -z "$(git -C "$W/WsA/src/Pkg" status --porcelain)" ]'
check "package exclude gains .codex once" '[ "$(grep -c "^/\.codex/$" "$W/WsA/src/Pkg/.git/info/exclude")" = 1 ]'
check "stub .git untouched" '[ ! -e "$W/WsA/.git/info/exclude" ]'
check "unknown workspace not created" '[ ! -e "$W/WsC" ]'
check "mapped file linked into the package" '[ "$(readlink "$W/WsA/src/Pkg/run.sh")" = "$AI/workspace-skills/kit/run.sh" ]'
check "linked file excluded in the package repo" '[ "$(grep -c "^/run\.sh$" "$W/WsA/src/Pkg/.git/info/exclude")" = 1 ]'
check "missing skill file reported" 'grep -q "links: kit has no nope.sh" <<<"$out"'
check "absolute destination rejected" 'grep -q "links: kit -> run.sh /absolute rejected" <<<"$out"'
check "foreign regular file left alone" '[ "$(cat "$W/WsA/src/Pkg/tool.sh")" = mine ]'
check "foreign file reported" 'grep -q "not ours, skipped: $W/WsA/src/Pkg/tool.sh" <<<"$out"'
check "foreign file not excluded behind our back" '! grep -q "^/tool\.sh$" "$W/WsA/src/Pkg/.git/info/exclude"'
check "excludes pattern written once" '[ "$(grep -c "^/generated-\*\.local$" "$W/WsA/src/Pkg/.git/info/exclude")" = 1 ]'
check "pattern hides a generated file git never saw" '[ -z "$(git -C "$W/WsA/src/Pkg" status --porcelain)" ]'
check "excludes rejects .. in a pattern" 'grep -q "excludes: /bad/../thing rejected" <<<"$out"'
check "excludes rejects an absolute workspace" 'grep -q "excludes: /abs.local -> /absolute rejected" <<<"$out"'
check "excludes reports a pattern with no workspace" 'grep -q "excludes: /orphan.local names no workspace" <<<"$out"'
check "excludes leaves a stub .git alone" '[ ! -e "$W/WsA/.git/info/exclude" ]'
check "missing dir under a present workspace is reported" 'grep -q "links: WsA/src/Gone is missing in $W/WsA" <<<"$out"'
check "absent workspace stays silent" '! grep -q "WsZ" <<<"$out"'

# --- second run is a no-op ---------------------------------------------------
echo "== second run"
touch "$S/stamp"
sleep 1
out=$(run --quiet)
check "quiet second run prints nothing" '[ -z "$out" ]'
check "second run writes nothing" '[ -z "$(find "$HOME" "$W" -newer "$S/stamp" -not -path "*/state/*" | tee "$S/newer" | head -1)" ]'; [ -s "$S/newer" ] && sed "s/^/        /" "$S/newer"

# --- source edit propagates to the copy --------------------------------------
echo "== edit"
echo "more" >>"$SRC/workspace-skills/alpha/SKILL.md"
run --quiet >/dev/null
check "codex copy refreshed after a source edit" 'grep -q more "$W/WsA/.codex/skills/alpha/SKILL.md"'

# --- adopt -------------------------------------------------------------------
echo "== adopt"
out=$(run --adopt)
check "adopt leaves a differing slot" 'grep -q "differs, left in place: $W/WsB/.claude/skills/shared" <<<"$out"'
cp "$SRC/workspace-skills/shared/SKILL.md" "$W/WsB/.claude/skills/shared/SKILL.md"
out=$(run --adopt)
check "adopt takes an identical slot" '[ -L "$W/WsB/.claude/skills/shared" ]'
check "adopted copy kept in state" '[ -n "$(find "$XDG_STATE_HOME/ai-fan-out/adopted" -name SKILL.md | head -1)" ]'

# --- pruning -----------------------------------------------------------------
echo "== prune"
cat >"$AI/workspace-skills/placements" <<'EOF'
shared    WsA
kit       WsA/src/Pkg
EOF
run --quiet >/dev/null
check "skill dropped from a workspace is pruned (claude)" '[ ! -e "$W/WsA/.claude/skills/alpha" ] && [ ! -L "$W/WsA/.claude/skills/alpha" ]'
check "skill dropped from a workspace is pruned (codex copy)" '[ ! -e "$W/WsA/.codex/skills/alpha" ]'
check "workspace dropped from the map is emptied" '[ ! -e "$W/WsB/.claude/skills/shared" ] && [ ! -e "$W/WsB/.codex/skills/shared" ]'
check "emptied codex dir removed" '[ ! -e "$W/WsB/.codex" ]'
rm -rf "$SRC/workspace-skills/shared"
run --quiet >/dev/null
check "skill deleted from the source is pruned" '[ ! -e "$W/WsA/.claude/skills/shared" ] && [ ! -L "$W/WsA/.claude/skills/shared" ]'
: >"$AI/workspace-skills/links"
run --quiet >/dev/null
check "link dropped from the map is pruned" '[ ! -e "$W/WsA/src/Pkg/run.sh" ] && [ ! -L "$W/WsA/src/Pkg/run.sh" ]'
check "foreign file survives pruning" '[ "$(cat "$W/WsA/src/Pkg/tool.sh")" = mine ]'

echo
if [ "$fails" = 0 ]; then echo "all checks passed"; else echo "$fails check(s) failed"; exit 1; fi
