--!strict
--[[
	AudioDesign — FP5 Section 12 (items 276-300): pure rules for adaptive
	music stems, explosion ducking, Doppler whoosh-bys, two-layer impacts,
	pitch jitter, pentatonic chain chimes, air-brake/capacitor cues, gate
	stingers, UI micro-sounds, the low-hull alarm, the rhythmic fuel
	sputter, SoundGroup/compressor config, spatial rolloff, frenzy fanfare,
	the Haptic Language, magnet zips, updraft chimes, ricochet clangs,
	the crash-boom beat and the SoundId licence audit.
	Zero Roblox services so Lune specs and the in-engine SelfTest assert the
	exact numbers AudioController, FlightController haptics, HudController
	settings and the RunCore doppler scan consume. Tunables live in
	balance.AUDIO; stem volumes reuse HubLayout.HUB_MUSIC_MIX.
]]

local balance = require("./balance")
local HubLayout = require("./HubLayout")

local AudioDesign = {}
local A = balance.AUDIO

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
-- Item 276: 3-layer adaptive music stems.
-- L1 Groove/Bass: hub + early flight. L2 Drums/Lead: 3x+ Chain or Band 2+.
-- L3 High-Energy Synth: 5x Chain or the final 15s of a Race.
--------------------------------------------------------------------------------
export type StemInput = {
	inFlight: boolean,
	chainMult: number?,
	distance: number?,
	raceSecondsLeft: number?,
}

export type StemVolumes = { layer1: number, layer2: number, layer3: number }

AudioDesign.STEM_LAYER2_VOLUME = A.STEM_LAYER2_VOLUME
AudioDesign.STEM_LAYER3_VOLUME = A.STEM_LAYER3_VOLUME
AudioDesign.RACE_FINAL_STRETCH_SECONDS = A.RACE_FINAL_STRETCH_SECONDS

function AudioDesign.musicStemVolumes(input: StemInput): StemVolumes
	local mix = HubLayout.HUB_MUSIC_MIX
	if not input.inFlight then
		return { layer1 = mix.hubVolume, layer2 = 0, layer3 = 0 }
	end
	local chain = math.floor(finite(input.chainMult or 1, 1))
	local distance = math.max(0, finite(input.distance or 0, 0))
	local band2Min = balance.DISTANCE_BANDS[2].minDistance
	local layer2 = if chain >= 3 or distance >= band2Min then A.STEM_LAYER2_VOLUME else 0
	local raceLeft = input.raceSecondsLeft
	local raceFinal = raceLeft ~= nil
		and raceLeft == raceLeft
		and raceLeft > 0
		and A.RACE_FINAL_STRETCH_SECONDS >= raceLeft
	local layer3 = if chain >= 5 or raceFinal then A.STEM_LAYER3_VOLUME else 0
	return { layer1 = mix.flightVolume, layer2 = layer2, layer3 = layer3 }
end

-- Item 277: -4 dB music duck for 0.3s under massive blasts.
AudioDesign.MUSIC_DUCK_DB = A.MUSIC_DUCK_DB
AudioDesign.MUSIC_DUCK_SECONDS = A.MUSIC_DUCK_SECONDS

function AudioDesign.duckFactor(duckUntil: number, now: number): number
	local untilT = finite(duckUntil, 0)
	local t = finite(now, 0)
	if untilT > t and untilT > 0 then
		return 10 ^ (A.MUSIC_DUCK_DB / 20)
	end
	return 1
end

function AudioDesign.duckUntilFor(now: number, massive: boolean): number
	if not massive then
		return 0
	end
	return finite(now, 0) + A.MUSIC_DUCK_SECONDS
end

-- Item 278: Doppler whoosh-by eligibility + pitch sweep ends.
AudioDesign.DOPPLER_MIN_SPEED = A.DOPPLER_MIN_SPEED

function AudioDesign.dopplerEligible(
	speed: number,
	gapStuds: number,
	isDowntownTower: boolean,
	isOverheadBridge: boolean
): boolean
	local sp = finite(speed, 0)
	local gap = finite(gapStuds, 9999)
	return sp >= A.DOPPLER_MIN_SPEED
		and gap >= 0
		and A.DOPPLER_MAX_GAP_STUDS >= gap
		and (isDowntownTower or isOverheadBridge)
end

function AudioDesign.dopplerPitchSweep(speed: number): { startsAt: number, endsAt: number }
	local boost = clamp01((finite(speed, 0) - A.DOPPLER_MIN_SPEED) / 80)
	return { startsAt = 1.3 + boost * 0.35, endsAt = 0.62 }
end

