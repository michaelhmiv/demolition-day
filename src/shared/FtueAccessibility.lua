--!strict
--[[
	FtueAccessibility — FP5 Section 13 (items 301-325): pure rules for the
	brand-new player's first five seconds, the Run 1 teaching choreography,
	first-upgrade guidance, concise labels, left-handed / colorblind /
	reduce-shake accessibility toggles, desktop + gamepad input maps,
	tablet button caps, safe-inset policy, WCAG contrast tiers, settings
	icons, launch tips, the Emergency Refuel tap guard, the Fly Again slot,
	the daily-reward shop arrow, the help diagram, first-run mode unlocks,
	text-size floors, prestige labelling, and localization readiness.
	Zero Roblox services so Lune specs and the in-engine SelfTest assert the
	exact numbers the client surfaces consume. Money constants live in
	balance.FTUE (single source with RunCore).
]]

local balance = require("./balance")
local HubLayout = require("./HubLayout")
local PickupJuice = require("./PickupJuice")

local Ftue = {}
local F = balance.FTUE

local function finite(v: number, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

local function clamp01(v: number): number
	return math.clamp(finite(v, 0), 0, 1)
end

export type ProfileLike = {
	HasCompletedFirstRun: boolean?,
	LifetimeRuns: number?,
	TrackLevels: { [string]: number }?,
}

--------------------------------------------------------------------------------
-- Item 301: first 5 seconds — brand-new profile, prompt, spawn facing.
--------------------------------------------------------------------------------
Ftue.FIRST_LAUNCH_PROMPT_TEXT = "LAUNCH YOUR FIRST ROCKET!"
Ftue.NORMAL_LAUNCH_TEXT = "LAUNCH!"
Ftue.FIRST_LAUNCH_PULSE_AMPLITUDE = 0.06

function Ftue.isBrandNewProfile(profile: ProfileLike?): boolean
	if profile == nil then
		return true
	end
	if profile.HasCompletedFirstRun == true then
		return false
	end
	local runs = profile.LifetimeRuns
	return runs == nil or runs == 0
end

function Ftue.firstLaunchPromptText(isBrandNew: boolean): string
	return if isBrandNew then Ftue.FIRST_LAUNCH_PROMPT_TEXT else Ftue.NORMAL_LAUNCH_TEXT
end

function Ftue.firstLaunchPulseScale(t: number): number
	if type(t) ~= "number" or t ~= t then
		return 1
	end
	return 1 + Ftue.FIRST_LAUNCH_PULSE_AMPLITUDE * math.sin(finite(t, 0) * 3.2)
end

-- Spawn faces -Z; podium (0,-20) and overlook (0,-48) sit due north.
function Ftue.spawnFacingOk(): boolean
	local podiumDot = HubLayout.spawnFacingDot(0, -20)
	local overlookDot = HubLayout.spawnFacingDot(0, -48)
	return podiumDot > 0.99 and overlookDot > 0.99
end

function Ftue.suppressSpawnPopup(isBrandNew: boolean): boolean
	return isBrandNew == true
end

--------------------------------------------------------------------------------
-- Item 302: Run 1 teaching choreography zones (metres == studs here).
--------------------------------------------------------------------------------
Ftue.TEACHING_ZONES = {
	{ minMeters = 0, maxMeters = 60, kind = "glass_arch" },
	{ minMeters = 60, maxMeters = 140, kind = "fuel_right" },
	{ minMeters = 140, maxMeters = 220, kind = "wood_frame" },
	{ minMeters = 220, maxMeters = math.huge, kind = "normal" },
} :: { { minMeters: number, maxMeters: number, kind: string } }

function Ftue.teachingBeatAt(distanceMeters: number): string
	local d = math.max(0, finite(distanceMeters, 0))
	for _, zone in Ftue.TEACHING_ZONES do
		if d >= zone.minMeters and d < zone.maxMeters then
			return zone.kind
		end
	end
	return "normal"
end

export type TeachingPlanLike = {
	isTeaching: boolean,
	parts: { { id: string, materialId: string, position: { number } } },
	pickups: { { id: string, kind: string, position: { number } } },
}

local function planDistance(pos: { number }): number
	return math.abs(finite(pos[3], 0))
end

-- Validates the designed beats across teaching plans 1..3 plus a normal
-- segment 4: glass arch in 0-60, fuel slightly right in 60-140, soft wood
-- frame in 140-220, segment 4 normal Band 1 suburbia.
function Ftue.teachingChoreographyOk(plans: { { [string]: any } }?): boolean
	if type(plans) ~= "table" then
		return false
	end
	if 4 > #plans then
		return false
	end
	local hasArch = false
	local hasFuelRight = false
	local hasWood = false
	for idx, plan in plans do
		if 3 >= idx and not plan.isTeaching then
			return false
		end
		if idx == 4 and plan.isTeaching then
			return false
		end
		for _, part in plan.parts do
			local dist = planDistance(part.position)
			if part.materialId == "glass" and 60 >= dist then
				hasArch = true
			end
			if part.materialId == "wood" and dist >= 140 and 220 >= dist then
				hasWood = true
			end
		end
		for _, pk in plan.pickups do
			local dist = planDistance(pk.position)
			local x = finite(pk.position[1], 0)
			if pk.kind == "fuel" and dist >= 60 and 140 >= dist and x >= 2 and 12 >= x then
				hasFuelRight = true
			end
		end
	end
	return hasArch and hasFuelRight and hasWood
end

-- Gentle teaching wood hit: impulse-priced hull fraction of a 100-hull
-- starter rocket (the wood material rate, before any armor).
function Ftue.teachingWoodHullFraction(impulse: number): number
	local wood = balance.MATERIALS.wood
	if wood == nil then
		return 0
	end
	return (finite(impulse, 0) * wood.hullCostPerImpulse) / 100
end
--------------------------------------------------------------------------------
-- Item 303: 2-second thumb-drag ghost on Run 1 only, gone on first touch.
--------------------------------------------------------------------------------
Ftue.GHOST_SECONDS = 2
Ftue.GHOST_RADIUS_PX = 16

function Ftue.ghostVisible(isFirstRun: boolean, elapsedSeconds: number, touched: boolean): boolean
	if isFirstRun ~= true or touched then
		return false
	end
	local e = finite(elapsedSeconds, 0)
	return Ftue.GHOST_SECONDS > e and e >= 0
end

function Ftue.ghostDragOffset(elapsedSeconds: number): { x: number, y: number }
	local t = finite(elapsedSeconds, 0)
	local ang = t * math.pi * 2
	return { x = math.cos(ang) * Ftue.GHOST_RADIUS_PX, y = math.sin(ang) * Ftue.GHOST_RADIUS_PX }
end

--------------------------------------------------------------------------------
-- Item 304: Run 1 payout floor (balance.FTUE mirrors the Upgrade #1 price).
--------------------------------------------------------------------------------
function Ftue.firstRunGuaranteeRubble(baseRubble: number, isFirstRun: boolean): number
	if isFirstRun ~= true then
		return 0
	end
	local base = math.floor(finite(baseRubble, 0) + 0.5)
	return math.max(0, F.FIRST_RUN_MIN_RUBBLE - base)
end

--------------------------------------------------------------------------------
-- Item 305: first-upgrade guidance stages, released after the first buy.
--------------------------------------------------------------------------------
Ftue.GUIDED_FIRST_LINE_ID = "tank_capacity"

export type GuideStageInput = {
	justEndedFirstRun: boolean?,
	completedFirstRun: boolean?,
	totalLevels: number?,
}

function Ftue.firstUpgradeGuideStage(input: GuideStageInput): string
	local total = math.floor(finite(input.totalLevels or 0, 0))
	if total > 0 then
		return "done"
	end
	if input.justEndedFirstRun == true then
		return "pulse_run_end"
	end
	if input.completedFirstRun == true then
		return "highlight_garage"
	end
	return "none"
end
--------------------------------------------------------------------------------
-- Item 306: strictly concise labels (6 words max per primary label).
--------------------------------------------------------------------------------
Ftue.MAX_LABEL_WORDS = 6

function Ftue.wordCount(text: string): number
	if type(text) ~= "string" then
		return 0
	end
	local count = 0
	for token in string.gmatch(text, "%S+") do
		if string.find(token, "[%w]") ~= nil then
			count += 1
		end
	end
	return count
end

function Ftue.labelOk(text: string): boolean
	return Ftue.wordCount(text) > 0 and Ftue.MAX_LABEL_WORDS >= Ftue.wordCount(text)
end

Ftue.PRIMARY_LABELS = {
	"LAUNCH YOUR FIRST ROCKET!",
	"FLY AGAIN",
	"HUB / UPGRADES",
	"THROTTLE",
	"AIR-BRAKE",
	"GARAGE",
	"SHOP",
	"DAILY COURSE",
	"SKIP",
	"CONTINUE",
	"ACCESSIBILITY",
	"HELP / CONTROLS",
	"LEFT-HANDED: OFF",
	"COLORBLIND-SAFE: OFF",
	"REDUCE SHAKE: OFF",
	"PRESTIGE (CONDEMN) READY!",
} :: { string }

function Ftue.auditLabels(labels: { string }): { ok: boolean, violations: { string } }
	local violations: { string } = {}
	for _, label in labels do
		if not Ftue.labelOk(label) then
			table.insert(violations, label)
		end
	end
	return { ok = #violations == 0, violations = violations }
end

--------------------------------------------------------------------------------
-- Item 307: left-handed controls swap every thumb zone to the other half.
--------------------------------------------------------------------------------
export type ControlSides = { steer: string, throttle: string, brake: string }

function Ftue.controlSides(leftHanded: boolean): ControlSides
	if leftHanded == true then
		return { steer = "right", throttle = "left", brake = "left" }
	end
	return { steer = "left", throttle = "right", brake = "right" }
end

function Ftue.steerZoneXScale(leftHanded: boolean): number
	return if leftHanded == true then 0.5 else 0
end

--------------------------------------------------------------------------------
-- Item 308: colorblind-safe palette (shape + icon always differ).
--------------------------------------------------------------------------------
export type PickupPalette = {
	mainRgb: { number },
	icon: string,
	shapeName: string,
	stripes: boolean,
}

Ftue.COLORBLIND_VISUALS = {
	fuel = { mainRgb = { 255, 140, 0 }, icon = "⛽", shapeName = "jerrycan", stripes = true },
	shield = {
		mainRgb = { 150, 235, 255 },
		icon = "🛡",
		shapeName = "hex_shield",
		stripes = false,
	},
	explosive = {
		mainRgb = { 255, 64, 48 },
		icon = "🔥",
		shapeName = "hazard_barrel",
		stripes = true,
	},
} :: { [string]: PickupPalette }

function Ftue.pickupPalette(kind: string, colorblind: boolean): PickupPalette
	if colorblind == true then
		local cb = Ftue.COLORBLIND_VISUALS[kind]
		if cb ~= nil then
			return cb
		end
	end
	if kind == "explosive" then
		return Ftue.COLORBLIND_VISUALS.explosive :: PickupPalette
	end
	local vis = PickupJuice.pickupVisual(kind)
	local icon = if kind == "fuel" then "⛽" elseif kind == "shield" then "🛡" else "★"
	return {
		mainRgb = vis.mainRgb,
		icon = icon,
		shapeName = vis.shapeName,
		stripes = kind == "fuel",
	}
end

function Ftue.paletteShapesDistinct(colorblind: boolean): boolean
	local kinds = { "fuel", "shield", "explosive" }
	local seen: { [string]: boolean } = {}
	for _, kind in kinds do
		local pal = Ftue.pickupPalette(kind, colorblind)
		local key = pal.shapeName .. "|" .. pal.icon
		if seen[key] then
			return false
		end
		seen[key] = true
	end
	return true
end

--------------------------------------------------------------------------------
-- Item 309: reduce screen shake / flashes.
--------------------------------------------------------------------------------
function Ftue.shakeScale(reduceShake: boolean): number
	return if reduceShake == true then F.REDUCE_SHAKE_SCALE else 1
end

function Ftue.flashesEnabled(reduceShake: boolean): boolean
	return reduceShake ~= true
end
--------------------------------------------------------------------------------
-- Items 310/311: desktop + gamepad binding maps (single source for Help).
--------------------------------------------------------------------------------
Ftue.DESKTOP_BINDINGS = {
	steer = "WASD / Arrow keys",
	throttle = "Space / Left-click",
	air_brake = "Shift / Right-click",
	fly_again = "R",
	garage = "G",
	close_modal = "Tab / Esc / B",
} :: { [string]: string }

Ftue.GAMEPAD_BINDINGS = {
	steer = "Left Stick",
	throttle = "RT",
	air_brake = "LT",
	fly_again = "A",
	back = "B",
	navigate = "D-Pad / Left Stick",
} :: { [string]: string }

function Ftue.bindingFor(platform: string, action: string): string
	local map: { [string]: string }?
	if platform == "desktop" then
		map = Ftue.DESKTOP_BINDINGS
	elseif platform == "gamepad" then
		map = Ftue.GAMEPAD_BINDINGS
	end
	if map == nil then
		return ""
	end
	return map[action] or ""
end

function Ftue.gamepadNavTarget(surface: string): string
	if surface == "garage" then
		return "Tab_engine"
	end
	if surface == "hub" then
		return "LaunchButton"
	end
	if surface == "hub_drawer" then
		return "CloseDrawerButton"
	end
	if surface == "run_end" then
		return "FlyAgainButton"
	end
	return ""
end

--------------------------------------------------------------------------------
-- Item 312: tablet caps (no dinner-plate buttons on iPad).
--------------------------------------------------------------------------------
Ftue.TABLET_BUTTON_CAPS = {
	throttle = { width = 152, height = 74 },
	air_brake = { width = 152, height = 64 },
	steer_stick = { width = 120, height = 120 },
} :: { [string]: { width: number, height: number } }

function Ftue.cappedButtonSize(kind: string, width: number, height: number): (number, number)
	local cap = Ftue.TABLET_BUTTON_CAPS[kind]
	if cap == nil then
		return width, height
	end
	return math.min(width, cap.width), math.min(height, cap.height)
end

--------------------------------------------------------------------------------
-- Item 313: safe-inset policy per surface kind.
--------------------------------------------------------------------------------
function Ftue.screenInsetsFor(surfaceKind: string): string
	if surfaceKind == "blur_backdrop" then
		return "None"
	end
	return "CoreUISafeInsets"
end

--------------------------------------------------------------------------------
-- Item 314: WCAG contrast ratios + tiers (small text 4.5, large bold 3.0).
--------------------------------------------------------------------------------
local function linearChannel(v: number): number
	local c = clamp01(v / 255)
	if 0.04045 >= c then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

function Ftue.contrastRatio(fg: { number }, bg: { number }): number
	local function luminance(rgb: { number }): number
		return 0.2126 * linearChannel(rgb[1] or 0)
			+ 0.7152 * linearChannel(rgb[2] or 0)
			+ 0.0722 * linearChannel(rgb[3] or 0)
	end
	local l1 = luminance(fg)
	local l2 = luminance(bg)
	local hi = math.max(l1, l2)
	local lo = math.min(l1, l2)
	return (hi + 0.05) / (lo + 0.05)
end

function Ftue.contrastTierOk(ratio: number, isLargeBold: boolean): boolean
	local need = 3.0
	if not isLargeBold then
		need = 4.5
	end
	return finite(ratio, 0) >= need
end

-- Audited small-text pairs on dark cards (UiTheme.COLORS values).
Ftue.CONTRAST_SMALL_PAIRS = {
	{ name = "white_on_card_dark", fg = { 248, 250, 255 }, bg = { 15, 24, 40 } },
	{ name = "muted_on_card_dark", fg = { 178, 194, 218 }, bg = { 15, 24, 40 } },
	{ name = "gold_on_panel_navy", fg = { 252, 212, 44 }, bg = { 22, 33, 52 } },
	{ name = "cyan_on_card_dark", fg = { 36, 198, 255 }, bg = { 15, 24, 40 } },
	{ name = "white_on_panel_navy", fg = { 248, 250, 255 }, bg = { 22, 33, 52 } },
	{ name = "stroke_on_sky", fg = { 10, 14, 24 }, bg = { 190, 220, 255 } },
} :: { { name: string, fg: { number }, bg: { number } } }

function Ftue.allSmallContrastOk(): boolean
	for _, pair in Ftue.CONTRAST_SMALL_PAIRS do
		if not Ftue.contrastTierOk(Ftue.contrastRatio(pair.fg, pair.bg), false) then
			return false
		end
	end
	return true
end
--------------------------------------------------------------------------------
-- Item 315: crisp glyph beside every Settings option.
--------------------------------------------------------------------------------
Ftue.SETTINGS_ICONS = {
	MusicToggle = "♪",
	SfxToggle = "🔊",
	InvertYToggle = "⇅",
	GraphicsQualityToggle = "▣",
	SensitivityToggle = "◎",
	MinimalHudToggle = "◐",
	HapticsToggle = "≋",
	LeftHandedToggle = "✋",
	ColorblindToggle = "🎨",
	ReduceShakeToggle = "🕊",
	AccessibilityPageButton = "♿",
	HelpControlsButton = "❔",
	AbortRunButton = "▶",
	AccessBackButton = "◀",
	HelpBackButton = "◀",
} :: { [string]: string }

function Ftue.settingsIcon(toggleName: string): string
	return Ftue.SETTINGS_ICONS[toggleName] or "•"
end

function Ftue.settingsToggleText(toggleName: string, label: string, on: boolean): string
	return Ftue.settingsIcon(toggleName) .. " " .. label .. if on then ": ON" else ": OFF"
end

--------------------------------------------------------------------------------
-- Item 316: launch-transition tips (rotated once per launch counter).
--------------------------------------------------------------------------------
Ftue.LAUNCH_TIPS = {
	"Feather Air-Brake to snipe Cores!",
	"Smash Fuel Tankers to refuel mid-run!",
	"Ride Updrafts to gain free altitude!",
	"Break supports to drop whole towers!",
	"Chain hits fast to grow your multiplier!",
	"Steer early, brake late for Cores!",
} :: { string }

function Ftue.launchTip(index: number): string
	local n = #Ftue.LAUNCH_TIPS
	if n == 0 then
		return ""
	end
	local i = math.floor(finite(index, 0))
	local wrapped = ((i - 1) % n + n) % n + 1
	return "TIP: " .. Ftue.LAUNCH_TIPS[wrapped]
end

--------------------------------------------------------------------------------
-- Item 317: Emergency Refuel anti-accidental-tap guard.
--------------------------------------------------------------------------------
function Ftue.refuelTapAllowed(elapsedSeconds: number): boolean
	local e = finite(elapsedSeconds, 0)
	return e >= F.REFUEL_GUARD_SECONDS
end

--------------------------------------------------------------------------------
-- Item 318: Fly Again slot — large, right side, green.
--------------------------------------------------------------------------------
Ftue.FLY_AGAIN_WIDTH_SCALE = 0.485
Ftue.FLY_AGAIN_X_SCALE = 0.515

function Ftue.flyAgainSlot(): { xScale: number, widthScale: number, colorKind: string }
	return {
		xScale = Ftue.FLY_AGAIN_X_SCALE,
		widthScale = Ftue.FLY_AGAIN_WIDTH_SCALE,
		colorKind = "green",
	}
end

function Ftue.hubUpgradesSlot(): { xScale: number, widthScale: number }
	return { xScale = 0, widthScale = Ftue.FLY_AGAIN_WIDTH_SCALE }
end

--------------------------------------------------------------------------------
-- Item 319: shop arrow only for the free daily reward, never paid bait.
--------------------------------------------------------------------------------
Ftue.SHOP_ARROW_TEXT = "▼"

function Ftue.shopArrowVisible(dailyRewardAvailable: boolean): boolean
	return dailyRewardAvailable == true
end
--------------------------------------------------------------------------------
-- Item 321: HELP / CONTROLS one-page diagram data (Mobile / PC / Pad).
--------------------------------------------------------------------------------
export type ControlsSection = { platform: string, lines: { string } }

function Ftue.controlsDiagram(): { ControlsSection }
	return {
		{
			platform = "MOBILE",
			lines = {
				"Drag left side — steer",
				"Hold THROTTLE — speed up",
				"Hold AIR-BRAKE — slow down",
			},
		},
		{
			platform = "PC",
			lines = {
				"WASD / Arrows — steer",
				"Space / Click — throttle",
				"Shift / Right-click — brake",
				"R — Fly Again   G — Garage",
				"Tab / Esc — close menu",
			},
		},
		{
			platform = "CONTROLLER",
			lines = {
				"Left Stick — steer",
				"RT — throttle   LT — brake",
				"A — Fly Again   B — back",
				"D-Pad — move in menus",
			},
		},
	}
end

--------------------------------------------------------------------------------
-- Item 322: Daily Course / Races unlock after the first completed run.
--------------------------------------------------------------------------------
Ftue.FIRST_RUN_UNLOCK_TOOLTIP = "Complete 1 run to unlock!"

function Ftue.modeUnlocked(profile: ProfileLike?): boolean
	if type(profile) ~= "table" then
		return false
	end
	return profile.HasCompletedFirstRun == true
end

--------------------------------------------------------------------------------
-- Item 323: readable text floors (body 14, primary HUD values 18).
--------------------------------------------------------------------------------
Ftue.TEXT_FLOOR_BODY = 14
Ftue.TEXT_FLOOR_HUD_PRIMARY = 18

function Ftue.textSizeOk(kind: string, size: number): boolean
	local floorPx = Ftue.TEXT_FLOOR_BODY
	if kind == "hud_primary" then
		floorPx = Ftue.TEXT_FLOOR_HUD_PRIMARY
	end
	return finite(size, 0) >= floorPx
end

--------------------------------------------------------------------------------
-- Item 324: prestige wording (recognisable to brand-new players).
--------------------------------------------------------------------------------
Ftue.PRESTIGE_LABEL = "PRESTIGE (CONDEMN) • +25% RBL"

function Ftue.prestigeLabel(): string
	return Ftue.PRESTIGE_LABEL
end

--------------------------------------------------------------------------------
-- Item 325: localization readiness (static true, dynamic counters false).
--------------------------------------------------------------------------------
Ftue.DYNAMIC_LABEL_NAMES = {
	Pct = true,
	Value = true,
	DistanceCounter = true,
	RubblePill = true,
	HubRubblePill = true,
	ChainText = true,
	RaceCountdown = true,
	FuelDelta = true,
	HullDelta = true,
	ScoreLive = true,
} :: { [string]: boolean }

function Ftue.isDynamicLabelName(name: string): boolean
	return Ftue.DYNAMIC_LABEL_NAMES[name] == true
end

function Ftue.autoLocalizeFor(name: string): boolean
	return not Ftue.isDynamicLabelName(name)
end

return Ftue
