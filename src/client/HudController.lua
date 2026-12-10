--!strict
--[[
	HudController — v2.2 orchestrator for Demolition Day UI surfaces.

	- Slim, non-blocking ServerCalloutBanner anchored below the top HUD (<=2.5s auto-dismiss,
	  never covering Fuel, Hull, Score, or Run Complete) (Rows 1, 4).
	- Compact Settings gear icon tucking MUSIC ON/OFF, INV-Y ON/OFF, and Low/High Graphics
	  Quality (shadows & debris for older phones) into a clean popover (Row 15).
	- Coordinates RunHudSurface, RunEndSurface, ShopSurface, HubSurface, and Modal Blur (Row 14).
]]

local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local EffectsController = require(script.Parent.EffectsController)
local AudioController = require(script.Parent.AudioController)
local FlightController = require(script.Parent.FlightController)
local HubSurface = require(script.Parent.ui.HubSurface)
local RunEndSurface = require(script.Parent.ui.RunEndSurface)
local RunHudSurface = require(script.Parent.ui.RunHudSurface)
local ShopSurface = require(script.Parent.ui.ShopSurface)
local UiTheme = require(script.Parent.ui.UiTheme)
local UiLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiLayout"))
local HubLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HubLayout"))
local ReticleHud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ReticleHud"))
local Ftue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FtueAccessibility"))
local Version = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Version")) -- FP5 item 343
local Workspace = game:GetService("Workspace")

local HudController = {}

-- Exported for v2.2 HUD Cleanliness assertion (Row 55: <= 2.5s auto-dismiss)
HudController.BANNER_DISMISS_SECONDS = 2.3

local calloutBanner: Frame? = nil
local calloutLabel: TextLabel? = nil
local calloutNonce = 0

local runHud: RunHudSurface.RunHudHandle? = nil
local runEnd: RunEndSurface.RunEndHandle? = nil
local shop: ShopSurface.ShopHandle? = nil
local hub: HubSurface.HubHandle? = nil

local latestState: { [string]: any }? = nil
local isFlying = false
local isSpectating = false
local currentSpectateUserId: number? = nil
local spectateTargetEvRef: RemoteEvent? = nil
local yourPadArrow: Part? = nil
local yourPadTween: Tween? = nil
local lastCourseIndex = 0
local isRunEndVisible = false
local testFlightReturnToGarage = false -- FP5 item 111: Garage TEST FLIGHT
local lowGraphicsMode = false
local minimalHudMode = false
local upgradeInFlight = false
local settingsGearRef: TextButton? = nil
local settingsPopoverRef: Frame? = nil
local abortRunBtnRef: TextButton? = nil
-- FP5 item 339: garage-open funnel ping hook (wired in init).
local garageOpenedHook: (() -> ())? = nil
local onMusicMuteToggle: (() -> boolean)? = nil
local onSfxMuteToggle: (() -> boolean)? = nil
local settingsBackdropRef: Frame? = nil
local sensitivityLevel = "MEDIUM"
-- FP5 items 307-309: accessibility toggle state (Settings page 2).
local leftHandedNow = false
local colorblindNow = false
local reduceShakeNow = false
local currentIsRace = false
-- Forward-declared: assigned in init() once the settings modal exists.
local setSettingsOpen: (boolean) -> () = function(_open: boolean) end

-- FP5 item 12: non-essential HUD (settings gear here; Distance + Mode
-- pill inside RunHudSurface) dims to 45% during active flight and
-- restores to full on pause (Settings) or run end.
-- FP5 item 167: brisk hub walk speed (24 studs/s) keeps every pair
-- of hub stations within a 6-second walk (HubLayout zone math).
local function applyHubWalkSpeed()
	if isFlying then
		return
	end
	local plr = Players.LocalPlayer
	if plr == nil then
		return
	end
	local char = plr.Character
	local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
	if hum ~= nil then
		hum.WalkSpeed = HubLayout.HUB_WALK_SPEED
	end
end

local function updateFlightDim()
	local settingsOpen = settingsPopoverRef ~= nil and settingsPopoverRef.Visible == true
	local paused = settingsOpen and UiLayout.settingsPausesRun(currentIsRace, isSpectating)
	local dimmed = ReticleHud.shouldDimNonEssential(isFlying, paused == true, isRunEndVisible)
	if runHud ~= nil then
		runHud.setFlightDimmed(dimmed)
	end
	if settingsGearRef ~= nil then
		settingsGearRef.BackgroundTransparency = if dimmed then 0.55 else 0
		settingsGearRef.TextTransparency = if dimmed then 0.55 else 0
	end
end

-- Row 124: world BillboardGuis hide under Run Complete / Settings.
local function updateWorldTagsHidden()
	local hidden = isRunEndVisible
		or (settingsPopoverRef ~= nil and settingsPopoverRef.Visible == true)
	EffectsController.setWorldTagsHidden(hidden)
	FlightController.setWorldTagsHidden(hidden)
end
local onOdometerTickCb: (() -> ())? = nil
local onBoltOnChimeCb: (() -> ())? = nil
local onGraphicsToggleCb: ((boolean) -> ())? = nil
local onAbortRunCb: (() -> ())? = nil
local onPurchaseHookCb: ((string) -> ())? = nil
local onRaceLeaveCb: (() -> ())? = nil
local screenGuiRef: ScreenGui? = nil

function HudController.setAbortRunHook(onAbort: () -> ())
	onAbortRunCb = onAbort
end

-- FP4 row 74: LEAVE TO HUB from the race spectate-remaining bar.
function HudController.setRaceLeaveHook(onLeave: () -> ())
	onRaceLeaveCb = onLeave
end

function HudController.setPurchaseHook(onPurchase: (string) -> ())
	onPurchaseHookCb = onPurchase
end

local function updateSettingsVisibility(visible: boolean)
	if settingsGearRef ~= nil then
		settingsGearRef.Visible = visible
	end
	if not visible then
		setSettingsOpen(false)
	end
	if abortRunBtnRef ~= nil then
		abortRunBtnRef.Visible = isFlying
	end
end

-- Row 116: separate SFX mute hook (AudioController.toggleSfxMute).
function HudController.setSfxHook(toggleSfx: () -> boolean)
	onSfxMuteToggle = toggleSfx
end

function HudController.setAudioHooks(toggleMute: () -> boolean, odometerTick: () -> ())
	onMusicMuteToggle = toggleMute
	onOdometerTickCb = odometerTick
end

-- FP4 row 169: bolt-on power-up chime fired on a successful Garage purchase.
function HudController.setBoltOnHook(onChime: () -> ())
	onBoltOnChimeCb = onChime
end

function HudController.setGraphicsHook(onToggle: (boolean) -> ())
	onGraphicsToggleCb = onToggle
end

function HudController.isLowGraphicsMode(): boolean
	return lowGraphicsMode
end

function HudController.showServerCallout(message: string)
	local banner = calloutBanner
	local label = calloutLabel
	if banner == nil or label == nil then
		return
	end
	if isRunEndVisible then
		-- Never cover Run Complete modal (Row 1)
		return
	end
	local topInset = UiTheme.getSafeTopInset()
	-- Slim non-blocking toast anchored strictly BELOW Fuel/Hull/Score capsules (topInset + 56)
	local targetY = topInset + UiLayout.CALLOUT_OFFSET_FROM_INSET
	banner.Position = UDim2.new(0.5, 0, 0, targetY - 10)
	calloutNonce += 1
	local myNonce = calloutNonce
	label.Text = message
	banner.Visible = true
	TweenService:Create(
		banner,
		TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.5, 0, 0, targetY) }
	):Play()
	task.delay(HudController.BANNER_DISMISS_SECONDS, function()
		if calloutNonce == myNonce then
			banner.Visible = false
		end
	end)
end

