--!strict
--[[
	BalanceConfig — single server-read economy & gameplay tuning table for Demolition Day.

	All [PROPOSAL] numbers from BRIEF.md live here as tunable starting values.
	No gameplay script may hard-code prices, stats, budgets, or multipliers.
	Monetization items strictly honor BRIEF.md §8 (zero launcher/projectile tiers sold).
]]

local BalanceConfig = {}

-- Server & physics floors (BRIEF §6.9, §7.3, §12.1)
BalanceConfig.SERVER_MAX_PLAYERS = 10 -- [PROPOSAL] tunable
BalanceConfig.AWAKE_PART_BUDGET = 150 -- [PROPOSAL] hard-asserted cap per lane
BalanceConfig.PROGRESSIVE_UNANCHOR_PER_TICK = 8 -- [PROPOSAL] parts woken per heartbeat
BalanceConfig.DEBRIS_LIFETIME_SECONDS = 6 -- [PROPOSAL] seconds before broken debris cleans up
BalanceConfig.MIN_PANEL_DIMENSION = 2.0 -- [LAW] studs; prevents tiny brick piles
BalanceConfig.SHOT_MAX_DURATION_SECONDS = 35
BalanceConfig.MAX_LANES = 10

-- Explicit collision groups & interaction matrix (round-2 physics fix)
BalanceConfig.COLLISION_GROUPS = {
	PROJECTILE = "Projectile",
	STRUCTURE = "Structure",
	DEBRIS = "Debris",
	ENVIRONMENT = "Default",
}

BalanceConfig.COLLISION_MATRIX = {
	Projectile = { Structure = true, Default = true, Debris = false, Projectile = false },
	Structure = { Projectile = true, Default = true, Structure = true, Debris = true },
	Debris = { Projectile = false, Default = true, Structure = true, Debris = true },
	Default = { Projectile = true, Structure = true, Debris = true, Default = true },
} :: { [string]: { [string]: boolean } }

function BalanceConfig.groupsCollide(groupA: string, groupB: string): boolean
	local row = BalanceConfig.COLLISION_MATRIX[groupA]
	if row == nil then
		return groupA == "Default" and groupB == "Default"
	end
	return row[groupB] == true
end

-- Crack state thresholds (BRIEF §6.6)
BalanceConfig.CRACK_THRESHOLD_LIGHT = 2 / 3
BalanceConfig.CRACK_THRESHOLD_HEAVY = 1 / 3

-- Mass budget band: total structural health is ~1.5-2.5x what the player's tier can plausibly break
BalanceConfig.MASS_BUDGET_MIN_RATIO = 1.5 -- [PROPOSAL]
BalanceConfig.MASS_BUDGET_MAX_RATIO = 2.5 -- [PROPOSAL]

-- Distance Rubble stream (BRIEF §6.5)
BalanceConfig.DISTANCE_BANDS = { 50, 100, 150, 200, 300, 450 }
BalanceConfig.DISTANCE_RUBBLE_PER_STUD = 0.35 -- [PROPOSAL]
BalanceConfig.DISTANCE_MAX_CAP = 1200

-- Field destruction milestones (BRIEF §3, §6.11)
export type MilestoneDef = {
	percent: number,
	bonusRatio: number,
}

BalanceConfig.MILESTONES = {
	{ percent = 25, bonusRatio = 0.15 },
	{ percent = 50, bonusRatio = 0.25 },
	{ percent = 75, bonusRatio = 0.40 },
	{ percent = 95, bonusRatio = 0.75 },
} :: { MilestoneDef }

-- Materials (BRIEF §6.6, §7.5)
export type MaterialDef = {
	id: string,
	name: string,
	minMassClass: number,
	impulseThreshold: number,
	brittleShatter: boolean,
	breakDamping: number,
	bounceRestitution: number,
	density: number,
	baseHealth: number,
	baseRubble: number,
	color: { number },
	robloxMaterial: string,
	transparency: number,
}

