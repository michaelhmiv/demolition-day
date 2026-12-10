--!strict
--[[
	GarageLayout — pure shared rules for the Rocket Garage & Visual Morphing
	overhaul (Fix Pass 4 §6, rows 161–190).

	Zero Roblox service dependencies so the same numbers the Garage surface
	lays out with can be asserted in Lune specs and the in-engine SelfTest:

	- Row 161: Garage ViewportFrame camera — 40° FOV, distance solved so the
	  rocket fills ~75% of the preview height with breathing room.
	- Row 162: studio 3-point lighting rig + turntable disc spec.
	- Rows 164/165/166: six core stat pills (FUEL, HULL, SPEED, DAMAGE,
	  TURN, MAGNET) that always read live TrackSystem stats, plus green
	  "+delta" previews for the selected upgrade.
	- Row 167/178: every upgrade line of a track is listed (unmaxed first,
	  maxed lines sink to the bottom of the scroll list).
	- Rows 171/172/173: tier-milestone nodes at 10/20/30/40, per-track
	  qualitative-behavior lines for the "?" modal, and the NEW ABILITY
	  banner text.
	- Row 175/176: BUY +1 / BUY +5 / BUY MAX labels with the Rubble brick
	  format ("RBL"), all settled through one server remote per click.
	- Row 179: Tier Evolution progress text (Tier 0 ▸ 1 ▸ 2 ▸ 3 ▸ 4).
	- Row 180: owned-cosmetic cycle options for the in-Garage EQUIP toggles.
	- Row 181: loadout name presets + icon picker validation/cycling.
	- Row 182: track-tab completion text ("ENGINE ✓" / "WARHEAD 30/100").
	- Row 183: per-track right-panel tint colors.
	- Row 185: "current → next (+delta)" next-level-effect arrow text.
	- Row 186/188/189: Launch↔Loadout gap, animated Rubble counter timing,
	  and the BACK TO HUB fade budget (no black flash).
]]

local balance = require("./balance")
local CurrencyFormat = require("./CurrencyFormat")
local TrackSystem = require("./TrackSystem")

local GarageLayout = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function clamp01(v: number): number
	if not isFiniteNumber(v) then
		return 0
	end
	return math.clamp(v, 0, 1)
end

--------------------------------------------------------------------------------
-- Rows 161/162: 3D preview camera, turntable, studio lights
--------------------------------------------------------------------------------
GarageLayout.VIEWPORT_FOV = 40 -- row 161: ~40° so the rocket fills the frame
GarageLayout.VIEWPORT_FILL_FRACTION = 0.75 -- row 161: ~75% of preview height
GarageLayout.ROCKET_CENTER_Y = 0.2
GarageLayout.TURNTABLE_DISC_DIAMETER = 7.5
GarageLayout.TURNTABLE_DISC_THICKNESS = 0.35
GarageLayout.TURNTABLE_GAP_STUDS = 0.35
GarageLayout.TURNTABLE_RIM_DIAMETER = 8.1

export type StudioLightDef = {
	name: string,
	x: number,
	y: number,
	z: number,
	r: number,
	g: number,
	b: number,
	brightness: number,
	rangeStuds: number,
}

-- Row 162: 3-point studio rig (warm key, cool fill, cyan rim).
GarageLayout.STUDIO_LIGHTS = {
	{
		name = "KeyLight",
		x = 6,
		y = 7,
		z = 8,
		r = 255,
		g = 240,
		b = 214,
		brightness = 2.2,
		rangeStuds = 34,
	},
	{
		name = "FillLight",
		x = -7,
		y = 3,
		z = 8,
		r = 190,
		g = 220,
		b = 255,
		brightness = 1.3,
		rangeStuds = 30,
	},
	{
		name = "RimLight",
		x = 0,
		y = 6,
		z = -9,
		r = 110,
		g = 225,
		b = 255,
		brightness = 2.0,
		rangeStuds = 34,
	},
} :: { StudioLightDef }