function HudController.init()
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")

	local screen = Instance.new("ScreenGui")
	screen.Name = "DemolitionDayHUD"
	screen.ResetOnSpawn = false
	-- FP5 item 313: gameplay HUD respects CoreUISafeInsets (notches and
	-- the home bar); full-bleed blur backdrops stay scale-1 inside it.
	screen.IgnoreGuiInset = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screenGuiRef = screen
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = playerGui
	player.CharacterAdded:Connect(function()
		applyHubWalkSpeed()
	end)
	applyHubWalkSpeed()

	-- v2.3 Row 3: Hide default Roblox mobile JumpButton everywhere it overlaps UI
	UiTheme.hideJumpButtonAlways()

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local startRunEv = remotes:WaitForChild("StartRun") :: RemoteEvent
	local upgradeLineFn = remotes:WaitForChild("UpgradeLine") :: RemoteFunction
	local selectLoadoutFn = remotes:WaitForChild("SelectLoadout") :: RemoteFunction
	local condemnFn = remotes:WaitForChild("Condemn") :: RemoteFunction
	local redeemCodeFn = remotes:WaitForChild("RedeemCode") :: RemoteFunction
	local spectateTargetEv = remotes:WaitForChild("SpectateTarget") :: RemoteEvent
	spectateTargetEvRef = spectateTargetEv

	-- Slim, non-blocking Server Callout toast anchored BELOW the HUD (Rows 1, 4)
	local topInset = UiTheme.getSafeTopInset()
	local C = UiTheme.COLORS
	local banner = Instance.new("Frame")
	banner.Name = "ServerCalloutBanner"
	banner.Size = UDim2.new(0.54, 0, 0, 30)
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, topInset + UiLayout.CALLOUT_OFFSET_FROM_INSET)
	banner.BackgroundColor3 = Color3.fromRGB(118, 46, 14)
	banner.BackgroundTransparency = 0.10
	banner.Visible = false
	banner.ZIndex = 30
	banner.Parent = screen
	UiTheme.styleCard(banner, C.ORANGE, 10, 1.5)
	calloutBanner = banner

	local bannerText = Instance.new("TextLabel")
	bannerText.Name = "Message"
	bannerText.Size = UDim2.new(1, -20, 1, 0)
	bannerText.Position = UDim2.fromOffset(10, 0)
	bannerText.BackgroundTransparency = 1
	bannerText.Font = UiTheme.FONT_DISPLAY
	bannerText.Text = ""
	bannerText.TextColor3 = Color3.fromRGB(255, 234, 162)
	bannerText.TextSize = 14
	bannerText.TextScaled = true
	bannerText.ZIndex = 31
	bannerText.Parent = banner
	UiTheme.addTextStroke(bannerText, 2)
	calloutLabel = bannerText

	-- Compact Circular Settings Gear Icon cleanly to the right of ScoreCard (v2.3 Row 4/23/49/101)
	local settingsGearBtn = Instance.new("TextButton")
	settingsGearBtn.Name = "SettingsGearButton"
	settingsGearBtn.Size = UDim2.fromOffset(36, 36)
	settingsGearBtn.Position = UDim2.new(1, -44, 0, topInset + 7)
	settingsGearBtn.Font = UiTheme.FONT_DISPLAY
	settingsGearBtn.Text = "⚙"
	settingsGearBtn.TextColor3 = C.TEXT_WHITE
	settingsGearBtn.TextSize = 18
	settingsGearBtn.ZIndex = 26
	settingsGearBtn.Parent = screen
	UiTheme.styleButton(settingsGearBtn, C.PANEL_NAVY, C.BORDER_SUBTLE, 18)
	settingsGearRef = settingsGearBtn

	-- Row 109: subtle dim backdrop behind the centered Settings modal.
	local settingsBackdrop = Instance.new("Frame")
	settingsBackdrop.Name = "SettingsBackdrop"
	settingsBackdrop.Size = UDim2.fromScale(1, 1)
	settingsBackdrop.BackgroundColor3 = C.BG_DARK
	settingsBackdrop.BackgroundTransparency = UiLayout.SETTINGS_BACKDROP_TRANSPARENCY
	settingsBackdrop.Visible = false
	settingsBackdrop.ZIndex = 27
	settingsBackdrop.Parent = screen
	settingsBackdropRef = settingsBackdrop
	local backdropDismissBtn = Instance.new("TextButton")
	backdropDismissBtn.Name = "SettingsBackdropDismiss"
	backdropDismissBtn.Size = UDim2.fromScale(1, 1)
	backdropDismissBtn.BackgroundTransparency = 1
	backdropDismissBtn.Text = ""
	backdropDismissBtn.ZIndex = 27
	backdropDismissBtn.Parent = settingsBackdrop

	-- Row 95: centered modal (never a dropdown over THROTTLE / AIR-BRAKE).
	local settingsPopover = Instance.new("Frame")
	settingsPopover.Name = "SettingsPopover"
	settingsPopover.Size =
		UDim2.fromOffset(UiLayout.SETTINGS_MODAL_WIDTH, UiLayout.SETTINGS_MODAL_HEIGHT)
	settingsPopover.AnchorPoint = Vector2.new(0.5, 0.5)
	settingsPopover.Position = UDim2.fromScale(0.5, 0.5)
	settingsPopover.BackgroundColor3 = C.PANEL_NAVY
	settingsPopover.Visible = false
	settingsPopover.ZIndex = 28
	settingsPopover.Parent = screen
	UiTheme.styleCard(settingsPopover, C.CYAN, 12, 2)
	settingsPopoverRef = settingsPopover

	-- FP5 item 313: three pages share one modal (main / accessibility /
	-- help) so the card never outgrows small landscape phones.
	local function makeSettingsPage(pageName: string, visibleNow: boolean): Frame
		local page = Instance.new("Frame")
		page.Name = pageName
		page.Position = UDim2.fromOffset(10, 26)
		page.Size = UDim2.new(1, -20, 1, -36)
		page.BackgroundTransparency = 1
		page.Visible = visibleNow
		page.ZIndex = 29
		page.Parent = settingsPopover
		local pageLayout = Instance.new("UIListLayout")
		pageLayout.Padding = UDim.new(0, 8)
		pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
		pageLayout.Parent = page
		return page
	end

	local mainSettingsPage = makeSettingsPage("SettingsMainPage", true)
	local accessSettingsPage = makeSettingsPage("SettingsAccessPage", false)
	local helpSettingsPage = makeSettingsPage("SettingsHelpPage", false)

	local function setSettingsPage(pageName: string)
		mainSettingsPage.Visible = pageName == "main"
		accessSettingsPage.Visible = pageName == "access"
		helpSettingsPage.Visible = pageName == "help"
	end

	-- Row 95: in races the run cannot pause, so say so instead of lying.
	local settingsWarning = Instance.new("TextLabel")
	settingsWarning.Name = "SettingsRaceWarning"
	settingsWarning.Position = UDim2.fromOffset(10, 6)
	settingsWarning.Size = UDim2.new(1, -20, 0, UiLayout.SETTINGS_WARNING_HEIGHT)
	settingsWarning.BackgroundTransparency = 1
	settingsWarning.Font = UiTheme.FONT_BOLD
	settingsWarning.Text = ""
	settingsWarning.TextColor3 = C.GOLD
	settingsWarning.TextSize = 11
	settingsWarning.TextScaled = true
	settingsWarning.Visible = false
	settingsWarning.ZIndex = 29
	settingsWarning.Parent = settingsPopover

	-- FP5 item 343: clean VERSION badge in the bottom corner of Settings
	-- (reads the current Version module, so bug clips name the build).
	local versionBadge = Instance.new("TextLabel")
	versionBadge.Name = "VersionBadge"
	versionBadge.AnchorPoint = Vector2.new(1, 1)
	versionBadge.Position = UDim2.new(1, -10, 1, -8)
	versionBadge.Size = UDim2.fromOffset(96, 18)
	versionBadge.BackgroundTransparency = 1
	versionBadge.Font = UiTheme.FONT_BOLD
	versionBadge.Text = "v" .. Version.string()
	versionBadge.TextColor3 = C.TEXT_WHITE
	versionBadge.TextSize = 11
	versionBadge.TextXAlignment = Enum.TextXAlignment.Right
	versionBadge.ZIndex = 29
	versionBadge.Parent = settingsPopover

	local function makeSettingToggle(
		name: string,
		order: number,
		initialText: string,
		onClick: (TextButton) -> (),
		parentFrame: Frame
	): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, 38)
		btn.Font = UiTheme.FONT_DISPLAY
		-- FP5 item 315: crisp glyph beside every option for fast scanning.
		btn.Text = Ftue.settingsIcon(name) .. " " .. initialText
		btn.TextColor3 = C.TEXT_WHITE
		btn.TextSize = 14 -- FP5 item 323: body text floor
		btn.ZIndex = 29
		btn.Parent = parentFrame
		UiTheme.styleButton(btn, C.CARD_ROW, C.BORDER_SUBTLE, 8)
		btn.Activated:Connect(function()
			onClick(btn)
		end)
		return btn
	end

	makeSettingToggle("MusicToggle", 1, "MUSIC: ON", function(btn)
		if onMusicMuteToggle ~= nil then
			local muted = onMusicMuteToggle()
			btn.Text = Ftue.settingsToggleText("MusicToggle", "MUSIC", not muted)
			btn.BackgroundColor3 = if muted then C.CARD_DARK else C.GREEN_DARK
		end
	end, mainSettingsPage)

	-- Row 116: SFX ON/OFF, fully separate from MUSIC above.
	makeSettingToggle("SfxToggle", 2, "SFX: ON", function(btn)
		if onSfxMuteToggle ~= nil then
			local muted = onSfxMuteToggle()
			btn.Text = Ftue.settingsToggleText("SfxToggle", "SFX", not muted)
			btn.BackgroundColor3 = if muted then C.CARD_DARK else C.GREEN_DARK
		end
	end, mainSettingsPage)

	makeSettingToggle("InvertYToggle", 3, "INVERT-Y: OFF", function(btn)
		local nextVal = not FlightController.getInvertY()
		FlightController.setInvertY(nextVal)
		btn.Text = Ftue.settingsToggleText("InvertYToggle", "INVERT-Y", nextVal)
		btn.BackgroundColor3 = if nextVal then C.ORANGE_DARK else C.CARD_ROW
	end, mainSettingsPage)

	makeSettingToggle("GraphicsQualityToggle", 4, "GRAPHICS: HIGH", function(btn)
		lowGraphicsMode = not lowGraphicsMode
		Lighting.GlobalShadows = not lowGraphicsMode
		btn.Text = Ftue.settingsIcon("GraphicsQualityToggle")
			.. (if lowGraphicsMode then " GRAPHICS: LOW" else " GRAPHICS: HIGH")
		btn.BackgroundColor3 = if lowGraphicsMode then C.CYAN_DARK else C.CARD_ROW
		if onGraphicsToggleCb ~= nil then
			onGraphicsToggleCb(lowGraphicsMode)
		end
	end, mainSettingsPage)

	-- Row 117: thumbstick sensitivity Low / Medium / High.
	makeSettingToggle(
		"SensitivityToggle",
		5,
		UiLayout.sensitivityButtonText(sensitivityLevel),
		function(btn)
			sensitivityLevel = UiLayout.nextSensitivityLevel(sensitivityLevel)
			FlightController.setSteerSensitivity(sensitivityLevel)
			btn.Text = Ftue.settingsIcon("SensitivityToggle")
				.. " "
				.. UiLayout.sensitivityButtonText(sensitivityLevel)
			btn.BackgroundColor3 = if sensitivityLevel == "MEDIUM"
				then C.CARD_ROW
				else C.ORANGE_DARK
		end,
		mainSettingsPage
	)

	-- v2.3 Row 122: Minimal HUD opacity toggle
	makeSettingToggle("MinimalHudToggle", 6, "MINIMAL HUD: OFF", function(btn)
		minimalHudMode = not minimalHudMode
		btn.Text = Ftue.settingsToggleText("MinimalHudToggle", "MINIMAL HUD", minimalHudMode)
		btn.BackgroundColor3 = if minimalHudMode then C.CYAN_DARK else C.CARD_ROW
		if runHud ~= nil then
			runHud.setMinimalMode(minimalHudMode)
		end
	end, mainSettingsPage)

	-- FP5 item 294: HAPTICS ON/OFF for every motor pulse.
	makeSettingToggle("HapticsToggle", 7, "HAPTICS: ON", function(btn)
		local nextVal = not FlightController.getHapticsEnabled()
		FlightController.setHapticsEnabled(nextVal)
		btn.Text = Ftue.settingsToggleText("HapticsToggle", "HAPTICS", nextVal)
		btn.BackgroundColor3 = if nextVal then C.CYAN_DARK else C.CARD_ROW
	end, mainSettingsPage)

	-- FP5 items 307-309/313: door to the accessibility page.
	makeSettingToggle("AccessibilityPageButton", 8, "ACCESSIBILITY ›", function(_btn)
		setSettingsPage("access")
	end, mainSettingsPage)

	-- v2.3 Row 124: Abort Run button (visible only during active flight)
	local abortBtn = makeSettingToggle("AbortRunButton", 9, "ABORT RUN → HUB", function()
		setSettingsOpen(false)
		if onAbortRunCb ~= nil then
			onAbortRunCb()
		end
	end, mainSettingsPage)
	abortBtn.BackgroundColor3 = C.RED_DARK
	abortBtn.Visible = false
	abortRunBtnRef = abortBtn

	-- Accessibility page (items 307/308/309 + door to Help).
	makeSettingToggle("LeftHandedToggle", 1, "LEFT-HANDED: OFF", function(btn)
		leftHandedNow = not leftHandedNow
		if runHud ~= nil then
			runHud.setLeftHandedMode(leftHandedNow)
		end
		btn.Text = Ftue.settingsToggleText("LeftHandedToggle", "LEFT-HANDED", leftHandedNow)
		btn.BackgroundColor3 = if leftHandedNow then C.CYAN_DARK else C.CARD_ROW
	end, accessSettingsPage)

	makeSettingToggle("ColorblindToggle", 2, "COLORBLIND-SAFE: OFF", function(btn)
		colorblindNow = not colorblindNow
		EffectsController.setColorblindSafeMode(colorblindNow)
		btn.Text = Ftue.settingsToggleText("ColorblindToggle", "COLORBLIND-SAFE", colorblindNow)
		btn.BackgroundColor3 = if colorblindNow then C.CYAN_DARK else C.CARD_ROW
	end, accessSettingsPage)

	makeSettingToggle("ReduceShakeToggle", 3, "REDUCE SHAKE: OFF", function(btn)
		reduceShakeNow = not reduceShakeNow
		FlightController.setReduceShakeEnabled(reduceShakeNow)
		if runHud ~= nil then
			runHud.setReduceFlashes(reduceShakeNow)
		end
		btn.Text = Ftue.settingsToggleText("ReduceShakeToggle", "REDUCE SHAKE", reduceShakeNow)
		btn.BackgroundColor3 = if reduceShakeNow then C.CYAN_DARK else C.CARD_ROW
	end, accessSettingsPage)

	makeSettingToggle("HelpControlsButton", 4, "HELP / CONTROLS", function(_btn)
		setSettingsPage("help")
	end, accessSettingsPage)

	makeSettingToggle("AccessBackButton", 5, "BACK", function(_btn)
		setSettingsPage("main")
	end, accessSettingsPage)

	-- FP5 item 321: one-page HELP / CONTROLS diagram (Ftue data, no walls).
	local helpOrder = 0
	local function makeHelpLabel(text: string, color: Color3, sizePx: number, weight: number)
		helpOrder += 1
		local lbl = Instance.new("TextLabel")
		lbl.Name = "HelpLine_" .. tostring(helpOrder)
		lbl.LayoutOrder = helpOrder
		lbl.Size = UDim2.new(1, 0, 0, weight)
		lbl.BackgroundTransparency = 1
		lbl.Font = UiTheme.FONT_BOLD
		lbl.Text = text
		lbl.TextColor3 = color
		lbl.TextSize = sizePx
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 29
		lbl.Parent = helpSettingsPage
		return lbl
	end
	makeHelpLabel("HELP / CONTROLS", C.GOLD, 16, 24)
	for _, section in Ftue.controlsDiagram() do
		makeHelpLabel(section.platform, C.CYAN, 14, 20)
		for _, line in section.lines do
			makeHelpLabel("• " .. line, C.TEXT_WHITE, 14, 18)
		end
	end

	local helpLayout = helpSettingsPage:FindFirstChildOfClass("UIListLayout")
	if helpLayout ~= nil then
		helpLayout.Padding = UDim.new(0, 2)
	end

	makeSettingToggle("HelpBackButton", 99, "BACK", function(_btn)
		setSettingsPage("access")
	end, helpSettingsPage)

	setSettingsOpen = function(open: boolean)
		if settingsPopoverRef ~= nil then
			settingsPopoverRef.Visible = open
		end
		if settingsBackdropRef ~= nil then
			settingsBackdropRef.Visible = open
		end
		if open then
			setSettingsPage("main")
			settingsWarning.Visible = currentIsRace
			settingsWarning.Text = UiLayout.settingsRaceWarning(currentIsRace)
		end
		-- Solo runs pause (intent halted); races/spectate keep flying warned.
		local paused = open and isFlying and UiLayout.settingsPausesRun(currentIsRace, isSpectating)
		FlightController.setPausedBySettings(paused)
		updateWorldTagsHidden()
		updateFlightDim()
	end
	backdropDismissBtn.Activated:Connect(function()
		setSettingsOpen(false)
	end)

	settingsGearBtn.Activated:Connect(function()
		if abortRunBtnRef ~= nil then
			abortRunBtnRef.Visible = isFlying
		end
		setSettingsOpen(not settingsPopover.Visible)
	end)

	-- Row 110: BACK / ESC / Android back closes the topmost modal only.
	local function handleBackNav(): boolean
		local action = UiLayout.topModalAction({
			frenzyOpen = hub ~= nil and hub.isFrenzyOpen(),
			settingsOpen = settingsPopover.Visible,
			shopVisible = shop ~= nil and shop.root.Visible,
			hubDrawerOpen = hub ~= nil and hub.isDrawerOpen(),
		})
		if action == "close_frenzy" or action == "close_hub_drawer" then
			if hub ~= nil then
				hub.closeTopModal()
			end
		elseif action == "close_settings" then
			setSettingsOpen(false)
		elseif action == "close_shop" then
			if shop ~= nil then
				shop.closeFromBack()
			end
		else
			return false
		end
		return true
	end
	ContextActionService:BindAction(
		"DemolitionBackNav",
		function(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
			if inputState == Enum.UserInputState.Begin and handleBackNav() then
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		Enum.KeyCode.Escape,
		Enum.KeyCode.ButtonB
	)

	-- FP5 items 310/311: R / gamepad-A Fly Again, G Garage, Tab closes top modal.
	ContextActionService:BindAction(
		"DemolitionFlyAgainKey",
		function(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
			if inputState == Enum.UserInputState.Begin and isRunEndVisible and runEnd ~= nil then
				isRunEndVisible = false
				runEnd.flyAgain()
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		Enum.KeyCode.R,
		Enum.KeyCode.ButtonA
	)
	ContextActionService:BindAction(
		"DemolitionGarageKey",
		function(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
			if
				inputState == Enum.UserInputState.Begin
				and not isFlying
				and UserInputService:GetFocusedTextBox() == nil
			then
				HudController.openGarage()
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		Enum.KeyCode.G
	)
	ContextActionService:BindAction(
		"DemolitionTabClose",
		function(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
			if inputState == Enum.UserInputState.Begin and handleBackNav() then
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		Enum.KeyCode.Tab
	)

	-- Surface 1: Flight Run HUD + Phone Touch Controls
	runHud = RunHudSurface.create(screen, {
		onTouchSteer = function(x: number, y: number)
			FlightController.setTouchSteer(x, y)
		end,
		onTouchThrottle = function(active: boolean)
			FlightController.setTouchThrottle(active)
		end,
		onTouchAirBrake = function(active: boolean)
			FlightController.setTouchAirBrake(active)
		end,
		onLeaveRaceSpectate = function()
			if onRaceLeaveCb ~= nil then
				onRaceLeaveCb()
			end
		end,
		onSpectatePrev = function()
			HudController.spectateStep(-1)
		end,
		onSpectateNext = function()
			HudController.spectateStep(1)
		end,
		onExitSpectate = function()
			isSpectating = false
			currentSpectateUserId = nil
			FlightController.stopSpectating()
			spectateTargetEv:FireServer({ targetUserId = nil })
			if runHud ~= nil then
				runHud.hideSpectate()
			end
			if hub ~= nil and not isFlying then
				hub.setVisible(true)
			end
		end,
	})

	-- Surface 2: Run-End Screen
	runEnd = RunEndSurface.create(screen, {
		onFlyAgain = function(isCotD: boolean)
			isRunEndVisible = false
			if isCotD then
				testFlightReturnToGarage = false
			end
			startRunEv:FireServer({ isCotD = isCotD, testFlight = testFlightReturnToGarage })
		end,
		onGoHubUpgrades = function()
			isRunEndVisible = false
			FlightController.onReturnToHub()
			local returnToGarage = testFlightReturnToGarage
			testFlightReturnToGarage = false
			if
				returnToGarage
				or (
					latestState ~= nil
					and latestState.hasAffordableUpgrade == true
					and latestState.allUpgradesMaxed ~= true
				)
			then
				updateSettingsVisibility(false)
				if hub ~= nil then
					hub.setVisible(false)
				end
				if shop ~= nil then
					shop.setVisible(true)
					shop.refresh(latestState)
				end
			else
				updateSettingsVisibility(true)
				if shop ~= nil then
					shop.setVisible(false)
				end
				if hub ~= nil then
					hub.setVisible(true)
					if latestState ~= nil then
						hub.refresh(latestState)
					end
				end
			end
		end,
		onNotice = function(msg: string)
			HudController.showServerCallout(msg)
		end,
		-- FP5 item 201: Run 3 settle -> Starter Pack drawer, once.
		onShowStarterPack = function()
			isRunEndVisible = false
			if runEnd ~= nil then
				runEnd.hide()
			end
			updateSettingsVisibility(true)
			if shop ~= nil then
				shop.setVisible(false)
			end
			if hub ~= nil then
				hub.setVisible(true)
				if latestState ~= nil then
					hub.refresh(latestState)
				end
				hub.openDrawer("starter")
			end
		end,
		onOdometerTick = function()
			if onOdometerTickCb ~= nil then
				onOdometerTickCb()
			end
		end,
		onRaceRematch = function()
			isRunEndVisible = false
			startRunEv:FireServer({ raceRematch = true })
		end,
		onRaceEmote = function(emote: string)
			task.spawn(function()
				local okEmote, resEmote = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "race_emote", emote = emote })
				end)
				if okEmote and type(resEmote) == "table" and resEmote.ok then
					HudController.showServerCallout(emote)
				end
			end)
		end,
	})

	-- Surface 3: 4-Track Upgrade Shop (v2.3 Row 7/25: single-call BuyMax + silent debounce, zero rate_limited banner)
	shop = ShopSurface.create(screen, {
		onUpgradeLine = function(lineId: string, buyMax: boolean?, buyCount: number?)
			if upgradeInFlight then
				return
			end
			upgradeInFlight = true
			task.spawn(function()
				local ok, res = pcall(function()
					return upgradeLineFn:InvokeServer({
						lineId = lineId,
						buyMax = buyMax == true,
						buyCount = buyCount,
					})
				end)
				upgradeInFlight = false
				if not ok or type(res) ~= "table" or not res.ok then
					local reason = if type(res) == "table" then tostring(res.reason) else ""
					if reason == "insufficient_rubble" then
						HudController.showServerCallout("Not enough Rubble for that upgrade.")
					elseif reason == "max_level" then
						HudController.showServerCallout("Upgrade already MAXED!")
					end
					return
				end
				-- FP4 row 169: celebratory bolt-on chime on a confirmed purchase.
				if onBoltOnChimeCb ~= nil then
					onBoltOnChimeCb()
				elseif onOdometerTickCb ~= nil then
					onOdometerTickCb()
				end
			end)
		end,
		-- FP5 item 287: Tier Unlock chord + light tab-switch click.
		onTierUnlock = function()
			AudioController.playTierUnlockChord()
		end,
		onTabSwitch = function()
			AudioController.playTabClick()
		end,
		-- FP4 row 174: SPECIALIZATION CORE selector (one active core/loadout).
		onSelectSpecialization = function(specializationId: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "select_specialization",
						specializationId = specializationId,
					})
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout("Specialization Core updated!")
				else
					HudController.showServerCallout("Could not change Specialization Core.")
				end
			end)
		end,
		-- FP4 row 180: in-Garage COSMETICS / EQUIP quick-toggle.
		onEquipCosmetic = function(slot: string, cosmeticId: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "equip_cosmetic",
						slot = slot,
						cosmeticId = cosmeticId,
					})
				end)
				if not (ok and type(res) == "table" and res.ok) then
					HudController.showServerCallout("Could not equip that cosmetic.")
				end
			end)
		end,
		-- FP4 row 181: SAVE / RENAME / ICON for Build Loadout presets.
		onSaveLoadout = function(slotIndex: number?)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "save_loadout",
						slotIndex = slotIndex,
					})
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout("Build saved to loadout!")
				else
					HudController.showServerCallout("Could not save build.")
				end
			end)
		end,
		onRenameLoadout = function(slotIndex: number?, name: string?, icon: string?)
			task.spawn(function()
				local ok, res = pcall(function()
					local payload: { [string]: any } = {
						action = "rename_loadout",
						slotIndex = slotIndex,
					}
					if name ~= nil then
						payload.name = name
					end
					if icon ~= nil then
						payload.icon = icon
					end
					return redeemCodeFn:InvokeServer(payload)
				end)
				if not (ok and type(res) == "table" and res.ok) then
					HudController.showServerCallout("Could not rename loadout.")
				end
			end)
		end,
		-- FP4 row 187: Garage RESET / RESPEC (two-tap confirm lives in ShopSurface).
		onRespecTracks = function()
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "respec_tracks" })
				end)
				if ok and type(res) == "table" and res.ok and type(res.data) == "table" then
					local refund = math.floor((res.data.refund :: number?) or 0)
					local fee = math.floor((res.data.fee :: number?) or 0)
					HudController.showServerCallout(
						string.format("RESPEC! +%d RBL refunded (fee %d RBL)", refund, fee)
					)
				else
					HudController.showServerCallout(
						"RESPEC needs more Rubble for the fee — fly a run first!"
					)
				end
			end)
		end,
		onLaunchFromGarage = function()
			testFlightReturnToGarage = false
			UiTheme.setModalBlur(false)
			updateSettingsVisibility(true)
			startRunEv:FireServer({ isCotD = false })
		end,
		onTestFlight = function()
			-- FP5 item 111: test-fire the Garage Loadout; run-end returns
			-- straight back to the Garage when desired.
			testFlightReturnToGarage = true
			UiTheme.setModalBlur(false)
			updateSettingsVisibility(true)
			startRunEv:FireServer({ isCotD = false, testFlight = true })
		end,
		-- Fix Pass 4 row 21: unaffordable Garage taps land on RUBBLE PACKS.
		onNeedMoreRubble = function()
			if shop ~= nil then
				shop.setVisible(false)
			end
			updateSettingsVisibility(true)
			if hub ~= nil then
				hub.setVisible(true)
				if latestState ~= nil then
					hub.refresh(latestState)
				end
				hub.openShopPacks()
			end
		end,
		onSelectLoadout = function(slotIndex: number)
			task.spawn(function()
				local ok, res = pcall(function()
					return selectLoadoutFn:InvokeServer({ slotIndex = slotIndex })
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout(
						string.format("Switched to Loadout %d", slotIndex)
					)
				else
					HudController.showServerCallout("Could not switch loadout.")
				end
			end)
		end,
		onClose = function()
			-- FP4 row 189: ease the backdrop blur away (no black flash).
			UiTheme.setModalBlurAnimated(false)
			updateSettingsVisibility(true)
			if hub ~= nil and not isFlying then
				hub.setVisible(true)
				if latestState ~= nil then
					hub.refresh(latestState)
				end
			end
		end,
		onNotice = function(msg: string)
			HudController.showServerCallout(msg)
		end,
	})

	-- Surface 4: Hub Surface
	hub = HubSurface.create(screen, {
		onLaunchNormal = function()
			testFlightReturnToGarage = false
			setSettingsOpen(false)
			startRunEv:FireServer({ isCotD = false })
		end,
		onLaunchCotD = function(loanerSpecializationId: string?)
			-- FP5 item 322: brand-new pilots stay on the teaching stretch.
			local profNow = if latestState ~= nil and type(latestState.profile) == "table"
				then latestState.profile
				else {}
			if not Ftue.modeUnlocked(profNow) then
				HudController.showServerCallout(Ftue.FIRST_RUN_UNLOCK_TOOLTIP)
				return
			end
			testFlightReturnToGarage = false
			setSettingsOpen(false)
			startRunEv:FireServer({
				isCotD = true,
				loanerSpecializationId = loanerSpecializationId or "",
			})
		end,
		onOpenShop = function()
			setSettingsOpen(false)
			updateSettingsVisibility(false)
			if hub ~= nil then
				hub.setVisible(false)
			end
			if shop ~= nil then
				UiTheme.setModalBlur(true, 10)
				shop.setVisible(true)
				if latestState ~= nil then
					shop.refresh(latestState)
				end
			end
		end,
		onCondemn = function()
			task.spawn(function()
				local ok, res = pcall(function()
					return condemnFn:InvokeServer()
				end)
				if ok and type(res) == "table" and res.ok then
					local lvl = if type(res.data) == "table"
						then tostring(res.data.condemnLevel)
						else "1"
					HudController.showServerCallout(
						"CONDEMN COMPLETE! Permanent Rubble multiplier upgraded (Lv " .. lvl .. ")!"
					)
				else
					HudController.showServerCallout(
						"CONDEMN locked — deal more lifetime demolition damage to unlock!"
					)
				end
			end)
		end,
		onSpectate = function(targetUserId: number)
			setSettingsOpen(false)
			spectateTargetEv:FireServer({ targetUserId = targetUserId })
		end,
		onRedeemCode = function(code: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({ code = code })
				end)
				if ok and type(res) == "table" and res.ok then
					local grant = if type(res.data) == "table"
						then tostring(res.data.rubbleGranted or 0)
						else "0"
					HudController.showServerCallout(
						string.format(
							"Code Redeemed: %s!",
							UiTheme.formatRubbleDelta(tonumber(grant) or 0)
						)
					)
				else
					local reason = if type(res) == "table" then tostring(res.reason) else "invalid"
					HudController.showServerCallout("Code rejected: " .. reason)
				end
			end)
		end,
		onClaimDailyLogin = function()
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "claim_daily_login" })
				end)
				if ok and type(res) == "table" and res.ok and type(res.data) == "table" then
					HudController.showServerCallout(
						string.format(
							"DAY %d REWARD CLAIMED! %s!",
							math.floor((res.data.day :: number?) or 1),
							UiTheme.formatRubbleDelta((res.data.rubble :: number?) or 0)
						)
					)
				else
					HudController.showServerCallout("Daily reward already claimed today!")
				end
			end)
		end,
		-- FP5 item 232: SHOW PB GHOST settings toggle.
		onTogglePBGhost = function(enabled: boolean)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "toggle_pb_ghost",
						enabled = enabled,
					})
				end)
				if ok and type(res) == "table" and res.ok and type(res.data) == "table" then
					local onNow = false
					if type(res.data.showPBGhost) == "boolean" then
						onNow = res.data.showPBGhost :: boolean
					end
					HudController.showServerCallout(
						if onNow then "PB GHOST: ON — race yourself!" else "PB GHOST: OFF"
					)
				else
					HudController.showServerCallout("PB Ghost toggle failed — try again!")
				end
			end)
		end,
		-- FP5 item 235: What's New gift claim.
		onClaimWhatsNewGift = function()
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "claim_whats_new_gift" })
				end)
				if ok and type(res) == "table" and res.ok and type(res.data) == "table" then
					HudController.showServerCallout(
						"UPDATE GIFT! "
							.. UiTheme.formatRubbleDelta((res.data.rubbleGranted :: number?) or 0)
							.. " claimed!"
					)
				else
					HudController.showServerCallout("Update gift already claimed!")
				end
			end)
		end,
		-- FP5 item 237: Railside Studio group decal claim (server-verified).
		onClaimGroupPerk = function()
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "claim_group_perk" })
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout("Railside Studio decal unlocked!")
				else
					local reason237 = if type(res) == "table" then tostring(res.reason) else "?"
					if reason237 == "already_claimed" then
						HudController.showServerCallout("Railside Studio decal already owned!")
					else
						HudController.showServerCallout(
							"Join the Railside Studio group to claim the decal!"
						)
					end
				end
			end)
		end,
		onRerollContract = function(slotIndex: number)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "reroll_contract",
						slotIndex = slotIndex,
					})
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout("Contract rerolled!")
				else
					HudController.showServerCallout("Daily reroll limit reached!")
				end
			end)
		end,
		onEquipCosmetic = function(slot: string, cosmeticId: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "equip_cosmetic",
						slot = slot,
						cosmeticId = cosmeticId,
					})
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout("Cosmetic equipped!")
				end
			end)
		end,
		onPlayCosmeticSound = function(cosmeticId: string)
			AudioController.playCosmeticPreview(cosmeticId)
		end,
		onStartCosmeticTrial = function(itemId: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "start_cosmetic_trial",
						itemId = itemId,
					})
				end)
				if ok and type(res) == "table" and res.ok then
					local cid = ""
					if type(res.data) == "table" then
						cid = tostring(res.data.cosmeticId or "")
					end
					HudController.showServerCallout(
						"FREE TRIAL EQUIPPED FOR 1 RUN: " .. cid .. " - hit LAUNCH!"
					)
				else
					local reason = if type(res) == "table"
						then tostring(res.reason)
						else "unavailable"
					HudController.showServerCallout("Trial unavailable: " .. reason)
				end
			end)
		end,
		-- FP5 item 186: Randomize-equipped toggle (server enforces 5+ owned).
		onToggleRandomizeCosmetics = function(enabled: boolean)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "toggle_randomize_cosmetics",
						enabled = enabled,
					})
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout(
						if enabled
							then "RANDOMIZE LOOK ON - fresh cosmetics every run!"
							else "Randomize look off."
					)
				else
					HudController.showServerCallout(
						"Randomize needs 5+ owned skins/trails - keep collecting!"
					)
				end
			end)
		end,
		-- FP5 item 199: Wishlist / Pin tracker.
		onSetWishlist = function(itemId: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "set_wishlist",
						itemId = itemId,
					})
				end)
				if ok and type(res) == "table" and res.ok then
					HudController.showServerCallout(
						if itemId == ""
							then "Wishlist goal cleared."
							else "Cosmetic goal pinned - chase it!"
					)
				else
					HudController.showServerCallout("Could not pin that cosmetic goal.")
				end
			end)
		end,
		-- FP5 item 194: VIP daily bonus chest (once per UTC day).
		onClaimVipDaily = function()
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "claim_vip_daily" })
				end)
				if ok and type(res) == "table" and res.ok then
					local amount = 0
					if type(res.data) == "table" then
						amount = math.floor((res.data.rubbleGranted :: number?) or 0)
					end
					HudController.showServerCallout(
						"VIP DAILY CHEST OPENED! " .. UiTheme.formatRubbleDelta(amount) .. "!"
					)
				else
					local reason = if type(res) == "table"
						then tostring(res.reason)
						else "unavailable"
					HudController.showServerCallout("VIP chest unavailable: " .. reason)
				end
			end)
		end,
		-- FP5 item 208: THANK the Frenzy buyer from the hub.
		onThankFrenzy = function()
			task.spawn(function()
				local okThank, resThank = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "thank_frenzy_buyer" })
				end)
				if okThank and type(resThank) == "table" and resThank.ok then
					HudController.showServerCallout("Thanks sent! The Frenzy buyer gets +10 RBL!")
				else
					local reason = if type(resThank) == "table"
						then tostring(resThank.reason)
						else "unavailable"
					HudController.showServerCallout("Thank unavailable: " .. reason)
				end
			end)
		end,
		onBuyRubbleSink = function(sinkId: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "buy_rubble_sink",
						sinkId = sinkId,
					})
				end)
				if ok and type(res) == "table" and res.ok and type(res.data) == "table" then
					HudController.showServerCallout(
						string.format(
							"MASTER COSMETIC UNLOCKED: %s!",
							tostring(res.data.cosmeticId or "cosmetic")
						)
					)
				else
					local reason = if type(res) == "table" then tostring(res.reason) else "failed"
					if reason == "insufficient_rubble" then
						HudController.showServerCallout(
							"Not enough Rubble yet — keep demolishing!"
						)
					elseif reason == "already_owned" or reason == "all_owned" then
						HudController.showServerCallout("You already own that Master cosmetic!")
					else
						HudController.showServerCallout("Sink purchase failed: " .. reason)
					end
				end
			end)
		end,
		onQueueRace = function(
			mode: string,
			openBuilds: boolean,
			autoBackfill: boolean?,
			raceKind: string?,
			loanerSpecializationId: string?
		)
			-- FP5 item 322: races unlock after the first completed run.
			local profRace = if latestState ~= nil and type(latestState.profile) == "table"
				then latestState.profile
				else {}
			if not Ftue.modeUnlocked(profRace) then
				HudController.showServerCallout(Ftue.FIRST_RUN_UNLOCK_TOOLTIP)
				return
			end
			testFlightReturnToGarage = false
			setSettingsOpen(false)
			startRunEv:FireServer({
				isCotD = false,
				raceMode = mode,
				openBuilds = openBuilds,
				autoBackfill = autoBackfill == true,
				wantsBots = if mode == "duel" then false else autoBackfill == true,
				raceKind = raceKind or "sprint",
				loanerSpecializationId = loanerSpecializationId or "",
			})
		end,
		onRaceReady = function(ready: boolean)
			task.spawn(function()
				local okReady, resReady = pcall(function()
					return redeemCodeFn:InvokeServer({ action = "race_ready", ready = ready })
				end)
				if okReady and type(resReady) == "table" and resReady.ok then
					HudController.showServerCallout(if ready then "READY!" else "Not ready")
				end
			end)
		end,
		onInviteRacer = function(targetUserId: number)
			task.spawn(function()
				local okInv, resInv = pcall(function()
					return redeemCodeFn:InvokeServer({
						action = "invite_racer",
						targetUserId = targetUserId,
					})
				end)
				if okInv and type(resInv) == "table" and resInv.ok then
					HudController.showServerCallout("Race invite sent!")
				else
					HudController.showServerCallout("Could not send that invite.")
				end
			end)
		end,
		onNotice = function(msg: string)
			HudController.showServerCallout(msg)
		end,
	})

	-- Fix Pass 4 row 23: pull live Robux prices in the background; refresh
	-- surfaces when any price arrives so labels update without a restart.
	UiTheme.refreshLivePrices(function()
		if latestState ~= nil then
			if hub ~= nil then
				hub.refresh(latestState)
			end
			if shop ~= nil then
				shop.refresh(latestState)
			end
		end
	end)

	-- FP5 item 217: Robux prompts never interrupt active flight.
	UiTheme.setFlightGuardProvider(function()
		return isFlying
	end)
	-- FP5 item 339: garage opens ping the first-run funnel (OpenedGarage).
	garageOpenedHook = function()
		task.spawn(function()
			pcall(function()
				redeemCodeFn:InvokeServer({ action = "first_run_funnel", step = "OpenedGarage" })
			end)
		end)
	end
	-- FP5 item 215: forward every Robux funnel step to the server logger.
	UiTheme.setFunnelHook(function(step: string, itemId: string)
		task.spawn(function()
			pcall(function()
				redeemCodeFn:InvokeServer({
					action = "log_robux_funnel",
					step = step,
					itemId = itemId,
				})
			end)
		end)
	end)
	-- FP5 item 213: a finished Game Pass prompt asks the server to
	-- re-verify ownership live (UserOwnsGamePassAsync) and refresh.
	UiTheme.setPurchaseFinishedHook(function(itemId: string, purchased: boolean)
		if not purchased then
			return
		end
		task.spawn(function()
			local okPass, resPass = pcall(function()
				return redeemCodeFn:InvokeServer({
					action = "gamepass_purchase_finished",
					itemId = itemId,
				})
			end)
			if okPass and type(resPass) == "table" and resPass.ok then
				HudController.showPurchaseCelebration(itemId)
			end
		end)
	end)
	-- FP5 item 325: static labels localize, dynamic counters do not.
	UiTheme.applyLocalizationReadiness(screen)
