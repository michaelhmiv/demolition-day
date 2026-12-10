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
		hullCostPerImpulse = 0.012, -- FP4 row 36: smoother early hull curve (glass near-free)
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
		hullCostPerImpulse = 0.085, -- FP4 row 36: wood hull cost softened (no early hull cliffs)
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
		hullCostPerImpulse = 0.40, -- FP4 row 36: stone raw cost softened; deep-band scaling keeps late hits threatening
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
		hullCostPerImpulse = 0.62, -- FP4 row 36: steel raw cost softened (see stone note)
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
	BASE_FUEL_BURN_PER_SEC = 4.20, -- FP4 row 37: +18% cruise burn; runs terminate ~60-120s, economy stays anti-infinite
	THROTTLE_BURN_EXPONENT = 1.35, -- faster throttle burns more fuel
	SPEED_BURN_SCALE = 1.30, -- FP4 row 37: fast/maxed engines burn more per meter (loaner tightening)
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
	UPDRAFT_FUEL_SAVE_FACTOR = 0.80, -- FP4 row 37: updrafts still save fuel but 28%->20% (tighter deep economy)
	UPDRAFT_DURATION_PER_VENT = 0.75,
	GRAVITY_DRAG_Y = -2.2, -- gentle natural sink requiring active flight/updrafts
	AUTO_LEVEL_RATE = 4.2, -- gentle auto-level when stick released (#46)
	WALL_BOUNCE_IMPULSE = 22, -- soft-bounce wall/ceiling deflection (#47)
}

balance.DESTRUCTION_CHAIN = {
	WINDOW_SECONDS = 2.5, -- FP4 row 49: strict 2.5s window with a visible drain timer (GameCore sends chainWindowRemaining/Duration)
	BASE_MAX_MULT = 5, -- FP4 row 49: chain caps at 5x...
	RICOCHET_CORE_MAX_MULT = 8, -- ...or 8x with the Pinball (Ricochet) Specialization Core
	TIERS = {
		{ minHits = 1, multiplier = 1 },
		{ minHits = 2, multiplier = 2 },
		{ minHits = 4, multiplier = 3 },
		{ minHits = 7, multiplier = 5 },
	},
	-- FP4 row 49: extended tiers available only to the Pinball Core.
	RICOCHET_TIERS = {
		{ minHits = 10, multiplier = 8 },
	},
}

balance.PAYOUT = {
	DAMAGE_TO_RUBBLE_RATE = 0.01, -- FP4 row 51: clean ratio — exactly 100 damage = 1 RBL at band 1 (deep bands scale via BAND_DAMAGE_RATE_MULT below)
	DISTANCE_RUBBLE_PER_METER = 0.02, -- FP4 row 50: visible distance stream (934m = +19 RBL at band 1; was 0.008); deep bands scale via BAND_DISTANCE_RATE_MULT
	WEAK_POINT_MULTIPLIER = 1.5,
	CORE_PRECISION_MULTIPLIER = 1.55, -- v2.2 Row 49: scaled smoothly by band & chain (no early 21k exploit)
	SCORE_PICKUP_BASE_RUBBLE = 20, -- FP4 row 27: score cells cut with base payouts
	EXPLOSIVE_BLAST_RADIUS = 18,
	EXPLOSIVE_HULL_COST_MULT = 0.25, -- low hull cost per BRIEF §6.4b
	EXPLOSIVE_BONUS_DAMAGE = 140,
	FRIEND_BONUS_MULT = 1.15, -- FP4 row 52: +15% PLAY WITH FRIENDS Rubble when a friend is in the server (displayed on Run Complete)
	GROUP_BONUS_MULT = 1.10, -- FP5 item 347: +10% Rubble for verified Railside Studio group members (GroupPerkClaimed)
	-- FP4 rows 27/48/51: deep-band damage converts at a higher rate so a deep
	-- Tier-4 run (2,000-5,000 RBL) out-pays early-stretch farming. With the
	-- row-51 base rate of 0.01 these keep the Slice 2a deep effective rates
	-- (0.020 / 0.032 / 0.050 RBL per damage at bands 2/3/4) while band 1 is
	-- exactly 100 damage = 1 RBL.
	BAND_DAMAGE_RATE_MULT = {
		band_1_opener = 1.0,
		band_2_mid = 2.0,
		band_3_deep = 3.2,
		band_4_abyss = 5.0,
	},
	-- FP4 row 50: the distance stream also scales by band, so the Distance
	-- Bonus line on Run Complete grows visibly the deeper you fly (distance
	-- flown in a band is attributed per band in RunCore.step).
	BAND_DISTANCE_RATE_MULT = {
		band_1_opener = 1.0,
		band_2_mid = 1.6,
		band_3_deep = 2.6,
		band_4_abyss = 4.0,
	},
	-- FP4 row 48: Core payout band multipliers (relative). Each band's
	-- coreValueMult equals 0.35 x its CORE_BAND_MULT, so surviving deeper is
	-- always more lucrative than early-stretch core farming.
	CORE_BAND_MULT = {
		band_1_opener = 1,
		band_2_mid = 2,
		band_3_deep = 4,
		band_4_abyss = 8,
	},
}

balance.PICKUPS = {
	FUEL_CELL_BASE_RESTORE = 6.2,
	SHIELD_CELL_BASE_RESTORE = 7.0,
	TANKER_FUEL_BASE_RESTORE = 8.0,
	DEPOT_SHIELD_BASE_RESTORE = 9.0,
	SCORE_CELL_BASE_RUBBLE = 20, -- FP4 row 27: score cells cut with base payouts
	-- FP4 row 302: high-altitude Sky Bonus Rings above tall towers (every 8th segment).
	SKY_BONUS_RUBBLE = 75,
	SKY_RING_Y = 58,
	SKY_RING_RADIUS = 7.5,
	SKY_RING_EVERY_N_SEGMENTS = 8,
}

-- FP4 Section 10 (rows 276-305): pickups, updrafts, distance gates and
-- VFX/audio juice numbers. Pure rules live in PickupJuice.lua; every client
-- surface and server check reads these single-source values.
balance.JUICE = {
	GATE_RIBBON_HEIGHT = 1.1, -- row 276: thin translucent ribbon, never a blocking bar
	GATE_RIBBON_TRANSPARENCY = 0.78,
	GATE_PYLON_WIDTH = 1.0,
	GATE_PYLON_TRANSPARENCY = 0.60,
	GATE_SHATTER_PARTICLES = 36,
	PICKUP_BEACON_HEIGHT = 56, -- row 278: tall thin light pillar over Fuel/Shield
	PICKUP_BEACON_TRANSPARENCY = 0.55,
	PICKUP_BEACON_VISIBLE_DISTANCE = 250, -- row 278: readable from 250+ studs
	PICKUP_BADGE_MAX_DISTANCE = 250, -- row 279
	PICKUP_BADGE_HIDE_DISTANCE = 18, -- row 279: badge fades out on approach
	PICKUP_BADGE_SIZE_PX = 28,
	PICKUP_BOB_AMPLITUDE = 0.9, -- row 277: bobbing 3D pickups
	PICKUP_SPIN_RATE = 2.4,
	CORE_BULLSEYE_SHOW_DISTANCE = 160, -- row 284: fade in only within 160 studs
	CORE_BULLSEYE_HIDE_DISTANCE = 25, -- row 284: hidden within 25 studs
	HITSTOP_STONE_SECONDS = 0.025, -- row 291: 20-30ms micro-hitstop
	HITSTOP_CORE_SECONDS = 0.030,
	MAGNET_PULL_SECONDS = 0.2, -- row 293: curved 0.2s pull into the fuselage
	PICKUP_HITBOX_MARGIN = 1.20, -- row 304: +20% forgiving catch margin
	PICKUP_FLASH_SECONDS = 0.25, -- row 294: screen-edge micro-flash
	STARBURST_SECONDS = 0.4, -- row 285: elastic pop-and-fade
	STARBURST_MAX_ACTIVE = 1,
	POPUP_MERGE_WINDOW_SECONDS = 0.12, -- row 287: merge rapid panel hits
	DEBRIS_SHRINK_SECONDS = 0.4, -- row 301: shrink over the final 0.4s of 2s life
	LOW_DEBRIS_AWAKE_CAP = 75, -- row 305: GRAPHICS LOW caps awake debris at 75
	LOW_DEBRIS_PARTICLE_SCALE = 0.5, -- row 305: particle counts halved
	UPDRAFT_BEAM_WIDTH = 2.4, -- row 283: bold swirling helices
	UPDRAFT_WHOOSH_PITCH = 1.35,
	SPUTTER_HAPTIC_GAP_SECONDS = 0.14, -- row 300: rhythmic double pulse
}

-- FP5 Section 12 (items 276-300): adaptive music stems, impact layering,
-- chain/gate/UI stingers, sputter rhythm, SoundGroups, spatial rolloff
-- and the Haptic Language. Pure rules live in AudioDesign.lua; the client
-- AudioController / FlightController / HudController read these values.
balance.AUDIO = {
	MUSIC_DUCK_DB = -4.0, -- item 277: -4 dB under massive Core/Propane blasts
	MUSIC_DUCK_SECONDS = 0.3, -- item 277: duck lasts 0.3s
	STEM_LAYER2_VOLUME = 0.16, -- item 276: Drums/Lead stem level
	STEM_LAYER3_VOLUME = 0.14, -- item 276: High-Energy Synth stem level
	RACE_FINAL_STRETCH_SECONDS = 15, -- item 276: Layer 3 kicks in for the final 15s
	DOPPLER_MIN_SPEED = 120, -- item 278: whoosh-by only at 120+ m/s
	DOPPLER_MAX_GAP_STUDS = 14, -- item 278: close skim past the tower/bridge face
	DOPPLER_TALL_MIN_HEIGHT = 18, -- item 278: tall Downtown tower threshold
	PITCH_JITTER_MIN = 0.92, -- item 280: repeated-hit pitch randomization band
	PITCH_JITTER_MAX = 1.08,
	LOW_HULL_RATIO = 0.25, -- item 288: alarm fires once crossing below 25% hull
	SOUND_GROUPS = { "Music", "SFX", "UI", "Ambience" }, -- item 290
	COMPRESSOR_THRESHOLD_DB = -18, -- item 290: master SFX compressor ceiling
	COMPRESSOR_RATIO = 6,
	COMPRESSOR_ATTACK_SECONDS = 0.01,
	COMPRESSOR_RELEASE_SECONDS = 0.25,
	PAD_LAUNCH_ROLLOFF_MIN = 12, -- item 291: spatial hub-pad launch audio
	PAD_LAUNCH_ROLLOFF_MAX = 140,
	FIREWORKS_ROLLOFF_MIN = 20, -- item 291: spatial hub fireworks audio
	FIREWORKS_ROLLOFF_MAX = 240,
	HAPTIC_GLASS_STRENGTH = 0.15, -- item 293: glass shatter tick
	HAPTIC_GLASS_SECONDS = 0.04,
	HAPTIC_HEAVY_STRENGTH = 0.45, -- item 293: wood/stone break thud
	HAPTIC_HEAVY_SECONDS = 0.08,
	HAPTIC_BLAST_STRENGTH = 0.85, -- item 293: core/propane blast kick
	HAPTIC_BLAST_SECONDS = 0.14,
	HAPTIC_GRAZE_STRENGTH = 0.20, -- item 293: near-miss double-tap
	HAPTIC_GRAZE_SECONDS = 0.05,
	HAPTIC_GRAZE_GAP_SECONDS = 0.09,
	HAPTIC_SPUTTER_STRENGTH = 0.30, -- item 293: sub-15% fuel rhythmic pulse
	HAPTIC_SPUTTER_SECONDS = 0.06,
}

-- FP5 Section 2 (items 26-50): flight-mechanics skill ceiling. Pure rules
-- live in FlightMechanics.lua; server RunCore, DamageModel, HitDetection
-- and client FlightController all read these single-source values. Level
-- cruise defaults (vy=0, no ground effect) leave the Monte Carlo burn
-- inputs untouched, so the anti-infinite gate stays exactly as tuned.
balance.FLIGHT_MECHANICS = {
	AIR_BRAKE_CAPACITOR_SECONDS = 3.0, -- item 27: the precious 3-second capacitor
	AIR_BRAKE_REGEN_PER_SEC = 1.5, -- item 26: feathered release regens immediately
	AIR_BRAKE_OVERHEAT_SECONDS = 2.0, -- only a full drain to 0% overheats (items 3/23/26)
	AIR_BRAKE_PRECISION_MULT = 1.15, -- item 27: +15% precision while braking
	NEAR_MISS_SURFACE_STUDS = 4.0, -- item 28: skim within 4 studs of stone/steel
	NEAR_MISS_CHARGE_SECONDS = 0.30, -- item 28: +10% of the 3s capacitor
	NEAR_MISS_CHAIN_REFRESH_SECONDS = 0.5, -- item 28: chain timer +0.5s
	DIVE_MIN_VY = -4.0, -- item 29: descent faster than this earns free speed
	DIVE_BONUS_PER_VY = 0.70, -- item 29: bonus studs/s per stud/s of excess descent
	DIVE_BONUS_MAX = 18.0,
	CLIMB_MIN_VY = 8.0, -- item 29: steep climb starts costing a little extra fuel
	CLIMB_FUEL_PER_VY = 0.002, -- item 29: +0.2% burn per stud/s of climb intent
	CLIMB_FUEL_MAX_MULT = 1.12,
	GROUND_EFFECT_MIN_ALTITUDE = 6.0, -- item 30: low lane band 6-10 studs
	GROUND_EFFECT_MAX_ALTITUDE = 10.0,
	GROUND_EFFECT_FUEL_MULT = 0.92, -- item 30: -8% burn in ground effect
	GROUND_EFFECT_STEADY_SECONDS = 0.5, -- item 30: must fly steady to earn it
	UPDRAFT_SLINGSHOT_SECONDS = 1.5, -- item 31: horizontal burst after vent exit
	UPDRAFT_SLINGSHOT_SPEED_MULT = 1.18,
	UPDRAFT_SLINGSHOT_MIN_THROTTLE = 1.10, -- item 31: THROTTLE held on exit
	RICOCHET_SHALLOW_DEG = 30, -- item 32: skim angle from surface plane (0=graze, 90=head-on)
	RICOCHET_HEADON_DEG = 60, -- item 32
	RICOCHET_SHALLOW_HULL_MULT = 0.35, -- item 32: shallow graze keeps hull loss minimal
	BANKING_WINDOW_SECONDS = 0.35, -- item 33: post-ricochet steering window
	BANKING_STEER_MULT = 1.40, -- item 33: +40% steering authority while banking
	BANKING_VECTOR_WINDOW_SECONDS = 0.50, -- item 33: Vectored tier extends the window
	BANKING_VECTOR_STEER_MULT = 1.60, -- item 33: Vectored tier strengthens it
	DOUBLE_BANK_MULT = 1.5, -- item 34: second consecutive ricochet
	TRIPLE_BANK_MULT = 2.25, -- item 34: third and later consecutive ricochet
	GLASS_PIERCING_MIN_BONUS = 0.20, -- item 35: penetration bonus (~12 levels) for 100% velocity
	ROOF_SKIP_BOUNCE_VY = 16.0, -- item 36: upward skip off a flat rooftop
	STALL_BUFFET_MARGIN = 5.0, -- item 37: buffet band above the air-brake floor speed
	STRAFE_TRIM_MAX_STUDS = 5.0, -- item 38: extra lateral trim while banked
	STRAFE_TRIM_MIN_STEER = 0.25, -- item 38: bank threshold on |steerX|
	LAUNCH_BOOST_WINDOW_SECONDS = 1.0, -- item 39: tap THROTTLE on IGNITION inside 1s
	LAUNCH_BOOST_SECONDS = 2.0, -- item 39: free 2-second starting surge
	LAUNCH_BOOST_SPEED_MULT = 1.22,
	LAUNCH_BOOST_MIN_THROTTLE = 1.10,
	LAUNCH_PITCH_GUARD_SECONDS = 3.0, -- item 40: gentle upward pitch out of the pad
	LAUNCH_PITCH_GUARD_MAX_ALTITUDE = 12.0,
	LAUNCH_PITCH_MIN_VY = 10.0,
	WALL_KICK_DEG = 8.0, -- item 41: heading nudged 8 degrees back toward centre
	CORE_PIERCE_MIN_SPEED = 130.0, -- item 42: Landmark Core destroyed above 130 m/s pierces
	THROTTLE_RAMP_SECONDS = 0.35, -- item 43: throttle slews over 0.35s, never snaps
	AIR_BRAKE_DEPLOY_SECONDS = 0.15, -- item 44: crisp 0.15s deceleration bite
	INPUT_BUFFER_SECONDS = 0.2, -- item 45: 0.2s grace on THROTTLE/AIR-BRAKE transitions
	PITCH_CAP_DEG = 38.0, -- item 46: vertical pitch capped at +/-38 degrees
	GLIDE_LEVEL_SINK_VY = -2.5, -- item 47: last-gasp glide trims nose near level
	REIGNITION_KICK_SPEED = 15.0, -- item 48: +15 m/s kick on fuel-cell reignition
	CLUTCH_SAVE_RUBBLE = 25, -- item 49: tiny Rubble bonus for a sub-5% fuel grab
	CLUTCH_SAVE_FUEL_RATIO = 0.05, -- item 49: below 5% remaining counts as clutch
}

-- FP5 Section 3 (items 51-75): destruction physics, structural
-- engineering and weak-point gameplay. Pure rules live in
-- DestructionPhysics.lua; DamageModel / CanyonGenerator / RunCore /
-- FieldBuilder and the client VFX all read these single-source values.
-- FP5 Section 5 (items 101-125): Specialization Core identity, cross-track
-- synergies, tier-behavior cadence rules and Garage presentation numbers.
-- Pure rules live in TrackSystem / GarageLayout / FlightMechanics; server,
-- client visuals and specs all read these single-source values.
balance.BUILD = {
	SYNERGY_MIN_EACH = 10, -- item 102: BOTH tracks of a pair at Lv10+ unlock the badge
	SLIPSTREAM_MIN_THROTTLE = 1.10, -- item 102: Slipstream efficiency only at high speed
	SLIPSTREAM_BURN_MULT = 0.90, -- item 102: +10% efficiency at high speed
	JUGGERNAUT_SYNERGY_CAPACITOR_FRACTION = 0.05, -- item 102: stone shatter restores +5% Air-Brake
	ABLATIVE_RECHARGE_METERS = 1000, -- item 105: Ablative Plating recharges every 1,000m
	NANO_REGEN_MIN_SPEED = 90, -- item 106: Nano-Hull Patch only above 90 m/s
	NANO_REGEN_MAX_FRACTION = 0.005, -- item 106: capped at +0.5% of max hull per second
	SHOCKWAVE_RECHARGE_EVERY_HITS = 10, -- item 107: recharge every 10th hit at 5x Chain
	THERMAL_SURGE_RIBBON_SECONDS = 3.0, -- item 104: cyan airflow ribbons wrap the wings for 3s
	PINBALL_BANKING_WINDOW_MULT = 1.5, -- item 101: Pinball post-bounce steering window
	PINBALL_BANKING_STEER_MULT = 1.20, -- item 101: Pinball post-bounce steering authority
	MARATHON_HIGH_BAND_BURN_MULT = 0.90, -- item 101: Marathon burns slower in deep bands
	MARATHON_HIGH_BAND_MIN_DISTANCE = 3000, -- item 101: deep bands start at 3,000m (Band 3)
	TEST_FLIGHT_RECOMMEND_RUNS = 5, -- item 112: recommendation shimmer for the first 5 runs
	EVOLUTION_MODAL_SECONDS = 1.0, -- item 123: Rocket Evolution! celebration shows for 1s
}

balance.DESTRUCT = {
	DOMINO_MULT = 1.25, -- item 51: falling-tower domino victim pays x1.25, zero hull
	DOMINO_MAX_RANGE_STUDS = 28, -- item 51: adjacent-building slam reach
	DOMINO_MIN_PRIMARY_BREAKS = 3, -- item 51: collapsing unit must lose 3+ parts first
	KEYSTONE_MIN_STORIES = 3, -- item 52: towers this tall get keystone columns
	SHRAPNEL_MIN_MASS_CLASS = 2.5, -- item 54: heavy Warhead builds only
	SHRAPNEL_AHEAD_MIN_STUDS = 10, -- item 54: building ahead of the struck one...
	SHRAPNEL_AHEAD_MAX_STUDS = 40, -- item 54: ...up to 40 studs further downrange (-Z)
	SHRAPNEL_LATERAL_MAX_STUDS = 14, -- item 54: shotgun cone half-width
	SHRAPNEL_HEALTH_RATIO = 0.66, -- item 54: pre-crack to the 66% crack state
	GLASS_SHARD_MIN = 6, -- item 55: triangular shards per shattered glass panel
	GLASS_SHARD_MAX = 8,
	SUPPORT_SNAP_DELAY_SECONDS = 0.12, -- item 56: upper slabs hang 0.12s before dropping
	CASCADE_EXPLOSIVE_STEP_DELAY = 0.09, -- item 58: rapid BOOM-BOOM-BOOM stagger
	PROPANE_CHAIN_RANGE_STUDS = 30, -- item 58: barrel-to-barrel chain reach (25 stud spacing)
	PROPANE_LINE_SPACING_STUDS = 25, -- item 58: scaffold propane line spacing
	PROPANE_LINE_COUNT = 3, -- item 58: barrels per chain-reaction line
	VAULT_MIN_SPEED = 110, -- item 62: Bank Vault shell cracks at/above this speed...
	VAULT_MIN_MASS_CLASS = 3.0, -- item 62: ...or under a Ram-weight Warhead
	VAULT_GOLD_BONUS_DAMAGE = 200, -- item 62: gleaming gold-bar core burst inside
	BILLBOARD_HULL_MULT = 0.25, -- item 63: rooftop billboard frames are near-free to shatter
	IGNITION_TICK_SECONDS = 1.0, -- item 66: BURN ticks at +1s/+2s across the 2s burn
	IGNITION_DURATION_SECONDS = 2.0, -- item 66: DoT burns for 2 seconds
	IGNITION_TICK_RUBBLE = 15, -- item 66: BURN +15 RBL per tick
	IMPACT_COOLDOWN_SECONDS = 0.3, -- item 68: per-structure hull-charge cooldown
	STRUCTURE_CLEARED_FRACTION = 0.75, -- item 74: >=75% of one building's mass in a pass
	STRUCTURE_CLEARED_BONUS_RUBBLE = 150, -- item 74: clean Structure Cleared! bonus
	DEBRIS_MAX_RESTITUTION = 0.25, -- item 73: debris thuds, never bounces like rubber
	DEBRIS_ANGULAR_DRAG = 1.8, -- item 72: exponential angular-drag coefficient (1/s)
}

-- FP5 Section 4 (items 76-100): procedural canyon design, set-pieces and
-- pacing grammar. Pure rules live in CanyonGenerator.lua / Landscape.lua;
-- the generator, FieldBuilder dressing and client lighting all read these
-- single-source values. Authored overlays (fork / interchange / gauntlet)
-- keep the cruise centre line and the band fuel rates untouched, so the
-- Monte Carlo anti-infinite gate inputs stay exactly as tuned.
balance.CANYON_FP5 = {
	FORK_EVERY_N_SEGMENTS = 5, -- item 76: Split-Lane Forks every ~340m (5 x 68 studs)
	FORK_RESIDUE = 3, -- segmentIndex % 5 == 3 (never a landmark-cadence segment)
	SIGHTLINE_AHEAD_STUDS = 60, -- item 84: read-and-react window ahead of a pickup/updraft
	SIGHTLINE_TALL_MIN_HEIGHT = 18, -- item 84: a "tower" unit spans at least this tall
	SIGHTLINE_CENTRE_TOLERANCE = 2, -- item 84: sightline span widening (studs) around a blocking part
	SAFE_TUBE_DIAMETER_STUDS = 18, -- item 99: collision-free flight tube diameter
	VALLEY_SEGMENTS_AFTER_LANDMARK = 2, -- item 86: ~136m of Breather Valley after each landmark
	INTERCHANGE_EVERY_N_SEGMENTS = 9, -- item 78: Over/Under Highway Interchange cadence
	INTERCHANGE_RESIDUE = 5,
	GAUNTLET_EVERY_N_SEGMENTS = 4, -- item 97: Deep-Band Steel Gauntlet cadence (band 4 only)
	GAUNTLET_RESIDUE = 1,
	GAUNTLET_GAP_HALF_WIDTH = 10, -- item 97: 20-stud centre gap between the steel frames
	MILEPOST_EVERY_METERS = 250, -- item 94: Rubble Mileposts on the roadside
	SILHOUETTE_AHEAD_SEGMENTS = 6, -- item 100: silhouette ~408 studs before its landmark
	MOVING_PROP_MIN_DISTANCE = 1500, -- item 91: moving props join at visual Band 3 (1,500m)
	TANKER_SIDELINE_MIN_X = 22, -- item 90: tankers sit on risk-priced sidelines, never dead-centre
	GLASS_RUSH_WEIGHT_BOOST = 1.9, -- item 98: Daily Course Twist biases (CotD only)
	TANKER_CANYON_BOOST = 1.8, -- item 98
	WIND_TUNNEL_BOOST = 1.8, -- item 98
	SKYBRIDGE_ALLEY_BIAS_CHANCE = 0.4, -- item 98
}

balance.EMERGENCY_REFUEL = {
	MAX_PER_RUN = 1, -- BRIEF §6.6 hard cap
	FUEL_RESTORE_FRACTION = 0.55,
	HULL_RESTORE_FRACTION = 0.50,
	PRICE_ROBUX = 25,
	COUNTDOWN_SECONDS = 4, -- Fix Pass 4 row 7: clear 4-second countdown popup
	-- FP5 item 205: post-Continue protection (1.5s bubble + 60-stud sweep).
	INVULNERABILITY_SECONDS = 1.5,
	SWEEP_FORWARD_STUDS = 60,
	SWEEP_CORRIDOR_RADIUS_STUDS = 14,
	-- FP5 item 204: near-miss PB/milestone copy fires within this gap.
	NEAR_MISS_GAP_METERS = 300,
}

-- FP5 Section 13 (items 301-325): FTUE + accessibility constants. Pure
-- rules live in FtueAccessibility.lua; RunCore's first-run payout floor,
-- the client Settings toggles and every surface below read these values.
balance.FTUE = {
	FIRST_RUN_MIN_RUBBLE = 35, -- item 304: Run 1 always affords Upgrade #1
	REDUCE_SHAKE_SCALE = 0.25, -- item 309: camera shake at 25% when reduced
	REFUEL_GUARD_SECONDS = 0.5, -- item 317: anti-accidental-tap guard window
}

--------------------------------------------------------------------------------
-- FP5 Section 14 (items 326-332): server anti-exploit guards. Pure rules
-- live in SecurityGuards.lua; RunCore/GameCore read these single-source
-- values. The Air-Brake capacitor itself (3.0s charge, item 26 regen,
-- 2.0s overheat) lives in FLIGHT_MECHANICS above.
--------------------------------------------------------------------------------
balance.SECURITY = {
	PICKUP_MAX_CLAIM_STUDS = 40, -- item 328: hard reject beyond 40 studs from the server rocket
	PICKUP_CLAIM_TOLERANCE_STUDS = 12, -- item 328: magnet catch radius + this speed-lag tolerance
	PICKUP_DESPAWN_SEGMENTS_BEHIND = 2, -- item 328: claims behind the despawn plane reject
	IMPACT_MAX_PER_SEC = 25, -- item 329: impossible hit rates (>25 panels/sec) reject
	IMPACT_SEGMENTS_BEHIND = 2, -- item 329: segment window (despawned segments reject)
	CHAIN_MAX_WINDOW_SECONDS = 2.8, -- item 330: server chain timestamps never exceed this
	TOKEN_BUCKET_CAPACITY = 30, -- item 332: per-player economy/social token bucket burst
	TOKEN_BUCKET_REFILL_PER_SEC = 10, -- item 332: token bucket refill
	SERVER_HEALTH_INTERVAL_SECONDS = 30, -- item 338: ServerHealth heartbeat cadence
	EXPONENTIAL_BACKOFF_BASE_SECONDS = 1.0, -- item 336: Roblox API retry backoff base
	EXPONENTIAL_BACKOFF_MAX_ATTEMPTS = 3, -- item 336: Roblox API retry ceiling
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
		coreValueMult = 0.35, -- FP4 row 48: 0.35 x CORE_BAND_MULT 1 (modest band-1 cores, never 21,000 RBL)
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
		coreValueMult = 0.70, -- FP4 row 48: 0.35 x CORE_BAND_MULT 2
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
		coreValueMult = 1.40, -- FP4 row 48: 0.35 x CORE_BAND_MULT 4
		slotChance = 0.56,
		slotWeights = { fuel = 0.10, shield = 0.11, score = 0.28, empty = 0.50 }, -- FP4 row 37: deep fuel scarcity
		tankerChance = 0.045,
		depotChance = 0.035,
		explosiveChance = 0.28,
		updraftChance = 0.18,
		scarcityMult = 0.52, -- FP4 row 37: deep-band scarcity tightened (was 0.60)
	},
	{
		id = "band_4_abyss",
		minDistance = 6000,
		maxDistance = math.huge,
		materialWeights = { glass = 0.10, wood = 0.22, stone = 0.38, steel = 0.30 },
		densityTarget = 5.0,
		coreValueMult = 2.80, -- FP4 row 48: 0.35 x CORE_BAND_MULT 8
		slotChance = 0.48,
		slotWeights = { fuel = 0.06, shield = 0.08, score = 0.30, empty = 0.53 }, -- FP4 row 37: abyss fuel/shield scarcity
		tankerChance = 0.035,
		depotChance = 0.025,
		explosiveChance = 0.30,
		updraftChance = 0.15,
		scarcityMult = 0.36, -- FP4 row 37: abyss scarcity tightened (was 0.44)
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
	-- FP4 rows 28/30: depth is 20 levels on every line. baseCost is the
	-- Level-1 price on the anchor curve (35 x line scale, see
	-- UPGRADE_COST_ANCHORS below); perLevelDelta is rescaled (~55% of the old
	-- 10-level deltas) so a maxed line lands near the old maxed stats while
	-- progression feels deep. costGrowth is legacy metadata (anchor curve
	-- drives actual prices in TrackSystem.getUpgradeCost).
	-- ENGINE (4 lines)
	{
		id = "tank_capacity",
		trackId = "engine",
		name = "Fuel Tank Capacity",
		maxLevel = 20,
		baseCost = 35, -- Lv1 = 35 RBL (row 28 anchor, scale 1.0); affordable after Run 1
		costGrowth = 1.58,
		perLevelDelta = 12, -- +12 fuel per level (100 -> 340)
	},
	{
		id = "fuel_efficiency",
		trackId = "engine",
		name = "Fuel Efficiency",
		maxLevel = 20,
		baseCost = 49,
		costGrowth = 1.62,
		perLevelDelta = 0.022, -- asymptotic reduction, capped strictly below break-even
		asymptoteCap = 0.24,
	},
	{
		id = "throttle_power",
		trackId = "engine",
		name = "Throttle Power",
		maxLevel = 20,
		baseCost = 42,
		costGrowth = 1.60,
		perLevelDelta = 3.0, -- +3.0 studs/s per level (56 -> 116)
	},
	{
		id = "cell_potency",
		trackId = "engine",
		name = "Fuel Cell Potency",
		maxLevel = 20,
		baseCost = 56,
		costGrowth = 1.62,
		perLevelDelta = 0.03, -- capped at +35%
		asymptoteCap = 0.35,
	},

	-- HULL (5 lines)
	{
		id = "max_integrity",
		trackId = "hull",
		name = "Max Hull Integrity",
		maxLevel = 20,
		baseCost = 35,
		costGrowth = 1.58,
		perLevelDelta = 16, -- 100 -> 420
	},
	{
		id = "flat_armor",
		trackId = "hull",
		name = "Flat Armor",
		maxLevel = 20,
		baseCost = 49,
		costGrowth = 1.60,
		perLevelDelta = 0.38, -- meaningful armor without zeroing heavy hits
	},
	{
		id = "heavy_plating",
		trackId = "hull",
		name = "Stone & Steel Plating",
		maxLevel = 20,
		baseCost = 63,
		costGrowth = 1.64,
		perLevelDelta = 0.026, -- % reduction on stone/steel hull cost
		asymptoteCap = 0.38,
	},
	{
		id = "shield_potency",
		trackId = "hull",
		name = "Shield Cell Potency",
		maxLevel = 20,
		baseCost = 56,
		costGrowth = 1.60,
		perLevelDelta = 0.04,
		asymptoteCap = 0.65,
	},
	{
		id = "hull_regen",
		trackId = "hull",
		name = "Nano-Hull Patch",
		maxLevel = 20,
		baseCost = 112,
		costGrowth = 1.68,
		perLevelDelta = 0.035, -- nerfed regen (max ~0.28/s + tier bonus) so Hull Zero is a real threat
		asymptoteCap = 0.32,
	},

	-- WARHEAD (5 lines)
	{
		id = "mass_class",
		trackId = "warhead",
		name = "Warhead Mass Class",
		maxLevel = 20,
		baseCost = 35,
		costGrowth = 1.62,
		perLevelDelta = 0.18, -- 1.0 -> 4.6 (unlocks stone early, steel mid-track)
	},
	{
		id = "splash_radius",
		trackId = "warhead",
		name = "Splash Blast Radius",
		maxLevel = 20,
		baseCost = 56,
		costGrowth = 1.62,
		perLevelDelta = 0.55, -- studs of AoE collapse per level (0 -> 11)
	},
	{
		id = "weak_point_mult",
		trackId = "warhead",
		name = "Core & Weak-Point Focus",
		maxLevel = 20,
		baseCost = 49,
		costGrowth = 1.60,
		perLevelDelta = 0.06, -- +6% precision multiplier per level
	},
	{
		id = "ricochet_mastery",
		trackId = "warhead",
		name = "Ricochet Mastery",
		maxLevel = 20,
		baseCost = 49,
		costGrowth = 1.60,
		perLevelDelta = 0.09, -- ricochet damage % per level (bounces/retention in TrackSystem.computeStats)
	},
	{
		id = "penetration",
		trackId = "warhead",
		name = "Glass/Wood Penetration",
		maxLevel = 20,
		baseCost = 42,
		costGrowth = 1.58,
		perLevelDelta = 0.025, -- reduces velocity loss through glass/wood
		asymptoteCap = 0.35,
	},

	-- GUIDANCE (4 lines)
	{
		id = "turn_rate",
		trackId = "guidance",
		name = "Steering Fins",
		maxLevel = 20,
		baseCost = 35,
		costGrowth = 1.56,
		perLevelDelta = 2.0,
	},
	{
		id = "throttle_response",
		trackId = "guidance",
		name = "Throttle Response",
		maxLevel = 20,
		baseCost = 42,
		costGrowth = 1.58,
		perLevelDelta = 0.08,
	},
	{
		id = "magnet_radius",
		trackId = "guidance",
		name = "Pickup Magnet Radius",
		maxLevel = 20,
		baseCost = 49,
		costGrowth = 1.60,
		perLevelDelta = 0.8, -- widens catch zone without moving slots
	},
	{
		id = "air_brake",
		trackId = "guidance",
		name = "Air-Brake Thrusters",
		maxLevel = 20,
		baseCost = 49,
		costGrowth = 1.60,
		perLevelDelta = 0.04,
		asymptoteCap = 0.50,
	},
} :: { UpgradeLineDef }

balance.UPGRADE_LINES_BY_ID = {} :: { [string]: UpgradeLineDef }
for _, line in balance.UPGRADE_LINES do
	balance.UPGRADE_LINES_BY_ID[line.id] = line
end

-- FP4 row 28: exponential upgrade cost anchors for a scale-1.0 line
-- (tank_capacity / max_integrity / mass_class / turn_rate, baseCost 35).
-- Price of the NEXT level: Lv1=35, Lv5=450, Lv10=4,500, Lv15=25,000,
-- Lv20=120,000 RBL. Other lines scale by (baseCost / 35).
-- TrackSystem.getUpgradeCost interpolates geometrically between anchors.
balance.UPGRADE_COST_ANCHORS = {
	{ level = 1, cost = 35 },
	{ level = 5, cost = 450 },
	{ level = 10, cost = 4500 },
	{ level = 15, cost = 25000 },
	{ level = 20, cost = 120000 },
}

balance.TIER_BEHAVIORS = {
	-- FP4 row 32: four qualitative behaviors per track, spaced across the
	-- full track at track-level sums 8 / 18 / 30 / 40 (was: everything by 12).
	-- ENGINE (max 80)
	{
		id = "engine_afterburner",
		trackId = "engine",
		name = "Afterburner",
		description = "High-throttle flight gains +12% speed at reduced burn penalty.",
		requiredTrackLevelSum = 8,
	},
	{
		id = "engine_efficient_coast",
		trackId = "engine",
		name = "Efficient Coast",
		description = "Coasting at low throttle (under 65%) burns 15% less fuel.",
		requiredTrackLevelSum = 18,
	},
	{
		id = "engine_surge_tanks",
		trackId = "engine",
		name = "Surge Tanks",
		description = "Auxiliary surge tanks: +25% fuel capacity.",
		requiredTrackLevelSum = 30,
	},
	{
		id = "engine_thermal_surge",
		trackId = "engine",
		name = "Thermal Surge",
		description = "Thermal updrafts restore extra lift and burst speed.",
		requiredTrackLevelSum = 40,
	},
	-- HULL (max 100)
	{
		id = "hull_ablative",
		trackId = "hull",
		name = "Ablative Plating",
		description = "First stone impact each run costs zero hull integrity.",
		requiredTrackLevelSum = 8,
	},
	{
		id = "hull_second_skin",
		trackId = "hull",
		name = "Second Skin",
		description = "Shield cells restore 35% more integrity.",
		requiredTrackLevelSum = 18,
	},
	{
		id = "hull_regen_boost",
		trackId = "hull",
		name = "Nano Surge",
		description = "Nano-Hull Patch regenerates +0.15 integrity/sec faster.",
		requiredTrackLevelSum = 30,
	},
	{
		id = "hull_reactive_shell",
		trackId = "hull",
		name = "Reactive Shell",
		description = "Breaking stone or steel refunds 8% of hull impact cost (capped).",
		requiredTrackLevelSum = 40,
	},
	-- WARHEAD (max 100)
	{
		id = "warhead_shockwave",
		trackId = "warhead",
		name = "Shockwave",
		description = "First impact each run emits a collapsing shockwave pulse.",
		requiredTrackLevelSum = 8,
	},
	{
		id = "warhead_heavy_payload",
		trackId = "warhead",
		name = "Heavy Payload",
		description = "Core warhead mass: +0.5 Mass Class.",
		requiredTrackLevelSum = 18,
	},
	{
		id = "warhead_splash_amplify",
		trackId = "warhead",
		name = "Splash Amplifier",
		description = "Amplified blast coils: +3 studs splash radius.",
		requiredTrackLevelSum = 30,
	},
	{
		id = "warhead_ignition",
		trackId = "warhead",
		name = "Ignition",
		description = "High-speed wood strikes ignite for bonus burn damage.",
		requiredTrackLevelSum = 40,
	},
	-- GUIDANCE (max 80)
	{
		id = "guidance_vectored",
		trackId = "guidance",
		name = "Vectored Assist",
		description = "Post-deflection heading assist makes ricochet lines flyable.",
		requiredTrackLevelSum = 8,
	},
	{
		id = "guidance_wide_magnet",
		trackId = "guidance",
		name = "Wide Magnet",
		description = "Sweep coils widen the pickup magnet by +4 studs.",
		requiredTrackLevelSum = 18,
	},
	{
		id = "guidance_snap_turn",
		trackId = "guidance",
		name = "Snap Turn",
		description = "Overdriven steering vanes: +12 turn rate.",
		requiredTrackLevelSum = 30,
	},
	{
		id = "guidance_core_lock",
		trackId = "guidance",
		name = "Core Lock",
		description = "Air-braking nudges alignment toward nearby cores.",
		requiredTrackLevelSum = 40,
	},
} :: { TierBehaviorDef }

balance.LOADOUTS = {
	FREE_SLOTS = 2, -- BRIEF §6.7
	EXTRA_PASS_SLOTS = 4, -- Total 6 with Extra Build Loadout Slots pass
}

-- FP4 row 187: Garage RESET / RESPEC. Respeccing refunds the Rubble invested
-- in the four tracks minus a small fee (10% of invested value), so players
-- can freely experiment with Ram vs. Ricochet vs. Speed builds. The fee is
-- charged from current Rubble; nothing is mutated when it cannot be paid.
balance.GARAGE_RESPEC = {
	FEE_FRACTION = 0.10,
}

--------------------------------------------------------------------------------
-- Meta: Demolition Contracts, CONDEMN, Course of the Day (BRIEF §6.10)
--------------------------------------------------------------------------------
balance.CONDEMN = {
	-- FP4 row 41: CONDEMN requires ~45-60 minutes of real progression. The
	-- damage threshold is calibrated against Slice 2a centre-line damage
	-- volumes (starter runs deal a few thousand damage; median builds deal
	-- tens of thousands), and the lifetime-run floor makes the time gate
	-- hold even for splash-cascade farming. Each level raises every track
	-- line's level cap by TRACK_CAP_BONUS_PER_LEVEL and unlocks the next
	-- aura in AURA_IDS.
	LIFETIME_DAMAGE_THRESHOLD = 750000, -- lifetime damage required per CONDEMN level (level N needs N x this)
	MIN_LIFETIME_RUNS = 25, -- lifetime runs required per CONDEMN level (~45-60 min of play incl. hub time)
	MULTIPLIER_PER_LEVEL = 0.25, -- permanent +25% Rubble per level
	TRACK_CAP_BONUS_PER_LEVEL = 2, -- FP5 item 115: +2 levels per track line per CONDEMN level (20 -> 22 at Lv1; base 20 retained, see COVERAGE row 115)
	TRACK_CAP_BONUS_CAP = 20, -- FP5 item 115: total cap bonus from CONDEMN caps at +20 levels
	BASE_TRACK_CAP = 20,
	AURA_IDS = {
		"condemn_ember",
		"condemn_gold",
		"condemn_crimson",
		"condemn_azure",
		"condemn_violet",
		"condemn_rainbow",
		"condemn_void",
		"condemn_starborn",
		"condemn_apex",
		"condemn_eternal",
	},
}

balance.CONTRACTS = {
	ACTIVE_COUNT = 3, -- BRIEF §6.10 always 3 active Contracts
	-- FP4 rows 33/34: ONE bounded progression scale, applied exactly once
	-- when a Contract is issued and locked into its stored rewardRubble.
	-- Fresh profile scale=1 (rewards 55-150 RBL), median build ~5.2
	-- (286-780 RBL), high-CONDEMN capped at 27 (1,485-4,050 RBL).
	PROG_PER_LEVEL = 0.06,
	PROG_CAP = 4.2,
	CONDEMN_PER_LEVEL = 0.9,
	MAX_TIER_SCALE = 27,
	-- FP5 items 226/227: 22-template pool across three difficulty tiers.
	-- The active set always spans easy (Slot 1, ~1 run) / medium (Slot 2,
	-- ~2-3 runs) / stretch (Slot 3, ~3-5 runs or 1 Race); MetaSystem
	-- enforces the span on issue, completion refill and reroll.
	TIER_ORDER = { "easy", "medium", "stretch" },
	TEMPLATES = {
		{
			id = "shatter_glass_25",
			metric = "glass_broken",
			target = 25,
			rewardRubble = 55,
			title = "Shatter 25 Glass Panels",
			difficulty = "easy",
		},
		{
			id = "shatter_glass_30",
			metric = "glass_broken",
			target = 30,
			rewardRubble = 65,
			title = "Shatter 30 Glass Panels",
			difficulty = "easy",
		},
		{
			id = "chain_3x",
			metric = "max_chain_mult",
			target = 3,
			rewardRubble = 70,
			title = "Reach a 3x Destruction Chain",
			difficulty = "medium",
		},
		{
			id = "use_updraft_2",
			metric = "updrafts_used",
			target = 2,
			rewardRubble = 60,
			title = "Ride 2 Thermal Updrafts",
			difficulty = "stretch",
		},
		{
			id = "grab_fuel_6",
			metric = "fuel_cells_grabbed",
			target = 6,
			rewardRubble = 65,
			title = "Grab 6 Fuel Cells",
			difficulty = "easy",
		},
		{
			id = "grab_shield_4",
			metric = "shield_cells_grabbed",
			target = 4,
			rewardRubble = 65,
			title = "Grab 4 Shield Cells",
			difficulty = "easy",
		},
		{
			id = "break_wood_15",
			metric = "wood_broken",
			target = 15,
			rewardRubble = 75,
			title = "Smash 15 Wood Frames",
			difficulty = "medium",
		},
		{
			id = "tanker_drops_2",
			metric = "tankers_destroyed",
			target = 2,
			rewardRubble = 95,
			title = "Destroy 2 Fuel Tankers",
			difficulty = "medium",
		},
		{
			id = "detonate_explosives_2",
			metric = "explosives_detonated",
			target = 2,
			rewardRubble = 85,
			title = "Detonate 2 Propane Depots",
			difficulty = "medium",
		},
		{
			id = "ride_updraft_4",
			metric = "updrafts_used",
			target = 4,
			rewardRubble = 85,
			title = "Ride 4 Thermal Updrafts",
			difficulty = "medium",
		},
		{
			id = "ricochets_3",
			metric = "ricochets_performed",
			target = 3,
			rewardRubble = 90,
			title = "Perform 3 Ricochets",
			difficulty = "medium",
		},
		{
			id = "crack_stone_10",
			metric = "stone_broken",
			target = 10,
			rewardRubble = 95,
			title = "Crack 10 Stone Panels",
			difficulty = "medium",
		},
		{
			id = "destroy_depots_2",
			metric = "depots_destroyed",
			target = 2,
			rewardRubble = 90,
			title = "Destroy 2 Shield Depots",
			difficulty = "medium",
		},
		{
			id = "chain_5x",
			metric = "max_chain_mult",
			target = 5,
			rewardRubble = 150,
			title = "Hit a 5x Destruction Chain",
			difficulty = "stretch",
		},
		{
			id = "fly_distance_1500",
			metric = "single_run_distance",
			target = 1500,
			rewardRubble = 90,
			title = "Fly 1,500m in One Run",
			difficulty = "stretch",
		},
		{
			id = "fly_distance_2500",
			metric = "single_run_distance",
			target = 2500,
			rewardRubble = 150,
			title = "Fly 2,500m in One Run",
			difficulty = "stretch",
		},
		{
			id = "finish_race_1",
			metric = "races_finished",
			target = 1,
			rewardRubble = 80,
			title = "Finish 1 FFA or 2v2 Race",
			difficulty = "stretch",
		},
		{
			id = "smash_cores_2",
			metric = "cores_destroyed",
			target = 2,
			rewardRubble = 120,
			title = "Destroy 2 High-Value Cores",
			difficulty = "stretch",
		},
		{
			id = "smash_water_towers_3",
			metric = "water_towers_destroyed",
			target = 3,
			rewardRubble = 150,
			title = "Smash 3 Water Towers",
			difficulty = "stretch",
		},
		{
			id = "domino_collapses_2",
			metric = "domino_collapses",
			target = 2,
			rewardRubble = 140,
			title = "Trigger 2 Domino Collapses",
			difficulty = "stretch",
		},
		{
			id = "sky_rings_5",
			metric = "sky_rings_flown",
			target = 5,
			rewardRubble = 145,
			title = "Fly through 5 Sky Rings",
			difficulty = "stretch",
		},
		{
			id = "demolish_structures_60",
			metric = "parts_broken",
			target = 60,
			rewardRubble = 150,
			title = "Demolish 60 Structures",
			difficulty = "stretch",
		},
	},
}

balance.COTD = {
	DAILY_SCORE_THRESHOLD = 3500,
	DAILY_THRESHOLD_RUBBLE = 250,
	-- FP4 row 44: participation reward — beat this distance on today's
	-- Daily Course (once per UTC day) for a flat Rubble burst, tracked on
	-- the Daily Course end screen.
	PARTICIPATION_DISTANCE_METERS = 1000,
	PARTICIPATION_RUBBLE = 500,
	TOP_10_FLAIR_ID = "flair_cotd_top10",
}

-- FP4 row 53: FIRST WIN OF THE DAY — the first Race win OR Daily Course run
-- of each UTC day pays an extra amount equal to that run's payout (2x total).
balance.FIRST_WIN_OF_DAY = {
	MULTIPLIER = 2.0,
}

-- FP5 item 231: Bronze / Silver / Gold Daily Course target medals. Each
-- medal pays once per UTC day the first time today's best crosses it;
-- Gold also grants the daily flair. Participation pay (above) is separate.
balance.COTD_MEDALS = {
	{ id = "bronze", name = "Bronze", distance = 1000, rubble = 150 },
	{ id = "silver", name = "Silver", distance = 2000, rubble = 400 },
	{ id = "gold", name = "Gold", distance = 3500, rubble = 900, flairId = "flair_cotd_gold" },
}

-- FP5 Section 10 (items 226-250): retention loops, Weekly Mega-Contract,
-- login-streak grace, comeback boost, What's New gift, group perk, the
-- like goal, the next-milestone ladder, native badge defs (badgeId = 0
-- placeholders until Creator Hub creation), and the Fly-Again budget.
-- Pure rules live in Retention.lua / LiveEvents.lua; MetaSystem, GameCore,
-- GameServer and the client surfaces read these single-source values.
balance.RETENTION_FP5 = {
	WEEKLY_MEGA = {
		ID = "weekly_mega_structures",
		TITLE = "Demolish 500 Structures This Week",
		METRIC = "parts_broken",
		TARGET = 500,
		REWARD_RUBBLE = 2500,
		CRATE_POOL = {
			{ slot = "skin", id = "weekly_mega_ember" },
			{ slot = "trail", id = "weekly_mega_flame" },
		},
	},
	LOGIN_GRACE_MISSED_DAYS = 1, -- item 229: one missed calendar day keeps the streak (24h+ buffer)
	COMEBACK = {
		MIN_ABSENCE_SECONDS = 259200, -- item 233: 3 days away
		BOOST_SECONDS = 600, -- item 233: free 10-minute 2x Rubble boost
	},
	WHATS_NEW = {
		VERSION = "2.5.0",
		GIFT_RUBBLE = 100,
		BULLETS = {
			"22 Demolition Contracts across Easy / Medium / Stretch tiers!",
			"Daily Course Medals: Bronze, Silver & Gold targets every day!",
			"Weekly Mega-Contract + Personal Best Ghost racing!",
		},
	},
	GROUP_PERK = {
		GROUP_ID = 0, -- placeholder until Creator Hub group setup (item 237)
		GROUP_NAME = "Railside Studio",
		DECAL_ID = "railside_studio",
	},
	LIKE_GOAL = {
		GOAL = 1000,
		REWARD_CODE = "LIKEGOAL1000",
		REWARD_RUBBLE = 250,
	},
	NEXT_MILESTONE_LADDER = { 500, 1000, 1750, 2500, 4000, 6000, 10000 }, -- item 239
	NEXT_MILESTONE_STEP_BEYOND = 5000, -- item 239: ladder keeps stretching past 10,000m
	FLY_AGAIN_BUDGET_SECONDS = 1.2, -- item 250: Run-End -> Fly Again total budget
	-- Item 236: 10 native BadgeService badges (badgeId = 0 until the
	-- Creator Hub badge creation step; the code-side award path is wired).
	BADGES = {
		{ id = "first_flight", name = "First Flight", badgeId = 0 },
		{ id = "first_upgrade", name = "First Upgrade", badgeId = 0 },
		{ id = "chain_5x_master", name = "5x Chain Master", badgeId = 0 },
		{ id = "pilot_1000", name = "1,000m Pilot", badgeId = 0 },
		{ id = "legend_5000", name = "5,000m Legend", badgeId = 0 },
		{ id = "first_race_win", name = "First Race Win", badgeId = 0 },
		{ id = "first_condemn", name = "First Condemn", badgeId = 0 },
		{ id = "core_destroyer", name = "Core Destroyer", badgeId = 0 },
		{ id = "daily_gold", name = "Daily Course Gold", badgeId = 0 },
		{ id = "frenzy_hero", name = "Server Frenzy Hero", badgeId = 0 },
		-- Item 246: small daily Participation Streak badge (3 CotD days).
		{ id = "cotd_streak_3", name = "Daily Streak x3", badgeId = 0 },
	},
	COTD_STREAK_BADGE_DAYS = 3, -- item 246
	COTD_STREAK_BADGE_RUBBLE = 150, -- item 246: one-time burst with the badge
}

-- FP4 Section 3 (rows 56-90): Shared-Course Multiplayer Races overhaul.
-- Sprint races finish at a checkered arch (row 67); Blitz races are a
-- 90-second score attack. Placement bonuses (row 59): FFA 1st/2nd/3rd pay
-- +500/+250/+100 RBL; each winning 2v2 teammate takes WINNING_TEAM_BONUS.
balance.RACES = {
	FINISH_DISTANCE_METERS = 2000,
	BLITZ_SECONDS = 90,
	COUNTDOWN_SECONDS = 3,
	LOBBY_BACKFILL_SECONDS = 15,
	MAX_RACERS = 6,
	FFA_TARGET_RACERS = 4,
	TEAM_TARGET_RACERS = 4,
	LANE_SPACING_STUDS = 11,
	PLACEMENT_BONUS_FFA = { 500, 250, 100 },
	WINNING_TEAM_BONUS_2V2 = 250,
	WRECK_ORB_LIFETIME_SECONDS = 8,
	RACE_STREAK_PER_RACE_MULT = 0.10, -- row 83: +10% Rubble per consecutive race in the same lobby
	RACE_STREAK_MAX_MULT = 0.50, -- streak bonus caps at +50%
	-- Row 61 + FP5 item 126: AI Bot Racers for SOLO / BOT PRACTICE and lobby
	-- backfill, each with a distinct personality + loadout (TrackSystem preset
	-- name + Specialization Core). The three headline bots lead the pool so
	-- solo practice always fields Bulldozer/Ace/Ricochet; the legacy trio
	-- fills larger backfilled fields with the same personalities.
	BOT_DEFS = {
		{
			userId = -104,
			name = "Bot_Bulldozer",
			skill = 0.8,
			personality = "bulldozer",
			loadoutId = "ram",
			specializationId = "juggernaut",
		},
		{
			userId = -105,
			name = "Bot_Ace",
			skill = 0.85,
			personality = "ace",
			loadoutId = "speed",
			specializationId = "afterburner",
		},
		{
			userId = -106,
			name = "Bot_Ricochet",
			skill = 0.7,
			personality = "ricochet",
			loadoutId = "ricochet",
			specializationId = "pinball",
		},
		{
			userId = -101,
			name = "Bot_Apex",
			skill = 0.9,
			personality = "ace",
			loadoutId = "speed",
			specializationId = "afterburner",
		},
		{
			userId = -102,
			name = "Bot_Viper",
			skill = 0.75,
			personality = "ricochet",
			loadoutId = "ricochet",
			specializationId = "pinball",
		},
		{
			userId = -103,
			name = "Bot_Blaze",
			skill = 0.6,
			personality = "bulldozer",
			loadoutId = "ram",
			specializationId = "juggernaut",
		},
	},
	-- Row 80: legacy quick-emote pings on the Race Podium (still accepted).
	EMOTES = { "GG!", "REMATCH!", "NICE SHOT!" },
	-- FP5 items 126-150: race-depth constants (pure rules in RaceDepth.lua).
	FIRST_BLOOD_BONUS_SCORE = 150, -- item 129: first Landmark Core of the race
	TEAM_COMBO_WINDOW_SECONDS = 2, -- item 128: crack -> teammate smash window
	TEAM_COMBO_BONUS_FRACTION = 0.25, -- item 128: TEAM ASSIST! +25% to both
	DRAFTING_MIN_GAP_STUDS = 6, -- item 131: slipstream engagement band
	DRAFTING_MAX_GAP_STUDS = 45,
	DRAFTING_LATERAL_STUDS = 8,
	DRAFTING_EFFICIENCY = 0.05, -- item 131: +5% fuel efficiency while drafting
	RIVAL_PIP_RANGE_STUDS = 80, -- item 132: Rival Ahead/Behind pip range
	GRID_LOCK_SECONDS = 3, -- item 149: grid locks at T-3s (the countdown length)
	GRID_FLYOVER_SECONDS = 3, -- item 138: pre-race camera pan length
	REMATCH_VOTE_SECONDS = 5, -- item 144: podium rematch vote window
	DUEL_RACERS = 2, -- item 137: 1v1 Head-to-Head Demolition Duel field
	BLITZ_HEARTBEAT_SECONDS = 15, -- item 130: final-stretch heartbeat cue
	FINISH_FIREWORK_BURSTS = 5, -- item 130: sprint finish-arch fireworks
	GHOST_OUTLINE_SECONDS = 2.5, -- item 134: destroyed-building ghost flash
	RATING_START = 1000, -- item 141: Race Rating starting points
	RATING_FLOOR = 100,
	RATING_CEIL = 3000,
	-- Item 147: one-tap Quick-Chat Reactions (100% safe preset strings).
	QUICK_CHAT = { "NICE!", "BOOM!", "GG!", "REMATCH!" },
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
	rarity: string?, -- FP4 row 199: rare/epic/legendary/mythic (cosmetics)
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
		productId = 2116776857,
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
		productId = 2116698864,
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
		productId = 2116944864,
		grantsPower = false,
		benefitBullets = {
			"Unlock +4 Build Loadout slots (6 total)",
			"2 free presets included — swap builds in 1 tap",
			-- FP5 item 211: Specialization Core synergy, verbatim hook copy.
			"Save Ram, Speed, Ricochet & Endurance builds for 1-tap swapping!",
		},
	},

	-- Dev Products (Speed / Social / Guarded Continue)
	prod_starter_pack = {
		id = "prod_starter_pack",
		name = "One-Time Starter Pack",
		kind = "devproduct",
		category = "starter",
		priceRobux = 59,
		productId = 3742462053,
		grantsPower = false,
	},
	prod_2x_this_run = {
		id = "prod_2x_this_run",
		name = "2x This Run",
		kind = "devproduct",
		category = "impulse",
		priceRobux = 25,
		productId = 3742462074,
		grantsPower = false,
	},
	prod_server_frenzy = {
		id = "prod_server_frenzy",
		name = "Server-Wide 2x Rubble Frenzy",
		kind = "devproduct",
		category = "social",
		priceRobux = 129,
		productId = 3742462095,
		grantsPower = false,
	},
	prod_emergency_refuel = {
		id = "prod_emergency_refuel",
		name = "Emergency Refuel (Continue)",
		kind = "devproduct",
		category = "continue",
		priceRobux = 25,
		productId = 3742462111,
		grantsPower = false,
	},
	-- FP5 item 207: 2x Rubble (30 Min) consumable boost (speed only).
	prod_2x_30min_boost = {
		id = "prod_2x_30min_boost",
		name = "2x Rubble (30 Min)",
		kind = "devproduct",
		category = "boost",
		priceRobux = 39,
		productId = 3742462128,
		grantsPower = false,
	},
	-- FP5 item 221: 1-time First Condemn Celebration Bundle.
	prod_first_condemn_bundle = {
		id = "prod_first_condemn_bundle",
		name = "First Condemn Celebration Bundle",
		kind = "devproduct",
		category = "bundle",
		priceRobux = 79,
		productId = 3742462146,
		grantsPower = false,
	},

	-- Cosmetics (Skins, Trails, Shatter FX, Audio FX — rotating hub pedestals)
	cos_skin_hazard = {
		id = "cos_skin_hazard",
		name = "Hazard Stripe Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462164,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "hazard_stripe",
		rarity = "rare",
	},
	cos_skin_chrome = {
		id = "cos_skin_chrome",
		name = "Chrome Rocket Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 3742462184,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "chrome",
		rarity = "epic",
	},
	cos_skin_gold = {
		id = "cos_skin_gold",
		name = "Solid Gold Rocket Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 249,
		productId = 3742462200,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "gold",
		rarity = "legendary",
	},
	cos_trail_flame = {
		id = "cos_trail_flame",
		name = "Flame Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462215,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "flame",
		rarity = "rare",
	},
	cos_trail_plasma = {
		id = "cos_trail_plasma",
		name = "Plasma Arc Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 3742462227,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "plasma",
		rarity = "epic",
	},
	cos_shatter_comic = {
		id = "cos_shatter_comic",
		name = "Comic BOOM! Shatter FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462244,
		grantsPower = false,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "comic_boom",
		rarity = "epic",
	},
	cos_shatter_neon = {
		id = "cos_shatter_neon",
		name = "Neon Cyber Grid FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 3742462257,
		grantsPower = false,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "neon_grid",
		rarity = "legendary",
	},
	cos_audio_airhorn = {
		id = "cos_audio_airhorn",
		name = "Launch Airhorn Pack",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462268,
		grantsPower = false,
		cosmeticSlot = "audio_fx",
		cosmeticId = "airhorn",
		rarity = "rare",
	},

	-- FP4 rows 195-198: expanded cosmetic catalog (productId = 0
	-- placeholders until Creator Hub, row 13b; prices in the row-212
	-- sweet spots). Diamond-free: style only, zero power.
	cos_skin_stealth = {
		id = "cos_skin_stealth",
		name = "Chrome Stealth Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 3742462281,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "chrome_stealth",
		rarity = "epic",
	},
	cos_skin_magma = {
		id = "cos_skin_magma",
		name = "Magma Lava Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 199,
		productId = 3742462299,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "magma_lava",
		rarity = "legendary",
	},
	cos_skin_cyber = {
		id = "cos_skin_cyber",
		name = "Cyber Neon Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 199,
		productId = 3742462317,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "cyber_neon",
		rarity = "legendary",
	},
	cos_skin_shark = {
		id = "cos_skin_shark",
		name = "Shark Mouth Skin",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 129,
		productId = 3742462331,
		grantsPower = false,
		cosmeticSlot = "skin",
		cosmeticId = "shark_mouth",
		rarity = "epic",
	},
	cos_trail_embers = {
		id = "cos_trail_embers",
		name = "Flame Embers Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462348,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "embers",
		rarity = "rare",
	},
	cos_trail_rainbow = {
		id = "cos_trail_rainbow",
		name = "Rainbow Prism Ribbon Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 179,
		productId = 3742462364,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "rainbow_prism",
		rarity = "mythic",
	},
	cos_trail_gold = {
		id = "cos_trail_gold",
		name = "Golden Sparkles Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462382,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "golden_sparkles",
		rarity = "epic",
	},
	cos_trail_smoke = {
		id = "cos_trail_smoke",
		name = "Dark Smoke & Lightning Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 129,
		productId = 3742462398,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "smoke_lightning",
		rarity = "epic",
	},
	cos_fx_shockwave = {
		id = "cos_fx_shockwave",
		name = "Golden Shockwave FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 3742462419,
		grantsPower = false,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "golden_shockwave",
		rarity = "legendary",
	},
	cos_fx_confetti = {
		id = "cos_fx_confetti",
		name = "Party Confetti FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462439,
		grantsPower = false,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "party_confetti",
		rarity = "rare",
	},
	cos_audio_jet = {
		id = "cos_audio_jet",
		name = "Jet Afterburner Pack",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 59,
		productId = 3742462457,
		grantsPower = false,
		cosmeticSlot = "audio_fx",
		cosmeticId = "jet_afterburner",
		rarity = "epic",
	},
	cos_audio_plasma = {
		id = "cos_audio_plasma",
		name = "Sci-Fi Plasma Hum Pack",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462481,
		grantsPower = false,
		cosmeticSlot = "audio_fx",
		cosmeticId = "plasma_hum",
		rarity = "rare",
	},
	cos_audio_train = {
		id = "cos_audio_train",
		name = "Train Whistle Pack",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 39,
		productId = 3742462503,
		grantsPower = false,
		cosmeticSlot = "audio_fx",
		cosmeticId = "train_whistle",
		rarity = "rare",
	},

	-- FP5 items 176-179/183/196: Nose Art decal slot (176), Custom
	-- Explosion/Wreck styles (177), Hub Launch Pad skins (178), Distance
	-- Gate styles (179), Magma trail + Comic POW! FX (192/196). All style
	-- only, zero power, productId = 0 placeholders until Creator Hub.
	cos_decal_shark_teeth = {
		id = "cos_decal_shark_teeth",
		name = "Shark Teeth Nose Art",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462523,
		grantsPower = false,
		cosmeticSlot = "decal",
		cosmeticId = "shark_teeth",
		rarity = "rare",
	},
	cos_decal_flaming_skull = {
		id = "cos_decal_flaming_skull",
		name = "Flaming Skull Nose Art",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 69,
		productId = 3742462549,
		grantsPower = false,
		cosmeticSlot = "decal",
		cosmeticId = "flaming_skull",
		rarity = "epic",
	},
	cos_decal_lightning = {
		id = "cos_decal_lightning",
		name = "Lightning Bolt Nose Art",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462569,
		grantsPower = false,
		cosmeticSlot = "decal",
		cosmeticId = "lightning_bolt",
		rarity = "rare",
	},
	cos_decal_bullseye = {
		id = "cos_decal_bullseye",
		name = "Bullseye Nose Art",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 59,
		productId = 3742462597,
		grantsPower = false,
		cosmeticSlot = "decal",
		cosmeticId = "bullseye",
		rarity = "epic",
	},
	cos_decal_starburst = {
		id = "cos_decal_starburst",
		name = "Starburst Nose Art",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 59,
		productId = 3742462614,
		grantsPower = false,
		cosmeticSlot = "decal",
		cosmeticId = "starburst",
		rarity = "epic",
	},
	cos_decal_caution = {
		id = "cos_decal_caution",
		name = "Caution Stripes Nose Art",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 49,
		productId = 3742462632,
		grantsPower = false,
		cosmeticSlot = "decal",
		cosmeticId = "caution_stripes",
		rarity = "rare",
	},
	cos_wreck_pixel = {
		id = "cos_wreck_pixel",
		name = "Pixel Shatter Wreck FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 79,
		productId = 3742462649,
		grantsPower = false,
		cosmeticSlot = "wreck_fx",
		cosmeticId = "pixel_shatter",
		rarity = "epic",
	},
	cos_wreck_fireworks = {
		id = "cos_wreck_fireworks",
		name = "Golden Fireworks Wreck FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 129,
		productId = 3742462661,
		grantsPower = false,
		cosmeticSlot = "wreck_fx",
		cosmeticId = "golden_fireworks",
		rarity = "legendary",
	},
	cos_wreck_plasma = {
		id = "cos_wreck_plasma",
		name = "Plasma Implosion Wreck FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 119,
		productId = 3742462680,
		grantsPower = false,
		cosmeticSlot = "wreck_fx",
		cosmeticId = "plasma_implosion",
		rarity = "legendary",
	},
	cos_wreck_confetti = {
		id = "cos_wreck_confetti",
		name = "Comic Confetti Wreck FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 79,
		productId = 3742462695,
		grantsPower = false,
		cosmeticSlot = "wreck_fx",
		cosmeticId = "comic_confetti",
		rarity = "rare",
	},
	cos_wreck_toxic = {
		id = "cos_wreck_toxic",
		name = "Toxic Smoke Wreck FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462711,
		grantsPower = false,
		cosmeticSlot = "wreck_fx",
		cosmeticId = "toxic_smoke",
		rarity = "epic",
	},
	cos_pad_gold_vip = {
		id = "cos_pad_gold_vip",
		name = "Gold VIP Launch Pad",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 3742462736,
		grantsPower = false,
		cosmeticSlot = "launch_pad",
		cosmeticId = "gold_vip_pad",
		rarity = "epic",
	},
	cos_pad_neon_cyber = {
		id = "cos_pad_neon_cyber",
		name = "Neon Cyber Launch Pad",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462760,
		grantsPower = false,
		cosmeticSlot = "launch_pad",
		cosmeticId = "neon_cyber_pad",
		rarity = "epic",
	},
	cos_pad_magma_crater = {
		id = "cos_pad_magma_crater",
		name = "Magma Crater Launch Pad",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 129,
		productId = 3742462782,
		grantsPower = false,
		cosmeticSlot = "launch_pad",
		cosmeticId = "magma_crater_pad",
		rarity = "legendary",
	},
	cos_pad_checkered = {
		id = "cos_pad_checkered",
		name = "Checkered Racing Launch Pad",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 79,
		productId = 3742462799,
		grantsPower = false,
		cosmeticSlot = "launch_pad",
		cosmeticId = "checkered_racing_pad",
		rarity = "rare",
	},
	cos_gate_gold_holo = {
		id = "cos_gate_gold_holo",
		name = "Gold Holo Distance Gate",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462815,
		grantsPower = false,
		cosmeticSlot = "gate_style",
		cosmeticId = "gold_holo",
		rarity = "epic",
	},
	cos_gate_cyber_grid = {
		id = "cos_gate_cyber_grid",
		name = "Cyber Grid Distance Gate",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462828,
		grantsPower = false,
		cosmeticSlot = "gate_style",
		cosmeticId = "cyber_grid",
		rarity = "epic",
	},
	cos_gate_flame_arch = {
		id = "cos_gate_flame_arch",
		name = "Flame Arch Distance Gate",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 129,
		productId = 3742462847,
		grantsPower = false,
		cosmeticSlot = "gate_style",
		cosmeticId = "flame_arch",
		rarity = "legendary",
	},
	cos_gate_rainbow_prism = {
		id = "cos_gate_rainbow_prism",
		name = "Rainbow Prism Distance Gate",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 149,
		productId = 3742462858,
		grantsPower = false,
		cosmeticSlot = "gate_style",
		cosmeticId = "rainbow_prism_gate",
		rarity = "mythic",
	},
	cos_trail_magma = {
		id = "cos_trail_magma",
		name = "Magma Flow Trail",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 99,
		productId = 3742462881,
		grantsPower = false,
		cosmeticSlot = "trail",
		cosmeticId = "magma",
		rarity = "epic",
	},
	cos_fx_pow = {
		id = "cos_fx_pow",
		name = "Comic POW! Shatter FX",
		kind = "devproduct",
		category = "cosmetic",
		priceRobux = 79,
		productId = 3742462899,
		grantsPower = false,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "comic_pow",
		rarity = "rare",
	},
	-- FP5 item 191: Daily Pedestal Combo Bundle (20% off the three
	-- individual Robux prices; grants all three cosmetics, zero power).
	prod_combo_bundle_magma = {
		id = "prod_combo_bundle_magma",
		name = "Magma Combo Bundle",
		kind = "devproduct",
		category = "bundle",
		priceRobux = 278,
		productId = 3742462922,
		grantsPower = false,
	},

	-- Dynamically Scaled Rubble Packs (BRIEF §8 Robux band, never flat obsolete)
	rubble_pack_small = {
		id = "rubble_pack_small",
		name = "Small Rubble Crate",
		kind = "devproduct",
		category = "rubble_pack",
		priceRobux = 19,
		productId = 3742462937,
		grantsPower = false,
		scaleRunMultiple = 10,
	},
	rubble_pack_medium = {
		id = "rubble_pack_medium",
		name = "Medium Rubble Crate",
		kind = "devproduct",
		category = "rubble_pack",
		priceRobux = 49, -- FP5 item 209: retuned 79 -> 49
		productId = 3742462956,
		grantsPower = false,
		scaleRunMultiple = 30,
	},
	rubble_pack_large = {
		id = "rubble_pack_large",
		name = "Large Rubble Vault",
		kind = "devproduct",
		category = "rubble_pack",
		priceRobux = 119, -- FP5 item 209: retuned 249 -> 119 at 85x
		productId = 3742462976,
		grantsPower = false,
		scaleRunMultiple = 85,
	},
	-- FP5 item 209: new Mega tier atop the dynamic ladder.
	rubble_pack_mega = {
		id = "rubble_pack_mega",
		name = "Mega Rubble Vault",
		kind = "devproduct",
		category = "rubble_pack",
		priceRobux = 299,
		productId = 3742462992,
		grantsPower = false,
		scaleRunMultiple = 250,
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
	-- FP5 item 208: each hub THANK tap pays the Frenzy buyer +10 RBL.
	THANK_RUBBLE = 10,
	-- FP5 item 220: extension prompt in the final minute of a hyped hub.
	EXTENSION_PROMPT_SECONDS = 60,
	FULL_HUB_PLAYERS = 8,
}

balance.IMPULSE_2X_THIS_RUN = {
	RECENT_AVG_THRESHOLD_MULT = 1.5, -- shown on new PB or > 1.5x recent average
	-- FP5 item 203: the average is the last 5 settled runs, not all 10.
	ROLLING_WINDOW_RUNS = 5,
}

-- FP5 item 207: 2x Rubble (30 Min) consumable boost terms.
balance.BOOST_2X_30MIN = {
	PRICE_ROBUX = 39,
	DURATION_SECONDS = 1800,
}

-- FP5 item 221: First Condemn Celebration Bundle terms (1-time/account).
balance.FIRST_CONDEMN_BUNDLE = {
	PRICE_ROBUX = 79,
	TRAIL_ID = "prestige_condemn",
	BOOST_DURATION_SECONDS = 1800,
	MIN_CONDEMN_LEVEL = 1,
}

-- FP5 item 214: ProcessReceipt idempotency ring capacity. The ordered
-- ring (profile.ProcessedReceiptIds) is the ProfileStore-saved source of
-- truth; the legacy dict is rebuilt from it and pruned to the window.
balance.RECEIPTS = {
	RING_CAPACITY = 64,
}

-- FP5 item 216: Creator Code slot. No partner at launch (activeCreator
-- empty) so the slot renders honestly and codes answer Coming Soon.
balance.CREATOR_CODE = {
	CODE = "CREATOR",
	activeCreator = "",
	RUBBLE = 100,
}

-- FP5 item 248: codes carry an optional expiry date ("" = never), a
-- global max-redemption cap (0 = unlimited; counted in GameCore core
-- state), and may grant a cosmetic in ANY slot, not just Rubble.
balance.REDEEM_CODES = {
	-- FP4 row 202: launch codes for the experience description / socials.
	LAUNCH = {
		rubble = 100,
		cosmeticSlot = nil,
		cosmeticId = nil,
		expiresAt = "",
		maxRedemptions = 0,
	},
	ROCKET = {
		rubble = 150,
		cosmeticSlot = nil,
		cosmeticId = nil,
		expiresAt = "",
		maxRedemptions = 0,
	},
	DEMOLISH = {
		rubble = 250,
		cosmeticSlot = nil,
		cosmeticId = nil,
		expiresAt = "",
		maxRedemptions = 0,
	},
	ROCKETDAY = {
		rubble = 120,
		cosmeticSlot = nil,
		cosmeticId = nil,
		expiresAt = "",
		maxRedemptions = 0,
	},
	DEMOLISH21 = {
		rubble = 200,
		cosmeticSlot = "trail",
		cosmeticId = "embers",
		expiresAt = "",
		maxRedemptions = 0,
	},
	VOLCANO21 = {
		rubble = 200,
		cosmeticSlot = "skin",
		cosmeticId = "magma_lava",
		expiresAt = "2027-06-30",
		maxRedemptions = 0,
	},
	LIKEGOAL1000 = {
		rubble = 250,
		cosmeticSlot = nil,
		cosmeticId = nil,
		expiresAt = "",
		maxRedemptions = 0,
	},
}

-- Pre-built live-ops updates (BRIEF §6.10: first two pre-built before launch)
balance.LIVE_OPS_UPDATES = {
	{
		id = "update_01_skyway_overpass",
		name = "Skyway Overpass",
		week = 2,
		theme = "volcano_industrial_skyway",
		description = "Week 2: Volcano/Industrial Skyway Overpass course pack - new skyway_arch + glass_tunnel archetypes over a magma-lit industrial skyway, plus Plasma Trail and Neon Shatter FX cosmetics.",
		highlights = {
			"skyway_arch archetype",
			"glass_tunnel archetype",
			"cos_trail_plasma",
			"cos_shatter_neon",
		},
		archetypePack = { "skyway_arch", "glass_tunnel" },
		cosmeticIds = {
			"cos_trail_plasma",
			"cos_shatter_neon",
			"cos_trail_rainbow",
			"cos_fx_confetti",
		},
	},
	{
		id = "update_02_refinery_blast",
		name = "Refinery Blast",
		week = 4,
		theme = "refinery_boss_landmark",
		description = "Week 4: Refinery Blast - a Giant Boss Landmark Core event built around an oversized refinery tank-farm core, fuel_refinery + thermal_chimney archetypes, and Magma/Cyber skins with the Jet audio pack.",
		highlights = {
			"giant_boss_landmark_core",
			"fuel_refinery archetype",
			"thermal_chimney archetype",
			"cos_skin_magma",
			"cos_skin_cyber",
		},
		archetypePack = { "fuel_refinery", "thermal_chimney" },
		cosmeticIds = {
			"cos_skin_gold",
			"cos_audio_airhorn",
			"cos_skin_magma",
			"cos_audio_jet",
			"cos_skin_cyber",
		},
	},
}

-- v2.3 Row 88: Contract Streak Bonus (every 3 completed contracts -> scaled Rubble Crate)
balance.CONTRACT_STREAK = {
	TARGET_COUNT = 3,
	BASE_BONUS_RUBBLE = 150, -- FP4 row 34: streak bonus = 150 x tierScale (was flat 500 + tierScale)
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
	-- FP4 rows 42/43: distance ladder 500 -> 1,000 -> 2,000 -> 3,500 ->
	-- 5,000 -> 10,000m, each paying a tangible Rubble burst (plus exclusive
	-- cosmetics on the bigger rungs; badgeId stays 0 until Creator Hub).
	{
		id = "dist_500",
		name = "First 500m",
		metric = "best_distance",
		target = 500,
		badgeId = 0,
		rewardRubble = 50,
		cosmeticSlot = nil,
		cosmeticId = nil,
	},
	{
		id = "dist_1000",
		name = "First 1,000m",
		metric = "best_distance",
		target = 1000,
		badgeId = 0,
		rewardRubble = 150,
		-- FP4 row 203: the 1,000m Pilot Skin (free milestone cosmetic).
		cosmeticSlot = "skin",
		cosmeticId = "milestone_pilot",
	},
	{
		id = "dist_2000",
		name = "2,000m Club",
		metric = "best_distance",
		target = 2000,
		badgeId = 0,
		rewardRubble = 300,
		cosmeticSlot = "skin",
		cosmeticId = "milestone_ace",
	},
	{
		id = "dist_3500",
		name = "3,500m Club",
		metric = "best_distance",
		target = 3500,
		badgeId = 0,
		rewardRubble = 450,
		cosmeticSlot = "trail",
		cosmeticId = "skyline_streak",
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
		id = "dist_10000",
		name = "10,000m Apex Legend",
		metric = "best_distance",
		target = 10000,
		badgeId = 0,
		rewardRubble = 1500,
		cosmeticSlot = "skin",
		cosmeticId = "apex_legend",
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

-- FP4 rows 39/40: Rocket Specialization Cores. Exactly ONE core is active
-- per Build Loadout (stored on the loadout + profile.ActiveSpecialization).
-- Each core boosts its build axis and taxes another stat, so the four
-- builds (Endurance / Ram / Ricochet / Speed) cannot collapse into one
-- omni-rocket. Effects are applied in TrackSystem.computeStats.
export type SpecializationDef = {
	id: string,
	name: string,
	build: string, -- "Endurance" | "Ram" | "Ricochet" | "Speed"
	trackId: string,
	description: string,
	tip: string?, -- FP5 item 119: crisp one-line Build Tip shown in the Garage
}

balance.SPECIALIZATIONS = {
	{
		id = "marathon",
		name = "Marathon Core",
		build = "Endurance",
		trackId = "engine",
		description = "+20% Fuel Cell restore, +15% Updraft lift, slower deep-band fuel burn, +20% fuel capacity. -6% cruise speed, +8% burn. Fly far, hit soft.",
		tip = "Best for long Downtown lines and Updraft recovery.",
	},
	{
		id = "juggernaut",
		name = "Battering Core", -- FP5 item 101: renamed from Juggernaut Core (id unchanged for save compatibility)
		build = "Ram",
		trackId = "warhead",
		description = "-30% Stone/Steel hull cost, +35% Splash radius, longer forward shrapnel, +0.7 Mass Class, +2.5 flat armor. -8% cruise speed, -10% turn rate.",
		tip = "Best for smashing through Downtown Stone & Steel.",
	},
	{
		id = "pinball",
		name = "Pinball Core",
		build = "Ricochet",
		trackId = "warhead",
		description = "+50% Ricochet damage, +2 max bounces, faster post-bounce steering window, chain to 8x. -0.5 Mass Class, splash halved.",
		tip = "Best for banking off towers without losing the Chain.",
	},
	{
		id = "afterburner",
		name = "Interceptor Core", -- FP5 item 101: renamed from Afterburner Core (id unchanged for save compatibility)
		build = "Speed",
		trackId = "engine",
		description = "+20% Top Throttle speed, Air-Brake recharges 1.5x faster (20s vs 30s), +25% Sky Ring bonus. +15% fuel burn, -8% turn rate.",
		tip = "Best for Sky Ring lines and record-distance sprints.",
	},
} :: { SpecializationDef }

balance.SPECIALIZATIONS_BY_ID = {} :: { [string]: SpecializationDef }
for _, spec in balance.SPECIALIZATIONS do
	balance.SPECIALIZATIONS_BY_ID[spec.id] = spec
end

-- FP5 item 102: Cross-Track Synergy Badges. BOTH tracks of a pair at Lv10+
-- unlock the badge; effects apply in TrackSystem.computeStats / RunCore.
export type SynergyDef = {
	id: string,
	name: string,
	trackA: string,
	trackB: string,
	description: string,
}

balance.SYNERGIES = {
	{
		id = "slipstream",
		name = "Slipstream",
		trackA = "engine",
		trackB = "guidance",
		description = "+10% fuel efficiency at high speed",
	},
	{
		id = "tough_tanks",
		name = "Tough Tanks",
		trackA = "engine",
		trackB = "hull",
		description = "+10% max hull integrity",
	},
	{
		id = "hot_lance",
		name = "Hot Lance",
		trackA = "engine",
		trackB = "warhead",
		description = "+10% Core & Weak-Point focus",
	},
	{
		id = "juggernaut_synergy",
		name = "Juggernaut",
		trackA = "hull",
		trackB = "warhead",
		description = "Shattering stone restores +5% Air-Brake",
	},
	{
		id = "steel_weaver",
		name = "Steel Weaver",
		trackA = "hull",
		trackB = "guidance",
		description = "+10% turn rate",
	},
	{
		id = "deadeye",
		name = "Deadeye",
		trackA = "warhead",
		trackB = "guidance",
		description = "+15% Ricochet damage",
	},
} :: { SynergyDef }

balance.SYNERGIES_BY_ID = {} :: { [string]: SynergyDef }
for _, synergy in balance.SYNERGIES do
	balance.SYNERGIES_BY_ID[synergy.id] = synergy
end

-- FP4 row 47: endgame Rubble sinks for maxed-out players. Rubble (earned in
-- game, never Robux) buys Master-tier cosmetics only — style, zero power.
-- Cosmetic Crates grant the first pool cosmetic the player does not own yet
-- (deterministic, never a dupe charge); Master items are direct purchases.
export type SinkGrantDef = {
	slot: string, -- "skin" | "trail" | "shatter_fx" | "audio_fx"
	id: string,
}

export type EndgameSinkDef = {
	id: string,
	name: string,
	kind: "crate" | "cosmetic",
	description: string,
	costRubble: number,
	cosmeticSlot: string?,
	cosmeticId: string?,
	grantsPool: { SinkGrantDef }?,
}

balance.ENDGAME_SINKS = {
	{
		id = "cosmetic_crate",
		name = "Master Cosmetic Crate",
		kind = "crate",
		description = "Unlocks a Master cosmetic you don't own yet. Style only — zero power!",
		costRubble = 25000,
		grantsPool = {
			{ slot = "skin", id = "void_master" },
			{ slot = "trail", id = "prism_master" },
			{ slot = "shatter_fx", id = "master_burst" },
			{ slot = "audio_fx", id = "master_horn" },
		},
	},
	{
		id = "master_skin_void",
		name = "Void Master Skin",
		kind = "cosmetic",
		description = "Black-chrome Master skin with glowing seams. Style only — zero power!",
		costRubble = 75000,
		cosmeticSlot = "skin",
		cosmeticId = "void_master",
	},
	{
		id = "master_trail_prism",
		name = "Prism Master Trail",
		kind = "cosmetic",
		description = "Rainbow-prism Master trail. Style only — zero power!",
		costRubble = 50000,
		cosmeticSlot = "trail",
		cosmeticId = "prism_master",
	},
	{
		id = "master_fx_burst",
		name = "Master Burst Shatter FX",
		kind = "cosmetic",
		description = "Golden Master starburst shatter FX. Style only — zero power!",
		costRubble = 50000,
		cosmeticSlot = "shatter_fx",
		cosmeticId = "master_burst",
	},
} :: { EndgameSinkDef }

balance.ENDGAME_SINKS_BY_ID = {} :: { [string]: EndgameSinkDef }
for _, sink in balance.ENDGAME_SINKS do
	balance.ENDGAME_SINKS_BY_ID[sink.id] = sink
end

--------------------------------------------------------------------------------
-- FP4 Section 11 (rows 317-320, 325): launch listing config.
-- Creator Hub clicks (product creation, maturity questionnaire, asset
-- upload) are Michael manual steps: everything code-side lives here and in
-- LaunchReadiness.lua; productId fields stay 0 placeholders until then.
--------------------------------------------------------------------------------
balance.LAUNCH = {
	EXPERIENCE_NAME = "Demolition Day",
	MATURITY = {
		ratingLabel = "Ages 9+",
		contentMaturity = "Mild",
		violence = "Mild - comic, bloodless destruction of empty structures, vehicles and props; no people are targeted or harmed",
		bloodAndGore = "None - no blood or gore",
		horror = "None - no horror or frightening imagery",
		language = "None in game content; the only player-entered text (loadout names) is server-filtered and charset-limited",
		gambling = "None - no gambling mechanics and no random-item purchases; spendable packs grant a known amount of Rubble",
		purchases = "Yes - optional Robux game passes, developer products and cosmetics (speed, style and convenience only; never track levels, tiers or permanent power)",
		userGeneratedContent = "Loadout names only; filtered with TextService:FilterStringAsync on the server before they are saved",
		privateCommunication = "None - there is no player chat input in the experience",
		locationSharing = "None",
	},
	EXPERIENCE_DESCRIPTION = "🚀 DEMOLITION DAY — Endless Rocket Runs! 🚀"
		.. "\n"
		.. "\n"
		.. "Strap in and steer your rocket down an endless course of towers, cores, and propane depots. Smash glass, splinter wood, and ram through brick — every hit feeds your DESTRUCTION CHAIN, climbing from 1X to 5X!"
		.. "\n"
		.. "\n"
		.. "⛽ FUEL & HULL ARE LIFE: runs end when the tank runs dry or your hull gives out. Snatch FUEL CELLS to keep flying and SHIELD CELLS to patch up — never guaranteed!"
		.. "\n"
		.. "\n"
		.. "🔧 4 Upgrade Tracks: ENGINE, HULL, WARHEAD & GUIDANCE. Your rocket VISIBLY MORPHS as it tiers up — cardboard-and-duct-tape to plasma-cored war machine!"
		.. "\n"
		.. "\n"
		.. "🏆 Daily Course: one course, maxed loaner stats for everyone — pure skill!"
		.. "\n"
		.. "🏁 RACES: FFA & 2v2 team demolition on a shared course — first hit claims the building!"
		.. "\n"
		.. "☠️ CONDEMN your rocket to prestige for +25% Rubble per level!"
		.. "\n"
		.. "\n"
		.. "🎁 LAUNCH CODES: LAUNCH (100 Rubble), ROCKET (150), DEMOLISH (250) — enter them in the Hub code box!"
		.. "\n"
		.. "\n"
		.. "How far can YOU fly before the ground says hello?"
		.. "\n"
		.. "🎁 Railside Studio members: +10% Rubble!",
	LAUNCH_REDEEM_CODES = { "LAUNCH", "ROCKET", "DEMOLISH" },
	DISCOVERY_ASSETS = {
		{
			id = "icon_square",
			kind = "icon",
			file = "renders/discovery/final/icon-512.png",
			width = 512,
			height = 512,
			title = "DEMOLITION DAY rocket smashing a brick building",
		},
		{
			id = "thumbnail_hero_run",
			kind = "thumbnail",
			file = "renders/discovery/final/thumbnail-1-cover.png",
			width = 1920,
			height = 1080,
			title = "Hero Endless Rocket Run",
		},
		{
			id = "thumbnail_races",
			kind = "thumbnail",
			file = "renders/discovery/final/thumbnail-2-races.png",
			width = 1920,
			height = 1080,
			title = "2v2 & FFA Multiplayer Races",
		},
	},
}

return balance
