# Demolition Day — FP4 Context Pack (supervisor-generated 2026-12-09)

## Repo file map (src + tests)
```
src/client/ui/HubSurface.lua
src/client/ui/RunEndSurface.lua
src/client/ui/RunHudSurface.lua
src/client/ui/ShopSurface.lua
src/client/ui/UiTheme.lua
src/client/AudioController.lua
src/client/ClientBootstrap.client.lua
src/client/EffectsController.lua
src/client/FlightController.lua
src/client/HudController.lua
src/client/RocketVisuals.lua
src/server/Data/ProfileStore.lua
src/server/Data/ProfileCore.lua
src/server/Data/ProfileRoundTripSelfTest.lua
src/server/ServerBootstrap.server.lua
src/server/DemolitionSelfTest.lua
src/server/FieldBuilder.lua
src/server/GameServer.lua
src/server/HubBuilder.lua
src/shared/SelfTest.lua
src/shared/BalanceConfig.lua
src/shared/HitDetection.lua
src/shared/LaneLayout.lua
src/shared/Monetization.lua
src/shared/Telemetry.lua
src/shared/CanyonGenerator.lua
src/shared/RaceCore.lua
src/shared/DamageModel.lua
src/shared/GameCore.lua
src/shared/MetaSystem.lua
src/shared/RunCore.lua
src/shared/TrackSystem.lua
src/shared/Version.lua
src/shared/balance.luau
src/shared/CurrencyFormat.lua
tests/abuse_matrix.spec.lua
tests/balance.lua
tests/damage_model.spec.lua
tests/generator_quality.spec.lua
tests/monte_carlo.spec.lua
tests/profile_core.spec.lua
tests/tracks_meta_monetization.spec.lua
tests/run_core.spec.lua
tests/build_structure.lua
tests/v22_acceptance.spec.lua
tests/run_tests.lua
tests/smoke.spec.lua
tests/v23_regression.spec.lua
tests/v24_currency_monetization.spec.lua
```

## BRIEF.md — governing design law (full)
# Brief v2.1 — Demolition Day on Roblox (Build Contract)

**Status:** **APPROVED FOR IMPLEMENTATION — Supersedes Brief v1 and Brief v2 DRAFT.** Incorporates Michael's 2026-12-08 core loop redesign plus finalized rulings on onboarding, Destruction Chains, environmental toys, physical distance gates, hub spectating, kinesthetic juice, Demolition Contracts, visual rocket morphing, and expanded monetization.
**Date:** 2026-12-08 · **Lane:** Roblox category loop (`~/workspace/loop-framework/roblox-loop-design.md`)
**Delivery target:** Existing **Demolition Day** experience — Universe **10781248815**, root Place **93527447120514** (confirmed via Open Cloud), under **Railside Studio**; currently Private. The v1 build (v5) stays live on the place until v2.1 passes its delivery gate (§9E); v2.1 publishes over it only at that gate.
**Repo shape:** Existing game repo (`michaelhmiv/demolition-day`, spawned from `roblox-pipeline`) — v2.1 is a loop replacement reusing what v5 proved: swept hit-registration (`HitDetection`), server damage model (`DamageModel`), collision groups, persistence skeleton (`ProfileCore` / `ProfileStore`), and CI/SelfTest/ror harness.

**Flags:**

* **[RULING]** — Decided by Michael; not up for builder reinterpretation.
* **[LAW]** — Standing category/platform hard floor.
* **[PROPOSAL]** — Starting numeric target; tunable inside §10 bands after launch.

**Setup notes (verify at Stage 0, before build):**

* **Single-universe ruling (carried from v1):** Stage 2 SelfTest runs against the Demolition Day universe while Private. **Before any Public flip, test data must be segregated or wiped.** Pre-Public gates in `GAME.md` (maturity questionnaire at Ages 9+/Mild, CI secrets, §8 product creation, discovery sign-off) remain mandatory.
* CI key is Michael's user-account key (`custom.roblox-open-cloud`), IP restriction **off** (GitHub Actions runner IPs are dynamic). Reminder: keys unused for 60 days auto-expire.
* **v5 is the fallback, not the foundation.** Only verified plumbing carries over; the loop, generator, upgrade tracks, social hub, and monetization layer are new.

---

## 1. Goal

Demolition Day is an **endless rocket-demolition run** on Roblox: from Run 1, you launch and *fly* — steering a rocket down an endless procedurally generated canyon of structures, towers, environmental hazards, and high-value cores. Every impact earns Rubble and builds a **Destruction Chain**, while costing hull integrity, burning fuel continuously, and risking a run-ending ground crash. Runs are a continuous negotiation between greed and survival: throttle up to catch a fuel tanker, dive into a thermal updraft to save fuel, clip a wood frame to keep a 4x chain alive before hitting a Downtown core, or smash through a friend's holographic distance banner. Earnings feed **four deep, visually morphing upgrade tracks** (Endurance, Ram, Ricochet, Speed) and **Demolition Contracts**, backed by a social 10-player hub with live spectating and a non-pay-to-win monetization suite built around speed, style, and convenience.

## 2. Audience vibe

Mobile-first Roblox kids-and-teens audience playing socially in short-to-medium sessions, spectating each other's runs, flexing visibly evolved rockets in the hub, and competing on the daily shared course. The vibe is **gleeful, slapstick demolition at speed** — built for zero-friction "one more run" retries.

* **[PROPOSAL] Target age band: Ages 9+.** Content maturity: **Mild** (comic, bloodless destruction of empty structures; no people as targets, no injury, no horror). Never drifts without Michael (category law).
* All player-facing text filtered-chat-safe; no external links in-game (category law).
* Phone-first readability and ergonomics (§9D floors apply before desktop polish).
* **Information hierarchy:** During flight, only **three persistent HUD elements** are shown: **fuel remaining, integrity remaining, and score this run**. The active **Destruction Chain badge** appears transiently while a chain is live and fades on reset.

## 3. The core loop (one run)

You launch immediately in a **janky, sputtering Bottle Rocket / Cardboard Rocket** — **no slingshot-and-pebble opener** (the rocket-flight fantasy and four tracks start on Run 1). The canyon unrolls ahead endlessly: glass storefronts, wood frames, stone towers, landmark cores, explosive props, thermal updrafts, and randomized pickup slots.

**Steering and throttle are your continuous verbs.** Glass shatters nearly for free; stone pays big and bills your hull; impacts within a 2.5–3 second window ramp your **Destruction Chain multiplier**; deflections bank you into new ricochet lines. Holographic **distance gates** mark your Personal Best and current hub players' records directly in the canyon.

The run ends in exactly three ways: **fuel runs dry, hull hits zero, or ground contact.** Payout converts damage dealt into Rubble in the moment, updates Contracts and personal bests, and presents a **zero-friction run-end screen** with two primary actions:

1. **Fly Again** — instant relaunch into a fresh seed with zero hub walk-back.
2. **Hub / Upgrades** — returns to the social hub (shows a pulsing affordance dot whenever an upgrade or Contract reward is ready).

**First run (designed, not discovered) [RULING]:** Fresh profiles always open with a **gentle teaching stretch** — wide canyon, glass-only structures on the natural line, a fuel cell directly on the flight path, one soft wood frame showing integrity cost, and no lethal low-altitude geometry until steering and throttle are in hand. No text walls or tutorial modals. Returning profiles never receive the teaching stretch (§9B).

## 4. Michael's rulings — finalized

### 4A. Core loop, gameplay, social & monetization rulings (2026-12-08)

1. **[RULING] Rocket from Run 1.** Cut the v1 slingshot/pebble opener. Players start in a visibly scrappy Bottle/Cardboard Rocket with full flight controls and all four upgrade tracks active immediately.
2. **[RULING] Continuous flight run.** Steering, throttle, and air-brake are the continuous verbs for the whole run.
3. **[RULING] Endless procedural canyon with fixed theme rotation.** Every normal run is procedurally generated and different. Stretches cycle in a fixed rotation (**Suburbia → Main Street → Construction Site → Downtown → Landmark Set-Piece**) while material mix, density, and scarcity escalate by distance band. No district unlock walls.
4. **[RULING] Honest physics.** Impact damage dealt and taken follows mass × velocity and the material table (§6.5). Faster hits deal more damage *both ways* and burn more fuel; slower flight rewards precision on weak points and cores. No inverted or rubber-banded physics.
5. **[RULING] Three run-end conditions.** Fuel exhaustion, integrity exhaustion, or ground impact.
6. **[RULING] Destruction Chain multiplier.** Consecutive impacts within a config window (starting proposal: 2.5–3s) escalate a score/damage multiplier (1x → 2x → 3x → 5x), resetting on empty air.
7. **[RULING] Randomized pickup slots + destructible resource props.** Pickup slots sit on plausible flight lines and roll type randomly (fuel / shield / score / empty). Generator-placed **destructible resource props** (fuel tankers, shield depots) drop cells when destroyed. Both sources are charged against the same net-negative economy.
8. **[RULING] Environmental toys.** Segment archetypes include **chain-reaction explosives** (propane tanks/depots that wipe nearby structures at low hull cost) and **updrafts/thermal vents** (vertical lift columns that restore altitude without burning throttle fuel).
9. **[RULING] The anti-infinite law.** Expected fuel obtainable per unit distance (slots + destructible tankers combined) is **strictly less than** fuel burned at cruise, even on the optimal collection line and at maximum Engine build. Shield obeys the same shape. Scarcity tightens with distance. Enforced by Monte Carlo CI test (§9C).
10. **[RULING] Generator as a quality workstream.** Authored segment archetypes with enforced rhythm, variety, breathing density, and readable target hierarchy (§6.4, §9A).
11. **[RULING] Deep, divergent, visually morphing upgrades.** Four tracks (Engine, Hull, Warhead, Guidance) with ~17 lines, qualitative tier behaviors, real upgradeable ricochet, **visible rocket morphing** as tracks level up, and saveable **Build Loadouts**.
12. **[RULING] Mid-session retention & social hooks.** Three active **Demolition Contracts** at all times; physical **holographic distance gates** in the canyon (PB, friends, hub leaders, Course of the Day top markers); **1-tap Hub Spectating** + **Server Callout banners**; zero-friction **Fly Again** relaunch.
13. **[RULING] First-class kinesthetic juice.** Client-side micro-hitstop, dynamic FOV/speed lines, impulse-scaled screen shake, pitch-escalating shatter audio, and 15% fuel engine sputter are gated deliverables (§9D).
14. **[RULING] Payout formula.** `Rubble = (damage dealt × config conversion rate) + banked score pickups + (distance × minor config stream)`, with core/precision and Destruction Chain multipliers applied inside damage dealt. No intra-run diminishing returns.
15. **[RULING] Course of the Day.** One daily shared seed flown with a **maxed loaner build**; global day-keyed leaderboard; unlimited attempts; Rubble reward for beating the daily threshold + cosmetic flair for top 10.
16. **[RULING] Expanded non-P2W monetization.** Robux sells **speed, style, and convenience — never track levels, tiers, or permanent power**. Includes **2x This Run**, **Server-Wide 2x Rubble Frenzy**, **One-Time Starter Pack**, **Impact/Shatter FX & Audio FX** on rotating physical hub pedestals, **Extra Build Loadout Slots**, **Dynamically Scaled Rubble Packs**, and a **strictly guarded 1x/run Emergency Refuel Continue** (§6.6, §8).

