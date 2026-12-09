--!nonstrict
--[[
	FP4 Section 9 spec (rows 246-275): open-air landscape, skybox & world
	architecture. Drives the pure Landscape rules and the real
	CanyonGenerator plans (support integrity row 258, building clipping
	row 266, breather clearings row 263, risk pockets row 265, landmark
	cadence/variants row 262, teaching stretch row 267, endless
	generation row 271) and asserts the Roblox-only FieldBuilder /
	EffectsController / RocketVisuals wiring via @lune/fs source checks,
	mirroring v24_flight_feel.spec.
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local Landscape = require("../src/shared/Landscape")
local RunCore = require("../src/shared/RunCore")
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

local function assertNear(got, want, tol, msg)
	if math.abs(got - want) > tol then
		error(
			string.format(
				"%s (got %s, want %s +/- %s)",
				msg or "drift",
				tostring(got),
				tostring(want),
				tostring(tol)
			)
		)
	end
end

local function readSrc(path)
	return fs.readFile(path)
end

local function contains(src, needle, msg)
	assertTrue(string.find(src, needle, 1, true) ~= nil, msg)
end

local SEEDS = { 4242, 999, 777, 12345, 2024 }

return {
	{
		name = "FP4 rows 252/254/275: per-theme sun/ambient/fog + deep sunset + bloom policy",
		run = function()
			local sub = Landscape.THEME_LIGHTING.suburbia
			local main = Landscape.THEME_LIGHTING.main_street
			local con = Landscape.THEME_LIGHTING.construction
			local down = Landscape.THEME_LIGHTING.downtown
			local land = Landscape.THEME_LIGHTING.landmark
			-- Row 254: morning -> midday -> dusty amber -> golden -> sunset.
			assertTrue(
				sub.clockTime < main.clockTime
					and main.clockTime < con.clockTime
					and con.clockTime < down.clockTime
					and down.clockTime < land.clockTime,
				"sun angle must sweep morning to sunset across themes"
			)
			assertTrue(
				Landscape.DEEP_BAND_LIGHTING.clockTime > land.clockTime,
				"deep band flies at dramatic sunset"
			)
			assertEq(
				Landscape.lightingForDistance("suburbia", 7000).clockTime,
				Landscape.DEEP_BAND_LIGHTING.clockTime,
				"deep distance overrides theme with sunset"
			)
			assertEq(
				Landscape.lightingForDistance("downtown", 100).clockTime,
				down.clockTime,
				"near distance uses the theme lighting"
			)
			for themeId, cfg in Landscape.THEME_LIGHTING do
				assertTrue(cfg.fogStart < cfg.fogEnd, themeId .. " fog range inverted")
				assertTrue(cfg.haze >= 1.5 and cfg.haze <= 3.5, themeId .. " haze out of band")
				assertTrue(cfg.glare >= 0.2 and cfg.glare <= 0.5, themeId .. " glare out of band")
			end
			-- Row 275: verified Lighting/Bloom thresholds (no white-out).
			assertTrue(Landscape.lightingPolicyOk(), "lighting policy must verify")
			local pol = Landscape.LIGHTING_POLICY
			assertEq(pol.globalShadows, true, "GlobalShadows stays on at High")
			assertNear(pol.bloomThreshold, 1.05, 0.001, "bloom threshold 1.05")
			assertTrue(pol.bloomIntensity <= 0.5, "bloom intensity capped against wash-out")
			assertTrue(pol.sunRaysIntensity <= 0.25, "sun rays capped")
			-- Wiring: server seeds the policy, client tweens theme+distance.
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(
				fb,
				"Landscape.LIGHTING_POLICY",
				"server lighting from Landscape policy (row 275)"
			)
			contains(
				fb,
				"Landscape.THEME_LIGHTING.suburbia",
				"server starts on suburbia morning (row 254)"
			)
			local ec = readSrc("src/client/EffectsController.lua")
			contains(
				ec,
				"Landscape.lightingForDistance",
				"client theme lighting from Landscape (rows 252/254)"
			)
			contains(
				ec,
				"OutdoorAmbient = rgb3(cfg.outdoorRgb)",
				"client tweens outdoor ambient (row 254)"
			)
			contains(ec, "FogStart = cfg.fogStart", "client tweens fog per theme (row 252)")
			local cb = readSrc("src/client/ClientBootstrap.client.lua")
			contains(
				cb,
				"setThemeLighting(",
				"bootstrap forwards theme+distance to lighting (row 254)"
			)
		end,
	},
	{
		name = "FP4 rows 246/248/249/250/268: pooled exterior plans, palettes, soft contrast",
		run = function()
			for _, themeId in { "suburbia", "construction", "main_street", "downtown", "landmark" } do
				assertEq(
					Landscape.exteriorTotalFor(themeId),
					14,
					themeId .. " exterior plan must be 14 pooled instances (rows 246/248)"
				)
				assertTrue(
					Landscape.exteriorTotalFor(themeId) <= Landscape.MAX_EXTERIOR_PER_SEGMENT,
					themeId .. " exterior over the 15-instance budget"
				)
			end
			local flags = Landscape.EXTERIOR_FLAGS
			assertEq(flags.Anchored, true, "exterior Anchored=true")
			assertEq(flags.CanCollide, false, "exterior CanCollide=false")
			assertEq(flags.CanTouch, false, "exterior CanTouch=false")
			assertEq(flags.CanQuery, false, "exterior CanQuery=false")
			assertEq(flags.CastShadow, false, "exterior CastShadow=false")
			-- Row 268: backdrops stay soft; the red explosive out-saturates them.
			assertTrue(Landscape.exteriorContrastOk(), "exterior contrast ceiling violated")
			assertTrue(
				Landscape.saturationOf(Landscape.EXPLOSIVE_RGB) > Landscape.EXTERIOR_MAX_SATURATION,
				"explosive red must pop against soft exteriors"
			)
			assertEq(#Landscape.SKYLINE_PALETTES, 4, "four muted skyline palettes (row 249)")
			local seenPal: { [string]: boolean } = {}
			for _, rgb in Landscape.SKYLINE_PALETTES do
				seenPal[table.concat(rgb, ",")] = true
			end
			local palCount = 0
			for _ in seenPal do
				palCount += 1
			end
			assertEq(palCount, 4, "skyline palettes must be distinct (row 249)")
			-- Wiring stays inside the same budget in the builder.
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "PineCanopy", "suburbia pine canopy clusters (row 246)")
			contains(fb, "FarRidge", "suburbia far ridges (row 246)")
			contains(fb, "WhiteFence", "white fences (row 246)")
			contains(fb, "LatticeBeam", "construction lattice girders (row 250)")
			contains(fb, "HighwayOverpass", "construction overpasses (row 250)")
			contains(fb, "HighwayOverpassPier", "overpasses rest on piers (row 258)")
			contains(fb, "150, 232, 255", "uniform cyan lit windows (row 249)")
			contains(fb, "SkylineSpire", "roof spires (row 249)")
			contains(fb, "SkylineSetback", "roof setbacks (row 249)")
			contains(fb, '"pine_trunk"', "pooled pine trunks (row 248)")
		end,
	},
	{
		name = "FP4 row 247/253: localized hex boundary shimmer + horizon fog fade-in",
		run = function()
			assertEq(Landscape.BOUNDARY_SHIMMER_DISTANCE, 15, "shimmer reaches 15 studs")
			assertEq(Landscape.BOUNDARY_HEX_COLS, 4, "hex grid 4 cols")
			assertEq(Landscape.BOUNDARY_HEX_ROWS, 3, "hex grid 3 rows")
			assertNear(Landscape.boundaryShimmerT(0), 1, 0.001, "shimmer full at the wall")
			assertNear(Landscape.boundaryShimmerT(15), 0, 0.001, "shimmer gone at 15 studs")
			assertNear(Landscape.boundaryShimmerT(7.5), 0.5, 0.001, "shimmer half at 7.5 studs")
			assertEq(Landscape.boundaryShimmerTransparency(15), 1, "invisible past 15 studs")
			assertNear(
				Landscape.boundaryShimmerTransparency(0),
				0.42,
				0.001,
				"contact patch visible"
			)
			-- Row 253: far segments fade in smoothly, never pop.
			assertEq(Landscape.horizonFadeTransparency(100), 0, "near geometry fully opaque")
			assertEq(Landscape.horizonFadeTransparency(380), 0, "fade starts at 380 studs")
			assertNear(Landscape.horizonFadeTransparency(450), 0.5, 0.001, "mid fade")
			assertNear(Landscape.horizonFadeTransparency(9999), 0.95, 0.001, "fade saturates")
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "BoundaryHexCell_", "hex-cell grid built on the rig (row 247)")
			contains(
				rv,
				"Landscape.boundaryShimmerTransparency",
				"shimmer fade from Landscape (row 247)"
			)
			contains(rv, "placeCells", "hex patch placement (row 247)")
			local ec = readSrc("src/client/EffectsController.lua")
			contains(ec, "Landscape.horizonFadeTransparency", "client horizon fade (row 253)")
			contains(ec, "Landscape.beaconTransparency", "beacon blink from Landscape (row 269)")
			contains(ec, "HorizonRidgeL", "endless horizon silhouettes (row 251)")
		end,
	},
	{
		name = "FP4 rows 261/272: theme roads + painted 500m distance markers",
		run = function()
			local sub = Landscape.roadForTheme("suburbia")
			local main = Landscape.roadForTheme("main_street")
			local con = Landscape.roadForTheme("construction")
			local down = Landscape.roadForTheme("downtown")
			assertTrue(
				main.id ~= sub.id and con.materialName ~= sub.materialName,
				"roads differ per theme"
			)
			assertEq(#down.laneDashXs, 3, "downtown flies a 4-lane avenue (3 dash lines)")
			assertEq(#sub.laneDashXs, 1, "suburbia is a quiet two-lane street")
			assertEq(con.crosswalkKind, "plain", "dusty construction has no zebra")
			assertEq(main.crosswalkKind, "brick_zebra", "main street brick crosswalk")
			assertEq(Landscape.distanceMarkerForSegment(0, 68), nil, "no marker in opener")
			assertEq(Landscape.distanceMarkerForSegment(1400, 1468), nil, "no marker off-boundary")
			assertEq(Landscape.distanceMarkerForSegment(1450, 1518), 1500, "1500m marker segment")
			assertEq(Landscape.distanceMarkerForSegment(2950, 3018), 3000, "3000m marker segment")
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "RoadSlab", "pooled road slab (rows 261/274)")
			contains(
				fb,
				"Landscape.distanceMarkerForSegment",
				"tarmac markers from Landscape (row 261)"
			)
			contains(fb, "PixelsPerStud = 14", "crisp tarmac marker text (row 261)")
			contains(fb, "roadDef.laneDashXs", "dash lines from theme road def (row 272)")
			contains(fb, "FireHydrant", "roadside hydrant dressing (row 260)")
			contains(fb, "TrafficCone", "traffic cone dressing (row 260)")
			contains(fb, '"curb"', "curbs recycled through the pool (rows 260/274)")
		end,
	},
	{
		name = "FP4 rows 258/266: no unsupported parts, no building-to-building clipping",
		run = function()
			local checked = 0
			for _, seed in SEEDS do
				for segIdx = 1, 120 do
					local plan = CanyonGenerator.generateSegment(seed, segIdx, false)
					checked += 1
					local unsupported = Landscape.unsupportedParts(plan)
					assertTrue(
						#unsupported == 0,
						string.format(
							"seed=%d seg=%d unsupported: %s",
							seed,
							segIdx,
							table.concat(unsupported, ",")
						)
					)
					local clips = Landscape.buildingClips(plan)
					assertTrue(
						#clips == 0,
						string.format(
							"seed=%d seg=%d clips: %s/%s d=%.2f",
							seed,
							segIdx,
							if #clips > 0 then clips[1].a else "?",
							if #clips > 0 then clips[1].b else "?",
							if #clips > 0 then clips[1].depth else 0
						)
					)
				end
			end
			assertEq(checked, 600, "sampled 600 generated segments")
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, '_Stand"', "props grounded on visible stands (row 258)")
		end,
	},
	{
		name = "FP4 rows 263/264/265: breather clearings, verticality, risk pockets",
		run = function()
			local breatherTotal, breatherClear = 0, 0
			local riskTotal, riskOk = 0, 0
			local verticalTotal, verticalBoth = 0, 0
			local streetTotal, streetBoth = 0, 0
			for _, seed in SEEDS do
				for segIdx = 1, 120 do
					local plan = CanyonGenerator.generateSegment(seed, segIdx, false)
					if plan.archetypeId == "breather_gap" then
						breatherTotal += 1
						if Landscape.isBreatherClear(plan) then
							breatherClear += 1
						end
					end
					local hasRisk = false
					for _, slot in plan.pickups do
						if slot.lineType == "risk" and slot.kind ~= "empty" then
							hasRisk = true
						end
					end
					if hasRisk then
						riskTotal += 1
						if Landscape.hasRiskPocket(plan) then
							riskOk += 1
						end
					end
					local hasLow, hasHigh = false, false
					for _, part in plan.parts do
						if Landscape.partTop(part) < 22 then
							hasLow = true
						end
						if Landscape.partBottom(part) > 23 then
							hasHigh = true
						end
					end
					verticalTotal += 1
					if hasLow and hasHigh then
						verticalBoth += 1
					end
					if plan.archetypeId == "street_row" then
						streetTotal += 1
						if hasLow and hasHigh then
							streetBoth += 1
						end
					end
				end
			end
			assertTrue(breatherTotal >= 10, "sample must include breather gaps")
			assertEq(breatherClear, breatherTotal, "every breather clearing stays open (row 263)")
			assertTrue(riskTotal >= 10, "sample must include risk pockets")
			assertEq(riskOk, riskTotal, "every risk pickup is barrier-guarded (row 265)")
			-- Row 264: measured 497/600 (83%) ship-wide; street rows pair
			-- low storefronts with the aerial catwalk every time.
			assertTrue(
				verticalBoth / verticalTotal >= 0.75,
				string.format("verticality both-bands %d/%d < 75pct", verticalBoth, verticalTotal)
			)
			assertEq(
				streetBoth,
				streetTotal,
				"every street row pairs low + aerial catwalk (row 264)"
			)
		end,
	},
	{
		name = "FP4 rows 262/267/271: landmark variants, teaching stretch, endless generator",
		run = function()
			-- Row 262: landmark segments carry a core; variants rotate.
			local variantsSeen: { [string]: boolean } = {}
			local landmarkChecked = 0
			for _, seed in SEEDS do
				for segIdx = 1, 120 do
					local plan = CanyonGenerator.generateSegment(seed, segIdx, false)
					if Landscape.isLandmarkSegment(plan.segmentIndex, plan.archetypeId) then
						landmarkChecked += 1
						assertTrue(
							Landscape.landmarkSegmentOk(plan),
							string.format("seed=%d seg=%d landmark lacks a core", seed, segIdx)
						)
						variantsSeen[Landscape.landmarkVariantFor(segIdx)] = true
					end
				end
			end
			assertTrue(landmarkChecked >= 100, "sample must cover landmark cadence")
			for _, variant in Landscape.LANDMARK_VARIANTS do
				assertTrue(
					variantsSeen[variant] == true,
					"landmark variant never rotates in: " .. variant
				)
			end
			assertEq(Landscape.LANDMARK_CADENCE_SEGMENTS, 5, "landmark every 5th segment (~340m)")
			-- Row 267: fresh profiles get the wide teaching stretch over
			-- the first 150m+ (3 segments); returning profiles do not.
			for segIdx = 1, Landscape.TEACHING_SEGMENTS do
				local teach = CanyonGenerator.generateSegment(4242, segIdx, true)
				assertTrue(teach.isTeaching, "teaching segment " .. segIdx)
				assertTrue(
					Landscape.teachingPlanOk(teach),
					"teaching plan invariant broken on segment " .. segIdx
				)
			end
			local afterTeach =
				CanyonGenerator.generateSegment(4242, Landscape.TEACHING_SEGMENTS + 1, true)
			assertTrue(not afterTeach.isTeaching, "segment 4 must be a normal segment")
			local returning = CanyonGenerator.generateSegment(4242, 1, false)
			assertTrue(not returning.isTeaching, "returning profiles never see teaching stretch")
			-- Row 271: generation never terminates — the run always has
			-- plans through current segment + lookahead, past 3,000m.
			local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
			RunCore.ensureSegmentsAhead(run, 45, Landscape.LOOKAHEAD_SEGMENTS)
			assertTrue(run.highestSegmentGenerated >= 51, "solo run generates past segment 45")
			assertTrue(run.segments[45] ~= nil, "segment 45 plan present")
			assertEq(run.segments[45].distanceStart, 2992, "segment 45 starts at 2,992m")
			assertEq(
				Landscape.requiredLastSegment(3000, balance.SEGMENT_LENGTH_STUDS),
				51,
				"builder must have plans through current+lookahead at 3,000m"
			)
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "ensureMatchSegment", "race courses extend on demand (row 271)")
			contains(gs, "curSeg + 6", "race builder keeps 6 segments ahead (row 271)")
		end,
	},
	{
		name = "FP4 rows 255/256/257/259/270/273: building architecture, cores, roofs, materials, shadows",
		run = function()
			-- Row 259: four materials are pairwise distinct.
			local mats = { "glass", "wood", "stone", "steel" }
			for i = 1, #mats do
				for j = i + 1, #mats do
					local a = Landscape.materialVisual(mats[i]).rgb
					local b = Landscape.materialVisual(mats[j]).rgb
					assertTrue(
						a[1] ~= b[1] or a[2] ~= b[2] or a[3] ~= b[3],
						mats[i] .. " and " .. mats[j] .. " visuals collide"
					)
				end
			end
			assertEq(Landscape.materialVisual("glass").trim, "dark_mullions", "glass mullion kit")
			assertEq(Landscape.materialVisual("steel").trim, "hazard_stripe", "steel hazard kit")
			assertTrue(
				Landscape.materialVisual("glass").transparency > 0.2,
				"glass stays translucent"
			)
			-- Row 270: selective CastShadow policy.
			assertEq(Landscape.castShadowFor("glass", 40, "wall"), false, "glass never casts")
			assertEq(Landscape.castShadowFor("steel", 4, "wall"), true, "steel always casts")
			assertEq(Landscape.castShadowFor("wood", 4, "wall"), false, "short wood does not cast")
			assertEq(Landscape.castShadowFor("wood", 12, "wall"), true, "tall wood casts")
			assertEq(Landscape.castShadowFor("glass", 6, "core"), true, "cores always cast")
			-- Rows 255/256/257/273 wiring in the builder.
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "_PitchRoofL", "pitched suburbia roofs (row 255)")
			contains(fb, "_ScaffoldBrace", "scaffold X-braces (row 255)")
			contains(fb, "_WarehouseBay", "multi-bay warehouse doors (row 255)")
			contains(fb, "_TrussDiag", "skybridge truss diagonals (rows 255/262)")
			contains(fb, "_BillboardAd", "giant billboard ad face (row 262)")
			assertTrue(
				Landscape.isTrimEligibleRoof("seg_1_twr1_s2_slab", "roof"),
				"tower slabs take roof trim (row 257)"
			)
			assertTrue(
				Landscape.isTrimEligibleRoof("seg_1_wt1_deck", "roof"),
				"water-tower decks take roof trim (row 257)"
			)
			contains(fb, "_ParapetFront", "roof parapets (row 257)")
			contains(fb, "_ACUnit", "roof AC units (row 257)")
			contains(fb, "_Skylight", "roof skylights (row 257)")
			contains(fb, "_Mullion", "glass mullions (row 259)")
			contains(fb, "_MullionCross", "glass cross mullion (row 259)")
			contains(fb, "_CourseStrip", "chunky stone courses (row 259)")
			contains(fb, "_FramingBatten", "wood framing battens (row 259)")
			contains(fb, "_FramingStrip", "wood framing trim (row 259)")
			contains(fb, "_FoundationStrip", "stone foundation strip (row 259)")
			contains(fb, "_HazardBlock_", "steel hazard blocks (row 259)")
			contains(fb, "WeakPointHazardBlack_", "yellow/black weak-point sleeves (row 273)")
			contains(fb, "_TowerBand", "red-and-white water tower (row 256)")
			contains(fb, "_SideTank", "refinery side tanks (row 256)")
			contains(fb, "_ClockFace", "clocktower face (row 256)")
			contains(fb, "_SuspensionCable", "suspension cables (row 256)")
			contains(fb, "Landscape.materialVisual", "materials from Landscape table (row 259)")
			contains(fb, "Landscape.castShadowFor", "selective shadows (row 270)")
			contains(fb, "Landscape.isTrimEligibleRoof", "roof trim eligibility (row 257)")
		end,
	},
	{
		name = "FP4 rows 248/269/274: pooled recycling + zero-physics background animation",
		run = function()
			-- Row 269 pure curves.
			assertNear(Landscape.craneJibYaw(0, 0), 0, 0.001, "crane jib starts neutral")
			assertTrue(math.abs(Landscape.craneJibYaw(4, 0)) > 0.01, "crane jib sways over time")
			assertTrue(Landscape.beaconOnAt(0), "beacon on at t=0")
			assertTrue(not Landscape.beaconOnAt(0.6), "beacon off at t=0.6 (2Hz blink)")
			assertNear(Landscape.beaconTransparency(0), 0.05, 0.001, "beacon lit transparency")
			assertNear(Landscape.beaconTransparency(0.6), 0.85, 0.001, "beacon dark transparency")
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "exteriorPool", "exterior parts pooled (rows 248/274)")
			contains(fb, "recycleExteriorFolder", "segment despawn recycles pooled parts (row 274)")
			contains(fb, "RotatingCraneBoom", "crane jibs tagged for animation (row 269)")
			contains(fb, "CranePivotX", "crane jib pivot stored at build (row 269)")
			contains(fb, '"parked_car"', "parked cars pooled (rows 260/274)")
			contains(fb, "ParkedCarCabin", "parked car cabin keeps its part name (rows 260/274)")
			contains(fb, '"streetlamp"', "streetlamps pooled (rows 260/274)")
			-- Stale animation flags must never survive a pool recycle.
			contains(
				fb,
				'SetAttribute("RotatingCraneBoom", nil)',
				"pool clears stale crane flags (row 274)"
			)
			contains(
				fb,
				'SetAttribute("BlinkingBeacon", nil)',
				"pool clears stale beacon flags (row 274)"
			)
			local ec = readSrc("src/client/EffectsController.lua")
			contains(ec, "Landscape.craneJibYaw", "client applies crane sway (row 269)")
			contains(ec, "CranePivotX", "client sweeps jib around mast pivot (row 269)")
			contains(ec, "CraneBaseOffsetX", "client uses stored jib base offset (row 269)")
			contains(ec, "Landscape.beaconTransparency", "client applies beacon blink (row 269)")
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "despawnPassedSegments", "passed segments despawn+recycle (row 274)")
		end,
	},
	{
		name = "FP4 rows 251/260: daytime skybox/clouds + roadside dressing present",
		run = function()
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "StylizedClouds", "volumetric daytime clouds (row 251)")
			contains(fb, "CanyonSky", "celestial sky with sun (row 251)")
			contains(fb, "StarCount = 0", "no stars in the daytime skybox (row 251)")
			contains(fb, "ParkedCarBody", "parked cars (row 260)")
			contains(fb, "StreetLampL", "streetlamps (row 260)")
			contains(fb, '"RoadsideTrunk"', "urban roadside trees (row 260)")
			local ec = readSrc("src/client/EffectsController.lua")
			contains(ec, "HorizonFar", "far horizon silhouette closes the canyon (row 251)")
		end,
	},
}
