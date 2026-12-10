--!strict
--[[
	CanyonGenerator — deterministic procedural endless-canyon segment generator
	for Demolition Day v2.1 (BRIEF §6.3, §6.4, §9A.3, §9B.8).

	Features:
	- Deterministic PRNG per (seed, segmentIndex) so server & replays agree.
	- Fixed theme rotation: Suburbia -> Main Street -> Construction Site ->
	  Downtown -> Landmark Set-Piece, with distance bands escalating material
	  mix, structural density, core value, and pickup scarcity.
	- Authored segment archetypes (8 distinct):
	  street_row, tower_cluster, scaffold_field, tanker_row,
	  landmark_setpiece, breather_gap, pickup_slalom, explosive_depot.
	- Stretch planner enforces:
	  * >= 5 distinct archetypes per 20-segment window
	  * no archetype repeat within 8 segments (except landmark set-pieces spaced on landmark stretch)
	  * density variance inside config band per 50-segment window
	- Environmental toys: chain-reaction propane explosives & thermal updrafts.
	- Pickup slots (fuel/shield/score/empty) on plausible flight lines +
	  destructible resource props (fuel_tanker, shield_depot).
	- Teaching stretch for fresh profiles (isFirstRun = true): wide canyon,
	  glass-only structures on natural line, fuel cell on flight path, one
	  soft wood frame showing integrity cost, zero lethal low-altitude geometry.
	- Course of the Day shared UTC daily seed.
	- FP5 Section 4 (items 76-100): Split-Lane Forks, Slalom Gates,
	  Over/Under Interchanges, five signature set-pieces, the Sightline
	  Rule, Breather Valleys after landmarks, theme corridor widths,
	  road elevation undulation, updraft exit rewards, sideline tankers,
	  Band-3+ moving props, anti-repeat pickup lanes, the deterministic
	  Daily Course Twist, the Deep-Band Steel Gauntlet, and landmark
	  core spacing (every landmark core rides the 5-segment cadence).
]]

local balance = require("./balance")
local DamageModel = require("./DamageModel")
local DestructionPhysics = require("./DestructionPhysics")
local Landscape = require("./Landscape")
local PickupJuice = require("./PickupJuice")
local LiveEvents = require("./LiveEvents")

type FieldPartSpec = DamageModel.FieldPartSpec

local CanyonGenerator = {}

export type PickupKind = "fuel" | "shield" | "score" | "empty"

export type PickupSlotSpec = {
	id: string,
	kind: PickupKind,
	lineType: "natural" | "detour" | "risk",
	position: { number }, -- { x, y, z } relative to course origin
	value: number,
}

export type UpdraftSpec = {
	id: string,
	position: { number }, -- center { x, y, z }
	radius: number,
	height: number,
	liftPerSec: number,
}

export type MovingPropSpec = {
	id: string,
	kind: string, -- "wrecking_ball" | "drone" (item 91)
	pivot: { number }, -- { x, y, z } swing/drift centre
	radius: number,
	phase: number,
	speed: number,
}

export type SegmentPlan = {
	seed: number,
	segmentIndex: number,
	distanceStart: number,
	distanceEnd: number,
	themeId: string,
	bandId: string,
	archetypeId: string,
	isTeaching: boolean,
	parts: { FieldPartSpec },
	pickups: { PickupSlotSpec },
	updrafts: { UpdraftSpec },
	-- FP4 row 302: high-altitude Sky Bonus Ring spec (nil except every 4th segment).
	skyBonusRing: PickupJuice.SkyRingSpec?,
	structureCount: number,
	-- FP5 Section 4 authored tags (items 76-100).
	signatureId: string?,
	elevationOffset: number,
	movingProps: { MovingPropSpec },
	dailyTwistId: string?,
	isBreatherValley: boolean,
	isForkSegment: boolean,
	isSteelGauntlet: boolean,
}

-- 10 authored segment archetypes (BRIEF §6.4a; >= 10 ensures > 8 segment spacing)
CanyonGenerator.ARCHETYPES = {
	"street_row",
	"tower_cluster",
	"scaffold_field",
	"tanker_row",
	"landmark_setpiece",
	"breather_gap",
	"pickup_slalom",
	"explosive_depot",
	"skyway_arch",
	"bridge_span",
}

-- Deterministic Mulberry32-style integer PRNG (pure Luau, no bit32 quirks)
export type Rng = {
	state: number,
}

local MOD32 = 4294967296

function CanyonGenerator.createRng(seed: number): Rng
	local s = math.floor(math.abs(seed)) % MOD32
	if s == 0 then
		s = 1337
	end
	return { state = s }
end

function CanyonGenerator.nextFloat(rng: Rng): number
	rng.state = (rng.state * 1664525 + 1013904223) % MOD32
	return rng.state / MOD32
end

function CanyonGenerator.nextInt(rng: Rng, lo: number, hi: number): number
	if hi <= lo then
		return lo
	end
	return lo + math.floor(CanyonGenerator.nextFloat(rng) * (hi - lo + 1))
end

local function mul32(a: number, b: number): number
	-- Exact (a * b) mod 2^32 via 16-bit chunks: every partial product
	-- stays well under 2^53, so doubles never round.
	local aLo = a % 65536
	local aHi = math.floor(a / 65536)
	local bLo = b % 65536
	local bHi = math.floor(b / 65536)
	local lo = (aLo * bLo) % 4294967296
	local mid = (aLo * bHi + aHi * bLo) % 4294967296
	return (lo + mid * 65536) % 4294967296
end

function CanyonGenerator.dailySeedForDate(utcDate: string): number
	local hash = 2166136261
	for i = 1, #utcDate do
		-- Exact chunked multiply: hash * prime exceeds 2^53 in doubles
		-- and used to round the low bits away (whole months of dates
		-- collapsed onto a handful of identical daily seeds).
		hash = (mul32(hash, 16777619) + string.byte(utcDate, i)) % MOD32
	end
	return math.max(1, hash)
end

-- Item 98: deterministic Daily Course Twist. The tag is a pure function
-- of the daily seed, so every pilot flies the same twisted course; it
-- subtly biases generation for Course of the Day runs only.
export type DailyTwistDef = {
	id: string,
	name: string,
	description: string,
}

CanyonGenerator.DAILY_TWISTS = {
	{
		id = "glass_rush",
		name = "Glass Rush",
		description = "A glass-heavy canyon: early chains shatter fast and loud.",
	},
	{
		id = "skybridge_alley",
		name = "Skybridge Alley",
		description = "Skyway arches and bridge spans crowd the daily line.",
	},
	{
		id = "tanker_canyon",
		name = "Tanker Canyon",
		description = "Fuel tankers line the sidelines -- bank off-line to drink deep.",
	},
	{
		id = "wind_tunnel",
		name = "Wind Tunnel",
		description = "Thermal vents stack the course; ride the lift or burn past.",
	},
} :: { DailyTwistDef }

local function xor32(a: number, b: number): number
	local result = 0
	local place = 1
	for _ = 1, 32 do
		local abit = a % 2
		local bbit = b % 2
		if abit ~= bbit then
			result += place
		end
		a = (a - abit) / 2
		b = (b - bbit) / 2
		place *= 2
	end
	return result
end

