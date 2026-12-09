--!strict
--[[
	HudController — v2.2 orchestrator for Demolition Day UI surfaces.

	- Slim, non-blocking ServerCalloutBanner anchored below the top HUD (<=2.5s auto-dismiss,
	  never covering Fuel, Hull, Score, or Run Complete) (Rows 1, 4).
	- Compact Settings gear icon tucking MUSIC ON/OFF, INV-Y ON/OFF, and Low/High Graphics
	  Quality (shadows & debris for older phones) into a clean popover (Row 15).
	- Coordinates RunHudSurface, RunEndSurface, ShopSurface, HubSurface, and Modal Blur (Row 14).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local FlightController = require(script.Parent.FlightController)
local HubSurface = require(script.Parent.ui.HubSurface)
local RunEndSurface = require(script.Parent.ui.RunEndSurface)
local RunHudSurface = require(script.Parent.ui.RunHudSurface)
local ShopSurface = require(script.Parent.ui.ShopSurface)
local UiTheme = require(script.Parent.ui.UiTheme)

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
local isRunEndVisible = false
local lowGraphicsMode = false
local onMusicMuteToggle: (() -> boolean)? = nil
local onOdometerTickCb: (() -> ())? = nil
local onGraphicsToggleCb: ((boolean) -> ())? = nil

function HudController.setAudioHooks(toggleMute: () -> boolean, odometerTick: () -> ())
	onMusicMuteToggle = toggleMute
	onOdometerTickCb = odometerTick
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
	local targetY = topInset + 56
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
	screen.IgnoreGuiInset = true
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = playerGui

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local startRunEv = remotes:WaitForChild("StartRun") :: RemoteEvent
	local upgradeLineFn = remotes:WaitForChild("UpgradeLine") :: RemoteFunction
	local selectLoadoutFn = remotes:WaitForChild("SelectLoadout") :: RemoteFunction
	local condemnFn = remotes:WaitForChild("Condemn") :: RemoteFunction
	local redeemCodeFn = remotes:WaitForChild("RedeemCode") :: RemoteFunction
	local spectateTargetEv = remotes:WaitForChild("SpectateTarget") :: RemoteEvent

	-- Slim, non-blocking Server Callout toast anchored BELOW the HUD (Rows 1, 4)
	local topInset = UiTheme.getSafeTopInset()
	local C = UiTheme.COLORS
	local banner = Instance.new("Frame")
	banner.Name = "ServerCalloutBanner"
	banner.Size = UDim2.new(0.54, 0, 0, 30)
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, topInset + 56)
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

	-- Compact Settings Gear Icon + Popover (MUSIC ON/OFF, INV-Y, Graphics Quality — Row 15)
	local settingsGearBtn = Instance.new("TextButton")
	settingsGearBtn.Name = "SettingsGearButton"
	settingsGearBtn.Size = UDim2.fromOffset(38, 38)
	settingsGearBtn.Position = UDim2.new(1, -50, 0, topInset + 4)
	settingsGearBtn.Font = UiTheme.FONT_DISPLAY
	settingsGearBtn.Text = "⚙"
	settingsGearBtn.TextColor3 = C.TEXT_WHITE
	settingsGearBtn.TextSize = 20
	settingsGearBtn.ZIndex = 26
	settingsGearBtn.Parent = screen
	UiTheme.styleButton(settingsGearBtn, C.PANEL_NAVY, C.BORDER_SUBTLE, 10)

	local settingsPopover = Instance.new("Frame")
	settingsPopover.Name = "SettingsPopover"
	settingsPopover.Size = UDim2.fromOffset(196, 152)
	settingsPopover.Position = UDim2.new(1, -208, 0, topInset + 48)
	settingsPopover.BackgroundColor3 = C.PANEL_NAVY
	settingsPopover.Visible = false
	settingsPopover.ZIndex = 28
	settingsPopover.Parent = screen
	UiTheme.styleCard(settingsPopover, C.CYAN, 12, 2)

	local popLayout = Instance.new("UIListLayout")
	popLayout.Padding = UDim.new(0, 8)
	popLayout.SortOrder = Enum.SortOrder.LayoutOrder
	popLayout.Parent = settingsPopover
	UiTheme.addPadding(settingsPopover, 10, 10, 10, 10)

	local function makeSettingToggle(
		name: string,
		order: number,
		initialText: string,
		onClick: (TextButton) -> ()
	): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, 38)
		btn.Font = UiTheme.FONT_DISPLAY
		btn.Text = initialText
		btn.TextColor3 = C.TEXT_WHITE
		btn.TextSize = 13
		btn.ZIndex = 29
		btn.Parent = settingsPopover
		UiTheme.styleButton(btn, C.CARD_ROW, C.BORDER_SUBTLE, 8)
		btn.Activated:Connect(function()
			onClick(btn)
		end)
		return btn
	end

	makeSettingToggle("MusicToggle", 1, "MUSIC: ON", function(btn)
		if onMusicMuteToggle ~= nil then
			local muted = onMusicMuteToggle()
			btn.Text = if muted then "MUSIC: OFF" else "MUSIC: ON"
			btn.BackgroundColor3 = if muted then C.CARD_DARK else C.GREEN_DARK
		end
	end)

	makeSettingToggle("InvertYToggle", 2, "INVERT-Y: OFF", function(btn)
		local nextVal = not FlightController.getInvertY()
		FlightController.setInvertY(nextVal)
		btn.Text = if nextVal then "INVERT-Y: ON" else "INVERT-Y: OFF"
		btn.BackgroundColor3 = if nextVal then C.ORANGE_DARK else C.CARD_ROW
	end)

	makeSettingToggle("GraphicsQualityToggle", 3, "GRAPHICS: HIGH", function(btn)
		lowGraphicsMode = not lowGraphicsMode
		Lighting.GlobalShadows = not lowGraphicsMode
		btn.Text = if lowGraphicsMode then "GRAPHICS: LOW" else "GRAPHICS: HIGH"
		btn.BackgroundColor3 = if lowGraphicsMode then C.CYAN_DARK else C.CARD_ROW
		if onGraphicsToggleCb ~= nil then
			onGraphicsToggleCb(lowGraphicsMode)
		end
	end)

	settingsGearBtn.Activated:Connect(function()
		settingsPopover.Visible = not settingsPopover.Visible
	end)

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
		onExitSpectate = function()
			isSpectating = false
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
			startRunEv:FireServer({ isCotD = isCotD })
		end,
		onGoHubUpgrades = function()
			isRunEndVisible = false
			FlightController.onReturnToHub()
			if latestState ~= nil and latestState.hasAffordableUpgrade == true then
				if hub ~= nil then
					hub.setVisible(false)
				end
				if shop ~= nil then
					shop.setVisible(true)
					shop.refresh(latestState)
				end
			else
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
		onOdometerTick = function()
			if onOdometerTickCb ~= nil then
				onOdometerTickCb()
			end
		end,
	})

	-- Surface 3: 4-Track Upgrade Shop (with BUY 1x/MAX & LAUNCH FROM GARAGE — Row 46)
	shop = ShopSurface.create(screen, {
		onUpgradeLine = function(lineId: string, buyMax: boolean?)
			task.spawn(function()
				local maxPurchases = if buyMax == true then 10 else 1
				for i = 1, maxPurchases do
					local ok, res = pcall(function()
						return upgradeLineFn:InvokeServer({ lineId = lineId })
					end)
					if not ok or type(res) ~= "table" or not res.ok then
						if i == 1 then
							local reason = if type(res) == "table"
								then tostring(res.reason)
								else "failed"
							HudController.showServerCallout("Upgrade failed: " .. reason)
						end
						break
					end
					if onOdometerTickCb ~= nil then
						onOdometerTickCb()
					end
				end
			end)
		end,
		onLaunchFromGarage = function()
			UiTheme.setModalBlur(false)
			startRunEv:FireServer({ isCotD = false })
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
			UiTheme.setModalBlur(false)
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
			settingsPopover.Visible = false
			startRunEv:FireServer({ isCotD = false })
		end,
		onLaunchCotD = function()
			settingsPopover.Visible = false
			startRunEv:FireServer({ isCotD = true })
		end,
		onOpenShop = function()
			settingsPopover.Visible = false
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
			settingsPopover.Visible = false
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
						string.format("CODE REDEEMED! +%s RUBBLE!", grant)
					)
				else
					local reason = if type(res) == "table" then tostring(res.reason) else "invalid"
					HudController.showServerCallout("Code rejected: " .. reason)
				end
			end)
		end,
		onQueueRace = function(mode: string, openBuilds: boolean)
			settingsPopover.Visible = false
			startRunEv:FireServer({
				isCotD = false,
				raceMode = mode,
				openBuilds = openBuilds,
			})
		end,
		onNotice = function(msg: string)
			HudController.showServerCallout(msg)
		end,
	})
