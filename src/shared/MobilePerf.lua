--!strict
--[[
	MobilePerf — Fix Pass 5 Section 11 (items 251-275): pure rules for
	mobile performance, memory hygiene, and network efficiency.

	One Lune-testable home for the numbers every hot path shares: the
	pre-warmed SegmentPool sizes, quantized flight-intent packets
	(18 Hz int8/buffer), rival-transform throttling (15 Hz) with
	velocity-lead extrapolation, unreliable-vs-reliable remote
	classification, per-heartbeat race break batches, the 4-light
	flight budget, GRAPHICS LOW lighting scales, text-change caching,
	the Maid connection audit, the deterministic chunk-streaming window
	(custom streaming kept strictly synced with FieldBuilder), the
	12 ms frame budget, and the 30-run soak verdict math.
]]

local balance = require("./balance")

local MobilePerf = {}

--------------------------------------------------------------------------------
-- Network cadence (items 254-256)
--------------------------------------------------------------------------------
MobilePerf.INTENT_HZ = 18
MobilePerf.INTENT_INTERVAL_SECONDS = 1 / 18
MobilePerf.INTENT_MAX_HZ = 20
MobilePerf.RIVAL_HZ = 15
MobilePerf.RIVAL_INTERVAL_SECONDS = 1 / 15
MobilePerf.VISUAL_TELEMETRY_HZ = 15

export type QuantizedIntent = {
	runId: number,
	steerX: number,
	steerY: number,
	flags: number,
	fps: number,
	throttle: number,
}

