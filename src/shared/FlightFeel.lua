--!strict
--[[
	FlightFeel - pure shared third-person rocket, camera & flight-feel rules
	for Demolition Day v2.4 Fix Pass 4 Section 8 (rows 216-245).
	Zero Roblox services so Lune specs assert the exact numbers the client
	chase camera, RocketVisuals rigs, EffectsController ghost/debris fades
	and the server RunCore swept-collision body samples use.
]]

local balance = require("./balance")

local FlightFeel = {}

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
-- Rows 216/223/224/225/226: dorsal chase camera, FOV, banking, roll, pitch
--------------------------------------------------------------------------------
FlightFeel.CAMERA_HEIGHT = 7.2 -- above the spine: dorsal silhouette + nose + canyon ahead
FlightFeel.CAMERA_PULLBACK_BASE = 19.0
FlightFeel.CAMERA_PULLBACK_SPEED_GAIN = 4.5
FlightFeel.CAMERA_BRAKE_PULLBACK_CUT = 2.2
FlightFeel.CAMERA_LOOK_HEIGHT = 2.8
FlightFeel.CAMERA_LOOK_AHEAD = 45
FlightFeel.FOV_CRUISE = 70
FlightFeel.FOV_MAX = 84
FlightFeel.FOV_BRAKE = 64
FlightFeel.CAMERA_BANK_DEG = 6.5 -- row 224: subtle 5-7 deg camera roll
FlightFeel.ROCKET_ROLL_DEG = 32 -- row 224: crisp 25-35 deg rocket roll
FlightFeel.ROCKET_PITCH_DEG = 18 -- row 225: nose pitch climbing / diving
FlightFeel.ROCKET_YAW_DEG = 12
FlightFeel.CAMERA_LAG_X = 4.2 -- row 223: spring-lag travel in studs at full steer
FlightFeel.CAMERA_LAG_Y = 2.0
FlightFeel.SPRING_STIFFNESS = 30
FlightFeel.SPRING_DAMPING = 10
FlightFeel.SPEED_LINE_MIN_SPEED = 100 -- row 226: wind streaks only above 100 m/s
FlightFeel.SONIC_MACH_SPEED = 100 -- row 240
FlightFeel.AFTERBURNER_THROTTLE = 1.15 -- rows 227/240

export type ChaseOffset = { height: number, back: number }

function FlightFeel.speedNorm(speed: number): number
	return clamp01((finite(speed, 45) - 45) / 55)
end

function FlightFeel.targetFov(speed: number, airBrake: boolean): number
	if airBrake then
		return FlightFeel.FOV_BRAKE
	end
	return FlightFeel.FOV_CRUISE
		+ FlightFeel.speedNorm(speed) * (FlightFeel.FOV_MAX - FlightFeel.FOV_CRUISE)
end

function FlightFeel.chaseCameraOffset(speedNorm01: number, airBrake: boolean): ChaseOffset
	local sn = clamp01(speedNorm01)
	local back = FlightFeel.CAMERA_PULLBACK_BASE + sn * FlightFeel.CAMERA_PULLBACK_SPEED_GAIN
	if airBrake then
		back -= FlightFeel.CAMERA_BRAKE_PULLBACK_CUT
	end
	return { height = FlightFeel.CAMERA_HEIGHT, back = back }
end

-- Row 223: spring-damped camera lag (semi-implicit Euler, stable at 60 Hz).
function FlightFeel.springStepAxis(
	current: number,
	velocity: number,
	target: number,
	dt: number
): (number, number)
	local cur = finite(current, finite(target, 0))
	local vel = finite(velocity, 0)
	local tgt = finite(target, cur)
	local step = math.clamp(finite(dt, 0), 0, 0.05)
	if step == 0 then
		return cur, vel
	end
	local accel = FlightFeel.SPRING_STIFFNESS * (tgt - cur) - FlightFeel.SPRING_DAMPING * vel
	vel += accel * step
	cur += vel * step
	return cur, vel
end

