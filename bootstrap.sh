#!/usr/bin/env bash
# Bring a fresh machine up to this dotfiles setup. Idempotent: re-running repairs.
#
#   ./bootstrap.sh                 install everything, then verify
#   ./bootstrap.sh --verify-only   check the machine, change nothing
#
# Exits non-zero when anything it promises is missing. A failed step does not stop
# the later ones; the summary at the end names it. Tested on Ubuntu 24.04
# (test/bootstrap-in-docker.sh).
set -uo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MISE_VERSION=2026.12.19
CLAUDE_CHANNEL=stable
PYRIGHT_VERSION=1.1.414
IMAGEIO_FFMPEG_VERSION=0.8.2

mise_sha256() {
	case "$1" in
	linux-x64) echo 7fee46c8757c9f54917b913f79658f9861b0f9fe02034c415277c94a6958fcf9 ;;
	linux-arm64) echo 7f2ecbb43caa10644b2ecc0f8e8b31a51005632582f93a74d1cbcce374e4c954 ;;
	macos-x64) echo 177958f2fdb405c0172e7d89eea77be0645f3bf88ee7652815fe4d7e98127f39 ;;
	macos-arm64) echo ada2d1804276f4c4b7cd0cd289b54929f385ae2a2a55ac413ca79037da155bcd ;;
	esac
}

export PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
LOG="$STATE/dotfiles-bootstrap.log"
OS="$(uname -s)"
FAILED=()

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# Network steps fail for reasons that pass on their own: a dropped connection, a
# mirror in the middle of a sync, a rate limit.
retry() {
	local n=1 delay=${RETRY_DELAY:-3}
	until "$@"; do
		[ "$n" -ge 4 ] && return 1
		warn "attempt $n failed, trying again in ${delay}s: $*"
		sleep "$delay"
		n=$((n + 1)) delay=$((delay * 3))
	done
}

step() {
	local name=$1
	shift
	"$@" || { warn "FAILED: $name"; FAILED+=("$name"); }
}

download() { retry curl -fsSL --connect-timeout 20 --speed-limit 1000 --speed-time 60 -o "$2" "$1"; }

sha256_of() { if have sha256sum; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

# --- root ------------------------------------------------------------------
# Everything that needs root runs first, so the password is asked for once, at the
# start, and the rest runs unattended.
as_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }

can_sudo() {
	[ "$(id -u)" = 0 ] || sudo -n true 2>/dev/null || { have sudo && (: </dev/tty) 2>/dev/null; }
}

APT_PACKAGES=(
	git zsh tmux curl ca-certificates unzip tar gzip xz-utils
	build-essential  # tree-sitter compiles the Neovim parsers
	ncurses-bin      # tic and infocmp
	python3-venv     # mason builds the Python formatters in a venv
	fontconfig imagemagick
	xclip wl-clipboard  # Neovim, tmux-yank and image paste in Claude Code
)
# A machine with a desktop also gets the i3 session. A server has no xsessions directory.
if [ -d /usr/share/xsessions ]; then
	APT_PACKAGES+=(
		i3 dex xss-lock lxpolkit dunst maim brightnessctl xdotool numlockx rofi
		network-manager-gnome pulseaudio-utils xinput x11-xkb-utils
	)
fi
BREW_PACKAGES=(git zsh tmux starship eza ffmpeg imagemagick git-lfs)

apt_get() {
	# A new Ubuntu machine runs its own upgrades at boot and holds the lock.
	as_root env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a \
		apt-get -o DPkg::Lock::Timeout=900 -o Acquire::Retries=3 "$@"
}

