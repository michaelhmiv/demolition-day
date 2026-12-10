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
local DamageModel = require(game:GetService("ReplicatedStorage").Shared.DamageModel)
local Landscape = require(game:GetService("ReplicatedStorage").Shared.Landscape)
local LaneLayout = require(game:GetService("ReplicatedStorage").Shared.LaneLayout)
local MetaSystem = require(game:GetService("ReplicatedStorage").Shared.MetaSystem)
local TrackSystem = require(game:GetService("ReplicatedStorage").Shared.TrackSystem)
local PickupJuice = require(game:GetService("ReplicatedStorage").Shared.PickupJuice)
local DestructionPhysics = require(game:GetService("ReplicatedStorage").Shared.DestructionPhysics)
local CosmeticShop = require(game:GetService("ReplicatedStorage").Shared.CosmeticShop)
local MobilePerf = require(game:GetService("ReplicatedStorage").Shared.MobilePerf)

type SegmentPlan = CanyonGenerator.SegmentPlan
type FieldPartSpec = DamageModel.FieldPartSpec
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
	-- FP5 item 56: support-snap hang (os.clock deadline before waking).
	delayUntil: number?,
	-- FP5 item 75: deterministic collapse spin captured at break time.
	spin: Vector3?,
}

export type BuiltCourse = {
	courseIndex: number,
	folder: Folder,
	segmentFolders: { [number]: Folder? },
	partsByKey: { [string]: BasePart? },
	pickupsByKey: { [string]: Instance? },
	awakeCount: number,
	-- FP4 row 305: GRAPHICS LOW debris cap for this course (set via intent).
	lowDebrisMode: boolean?,
	unanchorQueue: { UnanchorEntry },
	-- FP5 items 59/72: live debris tracked for shockwave pushes + drag.
	activeDebris: { BasePart }?,
	destroyed: boolean,
}

