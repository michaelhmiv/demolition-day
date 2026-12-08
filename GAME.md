# Demolition Day — Build Status & Verification Log

**Experience:** Demolition Day (Railside Studio, **Private**)
**Universe ID:** `10781248815`
**Root Place ID:** `93527447120514` (resolved via Open Cloud `GET /cloud/v2/universes/10781248815`)
**Published Place Version:** **v3** (published 2026-12-08 via Open Cloud `custom.roblox-open-cloud`)
**Playtest Link (Private):** `https://www.roblox.com/games/93527447120514`
**Contract:** [BRIEF.md](BRIEF.md) · [AGY_TASK.md](AGY_TASK.md)

> **Evidence honesty note:** All Lune, static, and Open Cloud Luau Execution SelfTest results below are **STATICALLY CHECKED / EXECUTED** grade per the category taxonomy. **Michael's phone playtest is the only visual, feel, and fun verdict** — this build has **not** been playtested on a device yet.

---

## Verification Evidence Summary

| Check | Evidence Level | Result |
|---|---|---|
| StyLua format check (`src`, `tests`, `ci`) | **statically checked** | PASS (0 diffs) |
| Selene lint (`src`, `tests`, `ci`) | **statically checked** | PASS (0 errors, 0 warnings) |
| Persistence checklist (`BindToClose`, no unreasoned `SetAsync`) | **statically checked** | PASS |
| `luau-lsp analyze` (`--platform roblox`, strict) | **statically checked** | PASS (0 diagnostics) |
| Lune unit specs (`lune run tests/run_tests`) | **executed (Lune)** | PASS (**39 passed, 0 failed**) |
| Economy balance calculator (`lune run tests/balance`) | **executed (Lune)** | PASS (first upgrade **28s** < 60s; Main Street unlock **224s** <= 600s) |
| Rojo build + `deserializePlace` structure & CFrame assertions (`lune run tests/build_structure`) | **statically checked** | PASS (**47/47 assertions**: 19 scripts/modules, 14 remotes, 13 CFrame positions, **0 parts at origin**) |
| Open Cloud publish (`build.rbxl` -> Universe `10781248815` / Place `93527447120514`) | **executed (Open Cloud)** | PASS (HTTP 200, **versionNumber: 3**) |
| Stage 2 In-Engine SelfTest (`ci/run-selftest.lua`, version-pinned v3) | **executed (Open Cloud Luau Execution)** | PASS (`state: COMPLETE`, **6 passed, 0 failed**, real DataStore round-trip included; task `bb0186d4-712c-446e-b763-a02cd53faf4e`) |
| Observability `filter-options` (`universe:read`) | **executed (Open Cloud)** | PASS (HTTP 200; server regions returned, no crashes) |
| Place Thumbnail API (`thumbnails.roblox.com/v1/places/gameicons`) | **executed (HTTP)** | PASS (`state: Completed`, TN3) |
| `ror` headless render look-check | **unverified (env)** | No Vulkan ICD (`/usr/share/vulkan/icd.d/`) on this headless VM; mitigated by 13 exact CFrame position assertions + 0-origin-parts check in `build_structure.lua` + baked `ThumbnailCamera` |
| Multi-server DataStore rate-limit contention | **prepared-not-run** | Single-server task session by definition (BRIEF §6.12) |
| Phone playtest (aim feel, preview arc, collapse satisfaction, low-end smoothness, fresh-account first shot) | **unverified (owner gate)** | Awaits Michael's phone playtest on Private Place `93527447120514` v3 |

---

## Pre-Public Gates (Owner Action Required Before Going Public)

1. **Test-data segregation / wipe:** Per Michael's 2026-12-08 single-universe ruling, Stage 2 SelfTest ran against Universe `10781248815` while Private (throwaway `SelfTest_<guid>` key cleaned up after round-trip). Before flipping Public, wipe/segregate SelfTest residue from DataStores and revisit the single-universe ruling.
2. **Content maturity questionnaire:** Open Cloud currently reports `ageRating: "AGE_RATING_13_PLUS"` on Universe `10781248815`. Update Creator Hub content-maturity answers to match BRIEF.md §2 (**Ages 9+ / Mild**: comic, bloodless destruction of empty structures).
3. **CI repository secrets & variables:** Set `ROBLOX_API_KEY` (secret) and `ROBLOX_UNIVERSE_ID=10781248815`, `ROBLOX_PLACE_ID=93527447120514`, `ROBLOX_TEST_UNIVERSE_ID=10781248815`, `ROBLOX_TEST_PLACE_ID=93527447120514` (vars) in GitHub Actions.
4. **Monetization products/passes in Creator Hub:** Create the BRIEF.md §8 items at exact briefed prices (2x Rubble 149 R$, VIP 149 R$, Skins 49–299 R$, Trails 49–199 R$, Rubble Packs 9–299 R$; **never launcher or projectile tiers**) and fill their numeric `productId`s in `src/shared/BalanceConfig.lua`.
5. **Discovery assets & sign-off:** Icon + thumbnail variants (§11) approved by Michael before going Public.
6. **Fresh-account phone playtest:** Michael's playtest verdict (§9D.11).

---

## Slice-by-Slice Changelog

### Slice 0 — Setup & Toolchain Verification (COMPLETE)
- Resolved Root Place ID **`93527447120514`** for Universe `10781248815` via `GET /cloud/v2/universes/10781248815`.
- Renamed project from `roblox-pipeline` to `demolition-day` in `default.project.json`, `wally.toml`, `ServerBootstrap.server.lua`, and `ClientBootstrap.client.lua`.
- Verified pinned toolchain (`rojo 7.7.1`, `lune 0.11.2`, `stylua 2.6.0`, `selene 0.33.0`, `luau-lsp 1.70.1` + `globalTypes.d.luau`).

