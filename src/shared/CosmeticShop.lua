--!strict
--[[
	CosmeticShop — pure shared rules for the Cosmetic Shop, previews &
	retention meta (Fix Pass 4 §7, rows 191-215).

	Zero Roblox service dependencies so the same numbers the HubSurface
	shop lays out with can be asserted in Lune specs and the in-engine
	SelfTest:

	- Rows 191/192: spinning 3D row thumbnails + a solved preview camera
	  (entire rocket fits, studio 3-point lighting, drag-to-spin).
	- Row 193: animated preview specs per slot (trail loop, 1.5s shatter
	  loop, audio PLAY SOUND).
	- Row 194: 2-column scrollable grid metrics (4+ cosmetics at a glance).
	- Rows 195-198: skin / trail / shatter-FX / audio visual descriptors
	  (materials, ribbon colors, burst words, horn pitches).
	- Row 199: rarity tiers with matching border colors.
	- Row 200: OWNED / EQUIPPED shop filters.
	- Row 203: free milestone cosmetics mapped to their milestone rungs.
	- Row 205: daily contract reroll budget readout.
	- Row 206: contract streak crate bonus readout.
	- Row 207: Daily Course seed label for the dedicated pre-launch modal.
	- Row 209: Badges / Achievements progress derived from profile fields.
	- Row 210: one LIMITED/FEATURED cosmetic rotating weekly.
	- Row 211: try-before-you-buy 1-run trial (once per UTC day, featured
	  pedestal items only; equip is swapped in and restored at settle).
	- Row 212: Robux price sweet-spot bands per cosmetic slot.
	- Row 213: NEW! badge for pre-built Live-Ops pack cosmetics.
	- Row 214: every skin preserves all 4 tracks' morphed fittings.
	- Row 215: gift eligibility for cosmetics (style only, zero power).
]]

local balance = require("./balance")

local CosmeticShop = {}

--------------------------------------------------------------------------------
-- Row 199: Rarity tiers (RARE blue, EPIC purple, LEGENDARY gold, MYTHIC rainbow)
--------------------------------------------------------------------------------
export type RarityDef = {
	id: string,
	label: string,
	rgb: { number },
	strokeThickness: number,
	rainbow: boolean,
}

CosmeticShop.RARITIES = {
	rare = {
		id = "rare",
		label = "RARE",
		rgb = { 56, 169, 255 },
		strokeThickness = 1.5,
		rainbow = false,
	},
	epic = {
		id = "epic",
		label = "EPIC",
		rgb = { 192, 118, 255 },
		strokeThickness = 2,
		rainbow = false,
	},
	legendary = {
		id = "legendary",
		label = "LEGENDARY",
		rgb = { 252, 212, 44 },
		strokeThickness = 2.5,
		rainbow = false,
	},
	mythic = {
		id = "mythic",
		label = "MYTHIC",
		rgb = { 255, 105, 180 },
		strokeThickness = 3,
		rainbow = true,
	},
}

-- Rarity for a catalog item: the explicit balance rarity wins; otherwise
-- fall back to the legacy price bands so third-party items stay sane.
function CosmeticShop.rarityForItem(item: balance.MonetizationItem): RarityDef
	if type(item.rarity) == "string" then
		local def = CosmeticShop.RARITIES[item.rarity]
		if def ~= nil then
			return def
		end
	end
	if item.priceRobux >= 200 then
		return CosmeticShop.RARITIES.legendary
	elseif item.priceRobux >= 100 then
		return CosmeticShop.RARITIES.epic
	end
	return CosmeticShop.RARITIES.rare
end

--------------------------------------------------------------------------------
-- Catalog helpers (rows 195-198, 212)
--------------------------------------------------------------------------------
function CosmeticShop.cosmeticsInSlot(slot: string): { balance.MonetizationItem }
	local out: { balance.MonetizationItem } = {}
	for _, item in balance.MONETIZATION do
		if item.category == "cosmetic" and item.cosmeticSlot == slot then
			table.insert(out, item)
		end
	end
	table.sort(out, function(a, b)
		if a.priceRobux ~= b.priceRobux then
			return a.priceRobux < b.priceRobux
		end
		return a.name < b.name
	end)
	return out
end

function CosmeticShop.countCosmeticsInSlot(slot: string): number
	return #CosmeticShop.cosmeticsInSlot(slot)
end

