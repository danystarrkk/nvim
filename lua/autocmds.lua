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

-- Watcher en tiempo real por buffer abierto usando libuv (sin plugins extra)
local watchers = {}

local function stop_watcher(buf)
	local w = watchers[buf]
	if w then
		w.handle:stop()
		w.handle:close()
		if w.timer then
			w.timer:stop()
			w.timer:close()
		end
		watchers[buf] = nil
	end
end

local function start_watcher(buf)
	stop_watcher(buf)
	if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
		return
	end
	local path = vim.api.nvim_buf_get_name(buf)
	if path == "" or not vim.uv.fs_stat(path) then
		return
	end

	local handle = vim.uv.new_fs_event()
	local timer = vim.uv.new_timer()
	if not handle or not timer then
		return
	end

	watchers[buf] = { handle = handle, timer = timer }
	handle:start(path, {}, function(err)
		if err then
			return
		end
		timer:stop()
		timer:start(100, 0, function()
			vim.schedule(function()
				if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "" and not vim.bo[buf].modified then
					vim.api.nvim_buf_call(buf, function()
						vim.cmd("silent! checktime")
					end)
				end
			end)
		end)
	end)
end

vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "BufFilePost" }, {
	group = reload_group,
	callback = function(ev)
		start_watcher(ev.buf)
	end,
})

vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
	group = reload_group,
	callback = function(ev)
		stop_watcher(ev.buf)
	end,
})
