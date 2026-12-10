--!nonstrict
--[[
	Lune test runner — Demolition Day v2.1.

	Run with: lune run tests/run_tests
	Includes generator quality specs (§9A.3, >= 10,000 segments) and the
	Anti-Infinite Monte Carlo CI gate (§9C.10).
]]

local specs = {
	require("./smoke.spec"),
	require("./profile_core.spec"),
	require("./damage_model.spec"),
	require("./tracks_meta_monetization.spec"),
	require("./generator_quality.spec"),
	require("./run_core.spec"),
	require("./abuse_matrix.spec"),
	require("./monte_carlo.spec"),
	require("./v22_acceptance.spec"),
	require("./v23_regression.spec"),
	require("./v24_currency_monetization.spec"),
	require("./v24_economy.spec"),
	require("./v24_economy2.spec"),
	require("./v24_races.spec"),
	require("./v24_ui_layout.spec"),
	require("./v24_hub.spec"),
	require("./v24_garage.spec"),
	require("./v24_cosmetic_shop.spec"),
	require("./v24_flight_feel.spec"),
	require("./v24_landscape.spec"),
	require("./v24_pickups_juice.spec"),
	require("./v24_prepublish.spec"),
	require("./v25_reticle_hud.spec"),
	require("./v25_flight_mechanics.spec"),
	require("./v25_destruction_physics.spec"),
	require("./v25_canyon_design.spec"),
	require("./v25_build_identity.spec"),
	require("./v25_races_depth.spec"),
	require("./v25_hub_life.spec"),
	require("./v25_cosmetics_slice8.spec"),
	require("./v25_monetization_slice9.spec"),
	require("./v25_retention_slice10.spec"),
	require("./v25_mobile_perf.spec"),
	require("./v25_audio_design.spec"),
	require("./v25_ftue_accessibility.spec"),
	require("./v25_security_release.spec"),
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
