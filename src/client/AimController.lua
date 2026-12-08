--!strict
--[[
	AimController — drag-and-release slingshot aiming, trajectory preview dots,
	projectile flight + roll-out presentation, camera ride, and floating Rubble popups.

	Honors BRIEF §3, §6.2, §7.1, L2:
	- Drag-and-release works identically on touch (phone) and mouse (desktop).
	- Preview dots trace the first third of the arc so aim is a skill, not a guess.
	- Cancel zone (pulling < 10% draw) aborts cleanly without spending the shot.
	- Camera rides the projectile client-side (presentation only); server validates
	  all impacts and payouts.
	- Floating Rubble popups appear at the break location in the moment.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BalanceConfig = require(Shared:WaitForChild("BalanceConfig"))
local Economy = require(Shared:WaitForChild("Economy"))
local LaneLayout = require(Shared:WaitForChild("LaneLayout"))

local launchShotRemote = Remotes:WaitForChild("LaunchShot") :: RemoteEvent
local reportImpactRemote = Remotes:WaitForChild("ReportImpact") :: RemoteEvent
local endShotRemote = Remotes:WaitForChild("EndShot") :: RemoteEvent

local AimController = {}

local PREVIEW_DOT_COUNT = 12
local GRAVITY = 196.2
local ROLL_FRICTION = 0.965
local STOP_SPEED = 4.0

local state = {
	laneIndex = 1,
	shotNonce = 1,
	projectileTier = 1,
	launcherTier = 1,
	equippedSkin = "",
	inLaneMode = false,
	isDragging = false,
	dragStart = Vector2.zero,
	currentYaw = 0,
	currentPitch = 28,
	currentDraw = 0,
	shotActive = false,
	activeShotId = 0,
}

local previewDots: { Part } = {}
local activeProjectile: Part? = nil
local onShotStateChanged: ((boolean) -> ())? = nil

local function ensurePreviewDots()
	if #previewDots > 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "AimPreviewDots"
	folder.Parent = Workspace
	for i = 1, PREVIEW_DOT_COUNT do
		local dot = Instance.new("Part")
		dot.Name = "Dot_" .. tostring(i)
		dot.Shape = Enum.PartType.Ball
		dot.Size = Vector3.new(1.1, 1.1, 1.1)
		dot.Anchored = true
		dot.CanCollide = false
		dot.Material = Enum.Material.Neon
		dot.Color = Color3.fromRGB(255, 224, 72)
		dot.Transparency = 1
		dot.Parent = folder
		table.insert(previewDots, dot)
	end
end

local function hidePreviewDots()
	for _, dot in previewDots do
		dot.Transparency = 1
	end
end

local function computeVelocityVector(yawDeg: number, pitchDeg: number, speed: number): Vector3
	local yawRad = math.rad(yawDeg)
	local pitchRad = math.rad(pitchDeg)
	local horiz = math.cos(pitchRad) * speed
	local vx = math.sin(yawRad) * horiz
	local vy = math.sin(pitchRad) * speed
	local vz = -math.cos(yawRad) * horiz -- Downrange is -Z
	return Vector3.new(vx, vy, vz)
end

local function updatePreviewDots()
	ensurePreviewDots()
	if not state.isDragging or state.currentDraw < 0.1 then
		hidePreviewDots()
		return
	end
	local ox, oy, oz = LaneLayout.getLaneOrigin(state.laneIndex)
	local origin = Vector3.new(ox, oy + 2.5, oz)
	local speed = Economy.computeLaunchVelocity(state.launcherTier, state.currentDraw)
	local vel = computeVelocityVector(state.currentYaw, state.currentPitch, speed)

	-- Trace the first third of the parabolic flight arc (BRIEF §6.2)
	local totalFlightTime = math.max(0.6, (2 * math.max(5, vel.Y)) / GRAVITY)
	local previewTime = totalFlightTime * 0.45

	for i, dot in previewDots do
		local t = (i / PREVIEW_DOT_COUNT) * previewTime
		local pos = origin + vel * t + Vector3.new(0, -0.5 * GRAVITY * t * t, 0)
		if pos.Y < 0.6 then
			dot.Transparency = 1
		else
			dot.CFrame = CFrame.new(pos)
			dot.Transparency = 0.15 + (i / PREVIEW_DOT_COUNT) * 0.45
		end
	end
end

function AimController.spawnRubblePopup(worldPos: Vector3, rubbleAmount: number)
	if rubbleAmount <= 0 then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "RubblePopup"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(worldPos + Vector3.new(0, 3, 0))
	anchor.Parent = Workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 40)
	bb.AlwaysOnTop = true
	bb.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 224, 66)
	label.TextStrokeTransparency = 0.15
	label.Text = "+" .. tostring(rubbleAmount)
	label.Parent = bb

	Debris:AddItem(anchor, 1.1)
