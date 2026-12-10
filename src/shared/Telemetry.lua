--!strict
--[[
	Telemetry — shared Observability instrumentation floor (BRIEF §6.13).

	Emits the five standard AnalyticsService custom events so live sessions
	are filterable in the Session Browser:
	1. SessionStart (CONDEMN level, four-track summary, active Contracts)
	2. RunStart (seed, build summary, loadout index, normal vs CotD + loaner flag)
	3. RunEnd (reason: fuel/integrity/ground, distance, max chain, damage dealt,
	   Rubble paid, pickups & tanker drops, Emergency Refuel flag, CotD flag)
	4. EconomyEvent (track spends, tier unlocks, Contracts, CONDEMN, Spectate, §8)
	5. ErrorBreadcrumb (profile load/save, segment generation, receipt processing)

	All calls are pcall-wrapped so headless Luau Execution tasks never error.
	FP4 row 324: when no AnalyticsService is reachable (Lune specs), events
	are buffered in memory instead of dropped, so tests can assert all five
	event kinds actually fire. Nil-player events take the same buffer path
	in every environment: the player-scoped service cannot deliver them.
]]

local analyticsOk, analyticsService = pcall(function()
	return game:GetService("AnalyticsService")
end)
local AnalyticsService: any = if analyticsOk then analyticsService else nil

local Telemetry = {}

Telemetry.EVENTS = {
	SESSION_START = "SessionStart",
	RUN_START = "RunStart",
	RUN_END = "RunEnd",
	ECONOMY_EVENT = "EconomyEvent",
	ERROR_BREADCRUMB = "ErrorBreadcrumb",
}

-- Ordered canonical list of the five custom event names (row 324). Kept in
-- lockstep with LaunchReadiness.ANALYTICS_EVENTS by test.
Telemetry.EVENT_NAMES = {
	"SessionStart",
	"RunStart",
	"RunEnd",
	"EconomyEvent",
	"ErrorBreadcrumb",
}

export type BufferedEvent = {
	eventName: string,
	value: number,
	customFields: { [string]: any },
}

local buffered: { BufferedEvent } = {}

local function bufferEvent(eventName: string, value: number?, customFields: { [string]: any }?)
	if #buffered >= 500 then
		table.remove(buffered, 1)
	end
	table.insert(buffered, {
		eventName = eventName,
		value = value or 1,
		customFields = customFields or {},
	})
end

local function safeLog(
	player: Player?,
	eventName: string,
	value: number?,
	customFields: { [string]: any }?
)
	if AnalyticsService == nil then
		-- Headless (Lune): buffer so specs can verify firing (row 324).
		bufferEvent(eventName, value, customFields)
		return
	end
	if player == nil then
		-- AnalyticsService events are player-scoped, so a nil-player event
		-- cannot be delivered; buffer it instead of dropping it silently.
		-- (In-engine this is the only path the FP5 §14 funnel check can
		-- observe; the 500-entry FIFO cap bounds live memory.)
		bufferEvent(eventName, value, customFields)
		return
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, value or 1, customFields)
	end)
end

-- Events captured while headless (empty in the live place). A copy is
-- returned so callers cannot mutate the buffer.
function Telemetry.bufferedEvents(): { BufferedEvent }
	local out: { BufferedEvent } = {}
	for _, ev in buffered do
		table.insert(out, ev)
	end
	return out
end

function Telemetry.clearBufferedEvents()
	table.clear(buffered)
end

function Telemetry.logSessionStart(
	player: Player?,
	condemnLevel: number,
	trackSummary: string,
	activeContractsCount: number
)
	safeLog(player, Telemetry.EVENTS.SESSION_START, condemnLevel, {
		condemnLevel = tostring(condemnLevel),
		trackSummary = trackSummary,
		activeContracts = tostring(activeContractsCount),
	})
end

function Telemetry.logRunStart(
	player: Player?,
	seed: number,
	buildSummary: string,
	loadoutIndex: number,
	isCotD: boolean,
	isLoaner: boolean
)
	safeLog(player, Telemetry.EVENTS.RUN_START, loadoutIndex, {
		seed = tostring(seed),
		buildSummary = buildSummary,
		loadoutIndex = tostring(loadoutIndex),
		isCotD = tostring(isCotD),
		isLoaner = tostring(isLoaner),
	})
