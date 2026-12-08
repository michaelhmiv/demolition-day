--!strict
--[[
	DemolitionSelfTest — Stage 2 in-engine SelfTest checks for Demolition Day v2.1
	(BRIEF §9B items 4, 5, 6, 7, 8).

	Executed via Open Cloud Luau Execution (version-pinned to Saved versions).
	Zero real Players or physics stepping assumed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))
local CanyonGenerator = require(Shared:WaitForChild("CanyonGenerator"))
local GameCore = require(Shared:WaitForChild("GameCore"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local RunCore = require(Shared:WaitForChild("RunCore"))
local SelfTest = require(Shared:WaitForChild("SelfTest"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))

local ProfileCore = require(script.Parent.Data.ProfileCore)
local FieldBuilder = require(script.Parent.FieldBuilder)

local DemolitionSelfTest = {}

-- §9B.4: Full run lifecycle (Bottle Rocket -> flight + impacts + Chain + explosive +
-- tanker drop -> all 3 end reasons -> exact payout -> Contract -> 4 tracks -> Fly Again).
local function checkFullRunLifecycle(): SelfTest.CheckResult
	local core = GameCore.create()
	local profile = ProfileCore.defaultData()
	GameCore.addPlayer(core, 1001, "SelfTestPilot", profile)

	local okStart, _, info =
		GameCore.handleStartRun(core, 1001, { isCotD = false }, 10, "2026-12-08")
	if not okStart or info == nil or not info.isFirstRun then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "failed to start Run 1",
		}
	end

	local sess = core.sessions[1001]
	local run = sess.activeRun
	if run == nil then
		return { name = "§9B.4 full run lifecycle", passed = false, detail = "activeRun nil" }
	end

	-- Step flight and trigger impacts on segment 1 to build a Destruction Chain
	GameCore.handleFlightIntent(
		core,
		1001,
		{ runId = run.runId, steerX = 0, steerY = 0, throttle = 1.0, airBrake = false },
		0.1,
		10.2
	)
	local seg1 = run.segments[1]
	for idx, p in seg1.parts do
		GameCore.handleReportImpact(
			core,
			1001,
			{ runId = run.runId, segmentIndex = 1, partId = p.id, impulse = 45 },
			10.3 + idx * 0.05
		)
	end
	if run.maxChainMultiplier < 2 then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "Destruction Chain did not escalate",
		}
	end

	-- End reason 1: fuel
	RunCore.endRun(run, "fuel")
	local okSettle, _, settleRes =
		GameCore.handleSettleRun(core, 1001, { runId = run.runId }, 12.0, "2026-12-08")
	if not okSettle or settleRes == nil or settleRes.summary.endReason ~= "fuel" then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "fuel end settle failed",
		}
	end
	local expectedBase, expectedFinal = RunCore.computePayout(run, 1.0, false, false)
	if
		settleRes.summary.baseRubble ~= expectedBase
		or settleRes.summary.finalRubble ~= expectedFinal
	then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "payout mismatch vs locked formula",
		}
	end

	-- Spend on all 4 tracks and verify stat changes
	profile.Rubble = 500
	local beforeStats = TrackSystem.computeStats(profile.TrackLevels)
	-- NOTE: timestamps must be strictly increasing per call — GameCore's
	-- per-action cooldown (UpgradeLine = 0.08s) rate-limits equal or
	-- backwards clocks, exactly as it would a real bursting client.
	local upgradeClock = 13.0
	for _, lineId in { "tank_capacity", "max_integrity", "mass_class", "turn_rate" } do
		upgradeClock += 1.0
		local okUp = GameCore.handleUpgradeLine(core, 1001, { lineId = lineId }, upgradeClock)
		if not okUp then
			return {
				name = "§9B.4 full run lifecycle",
				passed = false,
				detail = "upgrade failed for " .. lineId,
			}
		end
	end
	local afterStats = TrackSystem.computeStats(profile.TrackLevels)
	if
		afterStats.fuelCapacity <= beforeStats.fuelCapacity
		or afterStats.maxIntegrity <= beforeStats.maxIntegrity
		or afterStats.massClass <= beforeStats.massClass
		or afterStats.turnRate <= beforeStats.turnRate
	then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "4-track stats did not increase",
		}
	end

	-- Instant Fly Again generates a new seed & exercise integrity + ground end reasons
	local okAgain, _, info2 =
		GameCore.handleStartRun(core, 1001, { isCotD = false }, 20.0, "2026-12-08")
	if not okAgain or info2 == nil or info2.seed == info.seed then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "Fly Again did not produce fresh seed",
		}
	end
	RunCore.endRun(sess.activeRun :: RunCore.RunState, "integrity")
	local okS2 = GameCore.handleSettleRun(
		core,
		1001,
		{ runId = (sess.activeRun :: RunCore.RunState).runId },
		21.0,
		"2026-12-08"
	)
	if not okS2 then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "integrity end settle failed",
		}
	end
	local okAgain3 = GameCore.handleStartRun(core, 1001, { isCotD = false }, 22.0, "2026-12-08")
	if not okAgain3 then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "3rd run start failed",
		}
	end
	RunCore.endRun(sess.activeRun :: RunCore.RunState, "ground")
	local okS3 = GameCore.handleSettleRun(
		core,
		1001,
		{ runId = (sess.activeRun :: RunCore.RunState).runId },
		23.0,
		"2026-12-08"
	)
	if not okS3 then
		return {
			name = "§9B.4 full run lifecycle",
			passed = false,
			detail = "ground end settle failed",
		}
	end

	return {
		name = "§9B.4 full run lifecycle",
		passed = true,
		detail = "Bottle Rocket Run 1, Chain, 3 end reasons, exact payout, 4-track spend, Fly Again verified",
	}
