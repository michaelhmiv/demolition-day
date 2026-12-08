--!strict
--[[
	Client bootstrap placeholder.

	Pipeline skeleton only: proves the client source tree syncs and runs, and
	that shared modules resolve from the client. Real game UI arrives per game
	repo, only after an approved game brief (and approved mockups — Roblox
	category rule: the look is approved before build, not after).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Version = require(Shared:WaitForChild("Version"))

print(string.format("[roblox-pipeline] client bootstrap ok (skeleton v%s)", Version.string()))
