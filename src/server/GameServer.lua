--!strict
--[[
	GameServer — live server wiring for Demolition Day v2.1.

	Connects Players, ProfileStore, GameCore, FieldBuilder, Telemetry,
	OrderedDataStore leaderboards (week-keyed & day-keyed CotD),
	MarketplaceService §8 ProcessReceipt, 1-tap Hub Spectating,
	Server Callouts, and Heartbeat progressive unanchoring.
]]

local BadgeService = game:GetService("BadgeService")
local GroupService = game:GetService("GroupService")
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
local RaceDepth = require(Shared:WaitForChild("RaceDepth"))
local Telemetry = require(Shared:WaitForChild("Telemetry"))
local TrackSystem = require(Shared:WaitForChild("TrackSystem"))
local CanyonGenerator = require(Shared:WaitForChild("CanyonGenerator"))
local HubLayout = require(Shared:WaitForChild("HubLayout"))
local CosmeticShop = require(Shared:WaitForChild("CosmeticShop"))
local Retention = require(Shared:WaitForChild("Retention"))
local MobilePerf = require(Shared:WaitForChild("MobilePerf"))
local SecurityGuards = require(Shared:WaitForChild("SecurityGuards")) -- FP5 Section 14

local ProfileCore = require(script.Parent.Data.ProfileCore)
local ProfileStore = require(script.Parent.Data.ProfileStore)
local TextFilter = require(script.Parent.TextFilter)
local FieldBuilder = require(script.Parent.FieldBuilder)
local HubBuilder = require(script.Parent.HubBuilder)

local GameServer = {}

local core = GameCore.create()
local builtCourses: { [number]: FieldBuilder.BuiltCourse } = {}
local playersById: { [number]: Player? } = {}

-- FP5 Section 14 server state: pending OrderedDataStore writes drained
-- at BindToClose (item 335), race adoption counters (item 341),
-- first-run funnel dedup (item 339) and the ServerHealth sampler (338).
local pendingOrderedWrites = 0
local raceTelemetryState = Telemetry.newRaceTelemetry()
local funnelSeenByUser: { [number]: { [string]: boolean } } = {}
local healthSampler = Telemetry.newHealthSampler()
local healthLastAt = 0

local function logFunnelOnce(player: Player, step: string)
	local seen = funnelSeenByUser[player.UserId]
	if seen == nil then
		seen = {}
		funnelSeenByUser[player.UserId] = seen
	end
	if seen[step] == true then
		return
	end
	seen[step] = true
	Telemetry.logFirstRunFunnelStep(player, step)
end

-- Item 336: BadgeService awards retry with exponential backoff so a
-- Roblox API hiccup never drops a milestone badge silently.
local function awardBadgeWithRetry(userId: number, badgeId: number)
	task.spawn(function()
		SecurityGuards.withRetry(balance.SECURITY.EXPONENTIAL_BACKOFF_MAX_ATTEMPTS, function(sec)
			task.wait(sec)
		end, function()
			local okBadge = pcall(function()
				BadgeService:AwardBadge(userId, badgeId)
			end)
			return okBadge
		end)
	end)
end

-- FP5 items 255/256/268: high-frequency visuals ride one unreliable
-- remote; race break claims batch per tick into a single packet each.
local visualTelemetryEv: UnreliableRemoteEvent? = nil
local pendingRaceBreaks: { [number]: { any } } = {}
local lastRivalBroadcastAt: { [number]: number } = {}
local lastSpectateBroadcastAt: { [number]: number } = {}

local function queueRaceBreak(userId: number, ev: any)
	local q: { any } = pendingRaceBreaks[userId] or table.create(4)
	pendingRaceBreaks[userId] = q
	table.insert(q, ev)
end

local function flushRaceBreaksFor(userId: number)
	local q = pendingRaceBreaks[userId]
	if q == nil or #q == 0 then
		return
	end
	pendingRaceBreaks[userId] = nil
	local plr = playersById[userId]
	if plr ~= nil and visualTelemetryEv ~= nil then
		visualTelemetryEv:FireClient(plr, "RaceBreakBatch", MobilePerf.makeBreakBatch(q))
	end
end

local function flushAllRaceBreaks()
	local uids: { number } = table.create(4)
	for uid in pendingRaceBreaks do
		table.insert(uids, uid)
	end
	for _, uid in uids do
		flushRaceBreaksFor(uid)
	end
end
local started = false

local function getUtcDate(): string
	return os.date("!%Y-%m-%d")
end

local function getUtcWeekKey(): string
	return os.date("!%Y-W%W")
end

-- FP5 item 236: award native badges for newly earned retention badges.
-- badgeId = 0 placeholders (Creator Hub step) are skipped, never invented.
local function awardRetentionBadges(player: Player, badges: any)
	if type(badges) ~= "table" then
		return
	end
	for _, def in badges do
		local badgeId = (def :: { [string]: any }).badgeId
		if type(badgeId) == "number" and badgeId > 0 then
			awardBadgeWithRetry(player.UserId, badgeId :: number)
		end
	end
end

local function getRemotes(): Folder
	return ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

local function flushCallouts(serverEvent: RemoteEvent)
	if #core.pendingCallouts == 0 then
		return
	end
	local frenzyFired = false
	for _, callout in core.pendingCallouts do
		serverEvent:FireAllClients("ServerCallout", callout)
		if callout.kind == "frenzy_activated" or callout.kind == "coop_frenzy" then
			frenzyFired = true
		end
		if callout.kind == "coop_frenzy" then
			HubBuilder.triggerCoopEruption()
		end
	end
	table.clear(core.pendingCallouts)
	if frenzyFired then
		HubBuilder.triggerFrenzyCelebration()
	end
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
	local holo = pad:FindFirstChild("HoloRocketDisplay")
	if holo ~= nil then
		holo:Destroy()
	end
	-- FP5 item 178: equipped Launch Pad skin recolors this pilot's pad;
	-- FP5 item 194: VIP owners get gold pad trim over the hazard trim.
	local padPart = pad :: BasePart
	local padSkinId = (sess.profile.EquippedLaunchPad :: string?) or ""
	local padVis = if padSkinId ~= "" then CosmeticShop.launchPadVisual(padSkinId) else nil
	if padVis ~= nil and CosmeticShop.isOwned(sess.profile, "launch_pad", padSkinId) then
		padPart.Color = Color3.fromRGB(padVis.rgb[1], padVis.rgb[2], padVis.rgb[3])
		if padVis.material == "Neon" then
			padPart.Material = Enum.Material.Neon
		elseif padVis.material == "SmoothPlastic" then
			padPart.Material = Enum.Material.SmoothPlastic
		else
			padPart.Material = Enum.Material.Metal
		end
	end
	local vipKit = CosmeticShop.vipKit(sess.profile)
	if vipKit.ownsVip then
		local trim = padPart.Parent
		if trim ~= nil then
			local trimPart = trim:FindFirstChild("HazardTrim_" .. tostring(sess.courseIndex))
			if trimPart ~= nil and trimPart:IsA("BasePart") then
				local trimBase = trimPart :: BasePart
				trimBase.Color =
					Color3.fromRGB(vipKit.padTrimRgb[1], vipKit.padTrimRgb[2], vipKit.padTrimRgb[3])
				trimBase.Material = Enum.Material.Neon
				trimPart:SetAttribute("VipGoldTrim", true)
			end
		end
	end
	FieldBuilder.buildRocketMorphModel(
		pad,
		pad.CFrame * CFrame.new(0, 0.5, 0),
		sess.profile.TrackLevels,
		(sess.profile.EquippedSkin :: string?) or "",
		(sess.profile.CondemnLevel :: number?) or 0,
		-- FP5 item 176: Nose Art decal stamps the hub pad rocket too.
		(sess.profile.EquippedDecal :: string?) or ""
	)
	-- FP5 items 109/121: Build Archetype Label + Total Rocket Power badge
	-- plaque floating over the pad rocket so rivals read the build at a glance.
	local oldBadge = pad:FindFirstChild("PowerBadgePlaque")
	if oldBadge ~= nil then
		oldBadge:Destroy()
	end
	local levels = sess.profile.TrackLevels
	local specId = sess.profile.ActiveSpecialization :: string?
	local condemnLv = math.floor((sess.profile.CondemnLevel :: number?) or 0)
	local plaque = Instance.new("BillboardGui")
	plaque.Name = "PowerBadgePlaque"
	plaque.Size = UDim2.fromOffset(220, 72)
	plaque.StudsOffset = Vector3.new(0, 4.6, 0)
	plaque.MaxDistance = 64
	plaque.Parent = pad
	local plaqueLbl = Instance.new("TextLabel")
	plaqueLbl.Size = UDim2.fromScale(1, 1)
	plaqueLbl.BackgroundColor3 = Color3.fromRGB(20, 26, 42)
	plaqueLbl.BackgroundTransparency = 0.25
	plaqueLbl.Font = Enum.Font.FredokaOne
	plaqueLbl.Text = string.format(
		"%s\n%s\n%s",
		string.upper(TrackSystem.buildArchetypeLabel(levels, specId)),
		TrackSystem.powerBadgeText(levels, specId, condemnLv),
		-- FP5 item 194: animated VIP chat-tag prefix for VIP Pass owners.
		(if vipKit.ownsVip then "★ VIP ★ " else "")
			.. RaceDepth.ratingLabel(math.floor((sess.profile.RaceRating :: number?) or 1000))
	)
	plaqueLbl.TextColor3 = Color3.fromRGB(252, 212, 44)
	plaqueLbl.TextScaled = true
	plaqueLbl.Parent = plaque
	local plaqueCorner = Instance.new("UICorner")
	plaqueCorner.CornerRadius = UDim.new(0, 10)
	plaqueCorner.Parent = plaqueLbl
