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
local CurrencyFormat = require("./CurrencyFormat")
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
	kind: "core_shatter" | "server_record" | "frenzy_activated" | "server_king" | "coop_frenzy",
	message: string,
	actorUserId: number,
}

export type GhostWaypoint = {
	t: number,
	x: number,
	y: number,
	z: number,
}

export type CoreState = {
	sessions: { [number]: PlayerSession },
	courseOwners: { [number]: number }, -- courseIndex -> userId
	frenzy: Monetization.ServerFrenzyState,
	serverBestDistance: number,
	serverKingUserId: number?,
	serverKingName: string,
	coopDemolitionProgress: number,
	coopDemolitionGoal: number,
	cotdBestScoreToday: number,
	cotdGhostWaypoints: { GhostWaypoint },
	nextSeedCounter: number,
	pendingCallouts: { ServerCallout },
}

local MIN_COOLDOWNS: { [string]: number } = {
	StartRun = 0.25,
	FlyAgain = 0.25,
	FlightIntent = 0.015,
	ReportImpact = 0.015,
	CollectPickup = 0.02,
	UpgradeLine = 0.03,
	SelectLoadout = 0.1,
	SelectSpecialization = 0.1,
	BuyRubbleSink = 0.15,
	SaveLoadout = 0.15,
	Condemn = 0.5,
	RedeemCode = 0.25,
	EquipCosmetic = 0.08,
	SpectateTarget = 0.2,
	SettleRun = 0.15,
}

