--!strict
--[[
	ClientBootstrap — wires FlightController, HudController, AudioController,
	and EffectsController to all server remotes (Fix Pass 1).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local balance = require(Shared:WaitForChild("balance"))
local LaneLayout = require(Shared:WaitForChild("LaneLayout"))
local Version = require(Shared:WaitForChild("Version"))

local AudioController = require(script.Parent.AudioController)
local EffectsController = require(script.Parent.EffectsController)
local FlightController = require(script.Parent.FlightController)
local HudController = require(script.Parent.HudController)
local UiTheme = require(script.Parent.ui.UiTheme)

local requestStateFn = Remotes:WaitForChild("RequestState") :: RemoteFunction
local settleRunEv = Remotes:WaitForChild("SettleRun") :: RemoteEvent
local serverEvent = Remotes:WaitForChild("ServerEvent") :: RemoteEvent

local activeRunId: number? = nil
local activeCourseIndex = 1
local activeRunIsCotD = false
local activeRunIsRace = false

AudioController.init()
FlightController.init()
HudController.init()
HudController.setAudioHooks(AudioController.toggleMusicMute, AudioController.playOdometerTick)
HudController.setGraphicsHook(EffectsController.setLowGraphicsMode)
HudController.setPurchaseHook(function(_itemName: string)
	AudioController.playPurchaseChime()
end)
UiTheme.setPurchaseFinishedHook(function(itemId: string, _purchased: boolean)
	local item = balance.MONETIZATION[itemId]
	HudController.showPurchaseCelebration(if item ~= nil then item.name else itemId)
end)
-- (UiTheme connects PromptGamePassPurchaseFinished and routes it to the hook above.)
HudController.setAbortRunHook(function()
	if activeRunId ~= nil then
		local abortId = activeRunId
		activeRunId = nil
		activeRunIsRace = false
		AudioController.setInFlight(false)
		FlightController.onReturnToHub()
		settleRunEv:FireServer({ runId = abortId, abort = true })
	end
end)
EffectsController.init(function(gateLabel: string?)
	AudioController.playGateShatter()
	if type(gateLabel) == "string" and gateLabel ~= "" then
		HudController.showGateToast(gateLabel)
	end
end)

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

-- Fix Pass 4 rows 4/7: one shared terminal path for FlightTick-ended and
-- the dedicated RunEnded event (Hull death via ReportImpact). The
-- activeRunId guard makes duplicate deliveries harmless.
local function handleRunEnded(payload: any)
	if type(payload) ~= "table" or payload.ended ~= true or activeRunId == nil then
		return
	end
	local finishedId = activeRunId
	local awaitingContinue = payload.awaitingContinue == true
	local wasCotD = if type(payload.isCotD) == "boolean"
		then payload.isCotD == true
		else activeRunIsCotD
	local wasRace = activeRunIsRace or payload.isRace == true
	activeRunId = nil
	activeRunIsRace = false
	AudioController.setInFlight(false)
	FlightController.onRunCrashBeat()
	local curDist = if type(payload.distance) == "number" then payload.distance else 0
	local curChain = if type(payload.chainMultiplier) == "number"
		then payload.chainMultiplier
		else 1
	local endReason = if type(payload.endReason) == "string" then payload.endReason else ""
	task.delay(0.5, function()
		if awaitingContinue and not wasCotD and not wasRace then
			HudController.showEmergencyRefuel(false, function()
				settleRunEv:FireServer({ runId = finishedId })
			end, curDist, curChain, endReason)
		else
			settleRunEv:FireServer({ runId = finishedId })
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
		activeCourseIndex = courseIdx
		activeRunIsCotD = payload.isCotD == true
		activeRunIsRace = payload.isRace == true
		FlightController.onRunStarted(
			runId,
			courseIdx,
			if type(payload.trackLevels) == "table" then payload.trackLevels else nil,
			if type(payload.equippedSkin) == "string" then payload.equippedSkin else "",
			if type(payload.condemnLevel) == "number" then payload.condemnLevel else 0
		)
		EffectsController.onRunStarted(courseIdx)
		if type(payload.ghostWaypoints) == "table" and #payload.ghostWaypoints >= 2 then
			EffectsController.startGoldenGhost(courseIdx, payload.ghostWaypoints)
		else
			EffectsController.clearGhost()
		end
		AudioController.setInFlight(true)
		HudController.setInFlight(
			true,
			payload.isFirstRun == true,
			payload.isCotD == true,
			payload.isLoaner == true
		)
	elseif kind == "FlightTick" then
		FlightController.onFlightTick(payload)
		HudController.onFlightTick(payload)
		HudController.updateRivalPin(
			if type(payload.nextRivalName) == "string" then payload.nextRivalName else nil,
			if type(payload.nextRivalAhead) == "number" then payload.nextRivalAhead else nil
		)
		if type(payload.raceStandings) == "table" then
			HudController.updateRaceStandings(payload.raceStandings)
		end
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
			local rPos = FlightController.getRocketWorldPosition()
			EffectsController.setRocketPosition(rPos, 14)
			EffectsController.checkDistanceGates(payload.distance)
			EffectsController.checkDistanceMilestoneCelebration(payload.distance, rPos)
		end
		if payload.ended == true then
			handleRunEnded(payload)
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
		HudController.triggerPickupFlash(pKind, applied)
		if type(payload.pos) == "table" then
			local w = LaneLayout.toWorld(activeCourseIndex, payload.pos)
			EffectsController.spawnRefillBurst(
				Vector3.new(w[1], w[2], w[3]),
				FlightController.getRocketWorldPosition(),
				pKind
			)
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
	elseif kind == "RunEnded" then
		handleRunEnded(payload)
	elseif kind == "PurchaseCompleted" then
		local itemName = if type(payload.itemName) == "string"
			then payload.itemName
			else tostring(payload.itemId or "Item")
		HudController.showPurchaseCelebration(itemName)
	elseif kind == "RunSettled" then
		EffectsController.setRocketPosition(nil)
		EffectsController.clearGhost()
		HudController.onRunSettled(payload)
	elseif kind == "SpectateChanged" then
		HudController.onSpectateChanged(payload)
	elseif kind == "SpectateTick" then
		FlightController.onSpectateTick(payload)
		HudController.onSpectateTick(payload)
	elseif kind == "OpenHubDrawer" and type(payload.drawer) == "string" then
		HudController.openHubDrawer(payload.drawer)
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
