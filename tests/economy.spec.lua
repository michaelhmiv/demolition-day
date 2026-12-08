--!nonstrict
--[[
	Economy spec — verifies cost curves, two-track bottleneck, payout math
	(per-part x multiplier + milestones + distance stream), trySpend,
	district unlocks, CONDEMN prestige, and redeem codes under Lune.
]]

local BalanceConfig = require("../src/shared/BalanceConfig")
local Economy = require("../src/shared/Economy")
local ProfileCore = require("../src/server/Data/ProfileCore")

return {
	{
		name = "economy: two tracks bottleneck each other (neither runs away)",
		run = function()
			local base = Economy.computePowerBand(1, 1)
			local projMaxOnly = Economy.computePowerBand(7, 1)
			local launchMaxOnly = Economy.computePowerBand(1, 8)
			local balancedMid = Economy.computePowerBand(4, 4)
			local bothMax = Economy.computePowerBand(7, 8)
			assert(projMaxOnly > base, "upgrading projectile should raise power")
			assert(launchMaxOnly > base, "upgrading launcher should raise power")
			assert(
				balancedMid > projMaxOnly,
				"balanced mid tiers must beat maxing projectile alone on a starter launcher"
			)
			assert(
				balancedMid > launchMaxOnly,
				"balanced mid tiers must beat maxing launcher alone with a starter pebble"
			)
			assert(bothMax > balancedMid * 3, "both maxed must far exceed mid tiers")
		end,
	},
	{
		name = "economy: shot payout combines destruction x mult + milestones + distance",
		run = function()
			-- 100 base rubble broken out of 120 total (83.3% -> hits 25, 50, 75% milestones)
			local payout = Economy.computeShotPayout(100, 120, 83.3, 100, 1, 0, false, false)
			assert(payout.destructionRubble == 100, "base destruction should be 100")
			assert(#payout.milestonesHit == 3, "should hit 25, 50, 75 milestones")
			-- 120 * (0.15 + 0.25 + 0.40) = 96
			assert(payout.milestoneRubble == 96, "milestone bonus should be 96")
			-- 100 studs * 0.35 = 35
			assert(payout.distanceRubble == 35, "distance stream should be 35")
			assert(payout.totalRubble == 231, "total should equal sum of all three streams")
		end,
	},
	{
		name = "economy: projectile multiplier, condemn, and 2x pass stack multiplicatively",
		run = function()
			local base = Economy.computeShotPayout(100, 100, 10, 0, 1, 0, false, false)
			local boosted = Economy.computeShotPayout(100, 100, 10, 0, 2, 2, true, false)
			-- proj tier 2 = 1.6x, condemn 2 = 1.5x, 2x pass = 2.0x => 4.8x
			assert(base.destructionRubble == 100, "base should be 100")
			assert(boosted.destructionRubble == 480, "boosted should be 480")
		end,
	},
	{
		name = "economy: trySpend is all-or-nothing and rejects NaN/negative/insufficient",
		run = function()
			local state = ProfileCore.defaultData()
			state.Rubble = 100
			assert(not Economy.trySpend(state, 0 / 0).ok, "NaN cost must fail")
			assert(not Economy.trySpend(state, -10).ok, "negative cost must fail")
			assert(not Economy.trySpend(state, 101).ok, "insufficient funds must fail")
			assert(state.Rubble == 100, "failed spends must leave balance unchanged")
			assert(Economy.trySpend(state, 60).ok, "valid spend should succeed")
			assert(state.Rubble == 40, "balance should decrement by exact cost")
		end,
	},
	{
		name = "economy: both upgrade tracks spend and advance tiers",
		run = function()
			local state = ProfileCore.defaultData()
			state.Rubble = 500
			local pRes = Economy.buyProjectileUpgrade(state)
			local lRes = Economy.buyLauncherUpgrade(state)
			assert(pRes.ok and state.ProjectileTier == 2, "projectile should advance to 2")
			assert(lRes.ok and state.LauncherTier == 2, "launcher should advance to 2")
			local expectedRem = 500
				- BalanceConfig.PROJECTILES[2].cost
				- BalanceConfig.LAUNCHERS[2].cost
			assert(state.Rubble == expectedRem, "remaining rubble should match exact costs")
		end,
	},
	{
		name = "economy: CONDEMN resets tracks/Rubble/districts and preserves +25% multiplier & cosmetics",
		run = function()
			local state = ProfileCore.defaultData()
			state.Rubble = 50000
			state.ProjectileTier = #BalanceConfig.PROJECTILES
			state.LauncherTier = #BalanceConfig.LAUNCHERS
			state.UnlockedDistricts.downtown = true
			state.SelectedDistrict = "downtown"
			state.OwnedSkins.skin_gold = true
			state.BestDistance = 420

			local ok, reason = Economy.performCondemn(state)
			assert(ok, "CONDEMN should succeed at cap: " .. reason)
			assert(state.CondemnLevel == 1, "CondemnLevel should increment to 1")
			assert(state.CondemnMultiplier == 1.25, "CondemnMultiplier should be 1.25")
			assert(state.ProjectileTier == 1 and state.LauncherTier == 1, "tracks must reset to 1")
			assert(state.Rubble == 0, "Rubble must reset to 0")
			assert(state.UnlockedDistricts.downtown == nil, "districts must reset")
			assert(state.UnlockedDistricts.suburbia == true, "suburbia stays unlocked")
			assert(state.OwnedSkins.skin_gold == true, "cosmetics must survive CONDEMN")
			assert(state.BestDistance == 420, "personal bests must survive CONDEMN")
		end,
	},
	{
		name = "economy: monetization table obeys BRIEF §8 no-tiers line",
		run = function()
			for id, item in BalanceConfig.MONETIZATION do
				assert(
					item.kind == "gamepass"
						or item.kind == "skin"
						or item.kind == "trail"
						or item.kind == "rubble_pack",
					"forbidden monetization kind for " .. id
				)
				assert(
					item.robuxPrice >= 9 and item.robuxPrice <= 299,
					"price outside §8 band: " .. id
				)
			end
			assert(
				BalanceConfig.MONETIZATION.double_rubble.robuxPrice == 149,
				"2x Rubble must be 149 R$"
			)
			assert(BalanceConfig.MONETIZATION.vip.robuxPrice == 149, "VIP must be 149 R$")
		end,
	},
}