function FlightFeel.lagTarget(steerX: number, steerY: number): (number, number)
	return -finite(steerX, 0) * FlightFeel.CAMERA_LAG_X,
		-finite(steerY, 0) * FlightFeel.CAMERA_LAG_Y
end

-- Rows 224/225: camera bank, rocket roll, nose pitch/yaw from smoothed steer.
function FlightFeel.cameraBankRad(steerX: number): number
	return -finite(steerX, 0) * math.rad(FlightFeel.CAMERA_BANK_DEG)
end

function FlightFeel.rocketRollRad(steerX: number): number
	return -finite(steerX, 0) * math.rad(FlightFeel.ROCKET_ROLL_DEG)
end

function FlightFeel.nosePitchRad(steerY: number): number
	return finite(steerY, 0) * math.rad(FlightFeel.ROCKET_PITCH_DEG)
end

function FlightFeel.rocketYawRad(steerX: number): number
	return -finite(steerX, 0) * math.rad(FlightFeel.ROCKET_YAW_DEG)
end

-- Row 235 + FP5 item 50: steering deadzone (0.08) and exponential curve
-- exponent (1.6), exposed here as the single authoritative source and
-- mirrored by the FlightController STEER_CONFIG for fast mobile tuning.
-- RunCore applies it to authoritative intent; the client mirrors it for
-- visuals only, never to the payload (no double curve).
FlightFeel.STEERING_DEADZONE = 0.08
FlightFeel.STEER_CURVE_EXPONENT = 1.6

function FlightFeel.steerCurve(raw: number): number
	local v = math.clamp(finite(raw, 0), -1, 1)
	local mag = math.abs(v)
	local dz = FlightFeel.STEERING_DEADZONE
	if dz >= mag then
		return 0
	end
	local scaled = (mag - dz) / (1 - dz)
	local curved = 0.35 * scaled + 0.65 * (scaled ^ FlightFeel.STEER_CURVE_EXPONENT)
	return math.sign(v) * curved
end

-- Row 242: gamepad left-stick axis with deadzone rescale (server curves it).
FlightFeel.GAMEPAD_DEADZONE = 0.15
function FlightFeel.gamepadAxis(raw: number): number
	local v = math.clamp(finite(raw, 0), -1, 1)
	local mag = math.abs(v)
	local dz = FlightFeel.GAMEPAD_DEADZONE
	if dz >= mag then
		return 0
	end
	local scaled = (mag - dz) / (1 - dz)
	return math.sign(v) * math.clamp(scaled, 0, 1)
end

-- Row 242: input mapping. Space = throttle, Shift = air-brake (row 242
-- verbatim); WASD/arrows steer; gamepad RT/LT + left stick mirror it.
function FlightFeel.inputActionForKey(keyName: string): string
	if keyName == "A" or keyName == "Left" then
		return "steer_left"
	elseif keyName == "D" or keyName == "Right" then
		return "steer_right"
	elseif keyName == "W" or keyName == "Up" then
		return "steer_up"
	elseif keyName == "S" or keyName == "Down" then
		return "steer_down"
	elseif keyName == "Space" or keyName == "ButtonR2" then
		return "throttle"
	elseif keyName == "LeftShift" or keyName == "RightShift" or keyName == "ButtonL2" then
		return "air_brake"
	elseif keyName == "Thumbstick1" then
		return "stick"
	end
	return ""
end

--------------------------------------------------------------------------------
-- Rows 229/230/231/243: launch takeoff, crash beat, engine-out glide, bob
--------------------------------------------------------------------------------
FlightFeel.LAUNCH_TAKEOFF_SECONDS = 1.0
FlightFeel.LAUNCH_PAD_HEIGHT = 2.8
FlightFeel.LAUNCH_HOVER_BOB_AMPLITUDE = 0.35
FlightFeel.CRASH_BEAT_SECONDS = 0.6
FlightFeel.GLIDE_SECONDS = balance.FLIGHT.FUEL_GRACE_GLIDE_SECONDS -- 0.75 (row 231)

