return {
  settings = {
    html = {
      format = {
        templating = true,
        wrapLineLength = 120,
        wrapAttributes = "auto",
      },
      hover = {
        documentation = true,
        references = true,
      },
    },
    -- Without this the server crashes validating <style> blocks (nvim-lspconfig#3393)
    css = {
      lint = {
        validProperties = {},
      },
    },
  },
}
