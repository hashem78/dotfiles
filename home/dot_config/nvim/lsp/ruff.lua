return {
	-- init_options is a top-level vim.lsp.config key (LSP initializationOptions),
	-- NOT nested under settings -- otherwise ruff never receives the binary path.
	init_options = {
		settings = {
			path = { vim.fn.exepath("ruff") },
		},
	},
}
