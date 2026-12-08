--!nonstrict
--[[
	Lune test runner — pipeline skeleton.

	Run with: lune run tests/run_tests

	Each `*.spec.lua` module in this directory returns an array of cases,
	{ name = string, run = () -> () }; a case fails by erroring (use assert).
	The runner errors at the end if anything failed, so the process exit code
	is non-zero and CI can gate on it.

	This file deliberately uses only base Luau globals (no Lune-only APIs), so
	it stays inside the same Selene std as the shipped code.
]]

local specs = {
	require("./smoke.spec"),
	require("./profile_core.spec"),
}

local passed = 0
local failures = {}

for _, spec in specs do
	for _, case in spec do
		local ok, err = pcall(case.run)
		if ok then
			passed += 1
			print(string.format("PASS %s", case.name))
		else
			local line = string.format("%s: %s", case.name, tostring(err))
			table.insert(failures, line)
			print("FAIL " .. line)
		end
	end
end

print(string.format("%d passed, %d failed", passed, #failures))

if #failures > 0 then
	error("test failures: " .. table.concat(failures, "; "))
end
