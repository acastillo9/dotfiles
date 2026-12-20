local yank_group = vim.api.nvim_create_augroup("HighlightYank", {})
local acastillo_group = vim.api.nvim_create_augroup("ACastillo", {})

vim.api.nvim_create_autocmd("TextYankPost", {
  group = yank_group,
  pattern = "*",
  callback = function()
    vim.hl.on_yank({
      higroup = "IncSearch",
      timeout = 40,
    })
  end,
})

local whitespace_skip = { markdown = true, diff = true, gitcommit = true, mail = true }
vim.api.nvim_create_autocmd("BufWritePre", {
  group = acastillo_group,
  callback = function(ev)
    local bo = vim.bo[ev.buf]
    if vim.b[ev.buf].disable_autoformat or bo.buftype ~= "" or not bo.modifiable or bo.binary then
      return
    end
    if whitespace_skip[bo.filetype] then
      return
    end
    local view = vim.fn.winsaveview()
    vim.cmd([[keeppatterns %s/\s\+$//e]])
    vim.fn.winrestview(view)
  end,
})

-- Start treesitter for every filetype that has an installed parser
vim.api.nvim_create_autocmd("FileType", {
  group = acastillo_group,
  callback = function(ev)
    if not pcall(vim.treesitter.start, ev.buf) then
      return
    end
    for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
      vim.wo[win][0].foldmethod = "expr"
      vim.wo[win][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
    end
    local lang = vim.treesitter.language.get_lang(vim.bo[ev.buf].filetype)
    if lang and vim.treesitter.query.get(lang, "indents") then
      vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  group = acastillo_group,
  pattern = { "markdown", "text", "gitcommit" },
  callback = function(ev)
    -- Skip scratch buffers such as LSP hover floats, which also use the markdown filetype
    if vim.bo[ev.buf].buftype ~= "" then
      return
    end
    vim.opt_local.spell = true
    vim.opt_local.spelllang = { "en_us", "es" }
  end,
})
