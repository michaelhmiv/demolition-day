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
local FlightFeel = require("./FlightFeel")
local FlightMechanics = require("./FlightMechanics")
local DestructionPhysics = require("./DestructionPhysics")
local HitDetection = require("./HitDetection")
local PickupJuice = require("./PickupJuice")
local SecurityGuards = require("./SecurityGuards") -- FP5 Section 14 anti-exploit guards
local TrackSystem = require("./TrackSystem")
local LiveEvents = require("./LiveEvents")
local MobilePerf = require("./MobilePerf")
local AudioDesign = require("./AudioDesign")

type RocketStats = TrackSystem.RocketStats
type SegmentPlan = CanyonGenerator.SegmentPlan
type SegmentRuntimeState = DamageModel.SegmentRuntimeState

local RunCore = {}

export type EndReason = "fuel" | "integrity" | "ground" | "finish"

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
	-- FP4 rows 50/51: pre-multiplier payout breakdown for the Run Complete
	-- ledger lines (optional so hand-built summaries in tests stay valid).
	damageRubble: number?,
	distanceRubble: number?,
	-- FP5 item 304: Run 1 floor top-up so Upgrade #1 is always affordable.
	firstRunGuaranteeRubble: number?,
	usedEmergencyRefuel: boolean,
	nonQualifying: boolean,
	isCotD: boolean,
	isFirstRun: boolean,
	-- FP4 rows 39/40: active specialization core for this run ("" = none).
	specializationId: string?,
	-- FP4 Section 3: race settlement add-ons (nil on solo/Daily runs).
	isRace: boolean?,
	racePlacementBonus: number?,
	raceStreakBonus: number?,
	raceRating: number?,
	-- FP5 Section 2 skill counters (optional for hand-built summaries).
	nearMisses: number?,
	clutchSaves: number?,
	reignitions: number?,
	doubleBanks: number?,
	tripleBanks: number?,
	-- FP5 Section 3 counters (optional for hand-built summaries).
	dominoes: number?,
	keystoneCollapses: number?,
	structuresCleared: number?,
	burnTicks: number?,
	-- FP5 Section 5 counters (optional for hand-built summaries).
	ablativeRecharges: number?,
	shockwavesRecharged: number?,
	isTestFlight: boolean?,
	-- FP5 Section 10 counters (optional for hand-built summaries).
	fuelCellsGrabbed: number?,
	shieldCellsGrabbed: number?,
	skyRingsFlown: number?,
	ricochetsPerformed: number?,
	waterTowersDestroyed: number?,
	longestFiveXChainSeconds: number?,
	fastest1000mSplitSeconds: number?,
	distanceByTheme: { [string]: number }?,
	liveEventMultiplier: number?,
	-- FP5 items 326/340: Air-Brake telemetry carried into settlement.
	airBrakeUsageSeconds: number?,
	overheatCount: number?,
	groupBonusActive: boolean?,
}

export type StepImpactEvent = {
	segmentIndex: number,
	partId: string,
	hitPos: { number },
	normal: { number },
	outcome: DamageModel.ImpactOutcome,
	isRicochet: boolean,
	isRooftopScrape: boolean,
	-- FP5 items 27/32/34/36/42: air-brake precision, bank rewards,
	-- roof-skip, core-pierce and impact-angle classification.
	usedAirBrakePrecision: boolean?,
	bankMultiplier: number?,
	bankText: string?,
	ricochetAngleClass: string?,
	isRoofSkip: boolean?,
	usedCorePierce: boolean?,
}

export type StepPickupEvent = {
	id: string,
	segmentIndex: number,
	kind: CanyonGenerator.PickupKind,
	applied: number,
	pos: { number },
	-- FP5 items 48/49: reignition kick and clutch-save flags.
	clutchSave: boolean?,
	reignition: boolean?,
}

export type StepWallBounceEvent = {
	pos: { number },
	normal: { number },
	-- FP5 item 41: soft wall-kick heading nudge in degrees.
	kickDeg: number?,
}

export type StepSkyBonusEvent = {
	segmentIndex: number,
	pos: { number },
	rubble: number,
}

export type StepNearMissEvent = {
	segmentIndex: number,
	partId: string,
	pos: { number },
	chargeBonus: number,
}

export type StepDopplerEvent = {
	segmentIndex: number,
	partId: string,
	pos: { number },
	speed: number,
	gapStuds: number,
}

export type StepBurnTickEvent = {
	pos: { number },
	rubble: number,
}

export type BurnState = {
	partId: string,
	segmentIndex: number,
	pos: { number },
	expiresAt: number,
	lastTickAt: number,
}

export type StepEvents = {
	impacts: { StepImpactEvent },
	pickups: { StepPickupEvent },
	wallBounce: StepWallBounceEvent?,
	updraftEntered: boolean,
	chainDropped: boolean,
	-- FP4 row 302: a Sky Bonus Ring was flown through this step.
	skyBonus: StepSkyBonusEvent?,
	-- FP5 Section 2 one-step events (items 26/28/31/39).
	airBrakeFeathered: boolean?,
	launchBoost: boolean?,
	updraftSlingshot: boolean?,
	nearMiss: StepNearMissEvent?,
	-- FP5 item 278: close high-speed skim past a tower/bridge.
	dopplerWhoosh: StepDopplerEvent?,
	-- FP5 item 66: IGNITION DoT ticks fired this step.
	burnTicks: { StepBurnTickEvent }?,
	-- FP5 item 105: Ablative Plating recharged this step.
	ablativeRecharged: boolean?,
}

export type RunState = {
	runId: number,
	seed: number,
	isFirstRun: boolean,
	isCotD: boolean,
	isLoaner: boolean,
	-- FP4 Section 3: true for shared-course races (bots + humans). Race runs
	-- never offer Emergency Refuel and end with reason "finish" at the arch.
	isRace: boolean,
	-- FP4 rows 39/40: specialization core applied to this run's stats.
	specializationId: string,
	-- FP4 row 41: CONDEMN level shaping track caps for this run (0 = none;
	-- always 0 on the equalized CotD loaner).
	condemnLevel: number,
	stats: RocketStats,
	active: boolean,
	ended: boolean,
	settled: boolean,
	endReason: EndReason?,
	awaitingContinue: boolean,
	terminalTickDelivered: boolean?,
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
	fuelGraceRemaining: number,
	ricochetVelOffset: { number },
	-- FP4 Section 8: morph drives tier-aware swept body samples (row 245);
	-- throttleCurrent mirrors the last intent for audio/FOV telemetry.
	morph: TrackSystem.MorphDescriptor,
	throttleCurrent: number,
	updraftBoostRemaining: number,
	panelInvulnUntil: { [string]: number },
	stepEvents: StepEvents,
	-- Destruction Chain
	chainHits: number,
	chainMultiplier: number,
	maxChainMultiplier: number,
	lastHitTime: number,
	-- Tier behavior runtime flags
	ablativeAvailable: boolean,
	shockwaveAvailable: boolean,
	ricochetCount: number,
	airBrakeActive: boolean,
	inUpdraft: boolean,
	coreLockTargetPos: { number }?,
	-- FP5 Section 2 flight-mechanics state (items 26-49).
	airBrakeCharge: number,
	airBrakeOverheatedRemaining: number,
	-- FP5 item 326: server-authoritative capacitor telemetry (client intent
	-- carries only the held boolean; charge/overheat live here alone).
	airBrakeRechargeRate: number,
	airBrakeOverheatUntil: number,
	airBrakeUsageSeconds: number,
	overheatCount: number,
	-- FP5 item 329: impact-claim rate window + rejection tallies.
	impactClaimWindowStart: number,
	impactClaimWindowCount: number,
	rejectedImpactClaims: number,
	airBrakeWasHeld: boolean,
	airBrakeDeploy01: number,
	throttleSmoothed: number,
	bankingUntil: number,
	launchBoostRemaining: number,
	launchBoostClaimed: boolean,
	slingshotRemaining: number,
	wasInUpdraft: boolean,
	groundEffectTimer: number,
	groundEffectActive: boolean,
	stallBuffetActive: boolean,
	diveMomentumActive: boolean,
	nearMissAwarded: { [string]: boolean },
	dopplerAwarded: { [string]: boolean },
	nearMisses: number,
	clutchSaves: number,
	reignitions: number,
	doubleBanks: number,
	tripleBanks: number,
	-- FP5 Section 3 state (items 51/52/66/74).
	burns: { BurnState },
	burnTicks: number,
	dominoes: number,
	keystoneCollapses: number,
	structuresCleared: number,
	-- FP5 Section 5 state (items 101-107/111).
	isTestFlight: boolean,
	nextAblativeRechargeAt: number,
	ablativeRecharges: number,
	shockwavesRecharged: number,
	thermalSurgeRemaining: number,
	juggernautSynergyRestores: number,
	lastPickupClutchSave: boolean,
	lastPickupReignition: boolean,
	-- Scoring & telemetry accumulators
	damageDealt: number,
	-- FP4 row 27: damage attributed per distance band for band-scaled payout.
	damageDealtByBand: { [string]: number },
	-- FP4 row 50: distance flown attributed per distance band for the
	-- band-scaled Distance Bonus stream.
	distanceByBand: { [string]: number },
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
	-- FP5 item 205: post-Continue invulnerability bubble + debris sweep.
	postRefuelInvulnerableUntil: number,
	refuelSweepsCleared: number,
	lastRefuelSweep: { { segmentIndex: number, partId: string } },
	-- Generated segments & runtimes indexed by segmentIndex
	segments: { [number]: SegmentPlan },
	runtimes: { [number]: SegmentRuntimeState },
	collectedPickups: { [string]: boolean },
	-- FP4 row 302: collected Sky Bonus Rings by segment index.
	collectedSkyRings: { [number]: boolean },
	skyBonusesCollected: number,
	-- FP5 Section 10 counters (contracts + Personal Records).
	fuelCellsGrabbed: number,
	shieldCellsGrabbed: number,
	ricochetsPerformed: number,
	waterTowersDestroyed: number,
	fiveXStintStart: number,
	longestFiveXChainSeconds: number,
	split1000Elapsed: number,
	distanceByTheme: { [string]: number },
	usedUpdrafts: { [string]: boolean },
	highestSegmentGenerated: number,
}

