--!strict
--[[
	ClientBootstrap — wires FlightController, HudController, AudioController,
	and EffectsController to all server remotes (Fix Pass 1).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Version = require(Shared:WaitForChild("Version"))

local AudioController = require(script.Parent.AudioController)
local EffectsController = require(script.Parent.EffectsController)
local FlightController = require(script.Parent.FlightController)
local HudController = require(script.Parent.HudController)

local requestStateFn = Remotes:WaitForChild("RequestState") :: RemoteFunction
local settleRunEv = Remotes:WaitForChild("SettleRun") :: RemoteEvent
local serverEvent = Remotes:WaitForChild("ServerEvent") :: RemoteEvent

local activeRunId: number? = nil
local activeRunIsCotD = false

AudioController.init()
FlightController.init()
HudController.init()
HudController.setAudioHooks(AudioController.toggleMusicMute, AudioController.playOdometerTick)
EffectsController.init(AudioController.playGateShatter)

local function pullStateSnapshot()
	task.spawn(function()
		local ok, res = pcall(function()
			return requestStateFn:InvokeServer()
		end)
		if ok and type(res) == "table" and res.ok and type(res.state) == "table" then
			HudController.onStateSync(res.state)
		end
	end)
end

serverEvent.OnClientEvent:Connect(function(kind: string, payload: any)
	if type(payload) ~= "table" then
		return
	end
	if kind == "StateSync" then
		HudController.onStateSync(payload)
	elseif kind == "HubUpdated" then
		pullStateSnapshot()
	elseif kind == "RunStarted" then
		local runId = (payload.runId :: number?) or 1
		local courseIdx = (payload.courseIndex :: number?) or 1
		activeRunId = runId
		activeRunIsCotD = payload.isCotD == true
		FlightController.onRunStarted(
			runId,
			courseIdx,
			if type(payload.trackLevels) == "table" then payload.trackLevels else nil,
			if type(payload.equippedSkin) == "string" then payload.equippedSkin else "",
			if type(payload.condemnLevel) == "number" then payload.condemnLevel else 0
		)
		EffectsController.onRunStarted(courseIdx)
		AudioController.setInFlight(true)
		HudController.setInFlight(true)
	elseif kind == "FlightTick" then
		FlightController.onFlightTick(payload)
		HudController.onFlightTick(payload)
		AudioController.updateFlight(
			if type(payload.speed) == "number" then payload.speed else 56,
			false,
			payload.sputterActive == true,
			if type(payload.chainMultiplier) == "number" then payload.chainMultiplier else 1
		)
		if type(payload.themeId) == "string" then
			EffectsController.setThemeLighting(payload.themeId)
		end
		if type(payload.distance) == "number" then
			EffectsController.checkDistanceGates(payload.distance)
		end
		if payload.ended == true and activeRunId ~= nil then
			local finishedId = activeRunId
			local awaitingContinue = payload.awaitingContinue == true
			local wasCotD = activeRunIsCotD
			activeRunId = nil
			AudioController.setInFlight(false)
			FlightController.onRunCrashBeat()
			-- 0.5-second dramatic crash/engine-out beat before Run Complete / Refuel prompt (#35)
			task.delay(0.5, function()
				if awaitingContinue and not wasCotD then
					HudController.showEmergencyRefuel(false, function()
						settleRunEv:FireServer({ runId = finishedId })
					end)
				else
					settleRunEv:FireServer({ runId = finishedId })
				end
			end)
		end
	elseif kind == "ImpactResolved" then
		if type(payload.outcome) == "table" then
			local out = payload.outcome
			local matId = (out.materialId :: string?) or "wood"
			local isCore = out.destroyedCore == true
			local isExplosive = out.detonatedExplosive == true
			local isRicochet = payload.isRicochet == true
			local chainMult = if type(payload.chainMultiplier) == "number"
				then payload.chainMultiplier
				else 1
			local rubbleGain = if type(payload.rubbleGain) == "number"
				then payload.rubbleGain
				else 0

			FlightController.onImpactFeedback(
				matId,
				isCore,
				isExplosive,
				if type(payload.normal) == "table" then payload.normal else nil
			)
			AudioController.playImpact(matId, chainMult, isExplosive, isCore)
			if type(out.hullCost) == "number" and out.hullCost > 0.5 then
				HudController.triggerDamageFlash()
			end
			if type(payload.hitPos) == "table" then
				EffectsController.spawnImpactVfx(
					payload.hitPos,
					matId,
					isExplosive,
					isCore,
					isRicochet,
					rubbleGain,
					chainMult
				)
			end
		end
	elseif kind == "PickupCollected" then
		local pKind = tostring(payload.kind or "score")
		local applied = if type(payload.applied) == "number" then payload.applied else 0
		AudioController.playPickup(pKind)
		HudController.triggerPickupFlash(pKind)
		if type(payload.pos) == "table" then
			EffectsController.spawnPickupPopup(payload.pos, pKind, applied)
		end
	elseif kind == "WallBounce" then
		if type(payload.pos) == "table" then
			EffectsController.spawnWallSpark(payload.pos)
		end
		FlightController.onImpactFeedback("steel", false, false, payload.normal)
	elseif kind == "UpdraftBoost" then
		if type(payload.pos) == "table" then
			EffectsController.spawnUpdraftWhoosh(payload.pos)
		end
	elseif kind == "ChainDropped" then
		HudController.triggerChainDrop()
	elseif kind == "ContractToast" then
		if type(payload.label) == "string" then
			HudController.showContractToast(
				payload.label,
				if type(payload.reward) == "number" then payload.reward else 0
			)
		end
	elseif kind == "RunSettled" then
		HudController.onRunSettled(payload)
	elseif kind == "SpectateChanged" then
		HudController.onSpectateChanged(payload)
	elseif kind == "SpectateTick" then
		FlightController.onSpectateTick(payload)
		HudController.onSpectateTick(payload)
	elseif kind == "ServerCallout" and type(payload.message) == "string" then
		HudController.showServerCallout(payload.message)
	elseif kind == "ActionRejected" and type(payload.reason) == "string" then
		HudController.showServerCallout(
			string.format("Action rejected (%s)", tostring(payload.reason))
		)
	end
end)

-- Initial state sync + periodic hub live-flyers refresh while not flying
task.spawn(function()
	for _ = 1, 20 do
		local ok, res = pcall(function()
			return requestStateFn:InvokeServer()
		end)
		if ok and type(res) == "table" and res.ok and type(res.state) == "table" then
			HudController.onStateSync(res.state)
			break
		end
		task.wait(0.25)
	end
	while true do
		task.wait(3.0)
		if activeRunId == nil then
			pullStateSnapshot()
		end
	end
end)

print(string.format("[demolition-day] client bootstrap ok (v%s)", Version.string()))
