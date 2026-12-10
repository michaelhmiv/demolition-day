--!strict
--[[
	DamageModel — pure server-authoritative destruction, honest physics &
	collapse model for Demolition Day v2.1 (BRIEF §6.5, §7.2, §7.4).

	Reuses v5's verified core and extends it for v2.1 rocket flight:
	- Resting contact (impulse <= material threshold) deals ZERO damage and
	  costs ZERO hull integrity.
	- Material table: glass (near-free), wood (medium), stone (high payout,
	  heavy hull cost), steel (deep-course build check).
	- Honest physics: faster hits deal more damage BOTH ways; Hull track
	  stats reduce player hull cost without distorting impact physics.
	- Crack states at 66% (crackState=1) and 33% (crackState=2), 0% (broken=3).
	- Weak points & cores apply precision multipliers; load-bearing support
	  removal cascades collapse to supported parts above it.
]]

local balance = require("./balance")
local TrackSystem = require("./TrackSystem")

type RocketStats = TrackSystem.RocketStats

local DamageModel = {}

export type PartRole =
	"support"
	| "wall"
	| "roof"
	| "core"
	| "prop"
	| "tanker"
	| "depot"
	| "explosive"

export type FieldPartSpec = {
	id: string,
	kind: PartRole,
	materialId: string,
	maxHealth: number,
	baseDamageValue: number,
	isLoadBearing: boolean,
	isWeakPoint: boolean,
	isCore: boolean,
	supportedBy: { string },
	position: { number }, -- { x, y, z } relative to segment/course origin
	size: { number }, -- { sx, sy, sz }
	debrisLifetime: number,
	unanchorBatch: number,
	coreValueMult: number?,
}

export type PartRuntimeState = {
	spec: FieldPartSpec,
	health: number,
	crackState: number, -- 0 = intact, 1 = light (<=66%), 2 = heavy (<=33%), 3 = broken
	broken: boolean,
}

export type SegmentRuntimeState = {
	segmentIndex: number,
	themeId: string,
	parts: { [string]: PartRuntimeState },
	partOrder: { string },
	brokenCount: number,
}

export type ReactionKind = "shatter" | "break" | "crack" | "deflect"

export type ReactionEvaluation = {
	reaction: ReactionKind,
	damage: number,
	hullCost: number,
	remainingHealth: number,
	newCrackState: number,
	usedAblative: boolean,
}

export type ImpactOutcome = {
	appliedDamage: number,
	effectiveScoreDamage: number, -- includes precision/core + chain multipliers
	hullCost: number,
	reaction: ReactionKind,
	materialId: string,
	remainingHealth: number,
	newlyBrokenIds: { string },
	crackedChanges: { { partId: string, crackState: number } },
	destroyedTanker: boolean,
	destroyedDepot: boolean,
	detonatedExplosive: boolean,
	destroyedCore: boolean,
	tankersBrokenCount: number,
	depotsBrokenCount: number,
	explosivesBrokenCount: number,
	coresBrokenCount: number,
	usedAblative: boolean,
	-- FP4 row 236: tier-behavior firings surfaced for client VFX/haptics.
	usedShockwave: boolean,
	usedIgnition: boolean,
	usedCoreLock: boolean,
	isCorePart: boolean?,
	isWeakPoint: boolean?,
	-- FP5 items 27/32/34/42: populated by RunCore/DamageModel on the
	-- main impact path (optional so early-return outcomes stay valid).
	usedAirBrakePrecision: boolean?,
	bankMultiplier: number?,
	bankText: string?,
	ricochetAngleClass: string?,
	usedCorePierce: boolean?,
}

function DamageModel.computeCrackState(health: number, maxHealth: number): number
	if maxHealth <= 0 or health <= 0 then
		return 3
	end
	local ratio = health / maxHealth
	if ratio <= balance.CRACK_THRESHOLD_HEAVY then
		return 2
	elseif ratio <= balance.CRACK_THRESHOLD_LIGHT then
		return 1
	end
	return 0
end

function DamageModel.createSegmentRuntime(
	segmentIndex: number,
	themeId: string,
	specs: { FieldPartSpec }
): SegmentRuntimeState
	local parts: { [string]: PartRuntimeState } = {}
	local partOrder: { string } = {}
	for _, spec in specs do
		parts[spec.id] = {
			spec = spec,
			health = spec.maxHealth,
			crackState = 0,
			broken = false,
		}
		table.insert(partOrder, spec.id)
	end
	return {
		segmentIndex = segmentIndex,
		themeId = themeId,
		parts = parts,
		partOrder = partOrder,
		brokenCount = 0,
	}
