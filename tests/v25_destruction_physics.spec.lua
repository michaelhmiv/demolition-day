--!nonstrict
--[[
	FP5 Section 3 spec (items 51-75): destruction physics, structural
	engineering & weak-point gameplay. Drives the pure DestructionPhysics
	rules plus live DamageModel/RunCore/CanyonGenerator integrations for
	domino collapse, keystones, floor ladders, shrapnel, glass shards,
	support-snap, splinters, propane lines, water-push, safe glances,
	water towers, bank vaults, billboards, crane loads, skybridges,
	ignition DoT, steel sparks, impact cooldown, pre-cracked ruins,
	debris collision/drag/restitution, structure-cleared bonus, and
	deterministic collapse seeds -- with source checks for the
	FieldBuilder/EffectsController/GameServer/ClientBootstrap wiring
	that Lune cannot execute in-engine.
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local DamageModel = require("../src/shared/DamageModel")
local DestructionPhysics = require("../src/shared/DestructionPhysics")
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
				msg or "near",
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

local function makeSpec(id, kind, matId, pos, extra)
	local spec = {
		id = id,
		kind = kind,
		materialId = matId,
		maxHealth = 100,
		baseDamageValue = 100,
		isLoadBearing = kind == "support",
		isWeakPoint = false,
		isCore = kind == "core",
		supportedBy = {},
		position = pos,
		size = { 4, 4, 4 },
		debrisLifetime = 2,
		unanchorBatch = 1,
	}
	if extra ~= nil then
		for k, v in extra do
			spec[k] = v
		end
	end
	return spec
end

local function starterStats()
	return TrackSystem.computeStats(TrackSystem.defaultLevels())
end

local function heavyStats()
	local levels = TrackSystem.defaultLevels()
	levels.mass_class = 14
	return TrackSystem.computeStats(levels)
end

local function towerSpecs(prefix, cx, cz, supMat, keystone)
	local s1l = makeSpec(
		prefix .. "_supL1",
		"support",
		supMat,
		{ cx - 5, 5, cz },
		{ isKeystone = keystone }
	)
	local s1r = makeSpec(
		prefix .. "_supR1",
		"support",
		supMat,
		{ cx + 5, 5, cz },
		{ isKeystone = keystone }
	)
	local s2l = makeSpec(prefix .. "_supL2", "support", supMat, { cx - 5, 15, cz }, {
		supportedBy = { prefix .. "_supL1", prefix .. "_supR1" },
	})
	local s2r = makeSpec(prefix .. "_supR2", "support", supMat, { cx + 5, 15, cz }, {
		supportedBy = { prefix .. "_supL1", prefix .. "_supR1" },
	})
	local slab = makeSpec(prefix .. "_slab2", "roof", supMat, { cx, 21, cz }, {
		supportedBy = { prefix .. "_supL2", prefix .. "_supR2" },
		size = { 14, 2, 8 },
	})
	local wall = makeSpec(prefix .. "_wall1", "wall", supMat, { cx, 5, cz + 3 }, {
		supportedBy = { prefix .. "_supL1", prefix .. "_supR1" },
	})
	return { s1l, s1r, s2l, s2r, slab, wall }
end

return {
	{
		name = "FP5 items 51/52/74: domino slam x1.25 zero hull, keystone cascade, structure cleared",
		run = function()
			local stats = starterStats()
			-- Twin runtimes: tower A alone vs A + adjacent tower B.
			local function buildRuntime(withB)
				local specs = towerSpecs("seg_1_twr1", 0, -100, "wood", false)
				if withB then
					for _, sp in towerSpecs("seg_1_twr2", 20, -100, "wood", false) do
						table.insert(specs, sp)
					end
				end
				return DamageModel.createSegmentRuntime(1, "suburbia", specs)
			end
			local twin = buildRuntime(false)
			local twinOut =
				DamageModel.applyImpact(twin, "seg_1_twr1_supL1", 200, stats, 10000, 1, false)
			assertTrue(twinOut.appliedDamage > 0, "primary support hit damages")

			local rt = buildRuntime(true)
			local out = DamageModel.applyImpact(rt, "seg_1_twr1_supL1", 200, stats, 10000, 1, false)
			assertTrue(out.usedDomino == true, "item 51: falling tower dominoes its neighbour")
			assertTrue(#out.dominoVictimIds >= 1, "item 51: domino victim recorded")
			assertTrue(rt.parts[out.dominoVictimIds[1]].broken, "item 51: victim part broken")
			assertNear(
				out.hullCost,
				twinOut.hullCost,
				0.001,
				"item 51: domino charges zero extra hull"
			)
			-- Victim pays 1.25x its value: score delta vs twin equals victim value x1.25.
			local victim = towerSpecs("seg_1_twr2", 20, -100, "wood", false)[1]
			local victimScore = victim.baseDamageValue
				* balance.MATERIALS.wood.rubblePerDamage
				* balance.DESTRUCT.DOMINO_MULT
			assertNear(
				out.effectiveScoreDamage - twinOut.effectiveScoreDamage,
				victimScore,
				1.0,
				"item 51: victim pays DOMINO x1.25"
			)

			-- Item 52: keystone column collapse cascades the upper stories.
			local keySpecs = towerSpecs("seg_1_twr1", 0, -100, "wood", true)
			local keyRt = DamageModel.createSegmentRuntime(1, "suburbia", keySpecs)
			local keyOut =
				DamageModel.applyImpact(keyRt, "seg_1_twr1_supL1", 200, stats, 10000, 1, false)
			assertTrue(keyOut.usedKeystoneCollapse == true, "item 52: keystone collapse flagged")
			assertTrue(#keyOut.cascadeBrokenIds >= 3, "item 52: upper stories cascade")

			-- Item 74: direct-smash 75% of one building mass earns the bonus once.
			local function flatTower()
				local specs = {
					makeSpec("seg_9_twr1_supL1", "support", "wood", { -5, 5, -50 }),
					makeSpec("seg_9_twr1_supR1", "support", "wood", { 5, 5, -50 }),
					makeSpec("seg_9_twr1_wall", "wall", "wood", { 0, 5, -47 }, {
						supportedBy = { "seg_9_twr1_supL1", "seg_9_twr1_supR1" },
					}),
					makeSpec("seg_9_twr1_slab", "roof", "wood", { 0, 11, -50 }, {
						supportedBy = { "seg_9_twr1_supL1", "seg_9_twr1_supR1" },
					}),
				}
				return DamageModel.createSegmentRuntime(9, "suburbia", specs)
			end
			local clRt = flatTower()
			DamageModel.applyImpact(clRt, "seg_9_twr1_slab", 300, stats, 10000, 1, false)
			local mid =
				DamageModel.applyImpact(clRt, "seg_9_twr1_wall", 300, stats, 10000, 1, false)
			assertEq(mid.structureClearedCount or 0, 0, "item 74: 50pct direct mass earns nothing")
			local fin =
				DamageModel.applyImpact(clRt, "seg_9_twr1_supL1", 300, stats, 10000, 1, false)
			assertEq(fin.structureClearedCount, 1, "item 74: 75pct direct mass clears the building")
			assertEq(
				fin.structureClearedBonusRubble,
				balance.DESTRUCT.STRUCTURE_CLEARED_BONUS_RUBBLE,
				"item 74: cleared bonus banked once"
			)
			local again =
				DamageModel.applyImpact(clRt, "seg_9_twr1_supR1", 300, stats, 10000, 1, false)
			assertEq(again.structureClearedCount or 0, 0, "item 74: bonus never pays twice")
		end,
	},
	{
		name = "FP5 items 54/60/62/63/67/68: shrapnel, safe glance, vault shell, billboard hull, steel spark, cooldown",
		run = function()
			local stats = starterStats()
			-- Item 54: shrapnel pre-cracks the building 40 studs ahead.
			local heavy = heavyStats()
			assertTrue(heavy.massClass >= balance.DESTRUCT.SHRAPNEL_MIN_MASS_CLASS, "heavy build")
			local shySpecs = {
				makeSpec("seg_1_twr1_wall", "wall", "stone", { 0, 10, -100 }, { maxHealth = 10 }),
				makeSpec("seg_1_twr2_wall", "wall", "stone", { 0, 10, -130 }, { maxHealth = 300 }),
			}
			local shyRt = DamageModel.createSegmentRuntime(1, "downtown", shySpecs)
			local shyOut =
				DamageModel.applyImpact(shyRt, "seg_1_twr1_wall", 400, heavy, 10000, 1, false)
			assertTrue(shyOut.usedShrapnel == true, "item 54: shrapnel fires on heavy stone break")
			local aheadPart = shyRt.parts["seg_1_twr2_wall"]
			assertEq(aheadPart.health, 198, "item 54: ahead building pre-cracked to 66pct")
			assertEq(aheadPart.crackState, 1, "item 54: light crack state")

			-- Item 60: safe glancing propane hit costs zero hull.
			local function propaneRuntime()
				return DamageModel.createSegmentRuntime(1, "construction", {
					makeSpec(
						"seg_1_propane_1",
						"explosive",
						"wood",
						{ 0, 10, -100 },
						{ maxHealth = 10 }
					),
				})
			end
			local glance = DamageModel.applyImpact(
				propaneRuntime(),
				"seg_1_propane_1",
				100,
				stats,
				10000,
				1,
				false,
				false,
				0,
				"shallow"
			)
			assertEq(glance.hullCost, 0, "item 60: glancing propane trigger costs no hull")
			assertTrue(glance.safeGlancePropane == true, "item 60: safe glance flagged")
			local headOn = DamageModel.applyImpact(
				propaneRuntime(),
				"seg_1_propane_1",
				100,
				stats,
				10000,
				1,
				false,
				false,
				0,
				"mid"
			)
			assertTrue(headOn.hullCost > 0, "item 60: head-on propane blast still bites")

			-- Item 62: bank vault shell gates on speed / Ram mass.
			local function vaultRt()
				return DamageModel.createSegmentRuntime(1, "downtown", {
					makeSpec("seg_1_twr1_core", "core", "steel", { 0, 20, -100 }, {
						maxHealth = 40,
						variant = "bank_vault",
					}),
				})
			end
			local blocked = DamageModel.applyImpact(
				vaultRt(),
				"seg_1_twr1_core",
				200,
				stats,
				10000,
				1,
				false,
				false,
				0,
				"mid",
				50
			)
			assertTrue(blocked.vaultBlocked == true, "item 62: slow light hit sparks off the shell")
			assertEq(blocked.appliedDamage, 0, "item 62: blocked vault takes no damage")
			local fast = DamageModel.applyImpact(
				vaultRt(),
				"seg_1_twr1_core",
				200,
				heavyStats(),
				10000,
				1,
				false,
				false,
				0,
				"mid",
				120
			)
			assertTrue(fast.vaultBlocked ~= true, "item 62: high-speed hit cracks the shell")
			assertTrue(fast.appliedDamage > 0, "item 62: cracked vault takes damage")
			local jugStats = TrackSystem.computeStats(TrackSystem.defaultLevels(), "juggernaut")
			local ram = DamageModel.applyImpact(
				vaultRt(),
				"seg_1_twr1_core",
				200,
				jugStats,
				10000,
				1,
				false,
				false,
				0,
				"mid",
				50
			)
			assertTrue(ram.vaultBlocked ~= true, "item 62: Ram core cracks the shell slow")

			-- Item 63: billboard frames barely bite the hull.
			local function glassRuntime(variant)
				return DamageModel.createSegmentRuntime(1, "downtown", {
					makeSpec("seg_1_twr1_wall", "wall", "glass", { 0, 10, -100 }, {
						maxHealth = 500,
						variant = variant,
					}),
				})
			end
			local plain = DamageModel.applyImpact(
				glassRuntime(nil),
				"seg_1_twr1_wall",
				30,
				stats,
				10000,
				1,
				false
			)
			local framed = DamageModel.applyImpact(
				glassRuntime("billboard_frame"),
				"seg_1_twr1_wall",
				30,
				stats,
				10000,
				1,
				false
			)
			assertNear(
				framed.hullCost,
				plain.hullCost * balance.DESTRUCT.BILLBOARD_HULL_MULT,
				0.001,
				"item 63: billboard frame hull cost x0.25"
			)

			-- Item 67: low-Warhead steel deflects with violent sparks.
			local steelRt = DamageModel.createSegmentRuntime(1, "downtown", {
				makeSpec("seg_1_twr1_wall", "wall", "steel", { 0, 10, -100 }, { maxHealth = 500 }),
			})
			local spark =
				DamageModel.applyImpact(steelRt, "seg_1_twr1_wall", 300, stats, 10000, 1, false)
			assertEq(spark.reaction, "deflect", "item 67: starter rocket deflects off steel")
			assertTrue(spark.steelSpark == true, "item 67: steel spark flagged")
			assertTrue(spark.hullCost > 0, "item 67: steel ring still costs hull")

			-- Item 68: strict 0.3s per-structure hull-charge cooldown.
			local cdSpecs = {
				makeSpec("seg_2_twr1_wall", "wall", "stone", { 0, 10, -100 }, { maxHealth = 500 }),
				makeSpec("seg_2_twr1_slab", "roof", "stone", { 0, 20, -100 }, { maxHealth = 500 }),
			}
			local cdRt = DamageModel.createSegmentRuntime(2, "downtown", cdSpecs)
			local cdHeavy = heavyStats()
			local first = DamageModel.applyImpact(
				cdRt,
				"seg_2_twr1_wall",
				60,
				cdHeavy,
				10000,
				1,
				false,
				false,
				0,
				"mid",
				80,
				10.0
			)
			assertTrue(first.hullCost > 0, "item 68: first hit charges hull")
			local second = DamageModel.applyImpact(
				cdRt,
				"seg_2_twr1_slab",
				60,
				cdHeavy,
				10000,
				1,
				false,
				false,
				0,
				"mid",
				80,
				10.1
			)
			assertEq(second.hullCost, 0, "item 68: same-structure hit inside 0.3s is hull-free")
			assertTrue(second.usedImpactCooldown == true, "item 68: cooldown flagged")
			local third = DamageModel.applyImpact(
				cdRt,
				"seg_2_twr1_wall",
				60,
				cdHeavy,
				10000,
				1,
				false,
				false,
				0,
				"mid",
				80,
				10.45
			)
			assertTrue(third.hullCost > 0, "item 68: hull charges again after the window")
		end,
	},
	{
		name = "FP5 items 52/53/58/61/62/63/64/65/69: generator authored variants scan",
		run = function()
			local foundKeystone = false
			local foundFloorStep = false
			local foundPropaneLine = false
			local foundCrane = false
			local foundSkybridge = false
			local foundWater = false
			local foundVault = false
			local foundBillboard = false
			local foundPreCracked = false
			for _, seed in { 424242, 777, 999, 31337, 2024 } do
				for segIdx = 1, 90 do
					local plan = CanyonGenerator.generateSegment(seed, segIdx, false)
					local keyByStructure: { [string]: number } = {}
					local supportWidthByTower: { [string]: { [number]: number } } = {}
					local variantCounts: { [string]: number } = {}
					for _, part in plan.parts do
						if part.variant ~= nil then
							variantCounts[part.variant] = (variantCounts[part.variant] or 0) + 1
						end
						if part.isKeystone == true then
							foundKeystone = true
							local key = DestructionPhysics.structureKeyOf(part.id)
							keyByStructure[key] = (keyByStructure[key] or 0) + 1
							assertTrue(
								keyByStructure[key] >= 1 and not (keyByStructure[key] > 2),
								"item 52: 1-2 keystones per tower"
							)
						end
						if part.isPreCracked == true then
							foundPreCracked = true
							assertTrue(
								plan.themeId == "construction" or plan.themeId == "downtown",
								"item 69: pre-cracked only on weathered themes"
							)
						end
						if part.kind == "support" and part.floorIndex ~= nil then
							local key = DestructionPhysics.structureKeyOf(part.id)
							if supportWidthByTower[key] == nil then
								supportWidthByTower[key] = {}
							end
							supportWidthByTower[key][part.floorIndex] = part.size[1]
						end
					end
					for _key, floors in supportWidthByTower do
						if floors[1] ~= nil and floors[3] ~= nil and floors[1] > floors[3] then
							foundFloorStep = true
						end
					end
					if
						variantCounts["propane_line"] ~= nil
						and variantCounts["propane_line"] >= 2
					then
						foundPropaneLine = true
						local zs = {}
						for _, part in plan.parts do
							if part.variant == "propane_line" then
								table.insert(zs, part.position[3])
							end
						end
						table.sort(zs)
						for zi = 2, #zs do
							local gap = math.abs(zs[zi] - zs[zi - 1])
							assertTrue(
								gap == balance.DESTRUCT.PROPANE_LINE_SPACING_STUDS
									or gap == 2 * balance.DESTRUCT.PROPANE_LINE_SPACING_STUDS,
								"item 58: line barrels spaced 25 studs"
							)
						end
					end
					if
						variantCounts["crane_cable"] ~= nil
						and variantCounts["crane_load"] ~= nil
					then
						foundCrane = true
					end
					if variantCounts["skybridge"] ~= nil and variantCounts["skybridge"] >= 3 then
						foundSkybridge = true
					end
					if variantCounts["water_tower"] ~= nil then
						foundWater = true
					end
					if variantCounts["bank_vault"] ~= nil then
						foundVault = true
					end
					if variantCounts["billboard_frame"] ~= nil then
						foundBillboard = true
					end
				end
			end
			assertTrue(foundKeystone, "item 52: keystone columns generated")
			assertTrue(foundFloorStep, "item 53: ground supports thicker than upper")
			assertTrue(foundPropaneLine, "item 58: propane lines generated")
			assertTrue(foundCrane, "item 64: crane cable+load generated")
			assertTrue(foundSkybridge, "item 65: 3-panel skybridges generated")
			assertTrue(foundWater, "item 61: water tower cores generated")
			assertTrue(foundVault, "item 62: bank vault cores generated")
			assertTrue(foundBillboard, "item 63: billboard frames generated")
			assertTrue(foundPreCracked, "item 69: pre-cracked ruins generated")

			-- Item 69: pre-cracked parts enter the runtime at 66pct health.
			local plan69 = CanyonGenerator.generateSegment(424242, 20, false)
			local rt69 = DamageModel.createSegmentRuntime(20, plan69.themeId, plan69.parts)
			local sawPre = false
			for _, part in plan69.parts do
				if part.isPreCracked == true then
					sawPre = true
					local st = rt69.parts[part.id]
					assertEq(st.crackState, 1, "item 69: spawns at light-crack state")
					assertEq(
						st.health,
						math.max(1, math.floor(part.maxHealth * 0.66)),
						"item 69: spawns at 66pct health"
					)
				end
			end
			assertTrue(sawPre or plan69.themeId == "landmark", "item 69 sample segment checked")
		end,
	},
	{
		name = "FP5 items 58/61/64: live propane cascade, water wash-out, crane slab drop",
		run = function()
			local stats = starterStats()
			-- Item 58: hitting barrel 1 cascades the whole line.
			local lineSpecs = {}
			for idx = 1, 3 do
				table.insert(
					lineSpecs,
					makeSpec("seg_3_propane_line_" .. tostring(idx), "explosive", "wood", {
						-28,
						11,
						-20 - (idx - 1) * 25,
					}, {
						maxHealth = 10,
						variant = "propane_line",
						structureId = "seg_3_propane_line",
					})
				)
			end
			local lineRt = DamageModel.createSegmentRuntime(3, "construction", lineSpecs)
			local lineOut =
				DamageModel.applyImpact(lineRt, "seg_3_propane_line_1", 100, stats, 10000, 1, false)
			assertTrue(lineRt.parts["seg_3_propane_line_2"].broken, "item 58: barrel 2 cascades")
			assertTrue(lineRt.parts["seg_3_propane_line_3"].broken, "item 58: barrel 3 cascades")
			assertTrue(
				lineOut.propaneChainCount ~= nil and lineOut.propaneChainCount >= 1,
				"item 58: chain count surfaced"
			)

			-- Item 61: water tower burst washes out the stilts.
			local waterSpecs = {
				makeSpec("seg_4_wt1_legL", "support", "steel", { -5, 10, -80 }),
				makeSpec("seg_4_wt1_legR", "support", "steel", { 5, 10, -80 }),
				makeSpec("seg_4_wt1_deck", "roof", "wood", { 0, 21, -80 }, {
					supportedBy = { "seg_4_wt1_legL", "seg_4_wt1_legR" },
				}),
				makeSpec("seg_4_wt1_core", "core", "wood", { 0, 28, -80 }, {
					maxHealth = 10,
					variant = "water_tower",
					supportedBy = { "seg_4_wt1_deck" },
				}),
			}
			local waterRt = DamageModel.createSegmentRuntime(4, "landmark", waterSpecs)
			local waterOut =
				DamageModel.applyImpact(waterRt, "seg_4_wt1_core", 200, stats, 10000, 1, false)
			assertTrue(waterOut.waterBurst == true, "item 61: water burst flagged")
			assertTrue(waterRt.parts["seg_4_wt1_legL"].broken, "item 61: stilt washed out")
			assertTrue(waterRt.parts["seg_4_wt1_legR"].broken, "item 61: stilt washed out")

			-- Item 64: snapping the cable drops the slab through the tower.
			local craneSpecs = {
				makeSpec("seg_5_twr1_supL", "support", "wood", { -5, 5, -60 }),
				makeSpec("seg_5_twr1_slab", "roof", "wood", { 0, 29, -60 }, {
					supportedBy = { "seg_5_twr1_supL" },
				}),
				makeSpec(
					"seg_5_crane1_mast",
					"support",
					"steel",
					{ 11, 23, -60 },
					{ maxHealth = 500 }
				),
				makeSpec("seg_5_crane1_cable", "wall", "steel", { 0, 40, -60 }, {
					maxHealth = 10,
					variant = "crane_cable",
					structureId = "seg_5_crane1",
				}),
				makeSpec("seg_5_crane1_load", "wall", "stone", { 0, 33, -60 }, {
					variant = "crane_load",
					structureId = "seg_5_crane1",
					supportedBy = { "seg_5_crane1_cable" },
					size = { 11, 3, 9 },
				}),
			}
			local craneRt = DamageModel.createSegmentRuntime(5, "construction", craneSpecs)
			local craneOut = DamageModel.applyImpact(
				craneRt,
				"seg_5_crane1_cable",
				200,
				heavyStats(),
				10000,
				1,
				false
			)
			assertTrue(craneOut.craneLoadDropped == true, "item 64: slab drop flagged")
			assertTrue(craneRt.parts["seg_5_crane1_load"].broken, "item 64: load falls")
			assertTrue(
				craneRt.parts["seg_5_twr1_slab"].broken,
				"item 64: slab punches the tower below"
			)
		end,
	},
	{
		name = "FP5 item 66: IGNITION DoT ticks BURN +15 for 2s and surfaces in the summary",
		run = function()
			local levels = TrackSystem.defaultLevels()
			levels.mass_class = 8
			levels.splash_radius = 8
			levels.weak_point_mult = 8
			levels.ricochet_mastery = 8
			levels.penetration = 8
			local run = RunCore.createRun(1, 424242, levels, false, false)
			assertTrue(run.stats.behaviors.warhead_ignition == true, "tier-40 Ignition equipped")
			local litId: string? = nil
			for segIdx = 1, 30 do
				if litId ~= nil then
					break
				end
				RunCore.ensureSegmentsAhead(run, segIdx, 2)
				local rt = run.runtimes[segIdx]
				if rt ~= nil then
					for _, pid in rt.partOrder do
						local ps = rt.parts[pid]
						if
							ps ~= nil
							and not ps.broken
							and ps.spec.materialId == "wood"
							and (
								ps.spec.kind == "wall"
								or ps.spec.kind == "support"
								or ps.spec.kind == "roof"
							)
						then
							RunCore.reportImpact(run, segIdx, pid, nil, nil)
							if #run.burns > 0 then
								litId = pid
								break
							end
						end
					end
				end
			end
			assertTrue(litId ~= nil, "a struck wood structure ignites and breaks")
			run.pos = { 0, 40, run.pos[3] }
			local bankedBefore = run.bankedScorePickups
			for _step = 1, 25 do
				if run.ended then
					break
				end
				RunCore.step(run, 0.1, { steerX = 0, steerY = 0.4, throttle = 1, airBrake = false })
			end
			assertTrue(run.burnTicks >= 1, "item 66: BURN ticks fired behind the rocket")
			assertTrue(
				run.bankedScorePickups >= bankedBefore + balance.DESTRUCT.IGNITION_TICK_RUBBLE,
				"item 66: each tick banks +15 RBL"
			)
			assertTrue(balance.DESTRUCT.IGNITION_DURATION_SECONDS == 2, "item 66: 2s burn window")
			if not run.ended then
				RunCore.endRun(run, "fuel")
			end
			local summary = RunCore.settleRun(run, 1, false, false)
			assertTrue(summary ~= nil, "ignition run settles")
			assertEq(summary.burnTicks, run.burnTicks, "item 66: summary carries burn ticks")
			assertEq(type(summary.dominoes), "number", "item 51: summary carries domino counter")
		end,
	},
	{
		name = "FP5 items 51-75: pure DestructionPhysics rules matrix (part 1)",
		run = function()
			local D = balance.DESTRUCT
			assertEq(D.DOMINO_MULT, 1.25, "item 51: domino multiplier")
			assertEq(D.SUPPORT_SNAP_DELAY_SECONDS, 0.12, "item 56: support-snap delay")
			assertEq(D.IMPACT_COOLDOWN_SECONDS, 0.3, "item 68: per-structure cooldown")
			assertEq(D.DEBRIS_MAX_RESTITUTION, 0.25, "item 73: restitution cap")
			assertEq(D.IGNITION_TICK_RUBBLE, 15, "item 66: burn tick payout")
			assertEq(D.STRUCTURE_CLEARED_FRACTION, 0.75, "item 74: cleared fraction")
			-- Item 75: deterministic collapse seeds.
			local spreadA = DestructionPhysics.collapseSpread(4242, 7, "seg_7_twr1_wall")
			local spreadB = DestructionPhysics.collapseSpread(4242, 7, "seg_7_twr1_wall")
			assertEq(spreadA.x, spreadB.x, "item 75: same seed, same spread")
			assertEq(spreadA.spinZ, spreadB.spinZ, "item 75: same seed, same spin")
			assertTrue(spreadA.x >= -1 and not (spreadA.x > 1), "item 75: spread in unit range")
			assertTrue(
				spreadA.y >= 0 and not (spreadA.y > 1),
				"item 75: vertical spread in unit range"
			)
			assertTrue(not (math.abs(spreadA.spinX) > 14), "item 75: spin bounded")
			local distinctX: { [number]: boolean } = {}
			for _, pid75 in { "a_wall", "b_wall", "c_wall", "d_wall", "e_wall" } do
				distinctX[DestructionPhysics.collapseSpread(4242, 7, pid75).x] = true
			end
			local distinctCount = 0
			for _k in distinctX do
				distinctCount += 1
			end
			assertTrue(distinctCount >= 2, "item 75: part-dependent spread")
			-- Item 53: floor material ladder + thickness step.
			assertEq(
				DestructionPhysics.floorMaterialFor("steel", 1),
				"steel",
				"item 53: ground steel"
			)
			assertEq(
				DestructionPhysics.floorMaterialFor("steel", 3),
				"stone",
				"item 53: upper steel steps down"
			)
			assertEq(
				DestructionPhysics.floorMaterialFor("stone", 3),
				"wood",
				"item 53: upper stone lighter"
			)
			assertEq(
				DestructionPhysics.floorMaterialFor("wood", 3),
				"wood",
				"item 53: mid wood holds"
			)
			assertEq(
				DestructionPhysics.floorMaterialFor("wood", 5),
				"glass",
				"item 53: top wood lightest"
			)
			assertTrue(
				DestructionPhysics.floorSupportWidth(1, 2.6)
					> DestructionPhysics.floorSupportWidth(3, 2.6),
				"item 53: ground columns thicker"
			)
			-- Item 54: shrapnel cone eligibility bounds.
			assertTrue(
				DestructionPhysics.shrapnelEligible(2.5, 40, 14),
				"item 54: cone edge eligible"
			)
			assertTrue(
				not DestructionPhysics.shrapnelEligible(2.4, 20, 0),
				"item 54: light warhead ineligible"
			)
			assertTrue(
				not DestructionPhysics.shrapnelEligible(3.0, 41, 0),
				"item 54: beyond 40 studs ineligible"
			)
			assertTrue(
				not DestructionPhysics.shrapnelEligible(3.0, 20, 15),
				"item 54: outside cone ineligible"
			)
			-- Item 55: glass shard count clamp 6-8 and layout size.
			assertEq(DestructionPhysics.glassShardCount(1, 1), 6, "item 55: shard floor")
			assertEq(DestructionPhysics.glassShardCount(90, 90), 8, "item 55: shard ceiling")
			assertEq(#DestructionPhysics.glassShardLayout(7), 7, "item 55: layout matches count")
			-- Item 57: splinter and chunk counts.
			assertEq(
				#DestructionPhysics.splinterLayout("seg_1_shop1_supL"),
				5,
				"item 57: five grain planks"
			)
			assertEq(DestructionPhysics.rubbleChunkCount("stone"), 6, "item 57: stone chunk count")
			assertEq(DestructionPhysics.rubbleChunkCount("wood"), 5, "item 57: wood chunk count")
			-- Items 56/58: snap hang and cascade stagger.
			assertEq(
				DestructionPhysics.supportSnapDelaySeconds(true),
				0.12,
				"item 56: cascade hangs"
			)
			assertEq(
				DestructionPhysics.supportSnapDelaySeconds(false),
				0,
				"item 56: direct hit drops now"
			)
			assertNear(
				DestructionPhysics.cascadeDelaySeconds(true, 2),
				0.3,
				0.001,
				"item 58: rapid stagger"
			)
			-- Item 74: cleared fraction gate.
			assertTrue(DestructionPhysics.structureCleared(75, 100), "item 74: 75pct clears")
			assertTrue(not DestructionPhysics.structureCleared(74, 100), "item 74: 74pct does not")
			assertTrue(
				not DestructionPhysics.structureCleared(10, 0),
				"item 74: empty structure safe"
			)
			-- Item 51/52 helpers.
			assertTrue(
				DestructionPhysics.isDominoVictim({ 0, 0, 0 }, { 20, 0, 0 }, false),
				"item 51: adjacent victim"
			)
			assertTrue(
				not DestructionPhysics.isDominoVictim({ 0, 0, 0 }, { 20, 0, 0 }, true),
				"item 51: same building excluded"
			)
			assertTrue(DestructionPhysics.isKeystoneStory(3, 1), "item 52: ground story keystone")
			assertTrue(not DestructionPhysics.isKeystoneStory(2, 1), "item 52: short towers exempt")
			assertTrue(
				not DestructionPhysics.isKeystoneStory(4, 2),
				"item 52: upper stories exempt"
			)
			assertEq(
				DestructionPhysics.structureKeyOf("seg_7_twr3_s2_supL"),
				"twr3",
				"structure key parses tower"
			)
		end,
	},
	{
		name = "FP5 items 59/62/63/66/68/69/70/71/72/73: debris, vault, burn, cooldown pure rules",
		run = function()
			-- Item 59: shockwave push points away from the blast centre.
			local push = DestructionPhysics.debrisPushVelocity({ 0, 0, 0 }, { 10, 0, 0 }, 20)
			assertTrue(push[1] > 0, "item 59: debris pushed outward")
			local pushUp = DestructionPhysics.debrisPushVelocity({ 0, 0, 0 }, { 0, 0, 0 }, 20)
			assertTrue(pushUp[2] > 0, "item 59: centred debris lifts")
			-- Item 62: vault shell gate matrix.
			assertTrue(DestructionPhysics.vaultCanCrack(110, 1.0, nil), "item 62: speed cracks")
			assertTrue(DestructionPhysics.vaultCanCrack(10, 3.0, nil), "item 62: mass cracks")
			assertTrue(
				DestructionPhysics.vaultCanCrack(10, 1.0, "juggernaut"),
				"item 62: Ram cracks"
			)
			assertTrue(
				not DestructionPhysics.vaultCanCrack(109, 2.9, nil),
				"item 62: light+slow blocked"
			)
			-- Item 63: billboard hull multiplier.
			assertEq(
				DestructionPhysics.billboardHullMult("billboard_frame"),
				0.25,
				"item 63: frame mult"
			)
			assertEq(
				DestructionPhysics.billboardHullMult(nil),
				1.0,
				"item 63: plain parts full cost"
			)
			-- Item 66: burn tick due cadence over the 2s window.
			assertTrue(DestructionPhysics.burnTickDue(1.0, 2.0, 0.0), "item 66: first tick due")
			assertTrue(not DestructionPhysics.burnTickDue(0.5, 2.0, 0.0), "item 66: not due early")
			assertTrue(not DestructionPhysics.burnTickDue(2.5, 2.0, 1.0), "item 66: spent after 2s")
			-- Item 68: hull-charge cooldown window.
			assertTrue(
				not DestructionPhysics.impactCooldownActive(nil, 5.0),
				"item 68: first hit free"
			)
			assertTrue(DestructionPhysics.impactCooldownActive(5.0, 5.29), "item 68: inside window")
			assertTrue(
				not DestructionPhysics.impactCooldownActive(5.0, 5.31),
				"item 68: window expired"
			)
			-- Item 69: pre-cracked candidate matrix.
			local foundCandidate = false
			for segIdx = 1, 40 do
				if
					DestructionPhysics.isPreCrackedCandidate(
						"construction",
						"wall",
						"stone",
						"seg_x_wall",
						segIdx
					)
				then
					foundCandidate = true
				end
			end
			assertTrue(foundCandidate, "item 69: some ruins are pre-cracked")
			assertTrue(
				not DestructionPhysics.isPreCrackedCandidate(
					"suburbia",
					"wall",
					"stone",
					"seg_x_wall",
					3
				),
				"item 69: suburbia exempt"
			)
			assertTrue(
				not DestructionPhysics.isPreCrackedCandidate(
					"downtown",
					"wall",
					"glass",
					"seg_x_wall",
					3
				),
				"item 69: glass exempt"
			)
			-- Items 70/71: debris collision matrix.
			assertTrue(
				not DestructionPhysics.rocketHitsDebris(),
				"item 70: rocket never hits debris"
			)
			assertTrue(
				DestructionPhysics.debrisCollidesWith("Default"),
				"item 71: debris meets the floor"
			)
			assertTrue(
				not DestructionPhysics.debrisCollidesWith("Debris"),
				"item 71: debris ignores debris"
			)
			assertTrue(
				not DestructionPhysics.debrisCollidesWith("Projectile"),
				"item 70: debris ignores rocket"
			)
			assertTrue(
				not DestructionPhysics.debrisCollidesWith("Structure"),
				"item 71: debris ignores structures"
			)
			-- Item 72: angular drag decays spin.
			local dragged = DestructionPhysics.draggedAngularVelocity({ 10, -10, 5 }, 0.25)
			assertTrue(
				math.abs(dragged[1]) >= 0 and not (math.abs(dragged[1]) >= 10),
				"item 72: spin decays"
			)
			assertTrue(DestructionPhysics.angularDragFactor(0.25) > 0, "item 72: factor positive")
			-- Item 73: restitution capped at 0.25 for every material.
			for matId, _mat in balance.MATERIALS do
				assertTrue(
					not (DestructionPhysics.debrisRestitution(matId) > 0.25),
					"item 73: " .. matId .. " restitution capped"
				)
			end
		end,
	},
	{
		name = "FP5 items 51-75: client/server wiring source checks",
		run = function()
			local fb = readSrc("src/server/FieldBuilder.lua")
			contains(fb, "glassShardCount", "item 55: FieldBuilder spawns glass shards")
			contains(fb, "_Shard", "item 55: shard parts named")
			contains(fb, "WedgePart", "item 55: triangular wedge shards")
			contains(fb, "_Splinter", "item 57: wood splinter planks")
			contains(fb, "_Chunk", "item 57: stone rubble chunks")
			contains(fb, "pushDebrisFromExplosion", "item 59: explosion debris push")
			contains(fb, "draggedAngularVelocity", "item 72: angular drag applied")
			contains(fb, "CustomPhysicalProperties", "item 73: debris restitution set")
			contains(fb, "debrisRestitution(", "item 73: capped restitution value")
			contains(fb, "collapseSpread(", "item 75: deterministic collapse spread")
			contains(fb, "delayUntil", "item 56: support-snap hang queue")
			contains(fb, "SUPPORT_SNAP_DELAY_SECONDS", "item 56: 0.12s snap timing")
			contains(fb, "_KeystoneTruss", "item 52: yellow truss keystones")
			contains(fb, "spec.isPreCracked", "item 69: pre-cracked overlay at build")
			contains(fb, "activeDebris", "items 59/72: live debris tracked")
			contains(fb, "COLLISION_GROUPS.DEBRIS", "item 70: broken parts join Debris group")

			local ec = readSrc("src/client/EffectsController.lua")
			contains(ec, "function EffectsController.spawnSteelSpark", "item 67: steel spark VFX")
			contains(ec, "function EffectsController.spawnWaterBurst", "item 61: water splash VFX")
			contains(
				ec,
				"function EffectsController.spawnVaultGoldBurst",
				"item 62: gold burst VFX"
			)
			contains(ec, "function EffectsController.spawnIgnitionFlames", "item 66: rising flames")
			contains(ec, "function EffectsController.spawnBurnTick", "item 66: burn tick popup")
			contains(ec, "function EffectsController.spawnExplosionPush", "item 59: push ring VFX")
			contains(ec, "function EffectsController.spawnCraneDrop", "item 64: crane drop cue")

			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "pushDebrisFromExplosion", "item 59: server pushes debris")
			contains(gs, "BurnTick", "item 66: server forwards burn ticks")

			local cb = readSrc("src/client/ClientBootstrap.client.lua")
			contains(cb, "DOMINO!", "item 51: DOMINO stamp wired")
			contains(cb, "playSupportCreak", "item 56: creak wired")
			contains(cb, "spawnSteelSpark", "item 67: client steel sparks")
			contains(cb, "spawnWaterBurst", "item 61: client water burst")
			contains(cb, "spawnVaultGoldBurst", "item 62: client gold burst")
			contains(cb, "spawnIgnitionFlames", "item 66: client flames")
			contains(cb, "spawnBurnTick", "item 66: client burn tick")
			contains(cb, "spawnExplosionPush", "item 59: client push ring")
			contains(cb, "spawnCraneDrop", "item 64: client crane cue")

			local ac = readSrc("src/client/AudioController.lua")
			contains(ac, "function AudioController.playSupportCreak", "item 56: creaking groan SFX")

			local cg = readSrc("src/shared/CanyonGenerator.lua")
			contains(cg, "propane_line", "item 58: propane lines authored")
			contains(cg, "crane_cable", "item 64: crane cable authored")
			contains(cg, "skybridge", "item 65: skybridges authored")
			contains(cg, "water_tower", "item 61: water towers authored")
			contains(cg, "bank_vault", "item 62: bank vaults authored")
			contains(cg, "billboard_frame", "item 63: billboard frames authored")
		end,
	},
}
