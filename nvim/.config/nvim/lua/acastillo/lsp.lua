-- LSP configuration

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("acastillo-lsp-attach", {}),
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not client then
      return
    end

    local bufnr = ev.buf
    local opts = { buffer = bufnr, remap = false }

    -- set keybindings
    vim.keymap.set("n", "K", vim.lsp.buf.hover, vim.tbl_extend("force", opts, { desc = "Hover" }))
    vim.keymap.set(
      { "n", "v" },
      "<leader>ca",
      vim.lsp.buf.code_action,
      vim.tbl_extend("force", opts, { desc = "Code action" })
    )
    vim.keymap.set("n", "<leader>cr", vim.lsp.buf.rename, vim.tbl_extend("force", opts, { desc = "Rename symbol" }))
    vim.keymap.set(
      "n",
      "<leader>wa",
      vim.lsp.buf.add_workspace_folder,
      vim.tbl_extend("force", opts, { desc = "Add workspace folder" })
    )
    vim.keymap.set(
      "n",
      "<leader>wr",
      vim.lsp.buf.remove_workspace_folder,
      vim.tbl_extend("force", opts, { desc = "Remove workspace folder" })
    )
    vim.keymap.set("n", "<leader>wl", function()
      vim.notify(vim.inspect(vim.lsp.buf.list_workspace_folders()), vim.log.levels.INFO)
    end, vim.tbl_extend("force", opts, { desc = "List workspace folders" }))
    vim.keymap.set(
      "n",
      "<leader>cd",
      vim.diagnostic.open_float,
      vim.tbl_extend("force", opts, { desc = "Show line diagnostics" })
    )
    vim.keymap.set(
      "n",
      "<leader>cq",
      vim.diagnostic.setloclist,
      vim.tbl_extend("force", opts, { desc = "Diagnostics to loclist" })
    )
    vim.keymap.set("n", "<leader>rs", "<cmd>lsp restart<CR>", vim.tbl_extend("force", opts, { desc = "Restart LSP" }))

    -- Enable inline completion (<C-f> accept is unified with cmp docs scrolling in lazy/cmp.lua)
    if client:supports_method(vim.lsp.protocol.Methods.textDocument_inlineCompletion, bufnr) then
      vim.lsp.inline_completion.enable(true, { bufnr = bufnr })

      vim.keymap.set(
        "i",
        "<C-G>",
        vim.lsp.inline_completion.select,
        { desc = "LSP: switch inline completion", buffer = bufnr }
      )
    end

    if client:supports_method(vim.lsp.protocol.Methods.textDocument_codeLens, bufnr) then
      vim.lsp.codelens.enable(true, { bufnr = bufnr })
    end
  end,
})

-- Diagnostic configuration
local severity = vim.diagnostic.severity

vim.diagnostic.config({
  severity_sort = true,
  virtual_text = {
    prefix = "●",
    spacing = 2,
    source = "if_many",
    severity = {
      min = severity.WARN,
    },
  },
  signs = {
    text = {
      [severity.ERROR] = " ",
      [severity.WARN] = " ",
      [severity.HINT] = "󰠠 ",
      [severity.INFO] = " ",
    },
  },
  -- Used by the built-in [d / ]d / [D / ]D mappings
  jump = {
    on_jump = function(_, bufnr)
      vim.diagnostic.open_float({ bufnr = bufnr, scope = "cursor", focus = false })
    end,
  },
})
