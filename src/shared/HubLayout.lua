--!strict
--[[
	HubLayout — pure placement + fit rules for the 3D social hub, podium,
	and signage (FP4 Section 5, rows 126-160).

	HubBuilder (server, Roblox instances) lays the hub out from the zone /
	pedestal / pad tables here so Lune specs and the in-engine SelfTest can
	assert separation, board text fit, prompt distances, and the coop
	light-bar without a live place. Zone groups that intentionally sit next
	to each other (podium + leaderboard boards on one plaza, codes terminal
	beside the pedestals, daily chest beside spawn) share a group name and
	are excluded from the pairwise separation checks.
]]

local balance = require("./balance")

local HubLayout = {}

export type Vec2 = { x: number, z: number }

export type ZoneDef = {
	id: string,
	x: number,
	z: number,
	group: string,
}

export type PedestalDef = {
	index: number,
	itemId: string,
	label: string,
	priceRobux: number,
	modelKind: string,
}

export type BoardCheck = {
	name: string,
	widthStuds: number,
	heightStuds: number,
	header: string,
	bodyLines: { string },
}

export type GuideRoute = {
	id: string,
	fromX: number,
	fromZ: number,
	toX: number,
	toZ: number,
	colorKind: string,
}

export type DashSegment = {
	x: number,
	z: number,
	yawRad: number,
	length: number,
}

--------------------------------------------------------------------------------
-- Floor, fence, spawn (rows 129, 154, 155)
--------------------------------------------------------------------------------
HubLayout.FLOOR_MIN_X = -90
HubLayout.FLOOR_MAX_X = 90
HubLayout.FLOOR_MIN_Z = -55
HubLayout.FLOOR_MAX_Z = 75
HubLayout.FENCE_MIN_X = -88
HubLayout.FENCE_MAX_X = 88
HubLayout.FENCE_MIN_Z = -53
HubLayout.FENCE_MAX_Z = 73
HubLayout.FENCE_POST_SPACING_STUDS = 8

HubLayout.SPAWN_X = 0
HubLayout.SPAWN_Z = 42

-- Spawn faces -Z (Identity CFrame front). The podium sits due north, so the
-- first frame is podium + overlook ahead with the pad row off to the west.
function HubLayout.spawnFacingDot(podiumX: number, podiumZ: number): number
	local dx = podiumX - HubLayout.SPAWN_X
	local dz = podiumZ - HubLayout.SPAWN_Z
	local len = math.sqrt(dx * dx + dz * dz)
	if len == 0 then
		return 0
	end
	-- facing is -Z: dot with normalized direction is -dz/len
	return -dz / len
end

--------------------------------------------------------------------------------
-- Zones: separated sign districts (row 130)
--------------------------------------------------------------------------------
HubLayout.ZONES = {
	{ id = "podium", x = 0, z = -20, group = "plaza" },
	{ id = "leaderboards", x = 0, z = -32, group = "plaza" },
	{ id = "overlook", x = 0, z = -48, group = "overlook" },
	{ id = "jumbotron", x = -44, z = -40, group = "jumbo" },
	{ id = "cotdArch", x = 58, z = -34, group = "cotd" },
	{ id = "racePad", x = 52, z = 30, group = "race" },
	{ id = "pedestals", x = 66, z = -4.5, group = "pedestals" },
	{ id = "codesTerminal", x = 62, z = 18, group = "pedestals" },
	{ id = "garage", x = -48, z = 34, group = "garage" },
	{ id = "dailyChest", x = 10, z = 36, group = "chest" },
	{ id = "spawn", x = 0, z = 42, group = "spawn" },
	{ id = "launchPads", x = -68, z = 0, group = "pads" },
	{ id = "kingThrone", x = 34, z = -48, group = "overlook" },
	{ id = "coopTower", x = -30, z = -44, group = "jumbo" },
	{ id = "hallOfRecords", x = 16, z = -16, group = "plaza" },
	{ id = "contractsBoard", x = -36, z = 40, group = "garage" },
	{ id = "condemnStation", x = -20, z = -40, group = "jumbo" },
	{ id = "photoSpot", x = 20, z = 18, group = "spawn" },
	{ id = "targetDummy", x = 14, z = -8, group = "plaza" },
} :: { ZoneDef }

local zoneById: { [string]: ZoneDef } = {}
for _, z in HubLayout.ZONES do
	zoneById[z.id] = z
end
HubLayout.ZONE_BY_ID = zoneById

function HubLayout.zoneDistance(idA: string, idB: string): number
	local a = zoneById[idA]
	local b = zoneById[idB]
	if a == nil or b == nil then
		return 0
	end
	local dx = a.x - b.x
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

-- The four big 3D signs Michael called out for stacking from spawn.
HubLayout.SIGN_ZONE_IDS = { "leaderboards", "jumbotron", "cotdArch", "racePad" }
HubLayout.MIN_SIGN_DISTANCE_STUDS = 18
HubLayout.MIN_SIGN_ANGLE_DEG = 12

function HubLayout.signZonesSeparated(): boolean
	local ids = HubLayout.SIGN_ZONE_IDS
	for i = 1, #ids do
		for j = i + 1, #ids do
			if HubLayout.MIN_SIGN_DISTANCE_STUDS > HubLayout.zoneDistance(ids[i], ids[j]) then
				return false
			end
		end
	end
	return true
end

-- Angular bearing of a zone from spawn, in degrees from the -Z facing
-- direction (positive toward +X). Sign zones must also separate in screen
-- space from the spawn first frame, not just in world distance.
function HubLayout.zoneBearingDeg(zoneId: string): number
	local z = zoneById[zoneId]
	if z == nil then
		return 0
	end
	local dx = z.x - HubLayout.SPAWN_X
	local dz = z.z - HubLayout.SPAWN_Z
	return math.deg(math.atan2(dx, -dz))
end

function HubLayout.signAnglesSeparated(): boolean
	local ids = HubLayout.SIGN_ZONE_IDS
	for i = 1, #ids do
		for j = i + 1, #ids do
			local diff =
				math.abs(HubLayout.zoneBearingDeg(ids[i]) - HubLayout.zoneBearingDeg(ids[j]))
			if HubLayout.MIN_SIGN_ANGLE_DEG > diff then
				return false
			end
		end
	end
	return true