-- Item 279: two-layer impacts. Sub-bass thump volume scales with impulse.
local SUB_SCALE: { [string]: number } = { glass = 0.45, wood = 0.75, stone = 1, steel = 1 }

function AudioDesign.subThumpVolume(materialId: string, impulse: number): number
	local scale = SUB_SCALE[materialId] or 0.75
	local norm = clamp01(finite(impulse, 0) / 300)
	return (0.12 + 0.55 * norm) * scale
end

-- Item 280: pitch jitter 0.92..1.08 from a unit roll.
function AudioDesign.pitchJitter(unit: number): number
	local u = clamp01(unit)
	return A.PITCH_JITTER_MIN + u * (A.PITCH_JITTER_MAX - A.PITCH_JITTER_MIN)
end

-- Item 281: pentatonic chain chime scale (semitones 0/2/4/7/9), chord at 5X.
export type AudioNote = { soundKey: string, pitch: number, volume: number, delaySeconds: number }

local PENTA: { [number]: number } = { 1, 1.122, 1.26, 1.498, 1.682 }

function AudioDesign.chainChimePattern(chainMult: number): { AudioNote }
	local m = math.floor(finite(chainMult, 1))
	if m >= 5 then
		return {
			{ soundKey = "gateChime", pitch = 1.682, volume = 0.5, delaySeconds = 0 },
			{ soundKey = "pickupHigh", pitch = 2.122, volume = 0.42, delaySeconds = 0 },
			{ soundKey = "gateChime", pitch = 2.522, volume = 0.4, delaySeconds = 0 },
		}
	end
	if 1 >= m then
		m = 1
	end
	local pitch = PENTA[m] or 1
	return { { soundKey = "pickupHigh", pitch = pitch, volume = 0.42, delaySeconds = 0 } }
end

-- Item 282: downward power-down tone when the chain drops.
function AudioDesign.chainDropPattern(): { AudioNote }
	return {
		{ soundKey = "pickupLow", pitch = 1.2, volume = 0.4, delaySeconds = 0 },
		{ soundKey = "pickupLow", pitch = 0.82, volume = 0.38, delaySeconds = 0.12 },
		{ soundKey = "pickupLow", pitch = 0.55, volume = 0.34, delaySeconds = 0.24 },
	}
end

-- Item 283: air-brake hydraulic hiss + turbine wind-down; steam-vent beep.
function AudioDesign.airBrakeHissPattern(): { AudioNote }
	return {
		{ soundKey = "windLoop", pitch = 0.8, volume = 0.45, delaySeconds = 0 },
		{ soundKey = "thrusterLoop", pitch = 0.55, volume = 0.3, delaySeconds = 0.05 },
	}
end

function AudioDesign.steamVentPattern(): { AudioNote }
	return {
		{ soundKey = "pickupHigh", pitch = 2.1, volume = 0.5, delaySeconds = 0 },
		{ soundKey = "pickupHigh", pitch = 2.1, volume = 0.42, delaySeconds = 0.14 },
	}
end

-- Item 284: click-chime when the air-brake capacitor returns to 100%.
function AudioDesign.capacitorReadyCrossed(prevRatio: number, nowRatio: number): boolean
	local prev = clamp01(prevRatio)
	local now = clamp01(nowRatio)
	return 1 > prev and now >= 1
end

-- Item 285: brass/synth gate-burst stinger (PB and friend gates ring louder).
function AudioDesign.gateStingerPattern(isRecordGate: boolean): { AudioNote }
	local vol = if isRecordGate then 0.62 else 0.5
	return {
		{ soundKey = "gateChime", pitch = 1.1, volume = vol, delaySeconds = 0 },
		{ soundKey = "pickup", pitch = 1.35, volume = vol * 0.85, delaySeconds = 0.07 },
		{ soundKey = "gateChime", pitch = 1.65, volume = vol, delaySeconds = 0.14 },
	}
end

-- Item 286: Ignition Roar + Clamps Releasing over the 1s pad takeoff.
function AudioDesign.launchIgnitionPattern(): { AudioNote }
	return {
		{ soundKey = "thrusterLoop", pitch = 0.5, volume = 0.8, delaySeconds = 0 },
		{ soundKey = "explosion", pitch = 0.7, volume = 0.35, delaySeconds = 0.05 },
		{ soundKey = "steelImpact", pitch = 1.2, volume = 0.45, delaySeconds = 0.38 },
		{ soundKey = "steelImpact", pitch = 0.9, volume = 0.4, delaySeconds = 0.58 },
		{ soundKey = "pickupHigh", pitch = 1.6, volume = 0.4, delaySeconds = 0.82 },
	}
end

