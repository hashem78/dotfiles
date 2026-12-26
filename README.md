# dotfiles

Personal configuration, managed with [chezmoi](https://www.chezmoi.io/). Works on Ubuntu 24.04 and macOS.

## New machine

```sh
git clone <your remote> ~/dotfiles
cd ~/dotfiles && ./bootstrap.sh
```

`bootstrap.sh` is idempotent. It installs system packages (needs sudo), the Rust toolchain, Neovim via bob, the
runtimes in `~/.config/mise/config.toml` (Node, Python, Java, uv, Codex), Claude Code, tpm and chezmoi. Then it links
everything into `$HOME` and warms up the Neovim plugin and LSP caches. A first run compiles several Rust tools, so
expect it to take a while.

`./bootstrap.sh --verify-only` checks a machine for every required tool without installing or changing anything.

Three steps stay manual:

- `claude` and `codex` each need a login on first start.
- The terminal configs name a Nerd Font (JetBrainsMono), which bootstrap does not install.
- `chsh -s "$(command -v zsh)"` makes zsh the login shell.

`test/bootstrap-in-docker.sh` runs the whole script in a clean Ubuntu 24.04 container and checks the result.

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