install_system_packages() {
	local p missing=()
	if [ "$OS" = Darwin ]; then
		have brew || { warn "install Homebrew first: https://brew.sh"; return 1; }
		for p in "${BREW_PACKAGES[@]}"; do brew list "$p" >/dev/null 2>&1 || missing+=("$p"); done
		[ ${#missing[@]} -eq 0 ] || retry brew install "${missing[@]}"
		return
	fi
	have apt-get || { warn "only Ubuntu, Debian and macOS are supported"; return 1; }
	for p in "${APT_PACKAGES[@]}"; do
		[ "$(dpkg-query -W -f='${db:Status-Status}' "$p" 2>/dev/null)" = installed ] || missing+=("$p")
	done
	[ ${#missing[@]} -gt 0 ] || return 0
	can_sudo || { warn "need root to install: ${missing[*]}"; return 1; }
	log "installing system packages: ${missing[*]}"
	# An interrupted earlier run leaves packages half configured, and apt refuses to go on.
	as_root dpkg --configure -a
	retry apt_get update -q && retry apt_get install -y -q "${missing[@]}"
}

login_shell() {
	if [ "$OS" = Darwin ]; then dscl . -read "/Users/$(id -un)" UserShell | awk '{print $2}'
	else getent passwd "$(id -un)" | cut -d: -f7; fi
}

set_login_shell() {
	local zsh
	case "$(login_shell)" in */zsh) return 0 ;; esac
	zsh=$(command -v zsh) && can_sudo || return 1
	log "making zsh the login shell"
	as_root chsh -s "$zsh" "$(id -un)"
}

# Linger keeps the user's systemd running with no session open. Without it the sync
# timer stops at logout.
enable_linger() {
	[ "$OS" = Linux ] && [ -d /run/systemd/system ] || return 0
	[ "$(loginctl show-user "$(id -un)" --property=Linger --value 2>/dev/null)" = yes ] && return
	can_sudo || return 1
	log "keeping user services running after logout"
	as_root loginctl enable-linger "$(id -un)"
}

# brightnessctl writes the backlight file, which belongs to the video group.
allow_backlight() {
	[ "$OS" = Linux ] && [ -d /usr/share/xsessions ] || return 0
	case " $(id -nG "$(id -un)") " in *" video "*) return ;; esac
	can_sudo || return 1
	as_root usermod -aG video "$(id -un)"
}

# --- pinned tools ----------------------------------------------------------
# mise/config.toml pins each tool and mise/mise.lock holds its URL and checksum.
install_mise() {
	local platform arch tmp want
	[ "$(mise --version 2>/dev/null | awk '{print $1}')" = "$MISE_VERSION" ] && [ -x "$HOME/.local/bin/mise" ] && return
	case "$(uname -m)" in
	x86_64) arch=x64 ;;
	aarch64 | arm64) arch=arm64 ;;
	*) warn "unsupported processor: $(uname -m)"; return 1 ;;
	esac
	platform=$([ "$OS" = Darwin ] && echo macos || echo linux)-$arch
	log "installing mise $MISE_VERSION for $platform"
	tmp=$(mktemp -d) || return 1
	want=$(mise_sha256 "$platform")
	if download "https://github.com/jdx/mise/releases/download/v$MISE_VERSION/mise-v$MISE_VERSION-$platform.tar.gz" "$tmp/mise.tgz" &&
		[ "$(sha256_of "$tmp/mise.tgz")" = "$want" ] &&
		tar -xzf "$tmp/mise.tgz" -C "$tmp" && mkdir -p "$HOME/.local/bin" &&
		install -m 755 "$tmp/mise/bin/mise" "$HOME/.local/bin/mise"; then
		rm -rf "$tmp"
	else
		warn "mise download failed or its checksum is wrong"
		rm -rf "$tmp"
		return 1
	fi
}

# The shims read ~/.config/mise, and chezmoi is behind one, so this link comes before
# chezmoi can make it.
link_mise_config() {
	local dir="$HOME/.config/mise"
	mkdir -p "$HOME/.config"
	if [ -d "$dir" ] && [ ! -L "$dir" ]; then
		mkdir -p "$STATE/dotfiles-backup" &&
			mv "$dir" "$STATE/dotfiles-backup/mise-$(date -u +%Y%m%dT%H%M%SZ)" || return 1
	fi
	ln -sfn "$DOTFILES/mise" "$dir"
}

