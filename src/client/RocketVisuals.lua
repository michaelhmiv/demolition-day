--!strict
--[[
	RocketVisuals — v2.3 Sleek Modular Tier 0–4 3D Rocket Models, Volumetric Thruster Plume,
	Dual Wingtip Trails, Drop-Shadow, 45-Stud 3D Aiming Reticle, Core-Lock Bracket & VFX
	(Rows 53, 54, 126–150, 173, 224).

	Shared modular builder `RocketVisuals.buildModularChassis` ensures the Garage ViewportFrame
	and the live in-flight rocket use the exact same Tier 0–4 silhouette & bolted-on track parts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TrackSystem = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackSystem"))
local CosmeticShop = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CosmeticShop"))

local RocketVisuals = {}

export type RocketRig = {
	folder: Folder,
	model: Model,
	root: Part,
	nose: Part,
	baseNoseColor: Color3,
	ablativeShieldPart: Part,
	flameInner: Part,
	flameOuter: Part,
	shockRings: { Part },
	flameEmitter: ParticleEmitter,
	smokeEmitter: ParticleEmitter,
	reversePuffEmitter: ParticleEmitter,
	lightSmokeEmitter: ParticleEmitter,
	sparkEmitter: ParticleEmitter,
	damageSmokeEmitter: ParticleEmitter,
	sputterEmitter: ParticleEmitter,
	groundDustPart: Part,
	groundDustEmitter: ParticleEmitter,
	flaps: { { part: Part, side: number } },
	reticlePart: Part,
	coreLockPart: Part,
	shadowPart: Part,
	altWarnRing: Part,
	boundaryShimmer: Part,
	windPart: Part,
	windEmitter: ParticleEmitter,
	noseGlowTimer: number,
	behaviorPulseTimer: number,
	destroyed: boolean,
}

local function makePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	shape: Enum.PartType?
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
	if shape ~= nil then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local SKIN_MATERIALS: { [string]: Enum.Material } = {
	Metal = Enum.Material.Metal,
	Neon = Enum.Material.Neon,
	Glass = Enum.Material.Glass,
	SmoothPlastic = Enum.Material.SmoothPlastic,
	DiamondPlate = Enum.Material.DiamondPlate,
	Fabric = Enum.Material.Fabric,
}

local function resolveSkinPalette(
	morph: TrackSystem.MorphDescriptor,
	skin: string
): (Color3, Enum.Material, Color3)
	-- FP4 rows 195/214: cosmetic skins are palette/material/decal layers
	-- from CosmeticShop over the SAME modular chassis. The fittings below
	-- (armor, boosters, warhead fins, stabilizers) are built regardless of
	-- skin, so a skin purchase can never hide track morphing.
	local shopVis = CosmeticShop.skinVisual(skin)
	if shopVis ~= nil then
		return Color3.fromRGB(shopVis.bodyRgb[1], shopVis.bodyRgb[2], shopVis.bodyRgb[3]),
			SKIN_MATERIALS[shopVis.material] or Enum.Material.Metal,
			Color3.fromRGB(shopVis.accentRgb[1], shopVis.accentRgb[2], shopVis.accentRgb[3])
	end
	if skin == "gold" then
		return Color3.fromRGB(246, 198, 42), Enum.Material.Metal, Color3.fromRGB(255, 245, 200)
	elseif skin == "chrome" then
		return Color3.fromRGB(220, 230, 242), Enum.Material.Metal, Color3.fromRGB(56, 208, 255)
	elseif skin == "hazard_stripe" then
		return Color3.fromRGB(246, 184, 24), Enum.Material.SmoothPlastic, Color3.fromRGB(24, 26, 32)
	elseif skin == "daily_apex_carbon" then
		return Color3.fromRGB(34, 38, 48), Enum.Material.Metal, Color3.fromRGB(252, 212, 44)
	elseif skin == "condemn_crimson" then
		return Color3.fromRGB(168, 26, 54), Enum.Material.Metal, Color3.fromRGB(252, 212, 44)
	end
	if morph.chassisTier == 0 then
		return Color3.fromRGB(194, 150, 98), Enum.Material.Cardboard, Color3.fromRGB(218, 52, 48)
	elseif morph.chassisTier == 1 then
		return Color3.fromRGB(164, 176, 192), Enum.Material.Metal, Color3.fromRGB(234, 118, 24)
	elseif morph.chassisTier == 2 then
		return Color3.fromRGB(216, 224, 236),
			Enum.Material.SmoothPlastic,
			Color3.fromRGB(36, 198, 255)
	elseif morph.chassisTier == 3 then
		return Color3.fromRGB(92, 104, 122),
			Enum.Material.DiamondPlate,
			Color3.fromRGB(246, 168, 32)
	else
		return Color3.fromRGB(232, 238, 248), Enum.Material.Metal, Color3.fromRGB(56, 212, 255)
	end
end

-- Shared modular Tier 0–4 rocket builder used by BOTH Garage ViewportFrame & live Flight (Rows 53, 54, 126, 139)
function RocketVisuals.buildModularChassis(
	parent: Instance,
	morph: TrackSystem.MorphDescriptor,
	skin: string,
	condemnLevel: number
): (Model, Part, Part, Color3)
	local model = Instance.new("Model")
	model.Name = "RocketModel"
	model.Parent = parent

	local bodyColor, bodyMat, accentColor = resolveSkinPalette(morph, skin)
	local tier = morph.chassisTier
	local fuseLen = 6.2 + tier * 0.55
	local fuseDiam = (1.65 + tier * 0.14) * math.min(1.25, morph.engineTankScale)

	-- Sleek cylindrical fuselage aligned along -Z forward (rotated Cylinder X -> Z)
	local root = makePart(
		"Fuselage",
		Vector3.new(fuseLen, fuseDiam, fuseDiam),
		bodyColor,
		bodyMat,
		model,
		Enum.PartType.Cylinder
	)
	root:SetAttribute("BaseRotY", 90)
	model.PrimaryPart = root

	local function addChild(
		name: string,
		sz: Vector3,
		col: Color3,
		mat: Enum.Material,
		localCF: CFrame,
		shape: Enum.PartType?
	): Part
		local p = makePart(name, sz, col, mat, model, shape)
		p:SetAttribute("LocalCF", localCF)
		return p
	end

	-- Racing stripe / hazard bands (preserves skin look over morphed chassis, Row 139)
	if skin == "hazard_stripe" then
		for i = -1, 1 do
			addChild(
				"HazardBand_" .. tostring(i + 2),
				Vector3.new(0.55, fuseDiam + 0.08, fuseDiam + 0.08),
				Color3.fromRGB(24, 26, 32),
				Enum.Material.SmoothPlastic,
				CFrame.new(0, 0, i * 1.65) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	else
		addChild(
			"AccentStripe",
			Vector3.new(0.32, 0.16, fuseLen * 0.78),
			accentColor,
			Enum.Material.Neon,
			CFrame.new(0, fuseDiam * 0.48, 0.1)
		)
	end

	-- FP4 row 195: per-skin decal fittings (material contrast layers).
	-- These bolt ON TOP of the shared chassis; no morph fitting is ever
	-- skipped for any skin (row 214).
	if skin == "magma_lava" then
		for i, zOff in { -1.8, -0.2, 1.4 } do
			addChild(
				"MagmaCrack_" .. tostring(i),
				Vector3.new(0.34, fuseDiam + 0.14, fuseDiam + 0.14),
				Color3.fromRGB(255, 122, 26),
				Enum.Material.Neon,
				CFrame.new(0.3, 0.2, zOff) * CFrame.Angles(0, math.rad(90), math.rad(18)),
				Enum.PartType.Cylinder
			)
		end
	elseif skin == "cyber_neon" then
		for i, zOff in { -1.2, 0.9 } do
			addChild(
				"CyberGridRing_" .. tostring(i),
				Vector3.new(0.26, fuseDiam + 0.16, fuseDiam + 0.16),
				if i == 1 then Color3.fromRGB(56, 224, 255) else Color3.fromRGB(255, 45, 170),
				Enum.Material.Neon,
				CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	elseif skin == "shark_mouth" then
		addChild(
			"SharkMouthBand",
			Vector3.new(0.9, fuseDiam + 0.12, fuseDiam + 0.12),
			Color3.fromRGB(220, 40, 48),
			Enum.Material.SmoothPlastic,
			CFrame.new(0, -0.15, -(fuseLen * 0.5 - 0.4)) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
		for i = 1, 4 do
			addChild(
				"SharkTeeth_" .. tostring(i),
				Vector3.new(0.3, 0.5, 0.22),
				Color3.fromRGB(245, 248, 255),
				Enum.Material.SmoothPlastic,
				CFrame.new(-0.45 + (i - 1) * 0.3, -fuseDiam * 0.42, -(fuseLen * 0.5 - 0.4))
			)
		end
	elseif skin == "chrome_stealth" then
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "StealthPanelL" else "StealthPanelR",
				Vector3.new(0.16, fuseDiam * 0.55, 2.6),
				Color3.fromRGB(16, 20, 28),
				Enum.Material.Metal,
				CFrame.new(side * (fuseDiam * 0.54), 0.05, 0.3)
			)
			addChild(
				if side < 0 then "StealthSlitL" else "StealthSlitR",
				Vector3.new(0.1, 0.18, 1.8),
				Color3.fromRGB(56, 224, 255),
				Enum.Material.Neon,
				CFrame.new(side * (fuseDiam * 0.58), 0.32, -0.6)
			)
		end
	end

	-- Tier-specific cockpit / plasma core / intake vents (Row 126)
	if tier >= 4 then
		-- Tier 4 Apex Demolition ICBM: glowing plasma core ring + sleek cockpit
		addChild(
			"PlasmaCoreRing",
			Vector3.new(0.85, fuseDiam + 0.18, fuseDiam + 0.18),
			Color3.fromRGB(56, 224, 255),
			Enum.Material.Neon,
			CFrame.new(0, 0, -0.6) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	elseif tier == 2 then
		-- Tier 2 Street-Rod: twin side intake vents
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "IntakeL" else "IntakeR",
				Vector3.new(0.55, 0.65, 2.2),
				Color3.fromRGB(48, 56, 72),
				Enum.Material.Metal,
				CFrame.new(side * (fuseDiam * 0.55), 0.15, -0.4)
			)
		end
	elseif tier == 0 then
		-- Tier 0 Cardboard Bottle Rocket: duct-tape wraps
		for _, zOff in { -1.2, 1.1 } do
			addChild(
				"DuctTape",
				Vector3.new(0.45, fuseDiam + 0.1, fuseDiam + 0.1),
				Color3.fromRGB(148, 158, 172),
				Enum.Material.Fabric,
				CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	end

	-- Glass canopy
	addChild(
		"GlassCanopy",
		Vector3.new(fuseDiam * 0.56, fuseDiam * 0.46, 1.55),
		Color3.fromRGB(96, 228, 255),
		Enum.Material.Glass,
		CFrame.new(0, fuseDiam * 0.42, -1.45),
		Enum.PartType.Ball
	)

	-- Tapered stepped Nose Cone (Tier 1 brass, Tier 3 heavy ramming prow, Warhead glowing tip)
	local noseColor = if morph.warheadTipScale >= 1.25
		then Color3.fromRGB(255, 136, 36)
		elseif tier == 1 then Color3.fromRGB(218, 172, 62)
		elseif tier >= 3 then Color3.fromRGB(72, 82, 98)
		else Color3.fromRGB(232, 54, 48)
	local noseMat = if morph.warheadTipScale >= 1.25
		then Enum.Material.Neon
		else Enum.Material.Metal
	local noseRad = fuseDiam * 0.82 * math.min(1.25, morph.warheadTipScale)
	local nose = addChild(
		"NoseCone",
		Vector3.new(1.8, noseRad, noseRad),
		noseColor,
		noseMat,
		CFrame.new(0, 0, -(fuseLen * 0.5 + 0.8)) * CFrame.Angles(0, math.rad(90), 0),
		Enum.PartType.Cylinder
	)
	addChild(
		"NoseTip",
		Vector3.new(noseRad * 0.62, noseRad * 0.62, noseRad * 0.85),
		noseColor,
		noseMat,
		CFrame.new(0, 0, -(fuseLen * 0.5 + 1.85)),
		Enum.PartType.Ball
	)

	-- FP4 row 170 (Warhead): payload fins, glowing core bands, shockwave
	-- emitters at the fin tips, and a spiked ramming prow on heavy builds.
	local payloadFinCount = math.floor(morph.warheadPayloadFins)
	if payloadFinCount > 0 then
		for i = 1, payloadFinCount do
			local ang = (i - 1) * (math.pi * 2 / payloadFinCount)
			addChild(
				"PayloadFin_" .. tostring(i),
				Vector3.new(0.14, 0.95, 1.5),
				if morph.warheadGlowIntensity > 0.5
					then Color3.fromRGB(255, 136, 36)
					else Color3.fromRGB(220, 72, 48),
				Enum.Material.Neon,
				CFrame.new(
					math.cos(ang) * fuseDiam * 0.62,
					math.sin(ang) * fuseDiam * 0.62,
					-fuseLen * 0.22
				) * CFrame.Angles(0, 0, ang)
			)
		end
	end
	if morph.warheadGlowIntensity > 0.25 then
		for i, zOff in { -1.9, 0.7 } do
			addChild(
				"PayloadCoreBand_" .. tostring(i),
				Vector3.new(0.3, fuseDiam + 0.16, fuseDiam + 0.16),
				Color3.fromRGB(255, 170, 60),
				Enum.Material.Neon,
				CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	end
	if payloadFinCount >= 4 then
		for i = 1, payloadFinCount do
			local ang = (i - 1) * (math.pi * 2 / payloadFinCount)
			addChild(
				"ShockwaveEmitter_" .. tostring(i),
				Vector3.new(0.42, 0.42, 0.42),
				Color3.fromRGB(255, 200, 90),
				Enum.Material.Neon,
				CFrame.new(
					math.cos(ang) * fuseDiam * 0.98,
					math.sin(ang) * fuseDiam * 0.98,
					-fuseLen * 0.22
				),
				Enum.PartType.Ball
			)
		end
	end
	if morph.warheadTipScale >= 1.30 then
		for i = 1, 4 do
			local ang = (i - 1) * (math.pi / 2) + math.pi / 4
			addChild(
				"ProwSpike_" .. tostring(i),
				Vector3.new(0.8, 0.2, 0.2),
				Color3.fromRGB(255, 136, 36),
				Enum.Material.Metal,
				CFrame.new(
					math.cos(ang) * noseRad * 0.55,
					math.sin(ang) * noseRad * 0.55,
					-(fuseLen * 0.5 + 1.45)
				) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	end

	-- Bolted-on Hull Armor Plates (Row 54)
	for i = 1, morph.hullArmorPlates do
		local zOff = -1.6 + (i - 1) * 1.4
		addChild(
			"HullArmorPlate_" .. tostring(i),
			Vector3.new(0.55, fuseDiam + 0.22, fuseDiam + 0.22),
			Color3.fromRGB(78, 92, 114),
			Enum.Material.DiamondPlate,
			CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	end

	-- FP4 row 170 (Hull): welded fuselage ribs between the armor plates,
	-- glowing ablative shield plates on the flanks, and a riveted nose-armor
	-- collar once the nose is reinforced.
	for i = 1, morph.hullArmorPlates + 1 do
		if morph.hullArmorPlates > 0 then
			addChild(
				"HullRib_" .. tostring(i),
				Vector3.new(0.26, fuseDiam + 0.30, fuseDiam + 0.30),
				Color3.fromRGB(58, 70, 88),
				Enum.Material.Metal,
				CFrame.new(0, 0, -2.3 + (i - 1) * 1.4) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	end
	if morph.hullArmorPlates >= 2 then
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "AblativeShieldPlateL" else "AblativeShieldPlateR",
				Vector3.new(0.18, fuseDiam * 0.62, 2.4),
				Color3.fromRGB(56, 224, 255),
				Enum.Material.ForceField,
				CFrame.new(side * (fuseDiam * 0.56), 0, 0.2)
			)
		end
	end
	if morph.hullNoseReinforced then
		addChild(
			"NoseArmorCollar",
			Vector3.new(0.7, noseRad + 0.34, noseRad + 0.34),
			Color3.fromRGB(72, 82, 98),
			Enum.Material.DiamondPlate,
			CFrame.new(0, 0, -(fuseLen * 0.5 + 0.15)) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	end

	-- Bolted-on Side Boosters & Engine Thruster Bells (Row 54 & 126)
	local nozzleCount = math.max(1, morph.engineNozzleCount)
	if nozzleCount >= 2 then
		local bScale = 0.72 + math.min(0.45, (nozzleCount - 1) * 0.16)
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "SideBoosterL" else "SideBoosterR",
				Vector3.new(3.4 * bScale, 0.78 * bScale, 0.78 * bScale),
				Color3.fromRGB(234, 96, 24),
				Enum.Material.Metal,
				CFrame.new(side * (fuseDiam * 0.68), -0.1, 1.0) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	end
	if nozzleCount >= 4 then
		for _, ySide in { -1, 1 } do
			addChild(
				if ySide < 0 then "QuadPodBot" else "QuadPodTop",
				Vector3.new(2.8, 0.68, 0.68),
				Color3.fromRGB(56, 70, 92),
				Enum.Material.Metal,
				CFrame.new(0, ySide * (fuseDiam * 0.66), 1.4) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	end

	-- FP4 row 170 (Engine): rear booster pod pair at 3+ nozzles and glowing
	-- intake vents beside the fuselage once twin nozzles are bolted on.
	if nozzleCount >= 3 then
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "RearBoosterL" else "RearBoosterR",
				Vector3.new(2.4, 0.6, 0.6),
				Color3.fromRGB(56, 70, 92),
				Enum.Material.Metal,
				CFrame.new(side * (fuseDiam * 0.72), -0.35, 2.3) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	end
	if nozzleCount >= 2 then
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "GlowIntakeVentL" else "GlowIntakeVentR",
				Vector3.new(0.5, 0.22, 1.6),
				Color3.fromRGB(255, 166, 60),
				Enum.Material.Neon,
				CFrame.new(side * (fuseDiam * 0.60), fuseDiam * 0.34, -0.9)
			)
		end
	end

	-- Main Thruster Bell Nozzle
	local bellDiam = 1.05 + nozzleCount * 0.22
	addChild(
		"MainNozzle",
		Vector3.new(1.1, bellDiam, bellDiam),
		Color3.fromRGB(48, 58, 76),
		Enum.Material.Metal,
		CFrame.new(0, 0, fuseLen * 0.5 + 0.45) * CFrame.Angles(0, math.rad(90), 0),
		Enum.PartType.Cylinder
	)

	-- Swept Delta Wings & Guidance Canards (Rows 54 & 126)
	local finColor = if morph.guidanceStabilizers >= 2
		then Color3.fromRGB(36, 198, 255)
		elseif tier >= 3 then Color3.fromRGB(246, 118, 24)
		else Color3.fromRGB(220, 46, 46)
	local wingSpan = 1.7 + tier * 0.35 + morph.guidanceStabilizers * 0.22
	local sweepDeg = if tier >= 3 then 24 elseif tier == 0 then -8 else 12
	for _, side in { -1, 1 } do
		addChild(
			if side < 0 then "WingL" else "WingR",
			Vector3.new(wingSpan, 0.18, 2.1),
			finColor,
			Enum.Material.SmoothPlastic,
			CFrame.new(side * (fuseDiam * 0.5 + wingSpan * 0.42), -0.08, fuseLen * 0.32)
				* CFrame.Angles(0, -side * math.rad(sweepDeg), 0)
		)
	end
	-- Top & bottom tail stabilizers
	addChild(
		"TailFinTop",
		Vector3.new(0.18, 1.45 + tier * 0.2, 1.8),
		finColor,
		Enum.Material.SmoothPlastic,
		CFrame.new(0, fuseDiam * 0.5 + 0.65, fuseLen * 0.34)
	)
	if morph.guidanceVectorVanes or morph.guidanceStabilizers >= 2 then
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "CanardL" else "CanardR",
				Vector3.new(1.05, 0.14, 0.85),
				Color3.fromRGB(56, 224, 255),
				Enum.Material.Metal,
				CFrame.new(side * (fuseDiam * 0.5 + 0.42), 0, -fuseLen * 0.28)
					* CFrame.Angles(0, -side * math.rad(18), 0)
			)
		end
	end

	-- FP4 row 170 (Guidance): vectoring flaps at the wingtips and a second
	-- canard pair on full stabilizer builds.
	if morph.guidanceVectorVanes then
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "VectorFlapL" else "VectorFlapR",
				Vector3.new(0.7, 0.12, 0.9),
				Color3.fromRGB(56, 224, 255),
				Enum.Material.Metal,
				CFrame.new(side * (fuseDiam * 0.5 + wingSpan * 0.92), -0.08, fuseLen * 0.32 + 0.8)
					* CFrame.Angles(0, -side * math.rad(35), side * math.rad(18))
			)
		end
	end
	if morph.guidanceStabilizers >= 4 then
		for _, side in { -1, 1 } do
			addChild(
				if side < 0 then "CanardL2" else "CanardR2",
				Vector3.new(0.8, 0.12, 0.65),
				Color3.fromRGB(56, 224, 255),
				Enum.Material.Metal,
				CFrame.new(side * (fuseDiam * 0.5 + 0.3), 0, -fuseLen * 0.38)
					* CFrame.Angles(0, -side * math.rad(18), 0)
			)
		end
	end

	-- Condemn Prestige Aura Halo (Row 141)
	if condemnLevel > 0 then
		local aura = Instance.new("PointLight")
		aura.Color = Color3.fromRGB(252, 212, 44)
		aura.Range = 14 + math.min(12, condemnLevel * 3)
		aura.Brightness = 1.6
		aura.Parent = root

		local auraPe = Instance.new("ParticleEmitter")
		auraPe.Name = "CondemnAuraParticles"
		auraPe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 148)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 92, 248)),
		})
		auraPe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 0.05),
		})
		auraPe.Lifetime = NumberRange.new(0.35, 0.7)
		auraPe.Rate = 18
		auraPe.Speed = NumberRange.new(2, 5)
		auraPe.LightEmission = 0.85
		auraPe.Parent = root
	end

	return model, root, nose, noseColor
