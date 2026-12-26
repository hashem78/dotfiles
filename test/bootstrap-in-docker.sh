#!/usr/bin/env bash
# Prove the install end to end on a clean Ubuntu 24.04 with systemd running.
#
#   ./test/bootstrap-in-docker.sh          # stream everything
#   ./test/bootstrap-in-docker.sh --quiet  # only the checks
#
# The container clones this working tree, uncommitted changes included, through
# install.sh. It shares the kernel of its host, so the kernel is not tested here.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE=public.ecr.aws/ubuntu/ubuntu:24.04
NAME="dotfiles-test-$$"
LOG="${LOG:-/tmp/$NAME.log}"
work=$(mktemp -d) && chmod 755 "$work"
trap 'docker rm -f "$NAME" >/dev/null 2>&1; rm -rf "$work"' EXIT

mkdir "$work/src"
git -C "$REPO" ls-files -z --cached --others --exclude-standard |
	(cd "$REPO" && while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done | tar -c --no-recursion --null -T -) | tar -x -C "$work/src"

cat >"$work/setup.sh" <<'IN'
set -e
export DEBIAN_FRONTEND=noninteractive
useradd -m -s /bin/bash tester
echo 'tester ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/tester
# No global git identity: a new machine has none.
git config --system init.defaultBranch main
git config --system --add safe.directory '*'
cp -r /in/src /srv/src && cd /srv/src && git init -q && git config user.name t && git config user.email t@example.com && git add -A && git commit -qm base
git clone -q --bare /srv/src /srv/remote.git
chown -R tester /srv/remote.git /srv/src
echo 'my own zshrc' >/home/tester/.zshrc && chown tester /home/tester/.zshrc
IN

cat >"$work/checks.sh" <<'IN'
fails=0
check() { if (eval "$2") >/tmp/check.log 2>&1; then echo "CHECK ok    $1"; else echo "CHECK FAIL  $1"; tail -15 /tmp/check.log | sed 's/^/        /'; fails=$((fails + 1)); fi; }
export DOTFILES_REMOTE=file:///srv/remote.git
B="$HOME/dotfiles/bootstrap.sh"
export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$PATH"
. /etc/os-release; echo "INFO $PRETTY_NAME, $(uname -m), kernel $(uname -r)"

echo "INFO interrupted first run"
(setsid bash /in/src/install.sh >/tmp/run0.log 2>&1 & echo $! >/tmp/pid; wait) &
for i in $(seq 600); do grep -q 'installing the pinned tools' /tmp/run0.log 2>/dev/null && break; sleep 0.5; done
sleep 2; kill -9 -- "-$(cat /tmp/pid)"; wait 2>/dev/null
check "the half-done machine is reported as such" '! "$B" --verify-only'

echo "INFO one-line install"
s=$SECONDS; bash /in/src/install.sh; rc=$?
echo "INFO install took $((SECONDS - s)) seconds"
check "install exits 0" "[ $rc = 0 ]"
check "verify passes" '"$B" --verify-only'
check "the old .zshrc was kept" 'grep -r "my own zshrc" ~/.local/state/dotfiles-backup'
check ".zshrc is linked" '[ "$(readlink ~/.zshrc)" = ~/dotfiles/home/dot_zshrc ]'
check "a login shell finds every tool" 'out=$(zsh -lic "for t in nvim rg bat eza fd fzf lazygit gh node java uv claude codex cargo jdtls; do command -v \$t >/dev/null || echo MISSING \$t; done; nvim --version && codex --version && claude --version && java -version && jdtls --help" 2>&1); echo "$out"; ! grep -E "MISSING|rror" <<<"$out"'
check "skills reach both agents" '[ -L ~/.claude/skills/asd-ste100 ] && [ -f ~/.codex/skills/asd-ste100/SKILL.md ] && [ -s ~/.codex/AGENTS.md ]'
check "tmux starts with the config" 'TERM=xterm-kitty tmux -L t new -d && tmux -L t show -g @plugin && tmux -L t kill-server'
# A screen, and the libraries that every Ubuntu desktop has and this container lacks.
sudo apt-get install -y -q xvfb libgl1-mesa-dri libgl1 libegl1 libxkbcommon-x11-0 libxcb-xkb1 libxcursor1 libxi6 \
	libxinerama1 libxrandr2 libwayland-client0 libwayland-cursor0 libwayland-egl1 desktop-file-utils >/dev/null 2>&1
