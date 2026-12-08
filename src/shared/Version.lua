--!strict
--[[
	Version — shared skeleton module.

	Proves the shared source tree syncs (Rojo) and can be required from both
	server and client, and gives the Lune test harness a real source module to
	exercise. Game repos spawned from this template replace it with their own
	shared modules.
]]

local Version = {
	MAJOR = 0,
	MINOR = 1,
	PATCH = 0,
}

function Version.string(): string
	return string.format("%d.%d.%d", Version.MAJOR, Version.MINOR, Version.PATCH)
end

return Version