mise_install() { (cd "$HOME" && mise install --locked --yes); }

install_tools() {
	link_mise_config || return 1
	log "installing the pinned tools"
	# A shell inside the repo also finds this file as a project config, calls it
	# untrusted and ignores it.
	mise trust "$DOTFILES/mise/config.toml" >/dev/null 2>&1
	retry mise_install
}

install_font() {
	local src="$HOME/.local/share/mise/installs/http-jetbrains-mono-nerd-font/latest" dir
	[ -d "$src" ] || return 1
	if [ "$OS" = Darwin ]; then
		mkdir -p "$HOME/Library/Fonts" && cp -n "$src"/JetBrainsMonoNerdFont*.ttf "$HOME/Library/Fonts/" || true
		return
	fi
	dir="$HOME/.local/share/fonts"
	mkdir -p "$dir" && ln -sfn "$src" "$dir/jetbrains-mono-nerd-font" && fc-cache -f "$dir"
}

ffmpeg_has_h264() { have ffmpeg && ffmpeg -hide_banner -encoders 2>/dev/null | grep libx264 >/dev/null; }

# Screen captures go out as MP4, and the Playwright build encodes only VP8. The wheel
# ships a static ffmpeg with libx264.
install_ffmpeg() {
	local venv="$HOME/.local/share/imageio-ffmpeg" exe
	ffmpeg_has_h264 && return
	log "installing ffmpeg"
	retry uv venv -q --allow-existing "$venv" &&
		retry uv pip install -q --python "$venv/bin/python" "imageio-ffmpeg==$IMAGEIO_FFMPEG_VERSION" &&
		exe=$("$venv/bin/python" -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())') &&
		ln -sfn "$exe" "$HOME/.local/bin/ffmpeg"
}

# The pyright-lsp plugin of Claude Code starts `pyright-langserver` from PATH.
install_pyright() {
	have pyright-langserver && return
	log "installing pyright"
	retry uv tool install -q "pyright==$PYRIGHT_VERSION"
}

install_rust() {
	have cargo && return
	local script
	log "installing Rust"
	script=$(mktemp) && download https://sh.rustup.rs "$script" && retry sh "$script" -y --no-modify-path -q
	local rc=$?
	rm -f "$script"
	return $rc
}

# The newest release, not a pinned one. A re-run updates it.
install_kitty() {
	local app="$HOME/.local/kitty.app" version current arch tmp desktop
	if [ "$OS" = Darwin ]; then
		[ -d /Applications/kitty.app ] || retry brew install --cask kitty
		return
	fi
	current=$("$app/bin/kitty" --version 2>/dev/null | awk '{print $2}')
	# The latest-release page redirects to its tag; the GitHub API has an hourly limit.
	version=$(retry curl -fsSI --connect-timeout 20 -o /dev/null -w '%{redirect_url}' https://github.com/kovidgoyal/kitty/releases/latest |
		sed -n 's#.*/tag/v##p')
	if [ -z "$version" ]; then
		[ -n "$current" ] && warn "could not look up the newest kitty; keeping $current"
		[ -n "$current" ]
		return
	fi
	if [ "$current" != "$version" ]; then
		case "$(uname -m)" in x86_64) arch=x86_64 ;; *) arch=arm64 ;; esac
		log "installing kitty $version"
		tmp=$(mktemp -d "$HOME/.local/kitty.XXXXXX") &&
			download "https://github.com/kovidgoyal/kitty/releases/download/v$version/kitty-$version-$arch.txz" "$tmp/kitty.txz" &&
			mkdir "$tmp/app" && tar -xJf "$tmp/kitty.txz" -C "$tmp/app" && "$tmp/app/bin/kitty" --version >/dev/null &&
			rm -rf "$app" && mv "$tmp/app" "$app" || { rm -rf "$tmp"; return 1; }
		rm -rf "$tmp"
	fi
	mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications" &&
		ln -sfn "$app/bin/kitty" "$HOME/.local/bin/kitty" && ln -sfn "$app/bin/kitten" "$HOME/.local/bin/kitten" || return 1
	# The desktop session does not have ~/.local/bin on PATH before the next login.
	for desktop in kitty.desktop kitty-open.desktop; do
		sed -e "s#^Icon=kitty#Icon=$app/share/icons/hicolor/256x256/apps/kitty.png#" \
			-e "s#Exec=kitty#Exec=$app/bin/kitty#" \
			"$app/share/applications/$desktop" >"$HOME/.local/share/applications/$desktop" || return 1
	done
}

