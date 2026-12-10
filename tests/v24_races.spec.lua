--!nonstrict
--[[
	FP4 Section 3 spec (rows 56-90): shared-course multiplayer races overhaul.
	Drives the real GameCore queue/lobby + RaceCore bots/claims/podium and the
	MetaSystem race contract/streak paths end to end (mirrors the in-engine
	SelfTest checkV24RaceOverhaul, row 90).
]]

local balance = require("../src/shared/balance")
local GameCore = require("../src/shared/GameCore")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RaceCore = require("../src/shared/RaceCore")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

local function assertTrue(cond, msg)
	if not cond then
		error(msg or "assertion failed")
	end
end

local function assertEq(got, want, msg)
	if got ~= want then
		error(
			string.format("%s (got %s, want %s)", msg or "mismatch", tostring(got), tostring(want))
		)
	end
end

local function newCoreWith(userId, name)
	local core = GameCore.create()
	local profile = ProfileCore.defaultData()
	GameCore.addPlayer(core, userId, name, profile)
	return core, profile
end

return {
	{
		name = "FP4 rows 56/61/68: solo bot practice spawns named AI racers on lanes behind a countdown",
		run = function()
			local core, _profile = newCoreWith(9101, "Solo")
			local ok, reason, res = GameCore.handleQueueRace(
				core,
				9101,
				{ raceMode = "bot_practice" },
				100,
				"2026-12-09"
			)
			assertTrue(ok, "bot practice queue failed: " .. tostring(reason))
			assertTrue(res ~= nil and #res.started == 1, "bot practice must start immediately")
			local match = GameCore.getRaceMatchForUser(core, 9101)
			assertTrue(match ~= nil, "race match missing after queue")
			assertEq(#match.racerOrder, 4, "bot practice must field 4 racers")
			local botNames = {}
			local laneXs = {}
			for _, uid in match.racerOrder do
				local racer = match.racers[uid]
				if racer.isBot then
					botNames[racer.name] = true
				end
				laneXs[racer.run.pos[1]] = true
			end
			assertTrue(botNames["Bot_Bulldozer"] == true, "FP5 item 126 Bot_Bulldozer missing")
			assertTrue(botNames["Bot_Ace"] == true, "FP5 item 126 Bot_Ace missing")
			assertTrue(botNames["Bot_Ricochet"] == true, "FP5 item 126 Bot_Ricochet missing")
			local laneCount = 0
			for _ in laneXs do
				laneCount += 1
			end
			assertEq(laneCount, 4, "starting grid lanes must be distinct")
			-- Countdown freeze (row 68): not live at start, intents do not move.
			assertTrue(not RaceCore.isLive(match, 100), "race must not be live during countdown")
			assertTrue(RaceCore.isLive(match, 104), "race must be live after countdown")
			local info = res.started[1].info
			local run = core.sessions[9101].activeRun
			local okTick = GameCore.handleFlightIntent(core, 9101, {
				runId = info.runId,
				steerX = 0,
				steerY = 0,
				throttle = 1,
			}, 0.1, 101)
			assertTrue(okTick, "countdown flight intent rejected")
			assertEq(run.distance, 0, "racer moved during countdown")
			assertTrue(info.racers ~= nil and #info.racers == 4, "start info must list all racers")
			assertEq(info.raceKind, "sprint", "default race kind must be sprint")
			assertEq(info.finishDistance, 2000, "sprint finish must be 2,000m")
			-- FP4 rows 63/73: equalized races hand the client the loaner levels
			-- (and therefore the loaner morph), not the profile levels.
			local loaner = TrackSystem.getPresetBuild("cotd_loaner")
			assertEq(
				info.trackLevels.tank_capacity,
				loaner.tank_capacity,
				"equalized start info must carry loaner levels"
			)
			assertTrue(
				type(info.morph) == "table" and info.morph.chassisTier == 4,
				"equalized start info morph must be the maxed loaner tier"
			)
		end,
	},
	{
		name = "FP4 rows 57/67: sprint course generates past the finish arch and past 3,000m; blitz expiry ends cleanly",
		run = function()
			local core, _profile = newCoreWith(9102, "Sprinter")
			local ok = GameCore.handleQueueRace(
				core,
				9102,
				{ raceMode = "bot_practice" },
				200,
				"2026-12-09"
			)
			assertTrue(ok, "queue failed")
			local match = GameCore.getRaceMatchForUser(core, 9102)
			assertTrue(
				match.segments[32] ~= nil,
				"sprint course must pre-generate past 2,000m (seg 32)"
			)
			local farPlan = RaceCore.ensureMatchSegment(match, 45)
			assertTrue(
				farPlan ~= nil and farPlan.distanceStart > 2900,
				"course must extend past 3,000m"
			)
			assertEq(match.finishDistance, 2000, "finish distance")
			-- Bots fly the shared course in real time (row 61): they advance and claim.
			local now = 204
			local sawEvent = false
			for _step = 1, 300 do
				local events = RaceCore.stepBots(match, 0.1, now)
				if #events > 0 then
					sawEvent = true
				end
				now += 0.1
			end
			local bestBotDistance = 0
			local bestBotScore = 0
			for _, uid in match.racerOrder do
				local racer = match.racers[uid]
				if racer.isBot then
					if racer.run.distance > bestBotDistance then
						bestBotDistance = racer.run.distance
					end
					if racer.score > bestBotScore then
						bestBotScore = racer.score
					end
				end
			end
			assertTrue(
				bestBotDistance > 1200,
				"bots must fly deep past the old 680m void, got " .. tostring(bestBotDistance)
			)
			assertTrue(sawEvent or bestBotScore > 0, "bots must claim parts / finish events")
			-- Sprint finish: crossing 2,000m ends the run with rank 1 recorded.
			local bot = nil
			for _, uid in match.racerOrder do
				local racer = match.racers[uid]
				if racer.isBot and not racer.finished then
					bot = racer
					break
				end
			end
			if bot == nil then
				for _, uid in match.racerOrder do
					local racer = match.racers[uid]
					if racer.isBot then
						racer.finished = false
						racer.finishRank = nil
						racer.run.ended = false
						racer.run.active = true
						bot = racer
						break
					end
				end
			end
			assertTrue(bot ~= nil, "expected a bot to finish")
			bot.run.distance = 2005
			bot.run.pos[3] = -2005
			local rank = RaceCore.checkFinish(match, bot.userId, now)
			assertTrue(rank ~= nil and rank >= 1, "sprint finish must record a rank")
			assertTrue(
				bot.run.ended and bot.run.endReason == "finish",
				"finish must end the run cleanly"
			)

			-- Blitz: 90s score attack expires into a clean finish for everyone.
			local core2, _p2 = newCoreWith(9103, "Blitzer")
			GameCore.handleQueueRace(
				core2,
				9103,
				{ raceMode = "bot_practice", raceKind = "blitz" },
				300,
				"2026-12-09"
			)
			local blitz = GameCore.getRaceMatchForUser(core2, 9103)
			assertEq(blitz.kind, "blitz", "blitz kind")
			assertTrue(RaceCore.checkBlitzExpiry(blitz, 300 + 91), "blitz must expire at 90s")
			assertTrue(blitz.finished, "blitz match must finish at expiry")
			for _, uid in blitz.racerOrder do
				assertTrue(blitz.racers[uid].finished, "every blitz racer ends at expiry")
			end
		end,
	},
	{
		name = "FP4 rows 64/65/66: first-hit claims pay once, pickups instanced, 8s refill orbs serve trailers",
		run = function()
			local match = RaceCore.createMatch("spec_claims", "ffa", false, 4242, 1, {
				{ userId = 101, name = "Alpha" },
				{ userId = 102, name = "Bravo" },
			}, 500)
			-- Locate a breakable panel and a fuel slot on the shared course.
			local panelSeg, panelId, fuelSeg, fuelId, tankerSeg, tankerId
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
				if tankerId == nil then
					for _, part in seg.parts do
						if part.kind == "tanker" then
							tankerSeg = segIdx
							tankerId = part.id
							break
						end
					end
				end
			end
			assertTrue(
				panelId ~= nil and fuelId ~= nil and tankerId ~= nil,
				"seeded course lacks fixtures"
			)

			-- First hit pays Alpha; Bravo's late hit pays zero and reverses damage.
			match.racers[102].run.damageDealt = 100
			local okA, ptsA = RaceCore.claimPartBreak(match, 101, panelSeg, panelId, 600)
			assertTrue(okA and ptsA > 0, "first hit must claim")
			assertTrue(
				match.racers[102].run.runtimes[panelSeg].parts[panelId].broken,
				"part must open for trailers"
			)
			local okB, ptsB = RaceCore.reconcileBreak(match, 102, panelSeg, panelId, 40, 601)
			assertTrue(not okB and ptsB == 0, "second hit must pay zero")
			assertEq(
				match.racers[102].run.damageDealt,
				60,
				"trailing damage must reverse to zero share"
			)

			-- Per-player instanced fuel: both racers drink from the same slot.
			match.racers[101].run.fuel = 40
			match.racers[102].run.fuel = 40
			local f1 = RaceCore.claimPickup(match, 101, fuelSeg, fuelId)
			local f2 = RaceCore.claimPickup(match, 102, fuelSeg, fuelId)
			assertTrue(f1 and f2, "both racers must collect the same fuel slot")

			-- Tanker wreck orb: smasher and trailer each refuel once within 8s.
			local okT, _ptsT, _rubT, orb =
				RaceCore.claimPartBreak(match, 101, tankerSeg, tankerId, 700)
			assertTrue(okT and orb ~= nil, "tanker break must spawn a refill orb")
			assertEq(orb.expiresAt, 708, "orb lifetime must be 8s")
			match.racers[101].run.fuel = 10
			match.racers[102].run.fuel = 10
			local o1 = RaceCore.claimWreckOrb(match, 101, orb.id, 702)
			local o2 = RaceCore.claimWreckOrb(match, 102, orb.id, 705)
			assertTrue(o1 and o2, "smash-and-trailer must both refuel from the orb")
			local oDup = RaceCore.claimWreckOrb(match, 102, orb.id, 706)
			assertTrue(not oDup, "orb must be once-per-racer")
			local oLate = RaceCore.claimWreckOrb(match, 101, orb.id, 709)
			assertTrue(not oLate, "expired orb must refuse")

			-- Broadcast path (row 66 visual): a swept-tick claim event must
			-- carry orbId/orbKind so the server can draw the refill orb in
			-- every racer's course.
			local orbMatch = RaceCore.createMatch("spec_orb_event", "ffa", false, 8888, 1, {
				{ userId = 111, name = "OrbA" },
			}, 800)
			local orbSeg, orbPart
			for segIdx = 1, 30 do
				local seg = RaceCore.ensureMatchSegment(orbMatch, segIdx)
				for _, part in seg.parts do
					if part.kind == "tanker" then
						orbSeg = segIdx
						orbPart = part.id
						break
					end
				end
				if orbPart ~= nil then
					break
				end
			end
			assertTrue(orbPart ~= nil, "orb-event match lacks a tanker")
			orbMatch.racers[111].run.stepEvents = {
				impacts = {
					{
						segmentIndex = orbSeg,
						partId = orbPart,
						hitPos = { 0, 22, 0 },
						normal = { 0, 1, 0 },
						outcome = {
							newlyBrokenIds = { orbPart },
							effectiveScoreDamage = 50,
							materialId = "wood",
						},
						isRicochet = false,
						isRooftopScrape = false,
						rubbleGain = 0,
					},
				},
				pickups = {},
				wallBounce = nil,
				updraftEntered = false,
				chainDropped = false,
			}
			local orbEvents = RaceCore.reconcileStepImpacts(orbMatch, 111, 810)
			assertEq(#orbEvents, 1, "orb claim event must broadcast")
			assertEq(orbEvents[1].orbKind, "fuel", "tanker claim carries a fuel orb")
			assertTrue(
				type(orbEvents[1].orbId) == "string" and orbEvents[1].orbId ~= "",
				"tanker claim carries the orb id"
			)
		end,
	},
	{
		name = "FP4 rows 59/76/77/82/89: podium pays 500/250/100, teams sum, badges + fanfare kinds",
		run = function()
			local match = RaceCore.createMatch("spec_podium", "ffa", false, 777, 1, {
				{ userId = 201, name = "Winner" },
				{ userId = 202, name = "Chaser" },
				{ userId = 203, name = "Third" },
				{ userId = 204, name = "Saver" },
			}, 800)
			match.racers[201].score = 300
			match.racers[201].coresStolen = 4
			match.racers[202].score = 200
			match.racers[202].coresStolen = 1
			match.racers[203].score = 100
			match.racers[204].score = 50
			match.racers[201].run.distance = 2000
			match.racers[201].run.fuel = 100
			match.racers[202].run.distance = 1900
			match.racers[202].run.fuel = 20
			match.racers[203].run.distance = 1500
			match.racers[203].run.fuel = 30
			match.racers[204].run.distance = 900
			match.racers[204].run.fuel = match.racers[204].run.maxFuel
			local rank = RaceCore.checkFinish(match, 201, 850)
			assertEq(rank, 1, "winner finish rank")
			RaceCore.noteRacerEnded(match, 202, 851)
			RaceCore.noteRacerEnded(match, 203, 852)
			RaceCore.noteRacerEnded(match, 204, 853)
			assertTrue(match.finished, "match finishes when all racers end")
			local podium = RaceCore.buildPodium(match, 201)
			assertEq(podium.entries[1].userId, 201, "podium rank 1")
			assertEq(podium.entries[1].placementBonus, 500, "1st pays +500 RBL")
			assertEq(podium.entries[2].placementBonus, 250, "2nd pays +250 RBL")
			assertEq(podium.entries[3].placementBonus, 100, "3rd pays +100 RBL")
			assertEq(podium.entries[4].placementBonus, 0, "4th pays no placement bonus")
			assertEq(podium.entries[1].coresStolen, 4, "cores stolen tracked on podium")
			assertEq(podium.myRank, 1, "viewer rank")
			assertEq(podium.myPlacementBonus, 500, "viewer bonus")
			assertEq(RaceCore.computePlacementBonus(match, 201), 500, "placement bonus API")
			assertTrue(RaceCore.isRaceWin(match, 201), "rank 1 is a win")
			assertTrue(not RaceCore.isRaceWin(match, 202), "rank 2 is not a win")
			local badges = {}
			for _, badge in podium.badges do
				badges[badge.kind] = badge
			end
			assertTrue(
				badges["SCAVENGER"] ~= nil and badges["SCAVENGER"].userId == 202,
				"furthest non-winner is Scavenger"
			)
			assertTrue(
				badges["SURVIVOR"] ~= nil and badges["SURVIVOR"].userId == 204,
				"best fuel conservation is Survivor"
			)
			assertEq(podium.fairPlayTag, "Fair Play: Equalized", "equalized fair play tag")
			assertEq(RaceCore.podiumFanfareKind(1), "trumpet", "1st place fanfare")
			assertEq(RaceCore.podiumFanfareKind(2), "chord", "2nd place fanfare")
			assertEq(RaceCore.podiumFanfareKind(4), nil, "4th has no fanfare")

			local teamMatch = RaceCore.createMatch("spec_teams", "team_2v2", true, 778, 1, {
				{ userId = 301, name = "Red1" },
				{ userId = 302, name = "Blue1" },
				{ userId = 303, name = "Red2" },
				{ userId = 304, name = "Blue2" },
			}, 900)
			teamMatch.racers[301].score = 300
			teamMatch.racers[303].score = 100
			teamMatch.racers[302].score = 150
			teamMatch.racers[304].score = 50
			local teamGap = RaceCore.computeGapToLeader(teamMatch, 301)
			assertTrue(teamGap.amLeading, "red leads the 2v2")
			assertEq(teamGap.gapPoints, 200, "2v2 leader reads +200 ahead of blue")
			for _, uid in teamMatch.racerOrder do
				RaceCore.noteRacerEnded(teamMatch, uid, 950)
			end
			local teamPodium = RaceCore.buildPodium(teamMatch, 301)
			assertEq(teamPodium.winnerTeamId, "red", "red team wins on combined score")
			assertEq(teamPodium.teams[1].score, 400, "red combined score")
			assertEq(teamPodium.entries[1].userId, 301, "top contributor ranks first")
			assertEq(
				teamPodium.entries[1].placementBonus,
				balance.RACES.WINNING_TEAM_BONUS_2V2,
				"winning team bonus"
			)
			assertEq(teamPodium.entries[3].placementBonus, 0, "losing team gets no bonus")
			assertEq(teamPodium.fairPlayTag, "Open Builds - Fair Play", "open builds tag")
			assertTrue(RaceCore.isRaceWin(teamMatch, 303), "winning teammate counts as a win")
			assertTrue(not RaceCore.isRaceWin(teamMatch, 302), "losing teammate does not")
		end,
	},
	{
		name = "FP4 rows 62/63/75/85: standings rows, gap to leader, rival states, progress fractions",
		run = function()
			local match = RaceCore.createMatch("spec_standings", "ffa", false, 779, 1, {
				{ userId = 401, name = "Lead" },
				{ userId = 402, name = "Chase" },
				{ userId = -101, name = "Bot_Apex", isBot = true, skill = 0.9 },
			}, 1000)
			match.racers[401].score = 910
			match.racers[402].score = 490
			match.racers[-101].score = 700
			match.racers[401].run.distance = 1000
			match.racers[402].run.distance = 800
			local standings = RaceCore.getStandings(match)
			assertEq(standings.individual[1].name, "Lead", "standings leader")
			assertEq(standings.individual[2].name, "Bot_Apex", "bot posts live score")
			assertTrue(standings.individual[2].isBot == true, "bot flag on standings row")
			assertTrue(standings.individual[1].distance > 0, "distance on standings row")
			local gap = RaceCore.computeGapToLeader(match, 402)
			assertEq(gap.gapPoints, -420, "gap points behind leader")
			assertEq(gap.leaderName, "Lead", "gap leader name")
			assertTrue(gap.amLeading == false, "chaser is not leading")
			local myGap = RaceCore.computeGapToLeader(match, 401)
			assertTrue(myGap.amLeading == true, "leader is leading")
			assertEq(myGap.gapPoints, 210, "leader reads +210 ahead of the runner-up")
			local rivals = RaceCore.buildRivalStates(match, 401)
			assertEq(#rivals, 2, "rivals exclude the viewer")
			for _, rival in rivals do
				assertTrue(rival.userId ~= 401, "viewer excluded from rivals")
				assertTrue(
					type(rival.pos) == "table" and type(rival.trailColor) == "table",
					"rival carries pos + trail color"
				)
				assertTrue(
					type(rival.levels) == "table" and rival.levels.tank_capacity == 20,
					"rival carries its equalized loaner levels for the rig morph"
				)
			end
			local progress = RaceCore.progressFractions(match)
			local leadFrac = nil
			for _, row in progress do
				if row.userId == 401 then
					leadFrac = row.fraction
				end
			end
			assertEq(leadFrac, 0.5, "minimap progress fraction at 1,000m of 2,000m")
		end,
	},
	{
		name = "FP4 rows 69-73: lobby queue, ready toggle, invites, pad status, 15s bot backfill",
		run = function()
			local core = GameCore.create()
			local p1 = ProfileCore.defaultData()
			local p2 = ProfileCore.defaultData()
			GameCore.addPlayer(core, 501, "Host", p1)
			GameCore.addPlayer(core, 502, "Guest", p2)

			local badOk, badReason =
				GameCore.handleQueueRace(core, 501, { raceMode = "nope" }, 1000, "2026-12-09")
			assertTrue(not badOk and badReason == "invalid_mode", "bogus race mode must reject")

			local ok1, _r1, res1 = GameCore.handleQueueRace(
				core,
				501,
				{ raceMode = "ffa", autoBackfill = true },
				1001,
				"2026-12-09"
			)
			assertTrue(
				ok1 and res1.queued == true and #res1.started == 0,
				"first player waits in lobby"
			)
			local ok2, _r2, res2 = GameCore.handleQueueRace(
				core,
				502,
				{ raceMode = "ffa", autoBackfill = true },
				1002,
				"2026-12-09"
			)
			assertTrue(ok2 and res2.queued == true, "second player waits in lobby")

			local snap = GameCore.getRaceLobbySnapshot(core, 501, 1006)
			assertTrue(snap.queued == true, "snapshot shows queued")
			assertEq(snap.queuedCount, 2, "lobby snapshot count")
			assertEq(snap.anyQueuedCount, 2, "any-queued count for JOIN QUEUE button")
			assertEq(snap.startsInSeconds, 10, "backfill countdown in snapshot")

			local pad = GameCore.getRacePadStatus(core, 1006)
			assertEq(pad.queuedCount, 2, "pad status count")
			assertEq(pad.secondsLeft, 10, "pad countdown seconds")

			local readyOk = GameCore.handleRaceReady(core, 501, { ready = true }, 1002)
			assertTrue(readyOk, "ready toggle accepted")
			local snapReady = GameCore.getRaceLobbySnapshot(core, 501, 1003)
			assertTrue(snapReady.ready == true, "ready state stored")
			local wrongOk, wrongReason =
				GameCore.handleRaceReady(core, 501, { ready = "yes" }, 1004)
			assertTrue(not wrongOk and wrongReason == "wrong_type", "non-boolean ready rejected")

			local invOk = GameCore.handleInviteRacer(core, 501, { targetUserId = 502 }, 1003)
			assertTrue(invOk, "invite sent")
			local guestSnap = GameCore.getRaceLobbySnapshot(core, 502, 1004)
			assertTrue(guestSnap.pendingInvite ~= nil, "guest sees pending invite")
			assertEq(guestSnap.pendingInvite.fromName, "Host", "invite sender name")
			local selfInv = GameCore.handleInviteRacer(core, 501, { targetUserId = 501 }, 1003.5)
			assertTrue(not selfInv, "self invite rejected")
			local ghostInv =
				GameCore.handleInviteRacer(core, 501, { targetUserId = 999999 }, 1003.6)
			assertTrue(not ghostInv, "ghost invite rejected")

			-- Not yet at 15s: no start. At 15s with backfill ON: bots fill to 4.
			assertEq(#GameCore.tickRaceLobbies(core, 1015), 0, "lobby waits before 15s")
			local started = GameCore.tickRaceLobbies(core, 1016)
			assertEq(#started, 2, "both queued humans start at backfill")
			local match = GameCore.getRaceMatchForUser(core, 501)
			assertTrue(match ~= nil, "backfilled match exists")
			assertEq(#match.racerOrder, 4, "backfill tops the lobby up to 4 racers")
			assertTrue(not RaceCore.isLive(match, 1016), "backfilled match starts behind countdown")

			-- Backfill OFF: the lobby waits indefinitely.
			local core2 = GameCore.create()
			GameCore.addPlayer(core2, 601, "Patient", ProfileCore.defaultData())
			GameCore.handleQueueRace(
				core2,
				601,
				{ raceMode = "ffa", autoBackfill = false },
				2000,
				"2026-12-09"
			)
			assertEq(
				#GameCore.tickRaceLobbies(core2, 2060),
				0,
				"no-backfill lobby never force-starts"
			)
		end,
	},
	{
		name = "FP4 rows 74/79/82/83/84/86/87: spectate-remaining, rematch streak, forfeit, emotes, daily race contract",
		run = function()
			local core = GameCore.create()
			local prof = ProfileCore.defaultData()
			GameCore.addPlayer(core, 701, "Racer", prof)
			local okQ, _rq, resQ = GameCore.handleQueueRace(
				core,
				701,
				{ raceMode = "bot_practice" },
				3000,
				"2026-12-09"
			)
			assertTrue(okQ, "race start failed")
			local match = GameCore.getRaceMatchForUser(core, 701)
			local run = core.sessions[701].activeRun
			local runId = resQ.started[1].info.runId
			match.racers[701].score = 500
			run.distance = 2005
			run.pos[3] = -2005
			-- One live intent past the countdown records the sprint finish.
			local okTick = GameCore.handleFlightIntent(core, 701, {
				runId = runId,
				steerX = 0,
				steerY = 0,
				throttle = 1,
			}, 0.1, 3005)
			assertTrue(okTick, "finish tick rejected")
			assertTrue(match.racers[701].finished, "racer finished at the arch")
			assertTrue(run.ended and run.endReason == "finish", "sprint finish ends the run")

			-- Bots still flying: settle defers into spectate-remaining (row 74).
			local okS, reasonS, resS =
				GameCore.handleSettleRun(core, 701, { runId = runId }, 3006, "2026-12-09")
			assertTrue(
				okS and reasonS == "spectate_remaining",
				"early settle must spectate, got " .. tostring(reasonS)
			)
			assertTrue(resS.spectateRemaining == true, "spectate payload flagged")
			assertTrue(core.sessions[701].raceSpectate == true, "session marked spectating")
			assertEq(#GameCore.getRacePendingSettles(core), 0, "no pending settle while bots fly")

			for _, uid in match.racerOrder do
				if uid ~= 701 then
					RaceCore.noteRacerEnded(match, uid, 3010)
				end
			end
			assertTrue(match.finished, "match finishes once bots end")
			assertEq(#GameCore.getRacePendingSettles(core), 1, "spectator becomes settleable")

			-- Bot ticks announce the win exactly once (row 86).
			local calloutsBefore = #core.pendingCallouts
			GameCore.tickRaceBots(core, 0.1, 3011)
			GameCore.tickRaceBots(core, 0.1, 3012)
			local winCalls = 0
			for i = calloutsBefore + 1, #core.pendingCallouts do
				if core.pendingCallouts[i].kind == "race_win" then
					winCalls += 1
				end
			end
			assertEq(winCalls, 1, "win toast fires exactly once")

			-- Forced settle pays placement + records the win + daily contract.
			local okF, _rf, resF = GameCore.handleSettleRun(
				core,
				701,
				{ runId = runId, forceSettle = true },
				3013,
				"2026-12-09"
			)
			assertTrue(okF, "forced settle failed")
			assertTrue(resF.racePodium ~= nil, "settle carries podium payload")
			assertEq(resF.racePodium.entries[1].userId, 701, "podium rank 1 is the finisher")
			assertEq(resF.racePlacementBonus, 500, "placement bonus in settle")
			assertEq(resF.offer2xThisRun, false, "2x This Run off in races")
			assertEq(prof.RacesWon, 1, "race win tracked")
			assertEq(prof.RacesFinished, 1, "race finish tracked")
			local raceContractDone = false
			for _, comp in resF.contractCompletions do
				if comp.contractId == "finish_race_1" then
					raceContractDone = true
				end
			end
			assertTrue(raceContractDone, "daily race contract completes on first race")

			-- Rematch same lobby keeps the streak alive (rows 79/83).
			local okRematch, _rr, resRematch =
				GameCore.handleRaceRematch(core, 701, {}, 3014, "2026-12-09")
			assertTrue(
				okRematch and #resRematch.started == 1,
				"sole-human rematch restarts at once"
			)
			local match2 = GameCore.getRaceMatchForUser(core, 701)
			assertTrue(
				match2 ~= nil and match2.matchId ~= match.matchId,
				"rematch is a fresh match"
			)
			assertEq(
				RaceCore.lobbyKey(match2),
				RaceCore.lobbyKey(match),
				"rematch keeps the lobby key"
			)
			local run2 = core.sessions[701].activeRun
			run2.damageDealt = 10000
			run2.damageDealtByBand = { band_1_opener = 10000 }
			run2.distance = 2005
			match2.racers[701].score = 400
			RaceCore.checkFinish(match2, 701, 3020)
			local _ok2, _r2b, res2settle = GameCore.handleSettleRun(
				core,
				701,
				{ runId = run2.runId, forceSettle = true },
				3021,
				"2026-12-09"
			)
			assertTrue(res2settle ~= nil, "second settle payload missing")
			assertEq(prof.RaceStreakCount, 2, "streak increments in the same lobby")
			assertTrue(res2settle.raceStreakBonus >= 10, "second race pays +10% streak bonus")

			-- Emotes: valid ping queues a callout, bogus text rejects (row 80).
			local emoteOk = GameCore.handleRaceEmote(core, 701, { emote = "GG!" }, 3022)
			assertTrue(emoteOk, "GG emote accepted after racing")
			local emoteBad, emoteReason =
				GameCore.handleRaceEmote(core, 701, { emote = "HAX!" }, 3023)
			assertTrue(not emoteBad and emoteReason == "invalid_emote", "bogus emote rejected")

			-- Emergency Refuel hard-rejected on race runs (row 82).
			local core3 = GameCore.create()
			GameCore.addPlayer(core3, 801, "NoRefuel", ProfileCore.defaultData())
			GameCore.handleQueueRace(core3, 801, { raceMode = "bot_practice" }, 4000, "2026-12-09")
			local raceRun = core3.sessions[801].activeRun
			RunCore.endRun(raceRun, "fuel")
			local refOk, refReason = RunCore.tryEmergencyRefuel(raceRun)
			assertTrue(not refOk and refReason == "race_mode_disabled", "race refuel must reject")
			local match3 = GameCore.getRaceMatchForUser(core3, 801)
			local refOk2, refReason2 = RaceCore.requestEmergencyRefuel(match3, 801)
			assertTrue(
				not refOk2 and refReason2 == "race_mode_disabled",
				"racecore refuel must reject"
			)

			-- Abort forfeits cleanly; leaving the server forfeits too (row 84).
			local core4 = GameCore.create()
			GameCore.addPlayer(core4, 901, "Quitter", ProfileCore.defaultData())
			GameCore.handleQueueRace(core4, 901, { raceMode = "bot_practice" }, 5000, "2026-12-09")
			local match4 = GameCore.getRaceMatchForUser(core4, 901)
			assertTrue(GameCore.handleAbortRun(core4, 901, 5005), "abort accepted")
			assertTrue(
				match4.racers[901].forfeited and match4.racers[901].finished,
				"abort forfeits the leg"
			)
			GameCore.addPlayer(core4, 902, "Leaver", ProfileCore.defaultData())
			GameCore.handleQueueRace(core4, 902, { raceMode = "bot_practice" }, 5010, "2026-12-09")
			local match5 = GameCore.getRaceMatchForUser(core4, 902)
			GameCore.removePlayer(core4, 902)
			assertTrue(match5.racers[902].finished, "leaving forfeits the leg (no ghost racer)")
		end,
	},
	{
		name = "FP4 row 79: multi-human REMATCH queues consenting racers into a fresh match together",
		run = function()
			local core = GameCore.create()
			GameCore.addPlayer(core, 1101, "RematchA", ProfileCore.defaultData())
			GameCore.addPlayer(core, 1102, "RematchB", ProfileCore.defaultData())
			local okA = GameCore.handleQueueRace(
				core,
				1101,
				{ raceMode = "ffa", autoBackfill = true },
				6000,
				"2026-12-09"
			)
			local okB = GameCore.handleQueueRace(
				core,
				1102,
				{ raceMode = "ffa", autoBackfill = true },
				6000,
				"2026-12-09"
			)
			assertTrue(okA and okB, "both humans queue")
			local startedLobby = GameCore.tickRaceLobbies(core, 6016)
			assertEq(#startedLobby, 2, "both humans start at backfill")
			local match = GameCore.getRaceMatchForUser(core, 1101)
			assertTrue(
				match ~= nil and GameCore.getRaceMatchForUser(core, 1102) == match,
				"both humans share one match"
			)
			assertEq(#match.racerOrder, 4, "2 humans + 2 backfill bots")
			for _, uid in { 1101, 1102 } do
				local racer = match.racers[uid]
				racer.run.distance = 2005
				racer.run.pos[3] = -2005
				RaceCore.checkFinish(match, uid, 6020)
			end
			for _, uid in { 1101, 1102 } do
				local runId = core.sessions[uid].activeRun.runId
				local okS, reasonS = GameCore.handleSettleRun(
					core,
					uid,
					{ runId = runId, forceSettle = true },
					6021,
					"2026-12-09"
				)
				assertTrue(okS, "forced settle failed: " .. tostring(reasonS))
			end
			-- First consent: queued, and the lobby gets a REMATCH callout.
			local okR1, _rr1, resR1 = GameCore.handleRaceRematch(core, 1101, {}, 6030, "2026-12-09")
			assertTrue(
				okR1 and resR1.queued == true and #resR1.started == 0,
				"first rematch consent must queue, not start"
			)
			assertEq(resR1.consentCount, 1, "one consent recorded")
			assertEq(resR1.needed, 2, "both humans needed")
			local sawRematchCallout = false
			for _, callout in core.pendingCallouts do
				if
					callout.kind == "race_queue"
					and string.find(callout.message, "REMATCH QUEUED") ~= nil
				then
					sawRematchCallout = true
				end
			end
			assertTrue(sawRematchCallout, "lobby must be told a rematch is queuing")
			-- Second consent: fresh match, same lobby, both humans + bots.
			local okR2, _rr2, resR2 = GameCore.handleRaceRematch(core, 1102, {}, 6031, "2026-12-09")
			assertTrue(okR2 and #resR2.started == 2, "second consent starts the rematch")
			local match2 = GameCore.getRaceMatchForUser(core, 1101)
			assertTrue(
				match2 ~= nil and match2.matchId ~= match.matchId,
				"rematch is a fresh match"
			)
			assertTrue(
				GameCore.getRaceMatchForUser(core, 1102) == match2,
				"both humans land in the rematch match"
			)
			assertEq(#match2.racerOrder, 4, "rematch keeps 2 humans + 2 bots")
			assertEq(
				RaceCore.lobbyKey(match2),
				RaceCore.lobbyKey(match),
				"rematch keeps the same lobby key"
			)
		end,
	},
}
