# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A personal Neovim configuration managed as part of a dotfiles repo. The config lives at `nvim/.config/nvim/` and `~/.config/nvim` is a symlink to that directory. Target: Neovim 0.12+ (uses `vim.lsp.config` / `vim.lsp.enable`, `vim.lsp.inline_completion`, the built-in `:lsp` command, `vim.diagnostic.config({ jump = ... })`, `vim.hl.on_yank`).

## Architecture

Entry point: `init.lua` → `lua/acastillo/init.lua`, which loads in order:
1. `options.lua` — vim options; also disables the node/perl/python3/ruby providers (no remote plugins are used)
2. `mappings.lua` — global keymaps (`<Space>` leader)
3. `autocmds.lua` — yank highlight, trailing-whitespace stripping (skips markdown/diff/gitcommit/mail), treesitter highlighting + folds + indent for every filetype with an installed parser, spell checking (`en_us` + `es`) for markdown/text/gitcommit file buffers
4. `lazy_init.lua` — bootstraps lazy.nvim and auto-imports all specs from `lua/acastillo/lazy/`
5. `lsp.lua` — single `LspAttach` autocmd (keymaps, Copilot inline completion, codelens) and `vim.diagnostic.config`

Plugin specs live in `lua/acastillo/lazy/`. Each file returns a lazy.nvim plugin spec table. `lazy_init.lua` uses `spec = "acastillo.lazy"`, so any `.lua` file in that directory is automatically picked up.

Convention: to temporarily disable a plugin, rename the file with a `.disabled` or `.off` suffix (e.g. `noob.lua.off`) or delete it — lazy.nvim only picks up `.lua` files.

Lua style is defined by `stylua.toml` (2 spaces, 120 columns). Lua is formatted by stylua through conform; lua_ls formatting is disabled.

## Key plugins

- **snacks.nvim** (`lazy/snacks.lua`) — picker/finder, file explorer, lazygit, terminal, notifications, zen mode, scratch buffers, indent guides, scroll, statuscolumn, LSP reference highlighting (`words`, `]]`/`[[`), undo picker (`<leader>su`), toggles under `<leader>u`
- **LSP** — mason + mason-lspconfig (`lazy/mason.lua`) install servers, and mason-lspconfig enables every installed server (`stylua` is excluded; it is only used as a formatter). Servers: `ts_ls`, `eslint`, `html`, `cssls`, `tailwindcss`, `emmet_ls`, `svelte`, `vue_ls`, `astro`, `angularls`, `jsonls` (with schemastore), `lua_ls`, `rust_analyzer`, `pyright`, `graphql`, `prismals`, `copilot`. `lazy/lsp.lua` sets shared capabilities via `vim.lsp.config("*", ...)`; per-server overrides live in `after/lsp/<name>.lua`, and servers without a file use nvim-lspconfig defaults.
- **conform.nvim** (`lazy/conform.lua`) — formatting; see "Format on save"
- **nvim-cmp** (`lazy/cmp.lua`) — completion; sources: nvim_lsp > luasnip > path > buffer
- **Copilot** — the native `copilot` language server with `vim.lsp.inline_completion` (`<C-F>` accept, `<C-G>` next suggestion), plus **sidekick.nvim** (`lazy/ai.lua`) for next edit suggestions (`<Tab>` in normal mode) and AI CLI sessions (`<leader>a*`)
- **harpoon2** (`lazy/harpoon.lua`) — file bookmarks
- **treesitter** (`lazy/treesitter.lua`) — nvim-treesitter `main` branch installs parsers (highlighting is started in `autocmds.lua`) + treesitter-context
- **trouble.nvim** (`lazy/trouble.lua`) — owns `<leader>cs` (symbols), `<leader>cl` (LSP panel), `<leader>xx`/`<leader>xX` (diagnostics)
- **LuaSnip** (`lazy/snippets.lua`) — snippets with friendly-snippets
- **oil.nvim** (`lazy/oil.lua`) — file manager (`<leader>m`); replaces netrw
- **quicker.nvim** (`lazy/quicker.lua`) — quickfix UI; `>`/`<` expand/collapse context, mapped only inside the quickfix window
- **render-markdown.nvim** (`lazy/markdown.lua`) — in-buffer markdown rendering (LaTeX disabled)
- **mini.icons** (`lazy/init.lua`) — icon provider; mocks `nvim-web-devicons` for plugins that require it
- Misc: `nvim-autopairs`, `nvim-ts-autotag`, `nvim-surround`, `vim-tmux-navigator` (`<C-h/j/k/l>`), `catppuccin` (mocha, transparent), `cellular-automaton`. `noob.lua.off` (which-key, hardtime, precognition, vim-be-good) is disabled.

