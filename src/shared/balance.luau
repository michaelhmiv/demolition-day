--!strict
--[[
	balance.luau — single server-read configuration table for Demolition Day v2.1.

	Implements BRIEF.md §4, §6, §7, §8, §9C, §10:
	- All [PROPOSAL] starting values live here so tuning happens in one place.
	- Anti-infinite law (§6.4d, §9C.10): fuel efficiency asymptotes strictly
	  below break-even, and combined fuel/shield yields from slots + destructible
	  resource props stay strictly below burn/damage rates at every distance band.
	- Monetization catalog (§8): speed, style, and convenience ONLY — zero track
	  levels, tiers, or permanent destruction power. Product IDs are 0 until the
	  owner's Creator Hub checklist at Stage 5.
]]

local balance = {}

--------------------------------------------------------------------------------
-- Physics & Collision Groups (carried from v5 verified plumbing)
--------------------------------------------------------------------------------
balance.COLLISION_GROUPS = {
	PROJECTILE = "Projectile",
	STRUCTURE = "Structure",
	DEBRIS = "Debris",
	DEFAULT = "Default",
}

export type CollisionRow = { [string]: boolean }
export type CollisionMatrix = { [string]: CollisionRow }

local projectileRow: CollisionRow = {
	Projectile = false,
	Structure = true,
	Debris = false,
	Default = true,
}
local structureRow: CollisionRow = {
	Projectile = true,
	Structure = true,
	Debris = false,
	Default = true,
}
local debrisRow: CollisionRow = {
	Projectile = false,
	Structure = false,
	Debris = false,
	Default = true,
}

local collisionMatrix: CollisionMatrix = {
	Projectile = projectileRow,
	Structure = structureRow,
	Debris = debrisRow,
}
balance.COLLISION_MATRIX = collisionMatrix

function balance.groupsCollide(groupA: string, groupB: string): boolean
	local row: CollisionRow? = balance.COLLISION_MATRIX[groupA]
	if row ~= nil then
		local collides: boolean? = row[groupB]
		if collides ~= nil then
			return collides
		end
	end
	return true
end

