--!strict
--[[
	PickupJuice — pure shared rules for FP4 Section 10 (rows 276-305):
	pickups, updrafts, distance gates, shatter VFX and audio/haptic juice.

	Zero Roblox services so Lune specs assert the exact numbers the 3D
	surfaces (FieldBuilder), client VFX/audio (EffectsController,
	AudioController, FlightController, RocketVisuals) and the server
	RunCore pickup/sky-ring checks consume. All tunables live in
	balance.JUICE / balance.PICKUPS.
]]

local balance = require("./balance")
local CurrencyFormat = require("./CurrencyFormat")

local PickupJuice = {}

local J = balance.JUICE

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
-- Row 276: distance gates — thin translucent holo archway, pixel shatter
--------------------------------------------------------------------------------
PickupJuice.GATE_RIBBON_HEIGHT = J.GATE_RIBBON_HEIGHT
PickupJuice.GATE_RIBBON_TRANSPARENCY = J.GATE_RIBBON_TRANSPARENCY
PickupJuice.GATE_PYLON_WIDTH = J.GATE_PYLON_WIDTH
PickupJuice.GATE_PYLON_TRANSPARENCY = J.GATE_PYLON_TRANSPARENCY
PickupJuice.GATE_SHATTER_PARTICLES = J.GATE_SHATTER_PARTICLES

function PickupJuice.gateRibbonBlocksView(): boolean
	-- A 1.1-stud ribbon at 78% transparency can never read as a solid bar.
	return J.GATE_RIBBON_HEIGHT <= 1.5 and J.GATE_RIBBON_TRANSPARENCY >= 0.7
end

--------------------------------------------------------------------------------
-- Rows 277-279: chunky 3D pickups, light pillars, icon badges
--------------------------------------------------------------------------------
PickupJuice.PICKUP_BEACON_HEIGHT = J.PICKUP_BEACON_HEIGHT
PickupJuice.PICKUP_BEACON_VISIBLE_DISTANCE = J.PICKUP_BEACON_VISIBLE_DISTANCE
PickupJuice.PICKUP_BADGE_HIDE_DISTANCE = J.PICKUP_BADGE_HIDE_DISTANCE
PickupJuice.PICKUP_BADGE_MAX_DISTANCE = J.PICKUP_BADGE_MAX_DISTANCE
PickupJuice.PICKUP_BADGE_SIZE_PX = J.PICKUP_BADGE_SIZE_PX
PickupJuice.PICKUP_BEACON_TRANSPARENCY = J.PICKUP_BEACON_TRANSPARENCY
PickupJuice.PICKUP_SPIN_RATE = J.PICKUP_SPIN_RATE
PickupJuice.CORE_BULLSEYE_SHOW_DISTANCE = J.CORE_BULLSEYE_SHOW_DISTANCE
PickupJuice.CORE_BULLSEYE_HIDE_DISTANCE = J.CORE_BULLSEYE_HIDE_DISTANCE

export type PickupVisual = {
	mainRgb: { number },
	accentRgb: { number },
	shapeName: string,
}

PickupJuice.PICKUP_VISUALS = {
	fuel = {
		mainRgb = { 52, 232, 112 },
		accentRgb = { 249, 115, 22 },
		shapeName = "jerrycan",
	},
	shield = {
		mainRgb = { 36, 198, 255 },
		accentRgb = { 210, 246, 255 },
		shapeName = "hex_shield",
	},
	score = {
		mainRgb = { 252, 212, 44 },
		accentRgb = { 255, 243, 176 },
		shapeName = "gold_star_crate",
	},
} :: { [string]: PickupVisual }

function PickupJuice.pickupVisual(kind: string): PickupVisual
	local vis = PickupJuice.PICKUP_VISUALS[kind]
	if vis ~= nil then
		return vis
	end
	local score = PickupJuice.PICKUP_VISUALS.score
	assert(score ~= nil, "PickupJuice entry missing")
	return score
