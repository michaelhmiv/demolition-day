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
local GarageLayout = require("./GarageLayout")
local MetaSystem = require("./MetaSystem")
local CosmeticShop = require("./CosmeticShop")
local Monetization = require("./Monetization")
local RaceCore = require("./RaceCore")
local RaceDepth = require("./RaceDepth")
local RunCore = require("./RunCore")
local TrackSystem = require("./TrackSystem")
local TextSafety = require("./TextSafety")
local Retention = require("./Retention")
local LiveEvents = require("./LiveEvents")
local MobilePerf = require("./MobilePerf")
local SecurityGuards = require("./SecurityGuards") -- FP5 Section 14 anti-exploit guards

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
	-- FP4 row 305: client GRAPHICS LOW echoed in flight intent.
	lowDebrisMode: boolean,
	-- FP4 row 322: client FPS samples echoed in flight intent.
	fpsSamplesCount: number,
	fpsSum: number,
	fpsMin: number,
	lastFps: number,
	raceMatchId: string?,
	raceSpectate: boolean,
	raceInviteFromUserId: number?,
	raceInviteFromName: string?,
	raceInviteMode: string?,
	lastRaceMatchId: string?,
	lastRaceHumanIds: { number }?,
	lastRaceMode: RaceCore.RaceMode?,
	lastRaceKind: RaceCore.RaceKind?,
	lastRaceBotCount: number,
	lastRaceOpenBuilds: boolean,
	alive: boolean,
	notifiedContracts: { [string]: boolean },
	-- FP5 item 332: per-player economy/social token buckets.
	tokenBuckets: { [string]: SecurityGuards.TokenBucket },
}

export type ServerCallout = {
	kind: "core_shatter"
		| "server_record"
		| "frenzy_activated"
		| "server_king"
		| "coop_frenzy"
		| "race_queue"
		| "race_win"
		| "race_emote",
	message: string,
	actorUserId: number,
}

export type GhostWaypoint = {
	t: number,
	x: number,
	y: number,
	z: number,
}

export type RaceQueueEntry = {
	userId: number,
	loanerSpecializationId: string?, -- FP5 item 122: Core pick for equalized races
	mode: RaceCore.RaceMode,
	openBuilds: boolean,
	autoBackfill: boolean,
	raceKind: RaceCore.RaceKind,
	ready: boolean,
	queuedAt: number,
	wantsBots: boolean,
}

export type RacePendingEvent = {
	matchId: string,
	event: RaceCore.RaceStepEvent,
	humanUserIds: { number },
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
	recentBigRuns: { { name: string, distance: number, coresDestroyed: number } },
	raceMatches: { [string]: RaceCore.RaceMatch },
	raceQueues: { [string]: { RaceQueueEntry } },
	rematchConsents: { [string]: { [number]: boolean } },
	nextRaceRunId: number,
	nextRaceMatchSeq: number,
	-- FP5 Section 10 core state: global redeem-code counters (item 248),
	-- today's Daily Course pilots + best distances (item 230).
	redeemGlobalCounts: { [string]: number },
	cotdPilotsDate: string,
	cotdPilotsToday: { [number]: boolean },
	cotdTodayDistances: { [number]: number },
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
	RaceQueue = 0.25,
	RaceReady = 0.1,
	RaceRematch = 0.25,
	RaceEmote = 0.2,
	RaceInvite = 0.25,
	BuyRubbleSink = 0.15,
	SaveLoadout = 0.15,
	RenameLoadout = 0.15,
	RespecTracks = 0.5,
	Condemn = 0.5,
	RedeemCode = 0.25,
	EquipCosmetic = 0.08,
	SpectateTarget = 0.2,
	SettleRun = 0.15,
	StartCosmeticTrial = 0.8,
	TogglePBGhost = 0.1,
}

-- FP5 item 332: economy & social remotes draw from a per-player token
-- bucket on top of the cooldown above. Hot-path flight remotes
-- (FlightIntent/ReportImpact/CollectPickup/SettleRun) keep only their
-- cooldowns + RunCore guards. BUY MAX is one atomic remote, so it
-- costs exactly 1 token however many levels it buys.
local TOKEN_BUCKET_ACTIONS: { [string]: boolean } = {
	StartRun = true,
	UpgradeLine = true,
	SelectLoadout = true,
	SelectSpecialization = true,
	RaceQueue = true,
	RaceReady = true,
	RaceRematch = true,
	RaceEmote = true,
	RaceInvite = true,
	BuyRubbleSink = true,
	SaveLoadout = true,
	RenameLoadout = true,
	RespecTracks = true,
	Condemn = true,
	RedeemCode = true,
	EquipCosmetic = true,
	SpectateTarget = true,
	StartCosmeticTrial = true,
	TogglePBGhost = true,
	ToggleRandomizeCosmetics = true,
	SetWishlist = true,
	ClaimVipDailyBonus = true,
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
		recentBigRuns = {},
		raceMatches = {},
		raceQueues = {},
		rematchConsents = {},
		nextRaceRunId = 100000,
		nextRaceMatchSeq = 0,
		redeemGlobalCounts = {},
		cotdPilotsDate = "",
		cotdPilotsToday = {},
		cotdTodayDistances = {},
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
	-- FP5 item 332: token bucket layer for economy/social actions.
	if TOKEN_BUCKET_ACTIONS[action] == true then
		if session.tokenBuckets == nil then
			session.tokenBuckets = {}
		end
		local bucket = session.tokenBuckets[action]
		if bucket == nil then
			bucket = SecurityGuards.newTokenBucket(now)
			session.tokenBuckets[action] = bucket
		end
		if not SecurityGuards.tryTakeToken(bucket, now, 1) then
			return false
		end
	end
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
		lowDebrisMode = false,
		fpsSamplesCount = 0,
		fpsSum = 0,
		fpsMin = 0,
		lastFps = 0,
		raceMatchId = nil,
		raceSpectate = false,
		raceInviteFromUserId = nil,
		raceInviteFromName = nil,
		raceInviteMode = nil,
		lastRaceMatchId = nil,
		lastRaceHumanIds = nil,
		lastRaceMode = nil,
		lastRaceKind = nil,
		lastRaceBotCount = 0,
		lastRaceOpenBuilds = false,
		alive = true,
		notifiedContracts = {},
		tokenBuckets = {},
	}
	core.sessions[userId] = session
	local pb = (profile.BestDistance :: number?) or 0
	if pb > core.serverBestDistance then
		core.serverBestDistance = pb
	end
	return session
end

local function raceQueueFor(core: CoreState, mode: string): { RaceQueueEntry }
	local queue = core.raceQueues[mode]
	if queue == nil then
		queue = {}
		core.raceQueues[mode] = queue
	end
	return queue
end

local function removeFromRaceQueues(core: CoreState, userId: number)
	for mode, queue in core.raceQueues do
		for idx = #queue, 1, -1 do
			if queue[idx].userId == userId then
				table.remove(queue, idx)
			end
		end
		local _ = mode
	end
end

local function pruneStaleRaceQueue(core: CoreState, mode: string)
	local queue = raceQueueFor(core, mode)
	for idx = #queue, 1, -1 do
		local sess = core.sessions[queue[idx].userId]
		if sess == nil or not sess.alive then
			table.remove(queue, idx)
		end
	end
end

local function raceTargetCount(mode: string): number
	if mode == "duel" then
		return balance.RACES.DUEL_RACERS
	end
	if mode == "team_2v2" then
		return balance.RACES.TEAM_TARGET_RACERS
	end
	return balance.RACES.FFA_TARGET_RACERS
end

local function raceFairPlayTag(openBuilds: boolean): string
	return if openBuilds then "Open Builds - Fair Play" else "Fair Play: Equalized"
end

local function buildRaceStartInfo(
	core: CoreState,
	session: PlayerSession,
	match: RaceCore.RaceMatch
): { [string]: any }
	local _ = core
	local racerList: {
		{
			userId: number,
			name: string,
			isBot: boolean,
			teamId: string,
			laneIndex: number,
			trailColor: { number },
			personality: string,
			rating: number,
		}
	} =
		{}
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer ~= nil then
			table.insert(racerList, {
				userId = racer.userId,
				name = racer.name,
				isBot = racer.isBot,
				teamId = racer.teamId,
				laneIndex = racer.laneIndex,
				trailColor = racer.trailColor,
				personality = racer.personality,
				rating = racer.rating,
			})
		end
	end
	local myRacer = match.racers[session.userId]
	-- FP4 rows 63/73: the race-start morph/levels are the levels this racer
	-- actually flies with (equalized loaner preset in loaner races, garage
	-- levels in open races), not always the profile levels.
	local myLevels: TrackSystem.TrackLevels = if myRacer ~= nil
		then myRacer.levels
		else session.profile.TrackLevels
	return {
		runId = if session.activeRun ~= nil then session.activeRun.runId else 0,
		seed = match.seed,
		courseIndex = session.courseIndex,
		isFirstRun = false,
		isCotD = false,
		isLoaner = if myRacer ~= nil then myRacer.run.isLoaner else false,
		isRace = true,
		raceMode = match.mode,
		raceKind = match.kind,
		openBuilds = match.openBuilds,
		finishDistance = match.finishDistance,
		blitzSeconds = match.blitzSeconds,
		countdownEndsAt = match.countdownEndsAt,
		countdownSeconds = balance.RACES.COUNTDOWN_SECONDS,
		fairPlayTag = raceFairPlayTag(match.openBuilds),
		modePill = "MULTIPLAYER RACE",
		matchId = match.matchId,
		gridLocked = true, -- item 149: roster sealed at T-3s countdown start
		gridFlyoverSeconds = balance.RACES.GRID_FLYOVER_SECONDS,
		racers = racerList,
		trackLevels = myLevels,
		equippedSkin = (session.profile.EquippedSkin :: string?) or "",
		condemnLevel = (session.profile.CondemnLevel :: number?) or 0,
		morph = TrackSystem.computeMorph(myLevels),
		gates = {},
		ghostWaypoints = nil,
	}
end

