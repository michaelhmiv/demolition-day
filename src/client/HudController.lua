--!strict
--[[
	HudController — phone-first UI for Demolition Day.

	Honors BRIEF §2, §5 L2/L3/L4, §8, §9D.9:
	- Tap targets >= 48px on phone layouts, readable typography, zero ads.
	- During a shot: ONLY three persistent HUD items are visible:
	  1. Destruction % of current field
	  2. Rubble earned this shot
	  3. Combo state
	- Transient milestone toasts (25/50/75/95%) and shot-end summary card.
	- Between shots: quick-access bar for Two-Track Upgrades (Projectile + Launcher
	  side by side), Districts, CONDEMN, Tower of the Day, Codes, and §8 Shop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BalanceConfig = require(Shared:WaitForChild("BalanceConfig"))

local buyProjFn = Remotes:WaitForChild("BuyProjectileUpgrade") :: RemoteFunction
local buyLaunchFn = Remotes:WaitForChild("BuyLauncherUpgrade") :: RemoteFunction
local unlockDistFn = Remotes:WaitForChild("UnlockDistrict") :: RemoteFunction
local selectDistFn = Remotes:WaitForChild("SelectDistrict") :: RemoteFunction
local condemnFn = Remotes:WaitForChild("CondemnCity") :: RemoteFunction
local redeemCodeFn = Remotes:WaitForChild("RedeemCode") :: RemoteFunction
local startDailyFn = Remotes:WaitForChild("StartDailyTower") :: RemoteFunction
local purchaseIntentEvent = Remotes:WaitForChild("PurchaseProductIntent") :: RemoteEvent

local HudController = {}

local shotHudFrame: Frame? = nil
local hubBarFrame: Frame? = nil
local modalFrame: Frame? = nil
local shotSummaryFrame: Frame? = nil
local toastLabel: TextLabel? = nil

local destPctLabel: TextLabel? = nil
local shotRubbleLabel: TextLabel? = nil
local comboLabel: TextLabel? = nil
local balanceLabel: TextLabel? = nil

local currentProfile: { [string]: any } = {}
local shotRubbleAccum = 0
local comboCount = 0
local inLaneMode = false
local onModeToggle: ((boolean) -> ())? = nil
local onRefreshState: (() -> ())? = nil

local function makeCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function makeButton(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	bg: Color3
): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bg
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextScaled = true
	btn.Text = text
	btn.AutoButtonColor = true
	btn.Parent = parent
	makeCorner(btn, 10)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = btn
	return btn
end

function HudController.showToast(msg: string)
	local lbl = toastLabel
	if lbl == nil then
		return
	end
	lbl.Text = msg
	lbl.Visible = true
	task.delay(2.0, function()
		if lbl.Text == msg then
			lbl.Visible = false
		end
	end)
end

function HudController.updateProfile(profile: { [string]: any })
	currentProfile = profile
	if balanceLabel ~= nil then
		local condemnTag = if (profile.CondemnLevel or 0) > 0
			then string.format(
				"  |  C%d (%.2fx)",
				profile.CondemnLevel,
				profile.CondemnMultiplier or 1
			)
			else ""
		balanceLabel.Text = string.format("Rubble: %d%s", profile.Rubble or 0, condemnTag)
	end
end

-- Enforces BRIEF §2: during a shot ONLY Destruction %, Rubble-this-shot, and Combo are shown.
function HudController.setShotActive(active: boolean)
	if shotHudFrame ~= nil then
		shotHudFrame.Visible = active
	end
	if hubBarFrame ~= nil then
		hubBarFrame.Visible = not active
	end
	if modalFrame ~= nil and active then
		modalFrame.Visible = false
	end
	if shotSummaryFrame ~= nil and active then
		shotSummaryFrame.Visible = false
	end
	if active then
		shotRubbleAccum = 0
		comboCount = 0
		if destPctLabel ~= nil then
			destPctLabel.Text = "0.0%"
		end
		if shotRubbleLabel ~= nil then
			shotRubbleLabel.Text = "+0 Rubble"
		end
		if comboLabel ~= nil then
			comboLabel.Text = "Combo x1"
		end
	end
end

function HudController.onImpactResolved(payload: { [string]: any })
	local pct = (payload.destructionPercent :: number?) or 0
	local gained = (payload.popupRubble :: number?) or 0
	if gained > 0 then
		shotRubbleAccum += gained
		comboCount += 1
	end
	if destPctLabel ~= nil then
		destPctLabel.Text = string.format("%.1f%%", pct)
	end
	if shotRubbleLabel ~= nil then
		shotRubbleLabel.Text = string.format("+%d Rubble", shotRubbleAccum)
	end
	if comboLabel ~= nil then
		comboLabel.Text = string.format("Combo x%d", math.max(1, comboCount))
	end
end

function HudController.onShotEnded(payload: { [string]: any })
	local payout = payload.payout :: { [string]: any }
	local milestones = payout.milestonesHit :: { number }
	if #milestones > 0 then
		HudController.showToast(
			string.format(
				"MILESTONE %d%%! +%d Rubble",
				milestones[#milestones],
				payout.milestoneRubble
			)
		)
	end

	local frame = shotSummaryFrame
	if frame == nil then
		return
	end
	for _, c in frame:GetChildren() do
		if c:IsA("TextLabel") or c:IsA("TextButton") then
			c:Destroy()
		end
	end

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -20, 0, 44)
	title.Position = UDim2.fromOffset(10, 10)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 220, 64)
	title.Text = string.format("%.1f%% DESTROYED!", payload.destructionPercent or 0)
	title.Parent = frame

	local details = Instance.new("TextLabel")
	details.Size = UDim2.new(1, -20, 0, 110)
	details.Position = UDim2.fromOffset(10, 58)
	details.BackgroundTransparency = 1
	details.Font = Enum.Font.GothamMedium
	details.TextSize = 18
	details.TextWrapped = true
	details.TextColor3 = Color3.fromRGB(238, 242, 248)
	details.Text = string.format(
		"Destruction: +%d  |  Milestones: +%d\nDistance (%.0f studs): +%d\nTOTAL: +%d Rubble",
		payout.destructionRubble or 0,
		payout.milestoneRubble or 0,
		payload.carryDistance or 0,
		payout.distanceRubble or 0,
		payout.totalRubble or 0
	)
	details.Parent = frame

	local nextBtn = makeButton(
		frame,
		"NEXT SHOT",
		UDim2.new(0.44, 0, 0, 50),
		UDim2.new(0.04, 0, 1, -62),
		Color3.fromRGB(52, 178, 86)
	)
	nextBtn.MouseButton1Click:Connect(function()
		frame.Visible = false
	end)

	local upgBtn = makeButton(
		frame,
		"UPGRADES",
		UDim2.new(0.44, 0, 0, 50),
		UDim2.new(0.52, 0, 1, -62),
		Color3.fromRGB(48, 134, 224)
	)
	upgBtn.MouseButton1Click:Connect(function()
		frame.Visible = false
		HudController.openUpgradesModal()
	end)

	frame.Visible = true
end

local function clearModal(titleText: string): Frame?
	local frame = modalFrame
	if frame == nil then
		return nil
	end
	for _, c in frame:GetChildren() do
		if not c:IsA("UICorner") then
			c:Destroy()
		end
	end
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -70, 0, 44)
	title.Position = UDim2.fromOffset(14, 8)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.Text = titleText
	title.Parent = frame

	local closeBtn = makeButton(
		frame,
		"X",
		UDim2.fromOffset(48, 48),
		UDim2.new(1, -56, 0, 6),
		Color3.fromRGB(196, 56, 56)
	)
	closeBtn.MouseButton1Click:Connect(function()
		frame.Visible = false
	end)

	frame.Visible = true
	return frame
