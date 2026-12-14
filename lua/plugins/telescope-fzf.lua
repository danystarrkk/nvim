return {
	"nvim-telescope/telescope-fzf-native.nvim",
	build = "make",
	lazy = true,
	init = function()
		-- Load the fzf extension as soon as Telescope itself is loaded.
		vim.api.nvim_create_autocmd("User", {
			pattern = "LazyLoad",
			callback = function(ev)
				if ev.data == "telescope.nvim" then
					require("lazy").load({ plugins = { "telescope-fzf-native.nvim" } })
					pcall(require("telescope").load_extension, "fzf")
				end
			end,
		})
	end,
}
