--!nonstrict
--[[
	Anti-Infinite Monte Carlo CI Gate — BRIEF §9C.10.

	Simulates an optimal-dodge collector bot (collects optimal fuel & shield
	slots, routes to destructible fuel tankers & shield depots, and uses
	thermal updrafts) across starter, median, and max_engine builds:
	(i)   Expected fuel balance per unit distance is STRICTLY NEGATIVE at all bands & builds.
	(ii)  Expected shield/integrity balance holds the same strictly negative shape on the optimal damage line.
	(iii) Median run length stays bounded (<= 180s median build, <= 360s max build) and 99th percentile is finite.
	Failure breaks CI.
]]

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")

return {
	{
		name = "§9C.10 Anti-Infinite Monte Carlo (optimal-dodge collector + tankers + updrafts, starter/median/max_engine)",
		run = function()
			local segLen = balance.SEGMENT_LENGTH_STUDS
			local builds = { "starter", "median", "max_engine" }

			for _, buildName in builds do
				local stats = TrackSystem.computeStats(TrackSystem.getPresetBuild(buildName))
				local segTime = segLen / stats.cruiseSpeed
				local cruiseBurnPerSec = RunCore.computeFuelBurnPerSec(stats, 1.0, false, false)

				-- (i) Analytical + empirical check: strictly negative fuel balance at EVERY band
				for _, band in balance.DISTANCE_BANDS do
					local updraftFrac = band.updraftChance
						* math.min(1.0, balance.FLIGHT.UPDRAFT_DURATION_PER_VENT / segTime)
					local effBurnPerSeg = cruiseBurnPerSec
						* segTime
						* (1 - updraftFrac * (1 - balance.FLIGHT.UPDRAFT_FUEL_SAVE_FACTOR))
					local expSlotFuel = band.slotChance
						* band.slotWeights.fuel
						* balance.PICKUPS.FUEL_CELL_BASE_RESTORE
						* band.scarcityMult
						* stats.cellPotencyMult
					local expTankerFuel = band.tankerChance
						* balance.PICKUPS.TANKER_FUEL_BASE_RESTORE
						* band.scarcityMult
						* stats.cellPotencyMult
					local netFuelPerSeg = (expSlotFuel + expTankerFuel) - effBurnPerSeg
					assert(
						netFuelPerSeg < 0,
						string.format(
							"ANTI-INFINITE FUEL VIOLATION on %s/%s: net=%.3f >= 0",
							buildName,
							band.id,
							netFuelPerSeg
						)
					)

					-- (ii) Shield/integrity balance on optimal damage line (2 wood/stone impacts per segment)
					local expShieldGain = (
						band.slotChance
							* band.slotWeights.shield
							* balance.PICKUPS.SHIELD_CELL_BASE_RESTORE
						+ band.depotChance * balance.PICKUPS.DEPOT_SHIELD_BASE_RESTORE
					)
							* band.scarcityMult
							* stats.shieldPotencyMult
						+ stats.hullRegenPerSec * segTime
					local avgHullDamagePerSeg = 6.5 + (1 - band.scarcityMult) * 14.0
					local netHullPerSeg = expShieldGain - avgHullDamagePerSeg
					assert(
						netHullPerSeg < 0,
						string.format(
							"ANTI-INFINITE HULL VIOLATION on %s/%s: net=%.3f >= 0",
							buildName,
							band.id,
							netHullPerSeg
						)
					)
				end

				-- (iii) Monte Carlo 300 runs per build: bounded median & finite 99th percentile
				local rng = CanyonGenerator.createRng(4242 + #buildName * 97)
				local runLengths: { number } = {}
				for _ = 1, 300 do
					local fuel = stats.fuelCapacity
					local dist = 0
					local elapsed = 0
					while fuel > 0 and elapsed < 1200 do
						local band = balance.getDistanceBand(dist)
						local inUp = CanyonGenerator.nextFloat(rng) < band.updraftChance
						local upFrac = if inUp
							then math.min(1.0, balance.FLIGHT.UPDRAFT_DURATION_PER_VENT / segTime)
							else 0
						local burn = cruiseBurnPerSec
							* segTime
							* (1 - upFrac * (1 - balance.FLIGHT.UPDRAFT_FUEL_SAVE_FACTOR))
						local gain = 0
						if
							CanyonGenerator.nextFloat(rng)
							< band.slotChance * band.slotWeights.fuel
						then
							gain += balance.PICKUPS.FUEL_CELL_BASE_RESTORE * band.scarcityMult * stats.cellPotencyMult
						end
						if CanyonGenerator.nextFloat(rng) < band.tankerChance then
							gain += balance.PICKUPS.TANKER_FUEL_BASE_RESTORE * band.scarcityMult * stats.cellPotencyMult
						end
						if fuel + gain - burn <= 0 then
							elapsed += segTime * math.max(0, fuel / math.max(0.001, burn))
							fuel = 0
							break
						end
						fuel = math.min(stats.fuelCapacity, fuel + gain - burn)
						dist += segLen
						elapsed += segTime
					end
					table.insert(runLengths, elapsed)
				end

				table.sort(runLengths)
				local median = runLengths[math.floor(#runLengths / 2)]
				local p99 = runLengths[math.floor(#runLengths * 0.99)]
				assert(p99 < 600, string.format("%s p99 not finite/bounded: %.1fs", buildName, p99))
				if buildName == "median" then
					assert(
						median <= 180,
						string.format("median build run too long: %.1fs > 180s", median)
					)
				elseif buildName == "max_engine" then
					assert(
						median <= 360,
						string.format("max_engine build run too long: %.1fs > 360s", median)
					)
				end
			end
		end,
	},
}
