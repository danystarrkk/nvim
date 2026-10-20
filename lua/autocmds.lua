require("nvchad.autocmds")

vim.api.nvim_create_autocmd("TermOpen", {
	group = vim.api.nvim_create_augroup("DisableSpellInTerm", { clear = true }),
	callback = function()
		vim.opt_local.spell = false
	end,
})

-- Al abrir Neovim con un directorio como argumento (nvim ~/proyecto) cambia el
-- cwd global a ese directorio, para que Telescope, nvim-tree y gitsigns parten
-- de la raiz del proyecto y no del directorio desde el que se lanzo nvim.
vim.api.nvim_create_autocmd("VimEnter", {
	group = vim.api.nvim_create_augroup("CdToArgDir", { clear = true }),
	callback = function()
		local arg = vim.fn.argv(0)
		if arg ~= "" and vim.fn.isdirectory(arg) == 1 then
			vim.cmd("cd " .. vim.fn.fnameescape(arg))
		end
	end,
})
