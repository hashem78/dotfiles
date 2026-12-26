-- Inline image rendering (image.nvim) via the Kitty graphics protocol.
-- Requirements on this setup, all satisfied:
--   * terminal = kitty (implements the graphics protocol)
--   * tmux `allow-passthrough on` (set in tmux.conf) so escapes reach kitty
--   * ImageMagick CLI (convert/identify) for the magick_cli processor -- avoids
--     the magick luarock (luarocks isn't packaged on AL2023).
--
-- TTY-DETECTION FIX: over SSH, image.nvim uses "direct" transmission and writes
-- Kitty escapes to `editor_tty`, which it derives via io.popen("tty"). In
-- Neovim 0.10+'s TUI/core split that subprocess has a pipe for stdin, so it
-- resolves to the WRONG pts (another session's terminal) -- images transmit but
-- render blank. Override get_tty to nvim's real controlling terminal via
-- /proc/<pid>/fd/0 before the kitty backend captures it at require time.
local term = require("image.utils.term")
term.get_tty = function()
	for _, fd in ipairs({ 0, 1, 2 }) do
		local link = vim.uv.fs_readlink("/proc/self/fd/" .. fd)
		if link and link:match("^/dev/pts/") then
			return link
		end
	end
	-- Fallback to the original behaviour if /proc isn't usable.
	local handle = io.popen("tty 2>/dev/null")
	if handle then
		local result = vim.fn.trim(handle:read("*a"))
		handle:close()
		if result ~= "" then
			return result
		end
	end
	return nil
end

require("image").setup({
	backend = "kitty",
	processor = "magick_cli",
	-- TEMP debug: writes why images do/don't render to /tmp/image.nvim.log.
	debug = { enabled = true, file_path = "/tmp/image.nvim.log", level = "debug" },
	integrations = {
		markdown = {
			enabled = true,
			only_render_image_at_cursor = false,
			filetypes = { "markdown", "vimwiki" },
		},
	},
	-- Clamp height so a big diagram doesn't blow out the buffer.
	max_height_window_percentage = 50,
	-- Keep images drawn regardless of editor focus. IMPORTANT: leave
	-- tmux_show_only_in_active_window = false. When true (inside tmux) it wires
	-- images to the focus-hide path, and tmux's frequent FocusLost events then
	-- clear them and they never re-render (symptom: log shows only "clear",
	-- Rendered: false).
	editor_only_render_when_focused = false,
	tmux_show_only_in_active_window = false,
})
