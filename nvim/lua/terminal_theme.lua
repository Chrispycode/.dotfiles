local api = vim.api
local base16 = require('mini.base16')

-- ANSI indices for both OSC 4 queries and mini.base16's cterm fallback.
local ansi = {
	base00 = 0, base01 = 0, base02 = 8, base03 = 8,
	base04 = 7, base05 = 7, base06 = 15, base07 = 15,
	base08 = 1, base09 = 11, base0A = 3, base0B = 2,
	base0C = 6, base0D = 4, base0E = 5, base0F = 13,
}

local fallback = {
	base00 = '#181818', base03 = '#585858', base04 = '#b8b8b8', base05 = '#d8d8d8',
	base06 = '#e8e8e8', base07 = '#f8f8f8', base08 = '#ab4642', base09 = '#dc9656',
	base0A = '#f7ca88', base0B = '#a1b56c', base0C = '#86c1b9', base0D = '#7cafc2',
	base0E = '#ba8baf', base0F = '#a16946',
}

local function mix(a, b, weight)
	local function channel(i)
		local x, y = tonumber(a:sub(i, i + 1), 16), tonumber(b:sub(i, i + 1), 16)
		return math.floor(x + (y - x) * weight + 0.5)
	end
	return ('#%02x%02x%02x'):format(channel(2), channel(4), channel(6))
end

local function luminance(color)
	local function linear(i)
		local c = tonumber(color:sub(i, i + 1), 16) / 255
		return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * linear(2) + 0.7152 * linear(4) + 0.0722 * linear(6)
end

local function ink(bg)
	return luminance(bg) < 0.179 and '#ffffff' or '#000000'
end

local function readable_palette(colors)
	local p = vim.deepcopy(colors)
	local target = ink(p.base00)
	local function readable(color, bg)
		local background = luminance(bg) + 0.05
		for step = 0, 20 do
			local candidate = mix(color, target, step / 20)
			local text = luminance(candidate) + 0.05
			local ratio = target == '#ffffff' and text / background or background / text
			if ratio >= 4.5 then return candidate end
		end
		return target
	end

	-- ANSI has no separate cursor-line and statusline surfaces.
	p.base05 = readable(p.base05, p.base00)
	p.base01 = mix(p.base00, p.base05, 0.09)
	p.base02 = mix(p.base00, p.base05, 0.18)
	for slot, color in pairs(p) do
		if slot >= 'base03' then p[slot] = readable(color, p.base02) end
	end
	return p
end

local function apply(colors)
	local p = readable_palette(colors)
	base16.setup({
		palette = p,
		use_cterm = ansi,
		plugins = { default = false, ['nvim-mini/mini.nvim'] = true, ['OXY2DEV/markview.nvim'] = true },
	})

	-- Let the terminal control transparency, but keep floats opaque.
	for _, name in ipairs({
		'Normal', 'NormalNC', 'SignColumn', 'LineNr', 'LineNrAbove', 'LineNrBelow',
		'CursorLineNr', 'FoldColumn', 'NonText', 'Whitespace',
	}) do
		local hl = api.nvim_get_hl(0, { name = name, link = false })
		hl.bg, hl.ctermbg = nil, nil
		api.nvim_set_hl(0, name, hl)
	end

	local match = mix(p.base00, p.base0D, 0.28)
	local current = mix(p.base00, p.base0D, 0.57)
	api.nvim_set_hl(0, 'Search', { fg = ink(match), bg = match })
	api.nvim_set_hl(0, 'CurSearch', { fg = ink(current), bg = current, bold = true })
	api.nvim_set_hl(0, 'IncSearch', { link = 'CurSearch' })

	local selection = mix(p.base00, p.base0D, 0.42)
	api.nvim_set_hl(0, 'Visual', { fg = ink(selection), bg = selection, ctermfg = ansi.base00, ctermbg = ansi.base0D })
	api.nvim_set_hl(0, 'PmenuSel', { link = 'Visual' })
	api.nvim_set_hl(0, 'SnacksPickerListCursorLine', { link = 'Visual' })
	api.nvim_set_hl(0, 'FloatBorder', { fg = p.base03, bg = p.base01 })
	api.nvim_set_hl(0, 'MCursor', { reverse = true, bold = true })
	api.nvim_set_hl(0, 'MCursorVisual', { link = 'Visual' })
end

local queries = {}
for _, index in pairs(ansi) do
	queries[index] = ('\027]4;%d;?\027\\'):format(index)
end
local request = table.concat(vim.tbl_values(queries))
local pending, previous

local function query()
	pending = {}
	api.nvim_ui_send(request)
end

local function on_response(event)
	if not pending then return end
	local index, r, g, b = event.data.sequence:match('^\027%]4;(%d+);rgb:(%x%x)%x*/(%x%x)%x*/(%x%x)')
	index = tonumber(index)
	if not queries[index] then return end
	pending[index] = ('#' .. r .. g .. b):lower()
	for i in pairs(queries) do
		if not pending[i] then return end
	end

	local colors = pending
	pending = nil
	if vim.deep_equal(colors, previous) then return end
	apply(vim.tbl_map(function(i) return colors[i] end, ansi))
	previous = colors
end

local function setup()
	vim.o.termguicolors = true
	apply(fallback)
	local group = api.nvim_create_augroup('user-terminal-theme', { clear = true })
	api.nvim_create_autocmd('TermResponse', { group = group, callback = on_response })
	api.nvim_create_user_command('ReloadTerminalTheme', function()
		previous = nil
		query()
	end, { desc = 'Reapply the terminal ANSI palette' })

	-- Theme changes are not reliably announced over SSH or through tmux.
	api.nvim_create_autocmd('UIEnter', {
		group = group,
		once = true,
		callback = function()
			local timer = assert(vim.uv.new_timer())
			timer:start(250, 5000, vim.schedule_wrap(query))
			api.nvim_create_autocmd('VimLeavePre', {
				group = group,
				once = true,
				callback = function() timer:close() end,
			})
		end,
	})
end

return { setup = setup }