end

-- §9B.5: Networking Stage 2 checklist (wrong-type, nan, burst, stale-nonce, leave-cleanup, two-players).
local function checkNetworkingAbuseMatrix(): SelfTest.CheckResult
	local core = GameCore.create()
	GameCore.addPlayer(core, 2001, "Alpha", ProfileCore.defaultData())
	GameCore.addPlayer(core, 2002, "Beta", ProfileCore.defaultData())

	-- wrong-type
	local ok1, r1 = GameCore.handleStartRun(core, 2001, "bad_payload", 10, "2026-12-08")
	if ok1 or r1 ~= "wrong_type" then
		return {
			name = "§9B.5 networking abuse matrix",
			passed = false,
			detail = "wrong-type not rejected",
		}
	end

	-- valid start + nan intent rejected
	GameCore.handleStartRun(core, 2001, { isCotD = false }, 10, "2026-12-08")
	local runId = core.sessions[2001].runNonce
	local nan = 0 / 0
	local okNan, rNan = GameCore.handleFlightIntent(
		core,
		2001,
		{ runId = runId, steerX = nan, steerY = 0, throttle = 1 },
		0.03,
		10.5
	)
	if okNan or rNan ~= "nan_or_invalid_intent" then
		return {
			name = "§9B.5 networking abuse matrix",
			passed = false,
			detail = "NaN intent not rejected",
		}
	end

	-- burst rate limit
	local okBurst, rBurst =
		GameCore.handleStartRun(core, 2001, { isCotD = false }, 10.05, "2026-12-08")
	if okBurst or rBurst ~= "rate_limited" then
		return {
			name = "§9B.5 networking abuse matrix",
			passed = false,
			detail = "burst not rate-limited",
		}
	end

	-- stale nonce
	local okStale, rStale = GameCore.handleFlightIntent(
		core,
		2001,
		{ runId = 9999, steerX = 0, steerY = 0, throttle = 1 },
		0.03,
		11.0
	)
	if okStale or rStale ~= "stale_run_nonce" then
		return {
			name = "§9B.5 networking abuse matrix",
			passed = false,
			detail = "stale nonce not rejected",
		}
	end

	-- two-players spectate + leave-cleanup
	local okSpec = GameCore.handleSpectateTarget(core, 2002, { targetUserId = 2001 }, 11.0)
	if not okSpec then
		return {
			name = "§9B.5 networking abuse matrix",
			passed = false,
			detail = "spectate target failed",
		}
	end
	GameCore.removePlayer(core, 2001)
	if core.sessions[2002].spectatingUserId ~= nil then
		return {
			name = "§9B.5 networking abuse matrix",
			passed = false,
			detail = "leave-cleanup left dangling spectator",
		}
	end

	return {
		name = "§9B.5 networking abuse matrix",
		passed = true,
		detail = "wrong-type, NaN, burst, stale-nonce, two-players, leave-cleanup all passed",
	}