end

-- Honest physics direct damage: impulse above material threshold scaled by massClass.
-- Resting contact (impulse <= threshold) deals 0.
function DamageModel.computeDirectDamage(
	materialId: string,
	impulse: number,
	massClass: number
): number
	if type(impulse) ~= "number" or impulse ~= impulse or impulse == math.huge or impulse <= 0 then
		return 0
	end
	local mat = balance.MATERIALS[materialId]
	if mat == nil then
		return 0
	end
	if massClass < mat.minMassClass then
		return 0
	end
	if impulse <= mat.impulseThreshold then
		return 0
	end
	local excess = impulse - mat.impulseThreshold
	local classBonus = 1 + math.max(0, massClass - mat.minMassClass) * 0.22
	local rawDamage = excess * classBonus
	if mat.brittleShatter then
		return math.max(rawDamage, mat.baseHealth * 1.5)
	end
	return rawDamage
end

-- Honest physics hull cost: priced by impulse and struck material, reduced by Hull
-- track stats (armor changes player cost, never impact physics).
function DamageModel.computeHullCost(
	materialId: string,
	impulse: number,
	stats: RocketStats,
	isExplosive: boolean,
	ablativeAvailable: boolean,
	distanceMeters: number?
): (number, boolean)
	if type(impulse) ~= "number" or impulse ~= impulse or impulse == math.huge or impulse <= 0 then
		return 0, false
	end
	local mat = balance.MATERIALS[materialId]
	if mat == nil then
		return 0, false
	end
	if impulse <= mat.impulseThreshold then
		return 0, false
	end

	-- Hull tier behavior: Ablative Plating makes the first stone impact each run free
	if materialId == "stone" and ablativeAvailable and stats.behaviors.hull_ablative then
		return 0, true
	end

	local rawCost = impulse * mat.hullCostPerImpulse
	-- FP4 row 36: deep-band Stone/Steel scaling steepened so maxed/loaner
	-- builds still bleeding hull in the deep bands (was capped at 2.15x by
	-- 3,500m+, now 2.6x by 4,000m), while raw per-impulse costs dropped.
	local dist = distanceMeters or 0
	if (materialId == "stone" or materialId == "steel") and dist > 1500 then
		local deepScale = 1.0 + math.min(1.6, (dist - 1500) / 2500)
		rawCost *= deepScale
	end
	if isExplosive then
		rawCost *= balance.PAYOUT.EXPLOSIVE_HULL_COST_MULT
	end
	if materialId == "stone" or materialId == "steel" then
		rawCost *= (1 - stats.heavyPlatingReduction)
	end
	-- FP4 row 36: floors and caps scale with max integrity. Early hits can
	-- never cliff-dive the hull in one blow (per-hit cap 34% of max hull),
	-- and glancing hits still bite a maxed hull (fractional floors) instead
	-- of being armored away to nothing. At starter hull (100) the floors
	-- match the old absolute values (steel 4.5 / stone 3.0 / wood 1.0).
	local maxHull = math.max(1, stats.maxIntegrity)
	local floorFrac = if materialId == "steel"
		then 0.045
		elseif materialId == "stone" then 0.03
		elseif materialId == "wood" then 0.01
		else 0.003
	local minFloor = floorFrac * maxHull
	local afterArmor = math.max(minFloor, rawCost - stats.flatArmor)
	local capFrac = if materialId == "glass"
		then 0.012
		elseif materialId == "wood" then 0.12
		else 0.34
	afterArmor = math.min(afterArmor, capFrac * maxHull)
	return afterArmor, false
end

