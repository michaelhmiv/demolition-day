--!strict
--[[
	ProfileCore — pure persistence logic for Demolition Day v2.1 (schema v3).

	Schema v3 holds all BRIEF v2.1 §6.12 profile fields:
	- Rubble balance
	- TrackLevels (4 tracks, ~18 lines)
	- BuildLoadouts (2 free + extra via pass) + ActiveLoadoutIndex
	- ActiveContracts (always 3 active Demolition Contracts)
	- OwnedCosmetics (skins, trails, shatter_fx, audio_fx) & EquippedCosmetics
	- StarterPackClaimed + Temp2xBoostExpiresAt
	- CondemnLevel + CondemnMultiplier
	- Personal Bests (BestScore, BestDistance, BestSingleStructurePayout)
	- Course of the Day records (CotDDate, CotDBestScore, CotDBestDistance, CotDRewardedDate, CotDFlairOwned)
	- Lifetime stats (LifetimeRuns, LifetimeDamageDealt, LifetimePartsBroken, LifetimeRubbleEarned, RecentRunPayouts)
	- HasCompletedFirstRun (gates teaching stretch: fresh profile ONLY)
	- Monetization flags (Owns2xRubble, OwnsVIP, OwnsExtraLoadouts) + ProcessedReceipts + RedeemedCodes

	Includes tested v0 -> v1 -> v2 (v5 slingshot) -> v3 (v2.1 rocket run) migration.
	Loaded values are repaired, never errored; NaN/infinity can never reach a save.
]]

local ProfileCore = {}

export type Lock = {
	owner: string,
	at: number,
}

export type ProfileData = { [string]: any }

export type Record = {
	schema: number,
	lock: Lock?,
	data: ProfileData,
}

ProfileCore.CURRENT_SCHEMA = 3
ProfileCore.LEASE_SECONDS = 600

local TRACK_LINE_IDS = {
	"tank_capacity",
	"fuel_efficiency",
	"throttle_power",
	"cell_potency",
	"max_integrity",
	"flat_armor",
	"heavy_plating",
	"shield_potency",
	"hull_regen",
	"mass_class",
	"splash_radius",
	"weak_point_mult",
	"ricochet_mastery",
	"penetration",
	"turn_rate",
	"throttle_response",
	"magnet_radius",
	"air_brake",
}

-- FP5 item 227: contract difficulty tiers by template id, mirroring
-- balance.CONTRACTS.TEMPLATES (kept local like TRACK_LINE_IDS above).
-- Repair stamps legacy unstamped contracts so the tier-span logic in
-- MetaSystem treats saved contracts like freshly issued ones.
local CONTRACT_TIER_BY_ID: { [string]: string } = {
	glass = "easy",
	shatter_glass_30 = "easy",
	chain_3x = "medium",
	use_updraft_2 = "stretch",
	grab_fuel_6 = "easy",
	grab_shield_4 = "easy",
	break_wood_15 = "medium",
	tanker_drops_2 = "medium",
	detonate_explosives_2 = "medium",
	ride_updraft_4 = "medium",
	ricochets_3 = "medium",
	crack_stone_10 = "medium",
	destroy_depots_2 = "medium",
	chain_5x = "stretch",
	fly_distance_1500 = "stretch",
	fly_distance_2500 = "stretch",
	finish_race_1 = "stretch",
	smash_cores_2 = "stretch",
	smash_water_towers_3 = "stretch",
	domino_collapses_2 = "stretch",
	sky_rings_5 = "stretch",
	demolish_structures_60 = "stretch",
}

-- FP4 rows 39/40: valid Rocket Specialization Core ids (empty = none).
local SPECIALIZATION_IDS = {
	marathon = true,
	juggernaut = true,
	pinball = true,
	afterburner = true,
}

local function normalizeSpecializationId(v: any): string
	if type(v) == "string" then
		-- FP5 item 101: Battering/Interceptor display aliases for saved ids.
		if v == "battering" then
			return "juggernaut"
		end
		if v == "interceptor" then
			return "afterburner"
		end
		if SPECIALIZATION_IDS[v] == true then
			return v
		end
	end
	return ""
end

local function defaultTrackLevels(): { [string]: number }
	local t: { [string]: number } = {}
	for _, id in TRACK_LINE_IDS do
		t[id] = 0
	end
	return t
end

local function defaultContracts(): { { [string]: any } }
	return {
		{
			id = "shatter_glass_25",
			metric = "glass_broken",
			target = 25,
			progress = 0,
			rewardRubble = 55,
			title = "Shatter 25 Glass Panels",
			difficulty = "easy",
		},
		{
			id = "chain_3x",
			metric = "max_chain_mult",
			target = 3,
			progress = 0,
			rewardRubble = 70,
			title = "Reach a 3x Destruction Chain",
			difficulty = "medium",
		},
		{
			id = "use_updraft_2",
			metric = "updrafts_used",
			target = 2,
			progress = 0,
			rewardRubble = 60,
			title = "Ride 2 Thermal Updrafts",
			difficulty = "stretch",
		},
	}
