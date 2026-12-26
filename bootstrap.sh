#!/usr/bin/env bash
# Bring a fresh machine up to this dotfiles setup. Idempotent: re-running is a no-op.
#
#   git clone <your remote> ~/dotfiles
#   cd ~/dotfiles && ./bootstrap.sh
#
# Tested on Ubuntu 24.04 (test/bootstrap-in-docker.sh). Every Rust-based tool
# comes from cargo on all platforms rather than being split per distro, because
# the distro packages lag or rename the binaries (Ubuntu ships bat as batcat and
# fd as fdfind).
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# bob and mise install outside the usual bin dirs, and verify() has to see them.
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.local/share/bob/nvim-bin:$HOME/.local/share/mise/shims:$PATH"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# --- system packages -------------------------------------------------------
# Required packages are installed as one transaction and must succeed. Optional
# ones are attempted individually, because a single unavailable package must not
# abort the run. Ubuntu 24.04 has no lazygit package, so it comes from
# install_lazygit. Installed-package checks, so a re-run never needs sudo.
pkg_installed() {
	case "$1" in
	dnf) rpm -q "$2" >/dev/null 2>&1 ;;
	apt) dpkg -s "$2" >/dev/null 2>&1 ;;
	brew) brew list "$2" >/dev/null 2>&1 ;;
	esac
}

# Root can be had without a prompt: already root, passwordless sudo, or a
# terminal to type the password into.
can_sudo() {
	[ "$(id -u)" = 0 ] || sudo -n true 2>/dev/null || [ -t 0 ]
}

install_system_packages() {
	local required optional pm p
	if have dnf; then
		pm=dnf
		# ImageMagick here is v6: it provides convert and identify, which is what
		# image.nvim's magick_cli processor needs. There is no magick binary.
		required=(git zsh tmux unzip gcc tar gzip)
		optional=(ImageMagick)
	elif have apt-get; then
		pm=apt
		# ncurses-bin: tic and infocmp. xz-utils: the node tarball mise unpacks.
		# python3-venv: mason builds the Python formatters in a venv.
		required=(git zsh tmux unzip curl build-essential tar gzip xz-utils ncurses-bin python3-venv)
		# xclip and wl-clipboard: clipboard for Neovim, tmux-yank and image paste in
		# Claude Code, on X11 and Wayland.
		optional=(imagemagick xclip wl-clipboard)
	elif have brew; then
		pm=brew
		# starship is the macOS prompt; .zshrc skips it where it is absent.
		required=(git zsh tmux starship)
		optional=(imagemagick git-lfs)
	else
		warn "no supported package manager; install manually: git zsh tmux ImageMagick gcc"
		return
	fi

	local missing=() missing_opt=()
	for p in "${required[@]}"; do pkg_installed "$pm" "$p" || missing+=("$p"); done
	for p in "${optional[@]}"; do pkg_installed "$pm" "$p" || missing_opt+=("$p"); done
	if [ ${#missing[@]} -eq 0 ] && [ ${#missing_opt[@]} -eq 0 ]; then
		log "system packages already installed via $pm"
		return
	fi
	if [ "$pm" != brew ] && ! can_sudo; then
		warn "sudo needs a password and there is no terminal; skipping system packages"
		[ ${#missing[@]} -eq 0 ] || warn "MISSING REQUIRED, install by hand: ${missing[*]}"
		[ ${#missing_opt[@]} -eq 0 ] || warn "missing optional: ${missing_opt[*]}"
		return
	fi
	[ "$pm" = apt ] && sudo apt-get update

	if [ ${#missing[@]} -gt 0 ]; then
		log "installing required system packages via $pm: ${missing[*]}"
		case "$pm" in
		dnf) sudo dnf install -y "${missing[@]}" ;;
		apt) sudo apt-get install -y "${missing[@]}" ;;
		brew) brew install "${missing[@]}" ;;
		esac
	fi

	for p in "${missing_opt[@]}"; do
		log "installing optional package $p"
		case "$pm" in
		dnf) sudo dnf install -y "$p" || warn "$p unavailable via dnf" ;;
		apt) sudo apt-get install -y "$p" || warn "$p unavailable via apt" ;;
		brew) brew install "$p" || warn "$p unavailable via brew" ;;
		esac
	done
}

# lazygit ships prebuilt release tarballs, which is the only portable source.
install_lazygit() {
	have lazygit && return
	if have brew; then
		brew install lazygit || warn "lazygit install failed"
		return
	fi
	local arch os
	os=$(uname -s | tr '[:upper:]' '[:lower:]')
	case "$(uname -m)" in
	aarch64 | arm64) arch=arm64 ;;
	x86_64) arch=x86_64 ;;
	*) warn "unknown arch $(uname -m); skipping lazygit"; return ;;
	esac
	# The latest release page redirects to its tag. The GitHub API gives the same
	# answer but allows only 60 calls an hour per address.
	local ver
	ver=$(curl -fsSI -o /dev/null -w '%{redirect_url}' https://github.com/jesseduffield/lazygit/releases/latest |
		sed -nE 's#.*/releases/tag/v?([0-9][^/]*)$#\1#p') || true
	if [ -z "${ver:-}" ]; then
		warn "could not determine lazygit version; skipping"
		return
	fi
	log "installing lazygit $ver for $arch"
	local tmp
	tmp=$(mktemp -d)
	if curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${ver}/lazygit_${ver}_${os}_${arch}.tar.gz" |
		tar -xz -C "$tmp" lazygit; then
		mkdir -p "$HOME/.local/bin"
		install -m 755 "$tmp/lazygit" "$HOME/.local/bin/lazygit"
	else
		warn "lazygit download failed"
	fi
	rm -rf "$tmp"
}

