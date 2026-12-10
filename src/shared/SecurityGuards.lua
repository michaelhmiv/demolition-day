--!strict
--[[
	SecurityGuards — pure server anti-exploit rules for FP5 Section 14
	(items 326-332, 336).

	Zero Roblox service dependencies so the same guards run in GameServer
	(live), Lune specs and the Open Cloud SelfTest:

	- Item 331: client steering/throttle intents are NaN/Inf-rejected
	  (the `x ~= x` check) and math.clamp-ed before RunCore ever sees
	  them; RunCore applies the same clamp a second time defensively.
	- Item 327: the server-side minimum forward-speed floor. The client
	  has no velocity input at all (GameServer steps RunCore at a fixed
	  dt), and RunCore lifts any sub-floor speed back to the floor each
	  tick so a tampered state can never park the rocket at 0 m/s. The
	  floor is the mode-aware brake floor (FlightMechanics.brakeFloorSpeed:
	  cruise x airBrakeStrength, about 18 m/s on a starter build) rather
	  than a literal 55 m/s — see COVERAGE row 327 for the deviation.
	- Item 328: pickup claims validate against the server-known rocket
	  position, the magnet catch radius plus a speed-lag tolerance
	  (hard-capped at 40 studs), and the segment despawn plane.
	- Item 329: impact claims validate segment range against the
	  deterministic segment table window; duplicate-panel and hit-rate
	  rejection live in RunCore.reportImpact (elapsed-based).
	- Item 330: Destruction Chain timestamps are server elapsed times;
	  a chain is alive only inside the configured window (hard-capped
	  at 2.8s) and never when lastHitTime lies in the future.
	- Item 332: per-player token buckets for economy/social remotes.
	  BUY MAX is one atomic remote (TrackSystem.tryUpgradeLineMax), so
	  it always costs exactly 1 token regardless of levels bought.
	- Item 336: exponential-backoff delays for Roblox API retries
	  (OrderedDataStore / BadgeService / MarketplaceService reads).
]]

local balance = require("./balance")
local FlightMechanics = require("./FlightMechanics")
local PickupJuice = require("./PickupJuice")

local SecurityGuards = {}

local SECURITY = balance.SECURITY

local function finite(v: any, fallback: number): number
	-- Item 331: NaN fails `v ~= v`; infinities are rejected too.
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

SecurityGuards.isFinite = finite

--------------------------------------------------------------------------------
-- Item 331: clamp incoming steering/throttle vectors
--------------------------------------------------------------------------------

export type ClampedIntent = {
	steerX: number,
	steerY: number,
	throttle: number,
	airBrake: boolean,
}

function SecurityGuards.clampIntent(raw: any): ClampedIntent
	local src: { [string]: any } = if type(raw) == "table" then raw else {}
	local f = balance.FLIGHT
	return {
		steerX = math.clamp(finite(src.steerX, 0), -1, 1),
		steerY = math.clamp(finite(src.steerY, 0), -1, 1),
		throttle = math.clamp(
			finite(src.throttle, f.CRUISE_THROTTLE),
			f.MIN_THROTTLE,
			f.MAX_THROTTLE
		),
		airBrake = src.airBrake == true,
	}
end

-- True when a raw intent field is present but not a finite number
-- (wrong type, NaN via `x ~= x`, or +/-Inf).
function SecurityGuards.isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

--------------------------------------------------------------------------------
-- Item 327: minimum forward-speed floor (server-authoritative)
--------------------------------------------------------------------------------

function SecurityGuards.minSpeedFloor(cruiseSpeed: number, airBrakeStrength: number): number
	return FlightMechanics.brakeFloorSpeed(cruiseSpeed, airBrakeStrength)
end

-- Lifts a (possibly tampered) speed back to the floor. Speeds already
-- above the floor pass through untouched, so Air-Brake and glide
-- approaches never pop.
function SecurityGuards.enforceSpeedFloor(
	speed: number,
	cruiseSpeed: number,
	airBrakeStrength: number
): number
	local floorSpeed = SecurityGuards.minSpeedFloor(cruiseSpeed, airBrakeStrength)
	return math.max(finite(speed, floorSpeed), floorSpeed)
end

--------------------------------------------------------------------------------
-- Item 328: pickup claim validation (server-known position + magnet)
--------------------------------------------------------------------------------

function SecurityGuards.pickupClaimLimitStuds(magnetRadius: number): number
	local catchRadius = PickupJuice.pickupCatchRadius(magnetRadius)
	return math.min(
		SECURITY.PICKUP_MAX_CLAIM_STUDS,
		catchRadius + SECURITY.PICKUP_CLAIM_TOLERANCE_STUDS
	)
end

