--!strict
--[[
	HudController — orchestrates all four owner-approved Demolition Day v2.1 UI surfaces
	(§9D.13 mockups approved 2026-12-08):
	1. RunHudSurface   (`renders/mockups/01_run_hud.png`)
	2. RunEndSurface   (`renders/mockups/02_run_end.png`)
	3. ShopSurface     (`renders/mockups/03_four_track_shop.png`)
	4. HubSurface      (`renders/mockups/04_hub_pedestals_spectate.png`)
	Plus top transient Server Callout / action toast banner.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlightController = require(script.Parent.FlightController)
local HubSurface = require(script.Parent.ui.HubSurface)
local RunEndSurface = require(script.Parent.ui.RunEndSurface)
local RunHudSurface = require(script.Parent.ui.RunHudSurface)
local ShopSurface = require(script.Parent.ui.ShopSurface)
local UiTheme = require(script.Parent.ui.UiTheme)

local HudController = {}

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
local onMusicMuteToggle: (() -> boolean)? = nil
local onOdometerTickCb: (() -> ())? = nil

function HudController.setAudioHooks(
	toggleMute: () -> boolean,
	odometerTick: () -> ()
)
	onMusicMuteToggle = toggleMute
	onOdometerTickCb = odometerTick
end

function HudController.showServerCallout(message: string)
	local banner = calloutBanner
	local label = calloutLabel
	if banner == nil or label == nil then
		return
	end
	local topInset = math.max(GuiService:GetGuiInset().Y, 56)
	-- Anchor cleanly below topbar, and clear of Run Complete header when modal is open (#33)
	banner.Position = UDim2.new(0.5, 0, 0, if isRunEndVisible then topInset + 64 else topInset + 6)
	calloutNonce += 1
	local myNonce = calloutNonce
	label.Text = message
	banner.Visible = true
	task.delay(4.5, function()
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
	local spectateTargetEv = remotes:WaitForChild("SpectateTarget") :: RemoteEvent

	-- Top transient Server Callout banner (anchored safely below topbar inset #33)
	local topInset = math.max(GuiService:GetGuiInset().Y, 56)
	local C = UiTheme.COLORS
	local banner = Instance.new("Frame")
	banner.Name = "ServerCalloutBanner"
	banner.Size = UDim2.new(0.68, 0, 0, 38)
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, topInset + 6)
	banner.BackgroundColor3 = Color3.fromRGB(122, 48, 16)
	banner.Visible = false
	banner.ZIndex = 30
	banner.Parent = screen
	UiTheme.addCorner(banner, 10)
	UiTheme.addStroke(banner, C.ORANGE, 2)
	calloutBanner = banner

	local bannerText = Instance.new("TextLabel")
	bannerText.Name = "Message"
	bannerText.Size = UDim2.new(1, -24, 1, 0)
	bannerText.Position = UDim2.fromOffset(12, 0)
	bannerText.BackgroundTransparency = 1
	bannerText.Font = UiTheme.FONT_BOLD
	bannerText.Text = ""
	bannerText.TextColor3 = Color3.fromRGB(255, 226, 152)
	bannerText.TextSize = 16
	bannerText.TextScaled = true
	bannerText.ZIndex = 31
	bannerText.Parent = banner
	calloutLabel = bannerText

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

	-- Surface 3: 4-Track Upgrade Shop with Live Morph Preview
	shop = ShopSurface.create(screen, {
		onUpgradeLine = function(lineId: string)
			task.spawn(function()
				local ok, res = pcall(function()
					return upgradeLineFn:InvokeServer({ lineId = lineId })
				end)
				if not ok or type(res) ~= "table" or not res.ok then
					local reason = if type(res) == "table" then tostring(res.reason) else "failed"
					HudController.showServerCallout("Upgrade failed: " .. reason)
				end
			end)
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

	-- Surface 4: 10-Player Hub with Pedestals, Contracts, CotD & 1-Tap Spectate
	hub = HubSurface.create(screen, {
		onLaunchNormal = function()
			startRunEv:FireServer({ isCotD = false })
		end,
		onLaunchCotD = function()
			startRunEv:FireServer({ isCotD = true })
		end,
		onOpenShop = function()
			if hub ~= nil then
				hub.setVisible(false)
			end
			if shop ~= nil then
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
			spectateTargetEv:FireServer({ targetUserId = targetUserId })
		end,
		onToggleInvertY = function(): boolean
			local nextVal = not FlightController.getInvertY()
			FlightController.setInvertY(nextVal)
			return nextVal
		end,
		onToggleMusicMute = function(): boolean
			if onMusicMuteToggle ~= nil then
				return onMusicMuteToggle()
			end
			return false
		end,
		onNotice = function(msg: string)
			HudController.showServerCallout(msg)
		end,
	})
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

function HudController.onRunSettled(res: { [string]: any })
	HudController.setInFlight(false)
	isRunEndVisible = true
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