end

function HudController.openHubDrawer(drawerName: string)
	if hub ~= nil and not isFlying then
		hub.setVisible(true)
		hub.openDrawer(drawerName)
	end
end

function HudController.onStateSync(state: { [string]: any })
	latestState = state
	if type(state.courseIndex) == "number" then
		HudController.updateYourPadMarker(math.floor(state.courseIndex :: number))
	end
	-- Row 147: the shared-world chest "!" hides for players who already
	-- claimed today (LocalTransparencyModifier is client-local).
	local claimedToday = state.dailyLoginAvailable ~= true
	local hubFolder = Workspace:FindFirstChild("Hub")
	if hubFolder ~= nil then
		for _, partName in
			{
				"DailyExclaimBar",
				"DailyExclaimDot",
				"DailySupplyArrowShaft",
				"DailySupplyArrowHead",
			}
		do
			local exclaim = hubFolder:FindFirstChild(partName, true)
			if exclaim ~= nil and exclaim:IsA("BasePart") then
				(exclaim :: BasePart).LocalTransparencyModifier = if claimedToday then 1 else 0
			end
		end
	end
	-- FP5 items 155/160: personal Hall of Records + Contracts board
	-- text is rendered client-locally from this pilot's own profile.
	local profileNow = if type(state.profile) == "table" then state.profile else {}
	if hubFolder ~= nil then
		local hallWall = hubFolder:FindFirstChild("HallOfRecordsWall", true)
		local hallBody = if hallWall ~= nil then hallWall:FindFirstChild("Body", true) else nil
		if hallBody ~= nil and hallBody:IsA("TextLabel") then
			(hallBody :: TextLabel).Text = HubLayout.hallOfRecordsText(profileNow)
		end
		local contractsBoard = hubFolder:FindFirstChild("ContractsMissionBoard", true)
		local contractsBody = if contractsBoard ~= nil
			then contractsBoard:FindFirstChild("Body", true)
			else nil
		if contractsBody ~= nil and contractsBody:IsA("TextLabel") then
			local activeContracts = if type(profileNow.ActiveContracts) == "table"
				then profileNow.ActiveContracts
				else {}
			(contractsBody :: TextLabel).Text = HubLayout.contractsBoardText(activeContracts)
		end
		-- FP5 item 166: Session-1 chevrons light only on the active leg.
		local chevronStage =
			HubLayout.chevronStageForRuns(math.floor((profileNow.LifetimeRuns :: number?) or 0))
		for _, desc in hubFolder:GetDescendants() do
			if desc:IsA("BasePart") then
				local stageAttr = desc:GetAttribute("ChevronStage")
				if stageAttr ~= nil then
					(desc :: BasePart).LocalTransparencyModifier = if stageAttr == chevronStage
						then 0
						else 1
				end
			end
		end
	end
	applyHubWalkSpeed()
	if hub ~= nil then
		hub.refresh(state)
	end
	if shop ~= nil then
		shop.refresh(state)
	end