end

function ProfileCore.defaultData(): ProfileData
	return {
		Rubble = 0,
		TrackLevels = defaultTrackLevels(),
		BuildLoadouts = {
			{ name = "Loadout 1", levels = defaultTrackLevels(), specializationId = "" },
			{ name = "Loadout 2", levels = defaultTrackLevels(), specializationId = "" },
		},
		ActiveLoadoutIndex = 1,
		-- FP4 rows 39/40: active Rocket Specialization Core (mirrors the
		-- active loadout's specializationId; empty = none selected).
		ActiveSpecialization = "",
		-- FP4 row 34: one-time rescale flag for pre-FP4 Contract rewards.
		ContractsEconomyRescaled = false,
		ActiveContracts = defaultContracts(),
		ContractsCompleted = 0,
		CondemnLevel = 0,
		CondemnMultiplier = 1.0,
		-- FP4 row 41: CONDEMN aura owned/equipped (latest unlocked aura id).
		CondemnAuraId = "",
		OwnedCondemnAuras = {},
		OwnedSkins = {},
		EquippedSkin = "",
		OwnedTrails = {},
		EquippedTrail = "",
		OwnedShatterFX = {},
		EquippedShatterFX = "",
		OwnedAudioFX = {},
		EquippedAudioFX = "",
		-- FP5 items 176-179: decal / wreck-style / launch-pad / gate-style slots.
		OwnedDecals = {},
		EquippedDecal = "",
		OwnedWreckStyles = {},
		EquippedWreckStyle = "",
		OwnedLaunchPads = {},
		EquippedLaunchPad = "",
		OwnedGateStyles = {},
		EquippedGateStyle = "",
		-- FP5 item 186: Randomize-equipped toggle; item 199: wishlist pin.
		RandomizeCosmetics = false,
		WishlistItemId = "",
		-- FP5 item 180: collection milestone claimed flags (collect_5/15/25).
		CollectionMilestonesClaimed = {},
		-- FP5 item 187: lifetime glass broken (Glass Breaker mastery metric).
		LifetimeGlassBroken = 0,
		-- FP5 item 194: VIP daily bonus chest claimed date (UTC).
		VIPDailyBonusDate = "",
		BestScore = 0,
		BestDistance = 0,
		BestSingleStructurePayout = 0,
		CotDDate = "",
		CotDBestScore = 0,
		CotDBestDistance = 0,
		CotDRewardedDate = "",
		-- FP4 row 44: UTC date the CotD participation reward was claimed.
		CotDParticipationRewardedDate = "",
		-- FP4 row 53: UTC date the FIRST WIN OF THE DAY bonus was claimed.
		FirstWinBonusDate = "",
		CotDFlairOwned = false,
		HasCompletedFirstRun = false,
		LifetimeRuns = 0,
		LifetimeDamageDealt = 0,
		LifetimeDistanceMeters = 0, -- FP5 item 155: Hall of Records total distance
		LifetimePartsBroken = 0,
		LifetimeRubbleEarned = 0,
		RecentRunPayouts = {},
		StarterPackClaimed = false,
		Temp2xBoostExpiresAt = 0,
		Owns2xRubble = false,
		OwnsVIP = false,
		OwnsExtraLoadouts = false,
		ProcessedReceipts = {},
		-- FP5 item 214: receipt idempotency ring buffer (ordered, capped).
		ProcessedReceiptIds = {},
		-- FP5 items 216/221: creator-code partner + condemn bundle claim.
		SupportedCreator = "",
		FirstCondemnBundleClaimed = false,
		RedeemedCodes = {},
		-- FP5 Section 10 retention fields (items 226-250).
		ShowPBGhost = false,
		PBGhostWaypoints = {},
		PBGhostBestDistance = 0,
		ThemeBestDistances = {},
		LongestFiveXChainSeconds = 0,
		Fastest1000mSplitSeconds = 0,
		WeeklyMegaProgress = 0,
		WeeklyMegaWeek = "",
		WeeklyMegaClaimed = false,
		CotDMedalsClaimed = {},
		CotDStreakDays = 0,
		CotDStreakLastDate = "",
		CotDStreakBadgeAwarded = false,
		CotDGoldEver = false,
		LastSeenEpoch = 0,
		LastSeenBestDistance = 0,
		FriendBeatNotifiedBest = 0,
		FriendBeatNotifiedUserId = 0,
		PendingFriendBeatToast = "",
		WhatsNewSeenVersion = "",
		GroupPerkClaimed = false,
		LikeGoalReached = false,
		LikeGoalCount = 0,
		AwardedBadges = {},
		FrenzyHeroEarned = false,
		FirstUpgradeBought = false,
		TriedRace = false,
		TriedDailyCourse = false,
		FirstSeenDate = "",
		-- v2.3 retention & contracts fields (Rows 87, 88, 236, 237)
		DailyLoginStreak = 0,
		LastDailyLoginDate = "",
		ContractRerollDate = "",
		ContractRerollsUsed = 0,
		ContractStreakProgress = 0,
		LifetimeCoresDestroyed = 0,
		RacesWon = 0,
		RacesFinished = 0,
		-- FP5 items 141/148: Race Rating (Bronze 1000 start) + weekly wins.
		RaceRating = 1000,
		WeeklyRaceWins = 0,
		WeeklyRaceWinsWeek = "",
		RaceStreakCount = 0,
		LastRaceLobbyKey = "",
		UnlockedMilestones = {},
		-- FP4 rows 209/211: lifetime best chain (Badges) + cosmetic trial.
		LifetimeBestChainMultiplier = 0,
		CosmeticTrialDate = "",
		ActiveCosmeticTrial = {},
	}
end

local function isFinite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function deepCopyTable(tbl: any): any
	if type(tbl) ~= "table" then
		return tbl
	end
	local out: { [any]: any } = {}
	for k, v in tbl do
		out[k] = deepCopyTable(v)
	end
	return out
end

-- Repairs any missing or malformed profile fields in-place without erroring.
function ProfileCore.repair(data: ProfileData): ProfileData
	local defaults = ProfileCore.defaultData()
	for key, defaultVal in defaults do
		local cur = data[key]
		if cur == nil or type(cur) ~= type(defaultVal) then
			if type(defaultVal) == "table" then
				data[key] = deepCopyTable(defaultVal)
			else
				data[key] = defaultVal
			end
		elseif type(defaultVal) == "number" and not isFinite(cur) then
			data[key] = defaultVal
		end
	end

	-- Clamp numeric invariants
	data.Rubble = math.max(0, math.floor(data.Rubble))
	-- FP5 item 333: clamp to the 10-aura ladder so a tampered save can
	-- never mint an unbounded multiplier or track cap.
	data.CondemnLevel = math.clamp(math.floor(data.CondemnLevel), 0, 10)
	data.CondemnMultiplier = 1 + data.CondemnLevel * 0.25
	data.BestScore = math.max(0, math.floor(data.BestScore))
	data.BestDistance = math.max(0, data.BestDistance)
	data.BestSingleStructurePayout = math.max(0, math.floor(data.BestSingleStructurePayout))
	data.CotDBestScore = math.max(0, math.floor(data.CotDBestScore))
	data.CotDBestDistance = math.max(0, data.CotDBestDistance)
	data.LifetimeRuns = math.max(0, math.floor(data.LifetimeRuns))
	data.LifetimeDamageDealt = math.max(0, math.floor(data.LifetimeDamageDealt))
	if not isFinite(data.LifetimeDistanceMeters) then
		data.LifetimeDistanceMeters = 0
	end
	data.LifetimeDistanceMeters = math.max(0, math.floor(data.LifetimeDistanceMeters))
	data.LifetimePartsBroken = math.max(0, math.floor(data.LifetimePartsBroken))
	data.LifetimeRubbleEarned = math.max(0, math.floor(data.LifetimeRubbleEarned))
	data.ContractsCompleted = math.max(0, math.floor(data.ContractsCompleted))
	data.Temp2xBoostExpiresAt = math.max(0, math.floor(data.Temp2xBoostExpiresAt))
	data.DailyLoginStreak = math.clamp(math.floor(data.DailyLoginStreak), 0, 7)
	data.ContractRerollsUsed = math.max(0, math.floor(data.ContractRerollsUsed))
	data.ContractStreakProgress = math.max(0, math.floor(data.ContractStreakProgress))
	data.LifetimeCoresDestroyed = math.max(0, math.floor(data.LifetimeCoresDestroyed))
	data.RacesWon = math.max(0, math.floor(data.RacesWon))
	data.RacesFinished = math.max(0, math.floor(data.RacesFinished))
	data.RaceRating = math.clamp(
		if isFinite(data.RaceRating) then math.floor(data.RaceRating) else 1000,
		100,
		3000
	)
	data.WeeklyRaceWins = math.max(0, math.floor(data.WeeklyRaceWins))
	if type(data.WeeklyRaceWinsWeek) ~= "string" then
		data.WeeklyRaceWinsWeek = ""
	end
	data.RaceStreakCount = math.max(0, math.floor(data.RaceStreakCount))
	data.LifetimeBestChainMultiplier =
		math.clamp(math.floor(data.LifetimeBestChainMultiplier), 0, 8)
	-- FP5 Section 10 fields survive repair sanitized (bounded sizes).
	data.ShowPBGhost = data.ShowPBGhost == true
	data.PBGhostBestDistance = math.max(0, math.floor(data.PBGhostBestDistance))
	if type(data.PBGhostWaypoints) ~= "table" then
		data.PBGhostWaypoints = {}
	else
		local cleanGhost: { any } = {}
		for _, wp in data.PBGhostWaypoints do
			if
				type(wp) == "table"
				and isFinite(wp.t)
				and isFinite(wp.x)
				and isFinite(wp.y)
				and isFinite(wp.z)
			then
				table.insert(cleanGhost, { t = wp.t, x = wp.x, y = wp.y, z = wp.z })
			end
			if #cleanGhost >= 600 then
				break
			end
		end
		data.PBGhostWaypoints = cleanGhost
	end
	if type(data.ThemeBestDistances) ~= "table" then
		data.ThemeBestDistances = {}
	else
		local cleanThemes: { [string]: number } = {}
		for themeId, dist in data.ThemeBestDistances do
			if type(themeId) == "string" and isFinite(dist) then
				cleanThemes[themeId] = math.max(0, math.floor(dist))
			end
		end
		data.ThemeBestDistances = cleanThemes
	end
	data.LongestFiveXChainSeconds = math.max(0, data.LongestFiveXChainSeconds)
	data.Fastest1000mSplitSeconds = math.max(0, data.Fastest1000mSplitSeconds)
	data.WeeklyMegaProgress = math.max(0, math.floor(data.WeeklyMegaProgress))
	if type(data.WeeklyMegaWeek) ~= "string" then
		data.WeeklyMegaWeek = ""
	end
	data.WeeklyMegaClaimed = data.WeeklyMegaClaimed == true
	if type(data.CotDMedalsClaimed) ~= "table" then
		data.CotDMedalsClaimed = {}
	else
		local cleanMedals: { [string]: boolean } = {}
		for medalId, claimed in data.CotDMedalsClaimed do
			if type(medalId) == "string" and claimed == true then
				cleanMedals[medalId] = true
			end
		end
		data.CotDMedalsClaimed = cleanMedals
	end
	data.CotDStreakDays = math.clamp(math.floor(data.CotDStreakDays), 0, 366)
	if type(data.CotDStreakLastDate) ~= "string" then
		data.CotDStreakLastDate = ""
	end
	data.CotDStreakBadgeAwarded = data.CotDStreakBadgeAwarded == true
	data.CotDGoldEver = data.CotDGoldEver == true
	data.LastSeenEpoch = math.max(0, math.floor(data.LastSeenEpoch))
	data.LastSeenBestDistance = math.max(0, math.floor(data.LastSeenBestDistance))
	data.FriendBeatNotifiedBest = math.max(0, math.floor(data.FriendBeatNotifiedBest))
	data.FriendBeatNotifiedUserId = math.floor(data.FriendBeatNotifiedUserId)
	if type(data.PendingFriendBeatToast) ~= "string" then
		data.PendingFriendBeatToast = ""
	end
	if type(data.WhatsNewSeenVersion) ~= "string" then
		data.WhatsNewSeenVersion = ""
	end
	data.GroupPerkClaimed = data.GroupPerkClaimed == true
	data.LikeGoalReached = data.LikeGoalReached == true
	data.LikeGoalCount = math.max(0, math.floor(data.LikeGoalCount))
	if type(data.AwardedBadges) ~= "table" then
		data.AwardedBadges = {}
	else
		local cleanBadges: { [string]: boolean } = {}
		for badgeKey, awarded in data.AwardedBadges do
			if type(badgeKey) == "string" and awarded == true then
				cleanBadges[badgeKey] = true
			end
		end
		data.AwardedBadges = cleanBadges
	end
	data.FrenzyHeroEarned = data.FrenzyHeroEarned == true
	data.FirstUpgradeBought = data.FirstUpgradeBought == true
	data.TriedRace = data.TriedRace == true
	data.TriedDailyCourse = data.TriedDailyCourse == true
	if type(data.FirstSeenDate) ~= "string" then
		data.FirstSeenDate = ""
	end
	-- FP5 items 176-199: new cosmetic fields survive repair sanitized.
	data.LifetimeGlassBroken = math.max(0, math.floor(data.LifetimeGlassBroken))
	data.RandomizeCosmetics = data.RandomizeCosmetics == true
	if type(data.WishlistItemId) ~= "string" then
		data.WishlistItemId = ""
	end
	if type(data.VIPDailyBonusDate) ~= "string" then
		data.VIPDailyBonusDate = ""
	end
	if type(data.CollectionMilestonesClaimed) ~= "table" then
		data.CollectionMilestonesClaimed = {}
	end
	if type(data.CosmeticTrialDate) ~= "string" then
		data.CosmeticTrialDate = ""
	end
	-- FP4 row 211: sanitize the active trial so a tampered save can never
	-- equip an arbitrary cosmetic or extend the trial past one run.
	do
		local trial = data.ActiveCosmeticTrial
		local clean: { [string]: any } = {}
		if type(trial) == "table" then
			local slot = trial.slot
			local cid = trial.cosmeticId
			local itemId = trial.itemId
			local validSlot = slot == "skin"
				or slot == "trail"
				or slot == "shatter_fx"
				or slot == "audio_fx"
				or slot == "decal"
				or slot == "wreck_fx"
				or slot == "launch_pad"
				or slot == "gate_style"
			if validSlot and type(cid) == "string" and cid ~= "" and type(itemId) == "string" then
				clean = {
					itemId = itemId,
					slot = slot,
					cosmeticId = cid,
					date = if type(trial.date) == "string" then trial.date else "",
					previousEquippedId = if type(trial.previousEquippedId) == "string"
						then trial.previousEquippedId
						else "",
					runsRemaining = math.clamp(
						if isFinite(trial.runsRemaining) then math.floor(trial.runsRemaining) else 0,
						0,
						1
					),
				}
			end
		end
		data.ActiveCosmeticTrial = clean
	end

	-- FP4 row 41: effective per-line cap = 20 + 2 per CONDEMN level (bonus
	-- capped at +20, mirroring TrackSystem.getEffectiveLineMaxLevel (FP5 item 115: +2 per CONDEMN)).
	local effectiveLineCap = 20 + math.min(20, math.max(0, math.floor(data.CondemnLevel)) * 2) -- FP5 item 115: +2 per CONDEMN, capped +20

	-- Repair TrackLevels
	local repairedTracks = defaultTrackLevels()
	if type(data.TrackLevels) == "table" then
		for _, id in TRACK_LINE_IDS do
			local v = data.TrackLevels[id]
			if isFinite(v) then
				repairedTracks[id] = math.clamp(math.floor(v), 0, effectiveLineCap)
			end
		end
	end
	data.TrackLevels = repairedTracks

	-- Repair BuildLoadouts (at least 2 free slots)
	if type(data.BuildLoadouts) ~= "table" or 2 > #data.BuildLoadouts then
		data.BuildLoadouts = {
			{ name = "Loadout 1", levels = deepCopyTable(repairedTracks), specializationId = "" },
			{ name = "Loadout 2", levels = defaultTrackLevels(), specializationId = "" },
		}
	end
	-- FP5 item 333: a tampered save can never smuggle extra loadout slots
	-- past the 2-free/+4-pass ceiling (6 total); active index clamps below.
	while #data.BuildLoadouts > 6 do
		table.remove(data.BuildLoadouts)
	end
	-- FP4 rows 30/40: clamp every loadout levels to 0..20 and normalize
	-- its specialization core (exactly one active core per loadout).
	for idx, lo in data.BuildLoadouts do
		if type(lo) == "table" then
			if type(lo.name) ~= "string" or lo.name == "" then
				lo.name = "Loadout " .. tostring(idx)
			end
			local loLevels = defaultTrackLevels()
			if type(lo.levels) == "table" then
				for _, id in TRACK_LINE_IDS do
					local v = lo.levels[id]
					if isFinite(v) then
						loLevels[id] = math.clamp(math.floor(v), 0, effectiveLineCap) -- FP4 row 41: CONDEMN-raised cap
					end
				end
			end
			lo.levels = loLevels
			lo.specializationId = normalizeSpecializationId(lo.specializationId)
			-- FP4 row 181: saved-preset cosmetics/icon survive the round-trip.
			-- Only strings persist; ownership is re-checked at apply time.
			lo.savedLevels = lo.savedLevels == true
			if type(lo.icon) ~= "string" then
				lo.icon = ""
			end
			for _, field in
				{ "equippedSkin", "equippedTrail", "equippedShatterFX", "equippedAudioFX" }
			do
				if type(lo[field]) ~= "string" then
					lo[field] = nil
				end
			end
		end
	end
	data.ActiveSpecialization = normalizeSpecializationId(data.ActiveSpecialization)
	local maxSlots = if data.OwnsExtraLoadouts then 6 else 2
	data.ActiveLoadoutIndex = math.clamp(math.floor(data.ActiveLoadoutIndex), 1, maxSlots)

	-- Repair ActiveContracts (always 3 active)
	if type(data.ActiveContracts) ~= "table" or #data.ActiveContracts < 3 then
		data.ActiveContracts = defaultContracts()
	end
	-- FP5 item 227: stamp legacy unstamped contracts from the tier map.
	for _, c in data.ActiveContracts do
		if type(c) == "table" and type(c.id) == "string" then
			-- FP5 item 333: NaN/huge contract numbers repair to sane bounds
			-- without wiping the rest of a valid save.
			if type(c.progress) == "number" and isFinite(c.progress) then
				c.progress = math.clamp(math.floor(c.progress), 0, 1000000)
			else
				c.progress = 0
			end
			if type(c.target) == "number" and isFinite(c.target) and c.target > 0 then
				c.target = math.clamp(math.floor(c.target), 1, 1000000)
			end
			if type(c.rewardRubble) == "number" and isFinite(c.rewardRubble) then
				c.rewardRubble = math.clamp(math.floor(c.rewardRubble), 0, 10000000)
			end
			if type(c.difficulty) ~= "string" or c.difficulty == "" then
				local tier227 = CONTRACT_TIER_BY_ID[c.id]
				if tier227 ~= nil then
					c.difficulty = tier227
				end
			end
		end
	end

	-- FP5 item 214: repair the receipt ring (strings only, deduped, capped
	-- at 64) and rebuild the legacy dict from it so storage stays bounded.
	do
		local ring: { string } = {}
		local seen: { [string]: boolean } = {}
		if type(data.ProcessedReceiptIds) == "table" then
			for _, rid in data.ProcessedReceiptIds do
				if type(rid) == "string" and rid ~= "" and not seen[rid] then
					seen[rid] = true
					table.insert(ring, rid)
				end
			end
		end
		if type(data.ProcessedReceipts) == "table" then
			local legacy: { string } = {}
			for ridKey in data.ProcessedReceipts do
				if type(ridKey) == "string" and not seen[ridKey] then
					table.insert(legacy, ridKey)
				end
			end
			table.sort(legacy)
			for _, rid in legacy do
				seen[rid] = true
				table.insert(ring, rid)
			end
		end
		while #ring > 64 do
			table.remove(ring, 1)
		end
		data.ProcessedReceiptIds = ring
		local rebuilt: { [string]: boolean } = {}
		for _, rid in ring do
			rebuilt[rid] = true
		end
		data.ProcessedReceipts = rebuilt
	end
	if type(data.SupportedCreator) ~= "string" then
		data.SupportedCreator = ""
	end
	data.FirstCondemnBundleClaimed = data.FirstCondemnBundleClaimed == true

	-- Repair RecentRunPayouts (keep last 10 finite non-negative numbers)
	local cleanRecent: { number } = {}
	if type(data.RecentRunPayouts) == "table" then
		for _, v in data.RecentRunPayouts do
			if isFinite(v) and v >= 0 then
				table.insert(cleanRecent, math.floor(v))
			end
		end
	end
	while #cleanRecent > 10 do
		table.remove(cleanRecent, 1)
	end
	data.RecentRunPayouts = cleanRecent

	return data
end

function ProfileCore.isLeaseActive(lock: Lock?, now: number): boolean
	return lock ~= nil and now - lock.at < ProfileCore.LEASE_SECONDS
end

function ProfileCore.canClaim(lock: Lock?, sessionId: string, now: number): boolean
	if lock == nil then
		return true
	end
	if lock.owner == sessionId then
		return true
	end
	return not ProfileCore.isLeaseActive(lock, now)
end

local migrations: { [number]: (ProfileData) -> ProfileData } = {
	-- v0 -> v1: legacy bare data table
	[0] = function(data: ProfileData): ProfileData
		if data.Coins == nil then
			data.Coins = 0
		end
		if data.Level == nil then
			data.Level = 1
		end
		return data
	end,
	-- v1 -> v2: template skeleton -> Demolition Day v1 (v5 slingshot)
	[1] = function(data: ProfileData): ProfileData
		if data.Rubble == nil and isFinite(data.Coins) then
			data.Rubble = math.max(0, math.floor(data.Coins))
		end
		return data
	end,
	-- v2 -> v3: Demolition Day v5 (slingshot) -> v2.1 (endless rocket run)
	[2] = function(data: ProfileData): ProfileData
		-- Preserve Rubble, CondemnLevel, OwnedSkins, OwnedTrails, Owns2xRubble, OwnsVIP,
		-- RedeemedCodes, BestDistance, LifetimePartsBroken, LifetimeRubbleEarned.
		-- Convert v5 ProjectileTier / LauncherTier investment into a small Rubble refund
		-- so returning v5 testers start cleanly on the v2.1 4-track system.
		local projTier = if isFinite(data.ProjectileTier)
			then math.max(1, data.ProjectileTier)
			else 1
		local launchTier = if isFinite(data.LauncherTier) then math.max(1, data.LauncherTier) else 1
		local refund = ((projTier - 1) + (launchTier - 1)) * 75
		if refund > 0 then
			local curRubble = if isFinite(data.Rubble) then data.Rubble else 0
			data.Rubble = curRubble + refund
		end
		if
			isFinite(data.BestShotDestruction) and (data.BestScore == nil or data.BestScore == 0)
		then
			data.BestScore = math.max(0, math.floor(data.BestShotDestruction))
		end
		if isFinite(data.LifetimeShots) and data.LifetimeShots > 0 then
			data.LifetimeRuns = math.floor(data.LifetimeShots)
			data.HasCompletedFirstRun = true
		end
		-- Remove obsolete v5-only slingshot keys cleanly
		data.ProjectileTier = nil
		data.LauncherTier = nil
		data.UnlockedDistricts = nil
		data.SelectedDistrict = nil
		data.BestShotDestruction = nil
		data.BestFieldPercent = nil
		data.DailyTowerDate = nil
		data.DailyTowerBest = nil
		data.DailyTowerRewardedDate = nil
		data.LifetimeShots = nil
		return ProfileCore.repair(data)
	end,
}

function ProfileCore.migrate(data: ProfileData, fromSchema: number): (ProfileData, number)
	local schema = fromSchema
	local current = data
	while schema < ProfileCore.CURRENT_SCHEMA do
		local step = migrations[schema]
		if step == nil then
			error(string.format("ProfileCore: no migration from schema %d", schema))
		end
		current = step(current)
		schema += 1
	end
	return ProfileCore.repair(current), schema
end

function ProfileCore.isWrapperRecord(value: any): boolean
	return type(value) == "table" and type(value.data) == "table" and type(value.schema) == "number"
end

function ProfileCore.claim(record: any, sessionId: string, now: number): (Record?, ProfileData?)
	if record == nil then
		local data = ProfileCore.defaultData()
		local newRecord: Record = {
			schema = ProfileCore.CURRENT_SCHEMA,
			lock = { owner = sessionId, at = now },
			data = data,
		}
		return newRecord, data
	end

	if not ProfileCore.isWrapperRecord(record) then
		if type(record) ~= "table" then
			return nil
		end
		local migrated, schema = ProfileCore.migrate(record, 0)
		local newRecord: Record = {
			schema = schema,
			lock = { owner = sessionId, at = now },
			data = migrated,
		}
		return newRecord, migrated
	end

	local existing: Record = record
	if not ProfileCore.canClaim(existing.lock, sessionId, now) then
		return nil
	end
	local data, schema = ProfileCore.migrate(existing.data, existing.schema)
	local newRecord: Record = {
		schema = schema,
		lock = { owner = sessionId, at = now },
		data = data,
	}
	return newRecord, data
end

function ProfileCore.prepareSave(
	record: any,
	sessionId: string,
	data: ProfileData,
	now: number,
	release: boolean
): Record?
	if not ProfileCore.isWrapperRecord(record) then
		return nil
	end
	local existing: Record = record
	local lock = existing.lock
	if lock == nil or lock.owner ~= sessionId then
		return nil
	end
	local newRecord: Record = {
		schema = ProfileCore.CURRENT_SCHEMA,
		lock = if release then nil else { owner = sessionId, at = now },
		data = ProfileCore.sanitize(data),
	}
	return newRecord
end

local function sanitizeValue(value: any, seen: { [any]: boolean }): any
	local valueType = type(value)
	if valueType == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			return nil
		end
		return value
	elseif valueType == "string" or valueType == "boolean" then
		return value
	elseif valueType == "table" then
		if seen[value] then
			return nil
		end
		seen[value] = true
		local out: { [any]: any } = {}
		for key, child in value do
			local keyOk = type(key) == "string"
				or (type(key) == "number" and key >= 1 and key == math.floor(key))
			if keyOk then
				local cleaned = sanitizeValue(child, seen)
				if cleaned ~= nil then
					out[key] = cleaned
				end
			end
		end
		seen[value] = nil
		return out
	end
	return nil
end

function ProfileCore.sanitize(data: ProfileData): ProfileData
	local cleaned = sanitizeValue(data, {})
	if type(cleaned) == "table" then
		return cleaned
	end
	return {}
end

--------------------------------------------------------------------------------
-- FP4 row 55: dev-test data wipe MECHANISM ONLY (guarded; never auto-runs).
--
-- The wipe itself executes at the Public flip, by the supervisor, with an
-- explicit list of dev-tester userIds. Nothing in game code calls this: no
-- remote, no UI, no startup path. ProfileStore.executeDevDataWipe checks
-- authorizeDevDataWipe(confirmation) before issuing any RemoveAsync, and
-- the residue classifier below only PLANS a dry run over in-memory profiles
-- (it never mutates its input).
--------------------------------------------------------------------------------

-- Exact confirmation phrase the supervisor must supply at the Public flip.
ProfileCore.WIPE_CONFIRMATION_PHRASE = "WIPE_DEV_TEST_DATA_FOR_PUBLIC_LAUNCH"

-- Inflated dev-residue signatures from the FP4 audit recording (row 55):
-- 65,170 Rubble, 7,490m PB, 176,915 BestScore on dev-test profiles.
ProfileCore.DEV_RESIDUE_THRESHOLDS = {
	rubble = 65170,
	bestDistance = 7490,
	bestScore = 176915,
}

function ProfileCore.authorizeDevDataWipe(confirmation: any): boolean
	return confirmation == ProfileCore.WIPE_CONFIRMATION_PHRASE
end

-- Classifies one profile as dev-test residue: an explicit DevTest flag, or
-- any inflated-residue signature at/above the audit values. Pure.
function ProfileCore.classifyDevTestProfile(data: ProfileData): (boolean, { string })
	local reasons: { string } = {}
	if data.DevTest == true then
		table.insert(reasons, "devtest_flag")
	end
	local t = ProfileCore.DEV_RESIDUE_THRESHOLDS
	if isFinite(data.Rubble) and (data.Rubble :: number) >= t.rubble then
		table.insert(reasons, "inflated_rubble")
	end
	if isFinite(data.BestDistance) and (data.BestDistance :: number) >= t.bestDistance then
		table.insert(reasons, "inflated_best_distance")
	end
	if isFinite(data.BestScore) and (data.BestScore :: number) >= t.bestScore then
		table.insert(reasons, "inflated_best_score")
	end
	return #reasons > 0, reasons
end

-- Dry-run plan: sorted userIds whose profiles classify as dev-test residue.
-- Pure — the input table (and every profile in it) is never mutated.
function ProfileCore.planDevDataWipe(profilesByUserId: { [number]: ProfileData }): { number }
	local ids: { number } = {}
	for userId, data in profilesByUserId do
		local flagged = ProfileCore.classifyDevTestProfile(data)
		if flagged then
			table.insert(ids, userId)
		end
	end
	table.sort(ids)
	return ids
end

-- FP4 row 306: DataStore segregation names, pure so the guard is
-- Lune-testable. Studio dev-test sessions write to the DevTest stores;
-- the published place keeps the live names. Execution of the wipe itself
-- stays in ProfileStore.executeDevDataWipe (guarded; never auto-called).
-- FP5 item 334: live stores carry the clean v1_live_ prefix so every
-- dev/SelfTest profile written under the pre-prefix names ("PlayerData")
-- is 100% isolated from live launch leaderboards at the Public flip.
ProfileCore.LIVE_STORE_PREFIX = "v1_live_"

function ProfileCore.profileStoreName(isStudio: boolean): string
	return if isStudio then "PlayerData_DevTest" else "v1_live_PlayerData"
end

function ProfileCore.leaderboardStoreName(storeName: string, isStudio: boolean): string
	return if isStudio then "DevTest_" .. storeName else "v1_live_" .. storeName
end

-- Ordered leaderboard stores the Public-flip wipe clears for the listed
-- dev-tester userIds (day/week-keyed names built from the flip date/week).
function ProfileCore.orderedWipeStoreNames(utcDate: string, utcWeekKey: string): { string }
	-- FP5 item 334: wipe targets are the v1_live_-prefixed live names.
	return {
		"v1_live_RaceWinsAllTime",
		"v1_live_CotD_" .. utcDate,
		"v1_live_WeeklyDist_" .. utcWeekKey,
		"v1_live_WeeklyRaceWins_" .. utcWeekKey,
	}
end

function ProfileCore.segregationOk(isStudio: boolean): boolean
	if isStudio then
		return ProfileCore.profileStoreName(true) == "PlayerData_DevTest"
			and ProfileCore.leaderboardStoreName("CotD_2026-12-09", true)
				== "DevTest_CotD_2026-12-09"
	end
	return ProfileCore.profileStoreName(false) == "v1_live_PlayerData"
		and ProfileCore.leaderboardStoreName("CotD_2026-12-09", false)
			== "v1_live_CotD_2026-12-09"
end

function ProfileCore.retryDelay(attempt: number, random01: number): number
	return 2 ^ attempt + random01
end

return ProfileCore
