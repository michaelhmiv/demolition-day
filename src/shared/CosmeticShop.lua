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
- FP5 items 176-200 (Slice 8): Nose Art decal slot, Custom Explosion/Wreck
  styles, Hub Launch Pad skins, Distance Gate styles, Collection progress
  + milestones, layered PBR skin materials (gold/magma/stealth/shark),
  Randomize-equipped toggle, free Mastery Skins, Rarity Shine sweeps,
  Top-Pilot popularity badges, preview-on-current-morph, Daily Pedestal
  Combo Bundle (-20%), trail-tied thruster flames, Audio-pack Chain
  stingers, VIP kit (tag + pad trim + daily bonus chest), escalating
  Condemn auras, comic POW!/BOOM!/KABOOM!/CRUNCH! starburst spec, gift
  wrap crate, 30Hz-capped preview perf, Wishlist/Next-Milestone tracker,
  and the collection/mastery/randomize pure rules. Every FP5 cosmetic is
  style-only: none of these functions touch stats, RunCore, or DamageModel.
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
	-- FP5 items 176-179: the four new lightweight cosmetic slots.
	decal = { 29, 99 },
	wreck_fx = { 49, 199 },
	launch_pad = { 49, 199 },
	gate_style = { 49, 199 },
}

-- FP5 items 176-179: every equippable cosmetic slot (owned/equipped key
-- pairs live in ProfileCore; this list drives collection counting).
CosmeticShop.COSMETIC_SLOTS = {
	"skin",
	"trail",
	"shatter_fx",
	"audio_fx",
	"decal",
	"wreck_fx",
	"launch_pad",
	"gate_style",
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
	elseif slot == "decal" then
		return "OwnedDecals"
	elseif slot == "wreck_fx" then
		return "OwnedWreckStyles"
	elseif slot == "launch_pad" then
		return "OwnedLaunchPads"
	elseif slot == "gate_style" then
		return "OwnedGateStyles"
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
	elseif slot == "decal" then
		return "EquippedDecal"
	elseif slot == "wreck_fx" then
		return "EquippedWreckStyle"
	elseif slot == "launch_pad" then
		return "EquippedLaunchPad"
	elseif slot == "gate_style" then
		return "EquippedGateStyle"
	end
	return nil
end

-- FP5 items 176-179: grant ownership of any slot's cosmetic (used by
-- receipts, mastery skins, milestone and endgame grants alike).
function CosmeticShop.grantCosmetic(
	profile: { [string]: any },
	slot: string,
	cosmeticId: string
): boolean
	if cosmeticId == "" then
		return false
	end
	local key = CosmeticShop.ownedKeyForSlot(slot)
	if key == nil then
		return false
	end
	if type(profile[key]) ~= "table" then
		profile[key] = {}
	end
	if profile[key][cosmeticId] == true then
		return false
	end
	profile[key][cosmeticId] = true
	return true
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
	elseif slot == "wreck_fx" then
		-- FP5 item 177: wreck styles preview as a looping burst demo.
		local wvis = CosmeticShop.wreckVisual(cosmeticId)
		return {
			kind = "shatter_loop",
			loopSeconds = 1.2,
			trailRadiusStuds = 0,
			trailBankDegrees = 0,
			shatterWord = wvis.word,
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

-- FP5 item 181: every skin is a LAYERED material stack (brushed body,
-- SmoothPlastic racing stripe, Neon vents, tinted Glass canopy, trim)
-- instead of one flat material. RocketVisuals applies each layer.
export type SkinVisualDef = {
	bodyRgb: { number },
	material: string,
	accentRgb: { number },
	decal: string,
	preservesFittings: boolean,
	fittings: { string },
	stripeMaterial: string,
	ventMaterial: string,
	canopyRgb: { number },
	canopyMaterial: string,
	trimRgb: { number },
	trimMaterial: string,
	wingRgb: { number }?,
	wingMaterial: string?,
	plateRgb: { number }?,
	metallicSheen: boolean,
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
		stripeMaterial = "SmoothPlastic",
		ventMaterial = "Neon",
		canopyRgb = { 96, 228, 255 },
		canopyMaterial = "Glass",
		trimRgb = accent,
		trimMaterial = "Metal",
		metallicSheen = material == "Metal",
	}
end

CosmeticShop.SKIN_VISUALS = {
	hazard_stripe = skinVisual({ 246, 184, 24 }, "SmoothPlastic", { 24, 26, 32 }, "hazard_bands"),
	gold = skinVisual({ 246, 198, 42 }, "Metal", { 255, 245, 200 }, "gold_trim"),
	chrome = skinVisual({ 220, 230, 242 }, "Metal", { 56, 208, 255 }, "chrome_stripe"),
	chrome_stealth = skinVisual({ 38, 44, 54 }, "Metal", { 56, 224, 255 }, "stealth_panels"),
	magma_lava = skinVisual({ 34, 26, 24 }, "Metal", { 255, 122, 26 }, "magma_cracks"),
	cyber_neon = skinVisual({ 24, 26, 44 }, "Metal", { 255, 45, 170 }, "neon_grid_rings"),
	shark_mouth = skinVisual({ 104, 114, 96 }, "Metal", { 220, 40, 48 }, "shark_mouth"),
	daily_apex_carbon = skinVisual({ 34, 38, 48 }, "Metal", { 252, 212, 44 }, "carbon_trim"),
	condemn_crimson = skinVisual({ 168, 26, 54 }, "Metal", { 252, 212, 44 }, "condemn_trim"),
	milestone_pilot = skinVisual({ 58, 140, 220 }, "Metal", { 255, 245, 200 }, "pilot_roundel"),
	milestone_ace = skinVisual({ 240, 120, 40 }, "Metal", { 24, 26, 32 }, "ace_stripe"),
	apex_legend = skinVisual({ 232, 238, 248 }, "Metal", { 252, 212, 44 }, "apex_trim"),
	-- FP5 item 187: free Mastery Skins (earned by gameplay only, never sold).
	glass_breaker = skinVisual(
		{ 150, 226, 248 },
		"SmoothPlastic",
		{ 56, 208, 255 },
		"glass_shards"
	),
	core_hunter = skinVisual({ 196, 38, 44 }, "Metal", { 252, 212, 44 }, "core_crosshair"),
	race_ace = skinVisual({ 240, 242, 246 }, "SmoothPlastic", { 20, 20, 24 }, "checkered_stripe"),
	condemn_legend = skinVisual({ 252, 212, 44 }, "Metal", { 168, 92, 248 }, "condemn_crown"),
}

-- FP5 items 182-185: per-skin layered-material overrides for the four
-- hero skins whose look Michael called out frame-by-frame.
do
	local gold = CosmeticShop.SKIN_VISUALS.gold
	gold.trimRgb = { 26, 28, 34 } -- subtle dark-carbon trim
	gold.trimMaterial = "DiamondPlate"
	gold.stripeMaterial = "Metal" -- brushed-metal racing stripe
	gold.canopyRgb = { 255, 196, 80 } -- amber-tinted glass canopy
	gold.metallicSheen = true

	local magma = CosmeticShop.SKIN_VISUALS.magma_lava
	magma.material = "DiamondPlate" -- cracked obsidian plate body
	magma.trimRgb = { 30, 26, 28 } -- dark cracked obsidian plates
	magma.trimMaterial = "DiamondPlate"
	magma.plateRgb = { 18, 16, 20 }
	magma.ventMaterial = "Neon" -- glowing orange fissures underneath
	magma.canopyRgb = { 255, 140, 40 }

	local stealth = CosmeticShop.SKIN_VISUALS.chrome_stealth
	stealth.material = "Fabric" -- matte carbon-weave body under the chrome nose
	stealth.wingRgb = { 16, 20, 28 } -- matte-black carbon wings
	stealth.wingMaterial = "Metal"
	stealth.trimRgb = { 220, 230, 242 } -- reflective silver-chrome nose
	stealth.ventMaterial = "Neon" -- cyan vent lines
	stealth.canopyRgb = { 40, 160, 200 }

	local shark = CosmeticShop.SKIN_VISUALS.shark_mouth
	shark.trimRgb = { 70, 78, 66 } -- olive/gray fighter-jet paneling
	shark.trimMaterial = "Metal"
	shark.stripeMaterial = "Metal"
	shark.canopyRgb = { 120, 200, 220 }
end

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
	magma = trailVisual(
		{ { 255, 170, 60 }, { 232, 64, 20 }, { 168, 24, 18 } },
		{ 232, 72, 24 },
		0.5,
		44
	),
	smoke_lightning = trailVisual(
		{ { 70, 74, 88 }, { 200, 225, 255 } },
		{ 160, 180, 200 },
		0.62,
		26
	),
	-- FP5 item 221: exclusive First Condemn bundle trail.
	prestige_condemn = trailVisual(
		{ { 255, 215, 90 }, { 206, 86, 12 }, { 168, 118, 255 } },
		{ 255, 200, 60 },
		0.52,
		40
	),
}