end

function HudController.setInFlight(
	inFlight: boolean,
	isFirstRun: boolean?,
	isCotD: boolean?,
	isLoaner: boolean?,
	isRace: boolean?
)
	isFlying = inFlight
	currentIsRace = inFlight and isRace == true
	if inFlight then
		if yourPadTween ~= nil then
			yourPadTween:Cancel()
		end
		if yourPadArrow ~= nil then
			yourPadArrow.Transparency = 1
		end
	elseif lastCourseIndex > 0 then
		HudController.updateYourPadMarker(lastCourseIndex)
	end
	if not inFlight then
		applyHubWalkSpeed()
	end
	if inFlight then
		isSpectating = false
		isRunEndVisible = false
		UiTheme.setModalBlur(false)
		updateSettingsVisibility(true)
		if runHud ~= nil then
			runHud.hideSpectate()
			runHud.setVisible(true)
			runHud.setModePill(isCotD == true, isLoaner, isRace == true)
			runHud.showIgnitionBeat(isFirstRun)
		end
		if hub ~= nil then
			hub.setVisible(false)
		end
		if shop ~= nil then
			shop.setVisible(false)
		end
		if runEnd ~= nil then
			runEnd.hide()
		end
		updateWorldTagsHidden()
	else
		if runHud ~= nil then
			runHud.setVisible(false)
		end
	end
	updateFlightDim()