end

function AimController.focusLauncherCamera()
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local ox, oy, oz = LaneLayout.getLaneOrigin(state.laneIndex)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(Vector3.new(ox, oy + 14, oz + 24), Vector3.new(ox, oy + 5, oz - 55))
end

function AimController.releaseCameraToCharacter()
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		cam.CameraType = Enum.CameraType.Custom
	end
end

function AimController.syncState(
	laneIndex: number,
	shotNonce: number,
	projectileTier: number,
	launcherTier: number,
	equippedSkin: string
)
	state.laneIndex = laneIndex
	state.shotNonce = shotNonce
	state.projectileTier = projectileTier
	state.launcherTier = launcherTier
	state.equippedSkin = equippedSkin
end

function AimController.setLaneMode(enabled: boolean)
	state.inLaneMode = enabled
	state.isDragging = false
	hidePreviewDots()
	if enabled then
		AimController.focusLauncherCamera()
	else
		AimController.releaseCameraToCharacter()
	end
end

-- Launches the visual projectile on client approval, rolls through wreckage,
-- reports impacts to server, and sends EndShot when momentum dies.
function AimController.onShotApproved(payload: { [string]: any })
	state.shotActive = true
	state.activeShotId = payload.shotId :: number
	hidePreviewDots()
	if onShotStateChanged ~= nil then
		onShotStateChanged(true)
	end

	if activeProjectile ~= nil then
		activeProjectile:Destroy()
		activeProjectile = nil
	end

	local projDef = BalanceConfig.getProjectile(payload.projectileTier :: number)
	local ox, oy, oz = LaneLayout.getLaneOrigin(state.laneIndex)
	local startPos = Vector3.new(ox, oy + projDef.radius + 1, oz)

	local ball = Instance.new("Part")
	ball.Name = "ActiveProjectile"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(projDef.radius * 2, projDef.radius * 2, projDef.radius * 2)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CFrame = CFrame.new(startPos)
	ball.Color = Color3.fromRGB(projDef.color[1], projDef.color[2], projDef.color[3])
	ball.Material = if projDef.tier == 7 then Enum.Material.Neon else Enum.Material.Slate

	local skinItem = BalanceConfig.MONETIZATION[state.equippedSkin]
	if skinItem ~= nil and skinItem.color ~= nil then
		ball.Color = Color3.fromRGB(skinItem.color[1], skinItem.color[2], skinItem.color[3])
	end

	ball.Parent = Workspace
	activeProjectile = ball

	local vel = computeVelocityVector(
		payload.yawDeg :: number,
		payload.pitchDeg :: number,
		payload.launchVelocity :: number
	)
	local pos = startPos
	local shotId = state.activeShotId
	local hitCooldown: { [string]: number } = {}
	local elapsed = 0
	local maxImpulse = payload.maxAllowedImpulse :: number

	local lanes = Workspace:FindFirstChild("Lanes")
	local laneFolder = if lanes ~= nil
		then lanes:FindFirstChild("Lane_" .. tostring(state.laneIndex))
		else nil

	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function(dt: number)
		local step = math.min(dt, 0.05)
		elapsed += step

		-- Ballistic flight + ground roll-out (Shape B: BRIEF §4.3)
		vel += Vector3.new(0, -GRAVITY * step, 0)
		pos += vel * step

		local floorY = projDef.radius
		if pos.Y <= floorY then
			pos = Vector3.new(pos.X, floorY, pos.Z)
			if vel.Y < -12 then
				vel = Vector3.new(vel.X * 0.88, -vel.Y * 0.25, vel.Z * 0.88)
			else
				vel = Vector3.new(vel.X * ROLL_FRICTION, 0, vel.Z * ROLL_FRICTION)
			end
		end

		-- Keep inside lane walls
		local minX = ox - (LaneLayout.LANE_WIDTH * 0.5 - projDef.radius)
		local maxX = ox + (LaneLayout.LANE_WIDTH * 0.5 - projDef.radius)
		if pos.X < minX then
			pos = Vector3.new(minX, pos.Y, pos.Z)
			vel = Vector3.new(math.abs(vel.X) * 0.6, vel.Y, vel.Z)
		elseif pos.X > maxX then
			pos = Vector3.new(maxX, pos.Y, pos.Z)
			vel = Vector3.new(-math.abs(vel.X) * 0.6, vel.Y, vel.Z)
		end

		ball.CFrame = CFrame.new(pos) * CFrame.Angles(-elapsed * 8, 0, 0)

		-- Camera rides the projectile (presentation only)
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(pos + Vector3.new(0, 12, 22), pos + Vector3.new(0, 1, -12))
		end

		-- Check collisions against field panels in our lane
		local activeField = if laneFolder ~= nil
			then laneFolder:FindFirstChild("ActiveField")
			else nil
		if activeField ~= nil then
			local speed = vel.Magnitude
			for _, child in activeField:GetChildren() do
				if child:IsA("BasePart") then
					local crack = child:GetAttribute("CrackState")
					if type(crack) ~= "number" or crack < 3 then
						local partId = child:GetAttribute("PartId")
						if type(partId) == "string" then
							local lastHit = hitCooldown[partId] or -10
							if elapsed - lastHit > 0.25 then
								local dist = (child.Position - pos).Magnitude
								local hitRadius = projDef.radius + (child.Size.Magnitude * 0.35)
								if dist <= hitRadius then
									hitCooldown[partId] = elapsed
									local frac = math.clamp(
										speed / math.max(1, payload.launchVelocity :: number),
										0.25,
										1.0
									)
									reportImpactRemote:FireServer({
										shotId = shotId,
										partId = partId,
										impulse = maxImpulse * frac,
									})
									-- Momentum dampens slightly on impact while rolling through wreckage
									vel *= 0.82
								end
							end
						end
					end
				end
			end
		end

		local carryDistance = math.max(0, oz - pos.Z)
		local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local done = (pos.Y <= floorY + 0.1 and horizSpeed < STOP_SPEED and elapsed > 0.8)
			or elapsed >= BalanceConfig.SHOT_MAX_DURATION_SECONDS
			or carryDistance >= BalanceConfig.DISTANCE_MAX_CAP

		if done then
			if conn ~= nil then
				conn:Disconnect()
				conn = nil
			end
			state.shotActive = false
			if activeProjectile ~= nil then
				Debris:AddItem(activeProjectile, 0.8)
				activeProjectile = nil
			end
			endShotRemote:FireServer({
				shotId = shotId,
				carryDistance = carryDistance,
				reason = if elapsed >= BalanceConfig.SHOT_MAX_DURATION_SECONDS
					then "timeout"
					else "momentum_spent",
			})
			if onShotStateChanged ~= nil then
				onShotStateChanged(false)
			end
			task.delay(0.6, function()
				if state.inLaneMode and not state.shotActive then
					AimController.focusLauncherCamera()
				end
			end)
		end
	end)