-- Item 287: tactile UI micro-sounds.
function AudioDesign.tabClickPattern(): { AudioNote }
	return { { soundKey = "odometerTick", pitch = 1.6, volume = 0.28, delaySeconds = 0 } }
end

function AudioDesign.boltOnPattern(): { AudioNote }
	return {
		{ soundKey = "woodImpact", pitch = 0.5, volume = 0.5, delaySeconds = 0 },
		{ soundKey = "odometerTick", pitch = 0.85, volume = 0.45, delaySeconds = 0.06 },
		{ soundKey = "pickup", pitch = 1.4, volume = 0.4, delaySeconds = 0.13 },
	}
end

function AudioDesign.cascadePitch(tickIndex: number): number
	local n = math.max(0, math.floor(finite(tickIndex, 0)))
	return 1.2 + math.min(n, 20) * 0.04
end

function AudioDesign.tierUnlockChordPattern(): { AudioNote }
	return {
		{ soundKey = "gateChime", pitch = 1.26, volume = 0.5, delaySeconds = 0 },
		{ soundKey = "pickupHigh", pitch = 1.5, volume = 0.46, delaySeconds = 0 },
		{ soundKey = "gateChime", pitch = 1.89, volume = 0.44, delaySeconds = 0 },
		{ soundKey = "pickup", pitch = 2.1, volume = 0.36, delaySeconds = 0.12 },
	}
end

-- Item 288: Low Hull double-chirp, fired once on the 25% crossing.
AudioDesign.LOW_HULL_RATIO = A.LOW_HULL_RATIO

function AudioDesign.lowHullCrossed(prevRatio: number, nowRatio: number): boolean
	local prev = clamp01(prevRatio)
	local now = clamp01(nowRatio)
	return prev >= A.LOW_HULL_RATIO and A.LOW_HULL_RATIO > now
end

function AudioDesign.lowHullAlarmPattern(): { AudioNote }
	return {
		{ soundKey = "odometerTick", pitch = 1.8, volume = 0.5, delaySeconds = 0 },
		{ soundKey = "odometerTick", pitch = 1.8, volume = 0.5, delaySeconds = 0.18 },
	}
end

-- Item 289: rhythmic sputter — cough, cough, sputter — over a 0.9s cycle.
export type SputterPhase = { volume: number, pitch: number, label: string }

function AudioDesign.sputterPatternAt(t: number): SputterPhase
	local phase = finite(t, 0) % 0.9
	if phase >= 0.6 then
		return { volume = 0.16, pitch = 0.42, label = "sputter" }
	end
	if phase >= 0.45 then
		return { volume = 0.04, pitch = 0.6, label = "gap" }
	end
	if phase >= 0.3 then
		return { volume = 0.38, pitch = 0.6, label = "cough" }
	end
	if phase >= 0.18 then
		return { volume = 0.04, pitch = 0.65, label = "gap" }
	end
	return { volume = 0.4, pitch = 0.62, label = "cough" }
end

-- Item 290: SoundGroups + the master SFX compressor ceiling.
AudioDesign.SOUND_GROUPS = A.SOUND_GROUPS

function AudioDesign.compressorSettings(): {
	thresholdDb: number,
	ratio: number,
	attackSeconds: number,
	releaseSeconds: number,
}
	return {
		thresholdDb = A.COMPRESSOR_THRESHOLD_DB,
		ratio = A.COMPRESSOR_RATIO,
		attackSeconds = A.COMPRESSOR_ATTACK_SECONDS,
		releaseSeconds = A.COMPRESSOR_RELEASE_SECONDS,
	}
end

-- Item 291: spatial rolloff for hub pad launches and hub fireworks.
function AudioDesign.spatialRolloff(kind: string): { minDistance: number, maxDistance: number }
	if kind == "fireworks" then
		return { minDistance = A.FIREWORKS_ROLLOFF_MIN, maxDistance = A.FIREWORKS_ROLLOFF_MAX }
	end
	return { minDistance = A.PAD_LAUNCH_ROLLOFF_MIN, maxDistance = A.PAD_LAUNCH_ROLLOFF_MAX }
end

-- Item 292: crowd-cheer / horn fanfare for a Server-Wide 2x Frenzy.
function AudioDesign.frenzyFanfarePattern(): { AudioNote }
	return {
		{ soundKey = "hornAirhorn", pitch = 1.2, volume = 0.55, delaySeconds = 0 },
		{ soundKey = "gateChime", pitch = 1.35, volume = 0.5, delaySeconds = 0.1 },
		{ soundKey = "hornAirhorn", pitch = 1.5, volume = 0.5, delaySeconds = 0.24 },
		{ soundKey = "pickup", pitch = 1.8, volume = 0.45, delaySeconds = 0.38 },
	}
