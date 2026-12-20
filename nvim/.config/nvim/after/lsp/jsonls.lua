return {
  -- Required lazily so schemastore is only loaded when the server starts
  before_init = function(_, config)
    config.settings.json.schemas = require("schemastore").json.schemas()
  end,
  settings = {
    json = {
      validate = { enable = true },
    },
  },
}
