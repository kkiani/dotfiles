vim.opt_local.shiftwidth = 4
vim.opt_local.tabstop = 4
vim.opt_local.expandtab = true
vim.opt_local.colorcolumn = "120"

vim.lsp.enable("sourcekit")

local buf = vim.api.nvim_get_current_buf()

-- Returns the project root and kind: "spm" (Package.swift) or "xcode" (.xcworkspace/.xcodeproj).
local function project()
	local spm = vim.fs.root(buf, "Package.swift")
	if spm then
		return { root = spm, kind = "spm" }
	end
	local found = vim.fs.find(function(name)
		return name:match("%.xcworkspace$") or name:match("%.xcodeproj$")
	end, { upward = true, path = vim.fs.dirname(vim.api.nvim_buf_get_name(buf)), limit = math.huge })
	-- Prefer a workspace over a project (CocoaPods/SPM-in-Xcode setups), skip the
	-- project.xcworkspace that lives inside every .xcodeproj.
	local container
	for _, path in ipairs(found) do
		if not path:match("%.xcodeproj/") then
			if path:match("%.xcworkspace$") then
				container = path
				break
			end
			container = container or path
		end
	end
	if container then
		local flag = container:match("%.xcworkspace$") and "-workspace" or "-project"
		local name = vim.fn.fnamemodify(container, ":t:r")
		return { root = vim.fs.dirname(container), kind = "xcode", flag = flag, container = container, name = name }
	end
end

local function term(cmd, cwd)
	vim.cmd("wa")
	vim.cmd("botright split")
	vim.fn.jobstart(cmd, { term = true, cwd = cwd })
	vim.cmd("setlocal nonumber norelativenumber signcolumn=no")
end

-- Asks for the Xcode scheme (defaults to the project name) and calls fn(scheme).
local function with_scheme(p, fn)
	vim.ui.input({ prompt = "Scheme: ", default = vim.b[buf].xcode_scheme or p.name }, function(scheme)
		if scheme and scheme ~= "" then
			vim.b[buf].xcode_scheme = scheme
			fn(scheme)
		end
	end)
end

local function xcodebuild(action)
	return function()
		local p = project()
		if not p then
			return vim.notify("No Package.swift or Xcode project found", vim.log.levels.WARN)
		end
		if p.kind == "spm" then
			return term({ "swift", action }, p.root)
		end
		with_scheme(p, function(scheme)
			term({ "xcodebuild", p.flag, p.container, "-scheme", scheme, action }, p.root)
		end)
	end
end

vim.api.nvim_buf_create_user_command(buf, "Build", xcodebuild("build"), { desc = "Build Swift package / Xcode scheme" })
vim.api.nvim_buf_create_user_command(buf, "Test", xcodebuild("test"), { desc = "Test Swift package / Xcode scheme" })

vim.api.nvim_buf_create_user_command(buf, "Run", function()
	local p = project()
	if not p or p.kind ~= "spm" then
		return vim.notify(":Run only supports Swift packages; run Xcode apps from Xcode", vim.log.levels.WARN)
	end
	term({ "swift", "run" }, p.root)
end, { desc = "Run Swift package" })

vim.api.nvim_buf_create_user_command(buf, "XcodeBuildServer", function()
	local p = project()
	if not p or p.kind ~= "xcode" then
		return vim.notify("No .xcodeproj/.xcworkspace found", vim.log.levels.WARN)
	end
	if vim.fn.executable("xcode-build-server") == 0 then
		return vim.notify("xcode-build-server not installed (brew install xcode-build-server)", vim.log.levels.ERROR)
	end
	with_scheme(p, function(scheme)
		vim.system(
			{ "xcode-build-server", "config", p.flag, p.container, "-scheme", scheme },
			{ cwd = p.root, text = true },
			vim.schedule_wrap(function(res)
				if res.code ~= 0 then
					return vim.notify("xcode-build-server failed:\n" .. (res.stderr or ""), vim.log.levels.ERROR)
				end
				vim.notify("buildServer.json written to " .. p.root .. "; restarting sourcekit")
				vim.cmd("lsp restart sourcekit")
			end)
		)
	end)
end, { desc = "Generate buildServer.json so sourcekit-lsp understands the Xcode project" })
