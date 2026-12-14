-- nvim-treesitter is only used as a parser installer. Highlighting and folds
-- are handled by Neovim's native Tree-sitter APIs.
vim.pack.add({
	{ src = 'https://github.com/nvim-treesitter/nvim-treesitter', version = 'main' },
	{ src = 'https://github.com/nvim-treesitter/nvim-treesitter-context' },
})

require('treesitter-context').setup({ multiwindow = true })

	local parsers = { 
		'lua', 'vim', 'vimdoc', 'query',
		'markdown', 'markdown_inline', 'embedded_template',
		'ruby', 'slim', 'html', 'yaml', 'css',
		'bash', 'javascript', 'json', 'xml', 'csv',
 }
require('nvim-treesitter').install(parsers)
local function treesitter_try_attach(buf, language)
	-- Parser installation may finish after the buffer was closed or repurposed.
	if not vim.api.nvim_buf_is_loaded(buf) then return end
	if vim.treesitter.language.get_lang(vim.bo[buf].filetype) ~= language then return end
	if not vim.treesitter.language.add(language) then return end
	vim.treesitter.start(buf, language)

	-- Check if treesitter indentation is available for this language, and if so enable it
	-- in case there is no indent query, the indentexpr will fallback to the vim's built in one
	local has_indent_query = vim.treesitter.query.get(language, 'indents') ~= nil

	-- Enable treesitter based indentation
	if has_indent_query then vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()" end
end

local available_parsers = require('nvim-treesitter').get_available()
vim.api.nvim_create_autocmd('FileType', {
	callback = function(args)
		local buf, filetype = args.buf, args.match

		local language = vim.treesitter.language.get_lang(filetype)
		if not language then return end

		local installed_parsers = require('nvim-treesitter').get_installed 'parsers'

		if vim.tbl_contains(installed_parsers, language) then
			-- Enable the parser if it is already installed
			treesitter_try_attach(buf, language)
		elseif vim.tbl_contains(available_parsers, language) then
			-- If a parser is available in `nvim-treesitter`, auto-install it and enable it after the installation is done
			require('nvim-treesitter').install(language):await(function() treesitter_try_attach(buf, language) end)
		else
			-- Try to enable treesitter features in case the parser exists but is not available from `nvim-treesitter`
			treesitter_try_attach(buf, language)
		end
	end,
})
