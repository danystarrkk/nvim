return {
	"nvim-neotest/neotest",
	dependencies = {
		"nvim-neotest/nvim-nio",
		"nvim-lua/plenary.nvim",
		"antoinemadec/FixCursorHold.nvim",
		"nvim-treesitter/nvim-treesitter",
		"nvim-neotest/neotest-python",
		"fredrikaverpil/neotest-golang",
		"nvim-neotest/neotest-jest",
		"marilari88/neotest-vitest",
	},
	keys = {
		{ "<leader>nr", function() require("neotest").run.run() end, desc = "Test: Run Nearest" },
		{ "<leader>nf", function() require("neotest").run.run(vim.fn.expand("%")) end, desc = "Test: Run File" },
		{ "<leader>nd", function() require("neotest").run.run({ strategy = "dap" }) end, desc = "Test: Debug Nearest" },
		{ "<leader>ns", function() require("neotest").summary.toggle() end, desc = "Test: Toggle Summary" },
		{ "<leader>no", function() require("neotest").output.open({ enter = true, auto_close = true }) end, desc = "Test: Show Output" },
		{ "<leader>nO", function() require("neotest").output_panel.toggle() end, desc = "Test: Toggle Output Panel" },
		{ "<leader>nS", function() require("neotest").run.stop() end, desc = "Test: Stop" },
	},
	config = function()
		require("neotest").setup({
			adapters = {
				require("neotest-python")({ dap = { justMyCode = false } }),
				require("neotest-golang")({}),
				require("neotest-jest")({}),
				require("neotest-vitest")({}),
			},
		})
	end,
}
