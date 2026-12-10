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
local FlightFeel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlightFeel"))
local FlightMechanics =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlightMechanics"))
local UiLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiLayout"))
local PickupJuice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickupJuice"))
local AudioDesign = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AudioDesign"))
local ReticleHud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ReticleHud"))
local RaceDepth = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RaceDepth"))
local LaunchReadiness =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LaunchReadiness"))
local MobilePerf = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MobilePerf"))
local Ftue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FtueAccessibility"))

local RocketVisuals = require(script.Parent.RocketVisuals)

local FlightController = {}

local activeRunId: number? = nil
local activeCourseIndex = 1
-- FP5 item 205: launch identity remembered so an Emergency Refuel resume
-- rebuilds the exact same rocket mid-run instead of relaunching.
local lastLaunchLevels: TrackSystem.TrackLevels? = nil
local lastLaunchSkin = ""
local lastLaunchCondemn = 0
local lastLaunchTrail = ""
local lastLaunchDecal = ""
local touchSteerX = 0
local touchSteerY = 0
local invertY = false
-- Row 117: thumbstick sensitivity level (Settings slider Low/Med/High).
local steerSensitivityLevel = "MEDIUM"
-- FP5 item 50: steering feel config, exposed here for fast mobile tuning.
-- The server applies the same deadzone/exponent canonically in
-- FlightFeel.steerCurve; the client curve below mirrors it for visuals.
FlightController.STEERING_DEADZONE = 0.08
FlightController.STEER_CURVE_EXPONENT = 1.6

local function clientSteerCurve(raw: number): number
	local v = math.clamp(raw, -1, 1)
	local mag = math.abs(v)
	local dz = FlightController.STEERING_DEADZONE
	if dz >= mag then
		return 0
	end
	local scaled = (mag - dz) / (1 - dz)
	local curved = 0.35 * scaled + 0.65 * (scaled ^ FlightController.STEER_CURVE_EXPONENT)
	return math.sign(v) * curved
end

function FlightController.setSteerDeadzone(deadzone: number)
	FlightController.STEERING_DEADZONE = math.clamp(deadzone, 0, 0.5)
end

function FlightController.setSteerCurveExponent(exponent: number)
	FlightController.STEER_CURVE_EXPONENT = math.clamp(exponent, 0.5, 3)
end

function FlightController.getSteerConfig(): { [string]: number }
	return {
		deadzone = FlightController.STEERING_DEADZONE,
		exponent = FlightController.STEER_CURVE_EXPONENT,
	}
end
-- Row 95: solo Settings pause — intent sending halts, server run does not step.
local pausedBySettings = false
local touchThrottle = false
local touchAirBrake = false
-- FP4 row 242: keyboard held-state (Space=throttle, Shift=air-brake via
-- FlightFeel.inputActionForKey) and gamepad stick/triggers (RT/LT).
local kbLeft = false
local kbRight = false
local kbUp = false
local kbDown = false
local kbThrottle = false
local kbBrake = false
local gpThrottle = false
local gpBrake = false
local gpRawX = 0
local gpRawY = 0
local lastEffectiveThrottle = balance.FLIGHT.CRUISE_THROTTLE
local lastAirBrakeHeld = false
local latestFuelRatio = 1.0
local latestAfterburnerUnlocked = false
local latestThermalSurge = false
local latestVectoredUnlocked = false

local shakeMagnitude = 0
local shakeDir = Vector3.zero
local hitstopUntil = 0
local sputterActive = false
local spectatingActive = false
local lastSendAt = 0
-- FP5 item 254: last quantized intent packet (delta-change gate).
local lastSentIntent: MobilePerf.QuantizedIntent? = nil
local lastHapticRumbleAt = 0
-- FP5 item 294: Settings HAPTICS toggle gate for every motor pulse.
local hapticsEnabled = true
-- FP4 row 322: FPS stress-test sampler (1s buckets, sent in intent payload).
local fpsSampler = LaunchReadiness.newFpsSampler()

-- Smooth third-person rocket & camera interpolation state
local targetRocketPos = Vector3.new(0, 22, 0)
local renderRocketPos = Vector3.new(0, 22, 0)
local latestLocalX = 0
local latestLocalY = 22
local latestSpeed = balance.FLIGHT.BASE_CRUISE_SPEED
local latestHullRatio = 1.0
local latestGlidingEmpty = false
local latestAblativeReady = false
local latestInUpdraft = false
local latestGroundEffect = false
-- FP5 items 131/138: drafting leader + grid-flyover countdown state.
local latestRaceCountdown = 0
local latestDraftingLeaderUserId: number? = nil
local latestGridSpanStuds = 22
local latestStallBuffet = false
local latestBankingActive = false
-- FP5 item 45: 0.2s input buffer for THROTTLE / AIR-BRAKE transitions.
local inputBufferState = FlightMechanics.newInputBufferState()
local latestCoreLockWorldPos: Vector3? = nil
local smoothedSteerX = 0
local smoothedSteerY = 0
local cameraLagOffset = Vector3.zero
local cameraLagVelX = 0
local cameraLagVelY = 0
-- FP4 rows 229/230/243: pad blast-off blend + crash/spin-out beat state.
local launchPadPos: Vector3? = nil
local launchElapsed = 99
local frameRocketPos = Vector3.new(0, 22, 0)
local crashActive = false
local crashElapsed = 0
local crashStartPos = Vector3.new(0, 22, 0)

