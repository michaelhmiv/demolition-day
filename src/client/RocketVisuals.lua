--!strict
--[[
	RocketVisuals — renders the live third-person flight rocket model with
	track morphing (#4, #98), thruster flame & smoke trail (#5), deploying
	air-brake flaps (#45), 3D aiming reticle (#6), ground-shadow altitude ring
	(#7), visible hull damage (#8), and speed wind streaks (#81).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TrackSystem = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackSystem"))

local RocketVisuals = {}

export type RocketRig = {
	folder: Folder,
	model: Model,
	root: Part,
	nose: Part,
	baseNoseColor: Color3,
	flamePart: Part,
	flameEmitter: ParticleEmitter,
	smokeEmitter: ParticleEmitter,
	sparkEmitter: ParticleEmitter,
	damageSmokeEmitter: ParticleEmitter,
	flaps: { { part: Part, side: number } },
	reticlePart: Part,
	reticleRing: SelectionBox,
	shadowPart: Part,
	windPart: Part,
	windEmitter: ParticleEmitter,
	noseGlowTimer: number,
	destroyed: boolean,
}

local function makePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function RocketVisuals.create(
	levels: TrackSystem.TrackLevels?,
	equippedSkin: string?,
	condemnLevel: number?
): RocketRig
	local safeLevels = levels or TrackSystem.defaultLevels()
	local morph = TrackSystem.computeMorph(safeLevels)
	local skin = equippedSkin or ""
	local condemn = condemnLevel or 0

	local folder = Instance.new("Folder")
	folder.Name = "ClientFlightRocket"
	folder.Parent = Workspace

	local model = Instance.new("Model")
	model.Name = "RocketModel"
	model.Parent = folder

	-- Starter Bottle/Cardboard palette -> upgrades morph into industrial metal / gold / chrome
	local bodyColor = Color3.fromRGB(196, 152, 102) -- Cardboard starter (#4)
	local bodyMat = Enum.Material.Cardboard
	if skin == "gold" then
		bodyColor = Color3.fromRGB(250, 204, 21)
		bodyMat = Enum.Material.Metal
	elseif skin == "chrome" then
		bodyColor = Color3.fromRGB(224, 232, 242)
		bodyMat = Enum.Material.Metal
	elseif skin == "hazard_stripe" then
		bodyColor = Color3.fromRGB(245, 158, 11)
		bodyMat = Enum.Material.SmoothPlastic
	elseif morph.chassisTier >= 3 then
		bodyColor = Color3.fromRGB(226, 232, 240)
		bodyMat = Enum.Material.Metal
	elseif morph.chassisTier >= 1 then
		bodyColor = Color3.fromRGB(165, 178, 196)
		bodyMat = Enum.Material.SmoothPlastic
	end

	-- Main cylindrical fuselage aligned along -Z forward
	local root = makePart("Fuselage", Vector3.new(2.0, 2.0, 6.2), bodyColor, bodyMat, model)
	root.CastShadow = true
	model.PrimaryPart = root

	-- Duct-tape wrap bands on starter cardboard rocket (#4) / Hull armor collars (#98)
	local bandCount = math.max(2, 1 + morph.hullArmorPlates)
	local bandColor = if morph.hullArmorPlates >= 2
		then Color3.fromRGB(71, 85, 105)
		else Color3.fromRGB(148, 163, 184)
	local bandMat = if morph.hullArmorPlates >= 2 then Enum.Material.Metal else Enum.Material.Fabric
	for i = 1, bandCount do
		local zOff = -1.8 + (i - 1) * (3.6 / math.max(1, bandCount - 1))
		local band = makePart(
			"Band_" .. tostring(i),
			Vector3.new(2.22, 2.22, 0.45),
			bandColor,
			bandMat,
			model
		)
		band:SetAttribute("LocalOffset", Vector3.new(0, 0, zOff))
	end

	-- Taped-on side booster bottles (#4, scaled up by Engine morph #98)
	local boosterScale = 0.85 + morph.engineNozzleCount * 0.18
	for _, side in { -1, 1 } do
		local booster = makePart(
			if side < 0 then "BoosterL" else "BoosterR",
			Vector3.new(0.85 * boosterScale, 0.85 * boosterScale, 3.4 * boosterScale),
			if morph.engineNozzleCount >= 2
				then Color3.fromRGB(234, 88, 12)
				else Color3.fromRGB(96, 165, 250),
			if morph.engineNozzleCount >= 2 then Enum.Material.Metal else Enum.Material.Glass,
			model
		)
		booster:SetAttribute("LocalOffset", Vector3.new(side * 1.25, -0.15, 0.9))
	end

	-- Nose cone (armored for Hull, glowing tip for Warhead #98)
	local noseColor = if morph.warheadTipScale >= 1.3
		then Color3.fromRGB(251, 146, 60)
		elseif morph.hullArmorPlates >= 2 then Color3.fromRGB(100, 116, 139)
		else Color3.fromRGB(239, 68, 68)
	local noseMat = if morph.warheadTipScale >= 1.3 then Enum.Material.Neon else Enum.Material.Metal
	local nose = makePart(
		"NoseCone",
		Vector3.new(1.7 * morph.warheadTipScale, 1.7 * morph.warheadTipScale, 2.3),
		noseColor,
		noseMat,
		model
	)
	nose:SetAttribute("LocalOffset", Vector3.new(0, 0, -4.1))

	-- 4 tail fins (cardboard red/orange -> sleek glowing Guidance/Warhead stabilizers #4, #98)
	local finColor = if morph.warheadTipScale >= 1.2
		then Color3.fromRGB(249, 115, 22)
		elseif morph.guidanceStabilizers >= 2 then Color3.fromRGB(56, 189, 248)
		else Color3.fromRGB(220, 38, 38)
	local finSpan = 1.6 + morph.guidanceStabilizers * 0.35
	local finSpecs = {
		{ name = "FinL", size = Vector3.new(finSpan, 0.22, 1.8), off = Vector3.new(-1.35, 0, 2.1) },
		{ name = "FinR", size = Vector3.new(finSpan, 0.22, 1.8), off = Vector3.new(1.35, 0, 2.1) },
		{
			name = "FinTop",
			size = Vector3.new(0.22, finSpan, 1.8),
			off = Vector3.new(0, 1.35, 2.1),
		},
		{
			name = "FinBot",
			size = Vector3.new(0.22, finSpan * 0.85, 1.8),
			off = Vector3.new(0, -1.25, 2.1),
		},
	}
	for _, fs in finSpecs do
		local fin = makePart(fs.name, fs.size, finColor, Enum.Material.SmoothPlastic, model)
		fin:SetAttribute("LocalOffset", fs.off)
	end

	-- Deploying air-brake flaps on left & right flanks (#45)
	local flaps: { { part: Part, side: number } } = {}
	for _, side in { -1, 1 } do
		local flap = makePart(
			if side < 0 then "AirBrakeL" else "AirBrakeR",
			Vector3.new(0.18, 1.35, 1.4),
			Color3.fromRGB(251, 191, 36),
			Enum.Material.Metal,
			model
		)
		table.insert(flaps, { part = flap, side = side })
	end

	-- Nozzle & live thruster flame cone (#5)
	local nozzle = makePart(
		"Nozzle",
		Vector3.new(1.4, 1.4, 0.9),
		Color3.fromRGB(51, 65, 85),
		Enum.Material.Metal,
		model
	)
	nozzle:SetAttribute("LocalOffset", Vector3.new(0, 0, 3.3))

	local flamePart = makePart(
		"ThrusterFlame",
		Vector3.new(1.1, 1.1, 3.2),
		Color3.fromRGB(255, 160, 40),
		Enum.Material.Neon,
		folder
	)
	flamePart.Transparency = 0.15

	local flameEmitter = Instance.new("ParticleEmitter")
	flameEmitter.Name = "FlameTrail"
	flameEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 150)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 125, 24)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 40, 20)),
	})
	flameEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	flameEmitter.Lifetime = NumberRange.new(0.18, 0.34)
	flameEmitter.Rate = 55
	flameEmitter.Speed = NumberRange.new(14, 26)
	flameEmitter.EmissionDirection = Enum.NormalId.Back
	flameEmitter.LightEmission = 0.85
	flameEmitter.Parent = flamePart

	local smokeEmitter = Instance.new("ParticleEmitter")
	smokeEmitter.Name = "SmokeTrail"
	smokeEmitter.Color = ColorSequence.new(Color3.fromRGB(220, 225, 232))
	smokeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	smokeEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	smokeEmitter.Lifetime = NumberRange.new(0.45, 0.85)
	smokeEmitter.Rate = 30
	smokeEmitter.Speed = NumberRange.new(6, 12)
	smokeEmitter.EmissionDirection = Enum.NormalId.Back
	smokeEmitter.Parent = flamePart

	-- Visible hull damage emitters (#8): sparks <66%, dark smoke <33%
	local sparkEmitter = Instance.new("ParticleEmitter")
	sparkEmitter.Name = "HullSparks"
	sparkEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90))
	sparkEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	sparkEmitter.Lifetime = NumberRange.new(0.2, 0.45)
	sparkEmitter.Rate = 28
	sparkEmitter.Speed = NumberRange.new(12, 24)
	sparkEmitter.SpreadAngle = Vector2.new(60, 60)
	sparkEmitter.LightEmission = 1
	sparkEmitter.Enabled = false
	sparkEmitter.Parent = root

	local damageSmokeEmitter = Instance.new("ParticleEmitter")
	damageSmokeEmitter.Name = "DamageSmoke"
	damageSmokeEmitter.Color = ColorSequence.new(Color3.fromRGB(35, 38, 44))
	damageSmokeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	damageSmokeEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(1, 4.0),
	})
	damageSmokeEmitter.Lifetime = NumberRange.new(0.55, 1.0)
	damageSmokeEmitter.Rate = 24
	damageSmokeEmitter.Speed = NumberRange.new(4, 10)
	damageSmokeEmitter.Enabled = false
	damageSmokeEmitter.Parent = root

	-- CONDEMN prestige aura (#98)
	if condemn > 0 then
		local aura = Instance.new("PointLight")
		aura.Color = Color3.fromRGB(250, 204, 21)
		aura.Range = 14 + math.min(12, condemn * 3)
		aura.Brightness = 1.6
		aura.Parent = root
	end

	-- 3D aiming reticle / flight-path dot ahead of nose (#6)
	local reticlePart = makePart(
		"AimReticle",
		Vector3.new(1.1, 1.1, 0.2),
		Color3.fromRGB(56, 189, 248),
		Enum.Material.Neon,
		folder
	)
	reticlePart.Shape = Enum.PartType.Ball
	reticlePart.Transparency = 0.25

	local reticleRing = Instance.new("SelectionBox")
	reticleRing.Name = "ReticleRing"
	reticleRing.Adornee = reticlePart
	reticleRing.Color3 = Color3.fromRGB(125, 211, 252)
	reticleRing.LineThickness = 0.08
	reticleRing.SurfaceTransparency = 1
	reticleRing.Parent = reticlePart

	-- Soft ground-shadow / altitude ring beneath rocket on canyon floor (#7)
	local shadowPart = makePart(
		"AltitudeRing",
		Vector3.new(0.25, 6.5, 6.5),
		Color3.fromRGB(15, 23, 42),
		Enum.Material.Neon,
		folder
	)
	shadowPart.Shape = Enum.PartType.Cylinder
	shadowPart.Transparency = 0.45

	-- Camera wind-streak emitter (#81)
	local windPart = makePart(
		"WindStreaks",
		Vector3.new(26, 14, 1),
		Color3.fromRGB(255, 255, 255),
		Enum.Material.SmoothPlastic,
		folder
	)
	windPart.Transparency = 1

	local windEmitter = Instance.new("ParticleEmitter")
	windEmitter.Name = "SpeedWind"
	windEmitter.Color = ColorSequence.new(Color3.fromRGB(226, 232, 240))
	windEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	windEmitter.Size = NumberSequence.new(0.18)
	windEmitter.Lifetime = NumberRange.new(0.25, 0.42)
	windEmitter.Rate = 22
	windEmitter.Speed = NumberRange.new(65, 95)
	windEmitter.EmissionDirection = Enum.NormalId.Back
	windEmitter.Parent = windPart

	return {
		folder = folder,
		model = model,
		root = root,
		nose = nose,
		baseNoseColor = noseColor,
		flamePart = flamePart,
		flameEmitter = flameEmitter,
		smokeEmitter = smokeEmitter,
		sparkEmitter = sparkEmitter,
		damageSmokeEmitter = damageSmokeEmitter,
		flaps = flaps,
		reticlePart = reticlePart,
		reticleRing = reticleRing,
		shadowPart = shadowPart,
		windPart = windPart,
		windEmitter = windEmitter,
		noseGlowTimer = 0,
		destroyed = false,
	}
end

function RocketVisuals.triggerNoseGlow(rig: RocketRig)
	rig.noseGlowTimer = 1.2
end

function RocketVisuals.update(
	rig: RocketRig,
	dt: number,
	rocketPos: Vector3,
	pitchRad: number,
	yawRad: number,
	rollRad: number,
	throttleNorm: number,
	airBrake: boolean,
	hullRatio: number,
	sputterActive: boolean,
	speed: number,
	camCFrame: CFrame
)
	if rig.destroyed then
		return
	end

	local rocketCF = CFrame.new(rocketPos) * CFrame.Angles(pitchRad, yawRad, rollRad)
	rig.root.CFrame = rocketCF

	for _, child in rig.model:GetChildren() do
		if child:IsA("Part") and child ~= rig.root then
			local off = child:GetAttribute("LocalOffset")
			if typeof(off) == "Vector3" then
				child.CFrame = rocketCF * CFrame.new(off)
			end
		end
	end

	-- Deploying air-brake flaps (#45)
	local flapAngle = if airBrake then math.rad(52) else math.rad(6)
	for _, entry in rig.flaps do
		local side = entry.side
		entry.part.CFrame = rocketCF
			* CFrame.new(side * (1.12 + if airBrake then 0.35 else 0), 0.1, 0.7)
			* CFrame.Angles(0, -side * flapAngle, 0)
	end

	-- Dynamic thruster flame & smoke trail (#5)
	local flameLen = 2.6 + math.clamp(throttleNorm, 0, 1.5) * 3.2
	if airBrake then
		flameLen = 1.1
	end
	if sputterActive and (math.floor(os.clock() * 14) % 2 == 0) then
		flameLen *= 0.35
	end
	rig.flamePart.Size = Vector3.new(
		if airBrake then 0.7 else 1.05 + throttleNorm * 0.25,
		if airBrake then 0.7 else 1.05 + throttleNorm * 0.25,
		flameLen
	)
	rig.flamePart.CFrame = rocketCF * CFrame.new(0, 0, 3.6 + flameLen * 0.5)
	rig.flamePart.Color = if throttleNorm > 1.1
		then Color3.fromRGB(120, 215, 255)
		elseif airBrake then Color3.fromRGB(234, 88, 12)
		else Color3.fromRGB(255, 165, 40)
	rig.flameEmitter.Rate = if airBrake then 18 elseif throttleNorm > 1.1 then 95 else 55
	rig.smokeEmitter.Rate = if airBrake then 12 elseif throttleNorm > 1.1 then 48 else 28

	-- Visible hull damage (#8): sparks <66%, dark smoke <33%, red nose glow after stone hit
	rig.sparkEmitter.Enabled = hullRatio < 0.66
	rig.damageSmokeEmitter.Enabled = hullRatio < 0.33
	if rig.noseGlowTimer > 0 then
		rig.noseGlowTimer = math.max(0, rig.noseGlowTimer - dt)
		local alpha = math.clamp(rig.noseGlowTimer / 1.2, 0, 1)
		rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(255, 45, 25), alpha)
	else
		rig.nose.Color = rig.baseNoseColor
	end

	-- 3D aiming reticle ahead of the nose (#6)
	local aimPos = (rocketCF * CFrame.new(0, 0, -28)).Position
	rig.reticlePart.CFrame = CFrame.new(aimPos)

	-- Ground-shadow / altitude ring directly beneath rocket (#7)
	local alt = math.max(0, rocketPos.Y)
	local ringRadius = math.clamp(3.2 + alt * 0.14, 3.2, 11.0)
	rig.shadowPart.Size = Vector3.new(0.25, ringRadius, ringRadius)
	rig.shadowPart.CFrame = CFrame.new(rocketPos.X, 0.35, rocketPos.Z)
		* CFrame.Angles(0, 0, math.rad(90))
	if alt <= 8 then
		rig.shadowPart.Color = Color3.fromRGB(239, 68, 68)
		rig.shadowPart.Transparency = 0.2
	elseif alt <= 16 then
		rig.shadowPart.Color = Color3.fromRGB(249, 115, 22)
		rig.shadowPart.Transparency = 0.35
	else
		rig.shadowPart.Color = Color3.fromRGB(15, 23, 42)
		rig.shadowPart.Transparency = 0.52
	end

	-- Wind-streak particles rushing past camera (#81)
	rig.windPart.CFrame = camCFrame * CFrame.new(0, 0, -28)
	rig.windEmitter.Rate = math.clamp((speed - 30) * 0.9, 6, 65)
	rig.windEmitter.Speed = NumberRange.new(speed * 1.1, speed * 1.45)
end

-- Leaves smoking wreck visible in the canyon behind the Run Complete card (#42)
function RocketVisuals.setWrecked(rig: RocketRig)
	if rig.destroyed then
		return
	end
	rig.flamePart.Transparency = 1
	rig.flameEmitter.Enabled = false
	rig.smokeEmitter.Enabled = false
	rig.sparkEmitter.Enabled = true
	rig.damageSmokeEmitter.Enabled = true
	rig.damageSmokeEmitter.Rate = 40
	rig.reticlePart.Transparency = 1
	rig.reticleRing.Visible = false
	rig.windEmitter.Enabled = false
end

function RocketVisuals.destroy(rig: RocketRig)
	if rig.destroyed then
		return
	end
	rig.destroyed = true
	rig.folder:Destroy()
end

return RocketVisuals
