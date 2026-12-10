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
local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))
local CurrencyFormat = require(Shared:WaitForChild("CurrencyFormat"))
local MetaSystem = require(Shared:WaitForChild("MetaSystem"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))
local UiLayout = require(Shared:WaitForChild("UiLayout"))
local HubLayout = require(Shared:WaitForChild("HubLayout"))
local CosmeticShop = require(Shared:WaitForChild("CosmeticShop"))
local CanyonGenerator = require(Shared:WaitForChild("CanyonGenerator"))
local RaceDepth = require(Shared:WaitForChild("RaceDepth"))
local Retention = require(Shared:WaitForChild("Retention"))
local LiveEvents = require(Shared:WaitForChild("LiveEvents"))
local MobilePerf = require(Shared:WaitForChild("MobilePerf"))
local Ftue = require(Shared:WaitForChild("FtueAccessibility"))

local RocketVisuals = require(script.Parent.Parent.RocketVisuals)
local UiTheme = require(script.Parent.UiTheme)

local HubSurface = {}

export type HubCallbacks = {
	onLaunchNormal: () -> (),
	onLaunchCotD: (string?) -> (),
	onOpenShop: () -> (),
	onCondemn: () -> (),
	onSpectate: (number) -> (),
	onRedeemCode: ((string) -> ())?,
	onClaimDailyLogin: (() -> ())?,
	-- FP5 items 232/235/237: PB ghost toggle, What's New gift, group perk.
	onTogglePBGhost: ((boolean) -> ())?,
	onClaimWhatsNewGift: (() -> ())?,
	onClaimGroupPerk: (() -> ())?,
	onRerollContract: ((number) -> ())?,
	onEquipCosmetic: ((string, string) -> ())?,
	onBuyRubbleSink: ((string) -> ())?,
	onPlayCosmeticSound: ((string) -> ())?,
	onStartCosmeticTrial: ((string) -> ())?,
	-- FP5 items 186/194/199: randomize toggle, VIP daily chest, wishlist pin.
	onToggleRandomizeCosmetics: ((boolean) -> ())?,
	onClaimVipDaily: (() -> ())?,
	-- FP5 item 208: THANK the Frenzy buyer (+10 RBL social pop).
	onThankFrenzy: (() -> ())?,
	onSetWishlist: ((string) -> ())?,
	onQueueRace: ((string, boolean, boolean?, string?, string?) -> ())?,
	onRaceReady: ((boolean) -> ())?,
	onInviteRacer: ((number) -> ())?,
	onNotice: (string) -> (),
}

export type HubHandle = {
	root: Frame,
	setVisible: (boolean) -> (),
	refresh: ({ [string]: any }) -> (),
	openDrawer: (string) -> (),
	openShopPacks: () -> (),
	openCodes: () -> (),
	isFrenzyOpen: () -> boolean,
	isDrawerOpen: () -> boolean,
	closeTopModal: () -> (),
}

