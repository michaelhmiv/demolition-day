--!strict
--[[
	Server bootstrap.

	Starts the persistence layer (ProfileStore: load on join, save on
	leave / shutdown / autosave) and, on a test place only, registers the
	Data module's round-trip check with the SelfTest harness and runs it.
	Real game logic arrives per game repo, only after an approved game
	brief.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Version = require(Shared:WaitForChild("Version"))
local SelfTest = require(Shared:WaitForChild("SelfTest"))

local Server = ServerScriptService:WaitForChild("Server")
local Data = Server:WaitForChild("Data")
local ProfileStore = require(Data:WaitForChild("ProfileStore"))
local ProfileRoundTripSelfTest = require(Data:WaitForChild("ProfileRoundTripSelfTest"))
local DemolitionSelfTest = require(Server:WaitForChild("DemolitionSelfTest"))
local GameServer = require(Server:WaitForChild("GameServer"))

ProfileStore.start()
GameServer.start()

if SelfTest.IsEnabled() then
	SelfTest.RegisterCheck(ProfileRoundTripSelfTest.check)
	DemolitionSelfTest.registerAll()
	for _, result in SelfTest.RunAll() do
		print(
			string.format(
				"[SelfTest] %s: %s (%s)",
				result.name,
				if result.passed then "PASS" else "FAIL",
				result.detail
			)
		)
	end
end

print(string.format("[demolition-day] server bootstrap ok (v%s)", Version.string()))
