--!strict
--[[
	CurrencyFormat — pure, shared currency & monetization display logic for
	Demolition Day v2.4 Fix Pass 4 (Section 1, rows 1–25).

	Zero Roblox service dependencies so the exact same formatting and
	monetization-clarity math runs in Lune specs, the in-engine SelfTest, and
	every client surface:

	- Rubble NEVER uses the bare "R" abbreviation (row 1). The text fallback is
	  the unmistakable "RBL" suffix (rows 1–2); client UI pairs it with the
	  vector orange/gold cracked brick icon ("rubble_brick" in UiTheme),
	  never a generic coin. Per supervisor ruling, custom PNG art is a (b)
	  deviation — the game's vector/icon system + "RBL" is the shipped art.
	- Robux ALWAYS uses the Robux hex-coin symbol "◆" + amount (row 3), never
	  "R$". The matching vector icon kind is "robux" in UiTheme.
	- Row 5/6 mode pills, row 7/8 Emergency Refuel value copy, row 9/10 locked
	  2x This Run math, row 12 Starter Pack visibility, row 15/16 Rubble Pack
	  tags & launch-week pricing, and row 17/18 Server Frenzy stacking copy all
	  live here so UI surfaces cannot drift apart.
]]

local CurrencyFormat = {}

CurrencyFormat.RUBBLE_ABBREVIATION = "RBL"
CurrencyFormat.RUBBLE_SUFFIX = "RBL"
CurrencyFormat.ROBUX_SYMBOL = "◆"
CurrencyFormat.RUBBLE_ICON_KIND = "rubble_brick"
CurrencyFormat.ROBUX_ICON_KIND = "robux"

export type FrenzyButtonState = {
	active: boolean,
	minutesLeft: number,
	title: string,
	subtitle: string,
}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function sanitizeAmount(n: number): number
	if not isFiniteNumber(n) then
		return 0
	end
	return math.floor(n + 0.5)
end

function CurrencyFormat.formatNumber(n: number): string
	local rounded = sanitizeAmount(n)
	local sign = if rounded < 0 then "-" else ""
	local s = tostring(math.abs(rounded))
	local out = ""
	local len = #s
	for i = 1, len do
		local posFromEnd = len - i + 1
		out ..= string.sub(s, i, i)
		if posFromEnd > 1 and (posFromEnd - 1) % 3 == 0 then
			out ..= ","
		end
	end
	return sign .. out
end

-- "37,809 RBL" — the one canonical Rubble amount format (row 1/2).
function CurrencyFormat.formatRubble(n: number): string
	return CurrencyFormat.formatNumber(n) .. " " .. CurrencyFormat.RUBBLE_ABBREVIATION
end

-- "+7,339 RBL" / "-1,200 RBL" / "+0 RBL" — signed Rubble deltas for payouts,
-- toasts, popups, and the locked 2x This Run bonus (rows 9/10).
function CurrencyFormat.formatRubbleDelta(n: number): string
	local rounded = sanitizeAmount(n)
	if rounded < 0 then
		return "-"
			.. CurrencyFormat.formatNumber(-rounded)
			.. " "
			.. CurrencyFormat.RUBBLE_ABBREVIATION
	end
	return "+" .. CurrencyFormat.formatNumber(rounded) .. " " .. CurrencyFormat.RUBBLE_ABBREVIATION
end

-- "◆ 49" — the one canonical Robux price format (row 3). Never "49 R$".
function CurrencyFormat.formatRobux(n: number): string
	local rounded = sanitizeAmount(n)
	if rounded < 0 then
		return "-" .. CurrencyFormat.ROBUX_SYMBOL .. " " .. CurrencyFormat.formatNumber(-rounded)
	end
	return CurrencyFormat.ROBUX_SYMBOL .. " " .. CurrencyFormat.formatNumber(rounded)
end

function CurrencyFormat.isValidLivePrice(v: any): boolean
	return isFiniteNumber(v) and (v :: number) > 0
end

-- Row 23: a live MarketplaceService:GetProductInfo price wins when usable;
-- otherwise the config price in balance.luau is the fallback. Pure so Lune
-- can pin the precedence without a live MarketplaceService.
function CurrencyFormat.resolveRobuxPrice(configPrice: number, livePrice: any): number
	if CurrencyFormat.isValidLivePrice(livePrice) then
		return sanitizeAmount(livePrice :: number)
	end
	if isFiniteNumber(configPrice) and configPrice >= 0 then
		return sanitizeAmount(configPrice)
	end
	return 0
end

