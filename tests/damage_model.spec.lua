--!nonstrict
--[[
	DamageModel spec — verifies impulse thresholds, resting contact = 0,
	massClass gating (stats gate content), crack states at 66%/33%,
	and load-bearing support collapse cascade.
]]

local DamageModel = require("../src/shared/DamageModel")
local FieldGenerator = require("../src/shared/FieldGenerator")

return {
	{
		name = "damage: resting contact below material threshold deals zero damage",
		run = function()
			assert(DamageModel.computeDirectDamage("glass", 10, 1) == 0, "below glass threshold")
			assert(DamageModel.computeDirectDamage("wood", 24, 1) == 0, "at wood threshold")
			assert(DamageModel.computeDirectDamage("wood", 40, 1) > 0, "above wood threshold")
		end,
	},
	{
		name = "damage: stats gate content — Pebble cannot damage Stone or Steel",
		run = function()
			assert(
				DamageModel.computeDirectDamage("stone", 9999, 1) == 0,
				"Pebble (class 1) must never damage Stone (class 3)"
			)
			assert(
				DamageModel.computeDirectDamage("steel", 9999, 1) == 0,
				"Pebble (class 1) must never damage Steel (class 5)"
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
			-- Clamping to 10 (below wood threshold 24) means forged 999999 impulse deals 0
			local outcome = DamageModel.applyImpact(runtime, targetId, 999999, 1, 10)
			assert(outcome.appliedDamage == 0, "forged impulse above cap must be clamped")
		end,
	},
}
