--!strict
--[[
	UiLayout — pure shared layout rules for Demolition Day v2.4 Fix Pass 4
	Section 4 (rows 91–125: UI bugs & overlaps).

	Zero Roblox service dependencies so the exact same numbers the client
	surfaces lay out with can be asserted in Lune specs (row 125's four
	aspect ratios included) and in the in-engine SelfTest:

	- Rows 91/92: pickup delta labels spawn BELOW their meter bar and float
	  up-and-fade without ever crossing the bar's bottom edge.
	- Rows 97/98/99: one non-overlapping notification lane — contract toast,
	  theme/milestone banner, sonic callout, and the server-callout banner
	  each own a fixed slot below the Fuel/Hull/Score row; milestones
	  outrank sonic boosts.
	- Row 96: the Run Complete normal-run content budget fits one screen.
	- Rows 100/108: world popups are AlwaysOnTop, offset from dead-center
	  toward the canyon centre so they never smear the rocket or a screen
	  edge, with an upward arc.
	- Rows 101–104: hub meter has ONE home (the top HUD pill), the Rubble
	  pill is anchored top-left in the safe area, hub nav is 56x56 tiles,
	  and the bottom-right launch cluster is spaced and fits short screens.
	- Rows 105/106: "✓ BUILD n" loadout labels; the drag hint docks to the
	  bottom-right corner of the Garage viewport.
	- Rows 107/121/122/123: IGNITION! 0.8s fade budget, low-meter danger
	  vignette predicate, clamped fuel-cell arrows, rival distance pin text.
	- Rows 110/111/112/113/116/117/118/119/120: back-nav priority, button
	  corner/stroke tokens, 0.94 press scale, throttle gauge fill curve,
	  SFX/musical split support, sensitivity levels, minimal-HUD toast
	  hiding, frenzy pill timer text, and the chain timer fill fraction.
	- Row 124: world BillboardGuis hide while Run Complete or Settings is up.
	- Row 125: the four mobile aspect ratios proven against these budgets.
]]

local UiLayout = {}

--------------------------------------------------------------------------------
-- Row 111/112: shared button tokens (corner radii, stroke widths, press state)
--------------------------------------------------------------------------------
UiLayout.BUTTON_CORNER_RADIUS = 12
UiLayout.BUTTON_STROKE_THICKNESS = 2
UiLayout.CARD_CORNER_RADIUS = 12
UiLayout.CARD_STROKE_THICKNESS = 2
UiLayout.SMALL_CORNER_RADIUS = 8
UiLayout.PRESS_SCALE = 0.94
UiLayout.MIN_TAP_TARGET_PX = 44

