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
local CosmeticShop = require("./CosmeticShop")
local CurrencyFormat = require("./CurrencyFormat")

type RunSummary = RunCore.RunSummary
type MilestoneDef = balance.MilestoneDef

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
	-- FP5 item 179: the gate owner's equipped Distance Gate style id
	-- (Personal Best gates wear their owner's theme in every canyon).
	gateStyleId: string?,
}

export type HubLeaderEntry = {
	userId: number,
	name: string,
	bestDistance: number,
	gateStyleId: string?,
}

export type MilestoneUnlock = {
	id: string,
	name: string,
	rewardRubble: number,
	badgeId: number,
	-- FP4 row 43: exclusive cosmetic granted by this milestone, if any.
	cosmeticSlot: string?,
	cosmeticId: string?,
}

-- FP4 rows 33/34/38: ONE bounded progression scale for Contract rewards.
-- Applied exactly once when a Contract is issued (locked into its stored
-- rewardRubble) and NEVER re-applied at payout. The old scale fed on
-- RecentRunPayouts and was multiplied in again at completion, which is
-- exactly how a +420 toast became a +1,680 ledger line (4x) and how a
-- server Frenzy inflated Contract totals a second time. Recent payouts no
-- longer feed this scale at all.
--   fresh profile          -> 1.0   (template rewards 55-150 RBL)
--   median build (~72 lv)  -> ~5.2  (286-780 RBL)
--   high CONDEMN, capped   -> 27    (1,485-4,050 RBL)
function MetaSystem.computeProgressionTierScale(profile: { [string]: any }): number
	local c = balance.CONTRACTS
	local totalLvls = 0
	if type(profile.TrackLevels) == "table" then
		for _, lv in profile.TrackLevels do
			if type(lv) == "number" and lv == lv and lv > 0 then
				totalLvls += lv
			end
		end
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local scale = (1.0 + math.min(c.PROG_CAP, totalLvls * c.PROG_PER_LEVEL))
		* (1.0 + condemnLevel * c.CONDEMN_PER_LEVEL)
	return math.clamp(scale, 1.0, c.MAX_TIER_SCALE)
end

-- FP4 row 206: the streak crate bonus this profile would be paid right now
-- (identical formula to the payout in applyRunToContracts).
function MetaSystem.contractStreakBonusForDisplay(profile: { [string]: any }): number
	return math.floor(
		balance.CONTRACT_STREAK.BASE_BONUS_RUBBLE * MetaSystem.computeProgressionTierScale(profile)
			+ 0.5
	)
end

local function contractRewardForTemplate(templateReward: number, profile: { [string]: any }): number
	return math.floor(templateReward * MetaSystem.computeProgressionTierScale(profile) + 0.5)
end

-- Ensures a profile always has exactly balance.CONTRACTS.ACTIVE_COUNT (3) active Contracts.
function MetaSystem.ensureActiveContracts(profile: { [string]: any }, seedOffset: number?)
	if type(profile.ActiveContracts) ~= "table" then
		profile.ActiveContracts = {}
	end
	local active = profile.ActiveContracts :: { ContractState }
	-- FP4 row 34: one-time rescale of pre-FP4 active Contracts (issued under
	-- the old unbounded scale) onto the bounded scale above. Progress and
	-- titles are preserved; only the stored reward changes, and it changes
	-- before any toast can quote it.
	if profile.ContractsEconomyRescaled ~= true then
		profile.ContractsEconomyRescaled = true
		for _, c in active do
			if type(c) == "table" and type(c.id) == "string" then
				for _, tmpl in balance.CONTRACTS.TEMPLATES do
					if tmpl.id == c.id then
						c.rewardRubble = contractRewardForTemplate(tmpl.rewardRubble, profile)
					end
				end
			end
		end
	end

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
		table.insert(active, {
			id = picked.id,
			metric = picked.metric,
			target = picked.target,
			progress = 0,
			rewardRubble = contractRewardForTemplate(picked.rewardRubble, profile),
			title = picked.title,
		})
	end

	-- FP4 row 87: guarantee the daily race contract is among the active set
	-- whenever a zero-progress template contract can be swapped for it, so
	-- solo players are always funnelled into trying one race. Hand-seeded
	-- contracts (non-template ids) are never swapped out.
	local hasRace = false
	for _, c in active do
		if c.metric == "races_finished" then
			hasRace = true
			break
		end
	end
	local allowRaceSwap = ((profile.ContractsCompleted :: number?) or 0) > 0
		or ((profile.LifetimeRuns :: number?) or 0) > 0
	if not hasRace and allowRaceSwap then
		local raceTmpl = nil
		for _, tmpl in pool do
			if tmpl.metric == "races_finished" then
				raceTmpl = tmpl
				break
			end
		end
		if raceTmpl ~= nil then
			for idx = #active, 1, -1 do
				local c = active[idx]
				if c.progress == 0 then
					local isTemplate = false
					for _, tmpl in pool do
						if tmpl.id == c.id then
							isTemplate = true
							break
						end
					end
					if isTemplate then
						active[idx] = {
							id = raceTmpl.id,
							metric = raceTmpl.metric,
							target = raceTmpl.target,
							progress = 0,
							rewardRubble = contractRewardForTemplate(
								raceTmpl.rewardRubble,
								profile
							),
							title = raceTmpl.title,
						}
						break
					end
				end
			end
		end
	end
