return {
	"mfussenegger/nvim-dap",
	dependencies = {
		"rcarriga/nvim-dap-ui",
		"nvim-neotest/nvim-nio",
		{
			"jay-babu/mason-nvim-dap.nvim",
			dependencies = { "williamboman/mason.nvim" },
			opts = {
				ensure_installed = { "python", "delve", "codelldb" },
				automatic_installation = true,
				handlers = {},
			},
		},
	},
	keys = {
		{ "<leader>db", function() require("dap").toggle_breakpoint() end, desc = "DAP: Toggle Breakpoint" },
		{ "<leader>dc", function() require("dap").continue() end, desc = "DAP: Continue / Start" },
		{ "<leader>di", function() require("dap").step_into() end, desc = "DAP: Step Into" },
		{ "<leader>do", function() require("dap").step_over() end, desc = "DAP: Step Over" },
		{ "<leader>dO", function() require("dap").step_out() end, desc = "DAP: Step Out" },
		{ "<leader>dr", function() require("dap").repl.toggle() end, desc = "DAP: Toggle REPL" },
		{ "<leader>dt", function() require("dap").terminate() end, desc = "DAP: Terminate" },
		{ "<leader>du", function() require("dapui").toggle() end, desc = "DAP: Toggle UI" },
	},
	config = function()
		local dap = require("dap")
		local dapui = require("dapui")

		dapui.setup()

		dap.listeners.before.attach.dapui_config = function()
			dapui.open()
		end
		dap.listeners.before.launch.dapui_config = function()
			dapui.open()
		end
		dap.listeners.before.event_terminated.dapui_config = function()
			dapui.close()
		end
		dap.listeners.before.event_exited.dapui_config = function()
			dapui.close()
		end
	end,
}
