-- Edge cases: windows, quitting, tabs, focus, bad input.
-- Run: nvim --headless --clean -u NONE -l tests/edge.lua   (from the repo root)
-- setup() is never called here on purpose: :Keyshelf must be safe without it.
vim.opt.rtp:prepend(".")
vim.g.mapleader = " "
-- :Keyshelf opens with the cursor in the search bar; tests that keep working in the code step back.
local function KS() vim.cmd("Keyshelf") if vim.b.keyshelf then vim.cmd("wincmd p") end end
vim.cmd.runtime("plugin/keyshelf.lua")
local api = vim.api
local ks = require("keyshelf")

local function wins() return #api.nvim_tabpage_list_wins(0) end
local function settle() vim.wait(30, function() return false end) end -- let scheduled callbacks run
local function find()
  local s, l
  for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.b[api.nvim_win_get_buf(w)].keyshelf then
      if api.nvim_buf_line_count(api.nvim_win_get_buf(w)) > 1 then l = w else s = w end
    end
  end
  return s, l
end
local function code()
  for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
    if not vim.b[api.nvim_win_get_buf(w)].keyshelf then return w end
  end
end
local function reset()
  ks.close()
  vim.cmd("silent! tabonly | silent! only | enew!")
  settle()
end

-- 1. :q refused (unsaved changes) keeps the sidebar, and works without setup().
vim.cmd("enew")
vim.bo.modified = true
local cur = api.nvim_get_current_win()
KS()
assert(wins() == 3, "1 open")
assert(not pcall(vim.cmd, "quit"), "1 :q refused on a modified buffer")
settle()
assert(wins() == 3, "1 sidebar back after a refused :q")
assert(api.nvim_get_current_win() == cur, "1 focus back in the code window")
vim.bo.modified = false
reset()

-- 2. :q in another tab never touches this tab's sidebar.
ks.setup({ auto_open = false })
KS()
vim.cmd("tabnew")
vim.cmd("quit")
settle()
assert(wins() == 3, "2 sidebar in tab 1 survives :q in tab 2")
reset()

-- 3. Closing the only code window leaves a fresh, normal code window, never a lone sidebar.
vim.wo.number = false
KS()
api.nvim_win_close(code(), true)
settle()
assert(wins() == 3, "3 a code window replaces the closed one")
local c = code()
assert(c and not vim.wo[c].winfixbuf, "3 new code window is not fixed to its buffer")
assert(vim.bo[api.nvim_win_get_buf(c)].buftype == "", "3 new code window holds a normal buffer")
reset()

-- 4. :only from the list closes the whole sidebar, nothing half-open.
KS()
local _, l = find()
api.nvim_set_current_win(l)
vim.cmd("only")
settle()
assert(wins() == 1 and not vim.b.keyshelf, "4 :only in the list leaves just a code window")
KS()
assert(wins() == 3, "4 reopens cleanly after :only")
reset()

-- 5. Typing in the search bar, then jumping to code: text arrives whole, insert mode ends,
--    and the code buffer is untouched.
KS()
local s
s, l = find()
local cw = code()
local before = api.nvim_buf_get_lines(api.nvim_win_get_buf(cw), 0, -1, false)
api.nvim_feedkeys(api.nvim_replace_termcodes(
  "<Cmd>call win_gotoid(" .. s .. ")<CR>abc<Cmd>call win_gotoid(" .. cw .. ")<CR>|", true, false, true), "x", false)
-- "|" is a motion in normal mode; if insert mode leaked into the code window it would be typed.
assert(api.nvim_buf_get_lines(api.nvim_win_get_buf(s), 0, 1, false)[1] == "abc", "5 first letter kept")
assert(vim.deep_equal(before, api.nvim_buf_get_lines(api.nvim_win_get_buf(cw), 0, -1, false)), "5 code untouched")
reset()

-- 6. A newline in a description does not break drawing.
vim.keymap.set("n", "<leader>n", "<Nop>", { desc = "two\nlines" })
KS()
_, l = find()
local found = false
for _, t in ipairs(api.nvim_buf_get_lines(api.nvim_win_get_buf(l), 0, -1, false)) do
  if t:find("two lines", 1, true) then found = true end
