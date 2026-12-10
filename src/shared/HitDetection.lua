--!strict
--[[
	HitDetection — pure swept sphere-vs-AABB collision & velocity resolution.

	Carried from v5 verified plumbing and extended for v2.1 rocket flight:
	- Prevents fast rockets from tunneling through thin 2-stud glass/wood panels.
	- Supports Warhead penetration damping (glass/wood) and upgradeable ricochet
	  energy retention on deflecting hits.
]]

local balance = require("./balance")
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
	t: number,
	hitPos: { number },
	normal: { number },
	materialId: string,
}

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

function HitDetection.sweepField(
	p0: { number },
	p1: { number },
	radius: number,
	boxes: { TargetBox },
	projectileGroup: string?
): { SweepHit }
	local projGroup = projectileGroup or balance.COLLISION_GROUPS.PROJECTILE
	local hits: { SweepHit } = {}

	for _, box in boxes do
		local boxGroup = box.collisionGroup or balance.COLLISION_GROUPS.STRUCTURE
		if balance.groupsCollide(projGroup, boxGroup) then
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

-- FP4 row 245: swept body samples (center + nose + wingtips, FlightFeel.
-- bodySamples). Returns the EARLIEST hit across samples so a visual nose
-- or wingtip graze can never ghost through the server collision volume.
function HitDetection.sweepBodySamples(
	p0: { number },
	p1: { number },
	samples: { { dx: number, dy: number, dz: number, radius: number } },
	center: { number },
	size: { number }
): (boolean, number, { number }, { number })
	local bestT = 2.0
	local bestPos: { number } = p1
	local bestNormal: { number } = { 0, 0, 0 }
	local found = false
	for _, smp in samples do
		local s0 = { p0[1] + smp.dx, p0[2] + smp.dy, p0[3] + smp.dz }
		local s1 = { p1[1] + smp.dx, p1[2] + smp.dy, p1[3] + smp.dz }
		local hit, t, hitPos, normal =
			HitDetection.sweepSphereAABB(s0, s1, smp.radius, center, size)
		if hit and (not found or bestT > t) then
			found = true
			bestT = t
			bestPos = hitPos
			bestNormal = normal
		end
	end
	if not found then
		return false, 1, p1, { 0, 0, 0 }
	end
	return true, bestT, bestPos, bestNormal
end

-- FP5 item 32: impact angle from the surface plane (0 = skimming
-- graze, 90 = dead head-on). Shallow under 30deg deflects cleanly with
-- minimal hull; head-on over 60deg takes full hull cost.
function HitDetection.impactAngleFromSurfaceDeg(vel: { number }, normal: { number }): number
	local vLen = math.max(0.00001, math.sqrt(vel[1] * vel[1] + vel[2] * vel[2] + vel[3] * vel[3]))
	local nLen = math.max(
		0.00001,
		math.sqrt(normal[1] * normal[1] + normal[2] * normal[2] + normal[3] * normal[3])
	)
	local dot = -(vel[1] * normal[1] + vel[2] * normal[2] + vel[3] * normal[3]) / (vLen * nLen)
	local fromNormal = math.deg(math.acos(math.clamp(dot, -1, 1)))
	return 90 - fromNormal
end

function HitDetection.classifyImpactAngle(angleDeg: number): string
	local fm = balance.FLIGHT_MECHANICS
	if angleDeg < fm.RICOCHET_SHALLOW_DEG then
		return "shallow"
	elseif angleDeg > fm.RICOCHET_HEADON_DEG then
		return "headon"
	end
	return "mid"
end

-- FP5 item 36: roof-skip needs a flat rooftop, an upward normal, and
-- a shallow skim angle so the rocket bounces up instead of dying.
function HitDetection.isRoofSkip(vel: { number }, normal: { number }, kind: string): boolean
	if kind ~= "roof" then
		return false
	end
	if 0.7 > normal[2] then
		return false
	end
	local angle = HitDetection.impactAngleFromSurfaceDeg(vel, normal)
	return HitDetection.classifyImpactAngle(angle) == "shallow"
end

function HitDetection.resolveVelocity(
	vel: { number },
	normal: { number },
	reaction: ReactionKind,
	materialId: string,
	penetrationBonus: number?,
	ricochetRetention: number?
): { number }
	local mat = balance.MATERIALS[materialId] or balance.MATERIALS.wood
	local vx, vy, vz = vel[1], vel[2], vel[3]

	if reaction == "shatter" or reaction == "break" then
		local bonus = if materialId == "glass" or materialId == "wood"
			then (penetrationBonus or 0)
			else 0
		-- FP5 item 35: Glass Piercing Momentum. At the piercing bonus
		-- threshold a shattered glass panel preserves 100% velocity.
		if materialId == "glass" and bonus >= balance.FLIGHT_MECHANICS.GLASS_PIERCING_MIN_BONUS then
			return { vx, vy, vz }
		end
		local damp = math.min(0.99, mat.breakDamping + bonus * (1 - mat.breakDamping))
		return { vx * damp, vy * damp, vz * damp }
	end

	local nx, ny, nz = normal[1], normal[2], normal[3]
	local nLen = math.sqrt(nx * nx + ny * ny + nz * nz)
	local retention = ricochetRetention or 0.72
	if nLen < 1e-5 then
		return { -vx * mat.bounceRestitution, math.abs(vy) * 0.3, -vz * mat.bounceRestitution }
	end
	nx /= nLen
	ny /= nLen
	nz /= nLen

	local dot = vx * nx + vy * ny + vz * nz
	if dot >= 0 then
		return { vx * retention, vy * retention, vz * retention }
	end

	local e = mat.bounceRestitution
	local rx = (vx - (1 + e) * dot * nx) * retention
	local ry = (vy - (1 + e) * dot * ny) * retention
	local rz = (vz - (1 + e) * dot * nz) * retention
	return { rx, ry, rz }
end

return HitDetection
