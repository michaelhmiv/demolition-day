--!strict
--[[
	ProfileCore — pure persistence logic for Demolition Day.

	Schema v2 holds all Demolition Day player profile fields (BRIEF §6.12):
	- Rubble balance
	- ProjectileTier + OwnedSkins / EquippedSkin / OwnedTrails / EquippedTrail
	- LauncherTier
	- UnlockedDistricts + SelectedDistrict
	- CondemnLevel + CondemnMultiplier
	- Personal bests (BestDistance, BestShotDestruction, BestFieldPercent)
	- Tower of the Day participation/best (DailyTowerDate, DailyTowerBest, DailyTowerRewardedDate)
	- Lifetime stats (LifetimeShots, LifetimePartsBroken, LifetimeRubbleEarned)
	- Monetization flags (Owns2xRubble, OwnsVIP) + RedeemedCodes

	Loaded values are repaired, never errored (BRIEF §6.11); NaN/infinity
	can never reach a balance or a save.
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

ProfileCore.CURRENT_SCHEMA = 2
ProfileCore.LEASE_SECONDS = 600

function ProfileCore.defaultData(): ProfileData
	return {
		Rubble = 0,
		ProjectileTier = 1,
		LauncherTier = 1,
		UnlockedDistricts = { suburbia = true },
		SelectedDistrict = "suburbia",
		CondemnLevel = 0,
		CondemnMultiplier = 1.0,
		OwnedSkins = {},
		EquippedSkin = "",
		OwnedTrails = {},
		EquippedTrail = "",
		BestDistance = 0,
		BestShotDestruction = 0,
		BestFieldPercent = 0,
		DailyTowerDate = "",
		DailyTowerBest = 0,
		DailyTowerRewardedDate = "",
		LifetimeShots = 0,
		LifetimePartsBroken = 0,
		LifetimeRubbleEarned = 0,
		Owns2xRubble = false,
		OwnsVIP = false,
		RedeemedCodes = {},
	}
end

local function isFinite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Repairs any missing or malformed profile fields in-place without erroring.
function ProfileCore.repair(data: ProfileData): ProfileData
	local defaults = ProfileCore.defaultData()
	for key, defaultVal in defaults do
		local cur = data[key]
		if cur == nil or type(cur) ~= type(defaultVal) then
			if type(defaultVal) == "table" then
				data[key] = table.clone(defaultVal)
			else
				data[key] = defaultVal
			end
		elseif type(defaultVal) == "number" and not isFinite(cur) then
			data[key] = defaultVal
		end
	end

	-- Clamp numeric invariants
	data.Rubble = math.max(0, math.floor(data.Rubble))
	data.ProjectileTier = math.clamp(math.floor(data.ProjectileTier), 1, 7)
	data.LauncherTier = math.clamp(math.floor(data.LauncherTier), 1, 8)
	data.CondemnLevel = math.max(0, math.floor(data.CondemnLevel))
	data.CondemnMultiplier = 1 + data.CondemnLevel * 0.25
	data.BestDistance = math.max(0, data.BestDistance)
	data.BestShotDestruction = math.max(0, math.floor(data.BestShotDestruction))
	data.BestFieldPercent = math.clamp(data.BestFieldPercent, 0, 100)
	data.DailyTowerBest = math.clamp(data.DailyTowerBest, 0, 100)
	data.LifetimeShots = math.max(0, math.floor(data.LifetimeShots))
	data.LifetimePartsBroken = math.max(0, math.floor(data.LifetimePartsBroken))
	data.LifetimeRubbleEarned = math.max(0, math.floor(data.LifetimeRubbleEarned))

	if type(data.UnlockedDistricts) ~= "table" then
		data.UnlockedDistricts = { suburbia = true }
	end
	data.UnlockedDistricts.suburbia = true
	if
		type(data.SelectedDistrict) ~= "string"
		or data.UnlockedDistricts[data.SelectedDistrict] ~= true
	then
		data.SelectedDistrict = "suburbia"
	end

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
	-- v1 -> v2: template skeleton -> Demolition Day profile
	[1] = function(data: ProfileData): ProfileData
		if data.Rubble == nil and isFinite(data.Coins) then
			data.Rubble = math.max(0, math.floor(data.Coins))
		end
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

function ProfileCore.retryDelay(attempt: number, random01: number): number
	return 2 ^ attempt + random01
end

return ProfileCore
