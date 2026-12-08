--!strict
--[[
	GameServer — engine-facing server wiring for Demolition Day.

	Connects:
	- Players join/leave -> ProfileStore + GameCore + FieldBuilder + Hub LauncherDisplays + Telemetry
	- All 14 ReplicatedStorage/Remotes -> GameCore pure validators + FieldBuilder + targeted ServerEvent
	- RunService.Heartbeat -> FieldBuilder.stepProgressiveUnanchor (awake parts <= 150)
	- Throttled OrderedDataStore leaderboards (AllTime Distance, AllTime Destruction, Weekly, DailyTower)
	- MarketplaceService ProcessReceipt & GamePass checks (BRIEF §8 — zero power items)
]]

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local BalanceConfig = require(Shared:WaitForChild("BalanceConfig"))
local Economy = require(Shared:WaitForChild("Economy"))
local GameCore = require(Shared:WaitForChild("GameCore"))
local Telemetry = require(Shared:WaitForChild("Telemetry"))

local FieldBuilder = require(script.Parent.FieldBuilder)
local ProfileCore = require(script.Parent.Data.ProfileCore)
local ProfileStore = require(script.Parent.Data.ProfileStore)

type BuiltField = FieldBuilder.BuiltField
type CoreWorld = GameCore.CoreWorld

local GameServer = {}

local world: CoreWorld = GameCore.createWorld()
local builtFields: { [number]: BuiltField } = {} -- userId -> BuiltField
local playersByUserId: { [number]: Player } = {}
local started = false

local serverEvent = Remotes:WaitForChild("ServerEvent") :: RemoteEvent

local function getUtcDateString(): string
	return os.date("!%Y-%m-%d") :: string
end

local function getUtcWeekKey(): string
	return os.date("!%Y-W%W") :: string
end

local function updateHubLauncherDisplay(
	slotIndex: number,
	displayName: string?,
	launcherTier: number,
	condemnLevel: number
)
	local hub = Workspace:FindFirstChild("Hub")
	if hub == nil then
		return
	end
	local displays = hub:FindFirstChild("LauncherDisplays")
	if displays == nil then
		return
	end
	local pedestal = displays:FindFirstChild("Pedestal_" .. tostring(slotIndex))
	if pedestal == nil or not pedestal:IsA("BasePart") then
		return
	end

	local old = pedestal:FindFirstChild("LauncherProp")
	if old ~= nil then
		old:Destroy()
	end
	if displayName == nil then
		return
	end

	local def = BalanceConfig.getLauncher(launcherTier)
	local prop = Instance.new("Part")
	prop.Name = "LauncherProp"
	prop.Anchored = true
	prop.CanCollide = false
	local scale = 1.0 + (launcherTier - 1) * 0.35
	prop.Size = Vector3.new(2.2 * scale, 2.2 * scale, 3.2 * scale)
	prop.CFrame = pedestal.CFrame * CFrame.new(0, 1.5 + scale, 0)
	prop.Color = Color3.fromRGB(def.accentColor[1], def.accentColor[2], def.accentColor[3])
	prop.Material = if launcherTier >= 7 then Enum.Material.Neon else Enum.Material.Metal
	prop.Parent = pedestal

	-- Condemn prestige aura (BRIEF §6.10)
	if condemnLevel > 0 then
		local aura = Instance.new("PointLight")
		aura.Color = Color3.fromRGB(248, 198, 56)
		aura.Brightness = math.min(5, 1.5 + condemnLevel * 0.6)
		aura.Range = 14
		aura.Parent = prop
	end

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(180, 44)
	bb.StudsOffset = Vector3.new(0, 3.5 + scale, 0)
	bb.AlwaysOnTop = false
	bb.Parent = prop

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.TextScaled = true
	lbl.Font = Enum.Font.GothamBold
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.TextStrokeTransparency = 0.2
	local auraTag = if condemnLevel > 0 then string.format(" [C%d]", condemnLevel) else ""
	lbl.Text = string.format("%s%s\n%s", displayName, auraTag, def.name)
	lbl.Parent = bb