local activeRig: RocketVisuals.RocketRig? = nil
local spectateRig: RocketVisuals.RocketRig? = nil
local renderRivalRigs: (number) -> () = function(_dt: number) end
local flightIntentEv: UnreliableRemoteEvent? = nil
-- FP5 item 270: flat lens-debris index, rebuilt at 4 Hz from direct
-- segment children instead of GetDescendants over the whole course.
local lensDebrisParts: { BasePart } = {}
local lensDebrisBuiltAt = 0
local lensDebrisCourse = -1
-- FP5 item 262: Maid audit. Lifetime connections (input + the bound
-- render step) register once; per-run tasks live in runMaid and are
-- destroyed at run end so no listener outlives its run.
local lifecycleMaid = MobilePerf.newMaid()
local runMaid: MobilePerf.Maid = MobilePerf.newMaid()

function FlightController.cleanupRunConnections()
	MobilePerf.maidDestroy(runMaid)
	runMaid = MobilePerf.newMaid()
end

function FlightController.getConnectionAudit(): { [string]: number }
	return {
		lifecycle = MobilePerf.maidCount(lifecycleMaid),
		run = MobilePerf.maidCount(runMaid),
	}
end

local function pulseHaptic(strength: number, duration: number)
	if not hapticsEnabled then
		return
	end
	task.spawn(function()
		pcall(function()
			HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, strength)
			task.wait(duration)
			HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, 0)
		end)
	end)
end

-- FP5 item 309: REDUCE SHAKE / FLASHES (Settings accessibility page).
local reduceShakeEnabled = false
function FlightController.setReduceShakeEnabled(enabled: boolean)
	reduceShakeEnabled = enabled == true
end

function FlightController.getReduceShakeEnabled(): boolean
	return reduceShakeEnabled
end

-- FP5 item 294: HAPTICS: ON/OFF (Settings menu).
function FlightController.setHapticsEnabled(enabled: boolean)
	hapticsEnabled = enabled == true
end

function FlightController.getHapticsEnabled(): boolean
	return hapticsEnabled
end

function FlightController.setInvertY(enabled: boolean)
	invertY = enabled
end

function FlightController.getInvertY(): boolean
	return invertY
end

-- Row 117: sensitivity applies to the mobile thumbstick path only.
-- FP4 row 305: GRAPHICS LOW also caps server debris via the intent payload.
local lowDebrisMode = false
function FlightController.setLowDebrisMode(low: boolean)
	lowDebrisMode = low == true
end

function FlightController.setSteerSensitivity(level: string)
	if level == "LOW" or level == "MEDIUM" or level == "HIGH" then
		steerSensitivityLevel = level
	end
end

function FlightController.getSteerSensitivity(): string
	return steerSensitivityLevel
end

-- Row 95: Settings opened mid solo-run pauses intent; races/spectate never pause.
function FlightController.setPausedBySettings(paused: boolean)
	pausedBySettings = paused
end

function FlightController.isPausedBySettings(): boolean
	return pausedBySettings
end

function FlightController.getRocketWorldPosition(): Vector3
	return frameRocketPos
end

