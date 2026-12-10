--!nonstrict
--[[
	FP4 Section 5 spec (rows 126-160): 3D hub, podium, signage, social surfaces.

	Drives the pure HubLayout rules HubBuilder lays the hub out from
	(separated sign zones, board text fit, pedestal spacing/prices, pad row,
	podium display kinds, crown hover, coop light-bar, condemn/spectate
	labels, guide-line dashes, takeoff curve, fence budget), plus @lune/fs
	source checks for the Roblox-only surface wiring (HubBuilder parts,
	HubSurface live dot, RunHudSurface spectate bar, AudioController hum).
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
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
			string.format("%s (got %s, want %s)", msg or "mismatch", tostring(got), tostring(want))
		)
	end
end

local function readSrc(path)
	return fs.readFile(path)
end

local function contains(text, needle, msg)
	assertTrue(string.find(text, needle, 1, true) ~= nil, msg or ("missing: " .. needle))
end

return {
	{
		name = "FP4 rows 126/127/128: podium avatar+trophy fallback and crown hover",
		run = function()
			assertEq(
				HubLayout.podiumDisplayKind(1, 3),
				"avatar",
				"rank 1 with entries poses avatar"
			)
			assertEq(
				HubLayout.podiumDisplayKind(3, 3),
				"avatar",
				"rank 3 with entries poses avatar"
			)
			assertEq(
				HubLayout.podiumDisplayKind(1, 0),
				"trophy",
				"empty server shows trophy, not blank step"
			)
			assertEq(
				HubLayout.podiumDisplayKind(2, 1),
				"trophy",
				"rank 2 empty when only #1 exists"
			)
			assertNear(HubLayout.KING_CROWN_HOVER_STUDS, 1.2, 0.0001, "crown hover is 1.2 studs")
			assertNear(
				HubLayout.crownBandCenterOffsetY(1.2),
				1.8,
				0.0001,
				"band centre = head top + 1.2 studs hover"
			)
			assertTrue(
				HubLayout.kingTagOffsetY(1.2, true) > HubLayout.kingTagOffsetY(1.2, false),
				"king tag stacks above the condemn tag when both show"
			)
			assertEq(HubLayout.condemnTagText(3), "★ CONDEMN LV 3", "clean condemn head tag")
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "CreateHumanoidModelFromUserId", "podium loads real avatars")
			contains(src, "PodiumTrophy", "empty ranks mount holographic trophies")
			contains(src, "IsPodiumTrophy", "trophies are cleaned up when an avatar arrives")
			contains(src, "PodiumSpotlight", "#1 step gets the golden spotlight")
			contains(
				src,
				"crownBandCenterOffsetY",
				"crown uses HubLayout hover math (no neon slab)"
			)
			contains(src, "LeftShoulder", "podium avatar struck a triumphant pose")
		end,
	},
	{
		name = "FP4 rows 129/130/131: floor zones separated and every SurfaceGui board fits",
		run = function()
			for _, z in HubLayout.ZONES do
				assertTrue(
					z.x >= HubLayout.FENCE_MIN_X and HubLayout.FENCE_MAX_X >= z.x,
					"zone " .. z.id .. " inside fence (x)"
				)
				assertTrue(
					z.z >= HubLayout.FENCE_MIN_Z and HubLayout.FENCE_MAX_Z >= z.z,
					"zone " .. z.id .. " inside fence (z)"
				)
			end
			assertTrue(
				HubLayout.signZonesSeparated(),
				"leaderboard/jumbotron/cotd/race signs separated"
			)
			assertTrue(HubLayout.signAnglesSeparated(), "signs angularly separated from spawn view")
			for _, id in HubLayout.SIGN_ZONE_IDS do
				local z = HubLayout.ZONE_BY_ID[id]
				assertTrue(
					HubLayout.minPadDistanceTo(z.x, z.z) >= HubLayout.MIN_SIGN_DISTANCE_STUDS,
					"pads clear sign zone " .. id
				)
			end
			for _, b in HubLayout.BOARDS do
				assertTrue(
					HubLayout.boardTextFits(b.widthStuds, b.heightStuds, b.header, b.bodyLines),
					"board fits without clipping: " .. b.name
				)
			end
			-- Negative control: the fit model must honestly reject a bad board.
			assertTrue(not HubLayout.boardTextFits(3, 2, "A VERY LONG HEADER THAT CANNOT FIT", {
				"an extremely long body line that cannot possibly fit here",
			}), "fit model rejects an over-long board")
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "GrassApron", "sunlit tarmac sits on a grass apron with curbs (row 129)")
			contains(src, "SkidMark", "tire skid marks texture the tarmac")
			contains(
				src,
				"LeaderboardWall",
				"legacy blank template slabs cleared from sign sightlines"
			)
			contains(src, "UITextSizeConstraint", "boards clamp TextScaled with constraints")
		end,
	},
	{
		name = "FP4 rows 132/133/134/135: all 4 pedestals populated, spaced 9, prompt 7, bold banner",
		run = function()
			assertEq(HubLayout.PEDESTAL_COUNT, 4, "four pedestals")
			assertEq(HubLayout.PEDESTAL_SPACING_STUDS, 9, "pedestal spacing 9 studs")
			assertEq(HubLayout.PEDESTAL_PROMPT_DISTANCE, 7, "prompt arms at 7 studs only")
			for i = 1, 3 do
				local a = HubLayout.pedestalPosition(i)
				local b = HubLayout.pedestalPosition(i + 1)
				assertNear(math.abs(b.z - a.z), 9, 0.0001, "consecutive pedestals 9 studs apart")
			end
			local gold = HubLayout.pedestalDef(3)
			assertEq(gold.modelKind, "gold_rocket", "Solid Gold Rocket mounts on pedestal #3")
			assertEq(gold.priceRobux, 249, "pedestal #3 is the 249 Robux slot")
			local flame = HubLayout.pedestalDef(4)
			assertEq(flame.modelKind, "flame_orb", "Flame Trail emitter mounts on pedestal #4")
			assertEq(flame.priceRobux, 49, "pedestal #4 is the 49 Robux slot")
			for _, ped in HubLayout.PEDESTALS do
				local item = balance.MONETIZATION[ped.itemId]
				assertTrue(item ~= nil, "pedestal item exists in catalog: " .. ped.itemId)
				assertEq(
					item.priceRobux,
					ped.priceRobux,
					"pedestal price matches catalog for " .. ped.itemId
				)
				assertEq(item.productId, 0, "no invented product IDs on pedestals")
			end
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "PedestalGlassDome", "glass domes top the pedestal columns")
			contains(src, "SpotLight", "pedestal spotlights light the displays")
			contains(src, "DAILY FEATURED SHOP", "bold overhead rotating-shop banner")
			contains(src, "gold_rocket", "gold rocket model builder wired to pedestal #3")
		end,
	},
	{
		name = "FP4 rows 136/137/138/139: west pad row with gantry + decals, CotD truss arch prompt 6",
		run = function()
			assertEq(HubLayout.PAD_COUNT, 10, "10 launch pads")
			assertEq(HubLayout.PAD_ROW_X, -68, "pads line the west side, visible from spawn")
			assertEq(HubLayout.padLabel(1), "PAD 01", "numbered pad decals")
			assertEq(HubLayout.padLabel(10), "PAD 10", "numbered pad decals")
			local seen = {}
			for i = 1, HubLayout.PAD_COUNT do
				local p = HubLayout.padPosition(i)
				local key = tostring(p.x) .. "," .. tostring(p.z)
				assertTrue(seen[key] == nil, "pad positions distinct")
				seen[key] = true
				assertTrue(
					p.z >= HubLayout.FENCE_MIN_Z and HubLayout.FENCE_MAX_Z >= p.z,
					"pad inside fence"
				)
			end
			assertEq(HubLayout.COTD_PROMPT_DISTANCE, 6, "CotD prompt arms only on the trigger pad")
			assertEq(
				HubLayout.cotdArchBody(1546),
				"TODAY'S #1: 1,546m\nMAXED LOANER BUILD",
				"arch sign names today's #1"
			)
			-- The 1,546 example uses a thousands separator; the helper formats plain.
			assertTrue(
				string.find(HubLayout.cotdArchBody(0), "UNCLAIMED", 1, true) ~= nil,
				"empty arch sign"
			)
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "HoloRocketDisplay", "empty pads show a holographic starter rocket")
			contains(src, "buildHoloPadRocket", "pads gleam with rockets even in a fresh server")
			contains(src, "GantryPost", "yellow gantry frames ring the pads")
			contains(src, "CotDHoloCurtain", "blue/gold holo-curtain fills the CotD truss arch")
			contains(src, "updateCotDArchway", "arch sign updates with today's #1 distance")
		end,
	},
	{
		name = "FP4 rows 140/141/142/159: jumbotron slides, no coop sign, frenzy confetti, light-bar",
		run = function()
			assertEq(HubLayout.coopLitSegments(0, 50000, false), 0, "bar dark at zero")
			assertEq(HubLayout.coopLitSegments(24999, 50000, false), 4, "bar fills proportionally")
			assertEq(HubLayout.coopLitSegments(25000, 50000, false), 5, "bar half lit at half goal")
			assertEq(HubLayout.coopLitSegments(50000, 50000, false), 10, "bar full at goal")
			assertEq(HubLayout.coopLitSegments(0, 50000, true), 10, "frenzy lights the whole bar")
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "TODAY'S TOP RUN", "jumbotron cycles the top-run slide")
			contains(src, "SERVER RECORDS", "jumbotron cycles the records slide")
			contains(src, "TIP: RIDE UPDRAFTS", "jumbotron cycles the updraft tip slide")
			contains(src, "JumboLightBar", "light-bar runs up the jumbotron pillars")
			contains(src, "FrenzyConfetti", "golden confetti bursts on frenzy activation")
			assertTrue(
				string.find(src, "CoopDemolitionMeterSign", 1, true) == nil,
				"no redundant 3D coop meter sign (row 141)"
			)
		end,
	},
	{
		name = "FP4 rows 143/144/145/146/147/148: hangar, overlook, props, guide-lines, chest, codes",
		run = function()
			for _, id in { "garage", "overlook", "dailyChest", "codesTerminal", "pedestals" } do
				assertTrue(HubLayout.ZONE_BY_ID[id] ~= nil, "hub zone exists: " .. id)
			end
			assertTrue(HubLayout.dailyReadyForProfile({}, "2026-12-09"), "fresh profile may claim")
			assertTrue(
				not HubLayout.dailyReadyForProfile(
					{ LastDailyLoginDate = "2026-12-09" },
					"2026-12-09"
				),
				"claimed-today profile is not ready"
			)
			local routeIds = {}
			for _, r in HubLayout.GUIDE_ROUTES do
				routeIds[r.id] = true
			end
			for _, want in { "podium", "garage", "racePad", "cotdArch", "pedestals", "launchPads" } do
				assertTrue(routeIds[want] == true, "guide-line route reaches: " .. want)
			end
			local podiumRoute = HubLayout.GUIDE_ROUTES[1]
			local segs = HubLayout.guideDashSegments(podiumRoute)
			assertTrue(#segs > 3, "guide route lays multiple dashes")
			local first = segs[1]
			assertNear(
				first.z,
				podiumRoute.fromZ - HubLayout.GUIDE_DASH_LENGTH * 0.5,
				0.01,
				"first dash at route start"
			)
			assertNear(math.abs(first.yawRad), math.pi / 2, 0.01, "northbound dashes aim along -Z")
			assertTrue(
				HubLayout.totalGuideDashCount() > 40,
				"spawn connects to every district with dashes"
			)
			local src = readSrc("src/server/HubBuilder.lua")
			contains(src, "GarageDisplayRocket", "garage hangar bay shows a rocket")
			contains(src, "ROCKET GARAGE", "glowing garage hangar sign")
			contains(src, "CanyonOverlook", "north viewing deck with glass railing")
			contains(src, "DailyRewardChest", "daily reward chest near spawn")
			contains(src, "CodesTerminal", "codes kiosk in the world")
			contains(src, "RadarDish", "ambient radar dish prop")
			contains(src, "PineTree", "pine trees outside the perimeter fence")
			contains(src, "onPromptDailyChest", "chest prompt claims the daily streak")
			contains(src, "onPromptGarage", "hangar bay opens the garage")
			contains(src, "onPromptCodes", "codes kiosk opens the redeem drawer")
		end,
	},
	{
		name = "FP4 rows 149/150/151: spectate LIVE dot, prev/next bar, condemn lock progress",
		run = function()
			assertTrue(not HubLayout.spectateLiveVisible(0), "no LIVE dot with no flyers")
			assertTrue(HubLayout.spectateLiveVisible(2), "LIVE dot with flyers airborne")
			assertEq(HubLayout.spectateLiveText(0), "SPECTATE", "idle spectate label")
			assertEq(
				HubLayout.spectateLiveText(3),
				"LIVE • 3",
				"live dot carries the flyer count"
			)
			assertEq(HubLayout.spectateStepTarget({ 10, 20, 30 }, 20, 1), 30, "next steps forward")
			assertEq(HubLayout.spectateStepTarget({ 10, 20, 30 }, 30, 1), 10, "next wraps to first")
			assertEq(HubLayout.spectateStepTarget({ 10, 20, 30 }, 10, -1), 30, "prev wraps to last")
			assertEq(
				HubLayout.spectateStepTarget({ 10, 20, 30 }, nil, 1),
				10,
				"no current target starts at first"
			)
			assertEq(HubLayout.spectateStepTarget({}, 10, 1), nil, "empty sky has no step target")
			assertEq(
				HubLayout.spectateBarLabel("@Alex", 1546, 5),
				"SPECTATING @Alex — 1546m (5x)",
				"spectate bar shows name, distance, chain"
			)
			local dmg = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD
			local runs = balance.CONDEMN.MIN_LIFETIME_RUNS
			assertNear(
				HubLayout.condemnFraction(dmg, runs, 0),
				1,
				0.0001,
				"full gate progress at threshold"
			)
			assertNear(
				HubLayout.condemnFraction(dmg * 0.5, runs, 0),
				0.5,
				0.0001,
				"half damage = half progress"
			)
			assertNear(
				HubLayout.condemnFraction(dmg * 2, runs * 2, 1),
				1,
				0.0001,
				"level 2 gate needs double both"
			)
			assertNear(
				HubLayout.condemnFraction(dmg * 3, runs * 3, 2),
				1,
				0.0001,
				"level 3 gate at 3x both"
			)
			assertEq(
				HubLayout.condemnButtonLabel(false, 0.43),
				"🔒 PRESTIGE 43%",
				"locked condemn shows % fill"
			)
			assertEq(
				HubLayout.condemnButtonLabel(true, 1),
				"★ PRESTIGE READY! +25% RBL",
				"ready condemn pops gold"
			)
			local hub = readSrc("src/client/ui/HubSurface.lua")
			contains(hub, "SpectateLiveDot", "hub spectate tile carries the LIVE dot")
			contains(hub, "spectateLiveText", "hub spectate tile label reads LIVE count")
			contains(hub, "condemnButtonLabel", "hub condemn button uses lock/% label")
			local hud = readSrc("src/client/ui/RunHudSurface.lua")
			contains(hud, "STOP SPECTATING", "spectate bar stop button")
			contains(hud, "SpectatePrevButton", "spectate bar prev button")
			contains(hud, "SpectateNextButton", "spectate bar next button")
			contains(hud, "onSpectatePrev", "prev callback wired")
			contains(hud, "onSpectateNext", "next callback wired")
		end,
	},
	{
		name = "FP4 rows 152/153/154/155/156/157/158/160: takeoff, ambient hum, fence, spawn view, pad arrow, race grid, budgets",
		run = function()
			assertNear(HubLayout.takeoffHeightAt(0), 0, 0.0001, "takeoff starts on the pad")
			assertTrue(
				HubLayout.takeoffHeightAt(0.6) > HubLayout.takeoffHeightAt(0.3),
				"takeoff accelerates upward"
			)
			assertNear(
				HubLayout.takeoffHeightAt(2.0), -- FP5 item 151: streak peaks at the 2s mark
				55,
				0.0001,
				"takeoff profile peaks at duration end"
			)
			assertNear(HubLayout.takeoffHeightAt(9), 55, 0.0001, "takeoff height clamps")
			assertNear(
				HubLayout.spawnFacingDot(0, -20),
				1,
				0.0001,
				"spawn faces the podium due north"
			)
			assertNear(HubLayout.spawnFacingDot(0, 80), -1, 0.0001, "spawn does not face backwards")
			assertEq(HubLayout.RACE_PAD_SLOTS, 4, "race pad is a 4-slot grid")
			local offsets = {}
			for slot = 1, 4 do
				local o = HubLayout.raceSlotOffset(slot)
				local key = tostring(o.x) .. "," .. tostring(o.z)
				assertTrue(offsets[key] == nil, "race slot offsets distinct")
				offsets[key] = true
			end
			assertTrue(HubLayout.fencePostCount() >= 70, "perimeter fence posts ring the complex")
			assertEq(HubLayout.SMALL_PROP_FLAGS.CanQuery, false, "small props never query")
			assertEq(HubLayout.SMALL_PROP_FLAGS.CastShadow, false, "small props never cast")
			assertEq(HubLayout.SMALL_PROP_FLAGS.CanTouch, false, "small props never touch")
			local estimate = HubLayout.totalGuideDashCount()
				+ HubLayout.fencePostCount()
				+ 60
				+ 36
				+ 40
			assertTrue(
				HubLayout.HUB_PART_BUDGET > estimate,
				"hub part estimate stays inside the mobile budget"
			)
			local hub = readSrc("src/server/HubBuilder.lua")
			contains(hub, "triggerPadTakeoff", "launch fires the pad takeoff background event")
			contains(hub, "RaceHologram", "spinning RACE hologram above the pad grid")
			contains(hub, "SLOT ", "numbered race slots painted on the pad")
			contains(hub, "CondemnTag", "condemn level badge floats above heads")
			contains(hub, "CanQuery = false", "hub props built query-free")
			local audio = readSrc("src/client/AudioController.lua")
			contains(audio, "HubHumLoop", "hub hydraulic hum loop")
			local hudc = readSrc("src/client/HudController.lua")
			contains(hudc, "updateYourPadMarker", "client marks your assigned pad")
			contains(hudc, "YourPadArrow", "floating YOU arrow over your pad")
			contains(hudc, "spectateStepTarget", "prev/next stepping wired in the controller")
			contains(hudc, "DailyExclaimBar", "chest exclaim hides per-player after claim")
		end,
	},
}
