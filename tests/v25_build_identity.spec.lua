--!nonstrict
--[[
	FP5 Section 5 spec (items 101-125): Specialization Cores, Cross-Track
	Synergies, tier-behavior cadence rules (Ablative recharge, Nano-Hull
	speed gate, Shockwave recharge, Afterburner/Thermal Surge/Vectored
	visuals), Build Archetype + Radar + Power badges, TEST FLIGHT, Upgrade
	Recommendation, per-track fittings, Tier 5 Prestige chassis, +2/condemn
	caps, Compare Loadouts, per-loadout cosmetics, next-tier tab teaser,
	Build Tips, dead-level audit, loaner Core picks, Evolution modal,
	free Core swaps, and the blueprint grid -- pure rules plus live
	RunCore/GameCore/RaceCore integrations and client source checks.
]]

local fs = require("@lune/fs")
local balance = require("../src/shared/balance")
local DamageModel = require("../src/shared/DamageModel")
local DestructionPhysics = require("../src/shared/DestructionPhysics")
local FlightFeel = require("../src/shared/FlightFeel")
local FlightMechanics = require("../src/shared/FlightMechanics")
local GarageLayout = require("../src/shared/GarageLayout")
local GameCore = require("../src/shared/GameCore")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RaceCore = require("../src/shared/RaceCore")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

local function assertTrue(cond, msg)
	if not cond then
		error(msg or "assertion failed")
	end
end

local function assertEq(got, want, msg)
	if got ~= want then
		error(
			string.format("%s (got %s, want %s)", msg or "mismatch", tostring(got), tostring(want))
		)
	end
end

local function assertNear(got, want, tol, msg)
	if tol >= math.abs(got - want) then
		return
	end
	error(
		string.format(
			"%s (got %s, want %s +/- %s)",
			msg or "near",
			tostring(got),
			tostring(want),
			tostring(tol)
		)
	)
end

local function readSrc(path)
	return fs.readFile(path)
end

local function contains(src, needle, msg)
	assertTrue(string.find(src, needle, 1, true) ~= nil, msg)
end

local function levelsWith(overrides)
	local levels = TrackSystem.defaultLevels()
	for k, v in overrides do
		levels[k] = v
	end
	return levels
end

local function intent(overrides)
	local it = { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false }
	if overrides ~= nil then
		for k, v in overrides do
			it[k] = v
		end
	end
	return it
end

local function findPart(run, materialId)
	for segIdx = 1, 6 do
		local runtime = run.runtimes[segIdx]
		if runtime ~= nil then
			for _, partId in runtime.partOrder do
				local ps = runtime.parts[partId]
				if ps ~= nil and not ps.broken and ps.spec.materialId == materialId then
					return segIdx, partId
				end
			end
		end
	end
	return nil, nil
end