end

function HudController.openUpgradesModal()
	local frame = clearModal("UPGRADES (TWO TRACKS)")
	if frame == nil then
		return
	end
	local pTier = (currentProfile.ProjectileTier :: number?) or 1
	local lTier = (currentProfile.LauncherTier :: number?) or 1
	local curP = BalanceConfig.getProjectile(pTier)
	local curL = BalanceConfig.getLauncher(lTier)
	local nextP = if pTier < #BalanceConfig.PROJECTILES
		then BalanceConfig.PROJECTILES[pTier + 1]
		else nil
	local nextL = if lTier < #BalanceConfig.LAUNCHERS
		then BalanceConfig.LAUNCHERS[lTier + 1]
		else nil

	local pText = if nextP ~= nil
		then string.format(
			"PROJECTILE\n%s -> %s\nCost: %d Rubble",
			curP.name,
			nextP.name,
			nextP.cost
		)
		else string.format("PROJECTILE\n%s (MAX)", curP.name)
	local pBtn = makeButton(
		frame,
		pText,
		UDim2.new(0.45, 0, 0, 120),
		UDim2.new(0.03, 0, 0, 70),
		Color3.fromRGB(204, 92, 48)
	)
	pBtn.MouseButton1Click:Connect(function()
		local res = buyProjFn:InvokeServer()
		if type(res) == "table" and res.ok then
			HudController.showToast("Projectile Upgraded!")
			if onRefreshState ~= nil then
				onRefreshState()
			end
			HudController.openUpgradesModal()
		else
			HudController.showToast("Need more Rubble!")
		end
	end)

	local lText = if nextL ~= nil
		then string.format("LAUNCHER\n%s -> %s\nCost: %d Rubble", curL.name, nextL.name, nextL.cost)
		else string.format("LAUNCHER\n%s (MAX)", curL.name)
	local lBtn = makeButton(
		frame,
		lText,
		UDim2.new(0.45, 0, 0, 120),
		UDim2.new(0.52, 0, 0, 70),
		Color3.fromRGB(48, 134, 214)
	)
	lBtn.MouseButton1Click:Connect(function()
		local res = buyLaunchFn:InvokeServer()
		if type(res) == "table" and res.ok then
			HudController.showToast("Launcher Upgraded!")
			if onRefreshState ~= nil then
				onRefreshState()
			end
			HudController.openUpgradesModal()
		else
			HudController.showToast("Need more Rubble!")
		end
	end)

	local condemnBtn = makeButton(
		frame,
		"CONDEMN CITY (+25% Permanent Rubble)",
		UDim2.new(0.94, 0, 0, 52),
		UDim2.new(0.03, 0, 0, 206),
		Color3.fromRGB(142, 58, 204)
	)
	condemnBtn.MouseButton1Click:Connect(function()
		local res = condemnFn:InvokeServer({ confirm = true })
		if type(res) == "table" and res.ok then
			HudController.showToast("CITY CONDEMNED! +25% Permanent Multiplier!")
			if onRefreshState ~= nil then
				onRefreshState()
			end
			frame.Visible = false
		else
			HudController.showToast("Max both tracks & Downtown to CONDEMN")
		end
	end)