-- Upright rocket height in studs for a chassis tier. Mirrors the shared
-- RocketVisuals builder: fuselage length 6.2 + 0.55/tier, plus nose tip
-- ahead and nozzle behind (~3.3 studs total overhang).
function GarageLayout.rocketHeightStuds(chassisTier: number): number
	local tier = if isFiniteNumber(chassisTier)
		then math.clamp(math.floor(chassisTier), 0, 5)
		else 0
	local fuseLen = 6.2 + tier * 0.55
	return fuseLen + 3.3
end

-- Row 161: camera distance solving fill = (height/2) / (dist * tan(fov/2)).
function GarageLayout.garageCameraDistance(heightStuds: number): number
	local h = if isFiniteNumber(heightStuds) and heightStuds > 0
		then heightStuds
		else GarageLayout.rocketHeightStuds(0)
	local halfTan = math.tan(math.rad(GarageLayout.VIEWPORT_FOV / 2))
	return (h / 2) / halfTan / GarageLayout.VIEWPORT_FILL_FRACTION
end

export type GarageCameraSpec = {
	fov: number,
	distance: number,
	heightStuds: number,
	camY: number,
	lookY: number,
	fillFraction: number,
}

function GarageLayout.garageCamera(chassisTier: number): GarageCameraSpec
	local height = GarageLayout.rocketHeightStuds(chassisTier)
	local dist = GarageLayout.garageCameraDistance(height)
	return {
		fov = GarageLayout.VIEWPORT_FOV,
		distance = dist,
		heightStuds = height,
		camY = GarageLayout.ROCKET_CENTER_Y + 0.9,
		lookY = GarageLayout.ROCKET_CENTER_Y + 0.2,
		fillFraction = GarageLayout.VIEWPORT_FILL_FRACTION,
	}
end

-- The fraction of the view height the rocket actually occupies at a given
-- distance/FOV (>= 0.75 would crop; the solved distance lands on 0.75).
function GarageLayout.viewportFillFraction(
	heightStuds: number,
	distance: number,
	fov: number
): number
	if not isFiniteNumber(heightStuds) or not isFiniteNumber(distance) or distance <= 0 then
		return 0
	end
	local f = if isFiniteNumber(fov) and fov > 0 then fov else GarageLayout.VIEWPORT_FOV
	return (heightStuds / 2) / (distance * math.tan(math.rad(f / 2)))
end

-- Row 162: Y center of the turntable disc under the upright rocket.
function GarageLayout.turntableDiscY(chassisTier: number): number
	local tier = if isFiniteNumber(chassisTier)
		then math.clamp(math.floor(chassisTier), 0, 5)
		else 0
	local fuseLen = 6.2 + tier * 0.55
	local bottomY = GarageLayout.ROCKET_CENTER_Y - (fuseLen / 2 + 1.0)
	return bottomY - GarageLayout.TURNTABLE_GAP_STUDS - GarageLayout.TURNTABLE_DISC_THICKNESS / 2
end

GarageLayout.TURNTABLE_SPIN_RADIANS_PER_SEC = 0.65
GarageLayout.BOLT_ON_FLASH_SECONDS = 0.35 -- row 169
GarageLayout.BOLT_ON_BURST_SECONDS = 0.5 -- row 169

--------------------------------------------------------------------------------
-- Rows 164/165/166: six core stat pills + live delta previews.
-- Every value reads straight from TrackSystem.computeStats output, so the
-- pills can never freeze (the old SPLASH: 0.0 pill read a stat that only
-- exists after buying splash_radius; DAMAGE reads mass class, which is
-- live from Run 1 and moves with every Warhead purchase — row 164).
--------------------------------------------------------------------------------
GarageLayout.STAT_PILL_IDS = { "fuel", "hull", "speed", "damage", "turn", "magnet" } :: { string }

