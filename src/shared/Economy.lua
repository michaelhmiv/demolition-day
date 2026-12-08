--!strict
--[[
	Economy — pure progression, bottleneck, payout, spend, and CONDEMN math.

	Touches NO Roblox services so it runs cleanly under Lune in CI and on
	the server in-engine. Implements:
	- Sanitized numbers (NaN/inf never enter a balance)
	- All-or-nothing trySpend semantics (no yields between check and spend)
	- Two-track bottleneck power band (projectile mass vs launcher velocity)
	- Per-part Rubble x projectile multiplier x Condemn multiplier x 2x pass
	- Field destruction milestone bonuses (25/50/75/95%)
	- Carry-distance secondary Rubble stream
	- District unlock checks and CONDEMN prestige reset
]]

local BalanceConfig = require("./BalanceConfig")

local Economy = {}

export type PlayerEconomyState = {
	Rubble: number,
	ProjectileTier: number,
	LauncherTier: number,
	UnlockedDistricts: { [string]: boolean },
	SelectedDistrict: string,
	CondemnLevel: number,
	CondemnMultiplier: number,
	LifetimePartsBroken: number,
	LifetimeRubbleEarned: number,
	LifetimeShots: number,
	Owns2xRubble: boolean,
	OwnsVIP: boolean,
	OwnedSkins: { [string]: boolean },
	OwnedTrails: { [string]: boolean },
	EquippedSkin: string,
	EquippedTrail: string,
	RedeemedCodes: { [string]: boolean },
	BestDistance: number,
	BestShotDestruction: number,
	BestFieldPercent: number,
	DailyTowerDate: string,
	DailyTowerBest: number,
	DailyTowerRewardedDate: string,
}

export type SpendResult = {
	ok: boolean,
	reason: string,
	cost: number,
}

export type ShotPayoutBreakdown = {
	destructionRubble: number,
	milestoneRubble: number,
	distanceRubble: number,
	totalRubble: number,
	milestonesHit: { number },
	effectiveMultiplier: number,
}

function Economy.isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Economy.sanitizeNonNegative(value: any): number
	if not Economy.isFiniteNumber(value) then
		return 0
	end
	if value < 0 then
		return 0
	end
	return math.floor(value)
end

-- Effective power combines projectile mass and launcher impulse with a
-- bottleneck weighting: the weaker track governs 65% of effective power,
-- so neither track can run away from the other (BRIEF §6.5).
function Economy.computePowerBand(projectileTier: number, launcherTier: number): number
	local proj = BalanceConfig.getProjectile(projectileTier)
	local launch = BalanceConfig.getLauncher(launcherTier)
	local projFactor = proj.mass
	local launchFactor = launch.impulseScale
	local weaker = math.min(projFactor, launchFactor)
	local stronger = math.max(projFactor, launchFactor)
	-- Base shot kinetic capacity in damage units
	local bottlenecked = (weaker ^ 0.65) * (stronger ^ 0.35)
	return bottlenecked * 115
end

-- Peak impulse delivered on a direct hit at drawRatio in [0.1, 1.0].
function Economy.computeLaunchImpulse(
	projectileTier: number,
	launcherTier: number,
	drawRatio: number
): number
	local proj = BalanceConfig.getProjectile(projectileTier)
	local launch = BalanceConfig.getLauncher(launcherTier)
	local clampedDraw = if Economy.isFiniteNumber(drawRatio)
		then math.clamp(drawRatio, 0.1, 1.0)
		else 0.1
	local projFactor = proj.mass
	local launchFactor = launch.impulseScale
	local weaker = math.min(projFactor, launchFactor)
	local stronger = math.max(projFactor, launchFactor)
	local synergy = (weaker ^ 0.60) * (stronger ^ 0.40)
	return synergy * 64 * clampedDraw
end

function Economy.computeLaunchVelocity(launcherTier: number, drawRatio: number): number
	local launch = BalanceConfig.getLauncher(launcherTier)
	local clampedDraw = if Economy.isFiniteNumber(drawRatio)
		then math.clamp(drawRatio, 0.1, 1.0)
		else 0.1
	return launch.velocity * (0.35 + 0.65 * clampedDraw)
end

