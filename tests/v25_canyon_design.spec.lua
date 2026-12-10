--!nonstrict
--[[
	FP5 Section 4 spec (items 76-100): procedural canyon design,
	set-pieces & pacing grammar. Drives the real CanyonGenerator plans
	(fork/slalom/interchange/gauntlet overlays, five signature
	set-pieces, sightline rule, breather valleys, updraft exit rewards,
	sideline tankers, anti-repeat pickup lanes, daily twist biases,
	landmark core spacing, fork-inclusive net-fuel) plus the pure
	Landscape rules (visual bands, corridor widths, elevation,
	mileposts, chevrons, roadside props, silhouettes, moving-prop math)
	and @lune/fs source checks for the FieldBuilder/EffectsController
	wiring. Item 99 (safe flight tube) lives in generator_quality.spec.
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

local SEEDS = { 101, 202, 303, 404, 505 }

local function partsWithVariant(plan, variant)
	local found = {}
	for _, q in plan.parts do
		if q.variant == variant then
			table.insert(found, q)
		end
	end
	return found
end

local function pickupsWithIdPart(plan, needle)
	local found = {}
	for _, slot in plan.pickups do
		if string.find(slot.id, needle, 1, true) ~= nil then
			table.insert(found, slot)
		end
	end
	return found
end

return {
	{
		name = "FP5 items 76/77/78/97: fork lanes, slalom rings, interchange decks, steel gauntlet",
		run = function()
			local forks, forkTankers, slalomChecked, decks, gauntlets, weaveOk = 0, 0, 0, 0, 0, 0
			for _, seed in SEEDS do
				for i = 1, 300 do
					local p = CanyonGenerator.generateSegment(seed, i, false)
					if p.isForkSegment then
						forks += 1
						-- Left lane: glass panels + guaranteed Shield Cell.
						assertTrue(
							#partsWithVariant(p, "fork_glass") >= 2,
							"fork left lane glass panels (item 76)"
						)
						assertEq(
							#pickupsWithIdPart(p, "fork_shield"),
							1,
							"fork left lane Shield Cell (item 76)"
						)
						-- Right lane: stone tower core + Fuel Tanker (the
						-- core itself is a steel bank vault downtown).
						local rightCore, stoneLane = false, false
						for _, q in p.parts do
							if q.isCore and q.position[1] > 10 then
								rightCore = true
							end
							if q.materialId == "stone" and q.position[1] > 10 then
								stoneLane = true
							end
						end
						assertTrue(rightCore, "fork right lane guards a core (item 76)")
						assertTrue(stoneLane, "fork right lane is heavy stone (item 76)")
						if #partsWithVariant(p, "fork_tanker") == 1 then
							forkTankers += 1
						end
					end
					if p.archetypeId == "pickup_slalom" then
						slalomChecked += 1
						assertTrue(
							p.skyBonusRing ~= nil,
							"slalom segment carries a Sky Bonus Ring (item 77)"
						)
						assertNear(
							p.skyBonusRing.position[2],
							balance.PICKUPS.SKY_RING_Y,
							0.001,
							"slalom ring altitude (item 77)"
						)
						local wantX = if i % 2 == 0 then -16 else 16
						if math.abs(p.skyBonusRing.position[1] - wantX) < 0.001 then
							weaveOk += 1
						end
					end
					local deckList = partsWithVariant(p, "highway_interchange")
					for _, q in deckList do
						if q.kind == "roof" then
							decks += 1
							assertTrue(
								p.skyBonusRing ~= nil,
								"interchange carries the over-deck ring (item 78)"
							)
							assertNear(
								p.skyBonusRing.position[3],
								q.position[3] - 16,
								0.001,
								"ring rides the over-deck line (item 78)"
							)
							local pillars = 0
							for _, dep in q.supportedBy do
								if string.find(dep, "pillar", 1, true) ~= nil then
									pillars += 1
								end
							end
							assertEq(pillars, 2, "deck rests on both tunnel pillars (item 78)")
							break
						end
					end
					if p.isSteelGauntlet then
						gauntlets += 1
						local panels = partsWithVariant(p, "steel_gauntlet")
						local leftEdge, rightEdge = nil, nil
						for _, q in panels do
							if q.kind == "wall" and q.position[1] < 0 then
								leftEdge = q.position[1] + q.size[1] * 0.5
							elseif q.kind == "wall" then
								rightEdge = q.position[1] - q.size[1] * 0.5
							end
						end
						assertTrue(
							leftEdge ~= nil and rightEdge ~= nil,
							"gauntlet frames present (item 97)"
						)
						assertNear(
							(rightEdge - leftEdge),
							2 * balance.CANYON_FP5.GAUNTLET_GAP_HALF_WIDTH,
							0.001,
							"gauntlet centre gap is 20 studs (item 97)"
						)
					end
				end
			end
			assertTrue(forks > 50, "sample must include many forks (item 76)")
			assertTrue(forkTankers / forks > 0.9, "fork tanker guards the right lane (item 76)")
			assertTrue(slalomChecked > 20, "sample must include slalom stretches (item 77)")
			-- Item 89 outranks item 77 when the authored exit span cannot
			-- land spot-free: the ring then sits on the updraft exit line
			-- instead of the weave line (still a glowing ring either way).
			assertTrue(
				weaveOk / math.max(1, slalomChecked) >= 0.7,
				"slalom rings mostly weave left/right (item 77)"
			)
			assertTrue(decks > 5, "sample must include interchange decks (item 78)")
			assertTrue(gauntlets > 5, "sample must include steel gauntlets (item 97)")
		end,
	},
	{
		name = "FP5 items 79-83: five signature set-pieces appear with their features",
		run = function()
			local seen: { [string]: number } = {}
			local firstWith: { [string]: any } = {}
			local refineryTanks, refineryCrane2 = false, false
			for _, seed in SEEDS do
				for i = 1, 300 do
					local p = CanyonGenerator.generateSegment(seed, i, false)
					if p.signatureId ~= nil then
						seen[p.signatureId] = (seen[p.signatureId] or 0) + 1
						if firstWith[p.signatureId] == nil then
							firstWith[p.signatureId] = p
						end
						if p.signatureId == "refinery" then
							if #partsWithVariant(p, "refinery_tank") == 3 then
								refineryTanks = true
							end
							for _, q in p.parts do
								if string.find(q.id, "crane2_cable", 1, true) ~= nil then
									refineryCrane2 = true
								end
							end
						end
					end
				end
			end
			for _, sigId in
				{
					"cul_de_sac",
					"clocktower_square",
					"refinery",
					"twin_skybridge",
					"suspension_bridge",
				}
			do
				assertTrue((seen[sigId] or 0) >= 3, "signature appears in sample: " .. sigId)
			end
			-- Cul-de-Sac: water tower core + houses + glass fence.
			local cul = firstWith["cul_de_sac"]
			local culCore, culShops, culFence = false, 0, 0
			for _, q in cul.parts do
				if q.variant == "water_tower" then
					culCore = true
				end
				if
					string.find(q.id, "_shop", 1, true) ~= nil
					and string.find(q.id, "_roof", 1, true) ~= nil
				then
					culShops += 1
				end
			end
			culFence = #partsWithVariant(cul, "culdesac_fence")
			assertTrue(culCore, "cul-de-sac centres on its water tower (item 79)")
			assertTrue(culShops >= 1, "cul-de-sac houses ring the tower (item 79)")
			assertTrue(culFence >= 1, "cul-de-sac glass fence approach (item 79)")
			-- Clocktower Square: brick tower + archway fuel + storefronts.
			local clock = firstWith["clocktower_square"]
			assertEq(
				#pickupsWithIdPart(clock, "clocktower_fuel"),
				1,
				"clocktower archway fuel cell (item 80)"
			)
			local clockCore = false
			for _, q in clock.parts do
				if q.isCore and q.materialId == "stone" then
					clockCore = true
				end
			end
			assertTrue(clockCore, "clocktower is a tall brick (stone) tower (item 80)")
			-- Refinery: 3-tank chain depot + twin crane boom.
			assertTrue(refineryTanks, "refinery 3-tank propane depot (item 81)")
			assertTrue(refineryCrane2, "refinery second crane boom (item 81)")
			-- Twin Skybridge: 3 stacked panels between two towers.
			local twin = firstWith["twin_skybridge"]
			local twinPanels = partsWithVariant(twin, "twin_skybridge")
			assertEq(#twinPanels, 3, "twin skybridge has 3 stacked spans (item 82)")
			local panelYs: { [string]: boolean } = {}
			for _, q in twinPanels do
				panelYs[tostring(math.floor(q.position[2]))] = true
			end
			assertEq(
				(panelYs["22"] == true and panelYs["32"] == true and panelYs["42"] == true),
				true,
				"twin spans stack low/mid/high (item 82)"
			)
			-- Suspension Bridge: deck fuel + shield beacons.
			local susp = firstWith["suspension_bridge"]
			assertEq(
				#pickupsWithIdPart(susp, "suspension_fuel"),
				1,
				"suspension deck fuel beacon (item 83)"
			)
			assertEq(
				#pickupsWithIdPart(susp, "suspension_shield"),
				1,
				"suspension deck shield beacon (item 83)"
			)
		end,
	},
	{
		name = "FP5 items 84/86/90: sightline rule, breather valleys, sideline tankers",
		run = function()
			local valleys, tankers = 0, 0
			for _, seed in SEEDS do
				for i = 1, 300 do
					local p = CanyonGenerator.generateSegment(seed, i, false)
					local violations = Landscape.sightlineViolations(p)
					assertTrue(
						#violations == 0,
						string.format(
							"sightline blocked seed=%d seg=%d: %s",
							seed,
							i,
							table.concat(violations, ",")
						)
					)
					assertEq(
						p.isBreatherValley,
						Landscape.isBreatherValleySegment(i),
						"valley flag matches cadence rule"
					)
					if p.isBreatherValley then
						valleys += 1
						assertTrue(#p.updrafts >= 1, "breather valley keeps its updraft (item 86)")
						local hasChoice = false
						for _, slot in p.pickups do
							if slot.kind ~= "empty" then
								hasChoice = true
							end
						end
						assertTrue(
							hasChoice,
							"breather valley keeps a visible pickup choice (item 86)"
						)
					end
					for _, q in p.parts do
						if q.kind == "tanker" then
							tankers += 1
							assertTrue(
								math.abs(q.position[1]) >= balance.CANYON_FP5.TANKER_SIDELINE_MIN_X,
								"tanker sits on a sideline, never dead-centre (item 90)"
							)
						end
					end
				end
			end
			assertTrue(valleys > 100, "sample must include breathers valleys (item 86)")
			assertTrue(tankers > 50, "sample must include tankers (item 90)")
		end,
	},
	{
		name = "FP5 items 85/87/88/89/91/92: visual bands, corridor widths, elevation, updraft rewards, moving props, pickup lanes",
		run = function()
			-- Item 85: five visual bands at the authored distances.
			assertEq(Landscape.visualBandForDistance(0).id, "visual_1_morning", "band 1 at 0m")
			assertEq(
				Landscape.visualBandForDistance(749).id,
				"visual_1_morning",
				"band 1 holds to 749m"
			)
			assertEq(Landscape.visualBandForDistance(750).id, "visual_2_midday", "band 2 at 750m")
			assertEq(Landscape.visualBandForDistance(1500).id, "visual_3_golden", "band 3 at 1500m")
			assertEq(Landscape.visualBandForDistance(2500).id, "visual_4_sunset", "band 4 at 2500m")
			assertEq(
				Landscape.visualBandForDistance(4000).id,
				"visual_5_twilight",
				"band 5 at 4000m"
			)
			local bands = Landscape.VISUAL_BANDS
			for k = 2, #bands do
				assertTrue(
					bands[k].clockTime > bands[k - 1].clockTime,
					"visual band sun sweeps morning to twilight (item 85)"
				)
			end
			assertTrue(bands[5].fogEnd < bands[1].fogEnd, "twilight fog closes in (item 85)")
			-- Item 87: suburbia wider than downtown, placement and road.
			assertTrue(
				Landscape.corridorPlacementHalfWidthForTheme("suburbia")
					> Landscape.corridorPlacementHalfWidthForTheme("downtown"),
				"suburbia corridor wider than downtown (item 87)"
			)
			assertTrue(
				Landscape.roadHalfWidthForTheme("suburbia")
					> Landscape.roadHalfWidthForTheme("downtown"),
				"suburbia road wider than downtown road (item 87)"
			)
			-- Item 88: elevation undulates inside its gentle bounds.
			local emin, emax = math.huge, -math.huge
			for i = 1, 60 do
				local e = Landscape.roadElevationForSegment(i)
				assertTrue(
					e >= 0 and e <= Landscape.ROAD_ELEVATION_MAX,
					"elevation bounded (item 88)"
				)
				emin = math.min(emin, e)
				emax = math.max(emax, e)
				local p = CanyonGenerator.generateSegment(4242, i, false)
				assertNear(p.elevationOffset, e, 0.001, "plan carries the road elevation (item 88)")
			end
			assertTrue(emax - emin > 0.8, "road elevation actually undulates (item 88)")
			-- Items 89/91/92 scans.
			local laneMatch, laneTotal = 0, 0
			local wreckFound, droneFound = false, false
			for _, seed in SEEDS do
				for i = 1, 300 do
					local p = CanyonGenerator.generateSegment(seed, i, false)
					for _, u in p.updrafts do
						local rewarded = false
						for _, q in p.parts do
							local alongZ = q.position[3] <= u.position[3] - 4
								and q.position[3] >= u.position[3] - 50
							local highEnough = q.kind == "core"
								or q.variant == "skybridge"
								or q.variant == "updraft_skybridge"
								or q.position[2] + q.size[2] * 0.5 >= 38
							if
								alongZ
								and math.abs(q.position[1] - u.position[1]) <= 18
								and highEnough
							then
								rewarded = true
							end
						end
						if
							p.skyBonusRing ~= nil
							and math.abs(p.skyBonusRing.position[1] - u.position[1]) <= 18
						then
							rewarded = true
						end
						assertTrue(rewarded, "updraft exit leads somewhere worthwhile (item 89)")
					end
					if p.distanceStart < balance.CANYON_FP5.MOVING_PROP_MIN_DISTANCE then
						assertEq(#p.movingProps, 0, "no moving props before Band 3 (item 91)")
					end
					for _, mover in p.movingProps do
						if mover.kind == "wrecking_ball" then
							wreckFound = true
						elseif mover.kind == "drone" then
							droneFound = true
						end
					end
					for _, slot in p.pickups do
						-- Breather/valley risk pockets hug the edge lane by
						-- design (row 263), so they sit outside the walk check.
						local breatherRisk = (p.archetypeId == "breather_gap" or p.isBreatherValley)
							and slot.lineType == "risk"
						if
							string.find(slot.id, "slot_1", 1, true) ~= nil
							and slot.kind ~= "empty"
							and not breatherRisk
						then
							laneTotal += 1
							local bucket = if slot.position[1] < -12
								then "left"
								elseif slot.position[1] > 12 then "right"
								else "center"
							if bucket == CanyonGenerator.pickupLaneForSegment(seed, i) then
								laneMatch += 1
							end
						end
					end
				end
			end
			assertTrue(wreckFound, "wrecking balls appear in deep Construction (item 91)")
			assertTrue(droneFound, "drones appear in deep bands (item 91)")
			assertTrue(
				laneTotal > 100 and laneMatch / laneTotal > 0.9,
				"pickup slots follow the anti-repeat lane walk (item 92)"
			)
			-- Item 92 pure walk: no lane repeats within two segments.
			for _, seed in { 1, 42, 4242, 777 } do
				local prev1, prev2 = nil, nil
				for i = 1, 200 do
					local lane = CanyonGenerator.pickupLaneForSegment(seed, i)
					assertTrue(
						lane ~= prev1 and lane ~= prev2,
						"lane never repeats within two (item 92)"
					)
					prev2 = prev1
					prev1 = lane
				end
			end
			-- Item 91 pure math: ball hangs at fixed radius, drone circles.
			for _, t in { 0, 0.7, 2.3, 5.1 } do
				local off = Landscape.movingPropOffset("wrecking_ball", t, 0.9, 13, 0.8)
				assertNear(
					math.sqrt(off[1] * off[1] + off[2] * off[2]),
					13,
					0.001,
					"wrecking ball swings on a fixed radius (item 91)"
				)
				local doff = Landscape.movingPropOffset("drone", t, 0.4, 9, 0.55)
				assertNear(
					math.sqrt(doff[1] * doff[1] + doff[3] * doff[3]),
					9,
					0.001,
					"drone drifts on a fixed circle (item 91)"
				)
			end
			assertNear(
				Landscape.movingPropSwingAngle(0, 0, 0.8),
				0,
				0.001,
				"swinging prop starts centred (item 91)"
			)
		end,
	},
	{
		name = "FP5 items 93/94/95/100: chevrons, mileposts, roadside props, silhouettes + wiring",
		run = function()
			for i = 1, 40 do
				assertEq(
					Landscape.chevronForSegment(i),
					(i + 1) % 5 == 0,
					"chevrons lead into landmark segments (item 93)"
				)
			end
			assertEq(
				Landscape.milepostForSegment(0, 68),
				nil,
				"no milepost in the opener (item 94)"
			)
			assertEq(
				Landscape.milepostForSegment(180, 248),
				nil,
				"no milepost off-boundary (item 94)"
			)
			assertEq(Landscape.milepostForSegment(248, 316), 250, "250m milepost segment (item 94)")
			assertEq(Landscape.milepostForSegment(480, 548), 500, "500m milepost segment (item 94)")
			assertEq(
				Landscape.distantSilhouetteKindForSegment(4),
				"suspension_bridge",
				"silhouette 6 segments before its landmark (item 100)"
			)
			assertEq(
				Landscape.distantSilhouetteKindForSegment(3),
				nil,
				"no silhouette off-cadence (item 100)"
			)
			assertEq(
				Landscape.distantSilhouetteKindForSegment(9),
				"clocktower",
				"silhouette kind matches the coming variant (item 100)"
			)
			local expectedProps = {
				suburbia = { "pine", "mailbox", "picket_fence" },
				main_street = { "lamppost", "bench", "parked_sedan" },
				construction = { "barricade", "dumpster", "girder" },
				downtown = { "bus_stop", "billboard", "subway_entrance" },
			}
			for themeId, want in expectedProps do
				local got = Landscape.roadsidePropsForTheme(themeId)
				assertEq(#got, #want, themeId .. " roadside prop count (item 95)")
				for k, token in want do
					assertEq(got[k], token, themeId .. " roadside prop " .. token .. " (item 95)")
				end
			end
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "LandmarkChevronText", "painted LANDMARK AHEAD slab (item 93)")
			contains(fb, ">>> LANDMARK AHEAD >>>", "chevron wording (item 93)")
			contains(fb, "MilepostSign", "roadside milepost board (item 94)")
			contains(fb, "MailboxBox", "suburbia mailboxes (item 95)")
			contains(fb, "BenchSeat", "main street benches (item 95)")
			contains(fb, "DumpsterBody", "construction dumpsters (item 95)")
			contains(fb, "GirderStack_", "construction girder stacks (item 95)")
			contains(fb, "BusStopSign", "downtown bus stops (item 95)")
			contains(fb, "SubwaySign", "downtown subway entrances (item 95)")
			contains(fb, "DistantLandmarkSilhouette", "distant silhouette build (item 100)")
			contains(fb, "plan.movingProps", "moving props built from the plan (item 91)")
			contains(fb, "MovingPropKind", "moving props tagged for animation (item 91)")
			contains(fb, "plan.signatureId", "signature id stamped on segments (items 79-83)")
			contains(fb, "plan.dailyTwistId", "daily twist stamped on segments (item 98)")
			contains(fb, "elevationOffset", "road elevation applied in dressing (item 88)")
			local ec = readSrc("src/client/EffectsController.lua")
			contains(ec, "Landscape.visualBandForDistance", "visual band lighting (item 85)")
			contains(ec, "MovingPropKind", "client animates moving props (item 91)")
			contains(
				ec,
				"Landscape.movingPropOffset",
				"client uses deterministic prop math (item 91)"
			)
			local cg = readSrc("src/shared/CanyonGenerator.lua")
			contains(cg, "corridorPlacementHalfWidthForTheme", "theme corridor widths (item 87)")
			contains(cg, "pickupLaneForSegment", "anti-repeat pickup lanes (item 92)")
			contains(cg, "dailyTwistForSeed", "daily twist derivation (item 98)")
		end,
	},
	{
		name = "FP5 item 96: landmark cores never spawn within 100 studs",
		run = function()
			for _, seed in { 101, 202, 303 } do
				local lastCoreZ: number? = nil
				for i = 1, 200 do
					local p = CanyonGenerator.generateSegment(seed, i, false)
					if Landscape.isLandmarkSegment(i, p.archetypeId) then
						local cores = 0
						for _, q in p.parts do
							if q.isCore then
								cores += 1
								if lastCoreZ ~= nil then
									local gap = math.abs(q.position[3] - (lastCoreZ :: number))
									assertTrue(
										gap >= 100,
										string.format(
											"landmark cores %d studs apart (seed=%d seg=%d)",
											gap,
											seed,
											i
										)
									)
								end
								lastCoreZ = q.position[3]
							end
						end
						assertEq(cores, 1, "exactly one landmark core per landmark segment")
					end
				end
			end
		end,
	},
	{
		name = "FP5 item 98 + fork-inclusive economy: daily twist biases and authored-fuel net balance",
		run = function()
			-- Deterministic per date, all four twists reachable.
			local first = CanyonGenerator.dailyTwistForDate("2026-12-09")
			local again = CanyonGenerator.dailyTwistForDate("2026-12-09")
			assertEq(first.id, again.id, "daily twist is deterministic per date (item 98)")
			local seenTwists: { [string]: boolean } = {}
			local daysInMonth = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
			for m = 1, 12 do
				for d = 1, daysInMonth[m] do
					local dateStr = string.format("2026-%02d-%02d", m, d)
					seenTwists[CanyonGenerator.dailyTwistForDate(dateStr).id] = true
				end
			end
			for _, twist in CanyonGenerator.DAILY_TWISTS do
				assertTrue(
					seenTwists[twist.id] == true,
					"twist reachable across dates: " .. twist.id
				)
			end
			-- Find one seed per twist, then measure the bias direction.
			local seedFor: { [string]: number } = {}
			for seed = 1, 4000 do
				local id = CanyonGenerator.dailyTwistForSeed(seed).id
				if seedFor[id] == nil then
					seedFor[id] = seed
				end
			end
			for _, twist in CanyonGenerator.DAILY_TWISTS do
				assertTrue(seedFor[twist.id] ~= nil, "twist seed found: " .. twist.id)
			end
			local function measure(seed: number, daily: boolean)
				local glass, totalParts, tankers, ups, skyArch, segs = 0, 0, 0, 0, 0, 0
				for i = 1, 200 do
					local p = CanyonGenerator.generateSegment(seed, i, false, daily)
					segs += 1
					ups += #p.updrafts
					if p.archetypeId == "skyway_arch" or p.archetypeId == "bridge_span" then
						skyArch += 1
					end
					for _, q in p.parts do
						totalParts += 1
						if q.materialId == "glass" then
							glass += 1
						end
						if q.kind == "tanker" and q.variant ~= "fork_tanker" then
							tankers += 1
						end
					end
				end
				return {
					glassRate = glass / math.max(1, totalParts),
					tankerRate = tankers / segs,
					updraftRate = ups / segs,
					skyRate = skyArch / segs,
				}
			end
			local glassSeed = seedFor["glass_rush"]
			local gDaily = measure(glassSeed, true)
			local gNormal = measure(glassSeed, false)
			assertTrue(
				gDaily.glassRate > gNormal.glassRate + 0.05,
				"Glass Rush biases glass weight (item 98)"
			)
			assertEq(
				CanyonGenerator.generateSegment(glassSeed, 10, false, false).dailyTwistId,
				nil,
				"normal runs carry no twist tag (item 98)"
			)
			assertEq(
				CanyonGenerator.generateSegment(glassSeed, 10, false, true).dailyTwistId,
				"glass_rush",
				"daily runs carry the twist tag (item 98)"
			)
			local tankerSeed = seedFor["tanker_canyon"]
			assertTrue(
				measure(tankerSeed, true).tankerRate > measure(tankerSeed, false).tankerRate + 0.015,
				"Tanker Canyon biases tanker spawns (item 98)"
			)
			local windSeed = seedFor["wind_tunnel"]
			assertTrue(
				measure(windSeed, true).updraftRate > measure(windSeed, false).updraftRate + 0.04,
				"Wind Tunnel biases updrafts (item 98)"
			)
			local skySeed = seedFor["skybridge_alley"]
			assertTrue(
				measure(skySeed, true).skyRate > measure(skySeed, false).skyRate + 0.08,
				"Skybridge Alley biases skyway archetypes (item 98)"
			)
			-- Authored fuel (fork tankers + clocktower/suspension cells)
			-- stays strictly net-negative per segment at max build.
			local stats = TrackSystem.computeStats(TrackSystem.getPresetBuild("max_engine"))
			local segLen = balance.SEGMENT_LENGTH_STUDS
			local segTime = segLen / stats.cruiseSpeed
			local cruiseBurn = RunCore.computeFuelBurnPerSec(stats, 1.0, false, false)
			local bandStats: { [string]: { n: number, forkT: number, authF: number, forkS: number } } =
				{}
			for _, band in balance.DISTANCE_BANDS do
				bandStats[band.id] = { n = 0, forkT = 0, authF = 0, forkS = 0 }
			end
			for _, seed in { 101, 202, 303, 404, 505, 606, 707, 808 } do
				for i = 1, 300 do
					local p = CanyonGenerator.generateSegment(seed, i, false)
					local bs = bandStats[p.bandId]
					bs.n += 1
					for _, q in p.parts do
						if q.variant == "fork_tanker" then
							bs.forkT += 1
						end
					end
					for _, slot in p.pickups do
						if
							string.find(slot.id, "clocktower_fuel", 1, true) ~= nil
							or string.find(slot.id, "suspension_fuel", 1, true) ~= nil
						then
							bs.authF += 1
						end
						if string.find(slot.id, "fork_shield", 1, true) ~= nil then
							bs.forkS += 1
						end
					end
				end
			end
			for _, band in balance.DISTANCE_BANDS do
				local bs = bandStats[band.id]
				local updraftFrac = band.updraftChance
					* math.min(1.0, balance.FLIGHT.UPDRAFT_DURATION_PER_VENT / segTime)
				local effBurn = cruiseBurn
					* segTime
					* (1 - updraftFrac * (1 - balance.FLIGHT.UPDRAFT_FUEL_SAVE_FACTOR))
				local rolled = band.slotChance
						* band.slotWeights.fuel
						* balance.PICKUPS.FUEL_CELL_BASE_RESTORE
						* band.scarcityMult
						* stats.cellPotencyMult
					+ band.tankerChance
						* balance.PICKUPS.TANKER_FUEL_BASE_RESTORE
						* band.scarcityMult
						* stats.cellPotencyMult
				local authored = (
					(
						bs.forkT * balance.PICKUPS.TANKER_FUEL_BASE_RESTORE
						+ bs.authF * balance.PICKUPS.FUEL_CELL_BASE_RESTORE
					) / math.max(1, bs.n)
				)
					* band.scarcityMult
					* stats.cellPotencyMult
				assertTrue(
					rolled + authored - effBurn < 0,
					"fork-inclusive fuel stays net-negative in " .. band.id .. " (items 76/80/83)"
				)
				local shieldGain = (
					band.slotChance
						* band.slotWeights.shield
						* balance.PICKUPS.SHIELD_CELL_BASE_RESTORE
					+ band.depotChance * balance.PICKUPS.DEPOT_SHIELD_BASE_RESTORE
				)
						* band.scarcityMult
						* stats.shieldPotencyMult
					+ stats.hullRegenPerSec * segTime
				local forkShield = (bs.forkS / math.max(1, bs.n))
					* balance.PICKUPS.SHIELD_CELL_BASE_RESTORE
					* band.scarcityMult
					* stats.shieldPotencyMult
				local hullDamage = 6.5 + (1 - band.scarcityMult) * 14.0
				assertTrue(
					shieldGain + forkShield - hullDamage < 0,
					"fork-inclusive shield stays net-negative in " .. band.id .. " (item 76)"
				)
			end
		end,
	},
}
