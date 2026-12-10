--!strict
--[[
	ProfileStore — engine-facing persistence wrapper (server only).

	The thin layer over ProfileCore: it owns the DataStoreService handle,
	this server's session ID, retry/backoff around every call, and the
	player lifecycle wiring (load on join, save on leave, save everyone in
	BindToClose, periodic autosave). Every claim/save DECISION is made by
	the pure functions in ProfileCore inside the UpdateAsync callbacks, so
	the logic that can lose or duplicate player data is Lune-tested in CI;
	this file only moves values between the engine and that core.

	Follows the roblox-datastores skill:
	- Keys are "Player_" .. UserId, never names.
	- Every DataStore call sits inside pcall. A failed LOAD marks the
	  session not-loaded and all saves for it are refused, so defaults
	  can never overwrite real data.
	- Writes use UpdateAsync only (never SetAsync): the callback is the
	  atomic check-and-set for the session lease, and it never yields.
	- Data read from a Player is gathered BEFORE the first yield in the
	  leave path — sessions hold the live data table in memory, so the
	  save never touches the Player object after PlayerRemoving.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProfileCore = require(script.Parent.ProfileCore)
local Telemetry =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Telemetry"))

type ProfileData = ProfileCore.ProfileData

local ProfileStore = {}

-- FP4 row 55 segregation: Studio dev-test sessions write to a separate
-- store so inflated test profiles can never masquerade as live launch data.
-- FP5 item 334: the published place (IsStudio false) uses the
-- v1_live_-prefixed store; leaderboards
-- already segregate the same way in GameServer.
local STORE_NAME = ProfileCore.profileStoreName(RunService:IsStudio())
local AUTOSAVE_SECONDS = 120
local CLAIM_ATTEMPTS = 4
local SAVE_ATTEMPTS = 3

-- game.JobId is "" in some contexts, so the session ID is a generated
-- GUID, per the skill's session-locking reference.
local SESSION_ID = HttpService:GenerateGUID(false)

local store = DataStoreService:GetDataStore(STORE_NAME)

type Session = {
	key: string,
	data: ProfileData,
	loaded: boolean,
}

local sessions: { [Player]: Session } = {}
local started = false

function ProfileStore.sessionId(): string
	return SESSION_ID
end

-- One claim attempt. Returns (callOk, status, data): status is "claimed"
-- when this session owns the key, "denied" when a live foreign lease
-- holds it. callOk is false when the DataStore call itself errored.
local function tryClaimOnce(key: string): (boolean, string, ProfileData?)
	local claimed = false
	local loaded: ProfileData? = nil
	local ok, err = pcall(function()
		store:UpdateAsync(key, function(record)
			-- The callback can run more than once; reset the verdicts.
			-- It must not yield — ProfileCore.claim is pure. A nil result
			-- cancels the write: someone else owns the key.
			claimed = false
			loaded = nil
			local newRecord, data = ProfileCore.claim(record, SESSION_ID, os.time())
			if newRecord ~= nil then
				claimed = true
				loaded = data
			end
			local result: any = newRecord
			return result
		end)
	end)
	if not ok then
		warn(string.format("[ProfileStore] claim call failed for %s: %s", key, tostring(err)))
		return false, "error", nil
	end
	if claimed then
		return true, "claimed", loaded
	end
	return true, "denied", nil
end

--[[
	Claim the session lease for a key, retrying with backoff (a live lease
	may be released, or expire, between attempts). Returns a status string —
	"claimed", "denied" (a live foreign session owns the key), or "error"
	(the DataStore calls kept failing) — plus the loaded profile data when
	claimed.
]]
function ProfileStore.claimRecord(key: string): (string, ProfileData?)
	local lastStatus = "error"
	for attempt = 1, CLAIM_ATTEMPTS do
		local ok, status, data = tryClaimOnce(key)
		if ok and status == "claimed" then
			return "claimed", data
		end
		lastStatus = status
		if attempt < CLAIM_ATTEMPTS then
			task.wait(ProfileCore.retryDelay(attempt, math.random()))
		end
	end
	return lastStatus, nil
end

--[[
	Save profile data for a key under the session lease. The write lands
	only if this session still owns the key (ProfileCore.prepareSave
	cancels otherwise), so a stale snapshot can never overwrite newer
	progress. With `release`, the lease is cleared in the same write.
	Returns true only when the write actually landed.
]]
function ProfileStore.saveRecord(key: string, data: ProfileData, release: boolean): boolean
	for attempt = 1, SAVE_ATTEMPTS do
		local outcome: string? = nil
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(record)
				-- Must not yield and may run more than once; the decision
				-- is pure (ProfileCore) and has no side effects. A nil
				-- result cancels the write.
				local newRecord =
					ProfileCore.prepareSave(record, SESSION_ID, data, os.time(), release)
				if newRecord == nil then
					outcome = "ownership-lost"
				else
					outcome = "saved"
				end
				local result: any = newRecord
				return result
			end)
		end)
		if ok then
			if outcome == "ownership-lost" then
				warn(string.format("[ProfileStore] save refused for %s: session lease lost", key))
			end
			return outcome == "saved"
		end
		warn(string.format("[ProfileStore] save call failed for %s: %s", key, tostring(err)))
		if attempt < SAVE_ATTEMPTS then
			task.wait(ProfileCore.retryDelay(attempt, math.random()))
		end
	end
	return false
end

