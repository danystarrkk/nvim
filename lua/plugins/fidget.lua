return {
	"j-hui/fidget.nvim",
	cond = function()
		return not require("configs.profile").is_portable()
	end,
	lazy = true,
	config = function()
		local fidget = require("fidget")
		local progress = require("fidget.progress")

		fidget.setup({
			progress = {
				-- Ignore LSP servers so fidget doesn't duplicate noice.nvim;
				-- only display CodeCompanion progress handles.
				ignore = {
					function(msg)
						return not (msg.lsp_client and msg.lsp_client.name == "CodeCompanion")
					end,
				},
			},
			notification = {
				override_vim_notify = false,
				window = {
					winblend = 0,
					align = "bottom",
				},
			},
		})

		local handles = {}
		local active_key = nil
		local group = vim.api.nvim_create_augroup("CodeCompanionFidgetHooks", { clear = true })

		local function get_active_handle(data)
			local key = (data and data.id) or active_key or "default"
			return handles[key], key
		end

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionRequestStarted",
			group = group,
			callback = function(request)
				local data = request.data or {}
				local adapter = data.adapter or {}
				local name = adapter.formatted_name or adapter.name or "CodeCompanion"
				local model = adapter.model and (" (" .. adapter.model .. ")") or ""
				local key = data.id or "default"
				active_key = key

				handles[key] = progress.handle.create({
					title = name .. model,
					message = "Thinking...",
					lsp_client = { name = "CodeCompanion" },
					percentage = nil,
				})
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionRequestStreaming",
			group = group,
			callback = function(request)
				local handle = get_active_handle(request.data)
				if handle then
					handle.message = "Streaming response..."
				end
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionToolStarted",
			group = group,
			callback = function(request)
				local data = request.data or {}
				local handle = get_active_handle(data)
				if handle then
					local tool_name = data.tool or data.name or "tool"
					handle.message = "Running tool: " .. tostring(tool_name)
				end
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionToolApprovalRequested",
			group = group,
			callback = function(request)
				local data = request.data or {}
				local handle = get_active_handle(data)
				if handle then
					local name = data.name and (" (" .. tostring(data.name) .. ")") or ""
					handle.message = "Waiting approval" .. name .. "..."
				end
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionToolApprovalFinished",
			group = group,
			callback = function(request)
				local data = request.data or {}
				local handle = get_active_handle(data)
				if handle then
					handle.message = "Continuing..."
				end
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionFileEdited",
			group = group,
			callback = function(request)
				local data = request.data or {}
				local handle = get_active_handle(data)
				if handle and data.path then
					local file = vim.fn.fnamemodify(data.path, ":t")
					handle.message = "Edited: " .. file
				end
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionChatCompacting",
			group = group,
			callback = function(request)
				local handle = get_active_handle(request.data)
				if handle then
					handle.message = "Compacting context..."
				end
			end,
		})

		vim.api.nvim_create_autocmd("User", {
			pattern = "CodeCompanionRequestFinished",
			group = group,
			callback = function(request)
				local data = request.data or {}
				local handle, key = get_active_handle(data)
				if handle then
					if data.status == "success" then
						handle.message = "Completed"
					elseif data.status == "error" then
						handle.message = "Error"
					else
						handle.message = "Cancelled"
					end
					handle:finish()
					handles[key] = nil
					if active_key == key then
						active_key = nil
					end
				end
			end,
		})
	end,
}
