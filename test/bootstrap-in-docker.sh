#!/usr/bin/env bash
# Verify bootstrap.sh end to end on a clean Ubuntu 24.04 container.
#
#   ./test/bootstrap-in-docker.sh            # run, streaming output
#   ./test/bootstrap-in-docker.sh --quiet    # log to /tmp only, print the summary
#
# The repo is copied in, so the clone itself is not tested. A container shares the
# kernel of its host and has no systemd, so neither the kernel nor the sync timer
# is tested here.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE=public.ecr.aws/ubuntu/ubuntu:24.04
NAME=bootstrap-test
LOG=/tmp/bootstrap-test.log

inner() {
	cat <<'INNER'
set -uo pipefail
echo "### baseline packages a real machine would already have"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq && apt-get install -y -qq sudo git curl ca-certificates procps locales >/dev/null 2>&1
. /etc/os-release && echo "  $PRETTY_NAME, $(uname -m), kernel $(uname -r) (the host's)"

useradd -m -s /bin/bash tester
echo 'tester ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/tester
chmod 0440 /etc/sudoers.d/tester
cp -a /mnt/dotfiles /home/tester/dotfiles
rm -rf /home/tester/dotfiles/.git
chown -R tester:tester /home/tester

echo "### running bootstrap.sh as an unprivileged user"
su - tester -c 'cd ~/dotfiles && ./bootstrap.sh'
rc=$?
echo "### bootstrap exit code: $rc"

echo "### independent verification"
su - tester -c 'cd ~/dotfiles && ./bootstrap.sh --verify-only' || true

echo "### are the dotfiles linked?"
su - tester -c '
for p in .zshrc .zshenv .config/nvim/init.lua .config/tmux/tmux.conf .config/mise/config.toml .local/scripts/tmux-sessionizer .local/scripts/ai-fan-out .config/ai/skills/asd-ste100/SKILL.md .config/kitty/kitty.conf .claude/settings.json .codex/config.toml .config/ai/workspace-skills/placements; do
  if [ -L "$HOME/$p" ]; then printf "  LINK %-40s -> %s\n" "$p" "$(readlink "$HOME/$p")"
  elif [ -f "$HOME/$p" ]; then printf "  FILE %-40s\n" "$p"
  else printf "  MISS %-40s\n" "$p"; fi
done'

echo "### are skills placed for both agents?"
su - tester -c '
[ -L ~/.claude/skills/asd-ste100 ] && echo "  LINK claude skill" || echo "  MISS claude skill"
[ -f ~/.codex/skills/asd-ste100/.managed-by-dotfiles ] && echo "  COPY codex skill" || echo "  MISS codex skill"
[ -s ~/.codex/AGENTS.md ] && echo "  FILE codex AGENTS.md" || echo "  MISS codex AGENTS.md"
[ -z "$(~/.local/scripts/ai-fan-out --quiet)" ] && echo "  QUIET second run" || echo "  NOISY second run"'

echo "### does zsh start and resolve tools?"
su - tester -c 'zsh -l -i -c "for t in nvim rg bat eza fd fzf lazygit tmux node java uv claude codex; do printf \"  %-8s %s\n\" \$t \$(command -v \$t || echo MISSING); done"' 2>&1 | grep -E '^  ' || true

echo "### does nvim start with the config?"
su - tester -c '$HOME/.local/share/bob/nvim-bin/nvim --headless -c "lua print(vim.version().major .. \".\" .. vim.version().minor)" -c "qa!"' 2>&1 | tail -2

echo   # nvim can leave its last message without a newline
echo "### FINAL EXIT: $rc"
exit "$rc"
INNER
}

docker rm -f "$NAME" >/dev/null 2>&1 || true
docker pull -q "$IMAGE" >/dev/null

inner >/tmp/bootstrap-test-inner.sh

if [ "${1:-}" = --quiet ]; then
	docker run --rm --name "$NAME" \
		-v "$REPO:/mnt/dotfiles:ro" \
		-v /tmp/bootstrap-test-inner.sh:/run.sh:ro \
		"$IMAGE" bash /run.sh >"$LOG" 2>&1 || true
	sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -E '^(###|==>|!!|  )'
	echo "full log: $LOG"
else
	docker run --rm --name "$NAME" \
		-v "$REPO:/mnt/dotfiles:ro" \
		-v /tmp/bootstrap-test-inner.sh:/run.sh:ro \
		"$IMAGE" bash /run.sh 2>&1 | tee "$LOG" || true
fi

# The checks print their verdicts rather than exiting, so judge the run here.
failures=$(sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -E '^  (MISS|NOISY)|MISSING|^### FINAL EXIT: [1-9]' || true)
if [ -n "$failures" ] || ! grep -q '^### FINAL EXIT: 0' "$LOG"; then
	echo "FAILED:"
	printf '%s\n' "${failures:-no FINAL EXIT line}"
	exit 1
fi
echo "PASSED"
