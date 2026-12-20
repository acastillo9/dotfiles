-- Prettier formats first, then the eslint language server (when attached) applies its fixes
local function prettier_then_eslint()
  return { "prettier", lsp_format = "last", name = "eslint" }
end

return {
  "stevearc/conform.nvim",
  event = "BufWritePre",
  cmd = "ConformInfo",
  keys = {
    {
      "<leader>cf",
      function()
        require("conform").format({ async = true })
      end,
      mode = { "n", "v" },
      desc = "Format code",
    },
    {
      "<leader>W",
      function()
        local buf = vim.api.nvim_get_current_buf()
        local previous = vim.b[buf].disable_autoformat
        vim.b[buf].disable_autoformat = true
        local ok, err = pcall(vim.cmd.write)
        vim.b[buf].disable_autoformat = previous
        if not ok then
          vim.notify(tostring(err), vim.log.levels.ERROR)
        end
      end,
      desc = "Write without formatting",
    },
  },
  ---@module "conform"
  ---@type conform.setupOpts
  opts = {
    formatters_by_ft = {
      lua = { "stylua" },
      python = { "isort", "black" },
      javascript = prettier_then_eslint(),
      javascriptreact = prettier_then_eslint(),
      typescript = prettier_then_eslint(),
      typescriptreact = prettier_then_eslint(),
      vue = prettier_then_eslint(),
      svelte = prettier_then_eslint(),
      astro = prettier_then_eslint(),
      htmlangular = prettier_then_eslint(),
      html = { "prettier" },
      css = { "prettier" },
      scss = { "prettier" },
      less = { "prettier" },
      json = { "prettier" },
      jsonc = { "prettier" },
      yaml = { "prettier" },
      markdown = { "prettier" },
      graphql = { "prettier" },
    },
    -- Filetypes without a formatter above (rust, prisma, ...) use their language server
    default_format_opts = {
      lsp_format = "fallback",
    },
    format_on_save = function(bufnr)
      if vim.b[bufnr].disable_autoformat then
        return
      end
      return { timeout_ms = 3000 }
    end,
  },
}
