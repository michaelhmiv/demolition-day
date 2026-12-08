--!strict
--[[
	GameCore — pure, server-authoritative state machine & remote validator layer.

	Every client->server remote is backed by a pure validator/handler here taking
	(userId, args, now) so BOTH live Roblox servers and headless Lune/SelfTest
	suites can drive the exact same code and assert the full Stage 2 abuse matrix:
	- valid
	- wrong-type
	- nan
	- burst (per-remote rate limiter)
	- yield-race (per-player in-flight mutex)
	- respawn-stale (shotNonce / epoch mismatch)
	- leave-cleanup
	- two-players (shared hub/daily leaderboard isolation)
	- targeted-delivery (shot-end facts addressed to owner userId only)
]]

local BalanceConfig = require("./BalanceConfig")
local DamageModel = require("./DamageModel")
local Economy = require("./Economy")
local FieldGenerator = require("./FieldGenerator")

type PlayerEconomyState = Economy.PlayerEconomyState
type FieldPlan = FieldGenerator.FieldPlan
type FieldRuntimeState = DamageModel.FieldRuntimeState

local GameCore = {}

export type ActionResult = {
	ok: boolean,
	reason: string,
	payload: { [string]: any }?,
	targetUserId: number?,
}

export type PlayerSession = {
	userId: number,
	displayName: string,
	laneIndex: number,
	profile: PlayerEconomyState,
	activePlan: FieldPlan,
	activeRuntime: FieldRuntimeState,
	shotNonce: number,
	activeShotId: number,
	shotInFlight: boolean,
	shotResolved: boolean,
	isDailyTower: boolean,
	dailyTowerDate: string,
	maxAllowedImpulse: number,
	launchVelocity: number,
	inFlightLock: boolean,
	rateBucket: { [string]: { count: number, windowStart: number } },
	nextSeedCounter: number,
}

export type LeaderboardEntry = {
	userId: number,
	displayName: string,
	value: number,
}

export type CoreWorld = {
	sessions: { [number]: PlayerSession },
	laneOwners: { [number]: number }, -- laneIndex -> userId
	bestDistanceBoard: { [number]: LeaderboardEntry },
	bestDestructionBoard: { [number]: LeaderboardEntry },
	dailyTowerBoard: { [number]: LeaderboardEntry },
	dailyTowerDate: string,
}

local BURST_WINDOW_SECONDS = 1.0
local BURST_MAX_CALLS = 6
local IMPACT_BURST_MAX_CALLS = 60

local function isFinite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function GameCore.createWorld(): CoreWorld
	return {
		sessions = {},
		laneOwners = {},
		bestDistanceBoard = {},
		bestDestructionBoard = {},
		dailyTowerBoard = {},
		dailyTowerDate = "2026-12-08",
	}
end

local function allocateLane(world: CoreWorld, userId: number): number?
	for lane = 1, BalanceConfig.MAX_LANES do
		if world.laneOwners[lane] == nil then
			world.laneOwners[lane] = userId
			return lane
		end
	end
	return nil
end

local function checkRateLimit(
	session: PlayerSession,
	actionKey: string,
	now: number,
	maxCalls: number
): boolean
	local bucket = session.rateBucket[actionKey]
	if bucket == nil or (now - bucket.windowStart) >= BURST_WINDOW_SECONDS then
		session.rateBucket[actionKey] = { count = 1, windowStart = now }
		return true
	end
	if bucket.count >= maxCalls then
		return false
	end
	bucket.count += 1
	return true
end

local function generateNextFieldForSession(
	session: PlayerSession,
	isFirstShot: boolean,
	overrideSeed: number?,
	forceLandmark: boolean?
): FieldPlan
	session.nextSeedCounter += 1
	local seed = if overrideSeed ~= nil
		then overrideSeed
		else (session.userId * 9973 + session.nextSeedCounter * 7919) % 2147483647
	if seed <= 0 then
		seed = 12345 + session.nextSeedCounter
	end

	local plan = FieldGenerator.generate(
		seed,
		session.profile.SelectedDistrict,
		session.profile.ProjectileTier,
		session.profile.LauncherTier,
		isFirstShot,
		forceLandmark
	)
	session.activePlan = plan
	session.activeRuntime =
		DamageModel.createRuntimeState(plan.seed, plan.districtId, plan.isLandmark, plan.parts)
	session.shotNonce += 1
	session.shotInFlight = false
	session.shotResolved = false
	return plan
end

