--!strict
--[[
	MetaSystem — Demolition Contracts, CONDEMN prestige, Course of the Day,
	holographic Distance Gates, Redeem Codes, and dynamic Rubble pack scaling
	for Demolition Day v2.1 (BRIEF §6.3, §6.10, §8).
]]

local balance = require("./balance")
local CanyonGenerator = require("./CanyonGenerator")
local RunCore = require("./RunCore")
local TrackSystem = require("./TrackSystem")

type RunSummary = RunCore.RunSummary

local MetaSystem = {}

export type ContractState = {
	id: string,
	metric: string,
	target: number,
	progress: number,
	rewardRubble: number,
	title: string,
}

export type ContractCompletion = {
	contractId: string,
	title: string,
	rewardRubble: number,
}

export type DistanceGate = {
	id: string,
	kind: "personal_best" | "hub_leader" | "cotd_top10" | "cotd_top1",
	label: string,
	distance: number,
	ownerUserId: number?,
}

-- Computes dynamic progression + CONDEMN tier scale so Contracts & Rubble Packs never go stale (Row 51)
function MetaSystem.computeProgressionTierScale(profile: { [string]: any }): number
	local condemnMult = math.max(1.0, (profile.CondemnMultiplier :: number?) or 1.0)
	local totalLvls = 0
	if type(profile.TrackLevels) == "table" then
		for _, lv in profile.TrackLevels do
			if type(lv) == "number" and lv > 0 then
				totalLvls += lv
			end
		end
	end
	local progMult = 1.0 + math.min(2.5, totalLvls * 0.04)
	return condemnMult * progMult
end

-- Ensures a profile always has exactly balance.CONTRACTS.ACTIVE_COUNT (3) active Contracts.
function MetaSystem.ensureActiveContracts(profile: { [string]: any }, seedOffset: number?)
	if type(profile.ActiveContracts) ~= "table" then
		profile.ActiveContracts = {}
	end
	local active = profile.ActiveContracts :: { ContractState }
	local usedIds: { [string]: boolean } = {}
	for _, c in active do
		if type(c) == "table" and type(c.id) == "string" then
			usedIds[c.id] = true
		end
	end

	local pool = balance.CONTRACTS.TEMPLATES
	local rng = CanyonGenerator.createRng(
		(profile.ContractsCompleted or 0) * 997
			+ (profile.LifetimeRuns or 0) * 31
			+ (seedOffset or 17)
	)

	while #active < balance.CONTRACTS.ACTIVE_COUNT do
		local candidates: { any } = {}
		for _, tmpl in pool do
			if not usedIds[tmpl.id] then
				table.insert(candidates, tmpl)
			end
		end
		if #candidates == 0 then
			candidates = pool
		end
		local idx = CanyonGenerator.nextInt(rng, 1, #candidates)
		local picked = candidates[idx]
		usedIds[picked.id] = true
		local tierScale = MetaSystem.computeProgressionTierScale(profile)
		table.insert(active, {
			id = picked.id,
			metric = picked.metric,
			target = picked.target,
			progress = 0,
			rewardRubble = math.floor(picked.rewardRubble * tierScale + 0.5),
			title = picked.title,
		})
	end
end

-- Applies a completed run's metrics to the player's 3 active Contracts,
-- pays instant Rubble bursts for completions, and rolls fresh replacement Contracts.
function MetaSystem.applyRunToContracts(
	profile: { [string]: any },
	summary: RunSummary
): { ContractCompletion }
	MetaSystem.ensureActiveContracts(profile, summary.seed)
	local active = profile.ActiveContracts :: { ContractState }
	local completions: { ContractCompletion } = {}
	local remaining: { ContractState } = {}

	local tierScale = MetaSystem.computeProgressionTierScale(profile)

	for _, c in active do
		local metric = c.metric
		if metric == "glass_broken" then
			c.progress += summary.glassBroken
		elseif metric == "wood_broken" then
			c.progress += summary.woodBroken
		elseif metric == "max_chain_mult" then
			if summary.maxChainMultiplier >= c.target then
				c.progress = c.target
			end
		elseif metric == "updrafts_used" then
			c.progress += summary.updraftsUsed
		elseif metric == "explosives_detonated" then
			c.progress += summary.explosivesDetonated
		elseif metric == "tankers_destroyed" then
			c.progress += summary.tankersDestroyed
		elseif metric == "cores_destroyed" then
			c.progress += summary.coresDestroyed
		elseif metric == "single_run_distance" then
			if summary.distance >= c.target then
				c.progress = c.target
			end
		end

		if c.progress >= c.target then
			local payout = math.floor(c.rewardRubble * math.max(1.0, tierScale * 0.5 + 0.5) + 0.5)
			profile.Rubble = math.floor((profile.Rubble or 0) + payout)
			profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + payout)
			profile.ContractsCompleted = math.floor((profile.ContractsCompleted or 0) + 1)
			table.insert(completions, {
				contractId = c.id,
				title = c.title,
				rewardRubble = payout,
			})
		else
			table.insert(remaining, c)
		end
	end

	profile.ActiveContracts = remaining
	MetaSystem.ensureActiveContracts(profile, summary.seed + 13)
	return completions