function CosmeticShop.trailVisual(trailId: string): TrailVisualDef?
	return CosmeticShop.TRAIL_VISUALS[trailId]
end

--------------------------------------------------------------------------------
-- FP5 item 192: thruster flame colors tied to the equipped Trail
--------------------------------------------------------------------------------
export type ThrusterFlameDef = {
	innerRgb: { number },
	outerRgb: { number },
	lightRgb: { number },
	cyclesPrism: boolean,
}

local THRUSTER_FLAMES: { [string]: ThrusterFlameDef } = {
	default = {
		innerRgb = { 255, 252, 232 },
		outerRgb = { 255, 148, 36 },
		lightRgb = { 255, 170, 70 },
		cyclesPrism = false,
	},
	plasma = {
		innerRgb = { 210, 250, 255 },
		outerRgb = { 80, 220, 255 }, -- electric cyan nozzle flame
		lightRgb = { 110, 220, 255 },
		cyclesPrism = false,
	},
	magma = {
		innerRgb = { 255, 220, 140 },
		outerRgb = { 220, 52, 16 }, -- deep crimson-orange flame
		lightRgb = { 255, 110, 30 },
		cyclesPrism = false,
	},
	embers = {
		innerRgb = { 255, 226, 150 },
		outerRgb = { 238, 84, 20 },
		lightRgb = { 255, 140, 40 },
		cyclesPrism = false,
	},
	flame = {
		innerRgb = { 255, 252, 232 },
		outerRgb = { 255, 148, 36 },
		lightRgb = { 255, 170, 70 },
		cyclesPrism = false,
	},
	golden_sparkles = {
		innerRgb = { 255, 248, 210 },
		outerRgb = { 252, 212, 44 },
		lightRgb = { 255, 226, 110 },
		cyclesPrism = false,
	},
	smoke_lightning = {
		innerRgb = { 235, 246, 255 },
		outerRgb = { 170, 205, 255 },
		lightRgb = { 190, 220, 255 },
		cyclesPrism = false,
	},
	rainbow_prism = {
		innerRgb = { 255, 255, 255 },
		outerRgb = { 255, 90, 90 },
		lightRgb = { 255, 160, 120 },
		cyclesPrism = true, -- cycling prism flame (phase-driven below)
	},
}

