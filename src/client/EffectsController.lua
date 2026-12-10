--!strict
--[[
	EffectsController — client-side VFX, world-space damage/pickup popups,
	pickup bob/spin, distance-gate holographic shatter, and per-theme lighting
	shifts (#15, #18, #47, #48, #66, #69, #72, #80, #93, #94).
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("balance"))
local LaneLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LaneLayout"))
local CurrencyFormat =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CurrencyFormat"))
local FlightFeel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlightFeel"))
local Landscape = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Landscape"))
local UiLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiLayout"))
local CosmeticShop = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CosmeticShop"))
local PickupJuice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickupJuice"))
local Ftue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FtueAccessibility"))
local ReticleHud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ReticleHud"))
local HubLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HubLayout"))
local MobilePerf = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MobilePerf"))

local EffectsController = {}

-- FP5 item 261: every tween destroys itself on Completed (deferred one
-- tick so the Completed signal finishes dispatching first).
local function createTween(target: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local tween = TweenService:Create(target, info, goal)
	tween.Completed:Connect(function()
		task.defer(function()
			tween:Destroy()
		end)
	end)
	return tween
end

local activeCourseIndex = 1
local currentLightingKey = ""
local shatteredGates: { [string]: boolean } = {}
local onGateShatterCb: ((string?) -> ())? = nil
local lowGraphicsMode = false
-- FP4 row 197: equipped Shatter FX cosmetic tints every comic burst.
local equippedShatterFxId = ""
-- FP5 item 177: equipped Wreck Style recolors crash/core explosions.
local equippedWreckStyleId = ""
local activePopupCount = 0
local popupSlotIndex = 0
local MAX_CONCURRENT_POPUPS = 4
local activeStarburstHost: Part? = nil
local lastStarburstAt = 0
-- Popup merger for simultaneous panel hits (v2.3 Row 153)
local pendingRubbleSum = 0
local pendingRubblePos: Vector3? = nil
local pendingRubbleChain = 1
local pendingRubbleMat = "wood"
local pendingRubbleFlushScheduled = false
-- Lightweight recycled road scorch/crater pool (v2.3 Row 172)
local scorchPool: { Part } = {}
local MAX_SCORCH_DECALS = 16
-- Distance milestone celebration tracker (v2.3 Row 174)
local celebratedMilestones: { [number]: boolean } = {}
local MILESTONE_DISTANCES = { 1000, 2500, 5000, 10000 }
-- Live rocket world position + magnet radius for visual pickup pull & CoreBullseye near-hide (v2.3 Rows 201, 214)
local rocketWorldPosRef: Vector3? = nil
local rocketMagnetRadiusRef = 12
-- FP5 item 16: magnet-pull tether part (lazy, reused every pull).
local magnetTetherPart: Part? = nil
local magnetTetherUntilClock = 0

local function ensureMagnetTether(): Part
	if magnetTetherPart ~= nil then
		return magnetTetherPart
	end
	local tether = Instance.new("Part")
	tether.Name = "MagnetTether"
	tether.Size = Vector3.new(0.14, 0.14, 1)
	tether.Color = Color3.fromRGB(120, 240, 255)
	tether.Material = Enum.Material.Neon
	tether.Anchored = true
	tether.CanCollide = false
	tether.CanQuery = false
	tether.CanTouch = false
	tether.Transparency = 1
	tether.Parent = Workspace
	magnetTetherPart = tether
	return tether
end
-- Row 124: floating world BillboardGuis hide while Run Complete / Settings is up.
local worldTagsHidden = false

function EffectsController.setRocketPosition(worldPos: Vector3?, magnetRadius: number?)
	rocketWorldPosRef = worldPos
	if magnetRadius ~= nil then
		rocketMagnetRadiusRef = magnetRadius
	end
end

-- Course of the Day Golden Ghost rocket/ribbon state (Row 22)
local ghostWaypoints: { { t: number, x: number, y: number, z: number } }? = nil
local ghostStartClock = 0
local ghostModel: Model? = nil
local ghostTag: BillboardGui? = nil
local ghostTagSizeKey = ""

function EffectsController.setWorldTagsHidden(hidden: boolean)
	worldTagsHidden = hidden
	local function applyTags(root: Instance?)
		if root == nil then
			return
		end
		for _, desc in root:GetDescendants() do
			if desc:IsA("BillboardGui") then
				desc.Enabled = not hidden
			end
		end
	end
	local courses = Workspace:FindFirstChild("Courses")
	local course = if courses ~= nil
		then courses:FindFirstChild("Course_" .. tostring(activeCourseIndex))
		else nil
	applyTags(course)
	applyTags(ghostModel)
end

function EffectsController.isWorldTagsHidden(): boolean
	return worldTagsHidden
end

local colorblindSafeMode = false

-- FP5 item 308: COLORBLIND-SAFE palette (Settings accessibility page).
-- Recolors live pickup bodies + beacons by PickupKind; shapes/icons differ.
function EffectsController.setColorblindSafeMode(enabled: boolean)
	colorblindSafeMode = enabled == true
end

function EffectsController.getColorblindSafeMode(): boolean
	return colorblindSafeMode
end

function EffectsController.setLowGraphicsMode(low: boolean)
	lowGraphicsMode = low
	local scales = MobilePerf.lowGraphicsLighting(low)
	Lighting.EnvironmentDiffuseScale = scales.environmentDiffuseScale
	Lighting.EnvironmentSpecularScale = scales.environmentSpecularScale
end

function EffectsController.clearGhost()
	ghostWaypoints = nil
	ghostTag = nil
	ghostTagSizeKey = ""
	if ghostModel ~= nil then
		ghostModel:Destroy()
		ghostModel = nil
	end
end

function EffectsController.startGoldenGhost(
	courseIndex: number,
	waypoints: { { t: number, x: number, y: number, z: number } }?
)
	EffectsController.clearGhost()
	if waypoints == nil or #waypoints < 2 then
		return
	end
	activeCourseIndex = courseIndex
	ghostWaypoints = waypoints
	ghostStartClock = os.clock()

	-- FP4 row 221: sleek translucent golden hologram rocket (wireframe
	-- ribs + dotted gold trail) so racing the #1 ghost reads instantly.
	local ghost = Instance.new("Model")
	ghost.Name = "CotDGoldenGhost"
	ghost.Parent = Workspace
	local function ghostPart(
		name: string,
		size: Vector3,
		cf: CFrame,
		transparency: number,
		shape: Enum.PartType?
	): Part
		local gp = Instance.new("Part")
		gp.Name = name
		gp.Anchored = true
		gp.CanCollide = false
		gp.CanQuery = false
		gp.CanTouch = false
		gp.CastShadow = false
		gp.Size = size
		gp.Color = Color3.fromRGB(252, 212, 44)
		gp.Material = Enum.Material.Neon
		gp.Transparency = transparency
		gp.CFrame = cf
		if shape ~= nil then
			gp.Shape = shape
		end
		gp.Parent = ghost
		return gp
	end
	local fusePart = ghostPart(
		"GhostFuselage",
		Vector3.new(6.4, 2.0, 2.0),
		CFrame.Angles(0, math.rad(90), 0),
		0.62,
		Enum.PartType.Cylinder
	)
	ghost.PrimaryPart = fusePart
	ghostPart(
		"GhostNose",
		Vector3.new(1.8, 1.4, 1.4),
		CFrame.new(0, 0, -3.9) * CFrame.Angles(0, math.rad(90), 0),
		0.5,
		Enum.PartType.Cylinder
	)
	for _, side in { -1, 1 } do
		ghostPart(
			if side > 0 then "GhostWingR" else "GhostWingL",
			Vector3.new(4.6, 0.16, 1.8),
			CFrame.new(side * 2.1, 0, 2.2),
			0.68
		)
	end
	for ri, ribZ in { -2.0, 0.2, 2.4 } do
		ghostPart(
			"GhostRib_" .. tostring(ri),
			Vector3.new(0.22, 2.7, 2.7),
			CFrame.new(0, 0, ribZ) * CFrame.Angles(0, math.rad(90), 0),
			0.3,
			Enum.PartType.Cylinder
		)
	end
	-- Dotted golden ribbon: discrete glowing dots streaming behind.
	local dotHost = ghostPart("GhostDotHost", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 0, 3.2), 1)
	local dotEmitter = Instance.new("ParticleEmitter")
	dotEmitter.Name = "GhostDottedTrail"
	dotEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 225, 110))
	dotEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	dotEmitter.Size = NumberSequence.new(0.55)
	dotEmitter.Lifetime = NumberRange.new(0.4, 0.55)
	dotEmitter.Rate = 22
	dotEmitter.Speed = NumberRange.new(4, 7)
	dotEmitter.SpreadAngle = Vector2.new(10, 10)
	dotEmitter.EmissionDirection = Enum.NormalId.Back
	dotEmitter.LightEmission = 0.8
	dotEmitter.Parent = dotHost

	-- FP4 row 220: tag is 60% smaller than the old 140x30 slab and sits
	-- cleanly above the ghost; the render loop hides it within 25 studs.
	local bb = Instance.new("BillboardGui")
	local tag0 = FlightFeel.ghostTagState(999)
	bb.Size = UDim2.fromOffset(math.floor(tag0.widthPx + 0.5), math.floor(tag0.heightPx + 0.5))
	bb.StudsOffset = Vector3.new(0, tag0.offsetY, 0)
	bb.MaxDistance = 320
	bb.Parent = fusePart
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = "#1 GHOST"
	lbl.TextColor3 = Color3.fromRGB(255, 236, 128)
	lbl.TextStrokeTransparency = 0.2
	lbl.TextScaled = true
	lbl.Parent = bb
	ghostTag = bb
