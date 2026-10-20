return {
	"windwp/nvim-ts-autotag",
	event = { "BufReadPre", "BufNewFile" },
	-- Layout nuevo de nvim-ts-autotag: las opciones generales van dentro de
	-- `opts.opts` y las excepciones por filetype dentro de `per_filetype`.
	-- Pasar enable_* directamente arriba cae en el camino legacy (deprecado).
	opts = {
		opts = {
			enable_rename = true,
			enable_close = true,
			enable_close_on_slash = true,
		},
	},
}