-- Configures Atmosphere, Skybox, ColorCorrection, Bloom, SunRays (#77, #78, #84)
-- and dresses the glowing Course of the Day Hub pad (#99).
function FieldBuilder.ensureWorldLightingAndHub()
	if worldLightingReady then
		return
	end
	worldLightingReady = true

	-- FP4 rows 254/275: initial lighting is the bright-morning Suburbia
	-- theme def; the client tweens per-theme/per-band from the same table.
	local startLighting = Landscape.THEME_LIGHTING.suburbia
	local policy = Landscape.LIGHTING_POLICY
	Lighting.ClockTime = startLighting.clockTime
	Lighting.Brightness = policy.brightness
	Lighting.GlobalShadows = policy.globalShadows
	Lighting.Ambient = Color3.fromRGB(
		startLighting.ambientRgb[1],
		startLighting.ambientRgb[2],
		startLighting.ambientRgb[3]
	)
	Lighting.OutdoorAmbient = Color3.fromRGB(
		startLighting.outdoorRgb[1],
		startLighting.outdoorRgb[2],
		startLighting.outdoorRgb[3]
	)
	Lighting.FogEnd = startLighting.fogEnd
	Lighting.FogStart = startLighting.fogStart

	if Lighting:FindFirstChild("CanyonAtmosphere") == nil then
		local atm = Instance.new("Atmosphere")
		atm.Name = "CanyonAtmosphere"
		atm.Density = 0.28
		atm.Offset = 0.24
		atm.Color = Color3.fromRGB(
			startLighting.atmosphereRgb[1],
			startLighting.atmosphereRgb[2],
			startLighting.atmosphereRgb[3]
		)
		atm.Decay = Color3.fromRGB(
			startLighting.atmosphereDecayRgb[1],
			startLighting.atmosphereDecayRgb[2],
			startLighting.atmosphereDecayRgb[3]
		)
		atm.Glare = startLighting.glare
		atm.Haze = startLighting.haze
		atm.Parent = Lighting
	end

	if Lighting:FindFirstChild("CanyonSky") == nil then
		local sky = Instance.new("Sky")
		sky.Name = "CanyonSky"
		sky.CelestialBodiesShown = true
		sky.SunAngularSize = 20
		sky.StarCount = 0 -- row 251: daytime skybox, no stars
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
		bloom.Intensity = policy.bloomIntensity
		bloom.Size = policy.bloomSize
		bloom.Threshold = policy.bloomThreshold
		bloom.Parent = Lighting
	end

	if Lighting:FindFirstChild("CanyonSunRays") == nil then
		local rays = Instance.new("SunRaysEffect")
		rays.Name = "CanyonSunRays"
		rays.Intensity = policy.sunRaysIntensity
		rays.Spread = policy.sunRaysSpread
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
	elseif name == "Concrete" or name == "Brick" then
		return Enum.Material.Brick
	elseif name == "Metal" or name == "DiamondPlate" then
		return Enum.Material.DiamondPlate
	elseif name == "Asphalt" then
		return Enum.Material.Asphalt
	elseif name == "Grass" then
		return Enum.Material.Grass
	elseif name == "Sandstone" then
		return Enum.Material.Sandstone
	elseif name == "Sand" then
		return Enum.Material.Sand
	end
	return Enum.Material.SmoothPlastic
end

local function rgbColor(rgb: { number }): Color3
	return Color3.fromRGB(
		math.floor(rgb[1] + 0.5),
		math.floor(rgb[2] + 0.5),
		math.floor(rgb[3] + 0.5)
	)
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
	FieldBuilder.prewarmSegmentPool()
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
		activeDebris = {},
		destroyed = false,
	}
end

-- FP5 items 251-253: SegmentPool. Pooled scenery parts are pre-warmed
-- at join/course creation and parked at (0, -10000, 0) inside one stable
-- pool folder instead of toggling Parent = nil / Parent = workspace, so
-- the replication/render tree never rebuilds for recycled scenery.
local poolFolderCache: Folder? = nil

local function segmentPoolFolder(): Folder
	if poolFolderCache ~= nil and poolFolderCache.Parent == Workspace then
		return poolFolderCache :: Folder
	end
	local existing = Workspace:FindFirstChild("SegmentPool")
	if existing ~= nil and existing:IsA("Folder") then
		poolFolderCache = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "SegmentPool"
	folder.Parent = Workspace
	poolFolderCache = folder
	return folder
end

local function parkedCFrame(): CFrame
	local park = MobilePerf.parkPosition()
	return CFrame.new(park[1], park[2], park[3])
end

function FieldBuilder.prewarmSegmentPool()
	local folder = segmentPoolFolder()
	local parkCF = parkedCFrame()
	for poolKey, wantCount in MobilePerf.SEGMENT_POOL_PREWARM do
		local bucket = exteriorPool[poolKey]
		if bucket == nil then
			bucket = {}
			exteriorPool[poolKey] = bucket
		end
		while #bucket < wantCount do
			local part = Instance.new("Part")
			part.Name = "PoolPart_" .. poolKey
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
			part.Transparency = 1
			part.CFrame = parkCF
			part:SetAttribute("PoolKey", poolKey)
			part.Parent = folder
			table.insert(bucket, part)
		end
	end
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
	parent: Instance,
	shape: Enum.PartType?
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
	-- Row 274: a recycled part never keeps the previous segment's decals
	-- (tarmac markers, window grids) or animation flags (crane/beacon).
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceGui") then
			child:Destroy()
		end
	end
	part:SetAttribute("RotatingCraneBoom", nil)
	part:SetAttribute("BlinkingBeacon", nil)
	part:SetAttribute("CranePivotX", nil)
	part:SetAttribute("CranePivotZ", nil)
	part:SetAttribute("CraneBaseOffsetX", nil)
	part:SetAttribute("CraneBaseOffsetZ", nil)
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 0
	-- FP5 items 258/259: MeshParts get Box collision fidelity (Hull only
	-- exists for complex rocket meshes in RocketVisuals); distant pooled
	-- scenery also drops to Performance render fidelity. Primitive Parts
	-- (all current scenery) are already CanCollide=false non-physics.
	if part:IsA("MeshPart") then
		part.CollisionFidelity = Enum.CollisionFidelity.Box
		part.RenderFidelity = if MobilePerf.isDistantPoolKey(poolKey)
			then Enum.RenderFidelity.Performance
			else Enum.RenderFidelity.Automatic
	end
	part.Shape = shape or Enum.PartType.Block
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
	-- Row 274: road slabs, dashes, sidewalks and exterior scenery are all
	-- pooled by PoolKey and recycled here instead of being destroyed.
	-- FP5 items 252/253: survivors are reparented once into the stable
	-- SegmentPool folder and parked at (0, -10000, 0) with one batched
	-- Workspace:BulkMoveTo instead of Parent = nil toggles.
	local poolFolder = segmentPoolFolder()
	local parkCF = parkedCFrame()
	local toPark: { Part } = table.create(16)
	local parkCFs: { CFrame } = table.create(16)
	for _, child in segFolder:GetDescendants() do
		if child:IsA("Part") and child:GetAttribute("PoolKey") ~= nil then
			local key = tostring(child:GetAttribute("PoolKey") or "generic")
			local bucket = exteriorPool[key]
			if bucket == nil then
				bucket = {}
				exteriorPool[key] = bucket
			end
			if #bucket < 48 then
				child.Parent = poolFolder
				table.insert(bucket, child)
				table.insert(toPark, child)
				table.insert(parkCFs, parkCF)
			end
		end
	end
	if #toPark > 0 then
		local moved = pcall(function()
			Workspace:BulkMoveTo(toPark, parkCFs)
		end)
		if not moved then
			for _, part in toPark do
				part.CFrame = parkCF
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
	bb.MaxDistance = PickupJuice.CORE_BULLSEYE_SHOW_DISTANCE -- row 284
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
	local fx, fz = floorWorld[1], floorWorld[3]
	-- FP5 items 87/88: theme corridor road width + gentle road elevation
	-- undulation (0..1.2 studs; grounded structures never float).
	local elevOff = plan.elevationOffset
	local fy = floorWorld[2] + elevOff
	local roadHalf = Landscape.roadHalfWidthForTheme(plan.themeId)

	-- Row 272/261: theme-specific road surface, edge stripes, lane dashes
	-- and crosswalk, plus worn grain patches and a crisp painted distance
	-- marker every 500m. Every slab is pooled and recycled (row 274).
	local roadDef = Landscape.roadForTheme(plan.themeId)
	local road = acquireExteriorPart(
		"road",
		"RoadSlab",
		Vector3.new(roadHalf * 2, 0.3, segLen),
		CFrame.new(fx, fy, fz),
		rgbColor(roadDef.roadRgb),
		materialEnumFromName(roadDef.materialName),
		segFolder
	)
	local markDist = Landscape.distanceMarkerForSegment(plan.distanceStart, plan.distanceEnd)
	if markDist ~= nil then
		local roadGui = Instance.new("SurfaceGui")
		roadGui.Name = "TarmacDistanceMark"
		roadGui.Face = Enum.NormalId.Top
		roadGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		roadGui.PixelsPerStud = 14
		roadGui.Parent = road
		local rLbl = Instance.new("TextLabel")
		rLbl.Size = UDim2.fromScale(0.7, 0.25)
		rLbl.Position = UDim2.fromScale(0.15, 0.38)
		rLbl.BackgroundTransparency = 1
		rLbl.Font = Enum.Font.FredokaOne
		rLbl.Text = string.format("%dm", markDist)
		rLbl.TextColor3 = Color3.fromRGB(245, 247, 252)
		rLbl.TextStrokeColor3 = Color3.fromRGB(16, 18, 24)
		rLbl.TextStrokeTransparency = 0.25
		rLbl.TextScaled = true
		rLbl.Parent = roadGui
	end
	-- Worn asphalt/concrete grain patches (row 261)
	for g = 1, 3 do
		local shade = if g % 2 == 0 then 16 else -14
		acquireExteriorPart(
			"road_grain",
			"RoadGrain_" .. tostring(g),
			Vector3.new(9 + g * 3, 0.34, 13),
			CFrame.new(
				fx + ((plan.segmentIndex * 7 + g * 11) % 5 - 2) * 9,
				fy + 0.19,
				fz + ((plan.segmentIndex * 5 + g * 17) % 5 - 2) * 12
			),
			Color3.fromRGB(
				math.clamp(roadDef.roadRgb[1] + shade, 0, 255),
				math.clamp(roadDef.roadRgb[2] + shade, 0, 255),
				math.clamp(roadDef.roadRgb[3] + shade, 0, 255)
			),
			materialEnumFromName(roadDef.materialName),
			segFolder
		)
	end
	local dressSide = if plan.segmentIndex % 2 == 0 then -1 else 1
	for _, side in { -1, 1 } do
		-- Painted edge stripe (yellow suburbia/construction, white avenues)
		acquireExteriorPart(
			"edge",
			if side < 0 then "EdgeStripeL" else "EdgeStripeR",
			Vector3.new(1.1, 0.34, segLen),
			CFrame.new(fx + side * (roadHalf - 0.8), fy + 0.1, fz),
			rgbColor(roadDef.edgeRgb),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		-- Raised curb + sidewalk (row 260 roadside dressing)
		acquireExteriorPart(
			"curb",
			if side < 0 then "CurbL" else "CurbR",
			Vector3.new(1.6, 0.85, segLen),
			CFrame.new(fx + side * (roadHalf + 1.4), fy + 0.3, fz),
			Color3.fromRGB(198, 202, 208),
			Enum.Material.Concrete,
			segFolder
		)
		acquireExteriorPart(
			"sidewalk",
			if side < 0 then "SidewalkL" else "SidewalkR",
			Vector3.new(16, 0.5, segLen),
			CFrame.new(fx + side * (roadHalf + 8), fy + 0.1, fz),
			if plan.themeId == "construction"
				then Color3.fromRGB(150, 138, 118)
				else Color3.fromRGB(122, 126, 134),
			Enum.Material.Concrete,
			segFolder
		)
		-- Streetlight along sidewalk edge
		acquireExteriorPart(
			"streetlamp",
			if side < 0 then "StreetLampL" else "StreetLampR",
			Vector3.new(0.7, 13, 0.7),
			CFrame.new(fx + side * (roadHalf + 3), 6.5 + elevOff, fz - 12),
			Color3.fromRGB(68, 76, 88),
			Enum.Material.Metal,
			segFolder
		)
		acquireExteriorPart(
			"lamp_glow",
			if side < 0 then "LampGlowL" else "LampGlowR",
			Vector3.new(2.2, 0.8, 1.4),
			CFrame.new(fx + side * (roadHalf + 1.8), 13.2 + elevOff, fz - 12),
			Color3.fromRGB(255, 228, 150),
			Enum.Material.Neon,
			segFolder
		)
	end

	-- Centre/lane dashes per theme road def (Downtown flies a 4-lane avenue)
	for _, laneX in roadDef.laneDashXs do
		for dash = -2, 2 do
			acquireExteriorPart(
				"dash",
				"LaneDash_" .. tostring(laneX) .. "_" .. tostring(dash),
				Vector3.new(0.8, 0.34, 6.5),
				CFrame.new(fx + laneX, fy + 0.24, fz + dash * 13),
				rgbColor(roadDef.dashRgb),
				Enum.Material.SmoothPlastic,
				segFolder
			)
		end
	end
	-- Crosswalk stripes at segment entry (dusty Construction has none)
	if roadDef.crosswalkKind ~= "plain" then
		local crossColor = if roadDef.crosswalkKind == "brick_zebra"
			then Color3.fromRGB(238, 230, 214)
			else Color3.fromRGB(236, 240, 246)
		for stripe = -2, 2 do
			acquireExteriorPart(
				"crosswalk",
				"Crosswalk_" .. tostring(stripe),
				Vector3.new(3.2, 0.34, 5.0),
				CFrame.new(fx + stripe * 7.5, fy + 0.24, fz + segLen * 0.44),
				crossColor,
				Enum.Material.SmoothPlastic,
				segFolder
			)
		end
	end

	-- Low-poly parked car along road curb (non-colliding road dressing)
	local carSide = dressSide
	local carColors = {
		Color3.fromRGB(224, 62, 62),
		Color3.fromRGB(54, 138, 232),
		Color3.fromRGB(238, 186, 44),
		Color3.fromRGB(235, 240, 246),
	}
	local carColor = carColors[(plan.segmentIndex % #carColors) + 1]
	acquireExteriorPart(
		"parked_car",
		"ParkedCarBody",
		Vector3.new(4.2, 1.8, 8.2),
		CFrame.new(fx + carSide * (roadHalf - 3.5), 1.2 + elevOff, fz + 8),
		carColor,
		Enum.Material.SmoothPlastic,
		segFolder
	)
	local carCabin = acquireExteriorPart(
		"parked_car_cabin",
		"ParkedCarCabin",
		Vector3.new(3.6, 1.3, 4.2),
		CFrame.new(fx + carSide * (roadHalf - 3.5), 2.7 + elevOff, fz + 8.4),
		Color3.fromRGB(168, 214, 242),
		Enum.Material.Glass,
		segFolder
	)
	carCabin.Transparency = 0.3

	-- Row 260: fire hydrant + traffic cones at the curb
	local hydrant = acquireExteriorPart(
		"fire_hydrant",
		"FireHydrant",
		Vector3.new(1.5, 3.0, 1.5),
		CFrame.new(fx + dressSide * (roadHalf + 2.5), 1.5 + elevOff, fz - 20),
		Color3.fromRGB(220, 44, 44),
		Enum.Material.Metal,
		segFolder
	)
	hydrant.Shape = Enum.PartType.Cylinder
	local hydrantTop = acquireExteriorPart(
		"fire_hydrant",
		"FireHydrantTop",
		Vector3.new(2.0, 0.9, 2.0),
		CFrame.new(fx + dressSide * (roadHalf + 2.5), 3.4 + elevOff, fz - 20),
		Color3.fromRGB(250, 204, 21),
		Enum.Material.Metal,
		segFolder
	)
	hydrantTop.Shape = Enum.PartType.Cylinder
	for _, coneOff in { -14, 14 } do
		local cone = acquireExteriorPart(
			"traffic_cone",
			"TrafficCone",
			Vector3.new(1.7, 2.2, 1.7),
			CFrame.new(fx - dressSide * (roadHalf - 2), 1.1 + elevOff, fz + coneOff),
			Color3.fromRGB(232, 98, 24),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		cone.Shape = Enum.PartType.Cylinder
		local coneBand = acquireExteriorPart(
			"traffic_cone",
			"TrafficConeBand",
			Vector3.new(1.85, 0.7, 1.85),
			CFrame.new(fx - dressSide * (roadHalf - 2), 1.5 + elevOff, fz + coneOff),
			Color3.fromRGB(245, 247, 250),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		coneBand.Shape = Enum.PartType.Cylinder
	end

	-- FP5 items 93/94/95/100: painted landmark chevrons, Rubble
	-- Mileposts, per-theme roadside props and the distant landmark
	-- silhouette. All non-colliding dressing under the segment folder.
	if Landscape.chevronForSegment(plan.segmentIndex) then
		for chevIdx, chevZOff in { 16, 0, -16 } do
			for _, armSide in { -1, 1 } do
				makeDecorPart(
					"LandmarkChevron_" .. tostring(chevIdx) .. "_" .. tostring(armSide),
					Vector3.new(7, 0.36, 1.6),
					CFrame.new(fx + armSide * 2.6, fy + 0.3, fz + chevZOff + 1.4)
						* CFrame.Angles(0, armSide * -0.7, 0),
					Color3.fromRGB(250, 204, 21),
					Enum.Material.Neon,
					segFolder
				)
			end
		end
		local chevSlab = makeDecorPart(
			"LandmarkChevronText",
			Vector3.new(38, 0.36, 6),
			CFrame.new(fx, fy + 0.3, fz + 8),
			Color3.fromRGB(250, 204, 21),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		local chevGui = Instance.new("SurfaceGui")
		chevGui.Name = "LandmarkChevronGui"
		chevGui.Face = Enum.NormalId.Top
		chevGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		chevGui.PixelsPerStud = 12
		chevGui.Parent = chevSlab
		local chevLbl = Instance.new("TextLabel")
		chevLbl.Size = UDim2.fromScale(1, 1)
		chevLbl.BackgroundTransparency = 1
		chevLbl.Font = Enum.Font.FredokaOne
		chevLbl.Text = ">>> LANDMARK AHEAD >>>"
		chevLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
		chevLbl.TextScaled = true
		chevLbl.Parent = chevGui
	end

	local milepostMark = Landscape.milepostForSegment(plan.distanceStart, plan.distanceEnd)
	if milepostMark ~= nil then
		local postX = fx + roadHalf + 2
		makeDecorPart(
			"MilepostPost",
			Vector3.new(0.7, 4, 0.7),
			CFrame.new(postX, fy + 2, fz - 10),
			Color3.fromRGB(52, 58, 70),
			Enum.Material.Metal,
			segFolder
		)
		local board = makeDecorPart(
			"MilepostSign",
			Vector3.new(4, 2.4, 0.35),
			CFrame.new(postX, fy + 4.6, fz - 10),
			Color3.fromRGB(250, 204, 21),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local mGui = Instance.new("SurfaceGui")
			mGui.Name = "MilepostGui"
			mGui.Face = face
			mGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			mGui.PixelsPerStud = 14
			mGui.Parent = board
			local mLbl = Instance.new("TextLabel")
			mLbl.Size = UDim2.fromScale(1, 1)
			mLbl.BackgroundTransparency = 1
			mLbl.Font = Enum.Font.FredokaOne
			mLbl.Text = string.format("%dm", milepostMark)
			mLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
			mLbl.TextScaled = true
			mLbl.Parent = mGui
		end
	end

	-- Item 95: each theme stretch gets distinct roadside props.
	if plan.themeId == "suburbia" then
		local mbX = fx - dressSide * (roadHalf + 3.2)
		makeDecorPart(
			"MailboxPost",
			Vector3.new(0.7, 3, 0.7),
			CFrame.new(mbX, fy + 1.5, fz - 14),
			Color3.fromRGB(110, 82, 58),
			Enum.Material.Wood,
			segFolder
		)
		makeDecorPart(
			"MailboxBox",
			Vector3.new(2.2, 1.8, 3),
			CFrame.new(mbX, fy + 3.9, fz - 14),
			Color3.fromRGB(54, 96, 180),
			Enum.Material.Metal,
			segFolder
		)
	elseif plan.themeId == "main_street" then
		local benchX = fx + dressSide * (roadHalf + 3)
		makeDecorPart(
			"BenchSeat",
			Vector3.new(6, 0.5, 1.8),
			CFrame.new(benchX, fy + 1.6, fz + 10),
			Color3.fromRGB(146, 96, 58),
			Enum.Material.Wood,
			segFolder
		)
		makeDecorPart(
			"BenchBack",
			Vector3.new(6, 1.6, 0.4),
			CFrame.new(benchX, fy + 2.8, fz + 10.9),
			Color3.fromRGB(146, 96, 58),
			Enum.Material.Wood,
			segFolder
		)
		for _, legOff in { -2.4, 2.4 } do
			makeDecorPart(
				"BenchLeg",
				Vector3.new(0.5, 1.6, 1.4),
				CFrame.new(benchX + legOff, fy + 0.8, fz + 10),
				Color3.fromRGB(52, 58, 70),
				Enum.Material.Metal,
				segFolder
			)
		end
	elseif plan.themeId == "construction" then
		local barX = fx - dressSide * (roadHalf - 1)
		makeDecorPart(
			"BarricadePlank",
			Vector3.new(8, 1.2, 0.5),
			CFrame.new(barX, fy + 3, fz - 18) * CFrame.Angles(0, 0.3, 0),
			Color3.fromRGB(232, 98, 24),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		for _, legOff in { -3, 3 } do
			makeDecorPart(
				"BarricadeLeg",
				Vector3.new(0.5, 3, 0.5),
				CFrame.new(barX + legOff, fy + 1.5, fz - 18),
				Color3.fromRGB(52, 58, 70),
				Enum.Material.Metal,
				segFolder
			)
		end
		local dumpX = fx + dressSide * (roadHalf + 3.5)
		makeDecorPart(
			"DumpsterBody",
			Vector3.new(7, 4, 4),
			CFrame.new(dumpX, fy + 2, fz + 14),
			Color3.fromRGB(44, 96, 64),
			Enum.Material.Metal,
			segFolder
		)
		makeDecorPart(
			"DumpsterLid",
			Vector3.new(7.2, 0.5, 4.2),
			CFrame.new(dumpX, fy + 4.2, fz + 14),
			Color3.fromRGB(36, 78, 52),
			Enum.Material.Metal,
			segFolder
		)
		for girderIdx, girderOff in { -0.9, 0.9 } do
			makeDecorPart(
				"GirderStack_" .. tostring(girderIdx),
				Vector3.new(1.2, 1.2, 18),
				CFrame.new(fx - dressSide * (roadHalf + 4) + girderOff, fy + 0.8, fz + 22),
				Color3.fromRGB(74, 80, 92),
				Enum.Material.Metal,
				segFolder
			)
		end
	elseif plan.themeId == "downtown" then
		local busX = fx + dressSide * (roadHalf + 2.5)
		makeDecorPart(
			"BusStopPole",
			Vector3.new(0.5, 9, 0.5),
			CFrame.new(busX, fy + 4.5, fz - 12),
			Color3.fromRGB(52, 58, 70),
			Enum.Material.Metal,
			segFolder
		)
		local busSign = makeDecorPart(
			"BusStopSign",
			Vector3.new(3, 2, 0.3),
			CFrame.new(busX, fy + 8, fz - 12),
			Color3.fromRGB(36, 120, 220),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		makeDecorPart(
			"BusStopRoof",
			Vector3.new(7, 0.4, 3),
			CFrame.new(busX - dressSide * 2, fy + 7, fz - 12),
			Color3.fromRGB(52, 58, 70),
			Enum.Material.Metal,
			segFolder
		)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local busGui = Instance.new("SurfaceGui")
			busGui.Name = "BusStopGui"
			busGui.Face = face
			busGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			busGui.PixelsPerStud = 14
			busGui.Parent = busSign
			local busLbl = Instance.new("TextLabel")
			busLbl.Size = UDim2.fromScale(1, 1)
			busLbl.BackgroundTransparency = 1
			busLbl.Font = Enum.Font.FredokaOne
			busLbl.Text = "BUS"
			busLbl.TextColor3 = Color3.fromRGB(245, 247, 252)
			busLbl.TextScaled = true
			busLbl.Parent = busGui
		end
		local bbPoleX = fx - dressSide * (roadHalf + 5)
		makeDecorPart(
			"RoadsideBillboardPole",
			Vector3.new(0.8, 12, 0.8),
			CFrame.new(bbPoleX, fy + 6, fz + 20),
			Color3.fromRGB(52, 58, 70),
			Enum.Material.Metal,
			segFolder
		)
		makeDecorPart(
			"RoadsideBillboardPanel",
			Vector3.new(10, 5, 0.4),
			CFrame.new(bbPoleX, fy + 13, fz + 20),
			Color3.fromRGB(250, 204, 21),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		local subX = fx + dressSide * (roadHalf + 4)
		makeDecorPart(
			"SubwayEntrance",
			Vector3.new(6, 2.5, 8),
			CFrame.new(subX, fy + 1.25, fz + 24),
			Color3.fromRGB(122, 126, 134),
			Enum.Material.Concrete,
			segFolder
		)
		local subSign = makeDecorPart(
			"SubwaySign",
			Vector3.new(4, 1.8, 0.3),
			CFrame.new(subX, fy + 6, fz + 24),
			Color3.fromRGB(30, 120, 70),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		makeDecorPart(
			"SubwaySignPost",
			Vector3.new(0.5, 5, 0.5),
			CFrame.new(subX, fy + 2.5, fz + 24),
			Color3.fromRGB(52, 58, 70),
			Enum.Material.Metal,
			segFolder
		)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local subGui = Instance.new("SurfaceGui")
			subGui.Name = "SubwayGui"
			subGui.Face = face
			subGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			subGui.PixelsPerStud = 14
			subGui.Parent = subSign
			local subLbl = Instance.new("TextLabel")
			subLbl.Size = UDim2.fromScale(1, 1)
			subLbl.BackgroundTransparency = 1
			subLbl.Font = Enum.Font.FredokaOne
			subLbl.Text = "SUBWAY"
			subLbl.TextColor3 = Color3.fromRGB(245, 247, 252)
			subLbl.TextScaled = true
			subLbl.Parent = subGui
		end
	else
		local bannerX = fx - dressSide * (roadHalf + 3)
		makeDecorPart(
			"BannerPole",
			Vector3.new(0.6, 14, 0.6),
			CFrame.new(bannerX, fy + 7, fz - 8),
			Color3.fromRGB(52, 58, 70),
			Enum.Material.Metal,
			segFolder
		)
		makeDecorPart(
			"BannerCloth",
			Vector3.new(2.5, 6, 0.3),
			CFrame.new(bannerX, fy + 10.5, fz - 8),
			Color3.fromRGB(220, 72, 72),
			Enum.Material.SmoothPlastic,
			segFolder
		)
	end

	-- Item 100: a distant landmark silhouette looms ahead in the fog
	-- roughly 400 studs before its stretch is entered.
	local silhouetteKind = Landscape.distantSilhouetteKindForSegment(plan.segmentIndex)
	if silhouetteKind ~= nil then
		local silZ = fz - segLen * 0.5 - 24
		local silColor = Color3.fromRGB(52, 60, 76)
		if silhouetteKind == "suspension_bridge" then
			for _, towerSide in { -1, 1 } do
				makeDecorPart(
					"DistantLandmarkSilhouetteTower",
					Vector3.new(5, 95, 5),
					CFrame.new(fx + towerSide * 26, 47.5, silZ),
					silColor,
					Enum.Material.SmoothPlastic,
					segFolder,
					0.5
				)
			end
			makeDecorPart(
				"DistantLandmarkSilhouetteDeck",
				Vector3.new(78, 4, 7),
				CFrame.new(fx, 56, silZ),
				silColor,
				Enum.Material.SmoothPlastic,
				segFolder,
				0.5
			)
		elseif silhouetteKind == "clocktower" or silhouetteKind == "tower" then
			makeDecorPart(
				"DistantLandmarkSilhouetteTower",
				Vector3.new(18, 105, 18),
				CFrame.new(fx, 52.5, silZ),
				silColor,
				Enum.Material.SmoothPlastic,
				segFolder,
				0.5
			)
			makeDecorPart(
				"DistantLandmarkSilhouetteSpire",
				Vector3.new(4, 34, 4),
				CFrame.new(fx, 122, silZ),
				silColor,
				Enum.Material.SmoothPlastic,
				segFolder,
				0.5
			)
		else
			makeDecorPart(
				"DistantLandmarkSilhouetteTower",
				Vector3.new(20, 64, 20),
				CFrame.new(fx, 32, silZ),
				silColor,
				Enum.Material.SmoothPlastic,
				segFolder,
				0.5
			)
			makeDecorPart(
				"DistantLandmarkSilhouetteTank",
				Vector3.new(26, 16, 26),
				CFrame.new(fx, 72, silZ),
				silColor,
				Enum.Material.SmoothPlastic,
				segFolder,
				0.5
			)
		end
	end

	-- Rows 246/248/249/250/251: pooled open-air exterior scenery built
	-- exactly to the Landscape per-theme plans (14 instances/segment,
	-- Anchored/CanCollide=false/CanTouch=false/CanQuery=false/CastShadow=false,
	-- recycled through the exterior pool on despawn).
	local extFolder = Instance.new("Folder")
	extFolder.Name = "ExteriorScenery"
	extFolder.Parent = segFolder

	if plan.themeId == "suburbia" then
		-- Row 246: lowered rolling hills, white fences, far ridges and a
		-- dense low-poly pine tree line (trunk + canopy clusters, no walls).
		for _, side in { -1, 1 } do
			acquireExteriorPart(
				"hill",
				if side < 0 then "GreenHillL" else "GreenHillR",
				Vector3.new(64, 10 + (plan.segmentIndex % 3) * 3, segLen + 4),
				CFrame.new(fx + side * 80, 3.2, fz),
				rgbColor(Landscape.EXTERIOR_PALETTES.suburbiaHill),
				Enum.Material.Grass,
				extFolder
			)
			acquireExteriorPart(
				"far_ridge",
				if side < 0 then "FarRidgeL" else "FarRidgeR",
				Vector3.new(38, 26, segLen + 10),
				CFrame.new(fx + side * 118, 9, fz),
				rgbColor(Landscape.EXTERIOR_PALETTES.suburbiaFarRidge),
				Enum.Material.Grass,
				extFolder
			)
			acquireExteriorPart(
				"fence",
				if side < 0 then "WhiteFenceL" else "WhiteFenceR",
				Vector3.new(1.2, 3.4, segLen - 4),
				CFrame.new(fx + side * 46, 1.9, fz),
				Color3.fromRGB(232, 236, 240),
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Two pooled pine clusters per side: near (57) and far (76).
			for _, treeSpec in
				{
					{ x = 57, zOff = -14, trunkH = 9, canopyY = 15, canopySize = 16, far = false },
					{ x = 76, zOff = 16, trunkH = 12, canopyY = 19, canopySize = 21, far = true },
				}
			do
				acquireExteriorPart(
					"pine_trunk",
					if side < 0 then "PineTrunkL" else "PineTrunkR",
					Vector3.new(1.7, treeSpec.trunkH, 1.7),
					CFrame.new(fx + side * treeSpec.x, treeSpec.trunkH * 0.5, fz + treeSpec.zOff),
					Color3.fromRGB(110, 82, 58),
					Enum.Material.Wood,
					extFolder,
					Enum.PartType.Cylinder
				)
				acquireExteriorPart(
					"pine_canopy",
					if side < 0 then "PineCanopyL" else "PineCanopyR",
					Vector3.new(
						treeSpec.canopySize * 0.8,
						treeSpec.canopySize,
						treeSpec.canopySize * 0.8
					),
					CFrame.new(fx + side * treeSpec.x, treeSpec.canopyY, fz + treeSpec.zOff),
					if treeSpec.far
						then rgbColor(Landscape.EXTERIOR_PALETTES.forestFar)
						else rgbColor(Landscape.EXTERIOR_PALETTES.forestNear),
					Enum.Material.Grass,
					extFolder,
					Enum.PartType.Ball
				)
			end
		end
	elseif plan.themeId == "construction" then
		-- Row 250: open dusty hillsides, silhouetted tower cranes with
		-- animated jibs (row 269), mast beacons, steel lattice girders and
		-- elevated highway overpasses outside the lane.
		-- FP4 budget reconciliation (row 248): the lattice girder stands
		-- on one alternating side per segment, keeping the built total
		-- at the 14-part plan while every element stays in the theme.
		local latticeSide = if plan.segmentIndex % 2 == 0 then 1 else -1
		for _, side in { -1, 1 } do
			acquireExteriorPart(
				"hill_dirt",
				if side < 0 then "DistantHillL" else "DistantHillR",
				Vector3.new(58, 18, segLen + 4),
				CFrame.new(fx + side * 86, 7, fz),
				rgbColor(Landscape.EXTERIOR_PALETTES.constructionHill),
				Enum.Material.Sandstone,
				extFolder
			)
			acquireExteriorPart(
				"crane_mast",
				if side < 0 then "TowerCraneMastL" else "TowerCraneMastR",
				Vector3.new(3.6, 56, 3.6),
				CFrame.new(fx + side * 60, 28, fz - side * 12),
				rgbColor(Landscape.EXTERIOR_PALETTES.craneMuted),
				Enum.Material.Metal,
				extFolder
			)
			local jib = acquireExteriorPart(
				"crane_jib",
				if side < 0 then "TowerCraneJibL" else "TowerCraneJibR",
				Vector3.new(34, 2.6, 3.0),
				CFrame.new(fx + side * 52, 56, fz - side * 12),
				rgbColor(Landscape.EXTERIOR_PALETTES.craneMuted),
				Enum.Material.Metal,
				extFolder
			)
			jib:SetAttribute("RotatingCraneBoom", true)
			jib:SetAttribute("CranePivotX", fx + side * 60)
			jib:SetAttribute("CranePivotZ", fz - side * 12)
			jib:SetAttribute("CraneBaseOffsetX", -side * 8)
			jib:SetAttribute("CraneBaseOffsetZ", 0)
			local mastBeacon = acquireExteriorPart(
				"crane_beacon",
				if side < 0 then "CraneBeaconL" else "CraneBeaconR",
				Vector3.new(1.8, 1.8, 1.8),
				CFrame.new(fx + side * 60, 57.5, fz - side * 12),
				Color3.fromRGB(220, 42, 52),
				Enum.Material.Neon,
				extFolder
			)
			mastBeacon:SetAttribute("BlinkingBeacon", true)
			-- Steel lattice girder silhouette: post + long top beam
			-- (one alternating side per segment — see latticeSide above)
			if side == latticeSide then
				acquireExteriorPart(
					"lattice_post",
					if side < 0 then "LatticePostL" else "LatticePostR",
					Vector3.new(2.4, 34, 2.4),
					CFrame.new(fx + side * 52, 17, fz + 18),
					Color3.fromRGB(74, 80, 92),
					Enum.Material.Metal,
					extFolder
				)
				acquireExteriorPart(
					"lattice_beam",
					if side < 0 then "LatticeBeamL" else "LatticeBeamR",
					Vector3.new(2.2, 2.2, segLen * 0.7),
					CFrame.new(fx + side * 52, 33, fz + 18),
					Color3.fromRGB(74, 80, 92),
					Enum.Material.Metal,
					extFolder
				)
			end
		end
		acquireExteriorPart(
			"overpass",
			"HighwayOverpassL",
			Vector3.new(18, 3.5, segLen + 2),
			CFrame.new(fx - 66, 22, fz),
			rgbColor(Landscape.EXTERIOR_PALETTES.overpass),
			Enum.Material.Concrete,
			extFolder
		)
		acquireExteriorPart(
			"overpass",
			"HighwayOverpassR",
			Vector3.new(18, 3.5, segLen + 2),
			CFrame.new(fx + 66, 22, fz),
			rgbColor(Landscape.EXTERIOR_PALETTES.overpass),
			Enum.Material.Concrete,
			extFolder
		)
		-- Row 258: overpass decks rest on grounded piers, never float.
		-- FP4 budget reconciliation (rows 248/258): one elongated pier
		-- wall per side (2 parts total) instead of four point piers, so
		-- the built construction segment stays inside the 15-part
		-- exterior budget while the decks remain visibly supported.
		for _, pierSide in { -1, 1 } do
			makeDecorPart(
				"HighwayOverpassPier",
				Vector3.new(5, 20.25, segLen * 0.55),
				CFrame.new(fx + pierSide * 66, 10.1, fz),
				rgbColor(Landscape.EXTERIOR_PALETTES.overpass),
				Enum.Material.Concrete,
				extFolder
			)
		end
	else
		-- Row 249: Downtown/Main-Street/Landmark skyline — varied heights,
		-- muted palettes, uniform glowing cyan window squares (selectively
		-- lit), roof setbacks + spires, blinking rooftop beacons.
		for _, side in { -1, 1 } do
			local pal = rgbColor(Landscape.skylinePalette(plan.segmentIndex, side))
			local h1 = 52 + ((plan.segmentIndex * 13) % 36)
			local h2 = 72 + ((plan.segmentIndex * 19) % 44)
			local nearTower = acquireExteriorPart(
				"skyline",
				if side < 0 then "SkylineTowerNearL" else "SkylineTowerNearR",
				Vector3.new(22, h1, 28),
				CFrame.new(fx + side * 62, h1 * 0.5, fz - 14),
				pal,
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Uniform cyan window grid, selectively lit, on the corridor face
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
						then Color3.fromRGB(150, 232, 255)
						else Color3.fromRGB(30, 38, 54)
					pane.BackgroundTransparency = if lit then 0.3 else 0.15
					pane.BorderSizePixel = 0
					pane.Parent = wg
				end
			end
			acquireExteriorPart(
				"skyline",
				if side < 0 then "SkylineTowerFarL" else "SkylineTowerFarR",
				Vector3.new(26, h2, 30),
				CFrame.new(fx + side * 80, h2 * 0.5, fz + 14),
				pal,
				Enum.Material.SmoothPlastic,
				extFolder
			)
			-- Roof setback tier on the far tower + spire on the near tower
			local setbackH = h2 * 0.28
			acquireExteriorPart(
				"setback",
				if side < 0 then "SkylineSetbackL" else "SkylineSetbackR",
				Vector3.new(16, setbackH, 20),
				CFrame.new(fx + side * 80, h2 + setbackH * 0.5, fz + 10),
				pal,
				Enum.Material.SmoothPlastic,
				extFolder
			)
			acquireExteriorPart(
				"spire",
				if side < 0 then "SkylineSpireL" else "SkylineSpireR",
				Vector3.new(1.4, h1 * 0.35, 1.4),
				CFrame.new(fx + side * 62, h1 + h1 * 0.17, fz - 14),
				Color3.fromRGB(52, 58, 70),
				Enum.Material.Metal,
				extFolder
			)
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
				rgbColor(Landscape.EXTERIOR_PALETTES.cityGround),
				Enum.Material.Concrete,
				extFolder
			)
		end
		-- One pooled roadside tree per urban segment (row 260)
		acquireExteriorPart(
			"roadside_trunk",
			"RoadsideTrunk",
			Vector3.new(1.6, 8, 1.6),
			CFrame.new(fx + dressSide * 50, 4, fz + 22),
			Color3.fromRGB(110, 82, 58),
			Enum.Material.Wood,
			extFolder,
			Enum.PartType.Cylinder
		)
		acquireExteriorPart(
			"roadside_canopy",
			"RoadsideCanopy",
			Vector3.new(11, 14, 11),
			CFrame.new(fx + dressSide * 50, 12, fz + 22),
			rgbColor(Landscape.EXTERIOR_PALETTES.forestNear),
			Enum.Material.Grass,
			extFolder,
			Enum.PartType.Ball
		)
	end
end

-- FP4 rows 255/257/259/273: non-colliding trim kits dressing the
-- destructible structures without touching the server segment model or
-- any hitbox: material-distinct face trim, roof parapets/AC/skylights,
-- pitched suburbia roofs, scaffold X-braces, and alternating
-- yellow/black weak-point support sleeves.
local function addStructureTrim(
	segFolder: Folder,
	courseIndex: number,
	plan: SegmentPlan,
	spec: FieldPartSpec
)
	local worldPos = LaneLayout.toWorld(courseIndex, spec.position)
	local wx, wy, wz = worldPos[1], worldPos[2], worldPos[3]
	local frontZ = wz + spec.size[3] * 0.5

	-- Row 259: unmistakable material face trim on wide wall panels.
	if spec.kind == "wall" and spec.size[1] >= 9 then
		if spec.materialId == "glass" then
			for _, mx in { -0.22, 0.22 } do
				makeDecorPart(
					spec.id .. "_Mullion",
					Vector3.new(0.55, spec.size[2] * 0.92, 0.3),
					CFrame.new(wx + mx * spec.size[1], wy, frontZ + 0.18),
					Color3.fromRGB(24, 34, 48),
					Enum.Material.Metal,
					segFolder
				)
			end
			makeDecorPart(
				spec.id .. "_MullionCross",
				Vector3.new(spec.size[1] * 0.92, 0.55, 0.3),
				CFrame.new(wx, wy, frontZ + 0.18),
				Color3.fromRGB(24, 34, 48),
				Enum.Material.Metal,
				segFolder
			)
		elseif spec.materialId == "wood" then
			for _, my in { -0.42, 0.42 } do
				makeDecorPart(
					spec.id .. "_FramingStrip",
					Vector3.new(spec.size[1], 0.8, 0.3),
					CFrame.new(wx, wy + my * spec.size[2], frontZ + 0.18),
					Color3.fromRGB(226, 180, 122),
					Enum.Material.SmoothPlastic,
					segFolder
				)
			end
			for _, mx in { -0.25, 0.25 } do
				makeDecorPart(
					spec.id .. "_FramingBatten",
					Vector3.new(0.7, spec.size[2] * 0.92, 0.3),
					CFrame.new(wx + mx * spec.size[1], wy, frontZ + 0.18),
					Color3.fromRGB(226, 180, 122),
					Enum.Material.SmoothPlastic,
					segFolder
				)
			end
		elseif spec.materialId == "stone" then
			makeDecorPart(
				spec.id .. "_FoundationStrip",
				Vector3.new(spec.size[1], 1.6, 0.35),
				CFrame.new(wx, wy - spec.size[2] * 0.5 + 0.8, frontZ + 0.2),
				Color3.fromRGB(92, 96, 104),
				Enum.Material.Concrete,
				segFolder
			)
			for _, my in { -0.22, 0.22 } do
				makeDecorPart(
					spec.id .. "_CourseStrip",
					Vector3.new(spec.size[1], 0.9, 0.35),
					CFrame.new(wx, wy + my * spec.size[2], frontZ + 0.2),
					Color3.fromRGB(92, 96, 104),
					Enum.Material.Concrete,
					segFolder
				)
			end
		elseif spec.materialId == "steel" then
			local blockW = spec.size[1] / 4
			for i = 0, 3 do
				local isBlack = i % 2 == 1
				makeDecorPart(
					spec.id .. "_HazardBlock_" .. tostring(i),
					Vector3.new(blockW * 0.92, 1.8, 0.35),
					CFrame.new(
						wx - spec.size[1] * 0.5 + blockW * (i + 0.5),
						wy - spec.size[2] * 0.5 + 0.9,
						frontZ + 0.2
					),
					if isBlack then Color3.fromRGB(20, 22, 28) else Color3.fromRGB(250, 204, 21),
					Enum.Material.SmoothPlastic,
					segFolder
				)
			end
		end
	end

	-- Row 255: multi-bay warehouse doors on ground-storey construction towers.
	if
		(plan.themeId == "construction" or plan.archetypeId == "scaffold_field")
		and spec.kind == "wall"
		and string.find(spec.id, "_s1_win", 1, true) ~= nil
		and spec.size[1] >= 10
	then
		for bay = 1, 3 do
			makeDecorPart(
				spec.id .. "_WarehouseBay" .. tostring(bay),
				Vector3.new(2.6, spec.size[2] * 0.62, 0.35),
				CFrame.new(
					wx + (bay - 2) * spec.size[1] * 0.3,
					wy - spec.size[2] * 0.16,
					frontZ + 0.22
				),
				Color3.fromRGB(52, 58, 70),
				Enum.Material.Metal,
				segFolder
			)
		end
	end

	-- Row 262: giant billboard ad face on billboard walls.
	if spec.kind == "wall" and string.find(spec.id, "billboard", 1, true) ~= nil then
		local adPanel = makeDecorPart(
			spec.id .. "_BillboardAd",
			Vector3.new(spec.size[1] * 0.9, spec.size[2] * 0.72, 0.3),
			CFrame.new(wx, wy, frontZ + 0.35),
			Color3.fromRGB(250, 204, 21),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		for _, adFace in { Enum.NormalId.Back, Enum.NormalId.Front } do
			local adGui = Instance.new("SurfaceGui")
			adGui.Name = "BillboardAdGui"
			adGui.Face = adFace
			adGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			adGui.PixelsPerStud = 10
			adGui.Parent = adPanel
			local adLbl = Instance.new("TextLabel")
			adLbl.Size = UDim2.fromScale(1, 1)
			adLbl.BackgroundTransparency = 1
			adLbl.Font = Enum.Font.FredokaOne
			adLbl.Text = "DEMOLISH!"
			adLbl.TextColor3 = Color3.fromRGB(16, 24, 42)
			adLbl.TextScaled = true
			adLbl.Parent = adGui
		end
	end

	-- Rows 255/262: steel truss diagonals make skybridges read as truss spans.
	if spec.kind == "wall" and string.find(spec.id, "_truss", 1, true) ~= nil then
		for diag = 1, 5 do
			local diagAng = if diag % 2 == 0 then math.rad(38) else -math.rad(38)
			makeDecorPart(
				spec.id .. "_TrussDiag" .. tostring(diag),
				Vector3.new(0.7, spec.size[2] * 1.15, 0.3),
				CFrame.new(wx + (diag - 3) * spec.size[1] * 0.18, wy, frontZ + 0.25)
					* CFrame.Angles(0, 0, diagAng),
				Color3.fromRGB(74, 80, 92),
				Enum.Material.Metal,
				segFolder
			)
		end
	end

	-- Row 257: roof parapets, deterministic AC units and skylights.
	-- Tower slabs only take the kit on the top slab, so intermediate
	-- storey slabs never sprout skylights through the next facade.
	local trimEligible = Landscape.isTrimEligibleRoof(spec.id, spec.kind)
	if trimEligible and string.find(spec.id, "_slab", 1, true) ~= nil then
		local unitToken = string.match(spec.id, "_(twr%d+)_")
		if unitToken ~= nil then
			for _, other in plan.parts do
				if
					other.kind == "roof"
					and string.find(other.id, "_" .. unitToken .. "_", 1, true) ~= nil
					and string.find(other.id, "_slab", 1, true) ~= nil
					and other.position[2] > spec.position[2] + 0.01
				then
					trimEligible = false
					break
				end
			end
		end
	end
	if trimEligible and spec.size[1] >= 12 then
		local topY = wy + spec.size[2] * 0.5
		local parapetColor = Color3.fromRGB(52, 58, 70)
		makeDecorPart(
			spec.id .. "_ParapetFront",
			Vector3.new(spec.size[1] + 0.4, 1.3, 0.7),
			CFrame.new(wx, topY + 0.6, wz + spec.size[3] * 0.5),
			parapetColor,
			Enum.Material.Metal,
			segFolder
		)
		makeDecorPart(
			spec.id .. "_ParapetBack",
			Vector3.new(spec.size[1] + 0.4, 1.3, 0.7),
			CFrame.new(wx, topY + 0.6, wz - spec.size[3] * 0.5),
			parapetColor,
			Enum.Material.Metal,
			segFolder
		)
		makeDecorPart(
			spec.id .. "_ParapetLeft",
			Vector3.new(0.7, 1.3, spec.size[3] + 0.4),
			CFrame.new(wx - spec.size[1] * 0.5, topY + 0.6, wz),
			parapetColor,
			Enum.Material.Metal,
			segFolder
		)
		makeDecorPart(
			spec.id .. "_ParapetRight",
			Vector3.new(0.7, 1.3, spec.size[3] + 0.4),
			CFrame.new(wx + spec.size[1] * 0.5, topY + 0.6, wz),
			parapetColor,
			Enum.Material.Metal,
			segFolder
		)
		local trimHash = plan.segmentIndex * 3 + math.floor(spec.size[1] + 0.5)
		if trimHash % 2 == 0 then
			makeDecorPart(
				spec.id .. "_ACUnit",
				Vector3.new(3.4, 2.2, 3.4),
				CFrame.new(wx + spec.size[1] * 0.22, topY + 1.1, wz - spec.size[3] * 0.18),
				Color3.fromRGB(120, 126, 136),
				Enum.Material.Metal,
				segFolder
			)
		end
		makeDecorPart(
			spec.id .. "_Skylight",
			Vector3.new(4.2, 0.55, 3.2),
			CFrame.new(wx - spec.size[1] * 0.2, topY + 0.28, wz + spec.size[3] * 0.12),
			Color3.fromRGB(150, 226, 255),
			Enum.Material.Glass,
			segFolder,
			0.35
		)
	end

	-- Row 255: pitched roofs make suburbia shops read as homes, not slabs.
	if
		plan.themeId == "suburbia"
		and string.find(spec.id, "_shop", 1, true) ~= nil
		and spec.kind == "roof"
	then
		local pitchSize = Vector3.new(spec.size[1] * 0.62, 0.55, spec.size[3] + 1.2)
		makeDecorPart(
			spec.id .. "_PitchRoofL",
			pitchSize,
			CFrame.new(wx - spec.size[1] * 0.26, wy + 2.6, wz) * CFrame.Angles(0, 0, math.rad(26)),
			Color3.fromRGB(146, 74, 52),
			Enum.Material.SmoothPlastic,
			segFolder
		)
		makeDecorPart(
			spec.id .. "_PitchRoofR",
			pitchSize,
			CFrame.new(wx + spec.size[1] * 0.26, wy + 2.6, wz) * CFrame.Angles(0, 0, math.rad(-26)),
			Color3.fromRGB(146, 74, 52),
			Enum.Material.SmoothPlastic,
			segFolder
		)
	end

	-- Row 255: scaffold X-braces under water-tower/billboard decks.
	if
		(plan.themeId == "construction" or plan.archetypeId == "scaffold_field")
		and string.find(spec.id, "_wt", 1, true) ~= nil
		and spec.kind == "roof"
	then
		for _, braceAng in { math.rad(32), -math.rad(32) } do
			makeDecorPart(
				spec.id .. "_ScaffoldBrace",
				Vector3.new(0.7, wy * 0.95, 0.5),
				CFrame.new(wx, wy * 0.45, wz + 2) * CFrame.Angles(0, 0, braceAng),
				Color3.fromRGB(74, 80, 92),
				Enum.Material.Metal,
				segFolder
			)
		end
	end

	-- Row 273: tall weak-point supports wear alternating yellow/black
	-- hazard sleeves so the collapse point reads at speed.
	if spec.isWeakPoint and spec.kind == "support" and spec.size[2] >= 8 then
		local blocks = 4
		for i = 1, blocks do
			local isBlack = i % 2 == 0
			makeDecorPart(
				if isBlack
					then spec.id .. "_WeakPointHazardBlack_" .. tostring(i)
					else spec.id .. "_WeakPointHazard",
				Vector3.new(spec.size[1] + 0.35, spec.size[2] / blocks * 0.8, spec.size[3] + 0.35),
				CFrame.new(wx, wy - spec.size[2] * 0.5 + (i - 0.5) * spec.size[2] / blocks, wz),
				if isBlack then Color3.fromRGB(20, 22, 28) else Color3.fromRGB(250, 204, 21),
				if isBlack then Enum.Material.SmoothPlastic else Enum.Material.Neon,
				segFolder,
				if isBlack then 0.05 else 0.15
			)
		end
	end
end

-- Forward declaration: the overlay builder is defined below applyCrackAndBreak's
-- neighbours; pre-cracked ruins (item 69) call it at build time.
local applyCrackSurfaceOverlay: (BasePart, number) -> ()

function FieldBuilder.buildSegment(built: BuiltCourse, plan: SegmentPlan)
	if built.destroyed or built.segmentFolders[plan.segmentIndex] ~= nil then
		return
	end

	local segFolder = Instance.new("Folder")
	segFolder.Name = "Segment_" .. tostring(plan.segmentIndex)
	segFolder:SetAttribute("ThemeId", plan.themeId)
	segFolder:SetAttribute("ArchetypeId", plan.archetypeId)
	segFolder:SetAttribute("Seed", plan.seed)
	-- FP5 Section 4 authored tags (items 76-100).
	segFolder:SetAttribute("SignatureId", plan.signatureId or "")
	segFolder:SetAttribute("DailyTwistId", plan.dailyTwistId or "")
	segFolder:SetAttribute("ElevationOffset", plan.elevationOffset)
	segFolder:SetAttribute("IsBreatherValley", plan.isBreatherValley)
	segFolder:SetAttribute("IsForkSegment", plan.isForkSegment)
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
			addPropDecal(part, "🔥", Color3.fromRGB(185, 22, 22), Color3.fromRGB(255, 236, 120)) -- row 282 flame decal
			makeDecorPart(
				spec.id .. "_HazardBand",
				Vector3.new(0.8, spec.size[2] + 0.3, spec.size[3] + 0.3),
				part.CFrame,
				Color3.fromRGB(250, 204, 21),
				Enum.Material.Neon,
				segFolder
			).Shape =
				Enum.PartType.Cylinder
			local blastRing = makeDecorPart(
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
			)
			blastRing.Shape = Enum.PartType.Cylinder
			blastRing:SetAttribute("PulsingBaseRing", true) -- row 282: faint ring pulses
			-- Row 282: barrel CLUSTER — two flanking mini-barrels + orange flame tip.
			for _, sideX in { -1, 1 } do
				local sideBarrel = makeDecorPart(
					spec.id .. "_SideBarrel" .. if sideX < 0 then "L" else "R",
					Vector3.new(2.4, spec.size[2] * 0.7, spec.size[3] * 0.7),
					CFrame.new(
						worldPos[1] + sideX * spec.size[1] * 0.62,
						worldPos[2] - 0.6,
						worldPos[3]
					) * CFrame.Angles(0, 0, math.rad(90)),
					Color3.fromRGB(220, 38, 28),
					Enum.Material.SmoothPlastic,
					segFolder
				)
				sideBarrel.Shape = Enum.PartType.Cylinder
			end
			local flameTip = makeDecorPart(
				spec.id .. "_FlameTip",
				Vector3.new(1.8, 2.4, 1.8),
				CFrame.new(worldPos[1], worldPos[2] + spec.size[2] * 0.5 + 1.0, worldPos[3]),
				Color3.fromRGB(255, 140, 36),
				Enum.Material.Neon,
				segFolder,
				0.25
			)
			flameTip.Shape = Enum.PartType.Ball
			-- Row 258: hazard props stand on a visible post, never float.
			local standBottom = worldPos[2] - spec.size[2] * 0.5
			if standBottom > 2 then
				makeDecorPart(
					spec.id .. "_Stand",
					Vector3.new(2.2, standBottom, 2.2),
					CFrame.new(worldPos[1], standBottom * 0.5, worldPos[3]),
					Color3.fromRGB(52, 58, 70),
					Enum.Material.Metal,
					segFolder
				)
			end
		elseif spec.kind == "tanker" then
			-- Row 280: cylindrical red-and-white hazard tanker + bold FUEL decal.
			part.Shape = Enum.PartType.Cylinder
			part.Color = Color3.fromRGB(239, 36, 36)
			part.Material = Enum.Material.Metal
			part.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
				* CFrame.Angles(0, math.rad(90), 0)
			addPropDecal(part, "FUEL", Color3.fromRGB(154, 52, 18), Color3.fromRGB(255, 238, 180))
			-- Row 280: white sleeve band around the red tank.
			local whiteSleeve = makeDecorPart(
				spec.id .. "_WhiteSleeve",
				Vector3.new(spec.size[1] * 0.42, spec.size[2] + 0.35, spec.size[3] + 0.35),
				part.CFrame,
				Color3.fromRGB(240, 244, 248),
				Enum.Material.SmoothPlastic,
				segFolder
			)
			whiteSleeve.Shape = Enum.PartType.Cylinder
			local tankerRing = makeDecorPart(
				spec.id .. "_BaseRing",
				Vector3.new(0.3, spec.size[1] + 3.2, spec.size[1] + 3.2),
				CFrame.new(
					worldPos[1],
					math.max(0.5, worldPos[2] - spec.size[2] * 0.5),
					worldPos[3]
				) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(52, 232, 112),
				Enum.Material.Neon,
				segFolder,
				0.35
			)
			tankerRing.Shape = Enum.PartType.Cylinder
			tankerRing:SetAttribute("PulsingBaseRing", true) -- row 280: green/orange pulse
			-- Row 258: hazard props stand on a visible post, never float.
			local standBottom = worldPos[2] - spec.size[2] * 0.5
			if standBottom > 2 then
				makeDecorPart(
					spec.id .. "_Stand",
					Vector3.new(2.2, standBottom, 2.2),
					CFrame.new(worldPos[1], standBottom * 0.5, worldPos[3]),
					Color3.fromRGB(52, 58, 70),
					Enum.Material.Metal,
					segFolder
				)
			end
		elseif spec.kind == "depot" then
			-- Oversized electric-cyan capacitor shield depot + decal + pulsing base ring (Row 42)
			part.Color = Color3.fromRGB(14, 165, 233)
			part.Material = Enum.Material.Metal
			addPropDecal(part, "SHIELD", Color3.fromRGB(12, 74, 110), Color3.fromRGB(210, 246, 255))
			-- Row 281: glowing capacitor core + top terminal + side rails.
			local coreGlow = makeDecorPart(
				spec.id .. "_CoreGlow",
				Vector3.new(0.9, spec.size[2] * 0.55, spec.size[3] * 0.55),
				CFrame.new(worldPos[1], worldPos[2], worldPos[3] + spec.size[3] * 0.5 + 0.55)
					* CFrame.Angles(0, math.rad(90), 0),
				Color3.fromRGB(165, 243, 252),
				Enum.Material.Neon,
				segFolder
			)
			coreGlow.Shape = Enum.PartType.Cylinder
			makeDecorPart(
				spec.id .. "_Terminal",
				Vector3.new(1.6, 1.4, 1.6),
				CFrame.new(worldPos[1], worldPos[2] + spec.size[2] * 0.5 + 0.6, worldPos[3]),
				Color3.fromRGB(56, 189, 248),
				Enum.Material.Neon,
				segFolder
			)
			for _, sideX in { -1, 1 } do
				makeDecorPart(
					spec.id .. "_CapacitorRail" .. if sideX < 0 then "L" else "R",
					Vector3.new(0.7, spec.size[2] * 0.95, 0.7),
					CFrame.new(
						worldPos[1] + sideX * (spec.size[1] * 0.5 - 0.4),
						worldPos[2],
						worldPos[3] + spec.size[3] * 0.5 + 0.3
					),
					Color3.fromRGB(12, 74, 110),
					Enum.Material.Metal,
					segFolder
				)
			end
			local depotRing = makeDecorPart(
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
			)
			depotRing.Shape = Enum.PartType.Cylinder
			depotRing:SetAttribute("PulsingBaseRing", true)
			-- Row 258: hazard props stand on a visible post, never float.
			local standBottom = worldPos[2] - spec.size[2] * 0.5
			if standBottom > 2 then
				makeDecorPart(
					spec.id .. "_Stand",
					Vector3.new(2.2, standBottom, 2.2),
					CFrame.new(worldPos[1], standBottom * 0.5, worldPos[3]),
					Color3.fromRGB(52, 58, 70),
					Enum.Material.Metal,
					segFolder
				)
			end
		elseif spec.isCore then
			-- Recognizable 3D Landmark Cores (v2.3 Row 191): Water Tower, Bank Vault, Radar Dish, Power Reactor
			local coreVariant = ""
			if Landscape.isLandmarkSegment(plan.segmentIndex, plan.archetypeId) then
				coreVariant = Landscape.landmarkVariantFor(plan.segmentIndex)
			end
			local coreKind = plan.segmentIndex % 4
			if
				spec.variant == "water_tower"
				or coreVariant == "water_tower"
				or coreVariant == "refinery_tank_farm"
			then
				coreKind = 0
			elseif coreVariant == "suspension_bridge" then
				coreKind = 2
			elseif spec.variant == "bank_vault" or coreVariant ~= "" then
				coreKind = 1
			end
			if coreKind == 0 then
				-- Water Tower on stilts
				part.Shape = Enum.PartType.Cylinder
				if spec.variant == "water_tower" then
					-- FP5 item 61: pressurized tank reads as translucent blue.
					part.Color = Color3.fromRGB(125, 211, 252)
					part.Material = Enum.Material.Glass
					part.Transparency = 0.35
				else
					part.Color = Color3.fromRGB(224, 58, 58)
					part.Material = Enum.Material.SmoothPlastic
				end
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
				-- Row 256: red-and-white water tower; refinery tank added.
				local towerBand = makeDecorPart(
					spec.id .. "_TowerBand",
					Vector3.new(2.2, spec.size[1] + 0.5, spec.size[2] + 0.5),
					part.CFrame,
					Color3.fromRGB(240, 244, 248),
					Enum.Material.SmoothPlastic,
					segFolder
				)
				towerBand.Shape = Enum.PartType.Cylinder
				if coreVariant == "refinery_tank_farm" then
					for _, sideX in { -8.5, 8.5 } do
						local sideTank = makeDecorPart(
							spec.id .. "_SideTank",
							Vector3.new(7, 3.2, 3.2),
							CFrame.new(worldPos[1] + sideX, worldPos[2] - 1, worldPos[3])
								* CFrame.Angles(0, 0, math.rad(90)),
							Color3.fromRGB(232, 110, 32),
							Enum.Material.Metal,
							segFolder
						)
						sideTank.Shape = Enum.PartType.Cylinder
						makeDecorPart(
							spec.id .. "_TankPost",
							Vector3.new(1.2, 6, 1.2),
							CFrame.new(worldPos[1] + sideX, worldPos[2] - 6, worldPos[3]),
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
				for _, barY in { -2.2, 2.2 } do
					makeDecorPart(
						spec.id .. "_VaultBar",
						Vector3.new(spec.size[1] * 0.9, 0.7, 0.4),
						CFrame.new(
							worldPos[1],
							worldPos[2] + barY,
							worldPos[3] + spec.size[3] * 0.5 + 0.25
						),
						Color3.fromRGB(52, 58, 70),
						Enum.Material.Metal,
						segFolder
					)
				end
				if spec.variant == "bank_vault" then
					-- FP5 item 62: gleaming gold-bar stacks behind the shell.
					for barIdx = 1, 3 do
						makeDecorPart(
							spec.id .. "_GoldBar" .. tostring(barIdx),
							Vector3.new(2.6, 1.1, 0.8),
							CFrame.new(
								worldPos[1] + (barIdx - 2) * 2.2,
								worldPos[2] - spec.size[2] * 0.28,
								worldPos[3] + spec.size[3] * 0.5 + 0.45
							),
							Color3.fromRGB(252, 212, 44),
							Enum.Material.Metal,
							segFolder
						)
					end
				end
				if coreVariant == "clocktower" or plan.signatureId == "clocktower_square" then
					local clockFace = makeDecorPart(
						spec.id .. "_ClockFace",
						Vector3.new(0.35, 4.6, 4.6),
						CFrame.new(
							worldPos[1],
							worldPos[2],
							worldPos[3] + spec.size[3] * 0.5 + 0.75
						) * CFrame.Angles(0, math.rad(90), 0),
						Color3.fromRGB(245, 247, 250),
						Enum.Material.SmoothPlastic,
						segFolder
					)
					clockFace.Shape = Enum.PartType.Cylinder
					makeDecorPart(
						spec.id .. "_ClockHandUp",
						Vector3.new(0.35, 2.2, 0.25),
						CFrame.new(
							worldPos[1],
							worldPos[2] + 0.9,
							worldPos[3] + spec.size[3] * 0.5 + 1.05
						),
						Color3.fromRGB(24, 30, 42),
						Enum.Material.SmoothPlastic,
						segFolder
					)
					makeDecorPart(
						spec.id .. "_ClockHandRight",
						Vector3.new(1.8, 0.35, 0.25),
						CFrame.new(
							worldPos[1] + 0.75,
							worldPos[2],
							worldPos[3] + spec.size[3] * 0.5 + 1.05
						),
						Color3.fromRGB(24, 30, 42),
						Enum.Material.SmoothPlastic,
						segFolder
					)
				end
			elseif coreKind == 2 then
				-- Radar Dish on pedestal
				part.Shape = Enum.PartType.Ball
				part.Color = Color3.fromRGB(238, 244, 252)
				part.Material = Enum.Material.Metal
				part.Size = Vector3.new(spec.size[1], spec.size[2] * 0.45, spec.size[3])
				makeDecorPart(
					spec.id .. "_RadarSpire",
					Vector3.new(0.7, 6.0, 0.7),
					CFrame.new(worldPos[1], worldPos[2] + 3.8, worldPos[3]),
					Color3.fromRGB(246, 118, 24),
					Enum.Material.Neon,
					segFolder
				)
				makeDecorPart(
					spec.id .. "_DishFeedArm",
					Vector3.new(0.4, 4.5, 0.4),
					CFrame.new(worldPos[1], worldPos[2] + 4.2, worldPos[3] + 1.5)
						* CFrame.Angles(math.rad(35), 0, 0),
					Color3.fromRGB(52, 58, 70),
					Enum.Material.Metal,
					segFolder
				)
				local feedTip = makeDecorPart(
					spec.id .. "_DishFeedTip",
					Vector3.new(1.1, 1.1, 1.1),
					CFrame.new(worldPos[1], worldPos[2] + 5.6, worldPos[3] - 1.2),
					Color3.fromRGB(246, 118, 24),
					Enum.Material.Neon,
					segFolder
				)
				feedTip.Shape = Enum.PartType.Ball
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
			if coreVariant == "suspension_bridge" then
				for _, cableSide in { -1, 1 } do
					makeDecorPart(
						spec.id .. "_SuspensionCable",
						Vector3.new(29, 0.5, 0.5),
						CFrame.new(worldPos[1] + cableSide * 13, worldPos[2] - 6.5, worldPos[3])
							* CFrame.Angles(0, 0, cableSide * -0.464),
						Color3.fromRGB(52, 58, 70),
						Enum.Material.Metal,
						segFolder
					)
				end
			end
			part.CastShadow = Landscape.castShadowFor(spec.materialId, spec.size[2], spec.kind)
			addCoreBullseye(part)
		else
			-- Row 259: material visuals from the Landscape table (glossy
			-- cyan glass, plank wood, brick stone, diamond-plate steel);
			-- wood/stone keep a subtle per-segment palette shift.
			local matVis = Landscape.materialVisual(spec.materialId)
			local palIdx = (plan.segmentIndex % 4) + 1
			if spec.materialId == "glass" then
				part.Color = rgbColor(matVis.rgb)
				part.Material = materialEnumFromName(matVis.material)
				part.Transparency = matVis.transparency
				part.Reflectance = matVis.reflectance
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
				part.Material = materialEnumFromName(matVis.material)
			elseif spec.materialId == "stone" then
				local stonePal = {
					Color3.fromRGB(148, 152, 160),
					Color3.fromRGB(164, 142, 132),
					Color3.fromRGB(136, 144, 156),
					Color3.fromRGB(158, 150, 140),
				}
				part.Color = stonePal[palIdx]
				part.Material = materialEnumFromName(matVis.material)
			elseif spec.materialId == "steel" then
				part.Color = rgbColor(matVis.rgb)
				part.Material = materialEnumFromName(matVis.material)
				part.Reflectance = matVis.reflectance
			else
				part.Color = Color3.fromRGB(matDef.color[1], matDef.color[2], matDef.color[3])
			end
			-- Row 270: selective CastShadow (steel always, tall stone/wood,
			-- never glass); Low graphics disables GlobalShadows client-side.
			part.CastShadow = Landscape.castShadowFor(spec.materialId, spec.size[2], spec.kind)
		end

		part:SetAttribute("MaterialId", spec.materialId)
		part:SetAttribute("PartKind", spec.kind)
		part:SetAttribute(
			"Health",
			if spec.isPreCracked == true
				then math.max(1, math.floor(spec.maxHealth * 0.66))
				else spec.maxHealth
		)
		part:SetAttribute("MaxHealth", spec.maxHealth)
		part:SetAttribute("CrackState", if spec.isPreCracked == true then 1 else 0)
		part:SetAttribute("SegmentIndex", plan.segmentIndex)
		part.Parent = segFolder

		-- FP5 Section 3 authored variant visuals (items 52/61-65/69).
		part:SetAttribute("Variant", spec.variant or "")
		if spec.isKeystone == true then
			-- Item 52: keystone columns are unmistakable yellow truss.
			part:SetAttribute("IsKeystone", true)
			part.Color = Color3.fromRGB(250, 204, 21)
			part.Material = Enum.Material.Neon
			for _, trussAng in { 35, -35 } do
				makeDecorPart(
					spec.id .. "_KeystoneTruss" .. tostring(trussAng),
					Vector3.new(0.7, spec.size[2] * 0.92, 0.7),
					part.CFrame
						* CFrame.new(0, 0, spec.size[3] * 0.5 + 0.45)
						* CFrame.Angles(0, 0, math.rad(trussAng)),
					Color3.fromRGB(250, 204, 21),
					Enum.Material.Neon,
					segFolder
				)
			end
		end
		if spec.isPreCracked == true then
			-- Item 69: weathered ruins show the 66% crack state from spawn.
			applyCrackSurfaceOverlay(part, 1)
		end
		if spec.variant == "billboard_frame" then
			-- Item 63: neon-edged rooftop frame reads as a fragile target.
			for _, edgeSide in { -1, 1 } do
				makeDecorPart(
					spec.id .. "_FrameEdge" .. tostring(edgeSide),
					Vector3.new(0.6, spec.size[2], 0.6),
					part.CFrame * CFrame.new(edgeSide * spec.size[1] * 0.5, 0, spec.size[3] * 0.5),
					Color3.fromRGB(56, 189, 248),
					Enum.Material.Neon,
					segFolder
				)
			end
		end
		if spec.variant == "skybridge" then
			-- Item 65: glass skybridge panels get bright neon rails.
			for _, railY in { -1, 1 } do
				makeDecorPart(
					spec.id .. "_SkyRail" .. tostring(railY),
					Vector3.new(spec.size[1], 0.5, 0.5),
					part.CFrame
						* CFrame.new(0, railY * spec.size[2] * 0.5, spec.size[3] * 0.5 + 0.2),
					Color3.fromRGB(56, 189, 248),
					Enum.Material.Neon,
					segFolder
				)
			end
		end
		if spec.variant == "crane_load" then
			-- Item 64: hazard-striped concrete slab on the crane cable.
			makeDecorPart(
				spec.id .. "_LoadStripe",
				Vector3.new(spec.size[1] * 0.96, 0.8, spec.size[3] + 0.3),
				part.CFrame * CFrame.new(0, spec.size[2] * 0.5, 0),
				Color3.fromRGB(250, 204, 21),
				Enum.Material.Neon,
				segFolder
			)
		end
		if spec.variant == "crane_cable" then
			-- Item 64: the single snap target glows amber over the slab.
			part.Color = Color3.fromRGB(255, 140, 36)
			part.Material = Enum.Material.Neon
		end

		addStructureTrim(segFolder, built.courseIndex, plan, spec)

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
				-- Row 277: jerrycan handle bar + hazard stripe over the lime cell.
				makeDecorPart(
					"CanHandle",
					Vector3.new(2.4, 0.55, 1.1),
					CFrame.new(px, py + 2.15, pz),
					Color3.fromRGB(249, 115, 22),
					Enum.Material.SmoothPlastic,
					pModel
				)
				makeDecorPart(
					"CanStripe",
					Vector3.new(3.3, 0.7, 0.25),
					CFrame.new(px, py - 0.4, pz + 1.05),
					Color3.fromRGB(249, 115, 22),
					Enum.Material.SmoothPlastic,
					pModel
				)
				makeDecorPart(
					"CanCap",
					Vector3.new(1.6, 0.9, 1.4),
					CFrame.new(px, py + 2.4, pz),
					Color3.fromRGB(249, 115, 22),
					Enum.Material.SmoothPlastic,
					pModel
				)
			elseif slot.kind == "shield" then
				-- Row 277: chunky electric-cyan hex shield with glowing core + rim.
				body.Shape = Enum.PartType.Cylinder
				body.Size = Vector3.new(1.1, 4.6, 4.6)
				body.CFrame = CFrame.new(px, py, pz) * CFrame.Angles(0, math.rad(90), 0)
				local shieldCore = makeDecorPart(
					"ShieldCoreGlow",
					Vector3.new(0.7, 2.6, 2.6),
					CFrame.new(px, py, pz + 0.35) * CFrame.Angles(0, math.rad(90), 0),
					Color3.fromRGB(210, 246, 255),
					Enum.Material.Neon,
					pModel
				)
				shieldCore.Shape = Enum.PartType.Cylinder
				local shieldRim = makeDecorPart(
					"ShieldRim",
					Vector3.new(0.5, 5.2, 5.2),
					CFrame.new(px, py, pz + 0.7) * CFrame.Angles(0, math.rad(90), 0),
					Color3.fromRGB(36, 198, 255),
					Enum.Material.Neon,
					pModel,
					0.35
				)
				shieldRim.Shape = Enum.PartType.Cylinder
			else
				-- Row 277: spinning gold Rubble Crate with a bright star burst face.
				body.Size = Vector3.new(3.6, 3.6, 3.6)
				body.CFrame = CFrame.new(px, py, pz) * CFrame.Angles(math.rad(45), math.rad(45), 0)
				makeDecorPart(
					"CrateBand",
					Vector3.new(3.8, 0.8, 3.8),
					CFrame.new(px, py, pz),
					Color3.fromRGB(146, 64, 14),
					Enum.Material.Metal,
					pModel
				)
				for _, spikeAng in { 0, math.rad(45), math.rad(90), math.rad(135) } do
					makeDecorPart(
						"StarSpike",
						Vector3.new(5.4, 0.9, 0.5),
						CFrame.new(px, py, pz + 2.7) * CFrame.Angles(0, 0, spikeAng), -- proud of the spinning crate
						Color3.fromRGB(255, 243, 176),
						Enum.Material.Neon,
						pModel
					)
				end
			end
			body.Parent = pModel
			pModel.PrimaryPart = body

			-- Tall, thin vertical light-pillar beacon visible from 250+ studs (Row 42)
			local pillar = makeDecorPart(
				"LightPillarBeacon",
				Vector3.new(0.65, PickupJuice.PICKUP_BEACON_HEIGHT, 0.65),
				CFrame.new(px, PickupJuice.PICKUP_BEACON_HEIGHT * 0.5, pz),
				mainColor,
				Enum.Material.Neon,
				pModel,
				PickupJuice.PICKUP_BEACON_TRANSPARENCY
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
			bb.Size =
				UDim2.fromOffset(PickupJuice.PICKUP_BADGE_SIZE_PX, PickupJuice.PICKUP_BADGE_SIZE_PX)
			bb.StudsOffset = Vector3.new(0, 3.8, 0)
			bb.MaxDistance = PickupJuice.PICKUP_BADGE_MAX_DISTANCE -- row 279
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

		-- FP5 item 260: exactly 2 opposing Beam helix segments (was 3
		-- stacked ribbons + a translucent inner column = alpha overdraw).
		for h = 1, 2 do
			local ang = (h - 1) * math.pi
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
				NumberSequenceKeypoint.new(0.25, 0.12),
				NumberSequenceKeypoint.new(0.75, 0.12),
				NumberSequenceKeypoint.new(1, 0.90),
			})
			beam.Width0 = PickupJuice.UPDRAFT_BEAM_WIDTH -- row 283 bold helices
			beam.Width1 = PickupJuice.UPDRAFT_BEAM_WIDTH * 0.8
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
		chevBB:SetAttribute("BaseOffsetY", colHeight * 0.45) -- row 283 animated chevrons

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

	-- FP5 item 91: Moving Props -- wrecking balls swing from crane
	-- masts and drones drift their centres. Anchored, non-colliding
	-- decor (zero physics); the client animates each tagged part with
	-- the deterministic Landscape.movingPropOffset math.
	for _, mover in plan.movingProps do
		local pivotWorld = LaneLayout.toWorld(built.courseIndex, mover.pivot)
		local mpx, mpy, mpz = pivotWorld[1], pivotWorld[2], pivotWorld[3]
		local moverModel = Instance.new("Model")
		moverModel.Name = "MovingProp_" .. mover.id
		moverModel:SetAttribute("MovingPropKind", mover.kind)
		moverModel:SetAttribute("MovingPropPivotX", mpx)
		moverModel:SetAttribute("MovingPropPivotY", mpy)
		moverModel:SetAttribute("MovingPropPivotZ", mpz)
		moverModel:SetAttribute("MovingPropRadius", mover.radius)
		moverModel:SetAttribute("MovingPropPhase", mover.phase)
		moverModel:SetAttribute("MovingPropSpeed", mover.speed)
		moverModel.Parent = segFolder
		if mover.kind == "wrecking_ball" then
			makeDecorPart(
				mover.id .. "_Mast",
				Vector3.new(1.4, mpy, 1.4),
				CFrame.new(mpx, mpy * 0.5, mpz),
				Color3.fromRGB(74, 80, 92),
				Enum.Material.Metal,
				segFolder
			)
			local cable = makeDecorPart(
				mover.id .. "_Cable",
				Vector3.new(0.5, mover.radius, 0.5),
				CFrame.new(mpx, mpy - mover.radius * 0.5, mpz),
				Color3.fromRGB(40, 44, 54),
				Enum.Material.Metal,
				moverModel
			)
			cable:SetAttribute("SwingRadius", mover.radius * 0.5)
			local ball = makeDecorPart(
				mover.id .. "_Ball",
				Vector3.new(4.2, 4.2, 4.2),
				CFrame.new(mpx, mpy - mover.radius, mpz),
				Color3.fromRGB(58, 64, 76),
				Enum.Material.Metal,
				moverModel
			)
			ball.Shape = Enum.PartType.Ball
			ball:SetAttribute("SwingRadius", mover.radius)
		else
			local body = makeDecorPart(
				mover.id .. "_Body",
				Vector3.new(3, 1.2, 4.6),
				CFrame.new(mpx, mpy, mpz),
				Color3.fromRGB(238, 244, 252),
				Enum.Material.Metal,
				moverModel
			)
			body:SetAttribute("MovingPropBaseX", mpx)
			body:SetAttribute("MovingPropBaseY", mpy)
			body:SetAttribute("MovingPropBaseZ", mpz)
			for _, rotorOff in { -1.9, 1.9 } do
				local rotor = makeDecorPart(
					mover.id .. "_Rotor",
					Vector3.new(2.6, 0.3, 2.6),
					CFrame.new(mpx + rotorOff, mpy + 0.9, mpz),
					Color3.fromRGB(120, 128, 140),
					Enum.Material.Metal,
					moverModel
				)
				rotor.Shape = Enum.PartType.Cylinder
				rotor:SetAttribute("MovingPropBaseX", mpx + rotorOff)
				rotor:SetAttribute("MovingPropBaseY", mpy + 0.9)
				rotor:SetAttribute("MovingPropBaseZ", mpz)
			end
			local eye = makeDecorPart(
				mover.id .. "_Eye",
				Vector3.new(1, 1, 1),
				CFrame.new(mpx, mpy, mpz - 2.4),
				Color3.fromRGB(252, 212, 44),
				Enum.Material.Neon,
				moverModel
			)
			eye.Shape = Enum.PartType.Ball
			eye:SetAttribute("MovingPropBaseX", mpx)
			eye:SetAttribute("MovingPropBaseY", mpy)
			eye:SetAttribute("MovingPropBaseZ", mpz - 2.4)
		end
	end

	-- 4. Row 302: high-altitude Sky Bonus Ring from the segment plan
	-- (every 8th segment at y58, above the towers) rewarding updraft riders.
	if plan.skyBonusRing ~= nil then
		local ringSpec = plan.skyBonusRing :: PickupJuice.SkyRingSpec
		local ringWorld = LaneLayout.toWorld(built.courseIndex, ringSpec.position)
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
					ringWorld[1] + math.cos(ang) * ringSpec.radius,
					ringWorld[2] + math.sin(ang) * ringSpec.radius,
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
	-- FP5 item 266: at most 2 RefillGlow lights per course window so
	-- thruster + aura keep the flight total at or under 4.
	local orbLightCount = 0
	for _, sibling in orbFolder:GetChildren() do
		if sibling:IsA("BasePart") and sibling:FindFirstChild("RefillGlow") ~= nil then
			orbLightCount += 1
		end
	end
	local refillLight: PointLight? = nil
	if orbLightCount < 2 then
		local light = Instance.new("PointLight")
		refillLight = light
		light.Name = "RefillGlow"
		light.Color = orb.Color
		light.Range = 14
		light.Brightness = 1.6
		light.Parent = orb
	end
	-- Item 135: unmistakable pulsing beacon + REFILL ORB! micro-icon so
	-- trailing racers never miss the 8s per-player refill window.
	local beaconColor = if isShield then orb.Color else Color3.fromRGB(150, 255, 70)
	local beam = makeDecorPart(
		name .. "_Beacon",
		Vector3.new(1.4, 44, 1.4),
		CFrame.new(worldPos[1], worldPos[2] + 22, worldPos[3]),
		beaconColor,
		Enum.Material.Neon,
		orbFolder,
		0.55
	)
	beam.Parent = orb
	local orbTag = Instance.new("BillboardGui")
	orbTag.Name = "RefillOrbTag"
	orbTag.Size = UDim2.fromOffset(150, 30)
	orbTag.StudsOffset = Vector3.new(0, 3.4, 0)
	orbTag.MaxDistance = 300
	orbTag.Parent = orb
	local orbTagLbl = Instance.new("TextLabel")
	orbTagLbl.Size = UDim2.fromScale(1, 1)
	orbTagLbl.BackgroundTransparency = 1
	orbTagLbl.Font = Enum.Font.FredokaOne
	orbTagLbl.Text = "REFILL ORB!"
	orbTagLbl.TextColor3 = beaconColor
	orbTagLbl.TextScaled = true
	orbTagLbl.Parent = orbTag
	local orbTagStroke = Instance.new("UIStroke")
	orbTagStroke.Color = Color3.fromRGB(10, 18, 8)
	orbTagStroke.Thickness = 2
	orbTagStroke.Parent = orbTagLbl
	if refillLight ~= nil then
		TweenService:Create(
			refillLight,
			TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Brightness = 3.2 }
		):Play()
	end
	TweenService:Create(
		beam,
		TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.8 }
	):Play()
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

-- FP4 row 302: remove a collected Sky Bonus Ring visual from its segment.
function FieldBuilder.removeSkyRing(built: BuiltCourse, segmentIndex: number)
	if built.destroyed then
		return
	end
	local segFolder = built.segmentFolders[segmentIndex]
	if segFolder == nil then
		return
	end
	local ring = segFolder:FindFirstChild("SkyBonusRing_" .. tostring(segmentIndex))
	if ring ~= nil then
		ring:Destroy()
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
			Vector3.new(3, 64, 3),
			CFrame.new(gx + side * halfW, 32, gz),
			Color3.fromRGB(250, 204, 21),
			Enum.Material.Neon,
			folder,
			0.25
		)
	end
	local cols = 16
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
	-- Item 130: second inverted checker row makes the arch read massive.
	for col = 1, cols do
		local dark = (col % 2) == 1
		makeDecorPart(
			"FinishCheckerTop_" .. tostring(col),
			Vector3.new(colW, 3.4, 0.8),
			CFrame.new(gx - halfW + colW * (col - 0.5), 52, gz),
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

		-- FP5 item 179: PB / hub-leader gates wear their owner's equipped
		-- Distance Gate style theme (CotD markers keep their canonical colors).
		local gateStyleVis = if gate.gateStyleId ~= nil
			then CosmeticShop.gateStyleVisual(gate.gateStyleId :: string)
			else nil
		local gateColor = if gateStyleVis ~= nil
			then Color3.fromRGB(
				gateStyleVis.ribbonRgb[1],
				gateStyleVis.ribbonRgb[2],
				gateStyleVis.ribbonRgb[3]
			)
			elseif gate.kind == "personal_best" then Color3.fromRGB(250, 204, 21)
			elseif gate.kind == "cotd_top1" then Color3.fromRGB(244, 63, 94)
			else Color3.fromRGB(56, 189, 248)
		-- FP5 item 179: pylons wear the style pylon tint when themed.
		local pylonColor = if gateStyleVis ~= nil
			then Color3.fromRGB(
				gateStyleVis.pylonRgb[1],
				gateStyleVis.pylonRgb[2],
				gateStyleVis.pylonRgb[3]
			)
			else gateColor

		local gateModel = Instance.new("Model")
		gateModel.Name = gate.id
		gateModel:SetAttribute("GateLabel", gate.label)
		gateModel:SetAttribute("GateDistance", gate.distance)
		gateModel:SetAttribute("IsDistanceGate", true)
		gateModel:SetAttribute("GateKind", gate.kind) -- row 276
		if gate.gateStyleId ~= nil then
			gateModel:SetAttribute("GateStyleId", gate.gateStyleId :: string) -- FP5 item 179
		end
		gateModel.Parent = gateFolder

		-- Sleek thin translucent side pylons + overhead holographic ribbon (never blocks view #65)
		-- Row 276: thin translucent edge pylons + a 1.1-stud ribbon — a
		-- sleek holo archway at the canyon edges, never a blocking bar.
		for _, side in { -1, 1 } do
			makeDecorPart(
				if side < 0 then "PylonL" else "PylonR",
				Vector3.new(PickupJuice.GATE_PYLON_WIDTH, 52, PickupJuice.GATE_PYLON_WIDTH),
				CFrame.new(gx + side * halfW, 26, gz),
				pylonColor,
				Enum.Material.Neon,
				gateModel,
				PickupJuice.GATE_PYLON_TRANSPARENCY
			)
		end

		local ribbon = makeDecorPart(
			"HoloRibbon",
			Vector3.new(halfW * 2, PickupJuice.GATE_RIBBON_HEIGHT, 0.5),
			CFrame.new(gx, 48, gz),
			gateColor,
			Enum.Material.Neon,
			gateModel,
			PickupJuice.GATE_RIBBON_TRANSPARENCY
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
applyCrackSurfaceOverlay = function(part: BasePart, crackState: number)
	local matId = tostring(part:GetAttribute("MaterialId") or "stone")
	-- Row 286: spiderweb glass / splintered wood / stone-steel fissures.
	part:SetAttribute("CrackStyle", PickupJuice.crackStyle(matId, crackState))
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
	hitDir: Vector3?,
	-- FP5 item 56: cascade parts hang 0.12s (support-snap) before dropping.
	isCascade: boolean?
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
		local host: Instance? = part.Parent
		-- FP5 item 75: collapse spread is a pure function of the shared
		-- segment seed, so race trailers see the leader's exact gap.
		local seedNum = 0
		local folderSeed = built.folder:GetAttribute("Seed")
		if type(folderSeed) == "number" then
			seedNum = folderSeed
		end
		if host ~= nil then
			local hostSeed = host:GetAttribute("Seed")
			if type(hostSeed) == "number" then
				seedNum = hostSeed
			end
		end
		local delayUntil = if isCascade == true
			then os.clock() + balance.DESTRUCT.SUPPORT_SNAP_DELAY_SECONDS
			else nil
		local function queueDebris(debrisPart: BasePart, knockback: Vector3, spin: Vector3)
			-- Item 70: broken parts join Debris immediately -- they can
			-- never block the rocket's forward hitbox again.
			debrisPart.CollisionGroup = balance.COLLISION_GROUPS.DEBRIS
			debrisPart:SetAttribute("IsDebris", true)
			table.insert(built.unanchorQueue, {
				part = debrisPart,
				knockback = knockback,
				delayUntil = delayUntil,
				spin = spin,
			})
		end
		local function spinOf(spread: DestructionPhysics.CollapseSpread): Vector3
			return Vector3.new(spread.spinX, spread.spinY, spread.spinZ)
		end

		if matId == "glass" then
			-- FP5 item 55: 6-8 clean triangular WedgePart shards burst out
			-- (queued through unanchor so the awake budget still applies).
			local shardCount = DestructionPhysics.glassShardCount(part.Size.X, part.Size.Y)
			local layout = DestructionPhysics.glassShardLayout(shardCount)
			part.CanCollide = false
			part.CanQuery = false
			part.Transparency = 1
			part.CollisionGroup = balance.COLLISION_GROUPS.DEBRIS
			Debris:AddItem(part, 0.15)
			for shardIdx, shard in layout do
				local spread = DestructionPhysics.collapseSpread(
					seedNum,
					segmentIndex,
					partId .. "_shard" .. tostring(shardIdx)
				)
				local wedge = Instance.new("WedgePart")
				wedge.Name = part.Name .. "_Shard" .. tostring(shardIdx)
				wedge.Size = Vector3.new(
					math.max(1.6, part.Size.X * 0.22),
					math.max(1.2, part.Size.Y * 0.22),
					0.5
				)
				wedge.CFrame = part.CFrame
					* CFrame.new(shard.dx * part.Size.X, shard.dy * part.Size.Y, 0)
					* CFrame.Angles(0, 0, math.rad(shard.angleDeg))
				wedge.Color = part.Color
				wedge.Material = part.Material
				wedge.Transparency = 0.25
				wedge.Anchored = true
				wedge.CanCollide = true
				wedge:SetAttribute("MaterialId", "glass")
				wedge.Parent = host
				queueDebris(
					wedge,
					dir * 34 + Vector3.new(spread.x * 22, 10 + spread.y * 14, spread.z * 22),
					spinOf(spread)
				)
			end
			built.partsByKey[key] = nil
		elseif matId == "wood" then
			-- FP5 item 57: wood splinters into long grain planks spinning
			-- outward along deterministic directional layout angles.
			part.CanCollide = false
			part.CanQuery = false
			part.Transparency = 1
			part.CollisionGroup = balance.COLLISION_GROUPS.DEBRIS
			Debris:AddItem(part, 0.15)
			for plankIdx, plank in DestructionPhysics.splinterLayout(partId) do
				local spread = DestructionPhysics.collapseSpread(
					seedNum,
					segmentIndex,
					partId .. "_plank" .. tostring(plankIdx)
				)
				local splinter = Instance.new("Part")
				splinter.Name = part.Name .. "_Splinter" .. tostring(plankIdx)
				splinter.Size =
					Vector3.new(0.7, math.max(3, part.Size.Y * 0.45 * plank.lengthFrac + 2), 0.7)
				splinter.CFrame = part.CFrame
					* CFrame.new(spread.x * part.Size.X * 0.3, spread.y * part.Size.Y * 0.3, 0)
					* CFrame.Angles(0, 0, math.rad(plank.angleDeg))
				splinter.Color = part.Color
				splinter.Material = part.Material
				splinter.Anchored = true
				splinter.CanCollide = true
				splinter:SetAttribute("MaterialId", "wood")
				splinter.Parent = host
				queueDebris(
					splinter,
					dir * 36 + Vector3.new(spread.x * 26, 10 + spread.y * 16, spread.z * 20),
					Vector3.new(plank.spin, spread.spinY, spread.spinZ)
				)
			end
			built.partsByKey[key] = nil
		elseif matId == "stone" then
			-- FP5 item 57: stone breaks into chunky polygonal rubble wedges.
			part.CanCollide = false
			part.CanQuery = false
			part.Transparency = 1
			part.CollisionGroup = balance.COLLISION_GROUPS.DEBRIS
			Debris:AddItem(part, 0.15)
			for chunkIdx = 1, DestructionPhysics.rubbleChunkCount("stone") do
				local spread = DestructionPhysics.collapseSpread(
					seedNum,
					segmentIndex,
					partId .. "_chunk" .. tostring(chunkIdx)
				)
				local chunk = Instance.new("WedgePart")
				chunk.Name = part.Name .. "_Chunk" .. tostring(chunkIdx)
				chunk.Size = Vector3.new(
					math.max(1.8, part.Size.X * 0.24),
					math.max(1.6, part.Size.Y * 0.24),
					math.max(1.6, part.Size.Z * 0.3)
				)
				chunk.CFrame = part.CFrame
					* CFrame.new(spread.x * part.Size.X * 0.32, spread.y * part.Size.Y * 0.32, 0)
					* CFrame.Angles(
						math.rad(spread.spinX * 3),
						math.rad(spread.angleDeg),
						math.rad(spread.spinZ * 3)
					)
				chunk.Color = part.Color
				chunk.Material = part.Material
				chunk.Anchored = true
				chunk.CanCollide = true
				chunk:SetAttribute("MaterialId", "stone")
				chunk.Parent = host
				queueDebris(
					chunk,
					dir * 38 + Vector3.new(spread.x * 24, 8 + spread.y * 12, spread.z * 18),
					spinOf(spread)
				)
			end
			built.partsByKey[key] = nil
		else
			-- Unanchor the whole struck part (steel/roof/props), bursting
			-- outward with the deterministic seed spread (item 75).
			local spread = DestructionPhysics.collapseSpread(seedNum, segmentIndex, partId)
			queueDebris(
				part,
				dir * 42 + Vector3.new(spread.x * 28, 12 + spread.y * 14, spread.z * 18),
				spinOf(spread)
			)
			built.partsByKey[key] = nil
		end
	end
end

-- Heartbeat progressive unanchoring capped at 150 awake parts (75 in Low Debris mode, v2.3 Row 175) + 2s shrink-out.
-- FP4 row 305: GRAPHICS LOW flips this course into LOW DEBRIS (cap 75).
function FieldBuilder.setLowDebrisMode(built: BuiltCourse, low: boolean)
	built.lowDebrisMode = low
end

function FieldBuilder.stepProgressiveUnanchor(
	built: BuiltCourse,
	lowDebrisMode: boolean?,
	-- FP5 item 72: heartbeat dt driving angular drag on live debris.
	dtSeconds: number?
): number
	if built.destroyed then
		return 0
	end
	local effectiveLow = if lowDebrisMode ~= nil
		then lowDebrisMode == true
		else built.lowDebrisMode == true
	local budget = PickupJuice.awakeDebrisCap(effectiveLow) -- row 305: 75 in LOW DEBRIS
	local batch = balance.PHYSICS.UNANCHOR_BATCH_SIZE
	local life = balance.PHYSICS.DEBRIS_LIFETIME_SECONDS
	local woken = 0

	-- FP5 item 72: angular drag settles tumbling debris (planks rest on
	-- the road instead of jittering); prunes destroyed debris pointers.
	local dragDt = math.clamp(if dtSeconds ~= nil then dtSeconds :: number else 1 / 60, 0, 0.25)
	if built.activeDebris ~= nil then
		local liveDebris = built.activeDebris :: { BasePart }
		for debrisIdx = #liveDebris, 1, -1 do
			local debrisPart = liveDebris[debrisIdx]
			if debrisPart.Parent == nil then
				table.remove(liveDebris, debrisIdx)
			else
				local av = debrisPart.AssemblyAngularVelocity
				local dragged =
					DestructionPhysics.draggedAngularVelocity({ av.X, av.Y, av.Z }, dragDt)
				debrisPart.AssemblyAngularVelocity = Vector3.new(dragged[1], dragged[2], dragged[3])
			end
		end
	end

	while woken < batch and #built.unanchorQueue > 0 and built.awakeCount < budget do
		local entry = table.remove(built.unanchorQueue, 1)
		-- FP5 item 56: support-snap hang -- cascade slabs wait 0.12s
		-- (creaking) before they are allowed to drop.
		if entry ~= nil and entry.delayUntil ~= nil and entry.delayUntil > os.clock() then
			table.insert(built.unanchorQueue, 1, entry)
			break
		end
		if entry ~= nil and entry.part.Parent ~= nil then
			local p = entry.part
			p.CollisionGroup = balance.COLLISION_GROUPS.DEBRIS
			p:SetAttribute("IsDebris", true)
			p.Anchored = false
			p.AssemblyLinearVelocity = entry.knockback
			-- FP5 item 73: debris restitution capped at 0.25 (stone thuds).
			local debrisMat = tostring(p:GetAttribute("MaterialId") or "stone")
			p.CustomPhysicalProperties = PhysicalProperties.new(
				0.7,
				0.35,
				DestructionPhysics.debrisRestitution(debrisMat),
				1,
				1
			)
			-- FP5 item 75: deterministic spin (seeded at break time).
			local spinVec = entry.spin
			if spinVec == nil then
				local fallbackSpread = DestructionPhysics.collapseSpread(0, 0, p.Name)
				spinVec =
					Vector3.new(fallbackSpread.spinX, fallbackSpread.spinY, fallbackSpread.spinZ)
			end
			p.AssemblyAngularVelocity = spinVec :: Vector3
			built.awakeCount += 1
			if built.activeDebris == nil then
				built.activeDebris = {}
			end
			table.insert(built.activeDebris :: { BasePart }, p)
			woken += 1
			Debris:AddItem(p, life)
			-- Row 301: shrink smoothly to ~0 over the final 0.4s of 2s life.
			task.delay(math.max(0.2, life - PickupJuice.DEBRIS_SHRINK_SECONDS), function()
				if p.Parent ~= nil then
					TweenService:Create(
						p,
						TweenInfo.new(
							PickupJuice.DEBRIS_SHRINK_SECONDS,
							Enum.EasingStyle.Quad,
							Enum.EasingDirection.In
						),
						{ Size = Vector3.new(0.01, 0.01, 0.01), Transparency = 1 }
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

-- FP5 item 59: a propane shockwave shoves nearby airborne debris
-- outward (distance-falloff) for cinematic blast readability.
function FieldBuilder.pushDebrisFromExplosion(
	built: BuiltCourse,
	localPos: { number },
	power: number
)
	if built.destroyed or built.activeDebris == nil then
		return
	end
	local center = LaneLayout.toWorld(built.courseIndex, localPos)
	for _, debrisPart in built.activeDebris :: { BasePart } do
		if debrisPart.Parent ~= nil then
			local dx = debrisPart.Position.X - center[1]
			local dy = debrisPart.Position.Y - center[2]
			local dz = debrisPart.Position.Z - center[3]
			local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
			if dist < 70 then
				local scaledPower = power * (1 - dist / 70)
				local push = DestructionPhysics.debrisPushVelocity(
					center,
					{ debrisPart.Position.X, debrisPart.Position.Y, debrisPart.Position.Z },
					scaledPower
				)
				debrisPart.AssemblyLinearVelocity += Vector3.new(push[1], push[2], push[3])
			end
		end
	end
end

-- Builds a visually morphing rocket Model on a hub pad (BRIEF §6.7, #98)
function FieldBuilder.buildRocketMorphModel(
	parent: Instance,
	originCFrame: CFrame,
	levels: TrackSystem.TrackLevels,
	equippedSkin: string,
	condemnLevel: number,
	-- FP5 item 176: equipped Nose Art decal id (hub pad rockets stamp it too).
	equippedDecal: string?
): Model
	local morph: MorphDescriptor = TrackSystem.computeMorph(levels, condemnLevel) -- FP5 item 114: Tier 5 Prestige chassis on pads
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

	-- FP5 item 176: Nose Art decal band stamped cleanly under the nose
	-- cone on EVERY chassis tier (skin-independent cosmetic layer).
	local decalVis = if equippedDecal ~= nil
		then CosmeticShop.decalVisual(equippedDecal :: string)
		else nil
	if decalVis ~= nil then
		local decalBand = Instance.new("Part")
		decalBand.Name = "NoseArtDecal"
		decalBand.Anchored = true
		decalBand.CanCollide = false
		decalBand.Size = Vector3.new(2.4, 0.7, 2.4)
		decalBand.Color = Color3.fromRGB(decalVis.rgb[1], decalVis.rgb[2], decalVis.rgb[3])
		decalBand.Material = Enum.Material.Neon
		decalBand.CFrame = originCFrame * CFrame.new(0, 7.1, 0)
		decalBand:SetAttribute("DecalKind", decalVis.kind)
		decalBand.Parent = model
	end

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
