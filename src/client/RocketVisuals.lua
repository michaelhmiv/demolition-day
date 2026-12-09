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
	lightSmokeEmitter: ParticleEmitter,
	sparkEmitter: ParticleEmitter,
	damageSmokeEmitter: ParticleEmitter,
	sputterEmitter: ParticleEmitter,
	flaps: { { part: Part, side: number } },
	reticlePart: Part,
	shadowPart: Part,
	boundaryShimmer: Part,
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

	-- Main cylindrical fuselage aligned along -Z forward + glass canopy & racing stripe (Row 47)
	local root = makePart("Fuselage", Vector3.new(2.0, 2.0, 6.2), bodyColor, bodyMat, model)
	root.CastShadow = true
	model.PrimaryPart = root

	local canopy = makePart(
		"GlassCanopy",
		Vector3.new(1.1, 0.9, 1.6),
		Color3.fromRGB(96, 226, 255),
		Enum.Material.Glass,
		model
	)
	canopy.Shape = Enum.PartType.Ball
	canopy.Transparency = 0.25
	canopy:SetAttribute("LocalOffset", Vector3.new(0, 0.85, -1.6))

	local stripeColor = if skin == "hazard_stripe"
		then Color3.fromRGB(20, 20, 24)
		elseif skin == "chrome" then Color3.fromRGB(36, 198, 255)
		elseif skin == "gold" then Color3.fromRGB(255, 255, 255)
		else Color3.fromRGB(232, 46, 62)
	local stripe = makePart(
		"RacingStripe",
		Vector3.new(0.45, 0.14, 5.2),
		stripeColor,
		Enum.Material.Neon,
		model
	)
	stripe:SetAttribute("LocalOffset", Vector3.new(0, 1.02, 0.1))

	-- Layered translucent prismatic/plasma/fire ribbon Trail behind rocket (Row 47)
	local trA0 = Instance.new("Attachment")
	trA0.Position = Vector3.new(-0.9, 0, 3.0)
	trA0.Parent = root
	local trA1 = Instance.new("Attachment")
	trA1.Position = Vector3.new(0.9, 0, 3.0)
	trA1.Parent = root
	local ribbonTrail = Instance.new("Trail")
	ribbonTrail.Name = "CosmeticTrailRibbon"
	ribbonTrail.Attachment0 = trA0
	ribbonTrail.Attachment1 = trA1
	ribbonTrail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 120)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 118, 24)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(56, 189, 248)),
	})
	ribbonTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	ribbonTrail.Lifetime = 0.45
	ribbonTrail.LightEmission = 0.55
	ribbonTrail.Parent = root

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

	-- Slim, tapered, semi-transparent thruster plume angled away from camera lens (Row 37)
	local flamePart = makePart(
		"ThrusterFlame",
		Vector3.new(0.58, 0.58, 2.6),
		Color3.fromRGB(255, 165, 52),
		Enum.Material.Neon,
		folder
	)
	flamePart.Shape = Enum.PartType.Cylinder
	flamePart.Transparency = 0.44

	local flameEmitter = Instance.new("ParticleEmitter")
	flameEmitter.Name = "FlameTrail"
	flameEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 130)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 118, 24)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 42, 22)),
	})
	flameEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	flameEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	flameEmitter.Lifetime = NumberRange.new(0.14, 0.26)
	flameEmitter.Rate = 40
	flameEmitter.Speed = NumberRange.new(12, 22)
	flameEmitter.EmissionDirection = Enum.NormalId.Back
	flameEmitter.LightEmission = 0.45
	flameEmitter.Parent = flamePart

	local smokeEmitter = Instance.new("ParticleEmitter")
	smokeEmitter.Name = "SmokeTrail"
	smokeEmitter.Color = ColorSequence.new(Color3.fromRGB(220, 225, 232))
	smokeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.58),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	smokeEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 2.0),
	})
	smokeEmitter.Lifetime = NumberRange.new(0.35, 0.65)
	smokeEmitter.Rate = 22
	smokeEmitter.Speed = NumberRange.new(6, 12)
	smokeEmitter.EmissionDirection = Enum.NormalId.Back
	smokeEmitter.Parent = flamePart

	-- Live damage states (Row 40): white smoke <66% hull, sparks+dark smoke <33%, sputtering puffs <15% fuel
	local lightSmokeEmitter = Instance.new("ParticleEmitter")
	lightSmokeEmitter.Name = "WhiteDamageSmoke"
	lightSmokeEmitter.Color = ColorSequence.new(Color3.fromRGB(232, 238, 245))
	lightSmokeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	lightSmokeEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 2.6),
	})
	lightSmokeEmitter.Lifetime = NumberRange.new(0.45, 0.85)
	lightSmokeEmitter.Rate = 20
	lightSmokeEmitter.Speed = NumberRange.new(4, 9)
	lightSmokeEmitter.Enabled = false
	lightSmokeEmitter.Parent = root

	local sparkEmitter = Instance.new("ParticleEmitter")
	sparkEmitter.Name = "HullSparks"
	sparkEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90))
	sparkEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	sparkEmitter.Lifetime = NumberRange.new(0.2, 0.42)
	sparkEmitter.Rate = 26
	sparkEmitter.Speed = NumberRange.new(12, 24)
	sparkEmitter.SpreadAngle = Vector2.new(60, 60)
	sparkEmitter.LightEmission = 0.8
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
		NumberSequenceKeypoint.new(0, 1.3),
		NumberSequenceKeypoint.new(1, 3.6),
	})
	damageSmokeEmitter.Lifetime = NumberRange.new(0.55, 0.95)
	damageSmokeEmitter.Rate = 24
	damageSmokeEmitter.Speed = NumberRange.new(4, 10)
	damageSmokeEmitter.Enabled = false
	damageSmokeEmitter.Parent = root

	local sputterEmitter = Instance.new("ParticleEmitter")
	sputterEmitter.Name = "FuelSputterPuffs"
	sputterEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 140, 48))
	sputterEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.30),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	sputterEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(1, 2.2),
	})
	sputterEmitter.Lifetime = NumberRange.new(0.25, 0.45)
	sputterEmitter.Rate = 16
	sputterEmitter.Speed = NumberRange.new(8, 16)
	sputterEmitter.Enabled = false
	sputterEmitter.Parent = flamePart

	-- CONDEMN prestige aura
	if condemn > 0 then
		local aura = Instance.new("PointLight")
		aura.Color = Color3.fromRGB(250, 204, 21)
		aura.Range = 14 + math.min(12, condemn * 3)
		aura.Brightness = 1.6
		aura.Parent = root
	end

	-- Subtle 3D aiming reticle / flight-path ring projected ~40 studs ahead (Row 40)
	local reticlePart = makePart(
		"AimReticle",
		Vector3.new(0.18, 2.2, 2.2),
		Color3.fromRGB(56, 189, 248),
		Enum.Material.Neon,
		folder
	)
	reticlePart.Shape = Enum.PartType.Cylinder
	reticlePart.Transparency = 0.62

	-- Localized reactive boundary shimmer patch fading in within ~15 studs of boundary (Row 32)
	local boundaryShimmer = makePart(
		"BoundaryShimmer",
		Vector3.new(0.25, 18, 24),
		Color3.fromRGB(56, 189, 248),
		Enum.Material.ForceField,
		folder
	)
	boundaryShimmer.Transparency = 1

	-- Soft ground-shadow / altitude ring beneath rocket on road below (Row 40)
	local shadowPart = makePart(
		"AltitudeRing",
		Vector3.new(0.25, 6.5, 6.5),
		Color3.fromRGB(15, 23, 42),
		Enum.Material.Neon,
		folder
	)
	shadowPart.Shape = Enum.PartType.Cylinder
	shadowPart.Transparency = 0.45

	-- Camera wind-streak emitter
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
		NumberSequenceKeypoint.new(0, 0.68),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	windEmitter.Size = NumberSequence.new(0.16)
	windEmitter.Lifetime = NumberRange.new(0.25, 0.42)
	windEmitter.Rate = 20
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
		lightSmokeEmitter = lightSmokeEmitter,
		sparkEmitter = sparkEmitter,
		damageSmokeEmitter = damageSmokeEmitter,
		sputterEmitter = sputterEmitter,
		flaps = flaps,
		reticlePart = reticlePart,
		shadowPart = shadowPart,
		boundaryShimmer = boundaryShimmer,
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

	-- Slim, tapered, semi-transparent thruster plume angled slightly away from camera (Row 37)
	local flameLen = 2.0 + math.clamp(throttleNorm, 0, 1.5) * 2.4
	local flameRad = if airBrake then 0.36 else 0.56 + math.clamp(throttleNorm, 0, 1.5) * 0.14
	if airBrake then
		flameLen = 0.9
	end
	if sputterActive and (math.floor(os.clock() * 14) % 2 == 0) then
		flameLen *= 0.35
	end
	rig.flamePart.Size = Vector3.new(flameLen, flameRad, flameRad)
	rig.flamePart.CFrame = rocketCF
		* CFrame.new(0, -0.18, 3.6 + flameLen * 0.5)
		* CFrame.Angles(math.rad(-7), math.rad(90), 0)
	rig.flamePart.Transparency = if airBrake then 0.68 else 0.44
	rig.flamePart.Color = if throttleNorm > 1.1
		then Color3.fromRGB(96, 208, 255)
		elseif airBrake then Color3.fromRGB(234, 88, 12)
		else Color3.fromRGB(255, 162, 48)
	rig.flameEmitter.Rate = if airBrake then 12 elseif throttleNorm > 1.1 then 64 else 38
	rig.smokeEmitter.Rate = if airBrake then 8 elseif throttleNorm > 1.1 then 34 else 20

	-- Live damage states (Row 40): white smoke <66%, sparks+dark smoke <33%, sputtering puffs <15% fuel
	rig.lightSmokeEmitter.Enabled = hullRatio < 0.66 and hullRatio >= 0.33
	rig.sparkEmitter.Enabled = hullRatio < 0.33
	rig.damageSmokeEmitter.Enabled = hullRatio < 0.33
	rig.sputterEmitter.Enabled = sputterActive
	if rig.noseGlowTimer > 0 then
		rig.noseGlowTimer = math.max(0, rig.noseGlowTimer - dt)
		local alpha = math.clamp(rig.noseGlowTimer / 1.2, 0, 1)
		rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(255, 45, 25), alpha)
	else
		rig.nose.Color = rig.baseNoseColor
	end

	-- Subtle 3D aiming reticle ring projected ~40 studs ahead (Row 40)
	local aimCF = rocketCF * CFrame.new(0, 0, -40) * CFrame.Angles(0, math.rad(90), 0)
	rig.reticlePart.CFrame = aimCF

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