end

--------------------------------------------------------------------------------
-- Launch pads 1-10: west row (rows 136, 137, 155)
--------------------------------------------------------------------------------
HubLayout.PAD_COUNT = 10
HubLayout.PAD_ROW_X = -68
HubLayout.PAD_FIRST_Z = -36
HubLayout.PAD_SPACING_Z = 8
HubLayout.PAD_SIZE_STUDS = 7.5

function HubLayout.padPosition(index: number): Vec2
	local i = math.clamp(math.floor(index), 1, HubLayout.PAD_COUNT)
	return { x = HubLayout.PAD_ROW_X, z = HubLayout.PAD_FIRST_Z + (i - 1) * HubLayout.PAD_SPACING_Z }
end

function HubLayout.padLabel(index: number): string
	return string.format("PAD %02d", math.clamp(math.floor(index), 1, HubLayout.PAD_COUNT))
end

-- Nearest pad centre to a zone (pads must clear every sign zone).
function HubLayout.minPadDistanceTo(x: number, z: number): number
	local best = math.huge
	for i = 1, HubLayout.PAD_COUNT do
		local p = HubLayout.padPosition(i)
		local dx = p.x - x
		local dz = p.z - z
		local d = math.sqrt(dx * dx + dz * dz)
		if best > d then
			best = d
		end
	end
	return best
end

--------------------------------------------------------------------------------
-- Cosmetic pedestals (rows 132-135): 9-stud spacing, prompt range 7.
-- #3 is the 249 Robux Solid Gold skin; #4 is the 49 Robux Flame Trail.
--------------------------------------------------------------------------------
HubLayout.PEDESTAL_COUNT = 4
HubLayout.PEDESTAL_SPACING_STUDS = 9
HubLayout.PEDESTAL_PROMPT_DISTANCE = 7
HubLayout.PEDESTAL_X = 66
HubLayout.PEDESTAL_FIRST_Z = -18
HubLayout.PEDESTAL_BANNER_Z = -4.5

function HubLayout.pedestalPosition(index: number): Vec2
	local i = math.clamp(math.floor(index), 1, HubLayout.PEDESTAL_COUNT)
	return {
		x = HubLayout.PEDESTAL_X,
		z = HubLayout.PEDESTAL_FIRST_Z + (i - 1) * HubLayout.PEDESTAL_SPACING_STUDS,
	}
end

HubLayout.PEDESTALS = {
	{
		index = 1,
		itemId = "cos_skin_hazard",
		label = "HAZARD STRIPE",
		priceRobux = 49,
		modelKind = "hazard_rocket",
	},
	{
		index = 2,
		itemId = "cos_skin_chrome",
		label = "CHROME SKIN",
		priceRobux = 149,
		modelKind = "chrome_rocket",
	},
	{
		index = 3,
		itemId = "cos_skin_gold",
		label = "SOLID GOLD SKIN",
		priceRobux = 249,
		modelKind = "gold_rocket",
	},
	{
		index = 4,
		itemId = "cos_trail_flame",
		label = "FLAME TRAIL",
		priceRobux = 49,
		modelKind = "flame_orb",
	},
} :: { PedestalDef }

function HubLayout.pedestalDef(index: number): PedestalDef
	local i = math.clamp(math.floor(index), 1, HubLayout.PEDESTAL_COUNT)
	return HubLayout.PEDESTALS[i]
end

--------------------------------------------------------------------------------
-- Podium ranks, Server King crown, head badges (rows 126-128, 157)
--------------------------------------------------------------------------------
export type PodiumRankDef = {
	rank: number,
	x: number,
	h: number,
	label: string,
}

HubLayout.PODIUM_RANKS = {
	{ rank = 1, x = 0, h = 4.2, label = "#1 CHAMPION" },
	{ rank = 2, x = -9.5, h = 3.0, label = "#2 RUNNER-UP" },
	{ rank = 3, x = 9.5, h = 2.2, label = "#3 CONTENDER" },
} :: { PodiumRankDef }

-- A rank with a real leaderboard entry poses that player's avatar; an empty
-- rank shows a holographic trophy instead of a blank step (row 127).
function HubLayout.podiumDisplayKind(rank: number, entryCount: number): string
	if entryCount >= rank then
		return "avatar"
	end
	return "trophy"
end

-- Crown band centre floats this many studs above the top of the head,
-- sized to the head so it never reads as a blinding neon slab (row 128).
HubLayout.KING_CROWN_HOVER_STUDS = 1.2

function HubLayout.crownBandCenterOffsetY(headHeightStuds: number): number
	return headHeightStuds * 0.5 + HubLayout.KING_CROWN_HOVER_STUDS
end

HubLayout.KING_TAG_TEXT = "👑 SERVER KING"

function HubLayout.kingTagOffsetY(headHeightStuds: number, condemnTagPresent: boolean): number
	local y = HubLayout.crownBandCenterOffsetY(headHeightStuds) + 1.15
	if condemnTagPresent then
		y += 0.95
	end
	return y
end

function HubLayout.condemnTagText(level: number): string
	return string.format("★ CONDEMN LV %d", math.max(1, math.floor(level)))
end

function HubLayout.condemnTagOffsetY(headHeightStuds: number): number
	return HubLayout.crownBandCenterOffsetY(headHeightStuds) + 0.45
end

--------------------------------------------------------------------------------
-- Course of the Day archway prompt + Race Pad slots (rows 139, 158)
--------------------------------------------------------------------------------
-- Fly Daily Course only arms while standing on the trigger pad itself.
HubLayout.COTD_PROMPT_DISTANCE = 6
HubLayout.RACE_PAD_SLOTS = 4
HubLayout.RACE_PAD_X = 52
HubLayout.RACE_PAD_Z = 30

function HubLayout.raceSlotOffset(slot: number): Vec2
	local i = math.clamp(math.floor(slot), 1, HubLayout.RACE_PAD_SLOTS)
	local col = (i - 1) % 2
	local row = math.floor((i - 1) / 2)
	return { x = (col * 2 - 1) * 3.1, z = (row * 2 - 1) * 3.1 }
end

local function formatThousands(n: number): string
	local digits = tostring(math.floor(n))
	local out = ""
	while #digits > 3 do
		out = "," .. string.sub(digits, -3) .. out
		digits = string.sub(digits, 1, -4)
	end
	return digits .. out
