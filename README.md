# keyshelf.nvim

A keys sidebar for Neovim that you can search. It stays open next to your code.

```
│ Search keys (/)              │  type to filter both parts
│ git                          │
├──────────────────────────────┤
│# Basic                       │  keys you pin, plus plain notes
│<sp>gg     Lazygit (Root Dir) │
│                              │
│# All                         │  every normal-mode key with a description, read live
│<sp>gb     Git Blame Line     │
│<sp>gg     Lazygit (Root Dir) │
```

- Press Enter or double-click a line to run that key in the window you came from.
- `za` folds a part, `q` closes, and `/` jumps to the search bar.
- It opens by itself on wide screens. On narrow ones it waits until you open it.
- No dependencies. Needs Neovim 0.11 or newer.

## Install (lazy.nvim)

```lua
{
  "Battlelamb/keyshelf.nvim",
  lazy = false, -- needed for auto-open; the plugin is one small file
  keys = { { "<leader>k", "<cmd>Keyshelf<cr>", desc = "Keys sidebar" } },
  opts = {},
}
```

## Options

```lua
opts = {
  width = 36,
  auto_open = 120, -- open on startup when the screen has at least this many columns; false = never
  -- A string is a real key, shown with its live description and runnable.
  -- A { keys, text } table is a plain note. Unmapped keys are skipped.
  basic = { "<leader><space>", "<leader>e", "<leader>bd", "<leader>gg", { "i / Esc", "type / stop" } },
}
```

## API

`:Keyshelf` toggles the sidebar. From Lua, use `require("keyshelf").toggle()`, `.open()` or `.close()`.

There is one sidebar at a time. Toggling it from another tab page moves it to that tab.

## Test

```sh
nvim --headless --clean -u NONE -l tests/smoke.lua
```
