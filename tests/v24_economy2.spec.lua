--!nonstrict
--[[
	Fix Pass 4 Section 2 part 2 (rows 41-55) — Economy Rebalance part 2:
	- Row 41: CONDEMN time+damage gate, +5 caps per level, per-level auras
	- Rows 42/43: distance ladder 500..10,000m + tangible milestone rewards
	- Row 44: Daily Course participation reward (1,000m today = +500 RBL)
	- Rows 45/46: UPGRADE READY! / Garage badge suppressed when maxed
	- Row 47: endgame Rubble sinks (Master Crate / Master cosmetics)
	- Row 48: Core band multipliers 1x/2x/4x/8x
	- Row 49: Destruction Chain cap 5x (8x Pinball), strict 2.5s window
	- Rows 50/51: band-scaled Distance Bonus; 100 damage = 1 RBL base rate
	- Row 52: PLAY WITH FRIENDS +15% (1.15x exactly once)
	- Row 53: FIRST WIN OF THE DAY bonus (Daily Course or Race win, 1x/day)
	- Row 54: Monte Carlo anti-infinite re-run report on the FP4.2 numbers
	- Row 55: dev-data wipe mechanism (plan/guard only; nothing executes)
]]

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local GameCore = require("../src/shared/GameCore")
local MetaSystem = require("../src/shared/MetaSystem")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RaceCore = require("../src/shared/RaceCore")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

local function assertTrue(cond, msg)
	if not cond then
		error(msg or "assertion failed")
	end
end

local function assertEq(got, want, label)
	assertTrue(
		got == want,
		string.format("%s: got %s want %s", label, tostring(got), tostring(want))
	)
end

local function assertNear(got, want, label)
	assertTrue(
		0.01 > math.abs(got - want),
		string.format("%s: got %s want %s", label, tostring(got), tostring(want))
	)
end

local function makeSummary(overrides)
	local base = {
		runId = 1,
		seed = 4242,
		endReason = "fuel",
		distance = 1500,
		elapsed = 40,
		damageDealt = 5000,
		bankedScorePickups = 0,
		maxChainMultiplier = 2,
		partsBroken = 20,
		glassBroken = 0,
		woodBroken = 0,
		stoneBroken = 0,
		steelBroken = 0,
		coresDestroyed = 0,
		explosivesDetonated = 0,
		tankersDestroyed = 0,
		depotsDestroyed = 0,
		updraftsUsed = 0,
		pickupsCollected = 0,
		tankerDropsCollected = 0,
		bestSingleStructurePayout = 10,
		baseRubble = 100,
		finalRubble = 100,
		usedEmergencyRefuel = false,
		nonQualifying = false,
		isCotD = false,
		isFirstRun = false,
	}
	for k, v in overrides do
		base[k] = v
	end
	return base
end

local function nextMilestoneTarget(distance)
	local def = MetaSystem.getNextDistanceMilestone(distance)
	if def == nil then
		return -1
	end
	return def.target
end

