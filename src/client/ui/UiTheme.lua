--!strict
--[[
	UiTheme — v2.2 arcade visual system, tactile depth helpers, vector icon badges,
	TweenService press-bounce micro-animations, safe GuiInset helper, BlurEffect
	modal backdrop controller, and MarketplaceService placeholder wrapper.
]]

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))

local UiTheme = {}

-- Consistent v2.2 color-coded system (Row 13):
-- Orange = Engine/Fuel | Cyan = Hull/Shield | Red = Warhead/Chain
-- Green = Guidance/Buy/Launch | Purple = Robux/Premium
UiTheme.COLORS = {
	BG_DARK = Color3.fromRGB(11, 18, 32),
	PANEL_NAVY = Color3.fromRGB(22, 33, 52),
	CARD_DARK = Color3.fromRGB(15, 24, 40),
	CARD_ROW = Color3.fromRGB(28, 41, 64),
	BORDER_SUBTLE = Color3.fromRGB(78, 98, 128),
	DIVIDER = Color3.fromRGB(52, 68, 94),

	TEXT_WHITE = Color3.fromRGB(248, 250, 255),
	TEXT_MUTED = Color3.fromRGB(178, 194, 218),
	TEXT_DARK = Color3.fromRGB(14, 20, 32),
	STROKE_DARK = Color3.fromRGB(10, 14, 24),

	-- Orange: Engine / Fuel / Throttle
	ORANGE = Color3.fromRGB(246, 118, 24),
	ORANGE_HEADER = Color3.fromRGB(206, 86, 12),
	ORANGE_DARK = Color3.fromRGB(108, 42, 10),

	-- Cyan: Hull / Shield / Air-Brake / Spectate
	CYAN = Color3.fromRGB(36, 198, 255),
	CYAN_DARK = Color3.fromRGB(16, 88, 132),

	-- Red: Warhead / Chain / Warnings
	CRIMSON = Color3.fromRGB(232, 46, 62),
	RED_TRACK = Color3.fromRGB(232, 54, 68),
	RED_DARK = Color3.fromRGB(116, 18, 28),

	-- Green: Guidance / Buy / Launch
	GREEN = Color3.fromRGB(34, 196, 94),
	GREEN_DARK = Color3.fromRGB(18, 98, 52),

	-- Purple: Robux / Premium
	PURPLE = Color3.fromRGB(152, 56, 238),
	PURPLE_DARK = Color3.fromRGB(88, 28, 146),

	-- Gold / Blue accents
	GOLD = Color3.fromRGB(252, 212, 44),
	BLUE = Color3.fromRGB(38, 122, 244),
	BLUE_BRAKE = Color3.fromRGB(32, 136, 216),
}

-- Bold arcade font hierarchy (Row 9)
UiTheme.FONT_DISPLAY = Enum.Font.FredokaOne
UiTheme.FONT_ARCADE = Enum.Font.LuckiestGuy
UiTheme.FONT_BOLD = Enum.Font.GothamBold
UiTheme.FONT_MEDIUM = Enum.Font.GothamBold

function UiTheme.getSafeTopInset(): number
	local insetTopLeft = GuiService:GetGuiInset()
	return math.max(insetTopLeft.Y, 58)
end

function UiTheme.setModalBlur(enabled: boolean, size: number?)
	local blurSize = size or 14
	local existing = Lighting:FindFirstChild("ModalBackdropBlur")
	if enabled then
		local blur: BlurEffect
		if existing ~= nil and existing:IsA("BlurEffect") then
			blur = existing
		else
			blur = Instance.new("BlurEffect")
			blur.Name = "ModalBackdropBlur"
			blur.Parent = Lighting
		end
		blur.Size = blurSize
		blur.Enabled = true
	elseif existing ~= nil and existing:IsA("BlurEffect") then
		existing.Enabled = false
	end
end

function UiTheme.addCorner(parent: GuiObject, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

function UiTheme.addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function UiTheme.addTextStroke(parent: GuiObject, thickness: number?, color: Color3?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or UiTheme.COLORS.STROKE_DARK
	stroke.Thickness = thickness or 2.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = parent
	return stroke
end

function UiTheme.addSheen(parent: GuiObject, topLift: number?, bottomDark: number?): UIGradient
	local lift = topLift or 0.16
	local dark = bottomDark or 0.18
	local topColor = Color3.new(math.min(1, 1), math.min(1, 1), math.min(1, 1))
	local midColor = Color3.new(1 - lift * 0.25, 1 - lift * 0.25, 1 - lift * 0.25)
	local botColor = Color3.new(1 - dark, 1 - dark, 1 - dark)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(0.45, midColor),
		ColorSequenceKeypoint.new(1, botColor),
	})
	grad.Parent = parent
	return grad
