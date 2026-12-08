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
local DamageModel = require(Shared:WaitForChild("DamageModel"))
local Economy = require(Shared:WaitForChild("Economy"))
local HitDetection = require(Shared:WaitForChild("HitDetection"))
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
	anchor.CanQuery = false
	anchor.CanTouch = false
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

-- Spawns crisp, material-distinct client-side impact VFX:
-- - glass shatter: bright cyan-white flying glass shards + flash
-- - wood/stone/steel break: material-colored tumbling chunks
-- - crack: stress splinters/chips along hit normal
-- - deflect: bright ricochet sparks so non-breaking hits visibly bounce
local function spawnImpactVfx(
	worldPos: Vector3,
	normal: Vector3,
	reaction: DamageModel.ReactionKind,
	materialId: string
)
	local matDef = BalanceConfig.MATERIALS[materialId] or BalanceConfig.MATERIALS.wood
	local baseColor = Color3.fromRGB(matDef.color[1], matDef.color[2], matDef.color[3])

	local count = if reaction == "shatter"
		then 7
		elseif reaction == "break" then 5
		elseif reaction == "deflect" then 5
		else 4

	local outDir = if normal.Magnitude > 1e-4 then normal.Unit else Vector3.new(0, 0.5, 1).Unit

	for i = 1, count do
		local piece = Instance.new("Part")
		piece.Name = "ImpactVfx_" .. reaction
		piece.Anchored = false
		piece.CanCollide = false
		piece.CanQuery = false
		piece.CanTouch = false
		piece.TopSurface = Enum.SurfaceType.Smooth
		piece.BottomSurface = Enum.SurfaceType.Smooth

		local angle = (i / count) * math.pi * 2
		local spread =
			Vector3.new(math.cos(angle) * 0.85, 0.45 + (i % 3) * 0.25, math.sin(angle) * 0.85)
		local launchDir = (outDir * 0.75 + spread).Unit

		if reaction == "shatter" then
			piece.Size = Vector3.new(0.8 + (i % 3) * 0.35, 0.9, 0.2)
			piece.Color = if i % 2 == 0 then Color3.fromRGB(220, 248, 255) else baseColor
			piece.Material = Enum.Material.Glass
			piece.Transparency = 0.22
			piece.CFrame = CFrame.new(worldPos + spread * 0.8)
				* CFrame.Angles(i * 0.7, i * 1.1, i * 0.4)
			piece.Parent = Workspace
			piece.AssemblyLinearVelocity = launchDir * (28 + (i % 3) * 9)
			piece.AssemblyAngularVelocity = Vector3.new(8, -10, 12)
			Debris:AddItem(piece, 0.55)
		elseif reaction == "deflect" then
			piece.Shape = Enum.PartType.Ball
			piece.Size = Vector3.new(0.45, 0.45, 0.45)
			piece.Color = if i % 2 == 0
				then Color3.fromRGB(255, 232, 92)
				else Color3.fromRGB(255, 148, 48)
			piece.Material = Enum.Material.Neon
			piece.CFrame = CFrame.new(worldPos + outDir * 0.4)
			piece.Parent = Workspace
			piece.AssemblyLinearVelocity = launchDir * (26 + (i % 3) * 8)
			Debris:AddItem(piece, 0.30)
		elseif reaction == "crack" then
			piece.Size = Vector3.new(0.55, 0.55, 0.55)
			piece.Color = baseColor:Lerp(Color3.fromRGB(255, 210, 110), 0.35)
			piece.Material = Enum.Material.SmoothPlastic
			piece.CFrame = CFrame.new(worldPos + outDir * 0.5)
			piece.Parent = Workspace
			piece.AssemblyLinearVelocity = launchDir * (18 + (i % 3) * 6)
			piece.AssemblyAngularVelocity = Vector3.new(6, 5, -7)
			Debris:AddItem(piece, 0.35)
		else
			piece.Size = Vector3.new(1.1, 0.9, 0.9)
			piece.Color = baseColor
			piece.Material = if materialId == "wood"
				then Enum.Material.WoodPlanks
				elseif materialId == "stone" then Enum.Material.Concrete
				else Enum.Material.Metal
			piece.CFrame = CFrame.new(worldPos + spread * 0.6)
			piece.Parent = Workspace
			piece.AssemblyLinearVelocity = launchDir * (22 + (i % 3) * 7)
			piece.AssemblyAngularVelocity = Vector3.new(5, -6, 7)
			Debris:AddItem(piece, 0.55)
		end
	end