end

function PickupJuice.pickupBobOffset(t: number, phase: number): number
	return math.sin(finite(t, 0) * 3.2 + finite(phase, 0)) * J.PICKUP_BOB_AMPLITUDE
end

-- Row 279: badge shows only inside its readable band and shrinks/fades on
-- approach (hidden within 18 studs, full size again by 60 studs).
function PickupJuice.badgeVisible(distance: number): boolean
	local d = finite(distance, 9999)
	return d > J.PICKUP_BADGE_HIDE_DISTANCE and d <= J.PICKUP_BADGE_MAX_DISTANCE
end

function PickupJuice.badgeSizePx(distance: number): number
	local d = finite(distance, 9999)
	local scale = math.clamp(d / 60, 0.55, 1)
	return math.floor(J.PICKUP_BADGE_SIZE_PX * scale + 0.5)
end

--------------------------------------------------------------------------------
-- Rows 280-282: destructible prop identity (tanker / shield depot / propane)
--------------------------------------------------------------------------------
export type PropVisual = {
	mainRgb: { number },
	accentRgb: { number },
	decal: string,
	ringKind: string,
}

PickupJuice.PROP_VISUALS = {
	tanker = {
		mainRgb = { 239, 36, 36 },
		accentRgb = { 240, 244, 248 },
		decal = "FUEL",
		ringKind = "fuel_base_ring",
	},
	depot = {
		mainRgb = { 14, 165, 233 },
		accentRgb = { 56, 189, 248 },
		decal = "SHIELD",
		ringKind = "shield_base_ring",
	},
	propane = {
		mainRgb = { 239, 36, 36 },
		accentRgb = { 255, 140, 36 },
		decal = "BOOM",
		ringKind = "blast_danger_ring",
	},
} :: { [string]: PropVisual }

function PickupJuice.propVisual(kind: string): PropVisual
	local vis = PickupJuice.PROP_VISUALS[kind]
	if vis ~= nil then
		return vis
	end
	local propane = PickupJuice.PROP_VISUALS.propane
	assert(propane ~= nil, "PickupJuice entry missing")
	return propane
end

-- Pulsing base-ring transparency shared by tankers/depots/propane (rows 280-282).
function PickupJuice.pulsingRingTransparency(t: number): number
	return math.clamp(0.45 + math.sin(finite(t, 0) * 4) * 0.22, 0.2, 0.75)
end

--------------------------------------------------------------------------------
-- Row 283: updraft columns — bold helices, animated chevrons, whoosh
--------------------------------------------------------------------------------
PickupJuice.UPDRAFT_BEAM_WIDTH = J.UPDRAFT_BEAM_WIDTH
PickupJuice.UPDRAFT_CHEVRON_COUNT = 3
PickupJuice.UPDRAFT_WHOOSH_PITCH = J.UPDRAFT_WHOOSH_PITCH

function PickupJuice.chevronBobOffset(t: number): number
	-- Chevrons rise through the column: a 0.9s sawtooth loop.
	local phase = (finite(t, 0) % 0.9) / 0.9
	return phase * 4 - 2
end

function PickupJuice.updraftLiftSurge(inUpdraft: boolean, boostRemaining: number): number
	-- Tactile surge: full lift inside, 55% while the boost tail survives.
	if inUpdraft then
		return balance.FLIGHT.UPDRAFT_LIFT_PER_SEC
	end
	if finite(boostRemaining, 0) > 0 then
		return balance.FLIGHT.UPDRAFT_LIFT_PER_SEC * 0.55
	end
	return 0
end

--------------------------------------------------------------------------------
-- Row 284: Core bullseye icons — only 25..160 studs, never on the core itself
--------------------------------------------------------------------------------
function PickupJuice.coreBullseyeVisible(distance: number): boolean
	local d = finite(distance, 9999)
	return d > J.CORE_BULLSEYE_HIDE_DISTANCE and d <= J.CORE_BULLSEYE_SHOW_DISTANCE
