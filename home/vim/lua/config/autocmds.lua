local augroup = function(name)
  return vim.api.nvim_create_augroup("custom_" .. name, { clear = true })
end

-- Highlight on yank
vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup("yank_highlight"),
  callback = function()
    vim.hl.on_yank({ timeout = 200 })
  end,
})

-- Auto-resize splits when window is resized
vim.api.nvim_create_autocmd("VimResized", {
  group = augroup("resize_splits"),
  command = "tabdo wincmd =",
})

-- Restore cursor position
vim.api.nvim_create_autocmd("BufReadPost", {
  group = augroup("restore_cursor"),
  callback = function(args)
    local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
    local line_count = vim.api.nvim_buf_line_count(args.buf)
    if mark[1] > 0 and mark[1] <= line_count then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Temp files may be decrypted secrets (`agenix -e`): keep no undo file and, for
-- the rest of this session, no ShaDa and no system clipboard (cliphist stores it).
local temp_dirs = { "/tmp", "/dev/shm", vim.env.TMPDIR, vim.env.XDG_RUNTIME_DIR }

vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile", "BufWritePre" }, {
  group = augroup("temp_files_private"),
  callback = function(args)
    local path = vim.fn.fnamemodify(args.match, ":p")
    for _, dir in pairs(temp_dirs) do
      if vim.fs.relpath(dir, path) then
        vim.bo[args.buf].undofile = false
        vim.o.shada = ""
        vim.o.clipboard = ""
        return
      end
    end
  end,
})

-- Drop the placeholder [No Name] buffer once a real file is open. `vim .` makes
-- neo-tree swap the directory buffer for an empty one; when a file replaces it
-- in its window, wipe it — but only while it is still untouched (no name, no
-- buftype, unmodified, a single empty line) and no window shows it.
local function is_pristine_scratch(buf)
  return vim.api.nvim_buf_is_valid(buf)
    and vim.bo[buf].buflisted
    and vim.bo[buf].buftype == ""
    and vim.api.nvim_buf_get_name(buf) == ""
    and not vim.bo[buf].modified
    and vim.api.nvim_buf_line_count(buf) == 1
    and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
    and #vim.fn.win_findbuf(buf) == 0
end

vim.api.nvim_create_autocmd("BufEnter", {
  group = augroup("close_empty_buffer"),
  callback = function(args)
    if vim.bo[args.buf].buftype ~= "" or vim.api.nvim_buf_get_name(args.buf) == "" then
      return
    end
    -- Deferred: deleting buffers inside BufEnter can upset the window switch.
    vim.schedule(function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if buf ~= args.buf and is_pristine_scratch(buf) then
          pcall(vim.api.nvim_buf_delete, buf, {})
        end
      end
    end)
  end,
})

-- Trim trailing whitespace on save (everywhere except markdown)
vim.api.nvim_create_autocmd("BufWritePre", {
  group = augroup("trim_whitespace"),
  callback = function()
    if vim.bo.filetype == "markdown" then return end
    local view = vim.fn.winsaveview()
    vim.cmd([[keeppatterns %s/\s\+$//e]])
    vim.fn.winrestview(view)
  end,
})

-- Force-attach Treesitter highlighting per buffer.
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("treesitter_start"),
  callback = function(args)
    local lang = vim.treesitter.language.get_lang(vim.bo[args.buf].filetype)
    if not lang then return end
    pcall(vim.treesitter.start, args.buf, lang)
  end,
})

-- Diff highlight overrides (Diffview-aware).
local diff_group = augroup("diff_highlights")

local function set_diff_highlights()
  vim.opt.fillchars:append({ diff = " " })

  -- VS Code Dark Modern diff washes on gruvbox neutral bgs.
  local gray_bg         = "#3c3836" -- gruvbox bg1
  local gray_fg         = "#928374" -- gruvbox gray
  local red_bg          = "#4B1818" -- diffEditor.removedTextBackground (dim)
  local red_bg_strong   = "#6F1313" -- removed text wash (stronger)
  local green_bg        = "#1B3D1B" -- diffEditor.insertedTextBackground (dim)
  local green_bg_strong = "#2C5A2C" -- inserted text wash (stronger)

  vim.api.nvim_set_hl(0, "DiffAdd",    { bg = green_bg })
  vim.api.nvim_set_hl(0, "DiffDelete", { bg = red_bg })
  vim.api.nvim_set_hl(0, "DiffChange", { bg = gray_bg })
  vim.api.nvim_set_hl(0, "DiffText",   { bg = red_bg_strong })

  vim.api.nvim_set_hl(0, "DiffviewDiffAddAsDelete", { bg = red_bg })
  vim.api.nvim_set_hl(0, "DiffviewDiffAdd",         { bg = green_bg })
  vim.api.nvim_set_hl(0, "DiffviewDiffDelete",      { fg = gray_fg, bg = gray_bg })
  vim.api.nvim_set_hl(0, "DiffviewDiffDeleteDim",   { fg = gray_fg, bg = gray_bg })
  vim.api.nvim_set_hl(0, "DiffviewDiffChange",      { bg = gray_bg })
  vim.api.nvim_set_hl(0, "DiffviewDiffText",        { bg = green_bg_strong })
  vim.api.nvim_set_hl(0, "DiffviewDiffTextDelete",  { bg = red_bg_strong })
end

vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, {
  group = diff_group,
  callback = set_diff_highlights,
})

set_diff_highlights()

-- Highlight trailing whitespace. The highlight group is (re)defined on every
-- ColorScheme so it survives theme changes, and a per-window `matchadd`
-- applies the `\s\+$` pattern. Skip special buffers (no filetype / non-normal
-- buftype) so prompts, terminals and the like stay clean.
local trailing_group = augroup("trailing_whitespace")

vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, {
  group = trailing_group,
  callback = function()
    vim.api.nvim_set_hl(0, "TrailingWhitespace", { bg = "#cc241d" }) -- gruvbox red
  end,
})
vim.api.nvim_set_hl(0, "TrailingWhitespace", { bg = "#cc241d" })

vim.api.nvim_create_autocmd("BufWinEnter", {
  group = trailing_group,
  callback = function()
    local matches = vim.fn.getmatches()
    local has = false
    for _, m in ipairs(matches) do
      if m.group == "TrailingWhitespace" then has = true break end
    end
    if vim.bo.buftype ~= "" then
      -- Special buffer (neo-tree, terminals, prompts): make sure this window
      -- carries no trailing-whitespace match, even if it once held a file.
      for _, m in ipairs(matches) do
        if m.group == "TrailingWhitespace" then vim.fn.matchdelete(m.id) end
      end
    elseif not has then
      vim.fn.matchadd("TrailingWhitespace", [[\s\+$]])
    end
  end,
})
