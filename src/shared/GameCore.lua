--!strict
--[[
	GameCore — pure server-authoritative session manager & hardened remote
	validator for Demolition Day v2.1 (BRIEF §5 L1, §7.1, §9B.5, §9B.6).

	Zero Roblox service dependencies so the full Networking Stage 2 checklist
	(valid, wrong-type, nan, burst, yield-race, respawn-stale, leave-cleanup,
	two-players, targeted-delivery) runs identically in Lune specs and
	Open Cloud Luau Execution SelfTest.
]]

local balance = require("./balance")
local CanyonGenerator = require("./CanyonGenerator")
local MetaSystem = require("./MetaSystem")
local Monetization = require("./Monetization")
local RunCore = require("./RunCore")
local TrackSystem = require("./TrackSystem")

type RunState = RunCore.RunState
type RunSummary = RunCore.RunSummary

local GameCore = {}

export type PlayerSession = {
	userId: number,
	name: string,
	profile: { [string]: any },
	courseIndex: number,
	activeRun: RunState?,
	lastRunSummary: RunSummary?,
	lastRunId: number,
	runNonce: number,
	inFlightOp: boolean,
	lastActionAt: { [string]: number },
	spectatingUserId: number?,
	alive: boolean,
	notifiedContracts: { [string]: boolean },
}

export type ServerCallout = {
	kind: "core_shatter" | "server_record" | "frenzy_activated",
	message: string,
	actorUserId: number,
}

export type CoreState = {
	sessions: { [number]: PlayerSession },
	courseOwners: { [number]: number }, -- courseIndex -> userId
	frenzy: Monetization.ServerFrenzyState,
	serverBestDistance: number,
	nextSeedCounter: number,
	pendingCallouts: { ServerCallout },
}

local MIN_COOLDOWNS: { [string]: number } = {
	StartRun = 0.25,
	FlyAgain = 0.25,
	FlightIntent = 0.015,
	ReportImpact = 0.015,
	CollectPickup = 0.02,
	UpgradeLine = 0.08,
	SelectLoadout = 0.1,
	SaveLoadout = 0.15,
	Condemn = 0.5,
	RedeemCode = 0.4,
	EquipCosmetic = 0.1,
	SpectateTarget = 0.2,
	SettleRun = 0.15,
}

function GameCore.create(): CoreState
	return {
		sessions = {},
		courseOwners = {},
		frenzy = Monetization.createFrenzyState(),
		serverBestDistance = 0,
		nextSeedCounter = 1000,
		pendingCallouts = {},
	}
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function checkBurst(session: PlayerSession, action: string, now: number): boolean
	local cd = MIN_COOLDOWNS[action] or 0.05
	local last = session.lastActionAt[action] or -999
	if (now - last) < cd then
		return false
	end
	session.lastActionAt[action] = now
	return true
end

local function claimFreeCourse(core: CoreState, userId: number): number
	for i = 1, balance.PHYSICS.MAX_CANYON_SLOTS do
		if core.courseOwners[i] == nil or core.courseOwners[i] == userId then
			core.courseOwners[i] = userId
			return i
		end
	end
	return 1
end

function GameCore.addPlayer(
	core: CoreState,
	userId: number,
	name: string,
	profile: { [string]: any }
): PlayerSession
	MetaSystem.ensureActiveContracts(profile, userId)
	local courseIndex = claimFreeCourse(core, userId)
	local session: PlayerSession = {
		userId = userId,
		name = name,
		profile = profile,
		courseIndex = courseIndex,
		activeRun = nil,
		lastRunSummary = nil,
		lastRunId = 0,
		runNonce = 0,
		inFlightOp = false,
		lastActionAt = {},
		spectatingUserId = nil,
		alive = true,
		notifiedContracts = {},
	}
	core.sessions[userId] = session
	local pb = (profile.BestDistance :: number?) or 0
	if pb > core.serverBestDistance then
		core.serverBestDistance = pb
	end
	return session
end

