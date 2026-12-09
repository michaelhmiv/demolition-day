--!nonstrict
--[[
	v2.3 Fix Pass 3 Regression Assertions (Rows 247 & 248):
	(a) Contracts increment on tanker, core, and propane kills.
	(b) Hull takes net damage on heavy stone impacts at 3,000m even with maxed Nano-Hull Patch.
	(c) 5X CHAIN! resets to 1x after >3s of no impacts.
	(d) BUY MAX never hits rate_limited.
]]

local balance = require("../src/shared/balance")
local DamageModel = require("../src/shared/DamageModel")
local GameCore = require("../src/shared/GameCore")
local MetaSystem = require("../src/shared/MetaSystem")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

local function assertTrue(cond: boolean, msg: string)
	if not cond then
		error("v23_regression FAIL: " .. msg)
	end
end

return {
	{
		name = "v2.3 Row 247a: Contracts increment on tanker, core, and propane kills",
		run = function()
			local profile = ProfileCore.defaultData()
			profile.ActiveContracts = {
				{
					id = "t_tanker",
					kind = "tankers",
					title = "Pop 3 Fuel Tankers",
					target = 3,
					progress = 0,
					rewardRubble = 150,
					completed = false,
				},
				{
					id = "t_core",
					kind = "cores",
					title = "Destroy 2 Cores",
					target = 2,
					progress = 0,
					rewardRubble = 200,
					completed = false,
				},
				{
					id = "t_propane",
					kind = "explosives",
					title = "Detonate 4 Propane Barrels",
					target = 4,
					progress = 0,
					rewardRubble = 180,
					completed = false,
				},
			}

			local completed = MetaSystem.applyRunToContracts(profile, {
				distance = 1200,
				maxChainMultiplier = 3,
				coresDestroyed = 1,
				tankersDestroyed = 2,
				explosivesDetonated = 3,
				glassShattered = 5,
				woodShattered = 2,
				stoneShattered = 1,
				updraftsUsed = 1,
				endReason = "fuel",
				baseRubble = 400,
				finalRubble = 400,
				isNewPB = false,
				isCotD = false,
				cotdRank = nil,
				rubbleBySource = {},
				offer2xThisRun = false,
				pbDistanceDelta = 0,
			})
			assertTrue(#completed == 0, "none should complete yet")
			assertTrue(
				profile.ActiveContracts[1].progress == 2,
				"tanker contract did not increment"
			)
			assertTrue(profile.ActiveContracts[2].progress == 1, "core contract did not increment")
			assertTrue(
				profile.ActiveContracts[3].progress == 3,
				"propane/explosives contract did not increment"
			)
		end,
	},
	{
		name = "v2.3 Row 247b: Maxed hull + Nano-Hull Patch still takes net stone damage at 3,000m",
		run = function()
			local levels = TrackSystem.defaultLevels()
			for lineId, def in balance.TRACK_LINES do
				levels[lineId] = def.maxLevel
			end
			local stats = TrackSystem.computeStats(levels)
			local hullCost, _, _ =
				DamageModel.computeImpactIntegrityCost("stone", stats, false, false, 3000)
			assertTrue(
				hullCost >= 30,
				string.format("expected heavy stone hull cost >= 30 at 3,000m, got %.2f", hullCost)
			)
			assertTrue(
				stats.integrityRegenPerSec < 1.0,
				string.format(
					"expected nerfed Nano-Hull regen < 1.0 HP/s, got %.2f",
					stats.integrityRegenPerSec
				)
			)
		end,
	},
	{
		name = "v2.3 Row 247c: 5X CHAIN! resets to 1x after >3s of no impacts",
		run = function()
			local levels = TrackSystem.defaultLevels()
			local run = RunCore.createRun(1, 1, 9001, levels, 0, false, false, nil)
			run.chainHits = 9
			run.chainMultiplier = 5
			run.lastHitTime = run.elapsed

			for _ = 1, 35 do
				RunCore.step(run, { steerX = 0, steerY = 0, throttle = 1, airBrake = false }, 0.1)
			end
			assertTrue(
				run.chainMultiplier == 1 and run.chainHits == 0,
				string.format(
					"expected chain reset to 1x after >3s, got %dx (hits=%d)",
					run.chainMultiplier,
					run.chainHits
				)
			)
		end,
	},
	{
		name = "v2.3 Row 247d: BUY MAX upgrades multiple levels atomically without rate_limited",
		run = function()
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			profile.Rubble = 100000
			GameCore.addPlayer(core, 7777, "BuyMaxPilot", profile)

			local ok, reason, info = GameCore.handleUpgradeLine(
				core,
				7777,
				{ lineId = "tank_capacity", buyMax = true },
				10.0
			)
			assertTrue(ok, "BUY MAX failed: " .. tostring(reason))
			assertTrue(reason ~= "rate_limited", "BUY MAX must never hit rate_limited")
			assertTrue(
				info ~= nil and (info.levelsBought or 0) >= 3,
				"BUY MAX should buy multiple levels in one request"
			)
			assertTrue(
				profile.TrackLevels.tank_capacity >= 3,
				"tank_capacity level did not advance"
			)
		end,
	},
}
