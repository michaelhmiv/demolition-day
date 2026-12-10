--!nonstrict
--[[
	FP5 Section 6 spec (items 126-150): Shared-Course Races depth -- bot
	personalities + bracket-scaled imperfections, Team Combo / First-Blood,
	finish arch + Blitz heartbeat, Drafting, rival pips, leader crown,
	destroyed-building ghost outlines, lime refill-orb beacons, QUICK JOIN,
	1v1 Duels, Grid Flyover, podium rockets + superlatives, Race Rating
	divisions, party codes, 2v2 team balancing, rematch vote bar, competitive
	podium payouts, Spectate Teammate, quick-chat reactions, Weekly Race
	Wins board, grid lock, and the team-colored standings border.
]]

local fs = require("@lune/fs")
local balance = require("../src/shared/balance")
local GameCore = require("../src/shared/GameCore")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RaceCore = require("../src/shared/RaceCore")
local RaceDepth = require("../src/shared/RaceDepth")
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

local function assertNear(got, want, tol, msg)
	if tol >= math.abs(got - want) then
		return
	end
	error(string.format("%s (got %s, want %s)", msg or "near", tostring(got), tostring(want)))
end

local function contains(path, needle, msg)
	local src = fs.readFile(path)
	if string.find(src, needle, 1, true) == nil then
		error((msg or "missing wiring") .. " (needle: " .. needle .. " in " .. path .. ")")
	end
end

local function findLandmarkCore(match, startSeg)
	for segIdx = startSeg, 60 do
		local seg = RaceCore.ensureMatchSegment(match, segIdx)
		if seg.themeId == "landmark" then
			for _, part in seg.parts do
				if part.isCore or part.kind == "core" then
					return segIdx, part.id
				end
			end
		end
	end
	return nil, nil
end

