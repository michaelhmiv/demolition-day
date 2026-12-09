--!nonstrict
--[[
	FP4 Section 7 spec (rows 191-215): Cosmetic Shop, Previews & Retention.

	Drives the pure CosmeticShop rules the HubSurface shop lays out from
	(catalog counts + rarity + price bands, preview camera/lights/grid,
	trail/shatter/audio visual specs, owned/equipped filters, redeem
	codes, milestone cosmetics, contract progress/reroll/streak bits,
	CotD seed label, badges, weekly featured pick, Live-Ops NEW! flags,
	the try-before-you-buy trial, gift eligibility), plus GameCore trial
	+ equip handlers and @lune/fs source checks for the Roblox-only
	wiring (spinning 3D thumbnails, drag-to-spin, dedicated CotD drawer,
	Condemn modal buttons, PLAY SOUND / TRY FREE 1 RUN / GIFT COSMETIC).
]]

local fs = require("@lune/fs")

local balance = require("../src/shared/balance")
local CosmeticShop = require("../src/shared/CosmeticShop")
local GameCore = require("../src/shared/GameCore")
local MetaSystem = require("../src/shared/MetaSystem")
local Monetization = require("../src/shared/Monetization")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RunCore = require("../src/shared/RunCore")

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

local function makeSummary(overrides)
	local base = {
		runId = 1,
		seed = 4242,
		endReason = "fuel",
		distance = 1500,
		elapsed = 40,
		damageDealt = 5000,
		bankedScorePickups = 0,
		maxChainMultiplier = 2,
		partsBroken = 20,
		glassBroken = 0,
		woodBroken = 0,
		stoneBroken = 0,
		steelBroken = 0,
		coresDestroyed = 0,
		explosivesDetonated = 0,
		tankersDestroyed = 0,
		depotsDestroyed = 0,
		updraftsUsed = 0,
		pickupsCollected = 0,
		tankerDropsCollected = 0,
		bestSingleStructurePayout = 10,
		baseRubble = 100,
		finalRubble = 100,
		usedEmergencyRefuel = false,
		nonQualifying = false,
		isCotD = false,
		isFirstRun = false,
	}
	for k, v in overrides do
		base[k] = v
	end
	return base
end

local function cosmeticNamed(namePart: string)
	for _, item in balance.MONETIZATION do
		if item.category == "cosmetic" and string.find(item.name, namePart, 1, true) ~= nil then
			return item
		end
	end
	return nil
end