return {
	{
		name = "FP5 item 101: four Cores with FP5 effects, names, tips and aliases",
		run = function()
			assertEq(#balance.SPECIALIZATIONS, 4, "exactly four Specialization Cores")
			assertEq(balance.SPECIALIZATIONS_BY_ID.marathon.name, "Marathon Core", "Marathon name")
			assertEq(
				balance.SPECIALIZATIONS_BY_ID.juggernaut.name,
				"Battering Core",
				"Battering name"
			)
			assertEq(balance.SPECIALIZATIONS_BY_ID.pinball.name, "Pinball Core", "Pinball name")
			assertEq(
				balance.SPECIALIZATIONS_BY_ID.afterburner.name,
				"Interceptor Core",
				"Interceptor name"
			)
			-- Item 119: every Core carries a distinct one-line Build Tip.
			local tips = {}
			for _, def in balance.SPECIALIZATIONS do
				assertTrue(
					type(def.tip) == "string" and def.tip ~= "",
					"tip present for " .. def.id
				)
				assertTrue(tips[def.tip] == nil, "tips are distinct")
				tips[def.tip] = true
			end
			assertEq(
				TrackSystem.normalizeSpecializationId("battering"),
				"juggernaut",
				"Battering alias"
			)
			assertEq(
				TrackSystem.normalizeSpecializationId("interceptor"),
				"afterburner",
				"Interceptor alias"
			)
			assertEq(
				TrackSystem.normalizeSpecializationId("warp"),
				"",
				"bogus core normalizes empty"
			)

			local none = TrackSystem.computeStats(TrackSystem.defaultLevels())
			-- Marathon: +20% Fuel Cell restore, +15% Updraft lift, deep burn.
			local marathon = TrackSystem.computeStats(TrackSystem.defaultLevels(), "marathon")
			assertNear(
				marathon.cellPotencyMult / none.cellPotencyMult,
				1.20,
				0.001,
				"Marathon cell restore +20%"
			)
			assertNear(marathon.updraftLiftMult, 1.15, 0.001, "Marathon updraft lift +15%")
			assertNear(marathon.highBandBurnMult, 0.90, 0.001, "Marathon high-band burn mult")
			-- Battering: -30% heavy hull cost, +35% splash, longer shrapnel.
			local battering = TrackSystem.computeStats(
				levelsWith({ splash_radius = 10, max_integrity = 20 }),
				"juggernaut"
			)
			local plainSplash =
				TrackSystem.computeStats(levelsWith({ splash_radius = 10, max_integrity = 20 }))
			assertNear(battering.heavyHullCostMult, 0.70, 0.001, "Battering heavy hull mult")
			assertNear(
				battering.splashRadius / plainSplash.splashRadius,
				1.35,
				0.001,
				"Battering splash +35%"
			)
			assertNear(battering.shrapnelRangeMult, 1.5, 0.001, "Battering shrapnel range")
			assertTrue(
				DestructionPhysics.shrapnelEligible(3.0, 50, 5, battering.shrapnelRangeMult),
				"Battering shrapnel reaches 50 studs ahead"
			)
			assertTrue(
				not DestructionPhysics.shrapnelEligible(3.0, 50, 5, 1.0),
				"plain shrapnel stops at 40 studs"
			)
			-- Pinball: +50% ricochet damage, +2 bounces, faster banking.
			local pinball = TrackSystem.computeStats(TrackSystem.defaultLevels(), "pinball")
			assertNear(
				pinball.ricochetDamageMult / none.ricochetDamageMult,
				1.50,
				0.001,
				"Pinball ricochet +50%"
			)
			assertEq(pinball.ricochetMaxBounces - none.ricochetMaxBounces, 2, "Pinball +2 bounces")
			assertNear(
				FlightMechanics.bankingDuration(false, true),
				0.525,
				0.001,
				"Pinball banking window"
			)
			assertTrue(
				FlightMechanics.bankingSteerMult(true, false, true)
					> FlightMechanics.bankingSteerMult(true, false, false),
				"Pinball steers faster while banking"
			)
			-- Interceptor: +20% top speed, 1.5x brake recharge, +25% Sky Ring.
			local interceptor = TrackSystem.computeStats(TrackSystem.defaultLevels(), "afterburner")
			assertNear(
				interceptor.cruiseSpeed / none.cruiseSpeed,
				1.20,
				0.001,
				"Interceptor top speed +20%"
			)
			assertNear(interceptor.airBrakeRegenMult, 1.5, 0.001, "Interceptor brake regen 1.5x")
			assertNear(interceptor.skyBonusMult, 1.25, 0.001, "Interceptor Sky Ring +25%")
			local capState = { charge = 0, overheatedRemaining = 0, wasHeld = false }
			local fastState = FlightMechanics.stepCapacitor(capState, false, 0.25, 1.5)
			local slowState = FlightMechanics.stepCapacitor(capState, false, 0.25, 1.0)
			assertTrue(fastState.charge > slowState.charge, "Interceptor capacitor refills faster")
			-- Live hull twin: Battering stone cost is at most 75% of plain.
			local plainStone =
				DamageModel.computeHullCost("stone", 300, plainSplash, false, false, 0)
			local batStone = DamageModel.computeHullCost("stone", 300, battering, false, false, 0)
			assertTrue(
				plainStone > batStone
					and batStone / plainStone >= 0.60
					and 0.75 >= batStone / plainStone,
				"Battering stone hull cost cut"
			)
		end,
	},
	{
		name = "FP5 items 101/122: Marathon cells and Interceptor Sky Rings pay live; CotD loaner Core pick",
		run = function()
			-- Live Fuel Cell restore: Marathon pays 1.2x the plain twin.
			local function fuelApplied(specId)
				local run =
					RunCore.createRun(1, 777, TrackSystem.defaultLevels(), false, false, specId)
				RunCore.ensureSegmentsAhead(run, 1, 24)
				for segIdx = 1, 24 do
					local seg = run.segments[segIdx]
					if seg ~= nil then
						for _, slot in seg.pickups do
							if slot.kind == "fuel" then
								local ok, _, applied = RunCore.collectPickup(run, slot.id, segIdx)
								assertTrue(ok, "fuel cell collects")
								return applied, slot.value
							end
						end
					end
				end
				error("no fuel slot found in sample")
			end
			local plainApplied, fuelValue = fuelApplied(nil)
			local marathonApplied = fuelApplied("marathon")
			assertNear(plainApplied, fuelValue * 1.0, 0.01, "plain cell restore equals slot value")
			assertNear(
				marathonApplied / plainApplied,
				1.20,
				0.01,
				"Marathon live cell restore +20%"
			)

			-- Live Sky Ring: Interceptor banks 1.25x ring Rubble.
			local function skyBanked(specId)
				local run =
					RunCore.createRun(2, 778, TrackSystem.defaultLevels(), false, false, specId)
				RunCore.ensureSegmentsAhead(run, 1, 10)
				for segIdx = 1, 10 do
					local seg = run.segments[segIdx]
					if seg ~= nil and seg.skyBonusRing ~= nil then
						local ring = seg.skyBonusRing
						run.pos = { ring.position[1], ring.position[2], ring.position[3] }
						run.distance = math.max(0, -ring.position[3])
						local before = run.bankedScorePickups
						RunCore.step(run, 0.1, intent())
						assertTrue(run.stepEvents.skyBonus ~= nil, "sky ring collected live")
						return run.bankedScorePickups - before, ring.rubble
					end
				end
				error("no sky ring found in sample")
			end
			local plainSky, ringValue = skyBanked(nil)
			local fastSky = skyBanked("afterburner")
			assertNear(plainSky, ringValue, 0.6, "plain Sky Ring pays face value")
			assertNear(fastSky / plainSky, 1.25, 0.02, "Interceptor Sky Ring pays +25%")

			-- CotD loaner Core pick (pure RunCore + GameCore validation).
			local cotdRun =
				RunCore.createRun(3, 779, TrackSystem.defaultLevels(), false, true, "pinball")
			assertEq(cotdRun.specializationId, "pinball", "CotD loaner flies the picked Core")
			local cotdPlain =
				RunCore.createRun(4, 779, TrackSystem.defaultLevels(), false, true, nil)
			assertTrue(
				cotdRun.stats.ricochetDamageMult > cotdPlain.stats.ricochetDamageMult,
				"CotD loaner Core changes loaner stats"
			)
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 7701, "LoanerPilot", profile)
			local okPick, _, pickInfo = GameCore.handleStartRun(
				core,
				7701,
				{ isCotD = true, loanerSpecializationId = "marathon" },
				10,
				"2026-12-09"
			)
			assertTrue(
				okPick and pickInfo.specializationId == "marathon",
				"CotD pick marathon applies"
			)
			local okBad, reasonBad = GameCore.handleStartRun(
				core,
				7701,
				{ isCotD = true, loanerSpecializationId = "warp" },
				11,
				"2026-12-09"
			)
			assertTrue(
				not okBad and reasonBad == "invalid_specialization",
				"bogus loaner Core rejected"
			)

			-- Equalized race loaner flies the picked Core too.
			local match = RaceCore.createMatch("spec_loaner_core", "ffa", false, 4242, 1, {
				{ userId = 771, name = "Ram", specializationId = "juggernaut" },
				{ userId = 772, name = "Fast", specializationId = "afterburner" },
			}, 500)
			assertEq(
				match.racers[771].run.specializationId,
				"juggernaut",
				"race loaner Battering Core"
			)
			assertEq(
				match.racers[772].run.specializationId,
				"afterburner",
				"race loaner Interceptor Core"
			)
			local podium = RaceCore.buildPodium(match)
			assertTrue(
				type(podium.entries[1].powerBadge) == "string"
					and string.find(podium.entries[1].powerBadge, "POWER", 1, true) ~= nil,
				"Podium rows carry the Power badge (item 121)"
			)
		end,
	},
	{
		name = "FP5 item 102: synergy badges at Lv10 pairs, Slipstream burn, Juggernaut stone restore",
		run = function()
			local none = TrackSystem.getUnlockedSynergies(TrackSystem.defaultLevels())
			assertTrue(
				not none.slipstream and not none.juggernaut_synergy,
				"no synergies on a fresh rocket"
			)
			assertTrue(
				TrackSystem.getUnlockedSynergies(levelsWith({ tank_capacity = 9, turn_rate = 12 })).slipstream
					== nil,
				"Slipstream needs BOTH at 10"
			)
			local both = levelsWith({
				tank_capacity = 10,
				turn_rate = 10,
				max_integrity = 10,
				mass_class = 10,
			})
			local syn = TrackSystem.getUnlockedSynergies(both)
			assertTrue(
				syn.slipstream and syn.tough_tanks and syn.hot_lance and syn.juggernaut_synergy,
				"four pair badges unlock at 10/10"
			)
			assertTrue(
				TrackSystem.computeStats(both).synergies.slipstream == true,
				"stats expose synergy flags"
			)

			-- Slipstream: +10% efficiency at high throttle only.
			local cruiseStats = TrackSystem.computeStats(levelsWith({ tank_capacity = 10 }))
			local fastStats =
				TrackSystem.computeStats(levelsWith({ tank_capacity = 10, turn_rate = 10 }))
			local cruiseBurn = RunCore.computeFuelBurnPerSec(cruiseStats, 1.3, false, false)
			local slipBurn = RunCore.computeFuelBurnPerSec(fastStats, 1.3, false, false)
			assertNear(slipBurn / cruiseBurn, 0.90, 0.01, "Slipstream burns 10% less at high speed")
			local slipLow = RunCore.computeFuelBurnPerSec(fastStats, 1.0, false, false)
			local cruiseLow = RunCore.computeFuelBurnPerSec(cruiseStats, 1.0, false, false)
			assertNear(slipLow / cruiseLow, 1.0, 0.01, "Slipstream idle at cruise throttle")

			-- Juggernaut: shattering stone restores +5% Air-Brake capacitor.
			local levels = levelsWith({ mass_class = 10, max_integrity = 10 })
			local run = RunCore.createRun(5, 780, levels, false, false)
			run.speed = 200
			run.airBrakeCharge = 1.0
			local segIdx, partId = findPart(run, "stone")
			assertTrue(segIdx ~= nil, "stone part found for Juggernaut live case")
			local outcome = RunCore.reportImpact(run, segIdx, partId, nil, { 0, 0, 1 })
			assertTrue(outcome ~= nil and outcome.appliedDamage > 0, "stone hit lands")
			local brokeStone = false
			for _, brokenId in outcome.newlyBrokenIds do
				local bp = run.runtimes[segIdx].parts[brokenId]
				if bp ~= nil and bp.spec.materialId == "stone" then
					brokeStone = true
				end
			end
			assertTrue(brokeStone, "stone actually shattered")
			assertTrue(outcome.usedJuggernautSynergy == true, "Juggernaut synergy fired")
			assertEq(run.juggernautSynergyRestores, 1, "Juggernaut restore counted")
			assertNear(run.airBrakeCharge, 1.0 + 3.0 * 0.05, 0.001, "capacitor restored +5%")
		end,
	},
	{
		name = "FP5 items 103/104/108: Afterburner diamonds, Thermal Surge ribbons, Vectored fin articulation",
		run = function()
			assertTrue(
				FlightFeel.afterburnerActive(1.65, false, false),
				"full throttle engages Afterburner"
			)
			assertTrue(
				not FlightFeel.afterburnerActive(1.0, false, false),
				"cruise throttle does not"
			)
			local yaw0, pitch0 = FlightFeel.vectorFinDeflectionRad(0, 0)
			assertNear(yaw0, 0, 0.001, "vector fins neutral at zero steer")
			assertNear(pitch0, 0, 0.001, "vector fins neutral at zero pitch")
			local yawMax, pitchMax = FlightFeel.vectorFinDeflectionRad(10, -10)
			assertNear(yawMax, 0.6, 0.001, "vector fin yaw clamps at 0.6 rad")
			assertNear(pitchMax, -0.6, 0.001, "vector fin pitch clamps at -0.6 rad")
			local yawMid = FlightFeel.vectorFinDeflectionRad(0.2, 0)
			assertTrue(yawMid > 0.3 and 0.4 > yawMid, "vector fins articulate with steer")

			-- Thermal Surge: riding an Updraft lights the 3s ribbon timer.
			local levels = levelsWith({ tank_capacity = 20, fuel_efficiency = 20 })
			local run = RunCore.createRun(6, 781, levels, false, false)
			assertTrue(
				run.stats.behaviors.engine_thermal_surge == true,
				"Thermal Surge unlocked at Engine 40"
			)
			RunCore.ensureSegmentsAhead(run, 1, 30)
			local vent = nil
			for segIdx = 1, 30 do
				local seg = run.segments[segIdx]
				if seg ~= nil and #seg.updrafts > 0 then
					vent = seg.updrafts[1]
					break
				end
			end
			assertTrue(vent ~= nil, "updraft found for Thermal Surge case")
			run.pos = { vent.position[1], vent.position[2], vent.position[3] }
			run.distance = math.max(0, -vent.position[3])
			RunCore.step(run, 0.1, intent())
			assertTrue(run.thermalSurgeRemaining > 2.5, "Thermal Surge ribbons armed for 3s")

			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "AfterburnerShock_", "shock diamonds present (item 103)")
			contains(rv, "190, 235, 255", "diamonds are blue-white (item 103)")
			contains(rv, "ThermalSurgeRibbon", "thermal ribbons present (item 104)")
			contains(rv, "VectorFinL", "articulating vector fins present (item 108)")
			contains(rv, "vectorFinDeflectionRad", "fin deflection math wired (item 108)")
			local fc = readSrc("src/client/FlightController.lua")
			contains(fc, "latestThermalSurge", "FlightController feeds Thermal Surge (item 104)")
			contains(
				fc,
				"latestVectoredUnlocked",
				"FlightController feeds Vectored fins (item 108)"
			)
		end,
	},
	{
		name = "FP5 items 105/106/107: Ablative per-1000m recharge, Nano-Hull speed gate, Shockwave recharge",
		run = function()
			-- Item 105: Ablative Plating recharges every 1,000m.
			local ablRun =
				RunCore.createRun(7, 782, levelsWith({ max_integrity = 8 }), false, false)
			assertTrue(ablRun.stats.behaviors.hull_ablative == true, "Ablative unlocked at Hull 8")
			ablRun.ablativeAvailable = false
			ablRun.distance = 990
			ablRun.pos = { 0, 22, -990 }
			local recharged = false
			for _ = 1, 6 do
				RunCore.step(ablRun, 0.1, intent())
				if ablRun.stepEvents.ablativeRecharged == true then
					recharged = true
				end
			end
			assertTrue(recharged, "Ablative recharge fired at 1,000m")
			assertTrue(ablRun.ablativeAvailable, "Ablative charge restored")
			assertEq(ablRun.ablativeRecharges, 1, "one recharge counted")
			assertEq(ablRun.nextAblativeRechargeAt, 2000, "next recharge armed at 2,000m")

			-- Item 106: Nano-Hull Patch only flows above 90 m/s, capped 0.5%/s.
			local nanoLevels =
				levelsWith({ throttle_power = 20, hull_regen = 20, max_integrity = 20 })
			local nanoRun = RunCore.createRun(8, 783, nanoLevels, false, false)
			assertTrue(nanoRun.stats.cruiseSpeed > 90, "nano build cruises above 90 m/s")
			nanoRun.integrity = 50
			for _ = 1, 10 do
				RunCore.step(nanoRun, 0.1, intent({ throttle = 1.0 }))
			end
			assertTrue(nanoRun.integrity > 50, "Nano-Hull regen flows at speed")
			local capPerStep = nanoRun.maxIntegrity * 0.005 * 0.1
			local sawCleanStep = false
			for _ = 1, 30 do
				nanoRun.integrity = 50
				RunCore.step(nanoRun, 0.1, intent({ throttle = 1.0 }))
				local shieldGrabbed = false
				for _, pk in nanoRun.stepEvents.pickups do
					if pk.kind == "shield" then
						shieldGrabbed = true
					end
				end
				if not shieldGrabbed then
					assertTrue(
						capPerStep + 0.001 >= nanoRun.integrity - 50,
						"regen stays under the 0.5%/s cap per step"
					)
					sawCleanStep = true
					break
				end
			end
			assertTrue(sawCleanStep, "found a pickup-free nano step to measure")
			local slowRun = RunCore.createRun(9, 784, levelsWith({ hull_regen = 20 }), false, false)
			slowRun.integrity = 50
			for _ = 1, 10 do
				RunCore.step(slowRun, 0.1, intent({ throttle = 0.5 }))
			end
			assertNear(slowRun.integrity, 50, 0.001, "no crawl-healing at slow flight")
			local brakeRun = RunCore.createRun(10, 785, nanoLevels, false, false)
			brakeRun.integrity = 50
			for _ = 1, 20 do
				RunCore.step(brakeRun, 0.1, intent({ throttle = 1.0, airBrake = true }))
			end
			local sawBrakeStep = false
			for _ = 1, 8 do
				brakeRun.pos = { 0, 45, brakeRun.pos[3] }
				brakeRun.integrity = 50
				RunCore.step(brakeRun, 0.1, intent({ throttle = 1.0, airBrake = true }))
				if #brakeRun.stepEvents.impacts == 0 and brakeRun.airBrakeActive then
					assertNear(brakeRun.integrity, 50, 0.001, "no regen while Air-Braking")
					sawBrakeStep = true
					break
				end
			end
			assertTrue(sawBrakeStep, "found a clean Air-Brake step to measure")

			-- Item 107: Shockwave recharges on the 10th hit at 5x Chain.
			local swRun = RunCore.createRun(11, 786, levelsWith({ mass_class = 8 }), false, false)
			assertTrue(
				swRun.stats.behaviors.warhead_shockwave == true,
				"Shockwave unlocked at Warhead 8"
			)
			swRun.speed = 100
			swRun.chainHits = 9
			swRun.lastHitTime = swRun.elapsed
			local gSeg, gPart = findPart(swRun, "glass")
			assertTrue(gSeg ~= nil, "glass part found for Shockwave case")
			local swOutcome = RunCore.reportImpact(swRun, gSeg, gPart, nil, { 0, 0, 1 })
			assertTrue(swOutcome ~= nil and swOutcome.appliedDamage > 0, "10th-hit impact lands")
			assertEq(swRun.chainHits, 10, "chain hits reached 10")
			assertTrue(swRun.chainMultiplier >= 5, "chain at 5x")
			assertTrue(swOutcome.shockwaveRecharged == true, "Shockwave recharged at hit 10")
			assertTrue(swRun.shockwaveAvailable, "Shockwave ready again after recharge")
			assertEq(swRun.shockwavesRecharged, 1, "one Shockwave recharge counted")
		end,
	},
	{
		name = "FP5 items 109/110/121: Archetype labels, Radar profile, Power badge",
		run = function()
			assertEq(
				TrackSystem.buildArchetypeLabel(TrackSystem.defaultLevels(), nil),
				"Cardboard Rookie",
				"rookie label"
			)
			assertEq(
				TrackSystem.buildArchetypeLabel(TrackSystem.defaultLevels(), "marathon"),
				"Long-Haul Cruiser",
				"Marathon label"
			)
			assertEq(
				TrackSystem.buildArchetypeLabel(TrackSystem.defaultLevels(), "juggernaut"),
				"Heavy Rammer",
				"Battering label"
			)
			assertEq(
				TrackSystem.buildArchetypeLabel(TrackSystem.defaultLevels(), "pinball"),
				"Pinball Striker",
				"Pinball label"
			)
			assertEq(
				TrackSystem.buildArchetypeLabel(TrackSystem.defaultLevels(), "afterburner"),
				"Mach Interceptor",
				"Interceptor label"
			)
			assertEq(
				TrackSystem.buildArchetypeLabel(
					levelsWith({ throttle_power = 20, tank_capacity = 10 }),
					nil
				),
				"Long-Haul Cruiser",
				"dominant Engine names the build"
			)
			assertEq(
				TrackSystem.buildArchetypeLabel(
					levelsWith({ tank_capacity = 10, turn_rate = 10 }),
					nil
				),
				"All-Rounder",
				"balanced build is an All-Rounder"
			)
			local starter =
				GarageLayout.radarProfile(TrackSystem.computeStats(TrackSystem.defaultLevels()))
			local maxed = GarageLayout.radarProfile(
				TrackSystem.computeStats(TrackSystem.getPresetBuild("cotd_loaner"))
			)
			for _, axis in { "endurance", "armor", "firepower", "agility" } do
				assertTrue(maxed[axis] > starter[axis], "radar " .. axis .. " grows when maxed")
				assertTrue(
					maxed[axis] >= 0 and 1 >= maxed[axis],
					"radar " .. axis .. " inside 0..1"
				)
			end
			assertEq(#GarageLayout.RADAR_LABELS, 4, "four radar axes")
			local badge = TrackSystem.powerBadgeText(TrackSystem.defaultLevels())
			assertTrue(
				string.find(badge, "POWER 0", 1, true) ~= nil,
				"starter power badge reads POWER 0"
			)
			local bigBadge = TrackSystem.powerBadgeText(TrackSystem.getPresetBuild("cotd_loaner"))
			assertTrue(
				string.find(bigBadge, "PRESTIGE", 1, true) ~= nil,
				"maxed build ranks PRESTIGE"
			)
			assertTrue(
				TrackSystem.totalPowerScore(TrackSystem.getPresetBuild("cotd_loaner"))
					> TrackSystem.totalPowerScore(TrackSystem.defaultLevels()),
				"power score grows with investment"
			)
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "PowerBadgePlaque", "hub pad plaque carries the badge (item 121)")
			contains(gs, "buildArchetypeLabel", "hub pad plaque carries the archetype (item 109)")
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "BuildArchetypeLabel", "Garage shows the archetype (item 109)")
			contains(shop, "RadarProfile", "Garage shows the radar bars (item 110)")
		end,
	},
	{
		name = "FP5 items 111/114/115/116/117/118/124: test flight, Tier 5, +2 caps, compare, cosmetics, teaser, free swaps",
		run = function()
			-- Item 115: +2 max levels per CONDEMN (base 20 retained).
			assertEq(
				TrackSystem.getEffectiveLineMaxLevel("tank_capacity", 0),
				20,
				"cap 20 at Condemn 0"
			)
			assertEq(
				TrackSystem.getEffectiveLineMaxLevel("tank_capacity", 1),
				22,
				"cap 22 at Condemn 1"
			)
			assertEq(
				TrackSystem.getEffectiveLineMaxLevel("tank_capacity", 2),
				24,
				"cap 24 at Condemn 2"
			)
			-- Item 114: Tier 5 Prestige morph after first CONDEMN only.
			local plainMorph = TrackSystem.computeMorph(TrackSystem.getPresetBuild("cotd_loaner"))
			assertEq(plainMorph.chassisTier, 4, "maxed non-prestige rocket is Tier 4")
			assertTrue(not plainMorph.prestigeApex, "no Prestige Apex without CONDEMN")
			local apexMorph = TrackSystem.computeMorph(TrackSystem.getPresetBuild("cotd_loaner"), 1)
			assertEq(apexMorph.chassisTier, 5, "Tier 5 after first CONDEMN")
			assertTrue(apexMorph.prestigeApex, "Prestige Apex flag set")
			assertTrue(
				string.find(apexMorph.chassisName, "Prestige", 1, true) ~= nil,
				"Prestige chassis named"
			)
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "PrestigeTrophyRing", "Tier 5 trophy ring built (item 114)")
			-- Item 118: tab teaser within 2 levels.
			local teaser = GarageLayout.nextBehaviorTeaser("engine", 6)
			assertTrue(teaser ~= nil and teaser.name == "Afterburner", "Engine teaser at sum 6")
			assertTrue(
				GarageLayout.nextBehaviorTeaser("engine", 5) == nil,
				"no teaser 3 levels out"
			)
			assertTrue(
				GarageLayout.nextBehaviorTeaser("engine", 8) == nil,
				"no teaser once unlocked"
			)
			-- Item 116: compare rows.
			local rows = GarageLayout.compareLoadoutRows(
				levelsWith({ tank_capacity = 5 }),
				"marathon",
				levelsWith({ mass_class = 7 }),
				"juggernaut"
			)
			local joined = table.concat(rows, "|")
			assertTrue(
				string.find(joined, "ENGINE: 5 vs 0", 1, true) ~= nil,
				"compare shows Engine sums"
			)
			assertTrue(
				string.find(joined, "WARHEAD: 0 vs 7", 1, true) ~= nil,
				"compare shows Warhead sums"
			)
			assertTrue(
				string.find(joined, "Battering Core", 1, true) ~= nil,
				"compare names both Cores"
			)
			-- Item 117: cosmetics ride per-Loadout.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			profile.OwnedSkins.hazard_stripe = true
			profile.OwnedSkins.chrome = true
			GameCore.addPlayer(core, 8801, "CosPilot", profile)
			local okEquip = GameCore.handleEquipCosmetic(core, 8801, "skin", "hazard_stripe", 10)
			assertTrue(okEquip, "equip Hazard on loadout 1")
			local okSave = GameCore.handleSaveLoadout(core, 8801, { slotIndex = 1 }, 10.2)
			assertTrue(okSave, "save loadout 1")
			local okTwo = GameCore.handleSelectLoadout(core, 8801, { slotIndex = 2 }, 10.4)
			assertTrue(okTwo, "switch to loadout 2")
			local okChrome = GameCore.handleEquipCosmetic(core, 8801, "skin", "chrome", 10.6)
			assertTrue(okChrome, "equip Chrome for loadout 2")
			local okBack = GameCore.handleSelectLoadout(core, 8801, { slotIndex = 1 }, 10.8)
			assertTrue(okBack, "switch back to loadout 1")
			assertEq(profile.EquippedSkin, "hazard_stripe", "Loadout 1 wears its own skin again")
			-- Item 124: free unlimited Core swaps (Rubble untouched).
			profile.Rubble = 777
			for i = 1, 12 do
				local want = if i % 2 == 1 then "marathon" else "pinball"
				local okSwap = GameCore.handleSelectSpecialization(
					core,
					8801,
					{ specializationId = want },
					20 + i * 0.5
				)
				assertTrue(okSwap, "swap " .. tostring(i) .. " allowed")
				assertEq(profile.ActiveSpecialization, want, "swap lands instantly")
			end
			assertEq(profile.Rubble, 777, "Core swaps are free")
			-- Item 111: TEST FLIGHT flags the run and its summary.
			local okTest, _, testInfo = GameCore.handleStartRun(
				core,
				8801,
				{ isCotD = false, testFlight = true },
				40,
				"2026-12-09"
			)
			assertTrue(okTest and testInfo.isTestFlight == true, "test flight flagged at launch")
			local session = core.sessions[8801]
			RunCore.endRun(session.activeRun, "fuel")
			local okSettle, _, settleInfo =
				GameCore.handleSettleRun(core, 8801, { runId = testInfo.runId }, 40.5, "2026-12-09")
			assertTrue(okSettle, "test flight settles")
			assertTrue(settleInfo.summary.isTestFlight == true, "summary remembers the test flight")
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "TestFlightButton", "Garage TEST FLIGHT button (item 111)")
			contains(shop, "CompareLoadoutsModal", "compare modal present (item 116)")
			local hud = readSrc("src/client/HudController.lua")
			contains(
				hud,
				"testFlightReturnToGarage",
				"run-end returns to Garage after test flight (item 111)"
			)
		end,
	},
	{
		name = "FP5 items 112/113/120/123/125: recommendation, track bands, dead-level audit, evolution modal, blueprint grid",
		run = function()
			-- Item 112: recommendation shimmer rules.
			assertEq(
				GarageLayout.recommendedLineId(TrackSystem.defaultLevels(), 0, 0),
				nil,
				"broke pilots get no tip"
			)
			assertEq(
				GarageLayout.recommendedLineId(TrackSystem.defaultLevels(), 35, 0),
				"tank_capacity",
				"cheapest high-value line recommended"
			)
			assertEq(
				GarageLayout.recommendedLineId(TrackSystem.defaultLevels(), 9999, 5),
				nil,
				"no recommendation after 5 runs"
			)
			-- Item 113: each track bolts its own fitting independently.
			local engMorph = TrackSystem.computeMorph(levelsWith({ tank_capacity = 20 }))
			assertTrue(
				engMorph.engineNozzleCount > 1 and engMorph.hullArmorPlates == 0,
				"Engine-only bolts nozzles, no plates"
			)
			local hullMorph = TrackSystem.computeMorph(levelsWith({ max_integrity = 20 }))
			assertTrue(
				hullMorph.hullArmorPlates > 0 and hullMorph.engineNozzleCount == 1,
				"Hull-only bolts plates, no nozzles"
			)
			local warMorph =
				TrackSystem.computeMorph(levelsWith({ mass_class = 20, splash_radius = 10 }))
			assertTrue(warMorph.warheadPayloadFins > 0, "Warhead-only bolts payload fins")
			local guiMorph =
				TrackSystem.computeMorph(levelsWith({ turn_rate = 20, magnet_radius = 10 }))
			assertTrue(guiMorph.guidanceStabilizers > 0, "Guidance-only bolts stabilizers")
			local rv = readSrc("src/client/RocketVisuals.lua")
			for _, band in { "EngineBand", "HullBand", "WarheadBand", "GuidanceBand" } do
				contains(rv, band, "track band present: " .. band)
			end
			-- Item 120: every level at Condemn 0 and Condemn 2 is perceptible.
			for _, cl in { 0, 2 } do
				local rows = TrackSystem.auditLevelDeltas(cl)
				assertEq(
					#rows,
					18 * (20 + cl * 2),
					"audit covers every line/level at condemn " .. tostring(cl)
				)
				for _, row in rows do
					assertTrue(
						row.perceptible,
						"dead level at " .. row.lineId .. " lv " .. tostring(row.level)
					)
				end
			end
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "%.3f Hull/s", "regen card shows 3dp (item 120)")
			contains(shop, "RecommendedShimmer", "recommendation shimmer wired (item 112)")
			-- Item 123: 1-second evolution modal.
			assertNear(
				GarageLayout.EVOLUTION_MODAL_SECONDS,
				1.0,
				0.001,
				"evolution modal shows for 1s"
			)
			assertTrue(
				string.find(GarageLayout.evolutionModalText(3), "TIER 3", 1, true) ~= nil,
				"evolution text names the tier"
			)
			contains(shop, "RocketEvolutionModal", "evolution modal built (item 123)")
			-- Item 125: blueprint grid spec.
			local grid = GarageLayout.blueprintGridLines()
			assertEq(#grid, 12, "blueprint grid has 7 vertical + 5 horizontal lines")
			contains(shop, "BlueprintGrid", "blueprint grid built in the Garage world (item 125)")
		end,
	},
	{
		name = "FP5 items 101-125: client/server wiring source checks",
		run = function()
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "AblativeRecharged", "GameServer forwards recharge event (item 105)")
			local boot = readSrc("src/client/ClientBootstrap.client.lua")
			contains(boot, "playAblativeRecharge", "recharge chime plays client-side (item 105)")
			local audio = readSrc("src/client/AudioController.lua")
			contains(
				audio,
				"function AudioController.playAblativeRecharge",
				"ablative chime defined (item 105)"
			)
			local hub = readSrc("src/client/ui/HubSurface.lua")
			contains(hub, "LoanerCorePicker", "Hub loaner Core picker present (item 122)")
			contains(hub, "selectedLoanerCore", "Hub picker feeds race queue (item 122)")
			local runEnd = readSrc("src/client/ui/RunEndSurface.lua")
			contains(runEnd, "powerBadge", "Podium shows power badge (item 121)")
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "BUILD TIP", "Build Tip surfaces in the Garage (item 119)")
			contains(shop, "nextBehaviorTeaser", "tab teaser wired (item 118)")
			contains(shop, "blueprintParts", "blueprint grid pulses (item 125)")
			local gc = readSrc("src/shared/GameCore.lua")
			contains(
				gc,
				"loanerSpecializationId",
				"GameCore validates loaner Core picks (item 122)"
			)
			contains(gc, "thermalSurgeActive", "tick telemetry carries Thermal Surge (item 104)")
		end,
	},
}
