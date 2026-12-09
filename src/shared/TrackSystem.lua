--!strict
--[[
	TrackSystem — four-track rocket upgrades, qualitative tier behaviors,
	visual rocket morph descriptors, and Build Loadouts (BRIEF §6.7).

	Tracks:
	- ENGINE   (endurance/speed spine): tank_capacity, fuel_efficiency, throttle_power, cell_potency
	- HULL     (survival spine):        max_integrity, flat_armor, heavy_plating, shield_potency, hull_regen
	- WARHEAD  (damage spine):          mass_class, splash_radius, weak_point_mult, ricochet_mastery, penetration
	- GUIDANCE (control spine):         turn_rate, throttle_response, magnet_radius, air_brake

	Run 1 starts on a scrappy Bottle / Cardboard Rocket (all lines level 0).
	Each track visibly bolts fittings onto the rocket as total track investment grows.
]]

local balance = require("./balance")

local TrackSystem = {}

export type TrackLevels = { [string]: number }

export type Loadout = {
	name: string,
	levels: TrackLevels,
	-- FP4 rows 39/40: exactly one active Specialization Core per loadout
	-- ("" = none selected yet).
	specializationId: string?,
	-- FP4 row 181: a saved build preset also carries its equipped cosmetics
	-- and picker icon. savedLevels flips true only on an explicit SAVE (or
	-- the auto-save when switching away), so tapping a fresh BUILD slot can
	-- never wipe the live build back to level 0.
	savedLevels: boolean?,
	icon: string?,
	equippedSkin: string?,
	equippedTrail: string?,
	equippedShatterFX: string?,
	equippedAudioFX: string?,
}

export type RocketStats = {
	-- Engine
	fuelCapacity: number,
	fuelBurnMult: number, -- strictly > 1 - asymptoteCap
	cruiseSpeed: number,
	cellPotencyMult: number,
	-- Hull
	maxIntegrity: number,
	flatArmor: number,
	heavyPlatingReduction: number,
	shieldPotencyMult: number,
	hullRegenPerSec: number,
	-- Warhead
	massClass: number,
	splashRadius: number,
	weakPointBonus: number,
	ricochetMaxBounces: number,
	ricochetEnergyRetention: number,
	ricochetDamageMult: number,
	penetrationDampBonus: number,
	-- Guidance
	turnRate: number,
	throttleResponse: number,
	magnetRadius: number,
	airBrakeStrength: number,
	airBrakeFuelCostMult: number,
	-- Tier behaviors
	behaviors: { [string]: boolean },
	-- FP4 rows 39/40: normalized active specialization id ("" = none)
	specializationId: string,
	-- FP4 row 41: CONDEMN level whose cap bonus shaped these stats (0 = none)
	condemnLevel: number,
	-- Track level sums
	trackSums: { engine: number, hull: number, warhead: number, guidance: number },
	totalLevel: number,
}

export type MorphDescriptor = {
	chassisTier: number, -- 0 = Bottle/Cardboard, 1 = Riveted Tin, 2 = Alloy, 3 = Heavy Aero, 4 = Apex
	chassisName: string,
	engineNozzleCount: number, -- 1 -> 2 -> 3 -> 4
	engineTankScale: number,
	hullArmorPlates: number, -- 0 -> 1 -> 2 -> 3
	hullNoseReinforced: boolean,
	warheadTipScale: number,
	warheadPayloadFins: number, -- 0 -> 2 -> 4
	warheadGlowIntensity: number,
	guidanceStabilizers: number, -- 0 -> 2 -> 4
	guidanceVectorVanes: boolean,
}

function TrackSystem.defaultLevels(): TrackLevels
	local levels: TrackLevels = {}
	for _, line in balance.UPGRADE_LINES do
		levels[line.id] = 0
	end
	return levels
end