### 4B. Carried rulings from v1 (unchanged)

17. **[RULING — carried] CONDEMN prestige.** Permanent **+25% Rubble earnings per level** + cosmetic aura; resets four tracks and Rubble while preserving identity, cosmetics, Contracts progress, loadouts, and records.
18. **[RULING — carried] No pets.** Collection sinks are cosmetics only.
19. **[RULING — carried] Server shape: 10 players** in a shared hub with **per-player instanced courses**; free private servers.
20. **[RULING — carried] Pure projectiles.** No character rides the rocket; no avatar is placed on the course.

## 5. Standing laws [LAW]

* **L1. Server authority.** Scoring, payouts, Rubble, Contracts, upgrades, unlocks, and purchases are decided on the server. Clients send intent and IDs only.
* **L2. Consequence visible in the moment.** Every meaningful event surfaces immediately where it happens (Rubble popups, chain increments, crack states, fuel/shield deltas, Contract completions, gate shatters).
* **L3. No ads on the play screen, ever.**
* **L4. Intel-free by genre.** No win-chance or outcome predictions. Crack states and visible pickups show current state, not hidden-information tricks.
* **L5. Young-audience floors.** Filtered text, no external links, Ages 9+/Mild fixed.
* **L6. Robux integrity.** Only items and price bands in §8 exist; nothing sold grants track levels, tiers, or permanent destruction power.
* **L7. Test place / live place discipline.** Every publish names its place; live place updates only after §9E. Single-universe SelfTest rule applies while Private.

## 6. Systems

### 6.1 The run cycle

* **Target run length:** **45–120 seconds** at median builds [PROPOSAL, proven by §9C], supporting 10–13 minute sessions (5–8 runs + hub shopping/spectating).
* **Pacing floor:** First track upgrade affordable **after Run 1**; first qualitative tier behavior inside Session 1; first Demolition Contract completable within Runs 1–2.
* **Run-end flow:** Instant **Fly Again** button (relaunch directly into a fresh seed) alongside **Hub / Upgrades** (pulsing dot when any upgrade or Contract claim is affordable) and conditional **2x This Run** impulse offer (§8).

### 6.2 Controls — steering, throttle, air-brake

* **Flight steering:** Continuous heading control (touch drag / virtual stick on phone; mouse/keys on desktop; input parity enforced).
* **Throttle:** Raising throttle increases speed and fuel burn together; easing off enables precision core strikes and tight slaloms.
* **Air-brake:** Bleeds speed for precision alignment at a config fuel cost; available from Run 1 and enhanced via Guidance.
* Client sends throttled steering/throttle intent; server owns authoritative rocket position integration, meters, and scoring (§7.1–7.2).

### 6.3 The course — endless canyon, themes, and distance gates

* **Bounded canyon:** Lethal ground plane below (with config grace for rooftop structure impacts already resolved by the damage model); soft-deflecting canyon walls/ceiling. Segments generate ahead and despawn behind.
* **Fixed theme rotation + distance escalation:** Stretches cycle **Suburbia → Main Street → Construction Site → Downtown → Landmark Set-Piece**. Within every rotation, distance bands escalate material mix (glass → wood → stone → steel), structural density, core value, and pickup scarcity.
* **Physical distance gates:** Lightweight, non-colliding holographic banners spanning the canyon at:
1. The player's own **Personal Best** distance.
2. **Friends / Hub Leaders** currently in the server (e.g., *"PLAYERX'S BEST — 1,420m"*).
3. On **Course of the Day**, the **#10 and #1 daily distance markers**.
Flying through a gate shatters it client-side with a chime and transient toast.



### 6.4 The generator — quality workstream

* **(a) Authored segment archetypes:** Parameterized structural templates (street row, tower cluster, scaffold field, tanker row, landmark set-piece, breather gap, pickup slalom) sequenced by a stretch planner enforcing no archetype repeats within a window, spaced set-pieces, and breathing density.
* **(b) Environmental toys:** Archetypes incorporate **chain-reaction explosives** (propane tanks/depots that detonate at low hull cost to collapse adjacent panels) and **updrafts/thermal vents** (visible rising air columns granting vertical lift without throttle fuel burn, enabling recovery from low-altitude risk lines).
* **(c) Pickup slots + destructible resource props:** Plausible flight lines (natural, detour, risk-priced) hold pickup slots rolling **fuel / shield / score / empty** from distance-weighted tables. Additionally, generator-placed **fuel tankers** and **shield depots** drop cells when destroyed. Placement is sensible; slot rolls are never guaranteed.
* **(d) Net-negative resource economy (anti-infinite mechanized):** Combined expected fuel yield from slots **and** destructible tankers per unit distance is strictly less than cruise fuel burn on the optimal line at every distance band and at max Engine build. Shield obeys the same shape. Scarcity tightens with distance (§9C).
* **(e) Weak points & cores:** Load-bearing supports collapse upper assemblies; high-value **cores** (water tanks, vaults, statue heads, depot hearts) anchor each stretch's precision target.
* Deterministic per seed (Course of the Day = shared daily seed; normal runs = per-run seed). Server generates authoritative segment data first.

### 6.5 Damage model & Destruction Chain

* **Honest physics:** Damage = collision impulse above per-material threshold, using server-known mass class and velocity. Resting/grazing contact does nothing.
* **Material table:** Glass (near-free break/cost), Wood (medium both ways), Stone (high payout, heavy hull cost), Steel (deep-course build check).
* **Integrity cost:** Priced by impulse and struck material, reduced by Hull track stats (armor changes player cost, never impact physics).
* **Crack states:** Visible cracks at **66% and 33% health**.
* **Weak points & cores:** Apply config precision multiplier.
* **Destruction Chain (Combo Multiplier):** Striking structures within a config window (starting proposal: **2.5–3.0s**) increments a chain multiplier (**1x → 2x → 3x → 5x**) applied to damage dealt/score; flying empty air past the window resets the chain to 1x. Server-validated on the authoritative impact stream.
* **Swept hit-registration:** Carried from v5 (no tunneling); non-breaking impacts deflect cleanly (base ricochet).

### 6.6 Meters, pickups & guarded Emergency Refuel

* **Fuel:** Engine-scaled capacity; continuous burn scaling with throttle; unmistakable client-side engine sputter/cough at 15% remaining.
* **Integrity:** Hull-scaled max; lost per impact; zero ends the run.
* **Pickups:** Fuel cells (Engine cell potency), shield cells (Hull shield potency), score/bonus pickups. Guidance magnet radius widens catch zone without moving slots.
* **Emergency Refuel / Continue (guarded):** On fuel or hull run-end during a normal run, players may optionally purchase a **1x per run Emergency Refuel** (restores config fuel + 50% hull, 25 R$) to keep farming Rubble.
* **Hard guardrails [LAW-enforced in §7 & §9B]:** Maximum **1 continue per run**; **strictly disabled on Course of the Day**; a continued run is flagged non-qualifying and **cannot set Personal Best or Distance/Score Leaderboard records** (it pays Rubble and advances Contracts only).



### 6.7 Upgrade depth, visual rocket morphing & build loadouts

Run 1 starts on a scrappy **Bottle / Cardboard Rocket**; tier visuals evolve automatically as total track investment grows, and **each track visibly bolts fittings onto the rocket** in the hub and in flight:

* **ENGINE (endurance/speed spine):** Tank capacity, fuel efficiency (asymptotes strictly below break-even), throttle power, cell potency. *Visual morph:* larger multi-nozzle thrusters and fuel tanks.
* **HULL (survival spine):** Max integrity, flat armor, stone/steel plating, shield-cell potency, top-tier slow regen (capped below §6.4d). *Visual morph:* riveted armored nose cone and fuselage plating.
* **WARHEAD (damage spine):** Mass class, splash radius, weak-point multiplier, **ricochet line** (bounce count, energy retention, ricochet damage %), glass/wood penetration. *Visual morph:* heavy warhead tip and glowing payload fins.
* **GUIDANCE (control spine):** Turn rate, throttle response, pickup magnet radius, air-brake strength. *Visual morph:* sleek aerodynamic stabilizers and vectoring vanes.

**Qualitative tier behaviors:** Track milestones unlock active behaviors — e.g., Warhead **Shockwave** (first impact emits collapsing pulse) & **Ignition** (high-speed wood strikes ignite for visible DoT), Hull **Ablative** (first stone impact each run costs zero hull), Guidance **Vectored** (post-deflection heading assist making ricochet lines flyable).

**Divergent builds & Loadouts:** Cost curves prevent maxing all four tracks on a single early income curve, creating distinct **Endurance, Ram, Ricochet, and Speed** builds (§9C asserts no build dominates all distance bands). Players receive **2 free Build Loadout presets** at the launcher to swap track allocations/fittings or saved build setups cleanly, with **Extra Loadout Slots** available as a convenience pass (§8).

### 6.8 Physics architecture [LAW-grade floors]

* Client simulates local unanchored collapse; server never trusts client physics for currency (§7.2).
* Segments spawn anchored/asleep and wake on impact via **progressive unanchoring** (few parts per heartbeat).
* **Awake part budget:** Starting proposal **150 simultaneously-awake unanchored parts** per player window; debris carries strict lifetimes; passed segments despawn whole.

### 6.9 The hub, spectating & instanced courses