GarageLayout.STAT_PILL_LABELS = {
	fuel = "FUEL",
	hull = "HULL",
	speed = "SPEED",
	damage = "DAMAGE",
	turn = "TURN",
	magnet = "MAGNET",
} :: { [string]: string }

local function statValue(stats: any, id: string): number
	if type(stats) ~= "table" then
		return 0
	end
	local v: any = nil
	if id == "fuel" then
		v = stats.fuelCapacity
	elseif id == "hull" then
		v = stats.maxIntegrity
	elseif id == "speed" then
		v = stats.cruiseSpeed
	elseif id == "damage" then
		v = stats.massClass
	elseif id == "turn" then
		v = stats.turnRate
	elseif id == "magnet" then
		v = stats.magnetRadius
	end
	return if isFiniteNumber(v) then v :: number else 0
end

GarageLayout.statPillValue = statValue

local function formatStatValue(id: string, value: number): string
	if id == "damage" or id == "magnet" then
		return string.format("%.1f", value)
	end
	return tostring(math.floor(value + 0.5))
end

GarageLayout.formatStatValue = formatStatValue

function GarageLayout.formatStatPill(id: string, stats: any): string
	local label = GarageLayout.STAT_PILL_LABELS[id] or string.upper(id)
	return string.format("%s: %s", label, formatStatValue(id, statValue(stats, id)))
end

-- Row 166: green preview for the selected card, e.g. "SPEED: 56 → 61 (+5)".
-- Falls back to the plain pill when the purchase would not move the stat.
function GarageLayout.formatStatDelta(id: string, currentStats: any, nextStats: any): string
	local cur = statValue(currentStats, id)
	local nxt = statValue(nextStats, id)
	local label = GarageLayout.STAT_PILL_LABELS[id] or string.upper(id)
	local delta = nxt - cur
	if not isFiniteNumber(delta) or math.abs(delta) < 0.05 then
		return string.format("%s: %s", label, formatStatValue(id, cur))
	end
	local deltaText = formatStatValue(id, math.abs(delta))
	return string.format(
		"%s: %s → %s (+%s)",
		label,
		formatStatValue(id, cur),
		formatStatValue(id, nxt),
		deltaText
	)
end

-- Row 185: "320 Fuel → 342 Fuel (+22)" from two describeLineStat strings.
-- Strips a trailing "(+N)" from the CURRENT text only (the next text keeps
-- its own delta), and is a no-op for formats without a bracketed delta.
function GarageLayout.nextLevelArrowText(currentText: string, nextText: string): string
	if currentText == "" then
		return nextText
	end
	if nextText == "" then
		return currentText
	end
	local shortCurrent = string.gsub(currentText, "%s%(%+.-%)$", "")
	return shortCurrent .. " → " .. nextText
end

--------------------------------------------------------------------------------
-- Rows 167/178: all lines exposed, maxed sink to the bottom.
--------------------------------------------------------------------------------
function GarageLayout.sortedDisplayLines(
	trackId: string,
	levels: { [string]: number }?
): { balance.UpgradeLineDef }
	local unmaxed: { balance.UpgradeLineDef } = {}
	local maxed: { balance.UpgradeLineDef } = {}
	for _, line in balance.UPGRADE_LINES do
		if line.trackId == trackId then
			local lvl = 0
			if type(levels) == "table" and type(levels[line.id]) == "number" then
				lvl = math.floor(levels[line.id] :: number)
			end
			if lvl >= line.maxLevel then
				table.insert(maxed, line)
			else
				table.insert(unmaxed, line)
			end
		end
	end
	for _, line in maxed do
		table.insert(unmaxed, line)
	end
	return unmaxed
end

--------------------------------------------------------------------------------
-- Rows 171/172/173: tier milestones, behaviors modal, unlock banner.
--------------------------------------------------------------------------------
GarageLayout.MILESTONE_NODE_LEVELS = { 10, 20, 30, 40 } :: { number }