-- The live profile table for a loaded player, or nil. Game code mutates
-- this table; ProfileStore persists it on autosave, leave, and shutdown.
function ProfileStore.getSessionData(player: Player): ProfileData?
	local session = sessions[player]
	if session ~= nil and session.loaded then
		return session.data
	end
	return nil
end

function ProfileStore.loadPlayer(player: Player)
	-- FP4 row 324: breadcrumb before profile load (BRIEF section 6.13).
	Telemetry.logErrorBreadcrumb(player, "profile_load", "Player_" .. tostring(player.UserId))
	local key = "Player_" .. player.UserId
	local status, data = ProfileStore.claimRecord(key)
	if status == "claimed" and data ~= nil then
		sessions[player] = { key = key, data = data, loaded = true }
		player:SetAttribute("DataLoaded", true)
		return
	end

	-- Not loaded: refuse all saves for this session so defaults (or a
	-- stale snapshot) can never overwrite the real profile.
	player:SetAttribute("DataLoaded", false)
	if status == "denied" then
		-- A live server still owns this profile (teleport / fast-rejoin
		-- race). Per the skill: kick with a clear message rather than
		-- risk two writers on one key.
		player:Kick(
			"Your profile is still open in another session. Please wait a moment and rejoin."
		)
	else
		warn(
			string.format(
				"[ProfileStore] load failed for user %d (status %s); saves refused this session",
				player.UserId,
				status
			)
		)
	end
end

function ProfileStore.savePlayer(player: Player, release: boolean)
	local session = sessions[player]
	if session == nil or not session.loaded then
		return
	end
	-- FP4 row 324: breadcrumb before profile save (BRIEF section 6.13).
	Telemetry.logErrorBreadcrumb(player, "profile_save", session.key)
	local saved = ProfileStore.saveRecord(session.key, session.data, release)
	if not saved then
		-- Ownership lost or every retry failed: stop writing from this
		-- session rather than risk a stale snapshot landing later.
		session.loaded = false
		player:SetAttribute("DataLoaded", false)
	end
end

-- FP5 item 335: graceful BindToClose flush bound by a hard deadline
-- inside Roblox's 30-second shutdown window (all handlers share the
-- window, so this flush stops waiting at 24s even if a call hangs).
local BIND_TO_CLOSE_DEADLINE_SECONDS = 24

local function saveAllAndRelease()
	local players = Players:GetPlayers()
	local remaining = #players
	for _, player in players do
		task.spawn(function()
			ProfileStore.savePlayer(player, true)
			sessions[player] = nil
			remaining -= 1
		end)
	end
	local deadline = os.clock() + BIND_TO_CLOSE_DEADLINE_SECONDS
	while remaining > 0 and deadline > os.clock() do
		task.wait(0.1)
	end
	if remaining > 0 then
		warn(
			string.format(
				"[ProfileStore] BindToClose deadline hit with %d save(s) unflushed",
				remaining
			)
		)
	end
end

--[[
	FP4 row 55: guarded dev-test wipe EXECUTOR. MECHANISM ONLY -- nothing in
	game code calls this (no remote, no UI, no startup path). At the Public
	flip the supervisor calls it once, from a server script context, with an
	explicit list of dev-tester userIds (DataStores cannot be enumerated),
	the exact ProfileCore.WIPE_CONFIRMATION_PHRASE, and optionally the
	leaderboard OrderedDataStore names to clear for those same userIds.
	Any other confirmation refuses BEFORE any DataStore call is made.
	Returns (executed, reason, profilesRemoved).
]]
function ProfileStore.executeDevDataWipe(
	userIds: { number },
	confirmation: any,
	orderedStoreNames: { string }?
): (boolean, string, number)
	if not ProfileCore.authorizeDevDataWipe(confirmation) then
		return false, "guard_not_met", 0
	end
	local removed = 0
	for _, userId in userIds do
		local key = "Player_" .. tostring(userId)
		local ok, err = pcall(function()
			store:RemoveAsync(key)
		end)
		if ok then
			removed += 1
		else
			warn(string.format("[ProfileStore] dev wipe failed for %s: %s", key, tostring(err)))
		end
	end
	if orderedStoreNames ~= nil then
		for _, storeName in orderedStoreNames do
			local okStore, ordered = pcall(function()
				return DataStoreService:GetOrderedDataStore(storeName)
			end)
			if okStore and ordered ~= nil then
				local orderedStore = ordered :: OrderedDataStore
				for _, userId in userIds do
					local key = "Player_" .. tostring(userId)
					local ok, err = pcall(function()
						orderedStore:RemoveAsync(key)
					end)
					if not ok then
						warn(
							string.format(
								"[ProfileStore] leaderboard wipe failed for %s in %s: %s",
								key,
								storeName,
								tostring(err)
							)
						)
					end
				end
			end
		end
	end
	return true, "ok", removed
end

-- Wire the lifecycle: load on join, save on leave and on shutdown, plus a
-- periodic autosave. Call once from the server bootstrap.
function ProfileStore.start()
	if started then
		return
	end
	started = true

	for _, player in Players:GetPlayers() do
		task.spawn(ProfileStore.loadPlayer, player)
	end
	Players.PlayerAdded:Connect(ProfileStore.loadPlayer)

	Players.PlayerRemoving:Connect(function(player)
		-- The session's data table is already in memory; nothing is read
		-- from the Player object after this point.
		ProfileStore.savePlayer(player, true)
		sessions[player] = nil
	end)

	game:BindToClose(saveAllAndRelease)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for player, _session in sessions do
				ProfileStore.savePlayer(player, false)
			end
		end
	end)
end

return ProfileStore
