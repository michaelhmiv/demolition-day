--!strict
--[[
	FieldGenerator — deterministic procedural structure generator for Demolition Day.

	Implements BRIEF §3, §6.6, §6.7, §7.3, §7.4, §9B.6:
	- Every field is procedurally generated from (seed, districtId, projectileTier, launcherTier).
	- Panel-based construction: few large panels (every dimension >= MIN_PANEL_DIMENSION),
	  never tiny brick piles.
	- Total structural HP lands inside the power-band mass budget (~1.5-2.5x player power).
	- Every layout contains >= 1 load-bearing support path whose removal collapses upper panels.
	- First-shot tutorial field (isFirstShot = true): soft all-wood house with one obvious
	  load-bearing support, tuned so a well-aimed Pebble drops the whole house.
	- Progressive unanchor batches + awake-part count strictly <= AWAKE_PART_BUDGET (150).
	- Every part carries a Debris lifetime.
]]

local BalanceConfig = require("./BalanceConfig")
local DamageModel = require("./DamageModel")
local Economy = require("./Economy")

type FieldPartSpec = DamageModel.FieldPartSpec

local FieldGenerator = {}

export type FieldPlan = {
	seed: number,
	districtId: string,
	isFirstShot: boolean,
	isLandmark: boolean,
	landmarkKind: string?,
	powerBand: number,
	massBudgetMin: number,
	massBudgetMax: number,
	totalHealth: number,
	totalBaseRubble: number,
	partCount: number,
	maxSimultaneousAwake: number,
	parts: { FieldPartSpec },
}

-- Deterministic LCG PRNG (identical in Lune and Roblox Luau)
type Rng = {
	state: number,
}

local function createRng(seed: number): Rng
	local s = math.abs(math.floor(seed)) % 2147483647
	if s == 0 then
		s = 1337
	end
	return { state = s }
end

local function nextFloat(rng: Rng): number
	rng.state = (rng.state * 48271) % 2147483647
	return rng.state / 2147483647
end

local function nextInt(rng: Rng, minVal: number, maxVal: number): number
	if maxVal <= minVal then
		return minVal
	end
	return minVal + math.floor(nextFloat(rng) * (maxVal - minVal + 1))
end

-- Shared daily seed for Tower of the Day (BRIEF §6.10)
function FieldGenerator.computeDailyTowerSeed(utcDateStr: string): number
	local hash = 20261208
	for i = 1, #utcDateStr do
		hash = (hash * 31 + string.byte(utcDateStr, i)) % 2147483647
	end
	return hash
end