end

-- Applies a world CFrame to the modular rocket model (used by Flight & ViewportFrame)
function RocketVisuals.pivotModularChassis(model: Model, root: Part, worldCF: CFrame)
	root.CFrame = worldCF * CFrame.Angles(0, math.rad(90), 0)
	for _, child in model:GetChildren() do
		if child:IsA("Part") and child ~= root then
			local lcf = child:GetAttribute("LocalCF")
			if typeof(lcf) == "CFrame" then
				child.CFrame = worldCF * lcf
			end
		end
	end
end

function RocketVisuals.create(
	levels: TrackSystem.TrackLevels?,
	equippedSkin: string?,
	condemnLevel: number?,
	-- FP4 Section 3 (row 63): rival tint for team-colored wingtip trails.
	wingTint: Color3?,
	-- FP4 row 196: equipped trail cosmetic drives the center ribbon colors.
	equippedTrail: string?
): RocketRig
	local safeLevels = levels or TrackSystem.defaultLevels()
	local morph = TrackSystem.computeMorph(safeLevels)
	local skin = equippedSkin or ""
	local condemn = condemnLevel or 0

	local folder = Instance.new("Folder")
	folder.Name = "ClientFlightRocket"
	folder.Parent = Workspace

	local model, root, nose, noseColor =
		RocketVisuals.buildModularChassis(folder, morph, skin, condemn)
	root.CastShadow = true

	-- Dual sleek wingtip ribbons + center thruster stream (v2.3 Row 140)
	local function addRibbon(
		parentPart: Part,
		offsetA: Vector3,
		offsetB: Vector3,
		col: ColorSequence
	)
		local a0 = Instance.new("Attachment")
		a0.Position = offsetA
		a0.Parent = parentPart
		local a1 = Instance.new("Attachment")
		a1.Position = offsetB
		a1.Parent = parentPart
		local tr = Instance.new("Trail")
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Color = col
		tr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.30),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		tr.Lifetime = 0.42
		tr.LightEmission = 0.6
		tr.Parent = parentPart
	end

	local wingCol = if wingTint ~= nil
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, wingTint :: Color3),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
		})
		else ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 236, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(56, 189, 248)),
		})
	if wingTint ~= nil then
		for _, child in model:GetChildren() do
			if child:IsA("Part") and (child.Name == "WingL" or child.Name == "WingR") then
				child.Color = wingTint :: Color3
			end
		end
	end
	local centerCol = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 128)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 118, 24)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(232, 54, 68)),
	})
	-- FP4 row 196: an equipped trail cosmetic recolors the center ribbon
	-- (rainbow prism keypoints sweep through the spectrum along its length).
	local trailVis = CosmeticShop.trailVisual(equippedTrail or "")
	if trailVis ~= nil and #trailVis.colorsRgb >= 2 then
		local keys: { ColorSequenceKeypoint } = {}
		local n = #trailVis.colorsRgb
		for i, rgb in trailVis.colorsRgb do
			table.insert(
				keys,
				ColorSequenceKeypoint.new(
					if n > 1 then (i - 1) / (n - 1) else 0,
					Color3.fromRGB(rgb[1], rgb[2], rgb[3])
				)
			)
		end
		centerCol = ColorSequence.new(keys)
	end
	-- Note: root is rotated +90° around Y, so local X is forward(-Z) and local Z is right(+X)
	addRibbon(root, Vector3.new(-2.8, 0, -2.4), Vector3.new(-2.8, 0.25, -2.4), wingCol)
	addRibbon(root, Vector3.new(-2.8, 0, 2.4), Vector3.new(-2.8, 0.25, 2.4), wingCol)
	addRibbon(root, Vector3.new(-3.2, -0.35, 0), Vector3.new(-3.2, 0.35, 0), centerCol)

	-- Ablative Plating cyan nose shield shimmer (Row 224)
	local ablativeShieldPart = makePart(
		"AblativeShieldShimmer",
		Vector3.new(2.5, 2.5, 2.8),
		Color3.fromRGB(56, 224, 255),
		Enum.Material.ForceField,
		folder,
		Enum.PartType.Ball
	)
	ablativeShieldPart.Transparency = 1

	-- Deploying air-brake flaps (Row 134)
	local flaps: { { part: Part, side: number } } = {}
	for _, side in { -1, 1 } do
		local flap = makePart(
			if side < 0 then "AirBrakeL" else "AirBrakeR",
			Vector3.new(0.18, 1.35, 1.4),
			Color3.fromRGB(251, 191, 36),
			Enum.Material.Metal,
			folder
		)
		table.insert(flaps, { part = flap, side = side })
	end

	-- Layered Volumetric Thruster Plume: white-hot inner cone + translucent outer flame + shock diamonds (Rows 127, 135)
	local flameInner = makePart(
		"ThrusterInnerCore",
		Vector3.new(1.8, 0.42, 0.42),
		Color3.fromRGB(255, 252, 232),
		Enum.Material.Neon,
		folder,
		Enum.PartType.Cylinder
	)
	flameInner.Transparency = 0.15

	local flameOuter = makePart(
		"ThrusterOuterPlume",
		Vector3.new(3.2, 0.92, 0.92),
		Color3.fromRGB(255, 146, 36),
		Enum.Material.Neon,
		folder,
		Enum.PartType.Cylinder
	)
	flameOuter.Transparency = 0.56

	local shockRings: { Part } = {}
	for i = 1, 3 do
		local ring = makePart(
			"AfterburnerShock_" .. tostring(i),
			Vector3.new(0.18, 1.15 - i * 0.15, 1.15 - i * 0.15),
			Color3.fromRGB(112, 226, 255),
			Enum.Material.Neon,
			folder,
			Enum.PartType.Cylinder
		)
		ring.Transparency = 1
		table.insert(shockRings, ring)
	end

	local flameEmitter = Instance.new("ParticleEmitter")
	flameEmitter.Name = "FlameEmbers"
	flameEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 162)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(252, 128, 28)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 34, 18)),
	})
	flameEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	flameEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.72),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	flameEmitter.Lifetime = NumberRange.new(0.16, 0.30)
	flameEmitter.Rate = 42
	flameEmitter.Speed = NumberRange.new(14, 24)
	flameEmitter.EmissionDirection = Enum.NormalId.Left
	flameEmitter.LightEmission = 0.55
	flameEmitter.Parent = flameOuter

	local smokeEmitter = Instance.new("ParticleEmitter")
	smokeEmitter.Name = "SmokeTrail"
	smokeEmitter.Color = ColorSequence.new(Color3.fromRGB(224, 230, 238))
	smokeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	smokeEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 2.2),
	})
	smokeEmitter.Lifetime = NumberRange.new(0.35, 0.68)
	smokeEmitter.Rate = 24
	smokeEmitter.Speed = NumberRange.new(6, 12)
	smokeEmitter.EmissionDirection = Enum.NormalId.Left
	smokeEmitter.Parent = flameOuter

	-- Blue reverse-thrust puffs when AIR-BRAKE is held (Row 134)
	local reversePuffEmitter = Instance.new("ParticleEmitter")
	reversePuffEmitter.Name = "AirBrakeReversePuffs"
	reversePuffEmitter.Color = ColorSequence.new(Color3.fromRGB(96, 224, 255))
	reversePuffEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	reversePuffEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1.5),
	})
	reversePuffEmitter.Lifetime = NumberRange.new(0.18, 0.32)
	reversePuffEmitter.Rate = 30
	reversePuffEmitter.Speed = NumberRange.new(12, 22)
	reversePuffEmitter.Enabled = false
	reversePuffEmitter.Parent = root

	-- Live cosmetic wear emitters (Row 138)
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
	sputterEmitter.Color = ColorSequence.new(Color3.fromRGB(38, 40, 48))
	sputterEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	sputterEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 2.4),
	})
	sputterEmitter.Lifetime = NumberRange.new(0.25, 0.50)
	sputterEmitter.Rate = 18
	sputterEmitter.Speed = NumberRange.new(8, 16)
	sputterEmitter.Enabled = false
	sputterEmitter.Parent = flameOuter

	-- Ground-skim dust wake when flying within 10 studs of road (Row 150)
	local groundDustPart = makePart(
		"GroundSkimDustHost",
		Vector3.new(2, 0.5, 2),
		Color3.fromRGB(185, 175, 158),
		Enum.Material.SmoothPlastic,
		folder
	)
	groundDustPart.Transparency = 1
	local groundDustEmitter = Instance.new("ParticleEmitter")
	groundDustEmitter.Color = ColorSequence.new(Color3.fromRGB(198, 188, 170))
	groundDustEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	groundDustEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(1, 3.2),
	})
	groundDustEmitter.Lifetime = NumberRange.new(0.3, 0.6)
	groundDustEmitter.Rate = 26
	groundDustEmitter.Speed = NumberRange.new(6, 14)
	groundDustEmitter.Enabled = false
	groundDustEmitter.Parent = groundDustPart

	-- Crisp translucent 3D Aiming Reticle projected 45 studs ahead of rocket nose (v2.3 Row 129)
	local reticlePart = makePart(
		"AimReticle",
		Vector3.new(0.14, 3.2, 3.2),
		Color3.fromRGB(96, 226, 255),
		Enum.Material.Neon,
		folder,
		Enum.PartType.Cylinder
	)
	reticlePart.Transparency = 0.68

	-- Core Lock lock-on bracket indicator (v2.3 Row 173)
	local coreLockPart = makePart(
		"CoreLockBracket",
		Vector3.new(5.5, 5.5, 5.5),
		Color3.fromRGB(56, 232, 168),
		Enum.Material.ForceField,
		folder
	)
	coreLockPart.Transparency = 1

	-- Soft dark translucent drop-shadow on road below + subtle warning ring only <15 studs (v2.3 Row 128)
	local shadowPart = makePart(
		"DropShadow",
		Vector3.new(0.12, 5.4, 5.4),
		Color3.fromRGB(12, 16, 24),
		Enum.Material.SmoothPlastic,
		folder,
		Enum.PartType.Cylinder
	)
	shadowPart.Transparency = 0.56

	local altWarnRing = makePart(
		"LowAltRing",
		Vector3.new(0.14, 6.8, 6.8),
		Color3.fromRGB(239, 68, 68),
		Enum.Material.Neon,
		folder,
		Enum.PartType.Cylinder
	)
	altWarnRing.Transparency = 1

	-- Localized reactive boundary shimmer patch fading in within 15 studs of boundary (Row 179)
	local boundaryShimmer = makePart(
		"BoundaryShimmer",
		Vector3.new(0.25, 18, 24),
		Color3.fromRGB(56, 189, 248),
		Enum.Material.ForceField,
		folder
	)
	boundaryShimmer.Transparency = 1

	-- Wind-streak speed lines around perimeter when flying >100 m/s (Row 144)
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
	windEmitter.Size = NumberSequence.new(0.16)
	windEmitter.Lifetime = NumberRange.new(0.22, 0.38)
	windEmitter.Rate = 24
	windEmitter.Speed = NumberRange.new(75, 115)
	windEmitter.EmissionDirection = Enum.NormalId.Back
	windEmitter.Parent = windPart

	return {
		folder = folder,
		model = model,
		root = root,
		nose = nose,
		baseNoseColor = noseColor,
		ablativeShieldPart = ablativeShieldPart,
		flameInner = flameInner,
		flameOuter = flameOuter,
		shockRings = shockRings,
		flameEmitter = flameEmitter,
		smokeEmitter = smokeEmitter,
		reversePuffEmitter = reversePuffEmitter,
		lightSmokeEmitter = lightSmokeEmitter,
		sparkEmitter = sparkEmitter,
		damageSmokeEmitter = damageSmokeEmitter,
		sputterEmitter = sputterEmitter,
		groundDustPart = groundDustPart,
		groundDustEmitter = groundDustEmitter,
		flaps = flaps,
		reticlePart = reticlePart,
		coreLockPart = coreLockPart,
		shadowPart = shadowPart,
		altWarnRing = altWarnRing,
		boundaryShimmer = boundaryShimmer,
		windPart = windPart,
		windEmitter = windEmitter,
		noseGlowTimer = 0,
		behaviorPulseTimer = 0,
		destroyed = false,
	}