end

function HudController.openHubDrawer(drawerName: string)
	if hub ~= nil and not isFlying then
		hub.setVisible(true)
		hub.openDrawer(drawerName)
	end
end

function HudController.onStateSync(state: { [string]: any })
	latestState = state
	if hub ~= nil then
		hub.refresh(state)
	end
	if shop ~= nil then
		shop.refresh(state)
	end
end

function HudController.setInFlight(inFlight: boolean)
	isFlying = inFlight
	if inFlight then
		isSpectating = false
		isRunEndVisible = false
		UiTheme.setModalBlur(false)
		if runHud ~= nil then
			runHud.hideSpectate()
			runHud.setVisible(true)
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
	else
		if runHud ~= nil then
			runHud.setVisible(false)
		end
	end
end

function HudController.triggerDamageFlash()
	if runHud ~= nil then
		runHud.triggerDamageFlash()
	end
end

function HudController.triggerPickupFlash(kind: string)
	if runHud ~= nil then
		runHud.triggerPickupFlash(kind)
	end
end

function HudController.triggerChainDrop()
	if runHud ~= nil then
		runHud.triggerChainDrop()
	end
end

function HudController.showContractToast(label: string, reward: number)
	if runHud ~= nil then
		runHud.showContractToast(label, reward)
	end
end

function HudController.showEmergencyRefuel(isCotD: boolean, onDone: () -> ())
	if runEnd ~= nil then
		runEnd.showEmergencyRefuel(isCotD, onDone)
	else
		onDone()
	end
end

function HudController.onFlightTick(state: { [string]: any })
	if runHud ~= nil then
		runHud.updateTick(state)
	end
end

function HudController.updateRivalPin(rivalName: string?, metersAhead: number?)
	if runHud ~= nil then
		runHud.updateRivalPin(rivalName, metersAhead)
	end
end

function HudController.updateRaceStandings(
	standings: { { name: string, score: number, rank: number } }?
)
	if runHud ~= nil then
		runHud.updateRaceStandings(standings)
	end
end

function HudController.onRunSettled(res: { [string]: any })
	HudController.setInFlight(false)
	isRunEndVisible = true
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
		FlightController.stopSpectating()
		if runHud ~= nil then
			runHud.hideSpectate()
		end
		if hub ~= nil and not isFlying then
			hub.setVisible(true)
		end
	else
		isSpectating = true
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

return HudController
