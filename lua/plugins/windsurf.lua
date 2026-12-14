return {
	"Exafunction/windsurf.nvim",
	event = "InsertEnter",
	dependencies = {
		"nvim-lua/plenary.nvim",
	},
	config = function()
		require("codeium").setup({
			enable_cmp_source = false,
			virtual_text = {
				enabled = true,
				manual = false,
				idle_delay = 75,
				map_keys = true,
				key_bindings = {
					accept = "<C-l>",
					accept_word = "<A-a>",
					clear = "<C-]>",
					next = "<M-]>",
					prev = "<M-[>",
				},
			},
		})
	end,
}
