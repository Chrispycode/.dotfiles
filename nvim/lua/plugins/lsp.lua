-- Native LSP setup (Neovim 0.12+). No nvim-lspconfig, no mason, no conform.
-- The launcher selects the editor toolchain independently of the workspace.
local config = assert(vim.uv.fs_realpath(vim.fn.stdpath('config')))
local root = vim.fs.dirname(config)
local mise = vim.fn.exepath('mise')
if mise == '' then mise = vim.fn.expand('~/.local/bin/mise') end

local function tool(...)
	local args = { ... }
	return function(dispatchers, client)
		-- mise -C selects our config; restore the LSP workspace before exec.
		local cmd = { mise, '-C', root, 'exec', '--', 'sh', '-c',
			'cd "$1" && shift && exec "$@"', 'sh', client.root_dir or vim.uv.cwd() }
		return vim.lsp.rpc.start(vim.list_extend(cmd, args), dispatchers, {
			env = vim.tbl_extend('force', client.cmd_env or {}, {
				MISE_AUTO_INSTALL = 'false', MISE_ACTIVATE_AGGRESSIVE = 'true',
			}),
		})
	end
end

local function npm_server(name)
	return tool(vim.fs.joinpath(config, 'node_modules', '.bin', name), '--stdio')
end

vim.diagnostic.config { virtual_text = false }

local highlight_group = vim.api.nvim_create_augroup('user-lsp-highlight', { clear = true })
local highlight_method = vim.lsp.protocol.Methods.textDocument_documentHighlight

local function setup_highlights(buf)
	local opts = { group = highlight_group, buffer = buf }
	if #vim.api.nvim_get_autocmds(opts) > 0 then return end
	vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
		group = highlight_group, buffer = buf, callback = vim.lsp.buf.document_highlight,
	})
	vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
		group = highlight_group, buffer = buf, callback = vim.lsp.buf.clear_references,
	})
	vim.api.nvim_create_autocmd('LspDetach', {
		group = highlight_group, buffer = buf,
		callback = function(event)
			-- LspDetach runs before the departing client is removed.
			for _, client in ipairs(vim.lsp.get_clients { bufnr = buf, method = highlight_method }) do
				if client.id ~= event.data.client_id then return end
			end
			vim.api.nvim_buf_call(buf, vim.lsp.buf.clear_references)
			vim.api.nvim_clear_autocmds(opts)
		end,
	})
end

-- LspAttach: keymaps, highlights, document colors, inlay hints, format
vim.api.nvim_create_autocmd('LspAttach', {
	group = vim.api.nvim_create_augroup('user-lsp-attach', { clear = true }),
	callback = function(event)
		local map = function(keys, func, desc)
			vim.keymap.set('n', keys, func, { buffer = event.buf, desc = 'LSP: ' .. desc })
		end
		map('<leader>ld', vim.diagnostic.open_float, '[l]ine [D]iagnostic')
		map('<leader>f', function()
			vim.lsp.buf.format { async = true }
		end, '[F]ormat buffer')

		local client = vim.lsp.get_client_by_id(event.data.client_id)
		if not client then return end

		if client:supports_method(highlight_method, event.buf) then setup_highlights(event.buf) end

		if client:supports_method(vim.lsp.protocol.Methods.textDocument_documentColor, event.buf) then
			vim.lsp.document_color.enable(true, { bufnr = event.buf })
		end

		if client:supports_method(vim.lsp.protocol.Methods.textDocument_inlayHint, event.buf) then
			map('<leader>th', function()
				local filter = { bufnr = event.buf }
				vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(filter), filter)
			end, '[T]oggle Inlay [H]ints')
		end
	end,
})

-- ============================================================================
-- Server configurations
-- ============================================================================

-- ruby-lsp: https://github.com/Shopify/ruby-lsp
vim.lsp.config('ruby_lsp', {
	cmd = tool('bundle', 'exec', 'ruby-lsp'),
	cmd_env = { BUNDLE_GEMFILE = root .. '/Gemfile', BUNDLE_PATH = config .. '/.bundle', BUNDLE_FROZEN = 'true' },
	filetypes = { 'ruby', 'eruby' },
	root_markers = { 'Gemfile.lock', '*.gemspec', 'Gemfile', '.git' },
	init_options = { formatter = 'auto' },
})

-- herb-language-server: https://github.com/marcoroth/herb
-- Install: npm install (see nvim/package.json)
vim.lsp.config('herb_ls', {
	cmd = npm_server('herb-language-server'),
	filetypes = { 'html', 'eruby' },
	root_markers = { 'Gemfile', '.git' },
	settings = {
		languageServerHerb = {
			linter = {
				excludedRules = {
					'erb-require-trailing-newline',
					'erb-no-extra-newline',
					'html-no-block-inside-inline',
				},
			},
			formatter = {
				maxLineLength = 160,
				enabled = true,
			},
		},
	},
})

-- qmlls: https://doc.qt.io/qt-6/qtqml-tooling-qmlls.html
-- Install: pacman -S qt6-declarative  (ships with Qt)
vim.lsp.config('qmlls', {
	cmd = { 'qmlls6', '-E' },
	filetypes = { 'qml', 'qmljs' },
	root_markers = { '.git' },
})

-- lua-language-server: https://github.com/luals/lua-language-server
-- Install mise use aqua:LuaLS/lua-language-server
vim.lsp.config('lua_ls', {
	cmd = tool('lua-language-server', '--logpath=' .. vim.fn.stdpath('state') .. '/luals'),
	filetypes = { 'lua' },
	root_markers = {
		{ '.luarc.json', '.luarc.jsonc', '.emmyrc.json' },
		{ '.luacheckrc', '.stylua.toml', 'stylua.toml', 'selene.toml', 'selene.yml' },
		{ '.git' },
	},
	settings = {
		Lua = {
			completion = { callSnippet = 'Replace' },
			diagnostics = { disable = { 'missing-fields' }, globals = { 'vim' } },
		},
	},
})

-- vscode-css-language-server: https://github.com/hrsh7th/vscode-langservers-extracted
vim.lsp.config('cssls', {
	cmd = npm_server('vscode-css-language-server'),
	filetypes = { 'css', 'scss', 'less' },
	init_options = { provideFormatter = true },
	root_markers = { 'package.json', '.git' },
	settings = {
		css = { validate = true },
		scss = { validate = true },
		less = { validate = true },
	},
})

-- typescript-language-server: https://github.com/typescript-language-server/typescript-language-server
vim.lsp.config('ts_ls', {
	cmd = npm_server('typescript-language-server'),
	filetypes = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
	init_options = { hostInfo = 'neovim' },
	root_markers = {
		{ 'package-lock.json', 'yarn.lock', 'pnpm-lock.yaml', 'bun.lockb', 'bun.lock' },
		{ '.git' },
	},
})

-- pyright: https://github.com/microsoft/pyright
vim.lsp.config('pyright', {
	cmd = npm_server('pyright-langserver'),
	filetypes = { 'python' },
	root_markers = {
		'pyrightconfig.json', 'pyproject.toml', 'setup.py',
		'setup.cfg', 'requirements.txt', 'Pipfile', '.git',
	},
	settings = {
		python = {
			analysis = {
				autoSearchPaths = true,
				useLibraryCodeForTypes = true,
				diagnosticMode = 'openFilesOnly',
			},
		},
	},
})

local servers = {
	'ruby_lsp',
	'herb_ls',
	'qmlls',
	'lua_ls',
	'cssls',
	'ts_ls',
	'pyright',
}

vim.lsp.enable(servers)
return servers
