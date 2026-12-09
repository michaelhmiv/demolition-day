--!nonstrict

local DamageModel = require("../src/shared/DamageModel")
local HitDetection = require("../src/shared/HitDetection")
local TrackSystem = require("../src/shared/TrackSystem")

return {
	{
		name = "resting contact (impulse <= threshold) deals zero damage and zero hull cost",
		run = function()
			local stats = TrackSystem.computeStats(TrackSystem.defaultLevels())
			assert(
				DamageModel.computeDirectDamage("glass", 4, stats.massClass) == 0,
				"glass threshold"
			)
			assert(
				DamageModel.computeDirectDamage("wood", 14, stats.massClass) == 0,
				"wood threshold"
			)
			local hullCost = DamageModel.computeHullCost("wood", 14, stats, false, false)
			assert(hullCost == 0, "resting contact must cost 0 hull")
		end,
	},
	{
		name = "crack states transition at 66% and 33% health",
		run = function()
			assert(DamageModel.computeCrackState(100, 100) == 0, "100% -> 0")
			assert(DamageModel.computeCrackState(66, 100) == 1, "66% -> 1")
			assert(DamageModel.computeCrackState(33, 100) == 2, "33% -> 2")
			assert(DamageModel.computeCrackState(0, 100) == 3, "0% -> 3")
		end,
	},
	{
		name = "glass shatters cleanly and Ablative Plating negates first stone hull cost",
		run = function()
			local levels = TrackSystem.defaultLevels()
			levels.max_integrity = 8 -- FP4 row 32: unlocks hull_ablative at hull sum 8
			levels.mass_class = 5 -- massClass = 2.1 >= stone minMassClass (2) at 20-level depth
			local stats = TrackSystem.computeStats(levels)
			local gEval = DamageModel.evaluateReaction("glass", 22, 22, 20, stats, false, true)
			assert(gEval.reaction == "shatter" and gEval.remainingHealth == 0, "glass must shatter")

			local sEval = DamageModel.evaluateReaction("stone", 165, 165, 90, stats, false, true)
			assert(
				sEval.usedAblative == true and sEval.hullCost == 0,
				"Ablative must negate first stone hull cost"
			)
			local sEval2 = DamageModel.evaluateReaction("stone", 165, 165, 90, stats, false, false)
			assert(sEval2.hullCost > 0, "subsequent stone hit must cost hull")
		end,
	},
	{
		name = "swept hit detection catches fast rocket against thin 2-stud glass panel",
		run = function()
			local boxes = {
				{
					id = "thin_glass",
					center = { 0, 20, -50 },
					size = { 12, 10, 2 },
					materialId = "glass",
				},
			}
			local hits = HitDetection.sweepField({ 0, 20, -40 }, { 0, 20, -65 }, 2.0, boxes)
			assert(
				#hits == 1 and hits[1].id == "thin_glass",
				"fast rocket must not tunnel through thin glass"
			)
		end,
	},
}
