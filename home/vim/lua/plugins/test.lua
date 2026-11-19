-- Tests: neotest (runner + result UI) with rustaceanvim's Rust adapter.
--
-- rustaceanvim owns the rust-analyzer client (its settings stay in
-- config/lsp.lua under vim.lsp.config("rust-analyzer"), which rustaceanvim
-- merges in). Its neotest adapter discovers tests through rust-analyzer's
-- runnables, so a test is runnable from the gutter as soon as the server has
-- indexed the crate. Results (pass/fail signs, failure messages as diagnostics
-- on the failing line, captured output) live for the rest of the session.
--
-- Tests run through cargo-nextest (default.nix), and `running.concurrent =
-- false` below: "run all" splits into one run per file, and concurrent
-- nextest runs would race on the single junit.xml rustaceanvim reads results
-- from, leaving failed tests marked "skipped".

vim.g.rustaceanvim = {
  tools = {
    test_executor = "neotest",
  },
  -- Debugging a test (<leader>Td, :RustLsp debuggables) uses our GDB adapter
  -- (plugins/dap.lua) instead of probing for codelldb / lldb-dap.
  dap = {
    adapter = require("dap").adapters.gdb,
  },
}

-- Workaround (rustaceanvim 9.2.1): build_spec reads `vim.env.HOME`, which
-- errors in a fast-event context. With sequential runs every file after the
-- first is built from a process-exit callback, so "run all" aborted and neotest
-- marked the whole tree "skipped". Hop back onto the main loop first.
local rust_adapter = require("rustaceanvim.neotest")
local build_spec = rust_adapter.build_spec
rust_adapter.build_spec = function(...)
  require("nio").scheduler()
  return build_spec(...)
end

local neotest = require("neotest")
neotest.setup({
  adapters = { rust_adapter },
  running = { concurrent = false },
  status = { virtual_text = false, signs = true },
  output = { open_on_run = false },
  quickfix = { enabled = false },
  floating = { border = "rounded" },
})

-- ── Keymaps (<leader>T = test) ─────────────────────────────────────────────
local map = vim.keymap.set
map("n", "<leader>Tt", function() neotest.run.run() end, { desc = "Run nearest test" })
map("n", "<leader>Td", function() neotest.run.run({ strategy = "dap" }) end, { desc = "Debug nearest test" })
map("n", "<leader>Tf", function() neotest.run.run(vim.fn.expand("%")) end, { desc = "Run file's tests" })
map("n", "<leader>Ta", function() neotest.run.run(vim.uv.cwd()) end, { desc = "Run all tests" })
map("n", "<leader>Tl", function() neotest.run.run_last() end, { desc = "Re-run last test" })
map("n", "<leader>TS", function() neotest.run.stop() end, { desc = "Stop tests" })
map("n", "<leader>Ts", function() neotest.summary.toggle() end, { desc = "Toggle test summary" })
map("n", "<leader>To", function() neotest.output.open({ enter = true, auto_close = true }) end,
  { desc = "Show test output" })
map("n", "<leader>TO", function() neotest.output_panel.toggle() end, { desc = "Toggle output panel" })
map("n", "]t", function() neotest.jump.next({ status = "failed" }) end, { desc = "Next failed test" })
map("n", "[t", function() neotest.jump.prev({ status = "failed" }) end, { desc = "Previous failed test" })