end

function AimController.onImpactResolved(payload: { [string]: any })
	local lanes = Workspace:FindFirstChild("Lanes")
	local lane = if lanes ~= nil
		then lanes:FindFirstChild("Lane_" .. tostring(state.laneIndex))
		else nil
	local field = if lane ~= nil then lane:FindFirstChild("ActiveField") else nil
	if field == nil then
		return
	end
	local primaryId = payload.partId :: string?
	local newlyBroken = payload.newlyBrokenIds :: { string }?
	if newlyBroken ~= nil then
		for _, id in newlyBroken do
			if id ~= primaryId then
				local part = field:FindFirstChild(id)
				if part ~= nil and part:IsA("BasePart") then
					local matAttr = part:GetAttribute("MaterialId")
					local matId = if type(matAttr) == "string" then matAttr else "wood"
					local rx: DamageModel.ReactionKind = if matId == "glass"
						then "shatter"
						else "break"
					spawnImpactVfx(part.Position, Vector3.new(0, 1, 0), rx, matId)
				end
			end
		end
	end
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
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CollisionGroup = BalanceConfig.COLLISION_GROUPS.PROJECTILE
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
	local projectileTier = payload.projectileTier :: number
	local hitCooldown: { [string]: number } = {}
	local localHealth: { [string]: number } = {}
	local localBroken: { [string]: boolean } = {}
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
		local prevPos = pos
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

		-- Swept collision check against field panels in our lane (Spherecast + swept AABB).
		-- Eliminates tunneling through thin glass panels and guarantees non-breaking hits deflect.
		local activeField = if laneFolder ~= nil
			then laneFolder:FindFirstChild("ActiveField")
			else nil
		if activeField ~= nil then
			local boxes: { HitDetection.TargetBox } = {}
			local partById: { [string]: BasePart } = {}

			for _, child in activeField:GetChildren() do
				if child:IsA("BasePart") and child.CanCollide then
					local crack = child:GetAttribute("CrackState")
					local partId = child:GetAttribute("PartId")
					if
						type(partId) == "string"
						and not localBroken[partId]
						and (type(crack) ~= "number" or crack < 3)
					then
						local matAttr = child:GetAttribute("MaterialId")
						local matId = if type(matAttr) == "string" then matAttr else "wood"
						partById[partId] = child
						table.insert(boxes, {
							id = partId,
							center = { child.Position.X, child.Position.Y, child.Position.Z },
							size = { child.Size.X, child.Size.Y, child.Size.Z },
							materialId = matId,
							collisionGroup = child.CollisionGroup,
						})
					end
				end
			end

			local segDelta = pos - prevPos
			local hits = HitDetection.sweepField(
				{ prevPos.X, prevPos.Y, prevPos.Z },
				{ pos.X, pos.Y, pos.Z },
				projDef.radius,
				boxes,
				BalanceConfig.COLLISION_GROUPS.PROJECTILE
			)

			-- Also assist with engine Spherecast along the swept segment
			if segDelta.Magnitude > 1e-3 then
				local rcParams = RaycastParams.new()
				rcParams.FilterType = Enum.RaycastFilterType.Include
				rcParams.FilterDescendantsInstances = { activeField }
				rcParams.CollisionGroup = BalanceConfig.COLLISION_GROUPS.PROJECTILE
				local castRes = Workspace:Spherecast(prevPos, projDef.radius, segDelta, rcParams)
				if castRes ~= nil and castRes.Instance:IsA("BasePart") then
					local pid = castRes.Instance:GetAttribute("PartId")
					local matchedPart: BasePart? = if type(pid) == "string"
						then partById[pid]
						else nil
					if type(pid) == "string" and matchedPart ~= nil then
						local alreadyListed = false
						for _, h in hits do
							if h.id == pid then
								alreadyListed = true
								break
							end
						end
						if not alreadyListed then
							local matAttr = castRes.Instance:GetAttribute("MaterialId")
							local matId = if type(matAttr) == "string" then matAttr else "wood"
							local tFrac = math.clamp(castRes.Distance / segDelta.Magnitude, 0, 1)
							table.insert(hits, 1, {
								id = pid,
								t = tFrac,
								hitPos = {
									castRes.Position.X,
									castRes.Position.Y,
									castRes.Position.Z,
								},
								normal = {
									castRes.Normal.X,
									castRes.Normal.Y,
									castRes.Normal.Z,
								},
								materialId = matId,
							})
						end
					end
				end
			end

			for _, hit in hits do
				local part: BasePart? = partById[hit.id]
				if part ~= nil and not localBroken[hit.id] then
					local lastHit = hitCooldown[hit.id] or -10
					if elapsed - lastHit > 0.12 then
						hitCooldown[hit.id] = elapsed
						local speed = vel.Magnitude
						local frac = math.clamp(
							speed / math.max(1, payload.launchVelocity :: number),
							0.25,
							1.0
						)
						local hitImpulse = maxImpulse * frac
						local dirUnit = if speed > 1e-3 then vel.Unit else Vector3.new(0, 0, -1)

						-- Server-authoritative impact report (BRIEF §7.2)
						reportImpactRemote:FireServer({
							shotId = shotId,
							partId = hit.id,
							impulse = hitImpulse,
							hitDir = { dirUnit.X, dirUnit.Y, dirUnit.Z },
						})

						-- Local reaction prediction for zero-latency visual/deflection feel
						local maxHpAttr = part:GetAttribute("MaxHealth")
						local curHpAttr = part:GetAttribute("Health")
						local maxHp = if type(maxHpAttr) == "number" and maxHpAttr > 0
							then maxHpAttr
							else (
								BalanceConfig.MATERIALS[hit.materialId]
								or BalanceConfig.MATERIALS.wood
							).baseHealth
						local curHp = if localHealth[hit.id] ~= nil
							then localHealth[hit.id]
							elseif type(curHpAttr) == "number" then curHpAttr
							else maxHp

						local eval = DamageModel.evaluateReaction(
							hit.materialId,
							curHp,
							maxHp,
							hitImpulse,
							projectileTier
						)
						localHealth[hit.id] = eval.remainingHealth

						local hitVec = Vector3.new(hit.hitPos[1], hit.hitPos[2], hit.hitPos[3])
						local normalVec = Vector3.new(hit.normal[1], hit.normal[2], hit.normal[3])
						spawnImpactVfx(hitVec, normalVec, eval.reaction, hit.materialId)

						local nextVel = HitDetection.resolveVelocity(
							{ vel.X, vel.Y, vel.Z },
							hit.normal,
							eval.reaction,
							hit.materialId
						)
						vel = Vector3.new(nextVel[1], nextVel[2], nextVel[3])

						if eval.reaction == "shatter" or eval.reaction == "break" then
							localBroken[hit.id] = true
							if hit.materialId == "glass" then
								part.LocalTransparencyModifier = 1
							end
						else
							-- Unbroken or resisted: bounce cleanly off the face, never pass through!
							local outN = if normalVec.Magnitude > 1e-4
								then normalVec.Unit
								else -dirUnit
							pos = hitVec + outN * (projDef.radius + 0.08)
							if pos.Y < floorY then
								pos = Vector3.new(pos.X, floorY, pos.Z)
							end
							break
						end
					end
				end
			end
		end

		ball.CFrame = CFrame.new(pos) * CFrame.Angles(-elapsed * 8, 0, 0)

		-- Camera rides the projectile (presentation only)
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(pos + Vector3.new(0, 12, 22), pos + Vector3.new(0, 1, -12))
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