end

--------------------------------------------------------------------------------
-- Rows 285-287: comic starbursts, crack styles, merged popups
--------------------------------------------------------------------------------
PickupJuice.STARBURST_SECONDS = J.STARBURST_SECONDS
PickupJuice.STARBURST_MAX_ACTIVE = J.STARBURST_MAX_ACTIVE
PickupJuice.STARBURST_WORDS = { "BOOM!", "CRUNCH!", "KABOOM!", "SHATTER!" }

function PickupJuice.starburstWord(kind: string): string
	if kind == "core" then
		return "KABOOM!"
	elseif kind == "explosive" then
		return "BOOM!"
	elseif kind == "ricochet" then
		return "CRUNCH!"
	end
	return "SHATTER!"
end

function PickupJuice.crackStyle(materialId: string, crackState: number): string
	if materialId == "glass" then
		return "spiderweb"
	elseif materialId == "wood" then
		return "splinter"
	end
	if crackState >= 2 then
		return "deep_fissure"
	end
	return "fissure"
end

function PickupJuice.crackSegmentCount(materialId: string, crackState: number): number
	local heavy = crackState >= 2
	if materialId == "glass" then
		return if heavy then 8 else 5
	elseif materialId == "wood" then
		return if heavy then 5 else 3
	end
	return if heavy then 7 else 4
end

-- Row 287: rapid simultaneous hits merge into ONE cumulative popup.
function PickupJuice.mergedPopupText(rubbleSum: number, chainMult: number): string
	local base = CurrencyFormat.formatRubbleDelta(rubbleSum)
	if math.floor(finite(chainMult, 1)) > 1 then
		return string.format("%s (%dx)", base, math.floor(chainMult))
	end
	return base
end

PickupJuice.POPUP_MERGE_WINDOW_SECONDS = J.POPUP_MERGE_WINDOW_SECONDS

--------------------------------------------------------------------------------
-- Rows 289-290: per-material shatter VFX + detonation rings
--------------------------------------------------------------------------------
export type MaterialVfx = {
	name: string,
	colorRgb: { number },
	speedMin: number,
	speedMax: number,
	sizeStart: number,
	sizeEnd: number,
	lifetimeMin: number,
	lifetimeMax: number,
	count: number,
}

PickupJuice.MATERIAL_VFX = {
	glass = {
		name = "glass_shards",
		colorRgb = { 165, 243, 252 },
		speedMin = 18,
		speedMax = 38,
		sizeStart = 0.9,
		sizeEnd = 0.2,
		lifetimeMin = 0.35,
		lifetimeMax = 0.7,
		count = 26,
	},
	wood = {
		name = "wood_splinters",
		colorRgb = { 196, 134, 72 },
		speedMin = 16,
		speedMax = 34,
		sizeStart = 1.1,
		sizeEnd = 0.3,
		lifetimeMin = 0.4,
		lifetimeMax = 0.75,
		count = 22,
	},
	stone = {
		name = "stone_rubble_dust",
		colorRgb = { 150, 154, 162 },
		speedMin = 10,
		speedMax = 24,
		sizeStart = 1.6,
		sizeEnd = 3.6,
		lifetimeMin = 0.45,
		lifetimeMax = 0.85,
		count = 24,
	},
	steel = {
		name = "steel_sparks",
		colorRgb = { 255, 170, 60 },
		speedMin = 30,
		speedMax = 55,
		sizeStart = 0.5,
		sizeEnd = 0.15,
		lifetimeMin = 0.25,
		lifetimeMax = 0.5,
		count = 28,
	},
} :: { [string]: MaterialVfx }

function PickupJuice.materialVfx(materialId: string): MaterialVfx
	local vfx = PickupJuice.MATERIAL_VFX[materialId]
	if vfx ~= nil then
		return vfx
	end
	local wood = PickupJuice.MATERIAL_VFX.wood
	assert(wood ~= nil, "PickupJuice entry missing")
	return wood
