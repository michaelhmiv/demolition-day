--!strict
--[[
	FlightController — third-person chase camera (#1-#3, #9, #10), live 3D
	rocket rendering via RocketVisuals (#4-#8, #43, #45, #81, #98), client
	flight intent sender, Invert-Y toggle (#51), HapticService feedback (#52),
	and directional shake + micro-hitstop (#91, #92).
]]

local HapticService = game:GetService("HapticService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))
local LaneLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LaneLayout"))
local TrackSystem = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackSystem"))

local RocketVisuals = require(script.Parent.RocketVisuals)

local FlightController = {}

local activeRunId: number? = nil
local activeCourseIndex = 1
local steerX = 0
local steerY = 0
local touchSteerX = 0
local touchSteerY = 0
local invertY = false
local throttle = balance.FLIGHT.CRUISE_THROTTLE
local touchThrottle = false
local airBrake = false
local touchAirBrake = false

local shakeMagnitude = 0
local shakeDir = Vector3.zero
local hitstopUntil = 0
local sputterActive = false
local spectatingActive = false
local lastSendAt = 0
local lastHapticRumbleAt = 0

-- Smooth third-person rocket & camera interpolation state
local targetRocketPos = Vector3.new(0, 22, 0)
local renderRocketPos = Vector3.new(0, 22, 0)
local latestLocalX = 0
local latestLocalY = 22
local latestSpeed = balance.FLIGHT.BASE_CRUISE_SPEED
local latestHullRatio = 1.0
local latestGlidingEmpty = false
local latestAblativeReady = false
local latestCoreLockWorldPos: Vector3? = nil
local smoothedSteerX = 0
local smoothedSteerY = 0
local cameraLagOffset = Vector3.zero
local launchSweepElapsed = 0
local LAUNCH_SWEEP_DURATION = 1.2 -- 1.2s launch pad camera sweep (v2.3 Row 143)

local activeRig: RocketVisuals.RocketRig? = nil
local spectateRig: RocketVisuals.RocketRig? = nil
local flightIntentEv: RemoteEvent? = nil

local function pulseHaptic(strength: number, duration: number)
	task.spawn(function()
		pcall(function()
			HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, strength)
			task.wait(duration)
			HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, 0)
		end)
	end)
end

function FlightController.setInvertY(enabled: boolean)
	invertY = enabled
end

function FlightController.getInvertY(): boolean
	return invertY
end

function FlightController.getRocketWorldPosition(): Vector3
	return renderRocketPos
end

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
		local rawSteerX = math.clamp(steerX + touchSteerX, -1, 1)
		local rawSteerY = math.clamp(steerY + touchSteerY, -1, 1)
		if invertY then
			rawSteerY = -rawSteerY
		end
		local effectiveThrottle = if touchThrottle then balance.FLIGHT.MAX_THROTTLE else throttle
		local effectiveBrake = airBrake or touchAirBrake

		if activeRunId ~= nil and flightIntentEv ~= nil and (now - lastSendAt) >= (1 / 30) then
			lastSendAt = now
			flightIntentEv:FireServer({
				runId = activeRunId,
				steerX = rawSteerX,
				steerY = rawSteerY,
				throttle = effectiveThrottle,
				airBrake = effectiveBrake,
			})
		end

		-- Mobile haptics (Row 54): subtle throttle rumble + 15% fuel sputter pulse
		if activeRunId ~= nil then
			if sputterActive and (now - lastHapticRumbleAt) >= 0.42 then
				lastHapticRumbleAt = now
				pulseHaptic(0.45, 0.09)
			elseif effectiveThrottle > 1.1 and (now - lastHapticRumbleAt) >= 0.22 then
				lastHapticRumbleAt = now
				pulseHaptic(0.18, 0.08)
			end
		end

		local cam = Workspace.CurrentCamera
		if cam == nil or activeRunId == nil then
			return
		end
		if now < hitstopUntil then
			return
		end

		-- Smoothly interpolate rocket position between 30Hz server ticks
		local posAlpha = math.min(1, dt * 18)
		renderRocketPos = renderRocketPos:Lerp(targetRocketPos, posAlpha)

		-- Smooth steering for camera lag (#2), banking (#3), and nose pitch (#43)
		local steerAlpha = math.min(1, dt * 8)
		smoothedSteerX += (rawSteerX - smoothedSteerX) * steerAlpha
		smoothedSteerY += (rawSteerY - smoothedSteerY) * steerAlpha

		-- Dynamic FOV (70 -> 84 on throttle, 64 on air-brake) & pull-back (v2.3 Row 136)
		local speedNorm = math.clamp((latestSpeed - 45) / 55, 0, 1)
		local targetFov = 70 + speedNorm * 14
		if effectiveBrake then
			targetFov = 64
		end
		cam.FieldOfView += (targetFov - cam.FieldOfView) * math.min(1, dt * 7)

		-- Spring-damped lateral camera lag (v2.3 Row 131)
		local desiredLag = Vector3.new(-smoothedSteerX * 4.2, -smoothedSteerY * 2.0, 0)
		cameraLagOffset = cameraLagOffset:Lerp(desiredLag, math.min(1, dt * 5.2))

		-- Decay directional screen shake (#92)
		local jitter = if sputterActive then 0.28 else 0
		local mag = shakeMagnitude + jitter
		if shakeMagnitude > 0.01 then
			shakeMagnitude = math.max(0, shakeMagnitude - dt * 11)
		end
		local shakeVec = Vector3.new(
			(math.random() - 0.5) * mag + shakeDir.X * shakeMagnitude * 0.45,
			(math.random() - 0.5) * mag + shakeDir.Y * shakeMagnitude * 0.45,
			0
		)

		-- Refined third-person chase camera framing (Row 38):
		-- Raised & pulled back slightly, rocket framed in lower third for maximum forward visibility
		local pullBackZ = 17.5 + speedNorm * 4.5 + (if effectiveBrake then -2.2 else 0)
		local chasePos = renderRocketPos
			+ Vector3.new(0, 5.6, pullBackZ)
			+ cameraLagOffset
			+ shakeVec
		local chaseLook = renderRocketPos
			+ Vector3.new(smoothedSteerX * 5.0, 3.4 + smoothedSteerY * 3.0, -42)

		local camPos = chasePos
		local camLook = chaseLook
		if launchSweepElapsed < LAUNCH_SWEEP_DURATION then
			launchSweepElapsed = math.min(LAUNCH_SWEEP_DURATION, launchSweepElapsed + dt)
			local t = launchSweepElapsed / LAUNCH_SWEEP_DURATION
			local eased = 1 - ((1 - t) ^ 3)
			local startPos = renderRocketPos + Vector3.new(9, 6.5, -9)
			local startLook = renderRocketPos + Vector3.new(0, 2.0, -22)
			camPos = startPos:Lerp(chasePos, eased)
			camLook = startLook:Lerp(chaseLook, eased)
		end

		-- 6.5 deg camera banking & 32 deg rocket roll (v2.3 Row 132/133)
		local bankRad = -smoothedSteerX * math.rad(6.5)
		local camCF = CFrame.lookAt(camPos, camLook) * CFrame.Angles(0, 0, bankRad)
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = camCF

		-- Fade nearby debris within 14 studs of camera lens so chunks never occlude sightline (v2.3 Row 137)
		local courses = Workspace:FindFirstChild("Courses")
		local course = if courses ~= nil
			then courses:FindFirstChild("Course_" .. tostring(activeCourseIndex))
			else nil
		local activeFolder = if course ~= nil then course:FindFirstChild("ActiveRun") else nil
		if activeFolder ~= nil then
			for _, desc in activeFolder:GetDescendants() do
				if desc:IsA("BasePart") and not desc.Anchored then
					if (desc.Position - camPos).Magnitude < 14 then
						desc.LocalTransparencyModifier = 0.85
					elseif desc.LocalTransparencyModifier > 0 then
						desc.LocalTransparencyModifier = 0
					end
				end
			end
		end

		-- Update 3D rocket model + localized reactive boundary shimmer
		if activeRig ~= nil then
			local pitchRad = smoothedSteerY * math.rad(18)
			local yawRad = -smoothedSteerX * math.rad(12)
			local rollRad = -smoothedSteerX * math.rad(32)
			RocketVisuals.update(
				activeRig,
				dt,
				renderRocketPos,
				pitchRad,
				yawRad,
				rollRad,
				effectiveThrottle,
				effectiveBrake,
				latestHullRatio,
				sputterActive,
				latestSpeed,
				camCF,
				latestGlidingEmpty,
				latestAblativeReady,
				latestCoreLockWorldPos
			)
			RocketVisuals.updateBoundaryShimmer(
				activeRig,
				latestLocalX,
				latestLocalY,
				renderRocketPos,
				balance.FLIGHT.CANYON_HALF_WIDTH,
				balance.FLIGHT.CANYON_CEILING_Y
			)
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

function FlightController.onRunStarted(
	runId: number,
	courseIndex: number,
	levels: TrackSystem.TrackLevels?,
	equippedSkin: string?,
	condemnLevel: number?
)
	activeRunId = runId
	activeCourseIndex = courseIndex
	sputterActive = false
	spectatingActive = false
	shakeMagnitude = 0
	shakeDir = Vector3.zero
	touchSteerX = 0
	touchSteerY = 0
	touchThrottle = false
	touchAirBrake = false
	smoothedSteerX = 0
	smoothedSteerY = 0
	cameraLagOffset = Vector3.zero
	latestHullRatio = 1.0
	latestSpeed = balance.FLIGHT.BASE_CRUISE_SPEED
	launchSweepElapsed = 0

	local startWorld = LaneLayout.toWorld(courseIndex, { 0, 22, 0 })
	targetRocketPos = Vector3.new(startWorld[1], startWorld[2], startWorld[3])
	renderRocketPos = targetRocketPos

	if activeRig ~= nil then
		RocketVisuals.destroy(activeRig)
		activeRig = nil
	end
	if spectateRig ~= nil then
		RocketVisuals.destroy(spectateRig)
		spectateRig = nil
	end
	activeRig = RocketVisuals.create(levels, equippedSkin, condemnLevel)
end

-- Keeps smoking wreck visible in the canyon behind Run Complete modal (#42)
function FlightController.onRunCrashBeat()
	activeRunId = nil
	sputterActive = false
	touchSteerX = 0
	touchSteerY = 0
	touchThrottle = false
	touchAirBrake = false
	shakeMagnitude = 2.0
	if activeRig ~= nil then
		RocketVisuals.setWrecked(activeRig)
	end
end

function FlightController.onReturnToHub()
	activeRunId = nil
	sputterActive = false
	if activeRig ~= nil then
		RocketVisuals.destroy(activeRig)
		activeRig = nil
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil and not spectatingActive then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end
end

function FlightController.onRunEnded()
	FlightController.onRunCrashBeat()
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
	if spectateRig == nil then
		spectateRig = RocketVisuals.create(nil, "", 0)
	end
	local camCF =
		CFrame.lookAt(rocketPos + Vector3.new(0, 5.2, 16), rocketPos + Vector3.new(0, 1, -28))
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = camCF
	if spectateRig ~= nil then
		RocketVisuals.update(
			spectateRig,
			1 / 30,
			rocketPos,
			0,
			0,
			0,
			1.0,
			false,
			1.0,
			false,
			if type(state.speed) == "number" then state.speed else 56,
			camCF
		)
	end
end

function FlightController.stopSpectating()
	spectatingActive = false
	if spectateRig ~= nil then
		RocketVisuals.destroy(spectateRig)
		spectateRig = nil
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil and activeRunId == nil then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end
end

function FlightController.onFlightTick(state: { [string]: any })
	sputterActive = state.sputterActive == true
	latestGlidingEmpty = state.glidingEmpty == true
	latestAblativeReady = state.ablativeAvailable == true
	if type(state.coreLockTargetPos) == "table" then
		local cw = LaneLayout.toWorld(activeCourseIndex, state.coreLockTargetPos)
		latestCoreLockWorldPos = Vector3.new(cw[1], cw[2], cw[3])
	else
		latestCoreLockWorldPos = nil
	end
	if type(state.speed) == "number" then
		latestSpeed = state.speed
	end
	if type(state.integrity) == "number" and type(state.maxIntegrity) == "number" then
		latestHullRatio = math.clamp(state.integrity / math.max(1, state.maxIntegrity), 0, 1)
	end
	if type(state.pos) == "table" then
		if type(state.pos[1]) == "number" then
			latestLocalX = state.pos[1]
		end
		if type(state.pos[2]) == "number" then
			latestLocalY = state.pos[2]
		end
		local worldPos = LaneLayout.toWorld(activeCourseIndex, state.pos)
		targetRocketPos = Vector3.new(worldPos[1], worldPos[2], worldPos[3])
	end
end

-- §9D.14 micro-hitstop (20-35ms) + directional shake (#91, #92) + haptics (#52) + red nose (#8)
function FlightController.onImpactFeedback(
	materialId: string,
	isCore: boolean,
	isExplosive: boolean?,
	normal: { number }?
)
	if type(normal) == "table" and type(normal[1]) == "number" and type(normal[2]) == "number" then
		shakeDir = Vector3.new(normal[1], normal[2], 0)
	else
		shakeDir = Vector3.new(0, 0.5, 0)
	end

	if isCore or isExplosive == true or materialId == "stone" or materialId == "steel" then
		hitstopUntil = os.clock() + 0.030 -- 30ms client-side micro-hitstop (#91)
		local boost = if isCore or isExplosive == true then 2.2 else 1.25
		shakeMagnitude = math.min(3.2, shakeMagnitude + boost)
		pulseHaptic(0.85, 0.14) -- heavy thud (#52)
		if activeRig ~= nil and (materialId == "stone" or materialId == "steel") then
			RocketVisuals.triggerNoseGlow(activeRig) -- glowing red nose (#8)
		elseif activeRig ~= nil and (isCore or isExplosive == true) then
			RocketVisuals.triggerBehaviorPulse(activeRig)
		end
	elseif materialId == "wood" then
		shakeMagnitude = math.min(1.6, shakeMagnitude + 0.55)
		pulseHaptic(0.45, 0.08)
	else
		shakeMagnitude = math.min(1.0, shakeMagnitude + 0.22)
		pulseHaptic(0.25, 0.05) -- light tap on glass shatter (#52)
	end
end

return FlightController
