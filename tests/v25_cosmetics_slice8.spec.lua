--!nonstrict
--[[
	FP5 Slice 8 spec (items 176-200): cosmetics slots/decals/wreck/pads/
	gates, layered skins, collection + mastery + randomize + wishlist,
	combo bundle, VIP kit, gates styles, shine/popularity, thruster
	flames, chain stingers, Condemn auras, comic FX, gift wrap, preview
	perf, and the item-200 zero-stat twin proof. Pure rules + live
	GameCore/MetaSystem/Monetization flows + @lune/fs wiring checks.
]]
local fs = require("@lune/fs")
local balance = require("../src/shared/balance")
local CosmeticShop = require("../src/shared/CosmeticShop")
local DamageModel = require("../src/shared/DamageModel")
local GameCore = require("../src/shared/GameCore")
local MetaSystem = require("../src/shared/MetaSystem")
local Monetization = require("../src/shared/Monetization")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RunCore = require("../src/shared/RunCore")
local TrackSystem = require("../src/shared/TrackSystem")
local function T(c, m)
	if not c then
		error(m or "assert failed")
	end
end
local function E(g, w, m)
	if g ~= w then
		error(string.format("%s (got %s want %s)", m or "mismatch", tostring(g), tostring(w)))
	end
end
local function C(text, needle, m)
	T(string.find(text, needle, 1, true) ~= nil, m or ("missing " .. needle))
end
local function NC(text, needle, m)
	T(string.find(text, needle, 1, true) == nil, m or ("unexpected " .. needle))
end
local function S(p)
	return fs.readFile(p)
end
local function grantUntil(p, n)
	local owned = CosmeticShop.collectionProgress(p).owned
	for _, e in CosmeticShop.collectiblePool() do
		if owned >= n then
			break
		end
		if CosmeticShop.grantCosmetic(p, e.slot, e.cosmeticId) then
			owned += 1
		end
	end
	return owned
