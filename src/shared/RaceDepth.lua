--!strict
--[[
	RaceDepth — pure rules for FP5 Section 6 (items 126-150): bot
	personalities & imperfections, Team Combo / First-Blood windows,
	Drafting, Rival pips, leader crown, grid lock/flyover, Race Rating
	divisions, party codes, 2v2 team balancing, rematch vote bar, podium
	superlatives, quick-join/quick-chat labels, and the weekly race-wins
	week key. Server (RaceCore/GameCore) and client surfaces both read
	these single-source rules; numbers live in balance.RACES.
]]

local balance = require("./balance")

local RaceDepth = {}

export type DivisionDef = {
	id: string,
	label: string,
	minPoints: number,
}

export type RivalPos = {
	userId: number,
	name: string?,
	pos: { number },
	rank: number?,
}

export type DraftingState = {
	active: boolean,
	leaderUserId: number?,
	leaderName: string?,
	gapStuds: number,
}

export type PipState = {
	visible: boolean,
	direction: string, -- "ahead" | "behind" | ""
	userId: number?,
	name: string?,
	distanceStuds: number,
}

export type SuperlativeInput = {
	userId: number,
	name: string,
	rank: number,
	score: number,
	coresStolen: number,
	maxChainMult: number,
	fuelRatio: number,
}

export type Superlative = {
	kind: string,
	label: string,
	userId: number,
	name: string,
	detail: string,
}

export type BalancePlayer = {
	userId: number,
	rating: number,
	tierScore: number,
}

RaceDepth.DIVISIONS = {
	{ id = "bronze", label = "BRONZE", minPoints = 0 },
	{ id = "silver", label = "SILVER", minPoints = 1200 },
	{ id = "gold", label = "GOLD", minPoints = 1500 },
	{ id = "platinum", label = "PLATINUM", minPoints = 1900 },
	{ id = "ace", label = "DEMOLITION ACE", minPoints = 2400 },
} :: { DivisionDef }

-- Item 147: quick-chat buttons (emoji label, plain safe preset payload).
RaceDepth.QUICK_CHAT_LABELS = {
	{ text = "NICE!", label = "\u{1F525} NICE!" },
	{ text = "BOOM!", label = "\u{1F4A5} BOOM!" },
	{ text = "GG!", label = "\u{1F91D} GG!" },
	{ text = "REMATCH!", label = "\u{1F501} REMATCH!" },
} :: { { text: string, label: string } }

-- Deterministic 0..1 hash (no math.random anywhere in race logic).
function RaceDepth.hash01(a: number, b: number): number
	local a1 = math.abs(math.floor(a)) % 100003
	local b1 = math.abs(math.floor(b)) % 100003
	local h = (a1 * 7919 + b1 * 104729 + (a1 * b1) % 9973) % 1000003
	return h / 1000003
end

-- Item 141: Race Rating divisions (Bronze -> Demolition Ace).
function RaceDepth.clampRating(points: number): number
	return math.clamp(
		math.floor(points + 0.5),
		balance.RACES.RATING_FLOOR,
		balance.RACES.RATING_CEIL
	)
end

function RaceDepth.divisionForRating(points: number): DivisionDef
	local clamped = math.clamp(points, 0, math.huge)
	local best = RaceDepth.DIVISIONS[1]
	for _, div in RaceDepth.DIVISIONS do
		if clamped >= div.minPoints then
			best = div
		end
	end
	return best
end

-- Podium-finish rating delta: win +40, 2nd +25, 3rd +15, also-ran +5,
-- last place in a 4+ field -10. Clamped by clampRating at apply time.
function RaceDepth.ratingDeltaForRank(rank: number, fieldSize: number, isWin: boolean): number
	if isWin then
		return 40
	end
	if rank == 2 then
		return 25
	end
	if rank == 3 then
		return 15
	end
	if fieldSize >= 4 and rank >= fieldSize then
		return -10
	end
	return 5
end

-- Item 127: imperfections scale gently with the player's bracket — weaker
-- brackets face sloppier bots, stronger brackets face sharper bots, so
-- races stay close without any bot cheating.
function RaceDepth.bracketScaleForRating(avgRating: number): number
	return math.clamp(1.15 - (avgRating - 1000) * 0.0004, 0.7, 1.15)