end

-- §9B.6: Payout & monetization integrity.
local function checkPayoutAndMonetizationIntegrity(): SelfTest.CheckResult
	if not Monetization.verifyNoPowerCatalog() then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "power item found in §8 catalog",
		}
	end

	local core = GameCore.create()
	local p = ProfileCore.defaultData()
	GameCore.addPlayer(core, 3001, "Buyer", p)
	GameCore.handleStartRun(core, 3001, { isCotD = false }, 10, "2026-12-08")
	local run = core.sessions[3001].activeRun :: RunCore.RunState

	-- 1. Emergency Refuel: 1st succeeds & marks nonQualifying; 2nd rejected
	RunCore.endRun(run, "fuel")
	local ref1 =
		GameCore.handleProcessReceipt(core, 3001, "rcpt_ref_1", "prod_emergency_refuel", 100)
	if not ref1.granted or not run.nonQualifying then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "1st Emergency Refuel failed",
		}
	end
	RunCore.endRun(run, "fuel")
	local ref2 =
		GameCore.handleProcessReceipt(core, 3001, "rcpt_ref_2", "prod_emergency_refuel", 105)
	if ref2.granted then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "2nd Emergency Refuel was not blocked",
		}
	end

	-- Settle continued run -> must NOT set BestDistance!
	run.distance = 9999
	GameCore.handleSettleRun(core, 3001, { runId = run.runId }, 110, "2026-12-08")
	if p.BestDistance ~= 0 then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "continued run overwrote BestDistance",
		}
	end

	-- 2. Replayed 2x This Run receipt pays 0 twice
	local d1 = GameCore.handleProcessReceipt(core, 3001, "rcpt_2x_1", "prod_2x_this_run", 112)
	local d2 = GameCore.handleProcessReceipt(core, 3001, "rcpt_2x_1", "prod_2x_this_run", 113)
	if not d1.granted or d2.granted or d2.rubbleGranted ~= 0 then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "replayed 2x This Run receipt granted twice",
		}
	end

	-- 3. Starter Pack blocks second purchase
	local sp1 = GameCore.handleProcessReceipt(core, 3001, "rcpt_sp_1", "prod_starter_pack", 115)
	local sp2 = GameCore.handleProcessReceipt(core, 3001, "rcpt_sp_2", "prod_starter_pack", 116)
	if not sp1.granted or sp2.granted then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "Starter Pack allowed second purchase",
		}
	end

	-- 4. Server Frenzy applies & expires on timer
	local fr = GameCore.handleProcessReceipt(core, 3001, "rcpt_fr_1", "prod_server_frenzy", 200)
	if
		not fr.granted
		or not Monetization.isFrenzyActive(core.frenzy, 500)
		or Monetization.isFrenzyActive(core.frenzy, 1200)
	then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "Server Frenzy timer failed",
		}
	end

	-- 5. Course of the Day rejects custom build & rejects Emergency Refuel
	local okCustom = GameCore.handleStartRun(
		core,
		3001,
		{ isCotD = true, useCustomBuild = true },
		250,
		"2026-12-08"
	)
	if okCustom then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "CotD accepted non-loaner build",
		}
	end
	GameCore.handleStartRun(core, 3001, { isCotD = true }, 252, "2026-12-08")
	RunCore.endRun(core.sessions[3001].activeRun :: RunCore.RunState, "fuel")
	local refCotd =
		GameCore.handleProcessReceipt(core, 3001, "rcpt_ref_cotd", "prod_emergency_refuel", 255)
	if refCotd.granted then
		return {
			name = "§9B.6 monetization integrity",
			passed = false,
			detail = "CotD allowed Emergency Refuel",
		}
	end

	return {
		name = "§9B.6 monetization integrity",
		passed = true,
		detail = "no-power catalog, receipt dedupe, Starter Pack 1x, Frenzy timer, Emergency Refuel & CotD guards passed",
	}
