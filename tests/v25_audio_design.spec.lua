--!nonstrict
--[[
	FP5 Slice 12 spec (items 276-300): adaptive music stems, -4dB ducking,
	Doppler whoosh-bys, two-layer impacts, pitch jitter, pentatonic chain
	chimes, chain power-down, air-brake/capacitor cues, gate stingers,
	launch ignition, UI micro-sounds, the low-hull alarm, the rhythmic
	sputter, SoundGroups + compressor, spatial rolloff, the frenzy fanfare,
	the Haptic Language + toggle, magnet zips, updraft loops, ricochet
	clangs, the crash beat, the Esc-menu duck and the SoundId audit.
]]

local fs = require("@lune/fs")

local AudioDesign = require("../src/shared/AudioDesign")
local balance = require("../src/shared/balance")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

local function T(c, m)
	if not c then
		error(m or "assert failed")
	end
end
local function E(g, w, m)
	if g ~= w then
		error(string.format("%s (got %s want %s)", m or "mismatch", tostring(g), tostring(w)))
	end
end
local function N(g, w, m)
	if math.abs(g - w) > 0.001 then
		error(string.format("%s (got %s want %s)", m or "mismatch", tostring(g), tostring(w)))
	end
end
local function C(text, needle, m)
	T(string.find(text, needle, 1, true) ~= nil, m or ("missing " .. needle))
end
local function S(p)
	return fs.readFile(p)
end

