--!strict
--[[
	Retention — pure retention-loop rules for FP5 items 226-250.

	Covers the Daily Course event presentation (generated name, pilot
	count, percentile rank, target medals), the next-milestone ladder,
	the Session Goal nudge, Personal Records text, login-streak tiles,
	the What's New card, group-perk / like-goal copy, native badge defs,
	D1/D7 cohort outcomes, the Friend-Beat-Your-Record toast rule, and
	the Fly-Again timing budget. Profile-mutating grants live in
	MetaSystem; everything here is read-only over a profile table so the
	same rules run in Lune specs, the server, and the client surfaces.
]]

local balance = require("./balance")
local CanyonGenerator = require("./CanyonGenerator")
local TrackSystem = require("./TrackSystem")
local LiveEvents = require("./LiveEvents")

local Retention = {}

local function numField(profile: { [string]: any }?, key: string): number
	if type(profile) ~= "table" then
		return 0
	end
	local v = profile[key]
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return math.max(0, v)
	end
	return 0
end

local function formatThousands(n: number): string
	local s = tostring(math.floor(n))
	local out = ""
	local count = 0
	for i = #s, 1, -1 do
		local ch = string.sub(s, i, i)
		out = ch .. out
		count += 1
		if count % 3 == 0 and i > 1 then
			out = "," .. out
		end
	end
	return out
end

Retention.formatThousands = formatThousands

--------------------------------------------------------------------------------
-- Item 230: Daily Course event presentation
--------------------------------------------------------------------------------

-- Deterministic canyon number from the daily seed (100-999).
function Retention.dailyCourseNumber(seed: number): number
	return 100 + (math.abs(math.floor(seed)) % 900)
end

local TWIST_BANNERS: { [string]: string } = {
	glass_rush = "GLASS RUSH",
	tanker_canyon = "TANKER CANYON",
	wind_tunnel = "WIND TUNNEL",
	skybridge_alley = "SKYBRIDGE GAUNTLET",
}

-- e.g. "CANYON #142 — SKYBRIDGE GAUNTLET" for the shared daily seed.
function Retention.dailyCourseName(utcDate: string, seed: number?): string
	local dailySeed = if seed ~= nil
		then math.floor(seed :: number)
		else CanyonGenerator.dailySeedForDate(utcDate)
	local twist = CanyonGenerator.dailyTwistForSeed(dailySeed)
	local banner = TWIST_BANNERS[twist.id] or string.upper((string.gsub(twist.id, "_", " ")))
	return string.format("CANYON #%d — %s", Retention.dailyCourseNumber(dailySeed), banner)
end

function Retention.pilotsTodayText(pilotsToday: number): string
	return string.format("%s Pilots Flew Today", formatThousands(pilotsToday))
end

