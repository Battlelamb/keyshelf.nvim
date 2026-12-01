-- keyshelf.nvim: a searchable keys sidebar.
-- Layout: a one-line search bar on top, then "Basic" (keys you pin) and "All" (every
-- normal-mode key that has a description, read live). Enter or double-click runs a key in
-- the window you came from.
local M = {}

M.config = {
  width = 36,
  -- Open on startup when the screen has at least this many columns. false: never.
  auto_open = 120,
  -- Pinned keys. A string is a real key, shown with its live description and runnable.
  -- A { keys, text } table is a plain note. Keys that are not mapped are skipped.
  basic = { "<leader><space>", "<leader>e", "<leader>bd", "<leader>gg" },
}

local S = {} -- the one open sidebar: prev (code window), swin/sbuf (search), lwin/lbuf (list), act

local function valid(w) return w and vim.api.nvim_win_is_valid(w) end
local function show(lhs) return (lhs:gsub("<Space>", "<sp>"):gsub(" ", "<sp>")) end
local function line(keys, text) return string.format("%-10s %s", keys, text) end

-- Runs inside the code window, so its buffer-local keys count.
local function collect()
  local basic = {}
  for _, b in ipairs(M.config.basic) do
    if type(b) == "table" then
      basic[#basic + 1] = { text = line(b[1], b[2]) }
    else
      local m = vim.fn.maparg(b, "n", false, true)
      if m.lhs then basic[#basic + 1] = { text = line(show(m.lhs), m.desc or m.rhs or ""), lhs = m.lhs } end
    end
  end
  local all, seen = {}, {}
  for _, m in ipairs(vim.list_extend(vim.api.nvim_buf_get_keymap(0, "n"), vim.api.nvim_get_keymap("n"))) do
    if m.desc and m.desc ~= "" and not m.lhs:find("<Plug>") and not seen[m.lhs] then
      seen[m.lhs] = true
      all[#all + 1] = { text = line(show(m.lhs), m.desc), lhs = m.lhs }
    end
  end
  table.sort(all, function(a, b) return a.text < b.text end)
  return { basic = basic, all = all }
end

local function render()
  if not (valid(S.lwin) and valid(S.swin)) then return end
  local q = vim.trim(vim.api.nvim_buf_get_lines(S.sbuf, 0, 1, false)[1] or ""):lower()
  local items = vim.api.nvim_win_call(valid(S.prev) and S.prev or 0, collect)
  local out, act = {}, {}
  local function section(title, list)
    out[#out + 1] = title
    for _, it in ipairs(list) do
      if q == "" or it.text:lower():find(q, 1, true) then
        out[#out + 1] = it.text
        act[#out] = it.lhs
      end
    end
  end
  if #items.basic > 0 then
    section("# Basic", items.basic)
    out[#out + 1] = ""
  end
  section("# All", items.all)
  S.act = act
  vim.bo[S.lbuf].modifiable = true
  vim.api.nvim_buf_set_lines(S.lbuf, 0, -1, false, out)
  vim.bo[S.lbuf].modifiable = false
end

function M.close()
  for _, w in ipairs({ S.swin, S.lwin }) do
    if valid(w) then pcall(vim.api.nvim_win_close, w, true) end
  end
  S.swin, S.lwin = nil, nil
end

local function run()
  local lhs = S.act and S.act[vim.api.nvim_win_get_cursor(0)[1]]
  if not lhs then return end
  if valid(S.prev) then vim.api.nvim_set_current_win(S.prev) end
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(lhs, true, false, true), "m", false)
end

local function scratch()
  local b = vim.api.nvim_create_buf(false, true)
  vim.bo[b].bufhidden = "wipe"
  vim.b[b].keyshelf = true
  vim.b[b].completion = false -- no completion popup over the search bar (blink.cmp)
  return b
end

local function win(buf, cfg)
  local w = vim.api.nvim_open_win(buf, false, cfg)
  -- winfixbuf: a file opened from elsewhere (tree, picker) never lands in the sidebar.
  for k, v in pairs({ winfixwidth = true, winfixbuf = true, number = false, relativenumber = false, signcolumn = "no", wrap = false }) do
    vim.wo[w][k] = v
  end
  return w
end

function M.open()
  M.close()
  S.prev = vim.api.nvim_get_current_win()
  S.lbuf, S.sbuf = scratch(), scratch()
  S.lwin = win(S.lbuf, { split = "right", win = -1, width = M.config.width })
  S.swin = win(S.sbuf, { split = "above", win = S.lwin, height = 1 })
  vim.wo[S.swin].winbar = " Search keys (/)"
  vim.wo[S.swin].winfixheight = true
  vim.api.nvim_win_set_height(S.swin, 1)
  vim.wo[S.lwin].foldmethod = "expr"
  vim.wo[S.lwin].foldexpr = "getline(v:lnum)=~'^# '?'>1':'1'"
  vim.wo[S.lwin].foldlevel = 99
  vim.api.nvim_win_call(S.lwin, function()
    vim.fn.matchadd("Special", [[^\S\+]])
    vim.fn.matchadd("Title", "^# .*", 20)
  end)

  local function to_list()
    vim.cmd("stopinsert")
    if valid(S.lwin) then vim.api.nvim_set_current_win(S.lwin) end
  end
  local function map(buf, modes, lhs, fn) vim.keymap.set(modes, lhs, fn, { buffer = buf, nowait = true }) end
  map(S.lbuf, "n", "<CR>", run)
  map(S.lbuf, "n", "<2-LeftMouse>", run)
  map(S.lbuf, "n", "/", function() vim.api.nvim_set_current_win(S.swin) end)
  map(S.lbuf, "n", "q", M.close)
  map(S.sbuf, { "n", "i" }, "<CR>", to_list)
  map(S.sbuf, { "n", "i" }, "<Esc>", to_list)
  -- The search bar is for typing: in normal mode letters would run as commands.
  vim.api.nvim_create_autocmd("BufEnter", { buffer = S.sbuf, command = "startinsert!" })
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, { buffer = S.sbuf, callback = render })
  -- Closing either window closes the pair. Only this pair: a newer sidebar must survive.
  local pair = { S.swin, S.lwin }
  local function close_pair()
    for _, w in ipairs(pair) do
      if valid(w) then pcall(vim.api.nvim_win_close, w, true) end
    end
    if S.lwin == pair[2] then S.swin, S.lwin = nil, nil end
  end
  for _, w in ipairs(pair) do
    vim.api.nvim_create_autocmd("WinClosed", { pattern = tostring(w), once = true, callback = vim.schedule_wrap(close_pair) })
  end
  render()
end

-- One sidebar at a time: from another tab page, toggle moves it there instead of closing it.
function M.toggle()
  if valid(S.lwin) and vim.api.nvim_win_get_tabpage(S.lwin) == vim.api.nvim_get_current_tabpage() then
    M.close()
  else
    M.open()
  end
end

function M.setup(opts)
  M.config = vim.tbl_extend("force", M.config, opts or {})
  local group = vim.api.nvim_create_augroup("keyshelf", { clear = true })
  local function auto()
    local n = M.config.auto_open
    if n and #vim.api.nvim_list_uis() > 0 and vim.o.columns >= n then M.open() end
  end
  if vim.v.vim_did_enter == 1 then
    vim.schedule(auto)
  elseif package.loaded.lazy then
    -- lazy.nvim setups (LazyVim) map many keys on VeryLazy, after VimEnter.
    vim.api.nvim_create_autocmd("User", { group = group, pattern = "VeryLazy", once = true, callback = vim.schedule_wrap(auto) })
  else
    vim.api.nvim_create_autocmd("VimEnter", { group = group, callback = vim.schedule_wrap(auto) })
  end
  -- Follow the code window you move to, so its buffer-local keys are listed.
  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function()
      local w = vim.api.nvim_get_current_win()
      if valid(S.lwin) and not vim.b.keyshelf and vim.bo.buftype == ""
        and vim.api.nvim_win_get_tabpage(w) == vim.api.nvim_win_get_tabpage(S.lwin) then
        S.prev = w
        render()
      end
    end,
  })
  -- :q must not leave the sidebar as the last window.
  vim.api.nvim_create_autocmd("QuitPre", {
    group = group,
    callback = function()
      if not valid(S.lwin) then return end
      local cur = vim.api.nvim_get_current_win()
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local b = vim.api.nvim_win_get_buf(w)
        if w ~= cur and not vim.b[b].keyshelf and vim.bo[b].buftype == "" then return end
      end
      M.close()
    end,
  })
end

return M