end

-- Item 293: the Haptic Language (exact motor intensities/durations).
export type HapticPulseSpec = { strength: number, durationSeconds: number }

function AudioDesign.hapticForImpact(
	materialId: string,
	isCore: boolean,
	isExplosive: boolean
): HapticPulseSpec
	if isCore or isExplosive then
		return { strength = A.HAPTIC_BLAST_STRENGTH, durationSeconds = A.HAPTIC_BLAST_SECONDS }
	end
	if materialId == "glass" then
		return { strength = A.HAPTIC_GLASS_STRENGTH, durationSeconds = A.HAPTIC_GLASS_SECONDS }
	end
	return { strength = A.HAPTIC_HEAVY_STRENGTH, durationSeconds = A.HAPTIC_HEAVY_SECONDS }
end

function AudioDesign.nearMissGrazePulses(): { HapticPulseSpec }
	return {
		{ strength = A.HAPTIC_GRAZE_STRENGTH, durationSeconds = A.HAPTIC_GRAZE_SECONDS },
		{ strength = A.HAPTIC_GRAZE_STRENGTH, durationSeconds = A.HAPTIC_GRAZE_SECONDS },
	}
end

AudioDesign.GRAZE_GAP_SECONDS = A.HAPTIC_GRAZE_GAP_SECONDS

function AudioDesign.sputterHapticPulse(): HapticPulseSpec
	return { strength = A.HAPTIC_SPUTTER_STRENGTH, durationSeconds = A.HAPTIC_SPUTTER_SECONDS }
end

-- Item 295: magnetic zip when a Fuel/Shield Cell snaps in.
function AudioDesign.magnetZipPattern(kind: string): { AudioNote }
	if kind ~= "fuel" and kind ~= "shield" then
		return {}
	end
	local base = if kind == "fuel" then 0.9 else 1.15
	return {
		{ soundKey = "pickupHigh", pitch = base, volume = 0.4, delaySeconds = 0 },
		{ soundKey = "pickupHigh", pitch = base * 1.45, volume = 0.44, delaySeconds = 0.07 },
		{ soundKey = "odometerTick", pitch = 1.7, volume = 0.3, delaySeconds = 0.14 },
	}
end

-- Item 296: wind-chime sparkle over the rising updraft whoosh.
function AudioDesign.updraftChimePattern(): { AudioNote }
	return {
		{ soundKey = "updraftWhoosh", pitch = 1.35, volume = 0.5, delaySeconds = 0 },
		{ soundKey = "pickupHigh", pitch = 1.9, volume = 0.3, delaySeconds = 0.1 },
		{ soundKey = "pickupHigh", pitch = 2.3, volume = 0.24, delaySeconds = 0.22 },
	}
end

-- Item 297: metallic clang + ricochet ping off stone/steel faces.
function AudioDesign.ricochetClangPattern(): { AudioNote }
	return {
		{ soundKey = "steelImpact", pitch = 1.05, volume = 0.55, delaySeconds = 0 },
		{ soundKey = "pickupHigh", pitch = 2.4, volume = 0.34, delaySeconds = 0.09 },
	}
end

-- Item 298: slow-down crash boom + settling rubble inside the 0.6s wreck beat.
function AudioDesign.crashBoomPattern(): { AudioNote }
	return {
		{ soundKey = "explosion", pitch = 0.5, volume = 0.9, delaySeconds = 0 },
		{ soundKey = "woodImpact", pitch = 0.42, volume = 0.5, delaySeconds = 0.22 },
		{ soundKey = "stoneImpact", pitch = 0.5, volume = 0.42, delaySeconds = 0.38 },
		{ soundKey = "woodImpact", pitch = 0.36, volume = 0.34, delaySeconds = 0.52 },
	}
end

-- Item 299: flight loops duck to silence while the Roblox menu is open.
function AudioDesign.menuDuckFactor(menuOpen: boolean): number
	return if menuOpen then 0 else 1
end

-- Item 300: licence audit. Every shipped SoundId must be a Roblox built-in
-- (rbxasset://sounds/...); user-uploaded asset ids need Creator Hub proof.
function AudioDesign.isBuiltInSoundId(soundId: string): boolean
	return string.sub(soundId, 1, 18) == "rbxasset://sounds/"
end

export type SoundAudit = { ok: boolean, checked: number, violations: { string } }

function AudioDesign.auditSoundIds(ids: { string }): SoundAudit
	local violations: { string } = {}
	for _, id in ids do
		if not AudioDesign.isBuiltInSoundId(id) then
			table.insert(violations, id)
		end
	end
	return { ok = #violations == 0, checked = #ids, violations = violations }
end

return AudioDesign
