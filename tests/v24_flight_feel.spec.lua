--!nonstrict
--[[
	FP4 Section 8 spec (rows 216-245): third-person rocket, camera & flight
	feel. Drives the pure FlightFeel rules the real client surfaces use
	(FlightController chase camera/input, RocketVisuals rig, EffectsController
	ghost/debris) plus RunCore/DamageModel/GameCore behavior the rules must
	match (steer curve, glide, brake decel, tier-behavior flags, tick
	telemetry). Roblox-only wiring is asserted via @lune/fs source checks on
	the exact files/strings that wire it, mirroring v24_ui_layout.spec.
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local DamageModel = require("../src/shared/DamageModel")
local FlightFeel = require("../src/shared/FlightFeel")
local GameCore = require("../src/shared/GameCore")
local HitDetection = require("../src/shared/HitDetection")
local ProfileCore = require("../src/server/Data/ProfileCore")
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

return {
	{
		name = "FP4 rows 216/223/224/225/226: dorsal chase camera, spring lag, banking, roll/pitch, dynamic FOV",
		run = function()
			-- Row 216: camera raised above the spine, pulled back, looking
			-- well ahead so dorsal silhouette + nose + canyon all read.
			assertTrue(FlightFeel.CAMERA_HEIGHT >= 6.5, "camera sits high above the spine")
			assertTrue(FlightFeel.CAMERA_PULLBACK_BASE >= 17, "camera pulled back off the nozzle")
			assertTrue(FlightFeel.CAMERA_LOOK_AHEAD >= 40, "look target far ahead in the canyon")
			assertTrue(
				FlightFeel.CAMERA_HEIGHT > FlightFeel.CAMERA_LOOK_HEIGHT,
				"camera looks slightly down the spine"
			)
			local off0 = FlightFeel.chaseCameraOffset(0, false)
			local off1 = FlightFeel.chaseCameraOffset(1, false)
			local offB = FlightFeel.chaseCameraOffset(1, true)
			assertNear(off0.back, 19.0, 0.01, "cruise pullback")
			assertNear(off1.back, 23.5, 0.01, "full-throttle pullback grows")
			assertNear(offB.back, 21.3, 0.01, "air-brake tucks the camera in")
			assertEq(off0.height, FlightFeel.CAMERA_HEIGHT, "offset carries the dorsal height")
			-- Row 226: FOV 70 cruise -> 84 full throttle -> 64 air-brake.
			assertNear(FlightFeel.targetFov(45, false), 70, 0.01, "FOV floor at cruise base speed")
			assertNear(FlightFeel.targetFov(100, false), 84, 0.01, "FOV max at full throttle speed")
			assertNear(FlightFeel.targetFov(300, false), 84, 0.01, "FOV caps at 84")
			assertNear(FlightFeel.targetFov(120, true), 64, 0.01, "air-brake FOV tightens to 64")
			local cruiseFov = FlightFeel.targetFov(56, false)
			assertTrue(cruiseFov > 70 and 84 > cruiseFov, "cruise FOV between floor and max")
			assertEq(FlightFeel.speedNorm(45), 0, "speed norm floor")
			assertEq(FlightFeel.speedNorm(100), 1, "speed norm ceiling at 100 m/s")
			-- Row 223: spring-damped lag converges without NaN or blow-up.
			local cur, vel = 0, 0
			local peak = 0
			for _ = 1, 240 do
				cur, vel = FlightFeel.springStepAxis(cur, vel, 4.2, 1 / 60)
				assertTrue(cur == cur and vel == vel, "spring state must stay finite")
				peak = math.max(peak, cur)
			end
			assertNear(cur, 4.2, 0.05, "spring lag settles on target")
			assertTrue(5.2 > peak, "spring lag does not overshoot wildly, peak=" .. tostring(peak))
			local lagX, lagY = FlightFeel.lagTarget(1, 1)
			assertNear(lagX, -4.2, 0.01, "hard right steer lags camera left")
			assertNear(lagY, -2.0, 0.01, "climb lags camera down")
			local lagX2 = FlightFeel.lagTarget(-1, -1)
			assertNear(lagX2, 4.2, 0.01, "hard left steer lags camera right")
			-- Rows 224/225: bank 5-7 deg, rocket roll 25-35 deg, nose pitch.
			local function deg(rad)
				return rad * 180 / math.pi
			end
			local bankDeg = math.abs(deg(FlightFeel.cameraBankRad(1)))
			assertTrue(
				bankDeg >= 5 and 7 >= bankDeg,
				"camera bank within 5-7 deg, got " .. tostring(bankDeg)
			)
			local rollDeg = math.abs(deg(FlightFeel.rocketRollRad(1)))
			assertTrue(
				rollDeg >= 25 and 35 >= rollDeg,
				"rocket roll within 25-35 deg, got " .. tostring(rollDeg)
			)
			assertNear(
				deg(FlightFeel.nosePitchRad(1)),
				18,
				0.01,
				"full climb pitches nose up 18 deg"
			)
			assertNear(
				deg(FlightFeel.nosePitchRad(-1)),
				-18,
				0.01,
				"full dive pitches nose down 18 deg"
			)
			assertNear(deg(FlightFeel.rocketYawRad(1)), -12, 0.01, "yaw follows steer")
			-- NaN inputs sanitize instead of poisoning the camera.
			local nc, nv = FlightFeel.springStepAxis(0 / 0, 0 / 0, 0 / 0, 1 / 60)
			assertTrue(nc == nc and nv == nv, "spring sanitizes NaN state")
			-- Client wiring: the chase camera consumes these exact rules.
			local fc = readSrc("src/client/FlightController.lua")
			contains(fc, "FlightFeel.chaseCameraOffset", "chase camera uses shared dorsal offset")
			contains(fc, "FlightFeel.springStepAxis", "chase camera uses spring-damped lag")
			contains(fc, "FlightFeel.targetFov", "chase camera uses shared FOV curve")
			contains(fc, "FlightFeel.cameraBankRad", "camera banking from shared curve")
			contains(fc, "CAMERA_LOOK_AHEAD", "look-ahead from shared constant")
		end,
	},
	{
		name = "FP4 rows 217/218/219/220/221/222: thruster flame, tier silhouettes, drop-shadow ring, ghost hologram+tag, reticle",
		run = function()
			-- Row 219: red altitude ring only within 12 studs of the ground.
			assertTrue(FlightFeel.altWarnState(12).visible, "ring visible at 12 studs")
			assertTrue(not FlightFeel.altWarnState(12.1).visible, "ring gone above 12 studs")
			assertTrue(FlightFeel.altWarnState(5).isRed, "deep warning ring is red")
			assertTrue(not FlightFeel.altWarnState(10).isRed, "outer warning ring is orange")
			local warnT = FlightFeel.altWarnState(0).transparency
			assertTrue(warnT > 0 and 1 > warnT, "warning ring transparency sane")
			-- Row 220: ghost tag shrunk 60% (140x30 -> 56x12), above the
			-- ghost, hidden within 25 studs of the nose.
			local far = FlightFeel.ghostTagState(300)
			assertTrue(far.visible, "ghost tag visible at range")
			assertEq(far.widthPx, 56, "ghost tag width shrunk 60%")
			assertEq(far.heightPx, 12, "ghost tag height shrunk 60%")
			assertTrue(far.offsetY > 4, "ghost tag floats above the ghost rocket")
			assertTrue(not FlightFeel.ghostTagState(25).visible, "ghost tag hidden at 25 studs")
			assertTrue(not FlightFeel.ghostTagState(10).visible, "ghost tag hidden point-blank")
			assertTrue(FlightFeel.ghostTagState(26).visible, "ghost tag back at 26 studs")
			-- Row 222: aiming reticle distance contract.
			assertEq(
				FlightFeel.RETICLE_DISTANCE_STUDS,
				45,
				"reticle sits 45 studs ahead of the nose"
			)
			-- Row 218: five distinct tier silhouettes, sleek span/sweep curve.
			local function levelsWithTotal(total)
				local levels = TrackSystem.defaultLevels()
				local left = total
				for _, line in balance.UPGRADE_LINES do
					local take = math.min(line.maxLevel, left)
					levels[line.id] = take
					left -= take
					if left == 0 then
						break
					end
				end
				return levels
			end
			local names = {}
			local nameCount = 0
			for _, totalAndTier in { { 0, 0 }, { 12, 1 }, { 48, 2 }, { 110, 3 }, { 190, 4 } } do
				local morph = TrackSystem.computeMorph(levelsWithTotal(totalAndTier[1]))
				assertEq(
					morph.chassisTier,
					totalAndTier[2],
					"chassis tier at total " .. tostring(totalAndTier[1])
				)
				assertTrue(
					names[morph.chassisName] == nil,
					"tier names distinct: " .. morph.chassisName
				)
				names[morph.chassisName] = true
				nameCount += 1
			end
			assertEq(nameCount, 5, "five distinct tier silhouettes (Cardboard Bottle to Apex ICBM)")
			assertNear(FlightFeel.wingSpanFor(0, 0), 1.15, 0.01, "tier-0 cardboard fins stay small")
			assertNear(
				FlightFeel.wingSpanFor(4, 4),
				2.51,
				0.01,
				"tier-4 swept fins stay sleek (not 10-stud planks)"
			)
			assertEq(FlightFeel.wingSweepDeg(0), -8, "tier-0 fins unswept")
			assertEq(FlightFeel.wingSweepDeg(2), 16, "tier-2 fins sweep 16 deg")
			assertEq(FlightFeel.wingSweepDeg(4), 32, "tier-4 fins sweep 32 deg")
			assertTrue(
				FlightFeel.wingTipOffsetX(4, 4, 2.76) > FlightFeel.wingTipOffsetX(0, 0, 1.65),
				"wingtips grow with tier but stay bounded"
			)
			-- Client wiring (Roblox-only surfaces asserted by source).
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "ThrusterInnerCore", "glowing inner plasma cone exists (row 217)")
			contains(rv, "flameLight", "plasma-core PointLight lights the nozzle (row 217)")
			contains(rv, "FlameEmbers", "animated ember particles (row 217)")
			contains(rv, "WingTrim", "metallic leading-edge wing trim (row 218)")
			contains(rv, "WingTipPod", "glowing wingtip pods (row 218)")
			contains(rv, "AimReticleBarH", "reticle cross bars (row 222)")
			contains(
				rv,
				"FlightFeel.altWarnState",
				"altitude ring gated by the 12-stud rule (row 219)"
			)
			contains(
				rv,
				"RETICLE_DISTANCE_STUDS",
				"reticle placed by the shared 45-stud rule (row 222)"
			)
			local fx = readSrc("src/client/EffectsController.lua")
			contains(fx, "ghostTagState", "ghost tag driven by shrink/hide rule (row 220)")
			contains(fx, "GhostDottedTrail", "dotted golden ghost trail (row 221)")
			contains(fx, "GhostRib_", "hologram wireframe ribs (row 221)")
			contains(fx, "GhostFuselage", "translucent gold ghost fuselage (row 221)")
			contains(fx, "PivotTo", "ghost model pivots as one hologram (row 221)")
		end,
	},
	{
		name = "FP4 rows 245/235/234: swept body samples match nose+wings; exponential steer curve; auto-level",
		run = function()
			-- Row 245: center sphere unchanged, nose sphere reaches the
			-- exact visual tip, wingtip spheres reach the fin tips.
			local samples0 = FlightFeel.bodySamples(nil)
			assertEq(#samples0, 4, "center + nose + two wingtip samples")
			assertEq(
				samples0[1].radius,
				balance.FLIGHT.ROCKET_RADIUS,
				"center sample keeps the tuned radius"
			)
			assertTrue(0 > samples0[2].dz, "nose sample sits ahead of center (-Z)")
			local noseReach0 = math.abs(samples0[2].dz) + samples0[2].radius
			assertTrue(
				noseReach0 >= FlightFeel.noseTipDistanceFor(0) - 0.01,
				"tier-0 nose sample reaches the visual tip"
			)
			local samples4 = FlightFeel.bodySamples({
				chassisTier = 4,
				guidanceStabilizers = 4,
				engineTankScale = 1.25,
			})
			local noseReach4 = math.abs(samples4[2].dz) + samples4[2].radius
			assertTrue(
				noseReach4 >= FlightFeel.noseTipDistanceFor(4) - 0.01,
				"tier-4 nose sample reaches the visual tip"
			)
			local tipX4 = FlightFeel.wingTipOffsetX(4, 4, (1.65 + 4 * 0.14) * 1.25)
			local wingReach4 = math.abs(samples4[3].dx) + samples4[3].radius
			assertTrue(wingReach4 >= tipX4 - 0.01, "tier-4 wingtip sample reaches the fin tip")
			assertTrue(samples4[3].dx == -samples4[4].dx, "wingtip samples mirror")
			-- Nose-only graze: center sphere misses, body samples hit.
			local noseBoxCenter = { 0, 22, -9 }
			local noseBoxSize = { 2, 2, 2 }
			local centerOnly = HitDetection.sweepSphereAABB(
				{ 0, 22, 0 },
				{ 0, 22, -4 },
				balance.FLIGHT.ROCKET_RADIUS,
				noseBoxCenter,
				noseBoxSize
			)
			assertTrue(
				not centerOnly,
				"center sphere alone misses the nose graze (the old ghosting)"
			)
			local bodyHit = HitDetection.sweepBodySamples(
				{ 0, 22, 0 },
				{ 0, 22, -4 },
				samples0,
				noseBoxCenter,
				noseBoxSize
			)
			assertTrue(bodyHit, "nose sample registers the visual graze")
			-- Wingtip-only graze on a Tier-4 morph.
			local wingBoxCenter = { 4.6, 22, 1.5 }
			local wingBoxSize = { 1.2, 1.2, 1.2 }
			local wingCenterOnly = HitDetection.sweepSphereAABB(
				{ 0, 22, 0 },
				{ 0, 22, -2 },
				balance.FLIGHT.ROCKET_RADIUS,
				wingBoxCenter,
				wingBoxSize
			)
			assertTrue(not wingCenterOnly, "center sphere alone misses the wingtip graze")
			local wingHit = HitDetection.sweepBodySamples(
				{ 0, 22, 0 },
				{ 0, 22, -2 },
				samples4,
				wingBoxCenter,
				wingBoxSize
			)
			assertTrue(wingHit, "wingtip sample registers the fin graze")
			-- A far box still misses everything (no phantom hits).
			local farHit = HitDetection.sweepBodySamples(
				{ 0, 22, 0 },
				{ 0, 22, -4 },
				samples4,
				{ 30, 22, -9 },
				{ 2, 2, 2 }
			)
			assertTrue(not farHit, "far geometry never phantom-hits")
			-- RunCore carries the morph the samples are built from.
			local loanerRun =
				RunCore.createRun(1, 777, TrackSystem.getPresetBuild("cotd_loaner"), false, true)
			assertEq(loanerRun.morph.chassisTier, 4, "loaner run morph is Tier 4")
			local starterRun = RunCore.createRun(1, 777, TrackSystem.defaultLevels(), false, false)
			assertEq(starterRun.morph.chassisTier, 0, "starter run morph is Tier 0")
			contains(
				readSrc("src/shared/RunCore.lua"),
				"sweepBodySamples",
				"RunCore sweeps body samples, not a bare center sphere"
			)
			-- Row 235: exponential curve -- fine at center, full at edge.
			assertNear(FlightFeel.steerCurve(0), 0, 0.001, "curve zero at center")
			assertNear(FlightFeel.steerCurve(1), 1, 0.001, "curve full at right edge")
			assertNear(FlightFeel.steerCurve(-1), -1, 0.001, "curve full at left edge")
			assertNear(
				FlightFeel.steerCurve(0.5),
				0.3452,
				0.001,
				"half stick compresses with deadzone 0.08 + exponent 1.6"
			)
			assertNear(FlightFeel.steerCurve(-0.5), -0.3452, 0.001, "curve is odd-symmetric")
			assertTrue(0.3 > math.abs(FlightFeel.steerCurve(0.3)), "center region stays precise")
			assertEq(FlightFeel.steerCurve(0 / 0), 0, "NaN steer sanitizes to center")
			local prev = -2
			for _, v in { -1, -0.75, -0.5, -0.25, 0, 0.25, 0.5, 0.75, 1 } do
				local c = FlightFeel.steerCurve(v)
				assertTrue(c > prev, "curve strictly increasing at " .. tostring(v))
				prev = c
			end
			-- Server applies the same curve: half stick moves far less far
			-- than a linear stick would (32 turn rate * 0.3375 * 0.1s).
			local curveRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			curveRun.pos = { 0, 30, 0 }
			RunCore.step(
				curveRun,
				0.1,
				{ steerX = 0.5, steerY = 0, throttle = 1.0, airBrake = false }
			)
			assertTrue(
				curveRun.pos[1] > 0.8 and 1.4 > curveRun.pos[1],
				"curved half-stick lateral travel, got " .. tostring(curveRun.pos[1])
			)
			-- Row 234: releasing the stick auto-levels instead of sinking.
			local levelRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			levelRun.pos = { 0, 40, 0 }
			levelRun.vel = { 0, -20, -levelRun.stats.cruiseSpeed }
			for _ = 1, 12 do
				RunCore.step(
					levelRun,
					0.1,
					{ steerX = 0, steerY = 0, throttle = 1.0, airBrake = false }
				)
			end
			assertTrue(
				levelRun.vel[2] > -4,
				"auto-level arrests the sink, vy=" .. tostring(levelRun.vel[2])
			)
			assertTrue(0 > levelRun.vel[2], "auto-level settles to the gentle desired sink")
			-- Boundary graze event fires on wall contact (row 238 server half).
			local wallRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			wallRun.pos = { 43, 30, 0 }
			RunCore.step(
				wallRun,
				0.25,
				{ steerX = 1, steerY = 0, throttle = 1.0, airBrake = false }
			)
			assertTrue(wallRun.stepEvents.wallBounce ~= nil, "wall graze emits the bounce event")
			assertEq(
				wallRun.stepEvents.wallBounce.normal[1],
				-1,
				"right-wall graze normal points left"
			)
		end,
	},
	{
		name = "FP4 rows 227/228/240: afterburner diamonds, air-brake flaps+decel, sonic-boom cone gating",
		run = function()
			assertTrue(
				FlightFeel.afterburnerActive(1.65, false, false),
				"high throttle engages afterburner"
			)
			assertTrue(
				not FlightFeel.afterburnerActive(1.0, false, false),
				"cruise throttle does not"
			)
			assertTrue(
				not FlightFeel.afterburnerActive(1.65, true, false),
				"air-brake kills afterburner"
			)
			assertTrue(
				not FlightFeel.afterburnerActive(1.65, false, true),
				"glide kills afterburner"
			)
			-- Row 228: flap deploy travels in 0.14s, angle 5 -> 54 deg.
			assertNear(
				FlightFeel.brakeDeployStep(0, true, 0.05),
				0.05 / 0.14,
				0.01,
				"one 50ms frame of flap travel (dt clamps per frame)"
			)
			local deploy = 0
			for _ = 1, 10 do
				deploy = FlightFeel.brakeDeployStep(deploy, true, 1 / 60)
			end
			assertNear(deploy, 1, 0.01, "flaps fully deployed within 200ms of 60Hz frames")
			local retract = 1
			for _ = 1, 5 do
				retract = FlightFeel.brakeDeployStep(retract, false, 1 / 60)
			end
			assertTrue(
				retract > 0.3 and 0.7 > retract,
				"flaps retract symmetrically, got " .. tostring(retract)
			)
			assertNear(FlightFeel.brakeDeployStep(0.4, true, 0), 0.4, 0.001, "zero dt holds deploy")
			assertNear(
				FlightFeel.brakeFlapAngleRad(0) * 180 / math.pi,
				5,
				0.01,
				"closed flap angle"
			)
			assertNear(FlightFeel.brakeFlapAngleRad(1) * 180 / math.pi, 54, 0.01, "open flap angle")
			assertNear(
				FlightFeel.brakeFlapAngleRad(0.5) * 180 / math.pi,
				29.5,
				0.01,
				"mid-travel flap angle"
			)
			-- Server decel is real: braking sheds most cruise speed fast.
			local function speedAfter(brake)
				local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
				run.pos = { 0, 40, 0 }
				for _ = 1, 10 do
					RunCore.step(
						run,
						0.1,
						{ steerX = 0, steerY = 0, throttle = 1.0, airBrake = brake }
					)
				end
				return run.speed
			end
			local cruiseSpeedNow = speedAfter(false)
			local brakeSpeedNow = speedAfter(true)
			assertTrue(brakeSpeedNow > 5, "brake keeps a floor of control speed")
			assertTrue(
				cruiseSpeedNow * 0.7 > brakeSpeedNow,
				"air-brake bleeds at least 30% speed inside 1s"
			)
			-- Row 240: sonic cone only on the Mach crossing with Afterburner.
			assertTrue(
				FlightFeel.sonicBoomActive(120, 1.65, false, false, true),
				"Mach+ with Afterburner fires"
			)
			assertTrue(
				not FlightFeel.sonicBoomActive(120, 1.65, false, false, false),
				"no Afterburner unlock, no cone"
			)
			assertTrue(
				not FlightFeel.sonicBoomActive(99, 1.65, false, false, true),
				"below Mach 1 no cone"
			)
			assertTrue(
				not FlightFeel.sonicBoomActive(120, 1.65, true, false, true),
				"braking kills the cone"
			)
			assertTrue(
				FlightFeel.crossesSonicThreshold(99, 100),
				"crossing detected at exactly 100"
			)
			assertTrue(
				not FlightFeel.crossesSonicThreshold(100, 140),
				"already supersonic is not a crossing"
			)
			assertTrue(
				not FlightFeel.crossesSonicThreshold(80, 99),
				"subsonic approach is not a crossing"
			)
			-- Wiring: diamonds, flaps, cone, turbine-rise audio.
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "AfterburnerShock_", "shock diamonds behind the nozzle (row 227)")
			contains(rv, "brakeDeployStep", "flap travel from the shared deploy curve (row 228)")
			contains(rv, "sonicBoomActive", "cone gated by the shared Mach rule (row 240)")
			contains(rv, "SonicBoomCone", "vapor cone part exists (row 240)")
			contains(rv, "reversePuff", "blue reverse-thrust puffs (row 228)")
			local ac = readSrc("src/client/AudioController.lua")
			contains(ac, "afterburnerBoost", "turbine pitch rise on held throttle (row 227)")
			contains(
				readSrc("src/client/FlightController.lua"),
				"getEffectiveThrottle",
				"client feeds live throttle to the audio engine (row 227)"
			)
		end,
	},
	{
		name = "FP4 rows 229/230/231/243: 1.0s pad takeoff + hover-bob, 0.6s crash beat, 0.75s engine-out glide",
		run = function()
			assertEq(FlightFeel.LAUNCH_TAKEOFF_SECONDS, 1.0, "takeoff beat is exactly 1.0s")
			assertEq(FlightFeel.CRASH_BEAT_SECONDS, 0.6, "crash beat is exactly 0.6s")
			assertNear(FlightFeel.GLIDE_SECONDS, 0.75, 0.001, "engine-out glide is 0.75s")
			assertNear(
				FlightFeel.GLIDE_SECONDS,
				balance.FLIGHT.FUEL_GRACE_GLIDE_SECONDS,
				0.001,
				"glide mirrors server config"
			)
			-- Launch ease: cubic out from pad (0) to flight line (1).
			assertNear(FlightFeel.launchEase(0), 0, 0.001, "ease starts at the pad")
			assertNear(FlightFeel.launchEase(1), 1, 0.001, "ease lands on the flight line")
			assertNear(FlightFeel.launchEase(0.5), 0.875, 0.001, "cubic ease midpoint")
			assertNear(FlightFeel.launchEase(5), 1, 0.001, "ease clamps past the beat")
			assertNear(FlightFeel.launchEase(-1), 0, 0.001, "ease clamps before the beat")
			-- Row 243: ignition hover-bob breathes only inside the beat.
			assertNear(FlightFeel.launchHoverBob(0), 0, 0.001, "bob starts neutral")
			local bobSeen = false
			for i = 1, 20 do
				local b = FlightFeel.launchHoverBob(i * 0.04)
				assertTrue(0.36 >= math.abs(b), "bob stays subtle")
				if b > 0.05 then
					bobSeen = true
				end
			end
			assertTrue(bobSeen, "bob actually rises during ignition")
			assertNear(FlightFeel.launchHoverBob(1), 0, 0.001, "bob gone at liftoff")
			assertNear(FlightFeel.launchHoverBob(2), 0, 0.001, "bob stays gone in flight")
			-- Row 230: crash pose tumbles and pulls the camera back.
			local pose0 = FlightFeel.crashPose(0)
			assertNear(pose0.progress, 0, 0.001, "crash starts neutral")
			assertNear(pose0.rollRad, 0, 0.001, "no tumble at impact instant")
			local poseMid = FlightFeel.crashPose(0.3)
			assertNear(poseMid.progress, 0.5, 0.001, "crash half-way at 0.3s")
			assertNear(poseMid.rollRad * 180 / math.pi, 110, 0.01, "mid-beat roll is 110 deg")
			assertTrue(0 > poseMid.fallY, "wreck falls during the beat")
			assertTrue(poseMid.pullback > 0, "camera pulls back during the beat")
			local poseEnd = FlightFeel.crashPose(2)
			assertNear(poseEnd.progress, 1, 0.001, "crash pose clamps at beat end")
			assertNear(poseEnd.rollRad * 180 / math.pi, 220, 0.01, "full spin-out roll")
			-- Row 231 server half: fuel-out glide lasts the full 0.75s.
			local glideRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			glideRun.pos = { 0, 40, 0 }
			glideRun.fuel = 0
			for _ = 1, 7 do
				RunCore.step(
					glideRun,
					0.1,
					{ steerX = 0, steerY = 0, throttle = 1.0, airBrake = false }
				)
			end
			assertTrue(not glideRun.ended, "still gliding at 0.7s of fuel-out")
			for _ = 1, 3 do
				RunCore.step(
					glideRun,
					0.1,
					{ steerX = 0, steerY = 0, throttle = 1.0, airBrake = false }
				)
			end
			assertTrue(glideRun.ended, "glide gives out right after 0.75s")
			assertEq(glideRun.endReason, "fuel", "glide-out ends as fuel")
			assertTrue(FlightFeel.glideActive(0), "zero fuel reads as gliding")
			assertTrue(not FlightFeel.glideActive(3), "fuel remaining kills the glide read")
			assertTrue(
				6.1 > math.abs(FlightFeel.glideWobbleRollRad(0.7) * 180 / math.pi),
				"glide wobble stays a wobble"
			)
			-- Client wiring for the beats.
			local fc = readSrc("src/client/FlightController.lua")
			contains(fc, "crashPose", "crash beat poses the wreck (row 230)")
			contains(fc, "launchHoverBob", "pad hover-bob in the launch blend (rows 229/243)")
			contains(fc, "setLaunching", "launch flame surge armed at run start (row 229)")
			contains(fc, "LAUNCH_PAD_HEIGHT", "blast-off starts at pad height (row 229)")
			contains(
				readSrc("src/client/ClientBootstrap.client.lua"),
				"task.delay(0.6",
				"Run Complete surface waits out the crash beat (row 230)"
			)
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "glideWobblePitchRad", "sputtering nose wobble while gliding (row 231)")
			contains(rv, "setLaunching", "rig-side launch boost exists (row 229)")
		end,
	},
	{
		name = "FP4 rows 232/233/237/238: debris lens fade, damage progression, ground skim, boundary shimmer+graze",
		run = function()
			-- Row 232: debris fades inside 14 studs of the lens only.
			assertNear(
				FlightFeel.debrisLensTransparency(3),
				0.85,
				0.001,
				"point-blank debris fades hard"
			)
			assertNear(
				FlightFeel.debrisLensTransparency(13.9),
				0.85,
				0.001,
				"just inside 14 still fades"
			)
			assertNear(
				FlightFeel.debrisLensTransparency(14),
				0,
				0.001,
				"at 14 studs debris is solid again"
			)
			assertNear(FlightFeel.debrisLensTransparency(200), 0, 0.001, "far debris untouched")
			-- Row 233: white smoke  66pct hull, sparks+dark below 33pct, sputter at 15pct fuel.
			local light = FlightFeel.damageVisualState(0.65, 1)
			assertTrue(light.whiteSmoke, "white smoke under 66pct hull")
			assertTrue(not light.sparks and not light.darkSmoke, "no sparks in the light band")
			local heavy = FlightFeel.damageVisualState(0.32, 1)
			assertTrue(heavy.sparks and heavy.darkSmoke, "sparks + dark smoke under 33pct hull")
			assertTrue(not heavy.whiteSmoke, "light smoke hands over to heavy damage")
			assertTrue(
				not FlightFeel.damageVisualState(0.66, 1).whiteSmoke,
				"exactly 66pct is still clean"
			)
			assertTrue(
				FlightFeel.damageVisualState(1, 0.15).sputterPuffs,
				"sputter puffs at 15pct fuel"
			)
			assertTrue(
				not FlightFeel.damageVisualState(1, 0.16).sputterPuffs,
				"no sputter puffs above 15pct fuel"
			)
			assertTrue(
				not FlightFeel.damageVisualState(1, 1).sputterPuffs,
				"full tanks never sputter"
			)
			-- Row 237: dust wake inside 10 studs at speed, sparks faster.
			assertTrue(FlightFeel.groundSkimActive(10, 45), "skim dust at 10 studs / 45 speed")
			assertTrue(not FlightFeel.groundSkimActive(10.1, 90), "no skim dust above 10 studs")
			assertTrue(not FlightFeel.groundSkimActive(5, 44), "no skim dust when slow")
			assertTrue(FlightFeel.groundSkimSparkActive(5, 70), "spark wake at 70+ speed")
			assertTrue(not FlightFeel.groundSkimSparkActive(5, 69), "dust only below spark speed")
			-- Row 238: shimmer fades in over 15 studs; graze inside 2 studs.
			assertNear(FlightFeel.boundaryShimmerT(0), 1, 0.001, "shimmer full at the wall")
			assertNear(FlightFeel.boundaryShimmerT(15), 0, 0.001, "shimmer gone 15 studs out")
			assertNear(FlightFeel.boundaryShimmerT(7.5), 0.5, 0.001, "shimmer half at 7.5 studs")
			assertTrue(FlightFeel.boundaryGraze(2), "graze inside 2 studs")
			assertTrue(not FlightFeel.boundaryGraze(2.1), "no graze past 2 studs")
			-- Wiring.
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"damageVisualState",
				"rig damage bands from FlightFeel (row 233)"
			)
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"groundSkimActive",
				"skim wake from FlightFeel (row 237)"
			)
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"boundaryShimmerT",
				"shimmer patch from FlightFeel (row 238)"
			)
			contains(
				readSrc("src/client/EffectsController.lua"),
				"debrisLensTransparency",
				"lens fade from FlightFeel (row 232)"
			)
			contains(
				readSrc("src/client/FlightController.lua"),
				"onBoundaryGraze",
				"graze camera nudge exists (row 238)"
			)
			contains(
				readSrc("src/client/ClientBootstrap.client.lua"),
				"onBoundaryGraze",
				"WallBounce routes to the graze nudge (row 238)"
			)
			contains(
				readSrc("src/client/ClientBootstrap.client.lua"),
				"spawnWallSpark",
				"graze spark still fires (row 238)"
			)
		end,
	},
	{
		name = "FP4 row 236: tier-behavior firings surface kinds + server flags (ablative/shockwave/ignition/core-lock)",
		run = function()
			local all = FlightFeel.behaviorPulseKinds({
				usedAblative = true,
				usedShockwave = true,
				usedIgnition = true,
				usedCoreLock = true,
			})
			assertEq(#all, 4, "all four behavior kinds surface")
			assertEq(all[1], "ablative", "ablative first")
			assertEq(all[2], "shockwave", "shockwave second")
			assertEq(all[3], "ignition", "ignition third")
			assertEq(all[4], "core_lock", "core-lock fourth")
			assertEq(#FlightFeel.behaviorPulseKinds({}), 0, "no firing, no pulses")
			assertNear(
				FlightFeel.behaviorPulseDuration("ignition"),
				0.9,
				0.001,
				"ignition glow lingers longest"
			)
			assertNear(
				FlightFeel.behaviorPulseDuration("shockwave"),
				0.65,
				0.001,
				"shockwave ring duration"
			)
			assertNear(
				FlightFeel.behaviorPulseDuration("mystery"),
				0.65,
				0.001,
				"unknown kind falls back safely"
			)
			-- Ablative: first stone hit is free (hull sum 8 unlocks it).
			local hullLevels = TrackSystem.defaultLevels()
			hullLevels.max_integrity = 8
			local hullStats = TrackSystem.computeStats(hullLevels)
			assertTrue(hullStats.behaviors.hull_ablative == true, "ablative unlocked at hull sum 8")
			local abCost, abUsed =
				DamageModel.computeHullCost("stone", 90, hullStats, false, true, 0)
			assertNear(abCost, 0, 0.001, "ablative stone hit costs zero hull")
			assertTrue(abUsed == true, "ablative firing flagged")
			-- Ignition: manual wood runtime at high impulse (warhead sum 40+).
			local warLevels = TrackSystem.defaultLevels()
			for id in warLevels do
				warLevels[id] = 20
			end
			local warStats = TrackSystem.computeStats(warLevels)
			assertTrue(
				warStats.behaviors.warhead_ignition == true,
				"ignition unlocked at warhead sum 40"
			)
			local spec = {
				id = "probe_wood",
				kind = "wall",
				materialId = "wood",
				maxHealth = 100000,
				baseDamageValue = 10,
				isLoadBearing = false,
				isWeakPoint = false,
				isCore = false,
				supportedBy = {},
				position = { 0, 20, -50 },
				size = { 4, 4, 4 },
				debrisLifetime = 2,
				unanchorBatch = 1,
			}
			local runtime = DamageModel.createSegmentRuntime(1, "suburbia", { spec })
			local ignOutcome = DamageModel.applyImpact(
				runtime,
				"probe_wood",
				200,
				warStats,
				1000,
				1,
				false,
				false,
				0
			)
			assertTrue(ignOutcome.usedIgnition == true, "high-speed wood strike flags ignition")
			assertTrue(ignOutcome.appliedDamage > 0, "ignition strike dealt damage")
			-- Shockwave: first damaging impact of the run only (warhead sum 8).
			local shockLevels = TrackSystem.defaultLevels()
			shockLevels.mass_class = 8
			local shockRun = RunCore.createRun(1, 4242, shockLevels, false, false)
			assertTrue(
				shockRun.stats.behaviors.warhead_shockwave == true,
				"shockwave unlocked at warhead sum 8"
			)
			local seg1 = shockRun.runtimes[1]
			assertTrue(seg1 ~= nil and #seg1.partOrder > 1, "segment 1 runtime ready")
			local firstId = seg1.partOrder[1]
			local firstOut = RunCore.reportImpact(shockRun, 1, firstId, nil, { 0, 0, 1 })
			assertTrue(firstOut ~= nil and firstOut.appliedDamage > 0, "first impact damages")
			assertTrue(firstOut.usedShockwave == true, "first impact flags shockwave")
			local secondId = seg1.partOrder[2]
			local secondOut = RunCore.reportImpact(shockRun, 1, secondId, nil, { 0, 0, 1 })
			if secondOut ~= nil then
				assertTrue(secondOut.usedShockwave == false, "shockwave fires once per run")
			end
			-- Core Lock: air-braking precision hit on a real generated core.
			local lockLevels = TrackSystem.defaultLevels()
			lockLevels.turn_rate = 20
			lockLevels.throttle_response = 20
			lockLevels.magnet_radius = 20
			lockLevels.air_brake = 20
			lockLevels.mass_class = 20
			local lockRun = RunCore.createRun(1, 4242, lockLevels, false, false)
			assertTrue(
				lockRun.stats.behaviors.guidance_core_lock == true,
				"core lock unlocked at guidance sum 40"
			)
			lockRun.airBrakeActive = true
			local foundSeg, foundId = nil, nil
			for segIdx = 1, 40 do
				RunCore.ensureSegmentsAhead(lockRun, segIdx, 2)
				local rt = lockRun.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						local ps = rt.parts[pid]
						if
							ps ~= nil
							and not ps.broken
							and (ps.spec.isCore or ps.spec.kind == "core")
						then
							foundSeg = segIdx
							foundId = pid
							break
						end
					end
				end
				if foundId ~= nil then
					break
				end
			end
			assertTrue(foundId ~= nil, "a real core exists in generated segments")
			local lockOut = RunCore.reportImpact(lockRun, foundSeg, foundId, nil, { 0, 0, 1 })
			assertTrue(
				lockOut ~= nil and lockOut.usedCoreLock == true,
				"air-brake core hit flags core-lock"
			)
			-- Client wiring: outcome flags flow to the pulse kinds.
			contains(
				readSrc("src/client/FlightController.lua"),
				"behaviorPulseKinds",
				"client pulses per fired behavior (row 236)"
			)
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"behaviorKind",
				"rig renders per-kind pulses (row 236)"
			)
			contains(
				readSrc("src/client/ClientBootstrap.client.lua"),
				"usedAblative/Shockwave/Ignition/CoreLock",
				"outcome flags routed to FlightController (row 236)"
			)
		end,
	},
	{
		name = "FP4 rows 239/241/242/244 + tick telemetry: tapered ribbons, locked flight camera, keyboard/gamepad parity, CONDENM helix",
		run = function()
			-- Row 239: finite, tapered ribbons (never infinite beams).
			assertNear(
				FlightFeel.RIBBON_LIFETIME_SECONDS,
				0.42,
				0.001,
				"ribbon lifetime is finite and short"
			)
			assertTrue(
				FlightFeel.RIBBON_TAPER_END == 1 and FlightFeel.RIBBON_TAPER_START > 0,
				"ribbon tapers to invisible"
			)
			assertTrue(
				FlightFeel.RIBBON_TAPER_END > FlightFeel.RIBBON_TAPER_START,
				"taper fades along the ribbon"
			)
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"RIBBON_LIFETIME_SECONDS",
				"trails use the finite lifetime (row 239)"
			)
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"wingTipOffsetX",
				"ribbons attach at real wingtips (row 239)"
			)
			-- Row 241: touch-drag camera rotation locked during flight.
			assertTrue(FlightFeel.flightCameraLocked(true), "camera locked in flight")
			assertTrue(not FlightFeel.flightCameraLocked(false), "camera free outside flight")
			assertTrue(not FlightFeel.canRotateFlightCamera(true), "no rotation handler in flight")
			assertTrue(FlightFeel.canRotateFlightCamera(false), "rotation allowed in hub")
			local fc = readSrc("src/client/FlightController.lua")
			contains(fc, "flightCameraLocked", "touch handler checks the flight lock (row 241)")
			contains(fc, "Scriptable", "chase camera is script-driven in flight (row 241)")
			-- Row 242: verbatim mapping -- Space throttle, Shift air-brake.
			assertEq(FlightFeel.inputActionForKey("Space"), "throttle", "Space is throttle")
			assertEq(
				FlightFeel.inputActionForKey("LeftShift"),
				"air_brake",
				"LeftShift is air-brake"
			)
			assertEq(
				FlightFeel.inputActionForKey("RightShift"),
				"air_brake",
				"RightShift is air-brake"
			)
			assertEq(FlightFeel.inputActionForKey("A"), "steer_left", "A steers left")
			assertEq(FlightFeel.inputActionForKey("Left"), "steer_left", "Left arrow steers left")
			assertEq(FlightFeel.inputActionForKey("D"), "steer_right", "D steers right")
			assertEq(
				FlightFeel.inputActionForKey("Right"),
				"steer_right",
				"Right arrow steers right"
			)
			assertEq(FlightFeel.inputActionForKey("W"), "steer_up", "W climbs")
			assertEq(FlightFeel.inputActionForKey("Up"), "steer_up", "Up arrow climbs")
			assertEq(FlightFeel.inputActionForKey("S"), "steer_down", "S dives")
			assertEq(FlightFeel.inputActionForKey("Down"), "steer_down", "Down arrow dives")
			assertEq(FlightFeel.inputActionForKey("ButtonR2"), "throttle", "RT is throttle")
			assertEq(FlightFeel.inputActionForKey("ButtonL2"), "air_brake", "LT is air-brake")
			assertEq(FlightFeel.inputActionForKey("Thumbstick1"), "stick", "left stick steers")
			assertEq(FlightFeel.inputActionForKey("Escape"), "", "unmapped keys stay unmapped")
			-- Gamepad axis deadzone rescale.
			assertNear(FlightFeel.gamepadAxis(0), 0, 0.001, "stick centered")
			assertNear(FlightFeel.gamepadAxis(0.1), 0, 0.001, "inside deadzone reads zero")
			assertNear(FlightFeel.gamepadAxis(1), 1, 0.001, "stick full right")
			assertNear(FlightFeel.gamepadAxis(-1), -1, 0.001, "stick full left")
			assertNear(FlightFeel.gamepadAxis(0.575), 0.5, 0.001, "deadzone rescales the travel")
			contains(fc, "inputActionForKey", "handlers consult the shared mapping (row 242)")
			contains(fc, "Thumbstick1", "gamepad stick polled (row 242)")
			contains(fc, "gamepadAxis", "stick passes the deadzone curve (row 242)")
			contains(fc, "gpThrottle", "RT held-state tracked (row 242)")
			contains(fc, "gpBrake", "LT held-state tracked (row 242)")
			-- Row 244: CONDEMN helix wraps the fuselage on a true spiral.
			local helix = FlightFeel.condemnHelixOffsets(16, 6, 2)
			assertEq(#helix, 16, "helix has 16 beads")
			assertNear(helix[1].z, -3, 0.001, "helix starts at the nose end")
			assertNear(helix[16].z, 3, 0.001, "helix ends at the tail end")
			for _, off in helix do
				local r = math.sqrt(off.x * off.x + off.y * off.y)
				assertNear(r, 2, 0.01, "every bead rides the fuselage radius")
			end
			assertEq(#FlightFeel.condemnHelixOffsets(0, 6, 2), 0, "no beads, no helix")
			assertEq(#FlightFeel.condemnHelixOffsets(1, 6, 2), 0, "a single bead is not a helix")
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"condemnHelixOffsets",
				"rig builds the helix for prestiged players (row 244)"
			)
			contains(
				readSrc("src/client/RocketVisuals.lua"),
				"CondemnHelix_",
				"helix beads bolt onto the chassis (row 244)"
			)
			-- Server tick telemetry the feel systems consume (rows 227/228/240).
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9242, "FeelProbe", profile)
			profile.TrackLevels.tank_capacity = 8
			local okStart, _, startRes =
				GameCore.handleStartRun(core, 9242, {}, 1000.5, "2026-12-09")
			assertTrue(okStart, "probe run starts")
			local okTick, _, tick = GameCore.handleFlightIntent(core, 9242, {
				runId = startRes.runId,
				steerX = 0,
				steerY = 0,
				throttle = balance.FLIGHT.MAX_THROTTLE,
				airBrake = true,
			}, 0.1, 1000.7)
			assertTrue(okTick, "probe tick passes")
			assertTrue(tick.airBrakeActive == true, "tick reports air-brake held")
			assertTrue(tick.afterburnerUnlocked == true, "tank-8 build has Afterburner unlocked")
			-- FP5 item 43: throttle slews over 0.35s, so one 0.1s tick
			-- from cruise 1.0 reaches 1.0 + (1.15 / 0.35) * 0.1.
			assertNear(tick.throttle, 1.3286, 0.001, "tick reports ramped live throttle")
		end,
	},
}
