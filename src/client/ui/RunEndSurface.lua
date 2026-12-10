--!strict
--[[
	RunEndSurface — v2.2 Arcade Run Complete & Emergency Refuel (Rows 2, 3, 4, 8, 9, 10, 12, 13, 14).

	- Fixes CONTRACT COMPLETE! Contract (+0 RBL) bug: reads title/rewardRubble and rejects
	  any empty/zero-reward placeholder rows (Row 2).
	- Fixes clipped 3rd contract row: AutomaticSize.Y container capped to the 2 closest-to-completion
	  active contracts inside UIListLayout/UIPadding, never colliding with CTA buttons (Row 3).
	- Brightens SKIP on 1x EMERGENCY REFUEL? and advances immediately on tap via Activated (Row 8).
	- Pop-in modal entrance + staggered stat rows + rolling odometer count-up (Row 12).
	- BlurEffect + dimmed backdrop behind both RUN COMPLETE and EMERGENCY REFUEL? (Row 14).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))
local CurrencyFormat =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CurrencyFormat"))
local MetaSystem = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MetaSystem"))
local UiLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiLayout"))
local RaceDepth = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceDepth"))
local TrackSystem = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackSystem"))
local CosmeticShop = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CosmeticShop"))
local Retention = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Retention"))

local UiTheme = require(script.Parent.UiTheme)
local Ftue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FtueAccessibility"))
local RocketVisuals = require(script.Parent.Parent.RocketVisuals)

local RunEndSurface = {}

export type RunEndCallbacks = {
	onFlyAgain: (boolean) -> (),
	onGoHubUpgrades: () -> (),
	onNotice: (string) -> (),
	onOdometerTick: (() -> ())?,
	onRaceRematch: (() -> ())?,
	onRaceEmote: ((string) -> ())?,
	-- FP5 item 201: Run 3 settle opens the Starter Pack drawer.
	onShowStarterPack: (() -> ())?,
}