end

PickupJuice.DETONATION_RING_SECONDS = 0.38
PickupJuice.DETONATION_RING_MAX_SIZE = 30

--------------------------------------------------------------------------------
-- Rows 291-292: micro-hitstop + directional impulse-scaled shake
--------------------------------------------------------------------------------
function PickupJuice.hitstopSeconds(
	materialId: string,
	isCore: boolean,
	isExplosive: boolean
): number
	if isCore or isExplosive then
		return J.HITSTOP_CORE_SECONDS
	end
	if materialId == "stone" or materialId == "steel" then
		return J.HITSTOP_STONE_SECONDS
	end
	return 0
end

function PickupJuice.shakeMagnitude(
	materialId: string,
	isCore: boolean,
	isExplosive: boolean
): number
	if isCore or isExplosive then
		return 2.2
	elseif materialId == "stone" or materialId == "steel" then
		return 1.25
	elseif materialId == "wood" then
		return 0.55
	end
	return 0.22
end

--------------------------------------------------------------------------------
-- Rows 293-294: magnet pull curve + pickup screen-edge flash
--------------------------------------------------------------------------------
PickupJuice.MAGNET_PULL_SECONDS = J.MAGNET_PULL_SECONDS

export type Vec3Like = { x: number, y: number, z: number }

-- Curved pull: straight lerp plus a sine arc lift, 0 at both ends, peak mid-pull.
function PickupJuice.magnetPullPosition(from: Vec3Like, to: Vec3Like, t01: number): Vec3Like
	local t = clamp01(t01)
	return {
		x = from.x + (to.x - from.x) * t,
		y = from.y + (to.y - from.y) * t + math.sin(t * math.pi) * 3,
		z = from.z + (to.z - from.z) * t,
	}
end

PickupJuice.PICKUP_FLASH_SECONDS = J.PICKUP_FLASH_SECONDS

export type FlashVisual = { colorRgb: { number }, seconds: number }

PickupJuice.PICKUP_FLASH = {
	fuel = { colorRgb = { 74, 222, 128 }, seconds = J.PICKUP_FLASH_SECONDS },
	shield = { colorRgb = { 56, 189, 248 }, seconds = J.PICKUP_FLASH_SECONDS },
	score = { colorRgb = { 250, 204, 21 }, seconds = J.PICKUP_FLASH_SECONDS },
} :: { [string]: FlashVisual }

function PickupJuice.pickupFlash(kind: string): FlashVisual
	local flash = PickupJuice.PICKUP_FLASH[kind]
	if flash ~= nil then
		return flash
	end
	local score = PickupJuice.PICKUP_FLASH.score
	assert(score ~= nil, "PickupJuice entry missing")
	return score
end

--------------------------------------------------------------------------------
-- Row 304: forgiving pickup hitbox (+20% over the magnet radius)
--------------------------------------------------------------------------------
PickupJuice.PICKUP_HITBOX_MARGIN = J.PICKUP_HITBOX_MARGIN

function PickupJuice.pickupCatchRadius(magnetRadius: number): number
	return math.max(0, finite(magnetRadius, 0)) * J.PICKUP_HITBOX_MARGIN
end

--------------------------------------------------------------------------------
-- Rows 295-299: pickup chimes, chain pitch, material audio, loops, sputter
--------------------------------------------------------------------------------
-- Pentatonic steps (semitones 0/2/4/9) keyed by the chain multiplier tier.
local CHAIN_PITCH_BY_MULT: { [number]: number } = {
	[1] = 1.0,
	[2] = 1.122,
	[3] = 1.26,
	[5] = 1.682,
}

function PickupJuice.chainPitch(chainMult: number): number
	local m = math.floor(finite(chainMult, 1))
	if m >= 5 then
		return CHAIN_PITCH_BY_MULT[5] :: number
	elseif m >= 3 then
		return CHAIN_PITCH_BY_MULT[3] :: number
	elseif m >= 2 then
		return CHAIN_PITCH_BY_MULT[2] :: number
	end
	return 1.0