local RAINBOW_FLAME_STOPS = {
	{ 255, 90, 90 },
	{ 255, 165, 40 },
	{ 255, 235, 80 },
	{ 80, 230, 120 },
	{ 60, 140, 255 },
	{ 180, 90, 255 },
}

-- Prism flame hue at a 0..1 phase (RocketVisuals feeds os.clock()%1).
function CosmeticShop.rainbowFlameRgb(phase01: number): { number }
	local n = #RAINBOW_FLAME_STOPS
	local x = math.clamp(phase01, 0, 0.999) * n
	local i = math.floor(x) + 1
	local j = i % n + 1
	local f = x - math.floor(x)
	local a = RAINBOW_FLAME_STOPS[i]
	local b = RAINBOW_FLAME_STOPS[j]
	return {
		math.floor(a[1] + (b[1] - a[1]) * f + 0.5),
		math.floor(a[2] + (b[2] - a[2]) * f + 0.5),
		math.floor(a[3] + (b[3] - a[3]) * f + 0.5),
	}
end

function CosmeticShop.thrusterFlameForTrail(trailId: string, phase01: number?): ThrusterFlameDef
	local def = THRUSTER_FLAMES[trailId] or THRUSTER_FLAMES.default
	if def.cyclesPrism and phase01 ~= nil then
		local rgb = CosmeticShop.rainbowFlameRgb(phase01)
		return {
			innerRgb = { 255, 255, 255 },
			outerRgb = rgb,
			lightRgb = rgb,
			cyclesPrism = true,
		}
	end
	return def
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
	-- FP5 item 196: crisp comic-burst spec (bold ink outline + radial
	-- speed lines). Rendered resolution-independently by the client
	-- starburst; imageAsset stays "" until Creator Hub PNG upload.
	outlineRgb: { number },
	speedLineCount: number,
	imageAsset: string,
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
		outlineRgb = { 14, 16, 26 },
		speedLineCount = 12,
		imageAsset = "",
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
	comic_pow = shatterVisual("POW!", { 246, 98, 24 }, { 255, 255, 255 }, { 252, 212, 44 }),
} :: { [string]: ShatterVisualDef }

-- FP5 item 196: the four canonical comic burst words (BOOM!/KABOOM!/
-- CRUNCH!/POW!) every equipped FX pack must be able to render crisply.
CosmeticShop.COMIC_WORDS = { "BOOM!", "KABOOM!", "CRUNCH!", "POW!" }

function CosmeticShop.comicWords(): { string }
	local seen: { [string]: boolean } = {}
	local out: { string } = {}
	for _, vis in CosmeticShop.SHATTER_VISUALS do
		if not seen[vis.word] then
			seen[vis.word] = true
			table.insert(out, vis.word)
		end
	end
	return out
end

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

--------------------------------------------------------------------------------
-- FP5 Slice 8 (items 176-200): decals, wreck styles, pads, gate styles,
-- chain stingers, condemn auras, VIP kit, mastery skins, collection,
-- randomize, wishlist, popularity, combo bundle, rarity shine,
-- preview perf, and gift wrap. All pure and style-only (zero stat
-- differences are asserted by tests/v25_cosmetics_slice8.spec.lua).
--------------------------------------------------------------------------------

-- Item 176: Nose Art / Decals -------------------------------------------------
export type DecalVisualDef = {
	cosmeticId: string,
	kind: string,
	rgb: { number },
	accentRgb: { number },
}

CosmeticShop.DECAL_VISUALS = {
	shark_teeth = {
		cosmeticId = "shark_teeth",
		kind = "teeth",
		rgb = { 245, 248, 255 },
		accentRgb = { 220, 40, 48 },
	},
	flaming_skull = {
		cosmeticId = "flaming_skull",
		kind = "skull",
		rgb = { 255, 122, 26 },
		accentRgb = { 255, 220, 120 },
	},
	lightning_bolt = {
		cosmeticId = "lightning_bolt",
		kind = "bolt",
		rgb = { 255, 224, 80 },
		accentRgb = { 255, 160, 40 },
	},
	bullseye = {
		cosmeticId = "bullseye",
		kind = "bullseye",
		rgb = { 220, 40, 48 },
		accentRgb = { 255, 255, 255 },
	},
	starburst = {
		cosmeticId = "starburst",
		kind = "burst",
		rgb = { 255, 45, 170 },
		accentRgb = { 252, 212, 44 },
	},
	caution_stripes = {
		cosmeticId = "caution_stripes",
		kind = "stripes",
		rgb = { 246, 196, 24 },
		accentRgb = { 24, 26, 32 },
	},
	-- FP5 item 237: free Railside Studio group-perk nose-art decal.
	railside_studio = {
		cosmeticId = "railside_studio",
		kind = "band",
		rgb = { 64, 170, 220 },
		accentRgb = { 246, 196, 24 },
	},
} :: { [string]: DecalVisualDef }

function CosmeticShop.decalVisual(decalId: string): DecalVisualDef?
	return CosmeticShop.DECAL_VISUALS[decalId]
end

