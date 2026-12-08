--!strict
--[[
	FieldBuilder — instantiates procedural canyon segments, holographic
	distance gates, environmental toys, and visually morphing rockets into
	a player's instanced course corridor (BRIEF §6.3, §6.7, §6.8, §7.3).

	Enforces:
	- Every structure part spawns Anchored (asleep) with CanCollide/CanQuery
	  and CollisionGroup = "Structure".
	- Progressive unanchoring strictly capped at balance.PHYSICS.AWAKE_PART_BUDGET (150).
	- Broken parts carry a Debris lifetime (6s); passed segments despawn whole.
	- CFrame-only positioning everywhere.
]]

local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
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

export type UnanchorEntry = {
	part: BasePart,
	knockback: Vector3,
}

export type BuiltCourse = {
	courseIndex: number,
	folder: Folder,
	segmentFolders: { [number]: Folder? },
	partsByKey: { [string]: BasePart? },
	awakeCount: number,
	unanchorQueue: { UnanchorEntry },
	destroyed: boolean,
}

function FieldBuilder.ensureCollisionGroups()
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
		if row ~= nil then
			for groupB, collides in row do
				if collides ~= nil then
					pcall(function()
						PhysicsService:CollisionGroupSetCollidable(groupA, groupB, collides)
					end)
				end
			end
		end
	end
end

local function materialEnumFromName(name: string): Enum.Material
	if name == "Glass" then
		return Enum.Material.Glass
	elseif name == "WoodPlanks" then
		return Enum.Material.WoodPlanks
	elseif name == "Concrete" then
		return Enum.Material.Concrete
	elseif name == "Metal" then
		return Enum.Material.Metal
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
		awakeCount = 0,
		unanchorQueue = {},
		destroyed = false,
	}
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

	-- 1. Build structure parts, cores, tankers, depots, explosives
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
			part.Color = Color3.fromRGB(235, 64, 52)
			part.Material = Enum.Material.Neon
		elseif spec.kind == "tanker" then
			part.Color = Color3.fromRGB(245, 165, 36)
		elseif spec.kind == "depot" then
			part.Color = Color3.fromRGB(56, 189, 248)
		elseif spec.isCore then
			part.Color = Color3.fromRGB(250, 204, 21)
			part.Material = Enum.Material.Neon
		else
			part.Color = Color3.fromRGB(matDef.color[1], matDef.color[2], matDef.color[3])
		end

		if spec.materialId == "glass" then
			part.Transparency = 0.42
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

	-- 2. Build non-colliding pickup slots (fuel / shield / score)
	for _, slot in plan.pickups do
		if slot.kind ~= "empty" then
			local worldPos = LaneLayout.toWorld(built.courseIndex, slot.position)
			local p = Instance.new("Part")
			p.Name = slot.id
			p.Shape = Enum.PartType.Ball
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.Material = Enum.Material.Neon
			p.Size = Vector3.new(3.8, 3.8, 3.8)
			p.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
			if slot.kind == "fuel" then
				p.Color = Color3.fromRGB(251, 146, 60)
			elseif slot.kind == "shield" then
				p.Color = Color3.fromRGB(56, 189, 248)
			else
				p.Color = Color3.fromRGB(250, 204, 21)
			end
			p:SetAttribute("PickupKind", slot.kind)
			p.Parent = segFolder
		end
	end

	-- 3. Build thermal updraft columns (non-colliding translucent lift beams)
	for _, u in plan.updrafts do
		local worldPos = LaneLayout.toWorld(built.courseIndex, u.position)
		local col = Instance.new("Part")
		col.Name = u.id
		col.Shape = Enum.PartType.Cylinder
		col.Anchored = true
		col.CanCollide = false
		col.CanQuery = false
		col.Material = Enum.Material.Neon
		col.Color = Color3.fromRGB(165, 243, 252)
		col.Transparency = 0.72
		col.Size = Vector3.new(u.height, u.radius * 2, u.radius * 2)
		col.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
			* CFrame.Angles(0, 0, math.rad(90))
		col:SetAttribute("ToyKind", "updraft")
		col.Parent = segFolder
	end
end

