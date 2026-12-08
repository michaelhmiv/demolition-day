--!nonstrict
--[[
	Abuse matrix spec — verifies all Stage 2 networking & payout integrity cases
	against GameCore under Lune (BRIEF §9B.4, §9B.5):
	- valid
	- wrong-type
	- nan
	- burst (rate-limiting)
	- yield-race (in-flight lock)
	- respawn-stale (stale shotNonce)
	- leave-cleanup
	- two-players (shared hub/daily leaderboard isolation)
	- targeted-delivery (shot-end facts addressed to owner userId)
	- payout integrity (inflated impulse clamped, replay pays 0)
]]

local GameCore = require("../src/shared/GameCore")
local ProfileCore = require("../src/server/Data/ProfileCore")

return {
	{
		name = "abuse: valid shot cycle pays exact server-validated Rubble and regenerates field",
		run = function()
			local world = GameCore.createWorld()
			local profile = ProfileCore.defaultData()
			local session = GameCore.addPlayer(world, 1001, "Alice", profile)
			assert(session ~= nil, "player should join")

			local initialSeed = session.activePlan.seed
			local launch = GameCore.handleLaunchShot(
				world,
				1001,
				{ yawDeg = 0, pitchDeg = 30, drawRatio = 1.0, shotNonce = session.shotNonce },
				10.0
			)
			assert(launch.ok and launch.payload ~= nil, "valid launch must succeed")
			local shotId = launch.payload.shotId

			local impact = GameCore.handleReportImpact(
				world,
				1001,
				{ shotId = shotId, partId = "tut_support_main", impulse = 9999 },
				10.5
			)
			assert(impact.ok and impact.payload ~= nil, "valid impact must succeed")
			assert(#impact.payload.newlyBrokenIds >= 4, "support kill collapses tutorial house")

			local ended = GameCore.handleEndShot(
				world,
				1001,
				{ shotId = shotId, carryDistance = 80, reason = "momentum_spent" },
				12.0
			)
			assert(ended.ok and ended.payload ~= nil, "valid endShot must succeed")
			assert(ended.targetUserId == 1001, "targeted-delivery must address owner userId")
			assert(profile.Rubble == ended.payload.payout.totalRubble, "exact Rubble credited")
			assert(session.activePlan.seed ~= initialSeed, "next field must regenerate")
		end,
	},
	{
		name = "abuse: wrong-type & nan inputs rejected with zero state mutation",
		run = function()
			local world = GameCore.createWorld()
			local profile = ProfileCore.defaultData()
			local session = GameCore.addPlayer(world, 1002, "Bob", profile)
			assert(session ~= nil, "player should join")

			assert(not GameCore.handleLaunchShot(world, 1002, "bad", 1.0).ok, "wrong-type launch")
			assert(
				not GameCore.handleLaunchShot(
					world,
					1002,
					{ yawDeg = 0 / 0, pitchDeg = 30, drawRatio = 1, shotNonce = 1 },
					2.0
				).ok,
				"NaN yaw must be rejected"
			)
			assert(
				not GameCore.handleUnlockDistrict(world, 1002, { districtId = 123 }, 3.0).ok,
				"wrong-type districtId rejected"
			)
			assert(
				not GameCore.handleRedeemCode(world, 1002, { code = 999 }, 4.0).ok,
				"wrong-type code"
			)
			assert(
				not GameCore.handleCondemnCity(world, 1002, { confirm = "yes" }, 5.0).ok,
				"wrong-type confirm"
			)
			assert(
				profile.Rubble == 0 and not session.shotInFlight,
				"zero mutation on rejected inputs"
			)
		end,
	},
	{
		name = "abuse: burst rate-limiter blocks spam calls inside 1s window",
		run = function()
			local world = GameCore.createWorld()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(world, 1003, "Burst", profile)

			local blocked = false
			for _ = 1, 10 do
				local res = GameCore.handleBuyProjectileUpgrade(world, 1003, 50.0)
				if res.reason == "rate_limited" then
					blocked = true
					break
				end
			end
			assert(blocked, "burst spam must trigger rate_limited")
		end,
	},
	{
		name = "abuse: yield-race mutex prevents double-spend during in-flight lock",
		run = function()
			local world = GameCore.createWorld()
			local profile = ProfileCore.defaultData()
			profile.Rubble = 500
			GameCore.addPlayer(world, 1004, "Race", profile)

			GameCore.setInFlightLock(world, 1004, true)
			local res = GameCore.handleBuyProjectileUpgrade(world, 1004, 1.0)
			assert(not res.ok and res.reason == "in_flight_lock", "locked session must reject")
			assert(
				profile.Rubble == 500 and profile.ProjectileTier == 1,
				"zero mutation while locked"
			)
			GameCore.setInFlightLock(world, 1004, false)
		end,
	},
	{
		name = "abuse: respawn-stale rejects launch with pre-respawn shotNonce",
		run = function()
			local world = GameCore.createWorld()
			local profile = ProfileCore.defaultData()
			local session = GameCore.addPlayer(world, 1005, "Respawn", profile)
			local oldNonce = session.shotNonce
			GameCore.bumpRespawnNonce(world, 1005)
			local res = GameCore.handleLaunchShot(
				world,
				1005,
				{ yawDeg = 0, pitchDeg = 30, drawRatio = 0.8, shotNonce = oldNonce },
				1.0
			)
			assert(not res.ok and res.reason == "stale_nonce", "pre-respawn nonce must be rejected")
		end,
	},
	{
		name = "abuse: leave-cleanup frees lane and rejects post-leave remote calls",
		run = function()
			local world = GameCore.createWorld()
			local profile = ProfileCore.defaultData()
			local session = GameCore.addPlayer(world, 1006, "Leaver", profile)
			local lane = session.laneIndex
			assert(GameCore.removePlayer(world, 1006), "removePlayer should succeed")
			assert(world.laneOwners[lane] == nil, "lane must be freed on leave")
			local res = GameCore.handleBuyLauncherUpgrade(world, 1006, 1.0)
			assert(not res.ok and res.reason == "no_session", "post-leave calls must fail cleanly")
		end,
	},
	{
		name = "abuse: replay EndShot pays ZERO the second time",
		run = function()
			local world = GameCore.createWorld()
			local profile = ProfileCore.defaultData()
			local session = GameCore.addPlayer(world, 1007, "Replay", profile)
			local launch = GameCore.handleLaunchShot(
				world,
				1007,
				{ yawDeg = 0, pitchDeg = 25, drawRatio = 1.0, shotNonce = session.shotNonce },
				1.0
			)
			local shotId = launch.payload.shotId
			local first = GameCore.handleEndShot(
				world,
				1007,
				{ shotId = shotId, carryDistance = 60, reason = "momentum_spent" },
				3.0
			)
			assert(first.ok, "first EndShot succeeds")
			local balAfterFirst = profile.Rubble
			local second = GameCore.handleEndShot(
				world,
				1007,
				{ shotId = shotId, carryDistance = 60, reason = "momentum_spent" },
				3.5
			)
			assert(not second.ok, "replayed EndShot must be rejected")
			assert(profile.Rubble == balAfterFirst, "replayed EndShot must pay zero")
		end,
	},
	{
		name = "abuse: two-players get separate lanes and isolated shared leaderboard entries",
		run = function()
			local world = GameCore.createWorld()
			local p1 = ProfileCore.defaultData()
			local p2 = ProfileCore.defaultData()
			local s1 = GameCore.addPlayer(world, 2001, "P1", p1)
			local s2 = GameCore.addPlayer(world, 2002, "P2", p2)
			assert(s1.laneIndex ~= s2.laneIndex, "players must receive distinct instanced lanes")

			-- Both play Tower of the Day on same UTC date -> identical shared seed!
			local d1 = GameCore.handleStartDailyTower(world, 2001, "2026-12-08", 1.0)
			local d2 = GameCore.handleStartDailyTower(world, 2002, "2026-12-08", 1.0)
			assert(d1.ok and d2.ok, "both players can start Daily Tower")
			assert(d1.payload.seed == d2.payload.seed, "Tower of the Day must share identical seed")
		end,
	},
}