end

function RaceDepth.botMissChance(skill: number, bracketScale: number): number
	return math.clamp((1 - math.clamp(skill, 0.1, 1)) * 0.35 * bracketScale, 0, 0.4)
end

function RaceDepth.botMissesPickup(
	skill: number,
	bracketScale: number,
	userId: number,
	bucket: number
): boolean
	return RaceDepth.hash01(userId, bucket) < RaceDepth.botMissChance(skill, bracketScale)
end

-- Item 127: extra bot wear (fuel drain + hull chips) scaled by skill and
-- the player's bracket. Sharper / higher-bracket bots wear less.
function RaceDepth.botWearRates(
	skill: number,
	bracketScale: number
): { fuelPerSec: number, hullPerImpact: number }
	skill = math.clamp(skill, 0.1, 1)
	local sloppy = (1 - skill) * bracketScale
	return { fuelPerSec = 0.9 * sloppy, hullPerImpact = 2.2 * sloppy }
end

-- Item 130: Blitz final-stretch heartbeat window (15 SECONDS LEFT!).
function RaceDepth.blitzHeartbeatActive(kind: string, secondsLeft: number): boolean
	return kind == "blitz"
		and secondsLeft > 0
		and balance.RACES.BLITZ_HEARTBEAT_SECONDS >= secondsLeft
end

-- Item 149: the grid locks when the countdown reaches T-3s.
function RaceDepth.gridLocked(countdownRemaining: number): boolean
	return balance.RACES.GRID_LOCK_SECONDS >= countdownRemaining
end

-- Item 141: hub nameplate text for the Race Rating division badge.
function RaceDepth.ratingLabel(points: number): string
	local clamped = RaceDepth.clampRating(points)
	return string.format("%s %d", RaceDepth.divisionForRating(clamped).label, clamped)
end

-- Item 131: Drafting / Slipstream. Active while flying directly behind
-- the leading racer (rank 1 when ranks are known) inside the engagement
-- band: 6-45 studs behind, within 8 lateral / 10 vertical studs.
function RaceDepth.draftingState(myPos: { number }, rivals: { RivalPos }): DraftingState
	local best: DraftingState = {
		active = false,
		leaderUserId = nil,
		leaderName = nil,
		gapStuds = 0,
	}
	local bestIsLeader = false
	for _, rival in rivals do
		local gap = myPos[3] - rival.pos[3]
		if
			gap >= balance.RACES.DRAFTING_MIN_GAP_STUDS
			and balance.RACES.DRAFTING_MAX_GAP_STUDS >= gap
		then
			local lateral = math.abs(myPos[1] - rival.pos[1])
			local vertical = math.abs(myPos[2] - rival.pos[2])
			if balance.RACES.DRAFTING_LATERAL_STUDS >= lateral and 10 >= vertical then
				local isLeader = rival.rank == nil or rival.rank == 1
				if bestIsLeader == false or isLeader then
					best = {
						active = isLeader,
						leaderUserId = rival.userId,
						leaderName = rival.name,
						gapStuds = math.floor(gap + 0.5),
					}
					bestIsLeader = isLeader
				end
			end
		end
	end
	return best
end

-- Item 132: Rival Ahead / Behind pip. Nearest rival inside 80 studs
-- (forward is -z, so a rival with smaller z is ahead of you).
function RaceDepth.rivalPipState(myPos: { number }, rivals: { RivalPos }): PipState
	local best: PipState = {
		visible = false,
		direction = "",
		userId = nil,
		name = nil,
		distanceStuds = 0,
	}
	local bestDist = math.huge
	for _, rival in rivals do
		local dx = rival.pos[1] - myPos[1]
		local dy = rival.pos[2] - myPos[2]
		local dz = rival.pos[3] - myPos[3]
		local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
		if balance.RACES.RIVAL_PIP_RANGE_STUDS >= dist and bestDist > dist and math.abs(dz) > 4 then
			bestDist = dist
			best = {
				visible = true,
				direction = if 0 > dz then "ahead" else "behind",
				userId = rival.userId,
				name = rival.name,
				distanceStuds = math.floor(dist + 0.5),
			}
		end
	end
	return best
end