function FlightFeel.launchEase(elapsed: number): number
	local t = clamp01(elapsed / FlightFeel.LAUNCH_TAKEOFF_SECONDS)
	return 1 - (1 - t) * (1 - t) * (1 - t)
end

function FlightFeel.launchHoverBob(elapsed: number): number
	local e = finite(elapsed, 0)
	local dur = FlightFeel.LAUNCH_TAKEOFF_SECONDS
	if 0 > e or e >= dur then
		return 0
	end
	return math.sin(e * 9) * FlightFeel.LAUNCH_HOVER_BOB_AMPLITUDE * (1 - e / dur)
end

export type CrashPose = {
	progress: number,
	pitchRad: number,
	rollRad: number,
	fallY: number,
	pullback: number,
}

function FlightFeel.crashPose(elapsed: number): CrashPose
	local p = clamp01(finite(elapsed, 0) / FlightFeel.CRASH_BEAT_SECONDS)
	return {
		progress = p,
		pitchRad = -p * math.rad(80),
		rollRad = p * math.rad(220),
		fallY = -9 * p * p,
		pullback = 6 * p,
	}
end

function FlightFeel.glideActive(fuel: number): boolean
	return finite(fuel, 1) == 0
end

function FlightFeel.glideWobblePitchRad(now: number): number
	return math.sin(finite(now, 0) * 14) * math.rad(4.5)
end

function FlightFeel.glideWobbleRollRad(now: number): number
	return math.cos(finite(now, 0) * 11) * math.rad(6.0)
end

--------------------------------------------------------------------------------
-- Rows 219/220/222/232/233/237/238/239: shadow ring, ghost tag, reticle,
-- debris lens fade, damage progression, ground skim, boundary, ribbons
--------------------------------------------------------------------------------
FlightFeel.RETICLE_DISTANCE_STUDS = 45 -- row 222
FlightFeel.ALT_WARN_DISTANCE_STUDS = 12 -- row 219: red ring only within 12 studs
FlightFeel.GHOST_TAG_BASE_WIDTH_PX = 140
FlightFeel.GHOST_TAG_BASE_HEIGHT_PX = 30
FlightFeel.GHOST_TAG_SHRINK_FACTOR = 0.4 -- row 220: shrink BY 60%
FlightFeel.GHOST_TAG_HIDE_DISTANCE = 25 -- row 220: hidden within 25 studs of nose
FlightFeel.GHOST_TAG_OFFSET_Y = 5.4
FlightFeel.DEBRIS_LENS_FADE_DISTANCE = 14 -- row 232
FlightFeel.DEBRIS_LENS_TRANSPARENCY = 0.85
FlightFeel.DAMAGE_WHITE_SMOKE_THRESHOLD = 0.66 -- row 233 (crack light band)
FlightFeel.DAMAGE_SPARK_THRESHOLD = 0.33 -- row 233 (crack heavy band)
FlightFeel.SPUTTER_FUEL_RATIO = balance.FLIGHT.SPUTTER_FUEL_RATIO -- 0.15
FlightFeel.GROUND_SKIM_ALTITUDE = 10 -- row 237
FlightFeel.GROUND_SKIM_MIN_SPEED = 45
FlightFeel.GROUND_SKIM_SPARK_SPEED = 70
FlightFeel.BOUNDARY_SHIMMER_DISTANCE = 15 -- row 238 contact patch range
FlightFeel.BOUNDARY_GRAZE_DISTANCE = 2.0
FlightFeel.RIBBON_LIFETIME_SECONDS = 0.42 -- row 239: finite tapered ribbons
FlightFeel.RIBBON_TAPER_START = 0.30
FlightFeel.RIBBON_TAPER_END = 1.0

export type GhostTagState = {
	visible: boolean,
	widthPx: number,
	heightPx: number,
	offsetY: number,
}

