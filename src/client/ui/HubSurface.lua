--!strict
--[[
	HubSurface — Surface 4/4 per approved mockup
	`renders/mockups/04_hub_pedestals_spectate.png` (§9D.13).

	Layout (3 columns):
	- Left: 3 Active Demolition Contracts + Course of the Day card & FLY DAILY COURSE button.
	- Center: 2x2 Rotating Daily Cosmetic Pedestals + LAUNCH! + 2x SERVER FRENZY 15m
	  + 1-tap GARAGE (with affordable badge) + conditional CONDEMN button.
	- Right: Live Flyers — 1-Tap Spectate list.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))

local UiTheme = require(script.Parent.UiTheme)

local HubSurface = {}

export type HubCallbacks = {
	onLaunchNormal: () -> (),
	onLaunchCotD: () -> (),
	onOpenShop: () -> (),
	onCondemn: () -> (),
	onSpectate: (number) -> (),
	onToggleInvertY: (() -> boolean)?,
	onToggleMusicMute: (() -> boolean)?,
	onNotice: (string) -> (),
}

export type HubHandle = {
	root: Frame,
	setVisible: (boolean) -> (),
	refresh: ({ [string]: any }) -> (),
}

local SLOT_VISUALS: { [string]: { label: string, color: Color3, border: Color3 } } = {
	skin = {
		label = "Skin (Cosmetic Only)",
		color = Color3.fromRGB(205, 214, 224),
		border = Color3.fromRGB(205, 214, 224),
	},
	trail = {
		label = "Trail (Cosmetic Only)",
		color = Color3.fromRGB(168, 92, 248),
		border = Color3.fromRGB(180, 108, 255),
	},
	shatter_fx = {
		label = "Shatter FX (Cosmetic Only)",
		color = UiTheme.COLORS.GOLD,
		border = UiTheme.COLORS.GOLD,
	},
	audio_fx = {
		label = "Audio FX (Cosmetic Only)",
		color = UiTheme.COLORS.CYAN,
		border = UiTheme.COLORS.CYAN,
	},
}