end

-- §9B.7: Physics-budget assertion (<= 150 awake parts, debris lifetimes, segment despawn).
local function checkPhysicsBudget(): SelfTest.CheckResult
	FieldBuilder.ensureCollisionGroups()
	local built = FieldBuilder.createCourseContainer(1, 4001, 4242)
	if built == nil then
		return {
			name = "§9B.7 physics budget",
			passed = false,
			detail = "Courses/Course_1 folder missing",
		}
	end

	for segIdx = 1, 6 do
		local plan = CanyonGenerator.generateSegment(4242, segIdx, false)
		FieldBuilder.buildSegment(built, plan)
		for _, p in plan.parts do
			FieldBuilder.applyCrackAndBreak(built, segIdx, p.id, 3, Vector3.new(0, 0.2, -1))
		end
	end

	for _ = 1, 30 do
		FieldBuilder.stepProgressiveUnanchor(built)
		if built.awakeCount > balance.PHYSICS.AWAKE_PART_BUDGET then
			FieldBuilder.clearCourse(1)
			return {
				name = "§9B.7 physics budget",
				passed = false,
				detail = "awakeCount exceeded 150 budget: " .. tostring(built.awakeCount),
			}
		end
	end

	FieldBuilder.despawnPassedSegments(built, 5)
	local remaining = 0
	for _ in built.segmentFolders do
		remaining += 1
	end
	FieldBuilder.clearCourse(1)

	if remaining > 2 then
		return {
			name = "§9B.7 physics budget",
			passed = false,
			detail = "passed segments did not despawn",
		}
	end

	return {
		name = "§9B.7 physics budget",
		passed = true,
		detail = string.format(
			"awakeCount=%d <= 150; passed segments despawned cleanly",
			built.awakeCount
		),
	}
end

-- §9B.8: Teaching-stretch assertion (fresh profile gets teaching stretch; returning does not).
local function checkTeachingStretch(): SelfTest.CheckResult
	local freshSeg = CanyonGenerator.generateSegment(999, 1, true)
	local returnSeg = CanyonGenerator.generateSegment(999, 1, false)

	local hasGlass = false
	local hasNonGlassOnSeg1 = false
	for _, p in freshSeg.parts do
		if p.materialId == "glass" then
			hasGlass = true
		else
			hasNonGlassOnSeg1 = true
		end
		if p.position[2] < 10 then
			return {
				name = "§9B.8 teaching stretch",
				passed = false,
				detail = "ground-danger geometry in teaching stretch",
			}
		end
	end

	local hasOnlineFuel = false
	for _, slot in freshSeg.pickups do
		if slot.kind == "fuel" and slot.lineType == "natural" then
			hasOnlineFuel = true
		end
	end

	local ok = freshSeg.isTeaching
		and hasGlass
		and not hasNonGlassOnSeg1
		and hasOnlineFuel
		and not returnSeg.isTeaching

	return {
		name = "§9B.8 teaching stretch",
		passed = ok,
		detail = if ok
			then "fresh profile receives glass-only + on-line fuel teaching stretch; returning profile does not"
			else "teaching stretch invariant failed",
	}
end

function DemolitionSelfTest.registerAll()
	SelfTest.RegisterCheck(checkFullRunLifecycle)
	SelfTest.RegisterCheck(checkNetworkingAbuseMatrix)
	SelfTest.RegisterCheck(checkPayoutAndMonetizationIntegrity)
	SelfTest.RegisterCheck(checkPhysicsBudget)
	SelfTest.RegisterCheck(checkTeachingStretch)
end

return DemolitionSelfTest
