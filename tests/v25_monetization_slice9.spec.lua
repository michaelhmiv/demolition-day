--!nonstrict
--[[
	FP5 Slice 9 spec (items 201-225): Starter timing + 3X VALUE breakdown,
	2x This Run 5-run trigger + live doubling preview, near-miss refuel
	copy, post-Continue bubble + sweep, launch-week anchor, 30-min boost,
	Frenzy thank-you, dynamic pack ladder + ribbons, loadout synergy copy,
	PASSES OWNED badge rules, live pass apply, receipt ring + decision,
	Robux funnel logging, creator-code slot, flight-interrupt guard,
	VIP daily indicator, frenzy extension, condemn bundle, free core
	modes, live-price display, restored toast, and wiring source checks.
]]
local fs = require("@lune/fs")
local balance = require("../src/shared/balance")
local CurrencyFormat = require("../src/shared/CurrencyFormat")
local GameCore = require("../src/shared/GameCore")
local MetaSystem = require("../src/shared/MetaSystem")
local Monetization = require("../src/shared/Monetization")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RunCore = require("../src/shared/RunCore")
local Telemetry = require("../src/shared/Telemetry")
local TrackSystem = require("../src/shared/TrackSystem")
local CosmeticShop = require("../src/shared/CosmeticShop")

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
local function S(p)
	return fs.readFile(p)
end
local function makeSummary(finalRubble, distance)
	return {
		runId = 1,
		seed = 55,
		endReason = "fuel",
		distance = distance,
		elapsed = 60,
		damageDealt = 1000,
		bankedScorePickups = 0,
		maxChainMultiplier = 2,
		partsBroken = 10,
		glassBroken = 5,
		woodBroken = 3,
		stoneBroken = 1,
		steelBroken = 0,
		coresDestroyed = 1,
		explosivesDetonated = 0,
		tankersDestroyed = 0,
		depotsDestroyed = 0,
		updraftsUsed = 0,
		pickupsCollected = 2,
		tankerDropsCollected = 0,
		bestSingleStructurePayout = 100,
		baseRubble = finalRubble,
		finalRubble = finalRubble,
		usedEmergencyRefuel = false,
		nonQualifying = false,
		isCotD = false,
		isFirstRun = false,
	}
end