-- Row 314's future SelfTest guard, implemented now: true when a string uses
-- the banned bare "R" Rubble abbreviation (a digit, whitespace, "R" not
-- followed by a letter or "$"). "37,809 RBL" and "◆ 49" are both clean.
function CurrencyFormat.hasBareRubbleAbbreviation(s: string): boolean
	local i = 1
	while i <= #s do
		local digit = string.sub(s, i, i)
		if digit >= "0" and digit <= "9" then
			local j = i + 1
			while j <= #s and string.sub(s, j, j) == " " do
				j += 1
			end
			if j > i + 1 and string.sub(s, j, j) == "R" then
				local nextChar = if j < #s then string.sub(s, j + 1, j + 1) else ""
				local isLetter = (nextChar >= "A" and nextChar <= "Z")
					or (nextChar >= "a" and nextChar <= "z")
				if not isLetter and nextChar ~= "$" then
					return true
				end
			end
			i = j
		else
			i += 1
		end
	end
	return false
end

-- Row 6 mode pill: the flight HUD and Run Complete screen always state which
-- mode you are in, so Daily Course can never be a silent trap (row 5).
function CurrencyFormat.modePillLabel(isCotD: boolean, isLoaner: boolean?, isRace: boolean?): string
	if isRace == true then
		return "MULTIPLAYER RACE"
	end
	if isCotD then
		if isLoaner == false then
			return "DAILY COURSE"
		end
		return "DAILY COURSE • LOANER"
	end
	return "NORMAL RUN"
end

-- Row 5/6: Fly Again on a Daily Course end screen retries the Daily Course
-- only when explicitly chosen; "switch_normal" always lands in a normal run.
function CurrencyFormat.resolveFlyAgainIsCotD(wasCotD: boolean, action: string): boolean
	if action == "switch_normal" or action == "normal" then
		return false
	end
	if action == "retry_daily" or action == "daily" then
		return true
	end
	-- "fly_again" (the primary button): stays in the mode the pill displayed.
	return wasCotD
end

-- FP4 rows 42: distance ladder 500 -> 1,000 -> 2,000 -> 3,500 -> 5,000 -> 10,000m
-- (mirrors balance.MILESTONES distance rungs used by MetaSystem.getNextDistanceMilestone).
local MILESTONE_GOALS = { 500, 1000, 2000, 3500, 5000, 10000 }

local function nextMilestoneGoal(distance: number): number
	for _, goal in MILESTONE_GOALS do
		if distance < goal then
			return goal
		end
	end
	return (math.floor(distance / 2500) + 1) * 2500
end

-- Row 8: exact-value copy for the Emergency Refuel popup, e.g.
-- "Keep your 5x Chain & push past 1,500m!" — chain, distance, and PB aware.
function CurrencyFormat.emergencyRefuelValueLine(
	chainMultiplier: number,
	distance: number,
	bestDistance: number
): string
	local chain = if isFiniteNumber(chainMultiplier)
		then math.max(1, math.floor(chainMultiplier))
		else 1
	local dist = if isFiniteNumber(distance) then math.max(0, distance) else 0
	local best = if isFiniteNumber(bestDistance) then math.max(0, bestDistance) else 0
	local goal = if best > dist then best else nextMilestoneGoal(dist)
	if chain > 1 then
		return string.format(
			"Keep your %dx Chain & push past %sm!",
			chain,
			CurrencyFormat.formatNumber(goal)
		)
	end
	return string.format(
		"Push past %sm — keep this run alive!",
		CurrencyFormat.formatNumber(goal)
	)
end

-- Row 7: "REPAIR +50% HULL & +55% FUEL — ◆ 25" straight from config fractions.
function CurrencyFormat.emergencyRefuelRestoreText(
	fuelFraction: number,
	hullFraction: number,
	priceRobux: number
): string
	local fuelPct = if isFiniteNumber(fuelFraction)
		then math.floor(math.clamp(fuelFraction, 0, 1) * 100 + 0.5)
		else 0
	local hullPct = if isFiniteNumber(hullFraction)
		then math.floor(math.clamp(hullFraction, 0, 1) * 100 + 0.5)
		else 0
	return string.format(
		"REPAIR +%d%% HULL & +%d%% FUEL — %s",
		hullPct,
		fuelPct,
		CurrencyFormat.formatRobux(priceRobux)
	)
end

-- Row 7 eligibility mirror of RunCore.tryEmergencyRefuel's guardrails, for
-- UI/test pre-checks: 1x/run cap, never on Daily Course, never after a
-- ground crash. The server RunCore check stays authoritative.
function CurrencyFormat.canEmergencyRefuel(runLike: { [string]: any }, maxPerRun: number?): boolean
	if runLike.isCotD == true then
		return false
	end
	if runLike.settled == true then
		return false
	end
	if runLike.endReason == "ground" then
		return false
	end
	local used = if type(runLike.emergencyRefuelsUsed) == "number"
		then runLike.emergencyRefuelsUsed
		else 0
	local cap = if type(maxPerRun) == "number" and (maxPerRun :: number) > 0 then maxPerRun else 1
	return used < cap
end

-- Rows 9/10: the 2x This Run bonus is locked to the final post-multiplier
-- run total. Buying it grants exactly this many extra Rubble.
function CurrencyFormat.computeDoubleThisRunBonus(finalRubble: number): number
	return math.max(0, sanitizeAmount(finalRubble))
