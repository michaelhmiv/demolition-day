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
local DestructionPhysics = require("./DestructionPhysics")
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
	-- FP5 Section 3 optional authored tags (items 52/53/58/61-65/69).
	variant: string?,
	isKeystone: boolean?,
	floorIndex: number?,
	structureId: string?,
	isPreCracked: boolean?,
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
	-- FP5 items 68/74: lazily built per-structure tallies (optional so
	-- hand-built runtimes in tests remain valid).
	lastHullChargeAtByStructure: { [string]: number }?,
	structureMassTotals: { [string]: number }?,
	structureMassBroken: { [string]: number }?,
	structurePartCounts: { [string]: number }?,
	structuresClearedAwarded: { [string]: boolean }?,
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
	shockwaveRecharged: boolean?, -- FP5 item 107: set by RunCore
	usedJuggernautSynergy: boolean?, -- FP5 item 102: set by RunCore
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
	-- FP5 Section 3 outcome flags (items 51-75).
	dominoVictimIds: { string }?,
	usedDomino: boolean?,
	cascadeBrokenIds: { string }?,
	usedKeystoneCollapse: boolean?,
	shrapnelCrackedIds: { string }?,
	usedShrapnel: boolean?,
	waterBurst: boolean?,
	vaultBurst: boolean?,
	vaultBlocked: boolean?,
	usedImpactCooldown: boolean?,
	structureId: string?,
	structureClearedCount: number?,
	structureClearedBonusRubble: number?,
	craneLoadDropped: boolean?,
	safeGlancePropane: boolean?,
	-- FP5 item 279: authoritative impact impulse (set by RunCore).
	impulse: number?,
	steelSpark: boolean?,
	propaneChainCount: number?,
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
		-- FP5 item 69: pre-cracked ruins start at the 66% crack state.
		local startHealth = spec.maxHealth
		local startCrack = 0
		if spec.isPreCracked == true then
			startHealth = math.max(1, math.floor(spec.maxHealth * 0.66))
			startCrack = 1
		end
		parts[spec.id] = {
			spec = spec,
			health = startHealth,
			crackState = startCrack,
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
		-- FP5 item 101: Battering Core cuts Stone/Steel hull cost by 30%.
		rawCost *= (stats.heavyHullCostMult or 1.0)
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

local function structureKeyOfSpec(spec: FieldPartSpec): string
	if spec.structureId ~= nil and spec.structureId ~= "" then
		return spec.structureId
	end
	return DestructionPhysics.structureKeyOf(spec.id)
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
	pierceSpeed: number?,
	-- FP5 item 68: server clock for the per-structure cooldown.
	nowSeconds: number?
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

	-- FP5 item 62: Bank Vault armored shell. Low-speed, light-Warhead
	-- hits spark off the shell and deal zero damage to the gold inside.
	if target.spec.variant == "bank_vault" then
		local vaultSpeed = pierceSpeed or 0
		if
			not DestructionPhysics.vaultCanCrack(
				vaultSpeed,
				stats.massClass,
				stats.specializationId
			)
		then
			local vaultHull, vaultAblative = DamageModel.computeHullCost(
				"steel",
				safeImpulse * 0.55,
				stats,
				false,
				ablativeAvailable,
				distanceMeters
			)
			return {
				appliedDamage = 0,
				effectiveScoreDamage = 0,
				hullCost = vaultHull,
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
				usedAblative = vaultAblative,
				usedShockwave = false,
				usedIgnition = false,
				usedCoreLock = false,
				isCorePart = true,
				isWeakPoint = target.spec.isWeakPoint,
				vaultBlocked = true,
				steelSpark = true,
				structureId = structureKeyOfSpec(target.spec),
			}
		end
	end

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

	-- FP5 item 63: rooftop billboard frames barely bite the hull.
	eval.hullCost *= DestructionPhysics.billboardHullMult(target.spec.variant)
	-- FP5 item 68: strict 0.3s per-structure hull-charge cooldown.
	local primaryStructure = structureKeyOfSpec(target.spec)
	local usedImpactCooldown = false
	if nowSeconds ~= nil and eval.hullCost > 0 then
		local hullMap = runtime.lastHullChargeAtByStructure
		if hullMap == nil then
			hullMap = {}
			runtime.lastHullChargeAtByStructure = hullMap
		end
		local hullCharges = hullMap :: { [string]: number }
		if DestructionPhysics.impactCooldownActive(hullCharges[primaryStructure], nowSeconds) then
			eval.hullCost = 0
			usedImpactCooldown = true
		else
			hullCharges[primaryStructure] = nowSeconds
		end
	end
	-- FP5 item 60: a safe glancing propane hit never costs hull.
	local safeGlancePropane = false
	if isExplosive and impactAngleClass == "shallow" then
		eval.hullCost = 0
		safeGlancePropane = true
	end
	-- FP5 item 67: low-Warhead steel deflects spark instead of phasing.
	local steelMat = balance.MATERIALS.steel
	local steelSparkDeflect = target.spec.materialId == "steel"
		and steelMat ~= nil
		and stats.massClass < steelMat.minMassClass
		and safeImpulse > steelMat.impulseThreshold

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
			usedImpactCooldown = usedImpactCooldown,
			safeGlancePropane = safeGlancePropane,
			steelSpark = steelSparkDeflect,
			structureId = primaryStructure,
			cascadeBrokenIds = {},
			dominoVictimIds = {},
			shrapnelCrackedIds = {},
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

	-- FP5 item 74: per-building mass tallies, built once per runtime.
	if runtime.structureMassTotals == nil then
		local totals: { [string]: number } = {}
		local counts: { [string]: number } = {}
		for _, anyId in runtime.partOrder do
			local anyPart = runtime.parts[anyId]
			-- FP5 item 74: pure props (tankers/depots/propane) are not
			-- buildings; only structural parts carry cleared mass.
			if
				anyPart ~= nil
				and anyPart.spec.kind ~= "tanker"
				and anyPart.spec.kind ~= "depot"
				and anyPart.spec.kind ~= "explosive"
			then
				local k = structureKeyOfSpec(anyPart.spec)
				totals[k] = (totals[k] or 0) + anyPart.spec.baseDamageValue
				counts[k] = (counts[k] or 0) + 1
			end
		end
		runtime.structureMassTotals = totals
		runtime.structurePartCounts = counts
		runtime.structureMassBroken = {}
		runtime.structuresClearedAwarded = {}
	end
	local massTotals = runtime.structureMassTotals :: { [string]: number }
	local massBroken = runtime.structureMassBroken :: { [string]: number }
	local clearedAwarded = runtime.structuresClearedAwarded :: { [string]: boolean }
	local structurePartCounts = runtime.structurePartCounts :: { [string]: number }
	local dominoVictimIds: { string } = {}
	local cascadeBrokenIds: { string } = {}
	local touchedStructures: { [string]: boolean } = {}
	local primaryStructureBrokenCount = 0
	local primaryCascadeBrokenCount = 0
	local waterBurst = false
	local craneLoadDropped = false
	local shrapnelCrackedIds: { string } = {}
	local vaultBurst = false

	local function breakPart(
		pState: PartRuntimeState,
		pId: string,
		bonusMult: number,
		countsTowardCleared: boolean?
	)
		if pState.broken then
			return
		end
		pState.health = 0
		pState.crackState = 3
		pState.broken = true
		runtime.brokenCount += 1
		table.insert(newlyBrokenIds, pId)
		table.insert(crackedChanges, { partId = pId, crackState = 3 })
		local pStructure = structureKeyOfSpec(pState.spec)
		touchedStructures[pStructure] = true
		if countsTowardCleared ~= false then
			massBroken[pStructure] = (massBroken[pStructure] or 0) + pState.spec.baseDamageValue
		end
		local effectiveBonus = bonusMult
		if pStructure == primaryStructure then
			primaryStructureBrokenCount += 1
			if countsTowardCleared == false then
				primaryCascadeBrokenCount += 1
			end
		end
		if pId ~= partId then
			table.insert(cascadeBrokenIds, pId)
		end
		local pMat = balance.MATERIALS[pState.spec.materialId] or balance.MATERIALS.wood
		scoreDamage += pState.spec.baseDamageValue * pMat.rubblePerDamage * effectiveBonus
		if pState.spec.kind == "tanker" then
			destroyedTanker = true
			tankersBrokenCount += 1
		elseif pState.spec.kind == "depot" then
			destroyedDepot = true
			depotsBrokenCount += 1
		elseif pState.spec.kind == "explosive" then
			detonatedExplosive = true
			if pId == partId or pState.spec.variant ~= "propane_line" then
				explosivesBrokenCount += 1
			end
		elseif pState.spec.isCore or pState.spec.kind == "core" then
			destroyedCore = true
			coresBrokenCount += 1
		end
	end

	if remainingHealth <= 0 then
		breakPart(target, partId, precisionMult)

		-- FP5 item 61: Pressurized Water Tower bursts a blue splash and
		-- washes out the stilts underneath (same-unit supports fail).
		if target.spec.variant == "water_tower" then
			waterBurst = true
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if
					other ~= nil
					and not other.broken
					and other.spec.kind == "support"
					and structureKeyOfSpec(other.spec) == primaryStructure
					and other.spec.position[2] < target.spec.position[2]
				then
					breakPart(other, otherId, 0.5, false)
				end
			end
		end
		-- FP5 item 62: cracked Bank Vault spills its gold-bar core burst.
		if target.spec.variant == "bank_vault" then
			vaultBurst = true
			scoreDamage += balance.DESTRUCT.VAULT_GOLD_BONUS_DAMAGE
		end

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
		-- FP5 item 58: PROPANE LINES chain barrel-to-barrel (25 stud spacing
		-- needs the 30-stud chain reach), each detonation queueing the next.
		if isExplosive then
			local blastRadius = balance.PAYOUT.EXPLOSIVE_BLAST_RADIUS + stats.splashRadius * 0.5
			local blastQueue: { { number } } = { target.spec.position }
			local chainQueued: { [string]: boolean } = { [partId] = true }
			local qIdx = 1
			while qIdx <= #blastQueue do
				local centre = blastQueue[qIdx]
				qIdx += 1
				for _, otherId in runtime.partOrder do
					local other = runtime.parts[otherId]
					if other ~= nil and not other.broken then
						local d = dist3(other.spec.position, centre)
						if
							other.spec.kind == "explosive"
							and (
								d <= blastRadius
								or (
									target.spec.structureId ~= nil
									and other.spec.structureId == target.spec.structureId
									and d <= balance.DESTRUCT.PROPANE_CHAIN_RANGE_STUDS
								)
							)
						then
							breakPart(other, otherId, 1.15)
							if not chainQueued[otherId] then
								chainQueued[otherId] = true
								table.insert(blastQueue, other.spec.position)
							end
						elseif d <= blastRadius then
							breakPart(other, otherId, 1.15)
						end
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
					breakPart(other, otherId, 1.2, false)
					changed = true
				end
			end
		end

		-- FP5 item 64: snapping the crane cable drops the suspended slab
		-- straight through the building below (zero extra hull).
		craneLoadDropped = false
		if target.spec.variant == "crane_cable" then
			local slabState: PartRuntimeState? = nil
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if
					other ~= nil
					and other.spec.variant == "crane_load"
					and structureKeyOfSpec(other.spec) == primaryStructure
				then
					slabState = other
					if not other.broken then
						breakPart(other, otherId, 1.2, false)
					end
				end
			end
			if slabState ~= nil then
				craneLoadDropped = true
				local slabSpec = (slabState :: PartRuntimeState).spec
				for _, otherId in runtime.partOrder do
					local other = runtime.parts[otherId]
					if
						other ~= nil
						and not other.broken
						and (
							other.spec.kind == "wall"
							or other.spec.kind == "support"
							or other.spec.kind == "roof"
						)
					then
						local dx = math.abs(other.spec.position[1] - slabSpec.position[1])
						local dz = math.abs(other.spec.position[3] - slabSpec.position[3])
						local dy = slabSpec.position[2] - other.spec.position[2]
						if
							dx <= slabSpec.size[1] * 0.5 + 6
							and dz <= slabSpec.size[3] * 0.5 + 6
							and dy > 0
							and dy <= 44
						then
							breakPart(other, otherId, 1.2, false)
						end
					end
				end
			end
		end
		-- FP5 item 51: collapsing tower (3+ parts lost) slams nearest
		-- adjacent building part for DOMINO! x1.25 at zero hull.
		if
			primaryStructureBrokenCount >= balance.DESTRUCT.DOMINO_MIN_PRIMARY_BREAKS
			and primaryCascadeBrokenCount >= 3
			and #dominoVictimIds == 0
		then
			local bestDominoId: string? = nil
			local bestDominoDist = balance.DESTRUCT.DOMINO_MAX_RANGE_STUDS
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if
					other ~= nil
					and not other.broken
					and otherId ~= partId
					and structureKeyOfSpec(other.spec) ~= primaryStructure
					and (
						other.spec.kind == "wall"
						or other.spec.kind == "support"
						or other.spec.kind == "roof"
					)
				then
					local d = dist3(other.spec.position, target.spec.position)
					if d <= bestDominoDist then
						bestDominoDist = d
						bestDominoId = otherId
					end
				end
			end
			if bestDominoId ~= nil then
				local bp = runtime.parts[bestDominoId :: string]
				if bp ~= nil then
					-- FP5 item 51: the falling tower slams its neighbour:
					-- victim pays DOMINO x1.25 and charges zero hull (hull
					-- is only ever charged on the primary impact above).
					breakPart(bp, bestDominoId :: string, balance.DESTRUCT.DOMINO_MULT)
					table.insert(dominoVictimIds, bestDominoId :: string)
				end
			end
		end
		-- FP5 item 54: SHRAPNEL SPLASH pre-cracks the building up to
		-- 40 studs ahead (-Z) of a heavy stone/steel break.
		if
			(target.spec.materialId == "stone" or target.spec.materialId == "steel")
			and stats.massClass >= balance.DESTRUCT.SHRAPNEL_MIN_MASS_CLASS
		then
			local bestId: string? = nil
			local bestAhead = math.huge
			for _, otherId in runtime.partOrder do
				local other = runtime.parts[otherId]
				if
					other ~= nil
					and not other.broken
					and otherId ~= partId
					and structureKeyOfSpec(other.spec) ~= primaryStructure
				then
					local ahead = target.spec.position[3] - other.spec.position[3]
					local dx = other.spec.position[1] - target.spec.position[1]
					local dy = other.spec.position[2] - target.spec.position[2]
					local lateral = math.sqrt(dx * dx + dy * dy)
					if
						DestructionPhysics.shrapnelEligible(
							stats.massClass,
							ahead,
							lateral,
							stats.shrapnelRangeMult
						) and ahead < bestAhead
					then
						bestAhead = ahead
						bestId = otherId
					end
				end
			end
			if bestId ~= nil then
				local bp = runtime.parts[bestId :: string]
				local ratioLine = bp ~= nil
					and bp.health > bp.spec.maxHealth * balance.DESTRUCT.SHRAPNEL_HEALTH_RATIO
				if bp ~= nil and ratioLine then
					bp.health = math.max(
						1,
						math.floor(bp.spec.maxHealth * balance.DESTRUCT.SHRAPNEL_HEALTH_RATIO)
					)
					bp.crackState = 1
					table.insert(crackedChanges, { partId = bestId :: string, crackState = 1 })
					table.insert(shrapnelCrackedIds, bestId :: string)
				end
			end
		end
	end

	-- FP5 item 74: Structure Cleared! tallies after all breaks resolve.
	local structureClearedCount = 0
	local structureClearedBonusRubble = 0
	for unitKey in touchedStructures do
		if
			not clearedAwarded[unitKey]
			and (structurePartCounts[unitKey] or 0) >= 3
			and DestructionPhysics.structureCleared(
				massBroken[unitKey] or 0,
				massTotals[unitKey] or 0
			)
		then
			clearedAwarded[unitKey] = true
			structureClearedCount += 1
			structureClearedBonusRubble += balance.DESTRUCT.STRUCTURE_CLEARED_BONUS_RUBBLE
		end
	end
	local usedKeystoneCollapse = target.spec.isKeystone == true and #cascadeBrokenIds >= 3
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
		dominoVictimIds = dominoVictimIds,
		usedDomino = #dominoVictimIds > 0,
		cascadeBrokenIds = cascadeBrokenIds,
		usedKeystoneCollapse = usedKeystoneCollapse,
		shrapnelCrackedIds = shrapnelCrackedIds,
		usedShrapnel = #shrapnelCrackedIds > 0,
		waterBurst = waterBurst,
		vaultBurst = vaultBurst,
		usedImpactCooldown = usedImpactCooldown,
		safeGlancePropane = safeGlancePropane,
		steelSpark = steelSparkDeflect,
		structureId = primaryStructure,
		structureClearedCount = structureClearedCount,
		structureClearedBonusRubble = structureClearedBonusRubble,
		craneLoadDropped = craneLoadDropped,
		propaneChainCount = explosivesBrokenCount,
		usedCorePierce = usedCorePierce,
	}
end

return DamageModel
