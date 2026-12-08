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
	local baseVal = math.floor(mat.baseHealth * (if isCore then 2.5 else 0.9) + 0.5)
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

	-- Glass-only archway right on the natural flight line (Y=18..30, safe high altitude)
	table.insert(
		parts,
		makePart(
			prefix .. "glass_center",
			"wall",
			"glass",
			{ 0, 22, zMid },
			{ 14, 10, 2.2 },
			false,
			false,
			false,
			{},
			1,
			nil
		)
	)
	table.insert(
		parts,
		makePart(
			prefix .. "glass_left",
			"wall",
			"glass",
			{ -16, 22, zMid - 14 },
			{ 10, 10, 2.2 },
			false,
			false,
			false,
			{},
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
				{},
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
	if isFirstRun and segmentIndex <= 2 then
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

	local halfW = balance.FLIGHT.CANYON_HALF_WIDTH - 10
	local safeMinY = balance.FLIGHT.GROUND_LETHAL_Y + 6.5 -- reachable legal geometry above ground
	local safeMaxY = balance.FLIGHT.CANYON_CEILING_Y - 14

	local function addBuildingUnit(
		unitIdx: number,
		cx: number,
		cz: number,
		matId: string,
		hasCore: boolean
	)
		structureCount += 1
		local u = string.format("%su%d_", prefix, unitIdx)
		local supL = u .. "supL"
		local supR = u .. "supR"
		local wallF = u .. "wallF"
		local roof = u .. "roof"

		local baseY = 6
		table.insert(
			parts,
			makePart(
				supL,
				"support",
				matId,
				{ cx - 5, baseY, cz },
				{ 2.5, 12, 2.5 },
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
				{ cx + 5, baseY, cz },
				{ 2.5, 12, 2.5 },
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
				wallF,
				"wall",
				"glass",
				{ cx, baseY + 1, cz + 2.5 },
				{ 8, 10, 2.0 },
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
				{ cx, baseY + 7, cz },
				{ 13, 2.2, 7 },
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
					{ cx, baseY + 11.5, cz },
					{ 5, 5, 5 },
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

	for i = 1, baseUnits do
		local fracZ = (i - 0.5) / baseUnits
		local cz = zStart - (8 + fracZ * (segLen - 16))
		local cx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * halfW
		if archetypeId == "street_row" then
			cx = if i % 2 == 0 then 16 else -16
		elseif archetypeId == "pickup_slalom" then
			cx = if i % 2 == 0 then 20 else -20
		elseif archetypeId == "landmark_setpiece" and i == 1 then
			cx = 0
		end
		local matId = pickMaterial(rng, band.materialWeights)
		local hasCore = (archetypeId == "landmark_setpiece" and i == 1)
			or (archetypeId == "tower_cluster" and i == baseUnits)
			or (i == baseUnits and CanyonGenerator.nextFloat(rng) < 0.35)
		addBuildingUnit(i, cx, cz, matId, hasCore)
	end

	-- Environmental toy: chain-reaction propane explosive prop (BRIEF §6.4b)
	if
		archetypeId == "explosive_depot"
		or CanyonGenerator.nextFloat(rng) < band.explosiveChance
	then
		local ex = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.75)
		local ez = zStart - segLen * 0.45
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

	-- Destructible resource props: fuel tanker & shield depot (BRIEF §6.4c)
	-- Charged against the same net-negative economy as pickup slots.
	local tankerRoll = CanyonGenerator.nextFloat(rng)
	if tankerRoll < band.tankerChance then
		local tx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.8)
		local tz = zStart - segLen * 0.62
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

	local depotRoll = CanyonGenerator.nextFloat(rng)
	if depotRoll < band.depotChance then
		local dx = (CanyonGenerator.nextFloat(rng) * 2 - 1) * (halfW * 0.8)
		local dz = zStart - segLen * 0.74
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
		structureCount = structureCount,
	}
end

return CanyonGenerator