BalanceConfig.MATERIALS = {
	glass = {
		id = "glass",
		name = "Glass",
		minMassClass = 1,
		impulseThreshold = 4, -- Low threshold: shatters immediately on any real hit
		brittleShatter = true,
		breakDamping = 0.92,
		bounceRestitution = 0.25,
		density = 0.7,
		baseHealth = 25,
		baseRubble = 8,
		color = { 170, 225, 245 },
		robloxMaterial = "Glass",
		transparency = 0.35,
	},
	wood = {
		id = "wood",
		name = "Wood",
		minMassClass = 1,
		impulseThreshold = 14, -- Cracks visibly on light hits, breaks on solid hits
		brittleShatter = false,
		breakDamping = 0.74,
		bounceRestitution = 0.30,
		density = 1.0,
		baseHealth = 58,
		baseRubble = 15,
		color = { 176, 126, 78 },
		robloxMaterial = "WoodPlanks",
		transparency = 0,
	},
	stone = {
		id = "stone",
		name = "Stone",
		minMassClass = 3,
		impulseThreshold = 105, -- Resists weak/low-mass hits; deflects & sparks
		brittleShatter = false,
		breakDamping = 0.58,
		bounceRestitution = 0.42,
		density = 2.4,
		baseHealth = 210,
		baseRubble = 45,
		color = { 145, 145, 150 },
		robloxMaterial = "Concrete",
		transparency = 0,
	},
	steel = {
		id = "steel",
		name = "Steel",
		minMassClass = 5,
		impulseThreshold = 320, -- Heavy resistance; requires Iron Ball+ and real impulse
		brittleShatter = false,
		breakDamping = 0.48,
		bounceRestitution = 0.52,
		density = 4.5,
		baseHealth = 640,
		baseRubble = 135,
		color = { 95, 105, 118 },
		robloxMaterial = "Metal",
		transparency = 0,
	},
} :: { [string]: MaterialDef }

-- Projectile track (BRIEF §6.3 — 7 tiers)
export type ProjectileTierDef = {
	tier: number,
	id: string,
	name: string,
	mass: number,
	radius: number,
	massClass: number,
	rubbleMultiplier: number,
	cost: number,
	color: { number },
	material: string,
}

BalanceConfig.PROJECTILES = {
	{
		tier = 1,
		id = "pebble",
		name = "Pebble",
		mass = 1.0,
		radius = 1.2,
		massClass = 1,
		rubbleMultiplier = 1.0,
		cost = 0,
		color = { 150, 148, 142 },
		material = "Slate",
	},
	{
		tier = 2,
		id = "rock",
		name = "Rock",
		mass = 2.2,
		radius = 1.7,
		massClass = 2,
		rubbleMultiplier = 1.6,
		cost = 110, -- [PROPOSAL] <60s first upgrade
		color = { 130, 126, 120 },
		material = "Rock",
	},
	{
		tier = 3,
		id = "boulder",
		name = "Boulder",
		mass = 4.5,
		radius = 2.3,
		massClass = 3,
		rubbleMultiplier = 2.6,
		cost = 600, -- [PROPOSAL]
		color = { 112, 108, 104 },
		material = "Basalt",
	},
	{
		tier = 4,
		id = "spiked_boulder",
		name = "Spiked Boulder",
		mass = 8.0,
		radius = 2.7,
		massClass = 4,
		rubbleMultiplier = 4.2,
		cost = 2400, -- [PROPOSAL]
		color = { 98, 92, 98 },
		material = "Cobblestone",
	},
	{
		tier = 5,
		id = "iron_ball",
		name = "Iron Ball",
		mass = 14.0,
		radius = 3.0,
		massClass = 5,
		rubbleMultiplier = 6.8,
		cost = 9000, -- [PROPOSAL]
		color = { 82, 88, 96 },
		material = "Metal",
	},
	{
		tier = 6,
		id = "wrecking_ball",
		name = "Wrecking Ball",
		mass = 24.0,
		radius = 3.6,
		massClass = 6,
		rubbleMultiplier = 11.0,
		cost = 32000, -- [PROPOSAL]
		color = { 52, 56, 62 },
		material = "DiamondPlate",
	},
	{
		tier = 7,
		id = "lava_boulder",
		name = "Lava Boulder",
		mass = 40.0,
		radius = 4.2,
		massClass = 7,
		rubbleMultiplier = 18.0,
		cost = 110000, -- [PROPOSAL]
		color = { 235, 92, 28 },
		material = "Neon",
	},
} :: { ProjectileTierDef }

-- Launcher track (BRIEF §6.4 — 8 tiers)
export type LauncherTierDef = {
	tier: number,
	id: string,
	name: string,
	velocity: number,
	impulseScale: number,
	cost: number,
	accentColor: { number },
}

