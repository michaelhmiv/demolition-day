--!nonstrict
--[[
	FP5 Slice 13 spec (items 301-325): first-5-seconds FTUE, Run 1 teaching
	choreography, first-run payout floor, upgrade guidance, concise labels,
	left-handed / colorblind / reduce-shake toggles, desktop + gamepad maps,
	tablet caps, safe insets, contrast tiers, settings icons, launch tips,
	the refuel tap guard, Fly Again slot, shop arrow, compact numbers, the
	help diagram, first-run unlocks, text floors, prestige wording, and
	localization readiness.
]]

local fs = require("@lune/fs")

local Ftue = require("../src/shared/FtueAccessibility")
local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local CurrencyFormat = require("../src/shared/CurrencyFormat")
local FlightFeel = require("../src/shared/FlightFeel")
local GarageLayout = require("../src/shared/GarageLayout")
local HubLayout = require("../src/shared/HubLayout")
local Landscape = require("../src/shared/Landscape")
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
local function countOf(text, needle)
	local n = 0
	for _ in string.gmatch(text, needle) do
		n += 1
	end
	return n
end

return {
	{
		name = "FP5 301/303: brand-new spawn prompt, pulse, no popup block, drag ghost",
		run = function()
			T(Ftue.isBrandNewProfile(nil), "nil profile is brand-new")
			T(Ftue.isBrandNewProfile({}), "empty profile is brand-new")
			T(Ftue.isBrandNewProfile({ LifetimeRuns = 0 }), "zero runs is brand-new")
			T(
				not Ftue.isBrandNewProfile({ HasCompletedFirstRun = true }),
				"completed is not brand-new"
			)
			T(not Ftue.isBrandNewProfile({ LifetimeRuns = 3 }), "3 runs is not brand-new")
			E(Ftue.firstLaunchPromptText(true), "LAUNCH YOUR FIRST ROCKET!", "first prompt text")
			E(Ftue.firstLaunchPromptText(false), "LAUNCH!", "returning prompt text")
			T(Ftue.spawnFacingOk(), "spawn faces podium and overlook due north")
			T(Ftue.suppressSpawnPopup(true), "brand-new spawn popup suppressed")
			T(not Ftue.suppressSpawnPopup(false), "returning popup allowed")
			N(Ftue.firstLaunchPulseScale(0), 1, "pulse starts at rest")
			local lo, hi = 99, -99
			for i = 0, 20 do
				local s = Ftue.firstLaunchPulseScale(i * 0.25)
				lo = math.min(lo, s)
				hi = math.max(hi, s)
			end
			T(1.001 >= lo and hi >= 1.001, "pulse oscillates around 1")
			T(Ftue.ghostVisible(true, 0, false), "ghost shows at launch on Run 1")
			T(Ftue.ghostVisible(true, 1.99, false), "ghost still shows at 1.99s")
			T(not Ftue.ghostVisible(true, 2.0, false), "ghost gone at 2s")
			T(not Ftue.ghostVisible(true, 0.5, true), "ghost vanishes on first touch")
			T(not Ftue.ghostVisible(false, 0.5, false), "no ghost after Run 1")
			local off = Ftue.ghostDragOffset(0)
			N(off.x, Ftue.GHOST_RADIUS_PX, "drag ghost starts right")
			N(off.y, 0, "drag ghost starts level")
			local hub = S("src/client/ui/HubSurface.lua")
			C(hub, "firstLaunchPromptText", "hub prompt wired")
			C(hub, "FirstLaunchPulseScale", "hub pulse scale exists")
			C(hub, "Ftue.isBrandNewProfile(profile)", "login popup suppressed for brand-new")
			local rh = S("src/client/ui/RunHudSurface.lua")
			C(rh, "ThumbDragGhost", "ghost icon exists")
			C(rh, "hideThumbGhost() -- FP5 item 303", "ghost hides on first steer touch")
		end,
	},
	{
		name = "FP5 302: teaching choreography zones, live beats, gentle wood cost",
		run = function()
			E(Ftue.teachingBeatAt(0), "glass_arch", "0m is the arch beat")
			E(Ftue.teachingBeatAt(59), "glass_arch", "59m still arch")
			E(Ftue.teachingBeatAt(60), "fuel_right", "60m fuel beat starts")
			E(Ftue.teachingBeatAt(139), "fuel_right", "139m still fuel")
			E(Ftue.teachingBeatAt(140), "wood_frame", "140m wood beat starts")
			E(Ftue.teachingBeatAt(219), "wood_frame", "219m still wood")
			E(Ftue.teachingBeatAt(220), "normal", "220m blends to normal")
			E(Ftue.teachingBeatAt(5000), "normal", "deep flight is normal")
			local plans = {}
			for seg = 1, 4 do
				local plan = CanyonGenerator.generateSegment(4242, seg, true)
				table.insert(plans, plan)
				if 3 >= seg then
					T(plan.isTeaching, "segment " .. seg .. " is teaching")
					T(Landscape.teachingPlanOk(plan), "segment " .. seg .. " plan ok")
				end
			end
			T(not plans[4].isTeaching, "segment 4 is normal")
			E(plans[4].bandId, "band_1_opener", "segment 4 stays Band 1")
			E(plans[4].themeId, "suburbia", "segment 4 stays Suburbia")
			T(Ftue.teachingChoreographyOk(plans), "full choreography validates")
			local stats = TrackSystem.computeStats(TrackSystem.defaultLevels())
			local impulse = stats.massClass * math.max(15, stats.cruiseSpeed) * 0.52
			local frac = Ftue.teachingWoodHullFraction(impulse)
			T(frac > 0, "wood frame costs some hull")
			T(0.10 >= frac, "wood hit stays inside the gentle teaching budget")
			-- Live swept flight: centre-line pilot smashes the arch and
			-- magnet-collects the slightly-right fuel cell.
			local run = RunCore.createRun(10, 777, TrackSystem.defaultLevels(), true, false)
			for _ = 1, 25 do
				RunCore.step(
					run,
					0.05,
					{ steerX = 0, steerY = 0, throttle = 1.0, airBrake = false }
				)
			end
			T(run.glassBroken >= 1, "arch shatters on the natural line")
			T(run.pickupsCollected >= 1, "fuel cell collects via magnet at +7 studs")
		end,
	},
	{
		name = "FP5 304/305: Run 1 floor pays Upgrade #1, guidance stages release on buy",
		run = function()
			E(balance.FTUE.FIRST_RUN_MIN_RUBBLE, 35, "floor equals the Lv1 anchor price")
			E(Ftue.firstRunGuaranteeRubble(6, true), 29, "top-up from 6 to 35")
			E(Ftue.firstRunGuaranteeRubble(80, true), 0, "no top-up when already rich")
			E(Ftue.firstRunGuaranteeRubble(6, false), 0, "no floor after Run 1")
			local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), true, false)
			for _ = 1, 600 do
				if run.ended or run.distance >= 250 then
					break
				end
				RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
			end
			T(run.distance >= 249, "pilot reached the 250m crash point")
			RunCore.endRun(run, "ground")
			local summary = RunCore.settleRun(run, 1.0, false, false)
			T(summary ~= nil, "crash settle resolves")
			T(summary.finalRubble >= 35, "crash at 250m still affords Upgrade #1")
			T(
				type(summary.firstRunGuaranteeRubble) == "number"
					and summary.firstRunGuaranteeRubble > 0,
				"guarantee is itemised on the summary"
			)
			local lv1Cost = TrackSystem.getUpgradeCost("tank_capacity", 0)
			T(lv1Cost ~= nil and summary.finalRubble >= lv1Cost, "payout covers the real Lv1 price")
			E(
				Ftue.firstUpgradeGuideStage({ justEndedFirstRun = true, totalLevels = 0 }),
				"pulse_run_end",
				"stage 1 pulse"
			)
			E(
				Ftue.firstUpgradeGuideStage({ completedFirstRun = true, totalLevels = 0 }),
				"highlight_garage",
				"stage 2 garage"
			)
			E(
				Ftue.firstUpgradeGuideStage({ completedFirstRun = true, totalLevels = 1 }),
				"done",
				"released after first buy"
			)
			E(Ftue.firstUpgradeGuideStage({ totalLevels = 0 }), "none", "no guidance pre-Run-1")
			E(Ftue.GUIDED_FIRST_LINE_ID, "tank_capacity", "guidance targets Engine Lv1")
			E(
				GarageLayout.recommendedLineId(TrackSystem.defaultLevels(), 35, 1),
				"tank_capacity",
				"garage recommends Engine first"
			)
			local shop = S("src/client/ui/ShopSurface.lua")
			C(shop, "firstUpgradeGuideStage", "shop releases guidance after first buy")
			local rend = S("src/client/ui/RunEndSurface.lua")
			C(rend, "TAP TO UPGRADE", "run-end pulse pill on first run")
		end,
	},
	{
		name = "FP5 306/324: concise labels audit and prestige wording",
		run = function()
			local audit = Ftue.auditLabels(Ftue.PRIMARY_LABELS)
			T(
				audit.ok,
				"every primary label is concise (violations: "
					.. table.concat(audit.violations, ",")
					.. ")"
			)
			E(Ftue.wordCount("LAUNCH YOUR FIRST ROCKET!"), 4, "prompt word count")
			T(Ftue.labelOk("FLY AGAIN"), "two-word label ok")
			T(not Ftue.labelOk(""), "empty label rejected")
			T(not Ftue.labelOk("ONE TWO THREE FOUR FIVE SIX SEVEN"), "seven words rejected")
			T(
				string.find(Ftue.prestigeLabel(), "PRESTIGE", 1, true) ~= nil,
				"prestige leads the label"
			)
			T(string.find(Ftue.prestigeLabel(), "+25% RBL", 1, true) ~= nil, "payoff spelled out")
			local ready = HubLayout.condemnButtonLabel(true, 1)
			T(string.find(ready, "PRESTIGE", 1, true) ~= nil, "ready button says PRESTIGE")
			T(string.find(ready, "+25% RBL", 1, true) ~= nil, "ready button shows +25% RBL")
			local locked = HubLayout.condemnButtonLabel(false, 0.43)
			T(string.find(locked, "PRESTIGE", 1, true) ~= nil, "locked button says PRESTIGE")
			T(string.find(locked, "43%", 1, true) ~= nil, "locked button keeps progress")
		end,
	},
	{
		name = "FP5 307/308/309: left-handed sides, colorblind shapes, reduced shake",
		run = function()
			local def = Ftue.controlSides(false)
			E(def.steer, "left", "default steer left")
			E(def.throttle, "right", "default throttle right")
			E(def.brake, "right", "default brake right")
			local lh = Ftue.controlSides(true)
			E(lh.steer, "right", "left-handed steer right")
			E(lh.throttle, "left", "left-handed throttle left")
			E(lh.brake, "left", "left-handed brake left")
			E(Ftue.steerZoneXScale(false), 0, "steer zone starts at left edge")
			E(Ftue.steerZoneXScale(true), 0.5, "steer zone moves to right half")
			T(Ftue.paletteShapesDistinct(false), "normal palettes differ by shape and icon")
			T(Ftue.paletteShapesDistinct(true), "colorblind palettes differ by shape and icon")
			local fuelNormal = Ftue.pickupPalette("fuel", false)
			local fuelCb = Ftue.pickupPalette("fuel", true)
			T(
				fuelCb.mainRgb[1] ~= fuelNormal.mainRgb[1]
					or fuelCb.mainRgb[2] ~= fuelNormal.mainRgb[2],
				"colorblind fuel palette actually swaps"
			)
			E(fuelCb.icon, "⛽", "fuel keeps its gas icon")
			E(Ftue.pickupPalette("shield", true).icon, "🛡", "shield keeps its shield icon")
			T(Ftue.pickupPalette("explosive", true).stripes, "explosives wear hazard stripes")
			E(
				Ftue.pickupPalette("explosive", false).icon,
				"🔥",
				"explosives carry the flame icon"
			)
			N(Ftue.shakeScale(true), 0.25, "reduced shake is 25 percent")
			N(Ftue.shakeScale(false), 1, "full shake by default")
			T(not Ftue.flashesEnabled(true), "flashes off when reduced")
			T(Ftue.flashesEnabled(false), "flashes on by default")
			local hud = S("src/client/HudController.lua")
			C(hud, "LeftHandedToggle", "settings left-handed toggle exists")
			C(hud, "ColorblindToggle", "settings colorblind toggle exists")
			C(hud, "ReduceShakeToggle", "settings reduce-shake toggle exists")
			C(hud, "setLeftHandedMode", "hud drives the surface swap")
			C(hud, "setColorblindSafeMode", "hud drives the palette swap")
			C(hud, "setReduceShakeEnabled", "hud drives shake scaling")
			C(hud, "setReduceFlashes", "hud drives flash suppression")
			local rh = S("src/client/ui/RunHudSurface.lua")
			C(rh, "Ftue.steerZoneXScale", "steer zone follows the toggle")
			C(rh, "setReduceFlashes", "surface exposes flash suppression")
			local fc = S("src/client/FlightController.lua")
			C(fc, "Ftue.shakeScale", "flight camera scales shake")
			local ec = S("src/client/EffectsController.lua")
			C(ec, "Ftue.pickupPalette", "world pickups recolor by kind")
			C(ec, "LightPillarBeacon", "beacons recolor with the body")
		end,
	},
	{
		name = "FP5 310/311: desktop keys and gamepad sticks, triggers, buttons, nav",
		run = function()
			E(FlightFeel.inputActionForKey("A"), "steer_left", "A steers left")
			E(FlightFeel.inputActionForKey("D"), "steer_right", "D steers right")
			E(FlightFeel.inputActionForKey("W"), "steer_up", "W steers up")
			E(FlightFeel.inputActionForKey("S"), "steer_down", "S steers down")
			E(FlightFeel.inputActionForKey("Left"), "steer_left", "Left arrow steers")
			E(FlightFeel.inputActionForKey("Up"), "steer_up", "Up arrow steers")
			E(FlightFeel.inputActionForKey("Space"), "throttle", "Space throttles")
			E(FlightFeel.inputActionForKey("ButtonR2"), "throttle", "RT throttles")
			E(FlightFeel.inputActionForKey("LeftShift"), "air_brake", "Shift brakes")
			E(FlightFeel.inputActionForKey("RightShift"), "air_brake", "Right Shift brakes")
			E(FlightFeel.inputActionForKey("ButtonL2"), "air_brake", "LT brakes")
			E(FlightFeel.inputActionForKey("Thumbstick1"), "stick", "left stick steers")
			E(Ftue.bindingFor("desktop", "fly_again"), "R", "desktop Fly Again is R")
			E(Ftue.bindingFor("desktop", "garage"), "G", "desktop Garage is G")
			E(Ftue.bindingFor("desktop", "close_modal"), "Tab / Esc / B", "Tab closes modals")
			E(Ftue.bindingFor("gamepad", "fly_again"), "A", "gamepad Fly Again is A")
			E(Ftue.bindingFor("gamepad", "back"), "B", "gamepad Back is B")
			E(Ftue.bindingFor("gamepad", "throttle"), "RT", "gamepad throttle is RT")
			E(Ftue.gamepadNavTarget("garage"), "Tab_engine", "garage nav target")
			E(Ftue.gamepadNavTarget("hub"), "LaunchButton", "hub nav target")
			E(Ftue.gamepadNavTarget("run_end"), "FlyAgainButton", "run-end nav target")
			local hud = S("src/client/HudController.lua")
			C(hud, "DemolitionFlyAgainKey", "R and A fly again binding")
			C(hud, "Enum.KeyCode.R", "R key bound")
			C(hud, "Enum.KeyCode.ButtonA", "gamepad A bound")
			C(hud, "DemolitionGarageKey", "G garage binding")
			C(hud, "Enum.KeyCode.Tab", "Tab bound")
			C(hud, "Enum.KeyCode.ButtonB", "B back bound")
			local rh = S("src/client/ui/RunHudSurface.lua")
			T(countOf(rh, "MouseButton2") >= 2, "right-click brakes on desktop")
			local rend = S("src/client/ui/RunEndSurface.lua")
			C(rend, "flyAgain = function", "run-end exposes programmatic Fly Again")
			C(rend, "doFlyAgain", "button, key, and pad share one path")
			local hub = S("src/client/ui/HubSurface.lua")
			C(hub, "GuiService.SelectedObject = launchBtn", "hub gamepad lands on Launch")
			C(hub, "GuiService.SelectedObject = closeDrawerBtn", "drawer gamepad lands on Close")
			local shop = S("src/client/ui/ShopSurface.lua")
			C(shop, "GuiService.SelectedObject = tabButtons", "garage gamepad lands on a tab")
		end,
	},
	{
		name = "FP5 312/313/314/323: tablet caps, safe insets, contrast, text floors",
		run = function()
			local tw, th = Ftue.cappedButtonSize("throttle", 999, 999)
			E(tw, 152, "throttle width capped")
			E(th, 74, "throttle height capped")
			local bw, bh = Ftue.cappedButtonSize("air_brake", 999, 999)
			E(bw, 152, "brake width capped")
			E(bh, 64, "brake height capped")
			local sw, sh = Ftue.cappedButtonSize("steer_stick", 999, 999)
			E(sw, 120, "stick width capped")
			E(sh, 120, "stick height capped")
			E(Ftue.screenInsetsFor("gameplay_hud"), "CoreUISafeInsets", "gameplay HUD safe insets")
			E(Ftue.screenInsetsFor("blur_backdrop"), "None", "blur backdrops stay full bleed")
			N(Ftue.contrastRatio({ 0, 0, 0 }, { 255, 255, 255 }), 21, "black on white is 21 to 1")
			T(Ftue.contrastTierOk(4.5, false), "4.5 passes small text")
			T(not Ftue.contrastTierOk(4.4, false), "4.4 fails small text")
			T(Ftue.contrastTierOk(3.0, true), "3.0 passes large bold")
			T(Ftue.allSmallContrastOk(), "every audited small-text pair clears 4.5 to 1")
			T(Ftue.textSizeOk("hud_primary", 18), "18px primary HUD ok")
			T(not Ftue.textSizeOk("hud_primary", 17), "17px primary HUD too small")
			T(Ftue.textSizeOk("body", 14), "14px body ok")
			T(not Ftue.textSizeOk("body", 13), "13px body too small")
			local hud = S("src/client/HudController.lua")
			C(hud, "CoreUISafeInsets", "HUD screen gui declares safe insets")
			C(hud, "IgnoreGuiInset = false", "safe insets actually engaged")
			local rh = S("src/client/ui/RunHudSurface.lua")
			T(countOf(rh, "UISizeConstraint") >= 3, "tablet caps on stick, throttle, brake")
			C(rh, "fuelPctLabel.TextSize = 18", "fuel value at the 18px floor")
			C(rh, "hullPctLabel.TextSize = 18", "hull value at the 18px floor")
		end,
	},
	{
		name = "FP5 315/316/317: settings icons, launch tips, refuel tap guard",
		run = function()
			local names = {
				"MusicToggle",
				"SfxToggle",
				"InvertYToggle",
				"GraphicsQualityToggle",
				"SensitivityToggle",
				"MinimalHudToggle",
				"HapticsToggle",
				"LeftHandedToggle",
				"ColorblindToggle",
				"ReduceShakeToggle",
			}
			local seen: { [string]: boolean } = {}
			for _, name in names do
				local icon = Ftue.settingsIcon(name)
				T(icon ~= "" and icon ~= "•", name .. " has a real glyph")
				T(not seen[icon], name .. " glyph is unique")
				seen[icon] = true
			end
			E(
				Ftue.settingsToggleText("MusicToggle", "MUSIC", true),
				"♪ MUSIC: ON",
				"toggle text carries icon"
			)
			T(
				string.find(Ftue.launchTip(1), "Air-Brake", 1, true) ~= nil,
				"first tip teaches braking"
			)
			T(
				string.find(Ftue.launchTip(2), "Fuel Tankers", 1, true) ~= nil,
				"second tip teaches tankers"
			)
			T(
				string.find(Ftue.launchTip(3), "Updrafts", 1, true) ~= nil,
				"third tip teaches updrafts"
			)
			E(Ftue.launchTip(1), Ftue.launchTip(1 + #Ftue.LAUNCH_TIPS), "tips wrap around")
			T(Ftue.launchTip(1) ~= Ftue.launchTip(2), "tips rotate per launch")
			T(not Ftue.refuelTapAllowed(0), "tap at 0s blocked")
			T(not Ftue.refuelTapAllowed(0.49), "tap at 0.49s blocked")
			T(Ftue.refuelTapAllowed(0.5), "tap at 0.5s allowed")
			T(Ftue.refuelTapAllowed(2), "later taps allowed")
			local hud = S("src/client/HudController.lua")
			C(hud, "Ftue.settingsIcon(name)", "every settings row gets its glyph")
			local rh = S("src/client/ui/RunHudSurface.lua")
			C(rh, "LaunchTipLabel", "launch tip label exists")
			C(rh, "Ftue.launchTip(launchTipCounter)", "tips rotate on the launch beat")
			local rend = S("src/client/ui/RunEndSurface.lua")
			T(countOf(rend, "refuelTapAllowed") >= 2, "SKIP and CONTINUE both guarded")
		end,
	},
	{
		name = "FP5 318/319/320: Fly Again slot, daily arrow, compact numbers",
		run = function()
			local slot = Ftue.flyAgainSlot()
			E(slot.colorKind, "green", "Fly Again is green")
			T(slot.xScale > 0.5, "Fly Again sits on the right half")
			E(slot.xScale, Ftue.FLY_AGAIN_X_SCALE, "slot matches the shared constant")
			E(Ftue.hubUpgradesSlot().xScale, 0, "Hub/Upgrades takes the left slot")
			T(Ftue.shopArrowVisible(true), "arrow when daily reward is ready")
			T(not Ftue.shopArrowVisible(false), "no arrow when nothing is free")
			E(CurrencyFormat.formatCompactNumber(999), "999", "small numbers stay plain")
			E(CurrencyFormat.formatCompactNumber(1250), "1,250", "thousands use commas")
			E(CurrencyFormat.formatCompactNumber(14500), "14.5K", "ten-thousands compact to K")
			E(CurrencyFormat.formatCompactNumber(10000), "10K", "round K trims the decimal")
			E(CurrencyFormat.formatCompactNumber(1200000), "1.2M", "millions compact to M")
			E(CurrencyFormat.formatCompactNumber(-14500), "-14.5K", "negatives keep their sign")
			E(CurrencyFormat.formatCompactNumber(2500000000), "2.5B", "billions compact to B")
			E(CurrencyFormat.formatNumber(37809), "37,809", "comma format unchanged")
			local rend = S("src/client/ui/RunEndSurface.lua")
			C(rend, "Ftue.FLY_AGAIN_X_SCALE", "run-end Fly Again uses the right slot")
			C(rend, "C.GREEN", "run-end Fly Again stays green")
			local hub = S("src/client/ui/HubSurface.lua")
			C(hub, "Ftue.SHOP_ARROW_TEXT", "shop carries the arrow glyph")
			C(hub, "Ftue.shopArrowVisible", "shop arrow gated by the pure rule")
			local rh = S("src/client/ui/RunHudSurface.lua")
			C(rh, "formatCompactNumber", "score pill uses compact numbers")
		end,
	},
	{
		name = "FP5 321/322/325: help diagram, first-run unlocks, localization readiness",
		run = function()
			local diagram = Ftue.controlsDiagram()
			E(#diagram, 3, "three platforms on the diagram")
			E(diagram[1].platform, "MOBILE", "mobile section first")
			E(diagram[2].platform, "PC", "pc section second")
			E(diagram[3].platform, "CONTROLLER", "controller section third")
			for _, section in diagram do
				T(#section.lines >= 3, section.platform .. " lists at least 3 bindings")
			end
			local joined = table.concat(diagram[2].lines, " | ")
			T(string.find(joined, "WASD", 1, true) ~= nil, "pc section shows WASD")
			T(string.find(joined, "Space", 1, true) ~= nil, "pc section shows Space")
			local padJoined = table.concat(diagram[3].lines, " | ")
			T(string.find(padJoined, "Left Stick", 1, true) ~= nil, "pad section shows Left Stick")
			T(string.find(padJoined, "RT", 1, true) ~= nil, "pad section shows RT")
			T(not Ftue.modeUnlocked(nil), "unknown profile stays locked")
			T(not Ftue.modeUnlocked({}), "fresh profile locked")
			T(not Ftue.modeUnlocked({ HasCompletedFirstRun = false }), "Run 1 not done yet")
			T(Ftue.modeUnlocked({ HasCompletedFirstRun = true }), "Run 1 done unlocks modes")
			E(Ftue.FIRST_RUN_UNLOCK_TOOLTIP, "Complete 1 run to unlock!", "gentle tooltip text")
			T(not Ftue.autoLocalizeFor("Pct"), "percent counters stay unlocalized")
			T(not Ftue.autoLocalizeFor("Value"), "score counter stays unlocalized")
			T(not Ftue.autoLocalizeFor("DistanceCounter"), "distance stays unlocalized")
			T(Ftue.autoLocalizeFor("Title"), "static titles localize")
			T(Ftue.autoLocalizeFor("LaunchTipLabel"), "static tips localize")
			local hud = S("src/client/HudController.lua")
			C(hud, "FIRST_RUN_UNLOCK_TOOLTIP", "hud gates CotD and races for brand-new pilots")
			C(hud, "SettingsHelpPage", "help page exists inside Settings")
			C(hud, "controlsDiagram", "help diagram renders from Ftue data")
			C(hud, "applyLocalizationReadiness", "hud applies localization readiness")
			local theme = S("src/client/ui/UiTheme.lua")
			C(theme, "applyLocalizationReadiness", "theme walks labels for AutoLocalize")
			C(theme, "autoLocalizeFor", "theme asks Ftue per label name")
		end,
	},
}
