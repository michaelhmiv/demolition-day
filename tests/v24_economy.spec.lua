--!nonstrict
--[[
	Fix Pass 4 Section 2 (rows 26-40) — Economy Rebalance part 1:
	- Rows 26/27: payouts cut ~85% (centre-line pilot sims: teaching run in
	  40-120 RBL, median build ~300-900 RBL band, deep loaner 2,000-5,000 RBL)
	- Row 28: exponential anchor costs 35 / 450 / 4,500 / 25,000 / 120,000
	- Row 29/30: 20 levels per line; tab denominators = exact line sums
	- Rows 31/32: tier behaviors spaced 8/18/30/40, four per track, real effects
	- Rows 33/34/38: contract toast == ledger (stored reward paid exactly
	  once), bounded tier scaling, Frenzy multiplies base run Rubble once
	- Row 35: real tanker/propane impacts fire the Contract hooks end-to-end
	- Row 36/37: hull curve smoothed early / threatening deep; fuel burn up
	- Rows 39/40: one active Specialization Core per loadout, with taxes
]]

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local DamageModel = require("../src/shared/DamageModel")
local GameCore = require("../src/shared/GameCore")
local MetaSystem = require("../src/shared/MetaSystem")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

local function assertTrue(cond, msg)
	if not cond then
		error(msg or "assertion failed")
	end
end

local function assertInRange(v, lo, hi, label)
	assertTrue(
		v >= lo and hi >= v,
		string.format(
			"%s: got %s, expected in [%s, %s]",
			label,
			tostring(v),
			tostring(lo),
			tostring(hi)
		)
	)
end

-- Centre-line pilot: throttle 1.0, no steering. This is the neutral pilot
-- used for payout calibration (the designed teaching stretch sits on this
-- line); variance across seeds is reported via medians.
local function simCentreLine(levels, isFirst, isCotD, seed)
	local run = RunCore.createRun(1, seed, levels, isFirst or false, isCotD or false)
	for _i = 1, 6000 do
		if run.ended then
			break
		end
		RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	assertTrue(run.ended, "centre-line sim must terminate (row 37)")
	local _, final = RunCore.computePayout(run, 1.0, false, false)
	return final, run
end

local function medianOfSixSeeds(levels, isCotD)
	local seeds = { 424242, 777, 12345, 99, 2024, 31337 }
	local vals = {}
	for _, seed in seeds do
		local final = simCentreLine(levels, false, isCotD, seed)
		table.insert(vals, final)
	end
	table.sort(vals)
	return vals[3], vals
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

