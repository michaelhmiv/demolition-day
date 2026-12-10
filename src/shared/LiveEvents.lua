--!strict
--[[
	LiveEvents — config-driven live-events table + pre-staged updates
	(FP5 items 234, 241, 242, 243).

	One flag flip turns an event on: every entry starts DISABLED, so the
	shipped economy and generator are untouched until a supervisor flips a
	flag (Weekend 2x Rubble, Glass Madness, Low-Gravity Updrafts). The
	pre-staged Update #1 / Update #2 modules live here behind their own
	feature flags so Week 2 / Week 4 ship by flipping `enabled`, not by
	rewriting systems. All helpers are pure and take an explicit UTC date
	string ("YYYY-MM-DD") so Lune specs can pin every calendar path.
]]

local LiveEvents = {}

export type LiveEventDef = {
	id: string,
	name: string,
	enabled: boolean,
	schedule: string?, -- nil = always on while enabled; "weekend" = Sat/Sun only
	description: string,
	rubbleMultiplier: number,
	glassWeightMult: number,
	updraftLiftMult: number,
}

-- Item 241: the three flip-able live events. Flip `enabled` to true and
-- the effect applies wherever the pure helpers below are consulted:
-- GameCore settle (rubble), CanyonGenerator material weights (glass),
-- RunCore updraft lift. Nil date means "flag state only" (weekend-gated
-- events stay off without a date to check).
local eventsList: { LiveEventDef } = {
	{
		id = "weekend_2x_rubble",
		name = "Weekend 2x Rubble",
		enabled = false,
		schedule = "weekend",
		description = "2x Rubble on run payouts all weekend long.",
		rubbleMultiplier = 2.0,
		glassWeightMult = 1.0,
		updraftLiftMult = 1.0,
	},
	{
		id = "glass_madness",
		name = "Glass Madness",
		enabled = false,
		schedule = nil,
		description = "Glass panels everywhere — chain-warmup heaven.",
		rubbleMultiplier = 1.0,
		glassWeightMult = 1.9,
		updraftLiftMult = 1.0,
	},
	{
		id = "low_gravity_updrafts",
		name = "Low-Gravity Updrafts",
		enabled = false,
		schedule = nil,
		description = "Thermals lift 50% harder — ride the sky.",
		rubbleMultiplier = 1.0,
		glassWeightMult = 1.0,
		updraftLiftMult = 1.5,
	},
}

LiveEvents.EVENTS = eventsList
local eventsById: { [string]: LiveEventDef } = {}
for _, def in LiveEvents.EVENTS do
	eventsById[def.id] = def
end
LiveEvents.EVENTS_BY_ID = eventsById

--------------------------------------------------------------------------------
-- Calendar helpers (pure; Howard Hinnant days-from-civil algorithm)
--------------------------------------------------------------------------------

-- Days since 1970-01-01 for a proleptic Gregorian date.
function LiveEvents.daysFromCivil(y0: number, m: number, d: number): number
	local y = if m >= 3 then y0 else y0 - 1
	local era = math.floor((if y >= 0 then y else y - 399) / 400)
	local yoe = y - era * 400 -- [0, 399]
	local mp = if m > 2 then m - 3 else m + 9 -- Mar=0 .. Feb=11
	local doy = math.floor((153 * mp + 2) / 5) + d - 1
	local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

function LiveEvents.parseUtcDate(utcDate: string?): (number?, number?, number?)
	if type(utcDate) ~= "string" then
		return nil, nil, nil
	end
	local yStr, mStr, dStr = string.match(utcDate, "^(%d%d%d%d)-(%d%d)-(%d%d)$")
	if yStr == nil or mStr == nil or dStr == nil then
		return nil, nil, nil
	end
	local y = tonumber(yStr)
	local m = tonumber(mStr)
	local d = tonumber(dStr)
	if y == nil or m == nil or d == nil then
		return nil, nil, nil
	end
	if m < 1 or m > 12 or d < 1 or d > 31 then
		return nil, nil, nil
	end
	return y, m, d
end

