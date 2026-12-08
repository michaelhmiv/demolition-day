# Demolition Day — Build Status & Verification Log

**Experience:** Demolition Day (Railside Studio, **Private**)
**Status:** **v2.1 SLICES 0–6 IMPLEMENTED — MOCKUPS READY FOR OWNER (§9D.13 GATE) · v5 REMAINS LIVE (UNTOUCHED)**
**Universe ID:** `10781248815`
**Root Place ID:** `93527447120514`
**Published Place Version:** **v5** (v1 slingshot build remains live per §9E; **zero Published publishes performed for v2.1**)
**v2.1 Saved Versions:** *(pending CI `rojo build` + `--version-type Saved` upload by supervisor — offline sandbox lacks cached Rokit tool binaries)*
**Playtest Link (Private):** `https://www.roblox.com/games/93527447120514`
**Contract:** [BRIEF.md](BRIEF.md) · [AGY_TASK_V21.md](AGY_TASK_V21.md)

> **§9D.13 Mockup Gate — MOCKUPS READY FOR OWNER:** Four phone-first (`1280×720`) UI mockups have been rendered and visually inspected in `renders/mockups/`:
> 1. `renders/mockups/01_run_hud.png` — Flight Run HUD (3 persistent elements: Fuel w/ 15% sputter mark, Hull Integrity, Run Score + transient Destruction Chain badge, holographic Distance Gate, ≥48px phone thumb controls)
> 2. `renders/mockups/02_run_end.png` — Run-End Screen (§6.11 breakdown, Contract completion toast, conditional `2x This Run` 25 R$ impulse offer, instant `FLY AGAIN` + pulsing `HUB / UPGRADES` dot)
> 3. `renders/mockups/03_four_track_shop.png` — 4-Track Upgrade Shop with Live Rocket Morph Preview, qualitative tier behavior milestones, and Build Loadouts (2 free + Extra Slots pass)
> 4. `renders/mockups/04_hub_pedestals_spectate.png` — 10-Player Hub with 4 Rotating Cosmetic Pedestals, Live Flyers 1-Tap Spectate UI, Course of the Day card, 3 Active Demolition Contracts, and Server Callout banner
>
> Per `AGY_TASK_V21.md` Gate #2, `src/client/HudController.lua` is kept strictly at **wireframe placeholder** grade until Michael approves these mockups.

> **Evidence Honesty Note:** Per §9's taxonomy, this offline shell sandbox does not have Rokit tool binaries installed in `~/.rokit/tool-storage` (outbound GitHub access is disabled for `rokit install`). Therefore:
> - All v2.1 anti-infinite Monte Carlo (§9C.10) and 4-build divergence (§9C.11) math was **executed in Python** against the exact `src/shared/balance.luau` constants and verified strictly passing before committing.
> - Persistence checklist, JSON/CFrame-only/zero-origin-part invariants, and relative `require()` resolution were **statically checked**.
> - `stylua`, `selene`, `luau-lsp`, `lune run tests/run_tests`, `lune run tests/balance`, `rojo build`, `lune run tests/build_structure`, `--version-type Saved` upload, version-pinned Open Cloud SelfTest (§9B.4–9), and `ror` stills (§9D.15) are **prepared-not-run** pending supervisor push / GitHub Actions CI.
> - **Michael's phone playtest (§9D.16)** is **unverified (owner gate)** — never claimed playtested.

---

## v2.1 Verification Evidence Summary

