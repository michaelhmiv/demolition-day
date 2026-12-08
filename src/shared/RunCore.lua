--!strict
--[[
	RunCore — pure server-authoritative endless rocket flight run state machine
	for Demolition Day v2.1 (BRIEF §6.1, §6.2, §6.5, §6.6, §6.11).

	Zero Roblox service dependencies so the exact same run math executes in:
	- GameServer (live authoritative server)
	- Lune unit specs & Anti-Infinite Monte Carlo CI gate (§9C.10)
	- Open Cloud Luau Execution SelfTest (§9B.4, §9B.6)
]]

local balance = require("./balance")
local CanyonGenerator = require("./CanyonGenerator")
local DamageModel = require("./DamageModel")
local HitDetection = require("./HitDetection")
local TrackSystem = require("./TrackSystem")

type RocketStats = TrackSystem.RocketStats
type SegmentPlan = CanyonGenerator.SegmentPlan
type SegmentRuntimeState = DamageModel.SegmentRuntimeState

local RunCore = {}

export type EndReason = "fuel" | "integrity" | "ground"

export type FlightIntent = {
	steerX: number, -- [-1, 1]
	steerY: number, -- [-1, 1]
	throttle: number, -- [MIN_THROTTLE, MAX_THROTTLE]
	airBrake: boolean,
}

export type RunSummary = {
	runId: number,
	seed: number,
	endReason: EndReason,
	distance: number,
	elapsed: number,
	damageDealt: number,
	bankedScorePickups: number,
	maxChainMultiplier: number,
	partsBroken: number,
	glassBroken: number,
	woodBroken: number,
	stoneBroken: number,
	steelBroken: number,
	coresDestroyed: number,
	explosivesDetonated: number,
	tankersDestroyed: number,
	depotsDestroyed: number,
	updraftsUsed: number,
	pickupsCollected: number,
	tankerDropsCollected: number,
	bestSingleStructurePayout: number,
	baseRubble: number,
	finalRubble: number,
	usedEmergencyRefuel: boolean,
	nonQualifying: boolean,
	isCotD: boolean,
	isFirstRun: boolean,
}

export type RunState = {
	runId: number,
	seed: number,
	isFirstRun: boolean,
	isCotD: boolean,
	isLoaner: boolean,
	stats: RocketStats,
	active: boolean,
	ended: boolean,
	settled: boolean,
	endReason: EndReason?,
	awaitingContinue: boolean,
	-- Physics & meters
	pos: { number }, -- { x, y, z }
	vel: { number }, -- { vx, vy, vz }
	speed: number,
	distance: number,
	elapsed: number,
	fuel: number,
	maxFuel: number,
	integrity: number,
	maxIntegrity: number,
	sputterActive: boolean,
	rooftopGraceUntil: number,
	-- Destruction Chain
	chainHits: number,
	chainMultiplier: number,
	maxChainMultiplier: number,
	lastHitTime: number,
	-- Tier behavior runtime flags
	ablativeAvailable: boolean,
	shockwaveAvailable: boolean,
	ricochetCount: number,
	-- Scoring & telemetry accumulators
	damageDealt: number,
	bankedScorePickups: number,
	partsBroken: number,
	glassBroken: number,
	woodBroken: number,
	stoneBroken: number,
	steelBroken: number,
	coresDestroyed: number,
	explosivesDetonated: number,
	tankersDestroyed: number,
	depotsDestroyed: number,
	updraftsUsed: number,
	pickupsCollected: number,
	tankerDropsCollected: number,
	bestSingleStructurePayout: number,
	-- Guarded Emergency Refuel
	emergencyRefuelsUsed: number,
	nonQualifying: boolean,
	doubleThisRunClaimed: boolean,
	-- Generated segments & runtimes indexed by segmentIndex
	segments: { [number]: SegmentPlan },
	runtimes: { [number]: SegmentRuntimeState },
	collectedPickups: { [string]: boolean },
	usedUpdrafts: { [string]: boolean },
	highestSegmentGenerated: number,
}

