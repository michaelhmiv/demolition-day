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
	Lighting.FogEnd = 680
	Lighting.FogStart = 240

	if Lighting:FindFirstChild("CanyonAtmosphere") == nil then
		local atm = Instance.new("Atmosphere")
		atm.Name = "CanyonAtmosphere"
		atm.Density = 0.28
		atm.Offset = 0.24
		atm.Color = Color3.fromRGB(192, 220, 248)
		atm.Decay = Color3.fromRGB(146, 174, 212)
		atm.Glare = 0.30
		atm.Haze = 2.4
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

	-- Legacy CotDLaunchPad with AlwaysOnTop BillboardGui removed (v2.3 Row 27/248: HubBuilder owns all Hub signage)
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

-- Compact bullseye icon fading in within 160 studs for Landmark Cores (v2.3 Row 201: 50% smaller, no AlwaysOnTop stacking)
local function addCoreBullseye(parent: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "CoreBullseye"
	bb.Size = UDim2.fromOffset(22, 22)
	bb.StudsOffset = Vector3.new(0, 0, 0)
	bb.MaxDistance = 160
	bb.AlwaysOnTop = false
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

	-- Asphalt street, concrete sidewalks, shoulder rumble strips, tarmac distance markers (v2.3 Rows 188, 189)
	local road = makeDecorPart(
		"RoadAsphalt",
		Vector3.new(56, 0.3, segLen),
		CFrame.new(fx, fy, fz),
		Color3.fromRGB(48, 52, 60),
		Enum.Material.Asphalt,
		segFolder
	)
	-- Paint tarmac distance marker every 500m (v2.3 Row 189)
	local markDist = math.floor(plan.distanceEnd / 500) * 500
	if markDist >= 500 and plan.distanceStart < markDist and plan.distanceEnd >= markDist then
		local roadGui = Instance.new("SurfaceGui")
		roadGui.Name = "TarmacDistanceMark"
		roadGui.Face = Enum.NormalId.Top
		roadGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		roadGui.PixelsPerStud = 10
		roadGui.Parent = road
		local rLbl = Instance.new("TextLabel")
		rLbl.Size = UDim2.fromScale(0.7, 0.25)
		rLbl.Position = UDim2.fromScale(0.15, 0.38)
		rLbl.BackgroundTransparency = 1
		rLbl.Font = Enum.Font.FredokaOne
		rLbl.Text = string.format("%dm", markDist)
		rLbl.TextColor3 = Color3.fromRGB(238, 240, 246)
		rLbl.TextTransparency = 0.25
		rLbl.TextScaled = true
		rLbl.Parent = roadGui
	end
	for _, side in { -1, 1 } do
		-- Shoulder rumble strip along road edge (v2.3 Row 189)
		makeDecorPart(
			if side < 0 then "RumbleStripL" else "RumbleStripR",
			Vector3.new(1.1, 0.34, segLen),
			CFrame.new(fx + side * 27.2, fy + 0.04, fz),
			Color3.fromRGB(236, 196, 62),
			Enum.Material.SmoothPlastic,
			segFolder
		)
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
		-- Open-air desaturated rolling green hills + dense stylized pine/oak forest tree line (v2.3 Rows 176, 180, 196: 8 pooled parts)
		for _, side in { -1, 1 } do
			acquireExteriorPart(
				"hill",
				if side < 0 then "GreenHillL" else "GreenHillR",
				Vector3.new(62, 14 + (plan.segmentIndex % 3) * 4, segLen + 4),
				CFrame.new(fx + side * 78, 5, fz),
				Color3.fromRGB(88, 152, 92),
				Enum.Material.Grass,
				extFolder
			)
			acquireExteriorPart(
				"fence",
				if side < 0 then "WhiteFenceL" else "WhiteFenceR",
				Vector3.new(1.2, 3.6, segLen - 4),
				CFrame.new(fx + side * 46, 2.0, fz),
				Color3.fromRGB(232, 236, 240),
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Batched multi-tree layered pine/oak forest strips (2 per side = 4 total)
			acquireExteriorPart(
				"forest_strip",
				if side < 0 then "ForestStripNearL" else "ForestStripNearR",
				Vector3.new(16, 18, segLen * 0.88),
				CFrame.new(fx + side * 58, 12, fz),
				Color3.fromRGB(64, 124, 72),
				Enum.Material.Grass,
				extFolder
			)
			acquireExteriorPart(
				"forest_strip",
				if side < 0 then "ForestStripFarL" else "ForestStripFarR",
				Vector3.new(22, 28, segLen * 0.94),
				CFrame.new(fx + side * 82, 19, fz),
				Color3.fromRGB(52, 102, 62),
				Enum.Material.Grass,
				extFolder
			)
		end
	elseif plan.themeId == "construction" then
		-- Open distant hillsides (2), silhouetted tower cranes with rotating boom tag (4), steel girders + highway overpass (4) = 10 parts (v2.3 Rows 178, 199)
		for _, side in { -1, 1 } do
			acquireExteriorPart(
				"hill_dirt",
				if side < 0 then "DistantHillL" else "DistantHillR",
				Vector3.new(58, 18, segLen + 4),
				CFrame.new(fx + side * 84, 8, fz),
				Color3.fromRGB(132, 118, 98),
				Enum.Material.Sandstone,
				extFolder
			)
			acquireExteriorPart(
				"crane_mast",
				if side < 0 then "TowerCraneMastL" else "TowerCraneMastR",
				Vector3.new(3.6, 56, 3.6),
				CFrame.new(fx + side * 60, 28, fz - side * 12),
				Color3.fromRGB(204, 162, 34),
				Enum.Material.Metal,
				extFolder
			)
			local jib = acquireExteriorPart(
				"crane_jib",
				if side < 0 then "TowerCraneJibL" else "TowerCraneJibR",
				Vector3.new(34, 2.6, 3.0),
				CFrame.new(fx + side * 52, 56, fz - side * 12),
				Color3.fromRGB(204, 162, 34),
				Enum.Material.Metal,
				extFolder
			)
			jib:SetAttribute("RotatingCraneBoom", true)
		end
		-- Distant highway overpass & steel girder silhouette outside corridor
		acquireExteriorPart(
			"overpass",
			"HighwayOverpassL",
			Vector3.new(18, 3.5, segLen + 2),
			CFrame.new(fx - 66, 22, fz),
			Color3.fromRGB(104, 110, 120),
			Enum.Material.Concrete,
			extFolder
		)
		acquireExteriorPart(
			"overpass",
			"HighwayOverpassR",
			Vector3.new(18, 3.5, segLen + 2),
			CFrame.new(fx + 66, 22, fz),
			Color3.fromRGB(104, 110, 120),
			Enum.Material.Concrete,
			extFolder
		)
	else
		-- Main Street / Downtown / Landmark: Dark architectural skyscrapers + painted SurfaceGui window grids + blinking rooftop beacons (v2.3 Rows 177, 199: 8 pooled parts, ZERO blinding white Neon slabs)
		for _, side in { -1, 1 } do
			local h1 = 56 + ((plan.segmentIndex * 13) % 34)
			local h2 = 76 + ((plan.segmentIndex * 19) % 42)
			local nearTower = acquireExteriorPart(
				"skyline",
				if side < 0 then "SkylineTowerNearL" else "SkylineTowerNearR",
				Vector3.new(22, h1, 28),
				CFrame.new(fx + side * 62, h1 * 0.5, fz - 14),
				Color3.fromRGB(42, 50, 66),
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Subtle painted architectural window grid (replaces harsh solid-white Neon WindowStrip slab)
			if nearTower:FindFirstChild("WindowGridGui") == nil then
				local wg = Instance.new("SurfaceGui")
				wg.Name = "WindowGridGui"
				wg.Face = if side < 0 then Enum.NormalId.Right else Enum.NormalId.Left
				wg.LightInfluence = 0.85
				wg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				wg.PixelsPerStud = 6
				wg.Parent = nearTower
				for row = 1, 6 do
					for col = 1, 4 do
						local lit = ((row * 3 + col + plan.segmentIndex) % 3) == 0
						local pane = Instance.new("Frame")
						pane.Size = UDim2.fromScale(0.16, 0.09)
						pane.Position =
							UDim2.fromScale(0.08 + (col - 1) * 0.22, 0.08 + (row - 1) * 0.14)
						pane.BackgroundColor3 = if lit
							then (if (row + col) % 2 == 0
								then Color3.fromRGB(232, 196, 128)
								else Color3.fromRGB(122, 196, 224))
							else Color3.fromRGB(26, 32, 46)
						pane.BackgroundTransparency = if lit then 0.35 else 0.15
						pane.BorderSizePixel = 0
						pane.Parent = wg
					end
				end
			end
			acquireExteriorPart(
				"skyline",
				if side < 0 then "SkylineTowerFarL" else "SkylineTowerFarR",
				Vector3.new(26, h2, 30),
				CFrame.new(fx + side * 78, h2 * 0.5, fz + 14),
				Color3.fromRGB(34, 42, 58),
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Subtle blinking red rooftop aircraft beacon (v2.3 Row 199)
			local beacon = acquireExteriorPart(
				"rooftop_beacon",
				if side < 0 then "RoofBeaconL" else "RoofBeaconR",
				Vector3.new(1.6, 1.6, 1.6),
				CFrame.new(fx + side * 62, h1 + 1.2, fz - 14),
				Color3.fromRGB(220, 42, 52),
				Enum.Material.Neon,
				extFolder
			)
			beacon:SetAttribute("BlinkingBeacon", true)
			acquireExteriorPart(
				"skyline_base",
				if side < 0 then "CityGroundL" else "CityGroundR",
				Vector3.new(54, 1.2, segLen + 4),
				CFrame.new(fx + side * 72, 0.2, fz),
				Color3.fromRGB(64, 70, 82),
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
			-- Bright red hazard barrel with yellow band + explosion decal + faint red blast danger ring (v2.3 Row 210)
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
			makeDecorPart(
				spec.id .. "_BlastDangerRing",
				Vector3.new(0.22, 18, 18),
				CFrame.new(
					worldPos[1],
					math.max(0.4, worldPos[2] - spec.size[2] * 0.5),
					worldPos[3]
				) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(239, 44, 44),
				Enum.Material.Neon,
				segFolder,
				0.72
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
			-- Recognizable 3D Landmark Cores (v2.3 Row 191): Water Tower, Bank Vault, Radar Dish, Power Reactor
			local coreKind = plan.segmentIndex % 4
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
			elseif coreKind == 2 then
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
			else
				-- Glowing Power Reactor core with containment rings
				part.Shape = Enum.PartType.Cylinder
				part.Color = Color3.fromRGB(38, 198, 255)
				part.Material = Enum.Material.Neon
				part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
					* CFrame.Angles(0, 0, math.rad(90))
				for _, ry in { -1.8, 1.8 } do
					makeDecorPart(
						spec.id .. "_ReactorRing",
						Vector3.new(0.7, spec.size[1] + 1.2, spec.size[1] + 1.2),
						CFrame.new(worldPos[1], worldPos[2] + ry, worldPos[3])
							* CFrame.Angles(0, 0, math.rad(90)),
						Color3.fromRGB(58, 68, 86),
						Enum.Material.Metal,
						segFolder
					).Shape =
						Enum.PartType.Cylinder
				end
			end
			part.CastShadow = true
			addCoreBullseye(part)
		else
			-- Crisp material visuals + 4-palette per-segment variety + selective CastShadow (v2.3 Rows 187, 195, 200, 222)
			local palIdx = (plan.segmentIndex % 4) + 1
			if spec.materialId == "glass" then
				part.Color = Color3.fromRGB(96, 226, 255)
				part.Material = Enum.Material.Glass
				part.Transparency = 0.34
				part.Reflectance = 0.38
				part.CastShadow = false
			elseif spec.materialId == "wood" then
				local woodPal = {
					Color3.fromRGB(196, 134, 72),
					Color3.fromRGB(182, 118, 66),
					Color3.fromRGB(208, 148, 86),
					Color3.fromRGB(174, 112, 62),
				}
				part.Color = if spec.kind == "prop"
					then Color3.fromRGB(225, 72, 62)
					else woodPal[palIdx]
				part.Material = Enum.Material.WoodPlanks
				part.CastShadow = spec.size[2] >= 8
			elseif spec.materialId == "stone" then
				local stonePal = {
					Color3.fromRGB(148, 152, 160),
					Color3.fromRGB(164, 142, 132),
					Color3.fromRGB(136, 144, 156),
					Color3.fromRGB(158, 150, 140),
				}
				part.Color = stonePal[palIdx]
				part.Material = Enum.Material.Brick
				part.CastShadow = spec.size[2] >= 8
			elseif spec.materialId == "steel" then
				part.Color = Color3.fromRGB(58, 68, 84)
				part.Material = Enum.Material.DiamondPlate
				part.CastShadow = true
			else
				part.Color = Color3.fromRGB(matDef.color[1], matDef.color[2], matDef.color[3])
				part.CastShadow = false
			end
			-- Painted yellow-and-black hazard beam highlight on structural load-bearing weak points (v2.3 Row 216)
			if spec.isWeakPoint then
				makeDecorPart(
					spec.id .. "_WeakPointHazard",
					Vector3.new(spec.size[1] + 0.3, 1.1, spec.size[3] + 0.3),
					CFrame.new(worldPos[1], worldPos[2], worldPos[3]),
					Color3.fromRGB(250, 204, 21),
					Enum.Material.Neon,
					segFolder,
					0.15
				)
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

			-- Crisp distance-scaled icon badge (v2.3 Row 215: smaller, AlwaysOnTop = false so horizon stays clean)
			local bb = Instance.new("BillboardGui")
			bb.Name = "PickupIconBadge"
			bb.Size = UDim2.fromOffset(28, 28)
			bb.StudsOffset = Vector3.new(0, 3.8, 0)
			bb.MaxDistance = 220
			bb.AlwaysOnTop = false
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

	-- 4. High-altitude golden Sky Bonus Ring every 4th segment to reward riding Updrafts (v2.3 Row 223)
	if (plan.segmentIndex % 4) == 0 then
		local ringWorld = LaneLayout.toWorld(
			built.courseIndex,
			{ 0, 46, -(plan.distanceStart + balance.SEGMENT_LENGTH_STUDS * 0.5) }
		)
		local ringModel = Instance.new("Model")
		ringModel.Name = "SkyBonusRing_" .. tostring(plan.segmentIndex)
		ringModel:SetAttribute("IsSkyBonusRing", true)
		ringModel.Parent = segFolder
		for i = 1, 8 do
			local ang = (i - 1) * (math.pi * 2 / 8)
			makeDecorPart(
				"RingSeg_" .. tostring(i),
				Vector3.new(3.2, 1.2, 1.2),
				CFrame.new(
					ringWorld[1] + math.cos(ang) * 7.5,
					ringWorld[2] + math.sin(ang) * 7.5,
					ringWorld[3]
				) * CFrame.Angles(0, 0, ang + math.pi * 0.5),
				Color3.fromRGB(252, 212, 44),
				Enum.Material.Neon,
				ringModel,
				0.15
			)
		end
	end
end

-- FP4 row 66: visible 8-second per-player refill orb at a destroyed Fuel
-- Tanker / Shield Depot wreck site. Each racer's instanced course gets its
-- own orb instance (server RaceCore claims are per-racer), which Debris
-- removes after the same 8s lifetime the server enforces.
local function wreckOrbPartName(orbId: string?): string
	if orbId ~= nil and orbId ~= "" then
		local clean = string.gsub(orbId, "[^%w_]", "_")
		return "WreckOrb_" .. clean
	end
	return "WreckOrb"
end

function FieldBuilder.buildWreckRefillOrb(
	built: BuiltCourse,
	localPos: { number },
	kind: string,
	orbId: string?
)
	if built.destroyed then
		return
	end
	local folder = built.folder:FindFirstChild("RaceWreckOrbs")
	if folder == nil then
		local newFolder = Instance.new("Folder")
		newFolder.Name = "RaceWreckOrbs"
		newFolder.Parent = built.folder
		folder = newFolder
	end
	local orbFolder = folder :: Folder
	local name = wreckOrbPartName(orbId)
	if orbFolder:FindFirstChild(name) ~= nil then
		return
	end
	local worldPos = LaneLayout.toWorld(built.courseIndex, localPos)
	local isShield = kind == "shield"
	local orb = makeDecorPart(
		name,
		Vector3.new(3.2, 3.2, 3.2),
		CFrame.new(worldPos[1], worldPos[2], worldPos[3]),
		if isShield then Color3.fromRGB(36, 198, 255) else Color3.fromRGB(52, 232, 112),
		Enum.Material.Neon,
		orbFolder,
		0.12
	)
	orb.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Name = "RefillGlow"
	light.Color = orb.Color
	light.Range = 14
	light.Brightness = 1.6
	light.Parent = orb
	Debris:AddItem(orb, balance.RACES.WRECK_ORB_LIFETIME_SECONDS)
end

function FieldBuilder.removeWreckRefillOrb(built: BuiltCourse, orbId: string)
	if built.destroyed then
		return
	end
	local folder = built.folder:FindFirstChild("RaceWreckOrbs")
	if folder == nil then
		return
	end
	local inst = folder:FindFirstChild(wreckOrbPartName(orbId))
	if inst ~= nil then
		inst:Destroy()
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

-- FP4 row 67: checkered Finish Arch for sprint races at the finish distance.
function FieldBuilder.buildRaceFinishArch(
	built: BuiltCourse,
	finishDistance: number,
	kind: string,
	mode: string
)
	if built.destroyed or kind ~= "sprint" then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "RaceFinishArch"
	folder.Parent = built.folder
	local halfW = balance.FLIGHT.CANYON_HALF_WIDTH - 2
	local worldPos = LaneLayout.toWorld(built.courseIndex, { 0, 0, -finishDistance })
	local gx, _, gz = worldPos[1], worldPos[2], worldPos[3]
	for _, side in { -1, 1 } do
		makeDecorPart(
			if side == -1 then "FinishPylonL" else "FinishPylonR",
			Vector3.new(2.2, 52, 2.2),
			CFrame.new(gx + side * halfW, 26, gz),
			Color3.fromRGB(250, 204, 21),
			Enum.Material.Neon,
			folder,
			0.25
		)
	end
	local cols = 12
	local colW = (halfW * 2) / cols
	for col = 1, cols do
		local dark = (col % 2) == 0
		makeDecorPart(
			"FinishChecker_" .. tostring(col),
			Vector3.new(colW, 3.4, 0.8),
			CFrame.new(gx - halfW + colW * (col - 0.5), 48, gz),
			if dark then Color3.fromRGB(16, 18, 24) else Color3.fromRGB(245, 245, 245),
			Enum.Material.SmoothPlastic,
			folder
		)
	end
	local banner = makeDecorPart(
		"FinishBanner",
		Vector3.new(halfW * 2, 2.6, 0.6),
		CFrame.new(gx, 43.5, gz),
		Color3.fromRGB(16, 24, 42),
		Enum.Material.SmoothPlastic,
		folder
	)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "FinishSign"
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	sg.Parent = banner
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = string.format(
		"FINISH - %sm %s",
		tostring(math.floor(finishDistance + 0.5)),
		if mode == "team_2v2" then "2v2" else "FFA"
	)
	lbl.TextColor3 = Color3.fromRGB(250, 204, 21)
	lbl.TextScaled = true
	lbl.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = lbl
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

		-- Crisp floating distance gate label (v2.3 Row 9: no duplicate distance, zero clipping)
		local bb = Instance.new("BillboardGui")
		bb.Name = "GateSign"
		bb.Size = UDim2.fromOffset(360, 54)
		bb.StudsOffset = Vector3.new(0, 4.5, 0)
		bb.MaxDistance = 420
		bb.AlwaysOnTop = false
		bb.Parent = ribbon

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
		lbl.BackgroundTransparency = 0.18
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = gate.label
		lbl.TextColor3 = gateColor
		lbl.TextScaled = true
		lbl.TextWrapped = false
		lbl.Parent = bb
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 14)
		pad.PaddingRight = UDim.new(0, 14)
		pad.PaddingTop = UDim.new(0, 6)
		pad.PaddingBottom = UDim.new(0, 6)
		pad.Parent = lbl
		local tConstraint = Instance.new("UITextSizeConstraint")
		tConstraint.MaxTextSize = 24
		tConstraint.MinTextSize = 12
		tConstraint.Parent = lbl
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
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

-- Stylized material-specific fracture overlays at 66% (crackState=1) and 33% (crackState=2) (v2.3 Row 151)
local function applyCrackSurfaceOverlay(part: BasePart, crackState: number)
	local matId = tostring(part:GetAttribute("MaterialId") or "stone")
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
			gui.PixelsPerStud = 16
			gui.Parent = part
		end
		gui:ClearAllChildren()

		local function addSeg(
			cx: number,
			cy: number,
			lenScale: number,
			thickPx: number,
			rotDeg: number,
			col: Color3,
			alpha: number?
		)
			local f = Instance.new("Frame")
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Size = UDim2.new(lenScale, 0, 0, thickPx)
			f.Position = UDim2.fromScale(cx, cy)
			f.Rotation = rotDeg
			f.BackgroundColor3 = col
			f.BackgroundTransparency = alpha or 0.15
			f.BorderSizePixel = 0
			f.Parent = gui
		end

		if matId == "glass" then
			-- Spiderweb radial shattering for Glass
			local spokes = if crackState >= 2 then 8 else 5
			for i = 1, spokes do
				local ang = (i - 1) * (360 / spokes) + 12
				addSeg(
					0.5,
					0.5,
					if crackState >= 2 then 0.85 else 0.55,
					2,
					ang,
					Color3.fromRGB(224, 248, 255),
					0.18
				)
			end
			if crackState >= 2 then
				local ring = Instance.new("Frame")
				ring.AnchorPoint = Vector2.new(0.5, 0.5)
				ring.Size = UDim2.fromScale(0.46, 0.46)
				ring.Position = UDim2.fromScale(0.5, 0.5)
				ring.BackgroundTransparency = 1
				ring.Parent = gui
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(1, 0)
				c.Parent = ring
				local st = Instance.new("UIStroke")
				st.Color = Color3.fromRGB(215, 245, 255)
				st.Thickness = 2
				st.Transparency = 0.25
				st.Parent = ring
			end
		elseif matId == "wood" then
			-- Jagged splinter cracks along wood plank grain
			local splinters = if crackState >= 2 then 5 else 3
			for i = 1, splinters do
				local yPos = 0.18 + (i - 1) * 0.16
				addSeg(
					0.45,
					yPos,
					0.62,
					2,
					if i % 2 == 0 then 6 else -5,
					Color3.fromRGB(62, 36, 18),
					0.12
				)
				addSeg(
					0.48,
					yPos + 0.03,
					0.48,
					1,
					if i % 2 == 0 then 9 else -8,
					Color3.fromRGB(212, 168, 112),
					0.35
				)
			end
		else
			-- Branched masonry/steel fissures with jagged forks
			local colDark = if matId == "steel"
				then Color3.fromRGB(24, 30, 40)
				else Color3.fromRGB(48, 46, 52)
			local colEdge = if matId == "steel"
				then Color3.fromRGB(255, 164, 62)
				else Color3.fromRGB(178, 180, 188)
			local t = if crackState >= 2 then 3 else 2
			addSeg(0.38, 0.35, 0.36, t, 32, colDark, 0.10)
			addSeg(0.54, 0.52, 0.32, t, -22, colDark, 0.10)
			addSeg(0.54, 0.54, 0.30, 1, -22, colEdge, 0.40)
			if crackState >= 2 then
				addSeg(0.68, 0.68, 0.34, t, 48, colDark, 0.08)
				addSeg(0.32, 0.64, 0.28, 2, -55, colDark, 0.12)
				addSeg(0.64, 0.30, 0.26, 2, 18, colDark, 0.12)
			end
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

-- Heartbeat progressive unanchoring capped at 150 awake parts (75 in Low Debris mode, v2.3 Row 175) + 2s shrink-out.
function FieldBuilder.stepProgressiveUnanchor(built: BuiltCourse, lowDebrisMode: boolean?): number
	if built.destroyed then
		return 0
	end
	local budget = if lowDebrisMode == true then 75 else balance.PHYSICS.AWAKE_PART_BUDGET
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
