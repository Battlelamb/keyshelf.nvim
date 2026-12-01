-- keyshelf.nvim: a searchable keys sidebar.
-- Layout: a one-line search bar on top, then "Basic" (keys you pin) and "All" (every normal-
-- and visual-mode key that has a description, read live). Enter or double-click runs a key in
-- the code window you came from.
local M = {}

M.config = {
  width = 36,
  -- Open on startup when the screen has at least this many columns. true: always. false: never.
  auto_open = 120,
  -- Pinned keys. A string is a real key, shown with its live description and runnable.
  -- A { keys, text } table is a plain note. Keys that are not mapped are skipped.
  basic = { "<leader><space>", "<leader>e", "<leader>bd", "<leader>gg" },
}

-- The one sidebar: prev (code window), swin/sbuf (search), lwin/lbuf (list),
-- items (cached keys), act (list row -> item).
local S = {}

-- Window options for both sidebar windows. A split copies the code window's options, so every
-- one that could show up in a narrow sidebar is set here.
local WO = {
  winfixwidth = true, winfixbuf = true, number = false, relativenumber = false, signcolumn = "no",
  wrap = false, statuscolumn = "", foldcolumn = "0", spell = false, list = false,
  colorcolumn = "", cursorcolumn = false, scrollbind = false, cursorbind = false, winhighlight = "",
  conceallevel = 0,
}

-- Set only on the sidebar windows. Plain vim.wo[w].x = v also writes the option's global value,
-- which every later split (and the code window rebuilt by ensure_code_window) would inherit.
local LIST_WO = { winbar = "", cursorline = true, foldmethod = "expr", foldexpr = "getline(v:lnum)=~'^# '?'>1':'1'", foldlevel = 99 }
local SEARCH_WO = { winbar = " Search keys (/)", winfixheight = true }

local api = vim.api
local function set_local(w, opts)
  for k, v in pairs(opts) do api.nvim_set_option_value(k, v, { scope = "local", win = w }) end
end
local function valid(w) return w ~= nil and api.nvim_win_is_valid(w) end
local function is_sidebar(w) return w == S.swin or w == S.lwin end
local function tab_of(w) return api.nvim_win_get_tabpage(w) end

-- A code window: a normal split (not a float) showing a normal file buffer.
local function is_code(w)
  if not valid(w) or is_sidebar(w) or api.nvim_win_get_config(w).relative ~= "" then return false end
  local b = api.nvim_win_get_buf(w)
  return vim.bo[b].buftype == "" and not vim.b[b].keyshelf and not api.nvim_buf_get_name(b):find("^keyshelf://")
end

-- The best code window in a tab: the current one, the previous one, then any.
local function code_win(tab)
  local cur = api.nvim_get_current_win()
  if tab_of(cur) == tab and is_code(cur) then return cur end
  local alt = vim.fn.win_getid(vim.fn.winnr("#"))
  if alt ~= 0 and tab_of(alt) == tab and is_code(alt) then return alt end
  for _, w in ipairs(api.nvim_tabpage_list_wins(tab)) do
    if is_code(w) then return w end
  end
end

local function show(lhs) return (lhs:gsub("<Space>", "<sp>"):gsub(" ", "<sp>")) end

local function line(keys, text)
  keys, text = keys:gsub("[\r\n]", " "), text:gsub("[\r\n]", " ")
  return keys .. string.rep(" ", math.max(1, 11 - vim.fn.strdisplaywidth(keys))) .. text
end

local function item(text, lhs, mode) return { text = text, low = vim.fn.tolower(text), lhs = lhs, mode = mode } end

-- mode "x" = visual-only key: marked "(visual)" (also searchable) and run on the last selection.
local function entry(m, mode)
  local text = line(show(m.lhs), (m.desc and m.desc ~= "" and m.desc) or m.rhs or "")
  return item(mode == "x" and text .. " (visual)" or text, m.lhs, mode)
end