end

function HudController.triggerDamageFlash()
	if runHud ~= nil then
		runHud.triggerDamageFlash()
	end
end

function HudController.triggerPickupFlash(kind: string, amount: number?)
	if runHud ~= nil then
		runHud.triggerPickupFlash(kind, amount)
	end
end

function HudController.triggerChainDrop()
	if runHud ~= nil then
		runHud.triggerChainDrop()
	end
end

-- FP5 items 4/5/8/10/14: reticle hitmarker + status stamp + shield pop.
function HudController.triggerHitmarker(
	isCorePart: boolean,
	isWeakPoint: boolean,
	isRicochet: boolean,
	destroyedCore: boolean,
	normal: any?
)
	if runHud ~= nil then
		local kind = ReticleHud.hitmarkerKind(
			isCorePart == true,
			isWeakPoint == true,
			isRicochet == true,
			destroyedCore == true
		)
		runHud.triggerHitmarker(kind, isCorePart == true or destroyedCore == true, normal)
	end
end

function HudController.triggerStatusStamp(text: string)
	if runHud ~= nil then
		runHud.triggerStatusStamp(text)
	end
end

function HudController.triggerShieldPop()
	if runHud ~= nil then
		runHud.triggerShieldPop()
	end
end

function HudController.showContractToast(label: string, reward: number)
	if runHud ~= nil then
		runHud.showContractToast(label, reward)
	end