end

function AimController.init(shotStateCallback: (boolean) -> ())
	onShotStateChanged = shotStateCallback
	ensurePreviewDots()

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or not state.inLaneMode or state.shotActive then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			state.isDragging = true
			state.dragStart = Vector2.new(input.Position.X, input.Position.Y)
			state.currentDraw = 0
			state.currentYaw = 0
			state.currentPitch = 28
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if not state.isDragging or not state.inLaneMode or state.shotActive then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			local cur = Vector2.new(input.Position.X, input.Position.Y)
			local delta = cur - state.dragStart
			-- Pull back (downward drag) increases power; horizontal drag steers yaw
			local pullY = math.max(0, delta.Y)
			state.currentDraw = math.clamp(pullY / 180, 0, 1.0)
			state.currentYaw = math.clamp(-delta.X * 0.22, -45, 45)
			state.currentPitch = math.clamp(16 + state.currentDraw * 26, 10, 55)
			updatePreviewDots()
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if not state.isDragging then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			state.isDragging = false
			hidePreviewDots()
			-- Cancel zone: draw < 0.1 aborts cleanly without firing (BRIEF §6.2)
			if state.inLaneMode and not state.shotActive and state.currentDraw >= 0.1 then
				launchShotRemote:FireServer({
					yawDeg = state.currentYaw,
					pitchDeg = state.currentPitch,
					drawRatio = state.currentDraw,
					shotNonce = state.shotNonce,
				})
			end
		end
	end)
end

return AimController
