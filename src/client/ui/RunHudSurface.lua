--!strict
--[[
	RunHudSurface — Surface 1/4 per approved mockup `renders/mockups/01_run_hud.png` (§9D.13).

	Layout:
	- 3 persistent elements: Fuel bar (with 15% sputter mark), Hull Integrity bar,
	  Run Score + live estimated Rubble.
	- Transient Destruction Chain badge (visible only when chainMultiplier > 1) with window timer.
	- Phone-first touch controls (>= 48px targets): bottom-left circular Steer Stick,
	  bottom-right 88px THROTTLE and 80px AIR-BRAKE buttons.
	- Compact Spectate bar when spectating another flyer in the hub.
]]

local UserInputService = game:GetService("UserInputService")

local UiTheme = require(script.Parent.UiTheme)

local RunHudSurface = {}

export type RunHudCallbacks = {
	onTouchSteer: (number, number) -> (),
	onTouchThrottle: (boolean) -> (),
	onTouchAirBrake: (boolean) -> (),
	onExitSpectate: () -> (),
}

export type RunHudHandle = {
	root: Frame,
	spectateBar: Frame,
	setVisible: (boolean) -> (),
	updateTick: ({ [string]: any }) -> (),
	showSpectate: (string, number, number) -> (),
	hideSpectate: () -> (),
}

