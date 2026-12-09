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
					metric = "tankers_destroyed",
					title = "Pop 3 Fuel Tankers",
					target = 3,
					progress = 0,
					rewardRubble = 150,
				},
				{
					id = "t_core",
					metric = "cores_destroyed",
					title = "Destroy 2 Cores",
					target = 2,
					progress = 0,
					rewardRubble = 200,
				},
				{
					id = "t_propane",
					metric = "explosives_detonated",
					title = "Detonate 4 Propane Barrels",
					target = 4,
					progress = 0,
					rewardRubble = 180,
				},
			}

			local completed = MetaSystem.applyRunToContracts(profile, {
				runId = 1,
				seed = 9001,
				endReason = "fuel",
				distance = 1200,
				elapsed = 35,
				damageDealt = 600,
				bankedScorePickups = 0,
				maxChainMultiplier = 3,
				partsBroken = 14,
				glassBroken = 5,
				woodBroken = 2,
				stoneBroken = 1,
				steelBroken = 0,
				coresDestroyed = 1,
				explosivesDetonated = 3,
				tankersDestroyed = 2,
				depotsDestroyed = 0,
				updraftsUsed = 1,
				pickupsCollected = 0,
				tankerDropsCollected = 0,
				bestSingleStructurePayout = 120,
				baseRubble = 400,
				finalRubble = 400,
				usedEmergencyRefuel = false,
				nonQualifying = false,
				isCotD = false,
				isFirstRun = false,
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
			for _, line in balance.UPGRADE_LINES do
				levels[line.id] = line.maxLevel
			end
			local stats = TrackSystem.computeStats(levels)
			local stoneImpulse = stats.massClass * math.max(15, stats.cruiseSpeed) * 0.52
			local hullCost =
				DamageModel.computeHullCost("stone", stoneImpulse, stats, false, false, 3000)
			assertTrue(
				hullCost >= 30,
				string.format("expected heavy stone hull cost >= 30 at 3,000m, got %.2f", hullCost)
			)
			assertTrue(
				stats.hullRegenPerSec < 1.0,
				string.format(
					"expected nerfed Nano-Hull regen < 1.0 HP/s, got %.2f",
					stats.hullRegenPerSec
				)
			)
		end,
	},
	{
		name = "v2.3 Row 247c: 5X CHAIN! resets to 1x after >3s of no impacts",
		run = function()
			local levels = TrackSystem.defaultLevels()
			local run = RunCore.createRun(1, 9001, levels, false, false)
			run.pos[2] = 60
			run.chainHits = 9
			run.chainMultiplier = 5
			run.lastHitTime = run.elapsed

			for _ = 1, 35 do
				RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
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