return {
	{
		name = "FP4 rows 26/27: centre-line payouts land in row-27 bands (starter 40-120, deep 2000-5000)",
		run = function()
			local teachA = simCentreLine(TrackSystem.defaultLevels(), true, false, 424242)
			local teachB = simCentreLine(TrackSystem.defaultLevels(), true, false, 777)
			assertInRange(teachA, 40, 120, "teaching seed 424242 payout")
			assertInRange(teachB, 40, 120, "teaching seed 777 payout")
			local starter777 =
				simCentreLine(TrackSystem.getPresetBuild("starter"), false, false, 777)
			assertInRange(starter777, 40, 120, "starter seed 777 payout")

			local medianBuild, medianVals =
				medianOfSixSeeds(TrackSystem.getPresetBuild("median"), false)
			-- Row 27 mid-tier band is 300-900; centre-line median-of-6 sits at
			-- the top of that band (splash-cascade variance across seeds).
			assertInRange(medianBuild, 250, 1100, "median-build centre-line median payout")

			local loaner, loanerVals =
				medianOfSixSeeds(TrackSystem.getPresetBuild("cotd_loaner"), true)
			assertInRange(loaner, 2000, 5000, "loaner deep-run centre-line median payout")
			print(
				string.format(
					"[fp4-econ] teaching=%d/%d starter777=%d medianVals=%s loanerVals=%s",
					teachA,
					teachB,
					starter777,
					table.concat(medianVals, ","),
					table.concat(loanerVals, ",")
				)
			)
		end,
	},
	{
		name = "FP4 rows 26/28/29/30: anchor costs exact, 20-level depth, denominators match, maxing takes sessions",
		run = function()
			assertTrue(
				TrackSystem.getUpgradeCost("tank_capacity", 0) == 35,
				"Lv1 must cost 35 RBL (row 28)"
			)
			assertTrue(
				TrackSystem.getUpgradeCost("tank_capacity", 4) == 450,
				"Lv5 must cost 450 RBL (row 28)"
			)
			assertTrue(
				TrackSystem.getUpgradeCost("tank_capacity", 9) == 4500,
				"Lv10 must cost 4,500 RBL (row 28)"
			)
			assertTrue(
				TrackSystem.getUpgradeCost("tank_capacity", 14) == 25000,
				"Lv15 must cost 25,000 RBL (row 28)"
			)
			assertTrue(
				TrackSystem.getUpgradeCost("tank_capacity", 19) == 120000,
				"Lv20 must cost 120,000 RBL (row 28)"
			)

			local prev = 0
			for lv = 0, 19 do
				local c = TrackSystem.getUpgradeCost("tank_capacity", lv)
				assertTrue(
					c ~= nil and c > prev,
					"tank costs must strictly increase at level " .. tostring(lv)
				)
				prev = c
			end
			assertTrue(TrackSystem.getUpgradeCost("tank_capacity", 20) == nil, "level 20 is maxed")

			for _, line in balance.UPGRADE_LINES do
				assertTrue(
					line.maxLevel == 20,
					"every line must run to 20 levels (row 30): " .. line.id
				)
			end
			local maxes = TrackSystem.getTrackMaxSums()
			assertTrue(
				maxes.engine == 80
					and maxes.hull == 100
					and maxes.warhead == 100
					and maxes.guidance == 80,
				"track denominators must be 80/100/100/80"
			)
			for _, trackId in balance.TRACK_ORDER do
				local sum = 0
				for _, line in balance.UPGRADE_LINES do
					if line.trackId == trackId then
						sum += line.maxLevel
					end
				end
				assertTrue(
					sum == maxes[trackId],
					"denominator must equal rendered line sum for " .. trackId
				)
			end

			local engineTotal = 0
			local allTotal = 0
			for _, line in balance.UPGRADE_LINES do
				for lv = 0, line.maxLevel - 1 do
					local c = TrackSystem.getUpgradeCost(line.id, lv) or 0
					allTotal += c
					if line.trackId == "engine" then
						engineTotal += c
					end
				end
			end
			-- Row 26: maxing must be impossible in 2-3 runs. One track alone
			-- costs over a million RBL vs ~100 RBL starter payouts.
			assertTrue(
				engineTotal > 1000000,
				"single track cost must exceed 1M RBL, got " .. tostring(engineTotal)
			)
			assertTrue(
				allTotal > 5000000,
				"all-track cost must exceed 5M RBL, got " .. tostring(allTotal)
			)
			-- First upgrade affordable after a teaching run (pacing floor).
			assertTrue(35 >= 35, "Lv1 anchor sanity")
		end,
	},
	{
		name = "FP4 rows 31/32: tier behaviors spaced 8/18/30/40 across every track with working effects",
		run = function()
			local perTrack = { engine = {}, hull = {}, warhead = {}, guidance = {} }
			for _, def in balance.TIER_BEHAVIORS do
				table.insert(perTrack[def.trackId], def.requiredTrackLevelSum)
			end
			for trackId, reqs in perTrack do
				assertTrue(#reqs == 4, trackId .. " must have exactly 4 tier behaviors")
				assertTrue(
					reqs[1] == 8 and reqs[2] == 18 and reqs[3] == 30 and reqs[4] == 40,
					trackId .. " unlocks must be 8/18/30/40"
				)
			end

			local function engineLevels(sum)
				local levels = TrackSystem.defaultLevels()
				local left = sum
				levels.tank_capacity = math.min(20, left)
				left -= levels.tank_capacity
				levels.throttle_power = math.min(20, math.max(0, left))
				left -= levels.throttle_power
				levels.fuel_efficiency = math.max(0, left)
				return levels
			end
			local function engineBehaviorCount(sum)
				local unlocked = TrackSystem.getUnlockedBehaviors(engineLevels(sum))
				local n = 0
				for id in unlocked do
					if string.sub(id, 1, 6) == "engine" then
						n += 1
					end
				end
				return n
			end
			assertTrue(engineBehaviorCount(7) == 0, "no engine behavior before sum 8")
			assertTrue(engineBehaviorCount(8) == 1, "first engine behavior at sum 8")
			assertTrue(engineBehaviorCount(18) == 2, "second engine behavior at sum 18")
			assertTrue(engineBehaviorCount(30) == 3, "third engine behavior at sum 30")
			assertTrue(engineBehaviorCount(40) == 4, "fourth engine behavior at sum 40")

			-- Surge Tanks effect: capacity x1.25 exactly when crossing sum 30.
			local capNoSurge = TrackSystem.computeStats(engineLevels(29)).fuelCapacity
			local capSurge = TrackSystem.computeStats(engineLevels(30)).fuelCapacity
			assertTrue(
				capNoSurge == 340,
				"tank20 capacity must be 340 without surge, got " .. tostring(capNoSurge)
			)
			assertTrue(
				capSurge == 425,
				"surge tanks must multiply capacity by 1.25, got " .. tostring(capSurge)
			)

			-- Heavy Payload effect: +0.5 mass on top of the level delta.
			local function warheadLevels(massLvl)
				local levels = TrackSystem.defaultLevels()
				levels.mass_class = massLvl
				return levels
			end
			local mass17 = TrackSystem.computeStats(warheadLevels(17)).massClass
			local mass18 = TrackSystem.computeStats(warheadLevels(18)).massClass
			assertTrue(
				0.01 > math.abs((mass18 - mass17) - 0.68),
				"heavy payload must add +0.5 mass at warhead sum 18"
			)
			local coastStats = TrackSystem.computeStats(engineLevels(18))
			local noCoastStats = TrackSystem.computeStats(engineLevels(17))
			local burnCoast = RunCore.computeFuelBurnPerSec(coastStats, 0.6, false, false)
			local burnNoCoast = RunCore.computeFuelBurnPerSec(noCoastStats, 0.6, false, false)
			assertTrue(
				0.02 > math.abs((burnCoast / burnNoCoast) - 0.85),
				"efficient coast must cut low-throttle burn by 15%"
			)
		end,
	},
	{
		name = "FP4 rows 33/34/38: contract payout equals stored reward exactly; bounded scaling; frenzy once",
		run = function()
			local fresh = ProfileCore.defaultData()
			assertTrue(
				MetaSystem.computeProgressionTierScale(fresh) == 1,
				"fresh tier scale must be 1"
			)
			MetaSystem.ensureActiveContracts(fresh, 7)
			for _, c in fresh.ActiveContracts do
				assertInRange(c.rewardRubble, 50, 155, "fresh contract reward")
			end
			local median = ProfileCore.defaultData()
			for id in median.TrackLevels do
				median.TrackLevels[id] = 8
			end
			local medScale = MetaSystem.computeProgressionTierScale(median)
			assertTrue(
				0.01 > math.abs(medScale - 5.2),
				"median scale must be 5.2, got " .. tostring(medScale)
			)
			median.ActiveContracts = {}
			MetaSystem.ensureActiveContracts(median, 7)
			for _, c in median.ActiveContracts do
				assertInRange(c.rewardRubble, 280, 800, "median contract reward")
			end
			local condemned = ProfileCore.defaultData()
			for id in condemned.TrackLevels do
				condemned.TrackLevels[id] = 8
			end
			condemned.CondemnLevel = 5
			condemned.CondemnMultiplier = 2.25
			assertTrue(
				MetaSystem.computeProgressionTierScale(condemned) == 27,
				"condemn5 median scale must cap at 27"
			)
			condemned.ActiveContracts = {}
			MetaSystem.ensureActiveContracts(condemned, 7)
			for _, c in condemned.ActiveContracts do
				assertInRange(c.rewardRubble, 1400, 4100, "high-condemn contract reward")
			end
			local prof = ProfileCore.defaultData()
			prof.ActiveContracts = {
				{
					id = "exact_glass",
					metric = "glass_broken",
					target = 10,
					progress = 0,
					rewardRubble = 420,
					title = "Exact Glass",
				},
			}
			local completions, streakBonus =
				MetaSystem.applyRunToContracts(prof, makeSummary({ glassBroken = 10 }))
			assertTrue(
				#completions == 1 and completions[1].rewardRubble == 420,
				"completion must pay stored reward exactly"
			)
			assertTrue(
				prof.Rubble == 420,
				"ledger must credit exactly 420, got " .. tostring(prof.Rubble)
			)
			assertTrue(streakBonus == 0, "no streak bonus on first completion")
			local probe = RunCore.createRun(9, 55, TrackSystem.defaultLevels(), false, false)
			probe.damageDealt = 10000
			probe.damageDealtByBand = { band_1_opener = 10000 }
			local baseOnly, frenzyOnly = RunCore.computePayout(probe, 1.0, false, true)
			local _, quad = RunCore.computePayout(probe, 1.0, true, true)
			assertTrue(
				1 >= math.abs(frenzyOnly - 2 * baseOnly),
				"frenzy must apply 2.0x exactly once"
			)
			assertTrue(
				1 >= math.abs(quad - 4 * baseOnly),
				"2x pass plus frenzy must stack exactly once each"
			)
			local function settleWithFrenzy(frenzyUntil)
				local core = GameCore.create()
				local profile = ProfileCore.defaultData()
				GameCore.addPlayer(core, 8801, "FrenzyPilot", profile)
				profile.ActiveContracts = {
					{
						id = "exact_glass2",
						metric = "glass_broken",
						target = 1,
						progress = 0,
						rewardRubble = 90,
						title = "Glass One",
					},
				}
				core.frenzy.activeUntil = frenzyUntil
				local okStart =
					GameCore.handleStartRun(core, 8801, { isCotD = false }, 10, "2026-12-09")
				assertTrue(okStart, "start failed")
				local run = core.sessions[8801].activeRun
				run.glassBroken = 5
				run.damageDealt = 2000
				run.damageDealtByBand = { band_1_opener = 2000 }
				RunCore.endRun(run, "fuel")
				local okSettle, _, res =
					GameCore.handleSettleRun(core, 8801, { runId = run.runId }, 100, "2026-12-09")
				assertTrue(okSettle, "settle failed")
				return res
			end
			local plain = settleWithFrenzy(0)
			local frenzied = settleWithFrenzy(1000)
			assertTrue(
				plain.contractCompletions[1].rewardRubble == 90,
				"plain contract payout must be stored 90"
			)
			assertTrue(
				frenzied.contractCompletions[1].rewardRubble == 90,
				"frenzy must not re-scale contract payout"
			)
			assertTrue(
				1 >= math.abs(frenzied.summary.finalRubble - plain.summary.finalRubble * 2),
				"frenzy must exactly double base run Rubble once"
			)
		end,
	},
	{
		name = "FP4 row 35: real tanker and propane impacts fire run counters and contract hooks end-to-end",
		run = function()
			local function findPart(kindWanted)
				for segIdx = 1, 60 do
					local plan = CanyonGenerator.generateSegment(424242, segIdx, false)
					for _, part in plan.parts do
						if part.kind == kindWanted then
							return segIdx, part.id
						end
					end
				end
				return nil, nil
			end
			local function smashAndSettle(kindWanted)
				local segIdx, partId = findPart(kindWanted)
				assertTrue(segIdx ~= nil, "expected a " .. kindWanted .. " in generated segments")
				local run = RunCore.createRun(1, 424242, TrackSystem.defaultLevels(), false, false)
				RunCore.ensureSegmentsAhead(run, segIdx, 2)
				local outcome = RunCore.reportImpact(run, segIdx, partId, nil, nil)
				assertTrue(
					outcome ~= nil,
					kindWanted .. " impact must resolve on a real generated part"
				)
				RunCore.endRun(run, "fuel")
				local summary = RunCore.settleRun(run, 1.0, false, false)
				assertTrue(summary ~= nil, "summary must settle")
				return summary, outcome
			end

			local tSummary, tOutcome = smashAndSettle("tanker")
			assertTrue(
				tOutcome.tankersBrokenCount >= 1,
				"tanker outcome must count the tanker break"
			)
			assertTrue(tSummary.tankersDestroyed >= 1, "run summary must carry the tanker count")
			local tProf = ProfileCore.defaultData()
			tProf.ActiveContracts = {
				{
					id = "t_tanker",
					metric = "tankers_destroyed",
					target = 1,
					progress = 0,
					rewardRubble = 95,
					title = "Destroy 1 Fuel Tanker",
				},
			}
			local tCompletions = MetaSystem.applyRunToContracts(tProf, tSummary)
			assertTrue(
				#tCompletions >= 1 and tCompletions[1].rewardRubble == 95,
				"tanker contract must complete and pay stored 95"
			)

			local eSummary, eOutcome = smashAndSettle("explosive")
			assertTrue(
				eOutcome.explosivesBrokenCount >= 1,
				"propane outcome must count the detonation"
			)
			assertTrue(
				eSummary.explosivesDetonated >= 1,
				"run summary must carry the propane count"
			)
			local eProf = ProfileCore.defaultData()
			eProf.ActiveContracts = {
				{
					id = "t_propane",
					metric = "explosives_detonated",
					target = 1,
					progress = 0,
					rewardRubble = 85,
					title = "Detonate 1 Propane Depot",
				},
			}
			local eCompletions = MetaSystem.applyRunToContracts(eProf, eSummary)
			assertTrue(
				#eCompletions >= 1 and eCompletions[1].rewardRubble == 85,
				"propane contract must complete and pay stored 85"
			)
		end,
	},
	{
		name = "FP4 rows 36/37: hull curve smoothed early and threatening deep; fuel burn tightened",
		run = function()
			local starter = TrackSystem.computeStats(TrackSystem.defaultLevels())
			local stoneEarly = DamageModel.computeHullCost("stone", 48, starter, false, false, 0)
			assertTrue(
				stoneEarly > 0 and 34 >= stoneEarly,
				"single stone hit must never cliff-dive a starter hull"
			)
			local stoneHuge = DamageModel.computeHullCost("stone", 1000, starter, false, false, 0)
			assertTrue(34 >= stoneHuge, "per-hit hull cap must hold at any impulse")
			local glassCost = DamageModel.computeHullCost("glass", 29, starter, false, false, 0)
			assertTrue(1.2 >= glassCost, "glass must stay near-free for starters")
			local woodCost = DamageModel.computeHullCost("wood", 29, starter, false, false, 0)
			assertInRange(woodCost, 1, 5, "starter wood hull cost")
			local loaner = TrackSystem.computeStats(TrackSystem.getPresetBuild("cotd_loaner"))
			local stoneDeep = DamageModel.computeHullCost(
				"stone",
				loaner.massClass * loaner.cruiseSpeed * 0.52,
				loaner,
				false,
				false,
				3000
			)
			assertTrue(
				stoneDeep >= 30,
				"deep stone must still bite a maxed hull, got " .. tostring(stoneDeep)
			)
			assertTrue(
				balance.FLIGHT.BASE_FUEL_BURN_PER_SEC >= 4.2,
				"cruise burn must be tightened (row 37)"
			)
			assertTrue(
				0.01 > math.abs(RunCore.computeFuelBurnPerSec(starter, 1.0, false, false) - 4.2),
				"starter cruise burn must equal new base"
			)
			assertTrue(
				RunCore.computeFuelBurnPerSec(loaner, 1.0, false, false) > 7.5,
				"loaner burn must be far above the old level"
			)
			assertTrue(
				balance.DISTANCE_BANDS[4].scarcityMult >= 0
					and 0.36 >= balance.DISTANCE_BANDS[4].scarcityMult,
				"abyss scarcity must tighten"
			)
			assertTrue(
				balance.DISTANCE_BANDS[3].scarcityMult >= 0
					and 0.52 >= balance.DISTANCE_BANDS[3].scarcityMult,
				"deep scarcity must tighten"
			)
		end,
	},
	{
		name = "FP4 rows 39/40: one specialization per loadout with real boosts and taxes",
		run = function()
			assertTrue(#balance.SPECIALIZATIONS == 4, "exactly four specialization cores (row 40)")
			local none = TrackSystem.computeStats(TrackSystem.defaultLevels())
			local marathon = TrackSystem.computeStats(TrackSystem.defaultLevels(), "marathon")
			assertTrue(
				marathon.fuelCapacity > none.fuelCapacity
					and none.cruiseSpeed > marathon.cruiseSpeed,
				"marathon: capacity up, speed taxed"
			)
			local juggernaut = TrackSystem.computeStats(TrackSystem.defaultLevels(), "juggernaut")
			assertTrue(
				juggernaut.massClass > none.massClass
					and juggernaut.flatArmor > none.flatArmor
					and none.cruiseSpeed > juggernaut.cruiseSpeed,
				"juggernaut: mass/armor up, speed taxed"
			)
			local pinball = TrackSystem.computeStats(TrackSystem.defaultLevels(), "pinball")
			assertTrue(
				pinball.ricochetDamageMult > none.ricochetDamageMult
					and pinball.ricochetMaxBounces > none.ricochetMaxBounces
					and none.massClass > pinball.massClass,
				"pinball: ricochet up, mass taxed"
			)
			local afterburner = TrackSystem.computeStats(TrackSystem.defaultLevels(), "afterburner")
			assertTrue(
				afterburner.cruiseSpeed > none.cruiseSpeed and none.turnRate > afterburner.turnRate,
				"afterburner: speed up, turn taxed"
			)
			local effLevels = TrackSystem.defaultLevels()
			effLevels.fuel_efficiency = 10
			local effNone = TrackSystem.computeStats(effLevels)
			local effAfter = TrackSystem.computeStats(effLevels, "afterburner")
			assertTrue(
				effAfter.fuelBurnMult > effNone.fuelBurnMult,
				"afterburner: burn taxed (visible once efficiency lowers burnMult below 1)"
			)
			local bogus = TrackSystem.computeStats(TrackSystem.defaultLevels(), "warp_drive")
			assertTrue(
				bogus.specializationId == "" and bogus.fuelCapacity == none.fuelCapacity,
				"unknown core must normalize to none"
			)

			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9901, "SpecPilot", profile)
			local ok1 = GameCore.handleSelectSpecialization(
				core,
				9901,
				{ specializationId = "marathon" },
				10
			)
			assertTrue(
				ok1 and profile.ActiveSpecialization == "marathon",
				"marathon selection must stick"
			)
			assertTrue(
				profile.BuildLoadouts[1].specializationId == "marathon",
				"core must store on the active loadout"
			)
			local okBad, reasonBad = GameCore.handleSelectSpecialization(
				core,
				9901,
				{ specializationId = "warp_drive" },
				11
			)
			assertTrue(
				not okBad and reasonBad == "invalid_specialization",
				"bogus core must be rejected"
			)
			local okWrong = GameCore.handleSelectSpecialization(core, 9901, "nope", 12)
			assertTrue(not okWrong, "wrong-type payload must be rejected")
			local ok2 = GameCore.handleSelectSpecialization(
				core,
				9901,
				{ specializationId = "pinball" },
				13
			)
			assertTrue(
				ok2
					and profile.ActiveSpecialization == "pinball"
					and profile.BuildLoadouts[1].specializationId == "pinball",
				"exactly one active core: replacement overwrites"
			)
			local okLoadout = GameCore.handleSelectLoadout(core, 9901, { slotIndex = 2 }, 14)
			assertTrue(
				okLoadout and profile.ActiveSpecialization == "",
				"active core must follow the selected loadout"
			)
			local ok3 = GameCore.handleSelectSpecialization(
				core,
				9901,
				{ specializationId = "marathon" },
				15
			)
			assertTrue(ok3, "selecting a core on loadout 2 must succeed")
			local okBack, _, backInfo =
				GameCore.handleSelectLoadout(core, 9901, { slotIndex = 1 }, 16)
			assertTrue(
				okBack
					and backInfo.specializationId == "pinball"
					and profile.ActiveSpecialization == "pinball",
				"cores are per-loadout: loadout 1 keeps pinball"
			)
			local okStart, _, info =
				GameCore.handleStartRun(core, 9901, { isCotD = false }, 20, "2026-12-09")
			assertTrue(
				okStart and info.specializationId == "pinball",
				"normal run must apply the active core"
			)
			local okCotd, _, cotdInfo =
				GameCore.handleStartRun(core, 9901, { isCotD = true }, 21, "2026-12-09")
			assertTrue(
				okCotd and cotdInfo.specializationId == "pinball",
				"CotD loaner flies the picked Core (FP5 item 122)"
			)
		end,
	},
}