return {
	{
		name = "FP5 201/202: starter popup once after Run 3 + 3X VALUE breakdown",
		run = function()
			T(CurrencyFormat.shouldTriggerStarterPackPopup(3, false), "popup at Run 3")
			T(not CurrencyFormat.shouldTriggerStarterPackPopup(2, false), "no popup Run 2")
			T(not CurrencyFormat.shouldTriggerStarterPackPopup(0, false), "no popup at spawn")
			T(not CurrencyFormat.shouldTriggerStarterPackPopup(4, false), "popup once only")
			T(not CurrencyFormat.shouldTriggerStarterPackPopup(3, true), "no popup when claimed")
			E(CurrencyFormat.STARTER_VALUE_HEADER, "3X VALUE!", "value header")
			local items = CurrencyFormat.starterPackValueItems(250)
			E(#items, 4, "four value items")
			E(items[1].label, "Hazard Stripe Skin", "item1 skin")
			E(items[2].label, "Flame Trail", "item2 trail")
			E(items[3].label, "30m 2x Rubble", "item3 boost")
			E(items[4].label, "Scaled Rubble Bundle", "item4 bundle")
			E(items[4].detail, "+250 RBL", "item4 amount")
			-- Server settle at LifetimeRuns 2 -> 3 raises the popup flag.
			local profile = ProfileCore.defaultData()
			profile.LifetimeRuns = 2
			profile.RecentRunPayouts = { 100, 100 }
			profile.BestDistance = 900
			local result = MetaSystem.applyRunSummary(profile, makeSummary(120, 100), "2026-12-09")
			T(result.starterPackPopup == true, "settle Run 3 flags popup")
			E(profile.LifetimeRuns, 3, "runs incremented to 3")
		end,
	},
	{
		name = "FP5 203: 2x triggers on PB or 1.5x 5-run average + doubling preview",
		run = function()
			local recent = { 100, 100, 100, 100, 100 }
			E(CurrencyFormat.recentRunAverage5(recent), 100, "avg5")
			E(
				CurrencyFormat.recentRunAverage5({ 1, 100, 100, 100, 100, 10000 }),
				2080,
				"avg5 last five"
			)
			T(CurrencyFormat.shouldOffer2xThisRun(true, 5, 500, recent), "new PB qualifies")
			T(not CurrencyFormat.shouldOffer2xThisRun(true, 1, 500, {}), "Run 1 PB alone no")
			T(CurrencyFormat.shouldOffer2xThisRun(false, 9, 150, recent), "1.5x avg qualifies")
			T(not CurrencyFormat.shouldOffer2xThisRun(false, 9, 149, recent), "below 1.5x no")
			T(not CurrencyFormat.shouldOffer2xThisRun(false, 9, 99, recent), "below floor no")
			local preview = CurrencyFormat.doubleThisRunPreview(1278)
			E(preview.fromText, "+1,278 RBL", "preview from")
			E(preview.toText, "+2,556 RBL", "preview to")
			E(preview.animationText, "+1,278 RBL \u{2192} +2,556 RBL!", "preview animation")
			-- MetaSystem settle path: 200 vs avg 100 offers, 149 does not.
			local p1 = ProfileCore.defaultData()
			p1.RecentRunPayouts = { 100, 100, 100, 100, 100 }
			p1.BestDistance = 900
			local r1 = MetaSystem.applyRunSummary(p1, makeSummary(200, 100), "2026-12-09")
			T(r1.offer2xThisRun == true, "settle 200 offers 2x")
			local p2 = ProfileCore.defaultData()
			p2.RecentRunPayouts = { 100, 100, 100, 100, 100 }
			p2.BestDistance = 900
			local r2 = MetaSystem.applyRunSummary(p2, makeSummary(149, 100), "2026-12-09")
			T(r2.offer2xThisRun ~= true, "settle 149 does not offer")
		end,
	},
	{
		name = "FP5 204: near-miss refuel copy within 300m of PB or milestone",
		run = function()
			E(
				CurrencyFormat.nearMissRefuelLine(1820, 9000, 300),
				"Only 180m from 2,000m Milestone! Continue?",
				"milestone near miss"
			)
			E(
				CurrencyFormat.nearMissRefuelLine(4750, 4900, 300),
				"Only 150m from your Personal Best! Continue?",
				"PB near miss"
			)
			E(CurrencyFormat.nearMissRefuelLine(1000, 9000, 300), nil, "far from goals nil")
			E(CurrencyFormat.nearMissRefuelLine(5000, 5000, 300), nil, "at goal nil")
		end,
	},
	{
		name = "FP5 205: 1.5s bubble + 60-stud sweep on Emergency Refuel",
		run = function()
			E(balance.EMERGENCY_REFUEL.INVULNERABILITY_SECONDS, 1.5, "bubble seconds")
			E(balance.EMERGENCY_REFUEL.SWEEP_FORWARD_STUDS, 60, "sweep studs")
			local run = RunCore.createRun(9, 777, TrackSystem.defaultLevels(), false, false)
			local runtime = run.runtimes[1]
			T(runtime ~= nil, "runtime 1 exists")
			local function fakePart(partId, pos)
				return {
					spec = {
						id = partId,
						kind = "wall",
						materialId = "glass",
						maxHealth = 5,
						baseDamageValue = 20,
						isLoadBearing = false,
						isWeakPoint = false,
						isCore = false,
						supportedBy = {},
						position = pos,
						size = { 4, 4, 4 },
						debrisLifetime = 2,
						unanchorBatch = 0,
					},
					health = 5,
					crackState = 0,
					broken = false,
				}
			end
			runtime.parts["fake_ahead"] = fakePart("fake_ahead", { 0, 22, -30 })
			table.insert(runtime.partOrder, "fake_ahead")
			runtime.parts["fake_far"] = fakePart("fake_far", { 0, 22, -90 })
			table.insert(runtime.partOrder, "fake_far")
			RunCore.endRun(run, "fuel")
			local ok = RunCore.tryEmergencyRefuel(run)
			T(ok, "refuel ok")
			T(runtime.parts["fake_ahead"].broken == true, "ahead part swept")
			T(runtime.parts["fake_far"].broken == false, "far part kept (beyond 60 studs)")
			T(#run.lastRefuelSweep >= 1, "sweep recorded")
			T(RunCore.isInvulnerable(run), "bubble up")
			E(run.postRefuelInvulnerableUntil, run.elapsed + 1.5, "bubble window")
			local blocked = RunCore.reportImpact(run, 1, "fake_far", nil, { 0, 0, 1 })
			E(blocked, nil, "impact absorbed by bubble")
			run.elapsed += 2
			T(not RunCore.isInvulnerable(run), "bubble expired")
			local landed = RunCore.reportImpact(run, 1, "fake_far", nil, { 0, 0, 1 })
			T(landed ~= nil, "impact lands after bubble")
		end,
	},
	{
		name = "FP5 206/209/210: launch-week anchor, pack ladder, ribbons, scaled display",
		run = function()
			E(
				CurrencyFormat.launchWeekSaleText(249, 149),
				"LAUNCH WEEK SALE: ~~◆ 249~~ ◆ 149",
				"launch sale text"
			)
			E(balance.MONETIZATION.pass_2x_rubble.priceRobux, 249, "pass regular price")
			E(balance.MONETIZATION.pass_2x_rubble.launchWeekPriceRobux, 149, "pass sale price")
			local ladder = {
				{ id = "rubble_pack_small", mult = 10, price = 19 },
				{ id = "rubble_pack_medium", mult = 30, price = 49 },
				{ id = "rubble_pack_large", mult = 85, price = 119 },
				{ id = "rubble_pack_mega", mult = 250, price = 299 },
			}
			for _, row in ladder do
				local def = balance.MONETIZATION[row.id]
				T(def ~= nil, "pack exists " .. row.id)
				E(def.scaleRunMultiple, row.mult, "mult " .. row.id)
				E(def.priceRobux, row.price, "price " .. row.id)
			end
			local profile = ProfileCore.defaultData()
			profile.RecentRunPayouts = { 100, 100, 100 }
			E(
				MetaSystem.computeScaledRubblePack(profile, "rubble_pack_medium"),
				3000,
				"medium scaled"
			)
			E(
				MetaSystem.computeScaledRubblePack(profile, "rubble_pack_large"),
				8500,
				"large scaled"
			)
			E(MetaSystem.computeScaledRubblePack(profile, "rubble_pack_mega"), 25000, "mega scaled")
			local ribbon30 = CurrencyFormat.rubblePackRibbon(30)
			T(
				ribbon30 ~= nil and ribbon30.text == "MOST POPULAR" and ribbon30.kind == "cyan",
				"medium ribbon"
			)
			local ribbon85 = CurrencyFormat.rubblePackRibbon(85)
			T(
				ribbon85 ~= nil and ribbon85.text == "BEST VALUE" and ribbon85.kind == "gold",
				"large ribbon"
			)
			local ribbon250 = CurrencyFormat.rubblePackRibbon(250)
			T(ribbon250 ~= nil and ribbon250.kind == "gold", "mega ribbon")
			E(CurrencyFormat.rubblePackRibbon(10), nil, "small no ribbon")
		end,
	},
	{
		name = "FP5 207/221: 30-min boost stacks + first-condemn bundle once",
		run = function()
			E(balance.MONETIZATION.prod_2x_30min_boost.priceRobux, 39, "boost price")
			E(balance.BOOST_2X_30MIN.DURATION_SECONDS, 1800, "boost duration")
			local profile = ProfileCore.defaultData()
			local first = Monetization.processReceipt({
				receiptId = "spec_boost_1",
				itemId = "prod_2x_30min_boost",
				now = 500,
				profile = profile,
			})
			T(first.granted, "boost granted")
			E(profile.Temp2xBoostExpiresAt, 2300, "boost expiry")
			T(Monetization.hasActive2xRubble(profile, 1000), "boost active")
			Monetization.processReceipt({
				receiptId = "spec_boost_2",
				itemId = "prod_2x_30min_boost",
				now = 600,
				profile = profile,
			})
			E(profile.Temp2xBoostExpiresAt, 4100, "boost stacks")
			E(balance.MONETIZATION.prod_first_condemn_bundle.priceRobux, 79, "bundle price")
			local bundleProf = ProfileCore.defaultData()
			local early = Monetization.processReceipt({
				receiptId = "spec_bundle_early",
				itemId = "prod_first_condemn_bundle",
				now = 700,
				profile = bundleProf,
			})
			T(not early.granted, "bundle blocked pre-condemn")
			E(early.reason, "condemn_level_too_low", "bundle gate reason")
			bundleProf.CondemnLevel = 1
			T(CurrencyFormat.firstCondemnBundleOffer(1, false), "bundle offered at Lv1")
			T(not CurrencyFormat.firstCondemnBundleOffer(1, true), "bundle hidden once claimed")
			local granted = Monetization.processReceipt({
				receiptId = "spec_bundle_1",
				itemId = "prod_first_condemn_bundle",
				now = 700,
				profile = bundleProf,
			})
			T(granted.granted, "bundle granted")
			T(CosmeticShop.isOwned(bundleProf, "trail", "prestige_condemn"), "prestige trail owned")
			local again = Monetization.processReceipt({
				receiptId = "spec_bundle_2",
				itemId = "prod_first_condemn_bundle",
				now = 701,
				profile = bundleProf,
			})
			T(not again.granted, "bundle second buy blocked")
		end,
	},
	{
		name = "FP5 208/211/212/213: frenzy thank, loadout synergy, owned badge rule, live pass",
		run = function()
			E(balance.SERVER_FRENZY.THANK_RUBBLE, 10, "thank rubble")
			E(CurrencyFormat.frenzyThankLabel("Buyer"), "THANK @Buyer!", "thank label")
			E(CurrencyFormat.frenzyThankLabel("@Buyer"), "THANK @Buyer!", "thank label strips at")
			local bullets = balance.MONETIZATION.pass_extra_loadouts.benefitBullets
			T(bullets ~= nil, "extra loadout bullets exist")
			local foundSynergy = false
			for _, bullet in bullets do
				if bullet == "Save Ram, Speed, Ricochet & Endurance builds for 1-tap swapping!" then
					foundSynergy = true
				end
			end
			T(foundSynergy, "specialization synergy bullet verbatim")
			local core = GameCore.create()
			local buyer = ProfileCore.defaultData()
			local thanker = ProfileCore.defaultData()
			GameCore.addPlayer(core, 9601, "Buyer", buyer)
			GameCore.addPlayer(core, 9602, "Thanker", thanker)
			local applied = GameCore.applyOwnedGamePass(core, 9601, "pass_2x_rubble")
			T(applied, "pass applies live")
			T(buyer.Owns2xRubble == true, "owned flag set")
			T(not GameCore.applyOwnedGamePass(core, 9601, "pass_2x_rubble"), "second apply no-op")
			T(
				not GameCore.applyOwnedGamePass(core, 9601, "prod_server_frenzy"),
				"dev product not a pass"
			)
			GameCore.handleProcessReceipt(core, 9601, "spec_frenzy_1", "prod_server_frenzy", 1000)
			local before = buyer.Rubble
			local okThank, _reason, res = GameCore.handleThankFrenzyBuyer(core, 9602, 1200)
			T(okThank and res ~= nil and res.rubbleGranted == 10, "thank pays 10")
			E(buyer.Rubble, before + 10, "buyer balance +10")
			T(not GameCore.handleThankFrenzyBuyer(core, 9602, 1201), "repeat thank blocked")
			T(not GameCore.handleThankFrenzyBuyer(core, 9601, 1202), "self thank blocked")
			E(CurrencyFormat.frenzyThankLabel(""), "THANK @Player!", "thank fallback name")
		end,
	},
	{
		name = "FP5 214/225: receipt ring caps at 64 + decision gating",
		run = function()
			E(Monetization.receiptRingCapacity(), 64, "ring capacity")
			local profile = ProfileCore.defaultData()
			for idx = 0, 69 do
				Monetization.rememberReceipt(profile, "spec_ring_" .. tostring(idx))
			end
			local ring = profile.ProcessedReceiptIds
			E(#ring, 64, "ring capped")
			T(not Monetization.receiptSeen(profile, "spec_ring_0"), "oldest evicted")
			T(Monetization.receiptSeen(profile, "spec_ring_69"), "newest kept")
			T(profile.ProcessedReceipts["spec_ring_69"] == true, "legacy dict rebuilt")
			T(profile.ProcessedReceipts["spec_ring_0"] == nil, "legacy dict pruned")
			local grantedProfile = ProfileCore.defaultData()
			local out = Monetization.processReceipt({
				receiptId = "spec_decide_1",
				itemId = "rubble_pack_small",
				now = 100,
				profile = grantedProfile,
			})
			T(out.granted, "pack granted")
			E(
				Monetization.decidePurchase(out, grantedProfile, "spec_decide_1"),
				"PurchaseGranted",
				"decision granted"
			)
			local transient = Monetization.processReceipt({
				receiptId = "spec_decide_bad",
				itemId = "prod_emergency_refuel",
				now = 101,
				profile = grantedProfile,
			})
			E(
				Monetization.decidePurchase(transient, grantedProfile, "spec_decide_bad"),
				"NotProcessedYet",
				"decision transient"
			)
			-- Profile repair round-trips the ring through a save-shaped copy.
			local repaired = ProfileCore.repair(ProfileCore.defaultData())
			repaired.ProcessedReceiptIds = profile.ProcessedReceiptIds
			repaired = ProfileCore.repair(repaired)
			E(#repaired.ProcessedReceiptIds, 64, "repair keeps capped ring")
		end,
	},
	{
		name = "FP5 215/216/217: funnel logging, creator slot, flight guard",
		run = function()
			T(Telemetry.isValidFunnelStep("PromptShown"), "shown valid")
			T(Telemetry.isValidFunnelStep("PromptClicked"), "clicked valid")
			T(Telemetry.isValidFunnelStep("PurchaseCompleted"), "completed valid")
			T(Telemetry.isValidFunnelStep("PurchaseCanceled"), "canceled valid")
			T(not Telemetry.isValidFunnelStep("Bogus"), "bogus invalid")
			Telemetry.clearBufferedEvents()
			Telemetry.logRobuxFunnel(nil, "PromptShown", "prod_2x_this_run")
			Telemetry.logRobuxFunnel(nil, "Bogus", "prod_2x_this_run")
			local events = Telemetry.bufferedEvents()
			E(#events, 1, "only valid funnel step buffered")
			E(events[1].eventName, "EconomyEvent", "funnel rides EconomyEvent")
			E(events[1].customFields.action, "robux_funnel", "funnel action")
			E(events[1].customFields.step, "PromptShown", "funnel step field")
			E(events[1].customFields.itemId, "prod_2x_this_run", "funnel item field")
			-- Creator slot: inactive partner answers honestly.
			local profile = ProfileCore.defaultData()
			local okCreator, reasonCreator = MetaSystem.tryRedeemCode(profile, "CREATOR")
			T(not okCreator, "creator inactive not granted")
			E(reasonCreator, "creator_partner_coming_soon", "creator coming soon")
			balance.CREATOR_CODE.activeCreator = "PartnerDev"
			local okGranted, _r, rubbleGranted = MetaSystem.tryRedeemCode(profile, "CREATOR")
			T(okGranted, "configured creator grants")
			E(rubbleGranted, 100, "creator rubble")
			E(profile.SupportedCreator, "PartnerDev", "supported creator recorded")
			T(not MetaSystem.tryRedeemCode(profile, "CREATOR"), "creator code once only")
			balance.CREATOR_CODE.activeCreator = ""
			T(
				not CurrencyFormat.canPromptRobuxDuringFlight("prod_starter_pack", true),
				"shop blocked in flight"
			)
			T(
				CurrencyFormat.canPromptRobuxDuringFlight("prod_emergency_refuel", true),
				"refuel exception"
			)
			T(
				CurrencyFormat.canPromptRobuxDuringFlight("prod_starter_pack", false),
				"shop ok in hub"
			)
		end,
	},
	{
		name = "FP5 219/220: VIP daily indicator + frenzy extension prompt",
		run = function()
			E(CurrencyFormat.vipDailyBonusLabel(false, false, 250), "", "non-VIP no indicator")
			local open = CurrencyFormat.vipDailyBonusLabel(true, false, 250)
			C(open, "VIP DAILY BONUS", "vip open label")
			C(open, "+250 RBL", "vip amount")
			local claimed = CurrencyFormat.vipDailyBonusLabel(true, true, 250)
			C(claimed, "CLAIMED", "vip claimed label")
			E(balance.SERVER_FRENZY.EXTENSION_PROMPT_SECONDS, 60, "extension window")
			local now = 10000
			local show = CurrencyFormat.frenzyExtensionPrompt(now + 30, now, 10, 129)
			T(show.show == true, "extension shows hyped hub final minute")
			E(show.secondsLeft, 30, "extension seconds")
			E(show.title, "+15m More Frenzy", "extension title")
			C(show.subtitle, "+15m More Frenzy", "extension subtitle")
			T(
				not CurrencyFormat.frenzyExtensionPrompt(now + 30, now, 3, 129).show,
				"quiet hub no extension"
			)
			T(
				not CurrencyFormat.frenzyExtensionPrompt(now + 120, now, 10, 129).show,
				"early no extension"
			)
			T(
				not CurrencyFormat.frenzyExtensionPrompt(now - 5, now, 10, 129).show,
				"expired no extension"
			)
		end,
	},
	{
		name = "FP5 222: core modes free without any Robux ownership",
		run = function()
			T(Monetization.verifyNoPowerCatalog(), "zero-power catalog")
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			T(
				profile.Owns2xRubble ~= true and profile.OwnsVIP ~= true,
				"fresh profile owns nothing"
			)
			GameCore.addPlayer(core, 9701, "FreePilot", profile)
			local okNormal =
				GameCore.handleStartRun(core, 9701, { isCotD = false }, 10, "2026-12-09")
			T(okNormal, "normal run free")
			local okCotd = GameCore.handleStartRun(core, 9701, { isCotD = true }, 20, "2026-12-09")
			T(okCotd, "daily course free")
			profile.LifetimeDamageDealt = 800000
			profile.LifetimeRuns = 30
			local okCondemn, _reason, res = GameCore.handleCondemn(core, 9701, 30)
			T(okCondemn, "condemn free when eligible")
			T(res ~= nil and res.offerFirstCondemnBundle == true, "bundle offered right after Lv1")
			for _id, item in balance.MONETIZATION do
				T(item.grantsPower == false, "no item grants power: " .. _id)
				T(item.productId == 0, "no invented product id: " .. _id)
			end
		end,
	},
	{
		name = "FP5 218/223/224 + wiring: gradient, live prices, restored toast, surfaces",
		run = function()
			local uiTheme = S("src/client/ui/UiTheme.lua")
			C(uiTheme, "ROBUX_GRADIENT_TO", "robux gradient")
			C(uiTheme, "GetProductInfo", "live product info")
			C(uiTheme, "PriceInRobux", "live price field")
			C(uiTheme, "canPromptRobuxDuringFlight", "flight guard wired")
			C(uiTheme, "PromptPurchaseFinished", "dev-product funnel finish")
			C(uiTheme, "setFunnelHook", "funnel hook")
			T(string.find(uiTheme, "formatRobux(249", 1, true) == nil, "no hardcoded 249 price")
			local hub = S("src/client/ui/HubSurface.lua")
			C(hub, "PassesOwnedBadge", "passes owned badge")
			C(hub, "launchWeekSaleText", "launch sale copy")
			C(hub, "PackRibbon", "pack ribbon label")
			C(hub, "RubbleBrickIcon", "brick icon on packs")
			C(hub, "CreatorCodeSlot", "creator slot in codes")
			C(hub, "VipDailyBonusIndicator", "vip indicator")
			C(hub, "ThankFrenzyButton", "thank button")
			C(hub, "frenzyExtensionPrompt", "extension prompt wired")
			C(hub, "StarterValueTiles", "starter value tiles")
			C(hub, "prod_2x_30min_boost", "boost card in shop")
			C(hub, "prod_first_condemn_bundle", "bundle card in shop")
			C(hub, "rubble_pack_mega", "mega pack card")
			local runEnd = S("src/client/ui/RunEndSurface.lua")
			C(runEnd, "nearMissRefuelLine", "near-miss copy wired")
			C(runEnd, "StarterPackPopupButton", "starter popup button")
			C(runEnd, "animateDoubleThisRun", "doubling animation")
			C(runEnd, "hideEmergencyRefuel", "refuel hide on purchase")
			local server = S("src/server/GameServer.lua")
			C(server, "UserOwnsGamePassAsync", "server pass verify")
			C(server, "log_robux_funnel", "funnel server action")
			C(server, "thank_frenzy_buyer", "thank server action")
			C(server, "decidePurchase", "receipt decision gate")
			C(server, "PurchaseRestored", "restored event on join")
			local bootstrap = S("src/client/ClientBootstrap.client.lua")
			C(bootstrap, "PurchaseRestored", "restored toast client")
			C(bootstrap, "FrenzyThanked", "thanked toast client")
			C(bootstrap, "resumeAfterRefuel", "refuel resume client")
			local hud = S("src/client/HudController.lua")
			C(hud, "Purchase Restored / Applied!", "restored toast copy")
			C(hud, "setFlightGuardProvider", "flight guard provider")
			local flight = S("src/client/FlightController.lua")
			C(flight, "resumeAfterRefuel", "flight resume function")
		end,
	},
}