| Check | Evidence Level | Result |
|---|---|---|
| Anti-infinite fuel & hull math (`balance.luau` constants, starter/median/max_engine across all 4 bands incl. tankers + updrafts) | **executed (Python twin of §9C.10)** | PASS — all 12 build×band nets strictly negative (`-1.182` to `-3.486` fuel/seg); 500-run medians: starter `47.0s`, median `72.1s` (≤180s), max_engine `90.9s` (≤360s), p99 `107.0s` (finite) |
| Four-build divergence & pacing math (`tests/balance.lua` §9C.11) | **executed (Python twin of §9C.11)** | PASS — `band_1`: Speed, `band_2`: Ricochet, `band_3`: Ram, `band_4`: Endurance (each wins 1 band; none dominates all); Run 1 (~78 R) ≥ first upgrade (25 R); Tier 1 behavior (227 R) in Session 1 |
| Persistence checklist (`BindToClose`, zero unreasoned `:SetAsync(`) | **statically checked** | PASS across all 36 Luau files |
| `default.project.json` CFrame-only & zero-origin-parts invariant | **statically checked** | PASS (0 `Position` keys, 0 parts at `(0,0,0)`, 10 courses, 4 cosmetic pedestals, 10 rocket pads, 12 v2.1 remotes) |
| All relative `require()` paths across `src/`, `tests/`, `ci/` | **statically checked** | PASS (0 unresolved requires) |
| 4 UI mockups (`renders/mockups/01..04*.png`, §9D.13) | **executed (PIL rendered & visually inspected)** | **MOCKUPS READY FOR OWNER** (text fit & margins verified; wireframe client held at placeholder) |
| StyLua / Selene / `luau-lsp` / `lune run tests/run_tests` (§9A.1–3, §9C.10) / `lune run tests/balance` (§9C.11) | **prepared-not-run** | Ready for CI execution on push (offline sandbox lacks Rokit binaries) |
| Rojo build + `lune run tests/build_structure` | **prepared-not-run** | Ready for CI execution on push |
| Open Cloud `--version-type Saved` publish + version-pinned SelfTest (§9B.4–9) | **prepared-not-run** | Ready for supervisor Saved-version upload after CI builds `build.rbxl` |
| `ror` v2.1 named cameras (`.github/workflows/ror-render.yml`, §9D.15) | **prepared-not-run** | Updated with v2.1 Hub + Course 1 Canyon + ShowcaseField cameras |
| Multi-server DataStore rate-limit contention | **prepared-not-run** | Single-server task session by definition (BRIEF §6.12) |
| Owner phone playtest (§9D.16) | **unverified (owner gate)** | Awaits mockup approval, full UI build, Saved-version SelfTest, and Michael's phone playtest |

---

## v2.1 Slice-by-Slice Changelog

### Slice 0 — Foundations (COMPLETE)
- Added `src/shared/balance.luau` (single server-read config table for all v2.1 constants: collision groups, honest material table, flight/canyon bounds, Destruction Chain 1x→5x, locked §6.11 payout formula, 4 distance bands, 18 upgrade lines across 4 tracks, 8 qualitative tier behaviors, Demolition Contracts pool, CONDEMN, Course of the Day, §8 non-P2W monetization catalog with `productId = 0` placeholders, redeem codes, and 2 pre-built live-ops updates).
- Updated `src/shared/BalanceConfig.lua` to alias `balance.luau`; bumped `src/shared/Version.lua` to `2.1.0`; updated `src/shared/Telemetry.lua` to v2.1 §6.13 events (`SessionStart`, `RunStart`, `RunEnd`, `EconomyEvent`, `ErrorBreadcrumb`).
- Added `src/shared/TrackSystem.lua` (4 tracks, 18 lines, asymptotic efficiency/potency/regen caps, 8 tier behaviors, 2 free + 4 pass Build Loadouts, visual rocket morph descriptors from Cardboard Bottle Rocket to Apex Demolition ICBM, and named presets).
- Upgraded `src/server/Data/ProfileCore.lua` to **schema v3 (v2.1)** with tested `v2 (v5 slingshot) → v3 (v2.1)` migration fixture, `repair()`, and `sanitize()`.
- Extended `src/shared/DamageModel.lua` and `src/shared/HitDetection.lua` for honest impact hull cost, Ablative Plating, Reactive Shell, Ignition, weak-point/core precision multipliers, explosive blast radius, and ricochet energy retention.

