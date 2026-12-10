--!nonstrict
--[[
	Fix Pass 4 Section 11 (rows 306-325) — Pre-Publish QA, SelfTests,
	Performance & Launch Readiness (Lune mirror of the in-engine SelfTest).

	Rows 307-316 are CI SelfTest assertions (also in DemolitionSelfTest
	checkV24PrePublishQA). Rows 317-320 are Creator Hub / Discovery steps
	whose code-side halves live in balance.LAUNCH + LaunchReadiness.
	Rows 322-323 build the budgets/instrumentation; the final verdicts are
	real-device / real-account runs. Row 306 implements the wipe mechanism
	and segregation check only — nothing here executes a wipe.
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local CurrencyFormat = require("../src/shared/CurrencyFormat")
local DamageModel = require("../src/shared/DamageModel")
local GameCore = require("../src/shared/GameCore")
local Landscape = require("../src/shared/Landscape")
local LaunchReadiness = require("../src/shared/LaunchReadiness")
local MetaSystem = require("../src/shared/MetaSystem")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RaceCore = require("../src/shared/RaceCore")
local RunCore = require("../src/shared/RunCore")
local Telemetry = require("../src/shared/Telemetry")
local TextSafety = require("../src/shared/TextSafety")
local TrackSystem = require("../src/shared/TrackSystem")

local function assertTrue(cond, msg)
	if not cond then
		error(msg or "assertion failed")
	end
end

local function assertEq(got, want, label)
	assertTrue(
		got == want,
		string.format("%s: got %s want %s", label, tostring(got), tostring(want))
	)
end

local function countKeys(tbl)
	local n = 0
	for _k, _v in tbl do
		n += 1
	end
	return n
end

-- Sandbox smasher (row 307): drive a real RunCore run with server-impulse
-- impacts on generated segments until the wanted counter reaches target.
local function smashKind(kindWanted, target)
	local run = RunCore.createRun(1, 424242, TrackSystem.defaultLevels(), false, false)
	local function counter()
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

local function settleSandboxRun(run)
	if not run.ended then
		RunCore.endRun(run, "fuel")
	end
	return RunCore.settleRun(run, 1.0, false, false, false)
end

local function straightLineRunPayout(seed, isFirstRun)
	local run = RunCore.createRun(1, seed, TrackSystem.defaultLevels(), isFirstRun, false)
	for _i = 1, 6000 do
		if run.ended then
			break
		end
		RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1.0, airBrake = false })
	end
	local _base, finalRubble = RunCore.computePayout(run, 1.0, false, false)
	return finalRubble
end

