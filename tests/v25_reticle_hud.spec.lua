--!nonstrict
--[[
	FP5 Section 1 spec (items 1-25): center-screen reticle arcs, hitmarkers,
	diegetic feedback and peripheral UX.

	Drives the pure ReticleHud rules the real surfaces consume
	(RunHudSurface reticle widgets, RocketVisuals wingtip LEDs/updraft
	arrow/core-lock bracket, EffectsController magnet tether,
	HudController dimming, ClientBootstrap hitmarker wiring), plus
	source checks for client-only wiring that cannot run in Lune.
]]

local fs = require("@lune/fs")

local ReticleHud = require("../src/shared/ReticleHud")
local PickupJuice = require("../src/shared/PickupJuice")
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

local function assertNear(got, want, msg)
	if math.abs(got - want) > 0.001 then
		error(
			string.format(
				"%s (got %s, want %s)",
				msg or "near mismatch",
				tostring(got),
				tostring(want)
			)
		)
	end
end

local function rgbEq(a, b)
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

local function readSrc(path)
	return fs.readFile(path)
end

local function contains(src, needle, msg)
	assertTrue(string.find(src, needle, 1, true) ~= nil, msg or ("missing: " .. needle))
end

return {
	{
		name = "FP5 item 1: fuel arc band orange to amber pulse to crimson flash",
		run = function()
			assertEq(ReticleHud.fuelArcBand(1.0), "bright", "full fuel is bright")
			assertEq(ReticleHud.fuelArcBand(0.50), "bright", "50pct still bright")
			assertEq(ReticleHud.fuelArcBand(0.49), "amber", "49pct turns amber")
			assertEq(ReticleHud.fuelArcBand(0.25), "amber", "25pct still amber")
			assertEq(ReticleHud.fuelArcBand(0.24), "crimson", "under 25pct flashes crimson")
			assertTrue(
				rgbEq(ReticleHud.fuelArcColorRgb(0.9), ReticleHud.FUEL_BRIGHT_RGB),
				"bright orange rgb"
			)
			assertTrue(
				rgbEq(ReticleHud.fuelArcColorRgb(0.0), ReticleHud.FUEL_CRIMSON_RGB),
				"empty fuel crimson rgb"
			)
			local mid = ReticleHud.fuelArcColorRgb(0.375)
			assertTrue(
				mid[1] == 255 and mid[2] > 138 and 184 >= mid[2],
				"amber band lerps smoothly"
			)
			assertNear(ReticleHud.fuelArcPulse(0.9, 1.3), 0, "bright band does not pulse")
			assertTrue(ReticleHud.fuelArcPulse(0.3, 0.9) >= 0, "amber pulse in range")
			assertTrue(ReticleHud.fuelArcPulse(0.1, 0.9) >= 0, "crimson pulse in range")
			assertEq(ReticleHud.arcLitCount(1.0, 9), 9, "full arc lights every segment")
			assertEq(ReticleHud.arcLitCount(0.0, 9), 0, "empty arc lights none")
			assertTrue(ReticleHud.arcSegmentLit(0.9, 0, 9), "top segment lit first")
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "fuelArcBand", "HUD fuel bar uses the shared band")
			contains(hud, "FuelArcSeg_", "left fuel arc segments built")
			contains(hud, "heartbeatScale", "fuel arc heartbeat wired")
		end,
	},
	{
		name = "FP5 item 2: hull arc segmented into 3 notches at 66 and 33",
		run = function()
			local notches = ReticleHud.hullNotchFractions()
			assertEq(#notches, 2, "two notch ticks divide three bands")
			assertNear(notches[1], 0.66, "upper notch at 66pct")
			assertNear(notches[2], 0.33, "lower notch at 33pct")
			assertTrue(
				rgbEq(ReticleHud.hullArcColorRgb(0.9), ReticleHud.HULL_RGB),
				"healthy hull arc cyan"
			)
			assertTrue(
				rgbEq(ReticleHud.hullArcColorRgb(0.2), ReticleHud.HULL_LOW_RGB),
				"low hull arc red"
			)
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "HullNotch_", "hull notch ticks built")
			contains(hud, "hullNotchFractions", "notches come from the shared rule")
		end,
	},
	{
		name = "FP5 items 3/23: air-brake capacitor arc machine and OVERHEATED flash window",
		run = function()
			assertEq(ReticleHud.CAPACITOR_MAX_SECONDS, 3, "capacitor drains over 3 seconds")
			assertEq(ReticleHud.CAPACITOR_OVERHEAT_SECONDS, 2, "overheat lockout lasts 2 seconds")
			local state = ReticleHud.newCapacitorState()
			assertNear(ReticleHud.capacitorFillFraction(state.charge), 1, "starts full")
			local justOver = false
			for _ = 1, 12 do
				state, justOver = ReticleHud.stepCapacitor(state, true, 0.25)
			end
			assertTrue(justOver or state.overheatedRemaining > 0, "draining to zero overheats")
			assertNear(state.charge, 0, "charge empty at overheat")
			assertTrue(
				ReticleHud.capacitorVisible(false, state.overheatedRemaining),
				"arc shows during lockout"
			)
			assertTrue(ReticleHud.capacitorVisible(true, 0), "arc shows while held")
			assertEq(ReticleHud.capacitorVisible(false, 0), false, "arc hidden when idle and cool")
			for _ = 1, 10 do
				state = ReticleHud.stepCapacitor(state, false, 0.25)
			end
			assertTrue(state.charge > 0, "capacitor regens after lockout")
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "AirBrakeCapacitorArc", "bottom capacitor arc built")
			contains(hud, "stepCapacitor", "HUD steps the shared capacitor machine")
			contains(hud, "OVERHEATED!", "overheat flash text inside brake button")
			contains(hud, "OverheatedFlash", "overheat label built")
		end,
	},
	{
		name = "FP5 items 4/5: hitmarker inward tick, gold core and cyan ricochet crosshair",
		run = function()
			assertEq(
				ReticleHud.hitmarkerKind(true, false, false, false),
				"core",
				"core part is core kind"
			)
			assertEq(
				ReticleHud.hitmarkerKind(false, true, false, false),
				"gold",
				"weak point is gold"
			)
			assertEq(
				ReticleHud.hitmarkerKind(false, false, true, false),
				"ricochet",
				"ricochet kind"
			)
			assertEq(
				ReticleHud.hitmarkerKind(false, false, false, true),
				"core",
				"destroyed core is core"
			)
			assertEq(ReticleHud.hitmarkerKind(false, false, false, false), "hit", "plain hit")
			assertTrue(
				rgbEq(ReticleHud.hitmarkerColorRgb("core"), ReticleHud.HITMARKER_GOLD_RGB),
				"core turns gold"
			)
			assertTrue(
				rgbEq(ReticleHud.hitmarkerColorRgb("gold"), ReticleHud.HITMARKER_GOLD_RGB),
				"weak point turns gold"
			)
			assertTrue(
				rgbEq(ReticleHud.hitmarkerColorRgb("ricochet"), ReticleHud.HITMARKER_CYAN_RGB),
				"ricochet turns cyan"
			)
			assertNear(ReticleHud.hitmarkerDuration("core"), 0.15, "gold flash lasts 0.15s")
			assertNear(ReticleHud.hitmarkerDuration("ricochet"), 0.15, "cyan flash lasts 0.15s")
			assertTrue(
				ReticleHud.hitmarkerVisible(0.05, "core"),
				"hitmarker visible right after hit"
			)
			assertEq(ReticleHud.hitmarkerVisible(0.5, "core"), false, "hitmarker expires")
			assertTrue(
				ReticleHud.hitmarkerOffsetPx(0, "hit") > ReticleHud.hitmarkerOffsetPx(0.15, "hit"),
				"ticks snap inward over time"
			)
			assertTrue(
				ReticleHud.hitmarkerOffsetPx(0, "core") > ReticleHud.hitmarkerOffsetPx(0, "hit"),
				"core hitmarker is larger"
			)
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "triggerHitmarker", "HUD hitmarker entry point")
			contains(hud, "hitmarkerOffsetPx", "inward tick driven by shared rule")
			contains(hud, "HitmarkerTick", "diagonal hitmarker ticks built")
			local hc = readSrc("src/client/HudController.lua")
			contains(hc, "triggerHitmarker", "HudController forwards hitmarker")
			contains(hc, "hitmarkerKind", "HudController classifies hit kind")
			local boot = readSrc("src/client/ClientBootstrap.client.lua")
			contains(boot, "triggerHitmarker", "impacts fire the hitmarker")
			contains(boot, "isWeakPoint", "bootstrap reads server weak-point flag")
		end,
	},
	{
		name = "FP5 items 6/7/8/9: chevron ring, fuel pop, shield pop, heat shimmer",
		run = function()
			assertTrue(
				ReticleHud.chevronRingScale(1.4, false) > ReticleHud.chevronRingScale(1.0, false),
				"throttle expands chevrons"
			)
			assertTrue(
				ReticleHud.chevronRingScale(1.4, false) > ReticleHud.chevronRingScale(1.4, true),
				"air-brake contracts chevrons"
			)
			assertEq(ReticleHud.fuelPopText(15, 100), "+15%", "fuel pop shows percent of tank")
			assertEq(ReticleHud.fuelPopText(25, 100), "+25%", "fuel pop 25pct")
			assertEq(ReticleHud.fuelPopPercent(6, 0), 6, "legacy caller without max uses amount")
			assertEq(ReticleHud.SHIELD_POP_TEXT, "+SHIELD", "shield pop text")
			assertEq(ReticleHud.heatShimmerVisible(140), true, "shimmer at 140")
			assertEq(ReticleHud.heatShimmerVisible(139), false, "no shimmer below 140")
			assertNear(ReticleHud.heatShimmerIntensity(139), 0, "no intensity below threshold")
			assertTrue(
				ReticleHud.heatShimmerIntensity(200) > ReticleHud.heatShimmerIntensity(150),
				"intensity grows with speed"
			)
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "SpeedChevronRing", "chevron ring built")
			contains(hud, "chevronRingScale", "ring driven by shared scale")
			contains(hud, "ReticleFuelPop", "fuel pop beside left arc")
			contains(hud, "ReticleShieldPop", "shield pop beside right arc")
			contains(hud, "HeatShimmerVignette", "heat shimmer layer built")
			local boot = readSrc("src/client/ClientBootstrap.client.lua")
			contains(boot, "triggerShieldPop", "ablative fires shield pop")
		end,
	},
	{
		name = "FP5 items 10/11/12/13: impact wedge, wingtip LEDs, flight dimming, heartbeat",
		run = function()
			assertEq(
				ReticleHud.directionalImpactSide(1, 0),
				"left",
				"normal +x means obstacle left"
			)
			assertEq(
				ReticleHud.directionalImpactSide(-1, 0),
				"right",
				"normal -x means obstacle right"
			)
			assertEq(
				ReticleHud.directionalImpactSide(0, 1),
				"bottom",
				"normal +y means obstacle below"
			)
			assertEq(
				ReticleHud.directionalImpactSide(0, -1),
				"top",
				"normal -y means obstacle above"
			)
			assertEq(ReticleHud.directionalImpactSide(0, 0), "", "zero normal has no side")
			assertEq(ReticleHud.directionalWedgeRotation("top"), 0, "top wedge unrotated")
			assertEq(ReticleHud.directionalWedgeRotation("right"), 90, "right wedge rotated 90")
			local healthy = ReticleHud.wingtipLedState(0.9, 0.9, 0.3)
			assertEq(healthy.mode, "healthy", "healthy LEDs solid")
			assertEq(healthy.on, true, "healthy LED on")
			assertTrue(rgbEq(healthy.rgb, ReticleHud.WINGTIP_HEALTHY_RGB), "healthy LED green")
			local amberA = ReticleHud.wingtipLedState(0.2, 0.9, 0.1)
			local amberB = ReticleHud.wingtipLedState(0.2, 0.9, 0.6)
			assertEq(amberA.mode, "amberBlink", "low hull blinks amber")
			assertTrue(amberA.on ~= amberB.on, "amber blink toggles")
			local redA = ReticleHud.wingtipLedState(0.9, 0.1, 0.05)
			local redB = ReticleHud.wingtipLedState(0.9, 0.1, 0.2)
			assertEq(redA.mode, "redStrobe", "low fuel strobes red")
			assertTrue(redA.on ~= redB.on, "red strobe toggles fast")
			assertEq(
				ReticleHud.shouldDimNonEssential(true, false, false),
				true,
				"dim during flight"
			)
			assertEq(ReticleHud.shouldDimNonEssential(true, true, false), false, "restore on pause")
			assertEq(
				ReticleHud.shouldDimNonEssential(true, false, true),
				false,
				"restore on run end"
			)
			assertNear(ReticleHud.nonEssentialOpacity(true), 0.45, "dim opacity is 45pct")
			assertNear(ReticleHud.nonEssentialOpacity(false), 1.0, "restored opacity full")
			assertEq(ReticleHud.heartbeatActive(0.1), true, "heartbeat under 15pct fuel")
			assertEq(ReticleHud.heartbeatActive(0.5), false, "no heartbeat when healthy")
			assertTrue(
				ReticleHud.heartbeatScale(0.1, 0.0) ~= ReticleHud.heartbeatScale(0.1, 0.2)
					or PickupJuice.sputterCoughOn(0.0) ~= PickupJuice.sputterCoughOn(0.2),
				"heartbeat follows sputter cough toggle"
			)
			assertNear(ReticleHud.heartbeatScale(0.5, 0.0), 1.0, "no pulse when healthy")
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "ImpactWedge_", "directional wedges built")
			contains(hud, "setFlightDimmed", "HUD dimming entry point")
			contains(hud, "applyFlightDim", "Distance and Mode pill dimming")
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "wingtipLedState", "wingtip LEDs driven by shared state")
			contains(rv, "WingTipLedL", "left wingtip LED part")
			local hc = readSrc("src/client/HudController.lua")
			contains(hc, "updateFlightDim", "gear dimming wired in HudController")
			contains(hc, "shouldDimNonEssential", "gear uses shared dim rule")
		end,
	},
	{
		name = "FP5 items 14/15/16/17: stamps, ground ladder, magnet tether, PB glow",
		run = function()
			assertNear(ReticleHud.STATUS_STAMP_SECONDS, 0.6, "stamp lasts 0.6s")
			assertEq(ReticleHud.statusStampForEvent("graze"), "GRAZE!", "graze stamp")
			assertEq(ReticleHud.statusStampForEvent("ricochet"), "RICOCHET!", "ricochet stamp")
			assertEq(ReticleHud.statusStampForEvent("core"), "CORE BREAK!", "core stamp")
			assertEq(ReticleHud.statusStampForEvent("domino"), "DOMINO!", "domino stamp reserved")
			assertEq(
				ReticleHud.statusStampForEvent("some long sentence here"),
				"",
				"sentences rejected"
			)
			assertTrue(ReticleHud.isStatusStamp("GRAZE!"), "allowlist accepts graze")
			assertEq(
				ReticleHud.isStatusStamp("SMASH THE GLASS PANEL NOW"),
				false,
				"allowlist rejects sentences"
			)
			assertEq(ReticleHud.groundLadderState(20).visible, false, "ladder hidden high")
			assertEq(ReticleHud.groundLadderState(12).litTicks, 1, "one tick at 12 studs")
			assertEq(ReticleHud.groundLadderState(8).litTicks, 2, "two ticks at 8 studs")
			assertEq(ReticleHud.groundLadderState(8).isRed, false, "not red at 8 studs")
			assertEq(ReticleHud.groundLadderState(4).litTicks, 3, "three ticks at 4 studs")
			assertEq(ReticleHud.groundLadderState(4).isRed, true, "red under 6 studs")
			assertNear(ReticleHud.MAGNET_TETHER_SECONDS, 0.15, "tether flashes 0.15s")
			assertTrue(ReticleHud.magnetTetherVisible(10, 14), "tether inside magnet range")
			assertEq(ReticleHud.magnetTetherVisible(30, 14), false, "no tether far away")
			assertEq(ReticleHud.liveRunScore(100, 50), 200, "live score formula matches MetaSystem")
			assertEq(ReticleHud.surpassesPersonalBest(300, 250), true, "surpassing PB glows")
			assertEq(ReticleHud.surpassesPersonalBest(200, 250), false, "below PB no glow")
			assertEq(ReticleHud.surpassesPersonalBest(300, 0), false, "no PB yet no glow")
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "ReticleStatusStamp", "stamp label built")
			contains(hud, "GroundProximityLadder", "ground ladder built")
			contains(hud, "surpassesPersonalBest", "PB glow check in HUD")
			contains(hud, "triggerStatusStamp", "stamp entry point")
			local fx = readSrc("src/client/EffectsController.lua")
			contains(fx, "MagnetTether", "magnet tether part built")
			contains(fx, "ensureMagnetTether", "tether reused across pulls")
			contains(fx, "magnetTetherVisible", "tether gated by shared rule")
			local boot = readSrc("src/client/ClientBootstrap.client.lua")
			contains(boot, "GRAZE!", "rooftop scrape stamps GRAZE")
		end,
	},
	{
		name = "FP5 items 18/19/20/21/22/24: chain heat, flicker, core lock, updraft arrow, shield icon, next gate",
		run = function()
			assertTrue(
				rgbEq(ReticleHud.chainHeatColor(1), ReticleHud.CHAIN_HEAT_RGB[1]),
				"1x white"
			)
			assertTrue(
				rgbEq(ReticleHud.chainHeatColor(2), ReticleHud.CHAIN_HEAT_RGB[2]),
				"2x yellow"
			)
			assertTrue(
				rgbEq(ReticleHud.chainHeatColor(3), ReticleHud.CHAIN_HEAT_RGB[3]),
				"3x orange"
			)
			assertTrue(
				rgbEq(ReticleHud.chainHeatColor(4), ReticleHud.CHAIN_HEAT_RGB[4]),
				"4x red-orange"
			)
			assertTrue(
				rgbEq(ReticleHud.chainHeatColor(5), ReticleHud.CHAIN_HEAT_RGB[5]),
				"5x gold-magenta"
			)
			assertTrue(
				rgbEq(ReticleHud.chainHeatColor(8), ReticleHud.CHAIN_HEAT_RGB[5]),
				"8x pinball stays hottest"
			)
			assertEq(ReticleHud.chainFlickerActive(0.5), true, "flicker in final 0.6s")
			assertEq(ReticleHud.chainFlickerActive(2.0), false, "no flicker early in window")
			assertEq(ReticleHud.chainFlickerActive(0), false, "no flicker at zero")
			assertTrue(ReticleHud.chainFlickerAlpha(0.3, 0.1) >= 0.45, "flicker alpha bounded")
			assertNear(ReticleHud.chainFlickerAlpha(2.0, 0.1), 1.0, "steady alpha outside window")
			assertNear(ReticleHud.CORE_LOCK_RANGE_STUDS, 90, "core lock range 90 studs")
			assertTrue(ReticleHud.coreLockDiamondVisible(true, true, 90), "diamond at 90 studs")
			assertEq(ReticleHud.coreLockDiamondVisible(true, true, 91), false, "no diamond past 90")
			assertEq(
				ReticleHud.coreLockDiamondVisible(false, true, 50),
				false,
				"needs CORE LOCK tier"
			)
			assertEq(
				ReticleHud.coreLockDiamondVisible(true, false, 50),
				false,
				"needs air-brake held"
			)
			assertTrue(ReticleHud.updraftArrowVisible(true), "arrow inside updraft")
			assertEq(ReticleHud.updraftArrowVisible(false), false, "no arrow outside updraft")
			assertEq(
				ReticleHud.shieldIconState(true, true).text,
				"SHIELD READY",
				"ablative ready icon"
			)
			assertEq(ReticleHud.shieldIconState(true, true).ready, true, "ready flag set")
			assertEq(
				ReticleHud.shieldIconState(true, false).text,
				"SHIELD BROKEN",
				"ablative spent icon"
			)
			assertEq(
				ReticleHud.shieldIconState(false, true).visible,
				false,
				"hidden without ablative"
			)
			assertEq(
				ReticleHud.nextGateState(180).text,
				"NEXT GATE: 180m",
				"next gate counter text"
			)
			assertEq(ReticleHud.nextGateState(250).visible, true, "gate counter at 250m edge")
			assertEq(ReticleHud.nextGateState(251).visible, false, "gate counter hidden past 250m")
			assertEq(ReticleHud.nextGateState(0).visible, false, "no gate counter without a gate")
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "chainHeatColor", "chain heat gradient wired")
			contains(hud, "chainFlickerAlpha", "chain flicker wired")
			contains(hud, "CoreLockDiamond", "HUD core lock diamond built")
			contains(hud, "ShieldReadyIcon", "shield micro-icon built")
			contains(hud, "NextGateCounter", "next gate counter built")
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "UpdraftArrow", "updraft arrow beside rocket")
			contains(rv, "coreLockSmoothPos", "core lock bracket smooths onto target")
			local fc = readSrc("src/client/FlightController.lua")
			contains(fc, "latestInUpdraft", "FlightController tracks updraft state")
			contains(fc, "coreLockDiamondVisible", "FlightController gates bracket at 90 studs")
			local gc = readSrc("src/shared/GameCore.lua")
			contains(gc, "nextGateMeters", "server sends next gate distance")
			contains(gc, "personalBestScore", "server sends PB score for glow")
			contains(gc, "ablativeEquipped", "server sends ablative equipped flag")
			contains(gc, "coreLockUnlocked", "server sends core lock unlock flag")
		end,
	},
	{
		name = "FP5 item 25: max 2 simultaneous callouts budget with priority eviction",
		run = function()
			assertEq(ReticleHud.MAX_SIMULTANEOUS_CALLOUTS, 2, "budget is two callouts")
			local free = ReticleHud.resolveCalloutBudget({ "chain" }, "contract")
			assertEq(free.allow, true, "second callout allowed")
			local denied = ReticleHud.resolveCalloutBudget({ "chain", "milestone" }, "contract")
			assertEq(denied.allow, false, "third callout denied when none evictable wins")
			local evictDistrict =
				ReticleHud.resolveCalloutBudget({ "chain", "district" }, "contract")
			assertEq(evictDistrict.allow, true, "contract displaces district entry")
			assertEq(evictDistrict.evict, "district", "district is the eviction victim")
			local evictContract =
				ReticleHud.resolveCalloutBudget({ "chain", "contract" }, "milestone")
			assertEq(evictContract.allow, true, "milestone outranks contract")
			assertEq(evictContract.evict, "contract", "contract evicted by milestone")
			local chainLocked = ReticleHud.resolveCalloutBudget({ "chain", "contract" }, "district")
			assertEq(chainLocked.allow, false, "district cannot displace chain or contract")
			assertTrue(
				ReticleHud.calloutPriority("milestone") > ReticleHud.calloutPriority("district"),
				"priority order milestone over district"
			)
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "claimCallout", "HUD claims callout budget slots")
			contains(hud, "resolveCalloutBudget", "HUD resolves budget via shared rule")
			contains(hud, "releaseCallout", "slots release on hide")
		end,
	},
	{
		name = "FP5 integration: RunCore inUpdraft flag steps cleanly and Monte Carlo inputs unchanged",
		run = function()
			local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			assertEq(run.inUpdraft, false, "run starts outside updrafts")
			local ok =
				RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
			assertEq(ok, true, "open-air step succeeds")
			assertEq(type(run.inUpdraft), "boolean", "inUpdraft stays boolean after step")
			local rc = readSrc("src/shared/RunCore.lua")
			contains(rc, "run.inUpdraft = inUpdraft", "step publishes updraft state")
			local dm = readSrc("src/shared/DamageModel.lua")
			contains(dm, "isCorePart", "outcome carries core-part flag")
			contains(dm, "isWeakPoint", "outcome carries weak-point flag")
		end,
	},
}