end

-- CONDEMN prestige (BRIEF §4B.17, §6.10):
-- Unlocks when lifetime damage dealt crosses threshold.
-- Grants permanent +25% Rubble multiplier per level + aura.
-- Resets four tracks and Rubble; preserves cosmetics, loadouts metadata,
-- Contracts progress, personal bests, and Course of the Day history.
function MetaSystem.canCondemn(profile: { [string]: any }): boolean
	local dmg = (profile.LifetimeDamageDealt :: number?) or 0
	local level = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local required = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD * (level + 1)
	return dmg >= required
end

function MetaSystem.tryCondemn(profile: { [string]: any }): (boolean, string, number)
	if not MetaSystem.canCondemn(profile) then
		return false, "threshold_not_met", (profile.CondemnLevel :: number?) or 0
	end
	local newLevel = math.floor((profile.CondemnLevel :: number?) or 0) + 1
	profile.CondemnLevel = newLevel
	profile.CondemnMultiplier = 1.0 + newLevel * balance.CONDEMN.MULTIPLIER_PER_LEVEL
	-- Reset Rubble and four tracks
	profile.Rubble = 0
	profile.TrackLevels = TrackSystem.defaultLevels()
	-- Reset active loadout levels while preserving loadout slots & names
	if type(profile.BuildLoadouts) == "table" then
		for _, lo in profile.BuildLoadouts do
			if type(lo) == "table" then
				lo.levels = TrackSystem.defaultLevels()
			end
		end
	end
	return true, "ok", newLevel
end

-- Course of the Day settlement (BRIEF §4A.15, §6.10):
-- Updates day-keyed bests, awards daily threshold Rubble once per UTC day.
function MetaSystem.settleCotD(
	profile: { [string]: any },
	utcDate: string,
	summary: RunSummary
): (boolean, number)
	if not summary.isCotD or summary.nonQualifying then
		return false, 0
	end
	if profile.CotDDate ~= utcDate then
		profile.CotDDate = utcDate
		profile.CotDBestScore = 0
		profile.CotDBestDistance = 0
	end

	local runScore = math.floor(summary.damageDealt + summary.distance * 2 + 0.5)
	if runScore > (profile.CotDBestScore or 0) then
		profile.CotDBestScore = runScore
	end
	if summary.distance > (profile.CotDBestDistance or 0) then
		profile.CotDBestDistance = summary.distance
	end

	local thresholdReward = 0
	if runScore >= balance.COTD.DAILY_SCORE_THRESHOLD and profile.CotDRewardedDate ~= utcDate then
		profile.CotDRewardedDate = utcDate
		thresholdReward = balance.COTD.DAILY_THRESHOLD_RUBBLE
		profile.Rubble = math.floor((profile.Rubble or 0) + thresholdReward)
		profile.LifetimeRubbleEarned =
			math.floor((profile.LifetimeRubbleEarned or 0) + thresholdReward)
	end
	return true, thresholdReward
