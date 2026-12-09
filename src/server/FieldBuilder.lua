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
FieldBuilder.MAX_EXTERIOR_INSTANCES_PER_SEGMENT = 15

local collisionGroupsReady = false
local worldLightingReady = false
local exteriorPool: { [string]: { Part } } = {}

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
		atm.Density = 0.34
		atm.Offset = 0.20
		atm.Color = Color3.fromRGB(192, 220, 248)
		atm.Decay = Color3.fromRGB(146, 174, 212)
		atm.Glare = 0.28
		atm.Haze = 2.0
		atm.Parent = Lighting
	end

	if Lighting:FindFirstChild("CanyonSky") == nil then
		local sky = Instance.new("Sky")
		sky.Name = "CanyonSky"
		sky.CelestialBodiesShown = true
		sky.SunAngularSize = 20
		sky.StarCount = 1200
		sky.Parent = Lighting
	end

	-- Stylized volumetric cloud layer in Terrain (Row 35)
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain ~= nil and terrain:FindFirstChild("StylizedClouds") == nil then
		local clouds = Instance.new("Clouds")
		clouds.Name = "StylizedClouds"
		clouds.Cover = 0.56
		clouds.Density = 0.42
		clouds.Color = Color3.fromRGB(248, 250, 255)
		clouds.Parent = terrain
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
	p.CastShadow = false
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

-- Pooled exterior scenery part enforcing strict v2.2 performance rules (Row 34):
-- Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false.
local function acquireExteriorPart(
	poolKey: string,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	parent: Instance
): Part
	local bucket = exteriorPool[poolKey]
	local p: Part? = nil
	if bucket ~= nil and #bucket > 0 then
		p = table.remove(bucket)
	end
	if p == nil then
		p = Instance.new("Part")
	end
	local part = p :: Part
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 0
	part.Shape = Enum.PartType.Block
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = mat
	part:SetAttribute("ExteriorScenery", true)
	part:SetAttribute("PoolKey", poolKey)
	part.Parent = parent
	return part
end

local function recycleExteriorFolder(segFolder: Folder)
	local ext = segFolder:FindFirstChild("ExteriorScenery")
	if ext == nil then
		return
	end
	for _, child in ext:GetChildren() do
		if child:IsA("Part") then
			local key = tostring(child:GetAttribute("PoolKey") or "generic")
			local bucket = exteriorPool[key]
			if bucket == nil then
				bucket = {}
				exteriorPool[key] = bucket
			end
			if #bucket < 48 then
				child.Parent = nil
				table.insert(bucket, child)
			end
		end
	end
end

-- Audits exterior scenery performance invariants for v2.2 Landscape Performance Check (Row 34, 55)
function FieldBuilder.auditExteriorScenery(segFolder: Folder): (boolean, number, string)
	local ext = segFolder:FindFirstChild("ExteriorScenery")
	if ext == nil then
		return true, 0, "ok"
	end
	local count = 0
	for _, inst in ext:GetDescendants() do
		if inst:IsA("BasePart") then
			count += 1
			if
				not inst.Anchored
				or inst.CanCollide
				or inst.CanTouch
				or inst.CanQuery
				or inst.CastShadow
			then
				return false, count, "scenery_flags_violation:" .. inst.Name
			end
		end
	end
	if count > FieldBuilder.MAX_EXTERIOR_INSTANCES_PER_SEGMENT then
		return false, count, "exterior_budget_exceeded"
	end
	return true, count, "ok"
end

