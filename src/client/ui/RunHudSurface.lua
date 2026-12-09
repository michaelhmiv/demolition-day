--!strict
--[[
	RunHudSurface — v2.2 Arcade Flight HUD (Rows 4, 5, 7, 9-13, 16, 21, 29, 53).

	- Respects GuiService:GetGuiInset() on all top-anchored capsules (Row 4).
	- Hides default Roblox mobile JumpButton AND Thumbstick during flight (Row 5).
	- Vector icon badges (gas can, shield, gold coin, flame jet, air-brake wings) (Row 11).
	- Bold arcade fonts + vertical sheen + 3D bottom bevels + dark text strokes (Rows 9, 10, 13).
	- Elastic bounce & fire glow on 5x CHAIN! badge (Row 12).
	- Removes floating gray SpeedGauge; tucks speed onto THROTTLE button edge & Distance pill (Row 16).
	- Clamps off-screen FUEL CELL edge arrows to safe middle-screen vertical band Y=0.50 (Row 7).
	- Floating/dynamic left-half STEER STICK + crisp pressed states on THROTTLE/AIR-BRAKE (Row 53).
	- Includes Rival Distance Tracker pin (Row 21) and Live Race Standings Pill (Row 29).
]]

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
	updateRivalPin: (string?, number?) -> (),
	updateRaceStandings: ({ { name: string, score: number, rank: number } }?) -> (),
}

local function setDefaultMobileControlsVisible(visible: boolean)
	pcall(function()
		UserInputService.ModalEnabled = not visible
	end)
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
	if touchGui:IsA("ScreenGui") then
		touchGui.Enabled = visible
	end
	local frame = touchGui:FindFirstChild("TouchControlFrame")
	if frame == nil then
		return
	end
	if frame:IsA("GuiObject") then
		frame.Visible = visible
	end
	for _, controlName in { "JumpButton", "DynamicThumbstickFrame", "ThumbstickFrame" } do
		local ctrl = frame:FindFirstChild(controlName)
		if ctrl ~= nil and ctrl:IsA("GuiObject") then
			ctrl.Visible = visible
		end
	end
end