function CosmeticShop.itemById(itemId: string): balance.MonetizationItem?
	return balance.MONETIZATION[itemId]
end

-- Row 212: Robux sweet-spot bands per slot (inclusive).
CosmeticShop.PRICE_BANDS = {
	skin = { 49, 299 },
	trail = { 49, 199 },
	shatter_fx = { 49, 199 },
	audio_fx = { 29, 79 },
}

function CosmeticShop.priceInSweetSpot(item: balance.MonetizationItem): boolean
	if item.category ~= "cosmetic" then
		return true
	end
	local slot = item.cosmeticSlot or ""
	local band = CosmeticShop.PRICE_BANDS[slot]
	if band == nil then
		return false
	end
	return item.priceRobux >= band[1] and item.priceRobux <= band[2]
end
local function stringHash(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

-- Row 210: exactly one LIMITED/FEATURED cosmetic per week (deterministic
-- per weekKey, e.g. an ISO week string the client derives from os.time()).
function CosmeticShop.featuredLimitedItemId(weekKey: string): string
	local all: { balance.MonetizationItem } = {}
	for _, item in balance.MONETIZATION do
		if item.category == "cosmetic" then
			table.insert(all, item)
		end
	end
	table.sort(all, function(a, b)
		return a.id < b.id
	end)
	if #all == 0 then
		return ""
	end
	return all[(stringHash("featured_week_" .. weekKey) % #all) + 1].id
end

function CosmeticShop.isFeaturedLimited(itemId: string, weekKey: string): boolean
	return itemId ~= "" and CosmeticShop.featuredLimitedItemId(weekKey) == itemId
end

-- Row 213: NEW! badge for cosmetics shipping in a pre-built Live-Ops pack
-- (balance.LIVE_OPS_UPDATES cosmeticIds).
function CosmeticShop.isNewLiveOpsItem(itemId: string): boolean
	for _, update in balance.LIVE_OPS_UPDATES do
		for _, cid in update.cosmeticIds do
			if cid == itemId then
				return true
			end
		end
	end
	return false
end
-- Row 200: ownership / equip key mapping + shop filters.
function CosmeticShop.ownedKeyForSlot(slot: string): string?
	if slot == "skin" then
		return "OwnedSkins"
	elseif slot == "trail" then
		return "OwnedTrails"
	elseif slot == "shatter_fx" then
		return "OwnedShatterFX"
	elseif slot == "audio_fx" then
		return "OwnedAudioFX"
	end
	return nil
end

function CosmeticShop.equipKeyForSlot(slot: string): string?
	if slot == "skin" then
		return "EquippedSkin"
	elseif slot == "trail" then
		return "EquippedTrail"
	elseif slot == "shatter_fx" then
		return "EquippedShatterFX"
	elseif slot == "audio_fx" then
		return "EquippedAudioFX"
	end
	return nil
end

function CosmeticShop.isOwned(profile: { [string]: any }, slot: string, cosmeticId: string): boolean
	if cosmeticId == "" then
		return false
	end
	local key = CosmeticShop.ownedKeyForSlot(slot)
	if key == nil then
		return false
	end
	local tbl = profile[key]
	return type(tbl) == "table" and tbl[cosmeticId] == true
end

function CosmeticShop.isEquipped(
	profile: { [string]: any },
	slot: string,
	cosmeticId: string
): boolean
	if cosmeticId == "" then
		return false
	end
	local key = CosmeticShop.equipKeyForSlot(slot)
	return key ~= nil and profile[key] == cosmeticId
end

export type CosmeticFilterMode = "all" | "owned" | "equipped"

function CosmeticShop.filterCosmetics(
	items: { balance.MonetizationItem },
	profile: { [string]: any },
	mode: CosmeticFilterMode
): { balance.MonetizationItem }
	local out: { balance.MonetizationItem } = {}
	for _, item in items do
		local slot = item.cosmeticSlot or ""
		local cid = item.cosmeticId or ""
		local keep = mode == "all"
			or (mode == "owned" and CosmeticShop.isOwned(profile, slot, cid))
			or (mode == "equipped" and CosmeticShop.isEquipped(profile, slot, cid))
		if keep then
			table.insert(out, item)
		end
	end
	return out
end

-- Row 215: a cosmetic may be offered as a gift (style only, zero power).
-- The actual purchase prompt goes through UiTheme.promptGiftMonetizationItem
-- and stays a clean Coming Soon state while productId == 0 (row 13b).
function CosmeticShop.isGiftable(item: balance.MonetizationItem): boolean
	return item.category == "cosmetic" and item.grantsPower == false
end
--------------------------------------------------------------------------------
-- Rows 191/192: preview camera + studio lights + spinning thumbnails
--------------------------------------------------------------------------------
CosmeticShop.PREVIEW_FOV = 38
CosmeticShop.PREVIEW_FILL_FRACTION = 0.72
-- Upright median-preset chassis extent (nose tip to nozzle) in studs.
CosmeticShop.PREVIEW_ROCKET_HEIGHT_STUDS = 11.5

export type PreviewCameraSpec = {
	fov: number,
	distance: number,
	camY: number,
	lookY: number,
	heightStuds: number,
	fillFraction: number,
	visibleHeightStuds: number,
}

function CosmeticShop.previewCamera(): PreviewCameraSpec
	local h = CosmeticShop.PREVIEW_ROCKET_HEIGHT_STUDS
	local halfTan = math.tan(math.rad(CosmeticShop.PREVIEW_FOV / 2))
	local dist = (h / 2) / halfTan / CosmeticShop.PREVIEW_FILL_FRACTION
	return {
		fov = CosmeticShop.PREVIEW_FOV,
		distance = dist,
		camY = 1.2,
		lookY = 0,
		heightStuds = h,
		fillFraction = CosmeticShop.PREVIEW_FILL_FRACTION,
		visibleHeightStuds = 2 * dist * halfTan,
	}
end

export type PreviewLightDef = {
	name: string,
	x: number,
	y: number,
	z: number,
	r: number,
	g: number,
	b: number,
	brightness: number,
	rangeStuds: number,
}

-- Row 192: studio 3-point rig inside every preview ViewportFrame.
CosmeticShop.PREVIEW_STUDIO_LIGHTS = {
	{
		name = "PreviewKey",
		x = 6,
		y = 7,
		z = 8,
		r = 255,
		g = 240,
		b = 214,
		brightness = 1.6,
		rangeStuds = 30,
	},
	{
		name = "PreviewFill",
		x = -7,
		y = 3,
		z = 6,
		r = 170,
		g = 205,
		b = 255,
		brightness = 1.0,
		rangeStuds = 30,
	},
	{
		name = "PreviewRim",
		x = 0,
		y = 5,
		z = -8,
		r = 56,
		g = 224,
		b = 255,
		brightness = 1.3,
		rangeStuds = 30,
	},
}
--------------------------------------------------------------------------------
-- Row 193: animated preview specs per slot
--------------------------------------------------------------------------------
export type PreviewAnimationSpec = {
	kind: string,
	loopSeconds: number,
	trailRadiusStuds: number,
	trailBankDegrees: number,
	shatterWord: string,
	playSoundButton: boolean,
	spinRadiansPerSecond: number,
}

function CosmeticShop.previewAnimation(slot: string, cosmeticId: string): PreviewAnimationSpec
	if slot == "trail" then
		return {
			kind = "trail_loop",
			loopSeconds = 3.0,
			trailRadiusStuds = 3.5,
			trailBankDegrees = 28,
			shatterWord = "",
			playSoundButton = false,
			spinRadiansPerSecond = 0,
		}
	elseif slot == "shatter_fx" then
		local vis = CosmeticShop.shatterVisual(cosmeticId)
		return {
			kind = "shatter_loop",
			loopSeconds = 1.5,
			trailRadiusStuds = 0,
			trailBankDegrees = 0,
			shatterWord = vis.word,
			playSoundButton = true,
			spinRadiansPerSecond = 0,
		}
	elseif slot == "audio_fx" then
		return {
			kind = "audio_play",
			loopSeconds = 0,
			trailRadiusStuds = 0,
			trailBankDegrees = 0,
			shatterWord = "",
			playSoundButton = true,
			spinRadiansPerSecond = 0.9,
		}
	end
	return {
		kind = "spin",
		loopSeconds = 0,
		trailRadiusStuds = 0,
		trailBankDegrees = 0,
		shatterWord = "",
		playSoundButton = false,
		spinRadiansPerSecond = 0.9,
	}
end

--------------------------------------------------------------------------------
-- Row 194: 2-column scrollable cosmetic grid
--------------------------------------------------------------------------------
CosmeticShop.GRID_COLUMNS = 2
CosmeticShop.GRID_CARD_HEIGHT_PX = 132
CosmeticShop.GRID_CARD_GAP_PX = 8

function CosmeticShop.gridRows(itemCount: number): number
	if itemCount <= 1 then
		return 0
	end
	return math.ceil(itemCount / CosmeticShop.GRID_COLUMNS)
end

function CosmeticShop.gridContentHeightPx(itemCount: number): number
	local rows = CosmeticShop.gridRows(itemCount)
	if rows == 0 then
		return 0
	end
	return rows * CosmeticShop.GRID_CARD_HEIGHT_PX + (rows - 1) * CosmeticShop.GRID_CARD_GAP_PX
end

function CosmeticShop.gridVisibleCount(containerHeightPx: number): number
	local perRow = CosmeticShop.GRID_CARD_HEIGHT_PX + CosmeticShop.GRID_CARD_GAP_PX
	local rows =
		math.floor((math.max(0, containerHeightPx) + CosmeticShop.GRID_CARD_GAP_PX) / perRow)
	return rows * CosmeticShop.GRID_COLUMNS
end
--------------------------------------------------------------------------------
-- Rows 195/214: skin visuals. Every skin is a palette/material/decal layer
-- over the SAME modular chassis: fittings are never skipped (row 214).
--------------------------------------------------------------------------------
CosmeticShop.SKIN_FITTINGS = {
	"engine_boosters",
	"hull_armor",
	"warhead_fins",
	"guidance_stabilizers",
	"nose_cone",
	"thruster_bell",
}

export type SkinVisualDef = {
	bodyRgb: { number },
	material: string,
	accentRgb: { number },
	decal: string,
	preservesFittings: boolean,
	fittings: { string },
}

local function skinVisual(
	body: { number },
	material: string,
	accent: { number },
	decal: string
): SkinVisualDef
	return {
		bodyRgb = body,
		material = material,
		accentRgb = accent,
		decal = decal,
		preservesFittings = true,
		fittings = CosmeticShop.SKIN_FITTINGS,
	}
end

CosmeticShop.SKIN_VISUALS = {
	hazard_stripe = skinVisual({ 246, 184, 24 }, "SmoothPlastic", { 24, 26, 32 }, "hazard_bands"),
	gold = skinVisual({ 246, 198, 42 }, "Metal", { 255, 245, 200 }, "gold_trim"),
	chrome = skinVisual({ 220, 230, 242 }, "Metal", { 56, 208, 255 }, "chrome_stripe"),
	chrome_stealth = skinVisual({ 38, 44, 54 }, "Metal", { 56, 224, 255 }, "stealth_panels"),
	magma_lava = skinVisual({ 92, 30, 18 }, "Neon", { 255, 122, 26 }, "magma_cracks"),
	cyber_neon = skinVisual({ 24, 26, 44 }, "Metal", { 255, 45, 170 }, "neon_grid_rings"),
	shark_mouth = skinVisual({ 120, 165, 190 }, "SmoothPlastic", { 220, 40, 48 }, "shark_mouth"),
	daily_apex_carbon = skinVisual({ 34, 38, 48 }, "Metal", { 252, 212, 44 }, "carbon_trim"),
	condemn_crimson = skinVisual({ 168, 26, 54 }, "Metal", { 252, 212, 44 }, "condemn_trim"),
	milestone_pilot = skinVisual({ 58, 140, 220 }, "Metal", { 255, 245, 200 }, "pilot_roundel"),
	milestone_ace = skinVisual({ 240, 120, 40 }, "Metal", { 24, 26, 32 }, "ace_stripe"),
	apex_legend = skinVisual({ 232, 238, 248 }, "Metal", { 252, 212, 44 }, "apex_trim"),
}

function CosmeticShop.skinVisual(skinId: string): SkinVisualDef?
	return CosmeticShop.SKIN_VISUALS[skinId]
end

function CosmeticShop.skinPreservesFittings(skinId: string): boolean
	local vis = CosmeticShop.SKIN_VISUALS[skinId]
	if vis == nil then
		return true
	end
	return vis.preservesFittings == true and #vis.fittings >= 4
end
--------------------------------------------------------------------------------
-- Row 196: layered trail visuals (ribbon keypoint colors + emitter tint)
--------------------------------------------------------------------------------
export type TrailVisualDef = {
	colorsRgb: { { number } },
	emitterRgb: { number },
	ribbonLifetimeSeconds: number,
	particleRate: number,
}

local function trailVisual(
	colors: { { number } },
	emitter: { number },
	lifetime: number,
	rate: number
): TrailVisualDef
	return {
		colorsRgb = colors,
		emitterRgb = emitter,
		ribbonLifetimeSeconds = lifetime,
		particleRate = rate,
	}
end

CosmeticShop.TRAIL_VISUALS = {
	flame = trailVisual(
		{ { 255, 224, 128 }, { 246, 118, 24 }, { 232, 54, 68 } },
		{ 252, 128, 28 },
		0.42,
		42
	),
	embers = trailVisual({ { 255, 170, 60 }, { 232, 80, 24 } }, { 255, 150, 40 }, 0.36, 58),
	plasma = trailVisual(
		{ { 140, 240, 255 }, { 40, 160, 255 }, { 120, 80, 255 } },
		{ 80, 200, 255 },
		0.5,
		36
	),
	rainbow_prism = trailVisual({
		{ 255, 60, 60 },
		{ 255, 160, 40 },
		{ 255, 235, 80 },
		{ 80, 230, 120 },
		{ 60, 140, 255 },
		{ 180, 90, 255 },
	}, { 255, 200, 120 }, 0.55, 30),
	golden_sparkles = trailVisual(
		{ { 255, 240, 170 }, { 252, 212, 44 } },
		{ 255, 220, 110 },
		0.48,
		34
	),
	smoke_lightning = trailVisual(
		{ { 70, 74, 88 }, { 200, 225, 255 } },
		{ 160, 180, 200 },
		0.62,
		26
	),
}

function CosmeticShop.trailVisual(trailId: string): TrailVisualDef?
	return CosmeticShop.TRAIL_VISUALS[trailId]
end

--------------------------------------------------------------------------------
-- Row 197: shatter FX visuals (comic burst tint + looping demo word)
--------------------------------------------------------------------------------
export type ShatterVisualDef = {
	word: string,
	bgRgb: { number },
	textRgb: { number },
	accentRgb: { number },
	loopSeconds: number,
}

local function shatterVisual(
	word: string,
	bg: { number },
	textC: { number },
	accent: { number }
): ShatterVisualDef
	return {
		word = word,
		bgRgb = bg,
		textRgb = textC,
		accentRgb = accent,
		loopSeconds = 1.5,
	}
end

CosmeticShop.SHATTER_VISUALS = {
	comic_boom = shatterVisual("BOOM!", { 252, 200, 32 }, { 255, 255, 255 }, { 246, 98, 24 }),
	neon_grid = shatterVisual("NEON GRID!", { 20, 140, 190 }, { 160, 240, 255 }, { 56, 224, 255 }),
	golden_shockwave = shatterVisual("KABOOM!", { 252, 212, 44 }, { 90, 60, 8 }, { 255, 245, 200 }),
	party_confetti = shatterVisual(
		"CONFETTI!",
		{ 255, 80, 170 },
		{ 255, 255, 255 },
		{ 80, 220, 255 }
	),
	starburst_gold = shatterVisual("CRUNCH!", { 252, 212, 44 }, { 60, 40, 4 }, { 255, 245, 200 }),
	master_burst = shatterVisual("KABOOM!", { 250, 225, 120 }, { 120, 70, 0 }, { 255, 170, 60 }),
}

function CosmeticShop.shatterVisual(fxId: string): ShatterVisualDef
	local vis = CosmeticShop.SHATTER_VISUALS[fxId]
	if vis ~= nil then
		return vis
	end
	return CosmeticShop.SHATTER_VISUALS.comic_boom
end
--------------------------------------------------------------------------------
-- Row 198: launch horn / thruster audio visuals (soundKey maps onto
-- AudioController.SOUND_IDS built-in rows; pitch/volume shape the pack).
--------------------------------------------------------------------------------
export type AudioVisualDef = {
	label: string,
	soundKey: string,
	pitch: number,
	volume: number,
	pulses: number,
}

local function audioVisual(
	label: string,
	soundKey: string,
	pitch: number,
	volume: number,
	pulses: number
): AudioVisualDef
	return {
		label = label,
		soundKey = soundKey,
		pitch = pitch,
		volume = volume,
		pulses = pulses,
	}
end

CosmeticShop.AUDIO_VISUALS = {
	airhorn = audioVisual("Launch Airhorn Pack", "hornAirhorn", 1.0, 0.7, 2),
	jet_afterburner = audioVisual("Jet Afterburner Pack", "hornJet", 0.9, 0.62, 1),
	plasma_hum = audioVisual("Sci-Fi Plasma Hum Pack", "hornPlasma", 0.72, 0.5, 1),
	train_whistle = audioVisual("Train Whistle Pack", "hornTrain", 1.35, 0.55, 2),
	master_horn = audioVisual("Master Horn Pack", "hornJet", 1.15, 0.7, 2),
}

function CosmeticShop.audioVisual(audioId: string): AudioVisualDef
	local vis = CosmeticShop.AUDIO_VISUALS[audioId]
	if vis ~= nil then
		return vis
	end
	return CosmeticShop.AUDIO_VISUALS.airhorn
end

--------------------------------------------------------------------------------
-- Row 203: free milestone cosmetics (the cosmetic half of each rung)
--------------------------------------------------------------------------------
export type MilestoneCosmeticDef = {
	milestoneId: string,
	name: string,
	slot: string,
	cosmeticId: string,
}

function CosmeticShop.milestoneCosmetics(): { MilestoneCosmeticDef }
	local out: { MilestoneCosmeticDef } = {}
	for _, m in balance.MILESTONES do
		if type(m.cosmeticSlot) == "string" and type(m.cosmeticId) == "string" then
			table.insert(out, {
				milestoneId = m.id,
				name = m.name,
				slot = m.cosmeticSlot,
				cosmeticId = m.cosmeticId,
			})
		end
	end
	return out
end
--------------------------------------------------------------------------------
-- Rows 204-206: contract progress bar, daily reroll budget, streak crate
--------------------------------------------------------------------------------
function CosmeticShop.contractProgressFraction(progress: number, target: number): number
	if target <= 1 then
		return 0
	end
	return math.clamp(progress / target, 0, 1)
end

function CosmeticShop.contractProgressText(progress: number, target: number): string
	return string.format(
		"%d / %d",
		math.floor(math.max(0, progress)),
		math.floor(math.max(1, target))
	)
end

-- Row 205: free daily rerolls left today (pool shared across the 3 cards,
-- enforced server-side in MetaSystem.rerollContract; UI reads this).
function CosmeticShop.rerollRemaining(profile: { [string]: any }, utcDate: string): number
	if profile.ContractRerollDate ~= utcDate then
		return balance.CONTRACTS.ACTIVE_COUNT
	end
	local used = math.floor((profile.ContractRerollsUsed :: number?) or 0)
	return math.max(0, balance.CONTRACTS.ACTIVE_COUNT - used)
end

-- Row 206: streak crate bonus for THIS profile (base x progression scale,
-- the exact amount MetaSystem pays when the streak completes).
function CosmeticShop.contractStreakBonus(tierScale: number): number
	return math.floor(balance.CONTRACT_STREAK.BASE_BONUS_RUBBLE * math.max(1, tierScale) + 0.5)
end

function CosmeticShop.contractStreakFraction(streakProgress: number): number
	local goal = math.max(1, balance.CONTRACT_STREAK.TARGET_COUNT)
	return math.clamp(streakProgress / goal, 0, 1)
end

--------------------------------------------------------------------------------
-- Row 207: Daily Course pre-launch modal seed label
--------------------------------------------------------------------------------
function CosmeticShop.cotdSeedLabel(utcDate: string, seed: number): string
	return string.format("SEED %s #%d", utcDate, math.floor(seed))
end
--------------------------------------------------------------------------------
-- Row 209: Badges / Achievements (Roblox badgeId stays 0 in balance until
-- Creator Hub; progress is derived live from profile fields).
--------------------------------------------------------------------------------
function CosmeticShop.profileMetric(profile: { [string]: any }, metric: string): number
	local v = profile[metric]
	if type(v) == "number" and v == v then
		return v
	end
	return 0
end

export type BadgeDef = {
	id: string,
	label: string,
	metric: string,
	target: number,
}

CosmeticShop.BADGES = {
	{ id = "first_flight", label = "First Flight", metric = "LifetimeRuns", target = 1 },
	{ id = "dist_1000_club", label = "1,000m Club", metric = "BestDistance", target = 1000 },
	{ id = "dist_5000_legend", label = "5,000m Legend", metric = "BestDistance", target = 5000 },
	{
		id = "chain_5x_master",
		label = "5x Chain Master",
		metric = "LifetimeBestChainMultiplier",
		target = 5,
	},
	{ id = "first_condemn", label = "First Condemn", metric = "CondemnLevel", target = 1 },
	{ id = "race_champion", label = "Race Champion", metric = "RacesWon", target = 1 },
}

export type BadgeProgress = {
	id: string,
	label: string,
	progressValue: number,
	target: number,
	fraction: number,
	unlocked: boolean,
}

function CosmeticShop.badgeProgress(profile: { [string]: any }): { BadgeProgress }
	local out: { BadgeProgress } = {}
	for _, def in CosmeticShop.BADGES do
		local value = CosmeticShop.profileMetric(profile, def.metric)
		local target = math.max(1, def.target)
		table.insert(out, {
			id = def.id,
			label = def.label,
			progressValue = value,
			target = target,
			fraction = math.clamp(value / target, 0, 1),
			unlocked = value >= target,
		})
	end
	return out
end
--------------------------------------------------------------------------------
-- Row 211: TRY BEFORE YOU BUY — 1 free trial run per UTC day, featured
-- pedestal cosmetics only. Claiming swaps the equip slot to the trial
-- cosmetic (remembering the previous pick); settling the next run
-- consumes the trial and restores the previous equip. Ownership is never
-- granted by a trial.
--------------------------------------------------------------------------------
function CosmeticShop.trialEquipKey(slot: string): string?
	return CosmeticShop.equipKeyForSlot(slot)
end

function CosmeticShop.canStartTrial(
	profile: { [string]: any },
	item: balance.MonetizationItem,
	utcDate: string,
	featuredItemIds: { string }
): (boolean, string)
	if item.category ~= "cosmetic" or item.grantsPower then
		return false, "not_a_cosmetic"
	end
	local featured = false
	for _, fid in featuredItemIds do
		if fid == item.id then
			featured = true
			break
		end
	end
	if not featured then
		return false, "not_featured_today"
	end
	if profile.CosmeticTrialDate == utcDate then
		return false, "trial_already_used_today"
	end
	local slot = item.cosmeticSlot or ""
	local cid = item.cosmeticId or ""
	if CosmeticShop.isOwned(profile, slot, cid) then
		return false, "already_owned"
	end
	return true, "ok"
end

function CosmeticShop.claimTrial(
	profile: { [string]: any },
	item: balance.MonetizationItem,
	utcDate: string,
	featuredItemIds: { string }
): (boolean, string)
	local ok, reason = CosmeticShop.canStartTrial(profile, item, utcDate, featuredItemIds)
	if not ok then
		return false, reason
	end
	local slot = item.cosmeticSlot or ""
	local cid = item.cosmeticId or ""
	local equipKey = CosmeticShop.equipKeyForSlot(slot)
	if equipKey == nil then
		return false, "invalid_slot"
	end
	local previous = profile[equipKey]
	profile.CosmeticTrialDate = utcDate
	profile.ActiveCosmeticTrial = {
		itemId = item.id,
		slot = slot,
		cosmeticId = cid,
		date = utcDate,
		previousEquippedId = if type(previous) == "string" then previous else "",
		runsRemaining = 1,
	}
	profile[equipKey] = cid
	return true, "ok"
end

-- Consumes one trial run at settle: restores the pre-trial equip (only if
-- the trial cosmetic is still equipped) and clears the active trial.
function CosmeticShop.consumeTrialAfterRun(profile: { [string]: any }): boolean
	local trial = profile.ActiveCosmeticTrial
	if type(trial) ~= "table" then
		return false
	end
	local remaining = math.floor((trial.runsRemaining :: number?) or 0)
	if remaining < 1 then
		return false
	end
	local slot = if type(trial.slot) == "string" then trial.slot else ""
	local cid = if type(trial.cosmeticId) == "string" then trial.cosmeticId else ""
	local equipKey = CosmeticShop.equipKeyForSlot(slot)
	if equipKey ~= nil and profile[equipKey] == cid then
		local prev = trial.previousEquippedId
		profile[equipKey] = if type(prev) == "string" then prev else ""
	end
	profile.ActiveCosmeticTrial = {}
	return true
end

return CosmeticShop
