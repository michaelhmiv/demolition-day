--!nonstrict

local Version = require("../src/shared/Version")

return {
	{
		name = "version reports v2.3.0",
		run = function()
			assert(Version.string() == "2.3.0", "expected 2.3.0, got " .. Version.string())
		end,
	},
}