-- Spawns lightweight non-colliding holographic distance gates across the canyon (BRIEF §6.3).
function FieldBuilder.buildDistanceGates(built: BuiltCourse, gates: { DistanceGate })
	if built.destroyed then
		return
	end
	local gateFolder = Instance.new("Folder")
	gateFolder.Name = "DistanceGates"
	gateFolder.Parent = built.folder

	for _, gate in gates do
		local worldPos = LaneLayout.toWorld(built.courseIndex, { 0, 24, -gate.distance })
		local banner = Instance.new("Part")
		banner.Name = gate.id
		banner.Anchored = true
		banner.CanCollide = false
		banner.CanQuery = false
		banner.Material = Enum.Material.Neon
		banner.Transparency = 0.55
		banner.Size = Vector3.new(balance.FLIGHT.CANYON_HALF_WIDTH * 1.9, 10, 0.8)
		banner.CFrame = CFrame.new(worldPos[1], worldPos[2], worldPos[3])
		if gate.kind == "personal_best" then
			banner.Color = Color3.fromRGB(250, 204, 21)
		elseif gate.kind == "cotd_top1" then
			banner.Color = Color3.fromRGB(244, 63, 94)
		else
			banner.Color = Color3.fromRGB(56, 189, 248)
		end
		banner:SetAttribute("GateLabel", gate.label)
		banner:SetAttribute("GateDistance", gate.distance)
		banner.Parent = gateFolder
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
		local existing = part:FindFirstChild("CrackOutline")
		if existing == nil then
			local box = Instance.new("SelectionBox")
			box.Name = "CrackOutline"
			box.Adornee = part
			box.LineThickness = if crackState == 2 then 0.14 else 0.08
			box.Color3 = if crackState == 2
				then Color3.fromRGB(255, 70, 40)
				else Color3.fromRGB(255, 200, 60)
			box.Parent = part
		elseif existing:IsA("SelectionBox") then
			existing.LineThickness = 0.14
			existing.Color3 = Color3.fromRGB(255, 70, 40)
		end
	elseif crackState >= 3 then
		local matId = part:GetAttribute("MaterialId")
		if matId == "glass" then
			part.CanCollide = false
			part.Transparency = 1
			Debris:AddItem(part, 0.25)
			built.partsByKey[key] = nil
		else
			local dir = if hitDir ~= nil and hitDir.Magnitude > 0.01
				then hitDir.Unit
				else Vector3.new(0, 0.4, -1).Unit
			table.insert(built.unanchorQueue, {
				part = part,
				knockback = dir * 32 + Vector3.new(0, 12, 0),
			})
			built.partsByKey[key] = nil
		end
	end
end

-- Heartbeat progressive unanchoring strictly capped at balance.PHYSICS.AWAKE_PART_BUDGET (150).
function FieldBuilder.stepProgressiveUnanchor(built: BuiltCourse): number
	if built.destroyed then
		return 0
	end
	local budget = balance.PHYSICS.AWAKE_PART_BUDGET
	local batch = balance.PHYSICS.UNANCHOR_BATCH_SIZE
	local woken = 0

	while woken < batch and #built.unanchorQueue > 0 and built.awakeCount < budget do
		local entry = table.remove(built.unanchorQueue, 1)
		if entry ~= nil and entry.part.Parent ~= nil then
			entry.part.CollisionGroup = balance.COLLISION_GROUPS.DEBRIS
			entry.part.Anchored = false
			entry.part.AssemblyLinearVelocity = entry.knockback
			entry.part.AssemblyAngularVelocity = Vector3.new(4, 6, -3)
			built.awakeCount += 1
			woken += 1
			Debris:AddItem(entry.part, balance.PHYSICS.DEBRIS_LIFETIME_SECONDS)
			task.delay(balance.PHYSICS.DEBRIS_LIFETIME_SECONDS, function()
				if not built.destroyed then
					built.awakeCount = math.max(0, built.awakeCount - 1)
				end
			end)
		end
	end
	return woken
end

