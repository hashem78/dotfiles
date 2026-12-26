-- Wait until every mason tool and tree-sitter parser of the config is installed, then
-- quit; exit non-zero with the names that are missing. The config starts the installs
-- itself, but in the background, so a plain `nvim +qa` kills them.
-- PROVISION_CHECK=1 only checks; the config reads it too, and then starts no install.
local check = vim.env.PROVISION_CHECK == "1"
local deadline = vim.uv.now() + (check and 0 or 400) * 1000

-- By path: on a first start this directory does not exist yet, so it is not in runtimepath.
local parsers = vim.fn.stdpath("data") .. "/site/parser/"

local function missing()
	local out = {}
	local ok, registry = pcall(require, "mason-registry")
	for _, name in ipairs(vim.g.provision_tools or { "config did not load" }) do
		if not ok or not registry.is_installed(name) then
			table.insert(out, name)
		end
	end
	for _, lang in ipairs(vim.g.provision_parsers or { "config did not load" }) do
		if not vim.uv.fs_stat(parsers .. lang .. ".so") then
			table.insert(out, "parser " .. lang)
		end
	end
	return out
end

-- An install that was cut off leaves a lock file, and mason then refuses that tool until
-- someone forces it. The installs the config started get a head start.
local next_push = vim.uv.now() + 15000
local function push()
	if check or vim.uv.now() < next_push then
		return
	end
	next_push = vim.uv.now() + 60000
	local registry = require("mason-registry")
	for _, name in ipairs(vim.g.provision_tools or {}) do
		local ok, pkg = pcall(registry.get_package, name)
		if ok and not pkg:is_installed() and not pkg:is_installing() then
			pcall(pkg.install, pkg, { force = true })
		end
	end
end

local function poll()
	push()
	local left = missing()
	if #left == 0 then
		vim.cmd("qa!")
	elseif vim.uv.now() >= deadline then
		io.stderr:write("\nnvim-provision: missing: " .. table.concat(left, ", ") .. "\n")
		vim.cmd("cquit 1")
	else
		vim.defer_fn(poll, 1000)
	end
end

vim.schedule(poll)