-- Item 177: Custom Explosion / Wreck Styles -----------------------------------
export type WreckVisualDef = {
	cosmeticId: string,
	word: string,
	colorsRgb: { { number } },
	particleCount: number,
	speedMin: number,
	speedMax: number,
	ringMode: string, -- "expand" | "implode" | "fireworks"
	ringRgb: { number },
}

CosmeticShop.WRECK_VISUALS = {
	[""] = {
		cosmeticId = "",
		word = "WRECKED!",
		colorsRgb = { { 255, 170, 60 }, { 232, 84, 20 } },
		particleCount = 34,
		speedMin = 16,
		speedMax = 38,
		ringMode = "expand",
		ringRgb = { 255, 140, 36 },
	},
	pixel_shatter = {
		cosmeticId = "pixel_shatter",
		word = "PIXELATED!",
		colorsRgb = { { 120, 220, 255 }, { 255, 255, 255 } },
		particleCount = 42,
		speedMin = 18,
		speedMax = 40,
		ringMode = "expand",
		ringRgb = { 120, 220, 255 },
	},
	golden_fireworks = {
		cosmeticId = "golden_fireworks",
		word = "WRECKED!",
		colorsRgb = { { 252, 212, 44 }, { 255, 240, 170 } },
		particleCount = 60,
		speedMin = 24,
		speedMax = 52,
		ringMode = "fireworks",
		ringRgb = { 252, 212, 44 },
	},
	plasma_implosion = {
		cosmeticId = "plasma_implosion",
		word = "IMPLODED!",
		colorsRgb = { { 180, 90, 255 }, { 56, 224, 255 } },
		particleCount = 36,
		speedMin = 10,
		speedMax = 26,
		ringMode = "implode",
		ringRgb = { 180, 90, 255 },
	},
	comic_confetti = {
		cosmeticId = "comic_confetti",
		word = "WRECKED!",
		colorsRgb = { { 255, 80, 170 }, { 80, 220, 255 }, { 120, 230, 140 } },
		particleCount = 48,
		speedMin = 16,
		speedMax = 36,
		ringMode = "expand",
		ringRgb = { 255, 80, 170 },
	},
	toxic_smoke = {
		cosmeticId = "toxic_smoke",
		word = "TOXIC!",
		colorsRgb = { { 120, 220, 90 }, { 90, 96, 80 } },
		particleCount = 30,
		speedMin = 6,
		speedMax = 16,
		ringMode = "expand",
		ringRgb = { 120, 220, 90 },
	},
} :: { [string]: WreckVisualDef }

function CosmeticShop.wreckVisual(wreckId: string): WreckVisualDef
	return CosmeticShop.WRECK_VISUALS[wreckId] or CosmeticShop.WRECK_VISUALS[""]
end

-- Item 178: Hub Launch Pad Skins ---------------------------------------------
export type LaunchPadVisualDef = {
	cosmeticId: string,
	rgb: { number },
	trimRgb: { number },
	material: string,
}

CosmeticShop.LAUNCH_PAD_VISUALS = {
	gold_vip_pad = {
		cosmeticId = "gold_vip_pad",
		rgb = { 246, 198, 42 },
		trimRgb = { 255, 245, 200 },
		material = "Metal",
	},
	neon_cyber_pad = {
		cosmeticId = "neon_cyber_pad",
		rgb = { 24, 26, 44 },
		trimRgb = { 56, 224, 255 },
		material = "Metal",
	},
	magma_crater_pad = {
		cosmeticId = "magma_crater_pad",
		rgb = { 52, 24, 18 },
		trimRgb = { 255, 122, 26 },
		material = "Neon",
	},
	checkered_racing_pad = {
		cosmeticId = "checkered_racing_pad",
		rgb = { 240, 240, 240 },
		trimRgb = { 20, 20, 24 },
		material = "SmoothPlastic",
	},
} :: { [string]: LaunchPadVisualDef }

function CosmeticShop.launchPadVisual(padId: string): LaunchPadVisualDef?
	return CosmeticShop.LAUNCH_PAD_VISUALS[padId]
end

-- Item 179: Distance Gate Styles ---------------------------------------------
export type GateStyleVisualDef = {
	cosmeticId: string,
	ribbonRgb: { number },
	pylonRgb: { number },
}

CosmeticShop.GATE_STYLE_VISUALS = {
	gold_holo = {
		cosmeticId = "gold_holo",
		ribbonRgb = { 250, 204, 21 },
		pylonRgb = { 250, 224, 120 },
	},
	cyber_grid = {
		cosmeticId = "cyber_grid",
		ribbonRgb = { 56, 224, 255 },
		pylonRgb = { 40, 160, 255 },
	},
	flame_arch = {
		cosmeticId = "flame_arch",
		ribbonRgb = { 255, 122, 26 },
		pylonRgb = { 255, 80, 20 },
	},
	rainbow_prism_gate = {
		cosmeticId = "rainbow_prism_gate",
		ribbonRgb = { 255, 105, 180 },
		pylonRgb = { 180, 90, 255 },
	},
} :: { [string]: GateStyleVisualDef }

function CosmeticShop.gateStyleVisual(styleId: string): GateStyleVisualDef?
	return CosmeticShop.GATE_STYLE_VISUALS[styleId]
end

-- Item 193: Chain Level-Up stingers per equipped Audio Pack -------------------
export type ChainStingerNote = {
	delaySeconds: number,
	soundKey: string,
	pitch: number,
	volume: number,
}

export type ChainStingerDef = {
	kind: string,
	notes: { ChainStingerNote },
}

