#!/usr/bin/env bash
# One-line install for a new Ubuntu machine:
#   curl -fsSL https://raw.githubusercontent.com/hashem78/dotfiles/main/install.sh | bash
set -euo pipefail

main() {
	local repo="${DOTFILES_REMOTE:-https://github.com/hashem78/dotfiles}" dir="$HOME/dotfiles" n
	if ! command -v git >/dev/null; then
		sudo apt-get -o DPkg::Lock::Timeout=900 update -q
		sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=900 install -y -q git
	fi
	if [ -d "$dir/.git" ]; then
		git -C "$dir" pull --rebase --autostash -q || echo "!! could not update $dir; using it as it is"
	elif [ -e "$dir" ]; then
		echo "!! $dir exists and is not a git clone; move it away first" >&2
		exit 1
	else
		# Clone beside the target, so an interrupted clone never looks finished.
		for n in 1 2 3 4; do
			rm -rf "$dir.partial"
			git clone -q "$repo" "$dir.partial" && break
			[ "$n" -lt 4 ] || exit 1
			sleep $((n * 5))
		done
		mv "$dir.partial" "$dir"
	fi
	exec "$dir/bootstrap.sh"
}

# In a function, so a download that stops halfway runs nothing.
main "$@"
