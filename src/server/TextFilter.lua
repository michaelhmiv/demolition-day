--!strict
--[[
	TextFilter — engine-facing TextService wrapper (server only, FP4 row 321).

	Every piece of user-entered text that is saved or shown to anyone runs
	through the pure TextSafety pre-filter first (charset, length, link
	block) and then through TextService:FilterStringAsync here. Filtering
	FAILS CLOSED: any TextService error or unexpected result shape rejects
	the text instead of letting unfiltered input through.

	Loadout names are shown to their owner in the Garage and to passengers
	of the shared hub boards, so the broadcast (PublicChat) context is used.
]]

local TextService = game:GetService("TextService")

local TextFilter = {}

local function coerceFilteredString(result: any, forBroadcast: boolean): string?
	if type(result) == "string" then
		return result
	end
	if result == nil then
		return nil
	end
	local anyResult: any = result
	local ok: boolean
	local filtered: any
	if forBroadcast then
		ok, filtered = pcall(function()
			return anyResult:GetNonChatStringForBroadcastAsync(Enum.TextFilterContext.PublicChat)
		end)
	else
		ok, filtered = pcall(function()
			return anyResult:GetChatForUserAsync(0)
		end)
	end
	if ok and type(filtered) == "string" then
		return filtered
	end
	return nil
end

-- Filter text authored by fromUserId for broadcast to other players.
-- Returns (ok, filteredText); ok=false means reject the text entirely.
function TextFilter.filterForBroadcast(fromUserId: number, text: string): (boolean, string)
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, fromUserId, Enum.TextFilterContext.PublicChat)
	end)
	if not ok then
		return false, ""
	end
	local filtered = coerceFilteredString(result, true)
	if filtered == nil then
		return false, ""
	end
	return true, filtered
end

-- Filter text authored by fromUserId for display to one recipient.
-- Returns (ok, filteredText); ok=false means reject the text entirely.
function TextFilter.filterForUser(
	fromUserId: number,
	recipientUserId: number,
	text: string
): (boolean, string)
	local ok, result = pcall(function()
		local filtered =
			TextService:FilterStringAsync(text, fromUserId, Enum.TextFilterContext.PrivateChat)
		local anyResult: any = filtered
		if type(filtered) == "string" then
			return filtered
		end
		return anyResult:GetChatForUserAsync(recipientUserId)
	end)
	if not ok or type(result) ~= "string" then
		return false, ""
	end
	return true, result
end

return TextFilter