end

function Telemetry.logRunEnd(
	player: Player?,
	reason: string,
	distance: number,
	maxChain: number,
	damageDealt: number,
	rubblePaid: number,
	pickupsCollected: number,
	tankerDropsCollected: number,
	usedEmergencyRefuel: boolean,
	isCotD: boolean,
	-- FP5 item 340: optional Air-Brake usage telemetry.
	airBrakeUsageSeconds: number?,
	overheatCount: number?
)
	safeLog(player, Telemetry.EVENTS.RUN_END, math.floor(rubblePaid), {
		reason = reason,
		distance = string.format("%.1f", distance),
		maxChain = tostring(maxChain),
		damageDealt = string.format("%.0f", damageDealt),
		pickupsCollected = tostring(pickupsCollected),
		tankerDropsCollected = tostring(tankerDropsCollected),
		usedEmergencyRefuel = tostring(usedEmergencyRefuel),
		isCotD = tostring(isCotD),
		avgAirBrakeUsagePerRun = string.format("%.1f", airBrakeUsageSeconds or 0),
		overheatCount = tostring(overheatCount or 0),
	})
end

function Telemetry.logEconomyEvent(player: Player?, action: string, detail: string, amount: number)
	safeLog(player, Telemetry.EVENTS.ECONOMY_EVENT, math.floor(amount), {
		action = action,
		detail = detail,
	})
end

-- FP5 item 215: Robux funnel steps (PromptShown, PromptClicked,
-- PurchaseCompleted, PurchaseCanceled) logged as EconomyEvent rows so
-- conversion per offer is visible without a sixth custom event kind.
Telemetry.FUNNEL_STEPS = {
	"PromptShown",
	"PromptClicked",
	"PurchaseCompleted",
	"PurchaseCanceled",
}

function Telemetry.isValidFunnelStep(step: string): boolean
	for _, valid in Telemetry.FUNNEL_STEPS do
		if valid == step then
			return true
		end
	end
	return false
end

-- FP5 item 342: canonical per-item funnel keys so Stage 6 tuning can
-- double down on top earners (2xThisRun, EmergencyRefuel, StarterPack,
-- ServerFrenzy, 2xPass, Cosmetics). Cosmetic catalog ids (cos_*) roll up
-- to the single Cosmetics key; unknown ids pass through unchanged.
Telemetry.MONETIZATION_FUNNEL_KEYS = {
	prod_2x_this_run = "2xThisRun",
	prod_emergency_refuel = "EmergencyRefuel",
	prod_starter_pack = "StarterPack",
	prod_server_frenzy = "ServerFrenzy",
	pass_2x_rubble = "2xPass",
	prod_2x_30min_boost = "2x30MinBoost",
	rubble_pack_small = "RubblePackSmall",
	rubble_pack_medium = "RubblePackMedium",
	rubble_pack_large = "RubblePackLarge",
}

function Telemetry.funnelItemKey(itemId: string): string
	local key = Telemetry.MONETIZATION_FUNNEL_KEYS[itemId]
	if key ~= nil then
		return key
	end
	if string.sub(itemId, 1, 4) == "cos_" then
		return "Cosmetics"
	end
	return itemId
end

function Telemetry.logRobuxFunnel(player: Player?, step: string, itemId: string)
	if not Telemetry.isValidFunnelStep(step) then
		return
	end
	safeLog(player, Telemetry.EVENTS.ECONOMY_EVENT, 1, {
		action = "robux_funnel",
		step = step,
		itemId = itemId,
		itemKey = Telemetry.funnelItemKey(itemId),
	})
end

function Telemetry.logErrorBreadcrumb(player: Player?, operation: string, detail: string)
	safeLog(player, Telemetry.EVENTS.ERROR_BREADCRUMB, 1, {
		operation = operation,
		detail = detail,
	})
end

-- FP5 item 249: D1/D7 retention cohorts by first-run outcome. Each achieved
-- outcome logs as its own EconomyEvent row (action = "retention_cohort")
-- so Session Browser filters can slice D1/D7 by completed_run_1,
-- bought_upgrade_1, tried_race and tried_daily_course.
Telemetry.RETENTION_OUTCOMES = {
	"completed_run_1",
	"bought_upgrade_1",
	"tried_race",
	"tried_daily_course",
}

