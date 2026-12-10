--!nonstrict
--[[
	FP5 Slice 14 spec (items 326-350): server-side Air-Brake capacitor +
	speed floor, pickup claim validation, impact claim validation,
	Destruction Chain timestamps, intent clamping, token buckets,
	ProfileStore load sanitation, v1_live_ DataStore prefix, BindToClose
	flush, Roblox API backoff retries, TextService filtering, ServerHealth
	heartbeat, first-run funnel, Air-Brake/Fuel + Race adoption +
	monetization telemetry, VERSION badge, the pre-publish CI checklist,
	and the release-engineering inventories (thumbnails, trailer shot
	list, listing description, maturity/devices, stress evaluator,
	analytics review cadence).
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local GameCore = require("../src/shared/GameCore")
local LaunchReadiness = require("../src/shared/LaunchReadiness")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RaceDepth = require("../src/shared/RaceDepth")
local RunCore = require("../src/shared/RunCore")
local SecurityGuards = require("../src/shared/SecurityGuards")
local Telemetry = require("../src/shared/Telemetry")
local TrackSystem = require("../src/shared/TrackSystem")
local Version = require("../src/shared/Version")

local function T(c, m)
	if not c then
		error(m or "assert failed")
	end
end
local function E(g, w, m)
	if g ~= w then
		error(string.format("%s (got %s want %s)", m or "mismatch", tostring(g), tostring(w)))
	end
end
local function N(g, w, tol, m)
	if math.abs(g - w) > (tol or 0.001) then
		error(string.format("%s (got %s want %s)", m or "mismatch", tostring(g), tostring(w)))
	end
end
local function C(text, needle, m)
	T(string.find(text, needle, 1, true) ~= nil, m or ("missing " .. needle))
end
local function S(p)
	return fs.readFile(p)
end

local function intent(airBrake)
	return { steerX = 0, steerY = 0, throttle = 1.0, airBrake = airBrake == true }
end

local function findPart(run, materialId, maxSeg)
	RunCore.ensureSegmentsAhead(run, 1, 24)
	for segIdx = 1, maxSeg do
		local runtime = run.runtimes[segIdx]
		if runtime ~= nil then
			for _, partId in runtime.partOrder do
				local ps = runtime.parts[partId]
				if ps ~= nil and ps.spec.materialId == materialId and not ps.broken then
					return segIdx, partId, ps
				end
			end
		end
	end
	return nil, nil, nil
end

return {
	{
		name = "FP5 326/327: server Air-Brake capacitor + minimum speed floor",
		run = function()
			local run = RunCore.createRun(1, 326, TrackSystem.defaultLevels(), false, false)
			-- Hold the brake: 3.0s charge drains, then the 2s overheat locks.
			for _ = 1, 35 do
				RunCore.step(run, 0.1, intent(true))
			end
			E(run.airBrakeCharge, 0, "capacitor fully drained")
			T(run.airBrakeOverheatedRemaining > 0, "overheat lockout active after full drain")
			T(run.airBrakeOverheatUntil > run.elapsed, "overheatUntil stamped server-side")
			E(run.overheatCount, 1, "exactly one overheat counted")
			T(run.airBrakeUsageSeconds > 2.5, "effective brake usage accumulated server-side")
			N(
				run.airBrakeRechargeRate,
				balance.FLIGHT_MECHANICS.AIR_BRAKE_REGEN_PER_SEC * run.stats.airBrakeRegenMult,
				0.001,
				"rechargeRate is the server balance rate times the regen mult"
			)
			-- Release through the lockout, then feathered regen resumes.
			for _ = 1, 30 do
				RunCore.step(run, 0.1, intent(false))
			end
			T(run.airBrakeCharge > 0, "capacitor recharges after release")
			-- Item 327: a tampered zero speed is lifted to the server floor.
			run.speed = 0
			RunCore.step(run, 0.1, intent(false))
			local floorSpeed =
				SecurityGuards.minSpeedFloor(run.stats.cruiseSpeed, run.stats.airBrakeStrength)
			T(run.speed >= floorSpeed, "sub-floor speed lifted to the server floor")
			T(run.speed > 0, "rocket can never park at 0 m/s")
			-- Normal cruise on a starter build holds at/above 55 m/s.
			local cruiseRun = RunCore.createRun(2, 327, TrackSystem.defaultLevels(), false, false)
			for _ = 1, 20 do
				RunCore.step(cruiseRun, 0.1, intent(false))
			end
			T(cruiseRun.speed >= 55, "starter cruise holds 55+ m/s")
			-- Client intent carries no charge field: a spoofed charge is ignored.
			local spoof = RunCore.createRun(3, 328, TrackSystem.defaultLevels(), false, false)
			local spoofIntent = intent(true)
			spoofIntent.airBrakeCharge = 999
			spoofIntent.speed = 0
			RunCore.step(spoof, 0.1, spoofIntent)
			T(3.0 > spoof.airBrakeCharge, "spoofed charge field never enters server state")
		end,
	},
	{
		name = "FP5 328: pickup claims validate position, magnet and despawn plane",
		run = function()
			local limit = SecurityGuards.pickupClaimLimitStuds(10.5)
			T(limit > 20 and 40 >= limit, "claim limit inside the 40-stud hard cap")
			local okNear, reasonNear = SecurityGuards.validatePickupClaim(
				{ 0, 22, 0 },
				{ 1, 22, -2 },
				10.5,
				1,
				1
			)
			T(okNear and reasonNear == "ok", "nearby claim accepted")
			local okFar, reasonFar = SecurityGuards.validatePickupClaim(
				{ 0, 22, 0 },
				{ 0, 22, -500 },
				10.5,
				8,
				1
			)
			T(not okFar and reasonFar == "pickup_too_far", "far claim rejected")
			local okBehind, reasonBehind = SecurityGuards.validatePickupClaim(
				{ 0, 22, -700 },
				{ 0, 22, -694 },
				10.5,
				2,
				12
			)
			T(
				not okBehind and reasonBehind == "behind_despawn_plane",
				"despawned-segment claim rejected"
			)
			-- Live GameCore claim path: far slot rejects, in-range slot pays.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 32801, "ClaimPilot", profile)
			local okStart, _, info =
				GameCore.handleStartRun(core, 32801, { isCotD = false }, 10.0, "2026-12-09")
			T(okStart and info ~= nil, "run starts")
			local sess = core.sessions[32801]
			local run = sess.activeRun
			RunCore.ensureSegmentsAhead(run, 1, 12)
			local slotId, slotPos, slotSeg
			for segIdx = 1, 12 do
				local seg = run.segments[segIdx]
				if seg ~= nil then
					for _, slot in seg.pickups do
						if slot.kind == "fuel" then
							slotId, slotPos, slotSeg = slot.id, slot.position, segIdx
							break
						end
					end
				end
				if slotId ~= nil then
					break
				end
			end
			T(slotId ~= nil, "fuel slot found in the generated table")
			local okFarClaim, reasonFarClaim = GameCore.handleCollectPickup(
				core,
				32801,
				{ runId = run.runId, pickupId = slotId, segmentIndex = slotSeg },
				20.0
			)
			T(not okFarClaim and reasonFarClaim == "pickup_too_far", "live far claim rejected")
			run.pos = { slotPos[1], slotPos[2], slotPos[3] }
			local okClaim, kindClaim = GameCore.handleCollectPickup(
				core,
				32801,
				{ runId = run.runId, pickupId = slotId, segmentIndex = slotSeg },
				21.0
			)
			T(okClaim and kindClaim == "fuel", "in-range claim collects")
			local okDup = GameCore.handleCollectPickup(
				core,
				32801,
				{ runId = run.runId, pickupId = slotId, segmentIndex = slotSeg },
				22.0
			)
			T(not okDup, "duplicate claim on a collected slot rejects")
		end,
	},
	{
		name = "FP5 329: impact claims reject duplicates, bad segments, impossible rates",
		run = function()
			local okRange, reasonRange = SecurityGuards.validateImpactClaim(0, "p1", 1, 10)
			T(not okRange and reasonRange == "segment_out_of_range", "segment 0 rejected")
			local okFuture = SecurityGuards.validateImpactClaim(99, "p1", 1, 10)
			T(not okFuture, "future segment rejected")
			local okEmpty = SecurityGuards.validateImpactClaim(1, "", 1, 10)
			T(not okEmpty, "empty panel id rejected")
			-- Duplicate panel claim inside the invuln window rejects.
			local dupRun = RunCore.createRun(1, 329, TrackSystem.defaultLevels(), false, false)
			local stoneSeg, stoneId = findPart(dupRun, "stone", 12)
			T(stoneId ~= nil, "stone part found (dup case)")
			dupRun.distance = (stoneSeg - 1) * balance.SEGMENT_LENGTH_STUDS + 10
			local firstHit = RunCore.reportImpact(dupRun, stoneSeg, stoneId, nil, nil)
			T(firstHit ~= nil, "first stone claim lands")
			local dupHit = RunCore.reportImpact(dupRun, stoneSeg, stoneId, nil, nil)
			T(dupHit == nil, "duplicate panel claim inside invuln rejects")
			T(dupRun.rejectedImpactClaims >= 1, "rejection tallied")
			local brokenHit = RunCore.reportImpact(dupRun, stoneSeg, "no_such_panel", nil, nil)
			T(brokenHit == nil, "unknown panel id rejects against the segment table")
			-- Hit rate: 40 distinct glass claims in one server second.
			local rateRun = RunCore.createRun(2, 330, TrackSystem.defaultLevels(), false, false)
			RunCore.ensureSegmentsAhead(rateRun, 1, 24)
			local successes = 0
			local attempts = 0
			for segIdx = 1, 16 do
				local runtime = rateRun.runtimes[segIdx]
				if runtime ~= nil then
					for _, partId in runtime.partOrder do
						local ps = runtime.parts[partId]
						if ps ~= nil and ps.spec.materialId == "glass" and not ps.broken then
							attempts += 1
							if attempts > 40 then
								break
							end
							if RunCore.reportImpact(rateRun, segIdx, partId, nil, nil) ~= nil then
								successes += 1
							end
						end
					end
				end
				if attempts > 40 then
					break
				end
			end
			E(attempts, 41, "sampled 41 distinct glass claims")
			E(successes, 25, "only 25 panels/sec accepted")
			T(rateRun.rejectedImpactClaims >= 15, "over-rate claims rejected and tallied")
		end,
	},
	{
		name = "FP5 330: Destruction Chain timestamps are strictly server-side",
		run = function()
			T(SecurityGuards.chainAlive(10, 9.0, 2.5), "gap inside window alive")
			T(not SecurityGuards.chainAlive(10, 6.0, 2.5), "gap past window expired")
			T(not SecurityGuards.chainAlive(10, 11.0, 2.5), "future timestamp never alive")
			N(SecurityGuards.chainWindowSeconds(99), 2.8, 0.001, "window hard-capped at 2.8s")
			N(SecurityGuards.chainWindowSeconds(2.5), 2.5, 0.001, "configured window kept")
			-- Live: a frozen future lastHitTime drops the chain to 1 hit.
			local run = RunCore.createRun(1, 331, TrackSystem.defaultLevels(), false, false)
			local segA, idA = findPart(run, "glass", 6)
			T(idA ~= nil, "glass A found")
			run.distance = (segA - 1) * balance.SEGMENT_LENGTH_STUDS + 10
			RunCore.reportImpact(run, segA, idA, nil, nil)
			E(run.chainHits, 1, "first hit starts chain at 1")
			run.lastHitTime = run.elapsed + 9999
			local segB, idB = findPart(run, "glass", 6)
			T(idB ~= nil and idB ~= idA, "glass B found")
			RunCore.reportImpact(run, segB, idB, nil, nil)
			E(run.chainHits, 1, "future-frozen timestamp resets chain to 1 hit")
			E(run.maxChainMultiplier, 1, "chain never froze at a multiplier")
		end,
	},
	{
		name = "FP5 331: client steering/throttle clamped, NaN/Inf rejected",
		run = function()
			local clamped = SecurityGuards.clampIntent({
				steerX = 999,
				steerY = -999,
				throttle = math.huge,
				airBrake = true,
			})
			N(clamped.steerX, 1, 0.001, "steerX clamped to 1")
			N(clamped.steerY, -1, 0.001, "steerY clamped to -1")
			N(clamped.throttle, 1.0, 0.001, "Inf throttle falls back to cruise")
			T(clamped.airBrake == true, "airBrake boolean kept")
			local nanClamped =
				SecurityGuards.clampIntent({ steerX = 0 / 0, steerY = 0, throttle = 0 / 0 })
			N(nanClamped.steerX, 0, 0.001, "NaN steerX (x ~= x) falls back to 0")
			N(nanClamped.throttle, 1.0, 0.001, "NaN throttle falls back to cruise")
			T(not SecurityGuards.isFiniteNumber(0 / 0), "NaN detected")
			T(not SecurityGuards.isFiniteNumber(math.huge), "Inf detected")
			-- Live intent path: extremes clamp, NaN rejects outright.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 33101, "ClampPilot", profile)
			local okStart, _, info =
				GameCore.handleStartRun(core, 33101, { isCotD = false }, 10.0, "2026-12-09")
			T(okStart and info ~= nil, "run starts")
			local sess = core.sessions[33101]
			local run = sess.activeRun
			local okBig, _, stateBig = GameCore.handleFlightIntent(
				core,
				33101,
				{ runId = run.runId, steerX = 999, steerY = 999, throttle = 999, airBrake = false },
				0.1,
				11.0
			)
			T(okBig and stateBig ~= nil, "finite extremes accepted (clamped)")
			T(90 > math.abs(run.vel[1]), "lateral velocity bounded after clamp")
			local okNan, reasonNan = GameCore.handleFlightIntent(
				core,
				33101,
				{ runId = run.runId, steerX = 0 / 0, steerY = 0, throttle = 1, airBrake = false },
				0.1,
				12.0
			)
			T(not okNan and reasonNan == "nan_or_invalid_intent", "NaN intent rejected")
			local okInf = GameCore.handleFlightIntent(core, 33101, {
				runId = run.runId,
				steerX = math.huge,
				steerY = 0,
				throttle = 1,
				airBrake = false,
			}, 0.1, 13.0)
			T(not okInf, "Inf intent rejected")
		end,
	},
	{
		name = "FP5 332: token buckets rate-limit economy/social; BUY MAX costs 1",
		run = function()
			local bucket = SecurityGuards.newTokenBucket(100.0)
			for _ = 1, 30 do
				T(SecurityGuards.tryTakeToken(bucket, 100.0, 1), "burst token available")
			end
			T(not SecurityGuards.tryTakeToken(bucket, 100.0, 1), "bucket empty rejects")
			for _ = 1, 10 do
				T(SecurityGuards.tryTakeToken(bucket, 101.0, 1), "1s refill grants 10 tokens")
			end
			T(not SecurityGuards.tryTakeToken(bucket, 101.0, 1), "refill exhausted rejects")
			-- Live: one BUY MAX remote buys many levels for exactly 1 token.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			profile.Rubble = 100000
			GameCore.addPlayer(core, 33201, "BuyerPilot", profile)
			local okBuy, _, buyRes = GameCore.handleUpgradeLine(
				core,
				33201,
				{ lineId = "tank_capacity", buyMax = true },
				50.0
			)
			T(okBuy and buyRes ~= nil, "buy max succeeds")
			T(buyRes.levelsBought > 1, "buy max bought multiple levels in one remote")
			local sess = core.sessions[33201]
			T(sess.tokenBuckets.UpgradeLine ~= nil, "session bucket exists")
			N(sess.tokenBuckets.UpgradeLine.tokens, 29, 0.001, "BUY MAX charged exactly 1 token")
		end,
	},
	{
		name = "FP5 333: profile load repair clamps without wiping valid saves",
		run = function()
			local dirty = ProfileCore.defaultData()
			dirty.Rubble = -500
			dirty.BestDistance = 0 / 0
			dirty.BestScore = 12345
			dirty.TrackLevels.tank_capacity = 999
			dirty.CondemnLevel = 999
			dirty.LifetimeRuns = 42
			for _ = 1, 8 do
				table.insert(dirty.BuildLoadouts, {
					name = "Extra",
					levels = ProfileCore.defaultData().TrackLevels,
					specializationId = "",
				})
			end
			dirty.ActiveContracts[1].progress = 0 / 0
			dirty.ActiveContracts[1].target = 25
			ProfileCore.repair(dirty)
			E(dirty.Rubble, 0, "negative Rubble clamped to 0")
			E(dirty.BestDistance, 0, "NaN distance repaired to 0")
			E(dirty.BestScore, 12345, "valid score preserved (no wipe)")
			E(dirty.LifetimeRuns, 42, "valid lifetime runs preserved")
			T(40 >= dirty.TrackLevels.tank_capacity, "track level clamped to effective cap")
			E(dirty.CondemnLevel, 10, "CondemnLevel clamped to the aura ladder")
			N(dirty.CondemnMultiplier, 3.5, 0.001, "multiplier recomputed from clamped level")
			E(#dirty.BuildLoadouts, 6, "loadout list trimmed to the 6-slot ceiling")
			E(dirty.ActiveContracts[1].progress, 0, "NaN contract progress repaired")
			E(dirty.ActiveContracts[1].target, 25, "valid contract target preserved")
		end,
	},
	{
		name = "FP5 334/335: v1_live_ store prefix + BindToClose flush wiring",
		run = function()
			E(
				ProfileCore.profileStoreName(false),
				"v1_live_PlayerData",
				"live profile store prefixed"
			)
			E(ProfileCore.profileStoreName(true), "PlayerData_DevTest", "studio store segregated")
			E(
				ProfileCore.leaderboardStoreName("CotD_2026-12-09", false),
				"v1_live_CotD_2026-12-09",
				"live board prefixed"
			)
			E(
				LaunchReadiness.profileStoreName(false),
				ProfileCore.profileStoreName(false),
				"shared/server names agree (live)"
			)
			E(
				LaunchReadiness.leaderboardStoreName("WeeklyDist_2026-W50", false),
				ProfileCore.leaderboardStoreName("WeeklyDist_2026-W50", false),
				"board names agree (live)"
			)
			T(ProfileCore.segregationOk(false), "live segregation ok")
			T(LaunchReadiness.segregationOk(false), "shared live segregation ok")
			local wipeNames = ProfileCore.orderedWipeStoreNames("2026-12-09", "2026-W50")
			E(wipeNames[1], "v1_live_RaceWinsAllTime", "wipe targets prefixed live names")
			local store = S("src/server/Data/ProfileStore.lua")
			C(store, "BIND_TO_CLOSE_DEADLINE_SECONDS", "profile flush deadline bound")
			C(store, "BindToClose", "profiles flush on BindToClose")
			local server = S("src/server/GameServer.lua")
			C(server, "pendingOrderedWrites", "ordered writes tracked for shutdown drain")
			C(server, "BindToClose", "ordered drain bound at shutdown")
		end,
	},
	{
		name = "FP5 336: Roblox API calls retry with exponential backoff",
		run = function()
			N(SecurityGuards.backoffDelay(1, 0), 1.0, 0.001, "attempt 1 backoff 1s")
			N(SecurityGuards.backoffDelay(2, 0), 2.0, 0.001, "attempt 2 backoff 2s")
			N(SecurityGuards.backoffDelay(3, 0), 4.0, 0.001, "attempt 3 backoff 4s")
			local attempts = 0
			local delays: { number } = {}
			local ok = SecurityGuards.withRetry(3, function(sec)
				table.insert(delays, sec)
			end, function()
				attempts += 1
				return attempts >= 3
			end)
			T(ok and attempts == 3, "flaky call lands on the third attempt")
			E(#delays, 2, "two backoff waits between three attempts")
			local failAttempts = 0
			local okFail = SecurityGuards.withRetry(2, function() end, function()
				failAttempts += 1
				return false
			end)
			T(not okFail and failAttempts == 2, "persistent failure exhausts attempts cleanly")
			local server = S("src/server/GameServer.lua")
			C(server, "awardBadgeWithRetry", "BadgeService awards go through backoff retry")
			C(server, "EXPONENTIAL_BACKOFF_MAX_ATTEMPTS", "ordered writes + pass checks retry")
			C(server, "okRead336", "CotD ordered read retries with backoff")
			C(server, "okOwnP", "claim-path pass check retries with backoff")
			local theme = S("src/client/ui/UiTheme.lua")
			C(theme, "attempt336", "Marketplace price fetches retry once with backoff")
			local hub = S("src/client/ui/HubSurface.lua")
			C(hub, "SocialService:PromptGameInvite", "social prompt stays pcall-wrapped")
		end,
	},
	{
		name = "FP5 337: loadout/party text filtered fail-closed, codes generated",
		run = function()
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 33701, "RenamePilot", profile)
			local okGood =
				GameCore.handleRenameLoadout(core, 33701, { slotIndex = 1, name = "RAM BOT" }, 10.0)
			T(okGood, "safe loadout name accepted")
			E(profile.BuildLoadouts[1].name, "RAM BOT", "clean name stored")
			local okLink, reasonLink = GameCore.handleRenameLoadout(
				core,
				33701,
				{ slotIndex = 1, name = "visit www.example.com now" },
				11.0
			)
			T(not okLink and reasonLink == "invalid_name", "external-link name rejected")
			E(profile.BuildLoadouts[1].name, "RAM BOT", "rejected name never overwrites")
			local server = S("src/server/GameServer.lua")
			C(server, "filterForBroadcast", "engine FilterStringAsync pass on rename")
			C(server, "invalid_name", "filter failure rejects before save")
			local filter = S("src/server/TextFilter.lua")
			C(filter, "FilterStringAsync", "TextService wrapper present")
			local depth = S("src/shared/RaceDepth.lua")
			C(depth, "partyCodeFor", "party codes are server-generated, never typed")
			T(RaceDepth.partyCodeFor("ffa", 33701) ~= "", "party code generates")
		end,
	},
	{
		name = "FP5 338/339: ServerHealth sampler + first-run funnel events",
		run = function()
			local sampler = Telemetry.newHealthSampler()
			for _ = 1, 60 do
				Telemetry.sampleHealth(sampler, 1 / 60)
			end
			local snap = Telemetry.healthSnapshot(sampler, 7, 150)
			E(snap.players, 7, "player count carried")
			E(snap.awakeParts, 150, "awake parts carried")
			N(snap.avgFrameMs, 1000 / 60, 0.01, "avg frame ms from heartbeat dt")
			local snap2 = Telemetry.healthSnapshot(sampler, 7, 150)
			E(snap2.frames, 0, "sampler resets after snapshot")
			Telemetry.clearBufferedEvents()
			Telemetry.logServerHealth(nil, snap)
			local events = Telemetry.bufferedEvents()
			E(#events, 1, "health heartbeat buffered headless")
			E(events[1].customFields.operation, "server_health", "health operation field")
			-- First-run funnel registry + logging.
			E(#Telemetry.FIRST_RUN_FUNNEL_STEPS, 7, "seven funnel steps")
			E(Telemetry.FIRST_RUN_FUNNEL_STEPS[1], "Joined", "funnel starts at Joined")
			E(Telemetry.FIRST_RUN_FUNNEL_STEPS[7], "StartedRun2", "funnel ends at StartedRun2")
			Telemetry.clearBufferedEvents()
			Telemetry.logFirstRunFunnelStep(nil, "StartedRun1")
			Telemetry.logFirstRunFunnelStep(nil, "BogusStep")
			local funnelEvents = Telemetry.bufferedEvents()
			E(#funnelEvents, 1, "bogus funnel step dropped")
			E(funnelEvents[1].customFields.step, "StartedRun1", "valid funnel step logged")
			T(Telemetry.isValidFirstRunStep("OpenedGarage"), "garage step valid")
			local server = S("src/server/GameServer.lua")
			for _, step in Telemetry.FIRST_RUN_FUNNEL_STEPS do
				if step ~= "OpenedGarage" then
					C(server, '"' .. step .. '"', "server emits funnel step " .. step)
				end
			end
			-- OpenedGarage is client-visible: HudController pings it.
			C(S("src/client/HudController.lua"), '"OpenedGarage"', "client pings OpenedGarage")
			C(server, "sampleHealth", "heartbeat samples feed the sampler")
		end,
	},
	{
		name = "FP5 340/341/342: air-brake, race adoption and monetization telemetry",
		run = function()
			-- Air-brake usage + overheat reach the run summary.
			local run = RunCore.createRun(1, 340, TrackSystem.defaultLevels(), false, false)
			for _ = 1, 35 do
				RunCore.step(run, 0.1, intent(true))
			end
			RunCore.endRun(run, "fuel")
			local summary = RunCore.settleRun(run, 1.0, false, false, false)
			T(summary ~= nil, "summary settles")
			T((summary.airBrakeUsageSeconds or 0) > 2.5, "summary carries brake usage")
			E(summary.overheatCount, 1, "summary carries overheat count")
			-- Reason distribution targets.
			local dist = Telemetry.reasonDistribution({ fuel = 45, integrity = 40, ground = 15 })
			N(dist.fuel, 0.45, 0.001, "fuel share 45%")
			N(dist.integrity, 0.40, 0.001, "hull share 40%")
			N(dist.ground, 0.15, 0.001, "ground share 15%")
			T(
				Telemetry.meetsReasonTargets({ fuel = 45, integrity = 40, ground = 15 }),
				"on-target distribution meets targets"
			)
			T(
				not Telemetry.meetsReasonTargets({ fuel = 90, integrity = 5, ground = 5 }),
				"skewed distribution misses targets"
			)
			Telemetry.clearBufferedEvents()
			Telemetry.logAirBrakeFuelTelemetry(nil, 4.2, 2, "fuel")
			local brakeEvents = Telemetry.bufferedEvents()
			E(#brakeEvents, 1, "air-brake telemetry logged")
			E(
				brakeEvents[1].customFields.action,
				"airbrake_fuel_telemetry",
				"telemetry action field"
			)
			-- Race adoption rates.
			local raceState = Telemetry.newRaceTelemetry()
			Telemetry.noteRaceQueueStart(raceState, true)
			Telemetry.noteRaceQueueStart(raceState, false)
			Telemetry.noteRaceCompletion(raceState)
			Telemetry.noteRaceCompletion(raceState)
			Telemetry.noteRaceRematch(raceState)
			local rates = Telemetry.raceAdoptionRates(raceState)
			E(rates.raceQueueStarts, 2, "queue starts counted")
			E(rates.raceCompletions, 2, "completions counted")
			N(rates.botBackfillRate, 0.5, 0.001, "bot backfill rate 50%")
			N(rates.rematchRate, 0.5, 0.001, "rematch rate 50%")
			N(rates.completionRate, 1.0, 0.001, "completion rate 100%")
			Telemetry.clearBufferedEvents()
			Telemetry.logRaceAdoption(nil, raceState)
			E(Telemetry.bufferedEvents()[1].customFields.action, "race_adoption", "adoption logged")
			-- Monetization funnel item keys.
			E(Telemetry.funnelItemKey("prod_2x_this_run"), "2xThisRun", "2xThisRun key")
			E(
				Telemetry.funnelItemKey("prod_emergency_refuel"),
				"EmergencyRefuel",
				"EmergencyRefuel key"
			)
			E(Telemetry.funnelItemKey("prod_starter_pack"), "StarterPack", "StarterPack key")
			E(Telemetry.funnelItemKey("prod_server_frenzy"), "ServerFrenzy", "ServerFrenzy key")
			E(Telemetry.funnelItemKey("pass_2x_rubble"), "2xPass", "2xPass key")
			E(Telemetry.funnelItemKey("cos_skin_gold"), "Cosmetics", "cosmetics roll up")
			Telemetry.clearBufferedEvents()
			Telemetry.logRobuxFunnel(nil, "PromptShown", "prod_2x_this_run")
			local funnel = Telemetry.bufferedEvents()
			E(funnel[1].customFields.itemKey, "2xThisRun", "funnel event carries itemKey")
			local server = S("src/server/GameServer.lua")
			C(server, "noteRaceQueueStart", "queue starts wired")
			C(server, "noteRaceCompletion", "completions wired")
			C(server, "logAirBrakeFuelTelemetry", "settle logs air-brake telemetry")
			C(server, "PurchaseCompleted", "receipt completion funnel wired")
		end,
	},
	{
		name = "FP5 343/344: VERSION badge in Settings + pre-publish CI checklist",
		run = function()
			E(Version.string(), "2.5.0", "current version is v2.5.0")
			local hud = S("src/client/HudController.lua")
			C(hud, "VersionBadge", "settings badge exists")
			C(hud, '"v" .. Version.string()', "badge reads the Version module")
			local script = S("ci/prepublish-check.sh")
			C(script, "print(", "script scans print spam")
			C(script, "stylua --check", "script runs stylua gate")
			C(script, "selene src tests", "script runs selene gate")
			C(script, "luau-lsp analyze", "script runs type gate")
			C(script, "lune run tests/run_tests", "script runs Lune + Monte Carlo gate")
			C(script, "task-final.json", "script verifies SelfTest verdict file")
			C(script, "failed", "script checks failed = 0")
			local ci = S(".github/workflows/ci.yml")
			C(ci, "prepublish-check.sh", "CI invokes the checklist script")
			C(ci, "PREPUBLISH_SKIP_TOOLS", "CI avoids duplicate tool runs in gates job")
		end,
	},
	{
		name = "FP5 345/347/348: listing assets, description, maturity + devices",
		run = function()
			T(LaunchReadiness.discoveryAssetsOk(), "discovery inventory complete")
			local assets = balance.LAUNCH.DISCOVERY_ASSETS
			E(#assets, 3, "icon + two thumbnails inventoried")
			for _, asset in assets do
				T(fs.isFile(asset.file), "asset file exists: " .. asset.file)
			end
			local byId: { [string]: any } = {}
			for _, asset in assets do
				byId[asset.id] = asset
			end
			E(byId.icon_square.width, 512, "icon width 512")
			E(byId.icon_square.height, 512, "icon height 512 (1:1)")
			E(byId.thumbnail_hero_run.width, 1920, "thumbnail 1 width 1920 (16:9)")
			E(byId.thumbnail_hero_run.height, 1080, "thumbnail 1 height 1080")
			E(byId.thumbnail_races.width, 1920, "thumbnail 2 width 1920 (16:9)")
			local prepublish = S("PRE_PUBLISH.md")
			C(prepublish, "Personalization / A-B", "A/B upload steps documented")
			C(prepublish, "15-20s", "trailer shot list documented")
			C(prepublish, "v1_live_", "live prefix documented")
			-- Description: emoji bullets, codes, group callout, valid copy.
			local okDesc, problems = LaunchReadiness.descriptionOk()
			T(okDesc, "description validates: " .. table.concat(problems, ","))
			local desc = balance.LAUNCH.EXPERIENCE_DESCRIPTION
			C(desc, "🚀", "rocket emoji bullet")
			C(desc, "🏆", "trophy emoji bullet")
			C(desc, "Join Railside Studio for +10% Rubble!", "group callout verbatim")
			C(desc, "LAUNCH", "launch code listed")
			C(desc, "ROCKET", "rocket code listed")
			C(desc, "DEMOLISH", "demolish code listed")
			N(balance.PAYOUT.GROUP_BONUS_MULT, 1.10, 0.001, "group bonus is +10%")
			-- Group bonus pays exactly +10% when active (zero when not).
			local run = RunCore.createRun(1, 347, TrackSystem.defaultLevels(), false, false)
			run.bankedScorePickups = 1000
			local _, plainFinal = RunCore.computePayout(run, 1.0, false, false, false, false)
			local _, groupFinal = RunCore.computePayout(run, 1.0, false, false, false, true)
			E(plainFinal, 1000, "plain payout unscaled")
			E(groupFinal, 1100, "group payout +10%")
			-- Maturity + devices pinned.
			T(LaunchReadiness.maturityOk(), "Ages 9+ / Mild answers pinned")
			T(LaunchReadiness.deviceCompatibilityOk(), "Phone/Tablet/Desktop/Console pinned")
			E(#LaunchReadiness.DEVICE_COMPATIBILITY, 4, "four device classes")
		end,
	},
	{
		name = "FP5 349/350: stress evaluator facts + Day-1/3/7 review cadence",
		run = function()
			-- Simulated 4-player facts pass the pinned stress evaluator
			-- (live 4-client session remains the manual step, PRE_PUBLISH).
			local samples: { number } = {}
			for _ = 1, 600 do
				table.insert(samples, 60)
			end
			local stressOk, stressProblems = LaunchReadiness.evaluateStressTest(
				samples,
				{ "suburbia", "main_street", "construction", "downtown" },
				600,
				4,
				10
			)
			T(stressOk, "simulated 4-racer facts pass: " .. table.concat(stressProblems, ","))
			local stressBad = LaunchReadiness.evaluateStressTest(
				{ 60, 60 },
				{ "suburbia" },
				60,
				2,
				0
			)
			T(not stressBad, "thin facts fail the evaluator")
			-- Review cadence + session-1 targets pinned to BRIEF section 10.
			T(LaunchReadiness.retentionTargetsOk(), "retention targets pinned")
			local targets = LaunchReadiness.RETENTION_TARGETS
			E(targets.medianSessionMinutesMin, 10, "median session floor 10m")
			E(targets.medianSessionMinutesMax, 13, "median session ceiling 13m")
			N(targets.d1RetentionMin, 0.10, 0.001, "D1 target 10%")
			N(targets.run1ToRun2ConversionMin, 0.50, 0.001, "Run1-to-Run2 target 50%")
			local day1 = LaunchReadiness.analyticsReviewChecksForDay(1)
			T(#day1 >= 1, "day-1 checks exist")
			local day7 = LaunchReadiness.analyticsReviewChecksForDay(7)
			local hasWeek2 = false
			for _, checkName in day7 do
				if checkName == "week2_update_shipped" then
					hasWeek2 = true
				end
			end
			T(hasWeek2, "day-7 checks include the Week 2 update")
			local preOk = LaunchReadiness.preStagedUpdatesOk()
			T(preOk, "Week 2 + Week 4 updates pre-staged")
			local prepublish = S("PRE_PUBLISH.md")
			C(prepublish, "Day-1", "review rhythm documented")
			C(prepublish, "Race simultaneously", "live stress session steps documented")
		end,
	},
}