end

-- Rows 9/10 button label: bonus and total can never disagree because both
-- render the same post-multiplier finalRubble (shown only after count-up).
function CurrencyFormat.formatDoubleThisRunButton(finalRubble: number, priceRobux: number): string
	return string.format(
		"2x (%s) • %s",
		CurrencyFormat.formatRubbleDelta(CurrencyFormat.computeDoubleThisRunBonus(finalRubble)),
		CurrencyFormat.formatRobux(priceRobux)
	)
end

-- Row 12: Starter Pack surfaces only after Run 3 for brand-new accounts and
-- hides permanently once claimed/purchased.
function CurrencyFormat.shouldShowStarterPack(
	totalRuns: number,
	starterClaimed: boolean?,
	starterPurchased: boolean?
): boolean
	if starterClaimed == true or starterPurchased == true then
		return false
	end
	local runs = if isFiniteNumber(totalRuns) then math.floor(totalRuns) else 0
	return runs >= 3
end

function CurrencyFormat.shouldShowStarterPackForProfile(profile: { [string]: any }): boolean
	local totalRuns = 0
	if type(profile.LifetimeRuns) == "number" then
		totalRuns = profile.LifetimeRuns
	elseif type(profile.TotalRuns) == "number" then
		totalRuns = profile.TotalRuns
	end
	return CurrencyFormat.shouldShowStarterPack(
		totalRuns,
		profile.StarterPackClaimed == true,
		profile.StarterPackPurchased == true
	)
end

-- Row 17: the Server Frenzy explainer shown in the confirmation modal.
function CurrencyFormat.frenzyConfirmText(): string
	return "Gives ALL 10 players 2x Rubble for 15 minutes + Hub Fireworks!"
end

-- Rows 17/18: button state for the Hub Frenzy button. When a frenzy is
-- already active the button offers stacking (+15m) instead of going dead.
function CurrencyFormat.frenzyButtonState(
	frenzyActiveUntil: number,
	now: number,
	priceRobux: number
): FrenzyButtonState
	local untilT = if isFiniteNumber(frenzyActiveUntil) then frenzyActiveUntil else 0
	local nowT = if isFiniteNumber(now) then now else 0
	local remaining = untilT - nowT
	if remaining > 0 then
		local minutesLeft = math.max(1, math.ceil(remaining / 60))
		return {
			active = true,
			minutesLeft = minutesLeft,
			title = "2x FRENZY\nACTIVE!",
			subtitle = string.format("ADD +15m • %s", CurrencyFormat.formatRobux(priceRobux)),
		}
	end
	return {
		active = false,
		minutesLeft = 0,
		title = "2x FRENZY\n15 MIN",
		subtitle = CurrencyFormat.formatRobux(priceRobux),
	}
end

-- Row 15: progression-scaled Rubble Pack tags.
function CurrencyFormat.rubblePackTag(scaleRunMultiple: number): string
	local mult = sanitizeAmount(scaleRunMultiple)
	if mult == 30 then
		return "30x AVG RUN • MOST POPULAR"
	end
	if mult == 100 then
		return "100x AVG RUN • BEST VALUE"
	end
	if mult > 0 then
		return string.format("%dx AVG RUN", mult)
	end
	return "RUBBLE PACK"
end

-- Row 16: "~~◆ 249~~ ◆ 149" launch-week strikethrough pricing.
function CurrencyFormat.formatLaunchWeekPrice(regularPrice: number, launchWeekPrice: number): string
	local regular = sanitizeAmount(regularPrice)
	local launch = sanitizeAmount(launchWeekPrice)
	if launch > 0 and launch < regular then
		return string.format(
			"~~%s~~ %s",
			CurrencyFormat.formatRobux(regular),
			CurrencyFormat.formatRobux(launch)
		)
	end
	return CurrencyFormat.formatRobux(regular)
end

-- Aliases (kept naming-flexible for UI surfaces and specs).
CurrencyFormat.rubbleLabel = CurrencyFormat.formatRubble
CurrencyFormat.robuxLabel = CurrencyFormat.formatRobux
CurrencyFormat.formatRobuxPrice = CurrencyFormat.formatRobux
CurrencyFormat.containsBareRubbleAbbreviation = CurrencyFormat.hasBareRubbleAbbreviation
CurrencyFormat.modeLabel = CurrencyFormat.modePillLabel
CurrencyFormat.getModePillText = CurrencyFormat.modePillLabel
CurrencyFormat.doubleThisRunBonus = CurrencyFormat.computeDoubleThisRunBonus
CurrencyFormat.twoXThisRunBonus = CurrencyFormat.computeDoubleThisRunBonus
CurrencyFormat.starterPackVisible = CurrencyFormat.shouldShowStarterPack

return CurrencyFormat