* **Shared 10-player hub:** Rockets displayed on pads showing live track morphing, skins, trails, and CONDEMN aura; 4-track upgrade station; leaderboards; Course of the Day board; Contract board; code redemption; **Rotating Cosmetic Pedestals** (3–4 featured skins/trails/Shatter FX/audio FX on Daily/Weekly rotation).
* **1-tap Hub Spectating:** Players in the hub can tap **Spectate** next to any active flyer on the hub board/overlook to lock their camera onto that player's live instanced rocket run and hop between flyers.
* **Server Callouts:** Hub-wide toast/banner for major moments (*"PlayerX shattered a Downtown Core for 45k!"*, new server distance records, or **2x Rubble Frenzy** activations with hub fireworks).
* **Instanced courses:** Launching places the player in a physically isolated corridor so no one steals pickups or causes cross-player physics lag. Private servers are free.

### 6.10 Meta — Demolition Contracts, CONDEMN, Course of the Day, live-ops

* **Demolition Contracts:** Every player always has **3 active short-term micro-objectives** (e.g., *"Shatter 40 Glass panels," "Hit a 4x Chain," "Detonate 3 Fuel Tankers in one run," "Fly through an Updraft"*). Completing a Contract pays a Rubble burst in the moment and rolls a fresh Contract.
* **CONDEMN prestige:** Unlocks when lifetime damage dealt crosses the config threshold; resets the four tracks and Rubble for a permanent **+25% Rubble multiplier per level** + cosmetic aura. Preserves cosmetics, loadouts, Contracts, personal bests, and Course of the Day history.
* **Course of the Day:** Shared daily seed, **maxed loaner build**, unlimited attempts, global day-keyed leaderboard, #10/#1 holographic distance gates in the canyon, Emergency Refuel disabled. Rewards Rubble for beating the daily score threshold + cosmetic flair for top 10.
* **Redeem codes & Live-ops cadence:** Small named updates every 1–2 weeks (new segment archetypes, environmental toys, track extensions, seasonal cosmetics), **first two pre-built before launch**.

### 6.11 Economy

* **Single currency:** **Rubble**.
* **Locked payout formula:** `Rubble = (damage dealt × config conversion rate) + banked score pickups + (distance × minor config stream)`. Precision/core multipliers and Destruction Chain multipliers apply inside `damage dealt`.
* All constants live in one server-read `balance.luau` config table. Server owns all balances; `trySpend` is atomic with zero yields between check and spend; sanitizers block NaN/infinity.

### 6.12 Persistence

* Built on `ProfileCore` + `ProfileStore` (session-lease locking, `UpdateAsync` only, `BindToClose` flush, periodic autosave), with tested **v5 → v2.1 migration**.
* **Profile schema:** Rubble; four track levels & unlocked tier behaviors; saved Build Loadouts; active Demolition Contracts & progress; owned cosmetics (skins, trails, Shatter FX, audio FX) & equipped set; Starter Pack claimed flag; CONDEMN level & multiplier; personal bests (score, distance, single-structure payout); Course of the Day records; lifetime stats.
* Week-keyed and day-keyed `OrderedDataStore` boards for structural resets.

### 6.13 Observability instrumentation [LAW]

AnalyticsService custom events defined in one shared module:

1. **Session start** (CONDEMN level, four-track summary, active Contracts).
2. **Run start** (seed, build summary, loadout index, normal vs Course of the Day + loaner flag).
3. **Run end + reason** (`fuel` / `integrity` / `ground`, distance, max chain, damage dealt, Rubble paid, pickups & tanker drops collected, Emergency Refuel used flag, CotD flag).
4. **Economy & meta events** (track spends, tier-behavior unlocks, Contract completions, CONDEMN, Spectate uses, and every §8 Robux product/pass conversion including 2x This Run and Server Frenzy).
5. **Error-adjacent breadcrumbs** before profile load/save, segment generation, and receipt processing.

## 7. Hard floors

1. **Server authority [LAW].** Server owns scoring, chain state, Contracts, payouts, upgrades, and purchases. Validators are pure functions testable by SelfTest.
2. **Physics never mints currency [LAW].** Server validates impacts, chains, explosive prop triggers, and pickups against its own generated segment model.
3. **Physics budget [PROPOSAL 150, LAW discipline].** Simultaneously-awake unanchored parts per course window never exceed config budget; progressive unanchoring, debris lifetimes, and segment despawning enforced.
4. **Honest-physics integrity [RULING].** Only the §6.5 impulse table governs damage; no secret rescaling or rubber-banding.
5. **The anti-infinite law [RULING].** Expected fuel per unit distance from **slots + destructible tankers combined** is strictly less than cruise burn on the optimal line at every band and max Engine build. Shield obeys the same shape. Emergency Refuel is hard-capped at 1x/run.
6. **Consequence visible in the moment [LAW].** Popups, cracks, chain ticks, gate shatters, and meter deltas surface immediately.
7. **No ads on the play screen [LAW].**
8. **Young-audience floors [LAW].** Ages 9+/Mild, filtered text, no external links, empty structures only.
9. **Robux integrity [LAW].** Only §8 items exist. No track levels, tiers, or permanent power sold. Emergency Refuel is strictly blocked on Course of the Day and excluded from all Distance/Score leaderboards.
10. **Test place / live place discipline [LAW].**

## 8. Monetization

**Shape:** Game passes + developer products. No subscriptions. Free private servers.
**No-power / No-pets line [RULING]:** Robux sells **speed, style, and convenience** only. Cosmetics rotate on **physical pedestals in the hub** (3–4 featured items) alongside the shop UI.

| Item | Type | Price (Robux) | Details & Guardrails |
| --- | --- | --- | --- |
| **2x Rubble Pass** | Game pass | 249 *(Launch Week: 149)* | Permanent 2x Rubble on run payouts and pickups. |
| **VIP Pass** | Game pass | 149 | Hub flair, daily Rubble bonus, VIP rocket pad; zero gameplay power. |
| **Extra Build Loadout Slots** | Game pass | 119 | Adds extra 1-tap build preset slots at the launcher (2 free presets included). |
| **One-Time Starter Pack** | Dev product (1x/account) | 59 | Offered after Run 3–4: exclusive "Hazard Stripe" skin + Flame trail + 30 min 2x Rubble + starter Rubble boost. |
| **2x This Run** | Dev product (impulse) | 25 | Shown on run-end screen only on standout runs (new PB or greater than 1.5x recent average payout); doubles that run's Rubble payout once. |
| **Server-Wide 2x Rubble Frenzy** | Dev product (social) | 129 | Activates 2x Rubble for all 10 players in the server for 15 minutes + hub fireworks + server banner. |
| **Emergency Refuel (Continue)** | Dev product (guarded) | 25 | Max **1x/run** on normal runs only; restores config fuel + 50% hull. **Disabled on Course of the Day; run cannot set PB or Leaderboard records.** |
| **Rocket Skins** | Dev products / passes | 49–299 | Cosmetic reskins (gold, chrome, lava-look, etc.) preserving track morph silhouettes; zero stat change. |
| **Rocket Trails** | Dev products / passes | 49–199 | Visual flight trails (plasma, rainbow, smoke, embers). |
| **Impact / Shatter FX** | Dev products / passes | 49–199 | Neon grid shatters, comic `"BOOM!" / "CRASH!"` popups, golden shockwaves, confetti bursts. |
| **Thruster Sound / Launch Horn** | Dev products / passes | 29–79 | Custom audio packs (jet roar, sci-fi hum, airhorn on launch). |
| **Scaled Rubble Packs** | Dev products | 9–299 | **Dynamically scaled** by progression (e.g., multiples of current average run payout × CONDEMN multiplier), never flat obsolete amounts. |

*Stage 6 may tune prices within ±20% without a new ruling. Items Open Cloud cannot create are batched into one Creator Hub checklist at Stage 5.*

## 9. Acceptance checks (no check, no "done")

Evidence levels: **executed / statically checked / prepared-not-run / unverified**.

**A. CI gate (every iteration, exact commit) — statically checked:**

1. StyLua → Selene → luau-lsp → Lune unit tests → Rojo build → Open Cloud publish to named place.
2. Lune pure-logic specs cover: **damage model** (pinned impulse table, 66%/33% cracks, resting contact = 0, precision multiplier); **Destruction Chain** (window escalation 1x→5x, timeout reset); **four tracks & loadouts** (cost curves, tier behaviors, visual morph mapping); **Demolition Contracts** (progress tracking, completion payout, reroll); **run lifecycle & payout formula** (fuel/throttle curve, Hull reduction, 3 end reasons, exact §6.11 formula); **CONDEMN** (multiplier + reset completeness); **economy & dynamic Rubble pack scaling** (`balance.luau`); **profile migration** (v5 → v2.1 fixture).
3. **Generator quality specs** (≥ 10,000 segments across sampled seeds & bands): ≥ 5 distinct archetypes per 20-segment window; no near-identical repeats within 8 segments; density variance inside config band per 50-segment window; fixed theme rotation holds; rolled slot distributions + destructible resource prop rates match distance-band weights within tolerance; all slots, props, and updrafts sit on reachable legal geometry above ground.

**B. SelfTest harness on the place — executed via Open Cloud Luau Execution:**
Version-pinned Luau Execution task; CI fails unless task completes with `failed = 0`.
4. **Full run lifecycle:** Generate course → start run (Bottle Rocket on fresh profile) → simulated flight + impacts building a Destruction Chain + explosive prop trigger + pickup & fuel tanker drop → exercise all 3 run-end reasons → assert payout equals exact server formula → verify Contract progress/completion → spend on all 4 tracks and assert stat changes → instant Fly Again generates a new seed.
5. **Networking Stage 2 checklist** for every client→server remote (steering/throttle, run start, instant relaunch, pickup/impact claims, track upgrades, loadout swaps, Contract claims, CONDEMN, codes, CotD entry, spectate target requests, hub shop & receipt flows): `valid`, `wrong-type`, `nan`, `burst`, `yield-race`, `respawn-stale`, `leave-cleanup`, plus `two-players` and `targeted-delivery`.
6. **Payout & monetization integrity:** Over-claimed impacts/pickups score model amount or zero; replayed run-end or `2x This Run` receipts pay zero twice; `Starter Pack` blocks second purchase; `Server Frenzy` applies 2x cleanly to all active server profiles and expires on timer; **Emergency Refuel** enforces max 1x/run, rejects Course of the Day, and suppresses PB/leaderboard writes; Course of the Day rejects non-loaner builds.
7. **Physics-budget assertion:** Sampled course windows stay ≤ 150 simultaneously-awake unanchored parts under progressive unanchoring; debris lifetimes set; passed segments fully despawned.
8. **Teaching-stretch assertion:** Fresh profile gets teaching stretch (Bottle Rocket, glass-only, on-line fuel cell, no ground-danger geometry); returning profile does not.
9. **Persistence round-trip (real universe stores):** Claim → mutate (Rubble, 4 tracks, loadout, Contract, Shatter FX cosmetic, CONDEMN, PB, CotD) → save → reload → all mutations read back. Multi-server rate limits labelled **prepared-not-run**.