end

-- FP4 row 251: endless distant horizon silhouettes (mountain ridges in
-- the country, city skyline slabs downtown) trailing the rocket so the
-- canyon never ends in flat cyan. Client-only decor, zero physics.
local horizonL: Part? = nil
local horizonR: Part? = nil
local horizonFar: Part? = nil
local horizonHeight = 34
local horizonColor = Color3.fromRGB(96, 140, 110)

local function rgb3(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function ensureHorizonParts()
	if horizonL ~= nil then
		return
	end
	local function ridge(name: string, transp: number): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Color = horizonColor
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = transp
		part.Parent = Workspace
		return part
	end
	horizonL = ridge("HorizonRidgeL", 0.18)
	horizonR = ridge("HorizonRidgeR", 0.18)
	horizonFar = ridge("HorizonFar", 0.3)
end

local function makeFxHost(worldPos: Vector3, lifetime: number): Part
	local p = Instance.new("Part")
	p.Name = "ClientVfxHost"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(worldPos)
	p.Parent = Workspace
	Debris:AddItem(p, lifetime)
	return p
end

-- World-space floating damage/Rubble & pickup popups capped & offset from dead-center (Row 41)
function EffectsController.spawnPopup(
	worldPos: Vector3,
	text: string,
	color: Color3,
	scaleMult: number?
)
	if activePopupCount >= MAX_CONCURRENT_POPUPS then
		return
	end
	activePopupCount += 1
	popupSlotIndex = (popupSlotIndex % 4) + 1
	local s = scaleMult or 1.0
	-- Row 108: offset toward canyon centre (never the rocket / screen edge),
	-- core hits render larger, clamped inside the popup lane.
	local centerW = LaneLayout.toWorld(activeCourseIndex, { 0, 0, 0 })
	local localX = worldPos.X - centerW[1]
	local isCorePop = s >= 1.3
	local off = UiLayout.popupOffset(popupSlotIndex, localX, isCorePop)
	s = s * off.scale
	local endLocalX = off.x + off.x * 0.08
	local startPos = Vector3.new(centerW[1] + off.x, worldPos.Y + off.y, worldPos.Z)
	local midPos = Vector3.new(
		centerW[1] + (off.x + endLocalX) * 0.5,
		worldPos.Y + off.y + 3.6 + UiLayout.popupArcLift(0.5),
		worldPos.Z
	)
	local endPos = Vector3.new(centerW[1] + endLocalX, worldPos.Y + off.y + 7.2, worldPos.Z)
	local host = makeFxHost(startPos, 0.95)
	task.delay(0.95, function()
		activePopupCount = math.max(0, activePopupCount - 1)
	end)

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(math.floor(156 * s), math.floor(42 * s))
	bb.AlwaysOnTop = true
	bb.Parent = host

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeColor3 = Color3.fromRGB(10, 14, 24)
	lbl.TextStrokeTransparency = 0.10
	lbl.TextScaled = true
	lbl.Parent = bb

	-- Upward arc: rise to the arc peak, then settle (never dead-center).
	createTween(
		host,
		TweenInfo.new(0.41, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.new(midPos) }
	):Play()
	task.delay(0.41, function()
		if host.Parent ~= nil then
			createTween(
				host,
				TweenInfo.new(0.41, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = CFrame.new(endPos) }
			):Play()
		end
	end)
	createTween(
		lbl,
		TweenInfo.new(0.82, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()
end

-- Visible pickup absorption arc: 3 curving energy orbs flying into rocket (v2.3 Row 169)
function EffectsController.spawnRefillBurst(
	fromWorldPos: Vector3,
	toWorldPos: Vector3,
	kind: string
)
	local orbColor = if kind == "fuel"
		then Color3.fromRGB(52, 232, 112)
		elseif kind == "shield" then Color3.fromRGB(36, 198, 255)
		else Color3.fromRGB(252, 212, 44)
	local orbCount = if lowGraphicsMode then 2 else 3
	for i = 1, orbCount do
		task.delay((i - 1) * 0.045, function()
			local spread = Vector3.new((i - 2) * 2.2, (i % 2) * 1.6, 0)
			local orb = Instance.new("Part")
			orb.Name = "RefillBurstOrb"
			orb.Anchored = true
			orb.CanCollide = false
			orb.CanQuery = false
			orb.CanTouch = false
			orb.CastShadow = false
			orb.Shape = Enum.PartType.Ball
			orb.Material = Enum.Material.Neon
			orb.Color = orbColor
			orb.Size = Vector3.new(1.8, 1.8, 1.8)
			orb.CFrame = CFrame.new(fromWorldPos + spread)
			orb.Parent = Workspace
			Debris:AddItem(orb, 0.34)
			-- Row 293: 0.2s curved pull (arc midpoint) into the rocket tail.
			local midPos = fromWorldPos:Lerp(toWorldPos, 0.5) + Vector3.new(0, 4, 0)
			createTween(
				orb,
				TweenInfo.new(
					PickupJuice.MAGNET_PULL_SECONDS * 0.5,
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.Out
				),
				{ CFrame = CFrame.new(midPos) }
			):Play()
			task.delay(PickupJuice.MAGNET_PULL_SECONDS * 0.5, function()
				if orb.Parent ~= nil then
					createTween(
						orb,
						TweenInfo.new(
							PickupJuice.MAGNET_PULL_SECONDS * 0.5,
							Enum.EasingStyle.Quad,
							Enum.EasingDirection.In
						),
						{
							CFrame = CFrame.new(toWorldPos),
							Size = Vector3.new(0.35, 0.35, 0.35),
							Transparency = 0.65,
						}
					):Play()
				end
			end)
		end)
	end
end

-- Lightweight recycled scorch/crater mark on road beneath explosions/cores (v2.3 Row 172)
local function spawnRoadScorch(worldPos: Vector3)
	if lowGraphicsMode then
		return
	end
	local scorch: Part
	if #scorchPool >= MAX_SCORCH_DECALS then
		scorch = table.remove(scorchPool, 1) :: Part
	else
		scorch = Instance.new("Part")
		scorch.Name = "RoadScorchMark"
		scorch.Anchored = true
		scorch.CanCollide = false
		scorch.CanQuery = false
		scorch.CanTouch = false
		scorch.CastShadow = false
		scorch.Shape = Enum.PartType.Cylinder
		scorch.Material = Enum.Material.SmoothPlastic
		scorch.Color = Color3.fromRGB(24, 24, 28)
		scorch.Transparency = 0.38
		scorch.Size = Vector3.new(0.14, 11, 11)
		scorch.Parent = Workspace
	end
	scorch.CFrame = CFrame.new(worldPos.X, 0.22, worldPos.Z) * CFrame.Angles(0, 0, math.rad(90))
	table.insert(scorchPool, scorch)
end

-- Singleton comic starburst callout (v2.3 Row 10/152: max 1 active, zero clipping/stacking, 0.4s pop-and-fade)
local function spawnComicStarburst(
	worldPos: Vector3,
	labelText: string,
	bgColor: Color3,
	textColor: Color3
)
	local now = os.clock()
	-- FP4 row 197: an equipped Shatter FX pack recolors the burst (the
	-- event word itself stays honest: BOOM!/KABOOM!/CRUNCH! per impact).
	if equippedShatterFxId ~= "" then
		local fxVis = CosmeticShop.shatterVisual(equippedShatterFxId)
		bgColor = Color3.fromRGB(fxVis.bgRgb[1], fxVis.bgRgb[2], fxVis.bgRgb[3])
		textColor = Color3.fromRGB(fxVis.textRgb[1], fxVis.textRgb[2], fxVis.textRgb[3])
	end
	if (now - lastStarburstAt) < 0.16 then
		return
	end
	lastStarburstAt = now
	if activeStarburstHost ~= nil then
		activeStarburstHost:Destroy()
		activeStarburstHost = nil
	end
	local safeY = math.clamp(worldPos.Y + 2.5 + UiLayout.COMIC_POPUP_OFFSET_Y * 0.4, 8, 56)
	-- Row 100: render above flying panels (AlwaysOnTop), nudged toward centre.
	local burstCenterW = LaneLayout.toWorld(activeCourseIndex, { 0, 0, 0 })
	local burstLocalX = worldPos.X - burstCenterW[1]
	local burstX = burstCenterW[1]
		+ math.clamp(
			burstLocalX + UiLayout.comicPopupOffsetX(burstLocalX),
			-UiLayout.POPUP_LANE_HALF_WIDTH,
			UiLayout.POPUP_LANE_HALF_WIDTH
		)
	local host = makeFxHost(Vector3.new(burstX, safeY, worldPos.Z), PickupJuice.STARBURST_SECONDS) -- row 285: 0.4s pop-fade
	activeStarburstHost = host
	task.delay(PickupJuice.STARBURST_SECONDS, function()
		if activeStarburstHost == host then
			activeStarburstHost = nil
		end
	end)

	local bb = Instance.new("BillboardGui")
	bb.Name = "ComicStarburst"
	bb.Size = UDim2.fromOffset(180, 62)
	bb.AlwaysOnTop = UiLayout.COMIC_POPUP_ALWAYS_ON_TOP -- row 100: BillboardGui has no DisplayOrder; AlwaysOnTop is the high-priority layer
	bb.MaxDistance = 260
	bb.Parent = host

	-- Row 285: comic starburst spikes behind the word plate (vector
	-- starburst, capped to 1 active burst at a time by the singleton host).
	for spike = 1, 8 do
		local spikeFrame = Instance.new("Frame")
		spikeFrame.Name = "StarburstSpike"
		spikeFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		spikeFrame.Position = UDim2.fromScale(0.5, 0.5)
		spikeFrame.Size = UDim2.fromOffset(14, 84)
		spikeFrame.Rotation = (spike - 1) * 45
		spikeFrame.BackgroundColor3 = bgColor
		spikeFrame.BorderSizePixel = 0
		spikeFrame.ZIndex = 1
		spikeFrame.Parent = bb
	end

	local burstBg = Instance.new("Frame")
	burstBg.Size = UDim2.fromScale(0.92, 0.84)
	burstBg.AnchorPoint = Vector2.new(0.5, 0.5)
	burstBg.Position = UDim2.fromScale(0.5, 0.5)
	burstBg.BackgroundColor3 = bgColor
	burstBg.Rotation = -4
	burstBg.BorderSizePixel = 0
	burstBg.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = burstBg
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(16, 18, 28)
	stroke.Thickness = 3
	stroke.Parent = burstBg

	local burstScale = Instance.new("UIScale")
	burstScale.Scale = 0.55
	burstScale.Parent = burstBg
	createTween(
		burstScale,
		TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1.05 }
	):Play()

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -12, 1, -8)
	lbl.Position = UDim2.fromOffset(6, 4)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.LuckiestGuy
	lbl.Text = labelText
	lbl.TextColor3 = textColor
	lbl.TextStrokeColor3 = Color3.fromRGB(14, 16, 26)
	lbl.TextStrokeTransparency = 0.05
	lbl.TextScaled = true
	lbl.Parent = burstBg
	local burstConstraint = Instance.new("UITextSizeConstraint")
	burstConstraint.MaxTextSize = 22 -- row 285: words never clip the burst
	burstConstraint.MinTextSize = 10
	burstConstraint.Parent = lbl

	task.delay(PickupJuice.STARBURST_SECONDS - 0.16, function()
		if burstBg.Parent ~= nil then
			createTween(
				burstBg,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ BackgroundTransparency = 1 }
			):Play()
			createTween(
				lbl,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ TextTransparency = 1, TextStrokeTransparency = 1 }
			):Play()
		end
	end)
