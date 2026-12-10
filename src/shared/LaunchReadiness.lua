--!strict
--[[
	LaunchReadiness — pure pre-publish QA logic for FP4 Section 11
	(rows 306-325).

	Zero Roblox service dependencies so the same assertions run in Lune
	specs and the in-engine SelfTest:

	- Row 306: dev/SelfTest DataStore segregation names (the wipe EXECUTION
	  lives in ProfileStore/ProfileCore and is never called from game code;
	  the pure helpers here pin the segregated names so a check can prove
	  Studio dev-test data can never masquerade as live launch data).
	- Rows 317-320: Creator Hub monetization checklist pinned to the
	  approved BRIEF §8 prices, maturity-questionnaire answers, discovery
	  asset inventory, and experience-description validation. Product IDs
	  stay 0 placeholders ("awaiting creator hub creation") — this module
	  never invents live IDs; creating them is Michael's manual step.
	- Row 321: re-exports the TextSafety external-link rules for listing
	  copy validation.
	- Row 322: device stress-test budgets + pass/fail evaluator over FPS
	  samples recorded by the client sampler (values arrive via flight
	  intents; the verdict itself is recorded on a real device).
	- Row 323: fresh-account blind-playtest step list + evaluator over
	  facts recorded during a real Run 1 -> Run 5 session.
	- Row 324: the five AnalyticsService custom event names (mirrored
	  against Telemetry.EVENTS by test so the two can never drift).
	- Row 325: the two pre-staged live-ops updates from balance.luau.
]]

local balance = require("./balance")
local CurrencyFormat = require("./CurrencyFormat")
local TextSafety = require("./TextSafety")

local LaunchReadiness = {}

--------------------------------------------------------------------------------
-- Row 306: DataStore segregation (names only; execution stays guarded)
--------------------------------------------------------------------------------

-- FP5 item 334: live names carry the v1_live_ prefix (mirrors ProfileCore).
function LaunchReadiness.profileStoreName(isStudio: boolean): string
	return if isStudio then "PlayerData_DevTest" else "v1_live_PlayerData"
end

function LaunchReadiness.leaderboardStoreName(storeName: string, isStudio: boolean): string
	return if isStudio then "DevTest_" .. storeName else "v1_live_" .. storeName
end

