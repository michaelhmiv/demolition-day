--!nonstrict
--[[
	FP4 Section 6 spec (rows 161-190): Rocket Garage & Visual Morphing.

	Drives the pure GarageLayout rules the Garage surface lays out from
	(ViewportFrame camera, studio lights, turntable, six live stat pills,
	+delta previews, sorted lines, tier milestones/behaviors, BUY labels,
	cosmetic cycles, loadout rename/icon picker, tab text, tints, next-level
	arrows, animated Rubble counter), plus TrackSystem/GameCore behavior
	(BUY +5 atomic single-remote, RESPEC refund-minus-fee, loadout
	save/apply/rename, specialization cores) and @lune/fs source checks for
	the Roblox-only wiring (shared modular chassis, bolt-on flash/chime,
	per-line vector icons, scrollbar/fade, GUI inset, animated blur-out).
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local GarageLayout = require("../src/shared/GarageLayout")
local GameCore = require("../src/shared/GameCore")
local ProfileCore = require("../src/server/Data/ProfileCore")
local TrackSystem = require("../src/shared/TrackSystem")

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

local function contains(text, needle, msg)
	assertTrue(string.find(text, needle, 1, true) ~= nil, msg or ("missing: " .. needle))
end

local function readSrc(path)
	return fs.readFile(path)
end

local function levelsWith(overrides)
	local levels = TrackSystem.defaultLevels()
	for k, v in overrides do
		levels[k] = v
	end
	return levels
end

return {
	{
		name = "FP4 rows 161/162: Garage camera fills ~75% at 40deg FOV, 3-point studio lights + turntable",
		run = function()
			assertEq(GarageLayout.VIEWPORT_FOV, 40, "row 161: FOV is ~40 degrees")
			assertNear(
				GarageLayout.VIEWPORT_FILL_FRACTION,
				0.75,
				0.0001,
				"row 161: 75% fill target"
			)
			local prevDist = 0
			for tier = 0, 4 do
				local spec = GarageLayout.garageCamera(tier)
				assertEq(spec.fov, 40, "tier " .. tier .. " camera FOV")
				assertNear(spec.fillFraction, 0.75, 0.0001, "tier " .. tier .. " fill fraction")
				assertNear(
					GarageLayout.viewportFillFraction(spec.heightStuds, spec.distance, spec.fov),
					0.75,
					0.001,
					"tier " .. tier .. " solved distance lands exactly on 75% fill"
				)
				assertTrue(spec.distance > prevDist, "taller chassis sits farther from camera")
				prevDist = spec.distance
			end
			-- Row 162: exactly three studio lights at distinct positions.
			assertEq(#GarageLayout.STUDIO_LIGHTS, 3, "row 162: 3-point studio rig")
			local seenNames = {}
			local seenPos = {}
			for _, light in GarageLayout.STUDIO_LIGHTS do
				assertTrue(seenNames[light.name] == nil, "light names distinct: " .. light.name)
				seenNames[light.name] = true
				local key = tostring(light.x)
					.. ","
					.. tostring(light.y)
					.. ","
					.. tostring(light.z)
				assertTrue(seenPos[key] == nil, "light positions distinct")
				seenPos[key] = true
				assertTrue(light.brightness > 0, "light " .. light.name .. " actually emits")
			end
			-- Turntable disc rests below the upright rocket's nozzle.
			local discY = GarageLayout.turntableDiscY(0)
			local fuseLen = 6.2
			assertTrue(
				discY < GarageLayout.ROCKET_CENTER_Y - (fuseLen / 2 + 1.0),
				"row 162: turntable disc sits below the rocket nozzle"
			)
			assertTrue(
				GarageLayout.TURNTABLE_SPIN_RADIANS_PER_SEC > 0,
				"row 162: turntable spin rate is live"
			)
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "TurntableDisc", "row 162: disc built in the WorldModel")
			contains(shop, "STUDIO_LIGHTS", "row 162: studio rig drives PointLights")
			contains(shop, "vpCam.CFrame = CFrame.lookAt", "row 161: camera framed via lookAt")
			contains(shop, "garageCamera(morph.chassisTier)", "row 161: camera solved per chassis")
		end,
	},
	{
		name = "FP4 rows 163/170: one shared modular chassis, dramatic per-track fittings",
		run = function()
			-- Row 170 morph thresholds in the pure descriptor.
			local stock = TrackSystem.computeMorph(TrackSystem.defaultLevels())
			assertEq(stock.chassisTier, 0, "stock rocket is Tier 0")
			assertEq(stock.engineNozzleCount, 1, "stock single nozzle")
			assertEq(stock.hullArmorPlates, 0, "stock no armor plates")
			assertEq(stock.warheadPayloadFins, 0, "stock no payload fins")
			assertEq(stock.guidanceStabilizers, 0, "stock no stabilizers")

			assertEq(
				TrackSystem.computeMorph(levelsWith({ throttle_power = 15 })).engineNozzleCount,
				2,
				"Engine 15 bolts on twin nozzles"
			)
			assertEq(
				TrackSystem.computeMorph(levelsWith({ throttle_power = 20, tank_capacity = 10 })).engineNozzleCount,
				3,
				"Engine 30 bolts on the third nozzle"
			)
			assertEq(
				TrackSystem.computeMorph(
					levelsWith({ throttle_power = 20, tank_capacity = 20, fuel_efficiency = 5 })
				).engineNozzleCount,
				4,
				"Engine 45 bolts on quad nozzles"
			)
			assertEq(
				TrackSystem.computeMorph(levelsWith({ max_integrity = 15 })).hullArmorPlates,
				1,
				"Hull 15 bolts on the first armor plate"
			)
			assertTrue(
				TrackSystem.computeMorph(levelsWith({ max_integrity = 10 })).hullNoseReinforced,
				"Hull 10 reinforces the nose"
			)
			assertEq(
				TrackSystem.computeMorph(levelsWith({ mass_class = 20, splash_radius = 4 })).warheadPayloadFins,
				4,
				"Warhead 24 grows four payload fins"
			)
			assertEq(
				TrackSystem.computeMorph(levelsWith({ turn_rate = 20, magnet_radius = 2 })).guidanceStabilizers,
				4,
				"Guidance 22 grows four stabilizers"
			)
			assertTrue(
				TrackSystem.computeMorph(levelsWith({ turn_rate = 10 })).guidanceVectorVanes,
				"Guidance 10 adds vectoring vanes"
			)
			-- Row 179 chassis thresholds shared with the evolution bar.
			assertEq(TrackSystem.chassisTierForTotal(0), 0, "Tier 0 at zero total")
			assertEq(TrackSystem.chassisTierForTotal(12), 1, "Tier 1 at 12 total")
			assertEq(TrackSystem.chassisTierForTotal(48), 2, "Tier 2 at 48 total")
			assertEq(TrackSystem.chassisTierForTotal(110), 3, "Tier 3 at 110 total")
			assertEq(TrackSystem.chassisTierForTotal(190), 4, "Tier 4 (Apex) at 190 total")

			-- Row 163: Garage preview and in-flight rocket share one builder.
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(
				shop,
				"RocketVisuals.buildModularChassis(world, morph, skin, condemnLevel)",
				"row 163: Garage preview builds via the shared chassis builder"
			)
			local visuals = readSrc("src/client/RocketVisuals.lua")
			contains(
				visuals,
				'RocketVisuals.buildModularChassis(folder, morph, skin, condemn, equippedDecal or "")',
				"row 163: in-flight rocket builds via the same builder"
			)
			-- Row 170 fittings exist as named parts in the shared builder.
			for _, partName in
				{
					"SideBoosterL",
					"QuadPodTop",
					"RearBoosterL",
					"GlowIntakeVentL",
					"HullRib_",
					"AblativeShieldPlateL",
					"NoseArmorCollar",
					"PayloadCoreBand_",
					"ShockwaveEmitter_",
					"ProwSpike_",
					"VectorFlapL",
					"CanardL2",
				}
			do
				contains(visuals, partName, "row 170 fitting present: " .. partName)
			end
		end,
	},
	{
		name = "FP4 rows 164/165/166: six live stat pills (no frozen SPLASH) with green +delta previews",
		run = function()
			local stats = TrackSystem.computeStats(TrackSystem.defaultLevels())
			assertEq(
				table.concat(GarageLayout.STAT_PILL_IDS, ","),
				"fuel,hull,speed,damage,turn,magnet",
				"row 165: the six core pills in order"
			)
			assertEq(
				GarageLayout.formatStatPill("fuel", stats),
				"FUEL: 100",
				"fuel pill live at stock"
			)
			assertEq(
				GarageLayout.formatStatPill("hull", stats),
				"HULL: 100",
				"hull pill live at stock"
			)
			assertEq(
				GarageLayout.formatStatPill("speed", stats),
				string.format("SPEED: %d", math.floor(stats.cruiseSpeed + 0.5)),
				"speed pill reads cruise speed"
			)
			-- Row 164: DAMAGE is live from Run 1 (mass class), never frozen 0.0.
			local dmg = GarageLayout.formatStatPill("damage", stats)
			assertEq(dmg, "DAMAGE: 1.0", "row 164: DAMAGE pill is live mass class, not SPLASH 0.0")
			assertTrue(
				string.find(dmg, "0.0", 1, true) == nil,
				"row 164: no frozen 0.0 stat remains"
			)
			-- SPLASH is still accurate where it belongs: the splash card arrow.
			local splashNext = TrackSystem.computeStats(levelsWith({ splash_radius = 1 }))
			assertTrue(splashNext.splashRadius > 0, "splash radius moves with its line")
			local splashArrow = GarageLayout.nextLevelArrowText(
				"0.0 Stud Splash",
				string.format("%.1f Stud Splash", splashNext.splashRadius)
			)
			assertTrue(
				string.find(splashArrow, "0.0 Stud Splash →", 1, true) ~= nil,
				"row 164/185: splash card shows the real next-level radius"
			)
			-- Row 166: selecting a card previews the move in green-delta text.
			local tankNext = TrackSystem.computeStats(levelsWith({ tank_capacity = 1 }))
			assertEq(
				GarageLayout.formatStatDelta("fuel", stats, tankNext),
				"FUEL: 100 → 112 (+12)",
				"row 166: fuel preview shows the jump"
			)
			local thrNext = TrackSystem.computeStats(levelsWith({ throttle_power = 1 }))
			local speedDelta = GarageLayout.formatStatDelta("speed", stats, thrNext)
			assertTrue(
				string.find(speedDelta, "SPEED: ", 1, true) ~= nil
					and string.find(speedDelta, "→", 1, true) ~= nil
					and string.find(speedDelta, "(+", 1, true) ~= nil,
				"row 166: speed preview shows cur → next (+delta): " .. speedDelta
			)
			-- Unmoved stats fall back to the plain pill.
			assertEq(
				GarageLayout.formatStatDelta("hull", stats, tankNext),
				"HULL: 100",
				"row 166: unmoved stat keeps the plain pill"
			)
			-- Pills move when upgrades are bought (live recompute).
			local bought =
				TrackSystem.computeStats(levelsWith({ tank_capacity = 3, mass_class = 2 }))
			assertEq(
				GarageLayout.formatStatPill("fuel", bought),
				"FUEL: 136",
				"fuel pill updates on buy"
			)
			assertTrue(
				GarageLayout.statPillValue(bought, "damage") > 1.0,
				"DAMAGE pill rises with Warhead investment"
			)
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "formatStatDelta", "row 166: card selection fills the delta previews")
			contains(shop, "C.GREEN", "row 166: delta pills tint green")
		end,
	},
	{
		name = "FP4 rows 167/178: every line exposed, maxed lines sink to the bottom",
		run = function()
			for _, trackId in balance.TRACK_ORDER do
				local expected = 0
				for _, line in balance.UPGRADE_LINES do
					if line.trackId == trackId then
						expected += 1
					end
				end
				assertEq(
					#GarageLayout.sortedDisplayLines(trackId, TrackSystem.defaultLevels()),
					expected,
					"row 167: all " .. tostring(expected) .. " lines exposed for " .. trackId
				)
			end
			-- Maxed line sinks below every unmaxed line (row 178).
			local levels = levelsWith({ tank_capacity = 20 })
			local sorted = GarageLayout.sortedDisplayLines("engine", levels)
			assertEq(sorted[#sorted].id, "tank_capacity", "row 178: MAXED line sinks to the bottom")
			for i = 1, #sorted - 1 do
				assertTrue(
					sorted[i].id ~= "tank_capacity",
					"row 178: maxed line not front-and-center"
				)
			end
			-- Denominators are the real rendered maxima (80/100/100/80).
			local maxes = TrackSystem.getTrackMaxSums()
			assertEq(maxes.engine, 80, "engine denominator")
			assertEq(maxes.hull, 100, "hull denominator")
			assertEq(maxes.warhead, 100, "warhead denominator")
			assertEq(maxes.guidance, 80, "guidance denominator")
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "MaxedShimmerBar", "row 178: MAXED cards carry the gold shimmer bar")
			contains(shop, "sortedDisplayLines", "row 167/178: list renders in sorted order")
		end,
	},
	{
		name = "FP4 rows 171/172/173: milestone nodes, ? behaviors modal, NEW ABILITY banner",
		run = function()
			assertEq(
				table.concat(GarageLayout.MILESTONE_NODE_LEVELS, ","),
				"10,20,30,40",
				"row 171: nodes at 10/20/30/40"
			)
			local nodes = GarageLayout.milestoneNodeFractions(80)
			assertEq(#nodes, 4, "row 171: four nodes on an 80-max track")
			assertNear(nodes[1].fraction, 10 / 80, 0.0001, "node 10 sits at 10/80")
			assertNear(nodes[4].fraction, 40 / 80, 0.0001, "node 40 sits at 40/80")
			assertNear(
				GarageLayout.milestoneFraction(17, 40),
				17 / 40,
				0.0001,
				"row 171: fill ties to actual track levels (17/40)"
			)
			assertNear(
				GarageLayout.milestoneFraction(999, 0),
				0,
				0.0001,
				"zero denominator is safe"
			)
			-- Row 172: modal lines list all four behaviors with lock state.
			local locked = GarageLayout.tierBehaviorLines("engine", 0)
			assertEq(#locked, 4, "row 172: four qualitative behaviors per track")
			for _, entry in locked do
				assertEq(entry.unlocked, false, "row 172: behavior locked at sum 0: " .. entry.id)
				assertTrue(
					string.find(entry.line, "🔒", 1, true) ~= nil,
					"row 172: locked face in modal line"
				)
			end
			local atEight = GarageLayout.tierBehaviorLines("engine", 8)
			assertEq(atEight[1].unlocked, true, "row 172: first behavior unlocks at its threshold")
			assertTrue(
				string.find(atEight[1].line, "✓", 1, true) ~= nil,
				"row 172: unlocked face in modal line"
			)
			local allOpen = GarageLayout.tierBehaviorLines("warhead", 40)
			for _, entry in allOpen do
				assertEq(
					entry.unlocked,
					true,
					"row 172: all warhead behaviors open at 40: " .. entry.id
				)
			end
			-- Row 173 banner text.
			assertEq(
				GarageLayout.newAbilityText("Ignition"),
				"★ NEW ABILITY UNLOCKED: IGNITION!",
				"row 173: celebratory banner text"
			)
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "TierInfoButton", "row 172: ? button on the milestone banner")
			contains(shop, "openTierInfoModal", "row 172: ? opens the behaviors modal")
			contains(shop, "MilestoneNode", "row 171: clickable milestone nodes rendered")
			contains(shop, "newAbilityText", "row 173: threshold cross fires the banner")
		end,
	},
	{
		name = "FP4 rows 175/176: BUY +1/+5/MAX labels, atomic stepped buy in one remote",
		run = function()
			assertEq(
				GarageLayout.buyButtonText("single", 1, 1025),
				"BUY +1 • 1,025 RBL",
				"row 175: BUY +1 label with brick-format RBL"
			)
			assertEq(
				GarageLayout.buyButtonText("max", 4, 4350),
				"BUY +4 • 4,350 RBL",
				"row 175: BUY MAX shows the level jump"
			)
			assertEq(GarageLayout.buyModeButtonText("single"), "BUY 1x", "toggle face: single")
			assertEq(
				GarageLayout.buyModeButtonText("five"),
				"BUY +5",
				"row 176: BUY +5 step exists"
			)
			assertEq(GarageLayout.buyModeButtonText("max"), "BUY MAX ✓", "toggle face: max")
			assertEq(GarageLayout.nextBuyMode("single"), "five", "mode cycles to +5")
			assertEq(GarageLayout.nextBuyMode("five"), "max", "mode cycles to MAX")
			assertEq(GarageLayout.nextBuyMode("max"), "single", "mode wraps to single")
			assertEq(GarageLayout.BUY_STEP, 5, "row 176: step is +5")

			-- Preview charges exactly the per-level prices, capped at the step.
			local profile = ProfileCore.defaultData()
			profile.Rubble = 1000000
			local preview = TrackSystem.computeBuyCountPreview(profile, "tank_capacity", 5)
			local expectCost = 0
			for lvl = 0, 4 do
				expectCost += TrackSystem.getUpgradeCost("tank_capacity", lvl) :: number
			end
			assertEq(preview.levelsToBuy, 5, "row 176: preview buys the full +5 step")
			assertEq(preview.totalCost, expectCost, "row 176: preview cost is the exact level sum")
			assertEq(preview.targetLevel, 5, "row 176: preview target level")
			local broke = ProfileCore.defaultData()
			broke.Rubble = 10
			local brokePreview = TrackSystem.computeBuyCountPreview(broke, "tank_capacity", 5)
			assertEq(brokePreview.levelsToBuy, 0, "preview buys nothing when Lv1 is unaffordable")

			-- Atomic stepped buy: one call, exact charge, no partial states.
			local buyer = ProfileCore.defaultData()
			buyer.Rubble = expectCost
			local ok, reason, cost, boughtCt =
				TrackSystem.tryUpgradeLineCount(buyer, "tank_capacity", 5)
			assertTrue(ok, "row 176: stepped buy succeeds: " .. tostring(reason))
			assertEq(boughtCt, 5, "row 176: five levels in one call")
			assertEq(cost, expectCost, "row 176: charged the previewed total")
			assertEq(buyer.Rubble, 0, "row 176: balance drained exactly")
			assertEq(buyer.TrackLevels.tank_capacity, 5, "row 176: level lands at 5")
			local okNo, reasonNo = TrackSystem.tryUpgradeLineCount(buyer, "tank_capacity", 5)
			assertEq(okNo, false, "stepped buy refuses when broke")
			assertEq(reasonNo, "insufficient_rubble", "broke buy reports insufficient_rubble")
			assertEq(buyer.TrackLevels.tank_capacity, 5, "failed buy mutates nothing")

			-- Server handler: buyCount validated, single call settles +5.
			local core = GameCore.create()
			local gp = ProfileCore.defaultData()
			gp.Rubble = 1000000
			GameCore.addPlayer(core, 7001, "GaragePilot", gp)
			local okBad, reasonBad = GameCore.handleUpgradeLine(
				core,
				7001,
				{ lineId = "tank_capacity", buyCount = 6 },
				100.0
			)
			assertEq(okBad, false, "row 176: buyCount > 5 rejected")
			assertEq(reasonBad, "invalid_buy_count", "validation reason")
			local okNan, reasonNan = GameCore.handleUpgradeLine(
				core,
				7001,
				{ lineId = "tank_capacity", buyCount = 0 / 0 },
				101.0
			)
			assertEq(okNan, false, "row 176: NaN buyCount rejected")
			assertEq(reasonNan, "wrong_type", "NaN reason")
			local okBuy, _, buyRes = GameCore.handleUpgradeLine(
				core,
				7001,
				{ lineId = "tank_capacity", buyCount = 5 },
				102.0
			)
			assertTrue(okBuy, "row 176: one remote buys +5")
			assertEq(buyRes.levelsBought, 5, "server reports 5 levels bought")
			assertEq(gp.TrackLevels.tank_capacity, 5, "server profile at level 5")

			local hud = readSrc("src/client/HudController.lua")
			contains(
				hud,
				"buyCount = buyCount",
				"row 176: client sends one upgrade remote per click"
			)
		end,
	},
	{
		name = "FP4 rows 174/180/181: specialization core, cosmetics toggle, loadout save/rename/apply",
		run = function()
			-- Row 174: the four build identities exist as cores.
			local builds = {}
			for _, def in balance.SPECIALIZATIONS do
				builds[def.build] = def.id
			end
			for _, want in { "Endurance", "Ram", "Ricochet", "Speed" } do
				assertTrue(builds[want] ~= nil, "row 174: specialization core exists: " .. want)
			end
			assertEq(#balance.SPECIALIZATIONS, 4, "row 174: exactly four cores")

			-- Row 180: cosmetic cycle walks stock -> owned (sorted) -> stock.
			local owned = { gold = true, chrome = true, flame = false }
			assertEq(
				table.concat(GarageLayout.cosmeticCycleOptions(owned), ","),
				",chrome,gold",
				"row 180: cycle options are stock + owned, sorted, unowned excluded"
			)
			assertEq(
				GarageLayout.nextCosmeticInCycle(owned, ""),
				"chrome",
				"row 180: cycle advances"
			)
			assertEq(
				GarageLayout.nextCosmeticInCycle(owned, "gold"),
				"",
				"row 180: cycle wraps to stock"
			)
			assertEq(
				GarageLayout.cosmeticButtonText("SKIN", "chrome"),
				"SKIN: CHROME",
				"row 180: toggle face shows the equipped pick"
			)
			assertEq(
				GarageLayout.cosmeticButtonText("TRAIL", ""),
				"TRAIL: DEFAULT",
				"row 180: stock face"
			)

			-- Row 181: rename sanitizer is filter-safe and capped.
			assertEq(
				GarageLayout.sanitizeLoadoutName("ram bot!!"),
				"RAM BOT",
				"rename strips unsafe chars"
			)
			assertEq(GarageLayout.sanitizeLoadoutName("!!!"), "", "all-unsafe name is invalid")
			assertEq(
				#GarageLayout.sanitizeLoadoutName("aaaaaaaaaaaaaaaaaaaaaaaaaa"),
				18,
				"rename caps at 18 chars"
			)
			assertTrue(GarageLayout.isValidLoadoutIcon("🚀"), "picker icon accepted")
			assertEq(GarageLayout.isValidLoadoutIcon("X"), false, "off-list icon rejected")
			assertEq(
				GarageLayout.loadoutButtonText(1, true, "RAM BOT", "🚀"),
				"🚀 RAM BOT ✓",
				"row 181: custom loadout face with icon"
			)

			-- Server: SAVE snapshots levels+core+cosmetics; switching applies
			-- the saved preset (owned cosmetics only) and auto-saves outgoing.
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			profile.Rubble = 500000
			profile.TrackLevels.tank_capacity = 3
			profile.OwnedSkins.chrome = true
			profile.EquippedSkin = "chrome"
			GameCore.addPlayer(core, 7002, "LoadoutPilot", profile)
			local okSpec, _, specRes = GameCore.handleSelectSpecialization(
				core,
				7002,
				{ specializationId = builds.Endurance },
				200.0
			)
			assertTrue(okSpec, "row 174: core selection accepted")
			assertEq(
				profile.ActiveSpecialization,
				builds.Endurance,
				"row 174: core active on profile"
			)
			assertTrue(specRes ~= nil, "spec handler returns a payload")
			local okBadSpec = GameCore.handleSelectSpecialization(
				core,
				7002,
				{ specializationId = "nope" },
				201.0
			)
			assertEq(okBadSpec, false, "row 174: unknown core rejected")

			local okSave = GameCore.handleSaveLoadout(core, 7002, { slotIndex = 1 }, 202.0)
			assertTrue(okSave, "row 181: SAVE accepted")
			local saved1 = profile.BuildLoadouts[1]
			assertEq(saved1.savedLevels, true, "row 181: explicit SAVE marks the preset saved")
			assertEq(saved1.levels.tank_capacity, 3, "row 181: preset carries track levels")
			assertEq(saved1.specializationId, builds.Endurance, "row 181: preset carries the core")
			assertEq(saved1.equippedSkin, "chrome", "row 181: preset carries the skin")

			local okTo2 = GameCore.handleSelectLoadout(core, 7002, { slotIndex = 2 }, 203.0)
			assertTrue(okTo2, "switch to BUILD 2 accepted")
			-- Mutate the live build, then switching back must restore BUILD 1
			-- and auto-save the mutated build into BUILD 2.
			profile.TrackLevels.tank_capacity = 7
			profile.EquippedSkin = ""
			profile.ActiveSpecialization = ""
			local okBack = GameCore.handleSelectLoadout(core, 7002, { slotIndex = 1 }, 204.0)
			assertTrue(okBack, "switch back to BUILD 1 accepted")
			assertEq(
				profile.TrackLevels.tank_capacity,
				3,
				"row 181: saved preset levels re-applied"
			)
			assertEq(profile.EquippedSkin, "chrome", "row 181: saved skin re-applied (owned)")
			assertEq(
				profile.ActiveSpecialization,
				builds.Endurance,
				"row 181: saved core re-applied"
			)
			assertEq(
				profile.BuildLoadouts[2].levels.tank_capacity,
				7,
				"row 181: outgoing build auto-saved into BUILD 2"
			)
			-- A preset naming an unowned cosmetic can never grant it.
			profile.BuildLoadouts[1].equippedSkin = "gold"
			profile.EquippedSkin = ""
			local okAgain = GameCore.handleSelectLoadout(core, 7002, { slotIndex = 1 }, 205.0)
			assertTrue(okAgain, "same-slot select accepted")
			assertEq(
				profile.EquippedSkin,
				"",
				"row 181: unowned cosmetic never applied from a preset"
			)

			-- Rename/icon through the server handler.
			local okRename = GameCore.handleRenameLoadout(
				core,
				7002,
				{ slotIndex = 1, name = "ram bot", icon = "🚀" },
				206.0
			)
			assertTrue(okRename, "row 181: rename accepted")
			assertEq(profile.BuildLoadouts[1].name, "RAM BOT", "row 181: name stored sanitized")
			assertEq(profile.BuildLoadouts[1].icon, "🚀", "row 181: icon stored")
			local okBadIcon, badReason =
				GameCore.handleRenameLoadout(core, 7002, { slotIndex = 1, icon = "X" }, 207.0)
			assertEq(okBadIcon, false, "row 181: off-list icon rejected")
			assertEq(badReason, "invalid_icon", "icon rejection reason")

			local hud = readSrc("src/client/HudController.lua")
			contains(hud, "save_loadout", "row 181: SAVE wired to its server action")
			contains(hud, "rename_loadout", "row 181: RENAME/ICON wired to its server action")
			contains(hud, "equip_cosmetic", "row 180: garage toggle wired to equip_cosmetic")
			contains(hud, "select_specialization", "row 174: core selector wired")
		end,
	},
	{
		name = "FP4 rows 168/169/177/182/183/184/185: scrollbar, bolt-on, dim buys, tabs, tints, icons, arrows",
		run = function()
			-- Row 182 tab text.
			assertEq(
				GarageLayout.trackTabText("WARHEAD", 30, 100),
				"WARHEAD 30/100",
				"row 182: live fraction on the tab"
			)
			assertEq(
				GarageLayout.trackTabText("ENGINE", 80, 80),
				"ENGINE ✓",
				"row 182: gold check at 100%"
			)
			assertEq(
				GarageLayout.trackTabText("HULL", 0, 100),
				"HULL 0/100",
				"row 182: zero progress"
			)
			-- Row 183 tints: amber/cyan/crimson/emerald, all distinct.
			local tintKeys = {}
			for _, trackId in { "engine", "hull", "warhead", "guidance" } do
				local tint = GarageLayout.trackTint(trackId)
				tintKeys[table.concat(tint, ",")] = trackId
			end
			assertEq(#GarageLayout.trackTint("engine"), 3, "row 183: tint is an RGB triple")
			local tintCount = 0
			for _ in tintKeys do
				tintCount += 1
			end
			assertEq(tintCount, 4, "row 183: four distinct track tints")
			assertEq(GarageLayout.trackTint("engine")[1], 255, "row 183: Engine tint is amber")
			assertEq(GarageLayout.trackTint("hull")[2], 200, "row 183: Hull tint is cyan")
			assertEq(GarageLayout.trackTint("warhead")[1], 232, "row 183: Warhead tint is crimson")
			assertEq(
				GarageLayout.trackTint("guidance")[2],
				220,
				"row 183: Guidance tint is emerald"
			)
			-- Row 185 arrow text.
			assertEq(
				GarageLayout.nextLevelArrowText("320 Fuel (+22)", "342 Fuel (+22)"),
				"320 Fuel → 342 Fuel (+22)",
				"row 185: current → next (+delta)"
			)
			assertEq(
				GarageLayout.nextLevelArrowText("", "342 Fuel"),
				"342 Fuel",
				"row 185: empty current"
			)
			-- Row 177/168/169/184 surface wiring (Roblox-only).
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "ScrollBarThickness = 7", "row 168: visible scrollbar on the line list")
			contains(shop, "ScrollFadeBottom", "row 168: bottom fade gradient")
			contains(shop, "BoltOnFlash", "row 169: bolt-on flash in the viewport")
			contains(shop, "BOLTED ON!", "row 169: bolt-on burst label")
			contains(
				shop,
				"255, 118, 128",
				"row 177: unaffordable price text is red on a dim button"
			)
			contains(shop, "onNeedMoreRubble", "row 177: dim buy tap routes to Rubble Packs")
			contains(
				shop,
				table.concat({ "trackTint" }, ","),
				"row 183: right panel tinted per active track"
			)
			local theme = readSrc("src/client/ui/UiTheme.lua")
			for _, line in balance.UPGRADE_LINES do
				contains(
					theme,
					'iconKind == "' .. line.id .. '"',
					"row 184: distinct vector icon for " .. line.id
				)
			end
			local hud = readSrc("src/client/HudController.lua")
			contains(hud, "setBoltOnHook", "row 169: bolt-on chime hook")
			local boot = readSrc("src/client/ClientBootstrap.client.lua")
			contains(
				boot,
				"setBoltOnHook(AudioController.playBoltOn)",
				"row 169 + FP5 287: confirmed purchases ring the pneumatic bolt-on (incl. power-up chime)"
			)
		end,
	},
	{
		name = "FP4 rows 179/186/187/188/189/190: tier evolution, launch gap, RESPEC, rolling counter, back fade, inset",
		run = function()
			-- Row 179 evolution text under the chassis name.
			assertEq(
				GarageLayout.tierEvolutionText(100, 360, 2),
				"TIER EVOLUTION T0▸T1▸T2▸T3▸T4 • TIER 2 • 100/360",
				"row 179: evolution ladder with tier and totals"
			)
			local shop = readSrc("src/client/ui/ShopSurface.lua")
			contains(shop, "TierEvolutionLabel", "row 179: evolution label under the chassis name")
			contains(shop, "TierEvolutionProgressBg", "row 179: evolution progress bar")
			-- Row 186 launch/loadout separation.
			assertEq(GarageLayout.LAUNCH_LOADOUT_GAP_PX, 16, "row 186: 16px clear gap")
			contains(shop, "LAUNCH FROM GARAGE!", "row 186: launch button present")
			contains(shop, "LAUNCH_LOADOUT_GAP_PX", "row 186: gap applied in layout math")
			-- Row 187 RESPEC: refund invested minus the 10% fee, atomically.
			assertEq(balance.GARAGE_RESPEC.FEE_FRACTION, 0.10, "row 187: small respec fee")
			local profile = ProfileCore.defaultData()
			profile.TrackLevels.tank_capacity = 2
			profile.TrackLevels.mass_class = 1
			local invested = TrackSystem.investedRubble(profile)
			local expectInvested = 0
			for lvl = 0, 1 do
				expectInvested += TrackSystem.getUpgradeCost("tank_capacity", lvl) :: number
			end
			expectInvested += TrackSystem.getUpgradeCost("mass_class", 0) :: number
			assertEq(invested, expectInvested, "row 187: invested Rubble is the exact level sum")
			local fee = math.floor(invested * balance.GARAGE_RESPEC.FEE_FRACTION + 0.5)
			profile.Rubble = fee
			local okRespec, respecReason, refund, gotFee = TrackSystem.tryRespec(profile)
			assertTrue(okRespec, "row 187: respec succeeds: " .. tostring(respecReason))
			assertEq(gotFee, fee, "row 187: fee charged")
			assertEq(refund, invested - fee, "row 187: refund is invested minus fee")
			assertEq(
				profile.Rubble,
				fee - fee + (invested - fee),
				"row 187: balance reflects fee paid and refund granted"
			)
			assertEq(profile.TrackLevels.tank_capacity, 0, "row 187: tracks zeroed")
			local okEmpty, emptyReason = TrackSystem.tryRespec(profile)
			assertEq(okEmpty, false, "row 187: nothing invested refuses")
			assertEq(emptyReason, "nothing_to_respec", "empty respec reason")
			-- Cannot pay the fee: nothing mutates.
			local poor = ProfileCore.defaultData()
			poor.TrackLevels.tank_capacity = 5
			poor.Rubble = 0
			local poorInvested = TrackSystem.investedRubble(poor)
			assertTrue(poorInvested > 0, "poor profile has invested value")
			local okPoor, poorReason = TrackSystem.tryRespec(poor)
			assertEq(okPoor, false, "row 187: unpaid fee refuses")
			assertEq(poorReason, "insufficient_rubble", "fee refusal reason")
			assertEq(poor.TrackLevels.tank_capacity, 5, "row 187: refused respec mutates nothing")
			-- Through GameCore: loadout presets zeroed too.
			local core = GameCore.create()
			local gp = ProfileCore.defaultData()
			gp.TrackLevels.tank_capacity = 2
			gp.Rubble = 100000
			gp.BuildLoadouts[1].levels.tank_capacity = 2
			gp.BuildLoadouts[1].savedLevels = true
			GameCore.addPlayer(core, 7003, "RespecPilot", gp)
			local okCore, _, respecRes = GameCore.handleRespecTracks(core, 7003, 300.0)
			assertTrue(okCore, "row 187: server respec handler succeeds")
			assertTrue(respecRes.refund > 0, "row 187: server respec refunds")
			assertEq(gp.TrackLevels.tank_capacity, 0, "row 187: live build zeroed server-side")
			assertEq(gp.BuildLoadouts[1].levels.tank_capacity, 0, "row 187: saved preset zeroed")
			assertEq(gp.BuildLoadouts[1].savedLevels, false, "row 187: preset no longer saved")
			contains(shop, "RespecButton", "row 187: RESPEC button in the Garage")
			-- Row 188: Rubble counter rolls smoothly and lands exactly.
			assertTrue(GarageLayout.RUBBLE_ANIM_SECONDS > 0, "row 188: roll duration defined")
			assertEq(
				GarageLayout.animatedRubbleValue(1000, 200, 0),
				1000,
				"row 188: roll starts at old balance"
			)
			assertEq(
				GarageLayout.animatedRubbleValue(1000, 200, 99),
				200,
				"row 188: roll lands on new balance"
			)
			local mid =
				GarageLayout.animatedRubbleValue(1000, 200, GarageLayout.RUBBLE_ANIM_SECONDS / 2)
			assertTrue(mid > 200 and mid < 1000, "row 188: roll passes through intermediate values")
			contains(shop, "animatedRubbleValue", "row 188: counter animates in the surface")
			contains(
				readSrc("src/client/ClientBootstrap.client.lua"),
				"playPurchaseChime",
				"row 188/169: spend lands with the chime"
			)
			-- Row 189: BACK TO HUB cross-fades instead of hard-cutting.
			assertTrue(GarageLayout.BACK_TO_HUB_FADE_SECONDS > 0, "row 189: fade window defined")
			contains(
				readSrc("src/client/ui/UiTheme.lua"),
				"setModalBlurAnimated",
				"row 189: animated blur-out helper"
			)
			contains(
				readSrc("src/client/HudController.lua"),
				"setModalBlurAnimated(false)",
				"row 189: hub return eases the blur away"
			)
			-- Row 190: safe inset applied by the Garage, re-applied on refresh.
			contains(
				readSrc("src/client/ui/UiTheme.lua"),
				"GetGuiInset()",
				"row 190: inset comes from GuiService:GetGuiInset()"
			)
			local _, insetUses = string.gsub(shop, "getSafeTopInset()", "")
			assertTrue(insetUses >= 2, "row 190: inset applied at build and re-applied on refresh")
		end,
	},
}