end

-- Row 99: milestone banners ride the theme lane and outrank sonic callouts.
function HudController.showMilestoneToast(text: string)
	if runHud ~= nil then
		runHud.showMilestoneToast(text)
	end
end

function HudController.showGateToast(gateText: string)
	if runHud ~= nil then
		runHud.showGateToast(gateText)
	end
end

function HudController.showEmergencyRefuel(
	isCotD: boolean,
	onDone: () -> (),
	curDist: number?,
	curChain: number?,
	endReason: string?
)
	-- v2.3 Row 23/24: Hide flight HUD and Settings gear behind Emergency Refuel modal
	if runHud ~= nil then
		runHud.setVisible(false)
	end
	updateSettingsVisibility(false)
	EffectsController.setWorldTagsHidden(true)
	FlightController.setWorldTagsHidden(true)
	if runEnd ~= nil then
		local bestDist = if latestState ~= nil
				and type(latestState.profile) == "table"
				and type(latestState.profile.BestDistance) == "number"
			then latestState.profile.BestDistance
			else 0
		runEnd.showEmergencyRefuel(isCotD, onDone, curDist, bestDist, curChain, endReason)
	else
		onDone()
	end
end

-- Fix Pass 4 row 25: celebratory purchase VFX (gold confetti burst) + chime
-- hook (registered by ClientBootstrap) whenever a Robux purchase completes.
function HudController.showPurchaseCelebration(itemName: string)
	if onPurchaseHookCb ~= nil then
		onPurchaseHookCb(itemName)
	end
	-- FP5 item 224: one crisp restored/applied toast for every completion.
	HudController.showServerCallout("Purchase Restored / Applied! " .. itemName)
	local screen = screenGuiRef
	if screen == nil then
		return
	end
	local C = UiTheme.COLORS
	local burst = Instance.new("Frame")
	burst.Name = "PurchaseCelebrationBurst"
	burst.Size = UDim2.fromOffset(280, 110)
	burst.AnchorPoint = Vector2.new(0.5, 0)
	burst.Position = UDim2.new(0.5, 0, 0, UiTheme.getSafeTopInset() + 96)
	burst.BackgroundTransparency = 1
	burst.ZIndex = 40
	burst.Parent = screen
	for i = 1, 14 do
		local piece = Instance.new("Frame")
		piece.Name = "Confetti_" .. tostring(i)
		piece.Size = UDim2.fromOffset(8, 12)
		piece.Position = UDim2.fromOffset(128 + (i - 7) * 16, 18)
		piece.Rotation = (i * 37) % 70 - 35
		piece.BackgroundColor3 = if i % 3 == 0
			then C.GOLD
			elseif i % 3 == 1 then C.CYAN
			else C.ORANGE
		piece.BorderSizePixel = 0
		piece.ZIndex = 41
		piece.Parent = burst
		UiTheme.addCorner(piece, 2)
		TweenService:Create(
			piece,
			TweenInfo.new(0.9 + (i % 4) * 0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Position = UDim2.fromOffset(128 + (i - 7) * 34, 78 + (i % 3) * 10),
				BackgroundTransparency = 1,
			}
		):Play()
	end
	task.delay(1.6, function()
		if burst.Parent ~= nil then
			burst:Destroy()
		end
	end)
