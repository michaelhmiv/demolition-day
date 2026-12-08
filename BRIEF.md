# Brief v1 — Demolition Day on Roblox (slingshot demolition)

**Status:** **APPROVED — 2026-12-08.** Michael approved the design recommendations ("I'm good with your recommendations"), then directed the build: **Neon Medium on Antigravity** builds it end-to-end, iterating autonomously against the rendering/verification stack, on the **existing Demolition Day universe only** (see the single-universe ruling in the setup notes — it supersedes the TEST-universe requirement below wherever they conflict). The §12 open items stand **as recommended**: server size 10, CONDEMN +25% earnings per level, Tower of the Day = threshold Rubble + top-10 cosmetic flair, "+1 shot per field" OUT of v1. Going Public remains Michael's separate call after his phone playtest.
**Date:** 2026-12-08 · **Lane:** Roblox category loop (`~/workspace/loop-framework/roblox-loop-design.md`)
**Delivery target:** the existing **Demolition Day** experience — Universe **10781248815**, under **Railside Studio**; currently Private. The experience already exists and already carries the name; unlike CyberCache, there is no shell-creation step for the live game.
**Repo shape when approved:** a new game repo spawned from the `roblox-pipeline` template (Rojo / Rokit / StyLua / Selene / luau-lsp / Lune CI, Open Cloud publish, two places: private test place + live place).

**How to read this brief.** Every item carries a flag:
- **[RULING]** — Michael decided this; quoted or paraphrased faithfully, not up for builder reinterpretation. The §4 rulings were approved on 2026-12-08 as the research report's recommendations, and the seed ideas marked [FROM MICHAEL] in that report are his own words.
- **[LAW]** — standing category/platform hard floor; carries over unchanged.
- **[RECOMMENDATION]** — Jeff's recommendation where Michael has not ruled; needs his ruling at approval.
- **[PROPOSAL]** — a number or target Jeff proposes as a starting point; needs his ruling at approval.

