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

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))

local UiTheme = require(script.Parent.UiTheme)

local ShopSurface = {}

export type ShopCallbacks = {
	onUpgradeLine: (string, boolean?) -> (),
	onSelectLoadout: (number) -> (),
	onLaunchFromGarage: (() -> ())?,
	onClose: () -> (),
	onNotice: (string) -> (),
}

export type ShopHandle = {
	root: Frame,
	setVisible: (boolean) -> (),
	refresh: ({ [string]: any }) -> (),
}

local TRACK_META: { [string]: { label: string, color: Color3 } } = {
	engine = { label = "ENGINE", color = UiTheme.COLORS.ORANGE },
	hull = { label = "HULL", color = UiTheme.COLORS.CYAN },
	warhead = { label = "WARHEAD", color = UiTheme.COLORS.RED_TRACK },
	guidance = { label = "GUIDANCE", color = UiTheme.COLORS.GREEN },
}

local function build3DRocketInWorld(
	world: WorldModel,
	morph: TrackSystem.MorphDescriptor,
	skin: string,
	condemnLevel: number
): Model
	for _, child in world:GetChildren() do
		child:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "PreviewRocket"
	model.Parent = world

	local function part(
		name: string,
		sz: Vector3,
		cf: CFrame,
		col: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.Size = sz
		p.CFrame = cf
		p.Color = col
		p.Material = mat
		if shape ~= nil then
			p.Shape = shape
		end
		p.Parent = model
		return p
	end

	local bodyColor = Color3.fromRGB(194, 154, 108)
	local bodyMat = Enum.Material.Cardboard
	if skin == "gold" then
		bodyColor = Color3.fromRGB(252, 212, 44)
		bodyMat = Enum.Material.Metal
	elseif skin == "chrome" then
		bodyColor = Color3.fromRGB(224, 232, 244)
		bodyMat = Enum.Material.Metal
	elseif skin == "hazard_stripe" then
		bodyColor = Color3.fromRGB(246, 158, 18)
		bodyMat = Enum.Material.SmoothPlastic
	elseif morph.chassisTier >= 3 then
		bodyColor = Color3.fromRGB(224, 232, 242)
		bodyMat = Enum.Material.Metal
	elseif morph.chassisTier >= 1 then
		bodyColor = Color3.fromRGB(162, 178, 198)
		bodyMat = Enum.Material.SmoothPlastic
	end

	local fuselage = part(
		"Fuselage",
		Vector3.new(2.2 * morph.engineTankScale, 7.2, 2.2 * morph.engineTankScale),
		CFrame.new(0, 0, 0),
		bodyColor,
		bodyMat
	)
	model.PrimaryPart = fuselage

	-- Glass canopy detail (Row 47)
	part(
		"GlassCanopy",
		Vector3.new(1.3, 1.5, 1.3),
		CFrame.new(0, 2.2, 0.8),
		Color3.fromRGB(96, 226, 255),
		Enum.Material.Glass,
		Enum.PartType.Ball
	)

	-- Warhead nose cone
	part(
		"NoseCone",
		Vector3.new(
			1.8 * morph.warheadTipScale,
			2.4 * morph.warheadTipScale,
			1.8 * morph.warheadTipScale
		),
		CFrame.new(0, 4.4, 0),
		if morph.warheadTipScale >= 1.3
			then Color3.fromRGB(246, 118, 24)
			else Color3.fromRGB(232, 46, 62),
		if morph.warheadTipScale >= 1.3 then Enum.Material.Neon else Enum.Material.Metal
	)

	-- Hull armor collars
	for i = 1, morph.hullArmorPlates do
		part(
			"Armor_" .. tostring(i),
			Vector3.new(2.55, 0.6, 2.55),
			CFrame.new(0, -2.0 + i * 1.15, 0),
			Color3.fromRGB(72, 86, 108),
			Enum.Material.DiamondPlate
		)
	end

	-- Guidance fins
	local finCount = math.max(2, morph.guidanceStabilizers + 2)
	for i = 1, finCount do
		local ang = (i - 1) * (math.pi * 2 / finCount)
		part(
			"Fin_" .. tostring(i),
			Vector3.new(0.25, 2.3, 1.5),
			CFrame.Angles(0, ang, 0) * CFrame.new(1.45, -2.0, 0),
			if morph.guidanceStabilizers >= 2
				then Color3.fromRGB(36, 198, 255)
				else Color3.fromRGB(232, 54, 68),
			Enum.Material.SmoothPlastic
		)
	end

	-- Engine nozzles
	for i = 1, math.max(1, morph.engineNozzleCount) do
		local ang = (i - 1) * (math.pi * 2 / math.max(1, morph.engineNozzleCount))
		part(
			"Nozzle_" .. tostring(i),
			Vector3.new(0.85, 1.5, 0.85),
			CFrame.new(math.cos(ang) * 0.9, -4.0, math.sin(ang) * 0.9),
			Color3.fromRGB(52, 66, 86),
			Enum.Material.Metal
		)
	end

	-- Golden Condemn aura ring if prestiged
	if condemnLevel > 0 then
		part(
			"CondemnAura",
			Vector3.new(0.2, 5.2, 5.2),
			CFrame.new(0, -4.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
	end

	return model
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
	local previewModel: Model? = nil

	local topInset = UiTheme.getSafeTopInset()
	local headerTop = topInset + 4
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
	rubblePill.Text = "RUBBLE: 0"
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
	morphSub.Size = UDim2.new(1, -24, 0, 20)
	morphSub.Position = UDim2.fromOffset(12, 8)
	morphSub.BackgroundTransparency = 1
	morphSub.Font = UiTheme.FONT_DISPLAY
	morphSub.Text = "Cardboard Bottle Rocket (Tier 0)"
	morphSub.TextColor3 = C.CYAN
	morphSub.TextSize = 14
	morphSub.TextTruncate = Enum.TextTruncate.AtEnd
	morphSub.TextXAlignment = Enum.TextXAlignment.Left
	morphSub.ZIndex = 10
	morphSub.Parent = leftCol

	-- Live Spinning 3D ViewportFrame (Row 45 — replaces 2D brown rectangle!)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Rocket3DViewport"
	viewport.Size = UDim2.new(1, -24, 1, -230)
	viewport.Position = UDim2.fromOffset(12, 32)
	viewport.BackgroundColor3 = Color3.fromRGB(14, 24, 42)
	viewport.BackgroundTransparency = 0.25
	viewport.Ambient = Color3.fromRGB(170, 188, 214)
	viewport.LightColor = Color3.fromRGB(255, 245, 224)
	viewport.LightDirection = Vector3.new(-1, -1, -1)
	viewport.ZIndex = 10
	viewport.Parent = leftCol
	UiTheme.addCorner(viewport, 12)
	UiTheme.addStroke(viewport, C.BORDER_SUBTLE, 1.5)

	local vpWorld = Instance.new("WorldModel")
	vpWorld.Parent = viewport

	local vpCam = Instance.new("Camera")
	vpCam.CFrame = CFrame.lookAt(Vector3.new(0, 1.5, 13.5), Vector3.new(0, 0.2, 0))
	vpCam.Parent = viewport
	viewport.CurrentCamera = vpCam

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

	-- Build Loadouts Bar (2 free + paid Extra Slots)
	local loadoutsBar = Instance.new("Frame")
	loadoutsBar.Name = "LoadoutsBar"
	loadoutsBar.Size = UDim2.new(1, -24, 0, 62)
	loadoutsBar.Position = UDim2.new(0, 12, 1, -128)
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

	buyModeBtn.Activated:Connect(function()
		buyMaxMode = not buyMaxMode
		buyModeBtn.Text = if buyMaxMode then "BUY MAX" else "BUY 1x"
		buyModeBtn.BackgroundColor3 = if buyMaxMode then C.PURPLE else C.ORANGE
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
	tierHead.Size = UDim2.new(1, -24, 0, 20)
	tierHead.Position = UDim2.fromOffset(12, 6)
	tierHead.BackgroundTransparency = 1
	tierHead.Font = UiTheme.FONT_DISPLAY
	tierHead.Text = "NEXT TIER BEHAVIOR"
	tierHead.TextColor3 = Color3.fromRGB(255, 212, 136)
	tierHead.TextSize = 14
	tierHead.TextXAlignment = Enum.TextXAlignment.Left
	tierHead.ZIndex = 11
	tierHead.Parent = tierBanner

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

	-- Continuous 3D rocket spin in ViewportFrame
	RunService.RenderStepped:Connect(function(dt: number)
		if root.Visible and previewModel ~= nil then
			spinAngle += dt * 0.9
			previewModel:PivotTo(CFrame.Angles(0, spinAngle, 0))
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
		local stats = TrackSystem.computeStats(levels)
		local morph = TrackSystem.computeMorph(levels)
		local sums = stats.trackSums

		rubblePill.Text = string.format("RUBBLE: %s", UiTheme.formatNumber(rubble))
		morphSub.Text = string.format("%s (Tier %d)", morph.chassisName, morph.chassisTier)

		statFuelPill.Text = string.format("FUEL: %d", math.floor(stats.fuelCapacity + 0.5))
		statHullPill.Text = string.format("HULL: %d", math.floor(stats.maxIntegrity + 0.5))
		statSpeedPill.Text = string.format("SPEED: %d", math.floor(stats.cruiseSpeed + 0.5))
		statSplashPill.Text = string.format("SPLASH: %.1f", stats.splashRadius)

		previewModel = build3DRocketInWorld(
			vpWorld,
			morph,
			tostring(profile.EquippedSkin or ""),
			math.floor((profile.CondemnLevel :: number?) or 0)
		)

		-- Rebuild Loadout Buttons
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
				else ("SLOT " .. tostring(slot))
			local btn = Instance.new("TextButton")
			btn.Name = "Loadout_" .. tostring(slot)
			btn.LayoutOrder = slot
			btn.Font = UiTheme.FONT_BOLD
			btn.Text = string.format("%d:%s", slot, string.upper(loName))
			btn.TextColor3 = C.TEXT_WHITE
			btn.TextSize = 11
			btn.TextTruncate = Enum.TextTruncate.AtEnd
			btn.ZIndex = 11
			btn.Parent = loadoutsBar
			UiTheme.styleButton(btn, if slot == activeSlot then C.BLUE else C.CARD_ROW, nil, 6)
			btn.Activated:Connect(function()
				callbacks.onSelectLoadout(slot)
			end)
		end

		if not ownsExtra then
			local extraBtn = Instance.new("TextButton")
			extraBtn.Name = "ExtraSlotsPass"
			extraBtn.LayoutOrder = 99
			extraBtn.Font = UiTheme.FONT_BOLD
			extraBtn.Text =
				string.format("+4 (%d R$)", balance.MONETIZATION.pass_extra_loadouts.priceRobux)
			extraBtn.TextColor3 = C.GOLD
			extraBtn.TextSize = 10
			extraBtn.ZIndex = 11
			extraBtn.Parent = loadoutsBar
			UiTheme.styleButton(extraBtn, C.PURPLE_DARK, C.GOLD, 6)
			extraBtn.Activated:Connect(function()
				UiTheme.promptMonetizationItem("pass_extra_loadouts", callbacks.onNotice)
			end)
		end

		-- Update Track Tabs
		for trackId, btn in tabButtons do
			local meta = TRACK_META[trackId]
			btn.BackgroundColor3 = if trackId == selectedTrack then meta.color else C.CARD_DARK
		end

		-- Update Tier Behavior Milestone Bar (0/4 -> 4/4, Row 46)
		local trackSum = if selectedTrack == "engine"
			then sums.engine
			elseif selectedTrack == "hull" then sums.hull
			elseif selectedTrack == "warhead" then sums.warhead
			else sums.guidance
		local activeMeta = TRACK_META[selectedTrack]
		tierStroke.Color = activeMeta.color

		local nextBehavior: balance.TierBehaviorDef? = nil
		local unlockedBehavior: balance.TierBehaviorDef? = nil
		for _, def in balance.TIER_BEHAVIORS do
			if def.trackId == selectedTrack then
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
				trackSum,
				req
			)
			tierDesc.Text = nextBehavior.description
			milestoneFill.Size = UDim2.fromScale(math.clamp(trackSum / req, 0, 1), 1)
		elseif unlockedBehavior ~= nil then
			tierHead.Text =
				string.format("MAX TIER UNLOCKED: %s (4/4)", string.upper(unlockedBehavior.name))
			tierDesc.Text = unlockedBehavior.description
			milestoneFill.Size = UDim2.fromScale(1, 1)
		end

		-- Rebuild Upgrade Lines with 10-pip segmented level bars & custom icons (Rows 11, 46)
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
				local cost = TrackSystem.getUpgradeCost(line.id, curLvl)

				local row = Instance.new("Frame")
				row.Name = "Line_" .. line.id
				row.LayoutOrder = order
				row.Size = UDim2.new(1, -8, 0, 76)
				row.BackgroundColor3 = C.CARD_ROW
				row.ClipsDescendants = true
				row.ZIndex = 11
				row.Parent = linesScroll
				UiTheme.styleCard(row, C.BORDER_SUBTLE, 12, 1.5)

				local rowIcon = UiTheme.createIcon(row, line.id, 34)
				rowIcon.Position = UDim2.fromOffset(10, 20)

				local nameLbl = Instance.new("TextLabel")
				nameLbl.Size = UDim2.new(0.46, 0, 0, 24)
				nameLbl.Position = UDim2.fromOffset(52, 6)
				nameLbl.BackgroundTransparency = 1
				nameLbl.Font = UiTheme.FONT_DISPLAY
				nameLbl.Text = line.name
				nameLbl.TextColor3 = C.TEXT_WHITE
				nameLbl.TextSize = 16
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

				-- Visual 10-pip segmented level bar (Row 46)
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
				buyBtn.Size = UDim2.new(0.24, 0, 0, 50)
				buyBtn.Position = UDim2.new(0.74, 0, 0.5, -25)
				buyBtn.Font = UiTheme.FONT_DISPLAY
				buyBtn.TextSize = 14
				buyBtn.ZIndex = 12
				buyBtn.Parent = row

				if cost == nil then
					buyBtn.BackgroundColor3 = C.PANEL_NAVY
					buyBtn.Text = "MAXED"
					buyBtn.TextColor3 = C.TEXT_MUTED
					buyBtn.Active = false
					UiTheme.addCorner(buyBtn, 10)
				elseif rubble >= cost then
					buyBtn.Text = string.format(
						"%s %s R",
						if buyMaxMode then "MAX" else "BUY",
						UiTheme.formatNumber(cost)
					)
					buyBtn.TextColor3 = C.TEXT_WHITE
					UiTheme.styleButton(buyBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
					UiTheme.addTextStroke(buyBtn, 2)
					buyBtn.Activated:Connect(function()
						triggerBoltOnFlash()
						callbacks.onUpgradeLine(line.id, buyMaxMode)
					end)
				else
					buyBtn.BackgroundColor3 = C.PANEL_NAVY
					buyBtn.Text = string.format("%s R", UiTheme.formatNumber(cost))
					buyBtn.TextColor3 = C.TEXT_MUTED
					UiTheme.addCorner(buyBtn, 10)
					UiTheme.addStroke(buyBtn, C.BORDER_SUBTLE, 1)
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
	}
end

return ShopSurface
