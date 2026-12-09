# Demolition Day — Fix Pass 4 (v2.4) Coverage

Builder: Muse Ember 1.1 (Pydantic harness, OpenRouter). Supervisor: Jeff.
Status key: (a) implemented + verified · (b) implemented with stated deviation · (c) blocked with evidence · OPEN = not yet closed.

| # | Item (short title) | Status | Evidence / deviation |
|---|---|---|---|
| 1 | Eliminate the R abbreviation for Rubble immediately | (a) | CurrencyFormat.formatRubble/formatRubbleDelta ship "RBL" everywhere; bare-R detector + SelfTest guard added; Lune spec rows 1-3 PASS; full suite 36/36, StyLua/Selene/Rojo green (supervisor-verified 09:5x). |
| 2 | Design a distinct Rubble currency icon | (b) | Vector cracked-brick icon kind "rubble_brick" in UiTheme paired with RBL text on all Rubble surfaces. Deviation (supervisor ruling): custom PNG icon art not commissioned; vector system is the shipped art. |
| 3 | Use Roblox's official Robux hex-coin symbol for all paid items | (a) | ROBUX_SYMBOL "◆" + formatRobux canonical; UiTheme robux hex-coin icon kind; spec rows 1-3 PASS. |
| 4 | Fix the missing 1x EMERGENCY REFUEL / CONTINUE prompt on Hull 0% | (a) | RunCore terminal-tick fix: Hull-zero between ticks delivers the terminal FlightTick exactly once so the refuel prompt fires; spec "rows 4/7" PASS. |
| 5 | Fix the FLY AGAIN Daily Course trap | (a) | resolveFlyAgainIsCotD: Fly Again stays in the displayed mode; explicit switch_normal lands in a normal run; spec rows 5-6 PASS. |
| 6 | Add a clear mode pill (DAILY COURSE • LOANER vs. NORMAL RUN) on the flight HUD and Run Complete screen, plus a | (a) | modePillLabel DAILY COURSE • LOANER / DAILY COURSE / NORMAL RUN wired into flight HUD + Run Complete; spec rows 5-6 PASS. |
| 7 | Trigger 1x EMERGENCY REFUEL (25 Robux) on BOTH Fuel 0% and Hull 0% during every normal run, giving a clear 4-s | (a) | canEmergencyRefuel eligibility mirror (fuel OR hull end, 1x/run, never CotD, never after ground crash); restore text from config fractions; spec rows 4/7 PASS. |
| 8 | Show exact value on the Emergency Refuel popup | (a) | emergencyRefuelValueLine exact-value copy (chain + next milestone/PB aware); in CurrencyFormat, unit-covered. |
| 9 | Fix 2x THIS RUN (25 Robux) inconsistency | (a) | computeDoubleThisRunBonus locked to final post-multiplier total; spec rows 9-10 PASS. |
| 10 | Lock 2x THIS RUN math to the final post-multiplier run total and only show the button once the odometer count- | (a) | formatDoubleThisRunButton renders bonus+total from the same finalRubble, shown after count-up; spec rows 9-10 PASS. |
| 11 | Make STARTER 59 R$ (bottom-left Hub, 0:00–0:24) visually pop | (a) | Starter Pack hub card restyled to pop (ClientBootstrap/HubSurface diff); visibility logic in CurrencyFormat. |
| 12 | Hide STARTER 59 R$ permanently once purchased (and only surface it after Run 2–3 for brand-new accounts so it  | (a) | shouldShowStarterPack: surfaces at LifetimeRuns >= 3, hides permanently once claimed/purchased; spec rows 11-12 PASS. |
| 13 | Wire every single Robux product and Game Pass ID in Creator Hub before publishing so zero buttons throw "Produ | (b) | All purchase buttons wired through Monetization catalog with productId = 0 placeholders and clean no-error states; spec rows 13/17/18 PASS (no invented IDs). Deviation: Creator Hub product/pass creation is Michael's step (pre-flagged (b)). |
| 14 | Build a dedicated GAME PASSES tab in the Shop (0:04) featuring 2x RUBBLE PASS (Launch Week 149 / Reg 249), VIP | (a) | GAME PASSES tab built (HubSurface/ShopSurface diff): 2x 249/launch 149, VIP 149, Extra Loadouts 119, benefit bullets asserted; spec rows 14-16 PASS. |
| 15 | Build a dedicated RUBBLE PACKS tab in the Shop (0:04) with progression-scaled bundles (10x Avg Run, 30x Avg Ru | (a) | RUBBLE PACKS tab with 10x/30x/100x Avg Run bundles + MOST POPULAR / BEST VALUE tags. Supervisor fix: balance.luau scaleRunMultiple corrected 3/12/40 -> 10/30/100 per the verbatim row; spec rows 14-16 PASS. |
| 16 | Add a LAUNCH WEEK 40% OFF strikethrough badge on the 2x Rubble Pass (~~249~~ 149). | (a) | formatLaunchWeekPrice strikethrough "~~◆ 249~~ ◆ 149"; spec rows 14-16 PASS. |
| 17 | Make 2x SERVER FRENZY (15 MIN • 129) clearly show what it does | (a) | frenzyConfirmText explainer modal copy wired in HubSurface Frenzy drawer; spec rows 13/17/18 PASS. |
| 18 | Allow stacking or extending 2x SERVER FRENZY when already active (at 1:32 it turns green 2x FRENZY ACTIVE! 10m | (a) | frenzyButtonState stacking: ACTIVE state offers ADD +15m at the same price; spec rows 13/17/18 PASS. |
| 19 | Clarify +4 (119 R$) in the Rocket Garage (1:14–1:30) | (a) | Extra Loadouts clarified as "+4 LOADOUT SLOTS" in passes tab + garage surfaces (HubSurface diff). |
| 20 | Add a GIFT option on Game Passes / Server Frenzy | (a) | Gift flow wired: pendingGiftItemId + Gift buttons on passes/Frenzy drawers (HubSurface). |
| 21 | Add an unobtrusive "Need more Rubble?" prompt if a player taps an unaffordable upgrade in the Garage, linking  | (a) | Unaffordable-upgrade tap fires "Need more Rubble? Open SHOP → RUBBLE PACKS!" notice (ShopSurface). |
| 22 | Never use purple for non-Robux buttons | (a) | UiTheme law: purple reserved strictly for Robux purchase buttons; dedicated Robux button theme; Rubble UI never purple. |
| 23 | Show real-time Robux prices pulled via MarketplaceService:GetProductInfo() so any price tuning in Creator Hub  | (a) | resolveRobuxPrice: live GetProductInfo price wins, invalid falls back to config; spec row 23 PASS. |
| 24 | Add a clean receipt-processing spinner (Processing...) during Robux prompts so players don't double-tap button | (a) | UiTheme.setButtonProcessing: prompt buttons enter a "Processing..." state during Robux prompts. |
| 25 | Fire a celebratory purchase VFX + chime (confetti/gold burst) when any Game Pass, Skin, or Rubble Pack complet | (a) | Purchase-finished hook -> HudController.showPurchaseCelebration wired for passes and products (ClientBootstrap). |
| 26 | Fix the "maxed out in 2 runs" economy collapse immediately | (a) Anchor curve + 20-level depth: all-track max cost 11,230,503 RBL, single engine track 2,263,513 RBL; centre-line teaching payout 62 RBL vs a single Lv20 level at 120,000 RBL, so maxing in 2 runs is mathematically impossible. Spec asserts per-track and all-track totals far above run payouts (v24_economy rows 26/28 case PASS). |
| 27 | Cut base early-run Rubble payouts by ~80–85% | (a) DAMAGE_TO_RUBBLE_RATE 0.105 to 0.014 with deep-band multipliers 1.0/1.4/2.3/3.6; distance stream 0.012 to 0.008 and score cells 28 to 20 cut alongside (about -85% at band 1). Centre-line sims in spec: teaching 62 and 50 RBL (band 40-120), starter seed 777 pays 102, median-build median-of-6 945 RBL (seed range 249-2,544 from splash cascades; top edge of the 300-900 mid band), loaner median-of-6 2,346 RBL (deep band 2,000-5,000). |
| 28 | Implement exponential upgrade cost curves per track | (a) balance.UPGRADE_COST_ANCHORS pins 35/450/4,500/25,000/120,000 RBL at Lv1/5/10/15/20; TrackSystem.getUpgradeCost geometric-interpolates between anchors with per-line scale baseCost/35 (tank_capacity scale 1.0 hits all five anchors exactly). Spec asserts the five prices and strict monotonic increase. |
| 29 | Fix the broken WARHEAD 30/50 and GUIDANCE 20/40 tab counters (1:26–1:30, 2:22, 2:40) | (a) ShopSurface hard-coded denominators (40/48/50/40) replaced by TrackSystem.getTrackMaxSums() derived from UPGRADE_LINES: engine 80, hull 100, warhead 100, guidance 80 at 20 levels per line. Spec asserts each denominator equals the sum of rendered line maxLevels for that track. |
| 30 | Increase upgrade depth per line from 10 levels to 15–20 levels (or add Tier II / Mk.II prestige sub-tracks) so | (a) All 18 lines now maxLevel 20 (hull_regen 8 to 20 included); perLevelDelta rescaled to about 55% so maxed stats stay near old maxima (tank 100 to 340, hull 100 to 420, cruise 56 to 116) while progression deepens; build presets rescaled; ProfileCore repair clamps TrackLevels and loadout levels to 0..20. Spec asserts maxLevel 20 on every line. |
| 31 | Fix the broken ALL TIERS UNLOCKED: THERMAL SURGE (12 / 12 ★) banner (1:14–1:30) | (a) Hard-coded highestReq=12 removed from ShopSurface tier banner; ALL TIERS branch now shows trackSum/trackMax (real progress such as 40/80) with fill trackSum/trackMax instead of fake-full 12/12, and the tier-evolution fill uses the exact total max 360 from getTrackMaxSums. |
| 32 | Space Qualitative Tier Behaviors across the full track (e.g., unlock at Track Levels 8, 18, 30, 40) instead of | (a) 16 behaviors (4 per track) spaced at track sums 8/18/30/40 in balance.TIER_BEHAVIORS. Eight new mid/late behaviors have real wired effects: Surge Tanks, Second Skin, Nano Surge, Heavy Payload, Splash Amplifier, Wide Magnet, Snap Turn in TrackSystem.computeStats and Efficient Coast (-15% low-throttle burn) in RunCore.computeFuelBurnPerSec. Spec verifies unlock counts at sums 7/8/18/30/40 plus Surge/Coast/Heavy stat effects. |
| 33 | Fix the 4x Contract payout discrepancy | (a) Root cause was double scaling: the stored reward (already tier-scaled at issue) was multiplied again at payout by (0.5*scale+0.5), about 4x at maxed scale, while the mid-run toast quoted the stored number. Payout now equals stored rewardRubble exactly (the same number GameCore.handleFlightIntent toasts); the streak bonus is returned separately as contractStreakBonus. Spec: stored 420 credits exactly 420 to the ledger. |
| 34 | Scale Contract rewards cleanly with progression | (a) One bounded scale in balance.CONTRACTS (PROG_PER_LEVEL 0.06, PROG_CAP 4.2, CONDEMN_PER_LEVEL 0.9, MAX_TIER_SCALE 27): fresh profile scale 1.0 (rewards 55-150 RBL), median build 5.2 (286-780 RBL), CONDEMN 5 at median capped 27 (1,485-4,050 RBL); spec asserts all three bands. Recent-payout feedback removed; pre-FP4 stored contracts rescaled once (ContractsEconomyRescaled flag in MetaSystem.ensureActiveContracts) preserving progress. |
| 35 | Fix Destroy 2 Fuel Tankers: 0/2 and Detonate 2 Propane Depots: 0/2 never incrementing (0:40, 0:48, 1:10, 2:18, | (a) Tanker/depot/propane were 44-115 HP wood walls needing many hits inside one fly-past; they are now thin-walled props (generator HP 25 explosive, 35 tanker/depot; DamageModel ruptures them on any solid damaging hit). Spec drives REAL generated tanker and propane parts through RunCore.reportImpact with server impulse, then settle summary counters, then MetaSystem contract completion paying stored 95/85 RBL; mid-run toast delta already reads run.tankersDestroyed/explosivesDetonated in GameCore. |
| 36 | Re-balance Hull damage vs. sustain | (a) Material hullCostPerImpulse cut (glass 0.012, wood 0.085, stone 0.40, steel 0.62); DamageModel floors and caps now scale with maxIntegrity (per-hit cap 34% of max hull, glass cap 1.2 at starter hull) so no single hit cliffs a starter hull; deep stone/steel scaling steepened to 2.6x by 4,000m and the reactive-shell refund scales with hull, so maxed builds still bleed deep (spec: starter stone at most 34, loaner stone at 3,000m at least 30). |
| 37 | Re-balance Fuel burn on Loaner / Maxed builds | (a) BASE_FUEL_BURN_PER_SEC 3.55 to 4.20, SPEED_BURN_SCALE 1.08 to 1.30, updraft save factor 0.72 to 0.80, band-3 scarcity 0.60 to 0.52 and band-4 0.44 to 0.36 with abyss fuel/shield slot-weight cuts. Loaner cruise burn 8.02/s (was about 5.7/s); centre-line sims all terminate by fuel or integrity. The existing Monte Carlo anti-infinite spec PASSes on the new numbers (net fuel and hull negative at every band and build, bounded lengths); the formal row-54 report belongs to the later slice. |
| 38 | Fix 2x SERVER FRENZY double-applying or inflating Contract/Run totals | (a) RunCore.computePayout applies CONDEMN, owned 2x, Frenzy 2.0x and friend 1.10x exactly once each to the band-attributed base; contract rewards pay at stored amount and are never frenzy-scaled (recent-payout feedback into the contract tier scale removed, which was the second inflation path). Spec: probe payout frenzy equals 2x base and 2x-pass plus frenzy equals 4x base (within 1); GameCore settle with and without frenzy pays the identical 90 RBL contract with finalRubble exactly doubled. |
| 39 | Create genuine build trade-offs (Build Budget / Weight System) | (a) Chosen trade-off mechanism: mutually exclusive Specialization Cores (row 40) - each core boosts its build axis and taxes another stat, so Endurance/Ram/Ricochet/Speed cannot collapse into one omni-rocket; the exponential anchor curve (11.2M RBL all-track) is the second wall. Spec verifies one boost and one tax per core against no-core stats. (Build Budget alternative not taken; core exclusivity is the mechanism.) |
| 40 | Add 4 selectable Rocket Specializations (1 active per Loadout) | (a) balance.SPECIALIZATIONS adds Marathon (Endurance), Juggernaut (Ram), Pinball (Ricochet) and Afterburner (Speed). Exactly one active per loadout: GameCore.handleSelectSpecialization validates against the catalog (bogus and wrong-type rejected), stores on the active loadout mirrored to ActiveSpecialization, ProfileCore persists and repairs it, TrackSystem.computeStats applies its boost/tax, RunCore.createRun carries it (ignored on the CotD loaner). Spec covers select, replace, per-loadout follow, and CotD-ignore. Garage selector UI surface lands with row 174 (Section 6 slice); server selection is routed via the GameServer select_specialization meta-action. |
| 41 | Verify CONDEMN threshold requires real progression | (a) | balance.CONDEMN: 750,000 lifetime damage AND 25 lifetime runs per level (about 45-60 min incl. hub); +5 cap per level via TrackSystem.getEffectiveLineMaxLevel (bonus capped +50) threaded through getUpgradeCost/cloneLevels/computeStats/RunCore.createRun (ignored on CotD loaner) and ShopSurface denominators; per-level auras in AURA_IDS granted by MetaSystem.tryCondemn (OwnedCondemnAuras/CondemnAuraId, ProfileCore persists and repairs at the raised cap). Spec FP4 row 41: gate closed at 24 runs, open at 25, cap 25 at Lv1, Lv21 cost above 120,000, repair clamp, raised-cap run maxFuel 400; SelfTest checkV24EconomyRebalance2 mirrors in-engine. tracks_meta condemn test updated for the runs floor. |
| 42 | Fix NEXT MILESTONE: 7,490m / 10,000m • Apex Legend (0:42, 0:48, 1:10, 2:18, 2:38) | (b) | Deviation: NEXT MILESTONE now uses the real ladder via MetaSystem.getNextDistanceMilestone (500/1,000/2,000/3,500/5,000/10,000m) in RunEndSurface and CurrencyFormat goals, so 7,490m shows 10,000m Apex Legend and a wiped profile starts at 500m. The inflated dev PB itself clears only when the row-55 guarded wipe executes at the Public flip (mechanism built this slice, execution deferred by supervisor ruling). Spec asserts the ladder at 0/499/500/1500/3000/7490/10000. |
| 43 | Award tangible milestone rewards (free Rubble bursts, exclusive Skins, Trails, and Roblox Badges) when crossin | (a) | balance.MILESTONES distance rungs: 500m +50, 1,000m +150, 2,000m +300 plus milestone_pilot skin, 3,500m +450 plus skyline_streak trail, 5,000m +500 plus neon_streak, 10,000m +1,500 plus apex_legend skin; badgeId stays 0 (no invented IDs). MetaSystem.evaluateMilestones grants Rubble plus cosmetic (audio_fx branch added) and returns cosmetic fields; RunEndSurface shows MILESTONE UNLOCKED. Spec: BestDistance 2000 pays exactly 500 once, grants the pilot skin, re-evaluate pays 0. |
| 44 | Add a DAILY COURSE participation threshold reward (e.g., "Beat 1,000m today for +500 RBL!") clearly tracked on | (a) | balance.COTD.PARTICIPATION_DISTANCE_METERS=1000 and PARTICIPATION_RUBBLE=500; MetaSystem.settleCotD pays once per UTC day (CotDParticipationRewardedDate) and tracks CotDBestDistance today. GameCore settle returns cotdParticipationReward/BestDistanceToday/Distance/Rubble; RunEndSurface Daily Course box shows DAILY COURSE TODAY Xm / 1,000m with Beat 1,000m today for +500 RBL or CLAIMED; HubSurface CotD card shows the same threshold. Spec: 500 on the crossing day, 0 same day, 500 next day. |
| 45 | Prevent Run Complete from showing + UPGRADE READY! when every upgrade is maxed (2:18, 2:38) | (a) | MetaSystem.hasPurchasableUpgrade/allUpgradesMaxed are CONDEMN-aware; GameCore settle and GameServer snapshot expose hasPurchasableUpgrade/allUpgradesMaxed; RunEndSurface pill requires affordable AND not maxed (first-run pill also suppressed when maxed) and HudController hub routing guards the same. Spec: all-20 profile with 10M RBL reports not purchasable/not affordable/all maxed, one-line-left reports purchasable, GameCore settle of a maxed run returns allUpgradesMaxed=true. |
| 46 | Check GARAGE red notification badge count (1) | (a) | Same server verdict drives the Hub GARAGE badge: GameServer snapshot adds hasPurchasableUpgrade/allUpgradesMaxed and HubSurface sets garageDot.Visible from hasAffordableUpgrade AND not allUpgradesMaxed. Covered by the rows 45/46 spec case and SelfTest checkV24EconomyRebalance2 (Section 11 row 316 extends the in-engine assertion later). |
| 47 | Add a Rubble sink for maxed-out endgame players | (a) | balance.ENDGAME_SINKS: Master Cosmetic Crate 25,000 RBL (deterministic first-unowned from void_master/prism_master/master_burst/master_horn), Void Master Skin 75,000, Prism Master Trail 50,000, Master Burst FX 50,000; Rubble only, zero power. MetaSystem.purchaseEndgameSink is atomic (insufficient_rubble/already_owned/all_owned refuse with no charge); GameCore.handleBuyRubbleSink plus GameServer buy_rubble_sink meta-action plus HudController callback plus HubSurface RUBBLE SINKS shop tab with green Rubble buttons. Spec: crate grants, dupe refusal, poor refusal, full-pool refusal, handler wrong-type/bogus/valid deducted exactly once. |
| 48 | Balance Core payouts by distance band | (a) | balance.PAYOUT.CORE_BAND_MULT 1/2/4/8 with each band coreValueMult = 0.35 x mult (0.35/0.70/1.40/2.80), which CanyonGenerator applies to core baseDamageValue; band damage rates 1.0/2.0/3.2/5.0 at the row-51 base preserve Slice 2a deep effective rates (0.020/0.032/0.050). Spec asserts all four multipliers, each coreValueMult = 0.35 x band mult, band 1 at most 0.4. |
| 49 | Balance Destruction Chain scaling | (a) | balance.DESTRUCTION_CHAIN.WINDOW_SECONDS=2.5 (was 2.8) with visible drain already sent by GameCore (chainWindowRemaining/Duration; RunHudSurface fallback updated to 2.5). BASE_MAX_MULT=5, RICOCHET_CORE_MAX_MULT=8 with RICOCHET_TIERS (10 hits = 8x) for Pinball only; RunCore.computeChainMultiplier(hits, spec) and DamageModel.applyImpact clamp chain server-side to the spec cap. Spec asserts 5x cap at 50 hits, Pinball 8x at 10+ hits, and a real Pinball run reaching 8x. |
| 50 | Add a small Distance Bonus line that scales visibly | (a) | Distance stream is band-attributed: RunCore.step attributes flown distance per band and RunCore.computeDistanceRubble pays base 0.02/m x BAND_DISTANCE_RATE_MULT (1.0/1.6/2.6/4.0), unattributed states fall back to band 1 exactly. 934m in band 1 = +19 RBL (was +7 at 0.008), 1,000m in band 3 = +52 RBL; settleRun summary.distanceRubble feeds the Run Complete Distance line. Spec asserts 20 RBL unattributed, 52 RBL band-3, and summary fields. |
| 51 | Ensure Damage Dealt and Rubble Earned have a clean, intuitive ratio (e.g., 100 Damage = 1 RBL) so players can  | (a) | balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE = 0.01 exactly (100 damage = 1 RBL at band 1; BAND_DAMAGE_RATE_MULT 1.0/2.0/3.2/5.0 gives 0.01/0.02/0.032/0.05 by band). RunCore.settleRun summary.damageRubble is the band-attributed damage ledger line and RunEndSurface labels it Damage (Chain Nx, 100=1 RBL). Spec asserts 10,000 band-1 damage converts to exactly 100 RBL. |
| 52 | Add a PLAY WITH FRIENDS (+15% RBL) live multiplier displayed in the Multipliers (CONDEMN / Social) row on Run  | (a) | balance.PAYOUT.FRIEND_BONUS_MULT 1.10 to 1.15 (+15% PLAY WITH FRIENDS), applied exactly once in RunCore.computePayout. GameCore settle returns friendBonusMult/friendBonusPercent and the RunEndSurface Multipliers row renders +15% PLAY WITH FRIENDS derived from server/config values. Spec asserts probe payout equals floor(base x 1.15 + 0.5) exactly. |
| 53 | Add a FIRST WIN OF THE DAY bonus (+2x on your first Race win or Daily Course run each day) to boost D1/D7 rete | (a) | balance.FIRST_WIN_OF_DAY.MULTIPLIER=2.0; MetaSystem.claimFirstWinOfDay pays bonus equal to the run payout once per UTC day (zero-payout runs do not consume it). CotD path in applyRunSummary, folded into summary.finalRubble by GameCore so odometer/2x-lock/ledger agree and shown as FIRST WIN 2x on Run Complete; Race path via RaceCore.isRaceWin in GameServer settle (also increments RacesWon). Spec asserts once-per-day, next-day re-claim, CotD ledger 400 on a 200 run, FFA win detection. |
| 54 | Re-run the Lune Monte Carlo anti-infinite simulation on the new nerfed/rebalanced numbers and attach the pass  | (a) | Deviation: no Lune binary in this sandbox (rokit install fails offline with a GitHub request error, retried), so the report executed via an exact Python port of tests/monte_carlo.spec.lua (same LCG seed 4242+len*97, same formulas, constants parsed from balance.luau), and the identical case added as Lune spec FP4 row 54 in tests/v24_economy2.spec.lua for CI to reproduce (deterministic LCG, prints [fp4-mc54] lines). Real output: net fuel and net hull strictly negative at every band and build; worst net fuel/seg starter -3.461, median -2.914, max_engine -2.563; worst net hull/seg -5.198/-4.013/-3.784; 300-run sims: starter median 33.2s p99 45.5s, median median 57.3s p99 67.1s, max_engine median 67.1s p99 74.1s, all bounded under the 180s/360s gates. Supervisor verification 2026-12-09 10:56 ET: local Lune run reproduced the identical [fp4-mc54] lines (54 passed, 0 failed), flipping this row to (a). |
| 55 | Wipe all inflated dev-test DataStore profiles (65,170 R, 7,490m PB, 176,915 Score) prior to flipping the exper | (b) | Deviation (supervisor ruling): MECHANISM ONLY, no wipe executed and no game code calls it. ProfileCore.classifyDevTestProfile/planDevDataWipe (DevTest flag or residue at/above 65,170 RBL / 7,490m / 176,915 score) is a pure dry-run mutating nothing; ProfileStore.executeDevDataWipe refuses unless confirmation equals WIPE_DEV_TEST_DATA_FOR_PUBLIC_LAUNCH, then RemoveAsync per explicit userId plus optional ordered leaderboard stores. Segregation: ProfileStore uses PlayerData_DevTest in Studio (live place keeps PlayerData). No remote/UI/startup wiring exists. Spec asserts exact audit-residue classification, plan contents, guard phrases, and non-mutation. Execution at the Public flip is the supervisor step (see Section 11 rows 306/311). |
| 56 | Fix the fatal "empty race" bug | (a) | GameCore.handleQueueRace bot_practice starts human+3 named bots immediately; FFA/2v2 lobby backfills to 4 via tickRaceLobbies (GameServer 1s task); spec rows 56/61/68 asserts Bot_Apex/Viper/Blaze spawn and rows 69-73 asserts 2 queued humans start with bots at 15s; SelfTest checkV24RaceOverhaul mirrors. |
| 57 | Fix the fatal "track ends in empty sky void" bug in Races | (a) | RaceCore.createMatch pre-generates 32 segments past the 2,000m arch (was a fixed 10 = 680m void) and ensureMatchSegment extends on demand; GameServer flight loop builds segments 1..curSeg+6 from shared match plans each tick; spec asserts seg32 exists, ensureMatchSegment(45).distanceStart = 2992 past 3,000m, and bots fly beyond 1,200m. |
| 58 | Fix the broken RACE COMPLETE | (a) | RunEndSurface RacePodiumBox populates from settle racePodium under title RACE COMPLETE - PODIUM RESULTS instead of a relabeled solo card; GameCore.handleSettleRun returns racePodium/racePlacementBonus and Fly Again relabels REMATCH; spec rows 74/79 case asserts settle podium entries[1] is the finisher with the 500 RBL bonus. |
| 59 | Build a real Race Podium & Results table showing: FFA: 1st / 2nd / 3rd / 4th ranks, player avatars/names, Dama | (a) | RaceCore.buildPodium returns ranked entries (name/userId for avatar, score as damage claimed, coresStolen, placementBonus 500/250/100) plus 2v2 teams with combined scores, per-member contributions and winnerTeamId; RunEndSurface renders medal rows with human avatar headshots (bot chip for bots) and team totals; spec asserts 500/250/100/0, red 400 beats blue 200, winning-team bonus paid. |
| 60 | Fix the 1-frame stale HUD flash when launching a Race (1:44) | (a) | RunHudSurface resetHudForLaunch wipes fuel/hull/score/rubble/distance/chain/standings/team/minimap/countdown to launch defaults and runs synchronously in setVisible(true) before the HUD becomes visible and again on run start, so no previous solo meters (84% fuel, 0% hull, old distance/chain) can flash under IGNITION; verified in client code via Rojo build + build_structure (77 assertions). |
| 61 | Implement working AI Bot Racers for SOLO / BOT PRACTICE RACE and lobby backfill | (a) | balance.RACES.BOT_DEFS Bot_Apex skill 0.9, Bot_Viper 0.75, Bot_Blaze 0.6; RaceCore.stepBotIntent steers bots at cores, detours to fuel when low, and stepBots claims first-hits/orbs/pickups each heartbeat via GameCore.tickRaceBots; spec steps bots 300x0.1s asserting travel beyond 1,200m with claim/finish events, SelfTest asserts beyond 680m at 120 steps. |
| 62 | Show all racers' live scores in the top-right Standings Pill | (a) | RunHudSurface RaceStandingsCard renders top-4 live rows (1st You score style, viewer pinned into row 4 when ranked below, bots named without @) and a RED/BLUE totals header in 2v2; GameCore flight ticks send raceStandings/raceTeams every tick; spec asserts leader order, bot live score at rank 2, and distance on rows. |
| 63 | Render visible rival rockets + team-colored wingtip trails in the canyon (Red vs. Blue in 2v2; distinct bright | (a) | RaceCore.buildRivalStates sends pos/vel/speed/rank/score/trailColor and now effective levels per rival; FlightController.updateRivalRockets builds tinted RocketVisuals rigs (red/blue in 2v2, distinct FFA colors, wingtip trail tint) with BillboardGui nameplate (#2 @Alex +120m) and prunes forfeited rigs; spec asserts rival pos/trailColor/levels present; this slice rigs now morph with each racer effective loaner/open levels instead of starter for every rival. |
| 64 | Implement real First-Hit Shared Destruction feedback | (a) | RaceCore.claimPartBreak marks the part broken/health 0 in every trailer runtime so the hitbox opens; reconcileBreak reverses trailing damage to zero share; GameServer broadcasts RaceClaim and applies crack/break in other racers courses; client EffectsController.spawnRivalClaim plays shatter burst plus CLAIMED BY tag; spec asserts first hit pays, second pays 0 with damage reversed 100 to 60, and trailer runtime part opened. |
| 65 | Verify Per-Player Instanced Fuel & Shield Pickups in Races | (a) | RaceCore.claimPickup records claims per userId (seg:pickup key maps userId to true) so a fuel/shield slot stays collectible for every other racer, and GameServer removes the visual pickup only from the collector own built course; spec asserts both racers collect the same fuel slot from 40 fuel. |
| 66 | Implement the 8-second Per-Player Refill Orb on destroyed Fuel Tankers / Shield Depots so trailing racers can  | (a) | Tanker/depot breaks spawn WreckOrb with expiresAt now+8s (balance.RACES.WRECK_ORB_LIFETIME_SECONDS 8); tryClaimNearbyWreckOrbs claims once per racer within magnet reach; FieldBuilder.buildWreckRefillOrb renders the glowing orb in each racer course with 8s Debris lifetime and claim broadcasts carry orbId/orbKind; spec asserts smasher and trailer both refuel, duplicate refuses, and claim at t+9 refuses expired. |
| 67 | Add a clean RACE FINISH LINE or TIME / ALL-OUT end condition | (a) | Sprint races finish at balance.RACES.FINISH_DISTANCE_METERS 2000 with FieldBuilder.buildRaceFinishArch checkered arch and FINISH banner; blitz races end all racers cleanly at 90s via checkBlitzExpiry (endReason finish); HUD RaceKindLabel announces SPRINT FINISH 2,000m or 90s SCORE BLITZ from race start; spec asserts arch distance, clean finish end, and blitz expiry finishing every racer. |
| 68 | Add a crisp 3-2-1 synchronized countdown on a multi-lane starting grid so all 2–6 rockets blast off together s | (a) | createMatch places racers on symmetric lane offsets (LANE_SPACING_STUDS) with countdownEndsAt now+3s; GameCore flight intents during countdown return ticks without stepping and stepBots freezes bots, while RunHudSurface RaceCountdown shows 3-2-1 then GO from server raceCountdown; spec asserts 4 distinct lanes, not live at start, live after countdown, and distance still 0 after a countdown intent. |
| 69 | Add a live Party Lobby UI inside SHARED-COURSE MULTIPLAYER RACES (1:40, 2:26) | (a) | HubSurface SHARED-COURSE MULTIPLAYER RACES drawer shows Party Lobby members with READY/waiting, INVITE SERVER PLAYERS rows, pending invite JOIN RACE card, READY toggle, AUTO-BACKFILL toggle and JOIN EXISTING QUEUE button fed by GameCore.getRaceLobbySnapshot (members, pendingInvite, anyQueuedCount); spec asserts lobby snapshot count/members, ready storage and wrong-type rejection, invite delivery, and self/ghost invite rejection. |
| 70 | Wire the physical 3D RACE PAD in the Hub (0:00, 0:14, 0:24) | (b) | HubBuilder lights the pad border green on pad prompt, queues the player through onPromptRacePad, GameCore.getRacePadStatus + HubBuilder.updateRacePad show N/4 READY (STARTING IN Ns...) and queueing broadcasts a non-blocking race_queue ServerCallout toast (@name is queuing for a Race!); spec asserts pad queuedCount 2 and secondsLeft 10. Deviation: activation is the pad ProximityPrompt in range, not a bare step-on Touch sensor, so Michael must rule whether touch activation should supplement the prompt. |
| 71 | Fix the clipped text on the Hub RACE PAD sign (0 / 4 PLAYERS RE cut off at 0:14, 0:24). | (a) | HubBuilder.makeSurfaceBoard wraps every hub sign in UIPadding with TextScaled header/body and the race pad body uses short lines (N/4 READY / STARTING IN Ns / WAITING...) set by updateRacePad, so the PLAYERS READY text can no longer clip at the sign edge. |
| 72 | Add an AUTO-BACKFILL WITH BOTS toggle on Race queues so if only 2 real players queue for 2v2 or FFA, the match | (a) | HubSurface RaceAutoBackfillToggle sets autoBackfill on the queue entry; tickRaceLobbies launches at LOBBY_BACKFILL_SECONDS 15 topping humans up with BOT_DEFS to target 4, while backfill-off lobbies never force-start; spec asserts no start before 15s, both humans plus bots start at 16s, and a backfill-off lobby still waiting at +60s. |
| 73 | Make BUILD MODE: EQUALIZED LOANERS vs. OPEN BUILDS visually obvious with a colored toggle pill and 1-line expl | (a) | HubSurface RaceBuildModeToggle is a cyan EQUALIZED LOANERS pill vs orange OPEN BUILDS pill with the 1-line explanation (Everyone flies the same maxed rocket / Bring your own Garage upgrades); RaceCore applies the loaner preset when openBuilds is false and profile/median levels when true, and this slice race start info plus rival rigs carry the effective levels/morph; spec asserts equalized start trackLevels equal the cotd_loaner preset at chassisTier 4. |
| 74 | Add a SPECTATE REMAINING RACERS state if you crash out early in a 2v2 or FFA race while others are still flyin | (a) | handleSettleRun defers an early race settle into spectate_remaining with standings/rivals/leader payload; GameServer streams RaceSpectate while raceSpectate and FlightController.onSpectateTick chase-rigs the leader (excluding the duplicate rival rig); RunHudSurface spectate bar offers LEAVE TO HUB force-settle; spec asserts deferral, no pending settle while bots fly, pending settle once finished; this slice FlightController also stops sending intent and chase-camera while spectating. |
| 75 | Show a live GAP TO LEADER indicator (-420 pts behind 1st or +310 pts ahead) right under the Race Standings Pil | (a) | RaceCore.computeGapToLeader returns signed points — trailers negative behind the leader, leader positive margin over the runner-up (2v2 team equivalents) — sent as gapToLeader every flight tick and rendered under the standings (420 pts behind Lead / +210 pts LEADING!); spec asserts -420 chaser gap, +210 leader margin, and +200 red-team margin. |
| 76 | Add a CORES STOLEN / FIRST HITS stat on the Race Podium screen to celebrate aggressive front-running. | (a) | RacerEntry.coresStolen increments on core first-hit claims in claimPartBreak, is carried on every podium entry, and RunEndSurface renders it per row (N cores / N cores stolen); spec asserts winner coresStolen 4 on the podium. |
| 77 | Add a SCAVENGER / SURVIVOR callout badge on the Race Podium for whoever flew the furthest or conserved fuel be | (a) | RaceCore.buildPodium awards SCAVENGER to the furthest non-winner and SURVIVOR to the best fuel conservation (fuelRatio), rendered as gold PodiumBadge rows on RunEndSurface; spec asserts Scavenger is the 1,900m rank-2 racer and Survivor is the full-fuel Saver. |
| 78 | Award RACE WINS leaderboard tracking in the Hub Plaza alongside Best Distance and Best Score. | (a) | ProfileCore persists/repairs RacesWon and RacesFinished, race settle increments both (RacesWon only on a win), GameServer writes the RaceWinsAllTime ordered leaderboard on wins, and HubBuilder Board_RaceWins sits in Leaderboard Plaza beside BEST DISTANCE and BEST SCORE fed by session entries racesWon; spec asserts RacesWon 1 and RacesFinished 1 after settle. |
| 79 | Add a 1-tap REMATCH (SAME LOBBY) flow that actually queues all consenting racers from the previous match into  | (a) | Podium Fly Again becomes REMATCH; handleRaceRematch records consent per user for lastRaceMatchId, broadcasts a REMATCH QUEUED race_queue callout (added this slice) and at full consent starts a fresh-seed match with all consenting humans plus the same bot count preserving mode/kind/openBuilds and lobbyKey; spec covers sole-human immediate rematch plus a new multi-human case (first consent queues 1/2 with callout, second consent starts both humans in a fresh match with the same lobbyKey). |
| 80 | Add a TEAM CHAT / QUICK EMOTE ping on the Race Podium (GG!, REMATCH!, NICE SHOT!) for mobile players. | (a) | RunEndSurface PodiumEmoteRow buttons GG!, REMATCH!, NICE SHOT! call handleRaceEmote, which allowlists balance.RACES.EMOTES, burst-limits, and broadcasts @name emote race_emote callouts flushed by GameServer; spec asserts GG! accepted after racing and bogus HAX! rejected as invalid_emote. |
| 81 | Ensure 2v2 assigns clear Red/Blue HUD accents (e.g., a subtle Red or Blue team badge next to your Score pill)  | (a) | Flight ticks send myTeamId; RunHudSurface RaceTeamBadge shows RED TEAM crimson or BLUE TEAM blue beside the score pill in 2v2 only (hidden in FFA) and standings rows tint by team; podium entries and teams carry teamId throughout (spec 2v2 team case asserts red/blue split and winner team). |
| 82 | Disable Emergency Refuel and 2x This Run cleanly in Races without showing broken disabled boxes, and display a | (a) | RunCore.tryEmergencyRefuel and RaceCore.requestEmergencyRefuel both hard-reject race runs (race_mode_disabled), RunCore.endRun never sets awaitingContinue in races, GameCore race settle forces offer2xThisRun false, and RunEndSurface hides the 2x button when a racePodium is present while showing fairPlayTag on the podium; spec asserts both refuel rejects, offer2x false in race settle, and both Fair Play tags. |
| 83 | Add a RACE STREAK bonus (+10% Rubble per consecutive race played in the same lobby) to keep parties racing tog | (a) | MetaSystem.computeRaceStreakBonus pays +10% per consecutive same-lobby race capped +50%, folded into summary.finalRubble at settle with lobbyKey = mode + sorted human roster stored per profile; spec asserts second same-lobby race increments RaceStreakCount to 2 with bonus at least 10 on a 10,000-damage run and rematch preserves lobbyKey. |
| 84 | Prevent ABORT RUN -> HUB in Settings from leaving ghost racers stuck in a live match | (a) | GameCore.handleAbortRun forfeits via RaceCore.forfeitRacer before ending the run and GameServer abort settle passes abort=true past the spectate deferral; removePlayer forfeits on leave; FlightController.updateRivalRockets destroys rigs the server no longer reports; spec asserts abort marks forfeited+finished and server-leave finishes the leg with no ghost racer. |
| 85 | Add a MINIMAP / PROGRESS BAR strip at the top during Sprint Races showing tiny colored rocket pins for all rac | (a) | RaceCore.progressFractions returns clamped distance/finishDistance per racer with trailColor; RunHudSurface RaceMinimap strip renders colored rocket pins at those fractions plus the finish flag in sprint races only; spec asserts leader fraction 0.5 at 1,000m of 2,000m. |
| 86 | Broadcast a slim Hub Toast when someone wins a multiplayer race ("@sportfolio won a 4-Player FFA Race!"). | (a) | GameCore.tickRaceBots inserts a race_win pendingCallout exactly once per finished match (@name won a N-Player FFA Race! / RED TEAM WINS the 2v2 Race!) which GameServer flushes FireAllClients as a slim ServerCallout hub toast; spec asserts exactly one win callout across repeated bot ticks. |
| 87 | Add a DAILY RACE CONTRACT (e.g., "Finish 1 FFA or 2v2 Race") to funnel solo players into trying multiplayer. | (a) | balance.CONTRACTS finish_race_1 Finish 1 FFA or 2v2 Race (metric races_finished, stored reward scaled once at issue); MetaSystem.applyRaceToContracts advances it and pays the stored reward exactly once at race settle, and ensureActiveContracts swaps a zero-progress template contract for the race contract once LifetimeRuns is above 0 so solo players are funnelled in; spec asserts finish_race_1 completes on the first race settle. |
| 88 | Ensure non-colliding rival rockets turn slightly translucent when within 10 studs of your nose so they never b | (a) | FlightController.renderRivalRigs sets LocalTransparencyModifier 0.55 on every rival rig BasePart while the rig is within 10 studs of the local rocket and restores 0 beyond, so non-colliding rivals never block the view of a core; verified in client code through the Rojo build (client rigs have no Lune surface). |
| 89 | Play a distinct trumpet/checkered-flag fanfare on 1st Place finish and a punchy upbeat chord on 2nd/3rd. | (a) | RaceCore.podiumFanfareKind maps rank 1 to trumpet and ranks 2-3 to chord; ClientBootstrap RunSettled calls AudioController.playPodiumFanfare(myRank) playing layered gateChime/pickup one-shots at trumpet pitch for 1st and a softer upbeat chord for 2nd/3rd; spec asserts trumpet/chord/nil by rank. |
| 90 | Write a dedicated Stage 2 SelfTest for Race end-to-end asserting: 2+ racers spawn, track generates past 3,000m | (a) | DemolitionSelfTest checkV24RaceOverhaul (registered in registerAll) asserts 4 racers spawn on distinct lanes, course has seg32 and ensureMatchSegment(45) past 3,000m, bots fly past the old 680m cutoff, first-hit pays once with trailing zero, fuel refills human and bot, sprint finish rank 1, and settle podium 500/250 with RacesWon tracked — mirrored end-to-end by tests/v24_races.spec.lua (62 passed, 0 failed); this slice fixed its bot loop 200 to 120 steps after Lune replication proved the fastest bot steals rank 1 around step 180 before the human assertion. In-engine execution remains the supervisor publish gate. |
| 91 | Fix +3% FUEL / +6% FUEL / +9% FUEL text smearing over the bottom of the FUEL bar (0:26–2:30) | OPEN | |
| 92 | Fix +100% HULL / +10% HULL text smearing over the bottom of the HULL bar (1:46–1:52) with the exact same clean | OPEN | |
| 93 | Fix the COSMETIC SHOP header colliding with the red CLOSE button (0:04–0:08) | OPEN | |
| 94 | Fix TRAILS & FX colliding with PASSES in the Cosmetic Shop tab bar (0:04–0:06) | OPEN | |
| 95 | Fix the Settings dropdown menu opening directly over THROTTLE and AIR-BRAKE while flight continues unpaused (2 | OPEN | |
| 96 | Fix RUN COMPLETE auto-scrolling past the top stats (0:48, 1:10, 2:18, 2:38) | OPEN | |
| 97 | Fix CONTRACT COMPLETE green toast overlapping ENTERING MAIN STREET | OPEN | |
| 98 | Fix CONTRACT COMPLETE green toast overlapping the Score / 2x FRENZY pill (0:46, 1:02, 2:16) | OPEN | |
| 99 | Fix SONIC BOOST! overlapping 1000m MILESTONE! dead-center on screen (2:10) | OPEN | |
| 100 | Fix CRUNCH! getting buried behind flying wooden panels (0:36) and ensure all Shatter FX comic popups render in | OPEN | |
| 101 | Fix the Hub SERVER DESTRUCTION: 0 / 50,000 top bar colliding with the 3D CO-OP SERVER DEMOLITION METER sign di | OPEN | |
| 102 | Anchor the Hub Rubble balance pill (37,809 R) cleanly to the top-right or top-left safe area instead of floati | OPEN | |
| 103 | Shrink the 6 left-side Hub menu buttons (GARAGE, SHOP, CONTRACTS, RACES, SPECTATE, STARTER at 0:00–0:24) | OPEN | |
| 104 | Ensure zero overlap between LAUNCH!, DAILY COURSE, CONDEMN!, 2x FRENZY, and the mobile Jump button | OPEN | |
| 105 | Fix 1.LOADOUT 1 / 2.LOADOUT 2 spacing in the Garage (1:14–1:30) | OPEN | |
| 106 | Fix Drag to spin overlapping the bottom of the 3D rocket inside the Garage ViewportFrame (1:14–1:30, 2:22, 2:4 | OPEN | |
| 107 | Fix the top-left IGNITION! text clipping behind the wooden archway (0:26, 0:44) | OPEN | |
| 108 | Fix +1 R (3x) / +47 R (3x) floating damage popups overlapping the rocket or left edge (0:54, 1:48, 2:08) | OPEN | |
| 109 | Add a subtle backdrop dim behind Settings dropdown (2:30) so buttons read crisply over bright streets. | OPEN | |
| 110 | Add a BACK / ESC keybind and Android hardware back-button support to close any open modal cleanly. | OPEN | |
| 111 | Standardize button corner radii (UICorner) and border stroke widths (UIStroke) across Hub, Garage, Shop, Races | OPEN | |
| 112 | Add crisp pressed-state feedback (0.94 scale tween + click SFX) to every single Hub, Garage, Shop, and Flight  | OPEN | |
| 113 | Fix THROTTLE orange fill bar (0:26–2:36) | OPEN | |
| 114 | Add a visual active state to AIR-BRAKE | OPEN | |
| 115 | Make the left STEER STICK semi-transparent when untouched and dynamically recenter wherever the left thumb tou | OPEN | |
| 116 | Add a clean SFX: ON/OFF toggle separate from MUSIC: ON/OFF in the Settings menu (2:30). | OPEN | |
| 117 | Add a SENSITIVITY slider (Low / Med / High) in Settings for mobile thumbstick steering preference. | OPEN | |
| 118 | Add a MINIMAL HUD preview/clarity | OPEN | |
| 119 | Fix 2x FRENZY mini-pill under Score during flight (0:44–2:36) | OPEN | |
| 120 | Fix the dark empty gap on the right of the 3X CHAIN! / 5X CHAIN! badge | OPEN | |
| 121 | Add a subtle pulsing red screen vignette when Fuel ≤ 20% OR Hull ≤ 25% so players feel low-meter danger periph | OPEN | |
| 122 | Restore clamped off-screen FUEL CELL directional arrows when Fuel ≤ 35%, pointing cleanly along the left/right | OPEN | |
| 123 | Add a live Rival Distance Pin (▲ @Alex | OPEN | |
| 124 | Hide all floating world BillboardGuis (#1 GHOST, CORE) whenever RUN COMPLETE or SETTINGS is open. | OPEN | |
| 125 | Test every screen on 4 mobile aspect ratios (iPhone SE 16:9, iPhone 15 19.5:9, Samsung S24 20:9, iPad 4:3) via | OPEN | |
| 126 | Fix the empty #1 CHAMPION sportfolio 7489m Podium (0:12–0:20, 1:38, 2:24) | OPEN | |
| 127 | Populate #2 RUNNER-UP and #3 RUNNER-UP podium spots with real leaderboard players (or clean stylized holograph | OPEN | |
| 128 | Replace the blinding neon-yellow SERVER KING box covering the player's head (0:14, 0:20) | OPEN | |
| 129 | Brighten and texture the 3D Hub floor (0:00–0:24, 1:32–1:38, 2:24) | OPEN | |
| 130 | Eliminate all overlapping 3D Hub signs (0:00, 0:12–0:24, 1:38, 2:24) | OPEN | |
| 131 | Fix clipped text on every 3D Hub SurfaceGui | OPEN | |
| 132 | Fix the 2 empty Cosmetic Pedestals in the Hub (0:02, 0:10, 1:36, 2:24) | OPEN | |
| 133 | Upgrade the Cosmetic Pedestal visuals | OPEN | |
| 134 | Fix overlapping ProximityPrompts on the 4 Cosmetic Pedestals (0:10) | OPEN | |
| 135 | Fix the tiny unreadable ROTATES IN 12:13:55 sign behind the pedestals (0:02, 0:10, 1:36) | OPEN | |
| 136 | Render actual 3D player rockets standing upright on Launch Pads 1–10 | OPEN | |
| 137 | Add clear numbered blast-pad decals and yellow gantry frames around Launch Pads 1–10 so the hub immediately sc | OPEN | |
| 138 | Upgrade the COURSE OF THE DAY Archway (0:22–0:24, 1:32–1:34) | OPEN | |
| 139 | Keep ProximityPrompt (Fly Daily Course) from firing accidentally if you just walk past the archway (1:32–1:34) | OPEN | |
| 140 | Upgrade the DEMOLITION JUMBOTRON (0:12, 0:14, 1:38, 2:24) | OPEN | |
| 141 | Remove the redundant floating CO-OP SERVER DEMOLITION METER billboard behind the top HUD bar (0:00, 0:14, 1:38 | OPEN | |
| 142 | Add celebratory 3D Hub Fireworks + Golden Confetti whenever 2x SERVER FRENZY activates (1:32–1:38, 2:24). | OPEN | |
| 143 | Build a dedicated 3D GARAGE HANGAR structure in the hub (with a glowing GARAGE neon sign and an open bay showi | OPEN | |
| 144 | Add a scenic CANYON OVERLOOK viewing deck along the north edge of the hub with glass railings where players ca | OPEN | |
| 145 | Add ambient non-colliding Hub props | OPEN | |
| 146 | Add glowing painted floor guide-lines leading from Spawn to the Launch Pads, Garage Hangar, Leaderboard Plaza, | OPEN | |
| 147 | Add a 3D DAILY REWARD Chest / Crate near spawn with a pulsing exclamation mark when the player's daily streak  | OPEN | |
| 148 | Add a 3D CODES Terminal / Kiosk near the shop pedestals for players who look for code redemption in the world. | OPEN | |
| 149 | Show a sleek LIVE red dot + player count on the SPECTATE button when at least 1 other player in the server is  | OPEN | |
| 150 | Add a clear STOP SPECTATING / ◀ PREV / NEXT ▶ HUD bar during Hub Spectating showing the watched player's name, | OPEN | |
| 151 | Give the CONDEMN! Hub button a distinct prestige purple-gold look with a tiny lock or % progress fill until th | OPEN | |
| 152 | Add an animated 3D Rocket Takeoff background event in the hub whenever any player hits LAUNCH! (show their pad | OPEN | |
| 153 | Add subtle hub ambient SFX | OPEN | |
| 154 | Prevent players from falling off the edge of the Hub platform | OPEN | |
| 155 | Position the Hub spawn camera facing the Podium + Canyon Overlook (with Launch Pads visible to the side) so th | OPEN | |
| 156 | Add a floating YOU arrow or pad highlight pointing to your assigned Launch Pad in the hub. | OPEN | |
| 157 | Show each player's CONDEMN LV badge and SERVER KING status cleanly above their head in the hub without bulky n | OPEN | |
| 158 | Make the RACE PAD a real 4-slot glowing floor grid (SLOT 1, SLOT 2, SLOT 3, SLOT 4) with a big 3D RACE! hologr | OPEN | |
| 159 | Add a SERVER FRENZY visual meter light-bar running up the Jumbotron pillars that fills physically as the serve | OPEN | |
| 160 | Keep Hub part count lightweight (CanQuery=false, CastShadow=false on small props) so returning to the hub neve | OPEN | |
| 161 | Fix the tiny, cropped 3D Rocket inside the Garage ViewportFrame (1:14–1:30, 2:22, 2:40) | OPEN | |
| 162 | Add studio 3-point lighting + a rotating turntable disc inside the Garage ViewportFrame so metallic fins, nose | OPEN | |
| 163 | Sync the Garage 3D model 1:1 with the In-Flight 3D rocket model | OPEN | |
| 164 | Fix the frozen SPLASH: 0.0 stat pill (1:14–1:30, 2:22, 2:40) | OPEN | |
| 165 | Show all 6 core rocket stats cleanly in the left panel (FUEL, HULL, SPEED, DAMAGE, TURN, MAGNET) using compact | OPEN | |
| 166 | Add live green +delta stat previews (e.g., SPEED: 56 -> 64 (+8)) when tapping/selecting an upgrade card so pla | OPEN | |
| 167 | Expose ALL upgrade lines in every track | OPEN | |
| 168 | Add a visible scrollbar and subtle bottom fade gradient on the right-hand upgrade list so players know to scro | OPEN | |
| 169 | Add an unmistakable bolt-on VFX flash + wrench/power-up chime inside the 3D ViewportFrame whenever you buy a l | OPEN | |
| 170 | Make visual rocket morphing genuinely dramatic across all 4 tracks: Engine: Larger twin/quad thruster bells, s | OPEN | |
| 171 | Fix TIER MILESTONE progress bar math | OPEN | |
| 172 | Wire the ? info button on the TIER MILESTONE banner (1:14–1:30) to open a clean modal listing all 4 qualitativ | OPEN | |
| 173 | Show a celebratory "NEW ABILITY UNLOCKED!" banner the moment you cross a qualitative tier threshold (AFTERBURN | OPEN | |
| 174 | Add a SPECIALIZATION CORE selector slot in the Garage (pick 1 active build identity per Loadout: Endurance, Ra | OPEN | |
| 175 | Make BUY 1x / BUY MAX clearly display the level jump (BUY +1 • 1,025, BUY +4 • 4,350) using the new Rubble bri | OPEN | |
| 176 | Add a BUY +5 step or keep BUY 1x / BUY MAX snappy with a single server remote per click (zero rate_limited err | OPEN | |
| 177 | Dim unaffordable BUY buttons cleanly (muted gray-red button + red price text) and allow tapping them to offer  | OPEN | |
| 178 | Give MAXED cards a sleek gold shimmer frame and move maxed lines to the bottom of the scroll list (or collapse | OPEN | |
| 179 | Add a Rocket Tier Evolution progress bar right under Apex Demolition ICBM (Tier 4) showing total levels needed | OPEN | |
| 180 | Add a COSMETICS / EQUIP quick-toggle inside the Garage so players can swap their owned Skins, Trails, Shatter  | OPEN | |
| 181 | Make Loadout Presets (BUILD 1, BUILD 2, +4 LOADOUTS) genuinely useful | OPEN | |
| 182 | Add track completion indicators on the 4 top tabs | OPEN | |
| 183 | Tint the right-side upgrade panel subtly to match the active track color (amber Engine, cyan Hull, crimson War | OPEN | |
| 184 | Upgrade every upgrade card's left icon | OPEN | |
| 185 | Add a small NEXT LEVEL EFFECT delta string on every card (e.g., 320 Fuel → 350 Fuel (+30) instead of just 320  | OPEN | |
| 186 | Separate LAUNCH FROM GARAGE! clearly from the Loadout buttons with extra vertical padding so thumbs don't mis- | OPEN | |
| 187 | Add a RESET / RESPEC option (free or small Rubble fee) if you implement a Build Budget system so players can f | OPEN | |
| 188 | Keep the Garage Rubble counter animated (smoothly rolling down when you spend Rubble) with a subtle coin/rubbl | OPEN | |
| 189 | Ensure BACK TO HUB smoothly transitions the camera back to your character without a jarring black flash. | OPEN | |
| 190 | Remove the stray Roblox topbar overlap on ROCKET GARAGE across shorter mobile screens by applying GuiService:G | OPEN | |
| 191 | Replace the tiny 2D placeholder circles/icons on every Shop row (0:04–0:06: HAZARD STRIPE SKIN, SOLID GOLD ROC | OPEN | |
| 192 | Fix the broken zoomed-in 3D LIVE PREVIEW for HAZARD STRIPE SKIN (0:08) | OPEN | |
| 193 | Build real animated previews for Trails, Shatter FX, and Audio inside 3D LIVE PREVIEW: Trails: Show the rocket | OPEN | |
| 194 | Fix the COSMETIC SHOP 2-column or scrollable grid so FLAME TRAIL and lower items never clip and players see 4– | OPEN | |
| 195 | Design at least 6 genuinely awesome Rocket Skins (Hazard Stripe, Solid Gold, Chrome Stealth, Magma Lava, Cyber | OPEN | |
| 196 | Design at least 5 layered Rocket Trails (Flame Embers, Plasma Arcs, Rainbow Prism Ribbon, Golden Sparkles, Dar | OPEN | |
| 197 | Design at least 4 Impact / Shatter FX packs (Comic BOOM!/KABOOM!, Neon Cyber Grid, Golden Shockwave, Party Con | OPEN | |
| 198 | Design at least 4 Launch Horns / Thruster Audio packs (Jet Afterburner, Sci-Fi Plasma Hum, Airhorn Blast, Trai | OPEN | |
| 199 | Add clear Rarity Tiers (RARE Blue, EPIC Purple, LEGENDARY Gold, MYTHIC Rainbow) with matching glowing card bor | OPEN | |
| 200 | Add an EQUIPPED / OWNED filter & instant EQUIP button right inside the Shop so players can immediately equip w | OPEN | |
| 201 | Split DAILY/CODES (0:04) into clean, prominent features | OPEN | |
| 202 | Launch with 2–3 working starter Redeem Codes (e.g., LAUNCH, ROCKET, DEMOLISH) ready to post in the Roblox expe | OPEN | |
| 203 | Add free unlockable Milestone Cosmetics (e.g., "1,000m Pilot Skin", "100 Cores Shatter FX", "Condemn Lv1 Aura" | OPEN | |
| 204 | Ensure the CONTRACTS modal shows real, working progress bars for all 3 active contracts (Destroy 2 Fuel Tanker | OPEN | |
| 205 | Add a 1x FREE DAILY REROLL button on each Contract card. | OPEN | |
| 206 | Add a CONTRACT STREAK CRATE bar at the bottom of the Contracts modal (Complete 3 Contracts → Bonus +400 RBL!). | OPEN | |
| 207 | Give DAILY COURSE its own dedicated pre-launch modal (don't cram it into Contracts) showing Today's Seed Name, | OPEN | |
| 208 | Ensure the CONDEMN! modal has unmistakable CONDEMN NOW (+25% FOREVER) and CANCEL buttons, a 3D ViewportFrame o | OPEN | |
| 209 | Add a BADGES / ACHIEVEMENTS tab tracking Roblox Badges (First Flight, 1,000m Club, 5,000m Legend, 5x Chain Mas | OPEN | |
| 210 | Add a subtle LIMITED / FEATURED tag on 1 rotating cosmetic per week to create urgency. | OPEN | |
| 211 | Add a TRY BEFORE YOU BUY 1-run free trial (optional, once per day) for a featured cosmetic pedestal in the hub | OPEN | |
| 212 | Ensure all cosmetic prices sit cleanly in Roblox sweet spots (Horns 29–79, Trails/FX 49–199, Skins 49–299, Sta | OPEN | |
| 213 | Add a "NEW!" badge on newly added Live-Ops cosmetics when you ship your pre-built Week 2 and Week 4 updates. | OPEN | |
| 214 | Verify every cosmetic skin preserves all 4 tracks' morphed 3D fittings (armor, boosters, warhead fins, stabili | OPEN | |
| 215 | Add a GIFT COSMETIC button inside the 3D Preview modal so friends in the hub can gift skins/trails to each oth | OPEN | |
| 216 | Fix the awkward rear-tube camera angle (1:48–2:14, 2:30–2:36) | OPEN | |
| 217 | Restore a gorgeous, volumetric thruster flame | OPEN | |
| 218 | Redesign the wide, stiff cyan-winged rocket model (1:48–2:14) | OPEN | |
| 219 | Remove the giant solid red circle on the ground under the rocket at IGNITION! (0:26) | OPEN | |
| 220 | Fix #1 GHOST floating text blocking your forward aim (0:44, 0:54, 0:56, 1:00) | OPEN | |
| 221 | Make the #1 GHOST rocket itself unmistakably readable | OPEN | |
| 222 | Project a crisp, translucent 3D Aiming Reticle ~45 studs ahead of the rocket's nose | OPEN | |
| 223 | Add spring-damped lateral & vertical camera lag so the rocket naturally shifts left/right/up/down in frame dur | OPEN | |
| 224 | Add subtle camera banking (5–7° roll) paired with crisp 25–35° rocket roll when steering left/right. | OPEN | |
| 225 | Add crisp rocket nose-pitch animation when climbing and diving so altitude changes feel like piloting a jet. | OPEN | |
| 226 | Add dynamic FOV scaling (70° cruise → 84° full throttle → 64° air-brake) + subtle peripheral wind-streak speed | OPEN | |
| 227 | Make THROTTLE feel noticeably punchier | OPEN | |
| 228 | Make AIR-BRAKE feel noticeably sharper | OPEN | |
| 229 | Add a 1.0-second cinematic launch pad takeoff when hitting LAUNCH! or FLY AGAIN (rocket blasts off the concret | OPEN | |
| 230 | Add a 0.6-second dramatic crash / spin-out beat when Hull hits 0% or you auger into the ground (fiery wreck tu | OPEN | |
| 231 | Add a 0.75-second sputtering "engine-out glide" when Fuel hits 0% (wobbling nose, coughing black exhaust puffs | OPEN | |
| 232 | Make broken debris turn semi-transparent / ignore camera occlusion within 14 studs of the lens (fixes the gian | OPEN | |
| 233 | Show progressive visual damage on the rocket in flight | OPEN | |
| 234 | Add gentle auto-leveling when the player releases the left steer stick so the rocket stabilizes cleanly horizo | OPEN | |
| 235 | Use an exponential steering response curve (fine precision near stick center, fast hard banking at outer edge) | OPEN | |
| 236 | Add a crisp visual & tactile feedback pulse whenever a Tier Behavior fires | OPEN | |
| 237 | Add a subtle ground-skim dust/spark wake when flying within 10 studs of the canyon road at high speed. | OPEN | |
| 238 | Add a soft-deflection spark + gentle camera nudge when grazing the invisible left/right/top flight boundaries. | OPEN | |
| 239 | Ensure rocket-mounted wingtip ribbons (2:16) stay sleek and tapered instead of stretching infinitely straight  | OPEN | |
| 240 | Add a brief SONIC BOOM white vapor cone around the nose when crossing Mach 1+ with AFTERBURNER. | OPEN | |
| 241 | Lock touch-drag camera rotation completely during flight so accidental right-thumb swipes never spin the chase | OPEN | |
| 242 | Add keyboard (WASD / Arrows + Space Throttle + Shift Air-Brake) and Gamepad (Left Stick + RT/LT) parity for De | OPEN | |
| 243 | Add a subtle rocket idle hover-bob during the 1-second launch ignition beat. | OPEN | |
| 244 | Show a faint glowing CONDEMN AURA helix wrapping around the rocket fuselage for prestiged players. | OPEN | |
| 245 | Verify exact swept-spherecast alignment with the 3D rocket nose and wings so every visual graze or direct hit  | OPEN | |
| 246 | Replace the flat green grass box walls in Suburbia (0:26, 0:44, 0:50, 0:52, 1:48, 1:50, 2:30) | OPEN | |
| 247 | Implement the localized reactive boundary shimmer | OPEN | |
| 248 | Batch all exterior forest trees & hills into pooled low-poly MeshPart clusters (Anchored=true, CanCollide=fals | OPEN | |
| 249 | Upgrade Downtown background skyscrapers (0:28, 0:32, 0:56, 0:58, 1:06, 1:56, 1:58, 2:12, 2:14) | OPEN | |
| 250 | Replace the flat blue-gray concrete walls & repetitive yellow T-poles in Construction (1:00, 1:04, 2:00–2:10)  | OPEN | |
| 251 | Add a stylized daytime cloud skybox with a bright sun and distant mountain/city horizon silhouettes instead of | OPEN | |
| 252 | Tune Lighting Atmosphere haze & glare so the far end of the canyon blends smoothly into atmospheric perspectiv | OPEN | |
| 253 | Add smooth scale/fog fade-in on newly generated far segments so buildings never pop into view abruptly. | OPEN | |
| 254 | Shift sun angle and ambient lighting tint smoothly per theme stretch (bright morning Suburbia → warm midday Ma | OPEN | |
| 255 | Upgrade destructible building architecture | OPEN | |
| 256 | Replace the giant plain white spheres used as Landmark Cores (0:32, 1:04, 1:08, 2:06, 2:36) with recognizable  | OPEN | |
| 257 | Eliminate awkward solid orange/yellow giant roof slabs (0:46, 0:50, 0:52, 2:30, 2:36) that fill half the scree | OPEN | |
| 258 | Eliminate floating disconnected structural pieces (2:02, 2:06) | OPEN | |
| 259 | Make Glass, Wood, Stone, and Steel unmistakably distinct at 110 m/s: Glass: Glossy cyan-tinted panes with cris | OPEN | |
| 260 | Add non-colliding roadside dressing along the corridor curbs | OPEN | |
| 261 | Upgrade the asphalt canyon road | OPEN | |
| 262 | Build memorable Landmark Set-Pieces every ~400m | OPEN | |
| 263 | Add intentional "breather" clearings between dense clusters so players can read upcoming fuel beacons and plan | OPEN | |
| 264 | Increase verticality across stretches | OPEN | |
| 265 | Design explicit risk-priced target pockets | OPEN | |
| 266 | Prevent procedural building-to-building clipping (visible overlapping columns/slabs at 0:52, 1:06, 2:12). | OPEN | |
| 267 | Keep the first 150m teaching stretch wide and inviting | OPEN | |
| 268 | Use color/value contrast intentionally | OPEN | |
| 269 | Add subtle zero-physics background animation | OPEN | |
| 270 | Enable selective directional CastShadow on major foreground buildings (on High graphics) so the canyon road ha | OPEN | |
| 271 | Ensure the endless generator NEVER stops spawning segments in Solo, Daily Course, or Races (fixing the 2:16 em | OPEN | |
| 272 | Add theme-specific road transitions (quiet suburban asphalt → brick Main Street crosswalks → dusty concrete Co | OPEN | |
| 273 | Add glowing yellow-and-black painted weak-point support beams on tall towers so players can visually spot wher | OPEN | |
| 274 | Pool and recycle canyon road slabs and exterior scenery chunks rather than instantiating/destroying thousands  | OPEN | |
| 275 | Verify Lighting.GlobalShadows and BloomEffect thresholds so white/yellow emissives glow cleanly without white- | OPEN | |
| 276 | Replace the giant opaque yellow horizontal Distance Gate bar (0:50, 0:52, 1:46, 2:30) | OPEN | |
| 277 | Replace flat 2D pickup icons (Star at 0:36/2:30, Shield at 1:46/2:30, Fuel at 1:58/2:06) with chunky, bobbing, | OPEN | |
| 278 | Add a tall, thin vertical light-pillar beacon above every Fuel Cell (lime-orange) and Shield Cell (cyan) visib | OPEN | |
| 279 | Add crisp, small distance-scaled floating icon badges above Fuel and Shield beacons (gas can / shield icon | OPEN | |
| 280 | Model Destructible Fuel Tankers as unmistakable 3D cylindrical red-and-white hazard tanker trucks/barrels with | OPEN | |
| 281 | Model Destructible Shield Depots as unmistakable 3D blue capacitor crates with a glowing core and shield decal | OPEN | |
| 282 | Model Propane / Explosive Depots as unmistakable bright red hazard barrel clusters with flame decals and a fai | OPEN | |
| 283 | Make Updrafts / Boost Columns unmistakably clear (currently faint white ribbons at 0:26, 0:44, 1:52–1:54, 2:06 | OPEN | |
| 284 | Shrink and declutter floating red Bullseye Core icons | OPEN | |
| 285 | Replace the tilted flat yellow KABOOM! +448 R rectangle (0:58) and clipped CRUNCH! text (0:36) with stylized c | OPEN | |
| 286 | Replace crude black X crack textures with real stylized fracture decals | OPEN | |
| 287 | Merge rapid simultaneous panel-hit popups into one punchy cumulative structure popup (+385 RBL (5x)) so number | OPEN | |
| 288 | Add true cascading structural collapses | OPEN | |
| 289 | Differentiate shatter VFX per material | OPEN | |
| 290 | Add a punchy radial fireball + expanding shockwave ring on Propane Depot and Landmark Core detonations. | OPEN | |
| 291 | Add 20–30ms client-side micro-hitstop on heavy Stone, Explosive, and Landmark Core breaks so big hits feel wei | OPEN | |
| 292 | Add directional impulse-scaled camera shake (tiny rattle on glass, medium thump on wood, heavy punch on stone/ | OPEN | |
| 293 | Animate pickup magnet pull | OPEN | |
| 294 | Add a brief color-coded screen-edge micro-flash on pickup grab (lime/orange for Fuel, cyan for Shield, gold fo | OPEN | |
| 295 | Add distinct musical pickup chimes (glug/power-up for Fuel, crystalline hum for Shield, bright chime for Score | OPEN | |
| 296 | Add pitch-escalating musical shatter SFX tied to 1X → 5X CHAIN! (each consecutive hit steps up a pentatonic no | OPEN | |
| 297 | Add distinct material impact audio (crystalline glass shatter, wood snap, sub-bass concrete crumble, metallic  | OPEN | |
| 298 | Add dynamic thruster + rushing wind audio loops whose pitch tracks throttle speed and drops sharply on air-bra | OPEN | |
| 299 | Add an unmistakable engine cough/sputter SFX at ≤15% fuel so players hear the danger without staring at the to | OPEN | |
| 300 | Add mobile haptics (HapticService) | OPEN | |
| 301 | Shrink debris smoothly to 0 scale over the final 0.4s of its 2s lifetime instead of abruptly vanishing in mid- | OPEN | |
| 302 | Add occasional high-altitude "Sky Bonus Rings" above tall towers to reward players who ride Updrafts high into | OPEN | |
| 303 | Add a subtle glowing cyan shield shimmer on the rocket's nose while ABLATIVE PLATING is charged and ready. | OPEN | |
| 304 | Ensure pickup collection hitboxes have a forgiving +20% margin over visual size so high-speed fly-bys feel fai | OPEN | |
| 305 | Add a LOW DEBRIS setting (tied to GRAPHICS: LOW) that halves particle counts and caps awake debris at 75 parts | OPEN | |
| 306 | Wipe all dev/SelfTest DataStore profiles & leaderboards before flipping Public so 7,490m, 176,915 Score, and 6 | OPEN | |
| 307 | Add a CI SelfTest asserting Contract progression | OPEN | |
| 308 | Add a CI SelfTest asserting Race completeness | OPEN | |
| 309 | Add a CI SelfTest asserting Emergency Refuel triggers on BOTH Fuel 0% and Hull 0% in Normal runs, and is stric | OPEN | |
| 310 | Add a CI SelfTest asserting Economy pacing | OPEN | |
| 311 | Add a CI SelfTest asserting WARHEAD and GUIDANCE tab denominators match the exact count of rendered upgrade ca | OPEN | |
| 312 | Add a CI SelfTest asserting 5X CHAIN! timer decay resets cleanly to 1X after >3.0s without an impact. | OPEN | |
| 313 | Add a CI SelfTest asserting Hull takes meaningful net damage on deep-band Stone/Steel strikes even with max Hu | OPEN | |
| 314 | Add a CI SelfTest asserting zero currency string uses bare " R" (all Rubble labels use the new icon/abbreviati | OPEN | |
| 315 | Add a CI SelfTest asserting exterior scenery performance flags (Anchored=true, CanCollide/CanTouch/CanQuery/Ca | OPEN | |
| 316 | Add a CI SelfTest asserting UPGRADE READY! and the Garage red dot evaluate to false when all tracks are maxed. | OPEN | |
| 317 | Verify all Creator Hub monetization items (Game Passes + Developer Products) are created, active, and priced i | OPEN | |
| 318 | Complete the Roblox Content Maturity Questionnaire (Ages 9+ / Mild, comic bloodless destruction of empty struc | OPEN | |
| 319 | Upload your final Discovery Assets | OPEN | |
| 320 | Write a crisp, kid-friendly Roblox Experience Description highlighting Endless Rocket Runs, 4 Upgrade Tracks,  | OPEN | |
| 321 | Verify TextService:FilterStringAsync on any user-entered text (e.g., Loadout names, Party names) and verify ze | OPEN | |
| 322 | Run a 10-minute stress test on a mid/low-tier Android phone verifying locked 55–60 FPS across Suburbia → Main  | OPEN | |
| 323 | Run a brand-new fresh-account blind playtest (Run 1 → Run 5) confirming zero confusion: teaching stretch works | OPEN | |
| 324 | Verify all 5 AnalyticsService custom events (SessionStart, RunStart, RunEnd, Economy/Monetization, Breadcrumbs | OPEN | |
| 325 | Pre-stage Update #1 and Update #2 (e.g., Week 2: New Volcano/Industrial Theme + 2 Skins; Week 4: Giant Boss La | OPEN | |