end

-- Celebratory starburst confetti when crossing major distance milestones (v2.3 Row 174)
function EffectsController.checkDistanceMilestoneCelebration(
	distance: number,
	rocketWorldPos: Vector3
): string?
	local crossedText: string? = nil
	for _, m in MILESTONE_DISTANCES do
		if distance >= m and not celebratedMilestones[m] then
			celebratedMilestones[m] = true
			local host = makeFxHost(rocketWorldPos + Vector3.new(0, 4, -18), 1.6)
			local pe = Instance.new("ParticleEmitter")
			pe.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 212, 44)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(56, 212, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(34, 214, 112)),
			})
			pe.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1.1),
				NumberSequenceKeypoint.new(1, 0.2),
			})
			pe.Lifetime = NumberRange.new(0.8, 1.4)
			pe.Speed = NumberRange.new(20, 42)
			pe.SpreadAngle = Vector2.new(180, 180)
			pe.LightEmission = 0.7
			pe.Enabled = false
			pe.Parent = host
			pe:Emit(PickupJuice.particleCount(40, lowGraphicsMode)) -- row 305 halved on LOW
			local milestoneText = string.format("★ %dm MILESTONE!", m)
			crossedText = milestoneText
			spawnComicStarburst(
				rocketWorldPos + Vector3.new(0, 5, -14),
				milestoneText,
				Color3.fromRGB(56, 189, 248),
				Color3.fromRGB(255, 255, 255)
			)
		end
	end
	return crossedText
end

