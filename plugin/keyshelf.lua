vim.api.nvim_create_user_command("Keyshelf", function() require("keyshelf").toggle() end, { desc = "Toggle the keys sidebar" })
