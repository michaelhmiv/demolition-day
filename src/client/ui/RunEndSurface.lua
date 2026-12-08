--!strict
--[[
	RunEndSurface — Surface 2/4 per approved mockup `renders/mockups/02_run_end.png` (§9D.13).

	Shows §6.11 breakdown, conditional NEW PERSONAL BEST! pill, Contract completion
	toast, conditional 2x This Run (25 R$) standout-run offer, instant FLY AGAIN
	(0 walk-back), and HUB / UPGRADES with pulsing red '!' dot when an upgrade
	is affordable.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))

local UiTheme = require(script.Parent.UiTheme)

local RunEndSurface = {}

export type RunEndCallbacks = {
	onFlyAgain: (boolean) -> (),
	onGoHubUpgrades: () -> (),
	onNotice: (string) -> (),
}

export type RunEndHandle = {
	root: Frame,
	show: ({ [string]: any }, { [string]: any }?) -> (),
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

function RunEndSurface.create(parent: Instance, callbacks: RunEndCallbacks): RunEndHandle
	local C = UiTheme.COLORS
	local lastWasCotD = false

	local backdrop = Instance.new("Frame")
	backdrop.Name = "RunEndSurface"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = C.BG_DARK
	backdrop.BackgroundTransparency = 0.25
	backdrop.Visible = false
	backdrop.ZIndex = 10
	backdrop.Parent = parent

	local modal = Instance.new("Frame")
	modal.Name = "Modal"
	modal.Size = UDim2.new(0.72, 0, 0.88, 0)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.BackgroundColor3 = C.PANEL_NAVY
	modal.ZIndex = 11
	modal.Parent = backdrop
	UiTheme.addCorner(modal, 18)
	UiTheme.addStroke(modal, C.BORDER_SUBTLE, 2)

	-- Top Header Banner
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 62)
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
	headerTitle.TextSize = 24
	headerTitle.TextScaled = true
	headerTitle.ZIndex = 13
	headerTitle.Parent = header

	-- Body container
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, -48, 1, -76)
	body.Position = UDim2.fromOffset(24, 70)
	body.BackgroundTransparency = 1
	body.ZIndex = 12
	body.Parent = modal

	-- Conditional NEW PERSONAL BEST! pill
	local pbBadge = Instance.new("TextLabel")
	pbBadge.Name = "NewPBBadge"
	pbBadge.Size = UDim2.fromOffset(220, 30)
	pbBadge.Position = UDim2.fromOffset(0, 4)
	pbBadge.BackgroundColor3 = C.GOLD
	pbBadge.Font = UiTheme.FONT_BOLD
	pbBadge.Text = "NEW PERSONAL BEST!"
	pbBadge.TextColor3 = C.TEXT_DARK
	pbBadge.TextSize = 14
	pbBadge.Visible = false
	pbBadge.ZIndex = 13
	pbBadge.Parent = body
	UiTheme.addCorner(pbBadge, 8)

	-- Breakdown rows
	local rowsFrame = Instance.new("Frame")
	rowsFrame.Name = "BreakdownRows"
	rowsFrame.Size = UDim2.new(1, 0, 0, 148)
	rowsFrame.Position = UDim2.fromOffset(0, 42)
	rowsFrame.BackgroundTransparency = 1
	rowsFrame.ZIndex = 12
	rowsFrame.Parent = body

	local function makeRow(idx: number, leftText: string): (TextLabel, TextLabel)
		local y = (idx - 1) * 36
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, 0, 34)
		row.Position = UDim2.fromOffset(0, y)
		row.BackgroundTransparency = 1
		row.ZIndex = 12
		row.Parent = rowsFrame

		local left = Instance.new("TextLabel")
		left.Size = UDim2.new(0.54, 0, 1, 0)
		left.BackgroundTransparency = 1
		left.Font = UiTheme.FONT_BOLD
		left.Text = leftText
		left.TextColor3 = C.TEXT_MUTED
		left.TextSize = 16
		left.TextXAlignment = Enum.TextXAlignment.Left
		left.ZIndex = 13
		left.Parent = row

		local right = Instance.new("TextLabel")
		right.Size = UDim2.new(0.46, 0, 1, 0)
		right.Position = UDim2.fromScale(0.54, 0)
		right.BackgroundTransparency = 1
		right.Font = UiTheme.FONT_BOLD
		right.Text = "0"
		right.TextColor3 = C.TEXT_WHITE
		right.TextSize = 16
		right.TextXAlignment = Enum.TextXAlignment.Left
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

	-- Highlighted Total Rubble Box
	local totalBox = Instance.new("Frame")
	totalBox.Name = "TotalBox"
	totalBox.Size = UDim2.new(1, 0, 0, 52)
	totalBox.Position = UDim2.fromOffset(0, 198)
	totalBox.BackgroundColor3 = C.BG_DARK
	totalBox.ZIndex = 12
	totalBox.Parent = body
	UiTheme.addCorner(totalBox, 10)
	UiTheme.addStroke(totalBox, C.GOLD, 2)

	local totalLeft = Instance.new("TextLabel")
	totalLeft.Size = UDim2.new(0.54, -14, 1, 0)
	totalLeft.Position = UDim2.fromOffset(14, 0)
	totalLeft.BackgroundTransparency = 1
	totalLeft.Font = UiTheme.FONT_BOLD
	totalLeft.Text = "TOTAL RUBBLE EARNED"
	totalLeft.TextColor3 = C.GOLD
	totalLeft.TextSize = 18
	totalLeft.TextXAlignment = Enum.TextXAlignment.Left
	totalLeft.ZIndex = 13
	totalLeft.Parent = totalBox

	local totalRight = Instance.new("TextLabel")
	totalRight.Size = UDim2.new(0.46, -14, 1, 0)
	totalRight.Position = UDim2.fromScale(0.54, 0)
	totalRight.BackgroundTransparency = 1
	totalRight.Font = UiTheme.FONT_BOLD
	totalRight.Text = "+0 RUBBLE"
	totalRight.TextColor3 = C.GOLD
	totalRight.TextSize = 22
	totalRight.TextXAlignment = Enum.TextXAlignment.Right
	totalRight.ZIndex = 13
	totalRight.Parent = totalBox

	-- Conditional Callout Row (Contract Complete + 2x This Run Offer)
	local calloutRow = Instance.new("Frame")
	calloutRow.Name = "CalloutRow"
	calloutRow.Size = UDim2.new(1, 0, 0, 54)
	calloutRow.Position = UDim2.fromOffset(0, 260)
	calloutRow.BackgroundTransparency = 1
	calloutRow.ZIndex = 12
	calloutRow.Parent = body

	local contractCard = Instance.new("Frame")
	contractCard.Name = "ContractCard"
	contractCard.Size = UDim2.new(0.485, 0, 1, 0)
	contractCard.BackgroundColor3 = C.GREEN_DARK
	contractCard.Visible = false
	contractCard.ZIndex = 12
	contractCard.Parent = calloutRow
	UiTheme.addCorner(contractCard, 10)
	UiTheme.addStroke(contractCard, C.GREEN, 2)

	local contractHead = Instance.new("TextLabel")
	contractHead.Size = UDim2.new(1, -18, 0, 18)
	contractHead.Position = UDim2.fromOffset(10, 6)
	contractHead.BackgroundTransparency = 1
	contractHead.Font = UiTheme.FONT_BOLD
	contractHead.Text = "CONTRACT COMPLETE!"
	contractHead.TextColor3 = Color3.fromRGB(130, 245, 165)
	contractHead.TextSize = 12
	contractHead.TextXAlignment = Enum.TextXAlignment.Left
	contractHead.ZIndex = 13
	contractHead.Parent = contractCard

	local contractBody = Instance.new("TextLabel")
	contractBody.Size = UDim2.new(1, -18, 0, 22)
	contractBody.Position = UDim2.fromOffset(10, 25)
	contractBody.BackgroundTransparency = 1
	contractBody.Font = UiTheme.FONT_MEDIUM
	contractBody.Text = ""
	contractBody.TextColor3 = C.TEXT_WHITE
	contractBody.TextSize = 13
	contractBody.TextTruncate = Enum.TextTruncate.AtEnd
	contractBody.TextXAlignment = Enum.TextXAlignment.Left
	contractBody.ZIndex = 13
	contractBody.Parent = contractCard

	local offerBtn = Instance.new("TextButton")
	offerBtn.Name = "Offer2xButton"
	offerBtn.Size = UDim2.new(0.485, 0, 1, 0)
	offerBtn.Position = UDim2.fromScale(0.515, 0)
	offerBtn.BackgroundColor3 = C.PURPLE_DARK
	offerBtn.Text = ""
	offerBtn.Visible = false
	offerBtn.ZIndex = 12
	offerBtn.Parent = calloutRow
	UiTheme.addCorner(offerBtn, 10)
	UiTheme.addStroke(offerBtn, Color3.fromRGB(204, 146, 255), 2)

	local offerHead = Instance.new("TextLabel")
	offerHead.Size = UDim2.new(1, -18, 0, 18)
	offerHead.Position = UDim2.fromOffset(10, 6)
	offerHead.BackgroundTransparency = 1
	offerHead.Font = UiTheme.FONT_BOLD
	offerHead.Text = "STANDOUT RUN OFFER"
	offerHead.TextColor3 = Color3.fromRGB(218, 178, 255)
	offerHead.TextSize = 12
	offerHead.TextXAlignment = Enum.TextXAlignment.Left
	offerHead.ZIndex = 13
	offerHead.Parent = offerBtn

	local offerBody = Instance.new("TextLabel")
	offerBody.Size = UDim2.new(1, -18, 0, 22)
	offerBody.Position = UDim2.fromOffset(10, 25)
	offerBody.BackgroundTransparency = 1
	offerBody.Font = UiTheme.FONT_BOLD
	offerBody.Text = "2x THIS RUN (+0 R) — 25 R$"
	offerBody.TextColor3 = C.TEXT_WHITE
	offerBody.TextSize = 14
	offerBody.TextXAlignment = Enum.TextXAlignment.Left
	offerBody.ZIndex = 13
	offerBody.Parent = offerBtn

	offerBtn.MouseButton1Click:Connect(function()
		UiTheme.promptMonetizationItem("prod_2x_this_run", callbacks.onNotice)
	end)

	-- Primary CTA Row: FLY AGAIN + HUB / UPGRADES (with pulsing '!' dot)
	local ctaRow = Instance.new("Frame")
	ctaRow.Name = "CtaRow"
	ctaRow.Size = UDim2.new(1, 0, 0, 82)
	ctaRow.Position = UDim2.new(0, 0, 1, -88)
	ctaRow.BackgroundTransparency = 1
	ctaRow.ZIndex = 12
	ctaRow.Parent = body

	local flyBtn = Instance.new("TextButton")
	flyBtn.Name = "FlyAgainButton"
	flyBtn.Size = UDim2.new(0.48, 0, 1, 0)
	flyBtn.BackgroundColor3 = C.GREEN
	flyBtn.Text = ""
	flyBtn.ZIndex = 12
	flyBtn.Parent = ctaRow
	UiTheme.addCorner(flyBtn, 14)
	UiTheme.addStroke(flyBtn, Color3.fromRGB(150, 250, 185), 2)

	local flyTitle = Instance.new("TextLabel")
	flyTitle.Size = UDim2.new(1, -16, 0, 38)
	flyTitle.Position = UDim2.fromOffset(8, 14)
	flyTitle.BackgroundTransparency = 1
	flyTitle.Font = UiTheme.FONT_BOLD
	flyTitle.Text = "FLY AGAIN"
	flyTitle.TextColor3 = C.TEXT_WHITE
	flyTitle.TextSize = 26
	flyTitle.ZIndex = 13
	flyTitle.Parent = flyBtn

	local flySub = Instance.new("TextLabel")
	flySub.Size = UDim2.new(1, -16, 0, 18)
	flySub.Position = UDim2.fromOffset(8, 54)
	flySub.BackgroundTransparency = 1
	flySub.Font = UiTheme.FONT_MEDIUM
	flySub.Text = "Instant fresh seed (0 walk-back)"
	flySub.TextColor3 = Color3.fromRGB(220, 255, 232)
	flySub.TextSize = 12
	flySub.ZIndex = 13
	flySub.Parent = flyBtn

	flyBtn.MouseButton1Click:Connect(function()
		backdrop.Visible = false
		callbacks.onFlyAgain(lastWasCotD)
	end)

	local hubBtn = Instance.new("TextButton")
	hubBtn.Name = "HubUpgradesButton"
	hubBtn.Size = UDim2.new(0.48, 0, 1, 0)
	hubBtn.Position = UDim2.fromScale(0.52, 0)
	hubBtn.BackgroundColor3 = C.BLUE
	hubBtn.Text = ""
	hubBtn.ZIndex = 12
	hubBtn.Parent = ctaRow
	UiTheme.addCorner(hubBtn, 14)
	UiTheme.addStroke(hubBtn, Color3.fromRGB(145, 198, 255), 2)

	local hubTitle = Instance.new("TextLabel")
	hubTitle.Size = UDim2.new(1, -16, 0, 36)
	hubTitle.Position = UDim2.fromOffset(8, 15)
	hubTitle.BackgroundTransparency = 1
	hubTitle.Font = UiTheme.FONT_BOLD
	hubTitle.Text = "HUB / UPGRADES"
	hubTitle.TextColor3 = C.TEXT_WHITE
	hubTitle.TextSize = 22
	hubTitle.ZIndex = 13
	hubTitle.Parent = hubBtn

	local hubSub = Instance.new("TextLabel")
	hubSub.Size = UDim2.new(1, -16, 0, 18)
	hubSub.Position = UDim2.fromOffset(8, 54)
	hubSub.BackgroundTransparency = 1
	hubSub.Font = UiTheme.FONT_MEDIUM
	hubSub.Text = "Upgrade affordable!"
	hubSub.TextColor3 = Color3.fromRGB(210, 232, 255)
	hubSub.TextSize = 12
	hubSub.ZIndex = 13
	hubSub.Parent = hubBtn

	-- Pulsing red '!' badge when an upgrade is affordable
	local pulseDot = Instance.new("TextLabel")
	pulseDot.Name = "AffordableDot"
	pulseDot.Size = UDim2.fromOffset(34, 34)
	pulseDot.AnchorPoint = Vector2.new(0.5, 0.5)
	pulseDot.Position = UDim2.new(1, -4, 0, 4)
	pulseDot.BackgroundColor3 = C.CRIMSON
	pulseDot.Font = UiTheme.FONT_BOLD
	pulseDot.Text = "!"
	pulseDot.TextColor3 = C.TEXT_WHITE
	pulseDot.TextSize = 20
	pulseDot.Visible = false
	pulseDot.ZIndex = 15
	pulseDot.Parent = hubBtn
	UiTheme.addCorner(pulseDot, 17)
	UiTheme.addStroke(pulseDot, C.GOLD, 2)

	local pulseTween = TweenService:Create(
		pulseDot,
		TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Size = UDim2.fromOffset(40, 40) }
	)

	hubBtn.MouseButton1Click:Connect(function()
		backdrop.Visible = false
		pulseTween:Cancel()
		callbacks.onGoHubUpgrades()
	end)

	return {
		root = backdrop,
		show = function(res: { [string]: any }, profile: { [string]: any }?)
			local summary = if type(res.summary) == "table" then res.summary else {}
			lastWasCotD = summary.isCotD == true

			headerTitle.Text = formatEndReason(summary.endReason)
			pbBadge.Visible = res.isNewPB == true

			local dist = if type(summary.distance) == "number" then summary.distance else 0
			local distR = math.floor(dist * balance.PAYOUT.DISTANCE_RUBBLE_PER_METER + 0.5)
			distRight.Text = string.format(
				"%s m  (+%s Rubble)",
				UiTheme.formatNumber(dist),
				UiTheme.formatNumber(distR)
			)

			local dmg = if type(summary.damageDealt) == "number" then summary.damageDealt else 0
			local maxChain = if type(summary.maxChainMultiplier) == "number"
				then summary.maxChainMultiplier
				else 1
			local dmgR = math.floor(dmg * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE + 0.5)
			dmgLeft.Text = string.format("Damage Dealt (Max Chain %dx)", math.max(1, maxChain))
			dmgRight.Text = string.format(
				"%s dmg  (+%s Rubble)",
				UiTheme.formatNumber(dmg),
				UiTheme.formatNumber(dmgR)
			)

			local pickupsR = if type(summary.bankedScorePickups) == "number"
				then summary.bankedScorePickups
				else 0
			pickupsRight.Text = string.format("+%s Rubble", UiTheme.formatNumber(pickupsR))

			local condemnMult = if type(profile) == "table"
					and type(profile.CondemnMultiplier) == "number"
				then profile.CondemnMultiplier
				else 1.0
			multRight.Text = string.format("x%.2f", condemnMult)

			local finalR = if type(summary.finalRubble) == "number" then summary.finalRubble else 0
			totalRight.Text = string.format("+%s RUBBLE", UiTheme.formatNumber(finalR))

			local completions = if type(res.contractCompletions) == "table"
				then res.contractCompletions
				else {}
			if #completions > 0 then
				local first = completions[1]
				local extra = if #completions > 1
					then string.format(" (+%d more)", #completions - 1)
					else ""
				contractBody.Text = string.format(
					"%s -> +%s Rubble%s",
					tostring(first.title or "Contract"),
					UiTheme.formatNumber((first.rewardRubble :: number?) or 0),
					extra
				)
				contractCard.Visible = true
			else
				contractCard.Visible = false
			end

			if res.offer2xThisRun == true and finalR > 0 then
				offerBody.Text = string.format(
					"2x THIS RUN (+%s R) — %d R$",
					UiTheme.formatNumber(finalR),
					balance.MONETIZATION.prod_2x_this_run.priceRobux
				)
				offerBtn.Visible = true
			else
				offerBtn.Visible = false
			end

			local affordable = res.hasAffordableUpgrade == true
			pulseDot.Visible = affordable
			hubSub.Text = if affordable then "Upgrade affordable!" else "Return to Hub"
			if affordable then
				pulseDot.Size = UDim2.fromOffset(34, 34)
				pulseTween:Play()
			else
				pulseTween:Cancel()
			end

			backdrop.Visible = true
		end,
		hide = function()
			backdrop.Visible = false
			pulseTween:Cancel()
		end,
	}
end

return RunEndSurface