function GameCore.create(): CoreState
	return {
		sessions = {},
		courseOwners = {},
		frenzy = Monetization.createFrenzyState(),
		serverBestDistance = 0,
		serverKingUserId = nil,
		serverKingName = "",
		coopDemolitionProgress = 0,
		coopDemolitionGoal = 50000,
		cotdBestScoreToday = 0,
		cotdGhostWaypoints = {},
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

	-- FP4 rows 39/40: the profile's active Specialization Core applies to
	-- normal runs (ignored inside createRun for the CotD loaner).
	local activeSpec =
		TrackSystem.normalizeSpecializationId(session.profile.ActiveSpecialization :: string?)
	local run = RunCore.createRun(
		session.runNonce,
		seed,
		session.profile.TrackLevels,
		isFirstRun,
		isCotD,
		activeSpec,
		math.floor((session.profile.CondemnLevel :: number?) or 0) -- FP4 row 41: CONDEMN track caps
	)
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

	local activeGhost = if isCotD and #core.cotdGhostWaypoints > 0
		then core.cotdGhostWaypoints
		else nil

	return true,
		"ok",
		{
			runId = run.runId,
			seed = run.seed,
			courseIndex = session.courseIndex,
			isFirstRun = run.isFirstRun,
			isCotD = run.isCotD,
			isLoaner = run.isLoaner,
			modePill = CurrencyFormat.modePillLabel(run.isCotD, run.isLoaner),
			specializationId = run.specializationId,
			maxFuel = run.maxFuel,
			maxIntegrity = run.maxIntegrity,
			gates = gates,
			ghostWaypoints = activeGhost,
			trackLevels = session.profile.TrackLevels,
			equippedSkin = (session.profile.EquippedSkin :: string?) or "",
			condemnLevel = (session.profile.CondemnLevel :: number?) or 0,
			condemnAuraId = MetaSystem.getCondemnAuraId(
				math.floor((session.profile.CondemnLevel :: number?) or 0)
			),
			effectiveTrackCap = TrackSystem.getEffectiveLineMaxLevel(
				"tank_capacity",
				math.floor((session.profile.CondemnLevel :: number?) or 0)
			),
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
	if run == nil then
		return false, "no_active_run", nil
	end

	-- Fix Pass 4 rows 4/7: a fatal Hull impact can end the run between ticks
	-- via handleReportImpact, before any FlightIntent steps it. Deliver that
	-- terminal tick exactly once (ended + awaitingContinue + endReason) so
	-- the client always gets its Emergency Refuel prompt on Hull 0% too —
	-- previously the next intent was rejected as no_active_run and the
	-- prompt was silently lost, skipping straight to Run Complete.
	local isTerminalRedelivery = false
	if run.ended then
		if run.terminalTickDelivered == true then
			return false, "no_active_run", nil
		end
		isTerminalRedelivery = true
	end

	if isTerminalRedelivery then
		run.stepEvents = {
			impacts = {},
			pickups = {},
			wallBounce = nil,
			updraftEntered = false,
			chainDropped = false,
		}
	else
		RunCore.step(run, dt, {
			steerX = payload.steerX,
			steerY = payload.steerY,
			throttle = payload.throttle,
			airBrake = payload.airBrake == true,
		})
	end
	if run.ended then
		run.terminalTickDelivered = true
	end

	-- Note (v2.2 Row 1): Per-core shatter banners removed to prevent HUD spam.
	-- ServerCallouts are reserved for rare milestones (Server Record, Server King, Frenzy, CONDEMN, Race Winner).

	-- Live mid-run Demolition Contract completion toasts (v2.3 Row 1/113: match exact ContractState.metric)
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
				local metric = if type(c.metric) == "string"
					then c.metric
					elseif type(c.kind) == "string" then c.kind
					else ""
				local delta = 0
				if metric == "glass_broken" or metric == "shatter_glass" then
					delta = run.glassBroken
				elseif metric == "wood_broken" or metric == "smash_wood" then
					delta = run.woodBroken
				elseif metric == "stone_broken" or metric == "crack_stone" then
					delta = run.stoneBroken
				elseif metric == "cores_destroyed" or metric == "destroy_cores" then
					delta = run.coresDestroyed
				elseif metric == "explosives_detonated" or metric == "detonate_explosives" then
					delta = run.explosivesDetonated
				elseif metric == "tankers_destroyed" then
					delta = run.tankersDestroyed
				elseif metric == "updrafts_used" then
					delta = run.updraftsUsed
				elseif metric == "single_run_distance" or metric == "reach_distance" then
					delta = if run.distance >= target then target else 0
				elseif metric == "max_chain_mult" or metric == "reach_chain" then
					delta = if run.maxChainMultiplier >= target then target else 0
				elseif metric == "collect_pickups" then
					delta = run.pickupsCollected
				end
				if target > 0 and (baseProg + delta) >= target then
					session.notifiedContracts[c.id] = true
					local cTitle = if type(c.title) == "string" and c.title ~= ""
						then c.title
						elseif type(c.label) == "string" and c.label ~= "" then c.label
						else ""
					local cReward = if type(c.rewardRubble) == "number"
						then c.rewardRubble
						elseif type(c.reward) == "number" then c.reward
						else 0
					if cTitle ~= "" and cReward > 0 then
						table.insert(contractToasts, {
							label = cTitle,
							reward = cReward,
						})
					end
				end
			end
		end
	end

	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local themeId = CanyonGenerator.getThemeForSegment(segIndex)
	local fuelRatio = run.fuel / math.max(1, run.maxFuel)
	local nearestFuelAhead = if fuelRatio <= 0.35 then RunCore.findNearestFuelAhead(run) else nil

	local chainWindowRemaining = 0
	if run.chainHits > 0 then
		chainWindowRemaining =
			math.max(0, balance.DESTRUCTION_CHAIN.WINDOW_SECONDS - (run.elapsed - run.lastHitTime))
	end
	local estimatedRubble = math.floor(
		RunCore.computeDamageRubble(run) -- FP4 row 27: band-attributed, matches settlement
			+ RunCore.computeDistanceRubble(run) -- FP4 row 50: band-attributed distance stream
			+ run.bankedScorePickups
			+ 0.5
	)

	-- Record lightweight (~2.5 samples/sec) CotD ghost waypoints (Row 22)
	if run.isCotD then
		local pts = (run :: any).ghostRecording :: { GhostWaypoint }?
		if pts == nil then
			pts = {}
			(run :: any).ghostRecording = pts
		end
		local list = pts :: { GhostWaypoint }
		local lastT = if #list > 0 then list[#list].t else -1
		if (run.elapsed - lastT) >= 0.4 and #list < 600 then
			table.insert(list, {
				t = math.floor(run.elapsed * 100) / 100,
				x = math.floor(run.pos[1] * 10) / 10,
				y = math.floor(run.pos[2] * 10) / 10,
				z = math.floor(run.pos[3] * 10) / 10,
			})
		end
	end

	-- Live Rival Distance Tracker & mid-run Server King steal (Rows 20 & 21)
	local nextRivalName: string? = nil
	local nextRivalAhead: number? = nil
	for uid, other in core.sessions do
		if uid ~= userId then
			local rec = if type(other.profile.BestDistance) == "number"
				then other.profile.BestDistance
				else 0
			if rec > run.distance then
				local diff = rec - run.distance
				if nextRivalAhead == nil or diff < nextRivalAhead then
					nextRivalAhead = diff
					nextRivalName = other.name
				end
			end
		end
	end

	if
		not run.nonQualifying
		and core.serverBestDistance > 0
		and run.distance > core.serverBestDistance
		and core.serverKingUserId ~= userId
	then
		local oldKing = core.serverKingName
		core.serverBestDistance = run.distance
		core.serverKingUserId = userId
		core.serverKingName = session.name
		table.insert(core.pendingCallouts, {
			kind = "server_king",
			message = if oldKing ~= ""
				then string.format(
					"👑 %s stole SERVER KING from %s at %dm!",
					session.name,
					oldKing,
					math.floor(run.distance)
				)
				else string.format(
					"👑 %s is the new SERVER KING (%dm)!",
					session.name,
					math.floor(run.distance)
				),
			actorUserId = userId,
		})
	end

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
			chainWindowDuration = balance.DESTRUCTION_CHAIN.WINDOW_SECONDS,
			damageDealt = run.damageDealt,
			estimatedRubble = estimatedRubble,
			themeId = themeId,
			nearestFuelAhead = nearestFuelAhead,
			coreLockTargetPos = run.coreLockTargetPos,
			ablativeAvailable = run.ablativeAvailable and run.stats.behaviors.hull_ablative == true,
			frenzyActive = Monetization.isFrenzyActive(core.frenzy, now),
			nextRivalName = nextRivalName,
			nextRivalAhead = nextRivalAhead,
			serverKingUserId = core.serverKingUserId,
			stepEvents = run.stepEvents,
			contractToasts = contractToasts,
			ended = run.ended,
			endReason = run.endReason,
			awaitingContinue = run.awaitingContinue,
			isCotD = run.isCotD,
			isLoaner = run.isLoaner,
			modePill = CurrencyFormat.modePillLabel(run.isCotD, run.isLoaner),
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

	-- Note (v2.2 Row 1): Per-core shatter server callout removed (rare milestones only).

	return true,
		"ok",
		{
			outcome = outcome,
			chainMultiplier = run.chainMultiplier,
			fuel = run.fuel,
			integrity = run.integrity,
			damageDealt = run.damageDealt,
			distance = run.distance,
			ended = run.ended,
			endReason = run.endReason,
			awaitingContinue = run.awaitingContinue,
			isCotD = run.isCotD,
			isLoaner = run.isLoaner,
			modePill = CurrencyFormat.modePillLabel(run.isCotD, run.isLoaner),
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
	local hasFriendBonus = payload.hasFriendBonus == true
	local summary = RunCore.settleRun(run, condemnMult, has2x, hasFrenzy, hasFriendBonus)
	if summary == nil then
		return false, "already_settled", nil
	end

	local metaResult = MetaSystem.applyRunSummary(session.profile, summary, utcDate)
	-- FP4 row 53: fold the FIRST WIN OF THE DAY bonus into the settled total
	-- so the Run Complete odometer, the 2x-This-Run bonus lock, telemetry,
	-- and the profile ledger all quote the same final number. (MetaSystem
	-- already credited original + bonus to the profile.)
	if metaResult.firstWinBonusRubble > 0 then
		summary.finalRubble += metaResult.firstWinBonusRubble
	end
	session.lastRunSummary = summary
	session.lastRunId = summary.runId

	-- Co-op Server Demolition Meter (Row 23): all players' runs feed 50,000 -> FREE 5-min 2x Frenzy
	if summary.damageDealt > 0 then
		core.coopDemolitionProgress += math.floor(summary.damageDealt)
		if core.coopDemolitionProgress >= core.coopDemolitionGoal then
			core.coopDemolitionProgress = core.coopDemolitionProgress % core.coopDemolitionGoal
			core.frenzy.activeUntil = math.max(os.time(), core.frenzy.activeUntil) + 300
			table.insert(core.pendingCallouts, {
				kind = "coop_frenzy",
				message = "CO-OP DEMOLITION GOAL HIT! FREE 5-MIN 2x RUBBLE FRENZY ACTIVE!",
				actorUserId = userId,
			})
		end
	end

	-- Save CotD #1 Golden Ghost waypoints (Row 22)
	if summary.isCotD and not summary.nonQualifying then
		local cotdScore = math.floor(summary.damageDealt + summary.distance * 2 + 0.5)
		local recorded = (run :: any).ghostRecording :: { GhostWaypoint }?
		if cotdScore > core.cotdBestScoreToday and recorded ~= nil and #recorded >= 2 then
			core.cotdBestScoreToday = cotdScore
			core.cotdGhostWaypoints = recorded
		end
	end

	if not summary.nonQualifying and summary.distance > core.serverBestDistance then
		core.serverBestDistance = summary.distance
		core.serverKingUserId = userId
		core.serverKingName = session.name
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
			pbDistanceDelta = metaResult.pbDistanceDelta,
			offer2xThisRun = metaResult.offer2xThisRun,
			-- Fix Pass 4 rows 9/10: bonus locked to the final post-multiplier
			-- total so the button and the TOTAL RUBBLE line always agree.
			doubleThisRunBonusRubble = CurrencyFormat.computeDoubleThisRunBonus(
				summary.finalRubble
			),
			doubleThisRunPriceRobux = balance.MONETIZATION.prod_2x_this_run.priceRobux,
			isCotD = summary.isCotD,
			isLoaner = summary.isCotD,
			modePill = CurrencyFormat.modePillLabel(summary.isCotD, summary.isCotD),
			contractCompletions = metaResult.contractCompletions,
			contractStreakBonus = metaResult.contractStreakBonus,
			cotdThresholdReward = metaResult.cotdThresholdReward,
			cotdParticipationReward = metaResult.cotdParticipationReward,
			cotdBestDistanceToday = metaResult.cotdBestDistanceToday,
			cotdParticipationDistance = balance.COTD.PARTICIPATION_DISTANCE_METERS,
			cotdParticipationRubble = balance.COTD.PARTICIPATION_RUBBLE,
			firstWinBonusRubble = metaResult.firstWinBonusRubble,
			hasPurchasableUpgrade = metaResult.hasPurchasableUpgrade,
			allUpgradesMaxed = metaResult.allUpgradesMaxed,
			friendBonusMult = if hasFriendBonus then balance.PAYOUT.FRIEND_BONUS_MULT else 1.0,
			friendBonusPercent = if hasFriendBonus
				then math.floor((balance.PAYOUT.FRIEND_BONUS_MULT - 1.0) * 100 + 0.5)
				else 0,
			newMilestones = metaResult.newMilestones,
			activeContracts = session.profile.ActiveContracts,
			hasAffordableUpgrade = MetaSystem.hasAffordableUpgrade(session.profile),
			rubbleBalance = session.profile.Rubble,
			friendBonusActive = hasFriendBonus,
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
	local ok: boolean
	local reason: string
	local cost: number
	local levelsBought = 1
	if payload.buyMax == true then
		ok, reason, cost, levelsBought =
			TrackSystem.tryUpgradeLineMax(session.profile, payload.lineId)
	else
		ok, reason, cost = TrackSystem.tryUpgradeLine(session.profile, payload.lineId)
	end
	session.inFlightOp = false
	if not ok then
		return false, reason, { cost = cost }
	end
	return true,
		"ok",
		{
			lineId = payload.lineId,
			newLevel = session.profile.TrackLevels[payload.lineId],
			levelsBought = levelsBought,
			cost = cost,
			rubble = session.profile.Rubble,
			morph = TrackSystem.computeMorph(session.profile.TrackLevels),
			stats = TrackSystem.computeStats(
				session.profile.TrackLevels,
				session.profile.ActiveSpecialization :: string?,
				math.floor((session.profile.CondemnLevel :: number?) or 0)
			),
			specializationId = TrackSystem.normalizeSpecializationId(
				session.profile.ActiveSpecialization :: string?
			),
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
			specializationId = "", -- FP4 rows 39/40: one core per loadout
		})
	end
	session.profile.ActiveLoadoutIndex = slot
	-- FP4 rows 39/40: selecting a loadout also activates ITS specialization.
	local chosen = session.profile.BuildLoadouts[slot]
	local chosenSpec = ""
	if type(chosen) == "table" then
		chosenSpec = TrackSystem.normalizeSpecializationId(chosen.specializationId :: string?)
	end
	session.profile.ActiveSpecialization = chosenSpec
	return true, "ok", { activeSlot = slot, specializationId = chosenSpec }
end

-- FP4 rows 39/40: select the ONE active Rocket Specialization Core for the
-- active loadout ("" clears it). Validated against balance.SPECIALIZATIONS;
-- the choice is stored per-loadout and mirrored to ActiveSpecialization.
function GameCore.handleSelectSpecialization(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.specializationId) ~= "string" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "SelectSpecialization", now) then
		return false, "rate_limited", nil
	end
	local wanted = payload.specializationId :: string
	if wanted ~= "" and balance.SPECIALIZATIONS_BY_ID[wanted] == nil then
		return false, "invalid_specialization", nil
	end
	session.profile.ActiveSpecialization = wanted
	if type(session.profile.BuildLoadouts) ~= "table" then
		session.profile.BuildLoadouts = {}
	end
	local slot = math.floor((session.profile.ActiveLoadoutIndex :: number?) or 1)
	if 1 > slot then
		slot = 1
	end
	while slot > #session.profile.BuildLoadouts do
		table.insert(session.profile.BuildLoadouts, {
			name = "Loadout " .. tostring(#session.profile.BuildLoadouts + 1),
			levels = TrackSystem.defaultLevels(),
			specializationId = "",
		})
	end
	local activeLo = session.profile.BuildLoadouts[slot]
	if type(activeLo) == "table" then
		activeLo.specializationId = wanted
	end
	return true,
		"ok",
		{
			specializationId = wanted,
			activeSlot = slot,
			stats = TrackSystem.computeStats(
				session.profile.TrackLevels,
				wanted,
				math.floor((session.profile.CondemnLevel :: number?) or 0)
			),
		}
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
	if ok then
		table.insert(core.pendingCallouts, {
			kind = "server_record",
			message = string.format(
				"★ %s PRESTIGED TO CONDEMN LV %d (+%d%% RUBBLE)!",
				session.name,
				newLevel,
				math.floor(newLevel * balance.CONDEMN.MULTIPLIER_PER_LEVEL * 100)
			),
			actorUserId = userId,
		})
	end
	return ok,
		reason,
		{
			condemnLevel = newLevel,
			condemnMultiplier = session.profile.CondemnMultiplier,
			condemnAuraId = MetaSystem.getCondemnAuraId(newLevel),
			effectiveTrackCap = TrackSystem.getEffectiveLineMaxLevel("tank_capacity", newLevel),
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

-- Free 1x Daily Contract Reroll (v2.3 Row 87)
function GameCore.handleRerollContract(
	core: CoreState,
	userId: number,
	slotIndex: number,
	now: number,
	utcDate: string
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, newContract = MetaSystem.rerollContract(session.profile, slotIndex, utcDate)
	return ok, reason, { contract = newContract, activeContracts = session.profile.ActiveContracts }
end

-- 7-Day Daily Login Reward Streak claim (v2.3 Row 236)
function GameCore.handleClaimDailyLogin(
	core: CoreState,
	userId: number,
	now: number,
	utcDate: string
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, grant = MetaSystem.claimDailyLogin(session.profile, utcDate)
	return ok, reason, grant
end

-- Equip owned cosmetic (v2.3 Row 80)
function GameCore.handleEquipCosmetic(
	core: CoreState,
	userId: number,
	slot: string,
	cosmeticId: string,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "EquipCosmetic", now) then
		return false, "rate_limited", nil
	end
	local ownedKey = if slot == "skin"
		then "OwnedSkins"
		elseif slot == "trail" then "OwnedTrails"
		elseif slot == "shatter_fx" then "OwnedShatterFX"
		elseif slot == "audio_fx" then "OwnedAudioFX"
		else nil
	local equipKey = if slot == "skin"
		then "EquippedSkin"
		elseif slot == "trail" then "EquippedTrail"
		elseif slot == "shatter_fx" then "EquippedShatterFX"
		elseif slot == "audio_fx" then "EquippedAudioFX"
		else nil
	if ownedKey == nil or equipKey == nil then
		return false, "invalid_slot", nil
	end
	local owned = session.profile[ownedKey]
	if cosmeticId ~= "" and (type(owned) ~= "table" or owned[cosmeticId] ~= true) then
		return false, "not_owned", nil
	end
	session.profile[equipKey] = cosmeticId
	return true, "ok", { slot = slot, cosmeticId = cosmeticId }
end

-- Cleanly abort an active run from flight Settings menu (v2.3 Row 124)
function GameCore.handleAbortRun(core: CoreState, userId: number): boolean
	local session = core.sessions[userId]
	if session == nil or session.activeRun == nil or session.activeRun.ended then
		return false
	end
	RunCore.endRun(session.activeRun, "fuel")
	session.activeRun.awaitingContinue = false
	return true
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

-- FP4 row 47: endgame Rubble sink purchase (Master Cosmetic Crate / Master
-- cosmetics). Rubble only, zero power; validated against balance.ENDGAME_SINKS.
function GameCore.handleBuyRubbleSink(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.sinkId) ~= "string" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "BuyRubbleSink", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, grant = MetaSystem.purchaseEndgameSink(session.profile, payload.sinkId)
	if not ok or grant == nil then
		return false, reason, nil
	end
	return true,
		"ok",
		{
			sinkId = grant.sinkId,
			cosmeticSlot = grant.cosmeticSlot,
			cosmeticId = grant.cosmeticId,
			costRubble = grant.costRubble,
			rubble = session.profile.Rubble,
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
