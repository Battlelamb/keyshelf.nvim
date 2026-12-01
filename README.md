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
- `za` folds a part, `q` closes, and `/` jumps to the search bar. In the search bar, `Ctrl-u` clears the query.
- It opens by itself on wide screens (needs `setup()`). On narrow ones it waits until you open it. It never opens by itself in diff mode or as a git commit editor.
- No dependencies. Needs Neovim 0.11 or newer.

## Install (lazy.nvim)

```lua
{
  "Battlelamb/keyshelf.nvim",
  lazy = false, -- needed for auto-open; the plugin is one small file
  keys = {
    { "<leader>k", "<cmd>Keyshelf<cr>", desc = "Keys sidebar" },
    { "<leader>K", "<cmd>Keyshelf search<cr>", desc = "Search keys" },
  },
  opts = {},
}
```

## Options

`setup()` is optional: `:Keyshelf` works without it. Call it to change these defaults or to get auto-open.

```lua
opts = {
  width = 36,
  auto_open = 120, -- open on startup when the screen has at least this many columns; true = always, false = never
  -- A string is a real key, shown with its live description and runnable.
  -- A { keys, text } table is a plain note. Unmapped keys are skipped.
  basic = { "<leader><space>", "<leader>e", "<leader>bd", "<leader>gg" },
}
```

Example with a note: `basic = { "<leader>e", { "i / Esc", "type / stop" } }`. Bad options raise an error from `setup()`.

## API

- `:Keyshelf` toggles the sidebar. Opening it puts the cursor in the search bar, so you can type right away. (When it opens by itself at startup, the cursor stays in your file.)
- `:Keyshelf search` opens it if needed and starts a new, empty search. Inside the list, `/` jumps to the search bar and keeps the text, so you can refine it.
- From Lua: `require("keyshelf").toggle()`, `.search()`, `.open()`, `.close()`.

There is one sidebar at a time. Toggling it from another tab page moves it to that tab.

Sessions work both ways:
- With persistence.nvim (the LazyVim default), keyshelf closes itself before a save, so no empty windows are stored. It records whether it was open in `g:KeyshelfOpen`, which is saved with the session (needs `globals` in `'sessionoptions'`; LazyVim has it). Loading the session brings it back.
- With a plain `:mksession`, the saved sidebar comes back as a fresh, working sidebar in the tab it was in.

## Similar plugins

- [nvim-keymap-panel](https://github.com/kei-gnu/nvim-keymap-panel) is the closest: a fixed right-hand keymap panel built from a Markdown cheatsheet plus auto-detected keys. It has no search bar and you can't run keys from it.
- [keymaps.nvim](https://github.com/abdul-hamid-achik/keymaps.nvim) and [cheatsheet.nvim](https://github.com/sudormrfbin/cheatsheet.nvim) show searchable keys in a popup or a Telescope picker. They close when you pick something.
- which-key.nvim and pickers such as `Snacks.picker.keymaps()` also search and run keys, but in a popup.

keyshelf puts these together in one place that stays open: a search bar, keys you pin with their live descriptions, every key listed below, and Enter to run one.

## Behaviour

- The sidebar never ends up alone. If you close the last code window, an empty one takes its place. `:q` in the last code window closes the sidebar so Neovim can exit. If the quit is refused (unsaved changes), the sidebar comes back.
- Opened from a float, a file tree or a terminal, it uses the nearest normal code window. Keys are never typed into a terminal: in a tab with only a terminal (a shell or another program), Enter says so and runs nothing.
- Leaving the search bar ends Insert mode, so typing never spills into your code.
- The list refreshes when you switch buffers, when you enter it, when a language server attaches, and when you pause in the code window. That last one catches keys that plugins map a moment later; LazyVim's LSP keys are mapped that way.

## Test

```sh
nvim --headless --clean -u NONE -l tests/smoke.lua
nvim --headless --clean -u NONE -l tests/edge.lua
```