return {
	{
		name = "FP4 rows 195/196/197/198: catalog ships 6+ skins, 5+ trails, 4+ shatter FX, 4+ horns",
		run = function()
			assertTrue(CosmeticShop.countCosmeticsInSlot("skin") >= 6, "at least 6 skins")
			assertTrue(CosmeticShop.countCosmeticsInSlot("trail") >= 5, "at least 5 trails")
			assertTrue(
				CosmeticShop.countCosmeticsInSlot("shatter_fx") >= 4,
				"at least 4 shatter FX packs"
			)
			assertTrue(CosmeticShop.countCosmeticsInSlot("audio_fx") >= 4, "at least 4 horn packs")
			for _, wanted in
				{
					"Hazard Stripe",
					"Solid Gold",
					"Chrome Stealth",
					"Magma Lava",
					"Cyber Neon",
					"Shark Mouth",
				}
			do
				assertTrue(cosmeticNamed(wanted) ~= nil, "skin present: " .. wanted)
			end
			for _, wanted in
				{
					"Flame Embers",
					"Plasma",
					"Rainbow Prism",
					"Golden Sparkles",
					"Dark Smoke",
				}
			do
				assertTrue(cosmeticNamed(wanted) ~= nil, "trail present: " .. wanted)
			end
			for _, wanted in
				{ "Comic BOOM!", "Neon Cyber Grid", "Golden Shockwave", "Party Confetti" }
			do
				assertTrue(cosmeticNamed(wanted) ~= nil, "FX present: " .. wanted)
			end
			for _, wanted in { "Jet Afterburner", "Plasma Hum", "Airhorn", "Train Whistle" } do
				assertTrue(cosmeticNamed(wanted) ~= nil, "horn present: " .. wanted)
			end
		end,
	},
	{
		name = "FP4 rows 199/212: rarity tiers (rare/epic/legendary/mythic), sweet-spot prices, zero power",
		run = function()
			local tiersSeen: { [string]: boolean } = {}
			for slot, _ in CosmeticShop.PRICE_BANDS do
				for _, item in CosmeticShop.cosmeticsInSlot(slot) do
					assertTrue(CosmeticShop.priceInSweetSpot(item), "price in band: " .. item.id)
					assertEq(item.productId, 0, "productId placeholder: " .. item.id)
					assertEq(item.grantsPower, false, "zero power: " .. item.id)
					local rarity = CosmeticShop.rarityForItem(item)
					tiersSeen[rarity.id] = true
					assertTrue(#rarity.rgb == 3, "rarity color: " .. rarity.id)
				end
			end
			for _, tier in { "rare", "epic", "legendary", "mythic" } do
				assertTrue(tiersSeen[tier] == true, "rarity tier shipped: " .. tier)
			end
			assertEq(CosmeticShop.RARITIES.mythic.rainbow, true, "mythic is rainbow")
			assertEq(CosmeticShop.RARITIES.legendary.label, "LEGENDARY", "legendary label")
			local starter = balance.MONETIZATION.prod_starter_pack
			assertEq(starter.priceRobux, 59, "starter pack sweet spot")
		end,
	},
	{
		name = "FP4 rows 191/192/194: preview camera fits whole rocket, 3 studio lights, 2-col grid 4+ at a glance",
		run = function()
			local spec = CosmeticShop.previewCamera()
			local fill = spec.heightStuds / spec.visibleHeightStuds
			assertNear(fill, spec.fillFraction, 0.001, "camera distance solves the fill fraction")
			assertTrue(spec.fillFraction <= 0.8, "breathing room (not zoomed/cropped)")
			assertTrue(spec.distance > 15, "camera pulled back past the old 9.6-stud crop distance")
			assertEq(#CosmeticShop.PREVIEW_STUDIO_LIGHTS, 3, "row 192: 3-point studio rig")
			assertEq(CosmeticShop.GRID_COLUMNS, 2, "row 194: 2-column grid")
			assertTrue(
				CosmeticShop.gridVisibleCount(340) >= 4,
				"row 194: 4+ cosmetics at a glance in a phone drawer"
			)
			assertEq(CosmeticShop.gridRows(4), 2, "grid rows for 4 items")
			assertEq(CosmeticShop.gridContentHeightPx(4), 272, "grid height never clips")
		end,
	},
	{
		name = "FP4 row 193: trail loop, 1.5s shatter loop, and audio PLAY SOUND preview specs",
		run = function()
			local trail = CosmeticShop.previewAnimation("trail", "plasma")
			assertEq(trail.kind, "trail_loop", "trail preview banks a loop")
			assertTrue(trail.trailRadiusStuds > 0, "trail loop radius")
			assertTrue(trail.trailBankDegrees > 10, "trail loop banks")
			local shatter = CosmeticShop.previewAnimation("shatter_fx", "comic_boom")
			assertEq(shatter.kind, "shatter_loop", "shatter preview loops")
			assertEq(shatter.loopSeconds, 1.5, "row 193: 1.5s shatter demo")
			assertEq(shatter.shatterWord, "BOOM!", "comic burst word")
			assertEq(shatter.playSoundButton, true, "shatter demo has sound")
			local audio = CosmeticShop.previewAnimation("audio_fx", "airhorn")
			assertEq(audio.playSoundButton, true, "row 193: audio preview gets PLAY SOUND")
			local rainbow = CosmeticShop.trailVisual("rainbow_prism")
			assertTrue(
				rainbow ~= nil and #rainbow.colorsRgb >= 5,
				"rainbow prism ribbon sweeps the spectrum"
			)
			local jet = CosmeticShop.audioVisual("jet_afterburner")
			assertEq(jet.soundKey, "hornJet", "jet pack sound key")
			assertTrue(jet.pitch > 0 and jet.volume > 0, "jet pack shaped pitch/volume")
		end,
	},
	{
		name = "FP4 rows 195/214: every skin preserves all 4 tracks fittings; materials genuinely differ",
		run = function()
			local materials: { [string]: boolean } = {}
			for _, item in CosmeticShop.cosmeticsInSlot("skin") do
				local cid = item.cosmeticId or ""
				assertTrue(CosmeticShop.skinPreservesFittings(cid), "skin keeps fittings: " .. cid)
				local vis = CosmeticShop.skinVisual(cid)
				assertTrue(vis ~= nil, "skin visual def: " .. cid)
				materials[(vis :: any).material] = true
				for _, fitting in
					{ "engine_boosters", "hull_armor", "warhead_fins", "guidance_stabilizers" }
				do
					local found = false
					for _, f in (vis :: any).fittings do
						if f == fitting then
							found = true
						end
					end
					assertTrue(found, cid .. " preserves " .. fitting)
				end
			end
			local distinct = 0
			for _ in materials do
				distinct += 1
			end
			assertTrue(distinct >= 3, "row 195: real material contrast across skins")
			local rv = readSrc("src/client/RocketVisuals.lua")
			contains(rv, "CosmeticShop.skinVisual", "RocketVisuals resolves skins via CosmeticShop")
			for _, partName in { "HullArmorPlate_", "SideBooster", "PayloadFin_", "WingL" } do
				contains(rv, partName, "shared chassis keeps fitting: " .. partName)
			end
		end,
	},
	{
		name = "FP4 row 200: OWNED/EQUIPPED filters and instant EQUIP (owned only)",
		run = function()
			local profile = ProfileCore.defaultData()
			profile.OwnedSkins.chrome = true
			profile.EquippedSkin = "chrome"
			local skins = CosmeticShop.cosmeticsInSlot("skin")
			local ownedOnly = CosmeticShop.filterCosmetics(skins, profile, "owned")
			assertEq(#ownedOnly, 1, "owned filter isolates the owned skin")
			local equippedOnly = CosmeticShop.filterCosmetics(skins, profile, "equipped")
			assertEq(#equippedOnly, 1, "equipped filter isolates the equipped skin")
			assertEq(
				#CosmeticShop.filterCosmetics(skins, profile, "all"),
				#skins,
				"all filter keeps everything"
			)

			local core = GameCore.create()
			GameCore.addPlayer(core, 9101, "Shopper", profile)
			local ok, reason = GameCore.handleEquipCosmetic(core, 9101, "skin", "gold", 1000)
			assertTrue(not ok and reason == "not_owned", "unowned equip rejected")
			ok, reason = GameCore.handleEquipCosmetic(core, 9101, "skin", "chrome", 1001)
			assertTrue(ok, "owned equip is instant: " .. tostring(reason))
			assertEq(profile.EquippedSkin, "chrome", "equip lands on the profile")
		end,
	},
	{
		name = "FP4 rows 201/202: LAUNCH/ROCKET/DEMOLISH codes pay once; redeem feedback wired",
		run = function()
			for code, want in { LAUNCH = 100, ROCKET = 150, DEMOLISH = 250 } do
				assertTrue(balance.REDEEM_CODES[code] ~= nil, "starter code exists: " .. code)
				local profile = ProfileCore.defaultData()
				local ok, _, rubble = MetaSystem.tryRedeemCode(profile, code)
				assertTrue(ok, "code redeems: " .. code)
				assertEq(rubble, want, "code pays its bundle: " .. code)
				assertEq(profile.Rubble, want, "code credits Rubble: " .. code)
				local ok2, reason2, rubble2 = MetaSystem.tryRedeemCode(profile, code)
				assertTrue(not ok2 and rubble2 == 0, "replay pays zero: " .. code)
				assertEq(reason2, "already_redeemed", "replay reason: " .. code)
			end
			local hub = readSrc("src/client/ui/HubSurface.lua")
			contains(hub, "REDEEM CODE", "row 201: prominent redeem heading")
			contains(hub, "7-DAY DAILY LOGIN STREAK", "row 201: daily streak calendar card")
			local hud = readSrc("src/client/HudController.lua")
			contains(hud, "Code Redeemed:", "row 201: instant redeem feedback copy")
		end,
	},
	{
		name = "FP4 row 203: free milestone cosmetics (1,000m Pilot skin, 100-cores FX, Condemn skin)",
		run = function()
			local byMilestone: { [string]: boolean } = {}
			for _, mc in CosmeticShop.milestoneCosmetics() do
				byMilestone[mc.milestoneId] = true
			end
			assertTrue(byMilestone.dist_1000 == true, "pilot skin hangs off the 1,000m rung")

			local profile = ProfileCore.defaultData()
			profile.BestDistance = 1000
			profile.LifetimeCoresDestroyed = 100
			profile.CondemnLevel = 1
			local unlocks = MetaSystem.evaluateMilestones(profile)
			local seen: { [string]: boolean } = {}
			for _, u in unlocks do
				seen[u.id] = true
			end
			assertTrue(seen.dist_1000 == true, "1,000m milestone unlocked")
			assertTrue(profile.OwnedSkins.milestone_pilot == true, "1,000m Pilot Skin granted free")
			assertTrue(seen.cores_100 == true, "100-cores milestone unlocked")
			assertTrue(
				profile.OwnedShatterFX.starburst_gold == true,
				"100 Cores Shatter FX granted free"
			)
			assertTrue(seen.first_condemn == true, "first-condemn milestone unlocked")
			assertTrue(
				profile.OwnedSkins.condemn_crimson == true,
				"Condemn Lv1 cosmetic granted free"
			)
			local before = profile.Rubble
			local again = MetaSystem.evaluateMilestones(profile)
			assertEq(#again, 0, "milestones never pay twice")
			assertEq(profile.Rubble, before, "re-evaluate pays zero")
		end,
	},
	{
		name = "FP4 rows 204/205/206: contract progress advances for real, reroll budget, streak crate",
		run = function()
			assertNear(
				CosmeticShop.contractProgressFraction(1, 2),
				0.5,
				0.0001,
				"progress fraction"
			)
			assertEq(CosmeticShop.contractProgressText(1, 2), "1 / 2", "progress text")
			assertNear(CosmeticShop.contractStreakFraction(3), 1, 0.0001, "streak full at 3")
			assertEq(CosmeticShop.contractStreakBonus(1), 150, "streak bonus at scale 1")

			local profile = ProfileCore.defaultData()
			profile.ActiveContracts = {
				{
					id = "tanker_drops_2",
					metric = "tankers_destroyed",
					target = 2,
					progress = 0,
					rewardRubble = 95,
					title = "Destroy 2 Fuel Tankers",
				},
				{
					id = "smash_cores_2",
					metric = "cores_destroyed",
					target = 2,
					progress = 0,
					rewardRubble = 120,
					title = "Destroy 2 High-Value Cores",
				},
				{
					id = "detonate_explosives_2",
					metric = "explosives_detonated",
					target = 2,
					progress = 0,
					rewardRubble = 85,
					title = "Detonate 2 Propane Depots",
				},
			}
			local summary =
				makeSummary({ tankersDestroyed = 2, coresDestroyed = 2, explosivesDetonated = 2 })
			local completions = MetaSystem.applyRunToContracts(profile, summary)
			assertEq(
				#completions,
				3,
				"row 204: tanker/core/propane contracts all complete from run counters"
			)
			assertEq(
				profile.Rubble,
				95 + 120 + 85 + 150,
				"ledger pays stored rewards + the row-206 streak crate"
			)
			assertEq(#profile.ActiveContracts, 3, "fresh contracts rolled in")

			-- Row 205: the pooled daily reroll budget the buttons display.
			assertEq(
				CosmeticShop.rerollRemaining(profile, "2026-12-09"),
				3,
				"fresh day reroll budget"
			)
			profile.ContractRerollDate = "2026-12-09"
			profile.ContractRerollsUsed = 3
			assertEq(
				CosmeticShop.rerollRemaining(profile, "2026-12-09"),
				0,
				"spent budget reads zero"
			)
			local okR, reasonR = MetaSystem.rerollContract(profile, 1, "2026-12-09")
			assertTrue(
				not okR and reasonR == "daily_reroll_limit",
				"server enforces the daily reroll cap"
			)
			assertEq(
				MetaSystem.contractStreakBonusForDisplay(ProfileCore.defaultData()),
				150,
				"row 206: fresh-profile streak crate amount"
			)
		end,
	},
	{
		name = "FP4 rows 207/208: CotD seed label, dedicated CotD modal + Condemn modal wiring",
		run = function()
			assertEq(
				CosmeticShop.cotdSeedLabel("2026-12-09", 123456),
				"SEED 2026-12-09 #123456",
				"row 207: seed name format"
			)
			local hub = readSrc("src/client/ui/HubSurface.lua")
			contains(hub, "cotd", "row 207: dedicated cotd drawer exists")
			contains(hub, "cotdSeedLabel", "row 207: seed shown in the modal")
			contains(hub, "cotdTop10", "row 207: top-10 list rendered")
			contains(hub, "FLY DAILY COURSE (MAXED LOANER)", "row 207: big fly button")
			contains(hub, "CONDEMN NOW (+25% FOREVER)", "row 208: unmistakable condemn confirm")
			contains(hub, "CancelCondemnButton", "row 208: cancel button")
			contains(hub, '"CANCEL"', "row 208: cancel wording")
			contains(hub, "CondemnAuraPreview", "row 208: aura viewport")
			contains(hub, "BEFORE:", "row 208: before/after table")
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "cotdTop10", "row 207: server sends the top-10 snapshot")
			contains(gs, "cotdGlobalTop10", "row 207: global ordered-store top-10 reader")
		end,
	},
	{
		name = "FP4 row 209: badges track First Flight, 1,000m, 5,000m, 5x Chain, Condemn, Race Champion",
		run = function()
			assertEq(#CosmeticShop.BADGES, 6, "six tracked badges")
			local profile = ProfileCore.defaultData()
			local fresh = CosmeticShop.badgeProgress(profile)
			for _, b in fresh do
				assertEq(b.unlocked, false, "fresh profile locks: " .. b.id)
				assertEq(b.fraction, 0, "fresh fraction zero: " .. b.id)
			end
			profile.LifetimeRuns = 1
			profile.BestDistance = 5000
			profile.LifetimeBestChainMultiplier = 5
			profile.CondemnLevel = 1
			profile.RacesWon = 1
			local byId: { [string]: any } = {}
			for _, b in CosmeticShop.badgeProgress(profile) do
				byId[b.id] = b
			end
			for _, id in
				{
					"first_flight",
					"dist_1000_club",
					"dist_5000_legend",
					"chain_5x_master",
					"first_condemn",
					"race_champion",
				}
			do
				assertTrue(byId[id] ~= nil and byId[id].unlocked == true, "badge unlocked: " .. id)
			end
			profile.BestDistance = 2500
			local mid = CosmeticShop.badgeProgress(profile)
			-- first_flight stays unlocked; distance badges re-derive live.
			local distBadge = nil
			for _, b in mid do
				if b.id == "dist_5000_legend" then
					distBadge = b
				end
			end
			assertTrue(distBadge ~= nil and distBadge.fraction == 0.5, "mid progress fraction")
		end,
	},
	{
		name = "FP4 rows 210/213: one FEATURED cosmetic rotates weekly; NEW! flags Live-Ops items",
		run = function()
			local first = CosmeticShop.featuredLimitedItemId("2026-W01")
			assertEq(
				CosmeticShop.featuredLimitedItemId("2026-W01"),
				first,
				"deterministic per week"
			)
			assertTrue(first ~= "", "a featured pick exists")
			local distinct: { [string]: boolean } = {}
			for week = 1, 12 do
				distinct[CosmeticShop.featuredLimitedItemId(string.format("2026-W%02d", week))] =
					true
			end
			local n = 0
			for _ in distinct do
				n += 1
			end
			assertTrue(n >= 2, "the featured pick actually rotates week to week")
			assertTrue(
				CosmeticShop.isNewLiveOpsItem("cos_trail_rainbow"),
				"row 213: rainbow is a Live-Ops NEW item"
			)
			assertTrue(
				CosmeticShop.isNewLiveOpsItem("cos_skin_magma"),
				"row 213: magma is a Live-Ops NEW item"
			)
			assertEq(
				CosmeticShop.isNewLiveOpsItem("cos_skin_hazard"),
				false,
				"launch items are not NEW"
			)
		end,
	},
	{
		name = "FP4 row 211: try-before-you-buy trial (featured only, once/day, consumed at settle)",
		run = function()
			local goldItem = balance.MONETIZATION.cos_skin_gold
			local profile = ProfileCore.defaultData()
			profile.OwnedSkins.chrome = true
			profile.EquippedSkin = "chrome"
			local notFeatured, reasonNF =
				CosmeticShop.claimTrial(profile, goldItem, "2026-12-09", {})
			assertTrue(
				not notFeatured and reasonNF == "not_featured_today",
				"non-featured trial refused"
			)
			assertEq(profile.EquippedSkin, "chrome", "refused trial never equips")
			local okClaim =
				CosmeticShop.claimTrial(profile, goldItem, "2026-12-09", { "cos_skin_gold" })
			assertTrue(okClaim, "featured trial claims")
			assertEq(profile.EquippedSkin, "gold", "trial equips the featured skin")
			assertTrue(profile.OwnedSkins.gold ~= true, "trial never grants ownership")
			local ok2, reason2 =
				CosmeticShop.claimTrial(profile, goldItem, "2026-12-09", { "cos_skin_gold" })
			assertTrue(not ok2 and reason2 == "trial_already_used_today", "one trial per UTC day")
			assertTrue(CosmeticShop.consumeTrialAfterRun(profile), "settle consumes the trial")
			assertEq(profile.EquippedSkin, "chrome", "pre-trial equip restored at settle")
			assertEq(
				CosmeticShop.consumeTrialAfterRun(profile),
				false,
				"trial consumes exactly once"
			)

			-- Full GameCore flow: claim -> start run (trial equip rides along)
			-- -> settle (trial consumed, previous equip back).
			local core = GameCore.create()
			local prof2 = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9201, "TrialKid", prof2)
			local featuredToday = Monetization.getFeaturedPedestalItems("2026-12-09")
			assertTrue(#featuredToday > 0, "featured pedestals exist")
			local feat = featuredToday[1]
			local okBadType =
				GameCore.handleStartCosmeticTrial(core, 9201, "nope", 1000, "2026-12-09")
			assertTrue(not okBadType, "wrong-type trial payload rejected")
			local okT, reasonT, resT = GameCore.handleStartCosmeticTrial(
				core,
				9201,
				{ itemId = feat.id },
				1001,
				"2026-12-09"
			)
			assertTrue(okT, "GameCore trial claim: " .. tostring(reasonT))
			assertEq(resT.cosmeticId, feat.cosmeticId, "trial claims the featured cosmetic")
			local equipKey = CosmeticShop.equipKeyForSlot(feat.cosmeticSlot or "")
			assertTrue(
				equipKey ~= nil and prof2[equipKey] == feat.cosmeticId,
				"trial equip live on profile"
			)
			local okRun, _, runRes = GameCore.handleStartRun(core, 9201, {}, 1003, "2026-12-09")
			assertTrue(okRun, "run starts with the trial equipped")
			if (feat.cosmeticSlot or "") == "skin" then
				assertEq(runRes.equippedSkin, feat.cosmeticId, "run start carries the trial skin")
			end
			local sess = core.sessions[9201]
			assertTrue(sess ~= nil and sess.activeRun ~= nil, "active run exists")
			RunCore.endRun(sess.activeRun :: any, "fuel")
			local okSettle, _, settleRes =
				GameCore.handleSettleRun(core, 9201, { runId = sess.runNonce }, 1005, "2026-12-09")
			assertTrue(okSettle, "trial run settles")
			assertEq(settleRes.cosmeticTrialConsumed, true, "settle reports trial consumed")
			assertTrue(prof2[equipKey] ~= feat.cosmeticId, "trial equip restored after the run")
		end,
	},
	{
		name = "FP4 row 215: GIFT COSMETIC ships in the preview for giftable cosmetics only",
		run = function()
			assertTrue(
				CosmeticShop.isGiftable(balance.MONETIZATION.cos_skin_gold),
				"skins giftable"
			)
			assertTrue(
				CosmeticShop.isGiftable(balance.MONETIZATION.cos_trail_rainbow),
				"trails giftable"
			)
			assertEq(
				CosmeticShop.isGiftable(balance.MONETIZATION.pass_2x_rubble),
				false,
				"passes are not cosmetics"
			)
			local hub = readSrc("src/client/ui/HubSurface.lua")
			contains(hub, "GIFT COSMETIC", "row 215: gift button label in preview")
			contains(hub, "PreviewAction_", "row 215: gift action wired")
			contains(
				hub,
				"pendingGiftItemId = previewItemId",
				"row 215: gift opens the friend picker with the item"
			)
		end,
	},
	{
		name = "FP4 rows 191-194: HubSurface wiring (spinning targets, drag spin, grid, studio lights)",
		run = function()
			local hub = readSrc("src/client/ui/HubSurface.lua")
			contains(hub, "previewTargets", "row 191: animated thumbnail targets registered")
			contains(hub, "CosmeticShop.previewCamera()", "row 192: solved preview camera in use")
			contains(hub, "PREVIEW_STUDIO_LIGHTS", "row 192: studio lights in every preview")
			contains(hub, "previewDragTarget", "row 192: drag-to-spin wiring")
			contains(hub, "CosmeticGrid", "row 194: 2-column grid frame")
			contains(hub, "trail_loop", "row 193: banking trail previews")
			contains(hub, "shatter_loop", "row 193: looping shatter previews")
			contains(hub, "PLAY SOUND", "row 193: audio play button")
			contains(hub, "TRY FREE 1 RUN", "row 211: trial button in preview")
			local audio = readSrc("src/client/AudioController.lua")
			contains(audio, "playCosmeticPreview", "row 198: horn preview playback")
			local gs = readSrc("src/server/GameServer.lua")
			contains(gs, "start_cosmetic_trial", "row 211: trial meta-action routed")
		end,
	},
}