end

local function writeLeaderboardAsync(storeName: string, userId: number, score: number)
	local intScore = math.max(0, math.floor(score))
	if intScore <= 0 then
		return
	end
	task.spawn(function()
		pcall(function()
			local ods = DataStoreService:GetOrderedDataStore(storeName)
			ods:UpdateAsync("U_" .. tostring(userId), function(oldVal)
				if type(oldVal) == "number" and oldVal >= intScore then
					return nil :: any
				end
				return intScore :: any
			end)
		end)
	end)
end

local function syncFieldToLane(player: Player, session: GameCore.PlayerSession)
	local old = builtFields[player.UserId]
	if old ~= nil then
		FieldBuilder.destroyBuiltField(old)
	end
	local built = FieldBuilder.buildField(session.laneIndex, player.UserId, session.activePlan)
	if built ~= nil then
		builtFields[player.UserId] = built
	end
	serverEvent:FireClient(player, "FieldReady", {
		laneIndex = session.laneIndex,
		shotNonce = session.shotNonce,
		seed = session.activePlan.seed,
		districtId = session.activePlan.districtId,
		isLandmark = session.activePlan.isLandmark,
		landmarkKind = session.activePlan.landmarkKind,
		isFirstShot = session.activePlan.isFirstShot,
		isDailyTower = session.isDailyTower,
		partCount = session.activePlan.partCount,
	})
end

local function buildClientStateSnapshot(session: GameCore.PlayerSession): { [string]: any }
	return {
		laneIndex = session.laneIndex,
		shotNonce = session.shotNonce,
		profile = ProfileCore.sanitize(session.profile),
		field = {
			seed = session.activePlan.seed,
			districtId = session.activePlan.districtId,
			isLandmark = session.activePlan.isLandmark,
			landmarkKind = session.activePlan.landmarkKind,
			isFirstShot = session.activePlan.isFirstShot,
			isDailyTower = session.isDailyTower,
			partCount = session.activePlan.partCount,
		},
	}
end

local function onPlayerAdded(player: Player)
	playersByUserId[player.UserId] = player

	-- Wait briefly for ProfileStore to load (never block forever)
	local deadline = os.clock() + 10
	local data = ProfileStore.getSessionData(player)
	while data == nil and os.clock() < deadline and player.Parent ~= nil do
		task.wait(0.1)
		data = ProfileStore.getSessionData(player)
	end
	if player.Parent == nil then
		return
	end

	local profile: Economy.PlayerEconomyState
	if data ~= nil then
		profile = ProfileCore.repair(data) :: any
	else
		Telemetry.logErrorBreadcrumb(player, "profile_load_fallback", "session_not_loaded")
		profile = ProfileCore.defaultData() :: any
	end

	-- Sync GamePass ownership (BRIEF §8: 2x Rubble, VIP)
	local pass2x = BalanceConfig.MONETIZATION.double_rubble.productId
	if pass2x > 0 then
		local ok, owns = pcall(
			MarketplaceService.UserOwnsGamePassAsync,
			MarketplaceService,
			player.UserId,
			pass2x
		)
		if ok and owns then
			profile.Owns2xRubble = true
		end
	end
	local passVip = BalanceConfig.MONETIZATION.vip.productId
	if passVip > 0 then
		local ok, owns = pcall(
			MarketplaceService.UserOwnsGamePassAsync,
			MarketplaceService,
			player.UserId,
			passVip
		)
		if ok and owns then
			profile.OwnsVIP = true
		end
	end

	local session, reason = GameCore.addPlayer(world, player.UserId, player.DisplayName, profile)
	if session == nil then
		Telemetry.logErrorBreadcrumb(player, "add_player_failed", reason)
		return
	end

	syncFieldToLane(player, session)
	updateHubLauncherDisplay(
		session.laneIndex,
		player.DisplayName,
		profile.LauncherTier,
		profile.CondemnLevel
	)
	Telemetry.logSessionStart(
		player,
		profile.SelectedDistrict,
		profile.ProjectileTier,
		profile.LauncherTier
	)

	-- Respawn invalidates stale shot nonces (respawn-stale guard)
	player.CharacterAdded:Connect(function()
		GameCore.bumpRespawnNonce(world, player.UserId)
		local s = world.sessions[player.UserId]
		if s ~= nil then
			serverEvent:FireClient(player, "StateSync", buildClientStateSnapshot(s))
		end
	end)