**C. Economy balance & anti-infinite simulation — executed (Lune Monte Carlo):**
10. **Anti-infinite test:** Optimal-dodge collector bot (collects optimal slots, **routes to destructible fuel tankers/shield depots**, and uses **updrafts**) simulated across starter, median, and max Engine builds: **(i)** expected fuel balance per unit distance is **strictly negative** beyond threshold distance at all bands and builds; **(ii)** shield/integrity holds the same shape on the optimal damage line; **(iii)** median run length stays bounded (≤ 3 min median build, ≤ 6 min max build) and 99th-percentile is finite. Failure breaks CI.
11. **`balance.luau` output attached at delivery gate:** Proves first upgrade after Run 1, first tier behavior in Session 1, first Contract in Runs 1–2, **four-build divergence** (Endurance, Ram, Ricochet, Speed each win at least one distance band; none dominates all), CONDEMN timing, and zero dupe/negative-balance paths.

**D. Display, kinesthetics & feel gate:**
12. **Structural UI checks:** ≥ 44px-equivalent phone tap targets; zero container clipping; 3-element persistent flight HUD (+ transient chain badge); instant **Fly Again** + pulsing **Hub / Upgrades** dot on run-end.
13. **Mockups approved before build:** Run HUD, run-end screen (with Fly Again & 2x This Run), 4-track shop with rocket morph preview, hub with rotating pedestals & spectate UI.
14. **Kinesthetic Juice checklist (verified in playtest):** 20–35ms client-side micro-hitstop on stone/core breaks; dynamic FOV & speed lines with throttle; impulse-scaled screen shake; pitch-ascending shatter audio on Destruction Chains; unmistakable 15% fuel engine sputter/cough; distance-gate shatter chime & toast.
15. **ror stills:** Named camera renders of representative segments (Suburbia, Main Street, Construction, Downtown, Landmark, teaching stretch, updraft/tanker placement, distance gates) reviewed before delivery gate (PREVIEW-grade evidence).
16. **Michael's phone playtest (visual & fun verdict):** Includes a **fresh-account first run** with zero briefing. Validates steering/throttle feel, kinesthetic juice, crack/meter readability at speed, hub spectating, and low-end mobile physics smoothness. **v2.1 does not ship on automated tests alone.**

**E. Delivery gate (Stage 4):** CI green on exact commit, SelfTest clean with evidence labels, §9C simulation attached, §8 monetization items/prices verified, §2 maturity answers set, §11 discovery assets signed off. Deliverable: playable phone link + concise changelog. Michael's verdict gates publishing over v5.

## 10. Retention targets & kill/park signal

Pulled daily from Creator Analytics for the first 14 days, weekly after (genre comps: ~9–13 min sessions; ordinary Roblox baseline: D1 ~12–15%, D7 ~2–3%).

**Targets [PROPOSAL]:**

* **Median session length:** 10–13 minutes by day 14.
* **Retention:** D1 ≥ 10%, D7 ≥ 3% by day 14.
* **Loop hook:** ≥ 50% of players completing Run 1 start Run 2 in the same session.
* **Run length:** Live median run length inside §9C.10 bounds.

**Live-ops cadence:** Small named updates every 1–2 weeks (archetype packs, toys, cosmetics, seasonal events), surfaced in title/thumbnail. **First two updates pre-built before launch.**

**Kill/park signal [PROPOSAL]:** After 14 days live **and** at least two shipped live-ops tuning cycles, if **all three** hold — D1 less than 5%, median session less than 6 minutes, and peak CCU less than 25 across the final 7 days — the outer loop parks itself and delivers a park report. Live place stays up; unparking is Michael's call.

**Autonomous tuning bands [PROPOSAL]:** Slot/tanker weights & densities (strictly inside §7 floor 5), Contract targets/payouts, Rubble rates & track prices, CONDEMN threshold, §8 prices within ±20%, and thumbnail/title variants. Regressions revert automatically.

## 11. Discovery layer

Planned and signed off **before public flip** (§9E):

* **Icon + rotating thumbnail variants** tested on CTR and D1 retention (losing variants retired and logged).
* **Starting compositions:**
1. **Rocket mid-bank off a collapsing Downtown tower**, core bursting with a comic Shatter FX popup, fuel tanker glinting ahead, and a friend's holographic distance banner shattering behind.
2. **The four-build evolved rocket lineup** on hub pads (Endurance, Ram, Ricochet, Speed) showing visible track morphing and trails.


## src/shared/balance.luau — economy/config source of truth (full)
```lua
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
	},
	pass_vip = {
		id = "pass_vip",
		name = "VIP Pass",
		kind = "gamepass",
		category = "style",
		priceRobux = 149,
		productId = 0,
		grantsPower = false,
	},
	pass_extra_loadouts = {
		id = "pass_extra_loadouts",
		name = "Extra Build Loadout Slots",
		kind = "gamepass",
		category = "convenience",
		priceRobux = 119,
		productId = 0,
		grantsPower = false,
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

	-- Dynamically Scaled Rubble Packs (BRIEF §8: R$9-R$299, never flat obsolete)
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

```