end

function HudController.openDistrictsModal()
	local frame = clearModal("DISTRICTS & DAILY TOWER")
	if frame == nil then
		return
	end
	local unlocked = (currentProfile.UnlockedDistricts :: { [string]: boolean }?)
		or { suburbia = true }
	local selected = (currentProfile.SelectedDistrict :: string?) or "suburbia"

	for idx, dist in BalanceConfig.DISTRICTS do
		local isUnlocked = unlocked[dist.id] == true
		local label = if selected == dist.id
			then dist.name .. " (ACTIVE)"
			elseif isUnlocked then dist.name .. " (SELECT)"
			else string.format(
				"%s — %d Rubble (T%d/T%d)",
				dist.name,
				dist.unlockCost,
				dist.minProjectileTier,
				dist.minLauncherTier
			)
		local btn = makeButton(
			frame,
			label,
			UDim2.new(0.94, 0, 0, 48),
			UDim2.new(0.03, 0, 0, 62 + (idx - 1) * 54),
			if selected == dist.id
				then Color3.fromRGB(52, 168, 86)
				elseif isUnlocked then Color3.fromRGB(64, 114, 186)
				else Color3.fromRGB(88, 92, 102)
		)
		btn.MouseButton1Click:Connect(function()
			if isUnlocked then
				selectDistFn:InvokeServer({ districtId = dist.id })
				if onRefreshState ~= nil then
					onRefreshState()
				end
				frame.Visible = false
			else
				local res = unlockDistFn:InvokeServer({ districtId = dist.id })
				if type(res) == "table" and res.ok then
					HudController.showToast("Unlocked " .. dist.name .. "!")
					if onRefreshState ~= nil then
						onRefreshState()
					end
					frame.Visible = false
				else
					HudController.showToast("Requirements not met yet")
				end
			end
		end)
	end

	local dailyBtn = makeButton(
		frame,
		"TOWER OF THE DAY (Shared Seed)",
		UDim2.new(0.94, 0, 0, 50),
		UDim2.new(0.03, 0, 1, -60),
		Color3.fromRGB(224, 148, 36)
	)
	dailyBtn.MouseButton1Click:Connect(function()
		local res = startDailyFn:InvokeServer()
		if type(res) == "table" and res.ok then
			HudController.showToast("Tower of the Day Ready!")
			frame.Visible = false
		end
	end)
