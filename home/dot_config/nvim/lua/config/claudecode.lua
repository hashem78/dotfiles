-- Claude Code IDE integration. Claude runs in its own tmux pane or window and
-- attaches to this Neovim with `/ide`; the CLI only lists an IDE whose cwd
-- contains Claude's, so start both in the same root. Edit diffs only open here
-- in Claude's Manual permission mode; Auto and accept-edits write to disk.
require("claudecode").setup({
	terminal = { provider = "none" },
})

local map = vim.keymap.set
map("v", "<leader>is", "<cmd>ClaudeCodeSend<cr>", { desc = "Send selection to Claude" })
map("n", "<leader>if", "<cmd>ClaudeCodeAdd %<cr>", { desc = "Add file to Claude" })
map("n", "<leader>ia", "<cmd>ClaudeCodeDiffAccept<cr>", { desc = "Accept Claude diff" })
map("n", "<leader>id", "<cmd>ClaudeCodeDiffDeny<cr>", { desc = "Deny Claude diff" })

-- Jump to the tmux pane running Claude after a send, preferring the one in
-- this cwd when several sessions are open.
local function focus_claude_pane()
	if not vim.env.TMUX then
		return
	end
	local cwd = vim.fn.getcwd()
	local panes =
		vim.fn.systemlist({ "tmux", "list-panes", "-s", "-F", "#{pane_id}\t#{pane_current_command}\t#{pane_current_path}" })
	local target
	for _, line in ipairs(panes) do
		local id, cmd, path = unpack(vim.split(line, "\t"))
		if cmd == "claude" then
			if path == cwd then
				target = id
				break
			end
			target = target or id
		end
	end
	if target then
		vim.fn.system({ "tmux", "select-window", "-t", target })
		vim.fn.system({ "tmux", "select-pane", "-t", target })
	end
end

vim.api.nvim_create_autocmd("User", {
	group = vim.api.nvim_create_augroup("claudecode-focus", { clear = true }),
	pattern = "ClaudeCodeSendComplete",
	callback = focus_claude_pane,
})

-- 'autoread' alone never reloads: Claude writes files directly outside Manual
-- mode, and a stale buffer saved later would overwrite its change.
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, {
	group = vim.api.nvim_create_augroup("claudecode-checktime", { clear = true }),
	callback = function()
		if vim.fn.getcmdwintype() == "" then
			vim.cmd.checktime()
		end
	end,
})
