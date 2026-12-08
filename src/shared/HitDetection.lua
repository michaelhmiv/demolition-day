--!strict
--[[
	HitDetection — pure swept sphere-vs-AABB collision & velocity resolution.

	Zero Roblox service dependencies so the exact same hit-registration math
	runs in:
	- AimController (paired with Workspace:Spherecast to eliminate tunneling)
	- Lune unit specs
	- Open Cloud Luau Execution SelfTest (logic-level hit-registration checks)

	Prevents fast projectiles from silently tunneling through thin panels
	(e.g., 2-stud glass walls) and guarantees non-breaking hits visibly deflect
	instead of passing through intact structure parts.
]]

local BalanceConfig = require("./BalanceConfig")
local DamageModel = require("./DamageModel")

type ReactionKind = DamageModel.ReactionKind

local HitDetection = {}

export type TargetBox = {
	id: string,
	center: { number }, -- { x, y, z }
	size: { number }, -- { sx, sy, sz }
	materialId: string,
	collisionGroup: string?,
}

export type SweepHit = {
	id: string,
	t: number, -- entry fraction in [0, 1] along segment p0 -> p1
	hitPos: { number }, -- { x, y, z }
	normal: { number }, -- outward unit normal { nx, ny, nz }
	materialId: string,
}

-- Sweeps a sphere of `radius` from `p0` to `p1` against an axis-aligned box
-- centered at `center` with extents `size` using Minkowski slab intersection.
-- Returns (hit, t, hitPos, normal).
function HitDetection.sweepSphereAABB(
	p0: { number },
	p1: { number },
	radius: number,
	center: { number },
	size: { number }
): (boolean, number, { number }, { number })
	local hx = size[1] * 0.5 + radius
	local hy = size[2] * 0.5 + radius
	local hz = size[3] * 0.5 + radius

	local minX, maxX = center[1] - hx, center[1] + hx
	local minY, maxY = center[2] - hy, center[2] + hy
	local minZ, maxZ = center[3] - hz, center[3] + hz

	local ox, oy, oz = p0[1], p0[2], p0[3]
	local dx, dy, dz = p1[1] - ox, p1[2] - oy, p1[3] - oz

	-- Handle already-overlapping start position so projectiles never stay trapped inside
	if ox >= minX and ox <= maxX and oy >= minY and oy <= maxY and oz >= minZ and oz <= maxZ then
		local penLeft = ox - minX
		local penRight = maxX - ox
		local penBottom = oy - minY
		local penTop = maxY - oy
		local penBack = oz - minZ
		local penFront = maxZ - oz

		local minPen = penFront
		local nx, ny, nz = 0, 0, 1
		if penBack < minPen then
			minPen = penBack
			nx, ny, nz = 0, 0, -1
		end
		if penLeft < minPen then
			minPen = penLeft
			nx, ny, nz = -1, 0, 0
		end
		if penRight < minPen then
			minPen = penRight
			nx, ny, nz = 1, 0, 0
		end
		if penTop < minPen then
			minPen = penTop
			nx, ny, nz = 0, 1, 0
		end
		if penBottom < minPen then
			nx, ny, nz = 0, -1, 0
		end
		return true, 0, { ox, oy, oz }, { nx, ny, nz }
	end

	local tMin = 0.0
	local tMax = 1.0
	local hitNormal = { 0, 0, 1 }

	local axes = {
		{ o = ox, d = dx, lo = minX, hi = maxX, nx = 1, ny = 0, nz = 0 },
		{ o = oy, d = dy, lo = minY, hi = maxY, nx = 0, ny = 1, nz = 0 },
		{ o = oz, d = dz, lo = minZ, hi = maxZ, nx = 0, ny = 0, nz = 1 },
	}

	for _, axis in axes do
		if math.abs(axis.d) < 1e-8 then
			if axis.o < axis.lo or axis.o > axis.hi then
				return false, 1, p1, { 0, 0, 0 }
			end
		else
			local invD = 1 / axis.d
			local t1 = (axis.lo - axis.o) * invD
			local t2 = (axis.hi - axis.o) * invD
			local sign = -1
			if t1 > t2 then
				t1, t2 = t2, t1
				sign = 1
			end
			if t1 > tMin then
				tMin = t1
				hitNormal = { axis.nx * sign, axis.ny * sign, axis.nz * sign }
			end
			if t2 < tMax then
				tMax = t2
			end
			if tMin > tMax then
				return false, 1, p1, { 0, 0, 0 }
			end
		end
	end

	if tMin < 0 or tMin > 1 then
		return false, 1, p1, { 0, 0, 0 }
	end

	local hitPos = {
		ox + dx * tMin,
		oy + dy * tMin,
		oz + dz * tMin,
	}
	return true, tMin, hitPos, hitNormal
end

-- Sweeps a projectile segment against all collidable target boxes and returns
-- hits sorted in ascending travel order `t`.
function HitDetection.sweepField(
	p0: { number },
	p1: { number },
	radius: number,
	boxes: { TargetBox },
	projectileGroup: string?
): { SweepHit }
	local projGroup = projectileGroup or BalanceConfig.COLLISION_GROUPS.PROJECTILE
	local hits: { SweepHit } = {}

	for _, box in boxes do
		local boxGroup = box.collisionGroup or BalanceConfig.COLLISION_GROUPS.STRUCTURE
		if BalanceConfig.groupsCollide(projGroup, boxGroup) then
			local hit, t, hitPos, normal =
				HitDetection.sweepSphereAABB(p0, p1, radius, box.center, box.size)
			if hit then
				table.insert(hits, {
					id = box.id,
					t = t,
					hitPos = hitPos,
					normal = normal,
					materialId = box.materialId,
				})
			end
		end
	end

	table.sort(hits, function(a: SweepHit, b: SweepHit): boolean
		return a.t < b.t
	end)
	return hits
end

-- Resolves post-impact projectile velocity based on material reaction:
-- - "shatter" / "break": projectile punches/rolls through with material damping.
-- - "crack" / "deflect": projectile visibly bounces/deflects off the surface
--   normal and NEVER passes through the unbroken structure part.
function HitDetection.resolveVelocity(
	vel: { number },
	normal: { number },
	reaction: ReactionKind,
	materialId: string
): { number }
	local mat = BalanceConfig.MATERIALS[materialId] or BalanceConfig.MATERIALS.wood
	local vx, vy, vz = vel[1], vel[2], vel[3]

	if reaction == "shatter" or reaction == "break" then
		local damp = mat.breakDamping
		return { vx * damp, vy * damp, vz * damp }
	end

	-- Deflect/bounce off the surface normal so the projectile never ghosts through
	local nx, ny, nz = normal[1], normal[2], normal[3]
	local nLen = math.sqrt(nx * nx + ny * ny + nz * nz)
	if nLen < 1e-5 then
		return { -vx * mat.bounceRestitution, math.abs(vy) * 0.3, -vz * mat.bounceRestitution }
	end
	nx /= nLen
	ny /= nLen
	nz /= nLen

	local dot = vx * nx + vy * ny + vz * nz
	if dot >= 0 then
		-- Already moving away from surface; just dampen slightly
		return { vx * 0.65, vy * 0.65, vz * 0.65 }
	end

	local e = mat.bounceRestitution
	local rx = (vx - (1 + e) * dot * nx) * 0.72
	local ry = (vy - (1 + e) * dot * ny) * 0.72
	local rz = (vz - (1 + e) * dot * nz) * 0.72
	return { rx, ry, rz }
end

return HitDetection
