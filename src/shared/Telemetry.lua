--!strict
--[[
	Telemetry — shared Observability instrumentation floor (BRIEF §6.13).

	Emits the five standard AnalyticsService custom events so live sessions
	are filterable in the Session Browser:
	1. SessionStart
	2. ShotStart
	3. ShotEnd
	4. EconomyEvent
	5. ErrorBreadcrumb

	All calls are pcall-wrapped so headless Luau Execution tasks without a
	live Player or AnalyticsService session never error.
]]

local AnalyticsService = game:GetService("AnalyticsService")

local Telemetry = {}

Telemetry.EVENTS = {
	SESSION_START = "SessionStart",
	SHOT_START = "ShotStart",
	SHOT_END = "ShotEnd",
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
	districtId: string,
	projectileTier: number,
	launcherTier: number
)
	safeLog(player, Telemetry.EVENTS.SESSION_START, 1, {
		district = districtId,
		projectileTier = tostring(projectileTier),
		launcherTier = tostring(launcherTier),
	})
end

function Telemetry.logShotStart(
	player: Player?,
	seed: number,
	districtId: string,
	powerBand: number,
	projectileTier: number,
	launcherTier: number
)
	safeLog(player, Telemetry.EVENTS.SHOT_START, math.floor(powerBand), {
		seed = tostring(seed),
		district = districtId,
		projectileTier = tostring(projectileTier),
		launcherTier = tostring(launcherTier),
	})
end

function Telemetry.logShotEnd(
	player: Player?,
	reason: string,
	destructionPercent: number,
	rubblePaid: number,
	carryDistance: number
)
	safeLog(player, Telemetry.EVENTS.SHOT_END, math.floor(rubblePaid), {
		reason = reason,
		destructionPercent = string.format("%.1f", destructionPercent),
		carryDistance = string.format("%.1f", carryDistance),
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
