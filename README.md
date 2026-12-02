# keyshelf.nvim

**Your keys, on a shelf beside your code.** A Neovim sidebar that lists your key mappings and searches them as you type. Press Enter on a row to run that key.

![keyshelf: searching "git" in the sidebar](assets/screenshot.png)

- **Search as you type.** Matches the key or its description, ignoring case.
- **Basic, then All.** Your pinned keys sit on top, with every mapped key that has a description below. The list is read live, including keys local to the current buffer and language-server keys.
- **Run from the list.** Enter or a double-click runs the key in your code window.
- **Hard to break.** It never leaves the sidebar as the last window, never types into a terminal, and survives sessions.
- **No dependencies.** Pure Lua. Neovim 0.11 or newer.

## Install

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "Battlelamb/keyshelf.nvim",
  lazy = false,
  keys = {
    { "<leader>k", "<cmd>Keyshelf<cr>", desc = "Keys sidebar" },
    { "<leader>K", "<cmd>Keyshelf search<cr>", desc = "Search keys" },
  },
  opts = {},
}
```

`lazy = false` is only needed if you want it to open by itself at startup.

## Use

| Key | Where | Does |
|---|---|---|
| `<leader>k` | anywhere | Open with the cursor in the search bar, or close |
| `<leader>K` | anywhere | Start a new, empty search |
| type | search bar | Filter both parts |
| `<C-u>` | search bar | Clear the search |
| `<CR>` / `<Esc>` | search bar | Go to the list |
| `<CR>` / double-click | list | Run the key in your code window |
| `/` | list | Back to the search bar, keeping the text |
| `za` | list | Fold or unfold Basic or All |
| `q` | list | Close |

Keys marked `(visual)` run on your last selection.

## Options

```lua
opts = {
  width = 36,
  auto_open = 120, -- open at startup on screens this many columns wide; true = always, false = never
  -- A string is a real key, shown with its live description and runnable.
  -- { keys, text } is a plain note. Keys that are not mapped are left out.
  basic = { "<leader><space>", "<leader>e", "<leader>bd", "<leader>gg" },
}
```

Example: `basic = { "<leader>e", "<leader>gg", { "i / Esc", "type / stop" } }`.

`setup()` is optional, and `:Keyshelf` works without it. Call it to change these options or to get auto-open. Bad options raise a clear error.

## Good to know

- **Windows.** If you close your last code window, an empty one takes its place. `:q` there closes the sidebar so Neovim can exit. If the quit is refused because of unsaved changes, the sidebar comes back.
- **Terminals.** Keys never run in a terminal window, because the program running there (a shell, a REPL) would get them as typing.
- **Sessions.**
  - With persistence.nvim (LazyVim's default), the sidebar is saved and restored. `globals` must be in `'sessionoptions'`.
  - After a plain `:mksession`, the sidebar is restored in its own tab.
  - On Neovim 0.11, load a plain session with `:source` from a code window, not from the sidebar. 0.11 has no event that fires before a session loads, so the session tries to open files in the sidebar and stops with `E1513`. Neovim 0.12+ and persistence.nvim handle this automatically.
- **Late keys.** Keys that a plugin maps after a buffer opens, such as LazyVim's LSP keys, show up after your first pause in the code window.
- **Auto-open.** It opens by itself once per session, with the cursor left in your file. It does not open in diff mode, git commit editors, man pages or non-file buffers.

## API

```lua
local ks = require("keyshelf")
ks.toggle() -- same as :Keyshelf
ks.search() -- same as :Keyshelf search
ks.open()   -- open, keeping the cursor in the code
ks.close()
```

See `:help keyshelf` for the full reference.

## Similar plugins

| | Shows keys in | Search | Run a key | Stays open |
|---|---|---|---|---|
| **keyshelf.nvim** | a sidebar | ✅ | ✅ | ✅ |
| [nvim-keymap-panel](https://github.com/kei-gnu/nvim-keymap-panel) | a sidebar | – | – | ✅ |
| [keymaps.nvim](https://github.com/abdul-hamid-achik/keymaps.nvim) | a popup or picker | ✅ | ✅ | – |
| [cheatsheet.nvim](https://github.com/sudormrfbin/cheatsheet.nvim) | a picker | ✅ | – | – |
| which-key / `Snacks.picker.keymaps()` | a popup | ✅ | ✅ | – |

## Tests

```sh
nvim --headless --clean -u NONE -l tests/smoke.lua
nvim --headless --clean -u NONE -l tests/edge.lua
```

CI runs both files on Neovim 0.11.0, stable and nightly.

## License

MIT