return {
	{
		name = "FP4 row 306: dev wipe segregation + residue plan (mechanism only, never executed)",
		run = function()
			assertEq(ProfileCore.profileStoreName(true), "PlayerData_DevTest", "studio store")
			assertEq(ProfileCore.profileStoreName(false), "v1_live_PlayerData", "live store")
			assertEq(
				ProfileCore.leaderboardStoreName("CotD_2026-12-09", true),
				"DevTest_CotD_2026-12-09",
				"studio board"
			)
			assertEq(
				LaunchReadiness.profileStoreName(true),
				ProfileCore.profileStoreName(true),
				"shared/server store names agree (studio)"
			)
			assertEq(
				LaunchReadiness.leaderboardStoreName("WeeklyDist_2026-W50", false),
				ProfileCore.leaderboardStoreName("WeeklyDist_2026-W50", false),
				"shared/server board names agree (live)"
			)
			assertTrue(ProfileCore.segregationOk(true), "studio segregation")
			assertTrue(ProfileCore.segregationOk(false), "live segregation")
			assertTrue(LaunchReadiness.segregationOk(true), "shared studio segregation")
			local wipeStores = ProfileCore.orderedWipeStoreNames("2026-12-09", "2026-W50")
			assertEq(wipeStores[1], "v1_live_RaceWinsAllTime", "wipe store 1")
			assertEq(wipeStores[2], "v1_live_CotD_2026-12-09", "wipe store 2")
			assertEq(wipeStores[3], "v1_live_WeeklyDist_2026-W50", "wipe store 3")

			-- Exact audit residue (7,490m / 176,915 score / 65,170 Rubble) flags.
			local residue = ProfileCore.defaultData()
			residue.Rubble = 65170
			residue.BestDistance = 7490
			residue.BestScore = 176915
			local flagged, reasons = ProfileCore.classifyDevTestProfile(residue)
			assertTrue(flagged, "audit residue must classify as dev-test")
			assertEq(#reasons, 3, "all three residue signatures fire")
			local clean = ProfileCore.defaultData()
			clean.Rubble = 65169
			clean.BestDistance = 7489
			clean.BestScore = 176914
			local flaggedClean = ProfileCore.classifyDevTestProfile(clean)
			assertTrue(not flaggedClean, "just-below-residue profile must stay clean")

			local plan = ProfileCore.planDevDataWipe({ [9002] = residue, [9001] = clean })
			assertEq(#plan, 1, "plan lists only the residue profile")
			assertEq(plan[1], 9002, "plan userId")
			assertEq(residue.Rubble, 65170, "dry run must not mutate input")

			assertTrue(
				ProfileCore.authorizeDevDataWipe(ProfileCore.WIPE_CONFIRMATION_PHRASE),
				"exact phrase authorizes"
			)
			assertTrue(not ProfileCore.authorizeDevDataWipe("wipe it"), "wrong phrase refused")
			assertTrue(not ProfileCore.authorizeDevDataWipe(nil), "nil refused")
			assertTrue(not ProfileCore.authorizeDevDataWipe(""), "empty refused")
		end,
	},
	{
		name = "FP4 row 307: contract progression - smash 2 tankers + 2 cores + 2 propane, exact-once payout",
		run = function()
			local profile = ProfileCore.defaultData()
			profile.ContractsEconomyRescaled = true
			profile.ContractStreakProgress = 0
			profile.ActiveContracts = {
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
			local jobs = {
				{ kind = "tanker", reward = 95 },
				{ kind = "core", reward = 120 },
				{ kind = "explosive", reward = 85 },
			}
			local storedSum = 0
			local streakTotal = 0
			for _, job in jobs do
				local run = smashKind(job.kind, 2)
				local summary = settleSandboxRun(run)
				assertTrue(summary ~= nil, "sandbox settle for " .. job.kind)
				if job.kind == "tanker" then
					assertEq(summary.tankersDestroyed, 2, "tanker counter reaches 2/2")
				elseif job.kind == "core" then
					assertEq(summary.coresDestroyed, 2, "core counter reaches 2/2")
				else
					assertEq(summary.explosivesDetonated, 2, "propane counter reaches 2/2")
				end
				local completions, streakBonus = MetaSystem.applyRunToContracts(profile, summary)
				assertEq(#completions, 1, "exactly one completion for " .. job.kind)
				assertEq(completions[1].rewardRubble, job.reward, "stored reward paid exactly")
				storedSum += job.reward
				streakTotal += streakBonus
			end
			-- The 4x bug paid multiples of the stored reward; exact-once means
			-- the ledger is stored rewards plus the separate streak bonus only.
			assertEq(storedSum, 300, "stored rewards sum")
			assertEq(profile.Rubble, storedSum + streakTotal, "ledger = stored sum + streak bonus")
			assertEq(profile.ContractsCompleted, 3, "all 3 contracts completed")
		end,
	},
	{
		name = "FP4 row 308: race completeness - spawns, 3000m course, first-hit once, fuel for all, sorted podium",
		run = function()
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9101, "PrePubRacer", profile)
			local okQ, _reasonQ, resQ = GameCore.handleQueueRace(
				core,
				9101,
				{ raceMode = "bot_practice" },
				7000,
				"2026-12-09"
			)
			assertTrue(okQ and resQ ~= nil, "bot practice queue starts")
			local match = GameCore.getRaceMatchForUser(core, 9101)
			assertTrue(match ~= nil, "race match exists")
			assertEq(#match.racerOrder, 4, "human + 3 bots spawn")
			local botCount = 0
			for _, uid in match.racerOrder do
				if match.racers[uid].isBot then
					botCount += 1
				end
			end
			assertEq(botCount, 3, "3 AI bots present")
			assertTrue(match.segments[32] ~= nil, "course reaches the 2000m arch segment")
			local farPlan = RaceCore.ensureMatchSegment(match, 45)
			assertTrue(farPlan.distanceStart >= 2992, "course generates past 3000m, no void")

			local panelSeg, panelId, fuelSeg, fuelId
			for segIdx = 1, 30 do
				local seg = RaceCore.ensureMatchSegment(match, segIdx)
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
			assertTrue(panelId ~= nil and fuelId ~= nil, "race fixtures exist")
			local botId = match.racerOrder[2]
			local okClaim, ptsClaim = RaceCore.claimPartBreak(match, 9101, panelSeg, panelId, 7010)
			assertTrue(okClaim and ptsClaim > 0, "first hit claims the part")
			local okLate, ptsLate =
				RaceCore.reconcileBreak(match, botId, panelSeg, panelId, 10, 7011)
			assertTrue(not okLate and ptsLate == 0, "trailing racer paid zero for claimed part")
			match.racers[9101].run.fuel = 40
			match.racers[botId].run.fuel = 40
			assertTrue(RaceCore.claimPickup(match, 9101, fuelSeg, fuelId), "human refuels")
			assertTrue(RaceCore.claimPickup(match, botId, fuelSeg, fuelId), "bot refuels same slot")

			match.racers[9101].score = 500
			match.racers[match.racerOrder[2]].score = 200
			match.racers[match.racerOrder[3]].score = 100
			match.racers[match.racerOrder[4]].score = 50
			match.racers[9101].run.distance = 2005
			assertEq(RaceCore.checkFinish(match, 9101, 7020), 1, "sprint finish rank 1")
			for _, uid in match.racerOrder do
				RaceCore.noteRacerEnded(match, uid, 7021)
			end
			local podium = RaceCore.buildPodium(match, 9101)
			assertEq(#podium.entries, 4, "podium has 4 entries")
			assertEq(podium.entries[1].placementBonus, 500, "1st bonus 500")
			assertEq(podium.entries[2].placementBonus, 250, "2nd bonus 250")
			assertEq(podium.entries[3].placementBonus, 100, "3rd bonus 100")
			assertEq(podium.entries[4].placementBonus, 0, "4th bonus 0")
			for i = 1, #podium.entries - 1 do
				assertTrue(
					podium.entries[i].score >= podium.entries[i + 1].score,
					"podium entries sorted descending at " .. tostring(i)
				)
			end
		end,
	},
	{
		name = "FP4 row 309: Emergency Refuel on fuel AND hull in Normal, rejected in Daily Course and Races",
		run = function()
			local function freshRun(isCotD, isRace)
				return RunCore.createRun(
					1,
					4242,
					TrackSystem.defaultLevels(),
					false,
					isCotD == true,
					nil,
					nil,
					isRace == true
				)
			end
			local fuelRun = freshRun(false, false)
			RunCore.endRun(fuelRun, "fuel")
			assertTrue(fuelRun.awaitingContinue, "fuel end awaits continue in Normal")
			assertTrue(
				CurrencyFormat.canEmergencyRefuel(fuelRun, balance.EMERGENCY_REFUEL.MAX_PER_RUN),
				"UI mirror allows refuel after fuel end"
			)
			local okFuel, reasonFuel = RunCore.tryEmergencyRefuel(fuelRun)
			assertTrue(okFuel, "fuel refuel granted: " .. tostring(reasonFuel))
			assertTrue(fuelRun.fuel > 0, "fuel restored")

			local hullRun = freshRun(false, false)
			hullRun.integrity = 0
			RunCore.endRun(hullRun, "integrity")
			assertTrue(hullRun.awaitingContinue, "hull end awaits continue in Normal")
			local okHull, reasonHull = RunCore.tryEmergencyRefuel(hullRun)
			assertTrue(okHull, "hull refuel granted: " .. tostring(reasonHull))
			assertEq(
				math.floor(hullRun.integrity),
				math.floor(hullRun.maxIntegrity * balance.EMERGENCY_REFUEL.HULL_RESTORE_FRACTION),
				"hull restored to config fraction"
			)
			RunCore.endRun(hullRun, "integrity")
			local okSecond, reasonSecond = RunCore.tryEmergencyRefuel(hullRun)
			assertTrue(not okSecond, "second refuel in same run rejected")
			assertEq(reasonSecond, "max_refuels_used", "1x per run cap reason")

			local cotdRun = freshRun(true, false)
			RunCore.endRun(cotdRun, "fuel")
			assertTrue(not cotdRun.awaitingContinue, "Daily Course never awaits continue")
			local okCotd, reasonCotd = RunCore.tryEmergencyRefuel(cotdRun)
			assertTrue(not okCotd, "Daily Course refuel rejected")
			assertEq(reasonCotd, "disabled_on_cotd", "CotD reason")

			local raceRun = freshRun(false, true)
			RunCore.endRun(raceRun, "fuel")
			assertTrue(not raceRun.awaitingContinue, "Race never awaits continue")
			local okRace, reasonRace = RunCore.tryEmergencyRefuel(raceRun)
			assertTrue(not okRace, "race refuel rejected")
			assertEq(reasonRace, "race_mode_disabled", "race reason")
			local match = RaceCore.createMatch("prepub_309", "ffa", false, 7777, 1, {
				{ userId = 9101, name = "Racer" },
			}, 100)
			local okMatch, reasonMatch = RaceCore.requestEmergencyRefuel(match, 9101)
			assertTrue(not okMatch and reasonMatch == "race_mode_disabled", "match refuel rejected")

			local groundRun = freshRun(false, false)
			RunCore.endRun(groundRun, "ground")
			local okGround = RunCore.tryEmergencyRefuel(groundRun)
			assertTrue(not okGround, "ground crash never refuels")
		end,
	},
	{
		name = "FP4 row 310: economy pacing - Run 1 affords Upgrade 1, single track needs 15-20+ runs, no 2-3 run maxing",
		run = function()
			local cheapest = math.huge
			local trackTotals: { [string]: number } = {}
			for _, line in balance.UPGRADE_LINES do
				local cost = TrackSystem.getUpgradeCost(line.id, 0)
				assertTrue(cost ~= nil and cost > 0, "level 1 cost positive for " .. line.id)
				cheapest = math.min(cheapest, cost)
				local total = 0
				for lvl = 0, line.maxLevel - 1 do
					total += TrackSystem.getUpgradeCost(line.id, lvl)
				end
				trackTotals[line.trackId] = (trackTotals[line.trackId] or 0) + total
			end
			assertEq(cheapest, 35, "cheapest level 1 upgrade is the 35 RBL anchor")

			-- A brand-new profile (0 Rubble, 0 runs) cannot buy anything yet...
			local fresh = ProfileCore.defaultData()
			assertTrue(not MetaSystem.hasAffordableUpgrade(fresh), "no upgrade before Run 1")
			-- ...but one straight-line teaching run pays for Upgrade 1.
			local teachingPayout = straightLineRunPayout(424242, true)
			assertTrue(teachingPayout >= cheapest, "Run 1 payout affords Upgrade 1")
			local spender = ProfileCore.defaultData()
			spender.Rubble = teachingPayout
			local okBuy = TrackSystem.tryUpgradeLine(spender, "tank_capacity")
			assertTrue(okBuy, "Upgrade 1 purchasable after exactly 1 run")

			-- Even granting a generous 25,000 RBL per run (far above measured
			-- centre-line payouts), one track needs far more than 20 runs and
			-- all four tracks cannot be maxed in 2-3 runs.
			local generousPerRun = 25000
			local allTracks = 0
			for _, trackId in balance.TRACK_ORDER do
				local total = trackTotals[trackId]
				allTracks += total
				assertTrue(total >= 15 * generousPerRun, trackId .. " needs 15+ runs to max")
				assertTrue(total >= 20 * generousPerRun, trackId .. " needs 20+ runs to max")
			end
			assertTrue(allTracks > 3 * generousPerRun, "all tracks cannot max in 2-3 runs")
			assertTrue(
				trackTotals.guidance
					== math.min(
						trackTotals.engine,
						trackTotals.hull,
						trackTotals.warhead,
						trackTotals.guidance
					),
				"guidance is the cheapest single track (bound still holds)"
			)
		end,
	},
	{
		name = "FP4 row 311: WARHEAD/GUIDANCE denominators equal rendered cards times max level",
		run = function()
			local cardCounts: { [string]: number } = {}
			local sums: { [string]: number } = {}
			for _, line in balance.UPGRADE_LINES do
				cardCounts[line.trackId] = (cardCounts[line.trackId] or 0) + 1
				sums[line.trackId] = (sums[line.trackId] or 0) + line.maxLevel
			end
			local maxes = TrackSystem.getTrackMaxSums()
			assertEq(maxes.warhead, sums.warhead, "warhead denominator matches cards")
			assertEq(maxes.guidance, sums.guidance, "guidance denominator matches cards")
			assertEq(cardCounts.warhead, 5, "warhead renders 5 cards")
			assertEq(cardCounts.guidance, 4, "guidance renders 4 cards")
			assertEq(maxes.warhead, 100, "warhead denominator is 5 cards x 20 levels")
			assertEq(maxes.guidance, 80, "guidance denominator is 4 cards x 20 levels")
			assertEq(maxes.engine, 80, "engine denominator 4 x 20")
			assertEq(maxes.hull, 100, "hull denominator 5 x 20")
		end,
	},
	{
		name = "FP4 row 312: 5X CHAIN timer decay resets cleanly to 1X after over 3.0s without impact",
		run = function()
			local run = RunCore.createRun(1, 9002, TrackSystem.defaultLevels(), false, false)
			run.pos[2] = 60
			run.chainHits = 9
			run.chainMultiplier = 5
			run.lastHitTime = run.elapsed
			for _i = 1, 20 do
				RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
			end
			assertEq(run.chainMultiplier, 5, "chain still live at 2.0s")
			for _i = 1, 15 do
				RunCore.step(run, 0.1, { steerX = 0, steerY = 0, throttle = 1, airBrake = false })
			end
			assertTrue(run.elapsed >= 3.0, "over 3.0s elapsed without impact")
			assertEq(run.chainMultiplier, 1, "chain reset to 1X")
			assertEq(run.chainHits, 0, "chain hits cleared")
		end,
	},
	{
		name = "FP4 row 313: deep Stone/Steel hits deal meaningful net hull damage at max Hull + patch",
		run = function()
			local maxLevels = TrackSystem.defaultLevels()
			for _, line in balance.UPGRADE_LINES do
				maxLevels[line.id] = line.maxLevel
			end
			local maxStats = TrackSystem.computeStats(maxLevels)
			assertTrue(maxStats.hullRegenPerSec > 0, "nano-hull patch regen is running")
			local impulse = maxStats.massClass * math.max(15, maxStats.cruiseSpeed) * 0.52
			for _, case in
				{
					{ material = "stone", dist = 3000 },
					{ material = "stone", dist = 6000 },
					{ material = "steel", dist = 6000 },
					{ material = "steel", dist = 9000 },
				}
			do
				local cost = DamageModel.computeHullCost(
					case.material,
					impulse,
					maxStats,
					false,
					false,
					case.dist
				)
				assertTrue(cost >= 60, case.material .. " deep hit cost is meaningful")
				local netOver30s = cost - maxStats.hullRegenPerSec * 30
				assertTrue(netOver30s >= 30, case.material .. " out-damages 30s of regen")
			end
		end,
	},
	{
		name = "FP4 row 314: zero bare-R currency strings; Rubble uses RBL, Robux uses the hex symbol",
		run = function()
			for _, amount in { 0, 1, 35, 999, 37809, 65170, 11230503 } do
				assertTrue(
					not CurrencyFormat.hasBareRubbleAbbreviation(
						CurrencyFormat.formatRubble(amount)
					),
					"formatRubble clean at " .. tostring(amount)
				)
				assertTrue(
					not CurrencyFormat.hasBareRubbleAbbreviation(
						CurrencyFormat.formatRubbleDelta(amount)
					),
					"formatRubbleDelta clean at " .. tostring(amount)
				)
				assertTrue(
					not CurrencyFormat.hasBareRubbleAbbreviation(CurrencyFormat.formatRobux(amount)),
					"formatRobux clean at " .. tostring(amount)
				)
				assertEq(
					string.sub(CurrencyFormat.formatRobux(amount), 1, #CurrencyFormat.ROBUX_SYMBOL),
					CurrencyFormat.ROBUX_SYMBOL,
					"robux label leads with hex symbol"
				)
			end
			assertTrue(
				CurrencyFormat.hasBareRubbleAbbreviation("37,809 R"),
				"detector catches the banned bare form"
			)
			assertTrue(
				CurrencyFormat.hasBareRubbleAbbreviation("+1,200 R"),
				"detector catches signed bare form"
			)
			for id, item in balance.MONETIZATION do
				local label = CurrencyFormat.formatRobux(item.priceRobux)
				assertTrue(
					not CurrencyFormat.hasBareRubbleAbbreviation(label),
					"price label clean: " .. id
				)
				assertTrue(
					not CurrencyFormat.hasBareRubbleAbbreviation(item.name),
					"name has no bare R amount: " .. id
				)
			end
		end,
	},
	{
		name = "FP4 row 315: exterior scenery performance flags + pooled instance budget",
		run = function()
			assertEq(Landscape.MAX_EXTERIOR_PER_SEGMENT, 15, "exterior budget is 15 per segment")
			local flags = Landscape.EXTERIOR_FLAGS
			assertEq(flags.Anchored, true, "scenery Anchored")
			assertEq(flags.CanCollide, false, "scenery CanCollide off")
			assertEq(flags.CanTouch, false, "scenery CanTouch off")
			assertEq(flags.CanQuery, false, "scenery CanQuery off")
			assertEq(flags.CastShadow, false, "scenery CastShadow off")
			for _, themeId in { "suburbia", "main_street", "construction", "downtown", "landmark" } do
				local total = Landscape.exteriorTotalFor(themeId)
				assertTrue(15 >= total, "theme plan inside budget: " .. themeId)
			end
			assertEq(balance.PHYSICS.AWAKE_PART_BUDGET, 150, "awake part budget 150")
		end,
	},
	{
		name = "FP4 row 316: UPGRADE READY and Garage dot false when all tracks maxed",
		run = function()
			local profile = ProfileCore.defaultData()
			for lineId in profile.TrackLevels do
				profile.TrackLevels[lineId] = 20
			end
			profile.Rubble = 10000000
			assertTrue(not MetaSystem.hasPurchasableUpgrade(profile), "nothing purchasable at max")
			assertTrue(not MetaSystem.hasAffordableUpgrade(profile), "nothing affordable at max")
			assertTrue(MetaSystem.allUpgradesMaxed(profile), "all upgrades maxed verdict")

			local core = GameCore.create()
			GameCore.addPlayer(core, 9401, "MaxedPilot", profile)
			local okStart =
				GameCore.handleStartRun(core, 9401, { isCotD = false }, 5000, "2026-12-09")
			assertTrue(okStart, "maxed profile can still fly")
			local run = core.sessions[9401].activeRun
			RunCore.endRun(run, "fuel")
			local okSettle, _reason, res =
				GameCore.handleSettleRun(core, 9401, { runId = run.runId }, 5001, "2026-12-09")
			assertTrue(okSettle and res ~= nil, "maxed settle succeeds")
			assertEq(res.hasAffordableUpgrade, false, "settle payload: no affordable upgrade")
			assertEq(res.allUpgradesMaxed, true, "settle payload: all maxed")
			assertEq(res.hasPurchasableUpgrade, false, "settle payload: none purchasable")

			profile.TrackLevels.tank_capacity = 19
			assertTrue(MetaSystem.hasPurchasableUpgrade(profile), "one line left is purchasable")
			assertTrue(MetaSystem.hasAffordableUpgrade(profile), "one line left is affordable")
		end,
	},
	{
		name = "FP4 row 317: Creator Hub checklist pinned to approved prices (IDs stay 0 placeholders, never invented)",
		run = function()
			local okCatalog, problems = LaunchReadiness.catalogMatchesApproved()
			assertTrue(
				okCatalog,
				"catalog matches approved prices: " .. table.concat(problems, ",")
			)
			local checklist = LaunchReadiness.creatorHubChecklist()
			assertEq(
				#checklist,
				countKeys(balance.MONETIZATION),
				"checklist covers every catalog item"
			)
			for _, entry in checklist do
				local item = balance.MONETIZATION[entry.id]
				assertTrue(item ~= nil, "checklist id exists in catalog: " .. entry.id)
				assertEq(entry.priceRobux, item.priceRobux, "checklist price matches catalog")
				assertEq(entry.productId, item.productId, "checklist productId matches catalog")
				if entry.productId == 0 then
					assertEq(entry.status, "awaiting_creator_hub_creation", "placeholder status")
				end
				assertTrue(not item.grantsPower, "no power item: " .. entry.id)
			end
			assertEq(
				balance.MONETIZATION.pass_2x_rubble.launchWeekPriceRobux,
				149,
				"launch week price"
			)
			assertEq(LaunchReadiness.APPROVED_PRICES.pass_2x_rubble, 249, "2x pass approved price")
			assertEq(
				LaunchReadiness.APPROVED_PRICES.prod_server_frenzy,
				129,
				"frenzy approved price"
			)
			assertEq(
				LaunchReadiness.APPROVED_PRICES.prod_emergency_refuel,
				25,
				"refuel approved price"
			)
		end,
	},
	{
		name = "FP4 rows 318-320: maturity answers, discovery asset files/dimensions, description highlights + codes",
		run = function()
			assertTrue(
				LaunchReadiness.maturityOk(),
				"maturity answers pin Ages 9+ Mild empty-structure rules"
			)
			local answers = LaunchReadiness.maturityAnswers()
			assertEq(answers.ratingLabel, "Ages 9+", "rating label")
			assertEq(answers.contentMaturity, "Mild", "content maturity")

			assertTrue(LaunchReadiness.discoveryAssetsOk(), "three discovery assets inventoried")
			for _, asset in balance.LAUNCH.DISCOVERY_ASSETS do
				local content = fs.readFile(asset.file)
				assertTrue(
					type(content) == "string" and #content > 24,
					"asset readable: " .. asset.file
				)
				assertEq(string.byte(content, 2), 80, "PNG signature P: " .. asset.file)
				local w = string.byte(content, 17) * 16777216
					+ string.byte(content, 18) * 65536
					+ string.byte(content, 19) * 256
					+ string.byte(content, 20)
				local h = string.byte(content, 21) * 16777216
					+ string.byte(content, 22) * 65536
					+ string.byte(content, 23) * 256
					+ string.byte(content, 24)
				assertEq(w, asset.width, "asset width " .. asset.file)
				assertEq(h, asset.height, "asset height " .. asset.file)
			end

			local okDesc, problems = LaunchReadiness.descriptionOk()
			assertTrue(okDesc, "description highlights ok: " .. table.concat(problems, ","))
			local firstCode = balance.LAUNCH.LAUNCH_REDEEM_CODES[1]
			assertTrue(balance.REDEEM_CODES[firstCode] ~= nil, "listed launch code is redeemable")
		end,
	},
	{
		name = "FP4 row 321: TextSafety pure gate, GameCore rename rejection, zero external links in src",
		run = function()
			local okLink, _c1, reasonLink = TextSafety.filterUserText("visit www.example dot com")
			assertTrue(not okLink and reasonLink == "external_link", "link text rejected")
			local okUrl = TextSafety.filterUserText("https://discord.gg/abcdef")
			assertTrue(not okUrl, "discord invite rejected")
			local okClean, cleaned = TextSafety.filterUserText("ram bot 2")
			assertTrue(okClean, "clean loadout name passes")
			assertEq(cleaned, "RAM BOT 2", "sanitized uppercase name")
			local okEmpty = TextSafety.filterUserText("!!! ###")
			assertTrue(not okEmpty, "empty-after-sanitize rejected")
			local okType = TextSafety.filterUserText(nil)
			assertTrue(not okType, "non-string rejected")
			assertTrue(
				TextSafety.containsExternalLink("join my roblox.com group"),
				"domain detected"
			)
			assertTrue(not TextSafety.containsExternalLink("RAM BOT"), "clean name has no link")
			for id, item in balance.MONETIZATION do
				assertTrue(
					not TextSafety.containsExternalLink(item.name),
					"catalog name clean: " .. id
				)
			end
			for _, tmpl in balance.CONTRACTS.TEMPLATES do
				assertTrue(not TextSafety.containsExternalLink(tmpl.title), "contract title clean")
			end
			assertTrue(
				not TextSafety.containsExternalLink(balance.LAUNCH.EXPERIENCE_DESCRIPTION),
				"description has no external link"
			)

			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9501, "RenamePilot", profile)
			local okBad, reasonBad = GameCore.handleRenameLoadout(
				core,
				9501,
				{ slotIndex = 1, name = "go to example.com now" },
				6000
			)
			assertTrue(
				not okBad and reasonBad == "invalid_name",
				"link rename rejected at GameCore"
			)
			local okGood =
				GameCore.handleRenameLoadout(core, 9501, { slotIndex = 1, name = "ram bot" }, 6001)
			assertTrue(okGood, "clean rename accepted")
			assertEq(profile.BuildLoadouts[1].name, "RAM BOT", "rename stored sanitized")

			-- Source scan: no external links anywhere in game code. The
			-- TextSafety module itself is the detector and legitimately
			-- lists the banned patterns, so it is the one excluded file.
			local banned = { "http://", "https://", "www.", "discord.gg", "bit.ly", "youtube.com" }
			local scanned = 0
			local function scanDir(dir)
				for _, entry in fs.readDir(dir) do
					local entryName = entry
					if type(entry) == "table" then
						entryName = entry.name
					end
					local full = dir .. "/" .. tostring(entryName)
					local dirOk = pcall(function()
						return fs.readDir(full)
					end)
					if dirOk then
						scanDir(full)
					elseif string.sub(tostring(entryName), -4) == ".lua" then
						if full ~= "src/shared/TextSafety.lua" then
							local content = fs.readFile(full)
							scanned += 1
							for _, pattern in banned do
								assertTrue(
									string.find(content, pattern, 1, true) == nil,
									"external link pattern " .. pattern .. " in " .. full
								)
							end
						end
					end
				end
			end
			scanDir("src")
			assertTrue(scanned >= 30, "source scan covered the tree")
		end,
	},
	{
		name = "FP4 row 322: FPS sampler + stress-test evaluator budgets (device verdict stays manual)",
		run = function()
			assertEq(LaunchReadiness.PERF.STRESS_DURATION_SECONDS, 600, "10 minute stress duration")
			assertEq(LaunchReadiness.PERF.MIN_LOCKED_FPS, 55, "locked floor 55 FPS")
			assertEq(LaunchReadiness.PERF.MIN_RACERS, 4, "4+ racers during stress")
			local sampler = LaunchReadiness.newFpsSampler()
			for _i = 1, 120 do
				LaunchReadiness.samplerAddFrame(sampler, 1 / 60)
			end
			assertEq(sampler.currentFps, 60, "sampler reports 60 FPS at 60Hz frames")
			assertTrue(#sampler.samples >= 1, "sampler bucketed at least one 1s sample")

			local goodSamples: { number } = {}
			for _i = 1, 600 do
				table.insert(goodSamples, 58)
			end
			local themes = { "suburbia", "main_street", "construction", "downtown" }
			local okGood, problemsGood, statsGood =
				LaunchReadiness.evaluateStressTest(goodSamples, themes, 600, 4, 25)
			assertTrue(okGood, "locked 58 FPS stress passes: " .. table.concat(problemsGood, ","))
			assertEq(math.floor(statsGood.avgFps), 58, "stress avg fps")
			assertEq(statsGood.minFps, 58, "stress min fps")

			local dipped: { number } = {}
			for _i = 1, 600 do
				table.insert(dipped, 58)
			end
			dipped[300] = 40
			local okDip = LaunchReadiness.evaluateStressTest(dipped, themes, 600, 4, 25)
			assertTrue(not okDip, "a dip below 55 fails the locked-fps verdict")
			local okShort = LaunchReadiness.evaluateStressTest(goodSamples, themes, 300, 4, 25)
			assertTrue(not okShort, "under 10 minutes fails")
			local okTheme = LaunchReadiness.evaluateStressTest(
				goodSamples,
				{ "suburbia", "main_street" },
				600,
				4,
				25
			)
			assertTrue(not okTheme, "missing Downtown fails")
			local okRacers = LaunchReadiness.evaluateStressTest(goodSamples, themes, 600, 2, 25)
			assertTrue(not okRacers, "2 racers fails the 4+ requirement")

			-- Server-side accumulation via flight intent payloads (row 322).
			local core = GameCore.create()
			GameCore.addPlayer(core, 9601, "PerfPilot", ProfileCore.defaultData())
			GameCore.handleStartRun(core, 9601, { isCotD = false }, 7000, "2026-12-09")
			local runId = core.sessions[9601].runNonce
			local okIntent, _r, state = GameCore.handleFlightIntent(core, 9601, {
				runId = runId,
				steerX = 0,
				steerY = 0,
				throttle = 1,
				fps = 58,
			}, 0.1, 7000.5)
			assertTrue(okIntent and state ~= nil, "intent with fps accepted")
			assertEq(core.sessions[9601].fpsSamplesCount, 1, "fps sample recorded")
			assertEq(core.sessions[9601].fpsMin, 58, "fps min recorded")
			local okNanFps = GameCore.handleFlightIntent(core, 9601, {
				runId = runId,
				steerX = 0,
				steerY = 0,
				throttle = 1,
				fps = 0 / 0,
			}, 0.1, 7000.6)
			assertTrue(okNanFps, "NaN fps never rejects flight")
			assertEq(core.sessions[9601].fpsSamplesCount, 1, "NaN fps sample ignored")
		end,
	},
	{
		name = "FP4 row 323: blind-playtest simulated facts Run1-Run5 (real fresh-account verdict stays manual)",
		run = function()
			local teachPlan = CanyonGenerator.generateSegment(999, 1, true)
			local teachingOk = teachPlan.isTeaching == true
			for _, part in teachPlan.parts do
				if part.materialId ~= "glass" then
					teachingOk = false
				end
			end
			local cheapest = math.huge
			for _, line in balance.UPGRADE_LINES do
				cheapest = math.min(cheapest, TrackSystem.getUpgradeCost(line.id, 0))
			end
			local run1Payout = straightLineRunPayout(424242, true)
			local refuelRun = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), true, false)
			RunCore.endRun(refuelRun, "integrity")
			local match = RaceCore.createMatch("playtest_323", "ffa", false, 7777, 1, {
				{ userId = 9701, name = "FreshHuman" },
				{ userId = 9702, name = "FreshBot" },
			}, 100)
			match.racers[9701].score = 300
			match.racers[9702].score = 100
			RaceCore.noteRacerEnded(match, 9701, 110)
			RaceCore.noteRacerEnded(match, 9702, 111)
			local podium = RaceCore.buildPodium(match, 9701)
			local facts = {
				teaching_stretch_ok = teachingOk,
				run1_affords_upgrade1 = run1Payout >= cheapest,
				starter_hidden_before_run3 = not CurrencyFormat.shouldShowStarterPack(
					2,
					false,
					false
				),
				starter_shown_after_run3 = CurrencyFormat.shouldShowStarterPack(3, false, false),
				emergency_refuel_pops_on_crash = refuelRun.awaitingContinue == true,
				bot_race_reaches_podium = #podium.entries == 2 and podium.entries[1].userId == 9701,
				runsCompleted = 5,
			}
			local okPlay, problems = LaunchReadiness.evaluateBlindPlaytest(facts)
			assertTrue(
				okPlay,
				"simulated blind playtest facts pass: " .. table.concat(problems, ",")
			)
			facts.starter_shown_after_run3 = false
			local okMissing = LaunchReadiness.evaluateBlindPlaytest(facts)
			assertTrue(not okMissing, "a missing step fails the evaluator honestly")
		end,
	},
	{
		name = "FP4 row 324: all five AnalyticsService custom events fire (headless buffer mirror)",
		run = function()
			assertEq(#Telemetry.EVENT_NAMES, 5, "five canonical events")
			assertEq(#LaunchReadiness.ANALYTICS_EVENTS, 5, "five readiness events")
			for i = 1, 5 do
				assertEq(
					Telemetry.EVENT_NAMES[i],
					LaunchReadiness.ANALYTICS_EVENTS[i],
					"event name mirror at " .. tostring(i)
				)
			end
			Telemetry.clearBufferedEvents()
			Telemetry.logSessionStart(nil, 2, "engine=3", 3)
			Telemetry.logRunStart(nil, 4242, "engine=3", 1, false, false)
			Telemetry.logRunEnd(nil, "fuel", 1500, 5, 5000, 300, 4, 1, false, false)
			Telemetry.logEconomyEvent(nil, "upgrade_line", "tank_capacity", 35)
			Telemetry.logErrorBreadcrumb(nil, "profile_load", "Player_1")
			local seen: { [string]: boolean } = {}
			for _, ev in Telemetry.bufferedEvents() do
				seen[ev.eventName] = true
			end
			for _, eventName in Telemetry.EVENT_NAMES do
				assertTrue(seen[eventName] == true, "event fired: " .. eventName)
			end
			Telemetry.clearBufferedEvents()
		end,
	},
	{
		name = "FP4 row 325: Update 1 (Week 2 volcano/industrial) and Update 2 (Week 4 boss core) pre-staged",
		run = function()
			local okUpdates, problems = LaunchReadiness.preStagedUpdatesOk()
			assertTrue(okUpdates, "two pre-staged updates: " .. table.concat(problems, ","))
			local updates = balance.LIVE_OPS_UPDATES
			assertEq(updates[1].week, 2, "update 1 ships week 2")
			assertEq(updates[2].week, 4, "update 2 ships week 4")
			assertTrue(
				string.find(updates[1].description, "Volcano/Industrial", 1, true) ~= nil,
				"update 1 is the volcano/industrial theme"
			)
			assertTrue(
				string.find(updates[2].description, "Giant Boss Landmark Core", 1, true) ~= nil,
				"update 2 is the giant boss landmark core event"
			)
			for _, update in updates do
				for _, cosmeticId in update.cosmeticIds do
					assertTrue(
						balance.MONETIZATION[cosmeticId] ~= nil,
						"pre-staged cosmetic exists in catalog: " .. cosmeticId
					)
				end
			end
			local archetypes: { [string]: boolean } = {}
			for _, archetypeId in CanyonGenerator.ARCHETYPES do
				archetypes[archetypeId] = true
			end
			assertTrue(archetypes.skyway_arch == true, "update 1 skyway archetype is authored")
		end,
	},
}
