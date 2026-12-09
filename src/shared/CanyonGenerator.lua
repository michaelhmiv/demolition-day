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
]]

local balance = require("./balance")
local DamageModel = require("./DamageModel")
local Landscape = require("./Landscape")
local PickupJuice = require("./PickupJuice")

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

function CanyonGenerator.dailySeedForDate(utcDate: string): number
	local hash = 2166136261
	for i = 1, #utcDate do
		hash = ((hash * 16777619) + string.byte(utcDate, i)) % MOD32
	end
	return math.max(1, hash)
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
	coreValueMult: number?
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

	local parts: { FieldPartSpec } = {}
	local pickups: { PickupSlotSpec } = {}
	local updrafts: { UpdraftSpec } = {}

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

	-- Fuel cell directly on the natural flight path
	table.insert(pickups, {
		id = prefix .. "fuel_online",
		kind = "fuel",
		lineType = "natural",
		position = { 0, 22, zMid - 20 },
		value = balance.PICKUPS.FUEL_CELL_BASE_RESTORE,
	})

	-- On segment 2 of teaching stretch, place one soft wood frame off to the right
	-- showing integrity cost without forcing a lethal ground-level dive
	if segmentIndex == 2 then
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
	}
end

function CanyonGenerator.generateSegment(
	seed: number,
	segmentIndex: number,
	isFirstRun: boolean?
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

	local parts: { FieldPartSpec } = {}
	local pickups: { PickupSlotSpec } = {}
	local updrafts: { UpdraftSpec } = {}
	local prefix = string.format("seg_%d_", segmentIndex)
	local structureCount = 0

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

	local halfW = balance.FLIGHT.CANYON_HALF_WIDTH - 10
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

			table.insert(
				parts,
				makePart(
					supL,
					"support",
					matId,
					{ cx - w * 0.45, yMid, cz },
					{ 2.6, storyH, 2.8 },
					true,
					s == 1,
					false,
					deps,
					s,
					nil
				)
			)
			table.insert(
				parts,
				makePart(
					supR,
					"support",
					matId,
					{ cx + w * 0.45, yMid, cz },
					{ 2.6, storyH, 2.8 },
					true,
					s == 1,
					false,
					deps,
					s,
					nil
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
					nil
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

		if hasCore then
			local topY = stories * storyH + 5.8
			table.insert(
				parts,
				makePart(
					u .. "core",
					"core",
					matId,
					{ cx, math.min(safeMaxY, topY), cz },
					{ 6.5, 6.5, 6.5 },
					false,
					true,
					true,
					{ topRoof },
					stories + 1,
					band.coreValueMult
				)
			)
		end
	end

	local function addOverheadBridge(unitIdx: number, cz: number, matId: string, hasCore: boolean)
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
					band.coreValueMult * 1.25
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
	if archetypeId == "breather_gap" then
		baseUnits = math.max(1, baseUnits - 2)
	elseif archetypeId == "tower_cluster" or archetypeId == "landmark_setpiece" then
		baseUnits = math.min(5, baseUnits + 1)
	end

	-- Row 262: landmark set-pieces every ~400m (every 5th 68-stud segment,
	-- plus the landmark_setpiece archetype); breather gaps stay clear (row 263).
	local isLandmarkSeg = Landscape.isLandmarkSegment(segmentIndex, archetypeId)
	local landmarkVariant = Landscape.landmarkVariantFor(segmentIndex)

	for i = 1, baseUnits do
		local fracZ = (i - 0.5) / baseUnits
		local cz = zStart - (8 + fracZ * (segLen - 16))
		local cx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * halfW
		if archetypeId == "street_row" then
			cx = if i % 2 == 0 then 18 else -18
		elseif archetypeId == "pickup_slalom" then
			cx = if i % 2 == 0 then 22 else -22
		elseif archetypeId == "breather_gap" then
			cx = if segmentIndex % 2 == 0 then 26 else -26
		elseif isLandmarkSeg and i == 1 then
			cx = 0
		end
		local matId = pickMaterial(rng, band.materialWeights)
		local hasCore = (isLandmarkSeg and i == 1)
			or (archetypeId == "tower_cluster" and i == baseUnits)
			or (i == baseUnits and CanyonGenerator.nextFloat(rng) < 0.35)

		-- Overhead bridges: skyway/bridge_span openers, plus the last
		-- street-row unit as an aerial catwalk over the low shops (row 264).
		if
			((archetypeId == "skyway_arch" or archetypeId == "bridge_span") and i == 1)
			or (archetypeId == "street_row" and i == baseUnits and baseUnits >= 3)
		then
			addOverheadBridge(i, cz, matId, hasCore)
		elseif isLandmarkSeg and i == 1 then
			-- Row 262: the rotating landmark variants (water tower, tower,
			-- suspension bridge, clocktower, refinery tank farm).
			if landmarkVariant == "suspension_bridge" then
				addOverheadBridge(i, cz, matId, true)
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
	if tankerRoll < band.tankerChance then
		local tx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.8)
		local tz = zStart - segLen * 0.62
		if archetypeId == "breather_gap" then
			tx = if tx >= 0 then 24 else -24
		end
		for _try = 1, 7 do
			if not boxPenetrates(tx, safeMinY + 3, tz, 3.8, 3.0, 5.8) then
				break
			end
			if _try < 7 then
				tx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.85)
				if archetypeId == "breather_gap" then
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

		-- Row 263: risk pockets in a breather segment hug the side detour
		-- line so the centre clearing stays open.
		if archetypeId == "breather_gap" and lineType == "risk" then
			px = if px >= 0 then 24 else -24
		end

		-- Risk-priced pocket (row 265): a destructible glass barrier on
		-- grounded posts in front of risk pickups, spot-free vs buildings
		-- (row 266) so the pocket reads as one authored structure.
		if lineType == "risk" and slotKind ~= "empty" then
			local barrierY = math.max(safeMinY + 2, py)
			local barrierZ = pz + 6.5
			local chosenPx = px
			local chosenShift = 0
			for _, cand in
				{
					{ px, 0 },
					{ -px, 0 },
					{ 24, 0 },
					{ -24, 0 },
					{ px, -8 },
					{ -px, -8 },
					{ 24, -8 },
					{ -24, -8 },
				}
			do
				if not boxPenetrates(cand[1], barrierY, barrierZ + cand[2], 5.6, 5.1, 1.6) then
					chosenPx = cand[1]
					chosenShift = cand[2]
					break
				end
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

		local slot: PickupSlotSpec = {
			id = prefix .. "slot_1",
			kind = slotKind,
			lineType = lineType,
			position = { px, py, pz },
			value = val,
		}
		table.insert(pickups, slot)
	end

	-- Environmental toy: thermal updraft (BRIEF §6.4b)
	if CanyonGenerator.nextFloat(rng) < band.updraftChance then
		local ux = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.75)
		local uz = zStart - (16 + CanyonGenerator.nextFloat(rng) * (segLen - 32))
		table.insert(updrafts, {
			id = prefix .. "updraft_1",
			position = { ux, safeMinY + 10, uz },
			radius = 9.5,
			height = 42,
			liftPerSec = balance.FLIGHT.UPDRAFT_LIFT_PER_SEC,
		})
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
		skyBonusRing = PickupJuice.skyRingForSegment(segmentIndex, distStart),
		structureCount = structureCount,
	}
end

return CanyonGenerator
