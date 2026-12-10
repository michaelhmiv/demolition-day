# Demolition Day — Pre-Publish Runbook (FP4 Section 11, rows 306-325)

Code-side halves of every launch step live in `src/shared/balance.luau`
(`balance.LAUNCH`, `balance.LIVE_OPS_UPDATES`) and
`src/shared/LaunchReadiness.lua`, asserted by `tests/v24_prepublish.spec.lua`
and the in-engine `checkV24PrePublishQA` / `checkV24PrePublishQA2` /
`checkV24LaunchReadiness` SelfTests. Anything marked MANUAL below is a
Creator Hub click or a real-device step that only Michael can perform;
this file is the checklist for those clicks. The experience is never
flipped Public by code, and the dev-data wipe is never executed by code.

## Row 306 — Dev/SelfTest wipe at the Public flip (MECHANISM ONLY, never run in this pass)

Mechanism (already built, guarded, uncalled by game code):

- `ProfileCore.planDevDataWipe(profilesByUserId)` — pure dry run listing
  userIds whose profiles classify as dev residue (explicit DevTest flag,
  or Rubble at least 65,170 / BestDistance at least 7,490 / BestScore at
  least 176,915). It mutates nothing.
- `ProfileCore.authorizeDevDataWipe(confirmation)` — true only for the
  exact phrase `WIPE_DEV_TEST_DATA_FOR_PUBLIC_LAUNCH`.
- `ProfileStore.executeDevDataWipe(userIds, confirmation, orderedStoreNames)`
  — refuses before any DataStore call unless the phrase matches exactly;
  then `RemoveAsync` per explicit userId plus the ordered stores.
- Segregation: Studio sessions use `PlayerData_DevTest` and
  `DevTest_`-prefixed leaderboards. FP5 item 334: live stores now carry
  the clean `v1_live_` prefix (`ProfileCore.profileStoreName` returns
  `v1_live_PlayerData`, leaderboard names are `v1_live_`-prefixed,
  mirrored in `LaunchReadiness` and asserted equal by test), so every
  profile written under the pre-prefix `PlayerData` name during the
  Private phase is 100% isolated from live launch leaderboards. The
  guarded wipe above still clears any explicit dev-tester ids from the
  prefixed stores at the flip.

At the Public flip (supervisor, MANUAL):

1. Assemble the explicit dev-tester userId list (DataStores cannot be
   enumerated). Include every account that ever ran SelfTests or Studio
   playtests on the live place, plus any profile the dry-run classifier
   flags from a name list of tester ids.
2. Build the ordered-store list with
   `ProfileCore.orderedWipeStoreNames(flipDateUtc, flipWeekKey)` and add
   every historical day/week key still inside its retention window
   (`CotD_YYYY-MM-DD`, `WeeklyDist_YYYY-Www` for each week the test place
   ran) — day/week keys are date-stamped, so enumerate them explicitly.
3. Call `executeDevDataWipe` once from a server script context with the
   exact phrase. Verify a fresh launch leaderboard shows no
   7,490m / 176,915 / 65,170 RBL residue.

## Row 317 — Creator Hub monetization (MANUAL creation, code pinned)

`LaunchReadiness.creatorHubChecklist()` lists every catalog item with its
approved `balance.MONETIZATION` price. All `productId` values are 0
placeholders today ("awaiting_creator_hub_creation"); no ID is invented
in code. MANUAL steps for Michael:

1. Create each Game Pass / Developer Product in Creator Hub at exactly
   the catalog price (passes: 2x Rubble 249 with Launch Week 149, VIP
   149, Extra Loadouts 119; products: Starter Pack 59, 2x This Run 25,
   Server Frenzy 129, Emergency Refuel 25; Rubble packs 19/79/249;
   cosmetics inside their §8 bands, all listed by
   `LaunchReadiness.creatorHubChecklist()`).
2. Paste each real ID into `balance.MONETIZATION[...].productId`.
   Until then every shop button resolves through the §8 catalog with
   productId 0 and shows the clean placeholder state (no error prompts).
3. Spot-check one price in-game: `CurrencyFormat.resolveRobuxPrice`
   prefers the live `MarketplaceService:GetProductInfo` price, so a
   Creator Hub price change flows through without a code change.

## Row 318 — Content Maturity Questionnaire (MANUAL submit)

Answers are pinned in `balance.LAUNCH.MATURITY` (asserted by
`LaunchReadiness.maturityOk()`). Submit in Creator Hub:

- Rating: Ages 9+ / Mild.
- Violence: Mild — comic, bloodless destruction of empty structures,
  vehicles and props; no people are targeted or harmed.
- Blood and gore: None. Horror: None.
- Language: None in game content; the only player-entered text
  (loadout names) is server-filtered and charset-limited.
- Gambling: None — no gambling mechanics and no random-item purchases;
  spendable packs grant a known amount of Rubble.
- Purchases: Yes — optional Robux passes, developer products and
  cosmetics (speed, style and convenience only; never track levels,
  tiers or permanent power).