function Telemetry.isValidRetentionOutcome(outcome: string): boolean
	for _, valid in Telemetry.RETENTION_OUTCOMES do
		if valid == outcome then
			return true
		end
	end
	return false
end

function Telemetry.logRetentionOutcome(player: Player?, outcome: string)
	if not Telemetry.isValidRetentionOutcome(outcome) then
		return
	end
	safeLog(player, Telemetry.EVENTS.ECONOMY_EVENT, 1, {
		action = "retention_cohort",
		outcome = outcome,
	})
end

function Telemetry.logRetentionCohorts(player: Player?, outcomes: { string })
	for _, outcome in outcomes do
		Telemetry.logRetentionOutcome(player, outcome)
	end
end

--------------------------------------------------------------------------------
-- FP5 Section 14 (items 338-342): ServerHealth, first-run funnel,
-- Air-Brake/Fuel and Race adoption telemetry (buffered headless).
--------------------------------------------------------------------------------

-- Item 339: complete First-Run Funnel (AnalyticsService custom fields
-- on the EconomyEvent stream, action = "first_run_funnel").
Telemetry.FIRST_RUN_FUNNEL_STEPS = {
	"Joined",
	"StartedRun1",
	"HitFirstGlass",
	"FinishedRun1",
	"OpenedGarage",
	"BoughtUpgrade1",
	"StartedRun2",
}

function Telemetry.isValidFirstRunStep(step: string): boolean
	for _, valid in Telemetry.FIRST_RUN_FUNNEL_STEPS do
		if valid == step then
			return true
		end
	end
	return false
end

function Telemetry.logFirstRunFunnelStep(player: Player?, step: string)
	if not Telemetry.isValidFirstRunStep(step) then
		return
	end
	safeLog(player, Telemetry.EVENTS.ECONOMY_EVENT, 1, {
		action = "first_run_funnel",
		step = step,
	})
end

-- Item 338: ServerHealth heartbeat sampler. GameServer feeds every
-- Heartbeat dt; every interval it snapshots (players, avg frame ms,
-- awake parts) and logs one server_health breadcrumb.
export type HealthSampler = {
	frames: number,
	totalSeconds: number,
}

function Telemetry.newHealthSampler(): HealthSampler
	return { frames = 0, totalSeconds = 0 }
end

function Telemetry.sampleHealth(sampler: HealthSampler, dtSeconds: number): HealthSampler
	if type(dtSeconds) == "number" and dtSeconds == dtSeconds and dtSeconds > 0 then
		sampler.frames += 1
		sampler.totalSeconds += dtSeconds
	end
	return sampler
end

export type HealthSnapshot = {
	players: number,
	avgFrameMs: number,
	awakeParts: number,
	frames: number,
}

function Telemetry.healthSnapshot(
	sampler: HealthSampler,
	playerCount: number,
	awakeParts: number
): HealthSnapshot
	local avgMs = 0
	if sampler.frames > 0 then
		avgMs = (sampler.totalSeconds / sampler.frames) * 1000
	end
	local snap: HealthSnapshot = {
		players = math.max(0, math.floor(playerCount or 0)),
		avgFrameMs = avgMs,
		awakeParts = math.max(0, math.floor(awakeParts or 0)),
		frames = sampler.frames,
	}
	sampler.frames = 0
	sampler.totalSeconds = 0
	return snap
end

function Telemetry.logServerHealth(player: Player?, snap: HealthSnapshot)
	safeLog(player, Telemetry.EVENTS.ERROR_BREADCRUMB, math.floor(snap.avgFrameMs + 0.5), {
		operation = "server_health",
		detail = string.format(
			"players=%d avgFrameMs=%.2f awakeParts=%d frames=%d",
			snap.players,
			snap.avgFrameMs,
			snap.awakeParts,
			snap.frames
		),
		players = tostring(snap.players),
		avgFrameMs = string.format("%.2f", snap.avgFrameMs),
		awakeParts = tostring(snap.awakeParts),
	})