end

function UiTheme.addBevel(parent: GuiObject, baseColor: Color3, cornerRadius: number?): Frame
	local r = cornerRadius or 10
	local bevel = Instance.new("Frame")
	bevel.Name = "BottomBevel"
	bevel.Size = UDim2.new(1, 0, 0, 5)
	bevel.Position = UDim2.new(0, 0, 1, -5)
	bevel.BackgroundColor3 = Color3.new(baseColor.R * 0.52, baseColor.G * 0.52, baseColor.B * 0.52)
	bevel.BackgroundTransparency = 0.15
	bevel.BorderSizePixel = 0
	bevel.ZIndex = parent.ZIndex
	bevel.Parent = parent
	UiTheme.addCorner(bevel, math.min(r, 6))
	return bevel
end

function UiTheme.addShadow(parent: GuiObject, cornerRadius: number?): Frame
	local r = cornerRadius or 12
	local shadow = Instance.new("Frame")
	shadow.Name = "DropShadow"
	shadow.Size = UDim2.new(1, 4, 1, 6)
	shadow.Position = UDim2.fromOffset(-2, 3)
	shadow.BackgroundColor3 = Color3.fromRGB(4, 8, 16)
	shadow.BackgroundTransparency = 0.55
	shadow.BorderSizePixel = 0
	shadow.ZIndex = math.max(1, parent.ZIndex - 1)
	shadow.Parent = parent
	UiTheme.addCorner(shadow, r)
	return shadow
end

function UiTheme.attachPressBounce(btn: GuiButton): UIScale
	local existing = btn:FindFirstChildOfClass("UIScale")
	local uiScale = existing or Instance.new("UIScale")
	uiScale.Parent = btn

	btn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			TweenService:Create(
				uiScale,
				TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 0.94 }
			):Play()
		end
	end)

	btn.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			TweenService:Create(
				uiScale,
				TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			):Play()
		end
	end)

	return uiScale
end

function UiTheme.styleCard(
	frame: Frame,
	borderColor: Color3?,
	cornerRadius: number?,
	strokeThickness: number?
)
	local r = cornerRadius or 12
	UiTheme.addCorner(frame, r)
	UiTheme.addSheen(frame, 0.10, 0.16)
	UiTheme.addStroke(frame, borderColor or UiTheme.COLORS.BORDER_SUBTLE, strokeThickness or 2)
end

function UiTheme.styleButton(
	btn: GuiButton,
	baseColor: Color3,
	strokeColor: Color3?,
	cornerRadius: number?
): UIScale
	local r = cornerRadius or 12
	btn.BackgroundColor3 = baseColor
	btn.AutoButtonColor = false
	UiTheme.addCorner(btn, r)
	UiTheme.addSheen(btn, 0.18, 0.22)
	UiTheme.addBevel(btn, baseColor, r)
	UiTheme.addStroke(
		btn,
		strokeColor
			or Color3.new(
				math.min(1, baseColor.R + 0.35),
				math.min(1, baseColor.G + 0.35),
				math.min(1, baseColor.B + 0.35)
			),
		2
	)
	return UiTheme.attachPressBounce(btn)
end

function UiTheme.addPadding(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
): UIPadding
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingRight = UDim.new(0, right)
	pad.PaddingBottom = UDim.new(0, bottom)
	pad.PaddingLeft = UDim.new(0, left)
	pad.Parent = parent
	return pad
end