export type RunEndHandle = {
	root: Frame,
	show: ({ [string]: any }, { [string]: any }?) -> (),
	showEmergencyRefuel: (boolean, () -> (), number?, number?, number?, string?) -> (),
	hideEmergencyRefuel: () -> (),
	animateDoubleThisRun: (number) -> (),
	hide: () -> (),
	-- FP5 items 310/311: R / gamepad-A Fly Again reuses the button path.
	flyAgain: () -> (),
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

function RunEndSurface.create(parent: Instance, callbacks: RunEndCallbacks): RunEndHandle
	local C = UiTheme.COLORS
	local lastWasCotD = false
	local lastHadPodium = false
	local lastFinalRubble = 0
	local odometerNonce = 0
	local refuelNonce = 0
	local refuelShownAt = 0 -- FP5 item 317: tap-guard clock

	local backdrop = Instance.new("Frame")
	backdrop.Name = "RunEndSurface"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = C.BG_DARK
	backdrop.BackgroundTransparency = 0.34
	backdrop.Visible = false
	backdrop.ZIndex = 10
	backdrop.Parent = parent

	-- 1x EMERGENCY REFUEL? 4-second countdown overlay (Fix Pass 4 rows 7/8)
	local refuelOverlay = Instance.new("Frame")
	refuelOverlay.Name = "EmergencyRefuelOverlay"
	refuelOverlay.Size = UDim2.fromOffset(374, 214)
	refuelOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	refuelOverlay.Position = UDim2.fromScale(0.5, 0.5)
	refuelOverlay.BackgroundColor3 = C.PANEL_NAVY
	refuelOverlay.Visible = false
	refuelOverlay.ZIndex = 24
	refuelOverlay.Parent = backdrop
	UiTheme.styleCard(refuelOverlay, C.ORANGE, 16, 2.5)
	local refuelScale = Instance.new("UIScale")
	refuelScale.Parent = refuelOverlay

	local refuelTitle = Instance.new("TextLabel")
	refuelTitle.Size = UDim2.new(1, -24, 0, 30)
	refuelTitle.Position = UDim2.fromOffset(12, 12)
	refuelTitle.BackgroundTransparency = 1
	refuelTitle.Font = UiTheme.FONT_ARCADE
	refuelTitle.Text = "1x EMERGENCY REFUEL?"
	refuelTitle.TextColor3 = C.ORANGE
	refuelTitle.TextSize = 22
	refuelTitle.ZIndex = 25
	refuelTitle.Parent = refuelOverlay
	UiTheme.addTextStroke(refuelTitle, 2.5)

	local refuelSub = Instance.new("TextLabel")
	refuelSub.Size = UDim2.new(1, -24, 0, 18)
	refuelSub.Position = UDim2.fromOffset(12, 46)
	refuelSub.BackgroundTransparency = 1
	refuelSub.Font = UiTheme.FONT_BOLD
	refuelSub.Text = "Restore +55% Fuel & +50% Hull (Non-qualifying)"
	refuelSub.TextColor3 = C.TEXT_MUTED
	refuelSub.TextSize = 12
	refuelSub.ZIndex = 25
	refuelSub.Parent = refuelOverlay

	-- Fix Pass 4 row 8: exact-value line (chain / goal) under the restore line.
	local refuelValue = Instance.new("TextLabel")
	refuelValue.Name = "RefuelValueLine"
	refuelValue.Size = UDim2.new(1, -24, 0, 20)
	refuelValue.Position = UDim2.fromOffset(12, 66)
	refuelValue.BackgroundTransparency = 1
	refuelValue.Font = UiTheme.FONT_DISPLAY
	refuelValue.Text = "Keep your Chain alive!"
	refuelValue.TextColor3 = C.GOLD
	refuelValue.TextSize = 13
	refuelValue.TextWrapped = true
	refuelValue.ZIndex = 25
	refuelValue.Parent = refuelOverlay
	UiTheme.addTextStroke(refuelValue, 2)

	local refuelBarBg = Instance.new("Frame")
	refuelBarBg.Size = UDim2.new(1, -32, 0, 10)
	refuelBarBg.Position = UDim2.fromOffset(16, 94)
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
	refuelBuyBtn.Size = UDim2.new(0.60, -18, 0, 54)
	refuelBuyBtn.Position = UDim2.fromOffset(16, 122)
	refuelBuyBtn.Font = UiTheme.FONT_DISPLAY
	refuelBuyBtn.Text = "CONTINUE — " .. UiTheme.formatRobux(balance.EMERGENCY_REFUEL.PRICE_ROBUX)
	refuelBuyBtn.TextColor3 = C.TEXT_WHITE
	refuelBuyBtn.TextSize = 14
	refuelBuyBtn.ZIndex = 25
	refuelBuyBtn.Parent = refuelOverlay
	UiTheme.styleRobuxButton(refuelBuyBtn, 12)
	UiTheme.addTextStroke(refuelBuyBtn, 2)
	refuelBuyBtn.Activated:Connect(function()
		-- FP5 item 317: ignore frantic crash-moment taps for 0.5s.
		if not Ftue.refuelTapAllowed(os.clock() - refuelShownAt) then
			return
		end
		UiTheme.promptMonetizationItem("prod_emergency_refuel", callbacks.onNotice, refuelBuyBtn)
	end)

	-- Bright, crisp SKIP button that immediately advances to Run Complete on tap (Row 8)
	local refuelSkipBtn = Instance.new("TextButton")
	refuelSkipBtn.Name = "SkipRefuelButton"
	refuelSkipBtn.Size = UDim2.new(0.36, -10, 0, 54)
	refuelSkipBtn.Position = UDim2.new(0.62, 0, 0, 122)
	refuelSkipBtn.Font = UiTheme.FONT_DISPLAY
	refuelSkipBtn.Text = string.format("SKIP (%ds)", balance.EMERGENCY_REFUEL.COUNTDOWN_SECONDS)
	refuelSkipBtn.TextColor3 = C.TEXT_WHITE
	refuelSkipBtn.TextSize = 16
	refuelSkipBtn.ZIndex = 25
	refuelSkipBtn.Parent = refuelOverlay
	UiTheme.styleButton(
		refuelSkipBtn,
		Color3.fromRGB(54, 72, 102),
		Color3.fromRGB(210, 228, 252),
		12
	)
	UiTheme.addTextStroke(refuelSkipBtn, 2)

	-- Main Run Complete Modal (Row 4 inset-safe, Row 10 tactile depth, Row 12 pop-in)
	local modal = Instance.new("Frame")
	modal.Name = "Modal"
	modal.Size = UDim2.fromScale(0.76, UiLayout.RUN_END.MODAL_HEIGHT_SCALE) -- row 96: taller modal, content fits
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.new(0.5, 0, 0.5, math.floor(UiTheme.getSafeTopInset() * 0.35))
	modal.BackgroundColor3 = C.PANEL_NAVY
	modal.BackgroundTransparency = 0.04
	modal.ZIndex = 11
	modal.Parent = backdrop
	UiTheme.styleCard(modal, C.BORDER_SUBTLE, 18, 2.5)
	local modalScale = Instance.new("UIScale")
	modalScale.Parent = modal

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(720, UiLayout.RUN_END.MODAL_MAX_HEIGHT)
	sizeConstraint.MinSize = Vector2.new(340, UiLayout.RUN_END.MODAL_MIN_HEIGHT)
	sizeConstraint.Parent = modal

	-- Top Header Banner
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.HEADER_HEIGHT)
	header.BackgroundColor3 = C.ORANGE_HEADER
	header.ZIndex = 12
	header.Parent = modal
	UiTheme.addCorner(header, 16)
	UiTheme.addSheen(header, 0.20, 0.22)
	UiTheme.addBevel(header, C.ORANGE_HEADER, 16)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "Title"
	headerTitle.Size = UDim2.new(1, -24, 1, 0)
	headerTitle.Position = UDim2.fromOffset(12, 0)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = UiTheme.FONT_ARCADE
	headerTitle.Text = "RUN COMPLETE — FUEL EMPTY"
	headerTitle.TextColor3 = C.TEXT_WHITE
	headerTitle.TextSize = 19
	headerTitle.TextScaled = true
	headerTitle.ZIndex = 13
	headerTitle.Parent = header
	UiTheme.addTextStroke(headerTitle, 2.5)

	-- Scrollable auto-layout body between Header (50px) and Pinned CTA Footer (76px) (Row 3)
	local bodyScroll = Instance.new("ScrollingFrame")
	bodyScroll.Name = "BodyScroll"
	bodyScroll.Size = UDim2.new(1, -28, 1, -UiLayout.RUN_END.BODY_CHROME_PX)
	bodyScroll.Position = UDim2.fromOffset(14, UiLayout.RUN_END.BODY_TOP)
	bodyScroll.BackgroundTransparency = 1
	bodyScroll.BorderSizePixel = 0
	bodyScroll.ScrollBarThickness = 4
	bodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bodyScroll.CanvasSize = UDim2.fromOffset(0, 0)
	bodyScroll.ClipsDescendants = true
	bodyScroll.ZIndex = 12
	bodyScroll.Parent = modal

	UiTheme.addPadding(bodyScroll, 2, 6, 2, 6)

	local bodyList = Instance.new("UIListLayout")
	bodyList.Padding = UDim.new(0, UiLayout.RUN_END.BODY_LIST_GAP)
	bodyList.SortOrder = Enum.SortOrder.LayoutOrder
	bodyList.Parent = bodyScroll

	-- Fix Pass 4 rows 5/6: mode pill on the Run Complete screen.
	local modePill = Instance.new("TextLabel")
	modePill.Name = "ModePill"
	modePill.LayoutOrder = 0
	modePill.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.MODE_PILL_HEIGHT)
	modePill.BackgroundColor3 = C.CARD_DARK
	modePill.Font = UiTheme.FONT_DISPLAY
	modePill.Text = "NORMAL RUN"
	modePill.TextColor3 = C.CYAN
	modePill.TextSize = 11
	modePill.TextScaled = true
	modePill.ZIndex = 13
	modePill.Parent = bodyScroll
	UiTheme.addCorner(modePill, 8)
	local modePillStroke = UiTheme.addStroke(modePill, C.CYAN, 1.5)
	UiTheme.addTextStroke(modePill, 1.5)

	-- Highlight Stat Badge
	local highlightBadge = Instance.new("TextLabel")
	highlightBadge.Name = "HighlightBadge"
	highlightBadge.LayoutOrder = 1
	highlightBadge.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.HIGHLIGHT_HEIGHT)
	highlightBadge.BackgroundColor3 = C.GREEN
	highlightBadge.Font = UiTheme.FONT_DISPLAY
	highlightBadge.Text = "NEW PERSONAL BEST!"
	highlightBadge.TextColor3 = C.TEXT_DARK
	highlightBadge.TextSize = 12
	highlightBadge.Visible = false
	highlightBadge.ZIndex = 13
	highlightBadge.Parent = bodyScroll
	UiTheme.addCorner(highlightBadge, 8)
	UiTheme.addSheen(highlightBadge, 0.16, 0.14)

	-- Breakdown rows container
	local rowsFrame = Instance.new("Frame")
	rowsFrame.Name = "BreakdownRows"
	rowsFrame.LayoutOrder = 2
	rowsFrame.Size =
		UDim2.new(1, 0, 0, UiLayout.RUN_END.STAT_ROWS * UiLayout.RUN_END.STAT_ROW_HEIGHT)
	rowsFrame.BackgroundTransparency = 1
	rowsFrame.ZIndex = 12
	rowsFrame.Parent = bodyScroll

	local rowsLayout = Instance.new("UIListLayout")
	rowsLayout.Padding = UDim.new(0, 0) -- rows are exactly STAT_ROW_HEIGHT (row 96)
	rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowsLayout.Parent = rowsFrame

	local statRowFrames: { Frame } = {}

	local function makeRow(order: number, leftText: string): (TextLabel, TextLabel)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.STAT_ROW_HEIGHT)
		row.BackgroundTransparency = 1
		row.ZIndex = 12
		row.Parent = rowsFrame
		table.insert(statRowFrames, row)

		local left = Instance.new("TextLabel")
		left.Size = UDim2.fromScale(0.56, 1)
		left.BackgroundTransparency = 1
		left.Font = UiTheme.FONT_BOLD
		left.Text = leftText
		left.TextColor3 = C.TEXT_MUTED
		left.TextSize = 12
		left.TextXAlignment = Enum.TextXAlignment.Left
		left.ZIndex = 13
		left.Parent = row

		local right = Instance.new("TextLabel")
		right.Size = UDim2.fromScale(0.44, 1)
		right.Position = UDim2.fromScale(0.56, 0)
		right.BackgroundTransparency = 1
		right.Font = UiTheme.FONT_DISPLAY
		right.Text = "0"
		right.TextColor3 = C.TEXT_WHITE
		right.TextSize = 13
		right.TextXAlignment = Enum.TextXAlignment.Right
		right.ZIndex = 13
		right.Parent = row
		UiTheme.addTextStroke(right, 1.5)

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
	local _, coresRight = makeRow(3, "Cores Smashed / Pickups")
	local _, multRight = makeRow(4, "Multipliers (CONDEMN / Social)")

	-- Next Milestone progress bar (v2.3 Row 243)
	local milestoneBox = Instance.new("Frame")
	milestoneBox.Name = "NextMilestoneBox"
	milestoneBox.LayoutOrder = 5
	milestoneBox.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.MILESTONE_HEIGHT)
	milestoneBox.BackgroundColor3 = C.CARD_DARK
	milestoneBox.ZIndex = 12
	milestoneBox.Parent = bodyScroll
	UiTheme.styleCard(milestoneBox, C.CYAN, 8, 1.5)

	local milestoneLbl = Instance.new("TextLabel")
	milestoneLbl.Size = UDim2.new(1, -16, 0, 11)
	milestoneLbl.Position = UDim2.fromOffset(8, 2)
	milestoneLbl.BackgroundTransparency = 1
	milestoneLbl.Font = UiTheme.FONT_BOLD
	milestoneLbl.Text = "NEXT MILESTONE: 0m / 1,000m"
	milestoneLbl.TextColor3 = C.CYAN
	milestoneLbl.TextSize = 10
	milestoneLbl.TextXAlignment = Enum.TextXAlignment.Left
	milestoneLbl.ZIndex = 13
	milestoneLbl.Parent = milestoneBox

	local milestoneBarBg = Instance.new("Frame")
	milestoneBarBg.Size = UDim2.new(1, -16, 0, 7)
	milestoneBarBg.Position = UDim2.fromOffset(8, 14)
	milestoneBarBg.BackgroundColor3 = C.PANEL_NAVY
	milestoneBarBg.ClipsDescendants = true
	milestoneBarBg.ZIndex = 13
	milestoneBarBg.Parent = milestoneBox
	UiTheme.addCorner(milestoneBarBg, 4)

	local milestoneBarFill = Instance.new("Frame")
	milestoneBarFill.Size = UDim2.fromScale(0, 1)
	milestoneBarFill.BackgroundColor3 = C.CYAN
	milestoneBarFill.BorderSizePixel = 0
	milestoneBarFill.ZIndex = 14
	milestoneBarFill.Parent = milestoneBarBg
	UiTheme.addCorner(milestoneBarFill, 4)

	-- FP4 Section 3 (rows 58/59/76/77/80/82): Race Podium & Results box.
	local podiumBox = Instance.new("Frame")
	podiumBox.Name = "RacePodiumBox"
	podiumBox.LayoutOrder = 6
	podiumBox.Size = UDim2.new(1, 0, 0, 60)
	podiumBox.AutomaticSize = Enum.AutomaticSize.Y
	podiumBox.BackgroundColor3 = C.CARD_DARK
	podiumBox.Visible = false
	podiumBox.ZIndex = 12
	podiumBox.Parent = bodyScroll
	UiTheme.styleCard(podiumBox, C.GOLD, 10, 1.5)
	local podiumBoxLayout = Instance.new("UIListLayout")
	podiumBoxLayout.Padding = UDim.new(0, 4)
	podiumBoxLayout.SortOrder = Enum.SortOrder.LayoutOrder
	podiumBoxLayout.Parent = podiumBox
	UiTheme.addPadding(podiumBox, 8, 8, 10, 10)

	local podiumTitle = Instance.new("TextLabel")
	podiumTitle.Name = "PodiumTitle"
	podiumTitle.LayoutOrder = 0
	podiumTitle.Size = UDim2.new(1, 0, 0, 24)
	podiumTitle.BackgroundColor3 = Color3.fromRGB(64, 48, 12)
	podiumTitle.Font = UiTheme.FONT_ARCADE
	podiumTitle.Text = "RACE COMPLETE - PODIUM RESULTS!"
	podiumTitle.TextColor3 = C.GOLD
	podiumTitle.TextSize = 15
	podiumTitle.TextScaled = true
	podiumTitle.ZIndex = 13
	podiumTitle.Parent = podiumBox
	UiTheme.addCorner(podiumTitle, 6)
	UiTheme.addTextStroke(podiumTitle, 2)

	local podiumRows = Instance.new("Frame")
	podiumRows.Name = "PodiumRows"
	podiumRows.LayoutOrder = 1
	podiumRows.Size = UDim2.new(1, 0, 0, 10)
	podiumRows.AutomaticSize = Enum.AutomaticSize.Y
	podiumRows.BackgroundTransparency = 1
	podiumRows.ZIndex = 12
	podiumRows.Parent = podiumBox
	local podiumRowsLayout = Instance.new("UIListLayout")
	podiumRowsLayout.Padding = UDim.new(0, 2)
	podiumRowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	podiumRowsLayout.Parent = podiumRows

	-- FP5 item 144: 5-second REMATCH VOTE bar (consent fill + window drain).
	local rematchBarBg = Instance.new("Frame")
	rematchBarBg.Name = "RematchVoteBar"
	rematchBarBg.LayoutOrder = 4
	rematchBarBg.Size = UDim2.new(1, 0, 0, 24)
	rematchBarBg.BackgroundColor3 = C.CARD_ROW
	rematchBarBg.ClipsDescendants = true
	rematchBarBg.Visible = false
	rematchBarBg.ZIndex = 13
	rematchBarBg.Parent = podiumBox
	UiTheme.addCorner(rematchBarBg, 6)
	local rematchBarFill = Instance.new("Frame")
	rematchBarFill.Name = "RematchConsentFill"
	rematchBarFill.Size = UDim2.fromScale(0, 1)
	rematchBarFill.BackgroundColor3 = C.GREEN
	rematchBarFill.BorderSizePixel = 0
	rematchBarFill.ZIndex = 13
	rematchBarFill.Parent = rematchBarBg
	UiTheme.addCorner(rematchBarFill, 6)
	local rematchWindowFill = Instance.new("Frame")
	rematchWindowFill.Name = "RematchWindowFill"
	rematchWindowFill.Size = UDim2.fromScale(1, 0)
	rematchWindowFill.AnchorPoint = Vector2.new(0, 1)
	rematchWindowFill.Position = UDim2.fromScale(0, 1)
	rematchWindowFill.BackgroundColor3 = C.GOLD
	rematchWindowFill.BorderSizePixel = 0
	rematchWindowFill.ZIndex = 14
	rematchWindowFill.Parent = rematchBarBg
	local rematchBarLabel = Instance.new("TextLabel")
	rematchBarLabel.Name = "RematchVoteLabel"
	rematchBarLabel.Size = UDim2.new(1, -12, 1, 0)
	rematchBarLabel.Position = UDim2.fromOffset(6, 0)
	rematchBarLabel.BackgroundTransparency = 1
	rematchBarLabel.Font = UiTheme.FONT_DISPLAY
	rematchBarLabel.Text = "REMATCH VOTE"
	rematchBarLabel.TextColor3 = C.TEXT_WHITE
	rematchBarLabel.TextSize = 12
	rematchBarLabel.TextScaled = true
	rematchBarLabel.TextXAlignment = Enum.TextXAlignment.Left
	rematchBarLabel.ZIndex = 15
	rematchBarLabel.Parent = rematchBarBg
	UiTheme.addTextStroke(rematchBarLabel, 1.5)

	local podiumFairLabel = Instance.new("TextLabel")
	podiumFairLabel.Name = "PodiumFairPlay"
	podiumFairLabel.LayoutOrder = 3
	podiumFairLabel.Size = UDim2.new(1, 0, 0, 18)
	podiumFairLabel.BackgroundTransparency = 1
	podiumFairLabel.Font = UiTheme.FONT_BOLD
	podiumFairLabel.Text = "Fair Play: Equalized"
	podiumFairLabel.TextColor3 = C.TEXT_MUTED
	podiumFairLabel.TextSize = 11
	podiumFairLabel.TextScaled = true
	podiumFairLabel.ZIndex = 13
	podiumFairLabel.Parent = podiumBox

	-- FP5 item 201: Starter Pack popup button, shown once on the Run 3
	-- settle only (server starterPackPopup flag), never mid-flight.
	local starterBtn = Instance.new("TextButton")
	starterBtn.Name = "StarterPackPopupButton"
	starterBtn.LayoutOrder = 7
	starterBtn.Size = UDim2.new(1, 0, 0, 44)
	starterBtn.BackgroundColor3 = C.GOLD
	starterBtn.Font = UiTheme.FONT_DISPLAY
	starterBtn.Text = ""
	starterBtn.Visible = false
	starterBtn.ZIndex = 12
	starterBtn.Parent = bodyScroll
	UiTheme.styleRobuxButton(starterBtn, 10)

	local starterTitle = Instance.new("TextLabel")
	starterTitle.Name = "StarterPackPopupTitle"
	starterTitle.Size = UDim2.new(1, -12, 0, 20)
	starterTitle.Position = UDim2.fromOffset(6, 3)
	starterTitle.BackgroundTransparency = 1
	starterTitle.Font = UiTheme.FONT_DISPLAY
	starterTitle.Text = "STARTER PACK — 3X VALUE!"
	starterTitle.TextColor3 = C.TEXT_WHITE
	starterTitle.TextSize = 13
	starterTitle.TextScaled = true
	starterTitle.ZIndex = 13
	starterTitle.Parent = starterBtn
	UiTheme.addTextStroke(starterTitle, 2)

	local starterSub = Instance.new("TextLabel")
	starterSub.Name = "StarterPackPopupSub"
	starterSub.Size = UDim2.new(1, -12, 0, 14)
	starterSub.Position = UDim2.fromOffset(6, 24)
	starterSub.BackgroundTransparency = 1
	starterSub.Font = UiTheme.FONT_BOLD
	starterSub.Text = "Hazard Skin + Flame Trail + 30m 2x + Rubble Bundle — tap to view!"
	starterSub.TextColor3 = Color3.fromRGB(255, 240, 200)
	starterSub.TextSize = 10
	starterSub.TextScaled = true
	starterSub.ZIndex = 13
	starterSub.Parent = starterBtn
	UiTheme.addTextStroke(starterSub, 1.5)

	starterBtn.Activated:Connect(function()
		if callbacks.onShowStarterPack ~= nil then
			callbacks.onShowStarterPack()
		end
	end)

	-- Total Rubble Row + inline 2x THIS RUN button (Fix Pass 4 rows 9/10)
	local totalRow = Instance.new("Frame")
	totalRow.Name = "TotalRow"
	totalRow.LayoutOrder = 3
	totalRow.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.TOTAL_ROW_HEIGHT)
	totalRow.BackgroundTransparency = 1
	totalRow.ZIndex = 12
	totalRow.Parent = bodyScroll

	local totalBox = Instance.new("Frame")
	totalBox.Name = "TotalBox"
	totalBox.Size = UDim2.fromScale(1, 1)
	totalBox.BackgroundColor3 = C.BG_DARK
	totalBox.ZIndex = 12
	totalBox.Parent = totalRow
	UiTheme.styleCard(totalBox, C.GOLD, 10, 2)

	local totalLeft = Instance.new("TextLabel")
	totalLeft.Size = UDim2.new(0.52, -12, 1, 0)
	totalLeft.Position = UDim2.fromOffset(12, 0)
	totalLeft.BackgroundTransparency = 1
	totalLeft.Font = UiTheme.FONT_DISPLAY
	totalLeft.Text = "TOTAL RUBBLE"
	totalLeft.TextColor3 = C.GOLD
	totalLeft.TextSize = 14
	totalLeft.TextXAlignment = Enum.TextXAlignment.Left
	totalLeft.ZIndex = 13
	totalLeft.Parent = totalBox
	UiTheme.addTextStroke(totalLeft, 2)

	local totalRight = Instance.new("TextLabel")
	totalRight.Size = UDim2.new(0.46, -12, 1, 0)
	totalRight.Position = UDim2.fromScale(0.54, 0)
	totalRight.BackgroundTransparency = 1
	totalRight.Font = UiTheme.FONT_ARCADE
	totalRight.Text = "+0 RBL"
	totalRight.TextColor3 = C.GOLD
	totalRight.TextSize = 19
	totalRight.TextXAlignment = Enum.TextXAlignment.Right
	totalRight.ZIndex = 13
	totalRight.Parent = totalBox
	UiTheme.addTextStroke(totalRight, 2.5)

	local offerBtn = Instance.new("TextButton")
	offerBtn.Name = "Offer2xButton"
	offerBtn.Size = UDim2.fromScale(0.35, 1)
	offerBtn.Position = UDim2.fromScale(0.65, 0)
	offerBtn.Font = UiTheme.FONT_DISPLAY
	offerBtn.Text = "2x RUN ("
		.. UiTheme.formatRobux(UiTheme.getDisplayPriceRobux("prod_2x_this_run"))
		.. ")"
	offerBtn.TextColor3 = Color3.fromRGB(246, 232, 255)
	offerBtn.TextSize = 14
	offerBtn.Visible = false
	offerBtn.ZIndex = 13
	offerBtn.Parent = totalRow
	UiTheme.styleRobuxButton(offerBtn, 10)
	offerBtn.TextScaled = true
	UiTheme.addTextStroke(offerBtn, 2)
	offerBtn.Activated:Connect(function()
		UiTheme.promptMonetizationItem("prod_2x_this_run", callbacks.onNotice, offerBtn)
	end)

	-- Active Demolition Contracts box with AutomaticSize.Y, capped to 2 closest contracts (Rows 2, 3)
	local contractsBox = Instance.new("Frame")
	contractsBox.Name = "ContractsProgress"
	contractsBox.LayoutOrder = 4
	contractsBox.Size = UDim2.fromScale(1, 0)
	contractsBox.AutomaticSize = Enum.AutomaticSize.Y
	contractsBox.BackgroundColor3 = C.CARD_ROW
	contractsBox.ZIndex = 12
	contractsBox.Parent = bodyScroll
	UiTheme.styleCard(contractsBox, C.BORDER_SUBTLE, 10, 1.5)

	local contractsLayout = Instance.new("UIListLayout")
	contractsLayout.Padding = UDim.new(0, UiLayout.RUN_END.CONTRACT_LIST_GAP)
	contractsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contractsLayout.Parent = contractsBox

	UiTheme.addPadding(contractsBox, 2, 10, 2, 10)

	-- Pinned Bottom CTA Footer (never collides with contractsBox — Row 3)
	local ctaRow = Instance.new("Frame")
	ctaRow.Name = "CtaRow"
	ctaRow.Size = UDim2.new(1, -28, 0, UiLayout.RUN_END.CTA_HEIGHT)
	ctaRow.Position =
		UDim2.new(0, 14, 1, -(UiLayout.RUN_END.CTA_HEIGHT + UiLayout.RUN_END.CTA_BOTTOM_MARGIN))
	ctaRow.BackgroundTransparency = 1
	ctaRow.ZIndex = 12
	ctaRow.Parent = modal

	local flyBtn = Instance.new("TextButton")
	flyBtn.Name = "FlyAgainButton"
	flyBtn.Size = UDim2.fromScale(0.485, 1)
	flyBtn.Text = ""
	flyBtn.ZIndex = 12
	flyBtn.Parent = ctaRow
	-- FP5 item 318: Fly Again sits large, green, and right for muscle memory.
	flyBtn.Position = UDim2.fromScale(Ftue.FLY_AGAIN_X_SCALE, 0)
	UiTheme.styleButton(flyBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 12)

	local flyTitle = Instance.new("TextLabel")
	flyTitle.Size = UDim2.new(1, -12, 0, 22)
	flyTitle.Position = UDim2.fromOffset(6, 4)
	flyTitle.BackgroundTransparency = 1
	flyTitle.Font = UiTheme.FONT_ARCADE
	flyTitle.Text = "FLY AGAIN"
	flyTitle.TextColor3 = C.TEXT_WHITE
	flyTitle.TextSize = 19
	flyTitle.ZIndex = 13
	flyTitle.Parent = flyBtn
	UiTheme.addTextStroke(flyTitle, 2.5)

	local flySub = Instance.new("TextLabel")
	flySub.Size = UDim2.new(1, -12, 0, 12)
	flySub.Position = UDim2.fromOffset(6, 28)
	flySub.BackgroundTransparency = 1
	flySub.Font = UiTheme.FONT_BOLD
	flySub.Text = "Normal run • fresh seed"
	flySub.TextColor3 = Color3.fromRGB(220, 255, 232)
	flySub.TextSize = 10
	flySub.ZIndex = 13
	flySub.Parent = flyBtn

	-- FP5 items 310/311: one path for tap, R key, and gamepad A.
	local function doFlyAgain()
		backdrop.Visible = false
		UiTheme.setModalBlur(false)
		if lastHadPodium and callbacks.onRaceRematch ~= nil then
			callbacks.onRaceRematch()
		else
			callbacks.onFlyAgain(lastWasCotD)
		end
	end

	flyBtn.Activated:Connect(doFlyAgain)

	local hubBtn = Instance.new("TextButton")
	hubBtn.Name = "HubUpgradesButton"
	hubBtn.Size = UDim2.fromScale(0.485, 1)
	hubBtn.Position = UDim2.fromScale(0, 0)
	hubBtn.Text = ""
	hubBtn.ZIndex = 12
	hubBtn.Parent = ctaRow
	UiTheme.styleButton(hubBtn, C.BLUE, Color3.fromRGB(150, 206, 255), 12)

	local hubTitle = Instance.new("TextLabel")
	hubTitle.Size = UDim2.new(1, -12, 0, 22)
	hubTitle.Position = UDim2.fromOffset(6, 4)
	hubTitle.BackgroundTransparency = 1
	hubTitle.Font = UiTheme.FONT_ARCADE
	hubTitle.Text = "HUB / UPGRADES"
	hubTitle.TextColor3 = C.TEXT_WHITE
	hubTitle.TextSize = 17
	hubTitle.ZIndex = 13
	hubTitle.Parent = hubBtn
	UiTheme.addTextStroke(hubTitle, 2.5)

	local hubSub = Instance.new("TextLabel")
	hubSub.Size = UDim2.new(1, -12, 0, 12)
	hubSub.Position = UDim2.fromOffset(6, 28)
	hubSub.BackgroundTransparency = 1
	hubSub.Font = UiTheme.FONT_BOLD
	hubSub.Text = "Rocket Garage & Hub"
	hubSub.TextColor3 = Color3.fromRGB(205, 226, 255)
	hubSub.TextSize = 10
	hubSub.ZIndex = 13
	hubSub.Parent = hubBtn

	-- Fix Pass 4 rows 5/6: Daily Course end screens get an explicit
	-- SWITCH TO NORMAL RUN CTA (Fly Again retries the Daily Course, labeled).
	local switchBtn = Instance.new("TextButton")
	switchBtn.Name = "SwitchToNormalButton"
	switchBtn.Size = UDim2.fromScale(0.34, 1)
	switchBtn.Position = UDim2.fromScale(0.33, 0)
	switchBtn.Text = ""
	switchBtn.Visible = false
	switchBtn.ZIndex = 12
	switchBtn.Parent = ctaRow
	UiTheme.styleButton(switchBtn, C.CYAN_DARK, Color3.fromRGB(170, 232, 255), 12)

	local switchTitle = Instance.new("TextLabel")
	switchTitle.Size = UDim2.new(1, -10, 0, 22)
	switchTitle.Position = UDim2.fromOffset(5, 4)
	switchTitle.BackgroundTransparency = 1
	switchTitle.Font = UiTheme.FONT_DISPLAY
	switchTitle.Text = "BACK TO NORMAL RUNS"
	switchTitle.TextColor3 = C.TEXT_WHITE
	switchTitle.TextSize = 12
	switchTitle.TextScaled = true
	switchTitle.ZIndex = 13
	switchTitle.Parent = switchBtn
	UiTheme.addTextStroke(switchTitle, 2)

	local switchSub = Instance.new("TextLabel")
	switchSub.Size = UDim2.new(1, -10, 0, 12)
	switchSub.Position = UDim2.fromOffset(5, 28)
	switchSub.BackgroundTransparency = 1
	switchSub.Font = UiTheme.FONT_BOLD
	switchSub.Text = "Exit Daily Course"
	switchSub.TextColor3 = Color3.fromRGB(205, 240, 255)
	switchSub.TextSize = 10
	switchSub.ZIndex = 13
	switchSub.Parent = switchBtn

	switchBtn.Activated:Connect(function()
		backdrop.Visible = false
		UiTheme.setModalBlur(false)
		callbacks.onFlyAgain(false)
	end)

	local upgradePill = Instance.new("TextLabel")
	upgradePill.Name = "UpgradeReadyPill"
	upgradePill.Size = UDim2.fromOffset(124, 22)
	upgradePill.AnchorPoint = Vector2.new(1, 0.5)
	upgradePill.Position = UDim2.new(1, -6, 0, 0)
	upgradePill.BackgroundColor3 = C.CRIMSON
	upgradePill.Font = UiTheme.FONT_DISPLAY
	upgradePill.Text = "● UPGRADE READY!"
	upgradePill.TextColor3 = C.TEXT_WHITE
	upgradePill.TextSize = 12
	upgradePill.Visible = false
	upgradePill.ZIndex = 16
	upgradePill.Parent = hubBtn
	UiTheme.addCorner(upgradePill, 10)
	UiTheme.addStroke(upgradePill, C.GOLD, 1.5)

	TweenService:Create(
		upgradePill,
		TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Size = UDim2.fromOffset(132, 24) }
	):Play()

	hubBtn.Activated:Connect(function()
		backdrop.Visible = false
		UiTheme.setModalBlur(false)
		callbacks.onGoHubUpgrades()
	end)

	local function populateContracts(
		profile: { [string]: any }?,
		completions: any,
		overrideActive: any
	)
		for _, child in contractsBox:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		-- Filter valid completions only (fixes Row 2: zero "Contract (+0 RBL)" placeholders)
		local validCompletions: { { title: string, reward: number } } = {}
		if type(completions) == "table" then
			for _, comp in completions do
				if type(comp) == "table" then
					local cTitle = if type(comp.title) == "string" and comp.title ~= ""
						then comp.title
						elseif type(comp.label) == "string" and comp.label ~= "" then comp.label
						else ""
					local cReward = if type(comp.rewardRubble) == "number"
						then comp.rewardRubble
						elseif type(comp.reward) == "number" then comp.reward
						else 0
					if cTitle ~= "" and cReward > 0 then
						table.insert(validCompletions, { title = cTitle, reward = cReward })
					end
				end
			end
		end

		if #validCompletions > 0 then
			local doneLabel = Instance.new("Frame")
			doneLabel.Name = "CompletedContractBanner"
			doneLabel.LayoutOrder = 0
			doneLabel.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.CONTRACT_BANNER_HEIGHT)
			doneLabel.BackgroundColor3 = C.GREEN_DARK
			doneLabel.ZIndex = 13
			doneLabel.Parent = contractsBox
			UiTheme.addCorner(doneLabel, 6)
			UiTheme.addStroke(doneLabel, C.GREEN, 1.5)

			local txt = Instance.new("TextLabel")
			txt.Size = UDim2.new(1, -10, 1, 0)
			txt.Position = UDim2.fromOffset(5, 0)
			txt.BackgroundTransparency = 1
			txt.Font = UiTheme.FONT_DISPLAY
			txt.Text = string.format(
				"CONTRACT COMPLETE! %s (%s)",
				validCompletions[1].title,
				UiTheme.formatRubbleDelta(validCompletions[1].reward)
			)
			txt.TextColor3 = Color3.fromRGB(172, 255, 204)
			txt.TextSize = 11
			txt.TextTruncate = Enum.TextTruncate.AtEnd
			txt.ZIndex = 14
			txt.Parent = doneLabel
		end

		-- Collect valid active contracts, sort closest-to-completion, cap to 2 (v2.3 Row 18)
		local validActive: { { title: string, prog: number, target: number, ratio: number } } = {}
		local contracts = if type(overrideActive) == "table" and #overrideActive > 0
			then overrideActive
			elseif
				profile ~= nil and type(profile.ActiveContracts) == "table"
			then profile.ActiveContracts
			else {}
		for _, c in contracts do
			if type(c) == "table" then
				local cTitle = if type(c.title) == "string" and c.title ~= ""
					then c.title
					elseif type(c.label) == "string" and c.label ~= "" then c.label
					else ""
				local target = if type(c.target) == "number" and c.target > 0 then c.target else 0
				local prog = if type(c.progress) == "number" then c.progress else 0
				if cTitle ~= "" and target > 0 then
					table.insert(validActive, {
						title = cTitle,
						prog = prog,
						target = target,
						ratio = math.clamp(prog / target, 0, 1),
					})
				end
			end
		end

		table.sort(validActive, function(a, b)
			return a.ratio > b.ratio
		end)

		local shownCount = math.min(2, #validActive)
		for idx = 1, shownCount do
			local c = validActive[idx]
			local row = Instance.new("Frame")
			row.Name = "ContractRow_" .. tostring(idx)
			row.LayoutOrder = idx
			row.Size = UDim2.new(1, 0, 0, UiLayout.RUN_END.CONTRACT_ROW_HEIGHT)
			row.BackgroundTransparency = 1
			row.ZIndex = 13
			row.Parent = contractsBox

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(0.62, 1)
			lbl.BackgroundTransparency = 1
			lbl.Font = UiTheme.FONT_BOLD
			lbl.Text = string.format(
				"%s: %d/%d",
				c.title,
				math.min(math.floor(c.target), math.floor(c.prog)),
				math.floor(c.target)
			)
			lbl.TextColor3 = C.TEXT_WHITE
			lbl.TextSize = 11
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
			barFill.Size = UDim2.fromScale(c.ratio, 1)
			barFill.BackgroundColor3 = C.GREEN
			barFill.BorderSizePixel = 0
			barFill.ZIndex = 15
			barFill.Parent = barBg
			UiTheme.addCorner(barFill, 4)
		end

		contractsBox.Visible = shownCount > 0 or #validCompletions > 0
	end

	local function clearPodiumRows()
		for _, child in podiumRows:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for _, child in podiumBox:GetChildren() do
			if child:IsA("Frame") and child.Name == "PodiumEmoteRow" then
				child:Destroy()
			end
		end
	end

	local function populatePodium(podium: any)
		clearPodiumRows()
		if type(podium) ~= "table" then
			podiumBox.Visible = false
			lastHadPodium = false
			return
		end
		lastHadPodium = true
		podiumBox.Visible = true

		local function displayNameFor(entry: { [string]: any }): string
			local nm = tostring(entry.name or "Racer")
			if entry.isBot == true then
				return nm
			end
			return "@" .. nm
		end

		if podium.mode == "team_2v2" then
			if podium.winnerTeamId == "red" then
				podiumTitle.Text = "RED TEAM WINS!"
			elseif podium.winnerTeamId == "blue" then
				podiumTitle.Text = "BLUE TEAM WINS!"
			else
				podiumTitle.Text = "2v2 RACE COMPLETE!"
			end
			if type(podium.teams) == "table" and #podium.teams >= 2 then
				local redScore = 0
				local blueScore = 0
				for _, teamRow in podium.teams do
					if teamRow.teamId == "red" then
						redScore = teamRow.score or 0
					elseif teamRow.teamId == "blue" then
						blueScore = teamRow.score or 0
					end
				end
				local totalsLbl = Instance.new("TextLabel")
				totalsLbl.Name = "PodiumTeamTotals"
				totalsLbl.LayoutOrder = 0
				totalsLbl.Size = UDim2.new(1, 0, 0, 18)
				totalsLbl.BackgroundTransparency = 1
				totalsLbl.Font = UiTheme.FONT_DISPLAY
				totalsLbl.Text = string.format(
					"RED %s  -  BLUE %s",
					UiTheme.formatNumber(redScore),
					UiTheme.formatNumber(blueScore)
				)
				totalsLbl.TextColor3 = C.TEXT_WHITE
				totalsLbl.TextSize = 13
				totalsLbl.ZIndex = 13
				totalsLbl.Parent = podiumRows
				UiTheme.addTextStroke(totalsLbl, 1.5)
			end
		else
			local topEntry = if type(podium.entries) == "table" then podium.entries[1] else nil
			if topEntry ~= nil then
				podiumTitle.Text = string.format("🏆 %s WINS!", displayNameFor(topEntry))
			else
				podiumTitle.Text = "RACE COMPLETE - PODIUM RESULTS!"
			end
		end

		local myRank = if type(podium.myRank) == "number" then podium.myRank else nil
		if type(podium.entries) == "table" then
			for idx, entry in podium.entries do
				local rowFrame = Instance.new("Frame")
				rowFrame.Name = "PodiumRow_" .. tostring(idx)
				rowFrame.LayoutOrder = idx
				rowFrame.Size = UDim2.new(1, 0, 0, if idx >= 1 and 3 >= idx then 54 else 24)
				rowFrame.BackgroundColor3 = if entry.rank == myRank
					then Color3.fromRGB(74, 58, 16)
					else C.CARD_ROW
				rowFrame.ZIndex = 13
				rowFrame.Parent = podiumRows
				UiTheme.addCorner(rowFrame, 6)

				local medal = if entry.rank == 1
					then "🥇"
					elseif entry.rank == 2 then "🥈"
					elseif entry.rank == 3 then "🥉"
					else "  "
				-- Row 59: real player avatar headshot per podium row (bots
				-- get a robot chip -- bot userIds are negative placeholders).
				local entryUserId = if type(entry.userId) == "number"
					then math.floor(entry.userId)
					else 0
				if entryUserId > 0 and entry.isBot ~= true then
					local avatar = Instance.new("ImageLabel")
					avatar.Name = "PodiumAvatar"
					avatar.Size = UDim2.fromOffset(22, 22)
					avatar.Position = UDim2.fromOffset(4, 1)
					avatar.BackgroundTransparency = 1
					avatar.ScaleType = Enum.ScaleType.Fit
					avatar.ZIndex = 14
					avatar.Parent = rowFrame
					UiTheme.addCorner(avatar, 6)
					task.spawn(function()
						local okThumb, thumb = pcall(function()
							return Players:GetUserThumbnailAsync(
								entryUserId,
								Enum.ThumbnailType.HeadShot,
								Enum.ThumbnailSize.Size48x48
							)
						end)
						if okThumb and type(thumb) == "string" and avatar.Parent ~= nil then
							avatar.Image = thumb
						end
					end)
				else
					local botChip = Instance.new("TextLabel")
					botChip.Name = "PodiumBotChip"
					botChip.Size = UDim2.fromOffset(22, 22)
					botChip.Position = UDim2.fromOffset(4, 1)
					botChip.BackgroundTransparency = 1
					botChip.Font = UiTheme.FONT_DISPLAY
					botChip.Text = "🤖"
					botChip.TextSize = 15
					botChip.TextScaled = true
					botChip.ZIndex = 14
					botChip.Parent = rowFrame
				end
				-- Item 139: 3D rocket (skin/trail identity) hovering behind
				-- the top-3 avatars on the podium results screen.
				local skinNow = if type(entry.equippedSkin) == "string"
					then entry.equippedSkin
					else ""
				local trailNow = if type(entry.equippedTrail) == "string"
					then entry.equippedTrail
					else ""
				if idx >= 1 and 3 >= idx then
					local vp = Instance.new("ViewportFrame")
					vp.Name = "PodiumRocket3D"
					vp.Size = UDim2.fromOffset(76, 48)
					vp.Position = UDim2.fromOffset(28, 3)
					vp.BackgroundTransparency = 0.45
					vp.Ambient = Color3.fromRGB(196, 212, 236)
					vp.LightColor = Color3.fromRGB(255, 248, 232)
					vp.LightDirection = Vector3.new(-0.8, -0.7, -1.0)
					vp.ZIndex = 13
					vp.Parent = rowFrame
					local vpWorld = Instance.new("WorldModel")
					vpWorld.Parent = vp
					local vpCam = Instance.new("Camera")
					vpCam.FieldOfView = 55
					vpCam.CFrame = CFrame.lookAt(Vector3.new(7, 3.5, 9), Vector3.zero)
					vpCam.Parent = vp
					vp.CurrentCamera = vpCam
					local podLevels = if type(entry.levels) == "table"
						then entry.levels
						else TrackSystem.defaultLevels()
					local podMorph = TrackSystem.computeMorph(podLevels)
					local podCondemn = if type(entry.condemnLevel) == "number"
						then math.floor(entry.condemnLevel)
						else 0
					local podModel, podRoot =
						RocketVisuals.buildModularChassis(vpWorld, podMorph, skinNow, podCondemn)
					RocketVisuals.pivotModularChassis(
						podModel,
						podRoot,
						CFrame.Angles(0, math.rad(38), 0)
					)
				end
				local left = Instance.new("TextLabel")
				local isTop3 = idx >= 1 and 3 >= idx
				left.Size = UDim2.new(0.58, -32, 1, 0)
				left.Position = UDim2.fromOffset(30, 0)
				if isTop3 then
					left.Size = UDim2.new(0.5, -108, 0, 26)
					left.Position = UDim2.fromOffset(108, 0)
				end
				left.BackgroundTransparency = 1
				left.Font = UiTheme.FONT_BOLD
				-- FP5 item 121: Total Rocket Power badge on every Podium row.
				local powerSuffix = ""
				if type(entry.powerBadge) == "string" and entry.powerBadge ~= "" then
					powerSuffix = " \u{2022} " .. (entry.powerBadge :: string)
				end
				left.Text = string.format(
					"%s#%d %s - %s dmg%s",
					medal,
					entry.rank or idx,
					displayNameFor(entry),
					UiTheme.formatNumber(entry.score or 0),
					powerSuffix
				)
				left.TextColor3 = C.TEXT_WHITE
				left.TextSize = 12
				left.TextScaled = true
				left.TextXAlignment = Enum.TextXAlignment.Left
				left.TextTruncate = Enum.TextTruncate.AtEnd
				left.ZIndex = 14
				left.Parent = rowFrame
				UiTheme.addTextStroke(left, 1.5)

				if isTop3 then
					local skinTrailLbl = Instance.new("TextLabel")
					skinTrailLbl.Name = "PodiumSkinTrail"
					skinTrailLbl.Size = UDim2.new(0.5, -108, 0, 20)
					skinTrailLbl.Position = UDim2.fromOffset(108, 28)
					skinTrailLbl.BackgroundTransparency = 1
					skinTrailLbl.Font = UiTheme.FONT_BOLD
					local skinText = if skinNow ~= "" then skinNow else "stock skin"
					local trailText = if trailNow ~= "" then trailNow else "stock trail"
					skinTrailLbl.Text = string.format("SKIN %s - TRAIL %s", skinText, trailText)
					local trailVis = CosmeticShop.trailVisual(trailNow)
					if trailVis ~= nil and #trailVis.colorsRgb >= 1 then
						local tc = trailVis.colorsRgb[1]
						skinTrailLbl.TextColor3 =
							Color3.fromRGB(math.floor(tc[1]), math.floor(tc[2]), math.floor(tc[3]))
					else
						skinTrailLbl.TextColor3 = C.TEXT_MUTED
					end
					skinTrailLbl.TextSize = 11
					skinTrailLbl.TextScaled = true
					skinTrailLbl.TextXAlignment = Enum.TextXAlignment.Left
					skinTrailLbl.TextTruncate = Enum.TextTruncate.AtEnd
					skinTrailLbl.ZIndex = 14
					skinTrailLbl.Parent = rowFrame
					UiTheme.addTextStroke(skinTrailLbl, 1.5)
				end

				local right = Instance.new("TextLabel")
				right.Size = UDim2.new(0.42, -8, 1, 0)
				right.Position = UDim2.fromScale(0.58, 0)
				right.BackgroundTransparency = 1
				right.Font = UiTheme.FONT_DISPLAY
				local bonus = entry.placementBonus or 0
				local rightText = if bonus > 0
					then string.format(
						"%d cores - %s",
						entry.coresStolen or 0,
						UiTheme.formatRubbleDelta(bonus)
					)
					elseif entry.dnf == true then string.format(
						"%d cores - DNF",
						entry.coresStolen or 0
					)
					else string.format("%d cores stolen", entry.coresStolen or 0)
				right.Text = rightText
				right.TextColor3 = if bonus > 0 then C.GOLD else C.TEXT_MUTED
				right.TextSize = 12
				right.TextScaled = true
				right.TextXAlignment = Enum.TextXAlignment.Right
				right.TextTruncate = Enum.TextTruncate.AtEnd
				right.ZIndex = 14
				right.Parent = rowFrame
				UiTheme.addTextStroke(right, 1.5)
			end
		end

		if type(podium.badges) == "table" then
			local layoutOrder = 20
			for _, badge in podium.badges do
				layoutOrder += 1
				local badgeLbl = Instance.new("TextLabel")
				badgeLbl.Name = "PodiumBadge_" .. tostring(badge.kind or "BADGE")
				badgeLbl.LayoutOrder = layoutOrder
				badgeLbl.Size = UDim2.new(1, 0, 0, 20)
				badgeLbl.BackgroundColor3 = Color3.fromRGB(64, 48, 12)
				badgeLbl.Font = UiTheme.FONT_DISPLAY
				badgeLbl.Text = string.format(
					"★ %s: %s (%s)",
					tostring(badge.kind or "BADGE"),
					displayNameFor(badge),
					tostring(badge.detail or "")
				)
				badgeLbl.TextColor3 = C.GOLD
				badgeLbl.TextSize = 12
				badgeLbl.TextScaled = true
				badgeLbl.TextTruncate = Enum.TextTruncate.AtEnd
				badgeLbl.ZIndex = 13
				badgeLbl.Parent = podiumRows
				UiTheme.addCorner(badgeLbl, 6)
				UiTheme.addTextStroke(badgeLbl, 1.5)
			end
		end

		podiumFairLabel.Text = tostring(podium.fairPlayTag or "Fair Play: Equalized")
			.. " - Emergency Refuel + 2x This Run off in races"

		-- Item 140: distinct Race Superlatives so 2nd/3rd place get a shoutout.
		if type(podium.superlatives) == "table" then
			local supOrder = 40
			for _, sup in podium.superlatives do
				supOrder += 1
				local supLbl = Instance.new("TextLabel")
				supLbl.Name = "PodiumSuperlative_" .. tostring(sup.kind or "SUPERLATIVE")
				supLbl.LayoutOrder = supOrder
				supLbl.Size = UDim2.new(1, 0, 0, 20)
				supLbl.BackgroundColor3 = Color3.fromRGB(20, 42, 64)
				supLbl.Font = UiTheme.FONT_DISPLAY
				supLbl.Text = string.format(
					"★ %s: %s (%s)",
					tostring(sup.label or sup.kind or "SUPERLATIVE"),
					displayNameFor(sup),
					tostring(sup.detail or "")
				)
				supLbl.TextColor3 = Color3.fromRGB(140, 220, 255)
				supLbl.TextSize = 12
				supLbl.TextScaled = true
				supLbl.TextTruncate = Enum.TextTruncate.AtEnd
				supLbl.ZIndex = 13
				supLbl.Parent = podiumRows
				UiTheme.addCorner(supLbl, 6)
				UiTheme.addTextStroke(supLbl, 1.5)
			end
		end

		-- Item 144: 5-second REMATCH VOTE bar from podium consent counts.
		local rematchNeededNow = if type(podium.rematchNeeded) == "number"
			then math.floor(podium.rematchNeeded)
			else 0
		local rematchConsentNow = if type(podium.rematchConsentCount) == "number"
			then math.floor(podium.rematchConsentCount)
			else 0
		rematchBarBg.Visible = rematchNeededNow > 0
		if rematchBarBg.Visible then
			rematchBarLabel.Text = string.format(
				"REMATCH VOTE %d/%d READY - TAP FLY AGAIN!",
				rematchConsentNow,
				rematchNeededNow
			)
			rematchBarFill.Size = UDim2.fromScale(
				RaceDepth.rematchBarFraction(rematchConsentNow, rematchNeededNow),
				1
			)
			rematchWindowFill.Size = UDim2.fromScale(1, 0)
			TweenService:Create(
				rematchWindowFill,
				TweenInfo.new(balance.RACES.REMATCH_VOTE_SECONDS, Enum.EasingStyle.Linear),
				{ Size = UDim2.fromScale(0, 0) }
			):Play()
		end

		-- Row 80: quick emote pings for the lobby.
		local emoteRow = Instance.new("Frame")
		emoteRow.Name = "PodiumEmoteRow"
		emoteRow.LayoutOrder = 5
		emoteRow.Size = UDim2.new(1, 0, 0, 36)
		emoteRow.BackgroundTransparency = 1
		emoteRow.ZIndex = 13
		emoteRow.Parent = podiumBox
		local emoteLayout = Instance.new("UIListLayout")
		emoteLayout.FillDirection = Enum.FillDirection.Horizontal
		emoteLayout.Padding = UDim.new(0, 6)
		emoteLayout.Parent = emoteRow
		-- Item 147: 4 one-tap Quick-Chat Reactions (safe preset strings).
		for _, qc in RaceDepth.QUICK_CHAT_LABELS do
			local emoteBtn = Instance.new("TextButton")
			emoteBtn.Name = "QuickChat_" .. qc.text
			emoteBtn.Size = UDim2.new(1 / 4, -6, 1, 0)
			emoteBtn.Font = UiTheme.FONT_DISPLAY
			emoteBtn.Text = qc.label
			emoteBtn.TextColor3 = C.TEXT_WHITE
			emoteBtn.TextSize = 13
			emoteBtn.ZIndex = 14
			emoteBtn.Parent = emoteRow
			UiTheme.styleButton(emoteBtn, C.CYAN_DARK, C.CYAN, 8)
			UiTheme.addTextStroke(emoteBtn, 1.5)
			local emoteText = qc.text
			emoteBtn.Activated:Connect(function()
				if callbacks.onRaceEmote ~= nil then
					callbacks.onRaceEmote(emoteText)
				else
					callbacks.onNotice(emoteText)
				end
			end)
		end
	end

	return {
		root = backdrop,
		showEmergencyRefuel = function(
			isCotD: boolean,
			onDone: () -> (),
			curDist: number?,
			bestDist: number?,
			curChain: number?,
			endReason: string?
		)
			if isCotD then
				onDone()
				return
			end
			refuelNonce += 1
			refuelShownAt = os.clock()
			local myNonce = refuelNonce
			modal.Visible = false
			local countdown = math.max(1, balance.EMERGENCY_REFUEL.COUNTDOWN_SECONDS)
			local livePrice = UiTheme.getDisplayPriceRobux(
				"prod_emergency_refuel",
				balance.EMERGENCY_REFUEL.PRICE_ROBUX
			)
			-- Fix Pass 4 rows 4/7/8: reason-specific title, exact restore
			-- fractions + live Robux price, and the exact-value line.
			refuelTitle.Text = if endReason == "integrity"
				then "HULL SHATTERED — CONTINUE?"
				elseif endReason == "fuel" then "FUEL EMPTY — CONTINUE?"
				else "1x EMERGENCY REFUEL?"
			refuelSub.Text = CurrencyFormat.emergencyRefuelRestoreText(
				balance.EMERGENCY_REFUEL.FUEL_RESTORE_FRACTION,
				balance.EMERGENCY_REFUEL.HULL_RESTORE_FRACTION,
				livePrice
			) .. " (Non-qualifying)"
			-- FP5 item 204: near-miss PB/milestone copy wins when this
			-- run ended within 300m of a goal.
			local nearMissLine = CurrencyFormat.nearMissRefuelLine(
				curDist or 0,
				bestDist or 0,
				balance.EMERGENCY_REFUEL.NEAR_MISS_GAP_METERS
			)
			refuelValue.Text = if nearMissLine ~= nil
				then nearMissLine
				else CurrencyFormat.emergencyRefuelValueLine(
					curChain or 1,
					curDist or 0,
					bestDist or 0
				)
			refuelBuyBtn.Text = "CONTINUE — " .. UiTheme.formatRobux(livePrice)
			refuelOverlay.Visible = true
			backdrop.Visible = true
			UiTheme.setModalBlur(true, 14)

			refuelScale.Scale = 0.86
			TweenService:Create(
				refuelScale,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			):Play()

			refuelBarFill.Size = UDim2.fromScale(1, 1)
			TweenService:Create(
				refuelBarFill,
				TweenInfo.new(countdown, Enum.EasingStyle.Linear),
				{ Size = UDim2.fromScale(0, 1) }
			):Play()

			local finished = false
			local conn: RBXScriptConnection? = nil
			local function finish()
				if finished or refuelNonce ~= myNonce then
					return
				end
				finished = true
				if conn ~= nil then
					conn:Disconnect()
					conn = nil
				end
				refuelOverlay.Visible = false
				onDone()
			end

			-- Row 8: Activated fires reliably on both mobile touch & mouse to advance immediately
			conn = refuelSkipBtn.Activated:Connect(function()
				-- FP5 item 317: 0.5s anti-accidental-tap guard on SKIP.
				if not Ftue.refuelTapAllowed(os.clock() - refuelShownAt) then
					return
				end
				finish()
			end)

			task.spawn(function()
				for sec = countdown, 1, -1 do
					if finished or refuelNonce ~= myNonce then
						return
					end
					refuelSkipBtn.Text = string.format("SKIP (%ds)", sec)
					task.wait(1.0)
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
			lastFinalRubble = finalRubble
			-- FP5 item 201: starter popup button (Run 3 settle only).
			starterBtn.Visible = res.starterPackPopup == true
			if res.starterPackPopup == true then
				starterTitle.Text = "STARTER PACK "
					.. UiTheme.formatRobux(UiTheme.getDisplayPriceRobux("prod_starter_pack"))
					.. " — 3X VALUE!"
			end

			local racePodium = if type(res.racePodium) == "table" then res.racePodium else nil
			-- Fix Pass 4 rows 5/6: mode pill + labeled Fly Again / Switch CTAs.
			if racePodium ~= nil then
				modePill.Text = "MULTIPLAYER RACE - "
					.. tostring(racePodium.fairPlayTag or "Fair Play")
				modePill.BackgroundColor3 = C.ORANGE_DARK
				modePill.TextColor3 = C.GOLD
				modePillStroke.Color = C.GOLD
				flyBtn.Size = UDim2.fromScale(0.485, 1)
				flyBtn.Position = UDim2.fromScale(Ftue.FLY_AGAIN_X_SCALE, 0)
				flySub.Text = "Race rematch - same lobby"
				switchBtn.Visible = false
				hubBtn.Size = UDim2.fromScale(0.485, 1)
				hubBtn.Position = UDim2.fromScale(0, 0)
			elseif lastWasCotD then
				modePill.Text = "DAILY COURSE • LOANER — Emergency Refuel disabled"
				modePill.BackgroundColor3 = C.ORANGE_DARK
				modePill.TextColor3 = C.GOLD
				modePillStroke.Color = C.GOLD
				flyBtn.Size = UDim2.fromScale(0.32, 1)
				flyBtn.Position = UDim2.fromScale(0.68, 0)
				flySub.Text = "Daily Course • Loaner"
				switchBtn.Visible = true
				hubBtn.Size = UDim2.fromScale(0.32, 1)
				hubBtn.Position = UDim2.fromScale(0, 0)
			else
				modePill.Text = "NORMAL RUN"
				modePill.BackgroundColor3 = C.CARD_DARK
				modePill.TextColor3 = C.CYAN
				modePillStroke.Color = C.CYAN
				flyBtn.Size = UDim2.fromScale(0.485, 1)
				flyBtn.Position = UDim2.fromScale(Ftue.FLY_AGAIN_X_SCALE, 0)
				flySub.Text = "Normal run • fresh seed"
				switchBtn.Visible = false
				hubBtn.Size = UDim2.fromScale(0.485, 1)
				hubBtn.Position = UDim2.fromScale(0, 0)
			end

			flyTitle.Text = "FLY AGAIN"
			if lastWasCotD and racePodium == nil then
				-- FP5 item 245: 1-tap Daily Course retry, explicitly labelled.
				flyTitle.Text = "RETRY DAILY COURSE"
			end
			if racePodium ~= nil then
				headerTitle.Text = "RACE COMPLETE - PODIUM RESULTS!"
				highlightBadge.Visible = false
				flyTitle.Text = "REMATCH"
			elseif res.isNewPB == true then
				flyTitle.Text = "FLY AGAIN"
				highlightBadge.Visible = true
				highlightBadge.BackgroundColor3 = C.GREEN
				local pbDelta = if type(res.pbDistanceDelta) == "number"
					then res.pbDistanceDelta
					else 0
				if pbDelta > 0 then
					highlightBadge.Text = string.format(
						"★ NEW PERSONAL BEST! %sm (+%sm vs. prev PB!)",
						UiTheme.formatNumber(dist),
						UiTheme.formatNumber(pbDelta)
					)
				else
					highlightBadge.Text = "★ NEW PERSONAL BEST! "
						.. UiTheme.formatNumber(dist)
						.. "m"
				end
			elseif maxChain >= 3 then
				highlightBadge.Visible = true
				highlightBadge.BackgroundColor3 = C.GOLD
				highlightBadge.Text = string.format("★ MAX DESTRUCTION CHAIN %dx!", maxChain)
			elseif bestHit >= 20 then
				highlightBadge.Visible = true
				highlightBadge.BackgroundColor3 = C.ORANGE
				highlightBadge.Text =
					string.format("★ BEST STRUCTURE HIT: %s!", UiTheme.formatRubbleDelta(bestHit))
			else
				highlightBadge.Visible = false
			end

			-- FP4 rows 50/51: ledger lines quote the server's exact breakdown
			-- (band-attributed damage at 100 dmg = 1 RBL base, band distance).
			local distRubble = if type(summary.distanceRubble) == "number"
				then summary.distanceRubble
				else math.floor(dist * balance.PAYOUT.DISTANCE_RUBBLE_PER_METER + 0.5)
			local dmgRubble = if type(summary.damageRubble) == "number"
				then summary.damageRubble
				else math.floor(dmg * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE + 0.5)
			local coresSmashed = if type(summary.coresDestroyed) == "number"
				then summary.coresDestroyed
				else 0
			distRight.Text = string.format(
				"%sm  (%s)",
				UiTheme.formatNumber(dist),
				UiTheme.formatRubbleDelta(distRubble)
			)
			dmgLeft.Text = string.format("Damage (Chain %dx, 100=1 RBL)", maxChain)
			dmgLeft.TextScaled = true
			dmgRight.Text = string.format(
				"%s  (%s)",
				UiTheme.formatNumber(dmg),
				UiTheme.formatRubbleDelta(dmgRubble)
			)
			coresRight.Text =
				string.format("%d Cores • %s", coresSmashed, UiTheme.formatRubbleDelta(pickups))

			local condMult = if profile ~= nil
					and type(profile.CondemnMultiplier) == "number"
				then profile.CondemnMultiplier
				else 1.0
			local friendTag = ""
			if res.friendBonusActive == true then
				local pct = if type(res.friendBonusPercent) == "number"
					then math.floor(res.friendBonusPercent)
					else math.floor((balance.PAYOUT.FRIEND_BONUS_MULT - 1.0) * 100 + 0.5)
				friendTag = string.format(" +%d%% PLAY WITH FRIENDS", pct)
			end
			local firstWinTag = if type(res.firstWinBonusRubble) == "number"
					and res.firstWinBonusRubble > 0
				then " FIRST WIN 2x!"
				else ""
			-- FP5 item 304: name the Run 1 floor so the ledger adds up.
			local guaranteeTag = ""
			if
				type(summary.firstRunGuaranteeRubble) == "number"
				and summary.firstRunGuaranteeRubble > 0
			then
				guaranteeTag = string.format(" FIRST RUN +%d RBL!", summary.firstRunGuaranteeRubble)
			end
			multRight.Text =
				string.format("%.2fx%s%s%s", condMult, friendTag, firstWinTag, guaranteeTag)

			-- Next Milestone bar (v2.3 Row 243)
			local bestD = if profile ~= nil and type(profile.BestDistance) == "number"
				then math.max(dist, profile.BestDistance)
				else dist
			-- FP4 rows 42/43/44: Daily Course runs track today's participation
			-- reward in this box; normal runs show the real distance ladder
			-- (or the milestone just unlocked by this run).
			if lastWasCotD then
				local bestToday = if type(res.cotdBestDistanceToday) == "number"
					then res.cotdBestDistanceToday
					elseif
						profile ~= nil and type(profile.CotDBestDistance) == "number"
					then profile.CotDBestDistance
					else dist
				local partDist = if type(res.cotdParticipationDistance) == "number"
					then res.cotdParticipationDistance
					else balance.COTD.PARTICIPATION_DISTANCE_METERS
				local partRubble = if type(res.cotdParticipationRubble) == "number"
					then res.cotdParticipationRubble
					else balance.COTD.PARTICIPATION_RUBBLE
				local partClaimed = (
					type(res.cotdParticipationReward) == "number"
					and res.cotdParticipationReward > 0
				) or bestToday >= partDist
				if partClaimed then
					milestoneLbl.Text = string.format(
						"DAILY COURSE TODAY: %sm / %sm — +%s RBL CLAIMED",
						UiTheme.formatNumber(bestToday),
						UiTheme.formatNumber(partDist),
						UiTheme.formatNumber(partRubble)
					)
				else
					milestoneLbl.Text = string.format(
						"DAILY COURSE TODAY: %sm / %sm — Beat %sm today for +%s RBL!",
						UiTheme.formatNumber(bestToday),
						UiTheme.formatNumber(partDist),
						UiTheme.formatNumber(partDist),
						UiTheme.formatNumber(partRubble)
					)
				end
				milestoneBarFill.Size =
					UDim2.fromScale(math.clamp(bestToday / math.max(1, partDist), 0, 1), 1)
			elseif type(res.newMilestones) == "table" and #res.newMilestones > 0 then
				local ms = res.newMilestones[1]
				local msName = if type(ms) == "table" and type(ms.name) == "string"
					then ms.name
					else "Milestone"
				local msReward = if type(ms) == "table"
						and type(ms.rewardRubble) == "number"
					then ms.rewardRubble
					else 0
				milestoneLbl.Text = string.format(
					"MILESTONE UNLOCKED: %s (+%s RBL)!",
					msName,
					UiTheme.formatNumber(msReward)
				)
				milestoneBarFill.Size = UDim2.fromScale(1, 1)
			else
				-- FP5 item 239: always an achievable next rung on the
				-- 500/1,000/1,750/2,500/4,000/6,000/10,000m ladder (then
				-- +5,000m steps) — never stuck on one distant cap.
				local rungNow = Retention.nextMilestoneRung(bestD)
				local rewardMs = MetaSystem.getNextDistanceMilestone(bestD)
				if rewardMs ~= nil and rewardMs.target == rungNow then
					milestoneLbl.Text = string.format(
						"NEXT MILESTONE: %sm / %sm — %s (+%s RBL)",
						UiTheme.formatNumber(bestD),
						UiTheme.formatNumber(rungNow),
						rewardMs.name,
						UiTheme.formatNumber(rewardMs.rewardRubble)
					)
				else
					milestoneLbl.Text = string.format(
						"NEXT MILESTONE: %sm / %sm",
						UiTheme.formatNumber(bestD),
						UiTheme.formatNumber(rungNow)
					)
				end
				milestoneBarFill.Size =
					UDim2.fromScale(math.clamp(bestD / math.max(1, rungNow), 0, 1), 1)
			end

			-- Fix Pass 4 rows 9/10: 2x THIS RUN shown ONLY on genuinely standout
			-- runs, its bonus is locked to the final post-multiplier total
			-- (server doubleThisRunBonusRubble), and it stays hidden until the
			-- odometer count-up below finishes so the numbers always match.
			local show2x = res.offer2xThisRun == true and finalRubble > 0 and racePodium == nil
			local doubleBonus = if type(res.doubleThisRunBonusRubble) == "number"
				then res.doubleThisRunBonusRubble
				else finalRubble
			local doublePrice = if type(res.doubleThisRunPriceRobux) == "number"
				then res.doubleThisRunPriceRobux
				else balance.MONETIZATION.prod_2x_this_run.priceRobux
			doublePrice = UiTheme.getDisplayPriceRobux("prod_2x_this_run", doublePrice)
			offerBtn.Visible = false
			if show2x then
				totalBox.Size = UDim2.fromScale(0.63, 1)
				offerBtn.Text = CurrencyFormat.formatDoubleThisRunButton(doubleBonus, doublePrice)
			else
				totalBox.Size = UDim2.fromScale(1, 1)
			end

			populateContracts(profile, res.contractCompletions, res.activeContracts)
			populatePodium(racePodium)

			-- FP4 rows 45/46: never light UPGRADE READY! for a maxed player.
			local canUpgrade = res.hasAffordableUpgrade == true and res.allUpgradesMaxed ~= true
			local isFirstEnd = summary.isFirstRun == true
			upgradePill.Visible = canUpgrade
				or (
					isFirstEnd
					and res.allUpgradesMaxed ~= true
					and res.hasPurchasableUpgrade ~= false
				)
			upgradePill.Text = if isFirstEnd then "▼ TAP TO UPGRADE!" else "● UPGRADE READY!"
			local goalSub = Retention.sessionGoal(profile)
			hubSub.Text = if canUpgrade
				then "Upgrade Ready in Garage!"
				elseif goalSub ~= nil then (goalSub :: Retention.SessionGoal).text
				else "Rocket Garage & Hub"

			refuelOverlay.Visible = false
			-- Row 96: always open at the top stats, never auto-scrolled past them.
			bodyScroll.CanvasPosition = Vector2.new(0, 0)
			modal.Visible = true
			backdrop.Visible = true
			UiTheme.setModalBlur(true, 14)

			-- Pop-in modal entrance + staggered stat row reveal (Row 12)
			modalScale.Scale = 0.86
			TweenService:Create(
				modalScale,
				TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			):Play()

			for idx, rowFrame in statRowFrames do
				rowFrame.Visible = false
				task.delay(idx * 0.06, function()
					if backdrop.Visible then
						rowFrame.Visible = true
					end
				end)
			end

			-- Rolling odometer Rubble count-up animation (Row 12)
			odometerNonce += 1
			local myOdo = odometerNonce
			totalRight.Text = "+0 RBL"
			task.spawn(function()
				local steps = 16
				for i = 1, steps do
					if odometerNonce ~= myOdo or not backdrop.Visible then
						return
					end
					local eased = 1 - ((1 - (i / steps)) ^ 2)
					local val = math.floor(finalRubble * eased + 0.5)
					totalRight.Text = UiTheme.formatRubbleDelta(val)
					if callbacks.onOdometerTick ~= nil and (i % 2 == 1) then
						callbacks.onOdometerTick()
					end
					task.wait(0.04)
				end
				if odometerNonce == myOdo then
					totalRight.Text = UiTheme.formatRubbleDelta(finalRubble)
					if show2x and backdrop.Visible then
						offerBtn.Visible = true
					end
				end
			end)
		end,
		hideEmergencyRefuel = function()
			refuelNonce += 1
			refuelOverlay.Visible = false
		end,
		-- FP5 item 203: live doubling animation on 2x purchase.
		animateDoubleThisRun = function(bonusRubble: number)
			odometerNonce += 1
			local myOdo = odometerNonce
			local fromVal = lastFinalRubble
			local toVal = fromVal + math.max(0, math.floor(bonusRubble))
			offerBtn.Visible = false
			totalLeft.Text = "TOTAL RUBBLE x2!"
			task.spawn(function()
				local steps = 14
				for i = 1, steps do
					if odometerNonce ~= myOdo or not backdrop.Visible then
						return
					end
					local eased = 1 - ((1 - (i / steps)) ^ 2)
					local val = math.floor(fromVal + (toVal - fromVal) * eased + 0.5)
					totalRight.Text = UiTheme.formatRubbleDelta(val)
					if callbacks.onOdometerTick ~= nil and (i % 2 == 1) then
						callbacks.onOdometerTick()
					end
					task.wait(0.05)
				end
				if odometerNonce == myOdo then
					totalRight.Text = UiTheme.formatRubbleDelta(toVal)
				end
			end)
		end,
		flyAgain = function()
			if backdrop.Visible then
				doFlyAgain()
			end
		end,
		hide = function()
			odometerNonce += 1
			refuelNonce += 1
			refuelOverlay.Visible = false
			backdrop.Visible = false
			UiTheme.setModalBlur(false)
		end,
	}
end

return RunEndSurface
