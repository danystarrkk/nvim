require("nvchad.autocmds")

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

-- Recarga automatica de buffers modificados externamente (agentes IA, git, etc.)
local reload_group = vim.api.nvim_create_augroup("AutoReloadExternal", { clear = true })

vim.api.nvim_create_autocmd({ "FocusGained", "TermClose", "TermLeave", "BufEnter", "CursorHold", "CursorHoldI" }, {
	group = reload_group,
	callback = function()
		if vim.fn.getcmdwintype() == "" and vim.bo.buftype == "" then
			vim.cmd("silent! checktime")
		end
	end,
})

vim.api.nvim_create_autocmd("FileChangedShellPost", {
	group = reload_group,
	callback = function(ev)
		vim.notify("Archivo recargado por cambio externo: " .. vim.fn.fnamemodify(ev.file, ":~:."), vim.log.levels.INFO)
	end,
})
