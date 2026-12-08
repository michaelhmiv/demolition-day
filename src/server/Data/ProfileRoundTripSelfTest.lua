--!strict
--[[
	ProfileRoundTripSelfTest — Stage 2 DataStore persistence round-trip (BRIEF §9B.7).

	Exercises a throwaway "SelfTest_" key against the real DataStore:
	claim -> mutate (Rubble, ProjectileTier, LauncherTier, CondemnLevel, BestDistance,
	sentinel) -> save with release -> re-claim -> assert all mutations read back ->
	clean up and release.
]]

local HttpService = game:GetService("HttpService")

local ProfileStore = require(script.Parent.ProfileStore)

local ProfileRoundTripSelfTest = {}

export type CheckResult = {
	name: string,
	passed: boolean,
	detail: string,
}

local CHECK_NAME = "profile round-trip (claim -> mutate Demolition Day fields -> save -> reload)"

function ProfileRoundTripSelfTest.check(): CheckResult
	local key = "SelfTest_" .. HttpService:GenerateGUID(false)
	local sentinel = HttpService:GenerateGUID(false)

	local claimStatus, data = ProfileStore.claimRecord(key)
	if claimStatus ~= "claimed" or data == nil then
		return {
			name = CHECK_NAME,
			passed = false,
			detail = "initial claim failed with status: " .. claimStatus,
		}
	end

	data.Rubble = 1337
	data.ProjectileTier = 3
	data.LauncherTier = 4
	data.CondemnLevel = 2
	data.CondemnMultiplier = 1.5
	data.BestDistance = 245.5
	data.SelfTestSentinel = sentinel

	if not ProfileStore.saveRecord(key, data, true) then
		return {
			name = CHECK_NAME,
			passed = false,
			detail = "save with release did not land",
		}
	end

	local reloadedStatus, reloaded = ProfileStore.claimRecord(key)
	if reloadedStatus ~= "claimed" or reloaded == nil then
		return {
			name = CHECK_NAME,
			passed = false,
			detail = "re-claim after save failed with status: " .. reloadedStatus,
		}
	end

	local passed = reloaded.SelfTestSentinel == sentinel
		and reloaded.Rubble == 1337
		and reloaded.ProjectileTier == 3
		and reloaded.LauncherTier == 4
		and reloaded.CondemnLevel == 2
		and reloaded.BestDistance == 245.5

	-- Clean up throwaway key and release lease
	reloaded.SelfTestSentinel = nil
	reloaded.Rubble = 0
	reloaded.ProjectileTier = 1
	reloaded.LauncherTier = 1
	reloaded.CondemnLevel = 0
	reloaded.CondemnMultiplier = 1.0
	reloaded.BestDistance = 0
	ProfileStore.saveRecord(key, reloaded, true)

	return {
		name = CHECK_NAME,
		passed = passed,
		detail = if passed
			then "Rubble/tiers/Condemn/BestDistance + sentinel survived real DataStore round-trip"
			else "one or more mutated fields did not read back after save",
	}
end

return ProfileRoundTripSelfTest
