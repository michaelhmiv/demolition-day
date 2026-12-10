--!strict
--[[
	DestructionPhysics — pure FP5 Section 3 rules (items 51-75).
	Zero Roblox services; tunables in balance.DESTRUCT.
]]
local balance = require("./balance")
local DestructionPhysics = {}
local D = balance.DESTRUCT
local function finite(v: number, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end
local function dist3(a: { number }, b: { number }): number
	local dx = finite(a[1], 0) - finite(b[1], 0)
	local dy = finite(a[2], 0) - finite(b[2], 0)
	local dz = finite(a[3], 0) - finite(b[3], 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end
function DestructionPhysics.hashString(text: string): number
	local h = 2166136261
	for i = 1, #text do
		h = ((h * 16777619) + string.byte(text, i)) % 4294967296
	end
	return h
end
export type CollapseSpread = {
	x: number,
	y: number,
	z: number,
	spinX: number,
	spinY: number,
	spinZ: number,
	angleDeg: number,
}
-- Item 75: deterministic collapse spread/spin per (seed, segment, part).
function DestructionPhysics.collapseSpread(
	courseSeed: number,
	segmentIndex: number,
	partId: string
): CollapseSpread
	local state = DestructionPhysics.hashString(
		string.format(
			"%d:%d:%s",
			math.floor(finite(courseSeed, 0)),
			math.floor(finite(segmentIndex, 1)),
			partId
		)
	)
	local function draw(): number
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
	return {
		x = draw() * 2 - 1,
		y = draw(),
		z = draw() * 2 - 1,
		spinX = (draw() * 2 - 1) * 14,
		spinY = (draw() * 2 - 1) * 14,
		spinZ = (draw() * 2 - 1) * 14,
		angleDeg = draw() * 360,
	}
end
-- Items 51/68/74: authored unit token groups parts into one building.
function DestructionPhysics.structureKeyOf(partId: string): string
	local token = string.match(partId, "_(twr%d+)_")
		or string.match(partId, "_(shop%d+)_")
		or string.match(partId, "_(br%d+)_")
		or string.match(partId, "_(wt%d+)_")
		or string.match(partId, "_(crane%d+)_")
	if token ~= nil then
		return token
	end
	local stripped = string.gsub(partId, "_s%d+_.*$", "")
	stripped = string.gsub(stripped, "_post[LR]$", "")
	stripped = string.gsub(stripped, "_(legL|legR|deck|core|billboard|span|truss)%d*$", "")
	stripped = string.gsub(stripped, "_(supL|supR|win|slab)%d*$", "")
	return stripped
end
-- Item 51: domino victim = different building within slam reach.
function DestructionPhysics.isDominoVictim(
	primaryPos: { number },
	victimPos: { number },
	sameStructure: boolean
): boolean
	if sameStructure == true then
		return false
	end
	return D.DOMINO_MAX_RANGE_STUDS >= dist3(primaryPos, victimPos)
end
-- Item 74: at least 75% of one building mass destroyed.
function DestructionPhysics.structureCleared(brokenMass: number, totalMass: number): boolean
	local total = math.max(0, finite(totalMass, 0))
	if total <= 0 then
		return false
	end
	return finite(brokenMass, 0) / total >= D.STRUCTURE_CLEARED_FRACTION
end
-- Items 52/53: keystone story + per-floor material/thickness ladder.
function DestructionPhysics.isKeystoneStory(stories: number, story: number): boolean
	return math.floor(stories) >= D.KEYSTONE_MIN_STORIES and math.floor(story) == 1
end
-- Item 53 ladder: ground floor keeps the band material (built thicker
-- by floorSupportWidth); upper stories step one grade lighter. The
-- wood-to-glass step only lands on story 5+ -- doing it at story 3
-- would shatter-calibrate centre-line payouts out of their FP4 bands.
function DestructionPhysics.floorMaterialFor(matId: string, story: number): string
	local s = math.floor(story)
	if s == 1 then
		return matId
	end
	if s >= 5 and matId == "wood" then
		return "glass"
	end
	if s >= 3 then
		if matId == "steel" then
			return "stone"
		end
		if matId == "stone" then
			return "wood"
		end
	end
	return matId
end
function DestructionPhysics.floorSupportWidth(story: number, baseWidth: number): number
	local s = math.floor(story)
	if s == 1 then
		return baseWidth + 0.8
	end
	if s >= 3 then
		return math.max(1.8, baseWidth - 0.6)
	end
	return baseWidth
end
-- Item 54: shrapnel cone eligibility (ahead is -Z downrange).
function DestructionPhysics.shrapnelEligible(
	massClass: number,
	dzAhead: number,
	lateral: number,
	rangeMult: number?
): boolean
	if finite(massClass, 0) < D.SHRAPNEL_MIN_MASS_CLASS then
		return false
	end
	local ahead = finite(dzAhead, 0)
	local range = math.max(0, finite(rangeMult or 1, 1))
	if ahead < D.SHRAPNEL_AHEAD_MIN_STUDS or ahead > D.SHRAPNEL_AHEAD_MAX_STUDS * range then
		return false
	end
	return math.abs(finite(lateral, 999)) <= D.SHRAPNEL_LATERAL_MAX_STUDS * range
end
-- Item 55: 6-8 triangular glass shards, layout from panel area.
function DestructionPhysics.glassShardCount(sizeX: number, sizeY: number): number
	local area = math.abs(finite(sizeX, 10) * finite(sizeY, 10))
	local n = D.GLASS_SHARD_MIN + math.floor(area / 120)
	return math.clamp(n, D.GLASS_SHARD_MIN, D.GLASS_SHARD_MAX)
end
export type ShardLayout = { angleDeg: number, dx: number, dy: number }
function DestructionPhysics.glassShardLayout(count: number): { ShardLayout }
	local out: { ShardLayout } = {}
	local n = math.clamp(math.floor(count), 1, 16)
	for i = 1, n do
		local ang = (i - 1) * (360 / n) + 18
		local rad = math.rad(ang)
		table.insert(out, {
			angleDeg = ang,
			dx = math.cos(rad) * 0.38,
			dy = math.sin(rad) * 0.38,
		})
	end
	return out
end
-- Item 57: wood grain splinters (long planks) vs stone chunk counts.
export type SplinterLayout = { angleDeg: number, lengthFrac: number, spin: number }
function DestructionPhysics.splinterLayout(partId: string): { SplinterLayout }
	local spread = DestructionPhysics.collapseSpread(777, 1, partId)
	local out: { SplinterLayout } = {}
	for i = 1, 5 do
		table.insert(out, {
			angleDeg = spread.angleDeg + (i - 3) * 24,
			lengthFrac = 0.45 + 0.1 * i,
			spin = spread.spinX + (i - 3) * 6,
		})
	end
	return out
end
function DestructionPhysics.rubbleChunkCount(materialId: string): number
	if materialId == "stone" then
		return 6
	end
	if materialId == "wood" then
		return 5
	end
	return 4
end
-- Items 56/58: support-snap hang + rapid cascade stagger.
function DestructionPhysics.supportSnapDelaySeconds(isCascade: boolean): number
	if isCascade == true then
		return D.SUPPORT_SNAP_DELAY_SECONDS
	end
	return 0
end
function DestructionPhysics.cascadeDelaySeconds(
	isCascade: boolean,
	explosiveChainIndex: number
): number
	local delay = DestructionPhysics.supportSnapDelaySeconds(isCascade)
	if isCascade == true and explosiveChainIndex > 0 then
		delay += explosiveChainIndex * D.CASCADE_EXPLOSIVE_STEP_DELAY
	end
	return delay
end
-- Items 59/72/73: debris push-out, angular drag, restitution cap.
function DestructionPhysics.debrisPushVelocity(
	fromPos: { number },
	debrisPos: { number },
	power: number
): { number }
	local dx = finite(debrisPos[1], 0) - finite(fromPos[1], 0)
	local dy = finite(debrisPos[2], 0) - finite(fromPos[2], 0)
	local dz = finite(debrisPos[3], 0) - finite(fromPos[3], 0)
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	local p = math.max(0, finite(power, 0))
	if len < 0.001 then
		return { 0, p * 0.6, 0 }
	end
	return { dx / len * p, dy / len * p + p * 0.25, dz / len * p }
end
function DestructionPhysics.angularDragFactor(dt: number): number
	local step = math.clamp(finite(dt, 0), 0, 0.25)
	return math.exp(-D.DEBRIS_ANGULAR_DRAG * step)
end
function DestructionPhysics.draggedAngularVelocity(vel: { number }, dt: number): { number }
	local f = DestructionPhysics.angularDragFactor(dt)
	return { finite(vel[1], 0) * f, finite(vel[2], 0) * f, finite(vel[3], 0) * f }
end
function DestructionPhysics.debrisRestitution(materialId: string): number
	local mat = balance.MATERIALS[materialId]
	local raw = if mat ~= nil then mat.bounceRestitution else D.DEBRIS_MAX_RESTITUTION
	return math.min(D.DEBRIS_MAX_RESTITUTION, math.max(0, raw))
end
-- Item 62: Bank Vault shell gate (speed OR Ram-weight Warhead).
function DestructionPhysics.vaultCanCrack(
	speed: number,
	massClass: number,
	specializationId: string?
): boolean
	if specializationId == "juggernaut" then
		return true
	end
	if finite(speed, 0) >= D.VAULT_MIN_SPEED then
		return true
	end
	return finite(massClass, 0) >= D.VAULT_MIN_MASS_CLASS
end
-- Item 63: billboard frames barely bite the hull.
function DestructionPhysics.billboardHullMult(variant: string?): number
	if variant == "billboard_frame" then
		return D.BILLBOARD_HULL_MULT
	end
	return 1.0
end
-- Item 66: ignition tick due check (2s burn, 1s tick cadence).
function DestructionPhysics.burnTickDue(
	elapsed: number,
	ignitedUntil: number,
	lastTickAt: number
): boolean
	local e = finite(elapsed, 0)
	if e > finite(ignitedUntil, 0) then
		return false
	end
	return e - finite(lastTickAt, -999) >= D.IGNITION_TICK_SECONDS
end
-- Item 68: per-structure hull-charge cooldown window.
function DestructionPhysics.impactCooldownActive(lastChargeAt: number?, nowSeconds: number): boolean
	if lastChargeAt == nil then
		return false
	end
	local lap = finite(lastChargeAt, -999)
	local now = finite(nowSeconds, 0)
	return now - lap >= 0 and D.IMPACT_COOLDOWN_SECONDS > now - lap
end
-- Item 69: deterministic pre-cracked weathered ruins.
function DestructionPhysics.isPreCrackedCandidate(
	themeId: string,
	kind: string,
	materialId: string,
	partId: string,
	segmentIndex: number
): boolean
	if themeId ~= "construction" and themeId ~= "downtown" then
		return false
	end
	if kind ~= "wall" and kind ~= "support" and kind ~= "roof" then
		return false
	end
	if materialId == "glass" then
		return false
	end
	local h = DestructionPhysics.hashString(
		string.format("%d:%s", math.floor(finite(segmentIndex, 1)), partId)
	)
	return (h % 4) == 0
end
-- Item 70/71: broken parts are Debris-group and never hit the rocket;
-- debris collides only with Default (the canyon floor).
function DestructionPhysics.debrisCollidesWith(group: string): boolean
	return balance.groupsCollide(balance.COLLISION_GROUPS.DEBRIS, group)
end
function DestructionPhysics.rocketHitsDebris(): boolean
	return balance.groupsCollide(
		balance.COLLISION_GROUPS.PROJECTILE,
		balance.COLLISION_GROUPS.DEBRIS
	)
end
return DestructionPhysics
