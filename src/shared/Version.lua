--!strict
--[[
	Version — shared version module for Demolition Day v2.1.
]]

local Version = {
	MAJOR = 2,
	MINOR = 1,
	PATCH = 0,
}

function Version.string(): string
	return string.format("%d.%d.%d", Version.MAJOR, Version.MINOR, Version.PATCH)
end

return Version
