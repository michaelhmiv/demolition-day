--!nonstrict
--[[
	ProfileCore spec — the pure persistence logic (lease math, claim/save
	decisions, schema migration, payload sanitizing) executed under Lune.
	These are the decisions that lose or duplicate player data if wrong,
	which is exactly why they live in a service-free module.
]]

local ProfileCore = require("../src/server/Data/ProfileCore")

local NOW = 1700000000
local SESSION_A = "session-a"
local SESSION_B = "session-b"

return {
	{
		name = "lease: claim on an empty record acquires with default data",
		run = function()
			local record, data = ProfileCore.claim(nil, SESSION_A, NOW)
			assert(record ~= nil, "claim on empty record should succeed")
			assert(record.schema == ProfileCore.CURRENT_SCHEMA, "record schema should be current")
			assert(record.lock ~= nil, "claim should stamp a lease")
			assert(record.lock.owner == SESSION_A, "lease should belong to the claimant")
			assert(record.lock.at == NOW, "lease timestamp should be the claim time")
			assert(data ~= nil, "claim should return loadable data")
			assert(data.Coins == 0 and data.Level == 1, "new player data should be the defaults")
		end,
	},
	{
		name = "lease: a live foreign lease denies a second claim",
		run = function()
			local record = ProfileCore.claim(nil, SESSION_A, NOW)
			local stolen, data = ProfileCore.claim(record, SESSION_B, NOW + 60)
			assert(stolen == nil, "claim inside another session's lease should be denied")
			assert(data == nil, "a denied claim should return no data")
		end,
	},
	{
		name = "lease: an expired lease can be stolen after expiry",
		run = function()
			local record = ProfileCore.claim(nil, SESSION_A, NOW)
			local after = NOW + ProfileCore.LEASE_SECONDS + 1
			local stolen, data = ProfileCore.claim(record, SESSION_B, after)
			assert(stolen ~= nil, "claim after lease expiry should succeed")
			assert(stolen.lock.owner == SESSION_B, "the lease should pass to the new session")
			assert(stolen.lock.at == after, "the new lease should be stamped at steal time")
			assert(data ~= nil, "stealing a lease should return the stored data")
		end,
	},
	{
		name = "lease: the owner re-claiming refreshes its lease timestamp",
		run = function()
			local record = ProfileCore.claim(nil, SESSION_A, NOW)
			local refreshed = ProfileCore.claim(record, SESSION_A, NOW + 300)
			assert(refreshed ~= nil, "owner re-claim should succeed")
			assert(refreshed.lock.owner == SESSION_A, "owner should be unchanged")
			assert(refreshed.lock.at == NOW + 300, "lease should be refreshed to the new time")
		end,
	},
	{
		name = "save: the owner saves, the lease refreshes, data is stored",
		run = function()
			local record = ProfileCore.claim(nil, SESSION_A, NOW)
			local data = { Coins = 250, Level = 3 }
			local saved = ProfileCore.prepareSave(record, SESSION_A, data, NOW + 120, false)
			assert(saved ~= nil, "owner save should be accepted")
			assert(saved.data.Coins == 250, "saved data should carry the new values")
			assert(
				saved.lock ~= nil and saved.lock.at == NOW + 120,
				"save should refresh the lease"
			)
			assert(
				saved.schema == ProfileCore.CURRENT_SCHEMA,
				"save should stamp the current schema"
			)
		end,
	},
	{
		name = "save: a non-owner save is cancelled",
		run = function()
			local record = ProfileCore.claim(nil, SESSION_A, NOW)
			local saved = ProfileCore.prepareSave(record, SESSION_B, { Coins = 1 }, NOW + 10, false)
			assert(saved == nil, "a save from a session that does not own the lease must cancel")
		end,
	},
	{
		name = "save: after the lease is stolen, the old owner's save is cancelled",
		run = function()
			local record = ProfileCore.claim(nil, SESSION_A, NOW)
			local stolen = ProfileCore.claim(record, SESSION_B, NOW + ProfileCore.LEASE_SECONDS + 1)
			local saved =
				ProfileCore.prepareSave(stolen, SESSION_A, { Coins = 999 }, NOW + 700, false)
			assert(saved == nil, "the displaced owner's stale snapshot must never be written")
		end,
	},
	{
		name = "save: releasing clears the lease in the same record",
		run = function()
			local record = ProfileCore.claim(nil, SESSION_A, NOW)
			local saved = ProfileCore.prepareSave(record, SESSION_A, { Coins = 7 }, NOW + 30, true)
			assert(saved ~= nil, "owner release-save should be accepted")
			assert(saved.lock == nil, "release should clear the lease")
			assert(saved.data.Coins == 7, "release-save should still store the final data")
		end,
	},
	{
		name = "migration: a legacy v0 profile migrates to v1 on claim",
		run = function()
			-- v0 stored the bare data table: no wrapper, no schema field.
			local legacy = { Coins = 50 }
			local record, data = ProfileCore.claim(legacy, SESSION_A, NOW)
			assert(record ~= nil, "claiming a legacy profile should succeed")
			assert(record.schema == 1, "legacy profile should be wrapped at schema 1")
			assert(data.Coins == 50, "earned progress must survive migration")
			assert(data.Level == 1, "missing v1 fields should be filled from defaults")
		end,
	},
	{
		name = "migration: migrate() fills defaults without overwriting values",
		run = function()
			local migrated, schema = ProfileCore.migrate({ Coins = 5, Level = 9 }, 0)
			assert(
				schema == ProfileCore.CURRENT_SCHEMA,
				"migration should land on the current schema"
			)
			assert(migrated.Coins == 5 and migrated.Level == 9, "existing values must be preserved")
		end,
	},
	{
		name = "sanitize: drops functions, NaN, infinities, bad keys, and cycles",
		run = function()
			local payload = {
				Coins = 100,
				Name = "abc",
				Flag = true,
				Nested = { List = { 1, 2, 3 }, Fn = function() end },
				Bad = function() end,
				NotANumber = 0 / 0,
				Infinite = math.huge,
			}
			payload[true] = "boolean key"
			payload.self = payload
			local clean = ProfileCore.sanitize(payload)
			assert(clean.Coins == 100, "plain numbers should survive")
			assert(
				clean.Name == "abc" and clean.Flag == true,
				"strings and booleans should survive"
			)
			assert(clean.Bad == nil, "functions must be dropped")
			assert(clean.Nested.Fn == nil, "nested functions must be dropped")
			assert(clean.Nested.List[2] == 2, "sequential array entries should survive")
			assert(clean.NotANumber == nil, "NaN must be dropped")
			assert(clean.Infinite == nil, "infinity must be dropped")
			assert(clean[true] == nil, "non-string/non-integer keys must be dropped")
			assert(clean.self == nil, "reference cycles must be dropped, not looped on")
		end,
	},
	{
		name = "sanitize: deep-copies, so later mutation cannot leak into a save",
		run = function()
			local payload = { Nested = { List = { 1, 2, 3 } } }
			local clean = ProfileCore.sanitize(payload)
			assert(clean.Nested ~= payload.Nested, "nested tables should be copies, not references")
			payload.Nested.List[1] = 999
			assert(
				clean.Nested.List[1] == 1,
				"mutating the source must not change the sanitized copy"
			)
		end,
	},
	{
		name = "sanitize: a valid payload passes through unchanged",
		run = function()
			local payload =
				{ Coins = 42, Level = 2, Tags = { "a", "b" }, Settings = { Music = false } }
			local clean = ProfileCore.sanitize(payload)
			assert(clean.Coins == 42 and clean.Level == 2, "scalar fields should be unchanged")
			assert(clean.Tags[1] == "a" and clean.Tags[2] == "b", "arrays should be unchanged")
			assert(
				clean.Settings.Music == false,
				"nested booleans (incl. false) should be unchanged"
			)
		end,
	},
	{
		name = "retryDelay: exponential backoff plus the supplied jitter",
		run = function()
			assert(ProfileCore.retryDelay(1, 0) == 2, "attempt 1 base delay should be 2")
			assert(ProfileCore.retryDelay(2, 0) == 4, "attempt 2 base delay should be 4")
			assert(ProfileCore.retryDelay(2, 0.5) == 4.5, "jitter should be added on top")
		end,
	},
}
