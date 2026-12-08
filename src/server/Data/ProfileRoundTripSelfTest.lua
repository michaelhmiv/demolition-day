--!strict
--[[
	ProfileRoundTripSelfTest — TEST-ONLY round-trip check for the Data
	module, written against the shared SelfTest harness's CheckResult
	shape. It is registered either by the server bootstrap (when the
	place sets the RunSelfTests attribute — see SelfTest.lua) or by the
	Luau Execution task script (ci/run-selftest.lua), which is how CI
	runs it against the TEST universe.

	STATUS: prepared-not-run. No real place exists yet, so this check has
	never executed in-engine. It is written and statically checked (CI
	type/lint gates); the first run happens via the CI selftest job once
	Michael's one-time setup provides a test universe, an API key with
	the Luau Execution scope, and the repo variables — and only then may
	anyone call the round-trip "executed".

	The check exercises a throwaway "SelfTest_" key (never a real player
	key): claim -> mutate -> save with release -> claim again -> assert
	the mutation reads back -> clean the sentinel out and release.
]]

local HttpService = game:GetService("HttpService")

local ProfileStore = require(script.Parent.ProfileStore)

local ProfileRoundTripSelfTest = {}

export type CheckResult = {
	name: string,
	passed: boolean,
	detail: string,
}

local CHECK_NAME = "profile round-trip (load -> mutate -> save -> reload)"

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

	-- Clean up: remove the sentinel and release the lease so the test
	-- key is left as a plain default profile.
	reloaded.SelfTestSentinel = nil
	ProfileStore.saveRecord(key, reloaded, true)

	return {
		name = CHECK_NAME,
		passed = passed,
		detail = if passed
			then "sentinel value survived a save/release/re-claim cycle"
			else "sentinel value did not read back after save",
	}
end

return ProfileRoundTripSelfTest
