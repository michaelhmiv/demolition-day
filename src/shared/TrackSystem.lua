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

function TrackSystem.cloneLevels(levels: TrackLevels?): TrackLevels
	local out = TrackSystem.defaultLevels()
	if type(levels) == "table" then
		for _, line in balance.UPGRADE_LINES do
			local raw = levels[line.id]
			if type(raw) == "number" and raw == raw and raw ~= math.huge and raw ~= -math.huge then
				out[line.id] = math.clamp(math.floor(raw), 0, line.maxLevel)
			end
		end
	end
	return out
end

function TrackSystem.getUpgradeCost(lineId: string, currentLevel: number): number?
	local line = balance.UPGRADE_LINES_BY_ID[lineId]
	if line == nil then
		return nil
	end
	local lvl = math.clamp(math.floor(currentLevel), 0, line.maxLevel)
	if lvl >= line.maxLevel then
		return nil
	end
	return math.floor(line.baseCost * (line.costGrowth ^ lvl) + 0.5)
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

function TrackSystem.computeStats(levels: TrackLevels): RocketStats
	local clean = TrackSystem.cloneLevels(levels)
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
	local ricochetMaxBounces = 1 + math.floor(ricLvl / 2)
	local ricochetEnergyRetention = math.min(0.92, 0.58 + ricLvl * 0.032)
	local ricochetDamageMult = 1.0 + ricLvl * 0.14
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
		trackSums = sums,
		totalLevel = totalLevel,
	}
end

-- Maps four-track levels to visible rocket morph fittings (BRIEF §6.7).
function TrackSystem.computeMorph(levels: TrackLevels): MorphDescriptor
	local clean = TrackSystem.cloneLevels(levels)
	local sums = TrackSystem.getTrackSums(clean)
	local total = sums.engine + sums.hull + sums.warhead + sums.guidance

	local chassisTier = 0
	local chassisName = "Cardboard Bottle Rocket"
	if total >= 65 then
		chassisTier = 4
		chassisName = "Apex Demolition ICBM"
	elseif total >= 38 then
		chassisTier = 3
		chassisName = "Heavy Aero-Breaker"
	elseif total >= 16 then
		chassisTier = 2
		chassisName = "Alloy Thruster Mk.II"
	elseif total >= 4 then
		chassisTier = 1
		chassisName = "Riveted Tin Rocket"
	end

	return {
		chassisTier = chassisTier,
		chassisName = chassisName,
		engineNozzleCount = 1 + math.min(3, math.floor(sums.engine / 8)),
		engineTankScale = 1.0 + math.min(0.65, sums.engine * 0.02),
		hullArmorPlates = math.min(3, math.floor(sums.hull / 7)),
		hullNoseReinforced = sums.hull >= 4,
		warheadTipScale = 1.0 + math.min(0.55, sums.warhead * 0.018),
		warheadPayloadFins = if sums.warhead >= 12 then 4 elseif sums.warhead >= 4 then 2 else 0,
		warheadGlowIntensity = math.min(1.0, sums.warhead / 25),
		guidanceStabilizers = if sums.guidance >= 10 then 4 elseif sums.guidance >= 3 then 2 else 0,
		guidanceVectorVanes = sums.guidance >= 4,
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
	local currentLvl = math.floor((profile.TrackLevels[lineId] :: number?) or 0)
	local cost = TrackSystem.getUpgradeCost(lineId, currentLvl)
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
	local currentLvl = 0
	if type(profile.TrackLevels) == "table" then
		currentLvl =
			math.clamp(math.floor((profile.TrackLevels[lineId] :: number?) or 0), 0, line.maxLevel)
	end
	local rubble = if type(profile.Rubble) == "number" and profile.Rubble == profile.Rubble
		then math.max(0, math.floor(profile.Rubble))
		else 0
	local simLvl = currentLvl
	local totalCost = 0
	local bought = 0
	while simLvl < line.maxLevel do
		local nextCost = TrackSystem.getUpgradeCost(lineId, simLvl)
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
	local currentLvl =
		math.clamp(math.floor((profile.TrackLevels[lineId] :: number?) or 0), 0, line.maxLevel)
	if currentLvl >= line.maxLevel then
		return false, "max_level", 0, 0
	end
	local preview = TrackSystem.computeBuyMaxPreview(profile, lineId)
	if preview.levelsToBuy <= 0 then
		local singleCost = TrackSystem.getUpgradeCost(lineId, currentLvl) or 0
		return false, "insufficient_rubble", singleCost, 0
	end
	local rubble = (profile.Rubble :: number?) or 0
	profile.Rubble = math.max(0, math.floor(rubble - preview.totalCost))
	profile.TrackLevels[lineId] = preview.targetLevel
	return true, "ok", preview.totalCost, preview.levelsToBuy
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
			levels[line.id] = math.min(4, line.maxLevel)
		end
		return levels
	elseif presetName == "max_engine" then
		levels.tank_capacity = 10
		levels.fuel_efficiency = 10
		levels.throttle_power = 10
		levels.cell_potency = 10
		levels.max_integrity = 8
		levels.flat_armor = 8
		levels.heavy_plating = 8
		levels.shield_potency = 8
		levels.hull_regen = 8
		levels.mass_class = 8
		levels.turn_rate = 8
		levels.magnet_radius = 10
		levels.air_brake = 8
		return levels
	elseif presetName == "cotd_loaner" then
		for _, line in balance.UPGRADE_LINES do
			levels[line.id] = line.maxLevel
		end
		return levels
	elseif presetName == "endurance" then
		levels.tank_capacity = 8
		levels.fuel_efficiency = 8
		levels.cell_potency = 7
		levels.max_integrity = 7
		levels.shield_potency = 6
		levels.hull_regen = 5
		levels.mass_class = 3
		levels.magnet_radius = 6
		return levels
	elseif presetName == "ram" then
		levels.max_integrity = 8
		levels.flat_armor = 8
		levels.heavy_plating = 8
		levels.mass_class = 8
		levels.splash_radius = 7
		levels.penetration = 7
		levels.tank_capacity = 4
		levels.throttle_power = 4
		return levels
	elseif presetName == "ricochet" then
		levels.ricochet_mastery = 9
		levels.weak_point_mult = 8
		levels.turn_rate = 8
		levels.air_brake = 7
		levels.magnet_radius = 5
		levels.mass_class = 5
		levels.tank_capacity = 4
		levels.max_integrity = 4
		return levels
	elseif presetName == "speed" then
		levels.throttle_power = 9
		levels.throttle_response = 8
		levels.penetration = 8
		levels.turn_rate = 6
		levels.mass_class = 5
		levels.fuel_efficiency = 5
		levels.tank_capacity = 5
		levels.weak_point_mult = 4
		return levels
	end
	return levels
end

function TrackSystem.formatTrackSummary(levels: TrackLevels): string
	local s = TrackSystem.getTrackSums(levels)
	return string.format("E%d-H%d-W%d-G%d", s.engine, s.hull, s.warhead, s.guidance)
end

return TrackSystem