-- Distinct shatter VFX per material + explosive fireball/smoke ring (#18, #94)
function EffectsController.spawnImpactVfx(
	localPos: { number },
	materialId: string,
	isExplosive: boolean,
	isCore: boolean,
	isRicochet: boolean,
	rubbleGain: number,
	chainMult: number
)
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	local host = makeFxHost(pos, 1.5)

	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = host

	-- Row 305: LOW DEBRIS halves every emit count via PickupJuice.particleCount.
	if isExplosive then
		-- Toned-down fireball + crisp radial shockwave (no nose-front white-out, Row 39 & 44)
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 210, 108)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(242, 104, 22)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(64, 66, 74)),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 2.2),
			NumberSequenceKeypoint.new(1, 5.2),
		})
		pe.Lifetime = NumberRange.new(0.35, 0.7)
		pe.Speed = NumberRange.new(22, 46)
		pe.LightEmission = 0.42
		pe:Emit(PickupJuice.particleCount(28, lowGraphicsMode))

		local ring = Instance.new("Part")
		ring.Name = "ShockwaveRing"
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		ring.Shape = Enum.PartType.Ball
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 140, 36)
		ring.Transparency = 0.55
		ring.Size = Vector3.new(3, 3, 3)
		ring.CFrame = CFrame.new(pos)
		ring.Parent = Workspace
		Debris:AddItem(ring, 0.42)
		createTween(
			ring,
			TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(30, 30, 30), Transparency = 1 }
		):Play()
	elseif isRicochet then
		-- Spark shower on shallow stone/steel graze (#15)
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 224, 96))
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		pe.Lifetime = NumberRange.new(0.25, 0.5)
		pe.Speed = NumberRange.new(26, 48)
		pe.LightEmission = 1
		pe:Emit(PickupJuice.particleCount(28, lowGraphicsMode))
	else
		-- Row 289: differentiated shatter per material from the Juice table:
		-- glass = sparkling cyan shards, wood = spinning splinters,
		-- stone = gray rubble chunks + dust, steel = bright orange sparks.
		local vfx = PickupJuice.materialVfx(materialId)
		pe.Color =
			ColorSequence.new(Color3.fromRGB(vfx.colorRgb[1], vfx.colorRgb[2], vfx.colorRgb[3]))
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, vfx.sizeStart),
			NumberSequenceKeypoint.new(1, vfx.sizeEnd),
		})
		pe.Lifetime = NumberRange.new(vfx.lifetimeMin, vfx.lifetimeMax)
		pe.Speed = NumberRange.new(vfx.speedMin, vfx.speedMax)
		pe.LightEmission = if materialId == "glass" or materialId == "steel" then 0.9 else 0.35
		pe:Emit(PickupJuice.particleCount(vfx.count, lowGraphicsMode))
		if materialId == "stone" then
			-- Stone adds a slow gray dust puff cloud behind the rubble chunks.
			local dust = Instance.new("ParticleEmitter")
			dust.Color = ColorSequence.new(Color3.fromRGB(178, 182, 190))
			dust.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.45),
				NumberSequenceKeypoint.new(1, 1.0),
			})
			dust.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 2.2),
				NumberSequenceKeypoint.new(1, 4.6),
			})
			dust.Lifetime = NumberRange.new(0.5, 0.95)
			dust.Speed = NumberRange.new(6, 14)
			dust.SpreadAngle = Vector2.new(180, 180)
			dust.Enabled = false
			dust.Parent = host
			dust:Emit(PickupJuice.particleCount(12, lowGraphicsMode))
		end
	end

	-- Row 290: Landmark Core detonations get the same punchy radial
	-- fireball ring as propane (the material emitter above still fires).
	if isCore and not isExplosive and equippedWreckStyleId ~= "" then
		-- FP5 item 177: an equipped Wreck Style plays on Core smashes too.
		EffectsController.spawnWreckStyle(localPos)
	elseif isCore and not isExplosive then
		local coreRing = Instance.new("Part")
		coreRing.Name = "ShockwaveRing"
		coreRing.Anchored = true
		coreRing.CanCollide = false
		coreRing.CanQuery = false
		coreRing.CanTouch = false
		coreRing.CastShadow = false
		coreRing.Shape = Enum.PartType.Ball
		coreRing.Material = Enum.Material.Neon
		coreRing.Color = Color3.fromRGB(255, 180, 60)
		coreRing.Transparency = 0.55
		coreRing.Size = Vector3.new(3, 3, 3)
		coreRing.CFrame = CFrame.new(pos)
		coreRing.Parent = Workspace
		Debris:AddItem(coreRing, PickupJuice.DETONATION_RING_SECONDS + 0.05)
		createTween(
			coreRing,
			TweenInfo.new(
				PickupJuice.DETONATION_RING_SECONDS,
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.Out
			),
			{
				Size = Vector3.new(
					PickupJuice.DETONATION_RING_MAX_SIZE,
					PickupJuice.DETONATION_RING_MAX_SIZE,
					PickupJuice.DETONATION_RING_MAX_SIZE
				),
				Transparency = 1,
			}
		):Play()
	end

	-- Floating world-space comic-book starburst Shatter FX & Rubble popups (v2.3 Row 10/152)
	if isCore then
		spawnRoadScorch(pos)
		spawnComicStarburst(
			pos,
			"KABOOM! " .. CurrencyFormat.formatRubbleDelta(rubbleGain),
			Color3.fromRGB(252, 200, 32),
			Color3.fromRGB(255, 255, 255)
		)
	elseif isExplosive then
		spawnRoadScorch(pos)
		spawnComicStarburst(
			pos,
			"BOOM! " .. CurrencyFormat.formatRubbleDelta(rubbleGain),
			Color3.fromRGB(246, 98, 24),
			Color3.fromRGB(255, 248, 210)
		)
	elseif isRicochet then
		spawnComicStarburst(
			pos,
			-- FP5 item 196: steel rings POW!, stone/wood crunch.
			if materialId == "steel" then "POW!" else "CRUNCH!",
			Color3.fromRGB(246, 178, 34),
			Color3.fromRGB(255, 255, 255)
		)
	elseif rubbleGain > 0 then
		-- Pool/merge rapid simultaneous panel hits into one punchy cumulative popup (v2.3 Row 153/154)
		pendingRubbleSum += rubbleGain
		pendingRubblePos = pos
		pendingRubbleChain = math.max(pendingRubbleChain, chainMult)
		pendingRubbleMat = materialId
		if not pendingRubbleFlushScheduled then
			pendingRubbleFlushScheduled = true
			task.delay(PickupJuice.POPUP_MERGE_WINDOW_SECONDS, function()
				pendingRubbleFlushScheduled = false
				local sum = pendingRubbleSum
				local pPos = pendingRubblePos
				local cMult = pendingRubbleChain
				local mId = pendingRubbleMat
				pendingRubbleSum = 0
				pendingRubblePos = nil
				pendingRubbleChain = 1
				if sum > 0 and pPos ~= nil then
					local label = PickupJuice.mergedPopupText(sum, cMult) -- row 287
					local col = if mId == "glass"
						then Color3.fromRGB(235, 248, 255)
						elseif mId == "wood" or mId == "stone" then Color3.fromRGB(
							255,
							198,
							108
						)
						else Color3.fromRGB(255, 232, 118)
					local sz = if mId == "glass" then 0.85 else 1.08
					EffectsController.spawnPopup(pPos, label, col, sz)
				end
			end)
		end
	end
end

function EffectsController.spawnWallSpark(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local host = makeFxHost(Vector3.new(w[1], w[2], w[3]), 0.6)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 210, 80))
	pe.Size = NumberSequence.new(0.4)
	pe.Lifetime = NumberRange.new(0.2, 0.4)
	pe.Speed = NumberRange.new(18, 32)
	pe.SpreadAngle = Vector2.new(90, 90)
	pe.LightEmission = 1
	pe.Enabled = false
	pe.Parent = host
	pe:Emit(18)
end

function EffectsController.spawnUpdraftWhoosh(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	EffectsController.spawnPopup(
		Vector3.new(w[1], w[2], w[3]),
		"UPDRAFT LIFT!",
		Color3.fromRGB(125, 245, 255),
		1.1
	)
end

function EffectsController.spawnPickupPopup(localPos: { number }, kind: string, applied: number)
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	if kind == "fuel" then
		EffectsController.spawnPopup(
			pos,
			string.format("+%d%% FUEL", math.max(5, math.floor(applied + 0.5))),
			Color3.fromRGB(74, 222, 128),
			1.15
		)
	elseif kind == "shield" then
		EffectsController.spawnPopup(
			pos,
			string.format("+%d%% HULL", math.max(5, math.floor(applied + 0.5))),
			Color3.fromRGB(56, 189, 248),
			1.15
		)
	else
		EffectsController.spawnPopup(
			pos,
			CurrencyFormat.formatRubbleDelta(applied),
			Color3.fromRGB(250, 204, 21),
			1.15
		)
	end
end

-- FP4 rows 252/254: smoothly shift sun/time, ambient, fog and atmosphere
-- per theme stretch (and to sunset in the deepest band) from Landscape.
function EffectsController.setThemeLighting(themeId: string, distance: number?)
	local themeCfg = Landscape.lightingForDistance(themeId, distance or 0)
	-- FP5 item 85: while flying, the distance-band visual escalation
	-- (bright morning to twilight neon city) drives the light; the
	-- per-theme table stays the fallback keyed from hub/reset calls.
	local dist = distance or 0
	local visualBand = Landscape.visualBandForDistance(dist)
	local cfg = if dist > 0 then visualBand else themeCfg
	local key = themeId .. "|" .. visualBand.id .. "|" .. tostring(cfg.clockTime)
	if key == currentLightingKey then
		return
	end
	currentLightingKey = key
	if themeId == "suburbia" then
		horizonHeight = 34
		horizonColor = Color3.fromRGB(96, 140, 110)
	elseif themeId == "construction" then
		horizonHeight = 30
		horizonColor = Color3.fromRGB(150, 132, 104)
	else
		horizonHeight = 66
		horizonColor = Color3.fromRGB(72, 86, 106)
	end
	if horizonL ~= nil then
		horizonL.Color = horizonColor
	end
	if horizonR ~= nil then
		horizonR.Color = horizonColor
	end
	if horizonFar ~= nil then
		horizonFar.Color = horizonColor
	end
	createTween(Lighting, TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		ClockTime = cfg.clockTime,
		Ambient = rgb3(cfg.ambientRgb),
		OutdoorAmbient = rgb3(cfg.outdoorRgb),
		FogStart = cfg.fogStart,
		FogEnd = cfg.fogEnd,
	}):Play()
	local atm = Lighting:FindFirstChild("CanyonAtmosphere")
	if atm ~= nil and atm:IsA("Atmosphere") then
		createTween(atm, TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Color = rgb3(cfg.atmosphereRgb),
			Decay = rgb3(cfg.atmosphereDecayRgb),
			Glare = cfg.glare,
			Haze = cfg.haze,
		}):Play()
	end