function GameCore.addPlayer(
	world: CoreWorld,
	userId: number,
	displayName: string,
	profile: PlayerEconomyState
): (PlayerSession?, string)
	if world.sessions[userId] ~= nil then
		return world.sessions[userId], "already_present"
	end
	local lane = allocateLane(world, userId)
	if lane == nil then
		return nil, "no_lane_available"
	end

	local isFirstShot = profile.LifetimeShots == 0
	local initialPlan = FieldGenerator.generate(
		(userId * 9973 + 101) % 2147483647,
		profile.SelectedDistrict,
		profile.ProjectileTier,
		profile.LauncherTier,
		isFirstShot,
		false
	)
	local initialRuntime = DamageModel.createRuntimeState(
		initialPlan.seed,
		initialPlan.districtId,
		initialPlan.isLandmark,
		initialPlan.parts
	)

	local session: PlayerSession = {
		userId = userId,
		displayName = displayName,
		laneIndex = lane,
		profile = profile,
		activePlan = initialPlan,
		activeRuntime = initialRuntime,
		shotNonce = 1,
		activeShotId = 0,
		shotInFlight = false,
		shotResolved = false,
		isDailyTower = false,
		dailyTowerDate = "",
		maxAllowedImpulse = 0,
		launchVelocity = 0,
		inFlightLock = false,
		rateBucket = {},
		nextSeedCounter = 1,
	}
	world.sessions[userId] = session
	return session, "ok"
end

-- Leave-cleanup: frees lane, clears active shot, removes session cleanly.
function GameCore.removePlayer(world: CoreWorld, userId: number): boolean
	local session = world.sessions[userId]
	if session == nil then
		return false
	end
	if world.laneOwners[session.laneIndex] == userId then
		world.laneOwners[session.laneIndex] = nil
	end
	session.inFlightLock = false
	session.shotInFlight = false
	world.sessions[userId] = nil
	return true
end

-- Simulates a character respawn / field stale bump (invalidates old shotNonce).
function GameCore.bumpRespawnNonce(world: CoreWorld, userId: number)
	local session = world.sessions[userId]
	if session ~= nil then
		session.shotNonce += 1
		session.shotInFlight = false
	end
end

-- Helper for tests/server to hold/release the yield-race mutex.
function GameCore.setInFlightLock(world: CoreWorld, userId: number, locked: boolean)
	local session = world.sessions[userId]
	if session ~= nil then
		session.inFlightLock = locked
	end
end

