--!nonstrict
--[[
	Build-structure assertions — Lune, run in CI after the Rojo build:

		lune run tests/build_structure

	Deserializes build.rbxl with Lune's @lune/roblox builtin (file-level
	only: no scripts execute and no engine behavior is claimed) and
	asserts the structural contract the rest of the pipeline relies on:

	- the SelfTest module is present in the build at its contract path;
	- the template's required instances (persistence modules,
	  bootstraps) exist with the expected classes;
	- every remote listed in `requiredRemotes` exists — game repos list
	  the RemoteEvents / RemoteFunctions their client and server rely
	  on here, so a renamed or dropped remote fails CI instead of
	  failing silently in a live server.

	Evidence level: statically checked (category taxonomy). This never
	substitutes for the in-engine SelfTest run; it lets the key-free
	gate catch a broken build shape before any publish step.
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local BUILD_PATH = "build.rbxl"

-- { service, path (below the service), className }
local requiredInstances = {
	{ service = "ReplicatedStorage", path = { "Shared", "SelfTest" }, className = "ModuleScript" },
	{ service = "ReplicatedStorage", path = { "Shared", "Version" }, className = "ModuleScript" },
	{
		service = "ServerScriptService",
		path = { "Server", "ServerBootstrap" },
		className = "Script",
	},
	{
		service = "ServerScriptService",
		path = { "Server", "Data", "ProfileCore" },
		className = "ModuleScript",
	},
	{
		service = "ServerScriptService",
		path = { "Server", "Data", "ProfileStore" },
		className = "ModuleScript",
	},
	{
		service = "ServerScriptService",
		path = { "Server", "Data", "ProfileRoundTripSelfTest" },
		className = "ModuleScript",
	},
	{
		service = "StarterPlayer",
		path = { "StarterPlayerScripts", "Client", "ClientBootstrap" },
		className = "LocalScript",
	},
}

-- Remotes the build must contain: { service, path, className } with
-- className "RemoteEvent" or "RemoteFunction". The template defines
-- no remotes yet, so this list is empty — the assertion mechanism is
-- part of the gate from day one, and a game repo fills the list in as
-- it adds remotes.
local requiredRemotes = {}

local function findPath(root, path)
	local node = root
	for _, name in path do
		node = node:FindFirstChild(name)
		if node == nil then
			return nil
		end
	end
	return node
end

local failures = {}

local function assertInstance(place, entry)
	local service = place:GetService(entry.service)
	local node = if service ~= nil then findPath(service, entry.path) else nil
	local label = entry.service .. "/" .. table.concat(entry.path, "/")
	if node == nil then
		table.insert(failures, label .. " is missing from the build")
	elseif node.ClassName ~= entry.className then
		table.insert(
			failures,
			string.format("%s is a %s, expected %s", label, node.ClassName, entry.className)
		)
	else
		print(string.format("OK %s (%s)", label, node.ClassName))
	end
end

local place = roblox.deserializePlace(fs.readFile(BUILD_PATH))

for _, entry in requiredInstances do
	assertInstance(place, entry)
end
for _, entry in requiredRemotes do
	assertInstance(place, entry)
end

if #failures > 0 then
	for _, failure in failures do
		print("FAIL " .. failure)
	end
	error(string.format("build structure: %d assertion(s) failed", #failures))
end

print(
	string.format(
		"build structure: all %d assertions passed",
		#requiredInstances + #requiredRemotes
	)
)