return {
	{
		name = "FP5 276/277: adaptive stems and -4dB duck",
		run = function()
			local hub =
				AudioDesign.musicStemVolumes({ inFlight = false, chainMult = 5, distance = 5000 })
			T(hub.layer1 > 0, "hub groove plays")
			E(hub.layer2, 0, "hub has no drums layer")
			E(hub.layer3, 0, "hub has no synth layer")
			local early = AudioDesign.musicStemVolumes({
				inFlight = true,
				chainMult = 1,
				distance = 100,
			})
			T(early.layer1 > 0, "early flight groove plays")
			E(early.layer2, 0, "Suburbia opener stays groove only")
			E(early.layer3, 0, "no synth at 1x")
			local chain3 = AudioDesign.musicStemVolumes({
				inFlight = true,
				chainMult = 3,
				distance = 100,
			})
			T(chain3.layer2 > 0, "3x chain raises the drums layer")
			local band2 = AudioDesign.musicStemVolumes({
				inFlight = true,
				chainMult = 1,
				distance = 1200,
			})
			T(band2.layer2 > 0, "Band 2 distance raises the drums layer")
			local chain5 = AudioDesign.musicStemVolumes({
				inFlight = true,
				chainMult = 5,
				distance = 100,
			})
			T(chain5.layer3 > 0, "5x chain kicks the synth layer")
			local raceEnd = AudioDesign.musicStemVolumes({
				inFlight = true,
				chainMult = 1,
				distance = 100,
				raceSecondsLeft = 15,
			})
			T(raceEnd.layer3 > 0, "final 15s of a race kicks the synth layer")
			local raceEarly = AudioDesign.musicStemVolumes({
				inFlight = true,
				chainMult = 1,
				distance = 100,
				raceSecondsLeft = 30,
			})
			E(raceEarly.layer3, 0, "no synth layer at 30s left")
			N(AudioDesign.duckFactor(10, 9.5), 10 ^ (-4 / 20), "duck is exactly -4 dB")
			E(AudioDesign.duckFactor(10, 10), 1, "duck ends at 0.3s")
			E(AudioDesign.duckFactor(0, 5), 1, "no duck without a blast")
			N(AudioDesign.duckUntilFor(5, true), 5.3, "massive blast ducks 0.3s")
			E(AudioDesign.duckUntilFor(5, false), 0, "small hits never duck")
			local ac = S("src/client/AudioController.lua")
			C(ac, "ArcadeBGM_Layer1Groove", "stem 1 sound exists")
			C(ac, "ArcadeBGM_Layer2Drums", "stem 2 sound exists")
			C(ac, "ArcadeBGM_Layer3Synth", "stem 3 sound exists")
			C(ac, "duckUntilFor", "massive blasts arm the duck")
		end,
	},
	{
		name = "FP5 278/279/280: doppler eligibility, sub thump, pitch jitter, live RunCore events",
		run = function()
			T(AudioDesign.dopplerEligible(120, 10, true, false), "downtown tower skim whooshes")
			T(AudioDesign.dopplerEligible(160, 14, false, true), "bridge skim whooshes")
			T(not AudioDesign.dopplerEligible(119, 4, true, false), "below 120 silent")
			T(not AudioDesign.dopplerEligible(160, 20, true, false), "far skim silent")
			T(not AudioDesign.dopplerEligible(160, 4, false, false), "plain skim silent")
			local sweep = AudioDesign.dopplerPitchSweep(130)
			T(sweep.startsAt > sweep.endsAt, "doppler pitch falls passing by")
			T(
				AudioDesign.subThumpVolume("stone", 300) > AudioDesign.subThumpVolume("stone", 30),
				"sub thump scales with impulse"
			)
			T(
				AudioDesign.subThumpVolume("stone", 300) > AudioDesign.subThumpVolume("glass", 300),
				"stone thump outweighs glass"
			)
			N(AudioDesign.pitchJitter(0), 0.92, "jitter floor 0.92")
			N(AudioDesign.pitchJitter(0.5), 1.0, "jitter centre 1.0")
			N(AudioDesign.pitchJitter(1), 1.08, "jitter ceiling 1.08")
			N(AudioDesign.pitchJitter(9), 1.08, "jitter clamps high")
			N(AudioDesign.pitchJitter(-2), 0.92, "jitter clamps low")
			-- Live: a fresh run carries the authoritative impulse on outcomes.
			local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			local firstSeg, firstPart = nil, nil
			for segIdx = 1, 10 do
				RunCore.ensureSegmentsAhead(run, segIdx, 2)
				local rt = run.runtimes[segIdx]
				if rt ~= nil and #rt.partOrder > 0 then
					firstSeg, firstPart = segIdx, rt.partOrder[1]
					break
				end
			end
			T(firstSeg ~= nil, "generator produced a first segment")
			local outcome = RunCore.reportImpact(run, firstSeg, firstPart, 45, nil)
			T(outcome ~= nil, "impact resolves")
			T(outcome.impulse ~= nil and outcome.impulse > 0, "outcome carries impulse")
			-- Live: 130 m/s beside a tall downtown tower fires the whoosh.
			local found = false
			for segIdx = 1, 40 do
				RunCore.ensureSegmentsAhead(run, segIdx, 2)
				local rt = run.runtimes[segIdx]
				if rt ~= nil and rt.themeId == "downtown" then
					for _, pid in rt.partOrder do
						local ps = run.runtimes[segIdx].parts[pid]
						if ps ~= nil and not ps.broken and ps.spec.size[2] >= 18 then
							run.distance = (segIdx - 1) * 68 + 10
							run.pos = {
								ps.spec.position[1]
									+ ps.spec.size[1] * 0.5
									+ balance.FLIGHT.ROCKET_RADIUS
									+ 6,
								ps.spec.position[2],
								ps.spec.position[3],
							}
							run.speed = 130
							run.vel = { 0, 0, -130 }
							RunCore.step(
								run,
								0.01,
								{ steerX = 0, steerY = 0, throttle = 1, airBrake = false }
							)
							if run.stepEvents.dopplerWhoosh ~= nil then
								found = true
							end
							break
						end
					end
				end
				if found then
					break
				end
			end
			T(found, "130 m/s downtown skim fires dopplerWhoosh live")
			local gs = S("src/server/GameServer.lua")
			C(gs, "DopplerWhoosh", "server forwards the whoosh event")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "playDopplerWhoosh", "client plays the whoosh")
			C(cb, "out.impulse", "client feeds impulse to the sub layer")
		end,
	},
	{
		name = "FP5 281/282/283/284: chain chime ladder, power-down, brake hiss, capacitor ready",
		run = function()
			local pitches = {}
			for mult = 1, 5 do
				local pat = AudioDesign.chainChimePattern(mult)
				T(#pat >= 1, "chime exists at " .. tostring(mult) .. "x")
				pitches[mult] = pat[1].pitch
			end
			for mult = 2, 5 do
				T(pitches[mult] > pitches[mult - 1], "pentatonic ladder ascends")
			end
			E(#AudioDesign.chainChimePattern(5), 3, "5x peaks with a bright chord")
			local drop = AudioDesign.chainDropPattern()
			T(
				drop[1].pitch > drop[2].pitch and drop[2].pitch > drop[3].pitch,
				"power-down tone descends"
			)
			T(#AudioDesign.airBrakeHissPattern() >= 2, "hiss plus wind-down layers")
			T(#AudioDesign.steamVentPattern() >= 1, "steam vent beep exists")
			T(AudioDesign.capacitorReadyCrossed(0.8, 1), "cap refilled to 100% chimes")
			T(not AudioDesign.capacitorReadyCrossed(1, 1), "full cap staying full stays silent")
			T(not AudioDesign.capacitorReadyCrossed(0.4, 0.9), "partial recharge stays silent")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "playChainPowerDown", "chain drop plays power-down")
			C(cb, "playAirBrakeHiss", "brake engage plays hiss")
			C(cb, "playSteamVentBeep", "overheat plays steam beep")
			C(cb, "playCapacitorReady", "capacitor full plays click-chime")
			local ac = S("src/client/AudioController.lua")
			C(ac, "chainChimePattern", "pentatonic ladder wired in audio")
		end,
	},
	{
		name = "FP5 285/286/287: gate stinger, launch ignition, UI micro-sounds",
		run = function()
			local strong = AudioDesign.gateStingerPattern(true)
			local soft = AudioDesign.gateStingerPattern(false)
			T(strong[1].volume > soft[1].volume, "record gates ring louder")
			T(#strong >= 3, "brass stinger has three strikes")
			local launch = AudioDesign.launchIgnitionPattern()
			T(#launch >= 4, "roar plus clamps releasing")
			T(launch[#launch].delaySeconds > launch[1].delaySeconds, "clamps release after roar")
			T(#AudioDesign.tabClickPattern() == 1, "tab click is a single light tick")
			T(#AudioDesign.boltOnPattern() >= 3, "bolt-on is a pneumatic sequence")
			N(AudioDesign.cascadePitch(0), 1.2, "cascade starts low")
			T(AudioDesign.cascadePitch(10) > AudioDesign.cascadePitch(2), "cascade climbs")
			T(#AudioDesign.tierUnlockChordPattern() >= 3, "tier chord stacks notes")
			local shop = S("src/client/ui/ShopSurface.lua")
			C(shop, "onTierUnlock", "garage fires on tier crossing")
			C(shop, "onTabSwitch", "garage tabs click")
			local hud = S("src/client/HudController.lua")
			C(hud, "playTierUnlockChord", "hud plays the tier chord")
			C(hud, "playTabClick", "hud plays the tab click")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "playLaunchIgnition", "run start plays ignition roar")
			C(cb, "playBoltOn", "garage purchases bolt on pneumatically")
			C(cb, "playRubbleCascadeTick", "count-up cascades coins")
		end,
	},
	{
		name = "FP5 288/289: low-hull alarm crossing and rhythmic sputter",
		run = function()
			T(AudioDesign.lowHullCrossed(0.4, 0.24), "crossing below 25% fires")
			T(not AudioDesign.lowHullCrossed(0.24, 0.1), "already low stays silent")
			T(not AudioDesign.lowHullCrossed(0.2, 0.3), "healing up stays silent")
			T(not AudioDesign.lowHullCrossed(0.9, 0.8), "healthy flight stays silent")
			local alarm = AudioDesign.lowHullAlarmPattern()
			E(#alarm, 2, "double chirp")
			T(alarm[2].delaySeconds > alarm[1].delaySeconds, "chirps are staggered")
			E(AudioDesign.sputterPatternAt(0).label, "cough", "cycle opens with a cough")
			E(AudioDesign.sputterPatternAt(0.24).label, "gap", "breath between coughs")
			E(AudioDesign.sputterPatternAt(0.36).label, "cough", "second cough")
			E(AudioDesign.sputterPatternAt(0.7).label, "sputter", "then the sputter drag")
			T(
				AudioDesign.sputterPatternAt(0).volume > AudioDesign.sputterPatternAt(0.7).volume,
				"coughs bite harder than the drag"
			)
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "playLowHullAlarm", "crossing plays the alarm")
			local ac = S("src/client/AudioController.lua")
			C(ac, "sputterPatternAt", "sputter loop follows the rhythm")
		end,
	},
	{
		name = "FP5 290/291/292: sound groups, compressor, spatial rolloff, frenzy fanfare",
		run = function()
			E(#AudioDesign.SOUND_GROUPS, 4, "four sound groups")
			E(AudioDesign.SOUND_GROUPS[1], "Music", "music group first")
			E(AudioDesign.SOUND_GROUPS[2], "SFX", "sfx group")
			E(AudioDesign.SOUND_GROUPS[3], "UI", "ui group")
			E(AudioDesign.SOUND_GROUPS[4], "Ambience", "ambience group")
			local comp = AudioDesign.compressorSettings()
			T(comp.ratio > 1, "compressor actually compresses")
			T(0 > comp.thresholdDb, "compressor threshold sits below 0 dB")
			local pad = AudioDesign.spatialRolloff("padLaunch")
			T(pad.maxDistance > pad.minDistance, "pad rolloff has range")
			local fw = AudioDesign.spatialRolloff("fireworks")
			T(fw.maxDistance > pad.maxDistance, "fireworks carry further than pad launches")
			T(#AudioDesign.frenzyFanfarePattern() >= 3, "frenzy fanfare stacks")
			local ac = S("src/client/AudioController.lua")
			C(ac, "CompressorSoundEffect", "master compressor built")
			C(ac, "MasterSfxCompressor", "compressor named on the SFX group")
			C(ac, "RollOffMinDistance", "spatial min rolloff set")
			C(ac, "RollOffMaxDistance", "spatial max rolloff set")
			C(ac, "playFrenzyFanfare", "frenzy fanfare wired")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "playFrenzyFanfare", "frenzy callouts play the fanfare")
			C(cb, "playHubPadLaunch", "pad launches play spatial audio")
		end,
	},
	{
		name = "FP5 293/294: haptic language exact values and the settings toggle",
		run = function()
			local glass = AudioDesign.hapticForImpact("glass", false, false)
			N(glass.strength, 0.15, "glass 0.15")
			N(glass.durationSeconds, 0.04, "glass 0.04s")
			local wood = AudioDesign.hapticForImpact("wood", false, false)
			N(wood.strength, 0.45, "wood 0.45")
			N(wood.durationSeconds, 0.08, "wood 0.08s")
			local stone = AudioDesign.hapticForImpact("stone", false, false)
			N(stone.strength, 0.45, "stone 0.45")
			local core = AudioDesign.hapticForImpact("stone", true, false)
			N(core.strength, 0.85, "core blast 0.85")
			N(core.durationSeconds, 0.14, "core blast 0.14s")
			local boom = AudioDesign.hapticForImpact("wood", false, true)
			N(boom.strength, 0.85, "propane blast 0.85")
			local graze = AudioDesign.nearMissGrazePulses()
			E(#graze, 2, "graze is a double tap")
			N(graze[1].strength, 0.2, "graze 0.20")
			N(AudioDesign.sputterHapticPulse().strength, 0.3, "sputter pulse 0.30")
			local fc = S("src/client/FlightController.lua")
			C(fc, "setHapticsEnabled", "flight controller exposes the toggle")
			C(fc, "hapticForImpact", "impacts use the haptic language")
			C(fc, "onNearMissGraze", "graze double-tap wired")
			T(
				string.find(fc, "if not hapticsEnabled then", 1, true) ~= nil,
				"toggle gates every pulse"
			)
			local hud = S("src/client/HudController.lua")
			C(hud, "HAPTICS: ON", "settings shows HAPTICS ON")
			C(hud, "HapticsToggle", "settings haptics row exists")
			local UiLayout = require("../src/shared/UiLayout")
			E(
				UiLayout.SETTINGS_ROW_COUNT,
				9,
				"settings fits all 9 main rows incl ACCESSIBILITY page"
			)
			T(UiLayout.SETTINGS_MODAL_HEIGHT >= 396, "modal grew for the extra row")
		end,
	},
	{
		name = "FP5 295/296/297/298: magnet zip, updraft loop, ricochet clang, crash beat",
		run = function()
			T(#AudioDesign.magnetZipPattern("fuel") >= 2, "fuel cells zip in")
			T(#AudioDesign.magnetZipPattern("shield") >= 2, "shield cells zip in")
			E(#AudioDesign.magnetZipPattern("score"), 0, "score pickups do not zip")
			local zip = AudioDesign.magnetZipPattern("fuel")
			T(zip[2].pitch > zip[1].pitch, "zip sweeps upward")
			T(#AudioDesign.updraftChimePattern() >= 2, "updraft chime sparkles")
			T(#AudioDesign.ricochetClangPattern() >= 2, "clang plus ping")
			local crash = AudioDesign.crashBoomPattern()
			T(#crash >= 4, "boom plus settling rubble")
			T(crash[1].volume > crash[4].volume, "rubble settles quieter")
			local ac = S("src/client/AudioController.lua")
			C(ac, "setUpdraftLoop", "updraft loop player exists")
			C(ac, "playMagnetZip", "magnet zip wired")
			C(ac, "playRicochetClang", "ricochet clang wired")
			C(ac, "playCrashBoom", "crash boom wired")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "playMagnetZip", "pickups zip on snap-in")
			C(cb, "playRicochetClang", "stone/steel banks clang")
			C(cb, "playCrashBoom", "wreck beat booms")
			C(cb, "setUpdraftLoop", "tick drives the updraft loop")
		end,
	},
	{
		name = "FP5 299/300: Esc-menu duck and the SoundId licence audit",
		run = function()
			E(AudioDesign.menuDuckFactor(true), 0, "menu open ducks loops to zero")
			E(AudioDesign.menuDuckFactor(false), 1, "menu closed restores loops")
			local ac = S("src/client/AudioController.lua")
			C(ac, "GuiService.MenuOpened", "menu-open hook connected")
			C(ac, "GuiService.MenuClosed", "menu-close hook connected")
			C(ac, "setMenuOpen", "menu duck setter exists")
			-- Every shipped id parsed out of AudioController must be built-in.
			local ids = {}
			for id in string.gmatch(ac, 'rbxasset://sounds/[^\\"]+') do
				table.insert(ids, id)
			end
			T(#ids >= 8, "shipped sound table parsed")
			local audit = AudioDesign.auditSoundIds(ids)
			T(audit.ok, "every shipped SoundId is a Roblox built-in")
			local bad = AudioDesign.auditSoundIds({ "rbxassetid://123456" })
			T(not bad.ok, "user asset ids fail the audit")
			E(bad.violations[1], "rbxassetid://123456", "violator named")
			C(ac, "auditSoundIds", "client audits before preload")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "auditSoundIds", "bootstrap audits the sound table")
		end,
	},
}