- User-generated content: loadout names only, filtered with
  `TextService:FilterStringAsync` before saving.
- Private communication: None (no chat input exists). Location
  sharing: None.

## Row 319 — Discovery assets (MANUAL upload)

Files already in-repo at the exact dimensions (verified from the PNG
IHDR by the Lune spec); upload them in Creator Hub Discovery:

| Asset | File | Size |
|---|---|---|
| Icon (1:1) | `renders/discovery/final/icon-512.png` | 512x512 |
| Thumbnail 1 — Hero Endless Rocket Run (16:9) | `renders/discovery/final/thumbnail-1-cover.png` | 1920x1080 |
| Thumbnail 2 — 2v2 & FFA Multiplayer Races (16:9) | `renders/discovery/final/thumbnail-2-races.png` | 1920x1080 |

Thumbnail variants 3-4 remain Michael's pick from
`renders/discovery/candidates/` (see `renders/discovery/final/LISTING.md`).

## Row 320 — Experience description (paste-ready)

Canonical copy lives in `balance.LAUNCH.EXPERIENCE_DESCRIPTION` and is
mirrored in `renders/discovery/final/LISTING.md`. It highlights Endless
Rocket Runs, the 4 Upgrade Tracks, 2v2 & FFA Races, the Daily Course,
and the Launch Redeem Codes (LAUNCH 100 Rubble, ROCKET 150 Rubble,
DEMOLISH 250 Rubble — all redeemable in `balance.REDEEM_CODES`).
Paste it into the Creator Hub description field.

## Row 321 — Text filtering and external links (done in code)

- Pure gate: `TextSafety.filterUserText` (charset/length/link block,
  fail-closed) runs inside `GameCore.handleRenameLoadout`.
- Engine pass: `GameServer` runs `TextFilter.filterForBroadcast`
  (`TextService:FilterStringAsync`, PublicChat context, fail-closed)
  on every loadout rename before it reaches GameCore.
- Loadout names are the only free text in the experience; party/lobby
  membership carries no authored names, so there is no other input to
  filter.
- Zero external links: the Lune spec scans every `src/**/*.lua` file
  (except the detector module itself, which lists the banned patterns)
  and asserts no URL or known link host appears anywhere.

## Row 322 — Device stress test (MANUAL device run, budgets in code)

Instrumentation shipped: `FlightController` samples FPS into 1-second
buckets (`LaunchReadiness.newFpsSampler`), echoes the current FPS in
every flight intent, `GameCore` accumulates a per-run perf window
(avg/min/samples), and the server emits a `perf_window` ErrorBreadcrumb
at settle; `FlightController.getFpsSamples()` exposes the raw samples
in Studio. Budgets: `LaunchReadiness.PERF` (600s, locked floor 55 FPS,
4+ racers, 10+ debris-collapse events, themes Suburbia, Main Street,
Construction, Downtown).

MANUAL protocol on a mid/low-tier Android phone: fly one continuous
10-minute session through all four themes with active debris collapses
and a 4+ racer race, then read the `perf_window` breadcrumbs in Creator
Analytics and score them with `LaunchReadiness.evaluateStressTest`
(pass requires every 1s sample at least 55 FPS). The Lune spec proves
the evaluator honestly (locked-58 passes, a 40 FPS dip fails).

## Row 323 — Fresh-account blind playtest (MANUAL account, facts in code)

`LaunchReadiness.PLAYTEST_STEPS` + `evaluateBlindPlaytest(facts)` define
the six verdicts. MANUAL protocol: brand-new account, no briefing,
Run 1 through Run 5, ticking off teaching stretch works, Run 1 affords
Upgrade 1, Starter Pack hidden before Run 3 and offered after,
Emergency Refuel pops on a crash, and a 2v2/FFA bot race plays smoothly
to a real Podium. The SelfTest/Lune mirror recomputes every one of
those facts from a simulated fresh profile so regressions fail CI
before the human run.

## Row 324 — Analytics events (firing in code, browser check MANUAL)

All five AnalyticsService custom events fire from `Telemetry`:
SessionStart (join), RunStart (solo + race starts), RunEnd (settle,
with the `perf_window` breadcrumb beside it), EconomyEvent (upgrades,
CONDEMN, purchases, spectate, respec), and ErrorBreadcrumb before
profile load/save (`ProfileStore`), segment generation and receipt
processing plus the perf window (`GameServer`). The Lune spec calls all
five loggers headlessly and asserts each event is emitted;
`LaunchReadiness.ANALYTICS_EVENTS` is asserted equal to
`Telemetry.EVENT_NAMES` so the registry cannot drift. MANUAL: after
publish, open Creator Analytics → Session Browser and confirm events
appear for a test session.

## Row 325 — Pre-staged live-ops updates (config staged)

`balance.LIVE_OPS_UPDATES` carries the first two updates with week,
theme, description and highlights:

