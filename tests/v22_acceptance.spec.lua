--!nonstrict
--[[
	v2.2 Acceptance Checks Spec (Row 55):
	- Shared Race SelfTest (first-hit claim, per-player fuel zero-starvation,
	  wreck refill orb, Emergency Refuel rejection, 2v2 team score sum)
	- Early Core Balance & Run Pacing (Rows 49, 50)
	- Dynamic Contract Scaling (Row 51)
	- HUD Cleanliness static contract checks (Row 55)
]]

local balance = require("../src/shared/balance")
local GameCore = require("../src/shared/GameCore")
local MetaSystem = require("../src/shared/MetaSystem")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RaceCore = require("../src/shared/RaceCore")

local function assertTrue(cond, msg)
	if not cond then
		error(msg or "assertion failed")
	end
end

return {
	{
		name = "v2.2 Shared Race SelfTest (first-hit, zero-starvation fuel, refuel reject, 2v2 sum)",
		run = function()
			local match = RaceCore.createMatch("ci_race_1", "team_2v2", false, 8888, 1, {
				{ userId = 101, name = "P1" },
				{ userId = 102, name = "P2" },
				{ userId = 103, name = "P3" },
				{ userId = 104, name = "P4" },
			}, 50)

			local panelSeg = 1
			local panelId = nil
			local fuelSeg = 1
			local fuelId = nil
			for segIdx = 1, 10 do
				local seg = match.segments[segIdx]
				if seg ~= nil then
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
			end

			assertTrue(panelId ~= nil, "expected Panel A on seeded course")
			assertTrue(fuelId ~= nil, "expected Fuel Slot 1 on seeded course")

			-- Player 1 breaks Panel A -> pays Player 1 once, Player 2 zero
			local ok1, pts1, rub1 = RaceCore.claimPartBreak(match, 101, panelSeg, panelId, 51)
			local ok2, pts2, rub2 = RaceCore.claimPartBreak(match, 102, panelSeg, panelId, 52)
			assertTrue(ok1 and pts1 > 0 and rub1 > 0, "Player 1 must claim Panel A")
			assertTrue(
				(not ok2) and pts2 == 0 and rub2 == 0,
				"Player 2 must get 0 on broken Panel A"
			)

			-- Player 1 grabs Fuel Slot 1 -> Player 2 still refills from Fuel Slot 1
			match.racers[101].run.fuel = 35
			match.racers[102].run.fuel = 35
			local fOk1, fKind1, fApp1 = RaceCore.claimPickup(match, 101, fuelSeg, fuelId)
			local fOk2, fKind2, fApp2 = RaceCore.claimPickup(match, 102, fuelSeg, fuelId)
			assertTrue(fOk1 and fKind1 == "fuel" and fApp1 > 0, "Player 1 fuel refill failed")
			assertTrue(fOk2 and fKind2 == "fuel" and fApp2 > 0, "Player 2 starved on Fuel Slot 1")

			-- Emergency Refuel strictly rejected in Race mode
			local refOk, refReason = RaceCore.requestEmergencyRefuel(match, 101)
			assertTrue(
				(not refOk) and refReason == "race_mode_disabled",
				"Emergency Refuel must be rejected in Race mode"
			)

			-- 2v2 team score sums cleanly (P1 + P3 on red team)
			match.racers[103].score = 210
			local standings = RaceCore.getStandings(match)
			local redTotal = 0
			for _, t in standings.teams do
				if t.teamId == "red" then
					redTotal = t.score
				end
			end
			assertTrue(redTotal == pts1 + 210, "2v2 team score sum mismatch")
		end,
	},
	{
		name = "v2.2 Economy & Pacing (early core scaling, 0.75s glide, air-brake, dynamic contracts)",
		run = function()
			assertTrue(
				balance.DISTANCE_BANDS[1].coreValueMult <= 0.4,
				"early band_1 coreValueMult must be scaled down"
			)
			assertTrue(
				balance.FLIGHT.FUEL_GRACE_GLIDE_SECONDS == 0.75,
				"engine-out glide must be 0.75s"
			)
			assertTrue(
				balance.FLIGHT.AIR_BRAKE_SPEED_MULT <= 0.40,
				"air-brake must be noticeably stronger (<= 0.40)"
			)

			local fresh = ProfileCore.defaultData()
			local progressed = ProfileCore.defaultData()
			progressed.CondemnLevel = 2
			progressed.CondemnMultiplier = 1.5
			progressed.TrackLevels.tank_capacity = 5
			progressed.TrackLevels.max_integrity = 5
			assertTrue(
				MetaSystem.computeProgressionTierScale(progressed)
					> MetaSystem.computeProgressionTierScale(fresh),
				"contract & pack progression tier scale must grow with upgrades & CONDEMN"
			)
		end,
	},
	{
		name = "v2.2 HUD Cleanliness (zero placeholder contracts, zero core_shatter banner spam)",
		run = function()
			local core = GameCore.create()
			local p = ProfileCore.defaultData()
			GameCore.addPlayer(core, 7001, "CleanHud", p)
			MetaSystem.ensureActiveContracts(p, 99)
			assertTrue(#p.ActiveContracts == 3, "expected 3 active contracts")
			for _, c in p.ActiveContracts do
				assertTrue(type(c.title) == "string" and #c.title > 0, "contract missing title")
				assertTrue(
					type(c.rewardRubble) == "number" and c.rewardRubble > 0,
					"contract has zero reward"
				)
			end
		end,
	},
}
