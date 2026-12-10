--!strict
--[[
	Monetization — pure server-authoritative receipt & pass processor for all
	BRIEF v2.1 §8 items, with full §9B.6 integrity guardrails:

	- Zero power items: no track levels, tiers, or permanent destruction power.
	- Receipt deduplication: replayed receipts ALWAYS pay 0 twice.
	- One-Time Starter Pack: blocks second purchase per account.
	- 2x This Run: idempotent per run, doubles last run's Rubble payout once.
	- Server-Wide 2x Rubble Frenzy: applies 2x cleanly to all active server
	  profiles for 15 minutes and expires on timer.
	- Emergency Refuel (Continue): max 1x/run, strictly rejected on Course of
	  the Day, marks run nonQualifying (suppresses PB/leaderboard writes).
	- Rotating Cosmetic Pedestals: deterministic Daily/Weekly rotation of 4
	  featured cosmetics (skins, trails, Shatter FX, Audio FX).
	- Dynamically Scaled Rubble Packs: scaled via MetaSystem.computeScaledRubblePack.
]]

local balance = require("./balance")
local CanyonGenerator = require("./CanyonGenerator")
local MetaSystem = require("./MetaSystem")
local RunCore = require("./RunCore")
local CosmeticShop = require("./CosmeticShop")

type RunState = RunCore.RunState

local Monetization = {}

export type ServerFrenzyState = {
	activeUntil: number,
	activatedByUserId: number?,
	activatedByName: string?,
}

export type ReceiptContext = {
	receiptId: string,
	itemId: string,
	now: number,
	profile: { [string]: any },
	activeRun: RunState?,
	lastRunPayout: number?,
	lastRunId: number?,
	frenzyState: ServerFrenzyState?,
	allActiveProfiles: { { [string]: any } }?,
	buyerUserId: number?,
	buyerName: string?,
}

export type ReceiptOutcome = {
	granted: boolean,
	reason: string,
	rubbleGranted: number,
	triggeredFrenzy: boolean,
	triggeredRefuel: boolean,
}

function Monetization.createFrenzyState(): ServerFrenzyState
	return {
		activeUntil = 0,
		activatedByUserId = nil,
		activatedByName = nil,
	}
end

function Monetization.isFrenzyActive(frenzy: ServerFrenzyState?, now: number): boolean
	return frenzy ~= nil and now < frenzy.activeUntil
end

function Monetization.hasActive2xRubble(profile: { [string]: any }, now: number): boolean
	if profile.Owns2xRubble == true then
		return true
	end
	local exp = (profile.Temp2xBoostExpiresAt :: number?) or 0
	return now < exp
end

-- Verifies BRIEF §5 L6 invariant: zero monetization items grant power.
function Monetization.verifyNoPowerCatalog(): boolean
	for _, item in balance.MONETIZATION do
		if item.grantsPower == true then
			return false
		end
	end
	return true
end

local function grantCosmetic(profile: { [string]: any }, slot: string?, cosmeticId: string?)
	if type(slot) ~= "string" or type(cosmeticId) ~= "string" then
		return
	end
	-- FP5 items 176-179: every slot (skin/trail/FX/audio/decal/wreck/pad/
	-- gate) grants through the single CosmeticShop owned-key mapping.
	CosmeticShop.grantCosmetic(profile, slot, cosmeticId)
end