end

-- Applies a completed run summary to the profile (PBs suppressed if nonQualifying!).
function MetaSystem.applyRunSummary(
	profile: { [string]: any },
	summary: RunSummary,
	utcDate: string
): {
	isNewPB: boolean,
	offer2xThisRun: boolean,
	contractCompletions: { ContractCompletion },
	cotdThresholdReward: number,
}
	-- Compute recent average BEFORE pushing this run's payout
	local recent = profile.RecentRunPayouts
	local recentAvg = 0
	if type(recent) == "table" and #recent > 0 then
		local sum = 0
		for _, v in recent do
			sum += v
		end
		recentAvg = sum / #recent
	end

	-- Credit Rubble & lifetime stats
	profile.Rubble = math.floor((profile.Rubble or 0) + summary.finalRubble)
	profile.LifetimeRubbleEarned =
		math.floor((profile.LifetimeRubbleEarned or 0) + summary.finalRubble)
	profile.LifetimeDamageDealt =
		math.floor((profile.LifetimeDamageDealt or 0) + summary.damageDealt)
	profile.LifetimePartsBroken =
		math.floor((profile.LifetimePartsBroken or 0) + summary.partsBroken)
	profile.LifetimeRuns = math.floor((profile.LifetimeRuns or 0) + 1)
	profile.HasCompletedFirstRun = true

	-- Update RecentRunPayouts (rolling last 10)
	if type(profile.RecentRunPayouts) ~= "table" then
		profile.RecentRunPayouts = {}
	end
	table.insert(profile.RecentRunPayouts, summary.finalRubble)
	while #profile.RecentRunPayouts > 10 do
		table.remove(profile.RecentRunPayouts, 1)
	end

	-- Personal bests strictly gated by nonQualifying (Emergency Refuel guardrail §6.6 / §9B.6)
	local isNewPB = false
	if not summary.nonQualifying and not summary.isCotD then
		if summary.distance > (profile.BestDistance or 0) then
			profile.BestDistance = summary.distance
			isNewPB = true
		end
		local runScore = math.floor(summary.damageDealt + summary.distance * 2 + 0.5)
		if runScore > (profile.BestScore or 0) then
			profile.BestScore = runScore
			isNewPB = true
		end
		if summary.bestSingleStructurePayout > (profile.BestSingleStructurePayout or 0) then
			profile.BestSingleStructurePayout = summary.bestSingleStructurePayout
		end
	end

	local cotdReward = 0
	if summary.isCotD then
		local _, reward = MetaSystem.settleCotD(profile, utcDate, summary)
		cotdReward = reward
	end

	local completions = MetaSystem.applyRunToContracts(profile, summary)

	-- Conditional "2x This Run" impulse offer (BRIEF §8): new PB OR > 1.5x recent avg
	local offer2x = false
	if summary.finalRubble > 0 then
		if
			isNewPB
			or (
				recentAvg > 0
				and summary.finalRubble
					>= recentAvg * balance.IMPULSE_2X_THIS_RUN.RECENT_AVG_THRESHOLD_MULT
			)
		then
			offer2x = true
		end
	end

	return {
		isNewPB = isNewPB,
		offer2xThisRun = offer2x,
		contractCompletions = completions,
		cotdThresholdReward = cotdReward,
	}
end