-- Top-percentile rank of myBest inside today's distances (1 = best).
-- Returns nil when nobody has flown yet.
function Retention.percentileTopPercent(myBest: number, distancesToday: { number }): number?
	if #distancesToday == 0 then
		return nil
	end
	local ahead = 0
	for _, d in distancesToday do
		if d > myBest then
			ahead += 1
		end
	end
	local pct = math.ceil(((ahead + 1) / #distancesToday) * 100)
	return math.clamp(pct, 1, 100)
end

function Retention.percentileText(myBest: number, distancesToday: { number }): string
	local pct = Retention.percentileTopPercent(myBest, distancesToday)
	if pct == nil then
		return "Fly today to set your rank!"
	end
	return string.format("Top %d%% Today!", pct)
end

--------------------------------------------------------------------------------
-- Item 231: Bronze / Silver / Gold Daily Course target medals
--------------------------------------------------------------------------------

export type DailyMedalDef = {
	id: string,
	name: string,
	distance: number,
	rubble: number,
	flairId: string?,
}

function Retention.dailyMedals(): { DailyMedalDef }
	return balance.COTD_MEDALS :: { DailyMedalDef }
end

-- Highest medal earned by a distance (nil below Bronze).
function Retention.medalForDistance(distance: number): DailyMedalDef?
	local best: DailyMedalDef? = nil
	for _, medal in Retention.dailyMedals() do
		if distance >= medal.distance then
			best = medal
		end
	end
	return best
end

-- Every medal a distance qualifies for, cheapest first.
function Retention.medalsEarnedBy(distance: number): { DailyMedalDef }
	local out: { DailyMedalDef } = {}
	for _, medal in Retention.dailyMedals() do
		if distance >= medal.distance then
			table.insert(out, medal)
		end
	end
	return out
end

function Retention.dailyMedalText(): string
	local parts: { string } = {}
	for _, medal in Retention.dailyMedals() do
		table.insert(
			parts,
			string.format(
				"%s %sm +%s RBL",
				string.upper(medal.name),
				formatThousands(medal.distance),
				formatThousands(medal.rubble)
			)
		)
	end
	return "DAILY MEDALS: " .. table.concat(parts, " • ")
end

--------------------------------------------------------------------------------
-- Item 239: next-milestone ladder (500 -> 1,000 -> 1,750 -> 2,500 ->
-- 4,000 -> 6,000 -> 10,000m, then +5,000m steps forever — never stuck)
--------------------------------------------------------------------------------

function Retention.nextMilestoneRung(distance: number): number
	local d = math.max(0, distance)
	for _, rung in balance.RETENTION_FP5.NEXT_MILESTONE_LADDER do
		if d < rung then
			return rung
		end
	end
	local top =
		balance.RETENTION_FP5.NEXT_MILESTONE_LADDER[#balance.RETENTION_FP5.NEXT_MILESTONE_LADDER]
	local step = balance.RETENTION_FP5.NEXT_MILESTONE_STEP_BEYOND
	return top + step * (math.floor((d - top) / step) + 1)
end

function Retention.nextMilestoneLabel(distance: number): string
	return string.format(
		"NEXT MILESTONE: %sm",
		formatThousands(Retention.nextMilestoneRung(distance))
	)
end

--------------------------------------------------------------------------------
-- Item 244: Session Goal nudge (one upgrade away from the next tier)
--------------------------------------------------------------------------------

export type SessionGoal = {
	text: string,
	shortfallRubble: number,
	nextTier: number,
	cheapestCost: number,
}

function Retention.sessionGoal(profile: { [string]: any }?): SessionGoal?
	if type(profile) ~= "table" then
		return nil
	end
	local levels = profile.TrackLevels
	if type(levels) ~= "table" then
		return nil
	end
	local total = 0
	for _, lv in levels do
		if type(lv) == "number" and lv == lv and lv > 0 then
			total += math.floor(lv)
		end
	end
	local nextTier: number? = nil
	local levelsNeeded = 0
	for _, entry in TrackSystem.TIER_THRESHOLDS do
		if total < entry.total then
			nextTier = entry.tier
			levelsNeeded = entry.total - total
			break
		end
	end
	if nextTier == nil or levelsNeeded ~= 1 then
		return nil
	end
	local condemnLevel = math.floor(numField(profile, "CondemnLevel"))
	local cheapest: number? = nil
	for _, line in balance.UPGRADE_LINES do
		local cur = math.floor((levels[line.id] :: number?) or 0)
		local cost = TrackSystem.getUpgradeCost(line.id, cur, condemnLevel)
		if cost ~= nil and (cheapest == nil or cost < (cheapest :: number)) then
			cheapest = cost
		end
	end
	if cheapest == nil then
		return nil
	end
	local rubble = math.floor(numField(profile, "Rubble"))
	local shortfall = math.max(0, (cheapest :: number) - rubble)
	local text = if shortfall > 0
		then string.format(
			"Only %s RBL away from Tier %d Rocket!",
			formatThousands(shortfall),
			nextTier :: number
		)
		else string.format("1 upgrade away from Tier %d Rocket!", nextTier :: number)
	return {
		text = text,
		shortfallRubble = shortfall,
		nextTier = nextTier :: number,
		cheapestCost = cheapest :: number,
	}
end
--------------------------------------------------------------------------------
-- Item 240: Personal Records text (per-theme bests, biggest hit, longest
-- 5x Chain duration, fastest 1,000m split)
--------------------------------------------------------------------------------

function Retention.personalRecordsText(profile: { [string]: any }?): string
	local lines: { string } = { "PERSONAL RECORDS" }
	local themeBests = if type(profile) == "table" then profile.ThemeBestDistances else nil
	local themeNames: { string } = {}
	if type(themeBests) == "table" then
		for themeId in themeBests do
			if type(themeId) == "string" then
				table.insert(themeNames, themeId)
			end
		end
	end
	table.sort(themeNames)
	for _, themeId in themeNames do
		local best = 0
		if type(themeBests) == "table" then
			local v = (themeBests :: { [string]: any })[themeId]
			if type(v) == "number" and v == v then
				best = math.max(0, math.floor(v))
			end
		end
		table.insert(
			lines,
			string.format("%s BEST: %sm", string.upper(themeId), formatThousands(best))
		)
	end
	if #themeNames == 0 then
		table.insert(lines, "THEME BESTS: fly a run to set yours!")
	end
	table.insert(
		lines,
		string.format(
			"BIGGEST SINGLE HIT: %s RBL",
			formatThousands(numField(profile, "BestSingleStructurePayout"))
		)
	)
	local fiveX = numField(profile, "LongestFiveXChainSeconds")
	table.insert(
		lines,
		string.format(
			"LONGEST 5X CHAIN: %ss",
			if fiveX > 0 then string.format("%.1f", fiveX) else "—"
		)
	)
	local split = numField(profile, "Fastest1000mSplitSeconds")
	table.insert(
		lines,
		string.format(
			"FASTEST 1,000m SPLIT: %s",
			if split > 0 then string.format("%.1fs", split) else "—"
		)
	)
	return table.concat(lines, "\n")
end

--------------------------------------------------------------------------------
-- Item 229: 7-day login streak tiles (popup + daily tab share these)
--------------------------------------------------------------------------------

export type LoginTile = {
	day: number,
	label: string,
	rubble: number,
	claimed: boolean,
	isToday: boolean,
	isDay7Skin: boolean,
}

function Retention.loginStreakTiles(streakDay: number, canClaimToday: boolean): { LoginTile }
	local tiles: { LoginTile } = {}
	local streak = math.clamp(math.floor(streakDay), 0, 7)
	for _, def in balance.DAILY_LOGIN_REWARDS do
		local isNext = def.day == streak + 1
		table.insert(tiles, {
			day = def.day,
			label = def.label,
			rubble = def.rubble,
			claimed = def.day <= streak,
			isToday = isNext and canClaimToday,
			isDay7Skin = def.cosmeticId ~= nil,
		})
	end
	return tiles
end

--------------------------------------------------------------------------------
-- Item 235: "What's New" card (once per version bump)
--------------------------------------------------------------------------------

export type WhatsNewCard = {
	version: string,
	bullets: { string },
	giftRubble: number,
	claimLabel: string,
}

function Retention.whatsNewCard(profile: { [string]: any }?): WhatsNewCard?
	local def = balance.RETENTION_FP5.WHATS_NEW
	local seen = ""
	if type(profile) == "table" and type(profile.WhatsNewSeenVersion) == "string" then
		seen = profile.WhatsNewSeenVersion :: string
	end
	if seen == def.VERSION then
		return nil
	end
	local bullets: { string } = {}
	for _, b in def.BULLETS do
		if #bullets < 3 then
			table.insert(bullets, b)
		end
	end
	return {
		version = def.VERSION,
		bullets = bullets,
		giftRubble = def.GIFT_RUBBLE,
		claimLabel = string.format("CLAIM +%s RBL UPDATE GIFT!", formatThousands(def.GIFT_RUBBLE)),
	}
end

--------------------------------------------------------------------------------
-- Items 237/238: group perk + like-goal board copy (never gates gameplay)
--------------------------------------------------------------------------------

function Retention.groupPerkText(): string
	return string.format(
		"%s GROUP: free %s nose-art decal for members!",
		string.upper(balance.RETENTION_FP5.GROUP_PERK.GROUP_NAME),
		balance.RETENTION_FP5.GROUP_PERK.GROUP_NAME
	)
end

function Retention.likeGoalText(likeCount: number): string
	local goal = balance.RETENTION_FP5.LIKE_GOAL
	return string.format(
		"%s LIKES: %s / %s — %s Likes → New Redeem Code Unlocked!",
		"FAVORITE & LIKE GOAL",
		formatThousands(likeCount),
		formatThousands(goal.GOAL),
		formatThousands(goal.GOAL)
	)
end

function Retention.likeGoalReached(likeCount: number): boolean
	return likeCount >= balance.RETENTION_FP5.LIKE_GOAL.GOAL
end

--------------------------------------------------------------------------------
-- Item 236: native badge defs + progress values (badgeId = 0 placeholders
-- until Creator Hub creation; GameServer awards only when badgeId > 0)
--------------------------------------------------------------------------------

export type BadgeDef = {
	id: string,
	name: string,
	badgeId: number,
}

function Retention.badgeDefinitions(): { BadgeDef }
	return balance.RETENTION_FP5.BADGES :: { BadgeDef }
end

function Retention.badgeEarned(profile: { [string]: any }, badgeId: string): boolean
	if badgeId == "first_flight" then
		return numField(profile, "LifetimeRuns") >= 1
	elseif badgeId == "first_upgrade" then
		return profile.FirstUpgradeBought == true
	elseif badgeId == "chain_5x_master" then
		return numField(profile, "LifetimeBestChainMultiplier") >= 5
	elseif badgeId == "pilot_1000" then
		return numField(profile, "BestDistance") >= 1000
	elseif badgeId == "legend_5000" then
		return numField(profile, "BestDistance") >= 5000
	elseif badgeId == "first_race_win" then
		return numField(profile, "RacesWon") >= 1
	elseif badgeId == "first_condemn" then
		return numField(profile, "CondemnLevel") >= 1
	elseif badgeId == "core_destroyer" then
		return numField(profile, "LifetimeCoresDestroyed") >= 50
	elseif badgeId == "daily_gold" then
		return profile.CotDGoldEver == true
	elseif badgeId == "frenzy_hero" then
		return profile.FrenzyHeroEarned == true
	elseif badgeId == "cotd_streak_3" then
		return profile.CotDStreakBadgeAwarded == true
	end
	return false
end

--------------------------------------------------------------------------------
-- Item 249: D1/D7 retention cohorts by first-run outcome
--------------------------------------------------------------------------------

function Retention.cohortOutcomes(profile: { [string]: any }?): { string }
	local outcomes: { string } = {}
	if type(profile) ~= "table" then
		return outcomes
	end
	if profile.HasCompletedFirstRun == true then
		table.insert(outcomes, "completed_run_1")
	end
	if profile.FirstUpgradeBought == true then
		table.insert(outcomes, "bought_upgrade_1")
	end
	if profile.TriedRace == true then
		table.insert(outcomes, "tried_race")
	end
	if profile.TriedDailyCourse == true then
		table.insert(outcomes, "tried_daily_course")
	end
	return outcomes
end

Retention.COHORT_OUTCOMES = {
	"completed_run_1",
	"bought_upgrade_1",
	"tried_race",
	"tried_daily_course",
}

--------------------------------------------------------------------------------
-- Item 247: "Friend Beat Your Record!" toast rule. Fires only when a
-- friend's best exceeds both my current best AND the best I had recorded
-- at my last join (LastSeenBestDistance), so it means "while you were
-- away" — never for a friend who was already ahead.
--------------------------------------------------------------------------------

function Retention.friendBeatToast(
	profile: { [string]: any }?,
	friendName: string,
	friendBestDistance: number
): string?
	if type(profile) ~= "table" then
		return nil
	end
	local myBest = numField(profile, "BestDistance")
	local baseline = numField(profile, "LastSeenBestDistance")
	local notifiedBest = numField(profile, "FriendBeatNotifiedBest")
	if myBest <= 0 then
		return nil
	end
	if friendBestDistance <= myBest then
		return nil
	end
	if friendBestDistance <= baseline then
		return nil
	end
	if friendBestDistance <= notifiedBest then
		return nil
	end
	return string.format(
		"Friend Beat Your Record! @%s flew %sm — beat your %sm!",
		friendName,
		formatThousands(friendBestDistance),
		formatThousands(myBest)
	)
end

--------------------------------------------------------------------------------
-- Item 228: Weekly Mega-Contract display text
--------------------------------------------------------------------------------

function Retention.weeklyMegaText(profile: { [string]: any }?, weekKey: string): string
	local def = balance.RETENTION_FP5.WEEKLY_MEGA
	local progress = 0
	if type(profile) == "table" and profile.WeeklyMegaWeek == weekKey then
		progress = math.floor(numField(profile, "WeeklyMegaProgress"))
	end
	local claimed = type(profile) == "table" and profile.WeeklyMegaClaimed == true
	return string.format(
		"WEEKLY MEGA-CONTRACT: %s (%s/%s) — %s RBL + free cosmetic crate%s",
		def.TITLE,
		formatThousands(progress),
		formatThousands(def.TARGET),
		formatThousands(def.REWARD_RUBBLE),
		if claimed then " (claimed!)" else ""
	)
end

--------------------------------------------------------------------------------
-- Item 250: Run-End -> Fly Again budget
--------------------------------------------------------------------------------

function Retention.flyAgainBudgetSeconds(): number
	return balance.RETENTION_FP5.FLY_AGAIN_BUDGET_SECONDS
end

function Retention.flyAgainWithinBudget(elapsedSeconds: number): boolean
	return elapsedSeconds >= 0
		and elapsedSeconds == elapsedSeconds
		and elapsedSeconds <= balance.RETENTION_FP5.FLY_AGAIN_BUDGET_SECONDS
end

-- Item 234: hub update-countdown signage text for a UTC date.
function Retention.updateCountdownText(utcDate: string?): string
	return LiveEvents.nextUpdateCountdownText(utcDate)
end

return Retention