function MobilePerf.quantizeSteer(value: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return math.floor(math.clamp(value, -1, 1) * 127 + 0.5)
end

function MobilePerf.quantizeThrottle(throttle: number): number
	local lo = balance.FLIGHT.MIN_THROTTLE
	local hi = balance.FLIGHT.MAX_THROTTLE
	if throttle ~= throttle or throttle == math.huge or throttle == -math.huge then
		return 128
	end
	local norm = math.clamp((throttle - lo) / math.max(0.001, hi - lo), 0, 1)
	return math.floor(norm * 255 + 0.5)
end

function MobilePerf.intentFlags(airBrake: boolean, lowDebris: boolean): number
	return (if airBrake then 1 else 0) + (if lowDebris then 2 else 0)
end

function MobilePerf.quantizeIntent(fields: {
	runId: number,
	steerX: number,
	steerY: number,
	throttle: number,
	airBrake: boolean,
	lowDebris: boolean?,
	fps: number?,
}): QuantizedIntent
	local fpsByte = 0
	local fps = fields.fps
	if type(fps) == "number" and fps == fps and fps ~= math.huge and fps ~= -math.huge then
		fpsByte = math.clamp(math.floor(fps + 0.5), 0, 255)
	end
	return {
		runId = math.max(0, math.floor(fields.runId)),
		steerX = MobilePerf.quantizeSteer(fields.steerX),
		steerY = MobilePerf.quantizeSteer(fields.steerY),
		throttle = MobilePerf.quantizeThrottle(fields.throttle),
		flags = MobilePerf.intentFlags(fields.airBrake == true, fields.lowDebris == true),
		fps = fpsByte,
	}
end

MobilePerf.INTENT_PACKET_BYTES = 9

function MobilePerf.encodeIntent(q: QuantizedIntent): buffer
	local buf = buffer.create(MobilePerf.INTENT_PACKET_BYTES)
	buffer.writeu32(buf, 0, math.floor(math.clamp(q.runId, 0, 4294967295)))
	buffer.writei8(buf, 4, math.clamp(math.floor(q.steerX), -127, 127))
	buffer.writei8(buf, 5, math.clamp(math.floor(q.steerY), -127, 127))
	buffer.writeu8(buf, 6, math.clamp(math.floor(q.throttle), 0, 255))
	buffer.writeu8(buf, 7, math.clamp(math.floor(q.flags), 0, 255))
	buffer.writeu8(buf, 8, math.clamp(math.floor(q.fps), 0, 255))
	return buf
end

export type DecodedIntent = {
	runId: number,
	steerX: number,
	steerY: number,
	throttle: number,
	airBrake: boolean,
	lowDebris: boolean,
	fps: number?,
}

function MobilePerf.decodeIntent(buf: buffer): DecodedIntent?
	if type(buf) ~= "buffer" or buffer.len(buf) ~= MobilePerf.INTENT_PACKET_BYTES then
		return nil
	end
	local lo = balance.FLIGHT.MIN_THROTTLE
	local hi = balance.FLIGHT.MAX_THROTTLE
	local flags = buffer.readu8(buf, 7)
	local fps = buffer.readu8(buf, 8)
	return {
		runId = buffer.readu32(buf, 0),
		steerX = buffer.readi8(buf, 4) / 127,
		steerY = buffer.readi8(buf, 5) / 127,
		throttle = lo + (buffer.readu8(buf, 6) / 255) * (hi - lo),
		airBrake = flags % 2 == 1,
		lowDebris = math.floor(flags / 2) % 2 == 1,
		fps = if fps > 0 then fps else nil,
	}
end

function MobilePerf.intentChanged(prev: QuantizedIntent?, curr: QuantizedIntent): boolean
	if prev == nil then
		return true
	end
	return prev.runId ~= curr.runId
		or prev.steerX ~= curr.steerX
		or prev.steerY ~= curr.steerY
		or prev.throttle ~= curr.throttle
		or prev.flags ~= curr.flags
end

-- Send on a quantized delta (capped at INTENT_MAX_HZ) or on the 18 Hz
-- heartbeat so a dropped unreliable packet self-heals within ~55 ms.
function MobilePerf.shouldSendIntent(now: number, lastSentAt: number, changed: boolean): boolean
	if lastSentAt <= 0 then
		return true
	end
	local elapsed = now - lastSentAt
	if elapsed >= MobilePerf.INTENT_INTERVAL_SECONDS then
		return true
	end
	if changed and elapsed >= 1 / MobilePerf.INTENT_MAX_HZ then
		return true
	end
	return false
end

--------------------------------------------------------------------------------
-- Remote classification (item 255) & race break batches (item 268)
--------------------------------------------------------------------------------
local UNRELIABLE_REMOTES: { [string]: boolean } = {
	FlightIntent = true,
	VisualTelemetry = true,
	SpectateTick = true,
	RaceSpectate = true,
	RaceBreakBatch = true,
	RaceClaimVisual = true,
}

function MobilePerf.isUnreliableRemote(name: string): boolean
	return UNRELIABLE_REMOTES[name] == true
end

function MobilePerf.remoteKind(name: string): string
	return if MobilePerf.isUnreliableRemote(name) then "unreliable" else "reliable"
end

export type BreakBatch = {
	kind: string,
	breaks: { any },
	count: number,
}

function MobilePerf.makeBreakBatch(breaks: { any }): BreakBatch
	return { kind = "RaceBreakBatch", breaks = breaks, count = #breaks }
end

function MobilePerf.breakBatchDue(pendingCount: number): boolean
	return pendingCount > 0
end

--------------------------------------------------------------------------------
-- Rival interpolation with velocity lead (item 256)
--------------------------------------------------------------------------------
MobilePerf.RIVAL_LEAD_SECONDS = 0.12
MobilePerf.RIVAL_MAX_LEAD_STUDS = 24

export type Vec3Array = { number }

-- Extrapolate the target by its last observed velocity (capped), then
-- ease the render position toward it. Pure array math (Lune-friendly);
-- FlightController converts Vector3 to/from this shape.
function MobilePerf.rivalRenderStep(
	renderPos: Vec3Array,
	targetPos: Vec3Array,
	prevTargetPos: Vec3Array,
	secondsSinceTarget: number,
	dt: number
): Vec3Array
	local dtTarget = math.max(0.001, secondsSinceTarget)
	local lead = math.min(MobilePerf.RIVAL_LEAD_SECONDS, math.max(0, secondsSinceTarget))
	local out: Vec3Array = table.create(3)
	for i = 1, 3 do
		local vel = (targetPos[i] - prevTargetPos[i]) / dtTarget
		local extrapolated = targetPos[i] + vel * lead
		local delta = extrapolated - targetPos[i]
		if delta > MobilePerf.RIVAL_MAX_LEAD_STUDS then
			extrapolated = targetPos[i] + MobilePerf.RIVAL_MAX_LEAD_STUDS
		elseif -MobilePerf.RIVAL_MAX_LEAD_STUDS > delta then
			extrapolated = targetPos[i] - MobilePerf.RIVAL_MAX_LEAD_STUDS
		end
		local alpha = math.min(1, math.max(0, dt) * 14)
		out[i] = renderPos[i] + (extrapolated - renderPos[i]) * alpha
	end
	return out
end

function MobilePerf.rivalBroadcastDue(now: number, lastBroadcastAt: number): boolean
	return now - lastBroadcastAt >= MobilePerf.RIVAL_INTERVAL_SECONDS
end

--------------------------------------------------------------------------------
-- SegmentPool pre-warm + parking (items 251-253)
--------------------------------------------------------------------------------
MobilePerf.PARK_POSITION = { 0, -10000, 0 } :: Vec3Array
MobilePerf.PARK_Y = -10000

-- Per-key pre-warm counts. FieldBuilder fills every bucket to this many
-- parked parts at join/course creation so pooled scenery keys never
-- allocate Instance.new mid-flight (buckets only grow past this when a
-- window legitimately exceeds the pre-warm, capped per bucket).
MobilePerf.SEGMENT_POOL_PREWARM = {
	road = 6,
	road_grain = 10,
	edge = 12,
	curb = 12,
	sidewalk = 12,
	streetlamp = 12,
	lamp_glow = 12,
	dash = 24,
	crosswalk = 10,
	parked_car = 6,
	parked_car_cabin = 6,
	fire_hydrant = 8,
	traffic_cone = 12,
	hill = 6,
	far_ridge = 6,
	fence = 6,
	pine_trunk = 12,
	pine_canopy = 12,
	hill_dirt = 6,
	crane_mast = 6,
	crane_jib = 6,
	crane_beacon = 6,
	overpass = 8,
	skyline = 12,
	setback = 6,
	spire = 6,
	rooftop_beacon = 6,
	skyline_base = 6,
	roadside_trunk = 4,
	roadside_canopy = 4,
} :: { [string]: number }

function MobilePerf.poolPrewarmTotal(): number
	local total = 0
	for _, count in MobilePerf.SEGMENT_POOL_PREWARM do
		total += count
	end
	return total
end

function MobilePerf.parkPosition(): Vec3Array
	return { 0, MobilePerf.PARK_Y, 0 }
end

local DISTANT_POOL_KEYS: { [string]: boolean } = {
	hill = true,
	far_ridge = true,
	pine_canopy = true,
	hill_dirt = true,
	skyline = true,
	setback = true,
	spire = true,
	skyline_base = true,
	overpass = true,
	crane_mast = true,
	roadside_canopy = true,
}

function MobilePerf.isDistantPoolKey(key: string): boolean
	return DISTANT_POOL_KEYS[key] == true
end

MobilePerf.DECORATIVE_COLLISION_FIDELITY = "Box"
MobilePerf.COMPLEX_ROCKET_COLLISION_FIDELITY = "Hull"
MobilePerf.DISTANT_RENDER_FIDELITY = "Performance"

--------------------------------------------------------------------------------
-- Deterministic chunk streaming (item 257)
--------------------------------------------------------------------------------
MobilePerf.STREAMING_MODE = "custom_deterministic"
MobilePerf.STREAM_LOOKAHEAD_SEGMENTS = 5
MobilePerf.STREAM_KEEP_BEHIND_SEGMENTS = 2
MobilePerf.STREAM_RACE_LOOKAHEAD_SEGMENTS = 6
MobilePerf.AWAKE_PART_BUDGET = 150
MobilePerf.MEMORY_BUDGET_MB = 600
MobilePerf.CLIENT_BASE_MEMORY_MB = 320
MobilePerf.PART_ESTIMATE_KB = 24

function MobilePerf.streamingWindowSegments(): number
	return MobilePerf.STREAM_LOOKAHEAD_SEGMENTS + MobilePerf.STREAM_KEEP_BEHIND_SEGMENTS + 1
end

function MobilePerf.estimateStreamingWindowMb(partsPerSegment: number): number
	local parts = MobilePerf.streamingWindowSegments() * math.max(0, partsPerSegment)
	return MobilePerf.CLIENT_BASE_MEMORY_MB + parts * MobilePerf.PART_ESTIMATE_KB / 1024
end

function MobilePerf.streamingWithinBudget(partsPerSegment: number): boolean
	return MobilePerf.MEMORY_BUDGET_MB >= MobilePerf.estimateStreamingWindowMb(partsPerSegment)
end

--------------------------------------------------------------------------------
-- Flight light budget (item 266): max 4 active dynamic lights in flight.
-- Priority: thruster flame, nearest explosion(s), COND aura, refill orbs.
--------------------------------------------------------------------------------
MobilePerf.MAX_FLIGHT_LIGHTS = 4

export type LightPlanInput = {
	thruster: boolean,
	aura: boolean,
	explosions: number,
	orbs: number,
}

function MobilePerf.lightPlan(input: LightPlanInput): {
	thruster: boolean,
	aura: boolean,
	explosions: number,
	orbs: number,
	total: number,
}
	local remaining = MobilePerf.MAX_FLIGHT_LIGHTS
	local thruster = false
	if input.thruster and remaining > 0 then
		thruster = true
		remaining -= 1
	end
	local explosions = math.clamp(math.floor(input.explosions), 0, remaining)
	remaining -= explosions
	local aura = false
	if input.aura and remaining > 0 then
		aura = true
		remaining -= 1
	end
	local orbs = math.clamp(math.floor(input.orbs), 0, remaining)
	remaining -= orbs
	return {
		thruster = thruster,
		aura = aura,
		explosions = explosions,
		orbs = orbs,
		total = MobilePerf.MAX_FLIGHT_LIGHTS - remaining,
	}
end

--------------------------------------------------------------------------------
-- GRAPHICS LOW lighting (item 265)
--------------------------------------------------------------------------------
function MobilePerf.lowGraphicsLighting(low: boolean): {
	environmentDiffuseScale: number,
	environmentSpecularScale: number,
	globalShadows: boolean,
}
	if low then
		return { environmentDiffuseScale = 0, environmentSpecularScale = 0, globalShadows = false }
	end
	return { environmentDiffuseScale = 1, environmentSpecularScale = 1, globalShadows = true }
end

--------------------------------------------------------------------------------
-- Text-change caching (item 263) and viewport gating (item 272)
--------------------------------------------------------------------------------
function MobilePerf.newTextCache(): { [string]: string }
	return {}
end

-- Returns true only when the visible text actually changed, so callers
-- skip both the string building and the TextLabel.Text write on ties.
function MobilePerf.setCachedText(cache: { [string]: string }, key: string, text: string): boolean
	if cache[key] == text then
		return false
	end
	cache[key] = text
	return true
end

function MobilePerf.roundedIntText(prefix: string, value: number): string
	return prefix .. tostring(math.floor(value + 0.5))
end

function MobilePerf.viewportSpinActive(visible: boolean): boolean
	return visible == true
end

--------------------------------------------------------------------------------
-- Frame budget (item 271): 12 ms worst-case frame target.
--------------------------------------------------------------------------------
MobilePerf.FRAME_BUDGET_MS = 12

function MobilePerf.frameWithinBudget(frameMs: number): boolean
	return frameMs == frameMs and MobilePerf.FRAME_BUDGET_MS >= frameMs and frameMs >= 0
end

function MobilePerf.worstCaseFrameMs(segmentSpawnMs: number, explosionMs: number): number
	return math.max(0, segmentSpawnMs) + math.max(0, explosionMs)
end

--------------------------------------------------------------------------------
-- Asset preload dedupe (item 267)
--------------------------------------------------------------------------------
MobilePerf.PRELOAD_UI_ASSET_IDS = {} :: { string }

function MobilePerf.dedupeAssetIds(ids: { string }): { string }
	local seen: { [string]: boolean } = {}
	local out: { string } = table.create(#ids)
	for _, id in ids do
		if type(id) == "string" and id ~= "" and seen[id] ~= true then
			seen[id] = true
			table.insert(out, id)
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- Maid connection audit (item 262)
--------------------------------------------------------------------------------
export type Maid = {
	tasks: { any },
	destroyed: boolean,
}

function MobilePerf.newMaid(): Maid
	return { tasks = table.create(8), destroyed = false }
end

function MobilePerf.maidGiveTask(maid: Maid, task: any): any
	if maid.destroyed then
		if type(task) == "function" then
			pcall(task)
		elseif type(task) == "table" and type(task.Disconnect) == "function" then
			task:Disconnect()
		end
		return task
	end
	table.insert(maid.tasks, task)
	return task
end

function MobilePerf.maidCount(maid: Maid): number
	return #maid.tasks
end

function MobilePerf.maidDestroy(maid: Maid)
	if maid.destroyed then
		return
	end
	maid.destroyed = true
	for i = #maid.tasks, 1, -1 do
		local task: any = maid.tasks[i]
		if type(task) == "function" then
			pcall(task)
		elseif type(task) == "table" and type(task.Disconnect) == "function" then
			pcall(function()
				task:Disconnect()
			end)
		elseif type(task) == "table" and type(task.Destroy) == "function" then
			pcall(function()
				task:Destroy()
			end)
		end
		maid.tasks[i] = nil
	end
end

--------------------------------------------------------------------------------
-- Soak test math (item 275): 30 runs / 20 minutes, flat memory verdict.
--------------------------------------------------------------------------------
MobilePerf.SOAK_RUNS = 30
MobilePerf.SOAK_MINUTES = 20
MobilePerf.SOAK_MAX_GROWTH_MB = 25
MobilePerf.SOAK_MAX_SLOPE_MB_PER_RUN = 0.5

export type SoakSample = { runIndex: number, memoryMb: number }
export type SoakTracker = { samples: { SoakSample } }

function MobilePerf.newSoakTracker(): SoakTracker
	return { samples = table.create(MobilePerf.SOAK_RUNS) }
end

function MobilePerf.recordSoakSample(tracker: SoakTracker, runIndex: number, memoryMb: number)
	table.insert(tracker.samples, { runIndex = runIndex, memoryMb = memoryMb })
end

function MobilePerf.soakVerdict(tracker: SoakTracker): {
	ok: boolean,
	runs: number,
	growthMb: number,
	slopeMbPerRun: number,
	flat: boolean,
}
	local n = #tracker.samples
	if n == 0 then
		return { ok = false, runs = 0, growthMb = 0, slopeMbPerRun = 0, flat = false }
	end
	local first = tracker.samples[1].memoryMb
	local last = tracker.samples[n].memoryMb
	local sumX, sumY = 0, 0
	for i, sample in tracker.samples do
		sumX += i
		sumY += sample.memoryMb
	end
	local meanX = sumX / n
	local meanY = sumY / n
	local num, den = 0, 0
	for i, sample in tracker.samples do
		num += (i - meanX) * (sample.memoryMb - meanY)
		den += (i - meanX) * (i - meanX)
	end
	local slope = if den > 0 then num / den else 0
	local growth = last - first
	local flat = math.abs(slope) <= MobilePerf.SOAK_MAX_SLOPE_MB_PER_RUN
		and growth <= MobilePerf.SOAK_MAX_GROWTH_MB
	local ok = flat and n >= MobilePerf.SOAK_RUNS
	return { ok = ok, runs = n, growthMb = growth, slopeMbPerRun = slope, flat = flat }
end

return MobilePerf