function FlightFeel.ghostTagState(distanceToRocket: number): GhostTagState
	local w = FlightFeel.GHOST_TAG_BASE_WIDTH_PX * FlightFeel.GHOST_TAG_SHRINK_FACTOR
	local h = FlightFeel.GHOST_TAG_BASE_HEIGHT_PX * FlightFeel.GHOST_TAG_SHRINK_FACTOR
	local d = finite(distanceToRocket, 999)
	local visible = d > FlightFeel.GHOST_TAG_HIDE_DISTANCE
	return { visible = visible, widthPx = w, heightPx = h, offsetY = FlightFeel.GHOST_TAG_OFFSET_Y }
end

export type AltWarnState = { visible: boolean, isRed: boolean, transparency: number }

function FlightFeel.altWarnState(altitude: number): AltWarnState
	local alt = math.max(0, finite(altitude, 999))
	local within = FlightFeel.ALT_WARN_DISTANCE_STUDS >= alt
	if not within then
		return { visible = false, isRed = false, transparency = 1 }
	end
	local warnT = math.clamp(1 - alt / FlightFeel.ALT_WARN_DISTANCE_STUDS, 0, 1)
	return {
		visible = true,
		isRed = alt == math.min(alt, 7),
		transparency = 0.72 - warnT * 0.42,
	}
end

function FlightFeel.debrisLensTransparency(distanceToCamera: number): number
	local d = finite(distanceToCamera, 999)
	if FlightFeel.DEBRIS_LENS_FADE_DISTANCE > d then
		return FlightFeel.DEBRIS_LENS_TRANSPARENCY
	end
	return 0
end

export type DamageVisualState = {
	whiteSmoke: boolean,
	sparks: boolean,
	darkSmoke: boolean,
	sputterPuffs: boolean,
}

-- Row 233: white smoke below 66% hull, sparks + dark smoke below 33%,
-- sputtering black puffs at or below 15% fuel.
function FlightFeel.damageVisualState(hullRatio: number, fuelRatio: number): DamageVisualState
	local hull = clamp01(hullRatio)
	local fuel = clamp01(fuelRatio)
	local heavy = FlightFeel.DAMAGE_SPARK_THRESHOLD > hull
	return {
		whiteSmoke = (not heavy) and (FlightFeel.DAMAGE_WHITE_SMOKE_THRESHOLD > hull),
		sparks = heavy,
		darkSmoke = heavy,
		sputterPuffs = FlightFeel.SPUTTER_FUEL_RATIO >= fuel,
	}
end

function FlightFeel.groundSkimActive(altitude: number, speed: number): boolean
	return FlightFeel.GROUND_SKIM_ALTITUDE >= finite(altitude, 999)
		and finite(speed, 0) >= FlightFeel.GROUND_SKIM_MIN_SPEED
end

function FlightFeel.groundSkimSparkActive(altitude: number, speed: number): boolean
	return FlightFeel.GROUND_SKIM_ALTITUDE >= finite(altitude, 999)
		and finite(speed, 0) >= FlightFeel.GROUND_SKIM_SPARK_SPEED
end

function FlightFeel.boundaryShimmerT(distanceToBoundary: number): number
	local d = math.max(0, finite(distanceToBoundary, 999))
	return clamp01(1 - d / FlightFeel.BOUNDARY_SHIMMER_DISTANCE)
end

function FlightFeel.boundaryGraze(distanceToBoundary: number): boolean
	return FlightFeel.BOUNDARY_GRAZE_DISTANCE >= math.max(0, finite(distanceToBoundary, 999))
end

-- Rows 218/239: swept-wing geometry mirrored from RocketVisuals so ribbon
-- attach points and collision samples track the tier silhouette exactly.
function FlightFeel.wingSpanFor(chassisTier: number, guidanceStabilizers: number): number
	local tier = math.clamp(math.floor(finite(chassisTier, 0)), 0, 4)
	local stab = math.clamp(math.floor(finite(guidanceStabilizers, 0)), 0, 8)
	return 1.15 + tier * 0.2 + stab * 0.14
end

function FlightFeel.wingTipOffsetX(
	chassisTier: number,
	guidanceStabilizers: number,
	fuseDiam: number
): number
	local span = FlightFeel.wingSpanFor(chassisTier, guidanceStabilizers)
	return math.max(0.5, finite(fuseDiam, 1.65)) * 0.5 + span * 0.92
