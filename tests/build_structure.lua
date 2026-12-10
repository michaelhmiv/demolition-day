--!nonstrict
--[[
	Build structure assertions over built build.rbxl (Lune deserializePlace).
	Verifies v2.1 Hub, 10 Courses, ShowcaseField collision groups, zero parts
	at origin (0,0,0), all 12 v2.1 Remotes, and SelfTest contract path.
]]

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local balance = require("../src/shared/balance")

local raw = fs.readFile("build.rbxl")
local game = roblox.deserializePlace(raw)

local assertions = 0
local function check(cond: boolean, msg: string)
	assertions += 1
	if not cond then
		error("BUILD STRUCTURE FAIL: " .. msg)
	end
end

local rs = game:GetService("ReplicatedStorage")
local shared = rs:FindFirstChild("Shared")
check(shared ~= nil, "ReplicatedStorage.Shared missing")
check(shared:FindFirstChild("SelfTest") ~= nil, "SelfTest module missing")
check(shared:FindFirstChild("balance") ~= nil, "balance.luau module missing")
check(shared:FindFirstChild("HitDetection") ~= nil, "HitDetection module missing")
check(shared:FindFirstChild("CanyonGenerator") ~= nil, "CanyonGenerator module missing")
check(shared:FindFirstChild("RunCore") ~= nil, "RunCore module missing")
check(shared:FindFirstChild("RaceCore") ~= nil, "RaceCore module missing")

local remotes = rs:FindFirstChild("Remotes")
check(remotes ~= nil, "ReplicatedStorage.Remotes missing")
local requiredRemotes = {
	"RequestState",
	"StartRun",
	"FlightIntent",
	"ReportImpact",
	"CollectPickup",
	"SettleRun",
	"UpgradeLine",
	"SelectLoadout",
	"Condemn",
	"RedeemCode",
	"SpectateTarget",
	"ServerEvent",
}
for _, name in requiredRemotes do
	check(remotes:FindFirstChild(name) ~= nil, "Missing remote: " .. name)
end
-- FP5 items 254/255: flight intent and visual telemetry are unreliable.
check(remotes:FindFirstChild("VisualTelemetry") ~= nil, "Missing remote: VisualTelemetry")
local flightIntent = remotes:FindFirstChild("FlightIntent")
check(
	flightIntent.ClassName == "UnreliableRemoteEvent",
	"FlightIntent must be UnreliableRemoteEvent (got " .. flightIntent.ClassName .. ")"
)
local visualTelemetry = remotes:FindFirstChild("VisualTelemetry")
check(
	visualTelemetry.ClassName == "UnreliableRemoteEvent",
	"VisualTelemetry must be UnreliableRemoteEvent (got " .. visualTelemetry.ClassName .. ")"
)

local ws = game:GetService("Workspace")
local hub = ws:FindFirstChild("Hub")
check(hub ~= nil, "Workspace.Hub missing")
check(hub:FindFirstChild("SpawnLocation") ~= nil, "Hub.SpawnLocation missing")
check(hub:FindFirstChild("CosmeticPedestals") ~= nil, "Hub.CosmeticPedestals missing")
check(hub:FindFirstChild("RocketPads") ~= nil, "Hub.RocketPads missing")
check(
	#hub:FindFirstChild("CosmeticPedestals"):GetChildren() == 4,
	"Expected 4 rotating cosmetic pedestals"
)
check(#hub:FindFirstChild("RocketPads"):GetChildren() == 10, "Expected 10 rocket pads")

local courses = ws:FindFirstChild("Courses")
check(courses ~= nil, "Workspace.Courses missing")
for i = 1, 10 do
	local c = courses:FindFirstChild("Course_" .. tostring(i))
	check(c ~= nil, "Missing Course_" .. tostring(i))
	check(c:FindFirstChild("LaunchPad") ~= nil, "Missing LaunchPad in Course_" .. tostring(i))
end

-- Check ShowcaseField collision groups and zero-origin-parts sweep
local showcase = courses:FindFirstChild("Course_1"):FindFirstChild("ShowcaseField")
check(showcase ~= nil, "Course_1.ShowcaseField missing")
for _, child in showcase:GetChildren() do
	if child:IsA("BasePart") and child.CanCollide then
		check(child.CanQuery == true, child.Name .. " must have CanQuery=true")
		check(
			child.CollisionGroup == balance.COLLISION_GROUPS.STRUCTURE,
			child.Name .. " must use CollisionGroup=Structure"
		)
	end
end

local originParts = 0
for _, desc in ws:GetDescendants() do
	if desc:IsA("BasePart") then
		local p = desc.CFrame.Position
		if p.X == 0 and p.Y == 0 and p.Z == 0 then
			originParts += 1
		end
	end
end
check(originParts == 0, "Found BaseParts at (0,0,0): " .. tostring(originParts))

local sp = game:GetService("StarterPlayer")
local sps = sp:FindFirstChild("StarterPlayerScripts")
local client = if sps ~= nil then sps:FindFirstChild("Client") else nil
check(client ~= nil, "StarterPlayerScripts.Client missing")
local requiredClientMods = {
	"FlightController",
	"HudController",
	"RocketVisuals",
	"AudioController",
	"EffectsController",
}
for _, modName in requiredClientMods do
	check(client:FindFirstChild(modName) ~= nil, "Missing client module: " .. modName)
end
local ui = if client ~= nil then client:FindFirstChild("ui") else nil
check(ui ~= nil, "StarterPlayerScripts.Client.ui missing")
local requiredUi = {
	"UiTheme",
	"RunHudSurface",
	"RunEndSurface",
	"ShopSurface",
	"HubSurface",
}
for _, name in requiredUi do
	check(ui:FindFirstChild(name) ~= nil, "Missing client UI module: " .. name)
end

print(string.format("build_structure PASS (%d assertions)", assertions))
