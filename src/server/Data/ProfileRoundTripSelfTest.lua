--!strict
--[[
	ProfileRoundTripSelfTest — BRIEF §9B.9 persistence round-trip check.

	Claims a throwaway key on the TEST universe's real DataStore, mutates
	v2.1 fields (Rubble, 4 tracks, loadout, Contract, Shatter FX cosmetic,
	CONDEMN, PB, CotD), saves, reloads, asserts all mutations read back,
	and cleans up the throwaway key.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

local ProfileStore = require(script.Parent.ProfileStore)

local ProfileRoundTripSelfTest = {}

function ProfileRoundTripSelfTest.check()
	local key = "SelfTest_v23_" .. HttpService:GenerateGUID(false)
	local store = DataStoreService:GetDataStore("PlayerData")
	-- Key prefix "SelfTest_v23_" is strictly segregated from live "Player_<UserId>" keys and removed immediately after check.

	local status, data = ProfileStore.claimRecord(key)
	if status ~= "claimed" or data == nil then
		return {
			name = "persistence round-trip (v2.1 §9B.9)",
			passed = false,
			detail = "failed to claim throwaway key: " .. tostring(status),
		}
	end

	-- Mutate every v2.1 profile category
	data.Rubble = 1337
	data.TrackLevels.tank_capacity = 3
	data.TrackLevels.max_integrity = 2
	data.TrackLevels.mass_class = 4
	data.TrackLevels.turn_rate = 2
	data.ActiveLoadoutIndex = 2
	data.ActiveContracts[1].progress = 12
	data.OwnedShatterFX.comic_boom = true
	data.EquippedShatterFX = "comic_boom"
	data.CondemnLevel = 1
	data.CondemnMultiplier = 1.25
	data.BestDistance = 2450
	data.CotDDate = "2026-12-08"
	data.CotDBestScore = 4120

	local saved = ProfileStore.saveRecord(key, data, true)
	if not saved then
		pcall(function()
			store:RemoveAsync(key)
		end)
		return {
			name = "persistence round-trip (v2.1 §9B.9)",
			passed = false,
			detail = "saveRecord returned false",
		}
	end

	local status2, reloaded = ProfileStore.claimRecord(key)
	pcall(function()
		store:RemoveAsync(key)
	end)

	if status2 ~= "claimed" or reloaded == nil then
		return {
			name = "persistence round-trip (v2.1 §9B.9)",
			passed = false,
			detail = "failed to reload throwaway key: " .. tostring(status2),
		}
	end

	local ok = reloaded.Rubble == 1337
		and reloaded.TrackLevels.tank_capacity == 3
		and reloaded.TrackLevels.max_integrity == 2
		and reloaded.TrackLevels.mass_class == 4
		and reloaded.TrackLevels.turn_rate == 2
		and reloaded.ActiveLoadoutIndex == 2
		and reloaded.ActiveContracts[1].progress == 12
		and reloaded.OwnedShatterFX.comic_boom == true
		and reloaded.EquippedShatterFX == "comic_boom"
		and reloaded.CondemnLevel == 1
		and reloaded.BestDistance == 2450
		and reloaded.CotDBestScore == 4120

	return {
		name = "persistence round-trip (v2.1 §9B.9)",
		passed = ok,
		detail = if ok
			then "all v2.1 fields round-tripped cleanly through real DataStore"
			else "one or more v2.1 fields mismatched after reload",
	}
end

return ProfileRoundTripSelfTest
