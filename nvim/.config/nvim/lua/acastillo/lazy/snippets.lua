return {
  "L3MON4D3/LuaSnip",
  event = "InsertEnter",
  version = "v2.*",
  build = "make install_jsregexp",
  dependencies = { "rafamadriz/friendly-snippets" },
  config = function()
    local ls = require("luasnip")
    ls.filetype_extend("javascript", { "jsdoc" })
    require("luasnip.loaders.from_vscode").lazy_load()

    vim.keymap.set({ "i" }, "<C-l>", function()
      ls.expand()
    end, { silent = true, desc = "Expand snippet" })
    vim.keymap.set({ "i", "s" }, "<C-j>", function()
      ls.jump(1)
    end, { silent = true, desc = "Next snippet placeholder" })
    vim.keymap.set({ "i", "s" }, "<C-k>", function()
      ls.jump(-1)
    end, { silent = true, desc = "Prev snippet placeholder" })
    vim.keymap.set({ "i", "s" }, "<C-E>", function()
      if ls.choice_active() then
        ls.change_choice(1)
      end
    end, { silent = true, desc = "Cycle snippet choice" })
  end,
}
