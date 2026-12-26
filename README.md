# dotfiles

Personal configuration, managed with [chezmoi](https://www.chezmoi.io/). Works on Ubuntu 24.04 and macOS.

## New machine

```sh
curl -fsSL https://raw.githubusercontent.com/hashem78/dotfiles/main/install.sh | bash
```

A new Ubuntu desktop has no `curl`; run `sudo apt-get install -y curl` first.

It asks for the sudo password once, at the start, and then runs alone. At the end it prints the logins that are left
(`gh auth login`, `claude auth login`, `codex login`). On macOS, install [Homebrew](https://brew.sh) first.

`install.sh` clones this repository to `~/dotfiles` and starts `bootstrap.sh`, which:

- installs the system packages (with i3 where there is a desktop), makes zsh the login shell, and keeps user services running after logout;
- installs every tool in `mise/config.toml` at its pinned version, with the checksum from `mise/mise.lock`;
- copies any file it is about to replace to `~/.local/state/dotfiles-backup/`, then links the dotfiles;
- installs the newest kitty, with its launcher entry, and the font;
- installs Claude Code, its plugins, the tmux plugins, and the Neovim plugins, language tools and parsers;
- checks the result, and exits non-zero with a list when anything is missing.

Run `./bootstrap.sh` again at any time. It repairs what is broken and leaves the rest alone.
`./bootstrap.sh --verify-only` only checks. The log is `~/.local/state/dotfiles-bootstrap.log`.

## Versions

| What | Pinned in |
|---|---|
| Command line tools, Node, Python, Java, Codex, jdtls, font | `mise/config.toml` and `mise/mise.lock` |
| mise, pyright, ffmpeg | the top of `bootstrap.sh` |
| Neovim language tools | the mason registry tag in `lua/config/lsp.lua` |
| Neovim plugins | `nvim-pack-lock.json` |
| tmux plugins | `home/dot_config/tmux/plugins.lock` |

Not pinned: kitty (a re-run of `bootstrap.sh` updates it), Ubuntu packages, Rust stable, the Claude Code plugins, and Claude Code itself, which follows its stable
channel and updates itself.

`scripts/update-pins` moves every pin to the newest release. Run the test before you commit the result:

```sh
scripts/update-pins && test/bootstrap-in-docker.sh --quiet
```

The test installs everything on a clean Ubuntu 24.04 with systemd. It also interrupts an install, deletes tools, and
serves a wrong checksum, and checks that the script notices and recovers.

## Layout

Everything chezmoi manages lives under `home/`, which `.chezmoiroot` designates as the source root. Source names carry
chezmoi attributes: `dot_zshrc` becomes `~/.zshrc`.

## Editing

chezmoi runs in `mode = "symlink"`, so each managed file in `$HOME` is a symlink back into this repository. Editing
`~/.config/nvim/init.lua` edits the repo directly. Two cases still need a chezmoi command:

- **Adding a new file.** Symlinks are per file, so a file created in `~/.config/nvim` is not managed until you run
  `chezmoi add <path>`.
- **Renaming or removing.** Change it in `home/`, then `chezmoi apply`.

Templates (`*.tmpl`) are written as real files. Per-OS files are left out through `home/.chezmoiignore`.

## Shared AI config

Rules and skills are shared by Claude Code and Codex from one location, `~/.config/ai/{rules,skills}`, tracked under
`home/dot_config/ai/`. Claude gets symlinks. Codex cannot load a symlinked skill directory, so it gets generated,
read-only copies plus a generated `~/.codex/AGENTS.md`. Always edit the canonical path.

A skill for one project only lives in `home/dot_config/ai/workspace-skills/<name>/`, and the `placements` file there
maps it to directories under `~/development`.

| Command | What it does |
|---|---|
| `ai-fan-out` | place rules and skills for both tools and every project |
| `dotfiles-sync status` | show what would be published, change nothing |
| `dotfiles-sync save` | commit AI config changes, rebase, push |
| `dotfiles-sync pull` | `git pull --rebase`, `chezmoi apply`, `ai-fan-out` |
| `dotfiles-sync log` | recent sync activity (`-f` to follow) |

A pull runs every 30 minutes from the `dotfiles-sync.timer` systemd user unit on Linux and the `local.dotfiles-sync`
launchd agent on macOS. `touch ~/.local/state/dotfiles-sync.pause` holds it off. `save` refuses any change outside
`home/dot_config/ai/`.
