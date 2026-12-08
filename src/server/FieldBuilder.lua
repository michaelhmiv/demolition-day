--!strict
--[[
	FieldBuilder — instantiates procedural multi-story canyon segments,
	distinct 3D pickups/tankers/depots/explosives/cores, sleek holographic
	Distance Gates, wind-ribbon thermal updrafts, canyon road/strata/props,
	crack decals, 2s shrink-out debris (<=150 awake parts), and lighting/hub
	polish (Fix Pass 1: #12-#14, #18-#19, #55-#57, #62-#63, #65-#70, #74-#84, #99).
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local balance = require(game:GetService("ReplicatedStorage").Shared.balance)
local CanyonGenerator = require(game:GetService("ReplicatedStorage").Shared.CanyonGenerator)
local LaneLayout = require(game:GetService("ReplicatedStorage").Shared.LaneLayout)
local MetaSystem = require(game:GetService("ReplicatedStorage").Shared.MetaSystem)
local TrackSystem = require(game:GetService("ReplicatedStorage").Shared.TrackSystem)

type SegmentPlan = CanyonGenerator.SegmentPlan
type DistanceGate = MetaSystem.DistanceGate
type MorphDescriptor = TrackSystem.MorphDescriptor

local FieldBuilder = {}
local collisionGroupsReady = false
local worldLightingReady = false

export type UnanchorEntry = {
	part: BasePart,
	knockback: Vector3,
}

export type BuiltCourse = {
	courseIndex: number,
	folder: Folder,
	segmentFolders: { [number]: Folder? },
	partsByKey: { [string]: BasePart? },
	pickupsByKey: { [string]: Instance? },
	awakeCount: number,
	unanchorQueue: { UnanchorEntry },
	destroyed: boolean,
}

-- Configures Atmosphere, Skybox, ColorCorrection, Bloom, SunRays (#77, #78, #84)
-- and dresses the glowing Course of the Day Hub pad (#99).
function FieldBuilder.ensureWorldLightingAndHub()
	if worldLightingReady then
		return
	end
	worldLightingReady = true

	Lighting.ClockTime = 10.5
	Lighting.Brightness = 2.4
	Lighting.GlobalShadows = true
	Lighting.Ambient = Color3.fromRGB(92, 102, 122)
	Lighting.OutdoorAmbient = Color3.fromRGB(132, 146, 168)
	Lighting.FogEnd = 420
	Lighting.FogStart = 180

	if Lighting:FindFirstChild("CanyonAtmosphere") == nil then
		local atm = Instance.new("Atmosphere")
		atm.Name = "CanyonAtmosphere"
		atm.Density = 0.30
		atm.Offset = 0.18
		atm.Color = Color3.fromRGB(186, 214, 242)
		atm.Decay = Color3.fromRGB(142, 168, 206)
		atm.Glare = 0.25
		atm.Haze = 1.8
		atm.Parent = Lighting
	end

	if Lighting:FindFirstChild("CanyonSky") == nil then
		local sky = Instance.new("Sky")
		sky.Name = "CanyonSky"
		sky.CelestialBodiesShown = true
		sky.SunAngularSize = 18
		sky.StarCount = 1200
		sky.Parent = Lighting
	end

	if Lighting:FindFirstChild("CanyonColorCorrection") == nil then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "CanyonColorCorrection"
		cc.Brightness = 0.04
		cc.Contrast = 0.12
		cc.Saturation = 0.18
		cc.TintColor = Color3.fromRGB(255, 250, 242)
		cc.Parent = Lighting
	end

	if Lighting:FindFirstChild("CanyonBloom") == nil then
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "CanyonBloom"
		bloom.Intensity = 0.35
		bloom.Size = 20
		bloom.Threshold = 1.05
		bloom.Parent = Lighting
	end

	if Lighting:FindFirstChild("CanyonSunRays") == nil then
		local rays = Instance.new("SunRaysEffect")
		rays.Name = "CanyonSunRays"
		rays.Intensity = 0.12
		rays.Spread = 0.65
		rays.Parent = Lighting
	end

	-- Glowing Course of the Day launch pad in the Hub (#99)
	local hub = Workspace:FindFirstChild("Hub")
	if hub ~= nil and hub:FindFirstChild("CotDLaunchPad") == nil then
		local pad = Instance.new("Part")
		pad.Name = "CotDLaunchPad"
		pad.Anchored = true
		pad.CanCollide = true
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(1.4, 14, 14)
		pad.Color = Color3.fromRGB(249, 115, 22)
		pad.Material = Enum.Material.Neon
		pad.CFrame = CFrame.new(-22, 1.2, -16) * CFrame.Angles(0, 0, math.rad(90))
		pad.Parent = hub

		local bb = Instance.new("BillboardGui")
		bb.Name = "CotDPadSign"
		bb.Size = UDim2.fromOffset(220, 64)
		bb.StudsOffset = Vector3.new(0, 6.5, 0)
		bb.AlwaysOnTop = true
		bb.Parent = pad

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(16, 22, 36)
		lbl.BackgroundTransparency = 0.2
		lbl.Font = Enum.Font.GothamBold
		lbl.Text = "COURSE OF THE DAY\nDaily Top: 4,800m"
		lbl.TextColor3 = Color3.fromRGB(255, 212, 110)
		lbl.TextScaled = true
		lbl.Parent = bb
	end
end

function FieldBuilder.ensureCollisionGroups()
	FieldBuilder.ensureWorldLightingAndHub()
	if collisionGroupsReady then
		return
	end
	collisionGroupsReady = true
	local groups = balance.COLLISION_GROUPS
	for _, groupName in { groups.PROJECTILE, groups.STRUCTURE, groups.DEBRIS } do
		pcall(function()
			PhysicsService:RegisterCollisionGroup(groupName)
		end)
	end
	for groupA, row in balance.COLLISION_MATRIX do
		for groupB, collides in row do
			pcall(function()
				PhysicsService:CollisionGroupSetCollidable(groupA, groupB, collides)
			end)
		end
	end
end

local function materialEnumFromName(name: string): Enum.Material
	if name == "Glass" then
		return Enum.Material.Glass
	elseif name == "WoodPlanks" then
		return Enum.Material.WoodPlanks
	elseif name == "Concrete" then
		return Enum.Material.Brick
	elseif name == "Metal" then
		return Enum.Material.DiamondPlate
	end
	return Enum.Material.SmoothPlastic
end

local function getCourseFolder(courseIndex: number): Folder?
	local courses = Workspace:FindFirstChild("Courses")
	if courses == nil then
		return nil
	end
	local course = courses:FindFirstChild("Course_" .. tostring(courseIndex))
	if course ~= nil and course:IsA("Folder") then
		return course
	end
	return nil
end

function FieldBuilder.clearCourse(courseIndex: number)
	local course = getCourseFolder(courseIndex)
	if course == nil then
		return
	end
	local existing = course:FindFirstChild("ActiveRun")
	if existing ~= nil then
		existing:Destroy()
	end
end

function FieldBuilder.createCourseContainer(
	courseIndex: number,
	ownerUserId: number,
	seed: number
): BuiltCourse?
	local course = getCourseFolder(courseIndex)
	if course == nil then
		return nil
	end
	FieldBuilder.ensureCollisionGroups()
	FieldBuilder.clearCourse(courseIndex)

	local folder = Instance.new("Folder")
	folder.Name = "ActiveRun"
	folder:SetAttribute("OwnerUserId", ownerUserId)
	folder:SetAttribute("Seed", seed)
	folder.Parent = course

	return {
		courseIndex = courseIndex,
		folder = folder,
		segmentFolders = {},
		partsByKey = {},
		pickupsByKey = {},
		awakeCount = 0,
		unanchorQueue = {},
		destroyed = false,
	}
end

local function makeDecorPart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	parent: Instance,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	if transparency ~= nil then
		p.Transparency = transparency
	end
	p.Parent = parent
	return p
end

local function addBadgeSign(parent: BasePart, text: string, bgColor: Color3, textColor: Color3)
	local bb = Instance.new("BillboardGui")
	bb.Name = "PropLabel"
	bb.Size = UDim2.fromOffset(110, 32)
	bb.StudsOffset = Vector3.new(0, parent.Size.Y * 0.5 + 2.2, 0)
	bb.MaxDistance = 210
	bb.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = bgColor
	lbl.BackgroundTransparency = 0.15
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = text
	lbl.TextColor3 = textColor
	lbl.TextScaled = true
	lbl.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = lbl
end

-- Builds canyon road markings, layered matte cliff terraces & theme rim props (#75, #76, #79, #82)
local function buildCanyonDressing(segFolder: Folder, courseIndex: number, plan: SegmentPlan)
	local segLen = balance.SEGMENT_LENGTH_STUDS
	local zMid = -(plan.distanceStart + segLen * 0.5)
	local floorWorld = LaneLayout.toWorld(courseIndex, { 0, 0.05, zMid })
	local fx, fy, fz = floorWorld[1], floorWorld[2], floorWorld[3]

	-- Asphalt street + concrete sidewalks + dashed yellow lane markings (#76)
	makeDecorPart(
		"RoadAsphalt",
		Vector3.new(54, 0.3, segLen),
		CFrame.new(fx, fy, fz),
		Color3.fromRGB(48, 52, 60),
		Enum.Material.Asphalt,
		segFolder
	)
	for _, side in { -1, 1 } do
		makeDecorPart(
			if side < 0 then "SidewalkL" else "SidewalkR",
			Vector3.new(18, 0.5, segLen),
			CFrame.new(fx + side * 36, fy + 0.1, fz),
			Color3.fromRGB(118, 122, 128),
			Enum.Material.Concrete,
			segFolder
		)
	end
	for dash = -2, 2 do
		makeDecorPart(
			"LaneDash_" .. tostring(dash),
			Vector3.new(0.8, 0.35, 6.5),
			CFrame.new(fx, fy + 0.08, fz + dash * 13),
			Color3.fromRGB(245, 200, 48),
			Enum.Material.SmoothPlastic,
			segFolder
		)
	end

	-- Layered matte canyon cliff terraces & strata on both walls (#75, #82)
	local cliffColorLower = if plan.themeId == "downtown"
		then Color3.fromRGB(82, 88, 102)
		elseif plan.themeId == "construction" then Color3.fromRGB(122, 104, 86)
		else Color3.fromRGB(134, 102, 82)
	local cliffColorUpper = Color3.fromRGB(108, 86, 72)

	for _, side in { -1, 1 } do
		makeDecorPart(
			if side < 0 then "CliffLowerL" else "CliffLowerR",
			Vector3.new(14, 34, segLen + 2),
			CFrame.new(fx + side * 52, 17, fz),
			cliffColorLower,
			Enum.Material.Slate,
			segFolder
		)
		makeDecorPart(
			if side < 0 then "CliffUpperL" else "CliffUpperR",
			Vector3.new(20, 44, segLen + 2),
			CFrame.new(fx + side * 64, 46, fz),
			cliffColorUpper,
			Enum.Material.Rock,
			segFolder
		)

		-- Theme-specific non-colliding rim/street props (#56, #79)
		if plan.themeId == "suburbia" then
			makeDecorPart(
				"RimTreeTrunk_" .. tostring(side),
				Vector3.new(2.2, 8, 2.2),
				CFrame.new(fx + side * 41, 4, fz + side * 12),
				Color3.fromRGB(110, 74, 48),
				Enum.Material.Wood,
				segFolder
			)
			local canopy = makeDecorPart(
				"RimTreeTop_" .. tostring(side),
				Vector3.new(9, 9, 9),
				CFrame.new(fx + side * 41, 10.5, fz + side * 12),
				Color3.fromRGB(74, 156, 78),
				Enum.Material.Grass,
				segFolder
			)
			canopy.Shape = Enum.PartType.Ball
		elseif plan.themeId == "main_street" then
			makeDecorPart(
				"StreetLamp_" .. tostring(side),
				Vector3.new(0.8, 14, 0.8),
				CFrame.new(fx + side * 38, 7, fz),
				Color3.fromRGB(64, 72, 84),
				Enum.Material.Metal,
				segFolder
			)
			makeDecorPart(
				"LampGlow_" .. tostring(side),
				Vector3.new(2.4, 1.0, 1.6),
				CFrame.new(fx + side * 36.8, 14.2, fz),
				Color3.fromRGB(255, 224, 140),
				Enum.Material.Neon,
				segFolder
			)
		elseif plan.themeId == "construction" then
			makeDecorPart(
				"CraneMast_" .. tostring(side),
				Vector3.new(3.5, 42, 3.5),
				CFrame.new(fx + side * 44, 21, fz - 10),
				Color3.fromRGB(234, 179, 8),
				Enum.Material.Metal,
				segFolder
			)
		else
			-- Downtown / Landmark rim skyline silhouettes
			makeDecorPart(
				"SkylineBlock_" .. tostring(side),
				Vector3.new(16, 62, 26),
				CFrame.new(fx + side * 60, 52, fz),
				Color3.fromRGB(52, 62, 82),
				Enum.Material.SmoothPlastic,
				segFolder
			)
		end
	end
end

function FieldBuilder.buildSegment(built: BuiltCourse, plan: SegmentPlan)
	if built.destroyed or built.segmentFolders[plan.segmentIndex] ~= nil then
		return
	end

	local segFolder = Instance.new("Folder")
	segFolder.Name = "Segment_" .. tostring(plan.segmentIndex)
	segFolder:SetAttribute("ThemeId", plan.themeId)
	segFolder:SetAttribute("ArchetypeId", plan.archetypeId)
	segFolder.Parent = built.folder
	built.segmentFolders[plan.segmentIndex] = segFolder

	-- 0. Canyon floor road markings, layered rock terraces, and theme rim props
	buildCanyonDressing(segFolder, built.courseIndex, plan)

	-- 1. Build structure parts, recognizable Landmark Cores (#63), Tankers/Depots/Explosives (#70, #74)
	for _, spec in plan.parts do
		local matDef = balance.MATERIALS[spec.materialId] or balance.MATERIALS.wood
		local worldPos = LaneLayout.toWorld(built.courseIndex, spec.position)

		local part = Instance.new("Part")
		part.Name = spec.id
		part.Anchored = true
		part.CanCollide = true
		part.CanQuery = true
		part.CanTouch = true
		part.CollisionGroup = balance.COLLISION_GROUPS.STRUCTURE
		part.Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])
		part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
		part.Material = materialEnumFromName(matDef.robloxMaterial)

		if spec.kind == "explosive" then
			-- Bright red hazard propane cylinder (#74)
			part.Shape = Enum.PartType.Cylinder
			part.Color = Color3.fromRGB(239, 44, 44)
			part.Material = Enum.Material.SmoothPlastic
			part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
				* CFrame.Angles(0, 0, math.rad(90))
			addBadgeSign(part, "BOOM!", Color3.fromRGB(185, 28, 28), Color3.fromRGB(255, 240, 150))
		elseif spec.kind == "tanker" then
			-- Cylindrical red-and-white/orange hazard fuel tanker (#70)
			part.Shape = Enum.PartType.Cylinder
			part.Color = Color3.fromRGB(249, 115, 22)
			part.Material = Enum.Material.Metal
			part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
				* CFrame.Angles(0, math.rad(90), 0)
			addBadgeSign(part, "+FUEL", Color3.fromRGB(154, 52, 18), Color3.fromRGB(255, 237, 213))
		elseif spec.kind == "depot" then
			-- Electric-blue capacitor crate (#70)
			part.Color = Color3.fromRGB(14, 165, 233)
			part.Material = Enum.Material.Metal
			addBadgeSign(
				part,
				"+SHIELD",
				Color3.fromRGB(12, 74, 110),
				Color3.fromRGB(224, 242, 254)
			)
		elseif spec.isCore then
			-- Scaled recognizable Landmark Core: red-and-white water tank / golden vault / reactor (#63)
			if (plan.segmentIndex % 2) == 0 then
				part.Shape = Enum.PartType.Cylinder
				part.Color = Color3.fromRGB(239, 68, 68)
				part.Material = Enum.Material.SmoothPlastic
				part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
					* CFrame.Angles(0, 0, math.rad(90))
				addBadgeSign(
					part,
					"WATER TANK CORE",
					Color3.fromRGB(153, 27, 27),
					Color3.fromRGB(255, 255, 255)
				)
			else
				part.Shape = Enum.PartType.Ball
				part.Color = Color3.fromRGB(250, 204, 21)
				part.Material = Enum.Material.Neon
				addBadgeSign(
					part,
					"CORE TARGET",
					Color3.fromRGB(113, 63, 18),
					Color3.fromRGB(254, 240, 138)
				)
			end
		else
			-- Distinct material palettes at 100mph (#57) + theme accents (#56)
			if spec.materialId == "glass" then
				part.Color = Color3.fromRGB(96, 226, 255)
				part.Material = Enum.Material.Glass
				part.Transparency = 0.36
				part.Reflectance = 0.35
				-- Crisp dark mullion frame (#55, #57)
				local frame = Instance.new("SelectionBox")
				frame.Name = "WindowMullion"
				frame.Adornee = part
				frame.Color3 = Color3.fromRGB(30, 58, 84)
				frame.LineThickness = 0.09
				frame.SurfaceTransparency = 1
				frame.Parent = part
			elseif spec.materialId == "wood" then
				part.Color = if spec.kind == "prop"
					then Color3.fromRGB(225, 72, 62) -- vibrant storefront awning (#55, #56)
					else Color3.fromRGB(196, 134, 72)
				part.Material = Enum.Material.WoodPlanks
			elseif spec.materialId == "stone" then
				part.Color = Color3.fromRGB(148, 152, 160)
				part.Material = Enum.Material.Brick
			elseif spec.materialId == "steel" then
				part.Color = Color3.fromRGB(72, 84, 102)
				part.Material = Enum.Material.DiamondPlate
			else
				part.Color = Color3.fromRGB(matDef.color[1], matDef.color[2], matDef.color[3])
			end

			-- Weak-point / load-bearing support highlight cue (#62)
			if spec.isLoadBearing and spec.isWeakPoint then
				local cue = Instance.new("SelectionBox")
				cue.Name = "WeakPointCue"
				cue.Adornee = part
				cue.Color3 = Color3.fromRGB(250, 204, 21)
				cue.LineThickness = 0.08
				cue.SurfaceTransparency = 1
				cue.Parent = part
			end
		end

		part:SetAttribute("MaterialId", spec.materialId)
		part:SetAttribute("PartKind", spec.kind)
		part:SetAttribute("Health", spec.maxHealth)
		part:SetAttribute("MaxHealth", spec.maxHealth)
		part:SetAttribute("CrackState", 0)
		part:SetAttribute("SegmentIndex", plan.segmentIndex)
		part.Parent = segFolder

		local key = string.format("%d:%s", plan.segmentIndex, spec.id)
		built.partsByKey[key] = part
	end

	-- 2. Build recognizable 3D pickup models with ground beacon halo (#68, #69)
	for _, slot in plan.pickups do
		if slot.kind ~= "empty" then
			local worldPos = LaneLayout.toWorld(built.courseIndex, slot.position)
			local px, py, pz = worldPos[1], worldPos[2], worldPos[3]
			local pModel = Instance.new("Model")
			pModel.Name = slot.id
			pModel:SetAttribute("PickupKind", slot.kind)
			pModel:SetAttribute("PickupVisual", true)
			pModel:SetAttribute("BaseY", py)
			pModel.Parent = segFolder

			local mainColor = if slot.kind == "fuel"
				then Color3.fromRGB(34, 211, 102)
				elseif slot.kind == "shield" then Color3.fromRGB(56, 189, 248)
				else Color3.fromRGB(250, 204, 21)

			local body = Instance.new("Part")
			body.Name = "PickupBody"
			body.Anchored = true
			body.CanCollide = false
			body.CanQuery = false
			body.Material = Enum.Material.Neon
			body.Color = mainColor
			if slot.kind == "fuel" then
				-- Jerrycan / battery cell silhouette
				body.Size = Vector3.new(2.8, 3.8, 1.8)
				body.CFrame = CFrame.new(px, py, pz)
				makeDecorPart(
					"CanCap",
					Vector3.new(1.4, 0.8, 1.2),
					CFrame.new(px, py + 2.2, pz),
					Color3.fromRGB(249, 115, 22),
					Enum.Material.SmoothPlastic,
					pModel
				)
			elseif slot.kind == "shield" then
				-- Hexagonal / beveled energy shield silhouette
				body.Shape = Enum.PartType.Cylinder
				body.Size = Vector3.new(0.9, 4.2, 4.2)
				body.CFrame = CFrame.new(px, py, pz) * CFrame.Angles(0, math.rad(90), 0)
			else
				-- Spinning gold star / gem crate
				body.Size = Vector3.new(3.2, 3.2, 3.2)
				body.CFrame = CFrame.new(px, py, pz) * CFrame.Angles(math.rad(45), math.rad(45), 0)
			end
			body.Parent = pModel
			pModel.PrimaryPart = body

			-- Ground beacon halo so pickups pop from 150 studs away (#69)
			local halo = makeDecorPart(
				"GroundHalo",
				Vector3.new(0.2, 5.2, 5.2),
				CFrame.new(px, 0.45, pz) * CFrame.Angles(0, 0, math.rad(90)),
				mainColor,
				Enum.Material.Neon,
				pModel,
				0.45
			)
			halo.Shape = Enum.PartType.Cylinder

			local pKey = string.format("%d:%s", plan.segmentIndex, slot.id)
			built.pickupsByKey[pKey] = pModel
		end
	end

	-- 3. Build wind-ribbon & spinning-ring thermal updrafts (#67)
	for _, u in plan.updrafts do
		local worldPos = LaneLayout.toWorld(built.courseIndex, u.position)
		local ux, uy, uz = worldPos[1], worldPos[2], worldPos[3]
		local upModel = Instance.new("Model")
		upModel.Name = u.id
		upModel:SetAttribute("ToyKind", "updraft")
		upModel.Parent = segFolder

		-- Stacked translucent air rings instead of a solid white cylinder (#67)
		for r = 0, 3 do
			local ringY = math.max(2, uy - u.height * 0.35 + r * (u.height * 0.25))
			local ring = makeDecorPart(
				"WindRing_" .. tostring(r),
				Vector3.new(0.5, u.radius * 1.75, u.radius * 1.75),
				CFrame.new(ux, ringY, uz) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(125, 245, 255),
				Enum.Material.Neon,
				upModel,
				0.78
			)
			ring.Shape = Enum.PartType.Cylinder
		end

		-- Rising wind particles & dust/leaf streaks (#67)
		local emitterHost = makeDecorPart(
			"WindEmitterHost",
			Vector3.new(u.radius * 1.6, 1, u.radius * 1.6),
			CFrame.new(ux, 1.5, uz),
			Color3.fromRGB(186, 250, 255),
			Enum.Material.SmoothPlastic,
			upModel,
			1
		)
		local windPE = Instance.new("ParticleEmitter")
		windPE.Name = "UpdraftRibbons"
		windPE.Color = ColorSequence.new(Color3.fromRGB(165, 243, 252))
		windPE.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		windPE.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.8),
			NumberSequenceKeypoint.new(1, 2.2),
		})
		windPE.Lifetime = NumberRange.new(0.8, 1.4)
		windPE.Rate = 32
		windPE.Speed = NumberRange.new(28, 42)
		windPE.EmissionDirection = Enum.NormalId.Top
		windPE.Parent = emitterHost
	end
end

function FieldBuilder.removePickup(built: BuiltCourse, segmentIndex: number, pickupId: string)
	if built.destroyed then
		return
	end
	local key = string.format("%d:%s", segmentIndex, pickupId)
	local inst = built.pickupsByKey[key]
	if inst ~= nil then
		inst:Destroy()
		built.pickupsByKey[key] = nil
	end
end

-- Spawns sleek, translucent holographic archway Distance Gates (#65, #66)
function FieldBuilder.buildDistanceGates(built: BuiltCourse, gates: { DistanceGate })
	if built.destroyed then
		return
	end
	local gateFolder = Instance.new("Folder")
	gateFolder.Name = "DistanceGates"
	gateFolder.Parent = built.folder

	local halfW = balance.FLIGHT.CANYON_HALF_WIDTH - 2
	for _, gate in gates do
		local worldPos = LaneLayout.toWorld(built.courseIndex, { 0, 22, -gate.distance })
		local gx, _, gz = worldPos[1], worldPos[2], worldPos[3]

		local gateColor = if gate.kind == "personal_best"
			then Color3.fromRGB(250, 204, 21)
			elseif gate.kind == "cotd_top1" then Color3.fromRGB(244, 63, 94)
			else Color3.fromRGB(56, 189, 248)

		local gateModel = Instance.new("Model")
		gateModel.Name = gate.id
		gateModel:SetAttribute("GateLabel", gate.label)
		gateModel:SetAttribute("GateDistance", gate.distance)
		gateModel:SetAttribute("IsDistanceGate", true)
		gateModel.Parent = gateFolder

		-- Sleek thin translucent side pylons + overhead holographic ribbon (never blocks view #65)
		for _, side in { -1, 1 } do
			makeDecorPart(
				if side < 0 then "PylonL" else "PylonR",
				Vector3.new(1.4, 52, 1.4),
				CFrame.new(gx + side * halfW, 26, gz),
				gateColor,
				Enum.Material.Neon,
				gateModel,
				0.42
			)
		end

		local ribbon = makeDecorPart(
			"HoloRibbon",
			Vector3.new(halfW * 2, 2.2, 0.5),
			CFrame.new(gx, 48, gz),
			gateColor,
			Enum.Material.Neon,
			gateModel,
			0.55
		)
		gateModel.PrimaryPart = ribbon

		-- Crisp floating distance gate label (#65)
		local bb = Instance.new("BillboardGui")
		bb.Name = "GateSign"
		bb.Size = UDim2.fromOffset(260, 56)
		bb.StudsOffset = Vector3.new(0, 4.5, 0)
		bb.MaxDistance = 420
		bb.Parent = ribbon

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
		lbl.BackgroundTransparency = 0.25
		lbl.Font = Enum.Font.GothamBold
		lbl.Text = string.format("%s — %dm", gate.label, math.floor(gate.distance))
		lbl.TextColor3 = gateColor
		lbl.TextScaled = true
		lbl.Parent = bb
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = lbl
	end
end

-- Despawns passed segments strictly behind the player (BRIEF §6.8, §7.3).
function FieldBuilder.despawnPassedSegments(built: BuiltCourse, minKeepSegment: number)
	if built.destroyed then
		return
	end
	for segIdx, folder in built.segmentFolders do
		if folder ~= nil and segIdx < minKeepSegment then
			folder:Destroy()
			built.segmentFolders[segIdx] = nil
		end
	end
	for key, part in built.partsByKey do
		if part ~= nil and part.Parent == nil then
			built.partsByKey[key] = nil
		end
	end
	for key, inst in built.pickupsByKey do
		if inst ~= nil and inst.Parent == nil then
			built.pickupsByKey[key] = nil
		end
	end
end

local function applyCrackSurfaceOverlay(part: BasePart, crackState: number)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local guiName = "CrackOverlay_" .. face.Name
		local existing = part:FindFirstChild(guiName)
		local gui: SurfaceGui
		if existing ~= nil and existing:IsA("SurfaceGui") then
			gui = existing
		else
			gui = Instance.new("SurfaceGui")
			gui.Name = guiName
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 12
			gui.Parent = part
		end
		gui:ClearAllChildren()

		local lineCount = if crackState >= 2 then 4 else 2
		for i = 1, lineCount do
			local crack = Instance.new("Frame")
			crack.Size = UDim2.new(0.75, 0, 0, if crackState >= 2 then 5 else 3)
			crack.Position = UDim2.fromScale(0.12, 0.2 + (i - 1) * 0.2)
			crack.Rotation = if i % 2 == 0 then 28 else -24
			crack.BackgroundColor3 = if crackState >= 2
				then Color3.fromRGB(30, 12, 8)
				else Color3.fromRGB(45, 35, 28)
			crack.BorderSizePixel = 0
			crack.Parent = gui
		end
	end
end

function FieldBuilder.applyCrackAndBreak(
	built: BuiltCourse,
	segmentIndex: number,
	partId: string,
	crackState: number,
	hitDir: Vector3?
)
	if built.destroyed then
		return
	end
	local key = string.format("%d:%s", segmentIndex, partId)
	local part = built.partsByKey[key]
	if part == nil or part.Parent == nil then
		return
	end
	part:SetAttribute("CrackState", crackState)

	if crackState == 1 or crackState == 2 then
		-- Visible 66% and 33% crack textures/overlays on damaged panels (#13)
		applyCrackSurfaceOverlay(part, crackState)
		local existing = part:FindFirstChild("CrackOutline")
		if existing == nil then
			local box = Instance.new("SelectionBox")
			box.Name = "CrackOutline"
			box.Adornee = part
			box.LineThickness = if crackState == 2 then 0.16 else 0.09
			box.Color3 = if crackState == 2
				then Color3.fromRGB(255, 70, 40)
				else Color3.fromRGB(255, 200, 60)
			box.Parent = part
		elseif existing:IsA("SelectionBox") then
			existing.LineThickness = 0.16
			existing.Color3 = Color3.fromRGB(255, 70, 40)
		end
	elseif crackState >= 3 then
		local matId = part:GetAttribute("MaterialId")
		local dir = if hitDir ~= nil and hitDir.Magnitude > 0.01
			then hitDir.Unit
			else Vector3.new(0, 0.35, -1).Unit

		if matId == "glass" then
			-- Blast glass shards outward while staying under awake budget (#12, #19)
			part.CanCollide = false
			part.CanQuery = false
			part.Transparency = 1
			Debris:AddItem(part, 0.15)
			built.partsByKey[key] = nil
		else
			-- Unanchor and blast struck wood/stone/steel/roof planks outward (#12, #14, #19)
			local spread = Vector3.new(
				(math.random() - 0.5) * 28,
				12 + math.random() * 14,
				(math.random() - 0.5) * 18
			)
			table.insert(built.unanchorQueue, {
				part = part,
				knockback = dir * 42 + spread,
			})
			built.partsByKey[key] = nil
		end
	end
end

-- Heartbeat progressive unanchoring capped at 150 awake parts + 2s shrink-out (#19).
function FieldBuilder.stepProgressiveUnanchor(built: BuiltCourse): number
	if built.destroyed then
		return 0
	end
	local budget = balance.PHYSICS.AWAKE_PART_BUDGET
	local batch = balance.PHYSICS.UNANCHOR_BATCH_SIZE
	local life = balance.PHYSICS.DEBRIS_LIFETIME_SECONDS
	local woken = 0

	while woken < batch and #built.unanchorQueue > 0 and built.awakeCount < budget do
		local entry = table.remove(built.unanchorQueue, 1)
		if entry ~= nil and entry.part.Parent ~= nil then
			local p = entry.part
			p.CollisionGroup = balance.COLLISION_GROUPS.DEBRIS
			p.Anchored = false
			p.AssemblyLinearVelocity = entry.knockback
			p.AssemblyAngularVelocity = Vector3.new(
				(math.random() - 0.5) * 14,
				(math.random() - 0.5) * 14,
				(math.random() - 0.5) * 14
			)
			built.awakeCount += 1
			woken += 1
			Debris:AddItem(p, life)
			task.delay(math.max(0.2, life - 0.45), function()
				if p.Parent ~= nil then
					TweenService:Create(
						p,
						TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
						{ Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1 }
					):Play()
				end
			end)
			task.delay(life, function()
				if not built.destroyed then
					built.awakeCount = math.max(0, built.awakeCount - 1)
				end
			end)
		end
	end
	return woken
end

-- Builds a visually morphing rocket Model on a hub pad (BRIEF §6.7, #98)
function FieldBuilder.buildRocketMorphModel(
	parent: Instance,
	originCFrame: CFrame,
	levels: TrackSystem.TrackLevels,
	equippedSkin: string,
	condemnLevel: number
): Model
	local morph: MorphDescriptor = TrackSystem.computeMorph(levels)
	local model = Instance.new("Model")
	model.Name = "RocketDisplay"
	model:SetAttribute("ChassisName", morph.chassisName)
	model:SetAttribute("ChassisTier", morph.chassisTier)

	local bodyColor = Color3.fromRGB(194, 154, 108)
	if equippedSkin == "gold" then
		bodyColor = Color3.fromRGB(250, 204, 21)
	elseif equippedSkin == "chrome" then
		bodyColor = Color3.fromRGB(220, 228, 238)
	elseif equippedSkin == "hazard_stripe" then
		bodyColor = Color3.fromRGB(245, 158, 11)
	elseif morph.chassisTier >= 3 then
		bodyColor = Color3.fromRGB(226, 232, 240)
	elseif morph.chassisTier >= 1 then
		bodyColor = Color3.fromRGB(160, 174, 192)
	end

	local body = Instance.new("Part")
	body.Name = "Fuselage"
	body.Anchored = true
	body.CanCollide = false
	body.Size = Vector3.new(2.2, 7.5, 2.2)
	body.Color = bodyColor
	body.Material = if morph.chassisTier >= 2 then Enum.Material.Metal else Enum.Material.Cardboard
	body.CFrame = originCFrame * CFrame.new(0, 4.2, 0)
	body.Parent = model

	local nose = Instance.new("Part")
	nose.Name = "WarheadNose"
	nose.Anchored = true
	nose.CanCollide = false
	nose.Size = Vector3.new(
		1.8 * morph.warheadTipScale,
		2.4 * morph.warheadTipScale,
		1.8 * morph.warheadTipScale
	)
	nose.Color = if morph.warheadTipScale >= 1.3
		then Color3.fromRGB(249, 115, 22)
		else Color3.fromRGB(220, 38, 38)
	nose.Material = if morph.warheadTipScale >= 1.3 then Enum.Material.Neon else Enum.Material.Metal
	nose.CFrame = originCFrame * CFrame.new(0, 8.8, 0)
	nose.Parent = model

	for i = 1, morph.engineNozzleCount do
		local angle = (i - 1) * (math.pi * 2 / math.max(1, morph.engineNozzleCount))
		local noz = Instance.new("Part")
		noz.Name = "EngineNozzle_" .. tostring(i)
		noz.Anchored = true
		noz.CanCollide = false
		noz.Size = Vector3.new(0.9, 1.8, 0.9)
		noz.Color = Color3.fromRGB(51, 65, 85)
		noz.Material = Enum.Material.Metal
		noz.CFrame = originCFrame * CFrame.new(math.cos(angle) * 1.25, 1.0, math.sin(angle) * 1.25)
		noz.Parent = model
	end

	for i = 1, morph.hullArmorPlates do
		local plate = Instance.new("Part")
		plate.Name = "ArmorCollar_" .. tostring(i)
		plate.Anchored = true
		plate.CanCollide = false
		plate.Size = Vector3.new(2.55, 0.65, 2.55)
		plate.Color = Color3.fromRGB(71, 85, 105)
		plate.Material = Enum.Material.DiamondPlate
		plate.CFrame = originCFrame * CFrame.new(0, 2.2 + i * 1.15, 0)
		plate.Parent = model
	end

	for i = 1, morph.guidanceStabilizers do
		local angle = (i - 1) * (math.pi * 2 / math.max(1, morph.guidanceStabilizers))
		local fin = Instance.new("Part")
		fin.Name = "GuidanceFin_" .. tostring(i)
		fin.Anchored = true
		fin.CanCollide = false
		fin.Size = Vector3.new(0.25, 2.4, 1.6)
		fin.Color = Color3.fromRGB(56, 189, 248)
		fin.Material = Enum.Material.SmoothPlastic
		fin.CFrame = originCFrame * CFrame.Angles(0, angle, 0) * CFrame.new(1.5, 2.4, 0)
		fin.Parent = model
	end

	if condemnLevel > 0 then
		local aura = Instance.new("PointLight")
		aura.Color = Color3.fromRGB(250, 204, 21)
		aura.Range = 14 + math.min(12, condemnLevel * 3)
		aura.Brightness = 1.6
		aura.Parent = body
	end

	model.PrimaryPart = body
	model.Parent = parent
	return model
end

return FieldBuilder
