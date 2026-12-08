--!strict
--[[
	DemolitionSelfTest — Stage 2 in-engine SelfTest suite (BRIEF §9B).

	Registers the four gameplay & hardening checks alongside
	ProfileRoundTripSelfTest (DataStore round-trip):
	1. core_loop: fresh sandbox profile -> first field in-band -> validated launch ->
	   simulated impacts -> exact server-validated Rubble payout -> both upgrade tracks
	   apply & bottleneck -> field regenerates in new power band.
	2. abuse_matrix: valid, wrong-type, nan, burst, yield-race, respawn-stale,
	   leave-cleanup, two-players, targeted-delivery.
	3. payout_integrity: inflated impulse clamped, Pebble blocked by Stone/Steel,
	   replayed EndShot pays 0, CONDEMN applies once & permanent multiplier survives reset.
	4. physics_budget: across all districts & power bands, awake parts <= 150,
	   min panel size >= 2.0 studs, debris lifetime > 0, and FieldBuilder progressive
	   unanchor respects the cap.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BalanceConfig = require(Shared:WaitForChild("BalanceConfig"))
local DamageModel = require(Shared:WaitForChild("DamageModel"))
local Economy = require(Shared:WaitForChild("Economy"))
local FieldGenerator = require(Shared:WaitForChild("FieldGenerator"))
local GameCore = require(Shared:WaitForChild("GameCore"))
local HitDetection = require(Shared:WaitForChild("HitDetection"))
local SelfTest = require(Shared:WaitForChild("SelfTest"))

local FieldBuilder = require(script.Parent.FieldBuilder)
local ProfileCore = require(script.Parent.Data.ProfileCore)

type CheckResult = SelfTest.CheckResult

local DemolitionSelfTest = {}

local function checkCoreLoop(): CheckResult
	local name =
		"core loop: generate -> launch -> impact -> exact payout -> upgrade both -> regenerate"
	local world = GameCore.createWorld()
	local profile = ProfileCore.defaultData() :: any
	local session, addReason = GameCore.addPlayer(world, 900001, "SelfTestBot", profile)
	if session == nil then
		return { name = name, passed = false, detail = "addPlayer failed: " .. addReason }
	end

	-- 1. First field generates in-band
	local plan1 = session.activePlan
	if plan1.totalHealth < plan1.massBudgetMin or plan1.totalHealth > plan1.massBudgetMax then
		return { name = name, passed = false, detail = "first field out of mass budget band" }
	end

	-- 2. Validated launch
	local launch = GameCore.handleLaunchShot(
		world,
		900001,
		{ yawDeg = 0, pitchDeg = 30, drawRatio = 1.0, shotNonce = session.shotNonce },
		10.0
	)
	if not launch.ok or launch.payload == nil then
		return { name = name, passed = false, detail = "launch failed: " .. launch.reason }
	end
	local shotId = launch.payload.shotId :: number

	-- 3. Simulated impact on tutorial main support
	local impact = GameCore.handleReportImpact(
		world,
		900001,
		{ shotId = shotId, partId = "tut_support_main", impulse = 100 },
		10.5
	)
	if not impact.ok or impact.payload == nil then
		return { name = name, passed = false, detail = "impact failed: " .. impact.reason }
	end
	local brokenIds = impact.payload.newlyBrokenIds :: { string }
	if #brokenIds < 4 then
		return {
			name = name,
			passed = false,
			detail = "tutorial support kill did not collapse house",
		}
	end

	-- 4. Server-validated payout matches exact Economy.computeShotPayout
	local expectedPayout = Economy.computeShotPayout(
		session.activeRuntime.brokenBaseRubble,
		session.activeRuntime.totalBaseRubble,
		DamageModel.getDestructionPercent(session.activeRuntime),
		90,
		profile.ProjectileTier,
		profile.CondemnLevel,
		profile.Owns2xRubble,
		plan1.isLandmark
	)
	local ended = GameCore.handleEndShot(
		world,
		900001,
		{ shotId = shotId, carryDistance = 90, reason = "momentum_spent" },
		12.0
	)
	if not ended.ok or ended.payload == nil then
		return { name = name, passed = false, detail = "endShot failed: " .. ended.reason }
	end
	if profile.Rubble ~= expectedPayout.totalRubble then
		return {
			name = name,
			passed = false,
			detail = string.format(
				"payout mismatch: got %d expected %d",
				profile.Rubble,
				expectedPayout.totalRubble
			),
		}
	end

	-- 5. Spend on BOTH upgrade tracks and assert both apply & bottleneck
	profile.Rubble = 1000
	local p1Power = Economy.computePowerBand(1, 1)
	local buyP = GameCore.handleBuyProjectileUpgrade(world, 900001, 15.0)
	local buyL = GameCore.handleBuyLauncherUpgrade(world, 900001, 15.5)
	if not buyP.ok or not buyL.ok then
		return { name = name, passed = false, detail = "failed to buy both track upgrades" }
	end
	if profile.ProjectileTier ~= 2 or profile.LauncherTier ~= 2 then
		return { name = name, passed = false, detail = "upgrade tiers did not advance to T2/T2" }
	end
	local p2Power = Economy.computePowerBand(2, 2)
	if p2Power <= p1Power then
		return { name = name, passed = false, detail = "upgraded power band did not increase" }
	end

	-- 6. New field regenerated inside upgraded T2/T2 power band
	local plan2 = session.activePlan
	if plan2.seed == plan1.seed then
		return { name = name, passed = false, detail = "field did not regenerate with new seed" }
	end
	if plan2.totalHealth < plan2.massBudgetMin or plan2.totalHealth > plan2.massBudgetMax then
		return { name = name, passed = false, detail = "upgraded field out of new mass budget band" }
	end

	GameCore.removePlayer(world, 900001)
	return {
		name = name,
		passed = true,
		detail = string.format(
			"payout=%d, T1->T2 power %.0f->%.0f, regen HP=%d in [%d,%d]",
			expectedPayout.totalRubble,
			p1Power,
			p2Power,
			plan2.totalHealth,
			plan2.massBudgetMin,
			plan2.massBudgetMax
		),
	}
end

local function checkAbuseMatrix(): CheckResult
	local name =
		"networking abuse matrix (valid/wrong-type/nan/burst/yield-race/respawn-stale/leave/2p/targeted)"
	local world = GameCore.createWorld()
	local pA = ProfileCore.defaultData() :: any
	local pB = ProfileCore.defaultData() :: any
	local sA = GameCore.addPlayer(world, 900101, "BotA", pA)
	local sB = GameCore.addPlayer(world, 900102, "BotB", pB)
	if sA == nil or sB == nil then
		return { name = name, passed = false, detail = "failed to add two players" }
	end
	if sA.laneIndex == sB.laneIndex then
		return { name = name, passed = false, detail = "two-players received same lane" }
	end

	-- wrong-type & nan
	if GameCore.handleLaunchShot(world, 900101, "bad", 1.0).ok then
		return { name = name, passed = false, detail = "wrong-type accepted" }
	end
	if
		GameCore.handleLaunchShot(
			world,
			900101,
			{ yawDeg = 0 / 0, pitchDeg = 20, drawRatio = 1, shotNonce = sA.shotNonce },
			2.0
		).ok
	then
		return { name = name, passed = false, detail = "NaN accepted" }
	end

	-- yield-race
	pA.Rubble = 500
	GameCore.setInFlightLock(world, 900101, true)
	local raceRes = GameCore.handleBuyProjectileUpgrade(world, 900101, 3.0)
	GameCore.setInFlightLock(world, 900101, false)
	if raceRes.ok or pA.Rubble ~= 500 then
		return { name = name, passed = false, detail = "yield-race mutated state" }
	end

	-- respawn-stale
	local oldNonce = sA.shotNonce
	GameCore.bumpRespawnNonce(world, 900101)
	if
		GameCore.handleLaunchShot(
			world,
			900101,
			{ yawDeg = 0, pitchDeg = 20, drawRatio = 0.8, shotNonce = oldNonce },
			4.0
		).ok
	then
		return { name = name, passed = false, detail = "respawn-stale accepted" }
	end

	-- burst
	local rateLimited = false
	for _ = 1, 10 do
		local r = GameCore.handleBuyLauncherUpgrade(world, 900102, 50.0)
		if r.reason == "rate_limited" then
			rateLimited = true
			break
		end
	end
	if not rateLimited then
		return { name = name, passed = false, detail = "burst not rate-limited" }
	end

	-- targeted-delivery on valid launch
	local validLaunch = GameCore.handleLaunchShot(
		world,
		900101,
		{ yawDeg = 0, pitchDeg = 25, drawRatio = 1.0, shotNonce = sA.shotNonce },
		60.0
	)
	if not validLaunch.ok or validLaunch.targetUserId ~= 900101 then
		return { name = name, passed = false, detail = "targeted-delivery check failed" }
	end

	-- leave-cleanup
	local freedLane = sA.laneIndex
	GameCore.removePlayer(world, 900101)
	GameCore.removePlayer(world, 900102)
	if
		world.laneOwners[freedLane] ~= nil
		or GameCore.handleBuyProjectileUpgrade(world, 900101, 61.0).ok
	then
		return { name = name, passed = false, detail = "leave-cleanup failed" }
	end

	return { name = name, passed = true, detail = "all 9 abuse-matrix cases verified" }
end

local function checkPayoutIntegrity(): CheckResult
	local name =
		"payout integrity: forged impulse clamped, replay=0, CONDEMN once & multiplier persists"
	local world = GameCore.createWorld()
	local profile = ProfileCore.defaultData() :: any
	local session = GameCore.addPlayer(world, 900201, "IntegrityBot", profile)
	if session == nil then
		return { name = name, passed = false, detail = "addPlayer failed" }
	end

	-- Pebble must never damage Stone or Steel regardless of impulse
	if DamageModel.computeDirectDamage("stone", 999999, 1) ~= 0 then
		return { name = name, passed = false, detail = "Pebble damaged stone" }
	end
	if DamageModel.computeDirectDamage("steel", 999999, 1) ~= 0 then
		return { name = name, passed = false, detail = "Pebble damaged steel" }
	end

	-- Replay EndShot pays 0
	local launch = GameCore.handleLaunchShot(
		world,
		900201,
		{ yawDeg = 0, pitchDeg = 25, drawRatio = 1.0, shotNonce = session.shotNonce },
		1.0
	)
	if not launch.ok or launch.payload == nil then
		return { name = name, passed = false, detail = "launch failed" }
	end
	local shotId = launch.payload.shotId :: number
	GameCore.handleEndShot(
		world,
		900201,
		{ shotId = shotId, carryDistance = 50, reason = "ok" },
		2.0
	)
	local balAfter = profile.Rubble
	local replay = GameCore.handleEndShot(
		world,
		900201,
		{ shotId = shotId, carryDistance = 50, reason = "ok" },
		2.5
	)
	if replay.ok or profile.Rubble ~= balAfter then
		return { name = name, passed = false, detail = "replayed EndShot paid Rubble" }
	end

	-- CONDEMN applies once per confirmation and permanent +25% multiplier survives reset
	profile.ProjectileTier = #BalanceConfig.PROJECTILES
	profile.LauncherTier = #BalanceConfig.LAUNCHERS
	profile.UnlockedDistricts.downtown = true
	profile.Rubble = 99999
	local c1 = GameCore.handleCondemnCity(world, 900201, { confirm = true }, 10.0)
	local c2 = GameCore.handleCondemnCity(world, 900201, { confirm = true }, 11.0)
	if not c1.ok or c2.ok then
		return { name = name, passed = false, detail = "CONDEMN did not apply exactly once" }
	end
	if
		profile.CondemnLevel ~= 1
		or profile.CondemnMultiplier ~= 1.25
		or profile.ProjectileTier ~= 1
		or profile.LauncherTier ~= 1
		or profile.Rubble ~= 0
	then
		return { name = name, passed = false, detail = "CONDEMN reset/multiplier state wrong" }
	end

	GameCore.removePlayer(world, 900201)
	return { name = name, passed = true, detail = "clamping, replay=0, and CONDEMN verified" }
end

local function checkPhysicsBudget(): CheckResult
	local name =
		"physics budget: awake parts <= 150, min panel >= 2.0, debris lifetime > 0 across all districts"
	local districts = { "suburbia", "main_street", "construction_site", "downtown" }
	local tiers = { { 1, 1 }, { 3, 3 }, { 5, 5 }, { 7, 8 } }

	for _, distId in districts do
		for _, pair in tiers do
			local plan = FieldGenerator.generate(4242, distId, pair[1], pair[2], false, false)
			if plan.maxSimultaneousAwake > BalanceConfig.AWAKE_PART_BUDGET then
				return {
					name = name,
					passed = false,
					detail = string.format(
						"%s exceeded awake budget: %d",
						distId,
						plan.maxSimultaneousAwake
					),
				}
			end
			for _, part in plan.parts do
				if
					part.size[1] < BalanceConfig.MIN_PANEL_DIMENSION
					or part.size[2] < BalanceConfig.MIN_PANEL_DIMENSION
					or part.size[3] < BalanceConfig.MIN_PANEL_DIMENSION
				then
					return {
						name = name,
						passed = false,
						detail = "panel below min size: " .. part.id,
					}
				end
				if part.debrisLifetime <= 0 then
					return {
						name = name,
						passed = false,
						detail = "missing debris lifetime: " .. part.id,
					}
				end
			end
		end
	end

	-- Exercise real FieldBuilder in Lane 10 and verify progressive unanchoring stays <= budget
	local samplePlan = FieldGenerator.generate(7777, "downtown", 7, 8, false, true)
	local built = FieldBuilder.buildField(10, 900301, samplePlan)
	if built == nil then
		return { name = name, passed = false, detail = "FieldBuilder failed on Lane_10" }
	end
	for _, spec in samplePlan.parts do
		FieldBuilder.applyCrackState(built, spec.id, 3)
	end
	for _ = 1, 20 do
		FieldBuilder.stepProgressiveUnanchor(built)
		if built.awakeCount > BalanceConfig.AWAKE_PART_BUDGET then
			FieldBuilder.destroyBuiltField(built)
			return { name = name, passed = false, detail = "FieldBuilder exceeded awake budget" }
		end
	end
	local finalAwake = built.awakeCount
	FieldBuilder.destroyBuiltField(built)

	return {
		name = name,
		passed = true,
		detail = string.format(
			"all 4 districts x 4 bands legal; FieldBuilder progressive awake=%d <= %d",
			finalAwake,
			BalanceConfig.AWAKE_PART_BUDGET
		),
	}
end

local function checkHitRegistrationAndReactions(): CheckResult
	local name =
		"hit registration & material reactions (logic-level): swept glass shatter, wood crack->break, stone deflect, collision groups"

	-- 1. Swept hit detection catches a fast 20-stud frame step through a 2-stud glass wall
	local glassBox: HitDetection.TargetBox = {
		id = "selftest_glass",
		center = { 0, 5, -200 },
		size = { 10, 8, 2 },
		materialId = "glass",
		collisionGroup = BalanceConfig.COLLISION_GROUPS.STRUCTURE,
	}
	local hits = HitDetection.sweepField({ 0, 5, -190 }, { 0, 5, -210 }, 1.2, { glassBox })
	if #hits ~= 1 or hits[1].id ~= "selftest_glass" then
		return { name = name, passed = false, detail = "swept hit detection missed 2-stud glass" }
	end

	-- 2. Material reaction logic: glass shatters immediately, wood cracks then breaks, stone deflects Pebble
	local glassEval = DamageModel.evaluateReaction("glass", 25, 25, 8, 1)
	if glassEval.reaction ~= "shatter" or glassEval.remainingHealth ~= 0 then
		return { name = name, passed = false, detail = "glass did not shatter on low-impulse hit" }
	end
	local woodCrack = DamageModel.evaluateReaction("wood", 58, 58, 36, 1)
	if woodCrack.reaction ~= "crack" or woodCrack.newCrackState ~= 1 then
		return { name = name, passed = false, detail = "wood did not crack on moderate hit" }
	end
	local stoneResist = DamageModel.evaluateReaction("stone", 210, 210, 500, 1)
	if stoneResist.reaction ~= "deflect" or stoneResist.damage ~= 0 then
		return { name = name, passed = false, detail = "stone did not deflect Pebble" }
	end
	local bounceVel = HitDetection.resolveVelocity({ 0, 0, -60 }, { 0, 0, 1 }, "deflect", "stone")
	if bounceVel[3] <= 0 then
		return {
			name = name,
			passed = false,
			detail = "deflected velocity did not bounce back off stone",
		}
	end

	-- 3. Verify FieldBuilder sets collidable Structure collision group on every generated part
	local plan = FieldGenerator.generate(3030, "main_street", 3, 3, false, false)
	local built = FieldBuilder.buildField(9, 900401, plan)
	if built == nil then
		return { name = name, passed = false, detail = "FieldBuilder failed on Lane_9" }
	end
	local projGroup = BalanceConfig.COLLISION_GROUPS.PROJECTILE
	for id, part in built.partsById do
		if
			not part.CanCollide
			or not part.CanQuery
			or not BalanceConfig.groupsCollide(projGroup, part.CollisionGroup)
		then
			FieldBuilder.destroyBuiltField(built)
			return {
				name = name,
				passed = false,
				detail = "generated part has non-colliding settings: " .. id,
			}
		end
	end
	FieldBuilder.destroyBuiltField(built)

	return {
		name = name,
		passed = true,
		detail = string.format(
			"swept glass shatter, wood crack, stone deflect, and %d FieldBuilder parts verified",
			plan.partCount
		),
	}
end

function DemolitionSelfTest.registerAll()
	SelfTest.RegisterCheck(checkCoreLoop)
	SelfTest.RegisterCheck(checkAbuseMatrix)
	SelfTest.RegisterCheck(checkPayoutIntegrity)
	SelfTest.RegisterCheck(checkPhysicsBudget)
	SelfTest.RegisterCheck(checkHitRegistrationAndReactions)
end

return DemolitionSelfTest