function CanyonGenerator.dailyTwistForSeed(seed: number): DailyTwistDef
	-- Splitmix32 finalizer over the full daily seed. FNV date hashes
	-- keep only a handful of distinct low-bit patterns per year, so
	-- any low-bit or single-LCG bucketing starves one twist for whole
	-- years; the xor-shift-multiply avalanche uses every seed bit.
	local z = (math.floor(math.abs(seed)) % 4294967296 + 2654435769) % 4294967296
	z = xor32(z, math.floor(z / 65536))
	z = mul32(z, 2246822519)
	z = xor32(z, math.floor(z / 65536))
	z = mul32(z, 3266489917)
	z = xor32(z, math.floor(z / 65536))
	local idx = math.floor(z / 4294967296 * #CanyonGenerator.DAILY_TWISTS) + 1
	return CanyonGenerator.DAILY_TWISTS[idx]
end

function CanyonGenerator.dailyTwistForDate(utcDate: string): DailyTwistDef
	return CanyonGenerator.dailyTwistForSeed(CanyonGenerator.dailySeedForDate(utcDate))
end

function CanyonGenerator.dailyTwistById(id: string): DailyTwistDef?
	for _, twist in CanyonGenerator.DAILY_TWISTS do
		if twist.id == id then
			return twist
		end
	end
	return nil
end

-- Item 92: anti-repeat pickup lane walk. Lanes cycle left/center/right
-- by a seeded hash, but a lane already used by either of the previous
-- two segments is skipped, so consecutive pickups never camp one edge.
function CanyonGenerator.pickupLaneForSegment(seed: number, segmentIndex: number): string
	local idx = math.max(1, math.floor(segmentIndex))
	local prev1 = -1
	local prev2 = -1
	local lane = 0
	for i = 1, idx do
		local h = (math.abs(seed) % 1000003) * 31 + i * 17 + 4099
		h = (h * 1664525 + 1013904223) % 4294967296
		local base = math.floor((h / 4294967296) * 3)
		lane = base
		if lane == prev1 or lane == prev2 then
			lane = (base + 1) % 3
			if lane == prev1 or lane == prev2 then
				lane = (base + 2) % 3
			end
		end
		prev2 = prev1
		prev1 = lane
	end
	if lane == 0 then
		return "left"
	elseif lane == 1 then
		return "center"
	end
	return "right"
end

-- Fixed theme rotation: Suburbia -> Main Street -> Construction -> Downtown -> Landmark
function CanyonGenerator.getThemeForSegment(segmentIndex: number): string
	local stretchIndex = math.floor((math.max(1, segmentIndex) - 1) / balance.SEGMENTS_PER_STRETCH)
	local idx = (stretchIndex % #balance.THEME_ROTATION) + 1
	return balance.THEME_ROTATION[idx]
end

-- Deterministic stretch planner choosing an archetype for segmentIndex while
-- guaranteeing:
-- (1) No repeats within 8 segments (10 distinct archetypes cycled via seeded
--     Fisher-Yates permutation guarantees exact spacing of 10 > 8 segments).
-- (2) >= 5 distinct archetypes per 20-segment window (guarantees 10 distinct).
function CanyonGenerator.pickArchetype(seed: number, segmentIndex: number, themeId: string): string
	local n = #CanyonGenerator.ARCHETYPES
	local perm = table.clone(CanyonGenerator.ARCHETYPES)
	local rng = CanyonGenerator.createRng(seed * 7919 + 31)
	for i = n, 2, -1 do
		local j = CanyonGenerator.nextInt(rng, 1, i)
		perm[i], perm[j] = perm[j], perm[i]
	end
	-- Item 96: seat the landmark set-piece on a cadence slot
	-- (permutation position 5 lands on segment % 5 == 0), so landmark
	-- cores only ever spawn on the 5-segment cadence -- never within
	-- 100 studs of a cadence landmark core. Still a true permutation,
	-- so the 8-segment spacing guarantee is untouched.
	for swapIdx = 1, n do
		if perm[swapIdx] == "landmark_setpiece" and swapIdx ~= 5 then
			perm[swapIdx], perm[5] = perm[5], perm[swapIdx]
			break
		end
	end
	local idx = ((math.max(1, segmentIndex) - 1) % n) + 1
	local chosen = perm[idx]
	if themeId == "landmark" and chosen == "landmark_setpiece" then
		return chosen
	end
	return chosen
end

local function pickMaterial(
	rng: Rng,
	weights: { glass: number, wood: number, stone: number, steel: number }
): string
	local r = CanyonGenerator.nextFloat(rng)
	local acc = weights.glass
	if r < acc then
		return "glass"
	end
	acc += weights.wood
	if r < acc then
		return "wood"
	end
	acc += weights.stone
	if r < acc then
		return "stone"
	end
	return "steel"
end

local function rollPickupSlot(
	rng: Rng,
	weights: { fuel: number, shield: number, score: number, empty: number }
): PickupKind
	local r = CanyonGenerator.nextFloat(rng)
	local acc = weights.fuel
	if r < acc then
		return "fuel"
	end
	acc += weights.shield
	if r < acc then
		return "shield"
	end
	acc += weights.score
	if r < acc then
		return "score"
	end
	return "empty"
end

local function makePart(
	id: string,
	kind: DamageModel.PartRole,
	materialId: string,
	pos: { number },
	size: { number },
	isLoadBearing: boolean,
	isWeakPoint: boolean,
	isCore: boolean,
	supportedBy: { string },
	batch: number,
	coreValueMult: number?,
	-- FP5 Section 3 authored tags (items 52/53/58/61-65/69).
	variant: string?,
	isKeystone: boolean?,
	floorIndex: number?,
	structureId: string?
): FieldPartSpec
	local mat = balance.MATERIALS[materialId] or balance.MATERIALS.wood
	local volScale = math.clamp((size[1] * size[2] * size[3]) / 160, 0.65, 2.2)
	local maxHp = math.floor(mat.baseHealth * volScale + 0.5)
	-- FP4 row 35: hazard props are thin-walled (see DamageModel brittle rule)
	if kind == "explosive" then
		maxHp = 25
	elseif kind == "tanker" or kind == "depot" then
		maxHp = 35
	end
	local coreScale = if isCore then math.max(0.35, coreValueMult or 0.35) else 1.0
	local baseVal = math.floor(mat.baseHealth * (if isCore then 1.25 * coreScale else 0.9) + 0.5)
	return {
		id = id,
		kind = kind,
		materialId = materialId,
		maxHealth = maxHp,
		baseDamageValue = baseVal,
		isLoadBearing = isLoadBearing,
		isWeakPoint = isWeakPoint,
		isCore = isCore,
		supportedBy = supportedBy,
		position = pos,
		size = size,
		debrisLifetime = balance.PHYSICS.DEBRIS_LIFETIME_SECONDS,
		unanchorBatch = batch,
		coreValueMult = coreValueMult,
		variant = variant,
		isKeystone = isKeystone == true,
		floorIndex = floorIndex,
		structureId = structureId,
	}
end

-- Designed teaching stretch for fresh profiles (BRIEF §3, §9B.8):
-- Wide canyon, glass-only structures on natural line, fuel cell on flight path,
-- one soft wood frame showing integrity cost, zero lethal low-altitude geometry.
function CanyonGenerator.generateTeachingSegment(seed: number, segmentIndex: number): SegmentPlan
	local segLen = balance.SEGMENT_LENGTH_STUDS
	local zStart = -(segmentIndex - 1) * segLen
	local zMid = zStart - segLen * 0.5
	local distStart = (segmentIndex - 1) * segLen
	local distEnd = segmentIndex * segLen

	local parts: { FieldPartSpec } = table.create(8)
	local pickups: { PickupSlotSpec } = table.create(2)
	local updrafts: { UpdraftSpec } = table.create(2)

	local prefix = string.format("teach_%d_", segmentIndex)

	-- Wide, inviting glass archway right on the center line so new players
	-- immediately shatter glass in the first 2-3 seconds (#64)
	local archZ = zStart - 28
	table.insert(
		parts,
		makePart(
			prefix .. "arch_post_L",
			"support",
			"glass",
			{ -10, 20, archZ },
			{ 2.4, 18, 2.4 },
			true,
			true,
			false,
			{},
			1,
			nil
		)
	)
	table.insert(
		parts,
		makePart(
			prefix .. "arch_post_R",
			"support",
			"glass",
			{ 10, 20, archZ },
			{ 2.4, 18, 2.4 },
			true,
			true,
			false,
			{},
			1,
			nil
		)
	)
	table.insert(
		parts,
		makePart(
			prefix .. "glass_center",
			"wall",
			"glass",
			{ 0, 22, archZ },
			{ 17.5, 13, 2.2 },
			false,
			false,
			false,
			{ prefix .. "arch_post_L", prefix .. "arch_post_R" },
			1,
			nil
		)
	)
	table.insert(
		parts,
		makePart(
			prefix .. "arch_header",
			"roof",
			"glass",
			{ 0, 30, archZ },
			{ 22.5, 2.6, 3.2 },
			false,
			false,
			false,
			{ prefix .. "arch_post_L", prefix .. "arch_post_R" },
			1,
			nil
		)
	)
	-- Row 258: the side glass panel rests on two visible posts.
	for _, postSide in { "postL", "postR" } do
		table.insert(
			parts,
			makePart(
				prefix .. "glass_left_" .. postSide,
				"support",
				"glass",
				{ if postSide == "postL" then -22.5 else -13.5, 10, zMid - 16 },
				{ 2.2, 20, 2.2 },
				true,
				false,
				false,
				{},
				1,
				nil
			)
		)
	end
	table.insert(
		parts,
		makePart(
			prefix .. "glass_left",
			"wall",
			"glass",
			{ -18, 24, zMid - 16 },
			{ 11, 11, 2.2 },
			false,
			false,
			false,
			{ prefix .. "glass_left_postL", prefix .. "glass_left_postR" },
			1,
			nil
		)
	)

	-- FP5 item 302 beat 2 (60-140m): the neon Fuel Cell sits slightly
	-- right of the natural line at 64m on segment 1, teaching steering
	-- plus the pickup magnet (still inside the starter magnet radius).
	if segmentIndex == 1 then
		table.insert(pickups, {
			id = prefix .. "fuel_online",
			kind = "fuel",
			lineType = "natural",
			position = { 7, 22, zStart - 64 },
			value = balance.PICKUPS.FUEL_CELL_BASE_RESTORE,
		})
	end

	-- FP5 item 302 beat 3 (140-220m): on segment 3, place one soft wood frame off to the right
	-- showing integrity cost without forcing a lethal ground-level dive
	if segmentIndex == 3 then
		-- Row 258: the soft wood frame likewise rests on two visible posts.
		for _, postSide in { "postL", "postR" } do
			table.insert(
				parts,
				makePart(
					prefix .. "wood_frame_" .. postSide,
					"support",
					"wood",
					{ if postSide == "postL" then 10 else 18, 10, zMid - 8 },
					{ 2.2, 20, 2.5 },
					true,
					false,
					false,
					{},
					2,
					nil
				)
			)
		end
		table.insert(
			parts,
			makePart(
				prefix .. "wood_frame",
				"wall",
				"wood",
				{ 14, 22, zMid - 8 },
				{ 10, 8, 2.5 },
				false,
				true,
				false,
				{ prefix .. "wood_frame_postL", prefix .. "wood_frame_postR" },
				2,
				nil
			)
		)
	end

	-- Friendly thermal updraft on segment 1 so player experiences lift early
	if segmentIndex == 1 then
		table.insert(updrafts, {
			id = prefix .. "updraft_1",
			position = { -12, 16, zMid - 22 },
			radius = 10,
			height = 38,
			liftPerSec = balance.FLIGHT.UPDRAFT_LIFT_PER_SEC,
		})
	end

	return {
		seed = seed,
		segmentIndex = segmentIndex,
		distanceStart = distStart,
		distanceEnd = distEnd,
		themeId = "suburbia",
		bandId = "band_1_opener",
		archetypeId = "teaching_stretch",
		isTeaching = true,
		parts = parts,
		pickups = pickups,
		updrafts = updrafts,
		structureCount = 2,
		elevationOffset = Landscape.roadElevationForSegment(segmentIndex),
		movingProps = {},
		isBreatherValley = false,
		isForkSegment = false,
		isSteelGauntlet = false,
	}
end

function CanyonGenerator.generateSegment(
	seed: number,
	segmentIndex: number,
	isFirstRun: boolean?,
	-- FP5 item 98: Course of the Day runs carry the deterministic daily
	-- twist bias; normal runs never do.
	isDailyCourse: boolean?
): SegmentPlan
	if isFirstRun and segmentIndex <= Landscape.TEACHING_SEGMENTS then
		return CanyonGenerator.generateTeachingSegment(seed, segmentIndex)
	end

	local segLen = balance.SEGMENT_LENGTH_STUDS
	local distStart = (segmentIndex - 1) * segLen
	local distEnd = segmentIndex * segLen
	local zStart = -distStart
	local themeId = CanyonGenerator.getThemeForSegment(segmentIndex)
	local band = balance.getDistanceBand(distStart)
	local archetypeId = CanyonGenerator.pickArchetype(seed, segmentIndex, themeId)

	local rng = CanyonGenerator.createRng(seed * 31337 + segmentIndex * 9973 + 17)

	-- FP5 item 98: Daily Course Twist biases (CotD only, subtle by design).
	local dailyTwistId: string? = nil
	local effWeights = band.materialWeights
	local tankerChanceEff = band.tankerChance
	local updraftChanceEff = band.updraftChance
	local isValleyEarly = Landscape.isBreatherValleySegment(segmentIndex)
	if isDailyCourse == true then
		local twist = CanyonGenerator.dailyTwistForSeed(seed)
		dailyTwistId = twist.id
		if twist.id == "glass_rush" then
			local g = band.materialWeights.glass * balance.CANYON_FP5.GLASS_RUSH_WEIGHT_BOOST
			local w = band.materialWeights.wood
			local st = band.materialWeights.stone
			local sl = band.materialWeights.steel
			local sumW = g + w + st + sl
			effWeights = { glass = g / sumW, wood = w / sumW, stone = st / sumW, steel = sl / sumW }
		elseif twist.id == "tanker_canyon" then
			tankerChanceEff =
				math.min(0.3, band.tankerChance * balance.CANYON_FP5.TANKER_CANYON_BOOST)
		elseif twist.id == "wind_tunnel" then
			updraftChanceEff =
				math.min(0.65, band.updraftChance * balance.CANYON_FP5.WIND_TUNNEL_BOOST)
		elseif
			twist.id == "skybridge_alley"
			and archetypeId ~= "skyway_arch"
			and archetypeId ~= "bridge_span"
			and archetypeId ~= "breather_gap"
			and not isValleyEarly
		then
			if CanyonGenerator.nextFloat(rng) < balance.CANYON_FP5.SKYBRIDGE_ALLEY_BIAS_CHANCE then
				archetypeId = if segmentIndex % 2 == 0 then "skyway_arch" else "bridge_span"
			end
		end
	end

	-- FP5 item 241: Glass Madness live event re-weights glass upward and
	-- renormalizes (exactly 1.0 while the flag is off, so every shipped
	-- distribution and the Monte Carlo gate stay bit-identical).
	local liveGlassMult = LiveEvents.glassWeightMultForDate(nil)
	if liveGlassMult > 1 then
		local g2 = effWeights.glass * liveGlassMult
		local sum2 = g2 + effWeights.wood + effWeights.stone + effWeights.steel
		effWeights = {
			glass = g2 / sum2,
			wood = effWeights.wood / sum2,
			stone = effWeights.stone / sum2,
			steel = effWeights.steel / sum2,
		}
	end

	local parts: { FieldPartSpec } = table.create(24)
	local pickups: { PickupSlotSpec } = table.create(2)
	local updrafts: { UpdraftSpec } = table.create(2)
	local prefix = string.format("seg_%d_", segmentIndex)
	local structureCount = 0
	-- FP5 Section 4 shared authored-overlay state (items 76-100).
	local interchangePlaced = false
	local interchangeDeckZ = 0
	local updraftRewardRing: PickupJuice.SkyRingSpec? = nil
	local signaturePlaced: string? = nil
	local clocktowerFuelZ: number? = nil

	-- Row 266: a candidate box (centre + half-extents) must not penetrate
	-- any already-placed part, so props never clip into buildings.
	local function boxPenetrates(
		px: number,
		py: number,
		pz: number,
		hx: number,
		hy: number,
		hz: number
	): boolean
		for _, q in parts do
			if
				math.abs(px - q.position[1]) < hx + q.size[1] * 0.5
				and math.abs(py - q.position[2]) < hy + q.size[2] * 0.5
				and math.abs(pz - q.position[3]) < hz + q.size[3] * 0.5
			then
				return true
			end
		end
		return false
	end

	local function unitKeyOfLocal(partId: string): string
		local token = string.match(partId, "_(twr%d+)_")
			or string.match(partId, "_(shop%d+)_")
			or string.match(partId, "_(br%d+)_")
			or string.match(partId, "_(wt%d+)_")
		if token ~= nil then
			return token
		end
		return partId
	end

	-- FP5 item 87: corridor placement width varies by theme.
	local halfW = Landscape.corridorPlacementHalfWidthForTheme(themeId)
	local safeMinY = balance.FLIGHT.GROUND_LETHAL_Y + 6.5 -- reachable legal geometry above ground
	local safeMaxY = balance.FLIGHT.CANYON_CEILING_Y - 14

	-- Varied multi-story & themed architectural templates (#53-#58, #61, #63)
	local function addMultiStoryTower(
		unitIdx: number,
		cx: number,
		cz: number,
		matId: string,
		stories: number,
		hasCore: boolean
	)
		structureCount += 1
		local u = string.format("%stwr%d_", prefix, unitIdx)
		local storyH = 10
		local w = if stories >= 4 then 15 else 13
		local prevSupL = ""
		local prevSupR = ""
		local topRoof = ""

		for s = 1, stories do
			local yMid = (s - 1) * storyH + storyH * 0.5
			local supL = string.format("%ss%d_supL", u, s)
			local supR = string.format("%ss%d_supR", u, s)
			local facade = string.format("%ss%d_win", u, s)
			local slab = string.format("%ss%d_slab", u, s)
			local deps: { string } = if s == 1 then {} else { prevSupL, prevSupR }

			-- FP5 items 52/53: ground-floor columns are thicker and heavier
			-- (glass bases upgrade to wood); upper stories step down to
			-- lighter Wood/Glass so striking high pays differently.
			local supportMat = DestructionPhysics.floorMaterialFor(matId, s)
			local supW = DestructionPhysics.floorSupportWidth(s, 2.6)
			local isKeystone = DestructionPhysics.isKeystoneStory(stories, s)
			table.insert(
				parts,
				makePart(
					supL,
					"support",
					supportMat,
					{ cx - w * 0.45, yMid, cz },
					{ supW, storyH, supW + 0.2 },
					true,
					s == 1,
					false,
					deps,
					s,
					nil,
					nil,
					isKeystone,
					s
				)
			)
			table.insert(
				parts,
				makePart(
					supR,
					"support",
					supportMat,
					{ cx + w * 0.45, yMid, cz },
					{ supW, storyH, supW + 0.2 },
					true,
					s == 1,
					false,
					deps,
					s,
					nil,
					nil,
					isKeystone,
					s
				)
			)
			local facadeMat = if themeId == "downtown" or s >= 2 then "glass" else matId
			table.insert(
				parts,
				makePart(
					facade,
					"wall",
					facadeMat,
					{ cx, yMid, cz + 2.4 },
					{ w - 3.0, storyH - 1.5, 2.0 },
					false,
					false,
					false,
					{ supL, supR },
					s,
					nil,
					nil,
					false,
					s
				)
			)
			table.insert(
				parts,
				makePart(
					slab,
					"roof",
					matId,
					{ cx, s * storyH + 0.8, cz },
					{ w + 1.4, 2.0, 7.6 },
					false,
					false,
					false,
					{ supL, supR },
					s + 1,
					nil
				)
			)
			prevSupL = supL
			prevSupR = supR
			topRoof = slab
		end

		-- FP5 item 63: Rooftop Billboard Frame high on Downtown roofs --
		-- thin glass that shatters cleanly for high-altitude chains.
		if themeId == "downtown" and not hasCore and stories >= 3 then
			table.insert(
				parts,
				makePart(
					u .. "billboardframe",
					"wall",
					"glass",
					{ cx, stories * storyH + 4.6, cz },
					{ 12, 6, 0.8 },
					false,
					false,
					false,
					{ topRoof },
					stories + 1,
					nil,
					"billboard_frame",
					false,
					stories
				)
			)
		end

		if hasCore then
			local topY = stories * storyH + 5.8
			-- FP5 item 62: alternate Downtown cores are armored Bank
			-- Vaults (steel shell hiding a gold-bar burst).
			local coreMat = matId
			local coreVariant: string? = nil
			if themeId == "downtown" and unitIdx % 2 == 1 then
				coreMat = "steel"
				coreVariant = "bank_vault"
			end
			table.insert(
				parts,
				makePart(
					u .. "core",
					"core",
					coreMat,
					{ cx, math.min(safeMaxY, topY), cz },
					{ 6.5, 6.5, 6.5 },
					false,
					true,
					true,
					{ topRoof },
					stories + 1,
					band.coreValueMult,
					coreVariant
				)
			)
		end
	end

	local function addOverheadBridge(
		unitIdx: number,
		cz: number,
		matId: string,
		hasCore: boolean
	): number
		structureCount += 1
		local u = string.format("%sbr%d_", prefix, unitIdx)
		local deckY = 24 + CanyonGenerator.nextInt(rng, 0, 12)
		local pierL = u .. "pierL"
		local pierR = u .. "pierR"
		local span = u .. "span"
		local truss = u .. "truss"

		table.insert(
			parts,
			makePart(
				pierL,
				"support",
				matId,
				{ -26, deckY * 0.5, cz },
				{ 4.0, deckY, 4.5 },
				true,
				true,
				false,
				{},
				1,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				pierR,
				"support",
				matId,
				{ 26, deckY * 0.5, cz },
				{ 4.0, deckY, 4.5 },
				true,
				true,
				false,
				{},
				1,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				span,
				"roof",
				matId,
				{ 0, deckY + 1.5, cz },
				{ 56, 3.0, 8.0 },
				false,
				false,
				false,
				{ pierL, pierR },
				2,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				truss,
				"wall",
				"glass",
				{ 0, deckY + 8.5, cz },
				{ 36, 10, 2.2 },
				false,
				false,
				false,
				{ span },
				2,
				nil
			)
		)
		if hasCore then
			table.insert(
				parts,
				makePart(
					u .. "core",
					"core",
					matId,
					{ 0, math.min(safeMaxY, deckY + 16), cz },
					{ 7.0, 7.0, 7.0 },
					false,
					true,
					true,
					{ span },
					3,
					band.coreValueMult
				)
			)
		end
		return deckY
	end

	local function addWaterTowerOrBillboard(
		unitIdx: number,
		cx: number,
		cz: number,
		matId: string,
		isLandmark: boolean
	)
		structureCount += 1
		local u = string.format("%swt%d_", prefix, unitIdx)
		local legH = if isLandmark then 28 else 20
		local legL = u .. "legL"
		local legR = u .. "legR"
		local deck = u .. "deck"

		table.insert(
			parts,
			makePart(
				legL,
				"support",
				"steel",
				{ cx - 5.5, legH * 0.5, cz },
				{ 2.2, legH, 2.2 },
				true,
				true,
				false,
				{},
				1,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				legR,
				"support",
				"steel",
				{ cx + 5.5, legH * 0.5, cz },
				{ 2.2, legH, 2.2 },
				true,
				true,
				false,
				{},
				1,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				deck,
				"roof",
				matId,
				{ cx, legH + 1.2, cz },
				{ 15, 2.2, 8.5 },
				false,
				false,
				false,
				{ legL, legR },
				2,
				nil
			)
		)
		if isLandmark then
			-- FP5 item 61: Pressurized Water Tower landmark core --
			-- translucent blue tank whose burst washes out the stilts.
			table.insert(
				parts,
				makePart(
					u .. "core",
					"core",
					matId,
					{ cx, legH + 8.0, cz },
					{ 9.0, 10.5, 9.0 },
					false,
					true,
					true,
					{ deck },
					2,
					band.coreValueMult * 1.25,
					"water_tower"
				)
			)
		else
			table.insert(
				parts,
				makePart(
					u .. "billboard",
					"wall",
					"glass",
					{ cx, legH + 7.5, cz + 2.0 },
					{ 16, 9.5, 2.0 },
					false,
					false,
					false,
					{ deck },
					2,
					nil
				)
			)
		end
	end

	local function addSuburbiaOrStorefront(
		unitIdx: number,
		cx: number,
		cz: number,
		matId: string,
		hasCore: boolean
	)
		structureCount += 1
		local u = string.format("%sshop%d_", prefix, unitIdx)
		local supL = u .. "supL"
		local supR = u .. "supR"
		local frontGlass = u .. "glass"
		local awning = u .. "awning"
		local roof = u .. "roof"

		local h = if themeId == "main_street" then 16 else 12
		table.insert(
			parts,
			makePart(
				supL,
				"support",
				matId,
				{ cx - 6, h * 0.5, cz },
				{ 2.6, h, 3.0 },
				true,
				true,
				false,
				{},
				1,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				supR,
				"support",
				matId,
				{ cx + 6, h * 0.5, cz },
				{ 2.6, h, 3.0 },
				true,
				true,
				false,
				{},
				1,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				frontGlass,
				"wall",
				"glass",
				{ cx, h * 0.5, cz + 2.8 },
				{ 9.6, h - 2.0, 2.0 },
				false,
				false,
				false,
				{ supL, supR },
				2,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				awning,
				"prop",
				"wood",
				{ cx, h * 0.65, cz + 4.8 },
				{ 13, 1.4, 3.4 },
				false,
				false,
				false,
				{ supL, supR },
				2,
				nil
			)
		)
		table.insert(
			parts,
			makePart(
				roof,
				"roof",
				matId,
				{ cx, h + 1.4, cz },
				{ 15, 2.6, 8.2 },
				false,
				false,
				false,
				{ supL, supR },
				2,
				nil
			)
		)
		if hasCore then
			table.insert(
				parts,
				makePart(
					u .. "core",
					"core",
					matId,
					{ cx, h + 6.0, cz },
					{ 6.0, 6.0, 6.0 },
					false,
					true,
					true,
					{ roof },
					3,
					band.coreValueMult
				)
			)
		end
	end

	-- Archetype-driven layout (maintains controlled density variance per 50-segment window)
	local baseUnits = math.max(1, math.floor(band.densityTarget + 0.5))
	if isValleyEarly then
		-- Item 86: Breather Valley segments fly calmer after a landmark.
		-- Street rows keep 3 units so their aerial catwalk still flies
		-- (row 264 low + high pairing).
		baseUnits = math.max(1, baseUnits - 1)
		if archetypeId == "street_row" then
			baseUnits = math.max(3, baseUnits)
		end
	end
	if archetypeId == "breather_gap" then
		baseUnits = math.max(1, baseUnits - 2)
	elseif archetypeId == "tower_cluster" or archetypeId == "landmark_setpiece" then
		baseUnits = math.min(5, baseUnits + 1)
	end

	-- Row 262: landmark set-pieces every ~400m (every 5th 68-stud segment,
	-- plus the landmark_setpiece archetype); breather gaps stay clear (row 263).
	local isLandmarkSeg = Landscape.isLandmarkSegment(segmentIndex, archetypeId)
	local landmarkVariant = Landscape.landmarkVariantFor(segmentIndex)

	-- FP5 Section 4 authored pacing flags (items 76/78/86/97 + signatures).
	local isValley = isValleyEarly
	local isFork = not isValley
		and not isLandmarkSeg
		and archetypeId ~= "breather_gap"
		and archetypeId ~= "street_row"
		and Landscape.isForkSegment(segmentIndex)
	local isGauntlet = band.id == "band_4_abyss"
		and segmentIndex % balance.CANYON_FP5.GAUNTLET_EVERY_N_SEGMENTS == balance.CANYON_FP5.GAUNTLET_RESIDUE
		and not isValley
		and not isLandmarkSeg
		and not isFork
		and archetypeId ~= "breather_gap"
		and archetypeId ~= "street_row"
	local isInterchange = segmentIndex % balance.CANYON_FP5.INTERCHANGE_EVERY_N_SEGMENTS
			== balance.CANYON_FP5.INTERCHANGE_RESIDUE
		and not isValley
		and not isLandmarkSeg
		and not isFork
		and not isGauntlet
		and archetypeId ~= "breather_gap"
		and archetypeId ~= "street_row"
	local desiredSignature: string? = nil
	if
		not isValley
		and not isLandmarkSeg
		and not isFork
		and not isGauntlet
		and not isInterchange
		and archetypeId ~= "breather_gap"
	then
		desiredSignature = Landscape.signatureForSegment(segmentIndex, themeId)
	end

	local firstUnitX: number? = nil
	local firstUnitZ: number? = nil
	local lastUnitX: number? = nil
	local lastUnitZ: number? = nil
	local unitIterations = if isFork or isGauntlet or isInterchange then 0 else baseUnits
	for i = 1, unitIterations do
		local fracZ = (i - 0.5) / baseUnits
		local cz = zStart - (8 + fracZ * (segLen - 16))
		local cx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * halfW
		if archetypeId == "street_row" then
			cx = if i % 2 == 0 then 18 else -18
		elseif archetypeId == "pickup_slalom" then
			cx = if i % 2 == 0 then 22 else -22
		elseif archetypeId == "breather_gap" or isValley then
			cx = if segmentIndex % 2 == 0 then 26 else -26
		elseif isLandmarkSeg and i == 1 then
			cx = 0
		end
		local matId = pickMaterial(rng, effWeights)
		-- Item 96: a landmark segment carries exactly one landmark core.
		local hasCore = (isLandmarkSeg and i == 1)
			or (
				not isLandmarkSeg
				and (
					(archetypeId == "tower_cluster" and i == baseUnits)
					or (i == baseUnits and CanyonGenerator.nextFloat(rng) < 0.35)
				)
			)

		-- Overhead bridges: skyway/bridge_span openers, plus the last
		-- street-row unit as an aerial catwalk over the low shops (row 264).
		if
			(
				(archetypeId == "skyway_arch" or archetypeId == "bridge_span")
				and i == 1
				and not isValley
			) or (archetypeId == "street_row" and i == baseUnits and baseUnits >= 3)
		then
			addOverheadBridge(i, cz, matId, hasCore)
		elseif isLandmarkSeg and i == 1 then
			-- Row 262: the rotating landmark variants (water tower, tower,
			-- suspension bridge, clocktower, refinery tank farm).
			if landmarkVariant == "suspension_bridge" then
				-- Item 83: Suspension Bridge Crossing -- Fuel/Shield
				-- beacons line the deck alongside the landmark core.
				local deckY = addOverheadBridge(i, cz, matId, true)
				signaturePlaced = "suspension_bridge"
				table.insert(pickups, {
					id = prefix .. "suspension_fuel",
					kind = "fuel",
					lineType = "detour",
					position = { -16, deckY + 5, cz + 9 },
					value = balance.PICKUPS.FUEL_CELL_BASE_RESTORE * band.scarcityMult,
				})
				table.insert(pickups, {
					id = prefix .. "suspension_shield",
					kind = "shield",
					lineType = "detour",
					position = { 16, deckY + 5, cz - 9 },
					value = balance.PICKUPS.SHIELD_CELL_BASE_RESTORE * band.scarcityMult,
				})
			elseif landmarkVariant == "clocktower" then
				addMultiStoryTower(i, 0, cz, matId, 5, true)
			elseif landmarkVariant == "water_tower" or landmarkVariant == "refinery_tank_farm" then
				addWaterTowerOrBillboard(i, 0, cz, matId, true)
			else
				addMultiStoryTower(i, 0, cz, matId, 4, true)
			end
		elseif archetypeId == "scaffold_field" or themeId == "construction" then
			addWaterTowerOrBillboard(i, cx, cz, matId, hasCore)
		elseif themeId == "downtown" or archetypeId == "tower_cluster" then
			local stories = CanyonGenerator.nextInt(rng, 2, 5)
			addMultiStoryTower(i, cx, cz, matId, stories, hasCore)
		elseif themeId == "suburbia" or themeId == "main_street" then
			if i % 2 == 0 then
				addMultiStoryTower(i, cx, cz, matId, CanyonGenerator.nextInt(rng, 2, 3), hasCore)
			else
				addSuburbiaOrStorefront(i, cx, cz, matId, hasCore)
			end
		else
			addMultiStoryTower(i, cx, cz, matId, CanyonGenerator.nextInt(rng, 2, 4), hasCore)
		end
		if firstUnitX == nil then
			firstUnitX = cx
			firstUnitZ = cz
		end
		lastUnitX = cx
		lastUnitZ = cz
	end

	-- FP5 item 76: Split-Lane Fork -- the left lane is low-risk glass
	-- with a guaranteed Shield Cell; the right lane is a heavy stone
	-- corridor guarding a high-value Core and a Fuel Tanker. A low glass
	-- median divides the lanes; the centre gap stays flyable.
	if isFork then
		structureCount += 2
		local forkLeftId = prefix .. "fork_left"
		for laneIdx, laneZ in { zStart - 18, zStart - 44 } do
			local postL = prefix .. "fork_glass" .. tostring(laneIdx) .. "_postL"
			local postR = prefix .. "fork_glass" .. tostring(laneIdx) .. "_postR"
			for _, postSpec in { { id = postL, x = -24 }, { id = postR, x = -16 } } do
				table.insert(
					parts,
					makePart(
						postSpec.id,
						"support",
						"glass",
						{ postSpec.x, 10, laneZ },
						{ 2.2, 20, 2.2 },
						true,
						false,
						false,
						{},
						1,
						nil
					)
				)
			end
			table.insert(
				parts,
				makePart(
					prefix .. "fork_glass" .. tostring(laneIdx),
					"wall",
					"glass",
					{ -20, 24, laneZ },
					{ 11, 10, 2 },
					false,
					false,
					false,
					{ postL, postR },
					1,
					nil,
					"fork_glass",
					nil,
					nil,
					forkLeftId
				)
			)
		end
		table.insert(
			parts,
			makePart(
				prefix .. "fork_median",
				"wall",
				"glass",
				{ 0, 5, zStart - 34 },
				{ 4, 10, 20 },
				false,
				false,
				false,
				{},
				1,
				nil,
				"fork_median"
			)
		)
		addMultiStoryTower(91, 20, zStart - 36, "stone", 3, true)
		if not boxPenetrates(28, safeMinY + 3, zStart - 52, 3.0, 2.3, 5.0) then
			table.insert(
				parts,
				makePart(
					prefix .. "fork_tanker",
					"tanker",
					"wood",
					{ 28, safeMinY + 3, zStart - 52 },
					{ 6, 4.5, 10 },
					false,
					true,
					false,
					{},
					2,
					nil,
					"fork_tanker"
				)
			)
		end
		table.insert(pickups, {
			id = prefix .. "fork_shield",
			kind = "shield",
			lineType = "detour",
			position = { -20, 24, zStart - 31 },
			value = balance.PICKUPS.SHIELD_CELL_BASE_RESTORE * band.scarcityMult,
		})
	end

	-- FP5 item 97: Deep-Band Steel Gauntlet (band 4) -- riveted steel
	-- frames leave a 20-stud centre gap: Ram builds brute-force the
	-- frames, Speed/Guidance builds thread the needle.
	if isGauntlet then
		structureCount += 2
		for portalIdx, portalZ in { zStart - 20, zStart - 48 } do
			local structId = prefix .. "gauntlet" .. tostring(portalIdx)
			local panelL = prefix .. "gauntlet_panelL" .. tostring(portalIdx)
			local panelR = prefix .. "gauntlet_panelR" .. tostring(portalIdx)
			for _, panelSpec in { { id = panelL, x = -22 }, { id = panelR, x = 22 } } do
				table.insert(
					parts,
					makePart(
						panelSpec.id,
						"wall",
						"steel",
						{ panelSpec.x, 22, portalZ },
						{ 24, 44, 3 },
						false,
						false,
						false,
						{},
						1,
						nil,
						"steel_gauntlet",
						nil,
						nil,
						structId
					)
				)
			end
			table.insert(
				parts,
				makePart(
					prefix .. "gauntlet_beam" .. tostring(portalIdx),
					"roof",
					"steel",
					{ 0, 47, portalZ },
					{ 68, 4, 3 },
					false,
					false,
					false,
					{ panelL, panelR },
					2,
					nil,
					"steel_gauntlet",
					nil,
					nil,
					structId
				)
			)
		end
	end

	-- FP5 signature placement guard: a footprint box must be free of
	-- every already-placed part before an authored set-piece lands.
	local function footprintFree(
		cx: number,
		cy: number,
		cz: number,
		hx: number,
		hy: number,
		hz: number
	): boolean
		return not boxPenetrates(cx, cy, cz, hx, hy, hz)
	end

	-- Item 79: Suburbia Cul-de-Sac -- pitched-roof houses clustered
	-- around a central water tower core behind a clean glass fence.
	if desiredSignature == "cul_de_sac" then
		local cz0 = zStart - 36
		if footprintFree(0, 20, cz0, 9, 20, 6) then
			addWaterTowerOrBillboard(91, 0, cz0, "wood", true)
			signaturePlaced = "cul_de_sac"
			for houseIdx, houseSpec in { { -26, cz0 - 8 }, { 26, cz0 + 4 } } do
				if footprintFree(houseSpec[1], 9, houseSpec[2], 8, 9, 5) then
					addSuburbiaOrStorefront(
						91 + houseIdx,
						houseSpec[1],
						houseSpec[2],
						"wood",
						false
					)
				end
			end
			for fenceIdx, fenceX in { -14, 14 } do
				local fenceZ = cz0 + 18
				if footprintFree(fenceX, 8, fenceZ, 6, 8, 2) then
					structureCount += 1
					local fenceStruct = prefix .. "culdesac_fence" .. tostring(fenceIdx)
					local postA = fenceStruct .. "_postA"
					local postB = fenceStruct .. "_postB"
					for _, postSpec in
						{ { id = postA, x = fenceX - 4.5 }, { id = postB, x = fenceX + 4.5 } }
					do
						table.insert(
							parts,
							makePart(
								postSpec.id,
								"support",
								"glass",
								{ postSpec.x, 9, fenceZ },
								{ 2.2, 18, 2.2 },
								true,
								false,
								false,
								{},
								1,
								nil
							)
						)
					end
					table.insert(
						parts,
						makePart(
							fenceStruct,
							"wall",
							"glass",
							{ fenceX, 9, fenceZ },
							{ 11, 10, 1.6 },
							false,
							false,
							false,
							{ postA, postB },
							1,
							nil,
							"culdesac_fence",
							nil,
							nil,
							fenceStruct
						)
					)
				end
			end
		end
	end

	-- Item 80: Main Street Clocktower Square -- a tall brick clocktower
	-- flanked by awning storefronts, hidden fuel cell in the archway.
	if desiredSignature == "clocktower_square" then
		local cz0 = zStart - 34
		if footprintFree(0, 28, cz0, 8, 28, 5) then
			addMultiStoryTower(91, 0, cz0, "stone", 5, true)
			signaturePlaced = "clocktower_square"
			for shopIdx, shopX in { -24, 24 } do
				if footprintFree(shopX, 9, cz0 + 2, 8, 9, 5) then
					addSuburbiaOrStorefront(91 + shopIdx, shopX, cz0 + 2, "wood", false)
				end
			end
			-- Deferred: the archway fuel cell is inserted after every
			-- structural part exists (below), so the Sightline Rule can
			-- guarantee its read window like any other Fuel Cell.
			clocktowerFuelZ = cz0 + 11
		end
	end

	-- Item 81: Construction Refinery -- twin crane booms (the second
	-- crane works the last unit while item 64 works the first) over a
	-- 3-tank propane chain-reaction depot that can wipe the block.
	if desiredSignature == "refinery" then
		local placedRefinery = false
		local tankStruct = prefix .. "refinery_tanks"
		local tanksFree = true
		for tankIdx = 1, 3 do
			if boxPenetrates(24, safeMinY + 3, zStart - 18 - (tankIdx - 1) * 13, 3.2, 3.2, 3.2) then
				tanksFree = false
			end
		end
		if tanksFree then
			structureCount += 1
			for tankIdx = 1, 3 do
				table.insert(
					parts,
					makePart(
						prefix .. "refinery_tank" .. tostring(tankIdx),
						"explosive",
						"wood",
						{ 24, safeMinY + 3, zStart - 18 - (tankIdx - 1) * 13 },
						{ 6, 6, 6 },
						false,
						true,
						false,
						{},
						1,
						nil,
						"refinery_tank",
						nil,
						nil,
						tankStruct
					)
				)
			end
			placedRefinery = true
		end
		if lastUnitX ~= nil and lastUnitZ ~= nil then
			local crane2Dir = if (lastUnitX :: number) > 0 then -1 else 1
			local craneX = (lastUnitX :: number) + crane2Dir * 11
			local craneZ = lastUnitZ :: number
			local crane2Struct = prefix .. "crane2"
			local mastId = prefix .. "crane2_mast"
			local jibId = prefix .. "crane2_jib"
			local cableId = prefix .. "crane2_cable"
			local loadId = prefix .. "crane2_load"
			local mastFree = not boxPenetrates(craneX, 26, craneZ, 1.6, 26, 1.6)
			local jibFree = not boxPenetrates(craneX - crane2Dir * 5.5, 49, craneZ, 6, 1.2, 1.2)
			local cableFree = not boxPenetrates(lastUnitX :: number, 44, craneZ, 1, 5.5, 1)
			local loadFree = not boxPenetrates(lastUnitX :: number, 37, craneZ, 6, 2, 5)
			if mastFree and jibFree and cableFree and loadFree then
				table.insert(
					parts,
					makePart(
						mastId,
						"support",
						"steel",
						{ craneX, 26, craneZ },
						{ 2.6, 52, 2.6 },
						true,
						true,
						false,
						{},
						1,
						nil,
						nil,
						nil,
						nil,
						crane2Struct
					)
				)
				table.insert(
					parts,
					makePart(
						jibId,
						"support",
						"steel",
						{ craneX - crane2Dir * 5.5, 49, craneZ },
						{ 12, 1.8, 1.8 },
						true,
						false,
						false,
						{ mastId },
						2,
						nil,
						nil,
						nil,
						nil,
						crane2Struct
					)
				)
				table.insert(
					parts,
					makePart(
						cableId,
						"wall",
						"steel",
						{ lastUnitX :: number, 44, craneZ },
						{ 1.4, 10, 1.4 },
						false,
						true,
						false,
						{ jibId },
						3,
						nil,
						"crane_cable",
						nil,
						nil,
						crane2Struct
					)
				)
				table.insert(
					parts,
					makePart(
						loadId,
						"wall",
						"stone",
						{ lastUnitX :: number, 37, craneZ },
						{ 11, 3, 9 },
						false,
						false,
						false,
						{ cableId },
						3,
						nil,
						"crane_load",
						nil,
						nil,
						crane2Struct
					)
				)
				placedRefinery = true
			end
		end
		if placedRefinery then
			signaturePlaced = "refinery"
		end
	end

	-- Item 82: Downtown Twin Skybridge -- two glass skyscrapers linked
	-- by three stacked glass skybridges (low, mid, high) for one
	-- cinematic smash straight through the avenue.
	if desiredSignature == "twin_skybridge" then
		local cz0 = zStart - 34
		if
			footprintFree(-26, 20, cz0, 8, 20, 5)
			and footprintFree(26, 20, cz0, 8, 20, 5)
			and footprintFree(0, 22, cz0, 18.5, 3.5, 1.2)
			and footprintFree(0, 32, cz0, 18.5, 3.5, 1.2)
			and footprintFree(0, 42, cz0, 18.5, 3.5, 1.2)
		then
			addMultiStoryTower(91, -26, cz0, "glass", 4, false)
			addMultiStoryTower(92, 26, cz0, "glass", 4, false)
			structureCount += 1
			local twinStruct = prefix .. "twin_skybridge"
			local slabL = prefix .. "twr91_s4_slab"
			local slabR = prefix .. "twr92_s4_slab"
			for panelIdx, panelY in { 22, 32, 42 } do
				table.insert(
					parts,
					makePart(
						prefix .. "twin_skybridge_panel" .. tostring(panelIdx),
						"wall",
						"glass",
						{ 0, panelY, cz0 },
						{ 36, 6, 1.6 },
						false,
						false,
						false,
						{ slabL, slabR },
						3,
						nil,
						"twin_skybridge",
						nil,
						nil,
						twinStruct
					)
				)
			end
			signaturePlaced = "twin_skybridge"
		end
	end

	-- Item 78: Over/Under Highway Interchange -- over the deck is a
	-- clean high-speed Sky Ring line; under it, a tight pillar tunnel
	-- whose load-bearing pillars drop the deck when they collapse.
	if isInterchange then
		local deckZ = zStart - 36
		local freeAll = footprintFree(-30, 15, deckZ, 2.5, 15, 2.5)
			and footprintFree(30, 15, deckZ, 2.5, 15, 2.5)
			and footprintFree(-15, 15, deckZ, 2.2, 15, 2.2)
			and footprintFree(15, 15, deckZ, 2.2, 15, 2.2)
			and footprintFree(0, 31.5, deckZ, 34, 2, 5)
		if freeAll then
			structureCount += 1
			local structId = prefix .. "interchange"
			local pierL = prefix .. "interchange_pierL"
			local pierR = prefix .. "interchange_pierR"
			local pillarL = prefix .. "interchange_pillarL"
			local pillarR = prefix .. "interchange_pillarR"
			for _, postSpec in
				{
					{ id = pierL, x = -30, mat = "steel", w = 4 },
					{ id = pierR, x = 30, mat = "steel", w = 4 },
				}
			do
				table.insert(
					parts,
					makePart(
						postSpec.id,
						"support",
						postSpec.mat,
						{ postSpec.x, 15, deckZ },
						{ postSpec.w, 30, 5 },
						true,
						false,
						false,
						{},
						1,
						nil,
						"highway_interchange",
						nil,
						nil,
						structId
					)
				)
			end
			for _, postSpec in { { id = pillarL, x = -15 }, { id = pillarR, x = 15 } } do
				table.insert(
					parts,
					makePart(
						postSpec.id,
						"support",
						"stone",
						{ postSpec.x, 15, deckZ },
						{ 3.5, 30, 4 },
						true,
						true,
						false,
						{},
						1,
						nil,
						"highway_interchange",
						nil,
						nil,
						structId
					)
				)
			end
			table.insert(
				parts,
				makePart(
					prefix .. "interchange_deck",
					"roof",
					"steel",
					{ 0, 31.5, deckZ },
					{ 68, 3, 9 },
					false,
					false,
					false,
					{ pierL, pierR, pillarL, pillarR },
					2,
					nil,
					"highway_interchange",
					nil,
					nil,
					structId
				)
			)
			interchangePlaced = true
			interchangeDeckZ = deckZ
		end
	end

	-- FP5 item 58: Chain-Reaction Propane Lines on construction scaffolds --
	-- 2-3 barrels spaced ~25 studs along the segment edge; hitting the
	-- first cascades barrel-to-barrel down the line (DamageModel chain).
	if themeId == "construction" or archetypeId == "scaffold_field" then
		local lineX = if segmentIndex % 3 == 0 then 28 else -28
		local lineStructureId = prefix .. "propane_line"
		for barrelIdx = 1, balance.DESTRUCT.PROPANE_LINE_COUNT do
			local bz = zStart - 14 - (barrelIdx - 1) * balance.DESTRUCT.PROPANE_LINE_SPACING_STUDS
			if not boxPenetrates(lineX, safeMinY + 2, bz, 2.6, 2.6, 2.6) then
				table.insert(
					parts,
					makePart(
						prefix .. "propane_line_" .. tostring(barrelIdx),
						"explosive",
						"wood",
						{ lineX, safeMinY + 2, bz },
						{ 4, 4, 4 },
						false,
						true,
						false,
						{},
						1,
						nil,
						"propane_line",
						nil,
						nil,
						lineStructureId
					)
				)
			end
		end
	end

	-- FP5 item 64: Suspended Crane Load on construction segments -- a
	-- single snapped cable drops the concrete slab through the building
	-- below at zero extra hull (DamageModel crane drop).
	local isBreatherArch: boolean = archetypeId == "breather_gap"
	if
		(themeId == "construction" or archetypeId == "scaffold_field")
		and not isBreatherArch
		and not isValley
		and firstUnitX ~= nil
	then
		local craneDir = if (firstUnitX :: number) > 0 then -1 else 1
		local craneX = (firstUnitX :: number) + craneDir * 11
		local craneZ = firstUnitZ :: number
		local craneStructureId = prefix .. "crane1"
		local mastId = prefix .. "crane1_mast"
		local jibId = prefix .. "crane1_jib"
		local cableId = prefix .. "crane1_cable"
		local loadId = prefix .. "crane1_load"
		local mastFree = not boxPenetrates(craneX, 26, craneZ, 1.6, 26, 1.6)
		local jibFree = not boxPenetrates(craneX - craneDir * 5.5, 49, craneZ, 6, 1.2, 1.2)
		local cableFree = not boxPenetrates(firstUnitX :: number, 44, craneZ, 1, 5.5, 1)
		local loadFree = not boxPenetrates(firstUnitX :: number, 37, craneZ, 6, 2, 5)
		if mastFree and jibFree and cableFree and loadFree then
			table.insert(
				parts,
				makePart(
					mastId,
					"support",
					"steel",
					{ craneX, 26, craneZ },
					{ 2.6, 52, 2.6 },
					true,
					true,
					false,
					{},
					1,
					nil,
					nil,
					nil,
					nil,
					craneStructureId
				)
			)
			table.insert(
				parts,
				makePart(
					jibId,
					"support",
					"steel",
					{ craneX - craneDir * 5.5, 49, craneZ },
					{ 12, 1.8, 1.8 },
					true,
					false,
					false,
					{ mastId },
					2,
					nil,
					nil,
					nil,
					nil,
					craneStructureId
				)
			)
			table.insert(
				parts,
				makePart(
					cableId,
					"wall",
					"steel",
					{ firstUnitX :: number, 44, craneZ },
					{ 1.4, 10, 1.4 },
					false,
					true,
					false,
					{ jibId },
					3,
					nil,
					"crane_cable",
					nil,
					nil,
					craneStructureId
				)
			)
			table.insert(
				parts,
				makePart(
					loadId,
					"wall",
					"stone",
					{ firstUnitX :: number, 37, craneZ },
					{ 11, 3, 9 },
					false,
					false,
					false,
					{ cableId },
					3,
					nil,
					"crane_load",
					nil,
					nil,
					craneStructureId
				)
			)
		end
	end

	-- FP5 item 65: Shatter-Through Skybridges in Downtown -- a glass-walled
	-- span high across the avenue; its three panels burst in one effortless
	-- high-altitude 3-hit chain line.
	if
		themeId == "downtown"
		and segmentIndex % 6 == 0
		and archetypeId ~= "breather_gap"
		and not isValley
	then
		local bridgeZ = zStart - 34
		local bridgeStructureId = prefix .. "skybridge"
		local postLId = prefix .. "skybridge_postL"
		local postRId = prefix .. "skybridge_postR"
		local postLFree = not boxPenetrates(-31, 24, bridgeZ, 1.8, 24, 1.8)
		local postRFree = not boxPenetrates(31, 24, bridgeZ, 1.8, 24, 1.8)
		if postLFree then
			table.insert(
				parts,
				makePart(
					postLId,
					"support",
					"steel",
					{ -31, 24, bridgeZ },
					{ 3, 48, 3 },
					true,
					false,
					false,
					{},
					1,
					nil,
					nil,
					nil,
					nil,
					bridgeStructureId
				)
			)
		end
		if postRFree then
			table.insert(
				parts,
				makePart(
					postRId,
					"support",
					"steel",
					{ 31, 24, bridgeZ },
					{ 3, 48, 3 },
					true,
					false,
					false,
					{},
					1,
					nil,
					nil,
					nil,
					nil,
					bridgeStructureId
				)
			)
		end
		for panelIdx, panelX in { -20, 0, 20 } do
			if postLFree and postRFree and not boxPenetrates(panelX, 60, bridgeZ, 9.5, 3.5, 1) then
				table.insert(
					parts,
					makePart(
						prefix .. "skybridge_panel" .. tostring(panelIdx),
						"wall",
						"glass",
						{ panelX, 60, bridgeZ },
						{ 19, 7, 1.6 },
						false,
						false,
						false,
						{ postLId, postRId },
						2,
						nil,
						"skybridge",
						nil,
						nil,
						bridgeStructureId
					)
				)
			end
		end
	end

	-- Environmental toy: chain-reaction propane explosive prop (BRIEF §6.4b)
	if
		archetypeId == "explosive_depot"
		or CanyonGenerator.nextFloat(rng) < band.explosiveChance
	then
		local ex = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.75)
		local ez = zStart - segLen * 0.45
		if archetypeId == "breather_gap" then
			ex = if ex >= 0 then 24 else -24 -- row 263: props hug the edges
		end
		for _try = 1, 7 do
			if not boxPenetrates(ex, safeMinY + 2, ez, 2.6, 2.6, 2.6) then
				break
			end
			if _try < 7 then
				ex = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.8)
				if archetypeId == "breather_gap" then
					ex = if ex >= 0 then 24 else -24
				end
				ez = zStart - (12 + CanyonGenerator.nextFloat(rng) * (segLen - 24))
			end
		end
		local propaneFree = not boxPenetrates(ex, safeMinY + 2, ez, 2.6, 2.6, 2.6)
		if not propaneFree then
			for _, candX in { -28, 28 } do
				for _, candZ in { zStart - 14, zStart - 34, zStart - 54 } do
					if not boxPenetrates(candX, safeMinY + 2, candZ, 2.6, 2.6, 2.6) then
						ex, ez, propaneFree = candX, candZ, true
						break
					end
				end
				if propaneFree then
					break
				end
			end
		end
		if propaneFree then
			table.insert(
				parts,
				makePart(
					prefix .. "propane_1",
					"explosive",
					"wood",
					{ ex, safeMinY + 2, ez },
					{ 4, 4, 4 },
					false,
					true,
					false,
					{},
					1,
					nil
				)
			)
		end
	end

	-- Destructible resource props: fuel tanker & shield depot (BRIEF §6.4c)
	-- Charged against the same net-negative economy as pickup slots.
	local tankerRoll = CanyonGenerator.nextFloat(rng)
	if tankerRoll < tankerChanceEff then
		-- Item 90: tankers sit on readable risk-priced sidelines, never
		-- dead-centre -- banking off the main line is the deliberate price.
		local tankerSide = if CanyonGenerator.nextFloat(rng) < 0.5 then -1 else 1
		local tx = tankerSide
			* (balance.CANYON_FP5.TANKER_SIDELINE_MIN_X + CanyonGenerator.nextFloat(rng) * 8)
		local tz = zStart - segLen * 0.62
		if archetypeId == "breather_gap" or isValley then
			tx = if tx >= 0 then 24 else -24
		end
		for _try = 1, 7 do
			if not boxPenetrates(tx, safeMinY + 3, tz, 3.8, 3.0, 5.8) then
				break
			end
			if _try < 7 then
				tx = tankerSide
					* (
						balance.CANYON_FP5.TANKER_SIDELINE_MIN_X
						+ CanyonGenerator.nextFloat(rng) * 8
					)
				if archetypeId == "breather_gap" or isValley then
					tx = if tx >= 0 then 24 else -24
				end
				tz = zStart - (12 + CanyonGenerator.nextFloat(rng) * (segLen - 24))
			end
		end
		local tankerFree = not boxPenetrates(tx, safeMinY + 3, tz, 3.8, 3.0, 5.8)
		if not tankerFree then
			for _, candX in { -28, 28 } do
				for _, candZ in { zStart - 14, zStart - 34, zStart - 54 } do
					if not boxPenetrates(candX, safeMinY + 3, candZ, 3.8, 3.0, 5.8) then
						tx, tz, tankerFree = candX, candZ, true
						break
					end
				end
				if tankerFree then
					break
				end
			end
		end
		if tankerFree then
			table.insert(
				parts,
				makePart(
					prefix .. "fuel_tanker",
					"tanker",
					"wood",
					{ tx, safeMinY + 3, tz },
					{ 6, 4.5, 10 },
					false,
					true,
					false,
					{},
					2,
					nil
				)
			)
		end
	end

	local depotRoll = CanyonGenerator.nextFloat(rng)
	if depotRoll < band.depotChance then
		local dx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.8)
		local dz = zStart - segLen * 0.74
		if archetypeId == "breather_gap" then
			dx = if dx >= 0 then 24 else -24
		end
		for _try = 1, 7 do
			if not boxPenetrates(dx, safeMinY + 3, dz, 3.8, 3.0, 3.8) then
				break
			end
			if _try < 7 then
				dx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.85)
				if archetypeId == "breather_gap" then
					dx = if dx >= 0 then 24 else -24
				end
				dz = zStart - (12 + CanyonGenerator.nextFloat(rng) * (segLen - 24))
			end
		end
		local depotFree = not boxPenetrates(dx, safeMinY + 3, dz, 3.8, 3.0, 3.8)
		if not depotFree then
			for _, candX in { -28, 28 } do
				for _, candZ in { zStart - 14, zStart - 34, zStart - 54 } do
					if not boxPenetrates(candX, safeMinY + 3, candZ, 3.8, 3.0, 3.8) then
						dx, dz, depotFree = candX, candZ, true
						break
					end
				end
				if depotFree then
					break
				end
			end
		end
		if depotFree then
			table.insert(
				parts,
				makePart(
					prefix .. "shield_depot",
					"depot",
					"wood",
					{ dx, safeMinY + 3, dz },
					{ 6, 4.5, 6 },
					false,
					true,
					false,
					{},
					2,
					nil
				)
			)
		end
	end

	-- FP5 item 84: Sightline Rule precompute. A tall opaque unit (at
	-- least SIGHTLINE_TALL_MIN_HEIGHT tall with any non-glass part)
	-- blocks a Fuel Cell or Updraft when one of its parts covers the
	-- target lane inside the 60-stud approach window -- the pilot
	-- would have under a second to read the pickup and react.
	local tallOpaque: { [string]: boolean } = {}
	do
		local bottoms: { [string]: number } = {}
		local tops: { [string]: number } = {}
		local opaqueUnits: { [string]: boolean } = {}
		for _, q in parts do
			local key = unitKeyOfLocal(q.id)
			local qBottom = q.position[2] - q.size[2] * 0.5
			local qTop = q.position[2] + q.size[2] * 0.5
			if bottoms[key] == nil or qBottom < (bottoms[key] :: number) then
				bottoms[key] = qBottom
			end
			if tops[key] == nil or qTop > (tops[key] :: number) then
				tops[key] = qTop
			end
			if q.materialId ~= "glass" then
				opaqueUnits[key] = true
			end
		end
		for key, top in tops do
			local bottom = bottoms[key]
			if bottom ~= nil and opaqueUnits[key] == true then
				tallOpaque[key] = (top - bottom) >= balance.CANYON_FP5.SIGHTLINE_TALL_MIN_HEIGHT
			end
		end
	end

	local function sightlineBlockedAt(tx: number, ty: number, tz: number): boolean
		local tol = balance.CANYON_FP5.SIGHTLINE_CENTRE_TOLERANCE
		local ahead = balance.CANYON_FP5.SIGHTLINE_AHEAD_STUDS
		for _, q in parts do
			if tallOpaque[unitKeyOfLocal(q.id)] == true then
				local zNear = q.position[3] + q.size[3] * 0.5
				local zFar = q.position[3] - q.size[3] * 0.5
				if
					zNear > tz + 8
					and zFar < tz + ahead
					and math.abs(q.position[1] - tx) <= q.size[1] * 0.5 + tol
					and math.abs(q.position[2] - ty) <= q.size[2] * 0.5 + 6
				then
					return true
				end
			end
		end
		return false
	end

	-- Search the same pickup lane first (item 92 order), then deeper
	-- into the segment, then any lane, then altitude -- first clear wins.
	local function findSightlineClearX(
		px0: number,
		py: number,
		pz: number,
		lane: string
	): (number, number, number)
		if not sightlineBlockedAt(px0, py, pz) then
			return px0, py, pz
		end
		local laneLo = if lane == "left" then -30 elseif lane == "right" then 14 else -8
		local laneHi = if lane == "left" then -14 elseif lane == "right" then 30 else 8
		for candX = laneLo, laneHi, 6 do
			if not sightlineBlockedAt(candX, py, pz) then
				return candX, py, pz
			end
		end
		for _, pzOff in { 10, 20, -10, -20 } do
			local candPz = pz + pzOff
			if candPz <= zStart - 8 and candPz >= zStart - segLen + 8 then
				for candX = laneLo, laneHi, 6 do
					if not sightlineBlockedAt(candX, py, candPz) then
						return candX, py, candPz
					end
				end
			end
		end
		for candX = -30, 30, 6 do
			if not sightlineBlockedAt(candX, py, pz) then
				return candX, py, pz
			end
		end
		if not sightlineBlockedAt(px0, safeMaxY, pz) then
			return px0, safeMaxY, pz
		end
		return px0, py, pz
	end

	-- Pickup slot on a plausible reachable flight line (BRIEF §6.4c)
	if CanyonGenerator.nextFloat(rng) < band.slotChance then
		local slotKind: PickupKind = rollPickupSlot(rng, band.slotWeights)
		local lineChoice = CanyonGenerator.nextInt(rng, 1, 3)
		local lineType: "natural" | "detour" | "risk" = if lineChoice == 1
			then "natural"
			elseif lineChoice == 2 then "detour"
			else "risk"
		local px = if lineType == "natural"
			then (CanyonGenerator.nextFloat(rng) * 2 - 1) * 14
			elseif lineType == "detour" then (if CanyonGenerator.nextFloat(rng) < 0.5
				then -26
				else 26)
			else (CanyonGenerator.nextFloat(rng) * 2 - 1) * 18
		local py = if lineType == "risk"
			then safeMinY + 3.5
			else safeMinY + 10 + CanyonGenerator.nextFloat(rng) * (safeMaxY - safeMinY - 14)
		local pz = zStart - (14 + CanyonGenerator.nextFloat(rng) * (segLen - 28))

		local val = 0
		if slotKind == "fuel" then
			val = balance.PICKUPS.FUEL_CELL_BASE_RESTORE * band.scarcityMult
		elseif slotKind == "shield" then
			val = balance.PICKUPS.SHIELD_CELL_BASE_RESTORE * band.scarcityMult
		elseif slotKind == "score" then
			val = math.floor(balance.PICKUPS.SCORE_CELL_BASE_RUBBLE * band.coreValueMult + 0.5)
		end

		-- FP5 item 92: the pickup lane never repeats -- a seeded lane
		-- walk (pickupLaneForSegment) keeps left/center/right from
		-- repeating within two segments, so pilots weave the corridor
		-- instead of camping one edge for four Fuel Cells in a row.
		local lane = CanyonGenerator.pickupLaneForSegment(seed, segmentIndex)
		px = if lane == "left"
			then -24
			elseif lane == "right" then 24
			else (CanyonGenerator.nextFloat(rng) * 2 - 1) * 8

		-- Row 263: risk pockets in a breather segment hug the side detour
		-- line so the centre clearing stays open.
		if (archetypeId == "breather_gap" or isValley) and lineType == "risk" then
			px = if px >= 0 then 24 else -24
		end

		-- Item 84: a Fuel Cell never spawns with a tall opaque tower
		-- directly in front of it inside the 60-stud read window.
		-- Breather/valley risk pockets keep their lane at the edge so
		-- the clearing (and its barrier) stays off-centre (row 263).
		if slotKind == "fuel" then
			local breatherRisk = (archetypeId == "breather_gap" or isValley) and lineType == "risk"
			if breatherRisk then
				local edgeSide = if px < 0 then -1 else 1
				local placedClear = not sightlineBlockedAt(px, py, pz)
				if not placedClear then
					for _, pzOff in { 0, 10, -10, 20, -20 } do
						local candPz = pz + pzOff
						if candPz <= zStart - 8 and candPz >= zStart - segLen + 8 then
							for _, candX in { px, -px, edgeSide * 30, -edgeSide * 30 } do
								if not sightlineBlockedAt(candX, py, candPz) then
									px = candX
									pz = candPz
									placedClear = true
									break
								end
							end
						end
						if placedClear then
							break
						end
					end
				end
				if not placedClear then
					px, py, pz =
						findSightlineClearX(px, py, pz, if edgeSide < 0 then "left" else "right")
					if math.abs(px) < 24 then
						px = edgeSide * 24
					end
				end
			else
				px, py, pz = findSightlineClearX(px, py, pz, lane)
			end
		end

		-- Risk-priced pocket (row 265): a destructible glass barrier on
		-- grounded posts in front of risk pickups, spot-free vs buildings
		-- (row 266) so the pocket reads as one authored structure.
		if lineType == "risk" and slotKind ~= "empty" then
			local barrierY = math.max(safeMinY + 2, py)
			local barrierZ = pz + 6.5
			local chosenPx = px
			local chosenShift = 0
			local firstFreePx: number? = nil
			local firstFreeShift = 0
			for _, cand in
				{
					{ px, 0 },
					{ -px, 0 },
					{ 24, 0 },
					{ -24, 0 },
					{ 14, 0 },
					{ -14, 0 },
					{ px, -8 },
					{ -px, -8 },
					{ 24, -8 },
					{ -24, -8 },
					{ 14, -8 },
					{ -14, -8 },
					{ px, -16 },
					{ -px, -16 },
					{ 24, -16 },
					{ -24, -16 },
					{ px, -24 },
					{ -px, -24 },
					{ 24, -24 },
					{ -24, -24 },
				}
			do
				if not boxPenetrates(cand[1], barrierY, barrierZ + cand[2], 5.6, 5.1, 1.6) then
					if firstFreePx == nil then
						firstFreePx = cand[1]
						firstFreeShift = cand[2]
					end
					if slotKind ~= "fuel" or not sightlineBlockedAt(cand[1], py, pz + cand[2]) then
						chosenPx = cand[1]
						chosenShift = cand[2]
						firstFreePx = nil
						break
					end
				end
			end
			if firstFreePx ~= nil then
				chosenPx = firstFreePx :: number
				chosenShift = firstFreeShift
			end
			px = chosenPx
			pz += chosenShift
			barrierZ += chosenShift
			local postH = math.max(2, barrierY - 4.5)
			local postL = prefix .. "risk_glass_postL"
			local postR = prefix .. "risk_glass_postR"
			for _, postSpec in
				{
					{ id = postL, x = px - 4.5 },
					{ id = postR, x = px + 4.5 },
				}
			do
				table.insert(
					parts,
					makePart(
						postSpec.id,
						"support",
						"glass",
						{ postSpec.x, postH * 0.5, barrierZ },
						{ 2.2, postH, 2.2 },
						true,
						false,
						false,
						{},
						1,
						nil
					)
				)
			end
			table.insert(
				parts,
				makePart(
					prefix .. "risk_glass",
					"wall",
					"glass",
					{ px, barrierY, barrierZ },
					{ 10, 9, 2.0 },
					false,
					false,
					false,
					{ postL, postR },
					1,
					nil
				)
			)
		end

		-- Prevent pickups from spawning clipped inside solid roofs/parts (#73)
		for _, pSpec in parts do
			local hx = pSpec.size[1] * 0.5 + 3.2
			local hy = pSpec.size[2] * 0.5 + 3.2
			local hz = pSpec.size[3] * 0.5 + 3.2
			if
				math.abs(px - pSpec.position[1]) <= hx
				and math.abs(py - pSpec.position[2]) <= hy
				and math.abs(pz - pSpec.position[3]) <= hz
			then
				py = math.min(safeMaxY, pSpec.position[2] + pSpec.size[2] * 0.5 + 5.5)
			end
		end

		-- Item 84: the clip fix above may have raised py over a roof;
		-- re-check the sightline at the raised altitude and step
		-- sideways when a tall unit still covers the lane.
		if slotKind == "fuel" and sightlineBlockedAt(px, py, pz) then
			for _, candY in { safeMaxY, math.min(safeMaxY, py + 8) } do
				if not sightlineBlockedAt(px, candY, pz) then
					py = candY
					break
				end
			end
			-- Risk pockets keep their barrier alignment (row 265): the
			-- altitude raise above still applies, lateral shifts do not.
			if sightlineBlockedAt(px, py, pz) and lineType ~= "risk" then
				for _, shiftX in { 6, -6, 12, -12 } do
					if not sightlineBlockedAt(px + shiftX, py, pz) then
						px += shiftX
						break
					end
				end
			end
		end

		local slot: PickupSlotSpec = {
			id = prefix .. "slot_1",
			kind = slotKind,
			lineType = lineType,
			position = { px, py, pz },
			value = val,
		}
		table.insert(pickups, slot)
	end

	-- Item 80 (deferred): hidden fuel cell in the clocktower archway,
	-- sightline-checked against the finished segment.
	if clocktowerFuelZ ~= nil then
		local fuelX, fuelY, fuelZ =
			findSightlineClearX(0, safeMinY + 5, clocktowerFuelZ :: number, "center")
		table.insert(pickups, {
			id = prefix .. "clocktower_fuel",
			kind = "fuel",
			lineType = "natural",
			position = { fuelX, fuelY, fuelZ },
			value = balance.PICKUPS.FUEL_CELL_BASE_RESTORE * band.scarcityMult,
		})
	end

	-- Environmental toy: thermal updraft (BRIEF §6.4b)
	local function addUpdraft(ux0: number, uz0: number)
		-- Item 84: updrafts get the same clear sightline as Fuel Cells.
		local uy = safeMinY + 10
		local ux, uz = ux0, uz0
		if sightlineBlockedAt(ux, uy, uz) then
			local placed = false
			for candX = -30, 30, 6 do
				if not sightlineBlockedAt(candX, uy, uz) then
					ux = candX
					placed = true
					break
				end
			end
			if not placed then
				for _, uzOff in { 12, 24, -12, -24 } do
					if not sightlineBlockedAt(ux0, uy, uz + uzOff) then
						uz += uzOff
						break
					end
				end
			end
		end
		table.insert(updrafts, {
			id = prefix .. "updraft_" .. tostring(#updrafts + 1),
			position = { ux, uy, uz },
			radius = 9.5,
			height = 42,
			liftPerSec = balance.FLIGHT.UPDRAFT_LIFT_PER_SEC,
		})
		-- Item 89: the vent exit always pays. When no core, skybridge or
		-- high rooftop already sits on the exit trajectory, author a
		-- glass skybridge panel there (Sky Bonus Ring fallback when the
		-- authored span cannot land spot-free).
		local hasReward = false
		for _, q in parts do
			local alongZ = q.position[3] <= uz - 4 and q.position[3] >= uz - 50
			local highEnough = q.kind == "core"
				or q.variant == "skybridge"
				or q.position[2] + q.size[2] * 0.5 >= 38
			if alongZ and math.abs(q.position[1] - ux) <= 18 and highEnough then
				hasReward = true
				break
			end
		end
		if not hasReward then
			local rewardZ = uz - 28
			local rewardY = 46
			local postLId = prefix .. "updraft_reward_postL"
			local postRId = prefix .. "updraft_reward_postR"
			local function rewardSpotFree(rz: number): boolean
				return not boxPenetrates(ux - 9, 21.5, rz, 1.6, 21.5, 1.6)
					and not boxPenetrates(ux + 9, 21.5, rz, 1.6, 21.5, 1.6)
					and not boxPenetrates(ux, rewardY, rz, 10.5, 3.5, 1.2)
			end
			local postsFree = rewardSpotFree(rewardZ)
				-- Breather/valley clearings stay open: near-centre vents
				-- take the Sky Bonus Ring fallback instead of a span.
				and not ((archetypeId == "breather_gap" or isValley) and math.abs(ux) < 25)
			if
				not postsFree
				and not ((archetypeId == "breather_gap" or isValley) and math.abs(ux) < 25)
			then
				for _, rzOff in { -4, 4, -8, 8, -12, 12, -16, 16, -20, 20 } do
					if rewardSpotFree(rewardZ + rzOff) then
						rewardZ += rzOff
						postsFree = true
						break
					end
				end
			end
			if postsFree then
				structureCount += 1
				local rewardStruct = prefix .. "updraft_reward"
				for _, postSpec in { { id = postLId, x = ux - 9 }, { id = postRId, x = ux + 9 } } do
					table.insert(
						parts,
						makePart(
							postSpec.id,
							"support",
							"glass",
							{ postSpec.x, 21.5, rewardZ },
							{ 2.2, 43, 2.2 },
							true,
							false,
							false,
							{},
							1,
							nil,
							nil,
							nil,
							nil,
							rewardStruct
						)
					)
				end
				table.insert(
					parts,
					makePart(
						prefix .. "updraft_reward_panel",
						"wall",
						"glass",
						{ ux, rewardY, rewardZ },
						{ 20, 6, 1.8 },
						false,
						false,
						false,
						{ postLId, postRId },
						2,
						nil,
						"updraft_skybridge",
						nil,
						nil,
						rewardStruct
					)
				)
			else
				updraftRewardRing = {
					position = { ux, balance.PICKUPS.SKY_RING_Y, rewardZ },
					radius = balance.PICKUPS.SKY_RING_RADIUS,
					rubble = balance.PICKUPS.SKY_BONUS_RUBBLE,
				}
			end
		end
	end

	if CanyonGenerator.nextFloat(rng) < updraftChanceEff then
		local ux = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.75)
		local uz = zStart - (16 + CanyonGenerator.nextFloat(rng) * (segLen - 32))
		addUpdraft(ux, uz)
	end

	-- Item 86: Breather Valley guarantees one updraft and one clearly
	-- visible pickup choice after every landmark set-piece.
	if isValley then
		if #updrafts == 0 then
			-- Opposite edge from the valley unit row (segment parity),
			-- so the vent and its reward span keep the clearing open.
			local valleyUx = if segmentIndex % 2 == 0 then -26 else 26
			addUpdraft(valleyUx, zStart - 30)
		end
		local hasChoice = false
		for _, slot in pickups do
			if slot.kind ~= "empty" then
				hasChoice = true
			end
		end
		if not hasChoice then
			table.insert(pickups, {
				id = prefix .. "valley_choice",
				kind = "score",
				lineType = "natural",
				position = { 16, safeMinY + 14, zStart - 34 },
				value = math.floor(
					balance.PICKUPS.SCORE_CELL_BASE_RUBBLE * band.coreValueMult + 0.5
				),
			})
		end
	end

	-- Item 91: Moving Props from visual Band 3 (1,500m) -- swinging
	-- crane wrecking balls in Construction, drifting drones elsewhere.
	-- Pure specs only: FieldBuilder renders non-colliding decor and the
	-- client animates it with Landscape.movingPropOffset math (zero
	-- physics cost, fully deterministic per seed).
	local movingProps: { MovingPropSpec } = {}
	if
		distStart >= balance.CANYON_FP5.MOVING_PROP_MIN_DISTANCE
		and archetypeId ~= "breather_gap"
		and not isValley
		and segmentIndex % 3 == 0
	then
		if themeId == "construction" then
			table.insert(movingProps, {
				id = "wrecking_ball_1",
				kind = "wrecking_ball",
				pivot = { if segmentIndex % 2 == 0 then -28 else 28, 50, zStart - 30 },
				radius = 13,
				phase = segmentIndex * 0.7,
				speed = 0.8,
			})
		else
			table.insert(movingProps, {
				id = "drone_1",
				kind = "drone",
				pivot = { if segmentIndex % 2 == 0 then -18 else 18, 48, zStart - 34 },
				radius = 9,
				phase = segmentIndex * 1.1,
				speed = 0.55,
			})
		end
	end

	-- FP5 item 69: naturally weathered Construction/Downtown ruins carry
	-- a deterministic Pre-Cracked state (66% crack) cheap targets spot early.
	for _, weathered in parts do
		if
			DestructionPhysics.isPreCrackedCandidate(
				themeId,
				weathered.kind,
				weathered.materialId,
				weathered.id,
				segmentIndex
			)
		then
			weathered.isPreCracked = true
		end
	end

	-- Items 77/78/89: Sky Bonus Ring priority -- the interchange
	-- over-deck line first, then the slalom weave, then the
	-- updraft-exit fallback, then the every-8th cadence ring.
	local finalRing = PickupJuice.skyRingForSegment(segmentIndex, distStart)
	if interchangePlaced then
		finalRing = {
			position = { 0, balance.PICKUPS.SKY_RING_Y, interchangeDeckZ - 16 },
			radius = balance.PICKUPS.SKY_RING_RADIUS,
			rubble = balance.PICKUPS.SKY_BONUS_RUBBLE,
		}
	elseif updraftRewardRing ~= nil then
		finalRing = updraftRewardRing
	elseif archetypeId == "pickup_slalom" then
		finalRing = {
			position = {
				if segmentIndex % 2 == 0 then -16 else 16,
				balance.PICKUPS.SKY_RING_Y,
				zStart - 34,
			},
			radius = balance.PICKUPS.SKY_RING_RADIUS,
			rubble = balance.PICKUPS.SKY_BONUS_RUBBLE,
		}
	end

	return {
		seed = seed,
		segmentIndex = segmentIndex,
		distanceStart = distStart,
		distanceEnd = distEnd,
		themeId = themeId,
		bandId = band.id,
		archetypeId = archetypeId,
		isTeaching = false,
		parts = parts,
		pickups = pickups,
		updrafts = updrafts,
		skyBonusRing = finalRing,
		structureCount = structureCount,
		signatureId = signaturePlaced,
		elevationOffset = Landscape.roadElevationForSegment(segmentIndex),
		movingProps = movingProps,
		dailyTwistId = dailyTwistId,
		isBreatherValley = isValley,
		isForkSegment = isFork,
		isSteelGauntlet = isGauntlet,
	}
end

return CanyonGenerator