## src/shared/GameCore.lua (full)
```lua
--!strict
--[[
	GameCore — pure server-authoritative session manager & hardened remote
	validator for Demolition Day v2.1 (BRIEF §5 L1, §7.1, §9B.5, §9B.6).

	Zero Roblox service dependencies so the full Networking Stage 2 checklist
	(valid, wrong-type, nan, burst, yield-race, respawn-stale, leave-cleanup,
	two-players, targeted-delivery) runs identically in Lune specs and
	Open Cloud Luau Execution SelfTest.
]]

local balance = require("./balance")
local CanyonGenerator = require("./CanyonGenerator")
local MetaSystem = require("./MetaSystem")
local Monetization = require("./Monetization")
local RunCore = require("./RunCore")
local TrackSystem = require("./TrackSystem")

type RunState = RunCore.RunState
type RunSummary = RunCore.RunSummary

local GameCore = {}

export type PlayerSession = {
	userId: number,
	name: string,
	profile: { [string]: any },
	courseIndex: number,
	activeRun: RunState?,
	lastRunSummary: RunSummary?,
	lastRunId: number,
	runNonce: number,
	inFlightOp: boolean,
	lastActionAt: { [string]: number },
	spectatingUserId: number?,
	alive: boolean,
	notifiedContracts: { [string]: boolean },
}

export type ServerCallout = {
	kind: "core_shatter" | "server_record" | "frenzy_activated" | "server_king" | "coop_frenzy",
	message: string,
	actorUserId: number,
}

export type GhostWaypoint = {
	t: number,
	x: number,
	y: number,
	z: number,
}

export type CoreState = {
	sessions: { [number]: PlayerSession },
	courseOwners: { [number]: number }, -- courseIndex -> userId
	frenzy: Monetization.ServerFrenzyState,
	serverBestDistance: number,
	serverKingUserId: number?,
	serverKingName: string,
	coopDemolitionProgress: number,
	coopDemolitionGoal: number,
	cotdBestScoreToday: number,
	cotdGhostWaypoints: { GhostWaypoint },
	nextSeedCounter: number,
	pendingCallouts: { ServerCallout },
}

local MIN_COOLDOWNS: { [string]: number } = {
	StartRun = 0.25,
	FlyAgain = 0.25,
	FlightIntent = 0.015,
	ReportImpact = 0.015,
	CollectPickup = 0.02,
	UpgradeLine = 0.03,
	SelectLoadout = 0.1,
	SaveLoadout = 0.15,
	Condemn = 0.5,
	RedeemCode = 0.25,
	EquipCosmetic = 0.08,
	SpectateTarget = 0.2,
	SettleRun = 0.15,
}

function GameCore.create(): CoreState
	return {
		sessions = {},
		courseOwners = {},
		frenzy = Monetization.createFrenzyState(),
		serverBestDistance = 0,
		serverKingUserId = nil,
		serverKingName = "",
		coopDemolitionProgress = 0,
		coopDemolitionGoal = 50000,
		cotdBestScoreToday = 0,
		cotdGhostWaypoints = {},
		nextSeedCounter = 1000,
		pendingCallouts = {},
	}
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function checkBurst(session: PlayerSession, action: string, now: number): boolean
	local cd = MIN_COOLDOWNS[action] or 0.05
	local last = session.lastActionAt[action] or -999
	if (now - last) < cd then
		return false
	end
	session.lastActionAt[action] = now
	return true
end

local function claimFreeCourse(core: CoreState, userId: number): number
	for i = 1, balance.PHYSICS.MAX_CANYON_SLOTS do
		if core.courseOwners[i] == nil or core.courseOwners[i] == userId then
			core.courseOwners[i] = userId
			return i
		end
	end
	return 1
end

function GameCore.addPlayer(
	core: CoreState,
	userId: number,
	name: string,
	profile: { [string]: any }
): PlayerSession
	MetaSystem.ensureActiveContracts(profile, userId)
	local courseIndex = claimFreeCourse(core, userId)
	local session: PlayerSession = {
		userId = userId,
		name = name,
		profile = profile,
		courseIndex = courseIndex,
		activeRun = nil,
		lastRunSummary = nil,
		lastRunId = 0,
		runNonce = 0,
		inFlightOp = false,
		lastActionAt = {},
		spectatingUserId = nil,
		alive = true,
		notifiedContracts = {},
	}
	core.sessions[userId] = session
	local pb = (profile.BestDistance :: number?) or 0
	if pb > core.serverBestDistance then
		core.serverBestDistance = pb
	end
	return session
end

function GameCore.removePlayer(core: CoreState, userId: number)
	local session = core.sessions[userId]
	if session == nil then
		return
	end
	session.alive = false
	session.activeRun = nil
	if core.courseOwners[session.courseIndex] == userId then
		core.courseOwners[session.courseIndex] = nil
	end
	-- Clear any other players who were spectating this leaving player
	for _, other in core.sessions do
		if other.spectatingUserId == userId then
			other.spectatingUserId = nil
		end
	end
	core.sessions[userId] = nil
end

function GameCore.getHubLeaders(
	core: CoreState,
	excludeUserId: number
): { { userId: number, name: string, bestDistance: number } }
	local list: { { userId: number, name: string, bestDistance: number } } = {}
	for uid, sess in core.sessions do
		if uid ~= excludeUserId then
			local pb = (sess.profile.BestDistance :: number?) or 0
			if pb >= 100 then
				table.insert(list, {
					userId = uid,
					name = sess.name,
					bestDistance = pb,
				})
			end
		end
	end
	table.sort(list, function(a, b)
		return a.bestDistance > b.bestDistance
	end)
	return list
end

-- Starts a new normal or Course of the Day run (also backs instant Fly Again).
function GameCore.handleStartRun(
	core: CoreState,
	userId: number,
	payload: any,
	now: number,
	utcDate: string
): (boolean, string, { [string]: any }?)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if session.inFlightOp then
		return false, "yield_race", nil
	end
	if not checkBurst(session, "StartRun", now) then
		return false, "rate_limited", nil
	end

	local isCotD = payload.isCotD == true
	local isRace = payload.isRace == true
	-- Course of the Day strictly enforces maxed loaner build (BRIEF §4A.15, §9B.6)
	if isCotD and payload.useCustomBuild == true then
		return false, "cotd_requires_loaner_build", nil
	end

	session.inFlightOp = true
	session.spectatingUserId = nil
	session.runNonce += 1
	core.nextSeedCounter += 1

	local seed = if isCotD
		then CanyonGenerator.dailySeedForDate(utcDate)
		else (math.floor(now * 1000) + core.nextSeedCounter * 7919 + userId) % 2147483647
	local isFirstRun = (session.profile.HasCompletedFirstRun ~= true) and not isCotD

	local run = RunCore.createRun(
		session.runNonce,
		seed,
		session.profile.TrackLevels,
		isFirstRun,
		isCotD,
		isRace
	)
	session.activeRun = run
	session.notifiedContracts = {}
	session.inFlightOp = false

	local gates = MetaSystem.buildDistanceGates(
		session.profile,
		GameCore.getHubLeaders(core, userId),
		isCotD,
		if isCotD then 2200 else nil,
		if isCotD then 4800 else nil
	)

	local activeGhost = if isCotD and #core.cotdGhostWaypoints > 0
		then core.cotdGhostWaypoints
		else nil

	return true,
		"ok",
		{
			runId = run.runId,
			seed = run.seed,
			courseIndex = session.courseIndex,
			isFirstRun = run.isFirstRun,
			isCotD = run.isCotD,
			isRace = run.isRace,
			isLoaner = run.isLoaner,
			maxFuel = run.maxFuel,
			maxIntegrity = run.maxIntegrity,
			gates = gates,
			ghostWaypoints = activeGhost,
			trackLevels = session.profile.TrackLevels,
			equippedSkin = (session.profile.EquippedSkin :: string?) or "",
			condemnLevel = (session.profile.CondemnLevel :: number?) or 0,
			morph = TrackSystem.computeMorph(session.profile.TrackLevels),
		}
end

-- Server-authoritative flight intent step.
function GameCore.handleFlightIntent(
	core: CoreState,
	userId: number,
	payload: any,
	dt: number,
	now: number
): (boolean, string, { [string]: any }?)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not isFiniteNumber(payload.runId) or payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if
		not isFiniteNumber(payload.steerX)
		or not isFiniteNumber(payload.steerY)
		or not isFiniteNumber(payload.throttle)
	then
		return false, "nan_or_invalid_intent", nil
	end
	if not checkBurst(session, "FlightIntent", now) then
		return false, "rate_limited", nil
	end

	local run = session.activeRun
	if run == nil or run.ended then
		return false, "no_active_run", nil
	end

	RunCore.step(run, dt, {
		steerX = payload.steerX,
		steerY = payload.steerY,
		throttle = payload.throttle,
		airBrake = payload.airBrake == true,
	})

	-- Note (v2.2 Row 1): Per-core shatter banners removed to prevent HUD spam.
	-- ServerCallouts are reserved for rare milestones (Server Record, Server King, Frenzy, CONDEMN, Race Winner).

	-- Live mid-run Demolition Contract completion toasts (v2.3 Row 1/113: match exact ContractState.metric)
	local contractToasts: { { label: string, reward: number } } = {}
	if type(session.profile.ActiveContracts) == "table" then
		for _, c in session.profile.ActiveContracts do
			if
				type(c) == "table"
				and type(c.id) == "string"
				and not session.notifiedContracts[c.id]
			then
				local target = if type(c.target) == "number" then c.target else 0
				local baseProg = if type(c.progress) == "number" then c.progress else 0
				local metric = if type(c.metric) == "string"
					then c.metric
					elseif type(c.kind) == "string" then c.kind
					else ""
				local delta = 0
				if metric == "glass_broken" or metric == "shatter_glass" then
					delta = run.glassBroken
				elseif metric == "wood_broken" or metric == "smash_wood" then
					delta = run.woodBroken
				elseif metric == "stone_broken" or metric == "crack_stone" then
					delta = run.stoneBroken
				elseif metric == "cores_destroyed" or metric == "destroy_cores" then
					delta = run.coresDestroyed
				elseif metric == "explosives_detonated" or metric == "detonate_explosives" then
					delta = run.explosivesDetonated
				elseif metric == "tankers_destroyed" then
					delta = run.tankersDestroyed
				elseif metric == "updrafts_used" then
					delta = run.updraftsUsed
				elseif metric == "single_run_distance" or metric == "reach_distance" then
					delta = if run.distance >= target then target else 0
				elseif metric == "max_chain_mult" or metric == "reach_chain" then
					delta = if run.maxChainMultiplier >= target then target else 0
				elseif metric == "collect_pickups" then
					delta = run.pickupsCollected
				end
				if target > 0 and (baseProg + delta) >= target then
					session.notifiedContracts[c.id] = true
					local cTitle = if type(c.title) == "string" and c.title ~= ""
						then c.title
						elseif type(c.label) == "string" and c.label ~= "" then c.label
						else ""
					local cReward = if type(c.rewardRubble) == "number"
						then c.rewardRubble
						elseif type(c.reward) == "number" then c.reward
						else 0
					if cTitle ~= "" and cReward > 0 then
						table.insert(contractToasts, {
							label = cTitle,
							reward = cReward,
						})
					end
				end
			end
		end
	end

	local segIndex = math.max(1, math.floor(run.distance / balance.SEGMENT_LENGTH_STUDS) + 1)
	local themeId = CanyonGenerator.getThemeForSegment(segIndex)
	local fuelRatio = run.fuel / math.max(1, run.maxFuel)
	local nearestFuelAhead = if fuelRatio <= 0.35 then RunCore.findNearestFuelAhead(run) else nil

	local chainWindowRemaining = 0
	if run.chainHits > 0 then
		chainWindowRemaining =
			math.max(0, balance.DESTRUCTION_CHAIN.WINDOW_SECONDS - (run.elapsed - run.lastHitTime))
	end
	local estimatedRubble = math.floor(
		run.damageDealt * balance.PAYOUT.DAMAGE_TO_RUBBLE_RATE
			+ run.distance * balance.PAYOUT.DISTANCE_RUBBLE_PER_METER
			+ run.bankedScorePickups
			+ 0.5
	)

	-- Record lightweight (~2.5 samples/sec) CotD ghost waypoints (Row 22)
	if run.isCotD then
		local pts = (run :: any).ghostRecording :: { GhostWaypoint }?
		if pts == nil then
			pts = {}
			(run :: any).ghostRecording = pts
		end
		local list = pts :: { GhostWaypoint }
		local lastT = if #list > 0 then list[#list].t else -1
		if (run.elapsed - lastT) >= 0.4 and #list < 600 then
			table.insert(list, {
				t = math.floor(run.elapsed * 100) / 100,
				x = math.floor(run.pos[1] * 10) / 10,
				y = math.floor(run.pos[2] * 10) / 10,
				z = math.floor(run.pos[3] * 10) / 10,
			})
		end
	end

	-- Live Rival Distance Tracker & mid-run Server King steal (Rows 20 & 21)
	local nextRivalName: string? = nil
	local nextRivalAhead: number? = nil
	for uid, other in core.sessions do
		if uid ~= userId then
			local rec = if type(other.profile.BestDistance) == "number"
				then other.profile.BestDistance
				else 0
			if rec > run.distance then
				local diff = rec - run.distance
				if nextRivalAhead == nil or diff < nextRivalAhead then
					nextRivalAhead = diff
					nextRivalName = other.name
				end
			end
		end
	end

	if
		not run.nonQualifying
		and core.serverBestDistance > 0
		and run.distance > core.serverBestDistance
		and core.serverKingUserId ~= userId
	then
		local oldKing = core.serverKingName
		core.serverBestDistance = run.distance
		core.serverKingUserId = userId
		core.serverKingName = session.name
		table.insert(core.pendingCallouts, {
			kind = "server_king",
			message = if oldKing ~= ""
				then string.format(
					"👑 %s stole SERVER KING from %s at %dm!",
					session.name,
					oldKing,
					math.floor(run.distance)
				)
				else string.format(
					"👑 %s is the new SERVER KING (%dm)!",
					session.name,
					math.floor(run.distance)
				),
			actorUserId = userId,
		})
	end

	return true,
		"ok",
		{
			pos = run.pos,
			vel = run.vel,
			speed = run.speed,
			distance = run.distance,
			fuel = run.fuel,
			maxFuel = run.maxFuel,
			integrity = run.integrity,
			maxIntegrity = run.maxIntegrity,
			sputterActive = run.sputterActive,
			glidingEmpty = run.fuel <= 0 and not run.ended,
			chainMultiplier = run.chainMultiplier,
			chainHits = run.chainHits,
			chainWindowRemaining = chainWindowRemaining,
			chainWindowDuration = balance.DESTRUCTION_CHAIN.WINDOW_SECONDS,
			damageDealt = run.damageDealt,
			estimatedRubble = estimatedRubble,
			themeId = themeId,
			nearestFuelAhead = nearestFuelAhead,
			coreLockTargetPos = run.coreLockTargetPos,
			ablativeAvailable = run.ablativeAvailable and run.stats.behaviors.hull_ablative == true,
			frenzyActive = Monetization.isFrenzyActive(core.frenzy, now),
			nextRivalName = nextRivalName,
			nextRivalAhead = nextRivalAhead,
			serverKingUserId = core.serverKingUserId,
			stepEvents = run.stepEvents,
			contractToasts = contractToasts,
			ended = run.ended,
			endReason = run.endReason,
			awaitingContinue = run.awaitingContinue,
			isCotD = run.isCotD,
			isRace = run.isRace,
			isLoaner = run.isLoaner,
		}
end

-- Server-authoritative impact validation.
function GameCore.handleReportImpact(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not isFiniteNumber(payload.runId) or payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if not isFiniteNumber(payload.segmentIndex) or type(payload.partId) ~= "string" then
		return false, "wrong_type", nil
	end
	if payload.impulse ~= nil and not isFiniteNumber(payload.impulse) then
		return false, "nan_impulse", nil
	end
	if not checkBurst(session, "ReportImpact", now) then
		return false, "rate_limited", nil
	end

	local run = session.activeRun
	if run == nil or run.ended then
		return false, "no_active_run", nil
	end

	local outcome = RunCore.reportImpact(
		run,
		math.floor(payload.segmentIndex),
		payload.partId,
		payload.impulse,
		if type(payload.normal) == "table" then payload.normal else nil
	)
	if outcome == nil then
		return false, "invalid_target", nil
	end

	-- Note (v2.2 Row 1): Per-core shatter server callout removed (rare milestones only).

	return true,
		"ok",
		{
			outcome = outcome,
			chainMultiplier = run.chainMultiplier,
			fuel = run.fuel,
			integrity = run.integrity,
			damageDealt = run.damageDealt,
			ended = run.ended,
			endReason = run.endReason,
		}
end

function GameCore.handleCollectPickup(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.pickupId) ~= "string" then
		return false, "wrong_type", nil
	end
	if not isFiniteNumber(payload.runId) or payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if not checkBurst(session, "CollectPickup", now) then
		return false, "rate_limited", nil
	end
	local run = session.activeRun
	if run == nil or run.ended then
		return false, "no_active_run", nil
	end
	local segHint = if isFiniteNumber(payload.segmentIndex)
		then math.floor(payload.segmentIndex)
		else nil
	local ok, kind, applied = RunCore.collectPickup(run, payload.pickupId, segHint)
	return ok, kind, { kind = kind, applied = applied, fuel = run.fuel, integrity = run.integrity }
end

-- Settles an ended run, updates profile/Contracts/PBs, and returns run-end summary.
function GameCore.handleSettleRun(
	core: CoreState,
	userId: number,
	payload: any,
	now: number,
	utcDate: string
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or not isFiniteNumber(payload.runId) then
		return false, "wrong_type", nil
	end
	if payload.runId ~= session.runNonce then
		return false, "stale_run_nonce", nil
	end
	if not checkBurst(session, "SettleRun", now) then
		return false, "rate_limited", nil
	end
	local run = session.activeRun
	if run == nil or not run.ended or run.settled then
		return false, "not_settleable", nil
	end

	local condemnMult = (session.profile.CondemnMultiplier :: number?) or 1.0
	local has2x = Monetization.hasActive2xRubble(session.profile, now)
	local hasFrenzy = Monetization.isFrenzyActive(core.frenzy, now)
	local hasFriendBonus = payload.hasFriendBonus == true
	local summary = RunCore.settleRun(run, condemnMult, has2x, hasFrenzy, hasFriendBonus)
	if summary == nil then
		return false, "already_settled", nil
	end

	local metaResult = MetaSystem.applyRunSummary(session.profile, summary, utcDate)
	session.lastRunSummary = summary
	session.lastRunId = summary.runId

	-- Co-op Server Demolition Meter (Row 23): all players' runs feed 50,000 -> FREE 5-min 2x Frenzy
	if summary.damageDealt > 0 then
		core.coopDemolitionProgress += math.floor(summary.damageDealt)
		if core.coopDemolitionProgress >= core.coopDemolitionGoal then
			core.coopDemolitionProgress = core.coopDemolitionProgress % core.coopDemolitionGoal
			core.frenzy.activeUntil = math.max(os.time(), core.frenzy.activeUntil) + 300
			table.insert(core.pendingCallouts, {
				kind = "coop_frenzy",
				message = "CO-OP DEMOLITION GOAL HIT! FREE 5-MIN 2x RUBBLE FRENZY ACTIVE!",
				actorUserId = userId,
			})
		end
	end

	-- Save CotD #1 Golden Ghost waypoints (Row 22)
	if summary.isCotD and not summary.nonQualifying then
		local cotdScore = math.floor(summary.damageDealt + summary.distance * 2 + 0.5)
		local recorded = (run :: any).ghostRecording :: { GhostWaypoint }?
		if cotdScore > core.cotdBestScoreToday and recorded ~= nil and #recorded >= 2 then
			core.cotdBestScoreToday = cotdScore
			core.cotdGhostWaypoints = recorded
		end
	end

	if not summary.nonQualifying and summary.distance > core.serverBestDistance then
		core.serverBestDistance = summary.distance
		core.serverKingUserId = userId
		core.serverKingName = session.name
		table.insert(core.pendingCallouts, {
			kind = "server_record",
			message = string.format(
				"NEW SERVER RECORD! %s flew %dm!",
				session.name,
				math.floor(summary.distance)
			),
			actorUserId = userId,
		})
	end

	return true,
		"ok",
		{
			summary = summary,
			isNewPB = metaResult.isNewPB,
			pbDistanceDelta = metaResult.pbDistanceDelta,
			offer2xThisRun = metaResult.offer2xThisRun,
			contractCompletions = metaResult.contractCompletions,
			cotdThresholdReward = metaResult.cotdThresholdReward,
			newMilestones = metaResult.newMilestones,
			activeContracts = session.profile.ActiveContracts,
			hasAffordableUpgrade = MetaSystem.hasAffordableUpgrade(session.profile),
			rubbleBalance = session.profile.Rubble,
			friendBonusActive = hasFriendBonus,
		}
end

function GameCore.handleUpgradeLine(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.lineId) ~= "string" then
		return false, "wrong_type", nil
	end
	if session.inFlightOp then
		return false, "yield_race", nil
	end
	if not checkBurst(session, "UpgradeLine", now) then
		return false, "rate_limited", nil
	end

	session.inFlightOp = true
	local ok: boolean
	local reason: string
	local cost: number
	local levelsBought = 1
	if payload.buyMax == true then
		ok, reason, cost, levelsBought =
			TrackSystem.tryUpgradeLineMax(session.profile, payload.lineId)
	else
		ok, reason, cost = TrackSystem.tryUpgradeLine(session.profile, payload.lineId)
	end
	session.inFlightOp = false
	if not ok then
		return false, reason, { cost = cost }
	end
	return true,
		"ok",
		{
			lineId = payload.lineId,
			newLevel = session.profile.TrackLevels[payload.lineId],
			levelsBought = levelsBought,
			cost = cost,
			rubble = session.profile.Rubble,
			morph = TrackSystem.computeMorph(session.profile.TrackLevels),
			stats = TrackSystem.computeStats(session.profile.TrackLevels),
		}
end

function GameCore.handleSelectLoadout(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or not isFiniteNumber(payload.slotIndex) then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "SelectLoadout", now) then
		return false, "rate_limited", nil
	end
	local maxSlots = TrackSystem.getMaxLoadoutSlots(session.profile.OwnsExtraLoadouts == true)
	local slot = math.floor(payload.slotIndex)
	if slot < 1 or slot > maxSlots then
		return false, "invalid_slot", nil
	end
	if type(session.profile.BuildLoadouts) ~= "table" then
		session.profile.BuildLoadouts = {}
	end
	while #session.profile.BuildLoadouts < slot do
		table.insert(session.profile.BuildLoadouts, {
			name = "Loadout " .. tostring(#session.profile.BuildLoadouts + 1),
			levels = TrackSystem.defaultLevels(),
		})
	end
	session.profile.ActiveLoadoutIndex = slot
	return true, "ok", { activeSlot = slot }
end

function GameCore.handleCondemn(
	core: CoreState,
	userId: number,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "Condemn", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, newLevel = MetaSystem.tryCondemn(session.profile)
	if ok then
		table.insert(core.pendingCallouts, {
			kind = "server_record",
			message = string.format(
				"★ %s PRESTIGED TO CONDEMN LV %d (+%d%% RUBBLE)!",
				session.name,
				newLevel,
				math.floor(newLevel * balance.CONDEMN.MULTIPLIER_PER_LEVEL * 100)
			),
			actorUserId = userId,
		})
	end
	return ok,
		reason,
		{
			condemnLevel = newLevel,
			condemnMultiplier = session.profile.CondemnMultiplier,
		}
end

function GameCore.handleRedeemCode(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" or type(payload.code) ~= "string" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, rubble = MetaSystem.tryRedeemCode(session.profile, payload.code)
	return ok, reason, { rubbleGranted = rubble, rubble = session.profile.Rubble }
end

-- Free 1x Daily Contract Reroll (v2.3 Row 87)
function GameCore.handleRerollContract(
	core: CoreState,
	userId: number,
	slotIndex: number,
	now: number,
	utcDate: string
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, newContract = MetaSystem.rerollContract(session.profile, slotIndex, utcDate)
	return ok, reason, { contract = newContract, activeContracts = session.profile.ActiveContracts }
end

-- 7-Day Daily Login Reward Streak claim (v2.3 Row 236)
function GameCore.handleClaimDailyLogin(
	core: CoreState,
	userId: number,
	now: number,
	utcDate: string
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "RedeemCode", now) then
		return false, "rate_limited", nil
	end
	local ok, reason, grant = MetaSystem.claimDailyLogin(session.profile, utcDate)
	return ok, reason, grant
end

-- Equip owned cosmetic (v2.3 Row 80)
function GameCore.handleEquipCosmetic(
	core: CoreState,
	userId: number,
	slot: string,
	cosmeticId: string,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if not checkBurst(session, "EquipCosmetic", now) then
		return false, "rate_limited", nil
	end
	local ownedKey = if slot == "skin"
		then "OwnedSkins"
		elseif slot == "trail" then "OwnedTrails"
		elseif slot == "shatter_fx" then "OwnedShatterFX"
		elseif slot == "audio_fx" then "OwnedAudioFX"
		else nil
	local equipKey = if slot == "skin"
		then "EquippedSkin"
		elseif slot == "trail" then "EquippedTrail"
		elseif slot == "shatter_fx" then "EquippedShatterFX"
		elseif slot == "audio_fx" then "EquippedAudioFX"
		else nil
	if ownedKey == nil or equipKey == nil then
		return false, "invalid_slot", nil
	end
	local owned = session.profile[ownedKey]
	if cosmeticId ~= "" and (type(owned) ~= "table" or owned[cosmeticId] ~= true) then
		return false, "not_owned", nil
	end
	session.profile[equipKey] = cosmeticId
	return true, "ok", { slot = slot, cosmeticId = cosmeticId }
end

-- Cleanly abort an active run from flight Settings menu (v2.3 Row 124)
function GameCore.handleAbortRun(core: CoreState, userId: number): boolean
	local session = core.sessions[userId]
	if session == nil or session.activeRun == nil or session.activeRun.ended then
		return false
	end
	RunCore.endRun(session.activeRun, "fuel")
	session.activeRun.awaitingContinue = false
	return true
end

function GameCore.handleSpectateTarget(
	core: CoreState,
	userId: number,
	payload: any,
	now: number
): (boolean, string, any)
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return false, "no_session", nil
	end
	if type(payload) ~= "table" then
		return false, "wrong_type", nil
	end
	if not checkBurst(session, "SpectateTarget", now) then
		return false, "rate_limited", nil
	end
	if payload.targetUserId == nil then
		session.spectatingUserId = nil
		return true, "ok", { targetUserId = nil }
	end
	if not isFiniteNumber(payload.targetUserId) then
		return false, "wrong_type", nil
	end
	local targetId = math.floor(payload.targetUserId)
	local targetSession = core.sessions[targetId]
	if targetSession == nil or targetSession.activeRun == nil or targetSession.activeRun.ended then
		return false, "target_not_flying", nil
	end
	session.spectatingUserId = targetId
	return true,
		"ok",
		{
			targetUserId = targetId,
			targetCourseIndex = targetSession.courseIndex,
			targetName = targetSession.name,
		}
end

function GameCore.handleProcessReceipt(
	core: CoreState,
	userId: number,
	receiptId: string,
	itemId: string,
	now: number
): Monetization.ReceiptOutcome
	local session = core.sessions[userId]
	if session == nil or not session.alive then
		return {
			granted = false,
			reason = "no_session",
			rubbleGranted = 0,
			triggeredFrenzy = false,
			triggeredRefuel = false,
		}
	end
	local allProfiles: { { [string]: any } } = {}
	for _, s in core.sessions do
		table.insert(allProfiles, s.profile)
	end
	local outcome = Monetization.processReceipt({
		receiptId = receiptId,
		itemId = itemId,
		now = now,
		profile = session.profile,
		activeRun = session.activeRun,
		lastRunPayout = if session.lastRunSummary ~= nil
			then session.lastRunSummary.finalRubble
			else 0,
		lastRunId = session.lastRunId,
		frenzyState = core.frenzy,
		allActiveProfiles = allProfiles,
		buyerUserId = userId,
		buyerName = session.name,
	})
	if outcome.triggeredFrenzy then
		table.insert(core.pendingCallouts, {
			kind = "frenzy_activated",
			message = string.format(
				"%s activated SERVER-WIDE 2x RUBBLE FRENZY (15 min)!",
				session.name
			),
			actorUserId = userId,
		})
	end
	return outcome
end

return GameCore

```