end

export type MaterialAudio = { soundKey: string, basePitch: number, volume: number }

PickupJuice.MATERIAL_AUDIO = {
	glass = { soundKey = "glassImpact", basePitch = 1.35, volume = 0.45 },
	wood = { soundKey = "woodImpact", basePitch = 1.05, volume = 0.55 },
	stone = { soundKey = "stoneImpact", basePitch = 0.75, volume = 0.65 },
	steel = { soundKey = "steelImpact", basePitch = 0.95, volume = 0.62 },
} :: { [string]: MaterialAudio }

function PickupJuice.materialAudio(materialId: string): MaterialAudio
	local audio = PickupJuice.MATERIAL_AUDIO[materialId]
	if audio ~= nil then
		return audio
	end
	local wood = PickupJuice.MATERIAL_AUDIO.wood
	assert(wood ~= nil, "PickupJuice entry missing")
	return wood
end

export type PickupChime = {
	soundKey: string,
	pitch: number,
	volume: number,
	delaySeconds: number,
}

-- Distinct two-note patterns per pickup kind (row 295): fuel glugs low,
-- shield hums crystalline-high, score rings bright on top.
PickupJuice.PICKUP_CHIMES = {
	fuel = {
		{ soundKey = "pickupLow", pitch = 0.8, volume = 0.5, delaySeconds = 0 },
		{ soundKey = "pickupLow", pitch = 1.05, volume = 0.45, delaySeconds = 0.07 },
	},
	shield = {
		{ soundKey = "pickupHigh", pitch = 1.5, volume = 0.42, delaySeconds = 0 },
		{ soundKey = "pickupHigh", pitch = 1.9, volume = 0.36, delaySeconds = 0.06 },
	},
	score = {
		{ soundKey = "gateChime", pitch = 1.45, volume = 0.5, delaySeconds = 0 },
		{ soundKey = "pickupHigh", pitch = 1.7, volume = 0.4, delaySeconds = 0.05 },
	},
} :: { [string]: { PickupChime } }

function PickupJuice.pickupChimePattern(kind: string): { PickupChime }
	local pattern = PickupJuice.PICKUP_CHIMES[kind]
	if pattern ~= nil then
		return pattern
	end
	local score = PickupJuice.PICKUP_CHIMES.score
	assert(score ~= nil, "PickupJuice entry missing")
	return score
end

-- Row 298: loop pitches track speed; air-brake drops both sharply.
function PickupJuice.thrusterPitch(speedNorm: number, airBrake: boolean): number
	if airBrake then
		return 0.55
	end
	return 0.85 + clamp01(speedNorm) * 0.65
end

function PickupJuice.windPitch(speedNorm: number, airBrake: boolean): number
	if airBrake then
		return 0.5
	end
	return 0.75 + clamp01(speedNorm) * 0.6
end

-- Row 299: the cough toggles at 9 Hz while sputtering (<=15% fuel).
PickupJuice.SPUTTER_FUEL_RATIO = balance.FLIGHT.SPUTTER_FUEL_RATIO

function PickupJuice.sputterCoughOn(t: number): boolean
	return (math.floor(finite(t, 0) * 9) % 2) == 0
end

function PickupJuice.sputterActiveAt(fuel: number, maxFuel: number): boolean
	local ratio = math.max(1, finite(maxFuel, 1))
	return finite(fuel, ratio) / ratio <= PickupJuice.SPUTTER_FUEL_RATIO
end

--------------------------------------------------------------------------------
-- Row 300: mobile haptics — per-material ticks + sputter double pulse
--------------------------------------------------------------------------------
export type HapticPulse = { strength: number, durationSeconds: number }

