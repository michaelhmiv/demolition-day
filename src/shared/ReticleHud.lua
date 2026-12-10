--!strict
--[[
	ReticleHud — pure shared rules for FP5 Section 1 (items 1-25):
	center-screen reticle arcs, hitmarkers, diegetic status feedback,
	ground ladder, magnet tether, CORE LOCK diamond, NEXT GATE counter
	and the strict Max-2 callout budget.

	Zero Roblox services (PickupJuice only) so Lune specs assert the
	exact thresholds the RunHudSurface widgets, RocketVisuals wingtip
	LEDs/updraft arrow and EffectsController magnet tether consume.
	Item 3/23 note: the Air-Brake Capacitor here is the HUD display
	state machine (3s drain, 2s overheat lockout, regen). Server-side
	enforcement of that lockout is item 326 (later slice); GameCore may
	later override charge/overheat via state fields
	airBrakeChargeRatio / airBrakeOverheatedRemaining, which the HUD
	already prefers when present.
]]

local PickupJuice = require("./PickupJuice")

local ReticleHud = {}

local function finite(v: number, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

local function clamp01(v: number): number
	return math.clamp(finite(v, 0), 0, 1)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * clamp01(t)
end

export type Rgb = { number }

local function lerpRgb(a: Rgb, b: Rgb, t: number): Rgb
	return {
		math.floor(lerp(a[1], b[1], t) + 0.5),
		math.floor(lerp(a[2], b[2], t) + 0.5),
		math.floor(lerp(a[3], b[3], t) + 0.5),
	}
end

--------------------------------------------------------------------------------
-- Item 1: left Fuel reticle arc — bright orange -> pulsing amber ->
-- flashing crimson. Color lerps smoothly across the 100%->0% sweep;
-- the pulse only starts in the amber/crimson bands.
--------------------------------------------------------------------------------
ReticleHud.FUEL_ARC_SEGMENTS = 9
ReticleHud.FUEL_BRIGHT_RGB = { 255, 138, 30 }
ReticleHud.FUEL_AMBER_RGB = { 255, 184, 36 }
ReticleHud.FUEL_CRIMSON_RGB = { 239, 36, 60 }

function ReticleHud.fuelArcBand(ratio: number): string
	local r = clamp01(ratio)
	if r >= 0.50 then
		return "bright"
	elseif r >= 0.25 then
		return "amber"
	end
	return "crimson"
end

function ReticleHud.fuelArcColorRgb(ratio: number): Rgb
	local r = clamp01(ratio)
	if r >= 0.50 then
		return ReticleHud.FUEL_BRIGHT_RGB
	elseif r >= 0.25 then
		return lerpRgb(ReticleHud.FUEL_BRIGHT_RGB, ReticleHud.FUEL_AMBER_RGB, (0.50 - r) / 0.25)
	end
	return lerpRgb(ReticleHud.FUEL_AMBER_RGB, ReticleHud.FUEL_CRIMSON_RGB, (0.25 - r) / 0.25)
end

function ReticleHud.fuelArcPulse(ratio: number, t: number): number
	local band = ReticleHud.fuelArcBand(ratio)
	local time = finite(t, 0)
	if band == "bright" then
		return 0
	elseif band == "amber" then
		return (math.sin(time * 5) + 1) * 0.5
	end
	return (math.sin(time * 14) + 1) * 0.5
end

function ReticleHud.arcLitCount(ratio: number, total: number): number
	local n = math.max(1, math.floor(finite(total, 9)))
	return math.clamp(math.floor(clamp01(ratio) * n + 0.000001), 0, n)
end

function ReticleHud.arcSegmentLit(ratio: number, index: number, total: number): boolean
	-- index is 0-based from the top of the arc sweeping downward.
	local lit = ReticleHud.arcLitCount(ratio, total)
	return lit > index
end

-- Item 2: right Hull arc, 3 notches at 66% / 33%.
ReticleHud.HULL_ARC_SEGMENTS = 9
ReticleHud.HULL_NOTCH_FRACTIONS = { 0.66, 0.33 }
ReticleHud.HULL_RGB = { 56, 224, 255 }
ReticleHud.HULL_LOW_RGB = { 239, 68, 68 }

function ReticleHud.hullNotchFractions(): { number }
	return { 0.66, 0.33 }
end

function ReticleHud.hullArcColorRgb(ratio: number): Rgb
	if 0.33 >= clamp01(ratio) then
		return ReticleHud.HULL_LOW_RGB
	end
	return ReticleHud.HULL_RGB
end

-- Item 3: Air-Brake Capacitor display machine (3s drain, 2s lockout).
ReticleHud.CAPACITOR_MAX_SECONDS = 3
ReticleHud.CAPACITOR_OVERHEAT_SECONDS = 2
ReticleHud.CAPACITOR_REGEN_PER_SEC = 1.5

export type CapacitorState = { charge: number, overheatedRemaining: number }

function ReticleHud.newCapacitorState(): CapacitorState
	return { charge = ReticleHud.CAPACITOR_MAX_SECONDS, overheatedRemaining = 0 }
end

function ReticleHud.stepCapacitor(
	state: CapacitorState,
	held: boolean,
	dt: number
): (CapacitorState, boolean)
	local step = math.clamp(finite(dt, 0), 0, 0.25)
	local charge = clamp01(state.charge / ReticleHud.CAPACITOR_MAX_SECONDS)
		* ReticleHud.CAPACITOR_MAX_SECONDS
	local over = math.max(0, finite(state.overheatedRemaining, 0))
	if over > 0 then
		over = math.max(0, over - step)
		return { charge = 0, overheatedRemaining = over }, false
	end
	if held then
		charge = charge - step
		if 0 >= charge then
			return { charge = 0, overheatedRemaining = ReticleHud.CAPACITOR_OVERHEAT_SECONDS }, true
		end
		return { charge = charge, overheatedRemaining = 0 }, false
	end
	charge = math.min(
		ReticleHud.CAPACITOR_MAX_SECONDS,
		charge + step * ReticleHud.CAPACITOR_REGEN_PER_SEC
	)
	return { charge = charge, overheatedRemaining = 0 }, false
end

function ReticleHud.capacitorVisible(held: boolean, overheatedRemaining: number): boolean
	return held == true or finite(overheatedRemaining, 0) > 0
end

function ReticleHud.capacitorFillFraction(charge: number): number
	return clamp01(finite(charge, 0) / ReticleHud.CAPACITOR_MAX_SECONDS)
end

-- Items 4/5: hitmarker inward tick + gold/cyan hit-kind colors.
ReticleHud.HITMARKER_SECONDS = 0.18
ReticleHud.HITMARKER_GOLD_SECONDS = 0.15
ReticleHud.HITMARKER_BASE_OFFSET_PX = 14
ReticleHud.HITMARKER_CORE_OFFSET_PX = 20
ReticleHud.HITMARKER_GOLD_RGB = { 255, 200, 40 }
ReticleHud.HITMARKER_CYAN_RGB = { 56, 224, 255 }
ReticleHud.HITMARKER_WHITE_RGB = { 255, 255, 255 }

function ReticleHud.hitmarkerKind(
	isCorePart: boolean,
	isWeakPoint: boolean,
	isRicochet: boolean,
	destroyedCore: boolean
): string
	if destroyedCore == true or isCorePart == true then
		return "core"
	end
	if isWeakPoint == true then
		return "gold"
	end
	if isRicochet == true then
		return "ricochet"
	end
	return "hit"
end

function ReticleHud.hitmarkerColorRgb(kind: string): Rgb
	if kind == "core" or kind == "gold" then
		return ReticleHud.HITMARKER_GOLD_RGB
	elseif kind == "ricochet" then
		return ReticleHud.HITMARKER_CYAN_RGB
	end
	return ReticleHud.HITMARKER_WHITE_RGB
end

function ReticleHud.hitmarkerDuration(kind: string): number
	if kind == "core" or kind == "gold" or kind == "ricochet" then
		return ReticleHud.HITMARKER_GOLD_SECONDS
	end
	return ReticleHud.HITMARKER_SECONDS
end

function ReticleHud.hitmarkerVisible(elapsed: number, kind: string): boolean
	local e = finite(elapsed, 999)
	return e >= 0 and ReticleHud.hitmarkerDuration(kind) > e
end

function ReticleHud.hitmarkerOffsetPx(elapsed: number, kind: string): number
	-- Ticks start wide and snap inward to the resting offset.
	local base = if kind == "core"
		then ReticleHud.HITMARKER_CORE_OFFSET_PX
		else ReticleHud.HITMARKER_BASE_OFFSET_PX
	local dur = ReticleHud.hitmarkerDuration(kind)
	local t = clamp01(finite(elapsed, 0) / dur)
	local eased = 1 - (1 - t) * (1 - t)
	return lerp(base * 1.45, base, eased)
end

-- Item 6: speed-chevron ring scale (expand on throttle, contract on brake).
function ReticleHud.chevronRingScale(throttle: number, airBrake: boolean): number
	if airBrake == true then
		return 0.78
	end
	local th = finite(throttle, 1)
	if th > 1.0 then
		return lerp(1.0, 1.45, clamp01((th - 1.0) / 0.65))
	end
	return math.max(0.85, th)
end

-- Item 7: floating fuel percent pop beside the left Fuel arc.
function ReticleHud.fuelPopPercent(applied: number, maxFuel: number?): number
	local amt = math.max(0, finite(applied, 0))
	if type(maxFuel) == "number" and maxFuel > 0 then
		return math.floor((amt / maxFuel) * 100 + 0.5)
	end
	return math.floor(amt + 0.5)
end

function ReticleHud.fuelPopText(applied: number, maxFuel: number?): string
	return "+" .. tostring(ReticleHud.fuelPopPercent(applied, maxFuel)) .. "%"
end

-- Item 8: shield-plus pop beside the right Hull arc.
ReticleHud.SHIELD_POP_TEXT = "+SHIELD"

-- Item 9: heat-shimmer vignette at 140+ studs/sec.
ReticleHud.HEAT_SHIMMER_MIN_SPEED = 140

function ReticleHud.heatShimmerVisible(speed: number): boolean
	return finite(speed, 0) >= ReticleHud.HEAT_SHIMMER_MIN_SPEED
end

function ReticleHud.heatShimmerIntensity(speed: number): number
	local s = finite(speed, 0)
	if ReticleHud.HEAT_SHIMMER_MIN_SPEED > s then
		return 0
	end
	return clamp01((s - ReticleHud.HEAT_SHIMMER_MIN_SPEED) / 60)
end

-- Item 10: directional impact wedge side from the hit normal.
-- The normal points from the struck surface toward the rocket, so the
-- obstacle sits on the opposite side: normal (-1,0) means clipped on right.
function ReticleHud.directionalImpactSide(normalX: number, normalY: number): string
	local nx = finite(normalX, 0)
	local ny = finite(normalY, 0)
	if 0.000001 >= math.abs(nx) and 0.000001 >= math.abs(ny) then
		return ""
	end
	if math.abs(nx) >= math.abs(ny) then
		return if nx > 0 then "left" else "right"
	end
	return if ny > 0 then "bottom" else "top"
end

function ReticleHud.directionalWedgeRotation(side: string): number
	if side == "right" then
		return 90
	elseif side == "bottom" then
		return 180
	elseif side == "left" then
		return 270
	end
	return 0
end

ReticleHud.DIRECTIONAL_WEDGE_SECONDS = 0.35

-- Item 11: wingtip LED diegetic status (healthy / amber hull / red fuel).
ReticleHud.WINGTIP_HEALTHY_RGB = { 74, 222, 128 }
ReticleHud.WINGTIP_AMBER_RGB = { 255, 176, 32 }
ReticleHud.WINGTIP_CRIMSON_RGB = { 239, 36, 60 }

export type WingtipLedState = { mode: string, rgb: Rgb, on: boolean }

function ReticleHud.wingtipLedState(
	hullRatio: number,
	fuelRatio: number,
	t: number
): WingtipLedState
	local hull = clamp01(hullRatio)
	local fuel = clamp01(fuelRatio)
	local time = finite(t, 0)
	if 0.15 > fuel then
		return {
			mode = "redStrobe",
			rgb = ReticleHud.WINGTIP_CRIMSON_RGB,
			on = (math.floor(time * 8) % 2) == 0,
		}
	end
	if 0.33 > hull then
		return {
			mode = "amberBlink",
			rgb = ReticleHud.WINGTIP_AMBER_RGB,
			on = (math.floor(time * 2) % 2) == 0,
		}
	end
	return { mode = "healthy", rgb = ReticleHud.WINGTIP_HEALTHY_RGB, on = true }
end

-- Item 12: non-essential HUD dims to 45% in flight, restores on pause/end.
ReticleHud.NONESSENTIAL_DIM_OPACITY = 0.45

function ReticleHud.shouldDimNonEssential(
	inFlight: boolean,
	paused: boolean,
	runEnded: boolean
): boolean
	return inFlight == true and paused ~= true and runEnded ~= true
end

function ReticleHud.nonEssentialOpacity(dimmed: boolean): number
	return if dimmed == true then ReticleHud.NONESSENTIAL_DIM_OPACITY else 1.0
end

-- Item 13: heartbeat pulse on the Fuel arc, synced to the sputter cough
-- (same PickupJuice 9Hz toggle the engine audio uses, below 15% fuel).
function ReticleHud.heartbeatActive(fuelRatio: number): boolean
	return PickupJuice.sputterActiveAt(clamp01(fuelRatio) * 100, 100)
end

function ReticleHud.heartbeatScale(fuelRatio: number, t: number): number
	if ReticleHud.heartbeatActive(fuelRatio) == false then
		return 1.0
	end
	return if PickupJuice.sputterCoughOn(finite(t, 0)) then 1.14 else 1.0
end

-- Item 14: one-word status stamps under the reticle (0.6s, allowlist only).
ReticleHud.STATUS_STAMP_SECONDS = 0.6
ReticleHud.STATUS_STAMPS = {
	"GRAZE!",
	"RICOCHET!",
	"CORE BREAK!",
	"DOMINO!",
	-- FP5 Section 2 flight-mechanics stamps (items 28/31/34/36/39/42/49).
	"CLOSE SHAVE!",
	"DOUBLE BANK!",
	"TRIPLE BANK!",
	"ROOF-SKIP!",
	"SLINGSHOT!",
	"LAUNCH BOOST!",
	"CORE PIERCE!",
	"CLUTCH SAVE!",
}

function ReticleHud.isStatusStamp(text: string): boolean
	for _, stamp in ReticleHud.STATUS_STAMPS do
		if text == stamp then
			return true
		end
	end
	return false
end

function ReticleHud.statusStampForEvent(kind: string): string
	if kind == "graze" then
		return "GRAZE!"
	elseif kind == "ricochet" then
		return "RICOCHET!"
	elseif kind == "core" or kind == "core_break" then
		return "CORE BREAK!"
	elseif kind == "domino" then
		return "DOMINO!"
	elseif kind == "near_miss" then
		return "CLOSE SHAVE!"
	elseif kind == "double_bank" then
		return "DOUBLE BANK!"
	elseif kind == "triple_bank" then
		return "TRIPLE BANK!"
	elseif kind == "roof_skip" then
		return "ROOF-SKIP!"
	elseif kind == "slingshot" then
		return "SLINGSHOT!"
	elseif kind == "launch_boost" then
		return "LAUNCH BOOST!"
	elseif kind == "core_pierce" then
		return "CORE PIERCE!"
	elseif kind == "clutch_save" then
		return "CLUTCH SAVE!"
	end
	return ""
end

-- Item 15: ground-proximity ladder (visible under 15 studs, red under 6).
ReticleHud.GROUND_LADDER_SHOW_ALTITUDE = 15
ReticleHud.GROUND_LADDER_RED_ALTITUDE = 6
ReticleHud.GROUND_LADDER_TICKS = 3

export type GroundLadderState = { visible: boolean, isRed: boolean, litTicks: number }

function ReticleHud.groundLadderState(altitude: number): GroundLadderState
	local alt = math.max(0, finite(altitude, 999))
	if alt >= ReticleHud.GROUND_LADDER_SHOW_ALTITUDE then
		return { visible = false, isRed = false, litTicks = 0 }
	end
	local lit = if alt >= 10 then 1 elseif alt >= ReticleHud.GROUND_LADDER_RED_ALTITUDE then 2 else 3
	return {
		visible = true,
		isRed = ReticleHud.GROUND_LADDER_RED_ALTITUDE > alt,
		litTicks = lit,
	}
end

-- Item 16: magnet-pull tether (shown while a pickup is being pulled).
ReticleHud.MAGNET_TETHER_SECONDS = 0.15

function ReticleHud.magnetTetherVisible(distance: number, magnetRadius: number): boolean
	local d = finite(distance, 9999)
	local r = math.max(0, finite(magnetRadius, 0))
	return d > 0 and r * 1.35 >= d
end

-- Item 17: Score pill gold glow the moment live score passes the PB.
function ReticleHud.surpassesPersonalBest(liveScore: number, personalBestScore: number): boolean
	local pb = finite(personalBestScore, 0)
	if 0 >= pb then
		return false
	end
	return finite(liveScore, 0) > pb
end

function ReticleHud.liveRunScore(damageDealt: number, distance: number): number
	return math.floor(finite(damageDealt, 0) + finite(distance, 0) * 2 + 0.5)
end

-- Item 18: CHAIN heat gradient (1X white to 5X gold-magenta).
ReticleHud.CHAIN_HEAT_RGB = {
	{ 255, 255, 255 },
	{ 255, 235, 120 },
	{ 255, 140, 40 },
	{ 255, 84, 48 },
	{ 255, 64, 170 },
}

function ReticleHud.chainHeatColor(chainMult: number): Rgb
	local m = math.floor(finite(chainMult, 1))
	if 1 >= m then
		return ReticleHud.CHAIN_HEAT_RGB[1] :: Rgb
	elseif m == 2 then
		return ReticleHud.CHAIN_HEAT_RGB[2] :: Rgb
	elseif m == 3 then
		return ReticleHud.CHAIN_HEAT_RGB[3] :: Rgb
	elseif m == 4 then
		return ReticleHud.CHAIN_HEAT_RGB[4] :: Rgb
	end
	-- 5X and the Pinball 8X cap stay at the hottest step.
	return ReticleHud.CHAIN_HEAT_RGB[5] :: Rgb
end

-- Item 19: chain-about-to-drop flicker in the final 0.6s of the window.
ReticleHud.CHAIN_FLICKER_SECONDS = 0.6

function ReticleHud.chainFlickerActive(windowRemaining: number): boolean
	local rem = finite(windowRemaining, 0)
	return rem > 0 and ReticleHud.CHAIN_FLICKER_SECONDS >= rem
end

function ReticleHud.chainFlickerAlpha(windowRemaining: number, t: number): number
	if ReticleHud.chainFlickerActive(windowRemaining) == false then
		return 1.0
	end
	local wave = (math.sin(finite(t, 0) * 28) + 1) * 0.5
	return lerp(0.45, 1.0, wave)
end

-- Item 20: CORE LOCK diamond within 90 studs, unlocked + air-brake held.
ReticleHud.CORE_LOCK_RANGE_STUDS = 90

function ReticleHud.coreLockDiamondVisible(
	unlocked: boolean,
	airBrake: boolean,
	distanceStuds: number
): boolean
	local d = finite(distanceStuds, 9999)
	return unlocked == true and airBrake == true and d > 0 and ReticleHud.CORE_LOCK_RANGE_STUDS >= d
end

-- Item 21: updraft arrow shows only while actively inside an updraft.
function ReticleHud.updraftArrowVisible(inUpdraft: boolean): boolean
	return inUpdraft == true
end

-- Item 22: SHIELD READY / SHIELD BROKEN micro-icon (ablative equipped only).
export type ShieldIconState = { visible: boolean, text: string, ready: boolean }

function ReticleHud.shieldIconState(equipped: boolean, available: boolean): ShieldIconState
	if equipped ~= true then
		return { visible = false, text = "", ready = false }
	end
	if available == true then
		return { visible = true, text = "SHIELD READY", ready = true }
	end
	return { visible = true, text = "SHIELD BROKEN", ready = false }
end

-- Item 24: NEXT GATE counter, only within 250m of a distance gate.
ReticleHud.NEXT_GATE_SHOW_METERS = 250

export type NextGateState = { visible: boolean, text: string, meters: number }

function ReticleHud.nextGateState(distanceToGate: number): NextGateState
	local d = finite(distanceToGate, 9999)
	if 0 >= d or d > ReticleHud.NEXT_GATE_SHOW_METERS then
		return { visible = false, text = "", meters = 0 }
	end
	local m = math.floor(d + 0.5)
	return { visible = true, text = "NEXT GATE: " .. tostring(m) .. "m", meters = m }
end

-- Item 25: strict Max 2 Simultaneous Screen Callouts budget.
-- Kinds: chain (persistent badge), contract/gate (toast widget),
-- milestone (theme lane, top priority), district (theme entry subtitle).
ReticleHud.MAX_SIMULTANEOUS_CALLOUTS = 2

local CALLOUT_PRIORITY: { [string]: number } = {
	milestone = 4,
	contract = 3,
	gate = 3,
	district = 2,
	theme = 2,
	chain = 1,
}

function ReticleHud.calloutPriority(kind: string): number
	local p = CALLOUT_PRIORITY[kind]
	return if type(p) == "number" then p else 0
end

function ReticleHud.calloutIsEvictable(kind: string): boolean
	-- The live chain badge and a showing milestone can never be evicted.
	return kind ~= "chain" and kind ~= "milestone"
end

export type CalloutResolution = { allow: boolean, evict: string? }

function ReticleHud.resolveCalloutBudget(
	activeKinds: { string },
	newKind: string
): CalloutResolution
	local seen: { [string]: boolean } = {}
	local active: { string } = {}
	for _, kind in activeKinds do
		if kind ~= newKind and seen[kind] ~= true then
			seen[kind] = true
			table.insert(active, kind)
		end
	end
	if ReticleHud.MAX_SIMULTANEOUS_CALLOUTS > #active then
		return { allow = true, evict = nil }
	end
	-- Full: only a strictly higher priority than the weakest evictable
	-- active callout may displace it; otherwise the new callout is dropped.
	local weakest: string? = nil
	local weakestPriority = 999
	for _, kind in active do
		if ReticleHud.calloutIsEvictable(kind) then
			local p = ReticleHud.calloutPriority(kind)
			if weakestPriority > p then
				weakestPriority = p
				weakest = kind
			end
		end
	end
	if weakest ~= nil and ReticleHud.calloutPriority(newKind) > weakestPriority then
		return { allow = true, evict = weakest }
	end
	return { allow = false, evict = nil }
end

return ReticleHud
