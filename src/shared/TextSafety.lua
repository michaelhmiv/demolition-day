--!strict
--[[
	TextSafety — pure user-entered-text safety logic for FP4 Section 11
	(row 321).

	Zero Roblox service dependencies so the exact same rules run in Lune
	specs, the in-engine SelfTest, and (via the server TextFilter wrapper)
	in front of TextService:FilterStringAsync:

	- Charset + length sanitizer for the only player-entered text in the
	  experience (loadout names; party/lobby membership is by UserId and
	  carries no free text).
	- External-link detector: URLs, bare domains and known shortener /
	  social-link hosts are rejected outright. The experience carries no
	  external links anywhere (category law).
	- Fail-closed contract: filterUserText returns ok=false with an empty
	  string whenever the input is not a string, contains a link, or
	  sanitizes to nothing. The engine TextService pass runs on top of
	  this in GameServer; either layer rejecting means the text is never
	  saved or shown.
]]

local TextSafety = {}

TextSafety.MAX_LENGTH = 18

local LINK_PATTERNS: { string } = {
	"http://",
	"https://",
	"://",
	"www.",
	".com",
	".net",
	".org",
	".gg",
	".io/",
	".xyz",
	".co/",
	"discord.gg",
	"discord.com",
	"t.me/",
	"bit.ly",
	"tinyurl",
	"roblox.com",
	"youtube.com",
	"youtu.be",
	"instagram.com",
	"tiktok.com",
	"twitter.com",
	"x.com/",
}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- True when a string smells like an external link: a scheme, a www host,
-- a bare domain suffix, or a known social/shortener host. Deliberately
-- over-broad for user-entered text (loadout names never need a dot).
function TextSafety.containsExternalLink(text: any): boolean
	if type(text) ~= "string" then
		return false
	end
	local lower = string.lower(text :: string)
	for _, pattern in LINK_PATTERNS do
		if string.find(lower, pattern, 1, true) ~= nil then
			return true
		end
	end
	return false
end
TextSafety.hasExternalLink = TextSafety.containsExternalLink

-- Charset sanitizer mirroring GarageLayout.sanitizeLoadoutName: letters,
-- digits, spaces, underscores and dashes only; trimmed, whitespace
-- collapsed, capped, uppercased. "" means invalid.
function TextSafety.sanitizeUserText(text: any, maxLength: number?): string
	if type(text) ~= "string" then
		return ""
	end
	local cap = TextSafety.MAX_LENGTH
	if isFiniteNumber(maxLength) and (maxLength :: number) > 0 then
		cap = math.floor(maxLength :: number)
	end
	local cleaned = string.gsub(text :: string, "[^%w _%-]", "")
	cleaned = string.gsub(cleaned, "^%s+", "")
	cleaned = string.gsub(cleaned, "%s+$", "")
	cleaned = string.gsub(cleaned, "%s+", " ")
	if #cleaned > cap then
		cleaned = string.sub(cleaned, 1, cap)
		cleaned = string.gsub(cleaned, "%s+$", "")
	end
	return string.upper(cleaned)
end

-- The pure pre-filter gate. Returns (ok, cleaned, reason): ok=false with
-- a reason of "wrong_type" | "external_link" | "empty_after_sanitize"
-- whenever the text must be rejected before it reaches TextService.
function TextSafety.filterUserText(text: any): (boolean, string, string)
	if type(text) ~= "string" then
		return false, "", "wrong_type"
	end
	if TextSafety.containsExternalLink(text) then
		return false, "", "external_link"
	end
	local cleaned = TextSafety.sanitizeUserText(text)
	if cleaned == "" then
		return false, "", "empty_after_sanitize"
	end
	if TextSafety.containsExternalLink(cleaned) then
		return false, "", "external_link"
	end
	return true, cleaned, "ok"
end

return TextSafety