--------------------------------------------------------------------------------
-- Rows 91/92: meter delta popups live BELOW the bar, float up, never cross it
-- (offsets are px below the meter card's top edge; the card is 38px tall, so
-- the end offset sits 2px under the card's bottom edge)
--------------------------------------------------------------------------------
UiLayout.METER_CARD_HEIGHT_PX = 38
UiLayout.DELTA_POPUP_START_OFFSET = 62
UiLayout.DELTA_POPUP_END_OFFSET = 40

local function clamp01(v: number): number
	if v ~= v or v == math.huge then
		return 0
	end
	if v == -math.huge then
		return 0
	end
	return math.clamp(v, 0, 1)
end

-- Ease-out float from START to END (upwards, staying below the bar).
function UiLayout.deltaPopupOffset(elapsed: number, duration: number): number
	local dur = if duration > 0 then duration else 0.75
	local t = clamp01(elapsed / dur)
	local eased = 1 - (1 - t) * (1 - t)
	return UiLayout.DELTA_POPUP_START_OFFSET
		+ (UiLayout.DELTA_POPUP_END_OFFSET - UiLayout.DELTA_POPUP_START_OFFSET) * eased
end

function UiLayout.deltaPopupTextTransparency(elapsed: number, duration: number): number
	local dur = if duration > 0 then duration else 0.75
	local t = clamp01(elapsed / dur)
	-- Holds opaque for the first half, then fades out by the end of the float.
	return clamp01((t - 0.5) * 2)
end

--------------------------------------------------------------------------------
-- Rows 97/98/99: single non-overlapping notification lane.
-- Offsets are px below the top HUD row's top edge (topY = safe inset + 6).
-- Frenzy pill slot: 66 (20 tall, directly under the Score capsule) ->
-- contract slot: 92 (36 tall) -> theme/milestone slot 134 (28 tall) ->
-- sonic slot 168 (24 tall). Server callouts sit below the whole lane.
-- The contract lane starts BELOW the frenzy pill (row 98), not on it.
--------------------------------------------------------------------------------
UiLayout.LANE_CONTRACT_OFFSET = 92
UiLayout.LANE_CONTRACT_HEIGHT = 36
UiLayout.LANE_THEME_OFFSET = 134
UiLayout.LANE_THEME_HEIGHT = 28
UiLayout.LANE_SONIC_OFFSET = 168
UiLayout.LANE_SONIC_HEIGHT = 24
UiLayout.LANE_GAP = 6
UiLayout.TOAST_MAX_WIDTH_SCALE = 0.42
UiLayout.CALLOUT_OFFSET_FROM_INSET = 204
UiLayout.FRENZY_PILL_OFFSET = 66 -- under the Score capsule, clear of the contract lane
UiLayout.FRENZY_PILL_HEIGHT = 20

function UiLayout.laneOffset(kind: string): number
	if kind == "contract" or kind == "gate" then
		return UiLayout.LANE_CONTRACT_OFFSET
	end
	if kind == "sonic" then
		return UiLayout.LANE_SONIC_OFFSET
	end
	-- "theme" and "milestone" share the second slot; unknown kinds default here.
	return UiLayout.LANE_THEME_OFFSET
end

function UiLayout.laneHeight(kind: string): number
	if kind == "contract" or kind == "gate" then
		return UiLayout.LANE_CONTRACT_HEIGHT
	end
	if kind == "sonic" then
		return UiLayout.LANE_SONIC_HEIGHT
	end
	return UiLayout.LANE_THEME_HEIGHT
end

-- Row 99: milestones outrank speed callouts; contracts outrank theme text.
function UiLayout.bannerPriority(kind: string): number
	if kind == "milestone" then
		return 4
	elseif kind == "contract" or kind == "gate" then
		return 3
	elseif kind == "theme" then
		return 2
	elseif kind == "sonic" then
		return 1
	end
	return 0
end

function UiLayout.laneSlotsOverlap(
	aOffset: number,
	aHeight: number,
	bOffset: number,
	bHeight: number
): boolean
	return aOffset < bOffset + bHeight and bOffset < aOffset + aHeight
end

function UiLayout.laneSlotsClear(): boolean
	local kinds = { "contract", "theme", "sonic" }
	for i = 1, #kinds do
		for j = i + 1, #kinds do
			local a = kinds[i]
			local b = kinds[j]
			if
				UiLayout.laneSlotsOverlap(
					UiLayout.laneOffset(a),
					UiLayout.laneHeight(a),
					UiLayout.laneOffset(b),
					UiLayout.laneHeight(b)
				)
			then
				return false
			end
		end
	end
	-- The callout slot (from the inset) must also clear the sonic slot
	-- (lane offsets are from topY = inset + 6).
	local sonicBottomFromInset = 6 + UiLayout.LANE_SONIC_OFFSET + UiLayout.LANE_SONIC_HEIGHT
	return UiLayout.CALLOUT_OFFSET_FROM_INSET >= sonicBottomFromInset
end

--------------------------------------------------------------------------------
-- Row 96: Run Complete fits one screen. Normal-run content budget (header +
-- body items + CTAs). The race podium may still scroll as a fallback, but
-- CanvasPosition resets to the top so the key stats are never scrolled past.
--------------------------------------------------------------------------------
UiLayout.RUN_END = {
	HEADER_HEIGHT = 38,
	BODY_TOP = 40,
	MODE_PILL_HEIGHT = 16,
	HIGHLIGHT_HEIGHT = 20,
	STAT_ROW_HEIGHT = 17,
	STAT_ROWS = 4,
	TOTAL_ROW_HEIGHT = 32,
	MILESTONE_HEIGHT = 24,
	CONTRACT_ROW_HEIGHT = 15,
	CONTRACT_BANNER_HEIGHT = 18,
	CONTRACT_MAX_ROWS = 2,
	CONTRACTS_PADDING = 4, -- top+bottom padding inside the contracts box
	CONTRACT_LIST_GAP = 2,
	BODY_LIST_GAP = 2,
	BODY_BOTTOM_PADDING = 2,
	CTA_HEIGHT = 48,
	CTA_BOTTOM_MARGIN = 6,
	MODAL_HEIGHT_SCALE = 0.88,
	MODAL_MAX_HEIGHT = 560,
	MODAL_MIN_HEIGHT = 300,
	BODY_CHROME_PX = 94, -- body frame offset: top 40 + bottom 54 (CTA stack)
}

function UiLayout.runEndBodyContentHeight(): number
	local r = UiLayout.RUN_END
	local contracts = r.CONTRACTS_PADDING
		+ r.CONTRACT_BANNER_HEIGHT
		+ r.CONTRACT_LIST_GAP
		+ r.CONTRACT_MAX_ROWS * r.CONTRACT_ROW_HEIGHT
	-- mode pill + highlight + stats + total + milestone + contracts, gaps, pad
	return r.MODE_PILL_HEIGHT
		+ r.BODY_LIST_GAP
		+ r.HIGHLIGHT_HEIGHT
		+ r.BODY_LIST_GAP
		+ r.STAT_ROWS * r.STAT_ROW_HEIGHT
		+ r.BODY_LIST_GAP
		+ r.TOTAL_ROW_HEIGHT
		+ r.BODY_LIST_GAP
		+ r.MILESTONE_HEIGHT
		+ r.BODY_LIST_GAP
		+ contracts
		+ r.BODY_BOTTOM_PADDING
end

function UiLayout.runEndNormalContentHeight(): number
	local r = UiLayout.RUN_END
	return r.BODY_TOP + UiLayout.runEndBodyContentHeight() + r.CTA_HEIGHT + r.CTA_BOTTOM_MARGIN
end

function UiLayout.runEndModalHeight(screenHeight: number): number
	local h = if screenHeight > 0
		then math.floor(screenHeight * UiLayout.RUN_END.MODAL_HEIGHT_SCALE)
		else 0
	return math.clamp(h, UiLayout.RUN_END.MODAL_MIN_HEIGHT, UiLayout.RUN_END.MODAL_MAX_HEIGHT)
end

function UiLayout.runEndFits(screenHeight: number): boolean
	return UiLayout.runEndNormalContentHeight() <= UiLayout.runEndModalHeight(screenHeight)
end

--------------------------------------------------------------------------------
-- Rows 93/94: Cosmetic Shop header pill + tab bar
--------------------------------------------------------------------------------
function UiLayout.shopHeaderTitle(): string
	return "COSMETIC SHOP"
end

function UiLayout.rotatesPillText(hours: number, minutes: number, seconds: number): string
	local h = math.clamp(math.floor(hours), 0, 23)
	local m = math.clamp(math.floor(minutes), 0, 59)
	local s = math.clamp(math.floor(seconds), 0, 59)
	return string.format("ROTATES: %02d:%02d:%02d", h, m, s)
end

UiLayout.SHOP_TAB_BAR_HEIGHT = 38
UiLayout.SHOP_TAB_PADDING_PX = 6
UiLayout.SHOP_TAB_MAX_TEXT_SIZE = 12
UiLayout.SHOP_TAB_MIN_TEXT_SIZE = 7
UiLayout.SHOP_TAB_COUNT = 7

function UiLayout.shopTabSlotWidth(drawerWidthPx: number): number
	local usable = drawerWidthPx - 12 - (UiLayout.SHOP_TAB_COUNT - 1) * UiLayout.SHOP_TAB_PADDING_PX
	return usable / UiLayout.SHOP_TAB_COUNT
end

function UiLayout.shopTabsFit(drawerWidthPx: number): boolean
	return UiLayout.shopTabSlotWidth(drawerWidthPx) >= UiLayout.MIN_TAP_TARGET_PX
end

--------------------------------------------------------------------------------
-- Rows 100/108: world popups — AlwaysOnTop, off dead-center, arcing upward
--------------------------------------------------------------------------------
UiLayout.COMIC_POPUP_ALWAYS_ON_TOP = true -- BillboardGui has no DisplayOrder; AlwaysOnTop is its top layer (row 100)
UiLayout.COMIC_POPUP_OFFSET_X = 6
UiLayout.COMIC_POPUP_OFFSET_Y = 5
UiLayout.POPUP_LANE_HALF_WIDTH = 38 -- clamp so popups never leave the canyon view

export type PopupOffset = {
	x: number,
	y: number,
	z: number,
	scale: number,
}

local function towardCenterSign(localX: number, slot: number): number
	if localX < -0.5 then
		return 1
	elseif localX > 0.5 then
		return -1
	end
	return if (slot % 2) == 0 then 1 else -1
end

function UiLayout.popupOffset(slot: number, localX: number, isCore: boolean): PopupOffset
	local sign = towardCenterSign(localX, slot)
	local mag = if isCore then 7.5 else 5 + (slot % 4) * 0.9
	local x = math.clamp(
		localX + sign * mag,
		-UiLayout.POPUP_LANE_HALF_WIDTH,
		UiLayout.POPUP_LANE_HALF_WIDTH
	)
	local y = (if isCore then 6 else 4) + (slot % 2) * 1.5
	return {
		x = x,
		y = y,
		z = 0,
		scale = if isCore then 1.35 else 1.0,
	}
end

function UiLayout.comicPopupOffsetX(localX: number): number
	return towardCenterSign(localX, 0) * UiLayout.COMIC_POPUP_OFFSET_X
end

function UiLayout.popupArcLift(t: number): number
	return math.sin(math.pi * clamp01(t)) * 2.0
end

--------------------------------------------------------------------------------
-- Rows 101/102/103/104: hub chrome — one meter home, top-left Rubble pill,
-- 56px nav tiles in a 2-column grid, spaced bottom-right launch cluster
--------------------------------------------------------------------------------
UiLayout.HUB_RUBBLE_PILL_X = 10
UiLayout.HUB_RUBBLE_PILL_WIDTH = 148
UiLayout.HUB_RUBBLE_PILL_HEIGHT = 40
UiLayout.HUB_COOP_WIDTH_SCALE = 0.46 -- THE single home of the server meter
UiLayout.HUB_NAV_TILE_PX = 56
UiLayout.HUB_NAV_COLUMNS = 2
UiLayout.HUB_NAV_ROWS = 3
UiLayout.HUB_NAV_GAP_PX = 6
UiLayout.HUB_LAUNCH_CLUSTER_WIDTH = 330
UiLayout.HUB_LAUNCH_CLUSTER_HEIGHT = 146 -- 48 row + 8 gap + 90 row

function UiLayout.hubNavRailWidth(): number
	return UiLayout.HUB_NAV_COLUMNS * UiLayout.HUB_NAV_TILE_PX
		+ (UiLayout.HUB_NAV_COLUMNS - 1) * UiLayout.HUB_NAV_GAP_PX
end

function UiLayout.hubNavRailHeight(): number
	return UiLayout.HUB_NAV_ROWS * UiLayout.HUB_NAV_TILE_PX
		+ (UiLayout.HUB_NAV_ROWS - 1) * UiLayout.HUB_NAV_GAP_PX
end

function UiLayout.hubNavRailFits(screenHeight: number, topInset: number): boolean
	-- Rail hangs 52px below the safe top inset, 8px bottom margin.
	return topInset + 52 + UiLayout.hubNavRailHeight() <= screenHeight - 8
end

function UiLayout.hubLaunchClusterFits(screenWidth: number, screenHeight: number): boolean
	return UiLayout.HUB_LAUNCH_CLUSTER_WIDTH <= screenWidth - 32
		and UiLayout.HUB_LAUNCH_CLUSTER_HEIGHT <= screenHeight - 32
end

--------------------------------------------------------------------------------
-- Rows 105/106: Garage loadout labels + drag hint docking
--------------------------------------------------------------------------------
function UiLayout.loadoutButtonLabel(slot: number, isActive: boolean): string
	local n = math.max(1, math.floor(slot))
	return (if isActive then "✓ BUILD " else "BUILD ") .. tostring(n)
end

UiLayout.DRAG_HINT_WIDTH = 116
UiLayout.DRAG_HINT_HEIGHT = 16
UiLayout.DRAG_HINT_MARGIN = 6
UiLayout.DRAG_HINT_TEXT = "↻ Drag"

--------------------------------------------------------------------------------
-- Row 107: IGNITION! renders in ScreenGui, fades out by 0.8s total
--------------------------------------------------------------------------------
UiLayout.IGNITION_FADE_START_SECONDS = 0.55
UiLayout.IGNITION_TOTAL_SECONDS = 0.8

function UiLayout.ignitionTextTransparency(elapsed: number): number
	if elapsed <= UiLayout.IGNITION_FADE_START_SECONDS then
		return 0
	end
	local span = UiLayout.IGNITION_TOTAL_SECONDS - UiLayout.IGNITION_FADE_START_SECONDS
	return clamp01((elapsed - UiLayout.IGNITION_FADE_START_SECONDS) / span)
end

--------------------------------------------------------------------------------
-- Rows 95/109: Settings as a centered dimmed-backdrop modal; solo runs pause,
-- races keep flying (with a warning) instead of opening over live throttle
--------------------------------------------------------------------------------
UiLayout.SETTINGS_MODAL_WIDTH = 264
UiLayout.SETTINGS_MODAL_HEIGHT = 448 -- FP5 items 294/313: 9 main rows of 38 (accessibility lives on page 2)
UiLayout.SETTINGS_BACKDROP_TRANSPARENCY = 0.45
UiLayout.SETTINGS_ROW_COUNT = 9 -- FP5 item 313: ACCESSIBILITY page button added to the main page
UiLayout.SETTINGS_ROW_HEIGHT = 38
UiLayout.SETTINGS_WARNING_HEIGHT = 16

function UiLayout.settingsPausesRun(isRace: boolean, isSpectating: boolean): boolean
	return not isRace and not isSpectating
end

function UiLayout.settingsRaceWarning(isRace: boolean): string
	return if isRace then "RACE LIVE — rivals keep flying!" else ""
end

--------------------------------------------------------------------------------
-- Row 110: BACK / ESC closes the topmost modal first
--------------------------------------------------------------------------------
export type BackNavState = {
	frenzyOpen: boolean,
	settingsOpen: boolean,
	shopVisible: boolean,
	hubDrawerOpen: boolean,
}

function UiLayout.topModalAction(state: BackNavState): string
	if state.frenzyOpen then
		return "close_frenzy"
	end
	if state.settingsOpen then
		return "close_settings"
	end
	if state.shopVisible then
		return "close_shop"
	end
	if state.hubDrawerOpen then
		return "close_hub_drawer"
	end
	return "none"
end

--------------------------------------------------------------------------------
-- Rows 113/114: throttle mini-gauge charge curve + air-brake held state
--------------------------------------------------------------------------------
UiLayout.THROTTLE_GAUGE_CHARGE_SECONDS = 0.35

function UiLayout.throttleGaugeFill(heldSeconds: number, speedRatio: number): number
	local base = clamp01(speedRatio)
	if heldSeconds <= 0 then
		return base
	end
	local charge = clamp01(heldSeconds / UiLayout.THROTTLE_GAUGE_CHARGE_SECONDS)
	return math.max(base, charge)
end

UiLayout.AIR_BRAKE_ACTIVE_COLOR = "cyan"

--------------------------------------------------------------------------------
-- Row 115: steer stick idle/active transparency (semi-transparent untouched)
--------------------------------------------------------------------------------
UiLayout.STEER_STICK_IDLE_TRANSPARENCY = 0.68
UiLayout.STEER_STICK_ACTIVE_TRANSPARENCY = 0.22

--------------------------------------------------------------------------------
-- Row 117: steering sensitivity levels for the thumbstick
--------------------------------------------------------------------------------
UiLayout.SENSITIVITY_LEVELS = { LOW = 0.7, MEDIUM = 1.0, HIGH = 1.45 }

function UiLayout.sensitivityMultiplier(level: string): number
	local m = UiLayout.SENSITIVITY_LEVELS[level]
	return if type(m) == "number" then m else 1.0
end

function UiLayout.nextSensitivityLevel(level: string): string
	if level == "LOW" then
		return "MEDIUM"
	elseif level == "MEDIUM" then
		return "HIGH"
	end
	return "LOW"
end

function UiLayout.sensitivityButtonText(level: string): string
	local name = if level == "LOW" or level == "MEDIUM" or level == "HIGH" then level else "MEDIUM"
	return "SENSITIVITY: " .. name
end

--------------------------------------------------------------------------------
-- Row 118: Minimal HUD hides secondary toasts, keeps Fuel/Hull/Score solid
--------------------------------------------------------------------------------
UiLayout.MINIMAL_HUD_CARD_TRANSPARENCY = 0.05
UiLayout.NORMAL_HUD_CARD_TRANSPARENCY = 0.22

function UiLayout.minimalHudHidesToasts(): boolean
	return true
end

function UiLayout.toastVisibleInMode(minimalHud: boolean): boolean
	return not minimalHud
end

--------------------------------------------------------------------------------
-- Row 119: frenzy mini-pill aligned with the Score capsule, live timer text
--------------------------------------------------------------------------------
UiLayout.SCORE_CAPSULE_X_SCALE = 0.58

function UiLayout.frenzyPillText(secondsLeft: number): string
	if not (secondsLeft == secondsLeft) or secondsLeft <= 0 then
		return "⚡ 2x FRENZY"
	end
	if secondsLeft < 60 then
		return string.format("⚡ 2x • %ds", math.ceil(secondsLeft))
	end
	return string.format("⚡ 2x • %dm", math.ceil(secondsLeft / 60))
end

--------------------------------------------------------------------------------
-- Row 120: chain badge timer drains right-to-left, badge hugs its text
--------------------------------------------------------------------------------
UiLayout.CHAIN_TIMER_ANCHOR_X = 0 -- left edge pinned: right edge retreats leftwards

function UiLayout.chainTimerFillFraction(remaining: number, duration: number): number
	local dur = if duration > 0 then duration else 2.5
	return clamp01(remaining / dur)
end

function UiLayout.chainBadgeMinWidth(text: string): number
	-- 24px padding + bold display glyphs at ~13px each; keeps "5X CHAIN!"
	-- tighter than the old fixed 24%-of-screen badge on phones.
	return 24 + #text * 13
end

--------------------------------------------------------------------------------
-- Rows 121/122/123: danger vignette, fuel arrows, rival pin
--------------------------------------------------------------------------------
UiLayout.LOW_FUEL_VIGNETTE_RATIO = 0.20
UiLayout.LOW_HULL_VIGNETTE_RATIO = 0.25
UiLayout.FUEL_ARROW_MAX_FUEL_RATIO = 0.35

function UiLayout.lowMeterDanger(fuelRatio: number, hullRatio: number): boolean
	return clamp01(fuelRatio) <= UiLayout.LOW_FUEL_VIGNETTE_RATIO
		or clamp01(hullRatio) <= UiLayout.LOW_HULL_VIGNETTE_RATIO
end

export type FuelArrowState = {
	visible: boolean,
	side: string,
	xScale: number,
	yScale: number,
	text: string,
}

function UiLayout.fuelArrowState(fuelRatio: number, dxToFuel: number): FuelArrowState
	if clamp01(fuelRatio) > UiLayout.FUEL_ARROW_MAX_FUEL_RATIO then
		return { visible = false, side = "hidden", xScale = 0, yScale = 0, text = "" }
	end
	if dxToFuel < -4 then
		return {
			visible = true,
			side = "left",
			xScale = 0.09,
			yScale = 0.50,
			text = "◀ FUEL CELL",
		}
	elseif dxToFuel > 4 then
		return {
			visible = true,
			side = "right",
			xScale = 0.91,
			yScale = 0.50,
			text = "FUEL CELL ▶",
		}
	end
	return { visible = true, side = "ahead", xScale = 0.50, yScale = 0.22, text = "▲ FUEL AHEAD" }
end

function UiLayout.rivalPinVisible(metersAhead: number): boolean
	return metersAhead == metersAhead and metersAhead > 0
end

function UiLayout.rivalPinText(rivalName: string, metersAhead: number): string
	if rivalName == "" or not UiLayout.rivalPinVisible(metersAhead) then
		return ""
	end
	return string.format("▲ @%s — %dm", rivalName, math.floor(metersAhead + 0.5))
end

--------------------------------------------------------------------------------
-- Row 124: floating world tags hide under Run Complete / Settings modals
--------------------------------------------------------------------------------
function UiLayout.shouldHideWorldTags(runEndVisible: boolean, settingsOpen: boolean): boolean
	return runEndVisible or settingsOpen
end

--------------------------------------------------------------------------------
-- Row 125: four mobile aspect ratios against every budget above.
-- Logical landscape sizes (points): SE 16:9, 15 19.5:9, S24 20:9, iPad 4:3.
--------------------------------------------------------------------------------
export type AspectSpec = {
	name: string,
	width: number,
	height: number,
}

UiLayout.ASPECT_RATIOS = {
	{ name = "iPhone SE 16:9", width = 667, height = 375 },
	{ name = "iPhone 15 19.5:9", width = 844, height = 390 },
	{ name = "Samsung S24 20:9", width = 915, height = 412 },
	{ name = "iPad 4:3", width = 1024, height = 768 },
} :: { AspectSpec }

UiLayout.TOP_HUD_GEAR_RESERVE_PX = 52
UiLayout.TOP_HUD_MIN_INSET = 58

function UiLayout.topHudRowFits(width: number): boolean
	-- Fuel 2%+26% | Hull 30%+26% | Score 58%+30% = 88% of width, then the
	-- settings gear reserve must still fit inside the right edge.
	return 0.88 * width + UiLayout.TOP_HUD_GEAR_RESERVE_PX <= width - 8
end

function UiLayout.flightControlsFit(height: number): boolean
	-- Throttle/brake stack anchored to the bottom (152px + 64px + gaps);
	-- the top HUD row bottom (inset+44) must stay clear of it.
	return height >= 320
end

function UiLayout.aspectLayoutOk(spec: AspectSpec): boolean
	return UiLayout.topHudRowFits(spec.width)
		and UiLayout.hubNavRailFits(spec.height, UiLayout.TOP_HUD_MIN_INSET)
		and UiLayout.hubLaunchClusterFits(spec.width, spec.height)
		and UiLayout.runEndFits(spec.height)
		and UiLayout.flightControlsFit(spec.height)
		and UiLayout.shopTabsFit(spec.width * 0.78 - 28)
end

-- Aliases (naming-flexible for surfaces and specs).
UiLayout.laneOffsetFor = UiLayout.laneOffset
UiLayout.popupOffsetFor = UiLayout.popupOffset
UiLayout.fitsRunEnd = UiLayout.runEndFits
UiLayout.aspectOk = UiLayout.aspectLayoutOk

return UiLayout