- Update 1 (Week 2) "Skyway Overpass" — volcano/industrial skyway pack:
  `skyway_arch` (authored) + `glass_tunnel` archetypes, Plasma Trail
  and Neon Shatter FX cosmetics (already in the catalog/shop).
- Update 2 (Week 4) "Refinery Blast" — Giant Boss Landmark Core event:
  `fuel_refinery` + `thermal_chimney` archetypes, Magma/Cyber skins,
  Gold skin, Airhorn and Jet audio cosmetics (already in the catalog).

CosmeticShop already badges these items NEW via `isNewLiveOpsItem`.
Deviation to rule on: `glass_tunnel`, `fuel_refinery` and
`thermal_chimney` are staged pack names in config; authoring those
archetypes into `CanyonGenerator.ARCHETYPES` happens when each update
flips (the cosmetics and config are live today).


## FP5 Section 14 (items 334-350) — security + release engineering runbook

Code-side halves are asserted by `tests/v25_security_release.spec.lua`
and the in-engine `checkV25SecurityRelease` SelfTest. MANUAL below is a
Creator Hub click, a live-server session, or post-launch calendar work
that only Michael/the supervisor can perform.

### Item 345 — Thumbnails + icon upload and A/B personalization (MANUAL)

Final assets (dimensions verified by spec):

- Icon 1:1 — `renders/discovery/final/icon-512.png` (512x512)
- Thumbnail 1 16:9 — `renders/discovery/final/thumbnail-1-cover.png` (1920x1080)
- Thumbnail 2 16:9 — `renders/discovery/final/thumbnail-2-races.png` (1920x1080)

MANUAL steps: Creator Hub → the experience → Media: upload the icon and
both thumbnails, set thumbnail 1 as the cover, then enable Thumbnail
Personalization / A-B testing so Roblox serves the higher-CTR cover to
new players. Candidates A/C/B for thumbnails #3/#4 remain Michael's
ruling (GAME.md listing-assets note).

### Item 346 — 15-20s gameplay trailer (post-ship capture)

Shot list (record from the published v2.5 place, phone or Studio):

1. Open-air canyon launch + teaching glass smash (0-5s)
2. Downtown 5X Chain collapse with core burst (5-10s)
3. 3D Hub podium / rocket pads flex (10-15s)
4. 2v2 Race finish arch + podium celebration (15-20s)

Upload as the experience video in Creator Hub → Media. Blocked in the
builder sandbox: no live client/device capture exists there; this
records after the final pass ships, per the item text.

### Item 347 — Experience description (live in balance.LAUNCH)

`balance.LAUNCH.EXPERIENCE_DESCRIPTION` now uses scannable emoji
bullets, the launch codes (LAUNCH / ROCKET / DEMOLISH) and the
"Join Railside Studio for +10% Rubble!" callout. The +10% group bonus
is implemented in RunCore/GameCore settle (verified members via the
GroupService claim path set `GroupPerkClaimed`); it activates for real
players once `balance.RETENTION_FP5.GROUP_PERK.GROUP_ID` is set to the
real Railside Studio group id at Creator Hub setup. MANUAL: paste the
description into Creator Hub → Description at the flip and confirm the
group id.

### Item 348 — Maturity questionnaire + device compatibility (MANUAL verify)

Pinned in code: `balance.LAUNCH.MATURITY` (Ages 9+ / Mild answers,
asserted by `LaunchReadiness.maturityOk()`) and
`LaunchReadiness.DEVICE_COMPATIBILITY` = Phone, Tablet, Desktop,
Console (`deviceCompatibilityOk()`). MANUAL: in Creator Hub confirm
the Maturity Questionnaire answers match the pinned text and all four
device classes are checked/active before flipping Public.

### Item 349 — Live 4-player stress test (MANUAL session)

Evaluator + budgets are pinned (`LaunchReadiness.evaluateStressTest`:
600s, 55+ FPS locked, 4+ racers, 10+ debris collapses, 4 themes).
MANUAL: private server with Michael + 3 alt/friend accounts, fly a 2v2
Race simultaneously, verify shared first-hit destruction, per-player
fuel cells, podium display and network smoothness, then record the
facts the evaluator consumes. Headless builder sessions cannot stand
in for four live clients.

### Item 350 — Day-1 / Day-3 / Day-7 analytics review rhythm

Pinned in `LaunchReadiness.ANALYTICS_REVIEW_CADENCE` /
`RETENTION_TARGETS` (median session 10-13m, D1 at least 10%, D7 at
least 3%, Run 1 to Run 2 conversion at least 50%):

- Day 1: median session minutes + Run1-to-Run2 conversion.
- Day 3: D1 retention + run-end reason distribution vs the
  45/40/15 Fuel/Hull/Ground target (`Telemetry.meetsReasonTargets`).
- Day 7: D7 retention + median session + ship the pre-staged Week 2
  update (`balance.LIVE_OPS_UPDATES[1]`, Skyway Overpass) on schedule.

MANUAL: calendar the three reviews from the Public flip date and log
each verdict in GAME.md.
