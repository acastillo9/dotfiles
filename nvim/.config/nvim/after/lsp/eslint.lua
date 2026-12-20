-- Overrides over nvim-lspconfig's eslint defaults (packageManager stays nil for auto-detection)
return {
  settings = {
    useESLintClass = true,
    workingDirectory = {
      mode = "location",
    },
  },
}