function GameCore.removePlayer(core: CoreState, userId: number)
	local session = core.sessions[userId]
	if session == nil then
		return
	end
	session.alive = false
	session.activeRun = nil
	if core.courseOwners[session.courseIndex] == userId then
		core.courseOwners[session.courseIndex] = nil
	end
	-- Clear any other players who were spectating this leaving player
	for _, other in core.sessions do
		if other.spectatingUserId == userId then
			other.spectatingUserId = nil
		end
	end
	core.sessions[userId] = nil
end

function GameCore.getHubLeaders(
	core: CoreState,
	excludeUserId: number
): { { userId: number, name: string, bestDistance: number } }
	local list: { { userId: number, name: string, bestDistance: number } } = {}
	for uid, sess in core.sessions do
		if uid ~= excludeUserId then
			local pb = (sess.profile.BestDistance :: number?) or 0
			if pb >= 100 then
				table.insert(list, {
					userId = uid,
					name = sess.name,
					bestDistance = pb,
				})
			end
		end
	end
	table.sort(list, function(a, b)
		return a.bestDistance > b.bestDistance
	end)
	return list
end

-- Starts a new normal or Course of the Day run (also backs instant Fly Again).
function GameCore.handleStartRun(
	core: CoreState,
	userId: number,
	payload: any,
	now: number,
	utcDate: string
): (boolean, string, { [string]: any }?)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if session.inFlightOp then
		return false, "yield_race", nil
	end
	if not checkBurst(session, "StartRun", now) then
		return false, "rate_limited", nil
	end

	local isCotD = payload.isCotD == true
	-- Course of the Day strictly enforces maxed loaner build (BRIEF §4A.15, §9B.6)
	if isCotD and payload.useCustomBuild == true then
		return false, "cotd_requires_loaner_build", nil
	end

	session.inFlightOp = true
	session.spectatingUserId = nil
	session.runNonce += 1
	core.nextSeedCounter += 1

	local seed = if isCotD
		then CanyonGenerator.dailySeedForDate(utcDate)
		else (math.floor(now * 1000) + core.nextSeedCounter * 7919 + userId) % 2147483647
	local isFirstRun = (session.profile.HasCompletedFirstRun ~= true) and not isCotD

	local run =
		RunCore.createRun(session.runNonce, seed, session.profile.TrackLevels, isFirstRun, isCotD)
	session.activeRun = run
	session.notifiedContracts = {}
	session.inFlightOp = false

	local gates = MetaSystem.buildDistanceGates(
		session.profile,
		GameCore.getHubLeaders(core, userId),
		isCotD,
		if isCotD then 2200 else nil,
		if isCotD then 4800 else nil
	)

	return true,
		"ok",
		{
			runId = run.runId,
			seed = run.seed,
			courseIndex = session.courseIndex,
			isFirstRun = run.isFirstRun,
			isCotD = run.isCotD,
			isLoaner = run.isLoaner,
			maxFuel = run.maxFuel,
			maxIntegrity = run.maxIntegrity,
			gates = gates,
			trackLevels = session.profile.TrackLevels,
			equippedSkin = (session.profile.EquippedSkin :: string?) or "",
			condemnLevel = (session.profile.CondemnLevel :: number?) or 0,
			morph = TrackSystem.computeMorph(session.profile.TrackLevels),
		}
end