function RunHudSurface.create(parent: Instance, callbacks: RunHudCallbacks): RunHudHandle
	local C = UiTheme.COLORS
	local topY = UiTheme.getSafeTopInset() + 6

	local root = Instance.new("Frame")
	root.Name = "RunHudSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = parent

	-- Screen-edge vignette overlay for low fuel, impact damage, pickup flash
	local vignette = Instance.new("Frame")
	vignette.Name = "EdgeVignette"
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundColor3 = C.CRIMSON
	vignette.BackgroundTransparency = 1
	vignette.ZIndex = 1
	vignette.Parent = root
	local vigStroke = UiTheme.addStroke(vignette, C.CRIMSON, 18)
	vigStroke.Transparency = 1

	-- 1) Top-Left: FUEL capsule (Orange — Engine/Fuel, Row 4/9/10/11/13)
	local fuelCard = Instance.new("Frame")
	fuelCard.Name = "FuelCard"
	fuelCard.Size = UDim2.new(0.28, 0, 0, 44)
	fuelCard.Position = UDim2.new(0.02, 0, 0, topY)
	fuelCard.BackgroundColor3 = C.CARD_DARK
	fuelCard.BackgroundTransparency = 0.22
	fuelCard.ZIndex = 4
	fuelCard.Parent = root
	UiTheme.styleCard(fuelCard, C.ORANGE, 12, 2)

	local fuelIconWrap = UiTheme.createIcon(fuelCard, "fuel", 24)
	fuelIconWrap.Position = UDim2.fromOffset(7, 3)
	local fuelStroke = fuelCard:FindFirstChildOfClass("UIStroke") :: UIStroke

	local fuelTitle = Instance.new("TextLabel")
	fuelTitle.Name = "Title"
	fuelTitle.Size = UDim2.new(0.42, 0, 0, 18)
	fuelTitle.Position = UDim2.fromOffset(35, 4)
	fuelTitle.BackgroundTransparency = 1
	fuelTitle.Font = UiTheme.FONT_DISPLAY
	fuelTitle.Text = "FUEL"
	fuelTitle.TextColor3 = Color3.fromRGB(255, 198, 114)
	fuelTitle.TextSize = 14
	fuelTitle.TextXAlignment = Enum.TextXAlignment.Left
	fuelTitle.ZIndex = 6
	fuelTitle.Parent = fuelCard
	UiTheme.addTextStroke(fuelTitle, 2)

	local fuelWarn = Instance.new("TextLabel")
	fuelWarn.Name = "LowWarn"
	fuelWarn.Size = UDim2.fromOffset(18, 18)
	fuelWarn.Position = UDim2.fromOffset(78, 4)
	fuelWarn.BackgroundColor3 = C.CRIMSON
	fuelWarn.Font = UiTheme.FONT_DISPLAY
	fuelWarn.Text = "!"
	fuelWarn.TextColor3 = C.TEXT_WHITE
	fuelWarn.TextSize = 13
	fuelWarn.Visible = false
	fuelWarn.ZIndex = 7
	fuelWarn.Parent = fuelCard
	UiTheme.addCorner(fuelWarn, 9)

	local fuelPctLabel = Instance.new("TextLabel")
	fuelPctLabel.Name = "Pct"
	fuelPctLabel.Size = UDim2.new(0.36, 0, 0, 18)
	fuelPctLabel.Position = UDim2.new(0.62, -8, 0, 4)
	fuelPctLabel.BackgroundTransparency = 1
	fuelPctLabel.Font = UiTheme.FONT_DISPLAY
	fuelPctLabel.Text = "100%"
	fuelPctLabel.TextColor3 = C.TEXT_WHITE
	fuelPctLabel.TextSize = 15
	fuelPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	fuelPctLabel.ZIndex = 6
	fuelPctLabel.Parent = fuelCard
	UiTheme.addTextStroke(fuelPctLabel, 2)

	local fuelTrack = Instance.new("Frame")
	fuelTrack.Name = "Track"
	fuelTrack.Size = UDim2.new(1, -16, 0, 11)
	fuelTrack.Position = UDim2.fromOffset(8, 28)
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
	UiTheme.addSheen(fuelFill, 0.22, 0.18)

	local sputterMark = Instance.new("Frame")
	sputterMark.Name = "SputterMark15"
	sputterMark.Size = UDim2.new(0, 2, 1, 0)
	sputterMark.Position = UDim2.fromScale(0.15, 0)
	sputterMark.BackgroundColor3 = C.CRIMSON
	sputterMark.BorderSizePixel = 0
	sputterMark.ZIndex = 7
	sputterMark.Parent = fuelTrack

	-- 2) Top-Center: HULL capsule (Cyan — Hull/Shield, Row 4/9/10/11/13)
	local hullCard = Instance.new("Frame")
	hullCard.Name = "HullCard"
	hullCard.Size = UDim2.new(0.28, 0, 0, 44)
	hullCard.Position = UDim2.new(0.32, 0, 0, topY)
	hullCard.BackgroundColor3 = C.CARD_DARK
	hullCard.BackgroundTransparency = 0.22
	hullCard.ZIndex = 4
	hullCard.Parent = root
	UiTheme.styleCard(hullCard, C.CYAN, 12, 2)

	local hullIconWrap = UiTheme.createIcon(hullCard, "shield", 24)
	hullIconWrap.Position = UDim2.fromOffset(7, 3)
	local hullStroke = hullCard:FindFirstChildOfClass("UIStroke") :: UIStroke

	local hullTitle = Instance.new("TextLabel")
	hullTitle.Name = "Title"
	hullTitle.Size = UDim2.new(0.42, 0, 0, 18)
	hullTitle.Position = UDim2.fromOffset(35, 4)
	hullTitle.BackgroundTransparency = 1
	hullTitle.Font = UiTheme.FONT_DISPLAY
	hullTitle.Text = "HULL"
	hullTitle.TextColor3 = C.CYAN
	hullTitle.TextSize = 14
	hullTitle.TextXAlignment = Enum.TextXAlignment.Left
	hullTitle.ZIndex = 6
	hullTitle.Parent = hullCard
	UiTheme.addTextStroke(hullTitle, 2)

	local hullPctLabel = Instance.new("TextLabel")
	hullPctLabel.Name = "Pct"
	hullPctLabel.Size = UDim2.new(0.36, 0, 0, 18)
	hullPctLabel.Position = UDim2.new(0.62, -8, 0, 4)
	hullPctLabel.BackgroundTransparency = 1
	hullPctLabel.Font = UiTheme.FONT_DISPLAY
	hullPctLabel.Text = "100%"
	hullPctLabel.TextColor3 = C.TEXT_WHITE
	hullPctLabel.TextSize = 15
	hullPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	hullPctLabel.ZIndex = 6
	hullPctLabel.Parent = hullCard
	UiTheme.addTextStroke(hullPctLabel, 2)

	local hullTrack = Instance.new("Frame")
	hullTrack.Name = "Track"
	hullTrack.Size = UDim2.new(1, -16, 0, 11)
	hullTrack.Position = UDim2.fromOffset(8, 28)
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
	UiTheme.addSheen(hullFill, 0.22, 0.18)

	-- 3) Top-Right: SCORE + RUBBLE capsule (Gold coin icon, Row 11)
	local scoreCard = Instance.new("Frame")
	scoreCard.Name = "ScoreCard"
	scoreCard.Size = UDim2.new(0.30, 0, 0, 44)
	scoreCard.Position = UDim2.new(0.68, 0, 0, topY)
	scoreCard.BackgroundColor3 = C.CARD_DARK
	scoreCard.BackgroundTransparency = 0.22
	scoreCard.ZIndex = 4
	scoreCard.Parent = root
	UiTheme.styleCard(scoreCard, C.GOLD, 12, 2)

	local scoreIconWrap = UiTheme.createIcon(scoreCard, "rubble", 24)
	scoreIconWrap.Position = UDim2.fromOffset(7, 10)

	local scoreValue = Instance.new("TextLabel")
	scoreValue.Name = "Value"
	scoreValue.Size = UDim2.new(0.52, -14, 0, 26)
	scoreValue.Position = UDim2.fromOffset(36, 9)
	scoreValue.BackgroundTransparency = 1
	scoreValue.Font = UiTheme.FONT_DISPLAY
	scoreValue.Text = "0"
	scoreValue.TextColor3 = C.TEXT_WHITE
	scoreValue.TextSize = 20
	scoreValue.TextScaled = true
	scoreValue.TextXAlignment = Enum.TextXAlignment.Left
	scoreValue.ZIndex = 6
	scoreValue.Parent = scoreCard
	UiTheme.addTextStroke(scoreValue, 2.5)

	local rubblePill = Instance.new("TextLabel")
	rubblePill.Name = "RubblePill"
	rubblePill.Size = UDim2.new(0.40, -6, 0, 24)
	rubblePill.Position = UDim2.new(0.60, 0, 0, 10)
	rubblePill.BackgroundColor3 = Color3.fromRGB(64, 48, 12)
	rubblePill.Font = UiTheme.FONT_DISPLAY
	rubblePill.Text = "+0 R"
	rubblePill.TextColor3 = C.GOLD
	rubblePill.TextSize = 14
	rubblePill.ZIndex = 6
	rubblePill.Parent = scoreCard
	UiTheme.addCorner(rubblePill, 6)
	UiTheme.addTextStroke(rubblePill, 2)

	-- Live Distance + integrated speed readout tucked under Score box (Row 16)
	local distPill = Instance.new("TextLabel")
	distPill.Name = "DistanceCounter"
	distPill.Size = UDim2.new(0.24, 0, 0, 24)
	distPill.Position = UDim2.new(0.74, 0, 0, topY + 48)
	distPill.BackgroundColor3 = C.CARD_DARK
	distPill.BackgroundTransparency = 0.28
	distPill.Font = UiTheme.FONT_DISPLAY
	distPill.Text = "0m • 56 m/s"
	distPill.TextColor3 = C.TEXT_WHITE
	distPill.TextSize = 14
	distPill.ZIndex = 5
	distPill.Parent = root
	UiTheme.addCorner(distPill, 8)
	UiTheme.addStroke(distPill, C.BORDER_SUBTLE, 1.5)
	UiTheme.addTextStroke(distPill, 2)

	-- Slim Top-Right Live Race Standings Pill (Row 29)
	local standingsPill = Instance.new("TextLabel")
	standingsPill.Name = "RaceStandingsPill"
	standingsPill.Size = UDim2.new(0.32, 0, 0, 24)
	standingsPill.Position = UDim2.new(0.66, 0, 0, topY + 76)
	standingsPill.BackgroundColor3 = C.PANEL_NAVY
	standingsPill.BackgroundTransparency = 0.18
	standingsPill.Font = UiTheme.FONT_BOLD
	standingsPill.Text = "1st: 0 | 2nd: 0"
	standingsPill.TextColor3 = C.GOLD
	standingsPill.TextSize = 12
	standingsPill.Visible = false
	standingsPill.ZIndex = 6
	standingsPill.Parent = root
	UiTheme.addCorner(standingsPill, 8)
	UiTheme.addStroke(standingsPill, C.GOLD, 1.5)
	UiTheme.addTextStroke(standingsPill, 1.5)

	-- Compact Rival Distance Tracker pin on right HUD edge (Row 21)
	local rivalPin = Instance.new("Frame")
	rivalPin.Name = "RivalDistancePin"
	rivalPin.Size = UDim2.fromOffset(148, 28)
	rivalPin.AnchorPoint = Vector2.new(1, 0.5)
	rivalPin.Position = UDim2.new(1, -10, 0.36, 0)
	rivalPin.BackgroundColor3 = Color3.fromRGB(58, 38, 10)
	rivalPin.BackgroundTransparency = 0.16
	rivalPin.Visible = false
	rivalPin.ZIndex = 6
	rivalPin.Parent = root
	UiTheme.addCorner(rivalPin, 10)
	UiTheme.addStroke(rivalPin, C.GOLD, 1.5)

	local rivalText = Instance.new("TextLabel")
	rivalText.Name = "Text"
	rivalText.Size = UDim2.new(1, -12, 1, 0)
	rivalText.Position = UDim2.fromOffset(6, 0)
	rivalText.BackgroundTransparency = 1
	rivalText.Font = UiTheme.FONT_BOLD
	rivalText.Text = "▲ @Rival — 280m"
	rivalText.TextColor3 = Color3.fromRGB(255, 232, 146)
	rivalText.TextSize = 12
	rivalText.TextTruncate = Enum.TextTruncate.AtEnd
	rivalText.ZIndex = 7
	rivalText.Parent = rivalPin
	UiTheme.addTextStroke(rivalText, 1.5)

	-- Prominent bouncy Destruction Chain badge with elastic bounce & fire glow on 5x (Row 12)
	local chainBadge = Instance.new("Frame")
	chainBadge.Name = "ChainBadge"
	chainBadge.Size = UDim2.new(0.24, 0, 0, 54)
	chainBadge.Position = UDim2.new(0.74, 0, 0, topY + 104)
	chainBadge.BackgroundColor3 = C.CRIMSON
	chainBadge.Visible = false
	chainBadge.ZIndex = 6
	chainBadge.Parent = root
	UiTheme.addCorner(chainBadge, 12)
	UiTheme.addSheen(chainBadge, 0.22, 0.24)
	UiTheme.addBevel(chainBadge, C.CRIMSON, 12)
	local chainStroke = UiTheme.addStroke(chainBadge, C.GOLD, 2.5)
	local chainScale = Instance.new("UIScale")
	chainScale.Parent = chainBadge

	local chainText = Instance.new("TextLabel")
	chainText.Name = "ChainText"
	chainText.Size = UDim2.new(1, -14, 0, 30)
	chainText.Position = UDim2.fromOffset(8, 3)
	chainText.BackgroundTransparency = 1
	chainText.Font = UiTheme.FONT_ARCADE
	chainText.Text = "2x CHAIN!"
	chainText.TextColor3 = Color3.fromRGB(255, 244, 152)
	chainText.TextSize = 22
	chainText.TextScaled = true
	chainText.TextXAlignment = Enum.TextXAlignment.Left
	chainText.ZIndex = 7
	chainText.Parent = chainBadge
	UiTheme.addTextStroke(chainText, 3)

	local chainBarBg = Instance.new("Frame")
	chainBarBg.Name = "ChainBarBg"
	chainBarBg.Size = UDim2.new(1, -16, 0, 8)
	chainBarBg.Position = UDim2.fromOffset(8, 38)
	chainBarBg.BackgroundColor3 = Color3.fromRGB(80, 14, 18)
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

	-- Off-screen FUEL CELL edge arrow clamped to safe middle-screen vertical band Y=0.50 (Row 7)
	local fuelChevron = Instance.new("TextLabel")
	fuelChevron.Name = "FuelChevron"
	fuelChevron.Size = UDim2.fromOffset(124, 32)
	fuelChevron.AnchorPoint = Vector2.new(0.5, 0.5)
	fuelChevron.Position = UDim2.fromScale(0.09, 0.50)
	fuelChevron.BackgroundColor3 = Color3.fromRGB(184, 78, 14)
	fuelChevron.BackgroundTransparency = 0.10
	fuelChevron.Font = UiTheme.FONT_DISPLAY
	fuelChevron.Text = "◀ FUEL CELL"
	fuelChevron.TextColor3 = Color3.fromRGB(255, 236, 168)
	fuelChevron.TextSize = 14
	fuelChevron.Visible = false
	fuelChevron.ZIndex = 7
	fuelChevron.Parent = root
	UiTheme.addCorner(fuelChevron, 10)
	UiTheme.addStroke(fuelChevron, C.ORANGE, 2)
	UiTheme.addTextStroke(fuelChevron, 2)

	-- Non-blocking mid-run CONTRACT COMPLETE! slide-in toast below HUD (Rows 1, 54)
	local contractToast = Instance.new("Frame")
	contractToast.Name = "ContractToast"
	contractToast.Size = UDim2.new(0.46, 0, 0, 36)
	contractToast.AnchorPoint = Vector2.new(0.5, 0)
	contractToast.Position = UDim2.new(0.5, 0, 0, topY + 52)
	contractToast.BackgroundColor3 = C.GREEN_DARK
	contractToast.Visible = false
	contractToast.ZIndex = 12
	contractToast.Parent = root
	UiTheme.styleCard(contractToast, C.GREEN, 10, 2)

	local contractToastText = Instance.new("TextLabel")
	contractToastText.Size = UDim2.new(1, -16, 1, 0)
	contractToastText.Position = UDim2.fromOffset(8, 0)
	contractToastText.BackgroundTransparency = 1
	contractToastText.Font = UiTheme.FONT_DISPLAY
	contractToastText.Text = ""
	contractToastText.TextColor3 = Color3.fromRGB(196, 255, 214)
	contractToastText.TextSize = 14
	contractToastText.TextScaled = true
	contractToastText.ZIndex = 13
	contractToastText.Parent = contractToast
	UiTheme.addTextStroke(contractToastText, 2)

	-- Floating/Dynamic Left-Half Steer Stick anywhere on left half (Row 53)
	local steerZone = Instance.new("Frame")
	steerZone.Name = "SteerTouchZone"
	steerZone.Size = UDim2.fromScale(0.50, 0.80)
	steerZone.Position = UDim2.fromScale(0, 0.20)
	steerZone.BackgroundTransparency = 1
	steerZone.ZIndex = 3
	steerZone.Parent = root

	local stickHomePos = UDim2.new(0, 88, 1, -98)
	local stickBase = Instance.new("Frame")
	stickBase.Name = "SteerStick"
	stickBase.Size = UDim2.fromOffset(124, 124)
	stickBase.AnchorPoint = Vector2.new(0.5, 0.5)
	stickBase.Position = stickHomePos
	stickBase.BackgroundColor3 = Color3.fromRGB(32, 42, 58)
	stickBase.BackgroundTransparency = 0.42
	stickBase.ZIndex = 4
	stickBase.Parent = root
	UiTheme.addCorner(stickBase, 62)
	UiTheme.addStroke(stickBase, Color3.fromRGB(204, 218, 238), 2.5)

	local stickKnob = Instance.new("Frame")
	stickKnob.Name = "Knob"
	stickKnob.Size = UDim2.fromOffset(50, 50)
	stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	stickKnob.Position = UDim2.fromScale(0.5, 0.5)
	stickKnob.BackgroundColor3 = Color3.fromRGB(232, 240, 252)
	stickKnob.ZIndex = 5
	stickKnob.Parent = stickBase
	UiTheme.addCorner(stickKnob, 25)
	UiTheme.addSheen(stickKnob, 0.20, 0.22)
	UiTheme.addStroke(stickKnob, C.CYAN, 2)

	local stickLabel = Instance.new("TextLabel")
	stickLabel.Name = "Label"
	stickLabel.Size = UDim2.fromOffset(132, 18)
	stickLabel.Position = UDim2.new(0, -4, 1, 4)
	stickLabel.BackgroundTransparency = 1
	stickLabel.Font = UiTheme.FONT_DISPLAY
	stickLabel.Text = "DRAG TO STEER"
	stickLabel.TextColor3 = C.TEXT_WHITE
	stickLabel.TextSize = 12
	stickLabel.ZIndex = 5
	stickLabel.Parent = stickBase
	UiTheme.addTextStroke(stickLabel, 2)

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
			stickLabel.Visible = false
			stickOrigin = Vector2.new(input.Position.X, input.Position.Y)
			stickBase.Position =
				UDim2.fromOffset(math.floor(stickOrigin.X), math.floor(stickOrigin.Y))
			stickBase.BackgroundTransparency = 0.22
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

	-- Bottom-Right Thumb Arc: THROTTLE (with integrated live speed & flame icon, Rows 11/16/53)
	local throttleBtn = Instance.new("TextButton")
	throttleBtn.Name = "ThrottleButton"
	throttleBtn.Size = UDim2.fromOffset(156, 80)
	throttleBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	throttleBtn.Position = UDim2.new(1, -100, 1, -162)
	throttleBtn.Text = ""
	throttleBtn.ZIndex = 5
	throttleBtn.Parent = root
	local throttleScale =
		UiTheme.styleButton(throttleBtn, C.ORANGE, Color3.fromRGB(255, 224, 180), 16)
	local throttleStroke = throttleBtn:FindFirstChildOfClass("UIStroke") :: UIStroke

	local throttleIcon = UiTheme.createIcon(throttleBtn, "throttle", 26)
	throttleIcon.Position = UDim2.fromOffset(12, 12)

	local throttleLbl = Instance.new("TextLabel")
	throttleLbl.Size = UDim2.new(1, -46, 0, 32)
	throttleLbl.Position = UDim2.fromOffset(40, 10)
	throttleLbl.BackgroundTransparency = 1
	throttleLbl.Font = UiTheme.FONT_DISPLAY
	throttleLbl.Text = "THROTTLE"
	throttleLbl.TextColor3 = C.TEXT_WHITE
	throttleLbl.TextSize = 20
	throttleLbl.TextXAlignment = Enum.TextXAlignment.Left
	throttleLbl.ZIndex = 7
	throttleLbl.Parent = throttleBtn
	UiTheme.addTextStroke(throttleLbl, 2.5)

	-- Live speed tucked cleanly onto THROTTLE button bottom edge (Row 16)
	local throttleSpeedLbl = Instance.new("TextLabel")
	throttleSpeedLbl.Name = "SpeedEdgeLabel"
	throttleSpeedLbl.Size = UDim2.new(1, -24, 0, 20)
	throttleSpeedLbl.Position = UDim2.new(0, 12, 1, -28)
	throttleSpeedLbl.BackgroundColor3 = Color3.fromRGB(116, 44, 10)
	throttleSpeedLbl.BackgroundTransparency = 0.25
	throttleSpeedLbl.Font = UiTheme.FONT_BOLD
	throttleSpeedLbl.Text = "56 m/s • M0.8"
	throttleSpeedLbl.TextColor3 = Color3.fromRGB(255, 238, 182)
	throttleSpeedLbl.TextSize = 12
	throttleSpeedLbl.ZIndex = 7
	throttleSpeedLbl.Parent = throttleBtn
	UiTheme.addCorner(throttleSpeedLbl, 6)

	local function setThrottleVisual(active: boolean)
		TweenService:Create(
			throttleScale,
			TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = if active then 0.94 else 1.0 }
		):Play()
		throttleBtn.BackgroundColor3 = if active then Color3.fromRGB(255, 152, 34) else C.ORANGE
		throttleStroke.Thickness = if active then 3.5 else 2
		throttleStroke.Color = if active
			then Color3.fromRGB(255, 255, 220)
			else Color3.fromRGB(255, 224, 180)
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

	-- AIR-BRAKE button with custom wings icon & crisp pressed state (Rows 11/13/53)
	local brakeBtn = Instance.new("TextButton")
	brakeBtn.Name = "AirBrakeButton"
	brakeBtn.Size = UDim2.fromOffset(156, 68)
	brakeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	brakeBtn.Position = UDim2.new(1, -118, 1, -68)
	brakeBtn.Text = ""
	brakeBtn.ZIndex = 5
	brakeBtn.Parent = root
	local brakeScale =
		UiTheme.styleButton(brakeBtn, C.BLUE_BRAKE, Color3.fromRGB(168, 224, 255), 16)
	local brakeStroke = brakeBtn:FindFirstChildOfClass("UIStroke") :: UIStroke

	local brakeIcon = UiTheme.createIcon(brakeBtn, "air_brake", 24)
	brakeIcon.Position = UDim2.fromOffset(12, 20)

	local brakeLbl = Instance.new("TextLabel")
	brakeLbl.Size = UDim2.new(1, -46, 0, 30)
	brakeLbl.Position = UDim2.fromOffset(40, 17)
	brakeLbl.BackgroundTransparency = 1
	brakeLbl.Font = UiTheme.FONT_DISPLAY
	brakeLbl.Text = "AIR-BRAKE"
	brakeLbl.TextColor3 = C.TEXT_WHITE
	brakeLbl.TextSize = 18
	brakeLbl.TextXAlignment = Enum.TextXAlignment.Left
	brakeLbl.ZIndex = 7
	brakeLbl.Parent = brakeBtn
	UiTheme.addTextStroke(brakeLbl, 2.5)

	local function setBrakeVisual(active: boolean)
		TweenService:Create(
			brakeScale,
			TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = if active then 0.94 else 1.0 }
		):Play()
		brakeBtn.BackgroundColor3 = if active then C.CYAN else C.BLUE_BRAKE
		brakeStroke.Thickness = if active then 3.5 else 2
		brakeStroke.Color = if active
			then Color3.fromRGB(220, 248, 255)
			else Color3.fromRGB(168, 224, 255)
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

	-- Launch Ready / TAP TO LAUNCH overlay
	local launchOverlay = Instance.new("TextButton")
	launchOverlay.Name = "TapToLaunchOverlay"
	launchOverlay.Size = UDim2.fromOffset(300, 72)
	launchOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	launchOverlay.Position = UDim2.fromScale(0.5, 0.72)
	launchOverlay.Font = UiTheme.FONT_ARCADE
	launchOverlay.Text = "TAP TO LAUNCH!"
	launchOverlay.TextColor3 = C.TEXT_WHITE
	launchOverlay.TextSize = 26
	launchOverlay.Visible = false
	launchOverlay.ZIndex = 18
	launchOverlay.Parent = root
	UiTheme.styleButton(launchOverlay, C.GREEN, Color3.fromRGB(190, 255, 210), 16)
	UiTheme.addTextStroke(launchOverlay, 2.5)
	launchOverlay.Activated:Connect(function()
		launchOverlay.Visible = false
		if callbacks.onTapToLaunch ~= nil then
			callbacks.onTapToLaunch()
		end
	end)

	-- Compact Spectate Bar
	local spectateBar = Instance.new("Frame")
	spectateBar.Name = "SpectateBar"
	spectateBar.Size = UDim2.new(0.54, 0, 0, 50)
	spectateBar.AnchorPoint = Vector2.new(0.5, 0)
	spectateBar.Position = UDim2.new(0.5, 0, 0, topY)
	spectateBar.BackgroundColor3 = C.CARD_DARK
	spectateBar.Visible = false
	spectateBar.ZIndex = 20
	spectateBar.Parent = parent
	UiTheme.styleCard(spectateBar, C.CYAN, 12, 2)

	local specLabel = Instance.new("TextLabel")
	specLabel.Name = "TargetLabel"
	specLabel.Size = UDim2.new(1, -138, 1, 0)
	specLabel.Position = UDim2.fromOffset(14, 0)
	specLabel.BackgroundTransparency = 1
	specLabel.Font = UiTheme.FONT_DISPLAY
	specLabel.Text = "SPECTATING"
	specLabel.TextColor3 = C.TEXT_WHITE
	specLabel.TextSize = 16
	specLabel.TextXAlignment = Enum.TextXAlignment.Left
	specLabel.ZIndex = 21
	specLabel.Parent = spectateBar
	UiTheme.addTextStroke(specLabel, 2)

	local exitSpecBtn = Instance.new("TextButton")
	exitSpecBtn.Name = "ExitSpectate"
	exitSpecBtn.Size = UDim2.fromOffset(118, 34)
	exitSpecBtn.Position = UDim2.new(1, -126, 0.5, -17)
	exitSpecBtn.Font = UiTheme.FONT_DISPLAY
	exitSpecBtn.Text = "EXIT SPECTATE"
	exitSpecBtn.TextColor3 = C.TEXT_WHITE
	exitSpecBtn.TextSize = 13
	exitSpecBtn.ZIndex = 21
	exitSpecBtn.Parent = spectateBar
	UiTheme.styleButton(exitSpecBtn, C.CRIMSON, Color3.fromRGB(255, 165, 172), 8)
	exitSpecBtn.Activated:Connect(function()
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
			setDefaultMobileControlsVisible(not vis)
			if not vis then
				activeStickInput = nil
				stickBase.Position = stickHomePos
				stickKnob.Position = UDim2.fromScale(0.5, 0.5)
				setThrottleVisual(false)
				setBrakeVisual(false)
				fuelChevron.Visible = false
				rivalPin.Visible = false
				standingsPill.Visible = false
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
				flashVignette(C.GREEN, 0.55, 0.25)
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
			if label == "" or reward <= 0 then
				return
			end
			toastNonce += 1
			local myNonce = toastNonce
			contractToastText.Text =
				string.format("CONTRACT COMPLETE: %s (+%s R!)", label, UiTheme.formatNumber(reward))
			contractToast.Position = UDim2.new(0.5, 0, 0, topY + 26)
			contractToast.Visible = true
			TweenService:Create(
				contractToast,
				TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = UDim2.new(0.5, 0, 0, topY + 54) }
			):Play()
			task.delay(2.4, function()
				if toastNonce == myNonce then
					contractToast.Visible = false
				end
			end)
		end,
		showLaunchReady = function(show: boolean)
			launchOverlay.Visible = show
		end,
		updateRivalPin = function(rivalName: string?, metersAhead: number?)
			if rivalName ~= nil and rivalName ~= "" and metersAhead ~= nil and metersAhead > 0 then
				rivalText.Text =
					string.format("▲ @%s — %dm", rivalName, math.floor(metersAhead + 0.5))
				rivalPin.Visible = true
			else
				rivalPin.Visible = false
			end
		end,
		updateRaceStandings = function(
			standings: { { name: string, score: number, rank: number } }?
		)
			if standings == nil or #standings == 0 then
				standingsPill.Visible = false
				return
			end
			local parts: { string } = {}
			for i = 1, math.min(2, #standings) do
				local row = standings[i]
				local suffix = if row.rank == 1
					then "1st"
					elseif row.rank == 2 then "2nd"
					else (tostring(row.rank) .. "th")
				table.insert(
					parts,
					string.format("%s: %s", suffix, UiTheme.formatNumber(row.score))
				)
			end
			standingsPill.Text = table.concat(parts, " | ")
			standingsPill.Visible = true
		end,
		updateTick = function(state: { [string]: any })
			local fuel = if type(state.fuel) == "number" then state.fuel else 0
			local maxFuel =
				math.max(1, if type(state.maxFuel) == "number" then state.maxFuel else 100)
			local fRatio = math.clamp(fuel / maxFuel, 0, 1)
			fuelFill.Size = UDim2.fromScale(fRatio, 1)
			fuelPctLabel.Text = string.format("%d%%", math.floor(fRatio * 100 + 0.5))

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

			-- Integrated speed on Distance pill AND THROTTLE button edge (Row 16)
			local dist = if type(state.distance) == "number" then state.distance else 0
			local spd = if type(state.speed) == "number" then state.speed else 56
			local mach = spd / 72
			distPill.Text =
				string.format("%sm • %d m/s", UiTheme.formatNumber(dist), math.floor(spd + 0.5))
			throttleSpeedLbl.Text = string.format("%d m/s • M%.1f", math.floor(spd + 0.5), mach)

			-- Bouncy Destruction Chain badge with elastic bounce & fire glow on 5x (Row 12)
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
				if chain >= 5 then
					local glow = (math.sin(os.clock() * 16) + 1) * 0.5
					chainStroke.Color = C.ORANGE:Lerp(C.GOLD, glow)
					chainStroke.Thickness = 3.2 + glow * 1.4
					chainBadge.BackgroundColor3 = C.CRIMSON:Lerp(C.ORANGE_HEADER, glow * 0.45)
				else
					chainStroke.Color = C.GOLD
					chainStroke.Thickness = 2.5
					chainBadge.BackgroundColor3 = C.CRIMSON
				end
				if chain > lastChainMult then
					chainScale.Scale = if chain >= 5 then 1.34 else 1.22
					TweenService:Create(
						chainScale,
						TweenInfo.new(
							if chain >= 5 then 0.42 else 0.24,
							if chain >= 5 then Enum.EasingStyle.Elastic else Enum.EasingStyle.Back,
							Enum.EasingDirection.Out
						),
						{ Scale = 1.0 }
					):Play()
				end
			else
				chainBadge.Visible = false
			end
			lastChainMult = chain

			-- Off-screen Fuel Cell chevron clamped strictly to middle-screen Y=0.50 (Row 7)
			if
				fRatio < 0.30
				and type(state.nearestFuelAhead) == "table"
				and type(state.pos) == "table"
			then
				local dx = (state.nearestFuelAhead[1] :: number) - (state.pos[1] :: number)
				if math.abs(dx) > 8 then
					fuelChevron.Visible = true
					if dx < 0 then
						fuelChevron.Position = UDim2.fromScale(0.09, 0.50)
						fuelChevron.Text = "◀ FUEL CELL"
					else
						fuelChevron.Position = UDim2.fromScale(0.91, 0.50)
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