end

function HudController.openShopAndCodesModal()
	local frame = clearModal("SHOP & CODES")
	if frame == nil then
		return
	end
	-- BRIEF §8 items only (2x Rubble 149 R$, VIP 149 R$, Gold Skin 149 R$, Spark Trail 49 R$)
	local featured = { "double_rubble", "vip", "skin_gold", "trail_spark" }
	for i, itemId in featured do
		local item = BalanceConfig.MONETIZATION[itemId]
		if item ~= nil then
			local col = (i - 1) % 2
			local row = math.floor((i - 1) / 2)
			local btn = makeButton(
				frame,
				string.format("%s\n%d R$", item.name, item.robuxPrice),
				UDim2.new(0.45, 0, 0, 62),
				UDim2.new(0.03 + col * 0.49, 0, 0, 66 + row * 72),
				Color3.fromRGB(54, 152, 92)
			)
			btn.MouseButton1Click:Connect(function()
				purchaseIntentEvent:FireServer({ itemId = item.id })
			end)
		end
	end

	local codeBox = Instance.new("TextBox")
	codeBox.Size = UDim2.new(0.62, 0, 0, 48)
	codeBox.Position = UDim2.new(0.03, 0, 1, -62)
	codeBox.BackgroundColor3 = Color3.fromRGB(36, 40, 48)
	codeBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	codeBox.PlaceholderText = "Enter Code (e.g. LAUNCHDAY)"
	codeBox.Font = Enum.Font.GothamBold
	codeBox.TextSize = 16
	codeBox.Text = ""
	codeBox.Parent = frame
	makeCorner(codeBox, 10)

	local redeemBtn = makeButton(
		frame,
		"REDEEM",
		UDim2.new(0.3, 0, 0, 48),
		UDim2.new(0.67, 0, 1, -62),
		Color3.fromRGB(218, 146, 36)
	)
	redeemBtn.MouseButton1Click:Connect(function()
		local res = redeemCodeFn:InvokeServer({ code = codeBox.Text })
		if type(res) == "table" and res.ok then
			HudController.showToast("Code Redeemed!")
			codeBox.Text = ""
			if onRefreshState ~= nil then
				onRefreshState()
			end
		else
			HudController.showToast("Invalid or used code")
		end
	end)
end

