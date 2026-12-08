--!nonstrict
--[[
	Build-structure assertions — Lune, run in CI after the Rojo build:

		lune run tests/build_structure

	Deserializes build.rbxl with Lune's @lune/roblox builtin and asserts:
	- all required scripts/modules exist at contract paths with expected classes;
	- all 14 remotes exist in ReplicatedStorage/Remotes;
	- representative Hub and Lane parts sit at their authored CFrame positions
	  (never silently dropped to origin (0,0,0) — CyberCache lesson).
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local BalanceConfig = require("../src/shared/BalanceConfig")

local BUILD_PATH = "build.rbxl"

local requiredInstances = {
	{ service = "ReplicatedStorage", path = { "Shared", "SelfTest" }, className = "ModuleScript" },
	{ service = "ReplicatedStorage", path = { "Shared", "Version" }, className = "ModuleScript" },
	{
		service = "ReplicatedStorage",
		path = { "Shared", "BalanceConfig" },
		className = "ModuleScript",
	},
	{ service = "ReplicatedStorage", path = { "Shared", "Economy" }, className = "ModuleScript" },
	{
		service = "ReplicatedStorage",
		path = { "Shared", "DamageModel" },
		className = "ModuleScript",
	},
	{
		service = "ReplicatedStorage",
		path = { "Shared", "HitDetection" },
		className = "ModuleScript",
	},
	{
		service = "ReplicatedStorage",
		path = { "Shared", "FieldGenerator" },
		className = "ModuleScript",
	},
	{
		service = "ReplicatedStorage",
		path = { "Shared", "LaneLayout" },
		className = "ModuleScript",
	},
	{
		service = "ReplicatedStorage",
		path = { "Shared", "Telemetry" },
		className = "ModuleScript",
	},
	{
		service = "ServerScriptService",
		path = { "Server", "ServerBootstrap" },
		className = "Script",
	},
	{
		service = "ServerScriptService",
		path = { "Server", "FieldBuilder" },
		className = "ModuleScript",
	},
	{
		service = "ReplicatedStorage",
		path = { "Shared", "GameCore" },
		className = "ModuleScript",
	},
	{
		service = "ServerScriptService",
		path = { "Server", "GameServer" },
		className = "ModuleScript",
	},
	{
		service = "ServerScriptService",
		path = { "Server", "DemolitionSelfTest" },
		className = "ModuleScript",
	},
	{
		service = "StarterPlayer",
		path = { "StarterPlayerScripts", "Client", "AimController" },
		className = "ModuleScript",
	},
	{
		service = "StarterPlayer",
		path = { "StarterPlayerScripts", "Client", "HudController" },
		className = "ModuleScript",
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

local requiredRemotes = {
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "LaunchShot" },
		className = "RemoteEvent",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "ReportImpact" },
		className = "RemoteEvent",
	},
	{ service = "ReplicatedStorage", path = { "Remotes", "EndShot" }, className = "RemoteEvent" },
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "PurchaseProductIntent" },
		className = "RemoteEvent",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "ServerEvent" },
		className = "RemoteEvent",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "BuyProjectileUpgrade" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "BuyLauncherUpgrade" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "UnlockDistrict" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "SelectDistrict" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "CondemnCity" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "RedeemCode" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "EquipCosmetic" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "StartDailyTower" },
		className = "RemoteFunction",
	},
	{
		service = "ReplicatedStorage",
		path = { "Remotes", "RequestState" },
		className = "RemoteFunction",
	},
}

-- Representative CFrame position assertions (CyberCache lesson: Position in Rojo
-- is silently dropped; assert actual deserialized CFrame.Position coordinates).
local requiredPositions = {
	{ path = { "Hub", "HubFloor" }, expected = { 0, -2, 0 } },
	{ path = { "Hub", "SpawnLocation" }, expected = { 0, 0.5, 34 } },
	{ path = { "Hub", "ProjectileShopKiosk" }, expected = { -42, 5, -14 } },
	{ path = { "Hub", "LauncherShopKiosk" }, expected = { 42, 5, -14 } },
	{ path = { "Hub", "CondemnPlaza" }, expected = { 0, 1, -36 } },
	{ path = { "Hub", "LeaderboardWall" }, expected = { -42, 7, -46 } },
	{ path = { "Hub", "DailyTowerBoard" }, expected = { 42, 7, -46 } },
	{ path = { "Hub", "LauncherDisplays", "Pedestal_1" }, expected = { -45, 1, 10 } },
	{ path = { "Hub", "LauncherDisplays", "Pedestal_10" }, expected = { 45, 1, 10 } },
	{ path = { "Lanes", "Lane_1", "LauncherPad" }, expected = { -540, 0.5, -165 } },
	{ path = { "Lanes", "Lane_1", "Marker_100" }, expected = { -540, 0.15, -265 } },
	{ path = { "Lanes", "Lane_10", "LauncherPad" }, expected = { 540, 0.5, -165 } },
	{ path = { "Lanes", "Lane_10", "Marker_450" }, expected = { 540, 0.15, -615 } },
}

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

