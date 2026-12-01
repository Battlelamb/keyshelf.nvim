vim.api.nvim_create_user_command("Keyshelf", function(o)
  local ks = require("keyshelf")
  if o.args == "search" then
    ks.search()
  elseif o.args == "" then
    ks.toggle()
  else
    vim.notify("Keyshelf: unknown argument '" .. o.args .. "' (use :Keyshelf or :Keyshelf search)", vim.log.levels.ERROR)
  end
end, { nargs = "?", complete = function() return { "search" } end, desc = "Toggle the keys sidebar, or :Keyshelf search" })

-- Cheap at startup: only loads the plugin when a session brought back a saved sidebar.
vim.api.nvim_create_autocmd("SessionLoadPost", {
  group = vim.api.nvim_create_augroup("keyshelf_session", { clear = true }),
  callback = function()
    if vim.g.KeyshelfOpen == 1 then return require("keyshelf").restore_session() end
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_get_name(b):find("^keyshelf://") then return require("keyshelf").restore_session() end
    end
  end,
})
