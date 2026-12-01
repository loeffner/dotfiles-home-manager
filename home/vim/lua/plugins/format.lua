require("conform").setup({
  formatters_by_ft = {
    lua      = { "stylua" },
    nix      = { "nixfmt" },
    c        = { "clang_format" },
    cpp      = { "clang_format" },
    python   = { "ruff_format" },
    rust     = { "rustfmt" },
    json     = { "prettierd" },
    yaml     = { "prettierd" },
    markdown = { "prettierd" },
  },
})

vim.keymap.set({ "n", "v" }, "<leader>cf", function()
  require("conform").format({ async = true, lsp_format = "fallback" })
end, { desc = "Format" })
