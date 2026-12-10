--!nonstrict
--[[
	FP5 Section 7 spec (items 151-175): 3D social hub life — takeoff
	streak, Mini-Dummy spring, King Throne, coop thermometer tower,
	Hall of Records, sky life, DEMOLITION BLIMP, sunset lighting,
	daily supply crate arrow, contracts board, rocket inspection,
	photo spot, pad fireworks, friend bonus, asphalt roads, Session-1
	chevrons, compact walk, teleport nav, runway/steam, jumbotron
	ticker, CONDEMN plunger, seasonal hooks, spawn ring, invite
	button, and the calmer hub music mix. Pure HubLayout rules plus
	@lune/fs source checks for the Roblox-only surface wiring.
]]

local fs = require("@lune/fs")

local HubLayout = require("../src/shared/HubLayout")

local function assertTrue(cond, msg)
	if not cond then
		error(msg or "assertion failed")
	end
end

local function assertEq(got, want, msg)
	if got ~= want then
		error(
			string.format("%s (got %s, want %s)", msg or "mismatch", tostring(got), tostring(want))
		)
	end
end

local function assertNear(got, want, eps, msg)
	if math.abs(got - want) > eps then
		error(
			string.format(
				"%s (got %s, want %s +/- %s)",
				msg or "near",
				tostring(got),
				tostring(want),
				tostring(eps)
			)
		)
	end
end

local function contains(text, needle, msg)
	assertTrue(string.find(text, needle, 1, true) ~= nil, msg or ("missing: " .. needle))
end

local function readSrc(path)
	return fs.readFile(path)
end