### Slice 1 — Pure Core, Economy, Generator, Profile & Lune Specs (COMPLETE)
- Added `src/shared/BalanceConfig.lua`: single server-read tunable config table containing all `[PROPOSAL]` starting values — 7-tier Projectile track (Pebble → Lava Boulder), 8-tier Launcher track (Hand Slingshot → Space Cannon), 4 districts (Suburbia, Main Street, Construction Site, Downtown) + 3 Landmark jackpots, 4 materials (glass/wood/stone/steel), 66%/33% crack thresholds, 25/50/75/95% milestones, distance Rubble stream, CONDEMN (+25%/level), Tower of the Day rewards, physics floors (150 awake parts, min panel 2.0 studs, 6s debris lifetime), §8 monetization catalog (zero power items), and redeem codes.
- Added `src/shared/Economy.lua`: two-track bottleneck power band (`weaker^0.65 * stronger^0.35`), shot payout math, all-or-nothing `trySpend`, district unlocks, CONDEMN prestige reset, redeem codes, NaN/inf sanitizers.
- Added `src/shared/DamageModel.lua`: impulse threshold per material (resting contact = 0), massClass gating (stats gate content, aim gates yield), 66%/33% crack states, load-bearing support collapse cascade.
- Added `src/shared/FieldGenerator.lua`: deterministic seed PRNG, power-band mass budget (`1.5x–2.5x`), designed first-shot all-wood tutorial house, panel-kit construction with guaranteed load-bearing support paths, Tower of the Day shared UTC date seed, progressive unanchor batches.
- Updated `src/server/Data/ProfileCore.lua` to schema v2 (v0→v1→v2 migration, `repair()` sanitizer, full Demolition Day profile schema).
- Added Lune specs (`tests/economy.spec.lua`, `tests/damage_model.spec.lua`, `tests/field_generator.spec.lua`, updated `tests/profile_core.spec.lua`) and `tests/balance.lua` (§9C calculator).

### Slice 2 — World, Hub, 10 Instanced Lanes & CFrame Discipline (COMPLETE)
- Authored `default.project.json` with Shared Hub (`HubFloor`, `SpawnLocation`, Projectile & Launcher Shop kiosks/pads, `CondemnPlaza` + arch, `LeaderboardWall`, `DailyTowerBoard`, `DistrictOverlook`, 10 `LauncherDisplays` pedestals), 10 physically separated instanced lanes (`Lane_1`..`Lane_10` spaced 120 studs apart with `LauncherPad`, curbs, and 6 downrange distance markers), `ThumbnailCamera`, `MaterialService` (`Use2022Materials = true`), daytime `Lighting`, and all 14 `ReplicatedStorage/Remotes`.
- **CFrame lesson enforced:** every Part/SpawnLocation transform authored as `"CFrame"`, never `"Position"`.
- Added `src/shared/LaneLayout.lua` and `src/server/FieldBuilder.lua` (anchored spawn, crack-state visuals, Heartbeat progressive unanchoring capped at 150 awake parts, Debris lifetimes).
- Extended `tests/build_structure.lua` with 47 assertions including 13 exact CFrame coordinate checks and a zero-origin-parts sweep.

### Slice 3 — Server Mechanics, Hardened Remotes, Observability & Client UI (COMPLETE)
- Added `src/shared/Telemetry.lua` implementing all 5 §6.13 AnalyticsService custom events (`SessionStart`, `ShotStart`, `ShotEnd`, `EconomyEvent`, `ErrorBreadcrumb`).
- Added `src/shared/GameCore.lua` (pure server state machine + validators hardened against `valid`, `wrong-type`, `nan`, `burst`, `yield-race`, `respawn-stale`, `leave-cleanup`, `two-players`, `targeted-delivery`, replay=0, and impulse clamping).
- Added `src/server/GameServer.lua` wiring Players, ProfileStore, all 14 remotes, Heartbeat progressive unanchoring, Hub launcher displays + Condemn aura, throttled `OrderedDataStore` leaderboards (`UpdateAsync` only), and MarketplaceService §8 hooks.
- Added `src/client/AimController.lua` (drag-and-release touch/mouse parity, first-third trajectory preview dots, cancel zone, Shape B flight + roll-out, camera ride, floating Rubble popups) and `src/client/HudController.lua` (phone-first ≥48px targets, during-shot 3-item HUD: Destruction %, Rubble, Combo; milestone toasts; shot summary; two-track upgrade shop; districts; CONDEMN; Daily Tower; codes; §8 shop).
- Wired `ServerBootstrap.server.lua` and `ClientBootstrap.client.lua`; added `tests/abuse_matrix.spec.lua` (39/39 Lune specs passing).

### Slice 4 — SelfTest Suite, Publish & Open Cloud Verification (COMPLETE)
- Added `src/server/DemolitionSelfTest.lua` covering §9B.3 (core loop), §9B.4 (abuse matrix), §9B.5 (payout integrity + CONDEMN), and §9B.6 (physics budget + live `FieldBuilder` progressive unanchoring).
- Extended `src/server/Data/ProfileRoundTripSelfTest.lua` (§9B.7) to round-trip Rubble, tiers, CondemnLevel, and BestDistance through the real DataStore.
- Registered all checks in `ci/run-selftest.lua` and `ServerBootstrap.server.lua`.
- Published `build.rbxl` as **version 3** of Place `93527447120514` (Universe `10781248815`, Private), executed version-pinned Open Cloud Luau Execution SelfTest (`COMPLETE`, **6 passed, 0 failed**), and verified Observability (`filter-options` HTTP 200) and Place Thumbnail (`Completed`).
