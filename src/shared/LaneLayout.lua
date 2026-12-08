--!strict
--[[
	LaneLayout — shared coordinate math for the 10 physically separated
	instanced canyon corridors (BRIEF §4B.19, §6.9).

	Every Part/SpawnLocation is authored via CFrame (v1 lesson: never Position).
]]

local balance = require("./balance")

local LaneLayout = {}

LaneLayout.MAX_COURSES = balance.PHYSICS.MAX_CANYON_SLOTS
LaneLayout.SPACING_X = balance.PHYSICS.COURSE_SPACING_STUDS
LaneLayout.START_Z = -180
LaneLayout.HUB_SPAWN = { 0, 4, 24 }

-- Returns the world origin { x, y, z } of instanced canyon corridor `courseIndex` (1..10).
function LaneLayout.getCourseOrigin(courseIndex: number): { number }
	local idx = math.clamp(math.floor(courseIndex), 1, LaneLayout.MAX_COURSES)
	local centered = idx - (LaneLayout.MAX_COURSES + 1) * 0.5
	local x = centered * LaneLayout.SPACING_X
	return { x, 0, LaneLayout.START_Z }
end

function LaneLayout.toWorld(courseIndex: number, localPos: { number }): { number }
	local origin = LaneLayout.getCourseOrigin(courseIndex)
	return {
		origin[1] + localPos[1],
		origin[2] + localPos[2],
		origin[3] + localPos[3],
	}
end

return LaneLayout
