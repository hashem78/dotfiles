-- LSP wiring: mason (mason-org repos) + nvim-lspconfig base configs +
-- vim.lsp.config/enable. Server-specific settings live in lsp/<name>.lua.

-- Filter out noisy diagnostics from generated sources.
local orig_handler = vim.lsp.handlers["textDocument/publishDiagnostics"]
vim.lsp.handlers["textDocument/publishDiagnostics"] = function(err, result, ctx, config)
	local uri = (result and result.uri) or ""
	if uri:find("/generated%-sources/") then
		return
	end
	return orig_handler(err, result, ctx, config)
end

vim.api.nvim_create_autocmd("LspAttach", {
	group = vim.api.nvim_create_augroup("kickstart-lsp-attach", { clear = true }),
	callback = function(event)
		local client = vim.lsp.get_client_by_id(event.data.client_id)
		if client == nil then
			return
		end
		if client.name == "ruff" then
			-- Use ruff for linting/formatting only; let pyright own hover.
			---@diagnostic disable-next-line: inject-field
			client.server_capabilities.hoverProvider = false
		end

		require("shared").on_lsp_attach(client, event.buf)
	end,
})

-- Capabilities from blink + folding range (for nvim-ufo).
local capabilities = require("blink.cmp").get_lsp_capabilities()
capabilities.textDocument.foldingRange = {
	dynamicRegistration = false,
	lineFoldingOnly = true,
}
vim.lsp.config("*", { capabilities = capabilities })

local servers = { "lua_ls", "pyright", "ruff", "ts_ls" }
-- jdtls is intentionally NOT enabled here; nvim-jdtls owns its lifecycle via
-- start_or_attach (enabling it too would double-attach).

for _, server_name in ipairs(servers) do
	vim.lsp.enable(server_name)
end

-- mason: must set up mason first, then mason-lspconfig (with nvim-lspconfig on
-- rtp), then the tool installer. The registry tag pins the version of every tool.
-- jdtls comes from mise.
local tools = {
	"lua-language-server",
	"pyright",
	"ruff",
	"typescript-language-server",
	"google-java-format",
	"stylua",
	"prettier",
	"black",
	"isort",
}
vim.g.provision_tools = tools -- scripts/nvim-provision.lua waits for these
require("mason").setup({
	registries = { "github:mason-org/mason-registry@2026-12-26-naval-bonsai" },
})
require("mason-lspconfig").setup({
	automatic_enable = false, -- we call vim.lsp.enable ourselves above
	ensure_installed = {},
})
require("mason-tool-installer").setup({
	ensure_installed = tools,
	run_on_start = not vim.env.PROVISION_CHECK,
})