end

function FlightFeel.wingSweepDeg(chassisTier: number): number
	local tier = math.clamp(math.floor(finite(chassisTier, 0)), 0, 4)
	if tier >= 4 then
		return 32
	elseif tier >= 3 then
		return 24
	elseif tier >= 2 then
		return 16
	elseif tier >= 1 then
		return 8
	end
	return -8
end

--------------------------------------------------------------------------------
-- Rows 227/228/236/240/241/244/245: afterburner, brake flaps, behavior
-- pulses, sonic cone, flight camera lock, CONDEMN helix, body samples
--------------------------------------------------------------------------------

-- FP5 item 108: Guidance Vectored tier articulates the rear fins in third
-- person. Pure deflection math: roll steers the side fins (yaw), pitch
-- steers the top fin (pitch), each clamped to a readable +-0.6 rad swing.
FlightFeel.VECTOR_FIN_MAX_RAD = 0.6

function FlightFeel.vectorFinDeflectionRad(rollRad: number, pitchRad: number): (number, number)
	local yaw = math.clamp(
		finite(rollRad, 0) * 1.8,
		-FlightFeel.VECTOR_FIN_MAX_RAD,
		FlightFeel.VECTOR_FIN_MAX_RAD
	)
	local pitch = math.clamp(
		finite(pitchRad, 0) * 1.8,
		-FlightFeel.VECTOR_FIN_MAX_RAD,
		FlightFeel.VECTOR_FIN_MAX_RAD
	)
	return yaw, pitch
end

function FlightFeel.afterburnerActive(
	throttleNorm: number,
	airBrake: boolean,
	gliding: boolean
): boolean
	return finite(throttleNorm, 1) > FlightFeel.AFTERBURNER_THROTTLE
		and not airBrake
		and not gliding
end

function FlightFeel.sonicBoomActive(
	speed: number,
	throttleNorm: number,
	airBrake: boolean,
	gliding: boolean,
	afterburnerUnlocked: boolean
): boolean
	return finite(speed, 0) >= FlightFeel.SONIC_MACH_SPEED
		and afterburnerUnlocked == true
		and FlightFeel.afterburnerActive(throttleNorm, airBrake, gliding)
end

function FlightFeel.crossesSonicThreshold(prevSpeed: number, speed: number): boolean
	return FlightFeel.SONIC_MACH_SPEED > finite(prevSpeed, 0)
		and finite(speed, 0) >= FlightFeel.SONIC_MACH_SPEED
end

FlightFeel.BRAKE_FLAP_DEPLOY_SECONDS = 0.14 -- row 228: snappy flap travel
FlightFeel.BRAKE_FLAP_CLOSED_DEG = 5
FlightFeel.BRAKE_FLAP_OPEN_DEG = 54

function FlightFeel.brakeDeployStep(current: number, held: boolean, dt: number): number
	local cur = clamp01(current)
	local target = if held then 1 else 0
	local step = math.clamp(finite(dt, 0), 0, 0.05) / FlightFeel.BRAKE_FLAP_DEPLOY_SECONDS
	if target > cur then
		return math.min(target, cur + step)
	end
	return math.max(target, cur - step)
end

function FlightFeel.brakeFlapAngleRad(deploy01: number): number
	local d = clamp01(deploy01)
	local deg = FlightFeel.BRAKE_FLAP_CLOSED_DEG
		+ (FlightFeel.BRAKE_FLAP_OPEN_DEG - FlightFeel.BRAKE_FLAP_CLOSED_DEG) * d
	return math.rad(deg)
end

export type BehaviorFlags = {
	usedAblative: boolean?,
	usedShockwave: boolean?,
	usedIgnition: boolean?,
	usedCoreLock: boolean?,
}

