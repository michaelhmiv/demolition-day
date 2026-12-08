--!nonstrict
--[[
	Smoke spec — proves the Lune harness runs, and that it can exercise real
	source modules from src/ (the same files Rojo syncs into the place).
]]

local Version = require("../src/shared/Version")

return {
	{
		name = "arithmetic sanity",
		run = function()
			assert(1 + 1 == 2, "basic arithmetic failed")
		end,
	},
	{
		name = "shared Version module loads and formats",
		run = function()
			assert(Version.string() == "0.1.0", "unexpected version string: " .. Version.string())
		end,
	},
}