BalanceConfig.LAUNCHERS = {
	{
		tier = 1,
		id = "hand_slingshot",
		name = "Hand Slingshot",
		velocity = 58,
		impulseScale = 1.0,
		cost = 0,
		accentColor = { 166, 114, 68 },
	},
	{
		tier = 2,
		id = "reinforced_sling",
		name = "Reinforced Sling",
		velocity = 78,
		impulseScale = 1.55,
		cost = 95, -- [PROPOSAL] <60s first upgrade
		accentColor = { 130, 140, 152 },
	},
	{
		tier = 3,
		id = "catapult",
		name = "Catapult",
		velocity = 102,
		impulseScale = 2.4,
		cost = 500, -- [PROPOSAL]
		accentColor = { 155, 98, 52 },
	},
	{
		tier = 4,
		id = "trebuchet",
		name = "Trebuchet",
		velocity = 132,
		impulseScale = 3.7,
		cost = 2000, -- [PROPOSAL]
		accentColor = { 120, 82, 48 },
	},
	{
		tier = 5,
		id = "cannon",
		name = "Cannon",
		velocity = 170,
		impulseScale = 5.6,
		cost = 7600, -- [PROPOSAL]
		accentColor = { 62, 66, 72 },
	},
	{
		tier = 6,
		id = "rocket_launcher",
		name = "Rocket Launcher",
		velocity = 215,
		impulseScale = 8.4,
		cost = 25000, -- [PROPOSAL]
		accentColor = { 196, 56, 48 },
	},
	{
		tier = 7,
		id = "railgun",
		name = "Railgun",
		velocity = 275,
		impulseScale = 12.5,
		cost = 82000, -- [PROPOSAL]
		accentColor = { 46, 168, 232 },
	},
	{
		tier = 8,
		id = "space_cannon",
		name = "Space Cannon",
		velocity = 350,
		impulseScale = 18.5,
		cost = 240000, -- [PROPOSAL]
		accentColor = { 164, 92, 245 },
	},
} :: { LauncherTierDef }

-- Districts (BRIEF §6.7)
export type DistrictDef = {
	id: string,
	order: number,
	name: string,
	unlockCost: number,
	minProjectileTier: number,
	minLauncherTier: number,
	minPartsBroken: number,
	materials: { string },
	budgetScale: number,
	groundColor: { number },
}

BalanceConfig.DISTRICTS = {
	{
		id = "suburbia",
		order = 1,
		name = "Suburbia",
		unlockCost = 0,
		minProjectileTier = 1,
		minLauncherTier = 1,
		minPartsBroken = 0,
		materials = { "wood", "glass" },
		budgetScale = 1.0,
		groundColor = { 108, 168, 92 },
	},
	{
		id = "main_street",
		order = 2,
		name = "Main Street",
		unlockCost = 420, -- [PROPOSAL] unlockable in session 1
		minProjectileTier = 2,
		minLauncherTier = 2,
		minPartsBroken = 10,
		materials = { "glass", "wood", "stone" },
		budgetScale = 1.45,
		groundColor = { 118, 120, 126 },
	},
	{
		id = "construction_site",
		order = 3,
		name = "Construction Site",
		unlockCost = 4200, -- [PROPOSAL]
		minProjectileTier = 4,
		minLauncherTier = 4,
		minPartsBroken = 55,
		materials = { "wood", "stone", "steel" },
		budgetScale = 2.1,
		groundColor = { 168, 144, 106 },
	},
	{
		id = "downtown",
		order = 4,
		name = "Downtown",
		unlockCost = 38000, -- [PROPOSAL]
		minProjectileTier = 6,
		minLauncherTier = 6,
		minPartsBroken = 140,
		materials = { "glass", "stone", "steel" },
		budgetScale = 3.1,
		groundColor = { 92, 96, 106 },
	},
} :: { DistrictDef }

-- Landmark jackpot fields (BRIEF §6.7)
BalanceConfig.LANDMARK_JACKPOT_CHANCE = 0.12 -- [PROPOSAL]
BalanceConfig.LANDMARK_BUDGET_MULT = 1.55 -- [PROPOSAL]
BalanceConfig.LANDMARK_RUBBLE_MULT = 1.75 -- [PROPOSAL]
BalanceConfig.LANDMARK_KINDS = { "water_tower", "city_statue", "rocket_pad" }

-- CONDEMN prestige (BRIEF §6.10, §12.2)
BalanceConfig.CONDEMN_BONUS_PER_LEVEL = 0.25 -- [PROPOSAL] +25% permanent Rubble per level
BalanceConfig.CONDEMN_REQUIRED_DISTRICT = "downtown"
BalanceConfig.CONDEMN_REQUIRED_PROJECTILE_TIER = #BalanceConfig.PROJECTILES
BalanceConfig.CONDEMN_REQUIRED_LAUNCHER_TIER = #BalanceConfig.LAUNCHERS

