--!strict
--[[
	ShopSurface — v2.2 Rocket Garage & 4-Track Upgrades Overhaul (Rows 4, 6, 9-13, 45, 46).

	- Live spinning, interactive 3D ViewportFrame rocket model (kills 2D brown rectangle — Row 45).
	- Live bolt-on flash + chime on track upgrade purchase (Row 46).
	- Visual 10-pip segmented level bars on every upgrade line (Row 46).
	- Visual tier-behavior milestone bar (0/4 -> 4/4) (Row 46).
	- BUY 1x / BUY MAX toggle (Row 46).
	- 4 readable stat pills (FUEL, HULL, SPEED, SPLASH) with green +delta previews (Row 46).
	- Clean Loadout bar (2 free presets + paid Extra Slots) & direct LAUNCH FROM GARAGE button (Row 46).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))
local UiLayout = require(Shared:WaitForChild("UiLayout"))

local RocketVisuals = require(script.Parent.Parent.RocketVisuals)
local UiTheme = require(script.Parent.UiTheme)

local ShopSurface = {}

export type ShopCallbacks = {
	onUpgradeLine: (string, boolean?) -> (),
	onSelectLoadout: (number) -> (),
	onLaunchFromGarage: (() -> ())?,
	onNeedMoreRubble: (() -> ())?,
	onClose: () -> (),
	onNotice: (string) -> (),
}

export type ShopHandle = {
	root: Frame,
	setVisible: (boolean) -> (),
	refresh: ({ [string]: any }) -> (),
	closeFromBack: () -> (),
}

local TRACK_META: { [string]: { label: string, color: Color3, cardTint: Color3 } } = {
	engine = {
		label = "ENGINE",
		color = UiTheme.COLORS.ORANGE,
		cardTint = Color3.fromRGB(48, 36, 26),
	},
	hull = { label = "HULL", color = UiTheme.COLORS.CYAN, cardTint = Color3.fromRGB(22, 42, 58) },
	warhead = {
		label = "WARHEAD",
		color = UiTheme.COLORS.RED_TRACK,
		cardTint = Color3.fromRGB(52, 26, 34),
	},
	guidance = {
		label = "GUIDANCE",
		color = UiTheme.COLORS.GREEN,
		cardTint = Color3.fromRGB(22, 48, 38),
	},
}

-- Builds the exact same modular Tier 0–4 rocket model as in-flight inside ViewportFrame (v2.3 Row 51/53/54)
local function build3DRocketInWorld(
	world: WorldModel,
	morph: TrackSystem.MorphDescriptor,
	skin: string,
	condemnLevel: number
): (Model, Part)
	for _, child in world:GetChildren() do
		child:Destroy()
	end
	-- Subtle studio pedestal floor
	local ped = Instance.new("Part")
	ped.Name = "StudioPedestal"
	ped.Anchored = true
	ped.CanCollide = false
	ped.Shape = Enum.PartType.Cylinder
	ped.Size = Vector3.new(0.4, 7.0, 7.0)
	ped.CFrame = CFrame.new(0, -4.6, 0) * CFrame.Angles(0, 0, math.rad(90))
	ped.Color = Color3.fromRGB(36, 48, 72)
	ped.Material = Enum.Material.Metal
	ped.Parent = world

	local model, root = RocketVisuals.buildModularChassis(world, morph, skin, condemnLevel)
	-- Stand nose-up upright on the Garage turntable (pitch +90° around X)
	RocketVisuals.pivotModularChassis(
		model,
		root,
		CFrame.new(0, 0.2, 0) * CFrame.Angles(math.rad(90), 0, 0)
	)
	return model, root
end

