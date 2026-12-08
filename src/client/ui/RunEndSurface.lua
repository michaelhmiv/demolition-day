--!strict
--[[
	RunEndSurface — Surface 2/4 upgraded for Fix Pass 1 (#34-#42).

	- Non-overlapping UIListLayout + UIPadding + UISizeConstraint for 20:9 phones (#34).
	- Rolling odometer Rubble count-up animation with tick callback (#36).
	- Biggest-stat highlight badge (PB / Max Chain / Best Structure Hit) (#37).
	- Active Demolition Contract progress bars directly on card (#38).
	- 2x THIS RUN (25 R$) right next to Rubble total on standout runs (#39).
	- 1x EMERGENCY REFUEL (25 R$) 3-second countdown prompt (disabled on CotD) (#40).
	- UPGRADE READY! badge + pulsing red dot on HUB / UPGRADES (#41).
	- Subtle darkened/blurred backdrop keeping smoking wreck visible behind modal (#42).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))

local UiTheme = require(script.Parent.UiTheme)

local RunEndSurface = {}

export type RunEndCallbacks = {
	onFlyAgain: (boolean) -> (),
	onGoHubUpgrades: () -> (),
	onNotice: (string) -> (),
	onOdometerTick: (() -> ())?,
}

export type RunEndHandle = {
	root: Frame,
	show: ({ [string]: any }, { [string]: any }?) -> (),
	showEmergencyRefuel: (boolean, () -> ()) -> (),
	hide: () -> (),
}

local function formatEndReason(reason: any): string
	if reason == "fuel" then
		return "RUN COMPLETE — FUEL EMPTY"
	elseif reason == "integrity" then
		return "RUN COMPLETE — HULL SHATTERED"
	elseif reason == "ground" then
		return "RUN COMPLETE — GROUND IMPACT"
	end
	return "RUN COMPLETE"
end

local function setBackdropBlur(enabled: boolean)
	local existing = Lighting:FindFirstChild("RunEndBlur")
	if enabled then
		local blur: BlurEffect
		if existing ~= nil and existing:IsA("BlurEffect") then
			blur = existing
		else
			blur = Instance.new("BlurEffect")
			blur.Name = "RunEndBlur"
			blur.Parent = Lighting
		end
		blur.Size = 8
		blur.Enabled = true
	elseif existing ~= nil and existing:IsA("BlurEffect") then
		existing.Enabled = false
	end
end

function RunEndSurface.create(parent: Instance, callbacks: RunEndCallbacks): RunEndHandle
	local C = UiTheme.COLORS
	local lastWasCotD = false
	local odometerNonce = 0
	local refuelNonce = 0

	local backdrop = Instance.new("Frame")
	backdrop.Name = "RunEndSurface"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = C.BG_DARK
	backdrop.BackgroundTransparency = 0.44 -- keeps smoking wreck visible behind card (#42)
	backdrop.Visible = false
	backdrop.ZIndex = 10
	backdrop.Parent = parent

	-- 1x EMERGENCY REFUEL (25 R$) 3-second countdown overlay (#40)
	local refuelOverlay = Instance.new("Frame")
	refuelOverlay.Name = "EmergencyRefuelOverlay"
	refuelOverlay.Size = UDim2.fromOffset(360, 178)
	refuelOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	refuelOverlay.Position = UDim2.fromScale(0.5, 0.5)
	refuelOverlay.BackgroundColor3 = C.PANEL_NAVY
	refuelOverlay.Visible = false
	refuelOverlay.ZIndex = 24
	refuelOverlay.Parent = backdrop
	UiTheme.addCorner(refuelOverlay, 16)
	UiTheme.addStroke(refuelOverlay, C.ORANGE, 2.5)

	local refuelTitle = Instance.new("TextLabel")
	refuelTitle.Size = UDim2.new(1, -24, 0, 28)
	refuelTitle.Position = UDim2.fromOffset(12, 12)
	refuelTitle.BackgroundTransparency = 1
	refuelTitle.Font = UiTheme.FONT_BOLD
	refuelTitle.Text = "1x EMERGENCY REFUEL?"
	refuelTitle.TextColor3 = C.ORANGE
	refuelTitle.TextSize = 20
	refuelTitle.ZIndex = 25
	refuelTitle.Parent = refuelOverlay

	local refuelSub = Instance.new("TextLabel")
	refuelSub.Size = UDim2.new(1, -24, 0, 18)
	refuelSub.Position = UDim2.fromOffset(12, 42)
	refuelSub.BackgroundTransparency = 1
	refuelSub.Font = UiTheme.FONT_MEDIUM
	refuelSub.Text = "Restore +55% Fuel & +50% Hull (Non-qualifying)"
	refuelSub.TextColor3 = C.TEXT_MUTED
	refuelSub.TextSize = 12
	refuelSub.ZIndex = 25
	refuelSub.Parent = refuelOverlay

	local refuelBarBg = Instance.new("Frame")
	refuelBarBg.Size = UDim2.new(1, -32, 0, 10)
	refuelBarBg.Position = UDim2.fromOffset(16, 68)
	refuelBarBg.BackgroundColor3 = C.BG_DARK
	refuelBarBg.ClipsDescendants = true
	refuelBarBg.ZIndex = 25
	refuelBarBg.Parent = refuelOverlay
	UiTheme.addCorner(refuelBarBg, 5)

	local refuelBarFill = Instance.new("Frame")
	refuelBarFill.Size = UDim2.fromScale(1, 1)
	refuelBarFill.BackgroundColor3 = C.ORANGE
	refuelBarFill.BorderSizePixel = 0
	refuelBarFill.ZIndex = 26
	refuelBarFill.Parent = refuelBarBg
	UiTheme.addCorner(refuelBarFill, 5)

	local refuelBuyBtn = Instance.new("TextButton")
	refuelBuyBtn.Name = "BuyRefuelButton"
	refuelBuyBtn.Size = UDim2.new(0.62, -18, 0, 52)
	refuelBuyBtn.Position = UDim2.fromOffset(16, 96)
	refuelBuyBtn.BackgroundColor3 = C.ORANGE
	refuelBuyBtn.Font = UiTheme.FONT_BOLD
	refuelBuyBtn.Text = "REFUEL NOW — 25 R$"
	refuelBuyBtn.TextColor3 = C.TEXT_WHITE
	refuelBuyBtn.TextSize = 15
	refuelBuyBtn.ZIndex = 25
	refuelBuyBtn.Parent = refuelOverlay
	UiTheme.addCorner(refuelBuyBtn, 12)
	refuelBuyBtn.MouseButton1Click:Connect(function()
		UiTheme.promptMonetizationItem("prod_emergency_refuel", callbacks.onNotice)
	end)

	local refuelSkipBtn = Instance.new("TextButton")
	refuelSkipBtn.Name = "SkipRefuelButton"
	refuelSkipBtn.Size = UDim2.new(0.34, -10, 0, 52)
	refuelSkipBtn.Position = UDim2.new(0.64, 0, 0, 96)
	refuelSkipBtn.BackgroundColor3 = C.CARD_ROW
	refuelSkipBtn.Font = UiTheme.FONT_BOLD
	refuelSkipBtn.Text = "SKIP (3s)"
	refuelSkipBtn.TextColor3 = C.TEXT_MUTED
	refuelSkipBtn.TextSize = 14
	refuelSkipBtn.ZIndex = 25
	refuelSkipBtn.Parent = refuelOverlay
	UiTheme.addCorner(refuelSkipBtn, 12)

	-- Main Run Complete Modal (#34 non-overlapping UIListLayout + pinned footer)
	local modal = Instance.new("Frame")
	modal.Name = "Modal"
	modal.Size = UDim2.fromScale(0.76, 0.84)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.53)
	modal.BackgroundColor3 = C.PANEL_NAVY
	modal.BackgroundTransparency = 0.08
	modal.ZIndex = 11
	modal.Parent = backdrop
	UiTheme.addCorner(modal, 18)
	UiTheme.addStroke(modal, C.BORDER_SUBTLE, 2)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(720, 540)
	sizeConstraint.MinSize = Vector2.new(340, 260)
	sizeConstraint.Parent = modal

	-- Top Header Banner
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 48)
	header.BackgroundColor3 = C.ORANGE_HEADER
	header.ZIndex = 12
	header.Parent = modal
	UiTheme.addCorner(header, 16)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "Title"
	headerTitle.Size = UDim2.new(1, -24, 1, 0)
	headerTitle.Position = UDim2.fromOffset(12, 0)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = UiTheme.FONT_BOLD
	headerTitle.Text = "RUN COMPLETE — FUEL EMPTY"
	headerTitle.TextColor3 = C.TEXT_WHITE
	headerTitle.TextSize = 20
	headerTitle.TextScaled = true
	headerTitle.ZIndex = 13
	headerTitle.Parent = header

	-- Scrollable auto-layout body between Header (48px) and Pinned CTA Footer (74px) (#34)
	local bodyScroll = Instance.new("ScrollingFrame")
	bodyScroll.Name = "BodyScroll"
	bodyScroll.Size = UDim2.new(1, -28, 1, -134)
	bodyScroll.Position = UDim2.fromOffset(14, 54)
	bodyScroll.BackgroundTransparency = 1
	bodyScroll.BorderSizePixel = 0
	bodyScroll.ScrollBarThickness = 4
	bodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bodyScroll.CanvasSize = UDim2.fromOffset(0, 0)
	bodyScroll.ZIndex = 12
	bodyScroll.Parent = modal

	local bodyPadding = Instance.new("UIPadding")
	bodyPadding.PaddingTop = UDim.new(0, 4)
	bodyPadding.PaddingBottom = UDim.new(0, 8)
	bodyPadding.PaddingLeft = UDim.new(0, 6)
	bodyPadding.PaddingRight = UDim.new(0, 6)
	bodyPadding.Parent = bodyScroll

	local bodyList = Instance.new("UIListLayout")
	bodyList.Padding = UDim.new(0, 8)
	bodyList.SortOrder = Enum.SortOrder.LayoutOrder
	bodyList.Parent = bodyScroll

	-- Highlight Stat Badge (#37)
	local highlightBadge = Instance.new("TextLabel")
	highlightBadge.Name = "HighlightBadge"
	highlightBadge.LayoutOrder = 1
	highlightBadge.Size = UDim2.new(1, 0, 0, 28)
	highlightBadge.BackgroundColor3 = C.GREEN
	highlightBadge.Font = UiTheme.FONT_BOLD
	highlightBadge.Text = "NEW PERSONAL BEST!"
	highlightBadge.TextColor3 = C.TEXT_DARK
	highlightBadge.TextSize = 14
	highlightBadge.Visible = false
	highlightBadge.ZIndex = 13
	highlightBadge.Parent = bodyScroll
	UiTheme.addCorner(highlightBadge, 8)

	-- Breakdown rows container
	local rowsFrame = Instance.new("Frame")
	rowsFrame.Name = "BreakdownRows"
	rowsFrame.LayoutOrder = 2
	rowsFrame.Size = UDim2.new(1, 0, 0, 112)
	rowsFrame.BackgroundTransparency = 1
	rowsFrame.ZIndex = 12
	rowsFrame.Parent = bodyScroll

	local rowsLayout = Instance.new("UIListLayout")
	rowsLayout.Padding = UDim.new(0, 2)
	rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowsLayout.Parent = rowsFrame

	local function makeRow(order: number, leftText: string): (TextLabel, TextLabel)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 26)
		row.BackgroundTransparency = 1
		row.ZIndex = 12
		row.Parent = rowsFrame

		local left = Instance.new("TextLabel")
		left.Size = UDim2.fromScale(0.56, 1)
		left.BackgroundTransparency = 1
		left.Font = UiTheme.FONT_BOLD
		left.Text = leftText
		left.TextColor3 = C.TEXT_MUTED
		left.TextSize = 14
		left.TextXAlignment = Enum.TextXAlignment.Left
		left.ZIndex = 13
		left.Parent = row

		local right = Instance.new("TextLabel")
		right.Size = UDim2.fromScale(0.44, 1)
		right.Position = UDim2.fromScale(0.56, 0)
		right.BackgroundTransparency = 1
		right.Font = UiTheme.FONT_BOLD
		right.Text = "0"
		right.TextColor3 = C.TEXT_WHITE
		right.TextSize = 14
		right.TextXAlignment = Enum.TextXAlignment.Right
		right.ZIndex = 13
		right.Parent = row

		local div = Instance.new("Frame")
		div.Size = UDim2.new(1, 0, 0, 1)
		div.Position = UDim2.new(0, 0, 1, -1)
		div.BackgroundColor3 = C.DIVIDER
		div.BorderSizePixel = 0
		div.ZIndex = 12
		div.Parent = row

		return left, right
	end

	local _, distRight = makeRow(1, "Distance Flown")
	local dmgLeft, dmgRight = makeRow(2, "Damage Dealt (Max Chain 1x)")
	local _, pickupsRight = makeRow(3, "Score Pickups Banked")
	local _, multRight = makeRow(4, "CONDEMN Multiplier")

	-- Total Rubble Row + inline 2x THIS RUN (25 R$) button (#36, #39)
	local totalRow = Instance.new("Frame")
	totalRow.Name = "TotalRow"
	totalRow.LayoutOrder = 3
	totalRow.Size = UDim2.new(1, 0, 0, 48)
	totalRow.BackgroundTransparency = 1
	totalRow.ZIndex = 12
	totalRow.Parent = bodyScroll

	local totalBox = Instance.new("Frame")
	totalBox.Name = "TotalBox"
	totalBox.Size = UDim2.fromScale(1, 1)
	totalBox.BackgroundColor3 = C.BG_DARK
	totalBox.ZIndex = 12
	totalBox.Parent = totalRow
	UiTheme.addCorner(totalBox, 10)
	UiTheme.addStroke(totalBox, C.GOLD, 2)

	local totalLeft = Instance.new("TextLabel")
	totalLeft.Size = UDim2.new(0.52, -12, 1, 0)
	totalLeft.Position = UDim2.fromOffset(12, 0)
	totalLeft.BackgroundTransparency = 1
	totalLeft.Font = UiTheme.FONT_BOLD
	totalLeft.Text = "TOTAL RUBBLE EARNED"
	totalLeft.TextColor3 = C.GOLD
	totalLeft.TextSize = 15
	totalLeft.TextXAlignment = Enum.TextXAlignment.Left
	totalLeft.ZIndex = 13
	totalLeft.Parent = totalBox

	local totalRight = Instance.new("TextLabel")
	totalRight.Size = UDim2.new(0.46, -12, 1, 0)
	totalRight.Position = UDim2.fromScale(0.54, 0)
	totalRight.BackgroundTransparency = 1
	totalRight.Font = UiTheme.FONT_BOLD
	totalRight.Text = "+0 RUBBLE"
	totalRight.TextColor3 = C.GOLD
	totalRight.TextSize = 20
	totalRight.TextXAlignment = Enum.TextXAlignment.Right
	totalRight.ZIndex = 13
	totalRight.Parent = totalBox

	local offerBtn = Instance.new("TextButton")
	offerBtn.Name = "Offer2xButton"
	offerBtn.Size = UDim2.fromScale(0.35, 1)
	offerBtn.Position = UDim2.fromScale(0.65, 0)
	offerBtn.BackgroundColor3 = C.PURPLE_DARK
	offerBtn.Font = UiTheme.FONT_BOLD
	offerBtn.Text = "2x RUN (25 R$)"
	offerBtn.TextColor3 = Color3.fromRGB(240, 220, 255)
	offerBtn.TextSize = 13
	offerBtn.Visible = false
	offerBtn.ZIndex = 13
	offerBtn.Parent = totalRow
	UiTheme.addCorner(offerBtn, 10)
	UiTheme.addStroke(offerBtn, Color3.fromRGB(204, 146, 255), 2)
	offerBtn.MouseButton1Click:Connect(function()
		UiTheme.promptMonetizationItem("prod_2x_this_run", callbacks.onNotice)
	end)

	-- Active Demolition Contracts progress bars directly on run-end card (#38)
	local contractsBox = Instance.new("Frame")
	contractsBox.Name = "ContractsProgress"
	contractsBox.LayoutOrder = 4
	contractsBox.Size = UDim2.new(1, 0, 0, 86)
	contractsBox.BackgroundColor3 = C.CARD_ROW
	contractsBox.ZIndex = 12
	contractsBox.Parent = bodyScroll
	UiTheme.addCorner(contractsBox, 10)
	UiTheme.addStroke(contractsBox, C.BORDER_SUBTLE, 1)

	local contractsLayout = Instance.new("UIListLayout")
	contractsLayout.Padding = UDim.new(0, 4)
	contractsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contractsLayout.Parent = contractsBox

	local contractsPad = Instance.new("UIPadding")
	contractsPad.PaddingTop = UDim.new(0, 6)
	contractsPad.PaddingBottom = UDim.new(0, 6)
	contractsPad.PaddingLeft = UDim.new(0, 10)
	contractsPad.PaddingRight = UDim.new(0, 10)
	contractsPad.Parent = contractsBox

	-- Pinned Bottom CTA Footer (never overlaps body scroll #34)
	local ctaRow = Instance.new("Frame")
	ctaRow.Name = "CtaRow"
	ctaRow.Size = UDim2.new(1, -28, 0, 66)
	ctaRow.Position = UDim2.new(0, 14, 1, -74)
	ctaRow.BackgroundTransparency = 1
	ctaRow.ZIndex = 12
	ctaRow.Parent = modal

	local flyBtn = Instance.new("TextButton")
	flyBtn.Name = "FlyAgainButton"
	flyBtn.Size = UDim2.fromScale(0.485, 1)
	flyBtn.BackgroundColor3 = C.GREEN
	flyBtn.Text = ""
	flyBtn.ZIndex = 12
	flyBtn.Parent = ctaRow
	UiTheme.addCorner(flyBtn, 12)
	UiTheme.addStroke(flyBtn, Color3.fromRGB(150, 250, 185), 2)

	local flyTitle = Instance.new("TextLabel")
	flyTitle.Size = UDim2.new(1, -12, 0, 32)
	flyTitle.Position = UDim2.fromOffset(6, 10)
	flyTitle.BackgroundTransparency = 1
	flyTitle.Font = UiTheme.FONT_BOLD
	flyTitle.Text = "FLY AGAIN"
	flyTitle.TextColor3 = C.TEXT_WHITE
	flyTitle.TextSize = 22
	flyTitle.ZIndex = 13
	flyTitle.Parent = flyBtn

	local flySub = Instance.new("TextLabel")
	flySub.Size = UDim2.new(1, -12, 0, 16)
	flySub.Position = UDim2.fromOffset(6, 43)
	flySub.BackgroundTransparency = 1
	flySub.Font = UiTheme.FONT_MEDIUM
	flySub.Text = "Instant fresh seed"
	flySub.TextColor3 = Color3.fromRGB(220, 255, 232)
	flySub.TextSize = 11
	flySub.ZIndex = 13
	flySub.Parent = flyBtn

	flyBtn.MouseButton1Click:Connect(function()
		backdrop.Visible = false
		setBackdropBlur(false)
		callbacks.onFlyAgain(lastWasCotD)
	end)

	local hubBtn = Instance.new("TextButton")
	hubBtn.Name = "HubUpgradesButton"
	hubBtn.Size = UDim2.fromScale(0.485, 1)
	hubBtn.Position = UDim2.fromScale(0.515, 0)
	hubBtn.BackgroundColor3 = C.BLUE
	hubBtn.Text = ""
	hubBtn.ZIndex = 12
	hubBtn.Parent = ctaRow
	UiTheme.addCorner(hubBtn, 12)
	UiTheme.addStroke(hubBtn, Color3.fromRGB(145, 198, 255), 2)

	local hubTitle = Instance.new("TextLabel")
	hubTitle.Size = UDim2.new(1, -12, 0, 32)
	hubTitle.Position = UDim2.fromOffset(6, 10)
	hubTitle.BackgroundTransparency = 1
	hubTitle.Font = UiTheme.FONT_BOLD
	hubTitle.Text = "HUB / UPGRADES"
	hubTitle.TextColor3 = C.TEXT_WHITE
	hubTitle.TextSize = 19
	hubTitle.ZIndex = 13
	hubTitle.Parent = hubBtn

	local hubSub = Instance.new("TextLabel")
	hubSub.Size = UDim2.new(1, -12, 0, 16)
	hubSub.Position = UDim2.fromOffset(6, 43)
	hubSub.BackgroundTransparency = 1
	hubSub.Font = UiTheme.FONT_BOLD
	hubSub.Text = "Rocket Garage & Hub"
	hubSub.TextColor3 = Color3.fromRGB(205, 226, 255)
	hubSub.TextSize = 11
	hubSub.ZIndex = 13
	hubSub.Parent = hubBtn

	-- UPGRADE READY! pulsing pill on HUB / UPGRADES (#41)
	local upgradePill = Instance.new("TextLabel")
	upgradePill.Name = "UpgradeReadyPill"
	upgradePill.Size = UDim2.fromOffset(118, 22)
	upgradePill.AnchorPoint = Vector2.new(1, 0.5)
	upgradePill.Position = UDim2.new(1, -6, 0, 0)
	upgradePill.BackgroundColor3 = C.CRIMSON
	upgradePill.Font = UiTheme.FONT_BOLD
	upgradePill.Text = "● UPGRADE READY!"
	upgradePill.TextColor3 = C.TEXT_WHITE
	upgradePill.TextSize = 11
	upgradePill.Visible = false
	upgradePill.ZIndex = 16
	upgradePill.Parent = hubBtn
	UiTheme.addCorner(upgradePill, 10)
	UiTheme.addStroke(upgradePill, C.GOLD, 1.5)

	local pillPulse = TweenService:Create(
		upgradePill,
		TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Size = UDim2.fromOffset(126, 25) }
	)
	pillPulse:Play()

	hubBtn.MouseButton1Click:Connect(function()
		backdrop.Visible = false
		setBackdropBlur(false)
		callbacks.onGoHubUpgrades()
	end)

	local function populateContracts(profile: { [string]: any }?, completions: any)
		for _, child in contractsBox:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local contracts = if profile ~= nil and type(profile.ActiveContracts) == "table"
			then profile.ActiveContracts
			else {}
		local count = 0
		for idx, c in contracts do
			if type(c) == "table" and idx <= 3 then
				count += 1
				local row = Instance.new("Frame")
				row.LayoutOrder = idx
				row.Size = UDim2.new(1, 0, 0, 22)
				row.BackgroundTransparency = 1
				row.ZIndex = 13
				row.Parent = contractsBox

				local target = math.max(1, if type(c.target) == "number" then c.target else 1)
				local prog = if type(c.progress) == "number" then c.progress else 0
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(0.62, 1)
				lbl.BackgroundTransparency = 1
				lbl.Font = UiTheme.FONT_MEDIUM
				lbl.Text = string.format(
					"%s: %d/%d",
					tostring(c.label or "Contract"),
					math.min(target, math.floor(prog)),
					math.floor(target)
				)
				lbl.TextColor3 = C.TEXT_WHITE
				lbl.TextSize = 12
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.ZIndex = 14
				lbl.Parent = row

				local barBg = Instance.new("Frame")
				barBg.Size = UDim2.new(0.36, 0, 0, 8)
				barBg.Position = UDim2.new(0.64, 0, 0.5, -4)
				barBg.BackgroundColor3 = C.BG_DARK
				barBg.ClipsDescendants = true
				barBg.ZIndex = 14
				barBg.Parent = row
				UiTheme.addCorner(barBg, 4)

				local barFill = Instance.new("Frame")
				barFill.Size = UDim2.fromScale(math.clamp(prog / target, 0, 1), 1)
				barFill.BackgroundColor3 = C.GREEN
				barFill.BorderSizePixel = 0
				barFill.ZIndex = 15
				barFill.Parent = barBg
				UiTheme.addCorner(barFill, 4)
			end
		end
		if type(completions) == "table" and #completions > 0 then
			local doneLabel = Instance.new("Frame")
			doneLabel.LayoutOrder = 0
			doneLabel.Size = UDim2.new(1, 0, 0, 20)
			doneLabel.BackgroundColor3 = C.GREEN_DARK
			doneLabel.ZIndex = 13
			doneLabel.Parent = contractsBox
			UiTheme.addCorner(doneLabel, 6)
			local txt = Instance.new("TextLabel")
			txt.Size = UDim2.new(1, -10, 1, 0)
			txt.Position = UDim2.fromOffset(5, 0)
			txt.BackgroundTransparency = 1
			txt.Font = UiTheme.FONT_BOLD
			txt.Text = string.format(
				"CONTRACT COMPLETE! %s (+%s R)",
				tostring(completions[1].label or "Contract"),
				UiTheme.formatNumber(completions[1].reward or 0)
			)
			txt.TextColor3 = Color3.fromRGB(160, 255, 195)
			txt.TextSize = 11
			txt.ZIndex = 14
			txt.Parent = doneLabel
		end
		contractsBox.Visible = count > 0 or (type(completions) == "table" and #completions > 0)
	end

	return {
		root = backdrop,
		showEmergencyRefuel = function(isCotD: boolean, onDone: () -> ())
			if isCotD then
				onDone()
				return
			end
			refuelNonce += 1
			local myNonce = refuelNonce
			modal.Visible = false
			refuelOverlay.Visible = true
			backdrop.Visible = true
			setBackdropBlur(true)
			refuelBarFill.Size = UDim2.fromScale(1, 1)
			TweenService:Create(
				refuelBarFill,
				TweenInfo.new(3.0, Enum.EasingStyle.Linear),
				{ Size = UDim2.fromScale(0, 1) }
			):Play()

			local finished = false
			local function finish()
				if finished or refuelNonce ~= myNonce then
					return
				end
				finished = true
				refuelOverlay.Visible = false
				onDone()
			end

			local conn: RBXScriptConnection? = nil
			conn = refuelSkipBtn.MouseButton1Click:Connect(function()
				if conn ~= nil then
					conn:Disconnect()
				end
				finish()
			end)

			task.spawn(function()
				for sec = 3, 1, -1 do
					if finished or refuelNonce ~= myNonce then
						return
					end
					refuelSkipBtn.Text = string.format("SKIP (%ds)", sec)
					task.wait(1.0)
				end
				if conn ~= nil then
					conn:Disconnect()
				end
				finish()
			end)
		end,
		show = function(res: { [string]: any }, profile: { [string]: any }?)
			local summary = if type(res.summary) == "table" then res.summary else {}
			lastWasCotD = summary.isCotD == true
			headerTitle.Text = formatEndReason(summary.endReason)

			local dist = if type(summary.distance) == "number" then summary.distance else 0
			local dmg = if type(summary.damageDealt) == "number" then summary.damageDealt else 0
			local maxChain = if type(summary.maxChainMultiplier) == "number"
				then summary.maxChainMultiplier
				else 1
			local pickups = if type(summary.bankedScorePickups) == "number"
				then summary.bankedScorePickups
				else 0
			local bestHit = if type(summary.bestSingleStructurePayout) == "number"
				then summary.bestSingleStructurePayout
				else 0
			local finalRubble = if type(summary.finalRubble) == "number"
				then summary.finalRubble
				else 0

			-- Highlight biggest stat badge (#37)
			if res.isNewPB == true then
				highlightBadge.Visible = true
				highlightBadge.BackgroundColor3 = C.GREEN
				highlightBadge.Text = "★ NEW PERSONAL BEST! " .. UiTheme.formatNumber(dist) .. "m"
			elseif maxChain >= 3 then
				highlightBadge.Visible = true
				highlightBadge.BackgroundColor3 = C.GOLD
				highlightBadge.Text = string.format("★ MAX DESTRUCTION CHAIN %dx!", maxChain)
			elseif bestHit >= 20 then
				highlightBadge.Visible = true
				highlightBadge.BackgroundColor3 = C.ORANGE
				highlightBadge.Text = string.format(
					"★ BEST STRUCTURE HIT: +%s RUBBLE!",
					UiTheme.formatNumber(bestHit)
				)
			else
				highlightBadge.Visible = false
			end

			local distRubble = math.floor(dist * balance.PAYOUT.DISTANCE_RUBBLE_PER_METER + 0.5)
			local dmgRubble = math.floor(dmg * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE + 0.5)
			distRight.Text = string.format(
				"%sm  (+%s R)",
				UiTheme.formatNumber(dist),
				UiTheme.formatNumber(distRubble)
			)
			dmgLeft.Text = string.format("Damage Dealt (Max Chain %dx)", maxChain)
			dmgRight.Text = string.format(
				"%s  (+%s R)",
				UiTheme.formatNumber(dmg),
				UiTheme.formatNumber(dmgRubble)
			)
			pickupsRight.Text = string.format("+%s R", UiTheme.formatNumber(pickups))

			local condMult = if profile ~= nil
					and type(profile.CondemnMultiplier) == "number"
				then profile.CondemnMultiplier
				else 1.0
			multRight.Text = string.format("%.2fx", condMult)

			-- 2x THIS RUN button right next to Rubble total on standout run / PB (#39)
			local show2x = (res.offer2xThisRun == true or res.isNewPB == true) and finalRubble > 0
			offerBtn.Visible = show2x
			if show2x then
				totalBox.Size = UDim2.fromScale(0.63, 1)
				offerBtn.Text =
					string.format("2x (+%s R) · 25 R$", UiTheme.formatNumber(finalRubble))
			else
				totalBox.Size = UDim2.fromScale(1, 1)
			end

			populateContracts(profile, res.contractCompletions)

			local canUpgrade = res.hasAffordableUpgrade == true
			upgradePill.Visible = canUpgrade
			hubSub.Text = if canUpgrade then "Upgrade Ready in Garage!" else "Rocket Garage & Hub"

			refuelOverlay.Visible = false
			modal.Visible = true
			backdrop.Visible = true
			setBackdropBlur(true)

			-- Rolling odometer Rubble count-up animation (#36)
			odometerNonce += 1
			local myOdo = odometerNonce
			totalRight.Text = "+0 RUBBLE"
			task.spawn(function()
				local steps = 16
				for i = 1, steps do
					if odometerNonce ~= myOdo or not backdrop.Visible then
						return
					end
					local eased = 1 - ((1 - (i / steps)) ^ 2)
					local val = math.floor(finalRubble * eased + 0.5)
					totalRight.Text = string.format("+%s RUBBLE", UiTheme.formatNumber(val))
					if callbacks.onOdometerTick ~= nil and (i % 2 == 1) then
						callbacks.onOdometerTick()
					end
					task.wait(0.042)
				end
				if odometerNonce == myOdo then
					totalRight.Text = string.format("+%s RUBBLE", UiTheme.formatNumber(finalRubble))
				end
			end)
		end,
		hide = function()
			odometerNonce += 1
			refuelNonce += 1
			refuelOverlay.Visible = false
			backdrop.Visible = false
			setBackdropBlur(false)
		end,
	}
end

return RunEndSurface