function CosmeticShop.chainStinger(audioFxId: string, chainMult: number): ChainStingerDef
	local mult = math.floor(chainMult)
	if mult < 2 then
		return { kind = "none", notes = {} }
	end
	local lift = (mult - 2) * 0.12
	if audioFxId == "plasma_hum" then
		-- Sci-Fi pack: rising synth arpeggio on every chain level-up.
		return {
			kind = "synth_arpeggio",
			notes = {
				{ delaySeconds = 0, soundKey = "hornPlasma", pitch = 1.2 + lift, volume = 0.42 },
				{
					delaySeconds = 0.07,
					soundKey = "hornPlasma",
					pitch = 1.45 + lift,
					volume = 0.42,
				},
				{
					delaySeconds = 0.14,
					soundKey = "hornPlasma",
					pitch = 1.75 + lift,
					volume = 0.46,
				},
			},
		}
	elseif audioFxId == "airhorn" or audioFxId == "master_horn" then
		-- Airhorn pack: brass stabs that grow with the chain.
		return {
			kind = "brass_stab",
			notes = {
				{ delaySeconds = 0, soundKey = "hornAirhorn", pitch = 1.0 + lift, volume = 0.55 },
				{
					delaySeconds = 0.11,
					soundKey = "hornAirhorn",
					pitch = 1.18 + lift,
					volume = 0.55,
				},
			},
		}
	elseif audioFxId == "jet_afterburner" then
		return {
			kind = "whoosh_sting",
			notes = {
				{ delaySeconds = 0, soundKey = "hornJet", pitch = 0.95 + lift, volume = 0.5 },
				{ delaySeconds = 0.09, soundKey = "pickupHigh", pitch = 1.5 + lift, volume = 0.4 },
			},
		}
	elseif audioFxId == "train_whistle" then
		return {
			kind = "whistle",
			notes = {
				{ delaySeconds = 0, soundKey = "hornTrain", pitch = 1.3 + lift, volume = 0.45 },
				{ delaySeconds = 0.13, soundKey = "hornTrain", pitch = 1.05 + lift, volume = 0.45 },
			},
		}
	end
	return {
		kind = "ping",
		notes = {
			{ delaySeconds = 0, soundKey = "gateChime", pitch = 1.3 + lift, volume = 0.4 },
		},
	}
end

-- Item 195: escalating Condemn Prestige Rocket Auras --------------------------
export type CondemnAuraVisualDef = {
	level: number,
	emberRatePerSec: number,
	orbitRingCount: number,
	wingtipHaloCount: number,
	lightningArcCount: number,
	rgb: { number },
	accentRgb: { number },
}

function CosmeticShop.condemnAuraVisual(condemnLevel: number): CondemnAuraVisualDef
	local lv = math.floor(math.max(0, condemnLevel))
	local def: CondemnAuraVisualDef = {
		level = lv,
		emberRatePerSec = 0,
		orbitRingCount = 0,
		wingtipHaloCount = 0,
		lightningArcCount = 0,
		rgb = { 252, 212, 44 },
		accentRgb = { 190, 120, 255 },
	}
	if lv >= 1 then
		def.emberRatePerSec = 8 -- Lv1: subtle gold sparks
	end
	if lv >= 2 then
		def.emberRatePerSec = 14
		def.orbitRingCount = 2 -- Lv2: orbiting plasma rings
	end
	if lv >= 3 then
		def.emberRatePerSec = 20
		def.wingtipHaloCount = 2 -- Lv3: fiery wingtip halos
	end
	if lv >= 4 then
		def.emberRatePerSec = 24
		def.orbitRingCount = 3
	end
	if lv >= 5 then
		def.emberRatePerSec = 30
		def.lightningArcCount = 4 -- Lv5: prismatic lightning arcs
		def.accentRgb = { 120, 220, 255 }
	end
	return def
end

-- Item 194: VIP Pass kit (animated tag + gold pad trim + daily chest) ---------
CosmeticShop.VIP_DAILY_BONUS_RUBBLE = 250

export type VipKitDef = {
	ownsVip: boolean,
	chatTag: string,
	padTrimRgb: { number },
	dailyBonusRubble: number,
	animated: boolean,
}

function CosmeticShop.vipKit(profile: { [string]: any }): VipKitDef
	local owns = profile.OwnsVIP == true
	return {
		ownsVip = owns,
		chatTag = if owns then "VIP" else "",
		padTrimRgb = { 252, 212, 44 },
		dailyBonusRubble = CosmeticShop.VIP_DAILY_BONUS_RUBBLE,
		animated = owns,
	}
end

function CosmeticShop.claimVipDailyBonus(
	profile: { [string]: any },
	utcDate: string
): (boolean, string, number)
	if profile.OwnsVIP ~= true then
		return false, "not_vip", 0
	end
	if profile.VIPDailyBonusDate == utcDate then
		return false, "already_claimed", 0
	end
	profile.VIPDailyBonusDate = utcDate
	local amount = CosmeticShop.VIP_DAILY_BONUS_RUBBLE
	profile.Rubble = math.floor(((profile.Rubble :: number?) or 0) + amount)
	profile.LifetimeRubbleEarned =
		math.floor(((profile.LifetimeRubbleEarned :: number?) or 0) + amount)
	return true, "ok", amount
end

-- Item 187: free Mastery Skins (gameplay metrics only, never sold) ------------
export type MasterySkinDef = {
	id: string,
	name: string,
	metric: string,
	target: number,
	title: string,
}