## GAME.md — most recent state (tail; full history in repo)
██████ 100% coverage closed; ship gate separate.
**Supervisor / CI:** PR #10 OPEN, MERGEABLE, head 0ff1513; latest CI run 48226312871 FAILURE at luau-lsp type check only (format/lint/persistence/sourcemap PASS, SelfTest SKIPPED) — same 19-error target (balance.luau 970–1000 cosmeticId/cosmeticSlot nil-vs-string, MetaSystem never?, GameCore missing fields, SelfTest API errors). No merge, publish, or SelfTest yet.
**Ship gate: NOT passed.** CI red on types only; place remains v10. Next: builder #3 finishes types fix → supervisor commits/pushes → CI to green → merge → Rojo build → publish → SelfTest failed=0.

## Watchdog Note — 2026-12-08 ~23:21 ET (Fix Pass 3 — types-fix builders #3/#4 dead, health probe OK, builder #5 (r5) launched and verified working)

**Liveness (timestamps, not progress notes):** Types-fix builder #3 (agy pid 24830, launched 23:13 ET) is DEAD — `agy-fix3-types-r3.log` last activity 23:13:54 ET, output 0 bytes, zero tree diff. A further launch attempt at 23:17:04 ET left `agy-fix3-types-r4.log` / `agy-output-fix3-types-r4.log` at 0 bytes with no process — a startup death. Main FP3 log last activity remains 22:03:56 ET (builder finished, 250/250 claimed). This is the recurring silent-death pattern; VM memory was healthier this tick (~1.9 GB available).
**Health probe (per watchdog rule, before the next attempt):** Trivial agy prompt at ~23:22 ET returned `AGY_HEALTH_OK`, exit 0, in ~20s — agy binary/auth/model route healthy.
**Contention:** No other agy builder running (only the remote-control daemon, pid 1785) — the never-two-builders rule did not block this relaunch.
**ACTION:** Relaunched Neon Medium headless at 23:23 ET via setsid+nohup (detached) on `AGY_TASK_FIX3_TYPES.md` — agy pid 2674, model gemini-4-neon-medium, --dangerously-skip-permissions, add-dirs repo/ror-trial-cybercache/roblox-open-cloud connector, logs `agy-fix3-types-r5.log` / `agy-output-fix3-types-r5.log`. NOTE: this launch's stderr log stayed 0 bytes, but the builder is verifiably WORKING — agy's own CLI log dir (`~/.gemini/antigravity-cli/log/cli-20261208_232306.log`) and conversation DB updated 23:24:26 ET, and at 23:24 ET it had live child shells searching the VM for stylua/luau-lsp/selene tooling (exactly the task's local-gates step). Do not judge this run by the r5 stderr log alone.
**Coverage spot-verify (this tick):** COVERAGE_FIXPASS3.md status counts re-extracted: 247 (a) / 3 (b) / 0 (c) = 250 closed. Rows 247/248 re-verified: `tests/v23_regression.spec.lua` exists; `DemolitionSelfTest.lua` `checkV23Regressions`:701 / `checkV23LayoutAndHubCleanliness`:829, registered :860–861. Row 25: `TrackSystem.tryUpgradeLineMax` at TrackSystem.lua:358, called GameCore.lua:703. (b) rows remain 239 (Creator Hub IDs — Michael's step), 249 (device FPS — headless caveat), 250 (ror renders via Actions).
**Progress:** ████████████████████ 100% coverage closed; ship gate separate.
**Supervisor / CI:** PR #10 OPEN, MERGEABLE, head 7ba7024; latest CI run 48226859375 FAILURE — luau-lsp type check only (format/lint/persistence/sourcemap PASS, SelfTest SKIPPED), same 19-error target. No merge, publish, or SelfTest yet.
**Ship gate: NOT passed.** CI red on types only; place remains v10. Next: builder #5 finishes types fix → supervisor commits/pushes → CI to green → merge → Rojo build → publish → SelfTest failed=0.

## Watchdog Note — 2026-12-08 ~23:29 ET (Fix Pass 3 — types-fix builder #5 died silently WITH partial progress, health probe OK, builder #6 (r6) launched and verified working)

**Liveness (timestamps, not progress notes):** Types-fix builder #5 (agy pid 2674, launched 23:23 ET on `AGY_TASK_FIX3_TYPES.md`) is DEAD — pid absent from `ps -ef` at 23:28 ET, `agy-output-fix3-types-r5.log` 0 bytes. BUT unlike builders #1–#4, #5 produced real work before dying: its agy CLI log (`cli-20261208_232306.log`) advanced to 23:27:16 ET and it edited `src/shared/MetaSystem.lua` + `src/shared/balance.luau` at 23:25:50 ET. Main FP3 log last activity remains 22:03:56 ET (builder finished, 250/250 claimed).
**Partial progress preserved (uncommitted diff, 2 files, +24/−11):** `balance.luau` gains `export type MilestoneDef` with the milestones table re-typed as `{ MilestoneDef }` (targets the 970/980/990/1000 cosmeticId/cosmeticSlot errors); `MetaSystem.lua` gains `export type MilestoneUnlock`, `evaluateMilestones` re-typed to `{ MilestoneUnlock }`, and `applyRunSummary`'s return type expanded with `pbDistanceDelta` + `newMilestones` (targets the GameCore 664/668 errors). NOT yet fixed: MetaSystem 308/313 `never?`, and all DemolitionSelfTest errors (733 RunSummary fields, 767 TRACK_LINES, 772/773/780 missing keys, 786/791 createRun args).
**Health probe (per watchdog rule, before the next attempt):** Trivial agy prompt at ~23:28 ET returned `AGY_HEALTH_OK`, exit 0 — agy binary/auth/model route healthy.
**Contention:** No other agy builder running (only the remote-control daemon, pid 1785) — the never-two-builders rule did not block this relaunch.
**ACTION:** Relaunched Neon Medium headless at 23:28 ET via setsid+nohup (detached) on `AGY_TASK_FIX3_TYPES.md` as builder #6 — agy pid 4329, model gemini-4-neon-medium, --dangerously-skip-permissions, add-dirs repo/ror-trial-cybercache/roblox-open-cloud connector, logs `agy-fix3-types-r6.log` / `agy-output-fix3-types-r6.log`. Prompt explicitly instructs it to PRESERVE builder #5's partial diff and finish the remaining errors. Verified alive and working at 23:29:35 ET: pid present (46s elapsed), its CLI log `cli-20261208_232850.log` advancing (18,864 bytes, last activity 23:29:35 ET). NOTE: the r6 stderr log is 0 bytes — same misleading pattern as r5; judge this run by pid + CLI log, not the stderr log.
**Coverage spot-verify (this tick):** COVERAGE_FIXPASS3.md remains 247 (a) / 3 (b) / 0 (c) = 250 closed. Re-verified in code: `checkV23Regressions` (DemolitionSelfTest.lua:701, registered :860) + `checkV23LayoutAndHubCleanliness` (:829, registered :861); `TrackSystem.tryUpgradeLineMax` (TrackSystem.lua:358, called GameCore.lua:703); builder #5's new types present (`MilestoneDef` balance.luau:959, `MilestoneUnlock` MetaSystem.lua:40). (b) rows remain 239 (Creator Hub IDs — Michael's step), 249 (device FPS — headless caveat), 250 (ror renders via Actions).
**Progress:** ████████████████████ 100% coverage closed; ship gate separate.
**Supervisor / CI:** PR #10 OPEN, MERGEABLE; latest CI run 48228302238 (04:24Z) FAILURE at luau-lsp type check only — the same error set above (format/lint/persistence/sourcemap PASS, SelfTest SKIPPED). That run predates builder #5's partial diff, which is not yet committed. No merge, publish, or SelfTest yet.
**Ship gate: NOT passed.** CI red on types only; place remains v10. Next: builder #6 finishes types fix → supervisor commits/pushes (including #5's preserved diff) → CI to green → merge → Rojo build → publish → SelfTest failed=0.

## Fix Pass 3 — Narrow Types Fix (Builder #6, continuing from Builder #5's partial diff)

Continued from Builder #5's preserved uncommitted diff in `src/shared/balance.luau` and `src/shared/MetaSystem.lua`, verified all 19 CI `luau-lsp` type errors (run 48228302238 / 48225427334, PR #10), and fixed the remaining errors without altering gameplay behavior or weakening Row 247/248 assertions:

1. **`src/shared/balance.luau` (lines 970/980/990/1000 — 4 errors):** Preserved Builder #5's `export type MilestoneDef` (with `cosmeticSlot: string?`, `cosmeticId: string?`) and typed `local milestones: { MilestoneDef }` assigned to `balance.MILESTONES`, resolving the literal `nil`-vs-`string` mismatches on elements 2–5.
2. **`src/shared/MetaSystem.lua` (lines 308/313 — 2 errors):** With `balance.MILESTONES` now typed as `{ MilestoneDef }`, `m.cosmeticSlot` has type `string?` at its source rather than narrowing to `never?`, so the `"trail"` and `"shatter_fx"` comparisons in `evaluateMilestones` type-check cleanly.
3. **`src/shared/GameCore.lua` (lines 664/668 — 2 errors):** Preserved Builder #5's `export type MilestoneUnlock` and expanded `MetaSystem.applyRunSummary` return type with `pbDistanceDelta: number` and `newMilestones: { MilestoneUnlock }`, matching the actual returned table consumed by `GameCore.lua`.
4. **`src/server/DemolitionSelfTest.lua` (lines 733, 767, 772, 773, 780, 786, 791 — 11 errors) & matching `tests/v23_regression.spec.lua`:** Rewrote `checkV23Regressions` (Row 247) and the corresponding Lune spec against the real APIs while keeping every assertion intact:
   - Line 733 (`RunSummary` missing fields) + contract schema: replaced `kind` with real `ContractState.metric` (`"tankers_destroyed"`, `"cores_destroyed"`, `"explosives_detonated"`) and supplied a complete `RunCore.RunSummary` literal (all 27 fields).
   - Line 767 (`balance.TRACK_LINES`): switched to iterating `balance.UPGRADE_LINES` (`maxLevels[line.id] = line.maxLevel`).
   - Line 772 (`DamageModel.computeImpactIntegrityCost`): switched to `DamageModel.computeHullCost("stone", stoneImpulse, maxStats, false, false, 3000)` using `RunCore.lua`'s server impulse formula (`maxStats.massClass * math.max(15, maxStats.cruiseSpeed) * 0.52`).
   - Lines 773/780 (`RocketStats.integrityRegenPerSec`): switched to real field `maxStats.hullRegenPerSec`.
   - Line 786 (`RunCore.createRun` arg count/types): fixed to 5-arg signature `RunCore.createRun(1, 9002, TrackSystem.defaultLevels(), false, false)` and set `run.pos[2] = 60` for deterministic open-air chain decay.
   - Line 791 (`RunCore.step` swapped args): fixed argument order to `RunCore.step(run, 0.1, intent)`.

**Local gates:**
- `stylua` (`~/.cache/roblox-tools/stylua/stylua`): ran two write passes over `src tests`, then `--check src tests` passed (exit 0).
- `selene` (`~/.cache/roblox-tools/selene/selene src tests`): **0 errors, 0 warnings, 0 parse errors** (exit 0).
- `luau-lsp`: not installed locally and `rokit install` / `globalTypes.d.luau` download cannot reach GitHub in this offline environment; type-check verification will run on CI.
- Did not commit, push, or publish.

## Watchdog Note — 2026-12-08 ~23:36 ET (Fix Pass 3 — types-fix builder #6 COMPLETED, supervisor committing)

**Liveness:** No agy builder running (only remote-control daemon pid 1785). Builder #6 finished — `agy-output-fix3-types-r6.log` last activity 23:33 ET with a completion summary; GAME.md appended by builder at 23:33 ET. Main FP3 log last activity 22:03:56 ET.
**Builder #6 result:** All 19 CI luau-lsp errors addressed, preserving builder #5's partial diff: balance.luau MilestoneDef, MetaSystem MilestoneUnlock + expanded applyRunSummary return, DemolitionSelfTest/tests Row 247 checks re-pointed at real APIs (ContractState.metric, UPGRADE_LINES, DamageModel.computeHullCost, hullRegenPerSec, correct RunCore.createRun/step signatures). Builder did not commit/push/publish, per its task.
**Supervisor verification (this run, fresh):** StyLua --check exit 0; Selene 0 errors/0 warnings exit 0. Coverage status-column count: 247 (a) / 3 (b) / 0 (c) = 250 closed. Spot-verify PASS: MilestoneDef balance.luau:959, MilestoneUnlock MetaSystem.lua:40, pbDistanceDelta MetaSystem.lua:405, checkV23Regressions DemolitionSelfTest.lua:701 + checkV23LayoutAndHubCleanliness :839, registered :870-871. (b) rows remain 239/249/250.
**Progress:** ████████████████████ 100% coverage closed; ship gate separate.
**Supervisor action:** Committing + pushing this diff to origin demolition-day-v23 (PR #10), then watching CI to green. No merge/publish/SelfTest until CI green on the exact commit.
**Ship gate: NOT passed yet.** Place remains v10.

## Watchdog Note — 2026-12-08 ~23:42 ET (Fix Pass 3 — CI on types-fix commit: 19 errors GONE, one pre-existing deprecation remains; supervisor one-line fix)

**CI:** Run 48229951344 on head 8f963fb FAILED at luau-lsp in 16s, SelfTest skipped — but the full log shows the ONLY remaining diagnostic is `src/server/GameServer.lua(114,12): DeprecatedApi: Member 'IsFriendsWith' is deprecated, use 'Player:IsFriendsWithAsync' instead`. All 19 FP3 type errors are gone (format/lint/persistence/sourcemap pass). This deprecation was present in earlier runs too, buried under the 19 errors; luau-lsp exits 1 on any diagnostic, so it now blocks alone. Plain language: the types fix worked; one old call to a retired Roblox API is the last red item.
**Supervisor fix (deterministic, one line):** `player:IsFriendsWith(other.UserId)` → `player:IsFriendsWithAsync(other.UserId)` in GameServer.lua:114 (inside the existing pcall in countFriendsInServer; behavior identical). Local gates re-verified: StyLua --check exit 0, Selene 0/0 exit 0.
**Ship gate: NOT passed yet** — awaiting CI green on this commit, then merge → Rojo build → publish → published SelfTest failed=0. Place remains v10.

## Watchdog Note — 2026-12-08 ~23:47 ET (Fix Pass 3 — types GREEN; next CI failure is a stale version test; supervisor fix)

**CI:** Run 48230091438 on head 0816285: format/lint/persistence/sourcemap AND luau-lsp type check all PASS (the IsFriendsWithAsync fix cleared the last diagnostic). New failure, further down the pipeline: Lune unit tests — 26 passed, 1 failed: `tests/smoke.spec:9: expected 2.1.0, got 2.3.0`. Plain language: the game version was correctly bumped to 2.3.0 for this pass, but the old smoke test still asserts 2.1.0 — a stale test, not a code bug.
**Supervisor fix (deterministic):** Updated tests/smoke.spec.lua expectation 2.1.0 → 2.3.0 (name + assert + message). Local StyLua/Selene re-verified clean before push.
**Ship gate: NOT passed yet** — awaiting CI green, then merge → Rojo build → publish → published SelfTest failed=0. Place remains v10.

## SHIP — 2026-12-08 ~23:52 ET (Fix Pass 3 v2.3 SHIPPED as place version 11)

**Ship gate PASSED in full:**
- Coverage: 250/250 rows closed — 247 (a) / 3 (b) / 0 (c). (b) rows: 239 (Creator Hub product IDs — Michael's step), 249 (device FPS — headless caveat), 250 (discovery renders via ror-render.yml Actions workflow).
- Rows 247/248 assertions exist and pass — part of the published SelfTest suite (12 checks, up from 10 in v2.2).
- CI green on the exact merged commit: PR #10 merged as 0da645d; main CI run 48230403987 SUCCESS (both jobs, incl. in-engine SelfTest). Final pre-merge head d503905, PR CI run 48230239074 SUCCESS.
- Closing CI chain (supervisor): builder #6's types fix (8f963fb) cleared all 19 luau-lsp errors; one pre-existing deprecation (GameServer IsFriendsWith → IsFriendsWithAsync, 0816285) and one stale smoke-test version expectation (2.1.0 → 2.3.0, d503905) were the last two red items, both fixed deterministically by the supervisor with local StyLua/Selene gates clean.
- Publish: Rojo build artifact from CI run 48230403987 (build-fixpass3.rbxl) published via the connector helper — HTTP 200, **place version 11**, Private universe 10781248815 / place 93527447120514. Game NOT flipped Public; pre-Public gates remain standing.
- Published SelfTest (version-pinned to v11, task 901a3600-582d-4c36-aa7d-ee03d0cee388): **12 passed / 0 failed** — evidence in selftest-fixpass3-v11-published-result.json.
- Delivery posted to the 🧱 Roblox room; watchdog roblox-demolition-v23-watchdog removed on completion.

## Listing assets — Michael's picks (2026-12-09)
- **Cover / thumbnail #1:** Michael-supplied header ("ENDLESS ROCKET RUN!" lockup) — `renders/discovery/final/thumbnail-1-cover.png` (1920x1080 export; source 1888x1062 kept alongside).
- **Game icon:** Michael-supplied square art (logo lockup + rocket smashing brick building, 5X CHAIN!) — `renders/discovery/final/icon-512.png` (512x512 export; source 1706x1706). Supersedes the generated rocket-burst icon candidate.
- Thumbnail #2: Michael-supplied races art ("2v2 - Thumbnails #2-4: generated candidates A/C/B in `renders/discovery/candidates/` — Michael has not yet ruled on these. FFA MULTIPLAYER RACES!") — `renders/discovery/final/thumbnail-2-races.png`. Thumbnails #3-4: generated candidates A/C/B in `renders/discovery/candidates/` — Michael has not yet ruled on these.