-- Custom vector-composed icon badges replacing raw letter badges (Row 11)
function UiTheme.createIcon(parent: GuiObject, iconKind: string, sizePx: number): Frame
	local C = UiTheme.COLORS
	local box = Instance.new("Frame")
	box.Name = "Icon_" .. iconKind
	box.Size = UDim2.fromOffset(sizePx, sizePx)
	box.BackgroundTransparency = 1
	box.ZIndex = parent.ZIndex + 1
	box.Parent = parent

	local function part(
		name: string,
		sz: UDim2,
		pos: UDim2,
		col: Color3,
		radius: number?,
		rot: number?
	): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.Size = sz
		f.Position = pos
		f.BackgroundColor3 = col
		f.BorderSizePixel = 0
		f.Rotation = rot or 0
		f.ZIndex = box.ZIndex + 1
		f.Parent = box
		if radius ~= nil and radius > 0 then
			UiTheme.addCorner(f, radius)
		end
		return f
	end

	if iconKind == "fuel" or iconKind == "tank_capacity" or iconKind == "cell_potency" then
		-- Stylized Gas Can icon
		part("CanBody", UDim2.fromScale(0.72, 0.72), UDim2.fromScale(0.14, 0.24), C.ORANGE, 4)
		part("Handle", UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.24, 0.10), C.ORANGE, 2)
		part(
			"Spout",
			UDim2.fromScale(0.24, 0.16),
			UDim2.fromScale(0.64, 0.10),
			Color3.fromRGB(255, 224, 130),
			2,
			-30
		)
		part(
			"Cross1",
			UDim2.fromScale(0.42, 0.10),
			UDim2.fromScale(0.29, 0.54),
			C.ORANGE_DARK,
			2,
			45
		)
		part(
			"Cross2",
			UDim2.fromScale(0.42, 0.10),
			UDim2.fromScale(0.29, 0.54),
			C.ORANGE_DARK,
			2,
			-45
		)
	elseif
		iconKind == "shield"
		or iconKind == "hull"
		or iconKind == "max_integrity"
		or iconKind == "shield_potency"
		or iconKind == "flat_armor"
		or iconKind == "heavy_plating"
	then
		-- Layered Shield Crest icon
		local outer =
			part("ShieldOuter", UDim2.fromScale(0.78, 0.84), UDim2.fromScale(0.11, 0.08), C.CYAN, 6)
		UiTheme.addStroke(outer, C.TEXT_WHITE, 1.5)
		part(
			"ShieldInner",
			UDim2.fromScale(0.52, 0.58),
			UDim2.fromScale(0.24, 0.20),
			C.CYAN_DARK,
			4
		)
		part(
			"ShieldHighlight",
			UDim2.fromScale(0.22, 0.50),
			UDim2.fromScale(0.26, 0.22),
			Color3.fromRGB(180, 240, 255),
			3
		)
	elseif iconKind == "rubble" or iconKind == "coin" or iconKind == "score" then
		-- Faceted Gold Rubble / Coin icon
		local coin = part(
			"CoinOuter",
			UDim2.fromScale(0.84, 0.84),
			UDim2.fromScale(0.08, 0.08),
			C.GOLD,
			math.floor(sizePx * 0.42)
		)
		UiTheme.addStroke(coin, Color3.fromRGB(168, 114, 14), 1.5)
		part(
			"CoinInner",
			UDim2.fromScale(0.54, 0.54),
			UDim2.fromScale(0.23, 0.23),
			Color3.fromRGB(255, 242, 162),
			math.floor(sizePx * 0.27)
		)
		part("Gem", UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.36, 0.36), C.ORANGE, 2, 45)
	elseif
		iconKind == "throttle"
		or iconKind == "throttle_power"
		or iconKind == "fuel_efficiency"
		or iconKind == "throttle_response"
	then
		-- Flame Jet / Thruster Chevron icon
		part(
			"FlameOuter",
			UDim2.fromScale(0.52, 0.72),
			UDim2.fromScale(0.24, 0.14),
			Color3.fromRGB(255, 224, 96),
			8,
			45
		)
		part(
			"FlameCore",
			UDim2.fromScale(0.32, 0.46),
			UDim2.fromScale(0.34, 0.32),
			C.TEXT_WHITE,
			6,
			45
		)
	elseif iconKind == "air_brake" or iconKind == "brake" then
		-- Dual Air-Brake Wing Flaps icon
		part("WingL", UDim2.fromScale(0.42, 0.20), UDim2.fromScale(0.08, 0.34), C.TEXT_WHITE, 3, 28)
		part(
			"WingR",
			UDim2.fromScale(0.42, 0.20),
			UDim2.fromScale(0.50, 0.34),
			C.TEXT_WHITE,
			3,
			-28
		)
		part(
			"WingL2",
			UDim2.fromScale(0.36, 0.16),
			UDim2.fromScale(0.12, 0.62),
			Color3.fromRGB(170, 232, 255),
			3,
			28
		)
		part(
			"WingR2",
			UDim2.fromScale(0.36, 0.16),
			UDim2.fromScale(0.52, 0.62),
			Color3.fromRGB(170, 232, 255),
			3,
			-28
		)
	elseif
		iconKind == "warhead"
		or iconKind == "mass_class"
		or iconKind == "splash_radius"
		or iconKind == "weak_point_mult"
		or iconKind == "ricochet_mastery"
		or iconKind == "penetration"
	then
		-- Warhead / Explosion Starburst icon
		part("BlastA", UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.19, 0.19), C.RED_TRACK, 4, 0)
		part("BlastB", UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.19, 0.19), C.ORANGE, 4, 45)
		part("BlastCore", UDim2.fromScale(0.30, 0.30), UDim2.fromScale(0.35, 0.35), C.GOLD, 8, 0)
	elseif iconKind == "hull_regen" then
		-- Repair Cross icon
		part("PlusV", UDim2.fromScale(0.28, 0.74), UDim2.fromScale(0.36, 0.13), C.GREEN, 3)
		part("PlusH", UDim2.fromScale(0.74, 0.28), UDim2.fromScale(0.13, 0.36), C.GREEN, 3)
	elseif iconKind == "guidance" or iconKind == "turn_rate" or iconKind == "magnet_radius" then
		-- Guidance Target Reticle icon
		local ring = part(
			"Ring",
			UDim2.fromScale(0.74, 0.74),
			UDim2.fromScale(0.13, 0.13),
			C.GREEN_DARK,
			math.floor(sizePx * 0.4)
		)
		UiTheme.addStroke(ring, C.GREEN, 2)
		part("CrossH", UDim2.fromScale(0.84, 0.12), UDim2.fromScale(0.08, 0.44), C.GREEN, 2)
		part("CrossV", UDim2.fromScale(0.12, 0.84), UDim2.fromScale(0.44, 0.08), C.GREEN, 2)
		part("Dot", UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.39, 0.39), C.TEXT_WHITE, 6)
	else
		-- Default Rocket / Star badge
		part("Badge", UDim2.fromScale(0.72, 0.72), UDim2.fromScale(0.14, 0.14), C.GOLD, 5, 45)
		part("Core", UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.32, 0.32), C.TEXT_WHITE, 4)
	end

	return box
