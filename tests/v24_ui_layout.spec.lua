--!nonstrict
--[[
	FP4 Section 4 spec (rows 91-125): UI bugs, overlaps & layout.

	Drives the pure UiLayout rules the real client surfaces lay out with
	(RunHudSurface, HubSurface, ShopSurface, RunEndSurface, HudController,
	EffectsController, FlightController), plus the GameCore flight-tick
	fields those surfaces consume (frenzy timer row 119, fuel-arrow gating
	row 122). Client-only wiring that cannot run in Lune (AudioController
	SFX state, TweenService press bounce) is asserted via @lune/fs source
	checks on the exact files/strings that wire it.
]]

local fs = require("@lune/fs")

local GameCore = require("../src/shared/GameCore")
local ProfileCore = require("../src/server/Data/ProfileCore")
local UiLayout = require("../src/shared/UiLayout")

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
	if math.abs(got - want) > 1e-9 then
		error(
			string.format("%s (got %s, want %s)", msg or "mismatch", tostring(got), tostring(want))
		)
	end
end

local function readSrc(path)
	return fs.readFile(path)
end

return {
	{
		name = "FP4 rows 91/92: meter delta popups spawn below the bar and float up-and-fade clear of it",
		run = function()
			-- The 38px meter card bottom is the hard floor: the popup lane
			-- (62 -> 40) never crosses it, so +N% FUEL/+N% HULL can no
			-- longer smear over the bar frame.
			assertEq(UiLayout.METER_CARD_HEIGHT_PX, 38, "meter card height")
			assertTrue(
				UiLayout.DELTA_POPUP_END_OFFSET > UiLayout.METER_CARD_HEIGHT_PX,
				"delta popup end offset must stay below the meter card"
			)
			assertTrue(
				UiLayout.DELTA_POPUP_START_OFFSET > UiLayout.DELTA_POPUP_END_OFFSET,
				"delta popup must float upward"
			)
			local startOff = UiLayout.deltaPopupOffset(0, 0.75)
			local midOff = UiLayout.deltaPopupOffset(0.375, 0.75)
			local endOff = UiLayout.deltaPopupOffset(0.75, 0.75)
			assertEq(startOff, UiLayout.DELTA_POPUP_START_OFFSET, "popup starts below the bar")
			assertEq(endOff, UiLayout.DELTA_POPUP_END_OFFSET, "popup ends below the bar")
			assertTrue(midOff < startOff and midOff > endOff, "popup floats up monotonically")
			assertEq(UiLayout.deltaPopupTextTransparency(0, 0.75), 0, "popup starts opaque")
			assertEq(UiLayout.deltaPopupTextTransparency(0.75, 0.75), 1, "popup fully faded at end")
			assertTrue(
				UiLayout.deltaPopupTextTransparency(0.6, 0.75) > 0,
				"popup fades during the float"
			)
			-- NaN / bad duration fall back to the safe start of the lane.
			assertEq(
				UiLayout.deltaPopupOffset(0 / 0, 0.75),
				UiLayout.DELTA_POPUP_START_OFFSET,
				"NaN elapsed parks the popup at the lane start"
			)
			assertEq(
				UiLayout.deltaPopupOffset(0, 0),
				UiLayout.DELTA_POPUP_START_OFFSET,
				"zero duration uses the default float"
			)
		end,
	},
	{
		name = "FP4 rows 97/98/99: one non-overlapping notification lane below Fuel/Hull/Score, frenzy pill clear",
		run = function()
			assertEq(UiLayout.TOAST_MAX_WIDTH_SCALE, 0.42, "toast capped at ~42% of screen width")
			assertEq(UiLayout.laneOffset("contract"), 92, "contract lane offset")
			assertEq(UiLayout.laneOffset("theme"), 134, "theme lane offset")
			assertEq(UiLayout.laneOffset("milestone"), 134, "milestone shares the theme lane")
			assertEq(UiLayout.laneOffset("sonic"), 168, "sonic lane offset")
			local kinds = { "contract", "theme", "sonic" }
			for i = 1, #kinds do
				for j = i + 1, #kinds do
					local a, b = kinds[i], kinds[j]
					assertTrue(
						not UiLayout.laneSlotsOverlap(
							UiLayout.laneOffset(a),
							UiLayout.laneHeight(a),
							UiLayout.laneOffset(b),
							UiLayout.laneHeight(b)
						),
						a .. " and " .. b .. " lanes must not overlap"
					)
				end
			end
			-- Gaps between stacked lanes are at least LANE_GAP.
			assertTrue(
				UiLayout.LANE_CONTRACT_OFFSET + UiLayout.LANE_CONTRACT_HEIGHT + UiLayout.LANE_GAP
					<= UiLayout.LANE_THEME_OFFSET,
				"contract-to-theme gap"
			)
			assertTrue(
				UiLayout.LANE_THEME_OFFSET + UiLayout.LANE_THEME_HEIGHT + UiLayout.LANE_GAP
					<= UiLayout.LANE_SONIC_OFFSET,
				"theme-to-sonic gap"
			)
			assertTrue(UiLayout.laneSlotsClear(), "whole lane incl. server callout must clear")
			-- Row 98: the contract lane starts BELOW the frenzy mini-pill
			-- (66+20=86) that sits under the Score capsule.
			assertTrue(
				UiLayout.FRENZY_PILL_OFFSET + UiLayout.FRENZY_PILL_HEIGHT + UiLayout.LANE_GAP
					<= UiLayout.LANE_CONTRACT_OFFSET,
				"frenzy pill must clear the contract lane"
			)
			-- Row 99: milestones outrank sonic boosts.
			assertTrue(
				UiLayout.bannerPriority("milestone") > UiLayout.bannerPriority("sonic"),
				"milestone outranks sonic"
			)
			assertTrue(
				UiLayout.bannerPriority("contract") > UiLayout.bannerPriority("theme"),
				"contract outranks theme"
			)
			assertTrue(UiLayout.laneSlotsOverlap(0, 10, 5, 10), "overlap helper detects a hit")
			assertTrue(
				not UiLayout.laneSlotsOverlap(0, 10, 10, 10),
				"touching slots do not overlap"
			)
		end,
	},
	{
		name = "FP4 row 96: Run Complete normal-run content fits one screen on every aspect height",
		run = function()
			assertEq(UiLayout.runEndBodyContentHeight(), 226, "tightened Run Complete body budget")
			assertEq(UiLayout.runEndNormalContentHeight(), 320, "full normal-run content height")
			assertEq(UiLayout.RUN_END.BODY_CHROME_PX, 94, "body chrome = top 40 + CTA stack 54")
			assertEq(
				UiLayout.RUN_END.BODY_TOP
					+ UiLayout.RUN_END.CTA_HEIGHT
					+ UiLayout.RUN_END.CTA_BOTTOM_MARGIN,
				UiLayout.RUN_END.BODY_CHROME_PX,
				"chrome matches the CTA stack the surface lays out"
			)
			assertEq(UiLayout.runEndModalHeight(375), 330, "SE modal height")
			for _, spec in UiLayout.ASPECT_RATIOS do
				assertTrue(
					UiLayout.runEndFits(spec.height),
					"Run Complete must fit without scrolling on " .. spec.name
				)
				-- Body viewport (modal minus chrome) holds the whole body.
				assertTrue(
					UiLayout.runEndBodyContentHeight()
						<= UiLayout.runEndModalHeight(spec.height)
							- UiLayout.RUN_END.BODY_CHROME_PX,
					"body fits the viewport on " .. spec.name
				)
			end
			assertTrue(not UiLayout.runEndFits(300), "tiny heights honestly report no-fit")
			-- The real surface lays out with these constants and resets to
			-- the top stats instead of opening scrolled past them.
			local src = readSrc("src/client/ui/RunEndSurface.lua")
			assertTrue(
				string.find(src, "UiLayout.RUN_END.BODY_CHROME_PX", 1, true) ~= nil,
				"RunEndSurface body frame uses the shared chrome budget"
			)
			assertTrue(
				string.find(src, "bodyScroll.CanvasPosition = Vector2.new(0, 0)", 1, true) ~= nil,
				"RunEndSurface resets CanvasPosition to the top stats"
			)
			assertTrue(
				string.find(src, "UiLayout.RUN_END.STAT_ROWS", 1, true) ~= nil,
				"RunEndSurface stat rows use the shared row budget"
			)
		end,
	},
	{
		name = "FP4 rows 93/94: Cosmetic Shop header pill clears CLOSE; tab bar lays out with padding + text constraints",
		run = function()
			assertEq(UiLayout.shopHeaderTitle(), "COSMETIC SHOP", "shortened shop title")
			assertEq(UiLayout.rotatesPillText(12, 13, 59), "ROTATES: 12:13:59", "rotates pill text")
			assertEq(
				UiLayout.rotatesPillText(25, 99, -1),
				"ROTATES: 23:59:00",
				"rotates pill clamps"
			)
			assertEq(
				UiLayout.SHOP_TAB_COUNT,
				7,
				"seven shop tabs incl. TRAILS & FX and GAME PASSES"
			)
			assertTrue(UiLayout.SHOP_TAB_PADDING_PX > 0, "tab bar has layout padding")
			assertTrue(
				UiLayout.SHOP_TAB_MIN_TEXT_SIZE <= UiLayout.SHOP_TAB_MAX_TEXT_SIZE,
				"tab text size constraint is sane"
			)
			for _, spec in UiLayout.ASPECT_RATIOS do
				assertTrue(
					UiLayout.shopTabsFit(spec.width * 0.78 - 28),
					"tabs keep 44px targets on " .. spec.name
				)
			end
			local src = readSrc("src/client/ui/HubSurface.lua")
			assertTrue(
				string.find(src, "ShopRotatesPill", 1, true) ~= nil,
				"HubSurface renders the dedicated ROTATES pill next to the title"
			)
			assertTrue(
				string.find(src, "UITextSizeConstraint", 1, true) ~= nil,
				"HubSurface tab buttons carry text-size constraints"
			)
		end,
	},
	{
		name = "FP4 rows 100/108: world popups are AlwaysOnTop, off dead-center, clamped in-lane, arcing up",
		run = function()
			assertTrue(UiLayout.COMIC_POPUP_ALWAYS_ON_TOP, "comic popups render AlwaysOnTop")
			local core = UiLayout.popupOffset(1, 0, true)
			local normal = UiLayout.popupOffset(1, 0, false)
			assertTrue(core.scale > normal.scale, "core hits render larger")
			assertTrue(core.x ~= 0, "popups never sit at dead-center x=0")
			assertTrue(
				math.abs(UiLayout.popupOffset(2, -1000, false).x) <= UiLayout.POPUP_LANE_HALF_WIDTH,
				"left-edge hit stays inside the popup lane"
			)
			assertTrue(
				math.abs(UiLayout.popupOffset(3, 1000, true).x) <= UiLayout.POPUP_LANE_HALF_WIDTH,
				"right-edge hit stays inside the popup lane"
			)
			-- Offsets push toward the canyon center, never further out.
			assertTrue(UiLayout.popupOffset(1, -20, false).x > -20, "left hit nudges right")
			assertTrue(UiLayout.popupOffset(1, 20, false).x < 20, "right hit nudges left")
			assertEq(
				UiLayout.comicPopupOffsetX(-10),
				UiLayout.COMIC_POPUP_OFFSET_X,
				"comic nudges to center"
			)
			assertEq(
				UiLayout.comicPopupOffsetX(10),
				-UiLayout.COMIC_POPUP_OFFSET_X,
				"comic nudges to center"
			)
			assertNear(UiLayout.popupArcLift(0), 0, "arc starts at zero lift")
			assertNear(UiLayout.popupArcLift(0.5), 2.0, "arc peaks mid-flight")
			assertNear(UiLayout.popupArcLift(1), 0, "arc settles at the end")
			local fx = readSrc("src/client/EffectsController.lua")
			assertTrue(
				string.find(fx, "AlwaysOnTop = true", 1, true) ~= nil,
				"damage popups render AboveTop so panels cannot bury them"
			)
		end,
	},
	{
		name = "FP4 rows 101-104: hub meter has one home, Rubble pill top-left, 56px nav tiles, spaced launch cluster",
		run = function()
			assertEq(UiLayout.HUB_RUBBLE_PILL_X, 10, "Rubble pill hugs the top-left safe corner")
			assertEq(UiLayout.HUB_RUBBLE_PILL_WIDTH, 148, "Rubble pill width")
			assertEq(UiLayout.HUB_COOP_WIDTH_SCALE, 0.46, "co-op meter pill width scale")
			assertEq(UiLayout.HUB_NAV_TILE_PX, 56, "hub nav tiles are compact 56px squares")
			assertEq(UiLayout.hubNavRailWidth(), 118, "2-column nav rail width")
			assertEq(UiLayout.hubNavRailHeight(), 180, "3-row nav rail height (not full-screen)")
			assertEq(UiLayout.HUB_LAUNCH_CLUSTER_WIDTH, 330, "launch cluster width")
			assertEq(UiLayout.HUB_LAUNCH_CLUSTER_HEIGHT, 146, "launch cluster height")
			for _, spec in UiLayout.ASPECT_RATIOS do
				assertTrue(
					UiLayout.hubNavRailFits(spec.height, UiLayout.TOP_HUD_MIN_INSET),
					"nav rail fits on " .. spec.name
				)
				assertTrue(
					UiLayout.hubLaunchClusterFits(spec.width, spec.height),
					"launch cluster fits on " .. spec.name
				)
			end
			-- Row 101: the 3D coop billboard is gone; HubBuilder keeps only
			-- a no-op for old call sites.
			local hubBuilder = readSrc("src/server/HubBuilder.lua")
			assertTrue(
				string.find(hubBuilder, "CoopDemolitionMeter", 1, true) == nil,
				"no second 3D coop meter sign in HubBuilder"
			)
			local hub = readSrc("src/client/ui/HubSurface.lua")
			assertTrue(
				string.find(hub, "HUB_RUBBLE_PILL_X", 1, true) ~= nil,
				"hub Rubble pill anchored from the shared safe-area constant"
			)
		end,
	},
	{
		name = "FP4 rows 105/106/107: BUILD loadout labels, drag hint docked bottom-right, IGNITION 0.8s fade",
		run = function()
			assertEq(UiLayout.loadoutButtonLabel(1, true), "✓ BUILD 1", "active loadout label")
			assertEq(UiLayout.loadoutButtonLabel(2, false), "BUILD 2", "inactive loadout label")
			assertEq(UiLayout.DRAG_HINT_TEXT, "↻ Drag", "drag hint text")
			assertEq(UiLayout.DRAG_HINT_MARGIN, 6, "drag hint margin from the frame corner")
			assertTrue(
				UiLayout.DRAG_HINT_WIDTH > 0 and UiLayout.DRAG_HINT_HEIGHT > 0,
				"drag hint is a tiny corner chip"
			)
			assertEq(UiLayout.IGNITION_TOTAL_SECONDS, 0.8, "IGNITION fully faded by 0.8s")
			assertEq(UiLayout.ignitionTextTransparency(0), 0, "IGNITION starts solid")
			assertEq(
				UiLayout.ignitionTextTransparency(UiLayout.IGNITION_FADE_START_SECONDS),
				0,
				"IGNITION holds until the fade starts"
			)
			assertTrue(UiLayout.ignitionTextTransparency(0.7) > 0, "IGNITION fades late")
			assertEq(UiLayout.ignitionTextTransparency(0.8), 1, "IGNITION gone at 0.8s")
			assertEq(UiLayout.ignitionTextTransparency(5), 1, "IGNITION never reappears")
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			assertTrue(
				string.find(shop, "loadoutButtonLabel", 1, true) ~= nil,
				"Garage loadout buttons use the shared BUILD labels"
			)
			assertTrue(
				string.find(shop, "DRAG_HINT_MARGIN", 1, true) ~= nil,
				"Garage drag hint docks with the shared margin"
			)
		end,
	},
	{
		name = "FP4 rows 95/109/110: centered dimmed Settings modal pauses solo runs; BACK closes topmost modal",
		run = function()
			assertTrue(UiLayout.settingsPausesRun(false, false), "solo Settings pauses the run")
			assertTrue(
				not UiLayout.settingsPausesRun(true, false),
				"race Settings cannot pause rivals"
			)
			assertTrue(not UiLayout.settingsPausesRun(false, true), "spectating never pauses")
			assertTrue(
				string.find(UiLayout.settingsRaceWarning(true), "RACE LIVE", 1, true) ~= nil,
				"race warning text shown instead of a fake pause"
			)
			assertEq(UiLayout.settingsRaceWarning(false), "", "no warning outside races")
			assertTrue(
				UiLayout.SETTINGS_BACKDROP_TRANSPARENCY > 0
					and UiLayout.SETTINGS_BACKDROP_TRANSPARENCY < 1,
				"settings backdrop dims the street behind"
			)
			-- Modal content (warning 16 + one 8 gap + 7 rows of 38 + 6 gaps
			-- of 8 + 6px top/bottom padding) fits the 356px card.
			local content = 6
				+ UiLayout.SETTINGS_WARNING_HEIGHT
				+ 8
				+ UiLayout.SETTINGS_ROW_COUNT * UiLayout.SETTINGS_ROW_HEIGHT
				+ (UiLayout.SETTINGS_ROW_COUNT - 1) * 8
				+ 6
			assertTrue(
				content <= UiLayout.SETTINGS_MODAL_HEIGHT,
				"settings rows fit the modal card"
			)
			-- BACK priority: frenzy > settings > shop > hub drawer > none.
			assertEq(
				UiLayout.topModalAction({
					frenzyOpen = true,
					settingsOpen = true,
					shopVisible = true,
					hubDrawerOpen = true,
				}),
				"close_frenzy",
				"BACK closes frenzy first"
			)
			assertEq(
				UiLayout.topModalAction({
					frenzyOpen = false,
					settingsOpen = true,
					shopVisible = true,
					hubDrawerOpen = true,
				}),
				"close_settings",
				"BACK closes settings next"
			)
			assertEq(
				UiLayout.topModalAction({
					frenzyOpen = false,
					settingsOpen = false,
					shopVisible = true,
					hubDrawerOpen = true,
				}),
				"close_shop",
				"BACK closes the Garage shop next"
			)
			assertEq(
				UiLayout.topModalAction({
					frenzyOpen = false,
					settingsOpen = false,
					shopVisible = false,
					hubDrawerOpen = true,
				}),
				"close_hub_drawer",
				"BACK closes the hub drawer last"
			)
			assertEq(
				UiLayout.topModalAction({
					frenzyOpen = false,
					settingsOpen = false,
					shopVisible = false,
					hubDrawerOpen = false,
				}),
				"none",
				"BACK with nothing open is a no-op"
			)
			local hud = readSrc("src/client/HudController.lua")
			assertTrue(
				string.find(hud, "DemolitionBackNav", 1, true) ~= nil,
				"HudController binds ESC/ButtonB back navigation"
			)
			assertTrue(
				string.find(hud, "setPausedBySettings", 1, true) ~= nil,
				"solo Settings pauses via FlightController"
			)
		end,
	},
	{
		name = "FP4 rows 111/112: standardized corner/stroke tokens and 0.94 press scale",
		run = function()
			assertEq(UiLayout.BUTTON_CORNER_RADIUS, 12, "standard button corner")
			assertEq(UiLayout.BUTTON_STROKE_THICKNESS, 2, "standard button stroke")
			assertEq(UiLayout.CARD_CORNER_RADIUS, 12, "standard card corner")
			assertEq(UiLayout.CARD_STROKE_THICKNESS, 2, "standard card stroke")
			assertEq(UiLayout.PRESS_SCALE, 0.94, "pressed-state scale tween target")
			assertEq(UiLayout.MIN_TAP_TARGET_PX, 44, "minimum tap target")
			local theme = readSrc("src/client/ui/UiTheme.lua")
			assertTrue(
				string.find(theme, "UiLayout.PRESS_SCALE", 1, true) ~= nil,
				"press bounce tweens to the shared 0.94 scale"
			)
			assertTrue(
				string.find(theme, "UiLayout.BUTTON_CORNER_RADIUS", 1, true) ~= nil,
				"styleButton defaults to the shared corner token"
			)
			assertTrue(
				string.find(theme, "buttonClickHook", 1, true) ~= nil,
				"every press-bounce button fires the click-SFX hook"
			)
		end,
	},
	{
		name = "FP4 rows 113/114/115: throttle gauge charges while held, air-brake active state, ghost steer stick",
		run = function()
			assertNear(UiLayout.throttleGaugeFill(0, 0.2), 0.2, "gauge rests at speed ratio")
			assertTrue(UiLayout.throttleGaugeFill(0.175, 0.2) > 0.2, "gauge charges while held")
			assertNear(
				UiLayout.throttleGaugeFill(0.35, 0.2),
				1,
				"gauge full after the charge window"
			)
			assertNear(UiLayout.throttleGaugeFill(10, 0), 1, "long hold pins the gauge at 100%")
			assertEq(UiLayout.AIR_BRAKE_ACTIVE_COLOR, "cyan", "air-brake held state glows cyan")
			assertTrue(
				UiLayout.STEER_STICK_IDLE_TRANSPARENCY > UiLayout.STEER_STICK_ACTIVE_TRANSPARENCY,
				"stick is semi-transparent only when untouched"
			)
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			assertTrue(
				string.find(hud, "throttleGaugeFill", 1, true) ~= nil,
				"THROTTLE mini-gauge is driven by the charge curve"
			)
			assertTrue(
				string.find(hud, "AirBrakeFlaps", 1, true) ~= nil,
				"AIR-BRAKE animates its flaps while held"
			)
			assertTrue(
				string.find(hud, "STEER_STICK_IDLE_TRANSPARENCY", 1, true) ~= nil,
				"steer stick idles at the shared transparency"
			)
		end,
	},
	{
		name = "FP4 rows 116/117/118: separate SFX toggle, sensitivity levels, minimal HUD hides secondary toasts",
		run = function()
			-- Row 116 wiring: SFX mute is independent of MUSIC in both the
			-- audio engine and the Settings list.
			local audio = readSrc("src/client/AudioController.lua")
			assertTrue(
				string.find(audio, "function AudioController.toggleSfxMute", 1, true) ~= nil,
				"AudioController exposes its own SFX toggle"
			)
			assertTrue(
				string.find(audio, "sfxMuted = false", 1, true) ~= nil,
				"SFX state is separate from the music mute"
			)
			local boot = readSrc("src/client/ClientBootstrap.client.lua")
			assertTrue(
				string.find(boot, "setSfxHook(AudioController.toggleSfxMute)", 1, true) ~= nil,
				"bootstrap wires the SFX hook into HudController"
			)
			local hud = readSrc("src/client/HudController.lua")
			assertTrue(
				string.find(hud, "SfxToggle", 1, true) ~= nil,
				"Settings has its own SFX: ON/OFF row"
			)
			-- Row 117 sensitivity mapping for the thumbstick path.
			assertNear(UiLayout.sensitivityMultiplier("LOW"), 0.7, "LOW sensitivity")
			assertNear(UiLayout.sensitivityMultiplier("MEDIUM"), 1.0, "MEDIUM sensitivity")
			assertNear(UiLayout.sensitivityMultiplier("HIGH"), 1.45, "HIGH sensitivity")
			assertNear(
				UiLayout.sensitivityMultiplier("BOGUS"),
				1.0,
				"unknown level falls back to MEDIUM"
			)
			assertEq(UiLayout.nextSensitivityLevel("LOW"), "MEDIUM", "sensitivity cycles up")
			assertEq(UiLayout.nextSensitivityLevel("MEDIUM"), "HIGH", "sensitivity cycles up")
			assertEq(UiLayout.nextSensitivityLevel("HIGH"), "LOW", "sensitivity wraps to LOW")
			assertEq(UiLayout.sensitivityButtonText("HIGH"), "SENSITIVITY: HIGH", "settings label")
			-- Row 118 minimal HUD: toasts hidden, core cards stay solid.
			assertTrue(UiLayout.minimalHudHidesToasts(), "minimal HUD hides secondary toasts")
			assertTrue(not UiLayout.toastVisibleInMode(true), "toasts suppressed in minimal mode")
			assertTrue(UiLayout.toastVisibleInMode(false), "toasts visible in normal mode")
			assertTrue(
				UiLayout.MINIMAL_HUD_CARD_TRANSPARENCY < UiLayout.NORMAL_HUD_CARD_TRANSPARENCY,
				"Fuel/Hull/Score stay more solid in minimal mode"
			)
		end,
	},
	{
		name = "FP4 rows 119/120/122: frenzy pill timer + chain drain; server tick gates fuel arrows at <=35% fuel",
		run = function()
			assertEq(
				UiLayout.SCORE_CAPSULE_X_SCALE,
				0.58,
				"frenzy pill shares the Score capsule left edge"
			)
			assertEq(
				UiLayout.frenzyPillText(540),
				"⚡ 2x • 9m",
				"frenzy pill shows minutes left"
			)
			assertEq(UiLayout.frenzyPillText(60), "⚡ 2x • 1m", "frenzy pill minute boundary")
			assertEq(
				UiLayout.frenzyPillText(59),
				"⚡ 2x • 59s",
				"frenzy pill shows seconds under a minute"
			)
			assertEq(
				UiLayout.frenzyPillText(0),
				"⚡ 2x FRENZY",
				"frenzy pill without a live timer"
			)
			assertEq(UiLayout.frenzyPillText(-5), "⚡ 2x FRENZY", "negative timer falls back")
			assertEq(UiLayout.frenzyPillText(0 / 0), "⚡ 2x FRENZY", "NaN timer falls back")
			assertNear(UiLayout.chainTimerFillFraction(2.5, 2.5), 1, "chain timer starts full")
			assertNear(
				UiLayout.chainTimerFillFraction(1.25, 2.5),
				0.5,
				"chain timer drains linearly"
			)
			assertNear(UiLayout.chainTimerFillFraction(0, 2.5), 0, "chain timer empties")
			assertNear(UiLayout.chainTimerFillFraction(99, 2.5), 1, "chain timer clamps at full")
			assertNear(
				UiLayout.chainTimerFillFraction(1.25, 0),
				0.5,
				"chain timer defaults to the 2.5s window"
			)
			assertEq(
				UiLayout.CHAIN_TIMER_ANCHOR_X,
				0,
				"chain fill pins its left edge (drains right-to-left)"
			)
			assertEq(UiLayout.chainBadgeMinWidth("5x CHAIN!"), 141, "chain badge hugs its text")
			assertTrue(
				UiLayout.chainBadgeMinWidth("5x CHAIN!") < 0.24 * 667,
				"chain badge is tighter than the old fixed 24% width on SE"
			)
			-- Server side (rows 119/122): a live frenzy sends seconds left
			-- on every tick; the fuel-ahead hint is gated to <=35% fuel.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9201, "LayoutProbe", profile)
			local okStart, _reasonStart, resStart =
				GameCore.handleStartRun(core, 9201, {}, 1000.5, "2026-12-09")
			assertTrue(okStart, "probe run must start")
			core.frenzy.activeUntil = os.time() + 540
			local okTick, _reasonTick, tick = GameCore.handleFlightIntent(core, 9201, {
				runId = resStart.runId,
				steerX = 0,
				steerY = 0,
				throttle = 1,
			}, 0.1, 1000.6)
			assertTrue(okTick, "full-fuel tick must pass")
			assertTrue(tick.frenzyActive == true, "frenzy reported active")
			assertTrue(
				tick.frenzySecondsLeft > 530 and tick.frenzySecondsLeft <= 540,
				"frenzySecondsLeft counts down from the activation"
			)
			assertTrue(tick.nearestFuelAhead == nil, "no fuel arrow hint at full fuel")
			core.sessions[9201].activeRun.fuel = 20
			local okLow, _reasonLow, tickLow = GameCore.handleFlightIntent(core, 9201, {
				runId = resStart.runId,
				steerX = 0,
				steerY = 0,
				throttle = 1,
			}, 0.1, 1000.7)
			assertTrue(okLow, "low-fuel tick must pass")
			assertTrue(
				type(tickLow.nearestFuelAhead) == "table",
				"fuel-ahead hint appears at <=35% fuel for the row-122 arrows"
			)
		end,
	},
	{
		name = "FP4 rows 121/122/123/124: low-meter vignette thresholds, clamped fuel arrows, rival pin, world-tag hiding",
		run = function()
			assertTrue(UiLayout.lowMeterDanger(0.20, 1), "fuel at 20% triggers the vignette")
			assertTrue(UiLayout.lowMeterDanger(1, 0.25), "hull at 25% triggers the vignette")
			assertTrue(UiLayout.lowMeterDanger(0.05, 1), "near-empty fuel triggers the vignette")
			assertTrue(not UiLayout.lowMeterDanger(0.21, 0.26), "both meters healthy: no vignette")
			assertTrue(not UiLayout.lowMeterDanger(0.5, 0.5), "half meters: no vignette")
			local hidden = UiLayout.fuelArrowState(0.5, 100)
			assertTrue(not hidden.visible, "no fuel arrow above 35% fuel")
			local left = UiLayout.fuelArrowState(0.35, -100)
			assertTrue(left.visible and left.side == "left", "fuel left shows the left arrow")
			assertNear(left.xScale, 0.09, "left arrow clamped to the safe zone")
			assertNear(left.yScale, 0.50, "left arrow at mid-screen height")
			local right = UiLayout.fuelArrowState(0.3, 100)
			assertTrue(right.visible and right.side == "right", "fuel right shows the right arrow")
			assertNear(right.xScale, 0.91, "right arrow clamped to the safe zone")
			local ahead = UiLayout.fuelArrowState(0.3, 0)
			assertTrue(ahead.visible and ahead.side == "ahead", "fuel ahead shows the ahead arrow")
			assertNear(ahead.yScale, 0.22, "ahead arrow sits high-center")
			assertEq(UiLayout.rivalPinText("Alex", 240), "▲ @Alex — 240m", "rival pin text")
			assertEq(UiLayout.rivalPinText("", 240), "", "no rival, no pin")
			assertEq(UiLayout.rivalPinText("Alex", 0), "", "dead-level rival, no pin")
			assertEq(UiLayout.rivalPinText("Alex", -5), "", "rival behind, no pin")
			assertTrue(UiLayout.shouldHideWorldTags(true, false), "Run Complete hides world tags")
			assertTrue(UiLayout.shouldHideWorldTags(false, true), "Settings hides world tags")
			assertTrue(not UiLayout.shouldHideWorldTags(false, false), "tags show during flight")
			local hudSrc = readSrc("src/client/ui/RunHudSurface.lua")
			assertTrue(
				string.find(hudSrc, "lowMeterDanger", 1, true) ~= nil,
				"flight HUD drives the vignette from the shared thresholds"
			)
			assertTrue(
				string.find(hudSrc, "fuelArrowState", 1, true) ~= nil,
				"flight HUD draws fuel arrows from the shared clamped state"
			)
		end,
	},
	{
		name = "FP4 row 125: all four mobile aspect ratios pass every layout budget",
		run = function()
			assertEq(#UiLayout.ASPECT_RATIOS, 4, "four aspect ratios under test")
			local names = {}
			for _, spec in UiLayout.ASPECT_RATIOS do
				names[spec.name] = true
				assertTrue(
					UiLayout.topHudRowFits(spec.width),
					"top HUD row + gear fits on " .. spec.name
				)
				assertTrue(
					UiLayout.hubNavRailFits(spec.height, UiLayout.TOP_HUD_MIN_INSET),
					"hub nav rail fits on " .. spec.name
				)
				assertTrue(
					UiLayout.hubLaunchClusterFits(spec.width, spec.height),
					"hub launch cluster fits on " .. spec.name
				)
				assertTrue(UiLayout.runEndFits(spec.height), "Run Complete fits on " .. spec.name)
				assertTrue(
					UiLayout.flightControlsFit(spec.height),
					"flight controls fit on " .. spec.name
				)
				assertTrue(
					UiLayout.shopTabsFit(spec.width * 0.78 - 28),
					"shop tabs keep tap targets on " .. spec.name
				)
				assertTrue(UiLayout.aspectLayoutOk(spec), "combined layout ok on " .. spec.name)
				assertTrue(UiLayout.aspectOk(spec), "alias agrees on " .. spec.name)
			end
			for _, expected in
				{ "iPhone SE 16:9", "iPhone 15 19.5:9", "Samsung S24 20:9", "iPad 4:3" }
			do
				assertTrue(names[expected] == true, "missing aspect ratio " .. expected)
			end
			-- Negative controls: the budgets must be able to fail.
			assertTrue(not UiLayout.topHudRowFits(320), "narrow screens fail the top-row budget")
			assertTrue(not UiLayout.runEndFits(300), "short screens fail the Run Complete budget")
			assertTrue(
				not UiLayout.hubLaunchClusterFits(320, 200),
				"tiny screens fail the launch-cluster budget"
			)
			assertTrue(not UiLayout.shopTabsFit(200), "narrow drawers fail the tab budget")
		end,
	},
	{
		name = "HOTFIX 2026-12-10: hub chrome rects never overlap, center stays clear, coverage bounded",
		run = function()
			-- Michael's launch-day phone screenshot: the fixed hub chrome
			-- blanketed the screen. hubChromeRects is the layout authority
			-- HubSurface positions from; assert its geometry at the sizes
			-- that matter, including his Pixel-class landscape viewport.
			local sizes = {
				{ w = 2048, h = 1152, inset = 0 },
				{ w = 1920, h = 1080, inset = 0 },
				{ w = 932, h = 430, inset = 36 },
				{ w = 844, h = 390, inset = 36 },
				{ w = 740, h = 360, inset = 36 },
				{ w = 430, h = 932, inset = 47 },
				{ w = 390, h = 844, inset = 47 },
			}
			local chromeNames = {
				"rubblePill",
				"divisionPill",
				"vipDailyLbl",
				"quickJoinBtn",
				"leftRail",
				"coopBar",
				"friendRow",
				"ticker",
				"sessionGoal",
				"launchCluster",
			}
			for _, size in sizes do
				local label = string.format("%dx%d", size.w, size.h)
				local rects = UiLayout.hubChromeRects(size.w, size.h, size.inset)
				local shared = rects.sessionGoal == rects.ticker
				for i = 1, #chromeNames do
					for j = i + 1, #chromeNames do
						local a = rects[chromeNames[i]]
						local b = rects[chromeNames[j]]
						if a ~= nil and b ~= nil and a ~= b then
							assertTrue(
								not UiLayout.hubRectsOverlap(a, b),
								string.format(
									"hub chrome overlap %s vs %s on %s",
									chromeNames[i],
									chromeNames[j],
									label
								)
							)
						end
					end
				end
				if shared then
					-- Compact landscape shares one ticker slot by design.
					assertTrue(
						UiLayout.hubIsCompact(size.w, size.h) and not UiLayout.hubIsStacked(size.w),
						"ticker sharing only in compact landscape on " .. label
					)
				end
				assertTrue(
					UiLayout.hubCenterClear(rects, size.w, size.h),
					"hub center region clear on " .. label
				)
				local coverage = UiLayout.hubChromeCoverage(rects, size.w, size.h)
				assertTrue(
					coverage <= 0.35,
					string.format("hub chrome coverage %.3f over budget on %s", coverage, label)
				)
				-- Everything on screen.
				for _, name in chromeNames do
					local r = rects[name]
					assertTrue(
						r.x >= 0 and r.y >= 0 and r.x + r.w <= size.w and r.y + r.h <= size.h,
						"hub chrome " .. name .. " off screen on " .. label
					)
				end
			end
			-- HubSurface must actually consume the authority.
			local hubSource = readSrc("src/client/ui/HubSurface.lua")
			assertTrue(
				string.find(hubSource, "hubChromeRects", 1, true) ~= nil,
				"HubSurface positions chrome from hubChromeRects"
			)
			assertTrue(
				string.find(hubSource, "ViewportSize", 1, true) ~= nil,
				"HubSurface relayouts on viewport changes"
			)
		end,
	},
}