function DamageModel.evaluateReaction(
	materialId: string,
	currentHealth: number,
	maxHealth: number,
	impulse: number,
	stats: RocketStats,
	isExplosive: boolean?,
	ablativeAvailable: boolean?,
	distanceMeters: number?
): ReactionEvaluation
	local mat = balance.MATERIALS[materialId]
	local dmg = DamageModel.computeDirectDamage(materialId, impulse, stats.massClass)
	if mat == nil or dmg <= 0 then
		-- Even deflecting off stone/steel above threshold can chip hull slightly if impulse is high
		local deflectHullCost = 0
		local usedAblative = false
		if mat ~= nil and impulse > mat.impulseThreshold then
			deflectHullCost, usedAblative = DamageModel.computeHullCost(
				materialId,
				impulse * 0.55,
				stats,
				isExplosive == true,
				ablativeAvailable == true,
				distanceMeters
			)
		end
		return {
			reaction = "deflect",
			damage = 0,
			hullCost = deflectHullCost,
			remainingHealth = currentHealth,
			newCrackState = DamageModel.computeCrackState(currentHealth, maxHealth),
			usedAblative = usedAblative,
		}
	end

	local hullCost, usedAblative = DamageModel.computeHullCost(
		materialId,
		impulse,
		stats,
		isExplosive == true,
		ablativeAvailable == true,
		distanceMeters
	)

	if mat.brittleShatter then
		return {
			reaction = "shatter",
			damage = math.max(dmg, currentHealth),
			hullCost = hullCost,
			remainingHealth = 0,
			newCrackState = 3,
			usedAblative = usedAblative,
		}
	end

	local remaining = math.max(0, currentHealth - dmg)
	local crack = DamageModel.computeCrackState(remaining, maxHealth)
	local reaction: ReactionKind = if remaining <= 0 then "break" else "crack"
	-- v2.3 Row 2/226: Reactive Shell capped refund (8%, max 3.0 HP) on stone/steel break
	if
		reaction == "break"
		and stats.behaviors.hull_reactive_shell
		and (materialId == "stone" or materialId == "steel")
	then
		local refundCap = math.max(3.0, stats.maxIntegrity * 0.008)
		local refund = math.min(refundCap, hullCost * 0.08)
		hullCost = math.max(0.02 * stats.maxIntegrity, hullCost - refund)
	end

	return {
		reaction = reaction,
		damage = dmg,
		hullCost = hullCost,
		remainingHealth = remaining,
		newCrackState = crack,
		usedAblative = usedAblative,
	}
end

