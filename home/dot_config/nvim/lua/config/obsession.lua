-- vim-obsession: continuously-updated session files (:Obsession). The plugin
-- itself never auto-starts; it only tracks after :Obsession, and auto-resumes a
-- session when one is loaded via `:source`/`-S`. This autocmd adds the missing
-- piece: on startup, if the cwd already has an obsession Session.vim, source it
-- so the layout is restored AND tracking resumes automatically.
--
-- Deliberately conservative: it only resumes an EXISTING Session.vim; it never
-- creates one where none exists, so opening nvim in an untracked dir is
-- unchanged. Run :Obsession once in a project to start tracking.
vim.api.nvim_create_autocmd("VimEnter", {
	group = vim.api.nvim_create_augroup("obsession-autoresume", { clear = true }),
	nested = true, -- let the sourced session fire its own FileType/BufRead autocmds
	callback = function()
		-- Skip if nvim was opened with file args or piped stdin -- the user has
		-- an explicit target and doesn't want a session yanking the layout.
		if vim.fn.argc() ~= 0 then
			return
		end
		-- Skip if a session is already being tracked (e.g. started via -S).
		if vim.g.this_obsession then
			return
		end
		local session = vim.fn.getcwd() .. "/Session.vim"
		if vim.fn.filereadable(session) == 1 then
			vim.cmd("silent! source " .. vim.fn.fnameescape(session))
		end
	end,
})
