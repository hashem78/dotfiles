-- In-buffer markdown rendering (render-markdown.nvim). Renders headings, code
-- blocks, lists, tables, etc. via the core vim.treesitter engine -- it only
-- needs the markdown/markdown_inline parsers (declared in config/treesitter.lua),
-- NOT the archived nvim-treesitter plugin.
require("render-markdown").setup({
	-- In-process LSP completion source for checkboxes/callouts/links; picked up
	-- automatically by blink.cmp.
	completions = { lsp = { enabled = true } },
})
