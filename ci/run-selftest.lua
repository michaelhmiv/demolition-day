--[[
	SelfTest task script — submitted to Roblox Open Cloud as a Luau
	Execution task by the `selftest` job in .github/workflows/ci.yml,
	version-pinned to the exact build the job uploaded to the TEST
	place. This file is NOT part of the place build; it runs once,
	server-side, inside a task session of the TEST universe.

	It drives the build's SelfTest module (src/shared/SelfTest.lua) and
	returns its contract summary table:

		{ passed = n, failed = n, failures = { "name: detail", ... } }

	which lands in the task's output.results[0], where CI reads it.
	CI fails the job unless the task state is COMPLETE and failed == 0.

	Any breakage in the harness itself — module missing, require fails,
	summary malformed, zero checks ran — raises an error, so the task
	ends FAILED. A broken harness never reads as a pass.

	Task-session facts this script is written to (category standard,
	roblox-loop-design.md §10): the place's own scripts do NOT auto-run
	and physics does not step, so the server checks the bootstrap would
	register are registered here instead; no Player ever joins, so
	checks may not assume one; DataStore access is the TEST universe's
	real stores — never run this against the live universe.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local function run()
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	local SelfTest = require(Shared:WaitForChild("SelfTest"))

	-- Registration mirrors the server bootstrap (which does not run in
	-- a task session). Game repos: register your server-side checks in
	-- this block, mirroring your bootstrap.
	local Server = ServerScriptService:WaitForChild("Server")
	local Data = Server:WaitForChild("Data")
	local ProfileRoundTripSelfTest = require(Data:WaitForChild("ProfileRoundTripSelfTest"))
	local DemolitionSelfTest = require(Server:WaitForChild("DemolitionSelfTest"))
	SelfTest.RegisterCheck(ProfileRoundTripSelfTest.check)
	DemolitionSelfTest.registerAll()

	local summary = SelfTest.RunSuite()

	if
		type(summary) ~= "table"
		or type(summary.passed) ~= "number"
		or type(summary.failed) ~= "number"
		or type(summary.failures) ~= "table"
	then
		error("SelfTest harness returned a malformed summary table")
	end
	if summary.passed + summary.failed == 0 then
		error("SelfTest harness ran zero checks — treating as harness breakage")
	end

	print(string.format("[SelfTest] %d passed, %d failed", summary.passed, summary.failed))
	for _, failure in summary.failures do
		print("[SelfTest] FAIL " .. failure)
	end

	return summary
end

local ok, result = pcall(run)
if not ok then
	error(result)
end
return result
