--!strict
--[[
	RunHudSurface — Surface 1/4 upgraded for Fix Pass 1 (#21-#32, #71, #95, #96, #100).

	- Respects GuiService:GetGuiInset() so topbar never overlaps Fuel (#21).
	- Disables default mobile Jump button during flight (#22).
	- Slim, semi-transparent capsules with icons for Fuel, Hull, Score (#23, #24).
	- Separate Run Score/Rubble from hidden-when-inactive Destruction Chain bar (#25, #95).
	- Floating live distance counter under Score (#26).
	- <=20% Fuel red pulse + '!' + screen-edge vignette (#27).
	- Hull damage flash + edge tint (#28).
	- Floating dynamic Steer Stick hiding label on first touch (#29).
	- THROTTLE & AIR-BRAKE with icons, active press states, thumb-arc spacing, speed/Mach (#30-#32).
	- Off-screen Fuel Cell chevron when fuel < 30% (#71).
	- Mid-run Demolition Contract toast (#96) + TAP TO LAUNCH preview overlay (#100).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UiTheme = require(script.Parent.UiTheme)

local RunHudSurface = {}

export type RunHudCallbacks = {
	onTouchSteer: (number, number) -> (),
	onTouchThrottle: (boolean) -> (),
	onTouchAirBrake: (boolean) -> (),
	onExitSpectate: () -> (),
	onTapToLaunch: (() -> ())?,
}

export type RunHudHandle = {
	root: Frame,
	spectateBar: Frame,
	setVisible: (boolean) -> (),
	updateTick: ({ [string]: any }) -> (),
	triggerDamageFlash: () -> (),
	triggerPickupFlash: (string) -> (),
	triggerChainDrop: () -> (),
	showContractToast: (string, number) -> (),
	showLaunchReady: (boolean) -> (),
	showSpectate: (string, number, number) -> (),
	hideSpectate: () -> (),
}

local function getSafeTopOffset(): number
	local insetTopLeft = GuiService:GetGuiInset()
	local base = math.max(insetTopLeft.Y, 56)
	return base + 8
end

local function setDefaultJumpButtonVisible(visible: boolean)
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local pg = player:FindFirstChild("PlayerGui")
	if pg == nil then
		return
	end
	local touchGui = pg:FindFirstChild("TouchGui")
	if touchGui == nil then
		return
	end
	local frame = touchGui:FindFirstChild("TouchControlFrame")
	if frame == nil then
		return
	end
	local jumpBtn = frame:FindFirstChild("JumpButton")
	if jumpBtn ~= nil and jumpBtn:IsA("GuiObject") then
		jumpBtn.Visible = visible
	end
end

function RunHudSurface.create(parent: Instance, callbacks: RunHudCallbacks): RunHudHandle
	local C = UiTheme.COLORS
	local topY = getSafeTopOffset()

	local root = Instance.new("Frame")
	root.Name = "RunHudSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = parent

	-- Screen-edge vignette overlays for low fuel (#27), impact damage (#28), pickup flash (#72)
	local vignette = Instance.new("Frame")
	vignette.Name = "EdgeVignette"
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundColor3 = C.CRIMSON
	vignette.BackgroundTransparency = 1
	vignette.ZIndex = 1
	vignette.Parent = root
	local vigStroke = UiTheme.addStroke(vignette, C.CRIMSON, 18)
	vigStroke.Transparency = 1

	-- 1) Top-Left: Slim semi-transparent FUEL capsule (#21, #23, #24, #27)
	local fuelCard = Instance.new("Frame")
	fuelCard.Name = "FuelCard"
	fuelCard.Size = UDim2.new(0.27, 0, 0, 42)
	fuelCard.Position = UDim2.new(0.02, 0, 0, topY)
	fuelCard.BackgroundColor3 = C.CARD_DARK
	fuelCard.BackgroundTransparency = 0.28
	fuelCard.ZIndex = 4
	fuelCard.Parent = root
	UiTheme.addCorner(fuelCard, 10)
	local fuelStroke = UiTheme.addStroke(fuelCard, C.ORANGE, 1.5)

	local fuelIcon = Instance.new("TextLabel")
	fuelIcon.Name = "Icon"
	fuelIcon.Size = UDim2.fromOffset(22, 22)
	fuelIcon.Position = UDim2.fromOffset(8, 3)
	fuelIcon.BackgroundColor3 = C.ORANGE
	fuelIcon.Font = UiTheme.FONT_BOLD
	fuelIcon.Text = "F"
	fuelIcon.TextColor3 = C.TEXT_DARK
	fuelIcon.TextSize = 13
	fuelIcon.ZIndex = 5
	fuelIcon.Parent = fuelCard
	UiTheme.addCorner(fuelIcon, 6)

	local fuelTitle = Instance.new("TextLabel")
	fuelTitle.Name = "Title"
	fuelTitle.Size = UDim2.new(0.45, 0, 0, 18)
	fuelTitle.Position = UDim2.fromOffset(34, 4)
	fuelTitle.BackgroundTransparency = 1
	fuelTitle.Font = UiTheme.FONT_BOLD
	fuelTitle.Text = "FUEL"
	fuelTitle.TextColor3 = Color3.fromRGB(255, 190, 108)
	fuelTitle.TextSize = 12
	fuelTitle.TextXAlignment = Enum.TextXAlignment.Left
	fuelTitle.ZIndex = 5
	fuelTitle.Parent = fuelCard

	local fuelWarn = Instance.new("TextLabel")
	fuelWarn.Name = "LowWarn"
	fuelWarn.Size = UDim2.fromOffset(18, 18)
	fuelWarn.Position = UDim2.fromOffset(74, 4)
	fuelWarn.BackgroundColor3 = C.CRIMSON
	fuelWarn.Font = UiTheme.FONT_BOLD
	fuelWarn.Text = "!"
	fuelWarn.TextColor3 = C.TEXT_WHITE
	fuelWarn.TextSize = 12
	fuelWarn.Visible = false
	fuelWarn.ZIndex = 6
	fuelWarn.Parent = fuelCard
	UiTheme.addCorner(fuelWarn, 9)

	local fuelPctLabel = Instance.new("TextLabel")
	fuelPctLabel.Name = "Pct"
	fuelPctLabel.Size = UDim2.new(0.36, 0, 0, 18)
	fuelPctLabel.Position = UDim2.new(0.62, -8, 0, 4)
	fuelPctLabel.BackgroundTransparency = 1
	fuelPctLabel.Font = UiTheme.FONT_BOLD
	fuelPctLabel.Text = "100%"
	fuelPctLabel.TextColor3 = C.TEXT_WHITE
	fuelPctLabel.TextSize = 13
	fuelPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	fuelPctLabel.ZIndex = 5
	fuelPctLabel.Parent = fuelCard

	local fuelTrack = Instance.new("Frame")
	fuelTrack.Name = "Track"
	fuelTrack.Size = UDim2.new(1, -16, 0, 10)
	fuelTrack.Position = UDim2.fromOffset(8, 27)
	fuelTrack.BackgroundColor3 = C.PANEL_NAVY
	fuelTrack.ClipsDescendants = true
	fuelTrack.ZIndex = 5
	fuelTrack.Parent = fuelCard
	UiTheme.addCorner(fuelTrack, 5)

	local fuelFill = Instance.new("Frame")
	fuelFill.Name = "Fill"
	fuelFill.Size = UDim2.fromScale(1, 1)
	fuelFill.BackgroundColor3 = C.ORANGE
	fuelFill.BorderSizePixel = 0
	fuelFill.ZIndex = 6
	fuelFill.Parent = fuelTrack
	UiTheme.addCorner(fuelFill, 5)

	local sputterMark = Instance.new("Frame")
	sputterMark.Name = "SputterMark15"
	sputterMark.Size = UDim2.new(0, 2, 1, 0)
	sputterMark.Position = UDim2.fromScale(0.15, 0)
	sputterMark.BackgroundColor3 = C.CRIMSON
	sputterMark.BorderSizePixel = 0
	sputterMark.ZIndex = 7
	sputterMark.Parent = fuelTrack

	-- 2) Top-Center: Slim semi-transparent HULL capsule (#23, #24, #28)
	local hullCard = Instance.new("Frame")
	hullCard.Name = "HullCard"
	hullCard.Size = UDim2.new(0.27, 0, 0, 42)
	hullCard.Position = UDim2.new(0.31, 0, 0, topY)
	hullCard.BackgroundColor3 = C.CARD_DARK
	hullCard.BackgroundTransparency = 0.28
	hullCard.ZIndex = 4
	hullCard.Parent = root
	UiTheme.addCorner(hullCard, 10)
	local hullStroke = UiTheme.addStroke(hullCard, C.CYAN, 1.5)

	local hullIcon = Instance.new("TextLabel")
	hullIcon.Name = "Icon"
	hullIcon.Size = UDim2.fromOffset(22, 22)
	hullIcon.Position = UDim2.fromOffset(8, 3)
	hullIcon.BackgroundColor3 = C.CYAN
	hullIcon.Font = UiTheme.FONT_BOLD
	hullIcon.Text = "H"
	hullIcon.TextColor3 = C.TEXT_DARK
	hullIcon.TextSize = 13
	hullIcon.ZIndex = 5
	hullIcon.Parent = hullCard
	UiTheme.addCorner(hullIcon, 6)

	local hullTitle = Instance.new("TextLabel")
	hullTitle.Name = "Title"
	hullTitle.Size = UDim2.new(0.45, 0, 0, 18)
	hullTitle.Position = UDim2.fromOffset(34, 4)
	hullTitle.BackgroundTransparency = 1
	hullTitle.Font = UiTheme.FONT_BOLD
	hullTitle.Text = "HULL"
	hullTitle.TextColor3 = C.CYAN
	hullTitle.TextSize = 12
	hullTitle.TextXAlignment = Enum.TextXAlignment.Left
	hullTitle.ZIndex = 5
	hullTitle.Parent = hullCard

	local hullPctLabel = Instance.new("TextLabel")
	hullPctLabel.Name = "Pct"
	hullPctLabel.Size = UDim2.new(0.36, 0, 0, 18)
	hullPctLabel.Position = UDim2.new(0.62, -8, 0, 4)
	hullPctLabel.BackgroundTransparency = 1
	hullPctLabel.Font = UiTheme.FONT_BOLD
	hullPctLabel.Text = "100%"
	hullPctLabel.TextColor3 = C.TEXT_WHITE
	hullPctLabel.TextSize = 13
	hullPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	hullPctLabel.ZIndex = 5
	hullPctLabel.Parent = hullCard

	local hullTrack = Instance.new("Frame")
	hullTrack.Name = "Track"
	hullTrack.Size = UDim2.new(1, -16, 0, 10)
	hullTrack.Position = UDim2.fromOffset(8, 27)
	hullTrack.BackgroundColor3 = C.PANEL_NAVY
	hullTrack.ClipsDescendants = true
	hullTrack.ZIndex = 5
	hullTrack.Parent = hullCard
	UiTheme.addCorner(hullTrack, 5)

	local hullFill = Instance.new("Frame")
	hullFill.Name = "Fill"
	hullFill.Size = UDim2.fromScale(1, 1)
	hullFill.BackgroundColor3 = C.CYAN
	hullFill.BorderSizePixel = 0
	hullFill.ZIndex = 6
	hullFill.Parent = hullTrack
	UiTheme.addCorner(hullFill, 5)

	-- 3) Top-Right: Slim semi-transparent SCORE + RUBBLE capsule (#23, #24, #25)
	local scoreCard = Instance.new("Frame")
	scoreCard.Name = "ScoreCard"
	scoreCard.Size = UDim2.new(0.28, 0, 0, 42)
	scoreCard.Position = UDim2.new(0.70, 0, 0, topY)
	scoreCard.BackgroundColor3 = C.CARD_DARK
	scoreCard.BackgroundTransparency = 0.28
	scoreCard.ZIndex = 4
	scoreCard.Parent = root
	UiTheme.addCorner(scoreCard, 10)
	UiTheme.addStroke(scoreCard, C.GOLD, 1.5)

	local scoreIcon = Instance.new("TextLabel")
	scoreIcon.Name = "Icon"
	scoreIcon.Size = UDim2.fromOffset(22, 22)
	scoreIcon.Position = UDim2.fromOffset(8, 10)
	scoreIcon.BackgroundColor3 = C.GOLD
	scoreIcon.Font = UiTheme.FONT_BOLD
	scoreIcon.Text = "★"
	scoreIcon.TextColor3 = C.TEXT_DARK
	scoreIcon.TextSize = 14
	scoreIcon.ZIndex = 5
	scoreIcon.Parent = scoreCard
	UiTheme.addCorner(scoreIcon, 6)

	local scoreValue = Instance.new("TextLabel")
	scoreValue.Name = "Value"
	scoreValue.Size = UDim2.new(0.58, -18, 0, 24)
	scoreValue.Position = UDim2.fromOffset(36, 9)
	scoreValue.BackgroundTransparency = 1
	scoreValue.Font = UiTheme.FONT_BOLD
	scoreValue.Text = "0"
	scoreValue.TextColor3 = C.TEXT_WHITE
	scoreValue.TextSize = 18
	scoreValue.TextScaled = true
	scoreValue.TextXAlignment = Enum.TextXAlignment.Left
	scoreValue.ZIndex = 5
	scoreValue.Parent = scoreCard

	local rubblePill = Instance.new("TextLabel")
	rubblePill.Name = "RubblePill"
	rubblePill.Size = UDim2.new(0.36, -6, 0, 24)
	rubblePill.Position = UDim2.new(0.64, 0, 0, 9)
	rubblePill.BackgroundColor3 = Color3.fromRGB(58, 46, 16)
	rubblePill.Font = UiTheme.FONT_BOLD
	rubblePill.Text = "+0 R"
	rubblePill.TextColor3 = C.GOLD
	rubblePill.TextSize = 13
	rubblePill.ZIndex = 5
	rubblePill.Parent = scoreCard
	UiTheme.addCorner(rubblePill, 6)

	-- Floating live distance counter tucked under Score box (#26)
	local distPill = Instance.new("TextLabel")
	distPill.Name = "DistanceCounter"
	distPill.Size = UDim2.new(0.16, 0, 0, 22)
	distPill.Position = UDim2.new(0.82, 0, 0, topY + 46)
	distPill.BackgroundColor3 = C.CARD_DARK
	distPill.BackgroundTransparency = 0.35
	distPill.Font = UiTheme.FONT_BOLD
	distPill.Text = "0m"
	distPill.TextColor3 = C.TEXT_WHITE
	distPill.TextSize = 14
	distPill.ZIndex = 4
	distPill.Parent = root
	UiTheme.addCorner(distPill, 8)
	UiTheme.addStroke(distPill, C.BORDER_SUBTLE, 1)

	-- Prominent bouncy Destruction Chain badge with shrinking timer bar (#25, #95)
	local chainBadge = Instance.new("Frame")
	chainBadge.Name = "ChainBadge"
	chainBadge.Size = UDim2.new(0.22, 0, 0, 52)
	chainBadge.Position = UDim2.new(0.76, 0, 0, topY + 74)
	chainBadge.BackgroundColor3 = C.CRIMSON
	chainBadge.Visible = false
	chainBadge.ZIndex = 6
	chainBadge.Parent = root
	UiTheme.addCorner(chainBadge, 12)
	UiTheme.addStroke(chainBadge, C.GOLD, 2)
	local chainScale = Instance.new("UIScale")
	chainScale.Parent = chainBadge

	local chainText = Instance.new("TextLabel")
	chainText.Name = "ChainText"
	chainText.Size = UDim2.new(1, -14, 0, 28)
	chainText.Position = UDim2.fromOffset(8, 4)
	chainText.BackgroundTransparency = 1
	chainText.Font = UiTheme.FONT_BOLD
	chainText.Text = "2x CHAIN!"
	chainText.TextColor3 = Color3.fromRGB(255, 240, 150)
	chainText.TextSize = 20
	chainText.TextScaled = true
	chainText.TextXAlignment = Enum.TextXAlignment.Left
	chainText.ZIndex = 7
	chainText.Parent = chainBadge

	local chainBarBg = Instance.new("Frame")
	chainBarBg.Name = "ChainBarBg"
	chainBarBg.Size = UDim2.new(1, -16, 0, 8)
	chainBarBg.Position = UDim2.fromOffset(8, 36)
	chainBarBg.BackgroundColor3 = Color3.fromRGB(80, 16, 20)
	chainBarBg.ClipsDescendants = true
	chainBarBg.ZIndex = 7
	chainBarBg.Parent = chainBadge
	UiTheme.addCorner(chainBarBg, 4)

	local chainBarFill = Instance.new("Frame")
	chainBarFill.Name = "ChainBarFill"
	chainBarFill.Size = UDim2.fromScale(1, 1)
	chainBarFill.BackgroundColor3 = C.GOLD
	chainBarFill.BorderSizePixel = 0
	chainBarFill.ZIndex = 8
	chainBarFill.Parent = chainBarBg
	UiTheme.addCorner(chainBarFill, 4)

	-- Off-screen / edge-of-screen Fuel Cell chevron when fuel < 30% (#71)
	local fuelChevron = Instance.new("TextLabel")
	fuelChevron.Name = "FuelChevron"
	fuelChevron.Size = UDim2.fromOffset(118, 30)
	fuelChevron.AnchorPoint = Vector2.new(0.5, 0.5)
	fuelChevron.Position = UDim2.fromScale(0.14, 0.45)
	fuelChevron.BackgroundColor3 = Color3.fromRGB(160, 68, 12)
	fuelChevron.BackgroundTransparency = 0.15
	fuelChevron.Font = UiTheme.FONT_BOLD
	fuelChevron.Text = "◀ FUEL CELL"
	fuelChevron.TextColor3 = Color3.fromRGB(255, 232, 160)
	fuelChevron.TextSize = 13
	fuelChevron.Visible = false
	fuelChevron.ZIndex = 7
	fuelChevron.Parent = root
	UiTheme.addCorner(fuelChevron, 8)
	UiTheme.addStroke(fuelChevron, C.ORANGE, 1.5)

	-- Live mid-run Demolition Contract toast (#96)
	local contractToast = Instance.new("Frame")
	contractToast.Name = "ContractToast"
	contractToast.Size = UDim2.new(0.46, 0, 0, 42)
	contractToast.AnchorPoint = Vector2.new(0.5, 0)
	contractToast.Position = UDim2.new(0.5, 0, 0, topY + 52)
	contractToast.BackgroundColor3 = C.GREEN_DARK
	contractToast.Visible = false
	contractToast.ZIndex = 12
	contractToast.Parent = root
	UiTheme.addCorner(contractToast, 10)
	UiTheme.addStroke(contractToast, C.GREEN, 2)

	local contractToastText = Instance.new("TextLabel")
	contractToastText.Size = UDim2.new(1, -16, 1, 0)
	contractToastText.Position = UDim2.fromOffset(8, 0)
	contractToastText.BackgroundTransparency = 1
	contractToastText.Font = UiTheme.FONT_BOLD
	contractToastText.Text = ""
	contractToastText.TextColor3 = Color3.fromRGB(190, 255, 210)
	contractToastText.TextSize = 14
	contractToastText.TextScaled = true
	contractToastText.ZIndex = 13
	contractToastText.Parent = contractToast

	-- Floating/Dynamic Left-Half Steer Stick (#29)
	local steerZone = Instance.new("Frame")
	steerZone.Name = "SteerTouchZone"
	steerZone.Size = UDim2.fromScale(0.45, 0.72)
	steerZone.Position = UDim2.fromScale(0, 0.28)
	steerZone.BackgroundTransparency = 1
	steerZone.ZIndex = 3
	steerZone.Parent = root

	local stickHomePos = UDim2.new(0, 88, 1, -98)
	local stickBase = Instance.new("Frame")
	stickBase.Name = "SteerStick"
	stickBase.Size = UDim2.fromOffset(124, 124)
	stickBase.AnchorPoint = Vector2.new(0.5, 0.5)
	stickBase.Position = stickHomePos
	stickBase.BackgroundColor3 = Color3.fromRGB(36, 42, 54)
	stickBase.BackgroundTransparency = 0.42
	stickBase.ZIndex = 4
	stickBase.Parent = root
	UiTheme.addCorner(stickBase, 62)
	UiTheme.addStroke(stickBase, Color3.fromRGB(190, 198, 210), 2)

	local stickKnob = Instance.new("Frame")
	stickKnob.Name = "Knob"
	stickKnob.Size = UDim2.fromOffset(48, 48)
	stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	stickKnob.Position = UDim2.fromScale(0.5, 0.5)
	stickKnob.BackgroundColor3 = Color3.fromRGB(220, 228, 238)
	stickKnob.ZIndex = 5
	stickKnob.Parent = stickBase
	UiTheme.addCorner(stickKnob, 24)

	local stickLabel = Instance.new("TextLabel")
	stickLabel.Name = "Label"
	stickLabel.Size = UDim2.fromOffset(124, 16)
	stickLabel.Position = UDim2.new(0, 0, 1, 4)
	stickLabel.BackgroundTransparency = 1
	stickLabel.Font = UiTheme.FONT_MEDIUM
	stickLabel.Text = "DRAG TO STEER"
	stickLabel.TextColor3 = C.TEXT_WHITE
	stickLabel.TextSize = 11
	stickLabel.ZIndex = 5
	stickLabel.Parent = stickBase

	local activeStickInput: InputObject? = nil
	local stickOrigin = Vector2.zero
	local function updateStickFromPos(pos: Vector3)
		local radius = 52
		local dx = pos.X - stickOrigin.X
		local dy = pos.Y - stickOrigin.Y
		local dist = math.sqrt(dx * dx + dy * dy)
		if dist > radius then
			dx = dx / dist * radius
			dy = dy / dist * radius
		end
		stickKnob.Position = UDim2.new(0.5, math.floor(dx), 0.5, math.floor(dy))
		callbacks.onTouchSteer(dx / radius, -dy / radius)
	end

	steerZone.InputBegan:Connect(function(input: InputObject)
		if
			activeStickInput == nil
			and (
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			activeStickInput = input
			stickLabel.Visible = false -- hide label once touched (#29)
			stickOrigin = Vector2.new(input.Position.X, input.Position.Y)
			stickBase.Position =
				UDim2.fromOffset(math.floor(stickOrigin.X), math.floor(stickOrigin.Y))
			stickBase.BackgroundTransparency = 0.25
			updateStickFromPos(input.Position)
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if activeStickInput ~= nil and input == activeStickInput then
			updateStickFromPos(input.Position)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if activeStickInput ~= nil and input == activeStickInput then
			activeStickInput = nil
			stickBase.Position = stickHomePos
			stickBase.BackgroundTransparency = 0.42
			stickKnob.Position = UDim2.fromScale(0.5, 0.5)
			callbacks.onTouchSteer(0, 0)
		end
	end)

	-- Bottom-Right Thumb Arc: THROTTLE & AIR-BRAKE with icons, press states & speed/Mach (#30-#32)
	local throttleBtn = Instance.new("TextButton")
	throttleBtn.Name = "ThrottleButton"
	throttleBtn.Size = UDim2.fromOffset(146, 76)
	throttleBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	throttleBtn.Position = UDim2.new(1, -98, 1, -158)
	throttleBtn.BackgroundColor3 = C.ORANGE
	throttleBtn.Font = UiTheme.FONT_BOLD
	throttleBtn.Text = "▲ THROTTLE"
	throttleBtn.TextColor3 = C.TEXT_WHITE
	throttleBtn.TextSize = 18
	throttleBtn.AutoButtonColor = false
	throttleBtn.ZIndex = 5
	throttleBtn.Parent = root
	UiTheme.addCorner(throttleBtn, 16)
	local throttleStroke = UiTheme.addStroke(throttleBtn, Color3.fromRGB(255, 224, 190), 2)
	local throttleScale = Instance.new("UIScale")
	throttleScale.Parent = throttleBtn

	local function setThrottleVisual(active: boolean)
		throttleScale.Scale = if active then 0.93 else 1.0
		throttleBtn.BackgroundColor3 = if active then Color3.fromRGB(255, 145, 30) else C.ORANGE
		throttleStroke.Thickness = if active then 3.5 else 2
		throttleStroke.Color = if active
			then Color3.fromRGB(255, 255, 220)
			else Color3.fromRGB(255, 224, 190)
	end

	throttleBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			setThrottleVisual(true)
			callbacks.onTouchThrottle(true)
		end
	end)
	throttleBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			setThrottleVisual(false)
			callbacks.onTouchThrottle(false)
		end
	end)

	local brakeBtn = Instance.new("TextButton")
	brakeBtn.Name = "AirBrakeButton"
	brakeBtn.Size = UDim2.fromOffset(146, 68)
	brakeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	brakeBtn.Position = UDim2.new(1, -118, 1, -66) -- thumb-arc stagger + 18px gap (#31)
	brakeBtn.BackgroundColor3 = C.BLUE_BRAKE
	brakeBtn.Font = UiTheme.FONT_BOLD
	brakeBtn.Text = "▼ AIR-BRAKE"
	brakeBtn.TextColor3 = C.TEXT_WHITE
	brakeBtn.TextSize = 17
	brakeBtn.AutoButtonColor = false
	brakeBtn.ZIndex = 5
	brakeBtn.Parent = root
	UiTheme.addCorner(brakeBtn, 16)
	local brakeStroke = UiTheme.addStroke(brakeBtn, Color3.fromRGB(168, 206, 255), 2)
	local brakeScale = Instance.new("UIScale")
	brakeScale.Parent = brakeBtn

	local function setBrakeVisual(active: boolean)
		brakeScale.Scale = if active then 0.93 else 1.0
		brakeBtn.BackgroundColor3 = if active then Color3.fromRGB(72, 165, 255) else C.BLUE_BRAKE
		brakeStroke.Thickness = if active then 3.5 else 2
		brakeStroke.Color = if active
			then Color3.fromRGB(220, 245, 255)
			else Color3.fromRGB(168, 206, 255)
	end

	brakeBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			setBrakeVisual(true)
			callbacks.onTouchAirBrake(true)
		end
	end)
	brakeBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			setBrakeVisual(false)
			callbacks.onTouchAirBrake(false)
		end
	end)

	-- Live Speed / Mach gauge tucked beside Throttle (#32)
	local speedGauge = Instance.new("Frame")
	speedGauge.Name = "SpeedGauge"
	speedGauge.Size = UDim2.fromOffset(102, 42)
	speedGauge.Position = UDim2.new(1, -284, 1, -178)
	speedGauge.BackgroundColor3 = C.CARD_DARK
	speedGauge.BackgroundTransparency = 0.35
	speedGauge.ZIndex = 5
	speedGauge.Parent = root
	UiTheme.addCorner(speedGauge, 10)
	UiTheme.addStroke(speedGauge, C.BORDER_SUBTLE, 1)

	local speedText = Instance.new("TextLabel")
	speedText.Name = "SpeedText"
	speedText.Size = UDim2.new(1, -10, 0, 22)
	speedText.Position = UDim2.fromOffset(5, 3)
	speedText.BackgroundTransparency = 1
	speedText.Font = UiTheme.FONT_BOLD
	speedText.Text = "56 m/s"
	speedText.TextColor3 = C.TEXT_WHITE
	speedText.TextSize = 13
	speedText.ZIndex = 6
	speedText.Parent = speedGauge

	local speedBarBg = Instance.new("Frame")
	speedBarBg.Size = UDim2.new(1, -12, 0, 7)
	speedBarBg.Position = UDim2.fromOffset(6, 29)
	speedBarBg.BackgroundColor3 = C.PANEL_NAVY
	speedBarBg.ClipsDescendants = true
	speedBarBg.ZIndex = 6
	speedBarBg.Parent = speedGauge
	UiTheme.addCorner(speedBarBg, 4)

	local speedBarFill = Instance.new("Frame")
	speedBarFill.Size = UDim2.fromScale(0.5, 1)
	speedBarFill.BackgroundColor3 = C.CYAN
	speedBarFill.BorderSizePixel = 0
	speedBarFill.ZIndex = 7
	speedBarFill.Parent = speedBarBg
	UiTheme.addCorner(speedBarFill, 4)

	-- Launch Ready / TAP TO LAUNCH overlay (#100)
	local launchOverlay = Instance.new("TextButton")
	launchOverlay.Name = "TapToLaunchOverlay"
	launchOverlay.Size = UDim2.fromOffset(300, 72)
	launchOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	launchOverlay.Position = UDim2.fromScale(0.5, 0.72)
	launchOverlay.BackgroundColor3 = C.GREEN
	launchOverlay.Font = UiTheme.FONT_BOLD
	launchOverlay.Text = "TAP TO LAUNCH!"
	launchOverlay.TextColor3 = C.TEXT_WHITE
	launchOverlay.TextSize = 26
	launchOverlay.Visible = false
	launchOverlay.ZIndex = 18
	launchOverlay.Parent = root
	UiTheme.addCorner(launchOverlay, 16)
	UiTheme.addStroke(launchOverlay, Color3.fromRGB(190, 255, 210), 2.5)
	launchOverlay.MouseButton1Click:Connect(function()
		launchOverlay.Visible = false
		if callbacks.onTapToLaunch ~= nil then
			callbacks.onTapToLaunch()
		end
	end)

	-- Compact Spectate Bar (when spectating another live flyer from Hub #97)
	local spectateBar = Instance.new("Frame")
	spectateBar.Name = "SpectateBar"
	spectateBar.Size = UDim2.new(0.54, 0, 0, 50)
	spectateBar.AnchorPoint = Vector2.new(0.5, 0)
	spectateBar.Position = UDim2.new(0.5, 0, 0, topY)
	spectateBar.BackgroundColor3 = C.CARD_DARK
	spectateBar.Visible = false
	spectateBar.ZIndex = 20
	spectateBar.Parent = parent
	UiTheme.addCorner(spectateBar, 12)
	UiTheme.addStroke(spectateBar, C.CYAN, 2)

	local specLabel = Instance.new("TextLabel")
	specLabel.Name = "TargetLabel"
	specLabel.Size = UDim2.new(1, -138, 1, 0)
	specLabel.Position = UDim2.fromOffset(14, 0)
	specLabel.BackgroundTransparency = 1
	specLabel.Font = UiTheme.FONT_BOLD
	specLabel.Text = "SPECTATING"
	specLabel.TextColor3 = C.TEXT_WHITE
	specLabel.TextSize = 15
	specLabel.TextXAlignment = Enum.TextXAlignment.Left
	specLabel.ZIndex = 21
	specLabel.Parent = spectateBar

	local exitSpecBtn = Instance.new("TextButton")
	exitSpecBtn.Name = "ExitSpectate"
	exitSpecBtn.Size = UDim2.fromOffset(118, 34)
	exitSpecBtn.Position = UDim2.new(1, -126, 0.5, -17)
	exitSpecBtn.BackgroundColor3 = C.CRIMSON
	exitSpecBtn.Font = UiTheme.FONT_BOLD
	exitSpecBtn.Text = "EXIT SPECTATE"
	exitSpecBtn.TextColor3 = C.TEXT_WHITE
	exitSpecBtn.TextSize = 12
	exitSpecBtn.ZIndex = 21
	exitSpecBtn.Parent = spectateBar
	UiTheme.addCorner(exitSpecBtn, 8)
	exitSpecBtn.MouseButton1Click:Connect(function()
		callbacks.onExitSpectate()
	end)

	local lastChainMult = 1
	local toastNonce = 0

	local function flashVignette(color: Color3, peakAlpha: number, dur: number)
		vigStroke.Color = color
		vigStroke.Transparency = 1 - peakAlpha
		vignette.BackgroundColor3 = color
		vignette.BackgroundTransparency = 1 - (peakAlpha * 0.25)
		TweenService:Create(
			vigStroke,
			TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		):Play()
		TweenService:Create(
			vignette,
			TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		):Play()
	end

	return {
		root = root,
		spectateBar = spectateBar,
		setVisible = function(vis: boolean)
			root.Visible = vis
			setDefaultJumpButtonVisible(not vis) -- disable mobile Jump button in flight (#22)
			if not vis then
				activeStickInput = nil
				stickBase.Position = stickHomePos
				stickKnob.Position = UDim2.fromScale(0.5, 0.5)
				setThrottleVisual(false)
				setBrakeVisual(false)
				fuelChevron.Visible = false
				callbacks.onTouchSteer(0, 0)
				callbacks.onTouchThrottle(false)
				callbacks.onTouchAirBrake(false)
			end
		end,
		triggerDamageFlash = function()
			flashVignette(C.CRIMSON, 0.72, 0.28)
			hullStroke.Color = C.CRIMSON
			hullCard.BackgroundColor3 = Color3.fromRGB(95, 22, 28)
			task.delay(0.18, function()
				hullStroke.Color = C.CYAN
				hullCard.BackgroundColor3 = C.CARD_DARK
			end)
		end,
		triggerPickupFlash = function(kind: string)
			if kind == "fuel" then
				flashVignette(Color3.fromRGB(74, 222, 128), 0.55, 0.25)
			elseif kind == "shield" then
				flashVignette(C.CYAN, 0.55, 0.25)
			else
				flashVignette(C.GOLD, 0.50, 0.25)
			end
		end,
		triggerChainDrop = function()
			if chainBadge.Visible then
				TweenService:Create(
					chainScale,
					TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In),
					{ Scale = 0.2 }
				):Play()
				task.delay(0.18, function()
					chainBadge.Visible = false
					chainScale.Scale = 1
				end)
			end
		end,
		showContractToast = function(label: string, reward: number)
			toastNonce += 1
			local myNonce = toastNonce
			contractToastText.Text =
				string.format("CONTRACT COMPLETE: %s (+%d Rubble!)", label, math.floor(reward))
			contractToast.Visible = true
			task.delay(3.2, function()
				if toastNonce == myNonce then
					contractToast.Visible = false
				end
			end)
		end,
		showLaunchReady = function(show: boolean)
			launchOverlay.Visible = show
		end,
		updateTick = function(state: { [string]: any })
			local fuel = if type(state.fuel) == "number" then state.fuel else 0
			local maxFuel = math.max(
				1,
				if type(state.maxFuel) == "number" then state.maxFuel else 100
			)
			local fRatio = math.clamp(fuel / maxFuel, 0, 1)
			fuelFill.Size = UDim2.fromScale(fRatio, 1)
			fuelPctLabel.Text = string.format("%d%%", math.floor(fRatio * 100 + 0.5))

			-- <=20% fuel red pulse + '!' + subtle red edge vignette (#27)
			if fRatio <= 0.20 then
				local pulse = (math.sin(os.clock() * 14) + 1) * 0.5
				fuelWarn.Visible = true
				fuelFill.BackgroundColor3 = C.CRIMSON:Lerp(Color3.fromRGB(255, 130, 60), pulse)
				fuelStroke.Color = C.CRIMSON
				vigStroke.Color = C.CRIMSON
				vigStroke.Transparency = 0.55 + pulse * 0.35
			else
				fuelWarn.Visible = false
				fuelFill.BackgroundColor3 = C.ORANGE
				fuelStroke.Color = C.ORANGE
			end

			local hull = if type(state.integrity) == "number" then state.integrity else 0
			local maxHull = math.max(
				1,
				if type(state.maxIntegrity) == "number" then state.maxIntegrity else 100
			)
			local hRatio = math.clamp(hull / maxHull, 0, 1)
			hullFill.Size = UDim2.fromScale(hRatio, 1)
			hullPctLabel.Text = string.format("%d%%", math.floor(hRatio * 100 + 0.5))
			hullFill.BackgroundColor3 = if hRatio <= 0.30 then C.CRIMSON else C.CYAN

			local dmg = if type(state.damageDealt) == "number" then state.damageDealt else 0
			local estR = if type(state.estimatedRubble) == "number"
				then state.estimatedRubble
				else 0
			scoreValue.Text = UiTheme.formatNumber(dmg)
			rubblePill.Text = "+" .. UiTheme.formatNumber(estR) .. " R"

			local dist = if type(state.distance) == "number" then state.distance else 0
			distPill.Text = UiTheme.formatNumber(dist) .. "m"

			-- Live Speed / Mach gauge (#32)
			local spd = if type(state.speed) == "number" then state.speed else 56
			local mach = spd / 72
			speedText.Text = string.format("M%.1f · %dm/s", mach, math.floor(spd + 0.5))
			local spdRatio = math.clamp((spd - 22) / 90, 0.08, 1)
			speedBarFill.Size = UDim2.fromScale(spdRatio, 1)
			speedBarFill.BackgroundColor3 = if spd >= 78
				then C.ORANGE
				elseif spd <= 38 then C.BLUE_BRAKE
				else C.CYAN

			-- Bouncy Destruction Chain badge with shrinking timer bar (#25, #95)
			local chain = if type(state.chainMultiplier) == "number"
				then state.chainMultiplier
				else 1
			if chain > 1 then
				chainBadge.Visible = true
				chainText.Text = string.format("%dx CHAIN!", chain)
				local winRem = if type(state.chainWindowRemaining) == "number"
					then state.chainWindowRemaining
					else 0
				chainBarFill.Size = UDim2.fromScale(math.clamp(winRem / 2.8, 0, 1), 1)
				if chain > lastChainMult then
					chainScale.Scale = 1.22
					TweenService:Create(
						chainScale,
						TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
						{ Scale = 1.0 }
					):Play()
				end
			else
				chainBadge.Visible = false
			end
			lastChainMult = chain

			-- Off-screen Fuel Cell chevron at <30% fuel (#71)
			if
				fRatio < 0.30
				and type(state.nearestFuelAhead) == "table"
				and type(state.pos) == "table"
			then
				local dx = (state.nearestFuelAhead[1] :: number) - (state.pos[1] :: number)
				if math.abs(dx) > 8 then
					fuelChevron.Visible = true
					if dx < 0 then
						fuelChevron.Position = UDim2.fromScale(0.12, 0.45)
						fuelChevron.Text = "◀ FUEL CELL"
					else
						fuelChevron.Position = UDim2.fromScale(0.88, 0.45)
						fuelChevron.Text = "FUEL CELL ▶"
					end
				else
					fuelChevron.Visible = false
				end
			else
				fuelChevron.Visible = false
			end
		end,
		showSpectate = function(targetName: string, distance: number, chainMult: number)
			specLabel.Text = string.format(
				"SPECTATING %s — %dm (%dx)",
				targetName,
				math.floor(distance),
				chainMult
			)
			spectateBar.Visible = true
		end,
		hideSpectate = function()
			spectateBar.Visible = false
		end,
	}
end

return RunHudSurface