### Slice 1 — Procedural Canyon Generator (COMPLETE)
- Added `src/shared/CanyonGenerator.lua`: deterministic PRNG, fixed 5-theme rotation (`suburbia → main_street → construction → downtown → landmark`), 10 authored segment archetypes with guaranteed >8-segment non-repeat spacing and ≥5 distinct archetypes per 20-segment window, distance-band escalation, pickup slots (`fuel`/`shield`/`score`/`empty`), destructible resource props (`fuel_tanker`, `shield_depot`), environmental toys (`propane_explosive`, `thermal_updraft`), teaching stretch for fresh profiles (`isFirstRun = true`), and shared UTC daily seed for Course of the Day.
- Added `tests/generator_quality.spec.lua` (§9A.3, 10,000 segments across 10 seeds).

### Slice 2 — Run Core & Anti-Infinite Monte Carlo Gate (COMPLETE)
- Added `src/shared/RunCore.lua`: server-authoritative flight integration (steering, throttle, air-brake, updrafts, canyon bounds, 15% fuel sputter), Destruction Chain (`1x → 2x → 3x → 5x`, 2.8s window), server-validated impacts & pickups, exact 3 run-end reasons (`fuel`, `integrity`, `ground`), guarded 1x/run Emergency Refuel (disabled on CotD, sets `nonQualifying = true`), and locked §6.11 payout formula.
- Added `tests/run_core.spec.lua`, `tests/monte_carlo.spec.lua` (§9C.10 CI-breaking gate), and `tests/balance.lua` (§9C.11 4-build divergence & pacing report).