balance.PHYSICS = {
	AWAKE_PART_BUDGET = 150, -- BRIEF §6.8 / §7.3
	DEBRIS_LIFETIME_SECONDS = 2.0, -- 2-second shrink-out lifetime (#19)
	UNANCHOR_BATCH_SIZE = 10,
	MIN_PANEL_SIZE = 2.0,
	MAX_CANYON_SLOTS = 10, -- BRIEF §4B.19 (10 players in shared hub)
	COURSE_SPACING_STUDS = 220,
}

--------------------------------------------------------------------------------
-- Materials & Honest Physics Table (BRIEF §6.5)
--------------------------------------------------------------------------------
export type MaterialDef = {
	id: string,
	name: string,
	impulseThreshold: number,
	baseHealth: number,
	rubblePerDamage: number,
	hullCostPerImpulse: number,
	minMassClass: number,
	brittleShatter: boolean,
	breakDamping: number,
	bounceRestitution: number,
	robloxMaterial: string,
	color: { number }, -- { r, g, b } 0-255
}

balance.CRACK_THRESHOLD_LIGHT = 0.66
balance.CRACK_THRESHOLD_HEAVY = 0.33

balance.MATERIALS = {
	glass = {
		id = "glass",
		name = "Glass",
		impulseThreshold = 4,
		baseHealth = 22,
		rubblePerDamage = 1.0,
		hullCostPerImpulse = 0.018, -- v2.2 Row 50: lower early glass hull penalty
		minMassClass = 1,
		brittleShatter = true,
		breakDamping = 0.96,
		bounceRestitution = 0.25,
		robloxMaterial = "Glass",
		color = { 165, 225, 245 },
	},
	wood = {
		id = "wood",
		name = "Wood",
		impulseThreshold = 14,
		baseHealth = 68,
		rubblePerDamage = 1.35,
		hullCostPerImpulse = 0.10, -- v2.2 Row 50: lower early wood hull penalty for 45-90s starter runs
		minMassClass = 1,
		brittleShatter = false,
		breakDamping = 0.86,
		bounceRestitution = 0.42,
		robloxMaterial = "WoodPlanks",
		color = { 184, 132, 82 },
	},
	stone = {
		id = "stone",
		name = "Stone",
		impulseThreshold = 42,
		baseHealth = 165,
		rubblePerDamage = 2.1,
		hullCostPerImpulse = 0.48,
		minMassClass = 2,
		brittleShatter = false,
		breakDamping = 0.72,
		bounceRestitution = 0.62,
		robloxMaterial = "Concrete",
		color = { 138, 140, 146 },
	},
	steel = {
		id = "steel",
		name = "Steel",
		impulseThreshold = 95,
		baseHealth = 320,
		rubblePerDamage = 3.2,
		hullCostPerImpulse = 0.74,
		minMassClass = 3,
		brittleShatter = false,
		breakDamping = 0.60,
		bounceRestitution = 0.78,
		robloxMaterial = "Metal",
		color = { 92, 102, 118 },
	},
} :: { [string]: MaterialDef }

--------------------------------------------------------------------------------
-- Flight, Canyon Bounds, Destruction Chain & Payout Formula (BRIEF §6.2-6.11)
--------------------------------------------------------------------------------
balance.FLIGHT = {
	BASE_CRUISE_SPEED = 56, -- studs/sec (~meters/sec)
	MIN_THROTTLE = 0.50,
	MAX_THROTTLE = 1.65, -- noticeable throttle speed burst (#44)
	CRUISE_THROTTLE = 1.0,
	BASE_FUEL_CAPACITY = 100,
	BASE_FUEL_BURN_PER_SEC = 3.55, -- v2.3 Row 227: tuned run pacing & anti-infinite Monte Carlo (§9C.10)
	THROTTLE_BURN_EXPONENT = 1.35, -- faster throttle burns more fuel
	SPEED_BURN_SCALE = 1.08, -- faster engines burn more fuel per meter (§4A.4)
	AIR_BRAKE_SPEED_MULT = 0.32, -- v2.3 Row 232: sharper deceleration for precision Core Lock aim
	AIR_BRAKE_FUEL_PER_SEC = 1.8,
	SPUTTER_FUEL_RATIO = 0.15, -- BRIEF §6.6 unmistakable 15% sputter
	FUEL_GRACE_GLIDE_SECONDS = 0.75, -- v2.2 Row 50: 0.75s engine-out glide for photo-finishes
	PANEL_INVULN_SECONDS = 0.25, -- 0.25s post-impact invuln per panel (#20)
	BASE_HULL_INTEGRITY = 100,
	BASE_TURN_RATE = 32, -- lateral studs/s at full steer
	BASE_PITCH_RATE = 26, -- vertical studs/s at full steer
	BASE_MAGNET_RADIUS = 10.5, -- forgiving pickup magnet sphere (#16)
	ROCKET_RADIUS = 2.6, -- matches visible rocket fuselage + fins (#11)
	CANYON_HALF_WIDTH = 44,
	CANYON_CEILING_Y = 72,
	GROUND_LETHAL_Y = 2.5,
	ROOFTOP_GRACE_SECONDS = 0.45,
	UPDRAFT_LIFT_PER_SEC = 38, -- strong readable thermal lift (#48)
	UPDRAFT_FUEL_SAVE_FACTOR = 0.72, -- updraft reduces burn while inside
	UPDRAFT_DURATION_PER_VENT = 0.75,
	GRAVITY_DRAG_Y = -2.2, -- gentle natural sink requiring active flight/updrafts
	AUTO_LEVEL_RATE = 4.2, -- gentle auto-level when stick released (#46)
	WALL_BOUNCE_IMPULSE = 22, -- soft-bounce wall/ceiling deflection (#47)
}

balance.DESTRUCTION_CHAIN = {
	WINDOW_SECONDS = 2.8, -- BRIEF §6.5 starting proposal 2.5-3.0s
	TIERS = {
		{ minHits = 1, multiplier = 1 },
		{ minHits = 2, multiplier = 2 },
		{ minHits = 4, multiplier = 3 },
		{ minHits = 7, multiplier = 5 },
	},
}

balance.PAYOUT = {
	DAMAGE_TO_RUBBLE_RATE = 0.105, -- v2.3 Row 227: smooth multi-session Rubble payout curve
	DISTANCE_RUBBLE_PER_METER = 0.012, -- minor distance stream
	WEAK_POINT_MULTIPLIER = 1.5,
	CORE_PRECISION_MULTIPLIER = 1.55, -- v2.2 Row 49: scaled smoothly by band & chain (no early 21k exploit)
	SCORE_PICKUP_BASE_RUBBLE = 28,
	EXPLOSIVE_BLAST_RADIUS = 18,
	EXPLOSIVE_HULL_COST_MULT = 0.25, -- low hull cost per BRIEF §6.4b
	EXPLOSIVE_BONUS_DAMAGE = 140,
	FRIEND_BONUS_MULT = 1.10, -- v2.3 Row 235: +10% Rubble when playing with friends in server
}

balance.PICKUPS = {
	FUEL_CELL_BASE_RESTORE = 6.2,
	SHIELD_CELL_BASE_RESTORE = 7.0,
	TANKER_FUEL_BASE_RESTORE = 8.0,
	DEPOT_SHIELD_BASE_RESTORE = 9.0,
	SCORE_CELL_BASE_RUBBLE = 28,
}

balance.EMERGENCY_REFUEL = {
	MAX_PER_RUN = 1, -- BRIEF §6.6 hard cap
	FUEL_RESTORE_FRACTION = 0.55,
	HULL_RESTORE_FRACTION = 0.50,
	PRICE_ROBUX = 25,
	COUNTDOWN_SECONDS = 4, -- Fix Pass 4 row 7: clear 4-second countdown popup
}

--------------------------------------------------------------------------------
-- Fixed Theme Rotation & Escalating Distance Bands (BRIEF §6.3-6.4)
--------------------------------------------------------------------------------
balance.SEGMENT_LENGTH_STUDS = 68

balance.THEME_ROTATION = {
	"suburbia",
	"main_street",
	"construction",
	"downtown",
	"landmark",
}

balance.SEGMENTS_PER_STRETCH = 6

export type DistanceBand = {
	id: string,
	minDistance: number,
	maxDistance: number, -- math.huge for final band
	materialWeights: { glass: number, wood: number, stone: number, steel: number },
	densityTarget: number, -- target structures per segment
	coreValueMult: number,
	slotChance: number, -- probability a segment spawns a pickup slot
	slotWeights: { fuel: number, shield: number, score: number, empty: number },
	tankerChance: number, -- destructible fuel tanker spawn rate per segment
	depotChance: number, -- destructible shield depot spawn rate per segment
	explosiveChance: number,
	updraftChance: number,
	scarcityMult: number, -- scales pickup yield down with distance
}

-- Carefully tuned to satisfy BRIEF §6.4d / §9C.10 (strictly net-negative fuel &
-- shield economy even for an optimal-dodge collector bot at max Engine build).
balance.DISTANCE_BANDS = {
	{
		id = "band_1_opener",
		minDistance = 0,
		maxDistance = 1200,
		materialWeights = { glass = 0.52, wood = 0.36, stone = 0.12, steel = 0.00 },
		densityTarget = 3.0,
		coreValueMult = 0.35, -- v2.2 Row 49: early stretch cores pay ~30-120 RBL, never 21,000 RBL
		slotChance = 0.68,
		slotWeights = { fuel = 0.22, shield = 0.16, score = 0.26, empty = 0.36 },
		tankerChance = 0.07,
		depotChance = 0.06,
		explosiveChance = 0.22,
		updraftChance = 0.24,
		scarcityMult = 1.0,
	},
	{
		id = "band_2_mid",
		minDistance = 1200,
		maxDistance = 3000,
		materialWeights = { glass = 0.30, wood = 0.38, stone = 0.26, steel = 0.06 },
		densityTarget = 3.8,
		coreValueMult = 0.85,
		slotChance = 0.62,
		slotWeights = { fuel = 0.18, shield = 0.14, score = 0.28, empty = 0.40 },
		tankerChance = 0.06,
		depotChance = 0.05,
		explosiveChance = 0.26,
		updraftChance = 0.22,
		scarcityMult = 0.86,
	},
	{
		id = "band_3_deep",
		minDistance = 3000,
		maxDistance = 6000,
		materialWeights = { glass = 0.18, wood = 0.30, stone = 0.34, steel = 0.18 },
		densityTarget = 4.4,
		coreValueMult = 1.45,
		slotChance = 0.56,
		slotWeights = { fuel = 0.11, shield = 0.11, score = 0.28, empty = 0.50 },
		tankerChance = 0.045,
		depotChance = 0.035,
		explosiveChance = 0.28,
		updraftChance = 0.18,
		scarcityMult = 0.60,
	},
	{
		id = "band_4_abyss",
		minDistance = 6000,
		maxDistance = math.huge,
		materialWeights = { glass = 0.10, wood = 0.22, stone = 0.38, steel = 0.30 },
		densityTarget = 5.0,
		coreValueMult = 2.5,
		slotChance = 0.48,
		slotWeights = { fuel = 0.08, shield = 0.09, score = 0.30, empty = 0.53 },
		tankerChance = 0.035,
		depotChance = 0.025,
		explosiveChance = 0.30,
		updraftChance = 0.15,
		scarcityMult = 0.44,
	},
} :: { DistanceBand }

function balance.getDistanceBand(distanceMeters: number): DistanceBand
	local d = math.max(0, distanceMeters)
	for _, band in balance.DISTANCE_BANDS do
		if d >= band.minDistance and d < band.maxDistance then
			return band
		end
	end
	return balance.DISTANCE_BANDS[#balance.DISTANCE_BANDS]
end

--------------------------------------------------------------------------------
-- Four Upgrade Tracks (~18 lines), Tier Behaviors & Morphs (BRIEF §6.7)
--------------------------------------------------------------------------------
export type UpgradeLineDef = {
	id: string,
	trackId: string,
	name: string,
	maxLevel: number,
	baseCost: number,
	costGrowth: number,
	perLevelDelta: number,
	asymptoteCap: number?, -- optional cap (e.g. fuel efficiency strictly < break-even)
}

export type TierBehaviorDef = {
	id: string,
	trackId: string,
	name: string,
	description: string,
	requiredTrackLevelSum: number,
}

balance.TRACK_ORDER = { "engine", "hull", "warhead", "guidance" }

balance.UPGRADE_LINES = {
	-- ENGINE (4 lines)
	{
		id = "tank_capacity",
		trackId = "engine",
		name = "Fuel Tank Capacity",
		maxLevel = 10,
		baseCost = 25, -- affordable after Run 1
		costGrowth = 1.58,
		perLevelDelta = 22, -- +22 fuel per level (100 -> 320)
	},
	{
		id = "fuel_efficiency",
		trackId = "engine",
		name = "Fuel Efficiency",
		maxLevel = 10,
		baseCost = 35,
		costGrowth = 1.62,
		perLevelDelta = 0.036, -- asymptotic reduction, capped strictly below break-even
		asymptoteCap = 0.24,
	},
	{
		id = "throttle_power",
		trackId = "engine",
		name = "Throttle Power",
		maxLevel = 10,
		baseCost = 30,
		costGrowth = 1.60,
		perLevelDelta = 5.0, -- +5.0 studs/s per level (56 -> 106)
	},
	{
		id = "cell_potency",
		trackId = "engine",
		name = "Fuel Cell Potency",
		maxLevel = 10,
		baseCost = 40,
		costGrowth = 1.62,
		perLevelDelta = 0.05, -- +5% per level (capped <= +35%)
		asymptoteCap = 0.35,
	},

	-- HULL (5 lines)
	{
		id = "max_integrity",
		trackId = "hull",
		name = "Max Hull Integrity",
		maxLevel = 10,
		baseCost = 25,
		costGrowth = 1.58,
		perLevelDelta = 28, -- 100 -> 380
	},
	{
		id = "flat_armor",
		trackId = "hull",
		name = "Flat Armor",
		maxLevel = 10,
		baseCost = 35,
		costGrowth = 1.60,
		perLevelDelta = 0.65, -- v2.3 Row 2/226: meaningful armor without zeroing heavy hits
	},
	{
		id = "heavy_plating",
		trackId = "hull",
		name = "Stone & Steel Plating",
		maxLevel = 10,
		baseCost = 45,
		costGrowth = 1.64,
		perLevelDelta = 0.042, -- % reduction on stone/steel hull cost
		asymptoteCap = 0.38,
	},
	{
		id = "shield_potency",
		trackId = "hull",
		name = "Shield Cell Potency",
		maxLevel = 10,
		baseCost = 40,
		costGrowth = 1.60,
		perLevelDelta = 0.065,
		asymptoteCap = 0.65,
	},
	{
		id = "hull_regen",
		trackId = "hull",
		name = "Nano-Hull Patch",
		maxLevel = 8,
		baseCost = 80,
		costGrowth = 1.68,
		perLevelDelta = 0.055, -- v2.3 Row 2/226: nerfed regen (max ~0.32/s) so Hull Zero is a real threat
		asymptoteCap = 0.32,
	},

	-- WARHEAD (5 lines)
	{
		id = "mass_class",
		trackId = "warhead",
		name = "Warhead Mass Class",
		maxLevel = 10,
		baseCost = 25,
		costGrowth = 1.62,
		perLevelDelta = 0.35, -- 1.0 -> 4.5 (unlocks stone at lvl 3, steel at lvl 6)
	},
	{
		id = "splash_radius",
		trackId = "warhead",
		name = "Splash Blast Radius",
		maxLevel = 10,
		baseCost = 40,
		costGrowth = 1.62,
		perLevelDelta = 1.4, -- studs of AoE collapse
	},
	{
		id = "weak_point_mult",
		trackId = "warhead",
		name = "Core & Weak-Point Focus",
		maxLevel = 10,
		baseCost = 35,
		costGrowth = 1.60,
		perLevelDelta = 0.12, -- +12% precision multiplier per level
	},
	{
		id = "ricochet_mastery",
		trackId = "warhead",
		name = "Ricochet Mastery",
		maxLevel = 10,
		baseCost = 35,
		costGrowth = 1.60,
		perLevelDelta = 1.0, -- bounces, energy retention & ricochet damage %
	},
	{
		id = "penetration",
		trackId = "warhead",
		name = "Glass/Wood Penetration",
		maxLevel = 10,
		baseCost = 30,
		costGrowth = 1.58,
		perLevelDelta = 0.04, -- reduces velocity loss through glass/wood
		asymptoteCap = 0.35,
	},

	-- GUIDANCE (4 lines)
	{
		id = "turn_rate",
		trackId = "guidance",
		name = "Steering Fins",
		maxLevel = 10,
		baseCost = 25,
		costGrowth = 1.56,
		perLevelDelta = 3.2,
	},
	{
		id = "throttle_response",
		trackId = "guidance",
		name = "Throttle Response",
		maxLevel = 10,
		baseCost = 30,
		costGrowth = 1.58,
		perLevelDelta = 0.12,
	},
	{
		id = "magnet_radius",
		trackId = "guidance",
		name = "Pickup Magnet Radius",
		maxLevel = 10,
		baseCost = 35,
		costGrowth = 1.60,
		perLevelDelta = 1.25, -- widens catch zone without moving slots
	},
	{
		id = "air_brake",
		trackId = "guidance",
		name = "Air-Brake Thrusters",
		maxLevel = 10,
		baseCost = 35,
		costGrowth = 1.60,
		perLevelDelta = 0.06,
		asymptoteCap = 0.50,
	},
} :: { UpgradeLineDef }

balance.UPGRADE_LINES_BY_ID = {} :: { [string]: UpgradeLineDef }
for _, line in balance.UPGRADE_LINES do
	balance.UPGRADE_LINES_BY_ID[line.id] = line
end

balance.TIER_BEHAVIORS = {
	{
		id = "engine_afterburner",
		trackId = "engine",
		name = "Afterburner",
		description = "High-throttle flight gains +12% speed at reduced burn penalty.",
		requiredTrackLevelSum = 4,
	},
	{
		id = "engine_thermal_surge",
		trackId = "engine",
		name = "Thermal Surge",
		description = "Thermal updrafts restore extra lift and burst speed.",
		requiredTrackLevelSum = 12,
	},
	{
		id = "hull_ablative",
		trackId = "hull",
		name = "Ablative Plating",
		description = "First stone impact each run costs zero hull integrity.",
		requiredTrackLevelSum = 4,
	},
	{
		id = "hull_reactive_shell",
		trackId = "hull",
		name = "Reactive Shell",
		description = "Breaking stone or steel refunds 8% of hull impact cost (max 3 HP).",
		requiredTrackLevelSum = 12,
	},
	{
		id = "warhead_shockwave",
		trackId = "warhead",
		name = "Shockwave",
		description = "First impact each run emits a collapsing shockwave pulse.",
		requiredTrackLevelSum = 4,
	},
	{
		id = "warhead_ignition",
		trackId = "warhead",
		name = "Ignition",
		description = "High-speed wood strikes ignite for bonus burn damage.",
		requiredTrackLevelSum = 12,
	},
	{
		id = "guidance_vectored",
		trackId = "guidance",
		name = "Vectored Assist",
		description = "Post-deflection heading assist makes ricochet lines flyable.",
		requiredTrackLevelSum = 4,
	},
	{
		id = "guidance_core_lock",
		trackId = "guidance",
		name = "Core Lock",
		description = "Air-braking nudges alignment toward nearby cores.",
		requiredTrackLevelSum = 12,
	},
} :: { TierBehaviorDef }

balance.LOADOUTS = {
	FREE_SLOTS = 2, -- BRIEF §6.7
	EXTRA_PASS_SLOTS = 4, -- Total 6 with Extra Build Loadout Slots pass
}

--------------------------------------------------------------------------------
-- Meta: Demolition Contracts, CONDEMN, Course of the Day (BRIEF §6.10)
--------------------------------------------------------------------------------
balance.CONDEMN = {
	LIFETIME_DAMAGE_THRESHOLD = 45000, -- unlocks CONDEMN prestige
	MULTIPLIER_PER_LEVEL = 0.25, -- permanent +25% Rubble per level
}

balance.CONTRACTS = {
	ACTIVE_COUNT = 3, -- BRIEF §6.10 always 3 active Contracts
	TEMPLATES = {
		{
			id = "shatter_glass_25",
			metric = "glass_broken",
			target = 25,
			rewardRubble = 55,
			title = "Shatter 25 Glass Panels",
		},
		{
			id = "chain_3x",
			metric = "max_chain_mult",
			target = 3,
			rewardRubble = 70,
			title = "Reach a 3x Destruction Chain",
		},
		{
			id = "chain_5x",
			metric = "max_chain_mult",
			target = 5,
			rewardRubble = 150,
			title = "Hit a 5x Destruction Chain",
		},
		{
			id = "use_updraft_2",
			metric = "updrafts_used",
			target = 2,
			rewardRubble = 60,
			title = "Ride 2 Thermal Updrafts",
		},
		{
			id = "detonate_explosives_2",
			metric = "explosives_detonated",
			target = 2,
			rewardRubble = 85,
			title = "Detonate 2 Propane Depots",
		},
		{
			id = "tanker_drops_2",
			metric = "tankers_destroyed",
			target = 2,
			rewardRubble = 95,
			title = "Destroy 2 Fuel Tankers",
		},
		{
			id = "break_wood_15",
			metric = "wood_broken",
			target = 15,
			rewardRubble = 75,
			title = "Smash 15 Wood Frames",
		},
		{
			id = "smash_cores_2",
			metric = "cores_destroyed",
			target = 2,
			rewardRubble = 120,
			title = "Destroy 2 High-Value Cores",
		},
		{
			id = "fly_distance_1500",
			metric = "single_run_distance",
			target = 1500,
			rewardRubble = 90,
			title = "Fly 1,500m in One Run",
		},
	},
}

balance.COTD = {
	DAILY_SCORE_THRESHOLD = 3500,
	DAILY_THRESHOLD_RUBBLE = 250,
	TOP_10_FLAIR_ID = "flair_cotd_top10",
}

--------------------------------------------------------------------------------
-- Monetization Catalog — BRIEF §8 (Zero Power Items; Product IDs = 0 until Stage 5)
--------------------------------------------------------------------------------
export type MonetizationItem = {
	id: string,
	name: string,
	kind: "gamepass" | "devproduct",
	category: string,
	priceRobux: number,
	launchWeekPriceRobux: number?,
	productId: number, -- 0 placeholder until Creator Hub Stage 5
	grantsPower: boolean, -- MUST ALWAYS BE FALSE (BRIEF §5 L6)
	scaleRunMultiple: number?, -- for dynamically scaled Rubble packs
	benefitBullets: { string }?, -- Game Pass benefit bullets (Fix Pass 4 row 14)
	cosmeticSlot: string?, -- "skin" | "trail" | "shatter_fx" | "audio_fx"
	cosmeticId: string?,
}

balance.MONETIZATION = {
	-- Game Passes
	pass_2x_rubble = {
		id = "pass_2x_rubble",
		name = "2x Rubble Pass",
		kind = "gamepass",
		category = "speed",
		priceRobux = 249,
		launchWeekPriceRobux = 149,
		productId = 0,
		grantsPower = false,
		benefitBullets = {
			"Permanent 2x Rubble on every run payout",
			"Applies to pickups & end-of-run bonuses",
		},
	},
	pass_vip = {
		id = "pass_vip",
		name = "VIP Pass",
		kind = "gamepass",
		category = "style",
		priceRobux = 149,
		productId = 0,
		grantsPower = false,
		benefitBullets = {
			"VIP chat tag & gold hub aura",
			"Daily Rubble bonus & VIP rocket pad",
			"Style only — zero gameplay power",
		},
	},
	pass_extra_loadouts = {
		id = "pass_extra_loadouts",
		name = "Extra Build Loadout Slots",
		kind = "gamepass",
		category = "convenience",
		priceRobux = 119,
		productId = 0,
		grantsPower = false,
		benefitBullets = {
			"Unlock +4 Build Loadout slots (6 total)",
			"2 free presets included — swap builds in 1 tap",
		},
	},

	-- Dev Products (Speed / Social / Guarded Continue)
	prod_starter_pack = {
		id = "prod_starter_pack",
		name = "One-Time Starter Pack",
		kind = "devproduct",
		category = "starter",
		priceRobux = 59,
		productId = 0,
		grantsPower = false,
	},
	prod_2x_this_run = {
		id = "prod_2x_this_run",
		name = "2x This Run",
		kind = "devproduct",
		category = "impulse",
		priceRobux = 25,
		productId = 0,
		grantsPower = false,
	},
	prod_server_frenzy = {
		id = "prod_server_frenzy",
		name = "Server-Wide 2x Rubble Frenzy",
		kind = "devproduct",
		category = "social",
		priceRobux = 129,
		productId = 0,
		grantsPower = false,
	},
	prod_emergency_refuel = {
		id = "prod_emergency_refuel",
		name = "Emergency Refuel (Continue)",
		kind = "devproduct",
		category = "continue",
		priceRobux = 25,
		productId = 0,
		grantsPower = false,
	},

	-- Cosmetics (Skins, Trails, Shatter FX, Audio FX — rotating hub pedestals)
	cos_skin_hazard = {
		id = "cos_skin_hazard",
		name = "Hazard Stripe Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "hazard_stripe",
	},
	cos_skin_chrome = {
		id = "cos_skin_chrome",
		name = "Chrome Rocket Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "chrome",
	},
	cos_skin_gold = {
		id = "cos_skin_gold",
		name = "Solid Gold Rocket Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 249,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "gold",
	},
	cos_trail_flame = {
		id = "cos_trail_flame",
		name = "Flame Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "flame",
	},
	cos_trail_plasma = {
		id = "cos_trail_plasma",
		name = "Plasma Arc Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "plasma",
	},
	cos_shatter_comic = {
		id = "cos_shatter_comic",
		name = "Comic BOOM! Shatter FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "comic_boom",
	},
	cos_shatter_neon = {
		id = "cos_shatter_neon",
		name = "Neon Grid Shatter FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "neon_grid",
	},
	cos_audio_airhorn = {
		id = "cos_audio_airhorn",
		name = "Launch Airhorn Pack",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 0,
		grantsPower = false,
		cosmeticSlot = "audio_fx",
		cosmeticId = "airhorn",
	},

	-- Dynamically Scaled Rubble Packs (BRIEF §8 Robux band, never flat obsolete)
	rubble_pack_small = {
		id = "rubble_pack_small",
		name = "Small Rubble Crate",
		kind = "devproduct",
		category = "rubble_pack",
		priceRobux = 19,
		productId = 0,
		grantsPower = false,
		scaleRunMultiple = 10,
	},
	rubble_pack_medium = {
		id = "rubble_pack_medium",
		name = "Medium Rubble Crate",
		kind = "devproduct",
		category = "rubble_pack",
		priceRobux = 79,
		productId = 0,
		grantsPower = false,
		scaleRunMultiple = 30,
	},
	rubble_pack_large = {
		id = "rubble_pack_large",
		name = "Mega Rubble Vault",
		kind = "devproduct",
		category = "rubble_pack",
		priceRobux = 249,
		productId = 0,
		grantsPower = false,
		scaleRunMultiple = 100,
	},
} :: { [string]: MonetizationItem }

balance.STARTER_PACK = {
	MIN_RUNS_TO_OFFER = 3,
	SKIN_ID = "hazard_stripe",
	TRAIL_ID = "flame",
	BOOST_DURATION_SECONDS = 1800, -- 30 minutes 2x Rubble
	STARTER_RUBBLE_BONUS = 250,
}

balance.SERVER_FRENZY = {
	DURATION_SECONDS = 900, -- 15 minutes
	MULTIPLIER = 2.0,
}

balance.IMPULSE_2X_THIS_RUN = {
	RECENT_AVG_THRESHOLD_MULT = 1.5, -- shown on new PB or > 1.5x recent average
}

balance.REDEEM_CODES = {
	ROCKETDAY = { rubble = 120, cosmeticSlot = nil, cosmeticId = nil },
	DEMOLISH21 = { rubble = 200, cosmeticSlot = "trail", cosmeticId = "embers" },
}

-- Pre-built live-ops updates (BRIEF §6.10: first two pre-built before launch)
balance.LIVE_OPS_UPDATES = {
	{
		id = "update_01_skyway_overpass",
		name = "Skyway Overpass",
		archetypePack = { "skyway_arch", "glass_tunnel" },
		cosmeticIds = { "cos_trail_plasma", "cos_shatter_neon" },
	},
	{
		id = "update_02_refinery_blast",
		name = "Refinery Blast",
		archetypePack = { "fuel_refinery", "thermal_chimney" },
		cosmeticIds = { "cos_skin_gold", "cos_audio_airhorn" },
	},
}

-- v2.3 Row 88: Contract Streak Bonus (every 3 completed contracts -> scaled Rubble Crate)
balance.CONTRACT_STREAK = {
	TARGET_COUNT = 3,
	BASE_BONUS_RUBBLE = 500,
}

-- v2.3 Row 236: 7-Day Daily Login Reward Streak culminating in Day-7 exclusive skin
balance.DAILY_LOGIN_REWARDS = {
	{ day = 1, rubble = 75, label = "+75 RBL" },
	{ day = 2, rubble = 125, label = "+125 RBL" },
	{ day = 3, rubble = 200, label = "+200 RBL" },
	{ day = 4, rubble = 275, label = "+275 RBL" },
	{ day = 5, rubble = 350, label = "+350 RBL" },
	{ day = 6, rubble = 450, label = "+450 RBL" },
	{
		day = 7,
		rubble = 600,
		cosmeticSlot = "skin",
		cosmeticId = "daily_apex_carbon",
		label = "APEX CARBON SKIN",
	},
}

-- v2.3 Row 237: Milestone Achievements & Badges (badgeId = 0 until Creator Hub setup)
export type MilestoneDef = {
	id: string,
	name: string,
	metric: string,
	target: number,
	badgeId: number,
	rewardRubble: number,
	cosmeticSlot: string?,
	cosmeticId: string?,
}

local milestones: { MilestoneDef } = {
	{
		id = "dist_1000",
		name = "First 1,000m",
		metric = "best_distance",
		target = 1000,
		badgeId = 0,
		rewardRubble = 150,
		cosmeticSlot = nil,
		cosmeticId = nil,
	},
	{
		id = "dist_5000",
		name = "5,000m Club",
		metric = "best_distance",
		target = 5000,
		badgeId = 0,
		rewardRubble = 500,
		cosmeticSlot = "trail",
		cosmeticId = "neon_streak",
	},
	{
		id = "cores_100",
		name = "100 Cores Smashed",
		metric = "lifetime_cores",
		target = 100,
		badgeId = 0,
		rewardRubble = 400,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "starburst_gold",
	},
	{
		id = "first_condemn",
		name = "First Condemn",
		metric = "condemn_level",
		target = 1,
		badgeId = 0,
		rewardRubble = 300,
		cosmeticSlot = "skin",
		cosmeticId = "condemn_crimson",
	},
	{
		id = "win_5_races",
		name = "Win 5 Races",
		metric = "races_won",
		target = 5,
		badgeId = 0,
		rewardRubble = 450,
		cosmeticSlot = "trail",
		cosmeticId = "champion_gold",
	},
}
balance.MILESTONES = milestones

return balance
