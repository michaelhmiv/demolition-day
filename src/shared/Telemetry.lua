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
	event kinds actually fire. In the live place the buffer stays empty.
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

local function safeLog(
	player: Player?,
	eventName: string,
	value: number?,
	customFields: { [string]: any }?
)
	if AnalyticsService == nil then
		-- Headless (Lune): buffer so specs can verify firing (row 324).
		if #buffered >= 500 then
			table.remove(buffered, 1)
		end
		table.insert(buffered, {
			eventName = eventName,
			value = value or 1,
			customFields = customFields or {},
		})
		return
	end
	if player == nil then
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
	isCotD: boolean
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

function Telemetry.logRobuxFunnel(player: Player?, step: string, itemId: string)
	if not Telemetry.isValidFunnelStep(step) then
		return
	end
	safeLog(player, Telemetry.EVENTS.ECONOMY_EVENT, 1, {
		action = "robux_funnel",
		step = step,
		itemId = itemId,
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

return Telemetry