-- Tower of the Day (BRIEF §6.10, §12.3)
BalanceConfig.DAILY_TOWER_THRESHOLD_PERCENT = 50 -- [PROPOSAL]
BalanceConfig.DAILY_TOWER_REWARD_RUBBLE = 500 -- [PROPOSAL]
BalanceConfig.DAILY_TOWER_TOP_N_FLAIR = 10

-- Monetization catalog (BRIEF §8 — exact prices, ZERO gameplay power/tiers sold)
export type ShopItemDef = {
	id: string,
	name: string,
	kind: "gamepass" | "skin" | "trail" | "rubble_pack",
	robuxPrice: number,
	productId: number, -- 0 until wired in Creator Hub
	rubbleGrant: number?,
	color: { number }?,
}

BalanceConfig.MONETIZATION = {
	double_rubble = {
		id = "double_rubble",
		name = "2x Rubble Pass",
		kind = "gamepass",
		robuxPrice = 149, -- BRIEF §8
		productId = 0,
	},
	vip = {
		id = "vip",
		name = "VIP Pass",
		kind = "gamepass",
		robuxPrice = 149, -- BRIEF §8
		productId = 0,
	},
	skin_neon = {
		id = "skin_neon",
		name = "Neon Pulse Skin",
		kind = "skin",
		robuxPrice = 49, -- BRIEF §8 (49-299)
		productId = 0,
		color = { 65, 235, 255 },
	},
	skin_gold = {
		id = "skin_gold",
		name = "Gold Skin",
		kind = "skin",
		robuxPrice = 149, -- BRIEF §8 (49-299)
		productId = 0,
		color = { 245, 200, 62 },
	},
	skin_chrome = {
		id = "skin_chrome",
		name = "Chrome Skin",
		kind = "skin",
		robuxPrice = 299, -- BRIEF §8 (49-299)
		productId = 0,
		color = { 222, 228, 236 },
	},
	trail_spark = {
		id = "trail_spark",
		name = "Spark Trail",
		kind = "trail",
		robuxPrice = 49, -- BRIEF §8 (49-199)
		productId = 0,
		color = { 255, 204, 72 },
	},
	trail_comet = {
		id = "trail_comet",
		name = "Comet Trail",
		kind = "trail",
		robuxPrice = 199, -- BRIEF §8 (49-199)
		productId = 0,
		color = { 96, 198, 255 },
	},
	rubble_pack_small = {
		id = "rubble_pack_small",
		name = "Pouch of Rubble",
		kind = "rubble_pack",
		robuxPrice = 9, -- BRIEF §8 (9-299)
		productId = 0,
		rubbleGrant = 250,
	},
	rubble_pack_medium = {
		id = "rubble_pack_medium",
		name = "Crate of Rubble",
		kind = "rubble_pack",
		robuxPrice = 49, -- BRIEF §8 (9-299)
		productId = 0,
		rubbleGrant = 1600,
	},
	rubble_pack_large = {
		id = "rubble_pack_large",
		name = "Truck of Rubble",
		kind = "rubble_pack",
		robuxPrice = 149, -- BRIEF §8 (9-299)
		productId = 0,
		rubbleGrant = 6000,
	},
	rubble_pack_mega = {
		id = "rubble_pack_mega",
		name = "Quarry of Rubble",
		kind = "rubble_pack",
		robuxPrice = 299, -- BRIEF §8 (9-299)
		productId = 0,
		rubbleGrant = 15000,
	},
} :: { [string]: ShopItemDef }

-- Redeem codes (BRIEF §6.10)
export type RedeemCodeDef = {
	rubble: number,
	skin: string?,
}

BalanceConfig.REDEEM_CODES = {
	LAUNCHDAY = { rubble = 150 },
	WRECKINGCREW = { rubble = 300 },
	TIMBER = { rubble = 75, skin = "skin_timber" },
} :: { [string]: RedeemCodeDef }

function BalanceConfig.getProjectile(tier: number): ProjectileTierDef
	local clamped = math.clamp(math.floor(tier), 1, #BalanceConfig.PROJECTILES)
	return BalanceConfig.PROJECTILES[clamped]
end

function BalanceConfig.getLauncher(tier: number): LauncherTierDef
	local clamped = math.clamp(math.floor(tier), 1, #BalanceConfig.LAUNCHERS)
	return BalanceConfig.LAUNCHERS[clamped]
end

function BalanceConfig.getDistrict(districtId: string): DistrictDef?
	for _, dist in BalanceConfig.DISTRICTS do
		if dist.id == districtId then
			return dist
		end
	end
	return nil
end

return BalanceConfig