-- Target mass budget (total structural HP) for a generated field:
-- ~1.5x to 2.5x the player's power band (BRIEF §6.6).
function Economy.computeMassBudgetBounds(
	projectileTier: number,
	launcherTier: number,
	districtId: string,
	isLandmark: boolean
): (number, number)
	local basePower = Economy.computePowerBand(projectileTier, launcherTier)
	local dist = BalanceConfig.getDistrict(districtId)
	local distScale = if dist ~= nil then dist.budgetScale else 1.0
	-- Clamp district scale relative to player's power band so fields remain
	-- crushable-but-resisting (BRIEF §7.4)
	local effectiveScale = math.clamp(distScale, 1.0, 1.35)
	local landmarkMult = if isLandmark then BalanceConfig.LANDMARK_BUDGET_MULT else 1.0
	local minBudget = basePower
		* BalanceConfig.MASS_BUDGET_MIN_RATIO
		* effectiveScale
		* landmarkMult
	local maxBudget = basePower
		* BalanceConfig.MASS_BUDGET_MAX_RATIO
		* effectiveScale
		* landmarkMult
	return math.floor(minBudget), math.floor(maxBudget)
end

function Economy.computeEarningsMultiplier(
	projectileTier: number,
	condemnLevel: number,
	owns2xRubble: boolean,
	isLandmark: boolean
): number
	local proj = BalanceConfig.getProjectile(projectileTier)
	local condemnMult = 1
		+ math.max(0, math.floor(condemnLevel)) * BalanceConfig.CONDEMN_BONUS_PER_LEVEL
	local passMult = if owns2xRubble then 2.0 else 1.0
	local landmarkMult = if isLandmark then BalanceConfig.LANDMARK_RUBBLE_MULT else 1.0
	return proj.rubbleMultiplier * condemnMult * passMult * landmarkMult
end

function Economy.computeShotPayout(
	baseBrokenRubble: number,
	fieldTotalBaseRubble: number,
	destructionPercent: number,
	carryDistanceStuds: number,
	projectileTier: number,
	condemnLevel: number,
	owns2xRubble: boolean,
	isLandmark: boolean
): ShotPayoutBreakdown
	local mult =
		Economy.computeEarningsMultiplier(projectileTier, condemnLevel, owns2xRubble, isLandmark)
	local safeBroken = Economy.sanitizeNonNegative(baseBrokenRubble)
	local safeFieldTotal = math.max(1, Economy.sanitizeNonNegative(fieldTotalBaseRubble))
	local safePercent = if Economy.isFiniteNumber(destructionPercent)
		then math.clamp(destructionPercent, 0, 100)
		else 0
	local safeDist = if Economy.isFiniteNumber(carryDistanceStuds)
		then math.clamp(carryDistanceStuds, 0, BalanceConfig.DISTANCE_MAX_CAP)
		else 0

	local destructionRubble = math.floor(safeBroken * mult + 0.5)

	local milestonesHit: { number } = {}
	local milestoneBonusBase = 0
	for _, m in BalanceConfig.MILESTONES do
		if safePercent >= m.percent then
			table.insert(milestonesHit, m.percent)
			milestoneBonusBase += safeFieldTotal * m.bonusRatio
		end
	end
	local milestoneRubble = math.floor(milestoneBonusBase * mult + 0.5)

	-- Distance stream scales with condemn + 2x pass (and modestly with projectile)
	local condemnMult = 1
		+ math.max(0, math.floor(condemnLevel)) * BalanceConfig.CONDEMN_BONUS_PER_LEVEL
	local passMult = if owns2xRubble then 2.0 else 1.0
	local distanceRubble =
		math.floor(safeDist * BalanceConfig.DISTANCE_RUBBLE_PER_STUD * condemnMult * passMult + 0.5)

	local totalRubble = destructionRubble + milestoneRubble + distanceRubble
	return {
		destructionRubble = destructionRubble,
		milestoneRubble = milestoneRubble,
		distanceRubble = distanceRubble,
		totalRubble = totalRubble,
		milestonesHit = milestonesHit,
		effectiveMultiplier = mult,
	}
end

-- All-or-nothing spend: no yields, refuses negative/NaN/insufficient funds.
function Economy.trySpend(state: PlayerEconomyState, cost: number): SpendResult
	if not Economy.isFiniteNumber(cost) or cost < 0 then
		return { ok = false, reason = "invalid_cost", cost = 0 }
	end
	local intCost = math.floor(cost)
	local current = Economy.sanitizeNonNegative(state.Rubble)
	state.Rubble = current
	if current < intCost then
		return { ok = false, reason = "insufficient_rubble", cost = intCost }
	end
	state.Rubble = current - intCost
	return { ok = true, reason = "ok", cost = intCost }
end

function Economy.creditRubble(state: PlayerEconomyState, amount: number): number
	local safe = Economy.sanitizeNonNegative(amount)
	state.Rubble = Economy.sanitizeNonNegative(state.Rubble) + safe
	state.LifetimeRubbleEarned = Economy.sanitizeNonNegative(state.LifetimeRubbleEarned) + safe
	return safe
end

