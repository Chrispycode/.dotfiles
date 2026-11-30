local api = vim.api
local root = vim.fs.dirname(assert(vim.uv.fs_realpath(vim.fn.stdpath('config'))))
local actions = {
	{ label = 'Check language servers', task = 'nvim:check' },
	{ label = 'Install editor dependencies', task = 'nvim:install' },
	{ label = 'Review Neovim plugin updates' },
}

local function run(action)
	local mise = vim.fn.exepath('mise')
	if mise == '' then mise = vim.fn.expand('~/.local/bin/mise') end
	if vim.fn.executable(mise) ~= 1 then return vim.notify('mise not found', vim.log.levels.ERROR) end

	local width = math.max(1, math.min(100, vim.o.columns - 4))
	local height = math.max(1, math.min(24, vim.o.lines - 6))
	local buf = api.nvim_create_buf(false, true)
	local win = api.nvim_open_win(buf, true, {
		relative = 'editor', style = 'minimal', border = 'rounded',
		width = width, height = height,
		col = math.floor((vim.o.columns - width) / 2) - 1,
		row = math.floor((vim.o.lines - height) / 2) - 1,
		title = ' ' .. action.label .. ' ', title_pos = 'center',
		footer = ' Running · q to hide ', footer_pos = 'right',
	})
	-- Hiding the log must not terminate an install halfway through.
	vim.bo[buf].bufhidden = 'hide'
	for _, key in ipairs({ 'q', '<Esc>' }) do
		vim.keymap.set('n', key, function() api.nvim_win_close(win, true) end, { buffer = buf, nowait = true })
	end
	vim.fn.jobstart({ mise, 'run', action.task }, {
		cwd = root, term = true,
		on_exit = vim.schedule_wrap(function(_, code)
			local status = code == 0 and 'Done' or ('Failed (exit %d)'):format(code)
			if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
				vim.bo[buf].bufhidden = 'wipe'
				api.nvim_win_set_config(win, { footer = ' ' .. status .. ' · q to close ' })
			else
				if api.nvim_buf_is_valid(buf) then api.nvim_buf_delete(buf, { force = true }) end
				vim.notify(action.label .. ': ' .. status, code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR)
			end
		end),
	})
	vim.cmd.stopinsert()
end

local function menu()
	vim.ui.select(actions, {
		prompt = 'Editor packages', format_item = function(action) return action.label end,
	}, function(action)
		if not action then return end
		if action.task then run(action) else vim.pack.update() end
	end)
end

-- Called by the mise task in a clean headless Neovim, not the user's session.
local function check()
	assert(vim.uv.fs_realpath(vim.fn.stdpath('config')) == vim.uv.cwd() .. '/nvim',
		'Neovim config must be linked to this checkout\'s nvim directory')
	local servers = dofile(root .. '/nvim/lua/plugins/lsp.lua')
	local workspace = vim.fn.tempname()
	vim.fn.mkdir(workspace, 'p')
	local failed = {}
	for _, name in ipairs(servers) do
		local config = vim.tbl_extend('force', vim.lsp.config[name], { root_dir = workspace, name = name })
		local ok, id = pcall(vim.lsp.start, config, { attach = false })
		local client = ok and id and vim.lsp.get_client_by_id(id)
		if client then vim.wait(15000, function() return client.initialized or client:is_stopped() end) end
		if client and client.initialized then
			print('OK: ' .. name)
		else
			table.insert(failed, name)
		end
		if client then client:stop(true) end
	end
	vim.fn.delete(workspace, 'rf')
	assert(#failed == 0, 'Failed to initialize: ' .. table.concat(failed, ', ') .. '; see :LspLog')
end

api.nvim_create_user_command('Pkg', menu, { desc = 'Manage editor packages' })
vim.keymap.set('n', '<leader>lp', menu, { desc = '[L]SP/[P]ackages' })

return { check = check }