-- Row 236: every tier-behavior firing kind, in fire order.
function FlightFeel.behaviorPulseKinds(flags: BehaviorFlags): { string }
	local kinds: { string } = {}
	if flags.usedAblative == true then
		table.insert(kinds, "ablative")
	end
	if flags.usedShockwave == true then
		table.insert(kinds, "shockwave")
	end
	if flags.usedIgnition == true then
		table.insert(kinds, "ignition")
	end
	if flags.usedCoreLock == true then
		table.insert(kinds, "core_lock")
	end
	return kinds
end

function FlightFeel.behaviorPulseDuration(kind: string): number
	if kind == "ablative" then
		return 0.5
	elseif kind == "ignition" then
		return 0.9
	elseif kind == "core_lock" then
		return 0.5
	end
	return 0.65
end

-- Row 241: touch-drag camera rotation is locked for the whole flight.
function FlightFeel.flightCameraLocked(inFlight: boolean): boolean
	return inFlight == true
end

function FlightFeel.canRotateFlightCamera(inFlight: boolean): boolean
	return not FlightFeel.flightCameraLocked(inFlight)
end

export type HelixOffset = { x: number, y: number, z: number }

-- Row 244: CONDEMN aura helix points wrapping the fuselage (1.5 turns).
function FlightFeel.condemnHelixOffsets(
	count: number,
	length: number,
	radius: number
): { HelixOffset }
	local n = math.clamp(math.floor(finite(count, 0)), 0, 48)
	local pts: { HelixOffset } = {}
	if n >= 2 then
		local len = math.max(0, finite(length, 0))
		local rad = math.max(0, finite(radius, 0))
		for i = 0, n - 1 do
			local t = i / (n - 1)
			local ang = t * math.rad(540)
			table.insert(pts, {
				x = math.cos(ang) * rad,
				y = math.sin(ang) * rad,
				z = -len * 0.5 + len * t,
			})
		end
	end
	return pts
end

--------------------------------------------------------------------------------
-- Row 245: swept-collision body samples. The visible rocket is longer than
-- one sphere: samples = center sphere (unchanged radius) + nose sphere +
-- two wingtip spheres, tier-aware, so visual grazes register and the
-- center line that balanced the game is untouched.
--------------------------------------------------------------------------------
export type BodySample = { dx: number, dy: number, dz: number, radius: number }

export type MorphLike = {
	chassisTier: number?,
	guidanceStabilizers: number?,
	engineTankScale: number?,
}

function FlightFeel.fuselageLengthFor(chassisTier: number): number
	local tier = math.clamp(math.floor(finite(chassisTier, 0)), 0, 4)
	return 6.2 + tier * 0.55
end

function FlightFeel.noseTipDistanceFor(chassisTier: number): number
	return FlightFeel.fuselageLengthFor(chassisTier) * 0.5 + 1.85
end

function FlightFeel.bodySamples(morph: MorphLike?): { BodySample }
	local tier = 0
	local stab = 0
	local tankScale = 1
	if morph ~= nil then
		tier = math.clamp(math.floor(finite(morph.chassisTier or 0, 0)), 0, 4)
		stab = math.clamp(math.floor(finite(morph.guidanceStabilizers or 0, 0)), 0, 8)
		tankScale = math.clamp(finite(morph.engineTankScale or 1, 1), 0.5, 1.65)
	end
	local fuseLen = FlightFeel.fuselageLengthFor(tier)
	local fuseDiam = (1.65 + tier * 0.14) * math.min(1.25, tankScale)
	local tipX = FlightFeel.wingTipOffsetX(tier, stab, fuseDiam)
	local wingZ = fuseLen * 0.32
	local wingCx = math.max(0.6, tipX - 0.45)
	return {
		{ dx = 0, dy = 0, dz = 0, radius = balance.FLIGHT.ROCKET_RADIUS },
		{ dx = 0, dy = 0, dz = -(fuseLen * 0.5 + 0.85), radius = 1.0 },
		{ dx = -wingCx, dy = 0, dz = wingZ, radius = 0.9 },
		{ dx = wingCx, dy = 0, dz = wingZ, radius = 0.9 },
	}
end

return FlightFeel
