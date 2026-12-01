# keyshelf.nvim

A keys sidebar for Neovim that you can search. It stays open next to your code.

```
│ Search keys (/)              │  type to filter both parts
│ git                          │
├──────────────────────────────┤
│# Basic                       │  keys you pin, plus plain notes
│<sp>gg     Lazygit (Root Dir) │
│                              │
│# All                         │  every normal and visual key with a description, read live
│<sp>gb     Git Blame Line     │
│<sp>gg     Lazygit (Root Dir) │
```

- Press Enter or double-click a line to run that key in the window you came from. Visual-only keys are marked `(visual)` and run on your last selection.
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

Sessions: with persistence.nvim (the LazyVim default), keyshelf closes itself before a session is saved and reopens after. With a plain `:mksession`, call `require("keyshelf").close()` first. Otherwise the session stores empty windows when `'sessionoptions'` contains `blank`, which is the Neovim default.

## Similar plugins

- [nvim-keymap-panel](https://github.com/kei-gnu/nvim-keymap-panel) is the closest: a fixed right-hand keymap panel built from a Markdown cheatsheet plus auto-detected keys. It has no search bar and you can't run keys from it.
- [keymaps.nvim](https://github.com/abdul-hamid-achik/keymaps.nvim) and [cheatsheet.nvim](https://github.com/sudormrfbin/cheatsheet.nvim) show searchable keys in a popup or a Telescope picker. They close when you pick something.
- which-key.nvim and pickers such as `Snacks.picker.keymaps()` also search and run keys, but in a popup.

keyshelf puts these together in one place that stays open: a search bar, keys you pin with their live descriptions, every key listed below, and Enter to run one.

## Test

```sh
nvim --headless --clean -u NONE -l tests/smoke.lua
```
