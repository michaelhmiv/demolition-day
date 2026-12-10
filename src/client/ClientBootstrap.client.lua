--!strict
--[[
	ClientBootstrap — wires FlightController, HudController, AudioController,
	and EffectsController to all server remotes (Fix Pass 1).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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
local MobilePerf = require(Shared:WaitForChild("MobilePerf"))
local AudioDesign = require(Shared:WaitForChild("AudioDesign"))

local ContentProvider = game:GetService("ContentProvider")
local requestStateFn = Remotes:WaitForChild("RequestState") :: RemoteFunction
local settleRunEv = Remotes:WaitForChild("SettleRun") :: RemoteEvent
local serverEvent = Remotes:WaitForChild("ServerEvent") :: RemoteEvent

local lastChainMult = 1
local activeRunId: number? = nil
local activeCourseIndex = 1
local activeRunIsCotD = false
local activeRunIsRace = false
local raceSpectateRunId: number? = nil
local lastRaceDistance = 0
-- FP5 item 130: Blitz heartbeat sting throttle (once per second + stamp).
local lastBlitzHeartbeatWhole = -1
-- FP5 Section 12: previous-tick trackers for crossing/transition cues.
local prevHullRatio = 1
local prevAirBrakeActive = false
local prevOverheatedRemaining = 0
local prevCapacitorRatio = 1
local prevInUpdraft = false

AudioController.init()
FlightController.init()
HudController.init()
HudController.setAudioHooks(AudioController.toggleMusicMute, AudioController.playRubbleCascadeTick)
-- FP4 row 169: Garage bolt-on purchases ring the power-up purchase chime.
HudController.setBoltOnHook(AudioController.playBoltOn)
-- Row 116: SFX toggle is separate from MUSIC; row 112: press-bounce click SFX.
HudController.setSfxHook(AudioController.toggleSfxMute)
UiTheme.setButtonClickHook(AudioController.playUiClick)
-- FP5 item 267: preload every shipped impact SFX (and any future UI
-- icon/star ids) during the initial load so the first glass shatter
-- never stutters on asset fetch. UI glyphs are drawn frames, so the
-- sound set is the whole shipped asset list today.
task.spawn(function()
	local ids: { string } = {}
	local soundIds: { [string]: string } = AudioController.SOUND_IDS
	for _, id in soundIds do
		table.insert(ids, id)
	end
	for _, id in MobilePerf.PRELOAD_UI_ASSET_IDS do
		table.insert(ids, id)
	end
	local unique = MobilePerf.dedupeAssetIds(ids)
	-- Item 300: every shipped SoundId is a Roblox built-in or it never preloads.
	local soundAudit = AudioController.auditSoundIds()
	if not soundAudit.ok then
		warn(
			string.format(
				"[demolition-day] non-builtin SoundIds: %s",
				table.concat(soundAudit.violations, ", ")
			)
		)
	end
	pcall(function()
		ContentProvider:PreloadAsync(unique)
	end)
end)
HudController.setGraphicsHook(function(low: boolean) -- row 305: LOW DEBRIS everywhere
	EffectsController.setLowGraphicsMode(low)
	FlightController.setLowDebrisMode(low)
end)
HudController.setPurchaseHook(function(_itemName: string)
	AudioController.playPurchaseChime()
end)
UiTheme.setPurchaseFinishedHook(function(itemId: string, _purchased: boolean)
	local item = balance.MONETIZATION[itemId]
	HudController.showPurchaseCelebration(if item ~= nil then item.name else itemId)
end)
-- (UiTheme connects PromptGamePassPurchaseFinished and routes it to the hook above.)
HudController.setRaceLeaveHook(function()
	if raceSpectateRunId ~= nil then
		local leaveId = raceSpectateRunId
		raceSpectateRunId = nil
		settleRunEv:FireServer({ runId = leaveId, forceSettle = true })
	end
end)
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
	AudioController.playGateStinger(gateLabel)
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
	-- FP5 item 177: equipped Wreck Style plays when the rocket crashes.
	if type(payload.pos) == "table" then
		EffectsController.spawnWreckStyle(payload.pos :: { number })
	end
	FlightController.onRunCrashBeat(
		if type(payload.endReason) == "string" then payload.endReason else ""
	)
	AudioController.playCrashBoom()
	if wasRace then
		raceSpectateRunId = finishedId
		-- Item 130: sprint finish-arch fireworks at your own finish line.
		if payload.endReason == "finish" and payload.raceKind == "sprint" then
			if type(payload.pos) == "table" then
				EffectsController.spawnFinishFireworks(payload.pos)
			end
			AudioController.playFinishFireworks()
		end
	end
	local curDist = if type(payload.distance) == "number" then payload.distance else 0
	local curChain = if type(payload.chainMultiplier) == "number"
		then payload.chainMultiplier
		else 1
	local endReason = if type(payload.endReason) == "string" then payload.endReason else ""
	-- FP4 row 230: the 0.6s crash/spin-out beat plays before any
	-- Run Complete / Emergency Refuel surface takes over the screen.
	task.delay(0.6, function()
		if awaitingContinue and not wasCotD and not wasRace then
			HudController.showEmergencyRefuel(false, function()
				settleRunEv:FireServer({ runId = finishedId })
			end, curDist, curChain, endReason)
		else
			settleRunEv:FireServer({ runId = finishedId })
		end
	end)
end

-- FP5 items 255/268: shared visual handlers for the reliable and
-- unreliable telemetry paths (batched race breaks ride the latter).
local function handleRaceClaimBreak(payload: any)
	if type(payload) ~= "table" then
		return
	end
	EffectsController.spawnRivalClaim(payload)
	-- Items 128/129: First-Blood + Team Assist callouts.
	if payload.firstBlood == true then
		AudioController.playRaceBonus()
		HudController.showServerCallout("FIRST BLOOD! +150 - first Landmark Core!")
	end
	if payload.teamCombo == true then
		AudioController.playRaceBonus()
		HudController.showServerCallout(
			string.format(
				"TEAM ASSIST! +%s - core cracked and smashed by teammates!",
				tostring(payload.teamComboBonus or 0)
			)
		)
	end
end

local function handleRaceSpectate(payload: any)
	-- The leader is drawn by the spectate chase rig below; exclude their
	-- rival rig so the same rocket is never rendered twice (row 74).
	local spectateRivals: { any } = {}
	if type(payload.raceRivals) == "table" then
		for _, rivalEntry in payload.raceRivals do
			if type(rivalEntry) ~= "table" or rivalEntry.name ~= payload.leaderName then
				table.insert(spectateRivals, rivalEntry)
			end
		end
	end
	FlightController.updateRivalRockets(spectateRivals, lastRaceDistance)
	if type(payload.leaderPos) == "table" then
		FlightController.onSpectateTick({
			pos = payload.leaderPos,
			courseIndex = activeCourseIndex,
			speed = payload.leaderSpeed,
		})
	end
	-- Item 146: crashed 2v2 racers spectate their teammate's camera.
	local spectateLabel = tostring(payload.leaderName or "Leader")
	if payload.isTeammateSpectate == true then
		spectateLabel = "TEAMMATE " .. spectateLabel
	end
	HudController.showRaceSpectate(spectateLabel)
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
		lastBlitzHeartbeatWhole = -1
		prevHullRatio = 1
		prevAirBrakeActive = false
		prevOverheatedRemaining = 0
		prevCapacitorRatio = 1
		prevInUpdraft = false
		FlightController.onRunStarted(
			runId,
			courseIdx,
			if type(payload.trackLevels) == "table" then payload.trackLevels else nil,
			if type(payload.equippedSkin) == "string" then payload.equippedSkin else "",
			if type(payload.condemnLevel) == "number" then payload.condemnLevel else 0,
			if type(payload.equippedTrail) == "string" then payload.equippedTrail else "",
			if type(payload.equippedDecal) == "string" then payload.equippedDecal else ""
		)
		-- FP4 rows 197/198: equipped Shatter FX tints comic bursts and the
		-- equipped horn pack blasts at ignition (trial equips ride along).
		EffectsController.setEquippedShatterFX(
			if type(payload.equippedShatterFX) == "string" then payload.equippedShatterFX else ""
		)
		-- FP5 items 177/193: equipped Wreck Style + Audio Pack stingers.
		EffectsController.setEquippedWreckStyle(
			if type(payload.equippedWreckStyle) == "string" then payload.equippedWreckStyle else ""
		)
		AudioController.setEquippedAudioFX(
			if type(payload.equippedAudioFX) == "string" then payload.equippedAudioFX else ""
		)
		if type(payload.equippedAudioFX) == "string" and payload.equippedAudioFX ~= "" then
			AudioController.playCosmeticPreview(payload.equippedAudioFX)
		end
		AudioController.playLaunchIgnition()
		AudioController.playHubPadLaunch(FlightController.getRocketWorldPosition())
		lastChainMult = 1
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
			payload.isLoaner == true,
			payload.isRace == true
		)
	elseif kind == "FlightTick" then
		FlightController.onFlightTick(payload)
		HudController.onFlightTick(payload)
		HudController.updateRivalPin(
			if type(payload.nextRivalName) == "string" then payload.nextRivalName else nil,
			if type(payload.nextRivalAhead) == "number" then payload.nextRivalAhead else nil
		)
		HudController.updateRaceStandings(payload.raceStandings, payload)
		-- Item 130: 15 SECONDS LEFT! heartbeat for 90s Score Blitz races.
		if
			payload.raceHeartbeatActive == true
			and type(payload.raceBlitzSecondsLeft) == "number"
		then
			local wholeLeft = math.max(0, math.ceil(payload.raceBlitzSecondsLeft))
			if wholeLeft ~= lastBlitzHeartbeatWhole then
				lastBlitzHeartbeatWhole = wholeLeft
				AudioController.playBlitzHeartbeat()
				if wholeLeft == 15 then
					HudController.triggerStatusStamp("15 SECONDS LEFT!")
				end
			end
		end
		if type(payload.raceRivals) == "table" then
			FlightController.updateRivalRockets(
				payload.raceRivals,
				if type(payload.distance) == "number" then payload.distance else lastRaceDistance
			)
		end
		if type(payload.distance) == "number" then
			lastRaceDistance = payload.distance
		end
		if type(payload.raceOrbClaims) == "table" then
			for _, orbClaim in payload.raceOrbClaims do
				if type(orbClaim) == "table" then
					local orbKind = tostring(orbClaim.kind or "fuel")
					local orbApplied = if type(orbClaim.applied) == "number"
						then orbClaim.applied
						else 0
					AudioController.playPickup(orbKind)
					HudController.triggerPickupFlash(orbKind, orbApplied)
				end
			end
		end
		-- FP5 item 193: Chain Level-Up stinger when the multiplier climbs.
		local tickChain = if type(payload.chainMultiplier) == "number"
			then math.floor(payload.chainMultiplier :: number)
			else 1
		if tickChain > lastChainMult and tickChain >= 2 then
			AudioController.playChainLevelUp(tickChain)
		end
		lastChainMult = tickChain
		-- FP5 Section 12 tick cues: low-hull alarm (288), air-brake hiss /
		-- steam vent / capacitor-ready (283/284), updraft loop (296).
		if type(payload.integrity) == "number" and type(payload.maxIntegrity) == "number" then
			local hullRatio =
				math.clamp(payload.integrity / math.max(1, payload.maxIntegrity), 0, 1)
			if AudioDesign.lowHullCrossed(prevHullRatio, hullRatio) then
				AudioController.playLowHullAlarm()
			end
			prevHullRatio = hullRatio
		end
		local brakeNow = payload.airBrakeActive == true
		if brakeNow and not prevAirBrakeActive then
			AudioController.playAirBrakeHiss()
		end
		prevAirBrakeActive = brakeNow
		local overheatedNow = if type(payload.airBrakeOverheatedRemaining) == "number"
			then payload.airBrakeOverheatedRemaining
			else 0
		if overheatedNow > 0 and 0 >= prevOverheatedRemaining then
			AudioController.playSteamVentBeep()
		end
		prevOverheatedRemaining = overheatedNow
		if type(payload.airBrakeChargeRatio) == "number" then
			if
				AudioDesign.capacitorReadyCrossed(prevCapacitorRatio, payload.airBrakeChargeRatio)
			then
				AudioController.playCapacitorReady()
			end
			prevCapacitorRatio = payload.airBrakeChargeRatio
		end
		local updraftNow = payload.inUpdraft == true
		if updraftNow ~= prevInUpdraft then
			AudioController.setUpdraftLoop(updraftNow)
			prevInUpdraft = updraftNow
		end
		AudioController.updateFlight(
			if type(payload.speed) == "number" then payload.speed else 56,
			payload.airBrakeActive == true,
			payload.sputterActive == true,
			if type(payload.chainMultiplier) == "number" then payload.chainMultiplier else 1,
			FlightController.getEffectiveThrottle(),
			if type(payload.distance) == "number" then payload.distance else 0,
			if type(payload.raceBlitzSecondsLeft) == "number"
				then payload.raceBlitzSecondsLeft
				else nil
		)
		if type(payload.themeId) == "string" then
			-- FP4 rows 252/254: theme + distance drive the lighting tween
			-- (deep-band sunset arrives from distance alone).
			EffectsController.setThemeLighting(
				payload.themeId,
				if type(payload.distance) == "number" then payload.distance else 0
			)
		end
		if type(payload.distance) == "number" then
			local rPos = FlightController.getRocketWorldPosition()
			EffectsController.setRocketPosition(rPos, 14)
			EffectsController.checkDistanceGates(payload.distance)
			local milestoneText =
				EffectsController.checkDistanceMilestoneCelebration(payload.distance, rPos)
			if milestoneText ~= nil then
				-- Row 99: milestone banner (theme lane) outranks SONIC BOOST!.
				HudController.showMilestoneToast(milestoneText)
			end
		end
		if payload.ended == true then
			handleRunEnded(payload)
		end
	elseif kind == "CosmeticGiftWrap" then
		-- FP5 item 197: falling gift crate in front of the camera; tap it to open.
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			local giftName = if type(payload.itemName) == "string"
				then payload.itemName :: string
				else "Cosmetic"
			local ahead = cam.CFrame.Position + cam.CFrame.LookVector * 16
			EffectsController.spawnGiftWrapCrate(
				Vector3.new(ahead.X, math.max(10, ahead.Y + 18), ahead.Z),
				giftName
			)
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

			-- FP4 row 236: outcome carries usedAblative/Shockwave/Ignition/CoreLock.
			FlightController.onImpactFeedback(
				matId,
				isCore,
				isExplosive,
				if type(payload.normal) == "table" then payload.normal else nil,
				out
			)
			AudioController.playImpact(
				matId,
				chainMult,
				isExplosive,
				isCore,
				if type(out.impulse) == "number" then out.impulse else nil
			)
			if isRicochet and (matId == "stone" or matId == "steel") then
				AudioController.playRicochetClang()
			end
			if type(out.hullCost) == "number" and out.hullCost > 0.5 then
				HudController.triggerDamageFlash()
			end
			-- FP5 items 4/5/8/10/14: reticle hitmarker (gold core/weak,
			-- cyan ricochet), ablative shield pop, GRAZE! stamp on scrapes.
			HudController.triggerHitmarker(
				out.isCorePart == true,
				out.isWeakPoint == true,
				isRicochet,
				isCore,
				if type(payload.normal) == "table" then payload.normal else nil
			)
			if out.usedAblative == true then
				HudController.triggerShieldPop()
			end
			if payload.isRooftopScrape == true then
				HudController.triggerStatusStamp("GRAZE!")
			end
			-- FP5 items 34/36/42: multi-bank, roof-skip and core-pierce stamps.
			if payload.isRoofSkip == true then
				HudController.triggerStatusStamp("ROOF-SKIP!")
			elseif type(payload.bankText) == "string" and payload.bankText ~= "" then
				HudController.triggerStatusStamp(payload.bankText)
			end
			if payload.usedCorePierce == true then
				HudController.triggerStatusStamp("CORE PIERCE!")
			end
			-- FP5 items 51/56: DOMINO! slam stamp + support-snap creak.
			if out.usedDomino == true then
				HudController.triggerStatusStamp("DOMINO!")
			end
			if type(out.cascadeBrokenIds) == "table" and #out.cascadeBrokenIds > 0 then
				AudioController.playSupportCreak()
			end
			-- FP5 Section 3 bespoke bursts (steel sparks, water, vault gold,
			-- ignition flames, propane push ring, crane slab drop).
			if type(payload.hitPos) == "table" then
				if out.steelSpark == true then
					EffectsController.spawnSteelSpark(payload.hitPos)
				end
				if out.waterBurst == true then
					EffectsController.spawnWaterBurst(payload.hitPos)
				end
				if out.vaultBurst == true then
					EffectsController.spawnVaultGoldBurst(payload.hitPos)
				end
				if out.usedIgnition == true then
					EffectsController.spawnIgnitionFlames(payload.hitPos)
				end
				if out.detonatedExplosive == true and (out.propaneChainCount or 0) > 1 then
					EffectsController.spawnExplosionPush(payload.hitPos)
				end
				if out.craneLoadDropped == true then
					EffectsController.spawnCraneDrop(payload.hitPos)
				end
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
	elseif kind == "BurnTick" then
		-- FP5 item 66: rising flames + BURN +15 RBL tick popup.
		if type(payload.pos) == "table" then
			EffectsController.spawnBurnTick(
				payload.pos,
				if type(payload.rubble) == "number" then payload.rubble else 0
			)
		end
	elseif kind == "PickupCollected" then
		local pKind = tostring(payload.kind or "score")
		local applied = if type(payload.applied) == "number" then payload.applied else 0
		-- FP5 items 48/49: reignition roar cancels the glide; a clutch
		-- save rings its celebratory chime and stamp.
		if payload.reignition == true then
			AudioController.playReignitionRoar()
		end
		if payload.clutchSave == true then
			AudioController.playClutchSave()
			HudController.triggerStatusStamp("CLUTCH SAVE!")
		end
		AudioController.playMagnetZip(pKind)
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
		-- FP4 row 238: graze spark (above) + gentle camera nudge.
		FlightController.onBoundaryGraze(payload.normal)
	elseif kind == "UpdraftBoost" then
		if type(payload.pos) == "table" then
			EffectsController.spawnUpdraftWhoosh(payload.pos)
		end
		AudioController.playUpdraftWhoosh() -- row 283 whoosh
	elseif kind == "LaunchBoost" then
		-- FP5 item 39: perfect IGNITION throttle tap.
		AudioController.playLaunchBoost()
		HudController.triggerStatusStamp("LAUNCH BOOST!")
	elseif kind == "AblativeRecharged" then
		-- FP5 item 105: Ablative Plating recharge chime + shield pop.
		AudioController.playAblativeRecharge()
		HudController.triggerShieldPop()
	elseif kind == "UpdraftSlingshot" then
		HudController.triggerStatusStamp("SLINGSHOT!")
	elseif kind == "NearMiss" then
		FlightController.onNearMissGraze()
		HudController.triggerStatusStamp("CLOSE SHAVE!")
	elseif kind == "DopplerWhoosh" then
		AudioController.playDopplerWhoosh(
			if type(payload.speed) == "number" then payload.speed else nil
		)
	elseif kind == "ChainDropped" then
		AudioController.playChainPowerDown()
		HudController.triggerChainDrop()
	elseif kind == "ContractToast" then
		if type(payload.label) == "string" then
			HudController.showContractToast(
				payload.label,
				if type(payload.reward) == "number" then payload.reward else 0
			)
		end
	elseif kind == "SkyBonusCollected" then
		-- Row 302: threaded a Sky Bonus Ring — payout popup + score chime.
		local skyRubble = if type(payload.rubble) == "number" then payload.rubble else 0
		if type(payload.pos) == "table" then
			EffectsController.spawnPickupPopup(payload.pos, "score", skyRubble)
		end
		AudioController.playPickup("score")
		HudController.triggerPickupFlash("score", skyRubble)
	elseif kind == "RunEnded" then
		handleRunEnded(payload)
	elseif kind == "PurchaseCompleted" then
		local itemName = if type(payload.itemName) == "string"
			then payload.itemName
			else tostring(payload.itemId or "Item")
		if payload.triggeredRefuel == true and type(payload.runId) == "number" then
			-- FP5 item 205: resume the same run inside the bubble window.
			local resumeRunId = math.floor(payload.runId :: number)
			activeRunId = resumeRunId
			activeRunIsCotD = payload.isCotD == true
			activeRunIsRace = false
			HudController.hideEmergencyRefuel()
			FlightController.resumeAfterRefuel(
				resumeRunId,
				if type(payload.courseIndex) == "number"
					then math.floor(payload.courseIndex :: number)
					else 1,
				if type(payload.pos) == "table" then payload.pos :: { number } else nil
			)
			HudController.setInFlight(true, false, activeRunIsCotD, false, false)
			HudController.triggerShieldPop()
			HudController.triggerStatusStamp("REFUEL! SHIELD BUBBLE!")
			AudioController.setInFlight(true)
		elseif payload.itemId == "prod_2x_this_run" then
			-- FP5 item 203: animate the total doubling live.
			HudController.animateDoubleThisRun(
				if type(payload.rubbleGranted) == "number"
					then math.floor(payload.rubbleGranted :: number)
					else 0
			)
			HudController.showPurchaseCelebration(itemName)
		else
			HudController.showPurchaseCelebration(itemName)
		end
	elseif kind == "PurchaseRestored" then
		-- FP5 item 224: crisp restored/applied toast on rejoin/verify.
		local restoredName = if type(payload.itemName) == "string"
			then payload.itemName
			else tostring(payload.itemId or "Pass")
		HudController.showPurchaseCelebration(restoredName)
	elseif kind == "FrenzyThanked" then
		-- FP5 item 208: confetti + toast when a hub player thanks you.
		local thanker = if type(payload.thankerName) == "string"
			then payload.thankerName
			else "Someone"
		local thankAmount = if type(payload.rubbleGranted) == "number"
			then math.floor(payload.rubbleGranted :: number)
			else 10
		HudController.showFrenzyThankToast(
			string.format("THANKED BY @%s! +%d RBL", thanker, thankAmount)
		)
	elseif kind == "RunSettled" then
		AudioController.resetRubbleCascade()
		EffectsController.setHubLighting()
		EffectsController.setRocketPosition(nil)
		EffectsController.clearGhost()
		FlightController.clearRivalRockets()
		raceSpectateRunId = nil
		if type(payload.racePodium) == "table" and type(payload.racePodium.myRank) == "number" then
			AudioController.playPodiumFanfare(payload.racePodium.myRank)
		end
		HudController.onRunSettled(payload)
	elseif kind == "SpectateChanged" then
		HudController.onSpectateChanged(payload)
	elseif kind == "SpectateTick" then
		FlightController.onSpectateTick(payload)
		HudController.onSpectateTick(payload)
	elseif kind == "RaceClaim" then
		if payload.kind == "claim" then
			handleRaceClaimBreak(payload)
		elseif payload.kind == "finish" then
			local finishName = tostring(payload.byName or "Rival")
			local finishRank = if type(payload.rank) == "number" then payload.rank else 0
			if type(payload.pos) == "table" then
				EffectsController.spawnFinishFireworks(payload.pos)
				AudioController.playFinishFireworks()
			end
			HudController.showServerCallout(
				string.format("FINISH! %s took #%d!", finishName, finishRank)
			)
		end
	elseif kind == "RaceSpectate" then
		handleRaceSpectate(payload)
	elseif kind == "RaceQueued" then
		if type(payload.needed) == "number" and type(payload.consentCount) == "number" then
			HudController.showServerCallout(
				string.format(
					"REMATCH QUEUED - %d/%d racers ready!",
					math.floor(payload.consentCount),
					math.floor(payload.needed)
				)
			)
		else
			HudController.showServerCallout("Queued for a Race - bots backfill in 15s!")
		end
		pullStateSnapshot()
	elseif kind == "OpenHubDrawer" and type(payload.drawer) == "string" then
		HudController.openHubDrawer(payload.drawer)
	elseif kind == "OpenGarage" then
		HudController.openGarage()
	elseif kind == "OpenCodes" then
		HudController.openCodesDrawer()
	elseif kind == "ServerCallout" and type(payload.message) == "string" then
		if payload.kind == "frenzy_activated" or payload.kind == "coop_frenzy" then
			AudioController.playFrenzyFanfare()
		end
		HudController.showServerCallout(payload.message)
	elseif kind == "ActionRejected" and type(payload.reason) == "string" then
		HudController.showServerCallout(
			string.format("Action rejected (%s)", tostring(payload.reason))
		)
	end
end)

-- FP5 item 255: high-frequency visuals (spectate ticks, race spectate,
-- batched rival breaks) arrive on the unreliable telemetry remote.
local visualTelemetryEv = Remotes:WaitForChild("VisualTelemetry") :: UnreliableRemoteEvent
visualTelemetryEv.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "SpectateTick" then
		FlightController.onSpectateTick(payload)
		HudController.onSpectateTick(payload)
	elseif kind == "RaceSpectate" then
		handleRaceSpectate(payload)
	elseif kind == "RaceBreakBatch" then
		if type(payload) == "table" and type(payload.breaks) == "table" then
			for _, breakEv in payload.breaks do
				handleRaceClaimBreak(breakEv)
			end
		end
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
