require("nvchad.options")

vim.opt.autoread = true
vim.opt.spelllang = { "es", "en" }

-- Spell check only in prose buffers, not in code or UI buffers.
vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("SpellInProse", { clear = true }),
	pattern = { "markdown", "text", "gitcommit" },
	callback = function()
		vim.opt_local.spell = true
	end,
})
vim.opt.relativenumber = true