end
assert(found, "6 newline in desc shown as a space")
vim.keymap.del("n", "<leader>n")
reset()

-- 7. Sidebar windows do not inherit the code window's display options.
vim.wo.spell, vim.wo.list, vim.wo.colorcolumn = true, true, "80"
KS()
s, l = find()
for _, w in ipairs({ s, l }) do
  assert(not vim.wo[w].spell and not vim.wo[w].list and vim.wo[w].colorcolumn == "", "7 clean sidebar options")
end
vim.wo.spell, vim.wo.list, vim.wo.colorcolumn = false, false, ""
reset()

-- 8. Opened from a float, keys still run in the real code window.
local main = api.nvim_get_current_win()
local ran
vim.keymap.set("n", "<leader>w", function() ran = api.nvim_get_current_win() end, { desc = "Where am I" })
local fl = api.nvim_open_win(api.nvim_create_buf(true, false), true, { relative = "editor", row = 1, col = 1, width = 20, height = 3 })
KS()
api.nvim_win_close(fl, true)
settle()
_, l = find()
api.nvim_set_current_win(l)
for i, t in ipairs(api.nvim_buf_get_lines(api.nvim_win_get_buf(l), 0, -1, false)) do
  if t:find("Where am I", 1, true) then api.nvim_win_set_cursor(l, { i, 0 }) break end
end
api.nvim_feedkeys(api.nvim_replace_termcodes("<CR>", true, false, true), "x", false)
assert(ran == main, "8 key ran in the code window, not the float")
vim.keymap.del("n", "<leader>w")
reset()

-- 9. Bad options are rejected with a clear error; good ones pass.
assert(not pcall(ks.setup, { auto_open = "yes" }), "9 auto_open string rejected")
assert(not pcall(ks.setup, { basic = { { "x" } } }), "9 note without text rejected")
assert(not pcall(ks.setup, { basic = { 42 } }), "9 number in basic rejected")
assert(pcall(ks.setup, { auto_open = false, basic = { "<leader>e", { "i", "insert" } } }), "9 valid setup")

-- 10. Many keymaps: opening and filtering stay fast.
for i = 1, 1500 do vim.keymap.set("n", "<leader>z" .. i, "<Nop>", { desc = "Bulk " .. i }) end
local t0 = vim.uv.hrtime()
KS()
s = find()
for _, q in ipairs({ "b", "bu", "bul", "bulk 14" }) do
  api.nvim_buf_set_lines(api.nvim_win_get_buf(s), 0, -1, false, { q })
  api.nvim_exec_autocmds("TextChanged", { buffer = api.nvim_win_get_buf(s) })
end
local ms = (vim.uv.hrtime() - t0) / 1e6
assert(ms < 1000, ("10 open + 4 searches with 1500 keys took %d ms"):format(ms))
reset()