-- Tiny clean bullseye icon fading in within 180 studs for Landmark Cores (Row 41)
local function addCoreBullseye(parent: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "CoreBullseye"
	bb.Size = UDim2.fromOffset(38, 38)
	bb.StudsOffset = Vector3.new(0, 0, 0)
	bb.MaxDistance = 180
	bb.AlwaysOnTop = true
	bb.Parent = parent

	local outer = Instance.new("Frame")
	outer.Size = UDim2.fromScale(1, 1)
	outer.BackgroundColor3 = Color3.fromRGB(232, 46, 62)
	outer.BackgroundTransparency = 0.15
	outer.Parent = bb
	local c1 = Instance.new("UICorner")
	c1.CornerRadius = UDim.new(0.5, 0)
	c1.Parent = outer

	local mid = Instance.new("Frame")
	mid.Size = UDim2.fromScale(0.62, 0.62)
	mid.AnchorPoint = Vector2.new(0.5, 0.5)
	mid.Position = UDim2.fromScale(0.5, 0.5)
	mid.BackgroundColor3 = Color3.fromRGB(250, 250, 255)
	mid.Parent = outer
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0.5, 0)
	c2.Parent = mid

	local center = Instance.new("Frame")
	center.Size = UDim2.fromScale(0.45, 0.45)
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.BackgroundColor3 = Color3.fromRGB(252, 212, 44)
	center.Parent = mid
	local c3 = Instance.new("UICorner")
	c3.CornerRadius = UDim.new(0.5, 0)
	c3.Parent = center
end

-- Painted hazard/resource SurfaceGui decal on tankers, depots, and propane barrels (Rows 42, 44)
local function addPropDecal(parent: BasePart, symbol: string, bgColor: Color3, textColor: Color3)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Top } do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "PropDecal_" .. face.Name
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 16
		sg.Parent = parent

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = bgColor
		lbl.BackgroundTransparency = 0.25
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = symbol
		lbl.TextColor3 = textColor
		lbl.TextScaled = true
		lbl.Parent = sg
	end
end

