--!strict
--[[
	ClientBootstrap — wires FlightController & wireframe HudController to v2.1 remotes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Version = require(Shared:WaitForChild("Version"))

local FlightController = require(script.Parent.FlightController)
local HudController = require(script.Parent.HudController)

local requestStateFn = Remotes:WaitForChild("RequestState") :: RemoteFunction
local settleRunEv = Remotes:WaitForChild("SettleRun") :: RemoteEvent
local serverEvent = Remotes:WaitForChild("ServerEvent") :: RemoteEvent

local activeRunId: number? = nil

FlightController.init()
HudController.init()

serverEvent.OnClientEvent:Connect(function(kind: string, payload: any)
	if type(payload) ~= "table" then
		return
	end
	if kind == "RunStarted" then
		activeRunId = payload.runId :: number?
		FlightController.onRunStarted(
			(payload.runId :: number?) or 1,
			(payload.courseIndex :: number?) or 1
		)
		HudController.setInFlight(true)
	elseif kind == "FlightTick" then
		FlightController.onFlightTick(payload)
		HudController.onFlightTick(payload)
		if payload.ended == true and activeRunId ~= nil then
			local finishedId = activeRunId
			activeRunId = nil
			FlightController.onRunEnded()
			settleRunEv:FireServer({ runId = finishedId })
		end
	elseif kind == "ImpactResolved" then
		if type(payload.outcome) == "table" then
			FlightController.onImpactFeedback(
				(payload.outcome.materialId :: string?) or "wood",
				payload.outcome.destroyedCore == true
			)
		end
	elseif kind == "RunSettled" then
		HudController.onRunSettled(payload)
	elseif kind == "ServerCallout" and type(payload.message) == "string" then
		HudController.showServerCallout(payload.message)
	end
end)

task.spawn(function()
	for _ = 1, 20 do
		local ok, res = pcall(function()
			return requestStateFn:InvokeServer()
		end)
		if ok and type(res) == "table" and res.ok then
			break
		end
		task.wait(0.25)
	end
end)

print(string.format("[demolition-day] client bootstrap ok (v%s)", Version.string()))