end

function HubLayout.cotdArchBody(topDistance: number): string
	if topDistance > 0 then
		return "TODAY'S #1: " .. formatThousands(topDistance) .. "m\nMAXED LOANER BUILD"
	end
	return "TODAY'S #1: UNCLAIMED\nMAXED LOANER BUILD"
end

--------------------------------------------------------------------------------
-- SurfaceGui board fit (row 131): every 3D sign is TextScaled inside a
-- padded frame. A board fits when the shrunk-to-fit font stays at or above
-- the readable floor for the header AND every body line. Font size model:
-- the header gets 26% of board height, the body 70% split across its lines;
-- glyph advance is approximated at 0.62 * font size (Fredoka/Gotham bold).
--------------------------------------------------------------------------------
HubLayout.BOARD_HEADER_HEIGHT_FRACTION = 0.26
HubLayout.BOARD_BODY_HEIGHT_FRACTION = 0.70
HubLayout.BOARD_MIN_FONT_STUDS = 0.4
HubLayout.BOARD_CHAR_ADVANCE = 0.62

local function fitFontForLine(line: string, areaHeightStuds: number, widthStuds: number): number
	local widthFont = (widthStuds - 1.0) / (HubLayout.BOARD_CHAR_ADVANCE * math.max(1, #line))
	return math.min(areaHeightStuds, widthFont)
end

function HubLayout.boardMinFontStuds(
	widthStuds: number,
	heightStuds: number,
	header: string,
	bodyLines: { string }
): number
	local smallest =
		fitFontForLine(header, heightStuds * HubLayout.BOARD_HEADER_HEIGHT_FRACTION, widthStuds)
	if #bodyLines > 0 then
		local lineHeight = (heightStuds * HubLayout.BOARD_BODY_HEIGHT_FRACTION) / #bodyLines
		for _, line in bodyLines do
			local f = fitFontForLine(line, lineHeight, widthStuds)
			if smallest > f then
				smallest = f
			end
		end
	end
	return smallest
end

function HubLayout.boardTextFits(
	widthStuds: number,
	heightStuds: number,
	header: string,
	bodyLines: { string }
): boolean
	return HubLayout.boardMinFontStuds(widthStuds, heightStuds, header, bodyLines)
		>= HubLayout.BOARD_MIN_FONT_STUDS
end

-- Every SurfaceGui board HubBuilder mounts, with worst-case sample copy.
-- The Lune spec asserts each entry fits; HubBuilder uses these dimensions.
HubLayout.BOARDS = {
	{
		name = "Board_BestDistance",
		widthStuds = 12,
		heightStuds = 7,
		header = "BEST DISTANCE",
		bodyLines = { "#1 sportfolio — 7,489m", "#2 alex — 5,000m", "#3 sam — 3,500m" },
	},
	{
		name = "Board_BestScore",
		widthStuds = 12,
		heightStuds = 7,
		header = "BEST SCORE",
		bodyLines = {
			"#1 sportfolio — 176,915 pts",
			"#2 alex — 90,000 pts",
			"#3 sam — 40,000 pts",
		},
	},
	{
		name = "Board_CotD",
		widthStuds = 12,
		heightStuds = 7,
		header = "COURSE OF THE DAY",
		bodyLines = { "#1 sportfolio — 1,546m", "#2 alex — 1,200m", "#3 sam — 900m" },
	},
	{
		name = "Board_RaceWins",
		widthStuds = 12,
		heightStuds = 7,
		header = "RACE WINS",
		bodyLines = { "#1 sportfolio — 12 wins", "#2 alex — 8 wins", "#3 sam — 5 wins" },
	},
	{
		name = "Podium_1",
		widthStuds = 7.8,
		heightStuds = 4.2,
		header = "#1 CHAMPION",
		bodyLines = { "sportfolio", "7,489m" },
	},
	{
		name = "Podium_2",
		widthStuds = 7.8,
		heightStuds = 3.0,
		header = "#2 RUNNER-UP",
		bodyLines = { "alex", "5,000m" },
	},
	{
		name = "Podium_3",
		widthStuds = 7.8,
		heightStuds = 2.2,
		header = "#3 CONTENDER",
		bodyLines = { "sam", "3,500m" },
	},
} :: { BoardCheck }

local extraBoards: { BoardCheck } = {
	{
		name = "HubJumbotron_Flyers",
		widthStuds = 18,
		heightStuds = 9.8,
		header = "DEMOLITION JUMBOTRON",
		bodyLines = {
			"sportfolio — 1,546m (5x CHAIN)",
			"alex — 1,200m (3x CHAIN)",
			"sam — 900m (2x CHAIN)",
			"kim — 300m (1x CHAIN)",
			"lee — 120m (1x CHAIN)",
		},
	},
	{
		name = "HubJumbotron_TipSlide",
		widthStuds = 18,
		heightStuds = 9.8,
		header = "TIP OF THE DAY",
		bodyLines = { "TIP: RIDE UPDRAFTS", "TO SAVE FUEL!" },
	},
	{
		name = "HubJumbotron_TopRunSlide",
		widthStuds = 18,
		heightStuds = 9.8,
		header = "TODAY'S TOP RUN",
		bodyLines = { "sportfolio", "7,489m" },
	},
	{
		name = "CotDArchSign",
		widthStuds = 16,
		heightStuds = 3.4,
		header = "COURSE OF THE DAY",
		bodyLines = { "TODAY'S #1: 1,546m", "MAXED LOANER BUILD" },
	},
	{
		name = "RacePadSign",
		widthStuds = 11,
		heightStuds = 5.2,
		header = "RACE PAD",
		bodyLines = { "3/4 READY", "STARTING IN 15s" },
	},
	{
		name = "PedestalBanner",
		widthStuds = 40,
		heightStuds = 3.6,
		header = "DAILY FEATURED SHOP",
		bodyLines = { "ROTATES IN 12:13:55" },
	},
	{
		name = "GarageLintel",
		widthStuds = 22,
		heightStuds = 3.4,
		header = "ROCKET GARAGE",
		bodyLines = { "UPGRADE 4 TRACKS • OPEN BAY" },
	},
	{
		name = "CodesTerminalSign",
		widthStuds = 6,
		heightStuds = 4,
		header = "CODES",
		bodyLines = { "REDEEM HERE", "DAILY / CODES TAB" },
	},
	{
		name = "DailyChestSign",
		widthStuds = 6,
		heightStuds = 3,
		header = "DAILY REWARD",
		bodyLines = { "TAP TO CLAIM!" },
	},
	{
		name = "OverlookSign",
		widthStuds = 10,
		heightStuds = 2.5,
		header = "CANYON OVERLOOK",
		bodyLines = { "WATCH LIVE ROCKETS BLAST PAST!" },
	},
	{
		name = "RaceSlotTile",
		widthStuds = 5.4,
		heightStuds = 5.4,
		header = "SLOT 1",
		bodyLines = {},
	},
	{
		name = "PadDecal",
		widthStuds = 7.5,
		heightStuds = 7.5,
		header = "PAD 10",
		bodyLines = {},
	},
	{
		name = "CoopTowerSign",
		widthStuds = 10,
		heightStuds = 4,
		header = "SERVER DESTRUCTION",
		bodyLines = { "12,340 / 50,000", "TEAM UP TO HIT 50K!" },
	},
	{
		name = "HallOfRecords",
		widthStuds = 16,
		heightStuds = 9,
		header = "HALL OF RECORDS",
		bodyLines = {
			"BUILDINGS SMASHED: 1,234",
			"TOTAL DISTANCE: 98,765m",
			"BEST CHAIN: 5X",
			"RACES WON: 42",
			"CONDEMN LEVEL: 3",
		},
	},
	{
		name = "KingThroneSign",
		widthStuds = 12,
		heightStuds = 4,
		header = "SERVER KING THRONE",
		bodyLines = { "KING: @sportfolio" },
	},
	{
		name = "ContractsBoard",
		widthStuds = 14,
		heightStuds = 7,
		header = "DEMOLITION CONTRACTS",
		bodyLines = {
			"Shatter 25 Glass (12/25)",
			"Hit a 5x Chain (3/5)",
			"Ride 2 Updrafts (1/2)",
		},
	},
	{
		name = "CondemnStationSign",
		widthStuds = 10,
		heightStuds = 4,
		header = "CONDEMN",
		bodyLines = { "SLAM THE PLUNGER!", "PRESTIGE HERE" },
	},
	{
		name = "PhotoSpotSign",
		widthStuds = 14,
		heightStuds = 5,
		header = "PHOTO SPOT",
		bodyLines = { "SAY CHEESE, PILOT!", "DEMOLITION DAY" },
	},
	{
		name = "BlimpBanner",
		widthStuds = 24,
		heightStuds = 4,
		header = "DEMOLITION BLIMP",
		bodyLines = { "KING: @sportfolio" },
	},
}
for _, b in extraBoards do
	table.insert(HubLayout.BOARDS, b)
end
for _, ped in HubLayout.PEDESTALS do
	table.insert(HubLayout.BOARDS, {
		name = "PedestalPlaque_" .. tostring(ped.index),
		widthStuds = 5.6,
		heightStuds = 2.4,
		header = ped.label,
		bodyLines = { "◆ " .. tostring(ped.priceRobux) },
	})
end

--------------------------------------------------------------------------------
-- Painted floor guide-lines (row 146): dashed routes from spawn to each
-- district. HubBuilder lays one flat part per dash segment.
--------------------------------------------------------------------------------
HubLayout.GUIDE_ROUTES = {
	{ id = "podium", fromX = 0, fromZ = 38, toX = 0, toZ = -13, colorKind = "gold" },
	{ id = "garage", fromX = -4, fromZ = 38, toX = -42, toZ = 34, colorKind = "cyan" },
	{ id = "racePad", fromX = 4, fromZ = 38, toX = 46, toZ = 30, colorKind = "red" },
	{ id = "cotdArch", fromX = 6, fromZ = 36, toX = 52, toZ = -34, colorKind = "orange" },
	{ id = "pedestals", fromX = 8, fromZ = 36, toX = 60, toZ = 14, colorKind = "cyan" },
	{ id = "launchPads", fromX = -4, fromZ = 38, toX = -62, toZ = 0, colorKind = "gold" },
	{ id = "padRow", fromX = -62, fromZ = 0, toX = -62, toZ = -34, colorKind = "gold" },
} :: { GuideRoute }

HubLayout.GUIDE_DASH_LENGTH = 3.2
HubLayout.GUIDE_DASH_GAP = 2.2

function HubLayout.guideDashSegments(route: GuideRoute): { DashSegment }
	local segments: { DashSegment } = {}
	local dx = route.toX - route.fromX
	local dz = route.toZ - route.fromZ
	local length = math.sqrt(dx * dx + dz * dz)
	if length == 0 then
		return segments
	end
	local ux = dx / length
	local uz = dz / length
	-- Part local X maps to world (cos yaw, 0, -sin yaw): yaw aims X along U.
	local yaw = math.atan2(-uz, ux)
	local step = HubLayout.GUIDE_DASH_LENGTH + HubLayout.GUIDE_DASH_GAP
	local travelled = HubLayout.GUIDE_DASH_LENGTH * 0.5
	while length > travelled do
		local segLen = math.min(
			HubLayout.GUIDE_DASH_LENGTH,
			length - (travelled - HubLayout.GUIDE_DASH_LENGTH * 0.5)
		)
		table.insert(segments, {
			x = route.fromX + ux * travelled,
			z = route.fromZ + uz * travelled,
			yawRad = yaw,
			length = segLen,
		})
		travelled += step
	end
	return segments
end

function HubLayout.totalGuideDashCount(): number
	local total = 0
	for _, route in HubLayout.GUIDE_ROUTES do
		total += #HubLayout.guideDashSegments(route)
	end
	return total
end

--------------------------------------------------------------------------------
-- Coop demolition light-bar on the Jumbotron pillars (row 159). The 3D
-- sign itself stays retired (rows 101/141): only these pillar segments
-- light up as the server approaches the goal.
--------------------------------------------------------------------------------
HubLayout.LIGHT_BAR_SEGMENTS = 10

function HubLayout.coopLitSegments(progress: number, goal: number, frenzyActive: boolean): number
	if frenzyActive then
		return HubLayout.LIGHT_BAR_SEGMENTS
	end
	local frac = math.clamp(progress / math.max(1, goal), 0, 1)
	return math.clamp(
		math.floor(frac * HubLayout.LIGHT_BAR_SEGMENTS + 0.0001),
		0,
		HubLayout.LIGHT_BAR_SEGMENTS
	)
end

--------------------------------------------------------------------------------
-- CONDEMN hub button (row 151), Spectate live state (rows 149-150),
-- daily chest readiness (row 147), pad takeoff (row 152), part budget (160)
--------------------------------------------------------------------------------
function HubLayout.condemnFraction(
	lifetimeDamage: number,
	lifetimeRuns: number,
	level: number
): number
	local lv = math.max(0, math.floor(level))
	local reqDamage = math.max(1, balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD * (lv + 1))
	local reqRuns = math.max(1, balance.CONDEMN.MIN_LIFETIME_RUNS * (lv + 1))
	return math.min(
		math.clamp(lifetimeDamage / reqDamage, 0, 1),
		math.clamp(lifetimeRuns / reqRuns, 0, 1)
	)
end

function HubLayout.condemnButtonLabel(canCondemn: boolean, fraction: number): string
	-- FP5 item 324: say PRESTIGE first so brand-new players recognise it;
	-- the ready label also spells out the permanent +25% RBL payoff.
	if canCondemn then
		return "★ PRESTIGE READY! +25% RBL"
	end
	local pct = math.floor(math.clamp(fraction, 0, 1) * 100)
	return string.format("🔒 PRESTIGE %d%%", pct)
end

function HubLayout.spectateLiveVisible(flyerCount: number): boolean
	return flyerCount > 0
end

function HubLayout.spectateLiveText(flyerCount: number): string
	if flyerCount > 0 then
		return string.format("LIVE • %d", math.floor(flyerCount))
	end
	return "SPECTATE"
end

function HubLayout.spectateBarLabel(name: string, distance: number, chainMult: number): string
	return string.format(
		"SPECTATING %s — %dm (%dx)",
		name,
		math.floor(math.max(0, distance)),
		math.max(1, math.floor(chainMult))
	)
end

-- Prev/Next flyer stepping with wrap-around (row 150). Nil when nobody flies.
function HubLayout.spectateStepTarget(
	flyerIds: { number },
	currentUserId: number?,
	direction: number
): number?
	if #flyerIds == 0 then
		return nil
	end
	local idx = 0
	if currentUserId ~= nil then
		for i = 1, #flyerIds do
			if flyerIds[i] == currentUserId then
				idx = i
				break
			end
		end
	end
	if idx == 0 then
		if direction > 0 then
			return flyerIds[1]
		end
		return flyerIds[#flyerIds]
	end
	local step = if direction > 0 then 1 else -1
	local nextIdx = ((idx - 1 + step) % #flyerIds) + 1
	return flyerIds[nextIdx]
end

function HubLayout.dailyReadyForProfile(profile: { [string]: any }, utcDate: string): boolean
	return profile.LastDailyLoginDate ~= utcDate
end

HubLayout.TAKEOFF_DURATION_SECONDS = 2.0 -- FP5 item 151: 2s streak out over the canyon overlook
HubLayout.TAKEOFF_MAX_HEIGHT_STUDS = 55

function HubLayout.takeoffHeightAt(elapsedSeconds: number): number
	local frac = math.clamp(elapsedSeconds / HubLayout.TAKEOFF_DURATION_SECONDS, 0, 1)
	return HubLayout.TAKEOFF_MAX_HEIGHT_STUDS * frac * frac
end

-- FP5 item 151: the pad rocket ignites, climbs, and streaks north out over
-- the Canyon Overlook for the full 2s window.
HubLayout.TAKEOFF_NORTH_STUDS = 70

export type TakeoffOffset = {
	upStuds: number,
	northStuds: number,
}

function HubLayout.takeoffOffsetAt(elapsedSeconds: number): TakeoffOffset
	local frac = math.clamp(elapsedSeconds / HubLayout.TAKEOFF_DURATION_SECONDS, 0, 1)
	return {
		upStuds = HubLayout.takeoffHeightAt(elapsedSeconds),
		northStuds = HubLayout.TAKEOFF_NORTH_STUDS * frac,
	}
end

-- Lightweight hub budget (row 160): small props are query/shadow-free; the
-- builder-side part estimate must stay under this cap on mobile.
HubLayout.HUB_PART_BUDGET = 430
HubLayout.SMALL_PROP_FLAGS = { CanQuery = false, CastShadow = false, CanTouch = false }

function HubLayout.fencePostCount(): number
	local width = HubLayout.FENCE_MAX_X - HubLayout.FENCE_MIN_X
	local depth = HubLayout.FENCE_MAX_Z - HubLayout.FENCE_MIN_Z
	local postsX = math.floor(width / HubLayout.FENCE_POST_SPACING_STUDS) + 1
	local postsZ = math.floor(depth / HubLayout.FENCE_POST_SPACING_STUDS) + 1
	return 2 * postsX + 2 * postsZ
end

--------------------------------------------------------------------------------
-- FP5 Section 7 (items 151-175): living hub — takeoff streak, dummy spring,
-- throne, coop tower, hall of records, sky life, blimp, sunset light,
-- daily crate arrow, contracts board, rocket inspection, photo spot,
-- pad fireworks, friend bonus, asphalt roads, session chevrons, compact
-- walk, teleport nav, runway lights/steam, jumbotron ticker, CONDEMN
-- plunger, seasonal hooks, spawn ring, invite, hub music mix.
--------------------------------------------------------------------------------

-- Item 152: spring-loaded Mini-Dummy knock tilt (damped spring, degrees).
HubLayout.DUMMY_SPRING_DURATION_SECONDS = 0.9
HubLayout.DUMMY_KNOCK_TILT_DEG = 26

function HubLayout.dummyTiltDegAt(elapsedSeconds: number): number
	if elapsedSeconds >= HubLayout.DUMMY_SPRING_DURATION_SECONDS then
		return 0
	end
	return HubLayout.DUMMY_KNOCK_TILT_DEG
		* math.exp(-3.5 * elapsedSeconds)
		* math.cos(elapsedSeconds * 10)
end

-- Item 154: physical SERVER DESTRUCTION thermometer tower beside the
-- Jumbotron. Segment count is independent of the pillar light-bar.
HubLayout.COOP_TOWER_SEGMENTS = 14

function HubLayout.coopTowerLitSegments(
	progress: number,
	goal: number,
	frenzyActive: boolean
): number
	if frenzyActive then
		return HubLayout.COOP_TOWER_SEGMENTS
	end
	local frac = math.clamp(progress / math.max(1, goal), 0, 1)
	return math.clamp(
		math.floor(frac * HubLayout.COOP_TOWER_SEGMENTS + 0.0001),
		0,
		HubLayout.COOP_TOWER_SEGMENTS
	)
end

function HubLayout.coopMilestoneReached(progress: number, goal: number): boolean
	return progress >= math.max(1, goal)
end

function HubLayout.coopTowerText(progress: number, goal: number): string
	return formatThousands(math.floor(progress))
		.. " / "
		.. formatThousands(math.floor(goal))
		.. "\nTEAM UP TO HIT "
		.. formatThousands(math.floor(goal) / 1000)
		.. "K!"
end

-- Item 155: personal Hall of Records wall copy (rendered client-locally
-- from the viewer's own profile). Buildings smashed counts the lifetime
-- broken-parts ledger (the profile tracks parts, not distinct buildings).
local function hallStat(profile: { [string]: any }, key: string): number
	local v = profile[key]
	if type(v) == "number" and v == v and v ~= math.huge then
		return math.max(0, math.floor(v))
	end
	return 0
end

function HubLayout.hallOfRecordsText(profile: { [string]: any }): string
	local buildings = hallStat(profile, "LifetimePartsBroken")
	local totalDistance = hallStat(profile, "LifetimeDistanceMeters")
	local bestChain = hallStat(profile, "LifetimeBestChainMultiplier")
	local racesWon = hallStat(profile, "RacesWon")
	local condemn = hallStat(profile, "CondemnLevel")
	return "BUILDINGS SMASHED: "
		.. formatThousands(buildings)
		.. "\nTOTAL DISTANCE: "
		.. formatThousands(totalDistance)
		.. "m\nBEST CHAIN: "
		.. tostring(bestChain)
		.. "X\nRACES WON: "
		.. formatThousands(racesWon)
		.. "\nCONDEMN LEVEL: "
		.. tostring(condemn)
end

-- Item 156: drifting clouds + circling birds (zero-collision decor).
-- Cloud x wraps across a 440-stud sky band; birds orbit a fixed centre.
HubLayout.CLOUD_COUNT = 5
HubLayout.BIRD_COUNT = 4
HubLayout.CLOUD_BAND_WIDTH = 440

function HubLayout.cloudPositionAt(elapsedSeconds: number, index: number): Vec2
	local i = math.floor(index)
	local speed = 2.2 + (i % 3) * 0.7
	local baseX = -180 + (i * 83) % 360
	local wrapped = (
		(baseX + elapsedSeconds * speed) % HubLayout.CLOUD_BAND_WIDTH + HubLayout.CLOUD_BAND_WIDTH
	) % HubLayout.CLOUD_BAND_WIDTH
	return { x = wrapped - HubLayout.CLOUD_BAND_WIDTH * 0.5, z = -70 + (i * 31) % 120 }
end

function HubLayout.cloudHeightAt(index: number): number
	return 40 + (math.floor(index) % 3) * 5
end

function HubLayout.birdOrbitAt(
	elapsedSeconds: number,
	index: number
): { x: number, y: number, z: number }
	local i = math.floor(index)
	local radius = 34 + (i % 3) * 6
	local angle = elapsedSeconds * 0.055 + i * 1.7
	return {
		x = math.cos(angle) * radius,
		y = 30 + (i % 3) * 2 + math.sin(elapsedSeconds * 0.9 + i) * 1.5,
		z = -44 + math.sin(angle) * radius,
	}
end

-- Item 157: DEMOLITION BLIMP LED banner + gentle bob/drift.
function HubLayout.blimpBannerText(kingName: string?): string
	if kingName == nil or kingName == "" then
		return "KING: —"
	end
	local name = kingName
	if string.sub(name, 1, 1) == "@" then
		name = string.sub(name, 2)
	end
	return "KING: @" .. name
end

function HubLayout.blimpBobYAt(elapsedSeconds: number): number
	return math.sin(elapsedSeconds * 0.5) * 1.6
end

function HubLayout.blimpDriftXAt(elapsedSeconds: number): number
	return math.sin(elapsedSeconds * 0.07) * 9
end

-- Item 153: Server King Throne sign copy.
function HubLayout.kingThroneText(kingName: string?): string
	if kingName == nil or kingName == "" then
		return "THRONE OPEN — SET A RECORD!"
	end
	return HubLayout.blimpBannerText(kingName)
end

-- Item 158: warm golden-hour hub lighting (crisp long shadows, sun rays).
export type SunsetLighting = {
	clockTime: number,
	brightness: number,
	ambientRgb: { number },
	outdoorRgb: { number },
	fogEnd: number,
	atmosphereGlare: number,
	atmosphereHaze: number,
	sunRaysIntensity: number,
}

HubLayout.HUB_SUNSET_LIGHTING = {
	clockTime = 16.9,
	brightness = 2.5,
	ambientRgb = { 176, 142, 116 },
	outdoorRgb = { 204, 164, 122 },
	fogEnd = 1500,
	atmosphereGlare = 0.55,
	atmosphereHaze = 1.1,
	sunRaysIntensity = 0.14,
} :: SunsetLighting

-- Item 159: daily supply-crate green arrow shows only while a claim is
-- outstanding for the viewing player (server pulse + client claim hide).
function HubLayout.dailyArrowVisible(serverReadyAny: boolean, claimedToday: boolean): boolean
	return serverReadyAny and not claimedToday
end

-- Item 160: contracts mission board copy (client-local per viewer).
function HubLayout.contractsBoardText(contracts: { any }): string
	local lines: { string } = {}
	for idx, c in contracts do
		if idx > 3 then
			break
		end
		if type(c) == "table" then
			local title = tostring((c :: { [string]: any }).title or "Contract")
			local prog = math.floor(((c :: { [string]: any }).progress :: number?) or 0)
			local target = math.floor(((c :: { [string]: any }).target :: number?) or 1)
			table.insert(lines, string.format("%s (%d/%d)", title, prog, target))
		end
	end
	if #lines == 0 then
		return "No contracts yet\nFly a run to earn some!"
	end
	return table.concat(lines, "\n")
end

-- Item 161: Rocket Inspection label — build identity + numeric tier +
-- CONDEMN level, e.g. "@Alex: RAM BUILD • TIER 4 • CONDEMN 2".
function HubLayout.rocketTierNumber(powerScore: number): number
	local s = if type(powerScore) == "number" and powerScore == powerScore
		then math.max(0, powerScore)
		else 0
	return math.clamp(math.floor(s / 50) + 1, 1, 10)
end

function HubLayout.inspectionBuildName(archetypeLabel: string): string
	if string.find(archetypeLabel, "Rammer", 1, true) ~= nil then
		return "RAM BUILD"
	elseif string.find(archetypeLabel, "Cruiser", 1, true) ~= nil then
		return "ENDURANCE BUILD"
	elseif string.find(archetypeLabel, "Pinball", 1, true) ~= nil then
		return "RICOCHET BUILD"
	elseif string.find(archetypeLabel, "Interceptor", 1, true) ~= nil then
		return "SPEED BUILD"
	elseif string.find(archetypeLabel, "Bunker", 1, true) ~= nil then
		return "TANK BUILD"
	elseif string.find(archetypeLabel, "Slalom", 1, true) ~= nil then
		return "AGILITY BUILD"
	elseif archetypeLabel == "All-Rounder" then
		return "BALANCED BUILD"
	end
	return "STARTER BUILD"
end

function HubLayout.inspectionLabel(
	ownerName: string,
	archetypeLabel: string,
	powerScore: number,
	condemnLevel: number
): string
	return string.format(
		"@%s: %s • TIER %d • CONDEMN %d",
		ownerName,
		HubLayout.inspectionBuildName(archetypeLabel),
		HubLayout.rocketTierNumber(powerScore),
		math.max(0, math.floor(condemnLevel))
	)
end

-- Items 163/171: pad celebration + plunger slam curves.
function HubLayout.tierIncreased(beforeScore: number, afterScore: number): boolean
	return HubLayout.rocketTierNumber(afterScore) > HubLayout.rocketTierNumber(beforeScore)
end

HubLayout.CONDEMN_SLAM_DURATION_SECONDS = 0.9
HubLayout.CONDEMN_SLAM_DEPTH_STUDS = 18

function HubLayout.condemnPlungerOffsetAt(elapsedSeconds: number): number
	local t = elapsedSeconds
	local depth = HubLayout.CONDEMN_SLAM_DEPTH_STUDS
	if t >= HubLayout.CONDEMN_SLAM_DURATION_SECONDS then
		return 0
	elseif t < 0.25 then
		return -depth * (t / 0.25)
	elseif t < 0.4 then
		return -depth
	else
		return -depth * (1 - (t - 0.4) / 0.5)
	end
end

-- Item 164: Friend Bonus badge copy (icon beside the coop pill).
function HubLayout.friendBonusText(friendNames: { string }): string
	if #friendNames == 0 then
		return ""
	end
	if #friendNames == 1 then
		return "+15% RBL ACTIVE WITH @" .. friendNames[1] .. "!"
	end
	return "+15% RBL ACTIVE WITH @"
		.. friendNames[1]
		.. " & "
		.. tostring(#friendNames - 1)
		.. " MORE!"
end

-- Item 165: crisp asphalt roads (with concrete curbs + painted
-- crosswalks) from spawn to every district. Flat ribbons under the
-- neon guide dashes; HubBuilder lays one part per road/curb/stripe.
export type RoadDef = {
	id: string,
	x: number,
	z: number,
	w: number,
	d: number,
}

HubLayout.ROADS = {
	{ id = "spawnNorth", x = 0, z = -2, w = 10, d = 90 },
	{ id = "spawnEast", x = 32, z = 24, w = 66, d = 9 },
	{ id = "garageWest", x = -24, z = 34, w = 50, d = 9 },
	{ id = "plazaEast", x = 34, z = -14, w = 70, d = 9 },
} :: { RoadDef }

export type CrosswalkDef = {
	x: number,
	z: number,
	yawRad: number,
}

function HubLayout.crosswalkPositions(): { CrosswalkDef }
	return {
		{ x = 0, z = 24, yawRad = 0 },
		{ x = 0, z = -14, yawRad = 0 },
		{ x = 32, z = 24, yawRad = math.pi / 2 },
		{ x = -24, z = 34, yawRad = math.pi / 2 },
	}
end

-- Item 166: Session-1 chevron guidance. Fresh profiles see chevrons
-- Spawn -> Launch Pad; after Run 1 (first 5 lifetime runs, the
-- Session-1 proxy since profiles carry no session counter) the
-- chevrons reroute Launch Pad -> Garage Hangar. Parts are tagged
-- ChevronStage and toggled client-locally.
function HubLayout.chevronStageForRuns(lifetimeRuns: number): string
	local runs = math.max(0, math.floor(lifetimeRuns))
	if runs == 0 then
		return "toLaunch"
	elseif runs < 5 then
		return "toGarage"
	end
	return "none"
end

HubLayout.CHEVRON_ROUTES = {
	{ id = "toLaunch", fromX = 0, fromZ = 36, toX = -60, toZ = 2, colorKind = "gold" },
	{ id = "toGarage", fromX = -60, fromZ = 2, toX = -42, toZ = 32, colorKind = "cyan" },
} :: { GuideRoute }

function HubLayout.chevronPositions(routeId: string): { DashSegment }
	local route: GuideRoute? = nil
	for _, r in HubLayout.CHEVRON_ROUTES do
		if r.id == routeId then
			route = r
			break
		end
	end
	local out: { DashSegment } = {}
	if route == nil then
		return out
	end
	local rt = route :: GuideRoute
	local dx = rt.toX - rt.fromX
	local dz = rt.toZ - rt.fromZ
	local length = math.sqrt(dx * dx + dz * dz)
	local ux = dx / length
	local uz = dz / length
	local yaw = math.atan2(-uz, ux)
	local travelled = 6
	while length - 4 > travelled do
		table.insert(out, {
			x = rt.fromX + ux * travelled,
			z = rt.fromZ + uz * travelled,
			yawRad = yaw,
			length = 3,
		})
		travelled += 7
	end
	return out
end

-- Item 167: compact hub. Farthest station pair is ~134 studs, so the
-- 24-stud hub walk speed crosses any two stations in under 6 seconds.
HubLayout.HUB_WALK_SPEED = 24
HubLayout.MAX_STATION_WALK_SECONDS = 6

function HubLayout.maxStationWalkSeconds(walkSpeed: number): number
	local best = 0
	for i = 1, #HubLayout.ZONES do
		for j = i + 1, #HubLayout.ZONES do
			local a = HubLayout.ZONES[i]
			local b = HubLayout.ZONES[j]
			local dx = a.x - b.x
			local dz = a.z - b.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > best then
				best = d
			end
		end
	end
	return best / math.max(1, walkSpeed)
end

function HubLayout.stationWalkWithinLimit(walkSpeed: number): boolean
	return HubLayout.maxStationWalkSeconds(walkSpeed) <= HubLayout.MAX_STATION_WALK_SECONDS
end

-- Item 169: blinking runway lights (chase pattern) + hydraulic steam
-- puff cycle along the overlook / pad-row edges.
function HubLayout.runwayLightOnAt(elapsedSeconds: number, index: number): boolean
	return (math.floor(elapsedSeconds * 1.5) + math.floor(index)) % 2 == 0
end

function HubLayout.steamPuffActiveAt(elapsedSeconds: number, index: number): boolean
	local cycle = (elapsedSeconds + math.floor(index) * 0.7) % 3
	return cycle <= 1.4
end

-- Item 170: Recent Big Runs ticker tape for the bottom of the Jumbotron.
function HubLayout.recentRunsTickerText(entries: { any }): string
	local parts: { string } = {}
	for _, e in entries do
		if type(e) == "table" then
			local name = tostring((e :: { [string]: any }).name or "Pilot")
			local dist = math.floor(((e :: { [string]: any }).distance :: number?) or 0)
			local cores = math.floor(((e :: { [string]: any }).coresDestroyed :: number?) or 0)
			if cores > 0 then
				table.insert(parts, string.format("@%s smashed %d Cores!", name, cores))
			else
				table.insert(parts, string.format("@%s hit %sm!", name, formatThousands(dist)))
			end
		end
	end
	if #parts == 0 then
		return "DEMOLITION DAY — FLY YOUR FIRST BIG RUN! • "
	end
	return table.concat(parts, " • ") .. " • "
end

HubLayout.TICKER_SCROLL_STUDS_PER_SEC = 7
HubLayout.TICKER_GAP_STUDS = 24

function HubLayout.tickerOffsetAt(elapsedSeconds: number, textWidthStuds: number): number
	local span = math.max(10, textWidthStuds + HubLayout.TICKER_GAP_STUDS)
	return (elapsedSeconds * HubLayout.TICKER_SCROLL_STUDS_PER_SEC) % span
end

-- Item 172: seasonal/event hook slots (banner poles, bunting, sky
-- preset) so Week 2 / Week 4 live-ops updates re-skin the hub in
-- minutes. Preset ids mirror balance.LIVE_OPS_UPDATES entries.
export type SeasonalPreset = {
	id: string,
	clockTime: number,
	bannerRgb: { number },
	buntingRgb: { number },
	buntingAltRgb: { number },
}

HubLayout.SEASONAL_PRESETS = {
	{
		id = "default",
		clockTime = 16.9,
		bannerRgb = { 252, 212, 44 },
		buntingRgb = { 56, 189, 248 },
		buntingAltRgb = { 246, 118, 24 },
	},
	{
		id = "skyway_week2",
		clockTime = 17.6,
		bannerRgb = { 255, 128, 24 },
		buntingRgb = { 255, 64, 32 },
		buntingAltRgb = { 252, 212, 44 },
	},
	{
		id = "refinery_week4",
		clockTime = 18.4,
		bannerRgb = { 168, 92, 248 },
		buntingRgb = { 168, 92, 248 },
		buntingAltRgb = { 56, 208, 255 },
	},
} :: { SeasonalPreset }

function HubLayout.seasonalPreset(id: string): SeasonalPreset
	for _, preset in HubLayout.SEASONAL_PRESETS do
		if preset.id == id then
			return preset
		end
	end
	return HubLayout.SEASONAL_PRESETS[1]
end

-- Item 173: 10-point radial spawn ring facing the Podium & Overlook
-- (due north, -Z). Adjacent points sit ~3 studs apart so two players
-- never spawn on top of each other.
HubLayout.SPAWN_RING_COUNT = 10
HubLayout.SPAWN_RING_RADIUS = 5

function HubLayout.spawnRingPoint(index: number): Vec2
	local i = ((math.floor(index) - 1) % HubLayout.SPAWN_RING_COUNT + HubLayout.SPAWN_RING_COUNT)
		% HubLayout.SPAWN_RING_COUNT
	local angle = (i / HubLayout.SPAWN_RING_COUNT) * math.pi * 2 - math.pi / 2
	return {
		x = HubLayout.SPAWN_X + math.cos(angle) * HubLayout.SPAWN_RING_RADIUS,
		z = HubLayout.SPAWN_Z + math.sin(angle) * HubLayout.SPAWN_RING_RADIUS,
	}
end

function HubLayout.spawnRingMinPairDistance(): number
	local best = math.huge
	for i = 1, HubLayout.SPAWN_RING_COUNT do
		for j = i + 1, HubLayout.SPAWN_RING_COUNT do
			local a = HubLayout.spawnRingPoint(i)
			local b = HubLayout.spawnRingPoint(j)
			local dx = a.x - b.x
			local dz = a.z - b.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d <= best then
				best = d
			end
		end
	end
	return best
end

-- Item 175: calmer/groovier hub music mix vs the high-energy flight
-- mix; AudioController crossfades between them on launch/return.
HubLayout.HUB_MUSIC_MIX = {
	hubVolume = 0.12,
	hubPlaybackSpeed = 0.84,
	flightVolume = 0.22,
	flightPlaybackSpeed = 1.0,
	crossfadeSeconds = 1.2,
}

return HubLayout