function GarageLayout.milestoneNodeFractions(
	trackMax: number
): { { level: number, fraction: number } }
	local nodes: { { level: number, fraction: number } } = {}
	local maxv = if isFiniteNumber(trackMax) and trackMax > 0 then math.floor(trackMax) else 0
	for _, lvl in GarageLayout.MILESTONE_NODE_LEVELS do
		if lvl <= maxv then
			table.insert(nodes, { level = lvl, fraction = lvl / maxv })
		end
	end
	return nodes
end

function GarageLayout.milestoneFraction(trackSum: number, denominator: number): number
	if not isFiniteNumber(denominator) or denominator <= 0 then
		return 0
	end
	if not isFiniteNumber(trackSum) then
		return 0
	end
	return clamp01(trackSum / denominator)
end

export type TierBehaviorLine = {
	id: string,
	name: string,
	requiredTrackLevelSum: number,
	unlocked: boolean,
	description: string,
	line: string,
}

-- Row 172: the four qualitative behaviors of one track, LOCKED vs UNLOCKED.
function GarageLayout.tierBehaviorLines(trackId: string, trackSum: number): { TierBehaviorLine }
	local lines: { TierBehaviorLine } = {}
	local sum = if isFiniteNumber(trackSum) then math.floor(trackSum) else 0
	for _, def in balance.TIER_BEHAVIORS do
		if def.trackId == trackId then
			local unlocked = sum >= def.requiredTrackLevelSum
			table.insert(lines, {
				id = def.id,
				name = def.name,
				requiredTrackLevelSum = def.requiredTrackLevelSum,
				unlocked = unlocked,
				description = def.description,
				line = string.format(
					"%s %s (%d): %s",
					if unlocked then "✓" else "🔒",
					string.upper(def.name),
					def.requiredTrackLevelSum,
					def.description
				),
			})
		end
	end
	return lines
end

-- Row 173: celebratory banner shown the moment a tier threshold is crossed.
function GarageLayout.newAbilityText(behaviorName: string): string
	return string.format("★ NEW ABILITY UNLOCKED: %s!", string.upper(behaviorName))
end

-- Row 182: tab completion text with the exact live fraction.
function GarageLayout.trackTabText(label: string, trackSum: number, trackMax: number): string
	local maxv = if isFiniteNumber(trackMax) and trackMax > 0 then math.floor(trackMax) else 0
	local sum = if isFiniteNumber(trackSum) then math.max(0, math.floor(trackSum)) else 0
	if maxv > 0 and sum >= maxv then
		return label .. " ✓"
	end
	return string.format("%s %d/%d", label, sum, maxv)
end

-- Row 179: Tier Evolution progress under the chassis name. The morph tiers
-- are 0..4 (five chassis stages); thresholds mirror TrackSystem.
function GarageLayout.tierEvolutionText(
	totalLevel: number,
	maxTotal: number,
	chassisTier: number
): string
	local tot = if isFiniteNumber(totalLevel) then math.max(0, math.floor(totalLevel)) else 0
	local mx = if isFiniteNumber(maxTotal) then math.max(0, math.floor(maxTotal)) else 0
	local tier = if isFiniteNumber(chassisTier)
		then math.clamp(math.floor(chassisTier), 0, 5)
		else 0
	-- FP5 item 114: the ladder gains its T5 rung only once a Prestige Apex
	-- chassis exists; lower tiers keep the pinned T0..T4 string.
	local ladder = if tier >= 5 then "T0▸T1▸T2▸T3▸T4▸T5" else "T0▸T1▸T2▸T3▸T4"
	return string.format("TIER EVOLUTION %s • TIER %d • %d/%d", ladder, tier, tot, mx)
end

--------------------------------------------------------------------------------
-- Rows 175/176: BUY +1 / BUY +5 / BUY MAX (one server remote per click).
--------------------------------------------------------------------------------
GarageLayout.BUY_MODES = { "single", "five", "max" } :: { string }
GarageLayout.BUY_STEP = 5