end

-- FP4 row 197: set by ClientBootstrap from the run-start payload.
function EffectsController.setEquippedShatterFX(fxId: string)
	equippedShatterFxId = fxId
end

-- FP5 item 177: set by ClientBootstrap from the run-start payload.
function EffectsController.setEquippedWreckStyle(styleId: string)
	equippedWreckStyleId = styleId
end

-- FP5 item 177: Custom Explosion / Wreck Style burst at a course-local
-- position (rocket crash or Core smash). Pixel Shatter crackles cyan
-- squares, Golden Fireworks pops three gold bursts, Plasma Implosion
-- sucks its ring inward, Comic Confetti rains color, Toxic Smoke puffs
-- slow green clouds. The default (no cosmetic) is the classic fireball.
function EffectsController.spawnWreckStyle(localPos: { number })
	local vis = CosmeticShop.wreckVisual(equippedWreckStyleId)
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	local ringCol = Color3.fromRGB(vis.ringRgb[1], vis.ringRgb[2], vis.ringRgb[3])
	local function burstAt(burstPos: Vector3, count: number)
		local host = makeFxHost(burstPos, 1.1)
		local pe = Instance.new("ParticleEmitter")
		local keys: { ColorSequenceKeypoint } = {}
		local n = #vis.colorsRgb
		for i, rgb in vis.colorsRgb do
			table.insert(
				keys,
				ColorSequenceKeypoint.new(
					if n > 1 then (i - 1) / (n - 1) else 0,
					Color3.fromRGB(rgb[1], rgb[2], rgb[3])
				)
			)
		end
		pe.Color = ColorSequence.new(keys)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.1),
			NumberSequenceKeypoint.new(1, 0.25),
		})
		pe.Lifetime = NumberRange.new(0.4, 0.9)
		pe.Speed = NumberRange.new(vis.speedMin, vis.speedMax)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 0.7
		pe.Enabled = false
		pe.Parent = host
		pe:Emit(PickupJuice.particleCount(count, lowGraphicsMode))
	end
	burstAt(pos, vis.particleCount)
	if vis.ringMode == "fireworks" then
		for burstIdx = 1, 2 do
			local offset = Vector3.new((burstIdx - 1) * 6 - 3, 3 + burstIdx * 2, 0)
			task.delay(burstIdx * 0.16, function()
				burstAt(pos + offset, math.floor(vis.particleCount * 0.5))
			end)
		end
	end
	local ring = Instance.new("Part")
	ring.Name = "WreckStyleRing"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Shape = Enum.PartType.Ball
	ring.Material = Enum.Material.Neon
	ring.Color = ringCol
	ring.Transparency = 0.5
	ring.CFrame = CFrame.new(pos)
	ring.Parent = Workspace
	Debris:AddItem(ring, 0.5)
	if vis.ringMode == "implode" then
		ring.Size = Vector3.new(26, 26, 26)
		createTween(
			ring,
			TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Size = Vector3.new(2, 2, 2), Transparency = 1 }
		):Play()
	else
		ring.Size = Vector3.new(3, 3, 3)
		createTween(
			ring,
			TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(30, 30, 30), Transparency = 1 }
		):Play()
	end
	spawnComicStarburst(
		pos + Vector3.new(0, 3, 0),
		vis.word,
		ringCol,
		Color3.fromRGB(255, 255, 255)
	)
end

-- FP5 item 197: Cosmetic Gift Wrap — a supply crate parachutes into the
-- hub in front of the recipient; tap (ClickDetector) to pop it open.
function EffectsController.spawnGiftWrapCrate(worldPos: Vector3, itemName: string)
	local spec = CosmeticShop.giftWrapSpec()
	local crate = Instance.new("Part")
	crate.Name = "GiftWrapCrate"
	crate.Anchored = true
	crate.CanCollide = false
	crate.CanQuery = true
	crate.CastShadow = false
	crate.Size = Vector3.new(spec.crateSizeStuds, spec.crateSizeStuds, spec.crateSizeStuds)
	crate.Color = Color3.fromRGB(150, 96, 52)
	crate.Material = Enum.Material.WoodPlanks
	crate.CFrame = CFrame.new(worldPos)
	crate.Parent = Workspace
	Debris:AddItem(crate, 14)
	local ribbon = Instance.new("Part")
	ribbon.Name = "GiftWrapRibbon"
	ribbon.Anchored = true
	ribbon.CanCollide = false
	ribbon.CanQuery = false
	ribbon.Size = Vector3.new(spec.crateSizeStuds + 0.3, spec.crateSizeStuds + 0.3, 0.7)
	ribbon.Color = Color3.fromRGB(252, 212, 44)
	ribbon.Material = Enum.Material.Neon
	ribbon.CFrame = crate.CFrame
	ribbon.Parent = Workspace
	Debris:AddItem(ribbon, 14)
	local bb = Instance.new("BillboardGui")
	bb.Name = "GiftWrapLabel"
	bb.Size = UDim2.fromOffset(220, 40)
	bb.StudsOffset = Vector3.new(0, 3.4, 0)
	bb.MaxDistance = 120
	bb.Parent = crate
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(18, 24, 40)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = CosmeticShop.giftWrapLabel(itemName)
	lbl.TextColor3 = Color3.fromRGB(252, 212, 44)
	lbl.TextScaled = true
	lbl.Parent = bb
	local lblCorner = Instance.new("UICorner")
	lblCorner.CornerRadius = UDim.new(0, 8)
	lblCorner.Parent = lbl
	local detector = Instance.new("ClickDetector")
	detector.MaxActivationDistance = 60
	detector.Parent = crate
	local opened = false
	detector.MouseClick:Connect(function()
		if opened then
			return
		end
		opened = true
		local burstPos = crate.Position
		crate:Destroy()
		ribbon:Destroy()
		local host = makeFxHost(burstPos, 1.0)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 212, 44)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 105, 180)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		pe.Lifetime = NumberRange.new(0.4, 0.8)
		pe.Speed = NumberRange.new(14, 30)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 0.8
		pe.Enabled = false
		pe.Parent = host
		pe:Emit(40)
		spawnComicStarburst(
			burstPos + Vector3.new(0, 3, 0),
			spec.burstWord,
			Color3.fromRGB(252, 212, 44),
			Color3.fromRGB(255, 255, 255)
		)
	end)
	-- Falling supply-crate descent (crate + ribbon ride together).
	local groundPos = Vector3.new(worldPos.X, math.max(3, worldPos.Y - 16), worldPos.Z)
	createTween(
		crate,
		TweenInfo.new(spec.crateFallSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = CFrame.new(groundPos) }
	):Play()
	task.spawn(function()
		while crate.Parent ~= nil do
			task.wait()
			if ribbon.Parent ~= nil then
				ribbon.CFrame = crate.CFrame
			else
				break
			end
		end
	end)
end

-- FP5 item 158: warm sunset hub lighting restored on return to hub.
function EffectsController.setHubLighting()
	local cfg = HubLayout.HUB_SUNSET_LIGHTING
	local key = "hub|" .. tostring(cfg.clockTime)
	if key == currentLightingKey then
		return
	end
	currentLightingKey = key
	createTween(Lighting, TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		ClockTime = cfg.clockTime,
		Ambient = Color3.fromRGB(cfg.ambientRgb[1], cfg.ambientRgb[2], cfg.ambientRgb[3]),
		OutdoorAmbient = Color3.fromRGB(cfg.outdoorRgb[1], cfg.outdoorRgb[2], cfg.outdoorRgb[3]),
		FogEnd = cfg.fogEnd,
	}):Play()
	local atm = Lighting:FindFirstChild("CanyonAtmosphere")
	if atm ~= nil and atm:IsA("Atmosphere") then
		createTween(atm, TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Glare = cfg.atmosphereGlare,
			Haze = cfg.atmosphereHaze,
		}):Play()
	end