-- Runs inside the code window, so its buffer-local keys count.
local function collect()
  local basic = {}
  for _, b in ipairs(M.config.basic) do
    if type(b) == "table" then
      basic[#basic + 1] = item(line(b[1], b[2]))
    else
      local mode, m = "n", vim.fn.maparg(b, "n", false, true)
      if not m.lhs then mode, m = "x", vim.fn.maparg(b, "x", false, true) end
      if m.lhs then basic[#basic + 1] = entry(m, mode) end
    end
  end
  local all, seen = {}, {}
  for _, mode in ipairs({ "n", "x" }) do
    for _, m in ipairs(vim.list_extend(api.nvim_buf_get_keymap(0, mode), api.nvim_get_keymap(mode))) do
      -- lhs+desc: a key mapped in both modes is listed once, as normal.
      -- mode+lhs: a buffer-local key hides the global one it overrides.
      local id = m.lhs .. "\0" .. (m.desc or "")
      if m.desc and m.desc ~= "" and not m.lhs:find("<Plug>") and not seen[id] and not seen[mode .. m.lhs] then
        seen[id], seen[mode .. m.lhs] = true, true
        all[#all + 1] = entry(m, mode)
      end
    end
  end
  table.sort(all, function(a, b) return a.text < b.text end)
  return { basic = basic, all = all }
end

-- Filter the cached keys by the search text. Lines are only rewritten when they change, so
-- folds closed with za survive a refresh that finds nothing new.
local function draw()
  if not (valid(S.lwin) and valid(S.swin) and S.items) then return end
  local q = vim.fn.tolower(vim.trim(api.nvim_buf_get_lines(S.sbuf, 0, 1, false)[1] or ""))
  local out, act = {}, {}
  local function section(title, list)
    out[#out + 1] = title
    for _, it in ipairs(list) do
      if q == "" or it.low:find(q, 1, true) then
        out[#out + 1] = it.text
        act[#out] = it.lhs and it
      end
    end
  end
  if #S.items.basic > 0 then
    section("# Basic", S.items.basic)
    out[#out + 1] = ""
  end
  section("# All", S.items.all)
  S.act = act
  if vim.deep_equal(out, api.nvim_buf_get_lines(S.lbuf, 0, -1, false)) then return end
  vim.bo[S.lbuf].modifiable = true
  api.nvim_buf_set_lines(S.lbuf, 0, -1, false, out)
  vim.bo[S.lbuf].modifiable = false
end

-- Re-read the keys from the code window.
local function refresh()
  if not valid(S.lwin) then return end
  S.items = valid(S.prev) and api.nvim_win_call(S.prev, collect) or collect()
  draw()
end

local pending = false
local function refresh_soon()
  if pending then return end
  pending = true
  vim.schedule(function()
    pending = false
    refresh()
  end)
end

-- The sidebar must never be the only thing left in its tab: add an empty code window first.
local function ensure_code_window()
  local anchor = valid(S.lwin) and S.lwin or valid(S.swin) and S.swin or nil
  if not anchor then return end
  local tab = tab_of(anchor)
  for _, w in ipairs(api.nvim_tabpage_list_wins(tab)) do
    if not is_sidebar(w) and api.nvim_win_get_config(w).relative == "" then return end
  end
  local here = tab == api.nvim_get_current_tabpage()
  -- Full-height on the left when we can (win = -1 is the current tab only).
  local w = api.nvim_open_win(api.nvim_create_buf(true, false), here, { split = "left", win = here and -1 or anchor })
  api.nvim_win_call(w, function() -- a split copies the sidebar's options: back to the user's defaults
    for _, t in ipairs({ WO, LIST_WO, SEARCH_WO }) do
      for o in pairs(t) do vim.cmd("setlocal " .. o .. "<") end
    end
  end)
  if valid(S.lwin) then api.nvim_win_set_width(S.lwin, M.config.width) end
  S.prev = w
end

function M.close()
  ensure_code_window()
  for _, w in ipairs({ S.swin, S.lwin }) do
    if valid(w) then pcall(api.nvim_win_close, w, true) end
  end
  -- Extra windows on the sidebar's buffers (a :split of the list) go with it.
  for _, w in ipairs(api.nvim_list_wins()) do
    if vim.b[api.nvim_win_get_buf(w)].keyshelf then pcall(api.nvim_win_close, w, true) end
  end
  if not valid(S.swin) then S.swin = nil end
  if not valid(S.lwin) then S.lwin = nil end
end

-- After any window closes: keep the pair whole, keep a code window, keep prev pointing at one.
local function heal()
  if not (S.swin or S.lwin) then return end
  if not (valid(S.swin) and valid(S.lwin)) then return M.close() end
  ensure_code_window()
  if not valid(S.prev) then
    S.prev = code_win(tab_of(S.lwin))
    refresh()
  end
end

local function run()
  local it = S.act and S.act[api.nvim_win_get_cursor(0)[1]]
  if not it then return end
  local w = is_code(S.prev) and S.prev or code_win(tab_of(S.lwin))
  -- Never feed keys into a terminal: the program running there would receive them as typing.
  if not w then return vim.notify("keyshelf: no code window in this tab to run " .. it.lhs, vim.log.levels.INFO) end
  api.nvim_set_current_win(w)
  local keys = api.nvim_replace_termcodes(it.lhs, true, false, true)
  if it.mode == "x" then api.nvim_feedkeys("gv", "n", false) end -- the real gv, even if remapped
  api.nvim_feedkeys(keys, "m", false)
end

-- The names let a restored session be recognised (see M.restore_session).
local function scratch(name)
  -- A leftover buffer with this name (from :split in the list, or a loaded session) would make
  -- the name taken; it is only ever an old sidebar buffer, so drop it.
  for _, old in ipairs(api.nvim_list_bufs()) do
    local empty = api.nvim_buf_line_count(old) == 1 and api.nvim_buf_get_lines(old, 0, 1, false)[1] == ""
    if api.nvim_buf_get_name(old) == "keyshelf://" .. name and (vim.b[old].keyshelf or (empty and not vim.bo[old].modified)) then
      pcall(api.nvim_buf_delete, old, { force = true })
    end
  end
  local b = api.nvim_create_buf(false, true)
  pcall(api.nvim_buf_set_name, b, "keyshelf://" .. name)
  vim.bo[b].undolevels = -1 -- redrawn on every keystroke; undo history would only grow
  vim.bo[b].bufhidden = "wipe"
  vim.b[b].keyshelf = true
  vim.b[b].completion = false -- no completion popup over the search bar (blink.cmp)
  return b
end

local function new_win(buf, cfg)
  local w = api.nvim_open_win(buf, false, cfg)
  set_local(w, WO)
  return w
end

local function build()
  S.lbuf, S.sbuf = scratch("list"), scratch("search")
  S.lwin = new_win(S.lbuf, { split = "right", win = -1, width = M.config.width })
  S.swin = new_win(S.sbuf, { split = "above", win = S.lwin, height = 1 })
  set_local(S.swin, SEARCH_WO)
  api.nvim_win_set_height(S.swin, 1)
  set_local(S.lwin, LIST_WO)
  api.nvim_win_call(S.lwin, function()
    vim.fn.matchadd("Special", [[^\S\+]])
    vim.fn.matchadd("Title", "^# .*", 20)
  end)

  local function to_list()
    vim.cmd("stopinsert")
    if valid(S.lwin) then api.nvim_set_current_win(S.lwin) end
  end
  local function map(buf, modes, lhs, fn) vim.keymap.set(modes, lhs, fn, { buffer = buf, nowait = true }) end
  map(S.lbuf, "n", "<CR>", run)
  -- A click below the last line puts the cursor on the last item: only run what was clicked.
  map(S.lbuf, "n", "<2-LeftMouse>", function()
    -- getmousepos().line reports the last line for clicks below the text, so check that the
    -- clicked screen row really is that line's row.
    local mp = vim.fn.getmousepos()
    if mp.winid ~= S.lwin or mp.line == 0 then return end
    if vim.fn.screenpos(S.lwin, mp.line, 1).row == mp.screenrow then run() end
  end)
  map(S.lbuf, "n", "/", function() api.nvim_set_current_win(S.swin) end)
  map(S.lbuf, "n", "q", M.close)
  map(S.sbuf, { "n", "i" }, "<CR>", to_list)
  map(S.sbuf, { "n", "i" }, "<Esc>", to_list)
  map(S.sbuf, "n", "q", M.close)
  -- Vim's insert-mode Ctrl-u only deletes what was typed since entering; a search bar clears all.
  map(S.sbuf, "i", "<C-u>", function()
    api.nvim_buf_set_lines(S.sbuf, 0, -1, false, { "" })
    draw()
  end)
  -- The search bar is for typing: in normal mode letters would run as commands.
  -- Leaving it ends insert mode, so typing never carries over into the code.
  api.nvim_create_autocmd("BufEnter", { buffer = S.sbuf, command = "startinsert!" })
  api.nvim_create_autocmd("WinLeave", { buffer = S.sbuf, command = "stopinsert" })
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = S.sbuf,
    callback = function()
      -- The search bar is one line: a pasted line break would hide the text on a second line.
      local lines = api.nvim_buf_get_lines(S.sbuf, 0, -1, false)
      if #lines > 1 then
        local text = vim.trim(table.concat(lines, " "))
        api.nvim_buf_set_lines(S.sbuf, 0, -1, false, { text })
        if api.nvim_get_current_win() == S.swin then api.nvim_win_set_cursor(S.swin, { 1, #text }) end
      end
      draw()
    end,
  })
end

-- True while the sidebar is closed only so Neovim can quit (see QuitPre).
local closed_for_quit = false

local autocmds = false
local function ensure_autocmds()
  if autocmds then return end
  autocmds = true
  local group = api.nvim_create_augroup("keyshelf", { clear = true })
  local function au(ev, opts) api.nvim_create_autocmd(ev, vim.tbl_extend("force", { group = group }, opts)) end

  au("WinClosed", { callback = function() vim.schedule(heal) end })
  -- Follow the code window you move to, so its buffer-local keys are listed.
  au("BufEnter", {
    callback = function()
      local w = api.nvim_get_current_win()
      if not valid(S.lwin) or tab_of(w) ~= tab_of(S.lwin) then return end
      if is_code(w) then
        S.prev = w
        refresh_soon()
      elseif w == S.prev then
        S.prev = nil -- the code window now shows a terminal or similar: stop targeting it
      end
    end,
  })
  -- Keys mapped after BufEnter (LSP, late plugins) show up when you come back to the list,
  -- or as soon as a language server attaches to the code buffer.
  au("WinEnter", { callback = function() if api.nvim_get_current_win() == S.lwin then refresh() end end })
  au("LspAttach", {
    callback = function(ev)
      if valid(S.prev) and api.nvim_win_get_buf(S.prev) == ev.buf then refresh_soon() end
    end,
  })
  -- Some setups (LazyVim) map LSP keys a moment after LspAttach. A pause in the code window
  -- picks up any key mapped late; draw() skips the redraw when nothing changed.
  au("CursorHold", {
    callback = function()
      if valid(S.lwin) and api.nvim_get_current_win() == S.prev then refresh_soon() end
    end,
  })
  -- :q in the last code window closes the sidebar so Neovim can exit. If the quit is refused
  -- (unsaved changes), Neovim is still running on the next loop and the sidebar comes back.
  au("QuitPre", {
    callback = function()
      local cur, tab = api.nvim_get_current_win(), api.nvim_get_current_tabpage()
      if not valid(S.lwin) or tab_of(S.lwin) ~= tab or is_sidebar(cur) then return end
      for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
        if w ~= cur and is_code(w) then return end
      end
      for _, w in ipairs({ S.swin, S.lwin }) do
        if valid(w) then pcall(api.nvim_win_close, w, true) end
      end
      S.swin, S.lwin = nil, nil
      closed_for_quit = true
      -- Reopen if the tab survived: the quit was refused, or a help/quickfix window is left.
      vim.schedule(function()
        closed_for_quit = false
        if api.nvim_tabpage_is_valid(tab) and tab == api.nvim_get_current_tabpage() and not valid(S.lwin) then
          M.open()
          if valid(cur) then api.nvim_set_current_win(cur) end
        end
      end)
    end,
  })
  -- Sessions: with "blank" in 'sessionoptions' (the Neovim default) the sidebar would be saved
  -- as empty windows. Neovim has no pre-save event; persistence.nvim (LazyVim) has one.
  local reopen = false
  au("User", {
    pattern = "PersistenceSavePre",
    callback = function()
      -- Saved with the session ('sessionoptions' "globals"): the load brings the sidebar back.
      vim.g.KeyshelfOpen = (valid(S.lwin) or closed_for_quit) and 1 or nil
      reopen = valid(S.lwin) and vim.v.exiting == vim.NIL
      M.close()
    end,
  })
  au("User", {
    pattern = "PersistenceSavePost",
    callback = function()
      if reopen then M.open() end
      reopen = false
    end,
  })
end

function M.open()
  ensure_autocmds()
  M.close()
  local tab = api.nvim_get_current_tabpage()
  S.prev = code_win(tab)
  -- Split from the code window, so a call from a float or the tree still lands in the layout.
  local ok, err = pcall(function()
    if valid(S.prev) then api.nvim_win_call(S.prev, build) else build() end
  end)
  if not ok then
    M.close()
    for _, b in ipairs({ S.sbuf, S.lbuf }) do
      if b and api.nvim_buf_is_valid(b) then pcall(api.nvim_buf_delete, b, { force = true }) end
    end
    -- Short message (e.g. "E36: Not enough room"): a long one forces a hit-enter prompt.
    return vim.notify("keyshelf: " .. (tostring(err):match("E%d+:[^\n]*") or tostring(err)), vim.log.levels.WARN)
  end
  refresh()
end

-- Open (if needed) and put the cursor in an empty search bar, ready for a new search.
-- (/ in the list keeps the current text, to refine it.)
function M.search()
  if not (valid(S.swin) and tab_of(S.swin) == api.nvim_get_current_tabpage()) then M.open() end
  if not valid(S.swin) then return end
  api.nvim_buf_set_lines(S.sbuf, 0, -1, false, { "" })
  draw()
  local ok, err = pcall(api.nvim_set_current_win, S.swin)
  if not ok then -- e.g. E11 in the command-line window
    return vim.notify("keyshelf: " .. (tostring(err):match("E%d+:[^\n]*") or tostring(err)), vim.log.levels.WARN)
  end
  -- Leaving terminal mode can undo the startinsert from BufEnter; ask again once things settle.
  vim.schedule(function()
    if api.nvim_get_current_win() == S.swin and vim.fn.mode() ~= "i" then vim.cmd("startinsert!") end
  end)
end

-- :mksession with "blank" (the default) saves the sidebar; loading it recreates its windows as
-- empty buffers named keyshelf://... Close those and open a fresh, working sidebar instead.
function M.restore_session()
  local found -- the tab page the saved sidebar was in
  for _, w in ipairs(api.nvim_list_wins()) do
    local b = api.nvim_win_get_buf(w)
    if not is_sidebar(w) and api.nvim_buf_get_name(b):find("^keyshelf://") then
      found = found or tab_of(w)
      pcall(api.nvim_win_close, w, true)
    end
  end
  for _, b in ipairs(api.nvim_list_bufs()) do
    if not vim.b[b].keyshelf and api.nvim_buf_get_name(b):find("^keyshelf://") then
      pcall(api.nvim_buf_delete, b, { force = true })
    end
  end
  local was_open = vim.g.KeyshelfOpen == 1
  vim.g.KeyshelfOpen = nil
  if not (found or was_open) or valid(S.lwin) then return end
  local here = api.nvim_get_current_tabpage()
  if found and api.nvim_tabpage_is_valid(found) and found ~= here then
    api.nvim_set_current_tabpage(found) -- reopen where it was saved, then come back
    M.open()
    api.nvim_set_current_tabpage(here)
  else
    M.open()
  end
end

-- One sidebar at a time: from another tab page, toggle moves it there instead of closing it.
-- Opening by hand puts the cursor in the search bar, ready to type. (Auto-open, session restore
-- and reopen-after-:q use M.open() and leave the cursor in the code.)
function M.toggle()
  if valid(S.lwin) and tab_of(S.lwin) == api.nvim_get_current_tabpage() then
    M.close()
  else
    M.search()
  end
end

local auto_opened = false
function M.setup(opts)
  local c = vim.tbl_extend("force", M.config, opts or {})
  vim.validate("width", c.width, function(v) return type(v) == "number" and v >= 1 and v % 1 == 0 end, false, "a whole number of columns")
  vim.validate("auto_open", c.auto_open, { "number", "boolean" })
  vim.validate("basic", c.basic, "table")
  for i, b in ipairs(c.basic) do
    vim.validate("basic[" .. i .. "]", b, function(v)
      return type(v) == "string" or (type(v) == "table" and type(v[1]) == "string" and type(v[2]) == "string")
    end, false, 'a key string or { "keys", "text" }')
  end
  M.config = c
  ensure_autocmds()

  -- Auto-open once per session, never in diff mode or as a git commit/rebase editor.
  local function auto()
    local n = c.auto_open
    if auto_opened or n == false or vim.o.diff or #api.nvim_list_uis() == 0 then return end
    if vim.bo.buftype ~= "" or vim.tbl_contains({ "gitcommit", "gitrebase", "man" }, vim.bo.filetype) then return end
    if n == true or vim.o.columns >= n then
      auto_opened = true
      M.open()
    end
  end
  if vim.v.vim_did_enter == 1 then
    vim.schedule(auto)
  elseif package.loaded.lazy then
    -- lazy.nvim setups (LazyVim) map many keys on VeryLazy, after VimEnter.
    api.nvim_create_autocmd("User", { pattern = "VeryLazy", once = true, callback = vim.schedule_wrap(auto) })
  else
    api.nvim_create_autocmd("VimEnter", { once = true, callback = vim.schedule_wrap(auto) })
  end
end

return M
