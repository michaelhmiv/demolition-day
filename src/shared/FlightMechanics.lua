--!strict
--[[
	FlightMechanics — pure shared rules for FP5 Section 2 (items 26-50):
	air-brake feathering/precision, near-miss, dive momentum, ground
	effect, updraft slingshot, banking window, multi-bank, roof-skip,
	stall buffet, strafe-trim, launch boost/pitch, wall-kick, throttle
	ramp, air-brake bite, input buffer, pitch cap, last-gasp glide,
	reignition and clutch saves.

	Zero Roblox services so Lune specs assert the exact numbers the
	server RunCore/DamageModel/HitDetection and the client
	FlightController/RocketVisuals consume. All tunables live in
	balance.FLIGHT_MECHANICS. Item 50's deadzone/exponent canonical
	source is FlightFeel (mirrored in FlightController STEER_CONFIG).
]]

local balance = require("./balance")

local FlightMechanics = {}

local FM = balance.FLIGHT_MECHANICS

local function finite(v: number, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

local function clamp01(v: number): number
	return math.clamp(finite(v, 0), 0, 1)
end

--------------------------------------------------------------------------------
-- Item 26: Air-Brake Feathering — releasing before 0% starts recharge
-- immediately with zero lockout. Only holding all the way to 0% charges
-- the 2s overheat lockout (the same machine ReticleHud displays).
--------------------------------------------------------------------------------
export type CapacitorState = {
	charge: number,
	overheatedRemaining: number,
	wasHeld: boolean,
}

function FlightMechanics.newCapacitorState(): CapacitorState
	return {
		charge = FM.AIR_BRAKE_CAPACITOR_SECONDS,
		overheatedRemaining = 0,
		wasHeld = false,
	}
end

-- Returns (state, effectiveHeld, justOverheated, feathered).
function FlightMechanics.stepCapacitor(
	state: CapacitorState,
	held: boolean,
	dt: number,
	regenMult: number?
): (CapacitorState, boolean, boolean, boolean)
	local step = math.clamp(finite(dt, 0), 0, 0.25)
	local charge = math.clamp(
		finite(state.charge, FM.AIR_BRAKE_CAPACITOR_SECONDS),
		0,
		FM.AIR_BRAKE_CAPACITOR_SECONDS
	)
	local over = math.max(0, finite(state.overheatedRemaining, 0))
	if over > 0 then
		over = math.max(0, over - step)
		return {
			charge = 0,
			overheatedRemaining = over,
			wasHeld = held == true,
		},
			false,
			false,
			false
	end
	if held == true then
		charge = charge - step
		if 0 >= charge then
			return {
				charge = 0,
				overheatedRemaining = FM.AIR_BRAKE_OVERHEAT_SECONDS,
				wasHeld = true,
			},
				false,
				true,
				false
		end
		return { charge = charge, overheatedRemaining = 0, wasHeld = true }, true, false, false
	end
	-- Released: feathering is a held->released transition above 0% charge.
	local feathered = state.wasHeld == true and charge > 0
	local regen = FM.AIR_BRAKE_REGEN_PER_SEC * math.max(0, finite(regenMult or 1, 1))
	charge = math.min(FM.AIR_BRAKE_CAPACITOR_SECONDS, charge + step * regen)
	return { charge = charge, overheatedRemaining = 0, wasHeld = false }, false, false, feathered
end

function FlightMechanics.capacitorRatio(charge: number): number
	return clamp01(finite(charge, 0) / FM.AIR_BRAKE_CAPACITOR_SECONDS)
end

--------------------------------------------------------------------------------
-- Item 27: +15% Precision Multiplier during active Air-Brake (applied
-- once to core/weak-point precision hits; Core Lock uses the same bonus).
--------------------------------------------------------------------------------
function FlightMechanics.airBrakePrecisionMult(
	airBrakeActive: boolean,
	isPrecisionHit: boolean
): number
	if airBrakeActive == true and isPrecisionHit == true then
		return FM.AIR_BRAKE_PRECISION_MULT
	end
	return 1.0
end

--------------------------------------------------------------------------------
-- Item 28: Near-Miss / Close Shave — surface gap to a stone/steel box.
-- Gap is centre-to-AABB-surface distance minus the rocket radius, so a
-- skim that grazes the hitbox shell but never impacts reads ~0-4 studs.
--------------------------------------------------------------------------------
function FlightMechanics.surfaceGapStuds(
	pos: { number },
	specPos: { number },
	specSize: { number },
	rocketRadius: number
): number
	local dx = math.max(
		0,
		math.abs(finite(pos[1], 0) - finite(specPos[1], 0)) - finite(specSize[1], 0) * 0.5
	)
	local dy = math.max(
		0,
		math.abs(finite(pos[2], 0) - finite(specPos[2], 0)) - finite(specSize[2], 0) * 0.5
	)
	local dz = math.max(
		0,
		math.abs(finite(pos[3], 0) - finite(specPos[3], 0)) - finite(specSize[3], 0) * 0.5
	)
	return math.sqrt(dx * dx + dy * dy + dz * dz) - math.max(0, finite(rocketRadius, 0))
end

function FlightMechanics.isNearMiss(
	gapStuds: number,
	materialId: string,
	alreadyAwarded: boolean
): boolean
	if alreadyAwarded == true then
		return false
	end
	if materialId ~= "stone" and materialId ~= "steel" then
		return false
	end
	local gap = finite(gapStuds, 999)
	return gap >= 0 and FM.NEAR_MISS_SURFACE_STUDS >= gap
end

--------------------------------------------------------------------------------
-- Item 29: Dive Momentum / climb cost (true energy management).
--------------------------------------------------------------------------------
function FlightMechanics.diveMomentumBonus(vyIntent: number): number
	local vy = finite(vyIntent, 0)
	local excess = math.max(0, -vy - math.abs(FM.DIVE_MIN_VY))
	return math.min(FM.DIVE_BONUS_MAX, excess * FM.DIVE_BONUS_PER_VY)
end

function FlightMechanics.climbFuelMult(vyIntent: number): number
	local vy = finite(vyIntent, 0)
	if FM.CLIMB_MIN_VY >= vy then
		return 1.0
	end
	return math.min(FM.CLIMB_FUEL_MAX_MULT, 1 + (vy - FM.CLIMB_MIN_VY) * FM.CLIMB_FUEL_PER_VY)
end

--------------------------------------------------------------------------------
-- Item 30: Ground-Effect Skimming — steady flight at 6-10 studs.
--------------------------------------------------------------------------------
function FlightMechanics.inGroundEffectBand(altitude: number): boolean
	local alt = finite(altitude, 999)
	return alt >= FM.GROUND_EFFECT_MIN_ALTITUDE and FM.GROUND_EFFECT_MAX_ALTITUDE >= alt
end

-- Returns (timerSeconds, active) for this step's steady check.
function FlightMechanics.stepGroundEffect(
	timer: number,
	altitude: number,
	vyIntent: number,
	dt: number
): (number, boolean)
	local step = math.clamp(finite(dt, 0), 0, 0.25)
	local steady = FlightMechanics.inGroundEffectBand(altitude)
		and 8 >= math.abs(finite(vyIntent, 0))
	if steady == false then
		return 0, false
	end
	local nextTimer =
		math.min(FM.GROUND_EFFECT_STEADY_SECONDS, math.max(0, finite(timer, 0)) + step)
	return nextTimer, nextTimer >= FM.GROUND_EFFECT_STEADY_SECONDS
end

--------------------------------------------------------------------------------
-- Item 31: Updraft Slingshot — THROTTLE held on vent exit.
--------------------------------------------------------------------------------
function FlightMechanics.slingshotEligible(
	wasInUpdraft: boolean,
	inUpdraft: boolean,
	throttle: number,
	vyIntent: number
): boolean
	return wasInUpdraft == true
		and inUpdraft ~= true
		and finite(throttle, 1) >= FM.UPDRAFT_SLINGSHOT_MIN_THROTTLE
		and finite(vyIntent, 0) > 0
end

--------------------------------------------------------------------------------
-- Item 33: Banking Window (Vectored tier extends/strengthens it).
--------------------------------------------------------------------------------
function FlightMechanics.bankingDuration(vectored: boolean, pinball: boolean?): number
	local base = if vectored == true
		then FM.BANKING_VECTOR_WINDOW_SECONDS
		else FM.BANKING_WINDOW_SECONDS
	if pinball == true then
		base *= balance.BUILD.PINBALL_BANKING_WINDOW_MULT
	end
	return base
end

function FlightMechanics.bankingSteerMult(
	active: boolean,
	vectored: boolean,
	pinball: boolean?
): number
	if active ~= true then
		return 1.0
	end
	local mult = if vectored == true then FM.BANKING_VECTOR_STEER_MULT else FM.BANKING_STEER_MULT
	if pinball == true then
		mult *= balance.BUILD.PINBALL_BANKING_STEER_MULT
	end
	return mult
end

--------------------------------------------------------------------------------
-- Item 34: Multi-Bounce Ricochet rewards.
--------------------------------------------------------------------------------
function FlightMechanics.bankReward(bounceIndex: number): (number, string)
	local n = math.floor(finite(bounceIndex, 0))
	if n >= 3 then
		return FM.TRIPLE_BANK_MULT, "TRIPLE BANK!"
	elseif n == 2 then
		return FM.DOUBLE_BANK_MULT, "DOUBLE BANK!"
	end
	return 1.0, ""
end

--------------------------------------------------------------------------------
-- Item 37: Stall Buffet near the air-brake floor speed. The buffet band
-- sits just above the live brake-target speed (cruise x airBrakeStrength,
-- ~18 m/s on a starter build) so it warns as speed bleeds toward the
-- floor instead of firing at ordinary cruise.
--------------------------------------------------------------------------------
function FlightMechanics.brakeFloorSpeed(cruiseSpeed: number, airBrakeStrength: number): number
	return math.max(0, finite(cruiseSpeed, 56)) * math.clamp(finite(airBrakeStrength, 0.32), 0, 1)
end

function FlightMechanics.stallBuffetActive(speed: number, brakeFloorSpeed: number): boolean
	local s = finite(speed, 0)
	local floorSpeed = math.max(0, finite(brakeFloorSpeed, 0))
	return s > 0 and floorSpeed + FM.STALL_BUFFET_MARGIN >= s
end

--------------------------------------------------------------------------------
-- Item 38: Lateral strafe-trim while banked.
--------------------------------------------------------------------------------
function FlightMechanics.strafeTrimVelocity(steerX: number, banked: boolean): number
	if banked ~= true then
		return 0
	end
	local sx = math.clamp(finite(steerX, 0), -1, 1)
	local mag = math.abs(sx)
	if FM.STRAFE_TRIM_MIN_STEER >= mag then
		return 0
	end
	local frac = (mag - FM.STRAFE_TRIM_MIN_STEER) / (1 - FM.STRAFE_TRIM_MIN_STEER)
	return math.sign(sx) * frac * FM.STRAFE_TRIM_MAX_STUDS
end

function FlightMechanics.isBanked(steerX: number): boolean
	return math.abs(math.clamp(finite(steerX, 0), -1, 1)) > FM.STRAFE_TRIM_MIN_STEER
end

--------------------------------------------------------------------------------
-- Items 39/40: Launch Boost Timing + gentle launch pitch guard.
--------------------------------------------------------------------------------
function FlightMechanics.launchBoostEligible(
	elapsed: number,
	throttle: number,
	claimed: boolean
): boolean
	return claimed ~= true
		and finite(elapsed, 99) >= 0
		and FM.LAUNCH_BOOST_WINDOW_SECONDS >= finite(elapsed, 99)
		and finite(throttle, 1) >= FM.LAUNCH_BOOST_MIN_THROTTLE
end

function FlightMechanics.launchPitchAssistVy(
	elapsed: number,
	altitude: number,
	vyIntent: number
): number
	local vy = finite(vyIntent, 0)
	local e = finite(elapsed, 99)
	local alt = finite(altitude, 999)
	if FM.LAUNCH_PITCH_GUARD_SECONDS > e and FM.LAUNCH_PITCH_GUARD_MAX_ALTITUDE > alt then
		return math.max(vy, FM.LAUNCH_PITCH_MIN_VY)
	end
	return vy
end

--------------------------------------------------------------------------------
-- Item 41: Soft Wall-Kick — rotate the horizontal heading 8 degrees
-- back toward canyon centre. Returns the rotated (vx, vz).
--------------------------------------------------------------------------------
function FlightMechanics.wallKickVelocity(vx: number, vz: number, posX: number): (number, number)
	local x = finite(vx, 0)
	local z = finite(vz, 0)
	local px = finite(posX, 0)
	if px == 0 then
		return x, z
	end
	local yaw = math.atan2(x, -z)
	local kick = math.rad(FM.WALL_KICK_DEG)
	local targetYaw = if px > 0 then yaw - kick else yaw + kick
	if (px > 0 and 0 > targetYaw and yaw > 0) or (0 > px and targetYaw > 0 and 0 > yaw) then
		targetYaw = 0
	end
	local speedH = math.sqrt(x * x + z * z)
	if speedH == 0 then
		return x, z
	end
	return math.sin(targetYaw) * speedH, -math.cos(targetYaw) * speedH
end

--------------------------------------------------------------------------------
-- Item 42: Core Pierce eligibility (Landmark Core at >130 m/s).
--------------------------------------------------------------------------------
function FlightMechanics.corePierceEligible(speed: number, isLandmarkCore: boolean): boolean
	return isLandmarkCore == true and finite(speed, 0) > FM.CORE_PIERCE_MIN_SPEED
end

--------------------------------------------------------------------------------
-- Item 43: THROTTLE ramp: slews linearly so a full sweep takes 0.35s.
--------------------------------------------------------------------------------
function FlightMechanics.stepThrottle(current: number, target: number, dt: number): number
	local cur = finite(current, balance.FLIGHT.CRUISE_THROTTLE)
	local tgt = math.clamp(
		finite(target, balance.FLIGHT.CRUISE_THROTTLE),
		balance.FLIGHT.MIN_THROTTLE,
		balance.FLIGHT.MAX_THROTTLE
	)
	local step = math.clamp(finite(dt, 0), 0, 0.25)
	if step == 0 then
		return cur
	end
	local maxDelta = (
		(balance.FLIGHT.MAX_THROTTLE - balance.FLIGHT.MIN_THROTTLE) / FM.THROTTLE_RAMP_SECONDS
	) * step
	if tgt > cur then
		return math.min(tgt, cur + maxDelta)
	end
	return math.max(tgt, cur - maxDelta)
end

--------------------------------------------------------------------------------
-- Item 44: AIR-BRAKE deploy bite: 0->1 deploy in 0.15s, symmetric release.
--------------------------------------------------------------------------------
function FlightMechanics.stepBrakeDeploy(current: number, held: boolean, dt: number): number
	local cur = clamp01(current)
	local step = math.clamp(finite(dt, 0), 0, 0.25) / FM.AIR_BRAKE_DEPLOY_SECONDS
	if held == true then
		return math.min(1, cur + step)
	end
	return math.max(0, cur - step)
end

--------------------------------------------------------------------------------
-- Item 45: 0.2s input buffer. A released input stays effective through
-- its grace window; a fresh press of the opposite button cancels the
-- other grace (thumb slide = hand-off, never a dropped input).
--------------------------------------------------------------------------------
export type InputBufferState = {
	throttleGrace: number,
	brakeGrace: number,
	prevThrottle: boolean,
	prevBrake: boolean,
}

function FlightMechanics.newInputBufferState(): InputBufferState
	return { throttleGrace = 0, brakeGrace = 0, prevThrottle = false, prevBrake = false }
end

function FlightMechanics.stepInputBuffer(
	state: InputBufferState,
	throttleHeld: boolean,
	brakeHeld: boolean,
	dt: number
): (InputBufferState, boolean, boolean)
	local step = math.clamp(finite(dt, 0), 0, 0.25)
	local tGrace = math.max(0, finite(state.throttleGrace, 0))
	local bGrace = math.max(0, finite(state.brakeGrace, 0))
	local th = throttleHeld == true
	local br = brakeHeld == true
	if br and not state.prevBrake then
		tGrace = 0
	end
	if th and not state.prevThrottle then
		bGrace = 0
	end
	if th then
		tGrace = FM.INPUT_BUFFER_SECONDS
	else
		tGrace = math.max(0, tGrace - step)
	end
	if br then
		bGrace = FM.INPUT_BUFFER_SECONDS
	else
		bGrace = math.max(0, bGrace - step)
	end
	return {
		throttleGrace = tGrace,
		brakeGrace = bGrace,
		prevThrottle = th,
		prevBrake = br,
	},
		th or tGrace > 0,
		br or bGrace > 0
end

--------------------------------------------------------------------------------
-- Item 46: Pitch cap (+/-38 degrees) as a vertical-velocity clamp.
--------------------------------------------------------------------------------
function FlightMechanics.maxPitchVy(forwardSpeed: number): number
	local sp = math.max(0, finite(forwardSpeed, 0))
	return sp * math.tan(math.rad(FM.PITCH_CAP_DEG))
end

function FlightMechanics.clampPitchVelocity(vy: number, forwardSpeed: number): number
	local cap = FlightMechanics.maxPitchVy(forwardSpeed)
	return math.clamp(finite(vy, 0), -cap, cap)
end

--------------------------------------------------------------------------------
-- Item 47: Last-Gasp Glide pitch assist at 0% fuel.
--------------------------------------------------------------------------------
function FlightMechanics.glidePitchAssistVy(steerY: number, pitchRate: number): number
	local sy = math.clamp(finite(steerY, 0), -1, 1)
	return sy * (math.max(0, finite(pitchRate, 26)) * 0.5) + FM.GLIDE_LEVEL_SINK_VY
end

--------------------------------------------------------------------------------
-- Items 48/49: reignition (fuel was exactly 0%) and clutch save (-- fuel below 5% remaining).
--------------------------------------------------------------------------------
function FlightMechanics.isReignition(fuelBefore: number): boolean
	return finite(fuelBefore, 1) == 0
end

function FlightMechanics.isClutchSave(fuelBefore: number, maxFuel: number): boolean
	local maxF = math.max(1, finite(maxFuel, 1))
	local ratio = finite(fuelBefore, maxF) / maxF
	return ratio >= 0 and FM.CLUTCH_SAVE_FUEL_RATIO > ratio
end

return FlightMechanics
