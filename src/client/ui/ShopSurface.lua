--!strict
--[[
	ShopSurface — Rocket Garage & 4-Track Upgrades (Fix Pass 4 §6, rows
	161–190, building on the v2.3 overhaul):

	- Row 161/162: 40° FOV Garage camera solved for ~75% rocket fill, studio
	  3-point lighting and a turntable disc inside the ViewportFrame.
	- Row 163: the preview model comes from RocketVisuals.buildModularChassis
	  — the exact builder the in-flight rocket uses (1:1 sync).
	- Rows 164/165/166: six live stat pills (FUEL, HULL, SPEED, DAMAGE,
	  TURN, MAGNET) with green +delta previews for the selected upgrade.
	- Row 167/178: every upgrade line is listed; MAXED lines sink to the
	  bottom of the scroll list behind a gold shimmer bar.
	- Row 168: visible scrollbar + bottom fade gradient on the line list.
	- Row 169: bolt-on flash + "⚡ BOLTED ON!" burst in the viewport and a
	  power-up chime (HudController bolt hook) on purchase.
	- Rows 171/172/173: tier-milestone nodes at 10/20/30/40, a "?" modal
	  listing the track's qualitative behaviors, NEW ABILITY banner.
	- Row 174: SPECIALIZATION CORE selector (one active core per loadout).
	- Rows 175/176: BUY +1 / BUY +5 / BUY MAX with level-jump labels and a
	  single server remote per click.
	- Row 177: unaffordable buttons dim muted red and route to Rubble Packs.
	- Row 179: Tier Evolution progress under the chassis name.
	- Row 180: COSMETICS / EQUIP quick-toggle cycling owned items.
	- Row 181: SAVE / RENAME / ICON picker for Build Loadout presets.
	- Row 182/183: tab completion fractions; right panel tinted per track.
	- Row 184: distinct vector icon per upgrade line (UiTheme.createIcon).
	- Row 185: "current → next (+delta)" effect string on every card.
	- Row 186: extra gap between Loadouts and LAUNCH FROM GARAGE!.
	- Row 187: two-tap RESET / RESPEC (refund minus small fee, server-side).
	- Row 188: Rubble counter rolls smoothly when spending.
	- Row 189: BACK TO HUB cross-fades (animated blur-out, no black flash).
	- Row 190: positions re-apply GuiService:GetGuiInset() on every refresh.
	All layout math lives in the pure shared GarageLayout module.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))
local GarageLayout = require(Shared:WaitForChild("GarageLayout"))
local Ftue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FtueAccessibility"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))
local UiLayout = require(Shared:WaitForChild("UiLayout"))
local MobilePerf = require(Shared:WaitForChild("MobilePerf"))

local RocketVisuals = require(script.Parent.Parent.RocketVisuals)
local UiTheme = require(script.Parent.UiTheme)

local ShopSurface = {}

