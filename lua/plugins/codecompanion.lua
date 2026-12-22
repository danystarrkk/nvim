return {
	"olimorris/codecompanion.nvim",
	cond = function()
		return not require("configs.profile").is_portable()
	end,
	dependencies = {
		"nvim-lua/plenary.nvim",
		"nvim-treesitter/nvim-treesitter",
		"j-hui/fidget.nvim",
	},
	cmd = {
		"CodeCompanion",
		"CodeCompanionChat",
		"CodeCompanionActions",
		"CodeCompanionCmd",
	},
	keys = {
		{ "<leader>ac", "<cmd>CodeCompanionChat Toggle<cr>", mode = { "n", "v" }, desc = "CodeCompanion: Toggle Chat" },
		{ "<leader>aa", "<cmd>CodeCompanionActions<cr>", mode = { "n", "v" }, desc = "CodeCompanion: Actions" },
		{ "ga", "<cmd>CodeCompanionChat Add<cr>", mode = "v", desc = "CodeCompanion: Add selection to Chat" },
	},
	init = function()
		local bottom_margin = 4
		local ctrl_e = vim.api.nvim_replace_termcodes("<C-e>", true, false, true)
		local pending = {}

		local function ensure_bottom_margin(buf)
			pending[buf] = nil
			if not vim.api.nvim_buf_is_valid(buf) then
				return
			end

			local line_count = vim.api.nvim_buf_line_count(buf)
			if line_count == 0 then
				return
			end

			for _, win in ipairs(vim.fn.win_findbuf(buf)) do
				if vim.api.nvim_win_is_valid(win) then
					local win_height = vim.api.nvim_win_get_height(win)
					local margin = math.min(bottom_margin, math.max(0, win_height - 1))
					if margin > 0 then
						local cursor_line = vim.api.nvim_win_get_cursor(win)[1]
						if line_count - cursor_line <= margin then
							vim.api.nvim_win_call(win, function()
								local win_top = vim.api.nvim_win_get_position(win)[1] + 1
								local win_bottom = win_top + win_height - 1
								local target_row = win_bottom - margin

								local last_text = vim.api.nvim_buf_get_lines(buf, line_count - 1, line_count, false)[1]
									or ""
								local last_col = math.max(1, #last_text)
								local pos = vim.fn.screenpos(win, line_count, last_col)

								if pos.row == 0 then
									vim.cmd("normal! zb")
									pos = vim.fn.screenpos(win, line_count, last_col)
								end

								local delta = 0
								if pos.row > target_row then
									delta = pos.row - target_row
								elseif pos.row == 0 then
									delta = (line_count - cursor_line) + margin
								end

								if delta > 0 then
									vim.cmd("normal! " .. delta .. ctrl_e)
								end
							end)
						end
					end
				end
			end
		end

		local function schedule_bottom_margin(buf)
			if pending[buf] or not vim.api.nvim_buf_is_valid(buf) then
				return
			end
			pending[buf] = true
			vim.schedule(function()
				ensure_bottom_margin(buf)
			end)
		end

		local group = vim.api.nvim_create_augroup("CodeCompanionBottomMargin", { clear = true })

		vim.api.nvim_create_autocmd("FileType", {
			group = group,
			pattern = "codecompanion",
			callback = function(ev)
				local buf = ev.buf
				if vim.b[buf].codecompanion_bottom_margin_attached then
					return
				end
				vim.b[buf].codecompanion_bottom_margin_attached = true

				vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "CursorMoved", "CursorMovedI" }, {
					group = group,
					buffer = buf,
					callback = function()
						schedule_bottom_margin(buf)
					end,
				})

				vim.api.nvim_buf_attach(buf, false, {
					on_lines = function()
						schedule_bottom_margin(buf)
					end,
				})
			end,
		})
	end,
	opts = {
		adapters = {
			acp = {
				antigravity = function()
					return require("codecompanion.adapters").extend("gemini_cli", {
						name = "antigravity",
						formatted_name = "Gemini Pro (Antigravity)",
						commands = {
							default = { "agy", "acp" },
						},
					})
				end,
			},
		},
		interactions = {
			chat = {
				adapter = "antigravity",
				tools = {
					opts = {
						approval_mode = "yolo",
					},
					["run_command"] = {
						opts = {
							permissions = {
								always_allow = {
									"git status*",
									"git diff*",
									"git log*",
									"ls*",
									"pwd",
									"find*",
									"grep*",
									"rg*",
									"fd*",
									"cat*",
									"head*",
									"tail*",
								},
							},
						},
					},
				},
			},
		},
		display = {
			chat = {
				show_header_separator = false,
				show_settings = true,
				fold_reasoning = true,
				show_reasoning = false,
				window = {
					layout = "vertical",
					width = 0.38,
					opts = {
						number = false,
						relativenumber = false,
						scrolloff = 5,
					},
				},
			},
		},
	},
}