-- Server-authoritative flight intent step.
function GameCore.handleFlightIntent(
	core: CoreState,
	userId: number,
	payload: any,
	dt: number,
	now: number
): (boolean, string, { [string]: any }?)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not isFiniteNumber(payload.runId) or payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if
		not isFiniteNumber(payload.steerX)
		or not isFiniteNumber(payload.steerY)
		or not isFiniteNumber(payload.throttle)
	then
		return false, "nan_or_invalid_intent", nil
	end
	if not checkBurst(session, "FlightIntent", now) then
		return false, "rate_limited", nil
	end

	local run = session.activeRun
	if run == nil or run.ended then
		return false, "no_active_run", nil
	end

	RunCore.step(run, dt, {
		steerX = payload.steerX,
		steerY = payload.steerY,
		throttle = payload.throttle,
		airBrake = payload.airBrake == true,
	})

	-- Server Callout for major core breaks discovered in swept step
	for _, imp in run.stepEvents.impacts do
		if imp.outcome.destroyedCore and imp.outcome.effectiveScoreDamage >= 500 then
			table.insert(core.pendingCallouts, {
				kind = "core_shatter",
				message = string.format(
					"%s shattered a Core for %d damage!",
					session.name,
					math.floor(imp.outcome.effectiveScoreDamage)
				),
				actorUserId = userId,
			})
		end
	end

	-- Live mid-run Demolition Contract completion toasts (#96)
	local contractToasts: { { label: string, reward: number } } = {}
	if type(session.profile.ActiveContracts) == "table" then
		for _, c in session.profile.ActiveContracts do
			if
				type(c) == "table"
				and type(c.id) == "string"
				and not session.notifiedContracts[c.id]
			then
				local target = if type(c.target) == "number" then c.target else 0
				local baseProg = if type(c.progress) == "number" then c.progress else 0
				local delta = 0
				if c.kind == "shatter_glass" then
					delta = run.glassBroken
				elseif c.kind == "smash_wood" then
					delta = run.woodBroken
				elseif c.kind == "crack_stone" then
					delta = run.stoneBroken
				elseif c.kind == "destroy_cores" then
					delta = run.coresDestroyed
				elseif c.kind == "detonate_explosives" then
					delta = run.explosivesDetonated
				elseif c.kind == "reach_distance" then
					delta = if run.distance >= target then target else 0
				elseif c.kind == "reach_chain" then
					delta = if run.maxChainMultiplier >= target then target else 0
				elseif c.kind == "collect_pickups" then
					delta = run.pickupsCollected
				end
				if target > 0 and (baseProg + delta) >= target then
					session.notifiedContracts[c.id] = true
					table.insert(contractToasts, {
						label = tostring(c.label or "Contract"),
						reward = if type(c.reward) == "number" then c.reward else 0,
					})
				end
			end
		end
	end

	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local themeId = CanyonGenerator.getThemeForSegment(segIndex)
	local fuelRatio = run.fuel / math.max(1, run.maxFuel)
	local nearestFuelAhead = if fuelRatio < 0.30 then RunCore.findNearestFuelAhead(run) else nil

	local chainWindowRemaining = 0
	if run.chainMultiplier > 1 then
		chainWindowRemaining =
			math.max(0, balance.DESTRUCTION_CHAIN.WINDOW_SECONDS - (run.elapsed - run.lastHitTime))
	end
	local estimatedRubble = math.floor(
		run.damageDealt * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE
			+ run.distance * balance.PAYOUT.DISTANCE_RUBBLE_PER_METER
			+ run.bankedScorePickups
			+ 0.5
	)

	return true,
		"ok",
		{
			pos = run.pos,
			vel = run.vel,
			speed = run.speed,
			distance = run.distance,
			fuel = run.fuel,
			maxFuel = run.maxFuel,
			integrity = run.integrity,
			maxIntegrity = run.maxIntegrity,
			sputterActive = run.sputterActive,
			glidingEmpty = run.fuel <= 0 and not run.ended,
			chainMultiplier = run.chainMultiplier,
			chainHits = run.chainHits,
			chainWindowRemaining = chainWindowRemaining,
			damageDealt = run.damageDealt,
			estimatedRubble = estimatedRubble,
			themeId = themeId,
			nearestFuelAhead = nearestFuelAhead,
			stepEvents = run.stepEvents,
			contractToasts = contractToasts,
			ended = run.ended,
			endReason = run.endReason,
			awaitingContinue = run.awaitingContinue,
		}
end

-- Server-authoritative impact validation.
function GameCore.handleReportImpact(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not isFiniteNumber(payload.runId) or payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if not isFiniteNumber(payload.segmentIndex) or type(payload.partId) ~= "string" then
		return false, "wrong_type", nil
	end
	if payload.impulse ~= nil and not isFiniteNumber(payload.impulse) then
		return false, "nan_impulse", nil
	end
	if not checkBurst(session, "ReportImpact", now) then
		return false, "rate_limited", nil
	end

	local run = session.activeRun
	if run == nil or run.ended then
		return false, "no_active_run", nil
	end

	local outcome = RunCore.reportImpact(
		run,
		math.floor(payload.segmentIndex),
		payload.partId,
		payload.impulse,
		if type(payload.normal) == "table" then payload.normal else nil
	)
	if outcome == nil then
		return false, "invalid_target", nil
	end

	-- Server Callout for major Downtown/Landmark Core breaks (BRIEF §6.9)
	if outcome.destroyedCore and outcome.effectiveScoreDamage >= 500 then
		table.insert(core.pendingCallouts, {
			kind = "core_shatter",
			message = string.format(
				"%s shattered a Core for %d damage!",
				session.name,
				math.floor(outcome.effectiveScoreDamage)
			),
			actorUserId = userId,
		})
	end

	return true,
		"ok",
		{
			outcome = outcome,
			chainMultiplier = run.chainMultiplier,
			fuel = run.fuel,
			integrity = run.integrity,
			damageDealt = run.damageDealt,
			ended = run.ended,
			endReason = run.endReason,
		}
end

function GameCore.handleCollectPickup(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.pickupId) ~= "string" then
		return false, "wrong_type", nil
	end
	if not isFiniteNumber(payload.runId) or payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if not checkBurst(session, "CollectPickup", now) then
		return false, "rate_limited", nil
	end
	local run = session.activeRun
	if run == nil or run.ended then
		return false, "no_active_run", nil
	end
	local segHint = if isFiniteNumber(payload.segmentIndex)
		then math.floor(payload.segmentIndex)
		else nil
	local ok, kind, applied = RunCore.collectPickup(run, payload.pickupId, segHint)
	return ok, kind, { kind = kind, applied = applied, fuel = run.fuel, integrity = run.integrity }
end

-- Settles an ended run, updates profile/Contracts/PBs, and returns run-end summary.
function GameCore.handleSettleRun(
	core: CoreState,
	userId: number,
	payload: any,
	now: number,
	utcDate: string
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or not isFiniteNumber(payload.runId) then
		return false, "wrong_type", nil
	end
	if payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if not checkBurst(session, "SettleRun", now) then
		return false, "rate_limited", nil
	end
	local run = session.activeRun
	if run == nil or not run.ended or run.settled then
		return false, "not_settleable", nil
	end

	local condemnMult = (session.profile.CondemnMultiplier :: number?) or 1.0
	local has2x = Monetization.hasActive2xRubble(session.profile, now)
	local hasFrenzy = Monetization.isFrenzyActive(core.frenzy, now)
	local summary = RunCore.settleRun(run, condemnMult, has2x, hasFrenzy)
	if summary == nil then
		return false, "already_settled", nil
	end

	local metaResult = MetaSystem.applyRunSummary(session.profile, summary, utcDate)
	session.lastRunSummary = summary
	session.lastRunId = summary.runId

	if not summary.nonQualifying and summary.distance > core.serverBestDistance then
		core.serverBestDistance = summary.distance
		table.insert(core.pendingCallouts, {
			kind = "server_record",
			message = string.format(
				"NEW SERVER RECORD! %s flew %dm!",
				session.name,
				math.floor(summary.distance)
			),
			actorUserId = userId,
		})
	end

	return true,
		"ok",
		{
			summary = summary,
			isNewPB = metaResult.isNewPB,
			offer2xThisRun = metaResult.offer2xThisRun,
			contractCompletions = metaResult.contractCompletions,
			cotdThresholdReward = metaResult.cotdThresholdReward,
			hasAffordableUpgrade = MetaSystem.hasAffordableUpgrade(session.profile),
			rubbleBalance = session.profile.Rubble,
		}
end

function GameCore.handleUpgradeLine(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.lineId) ~= "string" then
		return false, "wrong_type", nil
	end
	if session.inFlightOp then
		return false, "yield_race", nil
	end
	if not checkBurst(session, "UpgradeLine", now) then
		return false, "rate_limited", nil
	end

	session.inFlightOp = true
	local ok, reason, cost = TrackSystem.tryUpgradeLine(session.profile, payload.lineId)
	session.inFlightOp = false
	if not ok then
		return false, reason, { cost = cost }
	end
	return true,
		"ok",
		{
			lineId = payload.lineId,
			newLevel = session.profile.TrackLevels[payload.lineId],
			cost = cost,
			rubble = session.profile.Rubble,
			morph = TrackSystem.computeMorph(session.profile.TrackLevels),
		}
end

function GameCore.handleSelectLoadout(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or not isFiniteNumber(payload.slotIndex) then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "SelectLoadout", now) then
		return false, "rate_limited", nil
	end
	local maxSlots = TrackSystem.getMaxLoadoutSlots(session.profile.OwnsExtraLoadouts == true)
	local slot = math.floor(payload.slotIndex)
	if slot < 1 or slot > maxSlots then
		return false, "invalid_slot", nil
	end
	if type(session.profile.BuildLoadouts) ~= "table" then
		session.profile.BuildLoadouts = {}
	end
	while #session.profile.BuildLoadouts < slot do
		table.insert(session.profile.BuildLoadouts, {
			name = "Loadout " .. tostring(#session.profile.BuildLoadouts + 1),
			levels = TrackSystem.defaultLevels(),
		})
	end
	session.profile.ActiveLoadoutIndex = slot
	return true, "ok", { activeSlot = slot }
end

function GameCore.handleCondemn(
	core: CoreState,
	userId: number,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "Condemn", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, newLevel = MetaSystem.tryCondemn(session.profile)
	return ok,
		reason,
		{
			condemnLevel = newLevel,
			condemnMultiplier = session.profile.CondemnMultiplier,
		}
end

function GameCore.handleRedeemCode(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.code) ~= "string" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, rubble = MetaSystem.tryRedeemCode(session.profile, payload.code)
	return ok, reason, { rubbleGranted = rubble, rubble = session.profile.Rubble }
end

function GameCore.handleSpectateTarget(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "SpectateTarget", now) then
		return false, "rate_limited", nil
	end
	if payload.targetUserId == nil then
		session.spectatingUserId = nil
		return true, "ok", { targetUserId = nil }
	end
	if not isFiniteNumber(payload.targetUserId) then
		return false, "wrong_type", nil
	end
	local targetId = math.floor(payload.targetUserId)
	local targetSession = core.sessions[targetId]
	if targetSession == nil or targetSession.activeRun == nil or targetSession.activeRun.ended then
		return false, "target_not_flying", nil
	end
	session.spectatingUserId = targetId
	return true,
		"ok",
		{
			targetUserId = targetId,
			targetCourseIndex = targetSession.courseIndex,
			targetName = targetSession.name,
		}
end

function GameCore.handleProcessReceipt(
	core: CoreState,
	userId: number,
	receiptId: string,
	itemId: string,
	now: number
): Monetization.ReceiptOutcome
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return {
			granted = false,
			reason = "no_session",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end
	local allProfiles: { { [string]: any } } = {}
	for _, s in core.sessions do
		table.insert(allProfiles, s.profile)
	end
	local outcome = Monetization.processReceipt({
		receiptId = receiptId,
		itemId = itemId,
		now = now,
		profile = session.profile,
		activeRun = session.activeRun,
		lastRunPayout = if session.lastRunSummary ~= nil
			then session.lastRunSummary.finalRubble
			else 0,
		lastRunId = session.lastRunId,
		frenzyState = core.frenzy,
		allActiveProfiles = allProfiles,
		buyerUserId = userId,
		buyerName = session.name,
	})
	if outcome.triggeredFrenzy then
		table.insert(core.pendingCallouts, {
			kind = "frenzy_activated",
			message = string.format(
				"%s activated SERVER-WIDE 2x RUBBLE FRENZY (15 min)!",
				session.name
			),
			actorUserId = userId,
		})
	end
	return outcome
end

return GameCore
