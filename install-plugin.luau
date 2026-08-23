--> Installs the SmartMotion Baker Roblox Studio plugin.

local fs = require("@lune/fs")
local process = require("@lune/process")

local DEFAULT_FILE_NAME = "SmartMotionBaker.rbxmx"

local sep = if process.os == "windows" then "\\" else "/"

local function join(...)
	local parts = { ... }
	local path = tostring(parts[1] or "")

	for index = 2, #parts do
		local part = tostring(parts[index])
		while part:sub(1, 1) == "/" or part:sub(1, 1) == "\\" do
			part = part:sub(2)
		end

		if path:sub(-1) ~= "/" and path:sub(-1) ~= "\\" then
			path ..= sep
		end

		path ..= part
	end

	return path
end

local function metadata(path)
	local ok, meta = pcall(fs.metadata, path)
	if ok then return meta end
	return nil
end

local function exists(path)
	local meta = metadata(path)
	return meta ~= nil and meta.exists == true
end

local function isDir(path)
	local meta = metadata(path)
	return meta ~= nil and meta.exists == true and meta.kind == "dir"
end

local function parentOf(path)
	local clean = path:gsub("[/\\]+$", "")
	local parent = clean:match("^(.*)[/\\][^/\\]+$")
	if parent == nil or parent == "" or parent == clean then return nil end
	return parent
end

local function findRepoRoot(start)
	local current = start

	for _ = 1, 16 do
		if exists(join(current, "plugin.project.json")) then return current end

		local parent = parentOf(current)
		if parent == nil then break end

		current = parent
	end

	error("Could not find plugin.project.json. Run this from the repository root.")
end

local function usage()
	print("Usage: lune run install-plugin [--plugin-dir <path>] [--file-name <name.rbxmx>]")
end

local function parseArgs()
	local pluginDir = nil
	local fileName = DEFAULT_FILE_NAME

	local index = 1
	while index <= #process.args do
		local arg = process.args[index]

		if arg == "--help" or arg == "-h" then
			usage()
			process.exit(0)
		elseif arg == "--plugin-dir" then
			pluginDir = process.args[index + 1]
			if pluginDir == nil or pluginDir == "" then error("--plugin-dir requires a path") end
			index += 2
		elseif arg == "--file-name" then
			fileName = process.args[index + 1]
			if fileName == nil or fileName == "" then error("--file-name requires a file name") end
			index += 2
		else
			error(`Unknown argument: {arg}`)
		end
	end

	if not (fileName:match("%.rbxmx$") or fileName:match("%.rbxm$")) then
		error("--file-name must end with .rbxmx or .rbxm")
	end

	return pluginDir, fileName
end

local function defaultPluginDir()
	if process.os == "windows" then
		local localAppData = process.env.LOCALAPPDATA
		if localAppData == nil or localAppData == "" then
			error("LOCALAPPDATA is not set. Pass --plugin-dir explicitly.")
		end
		return join(localAppData, "Roblox", "Plugins")
	elseif process.os == "macos" then
		local home = process.env.HOME
		if home == nil or home == "" then
			error("HOME is not set. Pass --plugin-dir explicitly.")
		end
		return join(home, "Documents", "Roblox", "Plugins")
	end

	error(
		"Default Roblox Studio plugin folder is unknown for this OS. Pass --plugin-dir explicitly."
	)
end

local function exec(program, args, cwd)
	local ok, result = pcall(process.exec, program, args, {
		cwd = cwd,
	})

	if not ok then return false, {
		code = -1,
		stdout = "",
		stderr = tostring(result),
	} end

	return result.ok, result
end

local repoRoot = findRepoRoot(process.cwd)
local pluginDir, fileName = parseArgs()
pluginDir = pluginDir or defaultPluginDir()

if not isDir(pluginDir) then fs.writeDir(pluginDir) end

local projectFile = join(repoRoot, "plugin.project.json")
local outputPath = join(pluginDir, fileName)

local hasRojo, rojoVersion = exec("rojo", { "--version" }, repoRoot)
if not hasRojo then
	print("Rojo was not ready; running rokit install...")
	local ok, rokitResult = exec("rokit", { "install" }, repoRoot)
	if not ok then
		if rokitResult.stdout ~= "" then print(rokitResult.stdout) end
		if rokitResult.stderr ~= "" then print(rokitResult.stderr) end
		error("rokit install failed")
	end
else
	local version = rojoVersion.stdout:gsub("%s+$", "")
	if version ~= "" then print(`Using {version}`) end
end

print(`Building {fileName}...`)
local ok, result = exec(
	"rojo",
	{ "build", projectFile, "--output", outputPath, "--color", "never" },
	repoRoot
)
if result.stdout ~= "" then
	local stdout = result.stdout:gsub("%s+$", "")
	print(stdout)
end

if not ok then
	if result.stderr ~= "" then
		local stderr = result.stderr:gsub("%s+$", "")
		print(stderr)
	end
	error(`rojo build failed with exit code {result.code}`)
end

if not exists(outputPath) then error(`Expected plugin file was not created: {outputPath}`) end

local legacyPath = join(pluginDir, "SmartMotionBaker.rbxm")
if outputPath ~= legacyPath and exists(legacyPath) then
	fs.removeFile(legacyPath)
	print(`Removed legacy plugin file: {legacyPath}`)
end

print("Installed SmartMotion Baker:")
print(`  {outputPath}`)
print("Restart Roblox Studio, or disable/enable the plugin if Studio is already open.")
