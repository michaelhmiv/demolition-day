--!nonstrict

local Version = require("../src/shared/Version")

return {
	{
		name = "version reports v2.1.0",
		run = function()
			assert(Version.string() == "2.1.0", "expected 2.1.0, got " .. Version.string())
		end,
	},
}
