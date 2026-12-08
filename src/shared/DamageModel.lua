--!strict
--[[
	DamageModel — pure server-authoritative destruction & collapse model.

	Implements BRIEF §6.5, §6.6, §7.2, §7.5:
	- Resting contact (impulse <= material threshold) deals ZERO damage.
	- Stats gate content: a projectile whose massClass < material.minMassClass
	  cannot damage that material, regardless of aim or velocity.
	- Crack states transition cleanly at 66% (crackState=1) and 33% (crackState=2),
	  and 0% (broken, crackState=3).
	- Load-bearing support removal cascades collapse damage to supported parts
	  above it, rewarding aim on weak points (Angry Birds lesson).
]]

local BalanceConfig = require("./BalanceConfig")

local DamageModel = {}

export type FieldPartSpec = {
	id: string,
	kind: string, -- "support" | "wall" | "roof" | "prop"
	materialId: string,
	maxHealth: number,
	baseRubble: number,
	isLoadBearing: boolean,
	supportedBy: { string }, -- part IDs supporting this part
	position: { number }, -- { x, y, z } relative to field origin
	size: { number }, -- { sx, sy, sz }
	debrisLifetime: number,
	unanchorBatch: number,
}

export type PartRuntimeState = {
	spec: FieldPartSpec,
	health: number,
	crackState: number, -- 0 = intact, 1 = light crack (<=66%), 2 = heavy crack (<=33%), 3 = broken
	broken: boolean,
}

export type FieldRuntimeState = {
	seed: number,
	districtId: string,
	isLandmark: boolean,
	totalBaseRubble: number,
	totalMaxHealth: number,
	parts: { [string]: PartRuntimeState },
	partOrder: { string },
	brokenCount: number,
	brokenBaseRubble: number,
}

export type ImpactEvent = {
	partId: string,
	impulse: number,
}

export type ReactionKind = "shatter" | "break" | "crack" | "deflect"

export type ReactionEvaluation = {
	reaction: ReactionKind,
	damage: number,
	remainingHealth: number,
	newCrackState: number,
}

export type ImpactOutcome = {
	appliedDamage: number,
	reaction: ReactionKind,
	materialId: string,
	remainingHealth: number,
	newlyBrokenIds: { string },
	crackedChanges: { { partId: string, crackState: number } },
	baseRubbleEarned: number,
	destructionPercent: number,
}

function DamageModel.computeCrackState(health: number, maxHealth: number): number
	if maxHealth <= 0 or health <= 0 then
		return 3
	end
	local ratio = health / maxHealth
	if ratio <= BalanceConfig.CRACK_THRESHOLD_HEAVY then
		return 2
	elseif ratio <= BalanceConfig.CRACK_THRESHOLD_LIGHT then
		return 1
	end
	return 0
end

function DamageModel.createRuntimeState(
	seed: number,
	districtId: string,
	isLandmark: boolean,
	specs: { FieldPartSpec }
): FieldRuntimeState
	local parts: { [string]: PartRuntimeState } = {}
	local partOrder: { string } = {}
	local totalBaseRubble = 0
	local totalMaxHealth = 0

	for _, spec in specs do
		parts[spec.id] = {
			spec = spec,
			health = spec.maxHealth,
			crackState = 0,
			broken = false,
		}
		table.insert(partOrder, spec.id)
		totalBaseRubble += spec.baseRubble
		totalMaxHealth += spec.maxHealth
	end

	return {
		seed = seed,
		districtId = districtId,
		isLandmark = isLandmark,
		totalBaseRubble = totalBaseRubble,
		totalMaxHealth = totalMaxHealth,
		parts = parts,
		partOrder = partOrder,
		brokenCount = 0,
		brokenBaseRubble = 0,
	}
end

