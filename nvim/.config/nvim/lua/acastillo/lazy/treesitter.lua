return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    build = ":TSUpdate",
    config = function()
      local nvim_treesitter = require("nvim-treesitter")

      nvim_treesitter.install({
        "angular",
        "astro",
        "bash",
        "css",
        "diff",
        "git_rebase",
        "gitcommit",
        "graphql",
        "html",
        "javascript",
        "jsdoc",
        "json",
        "lua",
        "markdown",
        "markdown_inline",
        "prisma",
        "python",
        "regex",
        "rust",
        "scss",
        "svelte",
        "toml",
        "tsx",
        "typescript",
        "vue",
        "yaml",
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-context",
    event = "VeryLazy",
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {
      max_lines = 3,
      min_window_height = 20,
    },
    keys = {
      {
        "[C",
        function()
          require("treesitter-context").go_to_context()
        end,
        desc = "go to context",
      },
    },
  },
}