**Setup notes (verify at Stage 0, before build):**
- **Root place ID is unconfirmed.** The Open Cloud places-list read 404s under our key grants — a grant artifact, not evidence the place is absent (the universe icon resolves on Roblox's CDN and the creator shows as the Railside Studio group). **Confirm the root place ID from the Creator Dashboard at setup** and record it here.
- **Single-universe ruling (Michael, 2026-12-08, supersedes the TEST-universe standard for this game):** "just use the demolition day universe we already have created, its private its fine." Stage 2 SelfTest runs against the Demolition Day universe itself while it is Private; test profiles/data on it are acceptable. **Before any Public flip, test data must be segregated or wiped and this ruling revisited** — a public game may not carry SelfTest residue in its live DataStores.
- The CI key is Michael's user-account key (connector `custom.roblox-open-cloud`), created and vaulted 2026-12-08 with all four scopes **verified live** that day against Pocket Shark: place publishing (`universe-places:write`), Luau Execution (`universe.place.luau-execution-session:write`), asset delivery (`legacy-asset:manage`), and Observability reads (`universe:read`). **Verify at setup** that its experience grants cover Universe 10781248815 and the new TEST universe; if the key is experience-restricted, Michael edits it to add both before Stage 2.
- The key's IP restriction stays **off** (GitHub Actions runner IPs are dynamic). A key left completely unused for 60 days auto-expires and needs a toggle/edit to revive.

---

## 1. Goal

Demolition Day as a 3D slingshot demolition game on Roblox: you stand at your launcher on flat ground, aim at a procedurally generated structure built for exactly your power level, let fly — and watch it crack, collapse, and pay you for every panel, while your projectile rolls through the wreckage crushing what's left until its momentum dies. Earnings feed two upgrade ladders — a heavier projectile and a stronger launcher — that bottleneck each other, so every payout has two meaningful homes and the next structure is always one tier more breakable. Success is a live, public experience with a shot loop a new player understands in one drag of a finger, an infinite power-matched target supply, and retention measured against the targets in §10.

## 2. Audience vibe

Roblox's mobile-first kids-and-teens audience, playing socially in the same server, in short-to-medium sessions, often with friends watching the shot. The vibe is **gleeful, slapstick demolition** — the biggest collapse you can cause with the rock you've got, and the whole range watching it fall. Built for "one more shot" and for showing off a Space Cannon next to a friend's hand slingshot. Design floors that follow from the audience:

- **[PROPOSAL] Target age band: Ages 9+.** Content maturity level: **Mild** (comic, bloodless destruction of empty structures; no people are ever targets, no injury, no horror). Maturity level never drifts without Michael (category law).
- All player-facing text filtered-chat-safe; no external links in-game (category law).
- Everything readable and tappable on a phone first: UI floors in §9 apply before desktop polish.
- The most important information on any screen is visible immediately, no scrolling (information-hierarchy law). During a shot, that is exactly three things: destruction % of the current field, Rubble earned this shot, and the combo state.

## 3. The core loop (one shot)

You step up to your launcher. Downrange, a fresh structure field has been generated for your power band — a house in Suburbia, a street row on Main Street, a water tower standing over both. You **drag back to aim**: preview dots trace the first arc of the shot, and angle and pull are yours to judge. You release. The camera rides the projectile in; it slams into a support, panels crack — visibly, at two-thirds and one-third health — the frame gives, the roof comes down in a chain, and the projectile **keeps its momentum and rolls through the wreckage**, crushing crates and fences until it stops. **Payout lands in the moment:** every broken part pays Rubble with a floating readout, the field's destruction-% climbs toward the 25/50/75/95% milestone bonuses, and the carry distance pays its own smaller stream for the shots that flew past. Then you're back at the launcher, richer, spending Rubble on a heavier rock or a stronger slingshot — and the next field is already standing there, generated for the player you just became.

**The first shot — designed, not discovered [RECOMMENDATION]:** a brand-new player's first field is a soft all-wood house with one obvious load-bearing support, tuned so a well-aimed pebble drops the whole structure by killing the support — the Angry Birds lesson (skill beats stats) taught by the first collapse itself. The first upgrade is affordable inside **60 seconds** (§6.1 pacing floor). No instruction screens, no text walls (the no-explanatory-paragraphs floor); the preview arc and the crack states are the tutorial.

## 4. Michael's rulings (2026-12-08) — decided, verbatim in substance

1. **[RULING]** The seed, in Michael's words: a looped game — you roll a projectile into procedurally generated places, break things, get points, spend them on upgrades, become more and more powerful and demolish more. **Every place you crash into is procedurally generated, different every time** — this is a hard requirement, not a content preference.
2. **[RULING]** The launch shape, Michael's variant: instead of a downhill roll, **a slingshot on flat ground** — you start with a slingshot that can only launch a pebble, you aim to earn, and you upgrade **both the projectile and the launcher** ("upgrade what's actually being projectiled" and the thing projecting it).
3. **[RULING — approved 2026-12-08] Shape B is the game:** slingshot launch with **roll-out** — the projectile flies, impacts, and rolls through the wreckage until momentum dies. The downhill roll is **parked** as a possible later event course (a "Mountain Mayhem" district fantasy), **not** v1.
4. **[RULING — approved 2026-12-08] Pure projectiles in v1.** The player aims from the launcher; nobody rides the projectile.
5. **[RULING — approved 2026-12-08] CONDEMN prestige:** at a district cap, the player may CONDEMN the city — both upgrade tracks reset, in exchange for a **permanent earnings multiplier** and a **cosmetic aura per Condemn level**.
6. **[RULING — approved 2026-12-08] No pets in v1.** The collection urge, if it ever needs a third sink, is served by cosmetics — not a hatch economy.
7. **[RULING — approved 2026-12-08] Monetization hard floor:** Robux sells **speed** (earnings rate), **style** (skins, trails), and **convenience** — **never launcher tiers, never projectile tiers** (§8). The ladder is the content; selling its rungs is the documented failure mode of the genre's anchor game.
8. **[RULING — approved 2026-12-08] Server shape: 8–12 players** in a shared hub with **per-player instanced demolition fields** (§6.9).

## 5. Standing laws carried into this game [LAW]

- **L1. Server authority.** Destruction payouts, Rubble, upgrades, district unlocks, and purchases are decided on the server. Clients report input and intent; the server owns every outcome (category standard, networking skill). Physics-specific sharpening in §7.2: client-owned physics can never mint currency.
- **L2. Consequence visible in the moment.** Every meaningful event shows its result where it happens: the Rubble popup at the break, the destruction-% tick at the milestone, the number change at the upgrade. No silent state changes for anything the player cares about.
- **L3. No ads on the play screen, ever.** No immersive ads or ad surfaces at the range or in the hub.
- **L4. Intel-free by genre.** There is no prep surface in a demolition game; nothing anywhere shows a win chance or an outcome prediction. Structure health is *shown* (crack states) because it is the target's visible state, not a prediction.
- **L5. Young-audience floors.** Filtered-chat-safe text, no external links, maturity fixed at the §2 value; any change escalates to Michael.
- **L6. Robux integrity.** Robux prices exist only as briefed in §8; no builder-invented passes, products, or prices. Nothing sold grants a launcher tier, a projectile tier, or destruction power (§8 line).
- **L7. Test place / live place discipline.** Every publish names its place; the live place is only published to after the delivery gate. Per Michael's 2026-12-08 single-universe ruling, Stage 2 SelfTest runs against the Demolition Day universe while Private (test-data segregation/wipe is a pre-Public gate).

## 6. Systems

### 6.1 The shot cycle [RULING shape + detail]
- One shot ≈ **20–40 seconds**: step up → aim → launch → impact and collapse → roll-out → payout → spend → next field. The rhythm is "one more shot," targeting the comp band's 9–13 minute sessions (§10).
- **Pacing floor [RECOMMENDATION]:** the first upgrade (either track) is affordable **< 60 seconds** into a new player's first session; the first district unlock lands inside session one. The economy calculator (§9C) proves both against the final config.
- The next field generates **while the player is spending** — there is never a visible wait for content (§6.6).

### 6.2 Controls and aim [RULING concept + detail]
- **Drag-and-release**, the most proven input in mobile gaming: pull back from the launcher to set angle and draw; **trajectory preview dots trace the first third of the arc** so aim is a skill, not a guess. Release fires; a cancel zone (drag to the base) aborts without spending the shot.
- Desktop parity: mouse drag mirrors touch drag; same arcs, same power — input method never confers advantage.
- The client reports the shot (angle, draw, timestamp) as **intent**; the server validates it against the player's current track tiers and field state before the projectile exists (§7.1). Camera rides the projectile client-side — presentation only.

### 6.3 The projectile track [RULING — two tracks are Michael's; ladder from the approved report]
What you throw. Each tier raises **mass** (what it can break), size, and its **Rubble multiplier** (the Throwing Simulator item-multiplier pattern, 1x at the bottom):

| Tier | Projectile | Character |
|---|---|---|
| 1 | Pebble | Drops a wood house only by killing its supports — the skill teacher |
| 2 | Rock | Breaks wood panels on a direct hit |
| 3 | Boulder | Cracks stone on impact; rolls through fences and crates |
| 4 | Spiked Boulder | Bites into frames; resists deflection |
| 5 | Iron Ball | Stone is routine; steel (late districts) starts to dent |
| 6 | Wrecking Ball | Whole wall panels at a time |
| 7 | Lava Boulder | Top of the v1 ladder; melts through the Downtown kit |

Exact mass, size, multiplier, and cost per tier live in the economy config (§6.11), never hard-coded. Tier names and looks are cosmetic skins over the same stat rows — a golden boulder is a *skin* (§8), never a tier.

### 6.4 The launcher track [RULING + ladder from the approved report]
What throws it. Each tier raises **launch velocity**, which raises both carry distance and impact impulse (how deep into a structure the damage goes) — the launcher ladder is the progression players screenshot and chase (Throw Your Friend's ladder is the genre evidence):

**Hand Slingshot → Reinforced Sling → Catapult → Trebuchet → Cannon → Rocket Launcher → Railgun → Space Cannon**

Your launcher is **on display in the hub** (§6.9): other players see your tier at a glance, and the top tiers are the aspiration engine. Velocity, unlock, and cost per tier live in the economy config.

### 6.5 The balance rule and distance [RECOMMENDATION, from the approved design]
- **Stats decide what you can break; aim decides how much of it you break.** A perfectly aimed pebble can drop a wood house by killing its supports (skill expression); no amount of aim lets a pebble crack a steel vault (progression integrity).
- **The two tracks bottleneck each other by design** (Slingshot Yourself's documented dynamic): a top projectile on a weak launcher arrives too slowly to spend its mass; a top launcher firing a pebble just makes a faster pebble. Every payout has two meaningful homes, and neither track can be maxed past the other for long.
- **Distance bands** are painted downrange (meter markers, Throw Your Friend pattern): carry distance pays a **second, smaller Rubble stream**, so a shot that misses the structure still isn't wasted — and a max-power launch that clears the field entirely still pays for the flight.

### 6.6 Procedural generation [RULING — Michael's requirement, designed]
Every target field is generated fresh, per player, per shot:
- **Part-kit construction:** structures assemble from a kit — wall panels, frames, roofs, and props (crates, barrels, cars, signs) — as **a few large panels, never hundreds of bricks** (physics floor §7.3: ten falling panels read as dramatic as five hundred bricks and cost a fraction).
- **Material table** (Angry Birds canon): **glass** (low density, low health), **wood** (medium), **stone** (high density, high health); **steel** joins in later districts. Damage = collision impulse above a per-material threshold, so resting contact does nothing and real hits count.
- **Crack states:** structures show visible cracks at **66% and 33% health**, so a player can *read* a structure's state mid-shot and adjust the next aim (L4: state, not prediction).
- **Seed + power-band mass budget:** the generator takes a seed and the player's current power band (projectile tier × launcher tier) and receives a **mass budget** — total structural health the player's tier can plausibly break **~1.5–2.5× over with good aim** — and spends it on a layout. Too weak a field is boring; too strong is a wall; the budget is what keeps every field *crushable-but-resisting*. The daily Tower of the Day (§6.10) overrides the seed with a shared one.
- **Weak points are generated, not accidental:** layouts include load-bearing supports whose removal brings down everything above them — the collapse is the reward, and it must be *caused*.
- Fields spawn **asleep/anchored** and wake on impact (§7.3); debris carries a Debris-service lifetime; the field the player just flattened is never reused.

### 6.7 Districts [RECOMMENDATION, from the approved design]
Districts gate kit pieces, materials, and mass budgets — new content is new *targets*, not new mechanics:
1. **Suburbia** — wood houses, fences, mailboxes; the pebble's home turf.
2. **Main Street** — storefront rows, glass fronts, signs; first stone foundations.
3. **Construction Site** — half-built frames, cranes, scaffolds; supports everywhere, collapse puzzles.
4. **Downtown** — stone and steel towers, multi-structure fields, the mass budget at its v1 peak.
5. **Landmark jackpot fields** — rare high-budget set-pieces inside any district's rotation (water tower, statue, rocket on a pad): the screenshot targets, priced by the generator as jackpots.

District unlocks are earned by progression (destruction totals / track tiers — exact gate in the economy config) and are **never level-walls on looking**: any player can view any district's fields from the hub (the house pattern: guests see everything; acting is what's gated — here, shooting a district's fields requires the unlock).

### 6.8 Physics architecture [LAW-grade floors, from the research]
The research (§5 of the report) decides this section; these are build constraints, not aspirations:
- **Client-owned physics is the platform's shape.** Roblox hands unanchored parts near a player to that player's client to simulate. A collapsing building is therefore CPU work for *nearby players' phones* — which is why fields are per-player instanced (§6.9) and why **the server can never trust client physics for rewards** (§7.2).
- **Awake assemblies are the bill.** Anchored/sleeping parts are nearly free; awake unanchored parts are the cost, and concentrated clusters are the worst case. Community guidance is blunt (~5,000 unanchored parts in play makes devices suffer); the per-field budget in §7.3 sits far below that.
- **Progressive unanchoring:** a structure wakes a few parts per heartbeat on impact — never a whole building in one frame (the one-frame collapse spike is a defect).
- **Arena reset:** each field generates from a clean template in ServerStorage; no field is ever repaired or reused, so physics state can never rot across shots.

### 6.9 The hub and instanced fields [RULING — approved server shape]
- **Shared hub (8–12 players):** persistent and social — launchers on display (§6.4), the shops for both tracks, leaderboards (Best Distance, Most Destruction, weekly), the Tower of the Day board, code redemption, and the district overlook. The hub is what stretches sessions: shoot → spend among other players → shoot again.
- **Instanced fields:** stepping up to *your* launcher puts your generated field in **your own instanced lane** — physically separated plots on the same map, structures ownership-locked to you. Nobody can flatten your targets; a maxed player never starves a new player's field; the awake-part count per client stays bounded and predictable (§6.8).
- Server size 8–12 is the genre's proven band (Destruction Simulator ships 8; Eat the World 8/15) — nobody ships 30-player shared physics demolition, and neither do we. Exact size is a proposal (§12.1).
- Friends join through Roblox's native friend-join; private servers free (friend groups watching each other's shots are the social core; charging taxes the exact behavior the game is built around).

### 6.10 Meta — CONDEMN, the daily tower, codes, cadence [RULING + detail]
- **CONDEMN [RULING]:** at a district cap, the player may CONDEMN the city: both tracks reset to tier 1, Rubble resets per the economy config, and the player gains a **permanent earnings multiplier** plus a **cosmetic aura** marking their Condemn level (visible in the hub — prestige you can see). Multiplier per level is a proposal (§12.2); the *shape* is ruled.
- **Tower of the Day:** a daily **shared seed** — one landmark-grade field every player shoots at the same structure, with its own daily leaderboard. Fair because the seed is identical; social because everyone compares the same collapse. Rewards are a proposal (§12.3).
- **Redeem codes:** Rubble/cosmetic codes distributed through social channels — the genre-standard return-visit lever.
- **Live-ops cadence:** a committed post-launch workstream, specified in §10 — small named updates every 1–2 weeks (a district, a launcher tier, a kit expansion), **the first two pre-built before launch**. The genre evidence is blunt: launch games die of update starvation (YEET Simulator), and procedural generation (§6.6) is what makes this cadence cheap to keep.

### 6.11 Economy [grounding: roblox-simulator-economy skill]
- **Currency:** **Rubble** — the only currency in v1. Earned from destruction (per-part payouts × projectile multiplier), milestone bonuses (25/50/75/95% of a field), and the distance stream (§6.5). Spent on the two tracks and district progression. Score/leaderboard numbers are not currency and are never spendable.
- All economy numbers live in **one server-read config table** in the economy skill's `balance.luau` shape: per-material part values, milestone percentages, projectile/launcher tier costs and stats, mass-budget bands, district gates, CONDEMN gains, Tower of the Day rewards. No number is hard-coded in gameplay scripts.
- The server owns every amount: remotes carry intent and IDs, never amounts or payouts (economy + networking skills). `trySpend` semantics — all-or-nothing spends, no yields between check and spend.
- Loaded values are repaired, never errored (sanitizers); NaN/infinity can never reach a balance or a save.

### 6.12 Persistence [grounding: roblox-datastores skill; pipeline Data skeleton]
- Player profile persists on the **roblox-pipeline Data skeleton** (`ProfileCore` + `ProfileStore` — session-lease locking, `UpdateAsync` only, `BindToClose` flush, periodic autosave). The game repo inherits it from the template.
- **Profile contents:** Rubble balance, projectile tier + owned skins, launcher tier, district unlocks, CONDEMN level and permanent multiplier, personal bests (distance, single-shot destruction, field-% best), Tower of the Day participation/best, lifetime stats (shots, parts broken, total Rubble earned).
- Keys by `UserId`; failed load ⇒ session marked not-loaded and saves refused (defaults never overwrite real data); pure claim/save/migration logic covered by Lune specs.
- **Leaderboards:** weekly + all-time boards use `OrderedDataStore`, written throttled on shot end, read for the hub boards. The weekly board uses a week-keyed store so the reset is structural, not a wipe job. The Tower of the Day board is day-keyed the same way.
- DataStore round-trip (mutate → save → reload reads back) is a named Stage 2 SelfTest assertion (§9). Multi-server rate-limit behavior is **prepared-not-run** by definition on a single test-place server and is labelled as such.

### 6.13 Observability instrumentation [LAW — loop design §11 floor]
Every shipped game emits the category standard's five AnalyticsService custom events, named in one shared module, so live sessions are filterable in the Session Browser by what the player was doing:
1. **Session start** (with district + track tiers at join).
2. **Shot start** (field seed, district, power band, both track tiers).
3. **Shot end + reason** (momentum spent / field cleared / player reset) with destruction %, Rubble paid, carry distance.
4. **Economy events** — earn / spend / purchase outcomes on both tracks, district unlocks, CONDEMN.
5. **Error-adjacent breadcrumbs** immediately before risky operations: profile load/save, field generation, receipt processing.
Floor events may be added to, never dropped. The playtest protocol rides on these: when Michael playtests and hits a problem, he says what he did and roughly when — the agent pulls his session's client logs (matched by place version, device, time) instead of asking him to describe the error.

## 7. Hard floors

1. **Server authority [LAW].** Payouts, Rubble, upgrades, unlocks, and progression are decided on the server only. Clients send aim/launch intent and stable IDs — never destruction results, amounts, or outcomes. Every validator is a pure function of (player state, arguments) so the SelfTest harness can drive it directly.
2. **Physics never mints currency [LAW — platform fact].** Because nearby unanchored parts are simulated on *clients'* machines (§6.8), the server cannot verify a collapse directly. Destruction payouts are therefore computed by the **server's own damage model**: the server knows the field it generated (every part, its material, its health) and validates reported impacts against that model and the projectile's server-known tier/mass. A client claim that disagrees with the server model pays the server model's amount, or nothing. Any design that pays on unverified client physics claims is a defect by definition.
3. **Physics budget [PROPOSAL numbers, LAW discipline].** Per field: structures are panel-based (§6.6); **awake unanchored parts in a player's lane never exceed the config budget (starting proposal: 150) at any instant**, enforced by progressive unanchoring (§6.8) and asserted in §9B.6; debris always carries a lifetime; total per-lane part counts sit far below the platform's suffering thresholds (§6.8). The budget number is tunable in Stage 6 on device evidence — the *existence* of a hard, asserted budget is not.
4. **Power-matched fields [RULING-derived].** A field's mass budget is always generated against the shooter's *current* power band (§6.6). A field a player cannot meaningfully damage, or one their tier flattens by contact, is a generator defect — the balance rule (§6.5) must hold on every generated field, not on average.
5. **Stats gate content, aim gates yield [RULING-derived].** No aim input, however perfect, breaks a material above the projectile's mass class; no stat tier removes the need to aim (supports exist in every layout, §6.6).
6. **Consequence visible in the moment [LAW].** §5 L2 — the Rubble popup at the break, the crack at 66/33%, the milestone tick, the number change at the upgrade.
7. **No ads on the play screen [LAW].** §5 L3.
8. **Young-audience floors [LAW].** §5 L5 — filtered text, no external links, maturity fixed at §2; destruction is of empty structures, always.
9. **Robux integrity [LAW].** §5 L6 — prices only as briefed in §8; **launcher and projectile tiers are never sold** (§8 line, [RULING]).
10. **Test place / live place discipline [LAW].** §5 L7.

## 8. Monetization

Shape: **game passes (one-time) + developer products (consumables/cosmetics)**. No subscriptions in v1. Private servers free (§6.9).

**The no-tiers line [RULING — approved 2026-12-08]:** nothing sold for Robux grants a launcher tier, a projectile tier, mass, velocity, or destruction power of any kind. Robux buys **speed** (earnings rate), **style** (projectile skins, trails, hub flair), and **convenience**. The genre's anchor game is the documented counter-example: Destruction Simulator's 5,000 R$ top-tier pass is why its own wiki calls it a cashgrab — in this game the ladder *is* the content, so the ladder is not for sale.

| Item | Type | Price (Robux) | Flag |
|---|---|---|---|
| 2x Rubble pass (double Rubble earned from destruction, distance, milestones) | Game pass | 149 | [PROPOSAL — genre band: Destruction Simulator Reborn's 2x Coins sits at 149] |
| VIP pass (hub flair, daily Rubble bonus, cosmetic launcher stand; explicitly no gameplay power) | Game pass | 149 | [PROPOSAL — genre band] |
| Projectile skins (gold, lava-look, chrome — cosmetic reskins of owned tiers; never change mass or multiplier) | Developer products / passes | 49–299 | [PROPOSAL — genre ladder] |
| Projectile trails (visual flight/roll trails) | Developer products / passes | 49–199 | [PROPOSAL — genre ladder] |
| Rubble packs (small consumable currency bundles) | Developer products | 9–299 | [PROPOSAL — genre band: Reborn's products run R$9–299] |

Prices are proposals as of 2026-12-08, set inside the modern genre bands from the research (passes R$79–999, products R$9–299 — this table deliberately sits at the honest end of both). On approval they are fixed in this brief and Stage 4 verifies the live items match them exactly. Stage 6 may tune within ±20% without a new ruling (§10). Anything the Open Cloud API cannot create is batched into one manual Creator Hub list for Michael at Stage 5 — including the content-maturity questionnaire answers matching §2.

## 9. Acceptance checks (defined up front — no check, no "done")

Evidence levels follow the category taxonomy: **executed / statically checked / prepared-not-run / unverified**. A lower level is never reported as a higher one.

**A. CI gate (every iteration, exact commit) — statically checked:**
1. StyLua format → Selene lint → luau-lsp type check → Lune unit tests → Rojo build → Open Cloud publish to the named place. Green on the exact commit or the iteration isn't done.
2. Lune specs cover the pure logic: field generation (kit legality; mass budget lands inside the §6.6 band for sampled seeds across every power band; every layout contains ≥1 load-bearing support path), the damage model (impulse thresholds per material; crack-state transitions at 66%/33%; resting contact pays nothing), scoring/payout math (per-part values × projectile multiplier; milestone percentages; distance stream), both upgrade tracks (cost curves; bottleneck interaction — neither track's effective power runs away from the other), CONDEMN math (multiplier application; reset completeness), economy math (the economy skill's suite via the spec adapter, run in this repo's CI before reliance), and profile claim/save/migration decisions (skeleton pattern).

**B. SelfTest harness on the TEST place — executed via Open Cloud Luau Execution:**
Executor per the category standard: CI uploads the build as a **saved version of the TEST place** and creates a **version-pinned Luau Execution task**; the task `require`s the build's SelfTest module, runs the suites below, and returns `{ passed, failed, failures }` — and `error()`s if the harness itself breaks, so a broken harness reads FAILED, never a pass. CI fails the job unless the task ends COMPLETE with `failed = 0`. Assertions are server-module calls with asserted outcomes and fake player contexts injected at module level (a task session has no joining players, no clients, and **physics does not step** — so the harness drives the server's damage/payout/generation modules with simulated impact sets, the same modules live play calls; the flight and collapse themselves are playtest + Observability evidence, labelled as such, never SelfTest claims). DataStore access inside a task is the **TEST universe's real stores**.

3. **Core loop completable (the headline assertion):** generate a field for a sandbox player's band → submit a launch (validated intent) → apply a simulated impact set through the server damage model → **destruction pays exactly the server-validated Rubble amount** (per-part values × multiplier + milestone + distance stream, no more, no less) → spend on **each** upgrade track and assert **both apply** (projectile tier changes mass + multiplier; launcher tier changes launch velocity) → **a new field regenerates inside the player's new power band** (mass budget re-checked against the upgraded tiers). Asserted end state, not logged impressions.
4. **Networking Stage 2 checklist, for every client→server remote** (aim/launch intent, upgrade purchases, district unlock, CONDEMN, code redemption, shop purchases, hub interactions): the seven named cases — `valid`, `wrong-type`, `nan`, `burst`, `yield-race`, `respawn-stale`, `leave-cleanup` — plus `two-players` where shared state is touched (hub boards, Tower of the Day) and `targeted-delivery` (shot-end facts). Each case asserts exactly-one-mutation or zero-mutation-with-unchanged-state.
5. **Payout integrity:** a destruction claim that exceeds the server damage model's computation pays the model's amount or nothing (§7.2); a replayed shot-end report pays zero the second time; CONDEMN applies exactly once per confirmation and the permanent multiplier survives the reset it performs.
6. **Physics-budget assertion:** for sampled seeds across every district and power band, the generated field's total unanchored part count and its progressive-unanchor schedule keep **simultaneously-awake parts ≤ the §7.3 budget**; panel-size floor holds (no part below the kit's minimum panel dimensions); every part carries a debris lifetime. (Live awake counts on real devices are Observability/playtest evidence — §9D — and are labelled that way.)
7. **Persistence round-trip — executed against the TEST universe:** the harness drives the persistence layer directly — claim → mutate (Rubble, a track tier, a CONDEMN level, a personal best) → save → reload → the mutations read back. Multi-server rate-limit behavior: **prepared-not-run**, labelled.

**C. Economy balance checks — statically checked + calculator evidence:**
8. `balance.luau` run on the final economy config; output attached at the delivery gate. Checks: first upgrade < 60 seconds at median first-session play (§6.1 floor, shown as math); first district unlock inside session one; neither track's cost curve outruns Rubble income for ~20 tiers of the other track (the bottleneck stays a *tension*, never a wall); CONDEMN timing lands after a district cap's worth of play, not before; no negative-balance or dupe path in the sandbox ledger (Stage 2 harness).

**D. Display & feel (category-adapted gate):**
9. **Structural UI checks in code:** tap targets ≥ 44px-equivalent on phone layouts, body text ≥ the brief floor for the age band, no container clips by construction; during a shot only destruction %, Rubble-this-shot, and combo state are persistent HUD — everything else is transient (§2).
10. **Mockups before build** for the aim/shot HUD, the two-track shop, the hub, and the shot-end screen — Juice-first per Michael's Dec 4 design ruling, approved by Michael before the corresponding build iteration.
11. **Michael's phone playtest is the visual and fun verdict** at the delivery gate — aim feel, preview-arc readability, collapse satisfaction, crack-state legibility, and **low-end-device physics smoothness** (the research's suspect #1) all live or die there. The playtest includes a **fresh-account first shot** (§3), judged as a new player would meet it — no briefing, no hints from Jeff. The loop does not substitute any automated claim for it.

**E. Delivery gate (Stage 4):** CI green on the exact commit, SelfTest report clean with evidence labels, monetization items and prices match §8 exactly, maturity questionnaire answers match §2, the discovery assets (§11) in place with Michael's sign-off (no public flip without them). Deliverable to Michael: test-place link playable on his phone + a short what-changed. His verdict gates publishing to the live place.

## 10. Retention targets and the kill/park signal

Roblox discovery is retention- and session-led; these are the numbers the design aims at and Stage 6 measures (Creator Analytics: CCU, session length, D1/D7 retention, Robux per paying user; pulled daily for the first 14 days, weekly after). Benchmarks from the Dec 8 research: the genre's comps run **~9-minute (Destruction Simulator) to ~13-minute (Eat the World) average sessions**; ordinary Roblox games run **D1 ~12–15%, D7 ~2–3%**.

**Targets [PROPOSAL]:**
- **Median session length 10–13 minutes** by day 14 (the comp band, §6.1's shot rhythm is built to land here).
- **D1 retention ≥ 10%** and D7 ≥ 3% by day 14.
- **≥ 50% of players who complete a first field take a second shot in the same session** (the "one more shot" legibility check — the core loop's whole pitch).

**Live-ops cadence [RECOMMENDATION]:** the post-launch commitment, written down so it survives launch week: **small named updates every 1–2 weeks** — a new district, a launcher or projectile tier extension, a kit expansion, or a seasonal event — with each update's name surfaced in the experience title/thumbnail per platform norms (the same swap discipline as the discovery layer, §11). **The first two updates are pre-built before launch**, so week 2 is a publish, not a scramble. The cadence is part of what the kill/park evaluation below judges: a game that never shipped its cadence has not had its fair test — the genre's dead launch games died of exactly that.

**Kill/park signal [PROPOSAL, CyberCache/Wave Rider shape]:** after the first 14 days live **and** at least two Stage 6 tuning cycles inside the ruled bands — where a tuning cycle counts only if it shipped as part of the live-ops cadence above (a named update plus its measured response), not as a silent tweak — (mass-budget bands, Rubble income and prices, district gates, prices within §8 ±20%, thumbnail/title variants), if **all three** hold — D1 < 5%, median session < 6 minutes, and peak CCU < 25 across the final 7 days — the game **parks itself**: publishing stops, the outer loop stands down, and Michael gets a park report with the analytics attached. Parking is not deleting: the live place stays up, and unparking is Michael's call.

**Loop bands [PROPOSAL]:** the loop may tune on its own only inside §10's listed bands. New systems, monetization *shape* changes, maturity changes, and anything touching §7 escalate to Michael. A tuning cycle that makes its target signal worse is reverted and logged (category standard).

## 11. Discovery layer — the listing is a tested surface [RECOMMENDATION]

Roblox discovery is decided before the first shot: the icon, the thumbnails, and the title are the game's storefront in the feed. They are a **launch workstream**, not publish-time afterthoughts.
- **Assets planned before launch:** an icon plus a **set of thumbnail variants**, designed against the game's readable promise — the title carries what the game *is*, and the thumbnails show the one moment that sells it.
- **Starting variant directions** — the compositions this design implies (final art direction goes through Michael's renderings and his approval, per the house rendering gate): (a) a **lava boulder mid-collapse** — a Downtown tower coming down around it, Rubble numbers bursting out (the game's signature beat as the storefront); (b) the **launcher ladder lineup** — hand slingshot to Space Cannon in a row, a pebble beside a wrecking ball (the progression fantasy in one frame). Further variants iterate from whichever of these pulls.
- **Swap-on-data discipline:** post-launch, thumbnail/title variants rotate on a measured read — click-through and D1 retention per variant, reviewed on the §10 measurement rhythm — rather than set-and-forget. A variant that loses is retired and logged, same as a tuning cycle.
- **Delivery-gate tie-in:** the experience does **not** flip public without the discovery assets in place and Michael's explicit sign-off on them (§9E).

## 12. Open questions — each with Jeff's recommendation

*For Michael's ruling at approval. Nothing in this section blocks drafting; all of it blocks the corresponding build item. The design itself is settled (§4) — these are the remaining numbers and one held item. The name stays **"Demolition Day"** unless Michael says otherwise.*

1. **Exact server size.** §6.9 rules the 8–12 shape [RULING]; the exact number is open. **Jeff recommends 10** — mid-band: a hub that feels populated, a physics bill that stays bounded, tunable in Stage 6 on performance evidence.
2. **CONDEMN multiplier per level.** The shape is ruled (§6.10); the number is not. **Jeff recommends +25% permanent Rubble earnings per Condemn level** as the config starting point — meaningful enough to chase, slow enough that the ladder survives it — proven against the §9C balance checks before the delivery gate.
3. **Tower of the Day rewards.** **Jeff recommends Rubble for every participant who beats a destruction-% threshold, plus a cosmetic aura flair for the daily top 10** — participation pays the many, the board flexes the few, and no power changes hands either way.
4. **"+1 shot per field" as a paid product.** The research surfaced it as a genre sell, but an extra shot per field is extra destruction per field — throughput that sits uncomfortably close to the §8 no-tiers line. **Jeff recommends holding it out of v1 entirely**; if a third convenience item is ever wanted, it comes back as its own ruling with the line re-argued, not smuggled into the table.

---

*End of Brief v1 (DRAFT). Approval, edits, or rulings on the flagged items return to Jeff; on approval this brief becomes the build contract and a copy is captured into the game repo.*
