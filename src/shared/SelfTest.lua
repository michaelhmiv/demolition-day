--!strict
--[[
	SelfTest — TEST-ONLY in-engine self-test harness.

	This module is the playtest-assertion layer of the Roblox category
	loop (Stage 2). It ships inside the build but never runs in
	production. It has two entry points:

	- RunAll() — for a live server (the server bootstrap): runs the
	  registered checks only when the "RunSelfTests" attribute on
	  ReplicatedStorage is true, which only a private test place ever
	  gets. Returns the raw { CheckResult } list.

	- RunSuite() — for CI: the entry point of the Luau Execution task
	  script (ci/run-selftest.lua). Runs the registered checks
	  unconditionally (a task session only ever exists against the TEST
	  universe) and returns the contract summary table
	  { passed, failed, failures } that CI gates on. RunSuite ERRORs
	  when the harness itself is broken (no checks registered, or none
	  ran), so a broken harness fails the task — it can never read as
	  a pass.

	Harness contract (category standard, roblox-loop-design.md §10):
	- ModuleScript-driven: a task session does not auto-run the place's
	  scripts and physics does not step, so checks are invoked
	  explicitly through this module and may not assume boot
	  side-effects.
	- No Player / client / physics assumptions: no real Player joins a
	  task. Checks call server modules directly and assert outcomes;
	  fake player contexts are injected at module level where an API
	  demands one.
	- DataStores a check touches are the TEST universe's real stores
	  and writes persist — checks use throwaway keys and clean up.

	Game repos extend the `checks` list via RegisterCheck with
	assertions against their own systems: core loop completable,
	economy math sane (no negative balances, no dupe paths), DataStore
	reads/writes round-trip. A check ASSERTS an outcome and records
	pass/fail — it never just logs and hopes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SelfTest = {}

export type CheckResult = {
	name: string,
	passed: boolean,
	detail: string,
}

-- The Luau Execution contract: the task script returns this table and
-- CI fails unless the task state is COMPLETE and `failed` is 0.
export type SuiteSummary = {
	passed: number,
	failed: number,
	failures: { string },
}

local function skeletonCheck(): CheckResult
	-- Placeholder check: proves the harness itself boots and reports.
	-- Game repos replace and extend these with checks on real systems.
	return {
		name = "skeleton harness boots",
		passed = true,
		detail = "stub check — no game systems exist yet",
	}
end

local checks: { () -> CheckResult } = { skeletonCheck }

-- Server-side modules register their checks here (a shared module cannot
-- require server code, so registration flows the other way: the server
-- bootstrap — or the Luau Execution task script — hands checks in before
-- calling RunAll() / RunSuite()).
function SelfTest.RegisterCheck(check: () -> CheckResult)
	table.insert(checks, check)
end

function SelfTest.IsEnabled(): boolean
	return ReplicatedStorage:GetAttribute("RunSelfTests") == true
end

local function runChecks(): { CheckResult }
	local results: { CheckResult } = {}
	for _, check in checks do
		local ok, result = pcall(check)
		if ok then
			table.insert(results, result)
		else
			table.insert(results, {
				name = "unhandled check error",
				passed = false,
				detail = tostring(result),
			})
		end
	end
	return results
end

function SelfTest.RunAll(): { CheckResult }
	if not SelfTest.IsEnabled() then
		return {}
	end
	return runChecks()
end

function SelfTest.RunSuite(): SuiteSummary
	if #checks == 0 then
		error("SelfTest harness is broken: no checks are registered")
	end

	local results = runChecks()
	if #results == 0 then
		error("SelfTest harness is broken: checks are registered but none ran")
	end

	local passed = 0
	local failures: { string } = {}
	for _, result in results do
		if result.passed then
			passed += 1
		else
			table.insert(failures, string.format("%s: %s", result.name, result.detail))
		end
	end

	return {
		passed = passed,
		failed = #results - passed,
		failures = failures,
	}
end

return SelfTest
