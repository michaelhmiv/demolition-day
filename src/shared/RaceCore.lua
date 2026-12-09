--!strict
--[[
	RaceCore — Shared-Course Multiplayer Races (Rows 26-30, 55).

	- Party & Hub Race Pad queue: FFA (2-6 racers) and 2v2 Team Demolition (Row 26).
	- Build Mode Toggle: Equalized Loaner Builds default; Party host may toggle Open Builds (Row 26).
	- First-Hit Shared Destruction Claim: one authoritative course map per match; first racer to
	  destroy a panel/Core claims points & Rubble; trailing racers pay 0 and fly cleanly through (Row 27).
	- Per-Player Instanced Fuel & Shield Pickups: claims tracked per UserId (zero starvation),
	  plus 8s per-player wreck refill orbs at destroyed Fuel Tankers / Shield Depots (Row 28).
	- Non-colliding racers with color-coded trails, rank nameplates, and Live Standings Pill (Row 29).
	- Placement Bonuses + strict Emergency Refuel (Continue) rejection in all Races (Row 30).
]]

local balance = require("./balance")
local CanyonGenerator = require("./CanyonGenerator")
local DamageModel = require("./DamageModel")
local RunCore = require("./RunCore")
local TrackSystem = require("./TrackSystem")

local RaceCore = {}

export type RaceMode = "ffa" | "team_2v2"

export type WreckOrb = {
	id: string,
	kind: "fuel" | "shield",
	pos: { number },
	expiresAt: number,
	claimedBy: { [number]: boolean },
}

export type RacerEntry = {
	userId: number,
	name: string,
	teamId: string, -- "red" | "blue" for 2v2, "solo_<uid>" for FFA
	trailColor: { number },
	run: RunCore.RunState,
	score: number,
	rubbleEarned: number,
	finished: boolean,
}

export type RaceMatch = {
	matchId: string,
	mode: RaceMode,
	openBuilds: boolean,
	seed: number,
	courseIndex: number,
	startedAt: number,
	racers: { [number]: RacerEntry },
	racerOrder: { number },
	segments: { [number]: CanyonGenerator.SegmentPlan },
	-- First-hit authoritative destruction map: "segIdx:partId" -> winner userId
	claimedParts: { [string]: number },
	-- Per-player instanced pickup claims: "segIdx:pickupId" -> { [userId]: true }
	pickupClaims: { [string]: { [number]: boolean } },
	-- Per-player wreck refill orbs (~8s lifetime) spawned from broken Tankers / Shield Depots
	wreckOrbs: { [string]: WreckOrb },
	finished: boolean,
}

export type PartyState = {
	partyId: string,
	hostUserId: number,
	members: { number },
	openBuilds: boolean,
	maxSize: number,
}

local FFA_COLORS: { { number } } = {
	{ 246, 118, 24 }, -- Orange
	{ 36, 198, 255 }, -- Cyan
	{ 34, 196, 94 }, -- Green
	{ 252, 212, 44 }, -- Gold
	{ 152, 56, 238 }, -- Purple
	{ 232, 46, 62 }, -- Red
}

local TEAM_COLORS: { [string]: { number } } = {
	red = { 232, 46, 62 },
	blue = { 38, 122, 244 },
}

RaceCore.PLACEMENT_BONUS_FFA = { 150, 90, 45 }
RaceCore.WINNING_TEAM_BONUS_2V2 = 120
RaceCore.WRECK_ORB_LIFETIME = 8.0

function RaceCore.createParty(hostUserId: number): PartyState
	return {
		partyId = "party_" .. tostring(hostUserId),
		hostUserId = hostUserId,
		members = { hostUserId },
		openBuilds = false, -- quick-match default: Equalized Loaner Builds (Row 26)
		maxSize = 6,
	}
end

function RaceCore.joinParty(party: PartyState, userId: number): (boolean, string)
	for _, uid in party.members do
		if uid == userId then
			return true, "already_in_party"
		end
	end
	if #party.members >= party.maxSize then
		return false, "party_full"
	end
	table.insert(party.members, userId)
	return true, "ok"
end

function RaceCore.setPartyOpenBuilds(
	party: PartyState,
	actorUserId: number,
	openBuilds: boolean
): (boolean, string)
	if actorUserId ~= party.hostUserId then
		return false, "not_host"
	end
	party.openBuilds = openBuilds
	return true, "ok"
end

