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
	if mult == 85 or mult == 100 or mult == 250 then
		return string.format("%dx AVG RUN • BEST VALUE", mult)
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

--------------------------------------------------------------------------------
-- FP5 Section 9 (items 201-225): monetization funnel & pricing craft.
--------------------------------------------------------------------------------

export type StarterValueItem = {
	id: string,
	label: string,
	detail: string,
}

export type DoubleThisRunPreview = {
	fromRubble: number,
	toRubble: number,
	fromText: string,
	toText: string,
	animationText: string,
}

export type PackRibbon = {
	text: string,
	kind: string,
}

export type FrenzyExtension = {
	show: boolean,
	secondsLeft: number,
	title: string,
	subtitle: string,
}

-- Item 201: Starter Pack popup fires ONCE right after Run 3 settles.
function CurrencyFormat.shouldTriggerStarterPackPopup(
	totalRuns: number,
	starterClaimed: boolean?
): boolean
	if starterClaimed == true then
		return false
	end
	local runs = if isFiniteNumber(totalRuns) then math.floor(totalRuns) else 0
	return runs == 3
end

-- Item 202: "3X VALUE!" side-by-side breakdown of all 4 Starter Pack items.
CurrencyFormat.STARTER_VALUE_HEADER = "3X VALUE!"

function CurrencyFormat.starterPackValueItems(scaledRubble: number?): { StarterValueItem }
	local amount = if scaledRubble ~= nil
		then math.max(0, math.floor(scaledRubble :: number))
		else 250
	return {
		{ id = "skin", label = "Hazard Stripe Skin", detail = "Exclusive skin" },
		{ id = "trail", label = "Flame Trail", detail = "Exclusive trail" },
		{ id = "boost", label = "30m 2x Rubble", detail = "30-min boost" },
		{
			id = "rubble",
			label = "Scaled Rubble Bundle",
			detail = "+" .. CurrencyFormat.formatNumber(amount) .. " RBL",
		},
	}
end

