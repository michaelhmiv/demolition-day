--!nonstrict
--[[
	FP5 Section 2 spec (items 26-50): flight mechanics, air-brake nuance
	and skill ceiling. Drives the pure FlightMechanics rules plus the
	RunCore/DamageModel/HitDetection/FlightFeel integrations they power,
	with source checks for client-only wiring (FlightController input
	buffer + steer config, RocketVisuals buffet/dust, GameServer event
	forwarding, ClientBootstrap stamps/audio, AudioController stings).
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local DamageModel = require("../src/shared/DamageModel")
local FlightFeel = require("../src/shared/FlightFeel")
local FlightMechanics = require("../src/shared/FlightMechanics")
local HitDetection = require("../src/shared/HitDetection")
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
	if math.abs(got - want) > tol then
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
end

local function readSrc(path)
	return fs.readFile(path)
end

local function contains(src, needle, msg)
	assertTrue(string.find(src, needle, 1, true) ~= nil, msg)
end

local function findPart(run, pred)
	for segIdx = 1, 40 do
		RunCore.ensureSegmentsAhead(run, segIdx, 2)
		local rt = run.runtimes[segIdx]
		if rt ~= nil then
			for _, pid in rt.partOrder do
				local ps = rt.parts[pid]
				if ps ~= nil and not ps.broken and pred(ps.spec) then
					return segIdx, pid
				end
			end
		end
	end
	return nil, nil
end

local function findFuelSlot(run)
	-- FP5 Section 4 reshaped early segments (forks at 3/8, clocktower at
	-- 9 for seed 4242); the first fuel slot may sit a little deeper.
	for segIdx = 1, 40 do
		RunCore.ensureSegmentsAhead(run, segIdx, 2)
		local seg = run.segments[segIdx]
		if seg ~= nil then
			for _, slot in seg.pickups do
				if slot.kind == "fuel" then
					return segIdx, slot.id
				end
			end
		end
	end
	return nil, nil
end

return {
	{
		name = "FP5 items 26/27/43/44: feathering capacitor, brake precision, throttle ramp, brake bite",
		run = function()
			local fm = balance.FLIGHT_MECHANICS
			assertEq(fm.AIR_BRAKE_CAPACITOR_SECONDS, 3, "capacitor is 3 seconds")
			local state = FlightMechanics.newCapacitorState()
			local eff = false
			for _ = 1, 4 do
				state, eff = FlightMechanics.stepCapacitor(state, true, 0.25)
			end
			assertTrue(eff, "brake effective while held")
			assertNear(state.charge, 2, 0.001, "1s hold drains 1s of charge")
			local feathered = false
			state, eff, _, feathered = FlightMechanics.stepCapacitor(state, false, 0.25)
			assertTrue(feathered, "release above 0pct is feathering")
			assertNear(state.overheatedRemaining, 0, 0.001, "zero lockout on feather release")
			assertTrue(state.charge > 2, "recharge starts immediately on release")
			local drain = FlightMechanics.newCapacitorState()
			local justOver = false
			for _ = 1, 12 do
				drain, eff, justOver = FlightMechanics.stepCapacitor(drain, true, 0.25)
			end
			assertTrue(justOver or drain.overheatedRemaining > 0, "full drain overheats")
			assertEq(eff, false, "overheated brake is suppressed")
			assertNear(fm.AIR_BRAKE_PRECISION_MULT, 1.15, 0.001, "precision bonus is +15pct")
			assertNear(
				FlightMechanics.airBrakePrecisionMult(true, true),
				1.15,
				0.001,
				"braking precision hit"
			)
			assertNear(
				FlightMechanics.airBrakePrecisionMult(true, false),
				1,
				0.001,
				"no bonus on plain hits"
			)
			assertNear(
				FlightMechanics.airBrakePrecisionMult(false, true),
				1,
				0.001,
				"no bonus without brake"
			)
			assertNear(
				FlightMechanics.stepThrottle(1, 1.65, 0.1),
				1.3286,
				0.001,
				"throttle slews not snaps"
			)
			assertNear(
				FlightMechanics.stepThrottle(1.3286, 1.65, 0.1),
				1.65,
				0.001,
				"ramp lands on target"
			)
			assertNear(
				FlightMechanics.stepThrottle(0.5, 1.65, 0.25),
				1.3214,
				0.001,
				"full sweep takes 0.35s"
			)
			local deploy = 0
			for _ = 1, 3 do
				deploy = FlightMechanics.stepBrakeDeploy(deploy, true, 0.05)
			end
			assertNear(deploy, 1, 0.001, "brake fully deployed at 0.15s")
			assertNear(
				FlightMechanics.stepBrakeDeploy(0, true, 0.05),
				0.3333,
				0.001,
				"bite starts at once"
			)
		end,
	},
	{
		name = "FP5 items 29/30/46/47: dive momentum, climb cost, ground effect, pitch cap, glide trim",
		run = function()
			assertNear(
				FlightMechanics.diveMomentumBonus(-26),
				15.4,
				0.001,
				"dive converts altitude to speed"
			)
			assertNear(FlightMechanics.diveMomentumBonus(0), 0, 0.001, "level flight no dive bonus")
			assertNear(
				FlightMechanics.diveMomentumBonus(-2),
				0,
				0.001,
				"gentle descent under threshold"
			)
			assertTrue(FlightMechanics.diveMomentumBonus(-200) > 0, "dive bonus capped positive")
			assertNear(FlightMechanics.diveMomentumBonus(-200), 18, 0.001, "dive bonus caps at 18")
			assertNear(
				FlightMechanics.climbFuelMult(26),
				1.036,
				0.001,
				"steep climb burns slightly more"
			)
			assertNear(FlightMechanics.climbFuelMult(0), 1, 0.001, "level climb mult is 1")
			local stats = TrackSystem.computeStats(TrackSystem.defaultLevels())
			local base = RunCore.computeFuelBurnPerSec(stats, 1, false, false)
			local levelWithVy = RunCore.computeFuelBurnPerSec(stats, 1, false, false, 0, false)
			assertNear(levelWithVy, base, 0.0001, "level cruise burn unchanged for Monte Carlo")
			local climbing = RunCore.computeFuelBurnPerSec(stats, 1, false, false, 26, false)
			assertTrue(climbing > base, "climbing burns more than level")
			local grounded = RunCore.computeFuelBurnPerSec(stats, 1, false, false, 0, true)
			assertNear(grounded / base, 0.92, 0.001, "ground effect saves 8pct fuel")
			assertTrue(FlightMechanics.inGroundEffectBand(6), "band edge 6 studs")
			assertTrue(FlightMechanics.inGroundEffectBand(10), "band edge 10 studs")
			assertEq(FlightMechanics.inGroundEffectBand(5.9), false, "below band")
			assertEq(FlightMechanics.inGroundEffectBand(10.1), false, "above band")
			local timer, active = FlightMechanics.stepGroundEffect(0, 8, -2, 0.25)
			assertEq(active, false, "not steady long enough yet")
			timer, active = FlightMechanics.stepGroundEffect(timer, 8, -2, 0.25)
			assertTrue(active, "steady 0.5s in band activates ground effect")
			local timer2, active2 = FlightMechanics.stepGroundEffect(timer, 30, -2, 0.25)
			assertEq(active2, false, "leaving band resets ground effect")
			assertNear(timer2, 0, 0.001, "timer resets outside band")
			assertNear(
				FlightMechanics.clampPitchVelocity(100, 56),
				43.74,
				0.05,
				"pitch caps at 38 degrees up"
			)
			assertNear(
				FlightMechanics.clampPitchVelocity(-100, 56),
				-43.74,
				0.05,
				"pitch caps at 38 down"
			)
			assertNear(
				FlightMechanics.clampPitchVelocity(10, 56),
				10,
				0.001,
				"normal pitch untouched"
			)
			assertNear(
				FlightMechanics.glidePitchAssistVy(0, 26),
				-2.5,
				0.001,
				"glide trims near level"
			)
		end,
	},
	{
		name = "FP5 items 28/33/34/38: near-miss geometry, banking window, multi-bank, strafe trim",
		run = function()
			local gap = FlightMechanics.surfaceGapStuds(
				{ 0, 20, 0 },
				{ 0, 20, -10 },
				{ 4, 20, 4 },
				2.6
			)
			assertNear(gap, 5.4, 0.001, "surface gap subtracts rocket radius")
			assertEq(
				FlightMechanics.isNearMiss(2.4, "stone", false),
				true,
				"stone skim at 2.4 studs"
			)
			assertEq(FlightMechanics.isNearMiss(2.4, "steel", false), true, "steel skim counts")
			assertEq(
				FlightMechanics.isNearMiss(2.4, "glass", false),
				false,
				"glass skim does not count"
			)
			assertEq(FlightMechanics.isNearMiss(9, "stone", false), false, "too far is no skim")
			assertEq(FlightMechanics.isNearMiss(2.4, "stone", true), false, "once per part only")
			assertNear(FlightMechanics.bankingDuration(false), 0.35, 0.001, "banking window 0.35s")
			assertNear(FlightMechanics.bankingDuration(true), 0.5, 0.001, "Vectored extends window")
			assertNear(
				FlightMechanics.bankingSteerMult(true, false),
				1.4,
				0.001,
				"+40pct steering while banking"
			)
			assertNear(
				FlightMechanics.bankingSteerMult(true, true),
				1.6,
				0.001,
				"Vectored strengthens banking"
			)
			assertNear(
				FlightMechanics.bankingSteerMult(false, true),
				1,
				0.001,
				"no boost outside window"
			)
			local m1, t1 = FlightMechanics.bankReward(1)
			assertNear(m1, 1, 0.001, "first bounce plain")
			assertEq(t1, "", "first bounce no stamp")
			local m2, t2 = FlightMechanics.bankReward(2)
			assertNear(m2, 1.5, 0.001, "double bank 1.5x")
			assertEq(t2, "DOUBLE BANK!", "double bank stamp")
			local m3, t3 = FlightMechanics.bankReward(3)
			assertNear(m3, 2.25, 0.001, "triple bank 2.25x")
			assertEq(t3, "TRIPLE BANK!", "triple bank stamp")
			local m9 = FlightMechanics.bankReward(9)
			assertNear(m9, 2.25, 0.001, "later bounces stay at triple")
			assertNear(
				FlightMechanics.strafeTrimVelocity(1, true),
				5,
				0.001,
				"full bank trim 5 studs"
			)
			assertNear(
				FlightMechanics.strafeTrimVelocity(-1, true),
				-5,
				0.001,
				"trim follows bank direction"
			)
			assertNear(
				FlightMechanics.strafeTrimVelocity(1, false),
				0,
				0.001,
				"no trim when not banked"
			)
			assertNear(
				FlightMechanics.strafeTrimVelocity(0.1, true),
				0,
				0.001,
				"tiny steer no trim"
			)
			assertEq(FlightMechanics.isBanked(0.5), true, "banked past threshold")
			assertEq(FlightMechanics.isBanked(0.25), false, "at threshold not banked")
		end,
	},
	{
		name = "FP5 items 32/35/36: ricochet angle classes, glass piercing, roof-skip",
		run = function()
			local headOn = HitDetection.impactAngleFromSurfaceDeg({ 0, 0, -56 }, { 0, 0, 1 })
			assertNear(headOn, 90, 0.5, "head-on angle from surface is 90")
			assertEq(HitDetection.classifyImpactAngle(headOn), "headon", "head-on class")
			local skim = HitDetection.impactAngleFromSurfaceDeg({ -50, 0, -20 }, { 0, 0, 1 })
			assertTrue(30 > skim, "skim angle under 30 degrees")
			assertEq(HitDetection.classifyImpactAngle(skim), "shallow", "shallow class")
			local mid = HitDetection.impactAngleFromSurfaceDeg({ 0, -40, -40 }, { 0, 1, 0 })
			assertNear(mid, 45, 0.5, "mid angle 45 degrees")
			assertEq(HitDetection.classifyImpactAngle(mid), "mid", "mid class")
			local pierced = HitDetection.resolveVelocity(
				{ 10, 5, -56 },
				{ 0, 0, 1 },
				"shatter",
				"glass",
				0.25,
				0.72
			)
			assertNear(pierced[3], -56, 0.001, "piercing glass preserves 100pct velocity")
			assertNear(pierced[1], 10, 0.001, "piercing keeps lateral velocity")
			local damped = HitDetection.resolveVelocity(
				{ 10, 5, -56 },
				{ 0, 0, 1 },
				"shatter",
				"glass",
				0,
				0.72
			)
			assertNear(damped[3], -53.76, 0.001, "no piercing upgrade damps glass hit")
			assertTrue(
				HitDetection.isRoofSkip({ -50, -5, -20 }, { 0, 1, 0 }, "roof"),
				"shallow roof skim skips"
			)
			assertEq(
				HitDetection.isRoofSkip({ -50, -5, -20 }, { 0, 1, 0 }, "wall"),
				false,
				"wall is not a roof"
			)
			assertEq(
				HitDetection.isRoofSkip({ 0, -56, 0 }, { 0, 1, 0 }, "roof"),
				false,
				"head-on roof hit does not skip"
			)
			local shallowStats = TrackSystem.computeStats(TrackSystem.defaultLevels())
			local shallowCost =
				DamageModel.computeHullCost("stone", 90, shallowStats, false, false, 0)
			assertTrue(shallowCost > 0, "baseline stone hull cost positive")
		end,
	},
	{
		name = "FP5 items 32/42: shallow hull discount and Core Pierce on Landmark cores",
		run = function()
			local function spec(id, kind, mat, x, y, z, health, isCore)
				return {
					id = id,
					kind = kind,
					materialId = mat,
					maxHealth = health,
					baseDamageValue = 20,
					isLoadBearing = false,
					isWeakPoint = false,
					isCore = isCore,
					supportedBy = {},
					position = { x, y, z },
					size = { 4, 4, 4 },
					debrisLifetime = 2,
					unanchorBatch = 1,
				}
			end
			local massLevels = TrackSystem.defaultLevels()
			massLevels.mass_class = 20
			local stats = TrackSystem.computeStats(massLevels)
			local function stoneOutcome(angleClass)
				local rt = DamageModel.createSegmentRuntime(1, "downtown", {
					spec("wall1", "wall", "stone", 0, 20, -50, 100000, false),
				})
				return DamageModel.applyImpact(
					rt,
					"wall1",
					200,
					stats,
					1000,
					1,
					false,
					false,
					0,
					angleClass,
					56
				)
			end
			local headOnOut = stoneOutcome("headon")
			local shallowOut = stoneOutcome("shallow")
			assertTrue(headOnOut.hullCost > 0, "head-on stone hit costs hull")
			assertNear(
				shallowOut.hullCost / headOnOut.hullCost,
				0.35,
				0.001,
				"shallow graze hull at 35pct"
			)
			local function pierceRuntime(theme)
				return DamageModel.createSegmentRuntime(9, theme, {
					spec("core1", "core", "steel", 0, 20, -50, 10, true),
					spec("ahead1", "wall", "stone", 1, 20, -62, 100, false),
					spec("behind1", "wall", "stone", 0, 20, -38, 100, false),
					spec("far1", "wall", "stone", 40, 20, -70, 100, false),
				})
			end
			local rtFast = pierceRuntime("landmark")
			local fastOut = DamageModel.applyImpact(
				rtFast,
				"core1",
				400,
				stats,
				1000,
				1,
				false,
				false,
				0,
				"headon",
				140
			)
			assertTrue(fastOut.usedCorePierce == true, "140 m/s landmark core pierces")
			assertTrue(rtFast.parts.ahead1.broken, "next structure in line collapses")
			assertEq(rtFast.parts.behind1.broken, false, "structure behind survives")
			assertEq(rtFast.parts.far1.broken, false, "off-line structure survives")
			local rtSlow = pierceRuntime("landmark")
			local slowOut = DamageModel.applyImpact(
				rtSlow,
				"core1",
				400,
				stats,
				1000,
				1,
				false,
				false,
				0,
				"headon",
				130
			)
			assertTrue(slowOut.usedCorePierce ~= true, "130 m/s exactly does not pierce")
			assertEq(rtSlow.parts.ahead1.broken, false, "slow core leaves next structure")
			local rtTheme = pierceRuntime("suburbia")
			local themeOut = DamageModel.applyImpact(
				rtTheme,
				"core1",
				400,
				stats,
				1000,
				1,
				false,
				false,
				0,
				"headon",
				140
			)
			assertTrue(themeOut.usedCorePierce ~= true, "non-landmark core does not pierce")
		end,
	},
	{
		name = "FP5 items 26/27/33/34: RunCore capacitor feather, brake precision twins, banking, multi-bank",
		run = function()
			-- Feathering in live step math: 1s hold, release, instant regen.
			local capRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			capRun.pos = { 0, 55, 0 }
			for segIdx = 1, 3 do
				local rt = capRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						rt.parts[pid].broken = true
					end
				end
			end
			for _ = 1, 10 do
				RunCore.step(capRun, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = true })
			end
			assertNear(capRun.airBrakeCharge, 2, 0.001, "1s brake hold drains capacitor to 2s")
			assertNear(capRun.airBrakeOverheatedRemaining, 0, 0.001, "no overheat after 1s hold")
			RunCore.step(capRun, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
			assertTrue(capRun.stepEvents.airBrakeFeathered == true, "feather release flagged")
			assertNear(capRun.airBrakeCharge, 2.15, 0.001, "feathered release regens same step")
			-- Precision twins: braking core hit pays exactly 1.15x.
			local function precisionTwin(braking)
				local levels = TrackSystem.defaultLevels()
				levels.mass_class = 20
				local run = RunCore.createRun(1, 777, levels, false, false)
				run.airBrakeActive = braking
				local segIdx, pid = findPart(run, function(sp)
					return sp.isCore or sp.kind == "core"
				end)
				assertTrue(pid ~= nil, "generated core found for precision twin")
				local out = RunCore.reportImpact(run, segIdx, pid, nil, { 0, 0, 1 })
				assertTrue(out ~= nil and out.appliedDamage > 0, "twin core hit damages")
				return out
			end
			local brakeOut = precisionTwin(true)
			local cruiseOut = precisionTwin(false)
			assertTrue(brakeOut.usedAirBrakePrecision == true, "braking precision flag set")
			assertNear(
				brakeOut.effectiveScoreDamage / cruiseOut.effectiveScoreDamage,
				1.15,
				0.001,
				"braking core pays 1.15x"
			)
			-- Banking window + double/triple bank on stone ricochets.
			local bankLevels = TrackSystem.defaultLevels()
			bankLevels.ricochet_mastery = 20
			local bankRun = RunCore.createRun(1, 4242, bankLevels, false, false)
			local stones = {}
			-- Stop as soon as one live segment holds 3 stones: ensuring
			-- later segments despawns earlier runtimes, and reportImpact
			-- correctly returns nil for a despawned segment.
			for segIdx = 1, 6 do
				RunCore.ensureSegmentsAhead(bankRun, segIdx, 2)
				local rt = bankRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						local ps = rt.parts[pid]
						if ps ~= nil and ps.spec.materialId == "stone" then
							table.insert(stones, { segIdx, pid })
						end
					end
				end
				if #stones >= 3 then
					break
				end
			end
			assertTrue(#stones >= 3, "three stone parts for multi-bank")
			bankRun.vel = { -50, 0, -20 }
			local first =
				RunCore.reportImpact(bankRun, stones[1][1], stones[1][2], nil, { 1, 0, 0 })
			assertTrue(first ~= nil, "first stone graze resolves")
			assertNear(
				bankRun.bankingUntil,
				0.35,
				0.001,
				"ricochet opens 0.35s banking window at t0"
			)
			local second =
				RunCore.reportImpact(bankRun, stones[2][1], stones[2][2], nil, { 1, 0, 0 })
			assertEq(second.bankText, "DOUBLE BANK!", "second ricochet is double bank")
			assertNear(second.bankMultiplier, 1.5, 0.001, "double bank multiplier 1.5x")
			local third =
				RunCore.reportImpact(bankRun, stones[3][1], stones[3][2], nil, { 1, 0, 0 })
			assertEq(third.bankText, "TRIPLE BANK!", "third ricochet is triple bank")
			assertNear(third.bankMultiplier, 2.25, 0.001, "triple bank multiplier 2.25x")
			assertEq(bankRun.doubleBanks, 1, "double bank counted")
			assertEq(bankRun.tripleBanks, 1, "triple bank counted")
		end,
	},
	{
		name = "FP5 items 28/29/31/39/40: RunCore near-miss, dive speed, slingshot exit, launch boost and pitch guard",
		run = function()
			-- Near-Miss / Close Shave in live step math (item 28).
			local nmRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			local stoneSpec = nil
			local stoneSeg = nil
			for segIdx = 1, 12 do
				RunCore.ensureSegmentsAhead(nmRun, segIdx, 2)
				local rt = nmRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						local ps = rt.parts[pid]
						if
							ps ~= nil
							and not ps.broken
							and ps.spec.materialId == "stone"
							and 28 > math.abs(ps.spec.position[1])
							and ps.spec.position[2] > 8
							and 62 > ps.spec.position[2]
						then
							stoneSpec = ps.spec
							stoneSeg = segIdx
							break
						end
					end
				end
				if stoneSpec ~= nil then
					break
				end
			end
			assertTrue(stoneSpec ~= nil, "stone tower found for near miss")
			nmRun.distance = (stoneSeg - 1) * balance.SEGMENT_LENGTH_STUDS + 10
			nmRun.pos = {
				stoneSpec.position[1] + stoneSpec.size[1] * 0.5 + balance.FLIGHT.ROCKET_RADIUS + 2,
				stoneSpec.position[2],
				stoneSpec.position[3],
			}
			nmRun.vel = { 0, 0, -56 }
			nmRun.speed = 56
			nmRun.airBrakeCharge = 1.0
			nmRun.chainHits = 2
			nmRun.chainMultiplier = 2
			nmRun.lastHitTime = -1.0
			RunCore.step(nmRun, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
			assertTrue(nmRun.stepEvents.nearMiss ~= nil, "skim within 4 studs fires near miss")
			assertEq(nmRun.nearMisses, 1, "near miss counted once")
			assertNear(
				nmRun.airBrakeCharge,
				1.45,
				0.001,
				"near miss pays +10pct capacitor (+0.3s) on top of regen"
			)
			assertNear(nmRun.lastHitTime, -0.5, 0.001, "near miss refreshes chain timer by 0.5s")
			-- Dive Momentum in live step math (item 29).
			local diveRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			diveRun.pos = { 0, 55, 0 }
			for segIdx = 1, 3 do
				local rt = diveRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						rt.parts[pid].broken = true
					end
				end
			end
			RunCore.step(diveRun, 0.1, { steerX = 0, steerY = -1, throttle = 1, airBrake = false })
			assertTrue(diveRun.diveMomentumActive == true, "steep dive flags dive momentum")
			assertTrue(diveRun.speed > 60, "dive converts altitude into free speed")
			-- Updraft Slingshot on a THROTTLE-held vent exit (item 31).
			assertEq(
				FlightMechanics.slingshotEligible(true, false, 1.65, 20),
				true,
				"throttle-held exit is eligible"
			)
			assertEq(
				FlightMechanics.slingshotEligible(true, false, 1.0, 20),
				false,
				"cruise throttle does not slingshot"
			)
			local slingRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			slingRun.pos = { 0, 55, 0 }
			for segIdx = 1, 3 do
				local rt = slingRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						rt.parts[pid].broken = true
					end
				end
			end
			slingRun.wasInUpdraft = true
			slingRun.vel = { 0, 20, -56 }
			RunCore.step(
				slingRun,
				0.1,
				{ steerX = 0, steerY = 0, throttle = 1.65, airBrake = false }
			)
			assertTrue(
				slingRun.stepEvents.updraftSlingshot == true,
				"vent exit with throttle fires slingshot"
			)
			assertNear(
				slingRun.slingshotRemaining,
				1.4,
				0.001,
				"slingshot burst lasts 1.5s (one step decayed)"
			)
			-- Launch Boost Timing: tap THROTTLE on IGNITION inside 1s (item 39).
			local launchRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			local fuelBefore = launchRun.fuel
			RunCore.step(
				launchRun,
				0.1,
				{ steerX = 0, steerY = 0, throttle = 1.65, airBrake = false }
			)
			assertTrue(
				launchRun.stepEvents.launchBoost == true,
				"ignition throttle tap grants launch boost"
			)
			assertNear(launchRun.fuel, fuelBefore, 0.001, "launch surge costs zero fuel")
			assertTrue(launchRun.launchBoostRemaining > 1.8, "launch surge lasts 2 seconds")
			RunCore.step(
				launchRun,
				0.1,
				{ steerX = 0, steerY = 0, throttle = 1.65, airBrake = false }
			)
			assertTrue(
				launchRun.stepEvents.launchBoost ~= true,
				"launch boost claims once per run only"
			)
			-- Gentle launch pitch guard for the first 3 seconds (item 40).
			assertNear(
				FlightMechanics.launchPitchAssistVy(1, 8, -20),
				10,
				0.001,
				"low early pitch is lifted"
			)
			assertNear(
				FlightMechanics.launchPitchAssistVy(1, 30, -20),
				-20,
				0.001,
				"high altitude untouched by guard"
			)
			assertNear(
				FlightMechanics.launchPitchAssistVy(4, 8, -20),
				-20,
				0.001,
				"guard expires after 3 seconds"
			)
			local guardRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			guardRun.pos = { 0, 8, 0 }
			for segIdx = 1, 3 do
				local rt = guardRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						rt.parts[pid].broken = true
					end
				end
			end
			RunCore.step(guardRun, 0.1, { steerX = 0, steerY = -1, throttle = 1, airBrake = false })
			assertTrue(guardRun.vel[2] >= 9.9, "early low dive is bent upward out of the pad")
			assertTrue(guardRun.active and not guardRun.ended, "guarded launch survives")
		end,
	},
	{
		name = "FP5 items 37/38/41/45/47/48/49/50: stall buffet, strafe trim, wall-kick, input buffer, glide trim, reignition, clutch save, steer config",
		run = function()
			-- Stall Buffet near the air-brake floor speed (item 37).
			local floorSpeed = FlightMechanics.brakeFloorSpeed(56, 0.32)
			assertNear(floorSpeed, 17.92, 0.001, "brake floor is cruise x brake strength")
			assertTrue(
				FlightMechanics.stallBuffetActive(20, floorSpeed),
				"speed bleeding toward floor buffets"
			)
			assertEq(
				FlightMechanics.stallBuffetActive(60, floorSpeed),
				false,
				"cruise speed does not buffet"
			)
			assertEq(
				FlightMechanics.stallBuffetActive(0, floorSpeed),
				false,
				"stopped rocket does not buffet"
			)
			-- Strafe-trim while banked in live step math (item 38).
			local trimRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			trimRun.pos = { 0, 40, 0 }
			for segIdx = 1, 3 do
				local rt = trimRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						rt.parts[pid].broken = true
					end
				end
			end
			RunCore.step(trimRun, 0.1, { steerX = 1, steerY = 0, throttle = 1, airBrake = false })
			assertNear(
				trimRun.vel[1],
				37,
				0.001,
				"banked steer adds 5-stud strafe trim on top of turn rate"
			)
			-- Soft Wall-Kick: 8 degrees back toward canyon centre (item 41).
			local kickX, kickZ = FlightMechanics.wallKickVelocity(0, -56, 44)
			assertNear(kickX, -7.8, 0.05, "right-wall kick nudges heading left")
			assertNear(kickZ, -55.45, 0.05, "right-wall kick keeps forward speed")
			local kickX2 = FlightMechanics.wallKickVelocity(0, -56, -44)
			assertNear(kickX2, 7.8, 0.05, "left-wall kick nudges heading right")
			local kickX3 = FlightMechanics.wallKickVelocity(20, -50, 44)
			assertTrue(
				kickX3 < 20 and kickX3 > 0,
				"kick rotates an angled heading 8 degrees toward centre"
			)
			-- 0.2s input buffer with thumb-slide hand-off (item 45).
			local buf = FlightMechanics.newInputBufferState()
			local effT, effB
			buf, effT, effB = FlightMechanics.stepInputBuffer(buf, true, false, 0.016)
			assertTrue(effT and not effB, "throttle press registers")
			buf, effT, effB = FlightMechanics.stepInputBuffer(buf, false, false, 0.1)
			assertTrue(effT, "throttle grace holds 0.2s after release")
			buf, effT, effB = FlightMechanics.stepInputBuffer(buf, false, true, 0.016)
			assertEq(effT, false, "fresh brake press cancels throttle grace (thumb slide)")
			assertTrue(effB, "brake press registers during hand-off")
			buf, effT, effB = FlightMechanics.stepInputBuffer(buf, false, false, 0.1)
			assertTrue(effB, "brake grace holds briefly after release")
			-- Last-Gasp Glide pitch assist at 0% fuel (item 47).
			assertNear(
				FlightMechanics.glidePitchAssistVy(0, 26),
				-2.5,
				0.001,
				"neutral glide trims near level"
			)
			assertNear(
				FlightMechanics.glidePitchAssistVy(1, 26),
				10.5,
				0.001,
				"glide climb intent halved"
			)
			assertNear(
				FlightMechanics.glidePitchAssistVy(-1, 26),
				-15.5,
				0.001,
				"glide dive intent halved"
			)
			-- Reignition kick and CLUTCH SAVE! on fuel-cell grabs (items 48/49).
			local function clutchCase(frac)
				local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
				local segIdx, slotId = findFuelSlot(run)
				assertTrue(slotId ~= nil, "fuel slot found for clutch case")
				run.fuel = run.maxFuel * frac
				run.speed = 50
				run.fuelGraceRemaining = 0.1
				run.bankedScorePickups = 0
				local collected = RunCore.collectPickup(run, slotId, segIdx)
				assertTrue(collected, "fuel pickup collected")
				return run
			end
			local zero = clutchCase(0)
			assertTrue(zero.lastPickupReignition == true, "0pct fuel grab reignites")
			assertTrue(zero.lastPickupClutchSave == true, "0pct fuel grab is also a clutch save")
			assertEq(zero.reignitions, 1, "reignition counted")
			assertEq(zero.clutchSaves, 1, "clutch save counted")
			assertNear(zero.speed, 65, 0.001, "reignition grants +15 m/s kick")
			assertNear(
				zero.fuelGraceRemaining,
				balance.FLIGHT.FUEL_GRACE_GLIDE_SECONDS,
				0.001,
				"reignition cancels engine-out glide"
			)
			assertEq(
				zero.bankedScorePickups,
				balance.FLIGHT_MECHANICS.CLUTCH_SAVE_RUBBLE,
				"clutch save banks tiny rubble bonus"
			)
			assertTrue(zero.fuel > 0, "reignition restores fuel")
			local low = clutchCase(0.03)
			assertTrue(low.lastPickupClutchSave == true, "sub-5pct grab is a clutch save")
			assertEq(low.lastPickupReignition, false, "above-zero grab does not reignite")
			assertEq(low.clutchSaves, 1, "clutch counted above zero")
			assertEq(low.reignitions, 0, "no reignition above zero")
			local high = clutchCase(0.5)
			assertEq(high.lastPickupClutchSave, false, "half-tank grab is no clutch save")
			assertEq(high.clutchSaves, 0, "no clutch counted at half tank")
			-- Steering deadzone/exponent canonical source (item 50).
			assertNear(FlightFeel.STEERING_DEADZONE, 0.08, 0.001, "steering deadzone is 0.08")
			assertNear(FlightFeel.STEER_CURVE_EXPONENT, 1.6, 0.001, "steer curve exponent is 1.6")
			assertEq(FlightFeel.steerCurve(0.05), 0, "inside deadzone steers zero")
			assertNear(
				FlightFeel.steerCurve(0.5),
				0.3452,
				0.001,
				"half stick follows deadzone+exponent curve"
			)
			assertNear(FlightFeel.steerCurve(1), 1, 0.001, "full stick still reaches full steer")
		end,
	},
	{
		name = "FP5 items 26-50: balance constants and client/server wiring source checks",
		run = function()
			local fm = balance.FLIGHT_MECHANICS
			assertNear(fm.NEAR_MISS_SURFACE_STUDS, 4, 0.001, "near miss within 4 studs")
			assertNear(
				fm.NEAR_MISS_CHAIN_REFRESH_SECONDS,
				0.5,
				0.001,
				"near miss chain refresh 0.5s"
			)
			assertNear(fm.GROUND_EFFECT_FUEL_MULT, 0.92, 0.001, "ground effect saves 8pct fuel")
			assertNear(fm.UPDRAFT_SLINGSHOT_SECONDS, 1.5, 0.001, "slingshot burst 1.5s")
			assertNear(fm.RICOCHET_SHALLOW_HULL_MULT, 0.35, 0.001, "shallow graze hull at 35pct")
			assertNear(fm.BANKING_WINDOW_SECONDS, 0.35, 0.001, "banking window 0.35s")
			assertNear(fm.BANKING_STEER_MULT, 1.4, 0.001, "banking steering +40pct")
			assertNear(fm.GLASS_PIERCING_MIN_BONUS, 0.2, 0.001, "glass piercing bonus threshold")
			assertNear(fm.PITCH_CAP_DEG, 38, 0.001, "pitch cap 38 degrees")
			assertNear(fm.THROTTLE_RAMP_SECONDS, 0.35, 0.001, "throttle ramp 0.35s")
			assertNear(fm.AIR_BRAKE_DEPLOY_SECONDS, 0.15, 0.001, "air-brake bite 0.15s")
			assertNear(fm.INPUT_BUFFER_SECONDS, 0.2, 0.001, "input buffer 0.2s")
			assertNear(fm.CORE_PIERCE_MIN_SPEED, 130, 0.001, "core pierce above 130 m/s")
			assertNear(fm.WALL_KICK_DEG, 8, 0.001, "wall kick 8 degrees")
			assertNear(fm.REIGNITION_KICK_SPEED, 15, 0.001, "reignition kick 15 m/s")
			assertNear(fm.CLUTCH_SAVE_FUEL_RATIO, 0.05, 0.001, "clutch save below 5pct fuel")
			assertNear(fm.LAUNCH_BOOST_WINDOW_SECONDS, 1, 0.001, "launch boost window 1s")
			assertNear(fm.LAUNCH_BOOST_SECONDS, 2, 0.001, "launch boost surge 2s")
			local flightController = readSrc("src/client/FlightController.lua")
			contains(
				flightController,
				"STEERING_DEADZONE = 0.08",
				"FlightController exposes deadzone 0.08"
			)
			contains(
				flightController,
				"STEER_CURVE_EXPONENT = 1.6",
				"FlightController exposes exponent 1.6"
			)
			contains(flightController, "getSteerConfig", "FlightController exposes steer config")
			contains(
				flightController,
				"stepInputBuffer",
				"FlightController wires the 0.2s input buffer"
			)
			contains(
				flightController,
				"latestStallBuffet",
				"FlightController tracks stall buffet state"
			)
			contains(
				flightController,
				"latestGroundEffect",
				"FlightController tracks ground effect state"
			)
			local rocketVisuals = readSrc("src/client/RocketVisuals.lua")
			contains(
				rocketVisuals,
				"stallBuffetActive",
				"RocketVisuals carries stall buffet wobble"
			)
			contains(
				rocketVisuals,
				"groundEffectActive == true",
				"ground-effect dust wake is enabled"
			)
			-- StyLua wraps the dust-enable expression across lines, so the
			-- ground-skim half of the gate is checked separately.
			contains(
				rocketVisuals,
				"FlightFeel.groundSkimActive(alt, speed)",
				"ground skim dust wake is enabled"
			)
			local gameServer = readSrc("src/server/GameServer.lua")
			contains(gameServer, '"NearMiss"', "GameServer forwards near-miss events")
			contains(gameServer, '"LaunchBoost"', "GameServer forwards launch boost events")
			contains(gameServer, '"UpdraftSlingshot"', "GameServer forwards slingshot events")
			contains(gameServer, "clutchSave", "GameServer forwards clutch-save pickup flags")
			contains(gameServer, "bankText", "GameServer forwards bank stamps")
			local bootstrap = readSrc("src/client/ClientBootstrap.client.lua")
			contains(bootstrap, "playReignitionRoar", "reignition roar is wired")
			contains(bootstrap, "playClutchSave", "clutch chime is wired")
			contains(bootstrap, "playLaunchBoost", "launch boost sting is wired")
			contains(bootstrap, "CLUTCH SAVE!", "clutch stamp is wired")
			contains(bootstrap, "ROOF-SKIP!", "roof-skip stamp is wired")
			contains(bootstrap, "CLOSE SHAVE!", "near-miss stamp is wired")
			local audio = readSrc("src/client/AudioController.lua")
			contains(
				audio,
				"function AudioController.playReignitionRoar",
				"reignition roar sound exists"
			)
			contains(audio, "function AudioController.playClutchSave", "clutch chime sound exists")
			contains(audio, "function AudioController.playLaunchBoost", "launch boost sting exists")
			local reticle = readSrc("src/shared/ReticleHud.lua")
			for _, stamp in
				{
					"CLOSE SHAVE!",
					"DOUBLE BANK!",
					"TRIPLE BANK!",
					"ROOF-SKIP!",
					"SLINGSHOT!",
					"LAUNCH BOOST!",
					"CORE PIERCE!",
					"CLUTCH SAVE!",
				}
			do
				contains(reticle, stamp, "reticle stamp allowlisted: " .. stamp)
			end
			local runCoreSrc = readSrc("src/shared/RunCore.lua")
			contains(runCoreSrc, "isRoofSkip", "RunCore resolves roof-skip")
			contains(runCoreSrc, "ROOF_SKIP_BOUNCE_VY", "roof-skip bounce lift is wired")
			contains(runCoreSrc, "stepGroundEffect", "RunCore steps ground effect")
			contains(runCoreSrc, "bankingUntil", "RunCore tracks the banking window")
		end,
	},
}