local function pickMaterialForTier(
	rng: Rng,
	districtMaterials: { string },
	projectileTier: number
): string
	local proj = BalanceConfig.getProjectile(projectileTier)
	local breakable: { string } = {}
	for _, matId in districtMaterials do
		local mat = BalanceConfig.MATERIALS[matId]
		if mat ~= nil and mat.minMassClass <= proj.massClass then
			table.insert(breakable, matId)
		end
	end
	if #breakable == 0 then
		return "wood"
	end
	return breakable[nextInt(rng, 1, #breakable)]
end

local function clampSize(sx: number, sy: number, sz: number): { number }
	local floor = BalanceConfig.MIN_PANEL_DIMENSION
	return {
		math.max(floor, sx),
		math.max(floor, sy),
		math.max(floor, sz),
	}
end

-- Builds the designed first-shot tutorial house (BRIEF §3):
-- soft all-wood house with one obvious central load-bearing support so a well-aimed
-- Pebble drops the whole structure.
local function buildFirstShotField(seed: number, powerBand: number): FieldPlan
	local minB, maxB = Economy.computeMassBudgetBounds(1, 1, "suburbia", false)
	local targetHP = math.floor((minB + maxB) * 0.5)
	-- Scale individual part HP so total HP lands cleanly inside [minB, maxB]
	-- Support is tuned soft enough (~28 HP) that a single aimed Pebble breaks it!
	local supportHP = 28
	local remainingHP = math.max(80, targetHP - supportHP)
	local panelHP = math.floor(remainingHP / 5)

	local parts: { FieldPartSpec } = {
		{
			id = "tut_support_main",
			kind = "support",
			materialId = "wood",
			maxHealth = supportHP,
			baseRubble = 25,
			isLoadBearing = true,
			supportedBy = {},
			position = { 0, 5, 48 },
			size = clampSize(3, 10, 3),
			debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
			unanchorBatch = 1,
		},
		{
			id = "tut_wall_left",
			kind = "wall",
			materialId = "wood",
			maxHealth = panelHP,
			baseRubble = 18,
			isLoadBearing = false,
			supportedBy = { "tut_support_main" },
			position = { -7, 5, 48 },
			size = clampSize(2.5, 10, 12),
			debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
			unanchorBatch = 1,
		},
		{
			id = "tut_wall_right",
			kind = "wall",
			materialId = "wood",
			maxHealth = panelHP,
			baseRubble = 18,
			isLoadBearing = false,
			supportedBy = { "tut_support_main" },
			position = { 7, 5, 48 },
			size = clampSize(2.5, 10, 12),
			debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
			unanchorBatch = 1,
		},
		{
			id = "tut_roof",
			kind = "roof",
			materialId = "wood",
			maxHealth = panelHP,
			baseRubble = 24,
			isLoadBearing = false,
			supportedBy = { "tut_support_main" },
			position = { 0, 11.5, 48 },
			size = clampSize(18, 3, 14),
			debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
			unanchorBatch = 2,
		},
		{
			id = "tut_fence_front",
			kind = "prop",
			materialId = "wood",
			maxHealth = math.floor(panelHP * 0.6),
			baseRubble = 12,
			isLoadBearing = false,
			supportedBy = {},
			position = { 0, 2, 36 },
			size = clampSize(14, 4, 2),
			debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
			unanchorBatch = 1,
		},
		{
			id = "tut_crate_back",
			kind = "prop",
			materialId = "wood",
			maxHealth = math.floor(panelHP * 0.6),
			baseRubble = 14,
			isLoadBearing = false,
			supportedBy = {},
			position = { 0, 2.5, 62 },
			size = clampSize(5, 5, 5),
			debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
			unanchorBatch = 2,
		},
	}

	-- Adjust last part slightly to guarantee exact mass-budget band membership
	local totalHP = 0
	local totalRubble = 0
	for _, p in parts do
		totalHP += p.maxHealth
		totalRubble += p.baseRubble
	end
	if totalHP < minB then
		local delta = minB - totalHP
		parts[#parts].maxHealth += delta
		totalHP += delta
	elseif totalHP > maxB then
		local delta = totalHP - maxB
		parts[#parts].maxHealth = math.max(10, parts[#parts].maxHealth - delta)
		totalHP -= delta
	end

	return {
		seed = seed,
		districtId = "suburbia",
		isFirstShot = true,
		isLandmark = false,
		landmarkKind = nil,
		powerBand = powerBand,
		massBudgetMin = minB,
		massBudgetMax = maxB,
		totalHealth = totalHP,
		totalBaseRubble = totalRubble,
		partCount = #parts,
		maxSimultaneousAwake = math.min(#parts, BalanceConfig.AWAKE_PART_BUDGET),
		parts = parts,
	}
end

function FieldGenerator.generate(
	seed: number,
	districtId: string,
	projectileTier: number,
	launcherTier: number,
	isFirstShot: boolean?,
	forceLandmark: boolean?
): FieldPlan
	local powerBand = Economy.computePowerBand(projectileTier, launcherTier)
	if isFirstShot == true then
		return buildFirstShotField(seed, powerBand)
	end

	local rng = createRng(seed)
	local dist = BalanceConfig.getDistrict(districtId) or BalanceConfig.DISTRICTS[1]
	local isLandmark = if forceLandmark ~= nil
		then forceLandmark
		else (nextFloat(rng) < BalanceConfig.LANDMARK_JACKPOT_CHANCE)
	local landmarkKind: string? = nil
	if isLandmark then
		local kinds = BalanceConfig.LANDMARK_KINDS
		landmarkKind = kinds[nextInt(rng, 1, #kinds)]
	end

	local minB, maxB =
		Economy.computeMassBudgetBounds(projectileTier, launcherTier, dist.id, isLandmark)
	local targetBudget = minB + math.floor(nextFloat(rng) * (maxB - minB))

	local parts: { FieldPartSpec } = {}
	local partIndex = 0
	local function nextId(prefix: string): string
		partIndex += 1
		return string.format("%s_%d", prefix, partIndex)
	end

	-- Determine structure count (1 to 3 panel buildings + downrange roll-out props)
	-- Cap part count so every panel keeps >= 14 HP within targetBudget
	local structureCount = if isLandmark then 1 else nextInt(rng, 1, math.min(3, dist.order + 1))
	local stories = if isLandmark then 3 else nextInt(rng, 1, math.min(3, dist.order))
	local budgetPartCap = math.max(8, math.floor(maxB / 14))
	local maxPartsAllowed = math.min(48, BalanceConfig.AWAKE_PART_BUDGET, budgetPartCap)

	for sIdx = 1, structureCount do
		local xOffset = (sIdx - (structureCount + 1) / 2) * 22 + (nextFloat(rng) - 0.5) * 4
		local zOffset = 46 + (sIdx - 1) * 18 + nextInt(rng, 0, 10)
		local prevStorySupports: { string } = {}

		for story = 1, stories do
			if #parts + 5 > maxPartsAllowed then
				break
			end
			local baseY = (story - 1) * 11
			local supportMat = pickMaterialForTier(rng, dist.materials, projectileTier)
			local wallMat = pickMaterialForTier(rng, dist.materials, projectileTier)
			local supportMatDef = BalanceConfig.MATERIALS[supportMat]
			local wallMatDef = BalanceConfig.MATERIALS[wallMat]

			-- Left & right load-bearing supports
			local leftId = nextId("sup")
			local rightId = nextId("sup")
			local batch = math.floor(#parts / BalanceConfig.PROGRESSIVE_UNANCHOR_PER_TICK) + 1

			table.insert(parts, {
				id = leftId,
				kind = "support",
				materialId = supportMat,
				maxHealth = supportMatDef.baseHealth,
				baseRubble = supportMatDef.baseRubble,
				isLoadBearing = true,
				supportedBy = prevStorySupports,
				position = { xOffset - 6, baseY + 4.5, zOffset },
				size = clampSize(3, 9, 3),
				debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
				unanchorBatch = batch,
			})
			table.insert(parts, {
				id = rightId,
				kind = "support",
				materialId = supportMat,
				maxHealth = supportMatDef.baseHealth,
				baseRubble = supportMatDef.baseRubble,
				isLoadBearing = true,
				supportedBy = prevStorySupports,
				position = { xOffset + 6, baseY + 4.5, zOffset },
				size = clampSize(3, 9, 3),
				debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
				unanchorBatch = batch,
			})

			-- Front wall panel & roof slab supported by the pillars
			local wallId = nextId("wall")
			local slabId = nextId("roof")
			local supportsThisStory = { leftId, rightId }

			table.insert(parts, {
				id = wallId,
				kind = "wall",
				materialId = wallMat,
				maxHealth = wallMatDef.baseHealth,
				baseRubble = wallMatDef.baseRubble,
				isLoadBearing = false,
				supportedBy = supportsThisStory,
				position = { xOffset, baseY + 4.5, zOffset - 4.5 },
				size = clampSize(10, 8, 2),
				debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
				unanchorBatch = batch + 1,
			})
			table.insert(parts, {
				id = slabId,
				kind = "roof",
				materialId = wallMat,
				maxHealth = math.floor(wallMatDef.baseHealth * 1.15),
				baseRubble = math.floor(wallMatDef.baseRubble * 1.25),
				isLoadBearing = false,
				supportedBy = supportsThisStory,
				position = { xOffset, baseY + 10, zOffset },
				size = clampSize(16, 2.2, 12),
				debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
				unanchorBatch = batch + 1,
			})

			prevStorySupports = supportsThisStory
		end
	end

	-- Roll-out props downrange (crates, fences, signs for the projectile to crush while rolling)
	local propCount = nextInt(rng, 3, 6)
	for pIdx = 1, propCount do
		if #parts >= maxPartsAllowed then
			break
		end
		local propMat = pickMaterialForTier(rng, dist.materials, projectileTier)
		local propMatDef = BalanceConfig.MATERIALS[propMat]
		local batch = math.floor(#parts / BalanceConfig.PROGRESSIVE_UNANCHOR_PER_TICK) + 1
		table.insert(parts, {
			id = nextId("prop"),
			kind = "prop",
			materialId = propMat,
			maxHealth = math.max(15, math.floor(propMatDef.baseHealth * 0.65)),
			baseRubble = math.max(8, math.floor(propMatDef.baseRubble * 0.8)),
			isLoadBearing = false,
			supportedBy = {},
			position = {
				(nextFloat(rng) - 0.5) * 26,
				2.5,
				78 + pIdx * 14 + nextInt(rng, 0, 6),
			},
			size = clampSize(4, 4, 4),
			debrisLifetime = BalanceConfig.DEBRIS_LIFETIME_SECONDS,
			unanchorBatch = batch,
		})
	end

	-- Normalize total structural health to land strictly inside [minB, maxB]
	-- while keeping supports proportional so aim still drops buildings cleanly.
	local rawHealth = 0
	for _, p in parts do
		rawHealth += p.maxHealth
	end
	local scale = if rawHealth > 0 then (targetBudget / rawHealth) else 1.0

	local totalHealth = 0
	local totalBaseRubble = 0
	for _, p in parts do
		p.maxHealth = math.max(10, math.floor(p.maxHealth * scale + 0.5))
		totalHealth += p.maxHealth
		totalBaseRubble += p.baseRubble
	end

	-- Final exact clamp onto [minB, maxB] (handles rounding drift)
	if totalHealth < minB and #parts > 0 then
		local diff = minB - totalHealth
		parts[#parts].maxHealth += diff
		totalHealth += diff
	elseif totalHealth > maxB and #parts > 0 then
		local excess = totalHealth - maxB
		for i = #parts, 1, -1 do
			if excess <= 0 then
				break
			end
			local reducible = math.max(0, parts[i].maxHealth - 10)
			local take = math.min(reducible, excess)
			parts[i].maxHealth -= take
			totalHealth -= take
			excess -= take
		end
	end

	return {
		seed = seed,
		districtId = dist.id,
		isFirstShot = false,
		isLandmark = isLandmark,
		landmarkKind = landmarkKind,
		powerBand = powerBand,
		massBudgetMin = minB,
		massBudgetMax = maxB,
		totalHealth = totalHealth,
		totalBaseRubble = totalBaseRubble,
		partCount = #parts,
		maxSimultaneousAwake = math.min(#parts, BalanceConfig.AWAKE_PART_BUDGET),
		parts = parts,
	}
end

return FieldGenerator