function GameCore.handleLaunchShot(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "LaunchShot", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" then
		return { ok = false, reason = "wrong_type" }
	end

	local yawDeg = args.yawDeg
	local pitchDeg = args.pitchDeg
	local drawRatio = args.drawRatio
	local shotNonce = args.shotNonce

	if
		not isFinite(yawDeg)
		or not isFinite(pitchDeg)
		or not isFinite(drawRatio)
		or not isFinite(shotNonce)
	then
		return { ok = false, reason = "invalid_number" }
	end
	if shotNonce ~= session.shotNonce then
		return { ok = false, reason = "stale_nonce" }
	end
	if session.shotInFlight then
		return { ok = false, reason = "shot_already_in_flight" }
	end

	session.inFlightLock = true
	local clampedYaw = math.clamp(yawDeg, -45, 45)
	local clampedPitch = math.clamp(pitchDeg, 5, 75)
	local clampedDraw = math.clamp(drawRatio, 0.1, 1.0)

	session.activeShotId += 1
	session.shotInFlight = true
	session.shotResolved = false
	session.maxAllowedImpulse = Economy.computeLaunchImpulse(
		session.profile.ProjectileTier,
		session.profile.LauncherTier,
		clampedDraw
	)
	session.launchVelocity =
		Economy.computeLaunchVelocity(session.profile.LauncherTier, clampedDraw)
	session.inFlightLock = false

	return {
		ok = true,
		reason = "ok",
		targetUserId = userId,
		payload = {
			shotId = session.activeShotId,
			shotNonce = session.shotNonce,
			yawDeg = clampedYaw,
			pitchDeg = clampedPitch,
			drawRatio = clampedDraw,
			launchVelocity = session.launchVelocity,
			maxAllowedImpulse = session.maxAllowedImpulse,
			projectileTier = session.profile.ProjectileTier,
			launcherTier = session.profile.LauncherTier,
			laneIndex = session.laneIndex,
			seed = session.activePlan.seed,
		},
	}
end

function GameCore.handleReportImpact(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if not checkRateLimit(session, "ReportImpact", now, IMPACT_BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" then
		return { ok = false, reason = "wrong_type" }
	end
	if not session.shotInFlight or session.shotResolved then
		return { ok = false, reason = "no_active_shot" }
	end

	local shotId = args.shotId
	local partId = args.partId
	local rawImpulse = args.impulse
	if not isFinite(shotId) or type(partId) ~= "string" or not isFinite(rawImpulse) then
		return { ok = false, reason = "invalid_args" }
	end
	if shotId ~= session.activeShotId then
		return { ok = false, reason = "stale_shot_id" }
	end
	if rawImpulse <= 0 then
		return { ok = false, reason = "non_positive_impulse" }
	end

	-- Sanitize optional impact direction for server knockback visuals
	local safeHitDir = { 0, 0.28, -1 }
	if
		type(args.hitDir) == "table"
		and isFinite(args.hitDir[1])
		and isFinite(args.hitDir[2])
		and isFinite(args.hitDir[3])
	then
		local hx, hy, hz = args.hitDir[1], args.hitDir[2], args.hitDir[3]
		local mag = math.sqrt(hx * hx + hy * hy + hz * hz)
		if mag > 1e-4 then
			safeHitDir = { hx / mag, hy / mag, hz / mag }
		end
	end

	-- Server validates against its own field model & maxAllowedImpulse (BRIEF §7.2)
	local outcome = DamageModel.applyImpact(
		session.activeRuntime,
		partId,
		rawImpulse,
		session.profile.ProjectileTier,
		session.maxAllowedImpulse
	)

	local mult = Economy.computeEarningsMultiplier(
		session.profile.ProjectileTier,
		session.profile.CondemnLevel,
		session.profile.Owns2xRubble,
		session.activePlan.isLandmark
	)
	local popupRubble = math.floor(outcome.baseRubbleEarned * mult + 0.5)

	return {
		ok = true,
		reason = "ok",
		targetUserId = userId,
		payload = {
			partId = partId,
			reaction = outcome.reaction,
			materialId = outcome.materialId,
			remainingHealth = outcome.remainingHealth,
			hitDir = safeHitDir,
			appliedDamage = outcome.appliedDamage,
			newlyBrokenIds = outcome.newlyBrokenIds,
			crackedChanges = outcome.crackedChanges,
			popupRubble = popupRubble,
			destructionPercent = outcome.destructionPercent,
		},
	}
end

function GameCore.handleEndShot(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "EndShot", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" then
		return { ok = false, reason = "wrong_type" }
	end
	if not session.shotInFlight or session.shotResolved then
		return { ok = false, reason = "shot_already_resolved" }
	end

	local shotId = args.shotId
	local carryDistance = args.carryDistance
	local reason = args.reason
	if not isFinite(shotId) or not isFinite(carryDistance) or type(reason) ~= "string" then
		return { ok = false, reason = "invalid_args" }
	end
	if shotId ~= session.activeShotId then
		return { ok = false, reason = "stale_shot_id" }
	end

	session.inFlightLock = true
	session.shotInFlight = false
	session.shotResolved = true

	-- Clamp carry distance to physically plausible max range for launcher velocity
	local maxPlausibleDist = math.min(BalanceConfig.DISTANCE_MAX_CAP, session.launchVelocity * 3.5)
	local clampedDist = math.clamp(carryDistance, 0, maxPlausibleDist)

	local runtime = session.activeRuntime
	local destructionPercent = DamageModel.getDestructionPercent(runtime)
	local payout = Economy.computeShotPayout(
		runtime.brokenBaseRubble,
		runtime.totalBaseRubble,
		destructionPercent,
		clampedDist,
		session.profile.ProjectileTier,
		session.profile.CondemnLevel,
		session.profile.Owns2xRubble,
		session.activePlan.isLandmark
	)

	Economy.creditRubble(session.profile, payout.totalRubble)
	session.profile.LifetimeShots += 1
	session.profile.LifetimePartsBroken += runtime.brokenCount

	if clampedDist > session.profile.BestDistance then
		session.profile.BestDistance = math.floor(clampedDist * 10 + 0.5) / 10
	end
	if payout.totalRubble > session.profile.BestShotDestruction then
		session.profile.BestShotDestruction = payout.totalRubble
	end
	if destructionPercent > session.profile.BestFieldPercent then
		session.profile.BestFieldPercent = destructionPercent
	end

	-- Update shared leaderboards
	local prevDist = world.bestDistanceBoard[userId]
	if prevDist == nil or session.profile.BestDistance > prevDist.value then
		world.bestDistanceBoard[userId] = {
			userId = userId,
			displayName = session.displayName,
			value = session.profile.BestDistance,
		}
	end
	local prevDest = world.bestDestructionBoard[userId]
	if prevDest == nil or session.profile.BestShotDestruction > prevDest.value then
		world.bestDestructionBoard[userId] = {
			userId = userId,
			displayName = session.displayName,
			value = session.profile.BestShotDestruction,
		}
	end

	-- Daily Tower reward check (BRIEF §12.3)
	local dailyBonusRubble = 0
	if session.isDailyTower then
		local dDate = session.dailyTowerDate
		if dDate ~= world.dailyTowerDate then
			world.dailyTowerDate = dDate
			world.dailyTowerBoard = {}
		end
		if session.profile.DailyTowerDate ~= dDate then
			session.profile.DailyTowerDate = dDate
			session.profile.DailyTowerBest = 0
		end
		if destructionPercent > session.profile.DailyTowerBest then
			session.profile.DailyTowerBest = destructionPercent
		end
		world.dailyTowerBoard[userId] = {
			userId = userId,
			displayName = session.displayName,
			value = session.profile.DailyTowerBest,
		}
		if
			destructionPercent >= BalanceConfig.DAILY_TOWER_THRESHOLD_PERCENT
			and session.profile.DailyTowerRewardedDate ~= dDate
		then
			session.profile.DailyTowerRewardedDate = dDate
			dailyBonusRubble = math.floor(
				BalanceConfig.DAILY_TOWER_REWARD_RUBBLE * session.profile.CondemnMultiplier + 0.5
			)
			Economy.creditRubble(session.profile, dailyBonusRubble)
		end
		session.isDailyTower = false
	end

	-- Pre-generate the next field immediately while player spends (BRIEF §6.1)
	local nextPlan = generateNextFieldForSession(session, false, nil, nil)
	session.inFlightLock = false

	return {
		ok = true,
		reason = "ok",
		targetUserId = userId,
		payload = {
			shotId = shotId,
			endReason = reason,
			destructionPercent = destructionPercent,
			brokenCount = runtime.brokenCount,
			carryDistance = clampedDist,
			payout = payout,
			dailyBonusRubble = dailyBonusRubble,
			newRubbleBalance = session.profile.Rubble,
			nextPlan = nextPlan,
			nextShotNonce = session.shotNonce,
		},
	}
end

function GameCore.handleBuyProjectileUpgrade(
	world: CoreWorld,
	userId: number,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "BuyProjectileUpgrade", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end

	session.inFlightLock = true
	local spend = Economy.buyProjectileUpgrade(session.profile)
	local regeneratedPlan: FieldPlan? = nil
	if spend.ok and not session.shotInFlight then
		regeneratedPlan = generateNextFieldForSession(session, false, nil, nil)
	end
	session.inFlightLock = false

	return {
		ok = spend.ok,
		reason = spend.reason,
		targetUserId = userId,
		payload = {
			cost = spend.cost,
			projectileTier = session.profile.ProjectileTier,
			rubble = session.profile.Rubble,
			regeneratedPlan = regeneratedPlan,
			shotNonce = session.shotNonce,
		},
	}
end

function GameCore.handleBuyLauncherUpgrade(
	world: CoreWorld,
	userId: number,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "BuyLauncherUpgrade", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end

	session.inFlightLock = true
	local spend = Economy.buyLauncherUpgrade(session.profile)
	local regeneratedPlan: FieldPlan? = nil
	if spend.ok and not session.shotInFlight then
		regeneratedPlan = generateNextFieldForSession(session, false, nil, nil)
	end
	session.inFlightLock = false

	return {
		ok = spend.ok,
		reason = spend.reason,
		targetUserId = userId,
		payload = {
			cost = spend.cost,
			launcherTier = session.profile.LauncherTier,
			rubble = session.profile.Rubble,
			regeneratedPlan = regeneratedPlan,
			shotNonce = session.shotNonce,
		},
	}
end

function GameCore.handleUnlockDistrict(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "UnlockDistrict", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" or type(args.districtId) ~= "string" then
		return { ok = false, reason = "wrong_type" }
	end

	session.inFlightLock = true
	local spend = Economy.unlockDistrict(session.profile, args.districtId)
	local regeneratedPlan: FieldPlan? = nil
	if spend.ok and not session.shotInFlight then
		regeneratedPlan = generateNextFieldForSession(session, false, nil, nil)
	end
	session.inFlightLock = false

	return {
		ok = spend.ok,
		reason = spend.reason,
		targetUserId = userId,
		payload = {
			districtId = args.districtId,
			cost = spend.cost,
			rubble = session.profile.Rubble,
			regeneratedPlan = regeneratedPlan,
			shotNonce = session.shotNonce,
		},
	}
end

function GameCore.handleSelectDistrict(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "SelectDistrict", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" or type(args.districtId) ~= "string" then
		return { ok = false, reason = "wrong_type" }
	end
	if session.profile.UnlockedDistricts[args.districtId] ~= true then
		return { ok = false, reason = "district_locked" }
	end

	session.inFlightLock = true
	session.profile.SelectedDistrict = args.districtId
	local regeneratedPlan: FieldPlan? = nil
	if not session.shotInFlight then
		regeneratedPlan = generateNextFieldForSession(session, false, nil, nil)
	end
	session.inFlightLock = false

	return {
		ok = true,
		reason = "ok",
		targetUserId = userId,
		payload = {
			districtId = args.districtId,
			regeneratedPlan = regeneratedPlan,
			shotNonce = session.shotNonce,
		},
	}
end

function GameCore.handleCondemnCity(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "CondemnCity", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" or args.confirm ~= true then
		return { ok = false, reason = "confirmation_required" }
	end

	session.inFlightLock = true
	local ok, reason = Economy.performCondemn(session.profile)
	local regeneratedPlan: FieldPlan? = nil
	if ok then
		regeneratedPlan = generateNextFieldForSession(session, false, nil, nil)
	end
	session.inFlightLock = false

	return {
		ok = ok,
		reason = reason,
		targetUserId = userId,
		payload = {
			condemnLevel = session.profile.CondemnLevel,
			condemnMultiplier = session.profile.CondemnMultiplier,
			regeneratedPlan = regeneratedPlan,
			shotNonce = session.shotNonce,
		},
	}
end

function GameCore.handleRedeemCode(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "RedeemCode", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" or type(args.code) ~= "string" then
		return { ok = false, reason = "wrong_type" }
	end

	session.inFlightLock = true
	local ok, reason, granted = Economy.redeemCode(session.profile, args.code)
	session.inFlightLock = false

	return {
		ok = ok,
		reason = reason,
		targetUserId = userId,
		payload = {
			grantedRubble = granted,
			rubble = session.profile.Rubble,
		},
	}
end

function GameCore.handleEquipCosmetic(
	world: CoreWorld,
	userId: number,
	args: any,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if not checkRateLimit(session, "EquipCosmetic", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if type(args) ~= "table" or type(args.kind) ~= "string" or type(args.id) ~= "string" then
		return { ok = false, reason = "wrong_type" }
	end

	if args.kind == "skin" then
		if args.id ~= "" and session.profile.OwnedSkins[args.id] ~= true then
			return { ok = false, reason = "not_owned" }
		end
		session.profile.EquippedSkin = args.id
		return { ok = true, reason = "ok", targetUserId = userId }
	elseif args.kind == "trail" then
		if args.id ~= "" and session.profile.OwnedTrails[args.id] ~= true then
			return { ok = false, reason = "not_owned" }
		end
		session.profile.EquippedTrail = args.id
		return { ok = true, reason = "ok", targetUserId = userId }
	end

	return { ok = false, reason = "unknown_kind" }
end

function GameCore.handleStartDailyTower(
	world: CoreWorld,
	userId: number,
	utcDate: string,
	now: number
): ActionResult
	local session = world.sessions[userId]
	if session == nil then
		return { ok = false, reason = "no_session" }
	end
	if session.inFlightLock then
		return { ok = false, reason = "in_flight_lock" }
	end
	if not checkRateLimit(session, "StartDailyTower", now, BURST_MAX_CALLS) then
		return { ok = false, reason = "rate_limited" }
	end
	if session.shotInFlight then
		return { ok = false, reason = "shot_in_flight" }
	end

	session.inFlightLock = true
	local seed = FieldGenerator.computeDailyTowerSeed(utcDate)
	local plan = generateNextFieldForSession(session, false, seed, true)
	session.isDailyTower = true
	session.dailyTowerDate = utcDate
	session.inFlightLock = false

	return {
		ok = true,
		reason = "ok",
		targetUserId = userId,
		payload = {
			seed = seed,
			utcDate = utcDate,
			plan = plan,
			shotNonce = session.shotNonce,
		},
	}
end

return GameCore
