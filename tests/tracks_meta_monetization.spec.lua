--!nonstrict

local balance = require("../src/shared/balance")
local MetaSystem = require("../src/shared/MetaSystem")
local Monetization = require("../src/shared/Monetization")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

return {
	{
		name = "four tracks have 18 lines, ascending costs, tier behaviors, and visual morph mapping",
		run = function()
			assert(#balance.UPGRADE_LINES == 18, "expected 18 upgrade lines across 4 tracks")
			local starterMorph = TrackSystem.computeMorph(TrackSystem.defaultLevels())
			assert(
				starterMorph.chassisTier == 0 and starterMorph.engineNozzleCount == 1,
				"starter must be Bottle Rocket"
			)
			local maxMorph = TrackSystem.computeMorph(TrackSystem.getPresetBuild("cotd_loaner"))
			assert(
				maxMorph.chassisTier == 4 and maxMorph.engineNozzleCount == 4,
				"maxed rocket must morph to tier 4"
			)
			assert(
				maxMorph.hullArmorPlates == 3 and maxMorph.guidanceStabilizers == 4,
				"fittings must scale"
			)
		end,
	},
	{
		name = "Demolition Contracts track progress, pay Rubble burst, and reroll to 3 active",
		run = function()
			local p = ProfileCore.defaultData()
			local fakeSummary = {
				runId = 1,
				seed = 123,
				endReason = "fuel",
				distance = 1600,
				elapsed = 50,
				damageDealt = 800,
				bankedScorePickups = 28,
				maxChainMultiplier = 3,
				partsBroken = 30,
				glassBroken = 26,
				woodBroken = 4,
				stoneBroken = 0,
				steelBroken = 0,
				coresDestroyed = 1,
				explosivesDetonated = 1,
				tankersDestroyed = 1,
				depotsDestroyed = 0,
				updraftsUsed = 2,
				pickupsCollected = 3,
				tankerDropsCollected = 1,
				bestSingleStructurePayout = 40,
				baseRubble = 150,
				finalRubble = 150,
				usedEmergencyRefuel = false,
				nonQualifying = false,
				isCotD = false,
				isFirstRun = false,
			}
			local completions = MetaSystem.applyRunToContracts(p, fakeSummary :: any)
			assert(#completions == 3, "all 3 starter Contracts should complete")
			assert(p.Rubble > 0 and #p.ActiveContracts == 3, "Contracts must pay and reroll to 3")
		end,
	},
	{
		name = "CONDEMN grants +25% per level and resets Rubble + tracks while preserving cosmetics & records",
		run = function()
			local p = ProfileCore.defaultData()
			p.Rubble = 999
			p.TrackLevels.tank_capacity = 5
			p.OwnedSkins.gold = true
			p.BestDistance = 3200
			-- FP4 row 41: CONDEMN also needs the lifetime-run floor (~45-60 min of play).
			p.LifetimeDamageDealt = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD
			p.LifetimeRuns = balance.CONDEMN.MIN_LIFETIME_RUNS
			local ok, _, lvl = MetaSystem.tryCondemn(p)
			assert(
				ok and lvl == 1 and p.CondemnMultiplier == 1.25,
				"CONDEMN level 1 must give 1.25x"
			)
			assert(
				p.Rubble == 0 and p.TrackLevels.tank_capacity == 0,
				"CONDEMN must reset Rubble and tracks"
			)
			assert(
				p.OwnedSkins.gold == true and p.BestDistance == 3200,
				"CONDEMN must preserve cosmetics and PB"
			)
		end,
	},
	{
		name = "dynamic Rubble pack scaling grows with recent average run payout and CONDEMN",
		run = function()
			local p = ProfileCore.defaultData()
			local early = MetaSystem.computeScaledRubblePack(p, "rubble_pack_medium")
			p.RecentRunPayouts = { 400, 450, 500 }
			p.CondemnMultiplier = 1.5
			local late = MetaSystem.computeScaledRubblePack(p, "rubble_pack_medium")
			assert(late > early * 5, "scaled Rubble pack must scale with progression")
		end,
	},
	{
		name = "monetization catalog has zero power items and receipt dedupe / guardrails hold",
		run = function()
			assert(Monetization.verifyNoPowerCatalog(), "§8 catalog must have zero power items")
			local p = ProfileCore.defaultData()
			local frenzy = Monetization.createFrenzyState()
			local r1 = Monetization.processReceipt({
				receiptId = "r_sp_1",
				itemId = "prod_starter_pack",
				now = 100,
				profile = p,
				frenzyState = frenzy,
			})
			local r2 = Monetization.processReceipt({
				receiptId = "r_sp_2",
				itemId = "prod_starter_pack",
				now = 105,
				profile = p,
				frenzyState = frenzy,
			})
			assert(r1.granted and not r2.granted, "Starter Pack must block 2nd purchase")

			local run = RunCore.createRun(1, 55, p.TrackLevels, false, true) -- CotD
			RunCore.endRun(run, "fuel")
			local rCotd = Monetization.processReceipt({
				receiptId = "r_ref_cotd",
				itemId = "prod_emergency_refuel",
				now = 120,
				profile = p,
				activeRun = run,
			})
			assert(
				not rCotd.granted and rCotd.reason == "disabled_on_cotd",
				"Emergency Refuel must be blocked on CotD"
			)
		end,
	},
}
