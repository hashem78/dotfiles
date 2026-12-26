-- Misc plugins. Vimscript ones (fugitive, sleuth, tmux-navigator, undotree) are
-- sourced via load=true in pack.lua; here we configure the Lua ones and set keymaps.

require("Comment").setup()

require("mini.move").setup({
	mappings = { down = "J", up = "K" },
})

-- mini.statusline with the default layout, plus a vim-obsession indicator
-- (`[$]` tracking / `[S]` paused; empty when off) in the right-hand fileinfo
-- group. ObsessionStatus() is a global vimscript fn provided by vim-obsession.
local statusline = require("mini.statusline")
statusline.setup({
	content = {
		active = function()
			local mode, mode_hl = statusline.section_mode({ trunc_width = 120 })
			local git = statusline.section_git({ trunc_width = 40 })
			local diff = statusline.section_diff({ trunc_width = 75 })
			local diagnostics = statusline.section_diagnostics({ trunc_width = 75 })
			local lsp = statusline.section_lsp({ trunc_width = 75 })
			local filename = statusline.section_filename({ trunc_width = 140 })
			local fileinfo = statusline.section_fileinfo({ trunc_width = 120 })
			local location = statusline.section_location({ trunc_width = 75 })
			local search = statusline.section_searchcount({ trunc_width = 75 })
			-- Guard the call: ObsessionStatus only exists once vim-obsession loaded.
			local obsession = vim.fn.exists("*ObsessionStatus") == 1 and vim.fn.ObsessionStatus() or ""

			return statusline.combine_groups({
				{ hl = mode_hl, strings = { mode } },
				{ hl = "MiniStatuslineDevinfo", strings = { git, diff, diagnostics, lsp } },
				"%<", -- Mark general truncate point
				{ hl = "MiniStatuslineFilename", strings = { filename } },
				"%=", -- End left alignment
				{ hl = "MiniStatuslineFileinfo", strings = { obsession, fileinfo } },
				{ hl = mode_hl, strings = { search, location } },
			})
		end,
	},
})

vim.keymap.set("n", "<leader><F5>", vim.cmd.UndotreeToggle, { desc = "Toggle undotree" })

vim.keymap.set("n", "<leader>gg", "<cmd>LazyGit<cr>", { desc = "LazyGit" })