end

function EffectsController.onRunStarted(courseIndex: number)
	activeCourseIndex = courseIndex
	table.clear(shatteredGates)
	table.clear(celebratedMilestones)
	EffectsController.setThemeLighting("suburbia")
end

-- Animates pickup bobbing/spinning (#69) and holographic Distance Gate shattering (#66)
function EffectsController.init(onGateShatter: (string?) -> ())
	onGateShatterCb = onGateShatter
	RunService.RenderStepped:Connect(function()
		local courses = Workspace:FindFirstChild("Courses")
		if courses == nil then
			return
		end
		local course = courses:FindFirstChild("Course_" .. tostring(activeCourseIndex))
		local activeRun = if course ~= nil then course:FindFirstChild("ActiveRun") else nil
		if activeRun == nil then
			return
		end

		-- Update translucent Golden Ghost rocket on Course of the Day (Row 22)
		if ghostModel ~= nil and ghostWaypoints ~= nil and #ghostWaypoints >= 2 then
			local elapsed = os.clock() - ghostStartClock
			local wp = ghostWaypoints
			local idx = 1
			while idx < #wp and wp[idx + 1].t < elapsed do
				idx += 1
			end
			local p0 = wp[idx]
			local p1 = wp[math.min(#wp, idx + 1)]
			local span = math.max(0.01, p1.t - p0.t)
			local alpha = math.clamp((elapsed - p0.t) / span, 0, 1)
			local lx = p0.x + (p1.x - p0.x) * alpha
			local ly = p0.y + (p1.y - p0.y) * alpha
			local lz = p0.z + (p1.z - p0.z) * alpha
			local wPos = LaneLayout.toWorld(activeCourseIndex, { lx, ly, lz })
			local ghostWorldPos = Vector3.new(wPos[1], wPos[2], wPos[3])
			ghostModel:PivotTo(CFrame.new(ghostWorldPos))
			-- FP4 row 220: hide the tag inside 25 studs of the nose so it
			-- can never block forward aim at the ghost/core ahead.
			if ghostTag ~= nil then
				local distToGhost = 999
				if rocketWorldPosRef ~= nil then
					distToGhost = (ghostWorldPos - rocketWorldPosRef).Magnitude
				end
				local tagState = FlightFeel.ghostTagState(distToGhost)
				ghostTag.Enabled = tagState.visible and not worldTagsHidden
				local sizeKey = tostring(tagState.widthPx) .. "x" .. tostring(tagState.heightPx)
				if ghostTagSizeKey ~= sizeKey then
					ghostTagSizeKey = sizeKey
					ghostTag.Size = UDim2.fromOffset(
						math.floor(tagState.widthPx + 0.5),
						math.floor(tagState.heightPx + 0.5)
					)
					ghostTag.StudsOffset = Vector3.new(0, tagState.offsetY, 0)
				end
			end
		end

		local t = os.clock()
		local cam = Workspace.CurrentCamera
		local camPos = if cam ~= nil then cam.CFrame.Position else nil

		-- Row 251: horizon silhouettes trail the rocket so the far end of
		-- the canyon always closes into mountains/skyline, never void.
		if rocketWorldPosRef ~= nil then
			ensureHorizonParts()
			local centerW = LaneLayout.toWorld(activeCourseIndex, { 0, 0, 0 })
			local centerX = centerW[1]
			local rocketZ = rocketWorldPosRef.Z
			if horizonL ~= nil then
				horizonL.Size = Vector3.new(90, horizonHeight, 760)
				horizonL.CFrame = CFrame.new(centerX - 185, horizonHeight * 0.5 - 4, rocketZ - 320)
				horizonL.Color = horizonColor
			end
			if horizonR ~= nil then
				horizonR.Size = Vector3.new(90, horizonHeight, 760)
				horizonR.CFrame = CFrame.new(centerX + 185, horizonHeight * 0.5 - 4, rocketZ - 320)
				horizonR.Color = horizonColor
			end
			if horizonFar ~= nil then
				horizonFar.Size = Vector3.new(560, horizonHeight * 0.8, 70)
				horizonFar.CFrame = CFrame.new(centerX, horizonHeight * 0.4 - 3, rocketZ - 470)
				horizonFar.Color = horizonColor
			end
		end

		-- Bob & spin 3D pickups + magnet lerp pull (Row 214) + hide CoreBullseye within 25 studs (Row 201)
		-- + horizon fade-in (Row 183) + blinking rooftop beacons (Row 199) + fade exploding debris within 12 studs
		if magnetTetherPart ~= nil and os.clock() >= magnetTetherUntilClock then
			magnetTetherPart.Transparency = 1
		end
		local focusPos = rocketWorldPosRef or camPos
		local bulkParts: { BasePart } = table.create(16)
		local bulkCFs: { CFrame } = table.create(16)
		local function queueBulk(part: BasePart, cf: CFrame)
			table.insert(bulkParts, part)
			table.insert(bulkCFs, cf)
		end
		for _, seg in activeRun:GetChildren() do
			if seg:IsA("Folder") and string.sub(seg.Name, 1, 8) == "Segment_" then
				local ext = seg:FindFirstChild("ExteriorScenery")
				if ext ~= nil then
					for _, ePart in ext:GetChildren() do
						if ePart:IsA("BasePart") then
							-- Row 269: blinking rooftop beacons + slow crane sway.
							if ePart:GetAttribute("BlinkingBeacon") == true then
								ePart.Transparency = Landscape.beaconTransparency(t)
							end
							if ePart:GetAttribute("RotatingCraneBoom") == true then
								local pivotX = ePart:GetAttribute("CranePivotX")
								local pivotZ = ePart:GetAttribute("CranePivotZ")
								local baseX = ePart:GetAttribute("CraneBaseOffsetX")
								local baseZ = ePart:GetAttribute("CraneBaseOffsetZ")
								local phase = ePart.Position.Z * 0.013
								local yaw = Landscape.craneJibYaw(t, phase)
								if
									type(pivotX) == "number"
									and type(pivotZ) == "number"
									and type(baseX) == "number"
									and type(baseZ) == "number"
								then
									-- Row 269: jib sweeps around the mast pivot from its
									-- stored base offset, so it never detaches or spins up.
									local cosY = math.cos(yaw)
									local sinY = math.sin(yaw)
									local offX = baseX * cosY + baseZ * sinY
									local offZ = -baseX * sinY + baseZ * cosY
									queueBulk(
										ePart,
										CFrame.new(pivotX + offX, ePart.Position.Y, pivotZ + offZ)
											* CFrame.Angles(0, yaw, 0)
									)
								else
									queueBulk(
										ePart,
										CFrame.new(ePart.Position) * CFrame.Angles(0, yaw, 0)
									)
								end
							end
							-- Row 253: pooled scenery fog-fades in like structures.
							if focusPos ~= nil then
								local extDist = (ePart.Position - focusPos).Magnitude
								ePart.LocalTransparencyModifier =
									Landscape.horizonFadeTransparency(extDist)
							end
						end
					end
				end
				for _, child in seg:GetChildren() do
					if child:IsA("Model") and child:GetAttribute("PickupVisual") == true then
						local body = child.PrimaryPart
						local baseY = child:GetAttribute("BaseY")
						if body ~= nil then
							local pkAttr = child:GetAttribute("PickupKind")
							if type(pkAttr) == "string" then
								local pal = Ftue.pickupPalette(pkAttr :: string, colorblindSafeMode)
								local palColor = Color3.fromRGB(
									math.floor(pal.mainRgb[1]),
									math.floor(pal.mainRgb[2]),
									math.floor(pal.mainRgb[3])
								)
								if body.Color ~= palColor then
									body.Color = palColor
								end
								local beaconPart = child:FindFirstChild("LightPillarBeacon")
								if beaconPart ~= nil and beaconPart:IsA("BasePart") then
									local bp = beaconPart :: BasePart
									if bp.Color ~= palColor then
										bp.Color = palColor
									end
								end
							end
						end
						if body ~= nil and type(baseY) == "number" then
							local pos = body.Position
							local bobY = baseY + PickupJuice.pickupBobOffset(t, pos.Z * 0.1) -- row 277 bob
							local targetPos = Vector3.new(pos.X, bobY, pos.Z)
							-- Smooth visual magnet pull when within magnet radius (v2.3 Row 214)
							if rocketWorldPosRef ~= nil then
								local distToRocket = (targetPos - rocketWorldPosRef).Magnitude
								if
									distToRocket <= rocketMagnetRadiusRef * 1.35
									and distToRocket > 0.5
								then
									targetPos = targetPos:Lerp(rocketWorldPosRef, 0.22)
									if
										ReticleHud.magnetTetherVisible(
											distToRocket,
											rocketMagnetRadiusRef
										)
									then
										local tether = ensureMagnetTether()
										local midPos = (targetPos + rocketWorldPosRef) * 0.5
										tether.Size =
											Vector3.new(0.14, 0.14, math.max(0.5, distToRocket))
										tether.CFrame = CFrame.lookAt(midPos, rocketWorldPosRef)
										tether.Transparency = 0.45
										magnetTetherUntilClock = t
											+ ReticleHud.MAGNET_TETHER_SECONDS
									end
								end
							end
							queueBulk(
								body,
								CFrame.new(targetPos)
									* CFrame.Angles(0, t * PickupJuice.PICKUP_SPIN_RATE, 0)
							)
							-- Rows 124/279: badges hide under modals, fade/shrink on
							-- approach (gone within 18 studs, capped at 250).
							local pickupBB = child:FindFirstChildOfClass("BillboardGui", true)
							if pickupBB ~= nil then
								local badgeDist = 9999
								if rocketWorldPosRef ~= nil then
									badgeDist = (targetPos - rocketWorldPosRef).Magnitude
								end
								pickupBB.Enabled = not worldTagsHidden
									and PickupJuice.badgeVisible(badgeDist)
								local badgePx = PickupJuice.badgeSizePx(badgeDist)
								if math.abs(pickupBB.Size.X.Offset - badgePx) > 0.5 then
									pickupBB.Size = UDim2.fromOffset(badgePx, badgePx)
								end
							end
						end
					elseif child:IsA("Model") and child:GetAttribute("ToyKind") == "updraft" then
						-- Row 283: chevrons rise through the column (animated).
						local chevBB = child:FindFirstChild("UpdraftChevrons", true)
						if chevBB ~= nil and chevBB:IsA("BillboardGui") then
							local baseOff = chevBB:GetAttribute("BaseOffsetY")
							if type(baseOff) == "number" then
								local off = chevBB.StudsOffset
								chevBB.StudsOffset = Vector3.new(
									off.X,
									baseOff + PickupJuice.chevronBobOffset(t),
									off.Z
								)
							end
						end
					elseif child:IsA("Model") and child:GetAttribute("MovingPropKind") ~= nil then
						-- FP5 item 91: deterministic moving props (zero physics).
						local moverKind = child:GetAttribute("MovingPropKind")
						local pivotX = child:GetAttribute("MovingPropPivotX")
						local pivotY = child:GetAttribute("MovingPropPivotY")
						local pivotZ = child:GetAttribute("MovingPropPivotZ")
						local moverRadius = child:GetAttribute("MovingPropRadius")
						local moverPhase = child:GetAttribute("MovingPropPhase")
						local moverSpeed = child:GetAttribute("MovingPropSpeed")
						if
							type(moverKind) == "string"
							and type(pivotX) == "number"
							and type(pivotY) == "number"
							and type(pivotZ) == "number"
							and type(moverRadius) == "number"
							and type(moverPhase) == "number"
							and type(moverSpeed) == "number"
						then
							for _, desc in child:GetChildren() do
								if desc:IsA("BasePart") then
									if moverKind == "wrecking_ball" then
										local swingR = desc:GetAttribute("SwingRadius")
										if type(swingR) == "number" then
											local off = Landscape.movingPropOffset(
												"wrecking_ball",
												t,
												moverPhase,
												swingR,
												moverSpeed
											)
											local swingAngle = Landscape.movingPropSwingAngle(
												t,
												moverPhase,
												moverSpeed
											)
											queueBulk(
												desc,
												CFrame.new(
													pivotX + off[1],
													pivotY + off[2],
													pivotZ + off[3]
												) * CFrame.Angles(0, 0, swingAngle)
											)
										end
									else
										local baseX = desc:GetAttribute("MovingPropBaseX")
										local baseY = desc:GetAttribute("MovingPropBaseY")
										local baseZ = desc:GetAttribute("MovingPropBaseZ")
										if
											type(baseX) == "number"
											and type(baseY) == "number"
											and type(baseZ) == "number"
										then
											local off = Landscape.movingPropOffset(
												"drone",
												t,
												moverPhase,
												moverRadius,
												moverSpeed
											)
											queueBulk(
												desc,
												CFrame.new(
													baseX + off[1],
													baseY + off[2],
													baseZ + off[3]
												)
													* (desc.CFrame - desc.CFrame.Position)
											)
										end
									end
								end
							end
						end
					elseif child:IsA("BasePart") then
						if child:GetAttribute("IsDebris") == true and camPos ~= nil then
							local d = (child.Position - camPos).Magnitude
							child.LocalTransparencyModifier = FlightFeel.debrisLensTransparency(d) -- row 232
						else
							-- Rows 280-282: tanker/depot/propane base rings pulse.
							if child:GetAttribute("PulsingBaseRing") == true then
								child.Transparency = PickupJuice.pulsingRingTransparency(t)
							end
							-- Row 284: bullseye only between 25 and 160 studs.
							local bullseye = child:FindFirstChild("CoreBullseye")
							if
								bullseye ~= nil
								and bullseye:IsA("BillboardGui")
								and focusPos ~= nil
							then
								local distCore = (child.Position - focusPos).Magnitude
								bullseye.Enabled = not worldTagsHidden
									and PickupJuice.coreBullseyeVisible(distCore)
							end
							-- Smooth horizon fade-in for far segments (v2.3 Row 183)
							if focusPos ~= nil then
								local distHoriz = (child.Position - focusPos).Magnitude
								if distHoriz > Landscape.HORIZON_FADE_START_STUDS then
									child.LocalTransparencyModifier =
										Landscape.horizonFadeTransparency(distHoriz)
								elseif child.LocalTransparencyModifier > 0 then
									child.LocalTransparencyModifier = 0
								end
							end
						end
					end
				end
			end
		end
		if #bulkParts > 0 then
			local moved = pcall(function()
				Workspace:BulkMoveTo(bulkParts, bulkCFs)
			end)
			if not moved then
				for idx, part in bulkParts do
					part.CFrame = bulkCFs[idx]
				end
			end
		end
	end)
end

-- Checks if player crossed any holographic Distance Gate and shatters it into pixels (#66)
function EffectsController.checkDistanceGates(distance: number)
	local courses = Workspace:FindFirstChild("Courses")
	if courses == nil then
		return
	end
	local course = courses:FindFirstChild("Course_" .. tostring(activeCourseIndex))
	local activeRun = if course ~= nil then course:FindFirstChild("ActiveRun") else nil
	local gateFolder = if activeRun ~= nil then activeRun:FindFirstChild("DistanceGates") else nil
	if gateFolder == nil then
		return
	end
	for _, gate in gateFolder:GetChildren() do
		if gate:IsA("Model") and not shatteredGates[gate.Name] then
			local gDist = gate:GetAttribute("GateDistance")
			if type(gDist) == "number" and distance >= gDist then
				shatteredGates[gate.Name] = true
				local ribbon = gate.PrimaryPart
				if ribbon ~= nil then
					local host = makeFxHost(ribbon.Position, 1.2)
					local pe = Instance.new("ParticleEmitter")
					pe.Color = ColorSequence.new(ribbon.Color)
					pe.Size = NumberSequence.new(0.8)
					pe.Lifetime = NumberRange.new(0.4, 0.85)
					pe.Speed = NumberRange.new(20, 42)
					pe.SpreadAngle = Vector2.new(120, 120)
					pe.LightEmission = 1
					pe.Enabled = false
					pe.Parent = host
					pe:Emit(PickupJuice.GATE_SHATTER_PARTICLES) -- row 276 pixel shatter
					EffectsController.spawnPopup(
						ribbon.Position - Vector3.new(0, 18, 0),
						"GATE CLEARED!",
						ribbon.Color,
						1.3
					)
				end
				for _, p in gate:GetChildren() do
					if p:IsA("BasePart") then
						createTween(
							p,
							TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
							{ Transparency = 1 }
						):Play()
					end
				end
				if onGateShatterCb ~= nil then
					local lblAttr = gate:GetAttribute("GateLabel")
					onGateShatterCb(if type(lblAttr) == "string" then lblAttr else nil)
				end
			end
		end
	end
end

-- FP4 row 64: a rival smashed this part first -- client shatter burst plus a
-- floating CLAIMED BY tag; the server already opened the hitbox in your run.
-- FP5 item 67: violent spark shower when a low-Warhead rocket rings
-- off a steel girder instead of phasing through.
function EffectsController.spawnSteelSpark(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local host = makeFxHost(Vector3.new(w[1], w[2], w[3]), 0.5)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 180)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 140, 36)),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	pe.Lifetime = NumberRange.new(0.18, 0.42)
	pe.Speed = NumberRange.new(30, 58)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 1
	pe.Enabled = false
	pe.Parent = host
	pe:Emit(PickupJuice.particleCount(42, lowGraphicsMode))
end

-- FP5 item 61: pressurized water-tower burst -- a cool translucent blue
-- splash cloud washing down over the stilts.
function EffectsController.spawnWaterBurst(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	local host = makeFxHost(pos, 0.9)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(125, 211, 252))
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(1, 3.2),
	})
	pe.Lifetime = NumberRange.new(0.5, 0.95)
	pe.Speed = NumberRange.new(12, 30)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 0.4
	pe.Enabled = false
	pe.Parent = host
	pe:Emit(PickupJuice.particleCount(48, lowGraphicsMode))
	spawnComicStarburst(
		pos + Vector3.new(0, 3, 0),
		"SPLASH!",
		Color3.fromRGB(125, 211, 252),
		Color3.fromRGB(255, 255, 255)
	)