## Important keymaps

**Leader** = `<Space>`

| Key | Action |
|-----|--------|
| `<leader><space>` | Smart file picker (Snacks) |
| `<leader>ff` / `<leader>fg` | Find files / git files |
| `<leader>/` | Grep |
| `<leader>e` | File explorer (Snacks) |
| `<leader>m` | Oil (parent dir) |
| `<leader>gg` | Lazygit (via Snacks) |
| `<c-/>` | Toggle terminal |
| `<leader>ha` / `<leader>hl` | Harpoon add / list |
| `<leader>h1-4` | Harpoon jump to slot |
| `gd` / `gD` / `gR` / `gI` / `gy` | LSP go-to (via Snacks picker) |
| `K` | LSP hover |
| `<C-S>` | Signature help (insert mode, Neovim default) |
| `<leader>ca` | Code action |
| `<leader>cr` | Rename symbol |
| `<leader>cf` | Format (conform, async) |
| `<leader>W` | Write without formatting |
| `<leader>rs` | Restart the buffer's LSP clients (`:lsp restart`) |
| `<leader>cd` | Show diagnostics float |
| `[d` / `]d` | Prev / next diagnostic (Neovim defaults; open a float via `jump.on_jump`) |
| `[q` / `]q` | Prev / next quickfix item (Neovim defaults) |
| `<leader>q` / `<leader>l` | Toggle quickfix / loclist (quicker) |
| `<leader>cs` / `<leader>cl` | Trouble symbols / LSP panel |
| `<leader>xx` / `<leader>xX` | Trouble diagnostics (all / buffer) |
| `<leader>su` | Undo history picker (Snacks) |
| `<leader>uh` / `<leader>us` | Toggle inlay hints / spelling (Snacks) |
| `<leader><leader>` | Source current file |

## Format on save

conform's `format_on_save` runs on every write (3 s timeout). Formatters are chosen per filetype in `lazy/conform.lua`:
- JS/TS, Vue, Svelte, Astro, Angular templates: prettier, then the `eslint` language server applies its fixes when it is attached (`lsp_format = "last"`, `name = "eslint"`)
- HTML, CSS/SCSS/Less, JSON, YAML, Markdown, GraphQL: prettier
- Lua: stylua; Python: isort + black
- Anything else falls back to LSP formatting (`lsp_format = "fallback"`, e.g. rust-analyzer, prismals)

prettier resolves from the project's `node_modules` first, then Mason. `<leader>W` sets `vim.b.disable_autoformat` for a single write, which skips both conform and trailing-whitespace stripping.

## Adding a new plugin

Create a new file in `lua/acastillo/lazy/` returning a valid lazy.nvim spec — it's auto-loaded. No need to register it anywhere else.

## Adding a language server

Add it to `ensure_installed` in `lazy/mason.lua` and put overrides in `after/lsp/<name>.lua`. Overrides are merged over nvim-lspconfig's defaults, but list fields such as `filetypes` replace the default list. Any installed Mason package that maps to an lspconfig server is enabled automatically, even when it was installed by mason-tool-installer; add it to `automatic_enable.exclude` if it should only be a CLI tool.

## Reference page

`docs/reference.html` is a self-contained, human-readable reference for this config (plugins, servers, formatting, options and every keymap). Update it whenever keymaps, plugins, servers or formatters change; the keymap tables are generated from the `GROUPS` array in its `<script>`.