-- Days since epoch for a "YYYY-MM-DD" string (nil when malformed).
function LiveEvents.daysForDate(utcDate: string?): number?
	local y, m, d = LiveEvents.parseUtcDate(utcDate)
	if y == nil or m == nil or d == nil then
		return nil
	end
	return LiveEvents.daysFromCivil(y :: number, m :: number, d :: number)
end

-- Whole days between two UTC dates (later - earlier); nil if either is bad.
function LiveEvents.daysBetween(earlier: string?, later: string?): number?
	local a = LiveEvents.daysForDate(earlier)
	local b = LiveEvents.daysForDate(later)
	if a == nil or b == nil then
		return nil
	end
	return (b :: number) - (a :: number)
end

-- Weekday with Monday=0 .. Sunday=6 (1970-01-01 was a Thursday).
function LiveEvents.weekdayForDate(utcDate: string?): number?
	local days = LiveEvents.daysForDate(utcDate)
	if days == nil then
		return nil
	end
	return ((days :: number) + 3) % 7
end

function LiveEvents.isWeekendDate(utcDate: string?): boolean
	local wd = LiveEvents.weekdayForDate(utcDate)
	return wd == 5 or wd == 6
end

-- Stable week key ("W" + floor(days/7)) for weekly contracts/boards.
function LiveEvents.weekKeyForDate(utcDate: string?): string
	local days = LiveEvents.daysForDate(utcDate)
	if days == nil then
		return "W0"
	end
	return "W" .. tostring(math.floor((days :: number) / 7))
end
--------------------------------------------------------------------------------
-- Event resolution (item 241)
--------------------------------------------------------------------------------

function LiveEvents.isEventActive(def: LiveEventDef, utcDate: string?): boolean
	if def.enabled ~= true then
		return false
	end
	if def.schedule == "weekend" then
		return LiveEvents.isWeekendDate(utcDate)
	end
	return true
end

function LiveEvents.activeEvents(utcDate: string?): { LiveEventDef }
	local out: { LiveEventDef } = {}
	for _, def in LiveEvents.EVENTS do
		if LiveEvents.isEventActive(def, utcDate) then
			table.insert(out, def)
		end
	end
	return out
end

-- Product of multipliers across active events (1.0 when none are on).
function LiveEvents.rubbleMultiplierForDate(utcDate: string?): number
	local mult = 1.0
	for _, def in LiveEvents.activeEvents(utcDate) do
		mult *= def.rubbleMultiplier
	end
	return mult
end

function LiveEvents.glassWeightMultForDate(utcDate: string?): number
	local mult = 1.0
	for _, def in LiveEvents.activeEvents(utcDate) do
		mult *= def.glassWeightMult
	end
	return mult
end

function LiveEvents.updraftLiftMultForDate(utcDate: string?): number
	local mult = 1.0
	for _, def in LiveEvents.activeEvents(utcDate) do
		mult *= def.updraftLiftMult
	end
	return mult
end

--------------------------------------------------------------------------------
-- Pre-staged updates (items 242/243). Feature-flagged data only: flipping
-- `enabled` surfaces the skins/contracts in helpers below; the Week 4
-- boss-core archetype and ranked ladder activate with the same flip.
--------------------------------------------------------------------------------

export type PrestagedUpdateDef = {
	id: string,
	name: string,
	week: number,
	enabled: boolean,
	description: string,
	skinIds: { string },
	contractTemplates: { { [string]: any } },
	bossCore: { [string]: any }?,
	rankedSeasons: { [string]: any }?,
}

