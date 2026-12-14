vim.pack.add({ { src = 'https://github.com/echasnovski/mini.nvim' } })

local api = vim.api
local group = api.nvim_create_augroup('user-mini', { clear = true })

require('terminal_theme').setup()

local icons = require('mini.icons')
icons.setup()
icons.mock_nvim_web_devicons()
icons.tweak_lsp_kind()

local clue = require('mini.clue')
clue.setup({
	triggers = {
		{ mode = { 'n', 'x' }, keys = '<Leader>' },
		{ mode = { 'n', 'x' }, keys = 'g' },
		{ mode = { 'n', 'x' }, keys = "'" },
		{ mode = { 'n', 'x' }, keys = '`' },
		{ mode = { 'n', 'x' }, keys = '"' },
		{ mode = { 'n', 'x' }, keys = 'z' },
		{ mode = { 'i', 'c' }, keys = '<C-r>' },
		{ mode = 'i', keys = '<C-x>' },
		{ mode = 'n', keys = '<C-w>' },
		{ mode = 'n', keys = '[' },
		{ mode = 'n', keys = ']' },
	},
	clues = {
		clue.gen_clues.square_brackets(),
		clue.gen_clues.builtin_completion(),
		clue.gen_clues.g(),
		clue.gen_clues.marks(),
		clue.gen_clues.registers(),
		clue.gen_clues.windows(),
		clue.gen_clues.z(),
		{ mode = 'n', keys = '<Leader>l', desc = '+LSP' },
		{ mode = 'n', keys = '<Leader>t', desc = '+Toggle' },
	},
	window = { delay = 300, config = { border = 'rounded' } },
})

-- MiniClue normally skips unlisted buffers, including the Snacks dashboard.
api.nvim_create_autocmd('User', {
	group = group,
	pattern = { 'SnacksDashboardOpened', 'SnacksDashboardUpdatePost' },
	callback = function() clue.ensure_buf_triggers(api.nvim_get_current_buf()) end,
})

local statusline = require('mini.statusline')
local function active_statusline()
	local mode, mode_hl = statusline.section_mode({ trunc_width = 120 })
	local git = statusline.section_git({ trunc_width = 40 })
	local diff = statusline.section_diff({ trunc_width = 75 })
	local diagnostics = statusline.section_diagnostics({ trunc_width = 75 })
	local filename = statusline.section_filename({ trunc_width = 140 })
	local unsaved = ''
	for _, buf in ipairs(vim.fn.getbufinfo({ buflisted = 1, bufmodified = 1 })) do
		if vim.bo[buf.bufnr].buftype == '' then
			unsaved = '🚨'
			break
		end
	end
	local lsp = statusline.section_lsp({ trunc_width = 75 })
	local fileinfo = statusline.section_fileinfo({ trunc_width = 120 })
	local search = statusline.section_searchcount({ trunc_width = 75 })
	return statusline.combine_groups({
		{ hl = mode_hl, strings = { mode } },
		{ hl = 'MiniStatuslineDevinfo', strings = { git, diff, diagnostics } },
		'%<',
		{ hl = 'MiniStatuslineFilename', strings = { filename, unsaved } },
		'%=',
		{ hl = 'MiniStatuslineFilename', strings = { lsp } },
		{ hl = 'MiniStatuslineFileinfo', strings = { fileinfo } },
		{ hl = mode_hl, strings = { search, '%2l:%-2v' } },
	})
end

statusline.setup({
	content = {
		active = active_statusline,
		inactive = function()
			return statusline.combine_groups({ { hl = 'MiniStatuslineInactive', strings = { '%f%m' } } })
		end,
	},
	use_icons = vim.g.have_nerd_font,
})

vim.keymap.set('n', '<leader>o', function()
	local files = require('mini.files')
	if not _G.MiniFiles then files.setup({ options = { use_as_default_explorer = false } }) end
	local path = api.nvim_buf_get_name(0)
	files.open(vim.uv.fs_stat(path) and path or nil)
end, { desc = 'MiniFiles' })

vim.keymap.set('n', '<leader>lh', function()
	require('mini.hipatterns').toggle()
end, { desc = 'Toggle HighlightColors' })

local function setup_deferred()
	require('mini.diff').setup()
	require('mini.sessions').setup({ autoread = false, autowrite = true })
	require('mini.pairs').setup()
	require('mini.cursorword').setup()
	require('mini.git').setup()
	require('mini.ai').setup({ n_lines = 500 })
	require('mini.surround').setup()

	local hipatterns = require('mini.hipatterns')
	hipatterns.setup({ highlighters = { hex_color = hipatterns.gen_highlighter.hex_color() } })

	require('mini.completion').setup({
		delay = { completion = 100, info = 100, signature = 50 },
		window = {
			info = { height = 25, width = 80, border = 'rounded' },
			signature = { height = 25, width = 80, border = 'rounded' },
		},
		lsp_completion = { source_func = 'completefunc', auto_setup = true },
		fallback_action = '<C-x><C-n>',
	})

	require('mini.notify').setup({
		window = {
			config = function()
				local pad = vim.o.cmdheight + (vim.o.laststatus > 0 and 1 or 0)
				return { anchor = 'SE', col = vim.o.columns, row = vim.o.lines - pad }
			end,
		},
	})
end

api.nvim_create_autocmd('UIEnter', {
	group = group,
	once = true,
	callback = vim.schedule_wrap(setup_deferred),
})