local function assertPosition(workspace, entry)
	local node = findPath(workspace, entry.path)
	local label = "Workspace/" .. table.concat(entry.path, "/")
	if node == nil then
		table.insert(failures, label .. " is missing from Workspace")
		return
	end
	local pos = node.CFrame.Position
	local exp = entry.expected
	local dx = math.abs(pos.X - exp[1])
	local dy = math.abs(pos.Y - exp[2])
	local dz = math.abs(pos.Z - exp[3])
	if dx > 0.05 or dy > 0.05 or dz > 0.05 then
		table.insert(
			failures,
			string.format(
				"%s CFrame.Position=(%.2f, %.2f, %.2f), expected (%.2f, %.2f, %.2f)",
				label,
				pos.X,
				pos.Y,
				pos.Z,
				exp[1],
				exp[2],
				exp[3]
			)
		)
	else
		print(string.format("OK POS %s (%.1f, %.1f, %.1f)", label, pos.X, pos.Y, pos.Z))
	end
end

local place = roblox.deserializePlace(fs.readFile(BUILD_PATH))

for _, entry in requiredInstances do
	assertInstance(place, entry)
end
for _, entry in requiredRemotes do
	assertInstance(place, entry)
end

local workspace = place:GetService("Workspace")
for _, entry in requiredPositions do
	assertPosition(workspace, entry)
end

-- Verify no Part in Workspace was silently dropped to exact origin (0, 0, 0)
local originParts = 0
for _, desc in workspace:GetDescendants() do
	if desc.ClassName == "Part" or desc.ClassName == "SpawnLocation" then
		local p = desc.CFrame.Position
		if math.abs(p.X) < 0.01 and math.abs(p.Y) < 0.01 and math.abs(p.Z) < 0.01 then
			originParts += 1
			table.insert(failures, "Part stacked at origin (0,0,0): " .. desc:GetFullName())
		end
	end
end
if originParts == 0 then
	print("OK ZERO parts stacked at origin (0,0,0)")
end

-- Verify collision-group interaction matrix and every structure part in ActiveField
local projGroup = BalanceConfig.COLLISION_GROUPS.PROJECTILE
local structGroup = BalanceConfig.COLLISION_GROUPS.STRUCTURE
if not BalanceConfig.groupsCollide(projGroup, structGroup) then
	table.insert(failures, "Collision matrix: Projectile does not collide with Structure")
end

local structurePartsChecked = 0
local lanesFolder = workspace:FindFirstChild("Lanes")
if lanesFolder ~= nil then
	for _, lane in lanesFolder:GetChildren() do
		local activeField = lane:FindFirstChild("ActiveField")
		if activeField ~= nil then
			for _, part in activeField:GetChildren() do
				if part.ClassName == "Part" then
					structurePartsChecked += 1
					local partGroup = part.CollisionGroup or "Default"
					if part.CanCollide ~= true then
						table.insert(
							failures,
							"Structure part has CanCollide=false: " .. part:GetFullName()
						)
					end
					if part.CanQuery == false then
						table.insert(
							failures,
							"Structure part has CanQuery=false: " .. part:GetFullName()
						)
					end
					if not BalanceConfig.groupsCollide(projGroup, partGroup) then
						table.insert(
							failures,
							string.format(
								"Structure part %s CollisionGroup=%s does not interact with %s",
								part:GetFullName(),
								partGroup,
								projGroup
							)
						)
					end
				end
			end
		end
	end
end
if structurePartsChecked == 0 then
	table.insert(failures, "No pre-shot structure parts found in Lanes/*/ActiveField to validate")
else
	print(
		string.format(
			"OK COLLISION %d structure part(s) have CanCollide=true, CanQuery=true, and interact with %s",
			structurePartsChecked,
			projGroup
		)
	)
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
		#requiredInstances + #requiredRemotes + #requiredPositions + 2
	)
)