-- Knocking out any load-bearing pillar topples supported slabs/upper stories (#14).
local function isSupportBroken(runtime: SegmentRuntimeState, partState: PartRuntimeState): boolean
	local deps = partState.spec.supportedBy
	if #deps == 0 then
		return false
	end
	for _, depId in deps do
		local dep = runtime.parts[depId]
		if dep ~= nil and dep.broken then
			return true
		end
	end
	return false
end

local function dist3(a: { number }, b: { number }): number
	local dx = a[1] - b[1]
	local dy = a[2] - b[2]
	local dz = a[3] - b[3]
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Applies a server-validated impact to a part inside a segment runtime,
-- resolving weak-point/core multipliers, Destruction Chain multiplier,
-- load-bearing collapse cascades, and propane explosive blast radius.
function DamageModel.applyImpact(
	runtime: SegmentRuntimeState,
	partId: string,
	rawImpulse: number,
	stats: RocketStats,
	maxAllowedImpulse: number,
	chainMultiplier: number,
	ablativeAvailable: boolean,
	isRicochetHit: boolean?,
	distanceMeters: number?,
	-- FP5 items 32/42: optional trailing classifications (existing
	-- positional callers are unaffected).
	impactAngleClass: string?,
	pierceSpeed: number?
): ImpactOutcome
	local newlyBrokenIds: { string } = {}
	local crackedChanges: { { partId: string, crackState: number } } = {}

	local target = runtime.parts[partId]
	if target == nil or target.broken then
		return {
			appliedDamage = 0,
			effectiveScoreDamage = 0,
			hullCost = 0,
			reaction = "deflect",
			materialId = if target ~= nil then target.spec.materialId else "",
			remainingHealth = 0,
			newlyBrokenIds = newlyBrokenIds,
			crackedChanges = crackedChanges,
			destroyedTanker = false,
			destroyedDepot = false,
			detonatedExplosive = false,
			destroyedCore = false,
			tankersBrokenCount = 0,
			depotsBrokenCount = 0,
			explosivesBrokenCount = 0,
			coresBrokenCount = 0,
			usedAblative = false,
			usedShockwave = false,
			usedIgnition = false,
			usedCoreLock = false,
			isCorePart = target ~= nil and (target.spec.isCore or target.spec.kind == "core")
				or false,
			isWeakPoint = target ~= nil and target.spec.isWeakPoint or false,
		}
	end

	local safeImpulse = if type(rawImpulse) == "number"
			and rawImpulse == rawImpulse
			and rawImpulse ~= math.huge
			and rawImpulse > 0
		then math.min(rawImpulse, maxAllowedImpulse)
		else 0

	local isExplosive = target.spec.kind == "explosive"
	local eval = DamageModel.evaluateReaction(
		target.spec.materialId,
		target.health,
		target.spec.maxHealth,
		safeImpulse,
		stats,
		isExplosive,
		ablativeAvailable,
		distanceMeters
	)

	-- FP5 item 32: shallow stone/steel grazes keep hull loss minimal;
	-- head-on hits keep the full honestly-priced hull cost.
	if
		impactAngleClass == "shallow"
		and (target.spec.materialId == "stone" or target.spec.materialId == "steel")
	then
		eval.hullCost *= balance.FLIGHT_MECHANICS.RICOCHET_SHALLOW_HULL_MULT
	end

	if eval.damage <= 0 then
		return {
			appliedDamage = 0,
			effectiveScoreDamage = 0,
			hullCost = eval.hullCost,
			reaction = "deflect",
			materialId = target.spec.materialId,
			remainingHealth = target.health,
			newlyBrokenIds = newlyBrokenIds,
			crackedChanges = crackedChanges,
			destroyedTanker = false,
			destroyedDepot = false,
			detonatedExplosive = false,
			destroyedCore = false,
			tankersBrokenCount = 0,
			depotsBrokenCount = 0,
			explosivesBrokenCount = 0,
			coresBrokenCount = 0,
			usedAblative = eval.usedAblative,
			usedShockwave = false,
			usedIgnition = false,
			usedCoreLock = false,
			isCorePart = target ~= nil and (target.spec.isCore or target.spec.kind == "core")
				or false,
			isWeakPoint = target ~= nil and target.spec.isWeakPoint or false,
		}
	end

	-- Precision & ricochet multipliers
	local precisionMult = 1.0
	if target.spec.isCore then
		precisionMult = balance.PAYOUT.CORE_PRECISION_MULTIPLIER
				* (target.spec.coreValueMult or 1.0)
			+ stats.weakPointBonus
	elseif target.spec.isWeakPoint then
		precisionMult = balance.PAYOUT.WEAK_POINT_MULTIPLIER + stats.weakPointBonus * 0.6
	end
	if isRicochetHit then
		precisionMult *= stats.ricochetDamageMult
	end

	local appliedDamage = eval.damage
	-- FP4 row 35: thin-walled hazard props (fuel tanker, shield depot,
	-- propane explosive) rupture/detonate on any solid damaging hit. Their
	-- generator HP (25-35) previously needed 3-8 starter hits inside a
	-- single fly-past, so tanker/propane Contract counters never moved.
	if
		target.spec.kind == "tanker"
		or target.spec.kind == "depot"
		or target.spec.kind == "explosive"
	then
		appliedDamage = math.max(appliedDamage, target.health)
	end
	-- Ignition tier behavior: high-speed wood strikes add bonus burn damage
	local usedIgnition = false
	if
		target.spec.materialId == "wood"
		and stats.behaviors.warhead_ignition
		and safeImpulse >= 40
	then
		appliedDamage *= 1.35
		usedIgnition = true
	end

	local remainingHealth = math.max(0, target.health - appliedDamage)
	target.health = remainingHealth
	local newCrack = DamageModel.computeCrackState(remainingHealth, target.spec.maxHealth)
	if newCrack ~= target.crackState then
		target.crackState = newCrack
		table.insert(crackedChanges, { partId = partId, crackState = newCrack })
	end

	local mat = balance.MATERIALS[target.spec.materialId] or balance.MATERIALS.wood
	local scoreDamage = appliedDamage * mat.rubblePerDamage * precisionMult
	local destroyedTanker = false
	local destroyedDepot = false
	local detonatedExplosive = false
	local destroyedCore = false
	local tankersBrokenCount = 0
	local depotsBrokenCount = 0
	local explosivesBrokenCount = 0
	local coresBrokenCount = 0
	local usedCorePierce = false

	local function breakPart(pState: PartRuntimeState, pId: string, bonusMult: number)
		if pState.broken then
			return
		end
		pState.health = 0
		pState.crackState = 3
		pState.broken = true
		runtime.brokenCount += 1
		table.insert(newlyBrokenIds, pId)
		table.insert(crackedChanges, { partId = pId, crackState = 3 })
		local pMat = balance.MATERIALS[pState.spec.materialId] or balance.MATERIALS.wood
		scoreDamage += pState.spec.baseDamageValue * pMat.rubblePerDamage * bonusMult
		if pState.spec.kind == "tanker" then
			destroyedTanker = true
			tankersBrokenCount += 1
		elseif pState.spec.kind == "depot" then
			destroyedDepot = true
			depotsBrokenCount += 1
		elseif pState.spec.kind == "explosive" then
			detonatedExplosive = true
			explosivesBrokenCount += 1
		elseif pState.spec.isCore or pState.spec.kind == "core" then
			destroyedCore = true
			coresBrokenCount += 1
		end
	end

	if remainingHealth <= 0 then
		breakPart(target, partId, precisionMult)

		-- FP5 item 42: Core Pierce. A Landmark Core destroyed above
		-- 130 m/s sends the shockwave straight ahead (more negative Z)
		-- and collapses the next structure in line within the corridor.
		if
			(target.spec.isCore or target.spec.kind == "core")
			and runtime.themeId == "landmark"
			and pierceSpeed ~= nil
			and pierceSpeed > balance.FLIGHT_MECHANICS.CORE_PIERCE_MIN_SPEED
		then
			local bestId: string? = nil
			local bestGap = math.huge
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if other ~= nil and not other.broken and otherId ~= partId then
					local okKind = other.spec.kind ~= "tanker"
						and other.spec.kind ~= "depot"
						and other.spec.kind ~= "explosive"
					local gap = target.spec.position[3] - other.spec.position[3]
					local dx = other.spec.position[1] - target.spec.position[1]
					local dy = other.spec.position[2] - target.spec.position[2]
					local lateral = math.sqrt(dx * dx + dy * dy)
					if okKind and gap > 0 and 40 >= gap and 14 >= lateral and bestGap > gap then
						bestGap = gap
						bestId = otherId
					end
				end
			end
			if bestId ~= nil then
				local bp = runtime.parts[bestId :: string]
				if bp ~= nil then
					breakPart(bp, bestId :: string, 1.0)
					usedCorePierce = true
				end
			end
		end

		-- Explosive prop blast wipes nearby structures at low hull cost (BRIEF §6.4b)
		if isExplosive then
			local blastRadius = balance.PAYOUT.EXPLOSIVE_BLAST_RADIUS + stats.splashRadius * 0.5
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if other ~= nil and not other.broken then
					if dist3(other.spec.position, target.spec.position) <= blastRadius then
						breakPart(other, otherId, 1.15)
					end
				end
			end
		elseif stats.splashRadius > 0 then
			-- Warhead splash radius damages nearby parts
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if other ~= nil and not other.broken then
					if dist3(other.spec.position, target.spec.position) <= stats.splashRadius then
						local splashDmg = appliedDamage * 0.45
						other.health = math.max(0, other.health - splashDmg)
						local c = DamageModel.computeCrackState(other.health, other.spec.maxHealth)
						if c ~= other.crackState then
							other.crackState = c
							table.insert(crackedChanges, { partId = otherId, crackState = c })
						end
						if other.health <= 0 then
							breakPart(other, otherId, 1.0)
						end
					end
				end
			end
		end

		-- Load-bearing support collapse cascade
		local changed = true
		while changed do
			changed = false
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if other ~= nil and not other.broken and isSupportBroken(runtime, other) then
					breakPart(other, otherId, 1.2)
					changed = true
				end
			end
		end
	end

	-- FP4 row 49: server-side chain cap — 5x, or 8x on the Pinball Core.
	local chainCap = if stats.specializationId == "pinball"
		then balance.DESTRUCTION_CHAIN.RICOCHET_CORE_MAX_MULT
		else balance.DESTRUCTION_CHAIN.BASE_MAX_MULT
	local safeChain = math.max(1, math.min(chainMultiplier, chainCap))
	return {
		appliedDamage = appliedDamage,
		effectiveScoreDamage = scoreDamage * safeChain,
		hullCost = eval.hullCost,
		reaction = eval.reaction,
		materialId = target.spec.materialId,
		remainingHealth = target.health,
		newlyBrokenIds = newlyBrokenIds,
		crackedChanges = crackedChanges,
		destroyedTanker = destroyedTanker,
		destroyedDepot = destroyedDepot,
		detonatedExplosive = detonatedExplosive,
		destroyedCore = destroyedCore,
		tankersBrokenCount = tankersBrokenCount,
		depotsBrokenCount = depotsBrokenCount,
		explosivesBrokenCount = explosivesBrokenCount,
		coresBrokenCount = coresBrokenCount,
		usedAblative = eval.usedAblative,
		usedShockwave = false,
		usedIgnition = usedIgnition,
		usedCoreLock = false,
		isCorePart = target ~= nil and (target.spec.isCore or target.spec.kind == "core") or false,
		isWeakPoint = target ~= nil and target.spec.isWeakPoint or false,
		ricochetAngleClass = impactAngleClass or "mid",
		usedCorePierce = usedCorePierce,
	}
end

return DamageModel
