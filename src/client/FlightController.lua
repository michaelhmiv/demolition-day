--!strict
--[[
	FlightController — client flight intent sender & kinesthetic juice hooks
	for Demolition Day v2.1 (BRIEF §6.2, §9D.14).

	Sends throttled steering/throttle/air-brake intent to the server (L1: server
	owns position, meters, and scoring) and drives client-side visual/camera
	feedback (dynamic FOV, impulse-scaled screen shake, 20-35ms micro-hitstop
	on stone/core breaks, 15% fuel sputter shake).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))
local LaneLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LaneLayout"))

local FlightController = {}

local activeRunId: number? = nil
local activeCourseIndex = 1
local steerX = 0
local steerY = 0
local touchSteerX = 0
local touchSteerY = 0
local throttle = balance.FLIGHT.CRUISE_THROTTLE
local touchThrottle = false
local airBrake = false
local touchAirBrake = false
local shakeMagnitude = 0
local hitstopUntil = 0
local sputterActive = false
local spectatingActive = false
local lastSendAt = 0

local flightIntentEv: RemoteEvent? = nil

function FlightController.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	flightIntentEv = remotes:WaitForChild("FlightIntent") :: RemoteEvent

	UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.A or input.KeyCode == Enum.KeyCode.Left then
			steerX = -1
		elseif input.KeyCode == Enum.KeyCode.D or input.KeyCode == Enum.KeyCode.Right then
			steerX = 1
		elseif input.KeyCode == Enum.KeyCode.W or input.KeyCode == Enum.KeyCode.Up then
			steerY = 1
		elseif input.KeyCode == Enum.KeyCode.S or input.KeyCode == Enum.KeyCode.Down then
			steerY = -1
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			throttle = balance.FLIGHT.MAX_THROTTLE
		elseif input.KeyCode == Enum.KeyCode.Space then
			airBrake = true
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if
			input.KeyCode == Enum.KeyCode.A
			or input.KeyCode == Enum.KeyCode.D
			or input.KeyCode == Enum.KeyCode.Left
			or input.KeyCode == Enum.KeyCode.Right
		then
			steerX = 0
		elseif
			input.KeyCode == Enum.KeyCode.W
			or input.KeyCode == Enum.KeyCode.S
			or input.KeyCode == Enum.KeyCode.Up
			or input.KeyCode == Enum.KeyCode.Down
		then
			steerY = 0
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			throttle = balance.FLIGHT.CRUISE_THROTTLE
		elseif input.KeyCode == Enum.KeyCode.Space then
			airBrake = false
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local now = os.clock()
		if activeRunId ~= nil and flightIntentEv ~= nil and (now - lastSendAt) >= (1 / 30) then
			lastSendAt = now
			local effectiveSteerX = math.clamp(steerX + touchSteerX, -1, 1)
			local effectiveSteerY = math.clamp(steerY + touchSteerY, -1, 1)
			local effectiveThrottle = if touchThrottle
				then balance.FLIGHT.MAX_THROTTLE
				else throttle
			local effectiveBrake = airBrake or touchAirBrake
			flightIntentEv:FireServer({
				runId = activeRunId,
				steerX = effectiveSteerX,
				steerY = effectiveSteerY,
				throttle = effectiveThrottle,
				airBrake = effectiveBrake,
			})
		end

		-- Kinesthetic juice: dynamic FOV + decaying screen shake + 15% sputter jitter
		local cam = Workspace.CurrentCamera
		if cam ~= nil and activeRunId ~= nil then
			local curThrottle = if touchThrottle then balance.FLIGHT.MAX_THROTTLE else throttle
			local curBrake = airBrake or touchAirBrake
			local targetFov = 70 + math.clamp((curThrottle - 1.0) * 28, -8, 16)
			if curBrake then
				targetFov = 64
			end
			cam.FieldOfView += (targetFov - cam.FieldOfView) * math.min(1, dt * 8)
			if shakeMagnitude > 0.01 or sputterActive then
				shakeMagnitude = math.max(0, shakeMagnitude - dt * 12)
			end
		end
	end)
end

function FlightController.setTouchSteer(x: number, y: number)
	touchSteerX = math.clamp(x, -1, 1)
	touchSteerY = math.clamp(y, -1, 1)
end

function FlightController.setTouchThrottle(active: boolean)
	touchThrottle = active
end

function FlightController.setTouchAirBrake(active: boolean)
	touchAirBrake = active
end

function FlightController.onRunStarted(runId: number, courseIndex: number)
	activeRunId = runId
	activeCourseIndex = courseIndex
	sputterActive = false
	spectatingActive = false
	shakeMagnitude = 0
	touchSteerX = 0
	touchSteerY = 0
	touchThrottle = false
	touchAirBrake = false
end

function FlightController.onRunEnded()
	activeRunId = nil
	sputterActive = false
	touchSteerX = 0
	touchSteerY = 0
	touchThrottle = false
	touchAirBrake = false
	local cam = Workspace.CurrentCamera
	if cam ~= nil and not spectatingActive then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end
end

function FlightController.onSpectateTick(state: { [string]: any })
	local cam = Workspace.CurrentCamera
	if cam == nil or type(state.pos) ~= "table" then
		return
	end
	spectatingActive = true
	local courseIdx = if type(state.courseIndex) == "number" then state.courseIndex else 1
	local worldPos = LaneLayout.toWorld(courseIdx, state.pos)
	local rocketPos = Vector3.new(worldPos[1], worldPos[2], worldPos[3])
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame =
		CFrame.lookAt(rocketPos + Vector3.new(0, 8, 22), rocketPos + Vector3.new(0, 1, -24))
end

function FlightController.stopSpectating()
	spectatingActive = false
	local cam = Workspace.CurrentCamera
	if cam ~= nil and activeRunId == nil then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end
end

function FlightController.onFlightTick(state: { [string]: any })
	sputterActive = state.sputterActive == true
	local cam = Workspace.CurrentCamera
	if cam == nil or type(state.pos) ~= "table" then
		return
	end
	if os.clock() < hitstopUntil then
		return
	end
	local worldPos = LaneLayout.toWorld(activeCourseIndex, state.pos)
	local jitter = if sputterActive then 0.25 else 0
	local mag = shakeMagnitude + jitter
	local ox = (math.random() - 0.5) * mag
	local oy = (math.random() - 0.5) * mag
	local rocketPos = Vector3.new(worldPos[1], worldPos[2], worldPos[3])
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame =
		CFrame.lookAt(rocketPos + Vector3.new(ox, 6 + oy, 18), rocketPos + Vector3.new(0, 1, -24))
end

-- §9D.14 micro-hitstop (20-35ms) + impulse-scaled shake on stone/core breaks
function FlightController.onImpactFeedback(materialId: string, isCore: boolean)
	if isCore or materialId == "stone" or materialId == "steel" then
		hitstopUntil = os.clock() + 0.028 -- 28ms client-side micro-hitstop
		shakeMagnitude = math.min(2.5, shakeMagnitude + (if isCore then 1.6 else 0.9))
	else
		shakeMagnitude = math.min(1.2, shakeMagnitude + 0.35)
	end
end

return FlightController