check "kitty opens a window with the config and the font" 'out=$(LIBGL_ALWAYS_SOFTWARE=1 timeout 40 xvfb-run -a -s "-screen 0 1200x700x24" kitty --debug-font-fallback sh -c "echo opened >/tmp/kitty-opened" 2>&1; kitty +runpy "from kitty.config import load_config; from kitty.constants import config_dir; bad=[]; o=load_config(config_dir+\"/kitty.conf\", accumulate_bad_lines=bad); print(\"BAD\", bad, o.hide_window_decorations)" 2>&1); echo "$out"; [ -s /tmp/kitty-opened ] && grep -q "BAD \[\] 0" <<<"$out" && grep -q "Bold: JetBrainsMono" <<<"$out" && ! grep -q "DejaVu" <<<"$out"'
check "the launcher entry is valid" 'desktop-file-validate ~/.local/share/applications/kitty.desktop && grep "^Exec=$HOME" ~/.local/share/applications/kitty.desktop'
mkdir -p /tmp/j && cd /tmp/j && git init -q . && echo 'class A { int x = "s"; }' >A.java
check "the Java server reports a type error" 'timeout 100 nvim --headless A.java -c "lua vim.wait(90000, function() return #vim.diagnostic.get(0) > 0 end, 500); print(vim.inspect(vim.tbl_map(function(d) return d.message end, vim.diagnostic.get(0))))" -c "qa!" 2>&1 | tee /dev/stderr | grep -i "cannot convert"'
cd

echo "INFO sync"
cd /srv/src && mkdir -p home/dot_config/ai/skills/probe && printf -- '---\nname: probe\ndescription: x\n---\n' >home/dot_config/ai/skills/probe/SKILL.md && git add -A && git commit -qm probe && git push -q /srv/remote.git HEAD:main; cd
export XDG_RUNTIME_DIR=/run/user/$(id -u)
check "the timer is active and scheduled" 'systemctl --user list-timers dotfiles-sync.timer | tee /dev/stderr | grep -q dotfiles-sync.service'
systemctl --user start dotfiles-sync.service
check "a pushed skill arrives through the service" '[ -L ~/.claude/skills/probe ] && [ -f ~/.codex/skills/probe/SKILL.md ] || { tail -20 ~/.local/state/dotfiles-sync.log; false; }'

echo "a new line" >>~/.claude/rules/writing-style.md
check "an edited rule is published" '~/.local/scripts/dotfiles-sync save && git -C /srv/remote.git show main:home/dot_config/ai/rules/writing-style.md | grep "a new line"'
echo "# local edit" >>~/.zshrc
cd /srv/src && git pull -q /srv/remote.git main && echo "# from another machine" >>home/dot_config/tmux/tmux.conf && git commit -qam other && git push -q /srv/remote.git HEAD:main; cd
check "a change of another machine arrives beside a local edit" '~/.local/scripts/dotfiles-sync pull && grep "from another machine" ~/.config/tmux/tmux.conf && grep "local edit" ~/.zshrc'
check "a change outside the AI config is never pushed alone" 'echo x >>~/.claude/rules/writing-style.md; ! ~/.local/scripts/dotfiles-sync save'
git -C ~/dotfiles checkout -q .

echo "INFO second run, without sudo"
sudo rm /etc/sudoers.d/tester
s=$SECONDS; "$B" >/tmp/run2.log 2>&1; rc=$?
echo "INFO second run took $((SECONDS - s)) seconds"
check "a second run needs no root and exits 0" "tail -20 /tmp/run2.log; [ $rc = 0 ]"

echo "INFO repair"
rm -rf ~/.local/share/mise/installs/fd ~/.local/share/nvim/mason/packages/stylua ~/.config/tmux/plugins/tmux-yank ~/.zshenv ~/.local/share/fonts
check "damage is found" '! "$B" --verify-only'
check "a re-run repairs it" '"$B" && "$B" --verify-only'

echo "INFO bad download"
cp -r ~/dotfiles /tmp/bad && sed -i -E 's/(linux-[a-z0-9]+\) echo )[0-9a-f]{8}/\100000000/' /tmp/bad/bootstrap.sh && rm ~/.local/bin/mise
check "a wrong checksum fails the install and installs nothing" '! /tmp/bad/bootstrap.sh && [ ! -e ~/.local/bin/mise ]'
check "the real script recovers" '"$B"'

echo "RESULT $fails failed checks"
[ "$fails" = 0 ]
IN

docker pull -q "$IMAGE" >/dev/null
# systemd needs its own cgroup tree to run as process 1.
docker run -d --name "$NAME" --privileged --cgroupns=private --tmpfs /run --tmpfs /tmp:exec \
	-v "$work:/in:ro" "$IMAGE" bash -c '
	export DEBIAN_FRONTEND=noninteractive
	apt-get update -qq && apt-get install -y -qq systemd systemd-sysv dbus-user-session libpam-systemd sudo git curl ca-certificates >/dev/null 2>&1
	systemctl mask -q systemd-udevd systemd-networkd-wait-online apt-daily.timer apt-daily-upgrade.timer
	bash /in/setup.sh && touch /ready && exec /sbin/init' >/dev/null
for _ in $(seq 120); do
	docker exec "$NAME" sh -c '[ -e /ready ] && systemctl is-system-running 2>/dev/null | grep -qE "running|degraded"' && break
	sleep 1
done

filter=(cat)
[ "${1:-}" = --quiet ] && filter=(grep --line-buffered -E '^(CHECK|INFO|RESULT|        )')
docker exec "$NAME" runuser -l tester -c 'bash /in/checks.sh' 2>&1 | tee "$LOG" | "${filter[@]}" || true
echo "full log: $LOG"
grep -q '^RESULT 0 failed' "$LOG"
