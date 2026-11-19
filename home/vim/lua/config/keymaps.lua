local map = vim.keymap.set

-- Quality of life
map("i", "jk", "<Esc>", { desc = "Exit insert mode" })
map({ "n", "v" }, "<leader>s", "<cmd>w<cr>", { desc = "Save" })
map("n", "<leader>q", function()
  local bufs = vim.tbl_filter(function(b)
    return vim.bo[b].buflisted
  end, vim.api.nvim_list_bufs())
  if #bufs > 1 then
    require("mini.bufremove").delete(0, false)
  else
    vim.cmd("confirm q")
  end
end, { desc = "Close buffer or quit" })
map("n", "<leader>Q", "<cmd>qa!<cr>", { desc = "Force quit all" })

-- Window navigation
map("n", "<C-h>", "<C-w>h", { desc = "Window left" })
map("n", "<C-j>", "<C-w>j", { desc = "Window down" })
map("n", "<C-k>", "<C-w>k", { desc = "Window up" })
map("n", "<C-l>", "<C-w>l", { desc = "Window right" })

-- Window splits (current buffer stays, opens alongside)
map("n", "<leader>|", "<cmd>vsplit<cr>", { desc = "Split window right" })
map("n", "<leader>-", "<cmd>split<cr>", { desc = "Split window below" })
map("n", "<leader>wd", "<C-w>c", { desc = "Close window" })

-- Buffers (navigation handled by bufferline plugin)
map("n", "<leader>bd", function()
  require("mini.bufremove").delete(0, false)
end, { desc = "Delete buffer" })

-- Move lines
map("n", "<A-j>", "<cmd>m .+1<cr>==", { desc = "Move line down" })
map("n", "<A-k>", "<cmd>m .-2<cr>==", { desc = "Move line up" })
map("v", "<A-j>", ":m '>+1<cr>gv=gv", { desc = "Move selection down" })
map("v", "<A-k>", ":m '<-2<cr>gv=gv", { desc = "Move selection up" })

-- Stay in visual mode after indenting
map("v", "<", "<gv")
map("v", ">", ">gv")

-- Center on half-page jumps
map("n", "<C-d>", "<C-d>zz")
map("n", "<C-u>", "<C-u>zz")

-- Better paste over selection (don't yank replaced text)
map("v", "p", '"_dP')

-- Diagnostics
map("n", "]d", function() vim.diagnostic.jump({ count = 1 }) end, { desc = "Next diagnostic" })
map("n", "[d", function() vim.diagnostic.jump({ count = -1 }) end, { desc = "Previous diagnostic" })
map("n", "<leader>cd", vim.diagnostic.open_float, { desc = "Diagnostic float" })

-- Quickfix
map("n", "]q", "<cmd>cnext<cr>", { desc = "Next quickfix" })
map("n", "[q", "<cmd>cprev<cr>", { desc = "Previous quickfix" })

-- Clipboard
map("n", "<leader>yf", function()
  vim.fn.setreg("+", vim.fn.expand("%:p"))
end, { desc = "Yank file path" })

-- Toggles
map("n", "<leader>tl", function()
  vim.wo.wrap = not vim.wo.wrap
end, { desc = "Toggle line wrap" })
vim.opt.listchars = { tab = "» ", space = "•", nbsp = "␣" }
map("n", "<leader>tw", function()
  vim.wo.list = not vim.wo.list
end, { desc = "Toggle whitespace" })

-- Errors only: hide warnings/info/hints from inline text, signs and
-- underlines, and make ]d/[d skip them. Statusline counts and the Telescope
-- diagnostics picker still list everything.
local errors_only = false
map("n", "<leader>tW", function()
  errors_only = not errors_only
  local severity = errors_only and { min = vim.diagnostic.severity.ERROR } or nil
  local cfg = vim.diagnostic.config() or {}
  local update = {}
  for _, key in ipairs({ "virtual_text", "signs", "underline", "jump" }) do
    local v = cfg[key]
    if v ~= false then
      v = type(v) == "table" and vim.deepcopy(v) or {}
      v.severity = severity
      update[key] = v
    end
  end
  vim.diagnostic.config(update)
  vim.notify(errors_only and "Warnings hidden (errors only)" or "Warnings shown")
end, { desc = "Toggle warnings" })

-- Toggle scroll/cursor bind across windows
map("n", "<leader>wb", function()
  local on = vim.wo.scrollbind
  vim.cmd("windo set " .. (on and "noscrollbind nocursorbind" or "scrollbind cursorbind"))
end, { desc = "Toggle scroll/cursor bind" })