end

function UiTheme.formatNumber(n: number): string
	local rounded = math.floor(n + 0.5)
	local sign = if rounded < 0 then "-" else ""
	local s = tostring(math.abs(rounded))
	local out = ""
	local len = #s
	for i = 1, len do
		local posFromEnd = len - i + 1
		out ..= string.sub(s, i, i)
		if posFromEnd > 1 and (posFromEnd - 1) % 3 == 0 then
			out ..= ","
		end
	end
	return sign .. out
end

local jumpHideWired = false

-- v2.3 Row 3: Hide default Roblox mobile Jump button everywhere it overlaps UI
function UiTheme.hideJumpButtonAlways()
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local pg = player:FindFirstChild("PlayerGui")
	if pg == nil then
		return
	end

	local function suppressJump(root: Instance)
		local touchGui = root:FindFirstChild("TouchGui")
		if touchGui == nil then
			return
		end
		local frame = touchGui:FindFirstChild("TouchControlFrame")
		if frame == nil then
			return
		end
		local jumpBtn = frame:FindFirstChild("JumpButton")
		if jumpBtn ~= nil and jumpBtn:IsA("GuiObject") then
			jumpBtn.Visible = false
		end
	end

	suppressJump(pg)
	if not jumpHideWired then
		jumpHideWired = true
		pg.DescendantAdded:Connect(function(desc: Instance)
			if desc.Name == "JumpButton" and desc:IsA("GuiObject") then
				desc.Visible = false
				desc:GetPropertyChangedSignal("Visible"):Connect(function()
					if desc.Visible then
						desc.Visible = false
					end
				end)
			end
		end)
	end
end

function UiTheme.setTouchControlsVisible(visible: boolean)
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
	for _, controlName in { "DynamicThumbstickFrame", "ThumbstickFrame" } do
		local ctrl = frame:FindFirstChild(controlName)
		if ctrl ~= nil and ctrl:IsA("GuiObject") then
			ctrl.Visible = visible
		end
	end
	local jumpBtn = frame:FindFirstChild("JumpButton")
	if jumpBtn ~= nil and jumpBtn:IsA("GuiObject") then
		jumpBtn.Visible = false
	end
end

function UiTheme.promptMonetizationItem(itemId: string, onNotice: (string) -> ())
	local item = balance.MONETIZATION[itemId]
	if item == nil then
		onNotice("Coming Soon!")
		return
	end
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	if item.productId <= 0 then
		-- v2.3 Row 8/239: Clean "Coming Soon" notice instead of developer Stage-5 toast
		onNotice(string.format("%s — Coming Soon!", item.name))
		return
	end
	pcall(function()
		if item.kind == "gamepass" then
			MarketplaceService:PromptGamePassPurchase(player, item.productId)
		else
			MarketplaceService:PromptProductPurchase(player, item.productId)
		end
	end)
end

return UiTheme