local prestagedList: { PrestagedUpdateDef } = {
	{
		id = "update_1_industrial_volcano",
		name = "Industrial Volcano Stretch",
		week = 2,
		enabled = false,
		description = "Week 2: Industrial Volcano Stretch + 2 Skins + 3 Contracts.",
		skinIds = { "volcano_iron", "obsidian_vent" },
		contractTemplates = {
			{
				id = "volcano_glass_20",
				metric = "glass_broken",
				target = 20,
				rewardRubble = 60,
				title = "Shatter 20 Volcano Glass Panels",
				difficulty = "easy",
			},
			{
				id = "volcano_wood_10",
				metric = "wood_broken",
				target = 10,
				rewardRubble = 70,
				title = "Smash 10 Scorched Frames",
				difficulty = "medium",
			},
			{
				id = "volcano_cores_2",
				metric = "cores_destroyed",
				target = 2,
				rewardRubble = 130,
				title = "Destroy 2 Volcano Cores",
				difficulty = "stretch",
			},
		},
	},
	{
		id = "update_2_boss_megacore",
		name = "Boss Mega-Core Event",
		week = 4,
		enabled = false,
		description = "Week 4: Boss Mega-Core Event + 2v2 Ranked Seasons.",
		skinIds = {},
		contractTemplates = {},
		bossCore = {
			healthMult = 6.0,
			rubbleMult = 4.0,
			chainWindowSeconds = 4.0,
		},
		rankedSeasons = {
			seasonWeeks = 4,
			ratingFloor = 100,
		},
	},
}

LiveEvents.PRESTAGED_UPDATES = prestagedList
local prestagedById: { [string]: PrestagedUpdateDef } = {}
for _, def in LiveEvents.PRESTAGED_UPDATES do
	prestagedById[def.id] = def
end
LiveEvents.PRESTAGED_BY_ID = prestagedById
function LiveEvents.prestagedUpdate(id: string): PrestagedUpdateDef?
	return LiveEvents.PRESTAGED_BY_ID[id]
end

function LiveEvents.isPrestagedEnabled(id: string): boolean
	local def = LiveEvents.PRESTAGED_BY_ID[id]
	return def ~= nil and def.enabled == true
end

-- Item 242: Update #1 pools join the contract rotation only while its
-- feature flag is on (plus the 2 prestaged skins ride the same flag).
function LiveEvents.update1Enabled(): boolean
	return LiveEvents.isPrestagedEnabled("update_1_industrial_volcano")
end

function LiveEvents.update1ContractTemplates(): { { [string]: any } }
	local def = LiveEvents.PRESTAGED_BY_ID["update_1_industrial_volcano"]
	if def == nil or def.enabled ~= true then
		return {}
	end
	return def.contractTemplates
end

function LiveEvents.update1SkinIds(): { string }
	local def = LiveEvents.PRESTAGED_BY_ID["update_1_industrial_volcano"]
	if def == nil or def.enabled ~= true then
		return {}
	end
	return def.skinIds
end

-- Item 243: Update #2 boss core + ranked seasons behind the Week 4 flag.
function LiveEvents.update2Enabled(): boolean
	return LiveEvents.isPrestagedEnabled("update_2_boss_megacore")
end

function LiveEvents.bossCoreDef(): { [string]: any }?
	if not LiveEvents.update2Enabled() then
		return nil
	end
	local def = LiveEvents.PRESTAGED_BY_ID["update_2_boss_megacore"]
	if def == nil then
		return nil
	end
	return def.bossCore
end

function LiveEvents.rankedSeasonActive(): boolean
	return LiveEvents.update2Enabled()
end

--------------------------------------------------------------------------------
-- Update countdown signage (item 234): days until the next Friday update
-- slot, labelled with the next prestaged update's banner name.
--------------------------------------------------------------------------------

LiveEvents.NEXT_UPDATE_LABEL = "VOLCANO CANYON"
LiveEvents.NEXT_UPDATE_WEEKDAY = 4 -- Friday (Monday=0)

function LiveEvents.daysUntilNextUpdate(utcDate: string?): number
	local wd = LiveEvents.weekdayForDate(utcDate)
	if wd == nil then
		return 5
	end
	local delta = (LiveEvents.NEXT_UPDATE_WEEKDAY - (wd :: number)) % 7
	return delta
end

function LiveEvents.nextUpdateCountdownText(utcDate: string?): string
	local days = LiveEvents.daysUntilNextUpdate(utcDate)
	if days == 0 then
		return "UPDATE DAY TODAY: " .. LiveEvents.NEXT_UPDATE_LABEL .. "!"
	end
	if days == 1 then
		return "NEXT UPDATE IN 1 DAY: " .. LiveEvents.NEXT_UPDATE_LABEL .. "!"
	end
	return string.format("NEXT UPDATE IN %d DAYS: %s!", days, LiveEvents.NEXT_UPDATE_LABEL)
end

return LiveEvents
