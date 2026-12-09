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
	if canCondemn then
		return "★ CONDEMN READY!"
	end
	local pct = math.floor(math.clamp(fraction, 0, 1) * 100)
	return string.format("🔒 CONDEMN %d%%", pct)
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

HubLayout.TAKEOFF_DURATION_SECONDS = 1.2
HubLayout.TAKEOFF_MAX_HEIGHT_STUDS = 55

function HubLayout.takeoffHeightAt(elapsedSeconds: number): number
	local frac = math.clamp(elapsedSeconds / HubLayout.TAKEOFF_DURATION_SECONDS, 0, 1)
	return HubLayout.TAKEOFF_MAX_HEIGHT_STUDS * frac * frac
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

return HubLayout
