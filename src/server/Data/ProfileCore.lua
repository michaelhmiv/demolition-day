--!strict
--[[
	ProfileCore — pure persistence logic for the Data module.

	This is the testable core of the session-lease pattern from the
	roblox-datastores skill: lease math, the claim/save decisions, schema
	migration, and save-payload sanitizing. It touches NO game services and
	NO DataStoreService — every function takes plain values (including the
	current time), so the whole module runs under Lune in CI
	(tests/profile_core.spec.lua). ProfileStore is the thin engine-facing
	wrapper that feeds it real DataStore values.

	Stored record shape (one DataStore key per player, "Player_" .. UserId):

		{
			schema = number,              -- profile data schema version
			lock = { owner = string, at = number }?,  -- session lease
			data = { ... },               -- the profile itself (JSON-like)
		}

	Top-level `schema`, `lock`, and `data` are reserved by this module. A
	stored value that is a plain table WITHOUT that wrapper shape is a
	legacy schema-0 profile (the bare data table, written before this
	module existed); claim() migrates it forward on first touch — that
	rule is explicit here, never guessed at save time.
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

-- Bump this when the profile shape changes, and add the matching step to
-- `migrations` below. See README.md ("Bumping the profile schema").
ProfileCore.CURRENT_SCHEMA = 1

-- Lease length in seconds. Must exceed the autosave interval (120 s in
-- ProfileStore) plus the BindToClose budget (30 s) by a wide margin, so a
-- live server's lease never lapses between its own saves.
ProfileCore.LEASE_SECONDS = 600

function ProfileCore.defaultData(): ProfileData
	return {
		Coins = 0,
		Level = 1,
	}
end

function ProfileCore.isLeaseActive(lock: Lock?, now: number): boolean
	return lock ~= nil and now - lock.at < ProfileCore.LEASE_SECONDS
end

-- A claim may proceed when nobody holds the lease, when the caller already
-- holds it (re-claim refreshes), or when the lease has expired (the holder
-- crashed or left without releasing — steal-after-expiry).
function ProfileCore.canClaim(lock: Lock?, sessionId: string, now: number): boolean
	if lock == nil then
		return true
	end
	if lock.owner == sessionId then
		return true
	end
	return not ProfileCore.isLeaseActive(lock, now)
end

-- Schema migrations, keyed by the version they migrate FROM. Each step
-- transforms the profile data table one version forward.
local migrations: { [number]: (ProfileData) -> ProfileData } = {
	-- v0 -> v1: v0 profiles were stored as the bare data table. Fill any
	-- missing v1 default fields without overwriting earned progress.
	[0] = function(data: ProfileData): ProfileData
		local defaults = ProfileCore.defaultData()
		for key, value in defaults do
			if data[key] == nil then
				data[key] = value
			end
		end
		return data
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
	return current, schema
end

-- True when a stored value already has this module's wrapper shape.
function ProfileCore.isWrapperRecord(value: any): boolean
	return type(value) == "table" and type(value.data) == "table" and type(value.schema) == "number"
end

--[[
	The claim decision, mirroring the UpdateAsync callback in the skill:
	given the currently stored value, decide whether this session may own
	the key. Returns the new record to write plus the profile data to load,
	or nil when a live foreign lease denies the claim (the caller cancels
	the write by returning nil from its UpdateAsync callback).
]]
function ProfileCore.claim(record: any, sessionId: string, now: number): (Record?, ProfileData?)
	if record == nil then
		-- Genuinely new player: no key exists yet.
		local data = ProfileCore.defaultData()
		local newRecord: Record = {
			schema = ProfileCore.CURRENT_SCHEMA,
			lock = { owner = sessionId, at = now },
			data = data,
		}
		return newRecord, data
	end

	if not ProfileCore.isWrapperRecord(record) then
		-- Legacy schema-0 value: the stored table IS the profile data.
		if type(record) ~= "table" then
			-- A non-table stored value is corrupt; refuse rather than
			-- overwrite whatever it was with defaults.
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

--[[
	The save decision, mirroring the skill's save callback: build the record
	to write, or return nil to cancel the write. A save is only ever written
	by the session that owns the lease; anything else means this server is
	holding a stale snapshot and must never overwrite newer progress. With
	`release` set, the lease is cleared in the same write as the final data
	(the leave/shutdown save).
]]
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
		-- NaN and infinities are not JSON-encodable; drop them.
		if value ~= value or value == math.huge or value == -math.huge then
			return nil
		end
		return value
	elseif valueType == "string" or valueType == "boolean" then
		return value
	elseif valueType == "table" then
		if seen[value] then
			-- Reference cycle: not serializable; drop this branch.
			return nil
		end
		seen[value] = true
		local out: { [any]: any } = {}
		for key, child in value do
			-- DataStore keys must be strings or sequential integers.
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
	-- Functions, Instances, userdata, threads: not serializable. Drop.
	return nil
end

--[[
	Deep-copy a profile payload keeping only DataStore-serializable values
	(numbers, strings, booleans, plain tables with string or sequential
	integer keys). Anything else — functions, Instances, NaN/inf, cycles,
	exotic keys — is dropped, so a save can never fail serialization or
	smuggle a live object reference into the store.
]]
function ProfileCore.sanitize(data: ProfileData): ProfileData
	local cleaned = sanitizeValue(data, {})
	if type(cleaned) == "table" then
		return cleaned
	end
	return {}
end

-- Exponential backoff with jitter, per the skill's retry pattern:
-- delay = 2^attempt + random. The random component is a parameter so the
-- math is deterministic under test; callers pass math.random().
function ProfileCore.retryDelay(attempt: number, random01: number): number
	return 2 ^ attempt + random01
end

return ProfileCore
