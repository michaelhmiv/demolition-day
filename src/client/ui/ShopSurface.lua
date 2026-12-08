--!strict
--[[
	ShopSurface — Surface 3/4 per approved mockup `renders/mockups/03_four_track_shop.png` (§9D.13).

	Layout:
	- Header bar: ROCKET GARAGE — 4-TRACK UPGRADES, RUBBLE pill, BACK TO HUB button.
	- Left column: Live Rocket Morph Preview (updates nozzles, armor collars, fins,
	  nose scale, and chassis name in real time) + Build Loadouts (2 free + Extra Slots pass).
	- Right column: 4 Track Tabs (ENGINE / HULL / WARHEAD / GUIDANCE), qualitative
	  Tier Behavior banner, and scrollable upgrade line rows wired to UpgradeLine.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))

local UiTheme = require(script.Parent.UiTheme)

local ShopSurface = {}

export type ShopCallbacks = {
	onUpgradeLine: (string) -> (),
	onSelectLoadout: (number) -> (),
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

local function describeLineStat(line: balance.UpgradeLineDef, lvl: number, stats: any): string
	local id = line.id
	if id == "tank_capacity" then
		return string.format(
			"%d Fuel (+%d next)",
			math.floor(stats.fuelCapacity + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "fuel_efficiency" then
		local pct = (1 - stats.fuelBurnMult) * 100
		return string.format("-%.1f%% Burn (Asymptotic)", pct)
	elseif id == "throttle_power" then
		return string.format(
			"%d m/s (+%d m/s next)",
			math.floor(stats.cruiseSpeed + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "cell_potency" then
		return string.format("+%.1f%% Cell Yield", (stats.cellPotencyMult - 1) * 100)
	elseif id == "max_integrity" then
		return string.format(
			"%d Hull (+%d next)",
			math.floor(stats.maxIntegrity + 0.5),
			math.floor(line.perLevelDelta)
		)
	elseif id == "flat_armor" then
		return string.format("-%.1f Flat Impact Cost", stats.flatArmor)
	elseif id == "heavy_plating" then
		return string.format("-%.1f%% Stone/Steel Cost", stats.heavyPlatingReduction * 100)
	elseif id == "shield_potency" then
		return string.format("+%.1f%% Shield Yield", (stats.shieldPotencyMult - 1) * 100)
	elseif id == "hull_regen" then
		return string.format("+%.2f Hull/sec Regen", stats.hullRegenPerSec)
	elseif id == "mass_class" then
		return string.format("Mass Class %.2f", stats.massClass)
	elseif id == "splash_radius" then
		return string.format("%.1f Stud Splash AoE", stats.splashRadius)
	elseif id == "weak_point_mult" then
		return string.format("+%d%% Core/Weak Focus", math.floor(stats.weakPointBonus * 100 + 0.5))
	elseif id == "ricochet_mastery" then
		return string.format(
			"%d Bounces (%.0f%% Energy)",
			stats.ricochetMaxBounces,
			stats.ricochetEnergyRetention * 100
		)
	elseif id == "penetration" then
		return string.format("-%.1f%% Glass/Wood Drag", stats.penetrationDampBonus * 100)
	elseif id == "turn_rate" then
		return string.format("%.1f Turn Rate", stats.turnRate)
	elseif id == "throttle_response" then
		return string.format("%.2fx Throttle Response", stats.throttleResponse)
	elseif id == "magnet_radius" then
		return string.format("%.1f Stud Magnet", stats.magnetRadius)
	elseif id == "air_brake" then
		return string.format("%.0f%% Brake Efficiency", (1 - stats.airBrakeFuelCostMult) * 100)
	end
	return string.format("Level %d / %d", lvl, line.maxLevel)
end

function ShopSurface.create(parent: Instance, callbacks: ShopCallbacks): ShopHandle
	local C = UiTheme.COLORS
	local selectedTrack = "engine"
	local lastState: { [string]: any }? = nil

	local root = Instance.new("Frame")
	root.Name = "ShopSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = C.BG_DARK
	root.Visible = false
	root.ZIndex = 8
	root.Parent = parent

	-- Header Bar
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -36, 0, 58)
	header.Position = UDim2.fromOffset(18, 14)
	header.BackgroundColor3 = C.PANEL_NAVY
	header.ZIndex = 9
	header.Parent = root
	UiTheme.addCorner(header, 14)
	UiTheme.addStroke(header, C.BORDER_SUBTLE, 2)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Size = UDim2.new(0.55, 0, 1, 0)
	headerTitle.Position = UDim2.fromOffset(18, 0)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = UiTheme.FONT_BOLD
	headerTitle.Text = "ROCKET GARAGE — 4-TRACK UPGRADES"
	headerTitle.TextColor3 = C.TEXT_WHITE
	headerTitle.TextSize = 20
	headerTitle.TextScaled = true
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.ZIndex = 10
	headerTitle.Parent = header

	local rubblePill = Instance.new("TextLabel")
	rubblePill.Name = "RubblePill"
	rubblePill.Size = UDim2.fromOffset(195, 38)
	rubblePill.Position = UDim2.new(1, -345, 0.5, -19)
	rubblePill.BackgroundColor3 = C.BG_DARK
	rubblePill.Font = UiTheme.FONT_BOLD
	rubblePill.Text = "RUBBLE: 0"
	rubblePill.TextColor3 = C.GOLD
	rubblePill.TextSize = 16
	rubblePill.ZIndex = 10
	rubblePill.Parent = header
	UiTheme.addCorner(rubblePill, 10)
	UiTheme.addStroke(rubblePill, C.GOLD, 2)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.fromOffset(130, 40)
	closeBtn.Position = UDim2.new(1, -140, 0.5, -20)
	closeBtn.BackgroundColor3 = C.BLUE
	closeBtn.Font = UiTheme.FONT_BOLD
	closeBtn.Text = "BACK TO HUB"
	closeBtn.TextColor3 = C.TEXT_WHITE
	closeBtn.TextSize = 14
	closeBtn.ZIndex = 10
	closeBtn.Parent = header
	UiTheme.addCorner(closeBtn, 10)
	closeBtn.MouseButton1Click:Connect(function()
		root.Visible = false
		callbacks.onClose()
	end)

	-- Left Column: Live Rocket Morph Preview + Build Loadouts
	local leftCol = Instance.new("Frame")
	leftCol.Name = "MorphPanel"
	leftCol.Size = UDim2.new(0.34, 0, 1, -100)
	leftCol.Position = UDim2.fromOffset(18, 84)
	leftCol.BackgroundColor3 = C.CARD_DARK
	leftCol.ZIndex = 9
	leftCol.Parent = root
	UiTheme.addCorner(leftCol, 14)
	UiTheme.addStroke(leftCol, C.CYAN, 2)

	local morphTitle = Instance.new("TextLabel")
	morphTitle.Size = UDim2.new(1, -24, 0, 22)
	morphTitle.Position = UDim2.fromOffset(14, 12)
	morphTitle.BackgroundTransparency = 1
	morphTitle.Font = UiTheme.FONT_BOLD
	morphTitle.Text = "LIVE ROCKET MORPH PREVIEW"
	morphTitle.TextColor3 = C.CYAN
	morphTitle.TextSize = 15
	morphTitle.TextXAlignment = Enum.TextXAlignment.Left
	morphTitle.ZIndex = 10
	morphTitle.Parent = leftCol

	local morphSub = Instance.new("TextLabel")
	morphSub.Name = "ChassisLabel"
	morphSub.Size = UDim2.new(1, -24, 0, 18)
	morphSub.Position = UDim2.fromOffset(14, 34)
	morphSub.BackgroundTransparency = 1
	morphSub.Font = UiTheme.FONT_MEDIUM
	morphSub.Text = "Chassis: Cardboard Bottle Rocket (Tier 0)"
	morphSub.TextColor3 = C.TEXT_MUTED
	morphSub.TextSize = 12
	morphSub.TextXAlignment = Enum.TextXAlignment.Left
	morphSub.ZIndex = 10
	morphSub.Parent = leftCol

	-- 2D Rocket Morph Canvas
	local morphStage = Instance.new("Frame")
	morphStage.Name = "MorphStage"
	morphStage.Size = UDim2.new(1, -28, 1, -210)
	morphStage.Position = UDim2.fromOffset(14, 62)
	morphStage.BackgroundTransparency = 1
	morphStage.ZIndex = 10
	morphStage.Parent = leftCol

	local morphStats = Instance.new("TextLabel")
	morphStats.Name = "MorphStats"
	morphStats.Size = UDim2.new(1, -24, 0, 20)
	morphStats.Position = UDim2.new(0, 14, 1, -138)
	morphStats.BackgroundTransparency = 1
	morphStats.Font = UiTheme.FONT_MEDIUM
	morphStats.Text = "E:0  H:0  W:0  G:0  |  1 Nozzle, 0 Armor, 0 Fins"
	morphStats.TextColor3 = C.TEXT_MUTED
	morphStats.TextSize = 12
	morphStats.TextXAlignment = Enum.TextXAlignment.Left
	morphStats.ZIndex = 10
	morphStats.Parent = leftCol

	local loadoutsTitle = Instance.new("TextLabel")
	loadoutsTitle.Size = UDim2.new(1, -24, 0, 20)
	loadoutsTitle.Position = UDim2.new(0, 14, 1, -110)
	loadoutsTitle.BackgroundTransparency = 1
	loadoutsTitle.Font = UiTheme.FONT_BOLD
	loadoutsTitle.Text = "BUILD LOADOUTS"
	loadoutsTitle.TextColor3 = C.TEXT_WHITE
	loadoutsTitle.TextSize = 13
	loadoutsTitle.TextXAlignment = Enum.TextXAlignment.Left
	loadoutsTitle.ZIndex = 10
	loadoutsTitle.Parent = leftCol

	local loadoutsBar = Instance.new("Frame")
	loadoutsBar.Name = "LoadoutsBar"
	loadoutsBar.Size = UDim2.new(1, -28, 0, 74)
	loadoutsBar.Position = UDim2.new(0, 14, 1, -86)
	loadoutsBar.BackgroundTransparency = 1
	loadoutsBar.ZIndex = 10
	loadoutsBar.Parent = leftCol

	local loadoutsGrid = Instance.new("UIGridLayout")
	loadoutsGrid.CellSize = UDim2.new(0.315, 0, 0, 48)
	loadoutsGrid.CellPadding = UDim2.fromOffset(8, 6)
	loadoutsGrid.SortOrder = Enum.SortOrder.LayoutOrder
	loadoutsGrid.Parent = loadoutsBar

	-- Right Column: Tabs + Tier Behavior Banner + Upgrade Lines
	local rightCol = Instance.new("Frame")
	rightCol.Name = "TracksPanel"
	rightCol.Size = UDim2.new(0.66, -48, 1, -100)
	rightCol.Position = UDim2.new(0.34, 30, 0, 84)
	rightCol.BackgroundTransparency = 1
	rightCol.ZIndex = 9
	rightCol.Parent = root

	local tabsBar = Instance.new("Frame")
	tabsBar.Name = "TrackTabs"
	tabsBar.Size = UDim2.new(1, 0, 0, 50)
	tabsBar.BackgroundTransparency = 1
	tabsBar.ZIndex = 10
	tabsBar.Parent = rightCol

	local tabButtons: { [string]: TextButton } = {}
	local refreshUI: (() -> ()) = function() end

	for idx, trackId in balance.TRACK_ORDER do
		local meta = TRACK_META[trackId]
		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. trackId
		btn.Size = UDim2.new(0.238, 0, 1, 0)
		btn.Position = UDim2.fromScale((idx - 1) * 0.254, 0)
		btn.BackgroundColor3 = C.CARD_DARK
		btn.Font = UiTheme.FONT_BOLD
		btn.Text = meta.label
		btn.TextColor3 = C.TEXT_WHITE
		btn.TextSize = 15
		btn.ZIndex = 10
		btn.Parent = tabsBar
		UiTheme.addCorner(btn, 10)
		UiTheme.addStroke(btn, meta.color, 2)
		btn.MouseButton1Click:Connect(function()
			selectedTrack = trackId
			refreshUI()
		end)
		tabButtons[trackId] = btn
	end

	-- Tier Behavior Banner
	local tierBanner = Instance.new("Frame")
	tierBanner.Name = "TierBehaviorBanner"
	tierBanner.Size = UDim2.new(1, 0, 0, 62)
	tierBanner.Position = UDim2.fromOffset(0, 62)
	tierBanner.BackgroundColor3 = C.ORANGE_DARK
	tierBanner.ZIndex = 10
	tierBanner.Parent = rightCol
	UiTheme.addCorner(tierBanner, 10)
	local tierStroke = UiTheme.addStroke(tierBanner, C.ORANGE, 2)

	local tierHead = Instance.new("TextLabel")
	tierHead.Size = UDim2.new(1, -24, 0, 22)
	tierHead.Position = UDim2.fromOffset(14, 8)
	tierHead.BackgroundTransparency = 1
	tierHead.Font = UiTheme.FONT_BOLD
	tierHead.Text = "NEXT TIER BEHAVIOR"
	tierHead.TextColor3 = Color3.fromRGB(255, 202, 130)
	tierHead.TextSize = 14
	tierHead.TextXAlignment = Enum.TextXAlignment.Left
	tierHead.ZIndex = 11
	tierHead.Parent = tierBanner

	local tierDesc = Instance.new("TextLabel")
	tierDesc.Size = UDim2.new(1, -24, 0, 22)
	tierDesc.Position = UDim2.fromOffset(14, 32)
	tierDesc.BackgroundTransparency = 1
	tierDesc.Font = UiTheme.FONT_MEDIUM
	tierDesc.Text = ""
	tierDesc.TextColor3 = C.TEXT_WHITE
	tierDesc.TextSize = 13
	tierDesc.TextTruncate = Enum.TextTruncate.AtEnd
	tierDesc.TextXAlignment = Enum.TextXAlignment.Left
	tierDesc.ZIndex = 11
	tierDesc.Parent = tierBanner

	-- Scrollable Upgrade Line List
	local linesScroll = Instance.new("ScrollingFrame")
	linesScroll.Name = "LinesList"
	linesScroll.Size = UDim2.new(1, 0, 1, -138)
	linesScroll.Position = UDim2.fromOffset(0, 136)
	linesScroll.BackgroundTransparency = 1
	linesScroll.BorderSizePixel = 0
	linesScroll.ScrollBarThickness = 6
	linesScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	linesScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	linesScroll.ZIndex = 10
	linesScroll.Parent = rightCol

	local linesLayout = Instance.new("UIListLayout")
	linesLayout.Padding = UDim.new(0, 10)
	linesLayout.SortOrder = Enum.SortOrder.LayoutOrder
	linesLayout.Parent = linesScroll

	local function rebuildMorphPreview(morph: TrackSystem.MorphDescriptor)
		for _, child in morphStage:GetChildren() do
			child:Destroy()
		end
		local bodyWidth = math.floor(48 * morph.engineTankScale)
		local bodyHeight = math.floor(118 + morph.chassisTier * 10)
		local noseWidth = math.floor(bodyWidth * morph.warheadTipScale)
		local noseHeight = math.floor(38 * morph.warheadTipScale)

		-- Chassis color evolves from cardboard -> tin -> alloy -> heavy aero -> apex
		local bodyColor = Color3.fromRGB(186, 152, 108)
		if morph.chassisTier == 1 then
			bodyColor = Color3.fromRGB(168, 176, 188)
		elseif morph.chassisTier == 2 then
			bodyColor = Color3.fromRGB(172, 188, 210)
		elseif morph.chassisTier == 3 then
			bodyColor = Color3.fromRGB(110, 134, 168)
		elseif morph.chassisTier >= 4 then
			bodyColor = Color3.fromRGB(238, 198, 72)
		end

		local body = Instance.new("Frame")
		body.Name = "RocketBody"
		body.Size = UDim2.fromOffset(bodyWidth, bodyHeight)
		body.AnchorPoint = Vector2.new(0.5, 0.5)
		body.Position = UDim2.fromScale(0.5, 0.54)
		body.BackgroundColor3 = bodyColor
		body.ZIndex = 12
		body.Parent = morphStage
		UiTheme.addCorner(body, 6)
		UiTheme.addStroke(body, C.TEXT_WHITE, 1.5)

		-- Nose Cone
		local nose = Instance.new("Frame")
		nose.Name = "NoseCone"
		nose.Size = UDim2.fromOffset(noseWidth, noseHeight)
		nose.AnchorPoint = Vector2.new(0.5, 1)
		nose.Position = UDim2.new(0.5, 0, 0, -2)
		nose.BackgroundColor3 = if morph.warheadGlowIntensity > 0.3
			then C.ORANGE
			else C.RED_TRACK
		nose.ZIndex = 13
		nose.Parent = body
		UiTheme.addCorner(nose, math.floor(noseWidth * 0.45))
		UiTheme.addStroke(nose, C.TEXT_WHITE, 1.5)

		-- Hull Armor Collar Bands
		for i = 1, morph.hullArmorPlates do
			local frac = i / (morph.hullArmorPlates + 1)
			local band = Instance.new("Frame")
			band.Name = "ArmorPlate_" .. tostring(i)
			band.Size = UDim2.new(1, 12, 0, 14)
			band.AnchorPoint = Vector2.new(0.5, 0.5)
			band.Position = UDim2.fromScale(0.5, frac)
			band.BackgroundColor3 = Color3.fromRGB(64, 78, 98)
			band.ZIndex = 14
			band.Parent = body
			UiTheme.addCorner(band, 4)
			UiTheme.addStroke(band, C.TEXT_MUTED, 1)
		end

		-- Guidance Stabilizer Fins
		if morph.guidanceStabilizers > 0 then
			local finW = 24 + morph.guidanceStabilizers * 4
			local finH = 44 + morph.guidanceStabilizers * 4
			for _, side in { -1, 1 } do
				local fin = Instance.new("Frame")
				fin.Name = if side < 0 then "LeftFin" else "RightFin"
				fin.Size = UDim2.fromOffset(finW, finH)
				fin.AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 1)
				fin.Position = UDim2.new(if side < 0 then 0 else 1, 0, 1, -4)
				fin.BackgroundColor3 = C.CYAN
				fin.ZIndex = 11
				fin.Parent = body
				UiTheme.addCorner(fin, 6)
			end
		end

		-- Engine Nozzles
		local count = math.max(1, morph.engineNozzleCount)
		local nozzleW = 14
		local gap = 6
		local totalW = count * nozzleW + (count - 1) * gap
		for i = 1, count do
			local offsetX = -totalW * 0.5 + (i - 1) * (nozzleW + gap) + nozzleW * 0.5
			local nozzle = Instance.new("Frame")
			nozzle.Name = "Nozzle_" .. tostring(i)
			nozzle.Size = UDim2.fromOffset(nozzleW, 20)
			nozzle.AnchorPoint = Vector2.new(0.5, 0)
			nozzle.Position = UDim2.new(0.5, math.floor(offsetX), 1, 3)
			nozzle.BackgroundColor3 = Color3.fromRGB(58, 70, 90)
			nozzle.ZIndex = 11
			nozzle.Parent = body
			UiTheme.addCorner(nozzle, 3)
		end
	end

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
		morphSub.Text = string.format("Chassis: %s (Tier %d)", morph.chassisName, morph.chassisTier)
		morphStats.Text = string.format(
			"E:%d  H:%d  W:%d  G:%d  |  %d Nozzles, %d Armor, %d Fins",
			sums.engine,
			sums.hull,
			sums.warhead,
			sums.guidance,
			morph.engineNozzleCount,
			morph.hullArmorPlates,
			morph.guidanceStabilizers
		)
		rebuildMorphPreview(morph)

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
			btn.BackgroundColor3 = if slot == activeSlot then C.BLUE else C.CARD_ROW
			btn.Font = UiTheme.FONT_BOLD
			btn.Text = string.format("%d: %s", slot, string.upper(loName))
			btn.TextColor3 = C.TEXT_WHITE
			btn.TextSize = 12
			btn.TextTruncate = Enum.TextTruncate.AtEnd
			btn.ZIndex = 11
			btn.Parent = loadoutsBar
			UiTheme.addCorner(btn, 8)
			UiTheme.addStroke(
				btn,
				if slot == activeSlot then C.TEXT_WHITE else C.BORDER_SUBTLE,
				1.5
			)
			btn.MouseButton1Click:Connect(function()
				callbacks.onSelectLoadout(slot)
			end)
		end

		if not ownsExtra then
			local extraBtn = Instance.new("TextButton")
			extraBtn.Name = "ExtraSlotsPass"
			extraBtn.LayoutOrder = 99
			extraBtn.BackgroundColor3 = C.CARD_ROW
			extraBtn.Font = UiTheme.FONT_BOLD
			extraBtn.Text = string.format(
				"+4 SLOTS\n%d R$",
				balance.MONETIZATION.pass_extra_loadouts.priceRobux
			)
			extraBtn.TextColor3 = C.GOLD
			extraBtn.TextSize = 11
			extraBtn.ZIndex = 11
			extraBtn.Parent = loadoutsBar
			UiTheme.addCorner(extraBtn, 8)
			UiTheme.addStroke(extraBtn, C.GOLD, 1.5)
			extraBtn.MouseButton1Click:Connect(function()
				UiTheme.promptMonetizationItem("pass_extra_loadouts", callbacks.onNotice)
			end)
		end

		-- Update Track Tabs
		for trackId, btn in tabButtons do
			local meta = TRACK_META[trackId]
			local isActive = trackId == selectedTrack
			btn.BackgroundColor3 = if isActive then meta.color else C.CARD_DARK
		end

		-- Update Tier Behavior Banner for selectedTrack
		local trackSum = if selectedTrack == "engine"
			then sums.engine
			elseif selectedTrack == "hull" then sums.hull
			elseif selectedTrack == "warhead" then sums.warhead
			else sums.guidance
		local activeMeta = TRACK_META[selectedTrack]
		tierStroke.Color = activeMeta.color

		local unlockedBehavior: balance.TierBehaviorDef? = nil
		local nextBehavior: balance.TierBehaviorDef? = nil
		for _, def in balance.TIER_BEHAVIORS do
			if def.trackId == selectedTrack then
				if trackSum >= def.requiredTrackLevelSum then
					unlockedBehavior = def
				elseif nextBehavior == nil then
					nextBehavior = def
				end
			end
		end

		if unlockedBehavior ~= nil then
			tierHead.Text = string.format(
				"TIER BEHAVIOR UNLOCKED: %s (Track Lvl %d+)",
				string.upper(unlockedBehavior.name),
				unlockedBehavior.requiredTrackLevelSum
			)
			local suffix = if nextBehavior ~= nil
				then string.format(
					"  Next: %s (Lvl %d)",
					nextBehavior.name,
					nextBehavior.requiredTrackLevelSum
				)
				else "  (Max track behavior reached)"
			tierDesc.Text = unlockedBehavior.description .. suffix
		elseif nextBehavior ~= nil then
			tierHead.Text = string.format(
				"NEXT TIER BEHAVIOR: %s (Track Lvl %d / %d)",
				string.upper(nextBehavior.name),
				trackSum,
				nextBehavior.requiredTrackLevelSum
			)
			tierDesc.Text = nextBehavior.description
		end

		-- Rebuild Upgrade Lines for selectedTrack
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
				row.Size = UDim2.new(1, -8, 0, 74)
				row.BackgroundColor3 = C.CARD_ROW
				row.ZIndex = 11
				row.Parent = linesScroll
				UiTheme.addCorner(row, 12)
				UiTheme.addStroke(row, C.BORDER_SUBTLE, 1.5)

				local nameLbl = Instance.new("TextLabel")
				nameLbl.Size = UDim2.new(0.52, 0, 0, 28)
				nameLbl.Position = UDim2.fromOffset(16, 10)
				nameLbl.BackgroundTransparency = 1
				nameLbl.Font = UiTheme.FONT_BOLD
				nameLbl.Text = line.name
				nameLbl.TextColor3 = C.TEXT_WHITE
				nameLbl.TextSize = 18
				nameLbl.TextXAlignment = Enum.TextXAlignment.Left
				nameLbl.ZIndex = 12
				nameLbl.Parent = row

				local statLbl = Instance.new("TextLabel")
				statLbl.Size = UDim2.new(0.52, 0, 0, 20)
				statLbl.Position = UDim2.fromOffset(16, 40)
				statLbl.BackgroundTransparency = 1
				statLbl.Font = UiTheme.FONT_MEDIUM
				statLbl.Text = describeLineStat(line, curLvl, stats)
				statLbl.TextColor3 = C.TEXT_MUTED
				statLbl.TextSize = 13
				statLbl.TextXAlignment = Enum.TextXAlignment.Left
				statLbl.ZIndex = 12
				statLbl.Parent = row

				local lvlLbl = Instance.new("TextLabel")
				lvlLbl.Size = UDim2.new(0.20, 0, 1, 0)
				lvlLbl.Position = UDim2.fromScale(0.54, 0)
				lvlLbl.BackgroundTransparency = 1
				lvlLbl.Font = UiTheme.FONT_BOLD
				lvlLbl.Text = string.format("Lv %d / %d", curLvl, line.maxLevel)
				lvlLbl.TextColor3 = Color3.fromRGB(246, 184, 96)
				lvlLbl.TextSize = 16
				lvlLbl.ZIndex = 12
				lvlLbl.Parent = row

				local buyBtn = Instance.new("TextButton")
				buyBtn.Name = "BuyButton"
				buyBtn.Size = UDim2.new(0.22, 0, 0, 50)
				buyBtn.Position = UDim2.new(0.76, 0, 0.5, -25)
				buyBtn.Font = UiTheme.FONT_BOLD
				buyBtn.TextSize = 16
				buyBtn.ZIndex = 12
				buyBtn.Parent = row
				UiTheme.addCorner(buyBtn, 10)

				if cost == nil then
					buyBtn.BackgroundColor3 = C.PANEL_NAVY
					buyBtn.Text = "MAXED"
					buyBtn.TextColor3 = C.TEXT_MUTED
					buyBtn.Active = false
				elseif rubble >= cost then
					buyBtn.BackgroundColor3 = C.GREEN
					buyBtn.Text = string.format("BUY  %s R", UiTheme.formatNumber(cost))
					buyBtn.TextColor3 = C.TEXT_WHITE
					UiTheme.addStroke(buyBtn, Color3.fromRGB(150, 250, 185), 1.5)
					buyBtn.MouseButton1Click:Connect(function()
						callbacks.onUpgradeLine(line.id)
					end)
				else
					buyBtn.BackgroundColor3 = C.PANEL_NAVY
					buyBtn.Text = string.format("%s R", UiTheme.formatNumber(cost))
					buyBtn.TextColor3 = C.TEXT_MUTED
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
