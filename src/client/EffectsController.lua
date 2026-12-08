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

local LaneLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LaneLayout"))

local EffectsController = {}

local activeCourseIndex = 1
local currentTheme = "suburbia"
local shatteredGates: { [string]: boolean } = {}
local onGateShatterCb: (() -> ())? = nil

local THEME_LIGHTING: {
	[string]: { clockTime: number, ambient: Color3, atmColor: Color3 },
} = {
	suburbia = {
		clockTime = 10.0, -- bright morning (#80)
		ambient = Color3.fromRGB(102, 114, 134),
		atmColor = Color3.fromRGB(190, 222, 250),
	},
	main_street = {
		clockTime = 12.5,
		ambient = Color3.fromRGB(112, 116, 128),
		atmColor = Color3.fromRGB(205, 226, 248),
	},
	construction = {
		clockTime = 14.5,
		ambient = Color3.fromRGB(122, 114, 102),
		atmColor = Color3.fromRGB(224, 206, 184),
	},
	downtown = {
		clockTime = 16.5, -- golden afternoon (#80)
		ambient = Color3.fromRGB(128, 108, 96),
		atmColor = Color3.fromRGB(242, 198, 162),
	},
	landmark = {
		clockTime = 17.6, -- warm sunset (#80)
		ambient = Color3.fromRGB(126, 94, 96),
		atmColor = Color3.fromRGB(246, 168, 138),
	},
}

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

-- World-space floating damage/Rubble & pickup popups (#72, #93)
function EffectsController.spawnPopup(
	worldPos: Vector3,
	text: string,
	color: Color3,
	scaleMult: number?
)
	local s = scaleMult or 1.0
	local host = makeFxHost(worldPos + Vector3.new(0, 2.5, 0), 1.05)

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(math.floor(170 * s), math.floor(46 * s))
	bb.AlwaysOnTop = true
	bb.Parent = host

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeColor3 = Color3.fromRGB(10, 14, 24)
	lbl.TextStrokeTransparency = 0.15
	lbl.TextScaled = true
	lbl.Parent = bb

	TweenService:Create(
		host,
		TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.new(worldPos + Vector3.new(0, 9.5, 0)) }
	):Play()
	TweenService:Create(
		lbl,
		TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()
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

	if isExplosive then
		-- Orange fireball + expanding shockwave ring (#18, #94)
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 140)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(249, 115, 22)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 70, 78)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 3.2),
			NumberSequenceKeypoint.new(1, 7.5),
		})
		pe.Lifetime = NumberRange.new(0.45, 0.9)
		pe.Speed = NumberRange.new(24, 52)
		pe.LightEmission = 0.9
		pe:Emit(42)

		local ring = Instance.new("Part")
		ring.Name = "ShockwaveRing"
		ring.Anchored = true
		ring.CanCollide = false
		ring.Shape = Enum.PartType.Ball
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 140, 36)
		ring.Transparency = 0.25
		ring.Size = Vector3.new(3, 3, 3)
		ring.CFrame = CFrame.new(pos)
		ring.Parent = Workspace
		Debris:AddItem(ring, 0.45)
		TweenService:Create(
			ring,
			TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(34, 34, 34), Transparency = 1 }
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
		pe:Emit(28)
	elseif materialId == "glass" then
		-- Sparkling cyan glass shards (#94)
		pe.Color = ColorSequence.new(Color3.fromRGB(165, 243, 252))
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		pe.Lifetime = NumberRange.new(0.35, 0.7)
		pe.Speed = NumberRange.new(18, 38)
		pe.LightEmission = 0.65
		pe:Emit(26)
	elseif materialId == "wood" then
		-- Warm wood splinters (#94)
		pe.Color = ColorSequence.new(Color3.fromRGB(196, 134, 72))
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.1),
			NumberSequenceKeypoint.new(1, 0.3),
		})
		pe.Lifetime = NumberRange.new(0.4, 0.75)
		pe.Speed = NumberRange.new(16, 34)
		pe:Emit(22)
	else
		-- Concrete dust puffs / steel sparks (#94)
		pe.Color = ColorSequence.new(Color3.fromRGB(165, 170, 180))
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.8),
			NumberSequenceKeypoint.new(1, 4.2),
		})
		pe.Lifetime = NumberRange.new(0.45, 0.85)
		pe.Speed = NumberRange.new(12, 26)
		pe:Emit(20)
	end

	-- Floating world-space damage/Rubble popup (#93)
	if isCore then
		EffectsController.spawnPopup(
			pos,
			string.format("CORE SMASH! +%d R", rubbleGain),
			Color3.fromRGB(250, 204, 21),
			1.45
		)
	elseif isExplosive then
		EffectsController.spawnPopup(
			pos,
			string.format("CHAIN BOOM! +%d R", rubbleGain),
			Color3.fromRGB(255, 130, 48),
			1.35
		)
	elseif isRicochet then
		EffectsController.spawnPopup(pos, "RICOCHET!", Color3.fromRGB(255, 224, 120), 1.05)
	elseif rubbleGain > 0 then
		local label = if chainMult > 1
			then string.format("+%d R (%dx)", rubbleGain, chainMult)
			else string.format("+%d R", rubbleGain)
		EffectsController.spawnPopup(pos, label, Color3.fromRGB(255, 245, 210), 1.0)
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

function EffectsController.spawnPickupPopup(
	localPos: { number },
	kind: string,
	applied: number
)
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
			string.format("+%d RUBBLE", math.floor(applied + 0.5)),
			Color3.fromRGB(250, 204, 21),
			1.15
		)
	end
