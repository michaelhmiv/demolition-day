--!strict
--[[
	LaneLayout — single source of truth for Hub and 10-lane instanced field coordinates.

	Lanes are spaced 120 studs apart along X so each of the 10 players in a server
	has a physically separated demolition lane firing downrange along -Z (BRIEF §6.9).
]]

local LaneLayout = {}

LaneLayout.LANE_COUNT = 10
LaneLayout.LANE_SPACING = 120
LaneLayout.LANE_START_X = -540 -- Lane 1 at -540, Lane 10 at +540
LaneLayout.LAUNCHER_Z = -165
LaneLayout.LAUNCHER_Y = 2.0
LaneLayout.LANE_LENGTH = 560
LaneLayout.LANE_WIDTH = 90

-- Returns the world-space launcher origin (x, y, z) for laneIndex in [1, 10].
-- Downrange is in the -Z direction; field part local z > 0 maps to world Z = LAUNCHER_Z - z.
function LaneLayout.getLaneOrigin(laneIndex: number): (number, number, number)
	local idx = math.clamp(math.floor(laneIndex), 1, LaneLayout.LANE_COUNT)
	local x = LaneLayout.LANE_START_X + (idx - 1) * LaneLayout.LANE_SPACING
	return x, LaneLayout.LAUNCHER_Y, LaneLayout.LAUNCHER_Z
end

-- Converts field-local { x, y, z } (where z > 0 is downrange) into world { x, y, z }.
function LaneLayout.fieldLocalToWorld(
	laneIndex: number,
	localX: number,
	localY: number,
	localZ: number
): (number, number, number)
	local ox, _oy, oz = LaneLayout.getLaneOrigin(laneIndex)
	return ox + localX, localY, oz - localZ
end

-- Hub launcher display pedestal coordinates for slot [1, 10].
function LaneLayout.getDisplayPedestalPosition(slotIndex: number): (number, number, number)
	local idx = math.clamp(math.floor(slotIndex), 1, LaneLayout.LANE_COUNT)
	local x = -45 + (idx - 1) * 10
	return x, 1.0, 10
end

return LaneLayout