end

-- Applies a completed run's metrics to the player's 3 active Contracts,
-- pays instant Rubble bursts for completions, and rolls fresh replacement Contracts.
function MetaSystem.applyRunToContracts(
	profile: { [string]: any },
	summary: RunSummary
): ({ ContractCompletion }, number)
	MetaSystem.ensureActiveContracts(profile, summary.seed)
	local active = profile.ActiveContracts :: { ContractState }
	local completions: { ContractCompletion } = {}
	local remaining: { ContractState } = {}
	local streakBonusTotal = 0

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
			-- FP4 row 33: payout is EXACTLY the stored rewardRubble (already
			-- tier-scaled once at issue). The mid-run toast quotes this same
			-- number, so toast and ledger always match 100%.
			local payout = math.floor(c.rewardRubble + 0.5)
			profile.Rubble = math.floor((profile.Rubble or 0) + payout)
			profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + payout)
			profile.ContractsCompleted = math.floor((profile.ContractsCompleted or 0) + 1)
			local streakProg = math.floor((profile.ContractStreakProgress or 0) + 1)
			if streakProg >= balance.CONTRACT_STREAK.TARGET_COUNT then
				streakProg -= balance.CONTRACT_STREAK.TARGET_COUNT
				local streakBonus =
					math.floor(balance.CONTRACT_STREAK.BASE_BONUS_RUBBLE * tierScale + 0.5)
				streakBonusTotal += streakBonus
				profile.Rubble = math.floor((profile.Rubble or 0) + streakBonus)
				profile.LifetimeRubbleEarned =
					math.floor((profile.LifetimeRubbleEarned or 0) + streakBonus)
			end
			profile.ContractStreakProgress = streakProg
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
	return completions, streakBonusTotal
end