function RunHudSurface.create(parent: Instance, callbacks: RunHudCallbacks): RunHudHandle
	local C = UiTheme.COLORS

	local root = Instance.new("Frame")
	root.Name = "RunHudSurface"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = parent

	-- 1) Top-Left: FUEL bar with 15% sputter threshold mark
	local fuelCard = Instance.new("Frame")
	fuelCard.Name = "FuelCard"
	fuelCard.Size = UDim2.new(0.26, 0, 0, 58)
	fuelCard.Position = UDim2.new(0.02, 0, 0, 14)
	fuelCard.BackgroundColor3 = C.CARD_DARK
	fuelCard.Parent = root
	UiTheme.addCorner(fuelCard, 12)
	UiTheme.addStroke(fuelCard, C.ORANGE, 2)

	local fuelTitle = Instance.new("TextLabel")
	fuelTitle.Name = "Title"
	fuelTitle.Size = UDim2.new(0.55, 0, 0, 20)
	fuelTitle.Position = UDim2.fromOffset(12, 6)
	fuelTitle.BackgroundTransparency = 1
	fuelTitle.Font = UiTheme.FONT_BOLD
	fuelTitle.Text = "FUEL"
	fuelTitle.TextColor3 = Color3.fromRGB(255, 178, 92)
	fuelTitle.TextSize = 15
	fuelTitle.TextXAlignment = Enum.TextXAlignment.Left
	fuelTitle.Parent = fuelCard

	local fuelPctLabel = Instance.new("TextLabel")
	fuelPctLabel.Name = "Pct"
	fuelPctLabel.Size = UDim2.new(0.4, 0, 0, 20)
	fuelPctLabel.Position = UDim2.new(0.58, -12, 0, 6)
	fuelPctLabel.BackgroundTransparency = 1
	fuelPctLabel.Font = UiTheme.FONT_BOLD
	fuelPctLabel.Text = "100%"
	fuelPctLabel.TextColor3 = C.TEXT_WHITE
	fuelPctLabel.TextSize = 16
	fuelPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	fuelPctLabel.Parent = fuelCard

	local fuelTrack = Instance.new("Frame")
	fuelTrack.Name = "Track"
	fuelTrack.Size = UDim2.new(1, -24, 0, 16)
	fuelTrack.Position = UDim2.fromOffset(12, 32)
	fuelTrack.BackgroundColor3 = C.PANEL_NAVY
	fuelTrack.ClipsDescendants = true
	fuelTrack.Parent = fuelCard
	UiTheme.addCorner(fuelTrack, 8)

	local fuelFill = Instance.new("Frame")
	fuelFill.Name = "Fill"
	fuelFill.Size = UDim2.fromScale(1, 1)
	fuelFill.BackgroundColor3 = C.ORANGE
	fuelFill.BorderSizePixel = 0
	fuelFill.Parent = fuelTrack
	UiTheme.addCorner(fuelFill, 8)

	-- 15% sputter threshold tick (BRIEF §6.6)
	local sputterMark = Instance.new("Frame")
	sputterMark.Name = "SputterMark15"
	sputterMark.Size = UDim2.new(0, 3, 1, 0)
	sputterMark.Position = UDim2.fromScale(0.15, 0)
	sputterMark.BackgroundColor3 = C.CRIMSON
	sputterMark.BorderSizePixel = 0
	sputterMark.ZIndex = 3
	sputterMark.Parent = fuelTrack

	-- 2) Top-Center-Left: HULL INTEGRITY bar
	local hullCard = Instance.new("Frame")
	hullCard.Name = "HullCard"
	hullCard.Size = UDim2.new(0.26, 0, 0, 58)
	hullCard.Position = UDim2.new(0.30, 0, 0, 14)
	hullCard.BackgroundColor3 = C.CARD_DARK
	hullCard.Parent = root
	UiTheme.addCorner(hullCard, 12)
	UiTheme.addStroke(hullCard, C.CYAN, 2)

	local hullTitle = Instance.new("TextLabel")
	hullTitle.Name = "Title"
	hullTitle.Size = UDim2.new(0.65, 0, 0, 20)
	hullTitle.Position = UDim2.fromOffset(12, 6)
	hullTitle.BackgroundTransparency = 1
	hullTitle.Font = UiTheme.FONT_BOLD
	hullTitle.Text = "HULL INTEGRITY"
	hullTitle.TextColor3 = C.CYAN
	hullTitle.TextSize = 14
	hullTitle.TextXAlignment = Enum.TextXAlignment.Left
	hullTitle.Parent = hullCard

	local hullPctLabel = Instance.new("TextLabel")
	hullPctLabel.Name = "Pct"
	hullPctLabel.Size = UDim2.new(0.32, 0, 0, 20)
	hullPctLabel.Position = UDim2.new(0.66, -12, 0, 6)
	hullPctLabel.BackgroundTransparency = 1
	hullPctLabel.Font = UiTheme.FONT_BOLD
	hullPctLabel.Text = "100%"
	hullPctLabel.TextColor3 = C.TEXT_WHITE
	hullPctLabel.TextSize = 16
	hullPctLabel.TextXAlignment = Enum.TextXAlignment.Right
	hullPctLabel.Parent = hullCard

	local hullTrack = Instance.new("Frame")
	hullTrack.Name = "Track"
	hullTrack.Size = UDim2.new(1, -24, 0, 16)
	hullTrack.Position = UDim2.fromOffset(12, 32)
	hullTrack.BackgroundColor3 = C.PANEL_NAVY
	hullTrack.ClipsDescendants = true
	hullTrack.Parent = hullCard
	UiTheme.addCorner(hullTrack, 8)

	local hullFill = Instance.new("Frame")
	hullFill.Name = "Fill"
	hullFill.Size = UDim2.fromScale(1, 1)
	hullFill.BackgroundColor3 = C.CYAN
	hullFill.BorderSizePixel = 0
	hullFill.Parent = hullTrack
	UiTheme.addCorner(hullFill, 8)

	-- 3) Top-Right: RUN SCORE + estimated Rubble
	local scoreCard = Instance.new("Frame")
	scoreCard.Name = "ScoreCard"
	scoreCard.Size = UDim2.new(0.24, 0, 0, 58)
	scoreCard.Position = UDim2.new(0.74, 0, 0, 14)
	scoreCard.BackgroundColor3 = C.CARD_DARK
	scoreCard.Parent = root
	UiTheme.addCorner(scoreCard, 12)
	UiTheme.addStroke(scoreCard, C.GOLD, 2)

	local scoreTitle = Instance.new("TextLabel")
	scoreTitle.Name = "Title"
	scoreTitle.Size = UDim2.new(1, -20, 0, 18)
	scoreTitle.Position = UDim2.fromOffset(12, 6)
	scoreTitle.BackgroundTransparency = 1
	scoreTitle.Font = UiTheme.FONT_BOLD
	scoreTitle.Text = "RUN SCORE"
	scoreTitle.TextColor3 = C.GOLD
	scoreTitle.TextSize = 13
	scoreTitle.TextXAlignment = Enum.TextXAlignment.Left
	scoreTitle.Parent = scoreCard

	local scoreValue = Instance.new("TextLabel")
	scoreValue.Name = "Value"
	scoreValue.Size = UDim2.new(1, -20, 0, 26)
	scoreValue.Position = UDim2.fromOffset(12, 26)
	scoreValue.BackgroundTransparency = 1
	scoreValue.Font = UiTheme.FONT_BOLD
	scoreValue.Text = "0 (+0 R)"
	scoreValue.TextColor3 = C.TEXT_WHITE
	scoreValue.TextSize = 19
	scoreValue.TextScaled = true
	scoreValue.TextXAlignment = Enum.TextXAlignment.Left
	scoreValue.Parent = scoreCard

	-- Transient Destruction Chain badge (only visible when chainMultiplier > 1)
	local chainBadge = Instance.new("Frame")
	chainBadge.Name = "ChainBadge"
	chainBadge.Size = UDim2.new(0.19, 0, 0, 56)
	chainBadge.Position = UDim2.new(0.79, 0, 0, 82)
	chainBadge.BackgroundColor3 = C.CRIMSON
	chainBadge.Visible = false
	chainBadge.Parent = root
	UiTheme.addCorner(chainBadge, 12)
	UiTheme.addStroke(chainBadge, C.GOLD, 2)

	local chainText = Instance.new("TextLabel")
	chainText.Name = "ChainText"
	chainText.Size = UDim2.new(1, -16, 0, 30)
	chainText.Position = UDim2.fromOffset(10, 5)
	chainText.BackgroundTransparency = 1
	chainText.Font = UiTheme.FONT_BOLD
	chainText.Text = "2x CHAIN!"
	chainText.TextColor3 = Color3.fromRGB(255, 240, 150)
	chainText.TextSize = 22
	chainText.TextScaled = true
	chainText.TextXAlignment = Enum.TextXAlignment.Left
	chainText.Parent = chainBadge

	local chainWindow = Instance.new("TextLabel")
	chainWindow.Name = "ChainWindow"
	chainWindow.Size = UDim2.new(1, -16, 0, 16)
	chainWindow.Position = UDim2.fromOffset(10, 35)
	chainWindow.BackgroundTransparency = 1
	chainWindow.Font = UiTheme.FONT_MEDIUM
	chainWindow.Text = "2.8s window"
	chainWindow.TextColor3 = C.TEXT_WHITE
	chainWindow.TextSize = 12
	chainWindow.TextXAlignment = Enum.TextXAlignment.Left
	chainWindow.Parent = chainBadge

	-- Phone-first Bottom-Left: STEER STICK virtual thumbstick
	local stickBase = Instance.new("Frame")
	stickBase.Name = "SteerStick"
	stickBase.Size = UDim2.fromOffset(128, 128)
	stickBase.Position = UDim2.new(0, 36, 1, -164)
	stickBase.BackgroundColor3 = Color3.fromRGB(48, 40, 38)
	stickBase.BackgroundTransparency = 0.25
	stickBase.Parent = root
	UiTheme.addCorner(stickBase, 64)
	UiTheme.addStroke(stickBase, Color3.fromRGB(190, 198, 210), 2)

	local stickKnob = Instance.new("Frame")
	stickKnob.Name = "Knob"
	stickKnob.Size = UDim2.fromOffset(48, 48)
	stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	stickKnob.Position = UDim2.fromScale(0.5, 0.5)
	stickKnob.BackgroundColor3 = Color3.fromRGB(200, 204, 210)
	stickKnob.Parent = stickBase
	UiTheme.addCorner(stickKnob, 24)

	local stickLabel = Instance.new("TextLabel")
	stickLabel.Name = "Label"
	stickLabel.Size = UDim2.fromOffset(128, 18)
	stickLabel.Position = UDim2.new(0, 0, 1, 6)
	stickLabel.BackgroundTransparency = 1
	stickLabel.Font = UiTheme.FONT_MEDIUM
	stickLabel.Text = "STEER STICK"
	stickLabel.TextColor3 = C.TEXT_WHITE
	stickLabel.TextSize = 12
	stickLabel.Parent = stickBase

	local activeStickInput: InputObject? = nil
	local function updateStickFromPos(pos: Vector3)
		local absPos = stickBase.AbsolutePosition
		local absSize = stickBase.AbsoluteSize
		local cx = absPos.X + absSize.X * 0.5
		local cy = absPos.Y + absSize.Y * 0.5
		local radius = math.max(1, absSize.X * 0.42)
		local dx = pos.X - cx
		local dy = pos.Y - cy
		local dist = math.sqrt(dx * dx + dy * dy)
		if dist > radius then
			dx = dx / dist * radius
			dy = dy / dist * radius
		end
		stickKnob.Position = UDim2.new(0.5, math.floor(dx), 0.5, math.floor(dy))
		callbacks.onTouchSteer(dx / radius, -dy / radius)
	end

	stickBase.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			activeStickInput = input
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
			stickKnob.Position = UDim2.fromScale(0.5, 0.5)
			callbacks.onTouchSteer(0, 0)
		end
	end)

	-- Phone-first Bottom-Right: THROTTLE (88px) & AIR-BRAKE (80px)
	local throttleBtn = Instance.new("TextButton")
	throttleBtn.Name = "ThrottleButton"
	throttleBtn.Size = UDim2.fromOffset(168, 88)
	throttleBtn.Position = UDim2.new(1, -196, 1, -194)
	throttleBtn.BackgroundColor3 = C.ORANGE
	throttleBtn.Font = UiTheme.FONT_BOLD
	throttleBtn.Text = "THROTTLE"
	throttleBtn.TextColor3 = C.TEXT_WHITE
	throttleBtn.TextSize = 22
	throttleBtn.AutoButtonColor = true
	throttleBtn.Parent = root
	UiTheme.addCorner(throttleBtn, 16)
	UiTheme.addStroke(throttleBtn, Color3.fromRGB(255, 224, 190), 2)

	throttleBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			callbacks.onTouchThrottle(true)
		end
	end)
	throttleBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			callbacks.onTouchThrottle(false)
		end
	end)

	local brakeBtn = Instance.new("TextButton")
	brakeBtn.Name = "AirBrakeButton"
	brakeBtn.Size = UDim2.fromOffset(168, 80)
	brakeBtn.Position = UDim2.new(1, -196, 1, -96)
	brakeBtn.BackgroundColor3 = C.BLUE_BRAKE
	brakeBtn.Font = UiTheme.FONT_BOLD
	brakeBtn.Text = "AIR-BRAKE"
	brakeBtn.TextColor3 = C.TEXT_WHITE
	brakeBtn.TextSize = 20
	brakeBtn.AutoButtonColor = true
	brakeBtn.Parent = root
	UiTheme.addCorner(brakeBtn, 16)
	UiTheme.addStroke(brakeBtn, Color3.fromRGB(168, 206, 255), 2)

	brakeBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			callbacks.onTouchAirBrake(true)
		end
	end)
	brakeBtn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			callbacks.onTouchAirBrake(false)
		end
	end)

	-- Spectate Bar (shown when watching a live flyer from the hub)
	local spectateBar = Instance.new("Frame")
	spectateBar.Name = "SpectateBar"
	spectateBar.Size = UDim2.new(0.46, 0, 0, 52)
	spectateBar.AnchorPoint = Vector2.new(0.5, 0)
	spectateBar.Position = UDim2.new(0.5, 0, 0, 14)
	spectateBar.BackgroundColor3 = C.CARD_DARK
	spectateBar.Visible = false
	spectateBar.Parent = parent
	UiTheme.addCorner(spectateBar, 12)
	UiTheme.addStroke(spectateBar, C.CYAN, 2)

	local spectateLabel = Instance.new("TextLabel")
	spectateLabel.Name = "Info"
	spectateLabel.Size = UDim2.new(0.68, -12, 1, 0)
	spectateLabel.Position = UDim2.fromOffset(14, 0)
	spectateLabel.BackgroundTransparency = 1
	spectateLabel.Font = UiTheme.FONT_BOLD
	spectateLabel.Text = "SPECTATING"
	spectateLabel.TextColor3 = C.TEXT_WHITE
	spectateLabel.TextSize = 15
	spectateLabel.TextXAlignment = Enum.TextXAlignment.Left
	spectateLabel.Parent = spectateBar

	local exitSpecBtn = Instance.new("TextButton")
	exitSpecBtn.Name = "ExitSpectate"
	exitSpecBtn.Size = UDim2.new(0.28, 0, 0, 38)
	exitSpecBtn.Position = UDim2.new(0.70, 0, 0.5, -19)
	exitSpecBtn.BackgroundColor3 = C.CRIMSON
	exitSpecBtn.Font = UiTheme.FONT_BOLD
	exitSpecBtn.Text = "BACK TO HUB"
	exitSpecBtn.TextColor3 = C.TEXT_WHITE
	exitSpecBtn.TextSize = 13
	exitSpecBtn.Parent = spectateBar
	UiTheme.addCorner(exitSpecBtn, 8)
	exitSpecBtn.MouseButton1Click:Connect(function()
		callbacks.onExitSpectate()
	end)

	return {
		root = root,
		spectateBar = spectateBar,
		setVisible = function(visible: boolean)
			root.Visible = visible
			if not visible then
				activeStickInput = nil
				stickKnob.Position = UDim2.fromScale(0.5, 0.5)
				callbacks.onTouchSteer(0, 0)
				callbacks.onTouchThrottle(false)
				callbacks.onTouchAirBrake(false)
			end
		end,
		updateTick = function(state: { [string]: any })
			if type(state.fuel) == "number" and type(state.maxFuel) == "number" then
				local ratio = math.clamp(state.fuel / math.max(1, state.maxFuel), 0, 1)
				fuelFill.Size = UDim2.fromScale(ratio, 1)
				fuelFill.BackgroundColor3 = if state.sputterActive then C.CRIMSON else C.ORANGE
				fuelPctLabel.Text = string.format(
					"%d%%%s",
					math.floor(ratio * 100 + 0.5),
					if state.sputterActive then " !" else ""
				)
			end
			if type(state.integrity) == "number" and type(state.maxIntegrity) == "number" then
				local ratio = math.clamp(state.integrity / math.max(1, state.maxIntegrity), 0, 1)
				hullFill.Size = UDim2.fromScale(ratio, 1)
				hullFill.BackgroundColor3 = if ratio < 0.25 then C.CRIMSON else C.CYAN
				hullPctLabel.Text = string.format("%d%%", math.floor(ratio * 100 + 0.5))
			end
			local dmg = if type(state.damageDealt) == "number" then state.damageDealt else 0
			local estR = if type(state.estimatedRubble) == "number"
				then state.estimatedRubble
				else math.floor(dmg * 0.14 + 0.5)
			scoreValue.Text =
				string.format("%s (+%s R)", UiTheme.formatNumber(dmg), UiTheme.formatNumber(estR))

			local chain = if type(state.chainMultiplier) == "number"
				then state.chainMultiplier
				else 1
			if chain > 1 then
				chainBadge.Visible = true
				chainText.Text = string.format("%dx CHAIN!", math.floor(chain))
				local rem = if type(state.chainWindowRemaining) == "number"
					then state.chainWindowRemaining
					else 0
				chainWindow.Text = string.format("%.1fs window", math.max(0, rem))
			else
				chainBadge.Visible = false
			end
		end,
		showSpectate = function(name: string, distance: number, chainMult: number)
			spectateBar.Visible = true
			spectateLabel.Text = string.format(
				"SPECTATING %s  |  %sm  |  %dx Chain",
				name,
				UiTheme.formatNumber(distance),
				math.max(1, math.floor(chainMult))
			)
		end,
		hideSpectate = function()
			spectateBar.Visible = false
		end,
	}
end

return RunHudSurface
