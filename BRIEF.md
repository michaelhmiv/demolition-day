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
