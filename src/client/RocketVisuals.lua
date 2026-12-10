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
local FlightFeel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FlightFeel"))
local Landscape = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Landscape"))
local PickupJuice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickupJuice"))
local ReticleHud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ReticleHud"))
local MobilePerf = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MobilePerf"))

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
	boundaryHexCells: { Part },
	windPart: Part,
	windEmitter: ParticleEmitter,
	noseGlowTimer: number,
	behaviorPulseTimer: number,
	-- FP4 Section 8: nose tip (ignition glow), thruster light, reticle cross,
	-- behavior ring, sonic cone, ground sparks, launch/crash/brake state.
	noseTip: Part,
	flameLight: PointLight,
	groundSparkEmitter: ParticleEmitter,
	behaviorRing: Part,
	behaviorKind: string,
	brakeDeploy: number,
	sonicTimer: number,
	sonicWasMach: boolean,
	launchBoostTimer: number,
	wrecked: boolean,
	reticleBarH: Part,
	reticleBarV: Part,
	wingTipLedL: Part,
	wingTipLedR: Part,
	wingTipLedOffsetX: number,
	wingTipLedOffsetZ: number,
	updraftArrowGui: BillboardGui,
	coreLockSmoothPos: Vector3?,
	sonicCone: Part,
	-- FP5 items 104/108: Thermal Surge ribbons + Vectored rear fins.
	thermalRibbonL: Part,
	thermalRibbonR: Part,
	vectorFinL: Part,
	vectorFinR: Part,
	vectorFinTop: Part,
	-- FP5 item 192: equipped trail drives thruster flame colors.
	flameTrailId: string,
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
	-- FP5 item 258: decorative MeshParts use Box collision fidelity to
	-- minimize physics memory (complex rocket meshes take Hull below).
	-- All current rocket parts are primitive Parts with CanCollide=false,
	-- so this guard is a no-op until a MeshPart chassis lands.
	if p:IsA("MeshPart") then
		p.CollisionFidelity = Enum.CollisionFidelity.Box
	end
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
): (Color3, Enum.Material, Color3, CosmeticShop.SkinVisualDef?)
	-- FP4 rows 195/214: cosmetic skins are palette/material/decal layers
	-- from CosmeticShop over the SAME modular chassis. The fittings below
	-- (armor, boosters, warhead fins, stabilizers) are built regardless of
	-- skin, so a skin purchase can never hide track morphing.
	local shopVis = CosmeticShop.skinVisual(skin)
	if shopVis ~= nil then
		return Color3.fromRGB(shopVis.bodyRgb[1], shopVis.bodyRgb[2], shopVis.bodyRgb[3]),
			SKIN_MATERIALS[shopVis.material] or Enum.Material.Metal,
			Color3.fromRGB(shopVis.accentRgb[1], shopVis.accentRgb[2], shopVis.accentRgb[3]),
			shopVis
	end
	if skin == "gold" then
		return Color3.fromRGB(246, 198, 42), Enum.Material.Metal, Color3.fromRGB(255, 245, 200), nil
	elseif skin == "chrome" then
		return Color3.fromRGB(220, 230, 242), Enum.Material.Metal, Color3.fromRGB(56, 208, 255), nil
	elseif skin == "hazard_stripe" then
		return Color3.fromRGB(246, 184, 24),
			Enum.Material.SmoothPlastic,
			Color3.fromRGB(24, 26, 32),
			nil
	elseif skin == "daily_apex_carbon" then
		return Color3.fromRGB(34, 38, 48), Enum.Material.Metal, Color3.fromRGB(252, 212, 44), nil
	elseif skin == "condemn_crimson" then
		return Color3.fromRGB(168, 26, 54), Enum.Material.Metal, Color3.fromRGB(252, 212, 44), nil
	end
	if morph.chassisTier == 0 then
		return Color3.fromRGB(194, 150, 98),
			Enum.Material.Cardboard,
			Color3.fromRGB(218, 52, 48),
			nil
	elseif morph.chassisTier == 1 then
		return Color3.fromRGB(164, 176, 192), Enum.Material.Metal, Color3.fromRGB(234, 118, 24), nil
	elseif morph.chassisTier == 2 then
		return Color3.fromRGB(216, 224, 236),
			Enum.Material.SmoothPlastic,
			Color3.fromRGB(36, 198, 255),
			nil
	elseif morph.chassisTier == 3 then
		return Color3.fromRGB(92, 104, 122),
			Enum.Material.DiamondPlate,
			Color3.fromRGB(246, 168, 32),
			nil
	else
		return Color3.fromRGB(232, 238, 248), Enum.Material.Metal, Color3.fromRGB(56, 212, 255), nil
	end
end

