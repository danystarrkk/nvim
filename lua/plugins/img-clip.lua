return {
	"HakonHarnes/img-clip.nvim",
	cond = function()
		return not require("configs.profile").is_portable()
	end,
	cmd = "PasteImage",
	keys = {
		{ "<leader>pi", "<cmd>PasteImage<cr>", desc = "Paste image from clipboard" },
	},
	opts = {
		default = {
			embed_image_as_base64 = false,
			prompt_for_file_name = false,
			drag_and_drop = {
				insert_mode = true,
			},
			use_absolute_path = true,
		},
		filetypes = {
			codecompanion = {
				prompt_for_file_name = false,
				template = "($FILE_PATH)",
				use_absolute_path = true,
			},
		},
	},
}