function FlightController.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	flightIntentEv = remotes:WaitForChild("FlightIntent") :: UnreliableRemoteEvent

	-- FP4 row 242: one mapping table for keyboard + gamepad parity.
	-- Space / ButtonR2 (RT) = throttle, Shift / ButtonL2 (LT) = air-brake,
	-- WASD/arrows steer, Thumbstick1 feeds gpRawX/gpRawY via InputChanged.
	local function applyKeyHeld(keyName: string, held: boolean)
		local action = FlightFeel.inputActionForKey(keyName)
		if action == "steer_left" then
			kbLeft = held
		elseif action == "steer_right" then
			kbRight = held
		elseif action == "steer_up" then
			kbUp = held
		elseif action == "steer_down" then
			kbDown = held
		elseif action == "throttle" then
			kbThrottle = held
		elseif action == "air_brake" then
			kbBrake = held
		end
	end

	MobilePerf.maidGiveTask(
		lifecycleMaid,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			local keyName = input.KeyCode.Name
			if input.UserInputType == Enum.UserInputType.Gamepad1 then
				local action = FlightFeel.inputActionForKey(keyName)
				if action == "throttle" then
					gpThrottle = true
				elseif action == "air_brake" then
					gpBrake = true
				end
				return
			end
			if gameProcessed then
				return
			end
			applyKeyHeld(keyName, true)
		end)
	)

	MobilePerf.maidGiveTask(
		lifecycleMaid,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			local keyName = input.KeyCode.Name
			if input.UserInputType == Enum.UserInputType.Gamepad1 then
				local action = FlightFeel.inputActionForKey(keyName)
				if action == "throttle" then
					gpThrottle = false
				elseif action == "air_brake" then
					gpBrake = false
				end
				return
			end
			applyKeyHeld(keyName, false)
		end)
	)

	MobilePerf.maidGiveTask(
		lifecycleMaid,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			-- FP4 row 241: touch-drag camera rotation is LOCKED in flight.
			-- The chase camera is Scriptable and no free-look handler exists,
			-- so right-thumb swipes can never spin the view.
			if input.KeyCode == Enum.KeyCode.Thumbstick1 then
				gpRawX = input.Position.X
				gpRawY = input.Position.Y
			end
		end)
	)

	-- FP5 items 262/273: the chase camera runs on a bound render step at
	-- Camera priority + 1 so rocket and camera never jitter a frame apart.
	MobilePerf.maidGiveTask(lifecycleMaid, function()
		RunService:UnbindFromRenderStep("FlightCamera")
	end)
	RunService:BindToRenderStep(
		"FlightCamera",
		Enum.RenderPriority.Camera.Value + 1,
		function(dt: number)
			LaunchReadiness.samplerAddFrame(fpsSampler, dt)
			local now = os.clock()
			local kbSteerX = (if kbRight then 1 else 0) - (if kbLeft then 1 else 0)
			local kbSteerY = (if kbUp then 1 else 0) - (if kbDown then 1 else 0)
			local gpSteerX = FlightFeel.gamepadAxis(gpRawX)
			local gpSteerY = FlightFeel.gamepadAxis(gpRawY)
			local rawSteerX = math.clamp(kbSteerX + touchSteerX + gpSteerX, -1, 1)
			local rawSteerY = math.clamp(kbSteerY + touchSteerY + gpSteerY, -1, 1)
			if invertY then
				rawSteerY = -rawSteerY
			end
			-- Row 242: Space/RT (or touch THROTTLE) = max throttle;
			-- Shift/LT (or touch AIR-BRAKE) = air-brake. The payload steer is
			-- sent RAW: RunCore applies the row-235 exponential curve itself.
			local throttleHeldNow = touchThrottle or kbThrottle or gpThrottle
			local brakeHeldNow = kbBrake or gpBrake or touchAirBrake
			-- FP5 item 45: 0.2s input buffer so sliding a thumb between
			-- THROTTLE and AIR-BRAKE never drops an input.
			local effThrottleHeld: boolean
			local effBrakeHeld: boolean
			inputBufferState, effThrottleHeld, effBrakeHeld =
				FlightMechanics.stepInputBuffer(inputBufferState, throttleHeldNow, brakeHeldNow, dt)
			local effectiveThrottle = if effThrottleHeld
				then balance.FLIGHT.MAX_THROTTLE
				else balance.FLIGHT.CRUISE_THROTTLE
			local effectiveBrake = effBrakeHeld
			lastEffectiveThrottle = effectiveThrottle
			lastAirBrakeHeld = effectiveBrake

			if
				activeRunId ~= nil
				and not pausedBySettings
				and not spectatingActive
				and flightIntentEv ~= nil
			then
				local quantized = MobilePerf.quantizeIntent({
					runId = activeRunId,
					steerX = rawSteerX,
					steerY = rawSteerY,
					throttle = effectiveThrottle,
					airBrake = effectiveBrake,
					lowDebris = lowDebrisMode,
					fps = if fpsSampler.currentFps > 0 then fpsSampler.currentFps else nil,
				})
				if
					MobilePerf.shouldSendIntent(
						now,
						lastSendAt,
						MobilePerf.intentChanged(lastSentIntent, quantized)
					)
				then
					lastSendAt = now
					lastSentIntent = quantized
					flightIntentEv:FireServer(MobilePerf.encodeIntent(quantized))
				end
			end

			-- FP4 row 74: while spectating the remaining race field, send no flight
			-- intent and never let the chase camera override the spectate rig
			-- (onSpectateTick renders the leader + rivals itself).
			if spectatingActive then
				return
			end

			-- Mobile haptics (Row 54): subtle throttle rumble + 15% fuel sputter pulse
			if activeRunId ~= nil then
				if sputterActive and (now - lastHapticRumbleAt) >= 0.42 then
					lastHapticRumbleAt = now
					-- Row 300: rhythmic DOUBLE pulse on the 15% sputter warning.
					local sp1 = AudioDesign.sputterHapticPulse()
					pulseHaptic(sp1.strength, sp1.durationSeconds)
					task.delay(PickupJuice.SPUTTER_HAPTIC_GAP_SECONDS, function()
						local sp2 = AudioDesign.sputterHapticPulse()
						pulseHaptic(sp2.strength, sp2.durationSeconds)
					end)
				elseif effectiveThrottle > 1.1 and (now - lastHapticRumbleAt) >= 0.22 then
					lastHapticRumbleAt = now
					pulseHaptic(0.18, 0.08)
				end
			end

			local cam = Workspace.CurrentCamera
			if cam == nil then
				return
			end
			if activeRunId == nil then
				-- FP4 row 230: 0.6s crash/spin-out beat (camera pulls back
				-- while the wreck tumbles) before Run Complete takes over.
				if crashActive and activeRig ~= nil then
					crashElapsed += dt
					local pose = FlightFeel.crashPose(crashElapsed)
					local wreckPos = crashStartPos + Vector3.new(0, pose.fallY, -24 * crashElapsed)
					if 1.4 > wreckPos.Y then
						wreckPos = Vector3.new(wreckPos.X, 1.4, wreckPos.Z)
					end
					renderRocketPos = wreckPos
					frameRocketPos = wreckPos
					local crashCamPos = wreckPos
						+ Vector3.new(0, 7.2 + pose.pullback, 19 + pose.pullback)
					local crashLook = wreckPos + Vector3.new(0, 1.0, -20)
					local crashCF = CFrame.lookAt(crashCamPos, crashLook)
						* CFrame.Angles(0, 0, pose.rollRad * 0.25)
					cam.CameraType = Enum.CameraType.Scriptable
					cam.CFrame = crashCF
					RocketVisuals.update(
						activeRig,
						dt,
						wreckPos,
						pose.pitchRad,
						0,
						pose.rollRad,
						0,
						false,
						0,
						false,
						latestSpeed,
						crashCF,
						false,
						false,
						nil,
						false,
						0
					)
					renderRivalRigs(dt)
					if crashElapsed >= FlightFeel.CRASH_BEAT_SECONDS then
						crashActive = false
					end
				end
				return
			end
			if now < hitstopUntil then
				return
			end

			-- Smoothly interpolate rocket position between 30Hz server ticks
			local posAlpha = math.min(1, dt * 18)
			renderRocketPos = renderRocketPos:Lerp(targetRocketPos, posAlpha)
			-- FP4 row 229: 1.0s cinematic pad blast-off (row 243 hover-bob
			-- rides the pad end of the blend, decaying as the rocket lifts).
			if launchPadPos ~= nil then
				local padPos = launchPadPos :: Vector3
				launchElapsed = math.min(FlightFeel.LAUNCH_TAKEOFF_SECONDS, launchElapsed + dt)
				local tEase = FlightFeel.launchEase(launchElapsed)
				frameRocketPos = padPos:Lerp(targetRocketPos, tEase)
					+ Vector3.new(
						0,
						FlightFeel.launchHoverBob(launchElapsed) * (1 - tEase * 0.7),
						0
					)
				if launchElapsed >= FlightFeel.LAUNCH_TAKEOFF_SECONDS then
					launchPadPos = nil
				end
			else
				frameRocketPos = renderRocketPos
			end
			renderRivalRigs(dt)

			-- Smooth steering for camera lag (#2), banking (#3), and nose pitch (#43)
			local steerAlpha = math.min(1, dt * 8)
			local bankVisualMult = if latestBankingActive then 1.4 else 1.0
			smoothedSteerX += (clientSteerCurve(math.clamp(rawSteerX * bankVisualMult, -1, 1)) - smoothedSteerX) * steerAlpha
			smoothedSteerY += (clientSteerCurve(rawSteerY) - smoothedSteerY) * steerAlpha

			-- Dynamic FOV (70 -> 84 on throttle, 64 on air-brake) & pull-back (v2.3 Row 136)
			local speedNorm = FlightFeel.speedNorm(latestSpeed)
			local targetFov = FlightFeel.targetFov(latestSpeed, effectiveBrake)
			cam.FieldOfView += (targetFov - cam.FieldOfView) * math.min(1, dt * 7)

			-- Spring-damped lateral camera lag (v2.3 Row 131)
			local lagTX, lagTY = FlightFeel.lagTarget(smoothedSteerX, smoothedSteerY)
			local lagNX, lagVX =
				FlightFeel.springStepAxis(cameraLagOffset.X, cameraLagVelX, lagTX, dt)
			local lagNY, lagVY =
				FlightFeel.springStepAxis(cameraLagOffset.Y, cameraLagVelY, lagTY, dt)
			cameraLagVelX = lagVX
			cameraLagVelY = lagVY
			cameraLagOffset = Vector3.new(lagNX, lagNY, 0)

			-- Decay directional screen shake (#92)
			-- FP5 item 37: stall buffet adds a small wing-wobble jitter near
			-- the air-brake floor (RocketVisuals carries the nose wobble).
			local jitter = if sputterActive then 0.28 elseif latestStallBuffet then 0.16 else 0
			local mag = shakeMagnitude + jitter * Ftue.shakeScale(reduceShakeEnabled)
			if shakeMagnitude > 0.01 then
				shakeMagnitude = math.max(0, shakeMagnitude - dt * 11)
			end
			local shakeVec = Vector3.new(
				(math.random() - 0.5) * mag + shakeDir.X * shakeMagnitude * 0.45,
				(math.random() - 0.5) * mag + shakeDir.Y * shakeMagnitude * 0.45,
				0
			)

			-- FP4 row 216: raised dorsal chase camera (7.2 studs above the
			-- spine, 19+ studs back, looking 45 ahead) so the sleek dorsal
			-- silhouette, wings and nose read cleanly -- never the nozzle bore.
			local camOff = FlightFeel.chaseCameraOffset(speedNorm, effectiveBrake)
			local chasePos = frameRocketPos
				+ Vector3.new(0, camOff.height, camOff.back)
				+ cameraLagOffset
				+ shakeVec
			local chaseLook = frameRocketPos
				+ Vector3.new(
					smoothedSteerX * 5.0,
					FlightFeel.CAMERA_LOOK_HEIGHT + smoothedSteerY * 3.0,
					-FlightFeel.CAMERA_LOOK_AHEAD
				)
			local camPos = chasePos
			local camLook = chaseLook
			if launchPadPos ~= nil then
				-- Row 229: camera sweeps from the pad side/rear into the chase spot.
				local padPos = launchPadPos :: Vector3
				local sweepEase = FlightFeel.launchEase(launchElapsed)
				local startPos = padPos + Vector3.new(9, 4.5, -8)
				local startLook = padPos + Vector3.new(0, 2.0, -14)
				camPos = startPos:Lerp(chasePos, sweepEase)
				camLook = startLook:Lerp(chaseLook, sweepEase)
			end

			-- Item 138: 3s pre-race Grid Flyover pan across the lined-up grid.
			if latestRaceCountdown > 0 then
				local fly = RaceDepth.gridFlyoverOffset(
					latestRaceCountdown,
					balance.RACES.COUNTDOWN_SECONDS,
					math.max(11, latestGridSpanStuds)
				)
				camPos = frameRocketPos + Vector3.new(fly.x, 7 + fly.y, 27)
				camLook = frameRocketPos + Vector3.new(0, 1, -8)
			end

			-- FP4 row 224: 6.5 deg camera banking paired with the rig roll.
			local bankRad = FlightFeel.cameraBankRad(smoothedSteerX)
			local camCF = CFrame.lookAt(camPos, camLook) * CFrame.Angles(0, 0, bankRad)
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = camCF

			-- FP4 row 232: debris within 14 studs of the lens fades out so
			-- chunks never slam across the sightline.
			if now - lensDebrisBuiltAt >= 0.25 or lensDebrisCourse ~= activeCourseIndex then
				lensDebrisBuiltAt = now
				lensDebrisCourse = activeCourseIndex
				lensDebrisParts = table.create(16)
				local courses = Workspace:FindFirstChild("Courses")
				local course = if courses ~= nil
					then courses:FindFirstChild("Course_" .. tostring(activeCourseIndex))
					else nil
				local activeFolder = if course ~= nil
					then course:FindFirstChild("ActiveRun")
					else nil
				if activeFolder ~= nil then
					for _, seg in activeFolder:GetChildren() do
						for _, child in seg:GetChildren() do
							if child:IsA("BasePart") and not child.Anchored then
								table.insert(lensDebrisParts, child)
							end
						end
					end
				end
			end
			for _, desc in lensDebrisParts do
				if desc.Parent ~= nil then
					local lensFade =
						FlightFeel.debrisLensTransparency((desc.Position - camPos).Magnitude)
					if lensFade > 0 then
						desc.LocalTransparencyModifier = lensFade
					elseif desc.LocalTransparencyModifier > 0 then
						desc.LocalTransparencyModifier = 0
					end
				end
			end
			-- Update 3D rocket model + localized reactive boundary shimmer
			if activeRig ~= nil then
				local pitchRad = FlightFeel.nosePitchRad(smoothedSteerY)
				local yawRad = FlightFeel.rocketYawRad(smoothedSteerX)
				local rollRad = FlightFeel.rocketRollRad(smoothedSteerX)
				RocketVisuals.update(
					activeRig,
					dt,
					frameRocketPos,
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
					latestCoreLockWorldPos,
					latestAfterburnerUnlocked,
					latestFuelRatio,
					latestInUpdraft,
					latestGroundEffect,
					latestStallBuffet,
					latestThermalSurge,
					latestVectoredUnlocked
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
		end
	)
end

function FlightController.setTouchSteer(x: number, y: number)
	local mult = UiLayout.sensitivityMultiplier(steerSensitivityLevel)
	touchSteerX = math.clamp(x * mult, -1, 1)
	touchSteerY = math.clamp(y * mult, -1, 1)
end

function FlightController.setTouchThrottle(active: boolean)
	touchThrottle = active
end

function FlightController.setTouchAirBrake(active: boolean)
	touchAirBrake = active
end

-- FP4 Section 3 (rows 63/88): visible rival rockets with team-colored
-- wingtip trails, floating rank nameplates, and near-nose translucency so a
-- rival within 10 studs never blocks the view of a core.
local rivalRigs: { [number]: any } = {}

local function makeRivalRig(entry: { [string]: any }): any
	local tint: Color3? = nil
	if type(entry.trailColor) == "table" then
		local tc = entry.trailColor
		if type(tc[1]) == "number" and type(tc[2]) == "number" and type(tc[3]) == "number" then
			tint = Color3.fromRGB(math.floor(tc[1]), math.floor(tc[2]), math.floor(tc[3]))
		end
	end
	-- FP4 rows 63/73: rival rigs morph with the levels that racer flies on
	-- (equalized loaner preset or open-build garage levels), tinted per team.
	local rig = RocketVisuals.create(
		if type(entry.levels) == "table" then entry.levels else nil,
		"",
		0,
		tint
	)
	-- Item 133: golden crown marker (visible only while this rival leads).
	local crown = Instance.new("Part")
	crown.Name = "LeaderCrown"
	crown.Size = Vector3.new(2.0, 0.8, 2.0)
	crown.Color = Color3.fromRGB(252, 212, 44)
	crown.Material = Enum.Material.Neon
	crown.Anchored = true
	crown.CanCollide = false
	crown.CanQuery = false
	crown.CanTouch = false
	crown.Transparency = 1
	crown:SetAttribute("LocalCF", CFrame.new(0, 3.6, 0))
	crown.CFrame = CFrame.new(0, 3.6, 0)
	crown.Parent = rig.model
	-- Item 131: slipstream streaks trailing the leader while YOU draft.
	local slipstream: { Part } = {}
	for streakIdx = -1, 1 do
		local streak = Instance.new("Part")
		streak.Name = "SlipstreamStreak"
		streak.Size = Vector3.new(0.35, 0.35, 22)
		streak.Color = Color3.fromRGB(150, 230, 255)
		streak.Material = Enum.Material.Neon
		streak.Anchored = true
		streak.CanCollide = false
		streak.CanQuery = false
		streak.CanTouch = false
		streak.Transparency = 1
		streak:SetAttribute("LocalCF", CFrame.new(streakIdx * 1.7, 0, 12))
		streak.CFrame = CFrame.new(streakIdx * 1.7, 0, 12)
		streak.Parent = rig.model
		table.insert(slipstream, streak)
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "RivalNameplate"
	bb.Size = UDim2.fromOffset(168, 32)
	bb.StudsOffset = Vector3.new(0, 3.6, 0)
	bb.MaxDistance = 420
	bb.Parent = rig.root
	local plate = Instance.new("TextLabel")
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	plate.BackgroundTransparency = 0.25
	plate.Font = Enum.Font.FredokaOne
	plate.Text = ""
	plate.TextColor3 = Color3.fromRGB(255, 255, 255)
	plate.TextScaled = true
	plate.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = plate
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(15, 23, 42)
	stroke.Thickness = 2
	stroke.Parent = plate
	if tint ~= nil then
		plate.TextColor3 = tint :: Color3
	end
	-- FP5 item 270: capture the rig part list once at build time so the
	-- near-fade toggle never rescans descendants mid-flight.
	local modelParts: { BasePart } = table.create(16)
	for _, desc in rig.model:GetDescendants() do
		if desc:IsA("BasePart") then
			table.insert(modelParts, desc)
		end
	end
	return {
		rig = rig,
		parts = modelParts,
		prevTargetPos = Vector3.zero,
		lastTargetAt = 0,
		lastPlateText = "",

		crown = crown,
		slipstream = slipstream,
		plate = plate,
		nameplate = bb,
		targetPos = Vector3.zero,
		renderPos = Vector3.zero,
		speed = 56,
		rank = 0,
		distance = 0,
		faded = false,
		seen = false,
	}
end

function FlightController.updateRivalRockets(rivals: any, myDistance: number)
	if type(rivals) ~= "table" then
		return
	end
	-- FP4 rows 63/84: rigs for racers the server no longer reports (forfeited
	-- via abort/disconnect) are destroyed instead of haunting the course.
	local seenUids: { [number]: boolean } = {}
	for _, pruneEntry in rivals do
		if type(pruneEntry) == "table" and type(pruneEntry.userId) == "number" then
			seenUids[math.floor(pruneEntry.userId)] = true
		end
	end
	for uid, rivalState in rivalRigs do
		if not seenUids[uid] then
			RocketVisuals.destroy(rivalState.rig)
			rivalRigs[uid] = nil
		end
	end
	for _, entry in rivals do
		if
			type(entry) == "table"
			and type(entry.userId) == "number"
			and type(entry.pos) == "table"
		then
			local uid = math.floor(entry.userId)
			local state = rivalRigs[uid]
			if state == nil then
				state = makeRivalRig(entry)
				rivalRigs[uid] = state
			end
			local worldPos = LaneLayout.toWorld(activeCourseIndex, entry.pos)
			if state.seen then
				state.prevTargetPos = state.targetPos
				state.lastTargetAt = os.clock()
			end
			state.targetPos = Vector3.new(worldPos[1], worldPos[2], worldPos[3])
			if not state.seen then
				state.renderPos = state.targetPos
				state.seen = true
			end
			state.speed = if type(entry.speed) == "number" then entry.speed else 56
			state.rank = if type(entry.rank) == "number" then entry.rank else 0
			state.distance = if type(entry.distance) == "number" then entry.distance else 0
			local gap = math.floor(state.distance - myDistance + 0.5)
			local gapText = if gap >= 0
				then string.format("+%dm", gap)
				else string.format("-%dm", math.abs(gap))
			local displayName = tostring(entry.name or "Rival")
			if entry.isBot ~= true then
				displayName = "@" .. displayName
			end
			local crownPrefix = if state.rank == 1 then "\u{1F451} " else ""
			local plateText = string.format(
				"%s#%d %s %s",
				crownPrefix,
				math.max(1, state.rank),
				displayName,
				gapText
			)
			if state.lastPlateText ~= plateText then
				state.lastPlateText = plateText
				state.plate.Text = plateText
			end
		end
	end
end

renderRivalRigs = function(dt: number)
	if next(rivalRigs) == nil then
		return
	end
	local cam = Workspace.CurrentCamera
	for rivalUid, state in rivalRigs do
		-- FP5 item 256: velocity-lead extrapolation between 15 Hz updates.
		local secondsSince = math.max(0.001, os.clock() - (state.lastTargetAt or os.clock()))
		local prevPos = state.prevTargetPos or state.targetPos
		local stepped = MobilePerf.rivalRenderStep(
			{ state.renderPos.X, state.renderPos.Y, state.renderPos.Z },
			{ state.targetPos.X, state.targetPos.Y, state.targetPos.Z },
			{ prevPos.X, prevPos.Y, prevPos.Z },
			secondsSince,
			dt
		)
		state.renderPos = Vector3.new(stepped[1], stepped[2], stepped[3])
		local camCF = if cam ~= nil
			then cam.CFrame
			else CFrame.lookAt(state.renderPos + Vector3.new(0, 5, 16), state.renderPos)
		local nearDist = (state.renderPos - frameRocketPos).Magnitude
		local near = 10 > nearDist
		if near ~= state.faded then
			state.faded = near
			local mod = if near then 0.55 else 0
			local fadeParts: { BasePart } = state.parts or {}
			for _, desc in fadeParts do
				desc.LocalTransparencyModifier = mod
			end
		end
		RocketVisuals.update(
			state.rig,
			dt,
			state.renderPos,
			0,
			0,
			0,
			1.0,
			false,
			1.0,
			false,
			state.speed,
			camCF
		)
		-- Items 131/133: crown on the leader, slipstream from the leader
		-- back to you while drafting (purely visual wind streaks).
		if state.crown ~= nil then
			state.crown.Transparency = if state.rank == 1 then 0.1 else 1
		end
		local draftingThis = latestDraftingLeaderUserId ~= nil
			and rivalUid == latestDraftingLeaderUserId
		if type(state.slipstream) == "table" then
			for _, streakPart in state.slipstream do
				streakPart.Transparency = if draftingThis then 0.55 else 1
			end
		end
	end
end

-- Row 124: rival nameplates are floating world BillboardGuis too.
function FlightController.setWorldTagsHidden(hidden: boolean)
	for _, rivalState in rivalRigs do
		local bb = rivalState.nameplate
		if bb ~= nil then
			bb.Enabled = not hidden
		end
	end
end

function FlightController.clearRivalRockets()
	for _, rivalState in rivalRigs do
		RocketVisuals.destroy(rivalState.rig)
	end
	table.clear(rivalRigs)
end

function FlightController.onRunStarted(
	runId: number,
	courseIndex: number,
	levels: TrackSystem.TrackLevels?,
	equippedSkin: string?,
	condemnLevel: number?,
	equippedTrail: string?,
	-- FP5 item 176: equipped Nose Art decal stamps the live rocket.
	equippedDecal: string?
)
	activeRunId = runId
	activeCourseIndex = courseIndex
	lastLaunchLevels = levels
	lastLaunchSkin = equippedSkin or ""
	lastLaunchCondemn = condemnLevel or 0
	lastLaunchTrail = equippedTrail or ""
	lastLaunchDecal = equippedDecal or ""
	for _, rivalState in rivalRigs do
		RocketVisuals.destroy(rivalState.rig)
	end
	table.clear(rivalRigs)
	sputterActive = false
	spectatingActive = false
	shakeMagnitude = 0
	shakeDir = Vector3.zero
	touchSteerX = 0
	touchSteerY = 0
	touchThrottle = false
	touchAirBrake = false
	FlightController.cleanupRunConnections()
	MobilePerf.maidGiveTask(runMaid, function()
		lastSentIntent = nil
	end)
	lastSentIntent = nil
	lastSendAt = 0
	kbLeft = false
	kbRight = false
	kbUp = false
	kbDown = false
	kbThrottle = false
	kbBrake = false
	gpThrottle = false
	gpBrake = false
	gpRawX = 0
	gpRawY = 0
	smoothedSteerX = 0
	smoothedSteerY = 0
	cameraLagOffset = Vector3.zero
	cameraLagVelX = 0
	cameraLagVelY = 0
	crashActive = false
	crashElapsed = 0
	latestHullRatio = 1.0
	latestSpeed = balance.FLIGHT.BASE_CRUISE_SPEED
	launchElapsed = 0
	latestFuelRatio = 1.0
	latestAfterburnerUnlocked = false
	latestGroundEffect = false
	latestStallBuffet = false
	latestThermalSurge = false
	latestVectoredUnlocked = false
	latestBankingActive = false
	inputBufferState = FlightMechanics.newInputBufferState()

	local startWorld = LaneLayout.toWorld(courseIndex, { 0, 22, 0 })
	targetRocketPos = Vector3.new(startWorld[1], startWorld[2], startWorld[3])
	renderRocketPos = targetRocketPos
	frameRocketPos = targetRocketPos
	-- FP4 row 229: the rig blasts off this pad point over the next 1.0s.
	launchPadPos = Vector3.new(targetRocketPos.X, FlightFeel.LAUNCH_PAD_HEIGHT, targetRocketPos.Z)

	if activeRig ~= nil then
		RocketVisuals.destroy(activeRig)
		activeRig = nil
	end
	if spectateRig ~= nil then
		RocketVisuals.destroy(spectateRig)
		spectateRig = nil
	end
	local launchedRig =
		RocketVisuals.create(levels, equippedSkin, condemnLevel, nil, equippedTrail, equippedDecal)
	activeRig = launchedRig
	RocketVisuals.setLaunching(launchedRig)
end

-- FP5 item 205: resume the SAME run after an Emergency Refuel purchase.
-- Rebuilds the wrecked rig from the remembered launch identity, restores
-- the mid-run position, and re-arms intent sending for this runId.
function FlightController.resumeAfterRefuel(runId: number, courseIndex: number, pos: { number }?)
	activeRunId = runId
	activeCourseIndex = courseIndex
	crashActive = false
	crashElapsed = 0
	launchPadPos = nil
	launchElapsed = 0
	touchSteerX = 0
	touchSteerY = 0
	touchThrottle = false
	touchAirBrake = false
	shakeMagnitude = 0
	shakeDir = Vector3.zero
	if activeRig ~= nil then
		RocketVisuals.destroy(activeRig)
		activeRig = nil
	end
	activeRig = RocketVisuals.create(
		lastLaunchLevels,
		lastLaunchSkin,
		lastLaunchCondemn,
		nil,
		lastLaunchTrail,
		lastLaunchDecal
	)
	local resumePos = if type(pos) == "table" then pos else { 0, 22, 0 }
	local worldPos = LaneLayout.toWorld(courseIndex, resumePos)
	targetRocketPos = Vector3.new(worldPos[1], worldPos[2], worldPos[3])
	renderRocketPos = targetRocketPos
	frameRocketPos = targetRocketPos
end

-- Keeps smoking wreck visible in the canyon behind Run Complete modal (#42)
function FlightController.onRunCrashBeat(endReason: string?)
	FlightController.cleanupRunConnections()
	activeRunId = nil
	sputterActive = false
	touchSteerX = 0
	touchSteerY = 0
	touchThrottle = false
	touchAirBrake = false
	shakeMagnitude = 2.0
	crashElapsed = 0
	crashStartPos = frameRocketPos
	-- Fuel-out endings keep the glide wreck (no tumble); hull/ground
	-- endings play the 0.6s spin-out beat (row 230).
	crashActive = endReason ~= "fuel"
	launchPadPos = nil
	if activeRig ~= nil then
		RocketVisuals.setWrecked(activeRig)
	end
end

function FlightController.onReturnToHub()
	FlightController.cleanupRunConnections()
	for _, rivalState in rivalRigs do
		RocketVisuals.destroy(rivalState.rig)
	end
	table.clear(rivalRigs)
	activeRunId = nil
	sputterActive = false
	spectatingActive = false
	crashActive = false
	launchPadPos = nil
	if activeRig ~= nil then
		RocketVisuals.destroy(activeRig)
		activeRig = nil
	end
	if spectateRig ~= nil then
		RocketVisuals.destroy(spectateRig)
		spectateRig = nil
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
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
	local camCF = CFrame.lookAt(
		rocketPos + Vector3.new(0, FlightFeel.CAMERA_HEIGHT, FlightFeel.CAMERA_PULLBACK_BASE),
		rocketPos + Vector3.new(0, FlightFeel.CAMERA_LOOK_HEIGHT, -FlightFeel.CAMERA_LOOK_AHEAD)
	)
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
	renderRivalRigs(1 / 30)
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
	latestInUpdraft = state.inUpdraft == true
	latestGroundEffect = state.groundEffectActive == true
	latestStallBuffet = state.stallBuffetActive == true
	latestBankingActive = state.bankingActive == true
	latestAfterburnerUnlocked = state.afterburnerUnlocked == true
	latestRaceCountdown = if type(state.raceCountdown) == "number" then state.raceCountdown else 0
	latestDraftingLeaderUserId = if type(state.draftingLeaderUserId) == "number"
		then math.floor(state.draftingLeaderUserId)
		else nil
	if type(state.raceRivals) == "table" then
		latestGridSpanStuds = math.max(11, #state.raceRivals * balance.RACES.LANE_SPACING_STUDS)
	end
	latestThermalSurge = state.thermalSurgeActive == true
	latestVectoredUnlocked = state.vectoredUnlocked == true
	if type(state.fuel) == "number" and type(state.maxFuel) == "number" then
		latestFuelRatio = math.clamp(state.fuel / math.max(1, state.maxFuel), 0, 1)
	end
	if type(state.coreLockTargetPos) == "table" then
		local cw = LaneLayout.toWorld(activeCourseIndex, state.coreLockTargetPos)
		local cwPos = Vector3.new(cw[1], cw[2], cw[3])
		local rocketNow = targetRocketPos
		if type(state.pos) == "table" then
			local wpNow = LaneLayout.toWorld(activeCourseIndex, state.pos)
			rocketNow = Vector3.new(wpNow[1], wpNow[2], wpNow[3])
		end
		local coreDistNow = (cwPos - rocketNow).Magnitude
		-- FP5 item 20: diamond only within 90 studs (unlocked + brake).
		if
			ReticleHud.coreLockDiamondVisible(
				state.coreLockUnlocked == true,
				state.airBrakeActive == true,
				coreDistNow
			)
		then
			latestCoreLockWorldPos = cwPos
		else
			latestCoreLockWorldPos = nil
		end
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
	normal: { number }?,
	behaviors: FlightFeel.BehaviorFlags?
)
	if type(normal) == "table" and type(normal[1]) == "number" and type(normal[2]) == "number" then
		shakeDir = Vector3.new(normal[1], normal[2], 0)
	else
		shakeDir = Vector3.new(0, 0.5, 0)
	end

	-- Rows 291/292/300: 20-30ms hitstop on heavy breaks, directional
	-- impulse-scaled shake, per-material haptic ticks (all Juice-sourced).
	local hitstop = PickupJuice.hitstopSeconds(materialId, isCore, isExplosive == true)
	if hitstop > 0 then
		hitstopUntil = os.clock() + hitstop
	end
	local boost = PickupJuice.shakeMagnitude(materialId, isCore, isExplosive == true)
	shakeMagnitude = math.min(3.2, shakeMagnitude + boost * Ftue.shakeScale(reduceShakeEnabled))
	local haptic = AudioDesign.hapticForImpact(materialId, isCore, isExplosive == true)
	pulseHaptic(haptic.strength, haptic.durationSeconds)
	if hitstop > 0 and activeRig ~= nil then
		if materialId == "stone" or materialId == "steel" then
			RocketVisuals.triggerNoseGlow(activeRig) -- glowing red nose (#8)
		elseif isCore or isExplosive == true then
			RocketVisuals.triggerBehaviorPulse(activeRig)
		end
	end

	-- FP4 row 236: tier-behavior firings get their own visual + tactile
	-- pulse (ablative cyan flash, shockwave ring, ignition orange tip,
	-- core-lock bracket snap) on top of the generic impact feedback.
	if type(behaviors) == "table" and activeRig ~= nil then
		for _, kind in FlightFeel.behaviorPulseKinds(behaviors) do
			RocketVisuals.triggerBehaviorPulse(activeRig, kind)
			if kind == "ablative" then
				pulseHaptic(0.3, 0.06)
			elseif kind == "shockwave" then
				pulseHaptic(0.7, 0.12)
			elseif kind == "ignition" then
				pulseHaptic(0.5, 0.08)
			else
				pulseHaptic(0.25, 0.05)
			end
		end
	end
end

-- FP4 row 238: boundary graze -- soft spark (EffectsController) plus this
-- gentle directional camera nudge and a light haptic tick.
function FlightController.onBoundaryGraze(normal: { number }?)
	if type(normal) == "table" then
		local nx = 0
		local ny = 0
		if type(normal[1]) == "number" then
			nx = normal[1]
		end
		if type(normal[2]) == "number" then
			ny = normal[2]
		end
		shakeDir = Vector3.new(nx, ny, 0)
	end
	shakeMagnitude = math.min(1.2, shakeMagnitude + 0.35 * Ftue.shakeScale(reduceShakeEnabled))
	FlightController.onNearMissGraze()
end

-- FP5 item 293: near-miss graze is a 0.20 double-tap.
function FlightController.onNearMissGraze()
	local pulses = AudioDesign.nearMissGrazePulses()
	local first = pulses[1]
	if first ~= nil then
		pulseHaptic(first.strength, first.durationSeconds)
	end
	local second = pulses[2]
	if second ~= nil then
		task.delay(AudioDesign.GRAZE_GAP_SECONDS, function()
			pulseHaptic(second.strength, second.durationSeconds)
		end)
	end
end

-- FP4 row 322: recorded FPS samples for the device stress-test protocol.
function FlightController.getFpsSamples(): { number }
	return fpsSampler.samples
end

function FlightController.getFpsSummary(): { [string]: any }
	return LaunchReadiness.samplerSummary(fpsSampler)
end

function FlightController.getEffectiveThrottle(): number
	return lastEffectiveThrottle
end

function FlightController.getAirBrakeHeld(): boolean
	return lastAirBrakeHeld
end

function FlightController.isFlightCameraLocked(): boolean
	return FlightFeel.flightCameraLocked(activeRunId ~= nil)
end

return FlightController