-- 11. :mksession with the default 'sessionoptions' (includes "blank"): loading the session in a
--     fresh Neovim gives a working sidebar, not empty windows.
vim.o.sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,terminal"
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.cmd("edit " .. dir .. "/code.txt")
KS()
vim.cmd("mksession! " .. dir .. "/s.vim")
local probe = [[lua local r = {} for _, w in ipairs(vim.api.nvim_list_wins()) do local b = vim.api.nvim_win_get_buf(w)
  local n = vim.api.nvim_buf_get_name(b) r[#r+1] = (vim.b[b].keyshelf and "KS" or (n:find("keyshelf://") and "STALE" or (n == "" and "EMPTY" or "FILE")))
  end local f = io.open(vim.env.KS_OUT, "w") f:write(table.concat(r, ",")) f:close()]]
local out = dir .. "/probe.txt"
local res = vim.system({ vim.v.progpath, "--headless", "--clean", "-u", "NONE", "--cmd", "set rtp^=" .. vim.fn.getcwd(),
  "--cmd", "runtime plugin/keyshelf.lua", "-S", dir .. "/s.vim", "+" .. probe, "+qa!" }, { text = true, env = { KS_OUT = out } }):wait()
-- Result goes through a file: Neovim 0.11 prints session-load messages on the same streams.
local raw = table.concat(vim.fn.filereadable(out) == 1 and vim.fn.readfile(out) or {}, "")
local got = vim.split(raw, ",")
table.sort(got)
assert(table.concat(got, ",") == "FILE,KS,KS", "11 session restores code + sidebar, got: " .. raw .. " " .. (res.stderr or ""))
reset()

-- 12. A tab with only a terminal: Enter never types the key into the terminal.
vim.cmd("terminal")
local term = api.nvim_get_current_win()
vim.cmd("only")
local tbuf = api.nvim_get_current_buf()
local sent = false
local orig = vim.api.nvim_chan_send
vim.api.nvim_chan_send = function(...) sent = true return orig(...) end
KS()
_, l = find()
api.nvim_set_current_win(l)
local in_all = false
for i, t in ipairs(api.nvim_buf_get_lines(api.nvim_win_get_buf(l), 0, -1, false)) do
  if in_all and t ~= "" then api.nvim_win_set_cursor(l, { i, 0 }) break end
  if t == "# All" then in_all = true end
end
local msgs = {}
local notify = vim.notify
vim.notify = function(m) msgs[#msgs + 1] = m end
api.nvim_feedkeys(api.nvim_replace_termcodes("<CR>", true, false, true), "x", false)
vim.notify, vim.api.nvim_chan_send = notify, orig
assert(not sent and api.nvim_get_current_win() == l, "12 nothing sent to the terminal, cursor stays in the list")
assert(msgs[1] and msgs[1]:find("no code window", 1, true), "12 says why nothing ran")
ks.close()
vim.cmd("enew!")
pcall(api.nvim_buf_delete, tbuf, { force = true })
reset()

-- 13. :Keyshelf search opens the sidebar if needed and puts the cursor in the search bar,
--     ready to type.
-- Typed like a user: the command, then "gg" (a motion in normal mode; here it must be text).
api.nvim_feedkeys(api.nvim_replace_termcodes(":Keyshelf search<CR>gg", true, false, true), "xt", false)
s = find()
assert(s, "13 sidebar opened")
assert(api.nvim_buf_get_lines(api.nvim_win_get_buf(s), 0, 1, false)[1] == "gg", "13 search bar takes typing")
api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>:Keyshelf search<CR>dd", true, false, true), "xt", false)
assert(api.nvim_buf_get_lines(api.nvim_win_get_buf(s), 0, 1, false)[1] == "dd", "13 a new search starts empty")
api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>/xy<C-u>z", true, false, true), "xt", false)
assert(api.nvim_buf_get_lines(api.nvim_win_get_buf(s), 0, 1, false)[1] == "z", "13 Ctrl-u clears the whole query")
reset()

-- 14. Sidebar options never leak: not into the user's defaults for new splits, not into a code
--     window rebuilt after :only in the list.
reset()
vim.o.number, vim.o.signcolumn, vim.o.wrap = true, "auto", true
KS()
vim.cmd("vsplit")
local sp = api.nvim_get_current_win()
assert(vim.wo[sp].number and vim.wo[sp].signcolumn == "auto" and vim.wo[sp].wrap, "14 a split after opening keeps the user's options")
api.nvim_win_close(sp, true)
_, l = find()
api.nvim_set_current_win(l)
vim.cmd("only")
settle()
local nw = api.nvim_get_current_win()
assert(not vim.b.keyshelf, "14 code window left after :only")
assert(vim.wo[nw].number and not vim.wo[nw].cursorline and vim.wo[nw].foldmethod == "manual"
  and vim.wo[nw].winbar == "" and not vim.wo[nw].winfixwidth and not vim.wo[nw].winfixbuf, "14 rebuilt window has default options")
assert(vim.o.number and vim.o.signcolumn == "auto", "14 global options untouched")
vim.o.number = false
reset()

-- 15. The code window turns into a terminal after opening: Enter must not type into it.
KS()
vim.cmd("terminal")
local tb = api.nvim_get_current_buf()
_, l = find()
api.nvim_set_current_win(l)
in_all = false
for i, t in ipairs(api.nvim_buf_get_lines(api.nvim_win_get_buf(l), 0, -1, false)) do
  if in_all and t ~= "" then api.nvim_win_set_cursor(l, { i, 0 }) break end
  if t == "# All" then in_all = true end
end
msgs = {}
vim.notify = function(m) msgs[#msgs + 1] = m end
api.nvim_feedkeys(api.nvim_replace_termcodes("<CR>", true, false, true), "x", false)
vim.notify = notify
assert(api.nvim_get_current_win() == l and msgs[1] and msgs[1]:find("no code window", 1, true), "15 no keys into the terminal")
ks.close()
vim.cmd("enew!")
pcall(api.nvim_buf_delete, tb, { force = true })
reset()

-- 16. The list keeps no undo history (it is redrawn on every keystroke).
KS()
_, l = find()
assert(vim.bo[api.nvim_win_get_buf(l)].undolevels == -1, "16 no undo on the list")
reset()

-- 17. :q in the code window while a quickfix window stays (Neovim keeps running): the sidebar
--     comes back next to it. (A help window would not keep Neovim open: :q exits.)
vim.cmd("copen")
vim.cmd("wincmd p")
cur = api.nvim_get_current_win()
KS()
vim.cmd("quit")
settle()
assert(find(), "17 sidebar back after :q left a quickfix window")
vim.cmd("cclose")
reset()

-- 18. Bad :Keyshelf argument: an error, and nothing toggles.
msgs = {}
vim.notify = function(m) msgs[#msgs + 1] = m end
vim.cmd("Keyshelf foo")
vim.notify = notify
assert(wins() == 1 and msgs[1] and msgs[1]:find("unknown argument", 1, true), "18 bad argument rejected")
assert(not pcall(ks.setup, { width = 0 }) and not pcall(ks.setup, { width = 2.5 }), "18 bad width rejected")

-- 19. A pasted line break keeps the search bar to one line, cursor at the end.
vim.cmd("Keyshelf search")
s = find()
api.nvim_buf_set_lines(api.nvim_win_get_buf(s), 0, -1, false, { "explorer", "" })
api.nvim_exec_autocmds("TextChangedI", { buffer = api.nvim_win_get_buf(s) })
assert(vim.deep_equal(api.nvim_buf_get_lines(api.nvim_win_get_buf(s), 0, -1, false), { "explorer" }), "19 one-line search bar")
reset()

-- 20. A :split of the list goes away with the sidebar.
KS()
_, l = find()
api.nvim_set_current_win(l)
pcall(vim.cmd, "split")
vim.cmd("wincmd p")
ks.close()
settle()
local stray = 0
for _, w in ipairs(api.nvim_list_wins()) do
  if vim.b[api.nvim_win_get_buf(w)].keyshelf then stray = stray + 1 end
end
assert(stray == 0, "20 no stray sidebar windows after close")
reset()


-- 21. Opening never deletes a user's buffer that happens to use the name.
reset()
local ub = api.nvim_create_buf(true, false)
api.nvim_buf_set_name(ub, "keyshelf://list")
api.nvim_buf_set_lines(ub, 0, -1, false, { "my notes" })
vim.bo[ub].modified = false
KS()
assert(api.nvim_buf_is_valid(ub) and api.nvim_buf_get_lines(ub, 0, 1, false)[1] == "my notes", "21 user buffer kept")
reset()
pcall(api.nvim_buf_delete, ub, { force = true })

-- 22. The sidebar is never bound to the code window or given its winbar/highlights.
vim.wo.scrollbind, vim.wo.cursorbind, vim.wo.winbar, vim.wo.winhighlight = true, true, "BAR", "Normal:Search"
KS()
s, l = find()
for _, w in ipairs({ s, l }) do
  assert(not vim.wo[w].scrollbind and not vim.wo[w].cursorbind and vim.wo[w].winhighlight == "", "22 no binds or highlights")
end
assert(vim.wo[l].winbar == "", "22 list has no winbar")
vim.wo.scrollbind, vim.wo.cursorbind, vim.wo.winbar, vim.wo.winhighlight = false, false, "", ""
reset()

-- 23. :bufdo over many buffers with the sidebar open stays fast (refresh is coalesced).
for i = 1, 2000 do vim.keymap.set("n", "<leader>q" .. i, "<Nop>", { desc = "Bulk " .. i }) end
for i = 1, 150 do vim.cmd("badd ks_bulk_" .. i) end
KS()
local t1 = vim.uv.hrtime()
vim.cmd("silent bufdo let b:x = 1")
local ms2 = (vim.uv.hrtime() - t1) / 1e6
assert(ms2 < 500, ("23 :bufdo over 150 buffers took %d ms"):format(ms2))
reset()

-- 24. persistence.nvim: the open state is saved with the session and restored on load.
reset()
KS()
api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePre" })
assert(vim.g.KeyshelfOpen == 1, "24 open state recorded before save")
api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePost" })
ks.close()
api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePre" })
assert(vim.g.KeyshelfOpen == nil, "24 closed state recorded before save")
api.nvim_exec_autocmds("User", { pattern = "PersistenceSavePost" })
vim.g.KeyshelfOpen = 1
api.nvim_exec_autocmds("SessionLoadPost", {})
settle()
assert(find() and vim.g.KeyshelfOpen == nil, "24 session load reopens it")
reset()

-- 25. Plain :mksession with the sidebar in tab 2 restores it in tab 2.
vim.o.sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,terminal"
local d2 = vim.fn.tempname()
vim.fn.mkdir(d2, "p")
vim.cmd("edit " .. d2 .. "/one.txt")
vim.cmd("tabnew " .. d2 .. "/two.txt")
KS()
vim.cmd("tabfirst")
vim.cmd("mksession! " .. d2 .. "/s.vim")
local out2 = d2 .. "/probe.txt"
local probe2 = [[lua local r = {} for i, t in ipairs(vim.api.nvim_list_tabpages()) do local n = 0
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(t)) do if vim.b[vim.api.nvim_win_get_buf(w)].keyshelf then n = n + 1 end end
  r[#r+1] = "tab" .. i .. "=" .. n end local f = io.open(vim.env.KS_OUT, "w") f:write(table.concat(r, ",")) f:close()]]
vim.system({ vim.v.progpath, "--headless", "--clean", "-u", "NONE", "--cmd", "set rtp^=" .. vim.fn.getcwd(),
  "--cmd", "runtime plugin/keyshelf.lua", "-S", d2 .. "/s.vim", "+" .. probe2, "+qa!" }, { text = true, env = { KS_OUT = out2 } }):wait()
local raw2 = table.concat(vim.fn.filereadable(out2) == 1 and vim.fn.readfile(out2) or {}, "")
assert(raw2 == "tab1=0,tab2=2", "25 sidebar restored in its own tab, got " .. raw2)
reset()

-- 26. Opening by hand (:Keyshelf / <leader>k) lands in the search bar: typing searches at once.
reset()
api.nvim_feedkeys(api.nvim_replace_termcodes(":Keyshelf<CR>abc", true, false, true), "xt", false)
s = find()
assert(s and api.nvim_buf_get_lines(api.nvim_win_get_buf(s), 0, 1, false)[1] == "abc", "26 open, then type: text is in the search bar")
reset()

-- 27. Loading a session while the cursor is in the sidebar: no E1513, files and sidebar back.
reset()
vim.o.sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,terminal"
local d3 = vim.fn.tempname()
vim.fn.mkdir(d3, "p")
vim.cmd("edit " .. d3 .. "/a.txt")
KS()
vim.cmd("mksession! " .. d3 .. "/s.vim")
local function load(fire)
  _, l = find()
  api.nvim_set_current_win(l)
  if fire then api.nvim_exec_autocmds("User", { pattern = "PersistenceLoadPre" }) end
  local ok, e = pcall(vim.cmd, "source " .. d3 .. "/s.vim")
  settle()
  local names = {}
  for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do names[#names + 1] = vim.fn.fnamemodify(api.nvim_buf_get_name(api.nvim_win_get_buf(w)), ":t") end
  return ok, e, table.concat(names, ",")
end
local ok3, e3, n3 = load(true)
assert(ok3 and n3:find("a.txt", 1, true) and find(), "27 persistence load from the list: " .. tostring(e3) .. " " .. n3)
if vim.fn.has("nvim-0.12") == 1 then
  ok3, e3, n3 = load(false)
  assert(ok3 and n3:find("a.txt", 1, true) and find(), "27 plain :source from the list (0.12+): " .. tostring(e3) .. " " .. n3)
end
reset()

print("keyshelf edge: ok")
