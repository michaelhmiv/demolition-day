--!strict
--[[
	UiTheme — shared palette, phone-first sizing helpers, and MarketplaceService
	wrapper for the 4 owner-approved Demolition Day v2.1 UI surfaces (§9D.13).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))

local UiTheme = {}

UiTheme.COLORS = {
	BG_DARK = Color3.fromRGB(13, 21, 35),
	PANEL_NAVY = Color3.fromRGB(24, 35, 52),
	CARD_DARK = Color3.fromRGB(15, 25, 41),
	CARD_ROW = Color3.fromRGB(28, 40, 58),
	BORDER_SUBTLE = Color3.fromRGB(72, 90, 115),
	DIVIDER = Color3.fromRGB(48, 62, 84),

	TEXT_WHITE = Color3.fromRGB(244, 248, 255),
	TEXT_MUTED = Color3.fromRGB(168, 184, 206),
	TEXT_DARK = Color3.fromRGB(15, 22, 34),

	ORANGE = Color3.fromRGB(242, 108, 22),
	ORANGE_HEADER = Color3.fromRGB(190, 82, 8),
	ORANGE_DARK = Color3.fromRGB(92, 36, 8),
	CYAN = Color3.fromRGB(46, 186, 248),
	GOLD = Color3.fromRGB(248, 210, 38),
	CRIMSON = Color3.fromRGB(220, 42, 56),
	GREEN = Color3.fromRGB(30, 182, 86),
	GREEN_DARK = Color3.fromRGB(18, 92, 52),
	BLUE = Color3.fromRGB(38, 114, 240),
	BLUE_BRAKE = Color3.fromRGB(44, 82, 182),
	PURPLE = Color3.fromRGB(142, 46, 226),
	PURPLE_DARK = Color3.fromRGB(96, 30, 148),
	RED_TRACK = Color3.fromRGB(224, 58, 68),
}

UiTheme.FONT_BOLD = Enum.Font.GothamBold
UiTheme.FONT_MEDIUM = Enum.Font.GothamMedium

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

function UiTheme.promptMonetizationItem(itemId: string, onNotice: (string) -> ())
	local item = balance.MONETIZATION[itemId]
	if item == nil then
		onNotice("Item unavailable.")
		return
	end
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	if item.productId <= 0 then
		onNotice(
			string.format(
				"%s (%d R$) — Creator Hub Product ID pending Stage 5 setup.",
				item.name,
				item.priceRobux
			)
		)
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
