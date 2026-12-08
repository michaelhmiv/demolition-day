--!strict
--[[
	ClientBootstrap — wires AimController & HudController to server remotes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Version = require(Shared:WaitForChild("Version"))

local AimController = require(script.Parent.AimController)
local HudController = require(script.Parent.HudController)

local requestStateFn = Remotes:WaitForChild("RequestState") :: RemoteFunction
local serverEvent = Remotes:WaitForChild("ServerEvent") :: RemoteEvent

local lastLaneIndex = 1

local function applyStateSnapshot(snap: { [string]: any })
	local profile = snap.profile :: { [string]: any }
	lastLaneIndex = (snap.laneIndex :: number?) or 1
	AimController.syncState(
		lastLaneIndex,
		(snap.shotNonce :: number?) or 1,
		(profile.ProjectileTier :: number?) or 1,
		(profile.LauncherTier :: number?) or 1,
		(profile.EquippedSkin :: string?) or ""
	)
	HudController.updateProfile(profile)
end

local function refreshState()
	local ok, res = pcall(function()
		return requestStateFn:InvokeServer()
	end)
	if ok and type(res) == "table" and res.ok and type(res.state) == "table" then
		applyStateSnapshot(res.state)
	end
end

AimController.init(function(active: boolean)
	HudController.setShotActive(active)
end)

HudController.init(function(inLane: boolean)
	AimController.setLaneMode(inLane)
end, refreshState)

serverEvent.OnClientEvent:Connect(function(kind: string, payload: any)
	if type(payload) ~= "table" then
		return
	end
	if kind == "StateSync" then
		applyStateSnapshot(payload)
	elseif kind == "FieldReady" then
		refreshState()
	elseif kind == "ShotApproved" then
		AimController.onShotApproved(payload)
	elseif kind == "ImpactResolved" then
		HudController.onImpactResolved(payload)
		AimController.onImpactResolved(payload)
		local gained = (payload.popupRubble :: number?) or 0
		if gained > 0 and type(payload.partId) == "string" then
			local lanes = Workspace:FindFirstChild("Lanes")
			local lane = if lanes ~= nil
				then lanes:FindFirstChild("Lane_" .. tostring(lastLaneIndex))
				else nil
			local field = if lane ~= nil then lane:FindFirstChild("ActiveField") else nil
			local part = if field ~= nil then field:FindFirstChild(payload.partId) else nil
			if part ~= nil and part:IsA("BasePart") then
				AimController.spawnRubblePopup(part.Position, gained)
			end
		end
	elseif kind == "ShotEnded" then
		HudController.onShotEnded(payload)
		refreshState()
	end
end)

task.spawn(function()
	for _ = 1, 20 do
		local ok, res = pcall(function()
			return requestStateFn:InvokeServer()
		end)
		if ok and type(res) == "table" and res.ok and type(res.state) == "table" then
			applyStateSnapshot(res.state)
			break
		end
		task.wait(0.25)
	end
end)

print(string.format("[demolition-day] client bootstrap ok (v%s)", Version.string()))
