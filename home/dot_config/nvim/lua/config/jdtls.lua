-- Java LSP via nvim-jdtls (owns its own lifecycle; NOT vim.lsp.enable'd).

-- Per-project jdtls data dir (a shared workspace corrupts indexes across repos).
-- Keyed on the resolved LSP root_dir, NOT getcwd(): two nvim instances in the
-- same project (or one launched from a parent dir) must not collide on a
-- single -data dir, or the second jdtls hits an Eclipse workspace lock and dies
-- with "exit code 13". The short path hash guarantees a unique dir per root.
local function workspace_data_dir(root_dir)
	local root = vim.fn.fnamemodify(root_dir or vim.fn.getcwd(), ":p")
	local project_name = vim.fn.fnamemodify(root, ":h:t")
	local hash = vim.fn.sha256(root):sub(1, 8)
	return vim.fn.stdpath("cache") .. "/jdtls/" .. project_name .. "-" .. hash .. "/workspace"
end

-- A JDK for Gradle import and the JavaSE runtime.
-- macOS: resolve via java_home. Otherwise the mise install, then the distro packages.
local function jdk_home(version)
	if vim.fn.has("mac") == 1 and vim.fn.executable("/usr/libexec/java_home") == 1 then
		local out = vim.fn.system({ "/usr/libexec/java_home", "-v", tostring(version) })
		if vim.v.shell_error == 0 then
			return vim.trim(out)
		end
	end

	local candidates = {
		vim.fn.expand(string.format("~/.local/share/mise/installs/java/temurin-%s", version)),
		string.format("/usr/lib/jvm/java-%s-openjdk-amd64", version),
		string.format("/usr/lib/jvm/java-%s-openjdk-arm64", version),
	}
	for _, home in ipairs(candidates) do
		if vim.uv.fs_stat(home .. "/bin/java") then
			return home
		end
	end
	return nil
end

local function attach_jdtls()
	local root_dir = vim.fs.root(0, { ".classpath", "settings.gradle.kts", "settings.gradle", "build.gradle.kts", "build.gradle", "pom.xml", ".git" })
	if not root_dir then
		return
	end

	local lombok_jar = vim.fn.glob("~/.local/share/mise/installs/http-lombok/latest/lombok-*.jar")
	local java_home = jdk_home(21)
	local server_home = jdk_home(25) -- jdtls 1.64 and newer do not start on 21

	local runtimes = {}
	if java_home then
		table.insert(runtimes, { name = "JavaSE-21", path = java_home, default = true })
	end
	if server_home then
		table.insert(runtimes, { name = "JavaSE-25", path = server_home })
	end

	-- vim.lsp.config.jdtls returns the resolved base config (from
	-- nvim-lspconfig's bundled lsp/jdtls.lua); merge our overrides on top.
	local config = vim.tbl_extend("force", vim.lsp.config.jdtls, {
		cmd = {
			"jdtls",
			"--java-executable",
			(server_home or "") .. "/bin/java",
			string.format("--jvm-arg=-javaagent:%s", lombok_jar),
			"-data",
			workspace_data_dir(root_dir),
		},
		root_dir = root_dir,
		-- jdtls reads these from the top-level `settings` table (sent via
		-- workspace/didChangeConfiguration), NOT from init_options.settings.
		settings = {
			java = {
				configuration = {
					runtimes = runtimes,
				},
				import = {
					gradle = {
						java = { home = java_home },
					},
				},
				inlayHints = {
					parameterNames = {
						enabled = "all",
					},
				},
				format = {
					enabled = false,
				},
			},
		},
	})

	require("jdtls").start_or_attach(config)
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "java" },
	callback = attach_jdtls,
})