local function startRaceMatch(
	core: CoreState,
	mode: RaceCore.RaceMode,
	raceKind: RaceCore.RaceKind,
	openBuilds: boolean,
	roster: {
		{
			userId: number,
			name: string,
			levels: TrackSystem.TrackLevels?,
			condemnLevel: number?,
			specializationId: string?,
			isBot: boolean?,
			skill: number?,
			personality: string?,
			loadoutId: string?,
			equippedSkin: string?,
			equippedTrail: string?,
			rating: number?,
		}
	},
	now: number
): { { userId: number, info: { [string]: any } } }
	core.nextSeedCounter += 1
	core.nextRaceMatchSeq += 1
	local seed = (math.floor(now * 1000) + core.nextSeedCounter * 104729 + #roster * 7919)
		% 2147483647
	local courseIndex = 1
	for _, entry in roster do
		if entry.isBot ~= true then
			local sess = core.sessions[entry.userId]
			if sess ~= nil then
				courseIndex = sess.courseIndex
				break
			end
		end
	end
	local matchId = "race_" .. tostring(core.nextRaceMatchSeq) .. "_" .. tostring(seed % 100000)
	local match = RaceCore.createMatch(matchId, mode, openBuilds, seed, courseIndex, roster, now, {
		kind = raceKind,
	})
	core.raceMatches[matchId] = match
	local started: { { userId: number, info: { [string]: any } } } = {}
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer ~= nil and not racer.isBot then
			local sess = core.sessions[uid]
			if sess ~= nil and sess.alive then
				core.nextRaceRunId += 1
				racer.run.runId = core.nextRaceRunId
				sess.runNonce = racer.run.runId
				sess.activeRun = racer.run
				sess.raceMatchId = matchId
				sess.raceSpectate = false
				sess.spectatingUserId = nil
				sess.notifiedContracts = {}
				sess.raceInviteFromUserId = nil
				sess.raceInviteFromName = nil
				sess.raceInviteMode = nil
				table.insert(started, {
					userId = uid,
					info = buildRaceStartInfo(core, sess, match),
				})
			end
		end
	end
	return started
end

local function appendBotRoster(
	roster: {
		{
			userId: number,
			name: string,
			levels: TrackSystem.TrackLevels?,
			condemnLevel: number?,
			specializationId: string?,
			isBot: boolean?,
			skill: number?,
			personality: string?,
			loadoutId: string?,
			equippedSkin: string?,
			equippedTrail: string?,
			rating: number?,
		}
	},
	count: number
)
	local defs = balance.RACES.BOT_DEFS
	local used: { [number]: boolean } = {}
	for _, entry in roster do
		used[entry.userId] = true
	end
	local added = 0
	local idx = 1
	local guard = 0
	while count > added and 12 > guard do
		guard += 1
		local def = defs[((idx - 1) % #defs) + 1]
		idx += 1
		if def ~= nil and not used[def.userId] then
			used[def.userId] = true
			table.insert(roster, {
				userId = def.userId,
				name = def.name,
				isBot = true,
				skill = def.skill,
				personality = def.personality,
				loadoutId = def.loadoutId,
				specializationId = def.specializationId,
			})
			added += 1
		end
	end
end

local function tryStartRaceLobby(
	core: CoreState,
	mode: string,
	now: number,
	allowBackfillNow: boolean
): { { userId: number, info: { [string]: any } } }?
	pruneStaleRaceQueue(core, mode)
	local queue = raceQueueFor(core, mode)
	if #queue == 0 then
		return nil
	end
	local target = raceTargetCount(mode)
	local first = queue[1]
	local humansToTake = math.min(#queue, balance.RACES.MAX_RACERS)
	local botCount = 0
	-- Item 137: 1v1 Head-to-Head Duel. Two queued humans with bots OFF
	-- start instantly as a 2-racer duel; nobody waits for backfill.
	if mode == "duel" and RaceDepth.duelReady(#queue, first.wantsBots) then
		humansToTake = balance.RACES.DUEL_RACERS
		botCount = 0
	elseif mode == "duel" then
		if
			allowBackfillNow
			and first.autoBackfill
			and now - first.queuedAt >= balance.RACES.LOBBY_BACKFILL_SECONDS
		then
			humansToTake = math.min(#queue, balance.RACES.DUEL_RACERS)
			botCount = math.max(0, balance.RACES.DUEL_RACERS - humansToTake)
		else
			return nil
		end
	elseif humansToTake >= target then
		humansToTake = if mode == "team_2v2" then target else math.min(humansToTake, target + 2)
	elseif allowBackfillNow and first.autoBackfill then
		local elapsed = now - first.queuedAt
		if elapsed >= balance.RACES.LOBBY_BACKFILL_SECONDS then
			botCount = target - humansToTake
			if 0 > botCount then
				botCount = 0
			end
		else
			return nil
		end
	else
		return nil
	end
	local roster: {
		{
			userId: number,
			name: string,
			levels: TrackSystem.TrackLevels?,
			condemnLevel: number?,
			specializationId: string?,
			isBot: boolean?,
			skill: number?,
			personality: string?,
			loadoutId: string?,
			equippedSkin: string?,
			equippedTrail: string?,
			rating: number?,
		}
	} =
		{}
	for i = 1, humansToTake do
		local entry = queue[i]
		local sess = core.sessions[entry.userId]
		if sess ~= nil then
			table.insert(roster, {
				userId = entry.userId,
				name = sess.name,
				levels = sess.profile.TrackLevels,
				condemnLevel = math.floor((sess.profile.CondemnLevel :: number?) or 0),
				specializationId = entry.loanerSpecializationId
					or sess.profile.ActiveSpecialization :: string?,
				equippedSkin = (sess.profile.EquippedSkin :: string?) or "",
				equippedTrail = (sess.profile.EquippedTrail :: string?) or "",
				rating = math.floor((sess.profile.RaceRating :: number?) or 1000),
			})
		end
	end
	if botCount > 0 then
		appendBotRoster(roster, botCount)
	end
	local raceMode: RaceCore.RaceMode = if mode == "team_2v2"
		then "team_2v2"
		elseif mode == "duel" then "duel"
		else "ffa"
	local started = startRaceMatch(core, raceMode, first.raceKind, first.openBuilds, roster, now)
	local remaining: { RaceQueueEntry } = {}
	for i = humansToTake + 1, #queue do
		table.insert(remaining, queue[i])
	end
	core.raceQueues[mode] = remaining
	return started
end

function GameCore.getRaceLobbySnapshot(
	core: CoreState,
	userId: number,
	now: number
): { [string]: any }
	local session = core.sessions[userId]
	local snap: { [string]: any } = {
		queued = false,
		inRace = false,
		pendingInvite = nil,
	}
	if session == nil then
		return snap
	end
	local anyQueuedCount = 0
	for _, queueAny in core.raceQueues do
		anyQueuedCount += #queueAny
	end
	snap.anyQueuedCount = anyQueuedCount
	-- Item 142: shareable party code for the Race Lobby modal.
	snap.partyCode = RaceDepth.partyCodeFor(snap.mode or "ffa", userId)
	if session.raceInviteFromUserId ~= nil then
		snap.pendingInvite = {
			fromUserId = session.raceInviteFromUserId,
			fromName = session.raceInviteFromName or "A racer",
			mode = session.raceInviteMode or "ffa",
		}
	end
	if session.raceMatchId ~= nil then
		local match = core.raceMatches[session.raceMatchId]
		if match ~= nil and not match.finished then
			snap.inRace = true
			snap.matchId = match.matchId
			snap.raceMode = match.mode
			snap.raceKind = match.kind
			return snap
		end
	end
	for mode, queue in core.raceQueues do
		for idx, entry in queue do
			if entry.userId == userId then
				local members: { { userId: number, name: string, ready: boolean } } = {}
				for _, qe in queue do
					local qs = core.sessions[qe.userId]
					table.insert(members, {
						userId = qe.userId,
						name = if qs ~= nil then qs.name else "Racer",
						ready = qe.ready,
					})
				end
				local startsIn = balance.RACES.LOBBY_BACKFILL_SECONDS
				if entry.autoBackfill then
					startsIn = math.max(
						0,
						math.ceil(balance.RACES.LOBBY_BACKFILL_SECONDS - (now - queue[1].queuedAt))
					)
				end
				snap.queued = true
				snap.mode = entry.mode
				snap.ready = entry.ready
				snap.autoBackfill = entry.autoBackfill
				snap.openBuilds = entry.openBuilds
				snap.raceKind = entry.raceKind
				snap.position = idx
				snap.queuedCount = #queue
				snap.partyCode = RaceDepth.partyCodeFor(mode, queue[1].userId)
				snap.wantsBots = entry.wantsBots
				snap.duelReady = RaceDepth.duelReady(#queue, entry.wantsBots)
				snap.targetCount = raceTargetCount(mode)
				snap.startsInSeconds = startsIn
				snap.members = members
				return snap
			end
		end
	end
	return snap
end

function GameCore.getRacePadStatus(core: CoreState, now: number): { [string]: any }
	local bestMode = "ffa"
	local bestCount = 0
	local bestFirstAt = now
	local bestBackfill = true
	for mode, queue in core.raceQueues do
		if #queue > bestCount then
			bestMode = mode
			bestCount = #queue
			bestFirstAt = queue[1].queuedAt
			bestBackfill = queue[1].autoBackfill
		end
	end
	local secondsLeft = balance.RACES.LOBBY_BACKFILL_SECONDS
	if bestCount > 0 and bestBackfill then
		secondsLeft =
			math.max(0, math.ceil(balance.RACES.LOBBY_BACKFILL_SECONDS - (now - bestFirstAt)))
	end
	return {
		queuedCount = bestCount,
		targetCount = raceTargetCount(bestMode),
		secondsLeft = secondsLeft,
		mode = bestMode,
		autoBackfill = bestBackfill,
	}
end

function GameCore.getRaceMatchForUser(core: CoreState, userId: number): RaceCore.RaceMatch?
	local session = core.sessions[userId]
	if session == nil or session.raceMatchId == nil then
		return nil
	end
	return core.raceMatches[session.raceMatchId]
end

function GameCore.getRacePendingSettles(core: CoreState): { { userId: number, matchId: string } }
	local pending: { { userId: number, matchId: string } } = {}
	for uid, sess in core.sessions do
		if sess.raceSpectate and sess.raceMatchId ~= nil then
			local match = core.raceMatches[sess.raceMatchId]
			if match ~= nil and match.finished then
				table.insert(pending, { userId = uid, matchId = match.matchId })
			end
		end
	end
	return pending
end

function GameCore.getRaceSpectateState(core: CoreState, userId: number): { [string]: any }?
	local match = GameCore.getRaceMatchForUser(core, userId)
	if match == nil then
		return nil
	end
	local standings = RaceCore.getStandings(match)
	local leader = standings.individual[1]
	local leaderPos: { number } = { 0, 22, 0 }
	local leaderName = "Leader"
	local leaderSpeed = 56
	-- Item 146: a crashed 2v2 racer spectates their TEAMMATE (auto-camera)
	-- instead of the overall leader, so they can cheer the partner home.
	local spectateUserId: number? = nil
	local spectateName: string? = nil
	local isTeammateSpectate = false
	local myRacerSpec = match.racers[userId]
	if match.mode == "team_2v2" and myRacerSpec ~= nil and myRacerSpec.finished then
		for _, uidSpec in match.racerOrder do
			local mate = match.racers[uidSpec]
			if
				mate ~= nil
				and uidSpec ~= userId
				and mate.teamId == myRacerSpec.teamId
				and not mate.finished
			then
				spectateUserId = uidSpec
				spectateName = mate.name
				isTeammateSpectate = true
				break
			end
		end
	end
	local targetRacer = if spectateUserId ~= nil
		then match.racers[spectateUserId :: number]
		else nil
	if targetRacer ~= nil then
		leaderName = targetRacer.name
		leaderPos = targetRacer.run.pos
		leaderSpeed = targetRacer.run.speed
	elseif leader ~= nil then
		local lr = match.racers[leader.userId]
		leaderName = leader.name
		if lr ~= nil then
			leaderPos = lr.run.pos
			leaderSpeed = lr.run.speed
		end
	end
	return {
		matchId = match.matchId,
		isTeammateSpectate = isTeammateSpectate,
		spectateUserId = spectateUserId,
		spectateName = spectateName,
		leaderName = leaderName,
		leaderPos = leaderPos,
		leaderSpeed = leaderSpeed,
		courseIndex = match.courseIndex,
		raceStandings = standings.individual,
		raceTeams = standings.teams,
		raceRivals = RaceCore.buildRivalStates(match, userId),
		finished = match.finished,
	}
end

local function storeLastRaceRoster(session: PlayerSession, match: RaceCore.RaceMatch)
	local humans: { number } = {}
	local botCount = 0
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer ~= nil then
			if racer.isBot then
				botCount += 1
			else
				table.insert(humans, uid)
			end
		end
	end
	session.lastRaceMatchId = match.matchId
	session.lastRaceHumanIds = humans
	session.lastRaceMode = match.mode
	session.lastRaceKind = match.kind
	session.lastRaceBotCount = botCount
	session.lastRaceOpenBuilds = match.openBuilds
end

function GameCore.handleQueueRace(
	core: CoreState,
	userId: number,
	payload: any,
	now: number,
	utcDate: string
): (boolean, string, any)
	local _ = utcDate
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "RaceQueue", now) then
		return false, "rate_limited", nil
	end
	local modeRaw = payload.raceMode
	local botPractice = modeRaw == "bot_practice"
	local mode: RaceCore.RaceMode
	if modeRaw == "team_2v2" then
		mode = "team_2v2"
	elseif modeRaw == "duel" then
		mode = "duel"
	elseif modeRaw == "ffa" or botPractice then
		mode = "ffa"
	else
		return false, "invalid_mode", nil
	end
	local loanerSpecPick: string? = nil
	if payload.loanerSpecializationId ~= nil then
		if type(payload.loanerSpecializationId) ~= "string" then
			return false, "wrong_type", nil
		end
		local normLoaner =
			TrackSystem.normalizeSpecializationId(payload.loanerSpecializationId :: string)
		if normLoaner == "" and payload.loanerSpecializationId ~= "" then
			return false, "invalid_specialization", nil
		end
		loanerSpecPick = normLoaner
	end
	if payload.openBuilds ~= nil and type(payload.openBuilds) ~= "boolean" then
		return false, "wrong_type", nil
	end
	if payload.autoBackfill ~= nil and type(payload.autoBackfill) ~= "boolean" then
		return false, "wrong_type", nil
	end
	if payload.wantsBots ~= nil and type(payload.wantsBots) ~= "boolean" then
		return false, "wrong_type", nil
	end
	local raceKind: RaceCore.RaceKind = "sprint"
	if payload.raceKind ~= nil then
		if payload.raceKind == "sprint" or payload.raceKind == "blitz" then
			raceKind = payload.raceKind
		else
			return false, "invalid_race_kind", nil
		end
	end
	local openBuilds = payload.openBuilds == true
	local autoBackfill = if payload.autoBackfill ~= nil
		then payload.autoBackfill == true
		else botPractice
	-- Item 137: duel hosts who do not want bots queue with wantsBots=false.
	local wantsBots = if payload.wantsBots ~= nil then payload.wantsBots == true else autoBackfill
	if session.raceMatchId ~= nil then
		local existing = core.raceMatches[session.raceMatchId]
		if existing ~= nil and not existing.finished then
			return false, "already_racing", nil
		end
	end
	removeFromRaceQueues(core, userId)
	session.raceInviteFromUserId = nil
	session.raceInviteFromName = nil
	session.raceInviteMode = nil
	if botPractice then
		local roster: {
			{
				userId: number,
				name: string,
				levels: TrackSystem.TrackLevels?,
				condemnLevel: number?,
				specializationId: string?,
				isBot: boolean?,
				skill: number?,
				personality: string?,
				loadoutId: string?,
				equippedSkin: string?,
				equippedTrail: string?,
				rating: number?,
			}
		} =
			{
				{
					userId = userId,
					name = session.name,
					levels = session.profile.TrackLevels,
					condemnLevel = math.floor((session.profile.CondemnLevel :: number?) or 0),
					specializationId = loanerSpecPick
						or session.profile.ActiveSpecialization :: string?,
					equippedSkin = (session.profile.EquippedSkin :: string?) or "",
					equippedTrail = (session.profile.EquippedTrail :: string?) or "",
					rating = math.floor((session.profile.RaceRating :: number?) or 1000),
				},
			}
		appendBotRoster(roster, 3)
		session.profile.TriedRace = true
		local started = startRaceMatch(core, "ffa", raceKind, openBuilds, roster, now)
		return true,
			"ok",
			{
				started = started,
				queued = false,
				lobby = GameCore.getRaceLobbySnapshot(core, userId, now),
			}
	end
	local queue = raceQueueFor(core, mode)
	session.profile.TriedRace = true
	table.insert(
		queue,
		{
			userId = userId,
			mode = mode,
			openBuilds = openBuilds,
			autoBackfill = autoBackfill,
			raceKind = raceKind,
			ready = false,
			queuedAt = now,
			wantsBots = wantsBots,
			loanerSpecializationId = loanerSpecPick,
		} :: RaceQueueEntry
	)
	table.insert(core.pendingCallouts, {
		kind = "race_queue",
		message = string.format("@%s is queuing for a Race! Open RACES -> JOIN.", session.name),
		actorUserId = userId,
	})
	local started = tryStartRaceLobby(core, mode, now, false) or {}
	return true,
		"ok",
		{
			started = started,
			queued = #started == 0,
			lobby = GameCore.getRaceLobbySnapshot(core, userId, now),
		}
end

function GameCore.handleRaceReady(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.ready) ~= "boolean" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "RaceReady", now) then
		return false, "rate_limited", nil
	end
	for _, queue in core.raceQueues do
		for _, entry in queue do
			if entry.userId == userId then
				entry.ready = payload.ready == true
				break
			end
		end
	end
	return true, "ok", { lobby = GameCore.getRaceLobbySnapshot(core, userId, now) }
end

function GameCore.handleInviteRacer(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or not isFiniteNumber(payload.targetUserId) then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "RaceInvite", now) then
		return false, "rate_limited", nil
	end
	local targetId = math.floor(payload.targetUserId)
	if targetId == userId then
		return false, "invalid_target", nil
	end
	local target = core.sessions[targetId]
	if target == nil or not target.alive then
		return false, "invalid_target", nil
	end
	local mode = "ffa"
	if payload.mode == "team_2v2" then
		mode = "team_2v2"
	elseif payload.mode == "duel" then
		mode = "duel"
	end
	target.raceInviteFromUserId = userId
	target.raceInviteFromName = session.name
	target.raceInviteMode = mode
	return true, "ok", { targetUserId = targetId }
end

function GameCore.handleRaceEmote(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.emote) ~= "string" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "RaceEmote", now) then
		return false, "rate_limited", nil
	end
	local valid = false
	for _, emote in balance.RACES.EMOTES do
		if emote == payload.emote then
			valid = true
			break
		end
	end
	if not valid then
		for _, emote in balance.RACES.QUICK_CHAT do
			if emote == payload.emote then
				valid = true
				break
			end
		end
	end
	if not valid then
		return false, "invalid_emote", nil
	end
	if GameCore.getRaceMatchForUser(core, userId) == nil and session.lastRaceMatchId == nil then
		return false, "not_racing", nil
	end
	table.insert(core.pendingCallouts, {
		kind = "race_emote",
		message = string.format("@%s: %s", session.name, payload.emote),
		actorUserId = userId,
	})
	return true, "ok", { emote = payload.emote }
end

function GameCore.tickRaceLobbies(
	core: CoreState,
	now: number
): { { userId: number, info: { [string]: any } } }
	local startedAll: { { userId: number, info: { [string]: any } } } = {}
	for _, mode in { "ffa", "team_2v2", "duel" } do
		local started = tryStartRaceLobby(core, mode, now, true)
		if started ~= nil then
			for _, entry in started do
				table.insert(startedAll, entry)
			end
		end
	end
	return startedAll
end

function GameCore.handleRaceRematch(
	core: CoreState,
	userId: number,
	payload: any,
	now: number,
	utcDate: string
): (boolean, string, any)
	local _ = utcDate
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "RaceRematch", now) then
		return false, "rate_limited", nil
	end
	if session.raceMatchId ~= nil then
		local existing = core.raceMatches[session.raceMatchId]
		if existing ~= nil and not existing.finished then
			return false, "already_racing", nil
		end
	end
	local lastId = session.lastRaceMatchId
	local humanIds = session.lastRaceHumanIds
	if lastId == nil or humanIds == nil or #humanIds == 0 then
		return false, "no_previous_race", nil
	end
	local inRoster = false
	for _, uid in humanIds do
		if uid == userId then
			inRoster = true
			break
		end
	end
	if not inRoster then
		return false, "not_in_previous_race", nil
	end
	local consents = core.rematchConsents[lastId]
	if consents == nil then
		consents = {}
		core.rematchConsents[lastId] = consents
	end
	consents[userId] = true
	local aliveHumans: { number } = {}
	for _, uid in humanIds do
		local other = core.sessions[uid]
		if other ~= nil and other.alive then
			table.insert(aliveHumans, uid)
		end
	end
	local consentCount = 0
	for _, uid in aliveHumans do
		if consents[uid] == true then
			consentCount += 1
		end
	end
	if consentCount >= #aliveHumans then
		local roster: {
			{
				userId: number,
				name: string,
				levels: TrackSystem.TrackLevels?,
				condemnLevel: number?,
				specializationId: string?,
				isBot: boolean?,
				skill: number?,
				personality: string?,
				loadoutId: string?,
				equippedSkin: string?,
				equippedTrail: string?,
				rating: number?,
			}
		} =
			{}
		for _, uid in aliveHumans do
			local other = core.sessions[uid]
			if other ~= nil then
				table.insert(roster, {
					userId = uid,
					name = other.name,
					levels = other.profile.TrackLevels,
					condemnLevel = math.floor((other.profile.CondemnLevel :: number?) or 0),
					specializationId = other.profile.ActiveSpecialization :: string?,
					equippedSkin = (other.profile.EquippedSkin :: string?) or "",
					equippedTrail = (other.profile.EquippedTrail :: string?) or "",
					rating = math.floor((other.profile.RaceRating :: number?) or 1000),
				})
			end
		end
		if session.lastRaceBotCount > 0 then
			appendBotRoster(roster, session.lastRaceBotCount)
		end
		local mode: RaceCore.RaceMode = if session.lastRaceMode == "team_2v2"
			then "team_2v2"
			elseif session.lastRaceMode == "duel" then "duel"
			else "ffa"
		local kind: RaceCore.RaceKind = if session.lastRaceKind == "blitz"
			then "blitz"
			else "sprint"
		local started = startRaceMatch(core, mode, kind, session.lastRaceOpenBuilds, roster, now)
		return true, "ok", { started = started, queued = false, consentCount = consentCount }
	end
	-- FP4 row 79: tell the whole lobby someone consented, so the remaining
	-- racers know to tap REMATCH on their podium (the tapper additionally
	-- gets the targeted RaceQueued payload from GameServer).
	table.insert(core.pendingCallouts, {
		kind = "race_queue",
		message = string.format(
			"REMATCH QUEUED %d/%d - @%s wants another race!",
			consentCount,
			#aliveHumans,
			session.name
		),
		actorUserId = userId,
	})
	return true,
		"ok",
		{ started = {}, queued = true, consentCount = consentCount, needed = #aliveHumans }
end

function GameCore.tickRaceBots(core: CoreState, dt: number, now: number): { RacePendingEvent }
	local drained: { RacePendingEvent } = {}
	local pruneIds: { string } = {}
	for matchId, match in core.raceMatches do
		if not match.finished then
			local events = RaceCore.stepBots(match, dt, now)
			local humans: { number } = {}
			for _, uid in match.racerOrder do
				local racer = match.racers[uid]
				if racer ~= nil and not racer.isBot then
					table.insert(humans, uid)
				end
			end
			for _, ev in events do
				table.insert(drained, { matchId = matchId, event = ev, humanUserIds = humans })
			end
		end
		if match.finished and not match.winAnnounced then
			match.winAnnounced = true
			local podium = RaceCore.buildPodium(match)
			local winnerEntry = podium.entries[1]
			local winnerUserId = 0
			local message = ""
			if match.mode == "team_2v2" then
				local wt = podium.winnerTeamId
				if wt ~= nil then
					message = string.format(
						"%s TEAM WINS the 2v2 Race!",
						if wt == "red" then "RED" else "BLUE"
					)
					for _, uid in match.racerOrder do
						local racer = match.racers[uid]
						if racer ~= nil and racer.teamId == wt then
							winnerUserId = uid
							break
						end
					end
				end
			elseif winnerEntry ~= nil and winnerEntry.score > 0 then
				winnerUserId = winnerEntry.userId
				message = string.format(
					"%s won a %d-Player FFA Race!",
					if winnerEntry.isBot then winnerEntry.name else "@" .. winnerEntry.name,
					#match.racerOrder
				)
			end
			if message ~= "" then
				table.insert(core.pendingCallouts, {
					kind = "race_win",
					message = message,
					actorUserId = winnerUserId,
				})
			end
			for _, uid in match.racerOrder do
				local sess = core.sessions[uid]
				local racer = match.racers[uid]
				if sess ~= nil and racer ~= nil and not racer.isBot then
					storeLastRaceRoster(sess, match)
				end
			end
		end
		if match.finished then
			local finishedAt = match.finishedAt or match.startedAt
			if finishedAt > 0 and now - finishedAt > 900 then
				table.insert(pruneIds, matchId)
			end
		end
	end
	for _, matchId in pruneIds do
		core.raceMatches[matchId] = nil
	end
	return drained
end

function GameCore.removePlayer(core: CoreState, userId: number)
	local session = core.sessions[userId]
	if session == nil then
		return
	end
	session.alive = false
	session.activeRun = nil
	if session.raceMatchId ~= nil then
		local raceMatchLeave = core.raceMatches[session.raceMatchId]
		if raceMatchLeave ~= nil then
			RaceCore.forfeitRacer(raceMatchLeave, userId, 0)
		end
	end
	removeFromRaceQueues(core, userId)
	for _, other in core.sessions do
		if other.raceInviteFromUserId == userId then
			other.raceInviteFromUserId = nil
			other.raceInviteFromName = nil
			other.raceInviteMode = nil
		end
	end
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
): { MetaSystem.HubLeaderEntry }
	local list: { MetaSystem.HubLeaderEntry } = {}
	for uid, sess in core.sessions do
		if uid ~= excludeUserId then
			local pb = (sess.profile.BestDistance :: number?) or 0
			if pb >= 100 then
				-- FP5 item 179: carry the leader's equipped gate style so
				-- their gate wears their theme in your canyon.
				local styleId = if type(sess.profile.EquippedGateStyle) == "string"
					then sess.profile.EquippedGateStyle :: string
					else ""
				table.insert(list, {
					userId = uid,
					name = sess.name,
					bestDistance = pb,
					gateStyleId = if styleId ~= ""
							and CosmeticShop.isOwned(sess.profile, "gate_style", styleId)
						then styleId
						else nil,
				})
			end
		end
	end
	table.sort(list, function(a, b)
		return a.bestDistance > b.bestDistance
	end)
	return list
end

-- FP5 item 230: today's distinct Daily Course pilots + percentile text,
-- tracked per core (server-session scope; names/seeds are global).
function GameCore.cotdPilotsTodayCount(core: CoreState, utcDate: string): number
	if core.cotdPilotsDate ~= utcDate then
		return 0
	end
	local n = 0
	for _ in core.cotdPilotsToday do
		n += 1
	end
	return n
end

function GameCore.cotdPercentileTextFor(core: CoreState, userId: number, utcDate: string): string
	if core.cotdPilotsDate ~= utcDate then
		return "Fly today to set your rank!"
	end
	local distances: { number } = {}
	for _, d in core.cotdTodayDistances do
		table.insert(distances, d)
	end
	local mine = core.cotdTodayDistances[userId] or 0
	return Retention.percentileText(mine, distances)
end

local function noteCotdPilot(core: CoreState, userId: number, utcDate: string)
	if core.cotdPilotsDate ~= utcDate then
		core.cotdPilotsDate = utcDate
		core.cotdPilotsToday = {}
		core.cotdTodayDistances = {}
	end
	core.cotdPilotsToday[userId] = true
	if core.cotdTodayDistances[userId] == nil then
		core.cotdTodayDistances[userId] = 0
	end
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

	removeFromRaceQueues(core, userId)
	session.raceInviteFromUserId = nil
	session.raceInviteFromName = nil
	session.raceInviteMode = nil
	session.inFlightOp = true
	session.spectatingUserId = nil
	session.runNonce += 1
	core.nextSeedCounter += 1

	local seed = if isCotD
		then CanyonGenerator.dailySeedForDate(utcDate)
		else (math.floor(now * 1000) + core.nextSeedCounter * 7919 + userId) % 2147483647
	local isFirstRun = (session.profile.HasCompletedFirstRun ~= true) and not isCotD

	-- FP5 item 186: Randomize-equipped toggle deals a fresh cosmetic look
	-- for this run (owned picks only; zero stat effect by construction).
	if session.profile.RandomizeCosmetics == true then
		CosmeticShop.applyRandomizedEquipped(session.profile, seed)
	end

	-- FP5 item 122: loaner builds (CotD) let the pilot pick which of the 4
	-- Specialization Cores to fly right before launching; the pick rides
	-- payload.loanerSpecializationId and defaults to the active Garage Core.
	local activeSpec =
		TrackSystem.normalizeSpecializationId(session.profile.ActiveSpecialization :: string?)
	if isCotD and payload.loanerSpecializationId ~= nil then
		if type(payload.loanerSpecializationId) ~= "string" then
			return false, "wrong_type", nil
		end
		local wantedLoaner =
			TrackSystem.normalizeSpecializationId(payload.loanerSpecializationId :: string)
		if wantedLoaner == "" and payload.loanerSpecializationId ~= "" then
			return false, "invalid_specialization", nil
		end
		activeSpec = wantedLoaner
	end
	-- FP5 items 230/249: cohort flag + today's pilot seat for the Daily Course.
	if isCotD then
		session.profile.TriedDailyCourse = true
		noteCotdPilot(core, userId, utcDate)
	end
	local run = RunCore.createRun(
		session.runNonce,
		seed,
		session.profile.TrackLevels,
		isFirstRun,
		isCotD,
		activeSpec,
		math.floor((session.profile.CondemnLevel :: number?) or 0), -- FP4 row 41: CONDEMN track caps
		false,
		payload.testFlight == true -- FP5 item 111: Garage TEST FLIGHT flag
	)
	session.activeRun = run
	session.notifiedContracts = {}
	session.fpsSamplesCount = 0
	session.fpsSum = 0
	session.fpsMin = 0
	session.lastFps = 0
	session.inFlightOp = false

	local gates = MetaSystem.buildDistanceGates(
		session.profile,
		GameCore.getHubLeaders(core, userId),
		isCotD,
		if isCotD then 2200 else nil,
		if isCotD then 4800 else nil
	)

	-- FP5 item 232: CotD flies the golden #1 ghost; normal runs fly your
	-- own saved Personal Best ghost while the SHOW PB GHOST toggle is on.
	local activeGhost: { GhostWaypoint }? = nil
	if isCotD and #core.cotdGhostWaypoints > 0 then
		activeGhost = core.cotdGhostWaypoints
	elseif
		not isCotD
		and session.profile.ShowPBGhost == true
		and type(session.profile.PBGhostWaypoints) == "table"
		and #(session.profile.PBGhostWaypoints :: { any }) >= 2
	then
		activeGhost = session.profile.PBGhostWaypoints :: { GhostWaypoint }
	end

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
			equippedTrail = (session.profile.EquippedTrail :: string?) or "",
			equippedShatterFX = (session.profile.EquippedShatterFX :: string?) or "",
			equippedAudioFX = (session.profile.EquippedAudioFX :: string?) or "",
			-- FP5 items 176/177/179: decal, wreck style and gate style ride
			-- the run-start payload so client + gates render the loadout.
			equippedDecal = (session.profile.EquippedDecal :: string?) or "",
			equippedWreckStyle = (session.profile.EquippedWreckStyle :: string?) or "",
			equippedGateStyle = (session.profile.EquippedGateStyle :: string?) or "",
			equippedLaunchPad = (session.profile.EquippedLaunchPad :: string?) or "",
			condemnLevel = (session.profile.CondemnLevel :: number?) or 0,
			condemnAuraId = MetaSystem.getCondemnAuraId(
				math.floor((session.profile.CondemnLevel :: number?) or 0)
			),
			effectiveTrackCap = TrackSystem.getEffectiveLineMaxLevel(
				"tank_capacity",
				math.floor((session.profile.CondemnLevel :: number?) or 0)
			),
			morph = TrackSystem.computeMorph(
				session.profile.TrackLevels,
				math.floor((session.profile.CondemnLevel :: number?) or 0)
			),
			isTestFlight = run.isTestFlight == true,
			-- FP5 item 230: Daily Course event presentation.
			cotdEventName = if isCotD then Retention.dailyCourseName(utcDate, seed) else "",
			cotdPilotsToday = if isCotD then GameCore.cotdPilotsTodayCount(core, utcDate) else 0,
			cotdPercentileText = if isCotD
				then GameCore.cotdPercentileTextFor(core, userId, utcDate)
				else "",
			showPBGhost = session.profile.ShowPBGhost == true,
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
	-- FP5 item 254: quantized buffer packets (18 Hz int8) decode here;
	-- legacy table payloads stay accepted for abuse-matrix calls.
	if type(payload) == "buffer" then
		local decoded = MobilePerf.decodeIntent(payload)
		if decoded == nil then
			return false, "wrong_type", nil
		end
		payload = decoded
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
	if payload.lowDebris ~= nil and type(payload.lowDebris) ~= "boolean" then
		return false, "wrong_type", nil
	end
	if type(payload.lowDebris) == "boolean" then
		session.lowDebrisMode = payload.lowDebris == true
	end
	-- FP4 row 322: optional client FPS sample (stress-test instrumentation).
	-- Invalid values are ignored (never reject flight) so a bogus field can
	-- never break steering; valid samples feed the perf window stats.
	if isFiniteNumber(payload.fps) then
		local fpsSample = payload.fps :: number
		if fpsSample >= 1 and 240 >= fpsSample then
			session.fpsSamplesCount += 1
			session.fpsSum += fpsSample
			session.lastFps = fpsSample
			if session.fpsMin == 0 or session.fpsMin > fpsSample then
				session.fpsMin = fpsSample
			end
		end
	end
	if not checkBurst(session, "FlightIntent", now) then
		return false, "rate_limited", nil
	end

	local run = session.activeRun
	if run == nil then
		return false, "no_active_run", nil
	end

	-- FP4 Section 3: shared-course race state for this session (nil solo).
	local raceMatch: RaceCore.RaceMatch? = nil
	if session.raceMatchId ~= nil then
		raceMatch = core.raceMatches[session.raceMatchId]
	end
	local raceClaimEvents: { RaceCore.RaceStepEvent } = {}
	local raceOrbClaims: { { orbId: string, kind: string, applied: number } } = {}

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

	local inRaceCountdown = raceMatch ~= nil and not RaceCore.isLive(raceMatch, now)
	local fuelBeforeStep = run.fuel
	if isTerminalRedelivery or inRaceCountdown then
		run.stepEvents = {
			impacts = {},
			pickups = {},
			wallBounce = nil,
			updraftEntered = false,
			chainDropped = false,
		}
	else
		-- FP5 item 331: clamp every client vector before RunCore sees it
		-- (NaN/Inf already rejected above; this bounds finite extremes).
		RunCore.step(run, dt, SecurityGuards.clampIntent(payload))
	end
	if run.ended then
		run.terminalTickDelivered = true
	end

	-- FP4 Section 3: reconcile this tick's breaks/pickups/orbs/finish against
	-- the shared race course (first-hit claims rows 64-66, finish row 67).
	if raceMatch ~= nil and not isTerminalRedelivery and not inRaceCountdown then
		local rm = raceMatch :: RaceCore.RaceMatch
		RaceCore.checkBlitzExpiry(rm, now)
		raceClaimEvents = RaceCore.reconcileStepImpacts(rm, userId, now)
		for _, pk in run.stepEvents.pickups do
			RaceCore.markPickupClaimed(rm, userId, pk.segmentIndex, pk.id)
		end
		raceOrbClaims = RaceCore.tryClaimNearbyWreckOrbs(rm, userId, now)
		RaceCore.checkFinish(rm, userId, now)
		local myRacer = rm.racers[userId]
		if run.ended and (myRacer == nil or not myRacer.finished) then
			RaceCore.noteRacerEnded(rm, userId, now)
		end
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
				elseif metric == "steel_broken" then
					delta = run.steelBroken
				elseif metric == "parts_broken" then
					delta = run.partsBroken
				elseif metric == "depots_destroyed" then
					delta = run.depotsDestroyed
				elseif metric == "water_towers_destroyed" then
					delta = run.waterTowersDestroyed
				elseif metric == "domino_collapses" then
					delta = run.dominoes
				elseif metric == "ricochets_performed" then
					delta = run.ricochetsPerformed
				elseif metric == "sky_rings_flown" then
					delta = run.skyBonusesCollected
				elseif metric == "fuel_cells_grabbed" then
					delta = run.fuelCellsGrabbed
				elseif metric == "shield_cells_grabbed" then
					delta = run.shieldCellsGrabbed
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

	-- Record lightweight (~2.5 samples/sec) ghost waypoints: CotD golden
	-- ghost (Row 22) and, with SHOW PB GHOST on, your PB ghost (item 232).
	if run.isCotD or (not run.isRace and session.profile.ShowPBGhost == true) then
		local pts = (run :: any).ghostRecording :: { GhostWaypoint }?
		if pts == nil then
			pts = table.create(600)
			local ghostHost = run :: any
			ghostHost.ghostRecording = pts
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

	local raceStandingsNow: any = nil
	local raceTeamsNow: any = nil
	local raceRivalsNow: any = nil
	local raceGapNow: any = nil
	local raceProgressNow: any = nil
	local raceModeNow: any = nil
	local raceKindNow: any = nil
	local raceFinishNow: any = nil
	local raceBlitzNow: any = nil
	local fairPlayNow: any = nil
	local myTeamNow: string? = nil
	local raceCountdownNow = 0
	local raceLiveNow = true
	local raceSpectateNow = false
	-- FP5 items 130/131/132/133: drafting, rival pip, leader crown, blitz clock.
	local raceDraftingNow: any = nil
	local racePipNow: any = nil
	local raceCrownNow: any = nil
	local raceBlitzLeftNow: any = nil
	local raceHeartbeatNow = false
	if raceMatch ~= nil then
		local rmNow = raceMatch :: RaceCore.RaceMatch
		local standingsNow = RaceCore.getStandings(rmNow)
		raceStandingsNow = standingsNow.individual
		raceTeamsNow = standingsNow.teams
		raceRivalsNow = RaceCore.buildRivalStates(rmNow, userId)
		raceGapNow = RaceCore.computeGapToLeader(rmNow, userId)
		raceProgressNow = RaceCore.progressFractions(rmNow)
		raceModeNow = rmNow.mode
		raceKindNow = rmNow.kind
		raceFinishNow = rmNow.finishDistance
		raceBlitzNow = rmNow.blitzSeconds
		fairPlayNow = raceFairPlayTag(rmNow.openBuilds)
		raceCountdownNow = RaceCore.countdownRemaining(rmNow, now)
		raceLiveNow = RaceCore.isLive(rmNow, now)
		raceDraftingNow = RaceCore.draftingStateFor(rmNow, userId)
		-- Item 131: drafting refunds 5% of this tick's fuel burn.
		local draftNow = raceDraftingNow
		if draftNow ~= nil and draftNow.active and not run.ended and not inRaceCountdown then
			local burnedNow = math.max(0, fuelBeforeStep - run.fuel)
			run.fuel =
				math.min(run.maxFuel, run.fuel + burnedNow * balance.RACES.DRAFTING_EFFICIENCY)
		end
		racePipNow = RaceCore.rivalPipFor(rmNow, userId)
		raceCrownNow = RaceCore.crownUserIdFor(rmNow)
		if rmNow.kind == "blitz" then
			raceBlitzLeftNow = math.max(0, rmNow.blitzSeconds - (now - rmNow.startedAt))
			raceHeartbeatNow = RaceDepth.blitzHeartbeatActive(rmNow.kind, raceBlitzLeftNow)
		end
		raceSpectateNow = run.ended and not rmNow.finished
		local myRacerNow = rmNow.racers[userId]
		if myRacerNow ~= nil then
			myTeamNow = myRacerNow.teamId
		end
	end

	-- FP5 items 17/20/21/22/24: reticle HUD telemetry (PB score, next
	-- gate distance, core-lock range, updraft + ablative flags).
	local pbScoreNow = if type(session.profile.BestScore) == "number"
		then session.profile.BestScore
		else 0
	local pbDistNow = if type(session.profile.BestDistance) == "number"
		then session.profile.BestDistance
		else 0
	local nextGateMetersNow = 0
	if pbDistNow > run.distance then
		nextGateMetersNow = pbDistNow - run.distance
	end
	if nextRivalAhead ~= nil and (nextGateMetersNow == 0 or nextGateMetersNow > nextRivalAhead) then
		nextGateMetersNow = nextRivalAhead
	end
	local coreLockDistanceNow = 0
	if run.coreLockTargetPos ~= nil then
		coreLockDistanceNow = math.abs(run.pos[3] - run.coreLockTargetPos[3])
	end
	local liveScoreNow = math.floor(run.damageDealt + run.distance * 2 + 0.5)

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
			fpsAvg = if session.fpsSamplesCount > 0
				then session.fpsSum / session.fpsSamplesCount
				else 0,
			fpsMin = session.fpsMin,
			lastFps = session.lastFps,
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
			-- FP5 item 205: bubble telemetry for the client shield ring.
			invulnerableSecondsLeft = math.max(0, run.postRefuelInvulnerableUntil - run.elapsed),
			refuelSweepsCleared = run.refuelSweepsCleared,
			ablativeAvailable = run.ablativeAvailable and run.stats.behaviors.hull_ablative == true,
			ablativeEquipped = run.stats.behaviors.hull_ablative == true,
			coreLockUnlocked = run.stats.behaviors.guidance_core_lock == true,
			coreLockDistance = coreLockDistanceNow,
			inUpdraft = run.inUpdraft == true,
			personalBestScore = pbScoreNow,
			liveScore = liveScoreNow,
			nextGateMeters = nextGateMetersNow,
			-- FP4 Section 8 rows 227/228/240: client audio/camera feel telemetry.
			throttle = run.throttleCurrent or 1.0,
			airBrakeActive = run.airBrakeActive == true,
			-- FP5 Section 2 flight-mechanics telemetry for client feel.
			airBrakeCharge = run.airBrakeCharge,
			airBrakeChargeRatio = run.airBrakeCharge
				/ balance.FLIGHT_MECHANICS.AIR_BRAKE_CAPACITOR_SECONDS,
			airBrakeOverheatedRemaining = run.airBrakeOverheatedRemaining,
			-- FP5 item 326: authoritative capacitor telemetry for the HUD.
			airBrakeRechargeRate = run.airBrakeRechargeRate,
			airBrakeOverheatUntil = run.airBrakeOverheatUntil,
			airBrakeUsageSeconds = run.airBrakeUsageSeconds,
			airBrakeOverheatCount = run.overheatCount,
			bankingActive = run.bankingUntil > run.elapsed,
			launchBoostActive = run.launchBoostRemaining > 0,
			slingshotActive = run.slingshotRemaining > 0,
			groundEffectActive = run.groundEffectActive == true,
			stallBuffetActive = run.stallBuffetActive == true,
			diveMomentumActive = run.diveMomentumActive == true,
			afterburnerUnlocked = run.stats.behaviors.engine_afterburner == true,
			-- FP5 items 104/108: Thermal Surge ribbons + Vectored fin telemetry.
			thermalSurgeActive = run.thermalSurgeRemaining > 0,
			thermalSurgeRemaining = run.thermalSurgeRemaining,
			thermalSurgeUnlocked = run.stats.behaviors.engine_thermal_surge == true,
			vectoredUnlocked = run.stats.behaviors.guidance_vectored == true,
			frenzyActive = Monetization.isFrenzyActive(core.frenzy, now),
			-- Row 119: live timer for the flight frenzy mini-pill. activeUntil is
			-- epoch-based (os.time at purchase/co-op), so derive from os.time.
			frenzySecondsLeft = if core.frenzy.activeUntil > 0
				then math.clamp(core.frenzy.activeUntil - os.time(), 0, 86400)
				else 0,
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
			modePill = CurrencyFormat.modePillLabel(run.isCotD, run.isLoaner, run.isRace),
			isRace = run.isRace == true,
			raceMode = raceModeNow,
			raceKind = raceKindNow,
			finishDistance = raceFinishNow,
			blitzSeconds = raceBlitzNow,
			fairPlayTag = fairPlayNow,
			myTeamId = myTeamNow,
			raceCountdown = raceCountdownNow,
			raceLive = raceLiveNow,
			raceStandings = raceStandingsNow,
			raceTeams = raceTeamsNow,
			raceRivals = raceRivalsNow,
			gapToLeader = raceGapNow,
			raceProgress = raceProgressNow,
			raceClaimEvents = raceClaimEvents,
			raceOrbClaims = raceOrbClaims,
			draftingActive = if raceDraftingNow ~= nil then raceDraftingNow.active else false,
			draftingLeaderName = if raceDraftingNow ~= nil then raceDraftingNow.leaderName else nil,
			draftingLeaderUserId = if raceDraftingNow ~= nil
				then raceDraftingNow.leaderUserId
				else nil,
			draftingGapStuds = if raceDraftingNow ~= nil then raceDraftingNow.gapStuds else 0,
			draftingEfficiency = balance.RACES.DRAFTING_EFFICIENCY,
			raceRivalPip = racePipNow,
			raceLeaderUserId = raceCrownNow,
			raceBlitzSecondsLeft = raceBlitzLeftNow,
			raceHeartbeatActive = raceHeartbeatNow,
			raceGridLocked = if raceMatch ~= nil
				then RaceCore.isGridLocked(raceMatch, now)
				else false,
			spectateRemaining = raceSpectateNow,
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
	-- FP5 item 329: segment/part claim shape + range vs the deterministic
	-- segment table window (RunCore re-checks duplicates and hit rate).
	local curSegImp329 = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local rangeOk329, rangeReason329 = SecurityGuards.validateImpactClaim(
		math.floor(payload.segmentIndex :: number),
		payload.partId :: string,
		curSegImp329,
		run.highestSegmentGenerated
	)
	if not rangeOk329 then
		return false, rangeReason329, nil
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

	-- FP4 Section 3: reconcile explicit impact reports against shared claims.
	local raceClaimEventsImp: { RaceCore.RaceStepEvent } = {}
	local raceMatchImp: RaceCore.RaceMatch? = nil
	if session.raceMatchId ~= nil then
		raceMatchImp = core.raceMatches[session.raceMatchId]
	end
	if raceMatchImp ~= nil then
		local rmImp = raceMatchImp :: RaceCore.RaceMatch
		-- Item 128: explicit-impact core cracks feed the Team Combo window.
		if type(outcome.crackedChanges) == "table" then
			for _, crackImp in outcome.crackedChanges do
				RaceCore.noteCoreCrack(
					rmImp,
					userId,
					math.floor(payload.segmentIndex),
					crackImp.partId,
					now
				)
			end
		end
		local brokenIds = outcome.newlyBrokenIds
		local shareImp = outcome.effectiveScoreDamage / math.max(1, #brokenIds)
		local segIdxImp = math.floor(payload.segmentIndex)
		local claimRacerImp = rmImp.racers[userId]
		for _, partId in brokenIds do
			local claimedImp, pointsImp, _rubbleImp, orbImp, bonusImp =
				RaceCore.reconcileBreak(rmImp, userId, segIdxImp, partId, shareImp, now)
			if claimedImp and pointsImp > 0 then
				local segImp = RaceCore.ensureMatchSegment(rmImp, segIdxImp)
				local posImp: { number } = run.pos
				local isCoreImp = false
				local matImp = outcome.materialId
				for _, specImp in segImp.parts do
					if specImp.id == partId then
						posImp = specImp.position
						isCoreImp = specImp.isCore or specImp.kind == "core"
						matImp = specImp.materialId
						break
					end
				end
				table.insert(raceClaimEventsImp, {
					kind = "claim",
					userId = userId,
					byName = session.name,
					isBot = false,
					segmentIndex = segIdxImp,
					partId = partId,
					pos = posImp,
					isCore = isCoreImp,
					materialId = matImp,
					points = pointsImp,
					orbId = if orbImp ~= nil then orbImp.id else nil,
					orbKind = if orbImp ~= nil then orbImp.kind else nil,
					teamId = if claimRacerImp ~= nil then claimRacerImp.teamId else nil,
					trailColor = if claimRacerImp ~= nil then claimRacerImp.trailColor else nil,
					firstBlood = if bonusImp ~= nil then bonusImp.firstBlood else false,
					teamCombo = if bonusImp ~= nil then bonusImp.teamCombo else false,
					teamComboBonus = if bonusImp ~= nil then bonusImp.teamComboBonus else 0,
				})
			end
		end
		RaceCore.checkFinish(rmImp, userId, now)
		local racerImp = rmImp.racers[userId]
		if run.ended and (racerImp == nil or not racerImp.finished) then
			RaceCore.noteRacerEnded(rmImp, userId, now)
		end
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
			modePill = CurrencyFormat.modePillLabel(run.isCotD, run.isLoaner, run.isRace),
			isRace = run.isRace == true,
			raceClaimEvents = raceClaimEventsImp,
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
	if session.raceMatchId ~= nil then
		local rmPk = core.raceMatches[session.raceMatchId]
		if rmPk ~= nil then
			local segIdxPk = segHint
			if segIdxPk == nil then
				for sIdxPk, segPk in rmPk.segments do
					for _, slotPk in segPk.pickups do
						if slotPk.id == payload.pickupId then
							segIdxPk = sIdxPk
							break
						end
					end
					if segIdxPk ~= nil then
						break
					end
				end
			end
			if segIdxPk ~= nil then
				-- FP5 item 328: race pickup claims validate against the
				-- server-known rocket position + magnet window too.
				local raceSegPk = rmPk.segments[segIdxPk :: number]
				local raceSlotPosPk: { number }? = nil
				if raceSegPk ~= nil then
					for _, slotRacePk in raceSegPk.pickups do
						if slotRacePk.id == payload.pickupId then
							raceSlotPosPk = slotRacePk.position
							break
						end
					end
				end
				if raceSlotPosPk ~= nil then
					local curSegPk =
						math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
					local claimOkPk, claimReasonPk = SecurityGuards.validatePickupClaim(
						run.pos,
						raceSlotPosPk :: { number },
						run.stats.magnetRadius,
						segIdxPk :: number,
						curSegPk
					)
					if not claimOkPk then
						return false, claimReasonPk, nil
					end
				end
				local okPk, kindPk, appliedPk =
					RaceCore.claimPickup(rmPk, userId, segIdxPk :: number, payload.pickupId)
				return okPk,
					kindPk,
					{
						kind = kindPk,
						applied = appliedPk,
						fuel = run.fuel,
						integrity = run.integrity,
						isRace = true,
					}
			end
		end
	end
	-- FP5 item 328: validate every client pickup claim against the
	-- server-known rocket position, magnet radius + tolerance (hard cap
	-- 40 studs), and the despawn plane before RunCore.collectPickup.
	do
		local foundPos328: { number }? = nil
		local foundSeg328: number? = nil
		local function scanSeg328(segIdx328: number)
			local seg328 = run.segments[segIdx328]
			if seg328 ~= nil then
				for _, slot328 in seg328.pickups do
					if slot328.id == payload.pickupId then
						foundPos328 = slot328.position
						foundSeg328 = segIdx328
						break
					end
				end
			end
		end
		if segHint ~= nil then
			scanSeg328(segHint :: number)
		end
		if foundPos328 == nil then
			for segIdxAll328, _segAll328 in run.segments do
				scanSeg328(segIdxAll328)
				if foundPos328 ~= nil then
					break
				end
			end
		end
		if foundPos328 ~= nil and foundSeg328 ~= nil then
			local curSeg328 =
				math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
			local claimOk328, claimReason328 = SecurityGuards.validatePickupClaim(
				run.pos,
				foundPos328 :: { number },
				run.stats.magnetRadius,
				foundSeg328 :: number,
				curSeg328
			)
			if not claimOk328 then
				return false, claimReason328, nil
			end
		end
	end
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

	-- FP4 Section 3 (row 74): a finished racer spectates the remaining field
	-- instead of settling early, unless they force-leave (LEAVE TO HUB) or
	-- abort. The server settles them when the match finishes.
	local raceMatchSettle: RaceCore.RaceMatch? = nil
	if session.raceMatchId ~= nil then
		raceMatchSettle = core.raceMatches[session.raceMatchId]
	end
	local racePodiumSettle: any = nil
	local racePlacementBonusSettle = 0
	local raceStreakBonusSettle = 0
	if
		raceMatchSettle ~= nil
		and not raceMatchSettle.finished
		and payload.forceSettle ~= true
		and payload.abort ~= true
	then
		local rmGuard = raceMatchSettle :: RaceCore.RaceMatch
		local othersActive = false
		for _, uidGuard in rmGuard.racerOrder do
			if uidGuard ~= userId then
				local otherGuard = rmGuard.racers[uidGuard]
				if otherGuard ~= nil and not otherGuard.finished then
					othersActive = true
					break
				end
			end
		end
		if othersActive then
			session.raceSpectate = true
			local standingsGuard = RaceCore.getStandings(rmGuard)
			return true,
				"spectate_remaining",
				{
					spectateRemaining = true,
					matchId = rmGuard.matchId,
					raceStandings = standingsGuard.individual,
					raceTeams = standingsGuard.teams,
					raceRivals = RaceCore.buildRivalStates(rmGuard, userId),
					leaderName = if #standingsGuard.individual > 0
						then standingsGuard.individual[1].name
						else nil,
				}
		end
	end

	local condemnMult = (session.profile.CondemnMultiplier :: number?) or 1.0
	local has2x = Monetization.hasActive2xRubble(session.profile, now)
	local hasFrenzy = Monetization.isFrenzyActive(core.frenzy, now)
	local hasFriendBonus = payload.hasFriendBonus == true
	-- FP5 item 347: verified group members (GroupPerkClaimed is only set
	-- through the server-verified claim path) bank +10% Rubble.
	local hasGroupBonus = session.profile.GroupPerkClaimed == true
	local summary =
		RunCore.settleRun(run, condemnMult, has2x, hasFrenzy, hasFriendBonus, hasGroupBonus)
	if summary == nil then
		return false, "already_settled", nil
	end
	-- FP5 item 232: pre-settle PB anchors the PB-ghost save below.
	local prevBestBeforeSettle = math.floor((session.profile.BestDistance :: number?) or 0)
	-- FP5 item 241: an enabled live event (e.g. Weekend 2x Rubble) scales
	-- the settled payout once, before MetaSystem credits the ledger.
	local liveEventMult = LiveEvents.rubbleMultiplierForDate(utcDate)
	if liveEventMult > 1 then
		summary.finalRubble = math.floor(summary.finalRubble * liveEventMult + 0.5)
		summary.liveEventMultiplier = liveEventMult
	end
	-- FP5 item 236: flying a settle during a Server Frenzy earns the hero flag.
	if hasFrenzy then
		session.profile.FrenzyHeroEarned = true
	end

	if raceMatchSettle ~= nil then
		local rmSettle = raceMatchSettle :: RaceCore.RaceMatch
		local myRacerSettle = rmSettle.racers[userId]
		if myRacerSettle ~= nil and not myRacerSettle.finished then
			RaceCore.noteRacerEnded(rmSettle, userId, now)
		end
		racePodiumSettle = RaceCore.buildPodium(rmSettle, userId)
		racePlacementBonusSettle = racePodiumSettle.myPlacementBonus
		raceStreakBonusSettle = MetaSystem.computeRaceStreakBonus(
			session.profile,
			RaceCore.lobbyKey(rmSettle),
			summary.finalRubble
		)
		summary.finalRubble += racePlacementBonusSettle + raceStreakBonusSettle
		summary.racePlacementBonus = racePlacementBonusSettle
		summary.raceStreakBonus = raceStreakBonusSettle
		local raceWonSettle = RaceCore.isRaceWin(rmSettle, userId)
		if raceWonSettle then
			session.profile.RacesWon = math.floor((session.profile.RacesWon :: number?) or 0) + 1
			-- FP5 item 187: Race Ace mastery grants the moment wins land.
			CosmeticShop.evaluateMasterySkins(session.profile)
			-- Item 148: Weekly Race Wins board counter (Monday week key).
			local winWeek = RaceDepth.weekKeyForDate(utcDate)
			if session.profile.WeeklyRaceWinsWeek ~= winWeek then
				session.profile.WeeklyRaceWinsWeek = winWeek
				session.profile.WeeklyRaceWins = 0
			end
			session.profile.WeeklyRaceWins = math.floor(
				(session.profile.WeeklyRaceWins :: number?) or 0
			) + 1
		end
		-- Item 141: Race Rating moves on every race finish (podium bonus).
		local myRankSettle = racePodiumSettle.myRank or 0
		session.profile.RaceRating = RaceDepth.clampRating(
			math.floor((session.profile.RaceRating :: number?) or 1000)
				+ RaceDepth.ratingDeltaForRank(myRankSettle, #rmSettle.racerOrder, raceWonSettle)
		)
		summary.raceRating = session.profile.RaceRating
		session.profile.RacesFinished = math.floor((session.profile.RacesFinished :: number?) or 0)
			+ 1
	end
	local metaResult = MetaSystem.applyRunSummary(session.profile, summary, utcDate)
	-- FP5 item 232: a new-PB normal run with a recording saves it as the
	-- Personal Best ghost for the next SHOW PB GHOST run.
	if
		not summary.isCotD
		and summary.isRace ~= true
		and not summary.nonQualifying
		and summary.distance > prevBestBeforeSettle
		and session.profile.ShowPBGhost == true
	then
		local recordedGhost = (run :: any).ghostRecording :: { GhostWaypoint }?
		if recordedGhost ~= nil and #recordedGhost >= 2 then
			local copyGhost: { GhostWaypoint } = {}
			for _, wp in recordedGhost do
				table.insert(copyGhost, { t = wp.t, x = wp.x, y = wp.y, z = wp.z })
			end
			session.profile.PBGhostWaypoints = copyGhost
			session.profile.PBGhostBestDistance = math.floor(summary.distance)
		end
	end
	-- FP5 item 230: feed today's percentile table with the CotD settle.
	if summary.isCotD then
		if core.cotdPilotsDate ~= utcDate then
			core.cotdPilotsDate = utcDate
			core.cotdPilotsToday = {}
			core.cotdTodayDistances = {}
		end
		core.cotdTodayDistances[userId] = metaResult.cotdBestDistanceToday
	end
	-- FP4 row 211: a claimed cosmetic trial covers exactly this one settled
	-- run; consume it (restoring the pre-trial equip) exactly once here.
	local cosmeticTrialConsumed = CosmeticShop.consumeTrialAfterRun(session.profile)
	-- FP4 row 87: the daily race contract advances on race settlement (its
	-- stored reward pays exactly once, folded into this settle response).
	local allContractCompletions = metaResult.contractCompletions
	if raceMatchSettle ~= nil then
		local raceComps = MetaSystem.applyRaceToContracts(session.profile)
		for _, compRace in raceComps do
			table.insert(allContractCompletions, compRace)
		end
		storeLastRaceRoster(session, raceMatchSettle :: RaceCore.RaceMatch)
		session.raceMatchId = nil
		session.raceSpectate = false
	end
	-- FP4 row 53: fold the FIRST WIN OF THE DAY bonus into the settled total
	-- so the Run Complete odometer, the 2x-This-Run bonus lock, telemetry,
	-- and the profile ledger all quote the same final number. (MetaSystem
	-- already credited original + bonus to the profile.)
	if metaResult.firstWinBonusRubble > 0 then
		summary.finalRubble += metaResult.firstWinBonusRubble
	end
	session.lastRunSummary = summary
	session.lastRunId = summary.runId

	-- FP5 item 170: Recent Big Runs ticker fed by notable settled runs.
	if (not summary.nonQualifying) and summary.distance >= 1000 then
		table.insert(core.recentBigRuns, {
			name = session.name,
			distance = math.floor(summary.distance),
			coresDestroyed = math.floor(summary.coresDestroyed or 0),
		})
		while #core.recentBigRuns > 8 do
			table.remove(core.recentBigRuns, 1)
		end
	end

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
			offer2xThisRun = if raceMatchSettle ~= nil then false else metaResult.offer2xThisRun,
			-- FP5 item 201: Run Complete surfaces the Starter Pack popup
			-- exactly once, on the Run 3 settle.
			starterPackPopup = metaResult.starterPackPopup == true and raceMatchSettle == nil,
			-- Fix Pass 4 rows 9/10: bonus locked to the final post-multiplier
			-- total so the button and the TOTAL RUBBLE line always agree.
			doubleThisRunBonusRubble = CurrencyFormat.computeDoubleThisRunBonus(
				summary.finalRubble
			),
			doubleThisRunPriceRobux = balance.MONETIZATION.prod_2x_this_run.priceRobux,
			isCotD = summary.isCotD,
			isLoaner = summary.isCotD,
			modePill = CurrencyFormat.modePillLabel(summary.isCotD, summary.isCotD),
			contractCompletions = allContractCompletions,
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
			groupBonusMult = if hasGroupBonus then balance.PAYOUT.GROUP_BONUS_MULT else 1.0,
			groupBonusPercent = if hasGroupBonus
				then math.floor((balance.PAYOUT.GROUP_BONUS_MULT - 1.0) * 100 + 0.5)
				else 0,
			groupBonusActive = hasGroupBonus,
			cosmeticTrialConsumed = cosmeticTrialConsumed,
			isRace = summary.isRace == true,
			racePodium = racePodiumSettle,
			racePlacementBonus = racePlacementBonusSettle,
			raceStreakBonus = raceStreakBonusSettle,
			raceRating = summary.raceRating,
			-- FP5 Section 10 settle extras (items 228/231/236/241/246).
			cotdMedalReward = metaResult.cotdMedalReward,
			cotdStreakDays = metaResult.cotdStreakDays,
			cotdEventName = if summary.isCotD
				then Retention.dailyCourseName(utcDate, summary.seed)
				else "",
			weeklyMegaCompleted = metaResult.weeklyMegaCompleted == true,
			weeklyMegaReward = metaResult.weeklyMegaReward or 0,
			weeklyMegaCosmeticId = metaResult.weeklyMegaCosmeticId,
			newBadges = metaResult.newBadges,
			liveEventMultiplier = summary.liveEventMultiplier or 1.0,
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

	-- FP4 row 176: BUY +5 arrives as buyCount (1..5, finite int). A malformed
	-- buyCount is rejected outright; BUY MAX (buyMax) still wins when set.
	local buyCount: number? = nil
	if payload.buyCount ~= nil then
		if not isFiniteNumber(payload.buyCount) then
			return false, "wrong_type", nil
		end
		local bc = math.floor(payload.buyCount :: number)
		if bc < 1 or bc > GarageLayout.BUY_STEP then
			return false, "invalid_buy_count", nil
		end
		buyCount = bc
	end

	session.inFlightOp = true
	local ok: boolean
	local reason: string
	local cost: number
	local levelsBought = 1
	if payload.buyMax == true then
		ok, reason, cost, levelsBought =
			TrackSystem.tryUpgradeLineMax(session.profile, payload.lineId)
	elseif buyCount ~= nil then
		ok, reason, cost, levelsBought =
			TrackSystem.tryUpgradeLineCount(session.profile, payload.lineId, buyCount :: number)
	else
		ok, reason, cost = TrackSystem.tryUpgradeLine(session.profile, payload.lineId)
	end
	session.inFlightOp = false
	if not ok then
		return false, reason, { cost = cost }
	end
	-- FP5 items 236/249: first-upgrade cohort flag + badge sweep.
	session.profile.FirstUpgradeBought = true
	local upgradeBadges = MetaSystem.evaluateRetentionBadges(session.profile)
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
			newBadges = upgradeBadges,
		}
end

-- FP4 row 181: snapshot the live build (track levels + active core +
-- equipped cosmetics) into a loadout record. Only an explicit snapshot
-- (SAVE, or the auto-save when switching away) sets savedLevels, so a
-- fresh BUILD slot never wipes the live build when tapped.
local function snapshotBuildIntoLoadout(profile: { [string]: any }, lo: { [string]: any })
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	if type(profile.TrackLevels) == "table" then
		lo.levels = TrackSystem.cloneLevels(profile.TrackLevels, condemnLevel)
	end
	lo.specializationId =
		TrackSystem.normalizeSpecializationId(profile.ActiveSpecialization :: string?)
	local skin = profile.EquippedSkin
	if type(skin) == "string" then
		lo.equippedSkin = skin
	end
	local trail = profile.EquippedTrail
	if type(trail) == "string" then
		lo.equippedTrail = trail
	end
	local fx = profile.EquippedShatterFX
	if type(fx) == "string" then
		lo.equippedShatterFX = fx
	end
	local audio = profile.EquippedAudioFX
	if type(audio) == "string" then
		lo.equippedAudioFX = audio
	end
	lo.savedLevels = true
end

local function ensureLoadoutSlot(profile: { [string]: any }, slot: number): { [string]: any }?
	if type(profile.BuildLoadouts) ~= "table" then
		profile.BuildLoadouts = {}
	end
	local list = profile.BuildLoadouts :: { { [string]: any } }
	while #list < slot do
		table.insert(list, {
			name = "Loadout " .. tostring(#list + 1),
			levels = TrackSystem.defaultLevels(),
			specializationId = "",
		})
	end
	local lo = list[slot]
	if type(lo) ~= "table" then
		lo = {
			name = "Loadout " .. tostring(slot),
			levels = TrackSystem.defaultLevels(),
			specializationId = "",
		}
		list[slot] = lo
	end
	return lo
end

-- FP4 row 181: apply a saved loadout's equipped cosmetics — only ids the
-- player actually owns (or "" for stock) are ever applied; a loadout can
-- never mint cosmetics the profile does not have.
local function applyLoadoutCosmetics(profile: { [string]: any }, lo: { [string]: any })
	local pairsToApply: { { string } } = {
		{ "equippedSkin", "EquippedSkin", "OwnedSkins" },
		{ "equippedTrail", "EquippedTrail", "OwnedTrails" },
		{ "equippedShatterFX", "EquippedShatterFX", "OwnedShatterFX" },
		{ "equippedAudioFX", "EquippedAudioFX", "OwnedAudioFX" },
	}
	for _, triple in pairsToApply do
		local v = lo[triple[1]]
		if type(v) == "string" then
			local owned = profile[triple[3]]
			if v == "" or (type(owned) == "table" and owned[v] == true) then
				profile[triple[2]] = v
			end
		end
	end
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
	local profile = session.profile
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local outgoing = math.floor((profile.ActiveLoadoutIndex :: number?) or 1)
	if outgoing < 1 or outgoing > maxSlots then
		outgoing = 1
	end
	-- FP4 row 181: switching away first auto-saves the live build into the
	-- outgoing slot, so per-loadout track presets round-trip losslessly.
	if slot ~= outgoing then
		local outgoingLo = ensureLoadoutSlot(profile, outgoing)
		if outgoingLo ~= nil then
			snapshotBuildIntoLoadout(profile, outgoingLo)
		end
	end
	profile.ActiveLoadoutIndex = slot
	local chosen = ensureLoadoutSlot(profile, slot)
	if chosen == nil then
		return false, "invalid_slot", nil
	end
	-- FP4 row 181: a SAVED preset applies its track levels + core + cosmetics.
	local chosenLo = chosen :: { [string]: any }
	if chosenLo.savedLevels == true and type(chosenLo.levels) == "table" then
		profile.TrackLevels = TrackSystem.cloneLevels(chosenLo.levels, condemnLevel)
	end
	-- FP4 rows 39/40: selecting a loadout also activates ITS specialization.
	local chosenSpec = TrackSystem.normalizeSpecializationId(chosenLo.specializationId :: string?)
	profile.ActiveSpecialization = chosenSpec
	applyLoadoutCosmetics(profile, chosenLo)
	return true,
		"ok",
		{
			activeSlot = slot,
			specializationId = chosenSpec,
			loadout = chosenLo,
			morph = TrackSystem.computeMorph(
				if type(profile.TrackLevels) == "table"
					then profile.TrackLevels
					else TrackSystem.defaultLevels()
			),
			stats = TrackSystem.computeStats(
				if type(profile.TrackLevels) == "table"
					then profile.TrackLevels
					else TrackSystem.defaultLevels(),
				chosenSpec,
				condemnLevel
			),
		}
end

-- FP4 row 181: SAVE BUILD — snapshot the live levels/core/cosmetics into
-- the chosen (default: active) loadout slot.
function GameCore.handleSaveLoadout(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if payload ~= nil and type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "SaveLoadout", now) then
		return false, "rate_limited", nil
	end
	local profile = session.profile
	local maxSlots = TrackSystem.getMaxLoadoutSlots(profile.OwnsExtraLoadouts == true)
	local slot = math.floor((profile.ActiveLoadoutIndex :: number?) or 1)
	if type(payload) == "table" and payload.slotIndex ~= nil then
		if not isFiniteNumber(payload.slotIndex) then
			return false, "wrong_type", nil
		end
		slot = math.floor(payload.slotIndex :: number)
	end
	if slot < 1 or slot > maxSlots then
		return false, "invalid_slot", nil
	end
	local lo = ensureLoadoutSlot(profile, slot)
	if lo == nil then
		return false, "invalid_slot", nil
	end
	snapshotBuildIntoLoadout(profile, lo)
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local levels = if type(profile.TrackLevels) == "table"
		then profile.TrackLevels
		else TrackSystem.defaultLevels()
	return true,
		"ok",
		{
			activeSlot = slot,
			loadout = lo,
			morph = TrackSystem.computeMorph(levels),
			stats = TrackSystem.computeStats(
				levels,
				profile.ActiveSpecialization :: string?,
				condemnLevel
			),
		}
end

-- FP4 row 181: 1-tap RENAME / ICON picker. Names pass the filter-safe
-- GarageLayout sanitizer (charset + 18-char cap); icons must come from
-- the shared picker list.
function GameCore.handleRenameLoadout(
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
	if not checkBurst(session, "RenameLoadout", now) then
		return false, "rate_limited", nil
	end
	local profile = session.profile
	local maxSlots = TrackSystem.getMaxLoadoutSlots(profile.OwnsExtraLoadouts == true)
	local slot = math.floor((profile.ActiveLoadoutIndex :: number?) or 1)
	if payload.slotIndex ~= nil then
		if not isFiniteNumber(payload.slotIndex) then
			return false, "wrong_type", nil
		end
		slot = math.floor(payload.slotIndex :: number)
	end
	if slot < 1 or slot > maxSlots then
		return false, "invalid_slot", nil
	end
	local hasName = payload.name ~= nil
	local hasIcon = payload.icon ~= nil
	if not hasName and not hasIcon then
		return false, "nothing_to_rename", nil
	end
	local cleanName = ""
	if hasName then
		-- FP4 row 321: pure TextSafety gate (link block + charset) runs here;
		-- the engine TextService:FilterStringAsync pass runs in GameServer.
		local safeOk = TextSafety.filterUserText(payload.name)
		if not safeOk then
			return false, "invalid_name", nil
		end
		cleanName = GarageLayout.sanitizeLoadoutName(payload.name)
		if cleanName == "" then
			return false, "invalid_name", nil
		end
	end
	if hasIcon and not GarageLayout.isValidLoadoutIcon(payload.icon) then
		return false, "invalid_icon", nil
	end
	local lo = ensureLoadoutSlot(profile, slot)
	if lo == nil then
		return false, "invalid_slot", nil
	end
	if hasName then
		lo.name = cleanName
	end
	if hasIcon then
		lo.icon = payload.icon
	end
	return true, "ok", { activeSlot = slot, loadout = lo }
end

-- FP4 row 187: Garage RESET / RESPEC — refund invested Rubble minus the
-- small GARAGE_RESPEC fee and zero the four tracks atomically.
function GameCore.handleRespecTracks(
	core: CoreState,
	userId: number,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "RespecTracks", now) then
		return false, "rate_limited", nil
	end
	local profile = session.profile
	local ok, reason, refund, fee, invested = TrackSystem.tryRespec(profile)
	if not ok then
		return false, reason, { refund = refund, fee = fee, invested = invested }
	end
	if type(profile.BuildLoadouts) == "table" then
		for _, lo in profile.BuildLoadouts do
			if type(lo) == "table" then
				lo.levels = TrackSystem.defaultLevels()
				lo.savedLevels = false
			end
		end
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	return true,
		"ok",
		{
			refund = refund,
			fee = fee,
			invested = invested,
			rubble = profile.Rubble,
			morph = TrackSystem.computeMorph(profile.TrackLevels),
			stats = TrackSystem.computeStats(
				profile.TrackLevels,
				profile.ActiveSpecialization :: string?,
				condemnLevel
			),
		}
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
	local rawWanted = payload.specializationId :: string
	-- FP5 item 101: Battering/Interceptor aliases normalize to canonical ids.
	local wanted = TrackSystem.normalizeSpecializationId(rawWanted)
	if rawWanted ~= "" and wanted == "" then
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
			-- FP5 item 221: offer the 1-time celebration bundle at Lv1 only.
			offerFirstCondemnBundle = newLevel >= 1
				and session.profile.FirstCondemnBundleClaimed ~= true,
			firstCondemnBundlePriceRobux = balance.MONETIZATION.prod_first_condemn_bundle.priceRobux,
			effectiveTrackCap = TrackSystem.getEffectiveLineMaxLevel("tank_capacity", newLevel),
			newBadges = if ok then MetaSystem.evaluateRetentionBadges(session.profile) else {},
		}
end

function GameCore.handleRedeemCode(
	core: CoreState,
	userId: number,
	payload: any,
	now: number,
	utcDate: string?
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
	local ok, reason, rubble =
		MetaSystem.tryRedeemCode(session.profile, payload.code, utcDate, core.redeemGlobalCounts)
	-- FP5 item 248 guard: a wrong-type code must never crash the handler.
	local codeDef: any = nil
	if type(payload.code) == "string" then
		codeDef =
			balance.REDEEM_CODES[string.upper((string.gsub(payload.code :: string, "%s+", "")))]
	end
	return ok,
		reason,
		{
			rubbleGranted = rubble,
			rubble = session.profile.Rubble,
			cosmeticSlot = if codeDef ~= nil then codeDef.cosmeticSlot else nil,
			cosmeticId = if codeDef ~= nil then codeDef.cosmeticId else nil,
		}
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
	-- FP5 items 176-179: all eight cosmetic slots equip through the one
	-- CosmeticShop owned/equipped key mapping (style only, never stats).
	local ownedKey = CosmeticShop.ownedKeyForSlot(slot)
	local equipKey = CosmeticShop.equipKeyForSlot(slot)
	if ownedKey == nil or equipKey == nil then
		return false, "invalid_slot", nil
	end
	local owned = session.profile[ownedKey]
	if cosmeticId ~= "" and (type(owned) ~= "table" or owned[cosmeticId] ~= true) then
		return false, "not_owned", nil
	end
	session.profile[equipKey] = cosmeticId
	-- FP4 row 181: the equipped cosmetic also lands on the active loadout
	-- preset, so BUILD slots remember their Skin/Trail/FX/Horn picks.
	local loField = if slot == "skin"
		then "equippedSkin"
		elseif slot == "trail" then "equippedTrail"
		elseif slot == "shatter_fx" then "equippedShatterFX"
		elseif slot == "audio_fx" then "equippedAudioFX"
		else nil
	if loField ~= nil and type(session.profile.BuildLoadouts) == "table" then
		local activeIdx = math.floor((session.profile.ActiveLoadoutIndex :: number?) or 1)
		local activeLo = session.profile.BuildLoadouts[activeIdx]
		if type(activeLo) == "table" then
			activeLo[loField] = cosmeticId
		end
	end
	return true, "ok", { slot = slot, cosmeticId = cosmeticId }
end

-- FP5 item 186: Randomize-equipped toggle (needs 5+ owned skins/trails
-- to enable; disabling is always allowed).
function GameCore.handleToggleRandomizeCosmetics(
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
	if not checkBurst(session, "ToggleRandomizeCosmetics", now) then
		return false, "rate_limited", nil
	end
	local enabled = session.profile.RandomizeCosmetics == true
	if payload.enabled ~= nil then
		if type(payload.enabled) ~= "boolean" then
			return false, "wrong_type", nil
		end
		enabled = payload.enabled :: boolean
	else
		enabled = not enabled
	end
	if enabled and not CosmeticShop.canRandomizeCosmetics(session.profile) then
		return false, "need_5_skins_or_trails", nil
	end
	session.profile.RandomizeCosmetics = enabled
	return true, "ok", { randomizeCosmetics = enabled }
end

-- FP5 item 199: Wishlist pin (catalog cosmetic or mastery skin id).
function GameCore.handleSetWishlist(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.itemId) ~= "string" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "SetWishlist", now) then
		return false, "rate_limited", nil
	end
	local ok, reason = CosmeticShop.setWishlistItem(session.profile, payload.itemId :: string)
	if not ok then
		return false, reason, nil
	end
	return true, "ok", { wishlistItemId = session.profile.WishlistItemId }
end

-- FP5 item 194: VIP daily bonus chest (once per UTC day, VIP owners).
function GameCore.handleClaimVipDailyBonus(
	core: CoreState,
	userId: number,
	now: number,
	utcDate: string
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "ClaimVipDailyBonus", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, amount = CosmeticShop.claimVipDailyBonus(session.profile, utcDate)
	return ok, reason, { rubbleGranted = amount }
end

-- FP4 row 211: TRY BEFORE YOU BUY. Claims the once-per-day free trial of a
-- featured pedestal cosmetic: the equip slot is swapped to the trial
-- cosmetic for exactly the next settled run (consumed in handleSettleRun).
-- Ownership is never granted and Rubble/Robux are never charged.
function GameCore.handleStartCosmeticTrial(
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
	if type(payload) ~= "table" or type(payload.itemId) ~= "string" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "StartCosmeticTrial", now) then
		return false, "rate_limited", nil
	end
	local item = balance.MONETIZATION[payload.itemId]
	if item == nil then
		return false, "unknown_item", nil
	end
	local featuredIds: { string } = {}
	for _, feat in Monetization.getFeaturedPedestalItems(utcDate) do
		table.insert(featuredIds, feat.id)
	end
	local ok, reason = CosmeticShop.claimTrial(session.profile, item, utcDate, featuredIds)
	if not ok then
		return false, reason, nil
	end
	return true,
		"ok",
		{
			itemId = item.id,
			slot = item.cosmeticSlot,
			cosmeticId = item.cosmeticId,
			trialDate = utcDate,
		}
end

-- Cleanly abort an active run from flight Settings menu (v2.3 Row 124)
function GameCore.handleAbortRun(core: CoreState, userId: number, now: number?): boolean
	local session = core.sessions[userId]
	if session == nil or session.activeRun == nil or session.activeRun.ended then
		return false
	end
	if session.raceMatchId ~= nil then
		local abortMatch = core.raceMatches[session.raceMatchId]
		if abortMatch ~= nil then
			RaceCore.forfeitRacer(
				abortMatch,
				userId,
				if type(now) == "number" then now :: number else 0
			)
		end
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

-- FP5 item 213: apply a Marketplace-verified Game Pass to the live
-- session profile. The caller (GameServer) only invokes this after
-- UserOwnsGamePassAsync confirms ownership, so a client claim alone can
-- never mint a pass. Returns whether the flag was newly applied.
function GameCore.applyOwnedGamePass(
	core: CoreState,
	userId: number,
	itemId: string
): (boolean, string)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session"
	end
	local item = balance.MONETIZATION[itemId]
	if item == nil or item.kind ~= "gamepass" then
		return false, "not_a_gamepass"
	end
	local field: string? = nil
	if itemId == "pass_2x_rubble" then
		field = "Owns2xRubble"
	elseif itemId == "pass_vip" then
		field = "OwnsVIP"
	elseif itemId == "pass_extra_loadouts" then
		field = "OwnsExtraLoadouts"
	end
	if field == nil then
		return false, "unknown_pass"
	end
	local profileField = field :: string
	if session.profile[profileField] == true then
		return false, "already_owned"
	end
	session.profile[profileField] = true
	return true, "ok"
end

-- FP5 item 208: hub thank-you for the Frenzy buyer. Once per thanker per
-- activation; pays the buyer balance.SERVER_FRENZY.THANK_RUBBLE (+10 RBL).
function GameCore.handleThankFrenzyBuyer(
	core: CoreState,
	thankerUserId: number,
	now: number
): (boolean, string, any)
	local session = core.sessions[thankerUserId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not Monetization.isFrenzyActive(core.frenzy, now) then
		return false, "frenzy_not_active", nil
	end
	local buyerUserId = core.frenzy.activatedByUserId
	if buyerUserId == nil or buyerUserId == thankerUserId then
		return false, "no_buyer_to_thank", nil
	end
	local buyerSession = core.sessions[buyerUserId]
	if buyerSession == nil then
		return false, "buyer_offline", nil
	end
	if type(core.frenzy.thankedByUserIds) ~= "table" then
		core.frenzy.thankedByUserIds = {}
	end
	if core.frenzy.thankedByUserIds[thankerUserId] == true then
		return false, "already_thanked", nil
	end
	core.frenzy.thankedByUserIds[thankerUserId] = true
	local amount = balance.SERVER_FRENZY.THANK_RUBBLE
	buyerSession.profile.Rubble = math.floor((buyerSession.profile.Rubble or 0) + amount)
	buyerSession.profile.LifetimeRubbleEarned =
		math.floor((buyerSession.profile.LifetimeRubbleEarned or 0) + amount)
	return true,
		"ok",
		{
			buyerUserId = buyerUserId,
			buyerName = buyerSession.name,
			thankerName = session.name,
			rubbleGranted = amount,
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

-- FP5 item 232: SHOW PB GHOST toggle (Settings). Both directions are
-- always allowed; with no saved ghost yet, enabling simply shows nothing
-- until the next new-PB run records one.
function GameCore.handleTogglePBGhost(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local _ = core
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "TogglePBGhost", now) then
		return false, "rate_limited", nil
	end
	local enabled = session.profile.ShowPBGhost == true
	if payload.enabled ~= nil then
		if type(payload.enabled) ~= "boolean" then
			return false, "wrong_type", nil
		end
		enabled = payload.enabled :: boolean
	else
		enabled = not enabled
	end
	session.profile.ShowPBGhost = enabled
	return true, "ok", { showPBGhost = enabled }
end

-- FP5 item 235: What's New gift claim (once per version bump).
function GameCore.handleClaimWhatsNewGift(
	core: CoreState,
	userId: number,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, rubble = MetaSystem.claimWhatsNewGift(session.profile)
	return ok, reason, { rubbleGranted = rubble, rubble = session.profile.Rubble }
end

-- FP5 item 237: Group Member Perk claim. GameServer verifies membership
-- with GetRankInGroup and passes the verdict in payload.isGroupMember;
-- the raw client payload never reaches this handler.
function GameCore.handleClaimGroupPerk(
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
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason = MetaSystem.claimGroupPerk(session.profile, payload.isGroupMember == true)
	return ok,
		reason,
		{ decalId = balance.RETENTION_FP5.GROUP_PERK.DECAL_ID, rubble = session.profile.Rubble }
end

return GameCore
