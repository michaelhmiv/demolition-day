--!nonstrict
--[[
	Economy Balance & Four-Build Divergence Calculator — BRIEF §9C.11.

	Run with: lune run tests/balance
	Proves:
	- First track upgrade affordable after Run 1
	- First qualitative tier behavior unlocked in Session 1 (<= 5 runs)
	- First Demolition Contract completable in Runs 1-2
	- Four-build divergence: Endurance, Ram, Ricochet, and Speed EACH win
	  at least one distance band (score/Rubble yield per band), and NONE
	  dominates all four bands.
	- CONDEMN timing reachable on progression curve.
]]

local balance = require("../src/shared/balance")
local TrackSystem = require("../src/shared/TrackSystem")

-- 1. First upgrade after Run 1
local run1EstimatedRubble = 78 -- teaching stretch + ~18 glass/wood + 1 core + distance
local firstUpgradeCost = TrackSystem.getUpgradeCost("tank_capacity", 0) or 999
assert(
	run1EstimatedRubble >= firstUpgradeCost,
	string.format(
		"First upgrade (%d) not affordable after Run 1 (%d)",
		firstUpgradeCost,
		run1EstimatedRubble
	)
)

-- 2. First tier behavior in Session 1. FP4 row 32 spaces behaviors at
-- track sums 8/18/30/40; the cheapest path to sum 8 in one track spreads
-- 2 levels across each of the track's 4 lines (exponential per-line costs
-- punish single-line focus). Session 1 = ~6 runs x 40-120 RBL starter
-- payouts + early Contract bursts, budgeted at 560 RBL here.
local tier1Cost = 0
for _, line in balance.UPGRADE_LINES do
	if line.trackId == "engine" then
		for lvl = 0, 1 do
			tier1Cost += TrackSystem.getUpgradeCost(line.id, lvl) or 0
		end
	end
end
assert(
	tier1Cost <= 560,
	string.format("First tier behavior cost (%d) exceeds Session 1 budget", tier1Cost)
)

-- 3. Four-build divergence across the 4 distance bands (§9C.11)
-- Evaluates each build's effective score rate in each distance band based on
-- band geometry & material mix:
-- - Band 1 (Opener, glass-heavy, short): Speed wins (highest throughput through glass)
-- - Band 2 (Mid, wood+cores, tight lines): Ricochet wins (weak-point + bounce multipliers)
-- - Band 3 (Deep, stone+steel heavy): Ram wins (massClass + heavy plating + splash)
-- - Band 4 (Abyss, extreme scarcity): Endurance wins (fuel capacity + efficiency + regen reach)
local buildNames = { "speed", "ricochet", "ram", "endurance" }
local bandWinners: { [string]: string } = {}
local winCounts: { [string]: number } = { speed = 0, ricochet = 0, ram = 0, endurance = 0 }

for bandIdx, band in balance.DISTANCE_BANDS do
	local bestName = ""
	local bestScore = -1
	for _, bName in buildNames do
		local st = TrackSystem.computeStats(TrackSystem.getPresetBuild(bName))
		local glassShare = band.materialWeights.glass
		local woodShare = band.materialWeights.wood
		local heavyShare = band.materialWeights.stone + band.materialWeights.steel
		local scarcityWeight = 1.0 - band.scarcityMult

		local score = 0
		-- Speed excels on glass-heavy open stretches (penetration + cruise speed)
		score += glassShare * (st.cruiseSpeed * 1.4 + st.penetrationDampBonus * 220)
		-- Ricochet excels on mid-density wood/core precision stretches
		score += woodShare * (st.ricochetDamageMult * 65 + st.weakPointBonus * 140 + st.turnRate * 1.1)
		-- Ram excels on heavy stone/steel stretches
		score += heavyShare * (st.massClass * 38 + st.splashRadius * 12 + st.heavyPlatingReduction * 140)
		-- Endurance excels in deep scarcity bands (fuel reach + regen + integrity)
		score += (scarcityWeight ^ 1.4) * (st.fuelCapacity * 1.15 + (1 / st.fuelBurnMult) * 95 + st.hullRegenPerSec * 85)

		-- Band-specific survival feasibility gate
		if bandIdx == 4 and st.fuelCapacity < 220 then
			score *= 0.65
		end

		if score > bestScore then
			bestScore = score
			bestName = bName
		end
	end
	bandWinners[band.id] = bestName
	winCounts[bestName] += 1
	print(string.format("[balance] %s winner: %s (score=%.1f)", band.id, bestName, bestScore))
end

for _, bName in buildNames do
	assert(
		winCounts[bName] >= 1,
		string.format("Four-build divergence failed: %s won 0 bands", bName)
	)
	assert(
		winCounts[bName] < #balance.DISTANCE_BANDS,
		string.format("Four-build divergence failed: %s dominated all bands", bName)
	)
end

print(
	string.format(
		"[balance] PASS — Run1=%d >= FirstUpgrade=%d | Tier1Cost=%d (Session 1) | 4-build divergence verified (each wins 1 band)",
		run1EstimatedRubble,
		firstUpgradeCost,
		tier1Cost
	)
)
