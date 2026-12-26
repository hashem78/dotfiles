local fzfLua = require("fzf-lua")

-- Pick a git repo under ~/development and open lazygit in it, without cd-ing.
local function open_repo_lazygit()
	local base = vim.fn.expand("~/development")
	local candidates = vim.fn.glob(base .. "/*", true, true)

	local repos = {} -- display label -> absolute path
	local labels = {}
	for _, dir in ipairs(candidates) do
		-- .git is a directory in normal repos, a file in worktrees/submodules.
		if vim.fn.isdirectory(dir .. "/.git") == 1 or vim.fn.filereadable(dir .. "/.git") == 1 then
			local label = vim.fn.fnamemodify(dir, ":t")
			repos[label] = dir
			table.insert(labels, label)
		end
	end

	if #labels == 0 then
		vim.notify("No git repos found under " .. base, vim.log.levels.WARN)
		return
	end

	table.sort(labels)
	fzfLua.fzf_exec(labels, {
		prompt = "Repo > ",
		winopts = { title = "  LazyGit Repo (" .. "~/development" .. ") ", title_pos = "center" },
		actions = {
			["default"] = function(selected)
				if selected and #selected > 0 then
					require("lazygit").lazygit(repos[selected[1]])
				end
			end,
		},
	})
end

fzfLua.setup({
	files = {
		formatter = "path.filename_first",
	},
	live_grep = {
		formatter = "path.filename_first",
	},
})

vim.keymap.set("n", "<leader>?", fzfLua.oldfiles, { desc = "[?] Find recently opened files" })
vim.keymap.set("n", "<leader><space>", fzfLua.buffers, { desc = "[ ] Find existing buffers" })

vim.keymap.set("n", "<leader>ss", fzfLua.builtin, { desc = "[S]earch [S]elect Telescope" })
vim.keymap.set("n", "<leader>gf", fzfLua.git_files, { desc = "Search [G]it [F]iles" })
vim.keymap.set("n", "<leader>sf", fzfLua.files, { desc = "[S]earch [F]iles" })
vim.keymap.set("n", "<leader>sh", fzfLua.helptags, { desc = "[S]earch [H]elp" })
vim.keymap.set("n", "<leader>sw", fzfLua.grep_cword, { desc = "[S]earch current [W]ord" })
vim.keymap.set("n", "<leader>sg", fzfLua.live_grep, { desc = "[S]earch by [G]rep" })
vim.keymap.set("n", "<leader>sr", fzfLua.resume, { desc = "[S]earch [R]esume" })
vim.keymap.set("n", "<leader>qf", fzfLua.quickfix, { desc = "[Q]uick[F]ix list" })

vim.keymap.set("n", "<leader>st", fzfLua.tmux_buffers, { desc = "[S]earch [T]mux buffers" })

vim.keymap.set("n", "<leader>gG", open_repo_lazygit, { desc = "Pick repo + LazyGit" })