CosmeticShop.MASTERY_SKINS = {
	{
		id = "glass_breaker",
		name = "Glass Breaker",
		metric = "LifetimeGlassBroken",
		target = 1000,
		title = "Shatter 1,000 Glass Panels (lifetime)",
	},
	{
		id = "core_hunter",
		name = "Core Hunter",
		metric = "LifetimeCoresDestroyed",
		target = 250,
		title = "Destroy 250 Cores (lifetime)",
	},
	{
		id = "race_ace",
		name = "Race Ace",
		metric = "RacesWon",
		target = 10,
		title = "Win 10 Races",
	},
	{
		id = "condemn_legend",
		name = "Condemn Legend",
		metric = "CondemnLevel",
		target = 3,
		title = "Reach Condemn Level 3",
	},
} :: { MasterySkinDef }

export type MasteryProgress = {
	id: string,
	name: string,
	metric: string,
	target: number,
	value: number,
	fraction: number,
	unlocked: boolean,
	owned: boolean,
}

function CosmeticShop.masteryProgress(profile: { [string]: any }): { MasteryProgress }
	local out: { MasteryProgress } = {}
	for _, def in CosmeticShop.MASTERY_SKINS do
		local value = CosmeticShop.profileMetric(profile, def.metric)
		table.insert(out, {
			id = def.id,
			name = def.name,
			metric = def.metric,
			target = def.target,
			value = value,
			fraction = math.clamp(value / math.max(1, def.target), 0, 1),
			unlocked = value >= def.target,
			owned = CosmeticShop.isOwned(profile, "skin", def.id),
		})
	end
	return out
end

-- Grants every Mastery Skin whose metric is met (once; ownership is the
-- claimed flag). Returns the newly granted skin ids.
function CosmeticShop.evaluateMasterySkins(profile: { [string]: any }): { string }
	local granted: { string } = {}
	for _, prog in CosmeticShop.masteryProgress(profile) do
		if prog.unlocked and not prog.owned then
			if CosmeticShop.grantCosmetic(profile, "skin", prog.id) then
				table.insert(granted, prog.id)
			end
		end
	end
	return granted
end

-- Item 180: Cosmetic Collection progress + free milestone rewards -------------
CosmeticShop.COLLECTION_MILESTONES = {
	{ id = "collect_5", owned = 5, rewardRubble = 250 },
	{ id = "collect_15", owned = 15, rewardRubble = 1000 },
	{ id = "collect_25", owned = 25, rewardRubble = 2500 },
}

export type CollectibleEntry = {
	slot: string,
	cosmeticId: string,
}

function CosmeticShop.collectiblePool(): { CollectibleEntry }
	local seen: { [string]: boolean } = {}
	local out: { CollectibleEntry } = {}
	local function add(slot: string, cosmeticId: string)
		if slot == "" or cosmeticId == "" then
			return
		end
		local key = slot .. ":" .. cosmeticId
		if seen[key] then
			return
		end
		seen[key] = true
		table.insert(out, { slot = slot, cosmeticId = cosmeticId })
	end
	for _, item in balance.MONETIZATION do
		if item.category == "cosmetic" then
			add(item.cosmeticSlot or "", item.cosmeticId or "")
		end
	end
	for _, def in CosmeticShop.MASTERY_SKINS do
		add("skin", def.id)
	end
	for _, mc in CosmeticShop.milestoneCosmetics() do
		add(mc.slot, mc.cosmeticId)
	end
	for _, day in balance.DAILY_LOGIN_REWARDS do
		if type(day.cosmeticSlot) == "string" and type(day.cosmeticId) == "string" then
			add(day.cosmeticSlot :: string, day.cosmeticId :: string)
		end
	end
	for _, sink in balance.ENDGAME_SINKS do
		if type(sink.cosmeticSlot) == "string" and type(sink.cosmeticId) == "string" then
			add(sink.cosmeticSlot :: string, sink.cosmeticId :: string)
		end
		if sink.grantsPool ~= nil then
			for _, g in sink.grantsPool do
				add(g.slot, g.id)
			end
		end
	end
	return out
end

export type CollectionProgress = {
	owned: number,
	total: number,
	fraction: number,
	text: string,
}

function CosmeticShop.collectionProgress(profile: { [string]: any }): CollectionProgress
	local pool = CosmeticShop.collectiblePool()
	local owned = 0
	for _, entry in pool do
		if CosmeticShop.isOwned(profile, entry.slot, entry.cosmeticId) then
			owned += 1
		end
	end
	local total = #pool
	return {
		owned = owned,
		total = total,
		fraction = if total > 0 then owned / total else 0,
		text = string.format("%d / %d COLLECTED", owned, total),
	}
end

export type CollectionMilestoneAward = {
	id: string,
	owned: number,
	rewardRubble: number,
}

-- Pays each collection milestone (5/15/25 owned) exactly once.
function CosmeticShop.evaluateCollectionMilestones(
	profile: { [string]: any }
): { CollectionMilestoneAward }
	local prog = CosmeticShop.collectionProgress(profile)
	if type(profile.CollectionMilestonesClaimed) ~= "table" then
		profile.CollectionMilestonesClaimed = {}
	end
	local claimed = profile.CollectionMilestonesClaimed
	local awards: { CollectionMilestoneAward } = {}
	for _, ms in CosmeticShop.COLLECTION_MILESTONES do
		if prog.owned >= ms.owned and claimed[ms.id] ~= true then
			claimed[ms.id] = true
			profile.Rubble = math.floor(((profile.Rubble :: number?) or 0) + ms.rewardRubble)
			profile.LifetimeRubbleEarned =
				math.floor(((profile.LifetimeRubbleEarned :: number?) or 0) + ms.rewardRubble)
			table.insert(awards, {
				id = ms.id,
				owned = prog.owned,
				rewardRubble = ms.rewardRubble,
			})
		end
	end
	return awards