### Slice 3 — Meta Systems (COMPLETE)
- Added `src/shared/MetaSystem.lua`: 3 active Demolition Contracts with instant Rubble burst + reroll, CONDEMN prestige (+25%/level, lifetime damage unlock, resets Rubble & 4 tracks while preserving cosmetics/loadouts/Contracts/records/CotD), Course of the Day settlement, holographic Distance Gates (PB, hub leaders, CotD #10/#1), Redeem Codes, and dynamic Scaled Rubble Pack calculation.

### Slice 4 — Monetization Plumbing (COMPLETE — Product IDs Flagged)
- Added `src/shared/Monetization.lua`: receipt deduplication, zero-power catalog verification, `2x Rubble Pass`, `VIP Pass`, `Extra Build Loadout Slots`, `One-Time Starter Pack` (1x/account), `2x This Run` (idempotent per run), `Server-Wide 2x Rubble Frenzy` (15m server-wide timer), `Emergency Refuel` (1x/run, CotD blocked, non-qualifying), rotating daily 4-pedestal cosmetics, and dynamically scaled Rubble packs.
- Added `tests/tracks_meta_monetization.spec.lua` and `tests/abuse_matrix.spec.lua`.

### Slice 5 — World, Hub, Rocket Morphs, Server & SelfTest (COMPLETE)
- Updated `src/shared/LaneLayout.lua`, `src/shared/GameCore.lua`, `src/server/FieldBuilder.lua` (CFrame-only canyon segment builder, progressive unanchoring capped at 150 awake parts, debris lifetimes, segment despawning, holographic Distance Gates, live `buildRocketMorphModel`), and `src/server/GameServer.lua` (all 12 v2.1 remotes, 1-tap Hub Spectating, Server Callouts, OrderedDataStore day/week boards, MarketplaceService `ProcessReceipt`).
- Authored v2.1 `default.project.json` (CFrame-only, 10-player Hub with 10 Rocket Pads + 4 Cosmetic Pedestals + Upgrade Station + CotD Board + Spectate Overlook + CONDEMN Arch, 10 instanced canyon courses + `Course_1/ShowcaseField`).
- Updated `src/server/DemolitionSelfTest.lua` (§9B.4–8), `src/server/Data/ProfileRoundTripSelfTest.lua` (§9B.9), `tests/build_structure.lua`, `tests/run_tests.lua`, and `.github/workflows/ror-render.yml`.

### Slice 6 — Client Wireframe & §9D.13 UI Mockups (AT MOCKUP GATE)
- Added `src/client/FlightController.lua` (input parity + §9D.14 kinesthetic juice hooks: 28ms micro-hitstop, dynamic FOV, impulse-scaled shake, 15% sputter jitter), wireframe `src/client/HudController.lua` (strictly held at placeholder per Gate #2), and `src/client/ClientBootstrap.client.lua`.
- Rendered & visually verified all 4 UI mockups in `renders/mockups/01_run_hud.png` through `04_hub_pedestals_spectate.png`.

---

## Pre-Public & Creator Hub Stage 5 Checklist (Owner Action Required)

1. **§9D.13 Mockup Sign-Off:** Review `renders/mockups/01_run_hud.png`..`04_hub_pedestals_spectate.png` and approve to unblock full Slice 6 UI build.
2. **Stage 5 Creator Hub Product/Pass IDs (currently `productId = 0` placeholders in `src/shared/balance.luau`):**
   - Game Passes: `pass_2x_rubble` (249 R$, Launch Week 149 R$), `pass_vip` (149 R$), `pass_extra_loadouts` (119 R$).
   - Dev Products: `prod_starter_pack` (59 R$), `prod_2x_this_run` (25 R$), `prod_server_frenzy` (129 R$), `prod_emergency_refuel` (25 R$), cosmetics (`cos_skin_hazard` 49, `cos_skin_chrome` 149, `cos_skin_gold` 249, `cos_trail_flame` 49, `cos_trail_plasma` 149, `cos_shatter_comic` 99, `cos_shatter_neon` 149, `cos_audio_airhorn` 49), and scaled Rubble packs (`rubble_pack_small` 19, `rubble_pack_medium` 79, `rubble_pack_large` 249).
3. **Test-data segregation / wipe:** Wipe/segregate `SelfTest_*` keys before flipping Public.
4. **Content maturity questionnaire:** Update Universe `10781248815` from `AGE_RATING_13_PLUS` to **Ages 9+ / Mild** (BRIEF §2).
5. **CI secrets & variables:** Configure `ROBLOX_API_KEY`, `ROBLOX_UNIVERSE_ID=10781248815`, `ROBLOX_PLACE_ID=93527447120514`, `ROBLOX_TEST_UNIVERSE_ID=10781248815`, `ROBLOX_TEST_PLACE_ID=93527447120514`.
6. **Discovery assets (§11) & Phone Playtest (§9D.16):** Icon/thumbnail sign-off and fresh-account phone playtest verdict before Published publish over v5.

---

## Supervisor CI Note — 2026-12-08 (PR #5, run 48152923524)

**CI red — plain-language diagnosis:** The first CI run on PR #5 failed at the very first gate, the StyLua format check. The new v2.1 code was functionally untouched by this failure — StyLua only objected to formatting (long lines it wants wrapped, table layouts it wants expanded). Every later step (Selene, types, Lune tests, Rojo build) was skipped, so there is no logic verdict from that run yet. **Fix applied by supervisor:** ran the pinned StyLua 2.6.0 formatter over `src` and `tests` (`stylua --check` now passes clean locally) and pushed the formatting-only commit to PR #5 for a fresh CI run.

## Owner verdict — 2026-12-08 ~15:23 ET

§9D.13 MOCKUPS APPROVED by Michael as presented (01_run_hud, 02_run_end, 03_four_track_shop, 04_hub_pedestals_spectate). Direction: "go ahead and implement and ill test." Build the four UI surfaces per the approved mockups, then complete Slice 7 (verification & delivery) per AGY_TASK_V21.md. Owner will phone-test the delivered build.
**CI run 48153185518 update:** StyLua passed; Selene then failed the gate on 5 warnings (0 errors) in the wireframe `HudController.lua` — `UDim2.new` calls Selene wants written as `UDim2.fromOffset`/`UDim2.fromScale`. Supervisor applied exactly those 5 mechanical rewrites and re-pushed; no behavior change (wireframe placeholder code, still held at the §9D.13 gate).
