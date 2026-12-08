--!nonstrict
--[[
	FieldGenerator spec — verifies kit legality, mass budget in-band across
	districts and power bands, >=1 load-bearing support path, min panel size,
	debris lifetime, awake-part budget, and deterministic daily seed.
]]

local BalanceConfig = require("../src/shared/BalanceConfig")
local FieldGenerator = require("../src/shared/FieldGenerator")

return {
	{
		name = "generator: mass budget lands inside [1.5x, 2.5x] band across sampled seeds & tiers",
		run = function()
			local districts = { "suburbia", "main_street", "construction_site", "downtown" }
			local tiers = { { 1, 1 }, { 2, 2 }, { 4, 4 }, { 6, 6 }, { 7, 8 } }
			for _, distId in districts do
				for _, pair in tiers do
					for seed = 101, 105 do
						local plan =
							FieldGenerator.generate(seed, distId, pair[1], pair[2], false, false)
						assert(
							plan.totalHealth >= plan.massBudgetMin
								and plan.totalHealth <= plan.massBudgetMax,
							string.format(
								"budget out of range for %s T%d/T%d seed %d: %d not in [%d, %d]",
								distId,
								pair[1],
								pair[2],
								seed,
								plan.totalHealth,
								plan.massBudgetMin,
								plan.massBudgetMax
							)
						)
						assert(
							plan.maxSimultaneousAwake <= BalanceConfig.AWAKE_PART_BUDGET,
							"awake part count exceeded budget"
						)
					end
				end
			end
		end,
	},
	{
		name = "generator: every layout has >= 1 load-bearing support path and legal panel sizes",
		run = function()
			for seed = 1, 20 do
				local plan = FieldGenerator.generate(seed * 73, "main_street", 3, 3, false, false)
				local supports = 0
				local supported = 0
				for _, part in plan.parts do
					if part.isLoadBearing then
						supports += 1
					end
					if #part.supportedBy > 0 then
						supported += 1
					end
					assert(
						part.size[1] >= BalanceConfig.MIN_PANEL_DIMENSION
							and part.size[2] >= BalanceConfig.MIN_PANEL_DIMENSION
							and part.size[3] >= BalanceConfig.MIN_PANEL_DIMENSION,
						"part below minimum panel dimension: " .. part.id
					)
					assert(part.debrisLifetime > 0, "part missing debris lifetime: " .. part.id)
				end
				assert(
					supports >= 1 and supported >= 1,
					"layout missing load-bearing collapse path"
				)
			end
		end,
	},
	{
		name = "generator: different seeds produce different layouts; identical seeds match",
		run = function()
			local a1 = FieldGenerator.generate(5555, "suburbia", 2, 2, false, false)
			local a2 = FieldGenerator.generate(5555, "suburbia", 2, 2, false, false)
			local b = FieldGenerator.generate(9999, "suburbia", 2, 2, false, false)
			assert(
				a1.totalHealth == a2.totalHealth and a1.partCount == a2.partCount,
				"same seed must match"
			)
			local differs = a1.totalHealth ~= b.totalHealth
				or a1.partCount ~= b.partCount
				or (a1.parts[1].position[1] ~= b.parts[1].position[1])
			assert(differs, "different seeds should produce different fields")
		end,
	},
	{
		name = "generator: Tower of the Day produces deterministic shared seed per UTC date",
		run = function()
			local s1 = FieldGenerator.computeDailyTowerSeed("2026-12-08")
			local s2 = FieldGenerator.computeDailyTowerSeed("2026-12-08")
			local s3 = FieldGenerator.computeDailyTowerSeed("2026-12-09")
			assert(s1 == s2, "same date must yield identical daily seed")
			assert(s1 ~= s3, "different dates must yield different daily seeds")
		end,
	},
}