local function sanitizeFinite(v: any, fallback: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return fallback
end

-- FP4 row 49: chain caps at 5x, or 8x with the Pinball (Ricochet) Core.
function RunCore.computeChainMultiplier(chainHits: number, specializationId: string?): number
	local mult = 1
	for _, tier in balance.DESTRUCTION_CHAIN.TIERS do
		if chainHits >= tier.minHits then
			mult = tier.multiplier
		end
	end
	local cap = balance.DESTRUCTION_CHAIN.BASE_MAX_MULT
	if specializationId == "pinball" then
		cap = balance.DESTRUCTION_CHAIN.RICOCHET_CORE_MAX_MULT
		for _, tier in balance.DESTRUCTION_CHAIN.RICOCHET_TIERS do
			if chainHits >= tier.minHits then
				mult = tier.multiplier
			end
		end
	end
	return math.min(mult, cap)
end

function RunCore.ensureSegmentsAhead(run: RunState, currentSegIndex: number, lookahead: number)
	local targetMax = currentSegIndex + lookahead
	while run.highestSegmentGenerated < targetMax do
		local nextIdx = run.highestSegmentGenerated + 1
		local plan = CanyonGenerator.generateSegment(run.seed, nextIdx, run.isFirstRun, run.isCotD)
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
	isCotD: boolean,
	-- FP4 rows 39/40: optional active specialization core (ignored on the
	-- equalized CotD loaner so every daily-course pilot flies the same rocket).
	specializationId: string?,
	-- FP4 row 41: optional CONDEMN level raising track caps (ignored on CotD).
	condemnLevel: number?,
	-- FP4 Section 3: true when this run is a shared-course race leg.
	isRace: boolean?,
	-- FP5 item 111: true for Garage TEST FLIGHT runs.
	isTestFlight: boolean?
): RunState
	local effectiveLevels = if isCotD
		then TrackSystem.getPresetBuild("cotd_loaner")
		else TrackSystem.cloneLevels(levels, condemnLevel) -- FP4 row 41: keep CONDEMN-raised levels
	local stats = TrackSystem.computeStats(
		effectiveLevels,
		-- FP5 item 122: loaner builds (CotD/races) fly the player's picked
		-- Specialization Core; levels stay equalized, the Core choice is theirs.
		specializationId,
		if isCotD then 0 else condemnLevel
	)

	local run: RunState = {
		runId = runId,
		seed = seed,
		isFirstRun = isFirstRun and not isCotD,
		isCotD = isCotD,
		isLoaner = isCotD,
		isRace = isRace == true,
		isTestFlight = isTestFlight == true,
		specializationId = stats.specializationId,
		condemnLevel = stats.condemnLevel,
		stats = stats,
		active = true,
		ended = false,
		settled = false,
		endReason = nil,
		awaitingContinue = false,
		terminalTickDelivered = false,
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
		fuelGraceRemaining = balance.FLIGHT.FUEL_GRACE_GLIDE_SECONDS,
		morph = TrackSystem.computeMorph(effectiveLevels, stats.condemnLevel),
		throttleCurrent = balance.FLIGHT.CRUISE_THROTTLE,
		ricochetVelOffset = { 0, 0, 0 },
		updraftBoostRemaining = 0,
		panelInvulnUntil = {},
		stepEvents = {
			impacts = table.create(4),
			pickups = table.create(4),
			wallBounce = nil,
			updraftEntered = false,
			chainDropped = false,
			skyBonus = nil,
			airBrakeFeathered = false,
			launchBoost = false,
			updraftSlingshot = false,
			nearMiss = nil,
		},
		chainHits = 0,
		chainMultiplier = 1,
		maxChainMultiplier = 1,
		lastHitTime = -999,
		ablativeAvailable = true,
		shockwaveAvailable = true,
		ricochetCount = 0,
		airBrakeActive = false,
		inUpdraft = false,
		coreLockTargetPos = nil,
		airBrakeCharge = balance.FLIGHT_MECHANICS.AIR_BRAKE_CAPACITOR_SECONDS,
		airBrakeOverheatedRemaining = 0,
		airBrakeRechargeRate = balance.FLIGHT_MECHANICS.AIR_BRAKE_REGEN_PER_SEC
			* math.max(0, stats.airBrakeRegenMult or 1),
		airBrakeOverheatUntil = 0,
		airBrakeUsageSeconds = 0,
		overheatCount = 0,
		impactClaimWindowStart = 0,
		impactClaimWindowCount = 0,
		rejectedImpactClaims = 0,
		airBrakeWasHeld = false,
		airBrakeDeploy01 = 0,
		throttleSmoothed = balance.FLIGHT.CRUISE_THROTTLE,
		bankingUntil = 0,
		launchBoostRemaining = 0,
		launchBoostClaimed = false,
		slingshotRemaining = 0,
		wasInUpdraft = false,
		groundEffectTimer = 0,
		groundEffectActive = false,
		stallBuffetActive = false,
		diveMomentumActive = false,
		nearMissAwarded = {},
		dopplerAwarded = {},
		nearMisses = 0,
		clutchSaves = 0,
		reignitions = 0,
		doubleBanks = 0,
		tripleBanks = 0,
		burns = {},
		burnTicks = 0,
		dominoes = 0,
		keystoneCollapses = 0,
		structuresCleared = 0,
		nextAblativeRechargeAt = balance.BUILD.ABLATIVE_RECHARGE_METERS,
		ablativeRecharges = 0,
		shockwavesRecharged = 0,
		thermalSurgeRemaining = 0,
		juggernautSynergyRestores = 0,
		lastPickupClutchSave = false,
		lastPickupReignition = false,
		damageDealt = 0,
		damageDealtByBand = {},
		distanceByBand = {},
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
		postRefuelInvulnerableUntil = 0,
		refuelSweepsCleared = 0,
		lastRefuelSweep = {},
		segments = table.create(8),
		runtimes = table.create(8),
		collectedPickups = {},
		collectedSkyRings = {},
		skyBonusesCollected = 0,
		fuelCellsGrabbed = 0,
		shieldCellsGrabbed = 0,
		ricochetsPerformed = 0,
		waterTowersDestroyed = 0,
		fiveXStintStart = -1,
		longestFiveXChainSeconds = 0,
		split1000Elapsed = 0,
		distanceByTheme = {},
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
	inUpdraft: boolean,
	-- FP5 item 29/30 (optional, level cruise defaults keep Monte Carlo
	-- inputs identical): vertical intent and ground-effect state.
	vyIntent: number?,
	groundEffectActive: boolean?,
	-- FP5 items 101/102: distance for Marathon deep-band burn / Slipstream.
	distanceMeters: number?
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
	-- FP4 row 32: Efficient Coast tier behavior rewards gentle throttle.
	if stats.behaviors.engine_efficient_coast and clampedThrottle <= 0.65 then
		burn *= 0.85
	end
	if airBrake then
		burn += f.AIR_BRAKE_FUEL_PER_SEC * stats.airBrakeFuelCostMult
	end
	if inUpdraft then
		burn *= f.UPDRAFT_FUEL_SAVE_FACTOR
	end
	-- FP5 items 29/30: steep climbs burn slightly more; steady
	-- ground-effect flight at 6-10 studs burns 8% less.
	burn *= FlightMechanics.climbFuelMult(vyIntent or 0)
	if groundEffectActive == true then
		burn *= balance.FLIGHT_MECHANICS.GROUND_EFFECT_FUEL_MULT
	end
	-- FP5 item 102: Slipstream synergy pays +10% efficiency at high speed.
	if
		stats.synergies ~= nil
		and stats.synergies.slipstream == true
		and clampedThrottle >= balance.BUILD.SLIPSTREAM_MIN_THROTTLE
	then
		burn *= balance.BUILD.SLIPSTREAM_BURN_MULT
	end
	-- FP5 item 101: Marathon Core burns fuel slower in the deep bands.
	if
		stats.specializationId == "marathon"
		and distanceMeters ~= nil
		and (distanceMeters :: number) >= balance.BUILD.MARATHON_HIGH_BAND_MIN_DISTANCE
	then
		burn *= stats.highBandBurnMult or 1.0
	end
	return burn
end

-- FP4 row 235: exponential steering curve lives in FlightFeel (single source).
local applySteerCurve = FlightFeel.steerCurve

local function distPointToSegment(p0: { number }, p1: { number }, q: { number }): number
	local vx = p1[1] - p0[1]
	local vy = p1[2] - p0[2]
	local vz = p1[3] - p0[3]
	local lenSq = vx * vx + vy * vy + vz * vz
	local t = 0
	if lenSq > 1e-6 then
		t = math.clamp(
			((q[1] - p0[1]) * vx + (q[2] - p0[2]) * vy + (q[3] - p0[3]) * vz) / lenSq,
			0,
			1
		)
	end
	local cx = p0[1] + vx * t
	local cy = p0[2] + vy * t
	local cz = p0[3] + vz * t
	local dx = q[1] - cx
	local dy = q[2] - cy
	local dz = q[3] - cz
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Returns the nearest uncollected fuel pickup or unbroken fuel tanker ahead within 240 studs (v2.3 Row 15/106).
function RunCore.findNearestFuelAhead(run: RunState): { number }?
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local bestPos: { number }? = nil
	local bestDist = 240
	for checkIdx = segIndex, segIndex + 4 do
		local seg = run.segments[checkIdx]
		if seg ~= nil then
			for _, slot in seg.pickups do
				if slot.kind == "fuel" and not run.collectedPickups[slot.id] then
					local ahead = run.pos[3] - slot.position[3]
					if ahead > 6 and ahead < bestDist then
						bestDist = ahead
						bestPos = slot.position
					end
				end
			end
		end
		local runtime = run.runtimes[checkIdx]
		if runtime ~= nil then
			for _, partId in runtime.partOrder do
				local ps = runtime.parts[partId]
				if ps ~= nil and not ps.broken and ps.spec.kind == "tanker" then
					local ahead = run.pos[3] - ps.spec.position[3]
					if ahead > 6 and ahead < bestDist then
						bestDist = ahead
						bestPos = ps.spec.position
					end
				end
			end
		end
	end
	return bestPos
end

-- Returns the nearest unbroken Core ahead within 140 studs for Core Lock guidance assist (v2.3 Row 173/232).
function RunCore.findNearestCoreAhead(run: RunState): { number }?
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local bestPos: { number }? = nil
	local bestDist = 140
	for checkIdx = segIndex, segIndex + 2 do
		local runtime = run.runtimes[checkIdx]
		if runtime ~= nil then
			for _, partId in runtime.partOrder do
				local ps = runtime.parts[partId]
				if ps ~= nil and not ps.broken and (ps.spec.isCore or ps.spec.kind == "core") then
					local ahead = run.pos[3] - ps.spec.position[3]
					if ahead > 8 and ahead < bestDist then
						bestDist = ahead
						bestPos = ps.spec.position
					end
				end
			end
		end
	end
	return bestPos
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

	-- Reset per-step event stream
	run.stepEvents = {
		impacts = table.create(4),
		pickups = table.create(4),
		wallBounce = nil,
		updraftEntered = false,
		chainDropped = false,
		skyBonus = nil,
		burnTicks = table.create(2),
	}

	local f = balance.FLIGHT
	local stats = run.stats

	-- FP5 item 331: NaN/Inf-reject + math.clamp every client vector here
	-- (GameCore clamps too; this second pass is defense in depth).
	local clampedIntent = SecurityGuards.clampIntent(intent)
	local rawSteerX = clampedIntent.steerX
	local rawSteerY = clampedIntent.steerY
	local steerX = applySteerCurve(rawSteerX)
	local steerY = applySteerCurve(rawSteerY)
	local throttle = clampedIntent.throttle
	local airBrake = clampedIntent.airBrake
	-- FP5 item 43: THROTTLE slews over 0.35s instead of snapping.
	run.throttleSmoothed = FlightMechanics.stepThrottle(run.throttleSmoothed, throttle, safeDt)
	local smoothedThrottle = run.throttleSmoothed
	run.throttleCurrent = smoothedThrottle
	-- FP5 item 39: tap THROTTLE on IGNITION inside the 1s pad window.
	if FlightMechanics.launchBoostEligible(run.elapsed, throttle, run.launchBoostClaimed) then
		run.launchBoostClaimed = true
		run.launchBoostRemaining = balance.FLIGHT_MECHANICS.LAUNCH_BOOST_SECONDS
		run.stepEvents.launchBoost = true
	end

	run.elapsed += safeDt

	-- FP5 item 66: IGNITION burns behind the rocket tick BURN +15 RBL
	-- at +1s/+2s across the 2s burn; each tick extends the chain briefly.
	if #run.burns > 0 then
		local keptBurns: { BurnState } = {}
		for _, burn in run.burns do
			if not (run.elapsed > burn.expiresAt) then
				if DestructionPhysics.burnTickDue(run.elapsed, burn.expiresAt, burn.lastTickAt) then
					burn.lastTickAt = run.elapsed
					run.burnTicks += 1
					run.bankedScorePickups += balance.DESTRUCT.IGNITION_TICK_RUBBLE
					if run.chainHits > 0 then
						run.lastHitTime = math.min(
							run.elapsed,
							run.lastHitTime + balance.DESTRUCT.IGNITION_TICK_SECONDS
						)
					end
					if run.stepEvents.burnTicks ~= nil then
						table.insert(run.stepEvents.burnTicks, {
							pos = burn.pos,
							rubble = balance.DESTRUCT.IGNITION_TICK_RUBBLE,
						})
					end
				end
				table.insert(keptBurns, burn)
			end
		end
		run.burns = keptBurns
	end

	-- Expire Destruction Chain on empty air past window (BRIEF §6.5, #95)
	-- FP5 item 330: server elapsed timestamps only, hard-capped window;
	-- a future lastHitTime (chain-freeze attempt) reads as expired.
	if
		run.chainHits > 0
		and not SecurityGuards.chainAlive(
			run.elapsed,
			run.lastHitTime,
			balance.DESTRUCTION_CHAIN.WINDOW_SECONDS
		)
	then
		if run.chainMultiplier > 1 then
			run.stepEvents.chainDropped = true
		end
		run.chainHits = 0
		run.chainMultiplier = 1
	end

	-- FP5 item 240: longest continuous 5x+ Chain stint this run.
	if run.chainMultiplier >= 5 then
		if run.fiveXStintStart < 0 then
			run.fiveXStintStart = run.elapsed
		end
		local stint = run.elapsed - run.fiveXStintStart
		if stint > run.longestFiveXChainSeconds then
			run.longestFiveXChainSeconds = stint
		end
	else
		run.fiveXStintStart = -1
	end

	-- Current segment index
	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	RunCore.ensureSegmentsAhead(run, segIndex, MobilePerf.STREAM_LOOKAHEAD_SEGMENTS)

	-- Check if inside a thermal updraft (BRIEF §6.4b, #48)
	local inUpdraft = false
	for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
		local seg = run.segments[checkIdx]
		if seg ~= nil then
			for _, u in seg.updrafts do
				local dx = run.pos[1] - u.position[1]
				local dz = run.pos[3] - u.position[3]
				local horizDist = math.sqrt(dx * dx + dz * dz)
				if
					horizDist <= (u.radius + f.ROCKET_RADIUS)
					and run.pos[2] >= (u.position[2] - u.height * 0.5)
					and run.pos[2] <= (u.position[2] + u.height * 0.5)
				then
					inUpdraft = true
					run.updraftBoostRemaining = math.max(run.updraftBoostRemaining, 0.55)
					if not run.usedUpdrafts[u.id] then
						run.usedUpdrafts[u.id] = true
						run.updraftsUsed += 1
						run.stepEvents.updraftEntered = true
					end
					break
				end
			end
		end
		if inUpdraft then
			break
		end
	end

	run.inUpdraft = inUpdraft
	-- FP5 item 104: Thermal Surge ribbons burn for 3s from an Updraft ride.
	if inUpdraft and stats.behaviors.engine_thermal_surge then
		run.thermalSurgeRemaining = balance.BUILD.THERMAL_SURGE_RIBBON_SECONDS
	end
	-- FP5 item 31: Updraft Slingshot on a THROTTLE-held vent exit.
	if FlightMechanics.slingshotEligible(run.wasInUpdraft, inUpdraft, throttle, run.vel[2]) then
		run.slingshotRemaining = balance.FLIGHT_MECHANICS.UPDRAFT_SLINGSHOT_SECONDS
		run.stepEvents.updraftSlingshot = true
	end
	run.wasInUpdraft = inUpdraft
	-- FP5 item 26: capacitor. Feathered releases regen immediately with
	-- zero lockout; only a drain to 0% overheats and suppresses braking.
	local capState, capEffective, justOverheated, feathered = FlightMechanics.stepCapacitor({
		charge = run.airBrakeCharge,
		overheatedRemaining = run.airBrakeOverheatedRemaining,
		wasHeld = run.airBrakeWasHeld,
	}, airBrake, safeDt, stats.airBrakeRegenMult)
	run.airBrakeCharge = capState.charge
	run.airBrakeOverheatedRemaining = capState.overheatedRemaining
	run.airBrakeWasHeld = capState.wasHeld
	-- FP5 item 326: authoritative capacitor telemetry. The client sends
	-- only the held boolean; charge, recharge rate and overheatUntil are
	-- computed and stored solely on this server state.
	run.airBrakeRechargeRate = balance.FLIGHT_MECHANICS.AIR_BRAKE_REGEN_PER_SEC
		* math.max(0, stats.airBrakeRegenMult or 1)
	run.airBrakeOverheatUntil = if run.airBrakeOverheatedRemaining > 0
		then run.elapsed + run.airBrakeOverheatedRemaining
		else 0
	if justOverheated == true then
		run.overheatCount += 1
	end
	if capEffective == true then
		run.airBrakeUsageSeconds += safeDt
	end
	if feathered == true then
		run.stepEvents.airBrakeFeathered = true
	end
	local effectiveBrake = capEffective
	-- FP5 item 44: 0.15s air-brake deploy bite.
	run.airBrakeDeploy01 =
		FlightMechanics.stepBrakeDeploy(run.airBrakeDeploy01, effectiveBrake, safeDt)
	-- Decay ricochet velocity kick (#15, #47) and updraft boost (#48)
	local kickDecay = math.exp(-safeDt * 6.5)
	run.ricochetVelOffset[1] *= kickDecay
	run.ricochetVelOffset[2] *= kickDecay
	run.ricochetVelOffset[3] *= kickDecay
	if run.updraftBoostRemaining > 0 then
		run.updraftBoostRemaining = math.max(0, run.updraftBoostRemaining - safeDt)
	end
	if not inUpdraft and run.thermalSurgeRemaining > 0 then
		run.thermalSurgeRemaining = math.max(0, run.thermalSurgeRemaining - safeDt)
	end
	if run.launchBoostRemaining > 0 then
		run.launchBoostRemaining = math.max(0, run.launchBoostRemaining - safeDt)
	end
	if run.slingshotRemaining > 0 then
		run.slingshotRemaining = math.max(0, run.slingshotRemaining - safeDt)
	end

	local glidingEmpty = run.fuel == 0
	local bankingActive = run.bankingUntil > run.elapsed
	local bankingMult = FlightMechanics.bankingSteerMult(
		bankingActive,
		stats.behaviors.guidance_vectored == true,
		stats.specializationId == "pinball"
	)
	local pitchRate = (f.BASE_PITCH_RATE + (stats.turnRate - f.BASE_TURN_RATE) * 0.5) * bankingMult
	local pitchIntentVy = steerY * pitchRate + f.GRAVITY_DRAG_Y
	if 0.05 > math.abs(rawSteerY) and not glidingEmpty then
		local desiredSink = f.GRAVITY_DRAG_Y * 0.35
		pitchIntentVy = run.vel[2]
			+ (desiredSink - run.vel[2]) * math.min(1, safeDt * f.AUTO_LEVEL_RATE)
	elseif glidingEmpty then
		pitchIntentVy = FlightMechanics.glidePitchAssistVy(steerY, pitchRate)
	end
	pitchIntentVy = FlightMechanics.launchPitchAssistVy(run.elapsed, run.pos[2], pitchIntentVy)
	run.diveMomentumActive = FlightMechanics.diveMomentumBonus(pitchIntentVy) > 0
	run.groundEffectTimer, run.groundEffectActive =
		FlightMechanics.stepGroundEffect(run.groundEffectTimer, run.pos[2], pitchIntentVy, safeDt)
	-- Target forward speed (FP5 items 29/31/39/43/44 layered on the
	-- throttle burst, air-brake bite and fuel-empty glide).
	local targetSpeed = stats.cruiseSpeed * smoothedThrottle
	if glidingEmpty then
		targetSpeed = stats.cruiseSpeed * 0.62
	else
		if stats.behaviors.engine_afterburner and smoothedThrottle > 1.1 then
			targetSpeed *= 1.12
		end
		if
			(inUpdraft or run.updraftBoostRemaining > 0) and stats.behaviors.engine_thermal_surge
		then
			targetSpeed *= 1.08
		end
		if run.airBrakeDeploy01 > 0 then
			targetSpeed *= 1 + (stats.airBrakeStrength - 1) * run.airBrakeDeploy01
		end
		if run.launchBoostRemaining > 0 then
			targetSpeed *= balance.FLIGHT_MECHANICS.LAUNCH_BOOST_SPEED_MULT
		end
		if run.slingshotRemaining > 0 then
			targetSpeed *= balance.FLIGHT_MECHANICS.UPDRAFT_SLINGSHOT_SPEED_MULT
		end
		targetSpeed += FlightMechanics.diveMomentumBonus(pitchIntentVy)
	end

	local blendRate = if effectiveBrake then 10.5 else 6.0
	local blend = math.min(1, safeDt * blendRate * stats.throttleResponse)
	run.speed = run.speed + (targetSpeed - run.speed) * blend
	-- FP5 item 327: server minimum-speed floor (see SecurityGuards).
	run.speed =
		SecurityGuards.enforceSpeedFloor(run.speed, stats.cruiseSpeed, stats.airBrakeStrength)
	run.airBrakeActive = effectiveBrake and not glidingEmpty
	run.stallBuffetActive = FlightMechanics.stallBuffetActive(
		run.speed,
		FlightMechanics.brakeFloorSpeed(stats.cruiseSpeed, stats.airBrakeStrength)
	)

	-- Core Lock precision assist when air-braking (v2.3 Row 173/232)
	run.coreLockTargetPos = nil
	local coreLockNudgeX = 0
	local coreLockNudgeY = 0
	if run.airBrakeActive and stats.behaviors.guidance_core_lock then
		local corePos = RunCore.findNearestCoreAhead(run)
		if corePos ~= nil then
			run.coreLockTargetPos = corePos
			local dx = corePos[1] - run.pos[1]
			local dy = corePos[2] - run.pos[2]
			coreLockNudgeX = math.clamp(dx * 0.65, -12, 12)
			coreLockNudgeY = math.clamp(dy * 0.65, -10, 10)
		end
	end

	local turnRateEff = stats.turnRate * bankingMult
	local vx = steerX * turnRateEff
		+ FlightMechanics.strafeTrimVelocity(rawSteerX, FlightMechanics.isBanked(rawSteerX))
		+ coreLockNudgeX
		+ run.ricochetVelOffset[1]
	local targetVy = pitchIntentVy + coreLockNudgeY
	if inUpdraft or run.updraftBoostRemaining > 0 then
		local lift = (if inUpdraft then f.UPDRAFT_LIFT_PER_SEC else (f.UPDRAFT_LIFT_PER_SEC * 0.55))
			* (stats.updraftLiftMult or 1.0)
			-- FP5 item 241: Low-Gravity Updrafts event (1.0 while off).
			* LiveEvents.updraftLiftMultForDate(nil)
		if stats.behaviors.engine_thermal_surge then
			lift *= 1.2
		end
		targetVy += lift
	end
	local vy = FlightMechanics.clampPitchVelocity(targetVy, run.speed) + run.ricochetVelOffset[2]
	local vz = -run.speed + run.ricochetVelOffset[3]

	local p0 = { run.pos[1], run.pos[2], run.pos[3] }
	local prevDistance = run.distance
	run.vel = { vx, vy, vz }
	run.pos[1] += vx * safeDt
	run.pos[2] += vy * safeDt
	run.pos[3] += vz * safeDt
	run.distance = math.max(run.distance, -run.pos[3])
	-- FP4 row 50: attribute this step's travel to the band it was flown in
	-- so the Distance Bonus stream scales visibly with depth.
	local flownDelta = run.distance - prevDistance
	if flownDelta > 0 then
		local flownBandId = balance.getDistanceBand(prevDistance).id
		run.distanceByBand[flownBandId] = (run.distanceByBand[flownBandId] or 0) + flownDelta
	end
	-- FP5 item 240: per-theme distance (Personal Records) and the
	-- fastest 1,000m split stamp (elapsed at the first 1,000m crossing).
	local flownThemeId = CanyonGenerator.getThemeForSegment(segIndex)
	run.distanceByTheme[flownThemeId] = (run.distanceByTheme[flownThemeId] or 0) + flownDelta
	if run.split1000Elapsed == 0 and run.distance >= 1000 then
		run.split1000Elapsed = run.elapsed
	end

	-- FP5 item 105: Ablative Plating recharges once per 1,000m travelled
	-- (with a recharge chime event), so deep survival stays rewarding.
	if stats.behaviors.hull_ablative then
		while run.distance >= run.nextAblativeRechargeAt do
			run.nextAblativeRechargeAt += balance.BUILD.ABLATIVE_RECHARGE_METERS
			if not run.ablativeAvailable then
				run.ablativeAvailable = true
				run.ablativeRecharges += 1
				run.stepEvents.ablativeRecharged = true
			end
		end
	end

	-- Soft-deflecting canyon walls & ceiling with bounce impulse (#47)
	if run.pos[1] < -f.CANYON_HALF_WIDTH then
		run.pos[1] = -f.CANYON_HALF_WIDTH + 0.5
		run.ricochetVelOffset[1] = f.WALL_BOUNCE_IMPULSE
		run.vel[1] = math.abs(run.vel[1]) * 0.5 + f.WALL_BOUNCE_IMPULSE * 0.5
		local kickX, kickZ = FlightMechanics.wallKickVelocity(run.vel[1], run.vel[3], run.pos[1])
		-- Persist the 8-degree nudge into the decaying ricochet offset so
		-- next step's rebuilt velocity actually carries the kick.
		run.ricochetVelOffset[1] += kickX - run.vel[1]
		run.ricochetVelOffset[3] += kickZ - run.vel[3]
		run.vel[1] = kickX
		run.vel[3] = kickZ
		run.stepEvents.wallBounce = {
			pos = { run.pos[1], run.pos[2], run.pos[3] },
			normal = { 1, 0, 0 },
			kickDeg = balance.FLIGHT_MECHANICS.WALL_KICK_DEG,
		}
	elseif run.pos[1] > f.CANYON_HALF_WIDTH then
		run.pos[1] = f.CANYON_HALF_WIDTH - 0.5
		run.ricochetVelOffset[1] = -f.WALL_BOUNCE_IMPULSE
		run.vel[1] = -math.abs(run.vel[1]) * 0.5 - f.WALL_BOUNCE_IMPULSE * 0.5
		local kickX2, kickZ2 = FlightMechanics.wallKickVelocity(run.vel[1], run.vel[3], run.pos[1])
		run.ricochetVelOffset[1] += kickX2 - run.vel[1]
		run.ricochetVelOffset[3] += kickZ2 - run.vel[3]
		run.vel[1] = kickX2
		run.vel[3] = kickZ2
		run.stepEvents.wallBounce = {
			pos = { run.pos[1], run.pos[2], run.pos[3] },
			normal = { -1, 0, 0 },
			kickDeg = balance.FLIGHT_MECHANICS.WALL_KICK_DEG,
		}
	end
	if run.pos[2] > f.CANYON_CEILING_Y then
		run.pos[2] = f.CANYON_CEILING_Y - 0.5
		run.ricochetVelOffset[2] = -f.WALL_BOUNCE_IMPULSE * 0.7
		run.vel[2] = -math.abs(run.vel[2]) * 0.4
		run.stepEvents.wallBounce = {
			pos = { run.pos[1], run.pos[2], run.pos[3] },
			normal = { 0, -1, 0 },
		}
	end

	local p1 = { run.pos[1], run.pos[2], run.pos[3] }

	-- Server-authoritative swept spherecast against structure parts (#11, #12, #15, #17, #20)
	-- FP4 row 245: tier-aware body samples (center + nose + wingtips) swept
	-- together so the collision volume matches the visible rocket exactly.
	local bodySamples = FlightFeel.bodySamples(run.morph)
	local sweptHits: {
		{
			segmentIndex: number,
			partId: string,
			t: number,
			hitPos: { number },
			normal: { number },
			partSpec: DamageModel.FieldPartSpec,
		}
	} =
		{}
	for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
		local runtime = run.runtimes[checkIdx]
		if runtime ~= nil then
			for _, partId in runtime.partOrder do
				local partState = runtime.parts[partId]
				if partState ~= nil and not partState.broken then
					local invulnKey = string.format("%d:%s", checkIdx, partId)
					if
						run.elapsed >= (run.panelInvulnUntil[invulnKey] or 0)
						and not RunCore.isInvulnerable(run)
					then
						local hit, t, hitPos, normal = HitDetection.sweepBodySamples(
							p0,
							p1,
							bodySamples,
							partState.spec.position,
							partState.spec.size
						)
						if hit then
							table.insert(sweptHits, {
								segmentIndex = checkIdx,
								partId = partId,
								t = t,
								hitPos = hitPos,
								normal = normal,
								partSpec = partState.spec,
							})
						end
					end
				end
			end
		end
	end

	if #sweptHits > 1 then
		table.sort(sweptHits, function(a, b)
			return a.t < b.t
		end)
	end

	local resolvedCount = 0
	for _, h in sweptHits do
		if run.ended or resolvedCount >= 3 then
			break
		end
		local invulnKey = string.format("%d:%s", h.segmentIndex, h.partId)
		local stepVel = { p1[1] - p0[1], p1[2] - p0[2], p1[3] - p0[3] }
		local stepRoofSkip = HitDetection.isRoofSkip(stepVel, h.normal, h.partSpec.kind)
		local outcome = RunCore.reportImpact(run, h.segmentIndex, h.partId, nil, h.normal)
		if outcome ~= nil then
			resolvedCount += 1
			run.panelInvulnUntil[invulnKey] = run.elapsed + f.PANEL_INVULN_SECONDS

			local isRooftopScrape = h.normal[2] > 0.55
			if isRooftopScrape then
				-- Rooftop scrape deals normal impact damage and glides above the roof (#17)
				local roofTop = h.partSpec.position[2]
					+ h.partSpec.size[2] * 0.5
					+ f.ROCKET_RADIUS
					+ 0.35
				if run.pos[2] < roofTop then
					run.pos[2] = roofTop
				end
				local skipLift = if stepRoofSkip
					then balance.FLIGHT_MECHANICS.ROOF_SKIP_BOUNCE_VY
					else 12
				run.ricochetVelOffset[2] = math.max(run.ricochetVelOffset[2], skipLift)
				run.rooftopGraceUntil = run.elapsed + f.ROOFTOP_GRACE_SECONDS
			end

			local isRicochet = (outcome.reaction == "deflect" or outcome.reaction == "crack")
				and (outcome.materialId == "stone" or outcome.materialId == "steel")
			if isRicochet then
				-- Visible ricochet deflection kick on shallow stone/steel graze (#15)
				local nx, ny = h.normal[1], h.normal[2]
				if math.abs(nx) < 0.15 and math.abs(ny) < 0.15 then
					nx = if run.pos[1] >= h.partSpec.position[1] then 0.85 else -0.85
					ny = 0.35
				end
				run.ricochetVelOffset[1] += nx * 36
				run.ricochetVelOffset[2] += ny * 24
			end

			local rubbleGain = math.floor(
				outcome.effectiveScoreDamage
						* RunCore.getBandDamageRate(balance.getDistanceBand(run.distance).id)
					+ 0.5
			)
			table.insert(run.stepEvents.impacts, {
				segmentIndex = h.segmentIndex,
				partId = h.partId,
				hitPos = h.hitPos,
				normal = h.normal,
				outcome = outcome,
				isRicochet = isRicochet,
				isRooftopScrape = isRooftopScrape,
				rubbleGain = rubbleGain,
				usedAirBrakePrecision = outcome.usedAirBrakePrecision,
				bankMultiplier = outcome.bankMultiplier,
				bankText = outcome.bankText,
				ricochetAngleClass = outcome.ricochetAngleClass,
				isRoofSkip = stepRoofSkip,
				usedCorePierce = outcome.usedCorePierce,
			})
		end
	end

	-- FP5 item 28: Near-Miss / Close Shave. Skimming a stone/steel tower
	-- within 4 studs without hitting it pays capacitor charge and
	-- refreshes the chain timer by 0.5s (once per part per run).
	if run.speed >= 40 and not run.ended then
		for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
			local runtime = run.runtimes[checkIdx]
			if runtime ~= nil and run.stepEvents.nearMiss == nil then
				for _, partId in runtime.partOrder do
					local ps = runtime.parts[partId]
					if ps ~= nil and not ps.broken and run.stepEvents.nearMiss == nil then
						local key = string.format("%d:%s", checkIdx, partId)
						local gap = FlightMechanics.surfaceGapStuds(
							p1,
							ps.spec.position,
							ps.spec.size,
							f.ROCKET_RADIUS
						)
						if
							FlightMechanics.isNearMiss(
								gap,
								ps.spec.materialId,
								run.nearMissAwarded[key]
							)
						then
							run.nearMissAwarded[key] = true
							run.nearMisses += 1
							run.airBrakeCharge = math.min(
								balance.FLIGHT_MECHANICS.AIR_BRAKE_CAPACITOR_SECONDS,
								run.airBrakeCharge
									+ balance.FLIGHT_MECHANICS.NEAR_MISS_CHARGE_SECONDS
							)
							if run.chainHits > 0 then
								run.lastHitTime = math.min(
									run.elapsed,
									run.lastHitTime
										+ balance.FLIGHT_MECHANICS.NEAR_MISS_CHAIN_REFRESH_SECONDS
								)
							end
							run.stepEvents.nearMiss = {
								segmentIndex = checkIdx,
								partId = partId,
								pos = { p1[1], p1[2], p1[3] },
								chargeBonus = balance.FLIGHT_MECHANICS.NEAR_MISS_CHARGE_SECONDS,
							}
						end
					end
				end
			end
		end
	end

	-- FP5 item 278: Doppler whoosh-by. Skimming close past a tall Downtown
	-- tower or an overhead skybridge at 120+ m/s fires one whoosh per part.
	if
		run.speed >= AudioDesign.DOPPLER_MIN_SPEED
		and not run.ended
		and run.stepEvents.dopplerWhoosh == nil
	then
		if run.dopplerAwarded == nil then
			run.dopplerAwarded = {}
		end
		for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
			local runtime = run.runtimes[checkIdx]
			if runtime ~= nil and run.stepEvents.dopplerWhoosh == nil then
				local themeId = CanyonGenerator.getThemeForSegment(checkIdx)
				for _, partId in runtime.partOrder do
					local ps = runtime.parts[partId]
					if ps ~= nil and not ps.broken and run.stepEvents.dopplerWhoosh == nil then
						local key = string.format("%d:%s", checkIdx, partId)
						if run.dopplerAwarded[key] ~= true then
							local gap = FlightMechanics.surfaceGapStuds(
								p1,
								ps.spec.position,
								ps.spec.size,
								f.ROCKET_RADIUS
							)
							local variant = ps.spec.variant or ""
							local isBridge = variant == "skybridge"
								or variant == "twin_skybridge"
								or variant == "updraft_skybridge"
								or string.find(ps.spec.id, "skybridge", 1, true) ~= nil
							local isTallDowntown = themeId == "downtown"
								and ps.spec.size[2] >= balance.AUDIO.DOPPLER_TALL_MIN_HEIGHT
							if
								AudioDesign.dopplerEligible(
									run.speed,
									gap,
									isTallDowntown == true,
									isBridge
								)
							then
								run.dopplerAwarded[key] = true
								run.stepEvents.dopplerWhoosh = {
									segmentIndex = checkIdx,
									partId = partId,
									pos = { p1[1], p1[2], p1[3] },
									speed = run.speed,
									gapStuds = gap,
								}
							end
						end
					end
				end
			end
		end
	end

	-- Fuel burn + 15% sputter flag (BRIEF §6.6, #50)
	local burn = RunCore.computeFuelBurnPerSec(
		stats,
		smoothedThrottle,
		effectiveBrake,
		inUpdraft,
		pitchIntentVy,
		run.groundEffectActive,
		run.distance
	) * safeDt
	-- FP5 item 39: the launch surge itself costs zero fuel.
	if run.launchBoostRemaining > 0 then
		burn = 0
	end
	run.fuel = math.max(0, run.fuel - burn)
	run.sputterActive = (run.fuel / math.max(1, run.maxFuel)) <= f.SPUTTER_FUEL_RATIO

	-- FP5 item 106: Nano-Hull Patch regen capped at +0.5% of max hull/sec,
	-- flowing ONLY above 90 m/s (never Air-Braking or gliding on empty).
	if
		stats.hullRegenPerSec > 0
		and run.integrity > 0
		and run.speed > balance.BUILD.NANO_REGEN_MIN_SPEED
		and not run.airBrakeActive
		and run.fuel > 0
	then
		local regenRate = math.min(
			stats.hullRegenPerSec,
			stats.hullRegenCapPerSec or (run.maxIntegrity * balance.BUILD.NANO_REGEN_MAX_FRACTION)
		)
		run.integrity = math.min(run.maxIntegrity, run.integrity + regenRate * safeDt)
	end

	-- Auto-collect nearby pickups via swept capsule distance (#16 forgiving magnet)
	for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
		local seg = run.segments[checkIdx]
		if seg ~= nil then
			for _, slot in seg.pickups do
				if slot.kind ~= "empty" and not run.collectedPickups[slot.id] then
					local d = distPointToSegment(p0, p1, slot.position)
					-- Generous +20% pickup collection sphere margin for responsive high-speed fly-bys (v2.3 Row 225)
					if d <= PickupJuice.pickupCatchRadius(stats.magnetRadius) then -- FP4 row 304: +20% margin
						run.lastPickupClutchSave = false
						run.lastPickupReignition = false
						local collected, kind, applied =
							RunCore.collectPickup(run, slot.id, checkIdx)
						if collected then
							table.insert(run.stepEvents.pickups, {
								id = slot.id,
								segmentIndex = checkIdx,
								kind = kind :: CanyonGenerator.PickupKind,
								applied = applied,
								pos = slot.position,
								clutchSave = run.lastPickupClutchSave,
								reignition = run.lastPickupReignition,
							})
						end
					end
				end
			end
		end
	end

	-- FP4 row 302: fly through a high Sky Bonus Ring to bank its Rubble.
	for checkIdx = math.max(1, segIndex - 1), segIndex + 1 do
		local seg = run.segments[checkIdx]
		if seg ~= nil and seg.skyBonusRing ~= nil and not run.collectedSkyRings[checkIdx] then
			local ring = seg.skyBonusRing :: PickupJuice.SkyRingSpec
			local dRing = distPointToSegment(p0, p1, ring.position)
			if dRing <= ring.radius * 0.6 then -- threaded through the hole, not just near it
				run.collectedSkyRings[checkIdx] = true
				run.skyBonusesCollected += 1
				local skyRubble = math.floor(ring.rubble * (stats.skyBonusMult or 1.0) + 0.5)
				run.bankedScorePickups += skyRubble
				run.stepEvents.skyBonus = {
					segmentIndex = checkIdx,
					pos = { ring.position[1], ring.position[2], ring.position[3] },
					rubble = skyRubble,
				}
			end
		end
	end

	-- Recover grace glide if player grabbed fuel mid-glide (#50)
	if run.fuel > 0 then
		run.fuelGraceRemaining = f.FUEL_GRACE_GLIDE_SECONDS
	end

	-- Check the exact 3 run-end conditions (BRIEF §4A.5, §6.6, #50)
	if run.pos[2] <= f.GROUND_LETHAL_Y and run.elapsed > run.rooftopGraceUntil then
		run.pos[2] = f.GROUND_LETHAL_Y
		RunCore.endRun(run, "ground")
		return false
	end
	if run.fuel <= 0 then
		run.fuelGraceRemaining -= safeDt
		if run.fuelGraceRemaining <= 0 then
			RunCore.endRun(run, "fuel")
			return false
		end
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

	run.lastPickupClutchSave = false
	run.lastPickupReignition = false
	local applied = 0
	if foundSlot.kind == "fuel" then
		run.fuelCellsGrabbed += 1
		local fuelBefore = run.fuel
		applied = foundSlot.value * run.stats.cellPotencyMult
		run.fuel = math.min(run.maxFuel, run.fuel + applied)
		-- FP5 items 48/49: reignition cancels the engine-out glide with
		-- a +15 m/s kick; a sub-5% grab is a CLUTCH SAVE! with a tiny
		-- Rubble bonus banked into the run payout.
		run.lastPickupReignition = FlightMechanics.isReignition(fuelBefore)
		run.lastPickupClutchSave = FlightMechanics.isClutchSave(fuelBefore, run.maxFuel)
		if run.lastPickupReignition == true then
			run.reignitions += 1
			run.fuelGraceRemaining = balance.FLIGHT.FUEL_GRACE_GLIDE_SECONDS
			run.speed += balance.FLIGHT_MECHANICS.REIGNITION_KICK_SPEED
			run.ricochetVelOffset[3] -= balance.FLIGHT_MECHANICS.REIGNITION_KICK_SPEED
		end
		if run.lastPickupClutchSave == true then
			run.clutchSaves += 1
			run.bankedScorePickups += balance.FLIGHT_MECHANICS.CLUTCH_SAVE_RUBBLE
		end
	elseif foundSlot.kind == "shield" then
		run.shieldCellsGrabbed += 1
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
	-- FP5 item 329: reject out-of-range segment IDs against the
	-- deterministic segment window (despawned/future segments included).
	local curSeg329 = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local rangeOk329, _rangeReason329 = SecurityGuards.validateImpactClaim(
		segmentIndex,
		partId,
		curSeg329,
		run.highestSegmentGenerated
	)
	if not rangeOk329 then
		run.rejectedImpactClaims += 1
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
	-- FP5 item 205: the post-Continue bubble absorbs every impact.
	if RunCore.isInvulnerable(run) then
		return nil
	end
	-- FP5 item 329: duplicate panel claims inside the per-panel invuln
	-- window reject (the step path pre-checks the same window).
	local dupKey329 = string.format("%d:%s", segmentIndex, partId)
	if run.elapsed < (run.panelInvulnUntil[dupKey329] or 0) then
		run.rejectedImpactClaims += 1
		return nil
	end
	-- FP5 item 329: impossible hit rates (>25 panels/sec) reject.
	if run.elapsed - run.impactClaimWindowStart >= 1 then
		run.impactClaimWindowStart = run.elapsed
		run.impactClaimWindowCount = 0
	end
	run.impactClaimWindowCount += 1
	if run.impactClaimWindowCount > balance.SECURITY.IMPACT_MAX_PER_SEC then
		run.rejectedImpactClaims += 1
		return nil
	end
	run.panelInvulnUntil[dupKey329] = run.elapsed + balance.FLIGHT.PANEL_INVULN_SECONDS

	-- Server computes honest max impulse from rocket massClass and authoritative speed
	local serverImpulse = run.stats.massClass * math.max(15, run.speed) * 0.52
	local maxAllowed = serverImpulse * 1.15
	local rawImpulse = if claimedImpulse ~= nil
		then math.min(sanitizeFinite(claimedImpulse, serverImpulse), maxAllowed)
		else serverImpulse

	-- Evaluate impact first; only refresh Destruction Chain on actual damage (v2.3 Row 14/228)
	-- FP5 item 330: chain continuation requires a live server timestamp.
	local nextChainHits = if SecurityGuards.chainAlive(
			run.elapsed,
			run.lastHitTime,
			balance.DESTRUCTION_CHAIN.WINDOW_SECONDS
		)
		then run.chainHits + 1
		else 1
	local projectedChainMult = RunCore.computeChainMultiplier(nextChainHits, run.specializationId)

	local isRicochetHit = run.ricochetCount > 0
	local impactNormal = hitNormal or { 0, 0, 1 }
	local angleClass = HitDetection.classifyImpactAngle(
		HitDetection.impactAngleFromSurfaceDeg(run.vel, impactNormal)
	)
	local outcome = DamageModel.applyImpact(
		runtime,
		partId,
		rawImpulse,
		run.stats,
		maxAllowed,
		projectedChainMult,
		run.ablativeAvailable,
		isRicochetHit,
		run.distance,
		angleClass,
		run.speed,
		run.elapsed
	)

	if outcome.appliedDamage > 0 then
		run.chainHits = nextChainHits
		run.lastHitTime = run.elapsed
		run.chainMultiplier = projectedChainMult
		if run.chainMultiplier > run.maxChainMultiplier then
			run.maxChainMultiplier = run.chainMultiplier
		end
		-- FP5 item 27: +15% Precision Multiplier during active Air-Brake
		-- on core/weak-point hits (Core Lock keeps its snap flag without
		-- stacking a second copy of the same bonus).
		local isPrecisionHit = outcome.isCorePart == true
			or outcome.isWeakPoint == true
			or outcome.destroyedCore == true
		local precisionMult =
			FlightMechanics.airBrakePrecisionMult(run.airBrakeActive, isPrecisionHit)
		if precisionMult > 1 then
			outcome.effectiveScoreDamage *= precisionMult
			outcome.usedAirBrakePrecision = true
		end
		if
			run.airBrakeActive
			and run.stats.behaviors.guidance_core_lock
			and (partState.spec.isCore or partState.spec.kind == "core")
		then
			outcome.usedCoreLock = true
		end
	end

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
		outcome.usedShockwave = true -- FP4 row 236: expanding pulse ring
	end
	-- FP5 item 107: Shockwave recharges every 10th hit at 5x Chain, so
	-- aggressive Chain play keeps firing pulse waves all run long.
	if
		run.stats.behaviors.warhead_shockwave
		and run.chainMultiplier >= 5
		and nextChainHits > 0
		and nextChainHits % balance.BUILD.SHOCKWAVE_RECHARGE_EVERY_HITS == 0
	then
		run.shockwaveAvailable = true
		run.shockwavesRecharged += 1
		outcome.shockwaveRecharged = true
	end
	-- FP5 item 102: Juggernaut synergy - shattering stone restores +5%
	-- of the Air-Brake capacitor in the moment.
	if run.stats.synergies ~= nil and run.stats.synergies.juggernaut_synergy == true then
		local shatteredStone = false
		for _, brokenId in outcome.newlyBrokenIds do
			local bp = runtime.parts[brokenId]
			if bp ~= nil and bp.spec.materialId == "stone" then
				shatteredStone = true
				break
			end
		end
		if shatteredStone then
			run.airBrakeCharge = math.min(
				balance.FLIGHT_MECHANICS.AIR_BRAKE_CAPACITOR_SECONDS,
				run.airBrakeCharge
					+ balance.FLIGHT_MECHANICS.AIR_BRAKE_CAPACITOR_SECONDS
						* balance.BUILD.JUGGERNAUT_SYNERGY_CAPACITOR_FRACTION
			)
			run.juggernautSynergyRestores += 1
			outcome.usedJuggernautSynergy = true
		end
	end

	outcome.ricochetAngleClass = angleClass
	-- FP5 items 33/34: Banking Window opens on any stone/steel ricochet;
	-- consecutive ricochets escalate DOUBLE BANK! / TRIPLE BANK! rewards.
	local isRicochetOutcome = (outcome.reaction == "deflect" or outcome.reaction == "crack")
		and (outcome.materialId == "stone" or outcome.materialId == "steel")
	if isRicochetOutcome then
		run.ricochetsPerformed += 1
		local bounceIndex = run.ricochetCount + 1
		local bankMult, bankText = FlightMechanics.bankReward(bounceIndex)
		if bankMult > 1 and run.stats.ricochetMaxBounces >= bounceIndex then
			outcome.effectiveScoreDamage *= bankMult
			outcome.bankMultiplier = bankMult
			outcome.bankText = bankText
			if bounceIndex >= 3 then
				run.tripleBanks += 1
			else
				run.doubleBanks += 1
			end
		end
		run.bankingUntil = run.elapsed
			+ FlightMechanics.bankingDuration(
				run.stats.behaviors.guidance_vectored == true,
				run.stats.specializationId == "pinball"
			)
	end

	-- FP5 item 279: surface the authoritative impulse for the sub-bass layer.
	outcome.impulse = rawImpulse
	run.damageDealt += outcome.effectiveScoreDamage
	local impactBandId = balance.getDistanceBand(run.distance).id
	run.damageDealtByBand[impactBandId] = (run.damageDealtByBand[impactBandId] or 0)
		+ outcome.effectiveScoreDamage
	run.integrity = math.max(0, run.integrity - outcome.hullCost)
	run.rooftopGraceUntil = run.elapsed + balance.FLIGHT.ROOFTOP_GRACE_SECONDS

	-- Track material & special prop counts for Demolition Contracts
	for _, brokenId in outcome.newlyBrokenIds do
		run.partsBroken += 1
		local bp = runtime.parts[brokenId]
		if bp ~= nil then
			if bp.spec.variant == "water_tower" then
				run.waterTowersDestroyed += 1
			end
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

	local coresCount = outcome.coresBrokenCount or (if outcome.destroyedCore then 1 else 0)
	local explosivesCount = outcome.explosivesBrokenCount
		or (if outcome.detonatedExplosive then 1 else 0)
	local tankersCount = outcome.tankersBrokenCount or (if outcome.destroyedTanker then 1 else 0)
	local depotsCount = outcome.depotsBrokenCount or (if outcome.destroyedDepot then 1 else 0)

	if coresCount > 0 then
		run.coresDestroyed += coresCount
	end
	if explosivesCount > 0 then
		run.explosivesDetonated += explosivesCount
	end

	local band = balance.getDistanceBand(run.distance)
	if tankersCount > 0 then
		run.tankersDestroyed += tankersCount
		run.tankerDropsCollected += tankersCount
		local fuelGain = balance.PICKUPS.TANKER_FUEL_BASE_RESTORE
			* band.scarcityMult
			* run.stats.cellPotencyMult
			* tankersCount
		run.fuel = math.min(run.maxFuel, run.fuel + fuelGain)
	end
	if depotsCount > 0 then
		run.depotsDestroyed += depotsCount
		local shieldGain = balance.PICKUPS.DEPOT_SHIELD_BASE_RESTORE
			* band.scarcityMult
			* run.stats.shieldPotencyMult
			* depotsCount
		run.integrity = math.min(run.maxIntegrity, run.integrity + shieldGain)
	end

	-- FP5 Section 3 tallies: domino slams, keystone collapses, the
	-- Structure Cleared! bonus bank, and IGNITION burn starts.
	if outcome.usedDomino == true then
		run.dominoes += 1
	end
	if outcome.usedKeystoneCollapse == true then
		run.keystoneCollapses += 1
	end
	local clearedBonus = outcome.structureClearedBonusRubble or 0
	if clearedBonus > 0 then
		run.bankedScorePickups += clearedBonus
		run.structuresCleared += math.max(1, outcome.structureClearedCount or 1)
	end
	local ignitedWoodBroke = false
	if outcome.usedIgnition == true then
		for _, brokenId in outcome.newlyBrokenIds do
			if brokenId == partId then
				ignitedWoodBroke = true
			end
		end
	end
	local ignitedKind = partState.spec.kind
	local structuralKind = ignitedKind == "wall"
		or ignitedKind == "support"
		or ignitedKind == "roof"
	if ignitedWoodBroke and structuralKind and #run.burns == 0 then
		table.insert(run.burns, {
			partId = partId,
			segmentIndex = segmentIndex,
			pos = {
				partState.spec.position[1],
				partState.spec.position[2],
				partState.spec.position[3],
			},
			expiresAt = run.elapsed + balance.DESTRUCT.IGNITION_DURATION_SECONDS,
			lastTickAt = run.elapsed,
		})
	end

	local structPayout =
		math.floor(outcome.effectiveScoreDamage * RunCore.getBandDamageRate(impactBandId) + 0.5)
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
		and run.isRace ~= true
		and (reason == "fuel" or reason == "integrity")
		and (run.emergencyRefuelsUsed < balance.EMERGENCY_REFUEL.MAX_PER_RUN)
end

-- Guarded 1x/run Emergency Refuel (BRIEF §6.6, §7.9, §8, §9B.6):
-- - Hard-capped at 1x per run.
-- - Strictly disabled on Course of the Day.
-- - Flags run as nonQualifying so it CANNOT set PB or Leaderboard records.
-- FP5 item 205: true while the post-Continue bubble is up.
function RunCore.isInvulnerable(run: RunState): boolean
	return run.elapsed < run.postRefuelInvulnerableUntil
end

function RunCore.tryEmergencyRefuel(run: RunState): (boolean, string)
	if run.isCotD then
		return false, "disabled_on_cotd"
	end
	if run.isRace then
		return false, "race_mode_disabled"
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

	-- FP5 item 205: 1.5s invulnerability bubble from this instant.
	run.postRefuelInvulnerableUntil = run.elapsed + balance.EMERGENCY_REFUEL.INVULNERABILITY_SECONDS
	-- FP5 item 205: clear the 60-stud forward corridor so the resumed
	-- rocket never meets an instant re-crash. Swept parts break with NO
	-- damage/rubble credit (clearance only, never a payout exploit).
	local sweep: { { segmentIndex: number, partId: string } } = {}
	local curSeg205 = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	for checkIdx = math.max(1, curSeg205 - 1), curSeg205 + 2 do
		local runtime205 = run.runtimes[checkIdx]
		if runtime205 ~= nil then
			for _, partId205 in runtime205.partOrder do
				local ps205 = runtime205.parts[partId205]
				if ps205 ~= nil and not ps205.broken then
					local ahead205 = run.pos[3] - ps205.spec.position[3]
					local dx205 = ps205.spec.position[1] - run.pos[1]
					local dy205 = ps205.spec.position[2] - run.pos[2]
					local lateral205 = math.sqrt(dx205 * dx205 + dy205 * dy205)
					local inSweep = ahead205 > 0
						and ahead205 <= balance.EMERGENCY_REFUEL.SWEEP_FORWARD_STUDS
						and lateral205 <= balance.EMERGENCY_REFUEL.SWEEP_CORRIDOR_RADIUS_STUDS
					if inSweep then
						ps205.broken = true
						ps205.health = 0
						ps205.crackState = 3
						runtime205.brokenCount += 1
						table.insert(sweep, { segmentIndex = checkIdx, partId = partId205 })
					end
				end
			end
		end
	end
	run.lastRefuelSweep = sweep
	run.refuelSweepsCleared += #sweep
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
	run.fuelGraceRemaining = balance.FLIGHT.FUEL_GRACE_GLIDE_SECONDS
	run.integrity = math.min(
		run.maxIntegrity,
		run.integrity + run.maxIntegrity * balance.EMERGENCY_REFUEL.HULL_RESTORE_FRACTION
	)
	run.sputterActive = false
	return true, "ok"
end

-- FP4 row 27: damage-to-Rubble conversion rate for a distance band
-- (base rate x band multiplier; deep bands pay more per damage point).
function RunCore.getBandDamageRate(bandId: string): number
	local mult = balance.PAYOUT.BAND_DAMAGE_RATE_MULT[bandId] or 1.0
	return balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE * mult
end

-- FP4 row 27: Rubble value of a run's damage, attributed per band.
-- Unattributed damage (manually constructed run states in tests/tools)
-- converts at the band-1 rate so the locked formula stays exact there.
function RunCore.computeDamageRubble(run: RunState): number
	local attributed = 0
	local total = 0.0
	for bandId, dmg in run.damageDealtByBand do
		attributed += dmg
		total += dmg * RunCore.getBandDamageRate(bandId)
	end
	local unattributed = math.max(0, run.damageDealt - attributed)
	if unattributed > 0 then
		total += unattributed * RunCore.getBandDamageRate("band_1_opener")
	end
	return total
end

-- FP4 row 50: distance-to-Rubble rate for a distance band (base x band mult).
function RunCore.getBandDistanceRate(bandId: string): number
	local mult = balance.PAYOUT.BAND_DISTANCE_RATE_MULT[bandId] or 1.0
	return balance.PAYOUT.DISTANCE_RUBBLE_PER_METER * mult
end

-- FP4 row 50: Rubble value of distance flown, attributed per band.
-- Unattributed distance (manually constructed run states in tests/tools,
-- where only run.distance was set) converts at the band-1 rate so the
-- locked formula stays exact there.
function RunCore.computeDistanceRubble(run: RunState): number
	local attributed = 0
	local total = 0.0
	for bandId, dist in run.distanceByBand do
		attributed += dist
		total += dist * RunCore.getBandDistanceRate(bandId)
	end
	local unattributed = math.max(0, run.distance - attributed)
	if unattributed > 0 then
		total += unattributed * RunCore.getBandDistanceRate("band_1_opener")
	end
	return total
end

-- Locked §6.11 payout formula:
-- Rubble = (damage dealt * config conversion rate) + banked score pickups + (distance * minor config stream)
-- Multiplied by CONDEMN, 2x Rubble Pass/Boost, and Server Frenzy.
-- FP5 item 304: Rubble the first-run floor adds on top of the raw base.
function RunCore.firstRunGuaranteeRubble(run: RunState, rawBaseRubble: number): number
	if run.isFirstRun ~= true then
		return 0
	end
	local base = math.floor(rawBaseRubble + 0.5)
	return math.max(0, balance.FTUE.FIRST_RUN_MIN_RUBBLE - base)
end

function RunCore.computePayout(
	run: RunState,
	condemnMultiplier: number,
	has2xRubble: boolean,
	hasServerFrenzy: boolean,
	hasFriendBonus: boolean?,
	-- FP5 item 347: verified Railside Studio group bonus (optional so
	-- hand-built payout calls in specs keep their exact 5-arg shape).
	hasGroupBonus: boolean?
): (number, number)
	-- FP4 row 38: every multiplier below applies EXACTLY once to this base
	-- (CONDEMN, owned 2x, server Frenzy, friend bonus). Contract rewards are
	-- paid separately at their stored amount and are never frenzy-scaled.
	local baseRubble = RunCore.computeDamageRubble(run)
		+ run.bankedScorePickups
		+ RunCore.computeDistanceRubble(run) -- FP4 row 50: band-attributed distance stream
	-- FP5 item 304: a brand-new pilot who crashes early on Run 1 (even at
	-- 250m) still banks the Upgrade #1 price exactly once in their life.
	baseRubble += RunCore.firstRunGuaranteeRubble(run, baseRubble)
	local mult = math.max(1.0, condemnMultiplier)
	if has2xRubble then
		mult *= 2.0
	end
	if hasServerFrenzy then
		mult *= balance.SERVER_FRENZY.MULTIPLIER
	end
	if hasFriendBonus == true then
		mult *= balance.PAYOUT.FRIEND_BONUS_MULT
	end
	if hasGroupBonus == true then
		mult *= balance.PAYOUT.GROUP_BONUS_MULT
	end
	return math.floor(baseRubble + 0.5), math.floor(baseRubble * mult + 0.5)
end

-- Settles a finished run once (idempotent: replayed settle pays 0).
function RunCore.settleRun(
	run: RunState,
	condemnMultiplier: number,
	has2xRubble: boolean,
	hasServerFrenzy: boolean,
	hasFriendBonus: boolean?,
	hasGroupBonus: boolean?
): RunSummary?
	if not run.ended or run.settled then
		return nil
	end
	run.settled = true
	run.awaitingContinue = false

	local baseRubble, finalRubble = RunCore.computePayout(
		run,
		condemnMultiplier,
		has2xRubble,
		hasServerFrenzy,
		hasFriendBonus,
		hasGroupBonus
	)
	-- FP4 rows 50/51: pre-multiplier ledger components for Run Complete.
	local damageRubble = math.floor(RunCore.computeDamageRubble(run) + 0.5)
	local distanceRubble = math.floor(RunCore.computeDistanceRubble(run) + 0.5)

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
		damageRubble = damageRubble,
		distanceRubble = distanceRubble,
		firstRunGuaranteeRubble = math.max(
			0,
			baseRubble - damageRubble - distanceRubble - run.bankedScorePickups
		),
		usedEmergencyRefuel = run.emergencyRefuelsUsed > 0,
		nonQualifying = run.nonQualifying,
		isCotD = run.isCotD,
		isFirstRun = run.isFirstRun,
		specializationId = run.specializationId,
		isRace = run.isRace,
		nearMisses = run.nearMisses,
		clutchSaves = run.clutchSaves,
		reignitions = run.reignitions,
		doubleBanks = run.doubleBanks,
		tripleBanks = run.tripleBanks,
		dominoes = run.dominoes,
		keystoneCollapses = run.keystoneCollapses,
		structuresCleared = run.structuresCleared,
		burnTicks = run.burnTicks,
		ablativeRecharges = run.ablativeRecharges,
		shockwavesRecharged = run.shockwavesRecharged,
		isTestFlight = run.isTestFlight == true,
		fuelCellsGrabbed = run.fuelCellsGrabbed,
		shieldCellsGrabbed = run.shieldCellsGrabbed,
		skyRingsFlown = run.skyBonusesCollected,
		ricochetsPerformed = run.ricochetsPerformed,
		waterTowersDestroyed = run.waterTowersDestroyed,
		longestFiveXChainSeconds = math.floor(run.longestFiveXChainSeconds * 10 + 0.5) / 10,
		fastest1000mSplitSeconds = if run.split1000Elapsed > 0
			then math.floor(run.split1000Elapsed * 10 + 0.5) / 10
			else 0,
		distanceByTheme = run.distanceByTheme,
		-- FP5 items 326/340/347: settlement telemetry + group-bonus flag.
		airBrakeUsageSeconds = math.floor(run.airBrakeUsageSeconds * 10 + 0.5) / 10,
		overheatCount = run.overheatCount,
		groupBonusActive = hasGroupBonus == true,
	}
end

return RunCore