-- Item 133: the current 1st-place racer wears the golden crown.
function RaceDepth.crownUserId(standings: { { userId: number, rank: number } }): number?
	for _, row in standings do
		if row.rank == 1 then
			return row.userId
		end
	end
	return nil
end

-- Item 150: team-colored 2px HUD border accent for 2v2 standings pills.
function RaceDepth.teamBorderRgb(
	teamId: string?,
	mode: string?
): { rgb: { number }, thickness: number }?
	if mode == "team_2v2" and teamId == "red" then
		return { rgb = { 232, 46, 62 }, thickness = 2 }
	end
	if mode == "team_2v2" and teamId == "blue" then
		return { rgb = { 38, 122, 244 }, thickness = 2 }
	end
	return nil
end

-- Item 136: QUICK JOIN RACE hub button label + glow state.
function RaceDepth.quickJoinActive(count: number): boolean
	return count > 0
end

function RaceDepth.quickJoinLabel(count: number, target: number): string
	if 0 >= count then
		return ""
	end
	return string.format(
		"QUICK JOIN RACE (%d/%d IN QUEUE - TAP TO JOIN!)",
		count,
		math.max(1, target)
	)
end

-- Item 138: 3-second pre-race Grid Flyover camera pan. During the
-- countdown the camera sweeps across the lined-up grid (x from -span
-- to +span, arcing up at mid-pan); outside the countdown it is neutral.
function RaceDepth.gridFlyoverOffset(
	countdownRemaining: number,
	countdownSeconds: number,
	spanStuds: number
): { x: number, y: number, progress: number }
	if 0 >= countdownRemaining or countdownRemaining > countdownSeconds then
		return { x = 0, y = 0, progress = 0 }
	end
	local progress = 1 - countdownRemaining / math.max(0.001, countdownSeconds)
	progress = math.clamp(progress, 0, 1)
	local eased = progress * progress * (3 - 2 * progress)
	return {
		x = (-spanStuds + 2 * spanStuds * eased),
		y = 7 * math.sin(math.pi * progress),
		progress = progress,
	}
end

-- Item 144: rematch vote bar fractions (ready share + window drain).
function RaceDepth.rematchBarFraction(consentCount: number, needed: number): number
	if 0 >= needed then
		return 0
	end
	return math.clamp(consentCount / needed, 0, 1)
end

function RaceDepth.rematchWindowRemainingFraction(elapsed: number, windowSeconds: number): number
	if 0 >= windowSeconds then
		return 0
	end
	return math.clamp(1 - elapsed / windowSeconds, 0, 1)
end

-- Item 142: shareable party code for the Race Lobby modal.
function RaceDepth.partyCodeFor(mode: string, hostUserId: number): string
	local shortMode = if mode == "team_2v2" then "2V2" elseif mode == "duel" then "DUEL" else "FFA"
	return string.format("RACE-%s-%04d", shortMode, math.abs(math.floor(hostUserId)) % 10000)
end

-- Item 137: a 1v1 duel is ready the moment 2 players queue with bots off.
function RaceDepth.duelReady(queuedCount: number, wantsBots: boolean): boolean
	return queuedCount >= balance.RACES.DUEL_RACERS and wantsBots == false
end

-- Personality fallback for bots created by name only (legacy fixtures).
function RaceDepth.personalityForBotName(name: string): string
	if string.find(name, "Bulldozer") ~= nil or string.find(name, "Blaze") ~= nil then
		return "bulldozer"
	end
	if string.find(name, "Ricochet") ~= nil or string.find(name, "Viper") ~= nil then
		return "ricochet"
	end
	return "ace"
end

-- Item 143: snake-draft 2v2 team balancing by Race Rating + Rocket Tier.
-- Sorted strongest-first, dealt R-B-B-R so pair sums stay even.
function RaceDepth.balanceTeams(players: { BalancePlayer }): { [number]: string }
	local sorted: { BalancePlayer } = {}
	for _, p in players do
		table.insert(sorted, p)
	end
	table.sort(sorted, function(a, b)
		local sa = a.rating + a.tierScore
		local sb = b.rating + b.tierScore
		if sa ~= sb then
			return sa > sb
		end
		return b.userId > a.userId
	end)
	local teams: { [number]: string } = {}
	local pattern = { "red", "blue", "blue", "red" }
	for i, p in sorted do
		teams[p.userId] = pattern[((i - 1) % 4) + 1]
	end
	return teams
