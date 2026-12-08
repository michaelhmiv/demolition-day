--!strict
--[[
	FieldBuilder — instantiates a FieldPlan into a player's instanced lane.

	Enforces BRIEF §6.6, §6.8, §7.3:
	- Every field is built fresh from a clean FieldPlan; never repaired or reused.
	- Parts spawn Anchored (asleep) and wake progressively on impact, strictly
	  capped at BalanceConfig.AWAKE_PART_BUDGET (150) awake parts per lane.
	- Crack states (0=intact, 1=66% light crack, 2=33% heavy crack, 3=broken)
	  update visual attributes & tinting immediately in the moment.
	- Broken parts carry a Debris lifetime (BalanceConfig.DEBRIS_LIFETIME_SECONDS).
]]

local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local BalanceConfig = require(game:GetService("ReplicatedStorage").Shared.BalanceConfig)
local FieldGenerator = require(game:GetService("ReplicatedStorage").Shared.FieldGenerator)
local LaneLayout = require(game:GetService("ReplicatedStorage").Shared.LaneLayout)

type FieldPlan = FieldGenerator.FieldPlan

local FieldBuilder = {}

export type BuiltField = {
	laneIndex: number,
	folder: Folder,
	partsById: { [string]: BasePart },
	awakeCount: number,
	unanchorQueue: { BasePart },
	destroyed: boolean,
}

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

local function getLaneFolder(laneIndex: number): Folder?
	local lanes = Workspace:FindFirstChild("Lanes")
	if lanes == nil then
		return nil
	end
	local lane = lanes:FindFirstChild("Lane_" .. tostring(laneIndex))
	if lane ~= nil and lane:IsA("Folder") then
		return lane
	end
	return nil
end

function FieldBuilder.clearLane(laneIndex: number)
	local lane = getLaneFolder(laneIndex)
	if lane == nil then
		return
	end
	local existing = lane:FindFirstChild("ActiveField")
	if existing ~= nil then
		existing:Destroy()
	end
end

function FieldBuilder.buildField(
	laneIndex: number,
	ownerUserId: number,
	plan: FieldPlan
): BuiltField?
	local lane = getLaneFolder(laneIndex)
	if lane == nil then
		return nil
	end

	FieldBuilder.clearLane(laneIndex)

	local folder = Instance.new("Folder")
	folder.Name = "ActiveField"
	folder:SetAttribute("OwnerUserId", ownerUserId)
	folder:SetAttribute("Seed", plan.seed)
	folder:SetAttribute("DistrictId", plan.districtId)
	folder:SetAttribute("IsLandmark", plan.isLandmark)
	folder.Parent = lane

	local partsById: { [string]: BasePart } = {}

	for _, spec in plan.parts do
		local matDef = BalanceConfig.MATERIALS[spec.materialId] or BalanceConfig.MATERIALS.wood
		local part = Instance.new("Part")
		part.Name = spec.id
		part.Anchored = true -- Spawn asleep (BRIEF §6.6, §6.8)
		part.CanCollide = true
		part.Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])

		local wx, wy, wz = LaneLayout.fieldLocalToWorld(
			laneIndex,
			spec.position[1],
			spec.position[2],
			spec.position[3]
		)
		part.CFrame = CFrame.new(wx, wy, wz)
		part.Color = Color3.fromRGB(matDef.color[1], matDef.color[2], matDef.color[3])
		part.Material = materialEnumFromName(matDef.robloxMaterial)
		part.Transparency = matDef.transparency
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth

		part:SetAttribute("PartId", spec.id)
		part:SetAttribute("MaterialId", spec.materialId)
		part:SetAttribute("Kind", spec.kind)
		part:SetAttribute("IsLoadBearing", spec.isLoadBearing)
		part:SetAttribute("CrackState", 0)
		part:SetAttribute("OwnerUserId", ownerUserId)
		part:SetAttribute("DebrisLifetime", spec.debrisLifetime)
		part:SetAttribute("UnanchorBatch", spec.unanchorBatch)

		-- Highlight load-bearing supports subtly so players can read weak points
		if spec.isLoadBearing then
			part.Color = part.Color:Lerp(Color3.fromRGB(235, 190, 92), 0.22)
		end

		part.Parent = folder
		partsById[spec.id] = part
	end

	return {
		laneIndex = laneIndex,
		folder = folder,
		partsById = partsById,
		awakeCount = 0,
		unanchorQueue = {},
		destroyed = false,
	}
end

-- Updates crack state visuals (66% light crack, 33% heavy crack, 3 broken)
function FieldBuilder.applyCrackState(built: BuiltField, partId: string, crackState: number)
	if built.destroyed then
		return
	end
	local part: BasePart? = built.partsById[partId]
	if part == nil or part.Parent == nil then
		return
	end
	part:SetAttribute("CrackState", crackState)
	if crackState == 1 then
		-- 66% health: visible light crack darken
		part.Color = part.Color:Lerp(Color3.fromRGB(48, 42, 38), 0.25)
	elseif crackState == 2 then
		-- 33% health: heavy crack darken + stress neon outline tint
		part.Color = part.Color:Lerp(Color3.fromRGB(30, 24, 22), 0.5)
	elseif crackState >= 3 then
		-- Broken: queue progressive unanchoring & schedule Debris cleanup
		table.insert(built.unanchorQueue, part)
		local lifetime = part:GetAttribute("DebrisLifetime")
		local secs = if type(lifetime) == "number" and lifetime > 0
			then lifetime
			else BalanceConfig.DEBRIS_LIFETIME_SECONDS
		Debris:AddItem(part, secs)
	end
end

-- Progressively wakes queued broken parts (max PROGRESSIVE_UNANCHOR_PER_TICK per tick,
-- strictly bounded by AWAKE_PART_BUDGET). Call on Heartbeat or step.
function FieldBuilder.stepProgressiveUnanchor(built: BuiltField)
	if built.destroyed or #built.unanchorQueue == 0 then
		return
	end
	local wokenThisTick = 0
	while
		#built.unanchorQueue > 0
		and wokenThisTick < BalanceConfig.PROGRESSIVE_UNANCHOR_PER_TICK
		and built.awakeCount < BalanceConfig.AWAKE_PART_BUDGET
	do
		local part = table.remove(built.unanchorQueue, 1)
		if part ~= nil and part.Parent ~= nil and part.Anchored then
			part.Anchored = false
			part.CanCollide = true
			built.awakeCount += 1
			wokenThisTick += 1
		end
	end
end

function FieldBuilder.destroyBuiltField(built: BuiltField)
	built.destroyed = true
	if built.folder.Parent ~= nil then
		built.folder:Destroy()
	end
end

return FieldBuilder