return {
	{
		name = "FP4 row 41: CONDEMN needs ~45-60 min (damage + runs), caps/level, per-level aura",
		run = function()
			assertEq(balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD, 750000, "condemn damage threshold")
			assertEq(balance.CONDEMN.MIN_LIFETIME_RUNS, 25, "condemn runs floor")
			assertEq(
				balance.CONDEMN.TRACK_CAP_BONUS_PER_LEVEL,
				2,
				"track cap bonus per level (FP5 item 115: +2)"
			)

			local p = ProfileCore.defaultData()
			assertTrue(not MetaSystem.canCondemn(p), "fresh profile must not condemn")
			p.LifetimeDamageDealt = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD
			p.LifetimeRuns = balance.CONDEMN.MIN_LIFETIME_RUNS - 1
			assertTrue(not MetaSystem.canCondemn(p), "damage alone (24 runs) must not condemn")
			p.LifetimeRuns = balance.CONDEMN.MIN_LIFETIME_RUNS
			assertTrue(MetaSystem.canCondemn(p), "threshold damage + runs must condemn")

			local ok, _, lvl = MetaSystem.tryCondemn(p)
			assertTrue(ok and lvl == 1, "condemn level 1 must succeed at the gate")
			assertEq(p.CondemnAuraId, "condemn_ember", "level 1 aura")
			assertTrue(p.OwnedCondemnAuras.condemn_ember == true, "level 1 aura owned")
			assertEq(MetaSystem.getCondemnAuraId(0), "", "no aura below level 1")
			assertEq(MetaSystem.getCondemnAuraId(2), "condemn_gold", "level 2 aura")

			assertEq(
				TrackSystem.getEffectiveLineMaxLevel("tank_capacity", 0),
				20,
				"cap at condemn 0"
			)
			assertEq(
				TrackSystem.getEffectiveLineMaxLevel("tank_capacity", 1),
				22,
				"cap at condemn 1 (FP5 item 115: 20 + 2)"
			)
			assertEq(
				TrackSystem.getEffectiveLineMaxLevel("tank_capacity", 3),
				26,
				"cap at condemn 3 (FP5 item 115: 20 + 3x2)"
			)
			assertTrue(
				TrackSystem.getUpgradeCost("tank_capacity", 20, 0) == nil,
				"level 20 is maxed without CONDEMN"
			)
			local c21 = TrackSystem.getUpgradeCost("tank_capacity", 20, 1)
			local c25 = TrackSystem.getUpgradeCost("tank_capacity", 21, 1)
			assertTrue(c21 ~= nil and c21 > 120000, "level 21 must cost more than the Lv20 anchor")
			assertTrue(c25 ~= nil and c25 > c21, "costs keep rising past level 20 with CONDEMN")
			assertTrue(
				TrackSystem.getUpgradeCost("tank_capacity", 22, 1) == nil,
				"level 22 is maxed at CONDEMN 1 (FP5 item 115)"
			)
			assertEq(
				TrackSystem.getTrackMaxSums(1).engine,
				88,
				"engine denominator at condemn 1 (FP5 item 115: 4x22)"
			)

			-- Persistence repair honors the CONDEMN-raised cap.
			local saved = ProfileCore.defaultData()
			saved.CondemnLevel = 1
			saved.CondemnMultiplier = 1.25
			saved.TrackLevels.tank_capacity = 22
			ProfileCore.repair(saved)
			assertEq(
				saved.TrackLevels.tank_capacity,
				22,
				"repair keeps a level-22 tank at condemn 1"
			)
			saved.TrackLevels.tank_capacity = 99
			ProfileCore.repair(saved)
			assertEq(saved.TrackLevels.tank_capacity, 22, "repair clamps to the effective cap")

			-- A condemned pilot actually flies the raised caps.
			local raised = TrackSystem.defaultLevels()
			raised.tank_capacity = 22
			local raisedStats = TrackSystem.computeStats(raised, nil, 1)
			assertEq(raisedStats.fuelCapacity, 364, "condemn 1 tank 22 flies at 364 fuel")
			local raisedRun = RunCore.createRun(1, 55, raised, false, false, nil, 1)
			assertEq(raisedRun.maxFuel, 364, "created run must keep CONDEMN-raised levels")

			-- Level 2 needs the full second tranche of damage and runs.
			p.LifetimeDamageDealt = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD * 2
			p.LifetimeRuns = balance.CONDEMN.MIN_LIFETIME_RUNS * 2
			local ok2, _, lvl2 = MetaSystem.tryCondemn(p)
			assertTrue(ok2 and lvl2 == 2, "condemn level 2 must succeed at the doubled gate")
			assertEq(p.CondemnAuraId, "condemn_gold", "level 2 aura equipped")
			assertTrue(
				p.OwnedCondemnAuras.condemn_ember == true
					and p.OwnedCondemnAuras.condemn_gold == true,
				"both auras stay owned"
			)
		end,
	},
	{
		name = "FP4 rows 42/43: distance ladder 500/1k/2k/3.5k/5k/10k with tangible rewards",
		run = function()
			assertEq(nextMilestoneTarget(0), 500, "next after 0m")
			assertEq(nextMilestoneTarget(499), 500, "next after 499m")
			assertEq(nextMilestoneTarget(500), 1000, "next after 500m")
			assertEq(nextMilestoneTarget(1500), 2000, "next after 1500m")
			assertEq(nextMilestoneTarget(3000), 3500, "next after 3000m")
			assertEq(nextMilestoneTarget(7490), 10000, "next after the dev-test 7490m PB")
			assertEq(nextMilestoneTarget(10000), -1, "no rung past Apex Legend")

			local targets = {}
			for _, m in balance.MILESTONES do
				if m.metric == "best_distance" then
					targets[m.target] = m
				end
			end
			for _, t in { 500, 1000, 2000, 3500, 5000, 10000 } do
				assertTrue(targets[t] ~= nil, "distance rung must exist: " .. tostring(t))
			end
			assertEq(targets[500].rewardRubble, 50, "500m reward")
			assertEq(targets[2000].rewardRubble, 300, "2,000m reward")
			assertEq(targets[10000].rewardRubble, 1500, "10,000m reward")
			assertEq(targets[10000].cosmeticId, "apex_legend", "Apex Legend skin")

			local p = ProfileCore.defaultData()
			p.BestDistance = 2000
			local unlocks = MetaSystem.evaluateMilestones(p)
			assertEq(#unlocks, 3, "500/1000/2000 unlock together at 2000m")
			assertEq(p.Rubble, 500, "rung rewards must credit exactly 50+150+300")
			assertTrue(p.OwnedSkins.milestone_pilot == true, "2,000m pilot skin granted")
			local again = MetaSystem.evaluateMilestones(p)
			assertEq(#again, 0, "milestones must not double-pay")
			assertEq(p.Rubble, 500, "rubble unchanged on re-evaluate")
		end,
	},
	{
		name = "FP4 row 44: Daily Course participation reward (1,000m today = +500 RBL, once/day)",
		run = function()
			assertEq(balance.COTD.PARTICIPATION_DISTANCE_METERS, 1000, "participation distance")
			assertEq(balance.COTD.PARTICIPATION_RUBBLE, 500, "participation reward")
			local p = ProfileCore.defaultData()
			local run1 = makeSummary({ isCotD = true, distance = 1200, damageDealt = 500 })
			local settled, total, part, thresh = MetaSystem.settleCotD(p, "2026-12-09", run1)
			assertTrue(settled, "qualifying CotD run must settle")
			assertEq(part, 500, "participation pays on the 1,000m crossing run")
			assertEq(thresh, 0, "score 2900 stays below the 3500 score threshold")
			-- FP5 item 231: the 1,200m run also crosses Bronze (1,000m, +150).
			assertEq(total, 650, "total CotD bonus (participation 500 + Bronze medal 150)")
			assertEq(p.Rubble, 650, "participation + Bronze credited to the ledger")
			assertEq(p.CotDBestDistance, 1200, "best distance today tracked")

			-- Isolation: runScore = damageDealt + 2 * distance. Keep this run at
			-- 400 + 2 * 1500 = 3400 (< DAILY_SCORE_THRESHOLD 3500) so the separate
			-- one-time-per-day threshold reward (DAILY_THRESHOLD_RUBBLE) cannot
			-- leak into the participation-reward ledger assertions below, while
			-- distance 1500m still crosses the 1,000m participation rung.
			local run2 = makeSummary({ isCotD = true, distance = 1500, damageDealt = 400 })
			local _, _, part2, thresh2 = MetaSystem.settleCotD(p, "2026-12-09", run2)
			assertEq(part2, 0, "participation pays once per UTC day")
			assertEq(thresh2, 0, "score 3400 stays below the threshold reward")
			assertEq(p.Rubble, 650, "no second participation/medal credit same day")

			local _, _, part3, thresh3 = MetaSystem.settleCotD(p, "2026-12-10", run2)
			assertEq(part3, 500, "participation pays again next UTC day")
			assertEq(thresh3, 0, "next-day score 3400 still pays no threshold reward")
			-- Next day: participation 500 + Bronze again 150.
			assertEq(p.Rubble, 1300, "next-day participation + Bronze credited")
		end,
	},
	{
		name = "FP4 rows 45/46: UPGRADE READY and Garage badge stay dark when maxed",
		run = function()
			local maxed = ProfileCore.defaultData()
			for id in maxed.TrackLevels do
				maxed.TrackLevels[id] = 20
			end
			maxed.Rubble = 10000000
			assertTrue(
				not MetaSystem.hasPurchasableUpgrade(maxed),
				"maxed profile has nothing to buy"
			)
			assertTrue(
				not MetaSystem.hasAffordableUpgrade(maxed),
				"maxed profile has no affordable upgrade"
			)
			assertTrue(MetaSystem.allUpgradesMaxed(maxed), "maxed profile reports all maxed")

			local oneLeft = ProfileCore.defaultData()
			for id in oneLeft.TrackLevels do
				oneLeft.TrackLevels[id] = 20
			end
			oneLeft.TrackLevels.tank_capacity = 19
			oneLeft.Rubble = 10000000
			assertTrue(
				MetaSystem.hasPurchasableUpgrade(oneLeft),
				"one line left must be purchasable"
			)
			assertTrue(MetaSystem.hasAffordableUpgrade(oneLeft), "one line left must be affordable")

			-- At CONDEMN 1 the same 20-everywhere profile can buy 21+ again.
			local condemned = ProfileCore.defaultData()
			for id in condemned.TrackLevels do
				condemned.TrackLevels[id] = 20
			end
			condemned.CondemnLevel = 1
			condemned.Rubble = 10000000
			assertTrue(
				MetaSystem.hasPurchasableUpgrade(condemned),
				"condemn-raised caps must reopen purchases"
			)

			-- GameCore settlement surfaces the same verdict to Run Complete.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			for id in profile.TrackLevels do
				profile.TrackLevels[id] = 20
			end
			profile.Rubble = 10000000
			GameCore.addPlayer(core, 8802, "MaxedPilot", profile)
			local okStart =
				GameCore.handleStartRun(core, 8802, { isCotD = false }, 10, "2026-12-09")
			assertTrue(okStart, "maxed start must succeed")
			local run = core.sessions[8802].activeRun
			run.damageDealt = 1000
			RunCore.endRun(run, "fuel")
			local okSettle, _, res =
				GameCore.handleSettleRun(core, 8802, { runId = run.runId }, 100, "2026-12-09")
			assertTrue(okSettle, "maxed settle must succeed")
			assertTrue(
				res.hasAffordableUpgrade == false,
				"settle must report no affordable upgrade"
			)
			assertTrue(res.hasPurchasableUpgrade == false, "settle must report nothing purchasable")
			assertTrue(res.allUpgradesMaxed == true, "settle must report all maxed")
		end,
	},
	{
		name = "FP4 row 47: endgame Rubble sinks grant Master cosmetics, never charge dupes",
		run = function()
			local p = ProfileCore.defaultData()
			p.Rubble = 200000
			local okCrate, _, grant = MetaSystem.purchaseEndgameSink(p, "cosmetic_crate")
			assertTrue(okCrate, "first crate must open")
			assertEq(grant.cosmeticId, "void_master", "crate grants first unowned Master cosmetic")
			assertEq(grant.cosmeticSlot, "skin", "crate grant slot")
			assertEq(p.Rubble, 175000, "crate deducts exactly its Rubble cost")
			assertTrue(p.OwnedSkins.void_master == true, "crate skin owned")

			local okDup, reasonDup = MetaSystem.purchaseEndgameSink(p, "master_skin_void")
			assertTrue(not okDup and reasonDup == "already_owned", "direct dupe must refuse")
			assertEq(p.Rubble, 175000, "refused dupe must not charge")

			local ok2, _, grant2 = MetaSystem.purchaseEndgameSink(p, "cosmetic_crate")
			assertTrue(ok2, "second crate must open")
			assertEq(grant2.cosmeticId, "prism_master", "crate never grants a dupe")
			assertEq(p.Rubble, 150000, "second crate deducts once more")

			local poor = ProfileCore.defaultData()
			poor.Rubble = 100
			local okPoor, reasonPoor = MetaSystem.purchaseEndgameSink(poor, "cosmetic_crate")
			assertTrue(not okPoor and reasonPoor == "insufficient_rubble", "poor buyer must refuse")
			assertEq(poor.Rubble, 100, "poor buyer keeps Rubble")

			local okBad, reasonBad = MetaSystem.purchaseEndgameSink(poor, "warp_crate")
			assertTrue(not okBad and reasonBad == "invalid_sink", "bogus sink must refuse")

			local full = ProfileCore.defaultData()
			full.Rubble = 999999
			full.OwnedSkins.void_master = true
			full.OwnedTrails.prism_master = true
			full.OwnedShatterFX.master_burst = true
			full.OwnedAudioFX.master_horn = true
			local okFull, reasonFull = MetaSystem.purchaseEndgameSink(full, "cosmetic_crate")
			assertTrue(not okFull and reasonFull == "all_owned", "full pool must refuse the crate")
			assertEq(full.Rubble, 999999, "full pool must not charge")

			-- GameCore handler: wrong-type and bogus rejected, valid charged once.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			profile.Rubble = 30000
			GameCore.addPlayer(core, 8803, "SinkPilot", profile)
			local okWrong = GameCore.handleBuyRubbleSink(core, 8803, "nope", 10)
			assertTrue(not okWrong, "wrong-type sink payload must reject")
			local okBogus, bogusReason =
				GameCore.handleBuyRubbleSink(core, 8803, { sinkId = "warp" }, 11)
			assertTrue(not okBogus and bogusReason == "invalid_sink", "bogus sink must reject")
			local okBuy, _, buyInfo =
				GameCore.handleBuyRubbleSink(core, 8803, { sinkId = "cosmetic_crate" }, 12)
			assertTrue(okBuy, "valid crate purchase must succeed")
			assertEq(buyInfo.cosmeticId, "void_master", "handler grants the crate cosmetic")
			assertEq(profile.Rubble, 5000, "handler deducts 25,000 exactly once")
		end,
	},
	{
		name = "FP4 row 48: Core band multipliers are 1x/2x/4x/8x (band 1 stays modest)",
		run = function()
			assertEq(balance.PAYOUT.CORE_BAND_MULT.band_1_opener, 1, "band 1 core mult")
			assertEq(balance.PAYOUT.CORE_BAND_MULT.band_2_mid, 2, "band 2 core mult")
			assertEq(balance.PAYOUT.CORE_BAND_MULT.band_3_deep, 4, "band 3 core mult")
			assertEq(balance.PAYOUT.CORE_BAND_MULT.band_4_abyss, 8, "band 4 core mult")
			local expected = { 0.35, 0.70, 1.40, 2.80 }
			for idx, band in balance.DISTANCE_BANDS do
				assertNear(
					band.coreValueMult,
					expected[idx],
					"coreValueMult band " .. tostring(idx)
				)
				assertNear(
					band.coreValueMult,
					0.35 * balance.PAYOUT.CORE_BAND_MULT[band.id],
					"coreValueMult must equal 0.35 x band mult"
				)
			end
			assertTrue(0.4 >= balance.DISTANCE_BANDS[1].coreValueMult, "band 1 cores stay modest")
		end,
	},
	{
		name = "FP4 row 49: chain caps at 5x (8x Pinball Core) with strict 2.5s window",
		run = function()
			assertNear(balance.DESTRUCTION_CHAIN.WINDOW_SECONDS, 2.5, "chain window seconds")
			assertEq(RunCore.computeChainMultiplier(7), 5, "7 hits reach base cap")
			assertEq(RunCore.computeChainMultiplier(50), 5, "base chain never exceeds 5x")
			assertEq(RunCore.computeChainMultiplier(7, "pinball"), 5, "pinball at 7 hits")
			assertEq(RunCore.computeChainMultiplier(9, "pinball"), 5, "pinball at 9 hits")
			assertEq(RunCore.computeChainMultiplier(10, "pinball"), 8, "pinball stretches to 8x")
			assertEq(RunCore.computeChainMultiplier(50, "pinball"), 8, "pinball caps at 8x")

			local levels = TrackSystem.defaultLevels()
			levels.mass_class = 20
			local run = RunCore.createRun(1, 55, levels, false, false, "pinball")
			run.chainHits = 9
			run.lastHitTime = run.elapsed
			run.maxChainMultiplier = 5
			local seg1 = run.segments[1]
			local outcome = RunCore.reportImpact(run, 1, seg1.parts[1].id, nil, nil)
			assertTrue(outcome ~= nil and outcome.appliedDamage > 0, "pinball probe hit must land")
			assertEq(run.chainMultiplier, 8, "pinball run chain must reach 8x")
			assertEq(run.maxChainMultiplier, 8, "pinball run max chain must record 8x")
		end,
	},
	{
		name = "FP4 rows 50/51/52: 100 dmg = 1 RBL base, band distance bonus, friends +15% once",
		run = function()
			assertNear(balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE, 0.01, "base damage rate")
			assertNear(RunCore.getBandDamageRate("band_1_opener"), 0.01, "band 1 effective rate")
			assertNear(RunCore.getBandDamageRate("band_4_abyss"), 0.05, "band 4 effective rate")
			assertNear(balance.PAYOUT.DISTANCE_RUBBLE_PER_METER, 0.02, "base distance rate")

			local probe = RunCore.createRun(9, 55, TrackSystem.defaultLevels(), false, false)
			probe.damageDealt = 10000
			probe.damageDealtByBand = { band_1_opener = 10000 }
			probe.bankedScorePickups = 50
			probe.distance = 1000
			assertNear(RunCore.computeDamageRubble(probe), 100, "10,000 damage at band 1 = 100 RBL")
			assertNear(
				RunCore.computeDistanceRubble(probe),
				20,
				"1,000m unattributed distance = 20 RBL"
			)
			local deep = RunCore.createRun(9, 55, TrackSystem.defaultLevels(), false, false)
			deep.distance = 1000
			deep.distanceByBand = { band_3_deep = 1000 }
			assertNear(RunCore.computeDistanceRubble(deep), 52, "1,000m in band 3 scales to 52 RBL")

			local baseOnly, friendOnly = RunCore.computePayout(probe, 1.0, false, false, true)
			assertEq(baseOnly, 170, "probe base = 100 damage + 50 score + 20 distance")
			assertEq(
				friendOnly,
				math.floor(baseOnly * 1.15 + 0.5),
				"PLAY WITH FRIENDS must apply 1.15x exactly once"
			)
			assertNear(balance.PAYOUT.FRIEND_BONUS_MULT, 1.15, "friend bonus multiplier")

			RunCore.endRun(probe, "fuel")
			local summary = RunCore.settleRun(probe, 1.0, false, false)
			assertTrue(summary ~= nil, "probe must settle")
			assertEq(summary.damageRubble, 100, "summary damage ledger line")
			assertEq(summary.distanceRubble, 20, "summary distance ledger line")
		end,
	},
	{
		name = "FP4 row 53: FIRST WIN OF THE DAY pays 2x once per UTC day (CotD or Race win)",
		run = function()
			local p = ProfileCore.defaultData()
			local claimed0, bonus0 = MetaSystem.claimFirstWinOfDay(p, "2026-12-09", 0)
			assertTrue(not claimed0 and bonus0 == 0, "zero payout must not consume the bonus")
			local claimed1, bonus1 = MetaSystem.claimFirstWinOfDay(p, "2026-12-09", 200)
			assertTrue(claimed1, "first claim of the day must pay")
			assertEq(bonus1, 200, "bonus equals the run payout (2x total)")
			assertEq(p.Rubble, 200, "bonus credited once")
			local claimed2 = MetaSystem.claimFirstWinOfDay(p, "2026-12-09", 200)
			assertTrue(not claimed2, "second claim same day must refuse")
			assertEq(p.Rubble, 200, "no double first-win credit")

			-- Daily Course path through applyRunSummary (distance under the
			-- participation rung isolates the first-win bonus).
			local cotdProfile = ProfileCore.defaultData()
			local s1 = makeSummary({
				isCotD = true,
				distance = 800,
				damageDealt = 100,
				finalRubble = 200,
				baseRubble = 200,
			})
			local r1 = MetaSystem.applyRunSummary(cotdProfile, s1, "2026-12-09")
			assertEq(r1.firstWinBonusRubble, 200, "first CotD run of the day doubles")
			assertEq(cotdProfile.Rubble, 400, "ledger = payout + first-win match")
			local s2 = makeSummary({
				isCotD = true,
				distance = 800,
				damageDealt = 100,
				finalRubble = 200,
				baseRubble = 200,
			})
			local r2 = MetaSystem.applyRunSummary(cotdProfile, s2, "2026-12-09")
			assertEq(r2.firstWinBonusRubble, 0, "second CotD run same day pays no match")
			assertEq(cotdProfile.Rubble, 600, "second run credits only its payout")

			-- Race win detection: FFA rank 1 with a positive score wins.
			local match = RaceCore.createMatch("fp4_fw", "ffa", false, 777, 1, {
				{ userId = 1, name = "A" },
				{ userId = 2, name = "B" },
			}, 100)
			assertTrue(not RaceCore.isRaceWin(match, 1), "zero-score leader has not won")
			match.racers[1].score = 500
			match.racers[2].score = 100
			assertTrue(RaceCore.isRaceWin(match, 1), "FFA rank 1 is a win")
			assertTrue(not RaceCore.isRaceWin(match, 2), "FFA rank 2 is not a win")
		end,
	},
	{
		name = "FP4 row 55: dev-wipe plan/guard classify residue and mutate nothing",
		run = function()
			assertTrue(
				ProfileCore.authorizeDevDataWipe(ProfileCore.WIPE_CONFIRMATION_PHRASE),
				"exact phrase must authorize"
			)
			assertTrue(not ProfileCore.authorizeDevDataWipe("wipe please"), "wrong phrase refused")
			assertTrue(not ProfileCore.authorizeDevDataWipe(nil), "nil phrase refused")
			assertTrue(not ProfileCore.authorizeDevDataWipe(""), "empty phrase refused")

			local residue = ProfileCore.defaultData()
			residue.Rubble = 65170
			residue.BestDistance = 7490
			residue.BestScore = 176915
			local flagged, reasons = ProfileCore.classifyDevTestProfile(residue)
			assertTrue(flagged, "audit residue profile must classify as dev-test")
			assertEq(#reasons, 3, "all three residue signatures must fire")
			assertEq(reasons[1], "inflated_rubble", "rubble signature listed first")

			local clean = ProfileCore.defaultData()
			local cleanFlagged = ProfileCore.classifyDevTestProfile(clean)
			assertTrue(not cleanFlagged, "fresh profile must not classify as residue")

			local plan = ProfileCore.planDevDataWipe({ [111] = clean, [222] = residue })
			assertEq(#plan, 1, "plan lists only residue profiles")
			assertEq(plan[1], 222, "plan lists the residue userId")
			assertEq(residue.Rubble, 65170, "planning must never mutate a profile")
			assertEq(residue.BestDistance, 7490, "planning must never mutate PBs")
		end,
	},
	{
		name = "FP4 row 54: Monte Carlo anti-infinite re-run on FP4.2 numbers (report)",
		run = function()
			local segLen = balance.SEGMENT_LENGTH_STUDS
			local builds = { "starter", "median", "max_engine" }
			for _, buildName in builds do
				local stats = TrackSystem.computeStats(TrackSystem.getPresetBuild(buildName))
				local segTime = segLen / stats.cruiseSpeed
				local cruiseBurnPerSec = RunCore.computeFuelBurnPerSec(stats, 1.0, false, false)
				local worstFuel = -9999
				local worstHull = -9999
				for _, band in balance.DISTANCE_BANDS do
					local updraftFrac = band.updraftChance
						* math.min(1.0, balance.FLIGHT.UPDRAFT_DURATION_PER_VENT / segTime)
					local effBurnPerSeg = cruiseBurnPerSec
						* segTime
						* (1 - updraftFrac * (1 - balance.FLIGHT.UPDRAFT_FUEL_SAVE_FACTOR))
					local expSlotFuel = band.slotChance
						* band.slotWeights.fuel
						* balance.PICKUPS.FUEL_CELL_BASE_RESTORE
						* band.scarcityMult
						* stats.cellPotencyMult
					local expTankerFuel = band.tankerChance
						* balance.PICKUPS.TANKER_FUEL_BASE_RESTORE
						* band.scarcityMult
						* stats.cellPotencyMult
					local netFuelPerSeg = (expSlotFuel + expTankerFuel) - effBurnPerSeg
					assertTrue(
						0 > netFuelPerSeg,
						string.format(
							"row54 fuel violation %s/%s net=%.3f",
							buildName,
							band.id,
							netFuelPerSeg
						)
					)
					local expShieldGain = (
						band.slotChance
							* band.slotWeights.shield
							* balance.PICKUPS.SHIELD_CELL_BASE_RESTORE
						+ band.depotChance * balance.PICKUPS.DEPOT_SHIELD_BASE_RESTORE
					)
							* band.scarcityMult
							* stats.shieldPotencyMult
						+ stats.hullRegenPerSec * segTime
					local avgHullDamagePerSeg = 6.5 + (1 - band.scarcityMult) * 14.0
					local netHullPerSeg = expShieldGain - avgHullDamagePerSeg
					assertTrue(
						0 > netHullPerSeg,
						string.format(
							"row54 hull violation %s/%s net=%.3f",
							buildName,
							band.id,
							netHullPerSeg
						)
					)
					worstFuel = math.max(worstFuel, netFuelPerSeg)
					worstHull = math.max(worstHull, netHullPerSeg)
				end

				local rng = CanyonGenerator.createRng(4242 + #buildName * 97)
				local runLengths = {}
				for _ = 1, 300 do
					local fuel = stats.fuelCapacity
					local dist = 0
					local elapsed = 0
					while fuel > 0 and 1200 > elapsed do
						local band = balance.getDistanceBand(dist)
						local inUp = CanyonGenerator.nextFloat(rng) < band.updraftChance
						local upFrac = if inUp
							then math.min(1.0, balance.FLIGHT.UPDRAFT_DURATION_PER_VENT / segTime)
							else 0
						local burn = cruiseBurnPerSec
							* segTime
							* (1 - upFrac * (1 - balance.FLIGHT.UPDRAFT_FUEL_SAVE_FACTOR))
						local gain = 0
						if
							CanyonGenerator.nextFloat(rng)
							< band.slotChance * band.slotWeights.fuel
						then
							gain += balance.PICKUPS.FUEL_CELL_BASE_RESTORE * band.scarcityMult * stats.cellPotencyMult
						end
						if CanyonGenerator.nextFloat(rng) < band.tankerChance then
							gain += balance.PICKUPS.TANKER_FUEL_BASE_RESTORE * band.scarcityMult * stats.cellPotencyMult
						end
						if fuel + gain - burn <= 0 then
							elapsed += segTime * math.max(0, fuel / math.max(0.001, burn))
							fuel = 0
							break
						end
						fuel = math.min(stats.fuelCapacity, fuel + gain - burn)
						dist += segLen
						elapsed += segTime
					end
					table.insert(runLengths, elapsed)
				end
				table.sort(runLengths)
				local median = runLengths[math.floor(#runLengths / 2)]
				local p99 = runLengths[math.floor(#runLengths * 0.99)]
				assertTrue(600 > p99, string.format("%s p99 not bounded: %.1fs", buildName, p99))
				if buildName == "median" then
					assertTrue(180 >= median, string.format("median build too long: %.1fs", median))
				elseif buildName == "max_engine" then
					assertTrue(
						360 >= median,
						string.format("max_engine build too long: %.1fs", median)
					)
				end
				print(
					string.format(
						"[fp4-mc54] build=%s worstNetFuelPerSeg=%.3f worstNetHullPerSeg=%.3f medianLen=%.1fs p99=%.1fs",
						buildName,
						worstFuel,
						worstHull,
						median,
						p99
					)
				)
			end
		end,
	},
}
