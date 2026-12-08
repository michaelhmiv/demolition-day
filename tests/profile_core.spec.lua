--!nonstrict

local ProfileCore = require("../src/server/Data/ProfileCore")

return {
	{
		name = "fresh claim creates schema v3 profile with 3 Contracts and 2 Loadouts",
		run = function()
			local rec, data = ProfileCore.claim(nil, "sess-1", 1000)
			assert(rec ~= nil and data ~= nil, "fresh claim must succeed")
			assert(rec.schema == 3, "expected schema v3")
			assert(data.Rubble == 0, "expected 0 Rubble")
			assert(data.HasCompletedFirstRun == false, "fresh profile must get teaching stretch")
			assert(#data.ActiveContracts == 3, "must have 3 active Contracts")
			assert(#data.BuildLoadouts == 2, "must have 2 free Build Loadouts")
		end,
	},
	{
		name = "v5 (schema v2) -> v2.1 (schema v3) migration preserves Rubble, CONDEMN, cosmetics & refunds tiers",
		run = function()
			local v5Fixture = {
				schema = 2,
				lock = nil,
				data = {
					Rubble = 400,
					ProjectileTier = 3,
					LauncherTier = 2,
					CondemnLevel = 2,
					CondemnMultiplier = 1.5,
					OwnedSkins = { gold = true },
					EquippedSkin = "gold",
					OwnedTrails = { flame = true },
					BestDistance = 980,
					BestShotDestruction = 1500,
					LifetimeShots = 14,
					Owns2xRubble = true,
				},
			}
			local rec, data = ProfileCore.claim(v5Fixture, "sess-mig", 2000)
			assert(rec ~= nil and data ~= nil, "migration claim failed")
			assert(rec.schema == 3, "migrated schema must be 3")
			-- Refund: ((3-1) + (2-1)) * 75 = 225 -> 400 + 225 = 625
			assert(
				data.Rubble == 625,
				"expected 625 Rubble after v5 tier refund, got " .. tostring(data.Rubble)
			)
			assert(
				data.CondemnLevel == 2 and data.CondemnMultiplier == 1.5,
				"CONDEMN must be preserved"
			)
			assert(data.OwnedSkins.gold == true, "OwnedSkins must be preserved")
			assert(data.Owns2xRubble == true, "Owns2xRubble must be preserved")
			assert(data.BestDistance == 980, "BestDistance must be preserved")
			assert(
				data.HasCompletedFirstRun == true,
				"returning v5 player must skip teaching stretch"
			)
			assert(
				data.ProjectileTier == nil and data.LauncherTier == nil,
				"obsolete v5 keys must be removed"
			)
		end,
	},
	{
		name = "repair and sanitize strip NaN and infinity",
		run = function()
			local dirty = ProfileCore.defaultData()
			dirty.Rubble = 0 / 0
			dirty.BestDistance = math.huge
			ProfileCore.repair(dirty)
			assert(dirty.Rubble == 0, "NaN Rubble must repair to 0")
			assert(dirty.BestDistance == 0, "Inf BestDistance must repair to 0")
			local cleaned = ProfileCore.sanitize({ ok = 42, bad = 0 / 0, inf = math.huge })
			assert(
				cleaned.ok == 42 and cleaned.bad == nil and cleaned.inf == nil,
				"sanitize must drop NaN/inf"
			)
		end,
	},
	{
		name = "active foreign lease denies claim until expired",
		run = function()
			local rec = ProfileCore.claim(nil, "server-A", 1000)
			local denied = ProfileCore.claim(rec, "server-B", 1100)
			assert(denied == nil, "active foreign lease must deny")
			local allowed = ProfileCore.claim(rec, "server-B", 1000 + ProfileCore.LEASE_SECONDS + 1)
			assert(allowed ~= nil, "expired lease must allow claim")
		end,
	},
}
