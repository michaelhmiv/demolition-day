--!nonstrict

local GameCore = require("../src/shared/GameCore")
local ProfileCore = require("../src/server/Data/ProfileCore")

return {
	{
		name = "Networking Stage 2 abuse matrix (valid, wrong-type, nan, burst, yield-race, respawn-stale, leave-cleanup, two-players)",
		run = function()
			local core = GameCore.create()
			GameCore.addPlayer(core, 1, "P1", ProfileCore.defaultData())
			GameCore.addPlayer(core, 2, "P2", ProfileCore.defaultData())

			-- wrong-type
			local okBad, rBad = GameCore.handleStartRun(core, 1, 12345, 10, "2026-12-08")
			assert(not okBad and rBad == "wrong_type", "wrong-type must fail")

			-- valid
			local okStart, _, info =
				GameCore.handleStartRun(core, 1, { isCotD = false }, 10, "2026-12-08")
			assert(okStart and info ~= nil, "valid StartRun must succeed")

			-- nan
			local okNan, rNan = GameCore.handleFlightIntent(
				core,
				1,
				{ runId = info.runId, steerX = 0 / 0, steerY = 0, throttle = 1 },
				0.03,
				10.5
			)
			assert(not okNan and rNan == "nan_or_invalid_intent", "NaN must be rejected")

			-- burst
			local okBurst, rBurst =
				GameCore.handleStartRun(core, 1, { isCotD = false }, 10.05, "2026-12-08")
			assert(not okBurst and rBurst == "rate_limited", "burst must be rate-limited")

			-- yield-race
			core.sessions[1].inFlightOp = true
			local okRace, rRace =
				GameCore.handleUpgradeLine(core, 1, { lineId = "tank_capacity" }, 11.0)
			assert(not okRace and rRace == "yield_race", "yield-race must be blocked")
			core.sessions[1].inFlightOp = false

			-- respawn-stale nonce
			local okStale, rStale = GameCore.handleFlightIntent(
				core,
				1,
				{ runId = info.runId + 99, steerX = 0, steerY = 0, throttle = 1 },
				0.03,
				11.2
			)
			assert(not okStale and rStale == "stale_run_nonce", "stale nonce must be rejected")

			-- two-players spectate + leave-cleanup
			local okSpec = GameCore.handleSpectateTarget(core, 2, { targetUserId = 1 }, 11.5)
			assert(okSpec, "P2 must be able to spectate active flyer P1")
			GameCore.removePlayer(core, 1)
			assert(core.sessions[1] == nil, "P1 must be removed")
			assert(
				core.sessions[2].spectatingUserId == nil,
				"P2 spectate target must clear on P1 leave"
			)
		end,
	},
}