local function describeLineStat(line: balance.UpgradeLineDef, lvl: number, stats: any): string
	local id = line.id
	if id == "tank_capacity" then
		return string.format(
			"%d Fuel (+%d)",
			math.floor(stats.fuelCapacity + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "fuel_efficiency" then
		return string.format("-%.1f%% Burn", (1 - stats.fuelBurnMult) * 100)
	elseif id == "throttle_power" then
		return string.format(
			"%d m/s (+%d)",
			math.floor(stats.cruiseSpeed + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "cell_potency" then
		return string.format("+%.1f%% Cell Yield", (stats.cellPotencyMult - 1) * 100)
	elseif id == "max_integrity" then
		return string.format(
			"%d Hull (+%d)",
			math.floor(stats.maxIntegrity + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "flat_armor" then
		return string.format("-%.1f Impact Cost", stats.flatArmor)
	elseif id == "heavy_plating" then
		return string.format("-%.1f%% Heavy Cost", stats.heavyPlatingReduction * 100)
	elseif id == "shield_potency" then
		return string.format("+%.1f%% Shield Yield", (stats.shieldPotencyMult - 1) * 100)
	elseif id == "hull_regen" then
		return string.format("+%.2f Hull/s", stats.hullRegenPerSec)
	elseif id == "mass_class" then
		return string.format("Mass %.2f", stats.massClass)
	elseif id == "splash_radius" then
		return string.format("%.1f Stud Splash", stats.splashRadius)
	elseif id == "weak_point_mult" then
		return string.format("+%d%% Core Focus", math.floor(stats.weakPointBonus * 100 + 0.5))
	elseif id == "ricochet_mastery" then
		return string.format(
			"%d Bounces (%.0f%%)",
			stats.ricochetMaxBounces,
			stats.ricochetEnergyRetention * 100
		)
	elseif id == "penetration" then
		return string.format("-%.1f%% Drag", stats.penetrationDampBonus * 100)
	elseif id == "turn_rate" then
		return string.format("%.1f Turn Rate", stats.turnRate)
	elseif id == "throttle_response" then
		return string.format("%.2fx Response", stats.throttleResponse)
	elseif id == "magnet_radius" then
		return string.format("%.1f Stud Magnet", stats.magnetRadius)
	elseif id == "air_brake" then
		return string.format("%.0f%% Brake Eff.", (1 - stats.airBrakeFuelCostMult) * 100)
	end
	return string.format("Level %d / %d", lvl, line.maxLevel)
end

function ShopSurface.create(parent: Instance, callbacks: ShopCallbacks): ShopHandle
	local C = UiTheme.COLORS
	local selectedTrack = "engine"
	local buyMaxMode = false
	local lastState: { [string]: any }? = nil
	local spinAngle = 0
	local draggingSpin = false
	local lastDragX = 0
	local previewModel: Model? = nil
	local previewRoot: Part? = nil
	local prevUnlockedBehaviors: { [string]: boolean } = {}
	local knownBehaviorInit = false

	local topInset = UiTheme.getSafeTopInset()
	local headerTop = topInset + 6
	local bodyTop = headerTop + 62

	local root = Instance.new("Frame")
	root.Name = "ShopSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = C.BG_DARK
	root.BackgroundTransparency = 0.06
	root.ClipsDescendants = true
	root.Visible = false
	root.ZIndex = 8
	root.Parent = parent

	-- Header Bar (Row 4 inset-safe + BUY 1x / BUY MAX toggle Row 46)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -36, 0, 54)
	header.Position = UDim2.fromOffset(18, headerTop)
	header.BackgroundColor3 = C.PANEL_NAVY
	header.ZIndex = 9
	header.Parent = root
	UiTheme.styleCard(header, C.BORDER_SUBTLE, 14, 2)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Size = UDim2.fromScale(0.38, 1)
	headerTitle.Position = UDim2.fromOffset(16, 0)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = UiTheme.FONT_ARCADE
	headerTitle.Text = "ROCKET GARAGE"
	headerTitle.TextColor3 = C.TEXT_WHITE
	headerTitle.TextSize = 22
	headerTitle.TextScaled = true
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.ZIndex = 10
	headerTitle.Parent = header
	UiTheme.addTextStroke(headerTitle, 2)

	local buyModeBtn = Instance.new("TextButton")
	buyModeBtn.Name = "BuyMaxToggle"
	buyModeBtn.Size = UDim2.fromOffset(102, 36)
	buyModeBtn.Position = UDim2.new(1, -450, 0.5, -18)
	buyModeBtn.Font = UiTheme.FONT_DISPLAY
	buyModeBtn.Text = "BUY 1x"
	buyModeBtn.TextColor3 = C.TEXT_WHITE
	buyModeBtn.TextSize = 13
	buyModeBtn.ZIndex = 10
	buyModeBtn.Parent = header
	UiTheme.styleButton(buyModeBtn, C.ORANGE, nil, 8)

	local rubblePill = Instance.new("TextLabel")
	rubblePill.Name = "RubblePill"
	rubblePill.Size = UDim2.fromOffset(178, 36)
	rubblePill.Position = UDim2.new(1, -338, 0.5, -18)
	rubblePill.BackgroundColor3 = C.BG_DARK
	rubblePill.Font = UiTheme.FONT_DISPLAY
	rubblePill.Text = "0 RBL"
	rubblePill.TextColor3 = C.GOLD
	rubblePill.TextSize = 15
	rubblePill.ZIndex = 10
	rubblePill.Parent = header
	UiTheme.addCorner(rubblePill, 10)
	UiTheme.addStroke(rubblePill, C.GOLD, 2)
	UiTheme.addTextStroke(rubblePill, 2)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.fromOffset(142, 38)
	closeBtn.Position = UDim2.new(1, -150, 0.5, -19)
	closeBtn.Font = UiTheme.FONT_DISPLAY
	closeBtn.Text = "BACK TO HUB"
	closeBtn.TextColor3 = C.TEXT_WHITE
	closeBtn.TextSize = 14
	closeBtn.ZIndex = 10
	closeBtn.Parent = header
	UiTheme.styleButton(closeBtn, C.BLUE, Color3.fromRGB(150, 206, 255), 10)
	closeBtn.Activated:Connect(function()
		root.Visible = false
		callbacks.onClose()
	end)

	-- Left Column: Live 3D ViewportFrame Rocket + 4 Stat Pills + Loadouts + LAUNCH FROM GARAGE
	local leftCol = Instance.new("Frame")
	leftCol.Name = "MorphPanel"
	leftCol.Size = UDim2.new(0.35, 0, 1, -(bodyTop + 12))
	leftCol.Position = UDim2.fromOffset(18, bodyTop)
	leftCol.BackgroundColor3 = C.CARD_DARK
	leftCol.ClipsDescendants = true
	leftCol.ZIndex = 9
	leftCol.Parent = root
	UiTheme.styleCard(leftCol, C.CYAN, 14, 2)

	local morphSub = Instance.new("TextLabel")
	morphSub.Name = "ChassisLabel"
	morphSub.Size = UDim2.new(1, -24, 0, 18)
	morphSub.Position = UDim2.fromOffset(12, 6)
	morphSub.BackgroundTransparency = 1
	morphSub.Font = UiTheme.FONT_DISPLAY
	morphSub.Text = "Cardboard Bottle Rocket (Tier 0)"
	morphSub.TextColor3 = C.CYAN
	morphSub.TextSize = 13
	morphSub.TextTruncate = Enum.TextTruncate.AtEnd
	morphSub.TextXAlignment = Enum.TextXAlignment.Left
	morphSub.ZIndex = 10
	morphSub.Parent = leftCol

	-- Small TIER PROGRESS bar under rocket name (v2.3 Row 69)
	local tierEvoBg = Instance.new("Frame")
	tierEvoBg.Name = "TierEvolutionProgressBg"
	tierEvoBg.Size = UDim2.new(1, -24, 0, 7)
	tierEvoBg.Position = UDim2.fromOffset(12, 26)
	tierEvoBg.BackgroundColor3 = C.PANEL_NAVY
	tierEvoBg.ClipsDescendants = true
	tierEvoBg.ZIndex = 10
	tierEvoBg.Parent = leftCol
	UiTheme.addCorner(tierEvoBg, 4)

	local tierEvoFill = Instance.new("Frame")
	tierEvoFill.Name = "Fill"
	tierEvoFill.Size = UDim2.fromScale(0, 1)
	tierEvoFill.BackgroundColor3 = C.CYAN
	tierEvoFill.BorderSizePixel = 0
	tierEvoFill.ZIndex = 11
	tierEvoFill.Parent = tierEvoBg
	UiTheme.addCorner(tierEvoFill, 4)

	-- Zoomed, studio-lit 3D ViewportFrame filling ~70% height + drag-to-rotate (v2.3 Rows 51, 52, 53)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Rocket3DViewport"
	viewport.Size = UDim2.new(1, -24, 1, -246)
	viewport.Position = UDim2.fromOffset(12, 38)
	viewport.BackgroundColor3 = Color3.fromRGB(18, 28, 48)
	viewport.BackgroundTransparency = 0.14
	viewport.Ambient = Color3.fromRGB(196, 212, 236)
	viewport.LightColor = Color3.fromRGB(255, 248, 232)
	viewport.LightDirection = Vector3.new(-0.8, -0.7, -1.0)
	viewport.ZIndex = 10
	viewport.Parent = leftCol
	UiTheme.addCorner(viewport, 12)
	UiTheme.addStroke(viewport, C.BORDER_SUBTLE, 1.5)

	local vpWorld = Instance.new("WorldModel")
	vpWorld.Parent = viewport

	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 50
	vpCam.CFrame = CFrame.lookAt(Vector3.new(0, 0.8, 9.6), Vector3.new(0, 0.2, 0))
	vpCam.Parent = viewport
	viewport.CurrentCamera = vpCam

	local dragHint = Instance.new("TextLabel")
	dragHint.Name = "DragSpinHint"
	dragHint.Size = UDim2.fromOffset(UiLayout.DRAG_HINT_WIDTH, UiLayout.DRAG_HINT_HEIGHT)
	dragHint.AnchorPoint = Vector2.new(1, 1)
	dragHint.Position = UDim2.new(1, -UiLayout.DRAG_HINT_MARGIN, 1, -UiLayout.DRAG_HINT_MARGIN)
	dragHint.BackgroundTransparency = 1
	dragHint.Font = UiTheme.FONT_BOLD
	dragHint.Text = UiLayout.DRAG_HINT_TEXT
	dragHint.TextXAlignment = Enum.TextXAlignment.Right
	dragHint.TextColor3 = C.TEXT_MUTED
	dragHint.TextSize = 10
	dragHint.ZIndex = 12
	dragHint.Parent = viewport

	viewport.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			draggingSpin = true
			lastDragX = input.Position.X
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if
			draggingSpin
			and (
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseMovement
			)
		then
			local dx = input.Position.X - lastDragX
			lastDragX = input.Position.X
			spinAngle += dx * 0.015
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			draggingSpin = false
		end
	end)

	-- Bolt-on flash overlay inside 3D viewport (Row 46)
	local boltFlash = Instance.new("Frame")
	boltFlash.Name = "BoltOnFlash"
	boltFlash.Size = UDim2.fromScale(1, 1)
	boltFlash.BackgroundColor3 = C.GOLD
	boltFlash.BackgroundTransparency = 1
	boltFlash.ZIndex = 12
	boltFlash.Parent = viewport
	UiTheme.addCorner(boltFlash, 12)

	local function triggerBoltOnFlash()
		boltFlash.BackgroundTransparency = 0.45
		TweenService:Create(
			boltFlash,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		):Play()
	end

	-- 4 Readable Stat Pills with green +delta previews (Row 46)
	local statsGridFrame = Instance.new("Frame")
	statsGridFrame.Name = "StatPills"
	statsGridFrame.Size = UDim2.new(1, -24, 0, 56)
	statsGridFrame.Position = UDim2.new(0, 12, 1, -192)
	statsGridFrame.BackgroundTransparency = 1
	statsGridFrame.ZIndex = 10
	statsGridFrame.Parent = leftCol

	local statsGrid = Instance.new("UIGridLayout")
	statsGrid.CellSize = UDim2.new(0.485, 0, 0, 25)
	statsGrid.CellPadding = UDim2.fromOffset(6, 5)
	statsGrid.Parent = statsGridFrame

	local function makeStatPill(label: string, accent: Color3): TextLabel
		local pill = Instance.new("TextLabel")
		pill.BackgroundColor3 = C.CARD_ROW
		pill.Font = UiTheme.FONT_BOLD
		pill.Text = label
		pill.TextColor3 = accent
		pill.TextSize = 11
		pill.TextTruncate = Enum.TextTruncate.AtEnd
		pill.ZIndex = 11
		pill.Parent = statsGridFrame
		UiTheme.addCorner(pill, 6)
		UiTheme.addStroke(pill, accent, 1)
		return pill
	end

	local statFuelPill = makeStatPill("FUEL: 100", C.ORANGE)
	local statHullPill = makeStatPill("HULL: 100", C.CYAN)
	local statSpeedPill = makeStatPill("SPEED: 56", C.GOLD)
	local statSplashPill = makeStatPill("SPLASH: 0", C.RED_TRACK)

	-- Build Loadouts Bar with clear vertical gap above LAUNCH FROM GARAGE (v2.3 Row 73)
	local loadoutsBar = Instance.new("Frame")
	loadoutsBar.Name = "LoadoutsBar"
	loadoutsBar.Size = UDim2.new(1, -24, 0, 58)
	loadoutsBar.Position = UDim2.new(0, 12, 1, -134)
	loadoutsBar.BackgroundTransparency = 1
	loadoutsBar.ZIndex = 10
	loadoutsBar.Parent = leftCol

	local loadoutsGrid = Instance.new("UIGridLayout")
	loadoutsGrid.CellSize = UDim2.new(0.315, 0, 0, 28)
	loadoutsGrid.CellPadding = UDim2.fromOffset(6, 5)
	loadoutsGrid.SortOrder = Enum.SortOrder.LayoutOrder
	loadoutsGrid.Parent = loadoutsBar

	-- Direct LAUNCH FROM GARAGE button (Row 46)
	local launchGarageBtn = Instance.new("TextButton")
	launchGarageBtn.Name = "LaunchFromGarageButton"
	launchGarageBtn.Size = UDim2.new(1, -24, 0, 48)
	launchGarageBtn.Position = UDim2.new(0, 12, 1, -58)
	launchGarageBtn.Font = UiTheme.FONT_ARCADE
	launchGarageBtn.Text = "LAUNCH FROM GARAGE!"
	launchGarageBtn.TextColor3 = C.TEXT_WHITE
	launchGarageBtn.TextSize = 18
	launchGarageBtn.ZIndex = 11
	launchGarageBtn.Parent = leftCol
	UiTheme.styleButton(launchGarageBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 12)
	UiTheme.addTextStroke(launchGarageBtn, 2.5)
	launchGarageBtn.Activated:Connect(function()
		root.Visible = false
		if callbacks.onLaunchFromGarage ~= nil then
			callbacks.onLaunchFromGarage()
		else
			callbacks.onClose()
		end
	end)

	-- Right Column: Tabs + Tier Behavior Milestone Bar (0/4 -> 4/4) + Upgrade Lines
	local rightCol = Instance.new("Frame")
	rightCol.Name = "TracksPanel"
	rightCol.Size = UDim2.new(0.65, -48, 1, -(bodyTop + 12))
	rightCol.Position = UDim2.new(0.35, 30, 0, bodyTop)
	rightCol.BackgroundTransparency = 1
	rightCol.ClipsDescendants = true
	rightCol.ZIndex = 9
	rightCol.Parent = root

	local tabsBar = Instance.new("Frame")
	tabsBar.Name = "TrackTabs"
	tabsBar.Size = UDim2.new(1, 0, 0, 46)
	tabsBar.BackgroundTransparency = 1
	tabsBar.ZIndex = 10
	tabsBar.Parent = rightCol

	local tabButtons: { [string]: TextButton } = {}
	local refreshUI: () -> () = function() end

	-- v2.3 Row 64: BUY MAX uses Cyan/Gold (never Purple Robux color!)
	buyModeBtn.Activated:Connect(function()
		buyMaxMode = not buyMaxMode
		buyModeBtn.Text = if buyMaxMode then "BUY MAX ✓" else "BUY 1x"
		buyModeBtn.BackgroundColor3 = if buyMaxMode then C.CYAN_DARK else C.ORANGE
		refreshUI()
	end)

	for idx, trackId in balance.TRACK_ORDER do
		local meta = TRACK_META[trackId]
		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. trackId
		btn.Size = UDim2.fromScale(0.238, 1)
		btn.Position = UDim2.fromScale((idx - 1) * 0.254, 0)
		btn.Font = UiTheme.FONT_DISPLAY
		btn.Text = meta.label
		btn.TextColor3 = C.TEXT_WHITE
		btn.TextSize = 15
		btn.ZIndex = 10
		btn.Parent = tabsBar
		UiTheme.styleButton(btn, C.CARD_DARK, meta.color, 10)
		btn.Activated:Connect(function()
			selectedTrack = trackId
			refreshUI()
		end)
		tabButtons[trackId] = btn
	end

	-- Visual Tier Behavior Milestone Bar (0/4 -> 4/4, Row 46)
	local tierBanner = Instance.new("Frame")
	tierBanner.Name = "TierBehaviorBanner"
	tierBanner.Size = UDim2.new(1, 0, 0, 68)
	tierBanner.Position = UDim2.fromOffset(0, 54)
	tierBanner.BackgroundColor3 = C.ORANGE_DARK
	tierBanner.ZIndex = 10
	tierBanner.Parent = rightCol
	UiTheme.styleCard(tierBanner, C.ORANGE, 10, 2)
	local tierStroke = tierBanner:FindFirstChildOfClass("UIStroke") :: UIStroke

	local tierHead = Instance.new("TextLabel")
	tierHead.Size = UDim2.new(1, -56, 0, 20)
	tierHead.Position = UDim2.fromOffset(12, 6)
	tierHead.BackgroundTransparency = 1
	tierHead.Font = UiTheme.FONT_DISPLAY
	tierHead.Text = "NEXT TIER BEHAVIOR"
	tierHead.TextColor3 = Color3.fromRGB(255, 212, 136)
	tierHead.TextSize = 14
	tierHead.TextXAlignment = Enum.TextXAlignment.Left
	tierHead.ZIndex = 11
	tierHead.Parent = tierBanner

	-- VIEW ALL TIER BEHAVIORS info tooltip (?) button (v2.3 Row 74)
	local infoBtn = Instance.new("TextButton")
	infoBtn.Name = "TierInfoButton"
	infoBtn.Size = UDim2.fromOffset(26, 26)
	infoBtn.Position = UDim2.new(1, -34, 0, 6)
	infoBtn.Font = UiTheme.FONT_DISPLAY
	infoBtn.Text = "?"
	infoBtn.TextColor3 = C.TEXT_WHITE
	infoBtn.TextSize = 14
	infoBtn.ZIndex = 12
	infoBtn.Parent = tierBanner
	UiTheme.styleButton(infoBtn, C.PANEL_NAVY, C.GOLD, 13)
	infoBtn.Activated:Connect(function()
		local lines: { string } = {}
		for _, def in balance.TIER_BEHAVIORS do
			table.insert(
				lines,
				string.format("%s (%d): %s", def.name, def.requiredTrackLevelSum, def.description)
			)
		end
		callbacks.onNotice(table.concat(lines, "  |  "))
	end)

	local tierDesc = Instance.new("TextLabel")
	tierDesc.Size = UDim2.new(1, -24, 0, 18)
	tierDesc.Position = UDim2.fromOffset(12, 26)
	tierDesc.BackgroundTransparency = 1
	tierDesc.Font = UiTheme.FONT_BOLD
	tierDesc.Text = ""
	tierDesc.TextColor3 = C.TEXT_WHITE
	tierDesc.TextSize = 12
	tierDesc.TextTruncate = Enum.TextTruncate.AtEnd
	tierDesc.TextXAlignment = Enum.TextXAlignment.Left
	tierDesc.ZIndex = 11
	tierDesc.Parent = tierBanner

	local milestoneTrack = Instance.new("Frame")
	milestoneTrack.Name = "MilestoneProgressBg"
	milestoneTrack.Size = UDim2.new(1, -24, 0, 10)
	milestoneTrack.Position = UDim2.fromOffset(12, 50)
	milestoneTrack.BackgroundColor3 = C.BG_DARK
	milestoneTrack.ClipsDescendants = true
	milestoneTrack.ZIndex = 11
	milestoneTrack.Parent = tierBanner
	UiTheme.addCorner(milestoneTrack, 5)

	local milestoneFill = Instance.new("Frame")
	milestoneFill.Name = "MilestoneProgressFill"
	milestoneFill.Size = UDim2.fromScale(0, 1)
	milestoneFill.BackgroundColor3 = C.GOLD
	milestoneFill.BorderSizePixel = 0
	milestoneFill.ZIndex = 12
	milestoneFill.Parent = milestoneTrack
	UiTheme.addCorner(milestoneFill, 5)

	-- Scrollable Upgrade Line List
	local linesScroll = Instance.new("ScrollingFrame")
	linesScroll.Name = "LinesList"
	linesScroll.Size = UDim2.new(1, 0, 1, -132)
	linesScroll.Position = UDim2.fromOffset(0, 130)
	linesScroll.BackgroundTransparency = 1
	linesScroll.BorderSizePixel = 0
	linesScroll.ScrollBarThickness = 6
	linesScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	linesScroll.CanvasSize = UDim2.fromOffset(0, 0)
	linesScroll.ClipsDescendants = true
	linesScroll.ZIndex = 10
	linesScroll.Parent = rightCol
	UiTheme.addPadding(linesScroll, 2, 4, 18, 2)

	local linesLayout = Instance.new("UIListLayout")
	linesLayout.Padding = UDim.new(0, 8)
	linesLayout.SortOrder = Enum.SortOrder.LayoutOrder
	linesLayout.Parent = linesScroll

	-- Continuous 3D rocket idle turntable + drag spin in ViewportFrame (v2.3 Row 52)
	RunService.RenderStepped:Connect(function(dt: number)
		if root.Visible and previewModel ~= nil and previewRoot ~= nil then
			if not draggingSpin then
				spinAngle += dt * 0.65
			end
			RocketVisuals.pivotModularChassis(
				previewModel,
				previewRoot,
				CFrame.new(0, 0.2, 0)
					* CFrame.Angles(0, spinAngle, 0)
					* CFrame.Angles(math.rad(90), 0, 0)
			)
		end
	end)

	refreshUI = function()
		if lastState == nil or type(lastState.profile) ~= "table" then
			return
		end
		local profile = lastState.profile
		local levels = if type(profile.TrackLevels) == "table"
			then profile.TrackLevels
			else TrackSystem.defaultLevels()
		local rubble = if type(profile.Rubble) == "number" then profile.Rubble else 0
		-- FP4 row 41: CONDEMN raises every line cap by +5 per level.
		local condemnLevel = math.floor((profile.CondemnLevel :: number?) or 0)
		-- v2.3 Row 6/58: Prefer server-calculated stats, falling back to TrackSystem.computeStats
		local stats = if type(lastState.stats) == "table"
			then lastState.stats
			else TrackSystem.computeStats(
				levels,
				profile.ActiveSpecialization :: string?,
				condemnLevel
			)
		local morph = TrackSystem.computeMorph(levels)
		local sums = stats.trackSums or TrackSystem.getTrackSums(levels)
		local totalLvl = (sums.engine or 0)
			+ (sums.hull or 0)
			+ (sums.warhead or 0)
			+ (sums.guidance or 0)

		-- v2.3 Row 60: Celebratory callout when a new Qualitative Tier Behavior unlocks
		local curBehaviors = TrackSystem.getUnlockedBehaviors(levels)
		if knownBehaviorInit then
			for _, def in balance.TIER_BEHAVIORS do
				if curBehaviors[def.id] and not prevUnlockedBehaviors[def.id] then
					callbacks.onNotice(
						string.format(
							"★ TIER UNLOCKED: %s — %s",
							string.upper(def.name),
							def.description
						)
					)
				end
			end
		end
		prevUnlockedBehaviors = curBehaviors
		knownBehaviorInit = true

		rubblePill.Text = UiTheme.formatRubble(rubble)
		morphSub.Text = string.format("%s (Tier %d)", morph.chassisName, morph.chassisTier)

		-- FP4 row 31: tier-evolution fill is real total progress / exact total max.
		local trackMaxTotals = TrackSystem.getTrackMaxSums(condemnLevel)
		local totalMaxLvl = trackMaxTotals.engine
			+ trackMaxTotals.hull
			+ trackMaxTotals.warhead
			+ trackMaxTotals.guidance
		tierEvoFill.Size = UDim2.fromScale(math.clamp(totalLvl / math.max(1, totalMaxLvl), 0, 1), 1)

		local function resetStatPills()
			statFuelPill.Text = string.format("FUEL: %d", math.floor(stats.fuelCapacity + 0.5))
			statHullPill.Text = string.format("HULL: %d", math.floor(stats.maxIntegrity + 0.5))
			if selectedTrack == "guidance" then
				statSpeedPill.Text = string.format("TURN: %.0f", stats.turnRate)
				statSplashPill.Text = string.format("MAGNET: %.1f", stats.magnetRadius)
			else
				statSpeedPill.Text = string.format("SPEED: %d", math.floor(stats.cruiseSpeed + 0.5))
				statSplashPill.Text = string.format("SPLASH: %.1f", stats.splashRadius)
			end
		end
		resetStatPills()

		previewModel, previewRoot = build3DRocketInWorld(
			vpWorld,
			morph,
			tostring(profile.EquippedSkin or ""),
			math.floor((profile.CondemnLevel :: number?) or 0)
		)

		-- Rebuild Loadout Buttons with clean spacing "1 • LOADOUT 1" & active checkmark (v2.3 Rows 19, 62, 63)
		for _, child in loadoutsBar:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local ownsExtra = profile.OwnsExtraLoadouts == true
		local maxSlots = TrackSystem.getMaxLoadoutSlots(ownsExtra)
		local activeSlot = if type(profile.ActiveLoadoutIndex) == "number"
			then profile.ActiveLoadoutIndex
			else 1
		local savedLoadouts = if type(profile.BuildLoadouts) == "table"
			then profile.BuildLoadouts
			else {}

		for slot = 1, math.min(maxSlots, 6) do
			local lo = savedLoadouts[slot]
			local loName = if type(lo) == "table" and type(lo.name) == "string"
				then lo.name
				else ("LOADOUT " .. tostring(slot))
			local isAct = slot == activeSlot
			local btn = Instance.new("TextButton")
			btn.Name = "Loadout_" .. tostring(slot)
			btn.LayoutOrder = slot
			btn.Font = UiTheme.FONT_BOLD
			-- Row 105: clean BUILD labels (saved names stay in the profile;
			-- the button face is always the scannable "✓ BUILD n" form).
			local _ = loName
			btn.Text = UiLayout.loadoutButtonLabel(slot, isAct)
			btn.TextColor3 = C.TEXT_WHITE
			btn.TextSize = 11
			btn.TextTruncate = Enum.TextTruncate.AtEnd
			btn.ZIndex = 11
			btn.Parent = loadoutsBar
			UiTheme.styleButton(
				btn,
				if isAct then C.BLUE else C.CARD_ROW,
				if isAct then C.GOLD else C.BORDER_SUBTLE,
				6
			)
			btn.Activated:Connect(function()
				callbacks.onSelectLoadout(slot)
			end)
		end

		if not ownsExtra then
			local extraBtn = Instance.new("TextButton")
			extraBtn.Name = "ExtraSlotsPass"
			extraBtn.LayoutOrder = 99
			extraBtn.Font = UiTheme.FONT_BOLD
			extraBtn.Text = "+4 LOADOUTS • "
				.. UiTheme.formatRobux(UiTheme.getDisplayPriceRobux("pass_extra_loadouts"))
			extraBtn.TextColor3 = C.GOLD
			extraBtn.TextSize = 10
			extraBtn.ZIndex = 11
			extraBtn.Parent = loadoutsBar
			UiTheme.styleRobuxButton(extraBtn, 6)
			extraBtn.Activated:Connect(function()
				UiTheme.promptMonetizationItem("pass_extra_loadouts", callbacks.onNotice, extraBtn)
			end)
		end

		-- Update Track Tabs with track-level completion badges (v2.3 Row 71)
		local trackMaxSums = TrackSystem.getTrackMaxSums(condemnLevel) -- FP4 row 29: exact denominators from line definitions
		for trackId, btn in tabButtons do
			local meta = TRACK_META[trackId]
			local sVal = if trackId == "engine"
				then sums.engine
				elseif trackId == "hull" then sums.hull
				elseif trackId == "warhead" then sums.warhead
				else sums.guidance
			local maxS = trackMaxSums[trackId] or 40
			btn.Text = if sVal >= maxS
				then (meta.label .. " ✓")
				else string.format("%s %d/%d", meta.label, sVal, maxS)
			btn.BackgroundColor3 = if trackId == selectedTrack then meta.color else C.CARD_DARK
		end

		-- Update Tier Behavior Milestone Bar with exact math (v2.3 Row 5 & 59: never snaps back to 4/4!)
		local trackSum = if selectedTrack == "engine"
			then sums.engine
			elseif selectedTrack == "hull" then sums.hull
			elseif selectedTrack == "warhead" then sums.warhead
			else sums.guidance
		local trackMax = if selectedTrack == "engine"
			then trackMaxSums.engine
			elseif selectedTrack == "hull" then trackMaxSums.hull
			elseif selectedTrack == "warhead" then trackMaxSums.warhead
			else trackMaxSums.guidance
		local activeMeta = TRACK_META[selectedTrack]
		tierStroke.Color = activeMeta.color

		local nextBehavior: balance.TierBehaviorDef? = nil
		local unlockedBehavior: balance.TierBehaviorDef? = nil
		local highestReq = 0 -- FP4 row 31: derived from behavior defs below, never hard-coded
		for _, def in balance.TIER_BEHAVIORS do
			if def.trackId == selectedTrack then
				if def.requiredTrackLevelSum > highestReq then
					highestReq = def.requiredTrackLevelSum
				end
				if trackSum >= def.requiredTrackLevelSum then
					unlockedBehavior = def
				elseif nextBehavior == nil then
					nextBehavior = def
				end
			end
		end

		if nextBehavior ~= nil then
			local req = math.max(1, nextBehavior.requiredTrackLevelSum)
			tierHead.Text = string.format(
				"TIER MILESTONE: %s (%d / %d)",
				string.upper(nextBehavior.name),
				math.min(trackSum, req),
				req
			)
			tierDesc.Text = nextBehavior.description
			milestoneFill.Size = UDim2.fromScale(math.clamp(trackSum / req, 0, 1), 1)
		elseif unlockedBehavior ~= nil then
			tierHead.Text = string.format(
				"ALL TIERS UNLOCKED: %s (%d / %d ★)",
				string.upper(unlockedBehavior.name),
				trackSum,
				trackMax
			)
			tierDesc.Text = unlockedBehavior.description
			-- FP4 row 31: show real track progress (e.g. 17 / 80), never a
			-- fake-full 12 / 12 while the track itself is far from maxed.
			milestoneFill.Size =
				UDim2.fromScale(math.clamp(trackSum / math.max(1, trackMax), 0, 1), 1)
		end

		-- Rebuild Upgrade Lines with category tint, MAXED gold border, +delta hover, BUY +N (Rows 57, 65, 66, 67, 72)
		for _, child in linesScroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end

		local order = 0
		for _, line in balance.UPGRADE_LINES do
			if line.trackId == selectedTrack then
				order += 1
				local curLvl = levels[line.id] or 0
				local cost = TrackSystem.getUpgradeCost(line.id, curLvl, condemnLevel)
				local isMaxed = cost == nil
				local maxPreview = TrackSystem.computeBuyMaxPreview(profile, line.id)

				local row = Instance.new("Frame")
				row.Name = "Line_" .. line.id
				row.LayoutOrder = order
				row.Size = UDim2.new(1, -8, 0, 76)
				row.BackgroundColor3 = activeMeta.cardTint
				row.ClipsDescendants = true
				row.ZIndex = 11
				row.Parent = linesScroll
				UiTheme.styleCard(
					row,
					if isMaxed then C.GOLD else C.BORDER_SUBTLE,
					12,
					if isMaxed then 2 else 1.5
				)

				-- Live green +delta preview on hover (v2.3 Row 57)
				row.MouseEnter:Connect(function()
					if isMaxed then
						return
					end
					if line.id == "tank_capacity" then
						statFuelPill.Text = string.format(
							"FUEL: %d (+%d)",
							math.floor(stats.fuelCapacity + 0.5),
							math.floor(line.perLevelDelta)
						)
					elseif line.id == "max_integrity" then
						statHullPill.Text = string.format(
							"HULL: %d (+%d)",
							math.floor(stats.maxIntegrity + 0.5),
							math.floor(line.perLevelDelta)
						)
					elseif line.id == "throttle_power" then
						statSpeedPill.Text = string.format(
							"SPEED: %d (+%d)",
							math.floor(stats.cruiseSpeed + 0.5),
							math.floor(line.perLevelDelta)
						)
					elseif line.id == "splash_radius" then
						statSplashPill.Text = string.format(
							"SPLASH: %.1f (+%.1f)",
							stats.splashRadius,
							line.perLevelDelta
						)
					end
				end)
				row.MouseLeave:Connect(resetStatPills)

				local rowIcon = UiTheme.createIcon(row, line.id, 34)
				rowIcon.Position = UDim2.fromOffset(10, 20)

				local nameLbl = Instance.new("TextLabel")
				nameLbl.Size = UDim2.new(0.46, 0, 0, 24)
				nameLbl.Position = UDim2.fromOffset(52, 6)
				nameLbl.BackgroundTransparency = 1
				nameLbl.Font = UiTheme.FONT_DISPLAY
				nameLbl.Text = if isMaxed then ("★ " .. line.name) else line.name
				nameLbl.TextColor3 = if isMaxed then C.GOLD else C.TEXT_WHITE
				nameLbl.TextSize = 15
				nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
				nameLbl.TextXAlignment = Enum.TextXAlignment.Left
				nameLbl.ZIndex = 12
				nameLbl.Parent = row

				local statLbl = Instance.new("TextLabel")
				statLbl.Size = UDim2.new(0.46, 0, 0, 18)
				statLbl.Position = UDim2.fromOffset(52, 30)
				statLbl.BackgroundTransparency = 1
				statLbl.Font = UiTheme.FONT_BOLD
				statLbl.Text = describeLineStat(line, curLvl, stats)
				statLbl.TextColor3 = C.GREEN
				statLbl.TextSize = 11
				statLbl.TextTruncate = Enum.TextTruncate.AtEnd
				statLbl.TextXAlignment = Enum.TextXAlignment.Left
				statLbl.ZIndex = 12
				statLbl.Parent = row

				local pipBar = Instance.new("Frame")
				pipBar.Name = "SegmentedPips"
				pipBar.Size = UDim2.new(0.56, 0, 0, 10)
				pipBar.Position = UDim2.fromOffset(52, 54)
				pipBar.BackgroundTransparency = 1
				pipBar.ZIndex = 12
				pipBar.Parent = row

				local pipLayout = Instance.new("UIListLayout")
				pipLayout.FillDirection = Enum.FillDirection.Horizontal
				pipLayout.Padding = UDim.new(0, 3)
				pipLayout.Parent = pipBar

				local totalPips = math.min(10, math.max(1, line.maxLevel))
				local filledPips =
					math.floor((curLvl / math.max(1, line.maxLevel)) * totalPips + 0.001)
				for p = 1, totalPips do
					local pip = Instance.new("Frame")
					pip.Size = UDim2.new(1 / totalPips, -3, 1, 0)
					pip.BackgroundColor3 = if p <= filledPips then activeMeta.color else C.BG_DARK
					pip.BorderSizePixel = 0
					pip.ZIndex = 13
					pip.Parent = pipBar
					UiTheme.addCorner(pip, 3)
				end

				local buyBtn = Instance.new("TextButton")
				buyBtn.Name = "BuyButton"
				buyBtn.Size = UDim2.new(0.26, 0, 0, 50)
				buyBtn.Position = UDim2.new(0.72, 0, 0.5, -25)
				buyBtn.Font = UiTheme.FONT_DISPLAY
				buyBtn.TextSize = 13
				buyBtn.TextScaled = true
				buyBtn.ZIndex = 12
				buyBtn.Parent = row

				if cost == nil then
					buyBtn.BackgroundColor3 = Color3.fromRGB(72, 54, 14)
					buyBtn.Text = "★ MAXED"
					buyBtn.TextColor3 = C.GOLD
					buyBtn.Active = false
					UiTheme.addCorner(buyBtn, 10)
					UiTheme.addStroke(buyBtn, C.GOLD, 1.5)
					UiTheme.attachPressBounce(buyBtn)
				elseif rubble >= cost then
					if buyMaxMode and maxPreview.levelsToBuy > 0 then
						buyBtn.Text = string.format(
							"BUY +%d • %s",
							maxPreview.levelsToBuy,
							UiTheme.formatRubble(maxPreview.totalCost)
						)
					else
						buyBtn.Text = string.format("BUY %s", UiTheme.formatRubble(cost))
					end
					buyBtn.TextColor3 = C.TEXT_WHITE
					UiTheme.styleButton(buyBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
					UiTheme.addTextStroke(buyBtn, 2)
					buyBtn.Activated:Connect(function()
						triggerBoltOnFlash()
						callbacks.onUpgradeLine(line.id, buyMaxMode)
					end)
				else
					-- v2.3 Row 66: Dim unaffordable buttons with clear red price tag
					buyBtn.BackgroundColor3 = Color3.fromRGB(34, 38, 52)
					buyBtn.Text = string.format("🔒 %s", UiTheme.formatRubble(cost))
					buyBtn.TextColor3 = Color3.fromRGB(255, 118, 128)
					UiTheme.addCorner(buyBtn, 10)
					UiTheme.addStroke(buyBtn, Color3.fromRGB(120, 48, 56), 1.5)
					UiTheme.attachPressBounce(buyBtn)
					-- Fix Pass 4 row 21: tapping an unaffordable upgrade offers
					-- the scaled Rubble Packs tab instead of a dead button.
					buyBtn.Activated:Connect(function()
						if callbacks.onNeedMoreRubble ~= nil then
							callbacks.onNeedMoreRubble()
						else
							callbacks.onNotice("Need more Rubble? Open SHOP → RUBBLE PACKS!")
						end
					end)
				end
			end
		end
	end

	return {
		root = root,
		setVisible = function(visible: boolean)
			root.Visible = visible
			if visible then
				refreshUI()
			end
		end,
		refresh = function(state: { [string]: any })
			lastState = state
			if root.Visible then
				refreshUI()
			end
		end,
		closeFromBack = function()
			if root.Visible then
				root.Visible = false
				callbacks.onClose()
			end
		end,
	}
end

return ShopSurface