# zsh-defer runs completion setup after the first prompt. macOS only: .zshrc
# runs the same setup inline where it is absent.
install_zsh_defer() {
	[ "$(uname -s)" = Darwin ] || return 0
	local dir="$HOME/.local/share/zsh-defer"
	[ -d "$dir" ] && return
	log "cloning zsh-defer"
	git clone --depth 1 https://github.com/romkatv/zsh-defer "$dir" || warn "zsh-defer clone failed"
}

# --- rust, then the CLI tools the shell aliases depend on -------------------
install_rust_toolchain() {
	if ! have cargo; then
		log "installing rustup"
		curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
		# shellcheck disable=SC1091
		. "$HOME/.cargo/env"
	fi
	# crate:binary, because the names diverge (ripgrep ships rg, fd-find ships fd).
	# --locked is required, not cosmetic: without it cargo resolves newer
	# transitive deps than the crate was released against, and eza in particular
	# fails to compile against a newer palette.
	# tree-sitter-cli: tree-sitter-manager.nvim shells out to it to build parsers.
	for pair in bob-nvim:bob ripgrep:rg eza:eza fd-find:fd bat:bat tree-sitter-cli:tree-sitter; do
		have "${pair#*:}" || { log "cargo install ${pair%%:*}"; cargo install --locked "${pair%%:*}"; }
	done
}

# nvim comes from bob rather than a package manager, because the config targets
# 0.12 (vim.pack, vim.lsp.config) which distros do not ship yet.
install_neovim() {
	if ! [ -x "$HOME/.local/share/bob/nvim-bin/nvim" ]; then
		log "installing neovim via bob"
		bob install stable
		bob use stable
	fi
}

