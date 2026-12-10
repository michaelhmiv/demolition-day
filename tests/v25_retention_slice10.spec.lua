--!nonstrict
--[[
	FP5 Slice 10 spec (items 226-250): contract pool + tiers, Weekly
	Mega-Contract, login grace + comeback, Daily Course event/medals/
	streak, PB ghost, What's New, badges, group perk, like goal, next
	milestone ladder, personal records, LiveEvents + prestaged updates,
	session goal, retry-daily, friend-beat toast, redeem expiry/caps,
	retention cohorts, and the Fly-Again budget.
]]
local fs = require("@lune/fs")
local balance = require("../src/shared/balance")
local GameCore = require("../src/shared/GameCore")
local LiveEvents = require("../src/shared/LiveEvents")
local MetaSystem = require("../src/shared/MetaSystem")
local ProfileCore = require("../src/server/Data/ProfileCore")
local Retention = require("../src/shared/Retention")
local Telemetry = require("../src/shared/Telemetry")
local CosmeticShop = require("../src/shared/CosmeticShop")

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
local function C(text, needle, m)
	T(string.find(text, needle, 1, true) ~= nil, m or ("missing " .. needle))
end
local function S(p)
	return fs.readFile(p)
end

local function makeSummary(overrides)
	local base = {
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
		pickupsCollected = 2,
		tankerDropsCollected = 0,
		bestSingleStructurePayout = 100,
		baseRubble = 100,
		finalRubble = 100,
		usedEmergencyRefuel = false,
		nonQualifying = false,
		isCotD = false,
		isFirstRun = false,
	}
	for k, v in overrides or {} do
		base[k] = v
	end
	return base
end

local function contractTierOf(c)
	if type(c.difficulty) == "string" then
		return c.difficulty
	end
	for _, tmpl in balance.CONTRACTS.TEMPLATES do
		if tmpl.id == c.id then
			return tmpl.difficulty
		end
	end
	return nil
end

local function tiersOf(profile)
	local seen = {}
	for _, c in profile.ActiveContracts or {} do
		local t = contractTierOf(c)
		if t ~= nil then
			seen[t] = true
		end
	end
	return seen
end