-- Computes direct damage from a single collision impulse.
-- Returns 0 if impulse is below material threshold (resting contact) OR
-- if projectile massClass is below material.minMassClass (stats gate content).
function DamageModel.computeDirectDamage(
	materialId: string,
	impulse: number,
	projectileTier: number
): number
	if type(impulse) ~= "number" or impulse ~= impulse or impulse == math.huge or impulse <= 0 then
		return 0
	end
	local mat = BalanceConfig.MATERIALS[materialId]
	if mat == nil then
		return 0
	end
	local proj = BalanceConfig.getProjectile(projectileTier)
	-- Stats gate content (BRIEF §6.5, §7.5)
	if proj.massClass < mat.minMassClass then
		return 0
	end
	-- Resting contact pays nothing (BRIEF §6.6)
	if impulse <= mat.impulseThreshold then
		return 0
	end
	local excess = impulse - mat.impulseThreshold
	local classBonus = 1 + (proj.massClass - mat.minMassClass) * 0.25
	local rawDamage = excess * classBonus
	-- Brittle materials (glass) shatter cleanly on any valid hit above threshold
	if mat.brittleShatter then
		return math.max(rawDamage, mat.baseHealth * 2)
	end
	return rawDamage
end

-- Pure reaction evaluator shared by server damage application and client hit feedback.
-- Returns "shatter" (glass immediate break), "break" (health -> 0), "crack" (damaged
-- but still standing), or "deflect" (zero damage: tier too low or impulse <= threshold).
function DamageModel.evaluateReaction(
	materialId: string,
	currentHealth: number,
	maxHealth: number,
	impulse: number,
	projectileTier: number
): ReactionEvaluation
	local mat = BalanceConfig.MATERIALS[materialId]
	local dmg = DamageModel.computeDirectDamage(materialId, impulse, projectileTier)
	if mat == nil or dmg <= 0 then
		return {
			reaction = "deflect",
			damage = 0,
			remainingHealth = currentHealth,
			newCrackState = DamageModel.computeCrackState(currentHealth, maxHealth),
		}
	end
	-- Brittle materials (glass) always shatter completely on a valid hit
	if mat.brittleShatter then
		return {
			reaction = "shatter",
			damage = math.max(dmg, currentHealth),
			remainingHealth = 0,
			newCrackState = 3,
		}
	end
	local remaining = math.max(0, currentHealth - dmg)
	local crack = DamageModel.computeCrackState(remaining, maxHealth)
	local reaction: ReactionKind = if remaining <= 0 then "break" else "crack"
	return {
		reaction = reaction,
		damage = dmg,
		remainingHealth = remaining,
		newCrackState = crack,
	}
end

local function isSupportBroken(runtime: FieldRuntimeState, partState: PartRuntimeState): boolean
	local deps = partState.spec.supportedBy
	if #deps == 0 then
		return false
	end
	for _, depId in deps do
		local dep = runtime.parts[depId]
		if dep ~= nil and not dep.broken then
			return false
		end
	end
	return true
end

function DamageModel.getDestructionPercent(runtime: FieldRuntimeState): number
	local total = #runtime.partOrder
	if total == 0 then
		return 0
	end
	return math.floor((runtime.brokenCount / total) * 1000 + 0.5) / 10
end