end

-- FP5 item 205: hide the refuel overlay when the purchase lands and the
-- server resumes the run (the countdown nonce is cancelled).
function HudController.hideEmergencyRefuel()
	if runEnd ~= nil then
		runEnd.hideEmergencyRefuel()
	end
	updateSettingsVisibility(true)
end

-- FP5 item 203: animate TOTAL RUBBLE doubling on a 2x This Run purchase.
function HudController.animateDoubleThisRun(bonusRubble: number)
	if runEnd ~= nil then
		runEnd.animateDoubleThisRun(bonusRubble)
	end
end

-- FP5 item 208: Frenzy thank-you confetti + toast for the buyer.
function HudController.showFrenzyThankToast(message: string)
	HudController.showPurchaseCelebration(message)
	HudController.showServerCallout(message)
end

function HudController.onFlightTick(state: { [string]: any })
	if type(state.isRace) == "boolean" then
		currentIsRace = state.isRace
	end
	if runHud ~= nil then
		runHud.updateTick(state)
	end
end

function HudController.updateRivalPin(rivalName: string?, metersAhead: number?)
	if runHud ~= nil then
		runHud.updateRivalPin(rivalName, metersAhead)
	end
end

function HudController.updateRaceStandings(standings: any, raceState: any?)
	if type(raceState) == "table" then
		local localPlayer = Players.LocalPlayer
		if localPlayer ~= nil then
			raceState.myUserId = localPlayer.UserId
		end
	end
	if runHud ~= nil then
		runHud.updateRaceStandings(standings, raceState)
	end