-- Computes physical holographic Distance Gates for a run (BRIEF §6.3):
-- 1. Personal Best
-- 2. Hub leaders currently in the server
-- 3. On Course of the Day: #10 and #1 daily distance markers
function MetaSystem.buildDistanceGates(
	profile: { [string]: any },
	hubLeaders: { { userId: number, name: string, bestDistance: number } },
	isCotD: boolean,
	cotdTop10Distance: number?,
	cotdTop1Distance: number?
): { DistanceGate }
	local gates: { DistanceGate } = {}

	if not isCotD then
		local pb = (profile.BestDistance :: number?) or 0
		if pb >= 100 then
			table.insert(gates, {
				id = "gate_pb",
				kind = "personal_best",
				label = string.format("YOUR BEST — %dm", math.floor(pb)),
				distance = pb,
				ownerUserId = nil,
			})
		end
		for idx, leader in hubLeaders do
			if leader.bestDistance >= 100 then
				table.insert(gates, {
					id = "gate_hub_" .. tostring(idx),
					kind = "hub_leader",
					label = string.format(
						"%s'S BEST — %dm",
						string.upper(leader.name),
						math.floor(leader.bestDistance)
					),
					distance = leader.bestDistance,
					ownerUserId = leader.userId,
				})
			end
		end
	else
		if cotdTop10Distance ~= nil and cotdTop10Distance >= 100 then
			table.insert(gates, {
				id = "gate_cotd_10",
				kind = "cotd_top10",
				label = string.format("DAILY #10 — %dm", math.floor(cotdTop10Distance)),
				distance = cotdTop10Distance,
				ownerUserId = nil,
			})
		end
		if cotdTop1Distance ~= nil and cotdTop1Distance >= 100 then
			table.insert(gates, {
				id = "gate_cotd_1",
				kind = "cotd_top1",
				label = string.format("DAILY #1 — %dm", math.floor(cotdTop1Distance)),
				distance = cotdTop1Distance,
				ownerUserId = nil,
			})
		end
	end

	table.sort(gates, function(a: DistanceGate, b: DistanceGate): boolean
		return a.distance < b.distance
	end)
	return gates
end

-- Dynamic Scaled Rubble Pack payout (BRIEF §8): scales with average run payout * CONDEMN.
function MetaSystem.computeScaledRubblePack(profile: { [string]: any }, itemId: string): number
	local item = balance.MONETIZATION[itemId]
	if item == nil or item.category ~= "rubble_pack" or item.scaleRunMultiple == nil then
		return 0
	end
	local baseAvg = 65 -- floor so early players still get meaningful value
	local recent = profile.RecentRunPayouts
	if type(recent) == "table" and #recent > 0 then
		local sum = 0
		for _, v in recent do
			sum += v
		end
		baseAvg = math.max(baseAvg, sum / #recent)
	end
	local condemnMult = math.max(1.0, (profile.CondemnMultiplier :: number?) or 1.0)
	return math.floor(baseAvg * item.scaleRunMultiple * condemnMult + 0.5)
end

-- Redeem code processor (idempotent per code).
function MetaSystem.tryRedeemCode(
	profile: { [string]: any },
	rawCode: string
): (boolean, string, number)
	if type(rawCode) ~= "string" then
		return false, "invalid_code", 0
	end
	local stripped = string.gsub(rawCode, "%s+", "")
	local code = string.upper(stripped)
	local def = balance.REDEEM_CODES[code]
	if def == nil then
		return false, "unknown_code", 0
	end
	if type(profile.RedeemedCodes) ~= "table" then
		profile.RedeemedCodes = {}
	end
	if profile.RedeemedCodes[code] == true then
		return false, "already_redeemed", 0
	end
	profile.RedeemedCodes[code] = true
	local rubble = def.rubble or 0
	profile.Rubble = math.floor((profile.Rubble or 0) + rubble)
	profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + rubble)
	if def.cosmeticSlot == "trail" and type(def.cosmeticId) == "string" then
		if type(profile.OwnedTrails) ~= "table" then
			profile.OwnedTrails = {}
		end
		profile.OwnedTrails[def.cosmeticId] = true
	end
	return true, "ok", rubble
end

-- Checks if the player can afford any track upgrade right now (for pulsing Hub dot §3 / §9D.12).
function MetaSystem.hasAffordableUpgrade(profile: { [string]: any }): boolean
	local rubble = (profile.Rubble :: number?) or 0
	local levels = profile.TrackLevels
	if type(levels) ~= "table" then
		return false
	end
	for _, line in balance.UPGRADE_LINES do
		local cur = math.floor((levels[line.id] :: number?) or 0)
		local cost = TrackSystem.getUpgradeCost(line.id, cur)
		if cost ~= nil and rubble >= cost then
			return true
		end
	end
	return false
end

return MetaSystem