-- Open-air road dressing + theme-matched exterior landscapes (Rows 31, 33, 34, 36)
-- Zero solid brown canyon box walls; <= 15 pooled exterior scenery instances per segment.
local function buildCanyonDressing(segFolder: Folder, courseIndex: number, plan: SegmentPlan)
	local segLen = balance.SEGMENT_LENGTH_STUDS
	local zMid = -(plan.distanceStart + segLen * 0.5)
	local floorWorld = LaneLayout.toWorld(courseIndex, { 0, 0.05, zMid })
	local fx, fy, fz = floorWorld[1], floorWorld[2], floorWorld[3]

	-- Asphalt street, concrete sidewalks, dashed lane markings, crosswalks, streetlights, parked cars (Row 36)
	makeDecorPart(
		"RoadAsphalt",
		Vector3.new(56, 0.3, segLen),
		CFrame.new(fx, fy, fz),
		Color3.fromRGB(48, 52, 60),
		Enum.Material.Asphalt,
		segFolder
	)
	for _, side in { -1, 1 } do
		makeDecorPart(
			if side < 0 then "SidewalkL" else "SidewalkR",
			Vector3.new(16, 0.5, segLen),
			CFrame.new(fx + side * 36, fy + 0.1, fz),
			Color3.fromRGB(122, 126, 134),
			Enum.Material.Concrete,
			segFolder
		)
		-- Streetlight along sidewalk edge
		makeDecorPart(
			if side < 0 then "StreetLampL" else "StreetLampR",
			Vector3.new(0.7, 13, 0.7),
			CFrame.new(fx + side * 31, 6.5, fz - 12),
			Color3.fromRGB(68, 76, 88),
			Enum.Material.Metal,
			segFolder
		)
		makeDecorPart(
			if side < 0 then "LampGlowL" else "LampGlowR",
			Vector3.new(2.2, 0.8, 1.4),
			CFrame.new(fx + side * 29.8, 13.2, fz - 12),
			Color3.fromRGB(255, 228, 150),
			Enum.Material.Neon,
			segFolder
		)
	end

	-- Center dashed lane markings + crosswalk stripes at segment entry
	for dash = -2, 2 do
		makeDecorPart(
			"LaneDash_" .. tostring(dash),
			Vector3.new(0.8, 0.34, 6.5),
			CFrame.new(fx, fy + 0.08, fz + dash * 13),
			Color3.fromRGB(245, 200, 48),
			Enum.Material.SmoothPlastic,
			segFolder
		)
	end
	for stripe = -2, 2 do
		makeDecorPart(
			"Crosswalk_" .. tostring(stripe),
			Vector3.new(3.2, 0.34, 5.0),
			CFrame.new(fx + stripe * 7.5, fy + 0.09, fz + segLen * 0.44),
			Color3.fromRGB(236, 240, 246),
			Enum.Material.SmoothPlastic,
			segFolder
		)
	end

	-- Low-poly parked car along road curb (non-colliding road dressing, alternating sides)
	local carSide = if (plan.segmentIndex % 2) == 0 then -1 else 1
	local carColors = {
		Color3.fromRGB(224, 62, 62),
		Color3.fromRGB(54, 138, 232),
		Color3.fromRGB(238, 186, 44),
		Color3.fromRGB(235, 240, 246),
	}
	local carColor = carColors[(plan.segmentIndex % #carColors) + 1]
	makeDecorPart(
		"ParkedCarBody",
		Vector3.new(4.2, 1.8, 8.2),
		CFrame.new(fx + carSide * 24.5, 1.2, fz + 8),
		carColor,
		Enum.Material.SmoothPlastic,
		segFolder
	)
	makeDecorPart(
		"ParkedCarCabin",
		Vector3.new(3.6, 1.3, 4.2),
		CFrame.new(fx + carSide * 24.5, 2.7, fz + 8.4),
		Color3.fromRGB(168, 214, 242),
		Enum.Material.Glass,
		segFolder,
		0.3
	)

	-- Theme-matched open-air exterior landscapes (Rows 31, 33, 34: pooled, <=15 parts/segment)
	local extFolder = Instance.new("Folder")
	extFolder.Name = "ExteriorScenery"
	extFolder.Parent = segFolder

	if plan.themeId == "suburbia" then
		-- Rolling green hills (2), white fences (2), batched 2.5D stylized forest clusters (4) = 8 parts
		for _, side in { -1, 1 } do
			acquireExteriorPart(
				"hill",
				if side < 0 then "GreenHillL" else "GreenHillR",
				Vector3.new(54, 14 + (plan.segmentIndex % 3) * 4, segLen + 4),
				CFrame.new(fx + side * 74, 5, fz),
				Color3.fromRGB(76, 166, 78),
				Enum.Material.Grass,
				extFolder
			)
			acquireExteriorPart(
				"fence",
				if side < 0 then "WhiteFenceL" else "WhiteFenceR",
				Vector3.new(1.2, 3.6, segLen - 4),
				CFrame.new(fx + side * 46, 2.0, fz),
				Color3.fromRGB(242, 246, 250),
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Batched multi-tree layered forest strips (2 per side = 4 total)
			acquireExteriorPart(
				"forest_strip",
				if side < 0 then "ForestStripNearL" else "ForestStripNearR",
				Vector3.new(14, 18, segLen * 0.85),
				CFrame.new(fx + side * 56, 12, fz),
				Color3.fromRGB(54, 134, 62),
				Enum.Material.Grass,
				extFolder
			)
			acquireExteriorPart(
				"forest_strip",
				if side < 0 then "ForestStripFarL" else "ForestStripFarR",
				Vector3.new(20, 26, segLen * 0.92),
				CFrame.new(fx + side * 78, 18, fz),
				Color3.fromRGB(40, 108, 52),
				Enum.Material.Grass,
				extFolder
			)
		end
	elseif plan.themeId == "construction" then
		-- Distant hillsides (2), silhouetted tower cranes (4), highway overpass (4) = 10 parts
		for _, side in { -1, 1 } do
			acquireExteriorPart(
				"hill_dirt",
				if side < 0 then "DistantHillL" else "DistantHillR",
				Vector3.new(52, 18, segLen + 4),
				CFrame.new(fx + side * 80, 8, fz),
				Color3.fromRGB(132, 114, 92),
				Enum.Material.Sandstone,
				extFolder
			)
			acquireExteriorPart(
				"crane_mast",
				if side < 0 then "TowerCraneMastL" else "TowerCraneMastR",
				Vector3.new(3.6, 56, 3.6),
				CFrame.new(fx + side * 58, 28, fz - side * 12),
				Color3.fromRGB(234, 179, 8),
				Enum.Material.Metal,
				extFolder
			)
			acquireExteriorPart(
				"crane_jib",
				if side < 0 then "TowerCraneJibL" else "TowerCraneJibR",
				Vector3.new(32, 2.8, 3.2),
				CFrame.new(fx + side * 50, 56, fz - side * 12),
				Color3.fromRGB(234, 179, 8),
				Enum.Material.Metal,
				extFolder
			)
		end
		-- Distant highway overpass silhouette outside corridor
		acquireExteriorPart(
			"overpass",
			"HighwayOverpassL",
			Vector3.new(18, 3.5, segLen + 2),
			CFrame.new(fx - 64, 22, fz),
			Color3.fromRGB(108, 112, 120),
			Enum.Material.Concrete,
			extFolder
		)
		acquireExteriorPart(
			"overpass",
			"HighwayOverpassR",
			Vector3.new(18, 3.5, segLen + 2),
			CFrame.new(fx + 64, 22, fz),
			Color3.fromRGB(108, 112, 120),
			Enum.Material.Concrete,
			extFolder
		)
	else
		-- Main Street / Downtown / Landmark: Tall low-poly city skyline silhouettes + window strips (8 parts)
		for _, side in { -1, 1 } do
			local h1 = 54 + ((plan.segmentIndex * 13) % 34)
			local h2 = 72 + ((plan.segmentIndex * 19) % 42)
			acquireExteriorPart(
				"skyline",
				if side < 0 then "SkylineTowerNearL" else "SkylineTowerNearR",
				Vector3.new(22, h1, 28),
				CFrame.new(fx + side * 62, h1 * 0.5, fz - 14),
				Color3.fromRGB(58, 68, 88),
				Enum.Material.SmoothPlastic,
				extFolder
			)
			acquireExteriorPart(
				"skyline",
				if side < 0 then "SkylineTowerFarL" else "SkylineTowerFarR",
				Vector3.new(26, h2, 30),
				CFrame.new(fx + side * 78, h2 * 0.5, fz + 14),
				Color3.fromRGB(44, 54, 74),
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Painted window strip accent on skyline tower
			acquireExteriorPart(
				"window_strip",
				if side < 0 then "WindowStripL" else "WindowStripR",
				Vector3.new(0.8, h1 * 0.72, 22),
				CFrame.new(fx + side * 50.6, h1 * 0.52, fz - 14),
				Color3.fromRGB(250, 226, 148),
				Enum.Material.Neon,
				extFolder
			)
			acquireExteriorPart(
				"skyline_base",
				if side < 0 then "CityGroundL" else "CityGroundR",
				Vector3.new(54, 1.2, segLen + 4),
				CFrame.new(fx + side * 72, 0.2, fz),
				Color3.fromRGB(72, 78, 88),
				Enum.Material.Concrete,
				extFolder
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
			-- Bright red hazard barrel with yellow band + explosion decal (Row 44)
			part.Shape = Enum.PartType.Cylinder
			part.Color = Color3.fromRGB(239, 36, 36)
			part.Material = Enum.Material.SmoothPlastic
			part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
				* CFrame.Angles(0, 0, math.rad(90))
			addPropDecal(part, "💥", Color3.fromRGB(185, 22, 22), Color3.fromRGB(255, 236, 120))
			makeDecorPart(
				spec.id .. "_HazardBand",
				Vector3.new(0.8, spec.size[2] + 0.3, spec.size[3] + 0.3),
				part.CFrame,
				Color3.fromRGB(250, 204, 21),
				Enum.Material.Neon,
				segFolder
			).Shape =
				Enum.PartType.Cylinder
		elseif spec.kind == "tanker" then
			-- Oversized cylindrical hazard fuel tanker + decal + pulsing base ring (Row 42)
			part.Shape = Enum.PartType.Cylinder
			part.Color = Color3.fromRGB(249, 115, 22)
			part.Material = Enum.Material.Metal
			part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
				* CFrame.Angles(0, math.rad(90), 0)
			addPropDecal(part, "⛽", Color3.fromRGB(154, 52, 18), Color3.fromRGB(255, 238, 180))
			makeDecorPart(
				spec.id .. "_BaseRing",
				Vector3.new(0.3, spec.size[1] + 3.2, spec.size[1] + 3.2),
				CFrame.new(
					worldPos[1],
					math.max(0.5, worldPos[2] - spec.size[2] * 0.5),
					worldPos[3]
				) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(249, 115, 22),
				Enum.Material.Neon,
				segFolder,
				0.35
			).Shape =
				Enum.PartType.Cylinder
		elseif spec.kind == "depot" then
			-- Oversized electric-cyan capacitor shield depot + decal + pulsing base ring (Row 42)
			part.Color = Color3.fromRGB(14, 165, 233)
			part.Material = Enum.Material.Metal
			addPropDecal(part, "🛡", Color3.fromRGB(12, 74, 110), Color3.fromRGB(210, 246, 255))
			makeDecorPart(
				spec.id .. "_BaseRing",
				Vector3.new(0.3, spec.size[1] + 3.0, spec.size[1] + 3.0),
				CFrame.new(
					worldPos[1],
					math.max(0.5, worldPos[2] - spec.size[2] * 0.5),
					worldPos[3]
				) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(56, 189, 248),
				Enum.Material.Neon,
				segFolder,
				0.35
			).Shape =
				Enum.PartType.Cylinder
		elseif spec.isCore then
			-- Recognizable Landmark Cores (Row 36): Water Tower on stilts, Steel Bank Vault, Radar Dish
			-- Tiny clean bullseye fading in within 180 studs (Row 41)
			local coreKind = plan.segmentIndex % 3
			if coreKind == 0 then
				-- Water Tower on stilts
				part.Shape = Enum.PartType.Cylinder
				part.Color = Color3.fromRGB(224, 58, 58)
				part.Material = Enum.Material.SmoothPlastic
				part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
					* CFrame.Angles(0, 0, math.rad(90))
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						makeDecorPart(
							spec.id .. "_Stilt",
							Vector3.new(0.8, math.max(4, worldPos[2] - 2), 0.8),
							CFrame.new(
								worldPos[1] + sx * 2.4,
								(worldPos[2] - 2) * 0.5,
								worldPos[3] + sz * 2.4
							),
							Color3.fromRGB(82, 92, 108),
							Enum.Material.Metal,
							segFolder
						)
					end
				end
			elseif coreKind == 1 then
				-- Steel Bank Vault with gold dial
				part.Color = Color3.fromRGB(78, 92, 112)
				part.Material = Enum.Material.DiamondPlate
				makeDecorPart(
					spec.id .. "_VaultDial",
					Vector3.new(0.6, 3.6, 3.6),
					CFrame.new(worldPos[1], worldPos[2], worldPos[3] + spec.size[3] * 0.5 + 0.3)
						* CFrame.Angles(0, math.rad(90), 0),
					Color3.fromRGB(252, 212, 44),
					Enum.Material.Metal,
					segFolder
				).Shape =
					Enum.PartType.Cylinder
			else
				-- Radar Dish on pedestal
				part.Shape = Enum.PartType.Ball
				part.Color = Color3.fromRGB(238, 244, 252)
				part.Material = Enum.Material.Metal
				makeDecorPart(
					spec.id .. "_RadarSpire",
					Vector3.new(0.7, 6.0, 0.7),
					CFrame.new(worldPos[1], worldPos[2] + 3.8, worldPos[3]),
					Color3.fromRGB(246, 118, 24),
					Enum.Material.Neon,
					segFolder
				)
			end
			addCoreBullseye(part)
		else
			-- Crisp material differentiation without prototype SelectionBox wireframes (Rows 36, 41)
			if spec.materialId == "glass" then
				part.Color = Color3.fromRGB(96, 226, 255)
				part.Material = Enum.Material.Glass
				part.Transparency = 0.34
				part.Reflectance = 0.38
			elseif spec.materialId == "wood" then
				part.Color = if spec.kind == "prop"
					then Color3.fromRGB(225, 72, 62)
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

	-- 2. Build unmistakable 3D pickups visible from 250+ studs away (Row 42):
	-- Chunky bobbing 3D model + tall thin vertical light-pillar beacon + distance-scaled icon badge.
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
				then Color3.fromRGB(52, 232, 112)
				elseif slot.kind == "shield" then Color3.fromRGB(36, 198, 255)
				else Color3.fromRGB(252, 212, 44)
			local iconSymbol = if slot.kind == "fuel"
				then "⛽"
				elseif slot.kind == "shield" then "🛡"
				else "★"

			local body = Instance.new("Part")
			body.Name = "PickupBody"
			body.Anchored = true
			body.CanCollide = false
			body.CanQuery = false
			body.CanTouch = false
			body.CastShadow = false
			body.Material = Enum.Material.Neon
			body.Color = mainColor
			if slot.kind == "fuel" then
				-- Chunky Neon-Lime/Orange Jerrycan
				body.Size = Vector3.new(3.2, 4.2, 2.0)
				body.CFrame = CFrame.new(px, py, pz)
				makeDecorPart(
					"CanCap",
					Vector3.new(1.6, 0.9, 1.4),
					CFrame.new(px, py + 2.4, pz),
					Color3.fromRGB(249, 115, 22),
					Enum.Material.SmoothPlastic,
					pModel
				)
			elseif slot.kind == "shield" then
				-- Chunky Electric-Cyan Hex-Shield
				body.Shape = Enum.PartType.Cylinder
				body.Size = Vector3.new(1.1, 4.6, 4.6)
				body.CFrame = CFrame.new(px, py, pz) * CFrame.Angles(0, math.rad(90), 0)
			else
				-- Spinning Gold Star / Rubble Crate
				body.Size = Vector3.new(3.6, 3.6, 3.6)
				body.CFrame = CFrame.new(px, py, pz) * CFrame.Angles(math.rad(45), math.rad(45), 0)
			end
			body.Parent = pModel
			pModel.PrimaryPart = body

			-- Tall, thin vertical light-pillar beacon visible from 250+ studs (Row 42)
			local pillar = makeDecorPart(
				"LightPillarBeacon",
				Vector3.new(0.65, 44, 0.65),
				CFrame.new(px, 22, pz),
				mainColor,
				Enum.Material.Neon,
				pModel,
				0.64
			)
			pillar.Shape = Enum.PartType.Block

			-- Ground halo ring
			local halo = makeDecorPart(
				"GroundHalo",
				Vector3.new(0.25, 5.8, 5.8),
				CFrame.new(px, 0.45, pz) * CFrame.Angles(0, 0, math.rad(90)),
				mainColor,
				Enum.Material.Neon,
				pModel,
				0.42
			)
			halo.Shape = Enum.PartType.Cylinder

			-- Distance-scaled icon badge visible 300+ studs away (Row 42)
			local bb = Instance.new("BillboardGui")
			bb.Name = "PickupIconBadge"
			bb.Size = UDim2.fromOffset(44, 44)
			bb.StudsOffset = Vector3.new(0, 4.2, 0)
			bb.MaxDistance = 320
			bb.AlwaysOnTop = true
			bb.Parent = body

			local badgeLbl = Instance.new("TextLabel")
			badgeLbl.Size = UDim2.fromScale(1, 1)
			badgeLbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
			badgeLbl.BackgroundTransparency = 0.2
			badgeLbl.Font = Enum.Font.FredokaOne
			badgeLbl.Text = iconSymbol
			badgeLbl.TextColor3 = mainColor
			badgeLbl.TextScaled = true
			badgeLbl.Parent = bb
			local bc = Instance.new("UICorner")
			bc.CornerRadius = UDim.new(0.5, 0)
			bc.Parent = badgeLbl
			local bs = Instance.new("UIStroke")
			bs.Color = mainColor
			bs.Thickness = 2
			bs.Parent = badgeLbl

			local pKey = string.format("%d:%s", plan.segmentIndex, slot.id)
			built.pickupsByKey[pKey] = pModel
		end
	end

	-- 3. Overhauled Updrafts / Boost Columns (Row 43):
	-- Vertical swirling wind ribbons (Beam helices) + rising chevron arrows (▲ ▲ ▲), zero flat discs.
	for _, u in plan.updrafts do
		local worldPos = LaneLayout.toWorld(built.courseIndex, u.position)
		local ux, _, uz = worldPos[1], worldPos[2], worldPos[3]
		local upModel = Instance.new("Model")
		upModel.Name = u.id
		upModel:SetAttribute("ToyKind", "updraft")
		upModel.Parent = segFolder

		local colHeight = math.max(24, u.height)
		local anchorHost = makeDecorPart(
			"WindColumnHost",
			Vector3.new(1, 1, 1),
			CFrame.new(ux, 1.5, uz),
			Color3.fromRGB(125, 245, 255),
			Enum.Material.SmoothPlastic,
			upModel,
			1
		)

		-- 3 vertical swirling Beam helices spiraling upward (Row 43)
		for h = 1, 3 do
			local ang = (h - 1) * (math.pi * 2 / 3)
			local r = u.radius * 0.72
			local a0 = Instance.new("Attachment")
			a0.Name = "HelixBot_" .. tostring(h)
			a0.Position = Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
			a0.Parent = anchorHost

			local a1 = Instance.new("Attachment")
			a1.Name = "HelixTop_" .. tostring(h)
			a1.Position =
				Vector3.new(math.cos(ang + math.pi) * r, colHeight, math.sin(ang + math.pi) * r)
			a1.Parent = anchorHost

			local beam = Instance.new("Beam")
			beam.Name = "WindRibbon_" .. tostring(h)
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(56, 189, 248)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(165, 248, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
			})
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.85),
				NumberSequenceKeypoint.new(0.25, 0.25),
				NumberSequenceKeypoint.new(0.75, 0.25),
				NumberSequenceKeypoint.new(1, 0.90),
			})
			beam.Width0 = 1.6
			beam.Width1 = 1.2
			beam.CurveSize0 = r * 1.4
			beam.CurveSize1 = -r * 1.4
			beam.TextureSpeed = 2.4
			beam.LightEmission = 0.8
			beam.FaceCamera = true
			beam.Parent = anchorHost
		end

		-- Rising chevron arrows (▲ ▲ ▲) BillboardGui (Row 43)
		local chevBB = Instance.new("BillboardGui")
		chevBB.Name = "UpdraftChevrons"
		chevBB.Size = UDim2.fromOffset(72, 130)
		chevBB.StudsOffset = Vector3.new(0, colHeight * 0.45, 0)
		chevBB.MaxDistance = 280
		chevBB.Parent = anchorHost

		local chevLbl = Instance.new("TextLabel")
		chevLbl.Size = UDim2.fromScale(1, 1)
		chevLbl.BackgroundTransparency = 1
		chevLbl.Font = Enum.Font.FredokaOne
		chevLbl.Text = "▲\n▲\n▲"
		chevLbl.TextColor3 = Color3.fromRGB(130, 248, 255)
		chevLbl.TextStrokeColor3 = Color3.fromRGB(12, 48, 72)
		chevLbl.TextStrokeTransparency = 0.15
		chevLbl.TextScaled = true
		chevLbl.Parent = chevBB

		-- Rising wind particles
		local windPE = Instance.new("ParticleEmitter")
		windPE.Name = "UpdraftRibbons"
		windPE.Color = ColorSequence.new(Color3.fromRGB(165, 243, 252))
		windPE.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		windPE.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.7),
			NumberSequenceKeypoint.new(1, 1.8),
		})
		windPE.Lifetime = NumberRange.new(0.8, 1.3)
		windPE.Rate = 28
		windPE.Speed = NumberRange.new(30, 44)
		windPE.EmissionDirection = Enum.NormalId.Top
		windPE.Parent = anchorHost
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
		lbl.BackgroundTransparency = 0.22
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = string.format("%s • %dm", gate.label, math.floor(gate.distance))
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
			recycleExteriorFolder(folder)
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
		-- Visible 66% and 33% crack textures/overlays on damaged panels (zero prototype SelectionBox — Row 41)
		applyCrackSurfaceOverlay(part, crackState)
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
			p:SetAttribute("IsDebris", true)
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