-- Localized reactive boundary shimmer when within ~15 studs of flight corridor walls/ceiling (Row 32)
function RocketVisuals.updateBoundaryShimmer(
	rig: RocketRig,
	localX: number,
	localY: number,
	worldPos: Vector3,
	halfWidth: number,
	ceilingY: number
)
	if rig.destroyed then
		return
	end
	local distWall = halfWidth - math.abs(localX)
	local distCeil = ceilingY - localY
	if distWall < 15 then
		local t = math.clamp(1 - distWall / 15, 0, 1)
		local wallSign = if localX >= 0 then 1 else -1
		local wallWorldX = worldPos.X + (wallSign * halfWidth - localX)
		rig.boundaryShimmer.Size = Vector3.new(0.25, 18, 26)
		rig.boundaryShimmer.CFrame = CFrame.new(wallWorldX, worldPos.Y, worldPos.Z)
		rig.boundaryShimmer.Color = Color3.fromRGB(56, 189, 248)
			:Lerp(Color3.fromRGB(246, 118, 24), t)
		rig.boundaryShimmer.Transparency = 1 - t * 0.58
	elseif distCeil < 15 then
		local t = math.clamp(1 - distCeil / 15, 0, 1)
		rig.boundaryShimmer.Size = Vector3.new(26, 0.25, 26)
		rig.boundaryShimmer.CFrame = CFrame.new(worldPos.X, ceilingY, worldPos.Z)
		rig.boundaryShimmer.Color = Color3.fromRGB(56, 189, 248)
			:Lerp(Color3.fromRGB(246, 118, 24), t)
		rig.boundaryShimmer.Transparency = 1 - t * 0.52
	else
		rig.boundaryShimmer.Transparency = 1
	end
end

-- Leaves smoking wreck visible in the canyon behind the Run Complete card
function RocketVisuals.setWrecked(rig: RocketRig)
	if rig.destroyed then
		return
	end
	rig.flamePart.Transparency = 1
	rig.flameEmitter.Enabled = false
	rig.smokeEmitter.Enabled = false
	rig.lightSmokeEmitter.Enabled = false
	rig.sputterEmitter.Enabled = false
	rig.sparkEmitter.Enabled = true
	rig.damageSmokeEmitter.Enabled = true
	rig.damageSmokeEmitter.Rate = 40
	rig.reticlePart.Transparency = 1
	rig.boundaryShimmer.Transparency = 1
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
