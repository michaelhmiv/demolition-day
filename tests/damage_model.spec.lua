--!nonstrict
--[[
	DamageModel & HitDetection spec — verifies:
	- per-material damage-threshold table (glass, wood, stone, steel)
	- resting contact = 0 and "deflect" reaction
	- glass brittle immediate shatter on low-impulse hit
	- wood crack -> break progression
	- stone/steel massClass gating & resistance ("deflect", zero damage)
	- load-bearing support collapse cascade
	- swept sphere-vs-AABB hit detection (no tunneling through 2-stud glass panels,
	  no edge misses on wide panels, collision group filtering, velocity deflection)
]]

local BalanceConfig = require("../src/shared/BalanceConfig")
local DamageModel = require("../src/shared/DamageModel")
local FieldGenerator = require("../src/shared/FieldGenerator")
local HitDetection = require("../src/shared/HitDetection")

return {
	{
		name = "damage: threshold table per material (resting contact = 0, above threshold > 0)",
		run = function()
			local tableCases = {
				{ mat = "glass", tier = 1 },
				{ mat = "wood", tier = 1 },
				{ mat = "stone", tier = 3 },
				{ mat = "steel", tier = 5 },
			}
			for _, tc in tableCases do
				local def = BalanceConfig.MATERIALS[tc.mat]
				assert(def ~= nil, "missing material def: " .. tc.mat)
				assert(
					DamageModel.computeDirectDamage(tc.mat, 0, tc.tier) == 0,
					tc.mat .. ": 0 impulse must deal 0"
				)
				assert(
					DamageModel.computeDirectDamage(tc.mat, def.impulseThreshold, tc.tier) == 0,
					tc.mat .. ": impulse at threshold must deal 0 (resting contact)"
				)
				assert(
					DamageModel.computeDirectDamage(tc.mat, def.impulseThreshold + 1, tc.tier) > 0,
					tc.mat .. ": impulse above threshold must deal > 0"
				)
				local deflectEval = DamageModel.evaluateReaction(
					tc.mat,
					def.baseHealth,
					def.baseHealth,
					def.impulseThreshold,
					tc.tier
				)
				assert(
					deflectEval.reaction == "deflect" and deflectEval.damage == 0,
					tc.mat .. ": at-threshold contact must evaluate to deflect"
				)
			end
		end,
	},
	{
		name = "damage: glass shatters immediately at low impulse, wood cracks then breaks",
		run = function()
			-- Glass shatters in one hit even on a light Pebble impact (impulse = 8 > 4)
			local glassEval = DamageModel.evaluateReaction("glass", 25, 25, 8, 1)
			assert(glassEval.reaction == "shatter", "glass must shatter immediately")
			assert(glassEval.remainingHealth == 0, "shattered glass must have 0 health")
			assert(glassEval.newCrackState == 3, "shattered glass must reach crackState 3")

			-- Wood cracks on a moderate hit (impulse = 36 -> 22 dmg on 58 HP -> 36/58 = 62% -> crack 1)
			local woodCrack = DamageModel.evaluateReaction("wood", 58, 58, 36, 1)
			assert(woodCrack.reaction == "crack", "moderate hit should crack wood, not break")
			assert(woodCrack.newCrackState == 1, "wood at ~62% HP should be light crack (1)")

			-- Second hit on cracked wood breaks it cleanly
			local woodBreak =
				DamageModel.evaluateReaction("wood", woodCrack.remainingHealth, 58, 60, 1)
			assert(woodBreak.reaction == "break", "follow-up hit should break wood")
			assert(woodBreak.remainingHealth == 0, "broken wood must have 0 health")
		end,
	},
	{
		name = "damage: stats gate content — Pebble/Rock deflect off Stone and Steel",
		run = function()
			assert(
				DamageModel.computeDirectDamage("stone", 9999, 1) == 0,
				"Pebble (class 1) must never damage Stone (class 3)"
			)
			assert(
				DamageModel.computeDirectDamage("stone", 9999, 2) == 0,
				"Rock (class 2) must never damage Stone (class 3)"
			)
			assert(
				DamageModel.computeDirectDamage("steel", 9999, 1) == 0,
				"Pebble (class 1) must never damage Steel (class 5)"
			)
			local stoneResist = DamageModel.evaluateReaction("stone", 210, 210, 500, 1)
			assert(
				stoneResist.reaction == "deflect" and stoneResist.damage == 0,
				"Pebble hitting stone must evaluate to deflect with 0 damage"
			)
			assert(
				DamageModel.computeDirectDamage("stone", 500, 3) > 0,
				"Boulder (class 3) should damage Stone"
			)
			assert(
				DamageModel.computeDirectDamage("steel", 800, 5) > 0,
				"Iron Ball (class 5) should damage Steel"
			)
		end,
	},
	{
		name = "damage: crack states transition at 66% and 33% health",
		run = function()
			assert(DamageModel.computeCrackState(100, 100) == 0, "100% is intact")
			assert(DamageModel.computeCrackState(70, 100) == 0, "70% is intact")
			assert(DamageModel.computeCrackState(66, 100) == 1, "66% is light crack")
			assert(DamageModel.computeCrackState(33, 100) == 2, "33% is heavy crack")
			assert(DamageModel.computeCrackState(0, 100) == 3, "0% is broken")
		end,
	},
	{
		name = "damage: first-shot Pebble killing main support collapses the tutorial house",
		run = function()
			local plan = FieldGenerator.generate(1001, "suburbia", 1, 1, true, false)
			local runtime = DamageModel.createRuntimeState(
				plan.seed,
				plan.districtId,
				plan.isLandmark,
				plan.parts
			)
			local outcome = DamageModel.applyImpact(runtime, "tut_support_main", 65, 1, 100)
			assert(#outcome.newlyBrokenIds >= 4, "killing main support must collapse walls + roof")
			assert(outcome.destructionPercent >= 60, "tutorial collapse should exceed 60% field")
		end,
	},
	{
		name = "damage: client impulse above server maxAllowedImpulse is clamped",
		run = function()
			local plan = FieldGenerator.generate(2026, "suburbia", 1, 1, false, false)
			local runtime = DamageModel.createRuntimeState(
				plan.seed,
				plan.districtId,
				plan.isLandmark,
				plan.parts
			)
			local targetId = plan.partCount > 0 and plan.parts[1].id or ""
			-- Clamping to 3 (below even glass threshold 4) means forged 999999 impulse deals 0
			local outcome = DamageModel.applyImpact(runtime, targetId, 999999, 1, 3)
			assert(outcome.appliedDamage == 0, "forged impulse above cap must be clamped")
			assert(outcome.reaction == "deflect", "clamped zero-damage hit must deflect")
		end,
	},
	{
		name = "hit_detection: fast projectile never tunnels through thin 2-stud glass panel or misses wide edges",
		run = function()
			local glassWall = {
				id = "glass_front",
				center = { 0, 5, -200 },
				size = { 10, 8, 2 },
				materialId = "glass",
				collisionGroup = BalanceConfig.COLLISION_GROUPS.STRUCTURE,
			}
			-- High-speed single-frame step (20 studs in one frame, skipping right over z=-200)
			local centerHits = HitDetection.sweepField({ 0, 5, -190 }, { 0, 5, -210 }, 1.2, {
				glassWall,
			})
			assert(#centerHits == 1, "swept spherecast must catch fast shot through 2-stud glass")
			assert(centerHits[1].id == "glass_front", "must identify glass_front")
			assert(centerHits[1].normal[3] > 0.9, "entry normal should point +Z toward shooter")

			-- Off-center edge shot (x = 4.6 on a 10-stud-wide panel: old center-dist missed this!)
			local edgeHits = HitDetection.sweepField({ 4.6, 8.2, -195 }, { 4.6, 8.2, -205 }, 1.2, {
				glassWall,
			})
			assert(#edgeHits == 1, "swept sphere-AABB must catch off-center edge hit on glass wall")
		end,
	},
	{
		name = "hit_detection: deflect/crack reverses velocity; shatter/break punches through; Debris ignored",
		run = function()
			-- Shatter keeps moving downrange (-Z) with damping
			local afterShatter = HitDetection.resolveVelocity(
				{ 0, 0, -60 },
				{ 0, 0, 1 },
				"shatter",
				"glass"
			)
			assert(
				afterShatter[3] < -40,
				"shattering glass should let projectile punch through downrange"
			)

			-- Deflect off stone bounces back (+Z) instead of passing through
			local afterDeflect = HitDetection.resolveVelocity(
				{ 0, 0, -60 },
				{ 0, 0, 1 },
				"deflect",
				"stone"
			)
			assert(
				afterDeflect[3] > 0,
				"deflected shot off stone must bounce back (+Z), never pass through"
			)

			-- Collision group matrix: Structure collides with Projectile, Debris does not
			assert(
				BalanceConfig.groupsCollide(
					BalanceConfig.COLLISION_GROUPS.PROJECTILE,
					BalanceConfig.COLLISION_GROUPS.STRUCTURE
				),
				"Projectile must collide with Structure"
			)
			assert(
				not BalanceConfig.groupsCollide(
					BalanceConfig.COLLISION_GROUPS.PROJECTILE,
					BalanceConfig.COLLISION_GROUPS.DEBRIS
				),
				"Projectile must not snag on Debris"
			)
			local debrisHits = HitDetection.sweepField({ 0, 5, -190 }, { 0, 5, -210 }, 1.2, {
				{
					id = "broken_debris",
					center = { 0, 5, -200 },
					size = { 10, 8, 2 },
					materialId = "glass",
					collisionGroup = BalanceConfig.COLLISION_GROUPS.DEBRIS,
				},
			})
			assert(#debrisHits == 0, "Debris group must be ignored by Projectile sweep")
		end,
	},
}
