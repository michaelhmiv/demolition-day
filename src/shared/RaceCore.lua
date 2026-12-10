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
local RaceDepth = require("./RaceDepth")

local RaceCore = {}

export type RaceKind = "sprint" | "blitz"

export type RaceMode = "ffa" | "team_2v2" | "duel"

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
	isBot: boolean,
	skill: number,
	-- FP5 items 126/141: bot personality + loadout identity and Race Rating.
	personality: string,
	loadoutId: string?,
	specializationId: string?,
	equippedSkin: string,
	equippedTrail: string,
	rating: number,
	-- FP4 rows 63/73: effective track levels this racer actually flies with
	-- (equalized loaner preset, or open-build levels) so rival rigs and the
	-- own-rocket morph match the stats RaceCore balanced the race on.
	levels: TrackSystem.TrackLevels,
	laneIndex: number,
	coresStolen: number,
	firstHits: number,
	finished: boolean,
	finishedAt: number?,
	finishRank: number?,
	forfeited: boolean,
}

export type RaceMatchOptions = {
	kind: RaceKind?,
	finishDistance: number?,
	blitzSeconds: number?,
}

export type RaceMatch = {
	matchId: string,
	mode: RaceMode,
	kind: RaceKind,
	openBuilds: boolean,
	seed: number,
	courseIndex: number,
	startedAt: number,
	countdownEndsAt: number,
	finishDistance: number,
	blitzSeconds: number,
	racers: { [number]: RacerEntry },
	racerOrder: { number },
	segments: { [number]: CanyonGenerator.SegmentPlan },
	-- First-hit authoritative destruction map: "segIdx:partId" -> winner userId
	claimedParts: { [string]: number },
	-- Per-player instanced pickup claims: "segIdx:pickupId" -> { [userId]: true }
	pickupClaims: { [string]: { [number]: boolean } },
	-- Per-player wreck refill orbs (~8s lifetime) spawned from broken Tankers / Shield Depots
	wreckOrbs: { [string]: WreckOrb },
	finishOrder: { number },
	rematchConsent: { [number]: boolean },
	-- FP5 items 128/129/149: first-blood + team-combo + grid-lock state.
	gridLocked: boolean,
	firstBloodUserId: number?,
	coreComboClaims: { [string]: CoreComboClaim },
	teamComboCount: number,
	botBracketScale: number,
	winAnnounced: boolean,
	finished: boolean,
	finishedAt: number?,
}

export type CoreComboClaim = {
	userId: number,
	teamId: string,
	at: number,
	points: number,
	comboAwarded: boolean,
}

export type ClaimBonusInfo = {
	firstBlood: boolean,
	teamCombo: boolean,
	teamComboBonus: number,
}

export type PartyState = {
	partyId: string,
	hostUserId: number,
	members: { number },
	openBuilds: boolean,
	maxSize: number,
}

export type StandingsRow = {
	userId: number,
	name: string,
	teamId: string,
	score: number,
	rank: number,
	distance: number,
	isBot: boolean,
	laneIndex: number,
	coresStolen: number,
	firstHits: number,
	finished: boolean,
	trailColor: { number },
	fuelRatio: number,
}

export type PodiumEntry = {
	rank: number,
	userId: number,
	name: string,
	isBot: boolean,
	teamId: string,
	score: number,
	distance: number,
	coresStolen: number,
	firstHits: number,
	placementBonus: number,
	finished: boolean,
	dnf: boolean,
	forfeited: boolean,
	fuelRatio: number,
	trailColor: { number },
	powerBadge: string?, -- FP5 item 121: Tier Rank badge on the Podium
	-- FP5 items 139/140: rocket identity for the 3D podium + superlatives.
	maxChainMult: number,
	equippedSkin: string,
	equippedTrail: string,
	levels: TrackSystem.TrackLevels,
	condemnLevel: number,
}

export type PodiumBadge = {
	kind: "SCAVENGER" | "SURVIVOR",
	userId: number,
	name: string,
	detail: string,
}

export type PodiumMember = {
	userId: number,
	name: string,
	isBot: boolean,
	score: number,
	coresStolen: number,
}

export type PodiumTeam = {
	rank: number,
	teamId: string,
	score: number,
	members: { PodiumMember },
}

export type Podium = {
	mode: RaceMode,
	kind: RaceKind,
	finishDistance: number,
	blitzSeconds: number,
	openBuilds: boolean,
	fairPlayTag: string,
	finished: boolean,
	entries: { PodiumEntry },
	teams: { PodiumTeam },
	winnerTeamId: string?,
	badges: { PodiumBadge },
	superlatives: { RaceDepth.Superlative },
	rematchConsentCount: number,
	rematchNeeded: number,
	myRank: number?,
	myPlacementBonus: number,
}

