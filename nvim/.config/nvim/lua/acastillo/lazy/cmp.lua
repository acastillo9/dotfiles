return {
  "hrsh7th/nvim-cmp",
  event = "InsertEnter",
  dependencies = {
    "hrsh7th/cmp-nvim-lsp",
    "hrsh7th/cmp-buffer",
    "hrsh7th/cmp-path",
    "L3MON4D3/LuaSnip",
    "saadparwaiz1/cmp_luasnip",
    "nvim-mini/mini.icons",
    "windwp/nvim-autopairs",
  },
  config = function()
    local cmp = require("cmp")
    local luasnip = require("luasnip")
    local mini_icons = require("mini.icons")
    local cmp_autopairs = require("nvim-autopairs.completion.cmp")
    local cmp_select = { behavior = cmp.SelectBehavior.Select }

    local source_names = {
      nvim_lsp = "[LSP]",
      luasnip = "[Snippet]",
      buffer = "[Buffer]",
      path = "[Path]",
    }

    cmp.setup({
      snippet = {
        expand = function(args)
          luasnip.lsp_expand(args.body)
        end,
      },
      window = {
        completion = cmp.config.window.bordered(),
        documentation = cmp.config.window.bordered(),
      },
      mapping = cmp.mapping.preset.insert({
        ["<C-b>"] = cmp.mapping.scroll_docs(-4),
        ["<C-f>"] = cmp.mapping(function(fallback)
          if cmp.visible_docs() then
            cmp.scroll_docs(4)
          elseif vim.lsp.inline_completion.get() then
            return
          else
            fallback()
          end
        end, { "i", "s" }),
        ["<C-Space>"] = cmp.mapping.complete(),
        ["<C-e>"] = cmp.mapping.abort(),
        ["<C-p>"] = cmp.mapping.select_prev_item(cmp_select),
        ["<C-n>"] = cmp.mapping.select_next_item(cmp_select),
        ["<C-y>"] = cmp.mapping.confirm({ select = true }),
        ["<CR>"] = cmp.mapping.confirm({ select = false }),
      }),
      sources = cmp.config.sources({
        { name = "nvim_lsp", priority = 900 },
        { name = "luasnip", priority = 800 },
        { name = "path", priority = 700 },
      }, {
        { name = "buffer", priority = 500 },
      }),
      formatting = {
        format = function(entry, vim_item)
          local icon, hl = mini_icons.get("lsp", vim_item.kind)
          vim_item.kind = string.format("%s %s", icon, vim_item.kind)
          vim_item.kind_hl_group = hl
          vim_item.menu = source_names[entry.source.name]
          return vim_item
        end,
      },
    })

    cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())
  end,
}