-- Shared modular Tier 0–4 rocket builder used by BOTH Garage ViewportFrame & live Flight (Rows 53, 54, 126, 139)
function RocketVisuals.buildModularChassis(
	parent: Instance,
	morph: TrackSystem.MorphDescriptor,
	skin: string,
	condemnLevel: number,
	-- FP5 item 176: equipped Nose Art decal (stamps onto ANY tier/skin).
	equippedDecal: string?
): (Model, Part, Part, Color3, Part)
	local model = Instance.new("Model")
	model.Name = "RocketModel"
	model.Parent = parent

	local bodyColor, bodyMat, accentColor, skinVis = resolveSkinPalette(morph, skin)
	-- FP5 item 181: layered-material fallbacks when no shop visual exists.
	local stripeMat = if skinVis ~= nil
		then SKIN_MATERIALS[skinVis.stripeMaterial] or Enum.Material.SmoothPlastic
		else Enum.Material.Neon
	local ventMat = if skinVis ~= nil
		then SKIN_MATERIALS[skinVis.ventMaterial] or Enum.Material.Neon
		else Enum.Material.Neon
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
	-- FP5 item 258: the fuselage is the complex rocket mesh, so a
	-- MeshPart fuselage would take Hull fidelity (not Box).
	if root:IsA("MeshPart") then
		root.CollisionFidelity = Enum.CollisionFidelity.Hull
	end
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
			stripeMat,
			CFrame.new(0, fuseDiam * 0.48, 0.1)
		)
	end

	-- FP4 row 195: per-skin decal fittings (material contrast layers).
	-- These bolt ON TOP of the shared chassis; no morph fitting is ever
	-- skipped for any skin (row 214).
	if skin == "gold" then
		-- FP5 item 182: subtle dark-carbon trim collars so Solid Gold reads
		-- as a metallic trophy, never a flat yellow crayon.
		for i, zOff in { -(fuseLen * 0.5 - 0.7), fuseLen * 0.34 } do
			addChild(
				"GoldCarbonTrim_" .. tostring(i),
				Vector3.new(0.42, fuseDiam + 0.18, fuseDiam + 0.18),
				if skinVis ~= nil
					then Color3.fromRGB(skinVis.trimRgb[1], skinVis.trimRgb[2], skinVis.trimRgb[3])
					else Color3.fromRGB(26, 28, 34),
				SKIN_MATERIALS[if skinVis ~= nil then skinVis.trimMaterial else "DiamondPlate"]
					or Enum.Material.DiamondPlate,
				CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
	elseif skin == "magma_lava" then
		-- FP5 item 183: dark cracked obsidian armor plates over glowing
		-- orange fissures (trim/plate colors from the layered skin spec).
		for i, zOff in { -1.0, 0.6 } do
			addChild(
				"ObsidianPlate_" .. tostring(i),
				Vector3.new(0.5, fuseDiam + 0.2, fuseDiam + 0.2),
				if skinVis ~= nil and skinVis.plateRgb ~= nil
					then Color3.fromRGB(
						(skinVis.plateRgb :: { number })[1],
						(skinVis.plateRgb :: { number })[2],
						(skinVis.plateRgb :: { number })[3]
					)
					else Color3.fromRGB(18, 16, 20),
				Enum.Material.DiamondPlate,
				CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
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
		-- FP5 item 185: crisp painted shark teeth (5 rotated white wedges)
		-- along the nose cone over olive/gray fighter-jet paneling.
		for i = 1, 5 do
			addChild(
				"SharkTeeth_" .. tostring(i),
				Vector3.new(0.26, 0.46, 0.2),
				Color3.fromRGB(250, 252, 255),
				Enum.Material.SmoothPlastic,
				CFrame.new(-0.6 + (i - 1) * 0.3, -fuseDiam * 0.44, -(fuseLen * 0.5 - 0.4))
					* CFrame.Angles(0, 0, math.rad(45))
			)
		end
		for i, zOff in { -0.6, 0.9, 2.0 } do
			addChild(
				"SharkPanelLine_" .. tostring(i),
				Vector3.new(0.14, fuseDiam + 0.1, fuseDiam + 0.1),
				if skinVis ~= nil
					then Color3.fromRGB(skinVis.trimRgb[1], skinVis.trimRgb[2], skinVis.trimRgb[3])
					else Color3.fromRGB(70, 78, 66),
				Enum.Material.Metal,
				CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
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

	-- FP5 item 114: Tier 5 Prestige/Apex trophy chassis (post-CONDEMN):
	-- a gold trophy ring + crown fin no other tier wears.
	if tier >= 5 then
		addChild(
			"PrestigeTrophyRing",
			Vector3.new(0.5, fuseDiam + 0.42, fuseDiam + 0.42),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Neon,
			CFrame.new(0, 0, -0.4) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
		addChild(
			"PrestigeCrownFin",
			Vector3.new(0.22, 1.5, 1.6),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Metal,
			CFrame.new(0, fuseDiam * 0.5 + 0.85, fuseLen * 0.30)
		)
		addChild(
			"PrestigeApexTrim",
			Vector3.new(0.4, fuseDiam + 0.3, fuseDiam + 0.3),
			Color3.fromRGB(190, 120, 255),
			Enum.Material.Neon,
			CFrame.new(0, 0, fuseLen * 0.30) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	end

	-- Glass canopy (FP5 item 181: tinted per-skin canopy layer)
	addChild(
		"GlassCanopy",
		Vector3.new(fuseDiam * 0.56, fuseDiam * 0.46, 1.55),
		if skinVis ~= nil
			then Color3.fromRGB(skinVis.canopyRgb[1], skinVis.canopyRgb[2], skinVis.canopyRgb[3])
			else Color3.fromRGB(96, 228, 255),
		if skinVis ~= nil
			then SKIN_MATERIALS[skinVis.canopyMaterial] or Enum.Material.Glass
			else Enum.Material.Glass,
		CFrame.new(0, fuseDiam * 0.42, -1.45),
		Enum.PartType.Ball
	)

	-- Tapered stepped Nose Cone (Tier 1 brass, Tier 3 heavy ramming prow, Warhead glowing tip)
	local noseColor = if morph.warheadTipScale >= 1.25
		then Color3.fromRGB(255, 136, 36) -- FP5 item 184: Chrome Stealth wears a reflective silver-chrome nose.

		elseif skin == "chrome_stealth" then Color3.fromRGB(225, 235, 245)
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
	local noseTip = addChild(
		"NoseTip",
		Vector3.new(noseRad * 0.62, noseRad * 0.62, noseRad * 0.85),
		noseColor,
		noseMat,
		CFrame.new(0, 0, -(fuseLen * 0.5 + 1.85)),
		Enum.PartType.Ball
	)

	-- FP5 item 176: Nose Art decal stamps cleanly onto ANY rocket tier /
	-- skin (a thin decal collar just behind the nose cone + a kind glyph).
	local decalVis = if equippedDecal ~= nil and equippedDecal ~= ""
		then CosmeticShop.decalVisual(equippedDecal :: string)
		else nil
	if decalVis ~= nil then
		local decalZ = -(fuseLen * 0.5 - 0.55)
		addChild(
			"NoseArtDecalBand",
			Vector3.new(0.55, fuseDiam + 0.16, fuseDiam + 0.16),
			Color3.fromRGB(decalVis.rgb[1], decalVis.rgb[2], decalVis.rgb[3]),
			Enum.Material.SmoothPlastic,
			CFrame.new(0, 0, decalZ) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
		if decalVis.kind == "teeth" then
			for i = 1, 5 do
				addChild(
					"NoseArtDecalTooth_" .. tostring(i),
					Vector3.new(0.24, 0.42, 0.18),
					Color3.fromRGB(250, 252, 255),
					Enum.Material.SmoothPlastic,
					CFrame.new(-0.55 + (i - 1) * 0.27, -fuseDiam * 0.46, decalZ)
						* CFrame.Angles(0, 0, math.rad(45))
				)
			end
		elseif decalVis.kind == "bolt" then
			for i, off in { { -0.3, 0.35 }, { 0.05, -0.1 }, { 0.35, -0.55 } } do
				addChild(
					"NoseArtDecalBolt_" .. tostring(i),
					Vector3.new(0.2, 0.62, 0.16),
					Color3.fromRGB(
						decalVis.accentRgb[1],
						decalVis.accentRgb[2],
						decalVis.accentRgb[3]
					),
					Enum.Material.Neon,
					CFrame.new(off[1], fuseDiam * 0.5 + off[2] * 0.4, decalZ)
						* CFrame.Angles(0, 0, math.rad(if i == 2 then 30 else -25))
				)
			end
		elseif decalVis.kind == "bullseye" then
			for i, scale in { 1.0, 0.62, 0.3 } do
				addChild(
					"NoseArtDecalRing_" .. tostring(i),
					Vector3.new(0.16, (fuseDiam + 0.24) * scale, (fuseDiam + 0.24) * scale),
					if i == 2
						then Color3.fromRGB(
							decalVis.accentRgb[1],
							decalVis.accentRgb[2],
							decalVis.accentRgb[3]
						)
						else Color3.fromRGB(decalVis.rgb[1], decalVis.rgb[2], decalVis.rgb[3]),
					Enum.Material.SmoothPlastic,
					CFrame.new(0, 0, decalZ + (i - 1) * 0.18) * CFrame.Angles(0, math.rad(90), 0),
					Enum.PartType.Cylinder
				)
			end
		elseif decalVis.kind == "stripes" then
			for i = 1, 4 do
				addChild(
					"NoseArtDecalStripe_" .. tostring(i),
					Vector3.new(0.2, fuseDiam + 0.2, fuseDiam + 0.2),
					if i % 2 == 1
						then Color3.fromRGB(
							decalVis.accentRgb[1],
							decalVis.accentRgb[2],
							decalVis.accentRgb[3]
						)
						else Color3.fromRGB(decalVis.rgb[1], decalVis.rgb[2], decalVis.rgb[3]),
					Enum.Material.SmoothPlastic,
					CFrame.new(0, 0, decalZ + (i - 2.5) * 0.22)
						* CFrame.Angles(0, math.rad(90), math.rad(20)),
					Enum.PartType.Cylinder
				)
			end
		elseif decalVis.kind == "burst" then
			for i = 1, 6 do
				local ang = (i - 1) * (math.pi / 3)
				addChild(
					"NoseArtDecalSpike_" .. tostring(i),
					Vector3.new(0.18, 0.7, 0.16),
					Color3.fromRGB(
						decalVis.accentRgb[1],
						decalVis.accentRgb[2],
						decalVis.accentRgb[3]
					),
					Enum.Material.Neon,
					CFrame.new(
						math.cos(ang) * fuseDiam * 0.62,
						math.sin(ang) * fuseDiam * 0.62,
						decalZ
					) * CFrame.Angles(0, 0, ang + math.pi / 2)
				)
			end
		elseif decalVis.kind == "skull" then
			addChild(
				"NoseArtDecalSkull",
				Vector3.new(fuseDiam * 0.7, fuseDiam * 0.62, 0.3),
				Color3.fromRGB(decalVis.accentRgb[1], decalVis.accentRgb[2], decalVis.accentRgb[3]),
				Enum.Material.SmoothPlastic,
				CFrame.new(0, fuseDiam * 0.4, decalZ + 0.1),
				Enum.PartType.Ball
			)
			for i, zOff in { -0.45, 0.45 } do
				addChild(
					"NoseArtDecalFlame_" .. tostring(i),
					Vector3.new(0.22, 0.8, 0.18),
					Color3.fromRGB(decalVis.rgb[1], decalVis.rgb[2], decalVis.rgb[3]),
					Enum.Material.Neon,
					CFrame.new(zOff, fuseDiam * 0.62, decalZ + 0.25)
						* CFrame.Angles(0, 0, math.rad(zOff * 40))
				)
			end
		end
	end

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
				ventMat,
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
	local finColor = if skinVis ~= nil and skinVis.wingRgb ~= nil
		then Color3.fromRGB(
			(skinVis.wingRgb :: { number })[1],
			(skinVis.wingRgb :: { number })[2],
			(skinVis.wingRgb :: { number })[3]
		)
		elseif morph.guidanceStabilizers >= 2 then Color3.fromRGB(36, 198, 255)
		elseif tier >= 3 then Color3.fromRGB(246, 118, 24)
		else Color3.fromRGB(220, 46, 46)
	-- FP4 row 218: sleek swept fins (was a 10-stud flat plank span at Tier 4);
	-- FlightFeel.wingSpanFor mirrors this exact formula for ribbons/samples.
	local wingSpan = 1.15 + tier * 0.2 + morph.guidanceStabilizers * 0.14
	local sweepDeg = FlightFeel.wingSweepDeg(tier) -- row 218: tier silhouettes -8..32 deg
	for _, side in { -1, 1 } do
		addChild(
			if side < 0 then "WingL" else "WingR",
			Vector3.new(wingSpan, 0.18, 2.1),
			finColor,
			if tier >= 2 then Enum.Material.Metal else Enum.Material.SmoothPlastic,
			CFrame.new(side * (fuseDiam * 0.5 + wingSpan * 0.42), -0.08, fuseLen * 0.32)
				* CFrame.Angles(0, -side * math.rad(sweepDeg), 0)
		)
	end
	-- FP4 row 218: dark metal leading-edge trim + glowing wingtip pods
	for _, side in { -1, 1 } do
		addChild(
			if side < 0 then "WingTrimL" else "WingTrimR",
			Vector3.new(wingSpan * 0.96, 0.1, 0.28),
			Color3.fromRGB(38, 44, 58),
			Enum.Material.Metal,
			CFrame.new(side * (fuseDiam * 0.5 + wingSpan * 0.42), 0.06, fuseLen * 0.32 - 0.82)
				* CFrame.Angles(0, -side * math.rad(sweepDeg), 0)
		)
		if tier >= 2 or morph.guidanceStabilizers >= 2 then
			addChild(
				if side < 0 then "WingTipPodL" else "WingTipPodR",
				Vector3.new(1.15, 0.42, 0.42),
				accentColor,
				Enum.Material.Neon,
				CFrame.new(side * (fuseDiam * 0.5 + wingSpan * 0.88), -0.08, fuseLen * 0.32 + 0.55)
					* CFrame.Angles(0, math.rad(90), 0),
				Enum.PartType.Cylinder
			)
		end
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

	-- FP5 item 113: one unmistakable colored band per track so any hub
	-- bystander reads the build axis in a second (Engine orange rear,
	-- Hull cyan mid, Warhead red front, Guidance green tail). Each band
	-- bolts on with its own track's morph threshold and never overlaps
	-- another track's fittings.
	if nozzleCount >= 2 then
		addChild(
			"EngineBand",
			Vector3.new(0.42, fuseDiam + 0.2, fuseDiam + 0.2),
			Color3.fromRGB(255, 150, 40),
			Enum.Material.Neon,
			CFrame.new(0, 0, fuseLen * 0.22) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	end
	if morph.hullArmorPlates >= 1 then
		addChild(
			"HullBand",
			Vector3.new(0.42, fuseDiam + 0.2, fuseDiam + 0.2),
			Color3.fromRGB(56, 224, 255),
			Enum.Material.Neon,
			CFrame.new(0, 0, 0.4) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	end
	if payloadFinCount > 0 then
		addChild(
			"WarheadBand",
			Vector3.new(0.42, fuseDiam + 0.2, fuseDiam + 0.2),
			Color3.fromRGB(255, 70, 60),
			Enum.Material.Neon,
			CFrame.new(0, 0, -fuseLen * 0.30) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	end
	if morph.guidanceStabilizers >= 2 then
		addChild(
			"GuidanceBand",
			Vector3.new(0.42, fuseDiam + 0.2, fuseDiam + 0.2),
			Color3.fromRGB(70, 230, 150),
			Enum.Material.Neon,
			CFrame.new(0, 0, fuseLen * 0.40) * CFrame.Angles(0, math.rad(90), 0),
			Enum.PartType.Cylinder
		)
	end

	-- Condemn Prestige Aura Halo (Row 141)
	-- FP5 item 266: the aura light only spawns when the shared flight
	-- light plan (thruster + aura, cap 4) grants it a slot.
	local chassisLightPlan = MobilePerf.lightPlan({
		thruster = true,
		aura = condemnLevel > 0,
		explosions = 0,
		orbs = 0,
	})
	if chassisLightPlan.aura then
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
		auraPe.Rate = math.max(6, CosmeticShop.condemnAuraVisual(condemnLevel).emberRatePerSec)
		auraPe.Speed = NumberRange.new(2, 5)
		auraPe.LightEmission = 0.85
		auraPe.Parent = root
		-- FP5 item 195: escalating aura layers by Condemn level (Lv1 gold
		-- sparks are the ember emitter above; Lv2+ orbit rings, Lv3+
		-- wingtip halos, Lv5+ prismatic lightning arcs bolt on here).
		local auraVis = CosmeticShop.condemnAuraVisual(condemnLevel)
		for ri = 1, auraVis.orbitRingCount do
			addChild(
				"CondemnOrbitRing_" .. tostring(ri),
				Vector3.new(0.22, fuseDiam + 1.1 + ri * 0.5, fuseDiam + 1.1 + ri * 0.5),
				Color3.fromRGB(auraVis.rgb[1], auraVis.rgb[2], auraVis.rgb[3]),
				Enum.Material.Neon,
				CFrame.new(0, 0, -1.4 + ri * 1.3)
					* CFrame.Angles(0, math.rad(90), math.rad(ri * 12)),
				Enum.PartType.Cylinder
			)
		end
		if auraVis.wingtipHaloCount > 0 then
			for _, side in { -1, 1 } do
				addChild(
					if side < 0 then "CondemnWingtipHaloL" else "CondemnWingtipHaloR",
					Vector3.new(1.15, 1.15, 1.15),
					Color3.fromRGB(255, 140, 40),
					Enum.Material.Neon,
					CFrame.new(
						side * (fuseDiam * 0.5 + wingSpan * 0.88),
						-0.08,
						fuseLen * 0.32 + 0.55
					),
					Enum.PartType.Ball
				)
			end
		end
		for ai = 1, auraVis.lightningArcCount do
			local ang = (ai - 1) * (math.pi * 2 / math.max(1, auraVis.lightningArcCount))
			addChild(
				"CondemnLightningArc_" .. tostring(ai),
				Vector3.new(0.16, 1.3, 0.16),
				Color3.fromRGB(auraVis.accentRgb[1], auraVis.accentRgb[2], auraVis.accentRgb[3]),
				Enum.Material.Neon,
				CFrame.new(
					math.cos(ang) * (fuseDiam * 0.75),
					math.sin(ang) * (fuseDiam * 0.75),
					-(fuseLen * 0.5 - 0.3)
				) * CFrame.Angles(math.rad(24), 0, ang)
			)
		end
		-- FP4 row 244: faint glowing CONDEMN helix wrapping the fuselage
		for hi, hoff in FlightFeel.condemnHelixOffsets(16, fuseLen * 0.72, fuseDiam * 0.62) do
			addChild(
				"CondemnHelix_" .. tostring(hi),
				Vector3.new(0.34, 0.34, 0.34),
				if hi % 2 == 0 then Color3.fromRGB(252, 212, 44) else Color3.fromRGB(190, 120, 255),
				Enum.Material.Neon,
				CFrame.new(hoff.x, hoff.y, hoff.z),
				Enum.PartType.Ball
			)
		end
	end

	return model, root, nose, noseColor, noseTip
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
	equippedTrail: string?,
	-- FP5 item 176: equipped Nose Art decal stamps the live rocket too.
	equippedDecal: string?
): RocketRig
	local safeLevels = levels or TrackSystem.defaultLevels()
	local morph = TrackSystem.computeMorph(safeLevels)
	local skin = equippedSkin or ""
	local condemn = condemnLevel or 0

	local folder = Instance.new("Folder")
	folder.Name = "ClientFlightRocket"
	folder.Parent = Workspace

	local model, root, nose, noseColor, noseTipPart =
		RocketVisuals.buildModularChassis(folder, morph, skin, condemn, equippedDecal or "")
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
			NumberSequenceKeypoint.new(0, FlightFeel.RIBBON_TAPER_START),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		tr.Lifetime = FlightFeel.RIBBON_LIFETIME_SECONDS -- row 239: finite tapered ribbons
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
	-- FP4 row 239: ribbons attach AT the actual wingtips (tier-aware) and
	-- taper out over their finite lifetime instead of stiff laser beams.
	local ribbonFuseLen = 6.2 + morph.chassisTier * 0.55
	local ribbonFuseDiam = (1.65 + morph.chassisTier * 0.14) * math.min(1.25, morph.engineTankScale)
	local ribbonTip = FlightFeel.wingTipOffsetX(
		morph.chassisTier,
		morph.guidanceStabilizers,
		ribbonFuseDiam
	) * 0.9
	local ribbonTailX = -(ribbonFuseLen * 0.34)
	addRibbon(
		root,
		Vector3.new(ribbonTailX, 0, -ribbonTip),
		Vector3.new(ribbonTailX, 0.28, -ribbonTip),
		wingCol
	)
	addRibbon(
		root,
		Vector3.new(ribbonTailX, 0, ribbonTip),
		Vector3.new(ribbonTailX, 0.28, ribbonTip),
		wingCol
	)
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

	-- FP4 row 217: plasma-core light so the nozzle interior glows instead
	-- of reading as a dark drainpipe from the dorsal chase camera.
	-- FP5 item 266: this thruster light plus the optional condemn aura
	-- are the flight rig's whole dynamic-light budget
	-- (MobilePerf.MAX_FLIGHT_LIGHTS = 4, see MobilePerf.lightPlan);
	-- no other PointLights spawn on the rig.
	local flameLight = Instance.new("PointLight")
	flameLight.Color = Color3.fromRGB(255, 170, 70)
	flameLight.Range = 11
	flameLight.Brightness = 1.4
	flameLight.Parent = flameInner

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
	-- FP5 item 103: five glowing blue-white shock diamonds trail the nozzle
	-- whenever the Afterburner tier holds Throttle at full song.
	for i = 1, 5 do
		local ring = makePart(
			"AfterburnerShock_" .. tostring(i),
			Vector3.new(0.18, 1.2 - i * 0.13, 1.2 - i * 0.13),
			Color3.fromRGB(190, 235, 255),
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

	-- FP4 row 237: spark wake layered on the dust at higher skim speeds.
	local groundSparkEmitter = Instance.new("ParticleEmitter")
	groundSparkEmitter.Name = "GroundSkimSparks"
	groundSparkEmitter.Color = ColorSequence.new(Color3.fromRGB(255, 214, 110))
	groundSparkEmitter.Size = NumberSequence.new(0.3)
	groundSparkEmitter.Lifetime = NumberRange.new(0.18, 0.34)
	groundSparkEmitter.Rate = 20
	groundSparkEmitter.Speed = NumberRange.new(10, 20)
	groundSparkEmitter.SpreadAngle = Vector2.new(70, 70)
	groundSparkEmitter.LightEmission = 0.8
	groundSparkEmitter.Enabled = false
	groundSparkEmitter.Parent = groundDustPart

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

	-- FP4 row 222: crisp cross bars over the reticle disc (surgical aim).
	local reticleBarH = makePart(
		"AimReticleBarH",
		Vector3.new(3.6, 0.2, 0.2),
		Color3.fromRGB(150, 240, 255),
		Enum.Material.Neon,
		folder
	)
	reticleBarH.Transparency = 0.5
	local reticleBarV = makePart(
		"AimReticleBarV",
		Vector3.new(0.2, 3.6, 0.2),
		Color3.fromRGB(150, 240, 255),
		Enum.Material.Neon,
		folder
	)
	reticleBarV.Transparency = 0.5

	-- Core Lock lock-on bracket indicator (v2.3 Row 173)
	local coreLockPart = makePart(
		"CoreLockBracket",
		Vector3.new(5.5, 5.5, 5.5),
		Color3.fromRGB(56, 232, 168),
		Enum.Material.ForceField,
		folder
	)
	coreLockPart.Transparency = 1

	-- FP5 item 11: wingtip LED balls (diegetic hull/fuel status lamps).
	local wingTipLedL = makePart(
		"WingTipLedL",
		Vector3.new(0.55, 0.55, 0.55),
		Color3.fromRGB(74, 222, 128),
		Enum.Material.Neon,
		folder,
		Enum.PartType.Ball
	)
	wingTipLedL.Transparency = 0.25
	local wingTipLedR = makePart(
		"WingTipLedR",
		Vector3.new(0.55, 0.55, 0.55),
		Color3.fromRGB(74, 222, 128),
		Enum.Material.Neon,
		folder,
		Enum.PartType.Ball
	)
	wingTipLedR.Transparency = 0.25

	-- FP5 item 21: green up-arrow floating beside the rocket in updrafts.
	local updraftArrowGui = Instance.new("BillboardGui")
	updraftArrowGui.Name = "UpdraftArrow"
	updraftArrowGui.Size = UDim2.fromOffset(44, 44)
	updraftArrowGui.StudsOffset = Vector3.new(4.5, 2.5, 0)
	updraftArrowGui.Enabled = false
	updraftArrowGui.Parent = root
	local updraftArrowLabel = Instance.new("TextLabel")
	updraftArrowLabel.Name = "Arrow"
	updraftArrowLabel.Size = UDim2.fromScale(1, 1)
	updraftArrowLabel.BackgroundTransparency = 1
	updraftArrowLabel.Font = Enum.Font.Arcade
	updraftArrowLabel.Text = "▲"
	updraftArrowLabel.TextColor3 = Color3.fromRGB(74, 255, 140)
	updraftArrowLabel.TextSize = 30
	updraftArrowLabel.Parent = updraftArrowGui

	-- FP4 row 236: expanding shockwave pulse ring (hidden until fired).
	local behaviorRing = makePart(
		"BehaviorPulseRing",
		Vector3.new(3, 3, 3),
		Color3.fromRGB(96, 255, 224),
		Enum.Material.Neon,
		folder,
		Enum.PartType.Ball
	)
	behaviorRing.Transparency = 1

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
	-- FP4 row 247: the contact patch is a localized 4x3 hex-cell grid
	-- (Landscape.BOUNDARY_HEX_COLS x ROWS), invisible past 15 studs.
	local boundaryHexCells: { Part } = {}
	for rowI = 1, Landscape.BOUNDARY_HEX_ROWS do
		for colI = 1, Landscape.BOUNDARY_HEX_COLS do
			local cell = makePart(
				"BoundaryHexCell_" .. tostring(rowI) .. "_" .. tostring(colI),
				Vector3.new(0.25, 5.2, 5.2),
				Color3.fromRGB(56, 189, 248),
				Enum.Material.ForceField,
				folder,
				Enum.PartType.Cylinder
			)
			cell.Transparency = 1
			table.insert(boundaryHexCells, cell)
		end
	end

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

	-- FP5 item 104: Thermal Surge cyan airflow ribbons wrapping the wings
	-- for 3 seconds after an Updraft ride (shown by update()).
	local thermalRibbonL = makePart(
		"ThermalSurgeRibbonL",
		Vector3.new(3.4, 0.14, 0.5),
		Color3.fromRGB(80, 255, 240),
		Enum.Material.Neon,
		folder
	)
	thermalRibbonL.Transparency = 1
	local thermalRibbonR = makePart(
		"ThermalSurgeRibbonR",
		Vector3.new(3.4, 0.14, 0.5),
		Color3.fromRGB(80, 255, 240),
		Enum.Material.Neon,
		folder
	)
	thermalRibbonR.Transparency = 1

	-- FP5 item 108: articulating Vectored rear fins (steer-driven in
	-- update() via FlightFeel.vectorFinDeflectionRad).
	local vectorFinL = makePart(
		"VectorFinL",
		Vector3.new(1.15, 0.14, 0.95),
		Color3.fromRGB(56, 224, 255),
		Enum.Material.Metal,
		folder
	)
	vectorFinL.Transparency = 1
	local vectorFinR = makePart(
		"VectorFinR",
		Vector3.new(1.15, 0.14, 0.95),
		Color3.fromRGB(56, 224, 255),
		Enum.Material.Metal,
		folder
	)
	vectorFinR.Transparency = 1
	local vectorFinTop = makePart(
		"VectorFinTop",
		Vector3.new(0.14, 1.3, 0.95),
		Color3.fromRGB(56, 224, 255),
		Enum.Material.Metal,
		folder
	)
	vectorFinTop.Transparency = 1

	-- FP4 row 240: brief sonic-boom vapor cone at the nose on Mach crossing.
	local sonicCone = makePart(
		"SonicBoomCone",
		Vector3.new(3.0, 3.4, 3.4),
		Color3.fromRGB(245, 250, 255),
		Enum.Material.ForceField,
		folder,
		Enum.PartType.Cylinder
	)
	sonicCone.Transparency = 1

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
		boundaryHexCells = boundaryHexCells,
		windPart = windPart,
		windEmitter = windEmitter,
		noseTip = noseTipPart,
		flameLight = flameLight,
		groundSparkEmitter = groundSparkEmitter,
		behaviorRing = behaviorRing,
		behaviorKind = "",
		brakeDeploy = 0,
		sonicTimer = 0,
		sonicWasMach = false,
		launchBoostTimer = 0,
		wrecked = false,
		wingTipLedL = wingTipLedL,
		wingTipLedR = wingTipLedR,
		wingTipLedOffsetX = FlightFeel.wingTipOffsetX(
			morph.chassisTier,
			morph.guidanceStabilizers,
			ribbonFuseDiam
		),
		wingTipLedOffsetZ = ribbonFuseLen * 0.32 + 0.55,
		updraftArrowGui = updraftArrowGui,
		coreLockSmoothPos = nil,
		reticleBarH = reticleBarH,
		reticleBarV = reticleBarV,
		sonicCone = sonicCone,
		thermalRibbonL = thermalRibbonL,
		thermalRibbonR = thermalRibbonR,
		flameTrailId = equippedTrail or "",
		vectorFinL = vectorFinL,
		vectorFinR = vectorFinR,
		vectorFinTop = vectorFinTop,
		noseGlowTimer = 0,
		behaviorPulseTimer = 0,
		destroyed = false,
	}
end

function RocketVisuals.triggerNoseGlow(rig: RocketRig)
	rig.noseGlowTimer = 1.2
end

function RocketVisuals.triggerBehaviorPulse(rig: RocketRig, kind: string?)
	-- FP4 row 236: kind selects the flash (ablative cyan nose, shockwave
	-- ring, ignition orange tip, core-lock bracket snap).
	rig.behaviorKind = kind or "shockwave"
	rig.behaviorPulseTimer = FlightFeel.behaviorPulseDuration(rig.behaviorKind)
end

-- FP4 row 229: launch-pad blast-off boost (flame/smoke surge for 1s).
function RocketVisuals.setLaunching(rig: RocketRig)
	if rig.destroyed then
		return
	end
	rig.launchBoostTimer = FlightFeel.LAUNCH_TAKEOFF_SECONDS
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
	coreLockWorldPos: Vector3?,
	afterburnerUnlocked: boolean?,
	fuelRatio: number?,
	inUpdraft: boolean?,
	-- FP5 items 30/37: ground-effect dust gate and stall buffet wobble.
	groundEffectActive: boolean?,
	stallBuffetActive: boolean?,
	-- FP5 items 104/108: Thermal Surge ribbons + Vectored fin articulation.
	thermalSurgeActive: boolean?,
	vectoredUnlocked: boolean?
)
	if rig.destroyed then
		return
	end

	-- Slight nose-wobble during 0% fuel glide phase (Row 147)
	local wobblePitch = if glidingEmpty == true
		then FlightFeel.glideWobblePitchRad(os.clock())
		else 0
	local wobbleRoll = if glidingEmpty == true then FlightFeel.glideWobbleRollRad(os.clock()) else 0
	-- FP5 item 37: stall buffet wing wobble near the air-brake floor.
	if stallBuffetActive == true then
		wobblePitch += math.sin(os.clock() * 26) * math.rad(2.5)
		wobbleRoll += math.cos(os.clock() * 22) * math.rad(3.5)
	end
	local rocketCF = CFrame.new(rocketPos)
		* CFrame.Angles(pitchRad + wobblePitch, yawRad, rollRad + wobbleRoll)
	RocketVisuals.pivotModularChassis(rig.model, rig.root, rocketCF)

	if rig.launchBoostTimer > 0 then
		rig.launchBoostTimer = math.max(0, rig.launchBoostTimer - dt)
	end

	-- FP4 row 230: a wrecked rig only smolders during the crash beat;
	-- update() must never relight its flame or reticle.
	if rig.wrecked then
		rig.flameInner.Transparency = 1
		rig.flameOuter.Transparency = 1
		rig.flameLight.Brightness = 0
		rig.flameEmitter.Enabled = false
		rig.smokeEmitter.Enabled = false
		rig.reversePuffEmitter.Enabled = false
		rig.lightSmokeEmitter.Enabled = false
		rig.sputterEmitter.Enabled = false
		rig.sparkEmitter.Enabled = true
		rig.damageSmokeEmitter.Enabled = true
		rig.groundDustEmitter.Enabled = false
		rig.groundSparkEmitter.Enabled = false
		rig.windEmitter.Enabled = false
		rig.reticlePart.Transparency = 1
		rig.reticleBarH.Transparency = 1
		rig.reticleBarV.Transparency = 1
		rig.wingTipLedL.Transparency = 1
		rig.wingTipLedR.Transparency = 1
		rig.updraftArrowGui.Enabled = false
		rig.sonicCone.Transparency = 1
		rig.behaviorRing.Transparency = 1
		rig.thermalRibbonL.Transparency = 1
		rig.thermalRibbonR.Transparency = 1
		rig.vectorFinL.Transparency = 1
		rig.vectorFinR.Transparency = 1
		rig.vectorFinTop.Transparency = 1
		return
	end

	-- Ablative Plating cyan nose shield shimmer until consumed (Row 224)
	if ablativeReady == true then
		rig.ablativeShieldPart.CFrame = rocketCF * CFrame.new(0, 0, -4.0)
		rig.ablativeShieldPart.Transparency = PickupJuice.ablativeShimmerTransparency(os.clock()) -- row 303
	else
		rig.ablativeShieldPart.Transparency = 1
	end

	-- Deploying air-brake flaps + blue reverse-thrust puffs (Row 134)
	-- FP4 row 228: flaps travel smoothly (0.14s deploy) not a hard snap.
	rig.brakeDeploy = FlightFeel.brakeDeployStep(rig.brakeDeploy, airBrake, dt)
	local flapAngle = FlightFeel.brakeFlapAngleRad(rig.brakeDeploy)
	for _, entry in rig.flaps do
		local side = entry.side
		entry.part.CFrame = rocketCF
			* CFrame.new(side * (1.15 + rig.brakeDeploy * 0.38), 0.1, 0.7)
			* CFrame.Angles(0, -side * flapAngle, 0)
	end
	rig.reversePuffEmitter.Enabled = airBrake

	-- Layered Volumetric Thruster Plume & Afterburner Shock Diamonds (Rows 127, 135)
	local isAfterburner = FlightFeel.afterburnerActive(throttleNorm, airBrake, glidingEmpty == true)
		and afterburnerUnlocked ~= false
	local flameLen = if glidingEmpty == true
		then 0.4
		elseif airBrake then 0.85
		else 2.2 + math.clamp(throttleNorm, 0, 1.65) * 2.4
	local flameRad = if airBrake then 0.38 else 0.74 + math.clamp(throttleNorm, 0, 1.65) * 0.16
	if rig.launchBoostTimer > 0 then
		flameLen *= 1.3 -- row 229 launch blast surge
	end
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
	-- FP5 item 192: trail-tied nozzle flame (Plasma cyan / Magma crimson-
	-- orange / Rainbow cycling prism) under the Afterburner override.
	if not isAfterburner and not airBrake and glidingEmpty ~= true then
		local flameVis = CosmeticShop.thrusterFlameForTrail(rig.flameTrailId, os.clock() % 1)
		rig.flameOuter.Color =
			Color3.fromRGB(flameVis.outerRgb[1], flameVis.outerRgb[2], flameVis.outerRgb[3])
		rig.flameInner.Color =
			Color3.fromRGB(flameVis.innerRgb[1], flameVis.innerRgb[2], flameVis.innerRgb[3])
		rig.flameLight.Color =
			Color3.fromRGB(flameVis.lightRgb[1], flameVis.lightRgb[2], flameVis.lightRgb[3])
	end

	for idx, ring in rig.shockRings do
		if isAfterburner then
			ring.CFrame = rocketCF
				* CFrame.new(0, 0, 4.2 + idx * 0.85)
				* CFrame.Angles(0, math.rad(90), 0)
			ring.Transparency = 0.16 + idx * 0.12
		else
			ring.Transparency = 1
		end
	end

	local launchBoost = rig.launchBoostTimer > 0
	local baseFlameRate: number
	if glidingEmpty == true then
		baseFlameRate = 4
	elseif airBrake then
		baseFlameRate = 10
	elseif isAfterburner then
		baseFlameRate = 68
	else
		baseFlameRate = 40
	end
	rig.flameEmitter.Rate = if launchBoost then baseFlameRate * 1.8 else baseFlameRate
	rig.smokeEmitter.Rate = (if airBrake then 8 elseif isAfterburner then 36 else 22)
		* (if launchBoost then 2.0 else 1.0)
	rig.flameLight.Brightness = if glidingEmpty == true
		then 0.15
		elseif isAfterburner then 2.2
		else 1.4

	-- Live cosmetic wear & Tier Behavior glow pulse (Rows 138, 148)
	-- FP4 row 233: progressive damage bands from FlightFeel (66/33 hull, 15 fuel).
	local dmgVis = FlightFeel.damageVisualState(
		hullRatio,
		fuelRatio or (if sputterActive then FlightFeel.SPUTTER_FUEL_RATIO else 1)
	)
	rig.lightSmokeEmitter.Enabled = dmgVis.whiteSmoke
	rig.sparkEmitter.Enabled = dmgVis.sparks
	rig.damageSmokeEmitter.Enabled = dmgVis.darkSmoke
	rig.sputterEmitter.Enabled = dmgVis.sputterPuffs or sputterActive
	if rig.behaviorPulseTimer > 0 then
		rig.behaviorPulseTimer = math.max(0, rig.behaviorPulseTimer - dt)
		local pulseDur = math.max(0.05, FlightFeel.behaviorPulseDuration(rig.behaviorKind))
		local pAlpha = math.clamp(rig.behaviorPulseTimer / pulseDur, 0, 1)
		local grow = 1 - pAlpha
		if rig.behaviorKind == "ignition" then
			-- Row 236: glowing orange tip on Ignition
			rig.noseTip.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(255, 140, 30), pAlpha)
			rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(255, 170, 60), pAlpha * 0.7)
		elseif rig.behaviorKind == "shockwave" then
			-- Row 236: expanding pulse ring on Shockwave
			rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(96, 255, 224), pAlpha)
			local ringSize = 3 + grow * 13
			rig.behaviorRing.Size = Vector3.new(ringSize, ringSize, ringSize)
			rig.behaviorRing.CFrame = rocketCF * CFrame.new(0, 0, -5)
			rig.behaviorRing.Transparency = grow * 0.75
		elseif rig.behaviorKind == "ablative" then
			-- Row 236: cyan nose flash + shield shimmer on Ablative absorb
			rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(96, 255, 224), pAlpha)
			rig.ablativeShieldPart.CFrame = rocketCF * CFrame.new(0, 0, -4.0)
			rig.ablativeShieldPart.Transparency = 0.68 - pAlpha * 0.3
		elseif rig.behaviorKind == "core_lock" then
			-- Row 236: lock-on snap flash (bracket pops in its step below)
			rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(80, 255, 170), pAlpha)
		else
			rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(96, 255, 224), pAlpha)
		end
	elseif rig.noseGlowTimer > 0 then
		rig.noseGlowTimer = math.max(0, rig.noseGlowTimer - dt)
		local alpha = math.clamp(rig.noseGlowTimer / 1.2, 0, 1)
		rig.nose.Color = rig.baseNoseColor:Lerp(Color3.fromRGB(255, 45, 25), alpha)
		rig.noseTip.Color = rig.baseNoseColor
	else
		rig.nose.Color = rig.baseNoseColor
		rig.noseTip.Color = rig.baseNoseColor
		rig.behaviorRing.Transparency = 1
	end
	-- FP4 row 222: 3D Aiming Reticle 45 studs ahead, aligned with the
	-- nose flight vector, with crisp cross bars.
	local reticleCF = rocketCF * CFrame.new(0, 0, -FlightFeel.RETICLE_DISTANCE_STUDS)
	rig.reticlePart.CFrame = reticleCF * CFrame.Angles(0, math.rad(90), 0)
	rig.reticleBarH.CFrame = reticleCF
	rig.reticleBarV.CFrame = reticleCF
	-- FP5 item 11: wingtip LEDs (solid green healthy, blinking amber
	-- under 33% hull, rapid red strobe under 15% fuel).
	local ledFuel = fuelRatio or (if sputterActive then FlightFeel.SPUTTER_FUEL_RATIO else 1)
	local ledState = ReticleHud.wingtipLedState(hullRatio, ledFuel, os.clock())
	local ledColor = Color3.fromRGB(ledState.rgb[1], ledState.rgb[2], ledState.rgb[3])
	local ledTransp = if ledState.on then 0.25 else 0.92
	rig.wingTipLedL.Color = ledColor
	rig.wingTipLedL.Transparency = ledTransp
	rig.wingTipLedR.Color = ledColor
	rig.wingTipLedR.Transparency = ledTransp
	rig.wingTipLedL.CFrame = rocketCF
		* CFrame.new(-rig.wingTipLedOffsetX, -0.08, rig.wingTipLedOffsetZ)
	rig.wingTipLedR.CFrame = rocketCF
		* CFrame.new(rig.wingTipLedOffsetX, -0.08, rig.wingTipLedOffsetZ)
	-- FP5 item 21: green up-arrow beside the rocket inside updrafts.
	rig.updraftArrowGui.Enabled = ReticleHud.updraftArrowVisible(inUpdraft == true)

	-- Core Lock target bracket; row 236 snap-pops while the pulse lives.
	local lockSnap = rig.behaviorKind == "core_lock" and rig.behaviorPulseTimer > 0
	if coreLockWorldPos ~= nil then
		-- FP5 item 20: diamond bracket smoothly snaps onto the core.
		if
			rig.coreLockSmoothPos == nil
			or (coreLockWorldPos - rig.coreLockSmoothPos).Magnitude > 90
		then
			rig.coreLockSmoothPos = coreLockWorldPos
		else
			rig.coreLockSmoothPos =
				rig.coreLockSmoothPos:Lerp(coreLockWorldPos, math.clamp(dt * 10, 0, 1))
		end
		rig.coreLockPart.CFrame = CFrame.new(rig.coreLockSmoothPos :: Vector3)
			* CFrame.Angles(0, os.clock() * 2.5, math.rad(45))
		if lockSnap then
			local snapScale = 1.5
				- (
						1
						- math.clamp(
							rig.behaviorPulseTimer / FlightFeel.behaviorPulseDuration("core_lock"),
							0,
							1
						)
					)
					* 0.5
			local snapSize = 5.5 * snapScale
			rig.coreLockPart.Size = Vector3.new(snapSize, snapSize, snapSize)
		else
			rig.coreLockPart.Size = Vector3.new(5.5, 5.5, 5.5)
		end
		rig.coreLockPart.Transparency = 0.35
	elseif lockSnap then
		rig.coreLockPart.CFrame = reticleCF
		rig.coreLockPart.Size = Vector3.new(4.5, 4.5, 4.5)
		rig.coreLockPart.Transparency = 0.45
	else
		rig.coreLockSmoothPos = nil
		rig.coreLockPart.Transparency = 1
	end

	-- FP4 row 219: soft drop-shadow; red ring only within 12 studs.
	local alt = math.max(0, rocketPos.Y)
	local shadowDiam = math.clamp(4.4 + alt * 0.08, 4.4, 9.0)
	rig.shadowPart.Size = Vector3.new(0.12, shadowDiam, shadowDiam)
	rig.shadowPart.CFrame = CFrame.new(rocketPos.X, 0.25, rocketPos.Z)
		* CFrame.Angles(0, 0, math.rad(90))
	rig.shadowPart.Transparency = math.clamp(0.46 + alt * 0.008, 0.46, 0.82)
	local altWarn = FlightFeel.altWarnState(alt)
	if altWarn.visible then
		rig.altWarnRing.CFrame = CFrame.new(rocketPos.X, 0.30, rocketPos.Z)
			* CFrame.Angles(0, 0, math.rad(90))
		rig.altWarnRing.Color = if altWarn.isRed
			then Color3.fromRGB(239, 68, 68)
			else Color3.fromRGB(249, 115, 22)
		rig.altWarnRing.Transparency = altWarn.transparency
	else
		rig.altWarnRing.Transparency = 1
	end

	-- FP4 row 237: ground-skim dust + spark wake near the road.
	rig.groundDustPart.CFrame = CFrame.new(rocketPos.X, 0.8, rocketPos.Z + 3)
	rig.groundDustEmitter.Enabled = groundEffectActive == true
		or FlightFeel.groundSkimActive(alt, speed)
	rig.groundSparkEmitter.Enabled = FlightFeel.groundSkimSparkActive(alt, speed)

	-- FP4 row 240: brief sonic-boom vapor cone crossing Mach 1+
	-- with Afterburner unlocked (true when the server says so).
	local machNow = FlightFeel.sonicBoomActive(
		speed,
		throttleNorm,
		airBrake,
		glidingEmpty == true,
		afterburnerUnlocked == true
	)
	if machNow and not rig.sonicWasMach then
		rig.sonicTimer = 0.4
	end
	rig.sonicWasMach = machNow
	if rig.sonicTimer > 0 then
		rig.sonicTimer = math.max(0, rig.sonicTimer - dt)
		local coneGrow = (0.4 - rig.sonicTimer) / 0.4
		local coneSize = 2.4 + coneGrow * 3.2
		rig.sonicCone.Size = Vector3.new(3.0 + coneGrow * 2.0, coneSize, coneSize)
		rig.sonicCone.CFrame = rocketCF
			* CFrame.new(0, 0, -(5.2 + coneGrow * 1.5))
			* CFrame.Angles(0, math.rad(90), 0)
		rig.sonicCone.Transparency = 0.25 + coneGrow * 0.6
	else
		rig.sonicCone.Transparency = 1
	end

	-- FP5 item 104: cyan Thermal Surge ribbons wrap the wings while the
	-- 3s post-Updraft surge burns.
	if thermalSurgeActive == true then
		local pulse = 0.30 + 0.12 * math.sin(os.clock() * 18)
		rig.thermalRibbonL.CFrame = rocketCF
			* CFrame.new(-rig.wingTipLedOffsetX * 0.55, 0.35, rig.wingTipLedOffsetZ - 0.4)
			* CFrame.Angles(0, math.rad(24), math.rad(12))
		rig.thermalRibbonR.CFrame = rocketCF
			* CFrame.new(rig.wingTipLedOffsetX * 0.55, 0.35, rig.wingTipLedOffsetZ - 0.4)
			* CFrame.Angles(0, -math.rad(24), -math.rad(12))
		rig.thermalRibbonL.Transparency = pulse
		rig.thermalRibbonR.Transparency = pulse
	else
		rig.thermalRibbonL.Transparency = 1
		rig.thermalRibbonR.Transparency = 1
	end

	-- FP5 item 108: Vectored rear fins visibly articulate as you steer
	-- left/right (roll) and up/down (pitch) in third person.
	if vectoredUnlocked == true then
		local finYaw, finPitch = FlightFeel.vectorFinDeflectionRad(rollRad, pitchRad)
		rig.vectorFinL.CFrame = rocketCF
			* CFrame.new(-1.7, 0, 3.1)
			* CFrame.Angles(finPitch, finYaw, -finYaw * 0.7)
		rig.vectorFinR.CFrame = rocketCF
			* CFrame.new(1.7, 0, 3.1)
			* CFrame.Angles(finPitch, -finYaw, finYaw * 0.7)
		rig.vectorFinTop.CFrame = rocketCF
			* CFrame.new(0, 1.55, 3.1)
			* CFrame.Angles(-finPitch, 0, finYaw * 0.5)
		rig.vectorFinL.Transparency = 0.15
		rig.vectorFinR.Transparency = 0.15
		rig.vectorFinTop.Transparency = 0.15
	else
		rig.vectorFinL.Transparency = 1
		rig.vectorFinR.Transparency = 1
		rig.vectorFinTop.Transparency = 1
	end

	-- FP4 row 226: wind-streak speed lines only above 100 m/s.
	rig.windPart.CFrame = camCFrame * CFrame.new(0, 0, -28)
	rig.windEmitter.Enabled = speed >= FlightFeel.SPEED_LINE_MIN_SPEED
	rig.windEmitter.Rate = math.clamp((speed - 75) * 1.1, 0, 68)
	rig.windEmitter.Speed = NumberRange.new(speed * 1.15, speed * 1.5)
end
-- FP4 row 247: localized reactive boundary shimmer -- a hex-grid patch
-- that fades in only within ~15 studs of the side/ceiling contact point
-- (zero full-length glass tunnel). Dimensions/transparency from Landscape.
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
	local function placeCells(
		ceiling: boolean,
		cx: number,
		cy: number,
		cz: number,
		color: Color3,
		transp: number
	)
		for idx, cell in rig.boundaryHexCells do
			local rowI = math.floor((idx - 1) / Landscape.BOUNDARY_HEX_COLS)
			local colI = (idx - 1) % Landscape.BOUNDARY_HEX_COLS
			local offA = (colI - (Landscape.BOUNDARY_HEX_COLS - 1) * 0.5) * 6.5
			local offB = (rowI - (Landscape.BOUNDARY_HEX_ROWS - 1) * 0.5) * 6.0
			if ceiling then
				cell.CFrame = CFrame.new(cx + offA, cy, cz + offB)
					* CFrame.Angles(0, 0, math.rad(90))
			else
				cell.CFrame = CFrame.new(cx, cy + offB, cz + offA)
			end
			cell.Color = color
			cell.Transparency = transp
		end
	end
	local distWall = halfWidth - math.abs(localX)
	local distCeil = ceilingY - localY
	if distWall < Landscape.BOUNDARY_SHIMMER_DISTANCE then
		local t = FlightFeel.boundaryShimmerT(distWall)
		local wallSign = if localX >= 0 then 1 else -1
		local wallWorldX = worldPos.X + (wallSign * halfWidth - localX)
		local shimmerColor = Color3.fromRGB(56, 189, 248):Lerp(Color3.fromRGB(246, 118, 24), t)
		rig.boundaryShimmer.CFrame = CFrame.new(wallWorldX, worldPos.Y, worldPos.Z)
		rig.boundaryShimmer.Transparency = 1
		placeCells(
			false,
			wallWorldX,
			worldPos.Y,
			worldPos.Z,
			shimmerColor,
			Landscape.boundaryShimmerTransparency(distWall)
		)
	elseif distCeil < Landscape.BOUNDARY_SHIMMER_DISTANCE then
		local t = FlightFeel.boundaryShimmerT(distCeil)
		local shimmerColor = Color3.fromRGB(56, 189, 248):Lerp(Color3.fromRGB(246, 118, 24), t)
		rig.boundaryShimmer.CFrame = CFrame.new(worldPos.X, ceilingY, worldPos.Z)
		rig.boundaryShimmer.Transparency = 1
		placeCells(
			true,
			worldPos.X,
			ceilingY,
			worldPos.Z,
			shimmerColor,
			Landscape.boundaryShimmerTransparency(distCeil)
		)
	else
		for _, cell in rig.boundaryHexCells do
			cell.Transparency = 1
		end
		rig.boundaryShimmer.Transparency = 1
	end
end

function RocketVisuals.setWrecked(rig: RocketRig)
	if rig.destroyed then
		return
	end
	rig.wrecked = true -- FP4 row 230: update() smolders only from here on
	rig.flameLight.Brightness = 0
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
	rig.reticleBarH.Transparency = 1
	rig.reticleBarV.Transparency = 1
	rig.sonicCone.Transparency = 1
	rig.behaviorRing.Transparency = 1
	rig.groundSparkEmitter.Enabled = false
	rig.coreLockPart.Transparency = 1
	rig.wingTipLedL.Transparency = 1
	rig.wingTipLedR.Transparency = 1
	rig.updraftArrowGui.Enabled = false
	rig.ablativeShieldPart.Transparency = 1
	rig.boundaryShimmer.Transparency = 1
	for _, cell in rig.boundaryHexCells do
		cell.Transparency = 1
	end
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