# --- mise-managed runtimes -------------------------------------------------
# Versions are declared in home/dot_config/mise/config.toml, which chezmoi links
# into place. `mise install` reads that file. Never `mise use -g` here: it would
# rewrite the config and drop the pinned python list.
install_mise() {
	have mise || { log "installing mise"; curl -fsSL https://mise.run | sh; }
}

install_runtimes() {
	log "installing runtimes declared in mise config"
	# Non-fatal on purpose: one unavailable runtime must not abort the whole machine
	# setup. This bit once, when the pinned python 3.8 went EOL and its prebuilds
	# lost GitHub artifact attestations, so mise refused to install it. If that
	# recurs for another version, either drop it from the mise config or set
	# python.github_attestations = false under [settings] there.
	# From PATH, not ~/.local/bin: on macOS mise usually comes from Homebrew.
	# The global config is a link into this repo. In a shell whose directory is inside
	# home/dot_config, mise also finds that file as a project config, calls it untrusted
	# and ignores it, so a hook that starts python or node there fails.
	mise trust "$DOTFILES/home/dot_config/mise/config.toml" >/dev/null 2>&1 || true
	mise install || warn "some mise runtimes failed; see the errors above"
}

ffmpeg_has_h264() {
	have ffmpeg && ffmpeg -hide_banner -encoders 2>/dev/null | grep libx264 >/dev/null
}

# Screen captures go out as MP4, and the Playwright build encodes only VP8. The
# imageio-ffmpeg wheel ships a static build with libx264 for x86_64 and aarch64.
FFMPEG_VENV="$HOME/.local/share/imageio-ffmpeg"
install_ffmpeg() {
	ffmpeg_has_h264 && return 0
	if have brew; then
		brew install ffmpeg || warn "ffmpeg unavailable via brew"
		return 0
	fi
	have uv || { warn "uv absent; cannot install ffmpeg"; return 0; }
	log "installing ffmpeg from the imageio-ffmpeg wheel"
	local exe
	if uv venv -q --allow-existing "$FFMPEG_VENV" &&
		uv pip install -q --python "$FFMPEG_VENV/bin/python" --upgrade imageio-ffmpeg &&
		exe=$("$FFMPEG_VENV/bin/python" -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())'); then
		mkdir -p "$HOME/.local/bin"
		ln -sfn "$exe" "$HOME/.local/bin/ffmpeg"
	else
		warn "ffmpeg install failed"
	fi
}

# --- terminal --------------------------------------------------------------
# kitty sets TERM=xterm-kitty. A host without that entry makes tmux refuse to
# attach with "missing or unsuitable terminal: xterm-kitty".
install_kitty_terminfo() {
	infocmp xterm-kitty >/dev/null 2>&1 && return
	have tic || { warn "tic absent; cannot install the xterm-kitty terminal entry"; return; }
	log "installing the xterm-kitty terminal entry"
	mkdir -p "$HOME/.terminfo"
	tic -x -o "$HOME/.terminfo" "$DOTFILES/terminfo/xterm-kitty.terminfo" ||
		warn "tic failed; run: tic -x -o ~/.terminfo $DOTFILES/terminfo/xterm-kitty.terminfo"
}

# --- Claude Code -------------------------------------------------------------
# The native installer puts claude in ~/.local/bin and updates it in place.
install_claude() {
	have claude && return
	log "installing Claude Code"
	curl -fsSL https://claude.ai/install.sh | bash || warn "Claude Code install failed"
}

# The tracked settings enable plugins from GitHub marketplaces (humanizer,
# prismantis). Claude Code installs enabled plugins by itself only from managed
# or project settings, so the user-scope ones need an explicit install here.
install_claude_plugins() {
	local script="$HOME/.local/scripts/claude-plugins-reconcile"
	[ -x "$script" ] || { warn "$script not present; run chezmoi apply first"; return; }
	have claude || { warn "claude not installed; skipping plugin install"; return; }
	log "installing Claude Code plugins the settings enable"
	"$script" || warn "some Claude Code plugins did not install; re-run $script"
}

# The pyright-lsp plugin only declares the server; it starts `pyright-langserver`
# from PATH, and without it every session reports that the server could not start.
install_pyright() {
	have pyright-langserver && return
	have uv || { warn "uv not installed; skipping pyright (pyright-lsp plugin)"; return; }
	log "installing pyright for the pyright-lsp Claude Code plugin"
	uv tool install pyright || warn "pyright did not install; run: uv tool install pyright"
}

# --- shared AI config sync timer -------------------------------------------
# chezmoi only places the unit files; they still have to be enabled. Linger is
# what makes the timer run when no session is open, which is the whole point of
# a continuous sync. Without it user units stop at logout.
#
# On macOS the same job is a launchd agent. It runs while the user is logged in,
# which on a laptop is always, so there is no linger equivalent to set.
launchd_loaded() { launchctl print "gui/$(id -u)/$1" >/dev/null 2>&1; }

load_launchd_agent() {
	local label="$1"
	local plist="$HOME/Library/LaunchAgents/$label.plist"
	if [ ! -f "$plist" ]; then
		warn "$plist not present; run chezmoi apply first"
		return
	fi
	if launchd_loaded "$label"; then
		log "$label launchd agent already loaded"
		return
	fi
	log "loading the $label launchd agent"
	# launchd opens the log paths before the script can create their directory.
	mkdir -p "$HOME/.local/state"
	# A race with a concurrent load still leaves it loaded, so judge by the result.
	launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || launchd_loaded "$label" ||
		warn "launchctl bootstrap failed; load it by hand: launchctl bootstrap gui/\$(id -u) $plist"
}

enable_sync_timer() {
	if [ "$(uname -s)" = Darwin ]; then
		load_launchd_agent local.dotfiles-sync
		return
	fi
	if ! have systemctl || ! systemctl --user show-environment >/dev/null 2>&1; then
		warn "no systemd user session; skipping the dotfiles-sync timer"
		return
	fi
	if [ ! -f "$HOME/.config/systemd/user/dotfiles-sync.timer" ]; then
		warn "dotfiles-sync.timer not present; run chezmoi apply first"
		return
	fi
	log "enabling the dotfiles-sync pull timer"
	systemctl --user daemon-reload
	systemctl --user enable --now dotfiles-sync.timer

	if [ "$(loginctl show-user "$USER" --property=Linger --value 2>/dev/null)" != yes ]; then
		log "enabling linger so the timer runs without an active session"
		sudo loginctl enable-linger "$USER" || warn "enable-linger failed; timer will only run while logged in"
	fi
}

# --- tmux plugin manager ---------------------------------------------------
# tpm derives its plugin dir from the config location, so with
# ~/.config/tmux/tmux.conf everything lands in ~/.config/tmux/plugins.
install_tpm() {
	local dir="$HOME/.config/tmux/plugins/tpm"
	if [ ! -d "$dir" ]; then
		log "cloning tpm"
		git clone --depth 1 https://github.com/tmux-plugins/tpm "$dir"
	fi
	"$dir/bin/install_plugins" || warn "tpm plugin install reported errors"
}

# --- chezmoi: link everything into place -----------------------------------
install_chezmoi() {
	have chezmoi || { log "installing chezmoi"; sh -c "$(curl -fsLS get.chezmoi.io)" -- -b "$HOME/.local/bin"; }
}

apply_dotfiles() {
	# Guard against a mis-resolved DOTFILES pointing chezmoi at the wrong tree,
	# which would silently manage the wrong files.
	if [ ! -f "$DOTFILES/.chezmoiroot" ]; then
		warn "refusing to configure chezmoi: $DOTFILES is not this dotfiles repo"
		return 1
	fi
	log "configuring chezmoi (source=$DOTFILES, symlink mode)"
	mkdir -p "$HOME/.config/chezmoi"
	cat >"$HOME/.config/chezmoi/chezmoi.toml" <<EOF
sourceDir = "$DOTFILES"
mode = "symlink"
EOF
	log "applying dotfiles"
	# The agents' plugin CLIs rewrite these two files, so on a re-run chezmoi sees a
	# changed target and, without a TTY, aborts the whole apply. The templates own
	# them: overwrite. Everything else keeps chezmoi's default, which asks before
	# overwriting a target that changed since it was last written.
	# On a fresh host the parent dirs do not exist yet, and chezmoi refuses a
	# target whose parent is missing, which aborts before anything is applied.
	mkdir -p "$HOME/.claude" "$HOME/.codex"
	chezmoi apply --source="$DOTFILES" --force \
		"$HOME/.claude/settings.json" "$HOME/.codex/config.toml"
	chezmoi apply --source="$DOTFILES"
}

# --- neovim plugins and LSP servers ---------------------------------------
# vim.pack installs plugins and mason-tool-installer fetches lua_ls, pyright,
# ruff, ts_ls, jdtls, google-java-format, stylua, prettier, black and isort on
# first start.
sync_neovim() {
	log "syncing neovim plugins and mason tools (first run takes a while)"
	"$HOME/.local/share/bob/nvim-bin/nvim" --headless '+qa' || warn "neovim sync reported errors"
}

# --- verify ----------------------------------------------------------------
verify() {
	local missing=() degraded=()
	log "verifying installation"
	for b in git zsh tmux nvim rg fd eza bat fzf mise cargo bob chezmoi tree-sitter; do
		have "$b" || missing+=("$b")
	done
	# Not fatal: these degrade a feature rather than break the shell.
	have lazygit || degraded+=("lazygit (<leader>gg in nvim)")
	infocmp xterm-kitty >/dev/null 2>&1 || degraded+=("xterm-kitty terminal entry (tmux over ssh from kitty)")
	have pyright-langserver || degraded+=("pyright-langserver (pyright-lsp plugin in Claude Code)")
	have claude || degraded+=("claude (Claude Code)")
	have codex || degraded+=("codex (Codex CLI)")
	have java || degraded+=("java (jdtls in nvim)")
	# image.nvim accepts either magick (v7) or convert+identify (v6).
	if ! have magick && ! { have convert && have identify; }; then
		degraded+=("ImageMagick convert+identify (inline images)")
	fi
	ffmpeg_has_h264 || degraded+=("ffmpeg with libx264 (MP4 screen recordings)")
	if [ ${#missing[@]} -eq 0 ]; then
		log "all required tools present"
	else
		warn "MISSING REQUIRED: ${missing[*]}"
		warn "re-run this script, or install the above by hand"
	fi
	[ ${#degraded[@]} -eq 0 ] || warn "degraded: ${degraded[*]}"

	# Shared AI config sync. Continuous operation needs both the timer enabled and
	# linger on; without linger it silently stops at logout.
	if [ "$(uname -s)" = Darwin ]; then
		if launchd_loaded local.dotfiles-sync; then
			log "ai config sync: launchd agent loaded (runs every 30 minutes)"
		else
			warn "ai config sync: launchd agent local.dotfiles-sync not loaded (re-run this script)"
		fi
	elif systemctl --user show-environment >/dev/null 2>&1; then
		local t l
		t=$(systemctl --user is-active dotfiles-sync.timer 2>/dev/null || echo inactive)
		l=$(loginctl show-user "$USER" --property=Linger --value 2>/dev/null || echo unknown)
		if [ "$t" = active ] && [ "$l" = yes ]; then
			log "ai config sync: timer active, linger on (runs continuously)"
		else
			warn "ai config sync: timer=$t linger=$l (want active/yes; re-run this script)"
		fi
	fi
}

main() {
	# --verify-only checks the machine without installing or changing anything.
	if [ "${1:-}" = --verify-only ]; then
		verify
		return
	fi
	# Everything downstream fetches over https, so this is not recoverable.
	have curl || { warn "curl is required to bootstrap; install it first"; return 1; }
	install_system_packages
	install_kitty_terminfo
	install_lazygit
	install_zsh_defer
	install_rust_toolchain
	install_neovim
	install_mise
	install_chezmoi
	apply_dotfiles   # must precede install_runtimes: it links the mise config
	install_runtimes
	install_ffmpeg   # needs uv from install_runtimes
	install_claude
	install_claude_plugins
	install_pyright   # needs uv from install_runtimes
	enable_sync_timer
	install_tpm
	sync_neovim
	verify
	log "done. start a new shell, or: exec zsh"
	if have zsh && [ "${SHELL##*/}" != zsh ]; then
		log "shell is ${SHELL##*/}; switch with: chsh -s \"\$(command -v zsh)\""
	fi
}

main "$@"
