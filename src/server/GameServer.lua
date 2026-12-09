--!strict
--[[
	GameServer — live server wiring for Demolition Day v2.1.

	Connects Players, ProfileStore, GameCore, FieldBuilder, Telemetry,
	OrderedDataStore leaderboards (week-keyed & day-keyed CotD),
	MarketplaceService §8 ProcessReceipt, 1-tap Hub Spectating,
	Server Callouts, and Heartbeat progressive unanchoring.
]]

local BadgeService = game:GetService("BadgeService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local balance = require(Shared:WaitForChild("balance"))
local GameCore = require(Shared:WaitForChild("GameCore"))
local MetaSystem = require(Shared:WaitForChild("MetaSystem"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local RaceCore = require(Shared:WaitForChild("RaceCore"))
local Telemetry = require(Shared:WaitForChild("Telemetry"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))

local ProfileStore = require(script.Parent.Data.ProfileStore)
local FieldBuilder = require(script.Parent.FieldBuilder)
local HubBuilder = require(script.Parent.HubBuilder)

local GameServer = {}

local core = GameCore.create()
local builtCourses: { [number]: FieldBuilder.BuiltCourse } = {}
local playersById: { [number]: Player? } = {}
local activeRaceByUser: { [number]: RaceCore.RaceMatch? } = {}
local started = false

local function getUtcDate(): string
	return os.date("!%Y-%m-%d")
end

local function getUtcWeekKey(): string
	return os.date("!%Y-W%W")
end

local function getRemotes(): Folder
	return ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

local function flushCallouts(serverEvent: RemoteEvent)
	if #core.pendingCallouts == 0 then
		return
	end
	for _, callout in core.pendingCallouts do
		serverEvent:FireAllClients("ServerCallout", callout)
	end
	table.clear(core.pendingCallouts)
end

local function refreshHubRocketPad(userId: number)
	local sess = core.sessions[userId]
	if sess == nil then
		return
	end
	local hub = Workspace:FindFirstChild("Hub")
	local pads = if hub ~= nil then hub:FindFirstChild("RocketPads") else nil
	local pad = if pads ~= nil
		then pads:FindFirstChild("Pad_" .. tostring(sess.courseIndex))
		else nil
	if pad == nil or not pad:IsA("BasePart") then
		return
	end
	local old = pad:FindFirstChild("RocketDisplay")
	if old ~= nil then
		old:Destroy()
	end
	FieldBuilder.buildRocketMorphModel(
		pad,
		pad.CFrame * CFrame.new(0, 0.5, 0),
		sess.profile.TrackLevels,
		(sess.profile.EquippedSkin :: string?) or "",
		(sess.profile.CondemnLevel :: number?) or 0
	)
end

local function updateOrderedLeaderboard(storeName: string, userId: number, score: number)
	-- v2.3 Row 246: strict segregation so SelfTest / Studio dev-test data can never leak into live leaderboards
	if userId <= 0 or score <= 0 then
		return
	end
	local effectiveStore = if RunService:IsStudio() then ("DevTest_" .. storeName) else storeName
	task.spawn(function()
		pcall(function()
			local ods = DataStoreService:GetOrderedDataStore(effectiveStore)
			ods:UpdateAsync("Player_" .. tostring(userId), function(oldVal): number?
				local prev = if type(oldVal) == "number" then oldVal else 0
				local nextVal = math.floor(score)
				if nextVal > prev then
					return nextVal
				end
				return nil
			end)
		end)
	end)
end

local function countFriendsInServer(player: Player): number
	local count = 0
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local ok, isFriend = pcall(function()
				return player:IsFriendsWithAsync(other.UserId)
			end)
			if ok and isFriend then
				count += 1
			end
		end
	end
	return count
end

local function makeStateSnapshot(userId: number): { [string]: any }?
	local sess = core.sessions[userId]
	if sess == nil then
		return nil
	end
	local activeFlyers: {
		{
			userId: number,
			name: string,
			distance: number,
			chainMultiplier: number,
			courseIndex: number,
		}
	} =
		{}
	for uid, other in core.sessions do
		if other.activeRun ~= nil and not other.activeRun.ended then
			table.insert(activeFlyers, {
				userId = uid,
				name = other.name,
				distance = math.floor(other.activeRun.distance),
				chainMultiplier = other.activeRun.chainMultiplier,
				courseIndex = other.courseIndex,
			})
		end
	end
	local hubPlayers: { { userId: number, name: string, bestDistance: number } } = {}
	for uid, other in core.sessions do
		table.insert(hubPlayers, {
			userId = uid,
			name = other.name,
			bestDistance = if type(other.profile.BestDistance) == "number"
				then other.profile.BestDistance
				else 0,
		})
	end

	return {
		userId = userId,
		hubPlayers = hubPlayers,
		profile = sess.profile,
		courseIndex = sess.courseIndex,
		runNonce = sess.runNonce,
		morph = TrackSystem.computeMorph(sess.profile.TrackLevels),
		featuredPedestals = Monetization.getFeaturedPedestalItems(getUtcDate()),
		frenzyActiveUntil = core.frenzy.activeUntil,
		coopDemolitionProgress = core.coopDemolitionProgress,
		coopDemolitionGoal = core.coopDemolitionGoal,
		serverKingUserId = core.serverKingUserId,
		serverKingName = core.serverKingName,
		activeFlyers = activeFlyers,
		hasAffordableUpgrade = MetaSystem.hasAffordableUpgrade(sess.profile),
		-- FP4 rows 45/46: garage badge + UPGRADE READY! stay dark when maxed.
		hasPurchasableUpgrade = MetaSystem.hasPurchasableUpgrade(sess.profile),
		allUpgradesMaxed = MetaSystem.allUpgradesMaxed(sess.profile),
		condemnAuraId = MetaSystem.getCondemnAuraId(
			math.floor((sess.profile.CondemnLevel :: number?) or 0)
		),
		canCondemn = MetaSystem.canCondemn(sess.profile),
		dailyLoginAvailable = sess.profile.LastDailyLoginDate ~= getUtcDate(),
		stats = TrackSystem.computeStats(
			sess.profile.TrackLevels,
			sess.profile.ActiveSpecialization :: string?,
			math.floor((sess.profile.CondemnLevel :: number?) or 0)
		),
		friendsInServer = if playersById[userId] ~= nil
			then countFriendsInServer(playersById[userId] :: Player)
			else 0,
	}
end

function GameServer.start()
	if started then
		return
	end
	started = true

	FieldBuilder.ensureCollisionGroups()

	local function refreshSocialHubVisuals()
		local entries: { HubBuilder.PodiumEntry } = {}
		local flyers: { { name: string, distance: number, chainMultiplier: number } } = {}
		local topKingUid: number? = core.serverKingUserId
		local topKingDist = core.serverBestDistance

		for uid, s in core.sessions do
			local bDist = if type(s.profile.BestDistance) == "number"
				then s.profile.BestDistance
				else 0
			local bScore = if type(s.profile.BestScore) == "number" then s.profile.BestScore else 0
			local cDist = if type(s.profile.CotDBestDistance) == "number"
				then s.profile.CotDBestDistance
				else 0
			if bDist > topKingDist then
				topKingDist = bDist
				topKingUid = uid
				core.serverBestDistance = bDist
				core.serverKingUserId = uid
				core.serverKingName = s.name
			end
			table.insert(entries, {
				userId = uid,
				name = s.name,
				bestDistance = bDist,
				bestScore = bScore,
				cotdDistance = cDist,
				trackLevels = s.profile.TrackLevels,
				equippedSkin = (s.profile.EquippedSkin :: string?) or "",
				condemnLevel = (s.profile.CondemnLevel :: number?) or 0,
			})
			if s.activeRun ~= nil and not s.activeRun.ended then
				table.insert(flyers, {
					name = s.name,
					distance = s.activeRun.distance,
					chainMultiplier = s.activeRun.chainMultiplier,
				})
			end
		end

		HubBuilder.updateLeaderboardPlaza(entries)
		HubBuilder.updateServerKingCrown(topKingUid)
		HubBuilder.updateCoopMeter(
			core.coopDemolitionProgress,
			core.coopDemolitionGoal,
			core.frenzy.activeUntil > os.time()
		)
		HubBuilder.updateJumbotron(flyers, core.serverKingName, core.serverBestDistance)
		HubBuilder.updatePedestalCountdown()
	end

	local remotes = getRemotes()
	local requestStateFn = remotes:WaitForChild("RequestState") :: RemoteFunction
	local startRunEv = remotes:WaitForChild("StartRun") :: RemoteEvent
	local flightIntentEv = remotes:WaitForChild("FlightIntent") :: RemoteEvent
	local reportImpactEv = remotes:WaitForChild("ReportImpact") :: RemoteEvent
	local collectPickupEv = remotes:WaitForChild("CollectPickup") :: RemoteEvent
	local settleRunEv = remotes:WaitForChild("SettleRun") :: RemoteEvent
	local upgradeLineFn = remotes:WaitForChild("UpgradeLine") :: RemoteFunction
	local selectLoadoutFn = remotes:WaitForChild("SelectLoadout") :: RemoteFunction
	local condemnFn = remotes:WaitForChild("Condemn") :: RemoteFunction
	local redeemCodeFn = remotes:WaitForChild("RedeemCode") :: RemoteFunction
	local spectateTargetEv = remotes:WaitForChild("SpectateTarget") :: RemoteEvent
	local serverEvent = remotes:WaitForChild("ServerEvent") :: RemoteEvent

	-- Build physical 3D Social Hub (v2.3 daylight complex, Launch Pads, Podium, Archways, Race Pad, Pedestals)
	HubBuilder.ensureSocialHub(function(plr: Player)
		-- CotD 3D Archway ProximityPrompt launches daily course directly
		local ok, _reason, info =
			GameCore.handleStartRun(core, plr.UserId, { isCotD = true }, os.clock(), getUtcDate())
		if ok and info ~= nil then
			local s = core.sessions[plr.UserId]
			if s ~= nil and s.activeRun ~= nil then
				local built =
					FieldBuilder.createCourseContainer(s.courseIndex, plr.UserId, s.activeRun.seed)
				if built ~= nil then
					builtCourses[plr.UserId] = built
					for _, plan in s.activeRun.segments do
						FieldBuilder.buildSegment(built, plan)
					end
					FieldBuilder.buildDistanceGates(built, info.gates)
				end
			end
			serverEvent:FireClient(plr, "RunStarted", info)
		end
	end, function(plr: Player)
		serverEvent:FireClient(plr, "OpenHubDrawer", { drawer = "races" })
	end, function(plr: Player, pedestalIndex: number)
		serverEvent:FireClient(plr, "OpenHubDrawer", {
			drawer = "shop",
			pedestalIndex = pedestalIndex,
		})
	end, function(plr: Player)
		-- v2.3 Row 46: Launch Pad ProximityPrompt launches normal run directly
		local ok, _reason, info =
			GameCore.handleStartRun(core, plr.UserId, { isCotD = false }, os.clock(), getUtcDate())
		if ok and info ~= nil then
			local s = core.sessions[plr.UserId]
			if s ~= nil and s.activeRun ~= nil then
				local built =
					FieldBuilder.createCourseContainer(s.courseIndex, plr.UserId, s.activeRun.seed)
				if built ~= nil then
					builtCourses[plr.UserId] = built
					for _, plan in s.activeRun.segments do
						FieldBuilder.buildSegment(built, plan)
					end
					FieldBuilder.buildDistanceGates(built, info.gates)
				end
			end
			serverEvent:FireClient(plr, "RunStarted", info)
		end
	end)

	-- Periodic 1s update for Hub Jumbotron, Co-op Meter, Pedestal countdown & Server King crown
	task.spawn(function()
		while true do
			task.wait(1.0)
			HubBuilder.updatePedestalCountdown()
			local flyers: { { name: string, distance: number, chainMultiplier: number } } = {}
			for _, s in core.sessions do
				if s.activeRun ~= nil and not s.activeRun.ended then
					table.insert(flyers, {
						name = s.name,
						distance = s.activeRun.distance,
						chainMultiplier = s.activeRun.chainMultiplier,
					})
				end
			end
			HubBuilder.updateJumbotron(flyers, core.serverKingName, core.serverBestDistance)
			HubBuilder.updateCoopMeter(
				core.coopDemolitionProgress,
				core.coopDemolitionGoal,
				core.frenzy.activeUntil > os.time()
			)
		end
	end)

	local function onPlayerReady(player: Player)
		local data = ProfileStore.getSessionData(player)
		if data == nil then
			return
		end
		playersById[player.UserId] = player
		local sess = GameCore.addPlayer(core, player.UserId, player.Name, data)
		refreshHubRocketPad(player.UserId)
		refreshSocialHubVisuals()

		Telemetry.logSessionStart(
			player,
			(data.CondemnLevel :: number?) or 0,
			TrackSystem.formatTrackSummary(data.TrackLevels),
			#(data.ActiveContracts or {})
		)

		local snap = makeStateSnapshot(player.UserId)
		if snap ~= nil then
			serverEvent:FireClient(player, "StateSync", snap)
		end
		-- Notify hub of updated player/pad state
		serverEvent:FireAllClients("HubUpdated", { courseIndex = sess.courseIndex })
	end

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(function()
			for _ = 1, 40 do
				if player:GetAttribute("DataLoaded") == true then
					onPlayerReady(player)
					return
				end
				task.wait(0.25)
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		local built = builtCourses[uid]
		if built ~= nil then
			built.destroyed = true
			FieldBuilder.clearCourse(built.courseIndex)
			builtCourses[uid] = nil
		end
		GameCore.removePlayer(core, uid)
		playersById[uid] = nil
	end)

	requestStateFn.OnServerInvoke = function(player: Player)
		local snap = makeStateSnapshot(player.UserId)
		if snap == nil then
			return { ok = false, reason = "loading" }
		end
		return { ok = true, state = snap }
	end

	startRunEv.OnServerEvent:Connect(function(player: Player, payload: any)
		local isRaceReq = type(payload) == "table"
			and (payload.raceMode == "ffa" or payload.raceMode == "team_2v2")
		local openBuilds = type(payload) == "table" and payload.openBuilds == true

		-- Shared-Course Multiplayer Race start (Rows 26-30)
		local effectivePayload = if isRaceReq
			then { isCotD = false, isRace = true, openBuilds = openBuilds }
			else payload
		local ok, reason, info =
			GameCore.handleStartRun(core, player.UserId, effectivePayload, os.clock(), getUtcDate())
		if not ok or info == nil then
			serverEvent:FireClient(
				player,
				"ActionRejected",
				{ action = "StartRun", reason = reason }
			)
			return
		end
		local sess = core.sessions[player.UserId]
		if sess ~= nil and sess.activeRun ~= nil then
			if isRaceReq then
				local mode: RaceCore.RaceMode = if payload.raceMode == "team_2v2"
					then "team_2v2"
					else "ffa"
				local match = RaceCore.createMatch(
					"race_" .. tostring(sess.activeRun.seed),
					mode,
					openBuilds,
					sess.activeRun.seed,
					sess.courseIndex,
					{
						{
							userId = player.UserId,
							name = player.Name,
							levels = sess.profile.TrackLevels,
							condemnLevel = math.floor((sess.profile.CondemnLevel :: number?) or 0),
						},
					},
					os.clock()
				)
				activeRaceByUser[player.UserId] = match
				info.isRace = true
				info.raceMode = mode
				info.openBuilds = openBuilds
			else
				activeRaceByUser[player.UserId] = nil
			end
			local built = FieldBuilder.createCourseContainer(
				sess.courseIndex,
				player.UserId,
				sess.activeRun.seed
			)
			if built ~= nil then
				builtCourses[player.UserId] = built
				for segIdx, plan in sess.activeRun.segments do
					FieldBuilder.buildSegment(built, plan)
					local _ = segIdx
				end
				FieldBuilder.buildDistanceGates(built, info.gates)
			end
			Telemetry.logRunStart(
				player,
				sess.activeRun.seed,
				TrackSystem.formatTrackSummary(sess.profile.TrackLevels),
				(sess.profile.ActiveLoadoutIndex :: number?) or 1,
				sess.activeRun.isCotD,
				sess.activeRun.isLoaner
			)
		end
		serverEvent:FireClient(player, "RunStarted", info)
	end)

	flightIntentEv.OnServerEvent:Connect(function(player: Player, payload: any)
		local ok, _reason, state =
			GameCore.handleFlightIntent(core, player.UserId, payload, 1 / 30, os.clock())
		if not ok or state == nil then
			return
		end
		local sess = core.sessions[player.UserId]
		local built = builtCourses[player.UserId]
		if sess ~= nil and sess.activeRun ~= nil and built ~= nil then
			local curSeg =
				math.max(1, math.floor(sess.activeRun.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
			for segIdx, plan in sess.activeRun.segments do
				FieldBuilder.buildSegment(built, plan)
				local _ = segIdx
			end
			FieldBuilder.despawnPassedSegments(built, math.max(1, curSeg - 2))

			-- Apply swept collisions & fractures immediately to Workspace (#11, #12, #14, #18, #19)
			local ev = state.stepEvents
			if type(ev) == "table" then
				local vel = sess.activeRun.vel
				local hitDir = Vector3.new(vel[1], vel[2] + 8, vel[3])
				if type(ev.impacts) == "table" then
					for _, imp in ev.impacts do
						for _, change in imp.outcome.crackedChanges do
							FieldBuilder.applyCrackAndBreak(
								built,
								imp.segmentIndex,
								change.partId,
								change.crackState,
								hitDir
							)
						end
						serverEvent:FireClient(player, "ImpactResolved", {
							outcome = imp.outcome,
							hitPos = imp.hitPos,
							normal = imp.normal,
							isRicochet = imp.isRicochet,
							isRooftopScrape = imp.isRooftopScrape,
							rubbleGain = imp.rubbleGain,
							chainMultiplier = state.chainMultiplier,
							fuel = state.fuel,
							integrity = state.integrity,
							damageDealt = state.damageDealt,
						})
					end
				end
				if type(ev.pickups) == "table" then
					for _, pk in ev.pickups do
						FieldBuilder.removePickup(built, pk.segmentIndex, pk.id)
						serverEvent:FireClient(player, "PickupCollected", {
							id = pk.id,
							kind = pk.kind,
							applied = pk.applied,
							pos = pk.pos,
							fuel = state.fuel,
							maxFuel = state.maxFuel,
							integrity = state.integrity,
							maxIntegrity = state.maxIntegrity,
						})
					end
				end
				if ev.wallBounce ~= nil then
					serverEvent:FireClient(player, "WallBounce", ev.wallBounce)
				end
				if ev.updraftEntered == true then
					serverEvent:FireClient(player, "UpdraftBoost", { pos = state.pos })
				end
				if ev.chainDropped == true then
					serverEvent:FireClient(player, "ChainDropped", {})
				end
			end
			if type(state.contractToasts) == "table" then
				for _, toast in state.contractToasts do
					serverEvent:FireClient(player, "ContractToast", toast)
				end
			end
			flushCallouts(serverEvent)
		end
		-- Enforce Emergency Refuel disabled & stream Live Standings Pill during Races (Rows 29-30)
		local raceMatch = activeRaceByUser[player.UserId]
		if raceMatch ~= nil then
			state.awaitingContinue = false
			state.isRace = true
			local racer = raceMatch.racers[player.UserId]
			if racer ~= nil and type(state.damageDealt) == "number" then
				racer.score = math.floor(state.damageDealt)
			end
			local standings = RaceCore.getStandings(raceMatch)
			state.raceStandings = standings.individual
		end
		serverEvent:FireClient(player, "FlightTick", state)

		-- Stream to any hub spectators watching this flyer (BRIEF §6.9)
		for uid, other in core.sessions do
			if other.spectatingUserId == player.UserId then
				local specPlayer = playersById[uid]
				if specPlayer ~= nil then
					serverEvent:FireClient(specPlayer, "SpectateTick", {
						targetUserId = player.UserId,
						targetName = player.Name,
						courseIndex = if sess ~= nil then sess.courseIndex else 1,
						pos = state.pos,
						vel = state.vel,
						speed = state.speed,
						distance = state.distance,
						chainMultiplier = state.chainMultiplier,
					})
				end
			end
		end
	end)

	reportImpactEv.OnServerEvent:Connect(function(player: Player, payload: any)
		local ok, _reason, res =
			GameCore.handleReportImpact(core, player.UserId, payload, os.clock())
		if not ok or res == nil then
			return
		end
		local built = builtCourses[player.UserId]
		if built ~= nil and type(payload) == "table" and type(payload.segmentIndex) == "number" then
			for _, change in res.outcome.crackedChanges do
				FieldBuilder.applyCrackAndBreak(
					built,
					math.floor(payload.segmentIndex),
					change.partId,
					change.crackState,
					nil
				)
			end
		end
		serverEvent:FireClient(player, "ImpactResolved", res)
		-- Fix Pass 4 rows 4/7: a fatal impact ends the run here, between
		-- FlightTicks — deliver the terminal event immediately (suppressed
		-- in races) so the Emergency Refuel prompt can never be lost.
		if type(res) == "table" and res.ended == true then
			local awaiting = res.awaitingContinue == true and activeRaceByUser[player.UserId] == nil
			serverEvent:FireClient(player, "RunEnded", {
				ended = true,
				awaitingContinue = awaiting,
				endReason = res.endReason,
				distance = res.distance,
				chainMultiplier = res.chainMultiplier,
				damageDealt = res.damageDealt,
				fuel = res.fuel,
				integrity = res.integrity,
				isCotD = res.isCotD,
				isLoaner = res.isLoaner,
				modePill = res.modePill,
			})
		end
		flushCallouts(serverEvent)
	end)

	collectPickupEv.OnServerEvent:Connect(function(player: Player, payload: any)
		local ok, _kind, res =
			GameCore.handleCollectPickup(core, player.UserId, payload, os.clock())
		if ok then
			serverEvent:FireClient(player, "PickupCollected", res)
		end
	end)

	settleRunEv.OnServerEvent:Connect(function(player: Player, payload: any)
		if type(payload) == "table" and payload.abort == true then
			GameCore.handleAbortRun(core, player.UserId)
		end
		local effPayload = if type(payload) == "table" then table.clone(payload) else payload
		if type(effPayload) == "table" then
			effPayload.hasFriendBonus = countFriendsInServer(player) > 0
		end
		local ok, reason, res =
			GameCore.handleSettleRun(core, player.UserId, effPayload, os.clock(), getUtcDate())
		if not ok or res == nil then
			serverEvent:FireClient(
				player,
				"ActionRejected",
				{ action = "SettleRun", reason = reason }
			)
			return
		end
		local summary = res.summary
		local raceMatch = activeRaceByUser[player.UserId]
		if raceMatch ~= nil then
			local bonus = RaceCore.computePlacementBonus(raceMatch, player.UserId)
			if bonus > 0 then
				local sess = core.sessions[player.UserId]
				if sess ~= nil then
					sess.profile.Rubble = (sess.profile.Rubble or 0) + bonus
					summary.finalRubble = (summary.finalRubble or 0) + bonus
					res.racePlacementBonus = bonus
				end
			end
			-- FP4 row 53: first Race win of the day doubles the settled payout.
			local winSess = core.sessions[player.UserId]
			if winSess ~= nil and RaceCore.isRaceWin(raceMatch, player.UserId) then
				winSess.profile.RacesWon = math.floor((winSess.profile.RacesWon or 0) + 1)
				local claimed, fwBonus = MetaSystem.claimFirstWinOfDay(
					winSess.profile,
					getUtcDate(),
					summary.finalRubble
				)
				if claimed and fwBonus > 0 then
					summary.finalRubble = (summary.finalRubble or 0) + fwBonus
					res.firstWinBonusRubble = fwBonus
				end
			end
			activeRaceByUser[player.UserId] = nil
		end
		Telemetry.logRunEnd(
			player,
			summary.endReason,
			summary.distance,
			summary.maxChainMultiplier,
			summary.damageDealt,
			summary.finalRubble,
			summary.pickupsCollected,
			summary.tankerDropsCollected,
			summary.usedEmergencyRefuel,
			summary.isCotD
		)
		-- Update OrderedDataStore leaderboards ONLY when qualifying (BRIEF §6.6, §6.12)
		if not summary.nonQualifying then
			if summary.isCotD then
				local score = math.floor(summary.damageDealt + summary.distance * 2 + 0.5)
				updateOrderedLeaderboard("CotD_" .. getUtcDate(), player.UserId, score)
			else
				updateOrderedLeaderboard(
					"WeeklyDist_" .. getUtcWeekKey(),
					player.UserId,
					summary.distance
				)
			end
		end
		-- Award Roblox Badges for newly unlocked milestones (v2.3 Row 237; badgeId > 0)
		if type(res.newMilestones) == "table" then
			for _, ms in res.newMilestones do
				if type(ms.badgeId) == "number" and ms.badgeId > 0 then
					task.spawn(function()
						pcall(function()
							BadgeService:AwardBadge(player.UserId, ms.badgeId)
						end)
					end)
				end
			end
		end
		serverEvent:FireClient(player, "RunSettled", res)
		refreshSocialHubVisuals()
		local snap = makeStateSnapshot(player.UserId)
		if snap ~= nil then
			serverEvent:FireClient(player, "StateSync", snap)
		end
		flushCallouts(serverEvent)
	end)

	upgradeLineFn.OnServerInvoke = function(player: Player, payload: any)
		local ok, reason, res = GameCore.handleUpgradeLine(core, player.UserId, payload, os.clock())
		if ok then
			refreshHubRocketPad(player.UserId)
			Telemetry.logEconomyEvent(player, "upgrade_line", tostring(payload.lineId), res.cost)
			local snap = makeStateSnapshot(player.UserId)
			if snap ~= nil then
				serverEvent:FireClient(player, "StateSync", snap)
			end
		end
		return { ok = ok, reason = reason, data = res }
	end

	selectLoadoutFn.OnServerInvoke = function(player: Player, payload: any)
		local ok, reason, res =
			GameCore.handleSelectLoadout(core, player.UserId, payload, os.clock())
		if ok then
			local snap = makeStateSnapshot(player.UserId)
			if snap ~= nil then
				serverEvent:FireClient(player, "StateSync", snap)
			end
		end
		return { ok = ok, reason = reason, data = res }
	end

	condemnFn.OnServerInvoke = function(player: Player)
		local ok, reason, res = GameCore.handleCondemn(core, player.UserId, os.clock())
		if ok then
			refreshHubRocketPad(player.UserId)
			Telemetry.logEconomyEvent(player, "condemn", "prestige", res.condemnLevel)
			local snap = makeStateSnapshot(player.UserId)
			if snap ~= nil then
				serverEvent:FireClient(player, "StateSync", snap)
			end
		end
		return { ok = ok, reason = reason, data = res }
	end

	redeemCodeFn.OnServerInvoke = function(player: Player, payload: any)
		-- Also serves meta actions (daily login, contract reroll, equip cosmetic) without adding extra RemoteFunctions
		if type(payload) == "table" and payload.action == "claim_daily_login" then
			local ok, reason, grant =
				GameCore.handleClaimDailyLogin(core, player.UserId, os.clock(), getUtcDate())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = grant }
		elseif type(payload) == "table" and payload.action == "reroll_contract" then
			local slotIdx = if type(payload.slotIndex) == "number"
				then math.floor(payload.slotIndex)
				else 1
			local ok, reason, res = GameCore.handleRerollContract(
				core,
				player.UserId,
				slotIdx,
				os.clock(),
				getUtcDate()
			)
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "select_specialization" then
			-- FP4 rows 39/40: one active Rocket Specialization Core per loadout.
			local ok, reason, res =
				GameCore.handleSelectSpecialization(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "buy_rubble_sink" then
			-- FP4 row 47: endgame Rubble sink (Master Crate / Master cosmetics).
			local ok, reason, res =
				GameCore.handleBuyRubbleSink(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "equip_cosmetic" then
			local slot = if type(payload.slot) == "string" then payload.slot else ""
			local cid = if type(payload.cosmeticId) == "string" then payload.cosmeticId else ""
			local ok, reason, res =
				GameCore.handleEquipCosmetic(core, player.UserId, slot, cid, os.clock())
			if ok then
				refreshHubRocketPad(player.UserId)
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		end
		local ok, reason, res = GameCore.handleRedeemCode(core, player.UserId, payload, os.clock())
		if ok then
			Telemetry.logEconomyEvent(
				player,
				"redeem_code",
				tostring(payload.code),
				res.rubbleGranted
			)
			local snap = makeStateSnapshot(player.UserId)
			if snap ~= nil then
				serverEvent:FireClient(player, "StateSync", snap)
			end
		end
		return { ok = ok, reason = reason, data = res }
	end

	spectateTargetEv.OnServerEvent:Connect(function(player: Player, payload: any)
		local ok, reason, res =
			GameCore.handleSpectateTarget(core, player.UserId, payload, os.clock())
		if ok then
			Telemetry.logEconomyEvent(player, "spectate", tostring(res.targetUserId), 1)
			serverEvent:FireClient(player, "SpectateChanged", res)
		else
			serverEvent:FireClient(
				player,
				"ActionRejected",
				{ action = "SpectateTarget", reason = reason }
			)
		end
	end)

	-- MarketplaceService §8 ProcessReceipt wiring (product IDs filled at Stage 5)
	MarketplaceService.ProcessReceipt = function(
		receiptInfo: { [string]: any }
	): Enum.ProductPurchaseDecision
		local userId = receiptInfo.PlayerId :: number
		local productId = receiptInfo.ProductId :: number
		local receiptId = tostring(receiptInfo.PurchaseId)

		local matchedItemId: string? = nil
		for id, item in balance.MONETIZATION do
			if item.productId > 0 and item.productId == productId then
				matchedItemId = id
				break
			end
		end
		if matchedItemId == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local outcome =
			GameCore.handleProcessReceipt(core, userId, receiptId, matchedItemId, os.time())
		local buyer = playersById[userId]
		if outcome.granted or outcome.reason == "already_processed" then
			if outcome.triggeredFrenzy then
				HubBuilder.triggerFrenzyCelebration()
			end
			if buyer ~= nil and outcome.granted then
				local grantedItem = balance.MONETIZATION[matchedItemId :: string]
				serverEvent:FireClient(buyer, "PurchaseCompleted", {
					itemId = matchedItemId,
					itemName = if grantedItem ~= nil
						then grantedItem.name
						else tostring(matchedItemId),
					rubbleGranted = outcome.rubbleGranted,
					triggeredFrenzy = outcome.triggeredFrenzy,
					triggeredRefuel = outcome.triggeredRefuel,
				})
				Telemetry.logEconomyEvent(
					buyer,
					"purchase_" .. matchedItemId,
					receiptId,
					outcome.rubbleGranted
				)
				local snap = makeStateSnapshot(userId)
				if snap ~= nil then
					serverEvent:FireClient(buyer, "StateSync", snap)
				end
			end
			flushCallouts(serverEvent)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Heartbeat progressive unanchoring capped at 150 awake parts
	RunService.Heartbeat:Connect(function()
		for _, built in builtCourses do
			FieldBuilder.stepProgressiveUnanchor(built)
		end
	end)
end

return GameServer