-- Builds a visually morphing rocket Model on a hub pad (BRIEF §6.7):
-- Bottle/Cardboard starter -> bolted Engine nozzles, Hull armor plates,
-- Warhead tip/fins, Guidance stabilizers, Skin tint, and CONDEMN aura.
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

	local bodyColor = Color3.fromRGB(194, 154, 108) -- Cardboard starter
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

	-- Core fuselage
	local body = Instance.new("Part")
	body.Name = "Fuselage"
	body.Anchored = true
	body.CanCollide = false
	body.Material = if morph.chassisTier == 0 then Enum.Material.Cardboard else Enum.Material.Metal
	body.Color = bodyColor
	body.Size = Vector3.new(2.2 * morph.engineTankScale, 7.5, 2.2 * morph.engineTankScale)
	body.CFrame = originCFrame * CFrame.new(0, 4.5, 0)
	body.Parent = model

	-- Warhead nose cone
	local nose = Instance.new("Part")
	nose.Name = "WarheadNose"
	nose.Anchored = true
	nose.CanCollide = false
	nose.Material = if morph.warheadGlowIntensity > 0.3
		then Enum.Material.Neon
		else Enum.Material.Metal
	nose.Color = if morph.hullNoseReinforced
		then Color3.fromRGB(239, 68, 68)
		else Color3.fromRGB(220, 110, 60)
	nose.Size = Vector3.new(
		2.0 * morph.warheadTipScale,
		2.8 * morph.warheadTipScale,
		2.0 * morph.warheadTipScale
	)
	nose.CFrame = originCFrame * CFrame.new(0, 9.2, 0)
	nose.Parent = model

	-- Engine nozzles
	for i = 1, morph.engineNozzleCount do
		local angle = (i - 1) * (math.pi * 2 / morph.engineNozzleCount)
		local r = if morph.engineNozzleCount == 1 then 0 else 1.2
		local noz = Instance.new("Part")
		noz.Name = "EngineNozzle_" .. tostring(i)
		noz.Anchored = true
		noz.CanCollide = false
		noz.Material = Enum.Material.Metal
		noz.Color = Color3.fromRGB(71, 85, 105)
		noz.Size = Vector3.new(1.0, 1.6, 1.0)
		noz.CFrame = originCFrame * CFrame.new(math.cos(angle) * r, 0.8, math.sin(angle) * r)
		noz.Parent = model
	end

	-- Hull armor plates
	for i = 1, morph.hullArmorPlates do
		local plate = Instance.new("Part")
		plate.Name = "HullArmor_" .. tostring(i)
		plate.Anchored = true
		plate.CanCollide = false
		plate.Material = Enum.Material.DiamondPlate
		plate.Color = Color3.fromRGB(100, 116, 139)
		plate.Size = Vector3.new(2.8 * morph.engineTankScale, 1.2, 2.8 * morph.engineTankScale)
		plate.CFrame = originCFrame * CFrame.new(0, 2.5 + i * 1.6, 0)
		plate.Parent = model
	end

	-- Guidance stabilizer fins
	for i = 1, morph.guidanceStabilizers do
		local angle = (i - 1) * (math.pi * 2 / morph.guidanceStabilizers)
		local fin = Instance.new("Part")
		fin.Name = "GuidanceFin_" .. tostring(i)
		fin.Anchored = true
		fin.CanCollide = false
		fin.Material = Enum.Material.SmoothPlastic
		fin.Color = Color3.fromRGB(56, 189, 248)
		fin.Size = Vector3.new(0.4, 2.6, 2.2)
		fin.CFrame = originCFrame * CFrame.Angles(0, angle, 0) * CFrame.new(1.8, 2.4, 0)
		fin.Parent = model
	end

	-- CONDEMN prestige aura
	if condemnLevel > 0 then
		local aura = Instance.new("Part")
		aura.Name = "CondemnAura"
		aura.Shape = Enum.PartType.Ball
		aura.Anchored = true
		aura.CanCollide = false
		aura.Material = Enum.Material.Neon
		aura.Color = Color3.fromRGB(250, 204, 21)
		aura.Transparency = 0.78
		aura.Size = Vector3.new(8, 8, 8)
		aura.CFrame = originCFrame * CFrame.new(0, 5, 0)
		aura.Parent = model
	end

	model.PrimaryPart = body
	model.Parent = parent
	return model
end

return FieldBuilder