return {
	{
		name = "FP5 items 151/152/171: 2s takeoff streak, dummy spring, plunger slam",
		run = function()
			assertEq(HubLayout.TAKEOFF_DURATION_SECONDS, 2.0, "takeoff streak runs 2 seconds")
			local off0 = HubLayout.takeoffOffsetAt(0)
			assertNear(off0.upStuds, 0, 0.0001, "takeoff starts on the pad")
			assertNear(off0.northStuds, 0, 0.0001, "no north travel at ignition")
			local offMid = HubLayout.takeoffOffsetAt(1)
			assertNear(offMid.northStuds, 35, 0.0001, "halfway streaked toward the overlook")
			local offEnd = HubLayout.takeoffOffsetAt(2)
			assertNear(offEnd.upStuds, 55, 0.0001, "climb peaks at streak end")
			assertNear(offEnd.northStuds, 70, 0.0001, "streak ends out over the overlook")
			assertNear(HubLayout.dummyTiltDegAt(0), 26, 0.0001, "dummy knocks to full tilt")
			assertNear(HubLayout.dummyTiltDegAt(0.9), 0, 0.0001, "dummy spring settles")
			assertTrue(
				26 - math.abs(HubLayout.dummyTiltDegAt(0.45)) > 0,
				"dummy tilt decays after the knock"
			)
			assertNear(HubLayout.condemnPlungerOffsetAt(0), 0, 0.0001, "plunger rests up")
			assertNear(HubLayout.condemnPlungerOffsetAt(0.25), -18, 0.0001, "plunger slams down")
			assertNear(HubLayout.condemnPlungerOffsetAt(0.9), 0, 0.0001, "plunger springs back")
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "TakeoffFlame", "pad rocket ignites with flame")
			contains(src, "TakeoffSmoke", "pad rocket ignites with smoke")
			contains(src, "takeoffOffsetAt", "takeoff streaks north over the overlook")
			contains(src, "TargetPracticeDummy", "spring-loaded cardboard dummy house")
			contains(src, "dummyTiltDegAt", "dummy springs back after a boop")
			contains(src, "CondemnPlunger", "glowing CONDEMN plunger pedestal")
			contains(src, "triggerCondemnSlam", "plunger slams on prestige")
		end,
	},
	{
		name = "FP5 items 153/154/157: king throne, coop tower eruption, blimp king banner",
		run = function()
			for _, id in
				{
					"kingThrone",
					"coopTower",
					"condemnStation",
					"hallOfRecords",
					"contractsBoard",
					"photoSpot",
					"targetDummy",
				}
			do
				local z = HubLayout.ZONE_BY_ID[id]
				assertTrue(z ~= nil, "hub zone exists: " .. id)
				assertTrue(
					z.x >= HubLayout.FENCE_MIN_X
						and HubLayout.FENCE_MAX_X >= z.x
						and z.z >= HubLayout.FENCE_MIN_Z
						and HubLayout.FENCE_MAX_Z >= z.z,
					"zone inside fence: " .. id
				)
			end
			assertEq(HubLayout.coopTowerLitSegments(0, 50000, false), 0, "tower dark at zero")
			assertEq(
				HubLayout.coopTowerLitSegments(25000, 50000, false),
				7,
				"tower half lit at half goal"
			)
			assertEq(HubLayout.coopTowerLitSegments(50000, 50000, false), 14, "tower full at goal")
			assertEq(HubLayout.coopTowerLitSegments(0, 50000, true), 14, "frenzy lights the tower")
			assertTrue(HubLayout.coopMilestoneReached(50000, 50000), "milestone at 50,000")
			assertTrue(not HubLayout.coopMilestoneReached(49999, 50000), "no milestone below goal")
			assertTrue(
				string.find(HubLayout.coopTowerText(12340, 50000), "12,340 / 50,000", 1, true)
					~= nil,
				"tower sign shows live progress"
			)
			assertEq(
				HubLayout.blimpBannerText("sportfolio"),
				"KING: @sportfolio",
				"blimp names the Server King"
			)
			assertEq(HubLayout.blimpBannerText(nil), "KING: —", "blimp falls back to unclaimed")
			assertEq(HubLayout.blimpBannerText("@alex"), "KING: @alex", "blimp avoids double @")
			assertTrue(
				string.find(HubLayout.kingThroneText("sportfolio"), "@sportfolio", 1, true) ~= nil,
				"throne sign names the king"
			)
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "KingThroneSeat", "golden throne seat on the overlook")
			contains(src, "KingThroneRailTop", "golden throne railing")
			contains(src, "KingThroneTelescopeTube", "throne telescope viewpoint")
			contains(src, "CoopTowerSeg_", "neon thermometer tower segments")
			contains(src, "triggerCoopEruption", "tower erupts at the 50,000 goal")
			contains(src, "DemolitionBlimp", "glowing DEMOLITION BLIMP over the hub")
			contains(src, "updateDemolitionBlimp", "blimp LED banner follows the Server King")
		end,
	},
	{
		name = "FP5 items 155/160/164: hall of records, contracts board, friend bonus copy",
		run = function()
			local hall = HubLayout.hallOfRecordsText({
				LifetimePartsBroken = 1234,
				LifetimeDistanceMeters = 98765,
				LifetimeBestChainMultiplier = 5,
				RacesWon = 42,
				CondemnLevel = 3,
			})
			assertEq(
				hall,
				"BUILDINGS SMASHED: 1,234\nTOTAL DISTANCE: 98,765m\nBEST CHAIN: 5X\nRACES WON: 42\nCONDEMN LEVEL: 3",
				"hall lists every lifetime stat"
			)
			local board = HubLayout.contractsBoardText({
				{ title = "Shatter 25 Glass Panels", progress = 12, target = 25 },
				{ title = "Hit a 5x Destruction Chain", progress = 5, target = 5 },
				{ title = "Ride 2 Thermal Updrafts", progress = 1, target = 2 },
			})
			assertTrue(
				string.find(board, "Shatter 25 Glass Panels (12/25)", 1, true) ~= nil,
				"board pins contract progress"
			)
			assertTrue(
				string.find(HubLayout.contractsBoardText({}), "No contracts yet", 1, true) ~= nil,
				"empty board fallback"
			)
			assertEq(HubLayout.friendBonusText({}), "", "no badge without friends")
			assertEq(
				HubLayout.friendBonusText({ "Alex" }),
				"+15% RBL ACTIVE WITH @Alex!",
				"friend bonus names the friend"
			)
			assertTrue(
				string.find(HubLayout.friendBonusText({ "Alex", "Sam" }), "& 1 MORE", 1, true)
					~= nil,
				"multi-friend badge counts the rest"
			)
			contains(
				readSrc("src/server/Data/ProfileCore.lua"),
				"LifetimeDistanceMeters",
				"profile tracks lifetime total distance"
			)
			contains(
				readSrc("src/shared/MetaSystem.lua"),
				"LifetimeDistanceMeters",
				"settled runs accumulate lifetime distance"
			)
			contains(
				readSrc("src/client/HudController.lua"),
				"hallOfRecordsText",
				"hall renders the viewer profile client-locally"
			)
			contains(
				readSrc("src/client/HudController.lua"),
				"contractsBoardText",
				"contracts board renders the viewer contracts"
			)
		end,
	},
	{
		name = "FP5 items 156/158/159/169: sky life, sunset light, daily arrow, runway and steam",
		run = function()
			for _, t in { 0, 37, 1000 } do
				local cp = HubLayout.cloudPositionAt(t, 2)
				assertTrue(cp.x + 220 >= 0 and 220 - cp.x >= 0, "cloud x stays in the sky band")
			end
			assertEq(HubLayout.cloudHeightAt(1), 45, "cloud height band 1")
			assertEq(HubLayout.cloudHeightAt(2), 50, "cloud height band 2")
			for _, bt in { 0, 12, 47 } do
				local bo = HubLayout.birdOrbitAt(bt, 1)
				local radius = math.sqrt(bo.x * bo.x + (bo.z + 44) * (bo.z + 44))
				assertNear(radius, 40, 0.01, "birds circle at a fixed radius")
			end
			assertTrue(2 - math.abs(HubLayout.blimpBobYAt(3)) >= 0, "blimp bob stays gentle")
			local sun = HubLayout.HUB_SUNSET_LIGHTING
			assertTrue(sun.clockTime > 15 and 19 - sun.clockTime > 0, "golden-hour clock time")
			assertTrue(sun.atmosphereGlare >= 0.4, "sun glare over the overlook")
			assertTrue(sun.sunRaysIntensity > 0, "lens sun rays enabled")
			assertTrue(HubLayout.dailyArrowVisible(true, false), "arrow shows when claimable")
			assertTrue(not HubLayout.dailyArrowVisible(true, true), "arrow hides after claim")
			assertTrue(not HubLayout.dailyArrowVisible(false, false), "arrow hides when not ready")
			assertTrue(
				HubLayout.runwayLightOnAt(0, 1) ~= HubLayout.runwayLightOnAt(1, 1),
				"runway lights chase"
			)
			assertTrue(HubLayout.steamPuffActiveAt(0, 0), "steam puffs on cycle start")
			assertTrue(not HubLayout.steamPuffActiveAt(2.9, 0), "steam rests between puffs")
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "HubCloud_", "animated hub clouds")
			contains(src, "HubBird_", "circling hub birds")
			contains(src, "DailySupplyArrowHead", "floating green daily arrow")
			contains(src, "RunwayLightOverlook", "blinking overlook runway lights")
			contains(src, "HydraulicSteam", "hydraulic steam puffs at the pads")
			contains(src, "CastShadow = true", "gantry frames cast crisp shadows")
			contains(src, "HubSunRays", "sun rays effect over the hub")
			contains(
				readSrc("src/client/EffectsController.lua"),
				"setHubLighting",
				"hub sunset restored on return"
			)
		end,
	},
	{
		name = "FP5 items 161/162/163/168/170/172/174/175: inspection, photo spot, fireworks, teleport, ticker, seasonal, invite, music",
		run = function()
			assertEq(HubLayout.rocketTierNumber(160), 4, "power 160 is tier 4")
			assertEq(
				HubLayout.inspectionLabel("Alex", "Heavy Rammer", 160, 2),
				"@Alex: RAM BUILD • TIER 4 • CONDEMN 2",
				"inspection label matches the brief example"
			)
			assertEq(
				HubLayout.inspectionBuildName("Long-Haul Cruiser"),
				"ENDURANCE BUILD",
				"cruiser names endurance"
			)
			assertEq(
				HubLayout.inspectionBuildName("Pinball Striker"),
				"RICOCHET BUILD",
				"pinball names ricochet"
			)
			assertTrue(HubLayout.tierIncreased(140, 160), "tier crossing detected")
			assertTrue(not HubLayout.tierIncreased(160, 170), "same-tier gain is no crossing")
			local ticker = HubLayout.recentRunsTickerText({
				{ name = "Alex", distance = 3120, coresDestroyed = 0 },
				{ name = "Sam", distance = 900, coresDestroyed = 14 },
			})
			assertTrue(
				string.find(ticker, "@Alex hit 3,120m!", 1, true) ~= nil,
				"ticker shows the big run"
			)
			assertTrue(
				string.find(ticker, "@Sam smashed 14 Cores!", 1, true) ~= nil,
				"ticker shows the core smash"
			)
			assertNear(HubLayout.tickerOffsetAt(12, 60), 0, 0.0001, "ticker wraps one span")
			assertTrue(
				HubLayout.tickerOffsetAt(13, 60) - HubLayout.tickerOffsetAt(1, 60) == 0
					or HubLayout.tickerOffsetAt(13, 60) > 0,
				"ticker keeps scrolling"
			)
			assertEq(
				HubLayout.seasonalPreset("skyway_week2").id,
				"skyway_week2",
				"week 2 preset exists"
			)
			assertEq(HubLayout.seasonalPreset("bogus").id, "default", "unknown preset falls back")
			assertTrue(
				HubLayout.seasonalPreset("refinery_week4").clockTime
					> HubLayout.seasonalPreset("default").clockTime,
				"week 4 preset re-lights the sky"
			)
			local mix = HubLayout.HUB_MUSIC_MIX
			assertTrue(mix.flightVolume - mix.hubVolume > 0, "hub music quieter than flight")
			assertTrue(1 - mix.hubPlaybackSpeed > 0, "hub music groovier (slower pitch)")
			assertTrue(mix.crossfadeSeconds > 0, "music crossfade window exists")
			local hubSrc = readSrc("src/server/HubBuilder.lua")
			contains(hubSrc, "PhotoSpotBackdrop", "photo spot backdrop wall")
			contains(hubSrc, "COPY LOADOUT STYLE", "inspection copy-style prompt")
			contains(hubSrc, "triggerPadCelebration", "pad fireworks on PB and tier-up")
			contains(hubSrc, "RecentRunsTicker", "ticker tape strip under the jumbotron")
			contains(hubSrc, "setSeasonalPreset", "seasonal re-skin hook")
			contains(hubSrc, "SeasonalBunting_", "hub bunting on banner poles")
			contains(
				readSrc("src/client/ui/HubSurface.lua"),
				"PromptGameInvite",
				"native invite-friends prompt"
			)
			contains(
				readSrc("src/client/ui/HubSurface.lua"),
				"FriendBonusBadge",
				"friend bonus badge by the invite button"
			)
			contains(
				readSrc("src/client/ui/HubSurface.lua"),
				"GarageButton",
				"left-rail GARAGE teleports to the UI"
			)
			contains(
				readSrc("src/client/AudioController.lua"),
				"crossfadeBgm",
				"launch/return music crossfade"
			)
			contains(
				readSrc("src/server/GameServer.lua"),
				"triggerPadCelebration",
				"server fires pad fireworks"
			)
			contains(
				readSrc("src/server/GameServer.lua"),
				"triggerCondemnSlam",
				"server slams the plunger on prestige"
			)
			contains(
				readSrc("src/server/GameServer.lua"),
				"triggerCoopEruption",
				"server erupts the coop tower at goal"
			)
		end,
	},
	{
		name = "FP5 items 165/166/167/173: asphalt roads, session chevrons, compact walk, spawn ring",
		run = function()
			assertEq(#HubLayout.ROADS, 4, "four asphalt roads")
			local roadIds = {}
			for _, road in HubLayout.ROADS do
				roadIds[road.id] = true
				assertTrue(road.w > 0 and road.d > 0, "road sized: " .. road.id)
			end
			for _, want in { "spawnNorth", "spawnEast", "garageWest", "plazaEast" } do
				assertTrue(roadIds[want] == true, "road reaches district: " .. want)
			end
			assertEq(#HubLayout.crosswalkPositions(), 4, "painted crosswalks at junctions")
			assertEq(HubLayout.chevronStageForRuns(0), "toLaunch", "fresh pilot guided to the pad")
			assertEq(
				HubLayout.chevronStageForRuns(1),
				"toGarage",
				"after Run 1 guided to the garage"
			)
			assertEq(HubLayout.chevronStageForRuns(5), "none", "chevrons retire after Session 1")
			assertTrue(#HubLayout.chevronPositions("toLaunch") > 3, "launch chevrons laid")
			assertTrue(#HubLayout.chevronPositions("toGarage") > 3, "garage chevrons laid")
			assertEq(#HubLayout.chevronPositions("bogus"), 0, "unknown chevron route empty")
			assertTrue(HubLayout.stationWalkWithinLimit(24), "hub walk under 6s at hub speed")
			assertTrue(
				not HubLayout.stationWalkWithinLimit(16),
				"default speed honestly exceeds limit"
			)
			assertTrue(
				HubLayout.MAX_STATION_WALK_SECONDS - HubLayout.maxStationWalkSeconds(24) >= 0,
				"farthest stations within the walk budget"
			)
			assertEq(HubLayout.SPAWN_RING_COUNT, 10, "10-point spawn ring")
			assertTrue(
				HubLayout.spawnRingMinPairDistance() - 2.5 > 0,
				"no two ring points overlap a character width"
			)
			local seen = {}
			for i = 1, HubLayout.SPAWN_RING_COUNT do
				local pt = HubLayout.spawnRingPoint(i)
				local key = tostring(pt.x) .. "," .. tostring(pt.z)
				assertTrue(seen[key] == nil, "ring points distinct")
				seen[key] = true
				local dx = pt.x - HubLayout.SPAWN_X
				local dz = pt.z - HubLayout.SPAWN_Z
				assertNear(math.sqrt(dx * dx + dz * dz), 5, 0.0001, "ring point on the radius")
			end
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "AsphaltRoad_", "asphalt road ribbons")
			contains(src, "Crosswalk_", "painted crosswalk stripes")
			contains(src, "SessionChevron_", "glowing chevron arrows")
			contains(src, "SpawnRingMarker_", "spawn ring markers")
			contains(src, "SpawnLocation_Ring", "extra ring spawn locations")
			contains(
				readSrc("src/client/HudController.lua"),
				"ChevronStage",
				"chevrons toggle per pilot stage"
			)
			contains(
				readSrc("src/client/HudController.lua"),
				"HUB_WALK_SPEED",
				"client applies the hub walk speed"
			)
		end,
	},
}