end

-- FP4 row 74: spectate the remaining field after your race run ended early.
function HudController.showRaceSpectate(leaderName: string)
	if runHud ~= nil then
		runHud.showRaceSpectate(leaderName)
	end
end

function HudController.hideRaceSpectate()
	if runHud ~= nil then
		runHud.hideRaceSpectate()
	end
end

function HudController.onRunSettled(res: { [string]: any })
	HudController.setInFlight(false)
	isRunEndVisible = true
	updateFlightDim()
	-- v2.3 Row 23: Hide Settings gear while full-screen RUN COMPLETE modal is open
	updateSettingsVisibility(false)
	updateWorldTagsHidden()
	if calloutBanner ~= nil then
		calloutBanner.Visible = false
	end
	if hub ~= nil then
		hub.setVisible(false)
	end
	if shop ~= nil then
		shop.setVisible(false)
	end
	if runEnd ~= nil then
		local profile = if latestState ~= nil and type(latestState.profile) == "table"
			then latestState.profile
			else nil
		runEnd.show(res, profile)
	end
end

function HudController.onSpectateChanged(payload: { [string]: any })
	if payload.targetUserId == nil then
		isSpectating = false
		currentSpectateUserId = nil
		FlightController.stopSpectating()
		if runHud ~= nil then
			runHud.hideSpectate()
		end
		if hub ~= nil and not isFlying then
			hub.setVisible(true)
		end
	else
		isSpectating = true
		if type(payload.targetUserId) == "number" then
			currentSpectateUserId = math.floor(payload.targetUserId :: number)
		end
		if hub ~= nil then
			hub.setVisible(false)
		end
		if shop ~= nil then
			shop.setVisible(false)
		end
		if runHud ~= nil then
			runHud.showSpectate(tostring(payload.targetName or "Flyer"), 0, 1)
		end
	end
end

function HudController.onSpectateTick(payload: { [string]: any })
	if not isSpectating then
		return
	end
	if runHud ~= nil then
		runHud.showSpectate(
			tostring(payload.targetName or "Flyer"),
			if type(payload.distance) == "number" then payload.distance else 0,
			if type(payload.chainMultiplier) == "number" then payload.chainMultiplier else 1
		)
	end
end

-- FP4 row 150: PREV/NEXT stepping through the live flyer list.
function HudController.spectateStep(direction: number)
	local ids: { number } = {}
	if latestState ~= nil and type(latestState.activeFlyers) == "table" then
		for _, f in latestState.activeFlyers do
			if type(f) == "table" and type(f.userId) == "number" then
				table.insert(ids, f.userId)
			end
		end
	end
	local target = HubLayout.spectateStepTarget(ids, currentSpectateUserId, direction)
	if target == nil then
		HudController.showServerCallout("No other flyers to spectate right now.")
		return
	end
	if spectateTargetEvRef ~= nil then
		spectateTargetEvRef:FireServer({ targetUserId = target })
	end
end

-- FP4 row 143: hangar bay prompt opens the Rocket Garage surface.
function HudController.openGarage()
	if shop == nil or isFlying then
		return
	end
	setSettingsOpen(false)
	updateSettingsVisibility(false)
	if hub ~= nil then
		hub.setVisible(false)
	end
	UiTheme.setModalBlur(true, 10)
	shop.setVisible(true)
	if garageOpenedHook ~= nil then
		garageOpenedHook()
	end
	if latestState ~= nil then
		shop.refresh(latestState)
	end
end

-- FP4 row 148: codes kiosk opens the shop drawer on DAILY/CODES.
function HudController.openCodesDrawer()
	if hub == nil or isFlying then
		return
	end
	hub.setVisible(true)
	if hub.openCodes ~= nil then
		hub.openCodes()
	end
end

-- FP4 row 156: floating YOU arrow bobbing over your assigned launch pad.
function HudController.updateYourPadMarker(courseIndex: number)
	lastCourseIndex = courseIndex
	if isFlying then
		return
	end
	local hubFolder = Workspace:FindFirstChild("Hub")
	local pads = if hubFolder ~= nil then hubFolder:FindFirstChild("RocketPads") else nil
	local pad = if pads ~= nil then pads:FindFirstChild("Pad_" .. tostring(courseIndex)) else nil
	if pad == nil or not pad:IsA("BasePart") then
		return
	end
	local padPart = pad :: BasePart
	if yourPadArrow == nil or yourPadArrow.Parent == nil then
		local arrow = Instance.new("Part")
		arrow.Name = "YourPadArrow"
		arrow.Anchored = true
		arrow.CanCollide = false
		arrow.CanQuery = false
		arrow.CanTouch = false
		arrow.CastShadow = false
		arrow.Size = Vector3.new(2.2, 2.2, 2.2)
		arrow.Material = Enum.Material.Neon
		arrow.Color = Color3.fromRGB(255, 205, 60)
		arrow.Parent = Workspace
		yourPadArrow = arrow
	end
	local arrow = yourPadArrow :: Part
	arrow.Transparency = 0
	local basePos = padPart.Position + Vector3.new(0, 15, 0)
	arrow.CFrame = CFrame.new(basePos) * CFrame.Angles(0, 0, math.rad(45))
	if yourPadTween ~= nil then
		yourPadTween:Cancel()
	end
	local bobTween = TweenService:Create(
		arrow,
		TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Position = basePos + Vector3.new(0, 2.2, 0) }
	)
	yourPadTween = bobTween
	bobTween:Play()
end

return HudController