export type PreviewTarget = {
	kind: string,
	key: string,
	model: Model?,
	root: Part?,
	angle: number,
	t: number,
	phase: number,
	burstParts: { Part }?,
	burstDirs: { Vector3 }?,
	burstGui: BillboardGui?,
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
	-- FP5 items 176-179: decal / wreck / launch-pad / gate-style slots.
	decal = {
		label = "Nose Art Decal",
		color = Color3.fromRGB(255, 224, 80),
		border = Color3.fromRGB(255, 224, 80),
	},
	wreck_fx = {
		label = "Wreck Style FX",
		color = Color3.fromRGB(180, 90, 255),
		border = Color3.fromRGB(180, 90, 255),
	},
	launch_pad = {
		label = "Launch Pad Skin",
		color = Color3.fromRGB(252, 212, 44),
		border = Color3.fromRGB(252, 212, 44),
	},
	gate_style = {
		label = "Distance Gate Style",
		color = Color3.fromRGB(56, 224, 255),
		border = Color3.fromRGB(56, 224, 255),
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

	-- HOTFIX 2026-12-10: hub chrome positions come from
	-- UiLayout.hubChromeRects (the single layout authority) so phone
	-- viewports get a compact, non-overlapping layout instead of the
	-- fixed desktop offsets that blanketed Michael's phone screen.
	-- Elements register in chromeTargets as they are created;
	-- layoutChrome (re)applies the rects at build end and on viewport
	-- changes.
	local chromeTargets: { [string]: GuiObject? } = {}
	local railLayoutRef: UIGridLayout? = nil
	local tickerSharedNow = false

	local function layoutChrome()
		local cam = workspace.CurrentCamera
		if cam == nil then
			return
		end
		local vp = cam.ViewportSize
		local rects = UiLayout.hubChromeRects(vp.X, vp.Y, topInset)
		tickerSharedNow = rects.sessionGoal == rects.ticker
		if not tickerSharedNow then
			-- Leaving the shared-slot mode: the countdown is always on.
			local tickerObj = chromeTargets.ticker
			if tickerObj ~= nil then
				tickerObj.Visible = true
			end
		end
		local function apply(name: string, rect: UiLayout.HubChromeRect?)
			local obj = chromeTargets[name]
			if obj ~= nil and rect ~= nil then
				obj.AnchorPoint = Vector2.new(0, 0)
				obj.Position = UDim2.fromOffset(rect.x, rect.y)
				obj.Size = UDim2.fromOffset(rect.w, rect.h)
			end
		end
		apply("coopBar", rects.coopBar)
		apply("rubblePill", rects.rubblePill)
		apply("divisionPill", rects.divisionPill)
		apply("vipDailyLbl", rects.vipDailyLbl)
		apply("quickJoinBtn", rects.quickJoinBtn)
		apply("leftRail", rects.leftRail)
		apply("ticker", rects.ticker)
		apply("sessionGoal", rects.sessionGoal)
		apply("launchCluster", rects.launchCluster)
		-- friendRow is one rect shared by the badge + invite button.
		local row = rects.friendRow
		local badge = chromeTargets.friendBadge
		if badge ~= nil and row ~= nil then
			badge.AnchorPoint = Vector2.new(0, 0)
			badge.Position = UDim2.fromOffset(row.x, row.y)
			badge.Size = UDim2.fromOffset(math.max(0, row.w - 120), row.h)
		end
		local invite = chromeTargets.inviteBtn
		if invite ~= nil and row ~= nil then
			invite.AnchorPoint = Vector2.new(0, 0)
			invite.Position = UDim2.fromOffset(row.x + row.w - 112, row.y)
			invite.Size = UDim2.fromOffset(112, row.h)
		end
		-- Launch cluster inner rows follow the cluster's density tier.
		local topRow = chromeTargets.clusterTopRow
		if topRow ~= nil then
			topRow.Size = UDim2.new(1, 0, 0, rects.clusterTopRow.h)
		end
		local mainRow = chromeTargets.clusterMainRow
		if mainRow ~= nil then
			mainRow.Position = UDim2.fromOffset(0, rects.clusterMainRow.y)
			mainRow.Size = UDim2.new(1, 0, 0, rects.clusterMainRow.h)
		end
		if railLayoutRef ~= nil then
			railLayoutRef.CellSize = UDim2.fromOffset(rects.navTile.w, rects.navTile.h)
		end
	end
	local latestFlyers: { { [string]: any } } = {}
	local raceOpenBuilds = false
	local raceAutoBackfill = true
	local raceKind = "sprint"
	local pendingGiftItemId = ""
	local selectedShopTab = "featured"
	local activePreviewItem: { [string]: any }? = nil
	local drawerCardScale: UIScale? = nil
	-- FP4 rows 191-193: every shop thumbnail + the big preview register an
	-- animation target here (spin / trail loop / shatter loop); the angles
	-- persist per cosmetic across list refreshes.
	local previewTargets: { PreviewTarget } = {}
	-- FP5 item 198: 30Hz preview stepping accumulator (30-60 FPS budget).
	local previewStepAcc = 0
	-- FP5 item 188: Rarity Shine sweep frames on Epic+ cards, stepped in
	-- the same capped preview loop and cleared with every drawer rebuild.
	local rarityShineFrames: { { frame: Frame, delaySeconds: number, sweepSeconds: number } } = {}
	local previewAngleByKey: { [string]: number } = {}
	local previewDragTarget: PreviewTarget? = nil
	local lastPreviewDragX = 0
	local shopFilterMode = "all"
	local contractsTab = "contracts"
	local loginPopupShown = false
	local dailyRewardClaimedDate = ""
	local _ = dailyRewardClaimedDate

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
	-- Row 101: this pill is the SINGLE home of the coop meter (the 3D
	-- billboard in HubBuilder was removed so they cannot stack).
	local topCenter = Instance.new("Frame")
	topCenter.Name = "TopCenterCluster"
	topCenter.Size = UDim2.new(UiLayout.HUB_COOP_WIDTH_SCALE, 0, 0, 42)
	topCenter.AnchorPoint = Vector2.new(0.5, 0)
	topCenter.Position = UDim2.new(0.5, 0, 0, topInset + 4)
	topCenter.BackgroundTransparency = 1
	topCenter.ZIndex = 6
	topCenter.Parent = root
	chromeTargets.coopBar = topCenter

	-- Row 102: Rubble balance anchored top-left in the safe area, never
	-- floating upper-mid-left next to the coop pill.
	local rubblePill = Instance.new("TextLabel")
	rubblePill.Name = "HubRubblePill"
	rubblePill.Size =
		UDim2.fromOffset(UiLayout.HUB_RUBBLE_PILL_WIDTH, UiLayout.HUB_RUBBLE_PILL_HEIGHT)
	rubblePill.Position = UDim2.fromOffset(UiLayout.HUB_RUBBLE_PILL_X, topInset + 4)
	rubblePill.BackgroundColor3 = C.CARD_DARK
	rubblePill.BackgroundTransparency = 0.14
	rubblePill.Font = UiTheme.FONT_DISPLAY
	rubblePill.Text = "0 RBL"
	rubblePill.TextColor3 = C.GOLD
	rubblePill.TextSize = 15
	rubblePill.ZIndex = 7
	rubblePill.Parent = root
	UiTheme.addCorner(rubblePill, 10)
	local rubbleStroke = UiTheme.addStroke(rubblePill, C.GOLD, 2)
	UiTheme.addTextStroke(rubblePill, 2)
	chromeTargets.rubblePill = rubblePill

	-- FP5 item 219: glowing VIP Daily Bonus indicator on the Hub HUD.
	local vipDailyLbl = Instance.new("TextLabel")
	vipDailyLbl.Name = "VipDailyBonusIndicator"
	vipDailyLbl.Size = UDim2.fromOffset(UiLayout.HUB_RUBBLE_PILL_WIDTH + 72, 22)
	vipDailyLbl.Position = UDim2.fromOffset(UiLayout.HUB_RUBBLE_PILL_X, topInset + 76)
	vipDailyLbl.BackgroundColor3 = Color3.fromRGB(74, 52, 8)
	vipDailyLbl.BackgroundTransparency = 0.10
	vipDailyLbl.Font = UiTheme.FONT_DISPLAY
	vipDailyLbl.Text = ""
	vipDailyLbl.TextColor3 = C.GOLD
	vipDailyLbl.TextSize = 11
	vipDailyLbl.Visible = false
	vipDailyLbl.ZIndex = 7
	vipDailyLbl.Parent = root
	UiTheme.addCorner(vipDailyLbl, 8)
	UiTheme.addStroke(vipDailyLbl, C.GOLD, 2.5)
	UiTheme.addTextStroke(vipDailyLbl, 1.5)
	chromeTargets.vipDailyLbl = vipDailyLbl

	-- FP5 item 141: Race Rating / Division badge on the hub HUD nameplate.
	local divisionPill = Instance.new("TextLabel")
	divisionPill.Name = "RaceDivisionBadge"
	divisionPill.Size = UDim2.fromOffset(UiLayout.HUB_RUBBLE_PILL_WIDTH + 72, 24)
	divisionPill.Position = UDim2.fromOffset(UiLayout.HUB_RUBBLE_PILL_X, topInset + 48)
	divisionPill.BackgroundColor3 = Color3.fromRGB(38, 30, 10)
	divisionPill.BackgroundTransparency = 0.14
	divisionPill.Font = UiTheme.FONT_DISPLAY
	divisionPill.Text = "RATING: BRONZE 1000"
	divisionPill.TextColor3 = C.GOLD
	divisionPill.TextSize = 12
	divisionPill.TextScaled = true
	divisionPill.ZIndex = 7
	divisionPill.Parent = root
	UiTheme.addCorner(divisionPill, 8)
	UiTheme.addStroke(divisionPill, C.GOLD, 1.5)
	UiTheme.addTextStroke(divisionPill, 1.5)
	chromeTargets.divisionPill = divisionPill

	-- FP5 item 136: QUICK JOIN RACE glow button (green while anyone queues).
	local quickJoinBtn = Instance.new("TextButton")
	quickJoinBtn.Name = "QuickJoinRaceButton"
	quickJoinBtn.Size = UDim2.fromOffset(230, 38)
	quickJoinBtn.Position = UDim2.fromOffset(UiLayout.HUB_RUBBLE_PILL_X, topInset + 78)
	quickJoinBtn.Font = UiTheme.FONT_DISPLAY
	quickJoinBtn.Text = "QUICK JOIN RACE (1/4 IN QUEUE - TAP TO JOIN!)"
	quickJoinBtn.TextColor3 = C.TEXT_WHITE
	quickJoinBtn.TextSize = 12
	quickJoinBtn.TextScaled = true
	quickJoinBtn.Visible = false
	quickJoinBtn.ZIndex = 8
	quickJoinBtn.Parent = root
	chromeTargets.quickJoinBtn = quickJoinBtn
	UiTheme.styleButton(quickJoinBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
	local quickJoinStroke = quickJoinBtn:FindFirstChildOfClass("UIStroke")
	if quickJoinStroke ~= nil then
		TweenService:Create(
			quickJoinStroke,
			TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Thickness = 3.5 }
		):Play()
	end
	UiTheme.addTextStroke(quickJoinBtn, 1.5)
	quickJoinBtn.Activated:Connect(function()
		if callbacks.onQueueRace ~= nil then
			callbacks.onQueueRace("ffa", raceOpenBuilds, raceAutoBackfill, raceKind, "")
		end
	end)

	-- FP5 items 164/174: FRIEND BONUS badge + INVITE FRIENDS button
	-- (Roblox native SocialService prompt) under the coop pill.
	local friendBonusBadge = Instance.new("TextLabel")
	friendBonusBadge.Name = "FriendBonusBadge"
	friendBonusBadge.Size = UDim2.fromOffset(320, 26)
	friendBonusBadge.AnchorPoint = Vector2.new(0.5, 0)
	friendBonusBadge.Position = UDim2.new(0.5, 0, 0, topInset + 50)
	friendBonusBadge.BackgroundColor3 = Color3.fromRGB(28, 52, 36)
	friendBonusBadge.BackgroundTransparency = 0.12
	friendBonusBadge.Font = UiTheme.FONT_DISPLAY
	friendBonusBadge.Text = ""
	friendBonusBadge.TextColor3 = C.GREEN
	friendBonusBadge.TextSize = 13
	friendBonusBadge.TextScaled = true
	friendBonusBadge.Visible = false
	friendBonusBadge.ZIndex = 8
	friendBonusBadge.Parent = root
	chromeTargets.friendBadge = friendBonusBadge
	UiTheme.addCorner(friendBonusBadge, 8)
	UiTheme.addStroke(friendBonusBadge, C.GREEN, 1.5)
	UiTheme.addTextStroke(friendBonusBadge, 1.5)

	local inviteFriendsBtn = Instance.new("TextButton")
	inviteFriendsBtn.Name = "InviteFriendsButton"
	inviteFriendsBtn.Size = UDim2.fromOffset(320, 36)
	inviteFriendsBtn.AnchorPoint = Vector2.new(0.5, 0)
	inviteFriendsBtn.Position = UDim2.new(0.5, 0, 0, topInset + 80)
	inviteFriendsBtn.Font = UiTheme.FONT_DISPLAY
	inviteFriendsBtn.Text = "INVITE FRIENDS"
	inviteFriendsBtn.TextColor3 = C.TEXT_WHITE
	inviteFriendsBtn.TextSize = 14
	inviteFriendsBtn.ZIndex = 8
	inviteFriendsBtn.Parent = root
	chromeTargets.inviteBtn = inviteFriendsBtn
	UiTheme.styleButton(inviteFriendsBtn, C.CYAN_DARK, C.CYAN, 10)
	UiTheme.addTextStroke(inviteFriendsBtn, 1.5)
	inviteFriendsBtn.Activated:Connect(function()
		local plr = Players.LocalPlayer
		if plr ~= nil then
			pcall(function()
				SocialService:PromptGameInvite(plr)
			end)
		end
	end)

	-- FP5 item 234: Event / Update Countdown signage pill.
	local updateCountdownLbl = Instance.new("TextLabel")
	updateCountdownLbl.Name = "UpdateCountdownSign"
	updateCountdownLbl.Size = UDim2.fromOffset(320, 24)
	updateCountdownLbl.AnchorPoint = Vector2.new(0.5, 0)
	updateCountdownLbl.Position = UDim2.new(0.5, 0, 0, topInset + 122)
	updateCountdownLbl.BackgroundColor3 = Color3.fromRGB(52, 36, 10)
	updateCountdownLbl.BackgroundTransparency = 0.15
	updateCountdownLbl.Font = UiTheme.FONT_DISPLAY
	updateCountdownLbl.Text = Retention.updateCountdownText(os.date("!%Y-%m-%d"))
	updateCountdownLbl.TextColor3 = C.GOLD
	updateCountdownLbl.TextSize = 12
	updateCountdownLbl.TextScaled = true
	updateCountdownLbl.ZIndex = 8
	updateCountdownLbl.Parent = root
	updateCountdownLbl.ZIndex = 8
	updateCountdownLbl.Parent = root
	chromeTargets.ticker = updateCountdownLbl
	UiTheme.addCorner(updateCountdownLbl, 8)
	UiTheme.addStroke(updateCountdownLbl, C.GOLD, 1.5)
	UiTheme.addTextStroke(updateCountdownLbl, 1.5)

	-- FP5 item 244: Session Goal nudge (shown when one upgrade from a tier).
	local sessionGoalLbl = Instance.new("TextLabel")
	sessionGoalLbl.Name = "SessionGoalNudge"
	sessionGoalLbl.Size = UDim2.fromOffset(320, 24)
	sessionGoalLbl.AnchorPoint = Vector2.new(0.5, 0)
	sessionGoalLbl.Position = UDim2.new(0.5, 0, 0, topInset + 150)
	sessionGoalLbl.BackgroundColor3 = Color3.fromRGB(16, 44, 52)
	sessionGoalLbl.BackgroundTransparency = 0.15
	sessionGoalLbl.Font = UiTheme.FONT_DISPLAY
	sessionGoalLbl.Text = ""
	sessionGoalLbl.TextColor3 = C.CYAN
	sessionGoalLbl.TextSize = 12
	sessionGoalLbl.TextScaled = true
	sessionGoalLbl.Visible = false
	sessionGoalLbl.ZIndex = 8
	sessionGoalLbl.Parent = root
	chromeTargets.sessionGoal = sessionGoalLbl
	UiTheme.addCorner(sessionGoalLbl, 8)
	UiTheme.addStroke(sessionGoalLbl, C.CYAN, 1.5)
	UiTheme.addTextStroke(sessionGoalLbl, 1.5)

	-- FP5 item 229: 7-Day Login Streak popup (first daily join, once per
	-- session). Tiles rebuild from Retention.loginStreakTiles on show.
	local loginPopup = Instance.new("Frame")
	loginPopup.Name = "LoginStreakPopup"
	loginPopup.Size = UDim2.fromOffset(360, 210)
	loginPopup.AnchorPoint = Vector2.new(0.5, 0.5)
	loginPopup.Position = UDim2.fromScale(0.5, 0.42)
	loginPopup.BackgroundColor3 = C.PANEL_NAVY
	loginPopup.Visible = false
	loginPopup.ZIndex = 40
	loginPopup.Parent = root
	UiTheme.styleCard(loginPopup, C.GOLD, 14, 2)
	local loginPopupTitle = Instance.new("TextLabel")
	loginPopupTitle.Size = UDim2.new(1, -20, 0, 26)
	loginPopupTitle.Position = UDim2.fromOffset(10, 8)
	loginPopupTitle.BackgroundTransparency = 1
	loginPopupTitle.Font = UiTheme.FONT_ARCADE
	loginPopupTitle.Text = "7-DAY LOGIN STREAK!"
	loginPopupTitle.TextColor3 = C.GOLD
	loginPopupTitle.TextSize = 18
	loginPopupTitle.TextScaled = true
	loginPopupTitle.ZIndex = 41
	loginPopupTitle.Parent = loginPopup
	UiTheme.addTextStroke(loginPopupTitle, 2)
	local loginTilesRow = Instance.new("Frame")
	loginTilesRow.Size = UDim2.new(1, -20, 0, 58)
	loginTilesRow.Position = UDim2.fromOffset(10, 42)
	loginTilesRow.BackgroundTransparency = 1
	loginTilesRow.ZIndex = 41
	loginTilesRow.Parent = loginPopup
	local loginTilesLayout = Instance.new("UIListLayout")
	loginTilesLayout.FillDirection = Enum.FillDirection.Horizontal
	loginTilesLayout.Padding = UDim.new(0, 4)
	loginTilesLayout.Parent = loginTilesRow
	local loginPopupSub = Instance.new("TextLabel")
	loginPopupSub.Size = UDim2.new(1, -20, 0, 30)
	loginPopupSub.Position = UDim2.fromOffset(10, 106)
	loginPopupSub.BackgroundTransparency = 1
	loginPopupSub.Font = UiTheme.FONT_BOLD
	loginPopupSub.Text = "Day 7 unlocks the exclusive APEX CARBON skin!"
	loginPopupSub.TextColor3 = C.TEXT_MUTED
	loginPopupSub.TextSize = 12
	loginPopupSub.TextWrapped = true
	loginPopupSub.ZIndex = 41
	loginPopupSub.Parent = loginPopup
	local loginClaimBtn = Instance.new("TextButton")
	loginClaimBtn.Name = "LoginStreakClaimButton"
	loginClaimBtn.Size = UDim2.new(0.58, -8, 0, 42)
	loginClaimBtn.Position = UDim2.fromOffset(10, 144)
	loginClaimBtn.Font = UiTheme.FONT_ARCADE
	loginClaimBtn.Text = "CLAIM TODAY!"
	loginClaimBtn.TextColor3 = C.TEXT_DARK
	loginClaimBtn.TextSize = 15
	loginClaimBtn.ZIndex = 41
	loginClaimBtn.Parent = loginPopup
	UiTheme.styleButton(loginClaimBtn, C.GOLD, C.GOLD, 10)
	loginClaimBtn.Activated:Connect(function()
		loginPopup.Visible = false
		if callbacks.onClaimDailyLogin ~= nil then
			callbacks.onClaimDailyLogin()
		end
	end)
	local loginCloseBtn = Instance.new("TextButton")
	loginCloseBtn.Name = "LoginStreakCloseButton"
	loginCloseBtn.Size = UDim2.new(0.38, -8, 0, 42)
	loginCloseBtn.Position = UDim2.new(0.58, 2, 0, 144)
	loginCloseBtn.Font = UiTheme.FONT_DISPLAY
	loginCloseBtn.Text = "LATER"
	loginCloseBtn.TextColor3 = C.TEXT_WHITE
	loginCloseBtn.TextSize = 13
	loginCloseBtn.ZIndex = 41
	loginCloseBtn.Parent = loginPopup
	UiTheme.styleButton(loginCloseBtn, C.CARD_ROW, C.BORDER_SUBTLE, 10)
	loginCloseBtn.Activated:Connect(function()
		loginPopup.Visible = false
	end)
	local coopPill = Instance.new("Frame")
	coopPill.Name = "CoopMeterPill"
	coopPill.Size = UDim2.fromScale(1, 1)
	coopPill.Position = UDim2.fromScale(0, 0)
	coopPill.BackgroundColor3 = C.PANEL_NAVY
	coopPill.BackgroundTransparency = 0.14
	coopPill.ZIndex = 7
	coopPill.Parent = topCenter
	UiTheme.styleCard(coopPill, C.ORANGE, 10, 1.5)

	local coopText = Instance.new("TextLabel")
	coopText.Size = UDim2.new(1, -48, 0, 18)
	coopText.Position = UDim2.fromOffset(8, 3)
	coopText.BackgroundTransparency = 1
	coopText.Font = UiTheme.FONT_DISPLAY
	coopText.Text = "SERVER DESTRUCTION: 0 / 50,000"
	coopText.TextColor3 = Color3.fromRGB(255, 224, 150)
	coopText.TextSize = 11
	coopText.TextScaled = true
	coopText.TextXAlignment = Enum.TextXAlignment.Left
	coopText.ZIndex = 8
	coopText.Parent = coopPill

	-- Pulsing 2x FRENZY icon at the right end of the Co-op bar (v2.3 Row 42)
	local coopFrenzyBadge = Instance.new("TextLabel")
	coopFrenzyBadge.Name = "FrenzyIcon"
	coopFrenzyBadge.Size = UDim2.fromOffset(34, 24)
	coopFrenzyBadge.Position = UDim2.new(1, -40, 0.5, -12)
	coopFrenzyBadge.BackgroundColor3 = C.ORANGE_HEADER -- row 22: purple reserved for Robux buttons
	coopFrenzyBadge.Font = UiTheme.FONT_DISPLAY
	coopFrenzyBadge.Text = "⚡2x"
	coopFrenzyBadge.TextColor3 = C.GOLD
	coopFrenzyBadge.TextSize = 12
	coopFrenzyBadge.ZIndex = 9
	coopFrenzyBadge.Parent = coopPill
	UiTheme.addCorner(coopFrenzyBadge, 6)
	UiTheme.addStroke(coopFrenzyBadge, C.GOLD, 1.5)

	local coopBarBg = Instance.new("Frame")
	coopBarBg.Size = UDim2.new(1, -54, 0, 9)
	coopBarBg.Position = UDim2.fromOffset(8, 26)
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
	-- LEFT CORNER RAIL: Compact square icon+label tiles (v2.3 Row 39/40/44)
	------------------------------------------------------------------------
	-- Row 103: compact 56x56 square icon tiles (2 columns x 3 rows) with
	-- tiny labels underneath, instead of a full-height button column.
	local leftRail = Instance.new("Frame")
	leftRail.Name = "CornerNavRail"
	leftRail.Size = UDim2.fromOffset(UiLayout.hubNavRailWidth(), UiLayout.hubNavRailHeight())
	leftRail.Position = UDim2.fromOffset(10, topInset + 52)
	leftRail.BackgroundTransparency = 1
	leftRail.ZIndex = 7
	leftRail.Parent = root
	chromeTargets.leftRail = leftRail

	local railLayout = Instance.new("UIGridLayout")
	railLayout.CellSize = UDim2.fromOffset(UiLayout.HUB_NAV_TILE_PX, UiLayout.HUB_NAV_TILE_PX)
	railLayout.CellPadding = UDim2.fromOffset(UiLayout.HUB_NAV_GAP_PX, UiLayout.HUB_NAV_GAP_PX)
	railLayout.SortOrder = Enum.SortOrder.LayoutOrder
	railLayout.Parent = leftRail
	railLayoutRef = railLayout

	local activeDrawerName = ""
	local closeDrawerBtn: TextButton -- forward-declared for gamepad nav in openDrawer
	local drawerBackdrop: Frame
	local drawerTitle: TextLabel
	local drawerBody: ScrollingFrame
	local refreshDrawerContent: () -> () = function() end

	local function closeDrawer()
		activeDrawerName = ""
		drawerBackdrop.Visible = false
		-- FP5 item 198: preview targets die with the modal (no stale
		-- ViewportFrames animate behind the hub).
		table.clear(previewTargets)
		table.clear(rarityShineFrames)
		previewDragTarget = nil
		previewStepAcc = 0
		UiTheme.setModalBlur(false)
		-- Row 104: the mobile Jump button stays hidden under any modal.
		UiTheme.hideJumpButtonAlways()
	end

	local function openDrawer(name: string)
		activeDrawerName = name
		activePreviewItem = nil
		drawerBackdrop.Visible = true
		-- FP5 item 311: gamepad focus starts on the drawer CLOSE button.
		GuiService.SelectedObject = closeDrawerBtn
		UiTheme.hideJumpButtonAlways()
		UiTheme.setModalBlur(true, 10)
		if drawerCardScale ~= nil then
			drawerCardScale.Scale = 0.92
			TweenService:Create(
				drawerCardScale,
				TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			):Play()
		end
		refreshDrawerContent()
	end

	local function makeBadgeDot(parentBtn: GuiObject, name: string): TextLabel
		local dot = Instance.new("TextLabel")
		dot.Name = name
		dot.Size = UDim2.fromOffset(18, 18)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.new(1, -2, 0, 2)
		dot.BackgroundColor3 = C.CRIMSON
		dot.Font = UiTheme.FONT_DISPLAY
		dot.Text = "!"
		dot.TextColor3 = C.TEXT_WHITE
		dot.TextSize = 12
		dot.Visible = false
		dot.ZIndex = 10
		dot.Parent = parentBtn
		UiTheme.addCorner(dot, 9)
		UiTheme.addStroke(dot, C.GOLD, 1.5)
		return dot
	end

	local function makeNavButton(
		name: string,
		order: number,
		iconGlyph: string,
		label: string,
		color: Color3,
		onClick: () -> ()
	): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.fromOffset(UiLayout.HUB_NAV_TILE_PX, UiLayout.HUB_NAV_TILE_PX)
		btn.Text = ""
		btn.ZIndex = 8
		btn.Parent = leftRail
		UiTheme.styleButton(btn, color, nil, 10)

		local glyph = Instance.new("TextLabel")
		glyph.Size = UDim2.new(1, 0, 0, 24)
		glyph.Position = UDim2.fromOffset(0, 2)
		glyph.BackgroundTransparency = 1
		glyph.Font = UiTheme.FONT_DISPLAY
		glyph.Text = iconGlyph
		glyph.TextColor3 = C.TEXT_WHITE
		glyph.TextSize = 18
		glyph.ZIndex = 9
		glyph.Parent = btn

		local lbl = Instance.new("TextLabel")
		lbl.Name = "NavLabel"
		lbl.Size = UDim2.new(1, -4, 0, 14)
		lbl.Position = UDim2.fromOffset(2, 28)
		lbl.BackgroundTransparency = 1
		lbl.Font = UiTheme.FONT_DISPLAY
		lbl.Text = label
		lbl.TextColor3 = C.TEXT_WHITE
		lbl.TextSize = 10
		lbl.TextScaled = true
		lbl.ZIndex = 9
		lbl.Parent = btn
		UiTheme.addTextStroke(lbl, 1.5)

		btn.Activated:Connect(onClick)
		return btn
	end

	local garageBtn = makeNavButton("GarageButton", 1, "🚀", "GARAGE", C.BLUE, function()
		closeDrawer()
		callbacks.onOpenShop()
	end)
	local garageDot = makeBadgeDot(garageBtn, "UpgradeDot")

	local shopNavBtn = makeNavButton(
		"ShopDrawerButton",
		2,
		"★",
		"SHOP",
		Color3.fromRGB(176, 124, 18),
		function()
			openDrawer("shop")
		end
	)
	local shopDot = makeBadgeDot(shopNavBtn, "DailyRewardDot")
	-- FP5 item 319: a big gold ARROW (never a bait dot) only while the
	-- free daily reward is actually ready to claim.
	shopDot.Text = Ftue.SHOP_ARROW_TEXT
	shopDot.Size = UDim2.fromOffset(24, 24)
	shopDot.BackgroundColor3 = C.GOLD
	shopDot.TextColor3 = C.BG_DARK

	local contractsNavBtn = makeNavButton(
		"ContractsDrawerButton",
		3,
		"📋",
		"CONTRACTS",
		C.ORANGE,
		function()
			openDrawer("contracts")
		end
	)
	local contractsDot = makeBadgeDot(contractsNavBtn, "ContractsDot")

	makeNavButton("RacesDrawerButton", 4, "🏁", "RACES", C.CRIMSON, function()
		openDrawer("races")
	end)
	local spectateBtn = makeNavButton(
		"SpectateDrawerButton",
		5,
		"👁",
		"SPECTATE",
		C.CYAN_DARK,
		function()
			openDrawer("spectate")
		end
	)
	-- Row 149: pulsing LIVE dot + flyer count on the spectate tile.
	local spectateLiveDot = Instance.new("TextLabel")
	spectateLiveDot.Name = "SpectateLiveDot"
	spectateLiveDot.Size = UDim2.fromOffset(14, 14)
	spectateLiveDot.AnchorPoint = Vector2.new(0.5, 0.5)
	spectateLiveDot.Position = UDim2.new(1, -2, 0, 2)
	spectateLiveDot.BackgroundColor3 = C.CRIMSON
	spectateLiveDot.Font = UiTheme.FONT_DISPLAY
	spectateLiveDot.Text = "●"
	spectateLiveDot.TextColor3 = C.TEXT_WHITE
	spectateLiveDot.TextSize = 10
	spectateLiveDot.Visible = false
	spectateLiveDot.ZIndex = 10
	spectateLiveDot.Parent = spectateBtn
	UiTheme.addCorner(spectateLiveDot, 7)
	UiTheme.addStroke(spectateLiveDot, C.GOLD, 1.5)
	TweenService:Create(
		spectateLiveDot,
		TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ BackgroundTransparency = 0.45 }
	):Play()

	-- Pulsing One-Time Starter Pack Hub HUD badge offered after Run 3-4 (Row 44)
	local starterPackBtn = Instance.new("TextButton")
	starterPackBtn.Name = "StarterPackBadge"
	starterPackBtn.LayoutOrder = 6
	starterPackBtn.Size = UDim2.fromOffset(UiLayout.HUB_NAV_TILE_PX, UiLayout.HUB_NAV_TILE_PX)
	starterPackBtn.Font = UiTheme.FONT_DISPLAY
	starterPackBtn.Text = "STARTER\n"
		.. UiTheme.formatRobux(UiTheme.getDisplayPriceRobux("prod_starter_pack"))
	starterPackBtn.TextColor3 = C.GOLD
	starterPackBtn.TextSize = 11
	starterPackBtn.Visible = false
	starterPackBtn.ZIndex = 8
	starterPackBtn.Parent = leftRail
	UiTheme.styleRobuxButton(starterPackBtn, 10)
	-- Fix Pass 4 row 11: gold shimmer border so the Starter Pack pops.
	local starterStroke = starterPackBtn:FindFirstChildOfClass("UIStroke")
	if starterStroke ~= nil then
		starterStroke.Color = C.GOLD
		starterStroke.Thickness = 3
		TweenService:Create(
			starterStroke,
			TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Thickness = 4.5 }
		):Play()
	end
	UiTheme.addTextStroke(starterPackBtn, 1.5)
	starterPackBtn.Activated:Connect(function()
		openDrawer("starter")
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
	bottomRight.Size =
		UDim2.fromOffset(UiLayout.HUB_LAUNCH_CLUSTER_WIDTH, UiLayout.HUB_LAUNCH_CLUSTER_HEIGHT)
	bottomRight.AnchorPoint = Vector2.new(1, 1)
	bottomRight.Position = UDim2.new(1, -16, 1, -16)
	bottomRight.BackgroundTransparency = 1
	bottomRight.ZIndex = 7
	bottomRight.Parent = root
	chromeTargets.launchCluster = bottomRight

	local topActionRow = Instance.new("Frame")
	topActionRow.Size = UDim2.new(1, 0, 0, 48)
	topActionRow.BackgroundTransparency = 1
	topActionRow.ZIndex = 7
	topActionRow.Parent = bottomRight
	chromeTargets.clusterTopRow = topActionRow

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
		-- FP4 row 207: dedicated Daily Course pre-launch modal.
		openDrawer("cotd")
	end)

	-- Distinct prestige purple/crimson CONDEMN! button with progress bar (v2.3 Row 48)
	local condemnBtn = Instance.new("TextButton")
	condemnBtn.Name = "CondemnButton"
	condemnBtn.Size = UDim2.fromScale(0.41, 1)
	condemnBtn.Position = UDim2.fromScale(0.59, 0)
	condemnBtn.Text = ""
	condemnBtn.ClipsDescendants = true
	condemnBtn.ZIndex = 8
	condemnBtn.Parent = topActionRow
	UiTheme.styleButton(condemnBtn, Color3.fromRGB(96, 44, 150), C.GOLD, 12)

	local condemnLbl = Instance.new("TextLabel")
	condemnLbl.Size = UDim2.new(1, -8, 0, 24)
	condemnLbl.Position = UDim2.fromOffset(4, 6)
	condemnLbl.BackgroundTransparency = 1
	condemnLbl.Font = UiTheme.FONT_DISPLAY
	condemnLbl.Text = "★ PRESTIGE" -- FP5 item 324: refresh rewrites with the full label
	condemnLbl.TextColor3 = C.GOLD
	condemnLbl.TextSize = 13
	condemnLbl.ZIndex = 9
	condemnLbl.Parent = condemnBtn
	UiTheme.addTextStroke(condemnLbl, 2)

	local condemnProgBg = Instance.new("Frame")
	condemnProgBg.Size = UDim2.new(1, -16, 0, 6)
	condemnProgBg.Position = UDim2.new(0, 8, 1, -12)
	condemnProgBg.BackgroundColor3 = C.BG_DARK
	condemnProgBg.ClipsDescendants = true
	condemnProgBg.ZIndex = 9
	condemnProgBg.Parent = condemnBtn
	UiTheme.addCorner(condemnProgBg, 3)

	local condemnProgFill = Instance.new("Frame")
	condemnProgFill.Size = UDim2.fromScale(0, 1)
	condemnProgFill.BackgroundColor3 = C.GOLD
	condemnProgFill.BorderSizePixel = 0
	condemnProgFill.ZIndex = 10
	condemnProgFill.Parent = condemnProgBg
	UiTheme.addCorner(condemnProgFill, 3)

	condemnBtn.Activated:Connect(function()
		openDrawer("condemn")
	end)

	local mainLaunchRow = Instance.new("Frame")
	mainLaunchRow.Size = UDim2.new(1, 0, 0, 90)
	mainLaunchRow.Position = UDim2.fromOffset(0, 56)
	mainLaunchRow.BackgroundTransparency = 1
	mainLaunchRow.ZIndex = 7
	mainLaunchRow.Parent = bottomRight
	chromeTargets.clusterMainRow = mainLaunchRow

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
	-- FP5 item 301: pulsing scale for the first-rocket prompt (brand-new only).
	local firstLaunchScale = Instance.new("UIScale")
	firstLaunchScale.Name = "FirstLaunchPulseScale"
	firstLaunchScale.Parent = launchBtn
	local firstLaunchPulseTween: Tween? = nil
	local firstLaunchPulsing = false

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
	UiTheme.styleRobuxButton(frenzyBtn, 14)

	local frenzyTitle = Instance.new("TextLabel")
	frenzyTitle.Size = UDim2.new(1, -12, 0.44, 0)
	frenzyTitle.Position = UDim2.fromOffset(6, 7)
	frenzyTitle.BackgroundTransparency = 1
	frenzyTitle.Font = UiTheme.FONT_DISPLAY
	frenzyTitle.Text = "2x FRENZY\n15 MIN"
	frenzyTitle.TextColor3 = C.TEXT_WHITE
	frenzyTitle.TextSize = 12
	frenzyTitle.TextScaled = true
	frenzyTitle.ZIndex = 9
	frenzyTitle.Parent = frenzyBtn
	UiTheme.addTextStroke(frenzyTitle, 2)

	-- v2.3 Row 20: Clean price label with safe bottom margin (zero border overflow)
	local frenzyPrice = Instance.new("TextLabel")
	frenzyPrice.Size = UDim2.new(1, -16, 0.30, 0)
	frenzyPrice.Position = UDim2.new(0, 8, 0.56, 0)
	frenzyPrice.BackgroundTransparency = 1
	frenzyPrice.Font = UiTheme.FONT_DISPLAY
	frenzyPrice.Text = UiTheme.formatRobux(UiTheme.getDisplayPriceRobux("prod_server_frenzy"))
	frenzyPrice.TextColor3 = C.GOLD
	frenzyPrice.TextSize = 14
	frenzyPrice.TextScaled = true
	frenzyPrice.ZIndex = 9
	frenzyPrice.Parent = frenzyBtn
	UiTheme.addTextStroke(frenzyPrice, 2)
	local fpCon = Instance.new("UITextSizeConstraint")
	fpCon.MaxTextSize = 16
	fpCon.MinTextSize = 10
	fpCon.Parent = frenzyPrice

	-- FrenzyBtn.Activated is connected to the confirm modal after it is built
	-- (Fix Pass 4 row 17/18) further below.

	------------------------------------------------------------------------
	-- SLIDE-OVER MODAL DRAWER (Shop, Contracts/CotD, Condemn, Races, Spectate)
	-- v2.3 Rows 11, 12, 13, 22, 76-100: tap-outside close, spring anim, 3D previews
	------------------------------------------------------------------------
	drawerBackdrop = Instance.new("Frame")
	drawerBackdrop.Name = "HubDrawerBackdrop"
	drawerBackdrop.Size = UDim2.fromScale(1, 1)
	drawerBackdrop.BackgroundColor3 = C.BG_DARK
	drawerBackdrop.BackgroundTransparency = 0.40
	drawerBackdrop.Visible = false
	drawerBackdrop.ZIndex = 16
	drawerBackdrop.Parent = root

	-- Tap outside modal backdrop to close (Row 99)
	local backdropCloseBtn = Instance.new("TextButton")
	backdropCloseBtn.Name = "BackdropDismiss"
	backdropCloseBtn.Size = UDim2.fromScale(1, 1)
	backdropCloseBtn.BackgroundTransparency = 1
	backdropCloseBtn.Text = ""
	backdropCloseBtn.ZIndex = 16
	backdropCloseBtn.Parent = drawerBackdrop
	backdropCloseBtn.Activated:Connect(closeDrawer)

	local drawerCard = Instance.new("Frame")
	drawerCard.Name = "HubDrawerCard"
	drawerCard.Size = UDim2.fromScale(0.78, 0.80)
	drawerCard.AnchorPoint = Vector2.new(0.5, 0.5)
	drawerCard.Position = UDim2.new(0.5, 0, 0.5, math.floor(topInset * 0.35))
	drawerCard.BackgroundColor3 = C.PANEL_NAVY
	drawerCard.ZIndex = 17
	drawerCard.Parent = drawerBackdrop
	UiTheme.styleCard(drawerCard, C.CYAN, 16, 2.5)
	local dcScale = Instance.new("UIScale")
	dcScale.Parent = drawerCard
	drawerCardScale = dcScale

	local dConstraint = Instance.new("UISizeConstraint")
	dConstraint.MaxSize = Vector2.new(740, 500)
	dConstraint.MinSize = Vector2.new(340, 260)
	dConstraint.Parent = drawerCard

	drawerTitle = Instance.new("TextLabel")
	drawerTitle.Size = UDim2.new(1, -110, 0, 42)
	drawerTitle.Position = UDim2.fromOffset(16, 10)
	drawerTitle.BackgroundTransparency = 1
	drawerTitle.Font = UiTheme.FONT_ARCADE
	drawerTitle.Text = "HUB"
	drawerTitle.TextColor3 = C.GOLD
	drawerTitle.TextSize = 20
	drawerTitle.TextScaled = true
	drawerTitle.TextXAlignment = Enum.TextXAlignment.Left
	drawerTitle.ZIndex = 18
	drawerTitle.Parent = drawerCard
	UiTheme.addTextStroke(drawerTitle, 2)

	-- Row 93: ROTATES pill sits NEXT TO the shortened title (never under
	-- the red CLOSE button). Visible only for the Cosmetic Shop drawer.
	local rotatesPill = Instance.new("TextLabel")
	rotatesPill.Name = "ShopRotatesPill"
	rotatesPill.Size = UDim2.new(0.28, 0, 0, 24)
	rotatesPill.Position = UDim2.new(0.42, 4, 0, 12)
	rotatesPill.BackgroundColor3 = C.CARD_DARK
	rotatesPill.Font = UiTheme.FONT_DISPLAY
	rotatesPill.Text = "ROTATES: 00:00:00"
	rotatesPill.TextColor3 = C.GOLD
	rotatesPill.TextSize = 12
	rotatesPill.TextScaled = true
	rotatesPill.Visible = false
	rotatesPill.ZIndex = 18
	rotatesPill.Parent = drawerCard
	UiTheme.addCorner(rotatesPill, UiLayout.SMALL_CORNER_RADIUS)
	UiTheme.addStroke(rotatesPill, C.GOLD, UiLayout.BUTTON_STROKE_THICKNESS)
	local rotatesConstraint = Instance.new("UITextSizeConstraint")
	rotatesConstraint.MinTextSize = 8
	rotatesConstraint.MaxTextSize = UiLayout.SHOP_TAB_MAX_TEXT_SIZE
	rotatesConstraint.Parent = rotatesPill

	closeDrawerBtn = Instance.new("TextButton")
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
	UiTheme.addPadding(drawerBody, 4, 6, 28, 6)

	-- HOTFIX 2026-12-10: apply the authoritative chrome layout now that
	-- every chrome element exists, and keep it applied across viewport
	-- changes (rotation, window resizes).
	layoutChrome()
	local cam0 = workspace.CurrentCamera
	if cam0 ~= nil then
		cam0:GetPropertyChangedSignal("ViewportSize"):Connect(layoutChrome)
	end

	-- Shared ticker slot (compact landscape): alternate the update
	-- countdown and the session goal in the one slot every 4 seconds.
	task.spawn(function()
		while root.Parent ~= nil do
			if tickerSharedNow then
				local showCountdown = math.floor(os.clock() / 4) % 2 == 0
				updateCountdownLbl.Visible = showCountdown
				sessionGoalLbl.Visible = not showCountdown and sessionGoalLbl.Text ~= ""
			end
			task.wait(0.5)
		end
	end)

	-- FP4 rows 191-193: animate every registered preview target (spinning
	-- row thumbnails, banking trail loops, looping shatter demos) while the
	-- drawer is open, plus drag-to-spin (row 192).
	RunService.RenderStepped:Connect(function(dt: number)
		-- FP5 item 272: shop previews only step while the drawer is open.
		if not MobilePerf.viewportSpinActive(drawerBackdrop.Visible) then
			return
		end
		-- FP5 item 198: step previews at a capped 30Hz with a hard active
		-- target budget (oldest thumbnails drop first), keeping every
		-- ViewportFrame in the smooth 30-60 FPS band on low-end phones.
		previewStepAcc += dt
		if not CosmeticShop.previewStepDue(previewStepAcc) then
			return
		end
		dt = previewStepAcc
		previewStepAcc = 0
		while CosmeticShop.previewTargetOverflow(#previewTargets) > 0 do
			table.remove(previewTargets, 1)
		end
		-- FP5 item 188: sweep each Rarity Shine strip across its card.
		for shineIdx = #rarityShineFrames, 1, -1 do
			local shine = rarityShineFrames[shineIdx]
			if shine.frame.Parent == nil then
				table.remove(rarityShineFrames, shineIdx)
			else
				local shinePhase = ((os.clock() + shine.delaySeconds) / shine.sweepSeconds) % 1
				shine.frame.Position = UDim2.fromScale(-0.18 + shinePhase * 1.3, -0.05)
			end
		end
		for i = #previewTargets, 1, -1 do
			local target = previewTargets[i]
			local model = target.model
			local targetRoot = target.root
			if model == nil or targetRoot == nil then
				table.remove(previewTargets, i)
				continue
			end
			if model.Parent == nil then
				table.remove(previewTargets, i)
				continue
			end
			local mdl = model :: Model
			local rt = targetRoot :: Part
			if target.kind == "trail_loop" then
				target.t += dt
				local a = target.t * (math.pi * 2 / 3.0) + target.phase
				local pos = Vector3.new(
					math.cos(a) * 3.5,
					1.4 + math.sin(target.t * 2.1 + target.phase) * 0.7,
					math.sin(a) * 3.5
				)
				local yaw = math.atan2(math.sin(a), -math.cos(a))
				RocketVisuals.pivotModularChassis(
					mdl,
					rt,
					CFrame.new(pos) * CFrame.Angles(math.rad(-6), yaw, math.rad(-26))
				)
			elseif target.kind == "shatter_loop" then
				target.t += dt
				target.angle += dt * 0.5
				RocketVisuals.pivotModularChassis(
					mdl,
					rt,
					CFrame.Angles(0, target.angle, 0) * CFrame.Angles(math.rad(90), 0, 0)
				)
				local phase01 = (target.t % 1.5) / 1.5
				local grow = math.min(1, phase01 * 3)
				local scale = 0.5 + grow * 0.9
				if target.burstParts ~= nil and target.burstDirs ~= nil then
					for idx, part in target.burstParts do
						local dir = target.burstDirs[idx]
						part.CFrame = CFrame.new(dir * (2.1 * scale) + Vector3.new(0, 0, -2))
							* CFrame.Angles(0, 0, math.atan2(dir.Y, dir.X))
						part.Transparency = phase01 * 0.55
					end
				end
				if target.burstGui ~= nil then
					target.burstGui.Size = UDim2.fromScale(9 * scale, 3.6 * scale)
				end
			else
				if target ~= previewDragTarget then
					target.angle += dt * 0.9
				end
				previewAngleByKey[target.key] = target.angle
				RocketVisuals.pivotModularChassis(
					mdl,
					rt,
					CFrame.Angles(0, target.angle, 0) * CFrame.Angles(math.rad(90), 0, 0)
				)
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if previewDragTarget == nil then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseMovement
		then
			local tgt = previewDragTarget :: PreviewTarget
			tgt.angle += (input.Position.X - lastPreviewDragX) * 0.02
			lastPreviewDragX = input.Position.X
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			previewDragTarget = nil
		end
	end)

	local lastState: { [string]: any } = {}

	-- FP5 item 122: Loaner Core picker (Daily Course + equalized Races).
	-- Pick which of the 4 Specialization Cores the maxed loaner flies,
	-- right before launching; defaults to the active Garage Core.
	local selectedLoanerCore = ""
	local loanerCoreButtons: { [string]: TextButton } = {}
	local function refreshLoanerCorePicker()
		for id2, btn in loanerCoreButtons do
			btn.BackgroundColor3 = if id2 == selectedLoanerCore then C.GOLD else C.CARD_ROW
			btn.TextColor3 = if id2 == selectedLoanerCore then C.BG_DARK else C.TEXT_WHITE
		end
	end
	local function buildLoanerCorePicker(pickerParent: Instance, layoutOrder: number)
		if selectedLoanerCore == "" and type(lastState.profile) == "table" then
			local prof = lastState.profile
			if type(prof.ActiveSpecialization) == "string" then
				selectedLoanerCore = prof.ActiveSpecialization :: string
			end
		end
		table.clear(loanerCoreButtons)
		local frame = Instance.new("Frame")
		frame.Name = "LoanerCorePicker"
		frame.LayoutOrder = layoutOrder
		frame.Size = UDim2.new(1, 0, 0, 52)
		frame.BackgroundTransparency = 1
		frame.ZIndex = 19
		frame.Parent = pickerParent
		local title = Instance.new("TextLabel")
		title.Name = "LoanerCoreTitle"
		title.Size = UDim2.new(1, 0, 0, 16)
		title.BackgroundTransparency = 1
		title.Font = UiTheme.FONT_BOLD
		title.Text = "LOANER CORE (maxed rocket, your Core):"
		title.TextColor3 = C.TEXT_MUTED
		title.TextSize = 11
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.ZIndex = 20
		title.Parent = frame
		local btnRow = Instance.new("Frame")
		btnRow.Name = "LoanerCoreButtons"
		btnRow.Size = UDim2.new(1, 0, 0, 32)
		btnRow.Position = UDim2.fromOffset(0, 18)
		btnRow.BackgroundTransparency = 1
		btnRow.ZIndex = 20
		btnRow.Parent = frame
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(0.24, 0, 0, 32)
		grid.CellPadding = UDim2.fromOffset(5, 0)
		grid.Parent = btnRow
		for _, def in balance.SPECIALIZATIONS do
			local btn = Instance.new("TextButton")
			btn.Name = "LoanerCore_" .. def.id
			btn.Font = UiTheme.FONT_BOLD
			btn.Text = string.upper(def.build)
			btn.TextColor3 = C.TEXT_WHITE
			btn.TextSize = 10
			btn.TextTruncate = Enum.TextTruncate.AtEnd
			btn.ZIndex = 21
			btn.Parent = btnRow
			UiTheme.styleButton(btn, C.CARD_ROW, C.GOLD, 6)
			local coreId = def.id
			btn.Activated:Connect(function()
				selectedLoanerCore = if selectedLoanerCore == coreId then "" else coreId
				refreshLoanerCorePicker()
			end)
			loanerCoreButtons[coreId] = btn
		end
		refreshLoanerCorePicker()
	end

	-- Fix Pass 4 rows 17/18/20: Server Frenzy confirmation modal. Explains the
	-- benefit, shows stacking state when already active, and offers gifting.
	local frenzyModal = Instance.new("Frame")
	frenzyModal.Name = "FrenzyConfirmModal"
	frenzyModal.Size = UDim2.fromOffset(340, 278) -- FP5 item 208: room for THANK button
	frenzyModal.AnchorPoint = Vector2.new(0.5, 0.5)
	frenzyModal.Position = UDim2.new(0.5, 0, 0.5, math.floor(topInset * 0.3))
	frenzyModal.BackgroundColor3 = C.PANEL_NAVY
	frenzyModal.Visible = false
	frenzyModal.ZIndex = 30
	frenzyModal.Parent = root
	UiTheme.styleCard(frenzyModal, C.ROBUX, 16, 2.5)

	local frenzyModalTitle = Instance.new("TextLabel")
	frenzyModalTitle.Size = UDim2.new(1, -24, 0, 28)
	frenzyModalTitle.Position = UDim2.fromOffset(12, 10)
	frenzyModalTitle.BackgroundTransparency = 1
	frenzyModalTitle.Font = UiTheme.FONT_ARCADE
	frenzyModalTitle.Text = "2x SERVER FRENZY"
	frenzyModalTitle.TextColor3 = C.GOLD
	frenzyModalTitle.TextSize = 20
	frenzyModalTitle.TextScaled = true
	frenzyModalTitle.ZIndex = 31
	frenzyModalTitle.Parent = frenzyModal
	UiTheme.addTextStroke(frenzyModalTitle, 2)

	local frenzyModalDesc = Instance.new("TextLabel")
	frenzyModalDesc.Size = UDim2.new(1, -24, 0, 36)
	frenzyModalDesc.Position = UDim2.fromOffset(12, 42)
	frenzyModalDesc.BackgroundTransparency = 1
	frenzyModalDesc.Font = UiTheme.FONT_BOLD
	frenzyModalDesc.Text = CurrencyFormat.frenzyConfirmText()
	frenzyModalDesc.TextColor3 = C.TEXT_WHITE
	frenzyModalDesc.TextSize = 13
	frenzyModalDesc.TextWrapped = true
	frenzyModalDesc.ZIndex = 31
	frenzyModalDesc.Parent = frenzyModal

	local frenzyModalStatus = Instance.new("TextLabel")
	frenzyModalStatus.Size = UDim2.new(1, -24, 0, 20)
	frenzyModalStatus.Position = UDim2.fromOffset(12, 80)
	frenzyModalStatus.BackgroundTransparency = 1
	frenzyModalStatus.Font = UiTheme.FONT_DISPLAY
	frenzyModalStatus.Text = ""
	frenzyModalStatus.TextColor3 = C.CYAN
	frenzyModalStatus.TextSize = 12
	frenzyModalStatus.ZIndex = 31
	frenzyModalStatus.Parent = frenzyModal

	local frenzyConfirmBtn = Instance.new("TextButton")
	frenzyConfirmBtn.Name = "ConfirmFrenzyButton"
	frenzyConfirmBtn.Size = UDim2.new(1, -24, 0, 44)
	frenzyConfirmBtn.Position = UDim2.fromOffset(12, 106)
	frenzyConfirmBtn.Font = UiTheme.FONT_DISPLAY
	frenzyConfirmBtn.Text = "ACTIVATE"
	frenzyConfirmBtn.TextColor3 = C.TEXT_WHITE
	frenzyConfirmBtn.TextSize = 15
	frenzyConfirmBtn.ZIndex = 31
	frenzyConfirmBtn.Parent = frenzyModal
	UiTheme.styleRobuxButton(frenzyConfirmBtn, 12)
	UiTheme.addTextStroke(frenzyConfirmBtn, 2)
	frenzyConfirmBtn.Activated:Connect(function()
		frenzyModal.Visible = false
		UiTheme.promptMonetizationItem("prod_server_frenzy", callbacks.onNotice, frenzyConfirmBtn)
	end)

	local frenzyGiftBtn = Instance.new("TextButton")
	frenzyGiftBtn.Name = "GiftFrenzyButton"
	frenzyGiftBtn.Size = UDim2.new(0.48, -18, 0, 36)
	frenzyGiftBtn.Position = UDim2.fromOffset(12, 158)
	frenzyGiftBtn.Font = UiTheme.FONT_DISPLAY
	frenzyGiftBtn.Text = "GIFT TO FRIEND"
	frenzyGiftBtn.TextColor3 = C.TEXT_WHITE
	frenzyGiftBtn.TextSize = 12
	frenzyGiftBtn.ZIndex = 31
	frenzyGiftBtn.Parent = frenzyModal
	UiTheme.styleButton(frenzyGiftBtn, C.CYAN_DARK, C.CYAN, 10)
	frenzyGiftBtn.Activated:Connect(function()
		frenzyModal.Visible = false
		pendingGiftItemId = "prod_server_frenzy"
		openDrawer("gift")
	end)

	local frenzyCancelBtn = Instance.new("TextButton")
	frenzyCancelBtn.Name = "CancelFrenzyButton"
	frenzyCancelBtn.Size = UDim2.new(0.48, -18, 0, 36)
	frenzyCancelBtn.Position = UDim2.new(0.52, 6, 0, 158)
	frenzyCancelBtn.Font = UiTheme.FONT_DISPLAY
	frenzyCancelBtn.Text = "NOT NOW"
	frenzyCancelBtn.TextColor3 = C.TEXT_WHITE
	frenzyCancelBtn.TextSize = 12
	frenzyCancelBtn.ZIndex = 31
	frenzyCancelBtn.Parent = frenzyModal
	UiTheme.styleButton(frenzyCancelBtn, C.CARD_ROW, C.BORDER_SUBTLE, 10)
	frenzyCancelBtn.Activated:Connect(function()
		frenzyModal.Visible = false
	end)

	-- FP5 item 208: THANK @Buyer! — fires confetti for the buyer and a
	-- +10 RBL social pop on their balance (server-enforced, once each).
	local frenzyThankBtn = Instance.new("TextButton")
	frenzyThankBtn.Name = "ThankFrenzyButton"
	frenzyThankBtn.Size = UDim2.new(1, -24, 0, 36)
	frenzyThankBtn.Position = UDim2.fromOffset(12, 202)
	frenzyThankBtn.Font = UiTheme.FONT_DISPLAY
	frenzyThankBtn.Text = "THANK @Player!"
	frenzyThankBtn.TextColor3 = C.TEXT_WHITE
	frenzyThankBtn.TextSize = 13
	frenzyThankBtn.Visible = false
	frenzyThankBtn.ZIndex = 31
	frenzyThankBtn.Parent = frenzyModal
	UiTheme.styleButton(frenzyThankBtn, C.ORANGE, Color3.fromRGB(255, 224, 180), 10)
	UiTheme.addTextStroke(frenzyThankBtn, 2)
	frenzyThankBtn.Activated:Connect(function()
		if callbacks.onThankFrenzy ~= nil then
			callbacks.onThankFrenzy()
		end
	end)

	frenzyBtn.Activated:Connect(function()
		local price = UiTheme.getDisplayPriceRobux("prod_server_frenzy")
		local untilT = if type(lastState.frenzyActiveUntil) == "number"
			then lastState.frenzyActiveUntil
			else 0
		local state = CurrencyFormat.frenzyButtonState(untilT, os.time(), price)
		local hubCount = if type(lastState.hubPlayers) == "table"
			then #(lastState.hubPlayers :: { any })
			else 0
		local extension = CurrencyFormat.frenzyExtensionPrompt(untilT, os.time(), hubCount, price)
		if state.active then
			frenzyModalStatus.Text = string.format(
				"ACTIVE NOW — %dm left. Buying again adds +15 minutes!",
				state.minutesLeft
			)
			frenzyConfirmBtn.Text = "ADD +15 MIN — " .. UiTheme.formatRobux(price)
		else
			frenzyModalStatus.Text = "Not active yet — be the spark for the whole server!"
			frenzyConfirmBtn.Text = "ACTIVATE 15 MIN — " .. UiTheme.formatRobux(price)
		end
		-- FP5 item 220: extension prompt with 60s left on a hyped hub.
		if extension.show then
			frenzyModalStatus.Text = string.format(
				"Only %ds of Frenzy left — extend it for everyone!",
				extension.secondsLeft
			)
			frenzyConfirmBtn.Text = extension.subtitle:upper()
		end
		-- FP5 item 208: thank button only when someone else bought it.
		local buyerId = if type(lastState.frenzyActivatedByUserId) == "number"
			then lastState.frenzyActivatedByUserId
			else nil
		local buyerName = if type(lastState.frenzyActivatedByName) == "string"
			then lastState.frenzyActivatedByName :: string
			else ""
		local ownId = if type(lastState.userId) == "number" then lastState.userId else 0
		frenzyThankBtn.Visible = state.active and buyerId ~= nil and buyerId ~= ownId
		if frenzyThankBtn.Visible then
			frenzyThankBtn.Text = CurrencyFormat.frenzyThankLabel(buyerName)
		end
		UiTheme.hideJumpButtonAlways()
		frenzyModal.Visible = true
	end)

	-- FP4 row 199: rarity from CosmeticShop (explicit tier wins, price bands
	-- are the fallback). Returns label, border color, stroke thickness.
	local function getRarityMeta(item: { [string]: any }): (string, Color3, number)
		local rarityId = tostring(item.rarity or "")
		local def = CosmeticShop.RARITIES[rarityId]
		if def ~= nil then
			return def.label,
				Color3.fromRGB(def.rgb[1], def.rgb[2], def.rgb[3]),
				def.strokeThickness
		end
		local price = math.floor((item.priceRobux :: number?) or 49)
		if price >= 200 then
			local d = CosmeticShop.RARITIES.legendary
			return d.label, Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]), d.strokeThickness
		elseif price >= 100 then
			local d = CosmeticShop.RARITIES.epic
			return d.label, Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]), d.strokeThickness
		end
		local d = CosmeticShop.RARITIES.rare
		return d.label, Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]), d.strokeThickness
	end

	-- FP4 rows 191-193: one builder for every shop thumbnail and the big
	-- 3D LIVE PREVIEW. Camera distance is solved from CosmeticShop (whole
	-- rocket fits), studio 3-point lights gleam, skins turntable-spin,
	-- trails bank a looping ribbon demo, and shatter FX replay their
	-- 1.5s comic burst loop. Dragging any preview spins it (row 192).
	local function buildCosmeticViewport(
		parentFrame: Instance,
		slotKey: string,
		cosmeticId: string,
		borderCol: Color3,
		sizeUDim: UDim2,
		posUDim: UDim2,
		trackSpin: boolean?
	): ViewportFrame
		local vp = Instance.new("ViewportFrame")
		vp.Name = "Cosmetic3DViewport"
		vp.Size = sizeUDim
		vp.Position = posUDim
		vp.BackgroundColor3 = Color3.fromRGB(16, 26, 46)
		vp.Ambient = Color3.fromRGB(190, 208, 232)
		vp.LightColor = Color3.fromRGB(255, 248, 232)
		vp.ZIndex = 20
		vp.Parent = parentFrame
		UiTheme.addCorner(vp, 10)
		UiTheme.addStroke(vp, borderCol, 1.5)

		local world = Instance.new("WorldModel")
		world.Parent = vp
		local camSpec = CosmeticShop.previewCamera()
		local cam = Instance.new("Camera")
		cam.FieldOfView = camSpec.fov
		cam.CFrame = CFrame.lookAt(
			Vector3.new(0, camSpec.camY, camSpec.distance),
			Vector3.new(0, camSpec.lookY, 0)
		)
		cam.Parent = vp
		vp.CurrentCamera = cam

		-- Row 192: studio 3-point lighting rig (bulb + PointLight each).
		for _, light in CosmeticShop.PREVIEW_STUDIO_LIGHTS do
			local host = Instance.new("Part")
			host.Name = light.name .. "Host"
			host.Anchored = true
			host.CanCollide = false
			host.CanQuery = false
			host.CanTouch = false
			host.Shape = Enum.PartType.Ball
			host.Size = Vector3.new(0.3, 0.3, 0.3)
			host.CFrame = CFrame.new(light.x, light.y, light.z)
			host.Color = Color3.fromRGB(light.r, light.g, light.b)
			host.Material = Enum.Material.Neon
			host.Transparency = 0.35
			host.Parent = world
			local pl = Instance.new("PointLight")
			pl.Name = light.name
			pl.Color = Color3.fromRGB(light.r, light.g, light.b)
			pl.Brightness = light.brightness
			pl.Range = light.rangeStuds
			pl.Parent = host
		end

		local anim = CosmeticShop.previewAnimation(slotKey, cosmeticId)
		local angleKey = slotKey .. ":" .. cosmeticId
		local target: PreviewTarget = {
			kind = anim.kind,
			key = angleKey,
			angle = previewAngleByKey[angleKey] or math.rad(35),
			t = 0,
			phase = (#previewTargets % 7) * 0.9,
		}
		-- FP5 item 190: previews ride the player CURRENT morphed build
		-- (their live TrackLevels + Condemn tier), so a skin preview shows
		-- exactly how it sits with their thrusters, armor and fins.
		local previewLevels = TrackSystem.getPresetBuild("median")
		local previewCondemn = 0
		local previewDecal = ""
		if type(lastState.profile) == "table" then
			if type(lastState.profile.TrackLevels) == "table" then
				previewLevels = lastState.profile.TrackLevels
			end
			if type(lastState.profile.CondemnLevel) == "number" then
				previewCondemn = math.floor(lastState.profile.CondemnLevel)
			end
			if type(lastState.profile.EquippedDecal) == "string" then
				previewDecal = lastState.profile.EquippedDecal
			end
		end
		if slotKey == "decal" then
			previewDecal = cosmeticId
		end
		local morph = TrackSystem.computeMorph(previewLevels, previewCondemn)
		local profileSkin = ""
		if
			type(lastState.profile) == "table"
			and type(lastState.profile.EquippedSkin) == "string"
		then
			profileSkin = lastState.profile.EquippedSkin
		end

		if slotKey == "trail" then
			local m, r = RocketVisuals.buildModularChassis(
				world,
				morph,
				profileSkin,
				previewCondemn,
				previewDecal
			)
			-- Streaming ribbon (attachments ride the root part).
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(-3.2, -0.3, 0)
			a0.Parent = r
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(-3.2, 0.3, 0)
			a1.Parent = r
			local tr = Instance.new("Trail")
			tr.Attachment0 = a0
			tr.Attachment1 = a1
			local tv = CosmeticShop.trailVisual(cosmeticId)
			if tv ~= nil then
				local keys: { ColorSequenceKeypoint } = {}
				local n = #tv.colorsRgb
				for i, rgb in tv.colorsRgb do
					table.insert(
						keys,
						ColorSequenceKeypoint.new(
							if n > 1 then (i - 1) / (n - 1) else 0,
							Color3.fromRGB(rgb[1], rgb[2], rgb[3])
						)
					)
				end
				tr.Color = ColorSequence.new(keys)
				tr.Lifetime = tv.ribbonLifetimeSeconds
			else
				tr.Color = ColorSequence.new(Color3.fromRGB(255, 170, 60))
				tr.Lifetime = 0.42
			end
			tr.LightEmission = 0.7
			tr.Parent = r
			-- Mini starfield backdrop so the banking loop reads as flight.
			for i = 1, 8 do
				local star = Instance.new("Part")
				star.Name = "PreviewStar"
				star.Anchored = true
				star.CanCollide = false
				star.CanQuery = false
				star.CanTouch = false
				star.Shape = Enum.PartType.Ball
				local sa = i * 2.4
				local sr = 6 + (i % 3)
				star.Size = Vector3.new(0.22, 0.22, 0.22)
				star.CFrame =
					CFrame.new(math.cos(sa) * sr, ((i % 4) - 1.5) * 1.6, math.sin(sa) * sr)
				star.Color = if i % 2 == 0
					then Color3.fromRGB(160, 240, 255)
					else Color3.fromRGB(255, 240, 180)
				star.Material = Enum.Material.Neon
				star.Parent = world
			end
			target.model = m
			target.root = r
		elseif slotKey == "shatter_fx" then
			local m, r = RocketVisuals.buildModularChassis(
				world,
				morph,
				profileSkin,
				previewCondemn,
				previewDecal
			)
			RocketVisuals.pivotModularChassis(
				m,
				r,
				CFrame.Angles(0, target.angle, 0) * CFrame.Angles(math.rad(90), 0, 0)
			)
			local sv = CosmeticShop.shatterVisual(cosmeticId)
			local accent = Color3.fromRGB(sv.accentRgb[1], sv.accentRgb[2], sv.accentRgb[3])
			local burstParts: { Part } = {}
			local burstDirs: { Vector3 } = {}
			for i = 1, 8 do
				local wedge = Instance.new("Part")
				wedge.Name = "ShatterWedge"
				wedge.Anchored = true
				wedge.CanCollide = false
				wedge.CanQuery = false
				wedge.CanTouch = false
				wedge.Size = Vector3.new(1.7, 0.34, 0.34)
				wedge.Color = accent
				wedge.Material = Enum.Material.Neon
				wedge.Parent = world
				local ang = (i - 1) * (math.pi / 4)
				table.insert(burstParts, wedge)
				table.insert(burstDirs, Vector3.new(math.cos(ang), math.sin(ang), 0))
			end
			local host = Instance.new("Part")
			host.Name = "ShatterBurstHost"
			host.Anchored = true
			host.CanCollide = false
			host.CanQuery = false
			host.CanTouch = false
			host.Size = Vector3.new(1, 1, 1)
			host.CFrame = CFrame.new(0, 0, -2)
			host.Transparency = 1
			host.Parent = world
			local bb = Instance.new("BillboardGui")
			bb.Name = "ShatterBurstWord"
			bb.Size = UDim2.fromScale(9, 3.6)
			bb.Parent = host
			local word = Instance.new("TextLabel")
			word.Size = UDim2.fromScale(1, 1)
			word.BackgroundTransparency = 1
			word.Font = Enum.Font.LuckiestGuy
			word.Text = sv.word
			word.TextColor3 = Color3.fromRGB(sv.textRgb[1], sv.textRgb[2], sv.textRgb[3])
			word.TextStrokeColor3 = Color3.fromRGB(14, 16, 26)
			word.TextStrokeTransparency = 0.1
			word.TextScaled = true
			word.Parent = bb
			target.model = m
			target.root = r
			target.burstParts = burstParts
			target.burstDirs = burstDirs
			target.burstGui = bb
		elseif slotKey == "audio_fx" then
			local m, r = RocketVisuals.buildModularChassis(
				world,
				morph,
				profileSkin,
				previewCondemn,
				previewDecal
			)
			-- Speaker horn cone beside the spinning rocket.
			local cone = Instance.new("Part")
			cone.Name = "HornCone"
			cone.Anchored = true
			cone.CanCollide = false
			cone.CanQuery = false
			cone.CanTouch = false
			cone.Shape = Enum.PartType.Cylinder
			cone.Size = Vector3.new(1.1, 2.6, 2.6)
			cone.CFrame = CFrame.new(3.4, -1.6, 0.5) * CFrame.Angles(0, math.rad(90), 0)
			cone.Color = C.CYAN
			cone.Material = Enum.Material.Metal
			cone.Parent = world
			target.model = m
			target.root = r
		else
			local m, r = RocketVisuals.buildModularChassis(
				world,
				morph,
				cosmeticId,
				previewCondemn,
				previewDecal
			)
			target.model = m
			target.root = r
		end

		if
			target.model ~= nil
			and target.root ~= nil
			and (target.kind == "spin" or target.kind == "audio_play")
		then
			RocketVisuals.pivotModularChassis(
				target.model :: Model,
				target.root :: Part,
				CFrame.Angles(0, target.angle, 0) * CFrame.Angles(math.rad(90), 0, 0)
			)
		end

		-- Row 192: drag anywhere on the preview to spin it.
		vp.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				previewDragTarget = target
				lastPreviewDragX = input.Position.X
			end
		end)

		if trackSpin == true then
			local hint = Instance.new("TextLabel")
			hint.Name = "DragSpinHint"
			hint.Size = UDim2.fromOffset(120, 16)
			hint.AnchorPoint = Vector2.new(1, 1)
			hint.Position = UDim2.new(1, -6, 1, -6)
			hint.BackgroundTransparency = 1
			hint.Font = UiTheme.FONT_BOLD
			hint.Text = "Drag to spin"
			hint.TextColor3 = C.TEXT_MUTED
			hint.TextSize = 10
			hint.TextXAlignment = Enum.TextXAlignment.Right
			hint.ZIndex = 21
			hint.Parent = vp
		end

		table.insert(previewTargets, target)
		return vp
	end

	refreshDrawerContent = function()
		table.clear(previewTargets)
		table.clear(rarityShineFrames)
		previewDragTarget = nil
		-- Row 93: shop header is the short title + its own ROTATES pill;
		-- other drawers keep the wide title and hide the pill.
		local isShopDrawer = activeDrawerName == "shop"
		rotatesPill.Visible = isShopDrawer
		drawerTitle.Size = if isShopDrawer
			then UDim2.new(0.42, 0, 0, 42)
			else UDim2.new(1, -110, 0, 42)
		if isShopDrawer then
			local rem = 86400 - (os.time() % 86400)
			rotatesPill.Text = UiLayout.rotatesPillText(
				math.floor(rem / 3600),
				math.floor((rem % 3600) / 60),
				rem % 60
			)
		end
		for _, child in drawerBody:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local profile = if type(lastState.profile) == "table" then lastState.profile else {}

		if activeDrawerName == "contracts" then
			-- FP4 rows 204-207/209: Contracts modal with sub-tabs. Daily Course
			-- moved to its OWN dedicated drawer (row 207); Badges live in the
			-- second sub-tab (row 209).
			drawerTitle.Text = "DEMOLITION CONTRACTS"

			local subTabBar = Instance.new("Frame")
			subTabBar.Name = "ContractsSubTabs"
			subTabBar.LayoutOrder = 1
			subTabBar.Size = UDim2.new(1, 0, 0, 36)
			subTabBar.BackgroundTransparency = 1
			subTabBar.ZIndex = 19
			subTabBar.Parent = drawerBody
			local stLayout = Instance.new("UIListLayout")
			stLayout.FillDirection = Enum.FillDirection.Horizontal
			stLayout.Padding = UDim.new(0, 6)
			stLayout.Parent = subTabBar
			for _, tDef in
				{
					{ id = "contracts", label = "CONTRACTS" },
					{ id = "badges", label = "BADGES" },
					{ id = "records", label = "RECORDS" },
				}
			do
				local tBtn = Instance.new("TextButton")
				tBtn.Name = "ContractsSubTab_" .. tDef.id
				tBtn.Size = UDim2.fromScale(0.325, 1)
				tBtn.Font = UiTheme.FONT_DISPLAY
				tBtn.Text = tDef.label
				tBtn.TextColor3 = C.TEXT_WHITE
				tBtn.TextSize = 13
				tBtn.ZIndex = 20
				tBtn.Parent = subTabBar
				UiTheme.styleButton(
					tBtn,
					if contractsTab == tDef.id then C.CYAN_DARK else C.CARD_ROW,
					if contractsTab == tDef.id then C.GOLD else C.BORDER_SUBTLE,
					8
				)
				local capTab = tDef.id
				tBtn.Activated:Connect(function()
					contractsTab = capTab
					refreshDrawerContent()
				end)
			end

			if contractsTab == "records" then
				-- FP5 item 240: Personal Records tab (per-theme bests, biggest
				-- single hit, longest 5x Chain, fastest 1,000m split).
				local recCard = Instance.new("Frame")
				recCard.Name = "PersonalRecordsCard"
				recCard.LayoutOrder = 2
				recCard.Size = UDim2.new(1, 0, 0, 190)
				recCard.BackgroundColor3 = C.CARD_DARK
				recCard.ZIndex = 19
				recCard.Parent = drawerBody
				UiTheme.styleCard(recCard, C.GOLD, 10, 1.5)
				local recLbl = Instance.new("TextLabel")
				recLbl.Size = UDim2.new(1, -20, 1, -16)
				recLbl.Position = UDim2.fromOffset(10, 8)
				recLbl.BackgroundTransparency = 1
				recLbl.Font = UiTheme.FONT_BOLD
				recLbl.Text = Retention.personalRecordsText(profile)
				recLbl.TextColor3 = C.TEXT_WHITE
				recLbl.TextSize = 13
				recLbl.TextXAlignment = Enum.TextXAlignment.Left
				recLbl.TextYAlignment = Enum.TextYAlignment.Top
				recLbl.ZIndex = 20
				recLbl.Parent = recCard
			elseif contractsTab == "badges" then
				-- FP4 row 209: Badges / Achievements with live progress bars.
				for idx, badge in CosmeticShop.badgeProgress(profile) do
					local row = Instance.new("Frame")
					row.Name = "BadgeRow_" .. badge.id
					row.LayoutOrder = idx + 1
					row.Size = UDim2.new(1, 0, 0, 58)
					row.BackgroundColor3 = C.CARD_DARK
					row.ZIndex = 19
					row.Parent = drawerBody
					UiTheme.styleCard(
						row,
						if badge.unlocked then C.GOLD else C.BORDER_SUBTLE,
						10,
						if badge.unlocked then 2 else 1.5
					)
					local bTitle = Instance.new("TextLabel")
					bTitle.Size = UDim2.new(0.62, -10, 0, 22)
					bTitle.Position = UDim2.fromOffset(12, 7)
					bTitle.BackgroundTransparency = 1
					bTitle.Font = UiTheme.FONT_DISPLAY
					bTitle.Text = string.upper(badge.label)
					bTitle.TextColor3 = if badge.unlocked then C.GOLD else C.TEXT_WHITE
					bTitle.TextSize = 14
					bTitle.TextXAlignment = Enum.TextXAlignment.Left
					bTitle.ZIndex = 20
					bTitle.Parent = row
					local bState = Instance.new("TextLabel")
					bState.Size = UDim2.new(0.34, -6, 0, 22)
					bState.Position = UDim2.new(0.64, 0, 0, 7)
					bState.BackgroundTransparency = 1
					bState.Font = UiTheme.FONT_BOLD
					bState.Text = if badge.unlocked
						then "UNLOCKED"
						else string.format(
							"%s / %s",
							UiTheme.formatNumber(badge.progressValue),
							UiTheme.formatNumber(badge.target)
						)
					bState.TextColor3 = if badge.unlocked then C.GOLD else C.TEXT_MUTED
					bState.TextSize = 12
					bState.TextXAlignment = Enum.TextXAlignment.Right
					bState.ZIndex = 20
					bState.Parent = row
					local bBg = Instance.new("Frame")
					bBg.Size = UDim2.new(1, -24, 0, 10)
					bBg.Position = UDim2.fromOffset(12, 36)
					bBg.BackgroundColor3 = C.BG_DARK
					bBg.ClipsDescendants = true
					bBg.ZIndex = 20
					bBg.Parent = row
					UiTheme.addCorner(bBg, 5)
					local bFill = Instance.new("Frame")
					bFill.Size = UDim2.fromScale(badge.fraction, 1)
					bFill.BackgroundColor3 = if badge.unlocked then C.GOLD else C.GREEN
					bFill.BorderSizePixel = 0
					bFill.ZIndex = 21
					bFill.Parent = bBg
					UiTheme.addCorner(bFill, 5)
				end
			else
				-- FP5 item 228: Weekly Mega-Contract progress card.
				local megaCard = Instance.new("Frame")
				megaCard.Name = "WeeklyMegaCard"
				megaCard.LayoutOrder = 0
				megaCard.Size = UDim2.new(1, 0, 0, 52)
				megaCard.BackgroundColor3 = C.CARD_DARK
				megaCard.ZIndex = 19
				megaCard.Parent = drawerBody
				UiTheme.styleCard(megaCard, C.GOLD, 10, 1.5)
				local megaLbl = Instance.new("TextLabel")
				megaLbl.Size = UDim2.new(1, -20, 1, -8)
				megaLbl.Position = UDim2.fromOffset(10, 4)
				megaLbl.BackgroundTransparency = 1
				megaLbl.Font = UiTheme.FONT_DISPLAY
				megaLbl.Text = Retention.weeklyMegaText(
					profile,
					LiveEvents.weekKeyForDate(os.date("!%Y-%m-%d"))
				)
				megaLbl.TextColor3 = C.TEXT_WHITE
				megaLbl.TextSize = 12
				megaLbl.TextWrapped = true
				megaLbl.ZIndex = 20
				megaLbl.Parent = megaCard
				local active = if type(profile.ActiveContracts) == "table"
					then profile.ActiveContracts
					else {}
				local rerollLeft = CosmeticShop.rerollRemaining(profile, os.date("!%Y-%m-%d"))
				for idx, c in active do
					if type(c) == "table" then
						local metric = tostring(c.metric or "glass_broken")
						local iconKind = if metric == "tankers_destroyed"
							then "fuel"
							elseif
								metric == "cores_destroyed" or metric == "explosives_detonated"
							then "warhead"
							elseif metric == "updrafts_used" then "throttle"
							else "rubble"

						local row = Instance.new("Frame")
						row.LayoutOrder = idx + 1
						row.Size = UDim2.new(1, 0, 0, 74)
						row.BackgroundColor3 = C.CARD_DARK
						row.ZIndex = 19
						row.Parent = drawerBody
						UiTheme.styleCard(row, C.BORDER_SUBTLE, 10, 1.5)

						local icon = UiTheme.createIcon(row, iconKind, 34)
						icon.Position = UDim2.fromOffset(10, 18)

						local title = Instance.new("TextLabel")
						title.Size = UDim2.new(0.56, -10, 0, 22)
						title.Position = UDim2.fromOffset(52, 8)
						title.BackgroundTransparency = 1
						title.Font = UiTheme.FONT_DISPLAY
						title.Text = tostring(c.title or "Contract")
						title.TextColor3 = C.TEXT_WHITE
						title.TextSize = 14
						title.TextTruncate = Enum.TextTruncate.AtEnd
						title.TextXAlignment = Enum.TextXAlignment.Left
						title.ZIndex = 20
						title.Parent = row

						local reward = Instance.new("TextLabel")
						reward.Size = UDim2.new(0.22, -6, 0, 22)
						reward.Position = UDim2.new(0.58, 0, 0, 8)
						reward.BackgroundTransparency = 1
						reward.Font = UiTheme.FONT_DISPLAY
						reward.Text = UiTheme.formatRubbleDelta((c.rewardRubble :: number?) or 0)
						reward.TextColor3 = C.GREEN
						reward.TextSize = 14
						reward.TextXAlignment = Enum.TextXAlignment.Right
						reward.ZIndex = 20
						reward.Parent = row

						-- Row 205: 1 free daily reroll per card, with the
						-- remaining daily budget shown on the button itself.
						local canReroll = rerollLeft > 0
						local rerollBtn = Instance.new("TextButton")
						rerollBtn.Name = "RerollButton_" .. tostring(idx)
						rerollBtn.Size = UDim2.new(0.17, -6, 0, 32)
						rerollBtn.Position = UDim2.new(0.82, 0, 0.5, -16)
						rerollBtn.Font = UiTheme.FONT_DISPLAY
						rerollBtn.Text = if canReroll
							then string.format("REROLL (%d)", rerollLeft)
							else "USED"
						rerollBtn.TextColor3 = if canReroll then C.TEXT_WHITE else C.TEXT_MUTED
						rerollBtn.TextSize = 11
						rerollBtn.Active = canReroll
						rerollBtn.ZIndex = 20
						rerollBtn.Parent = row
						UiTheme.styleButton(
							rerollBtn,
							if canReroll then C.CARD_ROW else C.BG_DARK,
							if canReroll then C.CYAN else C.BORDER_SUBTLE,
							8
						)
						local slotIdx = idx
						rerollBtn.Activated:Connect(function()
							if callbacks.onRerollContract ~= nil then
								callbacks.onRerollContract(slotIdx)
							end
						end)

						-- Row 204: real progress bar for every active contract.
						local prog = math.max(0, (c.progress :: number?) or 0)
						local target = math.max(1, (c.target :: number?) or 1)
						local barBg = Instance.new("Frame")
						barBg.Size = UDim2.new(0.72, -16, 0, 12)
						barBg.Position = UDim2.fromOffset(52, 36)
						barBg.BackgroundColor3 = C.CARD_ROW
						barBg.ClipsDescendants = true
						barBg.ZIndex = 20
						barBg.Parent = row
						UiTheme.addCorner(barBg, 6)

						local fill = Instance.new("Frame")
						fill.Size =
							UDim2.fromScale(CosmeticShop.contractProgressFraction(prog, target), 1)
						fill.BackgroundColor3 = C.GREEN
						fill.BorderSizePixel = 0
						fill.ZIndex = 21
						fill.Parent = barBg
						UiTheme.addCorner(fill, 6)

						local progLbl = Instance.new("TextLabel")
						progLbl.Size = UDim2.new(0.72, -16, 0, 16)
						progLbl.Position = UDim2.fromOffset(52, 52)
						progLbl.BackgroundTransparency = 1
						progLbl.Font = UiTheme.FONT_BOLD
						progLbl.Text = CosmeticShop.contractProgressText(prog, target)
						progLbl.TextColor3 = C.TEXT_MUTED
						progLbl.TextSize = 11
						progLbl.TextXAlignment = Enum.TextXAlignment.Left
						progLbl.ZIndex = 20
						progLbl.Parent = row
					end
				end

				-- Row 206: Contract Streak Crate bar at the bottom, showing
				-- the exact bonus this profile would be paid.
				local streakProg = math.floor((profile.ContractStreakProgress :: number?) or 0)
				local streakGoal = balance.CONTRACT_STREAK.TARGET_COUNT
				local streakBonus = MetaSystem.contractStreakBonusForDisplay(profile)
				local streakCard = Instance.new("Frame")
				streakCard.Name = "ContractStreakBonus"
				streakCard.LayoutOrder = 10
				streakCard.Size = UDim2.new(1, 0, 0, 52)
				streakCard.BackgroundColor3 = Color3.fromRGB(28, 44, 34)
				streakCard.ZIndex = 19
				streakCard.Parent = drawerBody
				UiTheme.styleCard(streakCard, C.GREEN, 10, 1.5)

				local stLbl = Instance.new("TextLabel")
				stLbl.Size = UDim2.new(1, -20, 0, 20)
				stLbl.Position = UDim2.fromOffset(10, 6)
				stLbl.BackgroundTransparency = 1
				stLbl.Font = UiTheme.FONT_DISPLAY
				stLbl.Text = string.format(
					"CONTRACT STREAK CRATE (%d / %d) - BONUS %s!",
					streakProg,
					streakGoal,
					UiTheme.formatRubbleDelta(streakBonus)
				)
				stLbl.TextColor3 = C.GOLD
				stLbl.TextSize = 13
				stLbl.TextXAlignment = Enum.TextXAlignment.Left
				stLbl.ZIndex = 20
				stLbl.Parent = streakCard

				local stBg = Instance.new("Frame")
				stBg.Size = UDim2.new(1, -20, 0, 10)
				stBg.Position = UDim2.fromOffset(10, 32)
				stBg.BackgroundColor3 = C.BG_DARK
				stBg.ClipsDescendants = true
				stBg.ZIndex = 20
				stBg.Parent = streakCard
				UiTheme.addCorner(stBg, 5)
				local stFill = Instance.new("Frame")
				stFill.Size = UDim2.fromScale(CosmeticShop.contractStreakFraction(streakProg), 1)
				stFill.BackgroundColor3 = C.GREEN
				stFill.BorderSizePixel = 0
				stFill.ZIndex = 21
				stFill.Parent = stBg
				UiTheme.addCorner(stFill, 5)

				-- Row 207: Daily Course now opens its OWN pre-launch modal.
				local cotdJump = Instance.new("Frame")
				cotdJump.Name = "DailyCourseJumpCard"
				cotdJump.LayoutOrder = 11
				cotdJump.Size = UDim2.new(1, 0, 0, 52)
				cotdJump.BackgroundColor3 = Color3.fromRGB(36, 28, 18)
				cotdJump.ZIndex = 19
				cotdJump.Parent = drawerBody
				UiTheme.styleCard(cotdJump, C.ORANGE, 10, 1.5)

				local cjLbl = Instance.new("TextLabel")
				cjLbl.Size = UDim2.new(0.66, -10, 1, 0)
				cjLbl.Position = UDim2.fromOffset(12, 0)
				cjLbl.BackgroundTransparency = 1
				cjLbl.Font = UiTheme.FONT_DISPLAY
				cjLbl.Text = "COURSE OF THE DAY"
				cjLbl.TextColor3 = C.GOLD
				cjLbl.TextSize = 13
				cjLbl.TextXAlignment = Enum.TextXAlignment.Left
				cjLbl.ZIndex = 20
				cjLbl.Parent = cotdJump

				local cjBtn = Instance.new("TextButton")
				cjBtn.Name = "OpenDailyCourseModal"
				cjBtn.Size = UDim2.new(0.28, -6, 0, 36)
				cjBtn.Position = UDim2.new(0.70, 0, 0.5, -18)
				cjBtn.Font = UiTheme.FONT_DISPLAY
				cjBtn.Text = "OPEN"
				cjBtn.TextColor3 = C.TEXT_WHITE
				cjBtn.TextSize = 13
				cjBtn.ZIndex = 20
				cjBtn.Parent = cotdJump
				UiTheme.styleButton(cjBtn, C.ORANGE, C.GOLD, 8)
				cjBtn.Activated:Connect(function()
					openDrawer("cotd")
				end)
			end
		elseif activeDrawerName == "shop" then
			-- v2.3 Rows 13, 22, 76–85, 238, 240: Category Tabs, 3D Preview Modal, Rarity Borders, Passes, Packs, 7-Day Daily Calendar
			drawerTitle.Text = UiLayout.shopHeaderTitle()

			-- Interactive 3D PREVIEW modal overlay if user tapped PREVIEW (Rows 22 & 79)
			if activePreviewItem ~= nil then
				local pItem = activePreviewItem
				local pSlot = tostring(pItem.cosmeticSlot or "skin")
				local pCid = tostring(pItem.cosmeticId or "")
				local rarityName, rarityCol = getRarityMeta(pItem)

				local backBtn = Instance.new("TextButton")
				backBtn.LayoutOrder = 1
				backBtn.Size = UDim2.new(1, 0, 0, 36)
				backBtn.Font = UiTheme.FONT_DISPLAY
				backBtn.Text = "◀ BACK TO COSMETIC SHOP"
				backBtn.TextColor3 = C.TEXT_WHITE
				backBtn.TextSize = 14
				backBtn.ZIndex = 20
				backBtn.Parent = drawerBody
				UiTheme.styleButton(backBtn, C.CARD_ROW, C.CYAN, 8)
				backBtn.Activated:Connect(function()
					activePreviewItem = nil
					refreshDrawerContent()
				end)

				local stage = Instance.new("Frame")
				stage.LayoutOrder = 2
				stage.Size = UDim2.new(1, 0, 0, 210)
				stage.BackgroundColor3 = C.CARD_DARK
				stage.ZIndex = 19
				stage.Parent = drawerBody
				UiTheme.styleCard(stage, rarityCol, 12, 2)

				buildCosmeticViewport(
					stage,
					pSlot,
					pCid,
					rarityCol,
					UDim2.new(0.55, -16, 1, -20),
					UDim2.fromOffset(10, 10),
					true
				)

				local pTitle = Instance.new("TextLabel")
				pTitle.Size = UDim2.new(0.43, -10, 0, 30)
				pTitle.Position = UDim2.new(0.56, 0, 0, 18)
				pTitle.BackgroundTransparency = 1
				pTitle.Font = UiTheme.FONT_ARCADE
				pTitle.Text = string.upper(tostring(pItem.name or "COSMETIC"))
				pTitle.TextColor3 = C.TEXT_WHITE
				pTitle.TextSize = 18
				pTitle.TextScaled = true
				pTitle.TextXAlignment = Enum.TextXAlignment.Left
				pTitle.ZIndex = 20
				pTitle.Parent = stage

				local pRar = Instance.new("TextLabel")
				pRar.Size = UDim2.new(0.43, -10, 0, 22)
				pRar.Position = UDim2.new(0.56, 0, 0, 54)
				pRar.BackgroundTransparency = 1
				pRar.Font = UiTheme.FONT_DISPLAY
				pRar.Text = rarityName .. " • 3D LIVE PREVIEW"
				pRar.TextColor3 = rarityCol
				pRar.TextSize = 13
				pRar.TextXAlignment = Enum.TextXAlignment.Left
				pRar.ZIndex = 20
				pRar.Parent = stage

				local previewItemId = tostring(pItem.id or "")
				local previewOwned = CosmeticShop.isOwned(profile, pSlot, pCid)
				local previewEquipped = CosmeticShop.isEquipped(profile, pSlot, pCid)

				local buyNow = Instance.new("TextButton")
				buyNow.Name = "PreviewBuyOrEquip"
				buyNow.Size = UDim2.new(0.41, 0, 0, 48)
				buyNow.Position = UDim2.new(0.56, 0, 1, -64)
				buyNow.Font = UiTheme.FONT_DISPLAY
				buyNow.TextColor3 = C.TEXT_WHITE
				buyNow.TextSize = 16
				buyNow.ZIndex = 20
				buyNow.Parent = stage
				if previewEquipped then
					buyNow.Text = "EQUIPPED"
					buyNow.Active = false
					UiTheme.styleButton(buyNow, C.GOLD, C.TEXT_WHITE, 10)
				elseif previewOwned then
					buyNow.Text = "EQUIP"
					UiTheme.styleButton(buyNow, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
					buyNow.Activated:Connect(function()
						if callbacks.onEquipCosmetic ~= nil then
							callbacks.onEquipCosmetic(pSlot, pCid)
						end
					end)
				else
					buyNow.Text = "GET FOR "
						.. UiTheme.formatRobux(
							UiTheme.getDisplayPriceRobux(
								previewItemId,
								math.floor((pItem.priceRobux :: number?) or 49)
							)
						)
					UiTheme.styleRobuxButton(buyNow, 10)
					buyNow.Activated:Connect(function()
						UiTheme.promptMonetizationItem(previewItemId, callbacks.onNotice, buyNow)
					end)
				end

				-- FP4 rows 193/211/215: preview action row — PLAY SOUND for
				-- audio + shatter demos, TRY FREE 1 RUN for today's featured
				-- pedestal cosmetic, and GIFT COSMETIC for friends.
				local featuredIds: { string } = {}
				if type(lastState.featuredPedestals) == "table" then
					for _, fp in lastState.featuredPedestals do
						if type(fp) == "table" and type(fp.id) == "string" then
							table.insert(featuredIds, fp.id)
						end
					end
				end
				local canonicalItem = balance.MONETIZATION[previewItemId]
				local canTrial = false
				if canonicalItem ~= nil then
					local today = os.date("!%Y-%m-%d")
					canTrial =
						CosmeticShop.canStartTrial(profile, canonicalItem, today, featuredIds)
				end
				type PreviewAction = {
					id: string,
					label: string,
					bg: Color3,
					visible: boolean,
					action: () -> (),
				}
				local actions: { PreviewAction } = {}
				table.insert(actions, {
					id = "PlaySound",
					label = "PLAY SOUND",
					bg = C.CYAN_DARK,
					visible = pSlot == "audio_fx" or pSlot == "shatter_fx",
					action = function()
						if callbacks.onPlayCosmeticSound ~= nil then
							callbacks.onPlayCosmeticSound(pCid)
						end
					end,
				})
				table.insert(actions, {
					id = "TryFreeRun",
					label = "TRY FREE 1 RUN",
					bg = C.GREEN,
					visible = canTrial,
					action = function()
						if callbacks.onStartCosmeticTrial ~= nil then
							callbacks.onStartCosmeticTrial(previewItemId)
						end
					end,
				})
				table.insert(actions, {
					id = "GiftCosmetic",
					label = "GIFT COSMETIC",
					bg = C.CARD_ROW,
					visible = canonicalItem ~= nil and CosmeticShop.isGiftable(canonicalItem),
					action = function()
						pendingGiftItemId = previewItemId
						openDrawer("gift")
					end,
				})
				local visibleActions: { PreviewAction } = {}
				for _, act in actions do
					if act.visible then
						table.insert(visibleActions, act)
					end
				end
				if #visibleActions > 0 then
					local actionRow = Instance.new("Frame")
					actionRow.Name = "PreviewActionRow"
					actionRow.LayoutOrder = 3
					actionRow.Size = UDim2.new(1, 0, 0, 40)
					actionRow.BackgroundTransparency = 1
					actionRow.ZIndex = 19
					actionRow.Parent = drawerBody
					local arLayout = Instance.new("UIListLayout")
					arLayout.FillDirection = Enum.FillDirection.Horizontal
					arLayout.Padding = UDim.new(0, 6)
					arLayout.Parent = actionRow
					for _, act in visibleActions do
						local actBtn = Instance.new("TextButton")
						actBtn.Name = "PreviewAction_" .. act.id
						actBtn.Size = UDim2.fromScale(1 / #visibleActions, 1)
						actBtn.Font = UiTheme.FONT_DISPLAY
						actBtn.Text = act.label
						actBtn.TextColor3 = C.TEXT_WHITE
						actBtn.TextSize = 12
						actBtn.ZIndex = 20
						actBtn.Parent = actionRow
						UiTheme.styleButton(actBtn, act.bg, C.CYAN, 8)
						local capAct = act
						actBtn.Activated:Connect(function()
							capAct.action()
						end)
					end
				end
				return
			end

			-- Category Tabs Bar (Row 77)
			-- Fix Pass 4 rows 14/15: dedicated GAME PASSES and RUBBLE PACKS tabs.
			local shopTabs = {
				{ id = "featured", label = "FEATURED" },
				{ id = "skins", label = "SKINS" },
				{ id = "trails", label = "TRAILS & FX" },
				{ id = "passes", label = "GAME PASSES" },
				{ id = "packs", label = "RUBBLE PACKS" },
				{ id = "sinks", label = "RUBBLE SINKS" },
				{ id = "daily", label = "DAILY/CODES" },
			}
			local tabBar = Instance.new("Frame")
			tabBar.LayoutOrder = 1
			tabBar.Size = UDim2.new(1, 0, 0, UiLayout.SHOP_TAB_BAR_HEIGHT)
			tabBar.BackgroundTransparency = 1
			tabBar.ZIndex = 19
			tabBar.Parent = drawerBody
			local tbLayout = Instance.new("UIListLayout")
			tbLayout.FillDirection = Enum.FillDirection.Horizontal
			tbLayout.Padding = UDim.new(0, UiLayout.SHOP_TAB_PADDING_PX)
			tbLayout.Parent = tabBar
			for _, tDef in shopTabs do
				local tBtn = Instance.new("TextButton")
				tBtn.Size = UDim2.new(1 / #shopTabs, -5, 1, 0)
				tBtn.Font = UiTheme.FONT_DISPLAY
				tBtn.Text = tDef.label
				tBtn.TextColor3 = C.TEXT_WHITE
				tBtn.TextSize = 11
				tBtn.TextScaled = true
				tBtn.TextTruncate = Enum.TextTruncate.AtEnd
				tBtn.ZIndex = 20
				tBtn.Parent = tabBar
				local tabConstraint = Instance.new("UITextSizeConstraint")
				tabConstraint.MinTextSize = UiLayout.SHOP_TAB_MIN_TEXT_SIZE
				tabConstraint.MaxTextSize = UiLayout.SHOP_TAB_MAX_TEXT_SIZE
				tabConstraint.Parent = tBtn
				UiTheme.styleButton(
					tBtn,
					if selectedShopTab == tDef.id then C.CYAN_DARK else C.CARD_ROW,
					if selectedShopTab == tDef.id then C.GOLD else C.BORDER_SUBTLE,
					8
				)
				local tid = tDef.id
				tBtn.Activated:Connect(function()
					selectedShopTab = tid
					refreshDrawerContent()
				end)
			end

			local function isCosmeticOwned(slotKey: string, cid: string): boolean
				local k = if slotKey == "skin"
					then "OwnedSkins"
					elseif slotKey == "trail" then "OwnedTrails"
					elseif slotKey == "shatter_fx" then "OwnedShatterFX"
					elseif slotKey == "audio_fx" then "OwnedAudioFX"
					else ""
				local tbl = profile[k]
				return type(tbl) == "table" and tbl[cid] == true
			end

			local function isCosmeticEquipped(slotKey: string, cid: string): boolean
				local k = if slotKey == "skin"
					then "EquippedSkin"
					elseif slotKey == "trail" then "EquippedTrail"
					elseif slotKey == "shatter_fx" then "EquippedShatterFX"
					elseif slotKey == "audio_fx" then "EquippedAudioFX"
					else ""
				return profile[k] == cid and cid ~= ""
			end

			if selectedShopTab == "daily" then
				-- FP5 item 235: What's New card (once per version bump).
				local whatsNewNow = Retention.whatsNewCard(profile)
				if whatsNewNow ~= nil then
					local wnCard = Instance.new("Frame")
					wnCard.Name = "WhatsNewCard"
					wnCard.LayoutOrder = 1
					wnCard.Size = UDim2.new(1, 0, 0, 104)
					wnCard.BackgroundColor3 = C.CARD_DARK
					wnCard.ZIndex = 19
					wnCard.Parent = drawerBody
					UiTheme.styleCard(wnCard, C.GOLD, 12, 2)
					local wnTitle = Instance.new("TextLabel")
					wnTitle.Size = UDim2.new(1, -20, 0, 22)
					wnTitle.Position = UDim2.fromOffset(10, 6)
					wnTitle.BackgroundTransparency = 1
					wnTitle.Font = UiTheme.FONT_ARCADE
					wnTitle.Text = "WHAT'S NEW!"
					wnTitle.TextColor3 = C.GOLD
					wnTitle.TextSize = 15
					wnTitle.TextXAlignment = Enum.TextXAlignment.Left
					wnTitle.ZIndex = 20
					wnTitle.Parent = wnCard
					UiTheme.addTextStroke(wnTitle, 1.5)
					local wnBullets = Instance.new("TextLabel")
					wnBullets.Size = UDim2.new(1, -20, 0, 36)
					wnBullets.Position = UDim2.fromOffset(10, 30)
					wnBullets.BackgroundTransparency = 1
					wnBullets.Font = UiTheme.FONT_BOLD
					local bulletLines: { string } = {}
					for _, bText in (whatsNewNow :: Retention.WhatsNewCard).bullets do
						table.insert(bulletLines, "• " .. bText)
					end
					wnBullets.Text = table.concat(bulletLines, "\n")
					wnBullets.TextColor3 = C.TEXT_WHITE
					wnBullets.TextSize = 11
					wnBullets.TextXAlignment = Enum.TextXAlignment.Left
					wnBullets.TextYAlignment = Enum.TextYAlignment.Top
					wnBullets.ZIndex = 20
					wnBullets.Parent = wnCard
					local wnClaimBtn = Instance.new("TextButton")
					wnClaimBtn.Name = "WhatsNewClaimButton"
					wnClaimBtn.Size = UDim2.new(1, -20, 0, 30)
					wnClaimBtn.Position = UDim2.new(0, 10, 1, -38)
					wnClaimBtn.Font = UiTheme.FONT_DISPLAY
					wnClaimBtn.Text = (whatsNewNow :: Retention.WhatsNewCard).claimLabel
					wnClaimBtn.TextColor3 = C.TEXT_DARK
					wnClaimBtn.TextSize = 13
					wnClaimBtn.ZIndex = 20
					wnClaimBtn.Parent = wnCard
					UiTheme.styleButton(wnClaimBtn, C.GOLD, C.GOLD, 8)
					wnClaimBtn.Activated:Connect(function()
						if callbacks.onClaimWhatsNewGift ~= nil then
							callbacks.onClaimWhatsNewGift()
						end
					end)
				end

				-- 7-Day Daily Login Reward Streak Calendar + Redeem Codes (Rows 81 & 236)
				local streakDay = math.floor((profile.DailyLoginStreak :: number?) or 0)
				local canClaim = lastState.dailyLoginAvailable == true
				local calCard = Instance.new("Frame")
				calCard.LayoutOrder = 2
				calCard.Size = UDim2.new(1, 0, 0, 128)
				calCard.BackgroundColor3 = C.CARD_DARK
				calCard.ZIndex = 19
				calCard.Parent = drawerBody
				UiTheme.styleCard(calCard, C.GOLD, 12, 2)

				local calHead = Instance.new("TextLabel")
				calHead.Size = UDim2.new(1, -20, 0, 22)
				calHead.Position = UDim2.fromOffset(10, 6)
				calHead.BackgroundTransparency = 1
				calHead.Font = UiTheme.FONT_DISPLAY
				calHead.Text = string.format("7-DAY DAILY LOGIN STREAK (Day %d / 7)", streakDay)
				calHead.TextColor3 = C.GOLD
				calHead.TextSize = 14
				calHead.TextXAlignment = Enum.TextXAlignment.Left
				calHead.ZIndex = 20
				calHead.Parent = calCard

				local daysRow = Instance.new("Frame")
				daysRow.Size = UDim2.new(1, -20, 0, 44)
				daysRow.Position = UDim2.fromOffset(10, 32)
				daysRow.BackgroundTransparency = 1
				daysRow.ZIndex = 20
				daysRow.Parent = calCard
				local dGrid = Instance.new("UIListLayout")
				dGrid.FillDirection = Enum.FillDirection.Horizontal
				dGrid.Padding = UDim.new(0, 4)
				dGrid.Parent = daysRow
				for _, dayDef in balance.DAILY_LOGIN_REWARDS do
					local tile = Instance.new("TextLabel")
					tile.Size = UDim2.new(1 / 7, -4, 1, 0)
					tile.BackgroundColor3 = if dayDef.day <= streakDay
						then C.GREEN_DARK
						elseif dayDef.day == 7 then C.ORANGE_DARK
						else C.CARD_ROW
					tile.Font = UiTheme.FONT_BOLD
					tile.Text = string.format("D%d\n%s", dayDef.day, dayDef.label)
					tile.TextColor3 = if dayDef.day == 7 then C.GOLD else C.TEXT_WHITE
					tile.TextSize = 10
					tile.TextScaled = true
					tile.ZIndex = 21
					tile.Parent = daysRow
					UiTheme.addCorner(tile, 6)
				end

				local claimDayBtn = Instance.new("TextButton")
				claimDayBtn.Size = UDim2.new(1, -20, 0, 38)
				claimDayBtn.Position = UDim2.new(0, 10, 1, -44)
				claimDayBtn.Font = UiTheme.FONT_ARCADE
				claimDayBtn.Text = if canClaim then "CLAIM TODAY'S REWARD!" else "CLAIMED TODAY ✓"
				claimDayBtn.TextColor3 = if canClaim then C.TEXT_DARK else C.TEXT_MUTED
				claimDayBtn.TextSize = 16
				claimDayBtn.ZIndex = 20
				claimDayBtn.Parent = calCard
				UiTheme.styleButton(claimDayBtn, if canClaim then C.GOLD else C.CARD_ROW, C.GOLD, 8)
				claimDayBtn.Activated:Connect(function()
					if canClaim and callbacks.onClaimDailyLogin ~= nil then
						callbacks.onClaimDailyLogin()
					else
						callbacks.onNotice(
							"Daily Reward already claimed today! Come back tomorrow."
						)
					end
				end)

				-- Row 201: redeem codes get their own prominent heading card.
				local codeHead = Instance.new("TextLabel")
				codeHead.Name = "RedeemCodeHeading"
				codeHead.LayoutOrder = 3
				codeHead.Size = UDim2.new(1, 0, 0, 22)
				codeHead.BackgroundTransparency = 1
				codeHead.Font = UiTheme.FONT_DISPLAY
				codeHead.Text = "REDEEM CODE"
				codeHead.TextColor3 = C.GOLD
				codeHead.TextSize = 15
				codeHead.TextXAlignment = Enum.TextXAlignment.Left
				codeHead.ZIndex = 20
				codeHead.Parent = drawerBody

				local codeRow = Instance.new("Frame")
				codeRow.LayoutOrder = 4
				codeRow.Size = UDim2.new(1, 0, 0, 48)
				codeRow.BackgroundTransparency = 1
				codeRow.ZIndex = 19
				codeRow.Parent = drawerBody

				local codeInput = Instance.new("TextBox")
				codeInput.Name = "RedeemCodeInput"
				codeInput.Size = UDim2.fromScale(0.68, 1)
				codeInput.BackgroundColor3 = C.CARD_DARK
				codeInput.Font = UiTheme.FONT_BOLD
				codeInput.PlaceholderText = "ENTER CODE (e.g. ROCKETDAY)"
				codeInput.Text = ""
				codeInput.TextColor3 = C.TEXT_WHITE
				codeInput.TextSize = 13
				codeInput.ZIndex = 20
				codeInput.Parent = codeRow
				UiTheme.addCorner(codeInput, 10)
				UiTheme.addStroke(codeInput, C.BORDER_SUBTLE, 1.5)

				local redeemBtn = Instance.new("TextButton")
				redeemBtn.Name = "RedeemCodeButton"
				redeemBtn.Size = UDim2.fromScale(0.30, 1)
				redeemBtn.Position = UDim2.fromScale(0.70, 0)
				redeemBtn.Font = UiTheme.FONT_DISPLAY
				redeemBtn.Text = "REDEEM"
				redeemBtn.TextColor3 = C.TEXT_WHITE
				redeemBtn.TextSize = 14
				redeemBtn.ZIndex = 20
				redeemBtn.Parent = codeRow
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

				-- FP5 item 216: Creator Code / Support a Creator slot.
				local creatorLbl = Instance.new("TextLabel")
				creatorLbl.Name = "CreatorCodeSlot"
				creatorLbl.LayoutOrder = 5
				creatorLbl.Size = UDim2.new(1, 0, 0, 20)
				creatorLbl.BackgroundTransparency = 1
				creatorLbl.Font = UiTheme.FONT_BOLD
				creatorLbl.Text =
					"CREATOR CODE / SUPPORT A CREATOR — enter a creator code above (partner codes open at launch!)"
				creatorLbl.TextColor3 = C.TEXT_MUTED
				creatorLbl.TextSize = 11
				creatorLbl.TextWrapped = true
				creatorLbl.TextXAlignment = Enum.TextXAlignment.Left
				creatorLbl.ZIndex = 20
				creatorLbl.Parent = drawerBody

				-- FP5 item 238: Favorite & Like Goal board (thank-you code only;
				-- gameplay is NEVER gated behind likes).
				local likeCard = Instance.new("Frame")
				likeCard.Name = "LikeGoalCard"
				likeCard.LayoutOrder = 6
				likeCard.Size = UDim2.new(1, 0, 0, 52)
				likeCard.BackgroundColor3 = C.CARD_DARK
				likeCard.ZIndex = 19
				likeCard.Parent = drawerBody
				UiTheme.styleCard(likeCard, C.BORDER_SUBTLE, 10, 1.5)
				local likeLbl = Instance.new("TextLabel")
				likeLbl.Size = UDim2.new(1, -20, 1, -8)
				likeLbl.Position = UDim2.fromOffset(10, 4)
				likeLbl.BackgroundTransparency = 1
				likeLbl.Font = UiTheme.FONT_DISPLAY
				local likeCountNow = if type(lastState.likeGoalCount) == "number"
					then math.floor(lastState.likeGoalCount :: number)
					else 0
				likeLbl.Text = Retention.likeGoalText(likeCountNow)
				likeLbl.TextColor3 = C.TEXT_WHITE
				likeLbl.TextSize = 12
				likeLbl.TextWrapped = true
				likeLbl.ZIndex = 20
				likeLbl.Parent = likeCard

				-- FP5 item 237: Railside Studio Group Member Perk.
				local groupCard = Instance.new("Frame")
				groupCard.Name = "GroupPerkCard"
				groupCard.LayoutOrder = 7
				groupCard.Size = UDim2.new(1, 0, 0, 52)
				groupCard.BackgroundColor3 = C.CARD_DARK
				groupCard.ZIndex = 19
				groupCard.Parent = drawerBody
				UiTheme.styleCard(groupCard, C.BORDER_SUBTLE, 10, 1.5)
				local groupLbl = Instance.new("TextLabel")
				groupLbl.Size = UDim2.new(0.66, -8, 1, -8)
				groupLbl.Position = UDim2.fromOffset(10, 4)
				groupLbl.BackgroundTransparency = 1
				groupLbl.Font = UiTheme.FONT_DISPLAY
				groupLbl.Text = Retention.groupPerkText()
				groupLbl.TextColor3 = C.TEXT_WHITE
				groupLbl.TextSize = 12
				groupLbl.TextWrapped = true
				groupLbl.ZIndex = 20
				groupLbl.Parent = groupCard
				local groupBtn = Instance.new("TextButton")
				groupBtn.Name = "GroupPerkButton"
				groupBtn.Size = UDim2.new(0.32, -4, 0, 36)
				groupBtn.Position = UDim2.new(0.68, 0, 0.5, -18)
				groupBtn.Font = UiTheme.FONT_DISPLAY
				groupBtn.Text = if profile.GroupPerkClaimed == true
					then "DECAL OWNED"
					else "CLAIM DECAL"
				groupBtn.TextColor3 = C.TEXT_WHITE
				groupBtn.TextSize = 12
				groupBtn.ZIndex = 20
				groupBtn.Parent = groupCard
				UiTheme.styleButton(groupBtn, C.CYAN_DARK, C.CYAN, 8)
				groupBtn.Activated:Connect(function()
					if callbacks.onClaimGroupPerk ~= nil then
						callbacks.onClaimGroupPerk()
					end
				end)

				-- FP5 item 232: SHOW PB GHOST settings toggle.
				local ghostCard = Instance.new("Frame")
				ghostCard.Name = "PBGhostSettingsCard"
				ghostCard.LayoutOrder = 8
				ghostCard.Size = UDim2.new(1, 0, 0, 52)
				ghostCard.BackgroundColor3 = C.CARD_DARK
				ghostCard.ZIndex = 19
				ghostCard.Parent = drawerBody
				UiTheme.styleCard(ghostCard, C.BORDER_SUBTLE, 10, 1.5)
				local ghostLbl = Instance.new("TextLabel")
				ghostLbl.Size = UDim2.new(0.66, -8, 1, -8)
				ghostLbl.Position = UDim2.fromOffset(10, 4)
				ghostLbl.BackgroundTransparency = 1
				ghostLbl.Font = UiTheme.FONT_DISPLAY
				ghostLbl.Text = "Race your Personal Best ghost on normal runs!"
				ghostLbl.TextColor3 = C.TEXT_WHITE
				ghostLbl.TextSize = 12
				ghostLbl.TextWrapped = true
				ghostLbl.ZIndex = 20
				ghostLbl.Parent = ghostCard
				local ghostOn = profile.ShowPBGhost == true
				local ghostBtn = Instance.new("TextButton")
				ghostBtn.Name = "ShowPBGhostButton"
				ghostBtn.Size = UDim2.fromOffset(120, 36)
				ghostBtn.Position = UDim2.new(1, -128, 0.5, -18)
				ghostBtn.Font = UiTheme.FONT_DISPLAY
				ghostBtn.Text = if ghostOn then "SHOW PB GHOST: ON" else "SHOW PB GHOST: OFF"
				ghostBtn.TextColor3 = C.TEXT_WHITE
				ghostBtn.TextSize = 11
				ghostBtn.TextScaled = true
				ghostBtn.ZIndex = 20
				ghostBtn.Parent = ghostCard
				UiTheme.styleButton(ghostBtn, if ghostOn then C.GOLD else C.CARD_ROW, C.GOLD, 8)
				ghostBtn.Activated:Connect(function()
					if callbacks.onTogglePBGhost ~= nil then
						callbacks.onTogglePBGhost(not ghostOn)
					end
				end)
			elseif selectedShopTab == "passes" then
				-- Fix Pass 4 rows 14/16/20/23: dedicated GAME PASSES tab with
				-- benefit bullets, launch-week strikethrough badge, live prices,
				-- owned states, and per-pass gifting.
				local passIds = { "pass_2x_rubble", "pass_vip", "pass_extra_loadouts" }
				local ownedKeys: { [string]: string } = {
					pass_2x_rubble = "Owns2xRubble",
					pass_vip = "OwnsVIP",
					pass_extra_loadouts = "OwnsExtraLoadouts",
				}
				for idx, passId in passIds do
					local item = balance.MONETIZATION[passId]
					if item ~= nil then
						local isLaunchPass = item.launchWeekPriceRobux ~= nil
						local displayPrice = UiTheme.getDisplayPriceForItem(passId)
						local owned = profile[ownedKeys[passId]] == true
						local bullets: { string } = {}
						if item.benefitBullets ~= nil then
							for _, b in item.benefitBullets do
								table.insert(bullets, "• " .. b)
							end
						end

						local card = Instance.new("Frame")
						card.LayoutOrder = idx + 1
						card.Size = UDim2.new(1, 0, 0, 92)
						card.BackgroundColor3 = C.CARD_DARK
						card.ZIndex = 19
						card.Parent = drawerBody
						UiTheme.styleCard(card, C.GOLD, 10, 1.5)

						local nLbl = Instance.new("TextLabel")
						nLbl.Size = UDim2.new(0.62, -12, 0, 22)
						nLbl.Position = UDim2.fromOffset(12, 6)
						nLbl.BackgroundTransparency = 1
						nLbl.Font = UiTheme.FONT_DISPLAY
						nLbl.Text = string.upper(item.name)
						nLbl.TextColor3 = C.GOLD
						nLbl.TextSize = 14
						nLbl.TextXAlignment = Enum.TextXAlignment.Left
						nLbl.TextTruncate = Enum.TextTruncate.AtEnd
						nLbl.ZIndex = 20
						nLbl.Parent = card

						local badgeLbl = Instance.new("TextLabel")
						badgeLbl.Name = "LaunchWeekBadge"
						badgeLbl.Size = UDim2.fromOffset(168, 18)
						badgeLbl.Position = UDim2.fromOffset(12, 30)
						badgeLbl.BackgroundColor3 = C.GOLD
						badgeLbl.Font = UiTheme.FONT_DISPLAY
						badgeLbl.Text = "LAUNCH WEEK 40% OFF"
						badgeLbl.TextColor3 = C.TEXT_DARK
						badgeLbl.TextSize = 11
						badgeLbl.Visible = isLaunchPass and not owned -- FP5 item 212: owned wins the slot
						badgeLbl.ZIndex = 20
						badgeLbl.Parent = card
						UiTheme.addCorner(badgeLbl, 6)

						-- FP5 item 212: PASSES OWNED green checkmark badge.
						local ownedBadge = Instance.new("TextLabel")
						ownedBadge.Name = "PassesOwnedBadge"
						ownedBadge.Size = UDim2.fromOffset(168, 18)
						ownedBadge.Position = UDim2.fromOffset(12, 30)
						ownedBadge.BackgroundColor3 = C.GREEN
						ownedBadge.Font = UiTheme.FONT_DISPLAY
						ownedBadge.Text = "\u{2713} PASSES OWNED"
						ownedBadge.TextColor3 = C.TEXT_WHITE
						ownedBadge.TextSize = 11
						ownedBadge.Visible = owned
						ownedBadge.ZIndex = 20
						ownedBadge.Parent = card
						UiTheme.addCorner(ownedBadge, 6)
						UiTheme.addTextStroke(ownedBadge, 1.5)

						local dLbl = Instance.new("TextLabel")
						dLbl.Size = UDim2.new(0.62, -12, 0, 40)
						dLbl.Position = UDim2.fromOffset(12, if isLaunchPass then 50 else 32)
						dLbl.BackgroundTransparency = 1
						dLbl.Font = UiTheme.FONT_BOLD
						dLbl.Text = table.concat(bullets, "\n")
						dLbl.TextColor3 = C.TEXT_MUTED
						dLbl.TextSize = 11
						dLbl.TextWrapped = true
						dLbl.TextXAlignment = Enum.TextXAlignment.Left
						dLbl.ZIndex = 20
						dLbl.Parent = card

						local bBtn = Instance.new("TextButton")
						bBtn.Name = "BuyPassButton"
						bBtn.Size = UDim2.new(0.25, -8, 0, 36)
						bBtn.Position = UDim2.new(0.74, 0, 0, 8)
						bBtn.Font = UiTheme.FONT_DISPLAY
						bBtn.TextColor3 = C.TEXT_WHITE
						bBtn.TextSize = 14
						bBtn.ZIndex = 20
						bBtn.Parent = card
						if owned then
							bBtn.Text = "OWNED ✓"
							bBtn.Active = false
							UiTheme.styleButton(bBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
						else
							bBtn.Text = UiTheme.formatRobux(displayPrice)
							UiTheme.styleRobuxButton(bBtn, 10)
							local gid = passId
							bBtn.Activated:Connect(function()
								UiTheme.promptMonetizationItem(gid, callbacks.onNotice, bBtn)
							end)
						end

						if isLaunchPass and not owned then
							local strikeLbl = Instance.new("TextLabel")
							strikeLbl.Name = "LaunchWeekStrikethrough"
							strikeLbl.Size = UDim2.new(0.25, -8, 0, 16)
							strikeLbl.Position = UDim2.new(0.74, 0, 0, 46)
							strikeLbl.BackgroundTransparency = 1
							strikeLbl.Font = UiTheme.FONT_BOLD
							-- FP5 item 206: prominent launch-week anchor price.
							strikeLbl.Text =
								CurrencyFormat.launchWeekSaleText(item.priceRobux, displayPrice)
							strikeLbl.TextColor3 = C.TEXT_MUTED
							strikeLbl.TextSize = 11
							strikeLbl.ZIndex = 20
							strikeLbl.Parent = card
						end

						local giftBtn = Instance.new("TextButton")
						giftBtn.Name = "GiftPassButton"
						giftBtn.Size = UDim2.new(0.25, -8, 0, 26)
						giftBtn.Position = UDim2.new(0.74, 0, 0, 62)
						giftBtn.Font = UiTheme.FONT_DISPLAY
						giftBtn.Text = "GIFT"
						giftBtn.TextColor3 = C.TEXT_WHITE
						giftBtn.TextSize = 12
						giftBtn.ZIndex = 20
						giftBtn.Parent = card
						UiTheme.styleButton(giftBtn, C.CYAN_DARK, C.CYAN, 8)
						local giftId = passId
						giftBtn.Activated:Connect(function()
							pendingGiftItemId = giftId
							openDrawer("gift")
						end)
					end
				end
			elseif selectedShopTab == "sinks" then
				-- FP4 row 47: endgame Rubble sinks — Master Cosmetic Crate and
				-- Master cosmetics bought with earned Rubble (never purple:
				-- purple is reserved for Robux buttons, row 22).
				for idx, sinkDef in balance.ENDGAME_SINKS do
					local ownedAll = false
					if sinkDef.kind == "crate" then
						ownedAll = true
						local pool = sinkDef.grantsPool
						if pool ~= nil then
							for _, g in pool do
								if not isCosmeticOwned(g.slot, g.id) then
									ownedAll = false
									break
								end
							end
						end
					else
						ownedAll = isCosmeticOwned(
							tostring(sinkDef.cosmeticSlot or ""),
							tostring(sinkDef.cosmeticId or "")
						)
					end

					local card = Instance.new("Frame")
					card.Name = "RubbleSinkCard"
					card.LayoutOrder = idx + 1
					card.Size = UDim2.new(1, 0, 0, 66)
					card.BackgroundColor3 = C.CARD_DARK
					card.ZIndex = 19
					card.Parent = drawerBody
					UiTheme.styleCard(card, C.GOLD, 10, 1.5)

					local nLbl = Instance.new("TextLabel")
					nLbl.Size = UDim2.new(0.68, -12, 0, 24)
					nLbl.Position = UDim2.fromOffset(12, 8)
					nLbl.BackgroundTransparency = 1
					nLbl.Font = UiTheme.FONT_DISPLAY
					nLbl.Text = string.upper(sinkDef.name)
					nLbl.TextColor3 = C.TEXT_WHITE
					nLbl.TextSize = 13
					nLbl.TextXAlignment = Enum.TextXAlignment.Left
					nLbl.ZIndex = 20
					nLbl.Parent = card

					local dLbl = Instance.new("TextLabel")
					dLbl.Size = UDim2.new(0.68, -12, 0, 22)
					dLbl.Position = UDim2.fromOffset(12, 34)
					dLbl.BackgroundTransparency = 1
					dLbl.Font = UiTheme.FONT_BOLD
					dLbl.Text = sinkDef.description
					dLbl.TextColor3 = C.GOLD
					dLbl.TextSize = 12
					dLbl.TextXAlignment = Enum.TextXAlignment.Left
					dLbl.ZIndex = 20
					dLbl.Parent = card

					local bBtn = Instance.new("TextButton")
					bBtn.Name = "BuyRubbleSinkButton"
					bBtn.Size = UDim2.new(0.25, -8, 0, 42)
					bBtn.Position = UDim2.new(0.74, 0, 0.5, -21)
					bBtn.Font = UiTheme.FONT_DISPLAY
					bBtn.TextColor3 = C.TEXT_WHITE
					bBtn.TextSize = 14
					bBtn.ZIndex = 20
					bBtn.Parent = card
					if ownedAll then
						bBtn.Text = "OWNED"
						bBtn.Active = false
						UiTheme.styleButton(bBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
					else
						bBtn.Text = UiTheme.formatRubble(sinkDef.costRubble)
						UiTheme.styleButton(bBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 10)
						local sid = sinkDef.id
						bBtn.Activated:Connect(function()
							if callbacks.onBuyRubbleSink ~= nil then
								callbacks.onBuyRubbleSink(sid)
							else
								callbacks.onNotice("Rubble sinks opening soon!")
							end
						end)
					end
				end
			elseif selectedShopTab == "packs" then
				-- Fix Pass 4 rows 12/15/23: dedicated RUBBLE PACKS tab with
				-- progression-scaled tags (10x / 30x MOST POPULAR / 100x BEST
				-- VALUE) and live prices. Starter Pack hides when ineligible.
				local packIds = {
					"prod_starter_pack",
					"prod_2x_30min_boost",
					"prod_first_condemn_bundle",
					"rubble_pack_small",
					"rubble_pack_medium",
					"rubble_pack_large",
					"rubble_pack_mega",
				}
				for idx, packId in packIds do
					local item = balance.MONETIZATION[packId]
					if item ~= nil then
						-- FP5 items 207/221: boost always shows; the condemn
						-- bundle shows only at Condemn Lv1+ while unclaimed.
						local showCard = true
						if packId == "prod_starter_pack" then
							showCard = CurrencyFormat.shouldShowStarterPackForProfile(profile)
						elseif packId == "prod_first_condemn_bundle" then
							showCard = CurrencyFormat.firstCondemnBundleOffer(
								math.floor((profile.CondemnLevel :: number?) or 0),
								profile.FirstCondemnBundleClaimed == true
							)
						end
						if showCard then
							local scaledAmt = if packId == "prod_starter_pack"
								then balance.STARTER_PACK.STARTER_RUBBLE_BONUS
								else MetaSystem.computeScaledRubblePack(profile, packId)
							local tag = if packId == "prod_starter_pack"
								then "ONE-TIME VALUE"
								elseif packId == "prod_2x_30min_boost" then "30-MIN 2X BOOST"
								elseif
									packId == "prod_first_condemn_bundle"
								then "1-TIME CELEBRATION"
								else CurrencyFormat.rubblePackTag(item.scaleRunMultiple or 0)
							local isHighlighted = packId == "rubble_pack_large"
								or packId == "rubble_pack_mega"
								or packId == "rubble_pack_medium"
								or packId == "prod_starter_pack"

							local card = Instance.new("Frame")
							card.LayoutOrder = idx + 1
							card.Size = UDim2.new(1, 0, 0, 66)
							card.BackgroundColor3 = C.CARD_DARK
							card.ZIndex = 19
							card.Parent = drawerBody
							UiTheme.styleCard(
								card,
								if isHighlighted then C.GOLD else C.CYAN,
								10,
								1.5
							)

							local nLbl = Instance.new("TextLabel")
							nLbl.Size = UDim2.new(0.68, -12, 0, 24)
							nLbl.Position = UDim2.fromOffset(12, 8)
							nLbl.BackgroundTransparency = 1
							nLbl.Font = UiTheme.FONT_DISPLAY
							nLbl.Text = string.format("%s  [%s]", string.upper(item.name), tag)
							nLbl.TextColor3 = C.TEXT_WHITE
							nLbl.TextSize = 13
							nLbl.TextXAlignment = Enum.TextXAlignment.Left
							nLbl.TextTruncate = Enum.TextTruncate.AtEnd
							nLbl.ZIndex = 20
							nLbl.Parent = card

							local dLbl = Instance.new("TextLabel")
							dLbl.Size = UDim2.new(0.68, -12, 0, 22)
							dLbl.Position = UDim2.fromOffset(12, 34)
							dLbl.BackgroundTransparency = 1
							dLbl.Font = UiTheme.FONT_BOLD
							if packId == "prod_starter_pack" then
								dLbl.Text = string.format(
									"Hazard Skin + Flame Trail + 30m 2x + %s!",
									UiTheme.formatRubbleDelta(scaledAmt)
								)
							elseif packId == "prod_2x_30min_boost" then
								-- FP5 item 207: consumable 30-min boost copy.
								dLbl.Text = "2x Rubble for 30 minutes (stacks on temp boosts!)"
							elseif packId == "prod_first_condemn_bundle" then
								-- FP5 item 221: celebration bundle copy.
								dLbl.Text =
									"Prestige Trail + 30m 2x Rubble — rocket through prestige!"
							else
								dLbl.Text = string.format(
									"%s (%dx your avg run, scales with you!)",
									UiTheme.formatRubbleDelta(scaledAmt),
									item.scaleRunMultiple or 0
								)
							end
							dLbl.TextColor3 = C.GOLD
							dLbl.TextSize = 12
							dLbl.TextXAlignment = Enum.TextXAlignment.Left
							dLbl.ZIndex = 20
							dLbl.Parent = card

							-- FP5 item 209: exact amount wears the Rubble brick icon.
							if item.category == "rubble_pack" then
								local brickIcon = UiTheme.createIcon(card, "rubble_brick", 20)
								brickIcon.Name = "RubbleBrickIcon"
								brickIcon.Position = UDim2.fromOffset(10, 35)
								dLbl.Position = UDim2.fromOffset(36, 34)
							end

							-- FP5 item 210: pack ribbons (cyan/gold).
							local ribbon =
								CurrencyFormat.rubblePackRibbon(item.scaleRunMultiple or 0)
							if ribbon ~= nil then
								local ribbonLbl = Instance.new("TextLabel")
								ribbonLbl.Name = "PackRibbon"
								ribbonLbl.Size = UDim2.fromOffset(118, 17)
								ribbonLbl.Position = UDim2.new(0.74, -8, 0, 3)
								ribbonLbl.BackgroundColor3 = if ribbon.kind == "gold"
									then C.GOLD
									else C.CYAN
								ribbonLbl.Font = UiTheme.FONT_DISPLAY
								ribbonLbl.Text = ribbon.text
								ribbonLbl.TextColor3 = C.TEXT_DARK
								ribbonLbl.TextSize = 10
								ribbonLbl.ZIndex = 21
								ribbonLbl.Parent = card
								UiTheme.addCorner(ribbonLbl, 5)
							end

							local bBtn = Instance.new("TextButton")
							bBtn.Size = UDim2.new(0.25, -8, 0, 42)
							bBtn.Position = UDim2.new(0.74, 0, 0.5, -21)
							bBtn.Font = UiTheme.FONT_DISPLAY
							bBtn.Text = UiTheme.formatRobux(
								UiTheme.getDisplayPriceRobux(packId, item.priceRobux)
							)
							bBtn.TextColor3 = C.TEXT_WHITE
							bBtn.TextSize = 15
							bBtn.ZIndex = 20
							bBtn.Parent = card
							UiTheme.styleRobuxButton(bBtn, 10)
							local pid = packId
							bBtn.Activated:Connect(function()
								UiTheme.promptMonetizationItem(pid, callbacks.onNotice, bBtn)
							end)
						end
					end
				end
			else
				-- FP4 rows 191/194/200/210/213: 2-column scrollable cosmetic
				-- grid with spinning 3D thumbnails, OWNED/EQUIPPED filters,
				-- rarity borders, and NEW!/FEATURED tags. The grid frame is
				-- sized from CosmeticShop so lower items can never clip.
				local itemsToShow: { { [string]: any } } = {}
				if selectedShopTab == "featured" then
					local pedestals = if type(lastState.featuredPedestals) == "table"
						then lastState.featuredPedestals
						else {}
					for _, it in pedestals do
						if type(it) == "table" then
							table.insert(itemsToShow, it)
						end
					end
				else
					for _, it in balance.MONETIZATION do
						if it.category == "cosmetic" then
							if
								(selectedShopTab == "skins" and it.cosmeticSlot == "skin")
								or (selectedShopTab == "trails" and it.cosmeticSlot ~= "skin")
							then
								table.insert(itemsToShow, it)
							end
						end
					end
				end

				local filteredItems: { { [string]: any } } = {}
				for _, it in itemsToShow do
					local fSlot = tostring(it.cosmeticSlot or "skin")
					local fCid = tostring(it.cosmeticId or "")
					local keep = shopFilterMode == "all"
						or (shopFilterMode == "owned" and CosmeticShop.isOwned(profile, fSlot, fCid))
						or (
							shopFilterMode == "equipped"
							and CosmeticShop.isEquipped(profile, fSlot, fCid)
						)
					if keep then
						table.insert(filteredItems, it)
					end
				end

				-- FP5 items 180/186/194/199: Cosmetic Collection progress bar
				-- with the next free milestone reward, the Randomize-equipped
				-- toggle, the VIP daily bonus chest, and the Wishlist /
				-- Next Milestone Skin goal tracker (all style-only).
				local collectionProg = CosmeticShop.collectionProgress(profile)
				local collectCard = Instance.new("Frame")
				collectCard.Name = "CosmeticCollectionCard"
				collectCard.LayoutOrder = 1
				collectCard.Size = UDim2.new(1, 0, 0, 96)
				collectCard.BackgroundColor3 = C.CARD_DARK
				collectCard.ZIndex = 19
				collectCard.Parent = drawerBody
				UiTheme.styleCard(collectCard, C.GOLD, 12, 1.5)
				local collectLbl = Instance.new("TextLabel")
				collectLbl.Name = "CollectionProgressText"
				collectLbl.Size = UDim2.new(1, -16, 0, 20)
				collectLbl.Position = UDim2.fromOffset(8, 4)
				collectLbl.BackgroundTransparency = 1
				collectLbl.Font = UiTheme.FONT_DISPLAY
				collectLbl.Text = "COLLECTION: " .. collectionProg.text
				collectLbl.TextColor3 = C.GOLD
				collectLbl.TextSize = 14
				collectLbl.TextXAlignment = Enum.TextXAlignment.Left
				collectLbl.ZIndex = 20
				collectLbl.Parent = collectCard
				local collectBarBg = Instance.new("Frame")
				collectBarBg.Name = "CollectionProgressBar"
				collectBarBg.Size = UDim2.new(1, -16, 0, 10)
				collectBarBg.Position = UDim2.fromOffset(8, 26)
				collectBarBg.BackgroundColor3 = C.CARD_ROW
				collectBarBg.ZIndex = 20
				collectBarBg.Parent = collectCard
				UiTheme.addCorner(collectBarBg, 5)
				local collectBarFill = Instance.new("Frame")
				collectBarFill.Name = "CollectionProgressFill"
				collectBarFill.Size =
					UDim2.fromScale(math.clamp(collectionProg.fraction, 0.02, 1), 1)
				collectBarFill.BackgroundColor3 = C.GOLD
				collectBarFill.BorderSizePixel = 0
				collectBarFill.ZIndex = 21
				collectBarFill.Parent = collectBarBg
				UiTheme.addCorner(collectBarFill, 5)
				local nextCollect = CosmeticShop.nextCollectionMilestone(profile)
				local wishStatus = CosmeticShop.wishlistStatus(profile)
				local goalText = ""
				if wishStatus.itemId ~= "" then
					goalText = "PINNED GOAL: "
						.. wishStatus.name
						.. (if wishStatus.owned then " (owned!)" else "")
				else
					local nextSkin = CosmeticShop.nextMilestoneSkin(profile)
					if nextSkin ~= nil then
						goalText = string.format(
							"NEXT SKIN GOAL: %s (%d/%d %s)",
							nextSkin.name,
							math.floor(nextSkin.value),
							math.floor(nextSkin.target),
							nextSkin.metric
						)
					else
						goalText = "All Mastery + Milestone skins owned!"
					end
				end
				local collectSub = Instance.new("TextLabel")
				collectSub.Name = "CollectionNextText"
				collectSub.Size = UDim2.new(1, -16, 0, 28)
				collectSub.Position = UDim2.fromOffset(8, 38)
				collectSub.BackgroundTransparency = 1
				collectSub.Font = UiTheme.FONT_BOLD
				collectSub.Text = goalText
					.. " | Next reward at "
					.. (
						if nextCollect ~= nil
							then string.format(
								"%d owned (+%s RBL)",
								nextCollect.owned,
								UiTheme.formatNumber(nextCollect.rewardRubble)
							)
							else "COLLECTION COMPLETE!"
					)
				collectSub.TextColor3 = C.TEXT_WHITE
				collectSub.TextSize = 11
				collectSub.TextWrapped = true
				collectSub.TextXAlignment = Enum.TextXAlignment.Left
				collectSub.ZIndex = 20
				collectSub.Parent = collectCard
				local randomizeOn = profile.RandomizeCosmetics == true
				local canRandomize = CosmeticShop.canRandomizeCosmetics(profile)
				local randomizeBtn = Instance.new("TextButton")
				randomizeBtn.Name = "RandomizeCosmeticsButton"
				randomizeBtn.Size = UDim2.new(0.48, -4, 0, 24)
				randomizeBtn.Position = UDim2.fromOffset(8, 68)
				randomizeBtn.Font = UiTheme.FONT_DISPLAY
				randomizeBtn.Text = if randomizeOn
					then "RANDOMIZE LOOK: ON"
					elseif canRandomize then "RANDOMIZE LOOK: OFF"
					else "RANDOMIZE (OWN 5+)"
				randomizeBtn.TextColor3 = C.TEXT_WHITE
				randomizeBtn.TextSize = 11
				randomizeBtn.ZIndex = 20
				randomizeBtn.Parent = collectCard
				UiTheme.styleButton(
					randomizeBtn,
					if randomizeOn then C.GOLD else C.CYAN_DARK,
					C.GOLD,
					8
				)
				randomizeBtn.Activated:Connect(function()
					if callbacks.onToggleRandomizeCosmetics ~= nil then
						callbacks.onToggleRandomizeCosmetics(not randomizeOn)
					end
				end)
				local vipBtn = Instance.new("TextButton")
				vipBtn.Name = "VipDailyChestButton"
				vipBtn.Size = UDim2.new(0.5, -10, 0, 24)
				vipBtn.Position = UDim2.new(0.5, 2, 0, 68)
				vipBtn.Font = UiTheme.FONT_DISPLAY
				vipBtn.Text = if profile.OwnsVIP == true
					then string.format(
						"VIP CHEST +%s RBL",
						UiTheme.formatNumber(CosmeticShop.VIP_DAILY_BONUS_RUBBLE)
					)
					else "VIP CHEST: VIP PASS"
				vipBtn.TextColor3 = C.TEXT_WHITE
				vipBtn.TextSize = 11
				vipBtn.ZIndex = 20
				vipBtn.Parent = collectCard
				UiTheme.styleButton(vipBtn, C.CYAN_DARK, C.GOLD, 8)
				vipBtn.Activated:Connect(function()
					if profile.OwnsVIP == true then
						if callbacks.onClaimVipDaily ~= nil then
							callbacks.onClaimVipDaily()
						end
					else
						callbacks.onNotice(
							"The VIP Pass unlocks an animated VIP tag, gold pad trim and a daily Rubble chest!"
						)
					end
				end)

				-- FP5 item 191: Daily Pedestal Combo Bundle at 20% off the
				-- three individual Robux prices (featured pedestals only).
				if selectedShopTab == "featured" then
					local bundle = CosmeticShop.comboBundle()
					local bundleCard = Instance.new("Frame")
					bundleCard.Name = "ComboBundleCard"
					bundleCard.LayoutOrder = 2
					bundleCard.Size = UDim2.new(1, 0, 0, 54)
					bundleCard.BackgroundColor3 = C.CARD_DARK
					bundleCard.ZIndex = 19
					bundleCard.Parent = drawerBody
					UiTheme.styleCard(bundleCard, C.CRIMSON, 12, 1.5)
					local bundleLbl = Instance.new("TextLabel")
					bundleLbl.Name = "ComboBundleText"
					bundleLbl.Size = UDim2.new(0.72, -8, 0, 46)
					bundleLbl.Position = UDim2.fromOffset(10, 4)
					bundleLbl.BackgroundTransparency = 1
					bundleLbl.Font = UiTheme.FONT_DISPLAY
					bundleLbl.Text = string.format(
						"%s -%d%%! %d R$ (was %d R$)",
						string.upper(bundle.name),
						bundle.discountPct,
						CosmeticShop.comboBundlePrice(),
						CosmeticShop.comboBundleIndividualTotal()
					)
					bundleLbl.TextColor3 = C.TEXT_WHITE
					bundleLbl.TextSize = 13
					bundleLbl.TextWrapped = true
					bundleLbl.TextXAlignment = Enum.TextXAlignment.Left
					bundleLbl.ZIndex = 20
					bundleLbl.Parent = bundleCard
					local bundleBtn = Instance.new("TextButton")
					bundleBtn.Name = "ComboBundleButton"
					bundleBtn.Size = UDim2.new(0.26, -8, 0, 38)
					bundleBtn.Position = UDim2.new(0.72, 0, 0.5, -19)
					bundleBtn.Font = UiTheme.FONT_DISPLAY
					bundleBtn.Text = UiTheme.formatRobux(CosmeticShop.comboBundlePrice())
					bundleBtn.TextColor3 = C.TEXT_WHITE
					bundleBtn.TextSize = 13
					bundleBtn.ZIndex = 20
					bundleBtn.Parent = bundleCard
					UiTheme.styleRobuxButton(bundleBtn, 10)
					bundleBtn.Activated:Connect(function()
						UiTheme.promptMonetizationItem(bundle.id, callbacks.onNotice, bundleBtn)
					end)
				end

				-- Row 200: ALL / OWNED / EQUIPPED filter bar.
				local filterBar = Instance.new("Frame")
				filterBar.Name = "CosmeticFilterBar"
				filterBar.LayoutOrder = 3
				filterBar.Size = UDim2.new(1, 0, 0, 34)
				filterBar.BackgroundTransparency = 1
				filterBar.ZIndex = 19
				filterBar.Parent = drawerBody
				local fbLayout = Instance.new("UIListLayout")
				fbLayout.FillDirection = Enum.FillDirection.Horizontal
				fbLayout.Padding = UDim.new(0, 6)
				fbLayout.Parent = filterBar
				local filterDefs: { { mode: CosmeticShop.CosmeticFilterMode, label: string } } = {
					{ mode = "all", label = "ALL" },
					{ mode = "owned", label = "OWNED" },
					{ mode = "equipped", label = "EQUIPPED" },
				}
				for _, fDef in filterDefs do
					local fBtn = Instance.new("TextButton")
					fBtn.Name = "CosmeticFilter_" .. fDef.mode
					fBtn.Size = UDim2.fromScale(0.325, 1)
					fBtn.Font = UiTheme.FONT_DISPLAY
					fBtn.Text = fDef.label
					fBtn.TextColor3 = C.TEXT_WHITE
					fBtn.TextSize = 12
					fBtn.ZIndex = 20
					fBtn.Parent = filterBar
					UiTheme.styleButton(
						fBtn,
						if shopFilterMode == fDef.mode then C.CYAN_DARK else C.CARD_ROW,
						if shopFilterMode == fDef.mode then C.GOLD else C.BORDER_SUBTLE,
						8
					)
					local capMode = fDef.mode :: CosmeticShop.CosmeticFilterMode
					fBtn.Activated:Connect(function()
						shopFilterMode = capMode
						refreshDrawerContent()
					end)
				end

				if #filteredItems == 0 then
					local emptyLbl = Instance.new("TextLabel")
					emptyLbl.Name = "CosmeticFilterEmpty"
					emptyLbl.LayoutOrder = 3
					emptyLbl.Size = UDim2.new(1, 0, 0, 48)
					emptyLbl.BackgroundTransparency = 1
					emptyLbl.Font = UiTheme.FONT_BOLD
					emptyLbl.Text = if shopFilterMode == "equipped"
						then "Nothing equipped yet - tap EQUIP on anything you own!"
						elseif
							shopFilterMode == "owned"
						then "No cosmetics owned yet - earn milestone cosmetics or visit the pedestals!"
						else "No cosmetics here yet."
					emptyLbl.TextColor3 = C.TEXT_MUTED
					emptyLbl.TextSize = 13
					emptyLbl.TextWrapped = true
					emptyLbl.ZIndex = 20
					emptyLbl.Parent = drawerBody
				else
					local weekKey = os.date("!%Y-W%W")
					local gridFrame = Instance.new("Frame")
					gridFrame.Name = "CosmeticGrid"
					gridFrame.LayoutOrder = 4
					gridFrame.Size =
						UDim2.new(1, 0, 0, CosmeticShop.gridContentHeightPx(#filteredItems))
					gridFrame.BackgroundTransparency = 1
					gridFrame.ZIndex = 19
					gridFrame.Parent = drawerBody
					local grid = Instance.new("UIGridLayout")
					grid.CellSize = UDim2.new(0.485, 0, 0, CosmeticShop.GRID_CARD_HEIGHT_PX)
					grid.CellPadding = UDim2.fromOffset(
						CosmeticShop.GRID_CARD_GAP_PX,
						CosmeticShop.GRID_CARD_GAP_PX
					)
					grid.SortOrder = Enum.SortOrder.LayoutOrder
					grid.Parent = gridFrame

					for idx, item in filteredItems do
						local slotKey = tostring(item.cosmeticSlot or "skin")
						local cid = tostring(item.cosmeticId or "")
						local itemId = tostring(item.id or "")
						local vis = SLOT_VISUALS[slotKey] or SLOT_VISUALS.skin
						local price = math.floor((item.priceRobux :: number?) or 49)
						local rarityName, rarityCol, rarityStroke = getRarityMeta(item)
						local owned = isCosmeticOwned(slotKey, cid)
						local equipped = isCosmeticEquipped(slotKey, cid)

						local card = Instance.new("Frame")
						card.Name = "CosmeticCard"
						card.LayoutOrder = idx
						card.Size = UDim2.new(0.485, 0, 0, CosmeticShop.GRID_CARD_HEIGHT_PX)
						card.BackgroundColor3 = C.CARD_DARK
						card.ZIndex = 19
						card.Parent = gridFrame
						UiTheme.styleCard(card, rarityCol, 12, rarityStroke)

						-- FP5 item 188: tiny Rarity Shine sweep on Epic+ cards.
						local shineSpec =
							CosmeticShop.rarityShineForItem(item :: balance.MonetizationItem)
						if shineSpec.eligible then
							card.ClipsDescendants = true
							local shineFrame = Instance.new("Frame")
							shineFrame.Name = "RarityShine"
							shineFrame.Size = UDim2.fromScale(0.14, 1.15)
							shineFrame.Position = UDim2.fromScale(-0.18, -0.05)
							shineFrame.Rotation = 18
							shineFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
							shineFrame.BackgroundTransparency = 0.78
							shineFrame.BorderSizePixel = 0
							shineFrame.Active = false
							shineFrame.ZIndex = 22
							shineFrame.Parent = card
							table.insert(rarityShineFrames, {
								frame = shineFrame,
								delaySeconds = shineSpec.delaySeconds,
								sweepSeconds = shineSpec.sweepSeconds,
							})
						end

						-- FP5 item 199: Wishlist / Pin tracker button.
						local pinnedItem = profile.WishlistItemId == itemId
						local pinBtn = Instance.new("TextButton")
						pinBtn.Name = "WishlistPinButton"
						pinBtn.Size = UDim2.fromOffset(48, 20)
						pinBtn.Position = UDim2.new(1, -54, 0, 6)
						pinBtn.Font = UiTheme.FONT_DISPLAY
						pinBtn.Text = if pinnedItem then "PINNED" else "PIN"
						pinBtn.TextColor3 = C.TEXT_WHITE
						pinBtn.TextSize = 10
						pinBtn.ZIndex = 22
						pinBtn.Parent = card
						UiTheme.styleButton(
							pinBtn,
							if pinnedItem then C.GOLD else C.CARD_ROW,
							C.GOLD,
							6
						)
						local capPinId = itemId
						local capPinned = pinnedItem
						pinBtn.Activated:Connect(function()
							if callbacks.onSetWishlist ~= nil then
								callbacks.onSetWishlist(if capPinned then "" else capPinId)
							end
						end)

						buildCosmeticViewport(
							card,
							slotKey,
							cid,
							rarityCol,
							UDim2.fromOffset(60, 56),
							UDim2.fromOffset(6, 6),
							false
						)

						local nameLbl = Instance.new("TextLabel")
						nameLbl.Size = UDim2.new(1, -78, 0, 30)
						nameLbl.Position = UDim2.fromOffset(72, 6)
						nameLbl.BackgroundTransparency = 1
						nameLbl.Font = UiTheme.FONT_DISPLAY
						nameLbl.Text = string.upper(tostring(item.name or "COSMETIC"))
						nameLbl.TextColor3 = C.TEXT_WHITE
						nameLbl.TextSize = 13
						nameLbl.TextScaled = true
						nameLbl.TextWrapped = true
						nameLbl.TextXAlignment = Enum.TextXAlignment.Left
						nameLbl.ZIndex = 20
						nameLbl.Parent = card

						local rarLbl = Instance.new("TextLabel")
						rarLbl.Size = UDim2.new(1, -78, 0, 16)
						rarLbl.Position = UDim2.fromOffset(72, 38)
						rarLbl.BackgroundTransparency = 1
						rarLbl.Font = UiTheme.FONT_BOLD
						local popText, _popPct = CosmeticShop.popularityBadge(itemId)
						rarLbl.Text = string.format("%s - %s", rarityName, vis.label)
						if popText ~= "" then
							rarLbl.Text ..= " - " .. popText
						end
						rarLbl.TextColor3 = rarityCol
						rarLbl.TextSize = 11
						rarLbl.TextTruncate = Enum.TextTruncate.AtEnd
						rarLbl.TextXAlignment = Enum.TextXAlignment.Left
						rarLbl.ZIndex = 20
						rarLbl.Parent = card

						-- Row 213: NEW! badge on Live-Ops pack cosmetics.
						local newLbl = Instance.new("TextLabel")
						newLbl.Name = "NewBadge"
						newLbl.Size = UDim2.fromOffset(46, 15)
						newLbl.Position = UDim2.fromOffset(72, 56)
						newLbl.BackgroundColor3 = C.GOLD
						newLbl.Font = UiTheme.FONT_DISPLAY
						newLbl.Text = "NEW!"
						newLbl.TextColor3 = C.TEXT_DARK
						newLbl.TextSize = 10
						newLbl.Visible = CosmeticShop.isNewLiveOpsItem(itemId)
						newLbl.ZIndex = 21
						newLbl.Parent = card
						UiTheme.addCorner(newLbl, 4)

						-- Row 210: LIMITED/FEATURED tag on this week's pick.
						local featLbl = Instance.new("TextLabel")
						featLbl.Name = "FeaturedBadge"
						featLbl.Size = UDim2.fromOffset(76, 15)
						featLbl.Position = UDim2.fromOffset(if newLbl.Visible then 122 else 72, 56)
						featLbl.BackgroundColor3 = C.CRIMSON
						featLbl.Font = UiTheme.FONT_DISPLAY
						featLbl.Text = "FEATURED"
						featLbl.TextColor3 = C.TEXT_WHITE
						featLbl.TextSize = 10
						featLbl.Visible = CosmeticShop.isFeaturedLimited(itemId, weekKey)
						featLbl.ZIndex = 21
						featLbl.Parent = card
						UiTheme.addCorner(featLbl, 4)

						local stateLbl = Instance.new("TextLabel")
						stateLbl.Size = UDim2.new(1, -78, 0, 16)
						stateLbl.Position = UDim2.fromOffset(72, 74)
						stateLbl.BackgroundTransparency = 1
						stateLbl.Font = UiTheme.FONT_BOLD
						stateLbl.Text = if equipped
							then "EQUIPPED"
							elseif owned then "OWNED - ready to equip!"
							else vis.label
						stateLbl.TextColor3 = if equipped then C.GOLD else C.TEXT_MUTED
						stateLbl.TextSize = 10
						stateLbl.TextTruncate = Enum.TextTruncate.AtEnd
						stateLbl.TextXAlignment = Enum.TextXAlignment.Left
						stateLbl.ZIndex = 20
						stateLbl.Parent = card

						local btnY = CosmeticShop.GRID_CARD_HEIGHT_PX - 36

						local previewBtn = Instance.new("TextButton")
						previewBtn.Name = "PreviewCosmetic"
						previewBtn.Size = UDim2.new(0.46, -8, 0, 30)
						previewBtn.Position = UDim2.fromOffset(6, btnY)
						previewBtn.Font = UiTheme.FONT_DISPLAY
						previewBtn.Text = if slotKey == "audio_fx" then "HEAR" else "PREVIEW"
						previewBtn.TextColor3 = C.TEXT_WHITE
						previewBtn.TextSize = 12
						previewBtn.ZIndex = 20
						previewBtn.Parent = card
						UiTheme.styleButton(previewBtn, C.CYAN_DARK, C.CYAN, 8)
						local capItem = item
						previewBtn.Activated:Connect(function()
							activePreviewItem = capItem
							refreshDrawerContent()
						end)

						local buyBtn = Instance.new("TextButton")
						buyBtn.Name = "BuyOrEquipCosmetic"
						buyBtn.Size = UDim2.new(0.46, -8, 0, 30)
						buyBtn.Position = UDim2.new(0.54, 0, 0, btnY)
						buyBtn.Font = UiTheme.FONT_DISPLAY
						buyBtn.TextSize = 12
						buyBtn.ZIndex = 20
						buyBtn.Parent = card

						if equipped then
							buyBtn.Text = "EQUIPPED"
							buyBtn.TextColor3 = C.TEXT_DARK
							buyBtn.Active = false
							UiTheme.styleButton(buyBtn, C.GOLD, C.TEXT_WHITE, 8)
						elseif owned then
							buyBtn.Text = "EQUIP"
							buyBtn.TextColor3 = C.TEXT_WHITE
							UiTheme.styleButton(buyBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 8)
							buyBtn.Activated:Connect(function()
								if callbacks.onEquipCosmetic ~= nil then
									callbacks.onEquipCosmetic(slotKey, cid)
								end
							end)
						else
							buyBtn.Text =
								UiTheme.formatRobux(UiTheme.getDisplayPriceRobux(itemId, price))
							buyBtn.TextColor3 = C.TEXT_WHITE
							UiTheme.styleRobuxButton(buyBtn, 8)
							buyBtn.Activated:Connect(function()
								UiTheme.promptMonetizationItem(itemId, callbacks.onNotice, buyBtn)
							end)
						end
					end
				end
			end
		elseif activeDrawerName == "cotd" then
			-- FP4 row 207: dedicated Daily Course pre-launch modal — seed
			-- name, your best today, threshold reward, global top 10, and
			-- one big FLY button. (No longer crammed into Contracts.)
			drawerTitle.Text = "COURSE OF THE DAY"
			local todayStr = if type(lastState.cotdDate) == "string"
				then lastState.cotdDate
				else os.date("!%Y-%m-%d")
			local seedNum = if type(lastState.cotdSeed) == "number"
				then math.floor(lastState.cotdSeed)
				else CanyonGenerator.dailySeedForDate(todayStr)

			local seedCard = Instance.new("Frame")
			seedCard.Name = "DailyCourseSeedCard"
			seedCard.LayoutOrder = 1
			seedCard.Size = UDim2.new(1, 0, 0, 92)
			seedCard.BackgroundColor3 = Color3.fromRGB(36, 28, 18)
			seedCard.ZIndex = 19
			seedCard.Parent = drawerBody
			UiTheme.styleCard(seedCard, C.ORANGE, 12, 2)

			local seedLbl = Instance.new("TextLabel")
			seedLbl.Size = UDim2.new(1, -24, 0, 24)
			seedLbl.Position = UDim2.fromOffset(12, 8)
			seedLbl.BackgroundTransparency = 1
			seedLbl.Font = UiTheme.FONT_ARCADE
			seedLbl.Text = Retention.dailyCourseName(todayStr, seedNum)
				.. " • "
				.. CosmeticShop.cotdSeedLabel(todayStr, seedNum)
			seedLbl.TextColor3 = C.GOLD
			seedLbl.TextSize = 16
			seedLbl.TextXAlignment = Enum.TextXAlignment.Left
			seedLbl.ZIndex = 20
			seedLbl.Parent = seedCard

			local partRewarded = profile.CotDParticipationRewardedDate == todayStr
			local seedInfo = Instance.new("TextLabel")
			seedInfo.Size = UDim2.new(1, -24, 0, 52)
			seedInfo.Position = UDim2.fromOffset(12, 36)
			seedInfo.BackgroundTransparency = 1
			seedInfo.Font = UiTheme.FONT_BOLD
			seedInfo.Text = string.format(
				"Your Best Today: %sm - Daily Goal: %s pts (+%s) - Beat %sm today for +%s%s",
				UiTheme.formatNumber((profile.CotDBestDistance :: number?) or 0),
				UiTheme.formatNumber(balance.COTD.DAILY_SCORE_THRESHOLD),
				UiTheme.formatRubbleDelta(balance.COTD.DAILY_THRESHOLD_RUBBLE),
				UiTheme.formatNumber(balance.COTD.PARTICIPATION_DISTANCE_METERS),
				UiTheme.formatRubbleDelta(balance.COTD.PARTICIPATION_RUBBLE),
				if partRewarded then " (claimed today)" else ""
			)
			seedInfo.TextColor3 = C.TEXT_WHITE
			seedInfo.TextSize = 12
			seedInfo.TextWrapped = true
			seedInfo.TextXAlignment = Enum.TextXAlignment.Left
			seedInfo.ZIndex = 20
			seedInfo.Text = seedInfo.Text .. " - " .. formatDailyCountdown()
			-- FP5 item 230: live pilots + percentile + medal targets.
			local pilotsNow = if type(lastState.cotdPilotsToday) == "number"
				then math.floor(lastState.cotdPilotsToday :: number)
				else 0
			local percentileNow = if type(lastState.cotdPercentileText) == "string"
				then lastState.cotdPercentileText :: string
				else "Fly today to set your rank!"
			seedInfo.Text = seedInfo.Text
				.. "\n"
				.. Retention.pilotsTodayText(pilotsNow)
				.. " • "
				.. percentileNow
				.. "\n"
				.. Retention.dailyMedalText()
			seedInfo.Parent = seedCard

			local topHead = Instance.new("TextLabel")
			topHead.Name = "CotDTop10Header"
			topHead.LayoutOrder = 2
			topHead.Size = UDim2.new(1, 0, 0, 22)
			topHead.BackgroundTransparency = 1
			topHead.Font = UiTheme.FONT_DISPLAY
			topHead.Text = "TODAY'S TOP 10"
			topHead.TextColor3 = C.GOLD
			topHead.TextSize = 14
			topHead.TextXAlignment = Enum.TextXAlignment.Left
			topHead.ZIndex = 20
			topHead.Parent = drawerBody

			local top10 = if type(lastState.cotdTop10) == "table" then lastState.cotdTop10 else {}
			if #top10 == 0 then
				local emptyTop = Instance.new("TextLabel")
				emptyTop.LayoutOrder = 3
				emptyTop.Size = UDim2.new(1, 0, 0, 36)
				emptyTop.BackgroundTransparency = 1
				emptyTop.Font = UiTheme.FONT_BOLD
				emptyTop.Text = "No Daily Course runs yet today - set the pace!"
				emptyTop.TextColor3 = C.TEXT_MUTED
				emptyTop.TextSize = 13
				emptyTop.ZIndex = 20
				emptyTop.Parent = drawerBody
			else
				for rank, entry in top10 do
					if type(entry) == "table" then
						local row = Instance.new("Frame")
						row.Name = "CotDTopRow"
						row.LayoutOrder = 2 + rank
						row.Size = UDim2.new(1, 0, 0, 28)
						row.BackgroundColor3 = if rank == 1
							then Color3.fromRGB(52, 42, 14)
							else C.CARD_DARK
						row.ZIndex = 19
						row.Parent = drawerBody
						UiTheme.styleCard(row, if rank == 1 then C.GOLD else C.BORDER_SUBTLE, 8, 1)
						local dist = math.floor((entry.distance :: number?) or 0)
						local score = math.floor((entry.score :: number?) or 0)
						local rowLbl = Instance.new("TextLabel")
						rowLbl.Size = UDim2.new(1, -20, 1, 0)
						rowLbl.Position = UDim2.fromOffset(10, 0)
						rowLbl.BackgroundTransparency = 1
						rowLbl.Font = UiTheme.FONT_BOLD
						rowLbl.Text = if dist > 0
							then string.format(
								"#%d  %s - %s pts (%sm)",
								rank,
								tostring(entry.name or "Player"),
								UiTheme.formatNumber(score),
								UiTheme.formatNumber(dist)
							)
							else string.format(
								"#%d  %s - %s pts",
								rank,
								tostring(entry.name or "Player"),
								UiTheme.formatNumber(score)
							)
						rowLbl.TextColor3 = if rank == 1 then C.GOLD else C.TEXT_WHITE
						rowLbl.TextSize = 13
						rowLbl.TextXAlignment = Enum.TextXAlignment.Left
						rowLbl.ZIndex = 20
						rowLbl.Parent = row
					end
				end
			end

			buildLoanerCorePicker(drawerBody, 98)

			local flyBtn = Instance.new("TextButton")
			flyBtn.Name = "FlyDailyCourseModalBtn"
			flyBtn.LayoutOrder = 99
			flyBtn.Size = UDim2.new(1, 0, 0, 48)
			flyBtn.Font = UiTheme.FONT_ARCADE
			flyBtn.Text = "FLY DAILY COURSE (MAXED LOANER)"
			flyBtn.TextColor3 = C.TEXT_WHITE
			flyBtn.TextSize = 16
			flyBtn.ZIndex = 20
			flyBtn.Parent = drawerBody
			UiTheme.styleButton(flyBtn, C.ORANGE, C.GOLD, 10)
			UiTheme.addTextStroke(flyBtn, 2)
			flyBtn.Activated:Connect(function()
				closeDrawer()
				callbacks.onLaunchCotD(selectedLoanerCore)
			end)
		elseif activeDrawerName == "starter" then
			-- Fix Pass 4 rows 11/12/20: Starter Pack 3D preview modal with the
			-- exact contents, gold framing, buy + gift actions.
			drawerTitle.Text = "STARTER PACK — ONE-TIME"
			local starterItem = balance.MONETIZATION.prod_starter_pack
			local starterPrice = UiTheme.getDisplayPriceRobux("prod_starter_pack")

			local stage = Instance.new("Frame")
			stage.Name = "StarterPreviewStage"
			stage.LayoutOrder = 1
			stage.Size = UDim2.new(1, 0, 0, 190)
			stage.BackgroundColor3 = C.CARD_DARK
			stage.ZIndex = 19
			stage.Parent = drawerBody
			UiTheme.styleCard(stage, C.GOLD, 14, 2.5)

			buildCosmeticViewport(
				stage,
				"skin",
				balance.STARTER_PACK.SKIN_ID,
				C.GOLD,
				UDim2.new(0.55, -16, 1, -20),
				UDim2.fromOffset(10, 10),
				true
			)

			local sTitle = Instance.new("TextLabel")
			sTitle.Size = UDim2.new(0.43, -10, 0, 28)
			sTitle.Position = UDim2.new(0.56, 0, 0, 14)
			sTitle.BackgroundTransparency = 1
			sTitle.Font = UiTheme.FONT_ARCADE
			sTitle.Text = "STARTER PACK"
			sTitle.TextColor3 = C.GOLD
			sTitle.TextSize = 18
			sTitle.TextScaled = true
			sTitle.TextXAlignment = Enum.TextXAlignment.Left
			sTitle.ZIndex = 20
			sTitle.Parent = stage

			local sContents = Instance.new("TextLabel")
			sContents.Size = UDim2.new(0.43, -10, 0, 92)
			sContents.Position = UDim2.new(0.56, 0, 0, 46)
			sContents.BackgroundTransparency = 1
			sContents.Font = UiTheme.FONT_BOLD
			local boostMinutes = math.floor(balance.STARTER_PACK.BOOST_DURATION_SECONDS / 60)
			sContents.Text = string.format(
				"• Hazard Stripe Skin\n• Flame Trail\n• %d-min 2x Rubble boost\n• %s",
				boostMinutes,
				UiTheme.formatRubble(balance.STARTER_PACK.STARTER_RUBBLE_BONUS)
			)
			sContents.TextColor3 = C.TEXT_WHITE
			sContents.TextSize = 12
			sContents.TextWrapped = true
			sContents.TextXAlignment = Enum.TextXAlignment.Left
			sContents.ZIndex = 20
			sContents.Parent = stage

			-- FP5 item 202: "3X VALUE!" side-by-side breakdown of all 4 items.
			local valueHeader = Instance.new("TextLabel")
			valueHeader.Name = "StarterValueHeader"
			valueHeader.LayoutOrder = 2
			valueHeader.Size = UDim2.new(1, 0, 0, 22)
			valueHeader.BackgroundTransparency = 1
			valueHeader.Font = UiTheme.FONT_DISPLAY
			valueHeader.Text = CurrencyFormat.STARTER_VALUE_HEADER
			valueHeader.TextColor3 = C.GOLD
			valueHeader.TextSize = 16
			valueHeader.TextXAlignment = Enum.TextXAlignment.Left
			valueHeader.ZIndex = 20
			valueHeader.Parent = drawerBody
			UiTheme.addTextStroke(valueHeader, 2)

			local valueTiles = Instance.new("Frame")
			valueTiles.Name = "StarterValueTiles"
			valueTiles.LayoutOrder = 2
			valueTiles.Size = UDim2.new(1, 0, 0, 66)
			valueTiles.BackgroundTransparency = 1
			valueTiles.ZIndex = 19
			valueTiles.Parent = drawerBody
			local valueLayout = Instance.new("UIListLayout")
			valueLayout.FillDirection = Enum.FillDirection.Horizontal
			valueLayout.Padding = UDim.new(0, 6)
			valueLayout.Parent = valueTiles
			for _, vItem in
				CurrencyFormat.starterPackValueItems(balance.STARTER_PACK.STARTER_RUBBLE_BONUS)
			do
				local tile = Instance.new("Frame")
				tile.Name = "StarterValueTile_" .. vItem.id
				tile.Size = UDim2.new(0.25, -5, 1, 0)
				tile.BackgroundColor3 = C.CARD_DARK
				tile.ZIndex = 20
				tile.Parent = valueTiles
				UiTheme.styleCard(tile, C.GOLD, 8, 1.5)
				local tileLbl = Instance.new("TextLabel")
				tileLbl.Size = UDim2.new(1, -8, 0, 36)
				tileLbl.Position = UDim2.fromOffset(4, 4)
				tileLbl.BackgroundTransparency = 1
				tileLbl.Font = UiTheme.FONT_BOLD
				tileLbl.Text = vItem.label
				tileLbl.TextColor3 = C.TEXT_WHITE
				tileLbl.TextSize = 11
				tileLbl.TextWrapped = true
				tileLbl.ZIndex = 21
				tileLbl.Parent = tile
				local tileDetail = Instance.new("TextLabel")
				tileDetail.Size = UDim2.new(1, -8, 0, 18)
				tileDetail.Position = UDim2.fromOffset(4, 42)
				tileDetail.BackgroundTransparency = 1
				tileDetail.Font = UiTheme.FONT_DISPLAY
				tileDetail.Text = vItem.detail
				tileDetail.TextColor3 = C.GOLD
				tileDetail.TextSize = 11
				tileDetail.ZIndex = 21
				tileDetail.Parent = tile
			end

			local sBuyBtn = Instance.new("TextButton")
			sBuyBtn.Name = "BuyStarterPackButton"
			sBuyBtn.Size = UDim2.new(0.41, 0, 0, 44)
			sBuyBtn.Position = UDim2.new(0.56, 0, 1, -56)
			sBuyBtn.Font = UiTheme.FONT_DISPLAY
			sBuyBtn.Text = "GET STARTER PACK — " .. UiTheme.formatRobux(starterPrice)
			sBuyBtn.TextColor3 = C.TEXT_WHITE
			sBuyBtn.TextSize = 13
			sBuyBtn.TextScaled = true
			sBuyBtn.ZIndex = 20
			sBuyBtn.Parent = stage
			UiTheme.styleRobuxButton(sBuyBtn, 10)
			UiTheme.addTextStroke(sBuyBtn, 2)
			sBuyBtn.Activated:Connect(function()
				UiTheme.promptMonetizationItem("prod_starter_pack", callbacks.onNotice, sBuyBtn)
			end)

			local sNote = Instance.new("TextLabel")
			sNote.LayoutOrder = 2
			sNote.Size = UDim2.new(1, 0, 0, 36)
			sNote.BackgroundTransparency = 1
			sNote.Font = UiTheme.FONT_BOLD
			sNote.Text = string.format(
				"One-time per account • %s • Hides forever once purchased.",
				starterItem.name
			)
			sNote.TextColor3 = C.TEXT_MUTED
			sNote.TextSize = 12
			sNote.TextWrapped = true
			sNote.ZIndex = 20
			sNote.Parent = drawerBody

			local sGiftBtn = Instance.new("TextButton")
			sGiftBtn.Name = "GiftStarterPackButton"
			sGiftBtn.LayoutOrder = 3
			sGiftBtn.Size = UDim2.new(0.48, -6, 0, 40)
			sGiftBtn.Font = UiTheme.FONT_DISPLAY
			sGiftBtn.Text = "GIFT TO FRIEND"
			sGiftBtn.TextColor3 = C.TEXT_WHITE
			sGiftBtn.TextSize = 13
			sGiftBtn.ZIndex = 20
			sGiftBtn.Parent = drawerBody
			UiTheme.styleButton(sGiftBtn, C.CYAN_DARK, C.CYAN, 10)
			sGiftBtn.Activated:Connect(function()
				pendingGiftItemId = "prod_starter_pack"
				openDrawer("gift")
			end)
		elseif activeDrawerName == "gift" then
			-- Fix Pass 4 row 20: friend picker for gifting passes / frenzy /
			-- starter pack. Game Pass gifts prompt the target player when a
			-- real product ID exists; otherwise a clean Coming Soon (row 13b).
			local giftItem = balance.MONETIZATION[pendingGiftItemId]
			local giftTitle = if giftItem ~= nil then giftItem.name else "Gift"
			drawerTitle.Text = "GIFT " .. string.upper(giftTitle)
			local ownUserId = if type(lastState.userId) == "number" then lastState.userId else 0

			local giftNote = Instance.new("TextLabel")
			giftNote.LayoutOrder = 1
			giftNote.Size = UDim2.new(1, 0, 0, 40)
			giftNote.BackgroundTransparency = 1
			giftNote.Font = UiTheme.FONT_BOLD
			giftNote.Text =
				"Pick a friend in this server. Game Pass gifts open instantly; other gifts open with Creator Hub IDs."
			giftNote.TextColor3 = C.TEXT_MUTED
			giftNote.TextSize = 12
			giftNote.TextWrapped = true
			giftNote.ZIndex = 20
			giftNote.Parent = drawerBody

			local players = if type(lastState.hubPlayers) == "table"
				then lastState.hubPlayers
				else {}
			local giftCount = 0
			for _, entry in players do
				if type(entry) == "table" then
					local targetId = if type(entry.userId) == "number" then entry.userId else 0
					local targetName = tostring(entry.name or "Friend")
					if targetId > 0 and targetId ~= ownUserId then
						giftCount += 1
						local row = Instance.new("Frame")
						row.LayoutOrder = 1 + giftCount
						row.Size = UDim2.new(1, 0, 0, 52)
						row.BackgroundColor3 = C.CARD_DARK
						row.ZIndex = 19
						row.Parent = drawerBody
						UiTheme.styleCard(row, C.CYAN, 10, 1.5)

						local nameLbl = Instance.new("TextLabel")
						nameLbl.Size = UDim2.new(0.62, -12, 1, 0)
						nameLbl.Position = UDim2.fromOffset(12, 0)
						nameLbl.BackgroundTransparency = 1
						nameLbl.Font = UiTheme.FONT_DISPLAY
						nameLbl.Text = targetName
						nameLbl.TextColor3 = C.TEXT_WHITE
						nameLbl.TextSize = 15
						nameLbl.TextXAlignment = Enum.TextXAlignment.Left
						nameLbl.ZIndex = 20
						nameLbl.Parent = row

						local giftBtn = Instance.new("TextButton")
						giftBtn.Name = "GiftToPlayerButton"
						giftBtn.Size = UDim2.new(0.30, -8, 0, 36)
						giftBtn.Position = UDim2.new(0.68, 0, 0.5, -18)
						giftBtn.Font = UiTheme.FONT_DISPLAY
						giftBtn.Text = "GIFT"
						giftBtn.TextColor3 = C.TEXT_WHITE
						giftBtn.TextSize = 13
						giftBtn.ZIndex = 20
						giftBtn.Parent = row
						UiTheme.styleRobuxButton(giftBtn, 10)
						local capItemId = pendingGiftItemId
						local capTargetId = targetId
						local capTargetName = targetName
						giftBtn.Activated:Connect(function()
							UiTheme.promptGiftMonetizationItem(
								capItemId,
								capTargetId,
								capTargetName,
								callbacks.onNotice,
								giftBtn
							)
						end)
					end
				end
			end
			if giftCount == 0 then
				local empty = Instance.new("TextLabel")
				empty.LayoutOrder = 2
				empty.Size = UDim2.new(1, 0, 0, 48)
				empty.BackgroundTransparency = 1
				empty.Font = UiTheme.FONT_BOLD
				empty.Text =
					"No friends in this server right now — gift when a friend is in the hub!"
				empty.TextColor3 = C.TEXT_MUTED
				empty.TextSize = 13
				empty.TextWrapped = true
				empty.ZIndex = 20
				empty.Parent = drawerBody
			end
		elseif activeDrawerName == "condemn" then
			-- v2.3 Rows 11, 90, 91, 92, 93: Dramatic 3D Tier 4 Rocket + 2-Column Comparison + Progress Bar + Visible CONDEMN NOW & NOT YET buttons
			drawerTitle.Text = "CONDEMN! — PRESTIGE CONFIRMATION"
			local curLvl = math.floor((profile.CondemnLevel :: number?) or 0)
			local curMult = if type(profile.CondemnMultiplier) == "number"
				then profile.CondemnMultiplier
				else 1.0
			local nextMult = curMult + 0.25
			local canDo = lastState.canCondemn == true
			local lifetimeDmg = if type(profile.LifetimeDamageDealt) == "number"
				then profile.LifetimeDamageDealt
				else 0
			local reqDmg = math.max(1, balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD * (curLvl + 1))

			-- Dramatic 3D Tier 4 Rocket with golden Condemn Aura (Row 90)
			local auraVP = Instance.new("ViewportFrame")
			auraVP.Name = "CondemnAuraPreview"
			auraVP.LayoutOrder = 1
			auraVP.Size = UDim2.new(1, 0, 0, 106)
			auraVP.BackgroundColor3 = C.CARD_DARK
			auraVP.Ambient = Color3.fromRGB(200, 210, 232)
			auraVP.LightColor = Color3.fromRGB(255, 240, 200)
			auraVP.ZIndex = 19
			auraVP.Parent = drawerBody
			UiTheme.addCorner(auraVP, 12)
			UiTheme.addStroke(auraVP, C.GOLD, 2)

			local aWorld = Instance.new("WorldModel")
			aWorld.Parent = auraVP
			local aCam = Instance.new("Camera")
			aCam.FieldOfView = 48
			aCam.CFrame = CFrame.lookAt(Vector3.new(0, 0.8, 10.5), Vector3.new(0, 0, 0))
			aCam.Parent = auraVP
			auraVP.CurrentCamera = aCam

			local t4Morph = TrackSystem.computeMorph(TrackSystem.getPresetBuild("cotd_loaner"))
			local cm, cr =
				RocketVisuals.buildModularChassis(aWorld, t4Morph, "gold", math.max(1, curLvl + 1))
			RocketVisuals.pivotModularChassis(cm, cr, CFrame.Angles(math.rad(90), 0, 0))
			-- FP4 row 208: the Condemn aura preview turntable-spins too.
			table.insert(
				previewTargets,
				{
					kind = "spin",
					key = "condemn_aura",
					model = cm,
					root = cr,
					angle = previewAngleByKey["condemn_aura"] or 0,
					t = 0,
					phase = 0,
				} :: PreviewTarget
			)

			-- 2-Column Comparison Card (Row 92)
			local compCard = Instance.new("Frame")
			compCard.LayoutOrder = 2
			compCard.Size = UDim2.new(1, 0, 0, 96)
			compCard.BackgroundColor3 = C.CARD_DARK
			compCard.ZIndex = 19
			compCard.Parent = drawerBody
			UiTheme.styleCard(compCard, C.BORDER_SUBTLE, 10, 1.5)

			local leftColLbl = Instance.new("TextLabel")
			leftColLbl.Size = UDim2.new(0.48, -10, 1, -12)
			leftColLbl.Position = UDim2.fromOffset(10, 6)
			leftColLbl.BackgroundTransparency = 1
			leftColLbl.Font = UiTheme.FONT_BOLD
			leftColLbl.Text = string.format(
				"BEFORE: %.2fx Rubble (Lv %d)\nAFTER: %.2fx Rubble (+25%% FOREVER!)\n\n↻ RESETS: Current Rubble & 4 Tracks",
				curMult,
				curLvl,
				nextMult
			)
			leftColLbl.TextColor3 = Color3.fromRGB(255, 198, 132)
			leftColLbl.TextSize = 12
			leftColLbl.TextWrapped = true
			leftColLbl.TextXAlignment = Enum.TextXAlignment.Left
			leftColLbl.ZIndex = 20
			leftColLbl.Parent = compCard

			local rightColLbl = Instance.new("TextLabel")
			rightColLbl.Size = UDim2.new(0.48, -10, 1, -12)
			rightColLbl.Position = UDim2.new(0.52, 0, 0, 6)
			rightColLbl.BackgroundTransparency = 1
			rightColLbl.Font = UiTheme.FONT_BOLD
			rightColLbl.Text =
				"✓ KEPT FOREVER:\n• All Skins, Trails & Shatter FX\n• Build Loadouts & Contracts\n• Personal Bests & Condemn Aura"
			rightColLbl.TextColor3 = Color3.fromRGB(168, 255, 198)
			rightColLbl.TextSize = 12
			rightColLbl.TextWrapped = true
			rightColLbl.TextXAlignment = Enum.TextXAlignment.Left
			rightColLbl.ZIndex = 20
			rightColLbl.Parent = compCard

			-- Exact lifetime damage progress bar when locked (Row 93)
			if not canDo then
				local reqBarCard = Instance.new("Frame")
				reqBarCard.LayoutOrder = 3
				reqBarCard.Size = UDim2.new(1, 0, 0, 58)
				reqBarCard.BackgroundColor3 = C.CARD_ROW
				reqBarCard.ZIndex = 19
				reqBarCard.Parent = drawerBody
				UiTheme.addCorner(reqBarCard, 8)
				local reqTxt = Instance.new("TextLabel")
				reqTxt.Size = UDim2.new(1, -16, 0, 16)
				reqTxt.Position = UDim2.fromOffset(8, 3)
				reqTxt.BackgroundTransparency = 1
				reqTxt.Font = UiTheme.FONT_BOLD
				reqTxt.Text = string.format(
					"LIFETIME DAMAGE TO UNLOCK: %s / %s",
					UiTheme.formatNumber(lifetimeDmg),
					UiTheme.formatNumber(reqDmg)
				)
				reqTxt.TextColor3 = C.GOLD
				reqTxt.TextSize = 11
				reqTxt.ZIndex = 20
				reqTxt.Parent = reqBarCard
				local rBg = Instance.new("Frame")
				rBg.Size = UDim2.new(1, -16, 0, 8)
				rBg.Position = UDim2.fromOffset(8, 24)
				rBg.BackgroundColor3 = C.BG_DARK
				rBg.ClipsDescendants = true
				rBg.ZIndex = 20
				rBg.Parent = reqBarCard
				UiTheme.addCorner(rBg, 4)
				local reqRuns = balance.CONDEMN.MIN_LIFETIME_RUNS * (curLvl + 1)
				local lifetimeRuns = math.floor((profile.LifetimeRuns :: number?) or 0)
				local reqRunsTxt = Instance.new("TextLabel")
				reqRunsTxt.Size = UDim2.new(1, -16, 0, 16)
				reqRunsTxt.Position = UDim2.fromOffset(8, 36)
				reqRunsTxt.BackgroundTransparency = 1
				reqRunsTxt.Font = UiTheme.FONT_BOLD
				reqRunsTxt.Text = string.format(
					"RUNS TO UNLOCK: %s / %s (about 45-60 min of play)",
					UiTheme.formatNumber(lifetimeRuns),
					UiTheme.formatNumber(reqRuns)
				)
				reqRunsTxt.TextColor3 = C.GOLD
				reqRunsTxt.TextSize = 11
				reqRunsTxt.ZIndex = 20
				reqRunsTxt.Parent = reqBarCard
				local rFill = Instance.new("Frame")
				rFill.Size = UDim2.fromScale(math.clamp(lifetimeDmg / reqDmg, 0, 1), 1)
				rFill.BackgroundColor3 = C.GOLD
				rFill.BorderSizePixel = 0
				rFill.ZIndex = 21
				rFill.Parent = rBg
				UiTheme.addCorner(rFill, 4)
			end

			-- Always-visible CONDEMN NOW + NOT YET button row (Rows 11 & 91)
			local btnRow = Instance.new("Frame")
			btnRow.Name = "CondemnActionRow"
			btnRow.LayoutOrder = 4
			btnRow.Size = UDim2.new(1, 0, 0, 50)
			btnRow.BackgroundTransparency = 1
			btnRow.ZIndex = 19
			btnRow.Parent = drawerBody

			local confirmBtn = Instance.new("TextButton")
			confirmBtn.Name = "ConfirmCondemnButton"
			confirmBtn.Size = UDim2.fromScale(0.64, 1)
			confirmBtn.Font = UiTheme.FONT_ARCADE
			confirmBtn.Text = if canDo
				then "CONDEMN NOW (+25% FOREVER)"
				else "LOCKED — DEAL MORE DAMAGE"
			confirmBtn.TextColor3 = if canDo then C.TEXT_DARK else C.TEXT_MUTED
			confirmBtn.TextSize = 15
			confirmBtn.TextScaled = true
			confirmBtn.ZIndex = 20
			confirmBtn.Parent = btnRow
			UiTheme.styleButton(confirmBtn, if canDo then C.GOLD else C.CARD_ROW, C.GOLD, 10)
			confirmBtn.Activated:Connect(function()
				closeDrawer()
				callbacks.onCondemn()
			end)

			local cancelBtn = Instance.new("TextButton")
			cancelBtn.Name = "CancelCondemnButton"
			cancelBtn.Size = UDim2.fromScale(0.33, 1)
			cancelBtn.Position = UDim2.fromScale(0.67, 0)
			cancelBtn.Font = UiTheme.FONT_DISPLAY
			cancelBtn.Text = "CANCEL"
			cancelBtn.TextColor3 = C.TEXT_WHITE
			cancelBtn.TextSize = 15
			cancelBtn.ZIndex = 20
			cancelBtn.Parent = btnRow
			UiTheme.styleButton(cancelBtn, C.CARD_ROW, C.BORDER_SUBTLE, 10)
			cancelBtn.Activated:Connect(closeDrawer)
		elseif activeDrawerName == "races" then
			-- FP4 Section 3 (rows 67-73/79): live party lobby with build-mode and
			-- format pills, party members, server invites, ready + backfill
			-- toggles, join-existing-queue, and the three launch buttons.
			drawerTitle.Text = "SHARED-COURSE MULTIPLAYER RACES"
			local raceLobby = if type(lastState.raceLobby) == "table"
				then lastState.raceLobby
				else {}
			local myUserId = if type(lastState.userId) == "number" then lastState.userId else 0
			local hubList = if type(lastState.hubPlayers) == "table"
				then lastState.hubPlayers
				else {}

			local modeBtn = Instance.new("TextButton")
			modeBtn.Name = "RaceBuildModeToggle"
			modeBtn.LayoutOrder = 1
			modeBtn.Size = UDim2.new(1, 0, 0, 42)
			modeBtn.Font = UiTheme.FONT_DISPLAY
			modeBtn.Text = if raceOpenBuilds
				then "BUILD MODE: OPEN BUILDS (Your Upgraded Rocket)"
				else "BUILD MODE: EQUALIZED LOANERS (Fair Quick-Match)"
			modeBtn.TextColor3 = C.TEXT_WHITE
			modeBtn.TextSize = 13
			modeBtn.ZIndex = 19
			modeBtn.Parent = drawerBody
			UiTheme.styleButton(modeBtn, if raceOpenBuilds then C.ORANGE else C.CYAN_DARK, nil, 10)
			modeBtn.Activated:Connect(function()
				raceOpenBuilds = not raceOpenBuilds
				refreshDrawerContent()
			end)

			local buildExplain = Instance.new("TextLabel")
			buildExplain.LayoutOrder = 2
			buildExplain.Size = UDim2.new(1, 0, 0, 20)
			buildExplain.BackgroundTransparency = 1
			buildExplain.Font = UiTheme.FONT_BOLD
			buildExplain.Text = if raceOpenBuilds
				then "OPEN BUILDS: Bring your own Garage upgrades"
				else "EQUALIZED LOANERS: Everyone flies the same maxed rocket"
			buildExplain.TextColor3 = if raceOpenBuilds then C.ORANGE else C.CYAN
			buildExplain.TextSize = 12
			buildExplain.TextScaled = true
			buildExplain.ZIndex = 19
			buildExplain.Parent = drawerBody

			local kindBtn = Instance.new("TextButton")
			kindBtn.Name = "RaceKindToggle"
			kindBtn.LayoutOrder = 3
			kindBtn.Size = UDim2.new(1, 0, 0, 40)
			kindBtn.Font = UiTheme.FONT_DISPLAY
			kindBtn.Text = if raceKind == "blitz"
				then "FORMAT: 90-SECOND SCORE BLITZ (Most Points Wins)"
				else "FORMAT: 2,000m SPRINT (Checkered Finish Arch)"
			kindBtn.TextColor3 = C.TEXT_WHITE
			kindBtn.TextSize = 13
			kindBtn.ZIndex = 19
			kindBtn.Parent = drawerBody
			UiTheme.styleButton(
				kindBtn,
				if raceKind == "blitz" then C.BLUE else C.GREEN_DARK,
				nil,
				10
			)
			kindBtn.Activated:Connect(function()
				raceKind = if raceKind == "blitz" then "sprint" else "blitz"
				refreshDrawerContent()
			end)

			local partyCard = Instance.new("Frame")
			partyCard.Name = "RacePartyLobby"
			partyCard.LayoutOrder = 4
			partyCard.Size = UDim2.new(1, 0, 0, 92)
			partyCard.BackgroundColor3 = C.CARD_DARK
			partyCard.ZIndex = 19
			partyCard.Parent = drawerBody
			UiTheme.styleCard(partyCard, C.CYAN, 10, 1.5)

			local partyTitle = Instance.new("TextLabel")
			partyTitle.Size = UDim2.new(1, -16, 0, 20)
			partyTitle.Position = UDim2.fromOffset(10, 6)
			partyTitle.BackgroundTransparency = 1
			partyTitle.Font = UiTheme.FONT_DISPLAY
			partyTitle.Text = "PARTY LOBBY"
			partyTitle.TextColor3 = C.CYAN
			partyTitle.TextSize = 13
			partyTitle.TextXAlignment = Enum.TextXAlignment.Left
			partyTitle.ZIndex = 20
			partyTitle.Parent = partyCard

			local partyBody = Instance.new("TextLabel")
			partyBody.Size = UDim2.new(1, -16, 1, -32)
			partyBody.Position = UDim2.fromOffset(10, 28)
			partyBody.BackgroundTransparency = 1
			partyBody.Font = UiTheme.FONT_BOLD
			partyBody.TextColor3 = C.TEXT_WHITE
			partyBody.TextSize = 12
			partyBody.TextXAlignment = Enum.TextXAlignment.Left
			partyBody.TextYAlignment = Enum.TextYAlignment.Top
			partyBody.TextWrapped = true
			partyBody.ZIndex = 20
			partyBody.Parent = partyCard
			do
				local lines: { string } = {}
				if raceLobby.queued == true and type(raceLobby.members) == "table" then
					for _, member in raceLobby.members do
						local readyMk = if member.ready == true then "READY" else "waiting"
						local youMk = if member.userId == myUserId then " (YOU)" else ""
						table.insert(
							lines,
							string.format("%s%s - %s", tostring(member.name), youMk, readyMk)
						)
					end
				else
					for idx, hp in hubList do
						if 6 >= idx then
							local youMk = if hp.userId == myUserId then " (YOU)" else ""
							local wins = if type(hp.racesWon) == "number" then hp.racesWon else 0
							table.insert(
								lines,
								string.format(
									"%s%s - %dm best - %d race wins",
									tostring(hp.name),
									youMk,
									math.floor(hp.bestDistance or 0),
									math.floor(wins)
								)
							)
						end
					end
				end
				if #lines == 0 then
					table.insert(lines, "Step on the RACE PAD or queue below!")
				end
				partyBody.Text = table.concat(lines, "\n")
			end

			-- Item 142: party code + invite-all-hub for mobile parties.
			local partyCodeNow = if type(raceLobby.partyCode) == "string"
				then raceLobby.partyCode :: string
				else RaceDepth.partyCodeFor(
					if raceLobby.queued == true and type(raceLobby.mode) == "string"
						then raceLobby.mode :: string
						else "ffa",
					myUserId
				)
			local copyCodeBtn = Instance.new("TextButton")
			copyCodeBtn.Name = "CopyPartyCodeButton"
			copyCodeBtn.LayoutOrder = 5
			copyCodeBtn.Size = UDim2.new(1, 0, 0, 38)
			copyCodeBtn.Font = UiTheme.FONT_DISPLAY
			copyCodeBtn.Text = "COPY PARTY CODE: " .. partyCodeNow
			copyCodeBtn.TextColor3 = C.TEXT_WHITE
			copyCodeBtn.TextSize = 13
			copyCodeBtn.ZIndex = 19
			copyCodeBtn.Parent = drawerBody
			UiTheme.styleButton(copyCodeBtn, C.CYAN_DARK, C.CYAN, 10)
			copyCodeBtn.Activated:Connect(function()
				if callbacks.onNotice ~= nil then
					callbacks.onNotice(
						"Party code " .. partyCodeNow .. " - share it with a friend!"
					)
				end
			end)

			local inviteAllBtn = Instance.new("TextButton")
			inviteAllBtn.Name = "InviteAllHubButton"
			inviteAllBtn.LayoutOrder = 6
			inviteAllBtn.Size = UDim2.new(1, 0, 0, 38)
			inviteAllBtn.Font = UiTheme.FONT_DISPLAY
			inviteAllBtn.Text = "INVITE ALL HUB"
			inviteAllBtn.TextColor3 = C.TEXT_WHITE
			inviteAllBtn.TextSize = 13
			inviteAllBtn.ZIndex = 19
			inviteAllBtn.Parent = drawerBody
			UiTheme.styleButton(inviteAllBtn, C.BLUE, C.CYAN, 10)
			inviteAllBtn.Activated:Connect(function()
				local invited = 0
				for _, hp in hubList do
					if
						type(hp) == "table"
						and type(hp.userId) == "number"
						and hp.userId ~= myUserId
					then
						if callbacks.onInviteRacer ~= nil then
							callbacks.onInviteRacer(math.floor(hp.userId :: number))
						end
						invited += 1
					end
				end
				if callbacks.onNotice ~= nil then
					callbacks.onNotice(string.format("INVITED %d RACERS FROM THE HUB!", invited))
				end
			end)

			if type(raceLobby.pendingInvite) == "table" then
				local invite = raceLobby.pendingInvite
				local inviteCard = Instance.new("Frame")
				inviteCard.Name = "RaceInviteCard"
				inviteCard.LayoutOrder = 5
				inviteCard.Size = UDim2.new(1, 0, 0, 44)
				inviteCard.BackgroundColor3 = Color3.fromRGB(64, 48, 12)
				inviteCard.ZIndex = 19
				inviteCard.Parent = drawerBody
				UiTheme.styleCard(inviteCard, C.GOLD, 10, 1.5)

				local inviteLbl = Instance.new("TextLabel")
				inviteLbl.Size = UDim2.new(0.62, -8, 1, 0)
				inviteLbl.Position = UDim2.fromOffset(10, 0)
				inviteLbl.BackgroundTransparency = 1
				inviteLbl.Font = UiTheme.FONT_BOLD
				inviteLbl.Text = string.format(
					"@%s invited you to a Race!",
					tostring(invite.fromName or "A racer")
				)
				inviteLbl.TextColor3 = C.GOLD
				inviteLbl.TextSize = 13
				inviteLbl.TextScaled = true
				inviteLbl.TextXAlignment = Enum.TextXAlignment.Left
				inviteLbl.ZIndex = 20
				inviteLbl.Parent = inviteCard

				local joinInviteBtn = Instance.new("TextButton")
				joinInviteBtn.Name = "JoinInviteButton"
				joinInviteBtn.Size = UDim2.new(0.34, -8, 1, -12)
				joinInviteBtn.Position = UDim2.new(0.66, 0, 0, 6)
				joinInviteBtn.Font = UiTheme.FONT_DISPLAY
				joinInviteBtn.Text = "JOIN RACE"
				joinInviteBtn.TextColor3 = C.TEXT_WHITE
				joinInviteBtn.TextSize = 13
				joinInviteBtn.ZIndex = 20
				joinInviteBtn.Parent = inviteCard
				UiTheme.styleButton(joinInviteBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 8)
				local inviteMode = tostring(invite.mode or "ffa")
				joinInviteBtn.Activated:Connect(function()
					closeDrawer()
					if callbacks.onQueueRace ~= nil then
						callbacks.onQueueRace(
							inviteMode,
							raceOpenBuilds,
							raceAutoBackfill,
							raceKind,
							selectedLoanerCore
						)
					end
				end)
			end

			local inviteRows = 0
			for _, hp in hubList do
				if hp.userId ~= myUserId and 3 > inviteRows then
					inviteRows += 1
					local inviteRow = Instance.new("Frame")
					inviteRow.LayoutOrder = 10 + inviteRows
					inviteRow.Size = UDim2.new(1, 0, 0, 34)
					inviteRow.BackgroundColor3 = C.CARD_ROW
					inviteRow.ZIndex = 19
					inviteRow.Parent = drawerBody
					UiTheme.styleCard(inviteRow, C.BORDER_SUBTLE, 8, 1)

					local inviteName = Instance.new("TextLabel")
					inviteName.Size = UDim2.new(0.6, -8, 1, 0)
					inviteName.Position = UDim2.fromOffset(10, 0)
					inviteName.BackgroundTransparency = 1
					inviteName.Font = UiTheme.FONT_BOLD
					inviteName.Text = "@" .. tostring(hp.name)
					inviteName.TextColor3 = C.TEXT_WHITE
					inviteName.TextSize = 13
					inviteName.TextXAlignment = Enum.TextXAlignment.Left
					inviteName.ZIndex = 20
					inviteName.Parent = inviteRow

					local inviteBtn = Instance.new("TextButton")
					inviteBtn.Name = "InviteRacerButton"
					inviteBtn.Size = UDim2.new(0.3, -8, 1, -8)
					inviteBtn.Position = UDim2.new(0.7, 0, 0, 4)
					inviteBtn.Font = UiTheme.FONT_DISPLAY
					inviteBtn.Text = "INVITE"
					inviteBtn.TextColor3 = C.TEXT_WHITE
					inviteBtn.TextSize = 12
					inviteBtn.ZIndex = 20
					inviteRow.Parent = inviteRow
					UiTheme.styleButton(inviteBtn, C.CYAN_DARK, C.CYAN, 8)
					local targetUid = hp.userId
					inviteBtn.Activated:Connect(function()
						if callbacks.onInviteRacer ~= nil then
							callbacks.onInviteRacer(targetUid)
						else
							callbacks.onNotice("Invite sent!")
						end
					end)
				end
			end

			if raceLobby.queued == true then
				local queueLbl = Instance.new("TextLabel")
				queueLbl.LayoutOrder = 20
				queueLbl.Size = UDim2.new(1, 0, 0, 22)
				queueLbl.BackgroundTransparency = 1
				queueLbl.Font = UiTheme.FONT_DISPLAY
				queueLbl.Text = string.format(
					"QUEUED %s %d/%d - STARTING IN %ds",
					if raceLobby.mode == "team_2v2"
						then "2v2"
						elseif raceLobby.mode == "duel" then "1v1 DUEL"
						else "FFA",
					math.floor(raceLobby.queuedCount or 0),
					math.floor(raceLobby.targetCount or 4),
					math.floor(raceLobby.startsInSeconds or 15)
				)
				queueLbl.TextColor3 = C.GREEN
				queueLbl.TextSize = 13
				queueLbl.ZIndex = 19
				queueLbl.Parent = drawerBody
			end

			local readyBtn = Instance.new("TextButton")
			readyBtn.Name = "RaceReadyToggle"
			readyBtn.LayoutOrder = 21
			readyBtn.Size = UDim2.new(1, 0, 0, 40)
			readyBtn.Font = UiTheme.FONT_DISPLAY
			readyBtn.Text = if raceLobby.ready == true
				then "READY! (tap to unready)"
				else "READY UP"
			readyBtn.TextColor3 = C.TEXT_WHITE
			readyBtn.TextSize = 14
			readyBtn.ZIndex = 19
			readyBtn.Parent = drawerBody
			UiTheme.styleButton(
				readyBtn,
				if raceLobby.ready == true then C.GREEN else C.CARD_ROW,
				C.BORDER_SUBTLE,
				10
			)
			readyBtn.Activated:Connect(function()
				if callbacks.onRaceReady ~= nil then
					callbacks.onRaceReady(raceLobby.ready ~= true)
				end
			end)

			local backfillBtn = Instance.new("TextButton")
			backfillBtn.Name = "RaceAutoBackfillToggle"
			backfillBtn.LayoutOrder = 22
			backfillBtn.Size = UDim2.new(1, 0, 0, 40)
			backfillBtn.Font = UiTheme.FONT_DISPLAY
			backfillBtn.Text = if raceAutoBackfill
				then "AUTO-BACKFILL WITH BOTS: ON (starts in 15s)"
				else "AUTO-BACKFILL WITH BOTS: OFF (wait for players)"
			backfillBtn.TextColor3 = C.TEXT_WHITE
			backfillBtn.TextSize = 13
			backfillBtn.ZIndex = 19
			backfillBtn.Parent = drawerBody
			UiTheme.styleButton(
				backfillBtn,
				if raceAutoBackfill then C.GREEN_DARK else C.CARD_ROW,
				nil,
				10
			)
			backfillBtn.Activated:Connect(function()
				raceAutoBackfill = not raceAutoBackfill
				refreshDrawerContent()
			end)

			buildLoanerCorePicker(drawerBody, 23)

			local joinQueueBtn = Instance.new("TextButton")
			joinQueueBtn.Name = "JoinExistingQueueButton"
			joinQueueBtn.LayoutOrder = 23
			joinQueueBtn.Size = UDim2.new(1, 0, 0, 44)
			joinQueueBtn.Font = UiTheme.FONT_DISPLAY
			local anyQueued = if type(raceLobby.anyQueuedCount) == "number"
				then math.floor(raceLobby.anyQueuedCount)
				else 0
			joinQueueBtn.Text = if anyQueued > 0
				then string.format("JOIN EXISTING QUEUE (%d waiting)", anyQueued)
				else "JOIN EXISTING QUEUE (FFA)"
			joinQueueBtn.TextColor3 = C.TEXT_WHITE
			joinQueueBtn.TextSize = 14
			joinQueueBtn.ZIndex = 19
			joinQueueBtn.Parent = drawerBody
			UiTheme.styleButton(joinQueueBtn, C.CYAN_DARK, C.CYAN, 10)
			joinQueueBtn.Activated:Connect(function()
				closeDrawer()
				if callbacks.onQueueRace ~= nil then
					callbacks.onQueueRace(
						"ffa",
						raceOpenBuilds,
						raceAutoBackfill,
						raceKind,
						selectedLoanerCore
					)
				end
			end)

			local ffaBtn = Instance.new("TextButton")
			ffaBtn.Name = "QueueFFAButton"
			ffaBtn.LayoutOrder = 24
			ffaBtn.Size = UDim2.new(1, 0, 0, 54)
			ffaBtn.Font = UiTheme.FONT_ARCADE
			ffaBtn.Text = "START FREE-FOR-ALL (2-6 RACERS)"
			ffaBtn.TextColor3 = C.TEXT_WHITE
			ffaBtn.TextSize = 18
			ffaBtn.ZIndex = 19
			ffaBtn.Parent = drawerBody
			UiTheme.styleButton(ffaBtn, C.GREEN, Color3.fromRGB(160, 255, 192), 12)
			UiTheme.addTextStroke(ffaBtn, 2.5)
			ffaBtn.Activated:Connect(function()
				closeDrawer()
				if callbacks.onQueueRace ~= nil then
					callbacks.onQueueRace(
						"ffa",
						raceOpenBuilds,
						raceAutoBackfill,
						raceKind,
						selectedLoanerCore
					)
				end
			end)

			local teamBtn = Instance.new("TextButton")
			teamBtn.Name = "Queue2v2Button"
			teamBtn.LayoutOrder = 25
			teamBtn.Size = UDim2.new(1, 0, 0, 54)
			teamBtn.Font = UiTheme.FONT_ARCADE
			teamBtn.Text = "START 2v2 TEAM DEMOLITION"
			teamBtn.TextColor3 = C.TEXT_WHITE
			teamBtn.TextSize = 18
			teamBtn.ZIndex = 19
			teamBtn.Parent = drawerBody
			UiTheme.styleButton(teamBtn, C.CRIMSON, Color3.fromRGB(255, 168, 175), 12)
			UiTheme.addTextStroke(teamBtn, 2.5)
			teamBtn.Activated:Connect(function()
				closeDrawer()
				if callbacks.onQueueRace ~= nil then
					callbacks.onQueueRace(
						"team_2v2",
						raceOpenBuilds,
						raceAutoBackfill,
						raceKind,
						selectedLoanerCore
					)
				end
			end)

			-- Item 137: instant 1v1 Head-to-Head Demolition Duel (bots off).
			local duelBtn = Instance.new("TextButton")
			duelBtn.Name = "QueueDuelButton"
			duelBtn.LayoutOrder = 26
			duelBtn.Size = UDim2.new(1, 0, 0, 54)
			duelBtn.Font = UiTheme.FONT_ARCADE
			duelBtn.Text = "START 1v1 DUEL (HEAD-TO-HEAD, NO BOTS)"
			duelBtn.TextColor3 = C.TEXT_WHITE
			duelBtn.TextSize = 16
			duelBtn.TextScaled = true
			duelBtn.ZIndex = 19
			duelBtn.Parent = drawerBody
			UiTheme.styleButton(
				duelBtn,
				Color3.fromRGB(120, 40, 180),
				Color3.fromRGB(220, 180, 255),
				12
			)
			UiTheme.addTextStroke(duelBtn, 2.5)
			duelBtn.Activated:Connect(function()
				closeDrawer()
				if callbacks.onQueueRace ~= nil then
					callbacks.onQueueRace(
						"duel",
						raceOpenBuilds,
						false,
						raceKind,
						selectedLoanerCore
					)
				end
			end)

			local botBtn = Instance.new("TextButton")
			botBtn.Name = "SoloBotPracticeRaceButton"
			botBtn.LayoutOrder = 27
			botBtn.Size = UDim2.new(1, 0, 0, 50)
			botBtn.Font = UiTheme.FONT_DISPLAY
			botBtn.Text = "SOLO / BOT PRACTICE RACE (vs 3 AI Rivals)"
			botBtn.TextColor3 = C.TEXT_WHITE
			botBtn.TextSize = 15
			botBtn.ZIndex = 19
			botBtn.Parent = drawerBody
			UiTheme.styleButton(botBtn, C.BLUE, C.CYAN, 12)
			UiTheme.addTextStroke(botBtn, 2)
			botBtn.Activated:Connect(function()
				closeDrawer()
				if callbacks.onQueueRace ~= nil then
					callbacks.onQueueRace(
						"bot_practice",
						raceOpenBuilds,
						true,
						raceKind,
						selectedLoanerCore
					)
				end
			end)

			local rulesLbl = Instance.new("TextLabel")
			rulesLbl.LayoutOrder = 28
			rulesLbl.Size = UDim2.new(1, 0, 0, 56)
			rulesLbl.BackgroundTransparency = 1
			rulesLbl.Font = UiTheme.FONT_BOLD
			rulesLbl.Text =
				"First-Hit Claims - Per-Player Pickups - 8s Refill Orbs\nPodium pays +500/+250/+100 RBL - Emergency Refuel off - Fair Play!"
			rulesLbl.TextColor3 = C.TEXT_MUTED
			rulesLbl.TextSize = 11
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
			if visible then
				-- FP5 item 311: gamepad lands on LAUNCH in the hub.
				GuiService.SelectedObject = launchBtn
			else
				closeDrawer()
			end
		end,
		openDrawer = openDrawer,
		openShopPacks = function()
			selectedShopTab = "packs"
			openDrawer("shop")
		end,
		openCodes = function()
			selectedShopTab = "daily"
			openDrawer("shop")
		end,
		isFrenzyOpen = function(): boolean
			return frenzyModal.Visible
		end,
		isDrawerOpen = function(): boolean
			return drawerBackdrop.Visible
		end,
		closeTopModal = function()
			if frenzyModal.Visible then
				frenzyModal.Visible = false
			elseif drawerBackdrop.Visible then
				closeDrawer()
			end
		end,
		refresh = function(state: { [string]: any })
			lastState = state
			local profile = if type(state.profile) == "table" then state.profile else {}
			local rubble = if type(profile.Rubble) == "number" then profile.Rubble else 0
			rubblePill.Text = UiTheme.formatRubble(rubble)
			-- FP5 item 301: brand-new pilots get the big pulsing prompt.
			local brandNewNow = Ftue.isBrandNewProfile(profile)
			launchTitle.Text = Ftue.firstLaunchPromptText(brandNewNow)
			if brandNewNow and not firstLaunchPulsing then
				local pulseTween = TweenService:Create(
					firstLaunchScale,
					TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Scale = 1 + Ftue.FIRST_LAUNCH_PULSE_AMPLITUDE }
				)
				firstLaunchPulseTween = pulseTween
				firstLaunchPulsing = true
				pulseTween:Play()
			elseif not brandNewNow and firstLaunchPulsing then
				firstLaunchPulsing = false
				if firstLaunchPulseTween ~= nil then
					firstLaunchPulseTween:Cancel()
					firstLaunchPulseTween:Destroy()
					firstLaunchPulseTween = nil
				end
				firstLaunchScale.Scale = 1
			end

			-- Items 136/141: division badge + glowing QUICK JOIN RACE.
			local ratingNow = if type(state.raceRating) == "number"
				then state.raceRating
				elseif type(profile.RaceRating) == "number" then profile.RaceRating
				else 1000
			divisionPill.Text = "RATING: "
				.. (
					if type(state.raceDivisionLabel) == "string"
						then state.raceDivisionLabel :: string
						else RaceDepth.ratingLabel(ratingNow)
				)
			local padStatus = if type(state.racePadStatus) == "table"
				then state.racePadStatus
				else {}
			local lobbyNow = if type(state.raceLobby) == "table" then state.raceLobby else {}
			local queuedNow = math.floor((padStatus.queuedCount :: number?) or 0)
			local alreadyIn = lobbyNow.queued == true or lobbyNow.inRace == true
			quickJoinBtn.Visible = RaceDepth.quickJoinActive(queuedNow) and not alreadyIn
			if quickJoinBtn.Visible then
				quickJoinBtn.Text = RaceDepth.quickJoinLabel(
					queuedNow,
					math.floor((padStatus.targetCount :: number?) or 4)
				)
			end

			-- FP5 item 164: Friend Bonus badge (shows @friend when one is in server).
			local friendNames: { string } = {}
			if type(state.friendInServerNames) == "table" then
				for _, fn in state.friendInServerNames do
					if type(fn) == "string" then
						table.insert(friendNames, fn)
					end
				end
			end
			friendBonusBadge.Visible = #friendNames > 0
			friendBonusBadge.Text = HubLayout.friendBonusText(friendNames)

			-- FP5 item 244: Session Goal nudge from the live profile.
			local goalNow = Retention.sessionGoal(state.profile)
			sessionGoalLbl.Visible = goalNow ~= nil
			if goalNow ~= nil then
				sessionGoalLbl.Text = "SESSION GOAL: " .. (goalNow :: Retention.SessionGoal).text
			end
			-- FP5 item 229: first-join login streak popup (once per session).
			if
				not loginPopupShown
				and state.dailyLoginAvailable == true
				and not Ftue.isBrandNewProfile(profile)
			then -- FP5 item 301: no popups blocking a brand-new spawn
				loginPopupShown = true
				(loginPopup :: Frame).Visible = true
				for _, child in loginTilesRow:GetChildren() do
					if child:IsA("GuiObject") then
						child:Destroy()
					end
				end
				local streakNow = math.floor(
					((state.profile :: { [string]: any }).DailyLoginStreak :: number?) or 0
				)
				for _, tile in Retention.loginStreakTiles(streakNow, true) do
					local tileLbl = Instance.new("TextLabel")
					tileLbl.Size = UDim2.new(1 / 7, -4, 1, 0)
					tileLbl.BackgroundColor3 = if tile.claimed
						then C.GREEN_DARK
						elseif tile.isDay7Skin then C.ORANGE_DARK
						else C.CARD_ROW
					tileLbl.Font = UiTheme.FONT_BOLD
					tileLbl.Text = string.format("D%d\n%s", tile.day, tile.label)
					tileLbl.TextColor3 = if tile.isDay7Skin then C.GOLD else C.TEXT_WHITE
					tileLbl.TextSize = 10
					tileLbl.TextScaled = true
					tileLbl.ZIndex = 42
					tileLbl.Parent = loginTilesRow
					UiTheme.addCorner(tileLbl, 6)
				end
			end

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
					"⚡ 2x SERVER FRENZY ACTIVE! (%dm left)",
					math.max(1, math.ceil(remaining / 60))
				)
				coopBarFill.Size = UDim2.fromScale(1, 1)
				coopBarFill.BackgroundColor3 = C.GOLD
				rubbleStroke.Color = Color3.fromRGB(255, 240, 120)
				rubbleStroke.Thickness = 3.2
				local frenzyState = CurrencyFormat.frenzyButtonState(
					frenzyUntil,
					os.time(),
					UiTheme.getDisplayPriceRobux("prod_server_frenzy")
				)
				frenzyTitle.Text = frenzyState.title
				frenzyPrice.Text = frenzyState.subtitle
				-- FP5 item 220: extension prompt in the final 60s of a hyped hub.
				local extCountNow = if type(state.hubPlayers) == "table"
					then #(state.hubPlayers :: { any })
					else 0
				local extPrompt = CurrencyFormat.frenzyExtensionPrompt(
					frenzyUntil,
					os.time(),
					extCountNow,
					UiTheme.getDisplayPriceRobux("prod_server_frenzy")
				)
				if extPrompt.show then
					frenzyTitle.Text = extPrompt.title
					frenzyPrice.Text = extPrompt.subtitle
				end
			else
				coopText.Text = string.format(
					"SERVER DESTRUCTION: %s / %s",
					UiTheme.formatNumber(coopProg),
					UiTheme.formatNumber(coopGoal)
				)
				coopBarFill.Size = UDim2.fromScale(math.clamp(coopProg / coopGoal, 0, 1), 1)
				coopBarFill.BackgroundColor3 = C.ORANGE
				rubbleStroke.Color = C.GOLD
				rubbleStroke.Thickness = 2
				local frenzyState = CurrencyFormat.frenzyButtonState(
					frenzyUntil,
					os.time(),
					UiTheme.getDisplayPriceRobux("prod_server_frenzy")
				)
				frenzyTitle.Text = frenzyState.title
				frenzyPrice.Text = frenzyState.subtitle
				-- FP5 item 220: extension prompt in the final 60s of a hyped hub.
				local extCountNow = if type(state.hubPlayers) == "table"
					then #(state.hubPlayers :: { any })
					else 0
				local extPrompt = CurrencyFormat.frenzyExtensionPrompt(
					frenzyUntil,
					os.time(),
					extCountNow,
					UiTheme.getDisplayPriceRobux("prod_server_frenzy")
				)
				if extPrompt.show then
					frenzyTitle.Text = extPrompt.title
					frenzyPrice.Text = extPrompt.subtitle
				end
			end

			-- Fix Pass 4 rows 11/12: pulsing gold Starter badge only after
			-- Run 3, hidden permanently once purchased (shared helper).
			starterPackBtn.Visible = CurrencyFormat.shouldShowStarterPackForProfile(profile)
			starterPackBtn.Text = "STARTER\n"
				.. UiTheme.formatRobux(UiTheme.getDisplayPriceRobux("prod_starter_pack"))
			-- FP5 item 219: glowing VIP Daily Bonus indicator (VIP only).
			vipDailyLbl.Visible = profile.OwnsVIP == true
			if vipDailyLbl.Visible then
				vipDailyLbl.Text = CurrencyFormat.vipDailyBonusLabel(
					true,
					profile.VIPDailyBonusDate == os.date("!%Y-%m-%d"),
					CosmeticShop.VIP_DAILY_BONUS_RUBBLE
				)
			end

			-- Notification badges on GARAGE, SHOP (daily reward), and CONTRACTS (v2.3 Row 40)
			-- FP4 rows 45/46: the GARAGE badge stays dark when all upgrades are maxed.
			garageDot.Visible = state.hasAffordableUpgrade == true
				and state.allUpgradesMaxed ~= true
			shopDot.Visible = Ftue.shopArrowVisible(state.dailyLoginAvailable == true)
			local hasContractProg = false
			if type(profile.ActiveContracts) == "table" then
				for _, c in profile.ActiveContracts do
					if type(c) == "table" and type(c.progress) == "number" and c.progress > 0 then
						hasContractProg = true
						break
					end
				end
			end
			contractsDot.Visible = hasContractProg

			-- Prestige purple/crimson CONDEMN button with live unlock progress bar (v2.3 Row 48)
			local canCondemn = state.canCondemn == true
			local condemnLv = math.floor((profile.CondemnLevel :: number?) or 0)
			local lifetimeDmg = if type(profile.LifetimeDamageDealt) == "number"
				then profile.LifetimeDamageDealt
				else 0
			local reqDmg = math.max(1, balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD * (condemnLv + 1))
			-- FP4 row 41: the CONDEMN gate is damage AND lifetime runs (~45-60 min).
			local reqRuns = balance.CONDEMN.MIN_LIFETIME_RUNS * (condemnLv + 1)
			local lifetimeRuns = math.floor((profile.LifetimeRuns :: number?) or 0)
			local dmgFrac = math.clamp(lifetimeDmg / reqDmg, 0, 1)
			local runsFrac = math.clamp(lifetimeRuns / math.max(1, reqRuns), 0, 1)
			local condemnFrac = math.min(dmgFrac, runsFrac)
			condemnProgFill.Size = UDim2.fromScale(condemnFrac, 1)
			condemnProgFill.BackgroundColor3 = C.GOLD
			-- Row 151: prestige purple-gold; lock + % fill until the gate opens.
			condemnBtn.BackgroundColor3 = if canCondemn
				then Color3.fromRGB(168, 118, 24)
				else Color3.fromRGB(96, 44, 150)
			condemnLbl.Text = HubLayout.condemnButtonLabel(canCondemn, condemnFrac)

			local flyers = if type(state.activeFlyers) == "table" then state.activeFlyers else {}
			latestFlyers = flyers
			-- Row 149: LIVE dot + count while anyone is airborne.
			spectateLiveDot.Visible = HubLayout.spectateLiveVisible(#flyers)
			local specNavLbl = spectateBtn:FindFirstChild("NavLabel")
			if specNavLbl ~= nil and specNavLbl:IsA("TextLabel") then
				specNavLbl.Text = HubLayout.spectateLiveText(#flyers)
			end

			if drawerBackdrop.Visible then
				refreshDrawerContent()
			end
		end,
	}
end

return HubSurface
