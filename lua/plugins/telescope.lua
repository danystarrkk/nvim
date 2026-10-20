return {
  "nvim-telescope/telescope.nvim",
  opts = {
    defaults = {
      prompt_prefix = "   ",
      selection_caret = " ",
      entry_prefix = " ",
      sorting_strategy = "ascending",
      layout_config = { horizontal = { prompt_position = "top", preview_width = 0.55 }, width = 0.87, height = 0.80 },
      file_ignore_patterns = { "node_modules/", "%.git/", "dist/", "build/", "vendor/" },
    },
    pickers = {
      find_files = { hidden = true },
      live_grep = {
        additional_args = function() return { "--hidden" } end,
        -- file_ignore_patterns global también aplica a live_grep, lo que impide
        -- buscar texto dentro de node_modules/dist/vendor/build. En este picker
        -- se limpia para que la búsqueda sea completa.
        file_ignore_patterns = {},
      },
    },
  },
}
