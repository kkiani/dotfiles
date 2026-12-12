vim.lsp.config("emmylua_ls", {
	cmd = { "emmylua_ls" },
	filetypes = { "lua" },
	root_markers = { ".emmyrc.json", ".luarc.json", ".git" },
})

vim.lsp.config("gopls", {
	cmd = { "gopls" },
	filetypes = { "go", "gomod", "gowork", "gotmpl" },
	root_markers = { "go.work", "go.mod", ".git" },
})

vim.lsp.config("ty", {
    cmd = {"ty", "server"},
    filetype = {"python"},
    root_dir = vim.fs.root(0, {".git/", "pyproject.toml"}),
})

vim.lsp.config("sourcekit", {
	cmd = { "xcrun", "sourcekit-lsp" },
	filetypes = { "swift", "objc", "objcpp" },
	root_dir = function(bufnr, on_dir)
		local root = vim.fs.root(bufnr, { "buildServer.json", "Package.swift" })
			or vim.fs.root(bufnr, function(name)
				return name:match("%.xcworkspace$") or name:match("%.xcodeproj$")
			end)
			or vim.fs.root(bufnr, ".git")
		if root then
			on_dir(root)
		end
	end,
	capabilities = {
		workspace = { didChangeWatchedFiles = { dynamicRegistration = true } },
	},
})
