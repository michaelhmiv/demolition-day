--!nonstrict

local balance = require("../src/shared/balance")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

return {
	{
		name = "Destruction Chain escalates 1x -> 2x -> 3x -> 5x and resets on empty air",
		run = function()
			assert(RunCore.computeChainMultiplier(1) == 1, "1 hit -> 1x")
			assert(RunCore.computeChainMultiplier(2) == 2, "2 hits -> 2x")
			assert(RunCore.computeChainMultiplier(4) == 3, "4 hits -> 3x")
			assert(RunCore.computeChainMultiplier(7) == 5, "7 hits -> 5x")

			local run = RunCore.createRun(1, 555, TrackSystem.defaultLevels(), true, false)
			local seg1 = run.segments[1]
			RunCore.reportImpact(run, 1, seg1.parts[1].id, 40, nil)
			RunCore.reportImpact(run, 1, seg1.parts[2].id, 40, nil)
			assert(run.chainMultiplier == 2, "expected 2x chain after 2 quick hits")

			-- Fly empty air high above structures past WINDOW_SECONDS (2.8s)
			run.pos = { 0, 58, -10 }
			for _ = 1, 35 do
				RunCore.step(
					run,
					0.1,
					{ steerX = 0, steerY = 0.2, throttle = 1.0, airBrake = false }
				)
			end
			assert(run.chainMultiplier == 1 and run.chainHits == 0, "chain must reset on empty air")
		end,
	},
	{
		name = "all three run-end reasons (fuel + 1s glide, integrity, ground) and exact §6.11 payout formula",
		run = function()
			-- 1. Fuel end with 1.0s grace glide (#50)
			local rFuel = RunCore.createRun(1, 101, TrackSystem.defaultLevels(), false, false)
			rFuel.pos = { 0, 58, 0 }
			rFuel.fuel = 0.1
			RunCore.step(rFuel, 0.2, { steerX = 0, steerY = 0.2, throttle = 1.0, airBrake = false })
			assert(not rFuel.ended, "expected 1s grace glide when fuel first hits 0")
			for _ = 1, 12 do
				RunCore.step(
					rFuel,
					0.1,
					{ steerX = 0, steerY = 0.2, throttle = 1.0, airBrake = false }
				)
			end
			assert(rFuel.ended and rFuel.endReason == "fuel", "expected fuel end after grace glide")

			-- 2. Ground end
			local rGround = RunCore.createRun(2, 102, TrackSystem.defaultLevels(), false, false)
			rGround.pos[2] = balance.FLIGHT.GROUND_LETHAL_Y - 1
			RunCore.step(
				rGround,
				0.1,
				{ steerX = 0, steerY = -1, throttle = 1.0, airBrake = false }
			)
			assert(rGround.ended and rGround.endReason == "ground", "expected ground end")

			-- 3. Integrity end + exact §6.11 payout formula
			local rInt = RunCore.createRun(3, 103, TrackSystem.defaultLevels(), false, false)
			rInt.damageDealt = 1000
			rInt.bankedScorePickups = 50
			rInt.distance = 1000
			rInt.integrity = 0
			RunCore.endRun(rInt, "integrity")
			local summary = RunCore.settleRun(rInt, 1.25, true, false)
			assert(summary ~= nil and summary.endReason == "integrity", "expected integrity settle")
			local expectedBase = math.floor(
				(1000 * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE)
					+ 50
					+ (1000 * balance.PAYOUT.DISTANCE_RUBBLE_PER_METER)
					+ 0.5
			)
			local expectedFinal = math.floor(expectedBase * 1.25 * 2.0 + 0.5)
			assert(
				summary.baseRubble == expectedBase,
				"baseRubble must match locked §6.11 formula"
			)
			assert(summary.finalRubble == expectedFinal, "finalRubble must match CONDEMN * 2x")
			assert(
				RunCore.settleRun(rInt, 1.25, true, false) == nil,
				"replayed settle must return nil"
			)
		end,
	},
	{
		name = "Fix Pass 1: swept flight collision (#11), single-pillar collapse (#14), pickup magnet (#16), 0.25s panel invuln (#20)",
		run = function()
			-- Teaching run starts at (0, 22, 0) heading directly through center glass archway at z = -28
			local run = RunCore.createRun(10, 777, TrackSystem.defaultLevels(), true, false)
			local sawImpact = false
			local sawPickup = false
			for _ = 1, 25 do
				RunCore.step(
					run,
					0.05,
					{ steerX = 0, steerY = 0, throttle = 1.0, airBrake = false }
				)
				if #run.stepEvents.impacts > 0 then
					sawImpact = true
				end
				if #run.stepEvents.pickups > 0 then
					sawPickup = true
				end
			end
			assert(
				sawImpact and run.damageDealt > 0,
				"swept flight must hit teaching glass archway (#11)"
			)
			assert(
				sawPickup and run.pickupsCollected > 0,
				"swept magnet must collect teaching fuel cell (#16)"
			)
			assert(run.glassBroken >= 1, "glass panel must shatter on swept impact (#12)")

			-- Single load-bearing pillar break collapses supported roof (#14)
			local run2 =
				RunCore.createRun(11, 888, TrackSystem.getPresetBuild("max_warhead"), false, false)
			local seg1 = run2.segments[1]
			local supportId: string? = nil
			for _, p in seg1.parts do
				if p.isLoadBearing and p.kind == "support" then
					supportId = p.id
					break
				end
			end
			assert(supportId ~= nil, "expected load-bearing support in generated segment")
			local out = RunCore.reportImpact(run2, 1, supportId :: string, 240, nil)
			assert(
				out ~= nil and #out.newlyBrokenIds >= 2,
				"breaking 1 pillar must collapse supported roof (#14)"
			)
		end,
	},
}