function SecurityGuards.distance3(a: { number }, b: { number }): number
	local dx = finite(a[1], 0) - finite(b[1], 0)
	local dy = finite(a[2], 0) - finite(b[2], 0)
	local dz = finite(a[3], 0) - finite(b[3], 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Returns (ok, reason): "ok", "invalid_segment",
-- "behind_despawn_plane", or "pickup_too_far".
function SecurityGuards.validatePickupClaim(
	rocketPos: { number },
	slotPos: { number },
	magnetRadius: number,
	slotSegmentIndex: number,
	currentSegmentIndex: number
): (boolean, string)
	local slotSeg = math.floor(finite(slotSegmentIndex, -1))
	local curSeg = math.max(1, math.floor(finite(currentSegmentIndex, 1)))
	if 1 > slotSeg then
		return false, "invalid_segment"
	end
	if slotSeg < curSeg - SECURITY.PICKUP_DESPAWN_SEGMENTS_BEHIND then
		return false, "behind_despawn_plane"
	end
	local dist = SecurityGuards.distance3(rocketPos, slotPos)
	if dist > SecurityGuards.pickupClaimLimitStuds(magnetRadius) then
		return false, "pickup_too_far"
	end
	return true, "ok"
end

--------------------------------------------------------------------------------
-- Item 329: impact claim segment range (duplicate/hit-rate in RunCore)
--------------------------------------------------------------------------------

-- Returns (ok, reason): "ok", "invalid_segment", "segment_out_of_range".
function SecurityGuards.validateImpactClaim(
	segmentIndex: number,
	partId: string,
	currentSegmentIndex: number,
	highestSegmentIndex: number
): (boolean, string)
	if type(partId) ~= "string" or partId == "" then
		return false, "invalid_segment"
	end
	if not SecurityGuards.isFiniteNumber(segmentIndex) then
		return false, "invalid_segment"
	end
	local seg = math.floor(segmentIndex)
	local cur = math.max(
		1,
		math.floor(
			SecurityGuards.isFiniteNumber(currentSegmentIndex) and (currentSegmentIndex :: number)
				or 1
		)
	)
	local high = math.floor(
		SecurityGuards.isFiniteNumber(highestSegmentIndex) and (highestSegmentIndex :: number)
			or cur
	)
	if 1 > seg or seg > high then
		return false, "segment_out_of_range"
	end
	if seg < cur - SECURITY.IMPACT_SEGMENTS_BEHIND then
		return false, "segment_out_of_range"
	end
	return true, "ok"
end

--------------------------------------------------------------------------------
-- Item 330: server Destruction Chain timestamps (hard cap 2.8s)
--------------------------------------------------------------------------------

function SecurityGuards.chainWindowSeconds(configuredWindow: number?): number
	local w = SecurityGuards.isFiniteNumber(configuredWindow) and (configuredWindow :: number)
		or balance.DESTRUCTION_CHAIN.WINDOW_SECONDS
	return math.min(math.max(0, w), SECURITY.CHAIN_MAX_WINDOW_SECONDS)
end

-- A chain is alive only when lastHitTime is not in the future (a frozen
-- or future timestamp can never keep a 5X chain alive) and the server
-- elapsed gap is inside the capped window.
function SecurityGuards.chainAlive(
	elapsed: number,
	lastHitTime: number,
	configuredWindow: number?
): boolean
	if
		not SecurityGuards.isFiniteNumber(elapsed) or not SecurityGuards.isFiniteNumber(lastHitTime)
	then
		return false
	end
	if lastHitTime > elapsed then
		return false
	end
	return elapsed - lastHitTime <= SecurityGuards.chainWindowSeconds(configuredWindow)
end

--------------------------------------------------------------------------------
-- Item 332: per-player token buckets (economy/social remotes)
--------------------------------------------------------------------------------

export type TokenBucket = {
	tokens: number,
	capacity: number,
	refillPerSec: number,
	lastRefillAt: number,
}

function SecurityGuards.newTokenBucket(now: number?): TokenBucket
	return {
		tokens = SECURITY.TOKEN_BUCKET_CAPACITY,
		capacity = SECURITY.TOKEN_BUCKET_CAPACITY,
		refillPerSec = SECURITY.TOKEN_BUCKET_REFILL_PER_SEC,
		lastRefillAt = SecurityGuards.isFiniteNumber(now) and (now :: number) or 0,
	}
end

-- Refills from elapsed server time, then spends cost tokens if affordable.
-- BUY MAX passes cost 1 (one atomic remote), however many levels it buys.
function SecurityGuards.tryTakeToken(bucket: TokenBucket, now: number, cost: number?): boolean
	local t = SecurityGuards.isFiniteNumber(now) and now or bucket.lastRefillAt
	local spend = math.max(0, SecurityGuards.isFiniteNumber(cost) and (cost :: number) or 1)
	if t > bucket.lastRefillAt then
		local refill = (t - bucket.lastRefillAt) * bucket.refillPerSec
		bucket.tokens = math.min(bucket.capacity, bucket.tokens + refill)
		bucket.lastRefillAt = t
	end
	if spend > bucket.tokens then
		return false
	end
	bucket.tokens -= spend
	return true
end

--------------------------------------------------------------------------------
-- Item 336: exponential backoff for Roblox API retries
--------------------------------------------------------------------------------

function SecurityGuards.backoffDelay(attempt: number, random01: number?): number
	local a =
		math.max(1, math.floor(SecurityGuards.isFiniteNumber(attempt) and (attempt :: number) or 1))
	local r = SecurityGuards.isFiniteNumber(random01) and math.clamp(random01 :: number, 0, 1) or 0
	return SECURITY.EXPONENTIAL_BACKOFF_BASE_SECONDS * (2 ^ (a - 1)) + r
end

-- Runs operation() (which pcall-wraps its own Roblox call and returns
-- true on success) up to maxAttempts times, waiting backoffDelay via
-- the injected sleeper between attempts. Returns true on first success.
function SecurityGuards.withRetry(
	maxAttempts: number,
	sleeper: ((seconds: number) -> ())?,
	operation: () -> boolean
): boolean
	local attempts = math.max(
		1,
		math.floor(SecurityGuards.isFiniteNumber(maxAttempts) and (maxAttempts :: number) or 1)
	)
	for attempt = 1, attempts do
		if operation() == true then
			return true
		end
		if attempts > attempt and sleeper ~= nil then
			sleeper(SecurityGuards.backoffDelay(attempt, 0))
		end
	end
	return false
end

return SecurityGuards