local HAPTIC_BY_MATERIAL: { [string]: HapticPulse } = {
	glass = { strength = 0.25, durationSeconds = 0.05 },
	wood = { strength = 0.45, durationSeconds = 0.08 },
	stone = { strength = 0.7, durationSeconds = 0.12 },
	steel = { strength = 0.7, durationSeconds = 0.12 },
}

function PickupJuice.hapticFor(
	materialId: string,
	isCore: boolean,
	isExplosive: boolean
): HapticPulse
	if isCore or isExplosive then
		return { strength = 0.85, durationSeconds = 0.14 }
	end
	local pulse = HAPTIC_BY_MATERIAL[materialId]
	if pulse ~= nil then
		return pulse
	end
	return { strength = 0.25, durationSeconds = 0.05 }
end

PickupJuice.SPUTTER_HAPTIC_PULSES = 2
PickupJuice.SPUTTER_HAPTIC_GAP_SECONDS = J.SPUTTER_HAPTIC_GAP_SECONDS

function PickupJuice.sputterHapticPulse(_index: number): HapticPulse
	-- Rhythmic DOUBLE pulse: both strikes identical, gap apart.
	return { strength = 0.35, durationSeconds = 0.06 }
end

--------------------------------------------------------------------------------
-- Rows 301/305: debris shrink-out + LOW DEBRIS (GRAPHICS LOW)
--------------------------------------------------------------------------------
PickupJuice.DEBRIS_SHRINK_SECONDS = J.DEBRIS_SHRINK_SECONDS
PickupJuice.LOW_DEBRIS_AWAKE_CAP = J.LOW_DEBRIS_AWAKE_CAP

function PickupJuice.debrisScale(ageSeconds: number, lifetimeSeconds: number?): number
	local life =
		math.max(0.01, finite(lifetimeSeconds or balance.PHYSICS.DEBRIS_LIFETIME_SECONDS, 2))
	local age = math.max(0, finite(ageSeconds, 0))
	local shrinkStart = life - J.DEBRIS_SHRINK_SECONDS
	if age < shrinkStart then
		return 1
	end
	return clamp01((life - age) / J.DEBRIS_SHRINK_SECONDS)
end

function PickupJuice.awakeDebrisCap(lowDebrisMode: boolean): number
	if lowDebrisMode then
		return J.LOW_DEBRIS_AWAKE_CAP
	end
	return balance.PHYSICS.AWAKE_PART_BUDGET
end

function PickupJuice.particleCount(baseCount: number, lowDebrisMode: boolean): number
	local base = math.max(0, math.floor(finite(baseCount, 0)))
	if not lowDebrisMode then
		return base
	end
	return math.max(1, math.ceil(base * J.LOW_DEBRIS_PARTICLE_SCALE))
end

--------------------------------------------------------------------------------
-- Row 302: Sky Bonus Rings above tall towers (reward updraft riders)
--------------------------------------------------------------------------------
export type SkyRingSpec = {
	position: { number },
	radius: number,
	rubble: number,
}

function PickupJuice.skyRingForSegment(segmentIndex: number, distanceStart: number): SkyRingSpec?
	local idx = math.max(1, math.floor(finite(segmentIndex, 1)))
	if (idx % balance.PICKUPS.SKY_RING_EVERY_N_SEGMENTS) ~= 0 then
		return nil
	end
	return {
		position = {
			0,
			balance.PICKUPS.SKY_RING_Y,
			-(finite(distanceStart, 0) + balance.SEGMENT_LENGTH_STUDS * 0.5),
		},
		radius = balance.PICKUPS.SKY_RING_RADIUS,
		rubble = balance.PICKUPS.SKY_BONUS_RUBBLE,
	}
end

--------------------------------------------------------------------------------
-- Row 303: ablative nose shimmer while charged
--------------------------------------------------------------------------------
function PickupJuice.ablativeShimmerTransparency(t: number): number
	return math.clamp(0.62 + math.sin(finite(t, 0) * 6) * 0.12, 0.5, 0.74)
end

return PickupJuice