-- The ordered leaderboard stores the Public-flip wipe must clear for the
-- explicit dev-tester userId list (day/week-keyed names are built from the
-- flip date/week so historical keys from earlier weeks are named by the
-- supervisor's checklist in PRE_PUBLISH.md).
function LaunchReadiness.orderedWipeStoreNames(utcDate: string, utcWeekKey: string): { string }
	return {
		"v1_live_RaceWinsAllTime",
		"v1_live_CotD_" .. utcDate,
		"v1_live_WeeklyDist_" .. utcWeekKey,
	}
end

function LaunchReadiness.segregationOk(isStudio: boolean): boolean
	if isStudio then
		return LaunchReadiness.profileStoreName(true) == "PlayerData_DevTest"
			and LaunchReadiness.leaderboardStoreName("CotD_2026-12-09", true)
				== "DevTest_CotD_2026-12-09"
	else
		return LaunchReadiness.profileStoreName(false) == "v1_live_PlayerData"
			and LaunchReadiness.leaderboardStoreName("CotD_2026-12-09", false)
				== "v1_live_CotD_2026-12-09"
	end
end

--------------------------------------------------------------------------------
-- Row 317: Creator Hub monetization checklist (approved §8 prices pinned)
--------------------------------------------------------------------------------

-- Exact §8 prices for the named passes/dev products (Roblox-side tuning
-- band is ±20% at Stage 6; until Michael creates the items these are the
-- prices the Creator Hub entries must be created with).
LaunchReadiness.APPROVED_PRICES = {
	pass_2x_rubble = 249,
	pass_vip = 149,
	pass_extra_loadouts = 119,
	prod_starter_pack = 59,
	prod_2x_this_run = 25,
	prod_server_frenzy = 129,
	prod_emergency_refuel = 25,
	rubble_pack_small = 19,
	rubble_pack_medium = 49, -- FP5 item 209
	rubble_pack_large = 119, -- FP5 item 209
	rubble_pack_mega = 299, -- FP5 item 209
	prod_2x_30min_boost = 39, -- FP5 item 207
	prod_first_condemn_bundle = 79, -- FP5 item 221
}

-- §8 price bands for cosmetic categories (Robux).
LaunchReadiness.COSMETIC_PRICE_BANDS = {
	skin = { 49, 299 },
	trail = { 49, 199 },
	shatter_fx = { 49, 199 },
	audio_fx = { 29, 79 },
	-- FP5 items 176-179: decal / wreck FX / launch pad / gate style slots.
	decal = { 29, 99 },
	wreck_fx = { 49, 199 },
	launch_pad = { 49, 199 },
	gate_style = { 49, 199 },
}

export type CreatorHubEntry = {
	id: string,
	name: string,
	kind: "gamepass" | "devproduct",
	priceRobux: number,
	productId: number,
	status: string,
}

-- Every catalog item with its expected Creator Hub state. Items whose
-- productId is still the 0 placeholder report "awaiting_creator_hub_creation"
-- (Michael's manual step); nothing here invents an ID.
function LaunchReadiness.creatorHubChecklist(): { CreatorHubEntry }
	local out: { CreatorHubEntry } = {}
	for id, item in balance.MONETIZATION do
		table.insert(out, {
			id = id,
			name = item.name,
			kind = item.kind,
			priceRobux = item.priceRobux,
			productId = item.productId,
			status = if item.productId == 0
				then "awaiting_creator_hub_creation"
				else "created_verify_price_in_creator_hub",
		})
	end
	table.sort(out, function(a, b)
		return a.id ~= b.id and b.id > a.id
	end)
	return out
end

function LaunchReadiness.catalogMatchesApproved(): (boolean, { string })
	local problems: { string } = {}
	for id, item in balance.MONETIZATION do
		if item.grantsPower then
			table.insert(problems, "power_item:" .. id)
		end
		if 0 > item.productId then
			table.insert(problems, "negative_product_id:" .. id)
		end
		local approved = LaunchReadiness.APPROVED_PRICES[id]
		if approved ~= nil and item.priceRobux ~= approved then
			table.insert(problems, "price_drift:" .. id)
		end
		if item.cosmeticSlot ~= nil then
			local band = LaunchReadiness.COSMETIC_PRICE_BANDS[item.cosmeticSlot]
			if band == nil or band[1] > item.priceRobux or item.priceRobux > band[2] then
				table.insert(problems, "cosmetic_band:" .. id)
			end
		end
	end
	if balance.LAUNCH == nil or #balance.LAUNCH.DISCOVERY_ASSETS ~= 3 then
		table.insert(problems, "discovery_assets_missing")
	end
	return #problems == 0, problems
end

--------------------------------------------------------------------------------
-- Rows 318-320: maturity answers, discovery assets, description validation
--------------------------------------------------------------------------------

function LaunchReadiness.maturityAnswers(): { [string]: string }
	return balance.LAUNCH.MATURITY
end

function LaunchReadiness.maturityOk(): boolean
	local m = balance.LAUNCH.MATURITY
	return m.ratingLabel == "Ages 9+"
		and m.contentMaturity == "Mild"
		and string.find(m.violence, "empty structures", 1, true) ~= nil
		and string.find(m.bloodAndGore, "None", 1, true) ~= nil
		and string.find(m.horror, "None", 1, true) ~= nil
		and string.find(m.userGeneratedContent, "FilterStringAsync", 1, true) ~= nil
end

function LaunchReadiness.discoveryAssetsOk(): boolean
	local assets = balance.LAUNCH.DISCOVERY_ASSETS
	if #assets ~= 3 then
		return false
	end
	local seen: { [string]: boolean } = {}
	for _, asset in assets do
		seen[asset.id] = true
		if asset.width == 0 or asset.height == 0 then
			return false
		end
	end
	return seen.icon_square == true
		and seen.thumbnail_hero_run == true
		and seen.thumbnail_races == true
end

-- Row 320 highlights that must appear verbatim in the listing copy.
LaunchReadiness.REQUIRED_DESCRIPTION_PHRASES = {
	"Endless Rocket Runs",
	"4 Upgrade Tracks",
	"Daily Course",
	"2v2",
	"FFA",
	"LAUNCH",
	"ROCKET",
	"DEMOLISH",
}

function LaunchReadiness.descriptionOk(desc: string?): (boolean, { string })
	local problems: { string } = {}
	local text = desc or balance.LAUNCH.EXPERIENCE_DESCRIPTION
	if text == "" then
		table.insert(problems, "description_empty")
		return false, problems
	end
	for _, phrase in LaunchReadiness.REQUIRED_DESCRIPTION_PHRASES do
		if string.find(text, phrase, 1, true) == nil then
			table.insert(problems, "missing_phrase:" .. phrase)
		end
	end
	for _, code in balance.LAUNCH.LAUNCH_REDEEM_CODES do
		if balance.REDEEM_CODES[code] == nil then
			table.insert(problems, "code_not_redeemable:" .. code)
		end
	end
	if TextSafety.containsExternalLink(text) then
		table.insert(problems, "external_link")
	end
	if CurrencyFormat.hasBareRubbleAbbreviation(text) then
		table.insert(problems, "bare_r_rubble")
	end
	return #problems == 0, problems
end

--------------------------------------------------------------------------------
-- Row 324: AnalyticsService custom events (mirrors Telemetry.EVENTS)
--------------------------------------------------------------------------------

LaunchReadiness.ANALYTICS_EVENTS = {
	"SessionStart",
	"RunStart",
	"RunEnd",
	"EconomyEvent",
	"ErrorBreadcrumb",
}

--------------------------------------------------------------------------------
-- Row 325: pre-staged live-ops updates
--------------------------------------------------------------------------------

function LaunchReadiness.preStagedUpdatesOk(): (boolean, { string })
	local problems: { string } = {}
	local updates = balance.LIVE_OPS_UPDATES
	if #updates ~= 2 then
		table.insert(problems, "expected_2_prestaged_updates")
		return false, problems
	end
	for _, update in updates do
		if update.week == nil or 1 > update.week then
			table.insert(problems, "update_missing_week:" .. update.id)
		end
		if update.description == nil or update.description == "" then
			table.insert(problems, "update_missing_description:" .. update.id)
		end
		if #update.archetypePack == 0 or #update.cosmeticIds == 0 then
			table.insert(problems, "update_empty_pack:" .. update.id)
		end
	end
	if updates[1].week ~= 2 or updates[2].week ~= 4 then
		table.insert(problems, "update_weeks_must_be_2_and_4")
	end
	return #problems == 0, problems
end

--------------------------------------------------------------------------------
-- Row 322: device stress-test budgets, FPS sampler, evaluator
--------------------------------------------------------------------------------

LaunchReadiness.PERF = {
	STRESS_DURATION_SECONDS = 600,
	MIN_LOCKED_FPS = 55,
	TARGET_FPS = 60,
	MIN_SAMPLES = 60,
	MIN_RACERS = 4,
	MIN_DEBRIS_COLLAPSE_EVENTS = 10,
	REQUIRED_THEMES = { "suburbia", "main_street", "construction", "downtown" },
}

export type FpsSampler = {
	frames: number,
	elapsed: number,
	currentFps: number,
	samples: { number },
	minFps: number,
}

function LaunchReadiness.newFpsSampler(): FpsSampler
	return { frames = 0, elapsed = 0, currentFps = 0, samples = {}, minFps = 0 }
end

-- Feed one rendered frame duration (seconds). The sampler buckets to
-- roughly 1-second FPS samples like the device-test protocol records.
function LaunchReadiness.samplerAddFrame(sampler: FpsSampler, dt: number): number
	if type(dt) ~= "number" or dt ~= dt or dt == math.huge or 0 >= dt then
		return sampler.currentFps
	end
	sampler.frames += 1
	sampler.elapsed += dt
	if sampler.elapsed >= 1 then
		local fps = math.floor(sampler.frames / sampler.elapsed + 0.5)
		sampler.currentFps = fps
		table.insert(sampler.samples, fps)
		if #sampler.samples > 900 then
			table.remove(sampler.samples, 1)
		end
		if sampler.minFps == 0 or sampler.minFps > fps then
			sampler.minFps = fps
		end
		sampler.frames = 0
		sampler.elapsed = 0
	end
	return sampler.currentFps
end

function LaunchReadiness.samplerSummary(sampler: FpsSampler): { [string]: any }
	local total = 0
	for _, fps in sampler.samples do
		total += fps
	end
	local avg = if #sampler.samples > 0 then total / #sampler.samples else 0
	return {
		samples = sampler.samples,
		sampleCount = #sampler.samples,
		currentFps = sampler.currentFps,
		avgFps = avg,
		minFps = sampler.minFps,
	}
end

export type StressStats = {
	avgFps: number,
	minFps: number,
	sampleCount: number,
}

-- Locked 55-60 FPS verdict over recorded 1-second samples: duration at
-- least 10 minutes, every required theme flown, 4+ racers present, at
-- least 10 debris-collapse events, and no sample below 55 FPS.
function LaunchReadiness.evaluateStressTest(
	samples: { number },
	themesSeen: { string },
	durationSeconds: number,
	racerCount: number,
	debrisCollapseEvents: number
): (boolean, { string }, StressStats)
	local problems: { string } = {}
	local total = 0
	local minFps = 0
	for _, fps in samples do
		total += fps
		if minFps == 0 or minFps > fps then
			minFps = fps
		end
	end
	local avgFps = if #samples > 0 then total / #samples else 0
	local stats: StressStats = { avgFps = avgFps, minFps = minFps, sampleCount = #samples }
	if LaunchReadiness.PERF.STRESS_DURATION_SECONDS > durationSeconds then
		table.insert(problems, "duration_under_600s")
	end
	if LaunchReadiness.PERF.MIN_SAMPLES > #samples then
		table.insert(problems, "too_few_fps_samples")
	end
	if LaunchReadiness.PERF.MIN_LOCKED_FPS > minFps or #samples == 0 then
		table.insert(problems, "fps_dipped_below_55")
	end
	if LaunchReadiness.PERF.MIN_LOCKED_FPS > avgFps then
		table.insert(problems, "avg_fps_below_55")
	end
	local seen: { [string]: boolean } = {}
	for _, themeId in themesSeen do
		seen[themeId] = true
	end
	for _, themeId in LaunchReadiness.PERF.REQUIRED_THEMES do
		if not seen[themeId] then
			table.insert(problems, "theme_not_flown:" .. themeId)
		end
	end
	if LaunchReadiness.PERF.MIN_RACERS > racerCount then
		table.insert(problems, "fewer_than_4_racers")
	end
	if LaunchReadiness.PERF.MIN_DEBRIS_COLLAPSE_EVENTS > debrisCollapseEvents then
		table.insert(problems, "too_few_debris_collapses")
	end
	return #problems == 0, problems, stats
end

--------------------------------------------------------------------------------
-- Row 323: fresh-account blind-playtest steps + evaluator
--------------------------------------------------------------------------------

LaunchReadiness.PLAYTEST_STEPS = {
	"teaching_stretch_ok",
	"run1_affords_upgrade1",
	"starter_hidden_before_run3",
	"starter_shown_after_run3",
	"emergency_refuel_pops_on_crash",
	"bot_race_reaches_podium",
}

LaunchReadiness.PLAYTEST_MIN_RUNS = 5

function LaunchReadiness.evaluateBlindPlaytest(facts: { [string]: any }): (boolean, { string })
	local problems: { string } = {}
	for _, step in LaunchReadiness.PLAYTEST_STEPS do
		if facts[step] ~= true then
			table.insert(problems, "step_failed:" .. step)
		end
	end
	local runs = facts.runsCompleted
	if type(runs) ~= "number" or LaunchReadiness.PLAYTEST_MIN_RUNS > runs then
		table.insert(problems, "fewer_than_5_runs")
	end
	return #problems == 0, problems
end

--------------------------------------------------------------------------------
-- FP5 Section 14 (items 347/348/350): listing, maturity/devices, review rhythm
--------------------------------------------------------------------------------

-- Item 348: Creator Hub device compatibility set (verified at the
-- Public flip; pinned here so the checklist can never drift).
LaunchReadiness.DEVICE_COMPATIBILITY = { "Phone", "Tablet", "Desktop", "Console" }

function LaunchReadiness.deviceCompatibilityOk(): boolean
	if #LaunchReadiness.DEVICE_COMPATIBILITY ~= 4 then
		return false
	end
	local seen: { [string]: boolean } = {}
	for _, device in LaunchReadiness.DEVICE_COMPATIBILITY do
		seen[device] = true
	end
	return seen.Phone == true
		and seen.Tablet == true
		and seen.Desktop == true
		and seen.Console == true
end

-- Item 350: Day-1 / Day-3 / Day-7 Creator Analytics review rhythm pinned
-- to the BRIEF section 10 targets. Actual reviews run post-Public.
LaunchReadiness.ANALYTICS_REVIEW_CADENCE = {
	{ day = 1, checks = { "median_session_minutes", "run1_to_run2_conversion" } },
	{ day = 3, checks = { "d1_retention", "run_end_reason_distribution" } },
	{
		day = 7,
		checks = { "d7_retention", "median_session_minutes", "week2_update_shipped" },
	},
}

LaunchReadiness.RETENTION_TARGETS = {
	medianSessionMinutesMin = 10,
	medianSessionMinutesMax = 13,
	d1RetentionMin = 0.10,
	d7RetentionMin = 0.03,
	run1ToRun2ConversionMin = 0.50,
}

local REVIEW_CHECK_BY_DAY: { [number]: { string } } = {}
for _, row in LaunchReadiness.ANALYTICS_REVIEW_CADENCE do
	REVIEW_CHECK_BY_DAY[row.day] = row.checks
end

function LaunchReadiness.analyticsReviewChecksForDay(day: number): { string }
	return REVIEW_CHECK_BY_DAY[day] or {}
end

function LaunchReadiness.retentionTargetsOk(): boolean
	local t = LaunchReadiness.RETENTION_TARGETS
	return t.medianSessionMinutesMin == 10
		and t.medianSessionMinutesMax == 13
		and t.d1RetentionMin == 0.10
		and t.d7RetentionMin == 0.03
		and t.run1ToRun2ConversionMin == 0.50
		and #LaunchReadiness.ANALYTICS_REVIEW_CADENCE == 3
		and LaunchReadiness.ANALYTICS_REVIEW_CADENCE[1].day == 1
		and LaunchReadiness.ANALYTICS_REVIEW_CADENCE[2].day == 3
		and LaunchReadiness.ANALYTICS_REVIEW_CADENCE[3].day == 7
end

return LaunchReadiness