end

function RocketVisuals.triggerNoseGlow(rig: RocketRig)
	rig.noseGlowTimer = 1.2
end

function RocketVisuals.triggerBehaviorPulse(rig: RocketRig)
	rig.behaviorPulseTimer = 0.65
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
	camCFrame: CFrame,
	glidingEmpty: boolean?,
	ablativeReady: boolean?,
	coreLockWorldPos: Vector3?
)
	if rig.destroyed then
		return
	end

	-- Slight nose-wobble during 0% fuel glide phase (Row 147)
	local wobblePitch = if glidingEmpty == true
		then math.sin(os.clock() * 14) * math.rad(4.5)
		else 0
	local wobbleRoll = if glidingEmpty == true then math.cos(os.clock() * 11) * math.rad(6.0) else 0
	local rocketCF = CFrame.new(rocketPos)
		* CFrame.Angles(pitchRad + wobblePitch, yawRad, rollRad + wobbleRoll)
	RocketVisuals.pivotModularChassis(rig.model, rig.root, rocketCF)

	-- Ablative Plating cyan nose shield shimmer until consumed (Row 224)
	if ablativeReady == true then
		rig.ablativeShieldPart.CFrame = rocketCF * CFrame.new(0, 0, -4.0)
		rig.ablativeShieldPart.Transparency = 0.62 + math.sin(os.clock() * 6) * 0.12
	else
		rig.ablativeShieldPart.Transparency = 1
	end

	-- Deploying air-brake flaps + blue reverse-thrust puffs (Row 134)
	local flapAngle = if airBrake then math.rad(54) else math.rad(5)
	for _, entry in rig.flaps do
		local side = entry.side
		entry.part.CFrame = rocketCF
			* CFrame.new(side * (1.15 + if airBrake then 0.38 else 0), 0.1, 0.7)
			* CFrame.Angles(0, -side * flapAngle, 0)
	end
	rig.reversePuffEmitter.Enabled = airBrake

	-- Layered Volumetric Thruster Plume & Afterburner Shock Diamonds (Rows 127, 135)
	local isAfterburner = throttleNorm > 1.15 and not airBrake and glidingEmpty ~= true
	local flameLen = if glidingEmpty == true
		then 0.4
		elseif airBrake then 0.85
		else 2.2 + math.clamp(throttleNorm, 0, 1.65) * 2.4
	local flameRad = if airBrake then 0.38 else 0.74 + math.clamp(throttleNorm, 0, 1.65) * 0.16
	if sputterActive and (math.floor(os.clock() * 14) % 2 == 0) then
		flameLen *= 0.35
	end
	rig.flameInner.Size = Vector3.new(flameLen * 0.62, flameRad * 0.48, flameRad * 0.48)
	rig.flameInner.CFrame = rocketCF
		* CFrame.new(0, 0, 3.8 + flameLen * 0.31)
		* CFrame.Angles(0, math.rad(90), 0)
	rig.flameInner.Transparency = if glidingEmpty == true then 0.92 else 0.14

	rig.flameOuter.Size = Vector3.new(flameLen, flameRad, flameRad)
	rig.flameOuter.CFrame = rocketCF
		* CFrame.new(0, 0, 3.8 + flameLen * 0.5)
		* CFrame.Angles(0, math.rad(90), 0)
	rig.flameOuter.Transparency = if glidingEmpty == true
		then 0.95
		elseif airBrake then 0.72
		else 0.54
	rig.flameOuter.Color = if isAfterburner
		then Color3.fromRGB(88, 212, 255)
		elseif airBrake then Color3.fromRGB(234, 88, 12)
		else Color3.fromRGB(255, 148, 36)

	for idx, ring in rig.shockRings do
		if isAfterburner then
			ring.CFrame = rocketCF
				* CFrame.new(0, 0, 4.4 + idx * 1.15)
				* CFrame.Angles(0, math.rad(90), 0)
			ring.Transparency = 0.25 + idx * 0.18
		else
			ring.Transparency = 1
		end
	end

	rig.flameEmitter.Rate = if glidingEmpty == true
		then 4
		elseif airBrake then 10
		elseif isAfterburner then 68
		else 40
	rig.smokeEmitter.Rate = if airBrake then 8 elseif isAfterburner then 36 else 22

	-- Live cosmetic wear & Tier Behavior glow pulse (Rows 138, 148)
	rig.lightSmokeEmitter.Enabled = hullRatio < 0.66 and hullRatio >= 0.33
	rig.sparkEmitter.Enabled = hullRatio < 0.33
	rig.damageSmokeEmitter.Enabled = hullRatio < 0.33
	rig.sputterEmitter.Enabled = sputterActive
	if rig.behaviorPulseTimer > 0 then
		rig.behaviorPulseTimer = math.max(0, rig.behaviorPulseTimer - dt)
		local pAlpha = math.clamp(rig.behaviorPulseTimer / 0.65, 0, 1)
		rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(96, 255, 224), pAlpha)
	elseif rig.noseGlowTimer > 0 then
		rig.noseGlowTimer = math.max(0, rig.noseGlowTimer - dt)
		local alpha = math.clamp(rig.noseGlowTimer / 1.2, 0, 1)
		rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(255, 45, 25), alpha)
	else
		rig.nose.Color = rig.baseNoseColor
	end

	-- 3D Aiming Reticle projected 45 studs ahead of nose (Row 129)
	rig.reticlePart.CFrame = rocketCF * CFrame.new(0, 0, -45) * CFrame.Angles(0, math.rad(90), 0)

	-- Core Lock target bracket when air-braking near a Core (Row 173)
	if coreLockWorldPos ~= nil then
		rig.coreLockPart.CFrame = CFrame.new(coreLockWorldPos)
			* CFrame.Angles(0, os.clock() * 2.5, 0)
		rig.coreLockPart.Transparency = 0.35
	else
		rig.coreLockPart.Transparency = 1
	end

	-- Soft dark drop-shadow on road + thin altitude warning ring ONLY <15 studs (Row 128)
	local alt = math.max(0, rocketPos.Y)
	local shadowDiam = math.clamp(4.4 + alt * 0.08, 4.4, 9.0)
	rig.shadowPart.Size = Vector3.new(0.12, shadowDiam, shadowDiam)
	rig.shadowPart.CFrame = CFrame.new(rocketPos.X, 0.25, rocketPos.Z)
		* CFrame.Angles(0, 0, math.rad(90))
	rig.shadowPart.Transparency = math.clamp(0.46 + alt * 0.008, 0.46, 0.82)

	if alt <= 15 then
		local warnT = math.clamp(1 - alt / 15, 0, 1)
		rig.altWarnRing.CFrame = CFrame.new(rocketPos.X, 0.30, rocketPos.Z)
			* CFrame.Angles(0, 0, math.rad(90))
		rig.altWarnRing.Color = if alt <= 7
			then Color3.fromRGB(239, 68, 68)
			else Color3.fromRGB(249, 115, 22)
		rig.altWarnRing.Transparency = 0.72 - warnT * 0.42
	else
		rig.altWarnRing.Transparency = 1
	end

	-- Ground-skim dust wake when within 10 studs of road at high speed (Row 150)
	rig.groundDustPart.CFrame = CFrame.new(rocketPos.X, 0.8, rocketPos.Z + 3)
	rig.groundDustEmitter.Enabled = (alt <= 10 and speed >= 45)

	-- Wind-streak speed lines around perimeter when flying >100 m/s (Row 144)
	rig.windPart.CFrame = camCFrame * CFrame.new(0, 0, -28)
	rig.windEmitter.Enabled = speed >= 80
	rig.windEmitter.Rate = math.clamp((speed - 75) * 1.1, 0, 68)
	rig.windEmitter.Speed = NumberRange.new(speed * 1.15, speed * 1.5)
end

-- Localized reactive boundary shimmer when within 15 studs of flight walls/ceiling (Row 179)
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

function RocketVisuals.setWrecked(rig: RocketRig)
	if rig.destroyed then
		return
	end
	rig.flameInner.Transparency = 1
	rig.flameOuter.Transparency = 1
	for _, ring in rig.shockRings do
		ring.Transparency = 1
	end
	rig.flameEmitter.Enabled = false
	rig.smokeEmitter.Enabled = false
	rig.reversePuffEmitter.Enabled = false
	rig.lightSmokeEmitter.Enabled = false
	rig.sputterEmitter.Enabled = false
	rig.groundDustEmitter.Enabled = false
	rig.sparkEmitter.Enabled = true
	rig.damageSmokeEmitter.Enabled = true
	rig.damageSmokeEmitter.Rate = 40
	rig.reticlePart.Transparency = 1
	rig.coreLockPart.Transparency = 1
	rig.ablativeShieldPart.Transparency = 1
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