# kitty sets TERM=xterm-kitty. A host without that entry makes tmux refuse to attach
# with "missing or unsuitable terminal: xterm-kitty".
install_kitty_terminfo() {
	infocmp xterm-kitty >/dev/null 2>&1 && return
	mkdir -p "$HOME/.terminfo" && tic -x -o "$HOME/.terminfo" "$DOTFILES/terminfo/xterm-kitty.terminfo"
}

# --- chezmoi ---------------------------------------------------------------
# chezmoi replaces a file that it did not write without a question, so anything
# this machine already had is copied away first.
backup_existing() {
	local target rel dir="$STATE/dotfiles-backup/$(date -u +%Y%m%dT%H%M%SZ)" n=0
	while IFS= read -r target; do
		[ -f "$target" ] && [ ! -L "$target" ] || continue
		chezmoi cat --source="$DOTFILES" "$target" 2>/dev/null | cmp -s - "$target" && continue
		rel=${target#"$HOME"/}
		mkdir -p "$dir/$(dirname "$rel")" && cp -p "$target" "$dir/$rel" || return 1
		n=$((n + 1))
	done < <(chezmoi managed --source="$DOTFILES" --include=files,symlinks --path-style=absolute)
	[ "$n" -eq 0 ] || log "copied $n existing files to $dir"
}

apply_dotfiles() {
	[ -f "$DOTFILES/.chezmoiroot" ] || { warn "$DOTFILES is not this dotfiles repo"; return 1; }
	log "linking the dotfiles"
	mkdir -p "$HOME/.config/chezmoi" "$HOME/.claude" "$HOME/.codex" || return 1
	printf 'sourceDir = "%s"\nmode = "symlink"\n' "$DOTFILES" >"$HOME/.config/chezmoi/chezmoi.toml"
	backup_existing && chezmoi apply --source="$DOTFILES" --force --no-tty
}

# --- agents ----------------------------------------------------------------
install_claude() {
	have claude && return
	local script rc
	log "installing Claude Code ($CLAUDE_CHANNEL)"
	script=$(mktemp) && download https://claude.ai/install.sh "$script" && retry bash "$script" "$CLAUDE_CHANNEL"
	rc=$?
	rm -f "$script"
	return $rc
}

install_claude_plugins() {
	log "installing the Claude Code plugins the settings enable"
	retry "$HOME/.local/scripts/claude-plugins-reconcile"
}

# --- shared AI config sync -------------------------------------------------
# dotfiles-sync commits and rebases, and git refuses both without an identity. For this
# clone only; a global identity, where there is one, wins.
set_repo_identity() {
	[ -d "$DOTFILES/.git" ] || return 0
	git -C "$DOTFILES" config user.email >/dev/null || git -C "$DOTFILES" config user.email hashem.olayano@gmail.com
	git -C "$DOTFILES" config user.name >/dev/null || git -C "$DOTFILES" config user.name "Hashem Alayan"
}

launchd_loaded() { launchctl print "gui/$(id -u)/$1" >/dev/null 2>&1; }

load_launchd_agent() {
	local label="$1"
	local plist="$HOME/Library/LaunchAgents/$label.plist"
	if [ ! -f "$plist" ]; then
		warn "$plist not present; run chezmoi apply first"
		return 1
	fi
	if launchd_loaded "$label"; then
		log "$label launchd agent already loaded"
		return
	fi
	log "loading the $label launchd agent"
	# launchd opens the log paths before the script can create their directory.
	mkdir -p "$HOME/.local/state"
	# A race with a concurrent load still leaves it loaded, so judge by the result.
	launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || launchd_loaded "$label"
}

user_systemd() {
	[ "$OS" = Linux ] && [ -d /run/systemd/system ] || return 1
	export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
	systemctl --user show-environment >/dev/null 2>&1
}

enable_sync_timer() {
	if [ "$OS" = Darwin ]; then load_launchd_agent local.dotfiles-sync; return; fi
	[ -d /run/systemd/system ] || { warn "no systemd here; skipping the sync timer"; return 0; }
	# enable-linger starts the user's systemd in the background.
	local i
	for i in $(seq 30); do user_systemd && break; sleep 1; done
	log "enabling the sync timer"
	systemctl --user daemon-reload && systemctl --user enable --now dotfiles-sync.timer
}

# --- tmux and Neovim -------------------------------------------------------
checkout_plugin() {
	local dir="$HOME/.config/tmux/plugins/${1##*/}" sha=$2
	[ "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" = "$sha" ] && return
	mkdir -p "$dir" && git -C "$dir" init -q &&
		{ git -C "$dir" remote get-url origin >/dev/null 2>&1 || git -C "$dir" remote add origin "https://github.com/$1"; } &&
		retry git -C "$dir" fetch -q --depth 1 origin "$sha" && git -C "$dir" checkout -q --force "$sha" &&
		git -C "$dir" submodule update -q --init --depth 1
}

install_tmux_plugins() {
	local repo sha rc=0
	log "installing the tmux plugins"
	while read -r repo sha; do
		case "$repo" in '' | '#'*) continue ;; esac
		checkout_plugin "$repo" "$sha" || { warn "tmux plugin $repo failed"; rc=1; }
	done <"$DOTFILES/home/dot_config/tmux/plugins.lock"
	return $rc
}