-- FP4 row 41: effective level cap for a line = base cap (20) + 5 per
-- CONDEMN level (bonus capped at +50). All lines share the same base cap.
function TrackSystem.getEffectiveLineMaxLevel(lineId: string, condemnLevel: number?): number
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return 0
	end
	local lv = math.max(0, math.floor(condemnLevel or 0))
	local bonus = math.min(50, lv * balance.CONDEMN.TRACK_CAP_BONUS_PER_LEVEL)
	return line.maxLevel + bonus
end

function TrackSystem.cloneLevels(levels: TrackLevels?, condemnLevel: number?): TrackLevels
	local out = TrackSystem.defaultLevels()
	if type(levels) == "table" then
		for _, line in balance.UPGRADE_LINES do
			local raw = levels[line.id]
			if type(raw) == "number" and raw == raw and raw ~= math.huge and raw ~= -math.huge then
				out[line.id] = math.clamp(
					math.floor(raw),
					0,
					TrackSystem.getEffectiveLineMaxLevel(line.id, condemnLevel)
				)
			end
		end
	end
	return out
end

-- FP4 row 28: exponential anchor curve. Price of the next level for a
-- scale-1.0 line hits the row-28 anchors exactly (35 / 450 / 4,500 /
-- 25,000 / 120,000 at levels 1/5/10/15/20) and interpolates geometrically
-- between anchors. Other lines scale by (baseCost / 35).
function TrackSystem.anchorCostForLevel(nextLevel: number): number
	-- FP4 row 41: CONDEMN-raised caps (21+) continue the Lv15->Lv20 geometric
	-- slope (25,000 -> 120,000 per 5 levels) instead of clamping at Lv20.
	local rawLvl = math.floor(nextLevel)
	if rawLvl > 20 then
		local cappedLvl = math.min(rawLvl, 60)
		return math.floor(120000 * ((120000 / 25000) ^ ((cappedLvl - 20) / 5)) + 0.5)
	end
	local lvl = math.clamp(rawLvl, 1, 20)
	local anchors = balance.UPGRADE_COST_ANCHORS
	for i = 1, #anchors - 1 do
		local a = anchors[i]
		local b = anchors[i + 1]
		if lvl >= a.level and lvl <= b.level then
			if lvl == a.level then
				return a.cost
			end
			local frac = (lvl - a.level) / (b.level - a.level)
			return math.floor(a.cost * ((b.cost / a.cost) ^ frac) + 0.5)
		end
	end
	return anchors[#anchors].cost
end

function TrackSystem.getUpgradeCost(
	lineId: string,
	currentLevel: number,
	condemnLevel: number?
): number?
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return nil
	end
	local effectiveMax = TrackSystem.getEffectiveLineMaxLevel(lineId, condemnLevel)
	local lvl = math.clamp(math.floor(currentLevel), 0, effectiveMax)
	if lvl >= effectiveMax then
		return nil
	end
	local scale = line.baseCost / 35
	return math.floor(TrackSystem.anchorCostForLevel(lvl + 1) * scale + 0.5)
end

-- FP4 row 29: exact per-track denominators for the Garage tab counters,
-- derived from the line definitions (never hard-coded in the UI).
function TrackSystem.getTrackMaxSums(condemnLevel: number?): {
	engine: number,
	hull: number,
	warhead: number,
	guidance: number,
}
	local maxes = { engine = 0, hull = 0, warhead = 0, guidance = 0 }
	for _, line in balance.UPGRADE_LINES do
		local cap = TrackSystem.getEffectiveLineMaxLevel(line.id, condemnLevel)
		if line.trackId == "engine" then
			maxes.engine += cap
		elseif line.trackId == "hull" then
			maxes.hull += cap
		elseif line.trackId == "warhead" then
			maxes.warhead += cap
		elseif line.trackId == "guidance" then
			maxes.guidance += cap
		end
	end
	return maxes
end

-- FP4 rows 39/40: normalize a specialization id ("" when unset/invalid).
function TrackSystem.normalizeSpecializationId(id: string?): string
	if type(id) == "string" and balance.SPECIALIZATIONS_BY_ID[id] ~= nil then
		return id
	end
	return ""
end

-- Asymptotic curve: approaches cap smoothly and never crosses it.
local function asymptoticValue(level: number, perLevel: number, cap: number): number
	if level <= 0 or cap <= 0 then
		return 0
	end
	local raw = level * perLevel
	return cap * (1 - math.exp(-raw / cap))
end

function TrackSystem.getTrackSums(
	levels: TrackLevels
): { engine: number, hull: number, warhead: number, guidance: number }
	local sums = { engine = 0, hull = 0, warhead = 0, guidance = 0 }
	for _, line in balance.UPGRADE_LINES do
		local lvl = levels[line.id] or 0
		if line.trackId == "engine" then
			sums.engine += lvl
		elseif line.trackId == "hull" then
			sums.hull += lvl
		elseif line.trackId == "warhead" then
			sums.warhead += lvl
		elseif line.trackId == "guidance" then
			sums.guidance += lvl
		end
	end
	return sums
end

function TrackSystem.getUnlockedBehaviors(levels: TrackLevels): { [string]: boolean }
	local sums = TrackSystem.getTrackSums(levels)
	local unlocked: { [string]: boolean } = {}
	for _, def in balance.TIER_BEHAVIORS do
		local trackSum = 0
		if def.trackId == "engine" then
			trackSum = sums.engine
		elseif def.trackId == "hull" then
			trackSum = sums.hull
		elseif def.trackId == "warhead" then
			trackSum = sums.warhead
		elseif def.trackId == "guidance" then
			trackSum = sums.guidance
		end
		if trackSum >= def.requiredTrackLevelSum then
			unlocked[def.id] = true
		end
	end
	return unlocked
end

function TrackSystem.computeStats(
	levels: TrackLevels,
	specializationId: string?,
	condemnLevel: number?
): RocketStats
	local clean = TrackSystem.cloneLevels(levels, condemnLevel)
	local sums = TrackSystem.getTrackSums(clean)
	local behaviors = TrackSystem.getUnlockedBehaviors(clean)
	local totalLevel = sums.engine + sums.hull + sums.warhead + sums.guidance

	local f = balance.FLIGHT

	-- Engine
	local tankLine = balance.UPGRADE_LINES_BY_ID.tank_capacity
	local effLine = balance.UPGRADE_LINES_BY_ID.fuel_efficiency
	local thrLine = balance.UPGRADE_LINES_BY_ID.throttle_power
	local cellLine = balance.UPGRADE_LINES_BY_ID.cell_potency

	local fuelCapacity = f.BASE_FUEL_CAPACITY + clean.tank_capacity * tankLine.perLevelDelta
	local effReduction =
		asymptoticValue(clean.fuel_efficiency, effLine.perLevelDelta, effLine.asymptoteCap or 0.24)
	local fuelBurnMult = math.max(0.76, 1 - effReduction)
	local cruiseSpeed = f.BASE_CRUISE_SPEED + clean.throttle_power * thrLine.perLevelDelta
	local cellBonus =
		asymptoticValue(clean.cell_potency, cellLine.perLevelDelta, cellLine.asymptoteCap or 0.35)
	local cellPotencyMult = 1 + cellBonus

	-- Hull
	local intLine = balance.UPGRADE_LINES_BY_ID.max_integrity
	local armLine = balance.UPGRADE_LINES_BY_ID.flat_armor
	local pltLine = balance.UPGRADE_LINES_BY_ID.heavy_plating
	local shdLine = balance.UPGRADE_LINES_BY_ID.shield_potency
	local regLine = balance.UPGRADE_LINES_BY_ID.hull_regen

	local maxIntegrity = f.BASE_HULL_INTEGRITY + clean.max_integrity * intLine.perLevelDelta
	local flatArmor = clean.flat_armor * armLine.perLevelDelta
	local heavyPlatingReduction =
		asymptoticValue(clean.heavy_plating, pltLine.perLevelDelta, pltLine.asymptoteCap or 0.50)
	local shieldBonus =
		asymptoticValue(clean.shield_potency, shdLine.perLevelDelta, shdLine.asymptoteCap or 0.65)
	local shieldPotencyMult = 1 + shieldBonus
	local hullRegenPerSec =
		asymptoticValue(clean.hull_regen, regLine.perLevelDelta, regLine.asymptoteCap or 1.0)

	-- Warhead
	local massLine = balance.UPGRADE_LINES_BY_ID.mass_class
	local splLine = balance.UPGRADE_LINES_BY_ID.splash_radius
	local wpLine = balance.UPGRADE_LINES_BY_ID.weak_point_mult
	local penLine = balance.UPGRADE_LINES_BY_ID.penetration

	local massClass = 1.0 + clean.mass_class * massLine.perLevelDelta
	local splashRadius = clean.splash_radius * splLine.perLevelDelta
	local weakPointBonus = clean.weak_point_mult * wpLine.perLevelDelta
	local ricLvl = clean.ricochet_mastery
	local ricochetMaxBounces = 1 + math.floor(ricLvl / 3)
	local ricochetEnergyRetention = math.min(0.92, 0.58 + ricLvl * 0.018)
	local ricochetDamageMult = 1.0 + ricLvl * 0.09
	local penetrationDampBonus =
		asymptoticValue(clean.penetration, penLine.perLevelDelta, penLine.asymptoteCap or 0.35)

	-- Guidance
	local turnLine = balance.UPGRADE_LINES_BY_ID.turn_rate
	local respLine = balance.UPGRADE_LINES_BY_ID.throttle_response
	local magLine = balance.UPGRADE_LINES_BY_ID.magnet_radius
	local brkLine = balance.UPGRADE_LINES_BY_ID.air_brake

	local turnRate = f.BASE_TURN_RATE + clean.turn_rate * turnLine.perLevelDelta
	local throttleResponse = 1.0 + clean.throttle_response * respLine.perLevelDelta
	local magnetRadius = f.BASE_MAGNET_RADIUS + clean.magnet_radius * magLine.perLevelDelta
	local brakeBonus =
		asymptoticValue(clean.air_brake, brkLine.perLevelDelta, brkLine.asymptoteCap or 0.50)
	local airBrakeStrength = math.max(0.28, f.AIR_BRAKE_SPEED_MULT - brakeBonus * 0.35)
	local airBrakeFuelCostMult = math.max(0.45, 1 - brakeBonus)

	-- FP4 row 32: mid/late qualitative tier behaviors (stat effects).
	if behaviors.engine_surge_tanks then
		fuelCapacity *= 1.25
	end
	if behaviors.hull_second_skin then
		shieldPotencyMult *= 1.35
	end
	if behaviors.hull_regen_boost then
		hullRegenPerSec += 0.15
	end
	if behaviors.warhead_heavy_payload then
		massClass += 0.5
	end
	if behaviors.warhead_splash_amplify then
		splashRadius += 3
	end
	if behaviors.guidance_wide_magnet then
		magnetRadius += 4
	end
	if behaviors.guidance_snap_turn then
		turnRate += 12
	end

	-- FP4 rows 39/40: exactly one active Specialization Core per loadout.
	-- Each core boosts its build axis and taxes another stat (build
	-- trade-off); bonuses never stack across cores because only one applies.
	local specId = TrackSystem.normalizeSpecializationId(specializationId)
	if specId == "marathon" then
		fuelCapacity *= 1.20
		cruiseSpeed *= 0.94
		fuelBurnMult = math.min(1.0, fuelBurnMult * 1.08)
	elseif specId == "juggernaut" then
		massClass += 0.7
		flatArmor += 2.5
		cruiseSpeed *= 0.92
		turnRate *= 0.90
	elseif specId == "pinball" then
		ricochetDamageMult *= 1.35
		ricochetMaxBounces += 2
		massClass = math.max(0.8, massClass - 0.5)
		splashRadius *= 0.5
	elseif specId == "afterburner" then
		cruiseSpeed *= 1.12
		throttleResponse *= 1.20
		fuelBurnMult = math.min(1.0, fuelBurnMult * 1.15)
		turnRate *= 0.92
	end

	return {
		fuelCapacity = fuelCapacity,
		fuelBurnMult = fuelBurnMult,
		cruiseSpeed = cruiseSpeed,
		cellPotencyMult = cellPotencyMult,
		maxIntegrity = maxIntegrity,
		flatArmor = flatArmor,
		heavyPlatingReduction = heavyPlatingReduction,
		shieldPotencyMult = shieldPotencyMult,
		hullRegenPerSec = hullRegenPerSec,
		massClass = massClass,
		splashRadius = splashRadius,
		weakPointBonus = weakPointBonus,
		ricochetMaxBounces = ricochetMaxBounces,
		ricochetEnergyRetention = ricochetEnergyRetention,
		ricochetDamageMult = ricochetDamageMult,
		penetrationDampBonus = penetrationDampBonus,
		turnRate = turnRate,
		throttleResponse = throttleResponse,
		magnetRadius = magnetRadius,
		airBrakeStrength = airBrakeStrength,
		airBrakeFuelCostMult = airBrakeFuelCostMult,
		behaviors = behaviors,
		specializationId = specId,
		condemnLevel = math.max(0, math.floor(condemnLevel or 0)),
		trackSums = sums,
		totalLevel = totalLevel,
	}
end

-- FP4 row 179: chassis-tier thresholds (total track levels). Exported so
-- the Garage Tier Evolution bar and computeMorph can never drift apart.
TrackSystem.TIER_THRESHOLDS = {
	{ tier = 1, total = 12 },
	{ tier = 2, total = 48 },
	{ tier = 3, total = 110 },
	{ tier = 4, total = 190 },
}

function TrackSystem.chassisTierForTotal(totalLevel: number): number
	local tier = 0
	for _, entry in TrackSystem.TIER_THRESHOLDS do
		if totalLevel >= entry.total then
			tier = entry.tier
		end
	end
	return tier
end

-- Maps four-track levels to visible rocket morph fittings (BRIEF §6.7).
-- FP4 row 170: fitting thresholds are granular (every ~12-15 track levels
-- bolts something new on) so Engine/Hull/Warhead/Guidance investment each
-- visibly transforms the shared Garage/flight model early and often.
function TrackSystem.computeMorph(levels: TrackLevels): MorphDescriptor
	local clean = TrackSystem.cloneLevels(levels)
	local sums = TrackSystem.getTrackSums(clean)
	local total = sums.engine + sums.hull + sums.warhead + sums.guidance

	local chassisTier = TrackSystem.chassisTierForTotal(total)
	local chassisName = "Cardboard Bottle Rocket"
	if chassisTier >= 4 then
		chassisName = "Apex Demolition ICBM"
	elseif chassisTier == 3 then
		chassisName = "Heavy Aero-Breaker"
	elseif chassisTier == 2 then
		chassisName = "Alloy Thruster Mk.II"
	elseif chassisTier == 1 then
		chassisName = "Riveted Tin Rocket"
	end

	return {
		chassisTier = chassisTier,
		chassisName = chassisName,
		engineNozzleCount = 1 + math.min(3, math.floor(sums.engine / 15)),
		engineTankScale = 1.0 + math.min(0.65, sums.engine * 0.008),
		hullArmorPlates = math.min(3, math.floor(sums.hull / 15)),
		hullNoseReinforced = sums.hull >= 10,
		warheadTipScale = 1.0 + math.min(0.55, sums.warhead * 0.006),
		warheadPayloadFins = if sums.warhead >= 24 then 4 elseif sums.warhead >= 10 then 2 else 0,
		warheadGlowIntensity = math.min(1.0, sums.warhead / 70),
		guidanceStabilizers = if sums.guidance >= 22 then 4 elseif sums.guidance >= 8 then 2 else 0,
		guidanceVectorVanes = sums.guidance >= 10,
	}
end

-- Atomic upgrade purchase on a player profile (zero yields, NaN-safe).
function TrackSystem.tryUpgradeLine(
	profile: { [string]: any },
	lineId: string
): (boolean, string, number)
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return false, "invalid_line", 0
	end
	if type(profile.TrackLevels) ~= "table" then
		profile.TrackLevels = TrackSystem.defaultLevels()
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local currentLvl = math.floor((profile.TrackLevels[lineId] :: number?) or 0)
	local cost = TrackSystem.getUpgradeCost(lineId, currentLvl, condemnLevel)
	if cost == nil then
		return false, "max_level", 0
	end
	local rubble = profile.Rubble
	if type(rubble) ~= "number" or rubble ~= rubble or rubble < cost then
		return false, "insufficient_rubble", cost
	end
	profile.Rubble = math.floor(rubble - cost)
	profile.TrackLevels[lineId] = currentLvl + 1
	return true, "ok", cost
end

-- Preview how many levels BUY MAX will purchase and total Rubble cost (v2.3 Row 25/65).
function TrackSystem.computeBuyMaxPreview(
	profile: { [string]: any },
	lineId: string
): {
	levelsToBuy: number,
	totalCost: number,
	targetLevel: number,
}
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return { levelsToBuy = 0, totalCost = 0, targetLevel = 0 }
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local effectiveMax = TrackSystem.getEffectiveLineMaxLevel(lineId, condemnLevel)
	local currentLvl = 0
	if type(profile.TrackLevels) == "table" then
		currentLvl =
			math.clamp(math.floor((profile.TrackLevels[lineId] :: number?) or 0), 0, effectiveMax)
	end
	local rubble = if type(profile.Rubble) == "number" and profile.Rubble == profile.Rubble
		then math.max(0, math.floor(profile.Rubble))
		else 0
	local simLvl = currentLvl
	local totalCost = 0
	local bought = 0
	while simLvl < effectiveMax do
		local nextCost = TrackSystem.getUpgradeCost(lineId, simLvl, condemnLevel)
		if nextCost == nil or (totalCost + nextCost) > rubble then
			break
		end
		totalCost += nextCost
		simLvl += 1
		bought += 1
	end
	return {
		levelsToBuy = bought,
		totalCost = totalCost,
		targetLevel = simLvl,
	}
end

-- Atomic single-call BUY MAX for a track line — never hits rate_limited (v2.3 Row 7/25).
function TrackSystem.tryUpgradeLineMax(
	profile: { [string]: any },
	lineId: string
): (boolean, string, number, number)
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return false, "invalid_line", 0, 0
	end
	if type(profile.TrackLevels) ~= "table" then
		profile.TrackLevels = TrackSystem.defaultLevels()
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local effectiveMax = TrackSystem.getEffectiveLineMaxLevel(lineId, condemnLevel)
	local currentLvl =
		math.clamp(math.floor((profile.TrackLevels[lineId] :: number?) or 0), 0, effectiveMax)
	if currentLvl >= effectiveMax then
		return false, "max_level", 0, 0
	end
	local preview = TrackSystem.computeBuyMaxPreview(profile, lineId)
	if preview.levelsToBuy <= 0 then
		local singleCost = TrackSystem.getUpgradeCost(lineId, currentLvl, condemnLevel) or 0
		return false, "insufficient_rubble", singleCost, 0
	end
	local rubble = (profile.Rubble :: number?) or 0
	profile.Rubble = math.max(0, math.floor(rubble - preview.totalCost))
	profile.TrackLevels[lineId] = preview.targetLevel
	return true, "ok", preview.totalCost, preview.levelsToBuy
end

-- FP4 row 176: BUY +5 preview — same atomic semantics as BUY MAX (buys as
-- many of the next levels as Rubble covers, up to the step cap) priced
-- exactly per level, so the button label and the charge always agree.
function TrackSystem.computeBuyCountPreview(
	profile: { [string]: any },
	lineId: string,
	count: number
): {
	levelsToBuy: number,
	totalCost: number,
	targetLevel: number,
}
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return { levelsToBuy = 0, totalCost = 0, targetLevel = 0 }
	end
	local step = math.clamp(math.floor(count), 1, 5)
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local effectiveMax = TrackSystem.getEffectiveLineMaxLevel(lineId, condemnLevel)
	local currentLvl = 0
	if type(profile.TrackLevels) == "table" then
		currentLvl =
			math.clamp(math.floor((profile.TrackLevels[lineId] :: number?) or 0), 0, effectiveMax)
	end
	local rubble = if type(profile.Rubble) == "number" and profile.Rubble == profile.Rubble
		then math.max(0, math.floor(profile.Rubble))
		else 0
	local simLvl = currentLvl
	local totalCost = 0
	local bought = 0
	while bought < step and simLvl < effectiveMax do
		local nextCost = TrackSystem.getUpgradeCost(lineId, simLvl, condemnLevel)
		if nextCost == nil or (totalCost + nextCost) > rubble then
			break
		end
		totalCost += nextCost
		simLvl += 1
		bought += 1
	end
	return {
		levelsToBuy = bought,
		totalCost = totalCost,
		targetLevel = simLvl,
	}
end

-- Atomic single-call stepped buy (BUY +5), one remote per click (row 176).
function TrackSystem.tryUpgradeLineCount(
	profile: { [string]: any },
	lineId: string,
	count: number
): (boolean, string, number, number)
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return false, "invalid_line", 0, 0
	end
	if type(profile.TrackLevels) ~= "table" then
		profile.TrackLevels = TrackSystem.defaultLevels()
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local effectiveMax = TrackSystem.getEffectiveLineMaxLevel(lineId, condemnLevel)
	local currentLvl =
		math.clamp(math.floor((profile.TrackLevels[lineId] :: number?) or 0), 0, effectiveMax)
	if currentLvl >= effectiveMax then
		return false, "max_level", 0, 0
	end
	local preview = TrackSystem.computeBuyCountPreview(profile, lineId, count)
	if preview.levelsToBuy <= 0 then
		local singleCost = TrackSystem.getUpgradeCost(lineId, currentLvl, condemnLevel) or 0
		return false, "insufficient_rubble", singleCost, 0
	end
	local rubble = (profile.Rubble :: number?) or 0
	profile.Rubble = math.max(0, math.floor(rubble - preview.totalCost))
	profile.TrackLevels[lineId] = preview.targetLevel
	return true, "ok", preview.totalCost, preview.levelsToBuy
end

-- FP4 row 187: total Rubble invested in the live tracks (priced at the
-- profile's current CONDEMN caps) and the atomic RESPEC that refunds it
-- minus the balance.GARAGE_RESPEC fee. Nothing mutates when the fee
-- cannot be paid or nothing is invested.
function TrackSystem.investedRubble(profile: { [string]: any }): number
	if type(profile.TrackLevels) ~= "table" then
		return 0
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local clean = TrackSystem.cloneLevels(profile.TrackLevels, condemnLevel)
	local invested = 0
	for _, line in balance.UPGRADE_LINES do
		for lvl = 1, clean[line.id] do
			local c = TrackSystem.getUpgradeCost(line.id, lvl - 1, condemnLevel)
			if c ~= nil then
				invested += c
			end
		end
	end
	return invested
end

function TrackSystem.tryRespec(
	profile: { [string]: any }
): (boolean, string, number, number, number)
	local invested = TrackSystem.investedRubble(profile)
	if invested <= 0 then
		return false, "nothing_to_respec", 0, 0, 0
	end
	local rubble = profile.Rubble
	if type(rubble) ~= "number" or rubble ~= rubble or rubble < 0 then
		return false, "insufficient_rubble", 0, 0, invested
	end
	local feeFraction = balance.GARAGE_RESPEC.FEE_FRACTION
	local fee = math.floor(invested * feeFraction + 0.5)
	if rubble < fee then
		return false, "insufficient_rubble", 0, fee, invested
	end
	local refund = invested - fee
	profile.Rubble = math.floor(rubble - fee + refund)
	profile.TrackLevels = TrackSystem.defaultLevels()
	return true, "ok", refund, fee, invested
end

function TrackSystem.getMaxLoadoutSlots(ownsExtraPass: boolean): number
	if ownsExtraPass then
		return balance.LOADOUTS.FREE_SLOTS + balance.LOADOUTS.EXTRA_PASS_SLOTS
	end
	return balance.LOADOUTS.FREE_SLOTS
end

-- Named build presets for Monte Carlo (§9C.10), divergence check (§9C.11), and CotD loaner.
function TrackSystem.getPresetBuild(presetName: string): TrackLevels
	local levels = TrackSystem.defaultLevels()
	if presetName == "starter" then
		return levels
	elseif presetName == "median" then
		for _, line in balance.UPGRADE_LINES do
			levels[line.id] = math.min(8, line.maxLevel)
		end
		return levels
	elseif presetName == "max_engine" then
		levels.tank_capacity = 20
		levels.fuel_efficiency = 20
		levels.throttle_power = 20
		levels.cell_potency = 20
		levels.max_integrity = 16
		levels.flat_armor = 16
		levels.heavy_plating = 16
		levels.shield_potency = 16
		levels.hull_regen = 16
		levels.mass_class = 16
		levels.turn_rate = 16
		levels.magnet_radius = 20
		levels.air_brake = 16
		return levels
	elseif presetName == "cotd_loaner" then
		for _, line in balance.UPGRADE_LINES do
			levels[line.id] = line.maxLevel
		end
		return levels
	elseif presetName == "endurance" then
		levels.tank_capacity = 20
		levels.fuel_efficiency = 16
		levels.cell_potency = 14
		levels.throttle_power = 6
		levels.max_integrity = 14
		levels.shield_potency = 12
		levels.hull_regen = 20
		levels.mass_class = 10
		levels.turn_rate = 8
		levels.magnet_radius = 12
		return levels
	elseif presetName == "ram" then
		levels.max_integrity = 16
		levels.flat_armor = 16
		levels.heavy_plating = 20
		levels.mass_class = 20
		levels.splash_radius = 20
		levels.penetration = 14
		levels.tank_capacity = 8
		levels.throttle_power = 8
		return levels
	elseif presetName == "ricochet" then
		levels.ricochet_mastery = 18
		levels.weak_point_mult = 16
		levels.turn_rate = 16
		levels.air_brake = 14
		levels.magnet_radius = 10
		levels.mass_class = 10
		levels.tank_capacity = 8
		levels.max_integrity = 8
		return levels
	elseif presetName == "speed" then
		levels.throttle_power = 20
		levels.throttle_response = 16
		levels.penetration = 20
		levels.turn_rate = 16
		levels.mass_class = 10
		levels.fuel_efficiency = 10
		levels.tank_capacity = 10
		levels.weak_point_mult = 12
		return levels
	end
	return levels
end

function TrackSystem.formatTrackSummary(levels: TrackLevels): string
	local s = TrackSystem.getTrackSums(levels)
	return string.format("E%d-H%d-W%d-G%d", s.engine, s.hull, s.warhead, s.guidance)
end

return TrackSystem