end

function CosmeticShop.nextCollectionMilestone(
	profile: { [string]: any }
): { id: string, owned: number, rewardRubble: number }?
	local claimed = if type(profile.CollectionMilestonesClaimed) == "table"
		then profile.CollectionMilestonesClaimed
		else {}
	for _, ms in CosmeticShop.COLLECTION_MILESTONES do
		if claimed[ms.id] ~= true then
			return { id = ms.id, owned = ms.owned, rewardRubble = ms.rewardRubble }
		end
	end
	return nil
end

-- Item 186: Randomize Equipped Cosmetics toggle --------------------------------
CosmeticShop.RANDOMIZE_MIN_OWNED_SKINS_TRAILS = 5

function CosmeticShop.ownedCosmeticIds(profile: { [string]: any }, slot: string): { string }
	local key = CosmeticShop.ownedKeyForSlot(slot)
	local out: { string } = {}
	if key == nil then
		return out
	end
	local tbl = profile[key]
	if type(tbl) == "table" then
		for cid, owned in tbl do
			if owned == true and type(cid) == "string" and cid ~= "" then
				table.insert(out, cid)
			end
		end
	end
	table.sort(out)
	return out
end

function CosmeticShop.canRandomizeCosmetics(profile: { [string]: any }): boolean
	return #CosmeticShop.ownedCosmeticIds(profile, "skin")
			+ #CosmeticShop.ownedCosmeticIds(profile, "trail")
		>= CosmeticShop.RANDOMIZE_MIN_OWNED_SKINS_TRAILS
end