end

local function updateOrderedLeaderboard(storeName: string, userId: number, score: number)
	-- v2.3 Row 246: strict segregation so SelfTest / Studio dev-test data can never leak into live leaderboards
	if userId <= 0 or score <= 0 then
		return
	end
	-- FP4 row 306: segregation names live in ProfileCore (pure, testable).
	local effectiveStore = ProfileCore.leaderboardStoreName(storeName, RunService:IsStudio())
	pendingOrderedWrites += 1
	task.spawn(function()
		-- Item 336: pcall + exponential-backoff retry; item 335: the
		-- pending counter is drained by BindToClose at shutdown.
		local landed = SecurityGuards.withRetry(
			balance.SECURITY.EXPONENTIAL_BACKOFF_MAX_ATTEMPTS,
			function(sec)
				task.wait(sec)
			end,
			function()
				local okWrite = pcall(function()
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
				return okWrite
			end
		)
		if not landed then
			warn(
				string.format(
					"[GameServer] ordered leaderboard write failed after retries for %s in %s",
					tostring(userId),
					effectiveStore
				)
			)
		end
		pendingOrderedWrites = math.max(0, pendingOrderedWrites - 1)
	end)
end

local function friendNamesInServer(player: Player): { string }
	local names: { string } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local ok, isFriend = pcall(function()
				return player:IsFriendsWithAsync(other.UserId)
			end)
			if ok and isFriend then
				table.insert(names, other.Name)
			end
		end
	end
	return names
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

-- FP4 row 207: global CotD top-10 for the dedicated pre-launch modal.
-- Reads the day-keyed OrderedDataStore at most once per 60s (pcall
-- guarded); falls back to this server sessions when cold/unavailable.
local cotdTopCache: { date: string, at: number, entries: { { [string]: any } } } =
	{ date = "", at = 0, entries = {} }

local function cotdGlobalTop10(): { { [string]: any } }
	local today = getUtcDate()
	local nowClock = os.clock()
	if cotdTopCache.date == today and (nowClock - cotdTopCache.at) < 60 then
		return cotdTopCache.entries
	end
	local entries: { { [string]: any } } = {}
	local storeName = ProfileCore.leaderboardStoreName("CotD_" .. today, RunService:IsStudio())
	-- FP5 item 336: ordered read retries with exponential backoff
	-- (60s cache above; session fallback below on final failure).
	local okRead336 = false
	SecurityGuards.withRetry(balance.SECURITY.EXPONENTIAL_BACKOFF_MAX_ATTEMPTS, function(sec)
		task.wait(sec)
	end, function()
		entries = {}
		local ok336 = pcall(function()
			local ods = DataStoreService:GetOrderedDataStore(storeName)
			local pages = ods:GetSortedAsync(false, 10)
			local page = pages:GetCurrentPage()
			for _, row in page do
				local key = tostring(row.key or "")
				local uid = tonumber(string.match(key, "Player_(%d+)")) or 0
				local score = math.floor((row.value :: number?) or 0)
				if uid > 0 then
					local nm = "Player " .. tostring(uid)
					local sess = core.sessions[uid]
					if sess ~= nil then
						nm = sess.name
					else
						local okName, fetched = pcall(function()
							return Players:GetNameByUserId(uid)
						end)
						if okName and type(fetched) == "string" then
							nm = fetched
						end
					end
					table.insert(entries, { name = nm, score = score, distance = 0 })
				end
			end
		end)
		okRead336 = ok336
		return ok336
	end)
	local okRead = okRead336
	if not okRead or #entries == 0 then
		entries = {}
		for _, sess in core.sessions do
			local dist = math.floor((sess.profile.CotDBestDistance :: number?) or 0)
			local score = math.floor((sess.profile.CotDBestScore :: number?) or 0)
			if dist > 0 or score > 0 then
				table.insert(entries, { name = sess.name, distance = dist, score = score })
			end
		end
		table.sort(entries, function(a, b)
			return (a.score :: number) > (b.score :: number)
		end)
		while #entries > 10 do
			table.remove(entries)
		end
	end
	cotdTopCache = { date = today, at = nowClock, entries = entries }
	return entries
end

local function makeStateSnapshot(userId: number): { [string]: any }?
	local sess = core.sessions[userId]
	if sess == nil then
		return nil
	end
	-- FP5 item 238: supervisor-stamped like count at/over the goal unlocks
	-- the thank-you redeem code (never gameplay itself).
	local likeCountNow = math.floor((sess.profile.LikeGoalCount :: number?) or 0)
	if Retention.likeGoalReached(likeCountNow) then
		sess.profile.LikeGoalReached = true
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
	local hubPlayers: { { userId: number, name: string, bestDistance: number, racesWon: number } } =
		{}
	for uid, other in core.sessions do
		table.insert(hubPlayers, {
			userId = uid,
			name = other.name,
			bestDistance = if type(other.profile.BestDistance) == "number"
				then other.profile.BestDistance
				else 0,
			racesWon = if type(other.profile.RacesWon) == "number"
				then other.profile.RacesWon
				else 0,
			weeklyRaceWins = if type(other.profile.WeeklyRaceWins) == "number"
				then other.profile.WeeklyRaceWins
				else 0,
			raceRating = if type(other.profile.RaceRating) == "number"
				then other.profile.RaceRating
				else 1000,
		})
	end

	return {
		userId = userId,
		hubPlayers = hubPlayers,
		profile = sess.profile,
		courseIndex = sess.courseIndex,
		runNonce = sess.runNonce,
		morph = TrackSystem.computeMorph(
			sess.profile.TrackLevels,
			math.floor((sess.profile.CondemnLevel :: number?) or 0)
		),
		buildArchetypeLabel = TrackSystem.buildArchetypeLabel(
			sess.profile.TrackLevels,
			sess.profile.ActiveSpecialization :: string?
		),
		powerBadge = TrackSystem.powerBadgeText(
			sess.profile.TrackLevels,
			sess.profile.ActiveSpecialization :: string?,
			math.floor((sess.profile.CondemnLevel :: number?) or 0)
		),
		featuredPedestals = Monetization.getFeaturedPedestalItems(getUtcDate()),
		frenzyActiveUntil = core.frenzy.activeUntil,
		-- FP5 item 208: who bought the active Frenzy (thank-you target).
		frenzyActivatedByUserId = core.frenzy.activatedByUserId,
		frenzyActivatedByName = core.frenzy.activatedByName,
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
		raceLobby = GameCore.getRaceLobbySnapshot(core, userId, os.clock()),
		racePadStatus = GameCore.getRacePadStatus(core, os.clock()),
		raceRating = math.floor((sess.profile.RaceRating :: number?) or 1000),
		raceDivisionLabel = RaceDepth.ratingLabel(
			math.floor((sess.profile.RaceRating :: number?) or 1000)
		),
		weeklyRaceWins = math.floor((sess.profile.WeeklyRaceWins :: number?) or 0),
		dailyLoginAvailable = sess.profile.LastDailyLoginDate ~= getUtcDate(),
		-- FP5 items 230/244: Daily Course event name/pilots/percentile and
		-- the Session Goal nudge, rendered by the hub surfaces.
		cotdEventName = Retention.dailyCourseName(getUtcDate()),
		cotdPilotsToday = GameCore.cotdPilotsTodayCount(core, getUtcDate()),
		cotdPercentileText = GameCore.cotdPercentileTextFor(core, userId, getUtcDate()),
		sessionGoalText = if Retention.sessionGoal(sess.profile) ~= nil
			then (Retention.sessionGoal(sess.profile) :: Retention.SessionGoal).text
			else "",
		likeGoalCount = likeCountNow,
		-- FP4 row 207: Daily Course modal data (seed, date, global top 10).
		cotdDate = getUtcDate(),
		cotdSeed = CanyonGenerator.dailySeedForDate(getUtcDate()),
		cotdTop10 = cotdGlobalTop10(),
		stats = TrackSystem.computeStats(
			sess.profile.TrackLevels,
			sess.profile.ActiveSpecialization :: string?,
			math.floor((sess.profile.CondemnLevel :: number?) or 0)
		),
		friendsInServer = if playersById[userId] ~= nil
			then countFriendsInServer(playersById[userId] :: Player)
			else 0,
		friendInServerNames = if playersById[userId] ~= nil
			then friendNamesInServer(playersById[userId] :: Player)
			else {},
	}
end

local function buildRaceCourseForUser(userId: number)
	local sess = core.sessions[userId]
	local match = GameCore.getRaceMatchForUser(core, userId)
	if sess == nil or match == nil then
		return
	end
	local built = FieldBuilder.createCourseContainer(sess.courseIndex, userId, match.seed)
	if built == nil then
		return
	end
	builtCourses[userId] = built
	for segIdx = 1, 14 do
		FieldBuilder.buildSegment(built, RaceCore.ensureMatchSegment(match, segIdx))
	end
	FieldBuilder.buildRaceFinishArch(built, match.finishDistance, match.kind, match.mode)
end

function GameServer.start()
	if started then
		return
	end
	started = true

	FieldBuilder.ensureCollisionGroups()

	local function hubCondemnMap(): { [number]: number }
		local map: { [number]: number } = {}
		for uidMap, sMap in core.sessions do
			map[uidMap] = math.floor((sMap.profile.CondemnLevel :: number?) or 0)
		end
		return map
	end

	local function hubCotdTopDistance(): number
		local top = 0
		for _, sTop in core.sessions do
			local d = if type(sTop.profile.CotDBestDistance) == "number"
				then sTop.profile.CotDBestDistance
				else 0
			if d > top then
				top = d
			end
		end
		return top
	end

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
				racesWon = if type(s.profile.RacesWon) == "number" then s.profile.RacesWon else 0,
				weeklyRaceWins = if type(s.profile.WeeklyRaceWins) == "number"
					then s.profile.WeeklyRaceWins
					else 0,
				raceRating = if type(s.profile.RaceRating) == "number"
					then s.profile.RaceRating
					else 1000,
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
		HubBuilder.updateServerKingCrown(topKingUid, hubCondemnMap())
		HubBuilder.updateCotDArchway(hubCotdTopDistance())
		local dailyAny = false
		for _, sDaily in core.sessions do
			if sDaily.profile.LastDailyLoginDate ~= getUtcDate() then
				dailyAny = true
				break
			end
		end
		HubBuilder.setDailyChestReady(dailyAny)
		HubBuilder.updateCoopMeter(
			core.coopDemolitionProgress,
			core.coopDemolitionGoal,
			core.frenzy.activeUntil > os.time()
		)
		HubBuilder.updateJumbotron(
			flyers,
			core.serverKingName,
			core.serverBestDistance,
			core.recentBigRuns
		)
		HubBuilder.updateDemolitionBlimp(core.serverKingName)
		HubBuilder.updatePedestalCountdown()
	end

	local remotes = getRemotes()
	local requestStateFn = remotes:WaitForChild("RequestState") :: RemoteFunction
	local startRunEv = remotes:WaitForChild("StartRun") :: RemoteEvent
	local flightIntentEv = remotes:WaitForChild("FlightIntent") :: UnreliableRemoteEvent -- FP5 items 254/255
	local reportImpactEv = remotes:WaitForChild("ReportImpact") :: RemoteEvent
	local collectPickupEv = remotes:WaitForChild("CollectPickup") :: RemoteEvent
	local settleRunEv = remotes:WaitForChild("SettleRun") :: RemoteEvent
	local upgradeLineFn = remotes:WaitForChild("UpgradeLine") :: RemoteFunction
	local selectLoadoutFn = remotes:WaitForChild("SelectLoadout") :: RemoteFunction
	local condemnFn = remotes:WaitForChild("Condemn") :: RemoteFunction
	local redeemCodeFn = remotes:WaitForChild("RedeemCode") :: RemoteFunction
	local spectateTargetEv = remotes:WaitForChild("SpectateTarget") :: RemoteEvent
	local serverEvent = remotes:WaitForChild("ServerEvent") :: RemoteEvent
	visualTelemetryEv = remotes:WaitForChild("VisualTelemetry") :: UnreliableRemoteEvent

	-- Build physical 3D Social Hub (v2.3 daylight complex, Launch Pads, Podium, Archways, Race Pad, Pedestals)
	HubBuilder.ensureSocialHub(function(plr: Player)
		-- CotD 3D Archway ProximityPrompt launches daily course directly
		local ok, _reason, info =
			GameCore.handleStartRun(core, plr.UserId, { isCotD = true }, os.clock(), getUtcDate())
		if ok and info ~= nil then
			local s = core.sessions[plr.UserId]
			if s ~= nil and s.activeRun ~= nil then
				HubBuilder.triggerPadTakeoff(s.courseIndex)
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
		local okQ, _reasonQ, resQ = GameCore.handleQueueRace(
			core,
			plr.UserId,
			{ raceMode = "ffa", openBuilds = false, autoBackfill = true, raceKind = "sprint" },
			os.clock(),
			getUtcDate()
		)
		if okQ and resQ ~= nil and #resQ.started > 0 then
			for _, entry in resQ.started do
				local startedPlayer = playersById[entry.userId]
				if startedPlayer ~= nil then
					buildRaceCourseForUser(entry.userId)
					serverEvent:FireClient(startedPlayer, "RunStarted", entry.info)
				end
			end
		else
			serverEvent:FireClient(plr, "RaceQueued", {})
			serverEvent:FireClient(plr, "OpenHubDrawer", { drawer = "races" })
		end
		flushCallouts(serverEvent)
	end, function(plr: Player, pedestalIndex: number)
		serverEvent:FireClient(plr, "OpenHubDrawer", {
			drawer = "shop",
			pedestalIndex = pedestalIndex,
		})
	end, function(plr: Player)
		-- v2.3 Row 46: Launch Pad ProximityPrompt launches normal run directly
		local sessBeforePad = core.sessions[plr.UserId]
		local runsBeforePad = if sessBeforePad ~= nil
			then math.floor((sessBeforePad.profile.LifetimeRuns :: number?) or 0)
			else 0
		local ok, _reason, info =
			GameCore.handleStartRun(core, plr.UserId, { isCotD = false }, os.clock(), getUtcDate())
		if ok and info ~= nil then
			local s = core.sessions[plr.UserId]
			if s ~= nil and s.activeRun ~= nil then
				HubBuilder.triggerPadTakeoff(s.courseIndex)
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
			local padRun339 = if s ~= nil then s.activeRun else nil
			if padRun339 ~= nil and padRun339.isFirstRun == true then
				logFunnelOnce(plr, "StartedRun1")
			elseif padRun339 ~= nil and runsBeforePad == 1 and not padRun339.isCotD then
				logFunnelOnce(plr, "StartedRun2")
			end
			serverEvent:FireClient(plr, "RunStarted", info)
		end
	end, function(plr: Player)
		-- Row 143: stepping into the hangar bay opens the Rocket Garage.
		serverEvent:FireClient(plr, "OpenGarage", {})
	end, function(plr: Player)
		-- Row 148: the codes kiosk opens the redeem drawer.
		serverEvent:FireClient(plr, "OpenCodes", {})
	end, function(plr: Player)
		-- Row 147: the daily chest claims the streak reward in place.
		local okDaily, _reasonDaily, grantDaily =
			GameCore.handleClaimDailyLogin(core, plr.UserId, os.clock(), getUtcDate())
		if okDaily and grantDaily ~= nil then
			local msg = string.format("DAILY REWARD! Day %d claimed!", grantDaily.day)
			if grantDaily.cosmeticId ~= nil then
				msg = "DAILY REWARD! APEX CARBON SKIN UNLOCKED!"
			end
			serverEvent:FireClient(
				plr,
				"ServerCallout",
				{ message = msg, actorUserId = plr.UserId }
			)
			local snapDaily = makeStateSnapshot(plr.UserId)
			if snapDaily ~= nil then
				serverEvent:FireClient(plr, "StateSync", snapDaily)
			end
			HubBuilder.setDailyChestReady(false)
		else
			serverEvent:FireClient(plr, "ServerCallout", {
				message = "Daily reward already claimed today!",
				actorUserId = plr.UserId,
			})
		end
	end, function(plr: Player, padIndex: number)
		-- FP5 item 161: Rocket Inspection — show the exact build of the
		-- pilot on that pad and copy their style (equips only cosmetics
		-- the inspector already owns; the equip handler validates).
		local ownerSess: GameCore.PlayerSession? = nil
		for uidOwn, sOwn in core.sessions do
			if sOwn.courseIndex == padIndex and uidOwn ~= plr.UserId then
				ownerSess = sOwn
				break
			end
		end
		if ownerSess == nil then
			serverEvent:FireClient(plr, "ServerCallout", {
				message = string.format(
					"Pad %02d is empty — no rocket to inspect yet!",
					padIndex
				),
				actorUserId = plr.UserId,
			})
			return
		end
		local own = ownerSess :: GameCore.PlayerSession
		local ownCondemn = math.floor((own.profile.CondemnLevel :: number?) or 0)
		local label = HubLayout.inspectionLabel(
			own.name,
			TrackSystem.buildArchetypeLabel(
				own.profile.TrackLevels,
				own.profile.ActiveSpecialization :: string?
			),
			TrackSystem.totalPowerScore(
				own.profile.TrackLevels,
				own.profile.ActiveSpecialization :: string?,
				ownCondemn
			),
			ownCondemn
		)
		local copied = 0
		for _, styleSlot in
			{
				{ slot = "skin", field = "EquippedSkin" },
				{ slot = "trail", field = "EquippedTrail" },
				{ slot = "shatter_fx", field = "EquippedShatterFX" },
				{ slot = "audio_fx", field = "EquippedAudioFX" },
			}
		do
			local cid = own.profile[styleSlot.field]
			if type(cid) == "string" and cid ~= "" then
				local okCopy, _reasonCopy, _resCopy =
					GameCore.handleEquipCosmetic(core, plr.UserId, styleSlot.slot, cid, os.clock())
				if okCopy then
					copied += 1
				end
			end
		end
		serverEvent:FireClient(plr, "ServerCallout", {
			message = label .. string.format(" — STYLE COPIED (%d ITEMS)", copied),
			actorUserId = plr.UserId,
		})
		if copied > 0 then
			refreshHubRocketPad(plr.UserId)
			local snapCopy = makeStateSnapshot(plr.UserId)
			if snapCopy ~= nil then
				serverEvent:FireClient(plr, "StateSync", snapCopy)
			end
		end
	end, function(plr: Player)
		-- FP5 item 152: the Mini-Dummy boings back (pure hub joy).
		serverEvent:FireClient(plr, "ServerCallout", {
			message = "BOOP! The cardboard dummy boings right back!",
			actorUserId = plr.UserId,
		})
	end, function(plr: Player)
		-- FP5 item 160: the Contracts Mission Board opens the drawer.
		serverEvent:FireClient(plr, "OpenHubDrawer", { drawer = "contracts" })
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
			HubBuilder.updateJumbotron(
				flyers,
				core.serverKingName,
				core.serverBestDistance,
				core.recentBigRuns
			)
			HubBuilder.updateDemolitionBlimp(core.serverKingName)
			HubBuilder.updateCoopMeter(
				core.coopDemolitionProgress,
				core.coopDemolitionGoal,
				core.frenzy.activeUntil > os.time()
			)
			HubBuilder.updateRacePad(GameCore.getRacePadStatus(core, os.clock()))
			HubBuilder.updateServerKingCrown(core.serverKingUserId, hubCondemnMap())
			HubBuilder.updateCotDArchway(hubCotdTopDistance())
			local lobbyStarts = GameCore.tickRaceLobbies(core, os.clock())
			for _, entry in lobbyStarts do
				local startedPlayer = playersById[entry.userId]
				if startedPlayer ~= nil then
					buildRaceCourseForUser(entry.userId)
					serverEvent:FireClient(startedPlayer, "RunStarted", entry.info)
				end
			end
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
		-- FP5 item 339: first funnel step.
		logFunnelOnce(player, "Joined")
		-- FP5 items 233/247/249: comeback boost, friend-beat toast (friends
		-- currently in this server whose best beat my last-seen baseline),
		-- and D1/D7 cohort outcome logging. All evaluated BEFORE the
		-- last-seen stamp re-anchors the baselines to this join.
		if data.FirstSeenDate == "" then
			data.FirstSeenDate = getUtcDate()
		end
		local comebackGranted, _comebackExpiry = MetaSystem.claimComebackBonus(data, os.time())
		if comebackGranted then
			serverEvent:FireClient(player, "ServerCallout", {
				message = "Welcome Back! Free 10-Min 2x Rubble Boost!",
				actorUserId = player.UserId,
			})
		end
		for otherUid, otherSess in core.sessions do
			if otherUid ~= player.UserId then
				local okFriend, isFriend = pcall(function()
					return player:IsFriendsWithAsync(otherUid)
				end)
				if okFriend and isFriend == true then
					local friendBest = math.floor((otherSess.profile.BestDistance :: number?) or 0)
					MetaSystem.markFriendBeat(data, otherUid, otherSess.name, friendBest)
				end
			end
		end
		if type(data.PendingFriendBeatToast) == "string" and data.PendingFriendBeatToast ~= "" then
			serverEvent:FireClient(player, "ServerCallout", {
				message = data.PendingFriendBeatToast,
				actorUserId = player.UserId,
			})
			MetaSystem.clearPendingFriendBeat(data)
		end
		Telemetry.logRetentionCohorts(player, Retention.cohortOutcomes(data))
		MetaSystem.stampLastSeen(data, os.time())

		local snap = makeStateSnapshot(player.UserId)
		if snap ~= nil then
			serverEvent:FireClient(player, "StateSync", snap)
		end
		-- FP5 items 213/224: verify owned Game Passes live on join and
		-- announce any newly applied pass with a restored toast.
		task.spawn(function()
			local anyApplied213 = false
			for passId213, passItem213 in balance.MONETIZATION do
				if passItem213.kind == "gamepass" and passItem213.productId > 0 then
					local okOwn213 = false
					local owns213: any = nil
					SecurityGuards.withRetry(
						balance.SECURITY.EXPONENTIAL_BACKOFF_MAX_ATTEMPTS,
						function(sec)
							task.wait(sec)
						end,
						function()
							okOwn213, owns213 = pcall(function()
								return MarketplaceService:UserOwnsGamePassAsync(
									player,
									passItem213.productId
								)
							end)
							-- Definitive non-ownership is not a transient failure:
							-- retry only when the call itself errored.
							return okOwn213
						end
					)
					if okOwn213 and owns213 == true then
						local applied213 =
							GameCore.applyOwnedGamePass(core, player.UserId, passId213)
						if applied213 then
							anyApplied213 = true
							serverEvent:FireClient(player, "PurchaseRestored", {
								itemId = passId213,
								itemName = passItem213.name,
							})
						end
					end
				end
			end
			if anyApplied213 then
				refreshHubRocketPad(player.UserId)
				local snap213 = makeStateSnapshot(player.UserId)
				if snap213 ~= nil then
					serverEvent:FireClient(player, "StateSync", snap213)
				end
			end
		end)
		-- Notify hub of updated player/pad state
		serverEvent:FireAllClients("HubUpdated", { courseIndex = sess.courseIndex })
	end

	Players.PlayerAdded:Connect(function(player: Player)
		-- FP5 item 251: pre-warm the SegmentPool at client join.
		FieldBuilder.prewarmSegmentPool()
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
		pendingRaceBreaks[uid] = nil
		lastRivalBroadcastAt[uid] = nil
		lastSpectateBroadcastAt[uid] = nil
		funnelSeenByUser[uid] = nil
		local built = builtCourses[uid]
		if built ~= nil then
			built.destroyed = true
			FieldBuilder.clearCourse(built.courseIndex)
			builtCourses[uid] = nil
		end
		local leavingSess = core.sessions[uid]
		GameCore.removePlayer(core, uid)
		if leavingSess ~= nil then
			HubBuilder.clearPadRocket(leavingSess.courseIndex)
		end
		playersById[uid] = nil
	end)

	requestStateFn.OnServerInvoke = function(player: Player)
		local snap = makeStateSnapshot(player.UserId)
		if snap == nil then
			return { ok = false, reason = "loading" }
		end
		return { ok = true, state = snap }
	end

	-- FP4 Section 3: race starts go through the lobby queue (bots backfill),
	-- rematches re-queue the previous roster; solo/CotD starts are unchanged.
	local function fireRaceStarted(entry: { userId: number, info: { [string]: any } })
		local targetPlayer = playersById[entry.userId]
		local targetSess = core.sessions[entry.userId]
		if targetPlayer ~= nil and targetSess ~= nil and targetSess.activeRun ~= nil then
			buildRaceCourseForUser(entry.userId)
			Telemetry.logRunStart(
				targetPlayer,
				targetSess.activeRun.seed,
				TrackSystem.formatTrackSummary(targetSess.profile.TrackLevels),
				(targetSess.profile.ActiveLoadoutIndex :: number?) or 1,
				targetSess.activeRun.isCotD,
				targetSess.activeRun.isLoaner
			)
		end
		if targetPlayer ~= nil then
			serverEvent:FireClient(targetPlayer, "RunStarted", entry.info)
		end
	end

	startRunEv.OnServerEvent:Connect(function(player: Player, payload: any)
		local isRaceReq = type(payload) == "table"
			and (
				payload.raceMode == "ffa"
				or payload.raceMode == "team_2v2"
				or payload.raceMode == "bot_practice"
				or payload.raceRematch == true
			)
		if isRaceReq then
			local okQ: boolean
			local reasonQ: string
			local resQ: any
			if payload.raceRematch == true then
				okQ, reasonQ, resQ = GameCore.handleRaceRematch(
					core,
					player.UserId,
					payload,
					os.clock(),
					getUtcDate()
				)
			else
				okQ, reasonQ, resQ =
					GameCore.handleQueueRace(core, player.UserId, payload, os.clock(), getUtcDate())
			end
			if not okQ or resQ == nil then
				serverEvent:FireClient(
					player,
					"ActionRejected",
					{ action = "StartRun", reason = reasonQ }
				)
				return
			end
			-- FP5 item 341: race adoption counters.
			do
				local botsFilled341 = false
				for _, entry341 in resQ.started do
					local racers341 = entry341.info.racers
					if type(racers341) == "table" then
						for _, racer341 in racers341 do
							if racer341.isBot == true then
								botsFilled341 = true
								break
							end
						end
					end
					if botsFilled341 then
						break
					end
				end
				Telemetry.noteRaceQueueStart(raceTelemetryState, botsFilled341)
				if payload.raceRematch == true then
					Telemetry.noteRaceRematch(raceTelemetryState)
				end
			end
			for _, entry in resQ.started do
				fireRaceStarted(entry)
			end
			if #resQ.started == 0 then
				serverEvent:FireClient(
					player,
					"RaceQueued",
					if payload.raceRematch == true then resQ else (resQ.lobby or {})
				)
				local snapQ = makeStateSnapshot(player.UserId)
				if snapQ ~= nil then
					serverEvent:FireClient(player, "StateSync", snapQ)
				end
			end
			flushCallouts(serverEvent)
			return
		end
		local sessBefore339 = core.sessions[player.UserId]
		local runsBefore339 = if sessBefore339 ~= nil
			then math.floor((sessBefore339.profile.LifetimeRuns :: number?) or 0)
			else 0
		local ok, reason, info =
			GameCore.handleStartRun(core, player.UserId, payload, os.clock(), getUtcDate())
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
			-- FP4 row 324: breadcrumb before segment generation (section 6.13).
			Telemetry.logErrorBreadcrumb(
				player,
				"segment_generation",
				tostring(sess.activeRun.seed)
			)
			HubBuilder.triggerPadTakeoff(sess.courseIndex)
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
			-- FP5 item 339: StartedRun1 / StartedRun2 funnel steps.
			if info.isFirstRun == true then
				logFunnelOnce(player, "StartedRun1")
			elseif runsBefore339 == 1 and not sess.activeRun.isCotD then
				logFunnelOnce(player, "StartedRun2")
			end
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
			local flightMatch = GameCore.getRaceMatchForUser(core, player.UserId)
			if flightMatch ~= nil then
				for segIdx = 1, curSeg + 6 do
					FieldBuilder.buildSegment(
						built,
						RaceCore.ensureMatchSegment(flightMatch, segIdx)
					)
				end
			else
				for segIdx, plan in sess.activeRun.segments do
					FieldBuilder.buildSegment(built, plan)
					local _ = segIdx
				end
			end
			FieldBuilder.despawnPassedSegments(built, math.max(1, curSeg - 2))

			-- Apply swept collisions & fractures immediately to Workspace (#11, #12, #14, #18, #19)
			local ev = state.stepEvents
			if type(ev) == "table" then
				local vel = sess.activeRun.vel
				local hitDir = Vector3.new(vel[1], vel[2] + 8, vel[3])
				if type(ev.impacts) == "table" then
					for _, imp in ev.impacts do
						-- FP5 item 56: cascade parts hang (support-snap) in the builder.
						local cascadeSet: { [string]: boolean } = {}
						if imp.outcome.cascadeBrokenIds ~= nil then
							for _, cascadeId in imp.outcome.cascadeBrokenIds :: { string } do
								cascadeSet[cascadeId] = true
							end
						end
						for _, change in imp.outcome.crackedChanges do
							FieldBuilder.applyCrackAndBreak(
								built,
								imp.segmentIndex,
								change.partId,
								change.crackState,
								hitDir,
								cascadeSet[change.partId] == true
							)
						end
						-- FP5 item 59: propane shockwave shoves airborne debris.
						if imp.outcome.detonatedExplosive == true then
							FieldBuilder.pushDebrisFromExplosion(built, imp.hitPos, 30)
						end
						serverEvent:FireClient(player, "ImpactResolved", {
							outcome = imp.outcome,
							hitPos = imp.hitPos,
							normal = imp.normal,
							isRicochet = imp.isRicochet,
							isRooftopScrape = imp.isRooftopScrape,
							bankText = imp.bankText,
							bankMultiplier = imp.bankMultiplier,
							isRoofSkip = imp.isRoofSkip,
							usedCorePierce = imp.usedCorePierce,
							usedAirBrakePrecision = imp.usedAirBrakePrecision,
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
							clutchSave = pk.clutchSave,
							reignition = pk.reignition,
						})
					end
				end
				-- FP5 item 339: first glass broken on the teaching run.
				if sess.activeRun.isFirstRun == true and sess.activeRun.glassBroken > 0 then
					logFunnelOnce(player, "HitFirstGlass")
				end
				if ev.wallBounce ~= nil then
					serverEvent:FireClient(player, "WallBounce", ev.wallBounce)
				end
				if ev.updraftEntered == true then
					serverEvent:FireClient(player, "UpdraftBoost", { pos = state.pos })
				end
				if type(ev.skyBonus) == "table" then
					FieldBuilder.removeSkyRing(built, ev.skyBonus.segmentIndex)
					serverEvent:FireClient(player, "SkyBonusCollected", ev.skyBonus)
				end
				if ev.chainDropped == true then
					serverEvent:FireClient(player, "ChainDropped", {})
				end
				-- FP5 Section 2: launch boost, updraft slingshot, near-miss.
				if ev.launchBoost == true then
					serverEvent:FireClient(player, "LaunchBoost", {})
				end
				if ev.updraftSlingshot == true then
					serverEvent:FireClient(player, "UpdraftSlingshot", {})
				end
				-- FP5 item 105: Ablative Plating recharge chime + shield pop.
				if ev.ablativeRecharged == true then
					serverEvent:FireClient(player, "AblativeRecharged", {})
				end
				if type(ev.nearMiss) == "table" then
					serverEvent:FireClient(player, "NearMiss", ev.nearMiss)
				end
				-- FP5 item 278: high-speed close skim fires the Doppler whoosh.
				if type(ev.dopplerWhoosh) == "table" then
					serverEvent:FireClient(player, "DopplerWhoosh", ev.dopplerWhoosh)
				end
				-- FP5 item 66: IGNITION BURN ticks behind the rocket.
				if type(ev.burnTicks) == "table" then
					for _, burnTick in ev.burnTicks :: { any } do
						serverEvent:FireClient(player, "BurnTick", burnTick)
					end
				end
			end
			if type(state.raceOrbClaims) == "table" and built ~= nil then
				for _, orbClaim in state.raceOrbClaims do
					if type(orbClaim) == "table" and type(orbClaim.orbId) == "string" then
						FieldBuilder.removeWreckRefillOrb(built, orbClaim.orbId)
					end
				end
			end
			if type(state.contractToasts) == "table" then
				for _, toast in state.contractToasts do
					serverEvent:FireClient(player, "ContractToast", toast)
				end
			end
			if type(state.raceClaimEvents) == "table" then
				local claimMatch = GameCore.getRaceMatchForUser(core, player.UserId)
				if claimMatch ~= nil then
					for _, claimEv in state.raceClaimEvents do
						if claimEv.kind == "claim" then
							-- FP4 row 66: glowing refill orb in the claimer's own
							-- course too (removed below if they already drank it).
							if claimEv.orbKind ~= nil and built ~= nil then
								FieldBuilder.buildWreckRefillOrb(
									built,
									claimEv.pos,
									tostring(claimEv.orbKind),
									claimEv.orbId
								)
							end
							for _, otherUid in claimMatch.racerOrder do
								if otherUid ~= player.UserId then
									local otherBuilt = builtCourses[otherUid]
									if otherBuilt ~= nil then
										FieldBuilder.applyCrackAndBreak(
											otherBuilt,
											claimEv.segmentIndex,
											claimEv.partId,
											3,
											nil
										)
										if claimEv.orbKind ~= nil then
											FieldBuilder.buildWreckRefillOrb(
												otherBuilt,
												claimEv.pos,
												tostring(claimEv.orbKind),
												claimEv.orbId
											)
										end
									end
									local otherPlayer = playersById[otherUid]
									if otherPlayer ~= nil then
										queueRaceBreak(otherUid, claimEv)
									end
								end
							end
						end
					end
				end
			end
			flushCallouts(serverEvent)
		end
		-- FP5 item 256: rival transforms ride at 15 Hz max; clients
		-- extrapolate with velocity lead between updates.
		if state.raceRivals ~= nil then
			local nowRival = os.clock()
			if MobilePerf.rivalBroadcastDue(nowRival, lastRivalBroadcastAt[player.UserId] or 0) then
				lastRivalBroadcastAt[player.UserId] = nowRival
			else
				state.raceRivals = nil
			end
		end
		flushAllRaceBreaks()
		serverEvent:FireClient(player, "FlightTick", state)

		-- Stream to any hub spectators watching this flyer (BRIEF §6.9)
		for uid, other in core.sessions do
			if other.spectatingUserId == player.UserId then
				local specPlayer = playersById[uid]
				if specPlayer ~= nil and visualTelemetryEv ~= nil then
					visualTelemetryEv:FireClient(specPlayer, "SpectateTick", {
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
			local reportCascadeSet: { [string]: boolean } = {}
			if res.outcome.cascadeBrokenIds ~= nil then
				for _, cascadeIdRep in res.outcome.cascadeBrokenIds :: { string } do
					reportCascadeSet[cascadeIdRep] = true
				end
			end
			for _, change in res.outcome.crackedChanges do
				FieldBuilder.applyCrackAndBreak(
					built,
					math.floor(payload.segmentIndex),
					change.partId,
					change.crackState,
					nil,
					reportCascadeSet[change.partId] == true
				)
			end
		end
		serverEvent:FireClient(player, "ImpactResolved", res)
		if type(res.raceClaimEvents) == "table" then
			local claimMatchRep = GameCore.getRaceMatchForUser(core, player.UserId)
			if claimMatchRep ~= nil then
				for _, claimEvRep in res.raceClaimEvents do
					if claimEvRep.kind == "claim" then
						if claimEvRep.orbKind ~= nil and built ~= nil then
							FieldBuilder.buildWreckRefillOrb(
								built,
								claimEvRep.pos,
								tostring(claimEvRep.orbKind),
								claimEvRep.orbId
							)
						end
						for _, otherUidRep in claimMatchRep.racerOrder do
							if otherUidRep ~= player.UserId then
								local otherBuiltRep = builtCourses[otherUidRep]
								if otherBuiltRep ~= nil then
									FieldBuilder.applyCrackAndBreak(
										otherBuiltRep,
										claimEvRep.segmentIndex,
										claimEvRep.partId,
										3,
										nil
									)
									if claimEvRep.orbKind ~= nil then
										FieldBuilder.buildWreckRefillOrb(
											otherBuiltRep,
											claimEvRep.pos,
											tostring(claimEvRep.orbKind),
											claimEvRep.orbId
										)
									end
								end
								local otherPlayerRep = playersById[otherUidRep]
								if otherPlayerRep ~= nil then
									queueRaceBreak(otherUidRep, claimEvRep)
								end
							end
						end
					end
				end
			end
		end
		-- Fix Pass 4 rows 4/7: a fatal impact ends the run here, between
		-- FlightTicks — deliver the terminal event immediately (suppressed
		-- in races) so the Emergency Refuel prompt can never be lost.
		if type(res) == "table" and res.ended == true then
			local awaiting = res.awaitingContinue == true and res.isRace ~= true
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

	local function settlePlayerRun(player: Player, payload: any)
		if type(payload) == "table" and payload.abort == true then
			GameCore.handleAbortRun(core, player.UserId, os.clock())
		end
		local raceMatchSettlePre = GameCore.getRaceMatchForUser(core, player.UserId)
		local effPayload = if type(payload) == "table" then table.clone(payload) else payload
		if type(effPayload) == "table" then
			effPayload.hasFriendBonus = countFriendsInServer(player) > 0
		end
		local ok, reason, res =
			GameCore.handleSettleRun(core, player.UserId, effPayload, os.clock(), getUtcDate())
		if ok and res ~= nil and res.spectateRemaining == true then
			local specStateNow = GameCore.getRaceSpectateState(core, player.UserId)
			if specStateNow ~= nil then
				serverEvent:FireClient(player, "RaceSpectate", specStateNow)
			end
			return
		end
		if not ok or res == nil then
			serverEvent:FireClient(
				player,
				"ActionRejected",
				{ action = "SettleRun", reason = reason }
			)
			return
		end
		local summary = res.summary
		-- FP4 Section 3: placement + streak bonuses already folded into
		-- finalRubble by GameCore; here the FIRST WIN OF THE DAY race bonus
		-- (row 53) and the all-time Race Wins leaderboard update land.
		if raceMatchSettlePre ~= nil then
			local winSess = core.sessions[player.UserId]
			if winSess ~= nil and RaceCore.isRaceWin(raceMatchSettlePre, player.UserId) then
				local claimed, fwBonus = MetaSystem.claimFirstWinOfDay(
					winSess.profile,
					getUtcDate(),
					summary.finalRubble
				)
				if claimed and fwBonus > 0 then
					summary.finalRubble = (summary.finalRubble or 0) + fwBonus
					res.firstWinBonusRubble = fwBonus
				end
				updateOrderedLeaderboard(
					"RaceWinsAllTime",
					player.UserId,
					math.floor((winSess.profile.RacesWon :: number?) or 0)
				)
				updateOrderedLeaderboard(
					"WeeklyRaceWins_" .. RaceDepth.weekKeyForDate(getUtcDate()),
					player.UserId,
					math.floor((winSess.profile.WeeklyRaceWins :: number?) or 0)
				)
			end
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
			summary.isCotD,
			summary.airBrakeUsageSeconds,
			summary.overheatCount
		)
		-- FP5 item 340: per-run Air-Brake/Fuel telemetry row.
		Telemetry.logAirBrakeFuelTelemetry(
			player,
			summary.airBrakeUsageSeconds or 0,
			summary.overheatCount or 0,
			summary.endReason
		)
		-- FP5 item 339: FinishedRun1 funnel step.
		if summary.isFirstRun == true then
			logFunnelOnce(player, "FinishedRun1")
		end
		-- FP5 item 341: race completion adoption snapshot.
		if raceMatchSettlePre ~= nil then
			Telemetry.noteRaceCompletion(raceTelemetryState)
			Telemetry.logRaceAdoption(player, raceTelemetryState)
		end
		-- FP4 row 322: perf-window breadcrumb (Creator Analytics evidence).
		do
			local perfSess = core.sessions[player.UserId]
			if perfSess ~= nil and perfSess.fpsSamplesCount > 0 then
				Telemetry.logErrorBreadcrumb(
					player,
					"perf_window",
					string.format(
						"avg=%.1f min=%.0f samples=%d",
						perfSess.fpsSum / perfSess.fpsSamplesCount,
						perfSess.fpsMin,
						perfSess.fpsSamplesCount
					)
				)
			end
		end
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
					awardBadgeWithRetry(player.UserId, ms.badgeId)
				end
			end
		end
		-- FP5 item 236: native badges earned by this settle.
		awardRetentionBadges(player, res.newBadges)
		serverEvent:FireClient(player, "RunSettled", res)
		-- FP5 item 163: fireworks over the pad on a new Personal Best.
		if res.isNewPB == true then
			local pbSess = core.sessions[player.UserId]
			if pbSess ~= nil then
				HubBuilder.triggerPadCelebration(pbSess.courseIndex)
			end
		end
		refreshHubRocketPad(player.UserId)
		refreshSocialHubVisuals()
		local snap = makeStateSnapshot(player.UserId)
		if snap ~= nil then
			serverEvent:FireClient(player, "StateSync", snap)
		end
		flushCallouts(serverEvent)
	end

	settleRunEv.OnServerEvent:Connect(function(player: Player, payload: any)
		settlePlayerRun(player, payload)
	end)

	upgradeLineFn.OnServerInvoke = function(player: Player, payload: any)
		local upSess = core.sessions[player.UserId]
		local wasFirstUpgrade339 = upSess ~= nil and upSess.profile.FirstUpgradeBought ~= true
		local tierBefore = 0
		if upSess ~= nil then
			tierBefore = TrackSystem.totalPowerScore(
				upSess.profile.TrackLevels,
				upSess.profile.ActiveSpecialization :: string?,
				math.floor((upSess.profile.CondemnLevel :: number?) or 0)
			)
		end
		local ok, reason, res = GameCore.handleUpgradeLine(core, player.UserId, payload, os.clock())
		if ok then
			-- FP5 item 339: BoughtUpgrade1 funnel step (first ever buy).
			if wasFirstUpgrade339 == true then
				logFunnelOnce(player, "BoughtUpgrade1")
			end
			-- FP5 item 163: fireworks when an upgrade crosses a Rocket Tier.
			local upSessAfter = core.sessions[player.UserId]
			if upSessAfter ~= nil then
				local tierAfter = TrackSystem.totalPowerScore(
					upSessAfter.profile.TrackLevels,
					upSessAfter.profile.ActiveSpecialization :: string?,
					math.floor((upSessAfter.profile.CondemnLevel :: number?) or 0)
				)
				if HubLayout.tierIncreased(tierBefore, tierAfter) then
					HubBuilder.triggerPadCelebration(upSessAfter.courseIndex)
				end
			end
			refreshHubRocketPad(player.UserId)
			awardRetentionBadges(player, res.newBadges)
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
			-- FP5 item 171: the plunger slams when prestige lands.
			HubBuilder.triggerCondemnSlam()
			awardRetentionBadges(player, res.newBadges)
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
		elseif type(payload) == "table" and payload.action == "save_loadout" then
			-- FP4 row 181: snapshot the live build into a loadout preset.
			local ok, reason, res =
				GameCore.handleSaveLoadout(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "rename_loadout" then
			-- FP4 row 181: 1-tap loadout RENAME / ICON picker.
			-- FP4 row 321: player-entered names pass the pure TextSafety gate
			-- (in handleRenameLoadout) AND TextService:FilterStringAsync here,
			-- failing closed before anything is saved.
			if type(payload.name) == "string" then
				local filterOk, filteredName =
					TextFilter.filterForBroadcast(player.UserId, payload.name)
				if not filterOk then
					return { ok = false, reason = "invalid_name", data = nil }
				end
				payload.name = filteredName
			end
			local ok, reason, res =
				GameCore.handleRenameLoadout(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "respec_tracks" then
			-- FP4 row 187: Garage RESET / RESPEC (refund minus small fee).
			local ok, reason, res = GameCore.handleRespecTracks(core, player.UserId, os.clock())
			if ok then
				Telemetry.logEconomyEvent(
					player,
					"respec_tracks",
					"garage",
					if type(res) == "table" then (res.refund :: number?) or 0 else 0
				)
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "race_ready" then
			local ok, reason, res =
				GameCore.handleRaceReady(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "invite_racer" then
			local ok, reason, res =
				GameCore.handleInviteRacer(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "race_emote" then
			local ok, reason, res =
				GameCore.handleRaceEmote(core, player.UserId, payload, os.clock())
			if ok then
				flushCallouts(serverEvent)
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "start_cosmetic_trial" then
			-- FP4 row 211: 1 free trial run/day of a featured cosmetic.
			local ok, reason, res = GameCore.handleStartCosmeticTrial(
				core,
				player.UserId,
				payload,
				os.clock(),
				getUtcDate()
			)
			if ok then
				refreshHubRocketPad(player.UserId)
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "toggle_randomize_cosmetics" then
			-- FP5 item 186: Randomize-equipped toggle.
			local ok, reason, res =
				GameCore.handleToggleRandomizeCosmetics(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "set_wishlist" then
			-- FP5 item 199: Wishlist / Pin tracker.
			local ok, reason, res =
				GameCore.handleSetWishlist(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "claim_whats_new_gift" then
			-- FP5 item 235: What's New gift (once per version bump).
			local ok, reason, res =
				GameCore.handleClaimWhatsNewGift(core, player.UserId, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "claim_group_perk" then
			-- FP5 item 237: membership is verified HERE with the Roblox API;
			-- the client payload can never self-grant the decal.
			local groupId = balance.RETENTION_FP5.GROUP_PERK.GROUP_ID
			local isMember237 = false
			if type(groupId) == "number" and groupId > 0 then
				-- GroupService:GetRolesInGroupAsync is the current API
				-- (GetRankInGroup[Async] are deprecated): any returned
				-- role above Guest rank 0 means verified membership.
				local okRoles, roles = pcall(function()
					return GroupService:GetRolesInGroupAsync(player.UserId, groupId :: number)
				end)
				if okRoles and type(roles) == "table" then
					for _, role in roles do
						local roleRank = (role :: any).Rank
						if type(roleRank) ~= "number" or roleRank > 0 then
							isMember237 = true
							break
						end
					end
				end
			end
			local ok, reason, res = GameCore.handleClaimGroupPerk(
				core,
				player.UserId,
				{ isGroupMember = isMember237 },
				os.clock()
			)
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "toggle_pb_ghost" then
			-- FP5 item 232: SHOW PB GHOST settings toggle.
			local ok, reason, res =
				GameCore.handleTogglePBGhost(core, player.UserId, payload, os.clock())
			if ok then
				local snap = makeStateSnapshot(player.UserId)
				if snap ~= nil then
					serverEvent:FireClient(player, "StateSync", snap)
				end
			end
			return { ok = ok, reason = reason, data = res }
		elseif type(payload) == "table" and payload.action == "thank_frenzy_buyer" then
			-- FP5 item 208: hub thank-you pays the Frenzy buyer +10 RBL.
			local okT, reasonT, resT =
				GameCore.handleThankFrenzyBuyer(core, player.UserId, os.time())
			if okT and resT ~= nil then
				local buyerPlayerT = playersById[resT.buyerUserId :: number]
				if buyerPlayerT ~= nil then
					serverEvent:FireClient(buyerPlayerT, "FrenzyThanked", {
						thankerName = resT.thankerName,
						rubbleGranted = resT.rubbleGranted,
					})
					local snapT = makeStateSnapshot(resT.buyerUserId :: number)
					if snapT ~= nil then
						serverEvent:FireClient(buyerPlayerT, "StateSync", snapT)
					end
				end
			end
			return { ok = okT, reason = reasonT, data = resT }
		elseif type(payload) == "table" and payload.action == "first_run_funnel" then
			-- FP5 item 339: client-visible funnel steps (OpenedGarage)
			-- arrive here; the server validates + dedups before logging.
			local step339 = if type(payload.step) == "string" then payload.step else ""
			if Telemetry.isValidFirstRunStep(step339) then
				logFunnelOnce(player, step339)
				return { ok = true, reason = "ok", data = nil }
			end
			return { ok = false, reason = "invalid_funnel_step", data = nil }
		elseif type(payload) == "table" and payload.action == "log_robux_funnel" then
			-- FP5 item 215: client funnel steps land in AnalyticsService here.
			local stepF = if type(payload.step) == "string" then payload.step else ""
			local itemF = if type(payload.itemId) == "string" then payload.itemId else ""
			if Telemetry.isValidFunnelStep(stepF) and balance.MONETIZATION[itemF] ~= nil then
				Telemetry.logRobuxFunnel(player, stepF, itemF)
				return { ok = true, reason = "ok", data = nil }
			end
			return { ok = false, reason = "invalid_funnel_step", data = nil }
		elseif type(payload) == "table" and payload.action == "gamepass_purchase_finished" then
			-- FP5 item 213: live refresh; never trust the client claim,
			-- re-verify with UserOwnsGamePassAsync before applying.
			local passItemId = if type(payload.itemId) == "string" then payload.itemId else ""
			local passDef = balance.MONETIZATION[passItemId]
			local passInvalid = passDef == nil
				or (passDef ~= nil and passDef.kind ~= "gamepass")
				or (passDef ~= nil and not (passDef.productId > 0))
			if passInvalid or passDef == nil then
				return { ok = false, reason = "unknown_pass", data = nil }
			end
			local okOwnP = false
			local ownsP: any = nil
			SecurityGuards.withRetry(
				balance.SECURITY.EXPONENTIAL_BACKOFF_MAX_ATTEMPTS,
				function(sec)
					task.wait(sec)
				end,
				function()
					okOwnP, ownsP = pcall(function()
						return MarketplaceService:UserOwnsGamePassAsync(player, passDef.productId)
					end)
					return okOwnP
				end
			)
			if not okOwnP or ownsP ~= true then
				return { ok = false, reason = "pass_not_owned", data = nil }
			end
			local appliedP, applyReasonP =
				GameCore.applyOwnedGamePass(core, player.UserId, passItemId)
			if appliedP then
				serverEvent:FireClient(player, "PurchaseRestored", {
					itemId = passItemId,
					itemName = passDef.name,
				})
				refreshHubRocketPad(player.UserId)
			end
			local snapP = makeStateSnapshot(player.UserId)
			if snapP ~= nil then
				serverEvent:FireClient(player, "StateSync", snapP)
			end
			return {
				ok = true,
				reason = if appliedP then "applied" else applyReasonP,
				data = { applied = appliedP },
			}
		elseif type(payload) == "table" and payload.action == "claim_vip_daily" then
			-- FP5 item 194: VIP daily bonus chest.
			local ok, reason, res =
				GameCore.handleClaimVipDailyBonus(core, player.UserId, os.clock(), getUtcDate())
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
		local ok, reason, res =
			GameCore.handleRedeemCode(core, player.UserId, payload, os.clock(), getUtcDate())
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

		-- FP4 row 324: breadcrumb before receipt processing (section 6.13).
		if playersById[userId] ~= nil then
			Telemetry.logErrorBreadcrumb(playersById[userId], "receipt_processing", receiptId)
		end
		local outcome =
			GameCore.handleProcessReceipt(core, userId, receiptId, matchedItemId, os.time())
		local buyer = playersById[userId]
		-- FP5 item 225: PurchaseGranted ONLY after the profile mutation
		-- (receipt ring entry) is recorded; transient errors retry.
		local sess225 = core.sessions[userId]
		local profile225 = if sess225 ~= nil then sess225.profile else {}
		if Monetization.decidePurchase(outcome, profile225, receiptId) ~= "PurchaseGranted" then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if outcome.granted or outcome.reason == "already_processed" then
			-- Row 142: frenzy celebration fires once via flushCallouts below.
			if buyer ~= nil and outcome.granted then
				local grantedItem = balance.MONETIZATION[matchedItemId :: string]
				-- FP5 item 197: a cosmetic receipt drops the Gift Wrap crate
				-- in the hub for the recipient to tap open.
				local grantedDef = balance.MONETIZATION[matchedItemId :: string]
				if
					grantedDef ~= nil
					and (grantedDef.category == "cosmetic" or grantedDef.category == "bundle")
				then
					serverEvent:FireClient(buyer, "CosmeticGiftWrap", {
						itemId = matchedItemId :: string,
						itemName = grantedDef.name,
					})
				end
				-- FP5 item 205: sweep the cleared corridor visually and
				-- hand the client everything needed to resume this run.
				local refuelRun225 = if sess225 ~= nil then sess225.activeRun else nil
				if outcome.triggeredRefuel and refuelRun225 ~= nil then
					local built225 = builtCourses[userId]
					if built225 ~= nil then
						for _, sweep225 in refuelRun225.lastRefuelSweep do
							FieldBuilder.applyCrackAndBreak(
								built225,
								sweep225.segmentIndex,
								sweep225.partId,
								3,
								nil
							)
						end
					end
				end
				serverEvent:FireClient(buyer, "PurchaseCompleted", {
					itemId = matchedItemId,
					itemName = if grantedItem ~= nil
						then grantedItem.name
						else tostring(matchedItemId),
					rubbleGranted = outcome.rubbleGranted,
					triggeredFrenzy = outcome.triggeredFrenzy,
					triggeredRefuel = outcome.triggeredRefuel,
					runId = if refuelRun225 ~= nil then refuelRun225.runId else nil,
					pos = if refuelRun225 ~= nil then refuelRun225.pos else nil,
					courseIndex = if sess225 ~= nil then sess225.courseIndex else nil,
					isCotD = if refuelRun225 ~= nil then refuelRun225.isCotD else nil,
				})
				Telemetry.logEconomyEvent(
					buyer,
					"purchase_" .. matchedItemId,
					receiptId,
					outcome.rubbleGranted
				)
				-- FP5 item 342: per-item monetization funnel completion.
				Telemetry.logRobuxFunnel(buyer, "PurchaseCompleted", matchedItemId :: string)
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

	-- Heartbeat progressive unanchoring capped at 150 awake parts, plus the
	-- FP4 Section 3 race engine: bot ticks, claim broadcasts, spectate
	-- streaming, and deferred settles for spectating racers.
	-- FP5 item 335: drain pending OrderedDataStore writes at shutdown
	-- (ProfileStore flushes profiles in its own BindToClose; both share
	-- Roblox's 30-second window, so this drain caps at 24s).
	game:BindToClose(function()
		local deadline335 = os.clock() + 24
		while pendingOrderedWrites > 0 and deadline335 > os.clock() do
			task.wait(0.1)
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		-- FP5 item 338: ServerHealth heartbeat (players, avg frame time,
		-- awake parts) logged on the configured interval.
		Telemetry.sampleHealth(healthSampler, dt)
		local nowHealth = os.clock()
		if nowHealth - healthLastAt >= balance.SECURITY.SERVER_HEALTH_INTERVAL_SECONDS then
			healthLastAt = nowHealth
			local awakeTotal338 = 0
			for _, builtH338 in builtCourses do
				awakeTotal338 += builtH338.awakeCount
			end
			local playersNow338 = Players:GetPlayers()
			local snap338 = Telemetry.healthSnapshot(healthSampler, #playersNow338, awakeTotal338)
			if #playersNow338 > 0 then
				Telemetry.logServerHealth(playersNow338[1], snap338)
			end
		end
		for ownerUid, built in builtCourses do
			-- Row 305: GRAPHICS LOW players cap awake debris at 75.
			local ownerSess = core.sessions[ownerUid]
			FieldBuilder.stepProgressiveUnanchor(
				built,
				ownerSess ~= nil and ownerSess.lowDebrisMode == true,
				dt
			)
		end
		local botEvents = GameCore.tickRaceBots(core, dt, os.clock())
		for _, pending in botEvents do
			local ev = pending.event
			for _, humanUid in pending.humanUserIds do
				local humanPlayer = playersById[humanUid]
				if humanPlayer ~= nil then
					if ev.kind == "claim" then
						local builtH = builtCourses[humanUid]
						if builtH ~= nil then
							FieldBuilder.applyCrackAndBreak(
								builtH,
								ev.segmentIndex,
								ev.partId,
								3,
								nil
							)
							if ev.orbKind ~= nil then
								FieldBuilder.buildWreckRefillOrb(
									builtH,
									ev.pos,
									tostring(ev.orbKind),
									ev.orbId
								)
							end
						end
					end
					queueRaceBreak(humanUid, ev)
				end
			end
		end
		flushAllRaceBreaks()
		flushCallouts(serverEvent)
		for uidHere, sessHere in core.sessions do
			if sessHere.raceSpectate then
				local specStateHere = GameCore.getRaceSpectateState(core, uidHere)
				local specPlayerHere = playersById[uidHere]
				if specStateHere ~= nil and specPlayerHere ~= nil and visualTelemetryEv ~= nil then
					local nowSpec = os.clock()
					if
						MobilePerf.rivalBroadcastDue(nowSpec, lastSpectateBroadcastAt[uidHere] or 0)
					then
						lastSpectateBroadcastAt[uidHere] = nowSpec
						visualTelemetryEv:FireClient(specPlayerHere, "RaceSpectate", specStateHere)
					end
				end
			end
		end
		for _, pendingSettle in GameCore.getRacePendingSettles(core) do
			local pendingPlayer = playersById[pendingSettle.userId]
			local pendingSess = core.sessions[pendingSettle.userId]
			if pendingPlayer ~= nil and pendingSess ~= nil and pendingSess.activeRun ~= nil then
				settlePlayerRun(pendingPlayer, {
					runId = pendingSess.runNonce,
					forceSettle = true,
				})
			end
		end
	end)
end

return GameServer