function GarageLayout.nextBuyMode(mode: string): string
	for i, m in GarageLayout.BUY_MODES do
		if m == mode then
			return GarageLayout.BUY_MODES[(i % #GarageLayout.BUY_MODES) + 1]
		end
	end
	return "single"
end

function GarageLayout.buyModeButtonText(mode: string): string
	if mode == "five" then
		return "BUY +5"
	end
	if mode == "max" then
		return "BUY MAX ✓"
	end
	return "BUY 1x"
end

-- Row 175: "BUY +1 • 1,025 RBL" / "BUY +4 • 4,350 RBL" (brick icon format).
function GarageLayout.buyButtonText(mode: string, levelsToBuy: number, costRubble: number): string
	local cost = if isFiniteNumber(costRubble) then math.max(0, math.floor(costRubble)) else 0
	local levels = if isFiniteNumber(levelsToBuy) then math.floor(levelsToBuy) else 0
	if mode == "single" then
		return string.format("BUY +1 • %s", CurrencyFormat.formatRubble(cost))
	end
	if levels <= 0 then
		levels = if mode == "five" then GarageLayout.BUY_STEP else 1
	end
	return string.format("BUY +%d • %s", levels, CurrencyFormat.formatRubble(cost))
end

--------------------------------------------------------------------------------
-- Row 180: in-Garage cosmetic quick-toggle cycles.
--------------------------------------------------------------------------------
function GarageLayout.cosmeticCycleOptions(owned: any): { string }
	local options: { string } = { "" }
	local keys: { string } = {}
	if type(owned) == "table" then
		for k, v in owned do
			if type(k) == "string" and v == true then
				table.insert(keys, k)
			end
		end
	end
	table.sort(keys)
	for _, k in keys do
		table.insert(options, k)
	end
	return options
end

function GarageLayout.nextCosmeticInCycle(owned: any, currentId: string?): string
	local options = GarageLayout.cosmeticCycleOptions(owned)
	local idx = 1
	for i, id in options do
		if id == currentId then
			idx = i
			break
		end
	end
	return options[(idx % #options) + 1]
end

function GarageLayout.cosmeticButtonText(slotLabel: string, currentId: string?): string
	if currentId == nil or currentId == "" then
		return slotLabel .. ": DEFAULT"
	end
	return slotLabel .. ": " .. string.upper(currentId)
end

--------------------------------------------------------------------------------
-- Row 181: loadout rename presets + icon picker.
--------------------------------------------------------------------------------
GarageLayout.LOADOUT_ICONS =
	{ "★", "⚡", "🛡", "🎯", "🔥", "💎", "🚀", "👑" } :: { string }
GarageLayout.LOADOUT_NAME_PRESETS =
	{ "SPRINT", "RAMMER", "PINBALL", "MARATHON", "BRUISER", "GHOST", "APEX", "TOWER" } :: { string }

function GarageLayout.isValidLoadoutIcon(icon: any): boolean
	if type(icon) ~= "string" then
		return false
	end
	for _, candidate in GarageLayout.LOADOUT_ICONS do
		if candidate == icon then
			return true
		end
	end
	return false
end

-- Filter-safe rename: letters/digits/spaces/dashes/underscores only,
-- trimmed, collapsed whitespace, capped at 18 chars. "" means invalid.
function GarageLayout.sanitizeLoadoutName(name: any): string
	if type(name) ~= "string" then
		return ""
	end
	local cleaned = string.gsub(name, "[^%w _%-]", "")
	cleaned = string.gsub(cleaned, "^%s+", "")
	cleaned = string.gsub(cleaned, "%s+$", "")
	cleaned = string.gsub(cleaned, "%s+", " ")
	if #cleaned > 18 then
		cleaned = string.sub(cleaned, 1, 18)
		cleaned = string.gsub(cleaned, "%s+$", "")
	end
	return string.upper(cleaned)
end

function GarageLayout.nextLoadoutNamePreset(currentName: string?): string
	local idx = 0
	if type(currentName) == "string" then
		local wanted = GarageLayout.sanitizeLoadoutName(currentName)
		for i, preset in GarageLayout.LOADOUT_NAME_PRESETS do
			if preset == wanted then
				idx = i
				break
			end
		end
	end
	return GarageLayout.LOADOUT_NAME_PRESETS[(idx % #GarageLayout.LOADOUT_NAME_PRESETS) + 1]
end

function GarageLayout.nextLoadoutIcon(currentIcon: string?): string
	local idx = 0
	if type(currentIcon) == "string" then
		for i, icon in GarageLayout.LOADOUT_ICONS do
			if icon == currentIcon then
				idx = i
				break
			end
		end
	end
	return GarageLayout.LOADOUT_ICONS[(idx % #GarageLayout.LOADOUT_ICONS) + 1]
end

function GarageLayout.loadoutButtonText(
	slot: number,
	isActive: boolean,
	savedName: string?,
	savedIcon: string?
): string
	local n = if isFiniteNumber(slot) then math.max(1, math.floor(slot)) else 1
	local cleanName = GarageLayout.sanitizeLoadoutName(savedName)
	local isDefaultName = cleanName == ""
		or cleanName == ("LOADOUT " .. tostring(n))
		or cleanName == ("BUILD " .. tostring(n))
	if isDefaultName then
		return (if isActive then "✓ BUILD " else "BUILD ") .. tostring(n)
	end
	local icon = if GarageLayout.isValidLoadoutIcon(savedIcon) then savedIcon :: string else "★"
	return string.format("%s %s%s", icon, cleanName, if isActive then " ✓" else "")
end

--------------------------------------------------------------------------------
-- Row 183: track tints for the right-side upgrade panel.
--------------------------------------------------------------------------------
GarageLayout.TRACK_TINTS = {
	engine = { 255, 166, 60 }, -- amber
	hull = { 70, 200, 255 }, -- cyan
	warhead = { 232, 70, 85 }, -- crimson
	guidance = { 70, 220, 150 }, -- emerald
} :: { [string]: { number } }

function GarageLayout.trackTint(trackId: string): { number }
	return GarageLayout.TRACK_TINTS[trackId] or { 120, 140, 170 }
end

--------------------------------------------------------------------------------
-- Rows 186/188/189: separation gap, animated counter, back fade.
--------------------------------------------------------------------------------
GarageLayout.LAUNCH_LOADOUT_GAP_PX = 16 -- row 186
GarageLayout.RUBBLE_ANIM_SECONDS = 0.45 -- row 188
GarageLayout.BACK_TO_HUB_FADE_SECONDS = 0.22 -- row 189

function GarageLayout.animatedRubbleValue(
	fromValue: number,
	toValue: number,
	elapsed: number
): number
	local from = if isFiniteNumber(fromValue) then fromValue else 0
	local to = if isFiniteNumber(toValue) then toValue else 0
	local t =
		clamp01((if isFiniteNumber(elapsed) then elapsed else 0) / GarageLayout.RUBBLE_ANIM_SECONDS)
	return math.floor(from + (to - from) * t + 0.5)
end

--------------------------------------------------------------------------------
-- FP5 Section 5 (items 101-125): build identity Garage presentation rules.
--------------------------------------------------------------------------------

-- Item 110: 4-bar rocket profile (ENDURANCE / ARMOR / FIREPOWER / AGILITY)
-- as 0..1 fractions of a maxed reference build, read off live stats.
export type RadarProfile = {
	endurance: number,
	armor: number,
	firepower: number,
	agility: number,
}

function GarageLayout.radarProfile(stats: any): RadarProfile
	local function num(field: string): number
		if type(stats) ~= "table" then
			return 0
		end
		local v: any = stats[field]
		return if isFiniteNumber(v) then v :: number else 0
	end
	local endurance = clamp01(num("fuelCapacity") / 340)
	local armor = clamp01((num("maxIntegrity") + num("flatArmor") * 4) / 520)
	local firepower = clamp01(
		(num("massClass") - 1) / 3.6 * 0.45
			+ num("splashRadius") / 11 * 0.30
			+ num("weakPointBonus") / 1.2 * 0.25
	)
	local agility = clamp01(
		(num("turnRate") - 32) / 52 * 0.55
			+ (num("magnetRadius") - 10.5) / 16 * 0.25
			+ (num("throttleResponse") - 1) / 1.6 * 0.20
			+ 0.05
	)
	return {
		endurance = endurance,
		armor = armor,
		firepower = firepower,
		agility = agility,
	}
end

GarageLayout.RADAR_LABELS = { "ENDURANCE", "ARMOR", "FIREPOWER", "AGILITY" } :: { string }

-- Item 112: Upgrade Recommendation for brand-new pilots (first 5 runs):
-- the cheapest affordable high-value line, nil once tooled up or broke.
GarageLayout.RECOMMENDED_FIRST_RUNS = balance.BUILD.TEST_FLIGHT_RECOMMEND_RUNS
GarageLayout.HIGH_VALUE_LINE_ORDER = {
	"tank_capacity",
	"max_integrity",
	"mass_class",
	"turn_rate",
	"fuel_efficiency",
	"throttle_power",
	"flat_armor",
} :: { string }

function GarageLayout.recommendedLineId(
	levels: { [string]: number }?,
	rubble: number,
	lifetimeRuns: number,
	condemnLevel: number?
): string?
	local runs = if isFiniteNumber(lifetimeRuns) then math.floor(lifetimeRuns) else 0
	if runs >= GarageLayout.RECOMMENDED_FIRST_RUNS then
		return nil
	end
	local funds = if isFiniteNumber(rubble) then math.max(0, math.floor(rubble)) else 0
	local bestId: string? = nil
	local bestCost = math.huge
	local bestRank = math.huge
	for _, line in balance.UPGRADE_LINES do
		local lvl = 0
		if type(levels) == "table" and type(levels[line.id]) == "number" then
			lvl = math.floor(levels[line.id] :: number)
		end
		local cost = TrackSystem.getUpgradeCost(line.id, lvl, condemnLevel)
		if cost ~= nil and funds >= cost then
			local rank = 99
			for i, id in GarageLayout.HIGH_VALUE_LINE_ORDER do
				if id == line.id then
					rank = i
					break
				end
			end
			if bestCost > cost or (bestCost == cost and bestRank > rank) then
				bestId = line.id
				bestCost = cost
				bestRank = rank
			end
		end
	end
	return bestId
end

-- Item 118: next Qualitative Tier Behavior teaser when within 2 levels
-- (0 means already unlocked, so no teaser shows).
function GarageLayout.nextBehaviorTeaser(
	trackId: string,
	trackSum: number
): balance.TierBehaviorDef?
	local sum = if isFiniteNumber(trackSum) then math.floor(trackSum) else 0
	for _, def in balance.TIER_BEHAVIORS do
		local gap = def.requiredTrackLevelSum - sum
		if def.trackId == trackId and gap >= 1 and 2 >= gap then
			return def
		end
	end
	return nil
end

-- Item 116: Compare Loadouts quick-view rows (active vs tapped slot).
local function trackSumsOf(levels: { [string]: number }?): { [string]: number }
	local sums = { engine = 0, hull = 0, warhead = 0, guidance = 0 }
	if type(levels) == "table" then
		for _, line in balance.UPGRADE_LINES do
			local v: any = levels[line.id]
			if isFiniteNumber(v) then
				sums[line.trackId] = (sums[line.trackId] or 0) + math.floor(v :: number)
			end
		end
	end
	return sums
end

GarageLayout.trackSumsOf = trackSumsOf

function GarageLayout.compareLoadoutRows(
	activeLevels: { [string]: number }?,
	activeSpec: string?,
	otherLevels: { [string]: number }?,
	otherSpec: string?
): { string }
	local a = trackSumsOf(activeLevels)
	local b = trackSumsOf(otherLevels)
	local function specName(id: string?): string
		local norm = TrackSystem.normalizeSpecializationId(id)
		if norm == "" then
			return "No Core"
		end
		local def = balance.SPECIALIZATIONS_BY_ID[norm]
		return if def ~= nil then def.name else "No Core"
	end
	local labels = {
		{ "ENGINE", "engine" },
		{ "HULL", "hull" },
		{ "WARHEAD", "warhead" },
		{ "GUIDANCE", "guidance" },
	}
	local rows: { string } = {}
	local totalA = 0
	local totalB = 0
	for _, pair in labels do
		local va = a[pair[2]] or 0
		local vb = b[pair[2]] or 0
		totalA += va
		totalB += vb
		table.insert(rows, string.format("%s: %d vs %d", pair[1], va, vb))
	end
	table.insert(rows, string.format("TOTAL: %d vs %d", totalA, totalB))
	table.insert(rows, string.format("CORE: %s vs %s", specName(activeSpec), specName(otherSpec)))
	table.insert(
		rows,
		string.format(
			"BUILD: %s vs %s",
			TrackSystem.buildArchetypeLabel(activeLevels or {}, activeSpec),
			TrackSystem.buildArchetypeLabel(otherLevels or {}, otherSpec)
		)
	)
	return rows
end

-- Item 123: Rocket Evolution! celebration modal budget + text.
GarageLayout.EVOLUTION_MODAL_SECONDS = balance.BUILD.EVOLUTION_MODAL_SECONDS

function GarageLayout.evolutionModalText(chassisTier: number): string
	local tier = if isFiniteNumber(chassisTier)
		then math.clamp(math.floor(chassisTier), 0, 5)
		else 0
	return string.format("ROCKET EVOLUTION!\nTIER %d", tier)
end

-- Item 125: blueprint grid behind the Garage 3D ViewportFrame. Offsets are
-- studs from the rocket center on the back wall plane (z = -6).
GarageLayout.BLUEPRINT_GRID_SPACING_STUDS = 2.0
GarageLayout.BLUEPRINT_GRID_HALF_WIDTH = 6.0
GarageLayout.BLUEPRINT_GRID_HALF_HEIGHT = 4.5

function GarageLayout.blueprintGridLines(): { { axis: string, offset: number } }
	local lines: { { axis: string, offset: number } } = {}
	local x = -GarageLayout.BLUEPRINT_GRID_HALF_WIDTH
	while GarageLayout.BLUEPRINT_GRID_HALF_WIDTH >= x do
		table.insert(lines, { axis = "x", offset = x })
		x += GarageLayout.BLUEPRINT_GRID_SPACING_STUDS
	end
	local y = -GarageLayout.BLUEPRINT_GRID_HALF_HEIGHT
	while GarageLayout.BLUEPRINT_GRID_HALF_HEIGHT >= y do
		table.insert(lines, { axis = "y", offset = y })
		y += GarageLayout.BLUEPRINT_GRID_SPACING_STUDS
	end
	return lines
end

-- Aliases (naming-flexible for surfaces and specs).
GarageLayout.statPillText = GarageLayout.formatStatPill
GarageLayout.statDeltaText = GarageLayout.formatStatDelta
GarageLayout.arrowDeltaText = GarageLayout.nextLevelArrowText
GarageLayout.cameraDistanceForHeight = GarageLayout.garageCameraDistance
GarageLayout.tabText = GarageLayout.trackTabText

return GarageLayout