export type ShopCallbacks = {
	onUpgradeLine: (string, boolean?, number?) -> (),
	onSelectLoadout: (number) -> (),
	onSelectSpecialization: ((string) -> ())?,
	onEquipCosmetic: ((string, string) -> ())?,
	onSaveLoadout: ((number?) -> ())?,
	onRenameLoadout: ((number?, string?, string?) -> ())?,
	onRespecTracks: (() -> ())?,
	onLaunchFromGarage: (() -> ())?,
	onTestFlight: (() -> ())?, -- FP5 item 111: 1-tap Garage TEST FLIGHT
	-- FP5 item 287: tier-unlock chord + tab-switch click hooks.
	onTierUnlock: (() -> ())?,
	onTabSwitch: (() -> ())?,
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

local COSMETIC_SLOTS: { { slot: string, label: string, ownedKey: string, equipKey: string } } = {
	{ slot = "skin", label = "SKIN", ownedKey = "OwnedSkins", equipKey = "EquippedSkin" },
	{ slot = "trail", label = "TRAIL", ownedKey = "OwnedTrails", equipKey = "EquippedTrail" },
	{
		slot = "shatter_fx",
		label = "FX",
		ownedKey = "OwnedShatterFX",
		equipKey = "EquippedShatterFX",
	},
	{
		slot = "audio_fx",
		label = "HORN",
		ownedKey = "OwnedAudioFX",
		equipKey = "EquippedAudioFX",
	},
}

-- Builds the exact same modular rocket as in-flight (row 163) plus the
-- studio turntable disc and 3-point light rig (row 162).
local function build3DRocketInWorld(
	world: WorldModel,
	morph: TrackSystem.MorphDescriptor,
	skin: string,
	condemnLevel: number
): (Model, Part, { Part })
	for _, child in world:GetChildren() do
		child:Destroy()
	end

	-- Turntable disc + neon rim under the upright rocket (row 162).
	local discY = GarageLayout.turntableDiscY(morph.chassisTier)
	local rim = Instance.new("Part")
	rim.Name = "TurntableRim"
	rim.Anchored = true
	rim.CanCollide = false
	rim.CanQuery = false
	rim.CanTouch = false
	rim.Shape = Enum.PartType.Cylinder
	rim.Size = Vector3.new(
		GarageLayout.TURNTABLE_DISC_THICKNESS * 0.6,
		GarageLayout.TURNTABLE_RIM_DIAMETER,
		GarageLayout.TURNTABLE_RIM_DIAMETER
	)
	rim.CFrame = CFrame.new(0, discY - GarageLayout.TURNTABLE_DISC_THICKNESS * 0.4, 0)
		* CFrame.Angles(0, 0, math.rad(90))
	rim.Color = Color3.fromRGB(56, 224, 255)
	rim.Material = Enum.Material.Neon
	rim.Parent = world

	local disc = Instance.new("Part")
	disc.Name = "TurntableDisc"
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.Shape = Enum.PartType.Cylinder
	disc.Size = Vector3.new(
		GarageLayout.TURNTABLE_DISC_THICKNESS,
		GarageLayout.TURNTABLE_DISC_DIAMETER,
		GarageLayout.TURNTABLE_DISC_DIAMETER
	)
	disc.CFrame = CFrame.new(0, discY, 0) * CFrame.Angles(0, 0, math.rad(90))
	disc.Color = Color3.fromRGB(36, 48, 72)
	disc.Material = Enum.Material.Metal
	disc.Parent = world

	-- Studio 3-point lighting: visible bulb + PointLight per rig light.
	for _, light in GarageLayout.STUDIO_LIGHTS do
		local host = Instance.new("Part")
		host.Name = light.name .. "Host"
		host.Anchored = true
		host.CanCollide = false
		host.CanQuery = false
		host.CanTouch = false
		host.Shape = Enum.PartType.Ball
		host.Size = Vector3.new(0.35, 0.35, 0.35)
		host.CFrame = CFrame.new(light.x, light.y, light.z)
		host.Color = Color3.fromRGB(light.r, light.g, light.b)
		host.Material = Enum.Material.Neon
		host.Transparency = 0.25
		host.Parent = world
		local pl = Instance.new("PointLight")
		pl.Name = light.name
		pl.Color = Color3.fromRGB(light.r, light.g, light.b)
		pl.Brightness = light.brightness
		pl.Range = light.rangeStuds
		pl.Parent = host
	end

	-- FP5 item 125: animated blueprint grid on the back wall of the
	-- ViewportFrame world (pulsed in the RenderStepped loop).
	local gridParts: { Part } = {}
	for _, line in GarageLayout.blueprintGridLines() do
		local gp = Instance.new("Part")
		gp.Name = "BlueprintGrid"
		gp.Anchored = true
		gp.CanCollide = false
		gp.CanQuery = false
		gp.CanTouch = false
		gp.CastShadow = false
		gp.Material = Enum.Material.Neon
		gp.Color = Color3.fromRGB(56, 190, 255)
		gp.Transparency = 0.82
		if line.axis == "x" then
			gp.Size = Vector3.new(0.06, 9.5, 0.06)
			gp.CFrame = CFrame.new(line.offset, GarageLayout.ROCKET_CENTER_Y, -6.5)
		else
			gp.Size = Vector3.new(12.5, 0.06, 0.06)
			gp.CFrame = CFrame.new(0, GarageLayout.ROCKET_CENTER_Y + line.offset, -6.5)
		end
		gp.Parent = world
		table.insert(gridParts, gp)
	end

	local model, root = RocketVisuals.buildModularChassis(world, morph, skin, condemnLevel)
	-- Stand nose-up upright on the Garage turntable (pitch +90° around X)
	RocketVisuals.pivotModularChassis(
		model,
		root,
		CFrame.new(0, GarageLayout.ROCKET_CENTER_Y, 0) * CFrame.Angles(math.rad(90), 0, 0)
	)
	return model, root, gridParts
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
		return string.format("-%.2f%% Burn", (1 - stats.fuelBurnMult) * 100) -- FP5 item 120: 2dp so late levels never read +0
	elseif id == "throttle_power" then
		return string.format(
			"%d m/s (+%d)",
			math.floor(stats.cruiseSpeed + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "cell_potency" then
		return string.format("+%.2f%% Cell Yield", (stats.cellPotencyMult - 1) * 100)
	elseif id == "max_integrity" then
		return string.format(
			"%d Hull (+%d)",
			math.floor(stats.maxIntegrity + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "flat_armor" then
		return string.format("-%.2f Impact Cost", stats.flatArmor)
	elseif id == "heavy_plating" then
		return string.format("-%.2f%% Heavy Cost", stats.heavyPlatingReduction * 100)
	elseif id == "shield_potency" then
		return string.format("+%.2f%% Shield Yield", (stats.shieldPotencyMult - 1) * 100)
	elseif id == "hull_regen" then
		return string.format("+%.3f Hull/s", stats.hullRegenPerSec)
	elseif id == "mass_class" then
		return string.format("Mass %.2f", stats.massClass)
	elseif id == "splash_radius" then
		return string.format("%.1f Stud Splash", stats.splashRadius)
	elseif id == "weak_point_mult" then
		return string.format("+%d%% Core Focus", math.floor(stats.weakPointBonus * 100 + 0.5))
	elseif id == "ricochet_mastery" then
		-- FP5 item 120: damage % moves every level (retention caps at 92%),
		-- so the card always shows a perceptible delta.
		return string.format(
			"%d Bounces (%.0f%%) - %.0f%% Ricochet Dmg",
			stats.ricochetMaxBounces,
			stats.ricochetEnergyRetention * 100,
			stats.ricochetDamageMult * 100
		)
	elseif id == "penetration" then
		return string.format("-%.2f%% Drag", stats.penetrationDampBonus * 100)
	elseif id == "turn_rate" then
		return string.format("%.1f Turn Rate", stats.turnRate)
	elseif id == "throttle_response" then
		return string.format("%.2fx Response", stats.throttleResponse)
	elseif id == "magnet_radius" then
		return string.format("%.1f Stud Magnet", stats.magnetRadius)
	elseif id == "air_brake" then
		return string.format("%.1f%% Brake Eff.", (1 - stats.airBrakeFuelCostMult) * 100)
	end
	return string.format("Level %d / %d", lvl, line.maxLevel)
end

function ShopSurface.create(parent: Instance, callbacks: ShopCallbacks): ShopHandle
	local C = UiTheme.COLORS
	local selectedTrack = "engine"
	local buyMode = "single"
	local lastState: { [string]: any }? = nil
	local spinAngle = 0
	local draggingSpin = false
	local lastDragX = 0
	local previewModel: Model? = nil
	local previewRoot: Part? = nil
	local blueprintParts: { Part } = {}
	local prevUnlockedBehaviors: { [string]: boolean } = {}
	local prevChassisTier = 0
	local knownChassisTier = false
	local pendingCompareSlot = 0
	local knownBehaviorInit = false
	local selectedLineId: string? = nil
	local previewStats: any = nil
	local previewLevels: TrackSystem.TrackLevels? = nil
	local previewSpec = ""
	local previewCondemn = 0
	local displayedRubble: number? = nil
	local rubbleAnimFrom = 0
	local rubbleAnimTo = 0
	local rubbleAnimElapsed = 0
	local rubbleAnimActive = false
	local respecArmed = false
	local closeToken = 0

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

	-- Header Bar (Row 4 inset-safe + BUY 1x / +5 / MAX toggle)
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
	buyModeBtn.Text = GarageLayout.buyModeButtonText(buyMode)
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

	-- Left Column: 3D preview + 6 stat pills + cosmetics/spec/utility rows
	-- + loadouts + LAUNCH. Bottom-up stack (offsets from the bottom edge):
	-- launch 10..58 | gap 16 | loadouts 74..132 | utility 138..168 |
	-- spec 174..208 | cosmetics 214..246 | stats 252..337 (grid top -337)
	-- viewport bottom sits 10px above the stats grid (bottom edge -347).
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

	-- Row 179: Tier Evolution label under the chassis name.
	local tierEvoLabel = Instance.new("TextLabel")
	tierEvoLabel.Name = "TierEvolutionLabel"
	tierEvoLabel.Size = UDim2.new(1, -24, 0, 11)
	tierEvoLabel.Position = UDim2.fromOffset(12, 35)
	tierEvoLabel.BackgroundTransparency = 1
	tierEvoLabel.Font = UiTheme.FONT_BOLD
	tierEvoLabel.Text = "TIER EVOLUTION T0▸T1▸T2▸T3▸T4"
	tierEvoLabel.TextColor3 = C.TEXT_MUTED
	tierEvoLabel.TextSize = 9
	tierEvoLabel.TextTruncate = Enum.TextTruncate.AtEnd
	tierEvoLabel.TextXAlignment = Enum.TextXAlignment.Left
	tierEvoLabel.ZIndex = 10
	tierEvoLabel.Parent = leftCol

	-- FP5 item 109: Build Archetype Label (+ item 102 synergy badges).
	local archetypeLabel = Instance.new("TextLabel")
	archetypeLabel.Name = "BuildArchetypeLabel"
	archetypeLabel.Size = UDim2.new(1, -24, 0, 12)
	archetypeLabel.Position = UDim2.fromOffset(12, 48)
	archetypeLabel.BackgroundTransparency = 1
	archetypeLabel.Font = UiTheme.FONT_BOLD
	archetypeLabel.Text = "CARDBOARD ROOKIE"
	archetypeLabel.TextColor3 = C.GOLD
	archetypeLabel.TextSize = 10
	archetypeLabel.TextTruncate = Enum.TextTruncate.AtEnd
	archetypeLabel.TextXAlignment = Enum.TextXAlignment.Left
	archetypeLabel.ZIndex = 10
	archetypeLabel.Parent = leftCol

	-- Studio-lit 3D ViewportFrame (rows 161/162) + drag-to-rotate.
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Rocket3DViewport"
	viewport.Size = UDim2.new(1, -24, 1, -409)
	viewport.Position = UDim2.fromOffset(12, 62)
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
	vpCam.FieldOfView = GarageLayout.VIEWPORT_FOV
	local camSpec0 = GarageLayout.garageCamera(0)
	vpCam.CFrame = CFrame.lookAt(
		Vector3.new(0, camSpec0.camY, camSpec0.distance),
		Vector3.new(0, camSpec0.lookY, 0)
	)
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

	-- Bolt-on flash + burst label inside the 3D viewport (row 169).
	local boltFlash = Instance.new("Frame")
	boltFlash.Name = "BoltOnFlash"
	boltFlash.Size = UDim2.fromScale(1, 1)
	boltFlash.BackgroundColor3 = C.GOLD
	boltFlash.BackgroundTransparency = 1
	boltFlash.ZIndex = 12
	boltFlash.Parent = viewport
	UiTheme.addCorner(boltFlash, 12)

	local boltLabel = Instance.new("TextLabel")
	boltLabel.Name = "BoltOnLabel"
	boltLabel.Size = UDim2.fromOffset(190, 30)
	boltLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	boltLabel.Position = UDim2.fromScale(0.5, 0.16)
	boltLabel.BackgroundTransparency = 1
	boltLabel.Font = UiTheme.FONT_ARCADE
	boltLabel.Text = "⚡ BOLTED ON!"
	boltLabel.TextColor3 = C.GOLD
	boltLabel.TextSize = 20
	boltLabel.TextTransparency = 1
	boltLabel.ZIndex = 13
	boltLabel.Parent = viewport
	UiTheme.addTextStroke(boltLabel, 2.5)
	local boltScale = Instance.new("UIScale")
	boltScale.Scale = 0.6
	boltScale.Parent = boltLabel

	-- FP5 item 123: Rocket Evolution! celebration modal (1s) over the
	-- spinning 3D reveal whenever the chassis tier climbs.
	local evolutionModal = Instance.new("Frame")
	evolutionModal.Name = "RocketEvolutionModal"
	evolutionModal.AnchorPoint = Vector2.new(0.5, 0.5)
	evolutionModal.Position = UDim2.fromScale(0.5, 0.5)
	evolutionModal.Size = UDim2.fromOffset(230, 92)
	evolutionModal.BackgroundColor3 = C.PANEL_NAVY
	evolutionModal.BackgroundTransparency = 0.08
	evolutionModal.Visible = false
	evolutionModal.ZIndex = 16
	evolutionModal.Parent = viewport
	UiTheme.styleCard(evolutionModal, C.GOLD, 14, 2.5)

	local evolutionLabel = Instance.new("TextLabel")
	evolutionLabel.Name = "RocketEvolutionLabel"
	evolutionLabel.Size = UDim2.fromScale(1, 1)
	evolutionLabel.BackgroundTransparency = 1
	evolutionLabel.Font = UiTheme.FONT_ARCADE
	evolutionLabel.Text = "ROCKET EVOLUTION!"
	evolutionLabel.TextColor3 = C.GOLD
	evolutionLabel.TextSize = 22
	evolutionLabel.TextScaled = true
	evolutionLabel.TextWrapped = true
	evolutionLabel.ZIndex = 17
	evolutionLabel.Parent = evolutionModal
	UiTheme.addTextStroke(evolutionLabel, 2.5)

	-- FP5 item 110: 4-bar Radar profile overlay (bottom-left of viewport).
	local radarFrame = Instance.new("Frame")
	radarFrame.Name = "RadarProfile"
	radarFrame.Size = UDim2.fromOffset(168, 74)
	radarFrame.Position = UDim2.fromOffset(10, -84)
	radarFrame.AnchorPoint = Vector2.new(0, 1)
	radarFrame.BackgroundColor3 = C.BG_DARK
	radarFrame.BackgroundTransparency = 0.35
	radarFrame.ZIndex = 12
	radarFrame.Parent = viewport
	UiTheme.addCorner(radarFrame, 8)
	UiTheme.addStroke(radarFrame, C.CYAN, 1.5)

	local radarFills: { Frame } = {}
	for ri, label in GarageLayout.RADAR_LABELS do
		local rowY = 6 + (ri - 1) * 17
		local rLbl = Instance.new("TextLabel")
		rLbl.Name = "RadarLabel_" .. label
		rLbl.Size = UDim2.fromOffset(72, 12)
		rLbl.Position = UDim2.fromOffset(6, rowY)
		rLbl.BackgroundTransparency = 1
		rLbl.Font = UiTheme.FONT_BOLD
		rLbl.Text = label
		rLbl.TextColor3 = C.TEXT_MUTED
		rLbl.TextSize = 8
		rLbl.TextXAlignment = Enum.TextXAlignment.Left
		rLbl.ZIndex = 13
		rLbl.Parent = radarFrame
		local rBg = Instance.new("Frame")
		rBg.Name = "RadarBarBg_" .. label
		rBg.Size = UDim2.fromOffset(82, 8)
		rBg.Position = UDim2.fromOffset(80, rowY + 2)
		rBg.BackgroundColor3 = C.PANEL_NAVY
		rBg.BorderSizePixel = 0
		rBg.ZIndex = 13
		rBg.Parent = radarFrame
		UiTheme.addCorner(rBg, 4)
		local rFill = Instance.new("Frame")
		rFill.Name = "RadarBarFill_" .. label
		rFill.Size = UDim2.fromScale(0, 1)
		rFill.BackgroundColor3 = C.CYAN
		rFill.BorderSizePixel = 0
		rFill.ZIndex = 14
		rFill.Parent = rBg
		UiTheme.addCorner(rFill, 4)
		table.insert(radarFills, rFill)
	end

	local function triggerBoltOnFlash()
		boltFlash.BackgroundTransparency = 0.45
		TweenService:Create(
			boltFlash,
			TweenInfo.new(
				GarageLayout.BOLT_ON_FLASH_SECONDS,
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.Out
			),
			{ BackgroundTransparency = 1 }
		):Play()
		boltLabel.TextTransparency = 0
		boltScale.Scale = 0.6
		TweenService:Create(
			boltScale,
			TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.15 }
		):Play()
		TweenService:Create(
			boltLabel,
			TweenInfo.new(
				GarageLayout.BOLT_ON_BURST_SECONDS,
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.Out
			),
			{ TextTransparency = 1 }
		):Play()
	end

	-- Row 165: six core stat pills in a compact 2×3 grid.
	local statsGridFrame = Instance.new("Frame")
	statsGridFrame.Name = "StatPills"
	statsGridFrame.Size = UDim2.new(1, -24, 0, 85)
	statsGridFrame.Position = UDim2.new(0, 12, 1, -337)
	statsGridFrame.BackgroundTransparency = 1
	statsGridFrame.ZIndex = 10
	statsGridFrame.Parent = leftCol

	local statsGrid = Instance.new("UIGridLayout")
	statsGrid.CellSize = UDim2.new(0.485, 0, 0, 25)
	statsGrid.CellPadding = UDim2.fromOffset(6, 5)
	statsGrid.Parent = statsGridFrame

	local STAT_ACCENTS: { [string]: Color3 } = {
		fuel = C.ORANGE,
		hull = C.CYAN,
		speed = C.GOLD,
		damage = C.RED_TRACK,
		turn = C.GREEN,
		magnet = C.GREEN,
	}
	local statPillById: { [string]: TextLabel } = {}
	for _, id in GarageLayout.STAT_PILL_IDS do
		local pill = Instance.new("TextLabel")
		pill.Name = "StatPill_" .. id
		pill.BackgroundColor3 = C.CARD_ROW
		pill.Font = UiTheme.FONT_BOLD
		pill.Text = GarageLayout.STAT_PILL_LABELS[id]
		pill.TextColor3 = STAT_ACCENTS[id] or C.TEXT_WHITE
		pill.TextSize = 11
		pill.TextTruncate = Enum.TextTruncate.AtEnd
		pill.ZIndex = 11
		pill.Parent = statsGridFrame
		UiTheme.addCorner(pill, 6)
		UiTheme.addStroke(pill, STAT_ACCENTS[id] or C.BORDER_SUBTLE, 1)
		statPillById[id] = pill
	end

	local function resetStatPills()
		if previewStats == nil then
			return
		end
		for _, id in GarageLayout.STAT_PILL_IDS do
			local pill = statPillById[id]
			pill.Text = GarageLayout.formatStatPill(id, previewStats)
			pill.TextColor3 = STAT_ACCENTS[id] or C.TEXT_WHITE
		end
	end

	-- Row 180: COSMETICS / EQUIP quick-toggle row (cycles owned items).
	local cosmeticsRow = Instance.new("Frame")
	cosmeticsRow.Name = "CosmeticsRow"
	cosmeticsRow.Size = UDim2.new(1, -24, 0, 32)
	cosmeticsRow.Position = UDim2.new(0, 12, 1, -246)
	cosmeticsRow.BackgroundTransparency = 1
	cosmeticsRow.ZIndex = 10
	cosmeticsRow.Parent = leftCol
	local cosGrid = Instance.new("UIGridLayout")
	cosGrid.CellSize = UDim2.new(0.235, 0, 0, 32)
	cosGrid.CellPadding = UDim2.fromOffset(6, 0)
	cosGrid.Parent = cosmeticsRow

	local cosButtons: { [string]: TextButton? } = {}
	for _, def in COSMETIC_SLOTS do
		local btn = Instance.new("TextButton")
		btn.Name = "CosmeticToggle_" .. def.slot
		btn.Font = UiTheme.FONT_BOLD
		btn.Text = def.label
		btn.TextColor3 = C.TEXT_WHITE
		btn.TextSize = 10
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.ZIndex = 11
		btn.Parent = cosmeticsRow
		UiTheme.styleButton(btn, C.CARD_ROW, C.CYAN, 6)
		btn.Activated:Connect(function()
			if callbacks.onEquipCosmetic == nil or lastState == nil then
				return
			end
			local profile = lastState.profile
			if type(profile) ~= "table" then
				return
			end
			local owned = profile[def.ownedKey]
			local current = profile[def.equipKey]
			local nextId = GarageLayout.nextCosmeticInCycle(
				owned,
				if type(current) == "string" then current else ""
			)
			callbacks.onEquipCosmetic(def.slot, nextId)
		end)
		cosButtons[def.slot] = btn
	end

	-- Row 174: SPECIALIZATION CORE selector slot (1 active per loadout).
	local specRow = Instance.new("Frame")
	specRow.Name = "SpecializationRow"
	specRow.Size = UDim2.new(1, -24, 0, 34)
	specRow.Position = UDim2.new(0, 12, 1, -208)
	specRow.BackgroundTransparency = 1
	specRow.ZIndex = 10
	specRow.Parent = leftCol
	local specGrid = Instance.new("UIGridLayout")
	specGrid.CellSize = UDim2.new(0.235, 0, 0, 34)
	specGrid.CellPadding = UDim2.fromOffset(6, 0)
	specGrid.Parent = specRow

	local specButtons: { [string]: TextButton } = {}
	for _, def in balance.SPECIALIZATIONS do
		local btn = Instance.new("TextButton")
		btn.Name = "SpecCore_" .. def.id
		btn.Font = UiTheme.FONT_BOLD
		btn.Text = string.upper(def.build)
		btn.TextColor3 = C.TEXT_WHITE
		btn.TextSize = 10
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.ZIndex = 11
		btn.Parent = specRow
		UiTheme.styleButton(btn, C.CARD_ROW, C.BORDER_SUBTLE, 6)
		btn.Activated:Connect(function()
			if callbacks.onSelectSpecialization == nil then
				return
			end
			local isActive = lastState ~= nil
				and type(lastState.profile) == "table"
				and lastState.profile.ActiveSpecialization == def.id
			callbacks.onSelectSpecialization(if isActive then "" else def.id)
			local tipLine = if def.tip ~= nil then "\nBUILD TIP: " .. (def.tip :: string) else ""
			callbacks.onNotice(
				string.format("%s CORE: %s%s", string.upper(def.name), def.description, tipLine)
			)
		end)
		specButtons[def.id] = btn
	end

	-- Row 181/187: SAVE BUILD / RENAME / ICON / RESPEC utility row.
	local utilityRow = Instance.new("Frame")
	utilityRow.Name = "LoadoutUtilityRow"
	utilityRow.Size = UDim2.new(1, -24, 0, 30)
	utilityRow.Position = UDim2.new(0, 12, 1, -168)
	utilityRow.BackgroundTransparency = 1
	utilityRow.ZIndex = 10
	utilityRow.Parent = leftCol
	local utilGrid = Instance.new("UIGridLayout")
	utilGrid.CellSize = UDim2.new(0.235, 0, 0, 30)
	utilGrid.CellPadding = UDim2.fromOffset(6, 0)
	utilGrid.Parent = utilityRow

	local function activeLoadoutSlotAndRecord(): (number, { [string]: any }?)
		if lastState == nil or type(lastState.profile) ~= "table" then
			return 1, nil
		end
		local profile = lastState.profile
		local slot = math.floor((profile.ActiveLoadoutIndex :: number?) or 1)
		if slot < 1 then
			slot = 1
		end
		local record: { [string]: any }? = nil
		if type(profile.BuildLoadouts) == "table" then
			local lo = profile.BuildLoadouts[slot]
			if type(lo) == "table" then
				record = lo
			end
		end
		return slot, record
	end

	local saveBtn = Instance.new("TextButton")
	saveBtn.Name = "SaveBuildButton"
	saveBtn.Font = UiTheme.FONT_BOLD
	saveBtn.Text = "SAVE BUILD"
	saveBtn.TextColor3 = C.TEXT_WHITE
	saveBtn.TextSize = 10
	saveBtn.TextTruncate = Enum.TextTruncate.AtEnd
	saveBtn.ZIndex = 11
	saveBtn.Parent = utilityRow
	UiTheme.styleButton(saveBtn, C.CARD_ROW, C.BLUE, 6)
	saveBtn.Activated:Connect(function()
		if callbacks.onSaveLoadout ~= nil then
			local slot = activeLoadoutSlotAndRecord()
			callbacks.onSaveLoadout(slot)
		end
	end)

	local renameBtn = Instance.new("TextButton")
	renameBtn.Name = "RenameLoadoutButton"
	renameBtn.Font = UiTheme.FONT_BOLD
	renameBtn.Text = "RENAME"
	renameBtn.TextColor3 = C.TEXT_WHITE
	renameBtn.TextSize = 10
	renameBtn.TextTruncate = Enum.TextTruncate.AtEnd
	renameBtn.ZIndex = 11
	renameBtn.Parent = utilityRow
	UiTheme.styleButton(renameBtn, C.CARD_ROW, C.BLUE, 6)
	renameBtn.Activated:Connect(function()
		if callbacks.onRenameLoadout == nil then
			return
		end
		local slot, record = activeLoadoutSlotAndRecord()
		local currentName = if record ~= nil and type(record.name) == "string"
			then record.name
			else ""
		local nextName = GarageLayout.nextLoadoutNamePreset(currentName)
		callbacks.onRenameLoadout(slot, nextName, nil)
		callbacks.onNotice("Loadout renamed: " .. nextName)
	end)

	local iconBtn = Instance.new("TextButton")
	iconBtn.Name = "LoadoutIconButton"
	iconBtn.Font = UiTheme.FONT_BOLD
	iconBtn.Text = "ICON"
	iconBtn.TextColor3 = C.TEXT_WHITE
	iconBtn.TextSize = 10
	iconBtn.ZIndex = 11
	iconBtn.Parent = utilityRow
	UiTheme.styleButton(iconBtn, C.CARD_ROW, C.BLUE, 6)
	iconBtn.Activated:Connect(function()
		if callbacks.onRenameLoadout == nil then
			return
		end
		local slot, record = activeLoadoutSlotAndRecord()
		local currentIcon = if record ~= nil and type(record.icon) == "string"
			then record.icon
			else ""
		local nextIcon = GarageLayout.nextLoadoutIcon(currentIcon)
		callbacks.onRenameLoadout(slot, nil, nextIcon)
		callbacks.onNotice("Loadout icon: " .. nextIcon)
	end)

	local respecBtn = Instance.new("TextButton")
	respecBtn.Name = "RespecButton"
	respecBtn.Font = UiTheme.FONT_BOLD
	respecBtn.Text = "RESPEC"
	respecBtn.TextColor3 = C.TEXT_WHITE
	respecBtn.TextSize = 10
	respecBtn.TextTruncate = Enum.TextTruncate.AtEnd
	respecBtn.ZIndex = 11
	respecBtn.Parent = utilityRow
	UiTheme.styleButton(respecBtn, C.CARD_ROW, C.RED_TRACK, 6)
	respecBtn.Activated:Connect(function()
		if callbacks.onRespecTracks == nil then
			return
		end
		if not respecArmed then
			respecArmed = true
			respecBtn.Text = "TAP AGAIN?"
			task.delay(4, function()
				if respecArmed then
					respecArmed = false
					respecBtn.Text = "RESPEC"
				end
			end)
			callbacks.onNotice(
				"RESPEC refunds your Rubble minus a small fee. Tap RESPEC again to confirm!"
			)
			return
		end
		respecArmed = false
		respecBtn.Text = "RESPEC"
		callbacks.onRespecTracks()
	end)

	-- Build Loadouts Bar (row 186: 16px clear gap above LAUNCH FROM GARAGE).
	local loadoutsBar = Instance.new("Frame")
	loadoutsBar.Name = "LoadoutsBar"
	loadoutsBar.Size = UDim2.new(1, -24, 0, 58)
	loadoutsBar.Position = UDim2.new(0, 12, 1, -(58 + GarageLayout.LAUNCH_LOADOUT_GAP_PX + 58))
	loadoutsBar.BackgroundTransparency = 1
	loadoutsBar.ZIndex = 10
	loadoutsBar.Parent = leftCol

	local loadoutsGrid = Instance.new("UIGridLayout")
	loadoutsGrid.CellSize = UDim2.new(0.315, 0, 0, 28)
	loadoutsGrid.CellPadding = UDim2.fromOffset(6, 5)
	loadoutsGrid.SortOrder = Enum.SortOrder.LayoutOrder
	loadoutsGrid.Parent = loadoutsBar

	-- FP5 item 111: 1-tap TEST FLIGHT of the current Garage Loadout
	-- (run-end offers a straight trip back to this Garage).
	local testFlightBtn = Instance.new("TextButton")
	testFlightBtn.Name = "TestFlightButton"
	testFlightBtn.Size = UDim2.new(0.36, -14, 0, 48)
	testFlightBtn.Position = UDim2.new(0, 12, 1, -58)
	testFlightBtn.Font = UiTheme.FONT_ARCADE
	testFlightBtn.Text = "TEST FLIGHT"
	testFlightBtn.TextColor3 = C.TEXT_WHITE
	testFlightBtn.TextSize = 15
	testFlightBtn.ZIndex = 11
	testFlightBtn.Parent = leftCol
	UiTheme.styleButton(testFlightBtn, C.BLUE, Color3.fromRGB(150, 206, 255), 12)
	UiTheme.addTextStroke(testFlightBtn, 2)
	testFlightBtn.Activated:Connect(function()
		root.Visible = false
		if callbacks.onTestFlight ~= nil then
			callbacks.onTestFlight()
		elseif callbacks.onLaunchFromGarage ~= nil then
			callbacks.onLaunchFromGarage()
		else
			callbacks.onClose()
		end
	end)

	-- Direct LAUNCH FROM GARAGE button.
	local launchGarageBtn = Instance.new("TextButton")
	launchGarageBtn.Name = "LaunchFromGarageButton"
	launchGarageBtn.Size = UDim2.new(0.62, -14, 0, 48)
	launchGarageBtn.Position = UDim2.new(0.36, 10, 1, -58)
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

	-- Row 189: BACK TO HUB — show the hub + ease the blur first, then hide
	-- the Garage after the fade window so no black frame ever flashes.
	closeBtn.Activated:Connect(function()
		closeToken += 1
		local myToken = closeToken
		callbacks.onClose()
		task.delay(GarageLayout.BACK_TO_HUB_FADE_SECONDS, function()
			if closeToken == myToken then
				root.Visible = false
			end
		end)
	end)

	-- Right Column: Tabs + Tier Behavior Milestone Bar + Upgrade Lines.
	-- Row 183: the panel background tints to the active track color.
	local rightCol = Instance.new("Frame")
	rightCol.Name = "TracksPanel"
	rightCol.Size = UDim2.new(0.65, -48, 1, -(bodyTop + 12))
	rightCol.Position = UDim2.new(0.35, 30, 0, bodyTop)
	rightCol.BackgroundColor3 = C.CARD_DARK
	rightCol.BackgroundTransparency = 0.05
	rightCol.ClipsDescendants = true
	rightCol.ZIndex = 9
	rightCol.Parent = root
	UiTheme.styleCard(rightCol, C.BORDER_SUBTLE, 14, 1.5)

	local tabsBar = Instance.new("Frame")
	tabsBar.Name = "TrackTabs"
	tabsBar.Size = UDim2.new(1, -16, 0, 46)
	tabsBar.Position = UDim2.fromOffset(8, 8)
	tabsBar.BackgroundTransparency = 1
	tabsBar.ZIndex = 10
	tabsBar.Parent = rightCol

	local tabButtons: { [string]: TextButton } = {}
	-- FP5 item 287: per-track sums at last refresh (tier-crossing detector).
	local prevTierSums: { [string]: number } = {}
	local refreshUI: () -> () = function() end

	buyModeBtn.Activated:Connect(function()
		buyMode = GarageLayout.nextBuyMode(buyMode)
		buyModeBtn.Text = GarageLayout.buyModeButtonText(buyMode)
		buyModeBtn.BackgroundColor3 = if buyMode == "max"
			then C.CYAN_DARK
			elseif buyMode == "five" then C.BLUE
			else C.ORANGE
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
			selectedLineId = nil
			if callbacks.onTabSwitch ~= nil then
				callbacks.onTabSwitch()
			end
			refreshUI()
		end)
		tabButtons[trackId] = btn
	end

	-- Visual Tier Behavior Milestone Bar with nodes at 10/20/30/40 (row 171).
	local tierBanner = Instance.new("Frame")
	tierBanner.Name = "TierBehaviorBanner"
	tierBanner.Size = UDim2.new(1, -16, 0, 68)
	tierBanner.Position = UDim2.fromOffset(8, 62)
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

	-- Row 172: "?" opens the per-track qualitative-behaviors modal.
	local tierInfoModal = Instance.new("Frame")
	tierInfoModal.Name = "TierInfoModal"
	tierInfoModal.AnchorPoint = Vector2.new(0.5, 0.5)
	tierInfoModal.Position = UDim2.fromScale(0.5, 0.46)
	tierInfoModal.Size = UDim2.fromScale(0.72, 0.58)
	tierInfoModal.BackgroundColor3 = C.PANEL_NAVY
	tierInfoModal.Visible = false
	tierInfoModal.ZIndex = 40
	tierInfoModal.Parent = root
	UiTheme.styleCard(tierInfoModal, C.GOLD, 14, 2)

	local tierInfoTitle = Instance.new("TextLabel")
	tierInfoTitle.Name = "Title"
	tierInfoTitle.Size = UDim2.new(1, -24, 0, 26)
	tierInfoTitle.Position = UDim2.fromOffset(12, 10)
	tierInfoTitle.BackgroundTransparency = 1
	tierInfoTitle.Font = UiTheme.FONT_DISPLAY
	tierInfoTitle.Text = "TIER BEHAVIORS"
	tierInfoTitle.TextColor3 = C.GOLD
	tierInfoTitle.TextSize = 18
	tierInfoTitle.TextXAlignment = Enum.TextXAlignment.Left
	tierInfoTitle.ZIndex = 41
	tierInfoTitle.Parent = tierInfoModal
	UiTheme.addTextStroke(tierInfoTitle, 2)

	local tierInfoBody = Instance.new("TextLabel")
	tierInfoBody.Name = "Body"
	tierInfoBody.Size = UDim2.new(1, -24, 1, -92)
	tierInfoBody.Position = UDim2.fromOffset(12, 42)
	tierInfoBody.BackgroundTransparency = 1
	tierInfoBody.Font = UiTheme.FONT_BOLD
	tierInfoBody.Text = ""
	tierInfoBody.TextColor3 = C.TEXT_WHITE
	tierInfoBody.TextSize = 13
	tierInfoBody.TextWrapped = true
	tierInfoBody.TextXAlignment = Enum.TextXAlignment.Left
	tierInfoBody.TextYAlignment = Enum.TextYAlignment.Top
	tierInfoBody.ZIndex = 41
	tierInfoBody.Parent = tierInfoModal

	local tierInfoClose = Instance.new("TextButton")
	tierInfoClose.Name = "Close"
	tierInfoClose.Size = UDim2.fromOffset(130, 36)
	tierInfoClose.AnchorPoint = Vector2.new(1, 1)
	tierInfoClose.Position = UDim2.new(1, -12, 1, -12)
	tierInfoClose.Font = UiTheme.FONT_DISPLAY
	tierInfoClose.Text = "CLOSE ✓"
	tierInfoClose.TextColor3 = C.TEXT_WHITE
	tierInfoClose.TextSize = 14
	tierInfoClose.ZIndex = 42
	tierInfoClose.Parent = tierInfoModal
	UiTheme.styleButton(tierInfoClose, C.BLUE, Color3.fromRGB(150, 206, 255), 10)
	tierInfoClose.Activated:Connect(function()
		tierInfoModal.Visible = false
	end)

	-- FP5 item 116: Compare Loadouts quick-view modal (active vs tapped).
	local compareModal = Instance.new("Frame")
	compareModal.Name = "CompareLoadoutsModal"
	compareModal.AnchorPoint = Vector2.new(0.5, 0.5)
	compareModal.Position = UDim2.fromScale(0.5, 0.46)
	compareModal.Size = UDim2.fromOffset(340, 270)
	compareModal.BackgroundColor3 = C.PANEL_NAVY
	compareModal.Visible = false
	compareModal.ZIndex = 44
	compareModal.Parent = root
	UiTheme.styleCard(compareModal, C.CYAN, 14, 2)

	local compareTitle = Instance.new("TextLabel")
	compareTitle.Name = "Title"
	compareTitle.Size = UDim2.new(1, -24, 0, 28)
	compareTitle.Position = UDim2.fromOffset(12, 10)
	compareTitle.BackgroundTransparency = 1
	compareTitle.Font = UiTheme.FONT_DISPLAY
	compareTitle.Text = "COMPARE LOADOUTS"
	compareTitle.TextColor3 = C.CYAN
	compareTitle.TextSize = 19
	compareTitle.TextXAlignment = Enum.TextXAlignment.Left
	compareTitle.ZIndex = 45
	compareTitle.Parent = compareModal
	UiTheme.addTextStroke(compareTitle, 2)

	local compareBody = Instance.new("TextLabel")
	compareBody.Name = "Body"
	compareBody.Size = UDim2.new(1, -24, 1, -96)
	compareBody.Position = UDim2.fromOffset(12, 44)
	compareBody.BackgroundTransparency = 1
	compareBody.Font = UiTheme.FONT_BOLD
	compareBody.Text = ""
	compareBody.TextColor3 = C.TEXT_WHITE
	compareBody.TextSize = 14
	compareBody.TextWrapped = true
	compareBody.TextXAlignment = Enum.TextXAlignment.Left
	compareBody.TextYAlignment = Enum.TextYAlignment.Top
	compareBody.ZIndex = 45
	compareBody.Parent = compareModal

	local compareApplyBtn = Instance.new("TextButton")
	compareApplyBtn.Name = "ApplyCompareButton"
	compareApplyBtn.Size = UDim2.fromOffset(150, 38)
	compareApplyBtn.Position = UDim2.fromOffset(12, -50)
	compareApplyBtn.AnchorPoint = Vector2.new(0, 1)
	compareApplyBtn.Font = UiTheme.FONT_DISPLAY
	compareApplyBtn.Text = "APPLY BUILD"
	compareApplyBtn.TextColor3 = C.TEXT_WHITE
	compareApplyBtn.TextSize = 14
	compareApplyBtn.ZIndex = 46
	compareApplyBtn.Parent = compareModal
	UiTheme.styleButton(compareApplyBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
	compareApplyBtn.Activated:Connect(function()
		compareModal.Visible = false
		if pendingCompareSlot >= 1 then
			callbacks.onSelectLoadout(pendingCompareSlot)
		end
	end)

	local compareCloseBtn = Instance.new("TextButton")
	compareCloseBtn.Name = "CloseCompareButton"
	compareCloseBtn.Size = UDim2.fromOffset(120, 38)
	compareCloseBtn.Position = UDim2.fromOffset(-12, -50)
	compareCloseBtn.AnchorPoint = Vector2.new(1, 1)
	compareCloseBtn.Font = UiTheme.FONT_DISPLAY
	compareCloseBtn.Text = "CLOSE"
	compareCloseBtn.TextColor3 = C.TEXT_WHITE
	compareCloseBtn.TextSize = 14
	compareCloseBtn.ZIndex = 46
	compareCloseBtn.Parent = compareModal
	UiTheme.styleButton(compareCloseBtn, C.BLUE, Color3.fromRGB(150, 206, 255), 10)
	compareCloseBtn.Activated:Connect(function()
		compareModal.Visible = false
	end)

	local function openTierInfoModal()
		if lastState == nil or type(lastState.profile) ~= "table" then
			return
		end
		local profile = lastState.profile
		local levels = if type(profile.TrackLevels) == "table"
			then profile.TrackLevels
			else TrackSystem.defaultLevels()
		local sums = TrackSystem.getTrackSums(levels)
		local trackSum = if selectedTrack == "engine"
			then sums.engine
			elseif selectedTrack == "hull" then sums.hull
			elseif selectedTrack == "warhead" then sums.warhead
			else sums.guidance
		local meta = TRACK_META[selectedTrack]
		tierInfoTitle.Text = string.format("%s TIER BEHAVIORS", meta.label)
		local lines: { string } = {}
		for _, entry in GarageLayout.tierBehaviorLines(selectedTrack, trackSum) do
			table.insert(lines, entry.line)
		end
		tierInfoBody.Text = table.concat(lines, "\n\n")
		tierInfoModal.Visible = true
	end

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
	infoBtn.Activated:Connect(openTierInfoModal)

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

	-- Row 171: clickable milestone nodes over the progress track.
	local milestoneNodes: { TextButton } = {}
	for _, nodeLevel in GarageLayout.MILESTONE_NODE_LEVELS do
		local node = Instance.new("TextButton")
		node.Name = "MilestoneNode" .. tostring(nodeLevel)
		node.AnchorPoint = Vector2.new(0.5, 0.5)
		node.Position = UDim2.fromScale(0, 0.5)
		node.Size = UDim2.fromOffset(18, 18)
		node.Font = UiTheme.FONT_BOLD
		node.Text = tostring(nodeLevel)
		node.TextColor3 = C.GOLD
		node.TextSize = 8
		node.ZIndex = 13
		node.Parent = milestoneTrack
		node.BackgroundTransparency = 1
		local nodeDot = Instance.new("Frame")
		nodeDot.Name = "Dot"
		nodeDot.Size = UDim2.fromScale(0.55, 0.35)
		nodeDot.AnchorPoint = Vector2.new(0.5, 0.5)
		nodeDot.Position = UDim2.fromScale(0.5, 0.82)
		nodeDot.BackgroundColor3 = C.GOLD
		nodeDot.BorderSizePixel = 0
		nodeDot.ZIndex = 13
		nodeDot.Parent = node
		UiTheme.addCorner(nodeDot, 3)
		node.Activated:Connect(openTierInfoModal)
		table.insert(milestoneNodes, node)
	end

	-- Scrollable Upgrade Line List (row 168: visible scrollbar + fade).
	local linesScroll = Instance.new("ScrollingFrame")
	linesScroll.Name = "LinesList"
	linesScroll.Size = UDim2.new(1, -16, 1, -146)
	linesScroll.Position = UDim2.fromOffset(8, 138)
	linesScroll.BackgroundTransparency = 1
	linesScroll.BorderSizePixel = 0
	linesScroll.ScrollBarThickness = 7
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

	-- Row 168: subtle bottom fade gradient so the list reads as scrollable.
	local scrollFade = Instance.new("Frame")
	scrollFade.Name = "ScrollFadeBottom"
	scrollFade.Size = UDim2.new(1, -16, 0, 26)
	scrollFade.Position = UDim2.new(0, 8, 1, -26)
	scrollFade.BackgroundColor3 = C.CARD_DARK
	scrollFade.BorderSizePixel = 0
	scrollFade.Active = false
	scrollFade.ZIndex = 15
	scrollFade.Parent = rightCol
	local fadeGrad = Instance.new("UIGradient")
	fadeGrad.Rotation = 90
	fadeGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	fadeGrad.Parent = scrollFade

	local rowStrokeByLine: { [string]: UIStroke? } = {}
	local rowMaxedByLine: { [string]: boolean } = {}

	-- Row 166: selecting a card (tap on mobile, hover on desktop) fills the
	-- six pills with live green +delta previews for the next level.
	local function selectLine(lineId: string)
		selectedLineId = lineId
		local line = balance.UPGRADE_LINES_BY_ID[lineId]
		local meta = TRACK_META[selectedTrack]
		for id, stroke in rowStrokeByLine do
			if stroke == nil then
				continue
			end
			if id == lineId then
				stroke.Color = meta.color
				stroke.Thickness = 3
			else
				stroke.Color = if rowMaxedByLine[id] then C.GOLD else C.BORDER_SUBTLE
				stroke.Thickness = if rowMaxedByLine[id] then 2 else 1.5
			end
		end
		if line == nil or previewStats == nil or previewLevels == nil then
			resetStatPills()
			return
		end
		local curLvl = previewLevels[line.id] or 0
		if curLvl >= line.maxLevel then
			resetStatPills()
			return
		end
		local nextLevels = TrackSystem.cloneLevels(previewLevels, previewCondemn)
		nextLevels[line.id] = curLvl + 1
		local nextStats = TrackSystem.computeStats(nextLevels, previewSpec, previewCondemn)
		for _, pillId in GarageLayout.STAT_PILL_IDS do
			local pill = statPillById[pillId]
			local deltaText = GarageLayout.formatStatDelta(pillId, previewStats, nextStats)
			pill.Text = deltaText
			-- Row 166: a pill carrying a "+delta" preview turns green.
			pill.TextColor3 = if deltaText ~= GarageLayout.formatStatPill(pillId, previewStats)
				then C.GREEN
				else STAT_ACCENTS[pillId] or C.TEXT_WHITE
		end
	end

	-- Turntable spin + drag + animated Rubble counter (rows 162/188).
	RunService.RenderStepped:Connect(function(dt: number)
		-- FP5 item 272: the Garage turntable only spins while visible.
		if not MobilePerf.viewportSpinActive(root.Visible) then
			return
		end
		if previewModel ~= nil and previewRoot ~= nil then
			if not draggingSpin then
				spinAngle += dt * GarageLayout.TURNTABLE_SPIN_RADIANS_PER_SEC
			end
			RocketVisuals.pivotModularChassis(
				previewModel,
				previewRoot,
				CFrame.new(0, GarageLayout.ROCKET_CENTER_Y, 0)
					* CFrame.Angles(0, spinAngle, 0)
					* CFrame.Angles(math.rad(90), 0, 0)
			)
		end
		-- FP5 item 125: blueprint grid breathes subtly behind the rocket.
		for gi, gp in blueprintParts do
			gp.Transparency = 0.78 + 0.10 * math.sin(os.clock() * 2 + gi * 0.35)
		end
		if rubbleAnimActive then
			rubbleAnimElapsed += dt
			local val =
				GarageLayout.animatedRubbleValue(rubbleAnimFrom, rubbleAnimTo, rubbleAnimElapsed)
			rubblePill.Text = UiTheme.formatRubble(val)
			if rubbleAnimElapsed >= GarageLayout.RUBBLE_ANIM_SECONDS then
				rubbleAnimActive = false
				displayedRubble = rubbleAnimTo
				rubblePill.Text = UiTheme.formatRubble(rubbleAnimTo)
			end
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
		local condemnLevel = math.floor((profile.CondemnLevel :: number?) or 0)
		local specId =
			TrackSystem.normalizeSpecializationId(profile.ActiveSpecialization :: string?)
		previewSpec = specId
		previewCondemn = condemnLevel
		previewLevels = levels
		local stats = if type(lastState.stats) == "table"
			then lastState.stats
			else TrackSystem.computeStats(levels, specId, condemnLevel)
		previewStats = stats
		local morph = TrackSystem.computeMorph(levels)
		local sums = stats.trackSums or TrackSystem.getTrackSums(levels)
		local totalLvl = (sums.engine or 0)
			+ (sums.hull or 0)
			+ (sums.warhead or 0)
			+ (sums.guidance or 0)

		-- Row 190: re-apply the GuiService safe inset every refresh so the
		-- Garage header never slides under the Roblox topbar when the
		-- window/inset changes (rotation, shorter screens).
		local insetNow = UiTheme.getSafeTopInset()
		local headerTopNow = insetNow + 6
		local bodyTopNow = headerTopNow + 62
		header.Position = UDim2.fromOffset(18, headerTopNow)
		leftCol.Position = UDim2.fromOffset(18, bodyTopNow)
		leftCol.Size = UDim2.new(0.35, 0, 1, -(bodyTopNow + 12))
		rightCol.Position = UDim2.new(0.35, 30, 0, bodyTopNow)
		rightCol.Size = UDim2.new(0.65, -48, 1, -(bodyTopNow + 12))

		-- Row 173: celebratory NEW ABILITY banner on a tier-threshold cross.
		local curBehaviors = TrackSystem.getUnlockedBehaviors(levels)
		if knownBehaviorInit then
			for _, def in balance.TIER_BEHAVIORS do
				if curBehaviors[def.id] and not prevUnlockedBehaviors[def.id] then
					callbacks.onNotice(
						string.format(
							"%s %s",
							GarageLayout.newAbilityText(def.name),
							def.description
						)
					)
				end
			end
		end
		prevUnlockedBehaviors = curBehaviors
		knownBehaviorInit = true

		-- Row 188: Rubble counter rolls toward the new balance.
		if displayedRubble == nil then
			displayedRubble = rubble
			rubblePill.Text = UiTheme.formatRubble(rubble)
		elseif displayedRubble ~= rubble then
			rubbleAnimFrom = displayedRubble
			rubbleAnimTo = rubble
			rubbleAnimElapsed = 0
			rubbleAnimActive = true
		end
		morphSub.Text = string.format(
			"%s (Tier %d) - %s",
			morph.chassisName,
			morph.chassisTier,
			TrackSystem.powerBadgeText(levels, specId, condemnLevel)
		)

		local trackMaxTotals = TrackSystem.getTrackMaxSums(condemnLevel)
		local totalMaxLvl = trackMaxTotals.engine
			+ trackMaxTotals.hull
			+ trackMaxTotals.warhead
			+ trackMaxTotals.guidance
		tierEvoFill.Size = UDim2.fromScale(math.clamp(totalLvl / math.max(1, totalMaxLvl), 0, 1), 1)
		tierEvoLabel.Text = GarageLayout.tierEvolutionText(totalLvl, totalMaxLvl, morph.chassisTier)

		-- FP5 items 109/102: archetype label + unlocked synergy badges.
		local archText = string.upper(TrackSystem.buildArchetypeLabel(levels, specId))
		local synergyDefs = TrackSystem.getUnlockedSynergyDefs(levels)
		if #synergyDefs > 0 then
			local names: { string } = {}
			for _, sdef in synergyDefs do
				table.insert(names, string.upper(sdef.name))
			end
			archText = archText .. " \u{2605} " .. table.concat(names, " + ")
		end
		archetypeLabel.Text = archText

		-- FP5 item 110: radar bars follow the live stats.
		local radar = GarageLayout.radarProfile(stats)
		local radarValues = { radar.endurance, radar.armor, radar.firepower, radar.agility }
		for ri, fill in radarFills do
			fill.Size = UDim2.fromScale(math.clamp(radarValues[ri] or 0, 0, 1), 1)
		end

		-- FP5 item 123: chassis tier climb pops the 1s Evolution modal over
		-- the spinning turntable reveal.
		if knownChassisTier and morph.chassisTier > prevChassisTier then
			evolutionLabel.Text = GarageLayout.evolutionModalText(morph.chassisTier)
			evolutionModal.Visible = true
			triggerBoltOnFlash()
			task.delay(GarageLayout.EVOLUTION_MODAL_SECONDS, function()
				evolutionModal.Visible = false
			end)
		end
		prevChassisTier = morph.chassisTier
		knownChassisTier = true

		-- Rows 164/165/166: reset pills to live values, then re-apply the
		-- selected card's +delta preview when one is selected.
		resetStatPills()
		if selectedLineId ~= nil then
			selectLine(selectedLineId)
		end

		-- Row 180: cosmetics quick-toggle faces show the equipped picks.
		for _, def in COSMETIC_SLOTS do
			local btn = cosButtons[def.slot]
			if btn ~= nil then
				local cur = profile[def.equipKey]
				btn.Text = GarageLayout.cosmeticButtonText(
					def.label,
					if type(cur) == "string" then cur else ""
				)
			end
		end

		-- Row 174: highlight the active Specialization Core.
		for id2, btn in specButtons do
			btn.BackgroundColor3 = if id2 == specId
				then TRACK_META[balance.SPECIALIZATIONS_BY_ID[id2].trackId].color
				else C.CARD_ROW
		end

		-- Row 187: RESPEC button returns to its idle face between arms.
		if not respecArmed then
			respecBtn.Text = "RESPEC"
		end

		previewModel, previewRoot, blueprintParts =
			build3DRocketInWorld(vpWorld, morph, tostring(profile.EquippedSkin or ""), condemnLevel)
		-- Row 161: solve the camera from the actual chassis height.
		local camSpec = GarageLayout.garageCamera(morph.chassisTier)
		vpCam.FieldOfView = camSpec.fov
		vpCam.CFrame = CFrame.lookAt(
			Vector3.new(0, camSpec.camY, camSpec.distance),
			Vector3.new(0, camSpec.lookY, 0)
		)

		-- Rebuild Loadout Buttons (row 105 BUILD labels; row 181 custom
		-- name/icon faces once a preset has been renamed).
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
			local loName = if type(lo) == "table" and type(lo.name) == "string" then lo.name else ""
			local loIcon = if type(lo) == "table" and type(lo.icon) == "string" then lo.icon else ""
			local isAct = slot == activeSlot
			local btn = Instance.new("TextButton")
			btn.Name = "Loadout_" .. tostring(slot)
			btn.LayoutOrder = slot
			btn.Font = UiTheme.FONT_BOLD
			local cleanName = GarageLayout.sanitizeLoadoutName(loName)
			local isDefaultName = cleanName == ""
				or cleanName == ("LOADOUT " .. tostring(slot))
				or cleanName == ("BUILD " .. tostring(slot))
			btn.Text = if isDefaultName
				then UiLayout.loadoutButtonLabel(slot, isAct)
				else GarageLayout.loadoutButtonText(slot, isAct, loName, loIcon)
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
				-- FP5 item 116: tapping another BUILD opens the Compare
				-- quick-view first; APPLY BUILD inside switches.
				if slot == activeSlot then
					callbacks.onSelectLoadout(slot)
					return
				end
				pendingCompareSlot = slot
				local otherLo = savedLoadouts[slot]
				local otherLevels: { [string]: number } = TrackSystem.defaultLevels()
				local otherSpec = ""
				if type(otherLo) == "table" then
					if type(otherLo.levels) == "table" then
						otherLevels = otherLo.levels
					end
					if type(otherLo.specializationId) == "string" then
						otherSpec = otherLo.specializationId
					end
				end
				local rows = GarageLayout.compareLoadoutRows(levels, specId, otherLevels, otherSpec)
				compareTitle.Text = string.format("BUILD %d vs BUILD %d", activeSlot, slot)
				compareBody.Text = table.concat(rows, "\n")
				compareModal.Visible = true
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

		-- Row 182: track tabs carry exact live completion fractions.
		local trackMaxSums = TrackSystem.getTrackMaxSums(condemnLevel)
		for trackId, btn in tabButtons do
			local meta = TRACK_META[trackId]
			local sVal = if trackId == "engine"
				then sums.engine
				elseif trackId == "hull" then sums.hull
				elseif trackId == "warhead" then sums.warhead
				else sums.guidance
			local maxS = trackMaxSums[trackId] or 40
			btn.Text = GarageLayout.trackTabText(meta.label, sVal, maxS)
			-- FP5 item 118: name the next Tier Behavior on the tab itself
			-- when within 2 levels of unlocking it.
			local teaser = GarageLayout.nextBehaviorTeaser(trackId, sVal)
			if teaser ~= nil then
				btn.Text = btn.Text .. "\n\u{26A1} " .. string.upper(teaser.name)
				btn.TextSize = 11
			else
				btn.TextSize = 15
			end
			btn.TextColor3 = if sVal >= maxS then C.GOLD else C.TEXT_WHITE
			btn.BackgroundColor3 = if trackId == selectedTrack then meta.color else C.CARD_DARK
		end

		-- Row 183: tint the right panel to the active track (amber/cyan/
		-- crimson/emerald), blended softly into the card base.
		local tint = GarageLayout.trackTint(selectedTrack)
		rightCol.BackgroundColor3 = Color3.fromRGB(
			math.floor(15 + (tint[1] - 15) * 0.30),
			math.floor(24 + (tint[2] - 24) * 0.30),
			math.floor(40 + (tint[3] - 40) * 0.30)
		)

		-- Tier Behavior Milestone Bar (rows 31/171): the fill fraction is
		-- trackSum/trackMax so the clickable 10/20/30/40 nodes sit on the
		-- same scale as the fill — never a fake-full 12/12. The head text
		-- still names the next behavior's threshold in actual levels.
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
		for _, def in balance.TIER_BEHAVIORS do
			if def.trackId == selectedTrack then
				if trackSum >= def.requiredTrackLevelSum then
					unlockedBehavior = def
				elseif nextBehavior == nil then
					nextBehavior = def
				end
			end
		end

		-- FP5 item 287: fire the Tier Unlock chord only when a milestone is
		-- crossed upward since the previous refresh (never on tab switches).
		local prevSum = prevTierSums[selectedTrack]
		if prevSum ~= nil and trackSum > prevSum then
			for _, def in balance.TIER_BEHAVIORS do
				if
					def.trackId == selectedTrack
					and trackSum >= def.requiredTrackLevelSum
					and def.requiredTrackLevelSum > prevSum
				then
					if callbacks.onTierUnlock ~= nil then
						callbacks.onTierUnlock()
					end
					break
				end
			end
		end
		prevTierSums[selectedTrack] = trackSum

		if nextBehavior ~= nil then
			local req = math.max(1, nextBehavior.requiredTrackLevelSum)
			tierHead.Text = string.format(
				"TIER MILESTONE: %s (%d / %d)",
				string.upper(nextBehavior.name),
				math.min(trackSum, req),
				req
			)
			tierDesc.Text = nextBehavior.description
			milestoneFill.Size =
				UDim2.fromScale(GarageLayout.milestoneFraction(trackSum, trackMax), 1)
		elseif unlockedBehavior ~= nil then
			tierHead.Text = string.format(
				"ALL TIERS UNLOCKED: %s (%d / %d ★)",
				string.upper(unlockedBehavior.name),
				trackSum,
				trackMax
			)
			tierDesc.Text = unlockedBehavior.description
			milestoneFill.Size =
				UDim2.fromScale(GarageLayout.milestoneFraction(trackSum, trackMax), 1)
		end

		-- Row 171: position the 10/20/30/40 nodes over the true track max.
		local nodeFractions = GarageLayout.milestoneNodeFractions(trackMax)
		for i, node in milestoneNodes do
			local entry = nodeFractions[i]
			if entry ~= nil then
				node.Visible = true
				node.Position = UDim2.fromScale(entry.fraction, 0.5)
			else
				node.Visible = false
			end
		end

		if tierInfoModal.Visible then
			openTierInfoModal()
		end

		-- Rebuild Upgrade Lines: all lines exposed (row 167), maxed sink to
		-- the bottom (row 178), next-level arrow on every card (row 185),
		-- BUY +1/+5/MAX level-jump labels (rows 175/176).
		for _, child in linesScroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		table.clear(rowStrokeByLine)
		table.clear(rowMaxedByLine)

		local order = 0
		-- FP5 item 112: subtle shimmer on the cheapest high-value upgrade
		-- for brand-new pilots (first 5 runs only, GarageLayout decides).
		local recommendedLineId = GarageLayout.recommendedLineId(
			levels,
			rubble,
			math.floor((profile.LifetimeRuns :: number?) or 0),
			condemnLevel
		)
		-- FP5 item 305: all first-upgrade guidance releases the instant
		-- the pilot owns any upgrade level (Engine Lv1 guidance done).
		local totalLevelsNow = 0
		for _, lvNow in levels do
			totalLevelsNow += math.floor(lvNow)
		end
		if
			Ftue.firstUpgradeGuideStage({
				completedFirstRun = profile.HasCompletedFirstRun == true,
				totalLevels = totalLevelsNow,
			}) == "done"
		then
			recommendedLineId = nil
		end
		for _, line in GarageLayout.sortedDisplayLines(selectedTrack, levels) do
			order += 1
			local curLvl = levels[line.id] or 0
			local cost = TrackSystem.getUpgradeCost(line.id, curLvl, condemnLevel)
			local isMaxed = cost == nil
			rowMaxedByLine[line.id] = isMaxed

			local modePreview = TrackSystem.computeBuyMaxPreview(profile, line.id)
			if buyMode == "five" then
				modePreview =
					TrackSystem.computeBuyCountPreview(profile, line.id, GarageLayout.BUY_STEP)
			end
			local affordLevels = if buyMode == "single"
				then (if cost ~= nil and rubble >= cost then 1 else 0)
				else modePreview.levelsToBuy
			local affordCost = if buyMode == "single" then (cost or 0) else modePreview.totalCost
			local canAfford = affordLevels > 0

			local row = Instance.new("Frame")
			row.Name = "Line_" .. line.id
			row.LayoutOrder = order
			row.Size = UDim2.new(1, -8, 0, 84)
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
			local rowStroke = row:FindFirstChildOfClass("UIStroke")
			if rowStroke ~= nil then
				rowStrokeByLine[line.id] = rowStroke
			end

			if isMaxed then
				local shimmer = Instance.new("Frame")
				shimmer.Name = "MaxedShimmerBar"
				shimmer.Size = UDim2.new(1, 0, 0, 4)
				shimmer.BackgroundColor3 = C.GOLD
				shimmer.BackgroundTransparency = 0.25
				shimmer.BorderSizePixel = 0
				shimmer.ZIndex = 12
				shimmer.Parent = row
			end

			if recommendedLineId == line.id then
				local recShimmer = Instance.new("Frame")
				recShimmer.Name = "RecommendedShimmer"
				recShimmer.Size = UDim2.new(1, 0, 0, 4)
				recShimmer.BackgroundColor3 = C.GREEN
				recShimmer.BackgroundTransparency = 0.3
				recShimmer.BorderSizePixel = 0
				recShimmer.ZIndex = 12
				recShimmer.Parent = row
				local recLbl = Instance.new("TextLabel")
				recLbl.Name = "RecommendedLabel"
				recLbl.Size = UDim2.fromOffset(150, 16)
				recLbl.Position = UDim2.new(1, -158, 0, 6)
				recLbl.BackgroundTransparency = 1
				recLbl.Font = UiTheme.FONT_BOLD
				recLbl.Text = "\u{2605} RECOMMENDED"
				recLbl.TextColor3 = C.GREEN
				recLbl.TextSize = 10
				recLbl.TextXAlignment = Enum.TextXAlignment.Right
				recLbl.ZIndex = 13
				recLbl.Parent = row
			end

			-- Row 166: tap/hover anywhere on the card selects it and fills
			-- the stat pills with the next-level delta preview.
			local rowTap = Instance.new("TextButton")
			rowTap.Name = "SelectCard"
			rowTap.Size = UDim2.fromScale(0.68, 1)
			rowTap.BackgroundTransparency = 1
			rowTap.Text = ""
			rowTap.ZIndex = 13
			rowTap.Parent = row
			rowTap.Activated:Connect(function()
				selectLine(line.id)
			end)
			rowTap.MouseEnter:Connect(function()
				selectLine(line.id)
			end)

			local rowIcon = UiTheme.createIcon(row, line.id, 34)
			rowIcon.Position = UDim2.fromOffset(10, 24)

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(0.60, 0, 0, 24)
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

			-- Row 185: NEXT LEVEL EFFECT arrow, e.g.
			-- "320 Fuel → 342 Fuel (+22)" / "0.0 Stud Splash → 1.4 Stud Splash".
			local statText = describeLineStat(line, curLvl, stats)
			if not isMaxed then
				local nextLevels = TrackSystem.cloneLevels(levels, condemnLevel)
				nextLevels[line.id] = curLvl + 1
				local nextStats = TrackSystem.computeStats(nextLevels, specId, condemnLevel)
				statText = GarageLayout.nextLevelArrowText(
					statText,
					describeLineStat(line, curLvl + 1, nextStats)
				)
			end
			local statLbl = Instance.new("TextLabel")
			statLbl.Size = UDim2.new(0.60, 0, 0, 18)
			statLbl.Position = UDim2.fromOffset(52, 30)
			statLbl.BackgroundTransparency = 1
			statLbl.Font = UiTheme.FONT_BOLD
			statLbl.Text = statText
			statLbl.TextColor3 = C.GREEN
			statLbl.TextSize = 11
			statLbl.TextScaled = true
			statLbl.TextTruncate = Enum.TextTruncate.AtEnd
			statLbl.TextXAlignment = Enum.TextXAlignment.Left
			statLbl.ZIndex = 12
			statLbl.Parent = row
			local statConstraint = Instance.new("UITextSizeConstraint")
			statConstraint.MaxTextSize = 11
			statConstraint.MinTextSize = 7
			statConstraint.Parent = statLbl

			local pipBar = Instance.new("Frame")
			pipBar.Name = "SegmentedPips"
			pipBar.Size = UDim2.new(0.56, 0, 0, 10)
			pipBar.Position = UDim2.fromOffset(52, 58)
			pipBar.BackgroundTransparency = 1
			pipBar.ZIndex = 12
			pipBar.Parent = row

			local pipLayout = Instance.new("UIListLayout")
			pipLayout.FillDirection = Enum.FillDirection.Horizontal
			pipLayout.Padding = UDim.new(0, 3)
			pipLayout.Parent = pipBar

			local totalPips = math.min(10, math.max(1, line.maxLevel))
			local filledPips = math.floor((curLvl / math.max(1, line.maxLevel)) * totalPips + 0.001)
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
			buyBtn.Size = UDim2.new(0.26, 0, 0, 54)
			buyBtn.Position = UDim2.new(0.72, 0, 0.5, -27)
			buyBtn.Font = UiTheme.FONT_DISPLAY
			buyBtn.TextSize = 13
			buyBtn.TextScaled = true
			buyBtn.ZIndex = 14
			buyBtn.Parent = row

			if isMaxed then
				buyBtn.BackgroundColor3 = Color3.fromRGB(72, 54, 14)
				buyBtn.Text = "★ MAXED"
				buyBtn.TextColor3 = C.GOLD
				buyBtn.Active = false
				UiTheme.addCorner(buyBtn, 10)
				UiTheme.addStroke(buyBtn, C.GOLD, 1.5)
				UiTheme.attachPressBounce(buyBtn)
			elseif canAfford then
				buyBtn.Text = GarageLayout.buyButtonText(buyMode, affordLevels, affordCost)
				buyBtn.TextColor3 = C.TEXT_WHITE
				UiTheme.styleButton(buyBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
				UiTheme.addTextStroke(buyBtn, 2)
				buyBtn.Activated:Connect(function()
					selectLine(line.id)
					triggerBoltOnFlash()
					callbacks.onUpgradeLine(
						line.id,
						buyMode == "max",
						if buyMode == "five" then GarageLayout.BUY_STEP else nil
					)
				end)
			else
				-- Row 177: dim unaffordable buys (muted gray-red + red price);
				-- tapping routes to the scaled Rubble Packs tab (row 21).
				buyBtn.BackgroundColor3 = Color3.fromRGB(34, 38, 52)
				buyBtn.Text = string.format("🔒 %s", UiTheme.formatRubble(cost or 0))
				buyBtn.TextColor3 = Color3.fromRGB(255, 118, 128)
				UiTheme.addCorner(buyBtn, 10)
				UiTheme.addStroke(buyBtn, Color3.fromRGB(120, 48, 56), 1.5)
				UiTheme.attachPressBounce(buyBtn)
				buyBtn.Activated:Connect(function()
					if callbacks.onNeedMoreRubble ~= nil then
						callbacks.onNeedMoreRubble()
					else
						callbacks.onNotice("Need more Rubble? Open SHOP → RUBBLE PACKS!")
					end
				end)
			end
		end

		-- Re-apply the selected card highlight after the rebuild.
		if selectedLineId ~= nil then
			local selStroke = rowStrokeByLine[selectedLineId]
			if selStroke ~= nil then
				selStroke.Color = activeMeta.color
				selStroke.Thickness = 3
			end
		end
	end

	return {
		root = root,
		setVisible = function(visible: boolean)
			closeToken += 1
			root.Visible = visible
			if visible then
				-- FP5 item 311: gamepad focus lands on the Engine tab.
				GuiService.SelectedObject = tabButtons["engine"]
				refreshUI()
			else
				tierInfoModal.Visible = false
				compareModal.Visible = false
			end
		end,
		refresh = function(state: { [string]: any })
			lastState = state
			if root.Visible then
				refreshUI()
			end
		end,
		closeFromBack = function()
			if compareModal.Visible then
				compareModal.Visible = false
				return
			end
			if tierInfoModal.Visible then
				tierInfoModal.Visible = false
				return
			end
			if root.Visible then
				root.Visible = false
				callbacks.onClose()
			end
		end,
	}
end

return ShopSurface