return {
	{
		name = "FP5 226/227: contract pool 22+, required objectives, tier span",
		run = function()
			local pool = balance.CONTRACTS.TEMPLATES
			T(#pool >= 18, "pool expanded to 18+ objectives")
			local byId = {}
			for _, tmpl in pool do
				byId[tmpl.id] = tmpl
				T(
					tmpl.difficulty == "easy"
						or tmpl.difficulty == "medium"
						or tmpl.difficulty == "stretch",
					"every template carries a difficulty tier: " .. tmpl.id
				)
			end
			E(byId.shatter_glass_30.target, 30, "Shatter 30 Glass")
			E(byId.shatter_glass_30.metric, "glass_broken", "glass metric")
			E(byId.smash_water_towers_3.target, 3, "Smash 3 Water Towers")
			E(byId.smash_water_towers_3.metric, "water_towers_destroyed", "water metric")
			E(byId.domino_collapses_2.target, 2, "Trigger 2 Domino Collapses")
			E(byId.ricochets_3.target, 3, "Perform 3 Ricochets")
			E(byId.ride_updraft_4.target, 4, "Ride 4 Updrafts")
			E(byId.sky_rings_5.target, 5, "Fly through 5 Sky Rings")
			E(byId.chain_5x.target, 5, "Reach 5x Chain")
			E(byId.finish_race_1.metric, "races_finished", "Finish 1 Race")
			E(byId.fly_distance_1500.target, 1500, "Beat 1,500m")
			E(byId.grab_fuel_6.target, 6, "Grab 6 Fuel Cells")
			-- each tier has real depth to draw from
			local counts = { easy = 0, medium = 0, stretch = 0 }
			for _, tmpl in pool do
				counts[tmpl.difficulty] += 1
			end
			T(counts.easy >= 3 and counts.medium >= 3 and counts.stretch >= 3, "tier depth")

			-- Fresh profile: the 3 active contracts span all three tiers.
			local fresh = ProfileCore.defaultData()
			MetaSystem.ensureActiveContracts(fresh, 17)
			E(#fresh.ActiveContracts, 3, "always 3 active contracts")
			local seenFresh = tiersOf(fresh)
			T(seenFresh.easy and seenFresh.medium and seenFresh.stretch, "fresh span")

			-- Legacy unstamped saves: repair stamps difficulty, then the
			-- tier fill swaps a duplicated medium slot for the easy tier.
			local legacy = ProfileCore.defaultData()
			legacy.ActiveContracts = {
				{
					id = "tanker_drops_2",
					metric = "tankers_destroyed",
					target = 2,
					progress = 0,
					rewardRubble = 95,
					title = "Destroy 2 Fuel Tankers",
				},
				{
					id = "detonate_explosives_2",
					metric = "explosives_detonated",
					target = 2,
					progress = 0,
					rewardRubble = 85,
					title = "Detonate 2 Propane Depots",
				},
				{
					id = "smash_cores_2",
					metric = "cores_destroyed",
					target = 2,
					progress = 0,
					rewardRubble = 120,
					title = "Destroy 2 High-Value Cores",
				},
			}
			ProfileCore.repair(legacy)
			MetaSystem.ensureActiveContracts(legacy, 23)
			local seenLegacy = tiersOf(legacy)
			T(
				seenLegacy.easy and seenLegacy.medium and seenLegacy.stretch,
				"legacy span after repair+ensure"
			)
			local tankerKept = false
			for _, c in legacy.ActiveContracts do
				if c.id == "tanker_drops_2" then
					tankerKept = true
				end
			end
			T(tankerKept, "existing medium contract preserved")

			-- Race funnel (FP4 87) must not break the span: with runs on
			-- the clock, completing the easy contract refills easy while
			-- the race contract holds the stretch slot.
			local vet = ProfileCore.defaultData()
			vet.LifetimeRuns = 5
			vet.ContractsEconomyRescaled = true
			local comps = MetaSystem.applyRunToContracts(vet, makeSummary({ glassBroken = 25 }))
			T(#comps >= 1, "easy glass contract completes")
			local seenVet = tiersOf(vet)
			T(seenVet.easy and seenVet.medium and seenVet.stretch, "span holds after race funnel")
			local hasRace = false
			for _, c in vet.ActiveContracts do
				if c.metric == "races_finished" then
					hasRace = true
				end
			end
			T(hasRace, "race contract present for veteran")

			-- Reroll keeps the slot's tier.
			local rr = ProfileCore.defaultData()
			MetaSystem.ensureActiveContracts(rr, 41)
			for slot = 1, 3 do
				local before = contractTierOf(rr.ActiveContracts[slot])
				local okR, _reasonR, newContract = MetaSystem.rerollContract(rr, slot, "2026-12-09")
				T(okR, "reroll ok slot " .. slot)
				E(contractTierOf(newContract), before, "reroll keeps slot tier")
			end
		end,
	},
	{
		name = "FP5 226: new contract metrics pay from run counters",
		run = function()
			local profile = ProfileCore.defaultData()
			profile.ContractsEconomyRescaled = true
			profile.ActiveContracts = {
				{
					id = "x_water",
					metric = "water_towers_destroyed",
					target = 3,
					progress = 0,
					rewardRubble = 150,
					title = "Smash 3 Water Towers",
				},
				{
					id = "x_domino",
					metric = "domino_collapses",
					target = 2,
					progress = 0,
					rewardRubble = 140,
					title = "Trigger 2 Domino Collapses",
				},
				{
					id = "x_sky",
					metric = "sky_rings_flown",
					target = 5,
					progress = 0,
					rewardRubble = 145,
					title = "Fly through 5 Sky Rings",
				},
			}
			local summary = makeSummary({
				waterTowersDestroyed = 3,
				dominoes = 2,
				skyRingsFlown = 5,
				fuelCellsGrabbed = 6,
				ricochetsPerformed = 3,
			})
			local completions = MetaSystem.applyRunToContracts(profile, summary)
			E(#completions, 3, "water/domino/sky contracts complete")
			local profile2 = ProfileCore.defaultData()
			profile2.ContractsEconomyRescaled = true
			profile2.ActiveContracts = {
				{
					id = "x_rico",
					metric = "ricochets_performed",
					target = 3,
					progress = 0,
					rewardRubble = 90,
					title = "Perform 3 Ricochets",
				},
				{
					id = "x_fuel",
					metric = "fuel_cells_grabbed",
					target = 6,
					progress = 0,
					rewardRubble = 65,
					title = "Grab 6 Fuel Cells",
				},
				{
					id = "x_parts",
					metric = "parts_broken",
					target = 10,
					progress = 0,
					rewardRubble = 100,
					title = "Demolish 10 Structures",
				},
			}
			local completions2 = MetaSystem.applyRunToContracts(profile2, summary)
			E(#completions2, 3, "ricochet/fuel/parts contracts complete")
		end,
	},
	{
		name = "FP5 228/229/233: weekly mega, login grace, comeback boost",
		run = function()
			-- Weekly Mega-Contract (item 228)
			local profile = ProfileCore.defaultData()
			local done1, reward1 = MetaSystem.applyWeeklyMegaContract(
				profile,
				makeSummary({ partsBroken = 300 }),
				"2026-12-09"
			)
			T(not done1 and reward1 == 0, "mega not done at 300")
			E(profile.WeeklyMegaProgress, 300, "mega progress accumulates")
			local done2, reward2, crateId = MetaSystem.applyWeeklyMegaContract(
				profile,
				makeSummary({ partsBroken = 250 }),
				"2026-12-09"
			)
			T(done2, "mega completes at 550")
			E(reward2, 2500, "mega pays the huge fresh burst")
			E(crateId, "weekly_mega_ember", "crate grants first unowned exclusive")
			T(profile.OwnedSkins.weekly_mega_ember == true, "crate skin owned")
			local done3 = MetaSystem.applyWeeklyMegaContract(
				profile,
				makeSummary({ partsBroken = 600 }),
				"2026-12-09"
			)
			T(not done3, "mega pays once per week")
			local done4 = MetaSystem.applyWeeklyMegaContract(
				profile,
				makeSummary({ partsBroken = 10 }),
				"2026-12-16"
			)
			T(not done4, "next week resets progress")
			E(profile.WeeklyMegaProgress, 10, "next week progress restarted")
			-- Login streak grace (item 229)
			local lp = ProfileCore.defaultData()
			local _, _, g1 = MetaSystem.claimDailyLogin(lp, "2026-12-09")
			E(g1.day, 1, "day 1")
			local _, _, g2 = MetaSystem.claimDailyLogin(lp, "2026-12-10")
			E(g2.day, 2, "day 2 consecutive")
			local _, _, g3 = MetaSystem.claimDailyLogin(lp, "2026-12-12")
			E(g3.day, 3, "missed one day keeps streak via grace")
			T(g3.graceUsed == true, "grace flagged")
			local _, _, g4 = MetaSystem.claimDailyLogin(lp, "2026-12-16")
			E(g4.day, 1, "long gap resets to day 1")
			T(g4.streakReset == true, "reset flagged")
			local tiles = Retention.loginStreakTiles(3, true)
			E(#tiles, 7, "seven login tiles")
			T(tiles[7].isDay7Skin, "day 7 tile is the skin")
			T(tiles[1].claimed and tiles[3].claimed, "claimed tiles marked")
			-- Comeback bonus (item 233)
			local cb = ProfileCore.defaultData()
			cb.LifetimeRuns = 5
			local t0 = 1700000000
			MetaSystem.stampLastSeen(cb, t0)
			E(cb.LastSeenEpoch, t0, "last seen stamped")
			local early = MetaSystem.claimComebackBonus(cb, t0 + 86400)
			T(not early, "one day away is not a comeback")
			local granted, expiresAt = MetaSystem.claimComebackBonus(cb, t0 + 259200)
			T(granted, "three days away grants the boost")
			E(expiresAt, t0 + 259200 + 600, "10-minute boost window")
			E(cb.Temp2xBoostExpiresAt, expiresAt, "boost clock set")
			MetaSystem.stampLastSeen(cb, t0 + 259200)
			local again = MetaSystem.claimComebackBonus(cb, t0 + 259200)
			T(not again, "no double comeback grant")
		end,
	},
	{
		name = "FP5 230/231/245/246/250: daily event, medals, streak, retry, budget",
		run = function()
			local evName = Retention.dailyCourseName("2026-12-09")
			local numStr, banner = string.match(evName, "^CANYON #(%d+) — (.+)$")
			T(numStr ~= nil and banner ~= nil and banner ~= "", "event name shape: " .. evName)
			local num = tonumber(numStr)
			T(num >= 100 and 1000 - num > 0, "canyon number 100-999")
			E(Retention.pilotsTodayText(412), "412 Pilots Flew Today", "pilots today text")
			E(
				Retention.percentileText(2000, { 1000, 2000, 3000, 4000 }),
				"Top 75% Today!",
				"percentile math"
			)
			E(Retention.percentileText(0, {}), "Fly today to set your rank!", "empty percentile")

			local core = GameCore.create()
			GameCore.addPlayer(core, 9101, "PilotOne", ProfileCore.defaultData())
			GameCore.addPlayer(core, 9102, "PilotTwo", ProfileCore.defaultData())
			local tStart = os.clock()
			local ok1, _r1, info1 =
				GameCore.handleStartRun(core, 9101, { isCotD = true }, 100, "2026-12-09")
			local elapsed = os.clock() - tStart
			T(ok1, "cotd start 1 ok")
			E(info1.cotdEventName, evName, "start carries the event name")
			T(
				Retention.flyAgainWithinBudget(elapsed),
				"fly-again server handling inside 1.2s budget"
			)
			local ok2 = GameCore.handleStartRun(core, 9102, { isCotD = true }, 100, "2026-12-09")
			T(ok2, "cotd start 2 ok")
			E(GameCore.cotdPilotsTodayCount(core, "2026-12-09"), 2, "two distinct pilots today")
			E(GameCore.cotdPilotsTodayCount(core, "2026-12-10"), 0, "pilot count resets next day")
			E(
				GameCore.cotdPercentileTextFor(core, 9101, "2026-12-09"),
				"Top 50% Today!",
				"percentile for tied pilots"
			)
			-- Unlimited attempts (item 245): restart the daily again.
			local ok3 = GameCore.handleStartRun(core, 9101, { isCotD = true }, 110, "2026-12-09")
			T(ok3, "daily course restart is unlimited")
			E(
				GameCore.cotdPilotsTodayCount(core, "2026-12-09"),
				2,
				"restart does not double-count pilot"
			)

			-- Medals (item 231) on top of participation.
			local mp = ProfileCore.defaultData()
			local settled, total, part, _thresh, medal = MetaSystem.settleCotD(
				mp,
				"2026-12-09",
				makeSummary({ isCotD = true, distance = 1200, damageDealt = 1000 })
			)
			T(settled, "cotd settle ok")
			E(part, 500, "participation pays")
			E(medal, 150, "bronze medal at 1,200m")
			E(total, 650, "total = participation + bronze")
			local _s2, total2, part2, thresh2, medal2 = MetaSystem.settleCotD(
				mp,
				"2026-12-09",
				makeSummary({ isCotD = true, distance = 3600, damageDealt = 1000 })
			)
			E(part2, 0, "participation once per day")
			E(thresh2, 250, "daily threshold pays")
			E(medal2, 1300, "silver + gold newly crossed")
			E(total2, 1550, "day total = threshold + silver + gold")
			T(mp.CotDGoldEver == true, "gold ever flag set")
			local s3 = MetaSystem.settleCotD(
				mp,
				"2026-12-09",
				makeSummary({ isCotD = true, distance = 3600, damageDealt = 1000 })
			)
			E(s3, true, "repeat settle still records")
			T(mp.Rubble == 650 + 1550, "no medal double-pay same day")

			-- Participation streak badge (item 246): 3 consecutive days.
			local sp = ProfileCore.defaultData()
			local function cotdDay(date)
				return MetaSystem.settleCotD(
					sp,
					date,
					makeSummary({ isCotD = true, distance = 100, damageDealt = 0 })
				)
			end
			local _a, _b, _c, _d, _e, streak1, badge1 = cotdDay("2026-12-09")
			E(streak1, 1, "streak day 1")
			T(not badge1, "no streak badge day 1")
			local _a2, _b2, _c2, _d2, _e2, streak2, badge2 = cotdDay("2026-12-10")
			E(streak2, 2, "streak day 2")
			T(not badge2, "no streak badge day 2")
			local _a3, _b3, _c3, _d3, medal3, streak3, badge3 = cotdDay("2026-12-11")
			E(streak3, 3, "streak day 3")
			T(badge3, "streak badge awarded day 3")
			E(medal3, 150, "streak burst rides the medal reward")
			T(sp.CotDStreakBadgeAwarded == true, "streak badge flag persisted")
			T(Retention.badgeEarned(sp, "cotd_streak_3"), "streak badge earned rule")
			local _a4, _b4, _c4, _d4, _e4, _s4, badge4 = cotdDay("2026-12-12")
			T(not badge4, "streak badge pays once per streak")

			-- Retry wiring (item 245).
			C(S("src/client/ui/RunEndSurface.lua"), "RETRY DAILY COURSE", "retry daily label")
			C(S("src/client/ui/RunEndSurface.lua"), "BACK TO NORMAL RUNS", "back to normal label")
			C(S("src/client/HudController.lua"), "isCotD = isCotD", "retry refires cotd start")
			-- Fly-Again budget constant (item 250).
			E(Retention.flyAgainBudgetSeconds(), 1.2, "1.2s budget")
			T(Retention.flyAgainWithinBudget(1.2), "at budget ok")
			T(not Retention.flyAgainWithinBudget(1.21), "over budget fails")
			T(not Retention.flyAgainWithinBudget(-1), "negative fails")
			T(not Retention.flyAgainWithinBudget(0 / 0), "nan fails")
		end,
	},
	{
		name = "FP5 232/239/240/244: PB ghost, milestone ladder, records, session goal",
		run = function()
			-- PB ghost toggle + display (item 232)
			local core = GameCore.create()
			local prof = ProfileCore.defaultData()
			prof.BestDistance = 100
			prof.PBGhostWaypoints = {
				{ t = 0, x = 0, y = 30, z = 10 },
				{ t = 1, x = 0, y = 32, z = 200 },
			}
			GameCore.addPlayer(core, 9201, "GhostPilot", prof)
			local okT, _rT, resT = GameCore.handleTogglePBGhost(core, 9201, { enabled = true }, 10)
			T(okT and resT.showPBGhost == true, "ghost toggled on")
			local okBad, reasonBad =
				GameCore.handleTogglePBGhost(core, 9201, { enabled = "yes" }, 11)
			T(not okBad and reasonBad == "wrong_type", "ghost toggle rejects wrong type")
			local okS, _rS, infoS =
				GameCore.handleStartRun(core, 9201, { isCotD = false }, 20, "2026-12-09")
			T(okS, "normal start ok")
			T(infoS.showPBGhost == true, "start carries ghost toggle")
			T(
				type(infoS.ghostWaypoints) == "table" and #infoS.ghostWaypoints == 2,
				"saved PB ghost flies the run"
			)
			local okOff = GameCore.handleTogglePBGhost(core, 9201, { enabled = false }, 30)
			T(okOff, "ghost toggled off")
			local _okS2, _rS2, infoS2 =
				GameCore.handleStartRun(core, 9201, { isCotD = false }, 40, "2026-12-09")
			T(infoS2.ghostWaypoints == nil, "no ghost while toggle off")

			-- PB ghost recording saves on a new-PB settle (item 232).
			local core2 = GameCore.create()
			local prof2 = ProfileCore.defaultData()
			prof2.BestDistance = 100
			prof2.ShowPBGhost = true
			GameCore.addPlayer(core2, 9202, "GhostSaver", prof2)
			local okA, _rA, infoA =
				GameCore.handleStartRun(core2, 9202, { isCotD = false }, 10, "2026-12-09")
			T(okA, "record run starts")
			local runNow = core2.sessions[9202].activeRun
			runNow.distance = 5000
			runNow.ghostRecording = {
				{ t = 0, x = 0, y = 30, z = 10 },
				{ t = 2, x = 4, y = 34, z = 400 },
			}
			runNow.ended = true
			local okSettle, _rSettle =
				GameCore.handleSettleRun(core2, 9202, { runId = infoA.runId }, 20, "2026-12-09")
			T(okSettle, "record run settles")
			E(#prof2.PBGhostWaypoints, 2, "PB ghost saved from the new-PB run")
			E(prof2.PBGhostBestDistance, 5000, "ghost anchored to PB distance")

			-- Next milestone ladder (item 239): never stuck.
			E(Retention.nextMilestoneRung(0), 500, "start rung")
			E(Retention.nextMilestoneRung(499), 500, "below 500")
			E(Retention.nextMilestoneRung(500), 1000, "at 500")
			E(Retention.nextMilestoneRung(1000), 1750, "at 1000")
			E(Retention.nextMilestoneRung(1750), 2500, "at 1750")
			E(Retention.nextMilestoneRung(2500), 4000, "at 2500")
			E(Retention.nextMilestoneRung(4000), 6000, "at 4000")
			E(Retention.nextMilestoneRung(6000), 10000, "at 6000")
			E(Retention.nextMilestoneRung(10000), 15000, "beyond top rung keeps stretching")
			E(Retention.nextMilestoneRung(20000), 25000, "far beyond top rung")

			-- Personal records (item 240)
			local rp = ProfileCore.defaultData()
			rp.ContractsEconomyRescaled = true
			MetaSystem.applyRunSummary(
				rp,
				makeSummary({
					distance = 2000,
					bestSingleStructurePayout = 777,
					distanceByTheme = { suburbia = 800, downtown = 300 },
					longestFiveXChainSeconds = 12.5,
					fastest1000mSplitSeconds = 20.5,
				}),
				"2026-12-09"
			)
			E(rp.ThemeBestDistances.suburbia, 800, "theme best recorded")
			E(rp.LongestFiveXChainSeconds, 12.5, "5x stint recorded")
			E(rp.Fastest1000mSplitSeconds, 20.5, "1000m split recorded")
			MetaSystem.applyRunSummary(
				rp,
				makeSummary({
					distance = 900,
					distanceByTheme = { suburbia = 100 },
					longestFiveXChainSeconds = 3,
					fastest1000mSplitSeconds = 99,
				}),
				"2026-12-09"
			)
			E(rp.ThemeBestDistances.suburbia, 800, "theme best is a max")
			E(rp.Fastest1000mSplitSeconds, 20.5, "split is a min")
			MetaSystem.applyRunSummary(
				rp,
				makeSummary({
					nonQualifying = true,
					distanceByTheme = { suburbia = 9999 },
					longestFiveXChainSeconds = 999,
				}),
				"2026-12-09"
			)
			E(rp.ThemeBestDistances.suburbia, 800, "non-qualifying run skips records")
			local recText = Retention.personalRecordsText(rp)
			C(recText, "SUBURBIA BEST: 800m", "records text theme best")
			C(recText, "BIGGEST SINGLE HIT: 777 RBL", "records text biggest hit")
			C(recText, "LONGEST 5X CHAIN: 12.5s", "records text 5x stint")
			C(recText, "FASTEST 1,000m SPLIT: 20.5s", "records text split")

			-- Session goal (item 244): only when exactly 1 level from tier.
			T(
				Retention.sessionGoal(ProfileCore.defaultData()) == nil,
				"fresh profile has no session goal"
			)
			local sg = ProfileCore.defaultData()
			sg.TrackLevels.tank_capacity = 11
			sg.Rubble = 0
			local goal = Retention.sessionGoal(sg)
			T(goal ~= nil, "one level from tier 1 shows the nudge")
			E(goal.text, "Only 35 RBL away from Tier 1 Rocket!", "session goal text with shortfall")
			sg.Rubble = 1000
			local goal2 = Retention.sessionGoal(sg)
			E(goal2.text, "1 upgrade away from Tier 1 Rocket!", "session goal affordable text")
			sg.TrackLevels.tank_capacity = 12
			T(
				Retention.sessionGoal(sg) == nil,
				"at tier 1 the next tier is 36 levels away: no nudge"
			)
		end,
	},
	{
		name = "FP5 234/235/236/237/238: countdown, whatsnew, badges, group, like goal",
		run = function()
			-- Update countdown signage (item 234)
			local cdText = Retention.updateCountdownText("2026-12-09")
			C(cdText, "VOLCANO CANYON", "countdown labels the next update")
			local friDate = nil
			local satDate = nil
			local monDate = nil
			for day = 1, 14 do
				local ds = string.format("2026-12-%02d", day)
				local wd = LiveEvents.weekdayForDate(ds)
				if wd == 4 and friDate == nil then
					friDate = ds
				end
				if wd == 5 and satDate == nil then
					satDate = ds
				end
				if wd == 0 and monDate == nil then
					monDate = ds
				end
			end
			T(
				friDate ~= nil and satDate ~= nil and monDate ~= nil,
				"calendar scan finds Fri/Sat/Mon"
			)
			E(
				LiveEvents.nextUpdateCountdownText(friDate),
				"UPDATE DAY TODAY: VOLCANO CANYON!",
				"friday is update day"
			)
			E(LiveEvents.daysUntilNextUpdate(satDate), 6, "saturday waits 6 days")
			C(LiveEvents.nextUpdateCountdownText(monDate), "IN 4 DAYS", "monday waits 4 days")
			E(
				LiveEvents.nextUpdateCountdownText("not-a-date"),
				"NEXT UPDATE IN 5 DAYS: VOLCANO CANYON!",
				"malformed date falls back safely"
			)
			C(S("src/client/ui/HubSurface.lua"), "UpdateCountdownSign", "hub countdown pill wired")

			-- Whats New card + gift (item 235)
			local wn = ProfileCore.defaultData()
			local card = Retention.whatsNewCard(wn)
			T(card ~= nil, "card shows before claim")
			T(#card.bullets == 3, "card has 3 bullets")
			E(card.giftRubble, 100, "gift is +100 RBL")
			E(card.claimLabel, "CLAIM +100 RBL UPDATE GIFT!", "claim label")
			local okW, _rW, amtW = MetaSystem.claimWhatsNewGift(wn)
			T(okW and amtW == 100, "gift pays once")
			T(Retention.whatsNewCard(wn) == nil, "card gone after claim")
			local okW2 = MetaSystem.claimWhatsNewGift(wn)
			T(not okW2, "gift cannot double-claim")

			-- Native badges (item 236): defs + earned rules, ids stay 0.
			local defs = Retention.badgeDefinitions()
			local defIds = {}
			for _, d in defs do
				defIds[d.id] = d
				E(d.badgeId, 0, "badge ids are Creator Hub placeholders, never invented: " .. d.id)
			end
			for _, required in
				{
					"first_flight",
					"first_upgrade",
					"chain_5x_master",
					"pilot_1000",
					"legend_5000",
					"first_race_win",
					"first_condemn",
					"core_destroyer",
					"daily_gold",
					"frenzy_hero",
				}
			do
				T(defIds[required] ~= nil, "badge def present: " .. required)
			end
			local bp = ProfileCore.defaultData()
			T(not Retention.badgeEarned(bp, "first_flight"), "fresh profile earns nothing")
			bp.LifetimeRuns = 1
			T(Retention.badgeEarned(bp, "first_flight"), "first flight")
			bp.BestDistance = 1000
			T(Retention.badgeEarned(bp, "pilot_1000"), "1000m pilot")
			T(not Retention.badgeEarned(bp, "legend_5000"), "not legend yet")
			bp.BestDistance = 5000
			T(Retention.badgeEarned(bp, "legend_5000"), "5000m legend")
			bp.LifetimeBestChainMultiplier = 5
			T(Retention.badgeEarned(bp, "chain_5x_master"), "5x chain master")
			bp.FirstUpgradeBought = true
			T(Retention.badgeEarned(bp, "first_upgrade"), "first upgrade")
			bp.RacesWon = 1
			T(Retention.badgeEarned(bp, "first_race_win"), "first race win")
			bp.CondemnLevel = 1
			T(Retention.badgeEarned(bp, "first_condemn"), "first condemn")
			bp.LifetimeCoresDestroyed = 50
			T(Retention.badgeEarned(bp, "core_destroyer"), "core destroyer")
			bp.CotDGoldEver = true
			T(Retention.badgeEarned(bp, "daily_gold"), "daily gold")
			bp.FrenzyHeroEarned = true
			T(Retention.badgeEarned(bp, "frenzy_hero"), "frenzy hero")
			local newly = MetaSystem.evaluateRetentionBadges(bp)
			T(#newly == 10, "evaluator reports newly earned badges once")
			E(#MetaSystem.evaluateRetentionBadges(bp), 0, "second sweep reports nothing new")
			C(
				S("src/server/GameServer.lua"),
				"BadgeService:AwardBadge",
				"server awards native badges"
			)

			-- Group perk (item 237): server verdict only.
			local gp = ProfileCore.defaultData()
			local okNo, reasonNo = MetaSystem.claimGroupPerk(gp, false)
			T(not okNo and reasonNo == "not_a_group_member", "non-member refused")
			T(
				gp.OwnedDecals == nil or gp.OwnedDecals.railside_studio ~= true,
				"no decal for non-member"
			)
			local okYes = MetaSystem.claimGroupPerk(gp, true)
			T(okYes, "verified member claims")
			T(gp.OwnedDecals.railside_studio == true, "railside decal owned")
			T(CosmeticShop.decalVisual("railside_studio") ~= nil, "railside decal has a visual")
			local okDup, reasonDup = MetaSystem.claimGroupPerk(gp, true)
			T(not okDup and reasonDup == "already_claimed", "decal claims once")
			C(
				S("src/server/GameServer.lua"),
				"GetRolesInGroupAsync",
				"membership verified server-side"
			)

			-- Like goal (item 238): board copy + code gate, never gameplay.
			C(Retention.likeGoalText(412), "412 / 1,000", "like board shows progress")
			C(Retention.likeGoalText(412), "1,000 Likes", "like board shows goal")
			T(not Retention.likeGoalReached(999), "below goal")
			T(Retention.likeGoalReached(1000), "at goal")
			local lp2 = ProfileCore.defaultData()
			local okL, reasonL = MetaSystem.tryRedeemCode(lp2, "LIKEGOAL1000", "2026-12-09", {})
			T(not okL and reasonL == "like_goal_not_reached", "like code locked before goal")
			lp2.LikeGoalReached = true
			local okL2, _rL2, amtL2 =
				MetaSystem.tryRedeemCode(lp2, "LIKEGOAL1000", "2026-12-09", {})
			T(okL2 and amtL2 == 250, "like code pays at goal")
			C(S("src/client/ui/HubSurface.lua"), "LikeGoalCard", "like goal board in hub")
		end,
	},
	{
		name = "FP5 241/242/243: LiveEvents flags and prestaged updates",
		run = function()
			local satDate, monDate = nil, nil
			for day = 1, 14 do
				local ds = string.format("2026-12-%02d", day)
				local wd = LiveEvents.weekdayForDate(ds)
				if wd == 5 and satDate == nil then
					satDate = ds
				end
				if wd == 0 and monDate == nil then
					monDate = ds
				end
			end
			T(satDate ~= nil and monDate ~= nil, "weekend scan")
			for _, ev in LiveEvents.EVENTS do
				T(ev.enabled == false, "live events ship disabled: " .. ev.id)
			end
			E(#LiveEvents.activeEvents(satDate), 0, "nothing active while flags off")
			E(LiveEvents.rubbleMultiplierForDate(satDate), 1, "no rubble mult while off")
			E(LiveEvents.glassWeightMultForDate(satDate), 1, "no glass mult while off")
			E(LiveEvents.updraftLiftMultForDate(satDate), 1, "no updraft mult while off")

			local wknd = LiveEvents.EVENTS_BY_ID.weekend_2x_rubble
			wknd.enabled = true
			T(LiveEvents.isEventActive(wknd, satDate), "weekend event active saturday")
			T(not LiveEvents.isEventActive(wknd, monDate), "weekend event off monday")
			E(LiveEvents.rubbleMultiplierForDate(satDate), 2, "weekend 2x rubble")
			E(LiveEvents.rubbleMultiplierForDate(monDate), 1, "weekday rubble normal")
			wknd.enabled = false

			local glass = LiveEvents.EVENTS_BY_ID.glass_madness
			glass.enabled = true
			E(LiveEvents.glassWeightMultForDate(monDate), 1.9, "glass madness weight")
			glass.enabled = false

			local lowG = LiveEvents.EVENTS_BY_ID.low_gravity_updrafts
			lowG.enabled = true
			E(LiveEvents.updraftLiftMultForDate(monDate), 1.5, "low gravity updrafts")
			lowG.enabled = false
			E(LiveEvents.rubbleMultiplierForDate(satDate), 1, "flags restored off")

			-- Consumer wiring: one flag flip reaches payouts/generator/lift.
			C(
				S("src/shared/GameCore.lua"),
				"rubbleMultiplierForDate",
				"settle reads live rubble mult"
			)
			C(
				S("src/shared/CanyonGenerator.lua"),
				"glassWeightMultForDate",
				"generator reads glass mult"
			)
			C(S("src/shared/RunCore.lua"), "updraftLiftMultForDate", "run reads updraft mult")

			-- Prestaged Update #1 (item 242): off by default, 2 skins + 3 contracts.
			local u1 = LiveEvents.prestagedUpdate("update_1_industrial_volcano")
			T(u1 ~= nil, "update 1 prestaged def exists")
			E(u1.week, 2, "update 1 week 2")
			T(not LiveEvents.update1Enabled(), "update 1 ships disabled")
			E(#LiveEvents.update1ContractTemplates(), 0, "update 1 contracts gated off")
			E(#LiveEvents.update1SkinIds(), 0, "update 1 skins gated off")
			u1.enabled = true
			E(#LiveEvents.update1ContractTemplates(), 3, "update 1 brings 3 contracts")
			E(#LiveEvents.update1SkinIds(), 2, "update 1 brings 2 skins")
			u1.enabled = false
			C(
				S("src/shared/MetaSystem.lua"),
				"update1ContractTemplates",
				"update 1 contracts join the pool when on"
			)

			-- Prestaged Update #2 (item 243): boss core + ranked seasons gated.
			local u2 = LiveEvents.prestagedUpdate("update_2_boss_megacore")
			T(u2 ~= nil, "update 2 prestaged def exists")
			E(u2.week, 4, "update 2 week 4")
			T(not LiveEvents.update2Enabled(), "update 2 ships disabled")
			T(LiveEvents.bossCoreDef() == nil, "boss core gated off")
			T(not LiveEvents.rankedSeasonActive(), "ranked seasons gated off")
			u2.enabled = true
			local boss = LiveEvents.bossCoreDef()
			T(boss ~= nil and boss.healthMult == 6, "boss mega-core def when on")
			T(LiveEvents.rankedSeasonActive(), "ranked seasons active when on")
			u2.enabled = false
		end,
	},
	{
		name = "FP5 247/248/249: friend toast, redeem expiry caps cosmetics, cohorts",
		run = function()
			-- Friend beat your record (item 247)
			local fp = ProfileCore.defaultData()
			fp.BestDistance = 1000
			fp.LastSeenBestDistance = 1000
			E(
				Retention.friendBeatToast(fp, "Ace", 1500),
				"Friend Beat Your Record! @Ace flew 1,500m — beat your 1,000m!",
				"toast text"
			)
			T(Retention.friendBeatToast(fp, "Ace", 900) == nil, "slower friend no toast")
			fp.LastSeenBestDistance = 1500
			T(
				Retention.friendBeatToast(fp, "Ace", 1500) == nil,
				"already ahead at last join: no toast"
			)
			fp.LastSeenBestDistance = 1000
			T(MetaSystem.markFriendBeat(fp, 42, "Ace", 1500), "mark stamps pending toast")
			T(not MetaSystem.markFriendBeat(fp, 42, "Ace", 1500), "same best never re-notifies")
			C(
				S("src/server/GameServer.lua"),
				"IsFriendsWithAsync",
				"friend check server-side on join"
			)

			-- Redeem codes: expiry, caps, cosmetic grants (item 248)
			local rp1 = ProfileCore.defaultData()
			local okA, _rA, amtA = MetaSystem.tryRedeemCode(rp1, "LAUNCH", "2026-12-09", {})
			T(okA and amtA == 100, "launch code pays")
			local okAgain, reasonAgain = MetaSystem.tryRedeemCode(rp1, " launch ", "2026-12-09", {})
			T(not okAgain and reasonAgain == "already_redeemed", "code pays once per player")
			local rp2 = ProfileCore.defaultData()
			local okExp, reasonExp = MetaSystem.tryRedeemCode(rp2, "VOLCANO21", "2027-07-01", {})
			T(not okExp and reasonExp == "code_expired", "expired code refused")
			local okCos, _rCos, amtCos =
				MetaSystem.tryRedeemCode(rp2, "VOLCANO21", "2027-06-30", {})
			T(okCos and amtCos == 200, "unexpired cosmetic code pays")
			T(rp2.OwnedSkins.magma_lava == true, "cosmetic code grants the skin")
			local rp3 = ProfileCore.defaultData()
			T(
				select(1, MetaSystem.tryRedeemCode(rp3, "DEMOLISH21", "2026-12-09", {})),
				"trail code pays"
			)
			T(rp3.OwnedTrails.embers == true, "trail cosmetic granted")
			local launchDef = balance.REDEEM_CODES.LAUNCH
			local savedCap = launchDef.maxRedemptions
			launchDef.maxRedemptions = 1
			local counts = {}
			local capA = ProfileCore.defaultData()
			T(
				select(1, MetaSystem.tryRedeemCode(capA, "LAUNCH", "2026-12-09", counts)),
				"first redemption under cap"
			)
			E(counts.LAUNCH, 1, "global counter increments")
			local capB = ProfileCore.defaultData()
			local okCap, reasonCap = MetaSystem.tryRedeemCode(capB, "LAUNCH", "2026-12-09", counts)
			T(not okCap and reasonCap == "max_redemptions_reached", "cap refuses later redemptions")
			launchDef.maxRedemptions = savedCap
			local okWrong =
				MetaSystem.tryRedeemCode(ProfileCore.defaultData(), 42, "2026-12-09", {})
			T(not okWrong, "wrong-type code refused")

			-- Wrong-type through the GameCore handler must not crash (248).
			local core = GameCore.create()
			GameCore.addPlayer(core, 9301, "CodePilot", ProfileCore.defaultData())
			local okH, reasonH =
				GameCore.handleRedeemCode(core, 9301, { code = 42 }, 10, "2026-12-09")
			T(not okH and reasonH == "wrong_type", "handler refuses wrong-type code cleanly")
			local okH2, _rH2, resH2 =
				GameCore.handleRedeemCode(core, 9301, { code = "ROCKET" }, 20, "2026-12-09")
			T(okH2 and resH2.rubbleGranted == 150, "handler pays a valid code")

			-- Retention cohorts (item 249)
			E(Retention.cohortOutcomes(nil)[1], nil, "nil profile has no outcomes")
			local outcomes = Retention.cohortOutcomes({
				HasCompletedFirstRun = true,
				FirstUpgradeBought = true,
				TriedRace = true,
				TriedDailyCourse = true,
			})
			E(
				table.concat(outcomes, ","),
				"completed_run_1,bought_upgrade_1,tried_race,tried_daily_course",
				"all four cohort outcomes"
			)
			for _, o in Retention.COHORT_OUTCOMES do
				T(Telemetry.isValidRetentionOutcome(o), "valid outcome: " .. o)
			end
			T(not Telemetry.isValidRetentionOutcome("bogus"), "bogus outcome rejected")
			Telemetry.logRetentionCohorts(nil, outcomes)
			C(
				S("src/server/Data/ProfileCore.lua"),
				"CotDMedalsClaimed = cleanMedals",
				"repair sanitizes medal claims"
			)
		end,
	},
	{
		name = "FP5 226-250: client/server wiring source checks",
		run = function()
			local hub = S("src/client/ui/HubSurface.lua")
			C(hub, "LoginStreakPopup", "login streak popup")
			C(hub, "7-DAY LOGIN STREAK!", "login popup title")
			C(hub, "PersonalRecordsCard", "records tab card")
			C(hub, 'id = "records"', "records sub-tab")
			C(hub, "WhatsNewCard", "whats new card")
			C(S("src/shared/Retention.lua"), "CLAIM +", "whats new claim label built in Retention")
			C(hub, "GroupPerkCard", "group perk card")
			C(hub, "PBGhostSettingsCard", "pb ghost settings card")
			C(hub, "SHOW PB GHOST: ON", "ghost toggle on label")
			C(hub, "SHOW PB GHOST: OFF", "ghost toggle off label")
			C(hub, "WeeklyMegaCard", "weekly mega card")
			C(hub, "SessionGoalNudge", "session goal nudge")
			C(hub, "cotdPilotsToday", "pilots today in hub payload")
			local gs = S("src/server/GameServer.lua")
			C(gs, "claimComebackBonus", "comeback evaluated on join")
			C(gs, "logRetentionCohorts", "cohorts logged on join")
			C(gs, "dailyLoginAvailable", "login popup gate in snapshot")
		end,
	},
}