function RaceCore.createMatch(
	matchId: string,
	mode: RaceMode,
	openBuilds: boolean,
	seed: number,
	courseIndex: number,
	players: {
		{
			userId: number,
			name: string,
			levels: TrackSystem.TrackLevels?,
			condemnLevel: number?,
		}
	},
	now: number
): RaceMatch
	local match: RaceMatch = {
		matchId = matchId,
		mode = mode,
		openBuilds = openBuilds,
		seed = seed,
		courseIndex = courseIndex,
		startedAt = now,
		racers = {},
		racerOrder = {},
		segments = {},
		claimedParts = {},
		pickupClaims = {},
		wreckOrbs = {},
		finished = false,
	}

	-- Pre-generate shared authoritative segments (1..10) on one seeded master course
	for segIdx = 1, 10 do
		match.segments[segIdx] = CanyonGenerator.generateSegment(seed, segIdx, false)
	end

	local loanerLevels = TrackSystem.getPresetBuild("cotd_loaner")
	for idx, p in players do
		local teamId = if mode == "team_2v2"
			then (if (idx % 2) == 1 then "red" else "blue")
			else ("solo_" .. tostring(p.userId))
		local trailColor = if mode == "team_2v2"
			then TEAM_COLORS[teamId]
			else FFA_COLORS[((idx - 1) % #FFA_COLORS) + 1]
		local useLoaner = not openBuilds or p.levels == nil
		local effectiveLevels = if openBuilds and p.levels ~= nil then p.levels else loanerLevels

		local run =
			RunCore.createRun(idx, seed, effectiveLevels, false, useLoaner, nil, p.condemnLevel)
		-- Share the exact same authoritative segments map
		run.segments = match.segments

		match.racers[p.userId] = {
			userId = p.userId,
			name = p.name,
			teamId = teamId,
			trailColor = trailColor,
			run = run,
			score = 0,
			rubbleEarned = 0,
			finished = false,
		}
		table.insert(match.racerOrder, p.userId)
	end

	return match
end

-- First-Hit Shared Destruction Claim (Row 27):
-- First racer to break a panel/Core claims points & Rubble; second racer gets 0.
-- If the broken part is a Fuel Tanker or Shield Depot, spawns an 8s per-player wreck refill orb (Row 28).
function RaceCore.claimPartBreak(
	match: RaceMatch,
	userId: number,
	segmentIndex: number,
	partId: string,
	now: number
): (boolean, number, number, WreckOrb?)
	local racer = match.racers[userId]
	if racer == nil then
		return false, 0, 0, nil
	end
	local key = string.format("%d:%s", segmentIndex, partId)
	if match.claimedParts[key] ~= nil then
		-- Already broken & claimed by another racer -> pay 0, fly cleanly through (Row 27)
		return false, 0, 0, nil
	end

	local seg = match.segments[segmentIndex]
	if seg == nil then
		seg = CanyonGenerator.generateSegment(match.seed, segmentIndex, false)
		match.segments[segmentIndex] = seg
	end

	local targetPart: DamageModel.FieldPartSpec? = nil
	for _, p in seg.parts do
		if p.id == partId then
			targetPart = p
			break
		end
	end
	if targetPart == nil then
		return false, 0, 0, nil
	end

	-- Authoritatively mark broken & claimed
	match.claimedParts[key] = userId

	local basePts = if targetPart.isCore
		then 250
		elseif targetPart.kind == "tanker" or targetPart.kind == "depot" then 140
		elseif targetPart.kind == "explosive" then 160
		else math.max(25, math.floor(targetPart.maxHealth * 2))

	local rubble = math.max(5, math.floor(basePts * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE + 0.5))
	racer.score += basePts
	racer.rubbleEarned += rubble
	racer.run.damageDealt += basePts

	-- Spawn glowing 8s per-player refill orb at Fuel Tanker / Shield Depot wreck site (Row 28)
	local spawnedOrb: WreckOrb? = nil
	if targetPart.kind == "tanker" or targetPart.kind == "depot" then
		local orbId = "orb_" .. key
		local orbKind: "fuel" | "shield" = if targetPart.kind == "tanker" then "fuel" else "shield"
		local orb: WreckOrb = {
			id = orbId,
			kind = orbKind,
			pos = { targetPart.position[1], targetPart.position[2], targetPart.position[3] },
			expiresAt = now + RaceCore.WRECK_ORB_LIFETIME,
			claimedBy = {},
		}
		match.wreckOrbs[orbId] = orb
		spawnedOrb = orb
	end

	return true, basePts, rubble, spawnedOrb
end

-- Per-Player Instanced Fuel & Shield Pickups (Zero Starvation — Row 28):
-- Tracks claims per UserId so Player 1 grabbing Fuel Slot 1 never removes it for Player 2.
function RaceCore.claimPickup(
	match: RaceMatch,
	userId: number,
	segmentIndex: number,
	pickupId: string
): (boolean, string, number)
	local racer = match.racers[userId]
	if racer == nil then
		return false, "no_racer", 0
	end
	local seg = match.segments[segmentIndex]
	if seg == nil then
		return false, "no_segment", 0
	end
	local slot: CanyonGenerator.PickupSlotSpec? = nil
	for _, s in seg.pickups do
		if s.id == pickupId and s.kind ~= "empty" then
			slot = s
			break
		end
	end
	if slot == nil then
		return false, "no_pickup", 0
	end

	local key = string.format("%d:%s", segmentIndex, pickupId)
	local claims = match.pickupClaims[key]
	if claims == nil then
		claims = {}
		match.pickupClaims[key] = claims
	end
	if claims[userId] == true then
		return false, "already_claimed_by_user", 0
	end

	-- Mark claimed ONLY for this UserId; slot stays available for all other racers!
	claims[userId] = true
	local run = racer.run
	local applied = 0
	if slot.kind == "fuel" then
		local before = run.fuel
		run.fuel = math.min(run.maxFuel, run.fuel + slot.value)
		applied = run.fuel - before
	elseif slot.kind == "shield" then
		local before = run.integrity
		run.integrity = math.min(run.maxIntegrity, run.integrity + slot.value)
		applied = run.integrity - before
	else
		applied = slot.value
		racer.score += applied * 4
		racer.rubbleEarned += applied
	end
	return true, slot.kind, applied
end

-- Per-Player Wreck Refill Orb claim (~8s lifetime — Row 28)
function RaceCore.claimWreckOrb(
	match: RaceMatch,
	userId: number,
	orbId: string,
	now: number
): (boolean, string, number)
	local racer = match.racers[userId]
	local orb = match.wreckOrbs[orbId]
	if racer == nil or orb == nil then
		return false, "invalid", 0
	end
	if now > orb.expiresAt then
		match.wreckOrbs[orbId] = nil
		return false, "expired", 0
	end
	if orb.claimedBy[userId] == true then
		return false, "already_claimed_by_user", 0
	end
	orb.claimedBy[userId] = true
	local run = racer.run
	if orb.kind == "fuel" then
		local before = run.fuel
		run.fuel = math.min(run.maxFuel, run.fuel + run.maxFuel * 0.30)
		return true, "fuel", run.fuel - before
	else
		local before = run.integrity
		run.integrity = math.min(run.maxIntegrity, run.integrity + run.maxIntegrity * 0.35)
		return true, "shield", run.integrity - before
	end
end

-- Emergency Refuel (Continue) is STRICTLY DISABLED in all Races (Row 30, 55)
function RaceCore.requestEmergencyRefuel(_match: RaceMatch, _userId: number): (boolean, string)
	return false, "race_mode_disabled"
end

-- Computes Live Standings (FFA individual or 2v2 combined team scores — Rows 26, 29, 55)
function RaceCore.getStandings(match: RaceMatch): {
	individual: { { userId: number, name: string, teamId: string, score: number, rank: number } },
	teams: { { teamId: string, score: number, rank: number } },
}
	local indiv: { { userId: number, name: string, teamId: string, score: number, rank: number } } =
		{}
	local teamTotals: { [string]: number } = {}

	for _, uid in match.racerOrder do
		local r = match.racers[uid]
		if r ~= nil then
			table.insert(indiv, {
				userId = r.userId,
				name = r.name,
				teamId = r.teamId,
				score = r.score,
				rank = 1,
			})
			teamTotals[r.teamId] = (teamTotals[r.teamId] or 0) + r.score
		end
	end

	table.sort(indiv, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.userId < b.userId
	end)
	for i, row in indiv do
		row.rank = i
	end

	local teams: { { teamId: string, score: number, rank: number } } = {}
	for tId, tScore in teamTotals do
		table.insert(teams, { teamId = tId, score = tScore, rank = 1 })
	end
	table.sort(teams, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.teamId < b.teamId
	end)
	for i, tRow in teams do
		tRow.rank = i
	end

	return {
		individual = indiv,
		teams = teams,
	}
end

-- FP4 row 53: a race "win" is FFA rank 1, or membership on the winning 2v2
-- team (with a positive team score). Used for FIRST WIN OF THE DAY.
function RaceCore.isRaceWin(match: RaceMatch, userId: number): boolean
	local standings = RaceCore.getStandings(match)
	if match.mode == "team_2v2" then
		local racer = match.racers[userId]
		if racer == nil or #standings.teams == 0 then
			return false
		end
		return standings.teams[1].teamId == racer.teamId and standings.teams[1].score > 0
	end
	for _, row in standings.individual do
		if row.userId == userId then
			return row.rank == 1 and row.score > 0
		end
	end
	return false
end

-- Placement Bonuses (Row 30): normal run Rubble + 1st/2nd/3rd FFA or Winning Team 2v2 bonus
function RaceCore.computePlacementBonus(match: RaceMatch, userId: number): number
	local standings = RaceCore.getStandings(match)
	if match.mode == "team_2v2" then
		local racer = match.racers[userId]
		if racer == nil or #standings.teams == 0 then
			return 0
		end
		if standings.teams[1].teamId == racer.teamId and standings.teams[1].score > 0 then
			return RaceCore.WINNING_TEAM_BONUS_2V2
		end
		return 0
	else
		for _, row in standings.individual do
			if row.userId == userId then
				return RaceCore.PLACEMENT_BONUS_FFA[row.rank] or 0
			end
		end
		return 0
	end
end

return RaceCore