function HudController.init(modeToggleCallback: (boolean) -> (), refreshCallback: () -> ())
	onModeToggle = modeToggleCallback
	onRefreshState = refreshCallback

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local screen = Instance.new("ScreenGui")
	screen.Name = "DemolitionDayHUD"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = false
	screen.Parent = playerGui

	-- Top Rubble balance pill (visible between shots)
	local bal = Instance.new("TextLabel")
	bal.Size = UDim2.fromOffset(260, 42)
	bal.Position = UDim2.new(0.5, -130, 0, 8)
	bal.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
	bal.BackgroundTransparency = 0.15
	bal.TextColor3 = Color3.fromRGB(255, 218, 66)
	bal.Font = Enum.Font.GothamBlack
	bal.TextScaled = true
	bal.Text = "Rubble: 0"
	bal.Parent = screen
	makeCorner(bal, 12)
	balanceLabel = bal

	-- Transient milestone/status toast
	local toast = Instance.new("TextLabel")
	toast.Size = UDim2.fromOffset(340, 44)
	toast.Position = UDim2.new(0.5, -170, 0, 60)
	toast.BackgroundColor3 = Color3.fromRGB(232, 138, 28)
	toast.TextColor3 = Color3.fromRGB(255, 255, 255)
	toast.Font = Enum.Font.GothamBlack
	toast.TextScaled = true
	toast.Visible = false
	toast.Parent = screen
	makeCorner(toast, 12)
	toastLabel = toast

	-- During-shot HUD: ONLY 3 persistent readouts (BRIEF §2)
	local shotHud = Instance.new("Frame")
	shotHud.Name = "ShotHUD"
	shotHud.Size = UDim2.fromOffset(360, 56)
	shotHud.Position = UDim2.new(0.5, -180, 0, 8)
	shotHud.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	shotHud.BackgroundTransparency = 0.2
	shotHud.Visible = false
	shotHud.Parent = screen
	makeCorner(shotHud, 12)
	shotHudFrame = shotHud

	local function makeShotStat(xScale: number, text: string, color: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(0.33, 1)
		l.Position = UDim2.fromScale(xScale, 0)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = color
		l.Text = text
		l.Parent = shotHud
		return l
	end
	destPctLabel = makeShotStat(0, "0.0%", Color3.fromRGB(255, 118, 72))
	shotRubbleLabel = makeShotStat(0.33, "+0 Rubble", Color3.fromRGB(255, 224, 68))
	comboLabel = makeShotStat(0.66, "Combo x1", Color3.fromRGB(92, 224, 255))

	-- Bottom phone-friendly action bar (tap targets >= 52px)
	local bar = Instance.new("Frame")
	bar.Name = "HubActionBar"
	bar.Size = UDim2.new(1, -24, 0, 62)
	bar.Position = UDim2.new(0, 12, 1, -72)
	bar.BackgroundTransparency = 1
	bar.Parent = screen
	hubBarFrame = bar

	local launchBtn = makeButton(
		bar,
		"LAUNCH RANGE",
		UDim2.new(0.24, -4, 0, 54),
		UDim2.fromOffset(0, 4),
		Color3.fromRGB(52, 178, 86)
	)
	launchBtn.MouseButton1Click:Connect(function()
		inLaneMode = not inLaneMode
		launchBtn.Text = if inLaneMode then "BACK TO HUB" else "LAUNCH RANGE"
		launchBtn.BackgroundColor3 = if inLaneMode
			then Color3.fromRGB(218, 124, 36)
			else Color3.fromRGB(52, 178, 86)
		if onModeToggle ~= nil then
			onModeToggle(inLaneMode)
		end
	end)

	local upgBtn = makeButton(
		bar,
		"UPGRADES",
		UDim2.new(0.24, -4, 0, 54),
		UDim2.new(0.25, 0, 0, 4),
		Color3.fromRGB(48, 134, 214)
	)
	upgBtn.MouseButton1Click:Connect(function()
		HudController.openUpgradesModal()
	end)

	local distBtn = makeButton(
		bar,
		"DISTRICTS",
		UDim2.new(0.24, -4, 0, 54),
		UDim2.new(0.50, 0, 0, 4),
		Color3.fromRGB(142, 72, 204)
	)
	distBtn.MouseButton1Click:Connect(function()
		HudController.openDistrictsModal()
	end)

	local shopBtn = makeButton(
		bar,
		"SHOP / CODES",
		UDim2.new(0.24, -4, 0, 54),
		UDim2.new(0.75, 0, 0, 4),
		Color3.fromRGB(204, 96, 48)
	)
	shopBtn.MouseButton1Click:Connect(function()
		HudController.openShopAndCodesModal()
	end)

	-- Shared modal container
	local modal = Instance.new("Frame")
	modal.Name = "Modal"
	modal.Size = UDim2.fromOffset(420, 340)
	modal.Position = UDim2.new(0.5, -210, 0.5, -170)
	modal.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
	modal.Visible = false
	modal.Parent = screen
	makeCorner(modal, 14)
	modalFrame = modal

	-- Shot summary card
	local summary = Instance.new("Frame")
	summary.Name = "ShotSummary"
	summary.Size = UDim2.fromOffset(380, 240)
	summary.Position = UDim2.new(0.5, -190, 0.5, -120)
	summary.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
	summary.Visible = false
	summary.Parent = screen
	makeCorner(summary, 14)
	shotSummaryFrame = summary
end

return HudController