-- Deterministic pick (seeded by run seed) so a fresh look lands every run
-- without math.random in the server path. Equips one owned pick per slot
-- that has any owned cosmetics. Returns the slots that changed.
function CosmeticShop.applyRandomizedEquipped(profile: { [string]: any }, seed: number): { string }
	local changed: { string } = {}
	if not CosmeticShop.canRandomizeCosmetics(profile) then
		return changed
	end
	for _, slot in CosmeticShop.COSMETIC_SLOTS do
		local ids = CosmeticShop.ownedCosmeticIds(profile, slot)
		local equipKey = CosmeticShop.equipKeyForSlot(slot)
		if #ids > 0 and equipKey ~= nil then
			local pick = ids[(stringHash(tostring(math.floor(seed)) .. ":" .. slot) % #ids) + 1]
			if profile[equipKey] ~= pick then
				profile[equipKey] = pick
				table.insert(changed, slot)
			end
		end
	end
	return changed
end

-- Item 199: Wishlist / Pin + Next Milestone Skin tracker -----------------------
function CosmeticShop.setWishlistItem(profile: { [string]: any }, itemId: string): (boolean, string)
	if itemId == "" then
		profile.WishlistItemId = ""
		return true, "ok"
	end
	local item = balance.MONETIZATION[itemId]
	if item ~= nil then
		if item.category ~= "cosmetic" then
			return false, "not_a_cosmetic"
		end
		profile.WishlistItemId = itemId
		return true, "ok"
	end
	for _, def in CosmeticShop.MASTERY_SKINS do
		if itemId == "mastery_" .. def.id then
			profile.WishlistItemId = itemId
			return true, "ok"
		end
	end
	return false, "unknown_item"
end

export type WishlistStatus = {
	itemId: string,
	name: string,
	owned: boolean,
	priceRobux: number,
}

function CosmeticShop.wishlistStatus(profile: { [string]: any }): WishlistStatus
	local itemId = if type(profile.WishlistItemId) == "string"
		then profile.WishlistItemId :: string
		else ""
	if itemId == "" then
		return { itemId = "", name = "", owned = false, priceRobux = 0 }
	end
	local item = balance.MONETIZATION[itemId]
	if item ~= nil then
		local owned = CosmeticShop.isOwned(profile, item.cosmeticSlot or "", item.cosmeticId or "")
		return {
			itemId = itemId,
			name = item.name,
			owned = owned,
			priceRobux = item.priceRobux,
		}
	end
	for _, def in CosmeticShop.MASTERY_SKINS do
		if itemId == "mastery_" .. def.id then
			return {
				itemId = itemId,
				name = def.name,
				owned = CosmeticShop.isOwned(profile, "skin", def.id),
				priceRobux = 0,
			}
		end
	end
	return { itemId = itemId, name = itemId, owned = false, priceRobux = 0 }
end

export type NextMilestoneSkin = {
	cosmeticId: string,
	name: string,
	slot: string,
	metric: string,
	target: number,
	value: number,
	fraction: number,
	source: string,
}

function CosmeticShop.nextMilestoneSkin(profile: { [string]: any }): NextMilestoneSkin?
	for _, prog in CosmeticShop.masteryProgress(profile) do
		if not prog.owned then
			return {
				cosmeticId = prog.id,
				name = prog.name,
				slot = "skin",
				metric = prog.metric,
				target = prog.target,
				value = prog.value,
				fraction = prog.fraction,
				source = "mastery",
			}
		end
	end
	for _, m in balance.MILESTONES do
		if type(m.cosmeticSlot) == "string" and type(m.cosmeticId) == "string" then
			local slot = m.cosmeticSlot :: string
			local cid = m.cosmeticId :: string
			if not CosmeticShop.isOwned(profile, slot, cid) then
				local value = CosmeticShop.profileMetric(profile, m.metric)
				return {
					cosmeticId = cid,
					name = cid,
					slot = slot,
					metric = m.metric,
					target = m.target,
					value = value,
					fraction = math.clamp(value / math.max(1, m.target), 0, 1),
					source = "milestone",
				}
			end
		end
	end
	return nil
end

-- Item 189: Top-Pilot popularity badges (curated launch percentages) ----------
CosmeticShop.TOP_PILOT_EQUIP_PCT = {
	cos_skin_gold = 38,
	cos_trail_rainbow = 31,
	cos_skin_magma = 27,
	cos_fx_shockwave = 24,
	cos_trail_plasma = 22,
}

function CosmeticShop.popularityBadge(itemId: string): (string, number)
	local pct = CosmeticShop.TOP_PILOT_EQUIP_PCT[itemId] or 0
	if pct >= 30 then
		return string.format("POPULAR! (%d%% OF TOP PILOTS)", pct), pct
	elseif pct > 0 then
		return string.format("EQUIPPED BY %d%% OF TOP PILOTS", pct), pct
	end
	return "", 0
end

function CosmeticShop.isPopularCosmetic(itemId: string): boolean
	return (CosmeticShop.TOP_PILOT_EQUIP_PCT[itemId] or 0) >= 25
end

-- Item 191: Daily Pedestal Combo Bundle (-20%) ---------------------------------
export type ComboBundleDef = {
	id: string,
	name: string,
	discountPct: number,
	itemIds: { string },
}

CosmeticShop.COMBO_BUNDLE = {
	id = "prod_combo_bundle_magma",
	name = "Magma Combo Bundle",
	discountPct = 20,
	itemIds = { "cos_skin_magma", "cos_trail_embers", "cos_fx_confetti" },
} :: ComboBundleDef

function CosmeticShop.comboBundle(): ComboBundleDef
	return CosmeticShop.COMBO_BUNDLE
end

function CosmeticShop.comboBundleIndividualTotal(): number
	local total = 0
	for _, itemId in CosmeticShop.COMBO_BUNDLE.itemIds do
		local item = balance.MONETIZATION[itemId]
		if item ~= nil then
			total += item.priceRobux
		end
	end
	return total
end

function CosmeticShop.comboBundlePrice(): number
	local total = CosmeticShop.comboBundleIndividualTotal()
	local pct = CosmeticShop.COMBO_BUNDLE.discountPct
	return math.floor(total * (100 - pct) / 100 + 0.5)
end

-- Item 188: Rarity Shine sweep --------------------------------------------------
export type RarityShineDef = {
	eligible: boolean,
	sweepSeconds: number,
	delaySeconds: number,
}

function CosmeticShop.rarityShineForRarity(rarityId: string): RarityShineDef
	local eligible = rarityId == "epic" or rarityId == "legendary" or rarityId == "mythic"
	return {
		eligible = eligible,
		sweepSeconds = 2.4,
		delaySeconds = (stringHash("shine:" .. rarityId) % 20) / 10,
	}
end

function CosmeticShop.rarityShineForItem(item: balance.MonetizationItem): RarityShineDef
	return CosmeticShop.rarityShineForRarity(CosmeticShop.rarityForItem(item).id)
end

-- Item 198: Shop Preview perf budget (30-60 FPS, capped + cleaned up) ----------
CosmeticShop.PREVIEW_MIN_FPS = 30
CosmeticShop.PREVIEW_MAX_FPS = 60
CosmeticShop.PREVIEW_STEP_SECONDS = 1 / CosmeticShop.PREVIEW_MIN_FPS
CosmeticShop.PREVIEW_MAX_ACTIVE_TARGETS = 24

export type PreviewPerfSpec = {
	minFps: number,
	maxFps: number,
	stepSeconds: number,
	maxActiveTargets: number,
}

function CosmeticShop.previewPerfSpec(): PreviewPerfSpec
	return {
		minFps = CosmeticShop.PREVIEW_MIN_FPS,
		maxFps = CosmeticShop.PREVIEW_MAX_FPS,
		stepSeconds = CosmeticShop.PREVIEW_STEP_SECONDS,
		maxActiveTargets = CosmeticShop.PREVIEW_MAX_ACTIVE_TARGETS,
	}
end

function CosmeticShop.previewStepDue(accumulatedSeconds: number): boolean
	return accumulatedSeconds >= CosmeticShop.PREVIEW_STEP_SECONDS
end

function CosmeticShop.previewTargetOverflow(activeCount: number): number
	return math.max(0, math.floor(activeCount) - CosmeticShop.PREVIEW_MAX_ACTIVE_TARGETS)
end

-- Item 197: Cosmetic Gift Wrap crate -------------------------------------------
export type GiftWrapSpec = {
	crateFallSeconds: number,
	crateSizeStuds: number,
	burstWord: string,
	tapToOpen: boolean,
}

function CosmeticShop.giftWrapSpec(): GiftWrapSpec
	return {
		crateFallSeconds = 1.1,
		crateSizeStuds = 3.2,
		burstWord = "GIFT!",
		tapToOpen = true,
	}
end

function CosmeticShop.giftWrapLabel(itemName: string): string
	local clean = string.sub(itemName, 1, 40)
	return string.format("GIFT: %s - TAP TO OPEN!", clean)
end

return CosmeticShop