function Economy.buyProjectileUpgrade(state: PlayerEconomyState): SpendResult
	local currentTier = math.clamp(math.floor(state.ProjectileTier), 1, #BalanceConfig.PROJECTILES)
	if currentTier >= #BalanceConfig.PROJECTILES then
		return { ok = false, reason = "max_tier", cost = 0 }
	end
	local nextDef = BalanceConfig.PROJECTILES[currentTier + 1]
	local spend = Economy.trySpend(state, nextDef.cost)
	if not spend.ok then
		return spend
	end
	state.ProjectileTier = nextDef.tier
	return { ok = true, reason = "ok", cost = nextDef.cost }
end

function Economy.buyLauncherUpgrade(state: PlayerEconomyState): SpendResult
	local currentTier = math.clamp(math.floor(state.LauncherTier), 1, #BalanceConfig.LAUNCHERS)
	if currentTier >= #BalanceConfig.LAUNCHERS then
		return { ok = false, reason = "max_tier", cost = 0 }
	end
	local nextDef = BalanceConfig.LAUNCHERS[currentTier + 1]
	local spend = Economy.trySpend(state, nextDef.cost)
	if not spend.ok then
		return spend
	end
	state.LauncherTier = nextDef.tier
	return { ok = true, reason = "ok", cost = nextDef.cost }
end

function Economy.unlockDistrict(state: PlayerEconomyState, districtId: string): SpendResult
	local dist = BalanceConfig.getDistrict(districtId)
	if dist == nil then
		return { ok = false, reason = "unknown_district", cost = 0 }
	end
	if state.UnlockedDistricts[districtId] == true then
		return { ok = false, reason = "already_unlocked", cost = 0 }
	end
	if state.ProjectileTier < dist.minProjectileTier then
		return { ok = false, reason = "projectile_tier_too_low", cost = dist.unlockCost }
	end
	if state.LauncherTier < dist.minLauncherTier then
		return { ok = false, reason = "launcher_tier_too_low", cost = dist.unlockCost }
	end
	if state.LifetimePartsBroken < dist.minPartsBroken then
		return { ok = false, reason = "parts_broken_too_low", cost = dist.unlockCost }
	end
	local spend = Economy.trySpend(state, dist.unlockCost)
	if not spend.ok then
		return spend
	end
	state.UnlockedDistricts[districtId] = true
	state.SelectedDistrict = districtId
	return { ok = true, reason = "ok", cost = dist.unlockCost }
end

function Economy.canCondemn(state: PlayerEconomyState): (boolean, string)
	if state.UnlockedDistricts[BalanceConfig.CONDEMN_REQUIRED_DISTRICT] ~= true then
		return false, "district_cap_not_reached"
	end
	if state.ProjectileTier < BalanceConfig.CONDEMN_REQUIRED_PROJECTILE_TIER then
		return false, "projectile_not_maxed"
	end
	if state.LauncherTier < BalanceConfig.CONDEMN_REQUIRED_LAUNCHER_TIER then
		return false, "launcher_not_maxed"
	end
	return true, "ok"
end

-- CONDEMN prestige (BRIEF §6.10, §12.2):
-- Resets both tracks, Rubble, and district unlocks; grants permanent +25% multiplier
-- and increments CondemnLevel (cosmetic aura). Preserves cosmetics, passes, bests, lifetime stats.
function Economy.performCondemn(state: PlayerEconomyState): (boolean, string)
	local ok, reason = Economy.canCondemn(state)
	if not ok then
		return false, reason
	end
	state.CondemnLevel = math.max(0, math.floor(state.CondemnLevel)) + 1
	state.CondemnMultiplier = 1 + state.CondemnLevel * BalanceConfig.CONDEMN_BONUS_PER_LEVEL
	state.ProjectileTier = 1
	state.LauncherTier = 1
	state.Rubble = 0
	state.UnlockedDistricts = { suburbia = true }
	state.SelectedDistrict = "suburbia"
	return true, "ok"
end

function Economy.redeemCode(state: PlayerEconomyState, rawCode: string): (boolean, string, number)
	if type(rawCode) ~= "string" then
		return false, "invalid_code", 0
	end
	local stripped = (string.gsub(rawCode, "%s+", ""))
	local code = string.upper(stripped)
	local def = BalanceConfig.REDEEM_CODES[code]
	if def == nil then
		return false, "unknown_code", 0
	end
	if state.RedeemedCodes[code] == true then
		return false, "already_redeemed", 0
	end
	state.RedeemedCodes[code] = true
	local granted = Economy.creditRubble(state, def.rubble)
	if def.skin ~= nil then
		state.OwnedSkins[def.skin] = true
	end
	return true, "ok", granted
end

return Economy