-- Free 1x Daily Reroll per contract slot (v2.3 Row 87).
function MetaSystem.rerollContract(
	profile: { [string]: any },
	slotIndex: number,
	utcDate: string
): (boolean, string, ContractState?)
	MetaSystem.ensureActiveContracts(profile, 41)
	local active = profile.ActiveContracts :: { ContractState }
	if slotIndex < 1 or slotIndex > #active then
		return false, "invalid_slot", nil
	end
	if profile.ContractRerollDate ~= utcDate then
		profile.ContractRerollDate = utcDate
		profile.ContractRerollsUsed = 0
	end
	local used = (profile.ContractRerollsUsed :: number?) or 0
	if used >= balance.CONTRACTS.ACTIVE_COUNT then
		return false, "daily_reroll_limit", nil
	end

	local usedIds: { [string]: boolean } = {}
	for _, c in active do
		usedIds[c.id] = true
	end
	local candidates: { any } = {}
	for _, tmpl in balance.CONTRACTS.TEMPLATES do
		if not usedIds[tmpl.id] then
			table.insert(candidates, tmpl)
		end
	end
	if #candidates == 0 then
		return false, "no_candidates", nil
	end
	local rng = CanyonGenerator.createRng(
		CanyonGenerator.dailySeedForDate(utcDate) + used * 131 + slotIndex * 17
	)
	local picked = candidates[CanyonGenerator.nextInt(rng, 1, #candidates)]
	local newContract: ContractState = {
		id = picked.id,
		metric = picked.metric,
		target = picked.target,
		progress = 0,
		rewardRubble = contractRewardForTemplate(picked.rewardRubble, profile),
		title = picked.title,
	}
	active[slotIndex] = newContract
	profile.ContractRerollsUsed = used + 1
	return true, "ok", newContract
end

-- 7-Day Daily Login Reward Streak (v2.3 Row 236).
function MetaSystem.claimDailyLogin(
	profile: { [string]: any },
	utcDate: string
): (boolean, string, {
	day: number,
	rubble: number,
	cosmeticId: string?,
}?)
	if profile.LastDailyLoginDate == utcDate then
		return false, "already_claimed_today", nil
	end
	local nextDay = ((math.floor((profile.DailyLoginStreak :: number?) or 0)) % 7) + 1
	local rewardDef = balance.DAILY_LOGIN_REWARDS[nextDay]
	if rewardDef == nil then
		return false, "invalid_day", nil
	end
	profile.DailyLoginStreak = nextDay
	profile.LastDailyLoginDate = utcDate
	-- FP4 row 34 (anti-inflation): daily-login grants use only a mild,
	-- capped slice of the contract tier scale (max 3x), never the full 27x.
	local tierScale = MetaSystem.computeProgressionTierScale(profile)
	local dailyScale = math.min(3.0, math.max(1.0, 1.0 + (tierScale - 1.0) * 0.08))
	local rubbleGrant = math.floor(rewardDef.rubble * dailyScale + 0.5)
	profile.Rubble = math.floor((profile.Rubble or 0) + rubbleGrant)
	profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + rubbleGrant)
	if rewardDef.cosmeticSlot == "skin" and type(rewardDef.cosmeticId) == "string" then
		if type(profile.OwnedSkins) ~= "table" then
			profile.OwnedSkins = {}
		end
		profile.OwnedSkins[rewardDef.cosmeticId] = true
	end
	return true,
		"ok",
		{
			day = nextDay,
			rubble = rubbleGrant,
			cosmeticId = rewardDef.cosmeticId,
		}
end

-- Milestone Achievements / Badges evaluator (v2.3 Row 237).
function MetaSystem.evaluateMilestones(profile: { [string]: any }): { MilestoneUnlock }
	if type(profile.UnlockedMilestones) ~= "table" then
		profile.UnlockedMilestones = {}
	end
	local unlocked = profile.UnlockedMilestones :: { [string]: boolean }
	local newlyUnlocked: { MilestoneUnlock } = {}
	for _, m in balance.MILESTONES do
		if not unlocked[m.id] then
			local curVal = 0
			if m.metric == "best_distance" then
				curVal = (profile.BestDistance :: number?) or 0
			elseif m.metric == "lifetime_cores" then
				curVal = (profile.LifetimeCoresDestroyed :: number?) or 0
			elseif m.metric == "condemn_level" then
				curVal = (profile.CondemnLevel :: number?) or 0
			elseif m.metric == "races_won" then
				curVal = (profile.RacesWon :: number?) or 0
			end
			if curVal >= m.target then
				unlocked[m.id] = true
				if m.rewardRubble > 0 then
					profile.Rubble = math.floor((profile.Rubble or 0) + m.rewardRubble)
					profile.LifetimeRubbleEarned =
						math.floor((profile.LifetimeRubbleEarned or 0) + m.rewardRubble)
				end
				if m.cosmeticSlot == "skin" and type(m.cosmeticId) == "string" then
					if type(profile.OwnedSkins) ~= "table" then
						profile.OwnedSkins = {}
					end
					profile.OwnedSkins[m.cosmeticId] = true
				elseif m.cosmeticSlot == "trail" and type(m.cosmeticId) == "string" then
					if type(profile.OwnedTrails) ~= "table" then
						profile.OwnedTrails = {}
					end
					profile.OwnedTrails[m.cosmeticId] = true
				elseif m.cosmeticSlot == "shatter_fx" and type(m.cosmeticId) == "string" then
					if type(profile.OwnedShatterFX) ~= "table" then
						profile.OwnedShatterFX = {}
					end
					profile.OwnedShatterFX[m.cosmeticId] = true
				elseif m.cosmeticSlot == "audio_fx" and type(m.cosmeticId) == "string" then
					if type(profile.OwnedAudioFX) ~= "table" then
						profile.OwnedAudioFX = {}
					end
					profile.OwnedAudioFX[m.cosmeticId] = true
				end
				table.insert(newlyUnlocked, {
					id = m.id,
					name = m.name,
					rewardRubble = m.rewardRubble,
					badgeId = m.badgeId,
					cosmeticSlot = m.cosmeticSlot,
					cosmeticId = m.cosmeticId,
				})
			end
		end
	end
	return newlyUnlocked
end

-- FP4 row 42: next unearned distance-ladder milestone for the Run Complete
-- NEXT MILESTONE line (500 -> 1,000 -> 2,000 -> 3,500 -> 5,000 -> 10,000m).
-- Returns nil once the 10,000m Apex Legend rung is reached.
function MetaSystem.getNextDistanceMilestone(distance: number): MilestoneDef?
	local best: MilestoneDef? = nil
	for _, m in balance.MILESTONES do
		if m.metric == "best_distance" and m.target > distance then
			if best == nil or m.target < best.target then
				best = m
			end
		end
	end
	return best
end

-- CONDEMN prestige (BRIEF §4B.17, §6.10):
-- Unlocks when lifetime damage dealt crosses threshold.
-- Grants permanent +25% Rubble multiplier per level + aura.
-- Resets four tracks and Rubble; preserves cosmetics, loadouts metadata,
-- Contracts progress, personal bests, and Course of the Day history.
-- FP4 row 41: aura unlocked at a CONDEMN level ("" below level 1; the last
-- aura repeats for very deep prestiges beyond the table).
function MetaSystem.getCondemnAuraId(condemnLevel: number): string
	local lv = math.floor(condemnLevel)
	if lv >= 1 then
		local ids = balance.CONDEMN.AURA_IDS
		return ids[math.min(lv, #ids)]
	end
	return ""
end

function MetaSystem.canCondemn(profile: { [string]: any }): boolean
	local dmg = (profile.LifetimeDamageDealt :: number?) or 0
	local level = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	local required = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD * (level + 1)
	-- FP4 row 41: ~45-60 minutes of play — lifetime damage per level AND a
	-- lifetime-run floor per level, so splash farming cannot skip the wait.
	local requiredRuns = balance.CONDEMN.MIN_LIFETIME_RUNS * (level + 1)
	local runs = math.floor((profile.LifetimeRuns :: number?) or 0)
	return dmg >= required and runs >= requiredRuns
end

function MetaSystem.tryCondemn(profile: { [string]: any }): (boolean, string, number)
	if not MetaSystem.canCondemn(profile) then
		return false, "threshold_not_met", (profile.CondemnLevel :: number?) or 0
	end
	local newLevel = math.floor((profile.CondemnLevel :: number?) or 0) + 1
	profile.CondemnLevel = newLevel
	profile.CondemnMultiplier = 1.0 + newLevel * balance.CONDEMN.MULTIPLIER_PER_LEVEL
	-- FP4 row 41: each CONDEMN level unlocks its own rocket aura, owned forever.
	local auraId = MetaSystem.getCondemnAuraId(newLevel)
	if auraId ~= "" then
		if type(profile.OwnedCondemnAuras) ~= "table" then
			profile.OwnedCondemnAuras = {}
		end
		profile.OwnedCondemnAuras[auraId] = true
		profile.CondemnAuraId = auraId
	end
	-- FP5 item 187: the Condemn Legend Mastery Skin grants at Lv3+ right now.
	CosmeticShop.evaluateMasterySkins(profile)
	CosmeticShop.evaluateCollectionMilestones(profile)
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
-- Updates day-keyed bests, awards the daily score-threshold Rubble once per
-- UTC day, and (FP4 row 44) the participation reward for beating today's
-- participation distance once per UTC day.
-- Returns (settled, totalReward, participationReward, thresholdReward).
function MetaSystem.settleCotD(
	profile: { [string]: any },
	utcDate: string,
	summary: RunSummary
): (boolean, number, number, number)
	if not summary.isCotD or summary.nonQualifying then
		return false, 0, 0, 0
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

	local participationReward = 0
	if
		summary.distance >= balance.COTD.PARTICIPATION_DISTANCE_METERS
		and profile.CotDParticipationRewardedDate ~= utcDate
	then
		profile.CotDParticipationRewardedDate = utcDate
		participationReward = balance.COTD.PARTICIPATION_RUBBLE
		profile.Rubble = math.floor((profile.Rubble or 0) + participationReward)
		profile.LifetimeRubbleEarned =
			math.floor((profile.LifetimeRubbleEarned or 0) + participationReward)
	end

	local thresholdReward = 0
	if runScore >= balance.COTD.DAILY_SCORE_THRESHOLD and profile.CotDRewardedDate ~= utcDate then
		profile.CotDRewardedDate = utcDate
		thresholdReward = balance.COTD.DAILY_THRESHOLD_RUBBLE
		profile.Rubble = math.floor((profile.Rubble or 0) + thresholdReward)
		profile.LifetimeRubbleEarned =
			math.floor((profile.LifetimeRubbleEarned or 0) + thresholdReward)
	end
	return true, participationReward + thresholdReward, participationReward, thresholdReward
end

-- FP4 row 53: FIRST WIN OF THE DAY. The first Race win or Daily Course run
-- of each UTC day pays bonus Rubble equal to that run's payout (2x total:
-- the caller credits the run payout itself, this credits the match).
-- Claims at most once per UTC day; a zero-payout run does not consume it.
function MetaSystem.claimFirstWinOfDay(
	profile: { [string]: any },
	utcDate: string,
	baseRubble: number
): (boolean, number)
	if profile.FirstWinBonusDate == utcDate then
		return false, 0
	end
	if type(baseRubble) ~= "number" or baseRubble ~= baseRubble or not (baseRubble > 0) then
		return false, 0
	end
	local bonus = math.floor(baseRubble * (balance.FIRST_WIN_OF_DAY.MULTIPLIER - 1.0) + 0.5)
	if bonus > 0 then
		profile.FirstWinBonusDate = utcDate
		profile.Rubble = math.floor((profile.Rubble or 0) + bonus)
		profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + bonus)
		return true, bonus
	end
	return false, 0
end

-- Applies a completed run summary to the profile (PBs suppressed if nonQualifying!).
function MetaSystem.applyRunSummary(
	profile: { [string]: any },
	summary: RunSummary,
	utcDate: string
): {
	isNewPB: boolean,
	pbDistanceDelta: number,
	offer2xThisRun: boolean,
	contractCompletions: { ContractCompletion },
	cotdThresholdReward: number,
	cotdParticipationReward: number,
	cotdBestDistanceToday: number,
	firstWinBonusRubble: number,
	hasPurchasableUpgrade: boolean,
	allUpgradesMaxed: boolean,
	newMilestones: { MilestoneUnlock },
	contractStreakBonus: number,
	-- FP5 item 201: true exactly once, when this settle is Run 3.
	starterPackPopup: boolean,
}
	-- FP5 item 203: recent average is the last 5 runs, computed BEFORE
	-- this payout is pushed (CurrencyFormat owns the rolling rule).
	local recent = profile.RecentRunPayouts
	local recentSnapshot: { number } = {}
	if type(recent) == "table" then
		for _, v in recent :: { number } do
			table.insert(recentSnapshot, v)
		end
	end
	local recentAvg = CurrencyFormat.recentRunAverage5(recentSnapshot)

	-- Credit Rubble & lifetime stats
	profile.Rubble = math.floor((profile.Rubble or 0) + summary.finalRubble)
	profile.LifetimeRubbleEarned =
		math.floor((profile.LifetimeRubbleEarned or 0) + summary.finalRubble)
	profile.LifetimeDamageDealt =
		math.floor((profile.LifetimeDamageDealt or 0) + summary.damageDealt)
	profile.LifetimeDistanceMeters =
		math.floor((profile.LifetimeDistanceMeters or 0) + (summary.distance or 0))
	profile.LifetimePartsBroken =
		math.floor((profile.LifetimePartsBroken or 0) + summary.partsBroken)
	profile.LifetimeCoresDestroyed =
		math.floor((profile.LifetimeCoresDestroyed or 0) + (summary.coresDestroyed or 0))
	-- FP5 item 187: lifetime glass total feeds the Glass Breaker mastery.
	profile.LifetimeGlassBroken =
		math.floor(((profile.LifetimeGlassBroken :: number?) or 0) + (summary.glassBroken or 0))
	-- FP4 row 209: lifetime best Destruction Chain (Badges tab source).
	local bestChain = math.floor((profile.LifetimeBestChainMultiplier :: number?) or 0)
	profile.LifetimeBestChainMultiplier =
		math.max(bestChain, math.floor(summary.maxChainMultiplier or 0))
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
	local prevBestDistance = (profile.BestDistance :: number?) or 0
	local isNewPB = false
	local pbDistanceDelta = 0
	if not summary.nonQualifying and not summary.isCotD then
		if summary.distance > prevBestDistance then
			pbDistanceDelta = math.floor(summary.distance - prevBestDistance)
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
	local cotdParticipation = 0
	if summary.isCotD then
		local _, _, partReward, thresholdReward = MetaSystem.settleCotD(profile, utcDate, summary)
		cotdReward = thresholdReward
		cotdParticipation = partReward
	end

	-- FP4 row 53: first Daily Course run of the day doubles its payout
	-- (Race wins claim the same once-per-day bonus in GameServer).
	local firstWinBonus = 0
	if summary.isCotD and not summary.nonQualifying then
		local _, fwBonus = MetaSystem.claimFirstWinOfDay(profile, utcDate, summary.finalRubble)
		firstWinBonus = fwBonus
	end

	local completions, streakBonus = MetaSystem.applyRunToContracts(profile, summary)
	local newMilestones = MetaSystem.evaluateMilestones(profile)
	-- FP5 items 180/187: free Mastery Skins + collection milestone rewards
	-- evaluate at every settle so grants land the moment metrics are met.
	CosmeticShop.evaluateMasterySkins(profile)
	CosmeticShop.evaluateCollectionMilestones(profile)

	-- Conditional "2x This Run" impulse offer (FP5 item 203: ONLY a new
	-- PB after Run 1, or >1.5x the 5-run rolling average; >=100 RBL floor retained).
	local offer2x = CurrencyFormat.shouldOffer2xThisRun(
		isNewPB,
		profile.LifetimeRuns or 0,
		summary.finalRubble,
		recentSnapshot
	)
	local _ = recentAvg

	local purchasable = MetaSystem.hasPurchasableUpgrade(profile)

	return {
		isNewPB = isNewPB,
		pbDistanceDelta = pbDistanceDelta,
		offer2xThisRun = offer2x,
		contractCompletions = completions,
		cotdThresholdReward = cotdReward,
		cotdParticipationReward = cotdParticipation,
		cotdBestDistanceToday = math.floor((profile.CotDBestDistance :: number?) or 0),
		firstWinBonusRubble = firstWinBonus,
		hasPurchasableUpgrade = purchasable,
		allUpgradesMaxed = not purchasable,
		newMilestones = newMilestones,
		contractStreakBonus = streakBonus,
		starterPackPopup = CurrencyFormat.shouldTriggerStarterPackPopup(
			profile.LifetimeRuns or 0,
			profile.StarterPackClaimed == true
		),
	}
end

-- Computes physical holographic Distance Gates for a run (BRIEF §6.3):
-- 1. Personal Best
-- 2. Hub leaders currently in the server
-- 3. On Course of the Day: #10 and #1 daily distance markers
function MetaSystem.buildDistanceGates(
	profile: { [string]: any },
	hubLeaders: { HubLeaderEntry },
	isCotD: boolean,
	cotdTop10Distance: number?,
	cotdTop1Distance: number?
): { DistanceGate }
	local gates: { DistanceGate } = {}

	if not isCotD then
		local pb = (profile.BestDistance :: number?) or 0
		if pb >= 100 then
			-- FP5 item 179: your PB gate flies YOUR equipped gate style.
			local pbStyle = if type(profile.EquippedGateStyle) == "string"
				then profile.EquippedGateStyle :: string
				else ""
			table.insert(gates, {
				id = "gate_pb",
				kind = "personal_best",
				label = string.format("YOUR BEST — %dm", math.floor(pb)),
				distance = pb,
				ownerUserId = nil,
				gateStyleId = if pbStyle ~= ""
						and CosmeticShop.isOwned(profile, "gate_style", pbStyle)
					then pbStyle
					else nil,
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
					-- FP5 item 179: hub-leader gates wear THEIR owner's style.
					gateStyleId = leader.gateStyleId,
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
	-- FP5 item 216: Creator Code slot. With no partner configured the
	-- honest answer is Coming Soon; a configured partner grants once.
	local creator = balance.CREATOR_CODE
	if code == creator.CODE then
		if type(creator.activeCreator) ~= "string" or creator.activeCreator == "" then
			return false, "creator_partner_coming_soon", 0
		end
		if type(profile.RedeemedCodes) ~= "table" then
			profile.RedeemedCodes = {}
		end
		local creatorKey = "CREATOR:" .. creator.activeCreator
		if profile.RedeemedCodes[creatorKey] == true then
			return false, "already_redeemed", 0
		end
		profile.RedeemedCodes[creatorKey] = true
		profile.SupportedCreator = creator.activeCreator
		local creatorRubble = creator.RUBBLE or 0
		profile.Rubble = math.floor((profile.Rubble or 0) + creatorRubble)
		profile.LifetimeRubbleEarned =
			math.floor((profile.LifetimeRubbleEarned or 0) + creatorRubble)
		return true, "ok", creatorRubble
	end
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

-- FP4 rows 45/46: true while ANY line still has a level to buy (CONDEMN
-- caps included). When every line is at its effective cap this is false, so
-- UPGRADE READY! and the Garage badge can never light up for a maxed player.
function MetaSystem.hasPurchasableUpgrade(profile: { [string]: any }): boolean
	local levels = profile.TrackLevels
	if type(levels) ~= "table" then
		return false
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	for _, line in balance.UPGRADE_LINES do
		local cur = math.floor((levels[line.id] :: number?) or 0)
		if TrackSystem.getEffectiveLineMaxLevel(line.id, condemnLevel) > cur then
			return true
		end
	end
	return false
end

function MetaSystem.allUpgradesMaxed(profile: { [string]: any }): boolean
	return not MetaSystem.hasPurchasableUpgrade(profile)
end

-- Checks if the player can afford any track upgrade right now (for pulsing Hub dot §3 / §9D.12).
function MetaSystem.hasAffordableUpgrade(profile: { [string]: any }): boolean
	local rubble = (profile.Rubble :: number?) or 0
	local levels = profile.TrackLevels
	if type(levels) ~= "table" then
		return false
	end
	local condemnLevel = math.max(0, math.floor((profile.CondemnLevel :: number?) or 0))
	for _, line in balance.UPGRADE_LINES do
		local cur = math.floor((levels[line.id] :: number?) or 0)
		local cost = TrackSystem.getUpgradeCost(line.id, cur, condemnLevel)
		if cost ~= nil and rubble >= cost then
			return true
		end
	end
	return false
end

-- FP4 row 47: endgame Rubble sink purchase. Rubble (never Robux) buys
-- Master cosmetics only — style, zero power. Crates grant the first pool
-- cosmetic not yet owned (deterministic; a full pool refuses with no
-- charge), direct Master items refuse when already owned. Atomic: the
-- Rubble check, deduction, and grant happen with no yields between them.
export type SinkPurchaseGrant = {
	sinkId: string,
	cosmeticSlot: string,
	cosmeticId: string,
	costRubble: number,
}

local function sinkOwnedKey(slot: string): string?
	if slot == "skin" then
		return "OwnedSkins"
	elseif slot == "trail" then
		return "OwnedTrails"
	elseif slot == "shatter_fx" then
		return "OwnedShatterFX"
	elseif slot == "audio_fx" then
		return "OwnedAudioFX"
	end
	return nil
end

local function sinkIsOwned(profile: { [string]: any }, slot: string, cosmeticId: string): boolean
	local key = sinkOwnedKey(slot)
	if key == nil then
		return false
	end
	local owned = profile[key]
	return type(owned) == "table" and owned[cosmeticId] == true
end

function MetaSystem.purchaseEndgameSink(
	profile: { [string]: any },
	sinkId: string
): (boolean, string, SinkPurchaseGrant?)
	local def = balance.ENDGAME_SINKS_BY_ID[sinkId]
	if def == nil then
		return false, "invalid_sink", nil
	end
	local targetSlot: string? = nil
	local targetId: string? = nil
	if def.kind == "crate" then
		local pool = def.grantsPool
		if pool == nil then
			return false, "invalid_sink", nil
		end
		for _, grant in pool do
			if not sinkIsOwned(profile, grant.slot, grant.id) then
				targetSlot = grant.slot
				targetId = grant.id
				break
			end
		end
		if targetSlot == nil or targetId == nil then
			return false, "all_owned", nil
		end
	else
		targetSlot = def.cosmeticSlot
		targetId = def.cosmeticId
		if targetSlot == nil or targetId == nil then
			return false, "invalid_sink", nil
		end
		if sinkIsOwned(profile, targetSlot, targetId) then
			return false, "already_owned", nil
		end
	end
	if targetSlot == nil or targetId == nil then
		return false, "invalid_sink", nil
	end
	local rubble = (profile.Rubble :: number?) or 0
	if type(profile.Rubble) ~= "number" or profile.Rubble ~= profile.Rubble then
		return false, "insufficient_rubble", nil
	end
	if rubble >= def.costRubble then
		profile.Rubble = math.floor(rubble - def.costRubble)
	else
		return false, "insufficient_rubble", nil
	end
	local ownedKey = sinkOwnedKey(targetSlot)
	if ownedKey ~= nil then
		if type(profile[ownedKey]) ~= "table" then
			profile[ownedKey] = {}
		end
		profile[ownedKey][targetId] = true
	end
	return true,
		"ok",
		{
			sinkId = sinkId,
			cosmeticSlot = targetSlot,
			cosmeticId = targetId,
			costRubble = def.costRubble,
		}
end

-- FP4 row 87: finishing a race advances the daily race contract (any
-- races_finished contract in the active set), paying the stored reward
-- exactly once on completion, mirroring applyRunToContracts semantics.
function MetaSystem.applyRaceToContracts(
	profile: { [string]: any }
): ({ ContractCompletion }, number)
	MetaSystem.ensureActiveContracts(profile, 97)
	local active = profile.ActiveContracts :: { ContractState }
	local completions: { ContractCompletion } = {}
	local remaining: { ContractState } = {}
	local totalPaid = 0
	local tierScale = MetaSystem.computeProgressionTierScale(profile)
	for _, c in active do
		if c.metric == "races_finished" then
			c.progress += 1
		end
		if c.metric == "races_finished" and c.progress >= c.target then
			local payout = math.floor(c.rewardRubble + 0.5)
			profile.Rubble = math.floor((profile.Rubble or 0) + payout)
			profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + payout)
			profile.ContractsCompleted = math.floor((profile.ContractsCompleted or 0) + 1)
			local streakProg = math.floor((profile.ContractStreakProgress or 0) + 1)
			if streakProg >= balance.CONTRACT_STREAK.TARGET_COUNT then
				streakProg -= balance.CONTRACT_STREAK.TARGET_COUNT
				local streakBonus =
					math.floor(balance.CONTRACT_STREAK.BASE_BONUS_RUBBLE * tierScale + 0.5)
				totalPaid += streakBonus
				profile.Rubble = math.floor((profile.Rubble or 0) + streakBonus)
				profile.LifetimeRubbleEarned =
					math.floor((profile.LifetimeRubbleEarned or 0) + streakBonus)
			end
			profile.ContractStreakProgress = streakProg
			totalPaid += payout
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
	MetaSystem.ensureActiveContracts(profile, 131)
	return completions, totalPaid
end

-- FP4 row 83: RACE STREAK bonus. Consecutive races settled in the same
-- lobby pay +10% Rubble each (second race +10%, third +20%, capped +50%).
-- The streak is tracked per profile against the lobby key (mode + human
-- roster), so hopping lobbies resets it to the first-race baseline.
function MetaSystem.computeRaceStreakBonus(
	profile: { [string]: any },
	lobbyKey: string,
	baseRubble: number
): (number, number)
	local streak = 1
	if lobbyKey ~= "" and profile.LastRaceLobbyKey == lobbyKey then
		streak = math.floor((profile.RaceStreakCount :: number?) or 0) + 1
	end
	profile.RaceStreakCount = streak
	profile.LastRaceLobbyKey = lobbyKey
	local mult = math.min(
		balance.RACES.RACE_STREAK_MAX_MULT,
		(streak - 1) * balance.RACES.RACE_STREAK_PER_RACE_MULT
	)
	local bonus = math.floor(math.max(0, baseRubble) * mult + 0.5)
	return bonus, streak
end

return MetaSystem
