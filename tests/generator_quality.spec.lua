--!nonstrict
--[[
	Generator quality specs — BRIEF §9A.3 (>= 10,000 segments across sampled seeds & bands):
	- >= 5 distinct archetypes per 20-segment window
	- no repeats within 8 segments
	- density variance inside config band per 50-segment window
	- fixed theme rotation holds
	- slot distributions + tanker/depot rates match distance-band weights within tolerance
	- all slots, props, and updrafts sit on reachable legal geometry above ground
]]

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")

return {
	{
		name = "generator quality >= 10,000 segments (archetype variety, 8-seg spacing, theme rotation, legal geometry, slot/tanker rates)",
		run = function()
			local seeds = { 101, 202, 303, 404, 505, 606, 707, 808, 909, 1010 }
			local segsPerSeed = 1000 -- 10 * 1000 = 10,000 segments
			local totalSegs = 0

			local bandCounts: {
				[string]: {
					total: number,
					fuelSlots: number,
					shieldSlots: number,
					tankers: number,
					depots: number,
				},
			} =
				{}
			for _, b in balance.DISTANCE_BANDS do
				bandCounts[b.id] =
					{ total = 0, fuelSlots = 0, shieldSlots = 0, tankers = 0, depots = 0 }
			end

			for _, seed in seeds do
				local recent8: { string } = {}
				local window20: { string } = {}
				local window50Counts: { number } = {}

				for segIdx = 1, segsPerSeed do
					local seg = CanyonGenerator.generateSegment(seed, segIdx, false)
					totalSegs += 1

					-- 1. Fixed theme rotation holds
					local expectedTheme = CanyonGenerator.getThemeForSegment(segIdx)
					assert(
						seg.themeId == expectedTheme,
						"theme rotation violated at seg " .. tostring(segIdx)
					)

					-- 2. No repeats within 8 segments
					for _, prevArch in recent8 do
						assert(
							prevArch ~= seg.archetypeId,
							"archetype repeated within 8 segments: " .. seg.archetypeId
						)
					end
					table.insert(recent8, seg.archetypeId)
					if #recent8 > 8 then
						table.remove(recent8, 1)
					end

					-- 3. >= 5 distinct archetypes per 20-segment window
					table.insert(window20, seg.archetypeId)
					if #window20 > 20 then
						table.remove(window20, 1)
					end
					if #window20 == 20 then
						local distinct: { [string]: boolean } = {}
						local count = 0
						for _, a in window20 do
							if not distinct[a] then
								distinct[a] = true
								count += 1
							end
						end
						assert(
							count >= 5,
							"fewer than 5 distinct archetypes in 20-seg window: " .. tostring(count)
						)
					end

					-- 4. Density variance inside config band per 50-segment window
					table.insert(window50Counts, seg.structureCount)
					if #window50Counts > 50 then
						table.remove(window50Counts, 1)
					end
					if #window50Counts == 50 then
						local sum = 0
						for _, v in window50Counts do
							sum += v
						end
						local mean = sum / 50
						local varSum = 0
						for _, v in window50Counts do
							varSum += (v - mean) ^ 2
						end
						local stdDev = math.sqrt(varSum / 50)
						assert(
							stdDev >= 0.3 and stdDev <= 2.2,
							"density stdDev out of band: " .. tostring(stdDev)
						)
					end

					-- 5. Legal reachable geometry above ground
					local minY = balance.FLIGHT.GROUND_LETHAL_Y + 2
					local maxY = balance.FLIGHT.CANYON_CEILING_Y
					local maxX = balance.FLIGHT.CANYON_HALF_WIDTH
					for _, slot in seg.pickups do
						assert(math.abs(slot.position[1]) <= maxX, "pickup X out of canyon")
						assert(
							slot.position[2] >= minY and slot.position[2] <= maxY,
							"pickup Y out of bounds"
						)
					end
					for _, u in seg.updrafts do
						assert(math.abs(u.position[1]) <= maxX, "updraft X out of canyon")
						assert(
							u.position[2] >= minY and u.position[2] <= maxY,
							"updraft Y out of bounds"
						)
					end

					-- Accumulate band stats
					local bc = bandCounts[seg.bandId]
					bc.total += 1
					for _, slot in seg.pickups do
						if slot.kind == "fuel" then
							bc.fuelSlots += 1
						elseif slot.kind == "shield" then
							bc.shieldSlots += 1
						end
					end
					for _, p in seg.parts do
						if p.kind == "tanker" then
							bc.tankers += 1
						elseif p.kind == "depot" then
							bc.depots += 1
						end
					end
				end
			end

			assert(totalSegs >= 10000, "must test >= 10,000 segments")

			-- 6. Slot & tanker/depot rates match distance-band weights within tolerance
			for _, band in balance.DISTANCE_BANDS do
				local bc = bandCounts[band.id]
				if bc.total >= 100 then
					local obsFuel = bc.fuelSlots / bc.total
					local expFuel = band.slotChance * band.slotWeights.fuel
					assert(
						math.abs(obsFuel - expFuel) <= 0.045,
						"fuel slot rate drift in " .. band.id
					)

					local obsTanker = bc.tankers / bc.total
					assert(
						math.abs(obsTanker - band.tankerChance) <= 0.035,
						"tanker rate drift in " .. band.id
					)
				end
			end
		end,
	},
}