end
return {
	{
		name = "FP5 176-179: four new cosmetic slots, catalog visuals, equip + receipt grants",
		run = function()
			E(CosmeticShop.countCosmeticsInSlot("decal"), 6, "6 decals")
			E(CosmeticShop.countCosmeticsInSlot("wreck_fx"), 5, "5 wreck styles")
			E(CosmeticShop.countCosmeticsInSlot("launch_pad"), 4, "4 pads")
			E(CosmeticShop.countCosmeticsInSlot("gate_style"), 4, "4 gate styles")
			local kinds = {}
			for _, cid in
				{
					"shark_teeth",
					"flaming_skull",
					"lightning_bolt",
					"bullseye",
					"starburst",
					"caution_stripes",
				}
			do
				local v = CosmeticShop.decalVisual(cid)
				T(v ~= nil and not kinds[v.kind], "decal visual+kind " .. cid)
				kinds[(v :: any).kind] = true
			end
			for _, cid in
				{
					"pixel_shatter",
					"golden_fireworks",
					"plasma_implosion",
					"comic_confetti",
					"toxic_smoke",
				}
			do
				local v = CosmeticShop.wreckVisual(cid)
				E(v.cosmeticId, cid, "wreck " .. cid)
				T(v.particleCount > 0 and v.word ~= "", "wreck spec " .. cid)
			end
			E(CosmeticShop.wreckVisual("plasma_implosion").ringMode, "implode", "implosion ring")
			E(CosmeticShop.wreckVisual("golden_fireworks").ringMode, "fireworks", "fireworks ring")
			for _, cid in
				{ "gold_vip_pad", "neon_cyber_pad", "magma_crater_pad", "checkered_racing_pad" }
			do
				T(CosmeticShop.launchPadVisual(cid) ~= nil, "pad " .. cid)
			end
			for _, cid in { "gold_holo", "cyber_grid", "flame_arch", "rainbow_prism_gate" } do
				T(CosmeticShop.gateStyleVisual(cid) ~= nil, "gate " .. cid)
			end
			for slot, _ in CosmeticShop.PRICE_BANDS do
				for _, item in CosmeticShop.cosmeticsInSlot(slot) do
					T(item.productId > 0, "real productId " .. item.id)
					E(item.grantsPower, false, "zero power " .. item.id)
					T(CosmeticShop.priceInSweetSpot(item), "sweet spot " .. item.id)
				end
			end
			T(Monetization.verifyNoPowerCatalog(), "catalog zero power")
			for _, slot in CosmeticShop.COSMETIC_SLOTS do
				T(CosmeticShop.ownedKeyForSlot(slot) ~= nil, "owned key " .. slot)
				T(CosmeticShop.equipKeyForSlot(slot) ~= nil, "equip key " .. slot)
			end
			local p = ProfileCore.defaultData()
			local core = GameCore.create()
			GameCore.addPlayer(core, 9101, "TrimKid", p)
			T(
				not GameCore.handleEquipCosmetic(core, 9101, "decal", "shark_teeth", 1000),
				"unowned decal rejected"
			)
			CosmeticShop.grantCosmetic(p, "decal", "shark_teeth")
			CosmeticShop.grantCosmetic(p, "launch_pad", "gold_vip_pad")
			CosmeticShop.grantCosmetic(p, "gate_style", "cyber_grid")
			CosmeticShop.grantCosmetic(p, "wreck_fx", "toxic_smoke")
			T(
				GameCore.handleEquipCosmetic(core, 9101, "decal", "shark_teeth", 1001),
				"decal equips"
			)
			E(p.EquippedDecal, "shark_teeth", "decal lands")
			T(
				GameCore.handleEquipCosmetic(core, 9101, "launch_pad", "gold_vip_pad", 1002),
				"pad equips"
			)
			T(
				GameCore.handleEquipCosmetic(core, 9101, "gate_style", "cyber_grid", 1003),
				"gate equips"
			)
			T(
				GameCore.handleEquipCosmetic(core, 9101, "wreck_fx", "toxic_smoke", 1004),
				"wreck equips"
			)
			T(
				not GameCore.handleEquipCosmetic(core, 9101, "nonsense", "x", 1005),
				"bad slot rejected"
			)
			local buyer = ProfileCore.defaultData()
			local oc = Monetization.processReceipt({
				receiptId = "r_wreck_1",
				itemId = "cos_wreck_pixel",
				now = 200,
				profile = buyer,
			})
			T(oc.granted and buyer.OwnedWreckStyles.pixel_shatter == true, "wreck receipt grants")
		end,
	},
	{
		name = "FP5 181-185: layered skin materials and the four hero skins",
		run = function()
			local bodies, stacks = {}, {}
			for _, item in CosmeticShop.cosmeticsInSlot("skin") do
				local cid = item.cosmeticId or ""
				local v = CosmeticShop.skinVisual(cid) :: any
				T(v ~= nil, "skin visual " .. cid)
				T(
					v.stripeMaterial ~= "" and v.ventMaterial ~= "" and v.trimMaterial ~= "",
					"layers " .. cid
				)
				E(v.canopyMaterial, "Glass", "glass canopy " .. cid)
				T(CosmeticShop.skinPreservesFittings(cid), "fittings " .. cid)
				bodies[v.material] = true
				stacks[v.material .. "|" .. v.stripeMaterial .. "|" .. v.ventMaterial .. "|" .. v.trimMaterial] =
					true
			end
			local nb, ns = 0, 0
			for _ in bodies do
				nb += 1
			end
			for _ in stacks do
				ns += 1
			end
			T(nb >= 3, "distinct body materials")
			T(ns >= 4, "distinct layered stacks")
			local gold = CosmeticShop.skinVisual("gold") :: any
			E(gold.metallicSheen, true, "gold sheen")
			E(gold.trimMaterial, "DiamondPlate", "gold carbon trim")
			T(gold.trimRgb[1] + gold.trimRgb[2] + gold.trimRgb[3] < 200, "gold trim dark carbon")
			local magma = CosmeticShop.skinVisual("magma_lava") :: any
			E(magma.material, "DiamondPlate", "magma obsidian body")
			T(
				magma.plateRgb[1] + magma.plateRgb[2] + magma.plateRgb[3] < 120,
				"magma plates dark obsidian"
			)
			E(magma.ventMaterial, "Neon", "magma glowing fissures")
			local stealth = CosmeticShop.skinVisual("chrome_stealth") :: any
			E(stealth.wingMaterial, "Metal", "stealth wing material")
			T(
				stealth.wingRgb[1] + stealth.wingRgb[2] + stealth.wingRgb[3] < 120,
				"stealth matte black wings"
			)
			T(stealth.trimRgb[1] >= 200, "stealth silver-chrome nose")
			E(stealth.ventMaterial, "Neon", "stealth cyan vent lines")
			T(stealth.accentRgb[3] >= 200, "stealth cyan accents")
			local shark = CosmeticShop.skinVisual("shark_mouth") :: any
			T(shark.bodyRgb[2] >= shark.bodyRgb[1], "shark olive/gray paneling")
			E(shark.decal, "shark_mouth", "shark decal layer")
			local rv = S("src/client/RocketVisuals.lua")
			for _, needle in
				{
					"GoldCarbonTrim_",
					"ObsidianPlate_",
					"MagmaCrack_",
					"SharkTeeth_",
					"StealthPanel",
					"NoseArtDecalBand",
				}
			do
				C(rv, needle, "RocketVisuals hero layer " .. needle)
			end
		end,
	},
	{
		name = "FP5 180/186/187/199: collection milestones, randomize, mastery skins, wishlist",
		run = function()
			local p = ProfileCore.defaultData()
			local prog0 = CosmeticShop.collectionProgress(p)
			T(prog0.total >= 36, "collection pool at least 36")
			E(
				prog0.text,
				string.format("%d / %d COLLECTED", prog0.owned, prog0.total),
				"progress text"
			)
			E(grantUntil(p, 5), 5, "grant to 5 owned")
			local awards = CosmeticShop.evaluateCollectionMilestones(p)
			E(#awards, 1, "5-owned milestone pays once")
			E(p.Rubble, 250, "collect_5 pays 250 RBL")
			E(#CosmeticShop.evaluateCollectionMilestones(p), 0, "milestone never repays")
			E(grantUntil(p, 15), 15, "grant to 15 owned")
			local a15 = CosmeticShop.evaluateCollectionMilestones(p)
			E(#a15, 1, "15-owned milestone pays")
			E(p.Rubble, 1250, "collect_15 pays +1000")
			local nxt = CosmeticShop.nextCollectionMilestone(p)
			T(nxt ~= nil and nxt.owned == 25, "next collection milestone is 25")
			local rp = ProfileCore.defaultData()
			rp.OwnedSkins = { alpha = true, beta = true, gamma = true }
			rp.OwnedTrails = { trail_a = true }
			T(not CosmeticShop.canRandomizeCosmetics(rp), "4 owned cannot randomize yet")
			rp.OwnedTrails.trail_b = true
			T(CosmeticShop.canRandomizeCosmetics(rp), "5 owned can randomize")
			local changed = CosmeticShop.applyRandomizedEquipped(rp, 42)
			T(#changed >= 2, "randomize equips skin+trail slots")
			T(rp.OwnedSkins[rp.EquippedSkin] == true, "random skin is owned")
			T(rp.OwnedTrails[rp.EquippedTrail] == true, "random trail is owned")
			local firstSkin, firstTrail = rp.EquippedSkin, rp.EquippedTrail
			rp.EquippedSkin, rp.EquippedTrail = "", ""
			CosmeticShop.applyRandomizedEquipped(rp, 42)
			E(rp.EquippedSkin, firstSkin, "same seed same skin (deterministic)")
			E(rp.EquippedTrail, firstTrail, "same seed same trail")
			local core = GameCore.create()
			local gp = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9202, "RandKid", gp)
			local okT, reasonT =
				GameCore.handleToggleRandomizeCosmetics(core, 9202, { enabled = true }, 1000)
			T(not okT and reasonT == "need_5_skins_or_trails", "toggle blocked under 5 owned")
			T(
				not GameCore.handleToggleRandomizeCosmetics(core, 9202, "nope", 1001),
				"toggle wrong-type"
			)
			gp.OwnedSkins = { a1 = true, a2 = true, a3 = true, a4 = true, a5 = true }
			T(
				GameCore.handleToggleRandomizeCosmetics(core, 9202, { enabled = true }, 1002),
				"toggle on at 5"
			)
			T(gp.RandomizeCosmetics == true, "randomize flag lands")
			T(
				GameCore.handleToggleRandomizeCosmetics(core, 9202, { enabled = false }, 1003),
				"toggle off always allowed"
			)
			local mp = ProfileCore.defaultData()
			for _, prog in CosmeticShop.masteryProgress(mp) do
				T(not prog.unlocked, "fresh mastery locked " .. prog.id)
			end
			mp.LifetimeGlassBroken = 500
			local half = CosmeticShop.masteryProgress(mp)[1]
			E(half.id, "glass_breaker", "glass mastery is first")
			T(half.fraction == 0.5 and not half.unlocked, "halfway glass mastery")
			mp.LifetimeGlassBroken = 1000
			mp.LifetimeCoresDestroyed = 250
			mp.RacesWon = 10
			mp.CondemnLevel = 3
			local granted = CosmeticShop.evaluateMasterySkins(mp)
			E(#granted, 4, "all four mastery skins grant at targets")
			E(#CosmeticShop.evaluateMasterySkins(mp), 0, "mastery grants exactly once")
			for _, item in balance.MONETIZATION do
				if item.category == "cosmetic" then
					for _, mid in { "glass_breaker", "core_hunter", "race_ace", "condemn_legend" } do
						T(item.cosmeticId ~= mid, "mastery skin never sold: " .. mid)
					end
				end
			end
			local cp = ProfileCore.defaultData()
			cp.CondemnLevel = 2
			cp.LifetimeDamageDealt = balance.CONDEMN.LIFETIME_DAMAGE_THRESHOLD * 3
			cp.LifetimeRuns = balance.CONDEMN.MIN_LIFETIME_RUNS * 3
			local okC, _, newLv = MetaSystem.tryCondemn(cp)
			T(okC and newLv == 3, "condemn to Lv3 lands")
			T(cp.OwnedSkins.condemn_legend == true, "Condemn Legend mastery grants at Lv3")
			local wp = ProfileCore.defaultData()
			local okW, reasonW = CosmeticShop.setWishlistItem(wp, "cos_skin_gold")
			T(okW, "catalog wishlist pin: " .. tostring(reasonW))
			local ws = CosmeticShop.wishlistStatus(wp)
			E(ws.name, "Solid Gold Rocket Skin", "wishlist resolves name")
			T(not ws.owned, "wishlist gold not owned yet")
			CosmeticShop.grantCosmetic(wp, "skin", "gold")
			T(CosmeticShop.wishlistStatus(wp).owned, "wishlist flips owned after grant")
			T(
				not select(1, CosmeticShop.setWishlistItem(wp, "pass_2x_rubble")),
				"non-cosmetic pin rejected"
			)
			T(not select(1, CosmeticShop.setWishlistItem(wp, "nope_item")), "unknown pin rejected")
			T(
				select(1, CosmeticShop.setWishlistItem(wp, "mastery_glass_breaker")),
				"mastery pin allowed"
			)
			T(select(1, CosmeticShop.setWishlistItem(wp, "")), "pin clear allowed")
			local goal = CosmeticShop.nextMilestoneSkin(ProfileCore.defaultData())
			T(goal ~= nil and goal.cosmeticId == "glass_breaker", "next goal is first mastery skin")
			local done = ProfileCore.defaultData()
			done.LifetimeGlassBroken, done.LifetimeCoresDestroyed, done.RacesWon, done.CondemnLevel =
				1000, 250, 10, 3
			CosmeticShop.evaluateMasterySkins(done)
			local goal2 = CosmeticShop.nextMilestoneSkin(done)
			T(goal2 ~= nil and goal2.source == "milestone", "next goal falls through to milestones")
		end,
	},
	{
		name = "FP5 191/194/179: combo bundle, VIP daily chest, gate styles on PB + hub gates",
		run = function()
			local bundle = CosmeticShop.comboBundle()
			E(bundle.discountPct, 20, "bundle is 20 percent off")
			E(CosmeticShop.comboBundleIndividualTotal(), 199 + 49 + 99, "bundle individual total")
			E(CosmeticShop.comboBundlePrice(), 278, "bundle price is 80 percent rounded")
			local slots = {}
			for _, iid in bundle.itemIds do
				local it = balance.MONETIZATION[iid]
				T(it ~= nil, "bundle item exists " .. iid)
				slots[(it :: any).cosmeticSlot] = true
			end
			T(slots.skin and slots.trail and slots.shatter_fx, "bundle = skin+trail+FX")
			local bp = ProfileCore.defaultData()
			local oc = Monetization.processReceipt({
				receiptId = "r_bundle_1",
				itemId = "prod_combo_bundle_magma",
				now = 300,
				profile = bp,
			})
			T(oc.granted, "bundle receipt grants")
			T(
				bp.OwnedSkins.magma_lava
					and bp.OwnedTrails.embers
					and bp.OwnedShatterFX.party_confetti,
				"bundle grants all three"
			)
			local oc2 = Monetization.processReceipt({
				receiptId = "r_bundle_1",
				itemId = "prod_combo_bundle_magma",
				now = 301,
				profile = bp,
			})
			T(not oc2.granted, "bundle replay never re-grants")
			local vp = ProfileCore.defaultData()
			E(CosmeticShop.vipKit(vp).chatTag, "", "non-VIP has no tag")
			local okV, reasonV, amtV = CosmeticShop.claimVipDailyBonus(vp, "2026-12-09")
			T(not okV and reasonV == "not_vip" and amtV == 0, "non-VIP chest rejected")
			vp.OwnsVIP = true
			local kit = CosmeticShop.vipKit(vp)
			E(kit.chatTag, "VIP", "VIP animated tag")
			T(kit.animated and kit.padTrimRgb[1] >= 200, "VIP kit gold trim animated")
			local ok1, _, amt1 = CosmeticShop.claimVipDailyBonus(vp, "2026-12-09")
			T(ok1 and amt1 == CosmeticShop.VIP_DAILY_BONUS_RUBBLE, "VIP daily pays")
			E(vp.Rubble, CosmeticShop.VIP_DAILY_BONUS_RUBBLE, "VIP daily credits Rubble")
			T(
				not select(1, CosmeticShop.claimVipDailyBonus(vp, "2026-12-09")),
				"VIP daily once per day"
			)
			T(
				select(1, CosmeticShop.claimVipDailyBonus(vp, "2026-12-10")),
				"VIP daily again next UTC day"
			)
			local core = GameCore.create()
			GameCore.addPlayer(core, 9303, "VipKid", vp)
			T(
				select(1, GameCore.handleClaimVipDailyBonus(core, 9303, 1000, "2026-12-11")),
				"GameCore VIP claim lands"
			)
			T(
				not select(1, GameCore.handleClaimVipDailyBonus(core, 9303, 1001, "2026-12-11")),
				"GameCore VIP replay blocked"
			)
			local gp2 = ProfileCore.defaultData()
			gp2.BestDistance = 2000
			CosmeticShop.grantCosmetic(gp2, "gate_style", "cyber_grid")
			gp2.EquippedGateStyle = "cyber_grid"
			local gates = MetaSystem.buildDistanceGates(gp2, {
				{ userId = 55, name = "Rival", bestDistance = 3000, gateStyleId = "gold_holo" },
			}, false, nil, nil)
			local byKind = {}
			for _, g in gates do
				byKind[g.kind] = g
			end
			E(byKind.personal_best.gateStyleId, "cyber_grid", "PB gate wears owner style")
			E(byKind.hub_leader.gateStyleId, "gold_holo", "hub gate wears leader style")
			T(
				string.find(byKind.hub_leader.label, "RIVAL", 1, true) ~= nil,
				"hub gate label names leader"
			)
			local core2 = GameCore.create()
			local lp = ProfileCore.defaultData()
			lp.BestDistance = 2500
			CosmeticShop.grantCosmetic(lp, "gate_style", "flame_arch")
			lp.EquippedGateStyle = "flame_arch"
			GameCore.addPlayer(core2, 9404, "LeaderKid", lp)
			local leaders = GameCore.getHubLeaders(core2, 9999)
			E(leaders[1].gateStyleId, "flame_arch", "hub leaders carry owned gate style")
			local fb = S("src/server/FieldBuilder.lua")
			C(fb, "GateStyleId", "gate style stamped on built gates")
			C(fb, "pylonRgb", "gate pylons use style pylon tint")
		end,
	},
	{
		name = "FP5 188/189/192/193/195/196/197/198: shine, popularity, flames, stingers, auras, comic, gift, perf",
		run = function()
			for _, rid in { "epic", "legendary", "mythic" } do
				T(CosmeticShop.rarityShineForRarity(rid).eligible, "shine eligible " .. rid)
			end
			T(not CosmeticShop.rarityShineForRarity("rare").eligible, "rare cards do not shine")
			local popGold, pctGold = CosmeticShop.popularityBadge("cos_skin_gold")
			T(string.find(popGold, "POPULAR!", 1, true) ~= nil and pctGold >= 30, "gold is POPULAR")
			local popMagma = CosmeticShop.popularityBadge("cos_skin_magma")
			T(string.find(popMagma, "EQUIPPED BY 27%%", 1, false) ~= nil, "magma top-pilot pct")
			E(
				select(2, CosmeticShop.popularityBadge("cos_skin_hazard")),
				0,
				"hazard has no popularity badge"
			)
			local plasma = CosmeticShop.thrusterFlameForTrail("plasma")
			T(plasma.outerRgb[3] >= 200 and plasma.outerRgb[1] < 120, "plasma flame electric cyan")
			local magmaF = CosmeticShop.thrusterFlameForTrail("magma")
			T(magmaF.outerRgb[1] >= 200 and magmaF.outerRgb[2] < 80, "magma flame crimson-orange")
			local rainbow = CosmeticShop.thrusterFlameForTrail("rainbow_prism", 0.05)
			T(rainbow.cyclesPrism, "rainbow flame cycles prism")
			local phaseA = CosmeticShop.rainbowFlameRgb(0.05)
			local phaseB = CosmeticShop.rainbowFlameRgb(0.5)
			T(
				phaseA[1] ~= phaseB[1] or phaseA[2] ~= phaseB[2],
				"rainbow flame color moves with phase"
			)
			local sting = CosmeticShop.chainStinger("plasma_hum", 2)
			E(sting.kind, "synth_arpeggio", "sci-fi synth arpeggio")
			E(#sting.notes, 3, "arpeggio has three notes")
			T(sting.notes[3].pitch > sting.notes[1].pitch, "arpeggio rises")
			local sting5 = CosmeticShop.chainStinger("plasma_hum", 5)
			T(sting5.notes[1].pitch > sting.notes[1].pitch, "5x stinger pitches above 2x")
			local brass = CosmeticShop.chainStinger("airhorn", 3)
			E(brass.kind, "brass_stab", "airhorn brass stabs")
			E(brass.notes[1].soundKey, "hornAirhorn", "brass uses horn sound")
			E(CosmeticShop.chainStinger("airhorn", 1).kind, "none", "no stinger below 2x")
			E(CosmeticShop.chainStinger("", 2).kind, "ping", "default ping stinger")
			local a0 = CosmeticShop.condemnAuraVisual(0)
			T(
				a0.emberRatePerSec == 0 and a0.orbitRingCount == 0 and a0.lightningArcCount == 0,
				"no aura at Lv0"
			)
			local a1 = CosmeticShop.condemnAuraVisual(1)
			T(a1.emberRatePerSec > 0 and a1.orbitRingCount == 0, "Lv1 gold sparks only")
			T(CosmeticShop.condemnAuraVisual(2).orbitRingCount >= 2, "Lv2 orbiting plasma rings")
			T(CosmeticShop.condemnAuraVisual(3).wingtipHaloCount >= 2, "Lv3 wingtip halos")
			T(CosmeticShop.condemnAuraVisual(5).lightningArcCount >= 4, "Lv5 lightning arcs")
			local words = {}
			for _, vis in CosmeticShop.SHATTER_VISUALS do
				words[vis.word] = vis
				T(
					vis.outlineRgb[1] + vis.outlineRgb[2] + vis.outlineRgb[3] < 150,
					"comic ink outline is bold dark"
				)
				T(vis.speedLineCount >= 8, "comic radial speed lines")
			end
			for _, w in { "BOOM!", "KABOOM!", "CRUNCH!", "POW!" } do
				T(words[w] ~= nil, "comic word ships crisp: " .. w)
			end
			local gw = CosmeticShop.giftWrapSpec()
			T(gw.tapToOpen and gw.crateFallSeconds > 0, "gift crate falls and taps open")
			E(gw.burstWord, "GIFT!", "gift burst word")
			T(
				string.find(
					CosmeticShop.giftWrapLabel("Chrome Rocket Skin"),
					"Chrome Rocket Skin",
					1,
					true
				) ~= nil,
				"gift label names item"
			)
			local perf = CosmeticShop.previewPerfSpec()
			E(perf.minFps, 30, "preview floor 30 FPS")
			E(perf.maxFps, 60, "preview cap 60 FPS")
			T(not CosmeticShop.previewStepDue(0.01), "preview step not due at 10ms")
			T(CosmeticShop.previewStepDue(0.04), "preview step due past 33ms")
			E(CosmeticShop.previewTargetOverflow(30), 6, "preview overflow trims oldest")
		end,
	},
	{
		name = "FP5 176/177/178/190/195/197/198: client + server wiring source checks",
		run = function()
			local hub = S("src/client/ui/HubSurface.lua")
			for _, needle in
				{
					"RarityShine",
					"rarityShineFrames",
					"popularityBadge",
					"CosmeticCollectionCard",
					"CollectionProgressBar",
					"ComboBundleCard",
					"comboBundlePrice",
					"WishlistPinButton",
					"RandomizeCosmeticsButton",
					"VipDailyChestButton",
					"previewLevels",
					"computeMorph(previewLevels, previewCondemn)",
					"previewStepDue",
					"previewTargetOverflow",
				}
			do
				C(hub, needle, "HubSurface wiring " .. needle)
			end
			local hud = S("src/client/HudController.lua")
			for _, needle in { "toggle_randomize_cosmetics", "set_wishlist", "claim_vip_daily" } do
				C(hud, needle, "HudController meta wiring " .. needle)
			end
			local fx = S("src/client/EffectsController.lua")
			for _, needle in
				{
					"spawnWreckStyle",
					"setEquippedWreckStyle",
					"spawnGiftWrapCrate",
					"ClickDetector",
					"crateFallSeconds",
				}
			do
				C(fx, needle, "EffectsController wiring " .. needle)
			end
			local rv = S("src/client/RocketVisuals.lua")
			for _, needle in
				{
					"NoseArtDecalBand",
					"CondemnOrbitRing_",
					"CondemnWingtipHalo",
					"CondemnLightningArc_",
					"thrusterFlameForTrail",
				}
			do
				C(rv, needle, "RocketVisuals wiring " .. needle)
			end
			local ac = S("src/client/AudioController.lua")
			C(ac, "playChainLevelUp", "chain stinger playback wired")
			local gs = S("src/server/GameServer.lua")
			for _, needle in
				{
					"EquippedLaunchPad",
					"launchPadVisual",
					"VipGoldTrim",
					"CosmeticGiftWrap",
					"claim_vip_daily",
				}
			do
				C(gs, needle, "GameServer wiring " .. needle)
			end
			local shop = S("src/client/ui/ShopSurface.lua")
			C(
				shop,
				"buildModularChassis(world, morph, skin, condemnLevel)",
				"garage preview on current morph"
			)
		end,
	},
	{
		name = "FP5 200: zero stat differences - cosmetics never alter RunCore or DamageModel outputs",
		run = function()
			local function twinRun()
				local run = RunCore.createRun(1, 4242, TrackSystem.defaultLevels(), false, false)
				run.pos = { 0, 58, -10 }
				local seg = run.segments[1]
				RunCore.reportImpact(run, 1, seg.parts[1].id, 40, nil)
				RunCore.reportImpact(run, 1, seg.parts[2].id, 40, nil)
				for _ = 1, 10 do
					RunCore.step(
						run,
						0.1,
						{ steerX = 0.1, steerY = 0.2, throttle = 1.0, airBrake = false }
					)
				end
				RunCore.endRun(run, "fuel")
				return RunCore.settleRun(run, 1.0, false, false), run
			end
			local s1, r1 = twinRun()
			local s2, r2 = twinRun()
			T(s1 ~= nil and s2 ~= nil, "twin runs settle")
			E(s1.damageDealt, s2.damageDealt, "twin damage identical")
			E(s1.finalRubble, s2.finalRubble, "twin payout identical")
			E(r1.integrity, r2.integrity, "twin hull identical")
			E(r1.fuel, r2.fuel, "twin fuel identical")
			E(r1.chainMultiplier, r2.chainMultiplier, "twin chain identical")
			local stats = TrackSystem.computeStats(TrackSystem.defaultLevels())
			local h1 = DamageModel.computeHullCost("stone", 120, stats, false, false, 3000)
			local h2 = DamageModel.computeHullCost("stone", 120, stats, false, false, 3000)
			E(h1, h2, "hull cost pure twin")
			local function dressedCore(withCosmetics)
				local p = ProfileCore.defaultData()
				if withCosmetics then
					CosmeticShop.grantCosmetic(p, "skin", "gold")
					CosmeticShop.grantCosmetic(p, "trail", "rainbow_prism")
					CosmeticShop.grantCosmetic(p, "decal", "flaming_skull")
					CosmeticShop.grantCosmetic(p, "wreck_fx", "plasma_implosion")
					CosmeticShop.grantCosmetic(p, "launch_pad", "magma_crater_pad")
					CosmeticShop.grantCosmetic(p, "gate_style", "rainbow_prism_gate")
					p.EquippedSkin = "gold"
					p.EquippedTrail = "rainbow_prism"
					p.EquippedDecal = "flaming_skull"
					p.EquippedWreckStyle = "plasma_implosion"
					p.EquippedLaunchPad = "magma_crater_pad"
					p.EquippedGateStyle = "rainbow_prism_gate"
				end
				local core = GameCore.create()
				GameCore.addPlayer(core, 9505, "TwinPilot", p)
				local ok, _, res = GameCore.handleStartRun(core, 9505, {}, 5000, "2026-12-09")
				T(ok and res ~= nil, "twin start run lands")
				return res
			end
			local naked = dressedCore(false)
			local dressed = dressedCore(true)
			E(dressed.maxFuel, naked.maxFuel, "dressed fuel capacity identical")
			E(dressed.maxIntegrity, naked.maxIntegrity, "dressed hull identical")
			E(
				dressed.morph.engineNozzleCount,
				naked.morph.engineNozzleCount,
				"dressed morph identical"
			)
			E(
				dressed.specializationId,
				naked.specializationId,
				"cosmetics never touch specialization"
			)
			local runCoreSrc = S("src/shared/RunCore.lua")
			local damageSrc = S("src/shared/DamageModel.lua")
			for _, needle in { "CosmeticShop", "EquippedSkin", "EquippedTrail", "EquippedDecal" } do
				NC(runCoreSrc, needle, "RunCore never reads cosmetics: " .. needle)
				NC(damageSrc, needle, "DamageModel never reads cosmetics: " .. needle)
			end
		end,
	},
}