end

-- FP5 item 62: bank-vault gold-bar burst spilling out of the steel shell.
function EffectsController.spawnVaultGoldBurst(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	local host = makeFxHost(pos, 0.8)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(252, 212, 44))
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	pe.Lifetime = NumberRange.new(0.4, 0.85)
	pe.Speed = NumberRange.new(14, 34)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 0.9
	pe.Enabled = false
	pe.Parent = host
	pe:Emit(PickupJuice.particleCount(44, lowGraphicsMode))
	spawnComicStarburst(
		pos + Vector3.new(0, 3, 0),
		"GOLD BURST!",
		Color3.fromRGB(252, 212, 44),
		Color3.fromRGB(255, 255, 255)
	)
end

-- FP5 item 66: ignited wood burns with rising flames for ~2 seconds.
function EffectsController.spawnIgnitionFlames(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local host = makeFxHost(Vector3.new(w[1], w[2], w[3]), 2.0)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 60)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(239, 68, 20)),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.6),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	pe.Lifetime = NumberRange.new(0.45, 0.9)
	pe.Speed = NumberRange.new(6, 13)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.Rate = 26
	pe.Enabled = true
	pe.Parent = host
end

-- FP5 item 66: one BURN tick -- a flame puff plus the +15 RBL popup.
function EffectsController.spawnBurnTick(localPos: { number }, rubble: number)
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	EffectsController.spawnIgnitionFlames(localPos)
	EffectsController.spawnPopup(
		pos,
		"BURN +" .. tostring(math.max(0, math.floor(rubble))) .. " RBL",
		Color3.fromRGB(255, 150, 40),
		1.0
	)