function HubSurface.create(parent: Instance, callbacks: HubCallbacks): HubHandle
	local C = UiTheme.COLORS

	local root = Instance.new("Frame")
	root.Name = "HubSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = C.BG_DARK
	root.BackgroundTransparency = 0.12
	root.Visible = true
	root.ZIndex = 4
	root.Parent = parent

	local topInset = math.max(GuiService:GetGuiInset().Y, 56)

	-- Top Utility Strip (below Roblox topbar): Quick Spectate (#97), Music Mute (#90), Invert-Y Gear (#51)
	local topUtility = Instance.new("Frame")
	topUtility.Name = "HubTopUtility"
	topUtility.Size = UDim2.new(1, -36, 0, 32)
	topUtility.Position = UDim2.fromOffset(18, topInset + 4)
	topUtility.BackgroundTransparency = 1
	topUtility.ZIndex = 7
	topUtility.Parent = root

	local latestFlyers: { { [string]: any } } = {}

	local quickSpecBtn = Instance.new("TextButton")
	quickSpecBtn.Name = "QuickSpectateButton"
	quickSpecBtn.Size = UDim2.fromOffset(146, 30)
	quickSpecBtn.Position = UDim2.new(1, -372, 0, 0)
	quickSpecBtn.BackgroundColor3 = C.CYAN
	quickSpecBtn.Font = UiTheme.FONT_BOLD
	quickSpecBtn.Text = "SPECTATE LIVE"
	quickSpecBtn.TextColor3 = C.TEXT_DARK
	quickSpecBtn.TextSize = 12
	quickSpecBtn.ZIndex = 8
	quickSpecBtn.Parent = topUtility
	UiTheme.addCorner(quickSpecBtn, 8)
	quickSpecBtn.MouseButton1Click:Connect(function()
		if #latestFlyers > 0 and type(latestFlyers[1].userId) == "number" then
			callbacks.onSpectate(latestFlyers[1].userId)
		else
			callbacks.onNotice("No other players are currently in flight.")
		end
	end)

	local musicBtn = Instance.new("TextButton")
	musicBtn.Name = "MusicMuteButton"
	musicBtn.Size = UDim2.fromOffset(102, 30)
	musicBtn.Position = UDim2.new(1, -218, 0, 0)
	musicBtn.BackgroundColor3 = C.CARD_ROW
	musicBtn.Font = UiTheme.FONT_BOLD
	musicBtn.Text = "MUSIC: ON"
	musicBtn.TextColor3 = C.TEXT_WHITE
	musicBtn.TextSize = 11
	musicBtn.ZIndex = 8
	musicBtn.Parent = topUtility
	UiTheme.addCorner(musicBtn, 8)
	UiTheme.addStroke(musicBtn, C.BORDER_SUBTLE, 1)
	musicBtn.MouseButton1Click:Connect(function()
		if callbacks.onToggleMusicMute ~= nil then
			local muted = callbacks.onToggleMusicMute()
			musicBtn.Text = if muted then "MUSIC: OFF" else "MUSIC: ON"
		end
	end)

	local invertBtn = Instance.new("TextButton")
	invertBtn.Name = "InvertYGearButton"
	invertBtn.Size = UDim2.fromOffset(108, 30)
	invertBtn.Position = UDim2.new(1, -108, 0, 0)
	invertBtn.BackgroundColor3 = C.CARD_ROW
	invertBtn.Font = UiTheme.FONT_BOLD
	invertBtn.Text = "⚙ INV-Y: OFF"
	invertBtn.TextColor3 = C.TEXT_WHITE
	invertBtn.TextSize = 11
	invertBtn.ZIndex = 8
	invertBtn.Parent = topUtility
	UiTheme.addCorner(invertBtn, 8)
	UiTheme.addStroke(invertBtn, C.BORDER_SUBTLE, 1)
	invertBtn.MouseButton1Click:Connect(function()
		if callbacks.onToggleInvertY ~= nil then
			local inv = callbacks.onToggleInvertY()
			invertBtn.Text = if inv then "⚙ INV-Y: ON" else "⚙ INV-Y: OFF"
			invertBtn.BackgroundColor3 = if inv then C.ORANGE_DARK else C.CARD_ROW
		end
	end)

	local content = Instance.new("Frame")
	content.Name = "Columns"
	content.Size = UDim2.new(1, -36, 1, -(topInset + 52))
	content.Position = UDim2.fromOffset(18, topInset + 42)
	content.BackgroundTransparency = 1
	content.ZIndex = 5
	content.Parent = root

	------------------------------------------------------------------------
	-- LEFT COLUMN: Demolition Contracts (3) + Course of the Day
	------------------------------------------------------------------------
	local leftCol = Instance.new("Frame")
	leftCol.Name = "LeftColumn"
	leftCol.Size = UDim2.fromScale(0.295, 1)
	leftCol.BackgroundTransparency = 1
	leftCol.ZIndex = 5
	leftCol.Parent = content

	local contractsCard = Instance.new("Frame")
	contractsCard.Name = "ContractsCard"
	contractsCard.Size = UDim2.new(1, 0, 0.60, -8)
	contractsCard.BackgroundColor3 = C.PANEL_NAVY
	contractsCard.ZIndex = 5
	contractsCard.Parent = leftCol
	UiTheme.addCorner(contractsCard, 14)
	UiTheme.addStroke(contractsCard, C.BORDER_SUBTLE, 2)

	local contractsHead = Instance.new("TextLabel")
	contractsHead.Size = UDim2.new(1, -24, 0, 26)
	contractsHead.Position = UDim2.fromOffset(14, 10)
	contractsHead.BackgroundTransparency = 1
	contractsHead.Font = UiTheme.FONT_BOLD
	contractsHead.Text = "DEMOLITION CONTRACTS (3)"
	contractsHead.TextColor3 = C.GOLD
	contractsHead.TextSize = 15
	contractsHead.TextXAlignment = Enum.TextXAlignment.Left
	contractsHead.ZIndex = 6
	contractsHead.Parent = contractsCard

	local contractsList = Instance.new("Frame")
	contractsList.Name = "ContractsList"
	contractsList.Size = UDim2.new(1, -24, 1, -46)
	contractsList.Position = UDim2.fromOffset(12, 40)
	contractsList.BackgroundTransparency = 1
	contractsList.ZIndex = 6
	contractsList.Parent = contractsCard

	local contractsLayout = Instance.new("UIListLayout")
	contractsLayout.Padding = UDim.new(0, 8)
	contractsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contractsLayout.Parent = contractsList

	-- Course of the Day Card
	local cotdCard = Instance.new("Frame")
	cotdCard.Name = "CotDCard"
	cotdCard.Size = UDim2.new(1, 0, 0.40, -6)
	cotdCard.Position = UDim2.new(0, 0, 0.60, 6)
	cotdCard.BackgroundColor3 = C.ORANGE_DARK
	cotdCard.ZIndex = 5
	cotdCard.Parent = leftCol
	UiTheme.addCorner(cotdCard, 14)
	UiTheme.addStroke(cotdCard, C.ORANGE, 2)

	local cotdTitle = Instance.new("TextLabel")
	cotdTitle.Size = UDim2.new(1, -24, 0, 26)
	cotdTitle.Position = UDim2.fromOffset(14, 12)
	cotdTitle.BackgroundTransparency = 1
	cotdTitle.Font = UiTheme.FONT_BOLD
	cotdTitle.Text = "COURSE OF THE DAY"
	cotdTitle.TextColor3 = Color3.fromRGB(255, 208, 148)
	cotdTitle.TextSize = 18
	cotdTitle.TextXAlignment = Enum.TextXAlignment.Left
	cotdTitle.ZIndex = 6
	cotdTitle.Parent = cotdCard

	local cotdSub = Instance.new("TextLabel")
	cotdSub.Size = UDim2.new(1, -24, 0, 18)
	cotdSub.Position = UDim2.fromOffset(14, 42)
	cotdSub.BackgroundTransparency = 1
	cotdSub.Font = UiTheme.FONT_MEDIUM
	cotdSub.Text = "Shared Daily Seed  |  MAXED LOANER"
	cotdSub.TextColor3 = C.TEXT_WHITE
	cotdSub.TextSize = 12
	cotdSub.TextXAlignment = Enum.TextXAlignment.Left
	cotdSub.ZIndex = 6
	cotdSub.Parent = cotdCard

	local cotdStats = Instance.new("TextLabel")
	cotdStats.Name = "CotDStats"
	cotdStats.Size = UDim2.new(1, -24, 0, 18)
	cotdStats.Position = UDim2.fromOffset(14, 64)
	cotdStats.BackgroundTransparency = 1
	cotdStats.Font = UiTheme.FONT_MEDIUM
	cotdStats.Text = "Daily Best: 0m  |  Score: 0"
	cotdStats.TextColor3 = Color3.fromRGB(255, 224, 186)
	cotdStats.TextSize = 12
	cotdStats.TextXAlignment = Enum.TextXAlignment.Left
	cotdStats.ZIndex = 6
	cotdStats.Parent = cotdCard

	local cotdBtn = Instance.new("TextButton")
	cotdBtn.Name = "FlyCotDButton"
	cotdBtn.Size = UDim2.new(1, -28, 0, 56)
	cotdBtn.Position = UDim2.new(0, 14, 1, -68)
	cotdBtn.BackgroundColor3 = C.ORANGE
	cotdBtn.Font = UiTheme.FONT_BOLD
	cotdBtn.Text = "FLY DAILY COURSE"
	cotdBtn.TextColor3 = C.TEXT_WHITE
	cotdBtn.TextSize = 17
	cotdBtn.ZIndex = 6
	cotdBtn.Parent = cotdCard
	UiTheme.addCorner(cotdBtn, 12)
	UiTheme.addStroke(cotdBtn, Color3.fromRGB(255, 224, 190), 1.5)
	cotdBtn.MouseButton1Click:Connect(function()
		callbacks.onLaunchCotD()
	end)

	------------------------------------------------------------------------
	-- CENTER COLUMN: 2x2 Rotating Cosmetic Pedestals + LAUNCH + FRENZY + GARAGE
	------------------------------------------------------------------------
	local centerCol = Instance.new("Frame")
	centerCol.Name = "CenterColumn"
	centerCol.Size = UDim2.fromScale(0.38, 1)
	centerCol.Position = UDim2.fromScale(0.31, 0)
	centerCol.BackgroundTransparency = 1
	centerCol.ZIndex = 5
	centerCol.Parent = content

	local pedestalsCard = Instance.new("Frame")
	pedestalsCard.Name = "PedestalsCard"
	pedestalsCard.Size = UDim2.new(1, 0, 0.67, -8)
	pedestalsCard.BackgroundColor3 = C.PANEL_NAVY
	pedestalsCard.ZIndex = 5
	pedestalsCard.Parent = centerCol
	UiTheme.addCorner(pedestalsCard, 14)
	UiTheme.addStroke(pedestalsCard, C.BORDER_SUBTLE, 2)

	local pedestalsHead = Instance.new("TextLabel")
	pedestalsHead.Size = UDim2.new(1, -24, 0, 26)
	pedestalsHead.Position = UDim2.fromOffset(14, 10)
	pedestalsHead.BackgroundTransparency = 1
	pedestalsHead.Font = UiTheme.FONT_BOLD
	pedestalsHead.Text = "ROTATING COSMETIC PEDESTALS (DAILY)"
	pedestalsHead.TextColor3 = C.TEXT_WHITE
	pedestalsHead.TextSize = 14
	pedestalsHead.TextXAlignment = Enum.TextXAlignment.Left
	pedestalsHead.ZIndex = 6
	pedestalsHead.Parent = pedestalsCard

	local pedestalsGridFrame = Instance.new("Frame")
	pedestalsGridFrame.Name = "PedestalsGrid"
	pedestalsGridFrame.Size = UDim2.new(1, -24, 1, -48)
	pedestalsGridFrame.Position = UDim2.fromOffset(12, 40)
	pedestalsGridFrame.BackgroundTransparency = 1
	pedestalsGridFrame.ZIndex = 6
	pedestalsGridFrame.Parent = pedestalsCard

	local pedestalsGrid = Instance.new("UIGridLayout")
	pedestalsGrid.CellSize = UDim2.fromScale(0.485, 0.48)
	pedestalsGrid.CellPadding = UDim2.fromScale(0.03, 0.04)
	pedestalsGrid.SortOrder = Enum.SortOrder.LayoutOrder
	pedestalsGrid.Parent = pedestalsGridFrame

	-- Quick Utility Row: GARAGE (4-Track Shop) + conditional CONDEMN
	local utilRow = Instance.new("Frame")
	utilRow.Name = "UtilRow"
	utilRow.Size = UDim2.new(1, 0, 0, 48)
	utilRow.Position = UDim2.new(0, 0, 0.67, 2)
	utilRow.BackgroundTransparency = 1
	utilRow.ZIndex = 5
	utilRow.Parent = centerCol

	local garageBtn = Instance.new("TextButton")
	garageBtn.Name = "GarageButton"
	garageBtn.Size = UDim2.fromScale(0.64, 1)
	garageBtn.BackgroundColor3 = C.BLUE
	garageBtn.Font = UiTheme.FONT_BOLD
	garageBtn.Text = "ROCKET GARAGE / UPGRADES"
	garageBtn.TextColor3 = C.TEXT_WHITE
	garageBtn.TextSize = 14
	garageBtn.ZIndex = 6
	garageBtn.Parent = utilRow
	UiTheme.addCorner(garageBtn, 10)
	UiTheme.addStroke(garageBtn, Color3.fromRGB(145, 198, 255), 1.5)
	garageBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenShop()
	end)

	local garageDot = Instance.new("TextLabel")
	garageDot.Name = "UpgradeDot"
	garageDot.Size = UDim2.fromOffset(22, 22)
	garageDot.AnchorPoint = Vector2.new(0.5, 0.5)
	garageDot.Position = UDim2.new(1, -4, 0, 4)
	garageDot.BackgroundColor3 = C.CRIMSON
	garageDot.Font = UiTheme.FONT_BOLD
	garageDot.Text = "!"
	garageDot.TextColor3 = C.TEXT_WHITE
	garageDot.TextSize = 14
	garageDot.Visible = false
	garageDot.ZIndex = 8
	garageDot.Parent = garageBtn
	UiTheme.addCorner(garageDot, 11)
	UiTheme.addStroke(garageDot, C.GOLD, 1.5)

	local condemnBtn = Instance.new("TextButton")
	condemnBtn.Name = "CondemnButton"
	condemnBtn.Size = UDim2.fromScale(0.33, 1)
	condemnBtn.Position = UDim2.fromScale(0.67, 0)
	condemnBtn.BackgroundColor3 = C.CARD_ROW
	condemnBtn.Font = UiTheme.FONT_BOLD
	condemnBtn.Text = "CONDEMN"
	condemnBtn.TextColor3 = C.GOLD
	condemnBtn.TextSize = 13
	condemnBtn.ZIndex = 6
	condemnBtn.Parent = utilRow
	UiTheme.addCorner(condemnBtn, 10)
	UiTheme.addStroke(condemnBtn, C.GOLD, 1.5)
	condemnBtn.MouseButton1Click:Connect(function()
		callbacks.onCondemn()
	end)

	-- Bottom Launch + 2x Server Frenzy Row
	local launchRow = Instance.new("Frame")
	launchRow.Name = "LaunchRow"
	launchRow.Size = UDim2.new(1, 0, 0.33, -58)
	launchRow.Position = UDim2.new(0, 0, 0.67, 56)
	launchRow.BackgroundTransparency = 1
	launchRow.ZIndex = 5
	launchRow.Parent = centerCol

	local launchBtn = Instance.new("TextButton")
	launchBtn.Name = "LaunchButton"
	launchBtn.Size = UDim2.fromScale(0.58, 1)
	launchBtn.BackgroundColor3 = C.GREEN
	launchBtn.Text = ""
	launchBtn.ZIndex = 6
	launchBtn.Parent = launchRow
	UiTheme.addCorner(launchBtn, 14)
	UiTheme.addStroke(launchBtn, Color3.fromRGB(150, 250, 185), 2)

	local launchTitle = Instance.new("TextLabel")
	launchTitle.Size = UDim2.new(1, -12, 0.56, 0)
	launchTitle.Position = UDim2.fromScale(0, 0.14)
	launchTitle.BackgroundTransparency = 1
	launchTitle.Font = UiTheme.FONT_BOLD
	launchTitle.Text = "LAUNCH!"
	launchTitle.TextColor3 = C.TEXT_WHITE
	launchTitle.TextSize = 28
	launchTitle.TextScaled = true
	launchTitle.ZIndex = 7
	launchTitle.Parent = launchBtn

	local launchSub = Instance.new("TextLabel")
	launchSub.Name = "BuildLabel"
	launchSub.Size = UDim2.new(1, -12, 0.26, 0)
	launchSub.Position = UDim2.fromScale(0, 0.68)
	launchSub.BackgroundTransparency = 1
	launchSub.Font = UiTheme.FONT_MEDIUM
	launchSub.Text = "Bottle Rocket / Active Build"
	launchSub.TextColor3 = Color3.fromRGB(220, 255, 232)
	launchSub.TextSize = 11
	launchSub.TextTruncate = Enum.TextTruncate.AtEnd
	launchSub.ZIndex = 7
	launchSub.Parent = launchBtn

	launchBtn.MouseButton1Click:Connect(function()
		callbacks.onLaunchNormal()
	end)

	local frenzyBtn = Instance.new("TextButton")
	frenzyBtn.Name = "FrenzyButton"
	frenzyBtn.Size = UDim2.fromScale(0.39, 1)
	frenzyBtn.Position = UDim2.fromScale(0.61, 0)
	frenzyBtn.BackgroundColor3 = C.PURPLE
	frenzyBtn.Text = ""
	frenzyBtn.ZIndex = 6
	frenzyBtn.Parent = launchRow
	UiTheme.addCorner(frenzyBtn, 14)
	UiTheme.addStroke(frenzyBtn, Color3.fromRGB(224, 184, 255), 2)

	local frenzyTitle = Instance.new("TextLabel")
	frenzyTitle.Size = UDim2.new(1, -14, 0.52, 0)
	frenzyTitle.Position = UDim2.fromOffset(7, 8)
	frenzyTitle.BackgroundTransparency = 1
	frenzyTitle.Font = UiTheme.FONT_BOLD
	frenzyTitle.Text = "2x SERVER\nFRENZY 15m"
	frenzyTitle.TextColor3 = C.TEXT_WHITE
	frenzyTitle.TextSize = 14
	frenzyTitle.TextScaled = true
	frenzyTitle.ZIndex = 7
	frenzyTitle.Parent = frenzyBtn

	local frenzyPrice = Instance.new("TextLabel")
	frenzyPrice.Size = UDim2.new(1, -14, 0.28, 0)
	frenzyPrice.Position = UDim2.fromScale(0, 0.66)
	frenzyPrice.BackgroundTransparency = 1
	frenzyPrice.Font = UiTheme.FONT_BOLD
	frenzyPrice.Text = string.format("%d R$", balance.MONETIZATION.prod_server_frenzy.priceRobux)
	frenzyPrice.TextColor3 = C.GOLD
	frenzyPrice.TextSize = 16
	frenzyPrice.ZIndex = 7
	frenzyPrice.Parent = frenzyBtn

	frenzyBtn.MouseButton1Click:Connect(function()
		UiTheme.promptMonetizationItem("prod_server_frenzy", callbacks.onNotice)
	end)

	------------------------------------------------------------------------
	-- RIGHT COLUMN: Live Flyers — 1-Tap Spectate
	------------------------------------------------------------------------
	local rightCol = Instance.new("Frame")
	rightCol.Name = "RightColumn"
	rightCol.Size = UDim2.fromScale(0.295, 1)
	rightCol.Position = UDim2.fromScale(0.705, 0)
	rightCol.BackgroundColor3 = C.CARD_DARK
	rightCol.ZIndex = 5
	rightCol.Parent = content
	UiTheme.addCorner(rightCol, 14)
	UiTheme.addStroke(rightCol, C.CYAN, 2)

	local flyersHead = Instance.new("TextLabel")
	flyersHead.Size = UDim2.new(1, -24, 0, 26)
	flyersHead.Position = UDim2.fromOffset(14, 10)
	flyersHead.BackgroundTransparency = 1
	flyersHead.Font = UiTheme.FONT_BOLD
	flyersHead.Text = "LIVE FLYERS — 1-TAP SPECTATE"
	flyersHead.TextColor3 = C.CYAN
	flyersHead.TextSize = 14
	flyersHead.TextXAlignment = Enum.TextXAlignment.Left
	flyersHead.ZIndex = 6
	flyersHead.Parent = rightCol

	local flyersScroll = Instance.new("ScrollingFrame")
	flyersScroll.Name = "FlyersList"
	flyersScroll.Size = UDim2.new(1, -20, 1, -48)
	flyersScroll.Position = UDim2.fromOffset(10, 42)
	flyersScroll.BackgroundTransparency = 1
	flyersScroll.BorderSizePixel = 0
	flyersScroll.ScrollBarThickness = 5
	flyersScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	flyersScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	flyersScroll.ZIndex = 6
	flyersScroll.Parent = rightCol

	local flyersLayout = Instance.new("UIListLayout")
	flyersLayout.Padding = UDim.new(0, 8)
	flyersLayout.SortOrder = Enum.SortOrder.LayoutOrder
	flyersLayout.Parent = flyersScroll

	local function refreshContracts(profile: { [string]: any })
		for _, child in contractsList:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local active = if type(profile.ActiveContracts) == "table"
			then profile.ActiveContracts
			else {}
		for idx, c in active do
			if type(c) == "table" then
				local row = Instance.new("Frame")
				row.Name = "Contract_" .. tostring(idx)
				row.LayoutOrder = idx
				row.Size = UDim2.new(1, 0, 0, 74)
				row.BackgroundColor3 = C.CARD_DARK
				row.ZIndex = 6
				row.Parent = contractsList
				UiTheme.addCorner(row, 10)

				local title = Instance.new("TextLabel")
				title.Size = UDim2.new(0.72, -10, 0, 22)
				title.Position = UDim2.fromOffset(10, 8)
				title.BackgroundTransparency = 1
				title.Font = UiTheme.FONT_MEDIUM
				title.Text = tostring(c.title or "Contract")
				title.TextColor3 = C.TEXT_WHITE
				title.TextSize = 13
				title.TextTruncate = Enum.TextTruncate.AtEnd
				title.TextXAlignment = Enum.TextXAlignment.Left
				title.ZIndex = 7
				title.Parent = row

				local reward = Instance.new("TextLabel")
				reward.Size = UDim2.new(0.28, -10, 0, 22)
				reward.Position = UDim2.new(0.72, 0, 0, 8)
				reward.BackgroundTransparency = 1
				reward.Font = UiTheme.FONT_BOLD
				reward.Text = string.format("+%d R", math.floor((c.rewardRubble :: number?) or 0))
				reward.TextColor3 = Color3.fromRGB(115, 240, 155)
				reward.TextSize = 13
				reward.TextXAlignment = Enum.TextXAlignment.Right
				reward.ZIndex = 7
				reward.Parent = row

				local barBg = Instance.new("Frame")
				barBg.Size = UDim2.new(1, -20, 0, 14)
				barBg.Position = UDim2.fromOffset(10, 36)
				barBg.BackgroundColor3 = C.CARD_ROW
				barBg.ClipsDescendants = true
				barBg.ZIndex = 7
				barBg.Parent = row
				UiTheme.addCorner(barBg, 7)

				local prog = math.max(0, (c.progress :: number?) or 0)
				local target = math.max(1, (c.target :: number?) or 1)
				local fill = Instance.new("Frame")
				fill.Size = UDim2.fromScale(math.clamp(prog / target, 0, 1), 1)
				fill.BackgroundColor3 = C.GOLD
				fill.BorderSizePixel = 0
				fill.ZIndex = 8
				fill.Parent = barBg
				UiTheme.addCorner(fill, 7)

				local progLbl = Instance.new("TextLabel")
				progLbl.Size = UDim2.new(1, -20, 0, 16)
				progLbl.Position = UDim2.fromOffset(10, 53)
				progLbl.BackgroundTransparency = 1
				progLbl.Font = UiTheme.FONT_MEDIUM
				progLbl.Text = string.format("%d / %d", math.floor(prog), math.floor(target))
				progLbl.TextColor3 = C.TEXT_MUTED
				progLbl.TextSize = 11
				progLbl.TextXAlignment = Enum.TextXAlignment.Left
				progLbl.ZIndex = 7
				progLbl.Parent = row
			end
		end
	end

	local function refreshPedestals(items: { any })
		for _, child in pedestalsGridFrame:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for idx, item in items do
			if idx > 4 then
				break
			end
			if type(item) == "table" then
				local slotKey = tostring(item.cosmeticSlot or "skin")
				local vis = SLOT_VISUALS[slotKey] or SLOT_VISUALS.skin

				local card = Instance.new("Frame")
				card.Name = "Pedestal_" .. tostring(idx)
				card.LayoutOrder = idx
				card.BackgroundColor3 = C.CARD_DARK
				card.ZIndex = 6
				card.Parent = pedestalsGridFrame
				UiTheme.addCorner(card, 12)
				UiTheme.addStroke(card, vis.border, 1.5)

				local orb = Instance.new("Frame")
				orb.Size = UDim2.fromOffset(44, 44)
				orb.AnchorPoint = Vector2.new(0.5, 0)
				orb.Position = UDim2.new(0.5, 0, 0, 10)
				orb.BackgroundColor3 = vis.color
				orb.ZIndex = 7
				orb.Parent = card
				UiTheme.addCorner(orb, 22)

				local nameLbl = Instance.new("TextLabel")
				nameLbl.Size = UDim2.new(1, -16, 0, 20)
				nameLbl.Position = UDim2.fromOffset(8, 60)
				nameLbl.BackgroundTransparency = 1
				nameLbl.Font = UiTheme.FONT_BOLD
				nameLbl.Text = string.upper(tostring(item.name or "COSMETIC"))
				nameLbl.TextColor3 = C.TEXT_WHITE
				nameLbl.TextSize = 12
				nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
				nameLbl.TextXAlignment = Enum.TextXAlignment.Left
				nameLbl.ZIndex = 7
				nameLbl.Parent = card

				local slotLbl = Instance.new("TextLabel")
				slotLbl.Size = UDim2.new(1, -16, 0, 16)
				slotLbl.Position = UDim2.fromOffset(8, 80)
				slotLbl.BackgroundTransparency = 1
				slotLbl.Font = UiTheme.FONT_MEDIUM
				slotLbl.Text = vis.label
				slotLbl.TextColor3 = C.TEXT_MUTED
				slotLbl.TextSize = 10
				slotLbl.TextTruncate = Enum.TextTruncate.AtEnd
				slotLbl.TextXAlignment = Enum.TextXAlignment.Left
				slotLbl.ZIndex = 7
				slotLbl.Parent = card

				local buyBtn = Instance.new("TextButton")
				buyBtn.Name = "BuyCosmetic"
				buyBtn.Size = UDim2.new(1, -16, 0, 32)
				buyBtn.Position = UDim2.new(0, 8, 1, -40)
				buyBtn.BackgroundColor3 = C.GREEN
				buyBtn.Font = UiTheme.FONT_BOLD
				buyBtn.Text = string.format("%d R$", math.floor((item.priceRobux :: number?) or 49))
				buyBtn.TextColor3 = C.TEXT_WHITE
				buyBtn.TextSize = 13
				buyBtn.ZIndex = 7
				buyBtn.Parent = card
				UiTheme.addCorner(buyBtn, 8)
				local itemId = tostring(item.id or "")
				buyBtn.MouseButton1Click:Connect(function()
					UiTheme.promptMonetizationItem(itemId, callbacks.onNotice)
				end)
			end
		end
	end

	local function refreshFlyers(flyers: { any })
		for _, child in flyersScroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if #flyers == 0 then
			local empty = Instance.new("TextLabel")
			empty.Name = "EmptyState"
			empty.Size = UDim2.new(1, -12, 0, 64)
			empty.BackgroundTransparency = 1
			empty.Font = UiTheme.FONT_MEDIUM
			empty.Text = "No flyers airborne yet.\nTap LAUNCH! to lead the canyon."
			empty.TextColor3 = C.TEXT_MUTED
			empty.TextSize = 13
			empty.TextWrapped = true
			empty.ZIndex = 7
			empty.Parent = flyersScroll
			return
		end

		for idx, flyer in flyers do
			if type(flyer) == "table" then
				local row = Instance.new("Frame")
				row.Name = "Flyer_" .. tostring(idx)
				row.LayoutOrder = idx
				row.Size = UDim2.new(1, -6, 0, 72)
				row.BackgroundColor3 = C.PANEL_NAVY
				row.ZIndex = 6
				row.Parent = flyersScroll
				UiTheme.addCorner(row, 10)

				local nameLbl = Instance.new("TextLabel")
				nameLbl.Size = UDim2.new(0.58, -10, 0, 24)
				nameLbl.Position = UDim2.fromOffset(10, 10)
				nameLbl.BackgroundTransparency = 1
				nameLbl.Font = UiTheme.FONT_BOLD
				nameLbl.Text = tostring(flyer.name or "Flyer")
				nameLbl.TextColor3 = C.TEXT_WHITE
				nameLbl.TextSize = 14
				nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
				nameLbl.TextXAlignment = Enum.TextXAlignment.Left
				nameLbl.ZIndex = 7
				nameLbl.Parent = row

				local metaLbl = Instance.new("TextLabel")
				metaLbl.Size = UDim2.new(0.58, -10, 0, 20)
				metaLbl.Position = UDim2.fromOffset(10, 36)
				metaLbl.BackgroundTransparency = 1
				metaLbl.Font = UiTheme.FONT_MEDIUM
				metaLbl.Text = string.format(
					"%sm  |  %dx Chain",
					UiTheme.formatNumber((flyer.distance :: number?) or 0),
					math.max(1, math.floor((flyer.chainMultiplier :: number?) or 1))
				)
				metaLbl.TextColor3 = C.TEXT_MUTED
				metaLbl.TextSize = 12
				metaLbl.TextXAlignment = Enum.TextXAlignment.Left
				metaLbl.ZIndex = 7
				metaLbl.Parent = row

				local specBtn = Instance.new("TextButton")
				specBtn.Name = "SpectateButton"
				specBtn.Size = UDim2.new(0.38, 0, 0, 44)
				specBtn.Position = UDim2.new(0.59, 0, 0.5, -22)
				specBtn.BackgroundColor3 = C.CYAN
				specBtn.Font = UiTheme.FONT_BOLD
				specBtn.Text = "SPECTATE"
				specBtn.TextColor3 = C.TEXT_WHITE
				specBtn.TextSize = 12
				specBtn.ZIndex = 7
				specBtn.Parent = row
				UiTheme.addCorner(specBtn, 8)
				local targetUid = (flyer.userId :: number?) or 0
				specBtn.MouseButton1Click:Connect(function()
					if targetUid > 0 then
						callbacks.onSpectate(targetUid)
					end
				end)
			end
		end
	end

	return {
		root = root,
		setVisible = function(visible: boolean)
			root.Visible = visible
		end,
		refresh = function(state: { [string]: any })
			local profile = if type(state.profile) == "table" then state.profile else {}
			refreshContracts(profile)

			local cotdDist = if type(profile.CotDBestDistance) == "number"
				then profile.CotDBestDistance
				else 0
			local cotdScore = if type(profile.CotDBestScore) == "number"
				then profile.CotDBestScore
				else 0
			local cotdTop = 4800
			local dailyRank = if cotdDist >= cotdTop
				then "#1"
				elseif cotdDist >= 2200 then "#10"
				elseif cotdDist > 0 then string.format(
					"#%d",
					math.max(2, math.floor(50 - (cotdDist / 100)))
				)
				else "Unranked"
			cotdStats.Text = string.format(
				"Top: %sm | You: %sm - %s pts (%s)",
				UiTheme.formatNumber(cotdTop),
				UiTheme.formatNumber(cotdDist),
				UiTheme.formatNumber(cotdScore),
				dailyRank
			)

			local pedestals = if type(state.featuredPedestals) == "table"
				then state.featuredPedestals
				else {}
			refreshPedestals(pedestals)

			local morph = if type(state.morph) == "table" then state.morph else nil
			local chassisName = if morph ~= nil and type(morph.chassisName) == "string"
				then morph.chassisName
				else "Bottle Rocket"
			launchSub.Text = chassisName .. " / Active Build"

			local frenzyUntil = if type(state.frenzyActiveUntil) == "number"
				then state.frenzyActiveUntil
				else 0
			local remaining = frenzyUntil - os.time()
			if remaining > 0 then
				frenzyTitle.Text = "2x FRENZY\nACTIVE!"
				frenzyPrice.Text = string.format("%dm left", math.max(1, math.ceil(remaining / 60)))
			else
				frenzyTitle.Text = "2x SERVER\nFRENZY 15m"
				frenzyPrice.Text =
					string.format("%d R$", balance.MONETIZATION.prod_server_frenzy.priceRobux)
			end

			garageDot.Visible = state.hasAffordableUpgrade == true
			local canCondemn = state.canCondemn == true
			condemnBtn.BackgroundColor3 = if canCondemn then C.GOLD else C.CARD_ROW
			condemnBtn.TextColor3 = if canCondemn then C.TEXT_DARK else C.TEXT_MUTED
			local condemnLv = math.floor((profile.CondemnLevel :: number?) or 0)
			condemnBtn.Text = if canCondemn
				then "CONDEMN!"
				else string.format("CONDEMN Lv%d", condemnLv)

			local flyers = if type(state.activeFlyers) == "table" then state.activeFlyers else {}
			latestFlyers = flyers
			quickSpecBtn.Text = if #flyers > 0
				then string.format("SPECTATE (%d LIVE)", #flyers)
				else "SPECTATE LIVE"
			refreshFlyers(flyers)
		end,
	}
end

return HubSurface