end

local function onPlayerRemoving(player: Player)
	local session = world.sessions[player.UserId]
	if session ~= nil then
		updateHubLauncherDisplay(session.laneIndex, nil, 1, 0)
	end
	local built = builtFields[player.UserId]
	if built ~= nil then
		FieldBuilder.destroyBuiltField(built)
		builtFields[player.UserId] = nil
	end
	GameCore.removePlayer(world, player.UserId)
	playersByUserId[player.UserId] = nil
end

function GameServer.getWorld(): CoreWorld
	return world
end

function GameServer.start()
	if started then
		return
	end
	started = true
	FieldBuilder.ensureCollisionGroups()

	-- Wire RemoteEvents
	local launchShot = Remotes:WaitForChild("LaunchShot") :: RemoteEvent
	local reportImpact = Remotes:WaitForChild("ReportImpact") :: RemoteEvent
	local endShot = Remotes:WaitForChild("EndShot") :: RemoteEvent
	local purchaseIntent = Remotes:WaitForChild("PurchaseProductIntent") :: RemoteEvent

	launchShot.OnServerEvent:Connect(function(player: Player, args: any)
		local res = GameCore.handleLaunchShot(world, player.UserId, args, os.clock())
		if not res.ok or res.payload == nil then
			return
		end
		local session = world.sessions[player.UserId]
		if session ~= nil then
			Telemetry.logShotStart(
				player,
				session.activePlan.seed,
				session.activePlan.districtId,
				session.activePlan.powerBand,
				session.profile.ProjectileTier,
				session.profile.LauncherTier
			)
		end
		serverEvent:FireClient(player, "ShotApproved", res.payload)
	end)

	reportImpact.OnServerEvent:Connect(function(player: Player, args: any)
		local res = GameCore.handleReportImpact(world, player.UserId, args, os.clock())
		if not res.ok or res.payload == nil then
			return
		end
		local built = builtFields[player.UserId]
		if built ~= nil then
			local hitDir = res.payload.hitDir :: { number }?
			local targetId = res.payload.partId :: string
			local remainingHealth = res.payload.remainingHealth :: number?
			local targetPart: BasePart? = built.partsById[targetId]
			if targetPart ~= nil and remainingHealth ~= nil then
				targetPart:SetAttribute("Health", remainingHealth)
			end
			local cracks = res.payload.crackedChanges :: { { partId: string, crackState: number } }
			for _, change in cracks do
				local rem = if change.partId == targetId then remainingHealth else 0
				FieldBuilder.applyCrackState(built, change.partId, change.crackState, hitDir, rem)
			end
		end
		serverEvent:FireClient(player, "ImpactResolved", res.payload)
	end)

	endShot.OnServerEvent:Connect(function(player: Player, args: any)
		local res = GameCore.handleEndShot(world, player.UserId, args, os.clock())
		if not res.ok or res.payload == nil then
			return
		end
		local payload = res.payload
		local payout = payload.payout :: Economy.ShotPayoutBreakdown
		Telemetry.logShotEnd(
			player,
			tostring(payload.endReason),
			payload.destructionPercent :: number,
			payout.totalRubble,
			payload.carryDistance :: number
		)

		-- Throttled OrderedDataStore leaderboard updates (BRIEF §6.12)
		writeLeaderboardAsync(
			"DD_BestDistance_AllTime",
			player.UserId,
			payload.carryDistance :: number
		)
		writeLeaderboardAsync("DD_BestShot_AllTime", player.UserId, payout.totalRubble)
		writeLeaderboardAsync("DD_Weekly_" .. getUtcWeekKey(), player.UserId, payout.totalRubble)
		if (payload.dailyBonusRubble :: number) > 0 then
			writeLeaderboardAsync(
				"DD_DailyTower_" .. getUtcDateString(),
				player.UserId,
				math.floor((payload.destructionPercent :: number) * 10)
			)
		end

		serverEvent:FireClient(player, "ShotEnded", {
			shotId = payload.shotId,
			destructionPercent = payload.destructionPercent,
			brokenCount = payload.brokenCount,
			carryDistance = payload.carryDistance,
			payout = payout,
			dailyBonusRubble = payload.dailyBonusRubble,
			newRubbleBalance = payload.newRubbleBalance,
		})

		-- Build the pre-generated next field immediately
		local session = world.sessions[player.UserId]
		if session ~= nil then
			syncFieldToLane(player, session)
		end
	end)

	purchaseIntent.OnServerEvent:Connect(function(player: Player, args: any)
		if type(args) ~= "table" or type(args.itemId) ~= "string" then
			return
		end
		local item = BalanceConfig.MONETIZATION[args.itemId]
		if item == nil or item.productId <= 0 then
			return
		end
		Telemetry.logErrorBreadcrumb(player, "purchase_prompt", item.id)
		if item.kind == "gamepass" then
			pcall(
				MarketplaceService.PromptGamePassPurchase,
				MarketplaceService,
				player,
				item.productId
			)
		else
			pcall(
				MarketplaceService.PromptProductPurchase,
				MarketplaceService,
				player,
				item.productId
			)
		end
	end)

	-- Wire RemoteFunctions
	local buyProj = Remotes:WaitForChild("BuyProjectileUpgrade") :: RemoteFunction
	local buyLaunch = Remotes:WaitForChild("BuyLauncherUpgrade") :: RemoteFunction
	local unlockDist = Remotes:WaitForChild("UnlockDistrict") :: RemoteFunction
	local selectDist = Remotes:WaitForChild("SelectDistrict") :: RemoteFunction
	local condemnCity = Remotes:WaitForChild("CondemnCity") :: RemoteFunction
	local redeemCode = Remotes:WaitForChild("RedeemCode") :: RemoteFunction
	local equipCosmetic = Remotes:WaitForChild("EquipCosmetic") :: RemoteFunction
	local startDaily = Remotes:WaitForChild("StartDailyTower") :: RemoteFunction
	local requestState = Remotes:WaitForChild("RequestState") :: RemoteFunction

	buyProj.OnServerInvoke = function(player: Player)
		local res = GameCore.handleBuyProjectileUpgrade(world, player.UserId, os.clock())
		if res.ok and res.payload ~= nil then
			Telemetry.logEconomyEvent(
				player,
				"buy_projectile",
				"tier_" .. tostring(res.payload.projectileTier),
				res.payload.cost :: number
			)
			local session = world.sessions[player.UserId]
			if session ~= nil and res.payload.regeneratedPlan ~= nil then
				syncFieldToLane(player, session)
			end
		end
		return res
	end

	buyLaunch.OnServerInvoke = function(player: Player)
		local res = GameCore.handleBuyLauncherUpgrade(world, player.UserId, os.clock())
		if res.ok and res.payload ~= nil then
			Telemetry.logEconomyEvent(
				player,
				"buy_launcher",
				"tier_" .. tostring(res.payload.launcherTier),
				res.payload.cost :: number
			)
			local session = world.sessions[player.UserId]
			if session ~= nil then
				updateHubLauncherDisplay(
					session.laneIndex,
					player.DisplayName,
					session.profile.LauncherTier,
					session.profile.CondemnLevel
				)
				if res.payload.regeneratedPlan ~= nil then
					syncFieldToLane(player, session)
				end
			end
		end
		return res
	end

	unlockDist.OnServerInvoke = function(player: Player, args: any)
		local res = GameCore.handleUnlockDistrict(world, player.UserId, args, os.clock())
		if res.ok and res.payload ~= nil then
			Telemetry.logEconomyEvent(
				player,
				"unlock_district",
				tostring(res.payload.districtId),
				res.payload.cost :: number
			)
			local session = world.sessions[player.UserId]
			if session ~= nil and res.payload.regeneratedPlan ~= nil then
				syncFieldToLane(player, session)
			end
		end
		return res
	end

	selectDist.OnServerInvoke = function(player: Player, args: any)
		local res = GameCore.handleSelectDistrict(world, player.UserId, args, os.clock())
		if res.ok and res.payload ~= nil then
			local session = world.sessions[player.UserId]
			if session ~= nil and res.payload.regeneratedPlan ~= nil then
				syncFieldToLane(player, session)
			end
		end
		return res
	end

	condemnCity.OnServerInvoke = function(player: Player, args: any)
		local res = GameCore.handleCondemnCity(world, player.UserId, args, os.clock())
		if res.ok and res.payload ~= nil then
			Telemetry.logEconomyEvent(
				player,
				"condemn",
				"level_" .. tostring(res.payload.condemnLevel),
				0
			)
			local session = world.sessions[player.UserId]
			if session ~= nil then
				updateHubLauncherDisplay(
					session.laneIndex,
					player.DisplayName,
					session.profile.LauncherTier,
					session.profile.CondemnLevel
				)
				syncFieldToLane(player, session)
			end
		end
		return res
	end

	redeemCode.OnServerInvoke = function(player: Player, args: any)
		local res = GameCore.handleRedeemCode(world, player.UserId, args, os.clock())
		if res.ok and res.payload ~= nil then
			Telemetry.logEconomyEvent(
				player,
				"redeem_code",
				"code",
				res.payload.grantedRubble :: number
			)
		end
		return res
	end

	equipCosmetic.OnServerInvoke = function(player: Player, args: any)
		return GameCore.handleEquipCosmetic(world, player.UserId, args, os.clock())
	end

	startDaily.OnServerInvoke = function(player: Player)
		local res =
			GameCore.handleStartDailyTower(world, player.UserId, getUtcDateString(), os.clock())
		if res.ok then
			local session = world.sessions[player.UserId]
			if session ~= nil then
				syncFieldToLane(player, session)
			end
		end
		return res
	end

	requestState.OnServerInvoke = function(player: Player)
		local session = world.sessions[player.UserId]
		if session == nil then
			return { ok = false, reason = "loading" }
		end
		return { ok = true, state = buildClientStateSnapshot(session) }
	end

	-- MarketplaceService receipt handler (BRIEF §8 — never grants tiers/power)
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local player: Player? = playersByUserId[receiptInfo.PlayerId]
		if player == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local session = world.sessions[player.UserId]
		if session == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		Telemetry.logErrorBreadcrumb(player, "process_receipt", tostring(receiptInfo.ProductId))
		for _, item in BalanceConfig.MONETIZATION do
			if item.productId > 0 and item.productId == receiptInfo.ProductId then
				if item.kind == "rubble_pack" and item.rubbleGrant ~= nil then
					Economy.creditRubble(session.profile, item.rubbleGrant)
					Telemetry.logEconomyEvent(
						player,
						"robux_rubble_pack",
						item.id,
						item.rubbleGrant
					)
				elseif item.kind == "skin" then
					session.profile.OwnedSkins[item.id] = true
					session.profile.EquippedSkin = item.id
					Telemetry.logEconomyEvent(player, "robux_skin", item.id, item.robuxPrice)
				elseif item.kind == "trail" then
					session.profile.OwnedTrails[item.id] = true
					session.profile.EquippedTrail = item.id
					Telemetry.logEconomyEvent(player, "robux_trail", item.id, item.robuxPrice)
				end
				serverEvent:FireClient(player, "StateSync", buildClientStateSnapshot(session))
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Progressive unanchoring on Heartbeat (BRIEF §6.8, §7.3)
	RunService.Heartbeat:Connect(function()
		for _, built in builtFields do
			FieldBuilder.stepProgressiveUnanchor(built)
		end
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return GameServer
