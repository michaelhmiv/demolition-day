--!strict
--[[
	Landscape - pure shared open-air landscape, skybox & world-architecture
	rules for Demolition Day v2.4 Fix Pass 4 Section 9 (rows 246-275).

	Zero Roblox services so Lune specs assert the exact values the server
	FieldBuilder lays out (theme roads, pooled exterior scenery plans,
	skyline palettes, roof trim kits, CastShadow policy, lighting/bloom
	policy, horizon fade) and validates generated segment plans against
	(row 258 support integrity, row 266 clipping, row 263 breather
	clearings, row 265 risk pockets, row 267 teaching stretch, row 271
	endless generation, row 262 landmark cadence).
]]

local balance = require("./balance")

local Landscape = {}

local function finite(v: number, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

--------------------------------------------------------------------------------
-- Rows 254/275/252: per-theme lighting, deep-band sunset, bloom policy
--------------------------------------------------------------------------------
export type LightingDef = {
	clockTime: number,
	ambientRgb: { number },
	outdoorRgb: { number },
	atmosphereRgb: { number },
	atmosphereDecayRgb: { number },
	haze: number,
	glare: number,
	fogStart: number,
	fogEnd: number,
}

-- Row 254: bright morning Suburbia -> warm midday Main Street -> dusty
-- amber Construction -> golden-hour Downtown -> dramatic sunset Landmark.
Landscape.THEME_LIGHTING = {
	suburbia = {
		clockTime = 10.0,
		ambientRgb = { 102, 114, 134 },
		outdoorRgb = { 140, 158, 182 },
		atmosphereRgb = { 190, 222, 250 },
		atmosphereDecayRgb = { 146, 174, 212 },
		haze = 2.0,
		glare = 0.28,
		fogStart = 260,
		fogEnd = 720,
	},
	main_street = {
		clockTime = 12.5,
		ambientRgb = { 112, 116, 128 },
		outdoorRgb = { 150, 160, 178 },
		atmosphereRgb = { 205, 226, 248 },
		atmosphereDecayRgb = { 150, 178, 214 },
		haze = 1.8,
		glare = 0.30,
		fogStart = 280,
		fogEnd = 760,
	},
	construction = {
		clockTime = 14.5,
		ambientRgb = { 122, 112, 96 },
		outdoorRgb = { 158, 146, 124 },
		atmosphereRgb = { 224, 206, 184 },
		atmosphereDecayRgb = { 168, 152, 128 },
		haze = 3.2,
		glare = 0.34,
		fogStart = 220,
		fogEnd = 620,
	},
	downtown = {
		clockTime = 16.5,
		ambientRgb = { 128, 108, 96 },
		outdoorRgb = { 164, 140, 122 },
		atmosphereRgb = { 242, 198, 162 },
		atmosphereDecayRgb = { 178, 150, 140 },
		haze = 2.2,
		glare = 0.38,
		fogStart = 240,
		fogEnd = 680,
	},
	landmark = {
		clockTime = 17.6,
		ambientRgb = { 126, 94, 96 },
		outdoorRgb = { 168, 128, 116 },
		atmosphereRgb = { 246, 168, 138 },
		atmosphereDecayRgb = { 186, 124, 124 },
		haze = 2.6,
		glare = 0.42,
		fogStart = 220,
		fogEnd = 640,
	},
}

-- Row 254: the deepest distance band always flies under a dramatic sunset,
-- whatever theme stretch it falls in.
Landscape.DEEP_BAND_LIGHTING = {
	clockTime = 18.4,
	ambientRgb = { 112, 84, 104 },
	outdoorRgb = { 152, 114, 122 },
	atmosphereRgb = { 238, 138, 128 },
	atmosphereDecayRgb = { 176, 104, 118 },
	haze = 3.0,
	glare = 0.45,
	fogStart = 200,
	fogEnd = 600,
}

function Landscape.themeLighting(themeId: string, bandId: string?): LightingDef
	if bandId == "band_4_abyss" then
		return Landscape.DEEP_BAND_LIGHTING
	end
	return Landscape.THEME_LIGHTING[themeId] or Landscape.THEME_LIGHTING.suburbia
end

function Landscape.lightingForDistance(themeId: string, distance: number): LightingDef
	local bandId = balance.getDistanceBand(math.max(0, finite(distance, 0))).id
	return Landscape.themeLighting(themeId, bandId)
end

-- Row 275: verified Lighting/Bloom thresholds - emissives glow without the
-- white/yellow wash-out that a low threshold or hot intensity causes.
Landscape.LIGHTING_POLICY = {
	globalShadows = true,
	bloomIntensity = 0.35,
	bloomSize = 20,
	bloomThreshold = 1.05,
	sunRaysIntensity = 0.12,
	sunRaysSpread = 0.65,
	brightness = 2.4,
}

function Landscape.lightingPolicyOk(): boolean
	local p = Landscape.LIGHTING_POLICY
	return p.globalShadows == true
		and p.bloomThreshold >= 0.9
		and p.bloomThreshold <= 1.3
		and p.bloomIntensity <= 0.5
		and p.sunRaysIntensity <= 0.25
end

--------------------------------------------------------------------------------
-- Rows 252/253: horizon blend + smooth fade-in of far segments
--------------------------------------------------------------------------------
Landscape.HORIZON_FADE_START_STUDS = 380
Landscape.HORIZON_FADE_FULL_STUDS = 520

function Landscape.horizonFadeTransparency(distanceStuds: number): number
	local d = math.max(0, finite(distanceStuds, 0))
	if d <= Landscape.HORIZON_FADE_START_STUDS then
		return 0
	end
	local span = Landscape.HORIZON_FADE_FULL_STUDS - Landscape.HORIZON_FADE_START_STUDS
	return math.clamp((d - Landscape.HORIZON_FADE_START_STUDS) / span, 0, 0.95)
end

--------------------------------------------------------------------------------
-- Row 261/272: theme-specific roads + painted distance markers every 500m
--------------------------------------------------------------------------------
export type RoadDef = {
	id: string,
	label: string,
	materialName: string,
	roadRgb: { number },
	edgeRgb: { number },
	dashRgb: { number },
	laneDashXs: { number },
	crosswalkKind: string,
}

Landscape.ROAD_FOR_THEME = {
	suburbia = {
		id = "suburbia",
		label = "QUIET SUBURBAN ASPHALT",
		materialName = "Asphalt",
		roadRgb = { 74, 80, 82 },
		edgeRgb = { 236, 196, 62 },
		dashRgb = { 245, 200, 48 },
		laneDashXs = { 0 },
		crosswalkKind = "zebra",
	},
	main_street = {
		id = "main_street",
		label = "BRICK MAIN STREET",
		materialName = "Brick",
		roadRgb = { 122, 84, 70 },
		edgeRgb = { 240, 240, 238 },
		dashRgb = { 250, 244, 220 },
		laneDashXs = { 0 },
		crosswalkKind = "brick_zebra",
	},
	construction = {
		id = "construction",
		label = "DUSTY CONCRETE",
		materialName = "Concrete",
		roadRgb = { 138, 128, 110 },
		edgeRgb = { 246, 196, 62 },
		dashRgb = { 206, 184, 142 },
		laneDashXs = { 0 },
		crosswalkKind = "plain",
	},
	downtown = {
		id = "downtown",
		label = "SLEEK 4-LANE AVENUE",
		materialName = "Asphalt",
		roadRgb = { 44, 48, 58 },
		edgeRgb = { 238, 242, 248 },
		dashRgb = { 250, 204, 21 },
		laneDashXs = { -13.5, 0, 13.5 },
		crosswalkKind = "zebra",
	},
	landmark = {
		id = "landmark",
		label = "LANDMARK AVENUE",
		materialName = "Asphalt",
		roadRgb = { 58, 60, 70 },
		edgeRgb = { 250, 204, 21 },
		dashRgb = { 245, 200, 48 },
		laneDashXs = { -13.5, 0, 13.5 },
		crosswalkKind = "zebra",
	},
}

function Landscape.roadForTheme(themeId: string): RoadDef
	return Landscape.ROAD_FOR_THEME[themeId] or Landscape.ROAD_FOR_THEME.suburbia
end

-- Row 261: the painted tarmac marker for a segment is the 500m multiple
-- that falls inside (distanceStart, distanceEnd]; nil when none does.
function Landscape.distanceMarkerForSegment(distanceStart: number, distanceEnd: number): number?
	local mark = math.floor(finite(distanceEnd, 0) / 500) * 500
	if mark >= 500 and distanceStart < mark and distanceEnd >= mark then
		return mark
	end
	return nil
end

--------------------------------------------------------------------------------
-- Rows 246/248/249/250/251: pooled exterior scenery plans & palettes
--------------------------------------------------------------------------------
Landscape.MAX_EXTERIOR_PER_SEGMENT = 15
Landscape.EXTERIOR_FLAGS = {
	Anchored = true,
	CanCollide = false,
	CanTouch = false,
	CanQuery = false,
	CastShadow = false,
}

-- Per-theme pooled exterior instance counts. Every theme stays inside the
-- 15-instance budget row 248 demands (FieldBuilder builds exactly these).
Landscape.EXTERIOR_PLANS = {
	suburbia = { hill = 2, fence = 2, pineTrunk = 4, pineCanopy = 4, farRidge = 2 },
	construction = {
		hill = 2,
		craneMast = 2,
		craneJib = 2,
		beacon = 2,
		latticePost = 1,
		latticeBeam = 1,
		overpass = 2,
		overpassPier = 2,
	},
	urban = {
		nearTower = 2,
		farTower = 2,
		beacon = 2,
		cityGround = 2,
		setback = 2,
		spire = 2,
		roadsideTrunk = 1,
		roadsideCanopy = 1,
	},
}

function Landscape.exteriorPlanFor(themeId: string): { [string]: number }
	if themeId == "suburbia" then
		return Landscape.EXTERIOR_PLANS.suburbia
	elseif themeId == "construction" then
		return Landscape.EXTERIOR_PLANS.construction
	end
	return Landscape.EXTERIOR_PLANS.urban
end

function Landscape.exteriorTotalFor(themeId: string): number
	local total = 0
	for _, n in Landscape.exteriorPlanFor(themeId) do
		total += n
	end
	return total
end

-- Row 249: muted downtown palettes - slate, warm concrete, teal glass,
-- brick. Window grids on these towers are uniform glowing cyan squares.
Landscape.SKYLINE_PALETTES = {
	{ 42, 50, 66 },
	{ 138, 126, 110 },
	{ 52, 96, 104 },
	{ 122, 74, 62 },
}

function Landscape.skylinePaletteIndex(segmentIndex: number, side: number): number
	local seg = math.max(1, math.floor(finite(segmentIndex, 1)))
	local sideOff = if side < 0 then 0 else 2
	return ((seg + sideOff - 1) % 4) + 1
end

function Landscape.skylinePalette(segmentIndex: number, side: number): { number }
	return Landscape.SKYLINE_PALETTES[Landscape.skylinePaletteIndex(segmentIndex, side)]
end

-- Row 268: exterior scenery stays soft/desaturated so destructible
-- foreground, red explosives and glowing pickups pop. Saturation here is
-- the simple (max-min)/max chroma ratio on 0-255 channel values.
function Landscape.saturationOf(rgb: { number }): number
	local mx = math.max(rgb[1], rgb[2], rgb[3])
	if mx <= 0 then
		return 0
	end
	local mn = math.min(rgb[1], rgb[2], rgb[3])
	return (mx - mn) / mx
end

Landscape.EXTERIOR_PALETTES = {
	suburbiaHill = { 88, 152, 92 },
	suburbiaFarRidge = { 92, 128, 120 },
	forestNear = { 64, 124, 72 },
	forestFar = { 52, 102, 62 },
	constructionHill = { 132, 118, 98 },
	craneMuted = { 150, 128, 70 },
	overpass = { 104, 110, 120 },
	cityGround = { 64, 70, 82 },
} :: { [string]: { number } }

-- Row 268 ceiling: no exterior backdrop colour may out-saturate the
-- hazard/pickup accents it sits behind.
Landscape.EXTERIOR_MAX_SATURATION = 0.55
Landscape.EXPLOSIVE_RGB = { 239, 36, 36 }

function Landscape.exteriorContrastOk(): boolean
	for _, rgb in Landscape.EXTERIOR_PALETTES do
		if Landscape.saturationOf(rgb :: { number }) > Landscape.EXTERIOR_MAX_SATURATION then
			return false
		end
	end
	for _, rgb in Landscape.SKYLINE_PALETTES do
		if Landscape.saturationOf(rgb) > Landscape.EXTERIOR_MAX_SATURATION then
			return false
		end
	end
	return Landscape.saturationOf(Landscape.EXPLOSIVE_RGB) > Landscape.EXTERIOR_MAX_SATURATION
end

--------------------------------------------------------------------------------
-- Row 269: zero-physics background animation (pure curves the client applies
-- to anchored scenery: slow crane-jib sway + 2Hz rooftop beacon blink)
--------------------------------------------------------------------------------
function Landscape.craneJibYaw(t: number, phase: number): number
	return math.sin(finite(t, 0) * 0.35 + finite(phase, 0)) * 0.6
end

function Landscape.beaconOnAt(t: number): boolean
	return (math.floor(math.max(0, finite(t, 0)) * 2) % 2) == 0
end

function Landscape.beaconTransparency(t: number): number
	return if Landscape.beaconOnAt(t) then 0.05 else 0.85
end

--------------------------------------------------------------------------------
-- Row 259: unmistakable material visuals at 110 m/s. FieldBuilder lays the
-- base colour/material from this table and adds the named trim kit.
--------------------------------------------------------------------------------
Landscape.MATERIAL_VISUALS = {
	glass = {
		rgb = { 96, 226, 255 },
		material = "Glass",
		transparency = 0.34,
		reflectance = 0.38,
		trim = "dark_mullions",
	},
	wood = {
		rgb = { 196, 134, 72 },
		material = "WoodPlanks",
		transparency = 0,
		reflectance = 0,
		trim = "framing_strips",
	},
	stone = {
		rgb = { 148, 152, 160 },
		material = "Brick",
		transparency = 0,
		reflectance = 0,
		trim = "foundation_strip",
	},
	steel = {
		rgb = { 58, 68, 84 },
		material = "DiamondPlate",
		transparency = 0,
		reflectance = 0.05,
		trim = "hazard_stripe",
	},
}

function Landscape.materialVisual(materialId: string)
	return Landscape.MATERIAL_VISUALS[materialId] or Landscape.MATERIAL_VISUALS.wood
end

--------------------------------------------------------------------------------
-- Row 257: roof trim kit for eligible roof/part slabs
--------------------------------------------------------------------------------
Landscape.ROOF_TRIM_KINDS = {
	"parapet_front",
	"parapet_back",
	"parapet_left",
	"parapet_right",
	"ac_unit",
	"skylight",
}

function Landscape.isTrimEligibleRoof(partId: string, kind: string): boolean
	if kind ~= "roof" then
		return false
	end
	return string.find(partId, "_roof", 1, true) ~= nil
		or string.find(partId, "_span", 1, true) ~= nil
		or string.find(partId, "_slab", 1, true) ~= nil
		or string.find(partId, "_deck", 1, true) ~= nil
		or string.find(partId, "arch_header", 1, true) ~= nil
end

--------------------------------------------------------------------------------
-- Row 270: selective directional CastShadow on major foreground buildings
--------------------------------------------------------------------------------
function Landscape.castShadowFor(materialId: string, heightStuds: number, kind: string): boolean
	if kind == "core" then
		return true
	end
	if materialId == "glass" then
		return false
	end
	if materialId == "steel" then
		return true
	end
	if materialId == "stone" or materialId == "wood" then
		return finite(heightStuds, 0) >= 8
	end
	return false
end

--------------------------------------------------------------------------------
-- Row 247: localized reactive boundary shimmer (hex-grid patch within
-- 15 studs of the side/ceiling; invisible past that - no glass tunnel).
--------------------------------------------------------------------------------
Landscape.BOUNDARY_SHIMMER_DISTANCE = 15
Landscape.BOUNDARY_HEX_COLS = 4
Landscape.BOUNDARY_HEX_ROWS = 3
Landscape.BOUNDARY_PATCH_SIDE_STUDS = 26
Landscape.BOUNDARY_PATCH_HEIGHT_STUDS = 18

function Landscape.boundaryShimmerT(distanceToBoundary: number): number
	local d = math.max(0, finite(distanceToBoundary, 999))
	return math.clamp(1 - d / Landscape.BOUNDARY_SHIMMER_DISTANCE, 0, 1)
end

function Landscape.boundaryShimmerTransparency(distanceToBoundary: number): number
	local t = Landscape.boundaryShimmerT(distanceToBoundary)
	if t <= 0 then
		return 1
	end
	return 1 - t * 0.58
end

--------------------------------------------------------------------------------
-- Rows 246/262/263/264/265/266/267/271: generator plan validation
--------------------------------------------------------------------------------
-- PlanLike mirrors the full CanyonGenerator SegmentPlan shape so real
-- generated plans (and only they) satisfy it under --!strict exact
-- table typing. Landscape only reads the trending fields below.
export type PartLike = {
	id: string,
	kind: "core" | "depot" | "explosive" | "prop" | "roof" | "support" | "tanker" | "wall",
	materialId: string,
	maxHealth: number,
	baseDamageValue: number,
	isLoadBearing: boolean,
	isWeakPoint: boolean,
	isCore: boolean,
	supportedBy: { string },
	position: { number },
	size: { number },
	debrisLifetime: number,
	unanchorBatch: number,
	coreValueMult: number?,
	-- FP5 Section 3 authored tags mirrored from FieldPartSpec.
	variant: string?,
	isKeystone: boolean?,
	floorIndex: number?,
	structureId: string?,
	isPreCracked: boolean?,
}

export type PickupLike = {
	id: string,
	kind: "empty" | "fuel" | "score" | "shield",
	lineType: "natural" | "detour" | "risk",
	position: { number },
	value: number,
}

export type UpdraftLike = {
	id: string,
	position: { number },
	radius: number,
	height: number,
	liftPerSec: number,
}

export type PlanLike = {
	seed: number,
	segmentIndex: number,
	distanceStart: number,
	distanceEnd: number,
	themeId: string,
	bandId: string,
	archetypeId: string,
	isTeaching: boolean,
	parts: { PartLike },
	pickups: { PickupLike },
	updrafts: { UpdraftLike },
	structureCount: number,
}

function Landscape.partBottom(part: PartLike): number
	return finite(part.position[2], 0) - finite(part.size[2], 0) * 0.5
end

function Landscape.partTop(part: PartLike): number
	return finite(part.position[2], 0) + finite(part.size[2], 0) * 0.5
end

-- Row 266: AABB penetration depth (minimum axis overlap). Zero when the
-- boxes are separated on any axis. Embedded joins (a support meeting its
-- slab) penetrate by well under the 1-stud clipping threshold.
function Landscape.penetrationDepth(a: PartLike, b: PartLike): number
	local ox = math.min(a.position[1] + a.size[1] * 0.5, b.position[1] + b.size[1] * 0.5)
		- math.max(a.position[1] - a.size[1] * 0.5, b.position[1] - b.size[1] * 0.5)
	if ox <= 0 then
		return 0
	end
	local oy = math.min(a.position[2] + a.size[2] * 0.5, b.position[2] + b.size[2] * 0.5)
		- math.max(a.position[2] - a.size[2] * 0.5, b.position[2] - b.size[2] * 0.5)
	if oy <= 0 then
		return 0
	end
	local oz = math.min(a.position[3] + a.size[3] * 0.5, b.position[3] + b.size[3] * 0.5)
		- math.max(a.position[3] - a.size[3] * 0.5, b.position[3] - b.size[3] * 0.5)
	if oz <= 0 then
		return 0
	end
	return math.min(ox, oy, oz)
end

Landscape.CLIP_PENETRATION_LIMIT = 1.0

export type OverlapPair = { a: string, b: string, depth: number }

function Landscape.overlappingPairs(plan: PlanLike): { OverlapPair }
	local pairs: { OverlapPair } = {}
	for i = 1, #plan.parts do
		for j = i + 1, #plan.parts do
			local depth = Landscape.penetrationDepth(plan.parts[i], plan.parts[j])
			if depth > Landscape.CLIP_PENETRATION_LIMIT then
				table.insert(pairs, {
					a = plan.parts[i].id,
					b = plan.parts[j].id,
					depth = depth,
				})
			end
		end
	end
	return pairs
end

-- Row 266: building-to-BUILDING clipping. Parts of one authored building
-- (its tower/shop/bridge/water-tower unit token) legitimately embed by up
-- to ~1.8 studs where a floor slab crosses its supports; that join is the
-- architecture, not clipping. Two different units (or a prop inside a
-- building) penetrating past 1 stud is the visible overlap row 266 bans.
function Landscape.unitKeyOf(partId: string): string
	local token = string.match(partId, "_(twr%d+)_")
		or string.match(partId, "_(shop%d+)_")
		or string.match(partId, "_(br%d+)_")
		or string.match(partId, "_(wt%d+)_")
	if token ~= nil then
		return token
	end
	return partId
end

local function joinedPair(a: PartLike, b: PartLike): boolean
	if Landscape.unitKeyOf(a.id) == Landscape.unitKeyOf(b.id) then
		return true
	end
	for _, dep in a.supportedBy do
		if dep == b.id then
			return true
		end
	end
	for _, dep in b.supportedBy do
		if dep == a.id then
			return true
		end
	end
	-- Siblings seated on the same supporter (facade + slab on one post pair)
	-- are one building's joinery, not two buildings clipping.
	for _, da in a.supportedBy do
		for _, db in b.supportedBy do
			if da == db then
				return true
			end
		end
	end
	return false
end

function Landscape.buildingClips(plan: PlanLike): { OverlapPair }
	local clips: { OverlapPair } = {}
	for _, pair in Landscape.overlappingPairs(plan) do
		local pa: PartLike? = nil
		local pb: PartLike? = nil
		for _, part in plan.parts do
			if part.id == pair.a then
				pa = part
			elseif part.id == pair.b then
				pb = part
			end
		end
		if pa ~= nil and pb ~= nil and not joinedPair(pa :: PartLike, pb :: PartLike) then
			table.insert(clips, pair)
		end
	end
	return clips
end

-- Row 258: every elevated wall/roof/core must name a supporter that exists
-- in the same plan, or rest on the ground (bottom at or below 1.5 studs).
function Landscape.unsupportedParts(plan: PlanLike): { string }
	local ids: { [string]: boolean } = {}
	for _, p in plan.parts do
		ids[p.id] = true
	end
	local bad: { string } = {}
	for _, p in plan.parts do
		if p.kind == "wall" or p.kind == "roof" or p.kind == "core" then
			if Landscape.partBottom(p) > 1.5 then
				if #p.supportedBy == 0 then
					table.insert(bad, p.id)
				else
					for _, dep in p.supportedBy do
						if not ids[dep] then
							table.insert(bad, p.id)
							break
						end
					end
				end
			end
		end
	end
	return bad
end

-- Row 263: a breather clearing keeps the centre corridor open - no part
-- may intrude within 14 studs of the centre line.
Landscape.BREATHER_CLEAR_HALF_WIDTH = 14

function Landscape.isBreatherClear(plan: PlanLike): boolean
	for _, p in plan.parts do
		local edge = math.abs(finite(p.position[1], 0)) - finite(p.size[1], 0) * 0.5
		if edge < Landscape.BREATHER_CLEAR_HALF_WIDTH then
			return false
		end
	end
	return true
end

-- Row 265: a risk-priced pocket guards its pickup with a breakable barrier
-- part just ahead of it (larger z = nearer the incoming rocket).
function Landscape.hasRiskPocket(plan: PlanLike): boolean
	local hasRiskPickup = false
	for _, slot in plan.pickups do
		if slot.lineType == "risk" and slot.kind ~= "empty" then
			hasRiskPickup = true
			local guarded = false
			for _, p in plan.parts do
				if string.find(p.id, "risk", 1, true) ~= nil then
					if
						math.abs(p.position[3] - slot.position[3]) <= 9
						and math.abs(p.position[1] - slot.position[1]) <= 8
					then
						guarded = true
						break
					end
				end
			end
			if not guarded then
				return false
			end
		end
	end
	return hasRiskPickup
end

Landscape.TEACHING_SEGMENTS = 3 -- 3 x 68-stud segments cover the first 150m+ (row 267)

-- Row 267: the teaching stretch is glass-only (the one designed soft wood
-- frame excepted), wide. FP5 item 302 choreography: arch 0-60m, fuel
-- slightly right 60-140m, soft wood 140-220m, normal from segment 4.
function Landscape.teachingPlanOk(plan: PlanLike): boolean
	if not plan.isTeaching then
		return false
	end
	local seg = plan.segmentIndex
	local hasArch = false
	local hasFuelRight = false
	local hasWood = false
	local hasGlassAny = false
	for _, pk in plan.pickups do
		local dist = math.abs(pk.position[3])
		local x = pk.position[1]
		if pk.kind == "fuel" and dist >= 60 and 140 >= dist and x >= 2 and 12 >= x then
			hasFuelRight = true
		end
	end
	for _, p in plan.parts do
		local dist = math.abs(p.position[3])
		if p.materialId == "glass" then
			hasGlassAny = true
		end
		if p.materialId == "glass" and 60 >= dist then
			hasArch = true
		end
		if p.materialId == "wood" and dist >= 140 and 220 >= dist then
			hasWood = true
		end
		if p.materialId ~= "glass" and string.find(p.id, "wood_frame", 1, true) == nil then
			return false
		end
		if 5 > Landscape.partBottom(p) then
			local offCentreSupport = p.kind == "support" and math.abs(p.position[1]) >= 9
			if not offCentreSupport then
				return false
			end
		end
	end
	if seg == 1 then
		return hasArch
	end
	if seg == 2 then
		-- Beat 2 lands at 64m on segment 1; segment 2 bridges with the
		-- second wide glass arch for players who bounced over beat 1.
		return hasGlassAny or hasFuelRight
	end
	if seg == 3 then
		return hasWood
	end
	return true
end

-- Row 262: landmark set-pieces every ~400m (every 5th 68-stud segment is
-- 340m; the landmark_setpiece archetype lands on the same cadence).
Landscape.LANDMARK_CADENCE_SEGMENTS = 5
Landscape.LANDMARK_VARIANTS = {
	"water_tower",
	"tower",
	"suspension_bridge",
	"clocktower",
	"refinery_tank_farm",
}

function Landscape.isLandmarkSegment(segmentIndex: number, archetypeId: string): boolean
	if archetypeId == "breather_gap" then
		return false -- row 263: a breather clearing never takes a centre landmark
	end
	return archetypeId == "landmark_setpiece"
		or (math.max(1, math.floor(segmentIndex)) % Landscape.LANDMARK_CADENCE_SEGMENTS) == 0
end

function Landscape.landmarkVariantFor(segmentIndex: number): string
	local cycle =
		math.floor(math.max(1, math.floor(segmentIndex)) / Landscape.LANDMARK_CADENCE_SEGMENTS)
	return Landscape.LANDMARK_VARIANTS[(cycle % #Landscape.LANDMARK_VARIANTS) + 1]
end

function Landscape.landmarkSegmentOk(plan: PlanLike): boolean
	if not Landscape.isLandmarkSegment(plan.segmentIndex, plan.archetypeId) then
		return true
	end
	for _, p in plan.parts do
		if p.isCore or p.kind == "core" then
			return true
		end
	end
	return false
end

-- Row 271: the endless generator has no terminal segment. The visual
-- builder must always have plans through current segment + lookahead.
Landscape.LOOKAHEAD_SEGMENTS = 6

function Landscape.requiredLastSegment(distance: number, segmentLengthStuds: number): number
	local segLen = math.max(1, finite(segmentLengthStuds, 68))
	local current = math.floor(math.max(0, finite(distance, 0)) / segLen) + 1
	return current + Landscape.LOOKAHEAD_SEGMENTS
end

-- Aggregated issue list for one plan (rows 258 + 266).
function Landscape.planIssues(plan: PlanLike): { string }
	local issues: { string } = {}
	for _, id in Landscape.unsupportedParts(plan) do
		table.insert(issues, "unsupported:" .. id)
	end
	for _, pair in Landscape.buildingClips(plan) do
		table.insert(issues, "clip:" .. pair.a .. "/" .. pair.b)
	end
	return issues
end

--------------------------------------------------------------------------------
-- FP5 Section 4 (items 76-100): canyon design, set-pieces & pacing grammar.
-- Pure rules the CanyonGenerator authors, FieldBuilder renders and the
-- client lights from. Numbers live in balance.CANYON_FP5.
--------------------------------------------------------------------------------
-- Item 85: Distance-Band Visual Escalation (independent of the economy
-- bands): bright morning -> crisp midday -> golden afternoon -> amber
-- sunset -> twilight neon city as the run deepens.
export type VisualBandDef = {
	id: string,
	label: string,
	minDistance: number,
	clockTime: number,
	ambientRgb: { number },
	outdoorRgb: { number },
	atmosphereRgb: { number },
	atmosphereDecayRgb: { number },
	haze: number,
	glare: number,
	fogStart: number,
	fogEnd: number,
}

Landscape.VISUAL_BANDS = {
	{
		id = "visual_1_morning",
		label = "Bright Morning",
		minDistance = 0,
		clockTime = 9.8,
		ambientRgb = { 104, 116, 136 },
		outdoorRgb = { 144, 162, 186 },
		atmosphereRgb = { 192, 224, 252 },
		atmosphereDecayRgb = { 150, 178, 214 },
		haze = 1.8,
		glare = 0.28,
		fogStart = 280,
		fogEnd = 780,
	},
	{
		id = "visual_2_midday",
		label = "Crisp Midday",
		minDistance = 750,
		clockTime = 12.8,
		ambientRgb = { 114, 118, 130 },
		outdoorRgb = { 154, 164, 182 },
		atmosphereRgb = { 208, 230, 250 },
		atmosphereDecayRgb = { 154, 182, 218 },
		haze = 1.6,
		glare = 0.30,
		fogStart = 300,
		fogEnd = 800,
	},
	{
		id = "visual_3_golden",
		label = "Golden Afternoon",
		minDistance = 1500,
		clockTime = 16.2,
		ambientRgb = { 126, 110, 100 },
		outdoorRgb = { 162, 144, 126 },
		atmosphereRgb = { 240, 200, 166 },
		atmosphereDecayRgb = { 176, 152, 144 },
		haze = 2.2,
		glare = 0.38,
		fogStart = 250,
		fogEnd = 700,
	},
	{
		id = "visual_4_sunset",
		label = "Amber Sunset",
		minDistance = 2500,
		clockTime = 17.8,
		ambientRgb = { 124, 96, 100 },
		outdoorRgb = { 166, 130, 118 },
		atmosphereRgb = { 244, 172, 140 },
		atmosphereDecayRgb = { 184, 126, 126 },
		haze = 2.8,
		glare = 0.44,
		fogStart = 220,
		fogEnd = 640,
	},
	{
		id = "visual_5_twilight",
		label = "Twilight Neon City",
		minDistance = 4000,
		clockTime = 19.2,
		ambientRgb = { 84, 76, 118 },
		outdoorRgb = { 116, 104, 150 },
		atmosphereRgb = { 150, 104, 178 },
		atmosphereDecayRgb = { 96, 78, 138 },
		haze = 3.4,
		glare = 0.52,
		fogStart = 170,
		fogEnd = 540,
	},
} :: { VisualBandDef }

function Landscape.visualBandForDistance(distance: number): VisualBandDef
	local d = math.max(0, finite(distance, 0))
	local chosen: VisualBandDef = Landscape.VISUAL_BANDS[1]
	for _, band in Landscape.VISUAL_BANDS do
		if d >= band.minDistance then
			chosen = band
		end
	end
	return chosen
end

function Landscape.visualLightingForDistance(distance: number): VisualBandDef
	return Landscape.visualBandForDistance(distance)
end

-- Item 87: corridor width varies by theme -- Suburbia wide and forgiving,
-- Downtown tighter and taller-feeling. The placement half width bounds
-- where authored units may sit; the road slab half width is what the
-- pilot reads as the corridor.
Landscape.CORRIDOR_PLACEMENT_HALF_WIDTH = {
	suburbia = 36,
	main_street = 34,
	construction = 34,
	downtown = 28,
	landmark = 32,
} :: { [string]: number }

Landscape.ROAD_HALF_WIDTH_FOR_THEME = {
	suburbia = 32,
	main_street = 28,
	construction = 28,
	downtown = 24,
	landmark = 28,
} :: { [string]: number }

function Landscape.corridorPlacementHalfWidthForTheme(themeId: string): number
	return Landscape.CORRIDOR_PLACEMENT_HALF_WIDTH[themeId] or 34
end

function Landscape.roadHalfWidthForTheme(themeId: string): number
	return Landscape.ROAD_HALF_WIDTH_FOR_THEME[themeId] or 28
end

-- Item 88: gentle vertical undulation of the canyon road. The offset only
-- ever raises the road dressing (0..1.2 studs), so grounded structures are
-- never left floating and the logical flight plane stays honest.
Landscape.ROAD_ELEVATION_MAX = 1.2

function Landscape.roadElevationForSegment(segmentIndex: number): number
	local idx = math.max(1, math.floor(finite(segmentIndex, 1)))
	return Landscape.ROAD_ELEVATION_MAX * 0.5 * (1 + math.sin(idx * 0.55))
end

-- Item 94: Rubble Mileposts every 250m (the 250m multiple inside the segment).
function Landscape.milepostForSegment(distanceStart: number, distanceEnd: number): number?
	local step = balance.CANYON_FP5.MILEPOST_EVERY_METERS
	local mark = math.floor(finite(distanceEnd, 0) / step) * step
	if mark >= step and distanceStart < mark and mark <= finite(distanceEnd, 0) then
		return mark
	end
	return nil
end

-- Item 93: painted chevrons lead into the next landmark segment.
function Landscape.chevronForSegment(segmentIndex: number): boolean
	local idx = math.floor(finite(segmentIndex, 1))
	return idx >= 1 and (idx + 1) % Landscape.LANDMARK_CADENCE_SEGMENTS == 0
end

-- Item 100: distant landmark silhouette ~400 studs before its stretch
-- (6 segments = 408 studs before a cadence landmark).
function Landscape.distantSilhouetteKindForSegment(segmentIndex: number): string?
	local target = math.floor(finite(segmentIndex, 1))
		+ balance.CANYON_FP5.SILHOUETTE_AHEAD_SEGMENTS
	if target % Landscape.LANDMARK_CADENCE_SEGMENTS == 0 then
		return Landscape.landmarkVariantFor(target)
	end
	return nil
end

-- Item 95: distinct roadside foliage/props per theme stretch.
Landscape.ROADSIDE_PROPS_FOR_THEME = {
	suburbia = { "pine", "mailbox", "picket_fence" },
	main_street = { "lamppost", "bench", "parked_sedan" },
	construction = { "barricade", "dumpster", "girder" },
	downtown = { "bus_stop", "billboard", "subway_entrance" },
	landmark = { "banner_pole", "lamppost", "bench" },
} :: { [string]: { string } }

function Landscape.roadsidePropsForTheme(themeId: string): { string }
	return Landscape.ROADSIDE_PROPS_FOR_THEME[themeId]
		or Landscape.ROADSIDE_PROPS_FOR_THEME.landmark
end

-- Item 76: Split-Lane Fork cadence (every ~340m, off the landmark cadence).
function Landscape.isForkSegment(segmentIndex: number): boolean
	local idx = math.floor(finite(segmentIndex, 1))
	return idx % balance.CANYON_FP5.FORK_EVERY_N_SEGMENTS == balance.CANYON_FP5.FORK_RESIDUE
end

-- Item 86: Breather Valley -- the segments right after a landmark segment.
function Landscape.isBreatherValleySegment(segmentIndex: number): boolean
	local idx = math.floor(finite(segmentIndex, 1))
	for back = 1, balance.CANYON_FP5.VALLEY_SEGMENTS_AFTER_LANDMARK do
		local prev = idx - back
		if prev >= 1 and prev % Landscape.LANDMARK_CADENCE_SEGMENTS == 0 then
			return true
		end
	end
	return false
end

-- Items 79-82: signature set-piece per theme stretch slot. The suspension
-- bridge signature (item 83) rides the rotating landmark variant instead.
function Landscape.signatureForSegment(segmentIndex: number, themeId: string): string?
	local offset = (math.max(1, math.floor(finite(segmentIndex, 1))) - 1) % 6
	if themeId == "suburbia" and offset == 3 then
		return "cul_de_sac"
	elseif themeId == "main_street" and offset == 2 then
		return "clocktower_square"
	elseif themeId == "construction" and offset == 1 then
		return "refinery"
	elseif themeId == "downtown" and offset == 5 then
		return "twin_skybridge"
	end
	return nil
end

-- Item 84: Sightline Rule. A tall opaque unit (spanning at least
-- SIGHTLINE_TALL_MIN_HEIGHT, with any non-glass part) blocks a Fuel Cell
-- or Updraft when one of its parts covers the target lane (span widened
-- by SIGHTLINE_CENTRE_TOLERANCE) inside the approach window ahead of it:
-- the player then has under a second to read the pickup and react.
local function tallOpaqueUnits(plan: PlanLike): { [string]: boolean }
	local bottoms: { [string]: number } = {}
	local tops: { [string]: number } = {}
	local opaque: { [string]: boolean } = {}
	for _, q in plan.parts do
		local key = Landscape.unitKeyOf(q.id)
		local b = Landscape.partBottom(q)
		local t = Landscape.partTop(q)
		if bottoms[key] == nil or b < (bottoms[key] :: number) then
			bottoms[key] = b
		end
		if tops[key] == nil or t > (tops[key] :: number) then
			tops[key] = t
		end
		if q.materialId ~= "glass" then
			opaque[key] = true
		end
	end
	local tall: { [string]: boolean } = {}
	for key, top in tops do
		local bottom = bottoms[key]
		if bottom ~= nil and opaque[key] == true then
			tall[key] = (top - bottom) >= balance.CANYON_FP5.SIGHTLINE_TALL_MIN_HEIGHT
		end
	end
	return tall
end

function Landscape.sightlineViolations(plan: PlanLike): { string }
	local tall = tallOpaqueUnits(plan)
	local tol = balance.CANYON_FP5.SIGHTLINE_CENTRE_TOLERANCE
	local ahead = balance.CANYON_FP5.SIGHTLINE_AHEAD_STUDS
	local violations: { string } = {}
	local function checkTarget(id: string, tx: number, ty: number, tz: number)
		for _, q in plan.parts do
			if tall[Landscape.unitKeyOf(q.id)] == true then
				local zNear = q.position[3] + q.size[3] * 0.5
				local zFar = q.position[3] - q.size[3] * 0.5
				if
					zNear > tz + 8
					and zFar < tz + ahead
					and math.abs(q.position[1] - tx) <= q.size[1] * 0.5 + tol
					and math.abs(q.position[2] - ty) <= q.size[2] * 0.5 + 6
				then
					table.insert(violations, id)
					return
				end
			end
		end
	end
	for _, slot in plan.pickups do
		if slot.kind == "fuel" then
			checkTarget(slot.id, slot.position[1], slot.position[2], slot.position[3])
		end
	end
	for _, u in plan.updrafts do
		checkTarget(u.id, u.position[1], u.position[2], u.position[3])
	end
	return violations
end

-- Item 99: every segment keeps at least one collision-free "safe flight
-- tube" of SAFE_TUBE_DIAMETER_STUDS. A tube may weave gently between
-- unit rows: discs are sampled every 12 studs along the segment on a
-- 3-stud lateral grid and a disc stays reachable when a clear disc
-- sits within one steering step on the previous slice (generous
-- under air-brake, honest at cruise). Glass parts never block the tube:
-- they are the near-free smash-through material (BRIEF §6.5), so a
-- weaving line through a glass skybridge is a legal flight tube,
-- while solid (non-glass) geometry must always leave a weave open.
function Landscape.hasSafeFlightTube(plan: PlanLike): boolean
	local radius = balance.CANYON_FP5.SAFE_TUBE_DIAMETER_STUDS * 0.5
	local zStart = -finite(plan.distanceStart, 0)
	local zEnd = -finite(plan.distanceEnd, 0)
	local sliceStep = 12
	local xs: { number } = {}
	for x = -30, 30, 3 do
		table.insert(xs, x)
	end
	local ys: { number } = { 14, 20, 26, 32, 38, 44, 50, 56, 62 }
	local nx = #xs
	local ny = #ys
	local prevReachable: { boolean } = {}
	local firstSlice = true
	local slice = 0
	while slice < 12 do
		local zc = zStart - (slice + 0.5) * sliceStep
		if zc < zEnd then
			break
		end
		local sliceParts: { PartLike } = {}
		for _, q in plan.parts do
			local zNear = q.position[3] + q.size[3] * 0.5
			local zFar = q.position[3] - q.size[3] * 0.5
			if
				q.materialId ~= "glass"
				and zNear > zc - sliceStep * 0.5
				and zFar < zc + sliceStep * 0.5
			then
				table.insert(sliceParts, q)
			end
		end
		local reachable: { boolean } = {}
		for cyi = 1, ny do
			for cxi = 1, nx do
				local cx = xs[cxi]
				local cy = ys[cyi]
				local clear = true
				for _, q in sliceParts do
					local dx = math.max(math.abs(cx - q.position[1]) - q.size[1] * 0.5, 0)
					local dy = math.max(math.abs(cy - q.position[2]) - q.size[2] * 0.5, 0)
					if dx * dx + dy * dy < radius * radius then
						clear = false
						break
					end
				end
				local idx = (cyi - 1) * nx + cxi
				if clear then
					if firstSlice then
						reachable[idx] = true
					else
						for dcy = -1, 1 do
							for dcx = -3, 3 do
								local pci = cxi + dcx
								local pcj = cyi + dcy
								if pci >= 1 and pci <= nx and pcj >= 1 and pcj <= ny then
									if prevReachable[(pcj - 1) * nx + pci] == true then
										reachable[idx] = true
										break
									end
								end
							end
							if reachable[idx] == true then
								break
							end
						end
					end
				end
			end
		end
		prevReachable = reachable
		firstSlice = false
		slice += 1
	end
	for _, v in prevReachable do
		if v == true then
			return true
		end
	end
	return false
end

-- Item 91: Moving Props -- deterministic swing/drift math, zero physics.
-- Wrecking-ball offsets hang `radius` studs from the pivot and swing on
-- a sine arc; drone offsets circle the drift centre with a gentle bob.
function Landscape.movingPropSwingAngle(t: number, phase: number, swingSpeed: number): number
	return math.sin(finite(t, 0) * finite(swingSpeed, 0.8) + finite(phase, 0)) * 0.55
end

function Landscape.movingPropOffset(
	kind: string,
	t: number,
	phase: number,
	radius: number,
	swingSpeed: number
): { number }
	if kind == "wrecking_ball" then
		local angle = Landscape.movingPropSwingAngle(t, phase, swingSpeed)
		local r = math.max(0, finite(radius, 0))
		return { math.sin(angle) * r, -math.cos(angle) * r, 0 }
	end
	local tt = finite(t, 0)
	local sp = finite(swingSpeed, 0.5)
	local r = math.max(0, finite(radius, 0))
	local ph = finite(phase, 0)
	return {
		math.cos(tt * sp + ph) * r,
		math.sin(tt * sp * 1.7 + ph) * 1.5,
		math.sin(tt * sp + ph) * r,
	}
end

return Landscape
