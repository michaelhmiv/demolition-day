--!nonstrict
--[[
	Fix Pass 4 Section 1 (rows 1–25) — Currency Identity & Monetization Clarity.

	Pins the pure CurrencyFormat logic plus the server-authoritative behaviors
	behind the UI: Rubble is always "RBL" (never bare "R"), Robux is always
	the hex symbol, Emergency Refuel is eligible on BOTH fuel and hull ends
	(and its terminal FlightTick is delivered exactly once), 2x This Run is
	locked to the final post-multiplier total, Server Frenzy stacks, the
	Starter Pack surfaces only after Run 3 and hides once claimed, and the
	monetization catalog stays zero-power with no invented product IDs.
]]

local balance = require("../src/shared/balance")
local CurrencyFormat = require("../src/shared/CurrencyFormat")
local GameCore = require("../src/shared/GameCore")
local Monetization = require("../src/shared/Monetization")
local ProfileCore = require("../src/server/Data/ProfileCore")
local RunCore = require("../src/shared/RunCore")

local function assertEq(actual: any, expected: any, msg: string)
	assert(
		actual == expected,
		string.format("%s: expected %s, got %s", msg, tostring(expected), tostring(actual))
	)
end

return {
	{
		name = "FP4 rows 1-3: Rubble is RBL (never bare R), Robux is the hex symbol",
		run = function()
			assertEq(CurrencyFormat.formatRubble(37809), "37,809 RBL", "rubble format")
			assertEq(CurrencyFormat.formatRubble(0), "0 RBL", "rubble zero")
			assertEq(CurrencyFormat.formatRubbleDelta(7339), "+7,339 RBL", "rubble delta")
			assertEq(CurrencyFormat.formatRubbleDelta(-1200), "-1,200 RBL", "rubble negative")
			assertEq(CurrencyFormat.formatRubbleDelta(0), "+0 RBL", "rubble delta zero")
			assertEq(CurrencyFormat.formatRobux(49), "◆ 49", "robux format")
			assertEq(CurrencyFormat.formatRobux(129), "◆ 129", "robux frenzy")
			assertEq(CurrencyFormat.formatRobux(249), "◆ 249", "robux pass")
			assertEq(CurrencyFormat.ROBUX_SYMBOL, "◆", "robux symbol constant")
			assertEq(CurrencyFormat.RUBBLE_ABBREVIATION, "RBL", "rubble abbreviation")
			-- Bare-R detector: banned forms trip it, canonical forms do not.
			assert(CurrencyFormat.hasBareRubbleAbbreviation("37,809 R"), "bare R must trip")
			assert(CurrencyFormat.hasBareRubbleAbbreviation("+7,339 R"), "bare +R must trip")
			assert(CurrencyFormat.hasBareRubbleAbbreviation("1,025 R)"), "bare R) must trip")
			assert(not CurrencyFormat.hasBareRubbleAbbreviation("37,809 RBL"), "RBL is clean")
			assert(not CurrencyFormat.hasBareRubbleAbbreviation("◆ 49"), "robux is clean")
			assert(
				not CurrencyFormat.hasBareRubbleAbbreviation("RUBBLE: 5"),
				"RUBBLE word is clean"
			)
			-- NaN / inf sanitize to 0 instead of printing garbage.
			assertEq(CurrencyFormat.formatRubble(0 / 0), "0 RBL", "NaN rubble sanitizes")
			assertEq(CurrencyFormat.formatRobux(math.huge), "◆ 0", "inf robux sanitizes")
			-- Balance daily-login labels use RBL now.
			for _, day in balance.DAILY_LOGIN_REWARDS do
				assert(not CurrencyFormat.hasBareRubbleAbbreviation(day.label), day.label)
			end
		end,
	},
	{
		name = "FP4 row 23: live Robux price wins over config, invalid live falls back",
		run = function()
			assertEq(CurrencyFormat.resolveRobuxPrice(249, 149), 149, "live sale price wins")
			assertEq(CurrencyFormat.resolveRobuxPrice(249, nil), 249, "nil live uses config")
			assertEq(CurrencyFormat.resolveRobuxPrice(249, 0), 249, "zero live uses config")
			assertEq(CurrencyFormat.resolveRobuxPrice(249, -5), 249, "negative live uses config")
			assertEq(CurrencyFormat.resolveRobuxPrice(249, "149"), 249, "string live uses config")
			assertEq(CurrencyFormat.resolveRobuxPrice(249, 0 / 0), 249, "NaN live uses config")
			assert(CurrencyFormat.isValidLivePrice(99), "99 is a valid live price")
			assert(not CurrencyFormat.isValidLivePrice(0), "0 is not a valid live price")
		end,
	},
	{
		name = "FP4 rows 5-6: mode pill labels and Fly Again mode resolution",
		run = function()
			assertEq(CurrencyFormat.modePillLabel(false, false), "NORMAL RUN", "normal pill")
			assertEq(
				CurrencyFormat.modePillLabel(true, true),
				"DAILY COURSE • LOANER",
				"cotd pill"
			)
			assertEq(
				CurrencyFormat.modePillLabel(true, nil),
				"DAILY COURSE • LOANER",
				"cotd default loaner"
			)
			-- Fly Again primary stays in the displayed mode; Switch goes normal.
			assertEq(
				CurrencyFormat.resolveFlyAgainIsCotD(true, "fly_again"),
				true,
				"fly again cotd"
			)
			assertEq(
				CurrencyFormat.resolveFlyAgainIsCotD(true, "switch_normal"),
				false,
				"switch to normal"
			)
			assertEq(
				CurrencyFormat.resolveFlyAgainIsCotD(false, "fly_again"),
				false,
				"fly again normal"
			)
			assertEq(
				CurrencyFormat.resolveFlyAgainIsCotD(false, "retry_daily"),
				true,
				"explicit daily retry"
			)
		end,
	},
	{
		name = "FP4 rows 7-8: Emergency Refuel eligibility + exact value copy",
		run = function()
			local maxPer = balance.EMERGENCY_REFUEL.MAX_PER_RUN
			assertEq(maxPer, 1, "refuel capped 1x/run")
			assertEq(balance.EMERGENCY_REFUEL.COUNTDOWN_SECONDS, 4, "4-second countdown")
			assert(
				CurrencyFormat.canEmergencyRefuel({ endReason = "fuel" }, maxPer),
				"fuel-empty normal run is eligible"
			)
			assert(
				CurrencyFormat.canEmergencyRefuel({ endReason = "integrity" }, maxPer),
				"hull-zero normal run is eligible"
			)
			assert(
				not CurrencyFormat.canEmergencyRefuel({ endReason = "ground" }, maxPer),
				"ground crash is ineligible"
			)
			assert(
				not CurrencyFormat.canEmergencyRefuel({ isCotD = true, endReason = "fuel" }, maxPer),
				"CotD is ineligible"
			)
			assert(
				not CurrencyFormat.canEmergencyRefuel(
					{ endReason = "integrity", emergencyRefuelsUsed = 1 },
					maxPer
				),
				"second refuel is ineligible"
			)
			assertEq(
				CurrencyFormat.emergencyRefuelValueLine(5, 1200, 1500),
				"Keep your 5x Chain & push past 1,500m!",
				"row 8 example copy"
			)
			assertEq(
				CurrencyFormat.emergencyRefuelValueLine(1, 800, 1500),
				"Push past 1,500m — keep this run alive!",
				"chain-1 copy targets PB"
			)
			assertEq(
				CurrencyFormat.emergencyRefuelRestoreText(0.55, 0.50, 25),
				"REPAIR +50% HULL & +55% FUEL — ◆ 25",
				"exact restore text from config fractions"
			)
		end,
	},
	{
		name = "FP4 rows 4/7: Hull-zero between ticks still delivers terminal tick once",
		run = function()
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 4101, "HullPilot", profile)

			local okStart, _, info =
				GameCore.handleStartRun(core, 4101, { isCotD = false }, 10.0, "2026-12-09")
			assert(okStart and info ~= nil, "normal run should start")
			assertEq(info.modePill, "NORMAL RUN", "start payload mode pill")
			local sess = core.sessions[4101]
			local run = sess.activeRun
			assert(run ~= nil, "active run exists")
			run.distance = 934
			run.chainMultiplier = 4

			-- Simulate the fatal Hull impact landing via ReportImpact between
			-- FlightIntent ticks: endRun(integrity) has already happened.
			RunCore.endRun(run, "integrity")
			assert(run.awaitingContinue == true, "hull death must await continue")

			local okTick, _, state = GameCore.handleFlightIntent(
				core,
				4101,
				{ runId = run.runId, steerX = 0, steerY = 0, throttle = 1, airBrake = false },
				0.1,
				10.5
			)
			assert(okTick and state ~= nil, "terminal tick must be delivered")
			assertEq(state.ended, true, "terminal tick ended")
			assertEq(state.endReason, "integrity", "terminal tick end reason")
			assertEq(state.awaitingContinue, true, "terminal tick awaitingContinue")
			assertEq(state.modePill, "NORMAL RUN", "terminal tick mode pill")

			local okAgain, reasonAgain = GameCore.handleFlightIntent(core, 4101, {
				runId = run.runId,
				steerX = 0,
				steerY = 0,
				throttle = 1,
				airBrake = false,
			}, 0.1, 10.6)
			assert(
				not okAgain and reasonAgain == "no_active_run",
				"terminal tick delivered exactly once"
			)

			-- Fuel-empty on CotD: awaitingContinue stays false (refuel disabled).
			local profile2 = ProfileCore.defaultData()
			GameCore.addPlayer(core, 4102, "CotdPilot", profile2)
			local okCotd, _, info2 =
				GameCore.handleStartRun(core, 4102, { isCotD = true }, 20.0, "2026-12-09")
			assert(okCotd and info2 ~= nil, "cotd run should start")
			assertEq(info2.modePill, "DAILY COURSE • LOANER", "cotd start pill")
			local cotdRun = core.sessions[4102].activeRun
			RunCore.endRun(cotdRun, "fuel")
			assert(cotdRun.awaitingContinue == false, "CotD must never await continue")
		end,
	},
	{
		name = "FP4 rows 9-10: 2x This Run bonus locked to final post-multiplier total",
		run = function()
			local core = GameCore.create()
			local profile = ProfileCore.defaultData()
			GameCore.addPlayer(core, 4201, "DoublePilot", profile)
			local okStart =
				GameCore.handleStartRun(core, 4201, { isCotD = false }, 30.0, "2026-12-09")
			assert(okStart, "run should start")
			local run = core.sessions[4201].activeRun
			run.damageDealt = 100000
			run.distance = 1000
			RunCore.endRun(run, "fuel")

			local okSettle, _, res =
				GameCore.handleSettleRun(core, 4201, { runId = run.runId }, 31.0, "2026-12-09")
			assert(okSettle and res ~= nil, "settle should succeed")
			assertEq(
				res.doubleThisRunBonusRubble,
				res.summary.finalRubble,
				"bonus equals final post-multiplier total"
			)
			assertEq(res.doubleThisRunPriceRobux, 25, "2x price is 25 Robux")
			assertEq(res.modePill, "NORMAL RUN", "settle mode pill")
			assertEq(
				CurrencyFormat.computeDoubleThisRunBonus(res.summary.finalRubble),
				res.summary.finalRubble,
				"pure bonus helper matches"
			)
			assertEq(
				CurrencyFormat.formatDoubleThisRunButton(16748, 25),
				"2x (+16,748 RBL) • ◆ 25",
				"button label format"
			)

			-- Server receipt grants exactly the locked bonus, once.
			local payout = res.summary.finalRubble
			local before = profile.Rubble
			local r1 = Monetization.processReceipt({
				receiptId = "fp4_double_1",
				itemId = "prod_2x_this_run",
				now = 32,
				profile = profile,
				lastRunPayout = payout,
				lastRunId = run.runId,
			})
			assert(r1.granted and r1.rubbleGranted == payout, "2x grants exactly finalRubble")
			assertEq(profile.Rubble, before + payout, "2x credits locked bonus once")
			local r2 = Monetization.processReceipt({
				receiptId = "fp4_double_2",
				itemId = "prod_2x_this_run",
				now = 33,
				profile = profile,
				lastRunPayout = payout,
				lastRunId = run.runId,
			})
			assert(not r2.granted, "replayed 2x for same run pays zero")
		end,
	},
	{
		name = "FP4 rows 11-12: Starter Pack surfaces after Run 3, hides once claimed",
		run = function()
			assert(not CurrencyFormat.shouldShowStarterPack(0, false, false), "hidden at spawn")
			assert(not CurrencyFormat.shouldShowStarterPack(2, false, false), "hidden before Run 3")
			assert(CurrencyFormat.shouldShowStarterPack(3, false, false), "shown after Run 3")
			assert(CurrencyFormat.shouldShowStarterPack(12, false, false), "still shown later")
			assert(not CurrencyFormat.shouldShowStarterPack(12, true, false), "hidden once claimed")
			assert(
				not CurrencyFormat.shouldShowStarterPack(12, false, true),
				"hidden once purchased"
			)
			local profile = ProfileCore.defaultData()
			profile.LifetimeRuns = 1
			assert(
				not CurrencyFormat.shouldShowStarterPackForProfile(profile),
				"profile helper hides early"
			)
			profile.LifetimeRuns = 4
			assert(
				CurrencyFormat.shouldShowStarterPackForProfile(profile),
				"profile helper shows after Run 3"
			)
			profile.StarterPackClaimed = true
			assert(
				not CurrencyFormat.shouldShowStarterPackForProfile(profile),
				"profile helper hides permanently after purchase"
			)
		end,
	},
	{
		name = "FP4 rows 13/17/18: no invented product IDs, Frenzy explains + stacks",
		run = function()
			-- Row 13 (b) CLOSED 2026-12-10: all 56 Creator Hub items were
			-- created via Open Cloud and their real IDs filled in. Every
			-- catalog ID must now be a real (positive) Roblox ID.
			for id, item in balance.MONETIZATION do
				assert(item.productId > 0, "productId must be a real Creator Hub ID: " .. id)
				assert(item.grantsPower == false, "zero-power catalog: " .. id)
			end
			assert(Monetization.verifyNoPowerCatalog(), "catalog grants zero power")

			-- Row 17 explainer copy.
			assertEq(
				CurrencyFormat.frenzyConfirmText(),
				"Gives ALL 10 players 2x Rubble for 15 minutes + Hub Fireworks!",
				"frenzy explainer"
			)

			-- Row 18: a second Frenzy purchase extends the active timer
			-- (stacking) instead of being wasted or replacing it.
			local profile = ProfileCore.defaultData()
			local frenzy = Monetization.createFrenzyState()
			local r1 = Monetization.processReceipt({
				receiptId = "fp4_frenzy_1",
				itemId = "prod_server_frenzy",
				now = 1000,
				profile = profile,
				frenzyState = frenzy,
				buyerUserId = 1,
				buyerName = "A",
			})
			assert(r1.granted and r1.triggeredFrenzy, "first frenzy activates")
			assertEq(frenzy.activeUntil, 1900, "first frenzy lasts 15 minutes")
			local r2 = Monetization.processReceipt({
				receiptId = "fp4_frenzy_2",
				itemId = "prod_server_frenzy",
				now = 1300,
				profile = profile,
				frenzyState = frenzy,
				buyerUserId = 2,
				buyerName = "B",
			})
			assert(r2.granted and r2.triggeredFrenzy, "second frenzy stacks")
			assertEq(frenzy.activeUntil, 2800, "second frenzy adds +15m on top")

			-- Button-state copy mirrors the stack.
			local active = CurrencyFormat.frenzyButtonState(2800, 1300, 129)
			assert(active.active, "frenzy state active")
			assertEq(active.subtitle, "ADD +15m • ◆ 129", "frenzy stack subtitle")
			local idle = CurrencyFormat.frenzyButtonState(0, 1300, 129)
			assert(not idle.active, "frenzy state idle")
			assertEq(idle.subtitle, "◆ 129", "frenzy idle subtitle")
		end,
	},
	{
		name = "FP4 rows 14-16: pass prices, launch-week strikethrough, pack tags",
		run = function()
			local pass2x = balance.MONETIZATION.pass_2x_rubble
			assertEq(pass2x.priceRobux, 249, "2x pass regular price")
			assertEq(pass2x.launchWeekPriceRobux, 149, "2x pass launch price")
			assertEq(
				CurrencyFormat.formatLaunchWeekPrice(249, 149),
				"~~◆ 249~~ ◆ 149",
				"launch-week strikethrough"
			)
			assertEq(
				CurrencyFormat.formatLaunchWeekPrice(149, 149),
				"◆ 149",
				"no discount, no strikethrough"
			)
			assertEq(balance.MONETIZATION.pass_vip.priceRobux, 149, "VIP price")
			assertEq(
				balance.MONETIZATION.pass_extra_loadouts.priceRobux,
				119,
				"extra loadouts price"
			)
			for _, passId in { "pass_2x_rubble", "pass_vip", "pass_extra_loadouts" } do
				local item = balance.MONETIZATION[passId]
				assert(
					item.benefitBullets ~= nil and #item.benefitBullets >= 2,
					"pass needs benefit bullets: " .. passId
				)
			end
			assertEq(CurrencyFormat.rubblePackTag(10), "10x AVG RUN", "small pack tag")
			assertEq(
				CurrencyFormat.rubblePackTag(30),
				"30x AVG RUN • MOST POPULAR",
				"medium pack tag"
			)
			assertEq(
				CurrencyFormat.rubblePackTag(100),
				"100x AVG RUN • BEST VALUE",
				"large pack tag"
			)
			assertEq(balance.MONETIZATION.rubble_pack_small.scaleRunMultiple, 10, "small multiple")
			assertEq(
				balance.MONETIZATION.rubble_pack_medium.scaleRunMultiple,
				30,
				"medium multiple"
			)
			assertEq(
				balance.MONETIZATION.rubble_pack_large.scaleRunMultiple,
				85,
				"large multiple (FP5 item 209: 85x)"
			)
		end,
	},
}