end

-- Item 340: Air-Brake & Fuel telemetry + run-end reason distribution
-- targets (~45% Fuel, ~40% Hull, ~15% Ground).
Telemetry.REASON_TARGETS = {
	fuel = 0.45,
	integrity = 0.40,
	ground = 0.15,
}

function Telemetry.reasonDistribution(counts: { [string]: number }): { [string]: number }
	local total = 0
	for _, n in counts do
		total += math.max(0, n or 0)
	end
	local out: { [string]: number } = { fuel = 0, integrity = 0, ground = 0, other = 0 }
	if total > 0 then
		out.fuel = math.max(0, counts.fuel or 0) / total
		out.integrity = math.max(0, counts.integrity or 0) / total
		out.ground = math.max(0, counts.ground or 0) / total
		out.other = math.max(
			0,
			total - (counts.fuel or 0) - (counts.integrity or 0) - (counts.ground or 0)
		) / total
	end
	return out
end

function Telemetry.meetsReasonTargets(counts: { [string]: number }, tolerance: number?): boolean
	local dist = Telemetry.reasonDistribution(counts)
	local tol = tolerance or 0.15
	return math.abs(dist.fuel - Telemetry.REASON_TARGETS.fuel) <= tol
		and math.abs(dist.integrity - Telemetry.REASON_TARGETS.integrity) <= tol
		and math.abs(dist.ground - Telemetry.REASON_TARGETS.ground) <= tol
end

function Telemetry.logAirBrakeFuelTelemetry(
	player: Player?,
	avgAirBrakeUsagePerRun: number,
	overheatCount: number,
	reason: string
)
	safeLog(player, Telemetry.EVENTS.ECONOMY_EVENT, math.floor(overheatCount), {
		action = "airbrake_fuel_telemetry",
		avgAirBrakeUsagePerRun = string.format("%.1f", avgAirBrakeUsagePerRun or 0),
		overheatCount = tostring(math.max(0, math.floor(overheatCount or 0))),
		reason = reason,
	})
end

-- Item 341: Race adoption counters + rates.
export type RaceTelemetry = {
	queueStarts: number,
	completions: number,
	botBackfilledStarts: number,
	rematchStarts: number,
}

function Telemetry.newRaceTelemetry(): RaceTelemetry
	return { queueStarts = 0, completions = 0, botBackfilledStarts = 0, rematchStarts = 0 }
end

function Telemetry.noteRaceQueueStart(state: RaceTelemetry, botBackfilled: boolean): RaceTelemetry
	state.queueStarts += 1
	if botBackfilled == true then
		state.botBackfilledStarts += 1
	end
	return state
end

function Telemetry.noteRaceCompletion(state: RaceTelemetry): RaceTelemetry
	state.completions += 1
	return state
end

function Telemetry.noteRaceRematch(state: RaceTelemetry): RaceTelemetry
	state.rematchStarts += 1
	return state
end

export type RaceAdoptionRates = {
	raceQueueStarts: number,
	raceCompletions: number,
	botBackfillRate: number,
	rematchRate: number,
	completionRate: number,
}

function Telemetry.raceAdoptionRates(state: RaceTelemetry): RaceAdoptionRates
	local starts = math.max(1, state.queueStarts)
	local completions = math.max(1, state.completions)
	return {
		raceQueueStarts = state.queueStarts,
		raceCompletions = state.completions,
		botBackfillRate = state.botBackfilledStarts / starts,
		rematchRate = state.rematchStarts / completions,
		completionRate = state.completions / starts,
	}
end

function Telemetry.logRaceAdoption(player: Player?, state: RaceTelemetry)
	local rates = Telemetry.raceAdoptionRates(state)
	safeLog(player, Telemetry.EVENTS.ECONOMY_EVENT, rates.raceCompletions, {
		action = "race_adoption",
		raceQueueStarts = tostring(rates.raceQueueStarts),
		raceCompletions = tostring(rates.raceCompletions),
		botBackfillRate = string.format("%.3f", rates.botBackfillRate),
		rematchRate = string.format("%.3f", rates.rematchRate),
		completionRate = string.format("%.3f", rates.completionRate),
	})
end

return Telemetry
