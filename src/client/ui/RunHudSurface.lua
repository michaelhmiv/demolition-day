--!strict
--[[
	RunHudSurface — v2.2 Arcade Flight HUD (Rows 4, 5, 7, 9-13, 16, 21, 29, 53).

	- Respects GuiService:GetGuiInset() on all top-anchored capsules (Row 4).
	- Hides default Roblox mobile JumpButton AND Thumbstick during flight (Row 5).
	- Vector icon badges (gas can, shield, gold coin, flame jet, air-brake wings) (Row 11).
	- Bold arcade fonts + vertical sheen + 3D bottom bevels + dark text strokes (Rows 9, 10, 13).
	- Elastic bounce & fire glow on 5x CHAIN! badge (Row 12).
	- Removes floating gray SpeedGauge; tucks speed onto THROTTLE button edge & Distance pill (Row 16).
	- Clamps off-screen FUEL CELL edge arrows to safe middle-screen vertical band Y=0.50 (Row 7).
	- Floating/dynamic left-half STEER STICK + crisp pressed states on THROTTLE/AIR-BRAKE (Row 53).
	- Includes Rival Distance Tracker pin (Row 21) and Live Race Standings Pill (Row 29).
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiTheme = require(script.Parent.UiTheme)
local UiLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiLayout"))
local HubLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HubLayout"))
local ReticleHud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ReticleHud"))
local RaceDepth = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceDepth"))
local MobilePerf = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MobilePerf"))
local Ftue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FtueAccessibility"))

local RunHudSurface = {}

-- FP5 item 261: every HUD tween destroys itself on Completed (the
-- brake-flap loop tween is cancelled through the same path).
local function createTween(target: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local tween = TweenService:Create(target, info, goal)
	tween.Completed:Connect(function()
		task.defer(function()
			tween:Destroy()
		end)
	end)
	return tween
end

export type RunHudCallbacks = {
	onTouchSteer: (number, number) -> (),
	onTouchThrottle: (boolean) -> (),
	onTouchAirBrake: (boolean) -> (),
	onExitSpectate: () -> (),
	onSpectatePrev: (() -> ())?,
	onSpectateNext: (() -> ())?,
	onLeaveRaceSpectate: (() -> ())?,
	onTapToLaunch: (() -> ())?,
}

export type RunHudHandle = {
	root: Frame,
	spectateBar: Frame,
	setVisible: (boolean) -> (),
	updateTick: ({ [string]: any }) -> (),
	triggerDamageFlash: () -> (),
	triggerPickupFlash: (string, number?) -> (),
	triggerChainDrop: () -> (),
	triggerHitmarker: (string, boolean, any?) -> (),
	triggerStatusStamp: (string) -> (),
	triggerShieldPop: () -> (),
	triggerDirectionalImpact: (any?) -> (),
	setFlightDimmed: (boolean) -> (),
	showContractToast: (string, number) -> (),
	showMilestoneToast: (string) -> (),
	showGateToast: (string) -> (),
	showIgnitionBeat: (boolean?) -> (),
	setModePill: (boolean, boolean?, boolean?) -> (),
	setMinimalMode: (boolean) -> (),
	showLaunchReady: (boolean) -> (),
	showSpectate: (string, number, number) -> (),
	hideSpectate: () -> (),
	updateRivalPin: (string?, number?) -> (),
	updateRaceStandings: (any, any?) -> (),
	resetForLaunch: () -> (),
	showRaceSpectate: (string) -> (),
	hideRaceSpectate: () -> (),
	-- FP5 items 307/309: accessibility toggles.
	setLeftHandedMode: (boolean) -> (),
	setReduceFlashes: (boolean) -> (),
}

local function setDefaultMobileControlsVisible(visible: boolean)
	UiTheme.setTouchControlsVisible(visible)
end

function RunHudSurface.create(parent: Instance, callbacks: RunHudCallbacks): RunHudHandle
	local C = UiTheme.COLORS
	-- FP5 items 263/264: rounded-value text cache + Color3 constants
	-- allocated once here instead of every tick.
	local textCache = MobilePerf.newTextCache()
	local CROSS_WHITE = Color3.fromRGB(255, 255, 255)
	local PB_GLOW_BG = Color3.fromRGB(122, 94, 18)
	local PB_GLOW_STROKE = Color3.fromRGB(255, 240, 170)
	local FUEL_PULSE_ORANGE = Color3.fromRGB(255, 140, 70)
	local topY = UiTheme.getSafeTopInset() + 6

	local root = Instance.new("Frame")
	root.Name = "RunHudSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = parent

	-- Screen-edge vignette overlay for low fuel, impact damage, pickup flash
	local vignette = Instance.new("Frame")
	vignette.Name = "EdgeVignette"
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundColor3 = C.CRIMSON
	vignette.BackgroundTransparency = 1
	vignette.ZIndex = 1
	vignette.Parent = root
	local vigStroke = UiTheme.addStroke(vignette, C.CRIMSON, 18)
	vigStroke.Transparency = 1
	-- FP5 Section 1: center-screen reticle arcs + heat shimmer (items 1-3, 9).
	local heatShimmer = Instance.new("Frame")
	heatShimmer.Name = "HeatShimmerVignette"
	heatShimmer.Size = UDim2.fromScale(1, 0.18)
	heatShimmer.Position = UDim2.fromScale(0, 0)
	heatShimmer.BackgroundColor3 = Color3.fromRGB(255, 190, 120)
	heatShimmer.BackgroundTransparency = 1
	heatShimmer.BorderSizePixel = 0
	heatShimmer.ZIndex = 2
	heatShimmer.Parent = root

	local reticleRoot = Instance.new("Frame")
	reticleRoot.Name = "CenterReticle"
	reticleRoot.Size = UDim2.fromOffset(220, 220)
	reticleRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	reticleRoot.Position = UDim2.fromScale(0.5, 0.44)
	reticleRoot.BackgroundTransparency = 1
	reticleRoot.ZIndex = 8
	reticleRoot.Parent = root

	local function reticleRgb(rgb: { number }): Color3
		return Color3.fromRGB(
			math.floor(rgb[1] or 255),
			math.floor(rgb[2] or 255),
			math.floor(rgb[3] or 255)
		)
	end

	local RETICLE_RADIUS = 62
	local function makeArcSegment(
		arcParent: Instance,
		deg: number,
		width: number,
		height: number,
		color: Color3,
		name: string
	): Frame
		local rad = math.rad(deg)
		local seg = Instance.new("Frame")
		seg.Name = name
		seg.Size = UDim2.fromOffset(width, height)
		seg.AnchorPoint = Vector2.new(0.5, 0.5)
		seg.Position =
			UDim2.new(0.5, math.cos(rad) * RETICLE_RADIUS, 0.5, math.sin(rad) * RETICLE_RADIUS)
		seg.BackgroundColor3 = color
		seg.BackgroundTransparency = 0.86
		seg.BorderSizePixel = 0
		seg.Rotation = deg + 90
		seg.ZIndex = 8
		seg.Parent = arcParent
		UiTheme.addCorner(seg, 3)
		return seg
	end

	local fuelArcFrame = Instance.new("Frame")
	fuelArcFrame.Name = "FuelArc"
	fuelArcFrame.Size = UDim2.fromOffset(220, 220)
	fuelArcFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	fuelArcFrame.Position = UDim2.fromScale(0.5, 0.5)
	fuelArcFrame.BackgroundTransparency = 1
	fuelArcFrame.ZIndex = 8
	fuelArcFrame.Parent = reticleRoot
	local fuelArcScale = Instance.new("UIScale")
	fuelArcScale.Parent = fuelArcFrame

	local fuelArcSegs: { Frame } = {}
	for idx = 0, ReticleHud.FUEL_ARC_SEGMENTS - 1 do
		local frac = idx / (ReticleHud.FUEL_ARC_SEGMENTS - 1)
		local seg = makeArcSegment(
			fuelArcFrame,
			-90 - frac * 180,
			6,
			20,
			reticleRgb(ReticleHud.FUEL_BRIGHT_RGB),
			"FuelArcSeg_" .. tostring(idx)
		)
		table.insert(fuelArcSegs, seg)
	end

	local hullArcSegs: { Frame } = {}
	for idx = 0, ReticleHud.HULL_ARC_SEGMENTS - 1 do
		local frac = idx / (ReticleHud.HULL_ARC_SEGMENTS - 1)
		local seg = makeArcSegment(
			reticleRoot,
			-90 + frac * 180,
			6,
			20,
			reticleRgb(ReticleHud.HULL_RGB),
			"HullArcSeg_" .. tostring(idx)
		)
		table.insert(hullArcSegs, seg)
	end

	for notchIdx, notchFrac in ReticleHud.hullNotchFractions() do
		local notch = makeArcSegment(
			reticleRoot,
			-90 + notchFrac * 180,
			5,
			28,
			Color3.fromRGB(255, 255, 255),
			"HullNotch_" .. tostring(notchIdx)
		)
		notch.BackgroundTransparency = 0.15
	end

	local capArcFrame = Instance.new("Frame")
	capArcFrame.Name = "AirBrakeCapacitorArc"
	capArcFrame.Size = UDim2.fromOffset(220, 220)
	capArcFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	capArcFrame.Position = UDim2.fromScale(0.5, 0.5)
	capArcFrame.BackgroundTransparency = 1
	capArcFrame.Visible = false
	capArcFrame.ZIndex = 8
	capArcFrame.Parent = reticleRoot

	local capArcSegs: { Frame } = {}
	for idx = 0, 6 do
		local frac = idx / 6
		local seg = makeArcSegment(
			capArcFrame,
			35 + frac * 110,
			6,
			16,
			C.CYAN,
			"CapacitorArcSeg_" .. tostring(idx)
		)
		table.insert(capArcSegs, seg)
	end

	-- Crosshair ticks + center dot (items 4/5 color the ticks).
	local crossTicks: { Frame } = {}
	local crossDefs = {
		{ x = 0, y = -19, w = 3, h = 14 },
		{ x = 0, y = 19, w = 3, h = 14 },
		{ x = -19, y = 0, w = 14, h = 3 },
		{ x = 19, y = 0, w = 14, h = 3 },
	}
	for tickIdx, def in crossDefs do
		local tick = Instance.new("Frame")
		tick.Name = "CrosshairTick_" .. tostring(tickIdx)
		tick.Size = UDim2.fromOffset(def.w, def.h)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.new(0.5, def.x, 0.5, def.y)
		tick.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		tick.BorderSizePixel = 0
		tick.ZIndex = 9
		tick.Parent = reticleRoot
		UiTheme.addCorner(tick, 2)
		table.insert(crossTicks, tick)
	end
	local centerDot = Instance.new("Frame")
	centerDot.Name = "CrosshairDot"
	centerDot.Size = UDim2.fromOffset(4, 4)
	centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	centerDot.Position = UDim2.fromScale(0.5, 0.5)
	centerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	centerDot.BorderSizePixel = 0
	centerDot.ZIndex = 9
	centerDot.Parent = reticleRoot
	UiTheme.addCorner(centerDot, 2)

	-- Hitmarker diagonal ticks (animate inward per ReticleHud).
	type HitmarkTick = { frame: Frame, dx: number, dy: number }
	local hitmarkTicks: { HitmarkTick } = {}
	for _, dir in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local tick = Instance.new("Frame")
		tick.Name = "HitmarkerTick"
		tick.Size = UDim2.fromOffset(12, 3)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.new(0.5, dir[1] * 16, 0.5, dir[2] * 16)
		tick.Rotation = math.deg(math.atan2(dir[2], dir[1]))
		tick.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		tick.BorderSizePixel = 0
		tick.Visible = false
		tick.ZIndex = 10
		tick.Parent = reticleRoot
		UiTheme.addCorner(tick, 2)
		table.insert(hitmarkTicks, { frame = tick, dx = dir[1], dy = dir[2] })
	end

	-- Speed-chevron ring (item 6): UIScale expands/contracts the ring.
	local chevronRing = Instance.new("Frame")
	chevronRing.Name = "SpeedChevronRing"
	chevronRing.Size = UDim2.fromOffset(120, 120)
	chevronRing.AnchorPoint = Vector2.new(0.5, 0.5)
	chevronRing.Position = UDim2.fromScale(0.5, 0.5)
	chevronRing.BackgroundTransparency = 1
	chevronRing.ZIndex = 8
	chevronRing.Parent = reticleRoot
	local chevronScale = Instance.new("UIScale")
	chevronScale.Parent = chevronRing
	local chevronDefs = {
		{ x = 0, y = -36, glyph = "▲" },
		{ x = 0, y = 36, glyph = "▼" },
		{ x = 36, y = 0, glyph = "▶" },
		{ x = -36, y = 0, glyph = "◀" },
	}
	for _, def in chevronDefs do
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromOffset(24, 24)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Position = UDim2.new(0.5, def.x, 0.5, def.y)
		lbl.BackgroundTransparency = 1
		lbl.Font = UiTheme.FONT_DISPLAY
		lbl.Text = def.glyph
		lbl.TextColor3 = Color3.fromRGB(200, 240, 255)
		lbl.TextTransparency = 0.45
		lbl.TextSize = 15
		lbl.ZIndex = 8
		lbl.Parent = chevronRing
	end

	-- Directional impact wedges (item 10).
	local wedgeLabels: { [string]: TextLabel } = {}
	local wedgeDefs = {
		{ side = "top", x = 0, y = -56 },
		{ side = "bottom", x = 0, y = 56 },
		{ side = "left", x = -56, y = 0 },
		{ side = "right", x = 56, y = 0 },
	}
	for _, def in wedgeDefs do
		local lbl = Instance.new("TextLabel")
		lbl.Name = "ImpactWedge_" .. def.side
		lbl.Size = UDim2.fromOffset(30, 30)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Position = UDim2.new(0.5, def.x, 0.5, def.y)
		lbl.Rotation = ReticleHud.directionalWedgeRotation(def.side)
		lbl.BackgroundTransparency = 1
		lbl.Font = UiTheme.FONT_DISPLAY
		lbl.Text = "▲"
		lbl.TextColor3 = C.CRIMSON
		lbl.TextTransparency = 1
		lbl.TextSize = 22
		lbl.ZIndex = 10
		lbl.Parent = reticleRoot
		UiTheme.addTextStroke(lbl, 2)
		wedgeLabels[def.side] = lbl
	end

	-- Status stamp (item 14), CORE LOCK diamond (item 20), NEXT GATE (24),
	-- shield icon (item 22), ground ladder (item 15).
	local statusStampLabel = Instance.new("TextLabel")
	statusStampLabel.Name = "ReticleStatusStamp"
	statusStampLabel.Size = UDim2.fromOffset(240, 30)
	statusStampLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	statusStampLabel.Position = UDim2.new(0.5, 0, 0.5, 86)
	statusStampLabel.BackgroundTransparency = 1
	statusStampLabel.Font = UiTheme.FONT_ARCADE
	statusStampLabel.Text = ""
	statusStampLabel.TextColor3 = C.GOLD
	statusStampLabel.TextSize = 20
	statusStampLabel.TextTransparency = 1
	statusStampLabel.Visible = false
	statusStampLabel.ZIndex = 11
	statusStampLabel.Parent = reticleRoot
	UiTheme.addTextStroke(statusStampLabel, 3)

	local coreLockDiamond = Instance.new("TextLabel")
	coreLockDiamond.Name = "CoreLockDiamond"
	coreLockDiamond.Size = UDim2.fromOffset(170, 22)
	coreLockDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
	coreLockDiamond.Position = UDim2.new(0.5, 0, 0.5, -90)
	coreLockDiamond.BackgroundTransparency = 1
	coreLockDiamond.Font = UiTheme.FONT_DISPLAY
	coreLockDiamond.Text = "◆ CORE LOCK"
	coreLockDiamond.TextColor3 = Color3.fromRGB(80, 255, 170)
	coreLockDiamond.TextSize = 13
	coreLockDiamond.Visible = false
	coreLockDiamond.ZIndex = 9
	coreLockDiamond.Parent = reticleRoot
	UiTheme.addTextStroke(coreLockDiamond, 2)

	local nextGateLabel = Instance.new("TextLabel")
	nextGateLabel.Name = "NextGateCounter"
	nextGateLabel.Size = UDim2.fromOffset(190, 20)
	nextGateLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	nextGateLabel.Position = UDim2.new(0.5, 0, 0.5, 140)
	nextGateLabel.BackgroundTransparency = 1
	nextGateLabel.Font = UiTheme.FONT_DISPLAY
	nextGateLabel.Text = ""
	nextGateLabel.TextColor3 = Color3.fromRGB(170, 230, 255)
	nextGateLabel.TextTransparency = 0.45
	nextGateLabel.TextSize = 12
	nextGateLabel.Visible = false
	nextGateLabel.ZIndex = 9
	nextGateLabel.Parent = reticleRoot
	UiTheme.addTextStroke(nextGateLabel, 2)

	local shieldIconLabel = Instance.new("TextLabel")
	shieldIconLabel.Name = "ShieldReadyIcon"
	shieldIconLabel.Size = UDim2.fromOffset(120, 18)
	shieldIconLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	shieldIconLabel.Position = UDim2.new(0.5, 104, 0.5, 34)
	shieldIconLabel.BackgroundTransparency = 1
	shieldIconLabel.Font = UiTheme.FONT_DISPLAY
	shieldIconLabel.Text = ""
	shieldIconLabel.TextColor3 = C.CYAN
	shieldIconLabel.TextSize = 11
	shieldIconLabel.TextXAlignment = Enum.TextXAlignment.Left
	shieldIconLabel.Visible = false
	shieldIconLabel.ZIndex = 9
	shieldIconLabel.Parent = reticleRoot
	UiTheme.addTextStroke(shieldIconLabel, 2)

	local groundLadderFrame = Instance.new("Frame")
	groundLadderFrame.Name = "GroundProximityLadder"
	groundLadderFrame.Size = UDim2.fromOffset(40, 34)
	groundLadderFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	groundLadderFrame.Position = UDim2.new(0.5, 0, 0.5, 116)
	groundLadderFrame.BackgroundTransparency = 1
	groundLadderFrame.Visible = false
	groundLadderFrame.ZIndex = 9
	groundLadderFrame.Parent = reticleRoot
	local ladderTicks: { Frame } = {}
	for tickIdx = 1, 3 do
		local tick = Instance.new("Frame")
		tick.Name = "GroundLadderTick_" .. tostring(tickIdx)
		tick.Size = UDim2.fromOffset(26, 4)
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.new(0.5, 0, 0.5, (tickIdx - 2) * 10)
		tick.BackgroundColor3 = C.ORANGE
		tick.BorderSizePixel = 0
		tick.ZIndex = 9
		tick.Parent = groundLadderFrame
		UiTheme.addCorner(tick, 2)
		table.insert(ladderTicks, tick)
	end

	-- Reticle-side pickup pops (items 7/8), parented to root for tweens.
	local reticleFuelPop = Instance.new("TextLabel")
	reticleFuelPop.Name = "ReticleFuelPop"
	reticleFuelPop.Size = UDim2.fromOffset(90, 22)
	reticleFuelPop.AnchorPoint = Vector2.new(0.5, 0.5)
	reticleFuelPop.Position = UDim2.new(0.5, -136, 0.44, -14)
	reticleFuelPop.BackgroundTransparency = 1
	reticleFuelPop.Font = UiTheme.FONT_DISPLAY
	reticleFuelPop.Text = ""
	reticleFuelPop.TextColor3 = C.GREEN
	reticleFuelPop.TextSize = 15
	reticleFuelPop.TextTransparency = 1
	reticleFuelPop.Visible = false
	reticleFuelPop.ZIndex = 10
	reticleFuelPop.Parent = root
	UiTheme.addTextStroke(reticleFuelPop, 2)

	local reticleShieldPop = Instance.new("TextLabel")
	reticleShieldPop.Name = "ReticleShieldPop"
	reticleShieldPop.Size = UDim2.fromOffset(110, 22)
	reticleShieldPop.AnchorPoint = Vector2.new(0.5, 0.5)
	reticleShieldPop.Position = UDim2.new(0.5, 136, 0.44, -14)
	reticleShieldPop.BackgroundTransparency = 1
	reticleShieldPop.Font = UiTheme.FONT_DISPLAY
	reticleShieldPop.Text = ReticleHud.SHIELD_POP_TEXT
	reticleShieldPop.TextColor3 = C.CYAN
	reticleShieldPop.TextSize = 15
	reticleShieldPop.TextTransparency = 1
	reticleShieldPop.Visible = false
	reticleShieldPop.ZIndex = 10
	reticleShieldPop.Parent = root
	UiTheme.addTextStroke(reticleShieldPop, 2)

	-- 1) Top-Left: Slim FUEL capsule (v2.3 Row 102/103: 38px slim profile, crisp gas-can icon)
	local fuelCard = Instance.new("Frame")
	fuelCard.Name = "FuelCard"
	fuelCard.Size = UDim2.new(0.26, 0, 0, 38)
	fuelCard.Position = UDim2.new(0.02, 0, 0, topY)
	fuelCard.BackgroundColor3 = C.CARD_DARK
	fuelCard.BackgroundTransparency = 0.22
	fuelCard.ZIndex = 4
	fuelCard.Parent = root
	UiTheme.styleCard(fuelCard, C.ORANGE, 10, 2)

	local fuelIconWrap = UiTheme.createIcon(fuelCard, "fuel", 22)
	fuelIconWrap.Position = UDim2.fromOffset(6, 2)
	local fuelStroke = fuelCard:FindFirstChildOfClass("UIStroke") :: UIStroke

	local fuelTitle = Instance.new("TextLabel")
	fuelTitle.Name = "Title"
	fuelTitle.Size = UDim2.new(0.42, 0, 0, 16)
	fuelTitle.Position = UDim2.fromOffset(32, 3)
	fuelTitle.BackgroundTransparency = 1
	fuelTitle.Font = UiTheme.FONT_DISPLAY
	fuelTitle.Text = "FUEL"
	fuelTitle.TextColor3 = Color3.fromRGB(255, 198, 114)
	fuelTitle.TextSize = 13
	fuelTitle.TextXAlignment = Enum.TextXAlignment.Left
	fuelTitle.ZIndex = 6
	fuelTitle.Parent = fuelCard
	UiTheme.addTextStroke(fuelTitle, 2)

	local fuelWarn = Instance.new("TextLabel")
	fuelWarn.Name = "LowWarn"
	fuelWarn.Size = UDim2.fromOffset(16, 16)
	fuelWarn.Position = UDim2.fromOffset(72, 3)
	fuelWarn.BackgroundColor3 = C.CRIMSON
	fuelWarn.Font = UiTheme.FONT_DISPLAY
	fuelWarn.Text = "!"
	fuelWarn.TextColor3 = C.TEXT_WHITE
	fuelWarn.TextSize = 12
	fuelWarn.Visible = false
	fuelWarn.ZIndex = 7
	fuelWarn.Parent = fuelCard
	UiTheme.addCorner(fuelWarn, 8)

	local fuelPctLabel = Instance.new("TextLabel")
	fuelPctLabel.Name = "Pct"
	fuelPctLabel.Size = UDim2.new(0.36, 0, 0, 16)
	fuelPctLabel.Position = UDim2.new(0.62, -6, 0, 3)
	fuelPctLabel.BackgroundTransparency = 1
	fuelPctLabel.Font = UiTheme.FONT_DISPLAY
	fuelPctLabel.Text = "100%"
	fuelPctLabel.TextColor3 = C.TEXT_WHITE
	fuelPctLabel.TextSize = 18 -- FP5 item 323: primary HUD values at the 18px floor
	fuelPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	fuelPctLabel.ZIndex = 6
	fuelPctLabel.Parent = fuelCard
	UiTheme.addTextStroke(fuelPctLabel, 2)

	local fuelTrack = Instance.new("Frame")
	fuelTrack.Name = "Track"
	fuelTrack.Size = UDim2.new(1, -14, 0, 9)
	fuelTrack.Position = UDim2.fromOffset(7, 24)
	fuelTrack.BackgroundColor3 = C.PANEL_NAVY
	fuelTrack.ClipsDescendants = true
	fuelTrack.ZIndex = 5
	fuelTrack.Parent = fuelCard
	UiTheme.addCorner(fuelTrack, 5)

	local fuelFill = Instance.new("Frame")
	fuelFill.Name = "Fill"
	fuelFill.Size = UDim2.fromScale(1, 1)
	fuelFill.BackgroundColor3 = C.ORANGE
	fuelFill.BorderSizePixel = 0
	fuelFill.ZIndex = 6
	fuelFill.Parent = fuelTrack
	UiTheme.addCorner(fuelFill, 5)
	UiTheme.addSheen(fuelFill, 0.22, 0.18)

	local sputterMark = Instance.new("Frame")
	sputterMark.Name = "SputterMark15"
	sputterMark.Size = UDim2.new(0, 2, 1, 0)
	sputterMark.Position = UDim2.fromScale(0.15, 0)
	sputterMark.BackgroundColor3 = C.CRIMSON
	sputterMark.BorderSizePixel = 0
	sputterMark.ZIndex = 7
	sputterMark.Parent = fuelTrack

	-- Floating +FUEL delta anchored under Fuel bar (v2.3 Row 116/117)
	local fuelDeltaLbl = Instance.new("TextLabel")
	fuelDeltaLbl.Name = "FuelDelta"
	fuelDeltaLbl.Size = UDim2.fromOffset(104, 20)
	fuelDeltaLbl.Position = UDim2.new(0.02, 8, 0, topY + UiLayout.DELTA_POPUP_START_OFFSET)
	fuelDeltaLbl.BackgroundTransparency = 1
	fuelDeltaLbl.Font = UiTheme.FONT_DISPLAY
	fuelDeltaLbl.Text = ""
	fuelDeltaLbl.TextColor3 = C.GREEN
	fuelDeltaLbl.TextSize = 15
	fuelDeltaLbl.TextXAlignment = Enum.TextXAlignment.Left
	fuelDeltaLbl.Visible = false
	fuelDeltaLbl.ZIndex = 9
	fuelDeltaLbl.Parent = root
	UiTheme.addTextStroke(fuelDeltaLbl, 2)

	-- 2) Top-Center: Slim HULL capsule (v2.3 Row 102/103/105)
	local hullBasePos = UDim2.new(0.30, 0, 0, topY)
	local hullCard = Instance.new("Frame")
	hullCard.Name = "HullCard"
	hullCard.Size = UDim2.new(0.26, 0, 0, 38)
	hullCard.Position = hullBasePos
	hullCard.BackgroundColor3 = C.CARD_DARK
	hullCard.BackgroundTransparency = 0.22
	hullCard.ZIndex = 4
	hullCard.Parent = root
	UiTheme.styleCard(hullCard, C.CYAN, 10, 2)

	local hullIconWrap = UiTheme.createIcon(hullCard, "shield", 22)
	hullIconWrap.Position = UDim2.fromOffset(6, 2)
	local hullStroke = hullCard:FindFirstChildOfClass("UIStroke") :: UIStroke

	local hullTitle = Instance.new("TextLabel")
	hullTitle.Name = "Title"
	hullTitle.Size = UDim2.new(0.42, 0, 0, 16)
	hullTitle.Position = UDim2.fromOffset(32, 3)
	hullTitle.BackgroundTransparency = 1
	hullTitle.Font = UiTheme.FONT_DISPLAY
	hullTitle.Text = "HULL"
	hullTitle.TextColor3 = C.CYAN
	hullTitle.TextSize = 13
	hullTitle.TextXAlignment = Enum.TextXAlignment.Left
	hullTitle.ZIndex = 6
	hullTitle.Parent = hullCard
	UiTheme.addTextStroke(hullTitle, 2)

	local hullPctLabel = Instance.new("TextLabel")
	hullPctLabel.Name = "Pct"
	hullPctLabel.Size = UDim2.new(0.36, 0, 0, 16)
	hullPctLabel.Position = UDim2.new(0.62, -6, 0, 3)
	hullPctLabel.BackgroundTransparency = 1
	hullPctLabel.Font = UiTheme.FONT_DISPLAY
	hullPctLabel.Text = "100%"
	hullPctLabel.TextColor3 = C.TEXT_WHITE
	hullPctLabel.TextSize = 18 -- FP5 item 323: primary HUD values at the 18px floor
	hullPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	hullPctLabel.ZIndex = 6
	hullPctLabel.Parent = hullCard
	UiTheme.addTextStroke(hullPctLabel, 2)

	local hullTrack = Instance.new("Frame")
	hullTrack.Name = "Track"
	hullTrack.Size = UDim2.new(1, -14, 0, 9)
	hullTrack.Position = UDim2.fromOffset(7, 24)
	hullTrack.BackgroundColor3 = C.PANEL_NAVY
	hullTrack.ClipsDescendants = true
	hullTrack.ZIndex = 5
	hullTrack.Parent = hullCard
	UiTheme.addCorner(hullTrack, 5)

	local hullFill = Instance.new("Frame")
	hullFill.Name = "Fill"
	hullFill.Size = UDim2.fromScale(1, 1)
	hullFill.BackgroundColor3 = C.CYAN
	hullFill.BorderSizePixel = 0
	hullFill.ZIndex = 6
	hullFill.Parent = hullTrack
	UiTheme.addCorner(hullFill, 5)
	UiTheme.addSheen(hullFill, 0.22, 0.18)

	-- Floating +HULL delta anchored under Hull bar (never over Score pill, v2.3 Row 116/117)
	local hullDeltaLbl = Instance.new("TextLabel")
	hullDeltaLbl.Name = "HullDelta"
	hullDeltaLbl.Size = UDim2.fromOffset(104, 20)
	hullDeltaLbl.Position = UDim2.new(0.30, 8, 0, topY + UiLayout.DELTA_POPUP_START_OFFSET)
	hullDeltaLbl.BackgroundTransparency = 1
	hullDeltaLbl.Font = UiTheme.FONT_DISPLAY
	hullDeltaLbl.Text = ""
	hullDeltaLbl.TextColor3 = C.CYAN
	hullDeltaLbl.TextSize = 15
	hullDeltaLbl.TextXAlignment = Enum.TextXAlignment.Left
	hullDeltaLbl.Visible = false
	hullDeltaLbl.ZIndex = 9
	hullDeltaLbl.Parent = root
	UiTheme.addTextStroke(hullDeltaLbl, 2)

	-- 3) Top-Right: Slim SCORE + RUBBLE capsule leaving clean gap for Settings Gear on far right (v2.3 Row 4/101/103)
	local scoreCard = Instance.new("Frame")
	scoreCard.Name = "ScoreCard"
	scoreCard.Size = UDim2.new(0.30, 0, 0, 38)
	scoreCard.Position = UDim2.new(0.58, 0, 0, topY)
	scoreCard.BackgroundColor3 = C.CARD_DARK
	scoreCard.BackgroundTransparency = 0.22
	scoreCard.ZIndex = 4
	scoreCard.Parent = root
	UiTheme.styleCard(scoreCard, C.GOLD, 10, 2)

	local scoreIconWrap = UiTheme.createIcon(scoreCard, "rubble", 22)
	scoreIconWrap.Position = UDim2.fromOffset(6, 8)

	local scoreValue = Instance.new("TextLabel")
	scoreValue.Name = "Value"
	scoreValue.Size = UDim2.new(0.48, -10, 0, 24)
	scoreValue.Position = UDim2.fromOffset(32, 7)
	scoreValue.BackgroundTransparency = 1
	scoreValue.Font = UiTheme.FONT_DISPLAY
	scoreValue.Text = "0"
	scoreValue.TextColor3 = C.TEXT_WHITE
	scoreValue.TextSize = 18
	scoreValue.TextScaled = true
	scoreValue.TextXAlignment = Enum.TextXAlignment.Left
	scoreValue.ZIndex = 6
	scoreValue.Parent = scoreCard
	UiTheme.addTextStroke(scoreValue, 2)

	local rubblePill = Instance.new("TextLabel")
	rubblePill.Name = "RubblePill"
	rubblePill.Size = UDim2.new(0.42, -6, 0, 22)
	rubblePill.Position = UDim2.new(0.58, 0, 0, 8)
	rubblePill.BackgroundColor3 = Color3.fromRGB(64, 48, 12)
	rubblePill.Font = UiTheme.FONT_DISPLAY
	rubblePill.Text = "+0 RBL"
	rubblePill.TextColor3 = C.GOLD
	rubblePill.TextSize = 14 -- FP5 item 323: body floor
	rubblePill.TextScaled = true
	rubblePill.ZIndex = 6
	rubblePill.Parent = scoreCard
	UiTheme.addCorner(rubblePill, 6)
	UiTheme.addTextStroke(rubblePill, 2)

	-- Active 2x FRENZY mini-badge below Score pill (v2.3 Row 123)
	local frenzyBadge = Instance.new("TextLabel")
	frenzyBadge.Name = "FrenzyMiniBadge"
	frenzyBadge.Size = UDim2.fromOffset(92, 20)
	frenzyBadge.Position =
		UDim2.new(UiLayout.SCORE_CAPSULE_X_SCALE, 0, 0, topY + UiLayout.FRENZY_PILL_OFFSET)
	frenzyBadge.BackgroundColor3 = C.ORANGE_HEADER -- Fix Pass 4 row 22: purple reserved for Robux buttons
	frenzyBadge.Font = UiTheme.FONT_DISPLAY
	frenzyBadge.Text = "⚡ 2x FRENZY"
	frenzyBadge.TextColor3 = C.GOLD
	frenzyBadge.TextSize = 11
	frenzyBadge.Visible = false
	frenzyBadge.ZIndex = 6
	frenzyBadge.Parent = root
	UiTheme.addCorner(frenzyBadge, 6)
	UiTheme.addStroke(frenzyBadge, C.GOLD, 1.5)

	-- Live Distance + integrated speed readout tucked under Score box (Row 16)
	local distPill = Instance.new("TextLabel")
	distPill.Name = "DistanceCounter"
	distPill.Size = UDim2.new(0.24, 0, 0, 22)
	distPill.Position = UDim2.new(0.74, 0, 0, topY + 42)
	distPill.BackgroundColor3 = C.CARD_DARK
	distPill.BackgroundTransparency = 0.28
	distPill.Font = UiTheme.FONT_DISPLAY
	distPill.Text = "0m • 56 m/s"
	distPill.TextColor3 = C.TEXT_WHITE
	distPill.TextSize = 14 -- FP5 item 323: body floor
	distPill.ZIndex = 5
	distPill.Parent = root
	UiTheme.addCorner(distPill, 8)
	UiTheme.addStroke(distPill, C.BORDER_SUBTLE, 1.5)
	UiTheme.addTextStroke(distPill, 2)

	-- Fix Pass 4 rows 5/6: persistent mode pill so Daily Course (loaner,
	-- Emergency Refuel disabled) can never be a silent trap.
	local modePill = Instance.new("TextLabel")
	modePill.Name = "ModePill"
	modePill.Size = UDim2.new(0.26, 0, 0, 20)
	modePill.Position = UDim2.new(0.02, 0, 0, topY + 64)
	modePill.BackgroundColor3 = C.CARD_DARK
	modePill.BackgroundTransparency = 0.22
	modePill.Font = UiTheme.FONT_DISPLAY
	modePill.Text = "NORMAL RUN"
	modePill.TextColor3 = C.CYAN
	modePill.TextSize = 11
	modePill.TextScaled = true
	modePill.ZIndex = 5
	modePill.Parent = root
	UiTheme.addCorner(modePill, 8)
	local modePillStroke = UiTheme.addStroke(modePill, C.CYAN, 1.5)
	UiTheme.addTextStroke(modePill, 1.5)

	local function applyModePill(isCotD: boolean, isLoaner: boolean?, isRace: boolean?)
		if isRace == true then
			modePill.Text = "MULTIPLAYER RACE"
			modePill.BackgroundColor3 = C.ORANGE_DARK
			modePill.TextColor3 = C.GOLD
			modePillStroke.Color = C.GOLD
		elseif isCotD then
			modePill.Text = if isLoaner == false then "DAILY COURSE" else "DAILY COURSE • LOANER"
			modePill.BackgroundColor3 = C.ORANGE_DARK
			modePill.TextColor3 = C.GOLD
			modePillStroke.Color = C.GOLD
		else
			modePill.Text = "NORMAL RUN"
			modePill.BackgroundColor3 = C.CARD_DARK
			modePill.TextColor3 = C.CYAN
			modePillStroke.Color = C.CYAN
		end
	end

	-- FP4 Section 3 (rows 62/75/81): expanded live standings card (up to 4
	-- racer rows) with the gap-to-leader line, replacing the old 2-slot pill.
	local standingsCard = Instance.new("Frame")
	standingsCard.Name = "RaceStandingsCard"
	standingsCard.Size = UDim2.new(0.32, 0, 0, 104)
	standingsCard.Position = UDim2.new(0.66, 0, 0, topY + 76)
	standingsCard.BackgroundColor3 = C.PANEL_NAVY
	standingsCard.BackgroundTransparency = 0.14
	standingsCard.Visible = false
	standingsCard.ZIndex = 6
	standingsCard.Parent = root
	UiTheme.styleCard(standingsCard, C.GOLD, 8, 1.5)
	local standingsStroke = standingsCard:FindFirstChildOfClass("UIStroke")

	local standingsHeader = Instance.new("TextLabel")
	standingsHeader.Name = "Header"
	standingsHeader.Size = UDim2.new(1, -12, 0, 18)
	standingsHeader.Position = UDim2.fromOffset(6, 3)
	standingsHeader.BackgroundTransparency = 1
	standingsHeader.Font = UiTheme.FONT_DISPLAY
	standingsHeader.Text = "RACE STANDINGS"
	standingsHeader.TextColor3 = C.GOLD
	standingsHeader.TextSize = 12
	standingsHeader.TextXAlignment = Enum.TextXAlignment.Left
	standingsHeader.ZIndex = 7
	standingsHeader.Parent = standingsCard
	UiTheme.addTextStroke(standingsHeader, 1.5)

	local standingRowLabels: { TextLabel } = {}
	for rowIdx = 1, 4 do
		local rowLbl = Instance.new("TextLabel")
		rowLbl.Name = "StandingRow_" .. tostring(rowIdx)
		rowLbl.Size = UDim2.new(1, -12, 0, 17)
		rowLbl.Position = UDim2.fromOffset(6, 20 + (rowIdx - 1) * 17)
		rowLbl.BackgroundTransparency = 1
		rowLbl.Font = UiTheme.FONT_BOLD
		rowLbl.Text = ""
		rowLbl.TextColor3 = C.TEXT_WHITE
		rowLbl.TextSize = 12
		rowLbl.TextXAlignment = Enum.TextXAlignment.Left
		rowLbl.TextTruncate = Enum.TextTruncate.AtEnd
		rowLbl.Visible = false
		rowLbl.ZIndex = 7
		rowLbl.Parent = standingsCard
		UiTheme.addTextStroke(rowLbl, 1.5)
		table.insert(standingRowLabels, rowLbl)
	end

	local gapLabel = Instance.new("TextLabel")
	gapLabel.Name = "GapToLeader"
	gapLabel.Size = UDim2.new(1, -12, 0, 16)
	gapLabel.Position = UDim2.fromOffset(6, 86)
	gapLabel.BackgroundTransparency = 1
	gapLabel.Font = UiTheme.FONT_DISPLAY
	gapLabel.Text = ""
	gapLabel.TextColor3 = C.CYAN
	gapLabel.TextSize = 11
	gapLabel.TextXAlignment = Enum.TextXAlignment.Left
	gapLabel.TextTruncate = Enum.TextTruncate.AtEnd
	gapLabel.ZIndex = 7
	gapLabel.Parent = standingsCard
	UiTheme.addTextStroke(gapLabel, 1.5)

	-- FP5 items 131/132: drafting label under the standings card and the
	-- Rival Ahead/Behind directional pips on the top/bottom screen edges.
	local draftingLabel = Instance.new("TextLabel")
	draftingLabel.Name = "DraftingLabel"
	draftingLabel.Size = UDim2.new(0.32, 0, 0, 20)
	draftingLabel.Position = UDim2.new(0.66, 0, 0, topY + 184)
	draftingLabel.BackgroundColor3 = Color3.fromRGB(14, 48, 64)
	draftingLabel.BackgroundTransparency = 0.15
	draftingLabel.Font = UiTheme.FONT_DISPLAY
	draftingLabel.Text = "DRAFTING! SLIPSTREAM -5% FUEL"
	draftingLabel.TextColor3 = Color3.fromRGB(140, 230, 255)
	draftingLabel.TextSize = 11
	draftingLabel.TextScaled = true
	draftingLabel.Visible = false
	draftingLabel.ZIndex = 6
	draftingLabel.Parent = root
	UiTheme.addCorner(draftingLabel, 8)
	UiTheme.addStroke(draftingLabel, Color3.fromRGB(90, 200, 255), 1.5)
	UiTheme.addTextStroke(draftingLabel, 1.5)

	local function makeRivalPip(name: string, atBottom: boolean): TextLabel
		local pip = Instance.new("TextLabel")
		pip.Name = name
		pip.Size = UDim2.fromOffset(230, 24)
		pip.AnchorPoint = Vector2.new(0.5, if atBottom then 1 else 0)
		pip.Position = if atBottom
			then UDim2.new(0.5, 0, 1, -38)
			else UDim2.new(0.5, 0, 0, topY + 2)
		pip.BackgroundColor3 = Color3.fromRGB(46, 24, 8)
		pip.BackgroundTransparency = 0.18
		pip.Font = UiTheme.FONT_DISPLAY
		pip.Text = ""
		pip.TextColor3 = C.GOLD
		pip.TextSize = 12
		pip.TextScaled = true
		pip.Visible = false
		pip.ZIndex = 6
		pip.Parent = root
		UiTheme.addCorner(pip, 8)
		UiTheme.addStroke(pip, C.GOLD, 1.5)
		UiTheme.addTextStroke(pip, 1.5)
		return pip
	end
	local rivalPipTop = makeRivalPip("RivalPipTop", false)
	local rivalPipBottom = makeRivalPip("RivalPipBottom", true)

	-- Row 81: Red/Blue team badge beside the Score pill (2v2 only).
	local teamBadge = Instance.new("TextLabel")
	teamBadge.Name = "RaceTeamBadge"
	teamBadge.Size = UDim2.new(0.16, 0, 0, 20)
	teamBadge.Position = UDim2.new(0.58, 0, 0, topY + 44)
	teamBadge.BackgroundColor3 = C.CRIMSON
	teamBadge.Font = UiTheme.FONT_DISPLAY
	teamBadge.Text = "RED TEAM"
	teamBadge.TextColor3 = C.TEXT_WHITE
	teamBadge.TextSize = 11
	teamBadge.TextScaled = true
	teamBadge.Visible = false
	teamBadge.ZIndex = 6
	teamBadge.Parent = root
	UiTheme.addCorner(teamBadge, 8)
	local teamBadgeStroke = UiTheme.addStroke(teamBadge, C.GOLD, 1.5)
	UiTheme.addTextStroke(teamBadge, 1.5)

	-- Row 67: race format label under the mode pill.
	local raceKindLabel = Instance.new("TextLabel")
	raceKindLabel.Name = "RaceKindLabel"
	raceKindLabel.Size = UDim2.new(0.26, 0, 0, 20)
	raceKindLabel.Position = UDim2.new(0.02, 0, 0, topY + 88)
	raceKindLabel.BackgroundColor3 = C.CARD_DARK
	raceKindLabel.BackgroundTransparency = 0.22
	raceKindLabel.Font = UiTheme.FONT_DISPLAY
	raceKindLabel.Text = "SPRINT 2,000m"
	raceKindLabel.TextColor3 = C.GOLD
	raceKindLabel.TextSize = 11
	raceKindLabel.TextScaled = true
	raceKindLabel.Visible = false
	raceKindLabel.ZIndex = 5
	raceKindLabel.Parent = root
	UiTheme.addCorner(raceKindLabel, 8)
	UiTheme.addStroke(raceKindLabel, C.GOLD, 1.5)
	UiTheme.addTextStroke(raceKindLabel, 1.5)

	-- Row 85: sprint progress minimap strip with colored rocket pins.
	local minimap = Instance.new("Frame")
	minimap.Name = "RaceMinimap"
	minimap.Size = UDim2.new(0.36, 0, 0, 24)
	minimap.Position = UDim2.new(0.28, 0, 0, topY + 198) -- below the sonic lane (row 97)
	minimap.BackgroundColor3 = C.CARD_DARK
	minimap.BackgroundTransparency = 0.25
	minimap.Visible = false
	minimap.ZIndex = 5
	minimap.Parent = root
	UiTheme.addCorner(minimap, 8)
	UiTheme.addStroke(minimap, C.BORDER_SUBTLE, 1.5)

	local minimapTrack = Instance.new("Frame")
	minimapTrack.Name = "Track"
	minimapTrack.Size = UDim2.new(1, -24, 0, 3)
	minimapTrack.Position = UDim2.fromOffset(12, 10)
	minimapTrack.BackgroundColor3 = C.BORDER_SUBTLE
	minimapTrack.BorderSizePixel = 0
	minimapTrack.ZIndex = 6
	minimapTrack.Parent = minimap

	local minimapPins: { TextLabel } = {}
	for pinIdx = 1, 6 do
		local pin = Instance.new("TextLabel")
		pin.Name = "MinimapPin_" .. tostring(pinIdx)
		pin.Size = UDim2.fromOffset(16, 16)
		pin.AnchorPoint = Vector2.new(0.5, 0.5)
		pin.Position = UDim2.fromScale(0.06, 0.5)
		pin.BackgroundTransparency = 1
		pin.Font = UiTheme.FONT_DISPLAY
		pin.Text = "▼"
		pin.TextColor3 = C.GOLD
		pin.TextSize = 13
		pin.Visible = false
		pin.ZIndex = 7
		pin.Parent = minimap
		UiTheme.addTextStroke(pin, 1.5)
		table.insert(minimapPins, pin)
	end

	local minimapFinish = Instance.new("TextLabel")
	minimapFinish.Name = "FinishFlag"
	minimapFinish.Size = UDim2.fromOffset(30, 16)
	minimapFinish.AnchorPoint = Vector2.new(0.5, 0.5)
	minimapFinish.Position = UDim2.fromScale(0.5, 0.5)
	minimapFinish.BackgroundTransparency = 1
	minimapFinish.Font = UiTheme.FONT_DISPLAY
	minimapFinish.Text = "🏁"
	minimapFinish.TextSize = 13
	minimapFinish.ZIndex = 7
	minimapFinish.Parent = minimap

	-- Row 68: big synchronized countdown banner (3-2-1-GO!).
	local countdownLabel = Instance.new("TextLabel")
	countdownLabel.Name = "RaceCountdown"
	countdownLabel.Size = UDim2.fromOffset(220, 110)
	countdownLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	countdownLabel.Position = UDim2.fromScale(0.5, 0.36)
	countdownLabel.BackgroundTransparency = 1
	countdownLabel.Font = UiTheme.FONT_ARCADE
	countdownLabel.Text = "3"
	countdownLabel.TextColor3 = C.GOLD
	countdownLabel.TextSize = 84
	countdownLabel.Visible = false
	countdownLabel.ZIndex = 17
	countdownLabel.Parent = root
	UiTheme.addTextStroke(countdownLabel, 4)
	local countdownScale = Instance.new("UIScale")
	countdownScale.Parent = countdownLabel

	-- Row 74: spectate-remaining bar when your race ended early.
	local raceSpectateBar = Instance.new("Frame")
	raceSpectateBar.Name = "RaceSpectateBar"
	raceSpectateBar.Size = UDim2.new(0.62, 0, 0, 46)
	raceSpectateBar.AnchorPoint = Vector2.new(0.5, 1)
	raceSpectateBar.Position = UDim2.new(0.5, 0, 1, -18)
	raceSpectateBar.BackgroundColor3 = C.CARD_DARK
	raceSpectateBar.BackgroundTransparency = 0.12
	raceSpectateBar.Visible = false
	raceSpectateBar.ZIndex = 18
	raceSpectateBar.Parent = root
	UiTheme.styleCard(raceSpectateBar, C.CYAN, 10, 2)

	local raceSpectateLabel = Instance.new("TextLabel")
	raceSpectateLabel.Name = "Label"
	raceSpectateLabel.Size = UDim2.new(1, -150, 1, 0)
	raceSpectateLabel.Position = UDim2.fromOffset(12, 0)
	raceSpectateLabel.BackgroundTransparency = 1
	raceSpectateLabel.Font = UiTheme.FONT_DISPLAY
	raceSpectateLabel.Text = "SPECTATING REMAINING RACERS"
	raceSpectateLabel.TextColor3 = C.TEXT_WHITE
	raceSpectateLabel.TextSize = 13
	raceSpectateLabel.TextScaled = true
	raceSpectateLabel.TextXAlignment = Enum.TextXAlignment.Left
	raceSpectateLabel.ZIndex = 19
	raceSpectateLabel.Parent = raceSpectateBar
	UiTheme.addTextStroke(raceSpectateLabel, 2)

	local leaveRaceBtn = Instance.new("TextButton")
	leaveRaceBtn.Name = "LeaveRaceSpectateButton"
	leaveRaceBtn.Size = UDim2.fromOffset(132, 34)
	leaveRaceBtn.Position = UDim2.new(1, -142, 0.5, -17)
	leaveRaceBtn.Font = UiTheme.FONT_DISPLAY
	leaveRaceBtn.Text = "LEAVE TO HUB"
	leaveRaceBtn.TextColor3 = C.TEXT_WHITE
	leaveRaceBtn.TextSize = 13
	leaveRaceBtn.ZIndex = 19
	leaveRaceBtn.Parent = raceSpectateBar
	UiTheme.styleButton(leaveRaceBtn, C.CRIMSON, Color3.fromRGB(255, 168, 175), 8)
	UiTheme.addTextStroke(leaveRaceBtn, 2)
	leaveRaceBtn.Activated:Connect(function()
		raceSpectateBar.Visible = false
		if callbacks.onLeaveRaceSpectate ~= nil then
			callbacks.onLeaveRaceSpectate()
		end
	end)

	-- Compact Rival Distance Tracker pin on right HUD edge (Row 21)
	local rivalPin = Instance.new("Frame")
	rivalPin.Name = "RivalDistancePin"
	rivalPin.Size = UDim2.fromOffset(148, 28)
	rivalPin.AnchorPoint = Vector2.new(1, 0.5)
	rivalPin.Position = UDim2.new(1, -10, 0.36, 0)
	rivalPin.BackgroundColor3 = Color3.fromRGB(58, 38, 10)
	rivalPin.BackgroundTransparency = 0.16
	rivalPin.Visible = false
	rivalPin.ZIndex = 6
	rivalPin.Parent = root
	UiTheme.addCorner(rivalPin, 10)
	UiTheme.addStroke(rivalPin, C.GOLD, 1.5)

	local rivalText = Instance.new("TextLabel")
	rivalText.Name = "Text"
	rivalText.Size = UDim2.new(1, -12, 1, 0)
	rivalText.Position = UDim2.fromOffset(6, 0)
	rivalText.BackgroundTransparency = 1
	rivalText.Font = UiTheme.FONT_BOLD
	rivalText.Text = "▲ @Rival — 280m"
	rivalText.TextColor3 = Color3.fromRGB(255, 232, 146)
	rivalText.TextSize = 12
	rivalText.TextTruncate = Enum.TextTruncate.AtEnd
	rivalText.ZIndex = 7
	rivalText.Parent = rivalPin
	UiTheme.addTextStroke(rivalText, 1.5)

	-- Prominent bouncy Destruction Chain badge with elastic bounce & fire glow on 5x (Row 12)
	local chainBadge = Instance.new("Frame")
	chainBadge.Name = "ChainBadge"
	chainBadge.Size = UDim2.new(0.24, 0, 0, 54)
	chainBadge.Position = UDim2.new(0.74, 0, 0, topY + 192)
	chainBadge.BackgroundColor3 = C.CRIMSON
	chainBadge.Visible = false
	chainBadge.ZIndex = 6
	chainBadge.Parent = root
	UiTheme.addCorner(chainBadge, 12)
	UiTheme.addSheen(chainBadge, 0.22, 0.24)
	UiTheme.addBevel(chainBadge, C.CRIMSON, 12)
	local chainStroke = UiTheme.addStroke(chainBadge, C.GOLD, 2.5)
	local chainScale = Instance.new("UIScale")
	chainScale.Parent = chainBadge

	local chainText = Instance.new("TextLabel")
	chainText.Name = "ChainText"
	chainText.Size = UDim2.new(1, -14, 0, 30)
	chainText.Position = UDim2.fromOffset(8, 3)
	chainText.BackgroundTransparency = 1
	chainText.Font = UiTheme.FONT_ARCADE
	chainText.Text = "2x CHAIN!"
	chainText.TextColor3 = Color3.fromRGB(255, 244, 152)
	chainText.TextSize = 22
	chainText.TextScaled = true
	chainText.TextXAlignment = Enum.TextXAlignment.Left
	chainText.ZIndex = 7
	chainText.Parent = chainBadge
	UiTheme.addTextStroke(chainText, 3)

	local chainBarBg = Instance.new("Frame")
	chainBarBg.Name = "ChainBarBg"
	chainBarBg.Size = UDim2.new(1, -16, 0, 8)
	chainBarBg.Position = UDim2.fromOffset(8, 38)
	chainBarBg.BackgroundColor3 = Color3.fromRGB(80, 14, 18)
	chainBarBg.ClipsDescendants = true
	chainBarBg.ZIndex = 7
	chainBarBg.Parent = chainBadge
	UiTheme.addCorner(chainBarBg, 4)

	local chainBarFill = Instance.new("Frame")
	chainBarFill.Name = "ChainBarFill"
	chainBarFill.Size = UDim2.fromScale(1, 1)
	chainBarFill.BackgroundColor3 = C.GOLD
	chainBarFill.BorderSizePixel = 0
	chainBarFill.ZIndex = 8
	chainBarFill.Parent = chainBarBg
	UiTheme.addCorner(chainBarFill, 4)

	-- Off-screen FUEL CELL edge arrow clamped to safe middle-screen vertical band Y=0.50 (Row 7)
	local fuelChevron = Instance.new("TextLabel")
	fuelChevron.Name = "FuelChevron"
	fuelChevron.Size = UDim2.fromOffset(124, 32)
	fuelChevron.AnchorPoint = Vector2.new(0.5, 0.5)
	fuelChevron.Position = UDim2.fromScale(0.09, 0.50)
	fuelChevron.BackgroundColor3 = Color3.fromRGB(184, 78, 14)
	fuelChevron.BackgroundTransparency = 0.10
	fuelChevron.Font = UiTheme.FONT_DISPLAY
	fuelChevron.Text = "◀ FUEL CELL"
	fuelChevron.TextColor3 = Color3.fromRGB(255, 236, 168)
	fuelChevron.TextSize = 14
	fuelChevron.Visible = false
	fuelChevron.ZIndex = 7
	fuelChevron.Parent = root
	UiTheme.addCorner(fuelChevron, 10)
	UiTheme.addStroke(fuelChevron, C.ORANGE, 2)
	UiTheme.addTextStroke(fuelChevron, 2)

	-- Non-blocking mid-run CONTRACT COMPLETE! slide-in toast below HUD (Rows 1, 54)
	local contractToast = Instance.new("Frame")
	contractToast.Name = "ContractToast"
	contractToast.Size =
		UDim2.new(UiLayout.TOAST_MAX_WIDTH_SCALE, 0, 0, UiLayout.LANE_CONTRACT_HEIGHT)
	contractToast.AnchorPoint = Vector2.new(0.5, 0)
	contractToast.Position = UDim2.new(0.5, 0, 0, topY + UiLayout.LANE_CONTRACT_OFFSET)
	contractToast.BackgroundColor3 = C.GREEN_DARK
	contractToast.Visible = false
	contractToast.ZIndex = 12
	contractToast.Parent = root
	UiTheme.styleCard(contractToast, C.GREEN, 10, 2)

	local contractToastText = Instance.new("TextLabel")
	contractToastText.Size = UDim2.new(1, -16, 1, 0)
	contractToastText.Position = UDim2.fromOffset(8, 0)
	contractToastText.BackgroundTransparency = 1
	contractToastText.Font = UiTheme.FONT_DISPLAY
	contractToastText.Text = ""
	contractToastText.TextColor3 = Color3.fromRGB(196, 255, 214)
	contractToastText.TextSize = 14
	contractToastText.TextScaled = true
	contractToastText.ZIndex = 13
	contractToastText.Parent = contractToast
	UiTheme.addTextStroke(contractToastText, 2)

	-- Theme Transition subtitle, GLIDE!, SONIC BOOST!, Ignition beat, Run 1 hint (v2.3 Rows 114, 115, 118, 119, 121, 242)
	local themeSubtitle = Instance.new("TextLabel")
	themeSubtitle.Name = "ThemeTransitionSubtitle"
	themeSubtitle.Size = UDim2.new(0.56, 0, 0, 28)
	themeSubtitle.AnchorPoint = Vector2.new(0.5, 0)
	themeSubtitle.Position = UDim2.new(0.5, 0, 0, topY + UiLayout.LANE_THEME_OFFSET)
	themeSubtitle.BackgroundTransparency = 1
	themeSubtitle.Font = UiTheme.FONT_DISPLAY
	themeSubtitle.Text = ""
	themeSubtitle.TextColor3 = Color3.fromRGB(235, 246, 255)
	themeSubtitle.TextSize = 18
	themeSubtitle.Visible = false
	themeSubtitle.ZIndex = 10
	themeSubtitle.Parent = root
	UiTheme.addTextStroke(themeSubtitle, 2.5)

	-- Row 99: dedicated sonic slot below the theme/milestone slot so speed
	-- callouts can never smear over a milestone banner (milestone outranks).
	local sonicLabel = Instance.new("TextLabel")
	sonicLabel.Name = "SonicBoostLabel"
	sonicLabel.Size = UDim2.new(0.40, 0, 0, UiLayout.LANE_SONIC_HEIGHT)
	sonicLabel.AnchorPoint = Vector2.new(0.5, 0)
	sonicLabel.Position = UDim2.new(0.5, 0, 0, topY + UiLayout.LANE_SONIC_OFFSET)
	sonicLabel.BackgroundTransparency = 1
	sonicLabel.Font = UiTheme.FONT_DISPLAY
	sonicLabel.Text = "SONIC BOOST!"
	sonicLabel.TextColor3 = C.CYAN
	sonicLabel.TextSize = 15
	sonicLabel.Visible = false
	sonicLabel.ZIndex = 10
	sonicLabel.Parent = root
	UiTheme.addTextStroke(sonicLabel, 2.5)

	local glideBadge = Instance.new("TextLabel")
	glideBadge.Name = "GlideIndicator"
	glideBadge.Size = UDim2.fromOffset(146, 30)
	glideBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	glideBadge.Position = UDim2.new(0.5, 0, 0, topY + 240) -- below the notification lane (row 97)
	glideBadge.BackgroundColor3 = C.ORANGE_DARK
	glideBadge.BackgroundTransparency = 0.15
	glideBadge.Font = UiTheme.FONT_ARCADE
	glideBadge.Text = "GLIDE!"
	glideBadge.TextColor3 = C.GOLD
	glideBadge.TextSize = 20
	glideBadge.Visible = false
	glideBadge.ZIndex = 11
	glideBadge.Parent = root
	UiTheme.addCorner(glideBadge, 10)
	UiTheme.addStroke(glideBadge, C.ORANGE, 2)
	UiTheme.addTextStroke(glideBadge, 2)

	local ignitionBanner = Instance.new("TextLabel")
	ignitionBanner.Name = "IgnitionBanner"
	ignitionBanner.Size = UDim2.fromOffset(320, 64)
	ignitionBanner.AnchorPoint = Vector2.new(0.5, 0.5)
	ignitionBanner.Position = UDim2.fromScale(0.5, 0.42)
	ignitionBanner.BackgroundTransparency = 1
	ignitionBanner.Font = UiTheme.FONT_ARCADE
	ignitionBanner.Text = "IGNITION!"
	ignitionBanner.TextColor3 = C.GOLD
	ignitionBanner.TextSize = 44
	ignitionBanner.Visible = false
	ignitionBanner.ZIndex = 16
	ignitionBanner.Parent = root
	UiTheme.addTextStroke(ignitionBanner, 4)

	-- FP5 item 316: rotating TIP line on the 1s launch transition.
	local launchTipLabel = Instance.new("TextLabel")
	launchTipLabel.Name = "LaunchTipLabel"
	launchTipLabel.Size = UDim2.fromOffset(460, 22)
	launchTipLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	launchTipLabel.Position = UDim2.new(0.5, 0, 0.42, 46)
	launchTipLabel.BackgroundTransparency = 1
	launchTipLabel.Font = UiTheme.FONT_BOLD
	launchTipLabel.Text = "TIP: Feather Air-Brake to snipe Cores!"
	launchTipLabel.TextColor3 = Color3.fromRGB(210, 246, 255)
	launchTipLabel.TextSize = 14
	launchTipLabel.Visible = false
	launchTipLabel.ZIndex = 16
	launchTipLabel.Parent = root
	UiTheme.addTextStroke(launchTipLabel, 2)
	local launchTipCounter = 0
	local launchTipNonce = 0

	local onboardingHint = Instance.new("TextLabel")
	onboardingHint.Name = "OnboardingHint"
	onboardingHint.Size = UDim2.new(0.52, 0, 0, 32)
	onboardingHint.AnchorPoint = Vector2.new(0.5, 0)
	onboardingHint.Position =
		UDim2.new(0.5, 0, 0, topY + UiLayout.LANE_SONIC_OFFSET + UiLayout.LANE_SONIC_HEIGHT + 6)
	onboardingHint.BackgroundColor3 = C.GREEN_DARK
	onboardingHint.BackgroundTransparency = 0.18
	onboardingHint.Font = UiTheme.FONT_DISPLAY
	onboardingHint.Text = "SMASH THROUGH GLASS FOR RUBBLE!"
	onboardingHint.TextColor3 = Color3.fromRGB(210, 255, 224)
	onboardingHint.TextSize = 15
	onboardingHint.Visible = false
	onboardingHint.ZIndex = 12
	onboardingHint.Parent = root
	UiTheme.addCorner(onboardingHint, 10)
	UiTheme.addStroke(onboardingHint, C.GREEN, 2)
	UiTheme.addTextStroke(onboardingHint, 2)

	-- Floating/Dynamic Left-Half Steer Stick anywhere on left half, fades when idle (v2.3 Row 110)
	local steerZone = Instance.new("Frame")
	steerZone.Name = "SteerTouchZone"
	steerZone.Size = UDim2.fromScale(0.50, 0.80)
	steerZone.Position = UDim2.fromScale(0, 0.20)
	steerZone.BackgroundTransparency = 1
	steerZone.ZIndex = 3
	steerZone.Parent = root

	local stickHomePos = UDim2.new(0, 88, 1, -94)
	local stickBase = Instance.new("Frame")
	stickBase.Name = "SteerStick"
	stickBase.Size = UDim2.fromOffset(120, 120)
	stickBase.AnchorPoint = Vector2.new(0.5, 0.5)
	stickBase.Position = stickHomePos
	stickBase.BackgroundColor3 = Color3.fromRGB(32, 42, 58)
	stickBase.BackgroundTransparency = UiLayout.STEER_STICK_IDLE_TRANSPARENCY
	stickBase.ZIndex = 4
	stickBase.Parent = root
	UiTheme.addCorner(stickBase, 60)
	UiTheme.addStroke(stickBase, Color3.fromRGB(204, 218, 238), 2)
	-- FP5 item 312: tablet cap so the stick never bloats on iPad.
	local stickCap = Instance.new("UISizeConstraint")
	local stickCapW, stickCapH = Ftue.cappedButtonSize("steer_stick", 120, 120)
	stickCap.MaxSize = Vector2.new(stickCapW, stickCapH)
	stickCap.Parent = stickBase

	local stickKnob = Instance.new("Frame")
	stickKnob.Name = "Knob"
	stickKnob.Size = UDim2.fromOffset(50, 50)
	stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	stickKnob.Position = UDim2.fromScale(0.5, 0.5)
	stickKnob.BackgroundColor3 = Color3.fromRGB(232, 240, 252)
	stickKnob.ZIndex = 5
	stickKnob.Parent = stickBase
	UiTheme.addCorner(stickKnob, 25)
	UiTheme.addSheen(stickKnob, 0.20, 0.22)
	UiTheme.addStroke(stickKnob, C.CYAN, 2)

	local stickLabel = Instance.new("TextLabel")
	stickLabel.Name = "Label"
	stickLabel.Size = UDim2.fromOffset(132, 18)
	stickLabel.Position = UDim2.new(0, -4, 1, 4)
	stickLabel.BackgroundTransparency = 1
	stickLabel.Font = UiTheme.FONT_DISPLAY
	stickLabel.Text = "DRAG TO STEER"
	stickLabel.TextColor3 = C.TEXT_WHITE
	stickLabel.TextSize = 12
	stickLabel.ZIndex = 5
	stickLabel.Parent = stickBase
	UiTheme.addTextStroke(stickLabel, 2)

	-- FP5 item 303: translucent thumb-drag ghost (Run 1 only, 2s window).
	local thumbGhost = Instance.new("Frame")
	thumbGhost.Name = "ThumbDragGhost"
	thumbGhost.Size = UDim2.fromOffset(64, 64)
	thumbGhost.AnchorPoint = Vector2.new(0.5, 0.5)
	thumbGhost.Position = stickHomePos
	thumbGhost.BackgroundColor3 = Color3.fromRGB(32, 42, 58)
	thumbGhost.BackgroundTransparency = 0.65
	thumbGhost.Visible = false
	thumbGhost.ZIndex = 6
	thumbGhost.Parent = root
	UiTheme.addCorner(thumbGhost, 32)
	UiTheme.addStroke(thumbGhost, Color3.fromRGB(204, 218, 238), 2)
	local thumbGhostIcon = Instance.new("TextLabel")
	thumbGhostIcon.Name = "GhostIcon"
	thumbGhostIcon.Size = UDim2.fromOffset(40, 36)
	thumbGhostIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	thumbGhostIcon.Position = UDim2.fromScale(0.5, 0.40)
	thumbGhostIcon.BackgroundTransparency = 1
	thumbGhostIcon.Font = UiTheme.FONT_DISPLAY
	thumbGhostIcon.Text = "☝"
	thumbGhostIcon.TextColor3 = C.TEXT_WHITE
	thumbGhostIcon.TextSize = 28
	thumbGhostIcon.TextTransparency = 0.25
	thumbGhostIcon.ZIndex = 7
	thumbGhostIcon.Parent = thumbGhost
	local thumbGhostLabel = Instance.new("TextLabel")
	thumbGhostLabel.Name = "GhostLabel"
	thumbGhostLabel.Size = UDim2.fromOffset(56, 16)
	thumbGhostLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	thumbGhostLabel.Position = UDim2.fromScale(0.5, 0.74)
	thumbGhostLabel.BackgroundTransparency = 1
	thumbGhostLabel.Font = UiTheme.FONT_DISPLAY
	thumbGhostLabel.Text = "DRAG"
	thumbGhostLabel.TextColor3 = C.TEXT_WHITE
	thumbGhostLabel.TextSize = 12
	thumbGhostLabel.TextTransparency = 0.25
	thumbGhostLabel.ZIndex = 7
	thumbGhostLabel.Parent = thumbGhost
	local ghostNonce = 0
	local ghostTween: Tween? = nil
	local function hideThumbGhost()
		ghostNonce += 1
		thumbGhost.Visible = false
		if ghostTween ~= nil then
			ghostTween:Cancel() -- createTween destroys it on completion
			ghostTween = nil
		end
	end
	local function showThumbGhost()
		ghostNonce += 1
		local myGhost = ghostNonce
		thumbGhost.Visible = true
		if ghostTween ~= nil then
			ghostTween:Cancel()
			ghostTween = nil
		end
		local homePos = thumbGhost.Position
		local dragTween = createTween(
			thumbGhost,
			TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{
				Position = UDim2.new(
					homePos.X.Scale,
					homePos.X.Offset + Ftue.GHOST_RADIUS_PX,
					homePos.Y.Scale,
					homePos.Y.Offset
				),
			}
		)
		ghostTween = dragTween
		dragTween:Play()
		task.delay(Ftue.GHOST_SECONDS, function()
			if ghostNonce == myGhost then
				hideThumbGhost()
			end
		end)
	end

	local activeStickInput: InputObject? = nil
	local stickOrigin = Vector2.zero
	local function updateStickFromPos(pos: Vector3)
		local radius = 52
		local dx = pos.X - stickOrigin.X
		local dy = pos.Y - stickOrigin.Y
		local dist = math.sqrt(dx * dx + dy * dy)
		if dist > radius then
			dx = dx / dist * radius
			dy = dy / dist * radius
		end
		stickKnob.Position = UDim2.new(0.5, math.floor(dx), 0.5, math.floor(dy))
		callbacks.onTouchSteer(dx / radius, -dy / radius)
	end

	steerZone.InputBegan:Connect(function(input: InputObject)
		if
			activeStickInput == nil
			and (
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			activeStickInput = input
			stickLabel.Visible = false
			hideThumbGhost() -- FP5 item 303: gone the instant they touch
			stickOrigin = Vector2.new(input.Position.X, input.Position.Y)
			stickBase.Position =
				UDim2.fromOffset(math.floor(stickOrigin.X), math.floor(stickOrigin.Y))
			stickBase.BackgroundTransparency = UiLayout.STEER_STICK_ACTIVE_TRANSPARENCY
			updateStickFromPos(input.Position)
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if activeStickInput ~= nil and input == activeStickInput then
			updateStickFromPos(input.Position)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if activeStickInput ~= nil and input == activeStickInput then
			activeStickInput = nil
			stickBase.Position = stickHomePos
			stickBase.BackgroundTransparency = UiLayout.STEER_STICK_IDLE_TRANSPARENCY
			stickKnob.Position = UDim2.fromScale(0.5, 0.5)
			callbacks.onTouchSteer(0, 0)
		end
	end)

	-- Bottom-Right Thumb Arc: THROTTLE with clean live speed bar (v2.3 Row 111/112/118)
	local throttleBtn = Instance.new("TextButton")
	throttleBtn.Name = "ThrottleButton"
	throttleBtn.Size = UDim2.fromOffset(152, 74)
	throttleBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	throttleBtn.Position = UDim2.new(1, -96, 1, -152)
	throttleBtn.Text = ""
	throttleBtn.ZIndex = 5
	throttleBtn.Parent = root
	local throttleScale =
		UiTheme.styleButton(throttleBtn, C.ORANGE, Color3.fromRGB(255, 224, 180), 16)
	local throttleStroke = throttleBtn:FindFirstChildOfClass("UIStroke") :: UIStroke
	-- FP5 item 312: tablet cap for THROTTLE.
	local throttleCap = Instance.new("UISizeConstraint")
	local throttleCapW, throttleCapH = Ftue.cappedButtonSize("throttle", 152, 74)
	throttleCap.MaxSize = Vector2.new(throttleCapW, throttleCapH)
	throttleCap.Parent = throttleBtn

	local throttleIcon = UiTheme.createIcon(throttleBtn, "throttle", 26)
	throttleIcon.Position = UDim2.fromOffset(12, 14)

	local throttleLbl = Instance.new("TextLabel")
	throttleLbl.Size = UDim2.new(1, -46, 0, 32)
	throttleLbl.Position = UDim2.fromOffset(40, 12)
	throttleLbl.BackgroundTransparency = 1
	throttleLbl.Font = UiTheme.FONT_DISPLAY
	throttleLbl.Text = "THROTTLE"
	throttleLbl.TextColor3 = C.TEXT_WHITE
	throttleLbl.TextSize = 20
	throttleLbl.TextXAlignment = Enum.TextXAlignment.Left
	throttleLbl.ZIndex = 7
	throttleLbl.Parent = throttleBtn
	UiTheme.addTextStroke(throttleLbl, 2.5)

	-- Sleek live speed fill bar on THROTTLE (removes cramped M0.8 sub-text clutter, v2.3 Row 112/118)
	local speedBarBg = Instance.new("Frame")
	speedBarBg.Name = "SpeedArcTrack"
	speedBarBg.Size = UDim2.new(1, -24, 0, 7)
	speedBarBg.Position = UDim2.new(0, 12, 1, -18)
	speedBarBg.BackgroundColor3 = Color3.fromRGB(108, 42, 10)
	speedBarBg.ClipsDescendants = true
	speedBarBg.ZIndex = 7
	speedBarBg.Parent = throttleBtn
	UiTheme.addCorner(speedBarBg, 4)

	local speedBarFill = Instance.new("Frame")
	speedBarFill.Name = "SpeedArcFill"
	speedBarFill.Size = UDim2.fromScale(0.35, 1)
	speedBarFill.BackgroundColor3 = C.GOLD
	speedBarFill.BorderSizePixel = 0
	speedBarFill.ZIndex = 8
	speedBarFill.Parent = speedBarBg
	UiTheme.addCorner(speedBarFill, 4)

	local throttleHeld = false
	local throttlePressClock = 0
	local function setThrottleVisual(active: boolean)
		throttleHeld = active
		if active then
			throttlePressClock = os.clock()
		end
		createTween(
			throttleScale,
			TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = if active then 0.94 else 1.0 }
		):Play()
		throttleBtn.BackgroundColor3 = if active then Color3.fromRGB(255, 152, 34) else C.ORANGE
		throttleStroke.Thickness = if active then 3.5 else 2
		throttleStroke.Color = if active
			then Color3.fromRGB(255, 255, 220)
			else Color3.fromRGB(255, 224, 180)
	end

	throttleBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			setThrottleVisual(true)
			callbacks.onTouchThrottle(true)
		end
	end)
	throttleBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			setThrottleVisual(false)
			callbacks.onTouchThrottle(false)
		end
	end)

	-- AIR-BRAKE button lower-right with generous thumb separation (v2.3 Row 111/112)
	local brakeBtn = Instance.new("TextButton")
	brakeBtn.Name = "AirBrakeButton"
	brakeBtn.Size = UDim2.fromOffset(152, 64)
	brakeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	brakeBtn.Position = UDim2.new(1, -112, 1, -56)
	brakeBtn.Text = ""
	brakeBtn.ZIndex = 5
	brakeBtn.Parent = root
	local brakeScale =
		UiTheme.styleButton(brakeBtn, C.BLUE_BRAKE, Color3.fromRGB(168, 224, 255), 16)
	local brakeStroke = brakeBtn:FindFirstChildOfClass("UIStroke") :: UIStroke
	-- FP5 item 312: tablet cap for AIR-BRAKE.
	local brakeCap = Instance.new("UISizeConstraint")
	local brakeCapW, brakeCapH = Ftue.cappedButtonSize("air_brake", 152, 64)
	brakeCap.MaxSize = Vector2.new(brakeCapW, brakeCapH)
	brakeCap.Parent = brakeBtn

	local brakeIcon = UiTheme.createIcon(brakeBtn, "air_brake", 24)
	brakeIcon.Position = UDim2.fromOffset(12, 20)

	local brakeLbl = Instance.new("TextLabel")
	brakeLbl.Size = UDim2.new(1, -46, 0, 30)
	brakeLbl.Position = UDim2.fromOffset(40, 17)
	brakeLbl.BackgroundTransparency = 1
	brakeLbl.Font = UiTheme.FONT_DISPLAY
	brakeLbl.Text = "AIR-BRAKE"
	brakeLbl.TextColor3 = C.TEXT_WHITE
	brakeLbl.TextSize = 18
	brakeLbl.TextXAlignment = Enum.TextXAlignment.Left
	brakeLbl.ZIndex = 7
	brakeLbl.Parent = brakeBtn
	UiTheme.addTextStroke(brakeLbl, 2.5)

	local overheatedLabel = Instance.new("TextLabel")
	overheatedLabel.Name = "OverheatedFlash"
	overheatedLabel.Size = UDim2.fromOffset(140, 24)
	overheatedLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	overheatedLabel.Position = UDim2.fromScale(0.5, 0.5)
	overheatedLabel.BackgroundTransparency = 1
	overheatedLabel.Font = UiTheme.FONT_DISPLAY
	overheatedLabel.Text = "OVERHEATED!"
	overheatedLabel.TextColor3 = C.CRIMSON
	overheatedLabel.TextSize = 16
	overheatedLabel.Visible = false
	overheatedLabel.ZIndex = 9
	overheatedLabel.Parent = brakeBtn
	UiTheme.addTextStroke(overheatedLabel, 2.5)

	local brakeFlaps = Instance.new("TextLabel")
	brakeFlaps.Name = "AirBrakeFlaps"
	brakeFlaps.Size = UDim2.fromOffset(44, 24)
	brakeFlaps.Position = UDim2.new(0.5, -22, 1, -18)
	brakeFlaps.BackgroundTransparency = 1
	brakeFlaps.Font = UiTheme.FONT_DISPLAY
	brakeFlaps.Text = "\u{25C0}\u{25B6}"
	brakeFlaps.TextColor3 = Color3.fromRGB(220, 248, 255)
	brakeFlaps.TextSize = 12
	brakeFlaps.Visible = false
	brakeFlaps.ZIndex = 8
	brakeFlaps.Parent = brakeBtn
	UiTheme.addTextStroke(brakeFlaps, 2)
	local brakeFlapTween: Tween? = nil

	local function setBrakeVisual(active: boolean)
		brakeFlaps.Visible = active
		if brakeFlapTween ~= nil then
			brakeFlapTween:Cancel()
			brakeFlapTween = nil
		end
		if active then
			brakeFlaps.Position = UDim2.new(0.5, -22, 1, -18)
			local flapTween = createTween(
				brakeFlaps,
				TweenInfo.new(0.16, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Position = UDim2.new(0.5, -15, 1, -18) }
			)
			brakeFlapTween = flapTween
			flapTween:Play()
		end
		createTween(
			brakeScale,
			TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = if active then 0.94 else 1.0 }
		):Play()
		brakeBtn.BackgroundColor3 = if active then C.CYAN else C.BLUE_BRAKE
		brakeStroke.Thickness = if active then 3.5 else 2
		brakeStroke.Color = if active
			then Color3.fromRGB(220, 248, 255)
			else Color3.fromRGB(168, 224, 255)
	end

	brakeBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
		then
			setBrakeVisual(true)
			callbacks.onTouchAirBrake(true)
		end
	end)
	brakeBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
		then
			setBrakeVisual(false)
			callbacks.onTouchAirBrake(false)
		end
	end)

	-- Launch Ready / TAP TO LAUNCH overlay
	local launchOverlay = Instance.new("TextButton")
	launchOverlay.Name = "TapToLaunchOverlay"
	launchOverlay.Size = UDim2.fromOffset(300, 72)
	launchOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	launchOverlay.Position = UDim2.fromScale(0.5, 0.72)
	launchOverlay.Font = UiTheme.FONT_ARCADE
	launchOverlay.Text = "TAP TO LAUNCH!"
	launchOverlay.TextColor3 = C.TEXT_WHITE
	launchOverlay.TextSize = 26
	launchOverlay.Visible = false
	launchOverlay.ZIndex = 18
	launchOverlay.Parent = root
	UiTheme.styleButton(launchOverlay, C.GREEN, Color3.fromRGB(190, 255, 210), 16)
	UiTheme.addTextStroke(launchOverlay, 2.5)
	launchOverlay.Activated:Connect(function()
		launchOverlay.Visible = false
		if callbacks.onTapToLaunch ~= nil then
			callbacks.onTapToLaunch()
		end
	end)

	-- Compact Spectate Bar
	local spectateBar = Instance.new("Frame")
	spectateBar.Name = "SpectateBar"
	spectateBar.Size = UDim2.new(0.54, 0, 0, 50)
	spectateBar.AnchorPoint = Vector2.new(0.5, 0)
	spectateBar.Position = UDim2.new(0.5, 0, 0, topY)
	spectateBar.BackgroundColor3 = C.CARD_DARK
	spectateBar.Visible = false
	spectateBar.ZIndex = 20
	spectateBar.Parent = parent
	UiTheme.styleCard(spectateBar, C.CYAN, 12, 2)

	local specLabel = Instance.new("TextLabel")
	specLabel.Name = "TargetLabel"
	specLabel.Size = UDim2.new(1, -252, 1, 0)
	specLabel.Position = UDim2.fromOffset(14, 0)
	specLabel.BackgroundTransparency = 1
	specLabel.Font = UiTheme.FONT_DISPLAY
	specLabel.Text = "SPECTATING"
	specLabel.TextColor3 = C.TEXT_WHITE
	specLabel.TextSize = 16
	specLabel.TextXAlignment = Enum.TextXAlignment.Left
	specLabel.ZIndex = 21
	specLabel.Parent = spectateBar
	UiTheme.addTextStroke(specLabel, 2)

	local specPrevBtn = Instance.new("TextButton")
	specPrevBtn.Name = "SpectatePrevButton"
	specPrevBtn.Size = UDim2.fromOffset(58, 34)
	specPrevBtn.Position = UDim2.new(1, -244, 0.5, -17)
	specPrevBtn.Font = UiTheme.FONT_DISPLAY
	specPrevBtn.Text = "◀ PREV"
	specPrevBtn.TextColor3 = C.TEXT_WHITE
	specPrevBtn.TextSize = 12
	specPrevBtn.ZIndex = 21
	specPrevBtn.Parent = spectateBar
	UiTheme.styleButton(specPrevBtn, C.CARD_ROW, C.CYAN, 8)
	specPrevBtn.Activated:Connect(function()
		if callbacks.onSpectatePrev ~= nil then
			callbacks.onSpectatePrev()
		end
	end)

	local specNextBtn = Instance.new("TextButton")
	specNextBtn.Name = "SpectateNextButton"
	specNextBtn.Size = UDim2.fromOffset(58, 34)
	specNextBtn.Position = UDim2.new(1, -180, 0.5, -17)
	specNextBtn.Font = UiTheme.FONT_DISPLAY
	specNextBtn.Text = "NEXT ▶"
	specNextBtn.TextColor3 = C.TEXT_WHITE
	specNextBtn.TextSize = 12
	specNextBtn.ZIndex = 21
	specNextBtn.Parent = spectateBar
	UiTheme.styleButton(specNextBtn, C.CARD_ROW, C.CYAN, 8)
	specNextBtn.Activated:Connect(function()
		if callbacks.onSpectateNext ~= nil then
			callbacks.onSpectateNext()
		end
	end)

	local exitSpecBtn = Instance.new("TextButton")
	exitSpecBtn.Name = "ExitSpectate"
	exitSpecBtn.Size = UDim2.fromOffset(118, 34)
	exitSpecBtn.Position = UDim2.new(1, -126, 0.5, -17)
	exitSpecBtn.Font = UiTheme.FONT_DISPLAY
	exitSpecBtn.Text = "STOP SPECTATING"
	exitSpecBtn.TextColor3 = C.TEXT_WHITE
	exitSpecBtn.TextSize = 13
	exitSpecBtn.ZIndex = 21
	exitSpecBtn.Parent = spectateBar
	UiTheme.styleButton(exitSpecBtn, C.CRIMSON, Color3.fromRGB(255, 165, 172), 8)
	exitSpecBtn.Activated:Connect(function()
		callbacks.onExitSpectate()
	end)

	local lastChainMult = 1
	local lastCountdownWhole = 0
	local countdownNonce = 0
	local lastChainHits = 0
	local lastThemeId = ""
	local sonicBoostTriggered = false
	local toastNonce = 0
	local themeNonce = 0
	local minimalHudMode = false
	local milestonePriorityUntil = 0
	local milestoneNonce = 0
	local capacitorState = ReticleHud.newCapacitorState()
	local lastReticleTickClock = 0
	local hitmarkerStartClock = -10
	local hitmarkerKindNow = "hit"
	local hitmarkerIsCoreNow = false
	local wedgeSideNow = ""
	local wedgeUntilClock = 0
	local stampUntilClock = 0
	local pbWasAbove = false
	local pbGlowUntilClock = 0
	local flightDimmedNow = false
	local reticleLastMaxFuel = 100
	local activeCallouts: { [string]: number } = {}

	local THEME_DISPLAY_NAMES: { [string]: string } = {
		suburbia = "ENTERING SUBURBIA",
		main_street = "ENTERING MAIN STREET",
		construction = "ENTERING CONSTRUCTION ZONE",
		downtown = "ENTERING DOWNTOWN",
		landmark = "ENTERING LANDMARK DISTRICT",
	}

	-- FP5 Section 1 helpers: flight dimming (item 12), callout budget
	-- (item 25), status stamps (item 14) and reticle pickup pops (7/8).
	local function applyFlightDim()
		local op = ReticleHud.nonEssentialOpacity(flightDimmedNow)
		local distBase = if minimalHudMode then 0.72 else 0.28
		distPill.BackgroundTransparency = 1 - (1 - distBase) * op
		distPill.TextTransparency = 1 - op
		modePill.BackgroundTransparency = 1 - (1 - 0.22) * op
		modePill.TextTransparency = 1 - op
	end

	local function claimCallout(kind: string, duration: number): boolean
		local now = os.clock()
		for activeKind, expiry in activeCallouts do
			if now >= expiry then
				activeCallouts[activeKind] = nil
			end
		end
		local kinds: { string } = {}
		for activeKind in activeCallouts do
			table.insert(kinds, activeKind)
		end
		local resolution = ReticleHud.resolveCalloutBudget(kinds, kind)
		if resolution.allow == false then
			return false
		end
		if resolution.evict ~= nil then
			local evicted = resolution.evict :: string
			activeCallouts[evicted] = nil
			if evicted == "contract" or evicted == "gate" then
				contractToast.Visible = false
				toastNonce += 1
			elseif evicted == "district" or evicted == "theme" then
				themeSubtitle.Visible = false
				themeNonce += 1
			end
		end
		activeCallouts[kind] = now + duration
		return true
	end

	local function releaseCallout(kind: string)
		activeCallouts[kind] = nil
	end

	local function showStatusStamp(text: string)
		if ReticleHud.isStatusStamp(text) == false then
			return
		end
		statusStampLabel.Text = text
		statusStampLabel.TextTransparency = 0
		statusStampLabel.Visible = true
		stampUntilClock = os.clock() + ReticleHud.STATUS_STAMP_SECONDS
	end

	local function showReticleFuelPop(text: string)
		reticleFuelPop.Text = text
		reticleFuelPop.TextTransparency = 0
		reticleFuelPop.Visible = true
		reticleFuelPop.Position = UDim2.new(0.5, -136, 0.44, -14)
		createTween(
			reticleFuelPop,
			TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.5, -136, 0.44, -36), TextTransparency = 1 }
		):Play()
	end

	local function showReticleShieldPop()
		reticleShieldPop.TextTransparency = 0
		reticleShieldPop.Visible = true
		reticleShieldPop.Position = UDim2.new(0.5, 136, 0.44, -14)
		createTween(
			reticleShieldPop,
			TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0.5, 136, 0.44, -36), TextTransparency = 1 }
		):Play()
	end

	-- Row 60: wipe every HUD value back to launch defaults so a fresh run can
	-- never flash the previous run's stale meters for a frame.
	local function resetHudForLaunch()
		textCache = MobilePerf.newTextCache()
		fuelFill.Size = UDim2.fromScale(1, 1)
		fuelPctLabel.Text = "100%"
		fuelFill.BackgroundColor3 = C.ORANGE
		fuelStroke.Color = C.ORANGE
		fuelWarn.Visible = false
		hullFill.Size = UDim2.fromScale(1, 1)
		hullPctLabel.Text = "100%"
		hullFill.BackgroundColor3 = C.CYAN
		scoreValue.Text = "0"
		rubblePill.Text = "+0 RBL"
		distPill.Text = "0m"
		speedBarFill.Size = UDim2.fromScale(0.35, 1)
		throttleHeld = false
		chainBadge.Visible = false
		lastChainMult = 1
		lastChainHits = 0
		lastThemeId = ""
		sonicBoostTriggered = false
		standingsCard.Visible = false
		teamBadge.Visible = false
		raceKindLabel.Visible = false
		minimap.Visible = false
		countdownLabel.Visible = false
		lastCountdownWhole = 0
		countdownNonce += 1
		raceSpectateBar.Visible = false
		fuelChevron.Visible = false
		rivalPin.Visible = false
		frenzyBadge.Visible = false
		glideBadge.Visible = false
		ignitionBanner.Visible = false
		contractToast.Visible = false
		sonicLabel.Visible = false
		fuelDeltaLbl.Visible = false
		hullDeltaLbl.Visible = false
		themeSubtitle.Visible = false
		onboardingHint.Visible = false
		thumbGhost.Visible = false
		launchTipLabel.Visible = false
		vigStroke.Transparency = 1
		vignette.BackgroundTransparency = 1
		capacitorState = ReticleHud.newCapacitorState()
		lastReticleTickClock = 0
		hitmarkerStartClock = -10
		hitmarkerKindNow = "hit"
		wedgeSideNow = ""
		wedgeUntilClock = 0
		stampUntilClock = 0
		statusStampLabel.Visible = false
		statusStampLabel.TextTransparency = 1
		pbWasAbove = false
		pbGlowUntilClock = 0
		table.clear(activeCallouts)
		heatShimmer.BackgroundTransparency = 1
		capArcFrame.Visible = false
		coreLockDiamond.Visible = false
		nextGateLabel.Visible = false
		shieldIconLabel.Visible = false
		groundLadderFrame.Visible = false
		reticleFuelPop.Visible = false
		reticleShieldPop.Visible = false
		overheatedLabel.Visible = false
		chainText.TextTransparency = 0
		chainBadge.BackgroundTransparency = 0
		for _, wedgeLbl in wedgeLabels do
			wedgeLbl.TextTransparency = 1
		end
		for _, hitTick in hitmarkTicks do
			hitTick.frame.Visible = false
		end
		applyFlightDim()
		for _, rowLbl in standingRowLabels do
			rowLbl.Visible = false
			rowLbl.Text = ""
		end
		gapLabel.Text = ""
		for _, pin in minimapPins do
			pin.Visible = false
		end
	end

	-- FP5 items 307/309: accessibility state owned by this surface.
	local leftHandedNow = false
	local reduceFlashesNow = false
	local function applyControlSides()
		local sides = Ftue.controlSides(leftHandedNow)
		steerZone.Position = UDim2.fromScale(Ftue.steerZoneXScale(leftHandedNow), 0.20)
		stickHomePos = if sides.steer == "right"
			then UDim2.new(1, -88, 1, -94)
			else UDim2.new(0, 88, 1, -94)
		stickBase.Position = stickHomePos
		thumbGhost.Position = stickHomePos
		throttleBtn.Position = if sides.throttle == "left"
			then UDim2.new(0, 96, 1, -152)
			else UDim2.new(1, -96, 1, -152)
		brakeBtn.Position = if sides.brake == "left"
			then UDim2.new(0, 112, 1, -56)
			else UDim2.new(1, -112, 1, -56)
	end

	local function flashVignette(color: Color3, peakAlpha: number, dur: number)
		if reduceFlashesNow then
			return -- FP5 item 309: bright flashes off for sensitive players
		end
		vigStroke.Color = color
		vigStroke.Transparency = 1 - peakAlpha
		vignette.BackgroundColor3 = color
		vignette.BackgroundTransparency = 1 - (peakAlpha * 0.25)
		createTween(
			vigStroke,
			TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		):Play()
		createTween(
			vignette,
			TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		):Play()
	end

	return {
		root = root,
		spectateBar = spectateBar,
		setVisible = function(vis: boolean)
			if vis then
				resetHudForLaunch()
			end
			root.Visible = vis
			setDefaultMobileControlsVisible(not vis)
			if not vis then
				activeStickInput = nil
				stickBase.Position = stickHomePos
				stickKnob.Position = UDim2.fromScale(0.5, 0.5)
				setThrottleVisual(false)
				setBrakeVisual(false)
				fuelChevron.Visible = false
				rivalPin.Visible = false
				standingsCard.Visible = false
				teamBadge.Visible = false
				raceKindLabel.Visible = false
				minimap.Visible = false
				countdownLabel.Visible = false
				raceSpectateBar.Visible = false
				callbacks.onTouchSteer(0, 0)
				callbacks.onTouchThrottle(false)
				callbacks.onTouchAirBrake(false)
			end
		end,
		triggerDamageFlash = function()
			flashVignette(C.CRIMSON, 0.72, 0.28)
			hullStroke.Color = C.CRIMSON
			hullCard.BackgroundColor3 = Color3.fromRGB(95, 22, 28)
			-- v2.3 Row 105: Hull bar shake on impact damage
			hullCard.Position = UDim2.new(0.30, 6, 0, topY + 2)
			task.delay(0.05, function()
				hullCard.Position = UDim2.new(0.30, -5, 0, topY - 1)
			end)
			task.delay(0.11, function()
				hullCard.Position = hullBasePos
			end)
			task.delay(0.18, function()
				hullStroke.Color = C.CYAN
				hullCard.BackgroundColor3 = C.CARD_DARK
			end)
		end,
		triggerPickupFlash = function(kind: string, amount: number?)
			if kind == "fuel" then
				flashVignette(C.GREEN, 0.55, 0.25)
				local pct = math.max(1, math.floor((amount or 6) + 0.5))
				fuelDeltaLbl.Text = string.format("+%d%% FUEL", pct)
				fuelDeltaLbl.TextTransparency = 0
				fuelDeltaLbl.Position =
					UDim2.new(0.02, 8, 0, topY + UiLayout.DELTA_POPUP_START_OFFSET)
				fuelDeltaLbl.Visible = true
				showReticleFuelPop(ReticleHud.fuelPopText(amount or 6, reticleLastMaxFuel))
				createTween(
					fuelDeltaLbl,
					TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{
						Position = UDim2.new(0.02, 8, 0, topY + UiLayout.DELTA_POPUP_END_OFFSET),
						TextTransparency = 1,
					}
				):Play()
			elseif kind == "shield" then
				flashVignette(C.CYAN, 0.55, 0.25)
				local pct = math.max(1, math.floor((amount or 7) + 0.5))
				hullDeltaLbl.Text = string.format("+%d%% HULL", pct)
				hullDeltaLbl.TextTransparency = 0
				hullDeltaLbl.Position =
					UDim2.new(0.30, 8, 0, topY + UiLayout.DELTA_POPUP_START_OFFSET)
				hullDeltaLbl.Visible = true
				showReticleShieldPop()
				createTween(
					hullDeltaLbl,
					TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{
						Position = UDim2.new(0.30, 8, 0, topY + UiLayout.DELTA_POPUP_END_OFFSET),
						TextTransparency = 1,
					}
				):Play()
			else
				flashVignette(C.GOLD, 0.50, 0.25)
			end
		end,
		triggerChainDrop = function()
			lastChainHits = 0
			lastChainMult = 1
			if chainBadge.Visible then
				createTween(
					chainScale,
					TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In),
					{ Scale = 0.2 }
				):Play()
				task.delay(0.18, function()
					chainBadge.Visible = false
					chainScale.Scale = 1
				end)
			end
		end,
		showContractToast = function(label: string, reward: number)
			if label == "" or reward <= 0 or not UiLayout.toastVisibleInMode(minimalHudMode) then
				return
			end
			if claimCallout("contract", 2.0) == false then
				return
			end
			toastNonce += 1
			local myNonce = toastNonce
			contractToastText.Text = string.format(
				"CONTRACT COMPLETE: %s (%s!)",
				label,
				UiTheme.formatRubbleDelta(reward)
			)
			contractToast.Position = UDim2.new(0.5, 0, 0, topY + UiLayout.LANE_CONTRACT_OFFSET - 8)
			contractToast.Visible = true
			createTween(
				contractToast,
				TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = UDim2.new(0.5, 0, 0, topY + UiLayout.laneOffset("contract")) }
			):Play()
			task.delay(2.0, function()
				if toastNonce == myNonce then
					contractToast.Visible = false
					releaseCallout("contract")
				end
			end)
		end,
		showGateToast = function(gateText: string)
			if not UiLayout.toastVisibleInMode(minimalHudMode) then
				return
			end
			if claimCallout("contract", 2.0) == false then
				return
			end
			toastNonce += 1
			local myNonce = toastNonce
			contractToastText.Text = "GATE SHATTERED! " .. gateText
			contractToast.BackgroundColor3 = Color3.fromRGB(116, 82, 12)
			contractToast.Position = UDim2.new(0.5, 0, 0, topY + UiLayout.LANE_CONTRACT_OFFSET - 8)
			contractToast.Visible = true
			createTween(
				contractToast,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = UDim2.new(0.5, 0, 0, topY + UiLayout.laneOffset("contract")) }
			):Play()
			task.delay(2.0, function()
				if toastNonce == myNonce then
					contractToast.Visible = false
					releaseCallout("contract")
					contractToast.BackgroundColor3 = C.GREEN_DARK
				end
			end)
		end,
		showMilestoneToast = function(text: string)
			if text == "" or not UiLayout.toastVisibleInMode(minimalHudMode) then
				return
			end
			if claimCallout("milestone", 2.0) == false then
				return
			end
			milestonePriorityUntil = os.clock() + 2.0
			milestoneNonce += 1
			local myMilestone = milestoneNonce
			themeSubtitle.Text = text
			themeSubtitle.TextColor3 = C.GOLD
			themeSubtitle.TextTransparency = 0
			themeSubtitle.Visible = true
			task.delay(1.8, function()
				if milestoneNonce == myMilestone then
					themeSubtitle.Visible = false
					releaseCallout("milestone")
				end
			end)
		end,
		setModePill = function(isCotD: boolean, isLoaner: boolean?, isRace: boolean?)
			applyModePill(isCotD, isLoaner, isRace)
		end,
		showIgnitionBeat = function(isFirstRun: boolean?)
			lastThemeId = ""
			sonicBoostTriggered = false
			ignitionBanner.Text = "IGNITION!"
			ignitionBanner.TextTransparency = 0
			ignitionBanner.Visible = true
			-- Row 107: bold-outlined ScreenGui banner, fully faded by 0.8s total.
			task.delay(UiLayout.IGNITION_FADE_START_SECONDS, function()
				local fadeSpan = UiLayout.IGNITION_TOTAL_SECONDS
					- UiLayout.IGNITION_FADE_START_SECONDS
				createTween(
					ignitionBanner,
					TweenInfo.new(fadeSpan, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ TextTransparency = 1 }
				):Play()
				task.delay(fadeSpan + 0.02, function()
					ignitionBanner.Visible = false
				end)
			end)
			if isFirstRun == true then
				onboardingHint.Visible = true
				task.delay(4.0, function()
					onboardingHint.Visible = false
				end)
			else
				onboardingHint.Visible = false
			end
			-- FP5 item 316: rotating tip rides the 1-second launch beat.
			launchTipCounter += 1
			launchTipNonce += 1
			local myTipNonce = launchTipNonce
			launchTipLabel.Text = Ftue.launchTip(launchTipCounter)
			launchTipLabel.Visible = true
			task.delay(1.0, function()
				if launchTipNonce == myTipNonce then
					launchTipLabel.Visible = false
				end
			end)
			-- FP5 item 303: thumb-drag ghost shows on Run 1 only.
			if Ftue.ghostVisible(isFirstRun == true, 0, false) then
				showThumbGhost()
			end
		end,
		setMinimalMode = function(minimal: boolean)
			minimalHudMode = minimal
			-- Row 118: Fuel/Hull/Score stay crisp and solid; secondary toasts hide.
			local bgT = if minimal
				then UiLayout.MINIMAL_HUD_CARD_TRANSPARENCY
				else UiLayout.NORMAL_HUD_CARD_TRANSPARENCY
			fuelCard.BackgroundTransparency = bgT
			hullCard.BackgroundTransparency = bgT
			scoreCard.BackgroundTransparency = bgT
			distPill.BackgroundTransparency = if minimal then 0.72 else 0.28
			if minimal then
				contractToast.Visible = false
				themeSubtitle.Visible = false
				sonicLabel.Visible = false
			end
			applyFlightDim()
		end,
		showLaunchReady = function(show: boolean)
			launchOverlay.Visible = show
		end,
		updateRivalPin = function(rivalName: string?, metersAhead: number?)
			local ahead = if type(metersAhead) == "number" then metersAhead else 0
			local pinText = UiLayout.rivalPinText(rivalName or "", ahead)
			if pinText ~= "" then
				rivalText.Text = pinText
				rivalPin.Visible = true
			else
				rivalPin.Visible = false
			end
		end,
		updateRaceStandings = function(standings: any, raceInfo: any?)
			if type(standings) ~= "table" or #standings == 0 then
				standingsCard.Visible = false
				teamBadge.Visible = false
				raceKindLabel.Visible = false
				draftingLabel.Visible = false
				rivalPipTop.Visible = false
				rivalPipBottom.Visible = false
				minimap.Visible = false
				return
			end
			standingsCard.Visible = true
			local info: { [string]: any } = if type(raceInfo) == "table" then raceInfo else {}
			local myUserId = if type(info.myUserId) == "number" then info.myUserId else nil

			-- Header: 2v2 team totals, otherwise a plain standings title (row 62).
			local isTeamRace = info.raceMode == "team_2v2"
			if isTeamRace and type(info.raceTeams) == "table" then
				local redScore = 0
				local blueScore = 0
				for _, teamRow in info.raceTeams do
					if teamRow.teamId == "red" then
						redScore = teamRow.score or 0
					elseif teamRow.teamId == "blue" then
						blueScore = teamRow.score or 0
					end
				end
				standingsHeader.Text = string.format(
					"RED %s | BLUE %s",
					UiTheme.formatNumber(redScore),
					UiTheme.formatNumber(blueScore)
				)
			else
				standingsHeader.Text = "RACE STANDINGS"
			end

			-- Row 62: top-4 rows, but the viewer always sees their own row --
			-- in a 5-6 racer FFA the 4th slot shows the viewer when ranked lower.
			local displayRows: { any } = {}
			for displayIdx = 1, math.min(4, #standings) do
				table.insert(displayRows, standings[displayIdx])
			end
			if myUserId ~= nil and #standings > 4 then
				for myIdx, candidate in standings do
					if candidate.userId == myUserId and myIdx > 4 then
						displayRows[4] = candidate
					end
				end
			end
			for rowIdx = 1, 4 do
				local rowLbl = standingRowLabels[rowIdx]
				local row = displayRows[rowIdx]
				if row == nil then
					rowLbl.Visible = false
				else
					local rank = if type(row.rank) == "number" then row.rank else rowIdx
					local suffix = if rank == 1
						then "1st"
						elseif rank == 2 then "2nd"
						elseif rank == 3 then "3rd"
						else (tostring(rank) .. "th")
					local isYou = myUserId ~= nil and row.userId == myUserId
					local displayName = tostring(row.name or "Racer")
					if isYou then
						displayName = "You"
					elseif row.isBot ~= true then
						displayName = "@" .. displayName
					end
					rowLbl.Text = string.format(
						"%s %s %s",
						suffix,
						displayName,
						UiTheme.formatNumber(if type(row.score) == "number" then row.score else 0)
					)
					if isYou then
						rowLbl.TextColor3 = C.GOLD
					elseif row.teamId == "red" then
						rowLbl.TextColor3 = Color3.fromRGB(255, 150, 150)
					elseif row.teamId == "blue" then
						rowLbl.TextColor3 = Color3.fromRGB(150, 200, 255)
					else
						rowLbl.TextColor3 = C.TEXT_WHITE
					end
					rowLbl.Visible = true
				end
			end

			-- Row 75: signed gap to the leader under the standings.
			local gap = info.gapToLeader
			if type(gap) == "table" and type(gap.gapPoints) == "number" then
				local pts = math.floor(gap.gapPoints)
				if gap.amLeading == true then
					gapLabel.Text = if pts == 0
						then "TIED FOR LEAD!"
						else string.format("+%d pts LEADING!", pts)
					gapLabel.TextColor3 = C.GREEN
				else
					local leaderName = tostring(gap.leaderName or "1st")
					gapLabel.Text = string.format("%d pts behind %s", math.abs(pts), leaderName)
					gapLabel.TextColor3 = C.CYAN
				end
			else
				gapLabel.Text = ""
			end

			-- Item 150: thin 2px team-colored border accent on the
			-- Standings Pill during 2v2 (gold in FFA/duels).
			if standingsStroke ~= nil then
				local border = RaceDepth.teamBorderRgb(info.myTeamId, info.raceMode)
				if border ~= nil then
					standingsStroke.Color = Color3.fromRGB(
						math.floor(border.rgb[1]),
						math.floor(border.rgb[2]),
						math.floor(border.rgb[3])
					)
					standingsStroke.Thickness = border.thickness
				else
					standingsStroke.Color = C.GOLD
					standingsStroke.Thickness = 1.5
				end
			end

			-- Items 131/132: drafting label + rival directional pips.
			draftingLabel.Visible = info.draftingActive == true
			rivalPipTop.Visible = false
			rivalPipBottom.Visible = false
			local pip = info.raceRivalPip
			if
				type(pip) == "table"
				and pip.visible == true
				and type(pip.distanceStuds) == "number"
			then
				local pipName = tostring(pip.name or "Rival")
				local pipText = string.format("%dm", math.floor(pip.distanceStuds))
				if pip.direction == "ahead" then
					rivalPipTop.Text =
						string.format("\u{25B2} RIVAL AHEAD - %s %s", pipName, pipText)
					rivalPipTop.Visible = true
				elseif pip.direction == "behind" then
					rivalPipBottom.Text =
						string.format("\u{25BC} RIVAL BEHIND - %s %s", pipName, pipText)
					rivalPipBottom.Visible = true
				end
			end

			-- Row 81: team badge beside the Score pill.
			local myTeam = info.myTeamId
			if myTeam == "red" then
				teamBadge.Text = "RED TEAM"
				teamBadge.BackgroundColor3 = C.CRIMSON
				teamBadgeStroke.Color = C.GOLD
				teamBadge.Visible = true
			elseif myTeam == "blue" then
				teamBadge.Text = "BLUE TEAM"
				teamBadge.BackgroundColor3 = C.BLUE
				teamBadgeStroke.Color = C.GOLD
				teamBadge.Visible = true
			else
				teamBadge.Visible = false
			end

			-- Row 67: format label (2,000m Sprint vs 90s Blitz).
			if info.raceKind == "sprint" then
				local fd = if type(info.finishDistance) == "number"
					then info.finishDistance
					else 2000
				raceKindLabel.Text = string.format("SPRINT - FINISH %sm", UiTheme.formatNumber(fd))
				raceKindLabel.Visible = true
			elseif info.raceKind == "blitz" then
				raceKindLabel.Text = "90s SCORE BLITZ"
				raceKindLabel.Visible = true
			else
				raceKindLabel.Visible = false
			end

			-- Row 85: sprint minimap pins.
			if info.raceKind == "sprint" and type(info.raceProgress) == "table" then
				minimap.Visible = true
				minimapFinish.Position = UDim2.fromScale(0.97, 0.5)
				for pinIdx = 1, 6 do
					local pin = minimapPins[pinIdx]
					local prog = info.raceProgress[pinIdx]
					if prog == nil then
						pin.Visible = false
					else
						local frac = if type(prog.fraction) == "number" then prog.fraction else 0
						local x = 0.06 + math.clamp(frac, 0, 1) * 0.88
						pin.Position = UDim2.fromScale(x, 0.5)
						if type(prog.trailColor) == "table" then
							local tc = prog.trailColor
							pin.TextColor3 = Color3.fromRGB(
								math.floor(tc[1] or 255),
								math.floor(tc[2] or 255),
								math.floor(tc[3] or 255)
							)
						end
						pin.Visible = true
					end
				end
			else
				minimap.Visible = false
			end
		end,
		triggerHitmarker = function(kind: string, isCore: boolean, normal: any?)
			hitmarkerKindNow = kind
			hitmarkerIsCoreNow = isCore
			hitmarkerStartClock = os.clock()
			if
				type(normal) == "table"
				and type(normal[1]) == "number"
				and type(normal[2]) == "number"
			then
				wedgeSideNow = ReticleHud.directionalImpactSide(normal[1], normal[2])
				wedgeUntilClock = os.clock() + ReticleHud.DIRECTIONAL_WEDGE_SECONDS
			end
			local stamp = ""
			if kind == "core" then
				stamp = "CORE BREAK!"
			elseif kind == "ricochet" then
				stamp = "RICOCHET!"
			end
			if stamp ~= "" then
				showStatusStamp(stamp)
			end
		end,
		triggerStatusStamp = function(text: string)
			showStatusStamp(text)
		end,
		triggerShieldPop = function()
			showReticleShieldPop()
		end,
		triggerDirectionalImpact = function(normal: any?)
			if
				type(normal) == "table"
				and type(normal[1]) == "number"
				and type(normal[2]) == "number"
			then
				wedgeSideNow = ReticleHud.directionalImpactSide(normal[1], normal[2])
				wedgeUntilClock = os.clock() + ReticleHud.DIRECTIONAL_WEDGE_SECONDS
			end
		end,
		setFlightDimmed = function(dimmed: boolean)
			flightDimmedNow = dimmed
			applyFlightDim()
		end,
		updateTick = function(state: { [string]: any })
			local fuel = if type(state.fuel) == "number" then state.fuel else 0
			local maxFuel =
				math.max(1, if type(state.maxFuel) == "number" then state.maxFuel else 100)
			local fRatio = math.clamp(fuel / maxFuel, 0, 1)
			fuelFill.Size = UDim2.fromScale(fRatio, 1)
			local fuelPctText = string.format("%d%%", math.floor(fRatio * 100 + 0.5))
			if MobilePerf.setCachedText(textCache, "fuelPct", fuelPctText) then
				fuelPctLabel.Text = fuelPctText
			end

			local fuelBand = ReticleHud.fuelArcBand(fRatio)
			local fuelPulseNow = ReticleHud.fuelArcPulse(fRatio, os.clock())
			local fuelArcColor = reticleRgb(ReticleHud.fuelArcColorRgb(fRatio))
			if fuelBand == "bright" then
				fuelWarn.Visible = false
				fuelFill.BackgroundColor3 = fuelArcColor
				fuelStroke.Color = fuelArcColor
			elseif fuelBand == "amber" then
				fuelWarn.Visible = false
				fuelFill.BackgroundColor3 = fuelArcColor:Lerp(C.ORANGE, fuelPulseNow * 0.45)
				fuelStroke.Color = C.ORANGE
			else
				fuelWarn.Visible = true
				fuelFill.BackgroundColor3 = fuelArcColor:Lerp(FUEL_PULSE_ORANGE, fuelPulseNow)
				fuelStroke.Color = C.CRIMSON
			end
			reticleLastMaxFuel = maxFuel

			local hull = if type(state.integrity) == "number" then state.integrity else 0
			local maxHull = math.max(
				1,
				if type(state.maxIntegrity) == "number" then state.maxIntegrity else 100
			)
			local hRatio = math.clamp(hull / maxHull, 0, 1)
			hullFill.Size = UDim2.fromScale(hRatio, 1)
			local hullPctText = string.format("%d%%", math.floor(hRatio * 100 + 0.5))
			if MobilePerf.setCachedText(textCache, "hullPct", hullPctText) then
				hullPctLabel.Text = hullPctText
			end
			hullFill.BackgroundColor3 = if hRatio <= 0.30 then C.CRIMSON else C.CYAN

			-- FP5 reticle per-tick: arcs (1/2), capacitor (3/23), chevrons
			-- (6), heat shimmer (9), hitmarker (4/5), wedges (10),
			-- heartbeat (13), stamp (14), ladder (15), core lock (20),
			-- shield icon (22), next gate (24).
			local nowClock = os.clock()
			local tickDt = math.clamp(nowClock - lastReticleTickClock, 0, 0.25)
			if lastReticleTickClock == 0 then
				tickDt = 0
			end
			lastReticleTickClock = nowClock
			local fuelCol = reticleRgb(ReticleHud.fuelArcColorRgb(fRatio))
			local fuelPulseTick = ReticleHud.fuelArcPulse(fRatio, nowClock)
			for idx, seg in fuelArcSegs do
				local litSeg =
					ReticleHud.arcSegmentLit(fRatio, idx - 1, ReticleHud.FUEL_ARC_SEGMENTS)
				seg.BackgroundColor3 = fuelCol
				seg.BackgroundTransparency = if litSeg then fuelPulseTick * 0.35 else 0.86
			end
			fuelArcScale.Scale = ReticleHud.heartbeatScale(fRatio, nowClock)
			local hullCol = reticleRgb(ReticleHud.hullArcColorRgb(hRatio))
			for idx, seg in hullArcSegs do
				local litSeg =
					ReticleHud.arcSegmentLit(hRatio, idx - 1, ReticleHud.HULL_ARC_SEGMENTS)
				seg.BackgroundColor3 = hullCol
				seg.BackgroundTransparency = if litSeg then 0.05 else 0.86
			end
			local brakeHeldNow = state.airBrakeActive == true
			local chargeSeconds = capacitorState.charge
			local overRemaining = capacitorState.overheatedRemaining
			if type(state.airBrakeChargeRatio) == "number" then
				chargeSeconds = math.clamp(state.airBrakeChargeRatio, 0, 1)
					* ReticleHud.CAPACITOR_MAX_SECONDS
				local overState = state.airBrakeOverheatedRemaining
				overRemaining = if type(overState) == "number" then overState else 0
			else
				capacitorState = ReticleHud.stepCapacitor(capacitorState, brakeHeldNow, tickDt)
				chargeSeconds = capacitorState.charge
				overRemaining = capacitorState.overheatedRemaining
			end
			local capVisible = ReticleHud.capacitorVisible(brakeHeldNow, overRemaining)
			capArcFrame.Visible = capVisible
			if capVisible then
				local capLit =
					ReticleHud.arcLitCount(ReticleHud.capacitorFillFraction(chargeSeconds), 7)
				for idx, seg in capArcSegs do
					seg.BackgroundColor3 = if overRemaining > 0 then C.CRIMSON else C.CYAN
					seg.BackgroundTransparency = if capLit >= idx then 0.1 else 0.75
				end
			end
			overheatedLabel.Visible = overRemaining > 0
			local throttleNow = if type(state.throttle) == "number" then state.throttle else 1
			chevronScale.Scale = ReticleHud.chevronRingScale(throttleNow, brakeHeldNow)
			local speedNow = if type(state.speed) == "number" then state.speed else 0
			heatShimmer.BackgroundTransparency = 1
				- ReticleHud.heatShimmerIntensity(speedNow) * 0.42
			local hitElapsed = nowClock - hitmarkerStartClock
			local hitActive = ReticleHud.hitmarkerVisible(hitElapsed, hitmarkerKindNow)
			local hitCol = reticleRgb(ReticleHud.hitmarkerColorRgb(hitmarkerKindNow))
			local hitOff = ReticleHud.hitmarkerOffsetPx(hitElapsed, hitmarkerKindNow)
			for _, entry in hitmarkTicks do
				entry.frame.Visible = hitActive
				if hitActive then
					entry.frame.Position = UDim2.new(0.5, entry.dx * hitOff, 0.5, entry.dy * hitOff)
					entry.frame.BackgroundColor3 = hitCol
				end
			end
			local crossCol = CROSS_WHITE
			if hitmarkerIsCoreNow then
				crossCol = hitCol
			end
			if hitActive and ReticleHud.HITMARKER_GOLD_SECONDS > hitElapsed then
				crossCol = hitCol
			end
			for _, tick in crossTicks do
				tick.BackgroundColor3 = crossCol
			end
			centerDot.BackgroundColor3 = crossCol
			local wedgeFade = 1.0
			if wedgeUntilClock > nowClock then
				wedgeFade = math.clamp(
					(wedgeUntilClock - nowClock) / ReticleHud.DIRECTIONAL_WEDGE_SECONDS,
					0,
					1
				)
			end
			for sideName, wedgeLbl in wedgeLabels do
				if sideName == wedgeSideNow and wedgeUntilClock > nowClock then
					wedgeLbl.TextTransparency = 1 - wedgeFade * 0.85
				else
					wedgeLbl.TextTransparency = 1
				end
			end
			statusStampLabel.Visible = stampUntilClock > nowClock
			local altitudeNow = 999
			if type(state.pos) == "table" and type(state.pos[2]) == "number" then
				altitudeNow = state.pos[2]
			end
			local ladder = ReticleHud.groundLadderState(altitudeNow)
			groundLadderFrame.Visible = ladder.visible
			if ladder.visible then
				for idx, tick in ladderTicks do
					local isLit = ladder.litTicks >= (4 - idx)
					tick.BackgroundColor3 = if ladder.isRed then C.CRIMSON else C.ORANGE
					tick.BackgroundTransparency = if isLit then 0.1 else 0.8
				end
			end
			local coreDistNow = if type(state.coreLockDistance) == "number"
				then state.coreLockDistance
				else 0
			coreLockDiamond.Visible = ReticleHud.coreLockDiamondVisible(
				state.coreLockUnlocked == true,
				brakeHeldNow,
				coreDistNow
			)
			local shieldState = ReticleHud.shieldIconState(
				state.ablativeEquipped == true,
				state.ablativeAvailable == true
			)
			shieldIconLabel.Visible = shieldState.visible
			if shieldState.visible then
				if MobilePerf.setCachedText(textCache, "shieldIcon", shieldState.text) then
					shieldIconLabel.Text = shieldState.text
				end
				shieldIconLabel.TextColor3 = if shieldState.ready then C.CYAN else C.CRIMSON
			end
			local gateMetersNow = if type(state.nextGateMeters) == "number"
				then state.nextGateMeters
				else 0
			local gateState = ReticleHud.nextGateState(gateMetersNow)
			nextGateLabel.Visible = gateState.visible
			if gateState.visible then
				if MobilePerf.setCachedText(textCache, "nextGate", gateState.text) then
					nextGateLabel.Text = gateState.text
				end
			end

			-- Row 121: pulsing red edge vignette on low fuel OR low hull.
			if UiLayout.lowMeterDanger(fRatio, hRatio) then
				local dangerPulse = (math.sin(os.clock() * 10) + 1) * 0.5
				vigStroke.Color = C.CRIMSON
				vigStroke.Transparency = 0.82 - dangerPulse * 0.30
				vignette.BackgroundColor3 = C.CRIMSON
				vignette.BackgroundTransparency = 0.94 - dangerPulse * 0.05
			else
				vigStroke.Transparency = 1
				vignette.BackgroundTransparency = 1
			end

			local dmg = if type(state.damageDealt) == "number" then state.damageDealt else 0
			local estR = if type(state.estimatedRubble) == "number"
				then state.estimatedRubble
				else 0
			local scoreText = UiTheme.formatCompactNumber(dmg) -- FP5 item 320: huge scores stay compact
			if MobilePerf.setCachedText(textCache, "score", scoreText) then
				scoreValue.Text = scoreText
			end
			local rubbleText = UiTheme.formatRubbleDelta(estR)
			if MobilePerf.setCachedText(textCache, "rubble", rubbleText) then
				rubblePill.Text = rubbleText
			end

			-- Integrated speed on Distance pill + clean speed bar on THROTTLE (v2.3 Row 112/118/119/123)
			local dist = if type(state.distance) == "number" then state.distance else 0
			local spd = if type(state.speed) == "number" then state.speed else 56
			local distText =
				string.format("%sm • %d m/s", UiTheme.formatNumber(dist), math.floor(spd + 0.5))
			if MobilePerf.setCachedText(textCache, "distPill", distText) then
				distPill.Text = distText
			end
			local liveScoreNow = if type(state.liveScore) == "number"
				then state.liveScore
				else ReticleHud.liveRunScore(dmg, dist)
			local pbScoreNow = if type(state.personalBestScore) == "number"
				then state.personalBestScore
				else 0
			local pbAboveNow = ReticleHud.surpassesPersonalBest(liveScoreNow, pbScoreNow)
			if pbAboveNow and pbWasAbove == false then
				pbGlowUntilClock = os.clock() + 1.0
			end
			pbWasAbove = pbAboveNow
			local scoreStroke = scoreCard:FindFirstChildOfClass("UIStroke")
			if pbGlowUntilClock > os.clock() then
				scoreCard.BackgroundColor3 = PB_GLOW_BG
				if scoreStroke ~= nil then
					scoreStroke.Thickness = 3.5
					scoreStroke.Color = PB_GLOW_STROKE
				end
			else
				scoreCard.BackgroundColor3 = C.CARD_DARK
				if scoreStroke ~= nil then
					scoreStroke.Thickness = 2
					scoreStroke.Color = C.GOLD
				end
			end
			local spdRatio = math.clamp((spd - 30) / 110, 0.08, 1)
			-- Row 113: gauge charges 0->100% while THROTTLE is held.
			local heldSecs = if throttleHeld then os.clock() - throttlePressClock else 0
			speedBarFill.Size = UDim2.fromScale(UiLayout.throttleGaugeFill(heldSecs, spdRatio), 1)
			speedBarFill.BackgroundColor3 = if spd >= 78 then C.CYAN else C.GOLD
			if spd >= 78 and not sonicBoostTriggered then
				sonicBoostTriggered = true
				-- Row 99: sonic owns the slot below theme/milestone; a live
				-- milestone banner outranks it (UiLayout.bannerPriority).
				if
					UiLayout.toastVisibleInMode(minimalHudMode)
					and os.clock() >= milestonePriorityUntil
				then
					sonicLabel.TextTransparency = 0
					sonicLabel.Visible = true
					sonicBoostTriggered = true
					themeNonce += 1
					local myT = themeNonce
					task.delay(1.2, function()
						if themeNonce == myT then
							sonicLabel.Visible = false
						end
					end)
				end
			elseif spd < 68 then
				sonicBoostTriggered = false
			end

			-- FP4 row 68: 3-2-1 countdown banner from server race state.
			local countdownSecs = if type(state.raceCountdown) == "number"
				then state.raceCountdown
				else 0
			if countdownSecs > 0 then
				local whole = math.ceil(countdownSecs)
				countdownLabel.Visible = true
				countdownLabel.Text = tostring(whole)
				countdownLabel.TextColor3 = C.GOLD
				lastCountdownWhole = whole
			elseif lastCountdownWhole > 0 then
				lastCountdownWhole = 0
				countdownLabel.Text = "GO!"
				countdownLabel.TextColor3 = C.GREEN
				countdownLabel.Visible = true
				countdownNonce += 1
				local myCountdownNonce = countdownNonce
				task.delay(0.7, function()
					if countdownNonce == myCountdownNonce then
						countdownLabel.Visible = false
					end
				end)
			end

			frenzyBadge.Visible = state.frenzyActive == true
			if state.frenzyActive == true then
				local frenzySecs = if type(state.frenzySecondsLeft) == "number"
					then state.frenzySecondsLeft
					else 0
				frenzyBadge.Text = UiLayout.frenzyPillText(frenzySecs)
			end
			applyModePill(state.isCotD == true, state.isLoaner == true, state.isRace == true)
			glideBadge.Visible = state.glidingEmpty == true

			-- Theme transition subtle subtitle (v2.3 Row 115)
			local tId = if type(state.themeId) == "string" then state.themeId else ""
			if tId ~= "" and tId ~= lastThemeId then
				if
					lastThemeId ~= ""
					and UiLayout.toastVisibleInMode(minimalHudMode)
					and os.clock() >= milestonePriorityUntil
					and claimCallout("district", 1.5)
				then
					local bandNum = if dist >= 6000
						then 4
						elseif dist >= 3000 then 3
						elseif dist >= 1200 then 2
						else 1
					themeSubtitle.Text = string.format(
						"%s — BAND %d",
						THEME_DISPLAY_NAMES[tId] or string.upper(tId),
						bandNum
					)
					themeSubtitle.TextColor3 = Color3.fromRGB(235, 246, 255)
					themeSubtitle.TextTransparency = 0
					themeSubtitle.Visible = true
					themeNonce += 1
					local myT = themeNonce
					task.delay(1.5, function()
						if themeNonce == myT then
							themeSubtitle.Visible = false
							releaseCallout("district")
						end
					end)
				end
				lastThemeId = tId
			end

			-- Bouncy Destruction Chain badge with smooth timer drain & bounce on every hit (v2.3 Row 14/107)
			local chain = if type(state.chainMultiplier) == "number"
				then state.chainMultiplier
				else 1
			local cHits = if type(state.chainHits) == "number" then state.chainHits else 0
			local winDur = if type(state.chainWindowDuration) == "number"
					and state.chainWindowDuration > 0
				then state.chainWindowDuration
				else 2.5 -- FP4 row 49: strict 2.5s drain (server sends the real duration)
			if chain > 1 then
				chainBadge.Visible = true
				chainText.Text = string.format("%dx CHAIN!", chain)
				-- Row 120: badge hugs its text (no dark empty gap on the right).
				chainBadge.Size = UDim2.fromOffset(UiLayout.chainBadgeMinWidth(chainText.Text), 54)
				local winRem = if type(state.chainWindowRemaining) == "number"
					then state.chainWindowRemaining
					else 0
				chainBarFill.Size =
					UDim2.fromScale(UiLayout.chainTimerFillFraction(winRem, winDur), 1) -- drains right-to-left
				-- FP5 items 18/19/25: heat gradient, drop flicker, callout slot.
				activeCallouts["chain"] = os.clock() + 0.5
				local chainHeat = reticleRgb(ReticleHud.chainHeatColor(chain))
				chainBadge.BackgroundColor3 = chainHeat
				chainBarFill.BackgroundColor3 = chainHeat
				local flickerAlpha = ReticleHud.chainFlickerAlpha(winRem, os.clock())
				chainBadge.BackgroundTransparency = (1 - flickerAlpha) * 0.65
				chainText.TextTransparency = (1 - flickerAlpha) * 0.65
				chainStroke.Color = chainHeat
				if chain >= 5 then
					local glow = (math.sin(os.clock() * 16) + 1) * 0.5
					chainStroke.Color = chainHeat:Lerp(C.GOLD, glow * 0.5)
					chainStroke.Thickness = 3.2 + glow * 1.4
				else
					chainStroke.Thickness = 2.5
				end
				if cHits > lastChainHits or chain > lastChainMult then
					chainScale.Scale = if chain >= 5 then 1.24 else 1.18
					createTween(
						chainScale,
						TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
						{ Scale = 1.0 }
					):Play()
				end
			else
				chainBadge.Visible = false
			end
			lastChainMult = chain
			lastChainHits = cHits

			-- Off-screen Fuel Cell / Tanker directional chevron when Fuel <= 35% (v2.3 Row 15/106)
			if
				fRatio <= 0.35
				and type(state.nearestFuelAhead) == "table"
				and type(state.pos) == "table"
			then
				local dx = (state.nearestFuelAhead[1] :: number) - (state.pos[1] :: number)
				-- Row 122: clamped mid-screen safe-zone arrow from UiLayout.
				local arrow = UiLayout.fuelArrowState(fRatio, dx)
				fuelChevron.Visible = arrow.visible
				fuelChevron.Position = UDim2.fromScale(arrow.xScale, arrow.yScale)
				fuelChevron.Text = arrow.text
			else
				fuelChevron.Visible = false
			end
			local _ = minimalHudMode
		end,
		showSpectate = function(targetName: string, distance: number, chainMult: number)
			specLabel.Text = HubLayout.spectateBarLabel(targetName, distance, chainMult)
			spectateBar.Visible = true
		end,
		hideSpectate = function()
			spectateBar.Visible = false
		end,
		setLeftHandedMode = function(enabled: boolean)
			leftHandedNow = enabled == true
			applyControlSides()
		end,
		setReduceFlashes = function(enabled: boolean)
			reduceFlashesNow = enabled == true
		end,
		resetForLaunch = function()
			resetHudForLaunch()
		end,
		showRaceSpectate = function(leaderName: string)
			local shown = leaderName
			if string.sub(leaderName, 1, 4) ~= "Bot_" and leaderName ~= "" then
				shown = "@" .. leaderName
			end
			raceSpectateLabel.Text = string.format("RACE OVER FOR YOU - SPECTATING %s", shown)
			raceSpectateBar.Visible = true
		end,
		hideRaceSpectate = function()
			raceSpectateBar.Visible = false
		end,
	}
end

return RunHudSurface