-- Item 203: average of the last 5 settled run payouts (0 when none).
function CurrencyFormat.recentRunAverage5(recentPayouts: { number }?): number
	if type(recentPayouts) ~= "table" or #recentPayouts == 0 then
		return 0
	end
	local start = math.max(1, #recentPayouts - 4)
	local sum = 0
	local count = 0
	for idx = start, #recentPayouts do
		local v = recentPayouts[idx]
		if isFiniteNumber(v) and v >= 0 then
			sum += v
			count += 1
		end
	end
	if count == 0 then
		return 0
	end
	return sum / count
end

-- Item 203: 2x triggers ONLY on a new PB (after Run 1) or >1.5x the
-- 5-run rolling average.
function CurrencyFormat.shouldOffer2xThisRun(
	isNewPB: boolean,
	lifetimeRuns: number,
	finalRubble: number,
	recentPayouts: { number }?
): boolean
	local total = if isFiniteNumber(finalRubble) then math.floor(finalRubble) else 0
	if total < 100 then
		return false
	end
	local runs = if isFiniteNumber(lifetimeRuns) then math.floor(lifetimeRuns) else 0
	if isNewPB and runs >= 2 then
		return true
	end
	local avg5 = CurrencyFormat.recentRunAverage5(recentPayouts)
	return avg5 > 0 and total >= avg5 * 1.5
end

-- Item 203: live doubling preview, e.g. "+1,278 RBL" -> "+2,556 RBL!".
function CurrencyFormat.doubleThisRunPreview(finalRubble: number): DoubleThisRunPreview
	local fromR = math.max(0, sanitizeAmount(finalRubble))
	local toR = fromR * 2
	return {
		fromRubble = fromR,
		toRubble = toR,
		fromText = CurrencyFormat.formatRubbleDelta(fromR),
		toText = CurrencyFormat.formatRubbleDelta(toR),
		animationText = CurrencyFormat.formatRubbleDelta(fromR)
			.. " \u{2192} "
			.. CurrencyFormat.formatRubbleDelta(toR)
			.. "!",
	}
end

-- Item 204: near-miss copy hook, within 300m of PB or next milestone.
function CurrencyFormat.nearMissRefuelLine(
	curDist: number,
	bestDist: number,
	gapMeters: number?
): string?
	local dist = if isFiniteNumber(curDist) then math.max(0, curDist) else 0
	local best = if isFiniteNumber(bestDist) then math.max(0, bestDist) else 0
	local gap = if gapMeters ~= nil and isFiniteNumber(gapMeters)
		then math.max(0, gapMeters :: number)
		else 300
	local bestGap: number? = nil
	if best > dist and (best - dist) <= gap then
		bestGap = best - dist
	end
	local goal = nextMilestoneGoal(dist)
	local mileGap: number? = nil
	if goal > dist and (goal - dist) <= gap then
		mileGap = goal - dist
	end
	if bestGap ~= nil and (mileGap == nil or bestGap < mileGap) then
		return string.format("Only %dm from your Personal Best! Continue?", math.floor(bestGap))
	end
	if mileGap ~= nil then
		return string.format(
			"Only %dm from %sm Milestone! Continue?",
			math.floor(mileGap),
			CurrencyFormat.formatNumber(goal)
		)
	end
	return nil
end

-- Item 206: prominent launch-week anchor price.
function CurrencyFormat.launchWeekSaleText(regularPrice: number, launchWeekPrice: number): string
	return "LAUNCH WEEK SALE: "
		.. CurrencyFormat.formatLaunchWeekPrice(regularPrice, launchWeekPrice)
end

-- Items 209/210: pack ribbons (Most Popular cyan / Best Value gold).
function CurrencyFormat.rubblePackRibbon(scaleRunMultiple: number): PackRibbon?
	local mult = sanitizeAmount(scaleRunMultiple)
	if mult == 30 then
		return { text = "MOST POPULAR", kind = "cyan" }
	end
	if mult == 85 or mult == 250 then
		return { text = "BEST VALUE", kind = "gold" }
	end
	return nil
end

-- Item 217: no Robux popup interrupts active flight (the run-end
-- Emergency Refuel choice is the one intentional exception).
function CurrencyFormat.canPromptRobuxDuringFlight(itemId: string, inFlight: boolean): boolean
	if inFlight ~= true then
		return true
	end
	return itemId == "prod_emergency_refuel"
end

-- Item 208: frenzy thank-you button label.
function CurrencyFormat.frenzyThankLabel(buyerName: string): string
	local name = string.gsub(buyerName or "", "^@", "")
	if name == "" then
		name = "Player"
	end
	return "THANK @" .. name .. "!"
end

-- Item 220: frenzy-extension prompt in the last 60s of a hyped hub.
function CurrencyFormat.frenzyExtensionPrompt(
	frenzyActiveUntil: number,
	now: number,
	hubPlayerCount: number,
	priceRobux: number
): FrenzyExtension
	local remaining = (frenzyActiveUntil or 0) - (now or 0)
	local secondsLeft = if remaining > 0 then math.floor(remaining) else 0
	local hyped = (hubPlayerCount or 0) >= 8
	local show = secondsLeft > 0 and secondsLeft <= 60 and hyped
	return {
		show = show,
		secondsLeft = secondsLeft,
		title = "+15m More Frenzy",
		subtitle = "+15m More Frenzy \u{2022} " .. CurrencyFormat.formatRobux(priceRobux),
	}
end

-- Item 219: VIP Daily Bonus hub indicator copy.
function CurrencyFormat.vipDailyBonusLabel(
	ownsVip: boolean,
	claimedToday: boolean,
	bonusRubble: number?
): string
	if ownsVip ~= true then
		return ""
	end
	if claimedToday == true then
		return "\u{2605} VIP DAILY BONUS CLAIMED \u{2713}"
	end
	local amt = if bonusRubble ~= nil then math.max(0, math.floor(bonusRubble :: number)) else 0
	return "\u{2605} VIP DAILY BONUS \u{2014} "
		.. CurrencyFormat.formatRubbleDelta(amt)
		.. " IN SHOP!"
end

-- Item 221: first-condemn bundle offer gate.
function CurrencyFormat.firstCondemnBundleOffer(
	condemnLevel: number,
	bundleClaimed: boolean?
): boolean
	if bundleClaimed == true then
		return false
	end
	local lvl = if isFiniteNumber(condemnLevel) then math.floor(condemnLevel) else 0
	return lvl >= 1
end
--------------------------------------------------------------------------------
-- FP5 Section 13 (item 320): compact numbers for huge scores (1,250 / 14.5K / 1.2M).
--------------------------------------------------------------------------------
local function compactScaled(scaled: number, suffix: string): string
	local text = string.format("%.1f", scaled)
	if string.sub(text, -2) == ".0" then
		text = string.sub(text, 1, -3)
	end
	return text .. suffix
end

function CurrencyFormat.formatCompactNumber(n: number): string
	local rounded = sanitizeAmount(n)
	local mag = math.abs(rounded)
	if 10000 > mag then
		return CurrencyFormat.formatNumber(rounded)
	end
	local sign = if 0 > rounded then "-" else ""
	if 1000000 > mag then
		return sign .. compactScaled(mag / 1000, "K")
	end
	if 1000000000 > mag then
		return sign .. compactScaled(mag / 1000000, "M")
	end
	return sign .. compactScaled(mag / 1000000000, "B")
end

return CurrencyFormat