local function sanitizeFinite(v: any, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

function RunCore.computeChainMultiplier(chainHits: number): number
	local mult = 1
	for _, tier in balance.DESTRUCTION_CHAIN.TIERS do
		if chainHits >= tier.minHits then
			mult = tier.multiplier
		end
	end
	return mult
end

function RunCore.ensureSegmentsAhead(run: RunState, currentSegIndex: number, lookahead: number)
	local targetMax = currentSegIndex + lookahead
	while run.highestSegmentGenerated < targetMax do
		local nextIdx = run.highestSegmentGenerated + 1
		local plan = CanyonGenerator.generateSegment(run.seed, nextIdx, run.isFirstRun)
		run.segments[nextIdx] = plan
		run.runtimes[nextIdx] = DamageModel.createSegmentRuntime(nextIdx, plan.themeId, plan.parts)
		run.highestSegmentGenerated = nextIdx
	end
	-- Despawn passed segments strictly behind the player (BRIEF §6.8, §7.3)
	local minKeep = math.max(1, currentSegIndex - 2)
	for segIdx, _ in run.segments do
		if segIdx < minKeep then
			run.segments[segIdx] = nil
			run.runtimes[segIdx] = nil
		end
	end
end

function RunCore.createRun(
	runId: number,
	seed: number,
	levels: TrackSystem.TrackLevels,
	isFirstRun: boolean,
	isCotD: boolean
): RunState
	local effectiveLevels = if isCotD
		then TrackSystem.getPresetBuild("cotd_loaner")
		else TrackSystem.cloneLevels(levels)
	local stats = TrackSystem.computeStats(effectiveLevels)

	local run: RunState = {
		runId = runId,
		seed = seed,
		isFirstRun = isFirstRun and not isCotD,
		isCotD = isCotD,
		isLoaner = isCotD,
		stats = stats,
		active = true,
		ended = false,
		settled = false,
		endReason = nil,
		awaitingContinue = false,
		pos = { 0, 22, 0 },
		vel = { 0, 0, -stats.cruiseSpeed },
		speed = stats.cruiseSpeed,
		distance = 0,
		elapsed = 0,
		fuel = stats.fuelCapacity,
		maxFuel = stats.fuelCapacity,
		integrity = stats.maxIntegrity,
		maxIntegrity = stats.maxIntegrity,
		sputterActive = false,
		rooftopGraceUntil = 0,
		chainHits = 0,
		chainMultiplier = 1,
		maxChainMultiplier = 1,
		lastHitTime = -999,
		ablativeAvailable = true,
		shockwaveAvailable = true,
		ricochetCount = 0,
		damageDealt = 0,
		bankedScorePickups = 0,
		partsBroken = 0,
		glassBroken = 0,
		woodBroken = 0,
		stoneBroken = 0,
		steelBroken = 0,
		coresDestroyed = 0,
		explosivesDetonated = 0,
		tankersDestroyed = 0,
		depotsDestroyed = 0,
		updraftsUsed = 0,
		pickupsCollected = 0,
		tankerDropsCollected = 0,
		bestSingleStructurePayout = 0,
		emergencyRefuelsUsed = 0,
		nonQualifying = false,
		doubleThisRunClaimed = false,
		segments = {},
		runtimes = {},
		collectedPickups = {},
		usedUpdrafts = {},
		highestSegmentGenerated = 0,
	}

	RunCore.ensureSegmentsAhead(run, 1, 4)
	return run
end

-- Computes fuel burn rate per second at given throttle, air-brake, and updraft state.
function RunCore.computeFuelBurnPerSec(
	stats: RocketStats,
	throttle: number,
	airBrake: boolean,
	inUpdraft: boolean
): number
	local f = balance.FLIGHT
	local clampedThrottle = math.clamp(throttle, f.MIN_THROTTLE, f.MAX_THROTTLE)
	local speedRatio = stats.cruiseSpeed / f.BASE_CRUISE_SPEED
	local speedScale = 1 + f.SPEED_BURN_SCALE * math.max(0, speedRatio - 1)
	local throttleExp = f.THROTTLE_BURN_EXPONENT
	if stats.behaviors.engine_afterburner and clampedThrottle > 1.1 then
		throttleExp = f.THROTTLE_BURN_EXPONENT * 0.90
	end
	local burn = f.BASE_FUEL_BURN_PER_SEC
		* stats.fuelBurnMult
		* speedScale
		* (clampedThrottle ^ throttleExp)
	if airBrake then
		burn += f.AIR_BRAKE_FUEL_PER_SEC * stats.airBrakeFuelCostMult
	end
	if inUpdraft then
		burn *= f.UPDRAFT_FUEL_SAVE_FACTOR
	end
	return burn
end

-- Advances server-authoritative flight by dt seconds using sanitized intent.
function RunCore.step(run: RunState, dt: number, intent: FlightIntent): boolean
	if not run.active or run.ended then
		return false
	end
	local safeDt = math.clamp(sanitizeFinite(dt, 0), 0, 0.25)
	if safeDt <= 0 then
		return true
	end

	local f = balance.FLIGHT
	local stats = run.stats

	local steerX = math.clamp(sanitizeFinite(intent.steerX, 0), -1, 1)
	local steerY = math.clamp(sanitizeFinite(intent.steerY, 0), -1, 1)
	local throttle = math.clamp(
		sanitizeFinite(intent.throttle, f.CRUISE_THROTTLE),
		f.MIN_THROTTLE,
		f.MAX_THROTTLE
	)
	local airBrake = intent.airBrake == true

	run.elapsed += safeDt

	-- Expire Destruction Chain on empty air past window (BRIEF §6.5)
	if
		run.chainHits > 0
		and (run.elapsed - run.lastHitTime) > balance.DESTRUCTION_CHAIN.WINDOW_SECONDS
	then
		run.chainHits = 0
		run.chainMultiplier = 1
	end

	-- Current segment index
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	RunCore.ensureSegmentsAhead(run, segIndex, 4)

	-- Check if inside a thermal updraft (BRIEF §6.4b)
	local inUpdraft = false
	for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
		local seg = run.segments[checkIdx]
		if seg ~= nil then
			for _, u in seg.updrafts do
				local dx = run.pos[1] - u.position[1]
				local dz = run.pos[3] - u.position[3]
				local horizDist = math.sqrt(dx * dx + dz * dz)
				if
					horizDist <= u.radius
					and run.pos[2] >= (u.position[2] - u.height * 0.5)
					and run.pos[2] <= (u.position[2] + u.height * 0.5)
				then
					inUpdraft = true
					if not run.usedUpdrafts[u.id] then
						run.usedUpdrafts[u.id] = true
						run.updraftsUsed += 1
					end
					break
				end
			end
		end
		if inUpdraft then
			break
		end
	end

	-- Target forward speed
	local targetSpeed = stats.cruiseSpeed * throttle
	if stats.behaviors.engine_afterburner and throttle > 1.1 then
		targetSpeed *= 1.12
	end
	if inUpdraft and stats.behaviors.engine_thermal_surge then
		targetSpeed *= 1.08
	end
	if airBrake then
		targetSpeed *= stats.airBrakeStrength
	end

	local blend = math.min(1, safeDt * 5.0 * stats.throttleResponse)
	run.speed = run.speed + (targetSpeed - run.speed) * blend

	local vx = steerX * stats.turnRate
	local vy = steerY * (f.BASE_PITCH_RATE + (stats.turnRate - f.BASE_TURN_RATE) * 0.5)
		+ f.GRAVITY_DRAG_Y
	if inUpdraft then
		local lift = f.UPDRAFT_LIFT_PER_SEC
		if stats.behaviors.engine_thermal_surge then
			lift *= 1.2
		end
		vy += lift
	end
	local vz = -run.speed

	run.vel = { vx, vy, vz }
	run.pos[1] += vx * safeDt
	run.pos[2] += vy * safeDt
	run.pos[3] += vz * safeDt
	run.distance = math.max(run.distance, -run.pos[3])

	-- Soft-deflecting canyon walls & ceiling (BRIEF §6.3)
	if run.pos[1] < -f.CANYON_HALF_WIDTH then
		run.pos[1] = -f.CANYON_HALF_WIDTH
		run.vel[1] = math.abs(run.vel[1]) * 0.4
	elseif run.pos[1] > f.CANYON_HALF_WIDTH then
		run.pos[1] = f.CANYON_HALF_WIDTH
		run.vel[1] = -math.abs(run.vel[1]) * 0.4
	end
	if run.pos[2] > f.CANYON_CEILING_Y then
		run.pos[2] = f.CANYON_CEILING_Y
		run.vel[2] = -math.abs(run.vel[2]) * 0.3
	end

	-- Fuel burn + 15% sputter flag (BRIEF §6.6)
	local burn = RunCore.computeFuelBurnPerSec(stats, throttle, airBrake, inUpdraft) * safeDt
	run.fuel = math.max(0, run.fuel - burn)
	run.sputterActive = (run.fuel / math.max(1, run.maxFuel)) <= f.SPUTTER_FUEL_RATIO

	-- Capped slow Hull regen (BRIEF §6.7)
	if stats.hullRegenPerSec > 0 and run.integrity > 0 and run.integrity < run.maxIntegrity then
		run.integrity = math.min(run.maxIntegrity, run.integrity + stats.hullRegenPerSec * safeDt)
	end

	-- Auto-collect nearby pickups within Guidance magnet radius (server-authoritative)
	for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
		local seg = run.segments[checkIdx]
		if seg ~= nil then
			for _, slot in seg.pickups do
				if slot.kind ~= "empty" and not run.collectedPickups[slot.id] then
					local dx = run.pos[1] - slot.position[1]
					local dy = run.pos[2] - slot.position[2]
					local dz = run.pos[3] - slot.position[3]
					local d = math.sqrt(dx * dx + dy * dy + dz * dz)
					if d <= stats.magnetRadius then
						RunCore.collectPickup(run, slot.id, checkIdx)
					end
				end
			end
		end
	end

	-- Check the exact 3 run-end conditions (BRIEF §4A.5, §6.6)
	if run.pos[2] <= f.GROUND_LETHAL_Y and run.elapsed > run.rooftopGraceUntil then
		run.pos[2] = f.GROUND_LETHAL_Y
		RunCore.endRun(run, "ground")
		return false
	end
	if run.fuel <= 0 then
		RunCore.endRun(run, "fuel")
		return false
	end
	if run.integrity <= 0 then
		RunCore.endRun(run, "integrity")
		return false
	end

	return true
end

-- Server-authoritative pickup collection (idempotent; cannot double-collect).
function RunCore.collectPickup(
	run: RunState,
	pickupId: string,
	segmentIndexHint: number?
): (boolean, string, number)
	if not run.active or run.ended or run.collectedPickups[pickupId] then
		return false, "unavailable", 0
	end

	local foundSlot: CanyonGenerator.PickupSlotSpec? = nil
	if segmentIndexHint ~= nil and run.segments[segmentIndexHint] ~= nil then
		for _, s in run.segments[segmentIndexHint].pickups do
			if s.id == pickupId then
				foundSlot = s
				break
			end
		end
	end
	if foundSlot == nil then
		for _, seg in run.segments do
			for _, s in seg.pickups do
				if s.id == pickupId then
					foundSlot = s
					break
				end
			end
			if foundSlot ~= nil then
				break
			end
		end
	end

	if foundSlot == nil or foundSlot.kind == "empty" then
		return false, "not_found", 0
	end

	run.collectedPickups[pickupId] = true
	run.pickupsCollected += 1

	local applied = 0
	if foundSlot.kind == "fuel" then
		applied = foundSlot.value * run.stats.cellPotencyMult
		run.fuel = math.min(run.maxFuel, run.fuel + applied)
	elseif foundSlot.kind == "shield" then
		applied = foundSlot.value * run.stats.shieldPotencyMult
		run.integrity = math.min(run.maxIntegrity, run.integrity + applied)
	elseif foundSlot.kind == "score" then
		applied = math.floor(foundSlot.value + 0.5)
		run.bankedScorePickups += applied
	end
	return true, foundSlot.kind, applied
end

-- Server-authoritative impact validation against the generated segment model (BRIEF §7.2).
function RunCore.reportImpact(
	run: RunState,
	segmentIndex: number,
	partId: string,
	claimedImpulse: number?,
	hitNormal: { number }?
): DamageModel.ImpactOutcome?
	if not run.active or run.ended then
		return nil
	end
	local runtime = run.runtimes[segmentIndex]
	if runtime == nil then
		return nil
	end
	local partState = runtime.parts[partId]
	if partState == nil or partState.broken then
		return nil
	end

	-- Server computes honest max impulse from rocket massClass and authoritative speed
	local serverImpulse = run.stats.massClass * math.max(15, run.speed) * 0.52
	local maxAllowed = serverImpulse * 1.15
	local rawImpulse = if claimedImpulse ~= nil
		then math.min(sanitizeFinite(claimedImpulse, serverImpulse), maxAllowed)
		else serverImpulse

	-- Update Destruction Chain before applying damage
	if (run.elapsed - run.lastHitTime) <= balance.DESTRUCTION_CHAIN.WINDOW_SECONDS then
		run.chainHits += 1
	else
		run.chainHits = 1
	end
	run.lastHitTime = run.elapsed
	run.chainMultiplier = RunCore.computeChainMultiplier(run.chainHits)
	if run.chainMultiplier > run.maxChainMultiplier then
		run.maxChainMultiplier = run.chainMultiplier
	end

	local isRicochetHit = run.ricochetCount > 0
	local outcome = DamageModel.applyImpact(
		runtime,
		partId,
		rawImpulse,
		run.stats,
		maxAllowed,
		run.chainMultiplier,
		run.ablativeAvailable,
		isRicochetHit
	)

	if outcome.usedAblative then
		run.ablativeAvailable = false
	end

	-- Shockwave tier behavior: first impact each run adds bonus splash collapse
	if
		run.shockwaveAvailable
		and run.stats.behaviors.warhead_shockwave
		and outcome.appliedDamage > 0
	then
		run.shockwaveAvailable = false
		outcome.effectiveScoreDamage *= 1.25
	end

	run.damageDealt += outcome.effectiveScoreDamage
	run.integrity = math.max(0, run.integrity - outcome.hullCost)
	run.rooftopGraceUntil = run.elapsed + balance.FLIGHT.ROOFTOP_GRACE_SECONDS

	-- Track material & special prop counts for Demolition Contracts
	for _, brokenId in outcome.newlyBrokenIds do
		run.partsBroken += 1
		local bp = runtime.parts[brokenId]
		if bp ~= nil then
			local m = bp.spec.materialId
			if m == "glass" then
				run.glassBroken += 1
			elseif m == "wood" then
				run.woodBroken += 1
			elseif m == "stone" then
				run.stoneBroken += 1
			elseif m == "steel" then
				run.steelBroken += 1
			end
		end
	end

	if outcome.destroyedCore then
		run.coresDestroyed += 1
	end
	if outcome.detonatedExplosive then
		run.explosivesDetonated += 1
	end

	local band = balance.getDistanceBand(run.distance)
	if outcome.destroyedTanker then
		run.tankersDestroyed += 1
		run.tankerDropsCollected += 1
		local fuelGain = balance.PICKUPS.TANKER_FUEL_BASE_RESTORE
			* band.scarcityMult
			* run.stats.cellPotencyMult
		run.fuel = math.min(run.maxFuel, run.fuel + fuelGain)
	end
	if outcome.destroyedDepot then
		run.depotsDestroyed += 1
		local shieldGain = balance.PICKUPS.DEPOT_SHIELD_BASE_RESTORE
			* band.scarcityMult
			* run.stats.shieldPotencyMult
		run.integrity = math.min(run.maxIntegrity, run.integrity + shieldGain)
	end

	local structPayout =
		math.floor(outcome.effectiveScoreDamage * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE + 0.5)
	if structPayout > run.bestSingleStructurePayout then
		run.bestSingleStructurePayout = structPayout
	end

	-- Update velocity via swept HitDetection resolution (ricochet / penetration)
	local normal = hitNormal or { 0, 0, 1 }
	local newVel = HitDetection.resolveVelocity(
		run.vel,
		normal,
		outcome.reaction,
		outcome.materialId,
		run.stats.penetrationDampBonus,
		run.stats.ricochetEnergyRetention
	)
	run.vel = newVel
	if outcome.reaction == "deflect" or outcome.reaction == "crack" then
		run.ricochetCount = math.min(run.stats.ricochetMaxBounces, run.ricochetCount + 1)
	else
		run.ricochetCount = 0
	end

	if run.integrity <= 0 then
		RunCore.endRun(run, "integrity")
	end

	return outcome
end

function RunCore.endRun(run: RunState, reason: EndReason)
	if run.ended then
		return
	end
	run.active = false
	run.ended = true
	run.endReason = reason
	run.awaitingContinue = not run.isCotD
		and (reason == "fuel" or reason == "integrity")
		and (run.emergencyRefuelsUsed < balance.EMERGENCY_REFUEL.MAX_PER_RUN)
end

-- Guarded 1x/run Emergency Refuel (BRIEF §6.6, §7.9, §8, §9B.6):
-- - Hard-capped at 1x per run.
-- - Strictly disabled on Course of the Day.
-- - Flags run as nonQualifying so it CANNOT set PB or Leaderboard records.
function RunCore.tryEmergencyRefuel(run: RunState): (boolean, string)
	if run.isCotD then
		return false, "disabled_on_cotd"
	end
	if run.settled then
		return false, "already_settled"
	end
	if run.emergencyRefuelsUsed >= balance.EMERGENCY_REFUEL.MAX_PER_RUN then
		return false, "max_refuels_used"
	end
	if run.endReason == "ground" then
		return false, "ground_crash_ineligible"
	end

	run.emergencyRefuelsUsed += 1
	run.nonQualifying = true
	run.ended = false
	run.active = true
	run.endReason = nil
	run.awaitingContinue = false
	run.fuel = math.min(
		run.maxFuel,
		run.fuel + run.maxFuel * balance.EMERGENCY_REFUEL.FUEL_RESTORE_FRACTION
	)
	run.integrity = math.min(
		run.maxIntegrity,
		run.integrity + run.maxIntegrity * balance.EMERGENCY_REFUEL.HULL_RESTORE_FRACTION
	)
	run.sputterActive = false
	return true, "ok"
end

-- Locked §6.11 payout formula:
-- Rubble = (damage dealt * config conversion rate) + banked score pickups + (distance * minor config stream)
-- Multiplied by CONDEMN, 2x Rubble Pass/Boost, and Server Frenzy.
function RunCore.computePayout(
	run: RunState,
	condemnMultiplier: number,
	has2xRubble: boolean,
	hasServerFrenzy: boolean
): (number, number)
	local baseRubble = (run.damageDealt * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE)
		+ run.bankedScorePickups
		+ (run.distance * balance.PAYOUT.DISTANCE_RUBBLE_PER_METER)
	local mult = math.max(1.0, condemnMultiplier)
	if has2xRubble then
		mult *= 2.0
	end
	if hasServerFrenzy then
		mult *= balance.SERVER_FRENZY.MULTIPLIER
	end
	return math.floor(baseRubble + 0.5), math.floor(baseRubble * mult + 0.5)
end

-- Settles a finished run once (idempotent: replayed settle pays 0).
function RunCore.settleRun(
	run: RunState,
	condemnMultiplier: number,
	has2xRubble: boolean,
	hasServerFrenzy: boolean
): RunSummary?
	if not run.ended or run.settled then
		return nil
	end
	run.settled = true
	run.awaitingContinue = false

	local baseRubble, finalRubble =
		RunCore.computePayout(run, condemnMultiplier, has2xRubble, hasServerFrenzy)

	return {
		runId = run.runId,
		seed = run.seed,
		endReason = run.endReason or "fuel",
		distance = math.floor(run.distance * 10 + 0.5) / 10,
		elapsed = math.floor(run.elapsed * 10 + 0.5) / 10,
		damageDealt = math.floor(run.damageDealt + 0.5),
		bankedScorePickups = run.bankedScorePickups,
		maxChainMultiplier = run.maxChainMultiplier,
		partsBroken = run.partsBroken,
		glassBroken = run.glassBroken,
		woodBroken = run.woodBroken,
		stoneBroken = run.stoneBroken,
		steelBroken = run.steelBroken,
		coresDestroyed = run.coresDestroyed,
		explosivesDetonated = run.explosivesDetonated,
		tankersDestroyed = run.tankersDestroyed,
		depotsDestroyed = run.depotsDestroyed,
		updraftsUsed = run.updraftsUsed,
		pickupsCollected = run.pickupsCollected,
		tankerDropsCollected = run.tankerDropsCollected,
		bestSingleStructurePayout = run.bestSingleStructurePayout,
		baseRubble = baseRubble,
		finalRubble = finalRubble,
		usedEmergencyRefuel = run.emergencyRefuelsUsed > 0,
		nonQualifying = run.nonQualifying,
		isCotD = run.isCotD,
		isFirstRun = run.isFirstRun,
	}
end

return RunCore
