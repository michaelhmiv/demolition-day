--!nonstrict
--[[
	FP4 Section 10 spec (rows 276-305): pickups, updrafts, distance gates &
	VFX/audio juice. Drives the pure PickupJuice rules the real surfaces use
	(FieldBuilder 3D pickups/gates/props, EffectsController VFX, AudioController
	chimes/loops, FlightController hitstop/shake/haptics, RocketVisuals
	ablative shimmer, RunCore sky rings + pickup margin, CanyonGenerator
	ring placement, DamageModel collapse cascades) plus @lune/fs source
	checks for the Roblox-only wiring, mirroring v24_flight_feel.spec.
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local DamageModel = require("../src/shared/DamageModel")
local MetaSystem = require("../src/shared/MetaSystem")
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

local function rgbEq(a, b)
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

return {
	{
		name = "FP4 row 276: thin translucent holo distance gates with overhead banners + pixel shatter",
		run = function()
			assertTrue(
				PickupJuice.gateRibbonBlocksView(),
				"gate ribbon can never read as a solid bar"
			)
			assertTrue(PickupJuice.GATE_RIBBON_HEIGHT <= 1.5, "ribbon is thin (1.1 studs)")
			assertTrue(PickupJuice.GATE_RIBBON_TRANSPARENCY >= 0.7, "ribbon is translucent")
			assertTrue(PickupJuice.GATE_PYLON_WIDTH <= 1.2, "edge pylons are slim")
			assertEq(PickupJuice.GATE_SHATTER_PARTICLES, 36, "gate shatters into glowing pixels")
			-- Banners carry personal-best / hub-leader identity labels.
			local gates = MetaSystem.buildDistanceGates(
				{ BestDistance = 2500 },
				{ { userId = 2, name = "Alex", bestDistance = 3100 } },
				false,
				nil,
				nil
			)
			local foundPb, foundHub = false, false
			for _, g in gates do
				if g.kind == "personal_best" and g.distance == 2500 then
					foundPb = string.find(g.label, "YOUR BEST", 1, true) ~= nil
				end
				if g.kind == "hub_leader" and g.distance == 3100 then
					foundHub = string.find(g.label, "ALEX'S BEST", 1, true) ~= nil
				end
			end
			assertTrue(foundPb, "YOUR BEST banner gate at 2,500m")
			assertTrue(foundHub, "hub leader banner gate at 3,100m")
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "GATE_RIBBON_HEIGHT", "FieldBuilder builds the thin Juice ribbon")
			contains(fb, "GateKind", "gate kind attribute recorded")
			local fx = readSrc("src/client/EffectsController.lua")
			contains(fx, "GATE_SHATTER_PARTICLES", "gate shatter burst wired")
			contains(fx, "GATE CLEARED!", "gate-clear popup wired")
		end,
	},
	{
		name = "FP4 rows 277-279: chunky 3D pickups, 250-stud beacons, fading icon badges",
		run = function()
			local fuel = PickupJuice.pickupVisual("fuel")
			local shield = PickupJuice.pickupVisual("shield")
			local score = PickupJuice.pickupVisual("score")
			assertEq(fuel.shapeName, "jerrycan", "fuel is a jerrycan cell")
			assertEq(shield.shapeName, "hex_shield", "shield is a hex shield cell")
			assertEq(score.shapeName, "gold_star_crate", "score is a gold star crate")
			assertTrue(not rgbEq(fuel.mainRgb, shield.mainRgb), "fuel/shield colors distinct")
			assertTrue(not rgbEq(shield.mainRgb, score.mainRgb), "shield/score colors distinct")
			assertTrue(PickupJuice.PICKUP_BEACON_HEIGHT >= 50, "beacon pillar is tall")
			assertTrue(
				PickupJuice.PICKUP_BEACON_VISIBLE_DISTANCE >= 250,
				"beacon readable from 250+ studs"
			)
			assertTrue(PickupJuice.badgeVisible(100), "badge visible mid-range")
			assertTrue(not PickupJuice.badgeVisible(10), "badge fades out on approach")
			assertTrue(not PickupJuice.badgeVisible(300), "badge capped at 250 studs")
			assertEq(PickupJuice.badgeSizePx(120), 28, "badge full size far away")
			assertTrue(PickupJuice.badgeSizePx(24) < 28, "badge shrinks as you approach")
			for _, t in { 0, 0.7, 1.9, 4.2 } do
				assertTrue(math.abs(PickupJuice.pickupBobOffset(t, 3)) <= 0.9 + 1e-9, "bob bounded")
			end
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "CanHandle", "jerrycan handle bar built")
			contains(fb, "ShieldCoreGlow", "shield glowing core built")
			contains(fb, "StarSpike", "gold star spikes built")
			contains(fb, "LightPillarBeacon", "light pillar beacon built")
			contains(fb, "PickupIconBadge", "icon badge built")
			local fx = readSrc("src/client/EffectsController.lua")
			contains(fx, "badgeVisible", "badge distance fade wired in render loop")
			contains(fx, "pickupBobOffset", "bobbing wired in render loop")
		end,
	},
	{
		name = "FP4 rows 280-282: red/white tankers, capacitor depots, propane clusters with pulsing rings",
		run = function()
			local tanker = PickupJuice.propVisual("tanker")
			assertTrue(rgbEq(tanker.mainRgb, { 239, 36, 36 }), "tanker is hazard red")
			assertTrue(rgbEq(tanker.accentRgb, { 240, 244, 248 }), "tanker wears a white sleeve")
			assertEq(tanker.decal, "FUEL", "tanker carries a bold fuel decal")
			local depot = PickupJuice.propVisual("depot")
			assertTrue(rgbEq(depot.mainRgb, { 14, 165, 233 }), "depot is capacitor blue")
			assertEq(depot.decal, "SHIELD", "depot carries a shield decal")
			local propane = PickupJuice.propVisual("propane")
			assertEq(propane.ringKind, "blast_danger_ring", "propane has a ground blast ring")
			for i = 0, 20 do
				local tr = PickupJuice.pulsingRingTransparency(i * 0.35)
				assertTrue(tr >= 0.2 and tr <= 0.75, "ring pulse stays in its band")
			end
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "_WhiteSleeve", "tanker white sleeve built")
			contains(fb, "_CoreGlow", "depot glowing core built")
			contains(fb, "_Terminal", "depot terminal built")
			contains(fb, "_SideBarrel", "propane side barrels built (cluster)")
			contains(fb, "_FlameTip", "propane flame tip built")
			contains(fb, "PulsingBaseRing", "base rings flagged pulsing")
			local fx = readSrc("src/client/EffectsController.lua")
			contains(fx, "pulsingRingTransparency", "ring pulse animated client-side")
		end,
	},
	{
		name = "FP4 rows 283/302: updraft surge + whoosh; Sky Bonus Rings collect through the hole",
		run = function()
			assertEq(PickupJuice.UPDRAFT_CHEVRON_COUNT, 3, "three rising chevrons (▲ ▲ ▲)")
			assertNear(
				PickupJuice.updraftLiftSurge(true, 0),
				balance.FLIGHT.UPDRAFT_LIFT_PER_SEC,
				0.01,
				"full lift inside"
			)
			assertNear(
				PickupJuice.updraftLiftSurge(false, 0.3),
				balance.FLIGHT.UPDRAFT_LIFT_PER_SEC * 0.55,
				0.01,
				"boost tail lift"
			)
			assertEq(PickupJuice.updraftLiftSurge(false, 0), 0, "no lift outside")
			local bob0, bob1 = PickupJuice.chevronBobOffset(0), PickupJuice.chevronBobOffset(0.45)
			assertTrue(bob1 > bob0, "chevrons animate upward")
			-- Real RunCore updraft: teleport into a generated vent and step.
			local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			RunCore.ensureSegmentsAhead(run, 1, 8)
			local vent = nil
			for _, seg in run.segments do
				if #seg.updrafts > 0 then
					vent = seg.updrafts[1]
					break
				end
			end
			assertTrue(vent ~= nil, "generated course has an updraft")
			run.pos = { vent.position[1], vent.position[2], vent.position[3] }
			run.vel = { 0, 0, -56 }
			run.speed = 56
			RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
			assertTrue(run.updraftsUsed >= 1, "updraft counted")
			assertTrue(
				run.stepEvents.updraftEntered == true,
				"updraftEntered event fires for the whoosh"
			)
			assertTrue(
				run.vel[2] > 20,
				"tactile lift surge pushes the rocket up (vy=" .. tostring(run.vel[2]) .. ")"
			)
			-- Sky rings: every 8th segment only, high above the towers.
			local seg8 = CanyonGenerator.generateSegment(777, 8, false)
			assertTrue(seg8.skyBonusRing ~= nil, "segment 8 carries a Sky Bonus Ring")
			assertEq(
				seg8.skyBonusRing.position[2],
				balance.PICKUPS.SKY_RING_Y,
				"ring altitude from config"
			)
			assertTrue(seg8.skyBonusRing.position[2] >= 54, "ring sits above tall towers")
			assertEq(
				seg8.skyBonusRing.rubble,
				balance.PICKUPS.SKY_BONUS_RUBBLE,
				"ring payout from config"
			)
			assertTrue(
				CanyonGenerator.generateSegment(777, 7, false).skyBonusRing == nil,
				"rings are occasional"
			)
			-- Thread the ring in a real run step across a few seeds.
			local collected = false
			for _, seed in { 999, 1234, 424242, 777, 31337 } do
				local r2 = RunCore.createRun(2, seed, TrackSystem.defaultLevels(), false, false)
				RunCore.ensureSegmentsAhead(r2, 1, 12)
				local plan = r2.segments[8]
				if plan ~= nil and plan.skyBonusRing ~= nil then
					local rp = plan.skyBonusRing.position
					r2.distance = plan.distanceStart -- step() checks the ring's own segment
					r2.pos = { rp[1], rp[2], rp[3] + 8 }
					r2.vel = { 0, 0, -56 }
					r2.speed = 56
					local before = r2.bankedScorePickups
					RunCore.step(
						r2,
						0.1,
						{ steerX = 0, steerY = 0, throttle = 1, airBrake = false }
					)
					if r2.stepEvents.skyBonus ~= nil then
						assertEq(
							r2.stepEvents.skyBonus.rubble,
							balance.PICKUPS.SKY_BONUS_RUBBLE,
							"sky bonus pays the ring rubble"
						)
						assertEq(
							r2.bankedScorePickups,
							before + balance.PICKUPS.SKY_BONUS_RUBBLE,
							"ring rubble banked as score"
						)
						assertEq(r2.skyBonusesCollected, 1, "ring counted once")
						collected = true
						break
					end
				end
			end
			assertTrue(collected, "flying through the ring centre collects the Sky Bonus")
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "plan.skyBonusRing", "ring visual built from the plan")
			-- FP5 item 260: the stacked alpha column was replaced by exactly
			-- two beam helices (see v25_mobile_perf.spec).
			assertTrue(
				string.find(fb, "UpdraftInnerColumn", 1, true) == nil,
				"updraft alpha column removed"
			)
			contains(fb, "for h = 1, 2 do", "two-segment updraft helix built")
			contains(fb, "WindRibbon_", "swirling wind helices built")
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "SkyBonusCollected", "sky bonus streamed to the client")
			local cb = readSrc("src/client/ClientBootstrap.client.lua")
			contains(cb, "playUpdraftWhoosh", "updraft whoosh wired on entry")
			contains(cb, "SkyBonusCollected", "sky bonus popup wired")
		end,
	},
	{
		name = "FP4 rows 284-287: bullseye band, starburst words/clamp, crack styles, merged popups",
		run = function()
			assertTrue(PickupJuice.coreBullseyeVisible(100), "bullseye visible mid-range")
			assertTrue(not PickupJuice.coreBullseyeVisible(20), "bullseye hidden within 25 studs")
			assertTrue(not PickupJuice.coreBullseyeVisible(200), "bullseye hidden beyond 160 studs")
			assertEq(PickupJuice.starburstWord("core"), "KABOOM!", "core word")
			assertEq(PickupJuice.starburstWord("explosive"), "BOOM!", "explosive word")
			assertEq(PickupJuice.starburstWord("ricochet"), "CRUNCH!", "ricochet word")
			assertEq(PickupJuice.starburstWord("break"), "SHATTER!", "break word")
			assertNear(PickupJuice.STARBURST_SECONDS, 0.4, 0.001, "0.4s pop-and-fade")
			assertEq(PickupJuice.STARBURST_MAX_ACTIVE, 1, "capped to 1 active starburst")
			assertEq(PickupJuice.crackStyle("glass", 1), "spiderweb", "glass spiderweb cracks")
			assertEq(PickupJuice.crackStyle("wood", 2), "splinter", "wood splinter cracks")
			assertEq(PickupJuice.crackStyle("stone", 1), "fissure", "stone fissures")
			assertEq(PickupJuice.crackStyle("steel", 2), "deep_fissure", "deep steel fissures")
			assertTrue(
				PickupJuice.crackSegmentCount("glass", 2)
					> PickupJuice.crackSegmentCount("glass", 1),
				"cracks worsen at 33%"
			)
			assertEq(PickupJuice.mergedPopupText(385, 5), "+385 RBL (5x)", "cumulative popup text")
			assertEq(PickupJuice.mergedPopupText(100, 1), "+100 RBL", "plain popup text")
			local fx = readSrc("src/client/EffectsController.lua")
			contains(fx, "StarburstSpike", "starburst spikes rendered")
			contains(fx, "mergedPopupText", "merged popup wired")
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "CrackStyle", "crack style stamped on damaged panels")
		end,
	},
	{
		name = "FP4 row 288: load-bearing cascade — breaking the support topples what stands on it",
		run = function()
			local function spec(id, kind, mat, hp, deps)
				return {
					id = id,
					kind = kind,
					materialId = mat,
					maxHealth = hp,
					baseDamageValue = hp,
					isLoadBearing = #deps == 0,
					isWeakPoint = false,
					isCore = false,
					supportedBy = deps,
					position = { 0, 10, 0 },
					size = { 4, 4, 4 },
					debrisLifetime = 2,
					unanchorBatch = 1,
				}
			end
			local runtime = DamageModel.createSegmentRuntime(1, "suburbia", {
				spec("pillar", "support", "wood", 10, {}),
				spec("upper_wall", "wall", "stone", 500, { "pillar" }),
				spec("top_roof", "roof", "wood", 500, { "upper_wall" }),
				spec("free_wall", "wall", "wood", 500, {}),
			})
			local stats = TrackSystem.computeStats(TrackSystem.defaultLevels())
			local outcome =
				DamageModel.applyImpact(runtime, "pillar", 100000, stats, 100000, 1, false)
			local brokenSet = {}
			for _, id in outcome.newlyBrokenIds do
				brokenSet[id] = true
			end
			assertTrue(brokenSet["pillar"] == true, "pillar breaks")
			assertTrue(
				brokenSet["upper_wall"] == true,
				"upper floor cascades down with its support"
			)
			assertTrue(brokenSet["top_roof"] == true, "cascade chains to the roof above")
			assertTrue(brokenSet["free_wall"] ~= true, "unsupported free wall untouched")
		end,
	},
	{
		name = "FP4 rows 289-290: per-material shatter VFX + core/propane detonation rings",
		run = function()
			local glass = PickupJuice.materialVfx("glass")
			local stone = PickupJuice.materialVfx("stone")
			local steel = PickupJuice.materialVfx("steel")
			assertEq(glass.name, "glass_shards", "glass shards named")
			assertTrue(rgbEq(glass.colorRgb, { 165, 243, 252 }), "glass shards are cyan")
			assertEq(stone.name, "stone_rubble_dust", "stone rubble+dust named")
			assertEq(steel.name, "steel_sparks", "steel sparks named")
			assertTrue(steel.speedMin > stone.speedMin, "steel sparks fly faster than stone dust")
			assertTrue(not rgbEq(stone.colorRgb, steel.colorRgb), "stone and steel palettes differ")
			assertTrue(stone.sizeEnd > stone.sizeStart, "stone dust puffs expand")
			assertTrue(steel.sizeEnd < steel.sizeStart, "steel sparks shrink out")
			assertTrue(PickupJuice.DETONATION_RING_SECONDS >= 0.3, "detonation ring duration")
			assertTrue(PickupJuice.DETONATION_RING_MAX_SIZE >= 24, "detonation ring expands wide")
			local fx = readSrc("src/client/EffectsController.lua")
			contains(fx, "materialVfx", "per-material VFX table consumed")
			contains(fx, "dust puff", "stone dust cloud emitter wired")
			contains(fx, "ShockwaveRing", "detonation shockwave rings wired")
			contains(fx, "isCore and not isExplosive", "landmark cores detonate with a ring too")
		end,
	},
	{
		name = "FP4 rows 291-294: hitstop tiers, directional shake, magnet curve, pickup flash",
		run = function()
			assertEq(PickupJuice.hitstopSeconds("glass", false, false), 0, "no hitstop on glass")
			assertEq(PickupJuice.hitstopSeconds("wood", false, false), 0, "no hitstop on wood")
			assertNear(
				PickupJuice.hitstopSeconds("stone", false, false),
				0.025,
				0.001,
				"stone 25ms hitstop"
			)
			assertNear(
				PickupJuice.hitstopSeconds("steel", false, false),
				0.025,
				0.001,
				"steel 25ms hitstop"
			)
			assertNear(
				PickupJuice.hitstopSeconds("wood", true, false),
				0.030,
				0.001,
				"core 30ms hitstop"
			)
			assertNear(
				PickupJuice.hitstopSeconds("wood", false, true),
				0.030,
				0.001,
				"explosive 30ms hitstop"
			)
			local g = PickupJuice.shakeMagnitude("glass", false, false)
			local w = PickupJuice.shakeMagnitude("wood", false, false)
			local st = PickupJuice.shakeMagnitude("stone", false, false)
			local core = PickupJuice.shakeMagnitude("stone", true, false)
			assertTrue(g < w and w < st and st < core, "shake scales glass<wood<stone<core")
			local from = { x = 0, y = 10, z = 0 }
			local to = { x = 10, y = 20, z = -40 }
			local mid = PickupJuice.magnetPullPosition(from, to, 0.5)
			assertNear(mid.x, 5, 0.001, "magnet pull midpoint x")
			assertNear(mid.y, 18, 0.001, "magnet pull arcs +3 mid-flight")
			assertNear(mid.z, -20, 0.001, "magnet pull midpoint z")
			local endPos = PickupJuice.magnetPullPosition(from, to, 1)
			assertNear(endPos.y, 20, 0.001, "magnet pull ends at the fuselage")
			local clampPos = PickupJuice.magnetPullPosition(from, to, 5)
			assertNear(clampPos.x, 10, 0.001, "magnet pull clamps past the end")
			assertTrue(
				not rgbEq(
					PickupJuice.pickupFlash("fuel").colorRgb,
					PickupJuice.pickupFlash("shield").colorRgb
				),
				"fuel/shield flash colors differ"
			)
			assertTrue(
				not rgbEq(
					PickupJuice.pickupFlash("shield").colorRgb,
					PickupJuice.pickupFlash("score").colorRgb
				),
				"shield/score flash colors differ"
			)
			assertNear(
				PickupJuice.PICKUP_MAGNET_PULL_SECONDS or PickupJuice.MAGNET_PULL_SECONDS,
				0.2,
				0.001,
				"0.2s magnet pull"
			)
			local fc = readSrc("src/client/FlightController.lua")
			contains(fc, "hitstopSeconds", "hitstop table wired")
			contains(fc, "shakeMagnitude", "directional shake wired")
			contains(fc, "shakeDir", "shake follows the impact normal")
			local hud = readSrc("src/client/HudController.lua")
			contains(hud, "triggerPickupFlash", "screen-edge pickup flash wired")
		end,
	},
	{
		name = "FP4 rows 295-299: pickup chimes, pentatonic chain pitch, material audio, loop pitches, sputter",
		run = function()
			assertNear(PickupJuice.chainPitch(1), 1.0, 0.001, "1x pitch")
			assertNear(PickupJuice.chainPitch(2), 1.122, 0.001, "2x pitch step")
			assertNear(PickupJuice.chainPitch(3), 1.26, 0.001, "3x pitch step")
			assertNear(PickupJuice.chainPitch(5), 1.682, 0.001, "5x pitch step")
			assertTrue(
				PickupJuice.chainPitch(5) > PickupJuice.chainPitch(3),
				"chain pitch escalates"
			)
			local keys = {}
			for _, mat in { "glass", "wood", "stone", "steel" } do
				local a = PickupJuice.materialAudio(mat)
				assertTrue(keys[a.soundKey] ~= true, "material audio distinct: " .. mat)
				keys[a.soundKey] = true
			end
			local fuelPat = PickupJuice.pickupChimePattern("fuel")
			local shieldPat = PickupJuice.pickupChimePattern("shield")
			local scorePat = PickupJuice.pickupChimePattern("score")
			assertEq(#fuelPat, 2, "fuel two-note glug")
			assertTrue(fuelPat[1].pitch < 1.2, "fuel glug sits low")
			assertTrue(shieldPat[1].pitch > 1.4, "shield hum sits crystalline-high")
			assertEq(scorePat[1].soundKey, "gateChime", "score rings the bright chime")
			assertTrue(
				PickupJuice.thrusterPitch(1, true) < PickupJuice.thrusterPitch(1, false) * 0.8,
				"thruster pitch drops sharply on air-brake"
			)
			assertTrue(
				PickupJuice.windPitch(1, true) < PickupJuice.windPitch(1, false) * 0.85,
				"wind pitch drops on air-brake"
			)
			assertTrue(
				PickupJuice.thrusterPitch(1, false) > PickupJuice.thrusterPitch(0, false),
				"thruster pitch tracks speed"
			)
			assertTrue(PickupJuice.sputterActiveAt(15, 100), "sputter at exactly 15% fuel")
			assertTrue(not PickupJuice.sputterActiveAt(16, 100), "no sputter above 15%")
			assertTrue(
				PickupJuice.sputterCoughOn(0) ~= PickupJuice.sputterCoughOn(0.2),
				"cough toggles rhythmically"
			)
			local ac = readSrc("src/client/AudioController.lua")
			contains(ac, "chainPitch", "pentatonic chain pitch wired")
			contains(ac, "pickupChimePattern", "distinct pickup chimes wired")
			contains(ac, "SputterLoop", "sputter cough loop present")
			contains(ac, "playUpdraftWhoosh", "updraft whoosh present")
		end,
	},
	{
		name = "FP4 rows 300/301/305: haptics + sputter double-pulse, debris shrink-out, LOW DEBRIS caps",
		run = function()
			local hg = PickupJuice.hapticFor("glass", false, false)
			local hw = PickupJuice.hapticFor("wood", false, false)
			local hs = PickupJuice.hapticFor("stone", false, false)
			local hc = PickupJuice.hapticFor("stone", true, false)
			assertTrue(
				hg.strength < hw.strength
					and hw.strength < hs.strength
					and hs.strength < hc.strength,
				"haptic weight scales with impact"
			)
			assertEq(PickupJuice.SPUTTER_HAPTIC_PULSES, 2, "sputter double-pulse")
			assertNear(PickupJuice.SPUTTER_HAPTIC_GAP_SECONDS, 0.14, 0.001, "double-pulse gap")
			assertNear(
				PickupJuice.sputterHapticPulse(1).strength,
				0.35,
				0.001,
				"sputter pulse strength"
			)
			assertEq(
				PickupJuice.sputterHapticPulse(1).strength,
				PickupJuice.sputterHapticPulse(2).strength,
				"both sputter pulses match"
			)
			assertNear(PickupJuice.debrisScale(0), 1, 0.001, "debris full size at birth")
			assertNear(
				PickupJuice.debrisScale(1.59),
				1,
				0.001,
				"debris holds size until final 0.4s"
			)
			assertNear(PickupJuice.debrisScale(1.8), 0.5, 0.01, "debris half-shrunk at 1.8s")
			assertNear(PickupJuice.debrisScale(2.0), 0, 0.001, "debris reaches 0 at end of life")
			assertEq(PickupJuice.awakeDebrisCap(true), 75, "LOW DEBRIS caps awake parts at 75")
			assertEq(
				PickupJuice.awakeDebrisCap(false),
				balance.PHYSICS.AWAKE_PART_BUDGET,
				"normal cap is the 150 budget"
			)
			assertEq(PickupJuice.particleCount(40, true), 20, "LOW halves particle counts")
			assertEq(PickupJuice.particleCount(40, false), 40, "normal counts untouched")
			assertEq(PickupJuice.particleCount(7, true), 4, "halving rounds up, never zero")
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "DEBRIS_SHRINK_SECONDS", "shrink-out wired")
			contains(fb, "Vector3.new(0.01, 0.01, 0.01)", "debris shrinks to ~0")
			contains(fb, "awakeDebrisCap", "low-debris cap wired")
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "lowDebrisMode", "per-player low-debris cap wired")
			local fc = readSrc("src/client/FlightController.lua")
			contains(fc, "sputterHapticPulse", "sputter double-pulse wired")
			contains(fc, "setLowDebrisMode", "graphics toggle reaches flight intent")
		end,
	},
	{
		name = "FP4 rows 303/304: ablative nose shimmer + forgiving +20% pickup hitbox",
		run = function()
			for i = 0, 12 do
				local tr = PickupJuice.ablativeShimmerTransparency(i * 0.31)
				assertTrue(tr >= 0.5 and tr <= 0.74, "shimmer transparency stays subtle")
			end
			assertNear(PickupJuice.pickupCatchRadius(10), 12, 0.001, "+20% catch radius")
			assertNear(PickupJuice.pickupCatchRadius(10.5), 12.6, 0.001, "base magnet +20%")
			assertNear(PickupJuice.PICKUP_HITBOX_MARGIN, 1.20, 0.001, "margin constant is +20%")
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "ablativeShimmerTransparency", "nose shimmer driven by Juice")
			contains(rv, "ablativeReady == true", "shimmer only while ablative is charged")
			local rc = readSrc("src/shared/RunCore.lua")
			contains(rc, "pickupCatchRadius", "server collection uses the +20% margin")
		end,
	},
}