-- Applies a single impact (clamped to server max impulse) and resolves
-- cascading structural collapse when load-bearing supports fail.
function DamageModel.applyImpact(
	runtime: FieldRuntimeState,
	partId: string,
	rawImpulse: number,
	projectileTier: number,
	maxAllowedImpulse: number
): ImpactOutcome
	local newlyBrokenIds: { string } = {}
	local crackedChanges: { { partId: string, crackState: number } } = {}
	local baseRubbleEarned = 0
	local appliedDamage = 0

	local target = runtime.parts[partId]
	if target == nil or target.broken then
		return {
			appliedDamage = 0,
			reaction = "deflect",
			materialId = if target ~= nil then target.spec.materialId else "",
			remainingHealth = 0,
			newlyBrokenIds = newlyBrokenIds,
			crackedChanges = crackedChanges,
			baseRubbleEarned = 0,
			destructionPercent = DamageModel.getDestructionPercent(runtime),
		}
	end

	-- Clamp client-reported impulse to server-computed maximum (BRIEF §7.2)
	local safeImpulse = if type(rawImpulse) == "number"
			and rawImpulse == rawImpulse
			and rawImpulse ~= math.huge
			and rawImpulse > 0
		then math.min(rawImpulse, maxAllowedImpulse)
		else 0

	local eval = DamageModel.evaluateReaction(
		target.spec.materialId,
		target.health,
		target.spec.maxHealth,
		safeImpulse,
		projectileTier
	)
	if eval.damage <= 0 then
		return {
			appliedDamage = 0,
			reaction = "deflect",
			materialId = target.spec.materialId,
			remainingHealth = target.health,
			newlyBrokenIds = newlyBrokenIds,
			crackedChanges = crackedChanges,
			baseRubbleEarned = 0,
			destructionPercent = DamageModel.getDestructionPercent(runtime),
		}
	end

	appliedDamage = eval.damage
	target.health = eval.remainingHealth
	local newCrack = eval.newCrackState
	if newCrack ~= target.crackState then
		target.crackState = newCrack
		table.insert(crackedChanges, { partId = partId, crackState = newCrack })
	end

	if target.health <= 0 then
		target.broken = true
		runtime.brokenCount += 1
		runtime.brokenBaseRubble += target.spec.baseRubble
		baseRubbleEarned += target.spec.baseRubble
		table.insert(newlyBrokenIds, partId)

		-- Cascade structural collapse: any part whose supports are all broken collapses!
		local changed = true
		while changed do
			changed = false
			for _, id in runtime.partOrder do
				local other = runtime.parts[id]
				if other ~= nil and not other.broken and isSupportBroken(runtime, other) then
					other.health = 0
					other.crackState = 3
					other.broken = true
					runtime.brokenCount += 1
					runtime.brokenBaseRubble += other.spec.baseRubble
					baseRubbleEarned += other.spec.baseRubble
					table.insert(newlyBrokenIds, id)
					table.insert(crackedChanges, { partId = id, crackState = 3 })
					changed = true
				end
			end
		end
	end

	return {
		appliedDamage = appliedDamage,
		reaction = eval.reaction,
		materialId = target.spec.materialId,
		remainingHealth = target.health,
		newlyBrokenIds = newlyBrokenIds,
		crackedChanges = crackedChanges,
		baseRubbleEarned = baseRubbleEarned,
		destructionPercent = DamageModel.getDestructionPercent(runtime),
	}
end

-- Applies a batch of simulated or reported impacts in order.
function DamageModel.applyImpactBatch(
	runtime: FieldRuntimeState,
	impacts: { ImpactEvent },
	projectileTier: number,
	maxAllowedImpulse: number
): ImpactOutcome
	local totalDamage = 0
	local allBroken: { string } = {}
	local allCracks: { { partId: string, crackState: number } } = {}
	local totalRubble = 0
	local lastReaction: ReactionKind = "deflect"
	local lastMaterialId = ""
	local lastRemainingHealth = 0

	for _, ev in impacts do
		local outcome = DamageModel.applyImpact(
			runtime,
			ev.partId,
			ev.impulse,
			projectileTier,
			maxAllowedImpulse
		)
		totalDamage += outcome.appliedDamage
		totalRubble += outcome.baseRubbleEarned
		lastReaction = outcome.reaction
		lastMaterialId = outcome.materialId
		lastRemainingHealth = outcome.remainingHealth
		for _, id in outcome.newlyBrokenIds do
			table.insert(allBroken, id)
		end
		for _, c in outcome.crackedChanges do
			table.insert(allCracks, c)
		end
	end

	return {
		appliedDamage = totalDamage,
		reaction = lastReaction,
		materialId = lastMaterialId,
		remainingHealth = lastRemainingHealth,
		newlyBrokenIds = allBroken,
		crackedChanges = allCracks,
		baseRubbleEarned = totalRubble,
		destructionPercent = DamageModel.getDestructionPercent(runtime),
	}
end

return DamageModel