end

-- FP5 item 59: expanding propane shockwave ring (the server-side debris
-- push in FieldBuilder carries the physics; this is the readable cue).
function EffectsController.spawnExplosionPush(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	local ring = Instance.new("Part")
	ring.Name = "PropanePushRing"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Shape = Enum.PartType.Ball
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 140, 36)
	ring.Transparency = 0.55
	ring.Size = Vector3.new(3, 3, 3)
	ring.CFrame = CFrame.new(pos)
	ring.Parent = Workspace
	Debris:AddItem(ring, 0.5)
	createTween(
		ring,
		TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(46, 46, 46), Transparency = 1 }
	):Play()
end

-- FP5 item 64: crane slab drop starburst (zero-hull collapse cue).
function EffectsController.spawnCraneDrop(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local pos = Vector3.new(w[1], w[2], w[3])
	spawnComicStarburst(
		pos + Vector3.new(0, 4, 0),
		"SLAB DROP!",
		Color3.fromRGB(250, 204, 21),
		Color3.fromRGB(255, 255, 255)
	)
end

-- FP5 item 130: sprint finish-arch fireworks (expanding neon bursts).
function EffectsController.spawnFinishFireworks(localPos: { number })
	local w = LaneLayout.toWorld(activeCourseIndex, localPos)
	local center = Vector3.new(w[1], w[2] + 14, w[3])
	local burstColors = {
		Color3.fromRGB(252, 211, 77),
		Color3.fromRGB(244, 114, 182),
		Color3.fromRGB(96, 200, 255),
		Color3.fromRGB(74, 222, 128),
		Color3.fromRGB(255, 146, 60),
	}
	for burstIdx = 1, balance.RACES.FINISH_FIREWORK_BURSTS do
		local delaySec = (burstIdx - 1) * 0.18
		task.delay(delaySec, function()
			local burst = Instance.new("Part")
			burst.Name = "FinishFirework"
			burst.Shape = Enum.PartType.Ball
			burst.Size = Vector3.new(2, 2, 2)
			burst.Color = burstColors[burstIdx]
			burst.Material = Enum.Material.Neon
			burst.Anchored = true
			burst.CanCollide = false
			burst.CanQuery = false
			burst.CanTouch = false
			burst.Transparency = 0.2
			burst.CFrame =
				CFrame.new(center + Vector3.new((burstIdx - 3) * 7, (burstIdx % 2) * 5, 0))
			burst.Parent = Workspace
			Debris:AddItem(burst, 0.85)
			createTween(
				burst,
				TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(13, 13, 13), Transparency = 1 }
			):Play()
		end)
	end
end

function EffectsController.spawnRivalClaim(ev: { [string]: any })
	if type(ev.pos) ~= "table" then
		return
	end
	local matId = if type(ev.materialId) == "string" then ev.materialId else "wood"
	EffectsController.spawnImpactVfx(ev.pos, matId, false, ev.isCore == true, false, 0, 1)
	local w = LaneLayout.toWorld(activeCourseIndex, ev.pos)
	local byName = if type(ev.byName) == "string" then ev.byName else "Rival"
	local tag = if ev.isBot == true
		then string.format("CLAIMED BY %s!", byName)
		else string.format("CLAIMED BY @%s!", byName)
	EffectsController.spawnPopup(
		Vector3.new(w[1], w[2] + 4, w[3]),
		tag,
		Color3.fromRGB(250, 204, 21),
		1.15
	)
	-- Item 134: Destroyed Building Ghost Outline in the claimer's team
	-- color, flashing briefly on the wreckage so trailers read the claim.
	local ghostColor = Color3.fromRGB(250, 204, 21)
	if ev.teamId == "red" then
		ghostColor = Color3.fromRGB(232, 46, 62)
	elseif ev.teamId == "blue" then
		ghostColor = Color3.fromRGB(38, 122, 244)
	elseif type(ev.trailColor) == "table" then
		local tc = ev.trailColor
		ghostColor = Color3.fromRGB(
			math.floor(tc[1] or 250),
			math.floor(tc[2] or 204),
			math.floor(tc[3] or 21)
		)
	end
	local ghost = Instance.new("Part")
	ghost.Name = "DestroyedGhostOutline"
	ghost.Size = Vector3.new(10, 10, 1.2)
	ghost.Color = ghostColor
	ghost.Material = Enum.Material.Neon
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CanQuery = false
	ghost.CanTouch = false
	ghost.Transparency = 0.62
	ghost.CFrame = CFrame.new(w[1], w[2], w[3])
	ghost.Parent = Workspace
	Debris:AddItem(ghost, balance.RACES.GHOST_OUTLINE_SECONDS)
	createTween(
		ghost,
		TweenInfo.new(
			balance.RACES.GHOST_OUTLINE_SECONDS,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		),
		{ Transparency = 1 }
	):Play()
end

return EffectsController
