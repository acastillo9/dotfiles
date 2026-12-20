# AGENTS.md

Personal cross-platform (macOS + Arch Linux) dotfiles repo managed with GNU stow. There is no build, test, or lint step — this is plain config, not a software project.

## Layout & installation

- Each top-level directory is a stow package whose contents mirror `$HOME` (or `/` for system packages like `grub`, `logind`, `ly`). No install script or README exists; symlinks are created manually with `stow` (e.g. `stow nvim`). Don't invent an installer.
- Package shapes:
  - Home-level dotfiles at the package root: `zshrc/.zshrc`, `aerospace/.aerospace.toml`
  - Mixed home + XDG: `tmux/` (`tmux/.tmux.conf` + `tmux/.config/tmux/{scripts,status}/`)
  - Local scripts under `.local/bin/`: `bin/`
  - XDG config under `.config/<app>/`: `nvim`, `ghostty`, `hypr`, `waybar`, `rofi`, `starship`, `swaync`, `swayosd`, `satty`, `wlogout`, `gtk`, `qt6ct`, `kvantum`, `mime`
  - Vault settings: `obsidian/.obsidian/` (`plugins/`, `workspace*.json`, and `graph.json` are gitignored via `obsidian/.obsidian/.gitignore`)
  - System configs (Arch): `grub`, `logind`, `ly`

## Conventions

- Theme is Catppuccin Mocha across the repo (`rofi`, `ghostty`, `waybar`, `hypr`, `swaync`, `swayosd`, `tmux`, `nvim`). Match it when editing color/theme files.
- Font is `JetBrainsMono Nerd Font` (non-Mono) across terminal and desktop configs.
- Keep shared configs cross-platform (`zshrc/.zshrc` branches on `OSTYPE`; `tmux/.tmux.conf` uses OSC 52 clipboard and TPM-managed Catppuccin).
- Never commit secrets or work-specific config. Put machine-local shell env/tokens in `~/.zshrc.local` (sourced automatically if present) and per-machine Ghostty overrides (e.g., `font-size`) in `~/.config/ghostty/local`.

## Neovim (`nvim/`)

- Read `nvim/.config/nvim/CLAUDE.md` before touching Neovim config — it documents the architecture, plugins, and keymaps in detail.
- Plugin specs live in `nvim/.config/nvim/lua/acastillo/lazy/` and are auto-imported by `lazy_init.lua`; any `.lua` file there is picked up. To disable a plugin, rename with a `.disabled`/`.off` suffix (e.g. `noob.lua.off`) — lazy.nvim only loads `.lua` files.
- `nvim/.config/nvim/lazy-lock.json` is a lazy.nvim-generated lockfile — do not hand-edit it.
- Lua formatting is enforced by `nvim/.config/nvim/stylua.toml`.