return {
	{
		name = "FP5 items 126/127: bot personalities, loadouts, bracket-scaled imperfections",
		run = function()
			local core = GameCore.create()
			GameCore.addPlayer(core, 9201, "Solo", ProfileCore.defaultData())
			local ok = GameCore.handleQueueRace(
				core,
				9201,
				{ raceMode = "bot_practice" },
				100,
				"2026-12-09"
			)
			assertTrue(ok, "bot practice queue failed")
			local match = GameCore.getRaceMatchForUser(core, 9201)
			assertTrue(match ~= nil, "practice match missing")
			local byName = {}
			for _, uid in match.racerOrder do
				local racer = match.racers[uid]
				if racer.isBot then
					byName[racer.name] = racer
				end
			end
			local bull = byName["Bot_Bulldozer"]
			local ace = byName["Bot_Ace"]
			local riko = byName["Bot_Ricochet"]
			assertTrue(
				bull ~= nil and ace ~= nil and riko ~= nil,
				"headline personality bots missing"
			)
			assertEq(bull.personality, "bulldozer", "Bulldozer personality")
			assertEq(ace.personality, "ace", "Ace personality")
			assertEq(riko.personality, "ricochet", "Ricochet personality")
			assertEq(bull.loadoutId, "ram", "Bulldozer Ram loadout")
			assertEq(ace.loadoutId, "speed", "Ace Speed loadout")
			assertEq(riko.loadoutId, "ricochet", "Ricochet loadout")
			assertEq(bull.specializationId, "juggernaut", "Bulldozer Juggernaut Core")
			assertEq(ace.specializationId, "afterburner", "Ace Afterburner Core")
			assertEq(riko.specializationId, "pinball", "Ricochet Pinball Core")
			assertEq(bull.run.specializationId, "juggernaut", "Bulldozer flies its Core")
			-- Balance table carries the same identities for backfill bots.
			local defsByName = {}
			for _, def in balance.RACES.BOT_DEFS do
				defsByName[def.name] = def
			end
			assertEq(defsByName["Bot_Bulldozer"].personality, "bulldozer", "balance Bulldozer")
			assertEq(defsByName["Bot_Ace"].loadoutId, "speed", "balance Ace loadout")
			assertEq(
				defsByName["Bot_Ricochet"].specializationId,
				"pinball",
				"balance Ricochet core"
			)
			-- Personality steering: Ram throttle beats Ricochet at equal skill,
			-- and the Bulldozer never air-brakes away from its center line.
			bull.skill = 0.8
			riko.skill = 0.8
			bull.run.pos[1] = -30
			bull.run.fuel = bull.run.maxFuel * 0.8
			riko.run.fuel = riko.run.maxFuel * 0.8
			local bullIntent = RaceCore.stepBotIntent(match, bull)
			local rikoIntent = RaceCore.stepBotIntent(match, riko)
			assertTrue(
				bullIntent.throttle > rikoIntent.throttle,
				"Bulldozer throttle must beat Ricochet at equal skill"
			)
			assertTrue(bullIntent.airBrake == false, "Bulldozer rams without air-brake avoidance")
			-- Imperfections: miss chance falls with skill, bracket scale falls
			-- as rating rises, and wear rates fall with skill.
			assertTrue(
				RaceDepth.botMissChance(0.6, 1) > RaceDepth.botMissChance(0.95, 1),
				"sharper bots miss less"
			)
			assertTrue(
				RaceDepth.botMissesPickup(0.6, 1, 777, 42)
					== RaceDepth.botMissesPickup(0.6, 1, 777, 42),
				"miss roll deterministic"
			)
			local sawMiss = false
			local sawHit = false
			for bucket = 1, 200 do
				if RaceDepth.botMissesPickup(0.6, 1, 777, bucket) then
					sawMiss = true
				else
					sawHit = true
				end
			end
			assertTrue(sawMiss and sawHit, "bots must sometimes miss and sometimes collect")
			assertTrue(
				RaceDepth.bracketScaleForRating(500) > RaceDepth.bracketScaleForRating(2000),
				"higher bracket faces sharper bots"
			)
			local sloppyWear = RaceDepth.botWearRates(0.6, 1)
			local sharpWear = RaceDepth.botWearRates(0.95, 1)
			assertTrue(
				sloppyWear.fuelPerSec > sharpWear.fuelPerSec,
				"sloppier bots drain more fuel"
			)
			assertTrue(
				sloppyWear.hullPerImpact > sharpWear.hullPerImpact,
				"sloppier bots take more hull wear"
			)
			assertTrue(
				match.botBracketScale >= 0.7 and 1.15 >= match.botBracketScale,
				"bracket scale clamped"
			)
		end,
	},
	{
		name = "FP5 items 128/129: Team Combo crack-to-smash +25% both, First Blood +150",
		run = function()
			local match = RaceCore.createMatch("spec_combo", "team_2v2", false, 4242, 1, {
				{ userId = 1, name = "RedA" },
				{ userId = 2, name = "BlueA" },
				{ userId = 3, name = "RedB" },
				{ userId = 4, name = "BlueB" },
			}, 100)
			assertEq(match.racers[1].teamId, "red", "parity red A")
			assertEq(match.racers[3].teamId, "red", "parity red B")
			local segIdx, coreId = findLandmarkCore(match, 1)
			assertTrue(segIdx ~= nil, "landmark core fixture missing")
			assertTrue(RaceCore.noteCoreCrack(match, 1, segIdx, coreId, 100), "red crack recorded")
			local okClaim, pts, _rub, _orb, info =
				RaceCore.claimPartBreak(match, 3, segIdx, coreId, 101.5)
			assertTrue(okClaim, "teammate smash must claim")
			assertTrue(info ~= nil and info.teamCombo == true, "TEAM ASSIST combo must trigger")
			assertTrue(info.firstBlood == true, "first landmark core is First Blood")
			local bonus = math.floor(pts * balance.RACES.TEAM_COMBO_BONUS_FRACTION + 0.5)
			assertEq(info.teamComboBonus, bonus, "combo bonus is +25% of the smash")
			assertEq(match.racers[1].score, bonus, "cracking teammate also paid +25%")
			assertEq(
				match.racers[3].score,
				pts + balance.RACES.FIRST_BLOOD_BONUS_SCORE + bonus,
				"smasher paid base + first blood + combo"
			)
			assertEq(match.teamComboCount, 1, "combo counted once")
			-- Second landmark core: no more First Blood.
			local seg2, core2 = findLandmarkCore(match, segIdx + 1)
			assertTrue(seg2 ~= nil, "second landmark fixture missing")
			local _ok2, _pts2, _r2, _o2, info2 = RaceCore.claimPartBreak(match, 2, seg2, core2, 102)
			assertTrue(info2 ~= nil and info2.firstBlood == false, "First Blood pays only once")

			-- Expired window: crack at 100, smash at 103 pays no combo.
			local stale = RaceCore.createMatch("spec_combo_stale", "team_2v2", false, 4242, 1, {
				{ userId = 1, name = "RedA" },
				{ userId = 2, name = "BlueA" },
				{ userId = 3, name = "RedB" },
				{ userId = 4, name = "BlueB" },
			}, 100)
			local sSeg, sCore = findLandmarkCore(stale, 1)
			RaceCore.noteCoreCrack(stale, 1, sSeg, sCore, 100)
			local _okS, _ptsS, _rS, _oS, infoS = RaceCore.claimPartBreak(stale, 3, sSeg, sCore, 103)
			assertTrue(
				infoS ~= nil and infoS.teamCombo == false,
				"expired crack window pays no combo"
			)
			assertEq(stale.racers[1].score, 0, "expired crack pays partner nothing")

			-- Opponent smash: blue finishing red's crack earns no combo.
			local foe = RaceCore.createMatch("spec_combo_foe", "team_2v2", false, 4242, 1, {
				{ userId = 1, name = "RedA" },
				{ userId = 2, name = "BlueA" },
				{ userId = 3, name = "RedB" },
				{ userId = 4, name = "BlueB" },
			}, 100)
			local fSeg, fCore = findLandmarkCore(foe, 1)
			RaceCore.noteCoreCrack(foe, 1, fSeg, fCore, 100)
			local _okF, _ptsF, _rF, _oF, infoF = RaceCore.claimPartBreak(foe, 2, fSeg, fCore, 101)
			assertTrue(
				infoF ~= nil and infoF.teamCombo == false,
				"opponent smash earns no Team Combo"
			)
		end,
	},
	{
		name = "FP5 items 130/131/132/133: drafting, rival pip, crown, blitz heartbeat windows",
		run = function()
			local match = RaceCore.createMatch("spec_draft", "ffa", false, 777, 1, {
				{ userId = 11, name = "Leader" },
				{ userId = 12, name = "Chaser" },
			}, 100)
			match.racers[11].score = 500
			match.racers[12].score = 100
			match.racers[11].run.pos = { 0, 22, -30 }
			match.racers[12].run.pos = { 2, 23, 0 }
			local draft = RaceCore.draftingStateFor(match, 12)
			assertTrue(draft.active == true, "drafting active directly behind leader in band")
			assertEq(draft.leaderUserId, 11, "drafting leader is rank 1")
			assertEq(draft.gapStuds, 30, "drafting gap studs")
			match.racers[11].run.pos = { 30, 22, -30 }
			local draftSide = RaceCore.draftingStateFor(match, 12)
			assertTrue(draftSide.active == false, "drafting inactive when laterally offset")
			match.racers[11].run.pos = { 0, 22, -300 }
			assertTrue(
				RaceCore.draftingStateFor(match, 12).active == false,
				"drafting inactive beyond band"
			)
			-- Rival pip: leader 30 ahead inside 80 studs reads AHEAD.
			match.racers[11].run.pos = { 0, 22, -30 }
			local pip = RaceCore.rivalPipFor(match, 12)
			assertTrue(pip.visible == true and pip.direction == "ahead", "rival ahead pip visible")
			assertNear(pip.distanceStuds, 30, 2, "rival pip distance")
			match.racers[11].run.pos = { 0, 22, -300 }
			assertTrue(
				RaceCore.rivalPipFor(match, 12).visible == false,
				"pip hidden beyond 80 studs"
			)
			assertEq(RaceCore.crownUserIdFor(match), 11, "golden crown on rank 1")
			-- Pure windows.
			assertTrue(RaceDepth.blitzHeartbeatActive("blitz", 15) == true, "heartbeat at 15s")
			assertTrue(
				RaceDepth.blitzHeartbeatActive("blitz", 16) == false,
				"no heartbeat before window"
			)
			assertTrue(
				RaceDepth.blitzHeartbeatActive("sprint", 10) == false,
				"no heartbeat in sprint"
			)
			assertEq(balance.RACES.FIRST_BLOOD_BONUS_SCORE, 150, "First Blood +150")
			assertEq(balance.RACES.DRAFTING_EFFICIENCY, 0.05, "drafting +5% efficiency")
			assertEq(balance.RACES.RIVAL_PIP_RANGE_STUDS, 80, "pip range 80 studs")
			-- Wiring source checks.
			contains("src/server/FieldBuilder.lua", "FinishCheckerTop_", "second checker row")
			contains("src/client/EffectsController.lua", "spawnFinishFireworks", "fireworks")
			contains("src/client/AudioController.lua", "playBlitzHeartbeat", "heartbeat audio")
			contains("src/client/ClientBootstrap.client.lua", "15 SECONDS LEFT!", "heartbeat stamp")
			contains("src/client/FlightController.lua", "SlipstreamStreak", "slipstream visual")
			contains("src/client/FlightController.lua", "LeaderCrown", "leader crown")
			contains("src/client/ui/RunHudSurface.lua", "RivalPipTop", "rival pip top")
			contains("src/client/ui/RunHudSurface.lua", "DRAFTING! SLIPSTREAM", "drafting label")
		end,
	},
	{
		name = "FP5 items 134/135: ghost outline + lime refill orb beacon wiring",
		run = function()
			contains(
				"src/client/EffectsController.lua",
				"DestroyedGhostOutline",
				"ghost outline part"
			)
			contains("src/client/EffectsController.lua", "GHOST_OUTLINE_SECONDS", "ghost lifetime")
			contains("src/server/FieldBuilder.lua", "REFILL ORB!", "refill orb micro-icon")
			contains("src/server/FieldBuilder.lua", "150, 255, 70", "lime beacon color")
			contains("src/server/FieldBuilder.lua", "_Beacon", "orb beacon beam")
			assertEq(balance.RACES.GHOST_OUTLINE_SECONDS, 2.5, "ghost flash seconds")
			assertEq(balance.RACES.WRECK_ORB_LIFETIME_SECONDS, 8, "orb lifetime stays 8s")
		end,
	},
	{
		name = "FP5 items 137/138/142/143/149: duel, grid lock, party code, team balancing, flyover",
		run = function()
			-- Snake draft: strongest+weakest share a team.
			local teams = RaceDepth.balanceTeams({
				{ userId = 1, rating = 2000, tierScore = 100 },
				{ userId = 2, rating = 1700, tierScore = 80 },
				{ userId = 3, rating = 1400, tierScore = 40 },
				{ userId = 4, rating = 1100, tierScore = 0 },
			})
			assertEq(teams[1], "red", "strongest red")
			assertEq(teams[4], "red", "weakest joins strongest (snake)")
			assertEq(teams[2], "blue", "second strongest blue")
			assertEq(teams[3], "blue", "third blue")
			local openMatch = RaceCore.createMatch("spec_balance", "team_2v2", true, 555, 1, {
				{
					userId = 21,
					name = "Ace",
					rating = 2200,
					levels = TrackSystem.getPresetBuild("cotd_loaner"),
				},
				{
					userId = 22,
					name = "Mid",
					rating = 1600,
					levels = TrackSystem.getPresetBuild("median"),
				},
				{ userId = 23, name = "Low", rating = 1200, levels = TrackSystem.defaultLevels() },
				{
					userId = 24,
					name = "Rookie",
					rating = 1000,
					levels = TrackSystem.defaultLevels(),
				},
			}, 100)
			assertEq(openMatch.racers[21].teamId, "red", "open-build snake strongest red")
			assertEq(openMatch.racers[24].teamId, "red", "open-build snake weakest red")
			-- Party code shapes by mode.
			assertEq(RaceDepth.partyCodeFor("ffa", 123456), "RACE-FFA-3456", "ffa party code")
			assertEq(RaceDepth.partyCodeFor("team_2v2", 42), "RACE-2V2-0042", "2v2 party code")
			assertEq(RaceDepth.partyCodeFor("duel", 42), "RACE-DUEL-0042", "duel party code")
			-- Grid flyover pan: starts at -span, arcs through center, neutral off.
			local fly0 = RaceDepth.gridFlyoverOffset(3, 3, 33)
			assertNear(fly0.x, -33, 0.01, "flyover starts left")
			local flyMid = RaceDepth.gridFlyoverOffset(1.5, 3, 33)
			assertNear(flyMid.x, 0, 0.01, "flyover mid center")
			assertTrue(flyMid.y > 3, "flyover arcs up mid-pan")
			assertEq(RaceDepth.gridFlyoverOffset(0, 3, 33).progress, 0, "flyover neutral at GO")
			assertTrue(RaceDepth.gridLocked(3) == true, "grid locks at T-3")
			assertTrue(RaceDepth.gridLocked(3.5) == false, "grid open before lock")
			-- Duel queue: two humans, bots off, instant start.
			local core = GameCore.create()
			GameCore.addPlayer(core, 9301, "DuelA", ProfileCore.defaultData())
			GameCore.addPlayer(core, 9302, "DuelB", ProfileCore.defaultData())
			GameCore.addPlayer(core, 9303, "Late", ProfileCore.defaultData())
			local ok1, _r1, res1 = GameCore.handleQueueRace(
				core,
				9301,
				{ raceMode = "duel", wantsBots = false, autoBackfill = false },
				1000,
				"2026-12-09"
			)
			assertTrue(ok1 and res1.queued == true and #res1.started == 0, "first duelist waits")
			local ok2, _r2, res2 = GameCore.handleQueueRace(
				core,
				9302,
				{ raceMode = "duel", wantsBots = false, autoBackfill = false },
				1001,
				"2026-12-09"
			)
			assertTrue(ok2 and #res2.started == 2, "second duelist starts the 1v1 instantly")
			local duel = GameCore.getRaceMatchForUser(core, 9301)
			assertTrue(duel ~= nil and duel.mode == "duel", "duel match mode")
			assertEq(#duel.racerOrder, 2, "duel fields exactly 2")
			assertTrue(RaceCore.isGridLocked(duel, 1001) == true, "grid locked at countdown start")
			local info = res2.started[1].info
			assertTrue(info.gridLocked == true, "start info carries grid lock")
			assertTrue(info.gridFlyoverSeconds == 3, "start info carries flyover window")
			-- Late joiner during countdown queues for NEXT race, roster frozen.
			local ok3, _r3, res3 = GameCore.handleQueueRace(
				core,
				9303,
				{ raceMode = "duel", wantsBots = false, autoBackfill = false },
				1002,
				"2026-12-09"
			)
			assertTrue(ok3 and res3.queued == true, "late joiner seats into next queue")
			assertEq(#duel.racerOrder, 2, "late joiner cannot alter locked grid")
			local snap = GameCore.getRaceLobbySnapshot(core, 9303, 1002)
			assertTrue(
				snap.queued == true and snap.partyCode == "RACE-DUEL-9303",
				"next-queue party code from host"
			)
			assertTrue(RaceDepth.duelReady(2, false) == true, "duel ready pure rule")
			assertTrue(RaceDepth.duelReady(2, true) == false, "bots-on duel not duel-ready")
			contains("src/client/ui/HubSurface.lua", "QueueDuelButton", "duel button")
			contains("src/client/ui/HubSurface.lua", "INVITE ALL HUB", "invite all hub")
			contains("src/client/ui/HubSurface.lua", "COPY PARTY CODE", "copy party code")
			contains("src/client/FlightController.lua", "gridFlyoverOffset", "flyover camera")
		end,
	},
	{
		name = "FP5 items 136/141/144/145/147/148: quick join, rating division, rematch bar, payouts, quick chat, weekly wins",
		run = function()
			-- Pure rating + rematch + quick join rules.
			assertEq(RaceDepth.divisionForRating(1000).label, "BRONZE", "start division bronze")
			assertEq(RaceDepth.divisionForRating(2400).label, "DEMOLITION ACE", "ace division")
			assertEq(RaceDepth.ratingLabel(1500), "GOLD 1500", "rating label")
			assertEq(RaceDepth.ratingDeltaForRank(1, 4, true), 40, "win rating delta")
			assertEq(RaceDepth.ratingDeltaForRank(2, 4, false), 25, "2nd rating delta")
			assertEq(RaceDepth.clampRating(99999), 3000, "rating ceiling")
			assertNear(RaceDepth.rematchBarFraction(3, 4), 0.75, 0.001, "rematch 3/4 bar")
			assertNear(
				RaceDepth.rematchWindowRemainingFraction(2.5, 5),
				0.5,
				0.001,
				"rematch window drain"
			)
			assertTrue(
				RaceDepth.quickJoinActive(1) == true and RaceDepth.quickJoinActive(0) == false,
				"quick join glow rule"
			)
			assertTrue(
				string.find(RaceDepth.quickJoinLabel(1, 4), "1/4 IN QUEUE", 1, true) ~= nil,
				"quick join label"
			)
			assertEq(
				RaceDepth.weekKeyForDate("2026-12-09"),
				"2026-12-07",
				"Wednesday maps to Monday week"
			)
			assertEq(RaceDepth.weekKeyForDate("2026-12-13"), "2026-12-07", "Sunday same week")
			assertEq(RaceDepth.weekKeyForDate("2026-12-14"), "2026-12-14", "next Monday new week")
			assertEq(#RaceDepth.QUICK_CHAT_LABELS, 4, "four quick-chat reactions")
			assertEq(
				RaceDepth.QUICK_CHAT_LABELS[2].text,
				"BOOM!",
				"quick chat payloads safe presets"
			)
			-- Live settle: rating + weekly wins move on a race win; placement
			-- bonus stacks on normal run Rubble (competitive with solo).
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9401, "Rated", profile)
			GameCore.handleQueueRace(core, 9401, { raceMode = "bot_practice" }, 2000, "2026-12-09")
			local match = GameCore.getRaceMatchForUser(core, 9401)
			local run = core.sessions[9401].activeRun
			match.racers[9401].score = 500
			run.damageDealt = 10000
			run.damageDealtByBand = { band_1_opener = 10000 }
			run.distance = 2005
			run.pos[3] = -2005
			RaceCore.checkFinish(match, 9401, 2005)
			local okSettle, _rs, resSettle = GameCore.handleSettleRun(
				core,
				9401,
				{ runId = run.runId, forceSettle = true },
				2006,
				"2026-12-09"
			)
			assertTrue(okSettle, "race settle failed")
			assertEq(profile.RaceRating, 1040, "win pays +40 rating")
			assertEq(profile.WeeklyRaceWins, 1, "weekly race win counted")
			assertEq(profile.WeeklyRaceWinsWeek, "2026-12-07", "weekly key Monday")
			assertEq(resSettle.raceRating, 1040, "settle carries new rating")
			assertEq(resSettle.racePlacementBonus, 500, "1st placement bonus")
			assertTrue(
				resSettle.summary.finalRubble > 500,
				"race payout = solo rubble + placement bonus"
			)
			assertTrue(
				resSettle.racePodium.rematchNeeded >= 1,
				"podium carries rematch vote counts"
			)
			-- Quick-chat emotes accepted on the podium lobby, bogus rejected.
			local qcOk = GameCore.handleRaceEmote(core, 9401, { emote = "BOOM!" }, 2007)
			assertTrue(qcOk, "BOOM! quick chat accepted")
			local qcBad, qcReason =
				GameCore.handleRaceEmote(core, 9401, { emote = "FREE TEXT" }, 2008)
			assertTrue(not qcBad and qcReason == "invalid_emote", "free text quick chat rejected")
			-- Profile repair clamps rating + weekly counters.
			local repaired = ProfileCore.defaultData()
			repaired.RaceRating = 99999
			repaired.WeeklyRaceWins = -5
			ProfileCore.repair(repaired)
			assertEq(repaired.RaceRating, 3000, "repair clamps rating ceiling")
			assertEq(repaired.WeeklyRaceWins, 0, "repair floors weekly wins")
			contains("src/client/ui/HubSurface.lua", "QuickJoinRaceButton", "quick join button")
			contains("src/client/ui/HubSurface.lua", "RaceDivisionBadge", "division badge")
			contains("src/client/ui/RunEndSurface.lua", "RematchVoteBar", "rematch vote bar")
			contains("src/client/ui/RunEndSurface.lua", "QuickChat_", "quick chat buttons")
			contains("src/server/HubBuilder.lua", "WEEKLY RACE WINS", "weekly wins board")
		end,
	},
	{
		name = "FP5 items 139/140/146/150: podium rockets + superlatives, spectate teammate, team border",
		run = function()
			local match = RaceCore.createMatch("spec_super", "ffa", false, 888, 1, {
				{ userId = 31, name = "Champ", equippedSkin = "gold", equippedTrail = "flame" },
				{ userId = 32, name = "Chaser", equippedSkin = "chrome", equippedTrail = "plasma" },
				{ userId = 33, name = "Third" },
				{ userId = 34, name = "Saver" },
			}, 100)
			match.racers[31].score = 300
			match.racers[31].coresStolen = 4
			match.racers[31].run.maxChainMultiplier = 5
			match.racers[31].run.fuel = 10
			match.racers[32].score = 200
			match.racers[32].coresStolen = 1
			match.racers[32].run.maxChainMultiplier = 3
			match.racers[32].run.fuel = 40
			match.racers[33].score = 100
			match.racers[33].run.fuel = 30
			match.racers[34].score = 50
			match.racers[34].run.fuel = match.racers[34].run.maxFuel
			match.racers[31].run.distance = 2000
			RaceCore.checkFinish(match, 31, 110)
			RaceCore.noteRacerEnded(match, 32, 111)
			RaceCore.noteRacerEnded(match, 33, 112)
			RaceCore.noteRacerEnded(match, 34, 113)
			local podium = RaceCore.buildPodium(match, 31)
			assertEq(podium.entries[1].equippedSkin, "gold", "podium skin identity")
			assertEq(podium.entries[1].equippedTrail, "flame", "podium trail identity")
			assertEq(podium.entries[1].maxChainMult, 5, "podium chain tracked")
			assertEq(podium.entries[1].placementBonus, 500, "competitive 1st bonus")
			assertEq(podium.entries[2].placementBonus, 250, "competitive 2nd bonus")
			assertEq(podium.entries[3].placementBonus, 100, "competitive 3rd bonus")
			local supByKind = {}
			for _, sup in podium.superlatives do
				supByKind[sup.kind] = sup
			end
			assertTrue(
				supByKind["MOST_CORES_STOLEN"] ~= nil
					and supByKind["MOST_CORES_STOLEN"].userId == 31,
				"most cores superlative"
			)
			assertTrue(
				supByKind["LONGEST_CHAIN"] ~= nil and supByKind["LONGEST_CHAIN"].userId == 31,
				"longest chain superlative"
			)
			assertTrue(
				supByKind["FUEL_MASTER"] ~= nil and supByKind["FUEL_MASTER"].userId == 34,
				"fuel master superlative"
			)
			assertTrue(supByKind["MVP"] ~= nil and supByKind["MVP"].userId == 31, "MVP superlative")
			-- Spectate teammate: crashed red racer watches the red partner.
			local core = GameCore.create()
			for uid = 41, 44 do
				GameCore.addPlayer(core, uid, "Team" .. tostring(uid), ProfileCore.defaultData())
			end
			GameCore.handleQueueRace(
				core,
				41,
				{ raceMode = "team_2v2", autoBackfill = false },
				3000,
				"2026-12-09"
			)
			GameCore.handleQueueRace(
				core,
				42,
				{ raceMode = "team_2v2", autoBackfill = false },
				3000,
				"2026-12-09"
			)
			GameCore.handleQueueRace(
				core,
				43,
				{ raceMode = "team_2v2", autoBackfill = false },
				3000,
				"2026-12-09"
			)
			GameCore.handleQueueRace(
				core,
				44,
				{ raceMode = "team_2v2", autoBackfill = false },
				3000,
				"2026-12-09"
			)
			local teamMatch = GameCore.getRaceMatchForUser(core, 41)
			assertTrue(teamMatch ~= nil and teamMatch.mode == "team_2v2", "2v2 match started")
			RaceCore.noteRacerEnded(teamMatch, 41, 3005)
			local spec = GameCore.getRaceSpectateState(core, 41)
			assertTrue(spec ~= nil, "spectate state exists")
			assertTrue(spec.isTeammateSpectate == true, "crashed racer spectates teammate")
			assertEq(spec.spectateUserId, 43, "teammate is the red partner")
			assertEq(spec.spectateName, "Team43", "teammate name carried")
			-- Team border accent pure rule (item 150).
			local redBorder = RaceDepth.teamBorderRgb("red", "team_2v2")
			assertTrue(
				redBorder ~= nil and redBorder.thickness == 2 and redBorder.rgb[1] == 232,
				"red 2px border"
			)
			local blueBorder = RaceDepth.teamBorderRgb("blue", "team_2v2")
			assertTrue(blueBorder ~= nil and blueBorder.rgb[3] == 244, "blue border")
			assertTrue(RaceDepth.teamBorderRgb("solo_1", "ffa") == nil, "no team border in FFA")
			contains("src/client/ui/RunHudSurface.lua", "teamBorderRgb", "standings border wiring")
			contains("src/client/ui/RunEndSurface.lua", "PodiumRocket3D", "podium 3D rocket")
			contains("src/client/ui/RunEndSurface.lua", "PodiumSuperlative_", "superlative rows")
			contains(
				"src/client/ClientBootstrap.client.lua",
				"TEAMMATE ",
				"teammate spectate label"
			)
		end,
	},
}
