return {
  {
    "mason-org/mason-lspconfig.nvim",
    opts = {
      -- list of servers for mason to install
      ensure_installed = {
        "ts_ls",
        "html",
        "cssls",
        "tailwindcss",
        "svelte",
        "lua_ls",
        "graphql",
        "emmet_ls",
        "prismals",
        "pyright",
        "eslint",
        "rust_analyzer",
        "vue_ls",
        "astro",
        "jsonls",
        "angularls",
        "copilot",
      },
      -- stylua is installed for conform; don't also start it as a language server
      automatic_enable = {
        exclude = { "stylua" },
      },
    },
    dependencies = {
      {
        "mason-org/mason.nvim",
        opts = {
          ui = {
            icons = {
              package_installed = "✓",
              package_pending = "➜",
              package_uninstalled = "✗",
            },
          },
        },
      },
      "neovim/nvim-lspconfig",
    },
  },
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    opts = {
      ensure_installed = {
        "prettier", -- web formatter
        "stylua", -- lua formatter
        "isort", -- python import sorter
        "black", -- python formatter
      },
    },
    dependencies = {
      "mason-org/mason.nvim",
    },
  },
}
