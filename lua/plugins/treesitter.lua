return {
	"nvim-treesitter/nvim-treesitter",
	-- Rama main (la mantenida). La rama master está archivada desde hace tiempo
	-- y su instalador ya no sirve: el parser jsonc (GitLab + generate_requires_npm)
	-- da 404 en el tarball.
	--
	-- NvChad v2.5 ya soporta main: su autocmd FileType llama a
	-- vim.treesitter.start() (por eso el resaltado funciona sin highlight.enable)
	-- y su :TSInstallAll llama a require("nvim-treesitter").install(...).
	--
	-- En main desaparecieron el modulo nvim-treesitter.configs y las claves
	-- highlight/indent/ensure_installed/sync_install/auto_install: setup() solo
	-- acepta install_dir, ensure_installed lo consume :TSInstallAll, y el
	-- indentexpr hay que declararlo por buffer en el config de abajo.
	--
	-- Nota: no existe parser propio "jsonc". main registra json = { "jsonc" }
	-- en plugin/filetypes.lua, asi que los .json con comentarios (tsconfig.json,
	-- eslint, configs de Neovim) usan el parser json y se resaltan normalmente.
	build = ":TSUpdate",
	opts = {
		ensure_installed = {
			"vim",
			"lua",
			"vimdoc",
			"html",
			"css",
			"javascript",
			"typescript",
			"tsx",
			"php",
			"sql",
			"json",
			"markdown",
			"markdown_inline",
			"c",
			"cpp",
			"dockerfile",
			"python",
			"toml",
			"go",
			"bash",
		},
	},
	config = function(_, opts)
		require("nvim-treesitter").setup({})

		-- Indentacion con treesitter: en main ya no se activa con indent.enable.
		-- Solo se asigna indentexpr si hay parser para el filetype, para no
		-- tocar los buffers donde no lo hay.
		vim.api.nvim_create_autocmd("FileType", {
			group = vim.api.nvim_create_augroup("NvimTreesitterIndent", { clear = true }),
			callback = function()
				local lang = vim.treesitter.language.get_lang(vim.bo.filetype)
				if lang and pcall(vim.treesitter.language.add, lang) then
					vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
				end
			end,
		})

		-- Instala en background solo los parsers que falten (install() omite los
		-- ya presentes). Sin esto, ensure_installed solo lo consume :TSInstallAll.
		-- Ojo: get_installed() sin argumento mezcla los directorios queries/ y
		-- parser/, y reporta como instalado a lenguajes que solo tienen queries.
		-- Por eso se pide el filtro "parsers", que mira unicamente parser/*.so.
		local ts = require("nvim-treesitter")
		local installed = ts.get_installed("parsers")
		local missing = vim.tbl_filter(function(lang)
			return not vim.tbl_contains(installed, lang)
		end, opts.ensure_installed)
		if #missing > 0 then
			ts.install(missing)
		end
	end,
}
