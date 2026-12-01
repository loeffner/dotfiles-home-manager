-- Colored frame around the focused split. Draws colored borders on the
-- separators between the active window and its neighbors.
require("colorful-winsep").setup({
  border    = "rounded",
  highlight = "#fabd2f", -- gruvbox bright yellow
  excluded_ft = { "TelescopePrompt" },
})

-- Statusline — explicit gruvbox theme so the bar uses warm tones regardless
-- of the (VS Code Dark Modern) syntax colors loaded above.
require("lualine").setup({
  options = {
    theme = "gruvbox",
    icons_enabled = true,
    globalstatus = true,
    section_separators = "",
    component_separators = "",
  },
  sections = {
    lualine_a = { "mode" },
    lualine_b = { "branch", "diff", "diagnostics" },
    lualine_c = { { "filename", path = 1 } },
    lualine_x = { "filetype" },
    lualine_y = { "lsp_status" },
    lualine_z = { "location" },
  },
})

-- Indent guides
require("ibl").setup({
  indent = { char = "│" },
  scope = { enabled = false },
})

-- TODO comments highlighting + search
require("todo-comments").setup({
  signs = false,
})

-- Scrollbar (nvim-scrollbar v2) — gitsigns + diagnostic + search marks.
-- cursor, diagnostic and search providers are on by default; search reads
-- the native / and ? search itself (no hlslens hookup needed).
local function fg(color) return { highlight = { fg = color } } end
require("scrollbar").setup({
  set_highlights = true,
  marks = {
    Search    = fg("#CCA700"), -- editorWarning / find match
    Error     = fg("#F14C4C"), -- editorError
    Warn      = fg("#CCA700"), -- editorWarning
    Info      = fg("#3794FF"), -- editorInfo
    Hint      = fg("#B5CEA8"), -- numbers / hint green
    Misc      = fg("#C586C0"), -- keyword violet
    GitAdd    = fg("#81B88B"), -- gitDecoration.addedResource
    GitChange = fg("#E2C08D"), -- gitDecoration.modifiedResource
    GitDelete = fg("#F48771"), -- gitDecoration.deletedResource
  },
  -- Keyed tables add to the plugin's defaults (a list would replace them).
  exclude = {
    buftypes = { terminal = true },
    filetypes = {
      prompt = true, TelescopePrompt = true, ["neo-tree"] = true,
      noice = true, notify = true,
    },
  },
  providers = { gitsigns = true },
  scrollbar = {
    show = true,
    thumb = {
      text = " ",
      highlight = { bg = "#3c3836" }, -- gruvbox bg1
      blend = 100,
      hide_if_all_visible = true,
    },
  },
})

-- hlslens: shows "[1/12]" virtual text next to the current search match.
require("hlslens").setup({})

local function lens_map(lhs, cmd)
  vim.keymap.set("n", lhs, cmd, { silent = true, noremap = true })
end
lens_map("n",  [[<Cmd>execute('normal! ' . v:count1 . 'nzzzv')<CR><Cmd>lua require('hlslens').start()<CR>]])
lens_map("N",  [[<Cmd>execute('normal! ' . v:count1 . 'Nzzzv')<CR><Cmd>lua require('hlslens').start()<CR>]])
lens_map("*",  [[*<Cmd>lua require('hlslens').start()<CR>]])
lens_map("#",  [[#<Cmd>lua require('hlslens').start()<CR>]])
lens_map("g*", [[g*<Cmd>lua require('hlslens').start()<CR>]])
lens_map("g#", [[g#<Cmd>lua require('hlslens').start()<CR>]])

-- Clear hlslens overlay when clearing search highlight.
vim.keymap.set("n", "<Esc>", function()
  vim.cmd("noh")
  pcall(function() require("hlslens").stop() end)
end, { silent = true, desc = "Clear search highlight" })