end

-- Smoothly shifts ambient lighting per theme stretch (#80)
function EffectsController.setThemeLighting(themeId: string)
	if themeId == currentTheme then
		return
	end
	local cfg = THEME_LIGHTING[themeId]
	if cfg == nil then
		return
	end
	currentTheme = themeId
	TweenService:Create(
		Lighting,
		TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
		{ ClockTime = cfg.clockTime, Ambient = cfg.ambient }
	):Play()
	local atm = Lighting:FindFirstChild("CanyonAtmosphere")
	if atm ~= nil and atm:IsA("Atmosphere") then
		TweenService:Create(
			atm,
			TweenInfo.new(2.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ Color = cfg.atmColor }
		):Play()
	end
end

function EffectsController.onRunStarted(courseIndex: number)
	activeCourseIndex = courseIndex
	table.clear(shatteredGates)
	EffectsController.setThemeLighting("suburbia")
end

-- Animates pickup bobbing/spinning (#69) and holographic Distance Gate shattering (#66)
function EffectsController.init(onGateShatter: () -> ())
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

		local t = os.clock()
		-- Bob & spin 3D pickups (#69)
		for _, seg in activeRun:GetChildren() do
			if seg:IsA("Folder") and string.sub(seg.Name, 1, 8) == "Segment_" then
				for _, child in seg:GetChildren() do
					if child:IsA("Model") and child:GetAttribute("PickupVisual") == true then
						local body = child.PrimaryPart
						local baseY = child:GetAttribute("BaseY")
						if body ~= nil and type(baseY) == "number" then
							local pos = body.Position
							local bobY = baseY + math.sin(t * 3.2 + pos.Z * 0.1) * 0.9
							body.CFrame = CFrame.new(pos.X, bobY, pos.Z)
								* CFrame.Angles(0, t * 2.4, 0)
						end
					end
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
					pe:Emit(36)
					EffectsController.spawnPopup(
						ribbon.Position - Vector3.new(0, 18, 0),
						"GATE CLEARED!",
						ribbon.Color,
						1.3
					)
				end
				for _, p in gate:GetDescendants() do
					if p:IsA("BasePart") then
						TweenService:Create(
							p,
							TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
							{ Transparency = 1 }
						):Play()
					end
				end
				if onGateShatterCb ~= nil then
					onGateShatterCb()
				end
			end
		end
	end
end

return EffectsController
