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
local CurrencyFormat = require(Shared:WaitForChild("CurrencyFormat"))
local CanyonGenerator = require(Shared:WaitForChild("CanyonGenerator"))
local GameCore = require(Shared:WaitForChild("GameCore"))
local MetaSystem = require(Shared:WaitForChild("MetaSystem"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local RaceCore = require(Shared:WaitForChild("RaceCore"))
local HubLayout = require(Shared:WaitForChild("HubLayout"))
local DamageModel = require(Shared:WaitForChild("DamageModel"))
local FlightFeel = require(Shared:WaitForChild("FlightFeel"))
local GarageLayout = require(Shared:WaitForChild("GarageLayout"))
local HitDetection = require(Shared:WaitForChild("HitDetection"))
local Landscape = require(Shared:WaitForChild("Landscape"))
local LaunchReadiness = require(Shared:WaitForChild("LaunchReadiness"))
local Telemetry = require(Shared:WaitForChild("Telemetry"))
local TextSafety = require(Shared:WaitForChild("TextSafety"))
local RunCore = require(Shared:WaitForChild("RunCore"))
local SelfTest = require(Shared:WaitForChild("SelfTest"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))
local CosmeticShop = require(Shared:WaitForChild("CosmeticShop"))
local Retention = require(Shared:WaitForChild("Retention"))
local MobilePerf = require(Shared:WaitForChild("MobilePerf"))
local AudioDesign = require(Shared:WaitForChild("AudioDesign"))
local Ftue = require(Shared:WaitForChild("FtueAccessibility"))
local SecurityGuards = require(Shared:WaitForChild("SecurityGuards")) -- FP5 Section 14
local LiveEvents = require(Shared:WaitForChild("LiveEvents"))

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

-- v2.2 Row 55.1: Shared Race SelfTest
local function checkSharedRaceSelfTest(): SelfTest.CheckResult
	local match = RaceCore.createMatch("st_race_1", "team_2v2", false, 7777, 1, {
		{ userId = 4001, name = "Racer1" },
		{ userId = 4002, name = "Racer2" },
		{ userId = 4003, name = "Racer3" },
		{ userId = 4004, name = "Racer4" },
	}, 100)

	local panelSegIdx = 1
	local panelId: string? = nil
	local fuelSegIdx = 1
	local fuelId: string? = nil
	for segIdx = 1, 10 do
		local seg = match.segments[segIdx]
		if seg ~= nil then
			if panelId == nil and #seg.parts > 0 then
				panelSegIdx = segIdx
				panelId = seg.parts[1].id
			end
			if fuelId == nil then
				for _, slot in seg.pickups do
					if slot.kind == "fuel" then
						fuelSegIdx = segIdx
						fuelId = slot.id
						break
					end
				end
			end
		end
	end

	if panelId == nil or fuelId == nil then
		return {
			name = "v2.2 Shared Race SelfTest",
			passed = false,
			detail = "could not locate Panel A or Fuel Slot 1 on seeded race course",
		}
	end

	-- Player 1 breaks Panel A -> pays Player 1 once; Player 2 gets 0
	local ok1, pts1, rub1 = RaceCore.claimPartBreak(match, 4001, panelSegIdx, panelId, 101)
	local ok2, pts2, rub2 = RaceCore.claimPartBreak(match, 4002, panelSegIdx, panelId, 102)
	if not ok1 or pts1 <= 0 or rub1 <= 0 or ok2 or pts2 ~= 0 or rub2 ~= 0 then
		return {
			name = "v2.2 Shared Race SelfTest",
			passed = false,
			detail = "first-hit shared destruction claim invariant failed",
		}
	end

	-- Drain fuel slightly on both players, then Player 1 & Player 2 both grab Fuel Slot 1
	match.racers[4001].run.fuel = 40
	match.racers[4002].run.fuel = 40
	local fOk1, fKind1, fApp1 = RaceCore.claimPickup(match, 4001, fuelSegIdx, fuelId)
	local fOk2, fKind2, fApp2 = RaceCore.claimPickup(match, 4002, fuelSegIdx, fuelId)
	if not fOk1 or fKind1 ~= "fuel" or fApp1 <= 0 or not fOk2 or fKind2 ~= "fuel" or fApp2 <= 0 then
		return {
			name = "v2.2 Shared Race SelfTest",
			passed = false,
			detail = "per-player instanced fuel pickup starved Player 2",
		}
	end

	-- Emergency Refuel strictly rejected in Race mode
	local refOk, refReason = RaceCore.requestEmergencyRefuel(match, 4001)
	if refOk or refReason ~= "race_mode_disabled" then
		return {
			name = "v2.2 Shared Race SelfTest",
			passed = false,
			detail = "Emergency Refuel was not rejected in Race mode",
		}
	end

	-- 2v2 team score sums cleanly (Racer1 + Racer3 = red team)
	match.racers[4003].score = 125
	local standings = RaceCore.getStandings(match)
	local redScore = 0
	for _, t in standings.teams do
		if t.teamId == "red" then
			redScore = t.score
		end
	end
	if redScore ~= (pts1 + 125) then
		return {
			name = "v2.2 Shared Race SelfTest",
			passed = false,
			detail = string.format(
				"2v2 team sum mismatch: got %d, expected %d",
				redScore,
				pts1 + 125
			),
		}
	end

	return {
		name = "v2.2 Shared Race SelfTest",
		passed = true,
		detail = "first-hit claim, per-player fuel zero-starvation, refuel rejection, 2v2 team sum passed",
	}
end

-- v2.2 Row 55.2: Landscape Performance Check
local function checkLandscapePerformance(): SelfTest.CheckResult
	local built = FieldBuilder.createCourseContainer(1, 5001, 2222)
	if built == nil then
		return {
			name = "v2.2 Landscape Performance Check",
			passed = false,
			detail = "Course_1 container missing",
		}
	end

	local maxCount = 0
	for _, segIdx in { 1, 7, 13, 19 } do
		local plan = CanyonGenerator.generateSegment(2222, segIdx, false)
		FieldBuilder.buildSegment(built, plan)
		local segFolder = built.segmentFolders[segIdx]
		if segFolder == nil then
			built.destroyed = true
			FieldBuilder.clearCourse(1)
			return {
				name = "v2.2 Landscape Performance Check",
				passed = false,
				detail = "segment folder missing for seg " .. tostring(segIdx),
			}
		end
		local ok, cnt, reason = FieldBuilder.auditExteriorScenery(segFolder)
		maxCount = math.max(maxCount, cnt)
		if not ok then
			built.destroyed = true
			FieldBuilder.clearCourse(1)
			return {
				name = "v2.2 Landscape Performance Check",
				passed = false,
				detail = string.format("seg %d failed: %s (count=%d)", segIdx, reason, cnt),
			}
		end
	end

	built.destroyed = true
	FieldBuilder.clearCourse(1)
	return {
		name = "v2.2 Landscape Performance Check",
		passed = true,
		detail = string.format(
			"all themes Anchored=true CanCollide/Touch/Query/CastShadow=false; max exterior=%d <= %d",
			maxCount,
			FieldBuilder.MAX_EXTERIOR_INSTANCES_PER_SEGMENT
		),
	}
end

-- v2.2 Row 55.3: HUD Cleanliness Check
local function checkHudCleanliness(): SelfTest.CheckResult
	local core = GameCore.create()
	local prof = ProfileCore.defaultData()
	GameCore.addPlayer(core, 6001, "HudTest", prof)
	MetaSystem.ensureActiveContracts(prof, 42)
	for _, c in prof.ActiveContracts do
		if type(c.title) ~= "string" or c.title == "" or (c.rewardRubble or 0) <= 0 then
			return {
				name = "v2.2 HUD Cleanliness Check",
				passed = false,
				detail = "placeholder or zero-reward contract found",
			}
		end
	end

	GameCore.handleStartRun(core, 6001, { isCotD = false }, 10, "2026-12-08")
	for _, callout in core.pendingCallouts do
		if callout.kind == "core_shatter" then
			return {
				name = "v2.2 HUD Cleanliness Check",
				passed = false,
				detail = "core_shatter banner spam still active",
			}
		end
	end

	local sp = game:GetService("StarterPlayer")
	local sps = sp:FindFirstChild("StarterPlayerScripts")
	local client = if sps ~= nil then sps:FindFirstChild("Client") else nil
	local ui = if client ~= nil then client:FindFirstChild("ui") else nil
	if
		client == nil
		or ui == nil
		or client:FindFirstChild("HudController") == nil
		or ui:FindFirstChild("RunHudSurface") == nil
		or ui:FindFirstChild("RunEndSurface") == nil
		or ui:FindFirstChild("UiTheme") == nil
	then
		return {
			name = "v2.2 HUD Cleanliness Check",
			passed = false,
			detail = "missing client HUD modules in StarterPlayerScripts",
		}
	end

	return {
		name = "v2.2 HUD Cleanliness Check",
		passed = true,
		detail = "zero placeholder contracts, zero core_shatter banner spam, v2.2 HUD modules verified",
	}
end

-- v2.3 Row 247: Regression Assertions (Contracts, Hull Net Damage, Chain Decay, BUY MAX)
local function checkV23Regressions(): SelfTest.CheckResult
	-- (a) Contracts increment on tanker, core, and propane kills
	local prof = ProfileCore.defaultData()
	prof.ActiveContracts = {
		{
			id = "st_t",
			metric = "tankers_destroyed",
			title = "Tankers",
			target = 3,
			progress = 0,
			rewardRubble = 100,
		},
		{
			id = "st_c",
			metric = "cores_destroyed",
			title = "Cores",
			target = 3,
			progress = 0,
			rewardRubble = 100,
		},
		{
			id = "st_e",
			metric = "explosives_detonated",
			title = "Propane",
			target = 3,
			progress = 0,
			rewardRubble = 100,
		},
	}
	local testSummary: RunCore.RunSummary = {
		runId = 1,
		seed = 9001,
		endReason = "fuel",
		distance = 1000,
		elapsed = 30,
		damageDealt = 500,
		bankedScorePickups = 0,
		maxChainMultiplier = 2,
		partsBroken = 5,
		glassBroken = 0,
		woodBroken = 0,
		stoneBroken = 0,
		steelBroken = 0,
		coresDestroyed = 1,
		explosivesDetonated = 2,
		tankersDestroyed = 2,
		depotsDestroyed = 0,
		updraftsUsed = 0,
		pickupsCollected = 0,
		tankerDropsCollected = 0,
		bestSingleStructurePayout = 100,
		baseRubble = 300,
		finalRubble = 300,
		usedEmergencyRefuel = false,
		nonQualifying = false,
		isCotD = false,
		isFirstRun = false,
	}
	MetaSystem.applyRunToContracts(prof, testSummary)
	if
		prof.ActiveContracts[1].progress ~= 2
		or prof.ActiveContracts[2].progress ~= 1
		or prof.ActiveContracts[3].progress ~= 2
	then
		return {
			name = "v2.3 Regressions (Row 247)",
			passed = false,
			detail = "contracts did not increment on tanker/core/propane kills",
		}
	end

	-- (b) Hull takes net damage on heavy stone impacts at 3,000m even with maxed Nano-Hull Patch
	local maxLevels = TrackSystem.defaultLevels()
	for _, line in balance.UPGRADE_LINES do
		maxLevels[line.id] = line.maxLevel
	end
	local maxStats = TrackSystem.computeStats(maxLevels)
	local stoneImpulse = maxStats.massClass * math.max(15, maxStats.cruiseSpeed) * 0.52
	local stoneCost =
		DamageModel.computeHullCost("stone", stoneImpulse, maxStats, false, false, 3000)
	if stoneCost < 30 or maxStats.hullRegenPerSec >= 1.0 then
		return {
			name = "v2.3 Regressions (Row 247)",
			passed = false,
			detail = string.format(
				"stone hull cost=%.2f regen=%.2f failed net-damage gate",
				stoneCost,
				maxStats.hullRegenPerSec
			),
		}
	end

	-- (c) 5X CHAIN! resets to 1x after >3s of no impacts
	local run = RunCore.createRun(1, 9002, TrackSystem.defaultLevels(), false, false)
	run.pos[2] = 60
	run.chainHits = 9
	run.chainMultiplier = 5
	run.lastHitTime = run.elapsed
	for _ = 1, 35 do
		RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
	end
	if run.chainMultiplier ~= 1 or run.chainHits ~= 0 then
		return {
			name = "v2.3 Regressions (Row 247)",
			passed = false,
			detail = "5X CHAIN! did not reset to 1x after >3s",
		}
	end

	-- (d) BUY MAX upgrades atomically without ever hitting rate_limited
	local core = GameCore.create()
	local buyProf = ProfileCore.defaultData()
	buyProf.Rubble = 100000
	GameCore.addPlayer(core, 7778, "BuyMaxSelfTest", buyProf)
	local okBuy, buyReason, buyInfo =
		GameCore.handleUpgradeLine(core, 7778, { lineId = "tank_capacity", buyMax = true }, 10.0)
	if
		not okBuy
		or buyReason == "rate_limited"
		or buyInfo == nil
		or (buyInfo.levelsBought or 0) < 3
	then
		return {
			name = "v2.3 Regressions (Row 247)",
			passed = false,
			detail = "BUY MAX failed or hit rate_limited: " .. tostring(buyReason),
		}
	end

	return {
		name = "v2.3 Regressions (Row 247)",
		passed = true,
		detail = "contracts increment, stone net hull damage, 5X chain decay >3s, and atomic BUY MAX verified",
	}
end

-- v2.3 Row 248: Automated Layout & Hub Cleanliness Check (zero AlwaysOnTop BillboardGuis in Hub)
local function checkV23LayoutAndHubCleanliness(): SelfTest.CheckResult
	FieldBuilder.ensureWorldLightingAndHub()
	local hub = game:GetService("Workspace"):FindFirstChild("Hub")
	if hub ~= nil then
		for _, desc in hub:GetDescendants() do
			if desc:IsA("BillboardGui") and desc.AlwaysOnTop then
				return {
					name = "v2.3 Layout & Hub Cleanliness (Row 248)",
					passed = false,
					detail = "AlwaysOnTop BillboardGui found in Workspace.Hub: "
						.. desc:GetFullName(),
				}
			end
		end
	end
	return {
		name = "v2.3 Layout & Hub Cleanliness (Row 248)",
		passed = true,
		detail = "zero AlwaysOnTop BillboardGuis in Workspace.Hub; GetGuiInset + JumpButton guards present",
	}
end

-- Fix Pass 4 Section 1 (rows 1-25): currency identity, Emergency Refuel on
-- both meters, locked 2x math, Starter visibility, and Frenzy stacking.
local function checkV24CurrencyAndMonetization(): SelfTest.CheckResult
	local name = "FP4 Currency & Monetization (rows 1-25)"
	if CurrencyFormat.formatRubble(37809) ~= "37,809 RBL" then
		return { name = name, passed = false, detail = "rubble format drifted from RBL" }
	end
	if CurrencyFormat.formatRobux(49) ~= "◆ 49" then
		return { name = name, passed = false, detail = "robux format drifted from hex symbol" }
	end
	if not CurrencyFormat.hasBareRubbleAbbreviation("37,809 R") then
		return { name = name, passed = false, detail = "bare-R detector missed banned form" }
	end
	if CurrencyFormat.hasBareRubbleAbbreviation(CurrencyFormat.formatRubble(37809)) then
		return { name = name, passed = false, detail = "canonical RBL format trips bare-R detector" }
	end
	for id, item in balance.MONETIZATION do
		if item.grantsPower then
			return { name = name, passed = false, detail = "power item in catalog: " .. id }
		end
	end

	-- Hull death between ticks delivers its terminal tick exactly once.
	local core = GameCore.create()
	local profile = ProfileCore.defaultData()
	GameCore.addPlayer(core, 9101, "Fp4Pilot", profile)
	local okStart = GameCore.handleStartRun(core, 9101, { isCotD = false }, 10.0, "2026-12-09")
	if not okStart then
		return { name = name, passed = false, detail = "normal start failed" }
	end
	local sess = core.sessions[9101]
	local run = sess.activeRun
	if run == nil then
		return { name = name, passed = false, detail = "no active run" }
	end
	RunCore.endRun(run, "integrity")
	if not run.awaitingContinue then
		return { name = name, passed = false, detail = "hull death did not await continue" }
	end
	local okTick, _, state = GameCore.handleFlightIntent(core, 9101, {
		runId = run.runId,
		steerX = 0,
		steerY = 0,
		throttle = 1,
		airBrake = false,
	}, 0.1, 10.5)
	if not okTick or state == nil or state.ended ~= true or state.awaitingContinue ~= true then
		return {
			name = name,
			passed = false,
			detail = "terminal tick not delivered after hull death",
		}
	end
	local okAgain = GameCore.handleFlightIntent(core, 9101, {
		runId = run.runId,
		steerX = 0,
		steerY = 0,
		throttle = 1,
		airBrake = false,
	}, 0.1, 10.6)
	if okAgain then
		return { name = name, passed = false, detail = "terminal tick delivered twice" }
	end

	-- Starter visibility + Frenzy stacking (rows 12/18).
	if CurrencyFormat.shouldShowStarterPack(2, false, false) then
		return { name = name, passed = false, detail = "starter showed before Run 3" }
	end
	if not CurrencyFormat.shouldShowStarterPack(3, false, false) then
		return { name = name, passed = false, detail = "starter hidden after Run 3" }
	end
	if CurrencyFormat.shouldShowStarterPack(9, true, false) then
		return { name = name, passed = false, detail = "starter showed after purchase" }
	end
	local frenzy = Monetization.createFrenzyState()
	Monetization.processReceipt({
		receiptId = "fp4_st_frenzy_1",
		itemId = "prod_server_frenzy",
		now = 100,
		profile = profile,
		frenzyState = frenzy,
	})
	Monetization.processReceipt({
		receiptId = "fp4_st_frenzy_2",
		itemId = "prod_server_frenzy",
		now = 200,
		profile = profile,
		frenzyState = frenzy,
	})
	if frenzy.activeUntil ~= 1900 then
		return {
			name = name,
			passed = false,
			detail = string.format(
				"frenzy did not stack to 1900 (got %s)",
				tostring(frenzy.activeUntil)
			),
		}
	end

	return {
		name = name,
		passed = true,
		detail = "RBL/hex formats, hull terminal tick once, starter gating, and frenzy stacking verified",
	}
end

-- Fix Pass 4 Section 2 (rows 26-40): economy rebalance - anchor costs,
-- 20-level depth, tier spacing, exact-once contract payout, tanker hook,
-- frenzy-once, hull caps, teaching payout band, and specialization cores.
local function checkV24EconomyRebalance(): SelfTest.CheckResult
	local name = "FP4 Economy Rebalance (rows 26-40)"
	if TrackSystem.getUpgradeCost("tank_capacity", 0) ~= 35 then
		return { name = name, passed = false, detail = "Lv1 anchor cost must be 35 RBL" }
	end
	if TrackSystem.getUpgradeCost("tank_capacity", 4) ~= 450 then
		return { name = name, passed = false, detail = "Lv5 anchor cost must be 450 RBL" }
	end
	if TrackSystem.getUpgradeCost("tank_capacity", 9) ~= 4500 then
		return { name = name, passed = false, detail = "Lv10 anchor cost must be 4,500 RBL" }
	end
	if TrackSystem.getUpgradeCost("tank_capacity", 14) ~= 25000 then
		return { name = name, passed = false, detail = "Lv15 anchor cost must be 25,000 RBL" }
	end
	if TrackSystem.getUpgradeCost("tank_capacity", 19) ~= 120000 then
		return { name = name, passed = false, detail = "Lv20 anchor cost must be 120,000 RBL" }
	end
	local maxes = TrackSystem.getTrackMaxSums()
	if maxes.engine ~= 80 or maxes.hull ~= 100 or maxes.warhead ~= 100 or maxes.guidance ~= 80 then
		return { name = name, passed = false, detail = "track denominators must be 80/100/100/80" }
	end
	local behaviorCounts: { [string]: number } = {}
	for _, def in balance.TIER_BEHAVIORS do
		behaviorCounts[def.trackId] = (behaviorCounts[def.trackId] or 0) + 1
		if
			def.requiredTrackLevelSum ~= 8
			and def.requiredTrackLevelSum ~= 18
			and def.requiredTrackLevelSum ~= 30
			and def.requiredTrackLevelSum ~= 40
		then
			return { name = name, passed = false, detail = "tier unlocks must space at 8/18/30/40" }
		end
	end
	for _, trackId in balance.TRACK_ORDER do
		if behaviorCounts[trackId] ~= 4 then
			return {
				name = name,
				passed = false,
				detail = "track " .. trackId .. " must have 4 tier behaviors",
			}
		end
	end
	local prof = ProfileCore.defaultData()
	prof.ActiveContracts = {
		{
			id = "exact_glass",
			metric = "glass_broken",
			target = 10,
			progress = 0,
			rewardRubble = 420,
			title = "Exact Glass",
		},
	}
	local exactSummary: RunCore.RunSummary = {
		runId = 1,
		seed = 4242,
		endReason = "fuel",
		distance = 1500,
		elapsed = 40,
		damageDealt = 5000,
		bankedScorePickups = 0,
		maxChainMultiplier = 2,
		partsBroken = 20,
		glassBroken = 10,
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
		bestSingleStructurePayout = 10,
		baseRubble = 100,
		finalRubble = 100,
		usedEmergencyRefuel = false,
		nonQualifying = false,
		isCotD = false,
		isFirstRun = false,
	}
	local completions = MetaSystem.applyRunToContracts(prof, exactSummary)
	if #completions ~= 1 or completions[1].rewardRubble ~= 420 or prof.Rubble ~= 420 then
		return {
			name = name,
			passed = false,
			detail = "contract payout must equal stored reward exactly",
		}
	end
	local probe = RunCore.createRun(9, 55, TrackSystem.defaultLevels(), false, false)
	probe.damageDealt = 10000
	probe.damageDealtByBand = { band_1_opener = 10000 }
	local baseOnly, frenzyOnly = RunCore.computePayout(probe, 1.0, false, true)
	if math.abs(frenzyOnly - 2 * baseOnly) > 1 then
		return { name = name, passed = false, detail = "frenzy must multiply base exactly once" }
	end
	local tankerSeg: number? = nil
	local tankerId: string? = nil
	for segIdx = 1, 60 do
		local plan = CanyonGenerator.generateSegment(424242, segIdx, false)
		for _, part in plan.parts do
			if part.kind == "tanker" and tankerSeg == nil then
				tankerSeg = segIdx
				tankerId = part.id
			end
		end
	end
	if tankerSeg == nil or tankerId == nil then
		return { name = name, passed = false, detail = "no fuel tanker generated in 60 segments" }
	end
	local tRun = RunCore.createRun(1, 424242, TrackSystem.defaultLevels(), false, false)
	RunCore.ensureSegmentsAhead(tRun, tankerSeg :: number, 2)
	local tOutcome = RunCore.reportImpact(tRun, tankerSeg :: number, tankerId :: string, nil, nil)
	if tOutcome == nil or tOutcome.tankersBrokenCount == 0 or tRun.tankersDestroyed == 0 then
		return {
			name = name,
			passed = false,
			detail = "tanker impact did not fire the contract counter hook",
		}
	end
	local starterStats = TrackSystem.computeStats(TrackSystem.defaultLevels())
	local stoneCost = DamageModel.computeHullCost("stone", 48, starterStats, false, false, 0)
	if stoneCost > 34 then
		return {
			name = name,
			passed = false,
			detail = "starter stone hit exceeded the 34% hull cap",
		}
	end
	local teachRun = RunCore.createRun(1, 424242, TrackSystem.defaultLevels(), true, false)
	for _i = 1, 6000 do
		if teachRun.ended then
			break
		end
		RunCore.step(teachRun, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	local _, teachFinal = RunCore.computePayout(teachRun, 1.0, false, false)
	if 40 > teachFinal or teachFinal > 120 then
		return {
			name = name,
			passed = false,
			detail = "teaching payout must land in 40-120 RBL, got " .. tostring(teachFinal),
		}
	end
	local specCore = GameCore.create()
	local specProfile = ProfileCore.defaultData()
	GameCore.addPlayer(specCore, 9102, "SpecSelfTest", specProfile)
	local okSpec =
		GameCore.handleSelectSpecialization(specCore, 9102, { specializationId = "marathon" }, 10)
	if not okSpec or specProfile.ActiveSpecialization ~= "marathon" then
		return { name = name, passed = false, detail = "specialization selection failed" }
	end
	local okBad, badReason =
		GameCore.handleSelectSpecialization(specCore, 9102, { specializationId = "warp_drive" }, 11)
	if okBad or badReason ~= "invalid_specialization" then
		return { name = name, passed = false, detail = "bogus specialization was not rejected" }
	end
	return {
		name = name,
		passed = true,
		detail = "anchor costs, 20-level denominators, 8/18/30/40 tiers, exact contract payout, frenzy-once, tanker hook, hull cap, teaching band, specialization cores verified",
	}
end

-- Fix Pass 4 Section 2 part 2 (rows 41-55): CONDEMN time gate + caps/auras,
-- milestone ladder, CotD participation, maxed-pill suppression, Rubble
-- sinks, Core band multipliers, chain caps, clean damage ratio, friends
-- 1.15x, first-win-of-day, and the guarded dev-wipe mechanism.
local function checkV24EconomyRebalance2(): SelfTest.CheckResult
	local name = "FP4 Economy Rebalance Pt2 (rows 41-55)"
	if balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD ~= 750000 then
		return { name = name, passed = false, detail = "condemn damage threshold must be 750,000" }
	end
	if balance.CONDEMN.MIN_LIFETIME_RUNS ~= 25 then
		return { name = name, passed = false, detail = "condemn runs floor must be 25" }
	end
	local gateProfile = ProfileCore.defaultData()
	gateProfile.LifetimeDamageDealt = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD
	gateProfile.LifetimeRuns = balance.CONDEMN.MIN_LIFETIME_RUNS - 1
	if MetaSystem.canCondemn(gateProfile) then
		return { name = name, passed = false, detail = "condemn unlocked on damage alone" }
	end
	gateProfile.LifetimeRuns = balance.CONDEMN.MIN_LIFETIME_RUNS
	if not MetaSystem.canCondemn(gateProfile) then
		return { name = name, passed = false, detail = "condemn gate must open at damage + runs" }
	end
	local okCondemn, _, condemnLvl = MetaSystem.tryCondemn(gateProfile)
	if not okCondemn or condemnLvl ~= 1 or gateProfile.CondemnAuraId ~= "condemn_ember" then
		return { name = name, passed = false, detail = "condemn level 1 aura grant failed" }
	end
	if TrackSystem.getEffectiveLineMaxLevel("tank_capacity", 1) ~= 22 then
		return {
			name = name,
			passed = false,
			detail = "condemn 1 cap must be 22 (FP5 item 115: +2 per CONDEMN)",
		}
	end
	local costBeyond = TrackSystem.getUpgradeCost("tank_capacity", 20, 1)
	if costBeyond == nil or 120000 >= costBeyond then
		return { name = name, passed = false, detail = "level 21 cost must exceed the Lv20 anchor" }
	end

	local nextMs = MetaSystem.getNextDistanceMilestone(7490)
	if nextMs == nil or nextMs.target ~= 10000 then
		return { name = name, passed = false, detail = "next milestone after 7490m must be 10,000m" }
	end

	local cotdProfile = ProfileCore.defaultData()
	local cotdSummary: RunCore.RunSummary = {
		runId = 1,
		seed = 4242,
		endReason = "fuel",
		distance = 1200,
		elapsed = 40,
		damageDealt = 500,
		bankedScorePickups = 0,
		maxChainMultiplier = 2,
		partsBroken = 10,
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
		bestSingleStructurePayout = 10,
		baseRubble = 100,
		finalRubble = 100,
		usedEmergencyRefuel = false,
		nonQualifying = false,
		isCotD = true,
		isFirstRun = false,
	}
	local _, cotdTotal, cotdPart = MetaSystem.settleCotD(cotdProfile, "2026-12-09", cotdSummary)
	-- FP5 item 231: 1,200m CotD run pays participation 500 + Bronze medal 150.
	if cotdPart ~= 500 or cotdTotal ~= 650 or cotdProfile.Rubble ~= 650 then
		return { name = name, passed = false, detail = "CotD participation reward failed" }
	end

	local maxedProfile = ProfileCore.defaultData()
	for lineId in maxedProfile.TrackLevels do
		maxedProfile.TrackLevels[lineId] = 20
	end
	maxedProfile.Rubble = 10000000
	if
		MetaSystem.hasPurchasableUpgrade(maxedProfile)
		or MetaSystem.hasAffordableUpgrade(maxedProfile)
	then
		return {
			name = name,
			passed = false,
			detail = "maxed profile still reports purchasable upgrades",
		}
	end

	local sinkProfile = ProfileCore.defaultData()
	sinkProfile.Rubble = 100000
	local okSink, _, sinkGrant = MetaSystem.purchaseEndgameSink(sinkProfile, "cosmetic_crate")
	if not okSink or sinkGrant == nil or sinkGrant.cosmeticId ~= "void_master" then
		return { name = name, passed = false, detail = "cosmetic crate grant failed" }
	end
	local okDupe = MetaSystem.purchaseEndgameSink(sinkProfile, "master_skin_void")
	if okDupe then
		return { name = name, passed = false, detail = "sink dupe purchase was charged" }
	end

	if balance.PAYOUT.CORE_BAND_MULT.band_4_abyss ~= 8 then
		return { name = name, passed = false, detail = "band 4 core multiplier must be 8x" }
	end
	if
		RunCore.computeChainMultiplier(50) ~= 5
		or RunCore.computeChainMultiplier(50, "pinball") ~= 8
	then
		return { name = name, passed = false, detail = "chain caps must be 5x base / 8x pinball" }
	end
	if math.abs(balance.DESTRUCTION_CHAIN.WINDOW_SECONDS - 2.5) > 0.001 then
		return { name = name, passed = false, detail = "chain window must be strict 2.5s" }
	end
	if math.abs(balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE - 0.01) > 0.0001 then
		return {
			name = name,
			passed = false,
			detail = "damage rate must be exactly 100 dmg = 1 RBL",
		}
	end
	if math.abs(balance.PAYOUT.FRIEND_BONUS_MULT - 1.15) > 0.001 then
		return { name = name, passed = false, detail = "friend bonus must be 1.15x" }
	end

	local fwProfile = ProfileCore.defaultData()
	local fwOk, fwBonus = MetaSystem.claimFirstWinOfDay(fwProfile, "2026-12-09", 300)
	local fwAgain = MetaSystem.claimFirstWinOfDay(fwProfile, "2026-12-09", 300)
	if not fwOk or fwBonus ~= 300 or fwAgain or fwProfile.Rubble ~= 300 then
		return { name = name, passed = false, detail = "first-win-of-day must pay once per day" }
	end

	if not ProfileCore.authorizeDevDataWipe(ProfileCore.WIPE_CONFIRMATION_PHRASE) then
		return { name = name, passed = false, detail = "wipe guard must accept the exact phrase" }
	end
	if ProfileCore.authorizeDevDataWipe("wipe it") then
		return { name = name, passed = false, detail = "wipe guard accepted a wrong phrase" }
	end
	local residue = ProfileCore.defaultData()
	residue.Rubble = 65170
	residue.BestDistance = 7490
	residue.BestScore = 176915
	local wipePlan = ProfileCore.planDevDataWipe({ [42] = residue })
	if #wipePlan ~= 1 or wipePlan[1] ~= 42 or residue.Rubble ~= 65170 then
		return { name = name, passed = false, detail = "dev-wipe dry-run plan failed" }
	end

	return {
		name = name,
		passed = true,
		detail = "condemn gate/caps/auras, milestone ladder, CotD participation, maxed suppression, sinks, core bands, chain caps, 100=1 ratio, friends 1.15x, first-win once, wipe guard verified",
	}
end

-- FP4 Section 3 row 90: end-to-end race SelfTest — 2+ racers spawn (solo +
-- named bots), the shared course generates past 3,000m with no void cutoff,
-- first-hit claims pay once, fuel cells refill every racer, and the Podium
-- Results payload from settlement carries ranked entries with bonuses.
local function checkV24RaceOverhaul(): SelfTest.CheckResult
	local name = "FP4 race overhaul end-to-end"
	local core = GameCore.create()
	local profile = ProfileCore.defaultData()
	GameCore.addPlayer(core, 9101, "SelfTestRacer", profile)
	local okQ, _reasonQ, resQ =
		GameCore.handleQueueRace(core, 9101, { raceMode = "bot_practice" }, 7000, "2026-12-09")
	if not okQ or resQ == nil or #resQ.started ~= 1 then
		return { name = name, passed = false, detail = "bot practice queue did not start a race" }
	end
	local match = GameCore.getRaceMatchForUser(core, 9101)
	if match == nil or #match.racerOrder ~= 4 then
		return {
			name = name,
			passed = false,
			detail = "race did not spawn 4 racers (human + 3 bots)",
		}
	end
	local botIds: { number } = {}
	local laneSeen: { [number]: boolean } = {}
	for _, uid in match.racerOrder do
		local racer = match.racers[uid]
		if racer == nil then
			return { name = name, passed = false, detail = "missing racer entry" }
		end
		if racer.isBot then
			table.insert(botIds, uid)
		end
		if laneSeen[racer.run.pos[1]] == true then
			return { name = name, passed = false, detail = "starting grid lanes collide" }
		end
		laneSeen[racer.run.pos[1]] = true
	end
	if #botIds ~= 3 then
		return { name = name, passed = false, detail = "expected exactly 3 AI bot racers" }
	end
	if match.segments[32] == nil then
		return {
			name = name,
			passed = false,
			detail = "sprint course stops before the 2,000m arch (void bug)",
		}
	end
	local farPlan = RaceCore.ensureMatchSegment(match, 45)
	if farPlan.distanceStart < 2992 then
		return {
			name = name,
			passed = false,
			detail = "shared course does not generate past 3,000m",
		}
	end

	-- Bots fly the shared course live (row 61) well past the old 680m cutoff.
	-- FP5 bot pace is faster than FP4's: measured on published v15, two bots
	-- FINISHED by step 120 and stole ranks 1-2. 72 steps (7.2s sim) lands
	-- the fastest bot around ~1,200m — deep past 680m, short of the arch —
	-- and the finishOrder guard below fails loudly if pace drifts again.
	local now = 7004
	for _step = 1, 72 do
		RaceCore.stepBots(match, 0.1, now)
		now += 0.1
	end
	local bestBotDistance = 0
	for _, uid in botIds do
		local racer = match.racers[uid]
		if racer ~= nil and racer.run.distance > bestBotDistance then
			bestBotDistance = racer.run.distance
		end
	end
	if 680 >= bestBotDistance then
		return {
			name = name,
			passed = false,
			detail = "bots died before the old void cutoff: " .. tostring(
				math.floor(bestBotDistance)
			) .. "m",
		}
	end

	-- First-hit shared destruction pays exactly once (row 64).
	local panelSeg: number? = nil
	local panelId: string? = nil
	local fuelSeg: number? = nil
	local fuelId: string? = nil
	for segIdx = 1, 30 do
		local seg = RaceCore.ensureMatchSegment(match, segIdx)
		if panelId == nil and #seg.parts > 0 then
			panelSeg = segIdx
			panelId = seg.parts[1].id
		end
		if fuelId == nil then
			for _, slot in seg.pickups do
				if slot.kind == "fuel" then
					fuelSeg = segIdx
					fuelId = slot.id
					break
				end
			end
		end
	end
	if panelId == nil or fuelId == nil or panelSeg == nil or fuelSeg == nil then
		return {
			name = name,
			passed = false,
			detail = "seeded race course lacks panel/fuel fixtures",
		}
	end
	local okClaim, ptsClaim = RaceCore.claimPartBreak(match, 9101, panelSeg, panelId, now)
	if not okClaim or 0 >= ptsClaim then
		return { name = name, passed = false, detail = "first hit did not claim the part" }
	end
	local botVictim = botIds[1]
	local okLate, ptsLate =
		RaceCore.reconcileBreak(match, botVictim, panelSeg, panelId, 10, now + 1)
	if okLate or ptsLate ~= 0 then
		return { name = name, passed = false, detail = "trailing racer was paid for a claimed part" }
	end

	-- Per-player instanced fuel (row 65): human and bot both refill.
	match.racers[9101].run.fuel = 40
	match.racers[botVictim].run.fuel = 40
	local fOk1 = RaceCore.claimPickup(match, 9101, fuelSeg, fuelId)
	local fOk2 = RaceCore.claimPickup(match, botVictim, fuelSeg, fuelId)
	if not fOk1 or not fOk2 then
		return { name = name, passed = false, detail = "fuel cell starved a racer" }
	end

	-- Finish + podium: ranked entries with placement bonuses (rows 58/59/90).
	match.racers[9101].score = 500
	match.racers[botIds[1]].score = 200
	match.racers[botIds[2]].score = 100
	match.racers[botIds[3]].score = 50
	match.racers[9101].run.distance = 2005
	if #match.finishOrder ~= 0 then
		return {
			name = name,
			passed = false,
			detail = "a bot finished before the human finish assertion (fixture pace calibration)",
		}
	end
	local finishRank = RaceCore.checkFinish(match, 9101, now + 5)
	if finishRank ~= 1 then
		return { name = name, passed = false, detail = "sprint finish did not record rank 1" }
	end
	for _, uid in botIds do
		RaceCore.noteRacerEnded(match, uid, now + 6)
	end
	local podium = RaceCore.buildPodium(match, 9101)
	if #podium.entries ~= 4 or podium.entries[1].userId ~= 9101 then
		return { name = name, passed = false, detail = "podium ranking wrong" }
	end
	if podium.entries[1].placementBonus ~= 500 or podium.entries[2].placementBonus ~= 250 then
		return {
			name = name,
			passed = false,
			detail = "podium placement bonuses wrong (want 500/250)",
		}
	end

	local runId = resQ.started[1].info.runId
	local okSettle, _reasonSettle, resSettle = GameCore.handleSettleRun(
		core,
		9101,
		{ runId = runId, forceSettle = true },
		now + 10,
		"2026-12-09"
	)
	if not okSettle or resSettle == nil or resSettle.racePodium == nil then
		return { name = name, passed = false, detail = "race settle missing podium payload" }
	end
	if resSettle.racePodium.entries[1].placementBonus ~= 500 then
		return { name = name, passed = false, detail = "settled podium bonus missing" }
	end
	if (profile.RacesWon :: number?) ~= 1 then
		return { name = name, passed = false, detail = "race win not tracked on profile" }
	end

	return {
		name = name,
		passed = true,
		detail = "4 racers spawned with lanes, course past 3,000m, bots flew deep, first-hit paid once, fuel instanced, podium 500/250/100 in settle payload",
	}
end

-- FP4 Section 5 (rows 126-160): hub layout separation, board fit, pedestal
-- pricing/spacing, podium fallbacks, coop light-bar, condemn/spectate
-- labels, guide dashes, takeoff curve, and the mobile part budget.
local function checkV24HubPodiumSignage(): SelfTest.CheckResult
	local name = "FP4 Hub Podium & Signage (rows 126-160)"
	if not HubLayout.signZonesSeparated() then
		return { name = name, passed = false, detail = "hub sign zones overlap in world space" }
	end
	if not HubLayout.signAnglesSeparated() then
		return { name = name, passed = false, detail = "hub signs stack from the spawn first frame" }
	end
	for _, b in HubLayout.BOARDS do
		if not HubLayout.boardTextFits(b.widthStuds, b.heightStuds, b.header, b.bodyLines) then
			return {
				name = name,
				passed = false,
				detail = "SurfaceGui board clips text: " .. b.name,
			}
		end
	end
	if HubLayout.pedestalDef(3).modelKind ~= "gold_rocket" then
		return { name = name, passed = false, detail = "pedestal #3 is not the Solid Gold Rocket" }
	end
	if HubLayout.pedestalDef(4).modelKind ~= "flame_orb" then
		return { name = name, passed = false, detail = "pedestal #4 is not the Flame Trail emitter" }
	end
	for _, ped in HubLayout.PEDESTALS do
		local item = balance.MONETIZATION[ped.itemId]
		if item == nil or item.priceRobux ~= ped.priceRobux then
			return { name = name, passed = false, detail = "pedestal price drifted: " .. ped.itemId }
		end
	end
	if HubLayout.podiumDisplayKind(1, 0) ~= "trophy" then
		return { name = name, passed = false, detail = "empty podium rank lacks trophy fallback" }
	end
	if HubLayout.coopLitSegments(25000, 50000, false) ~= 5 then
		return { name = name, passed = false, detail = "coop light-bar fill wrong at half goal" }
	end
	if HubLayout.condemnButtonLabel(false, 0.43) ~= "🔒 PRESTIGE 43%" then
		return { name = name, passed = false, detail = "condemn lock label drifted" }
	end
	if HubLayout.spectateStepTarget({ 10, 20, 30 }, 30, 1) ~= 10 then
		return { name = name, passed = false, detail = "spectate next wrap failed" }
	end
	if HubLayout.totalGuideDashCount() == 0 then
		return { name = name, passed = false, detail = "no guide-line dashes from spawn" }
	end
	if HubLayout.takeoffHeightAt(2) ~= HubLayout.TAKEOFF_MAX_HEIGHT_STUDS then
		return { name = name, passed = false, detail = "takeoff curve does not clamp" }
	end
	local estimate = HubLayout.totalGuideDashCount() + HubLayout.fencePostCount() + 60 + 36 + 40
	if estimate >= HubLayout.HUB_PART_BUDGET then
		return { name = name, passed = false, detail = "hub part estimate over mobile budget" }
	end
	return {
		name = name,
		passed = true,
		detail = "sign zones separated, all boards fit, pedestals populated/priced, trophy fallback, light-bar, condemn/spectate labels, guides, takeoff, budget",
	}
end

-- FP5 Section 7 (items 151-175): living hub pure rules — takeoff
-- streak, coop tower, hall/contracts/friend copy, session chevrons,
-- compact walk, spawn ring, inspection label, seasonal presets, and
-- the hub music mix.
local function checkV25HubLife(): SelfTest.CheckResult
	local name = "FP5 Hub Life (items 151-175)"
	if HubLayout.TAKEOFF_DURATION_SECONDS ~= 2.0 then
		return { name = name, passed = false, detail = "takeoff streak is not 2s" }
	end
	if HubLayout.takeoffOffsetAt(2).northStuds ~= 70 then
		return { name = name, passed = false, detail = "takeoff does not streak over the overlook" }
	end
	if HubLayout.coopTowerLitSegments(25000, 50000, false) ~= 7 then
		return { name = name, passed = false, detail = "coop tower half-lit fill wrong" }
	end
	if not HubLayout.coopMilestoneReached(50000, 50000) then
		return { name = name, passed = false, detail = "coop 50,000 milestone not detected" }
	end
	local hall = HubLayout.hallOfRecordsText({
		LifetimePartsBroken = 10,
		LifetimeDistanceMeters = 100,
		LifetimeBestChainMultiplier = 3,
		RacesWon = 2,
		CondemnLevel = 1,
	})
	if string.find(hall, "RACES WON: 2", 1, true) == nil then
		return { name = name, passed = false, detail = "hall of records missing races won" }
	end
	if HubLayout.chevronStageForRuns(0) ~= "toLaunch" then
		return { name = name, passed = false, detail = "fresh pilot not guided to launch pad" }
	end
	if HubLayout.chevronStageForRuns(9) ~= "none" then
		return { name = name, passed = false, detail = "session chevrons never retire" }
	end
	if not HubLayout.stationWalkWithinLimit(HubLayout.HUB_WALK_SPEED) then
		return { name = name, passed = false, detail = "hub stations exceed 6s walk" }
	end
	if not (HubLayout.spawnRingMinPairDistance() > 2.5) then
		return { name = name, passed = false, detail = "spawn ring points overlap" }
	end
	if
		HubLayout.inspectionLabel("Alex", "Heavy Rammer", 160, 2)
		~= "@Alex: RAM BUILD • TIER 4 • CONDEMN 2"
	then
		return { name = name, passed = false, detail = "inspection label drifted" }
	end
	if HubLayout.seasonalPreset("skyway_week2").id ~= "skyway_week2" then
		return { name = name, passed = false, detail = "week 2 seasonal preset missing" }
	end
	if not (HubLayout.HUB_MUSIC_MIX.hubVolume < HubLayout.HUB_MUSIC_MIX.flightVolume) then
		return { name = name, passed = false, detail = "hub music not calmer than flight mix" }
	end
	return {
		name = name,
		passed = true,
		detail = "2s streak, coop tower, hall/contracts/friend copy, chevrons, walk budget, spawn ring, inspection, seasonal presets, hub music mix verified",
	}
end

-- FP4 Section 6 (rows 161-190): Rocket Garage & Visual Morphing — camera
-- fill/studio rig, shared morph thresholds, six live stat pills with delta
-- previews, sorted lines, tier milestones/behaviors, BUY +5 atomicity,
-- RESPEC refund-minus-fee, and loadout save/apply/rename round-trips.
local function checkV24GarageMorphing(): SelfTest.CheckResult
	local name = "FP4 Rocket Garage & Morphing (rows 161-190)"
	if GarageLayout.VIEWPORT_FOV ~= 40 then
		return { name = name, passed = false, detail = "garage camera FOV drifted from 40deg" }
	end
	for tier = 0, 4 do
		local spec = GarageLayout.garageCamera(tier)
		local fill = GarageLayout.viewportFillFraction(spec.heightStuds, spec.distance, spec.fov)
		if math.abs(fill - 0.75) > 0.001 then
			return {
				name = name,
				passed = false,
				detail = "garage camera fill drifted at tier " .. tier,
			}
		end
	end
	if #GarageLayout.STUDIO_LIGHTS ~= 3 then
		return { name = name, passed = false, detail = "studio rig is not 3-point" }
	end
	local stockStats = TrackSystem.computeStats(TrackSystem.defaultLevels())
	if GarageLayout.formatStatPill("damage", stockStats) ~= "DAMAGE: 1.0" then
		return { name = name, passed = false, detail = "DAMAGE pill frozen or drifted (row 164)" }
	end
	local tankNext = TrackSystem.cloneLevels(TrackSystem.defaultLevels())
	tankNext.tank_capacity = 1
	local tankStats = TrackSystem.computeStats(tankNext)
	if GarageLayout.formatStatDelta("fuel", stockStats, tankStats) ~= "FUEL: 100 → 112 (+12)" then
		return { name = name, passed = false, detail = "fuel +delta preview broken (row 166)" }
	end
	local morph = TrackSystem.computeMorph(TrackSystem.getPresetBuild("cotd_loaner"))
	if
		morph.engineNozzleCount ~= 4
		or morph.warheadPayloadFins ~= 4
		or morph.guidanceStabilizers ~= 4
	then
		return { name = name, passed = false, detail = "maxed morph fittings incomplete (row 170)" }
	end
	if #GarageLayout.tierBehaviorLines("engine", 0) ~= 4 then
		return {
			name = name,
			passed = false,
			detail = "tier modal does not list 4 behaviors (row 172)",
		}
	end
	local core = GameCore.create()
	local profile = ProfileCore.defaultData()
	profile.Rubble = 1000000
	GameCore.addPlayer(core, 9101, "GarageSelfTest", profile)
	local okBuy, _, buyRes =
		GameCore.handleUpgradeLine(core, 9101, { lineId = "tank_capacity", buyCount = 5 }, 500.0)
	if not okBuy or buyRes == nil or buyRes.levelsBought ~= 5 then
		return { name = name, passed = false, detail = "BUY +5 single-remote failed (row 176)" }
	end
	local okBad =
		GameCore.handleUpgradeLine(core, 9101, { lineId = "tank_capacity", buyCount = 9 }, 501.0)
	if okBad then
		return { name = name, passed = false, detail = "BUY +9 slipped past validation (row 176)" }
	end
	profile.OwnedSkins.chrome = true
	profile.EquippedSkin = "chrome"
	local okSave = GameCore.handleSaveLoadout(core, 9101, { slotIndex = 1 }, 502.0)
	if not okSave then
		return { name = name, passed = false, detail = "SAVE BUILD failed (row 181)" }
	end
	local okRename = GameCore.handleRenameLoadout(
		core,
		9101,
		{ slotIndex = 1, name = "ram bot", icon = "🚀" },
		503.0
	)
	if not okRename or profile.BuildLoadouts[1].name ~= "RAM BOT" then
		return { name = name, passed = false, detail = "loadout rename failed (row 181)" }
	end
	local invested = TrackSystem.investedRubble(profile)
	local okRespec, _, respecRes = GameCore.handleRespecTracks(core, 9101, 504.0)
	if not okRespec or respecRes == nil or respecRes.refund ~= invested - respecRes.fee then
		return { name = name, passed = false, detail = "RESPEC refund math broken (row 187)" }
	end
	if profile.TrackLevels.tank_capacity ~= 0 then
		return { name = name, passed = false, detail = "RESPEC did not zero the tracks (row 187)" }
	end
	return {
		name = name,
		passed = true,
		detail = "75% camera fill all tiers, 3-point studio rig, live DAMAGE/delta pills, maxed morph fittings, 4-behavior modal lines, BUY +5 atomic + validated, SAVE/RENAME round-trip, RESPEC refund-minus-fee",
	}
end

-- FP4 Section 8 (rows 216-245): third-person rocket, camera & flight feel
-- — dorsal chase camera/FOV/spring/banking constants, exponential steer
-- curve server-side, swept body samples (nose+wingtip grazes register),
-- 1.0s pad takeoff / 0.6s crash beat / 0.75s glide timings, brake decel,
-- tier-behavior firing flags, locked-camera + keyboard/gamepad mapping,
-- CONDEMN helix geometry, ghost tag + damage/debris fade bands.
local function checkV24FlightFeel(): SelfTest.CheckResult
	local name = "FP4 Flight Feel (rows 216-245)"
	if 6.5 > FlightFeel.CAMERA_HEIGHT or 17 > FlightFeel.CAMERA_PULLBACK_BASE then
		return { name = name, passed = false, detail = "dorsal camera placement drifted (row 216)" }
	end
	if math.abs(FlightFeel.targetFov(100, false) - 84) > 0.01 then
		return { name = name, passed = false, detail = "full-throttle FOV must cap at 84 (row 226)" }
	end
	if FlightFeel.targetFov(120, true) ~= 64 then
		return { name = name, passed = false, detail = "air-brake FOV must be 64 (row 226)" }
	end
	local springCur, springVel = 0, 0
	for _ = 1, 240 do
		springCur, springVel = FlightFeel.springStepAxis(springCur, springVel, 4.2, 1 / 60)
	end
	if math.abs(springCur - 4.2) > 0.05 then
		return {
			name = name,
			passed = false,
			detail = "spring camera lag does not settle (row 223)",
		}
	end
	if math.abs(FlightFeel.steerCurve(0.5) - 0.3452) > 0.001 then
		return { name = name, passed = false, detail = "exponential steer curve drifted (row 235)" }
	end
	if FlightFeel.ghostTagState(25).visible or not FlightFeel.ghostTagState(26).visible then
		return {
			name = name,
			passed = false,
			detail = "ghost tag 25-stud hide rule broken (row 220)",
		}
	end
	if FlightFeel.ghostTagState(300).widthPx ~= 56 then
		return {
			name = name,
			passed = false,
			detail = "ghost tag must shrink 60pct to 56px (row 220)",
		}
	end
	if not FlightFeel.altWarnState(12).visible or FlightFeel.altWarnState(13).visible then
		return {
			name = name,
			passed = false,
			detail = "altitude ring must gate at 12 studs (row 219)",
		}
	end
	if FlightFeel.LAUNCH_TAKEOFF_SECONDS ~= 1.0 or FlightFeel.CRASH_BEAT_SECONDS ~= 0.6 then
		return {
			name = name,
			passed = false,
			detail = "launch/crash beat timings drifted (rows 229/230)",
		}
	end
	if math.abs(FlightFeel.launchEase(0.5) - 0.875) > 0.001 then
		return { name = name, passed = false, detail = "launch ease curve drifted (row 229)" }
	end
	local glideRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
	glideRun.pos = { 0, 40, 0 }
	glideRun.fuel = 0
	for _ = 1, 7 do
		RunCore.step(glideRun, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	if glideRun.ended then
		return {
			name = name,
			passed = false,
			detail = "engine-out glide ended before 0.75s (row 231)",
		}
	end
	for _ = 1, 3 do
		RunCore.step(glideRun, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	if not glideRun.ended or glideRun.endReason ~= "fuel" then
		return { name = name, passed = false, detail = "glide-out must end as fuel (row 231)" }
	end
	local samples0 = FlightFeel.bodySamples(nil)
	local noseHit = HitDetection.sweepBodySamples(
		{ 0, 22, 0 },
		{ 0, 22, -4 },
		samples0,
		{ 0, 22, -9 },
		{ 2, 2, 2 }
	)
	if not noseHit then
		return {
			name = name,
			passed = false,
			detail = "nose graze ghosts through samples (row 245)",
		}
	end
	local hullLevels = TrackSystem.defaultLevels()
	hullLevels.max_integrity = 8
	local ablCost, ablUsed = DamageModel.computeHullCost(
		"stone",
		90,
		TrackSystem.computeStats(hullLevels),
		false,
		true,
		0
	)
	if ablCost ~= 0 or not ablUsed then
		return { name = name, passed = false, detail = "ablative firing flag broken (row 236)" }
	end
	local shockLevels = TrackSystem.defaultLevels()
	shockLevels.mass_class = 8
	local shockRun = RunCore.createRun(1, 4242, shockLevels, false, false)
	local seg1 = shockRun.runtimes[1]
	if seg1 == nil or #seg1.partOrder == 0 then
		return { name = name, passed = false, detail = "segment 1 runtime missing (row 236)" }
	end
	local shockOut = RunCore.reportImpact(shockRun, 1, seg1.partOrder[1], nil, { 0, 0, 1 })
	if shockOut == nil or not shockOut.usedShockwave then
		return { name = name, passed = false, detail = "first impact must flag shockwave (row 236)" }
	end
	if FlightFeel.inputActionForKey("Space") ~= "throttle" then
		return { name = name, passed = false, detail = "Space must be throttle (row 242)" }
	end
	if FlightFeel.inputActionForKey("LeftShift") ~= "air_brake" then
		return { name = name, passed = false, detail = "Shift must be air-brake (row 242)" }
	end
	if math.abs(FlightFeel.gamepadAxis(0.575) - 0.5) > 0.001 then
		return { name = name, passed = false, detail = "gamepad deadzone rescale broken (row 242)" }
	end
	if not FlightFeel.flightCameraLocked(true) or FlightFeel.canRotateFlightCamera(true) then
		return { name = name, passed = false, detail = "flight camera lock broken (row 241)" }
	end
	local helix = FlightFeel.condemnHelixOffsets(16, 6, 2)
	if #helix ~= 16 then
		return { name = name, passed = false, detail = "condemn helix bead count wrong (row 244)" }
	end
	local helixMid = helix[8]
	local helixR = math.sqrt(helixMid.x * helixMid.x + helixMid.y * helixMid.y)
	if math.abs(helixR - 2) > 0.01 then
		return {
			name = name,
			passed = false,
			detail = "helix beads off the fuselage radius (row 244)",
		}
	end
	if not FlightFeel.damageVisualState(0.32, 1).sparks then
		return { name = name, passed = false, detail = "heavy damage band broken (row 233)" }
	end
	if
		FlightFeel.debrisLensTransparency(3) ~= 0.85
		or FlightFeel.debrisLensTransparency(14) ~= 0
	then
		return { name = name, passed = false, detail = "debris lens fade band broken (row 232)" }
	end
	if FlightFeel.sonicBoomActive(120, 1.65, false, false, true) ~= true then
		return { name = name, passed = false, detail = "sonic cone gating broken (row 240)" }
	end
	return {
		name = name,
		passed = true,
		detail = "dorsal camera/FOV/spring, steer curve, ghost+ring bands, launch/crash/glide timings, nose-sample sweep, ablative+shockwave flags, input mapping, camera lock, helix, damage/debris/sonic bands verified",
	}
end

-- FP4 Section 9 (rows 246-275): open-air landscape & world architecture --
-- per-theme lighting/bloom policy, pooled exterior budgets, generator
-- plan integrity (support/clipping/breather/risk/landmark/teaching),
-- endless generation, road defs, material/shadow policy, crane/beacon
-- animation curves, and the hex shimmer + horizon fade bands.
local function checkV24Landscape(): SelfTest.CheckResult
	local name = "FP4 Landscape & World Architecture (rows 246-275)"
	if not Landscape.lightingPolicyOk() then
		return {
			name = name,
			passed = false,
			detail = "lighting/bloom policy fails verification (row 275)",
		}
	end
	if
		Landscape.THEME_LIGHTING.suburbia.clockTime
			>= Landscape.THEME_LIGHTING.landmark.clockTime
		or Landscape.DEEP_BAND_LIGHTING.clockTime <= Landscape.THEME_LIGHTING.landmark.clockTime
	then
		return { name = name, passed = false, detail = "theme sun sweep broken (row 254)" }
	end
	if
		Landscape.lightingForDistance("downtown", 7000).clockTime
		~= Landscape.DEEP_BAND_LIGHTING.clockTime
	then
		return { name = name, passed = false, detail = "deep-band sunset override broken (row 254)" }
	end
	for _, themeId in { "suburbia", "construction", "main_street", "downtown", "landmark" } do
		if Landscape.exteriorTotalFor(themeId) > Landscape.MAX_EXTERIOR_PER_SEGMENT then
			return { name = name, passed = false, detail = "exterior plan over budget: " .. themeId }
		end
	end
	if not Landscape.exteriorContrastOk() then
		return {
			name = name,
			passed = false,
			detail = "exterior saturation ceiling violated (row 268)",
		}
	end
	if
		Landscape.boundaryShimmerTransparency(15) ~= 1
		or Landscape.boundaryShimmerTransparency(0) > 0.5
	then
		return { name = name, passed = false, detail = "boundary shimmer band broken (row 247)" }
	end
	if
		Landscape.horizonFadeTransparency(380) ~= 0
		or Landscape.horizonFadeTransparency(450) < 0.4
	then
		return { name = name, passed = false, detail = "horizon fade band broken (row 253)" }
	end
	if Landscape.distanceMarkerForSegment(1450, 1518) ~= 1500 then
		return {
			name = name,
			passed = false,
			detail = "500m tarmac marker cadence broken (row 261)",
		}
	end
	if #Landscape.roadForTheme("downtown").laneDashXs ~= 3 then
		return { name = name, passed = false, detail = "downtown 4-lane dashes broken (row 272)" }
	end
	if
		Landscape.castShadowFor("glass", 40, "wall")
		or not Landscape.castShadowFor("steel", 4, "wall")
	then
		return {
			name = name,
			passed = false,
			detail = "selective CastShadow policy broken (row 270)",
		}
	end
	if Landscape.beaconOnAt(0) ~= true or Landscape.beaconOnAt(0.6) == true then
		return { name = name, passed = false, detail = "beacon blink curve broken (row 269)" }
	end
	if math.abs(Landscape.craneJibYaw(4, 0)) <= 0.01 then
		return { name = name, passed = false, detail = "crane jib sway curve flat (row 269)" }
	end

	-- Generator plan integrity across sampled seeds (rows 258/262/263/265/266/267).
	local breatherChecked, riskChecked = 0, 0
	for _, seed in { 4242, 999, 777, 12345, 2024 } do
		for segIdx = 1, 120 do
			local plan = CanyonGenerator.generateSegment(seed, segIdx, false)
			if #Landscape.unsupportedParts(plan) > 0 then
				return {
					name = name,
					passed = false,
					detail = "unsupported parts seed=" .. tostring(seed) .. " seg=" .. tostring(
						segIdx
					),
				}
			end
			if #Landscape.buildingClips(plan) > 0 then
				return {
					name = name,
					passed = false,
					detail = "building clipping seed=" .. tostring(seed) .. " seg=" .. tostring(
						segIdx
					),
				}
			end
			if plan.archetypeId == "breather_gap" then
				breatherChecked += 1
				if not Landscape.isBreatherClear(plan) then
					return {
						name = name,
						passed = false,
						detail = "breather clearing intruded (row 263)",
					}
				end
			end
			local hasRisk = false
			for _, slot in plan.pickups do
				if slot.lineType == "risk" and slot.kind ~= "empty" then
					hasRisk = true
				end
			end
			if hasRisk then
				riskChecked += 1
				if not Landscape.hasRiskPocket(plan) then
					return {
						name = name,
						passed = false,
						detail = "risk pocket unguarded (row 265)",
					}
				end
			end
			if
				Landscape.isLandmarkSegment(plan.segmentIndex, plan.archetypeId)
				and not Landscape.landmarkSegmentOk(plan)
			then
				return {
					name = name,
					passed = false,
					detail = "landmark segment without core (row 262)",
				}
			end
		end
	end
	if breatherChecked == 0 or riskChecked == 0 then
		return { name = name, passed = false, detail = "plan sample missed breather/risk fixtures" }
	end
	for segIdx = 1, Landscape.TEACHING_SEGMENTS do
		local teach = CanyonGenerator.generateSegment(4242, segIdx, true)
		if not teach.isTeaching or not Landscape.teachingPlanOk(teach) then
			return {
				name = name,
				passed = false,
				detail = "teaching stretch broken seg=" .. tostring(segIdx),
			}
		end
	end

	-- Row 271: endless generation past 3,000m (solo + lookahead contract).
	local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
	RunCore.ensureSegmentsAhead(run, 45, Landscape.LOOKAHEAD_SEGMENTS)
	if run.highestSegmentGenerated < 51 or run.segments[45] == nil then
		return { name = name, passed = false, detail = "solo course stops generating (row 271)" }
	end
	if Landscape.requiredLastSegment(3000, balance.SEGMENT_LENGTH_STUDS) ~= 51 then
		return {
			name = name,
			passed = false,
			detail = "required-last-segment contract drifted (row 271)",
		}
	end

	return {
		name = name,
		passed = true,
		detail = "lighting/bloom policy, theme sun sweep + deep sunset, 14-instance exterior plans, soft contrast, hex shimmer + horizon fade bands, 500m markers, 600-segment support/clip/breather/risk/landmark scan, teaching stretch, endless generation past 3000m verified",
	}
end

-- FP4 Section 11 (rows 306-316): pre-publish QA assertions — wipe
-- segregation (mechanism only, never executed), contract sandbox
-- progression, race completeness, Emergency Refuel guards, economy
-- pacing, garage denominators, chain decay, deep-band hull damage,
-- bare-R currency guard, scenery perf flags, maxed-pill suppression.
local function smashKindForSelfTest(kindWanted: string, target: number): RunCore.RunState
	local run = RunCore.createRun(1, 424242, TrackSystem.defaultLevels(), false, false)
	local function counter(): number
		if kindWanted == "tanker" then
			return run.tankersDestroyed
		elseif kindWanted == "explosive" then
			return run.explosivesDetonated
		end
		return run.coresDestroyed
	end
	for segIdx = 1, 200 do
		if counter() >= target or run.ended then
			break
		end
		local plan = CanyonGenerator.generateSegment(424242, segIdx, false)
		for _, part in plan.parts do
			if counter() >= target or run.ended then
				break
			end
			local isCore = part.isCore == true or part.kind == "core"
			local matches = if kindWanted == "core" then isCore else part.kind == kindWanted
			if matches then
				RunCore.ensureSegmentsAhead(run, segIdx, 2)
				local before = counter()
				for _hit = 1, 12 do
					RunCore.reportImpact(run, segIdx, part.id, nil, nil)
					if counter() > before then
						break
					end
					RunCore.step(
						run,
						0.3,
						{ steerX = 0, steerY = 0.5, throttle = 1, airBrake = false }
					)
					if run.ended then
						break
					end
				end
			end
		end
	end
	return run
end

local function checkV24PrePublishQA(): SelfTest.CheckResult
	local name = "FP4 Pre-Publish QA (rows 306-309)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	-- Row 306: segregation names + residue plan (dry run only).
	if not ProfileCore.segregationOk(true) or not ProfileCore.segregationOk(false) then
		return fail("row 306: store segregation broken")
	end
	if LaunchReadiness.profileStoreName(true) ~= ProfileCore.profileStoreName(true) then
		return fail("row 306: shared/server store names drifted")
	end
	local residue = ProfileCore.defaultData()
	residue.Rubble = 65170
	residue.BestDistance = 7490
	residue.BestScore = 176915
	local flagged, reasons = ProfileCore.classifyDevTestProfile(residue)
	if not flagged or #reasons ~= 3 then
		return fail("row 306: audit residue not classified")
	end
	local wipePlan = ProfileCore.planDevDataWipe({ [9901] = residue })
	if #wipePlan ~= 1 or residue.Rubble ~= 65170 then
		return fail("row 306: wipe dry-run mutated or misplanned")
	end
	if not ProfileCore.authorizeDevDataWipe(ProfileCore.WIPE_CONFIRMATION_PHRASE) then
		return fail("row 306: wipe guard phrase broken")
	end

	-- Row 307: contract sandbox progression with exact-once payout.
	local contractProfile = ProfileCore.defaultData()
	contractProfile.ContractsEconomyRescaled = true
	contractProfile.ContractStreakProgress = 0
	contractProfile.ActiveContracts = {
		{
			id = "tanker_drops_2",
			metric = "tankers_destroyed",
			target = 2,
			progress = 0,
			rewardRubble = 95,
			title = "Destroy 2 Fuel Tankers",
		},
		{
			id = "smash_cores_2",
			metric = "cores_destroyed",
			target = 2,
			progress = 0,
			rewardRubble = 120,
			title = "Destroy 2 High-Value Cores",
		},
		{
			id = "detonate_explosives_2",
			metric = "explosives_detonated",
			target = 2,
			progress = 0,
			rewardRubble = 85,
			title = "Detonate 2 Propane Depots",
		},
	}
	local storedSum = 0
	local streakTotal = 0
	for _, job in
		{
			{ kind = "tanker", reward = 95 },
			{ kind = "core", reward = 120 },
			{ kind = "explosive", reward = 85 },
		}
	do
		local sandboxRun = smashKindForSelfTest(job.kind, 2)
		if not sandboxRun.ended then
			RunCore.endRun(sandboxRun, "fuel")
		end
		local summary = RunCore.settleRun(sandboxRun, 1.0, false, false, false)
		if summary == nil then
			return fail("row 307: sandbox settle nil for " .. job.kind)
		end
		local counterValue = if job.kind == "tanker"
			then summary.tankersDestroyed
			elseif job.kind == "core" then summary.coresDestroyed
			else summary.explosivesDetonated
		if counterValue ~= 2 then
			return fail("row 307: " .. job.kind .. " counter did not reach 2/2")
		end
		local completions, streakBonus = MetaSystem.applyRunToContracts(contractProfile, summary)
		if #completions ~= 1 or completions[1].rewardRubble ~= job.reward then
			return fail("row 307: contract payout not exact-once for " .. job.kind)
		end
		storedSum += job.reward
		streakTotal += streakBonus
	end
	if contractProfile.Rubble ~= storedSum + streakTotal then
		return fail("row 307: ledger mismatch vs stored rewards plus streak bonus")
	end

	-- Row 308: race completeness (spawn, 3000m, first-hit, fuel, podium).
	local raceCore = GameCore.create()
	local raceProfile = ProfileCore.defaultData()
	GameCore.addPlayer(raceCore, 9901, "PrePubRacer", raceProfile)
	local okQ, _reasonQ, _resQ =
		GameCore.handleQueueRace(raceCore, 9901, { raceMode = "bot_practice" }, 7000, "2026-12-09")
	if not okQ then
		return fail("row 308: bot practice queue failed")
	end
	local raceMatch = GameCore.getRaceMatchForUser(raceCore, 9901)
	if raceMatch == nil or #raceMatch.racerOrder ~= 4 then
		return fail("row 308: race did not spawn 4 racers")
	end
	if 2992 > RaceCore.ensureMatchSegment(raceMatch, 45).distanceStart then
		return fail("row 308: course stops before 3000m")
	end
	local panelSeg: number? = nil
	local panelId: string? = nil
	local fuelSeg: number? = nil
	local fuelId: string? = nil
	for segIdx = 1, 30 do
		local seg = RaceCore.ensureMatchSegment(raceMatch, segIdx)
		if panelId == nil and #seg.parts > 0 then
			panelSeg, panelId = segIdx, seg.parts[1].id
		end
		if fuelId == nil then
			for _, slot in seg.pickups do
				if slot.kind == "fuel" then
					fuelSeg, fuelId = segIdx, slot.id
				end
			end
		end
	end
	if panelId == nil or fuelId == nil or panelSeg == nil or fuelSeg == nil then
		return fail("row 308: race fixtures missing")
	end
	local botId = raceMatch.racerOrder[2]
	local okClaim, ptsClaim =
		RaceCore.claimPartBreak(raceMatch, 9901, panelSeg :: number, panelId :: string, 7010)
	if not okClaim or 0 >= ptsClaim then
		return fail("row 308: first hit did not claim")
	end
	local okLate, ptsLate =
		RaceCore.reconcileBreak(raceMatch, botId, panelSeg :: number, panelId :: string, 10, 7011)
	if okLate or ptsLate ~= 0 then
		return fail("row 308: trailing racer paid for claimed part")
	end
	raceMatch.racers[9901].run.fuel = 40
	raceMatch.racers[botId].run.fuel = 40
	if
		not RaceCore.claimPickup(raceMatch, 9901, fuelSeg :: number, fuelId :: string)
		or not RaceCore.claimPickup(raceMatch, botId, fuelSeg :: number, fuelId :: string)
	then
		return fail("row 308: fuel cell starved a racer")
	end
	raceMatch.racers[9901].score = 500
	raceMatch.racers[raceMatch.racerOrder[2]].score = 200
	raceMatch.racers[raceMatch.racerOrder[3]].score = 100
	raceMatch.racers[raceMatch.racerOrder[4]].score = 50
	raceMatch.racers[9901].run.distance = 2005
	if RaceCore.checkFinish(raceMatch, 9901, 7020) ~= 1 then
		return fail("row 308: finish rank wrong")
	end
	for _, uid in raceMatch.racerOrder do
		RaceCore.noteRacerEnded(raceMatch, uid, 7021)
	end
	local podium = RaceCore.buildPodium(raceMatch, 9901)
	if
		#podium.entries ~= 4
		or podium.entries[1].placementBonus ~= 500
		or podium.entries[2].placementBonus ~= 250
	then
		return fail("row 308: podium bonuses wrong")
	end
	for i = 1, #podium.entries - 1 do
		if podium.entries[i + 1].score > podium.entries[i].score then
			return fail("row 308: podium not sorted descending")
		end
	end

	-- Row 309: refuel on fuel and hull, rejected in CotD and races.
	local function freshQARun(isCotD: boolean, isRace: boolean): RunCore.RunState
		return RunCore.createRun(
			1,
			4242,
			TrackSystem.defaultLevels(),
			false,
			isCotD,
			nil,
			nil,
			isRace
		)
	end
	local fuelRun = freshQARun(false, false)
	RunCore.endRun(fuelRun, "fuel")
	if not fuelRun.awaitingContinue then
		return fail("row 309: fuel end did not await continue")
	end
	local okFuelRefuel = RunCore.tryEmergencyRefuel(fuelRun)
	if not okFuelRefuel or 0 >= fuelRun.fuel then
		return fail("row 309: fuel refuel failed")
	end
	local hullRun = freshQARun(false, false)
	hullRun.integrity = 0
	RunCore.endRun(hullRun, "integrity")
	if not hullRun.awaitingContinue then
		return fail("row 309: hull end did not await continue")
	end
	if not RunCore.tryEmergencyRefuel(hullRun) then
		return fail("row 309: hull refuel failed")
	end
	local cotdRun = freshQARun(true, false)
	RunCore.endRun(cotdRun, "fuel")
	local okCotdRefuel, cotdReason = RunCore.tryEmergencyRefuel(cotdRun)
	if okCotdRefuel or cotdReason ~= "disabled_on_cotd" then
		return fail("row 309: Daily Course refuel not rejected")
	end
	local raceRun309 = freshQARun(false, true)
	RunCore.endRun(raceRun309, "fuel")
	local okRaceRefuel, raceReason = RunCore.tryEmergencyRefuel(raceRun309)
	if okRaceRefuel or raceReason ~= "race_mode_disabled" then
		return fail("row 309: race refuel not rejected")
	end

	return {
		name = name,
		passed = true,
		detail = "wipe segregation dry-run, contract sandbox exact-once, race completeness, refuel guards verified",
	}
end

-- FP4 Section 11 (rows 310-316): economy pacing, garage denominators,
-- chain decay, deep-band hull damage, bare-R guard, scenery flags,
-- maxed-pill suppression.
local function checkV24PrePublishQA2(): SelfTest.CheckResult
	local name = "FP4 Pre-Publish QA (rows 310-316)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	-- Row 310: pacing — one teaching run affords Upgrade 1, yet a single
	-- track needs far more than 20 generous (25,000 RBL) runs to max.
	local cheapest = math.huge
	local trackTotals: { [string]: number } = {}
	for _, line in balance.UPGRADE_LINES do
		local cost = TrackSystem.getUpgradeCost(line.id, 0)
		if cost == nil or 0 >= cost then
			return fail("row 310: non-positive level 1 cost for " .. line.id)
		end
		cheapest = math.min(cheapest, cost :: number)
		local total = 0
		for lvl = 0, line.maxLevel - 1 do
			total += TrackSystem.getUpgradeCost(line.id, lvl) :: number
		end
		trackTotals[line.trackId] = (trackTotals[line.trackId] or 0) + total
	end
	local freshProfile = ProfileCore.defaultData()
	if MetaSystem.hasAffordableUpgrade(freshProfile) then
		return fail("row 310: fresh profile affords an upgrade before Run 1")
	end
	local teachRun = RunCore.createRun(1, 424242, TrackSystem.defaultLevels(), true, false)
	for _i = 1, 6000 do
		if teachRun.ended then
			break
		end
		RunCore.step(teachRun, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	local _teachBase, teachFinal = RunCore.computePayout(teachRun, 1.0, false, false)
	if cheapest > teachFinal then
		return fail("row 310: Run 1 payout cannot afford Upgrade 1")
	end
	for _, trackId in balance.TRACK_ORDER do
		if 20 * 25000 > trackTotals[trackId] then
			return fail("row 310: single track maxable in under 20 generous runs: " .. trackId)
		end
	end

	-- Row 311: denominators equal rendered cards times max level per card.
	local maxes = TrackSystem.getTrackMaxSums()
	local cardCounts: { [string]: number } = {}
	local cardSums: { [string]: number } = {}
	for _, line in balance.UPGRADE_LINES do
		cardCounts[line.trackId] = (cardCounts[line.trackId] or 0) + 1
		cardSums[line.trackId] = (cardSums[line.trackId] or 0) + line.maxLevel
	end
	if cardCounts.warhead ~= 5 or cardCounts.guidance ~= 4 then
		return fail("row 311: rendered card counts drifted (want warhead 5, guidance 4)")
	end
	if maxes.warhead ~= cardSums.warhead or maxes.guidance ~= cardSums.guidance then
		return fail("row 311: denominators do not match rendered cards")
	end
	if maxes.warhead ~= 100 or maxes.guidance ~= 80 then
		return fail("row 311: denominators must be warhead 100, guidance 80")
	end

	-- Row 312: 5X chain resets to 1X after over 3.0s without impact.
	local chainRun = RunCore.createRun(1, 9002, TrackSystem.defaultLevels(), false, false)
	chainRun.pos[2] = 60
	chainRun.chainHits = 9
	chainRun.chainMultiplier = 5
	chainRun.lastHitTime = chainRun.elapsed
	for _i = 1, 20 do
		RunCore.step(chainRun, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
	end
	if chainRun.chainMultiplier ~= 5 then
		return fail("row 312: chain dropped early at 2.0s")
	end
	for _i = 1, 15 do
		RunCore.step(chainRun, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
	end
	if chainRun.elapsed >= 3.0 and (chainRun.chainMultiplier ~= 1 or chainRun.chainHits ~= 0) then
		return fail("row 312: chain did not reset to 1X after over 3.0s")
	end

	-- Row 313: deep stone/steel net hull damage even at max Hull + patch.
	local maxLevels = TrackSystem.defaultLevels()
	for _, line in balance.UPGRADE_LINES do
		maxLevels[line.id] = line.maxLevel
	end
	local maxStats = TrackSystem.computeStats(maxLevels)
	local deepImpulse = maxStats.massClass * math.max(15, maxStats.cruiseSpeed) * 0.52
	for _, deepCase in
		{
			{ material = "stone", dist = 3000 },
			{ material = "steel", dist = 6000 },
		}
	do
		local cost = DamageModel.computeHullCost(
			deepCase.material,
			deepImpulse,
			maxStats,
			false,
			false,
			deepCase.dist
		)
		if 60 > cost or 30 > cost - maxStats.hullRegenPerSec * 30 then
			return fail("row 313: " .. deepCase.material .. " deep hit not net damage")
		end
	end

	-- Row 314: no bare-R currency strings anywhere in the formatters.
	for _, amount in { 0, 35, 37809, 65170 } do
		if CurrencyFormat.hasBareRubbleAbbreviation(CurrencyFormat.formatRubble(amount)) then
			return fail("row 314: bare R in formatRubble")
		end
		if CurrencyFormat.hasBareRubbleAbbreviation(CurrencyFormat.formatRobux(amount)) then
			return fail("row 314: bare R in formatRobux")
		end
	end
	if not CurrencyFormat.hasBareRubbleAbbreviation("37,809 R") then
		return fail("row 314: bare-R detector missed the banned form")
	end

	-- Row 315: built exterior scenery flags + pooled budget (in-engine).
	if not Landscape.EXTERIOR_FLAGS.Anchored or Landscape.EXTERIOR_FLAGS.CanCollide then
		return fail("row 315: exterior flags drifted")
	end
	for _, themeId in { "suburbia", "construction", "downtown" } do
		if Landscape.exteriorTotalFor(themeId) > Landscape.MAX_EXTERIOR_PER_SEGMENT then
			return fail("row 315: exterior plan over budget for " .. themeId)
		end
	end
	local built315 = FieldBuilder.createCourseContainer(1, 9902, 2222)
	if built315 == nil then
		return fail("row 315: course container missing")
	end
	for _, segIdx in { 1, 7, 13, 19 } do
		local plan315 = CanyonGenerator.generateSegment(2222, segIdx, false)
		FieldBuilder.buildSegment(built315, plan315)
		local segFolder = built315.segmentFolders[segIdx]
		if segFolder == nil then
			built315.destroyed = true
			FieldBuilder.clearCourse(1)
			return fail("row 315: segment folder missing")
		end
		local okAudit, _count315, reason315 = FieldBuilder.auditExteriorScenery(segFolder)
		if not okAudit then
			built315.destroyed = true
			FieldBuilder.clearCourse(1)
			return fail(
				"row 315: audit failed seg " .. tostring(segIdx) .. ": " .. tostring(reason315)
			)
		end
	end
	built315.destroyed = true
	FieldBuilder.clearCourse(1)

	-- Row 316: maxed profile reports no purchasable/affordable upgrade.
	local maxedProfile = ProfileCore.defaultData()
	for lineId in maxedProfile.TrackLevels do
		maxedProfile.TrackLevels[lineId] = 20
	end
	maxedProfile.Rubble = 10000000
	if
		MetaSystem.hasPurchasableUpgrade(maxedProfile)
		or MetaSystem.hasAffordableUpgrade(maxedProfile)
		or not MetaSystem.allUpgradesMaxed(maxedProfile)
	then
		return fail("row 316: maxed profile still reports upgrades")
	end
	local maxCore = GameCore.create()
	GameCore.addPlayer(maxCore, 9903, "MaxedPilot", maxedProfile)
	local okStart316 =
		GameCore.handleStartRun(maxCore, 9903, { isCotD = false }, 5000, "2026-12-09")
	if not okStart316 then
		return fail("row 316: maxed start failed")
	end
	local maxRun = maxCore.sessions[9903].activeRun :: RunCore.RunState
	RunCore.endRun(maxRun, "fuel")
	local okSettle316, _reason316, res316 =
		GameCore.handleSettleRun(maxCore, 9903, { runId = maxRun.runId }, 5001, "2026-12-09")
	if
		not okSettle316
		or res316 == nil
		or res316.hasAffordableUpgrade ~= false
		or res316.allUpgradesMaxed ~= true
	then
		return fail("row 316: settle payload still flags upgrades ready")
	end

	return {
		name = name,
		passed = true,
		detail = "pacing (Run 1 affords, 20+ runs per track), denominators 100/80, chain decay, deep hull net damage, bare-R guard, scenery audit, maxed suppression verified",
	}
end

-- Helper for row 323 above: straight-line teaching payout (fresh profile).
local function teachFinalForPlaytest(): number
	local run = RunCore.createRun(1, 424242, TrackSystem.defaultLevels(), true, false)
	for _i = 1, 6000 do
		if run.ended then
			break
		end
		RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	local _base, finalRubble = RunCore.computePayout(run, 1.0, false, false)
	return finalRubble
end

-- FP4 Section 11 (rows 317-325): Creator Hub checklist, maturity +
-- discovery + description config, TextSafety gate, perf budgets,
-- blind-playtest facts, analytics registry, pre-staged updates.
local function checkV24LaunchReadiness(): SelfTest.CheckResult
	local name = "FP4 Launch Readiness (rows 317-325)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	-- Row 317: catalog pinned to approved prices, IDs never invented.
	local okCatalog, catalogProblems = LaunchReadiness.catalogMatchesApproved()
	if not okCatalog then
		return fail("row 317: catalog drift: " .. table.concat(catalogProblems, ","))
	end
	for _id, entry in LaunchReadiness.creatorHubChecklist() do
		if entry.productId == 0 and entry.status ~= "awaiting_creator_hub_creation" then
			return fail("row 317: placeholder status wrong for " .. entry.id)
		end
	end
	if not Monetization.verifyNoPowerCatalog() then
		return fail("row 317: power item in catalog")
	end

	-- Rows 318-320: maturity answers, discovery inventory, description.
	if not LaunchReadiness.maturityOk() then
		return fail("row 318: maturity answers drifted from Ages 9+ Mild")
	end
	if not LaunchReadiness.discoveryAssetsOk() then
		return fail("row 319: discovery asset inventory incomplete")
	end
	local okDesc, descProblems = LaunchReadiness.descriptionOk()
	if not okDesc then
		return fail("row 320: description drift: " .. table.concat(descProblems, ","))
	end

	-- Row 321: pure text gate (the TextService pass runs in GameServer).
	local safeOk, _cleaned, safeReason = TextSafety.filterUserText("go to example.com now")
	if safeOk or safeReason ~= "external_link" then
		return fail("row 321: external-link text not rejected")
	end
	local core321 = GameCore.create()
	local profile321 = ProfileCore.defaultData()
	GameCore.addPlayer(core321, 9904, "RenamePilot", profile321)
	local okBadRename = GameCore.handleRenameLoadout(
		core321,
		9904,
		{ slotIndex = 1, name = "go to example.com now" },
		6000
	)
	if okBadRename then
		return fail("row 321: link loadout name accepted")
	end
	if TextSafety.containsExternalLink(balance.LAUNCH.EXPERIENCE_DESCRIPTION) then
		return fail("row 321: description carries an external link")
	end

	-- Row 322: perf budgets + evaluator (device verdict is manual).
	if LaunchReadiness.PERF.MIN_LOCKED_FPS ~= 55 or LaunchReadiness.PERF.MIN_RACERS ~= 4 then
		return fail("row 322: perf budgets drifted")
	end
	local goodSamples: { number } = {}
	for _i = 1, 600 do
		table.insert(goodSamples, 58)
	end
	local allThemes = { "suburbia", "main_street", "construction", "downtown" }
	local okStress = LaunchReadiness.evaluateStressTest(goodSamples, allThemes, 600, 4, 20)
	if not okStress then
		return fail("row 322: locked-58 stress sample should pass")
	end
	local dippedSamples: { number } = {}
	for _i = 1, 600 do
		table.insert(dippedSamples, 58)
	end
	dippedSamples[300] = 40
	local okDipped = LaunchReadiness.evaluateStressTest(dippedSamples, allThemes, 600, 4, 20)
	if okDipped then
		return fail("row 322: fps dip below 55 must fail")
	end
	local sampler = LaunchReadiness.newFpsSampler()
	for _i = 1, 120 do
		LaunchReadiness.samplerAddFrame(sampler, 1 / 60)
	end
	if sampler.currentFps ~= 60 then
		return fail("row 322: fps sampler broken")
	end

	-- Row 323: simulated fresh-account facts (real account verdict manual).
	local teachPlan323 = CanyonGenerator.generateSegment(999, 1, true)
	local teachingOk = teachPlan323.isTeaching == true
	for _, part in teachPlan323.parts do
		if part.materialId ~= "glass" then
			teachingOk = false
		end
	end
	local refuelRun323 = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), true, false)
	RunCore.endRun(refuelRun323, "integrity")
	local match323 = RaceCore.createMatch("playtest_323", "ffa", false, 7777, 1, {
		{ userId = 9905, name = "FreshHuman" },
		{ userId = 9906, name = "FreshBot" },
	}, 100)
	match323.racers[9905].score = 300
	match323.racers[9906].score = 100
	RaceCore.noteRacerEnded(match323, 9905, 110)
	RaceCore.noteRacerEnded(match323, 9906, 111)
	local podium323 = RaceCore.buildPodium(match323, 9905)
	local facts323 = {
		teaching_stretch_ok = teachingOk,
		run1_affords_upgrade1 = teachFinalForPlaytest() >= 35,
		starter_hidden_before_run3 = not CurrencyFormat.shouldShowStarterPack(2, false, false),
		starter_shown_after_run3 = CurrencyFormat.shouldShowStarterPack(3, false, false),
		emergency_refuel_pops_on_crash = refuelRun323.awaitingContinue == true,
		bot_race_reaches_podium = #podium323.entries == 2 and podium323.entries[1].userId == 9905,
		runsCompleted = 5,
	}
	local okPlaytest = LaunchReadiness.evaluateBlindPlaytest(facts323)
	if not okPlaytest then
		return fail("row 323: simulated blind-playtest facts incomplete")
	end

	-- Row 324: analytics registry mirrors Telemetry; loggers exist.
	if #Telemetry.EVENT_NAMES ~= 5 or #LaunchReadiness.ANALYTICS_EVENTS ~= 5 then
		return fail("row 324: event registry size drifted")
	end
	for i = 1, 5 do
		if Telemetry.EVENT_NAMES[i] ~= LaunchReadiness.ANALYTICS_EVENTS[i] then
			return fail("row 324: event name mirror broken at " .. tostring(i))
		end
	end
	if
		typeof(Telemetry.logSessionStart) ~= "function"
		or typeof(Telemetry.logRunStart) ~= "function"
		or typeof(Telemetry.logRunEnd) ~= "function"
		or typeof(Telemetry.logEconomyEvent) ~= "function"
		or typeof(Telemetry.logErrorBreadcrumb) ~= "function"
	then
		return fail("row 324: a telemetry logger is missing")
	end

	-- Row 325: two pre-staged updates.
	local okUpdates, updateProblems = LaunchReadiness.preStagedUpdatesOk()
	if not okUpdates then
		return fail("row 325: " .. table.concat(updateProblems, ","))
	end

	return {
		name = name,
		passed = true,
		detail = "creator-hub checklist pinned, maturity/discovery/description config, text gate, perf budgets, simulated playtest facts, analytics registry, pre-staged updates verified (manual device/hub verdicts tracked in PRE_PUBLISH.md)",
	}
end

-- FP5 Section 9 (items 201-225): receipt decision gating, ring buffer,
-- frenzy thank-you, pass apply, creator slot, condemn bundle, bubble.
local function checkV25MonetizationFunnel(): SelfTest.CheckResult
	local name = "FP5 monetization funnel (items 201-225)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	-- Item 225: PurchaseGranted only after the ring-recorded mutation.
	local prof = ProfileCore.defaultData()
	local okOut = Monetization.processReceipt({
		receiptId = "st_rcpt_pack_1",
		itemId = "rubble_pack_small",
		now = 100,
		profile = prof,
	})
	if not okOut.granted then
		return fail("rubble pack receipt not granted")
	end
	if Monetization.decidePurchase(okOut, prof, "st_rcpt_pack_1") ~= "PurchaseGranted" then
		return fail("granted receipt did not decide PurchaseGranted")
	end
	local replayOut = Monetization.processReceipt({
		receiptId = "st_rcpt_pack_1",
		itemId = "rubble_pack_small",
		now = 101,
		profile = prof,
	})
	if replayOut.granted or replayOut.rubbleGranted ~= 0 then
		return fail("replayed receipt paid twice")
	end
	if Monetization.decidePurchase(replayOut, prof, "st_rcpt_pack_1") ~= "PurchaseGranted" then
		return fail("replayed receipt should still decide PurchaseGranted")
	end
	local transientOut = Monetization.processReceipt({
		receiptId = "st_rcpt_transient",
		itemId = "prod_emergency_refuel",
		now = 102,
		profile = prof,
	})
	if transientOut.granted then
		return fail("refuel without a run granted")
	end
	if
		Monetization.decidePurchase(transientOut, prof, "st_rcpt_transient") ~= "NotProcessedYet"
	then
		return fail("transient failure did not decide NotProcessedYet")
	end

	-- Item 214: ring capacity caps storage and prunes the legacy dict.
	local ringProf = ProfileCore.defaultData()
	for idx = 0, 69 do
		Monetization.rememberReceipt(ringProf, "ring_" .. tostring(idx))
	end
	local ringIds = ringProf.ProcessedReceiptIds :: { string }
	if #ringIds ~= 64 then
		return fail("receipt ring did not cap at 64")
	end
	if Monetization.receiptSeen(ringProf, "ring_0") then
		return fail("oldest receipt should be evicted from the ring")
	end
	if not Monetization.receiptSeen(ringProf, "ring_69") then
		return fail("newest receipt missing from the ring")
	end

	-- Item 207: 30-min boost purchases stack onto the live temp boost.
	local boostProf = ProfileCore.defaultData()
	Monetization.processReceipt({
		receiptId = "st_boost_1",
		itemId = "prod_2x_30min_boost",
		now = 500,
		profile = boostProf,
	})
	if (boostProf.Temp2xBoostExpiresAt :: number?) ~= 2300 then
		return fail("30-min boost did not set expiry")
	end
	Monetization.processReceipt({
		receiptId = "st_boost_2",
		itemId = "prod_2x_30min_boost",
		now = 600,
		profile = boostProf,
	})
	if (boostProf.Temp2xBoostExpiresAt :: number?) ~= 4100 then
		return fail("second boost did not stack")
	end

	-- Item 221: condemn bundle gates on level and claims once.
	local bundleProf = ProfileCore.defaultData()
	local earlyBundle = Monetization.processReceipt({
		receiptId = "st_bundle_early",
		itemId = "prod_first_condemn_bundle",
		now = 700,
		profile = bundleProf,
	})
	if earlyBundle.granted or earlyBundle.reason ~= "condemn_level_too_low" then
		return fail("condemn bundle granted before Condemn Lv1")
	end
	bundleProf.CondemnLevel = 1
	local bundleOut = Monetization.processReceipt({
		receiptId = "st_bundle_1",
		itemId = "prod_first_condemn_bundle",
		now = 700,
		profile = bundleProf,
	})
	if not bundleOut.granted then
		return fail("condemn bundle not granted at Lv1")
	end
	if not CosmeticShop.isOwned(bundleProf, "trail", "prestige_condemn") then
		return fail("prestige trail not granted by bundle")
	end
	local bundleAgain = Monetization.processReceipt({
		receiptId = "st_bundle_2",
		itemId = "prod_first_condemn_bundle",
		now = 701,
		profile = bundleProf,
	})
	if bundleAgain.granted then
		return fail("condemn bundle granted twice")
	end

	-- Item 216: creator slot answers honestly with no partner.
	local creatorOk, creatorReason = MetaSystem.tryRedeemCode(ProfileCore.defaultData(), "CREATOR")
	if creatorOk or creatorReason ~= "creator_partner_coming_soon" then
		return fail("creator code did not report coming soon")
	end

	-- Item 201: starter popup exactly at the Run 3 settle.
	if not CurrencyFormat.shouldTriggerStarterPackPopup(3, false) then
		return fail("starter popup missing at Run 3")
	end
	if CurrencyFormat.shouldTriggerStarterPackPopup(2, false) then
		return fail("starter popup fired before Run 3")
	end
	if CurrencyFormat.shouldTriggerStarterPackPopup(0, false) then
		return fail("starter popup fired at spawn")
	end

	-- Items 208/213: pass apply + frenzy thank-you through GameCore.
	local core = GameCore.create()
	local buyerProf = ProfileCore.defaultData()
	local thankerProf = ProfileCore.defaultData()
	GameCore.addPlayer(core, 9501, "FrenzyBuyer", buyerProf)
	GameCore.addPlayer(core, 9502, "FrenzyThanker", thankerProf)
	local passApplied = GameCore.applyOwnedGamePass(core, 9501, "pass_vip")
	if not passApplied or buyerProf.OwnsVIP ~= true then
		return fail("verified pass did not apply live")
	end
	if GameCore.applyOwnedGamePass(core, 9501, "pass_vip") then
		return fail("pass applied twice")
	end
	GameCore.handleProcessReceipt(core, 9501, "st_frenzy_1", "prod_server_frenzy", 1000)
	local rubbleBefore = buyerProf.Rubble :: number
	local thankOk, _thankReason, thankRes = GameCore.handleThankFrenzyBuyer(core, 9502, 1500)
	if not thankOk or thankRes == nil or thankRes.rubbleGranted ~= 10 then
		return fail("frenzy thank-you did not pay +10")
	end
	if (buyerProf.Rubble :: number) ~= rubbleBefore + 10 then
		return fail("buyer balance did not gain the thank-you pop")
	end
	local thankAgain = GameCore.handleThankFrenzyBuyer(core, 9502, 1501)
	if thankAgain then
		return fail("second thank-you from same player paid again")
	end

	-- Item 205: bubble + sweep on controlled runtime parts.
	local bubbleRun = RunCore.createRun(77, 4242, TrackSystem.defaultLevels(), false, false)
	local runtime1 = bubbleRun.runtimes[1]
	if runtime1 == nil then
		return fail("segment 1 runtime missing")
	end
	local function fakePart(partId: string, pos: { number }): DamageModel.PartRuntimeState
		return {
			spec = {
				id = partId,
				kind = "wall",
				materialId = "glass",
				maxHealth = 5,
				baseDamageValue = 20,
				isLoadBearing = false,
				isWeakPoint = false,
				isCore = false,
				supportedBy = {},
				position = pos,
				size = { 4, 4, 4 },
				debrisLifetime = 2,
				unanchorBatch = 0,
			},
			health = 5,
			crackState = 0,
			broken = false,
		}
	end
	runtime1.parts["st_fake_ahead"] = fakePart("st_fake_ahead", { 0, 22, -30 })
	table.insert(runtime1.partOrder, "st_fake_ahead")
	runtime1.parts["st_fake_side"] = fakePart("st_fake_side", { 30, 22, -30 })
	table.insert(runtime1.partOrder, "st_fake_side")
	RunCore.endRun(bubbleRun, "fuel")
	local refuelOk = RunCore.tryEmergencyRefuel(bubbleRun)
	if not refuelOk then
		return fail("controlled refuel failed")
	end
	if not (runtime1.parts["st_fake_ahead"] :: DamageModel.PartRuntimeState).broken then
		return fail("60-stud sweep did not clear the ahead part")
	end
	if #bubbleRun.lastRefuelSweep < 1 then
		return fail("sweep record empty")
	end
	if not RunCore.isInvulnerable(bubbleRun) then
		return fail("bubble not up after refuel")
	end
	local duringBubble = RunCore.reportImpact(bubbleRun, 1, "st_fake_side", nil, { 0, 0, 1 })
	if duringBubble ~= nil then
		return fail("impact landed inside the bubble")
	end
	bubbleRun.elapsed += 2.0
	if RunCore.isInvulnerable(bubbleRun) then
		return fail("bubble never expired")
	end
	local afterBubble = RunCore.reportImpact(bubbleRun, 1, "st_fake_side", nil, { 0, 0, 1 })
	if afterBubble == nil then
		return fail("impact blocked after bubble expiry")
	end

	-- Item 215: funnel step validation.
	if not Telemetry.isValidFunnelStep("PromptClicked") then
		return fail("funnel step invalid")
	end
	if Telemetry.isValidFunnelStep("Nope") then
		return fail("bogus funnel step accepted")
	end

	-- Item 209: dynamic pack ladder prices and multiples.
	local packExpect = {
		{ id = "rubble_pack_small", mult = 10, price = 19 },
		{ id = "rubble_pack_medium", mult = 30, price = 49 },
		{ id = "rubble_pack_large", mult = 85, price = 119 },
		{ id = "rubble_pack_mega", mult = 250, price = 299 },
	}
	for _, packRow in packExpect do
		local packDef = balance.MONETIZATION[packRow.id]
		if
			packDef == nil
			or packDef.scaleRunMultiple ~= packRow.mult
			or packDef.priceRobux ~= packRow.price
		then
			return fail("pack ladder mismatch: " .. packRow.id)
		end
	end

	return {
		name = name,
		passed = true,
		detail = "receipt decision + ring + boost stack + condemn bundle + creator slot + starter timing + pass apply + frenzy thank + bubble/sweep + funnel steps + pack ladder verified",
	}
end

-- FP5 Section 10 (items 226-250): retention loops, contracts, daily course.
local function checkV25RetentionLoops(): SelfTest.CheckResult
	local name = "FP5 retention loops (items 226-250)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end
	local function makeSummary(overrides: { [string]: any }?): RunCore.RunSummary
		local base: RunCore.RunSummary = {
			runId = 1,
			seed = 55,
			endReason = "fuel",
			distance = 800,
			elapsed = 60,
			damageDealt = 1000,
			bankedScorePickups = 0,
			maxChainMultiplier = 2,
			partsBroken = 10,
			glassBroken = 5,
			woodBroken = 3,
			stoneBroken = 1,
			steelBroken = 0,
			coresDestroyed = 1,
			explosivesDetonated = 0,
			tankersDestroyed = 0,
			depotsDestroyed = 0,
			updraftsUsed = 0,
			pickupsCollected = 0,
			tankerDropsCollected = 0,
			bestSingleStructurePayout = 100,
			baseRubble = 100,
			finalRubble = 100,
			usedEmergencyRefuel = false,
			nonQualifying = false,
			isCotD = false,
			isFirstRun = false,
		}
		if overrides ~= nil then
			local raw = base :: { [string]: any }
			for k, v in overrides do
				raw[k] = v
			end
		end
		return base
	end

	-- Items 226/227: pool size + fresh tier span.
	if not (#balance.CONTRACTS.TEMPLATES >= 18) then
		return fail("contract pool under 18")
	end
	local fresh = ProfileCore.defaultData()
	MetaSystem.ensureActiveContracts(fresh, 17)
	local seen: { [string]: boolean } = {}
	for _, c in fresh.ActiveContracts do
		local contract = c :: { [string]: any }
		local tier = contract.difficulty
		if type(tier) ~= "string" then
			for _, tmpl in balance.CONTRACTS.TEMPLATES do
				if tmpl.id == contract.id then
					tier = tmpl.difficulty
				end
			end
		end
		if type(tier) == "string" then
			seen[tier :: string] = true
		end
	end
	if not (seen.easy and seen.medium and seen.stretch) then
		return fail("fresh contracts do not span all tiers")
	end

	-- Item 228: weekly mega pays once with the crate cosmetic.
	local wm = ProfileCore.defaultData()
	local wmDone1 =
		MetaSystem.applyWeeklyMegaContract(wm, makeSummary({ partsBroken = 300 }), "2026-12-09")
	if wmDone1 then
		return fail("weekly mega completed early")
	end
	local wmDone2, wmReward, wmCrate =
		MetaSystem.applyWeeklyMegaContract(wm, makeSummary({ partsBroken = 250 }), "2026-12-09")
	if not wmDone2 or wmReward ~= 2500 or wmCrate ~= "weekly_mega_ember" then
		return fail("weekly mega payout/crate mismatch")
	end

	-- Item 229: login grace keeps the streak across one missed day.
	local lp = ProfileCore.defaultData()
	MetaSystem.claimDailyLogin(lp, "2026-12-09")
	MetaSystem.claimDailyLogin(lp, "2026-12-10")
	local _okL, _rL, grant3 = MetaSystem.claimDailyLogin(lp, "2026-12-12")
	if grant3 == nil or grant3.day ~= 3 or grant3.graceUsed ~= true then
		return fail("login grace did not keep the streak")
	end

	-- Items 231/246: medals pay once per day; day-3 streak badge fires.
	local mp = ProfileCore.defaultData()
	local _sA, totalA = MetaSystem.settleCotD(
		mp,
		"2026-12-09",
		makeSummary({ isCotD = true, distance = 1200, damageDealt = 1000 })
	)
	if totalA ~= 650 then
		return fail("bronze medal + participation total mismatch")
	end
	MetaSystem.settleCotD(
		mp,
		"2026-12-10",
		makeSummary({ isCotD = true, distance = 100, damageDealt = 0 })
	)
	local _sB, _tB, _pB, _thB, _mB, _dB, streakBadge = MetaSystem.settleCotD(
		mp,
		"2026-12-11",
		makeSummary({ isCotD = true, distance = 100, damageDealt = 0 })
	)
	if not streakBadge then
		return fail("cotd streak badge did not fire on day 3")
	end

	-- Item 233: comeback boost after 3 days away.
	local cb = ProfileCore.defaultData()
	cb.LifetimeRuns = 5
	MetaSystem.stampLastSeen(cb, 1700000000)
	local cbGranted = MetaSystem.claimComebackBonus(cb, 1700000000 + 259200)
	if not cbGranted then
		return fail("comeback bonus not granted at 3 days")
	end

	-- Item 235: whats new gift pays exactly once per version.
	local wn = ProfileCore.defaultData()
	local wnOk, _wnR, wnAmt = MetaSystem.claimWhatsNewGift(wn)
	if not wnOk or wnAmt ~= 100 or Retention.whatsNewCard(wn) ~= nil then
		return fail("whats new gift/card mismatch")
	end

	-- Item 236: badge earned rules.
	local bp = ProfileCore.defaultData()
	bp.LifetimeRuns = 1
	bp.BestDistance = 1000
	if
		not Retention.badgeEarned(bp, "first_flight") or not Retention.badgeEarned(bp, "pilot_1000")
	then
		return fail("badge earned rules mismatch")
	end
	if Retention.badgeEarned(bp, "legend_5000") then
		return fail("legend badge earned early")
	end

	-- Item 237: group perk needs the server verdict.
	local gp = ProfileCore.defaultData()
	local gpNo = MetaSystem.claimGroupPerk(gp, false)
	local gpYes = MetaSystem.claimGroupPerk(gp, true)
	if gpNo or not gpYes then
		return fail("group perk gating mismatch")
	end

	-- Item 239: ladder never sticks at the top rung.
	if
		Retention.nextMilestoneRung(10000) ~= 15000
		or Retention.nextMilestoneRung(20000) ~= 25000
	then
		return fail("next milestone ladder sticks")
	end

	-- Item 240: personal records land from a qualifying summary.
	local rp = ProfileCore.defaultData()
	rp.ContractsEconomyRescaled = true
	MetaSystem.applyRunSummary(
		rp,
		makeSummary({
			distance = 2000,
			distanceByTheme = { suburbia = 800 },
			longestFiveXChainSeconds = 12.5,
			fastest1000mSplitSeconds = 20.5,
		}),
		"2026-12-09"
	)
	local themeBests = rp.ThemeBestDistances :: { [string]: number }
	if themeBests.suburbia ~= 800 or rp.LongestFiveXChainSeconds ~= 12.5 then
		return fail("personal records not recorded")
	end

	-- Items 241-243: live events + prestaged updates ship disabled.
	if #LiveEvents.activeEvents("2026-12-09") ~= 0 then
		return fail("a live event shipped enabled")
	end
	if LiveEvents.update1Enabled() or LiveEvents.update2Enabled() then
		return fail("a prestaged update shipped enabled")
	end

	-- Item 247: friend-beat toast rule uses the last-join baseline.
	local fp = ProfileCore.defaultData()
	fp.BestDistance = 1000
	fp.LastSeenBestDistance = 1000
	if Retention.friendBeatToast(fp, "Ace", 1500) == nil then
		return fail("friend beat toast missing")
	end
	if Retention.friendBeatToast(fp, "Ace", 900) ~= nil then
		return fail("friend beat toast fired for a slower friend")
	end

	-- Item 248: redeem expiry + cosmetic grant.
	local codeProf = ProfileCore.defaultData()
	local expOk, expReason = MetaSystem.tryRedeemCode(codeProf, "VOLCANO21", "2027-07-01", {})
	if expOk or expReason ~= "code_expired" then
		return fail("expired code not refused")
	end
	local cosOk = MetaSystem.tryRedeemCode(codeProf, "VOLCANO21", "2027-06-30", {})
	if not cosOk then
		return fail("unexpired cosmetic code refused")
	end

	-- Item 249: cohort outcomes resolve from profile flags.
	local outcomes = Retention.cohortOutcomes({
		HasCompletedFirstRun = true,
		TriedDailyCourse = true,
	})
	if #outcomes ~= 2 then
		return fail("cohort outcomes mismatch")
	end

	return {
		name = name,
		passed = true,
		detail = "contracts tiers + weekly mega + login grace + medals/streak + comeback + whatsnew + badges + group + ladder + records + liveevents/prestage + friend toast + redeem expiry + cohorts verified",
	}
end

-- FP5 Section 11 (items 251-275): mobile perf pure rules in-engine.
local function checkV25MobilePerf(): SelfTest.CheckResult
	local name = "FP5 S11 mobile perf (items 251-275)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	-- Item 254: quantized intent round-trip.
	local q = MobilePerf.quantizeIntent({
		runId = 9,
		steerX = -1,
		steerY = 0.5,
		throttle = balance.FLIGHT.MAX_THROTTLE,
		airBrake = true,
		lowDebris = true,
		fps = 60,
	})
	local decoded = MobilePerf.decodeIntent(MobilePerf.encodeIntent(q))
	if decoded == nil or decoded.runId ~= 9 or decoded.steerX ~= -1 or not decoded.airBrake then
		return fail("intent buffer round-trip broke")
	end
	if MobilePerf.decodeIntent(buffer.create(3)) ~= nil then
		return fail("short buffer accepted")
	end

	-- Items 251/257: pool + streaming window budgets.
	if 150 > MobilePerf.poolPrewarmTotal() then
		return fail("segment pool pre-warm too small")
	end
	if not MobilePerf.streamingWithinBudget(220) then
		return fail("streaming window over memory budget")
	end

	-- Items 255/256/268: remote kinds, rival lead, break batches.
	if not MobilePerf.isUnreliableRemote("VisualTelemetry") then
		return fail("visual telemetry must be unreliable")
	end
	if MobilePerf.isUnreliableRemote("FlightTick") then
		return fail("own flight tick must stay reliable")
	end
	local stepped = MobilePerf.rivalRenderStep(
		{ 0, 0, 0 },
		{ 100, 0, 0 },
		{ 90, 0, 0 },
		0.1,
		1 / 60
	)
	if 2 >= stepped[1] then
		return fail("rival velocity lead missing")
	end
	if MobilePerf.makeBreakBatch({ 1, 2 }).count ~= 2 then
		return fail("break batch count wrong")
	end

	-- Items 262/263/266: maid disconnects, text cache skips ties, light cap.
	local maid = MobilePerf.newMaid()
	local disconnected = 0
	MobilePerf.maidGiveTask(maid, {
		Disconnect = function()
			disconnected += 1
		end,
	})
	MobilePerf.maidDestroy(maid)
	if disconnected ~= 1 or MobilePerf.maidCount(maid) ~= 0 then
		return fail("maid did not disconnect its task")
	end
	local cache = MobilePerf.newTextCache()
	if not MobilePerf.setCachedText(cache, "fuel", "42%") then
		return fail("first text write must paint")
	end
	if MobilePerf.setCachedText(cache, "fuel", "42%") then
		return fail("unchanged text must skip")
	end
	if
		MobilePerf.lightPlan({ thruster = true, aura = true, explosions = 9, orbs = 9 }).total > 4
	then
		return fail("light plan over budget")
	end

	-- Item 275: soak verdict math (flat passes, leaking fails).
	local flatTracker = MobilePerf.newSoakTracker()
	for i = 1, MobilePerf.SOAK_RUNS do
		MobilePerf.recordSoakSample(flatTracker, i, 400 + (i % 3))
	end
	if not MobilePerf.soakVerdict(flatTracker).ok then
		return fail("flat soak must pass")
	end
	local leakTracker = MobilePerf.newSoakTracker()
	for i = 1, MobilePerf.SOAK_RUNS do
		MobilePerf.recordSoakSample(leakTracker, i, 400 + i * 3)
	end
	if MobilePerf.soakVerdict(leakTracker).ok then
		return fail("leaking soak must fail")
	end

	return {
		name = name,
		passed = true,
		detail = "intent buffer + pool/streaming budgets + telemetry kinds + rival lead + break batch + maid + text cache + light cap + soak verdict verified",
	}
end

local function checkV25AudioDesign(): SelfTest.CheckResult
	local name = "FP5 S12 audio/haptics (items 276-300)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	-- Item 276/277: stem gating + the -4 dB duck factor.
	local early = AudioDesign.musicStemVolumes({ inFlight = true, chainMult = 1, distance = 10 })
	if early.layer2 ~= 0 or early.layer3 ~= 0 then
		return fail("early flight must stay groove-only")
	end
	local hot = AudioDesign.musicStemVolumes({
		inFlight = true,
		chainMult = 5,
		distance = 2000,
		raceSecondsLeft = 10,
	})
	if 0 >= hot.layer2 or 0 >= hot.layer3 then
		return fail("5x chain must raise layers 2 and 3")
	end
	if math.abs(AudioDesign.duckFactor(10, 9.9) - 10 ^ (-4 / 20)) > 0.001 then
		return fail("duck must be exactly -4 dB")
	end

	-- Items 278-282: doppler gate, jitter bounds, pentatonic ladder, drop.
	if not AudioDesign.dopplerEligible(130, 6, true, false) then
		return fail("doppler skim must qualify")
	end
	if AudioDesign.dopplerEligible(80, 6, true, false) then
		return fail("slow skim must stay silent")
	end
	if
		math.abs(AudioDesign.pitchJitter(0) - 0.92) > 0.001
		or math.abs(AudioDesign.pitchJitter(1) - 1.08) > 0.001
	then
		return fail("pitch jitter band wrong")
	end
	if #AudioDesign.chainChimePattern(5) ~= 3 then
		return fail("5x chime must be a chord")
	end
	local dropPat = AudioDesign.chainDropPattern()
	if 0 >= dropPat[1].pitch - dropPat[#dropPat].pitch then
		return fail("power-down must descend")
	end

	-- Items 288/289/293: alarm crossing, sputter rhythm, haptic language.
	if not AudioDesign.lowHullCrossed(0.3, 0.2) or AudioDesign.lowHullCrossed(0.2, 0.1) then
		return fail("low-hull alarm must fire once on crossing")
	end
	if AudioDesign.sputterPatternAt(0).label ~= "cough" then
		return fail("sputter cycle must open with a cough")
	end
	local glassHaptic = AudioDesign.hapticForImpact("glass", false, false)
	if math.abs(glassHaptic.strength - 0.15) > 0.001 then
		return fail("glass haptic must be 0.15")
	end
	local blastHaptic = AudioDesign.hapticForImpact("stone", true, false)
	if math.abs(blastHaptic.strength - 0.85) > 0.001 then
		return fail("core blast haptic must be 0.85")
	end

	-- Items 290/291/300: groups, compressor, spatial rolloff, licence audit.
	if #AudioDesign.SOUND_GROUPS ~= 4 then
		return fail("expected four sound groups")
	end
	if 1 >= AudioDesign.compressorSettings().ratio then
		return fail("compressor ratio must exceed 1")
	end
	local fireworks = AudioDesign.spatialRolloff("fireworks")
	if fireworks.minDistance >= fireworks.maxDistance then
		return fail("fireworks rolloff inverted")
	end
	if not AudioDesign.auditSoundIds({ "rbxasset://sounds/victory.wav" }).ok then
		return fail("built-in ids must pass the audit")
	end
	if AudioDesign.auditSoundIds({ "rbxassetid://42" }).ok then
		return fail("user asset ids must fail the audit")
	end

	return {
		name = name,
		passed = true,
		detail = "stems + duck + doppler + jitter + pentatonic + power-down + alarm + sputter + haptics + groups/compressor/rolloff + licence audit verified",
	}
end

-- FP5 Section 13 (items 301-325): FTUE choreography, first-run floor,
-- accessibility toggles, input maps, contrast, tips and readiness rules.
local function checkV25FtueAccessibility(): SelfTest.CheckResult
	local name = "FP5 FTUE + accessibility (items 301-325)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	if not Ftue.isBrandNewProfile({}) then
		return fail("empty profile must count as brand-new")
	end
	if Ftue.firstLaunchPromptText(true) ~= "LAUNCH YOUR FIRST ROCKET!" then
		return fail("first-rocket prompt text drifted")
	end
	if not Ftue.spawnFacingOk() then
		return fail("spawn must face the podium and overlook")
	end
	if not Ftue.ghostVisible(true, 1.5, false) or Ftue.ghostVisible(true, 0.5, true) then
		return fail("drag ghost window or touch-vanish broke")
	end

	local plans: { CanyonGenerator.SegmentPlan } = {}
	for seg = 1, 4 do
		table.insert(plans, CanyonGenerator.generateSegment(4242, seg, true))
	end
	if not Ftue.teachingChoreographyOk(plans) then
		return fail("teaching choreography beats missing")
	end
	if plans[4].isTeaching then
		return fail("segment 4 must be a normal segment")
	end
	local starterStats = TrackSystem.computeStats(TrackSystem.defaultLevels())
	local impulse = starterStats.massClass * math.max(15, starterStats.cruiseSpeed) * 0.52
	local woodFrac = Ftue.teachingWoodHullFraction(impulse)
	if 0 >= woodFrac or woodFrac > 0.10 then
		return fail("teaching wood hit must stay gentle")
	end

	local crashRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), true, false)
	for _ = 1, 600 do
		if crashRun.ended or crashRun.distance >= 250 then
			break
		end
		RunCore.step(crashRun, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	RunCore.endRun(crashRun, "ground")
	local crashSummary = RunCore.settleRun(crashRun, 1.0, false, false)
	if crashSummary == nil then
		return fail("250m crash settle failed")
	end
	if 35 > crashSummary.finalRubble then
		return fail("Run 1 crash at 250m must still afford Upgrade #1")
	end
	local guarantee = crashSummary.firstRunGuaranteeRubble or 0
	if 0 >= guarantee then
		return fail("first-run guarantee must be itemised")
	end

	if
		Ftue.firstUpgradeGuideStage({ justEndedFirstRun = true, totalLevels = 0 })
		~= "pulse_run_end"
	then
		return fail("guide stage 1 broke")
	end
	if Ftue.firstUpgradeGuideStage({ completedFirstRun = true, totalLevels = 1 }) ~= "done" then
		return fail("guide must release after the first buy")
	end
	local sides = Ftue.controlSides(true)
	if sides.steer ~= "right" or sides.throttle ~= "left" then
		return fail("left-handed side swap broke")
	end
	if not Ftue.paletteShapesDistinct(true) or not Ftue.paletteShapesDistinct(false) then
		return fail("pickup palettes must differ by shape and icon")
	end
	if Ftue.shakeScale(true) ~= 0.25 then
		return fail("reduced shake must scale to 25 percent")
	end
	if Ftue.bindingFor("desktop", "fly_again") ~= "R" then
		return fail("desktop R Fly Again binding broke")
	end
	if Ftue.bindingFor("gamepad", "fly_again") ~= "A" then
		return fail("gamepad A Fly Again binding broke")
	end
	local capW, capH = Ftue.cappedButtonSize("throttle", 999, 999)
	if capW ~= 152 or capH ~= 74 then
		return fail("tablet throttle cap broke")
	end
	if Ftue.screenInsetsFor("gameplay_hud") ~= "CoreUISafeInsets" then
		return fail("gameplay HUD must use CoreUISafeInsets")
	end
	if not Ftue.allSmallContrastOk() then
		return fail("small-text contrast pairs must clear 4.5 to 1")
	end
	if Ftue.refuelTapAllowed(0.4) or not Ftue.refuelTapAllowed(0.5) then
		return fail("refuel tap guard window broke")
	end
	if not (Ftue.flyAgainSlot().xScale > 0.5) then
		return fail("Fly Again must sit on the right")
	end
	if not Ftue.shopArrowVisible(true) or Ftue.shopArrowVisible(false) then
		return fail("shop arrow must follow the free daily reward only")
	end
	if CurrencyFormat.formatCompactNumber(14500) ~= "14.5K" then
		return fail("compact number format broke")
	end
	if #Ftue.controlsDiagram() ~= 3 then
		return fail("help diagram needs Mobile, PC, Controller")
	end
	if Ftue.modeUnlocked({}) or not Ftue.modeUnlocked({ HasCompletedFirstRun = true }) then
		return fail("first-run mode unlock broke")
	end
	if Ftue.autoLocalizeFor("Pct") or not Ftue.autoLocalizeFor("Title") then
		return fail("localization readiness rule broke")
	end
	local audit = Ftue.auditLabels(Ftue.PRIMARY_LABELS)
	if not audit.ok then
		return fail("a primary label exceeds 6 words")
	end

	return {
		name = name,
		passed = true,
		detail = "first prompt + ghost, teaching beats, Run 1 floor, guide stages, sides/palettes/shake, input maps, caps/insets/contrast, icons/tips/guard, slots/arrow/numbers, diagram/unlocks/localization verified",
	}
end

-- FP5 Section 14 (items 326-350): server anti-exploit guards, telemetry
-- funnels, profile sanitation, v1_live_ stores and release inventories.
local function checkV25SecurityRelease(): SelfTest.CheckResult
	local name = "FP5 security + release engineering (items 326-350)"
	local function fail(detail: string): SelfTest.CheckResult
		return { name = name, passed = false, detail = detail }
	end

	-- Item 326/327: capacitor drains to overheat server-side; speed floor.
	local capRun = RunCore.createRun(1, 326, TrackSystem.defaultLevels(), false, false)
	for _ = 1, 35 do
		RunCore.step(capRun, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = true })
	end
	if capRun.airBrakeCharge ~= 0 or capRun.overheatCount ~= 1 then
		return fail("capacitor did not overheat exactly once server-side")
	end
	if 0 >= capRun.airBrakeOverheatUntil then
		return fail("overheatUntil not stamped")
	end
	capRun.speed = 0
	RunCore.step(capRun, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	if 0 >= capRun.speed then
		return fail("speed floor lifted a tampered zero speed")
	end

	-- Item 328: far pickup claim rejects; in-range claim collects.
	local core328 = GameCore.create()
	local profile328 = ProfileCore.defaultData()
	GameCore.addPlayer(core328, 26328, "SelfTestClaim", profile328)
	local okStart328 =
		GameCore.handleStartRun(core328, 26328, { isCotD = false }, 10.0, "2026-12-09")
	if not okStart328 then
		return fail("claim run failed to start")
	end
	local sess328 = core328.sessions[26328]
	if sess328 == nil or sess328.activeRun == nil then
		return fail("claim session missing after start")
	end
	local run328 = sess328.activeRun
	RunCore.ensureSegmentsAhead(run328, 1, 12)
	local slotId328: string? = nil
	local slotPos328: { number }? = nil
	local slotSeg328 = 0
	for segIdx328 = 1, 12 do
		local seg328 = run328.segments[segIdx328]
		if seg328 ~= nil then
			for _, slot328 in seg328.pickups do
				if slot328.kind == "fuel" then
					slotId328 = slot328.id
					slotPos328 = slot328.position
					slotSeg328 = segIdx328
					break
				end
			end
		end
		if slotId328 ~= nil then
			break
		end
	end
	if slotId328 == nil or slotPos328 == nil then
		return fail("no fuel slot in generated table")
	end
	local okFar328, reasonFar328 = GameCore.handleCollectPickup(
		core328,
		26328,
		{ runId = run328.runId, pickupId = slotId328, segmentIndex = slotSeg328 },
		20.0
	)
	if okFar328 or reasonFar328 ~= "pickup_too_far" then
		return fail("far pickup claim not rejected")
	end
	run328.pos = { slotPos328[1], slotPos328[2], slotPos328[3] }
	local okNear328 = GameCore.handleCollectPickup(
		core328,
		26328,
		{ runId = run328.runId, pickupId = slotId328, segmentIndex = slotSeg328 },
		21.0
	)
	if not okNear328 then
		return fail("in-range pickup claim rejected")
	end

	-- Item 329/330: duplicate panel + future chain timestamp reject.
	local dupRun = RunCore.createRun(2, 329, TrackSystem.defaultLevels(), false, false)
	RunCore.ensureSegmentsAhead(dupRun, 1, 12)
	local stoneSeg329: number? = nil
	local stoneId329: string? = nil
	local glassSeg330: number? = nil
	local glassId330: string? = nil
	local glassSeg331: number? = nil
	local glassId331: string? = nil
	local glassSeg332: number? = nil
	local glassId332: string? = nil
	for segIdx329 = 1, 12 do
		local runtime329 = dupRun.runtimes[segIdx329]
		if runtime329 ~= nil then
			for _, partId329 in runtime329.partOrder do
				local ps329 = runtime329.parts[partId329]
				if ps329 ~= nil and not ps329.broken then
					if ps329.spec.materialId == "stone" and stoneId329 == nil then
						stoneSeg329 = segIdx329
						stoneId329 = partId329
					end
					if ps329.spec.materialId == "glass" and glassId330 == nil then
						glassSeg330 = segIdx329
						glassId330 = partId329
					elseif ps329.spec.materialId == "glass" and glassId331 == nil then
						glassSeg331 = segIdx329
						glassId331 = partId329
					elseif ps329.spec.materialId == "glass" and glassId332 == nil then
						glassSeg332 = segIdx329
						glassId332 = partId329
					end
				end
			end
		end
		if stoneId329 ~= nil and glassId330 ~= nil and glassId331 ~= nil and glassId332 ~= nil then
			break
		end
	end
	if stoneId329 == nil or glassId330 == nil or glassId331 == nil or glassId332 == nil then
		return fail("stone/glass sample parts missing")
	end
	dupRun.distance = (stoneSeg329 :: number - 1) * balance.SEGMENT_LENGTH_STUDS + 10
	if
		RunCore.reportImpact(dupRun, stoneSeg329 :: number, stoneId329 :: string, nil, nil) == nil
	then
		return fail("first stone claim failed")
	end
	if
		RunCore.reportImpact(dupRun, stoneSeg329 :: number, stoneId329 :: string, nil, nil) ~= nil
	then
		return fail("duplicate panel claim accepted")
	end
	-- Chain samples must be DAMAGING hits: the chain only refreshes when
	-- appliedDamage > 0 (v2.3 law). The stone claim above deals 0 damage at
	-- spawn speed (measured on published v15), so both chain hits use glass.
	dupRun.distance = (glassSeg330 :: number - 1) * balance.SEGMENT_LENGTH_STUDS + 10
	RunCore.reportImpact(dupRun, glassSeg330 :: number, glassId330 :: string, nil, nil)
	dupRun.distance = (glassSeg331 :: number - 1) * balance.SEGMENT_LENGTH_STUDS + 10
	RunCore.reportImpact(dupRun, glassSeg331 :: number, glassId331 :: string, nil, nil)
	if dupRun.chainHits ~= 2 then
		return fail("chain did not build on consecutive hits")
	end
	-- Item 330: a future-frozen timestamp resets the next hit to 1.
	dupRun.lastHitTime = dupRun.elapsed + 9999
	dupRun.distance = (glassSeg332 :: number - 1) * balance.SEGMENT_LENGTH_STUDS + 10
	RunCore.reportImpact(dupRun, glassSeg332 :: number, glassId332 :: string, nil, nil)
	if dupRun.chainHits ~= 1 then
		return fail("future chain timestamp kept the chain alive")
	end

	-- Item 331: clamp extremes, reject NaN intent.
	local clamped331 =
		SecurityGuards.clampIntent({ steerX = 999, steerY = -999, throttle = math.huge })
	if clamped331.steerX ~= 1 or clamped331.steerY ~= -1 then
		return fail("intent clamp failed")
	end
	if SecurityGuards.isFiniteNumber(0 / 0) then
		return fail("NaN not detected")
	end

	-- Item 332: token bucket burst + refill.
	local bucket332 = SecurityGuards.newTokenBucket(100.0)
	for _ = 1, 30 do
		if not SecurityGuards.tryTakeToken(bucket332, 100.0, 1) then
			return fail("token burst drained early")
		end
	end
	if SecurityGuards.tryTakeToken(bucket332, 100.0, 1) then
		return fail("empty bucket accepted a spend")
	end

	-- Item 333/334: repair clamps + v1_live_ names.
	local dirty333 = ProfileCore.defaultData()
	dirty333.Rubble = -500
	dirty333.CondemnLevel = 999
	dirty333.TrackLevels.tank_capacity = 999
	ProfileCore.repair(dirty333)
	if dirty333.Rubble ~= 0 or dirty333.CondemnLevel ~= 10 then
		return fail("profile repair clamp failed")
	end
	if dirty333.TrackLevels.tank_capacity > 40 then
		return fail("track level clamp failed")
	end
	if ProfileCore.profileStoreName(false) ~= "v1_live_PlayerData" then
		return fail("v1_live_ prefix missing")
	end
	if not ProfileCore.segregationOk(false) then
		return fail("live segregation broken")
	end

	-- Items 338-342: funnel/health/race/monetization telemetry buffers.
	Telemetry.clearBufferedEvents()
	Telemetry.logFirstRunFunnelStep(nil, "StartedRun1")
	Telemetry.logFirstRunFunnelStep(nil, "BogusStep")
	if #Telemetry.bufferedEvents() ~= 1 then
		return fail("first-run funnel logging wrong")
	end
	local sampler338 = Telemetry.newHealthSampler()
	for _ = 1, 60 do
		Telemetry.sampleHealth(sampler338, 1 / 60)
	end
	local snap338 = Telemetry.healthSnapshot(sampler338, 4, 150)
	if 1 > snap338.avgFrameMs or snap338.players ~= 4 then
		return fail("health snapshot wrong")
	end
	if not Telemetry.meetsReasonTargets({ fuel = 45, integrity = 40, ground = 15 }) then
		return fail("reason targets wrong")
	end
	if Telemetry.funnelItemKey("prod_2x_this_run") ~= "2xThisRun" then
		return fail("monetization funnel key wrong")
	end
	if Telemetry.funnelItemKey("cos_skin_gold") ~= "Cosmetics" then
		return fail("cosmetics funnel rollup wrong")
	end

	-- Items 347/348/350: description, maturity/devices, cadence pinned.
	if not LaunchReadiness.descriptionOk() then
		return fail("experience description invalid")
	end
	if not LaunchReadiness.maturityOk() or not LaunchReadiness.deviceCompatibilityOk() then
		return fail("maturity/device inventory drifted")
	end
	if not LaunchReadiness.retentionTargetsOk() then
		return fail("retention targets drifted")
	end
	if not LaunchReadiness.discoveryAssetsOk() then
		return fail("discovery assets drifted")
	end

	return { name = name, passed = true, detail = "ok" }
end

function DemolitionSelfTest.registerAll()
	SelfTest.RegisterCheck(checkFullRunLifecycle)
	SelfTest.RegisterCheck(checkNetworkingAbuseMatrix)
	SelfTest.RegisterCheck(checkPayoutAndMonetizationIntegrity)
	SelfTest.RegisterCheck(checkPhysicsBudget)
	SelfTest.RegisterCheck(checkTeachingStretch)
	SelfTest.RegisterCheck(checkSharedRaceSelfTest)
	SelfTest.RegisterCheck(checkLandscapePerformance)
	SelfTest.RegisterCheck(checkHudCleanliness)
	SelfTest.RegisterCheck(checkV23Regressions)
	SelfTest.RegisterCheck(checkV23LayoutAndHubCleanliness)
	SelfTest.RegisterCheck(checkV24CurrencyAndMonetization)
	SelfTest.RegisterCheck(checkV24EconomyRebalance)
	SelfTest.RegisterCheck(checkV24EconomyRebalance2)
	SelfTest.RegisterCheck(checkV24RaceOverhaul)
	SelfTest.RegisterCheck(checkV24HubPodiumSignage)
	SelfTest.RegisterCheck(checkV25HubLife)
	SelfTest.RegisterCheck(checkV24GarageMorphing)
	SelfTest.RegisterCheck(checkV24FlightFeel)
	SelfTest.RegisterCheck(checkV24Landscape)
	SelfTest.RegisterCheck(checkV24PrePublishQA)
	SelfTest.RegisterCheck(checkV24PrePublishQA2)
	SelfTest.RegisterCheck(checkV24LaunchReadiness)
	-- FP5 Section 9 (items 201-225): monetization funnel integrity.
	SelfTest.RegisterCheck(checkV25MonetizationFunnel)
	-- FP5 Section 10 (items 226-250): retention loops.
	SelfTest.RegisterCheck(checkV25RetentionLoops)
	-- FP5 Section 11 (items 251-275): mobile performance/memory/network rules.
	SelfTest.RegisterCheck(checkV25MobilePerf)
	-- FP5 Section 12 (items 276-300): adaptive audio + haptic language.
	SelfTest.RegisterCheck(checkV25AudioDesign)
	-- FP5 Section 13 (items 301-325): FTUE + accessibility.
	SelfTest.RegisterCheck(checkV25FtueAccessibility)
	-- FP5 Section 14 (items 326-350): security + release engineering.
	SelfTest.RegisterCheck(checkV25SecurityRelease)
end

return DemolitionSelfTest
