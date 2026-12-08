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
]]

local AnalyticsService = game:GetService("AnalyticsService")

local Telemetry = {}

Telemetry.EVENTS = {
	SESSION_START = "SessionStart",
	RUN_START = "RunStart",
	RUN_END = "RunEnd",
	ECONOMY_EVENT = "EconomyEvent",
	ERROR_BREADCRUMB = "ErrorBreadcrumb",
}

local function safeLog(
	player: Player?,
	eventName: string,
	value: number?,
	customFields: { [string]: any }?
)
	if player == nil then
		return
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, value or 1, customFields)
	end)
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

function Telemetry.logErrorBreadcrumb(player: Player?, operation: string, detail: string)
	safeLog(player, Telemetry.EVENTS.ERROR_BREADCRUMB, 1, {
		operation = operation,
		detail = detail,
	})
end

return Telemetry
