--!nonstrict
--[[
	Lune test runner — Demolition Day.

	Run with: lune run tests/run_tests
]]

local specs = {
	require("./smoke.spec"),
	require("./profile_core.spec"),
	require("./economy.spec"),
	require("./damage_model.spec"),
	require("./field_generator.spec"),
	require("./abuse_matrix.spec"),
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
