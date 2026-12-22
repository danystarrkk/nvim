return {
	"mfussenegger/nvim-lint",
	event = { "BufReadPre", "BufNewFile" },
	config = function()
		local lint = require("lint")

		lint.linters_by_ft = {
			javascript = { "eslint_d" },
			javascriptreact = { "eslint_d" },
			typescript = { "eslint_d" },
			typescriptreact = { "eslint_d" },
			php = { "phpstan" },
			sh = { "shellcheck" },
			bash = { "shellcheck" },
		}

		local eslint_configs = {
			".eslintrc",
			".eslintrc.js",
			".eslintrc.cjs",
			".eslintrc.json",
			".eslintrc.yml",
			".eslintrc.yaml",
			"eslint.config.js",
			"eslint.config.mjs",
			"eslint.config.cjs",
			"eslint.config.ts",
		}

		local phpstan_configs = {
			"phpstan.neon",
			"phpstan.neon.dist",
		}

		local function has_config(configs, filename)
			if filename == "" then
				return false
			end
			return #vim.fs.find(configs, { path = filename, upward = true }) > 0
		end

		local function run_linters(filter_fn)
			if vim.bo.buftype ~= "" then
				return
			end
			local filename = vim.api.nvim_buf_get_name(0)
			local names = lint._resolve_linter_by_ft(vim.bo.filetype)
			local selected = {}
			for _, name in ipairs(names) do
				if filter_fn(name, filename) then
					table.insert(selected, name)
				end
			end
			if #selected > 0 then
				lint.try_lint(selected)
			end
		end

		local lint_augroup = vim.api.nvim_create_augroup("lint", { clear = true })

		-- Fast linters (eslint_d, shellcheck): run on buffer enter, write, and insert leave.
		vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "InsertLeave" }, {
			group = lint_augroup,
			callback = function()
				run_linters(function(name, filename)
					if name == "phpstan" then
						return false
					end
					if name == "eslint_d" then
						return has_config(eslint_configs, filename)
					end
					return true
				end)
			end,
		})

		-- Heavy linters (phpstan): run only on read and write.
		vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
			group = lint_augroup,
			callback = function()
				run_linters(function(name, filename)
					return name == "phpstan" and has_config(phpstan_configs, filename)
				end)
			end,
		})
	end,
}