export type RaceStepEvent =
	| {
		kind: "claim",
		userId: number,
		byName: string,
		isBot: boolean,
		segmentIndex: number,
		partId: string,
		pos: { number },
		isCore: boolean,
		materialId: string,
		points: number,
		-- FP4 row 66: present when the claimed part was a Fuel Tanker / Shield
		-- Depot -- the 8s per-player refill orb spawned at the wreck site.
		orbId: string?,
		orbKind: "fuel" | "shield"?,
		-- FP5 items 128/129/133/134: bonus flags + ghost-outline identity.
		teamId: string?,
		trailColor: { number }?,
		firstBlood: boolean?,
		teamCombo: boolean?,
		teamComboBonus: number?,
	}
	| {
		kind: "finish",
		userId: number,
		byName: string,
		isBot: boolean,
		rank: number,
		pos: { number }?,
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

RaceCore.PLACEMENT_BONUS_FFA = balance.RACES.PLACEMENT_BONUS_FFA
RaceCore.WINNING_TEAM_BONUS_2V2 = balance.RACES.WINNING_TEAM_BONUS_2V2
RaceCore.WRECK_ORB_LIFETIME = balance.RACES.WRECK_ORB_LIFETIME_SECONDS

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

-- Lazily generate + cache an authoritative shared segment (rows 56/57: the
-- shared course extends on demand and can never end in an empty-sky void).
function RaceCore.ensureMatchSegment(
	match: RaceMatch,
	segmentIndex: number
): CanyonGenerator.SegmentPlan
	local cached = match.segments[segmentIndex]
	if cached ~= nil then
		return cached
	end
	local plan = CanyonGenerator.generateSegment(match.seed, segmentIndex, false)
	match.segments[segmentIndex] = plan
	return plan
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
			specializationId: string?, -- FP5 item 122: loaner Core pick
			isBot: boolean?,
			skill: number?,
			personality: string?,
			loadoutId: string?,
			equippedSkin: string?,
			equippedTrail: string?,
			rating: number?,
		}
	},
	now: number,
	options: RaceMatchOptions?
): RaceMatch
	local kind: RaceKind = if options ~= nil and options.kind ~= nil then options.kind else "sprint"
	local finishDistance = if options ~= nil and options.finishDistance ~= nil
		then options.finishDistance
		else balance.RACES.FINISH_DISTANCE_METERS
	local blitzSeconds = if options ~= nil and options.blitzSeconds ~= nil
		then options.blitzSeconds
		else balance.RACES.BLITZ_SECONDS
	local match: RaceMatch = {
		matchId = matchId,
		mode = mode,
		kind = kind,
		openBuilds = openBuilds,
		seed = seed,
		courseIndex = courseIndex,
		startedAt = now,
		countdownEndsAt = now + balance.RACES.COUNTDOWN_SECONDS,
		finishDistance = finishDistance,
		blitzSeconds = blitzSeconds,
		racers = {},
		racerOrder = {},
		segments = {},
		claimedParts = {},
		pickupClaims = {},
		wreckOrbs = {},
		finishOrder = {},
		rematchConsent = {},
		gridLocked = true, -- item 149: countdown starts at creation, grid locks at T-3s
		firstBloodUserId = nil,
		coreComboClaims = {},
		teamComboCount = 0,
		botBracketScale = 1,
		winAnnounced = false,
		finished = false,
		finishedAt = nil,
	}

	-- Pre-generate the shared course past the finish arch (row 57): a sprint
	-- to 2,000m needs ceil(2000/68)+2 = 32 segments, not the old fixed 10
	-- (680m) that dumped racers into empty sky.
	local segLen = balance.SEGMENT_LENGTH_STUDS
	local neededSegs = if kind == "sprint" then math.ceil(finishDistance / segLen) + 2 else 12
	for segIdx = 1, neededSegs do
		match.segments[segIdx] = CanyonGenerator.generateSegment(seed, segIdx, false)
	end

	local loanerLevels = TrackSystem.getPresetBuild("cotd_loaner")
	local medianLevels = TrackSystem.getPresetBuild("median")
	local racerCount = #players
	-- Item 127: bot imperfections scale gently to the humans' Race Rating
	-- bracket (stronger brackets face sharper bots, never cheating bots).
	local ratingSum = 0
	local ratingCount = 0
	for _, rp in players do
		if rp.isBot ~= true then
			ratingSum += if type(rp.rating) == "number" then rp.rating :: number else 1000
			ratingCount += 1
		end
	end
	match.botBracketScale =
		RaceDepth.bracketScaleForRating(if ratingCount > 0 then ratingSum / ratingCount else 1000)
	-- Item 143: snake-draft 2v2 teams by Rating + Rocket Tier sum, only for
	-- true Open Builds fields (any human brought real garage levels);
	-- equalized fields keep the classic lane-parity teams.
	local balancedTeams: { [number]: string } = {}
	local anyOpenLevels = false
	for _, bp in players do
		if bp.isBot ~= true and bp.levels ~= nil then
			anyOpenLevels = true
			break
		end
	end
	if mode == "team_2v2" and openBuilds and anyOpenLevels then
		local strength: { RaceDepth.BalancePlayer } = {}
		for _, bp in players do
			local tierScore = 0
			if bp.levels ~= nil then
				for _, lv in bp.levels do
					tierScore += lv
				end
			end
			table.insert(strength, {
				userId = bp.userId,
				rating = if type(bp.rating) == "number" then bp.rating :: number else 1000,
				tierScore = tierScore,
			})
		end
		balancedTeams = RaceDepth.balanceTeams(strength)
	end
	for idx, p in players do
		local teamId = if mode == "team_2v2"
			then (balancedTeams[p.userId] or (if (idx % 2) == 1 then "red" else "blue"))
			else ("solo_" .. tostring(p.userId))
		local trailColor = if mode == "team_2v2"
			then TEAM_COLORS[teamId]
			else FFA_COLORS[((idx - 1) % #FFA_COLORS) + 1]
		local isBot = p.isBot == true
		local useLoaner = not openBuilds or p.levels == nil
		-- Item 126: bot loadout presets fly in Open Builds; equalized
		-- fields keep everyone on the loaner levels (Fair Play tag holds).
		local botPresetLevels = if isBot
				and p.loadoutId ~= nil
				and p.loadoutId ~= ""
			then TrackSystem.getPresetBuild(p.loadoutId :: string)
			else nil
		local effectiveLevels = if isBot
			then (if openBuilds and botPresetLevels ~= nil
				then botPresetLevels
				else (if openBuilds then medianLevels else loanerLevels))
			elseif openBuilds and p.levels ~= nil then p.levels
			else loanerLevels

		-- Race legs are never CotD runs: isRace keeps Emergency Refuel hard
		-- disabled and lets the run end with reason "finish" at the arch.
		-- FP5 item 122: equalized racers fly their picked Specialization
		-- Core on the loaner build (levels stay equalized).
		local run = RunCore.createRun(
			idx,
			seed,
			effectiveLevels,
			false,
			false,
			p.specializationId,
			p.condemnLevel or 0,
			true
		)
		run.isLoaner = useLoaner
		-- Per-lane starting grid (row 68): symmetric offsets, side by side.
		local laneIndex = idx - 1
		local startX = (laneIndex - (racerCount - 1) / 2) * balance.RACES.LANE_SPACING_STUDS
		run.pos = { startX, 22, 0 }
		-- Wire this racer's own segment table + runtimes to the shared plans.
		-- Each racer keeps its own table (RunCore prunes behind them) but the
		-- plan objects are the authoritative shared ones from the match cache.
		run.segments = {}
		run.runtimes = {}
		local wireMax = math.min(neededSegs, 8)
		for segIdx = 1, wireMax do
			local plan = match.segments[segIdx]
			run.segments[segIdx] = plan
			run.runtimes[segIdx] =
				DamageModel.createSegmentRuntime(segIdx, plan.themeId, plan.parts)
		end
		run.highestSegmentGenerated = wireMax

		match.racers[p.userId] = {
			userId = p.userId,
			name = p.name,
			teamId = teamId,
			trailColor = trailColor,
			run = run,
			score = 0,
			rubbleEarned = 0,
			isBot = isBot,
			skill = if type(p.skill) == "number" then p.skill :: number else 0,
			personality = if p.personality ~= nil and p.personality ~= ""
				then p.personality :: string
				elseif isBot then RaceDepth.personalityForBotName(p.name)
				else "",
			loadoutId = p.loadoutId,
			specializationId = p.specializationId,
			equippedSkin = p.equippedSkin or "",
			equippedTrail = p.equippedTrail or "",
			rating = RaceDepth.clampRating(
				if type(p.rating) == "number" then p.rating :: number else 1000
			),
			levels = TrackSystem.cloneLevels(effectiveLevels, p.condemnLevel or 0),
			laneIndex = laneIndex,
			coresStolen = 0,
			firstHits = 0,
			finished = false,
			finishedAt = nil,
			finishRank = nil,
			forfeited = false,
		}
		table.insert(match.racerOrder, p.userId)
	end

	return match
end

-- Item 128: record a teammate CRACKING a core (damaged, not yet broken).
-- When a teammate SMASHES that same core within the 2s window,
-- claimPartBreak awards the TEAM ASSIST! +25% combo to both racers.
function RaceCore.noteCoreCrack(
	match: RaceMatch,
	userId: number,
	segmentIndex: number,
	partId: string,
	now: number
): boolean
	if match.mode ~= "team_2v2" then
		return false
	end
	local racer = match.racers[userId]
	if racer == nil then
		return false
	end
	local seg = RaceCore.ensureMatchSegment(match, segmentIndex)
	local spec: DamageModel.FieldPartSpec? = nil
	for _, partSpec in seg.parts do
		if partSpec.id == partId then
			spec = partSpec
			break
		end
	end
	if spec == nil or not (spec.isCore or spec.kind == "core") then
		return false
	end
	local structId = spec.structureId
	local hitId = if structId ~= nil and structId ~= "" then structId else partId
	local key = string.format("%d:%s", segmentIndex, hitId)
	local prev = match.coreComboClaims[key]
	if
		prev ~= nil
		and not prev.comboAwarded
		and balance.RACES.TEAM_COMBO_WINDOW_SECONDS >= now - prev.at
	then
		return true
	end
	match.coreComboClaims[key] =
		{ userId = userId, teamId = racer.teamId, at = now, points = 0, comboAwarded = false }
	return true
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
): (boolean, number, number, WreckOrb?, ClaimBonusInfo?)
	local racer = match.racers[userId]
	if racer == nil then
		return false, 0, 0, nil
	end
	local key = string.format("%d:%s", segmentIndex, partId)
	if match.claimedParts[key] ~= nil then
		-- Already broken & claimed by another racer -> pay 0, fly cleanly through (Row 27)
		return false, 0, 0, nil
	end

	local seg = RaceCore.ensureMatchSegment(match, segmentIndex)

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
	racer.firstHits += 1
	if targetPart.isCore or targetPart.kind == "core" then
		racer.coresStolen += 1
	end

	-- FP5 items 128/129: First-Blood (+150 to the first Landmark Core)
	-- and 2v2 Team Combo (+25% to BOTH teammates when the second
	-- teammate smashes the same core structure within 2s, once each).
	local claimInfo: ClaimBonusInfo = { firstBlood = false, teamCombo = false, teamComboBonus = 0 }
	local claimedIsCore = targetPart.isCore or targetPart.kind == "core"
	if claimedIsCore and seg.themeId == "landmark" and match.firstBloodUserId == nil then
		match.firstBloodUserId = userId
		racer.score += balance.RACES.FIRST_BLOOD_BONUS_SCORE
		claimInfo.firstBlood = true
	end
	if match.mode == "team_2v2" and claimedIsCore then
		local structKey = targetPart.structureId
		local comboHitId = if structKey ~= nil and structKey ~= "" then structKey else partId
		local comboKey = string.format("%d:%s", segmentIndex, comboHitId)
		local prevCombo = match.coreComboClaims[comboKey]
		local inWindow = prevCombo ~= nil
			and balance.RACES.TEAM_COMBO_WINDOW_SECONDS >= now - prevCombo.at
		if
			inWindow
			and prevCombo ~= nil
			and prevCombo.userId ~= userId
			and prevCombo.teamId == racer.teamId
			and not prevCombo.comboAwarded
		then
			local bonus = math.floor(basePts * balance.RACES.TEAM_COMBO_BONUS_FRACTION + 0.5)
			local bonusRubble =
				math.max(1, math.floor(bonus * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE + 0.5))
			racer.score += bonus
			racer.rubbleEarned += bonusRubble
			rubble += bonusRubble
			local partner = match.racers[prevCombo.userId]
			if partner ~= nil then
				partner.score += bonus
				partner.rubbleEarned += bonusRubble
			end
			prevCombo.comboAwarded = true
			match.teamComboCount += 1
			claimInfo.teamCombo = true
			claimInfo.teamComboBonus = bonus
		elseif prevCombo == nil or not inWindow then
			match.coreComboClaims[comboKey] = {
				userId = userId,
				teamId = racer.teamId,
				at = now,
				points = basePts,
				comboAwarded = false,
			}
		end
	end

	-- Open the hitbox for every trailing racer (row 64): the part they were
	-- about to hit is already broken in their own runtime.
	for uid, other in match.racers do
		if uid ~= userId then
			local runtime = other.run.runtimes[segmentIndex]
			if runtime ~= nil then
				local partState = runtime.parts[partId]
				if partState ~= nil and not partState.broken then
					partState.broken = true
					partState.health = 0
					partState.crackState = 3
				end
			end
		end
	end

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

	return true, basePts, rubble, spawnedOrb, claimInfo
end

-- Reconciles one real RunCore break against the shared claim map. When a
-- trailing racer's own sweep already broke the part first, their dealt
-- damage for it is reversed to zero so the shared payout stays first-hit-only.
function RaceCore.reconcileBreak(
	match: RaceMatch,
	userId: number,
	segmentIndex: number,
	partId: string,
	effectiveDamage: number,
	now: number
): (boolean, number, number, WreckOrb?, ClaimBonusInfo?)
	local racer = match.racers[userId]
	if racer == nil then
		return false, 0, 0, nil
	end
	local key = string.format("%d:%s", segmentIndex, partId)
	local existing = match.claimedParts[key]
	if existing ~= nil then
		if existing == userId then
			return true, 0, 0, nil
		end
		local reverse = math.max(0, effectiveDamage)
		if reverse > 0 then
			racer.run.damageDealt = math.max(0, racer.run.damageDealt - reverse)
			local bandId = balance.getDistanceBand(racer.run.distance).id
			local attributed = racer.run.damageDealtByBand[bandId]
			if attributed ~= nil then
				racer.run.damageDealtByBand[bandId] = math.max(0, attributed - reverse)
			end
		end
		return false, 0, 0, nil
	end
	return RaceCore.claimPartBreak(match, userId, segmentIndex, partId, now)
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
	local seg = RaceCore.ensureMatchSegment(match, segmentIndex)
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
	racer.run.collectedPickups[pickupId] = true
	local run = racer.run
	local applied = 0
	if slot.kind == "fuel" then
		local before = run.fuel
		run.fuel = math.min(run.maxFuel, run.fuel + slot.value * (run.stats.cellPotencyMult or 1))
		applied = run.fuel - before
	elseif slot.kind == "shield" then
		local before = run.integrity
		run.integrity = math.min(
			run.maxIntegrity,
			run.integrity + slot.value * (run.stats.shieldPotencyMult or 1)
		)
		applied = run.integrity - before
	else
		applied = slot.value
		racer.score += applied * 4
		racer.rubbleEarned += applied
	end
	return true, slot.kind, applied
end

function RaceCore.pruneExpiredOrbs(match: RaceMatch, now: number)
	for orbId, orb in match.wreckOrbs do
		if now > orb.expiresAt then
			match.wreckOrbs[orbId] = nil
		end
	end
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
	individual: { StandingsRow },
	teams: { { teamId: string, score: number, rank: number } },
}
	local indiv: { StandingsRow } = {}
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
				distance = r.run.distance,
				isBot = r.isBot,
				laneIndex = r.laneIndex,
				coresStolen = r.coresStolen,
				firstHits = r.firstHits,
				finished = r.finished,
				trailColor = r.trailColor,
				fuelRatio = math.clamp(r.run.fuel / math.max(1, r.run.maxFuel), 0, 1),
			})
			teamTotals[r.teamId] = (teamTotals[r.teamId] or 0) + r.score
		end
	end

	table.sort(indiv, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return b.userId > a.userId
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
		return b.teamId > a.teamId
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
	if match.finished then
		local podium = RaceCore.buildPodium(match, userId)
		if podium.myRank == nil then
			return false
		end
		if match.mode == "team_2v2" then
			return podium.myPlacementBonus > 0
		end
		return podium.myRank == 1 and podium.myPlacementBonus > 0
	end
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
	if match.finished then
		return RaceCore.buildPodium(match, userId).myPlacementBonus
	end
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

-- Claims any wreck orbs within magnet reach of a racer (bot loop + human
-- flight ticks). Returns the claims applied this call.
function RaceCore.tryClaimNearbyWreckOrbs(
	match: RaceMatch,
	userId: number,
	now: number
): { { orbId: string, kind: string, applied: number } }
	local claims: { { orbId: string, kind: string, applied: number } } = {}
	local racer = match.racers[userId]
	if racer == nil then
		return claims
	end
	RaceCore.pruneExpiredOrbs(match, now)
	local reach = (racer.run.stats.magnetRadius or 10.5) * 1.2
	local pos = racer.run.pos
	for orbId, orb in match.wreckOrbs do
		if orb.claimedBy[userId] ~= true then
			local dx = pos[1] - orb.pos[1]
			local dy = pos[2] - orb.pos[2]
			local dz = pos[3] - orb.pos[3]
			if math.sqrt(dx * dx + dy * dy + dz * dz) <= reach then
				local ok, kind, applied = RaceCore.claimWreckOrb(match, userId, orbId, now)
				if ok then
					table.insert(claims, { orbId = orbId, kind = kind, applied = applied })
				end
			end
		end
	end
	return claims
end

-- Row 68: racers are frozen on the grid until the countdown ends.
function RaceCore.isLive(match: RaceMatch, now: number): boolean
	return now >= match.countdownEndsAt
end

function RaceCore.countdownRemaining(match: RaceMatch, now: number): number
	return math.max(0, match.countdownEndsAt - now)
end

local function refreshMatchFinished(match: RaceMatch, now: number)
	if match.finished then
		return
	end
	for _, uid in match.racerOrder do
		local r = match.racers[uid]
		if r ~= nil and not r.finished then
			return
		end
	end
	match.finished = true
	match.finishedAt = now
end

-- Records a racer whose run ended so the match can finish and the
-- remaining racers can be spectated (rows 74/84).
function RaceCore.noteRacerEnded(match: RaceMatch, userId: number, now: number)
	local racer = match.racers[userId]
	if racer == nil or racer.finished then
		return
	end
	racer.finished = true
	racer.finishedAt = now
	refreshMatchFinished(match, now)
end

function RaceCore.forfeitRacer(match: RaceMatch, userId: number, now: number)
	local racer = match.racers[userId]
	if racer == nil then
		return
	end
	racer.forfeited = true
	RaceCore.noteRacerEnded(match, userId, now)
end

-- Row 67 sprint finish: crossing the finish distance ends the run cleanly.
function RaceCore.checkFinish(match: RaceMatch, userId: number, now: number): number?
	local racer = match.racers[userId]
	if racer == nil or racer.finished then
		return if racer ~= nil then racer.finishRank else nil
	end
	if match.kind == "sprint" and racer.run.distance >= match.finishDistance then
		table.insert(match.finishOrder, userId)
		racer.finishRank = #match.finishOrder
		racer.finished = true
		racer.finishedAt = now
		if not racer.run.ended then
			RunCore.endRun(racer.run, "finish")
		end
		refreshMatchFinished(match, now)
		return racer.finishRank
	end
	return nil
end

-- Row 67 blitz expiry: at the time limit every flying run ends cleanly.
function RaceCore.checkBlitzExpiry(match: RaceMatch, now: number): boolean
	if match.kind ~= "blitz" or match.finished then
		return false
	end
	if (now - match.startedAt) < match.blitzSeconds then
		return false
	end
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer ~= nil and not racer.finished then
			racer.finished = true
			racer.finishedAt = now
			if not racer.run.ended then
				RunCore.endRun(racer.run, "finish")
			end
		end
	end
	refreshMatchFinished(match, now)
	return true
end

-- Row 75: signed gap to the leader (points). Negative = behind the leader,
-- positive = ahead of the runner-up / chasing team when you lead.
function RaceCore.computeGapToLeader(
	match: RaceMatch,
	userId: number
): {
	gapPoints: number,
	leaderUserId: number?,
	leaderName: string?,
	amLeading: boolean,
	myScore: number,
	leaderScore: number,
}
	local standings = RaceCore.getStandings(match)
	local mine: StandingsRow? = nil
	for _, row in standings.individual do
		if row.userId == userId then
			mine = row
		end
	end
	if mine == nil then
		return {
			gapPoints = 0,
			leaderUserId = nil,
			leaderName = nil,
			amLeading = false,
			myScore = 0,
			leaderScore = 0,
		}
	end
	if match.mode == "team_2v2" then
		local myTeamScore = 0
		for _, t in standings.teams do
			if t.teamId == mine.teamId then
				myTeamScore = t.score
			end
		end
		local top = standings.teams[1]
		if top == nil then
			return {
				gapPoints = 0,
				leaderUserId = nil,
				leaderName = nil,
				amLeading = true,
				myScore = mine.score,
				leaderScore = myTeamScore,
			}
		end
		local teamGap = myTeamScore - top.score
		if top.teamId == mine.teamId then
			local chasing = standings.teams[2]
			teamGap = top.score - (if chasing ~= nil then chasing.score else 0)
		end
		return {
			gapPoints = teamGap,
			leaderUserId = nil,
			leaderName = if top.teamId == "red" then "RED TEAM" else "BLUE TEAM",
			amLeading = top.teamId == mine.teamId,
			myScore = mine.score,
			leaderScore = top.score,
		}
	end
	local leader = standings.individual[1]
	if leader == nil then
		return {
			gapPoints = 0,
			leaderUserId = nil,
			leaderName = nil,
			amLeading = true,
			myScore = mine.score,
			leaderScore = mine.score,
		}
	end
	-- FP4 row 75: the leader reads points AHEAD of the runner-up (+210 pts
	-- LEADING!), trailers read signed points behind the leader (-420 pts).
	local leaderGap = mine.score - leader.score
	if leader.userId == userId then
		local runnerUp = standings.individual[2]
		leaderGap = leader.score - (if runnerUp ~= nil then runnerUp.score else 0)
	end
	return {
		gapPoints = leaderGap,
		leaderUserId = leader.userId,
		leaderName = leader.name,
		amLeading = leader.userId == userId,
		myScore = mine.score,
		leaderScore = leader.score,
	}
end

-- Rows 63/85: rival rocket states for visible opponent rockets + nameplates,
-- and minimap progress fractions along the sprint distance.
function RaceCore.buildRivalStates(match: RaceMatch, viewerUserId: number)
	local standings = RaceCore.getStandings(match)
	local rankByUser: { [number]: number } = {}
	for _, row in standings.individual do
		rankByUser[row.userId] = row.rank
	end
	local rivals: {
		{
			userId: number,
			name: string,
			teamId: string,
			isBot: boolean,
			laneIndex: number,
			rank: number,
			score: number,
			distance: number,
			pos: { number },
			vel: { number },
			speed: number,
			trailColor: { number },
			finished: boolean,
			levels: TrackSystem.TrackLevels,
			isLeader: boolean,
			personality: string,
		}
	} =
		{}
	for _, uid in match.racerOrder do
		if uid ~= viewerUserId then
			local racer = match.racers[uid]
			if racer ~= nil and not racer.forfeited then
				table.insert(rivals, {
					userId = racer.userId,
					name = racer.name,
					teamId = racer.teamId,
					isBot = racer.isBot,
					laneIndex = racer.laneIndex,
					rank = rankByUser[uid] or 0,
					score = racer.score,
					distance = racer.run.distance,
					pos = racer.run.pos,
					vel = racer.run.vel,
					speed = racer.run.speed,
					trailColor = racer.trailColor,
					finished = racer.finished,
					levels = racer.levels,
					isLeader = (rankByUser[uid] or 0) == 1,
					personality = racer.personality,
				})
			end
		end
	end
	return rivals
end

function RaceCore.progressFractions(match: RaceMatch)
	local rows: {
		{
			userId: number,
			name: string,
			teamId: string,
			isBot: boolean,
			distance: number,
			fraction: number,
			trailColor: { number },
		}
	} =
		{}
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer ~= nil then
			table.insert(rows, {
				userId = racer.userId,
				name = racer.name,
				teamId = racer.teamId,
				isBot = racer.isBot,
				distance = racer.run.distance,
				fraction = math.clamp(racer.run.distance / math.max(1, match.finishDistance), 0, 1),
				trailColor = racer.trailColor,
			})
		end
	end
	return rows
end

-- Row 83: same-lobby identity for the race streak (human roster + mode).
function RaceCore.lobbyKey(match: RaceMatch): string
	local humans: { number } = {}
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer ~= nil and not racer.isBot then
			table.insert(humans, uid)
		end
	end
	table.sort(humans)
	local parts: { string } = {}
	for _, uid in humans do
		table.insert(parts, tostring(uid))
	end
	return match.mode .. "|" .. table.concat(parts, ",")
end

-- Row 89: podium fanfare selection (1stPlace trumpet vs 2nd/3rd chord).
function RaceCore.podiumFanfareKind(rank: number?): string?
	if rank == 1 then
		return "trumpet"
	elseif rank == 2 or rank == 3 then
		return "chord"
	end
	return nil
end

local function podiumEntryFor(_match: RaceMatch, racer: RacerEntry): PodiumEntry
	return {
		rank = 0,
		userId = racer.userId,
		name = racer.name,
		isBot = racer.isBot,
		teamId = racer.teamId,
		score = racer.score,
		distance = math.floor(racer.run.distance + 0.5),
		coresStolen = racer.coresStolen,
		firstHits = racer.firstHits,
		placementBonus = 0,
		finished = racer.finished,
		dnf = racer.finished and racer.finishRank == nil,
		forfeited = racer.forfeited,
		fuelRatio = math.clamp(racer.run.fuel / math.max(1, racer.run.maxFuel), 0, 1),
		trailColor = racer.trailColor,
		powerBadge = TrackSystem.powerBadgeText(
			racer.levels,
			racer.run.specializationId,
			racer.run.condemnLevel
		),
		maxChainMult = racer.run.maxChainMultiplier,
		equippedSkin = racer.equippedSkin,
		equippedTrail = racer.equippedTrail,
		levels = racer.levels,
		condemnLevel = racer.run.condemnLevel,
	}
end

-- Rows 58/59/76/77/82: the full Podium Results payload — ranked entries with
-- Damage Claimed, Cores Stolen and placement bonuses; 2v2 team totals with
-- individual contributions; SCAVENGER/SURVIVOR badges; Fair Play tag.
function RaceCore.buildPodium(match: RaceMatch, viewerUserId: number?): Podium
	local entries: { PodiumEntry } = {}
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer ~= nil then
			table.insert(entries, podiumEntryFor(match, racer))
		end
	end

	local teams: { PodiumTeam } = {}
	local winnerTeamId: string? = nil
	if match.mode == "team_2v2" then
		local totals: { [string]: number } = {}
		local memberLists: { [string]: { PodiumEntry } } = {}
		for _, e in entries do
			totals[e.teamId] = (totals[e.teamId] or 0) + e.score
			if memberLists[e.teamId] == nil then
				memberLists[e.teamId] = {}
			end
			table.insert(memberLists[e.teamId], e)
		end
		for teamId, total in totals do
			local members: { PodiumEntry } = memberLists[teamId] or {}
			table.sort(members, function(a: PodiumEntry, b: PodiumEntry)
				return a.score > b.score
			end)
			local memberRows: { PodiumMember } = {}
			for _, m in members do
				table.insert(memberRows, {
					userId = m.userId,
					name = m.name,
					isBot = m.isBot,
					score = m.score,
					coresStolen = m.coresStolen,
				})
			end
			table.insert(teams, { rank = 0, teamId = teamId, score = total, members = memberRows })
		end
		table.sort(teams, function(a, b)
			if a.score ~= b.score then
				return a.score > b.score
			end
			return a.teamId < b.teamId
		end)
		for i, trow in teams do
			trow.rank = i
		end
		if #teams > 0 and teams[1].score > 0 then
			winnerTeamId = teams[1].teamId
		end
		local teamRankOf: { [string]: number } = {}
		for _, trow in teams do
			teamRankOf[trow.teamId] = trow.rank
		end
		table.sort(entries, function(a, b)
			local ta = teamRankOf[a.teamId] or 99
			local tb = teamRankOf[b.teamId] or 99
			if ta ~= tb then
				return tb > ta
			end
			return a.score > b.score
		end)
	else
		table.sort(entries, function(a, b)
			local ra = match.racers[a.userId]
			local rb = match.racers[b.userId]
			local fa = ra.finishRank or 999
			local fb = rb.finishRank or 999
			if match.kind == "sprint" and fa ~= fb then
				return fb > fa
			end
			if a.score ~= b.score then
				return a.score > b.score
			end
			return a.distance > b.distance
		end)
	end

	for i, e in entries do
		e.rank = i
		if match.mode == "team_2v2" then
			if winnerTeamId ~= nil and e.teamId == winnerTeamId then
				e.placementBonus = balance.RACES.WINNING_TEAM_BONUS_2V2
			end
		else
			e.placementBonus = if e.score > 0 then balance.RACES.PLACEMENT_BONUS_FFA[i] or 0 else 0
		end
	end

	local badges: { PodiumBadge } = {}
	if #entries >= 2 then
		local scavenger: PodiumEntry? = nil
		local survivor: PodiumEntry? = nil
		for _, e in entries do
			if e.rank > 1 and e.distance > 0 then
				if scavenger == nil or e.distance > scavenger.distance then
					scavenger = e
				end
			end
			if
				survivor == nil
				or e.fuelRatio > survivor.fuelRatio
				or (e.fuelRatio == survivor.fuelRatio and e.distance > survivor.distance)
			then
				survivor = e
			end
		end
		if scavenger ~= nil then
			table.insert(badges, {
				kind = "SCAVENGER",
				userId = scavenger.userId,
				name = scavenger.name,
				detail = string.format("%dm flown chasing the leader", scavenger.distance),
			})
		end
		if survivor ~= nil then
			table.insert(badges, {
				kind = "SURVIVOR",
				userId = survivor.userId,
				name = survivor.name,
				detail = string.format(
					"%d%% fuel conserved",
					math.floor(survivor.fuelRatio * 100 + 0.5)
				),
			})
		end
	end

	local myRank: number? = nil
	local myBonus = 0
	if viewerUserId ~= nil then
		for _, e in entries do
			if e.userId == viewerUserId then
				myRank = e.rank
				myBonus = e.placementBonus
			end
		end
	end

	-- FP5 items 140/144: superlatives + rematch vote counts for the podium.
	local superInputs: { RaceDepth.SuperlativeInput } = {}
	for _, e in entries do
		table.insert(superInputs, {
			userId = e.userId,
			name = e.name,
			rank = e.rank,
			score = e.score,
			coresStolen = e.coresStolen,
			maxChainMult = e.maxChainMult,
			fuelRatio = e.fuelRatio,
		})
	end
	local superlatives = RaceDepth.superlativesFor(superInputs)
	local humanCount = 0
	local consentCount = 0
	for _, uid in match.racerOrder do
		local hr = match.racers[uid]
		if hr ~= nil and not hr.isBot then
			humanCount += 1
			if match.rematchConsent[uid] == true then
				consentCount += 1
			end
		end
	end
	return {
		mode = match.mode,
		kind = match.kind,
		finishDistance = match.finishDistance,
		blitzSeconds = match.blitzSeconds,
		openBuilds = match.openBuilds,
		fairPlayTag = if match.openBuilds
			then "Open Builds - Fair Play"
			else "Fair Play: Equalized",
		finished = match.finished,
		entries = entries,
		teams = teams,
		winnerTeamId = winnerTeamId,
		badges = badges,
		superlatives = superlatives,
		rematchConsentCount = consentCount,
		rematchNeeded = humanCount,
		myRank = myRank,
		myPlacementBonus = myBonus,
	}
end

local function botTargetAhead(run: RunCore.RunState, wantCore: boolean): { number }?
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local bestPos: { number }? = nil
	local bestAhead = 240
	for checkIdx = math.max(1, segIndex - 1), segIndex + 2 do
		local runtime = run.runtimes[checkIdx]
		if runtime ~= nil then
			for _, partId in runtime.partOrder do
				local ps = runtime.parts[partId]
				if ps ~= nil and not ps.broken then
					local ahead = run.pos[3] - ps.spec.position[3]
					if ahead > 8 and bestAhead > ahead then
						local isCorePart = ps.spec.isCore or ps.spec.kind == "core"
						if wantCore == isCorePart or not wantCore then
							bestAhead = ahead
							bestPos = ps.spec.position
						end
					end
				end
			end
		end
	end
	return bestPos
end

-- FP5 item 126: personality target lanes. Bulldozer rams the center lane,
-- Ricochet banks through side towers, Ace threads Sky Rings and fuel.
local function botLaneTarget(run: RunCore.RunState, side: string): { number }?
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local bestPos: { number }? = nil
	local bestAhead = 240
	for checkIdx = math.max(1, segIndex - 1), segIndex + 2 do
		local runtime = run.runtimes[checkIdx]
		if runtime ~= nil then
			for _, partId in runtime.partOrder do
				local ps = runtime.parts[partId]
				if ps ~= nil and not ps.broken then
					local ahead = run.pos[3] - ps.spec.position[3]
					local lat = math.abs(ps.spec.position[1])
					local inLane = if side == "center" then 12 >= lat else lat >= 14
					if ahead > 8 and bestAhead > ahead and inLane then
						bestAhead = ahead
						bestPos = ps.spec.position
					end
				end
			end
		end
	end
	return bestPos
end

local function botSkyTarget(run: RunCore.RunState): { number }?
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local bestPos: { number }? = nil
	local bestAhead = 260
	for checkIdx = segIndex, segIndex + 3 do
		local seg = run.segments[checkIdx]
		if seg ~= nil and seg.skyBonusRing ~= nil and not run.collectedSkyRings[checkIdx] then
			local ringPos = (seg.skyBonusRing :: any).position
			local ahead = run.pos[3] - ringPos[3]
			if ahead > 8 and bestAhead > ahead then
				bestAhead = ahead
				bestPos = ringPos
			end
		end
	end
	return bestPos
end

local function botFuelAhead(run: RunCore.RunState): { number }?
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local bestPos: { number }? = nil
	local bestAhead = 240
	for checkIdx = segIndex, segIndex + 3 do
		local seg = run.segments[checkIdx]
		if seg ~= nil then
			for _, slot in seg.pickups do
				if slot.kind == "fuel" and not run.collectedPickups[slot.id] then
					local ahead = run.pos[3] - slot.position[3]
					if ahead > 6 and bestAhead > ahead then
						bestAhead = ahead
						bestPos = slot.position
					end
				end
			end
		end
	end
	return bestPos
end

-- FP5 item 126: bot steering intent by personality. Bulldozer flies
-- straight center Ram lines at full throttle, Ace chases Sky Rings and
-- fuel early, Ricochet banks through side towers. Item 127: every bot
-- can deterministically miss a pickup its bracket-scaled roll rejects.
function RaceCore.stepBotIntent(match: RaceMatch, racer: RacerEntry): RunCore.FlightIntent
	local run = racer.run
	local skill = math.clamp(racer.skill, 0.1, 1)
	local fuelRatio = run.fuel / math.max(1, run.maxFuel)
	local personality = racer.personality
	if personality == "" then
		personality = RaceDepth.personalityForBotName(racer.name)
	end
	local function missesTarget(targetPos: { number }): boolean
		local bucket = math.floor(math.abs(targetPos[3])) + math.floor(math.abs(targetPos[1])) * 7
		return RaceDepth.botMissesPickup(skill, match.botBracketScale, racer.userId, bucket)
	end
	local target: { number }? = nil
	if personality == "ace" then
		target = botSkyTarget(run)
		local fuelTarget = botFuelAhead(run)
		if fuelTarget ~= nil and 0.85 > fuelRatio and not missesTarget(fuelTarget) then
			target = fuelTarget
		end
		if target == nil then
			target = botTargetAhead(run, true)
		end
	elseif personality == "bulldozer" then
		target = botLaneTarget(run, "center")
		if target == nil then
			target = botTargetAhead(run, false)
		end
	elseif personality == "ricochet" then
		target = botLaneTarget(run, "side")
		if target == nil then
			target = botTargetAhead(run, true)
		end
	else
		target = botTargetAhead(run, true)
		if target == nil and 0.55 > fuelRatio then
			local fuelTarget2 = botFuelAhead(run)
			if fuelTarget2 ~= nil and not missesTarget(fuelTarget2) then
				target = fuelTarget2
			end
		end
		if target == nil then
			target = botTargetAhead(run, false)
		end
	end
	local steerX = 0
	local steerY = 0
	if target ~= nil then
		steerX = math.clamp((target[1] - run.pos[1]) / 36, -1, 1)
		steerY = math.clamp((target[2] - run.pos[2]) / 36, -1, 1)
		if personality == "bulldozer" then
			steerX = math.clamp(steerX * 1.15, -1, 1)
		else
			local wobble = math.sin(run.elapsed * 0.9 + racer.userId) * 0.1 * (1 - skill)
			steerX = math.clamp(steerX * (0.65 + 0.35 * skill) + wobble, -1, 1)
		end
	end
	if 13 > run.pos[2] then
		steerY = math.max(steerY, 0.75)
	end
	if run.pos[2] > 56 then
		steerY = math.min(steerY, -0.4)
	end
	local throttle = 0.85 + 0.45 * skill
	if personality == "bulldozer" then
		throttle = 1.05 + 0.35 * skill
	elseif personality == "ricochet" then
		throttle = 0.9 + 0.3 * skill
	end
	local airBrake = false
	if personality ~= "bulldozer" and target ~= nil then
		local ahead = run.pos[3] - target[3]
		if 70 > ahead and math.abs(target[1] - run.pos[1]) > 16 then
			airBrake = true
		end
	end
	if 0.2 > fuelRatio then
		throttle = 0.65
	end
	return { steerX = steerX, steerY = steerY, throttle = throttle, airBrake = airBrake }
end

-- Reconciles every part broken by one already-stepped run against the shared
-- claim map (humans via GameCore flight ticks, bots via stepBots). Returns
-- claim events for broadcasting "CLAIMED BY" feedback (row 64).
function RaceCore.reconcileStepImpacts(
	match: RaceMatch,
	userId: number,
	now: number
): { RaceStepEvent }
	local events: { RaceStepEvent } = {}
	local racer = match.racers[userId]
	if racer == nil then
		return events
	end
	for _, impact in racer.run.stepEvents.impacts do
		-- Item 128: a cracked (not broken) core feeds the Team Combo window.
		if type(impact.outcome.crackedChanges) == "table" then
			for _, crack in impact.outcome.crackedChanges do
				RaceCore.noteCoreCrack(match, userId, impact.segmentIndex, crack.partId, now)
			end
		end
		local brokenIds = impact.outcome.newlyBrokenIds
		local share = impact.outcome.effectiveScoreDamage / math.max(1, #brokenIds)
		for _, partId in brokenIds do
			local claimed, points, _rubble, orb, bonusInfo =
				RaceCore.reconcileBreak(match, userId, impact.segmentIndex, partId, share, now)
			if claimed and points > 0 then
				local seg = RaceCore.ensureMatchSegment(match, impact.segmentIndex)
				local pos = impact.hitPos
				local isCore = false
				local materialId = impact.outcome.materialId
				for _, spec in seg.parts do
					if spec.id == partId then
						pos = spec.position
						isCore = spec.isCore or spec.kind == "core"
						materialId = spec.materialId
						break
					end
				end
				table.insert(events, {
					kind = "claim",
					userId = userId,
					byName = racer.name,
					isBot = racer.isBot,
					segmentIndex = impact.segmentIndex,
					partId = partId,
					pos = pos,
					isCore = isCore,
					materialId = materialId,
					points = points,
					orbId = if orb ~= nil then orb.id else nil,
					orbKind = if orb ~= nil then orb.kind else nil,
					teamId = racer.teamId,
					trailColor = racer.trailColor,
					firstBlood = if bonusInfo ~= nil then bonusInfo.firstBlood else false,
					teamCombo = if bonusInfo ~= nil then bonusInfo.teamCombo else false,
					teamComboBonus = if bonusInfo ~= nil then bonusInfo.teamComboBonus else 0,
				})
			end
		end
	end
	return events
end

-- Row 61: advances every AI bot one server tick (steer, claim first-hits,
-- collect pickups/orbs, check the finish). Bots never move during the
-- countdown (row 68) or after the match finishes. Returns broadcast events.
function RaceCore.stepBots(match: RaceMatch, dt: number, now: number): { RaceStepEvent }
	local allEvents: { RaceStepEvent } = {}
	if match.finished then
		return allEvents
	end
	RaceCore.pruneExpiredOrbs(match, now)
	if RaceCore.checkBlitzExpiry(match, now) then
		return allEvents
	end
	if not RaceCore.isLive(match, now) then
		return allEvents
	end
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if
			racer ~= nil
			and racer.isBot
			and not racer.finished
			and racer.run.active
			and not racer.run.ended
		then
			local intent = RaceCore.stepBotIntent(match, racer)
			local fuelBeforeBot = racer.run.fuel
			RunCore.step(racer.run, dt, intent)
			-- Item 127: bracket-scaled wear (extra fuel drain + hull chips
			-- on impact ticks) and item 131 drafting refund for bots too.
			local draftBot = RaceCore.draftingStateFor(match, uid)
			if draftBot.active and not racer.run.ended then
				local burnedBot = math.max(0, fuelBeforeBot - racer.run.fuel)
				racer.run.fuel = math.min(
					racer.run.maxFuel,
					racer.run.fuel + burnedBot * balance.RACES.DRAFTING_EFFICIENCY
				)
			end
			local wear = RaceDepth.botWearRates(racer.skill, match.botBracketScale)
			if not racer.run.ended then
				racer.run.fuel = math.max(0, racer.run.fuel - wear.fuelPerSec * dt)
			end
			if
				#racer.run.stepEvents.impacts > 0
				and racer.run.integrity > wear.hullPerImpact + 1
			then
				racer.run.integrity -= wear.hullPerImpact
			end
			local claims = RaceCore.reconcileStepImpacts(match, uid, now)
			for _, ev in claims do
				table.insert(allEvents, ev)
			end
			RaceCore.tryClaimNearbyWreckOrbs(match, uid, now)
			local rank = RaceCore.checkFinish(match, uid, now)
			if rank ~= nil then
				table.insert(allEvents, {
					kind = "finish",
					userId = uid,
					byName = racer.name,
					isBot = true,
					rank = rank,
					pos = racer.run.pos,
				})
			end
			if racer.run.ended and not racer.finished then
				RaceCore.noteRacerEnded(match, uid, now)
			end
		end
	end
	return allEvents
end

-- Records a step-collected pickup against the per-player claim map without
-- re-applying its meter effect (RunCore.step already applied it once).
function RaceCore.markPickupClaimed(
	match: RaceMatch,
	userId: number,
	segmentIndex: number,
	pickupId: string
)
	local key = string.format("%d:%s", segmentIndex, pickupId)
	local claims = match.pickupClaims[key]
	if claims == nil then
		claims = {}
		match.pickupClaims[key] = claims
	end
	claims[userId] = true
	local racer = match.racers[userId]
	if racer ~= nil then
		racer.run.collectedPickups[pickupId] = true
	end
end

-- FP5 item 149: grid lock. The roster is sealed the moment the countdown
-- starts (T-3s); late joiners queue for the NEXT race and can never stall
-- or alter the running countdown.
function RaceCore.isGridLocked(match: RaceMatch, now: number): boolean
	return match.gridLocked or RaceDepth.gridLocked(RaceCore.countdownRemaining(match, now))
end

function RaceCore.lockGrid(match: RaceMatch, _now: number)
	match.gridLocked = true
end

-- FP5 items 131/132/133: live race-feel states computed from standings.
function RaceCore.draftingStateFor(match: RaceMatch, userId: number): RaceDepth.DraftingState
	local me = match.racers[userId]
	if me == nil then
		return { active = false, leaderUserId = nil, leaderName = nil, gapStuds = 0 }
	end
	local standings = RaceCore.getStandings(match)
	local rivals: { RaceDepth.RivalPos } = {}
	for _, row in standings.individual do
		if row.userId ~= userId then
			local other = match.racers[row.userId]
			if other ~= nil then
				table.insert(
					rivals,
					{ userId = row.userId, name = row.name, pos = other.run.pos, rank = row.rank }
				)
			end
		end
	end
	return RaceDepth.draftingState(me.run.pos, rivals)
end

function RaceCore.rivalPipFor(match: RaceMatch, userId: number): RaceDepth.PipState
	local me = match.racers[userId]
	if me == nil then
		return { visible = false, direction = "", userId = nil, name = nil, distanceStuds = 0 }
	end
	local standings = RaceCore.getStandings(match)
	local rivals: { RaceDepth.RivalPos } = {}
	for _, row in standings.individual do
		if row.userId ~= userId then
			local other = match.racers[row.userId]
			if other ~= nil then
				table.insert(
					rivals,
					{ userId = row.userId, name = row.name, pos = other.run.pos, rank = row.rank }
				)
			end
		end
	end
	return RaceDepth.rivalPipState(me.run.pos, rivals)
end

function RaceCore.crownUserIdFor(match: RaceMatch): number?
	local crownRows: { { userId: number, rank: number } } = {}
	for _, row in RaceCore.getStandings(match).individual do
		table.insert(crownRows, { userId = row.userId, rank = row.rank })
	end
	return RaceDepth.crownUserId(crownRows)
end

return RaceCore
