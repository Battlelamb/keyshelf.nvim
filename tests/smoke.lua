-- Run: nvim --headless --clean -u NONE -l tests/smoke.lua   (from the repo root)
vim.opt.rtp:prepend(".")
vim.g.mapleader = " "
-- :Keyshelf opens with the cursor in the search bar; tests that keep working in the code step back.
local function KS() vim.cmd("Keyshelf") if vim.b.keyshelf then vim.cmd("wincmd p") end end
vim.cmd.runtime("plugin/keyshelf.lua")
local ks = require("keyshelf")
ks.setup({ auto_open = false, basic = { "<leader>x", "<leader>missing", { "i / Esc", "type / stop" } } })
local hit = 0
vim.keymap.set("n", "<leader>x", function() hit = hit + 1 end, { desc = "Test action" })

local function wins() return #vim.api.nvim_tabpage_list_wins(0) end
local function list()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local b = vim.api.nvim_win_get_buf(w)
    if vim.b[b].keyshelf and vim.api.nvim_buf_line_count(b) > 1 then return w, vim.api.nvim_buf_get_lines(b, 0, -1, false) end
  end
end
local function search(text)
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local b = vim.api.nvim_win_get_buf(w)
    if vim.b[b].keyshelf and w ~= (list()) then
      vim.api.nvim_buf_set_lines(b, 0, -1, false, { text })
      vim.api.nvim_exec_autocmds("TextChanged", { buffer = b })
    end
  end
end

KS()
assert(wins() == 3, "open: code + search + list")
local _, lines = list()
assert(lines[1] == "# Basic", "basic first")
assert(lines[2]:find("<sp>x") and lines[2]:find("Test action"), "pinned key shows live desc")
assert(lines[3]:find("type / stop"), "note shown; unmapped pin skipped")
assert(vim.tbl_contains(lines, "# All"), "all section")

search("TEST ACT")
local lw
lw, lines = list()
assert(#lines == 5 and lines[2]:find("Test action") and lines[5]:find("Test action"), "case-insensitive filter")

vim.api.nvim_set_current_win(lw)
vim.api.nvim_win_set_cursor(lw, { 2, 0 })
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "x", false)
assert(hit == 1, "Enter runs the key")

KS()
assert(wins() == 1, "toggle closes")
KS()
vim.cmd("tabnew")
KS()
assert(wins() == 3, "toggle in a new tab opens there")
vim.cmd("tabprevious")
assert(wins() == 1, "and leaves the old tab")
print("keyshelf smoke: ok")

-- Follows the code buffer: a buffer-local key shows up after switching to that buffer.
vim.cmd("tabonly")
KS()
vim.cmd("edit ks_test_a")
local b1 = vim.api.nvim_get_current_buf()
vim.keymap.set("n", "<leader>y", "<Nop>", { buffer = 0, desc = "Local only" })
vim.cmd("edit ks_test_b") -- named buffers: an empty unnamed one is reused and loses its maps
vim.wait(30, function() return false end)
assert(not vim.tbl_contains(select(2, list()), "<sp>y      Local only"), "other buffer: no local key")
vim.cmd("buffer " .. b1)
vim.wait(30, function() return false end) -- the refresh after BufEnter is scheduled
assert(vim.tbl_contains(select(2, list()), "<sp>y      Local only"), "local key listed after BufEnter")
-- winfixbuf: :edit in the list window fails instead of replacing the sidebar.
vim.api.nvim_set_current_win((list()))
assert(not pcall(vim.cmd, "edit README.md"), "sidebar window keeps its buffer")
print("keyshelf smoke 2: ok")

-- Visual keys: listed with "(visual)", run on the last selection; a key in both modes is listed once.
vim.cmd("wincmd p")
local vmode
vim.keymap.set("x", "<leader>v", function() vmode = vim.fn.mode() end, { desc = "Visual thing" })
vim.keymap.set({ "n", "x" }, "<leader>b", "<Nop>", { desc = "Both modes" })
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two" })
vim.cmd("normal! Vj\27")
KS() KS() -- reopen so the new keys are read
local lw2, l2 = list()
local row, both = nil, 0
for i, l in ipairs(l2) do
  if l == "<sp>v      Visual thing (visual)" then row = i end
  if l:find("Both modes", 1, true) then both = both + 1 end
end
assert(row, "visual key listed and marked")
assert(both == 1, "key in both modes listed once")
vim.api.nvim_set_current_win(lw2)
vim.api.nvim_win_set_cursor(lw2, { row, 0 })
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "x", false)
assert(vmode == "V", "visual key runs on the last selection, got " .. tostring(vmode))
vim.cmd("normal! \27")

-- persistence.nvim: closed before a save, reopened after.
vim.api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePre" })
assert(wins() == 1, "closed for session save")
vim.api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePost" })
assert(wins() == 3, "reopened after session save")
print("keyshelf smoke 3: ok")