nvim_provision() { (cd "$HOME" && nvim --headless -c "luafile $DOTFILES/scripts/nvim-provision.lua"); }

install_neovim_tools() {
	log "installing the Neovim plugins, language tools and parsers"
	retry nvim_provision
}

# --- verify ----------------------------------------------------------------
verify() {
	local missing=() b plugin sha
	log "verifying the installation"
	for b in git zsh tmux nvim rg fd eza bat fzf lazygit gh mise chezmoi tree-sitter node python3 uv java jdtls \
		cargo claude codex pyright-langserver; do
		have "$b" || missing+=("$b")
	done
	# A shim exists for every tool, installed or not, so ask mise.
	[ -z "$(cd "$HOME" && mise ls --missing 2>/dev/null)" ] || missing+=("mise tools: $(cd "$HOME" && mise ls --missing | awk '{print $1}' | tr '\n' ' ')")
	{ have magick || { have convert && have identify; }; } || missing+=(imagemagick)
	ffmpeg_has_h264 || missing+=("ffmpeg with libx264")
	if [ "$OS" = Darwin ]; then [ -d /Applications/kitty.app ]; else kitty --version >/dev/null 2>&1; fi || missing+=(kitty)
	infocmp xterm-kitty >/dev/null 2>&1 || missing+=("xterm-kitty terminal entry")
	case "$(login_shell)" in */zsh) ;; *) missing+=("zsh as login shell") ;; esac
	[ "$OS" = Darwin ] || fc-list 2>/dev/null | grep 'JetBrainsMono Nerd Font Mono' >/dev/null || missing+=("JetBrainsMono Nerd Font")
	# The agents rewrite their own two files, so a difference there is normal.
	[ -z "$(chezmoi status --exclude=scripts 2>&1 | grep -vE ' \.(claude/settings\.json|codex/config\.toml)$')" ] || missing+=("dotfiles in sync (see: chezmoi status)")
	[ -z "$("$HOME/.local/scripts/claude-plugins-reconcile" --dry-run --quiet 2>&1)" ] || missing+=("Claude Code plugins")
	while read -r plugin sha; do
		case "$plugin" in '' | '#'*) continue ;; esac
		[ "$(git -C "$HOME/.config/tmux/plugins/${plugin##*/}" rev-parse HEAD 2>/dev/null)" = "$sha" ] || missing+=("tmux plugin $plugin")
	done <"$DOTFILES/home/dot_config/tmux/plugins.lock"
	(cd "$HOME" && PROVISION_CHECK=1 nvim --headless -c "luafile $DOTFILES/scripts/nvim-provision.lua") >/dev/null 2>&1 ||
		missing+=("Neovim tools or parsers")
	if [ "$OS" = Darwin ]; then
		launchd_loaded local.dotfiles-sync || missing+=("sync agent")
	elif [ -d /run/systemd/system ]; then
		user_systemd && [ "$(systemctl --user is-active dotfiles-sync.timer)" = active ] || missing+=("sync timer")
		[ "$(loginctl show-user "$(id -un)" --property=Linger --value 2>/dev/null)" = yes ] || missing+=("linger")
	fi
	if [ ${#missing[@]} -gt 0 ]; then
		warn "MISSING:"
		printf '   - %s\n' "${missing[@]}"
		return 1
	fi
	log "everything is installed"
}

next_steps() {
	local todo=()
	gh auth status >/dev/null 2>&1 || todo+=("gh auth login")
	[ -s "$HOME/.claude/.credentials.json" ] || todo+=("claude auth login")
	[ -s "$HOME/.codex/auth.json" ] || todo+=("codex login")
	[ ${#todo[@]} -eq 0 ] || { log "log in once to each of these:"; printf '     %s\n' "${todo[@]}"; }
	log "then start a new terminal, or run: exec zsh -l"
}

preflight() {
	local free
	[ -n "${HOME:-}" ] && [ -w "$HOME" ] || { warn "HOME is not writable"; return 1; }
	[ "$(id -u)" != 0 ] || [ -n "${ALLOW_ROOT:-}" ] || { warn "run this as your own user, not as root"; return 1; }
	have curl || { warn "curl is missing; run: sudo apt-get install -y curl"; return 1; }
	free=$(df -Pk "$HOME" | awk 'NR==2 {print int($4 / 1048576)}')
	[ "$free" -ge 8 ] || { warn "need 8 GB free in $HOME, found $free GB"; return 1; }
}

main() {
	if [ "${1:-}" = --verify-only ]; then verify; return; fi
	preflight || return 1
	mkdir -p "$STATE"
	exec > >(tee -a "$LOG") 2>&1

	step "system packages" install_system_packages
	step "login shell" set_login_shell
	step "user services" enable_linger
	step "brightness keys" allow_backlight
	step "mise" install_mise
	step "pinned tools" install_tools
	step "dotfiles" apply_dotfiles
	step "font" install_font
	step "kitty" install_kitty
	step "kitty terminal entry" install_kitty_terminfo
	step "ffmpeg" install_ffmpeg
	step "pyright" install_pyright
	step "Rust" install_rust
	step "Claude Code" install_claude
	step "Claude Code plugins" install_claude_plugins
	step "tmux plugins" install_tmux_plugins
	step "Neovim" install_neovim_tools
	step "git identity for the sync" set_repo_identity
	step "sync timer" enable_sync_timer

	if verify && [ ${#FAILED[@]} -eq 0 ]; then
		next_steps
		return 0
	fi
	[ ${#FAILED[@]} -eq 0 ] || { warn "failed steps:"; printf '   - %s\n' "${FAILED[@]}"; }
	warn "run $DOTFILES/bootstrap.sh again; it continues where it stopped. Log: $LOG"
	return 1
}

main "$@"
