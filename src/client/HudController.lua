--!strict
--[[
	HudController — WIREFRAME PLACEHOLDER ONLY (BRIEF §9D.13 Mockup Gate).

	Per AGY_TASK_V21.md Gate #2:
	"The four UI surfaces (Run HUD, run-end screen, 4-track shop with morph
	preview, hub with pedestals + spectate UI) require owner-approved mockups
	BEFORE those surfaces are built... Do not build the four surfaces past
	wireframe placeholders before approval."

	Mockups are rendered in `renders/mockups/` and flagged in `GAME.md` as
	MOCKUPS READY FOR OWNER. Full visual styling & layout will be built here
	immediately after owner approval.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudController = {}

local gui: ScreenGui? = nil
local fuelLabel: TextLabel? = nil
local hullLabel: TextLabel? = nil
local scoreLabel: TextLabel? = nil
local chainLabel: TextLabel? = nil
local calloutLabel: TextLabel? = nil
local runEndFrame: Frame? = nil
local hubBar: Frame? = nil

function HudController.init()
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")

	local screen = Instance.new("ScreenGui")
	screen.Name = "DemolitionDayWireframeHUD"
	screen.ResetOnSpawn = false
	screen.Parent = playerGui
	gui = screen

	-- 3 persistent flight HUD elements + transient chain badge (BRIEF §2, §9D.12)
	local hud = Instance.new("Frame")
	hud.Name = "FlightHudWireframe"
	hud.Size = UDim2.new(1, 0, 0, 56)
	hud.BackgroundTransparency = 0.5
	hud.Visible = false
	hud.Parent = screen

	local function makeLabel(
		name: string,
		xScale: number,
		widthScale: number,
		text: string
	): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.Size = UDim2.new(widthScale, -8, 1, -8)
		lbl.Position = UDim2.new(xScale, 4, 0, 4)
		lbl.BackgroundTransparency = 0.3
		lbl.TextScaled = true
		lbl.Text = text
		lbl.Parent = hud
		return lbl
	end

	fuelLabel = makeLabel("FuelMeter", 0, 0.25, "FUEL 100%")
	hullLabel = makeLabel("HullMeter", 0.25, 0.25, "HULL 100%")
	scoreLabel = makeLabel("ScoreCounter", 0.50, 0.25, "SCORE 0")
	chainLabel = makeLabel("ChainBadge", 0.75, 0.25, "")
	if chainLabel ~= nil then
		chainLabel.Visible = false
	end

	-- Transient Server Callout banner
	local callout = Instance.new("TextLabel")
	callout.Name = "ServerCalloutWireframe"
	callout.Size = UDim2.new(0.6, 0, 0, 36)
	callout.Position = UDim2.new(0.2, 0, 0, 64)
	callout.Visible = false
	callout.TextScaled = true
	callout.Parent = screen
	calloutLabel = callout

	-- Wireframe Hub action bar (Launch / CotD)
	local bar = Instance.new("Frame")
	bar.Name = "HubWireframeBar"
	bar.Size = UDim2.new(0.5, 0, 0, 56)
	bar.Position = UDim2.new(0.25, 0, 1, -68)
	bar.Parent = screen
	hubBar = bar

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local startRunEv = remotes:WaitForChild("StartRun") :: RemoteEvent

	local launchBtn = Instance.new("TextButton")
	launchBtn.Name = "LaunchButton"
	launchBtn.Size = UDim2.new(0.5, -8, 1, -8)
	launchBtn.Position = UDim2.fromOffset(4, 4)
	launchBtn.Text = "LAUNCH"
	launchBtn.TextScaled = true
	launchBtn.Parent = bar
	launchBtn.MouseButton1Click:Connect(function()
		startRunEv:FireServer({ isCotD = false })
	end)

	local cotdBtn = Instance.new("TextButton")
	cotdBtn.Name = "CotDButton"
	cotdBtn.Size = UDim2.new(0.5, -8, 1, -8)
	cotdBtn.Position = UDim2.new(0.5, 4, 0, 4)
	cotdBtn.Text = "COURSE OF THE DAY"
	cotdBtn.TextScaled = true
	cotdBtn.Parent = bar
	cotdBtn.MouseButton1Click:Connect(function()
		startRunEv:FireServer({ isCotD = true })
	end)

	-- Wireframe Run-End modal (Fly Again + Hub / Upgrades)
	local endFrame = Instance.new("Frame")
	endFrame.Name = "RunEndWireframe"
	endFrame.Size = UDim2.fromScale(0.5, 0.4)
	endFrame.Position = UDim2.fromScale(0.25, 0.3)
	endFrame.Visible = false
	endFrame.Parent = screen
	runEndFrame = endFrame

	local flyAgain = Instance.new("TextButton")
	flyAgain.Name = "FlyAgainButton"
	flyAgain.Size = UDim2.new(0.45, 0, 0, 48)
	flyAgain.Position = UDim2.fromScale(0.03, 0.72)
	flyAgain.Text = "FLY AGAIN"
	flyAgain.TextScaled = true
	flyAgain.Parent = endFrame
	flyAgain.MouseButton1Click:Connect(function()
		endFrame.Visible = false
		startRunEv:FireServer({ isCotD = false })
	end)

	local hubBtn = Instance.new("TextButton")
	hubBtn.Name = "HubUpgradesButton"
	hubBtn.Size = UDim2.new(0.45, 0, 0, 48)
	hubBtn.Position = UDim2.fromScale(0.52, 0.72)
	hubBtn.Text = "HUB / UPGRADES"
	hubBtn.TextScaled = true
	hubBtn.Parent = endFrame
	hubBtn.MouseButton1Click:Connect(function()
		endFrame.Visible = false
		if hubBar ~= nil then
			hubBar.Visible = true
		end
	end)
end

function HudController.setInFlight(inFlight: boolean)
	if gui == nil then
		return
	end
	local hud = gui:FindFirstChild("FlightHudWireframe")
	if hud ~= nil and hud:IsA("Frame") then
		hud.Visible = inFlight
	end
	if hubBar ~= nil then
		hubBar.Visible = not inFlight
	end
	if runEndFrame ~= nil and inFlight then
		runEndFrame.Visible = false
	end
end

function HudController.onFlightTick(state: { [string]: any })
	if fuelLabel ~= nil and type(state.fuel) == "number" and type(state.maxFuel) == "number" then
		local pct = math.floor((state.fuel / math.max(1, state.maxFuel)) * 100 + 0.5)
		fuelLabel.Text = string.format("FUEL %d%%%s", pct, if state.sputterActive then " !" else "")
	end
	if
		hullLabel ~= nil
		and type(state.integrity) == "number"
		and type(state.maxIntegrity) == "number"
	then
		local pct = math.floor((state.integrity / math.max(1, state.maxIntegrity)) * 100 + 0.5)
		hullLabel.Text = string.format("HULL %d%%", pct)
	end
	if scoreLabel ~= nil and type(state.damageDealt) == "number" then
		scoreLabel.Text = string.format("SCORE %d", math.floor(state.damageDealt))
	end
	if chainLabel ~= nil and type(state.chainMultiplier) == "number" then
		local active = state.chainMultiplier > 1
		chainLabel.Visible = active
		if active then
			chainLabel.Text = string.format("CHAIN %dx", state.chainMultiplier)
		end
	end
end

function HudController.onRunSettled(_res: { [string]: any })
	HudController.setInFlight(false)
	if hubBar ~= nil then
		hubBar.Visible = false
	end
	if runEndFrame ~= nil then
		runEndFrame.Visible = true
	end
end

function HudController.showServerCallout(message: string)
	if calloutLabel == nil then
		return
	end
	calloutLabel.Text = message
	calloutLabel.Visible = true
	task.delay(4.0, function()
		if calloutLabel ~= nil and calloutLabel.Text == message then
			calloutLabel.Visible = false
		end
	end)
end

return HudController