end

-- Item 140: distinct Race Superlatives so every podium finisher gets a
-- shoutout: MOST CORES STOLEN, LONGEST CHAIN, FUEL MASTER, MVP.
function RaceDepth.superlativesFor(entries: { SuperlativeInput }): { Superlative }
	local out: { Superlative } = {}
	if #entries == 0 then
		return out
	end
	local byCores: SuperlativeInput? = nil
	local byChain: SuperlativeInput? = nil
	local byFuel: SuperlativeInput? = nil
	local mvp: SuperlativeInput? = nil
	for _, e in entries do
		if e.coresStolen > 0 and (byCores == nil or e.coresStolen > byCores.coresStolen) then
			byCores = e
		end
		if e.maxChainMult > 1 and (byChain == nil or e.maxChainMult > byChain.maxChainMult) then
			byChain = e
		end
		if byFuel == nil or e.fuelRatio > byFuel.fuelRatio then
			byFuel = e
		end
		if e.rank == 1 then
			mvp = e
		end
	end
	if mvp == nil then
		mvp = entries[1]
	end
	local function push(kind: string, label: string, entry: SuperlativeInput?, detail: string)
		if entry ~= nil then
			table.insert(out, {
				kind = kind,
				label = label,
				userId = entry.userId,
				name = entry.name,
				detail = detail,
			})
		end
	end
	if byCores ~= nil then
		push(
			"MOST_CORES_STOLEN",
			"MOST CORES STOLEN",
			byCores,
			string.format("%d cores stolen", byCores.coresStolen)
		)
	end
	if byChain ~= nil then
		push(
			"LONGEST_CHAIN",
			"LONGEST CHAIN",
			byChain,
			string.format("%.0fx chain", byChain.maxChainMult)
		)
	end
	if byFuel ~= nil then
		push(
			"FUEL_MASTER",
			"FUEL MASTER",
			byFuel,
			string.format("%d%% fuel conserved", math.floor(byFuel.fuelRatio * 100 + 0.5))
		)
	end
	if mvp ~= nil then
		push("MVP", "MVP", mvp, string.format("%d pts", math.floor(mvp.score)))
	end
	return out
end

-- Civil-date conversions (Howard Hinnant's algorithms) for the weekly
-- race-wins key: the Monday (ISO week start) of the given UTC date.
local function daysFromCivil(y: number, m: number, d: number): number
	local yAdj = if 2 >= m then y - 1 else y
	local era = math.floor((if yAdj >= 0 then yAdj else yAdj - 399) / 400)
	local yoe = yAdj - era * 400
	local mp = (m + 9) % 12
	local doy = math.floor((153 * mp + 2) / 5) + d - 1
	local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

local function civilFromDays(z0: number): (number, number, number)
	local z = z0 + 719468
	local era = math.floor((if z >= 0 then z else z - 146096) / 146097)
	local doe = z - era * 146097
	local yoe = math.floor(
		(doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365
	)
	local y = yoe + era * 400
	local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
	local mp = math.floor((5 * doy + 2) / 153)
	local d = doy - math.floor((153 * mp + 2) / 5) + 1
	local m = if 10 > mp then mp + 3 else mp - 9
	local yFinal = if 2 >= m then y + 1 else y
	return yFinal, m, d
end

-- Item 148: week key (Monday ISO date) for Weekly Race Wins tracking.
function RaceDepth.weekKeyForDate(utcDate: string): string
	local ys, ms, ds = string.match(utcDate, "^(%d+)-(%d+)-(%d+)$")
	if ys == nil or ms == nil or ds == nil then
		return utcDate
	end
	local ordinal =
		daysFromCivil(tonumber(ys) :: number, tonumber(ms) :: number, tonumber(ds) :: number)
	-- 1970-01-01 (ordinal 0) was a Thursday: Monday-based weekday index.
	local weekdayMon0 = ((ordinal + 3) % 7 + 7) % 7
	local mondayY, mondayM, mondayD = civilFromDays(ordinal - weekdayMon0)
	return string.format("%04d-%02d-%02d", mondayY, mondayM, mondayD)
end

return RaceDepth