-- Processes a developer product or gamepass grant with strict idempotency.
function Monetization.processReceipt(ctx: ReceiptContext): ReceiptOutcome
	local profile = ctx.profile
	if type(ctx.receiptId) ~= "string" or #ctx.receiptId == 0 then
		return {
			granted = false,
			reason = "invalid_receipt_id",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	local item = balance.MONETIZATION[ctx.itemId]
	if item == nil or item.grantsPower then
		return {
			granted = false,
			reason = "unknown_or_forbidden_item",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	if type(profile.ProcessedReceipts) ~= "table" then
		profile.ProcessedReceipts = {}
	end
	-- Idempotency check: replayed receipt NEVER grants twice (§9B.6)
	if profile.ProcessedReceipts[ctx.receiptId] == true then
		return {
			granted = false,
			reason = "already_processed",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	-- 1. Game Passes
	if ctx.itemId == "pass_2x_rubble" then
		profile.Owns2xRubble = true
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	elseif ctx.itemId == "pass_vip" then
		profile.OwnsVIP = true
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	elseif ctx.itemId == "pass_extra_loadouts" then
		profile.OwnsExtraLoadouts = true
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	-- 2. One-Time Starter Pack (strictly 1x/account per §8 & §9B.6)
	if ctx.itemId == "prod_starter_pack" then
		if profile.StarterPackClaimed == true then
			return {
				granted = false,
				reason = "starter_pack_already_claimed",
				rubbleGranted = 0,
				triggeredFrenzy = false,
				triggeredRefuel = false,
			}
		end
		profile.StarterPackClaimed = true
		grantCosmetic(profile, "skin", balance.STARTER_PACK.SKIN_ID)
		grantCosmetic(profile, "trail", balance.STARTER_PACK.TRAIL_ID)
		local boostEnd = math.max(ctx.now, (profile.Temp2xBoostExpiresAt :: number?) or 0)
			+ balance.STARTER_PACK.BOOST_DURATION_SECONDS
		profile.Temp2xBoostExpiresAt = boostEnd
		local bonus = balance.STARTER_PACK.STARTER_RUBBLE_BONUS
		profile.Rubble = math.floor((profile.Rubble or 0) + bonus)
		profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + bonus)
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = bonus,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	-- 3. 2x This Run (impulse on standout runs; idempotent per run)
	if ctx.itemId == "prod_2x_this_run" then
		local payout = math.max(0, math.floor((ctx.lastRunPayout :: number?) or 0))
		if payout <= 0 then
			return {
				granted = false,
				reason = "no_eligible_run_payout",
				rubbleGranted = 0,
				triggeredFrenzy = false,
				triggeredRefuel = false,
			}
		end
		local runKey = "double_run_" .. tostring(ctx.lastRunId or 0)
		if profile.ProcessedReceipts[runKey] == true then
			return {
				granted = false,
				reason = "run_already_doubled",
				rubbleGranted = 0,
				triggeredFrenzy = false,
				triggeredRefuel = false,
			}
		end
		profile.ProcessedReceipts[runKey] = true
		profile.ProcessedReceipts[ctx.receiptId] = true
		profile.Rubble = math.floor((profile.Rubble or 0) + payout)
		profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + payout)
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = payout,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	-- 4. Server-Wide 2x Rubble Frenzy (15 minutes for all active server profiles)
	if ctx.itemId == "prod_server_frenzy" then
		if ctx.frenzyState ~= nil then
			local base = math.max(ctx.now, ctx.frenzyState.activeUntil)
			ctx.frenzyState.activeUntil = base + balance.SERVER_FRENZY.DURATION_SECONDS
			ctx.frenzyState.activatedByUserId = ctx.buyerUserId
			ctx.frenzyState.activatedByName = ctx.buyerName
		end
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = 0,
			triggeredFrenzy = true,
			triggeredRefuel = false,
		}
	end

	-- 5. Guarded Emergency Refuel (1x/run, disabled on CotD, nonQualifying = true)
	if ctx.itemId == "prod_emergency_refuel" then
		if ctx.activeRun == nil then
			return {
				granted = false,
				reason = "no_active_run",
				rubbleGranted = 0,
				triggeredFrenzy = false,
				triggeredRefuel = false,
			}
		end
		local ok, reason = RunCore.tryEmergencyRefuel(ctx.activeRun)
		if not ok then
			return {
				granted = false,
				reason = reason,
				rubbleGranted = 0,
				triggeredFrenzy = false,
				triggeredRefuel = false,
			}
		end
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = true,
		}
	end

	-- 6. Cosmetics (Skins, Trails, Shatter FX, Audio FX + FP5 decal /
	-- wreck / launch-pad / gate-style slots)
	if item.category == "cosmetic" then
		grantCosmetic(profile, item.cosmeticSlot, item.cosmeticId)
		CosmeticShop.evaluateCollectionMilestones(profile)
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	-- FP5 item 191: Daily Pedestal Combo Bundle (-20%): grants all three
	-- bundled cosmetics once per receipt; replay never re-grants.
	if ctx.itemId == CosmeticShop.COMBO_BUNDLE.id then
		for _, bundleItemId in CosmeticShop.COMBO_BUNDLE.itemIds do
			local bundleItem = balance.MONETIZATION[bundleItemId]
			if bundleItem ~= nil then
				grantCosmetic(profile, bundleItem.cosmeticSlot, bundleItem.cosmeticId)
			end
		end
		CosmeticShop.evaluateCollectionMilestones(profile)
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	-- 7. Dynamically Scaled Rubble Packs
	if item.category == "rubble_pack" then
		local amount = MetaSystem.computeScaledRubblePack(profile, ctx.itemId)
		profile.Rubble = math.floor((profile.Rubble or 0) + amount)
		profile.LifetimeRubbleEarned = math.floor((profile.LifetimeRubbleEarned or 0) + amount)
		profile.ProcessedReceipts[ctx.receiptId] = true
		return {
			granted = true,
			reason = "ok",
			rubbleGranted = amount,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end

	return {
		granted = false,
		reason = "unhandled_item",
		rubbleGranted = 0,
		triggeredFrenzy = false,
		triggeredRefuel = false,
	}
end

-- Deterministic rotating Hub Cosmetic Pedestal selection (4 featured items per UTC day).
function Monetization.getFeaturedPedestalItems(utcDate: string): { balance.MonetizationItem }
	local cosmetics: { balance.MonetizationItem } = {}
	for _, item in balance.MONETIZATION do
		if item.category == "cosmetic" then
			table.insert(cosmetics, item)
		end
	end
	table.sort(cosmetics, function(a, b)
		return a.id < b.id
	end)

	local seed = CanyonGenerator.dailySeedForDate("pedestals_" .. utcDate)
	local rng = CanyonGenerator.createRng(seed)
	for i = #cosmetics, 2, -1 do
		local j = CanyonGenerator.nextInt(rng, 1, i)
		cosmetics[i], cosmetics[j] = cosmetics[j], cosmetics[i]
	end

	local featured: { balance.MonetizationItem } = {}
	for i = 1, math.min(4, #cosmetics) do
		table.insert(featured, cosmetics[i])
	end
	return featured
end

return Monetization
