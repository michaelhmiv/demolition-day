--!strict
--[[
	HubSurface — v2.2 Live 3D Launch Bay Corner HUD (Rows 17-25, 52).

	- Replaces the opaque full-screen 2D Hub window with a transparent 3D Launch Bay HUD
	  so players stand in and explore the bright 3D Hub (Row 17).
	- Minimal corner HUD buttons: GARAGE, SHOP, CONTRACTS, RACES, SPECTATE, LAUNCH! (Row 17).
	- Top-center live Co-op Server Demolition Meter pill (Row 23) + Rubble balance.
	- Slide-over drawers for Cosmetics Shop (with ROTATES IN HH:MM:SS timer, REDEEM CODE,
	  DAILY REWARD streak — Row 25), Contracts & CotD, Live Flyers / 1-Tap Spectate (Row 24),
	  and Multiplayer Races Queue (Row 26).
	- Pulsing Starter Pack Hub badge offered after Run 3-4 (Row 52).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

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
	onRedeemCode: ((string) -> ())?,
	onQueueRace: ((string, boolean) -> ())?,
	onNotice: (string) -> (),
}

export type HubHandle = {
	root: Frame,
	setVisible: (boolean) -> (),
	refresh: ({ [string]: any }) -> (),
	openDrawer: (string) -> (),
}

local SLOT_VISUALS: { [string]: { label: string, color: Color3, border: Color3 } } = {
	skin = {
		label = "Rocket Skin (Cosmetic)",
		color = Color3.fromRGB(205, 214, 224),
		border = Color3.fromRGB(205, 214, 224),
	},
	trail = {
		label = "Flight Trail (Cosmetic)",
		color = Color3.fromRGB(168, 92, 248),
		border = Color3.fromRGB(180, 108, 255),
	},
	shatter_fx = {
		label = "Shatter FX (Cosmetic)",
		color = UiTheme.COLORS.GOLD,
		border = UiTheme.COLORS.GOLD,
	},
	audio_fx = {
		label = "Audio FX (Cosmetic)",
		color = UiTheme.COLORS.CYAN,
		border = UiTheme.COLORS.CYAN,
	},
}

local function formatDailyCountdown(): string
	local rem = 86400 - (os.time() % 86400)
	local hrs = math.floor(rem / 3600)
	local mins = math.floor((rem % 3600) / 60)
	local secs = rem % 60
	return string.format("ROTATES IN %02d:%02d:%02d", hrs, mins, secs)
end

function HubSurface.create(parent: Instance, callbacks: HubCallbacks): HubHandle
	local C = UiTheme.COLORS
	local topInset = UiTheme.getSafeTopInset()
	local latestFlyers: { { [string]: any } } = {}
	local raceOpenBuilds = false
	local dailyRewardClaimedDate = ""

	-- Transparent root so the live 3D Launch Bay is fully visible (Row 17)
	local root = Instance.new("Frame")
	root.Name = "HubSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = true
	root.ZIndex = 4
	root.Parent = parent

	------------------------------------------------------------------------
	-- TOP-CENTER: Rubble Balance + Co-op Server Demolition Meter (Row 23)
	------------------------------------------------------------------------
	local topCenter = Instance.new("Frame")
	topCenter.Name = "TopCenterCluster"
	topCenter.Size = UDim2.new(0.56, 0, 0, 42)
	topCenter.AnchorPoint = Vector2.new(0.5, 0)
	topCenter.Position = UDim2.new(0.5, 0, 0, topInset + 4)
	topCenter.BackgroundTransparency = 1
	topCenter.ZIndex = 6
	topCenter.Parent = root

	local rubblePill = Instance.new("TextLabel")
	rubblePill.Name = "HubRubblePill"
	rubblePill.Size = UDim2.new(0.32, -6, 1, 0)
	rubblePill.BackgroundColor3 = C.CARD_DARK
	rubblePill.BackgroundTransparency = 0.14
	rubblePill.Font = UiTheme.FONT_DISPLAY
	rubblePill.Text = "0 RUBBLE"
	rubblePill.TextColor3 = C.GOLD
	rubblePill.TextSize = 15
	rubblePill.ZIndex = 7
	rubblePill.Parent = topCenter
	UiTheme.addCorner(rubblePill, 10)
	UiTheme.addStroke(rubblePill, C.GOLD, 2)
	UiTheme.addTextStroke(rubblePill, 2)

	local coopPill = Instance.new("Frame")
	coopPill.Name = "CoopMeterPill"
	coopPill.Size = UDim2.fromScale(0.68, 1)
	coopPill.Position = UDim2.fromScale(0.32, 0)
	coopPill.BackgroundColor3 = C.PANEL_NAVY
	coopPill.BackgroundTransparency = 0.14
	coopPill.ZIndex = 7
	coopPill.Parent = topCenter
	UiTheme.styleCard(coopPill, C.ORANGE, 10, 1.5)

	local coopText = Instance.new("TextLabel")
	coopText.Size = UDim2.new(1, -14, 0, 20)
	coopText.Position = UDim2.fromOffset(7, 3)
	coopText.BackgroundTransparency = 1
	coopText.Font = UiTheme.FONT_DISPLAY
	coopText.Text = "SERVER DESTRUCTION: 0 / 50,000 → FREE 2x FRENZY!"
	coopText.TextColor3 = Color3.fromRGB(255, 224, 150)
	coopText.TextSize = 11
	coopText.TextScaled = true
	coopText.ZIndex = 8
	coopText.Parent = coopPill

	local coopBarBg = Instance.new("Frame")
	coopBarBg.Size = UDim2.new(1, -16, 0, 8)
	coopBarBg.Position = UDim2.fromOffset(8, 27)
	coopBarBg.BackgroundColor3 = C.BG_DARK
	coopBarBg.ClipsDescendants = true
	coopBarBg.ZIndex = 8
	coopBarBg.Parent = coopPill
	UiTheme.addCorner(coopBarBg, 4)

	local coopBarFill = Instance.new("Frame")
	coopBarFill.Size = UDim2.fromScale(0, 1)
	coopBarFill.BackgroundColor3 = C.ORANGE
	coopBarFill.BorderSizePixel = 0
	coopBarFill.ZIndex = 9
	coopBarFill.Parent = coopBarBg
	UiTheme.addCorner(coopBarFill, 4)

	------------------------------------------------------------------------
	-- LEFT CORNER RAIL: Minimal HUD buttons (GARAGE, SHOP, CONTRACTS, RACES, SPECTATE) (Row 17)
	------------------------------------------------------------------------
	local leftRail = Instance.new("Frame")
	leftRail.Name = "CornerNavRail"
	leftRail.Size = UDim2.fromOffset(146, 300)
	leftRail.Position = UDim2.fromOffset(14, topInset + 54)
	leftRail.BackgroundTransparency = 1
	leftRail.ZIndex = 7
	leftRail.Parent = root

	local railLayout = Instance.new("UIListLayout")
	railLayout.Padding = UDim.new(0, 8)
	railLayout.SortOrder = Enum.SortOrder.LayoutOrder
	railLayout.Parent = leftRail

	local activeDrawerName = ""
	local drawerBackdrop: Frame
	local drawerTitle: TextLabel
	local drawerBody: ScrollingFrame
	local refreshDrawerContent: () -> () = function() end

	local function closeDrawer()
		activeDrawerName = ""
		drawerBackdrop.Visible = false
		UiTheme.setModalBlur(false)
	end

	local function openDrawer(name: string)
		activeDrawerName = name
		drawerBackdrop.Visible = true
		UiTheme.setModalBlur(true, 10)
		refreshDrawerContent()
	end

	local function makeNavButton(
		name: string,
		order: number,
		label: string,
		color: Color3,
		onClick: () -> ()
	): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, 44)
		btn.Font = UiTheme.FONT_DISPLAY
		btn.Text = label
		btn.TextColor3 = C.TEXT_WHITE
		btn.TextSize = 15
		btn.ZIndex = 8
		btn.Parent = leftRail
		UiTheme.styleButton(btn, color, nil, 10)
		UiTheme.addTextStroke(btn, 2)
		btn.Activated:Connect(onClick)
		return btn
	end

	local garageBtn = makeNavButton("GarageButton", 1, "GARAGE", C.BLUE, function()
		closeDrawer()
		callbacks.onOpenShop()
	end)

	local garageDot = Instance.new("TextLabel")
	garageDot.Name = "UpgradeDot"
	garageDot.Size = UDim2.fromOffset(22, 22)
	garageDot.AnchorPoint = Vector2.new(0.5, 0.5)
	garageDot.Position = UDim2.new(1, -4, 0, 4)
	garageDot.BackgroundColor3 = C.CRIMSON
	garageDot.Font = UiTheme.FONT_DISPLAY
	garageDot.Text = "!"
	garageDot.TextColor3 = C.TEXT_WHITE
	garageDot.TextSize = 14
	garageDot.Visible = false
	garageDot.ZIndex = 10
	garageDot.Parent = garageBtn
	UiTheme.addCorner(garageDot, 11)
	UiTheme.addStroke(garageDot, C.GOLD, 1.5)

	makeNavButton("ShopDrawerButton", 2, "SHOP & CODES", C.PURPLE, function()
		openDrawer("shop")
	end)
	makeNavButton("ContractsDrawerButton", 3, "CONTRACTS", C.ORANGE, function()
		openDrawer("contracts")
	end)
	makeNavButton("RacesDrawerButton", 4, "RACES (FFA/2v2)", C.CRIMSON, function()
		openDrawer("races")
	end)
	makeNavButton("SpectateDrawerButton", 5, "SPECTATE", C.CYAN_DARK, function()
		openDrawer("spectate")
	end)

	-- Pulsing One-Time Starter Pack Hub HUD badge offered after Run 3-4 (Row 52)
	local starterPackBtn = Instance.new("TextButton")
	starterPackBtn.Name = "StarterPackBadge"
	starterPackBtn.LayoutOrder = 6
	starterPackBtn.Size = UDim2.new(1, 0, 0, 46)
	starterPackBtn.Font = UiTheme.FONT_DISPLAY
	starterPackBtn.Text =
		string.format("STARTER PACK\n%d R$", balance.MONETIZATION.prod_starter_pack.priceRobux)
	starterPackBtn.TextColor3 = C.GOLD
	starterPackBtn.TextSize = 12
	starterPackBtn.Visible = false
	starterPackBtn.ZIndex = 8
	starterPackBtn.Parent = leftRail
	UiTheme.styleButton(starterPackBtn, C.PURPLE_DARK, C.GOLD, 10)
	UiTheme.addTextStroke(starterPackBtn, 2)
	starterPackBtn.Activated:Connect(function()
		UiTheme.promptMonetizationItem("prod_starter_pack", callbacks.onNotice)
	end)
	TweenService:Create(
		starterPackBtn,
		TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ BackgroundColor3 = C.PURPLE }
	):Play()

	------------------------------------------------------------------------
	-- BOTTOM-RIGHT CORNER CLUSTER: LAUNCH! + DAILY COURSE + 2x FRENZY + CONDEMN (Rows 6, 17)
	------------------------------------------------------------------------
	local bottomRight = Instance.new("Frame")
	bottomRight.Name = "LaunchCluster"
	bottomRight.Size = UDim2.fromOffset(330, 148)
	bottomRight.AnchorPoint = Vector2.new(1, 1)
	bottomRight.Position = UDim2.new(1, -16, 1, -16)
	bottomRight.BackgroundTransparency = 1
	bottomRight.ZIndex = 7
	bottomRight.Parent = root

	local topActionRow = Instance.new("Frame")
	topActionRow.Size = UDim2.new(1, 0, 0, 48)
	topActionRow.BackgroundTransparency = 1
	topActionRow.ZIndex = 7
	topActionRow.Parent = bottomRight

	local cotdBtn = Instance.new("TextButton")
	cotdBtn.Name = "FlyCotDButton"
	cotdBtn.Size = UDim2.fromScale(0.56, 1)
	cotdBtn.Font = UiTheme.FONT_DISPLAY
	cotdBtn.Text = "DAILY COURSE"
	cotdBtn.TextColor3 = C.TEXT_WHITE
	cotdBtn.TextSize = 15
	cotdBtn.ZIndex = 8
	cotdBtn.Parent = topActionRow
	UiTheme.styleButton(cotdBtn, C.ORANGE, Color3.fromRGB(255, 224, 180), 12)
	UiTheme.addTextStroke(cotdBtn, 2)
	cotdBtn.Activated:Connect(function()
		closeDrawer()
		callbacks.onLaunchCotD()
	end)

	local condemnBtn = Instance.new("TextButton")
	condemnBtn.Name = "CondemnButton"
	condemnBtn.Size = UDim2.fromScale(0.41, 1)
	condemnBtn.Position = UDim2.fromScale(0.59, 0)
	condemnBtn.Font = UiTheme.FONT_DISPLAY
	condemnBtn.Text = "CONDEMN"
	condemnBtn.TextColor3 = C.GOLD
	condemnBtn.TextSize = 14
	condemnBtn.ZIndex = 8
	condemnBtn.Parent = topActionRow
	UiTheme.styleButton(condemnBtn, C.CARD_ROW, C.GOLD, 12)
	condemnBtn.Activated:Connect(function()
		openDrawer("condemn")
	end)

	local mainLaunchRow = Instance.new("Frame")
	mainLaunchRow.Size = UDim2.new(1, 0, 0, 90)
	mainLaunchRow.Position = UDim2.fromOffset(0, 56)
	mainLaunchRow.BackgroundTransparency = 1
	mainLaunchRow.ZIndex = 7
	mainLaunchRow.Parent = bottomRight

	local launchBtn = Instance.new("TextButton")
	launchBtn.Name = "LaunchButton"
	launchBtn.Size = UDim2.fromScale(0.60, 1)
	launchBtn.Text = ""
	launchBtn.ClipsDescendants = true
	launchBtn.ZIndex = 8
	launchBtn.Parent = mainLaunchRow
	UiTheme.styleButton(launchBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 16)

	local launchTitle = Instance.new("TextLabel")
	launchTitle.Size = UDim2.new(1, -16, 0.72, 0)
	launchTitle.Position = UDim2.new(0, 8, 0.14, 0)
	launchTitle.BackgroundTransparency = 1
	launchTitle.Font = UiTheme.FONT_ARCADE
	launchTitle.Text = "LAUNCH!"
	launchTitle.TextColor3 = C.TEXT_WHITE
	launchTitle.TextSize = 32
	launchTitle.TextScaled = true
	launchTitle.ZIndex = 9
	launchTitle.Parent = launchBtn
	UiTheme.addTextStroke(launchTitle, 3)

	launchBtn.Activated:Connect(function()
		closeDrawer()
		callbacks.onLaunchNormal()
	end)

	local frenzyBtn = Instance.new("TextButton")
	frenzyBtn.Name = "FrenzyButton"
	frenzyBtn.Size = UDim2.fromScale(0.37, 1)
	frenzyBtn.Position = UDim2.fromScale(0.63, 0)
	frenzyBtn.Text = ""
	frenzyBtn.ClipsDescendants = true
	frenzyBtn.ZIndex = 8
	frenzyBtn.Parent = mainLaunchRow
	UiTheme.styleButton(frenzyBtn, C.PURPLE, Color3.fromRGB(224, 184, 255), 14)

	local frenzyTitle = Instance.new("TextLabel")
	frenzyTitle.Size = UDim2.new(1, -12, 0.50, 0)
	frenzyTitle.Position = UDim2.fromOffset(6, 6)
	frenzyTitle.BackgroundTransparency = 1
	frenzyTitle.Font = UiTheme.FONT_DISPLAY
	frenzyTitle.Text = "2x SERVER\nFRENZY 15m"
	frenzyTitle.TextColor3 = C.TEXT_WHITE
	frenzyTitle.TextSize = 12
	frenzyTitle.TextScaled = true
	frenzyTitle.ZIndex = 9
	frenzyTitle.Parent = frenzyBtn
	UiTheme.addTextStroke(frenzyTitle, 2)

	local frenzyPrice = Instance.new("TextLabel")
	frenzyPrice.Size = UDim2.new(1, -14, 0.34, 0)
	frenzyPrice.Position = UDim2.new(0, 7, 0.60, 0)
	frenzyPrice.BackgroundTransparency = 1
	frenzyPrice.Font = UiTheme.FONT_DISPLAY
	frenzyPrice.Text = string.format("%d R$", balance.MONETIZATION.prod_server_frenzy.priceRobux)
	frenzyPrice.TextColor3 = C.GOLD
	frenzyPrice.TextSize = 15
	frenzyPrice.TextScaled = true
	frenzyPrice.ZIndex = 9
	frenzyPrice.Parent = frenzyBtn
	UiTheme.addTextStroke(frenzyPrice, 2)

	frenzyBtn.Activated:Connect(function()
		UiTheme.promptMonetizationItem("prod_server_frenzy", callbacks.onNotice)
	end)

	------------------------------------------------------------------------
	-- SLIDE-OVER MODAL DRAWER (Shop/Codes/Daily, Contracts, Races, Spectate)
	------------------------------------------------------------------------
	drawerBackdrop = Instance.new("Frame")
	drawerBackdrop.Name = "HubDrawerBackdrop"
	drawerBackdrop.Size = UDim2.fromScale(1, 1)
	drawerBackdrop.BackgroundColor3 = C.BG_DARK
	drawerBackdrop.BackgroundTransparency = 0.40
	drawerBackdrop.Visible = false
	drawerBackdrop.ZIndex = 16
	drawerBackdrop.Parent = root

	local drawerCard = Instance.new("Frame")
	drawerCard.Name = "HubDrawerCard"
	drawerCard.Size = UDim2.fromScale(0.74, 0.78)
	drawerCard.AnchorPoint = Vector2.new(0.5, 0.5)
	drawerCard.Position = UDim2.new(0.5, 0, 0.5, math.floor(topInset * 0.35))
	drawerCard.BackgroundColor3 = C.PANEL_NAVY
	drawerCard.ZIndex = 17
	drawerCard.Parent = drawerBackdrop
	UiTheme.styleCard(drawerCard, C.CYAN, 16, 2.5)

	local dConstraint = Instance.new("UISizeConstraint")
	dConstraint.MaxSize = Vector2.new(720, 500)
	dConstraint.MinSize = Vector2.new(340, 260)
	dConstraint.Parent = drawerCard

	drawerTitle = Instance.new("TextLabel")
	drawerTitle.Size = UDim2.new(1, -110, 0, 42)
	drawerTitle.Position = UDim2.fromOffset(16, 10)
	drawerTitle.BackgroundTransparency = 1
	drawerTitle.Font = UiTheme.FONT_ARCADE
	drawerTitle.Text = "HUB"
	drawerTitle.TextColor3 = C.GOLD
	drawerTitle.TextSize = 22
	drawerTitle.TextXAlignment = Enum.TextXAlignment.Left
	drawerTitle.ZIndex = 18
	drawerTitle.Parent = drawerCard
	UiTheme.addTextStroke(drawerTitle, 2)

	local closeDrawerBtn = Instance.new("TextButton")
	closeDrawerBtn.Name = "CloseDrawerButton"
	closeDrawerBtn.Size = UDim2.fromOffset(84, 34)
	closeDrawerBtn.Position = UDim2.new(1, -96, 0, 14)
	closeDrawerBtn.Font = UiTheme.FONT_DISPLAY
	closeDrawerBtn.Text = "CLOSE"
	closeDrawerBtn.TextColor3 = C.TEXT_WHITE
	closeDrawerBtn.TextSize = 14
	closeDrawerBtn.ZIndex = 18
	closeDrawerBtn.Parent = drawerCard
	UiTheme.styleButton(closeDrawerBtn, C.CRIMSON, Color3.fromRGB(255, 168, 175), 8)
	closeDrawerBtn.Activated:Connect(closeDrawer)

	drawerBody = Instance.new("ScrollingFrame")
	drawerBody.Name = "DrawerBody"
	drawerBody.Size = UDim2.new(1, -28, 1, -68)
	drawerBody.Position = UDim2.fromOffset(14, 56)
	drawerBody.BackgroundTransparency = 1
	drawerBody.BorderSizePixel = 0
	drawerBody.ScrollBarThickness = 5
	drawerBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	drawerBody.CanvasSize = UDim2.fromOffset(0, 0)
	drawerBody.ClipsDescendants = true
	drawerBody.ZIndex = 18
	drawerBody.Parent = drawerCard

	local dList = Instance.new("UIListLayout")
	dList.Padding = UDim.new(0, 10)
	dList.SortOrder = Enum.SortOrder.LayoutOrder
	dList.Parent = drawerBody
	UiTheme.addPadding(drawerBody, 4, 6, 12, 6)

	local lastState: { [string]: any } = {}

	refreshDrawerContent = function()
		for _, child in drawerBody:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local profile = if type(lastState.profile) == "table" then lastState.profile else {}

		if activeDrawerName == "contracts" then
			drawerTitle.Text = "DEMOLITION CONTRACTS & DAILY COURSE"
			local active = if type(profile.ActiveContracts) == "table"
				then profile.ActiveContracts
				else {}
			for idx, c in active do
				if type(c) == "table" then
					local row = Instance.new("Frame")
					row.LayoutOrder = idx
					row.Size = UDim2.new(1, 0, 0, 74)
					row.BackgroundColor3 = C.CARD_DARK
					row.ZIndex = 19
					row.Parent = drawerBody
					UiTheme.styleCard(row, C.BORDER_SUBTLE, 10, 1.5)

					local title = Instance.new("TextLabel")
					title.Size = UDim2.new(0.72, -10, 0, 24)
					title.Position = UDim2.fromOffset(12, 8)
					title.BackgroundTransparency = 1
					title.Font = UiTheme.FONT_DISPLAY
					title.Text = tostring(c.title or "Contract")
					title.TextColor3 = C.TEXT_WHITE
					title.TextSize = 15
					title.TextXAlignment = Enum.TextXAlignment.Left
					title.ZIndex = 20
					title.Parent = row

					local reward = Instance.new("TextLabel")
					reward.Size = UDim2.new(0.28, -12, 0, 24)
					reward.Position = UDim2.new(0.72, 0, 0, 8)
					reward.BackgroundTransparency = 1
					reward.Font = UiTheme.FONT_DISPLAY
					reward.Text = string.format(
						"+%s R",
						UiTheme.formatNumber((c.rewardRubble :: number?) or 0)
					)
					reward.TextColor3 = C.GREEN
					reward.TextSize = 15
					reward.TextXAlignment = Enum.TextXAlignment.Right
					reward.ZIndex = 20
					reward.Parent = row

					local prog = math.max(0, (c.progress :: number?) or 0)
					local target = math.max(1, (c.target :: number?) or 1)
					local barBg = Instance.new("Frame")
					barBg.Size = UDim2.new(1, -24, 0, 12)
					barBg.Position = UDim2.fromOffset(12, 38)
					barBg.BackgroundColor3 = C.CARD_ROW
					barBg.ClipsDescendants = true
					barBg.ZIndex = 20
					barBg.Parent = row
					UiTheme.addCorner(barBg, 6)

					local fill = Instance.new("Frame")
					fill.Size = UDim2.fromScale(math.clamp(prog / target, 0, 1), 1)
					fill.BackgroundColor3 = C.GOLD
					fill.BorderSizePixel = 0
					fill.ZIndex = 21
					fill.Parent = barBg
					UiTheme.addCorner(fill, 6)

					local progLbl = Instance.new("TextLabel")
					progLbl.Size = UDim2.new(1, -24, 0, 16)
					progLbl.Position = UDim2.fromOffset(12, 53)
					progLbl.BackgroundTransparency = 1
					progLbl.Font = UiTheme.FONT_BOLD
					progLbl.Text = string.format("%d / %d", math.floor(prog), math.floor(target))
					progLbl.TextColor3 = C.TEXT_MUTED
					progLbl.TextSize = 11
					progLbl.TextXAlignment = Enum.TextXAlignment.Left
					progLbl.ZIndex = 20
					progLbl.Parent = row
				end
			end
		elseif activeDrawerName == "shop" then
			drawerTitle.Text = "COSMETIC SHOP • " .. formatDailyCountdown()

			-- Daily Reward Streak + Redeem Code row (Row 25)
			local perksRow = Instance.new("Frame")
			perksRow.LayoutOrder = 1
			perksRow.Size = UDim2.new(1, 0, 0, 52)
			perksRow.BackgroundTransparency = 1
			perksRow.ZIndex = 19
			perksRow.Parent = drawerBody

			local codeInput = Instance.new("TextBox")
			codeInput.Name = "RedeemCodeInput"
			codeInput.Size = UDim2.fromScale(0.42, 1)
			codeInput.BackgroundColor3 = C.CARD_DARK
			codeInput.Font = UiTheme.FONT_BOLD
			codeInput.PlaceholderText = "ENTER CODE (e.g. LAUNCH)"
			codeInput.Text = ""
			codeInput.TextColor3 = C.TEXT_WHITE
			codeInput.TextSize = 13
			codeInput.ZIndex = 20
			codeInput.Parent = perksRow
			UiTheme.addCorner(codeInput, 10)
			UiTheme.addStroke(codeInput, C.BORDER_SUBTLE, 1.5)

			local redeemBtn = Instance.new("TextButton")
			redeemBtn.Name = "RedeemCodeButton"
			redeemBtn.Size = UDim2.new(0.24, -6, 1, 0)
			redeemBtn.Position = UDim2.fromScale(0.43, 0)
			redeemBtn.Font = UiTheme.FONT_DISPLAY
			redeemBtn.Text = "REDEEM"
			redeemBtn.TextColor3 = C.TEXT_WHITE
			redeemBtn.TextSize = 14
			redeemBtn.ZIndex = 20
			redeemBtn.Parent = perksRow
			UiTheme.styleButton(redeemBtn, C.GREEN, nil, 10)
			redeemBtn.Activated:Connect(function()
				local code = string.upper((string.gsub(codeInput.Text, "%s+", "")))
				if code ~= "" and callbacks.onRedeemCode ~= nil then
					callbacks.onRedeemCode(code)
					codeInput.Text = ""
				else
					callbacks.onNotice("Enter a valid promo code!")
				end
			end)

			local dailyBtn = Instance.new("TextButton")
			dailyBtn.Name = "DailyRewardButton"
			dailyBtn.Size = UDim2.fromScale(0.32, 1)
			dailyBtn.Position = UDim2.fromScale(0.68, 0)
			dailyBtn.Font = UiTheme.FONT_DISPLAY
			dailyBtn.Text = "DAILY REWARD"
			dailyBtn.TextColor3 = C.TEXT_DARK
			dailyBtn.TextSize = 14
			dailyBtn.ZIndex = 20
			dailyBtn.Parent = perksRow
			UiTheme.styleButton(dailyBtn, C.GOLD, Color3.fromRGB(255, 242, 172), 10)
			dailyBtn.Activated:Connect(function()
				local today = os.date("!%Y-%m-%d")
				if dailyRewardClaimedDate == today then
					callbacks.onNotice("Daily Reward already claimed today! Come back tomorrow.")
				else
					dailyRewardClaimedDate = today
					callbacks.onNotice(
						"Daily Streak Reward claimed! Keep flying daily for bonus Rubble!"
					)
				end
			end)

			-- Daily Rotating Cosmetic Pedestals (4 items)
			local pedestals = if type(lastState.featuredPedestals) == "table"
				then lastState.featuredPedestals
				else {}
			for idx, item in pedestals do
				if idx <= 4 and type(item) == "table" then
					local slotKey = tostring(item.cosmeticSlot or "skin")
					local vis = SLOT_VISUALS[slotKey] or SLOT_VISUALS.skin

					local card = Instance.new("Frame")
					card.LayoutOrder = idx + 1
					card.Size = UDim2.new(1, 0, 0, 74)
					card.BackgroundColor3 = C.CARD_DARK
					card.ZIndex = 19
					card.Parent = drawerBody
					UiTheme.styleCard(card, vis.border, 12, 1.5)

					-- Live 3D ViewportFrame preview on each Cosmetic Pedestal (Row 45 — zero 2D circles!)
					local pedVP = Instance.new("ViewportFrame")
					pedVP.Name = "Pedestal3DPreview"
					pedVP.Size = UDim2.fromOffset(58, 58)
					pedVP.Position = UDim2.fromOffset(8, 8)
					pedVP.BackgroundColor3 = C.BG_DARK
					pedVP.ZIndex = 20
					pedVP.Parent = card
					UiTheme.addCorner(pedVP, 10)
					UiTheme.addStroke(pedVP, vis.border, 1.5)

					local pWorld = Instance.new("WorldModel")
					pWorld.Parent = pedVP
					local pCam = Instance.new("Camera")
					pCam.CFrame = CFrame.lookAt(Vector3.new(0, 1.0, 7.5), Vector3.new(0, 0, 0))
					pCam.Parent = pedVP
					pedVP.CurrentCamera = pCam

					local prop = Instance.new("Part")
					prop.Anchored = true
					prop.Size = Vector3.new(1.8, 3.8, 1.8)
					prop.CFrame = CFrame.Angles(math.rad(15), math.rad(35), 0)
					prop.Color = vis.color
					prop.Material = Enum.Material.Metal
					prop.Parent = pWorld

					local nameLbl = Instance.new("TextLabel")
					nameLbl.Size = UDim2.new(0.46, -10, 0, 26)
					nameLbl.Position = UDim2.fromOffset(74, 10)
					nameLbl.BackgroundTransparency = 1
					nameLbl.Font = UiTheme.FONT_DISPLAY
					nameLbl.Text = string.upper(tostring(item.name or "COSMETIC"))
					nameLbl.TextColor3 = C.TEXT_WHITE
					nameLbl.TextSize = 15
					nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
					nameLbl.TextXAlignment = Enum.TextXAlignment.Left
					nameLbl.ZIndex = 20
					nameLbl.Parent = card

					local slotLbl = Instance.new("TextLabel")
					slotLbl.Size = UDim2.new(0.46, -10, 0, 18)
					slotLbl.Position = UDim2.fromOffset(74, 38)
					slotLbl.BackgroundTransparency = 1
					slotLbl.Font = UiTheme.FONT_BOLD
					slotLbl.Text = vis.label
					slotLbl.TextColor3 = C.TEXT_MUTED
					slotLbl.TextSize = 11
					slotLbl.TextTruncate = Enum.TextTruncate.AtEnd
					slotLbl.TextXAlignment = Enum.TextXAlignment.Left
					slotLbl.ZIndex = 20
					slotLbl.Parent = card

					local previewBtn = Instance.new("TextButton")
					previewBtn.Name = "PreviewCosmetic"
					previewBtn.Size = UDim2.new(0.18, -6, 0, 44)
					previewBtn.Position = UDim2.new(0.56, 0, 0.5, -22)
					previewBtn.Font = UiTheme.FONT_DISPLAY
					previewBtn.Text = "PREVIEW"
					previewBtn.TextColor3 = C.TEXT_WHITE
					previewBtn.TextSize = 12
					previewBtn.ZIndex = 20
					previewBtn.Parent = card
					UiTheme.styleButton(previewBtn, C.CYAN_DARK, C.CYAN, 8)
					local itemName = tostring(item.name or "Cosmetic")
					previewBtn.Activated:Connect(function()
						callbacks.onNotice(
							string.format("3D Preview: %s (%s)", itemName, vis.label)
						)
					end)

					local buyBtn = Instance.new("TextButton")
					buyBtn.Size = UDim2.new(0.24, -10, 0, 44)
					buyBtn.Position = UDim2.new(0.75, 0, 0.5, -22)
					buyBtn.Font = UiTheme.FONT_DISPLAY
					buyBtn.Text =
						string.format("%d R$", math.floor((item.priceRobux :: number?) or 49))
					buyBtn.TextColor3 = C.TEXT_WHITE
					buyBtn.TextSize = 15
					buyBtn.ZIndex = 20
					buyBtn.Parent = card
					UiTheme.styleButton(buyBtn, C.PURPLE, Color3.fromRGB(224, 184, 255), 10)
					local itemId = tostring(item.id or "")
					buyBtn.Activated:Connect(function()
						UiTheme.promptMonetizationItem(itemId, callbacks.onNotice)
					end)
				end
			end
		elseif activeDrawerName == "condemn" then
			-- Dedicated CONDEMN! prestige confirmation modal (Rows 14, 48)
			drawerTitle.Text = "CONDEMN! — PRESTIGE CONFIRMATION"
			local curLvl = math.floor((profile.CondemnLevel :: number?) or 0)
			local curMult = if type(profile.CondemnMultiplier) == "number"
				then profile.CondemnMultiplier
				else 1.0
			local nextMult = curMult + 0.25
			local canDo = lastState.canCondemn == true

			-- Live 3D Condemn Aura Preview ViewportFrame (Row 48)
			local auraVP = Instance.new("ViewportFrame")
			auraVP.Name = "CondemnAuraPreview"
			auraVP.LayoutOrder = 1
			auraVP.Size = UDim2.new(1, 0, 0, 130)
			auraVP.BackgroundColor3 = C.CARD_DARK
			auraVP.ZIndex = 19
			auraVP.Parent = drawerBody
			UiTheme.addCorner(auraVP, 12)
			UiTheme.addStroke(auraVP, C.GOLD, 2)

			local aWorld = Instance.new("WorldModel")
			aWorld.Parent = auraVP
			local aCam = Instance.new("Camera")
			aCam.CFrame = CFrame.lookAt(Vector3.new(0, 1.5, 11), Vector3.new(0, 0, 0))
			aCam.Parent = auraVP
			auraVP.CurrentCamera = aCam

			local body = Instance.new("Part")
			body.Anchored = true
			body.Size = Vector3.new(2.2, 6.5, 2.2)
			body.Color = C.GOLD
			body.Material = Enum.Material.Metal
			body.Parent = aWorld

			local ring = Instance.new("Part")
			ring.Anchored = true
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = Vector3.new(0.25, 5.8, 5.8)
			ring.CFrame = CFrame.new(0, -3.4, 0) * CFrame.Angles(0, 0, math.rad(90))
			ring.Color = C.GOLD
			ring.Material = Enum.Material.Neon
			ring.Parent = aWorld

			local infoLbl = Instance.new("TextLabel")
			infoLbl.LayoutOrder = 2
			infoLbl.Size = UDim2.new(1, 0, 0, 118)
			infoLbl.BackgroundColor3 = C.CARD_DARK
			infoLbl.Font = UiTheme.FONT_BOLD
			infoLbl.Text = string.format(
				"PERMANENT BONUS: +25%% Rubble Multiplier (%.2fx → %.2fx, Lv %d → %d)\n"
					.. "RESETS: Current Rubble & 4-Track Upgrade Levels\n"
					.. "KEPT FOREVER: Cosmetics, Build Loadouts, Contracts, Records & Condemn Aura",
				curMult,
				nextMult,
				curLvl,
				curLvl + 1
			)
			infoLbl.TextColor3 = C.TEXT_WHITE
			infoLbl.TextSize = 13
			infoLbl.TextWrapped = true
			infoLbl.ZIndex = 19
			infoLbl.Parent = drawerBody
			UiTheme.addCorner(infoLbl, 10)
			UiTheme.addPadding(infoLbl, 10, 12, 10, 12)

			local confirmBtn = Instance.new("TextButton")
			confirmBtn.Name = "ConfirmCondemnButton"
			confirmBtn.LayoutOrder = 3
			confirmBtn.Size = UDim2.new(1, 0, 0, 54)
			confirmBtn.Font = UiTheme.FONT_ARCADE
			confirmBtn.Text = if canDo
				then "CONFIRM CONDEMN! (+25% PERMANENT)"
				else "DEAL MORE LIFETIME DAMAGE TO UNLOCK"
			confirmBtn.TextColor3 = if canDo then C.TEXT_DARK else C.TEXT_MUTED
			confirmBtn.TextSize = 18
			confirmBtn.ZIndex = 19
			confirmBtn.Parent = drawerBody
			UiTheme.styleButton(confirmBtn, if canDo then C.GOLD else C.CARD_ROW, C.GOLD, 12)
			confirmBtn.Activated:Connect(function()
				closeDrawer()
				callbacks.onCondemn()
			end)
		elseif activeDrawerName == "races" then
			drawerTitle.Text = "SHARED-COURSE MULTIPLAYER RACES"

			-- Build Mode Toggle (Equalized Loaner default vs Open Builds — Row 26)
			local modeBtn = Instance.new("TextButton")
			modeBtn.Name = "RaceBuildModeToggle"
			modeBtn.LayoutOrder = 1
			modeBtn.Size = UDim2.new(1, 0, 0, 44)
			modeBtn.Font = UiTheme.FONT_DISPLAY
			modeBtn.Text = if raceOpenBuilds
				then "BUILD MODE: OPEN BUILDS (Your Upgraded Rocket)"
				else "BUILD MODE: EQUALIZED LOANERS (Fair Quick-Match)"
			modeBtn.TextColor3 = C.TEXT_WHITE
			modeBtn.TextSize = 14
			modeBtn.ZIndex = 19
			modeBtn.Parent = drawerBody
			UiTheme.styleButton(modeBtn, if raceOpenBuilds then C.ORANGE else C.CYAN_DARK, nil, 10)
			modeBtn.Activated:Connect(function()
				raceOpenBuilds = not raceOpenBuilds
				refreshDrawerContent()
			end)

			local ffaBtn = Instance.new("TextButton")
			ffaBtn.Name = "QueueFFAButton"
			ffaBtn.LayoutOrder = 2
			ffaBtn.Size = UDim2.new(1, 0, 0, 62)
			ffaBtn.Font = UiTheme.FONT_ARCADE
			ffaBtn.Text = "QUEUE FREE-FOR-ALL (2-6 RACERS)"
			ffaBtn.TextColor3 = C.TEXT_WHITE
			ffaBtn.TextSize = 20
			ffaBtn.ZIndex = 19
			ffaBtn.Parent = drawerBody
			UiTheme.styleButton(ffaBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 12)
			UiTheme.addTextStroke(ffaBtn, 2.5)
			ffaBtn.Activated:Connect(function()
				closeDrawer()
				if callbacks.onQueueRace ~= nil then
					callbacks.onQueueRace("ffa", raceOpenBuilds)
				end
			end)

			local teamBtn = Instance.new("TextButton")
			teamBtn.Name = "Queue2v2Button"
			teamBtn.LayoutOrder = 3
			teamBtn.Size = UDim2.new(1, 0, 0, 62)
			teamBtn.Font = UiTheme.FONT_ARCADE
			teamBtn.Text = "QUEUE 2v2 TEAM DEMOLITION"
			teamBtn.TextColor3 = C.TEXT_WHITE
			teamBtn.TextSize = 20
			teamBtn.ZIndex = 19
			teamBtn.Parent = drawerBody
			UiTheme.styleButton(teamBtn, C.CRIMSON, Color3.fromRGB(255, 168, 175), 12)
			UiTheme.addTextStroke(teamBtn, 2.5)
			teamBtn.Activated:Connect(function()
				closeDrawer()
				if callbacks.onQueueRace ~= nil then
					callbacks.onQueueRace("team_2v2", raceOpenBuilds)
				end
			end)

			local rulesLbl = Instance.new("TextLabel")
			rulesLbl.LayoutOrder = 4
			rulesLbl.Size = UDim2.new(1, 0, 0, 56)
			rulesLbl.BackgroundTransparency = 1
			rulesLbl.Font = UiTheme.FONT_BOLD
			rulesLbl.Text =
				"First-Hit Shared Destruction Claim • Per-Player Instanced Pickups (Zero Starvation)\nNon-Colliding Racers • Emergency Refuel Disabled • Placement Bonus Rubble!"
			rulesLbl.TextColor3 = C.TEXT_MUTED
			rulesLbl.TextSize = 12
			rulesLbl.TextWrapped = true
			rulesLbl.ZIndex = 19
			rulesLbl.Parent = drawerBody
		elseif activeDrawerName == "spectate" then
			drawerTitle.Text = "LIVE FLYERS — 1-TAP SPECTATE"
			if #latestFlyers == 0 then
				local empty = Instance.new("TextLabel")
				empty.Size = UDim2.new(1, 0, 0, 64)
				empty.BackgroundTransparency = 1
				empty.Font = UiTheme.FONT_BOLD
				empty.Text = "No flyers airborne yet. Tap LAUNCH! to lead the canyon!"
				empty.TextColor3 = C.TEXT_MUTED
				empty.TextSize = 14
				empty.ZIndex = 19
				empty.Parent = drawerBody
			else
				for idx, flyer in latestFlyers do
					local row = Instance.new("Frame")
					row.LayoutOrder = idx
					row.Size = UDim2.new(1, 0, 0, 64)
					row.BackgroundColor3 = C.CARD_DARK
					row.ZIndex = 19
					row.Parent = drawerBody
					UiTheme.styleCard(row, C.CYAN, 10, 1.5)

					local nameLbl = Instance.new("TextLabel")
					nameLbl.Size = UDim2.new(0.62, -14, 0, 24)
					nameLbl.Position = UDim2.fromOffset(12, 8)
					nameLbl.BackgroundTransparency = 1
					nameLbl.Font = UiTheme.FONT_DISPLAY
					nameLbl.Text = tostring(flyer.name or "Flyer")
					nameLbl.TextColor3 = C.TEXT_WHITE
					nameLbl.TextSize = 16
					nameLbl.TextXAlignment = Enum.TextXAlignment.Left
					nameLbl.ZIndex = 20
					nameLbl.Parent = row

					local metaLbl = Instance.new("TextLabel")
					metaLbl.Size = UDim2.new(0.62, -14, 0, 18)
					metaLbl.Position = UDim2.fromOffset(12, 34)
					metaLbl.BackgroundTransparency = 1
					metaLbl.Font = UiTheme.FONT_BOLD
					metaLbl.Text = string.format(
						"%sm  •  %dx Chain",
						UiTheme.formatNumber((flyer.distance :: number?) or 0),
						math.max(1, math.floor((flyer.chainMultiplier :: number?) or 1))
					)
					metaLbl.TextColor3 = C.TEXT_MUTED
					metaLbl.TextSize = 12
					metaLbl.TextXAlignment = Enum.TextXAlignment.Left
					metaLbl.ZIndex = 20
					metaLbl.Parent = row

					local specBtn = Instance.new("TextButton")
					specBtn.Size = UDim2.new(0.32, -10, 0, 42)
					specBtn.Position = UDim2.new(0.67, 0, 0.5, -21)
					specBtn.Font = UiTheme.FONT_DISPLAY
					specBtn.Text = "SPECTATE"
					specBtn.TextColor3 = C.TEXT_DARK
					specBtn.TextSize = 14
					specBtn.ZIndex = 20
					specBtn.Parent = row
					UiTheme.styleButton(specBtn, C.CYAN, Color3.fromRGB(190, 246, 255), 8)
					local targetUid = (flyer.userId :: number?) or 0
					specBtn.Activated:Connect(function()
						closeDrawer()
						if targetUid > 0 then
							callbacks.onSpectate(targetUid)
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
			if not visible then
				closeDrawer()
			end
		end,
		openDrawer = openDrawer,
		refresh = function(state: { [string]: any })
			lastState = state
			local profile = if type(state.profile) == "table" then state.profile else {}
			local rubble = if type(profile.Rubble) == "number" then profile.Rubble else 0
			rubblePill.Text = UiTheme.formatNumber(rubble) .. " R"

			-- Co-op Server Demolition Meter (Row 23)
			local coopProg = if type(state.coopDemolitionProgress) == "number"
				then state.coopDemolitionProgress
				else 0
			local coopGoal = math.max(
				1,
				if type(state.coopDemolitionGoal) == "number"
					then state.coopDemolitionGoal
					else 50000
			)
			local frenzyUntil = if type(state.frenzyActiveUntil) == "number"
				then state.frenzyActiveUntil
				else 0
			local remaining = frenzyUntil - os.time()
			if remaining > 0 then
				coopText.Text = string.format(
					"2x SERVER FRENZY ACTIVE! (%dm left)",
					math.max(1, math.ceil(remaining / 60))
				)
				coopBarFill.Size = UDim2.fromScale(1, 1)
				frenzyTitle.Text = "2x FRENZY\nACTIVE!"
				frenzyPrice.Text = string.format("%dm left", math.max(1, math.ceil(remaining / 60)))
			else
				coopText.Text = string.format(
					"SERVER DESTRUCTION: %s / %s → FREE 2x FRENZY!",
					UiTheme.formatNumber(coopProg),
					UiTheme.formatNumber(coopGoal)
				)
				coopBarFill.Size = UDim2.fromScale(math.clamp(coopProg / coopGoal, 0, 1), 1)
				frenzyTitle.Text = "2x SERVER\nFRENZY 15m"
				frenzyPrice.Text =
					string.format("%d R$", balance.MONETIZATION.prod_server_frenzy.priceRobux)
			end

			-- Pulsing Starter Pack badge after Run 3-4 (Row 52)
			local totalRuns = if type(profile.TotalRuns) == "number" then profile.TotalRuns else 0
			local boughtStarter = profile.StarterPackPurchased == true
			starterPackBtn.Visible = (totalRuns >= 3) and not boughtStarter

			garageDot.Visible = state.hasAffordableUpgrade == true
			local canCondemn = state.canCondemn == true
			condemnBtn.BackgroundColor3 = if canCondemn then C.GOLD else C.CARD_ROW
			condemnBtn.TextColor3 = if canCondemn then C.TEXT_DARK else C.TEXT_MUTED
			local condemnLv = math.floor((profile.CondemnLevel :: number?) or 0)
			condemnBtn.Text = if canCondemn
				then "CONDEMN!"
				else string.format("CONDEMN (Lv %d)", condemnLv)

			local flyers = if type(state.activeFlyers) == "table" then state.activeFlyers else {}
			latestFlyers = flyers

			if drawerBackdrop.Visible then
				refreshDrawerContent()
			end
		end,
	}
end

return HubSurface
