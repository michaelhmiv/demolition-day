# Demolition Day — Build Status & Verification Log

**Experience:** Demolition Day (Railside Studio, **Private**)
**Status:** **PUBLISHED — round 2 (v5 live, SelfTest 7/7 passed on the v5-pinned task, `ror` renders completed & fixes visually verified)**
**Universe ID:** `10781248815`
**Root Place ID:** `93527447120514` (resolved via Open Cloud `GET /cloud/v2/universes/10781248815`)
**Published Place Version:** **v5** (round 2 physics fix published as v4 via PR #2; render-review layout polish followed as PR #3 and was re-published as v5, SelfTest re-run v5-pinned 7/7, `ror` stills re-rendered and the fixes visually verified by the supervisor)
**Playtest Link (Private):** `https://www.roblox.com/games/93527447120514`
**Contract:** [BRIEF.md](BRIEF.md) · [AGY_TASK.md](AGY_TASK.md) · [AGY_TASK_ROUND2.md](AGY_TASK_ROUND2.md)

> **Evidence honesty note:** All Lune, static, and Open Cloud Luau Execution SelfTest results below are **STATICALLY CHECKED / EXECUTED** grade per the category taxonomy. **Michael's phone playtest is the only visual, feel, and fun verdict** — round 2 v5 is published and ready for phone playtest (not yet phone-playtested).

---

## Round 2 — Physics Reaction Fix & `ror` Render Workflow (**PUBLISHED v5 — SelfTest 7/7, `ror` renders complete & verified**)

### Owner Playtest Defect (v3 on phone)
> "The physics aren't very good — like I was shooting through glass, etc., and there was no reaction."

### Root Causes Found (Verified in Shipped v3 Code)
1. **Un-swept center-distance hit detection + non-colliding kinematic ball (`src/client/AimController.lua`):** The projectile was `Anchored = true, CanCollide = false` with no `CollisionGroup`, and tested hits via `dist = (child.Position - pos).Magnitude <= projDef.radius + child.Size.Magnitude * 0.35`. On a 30fps phone (`dt` up to `0.05s`), a projectile at `58–350` studs/s moves `2.9–17.5` studs/frame — tunneling cleanly past `2`-stud-thick glass walls without ever landing inside `hitRadius`. Even at slow speeds, shots through the left/right edges of wide panels (`10×8×2`, `14×4×2`, `16×2.2×12`) exceeded `hitRadius` and ghosted straight through.
2. **Zero deflection/bounce on non-breaking hits (`src/client/AimController.lua`):** Even when a hit did register, `AimController` unconditionally applied `vel *= 0.82` and kept flying through unbroken panels (e.g. Pebble passing straight through Stone or partially damaged Wood).
3. **Glass threshold & crack visibility (`src/shared/BalanceConfig.lua`, `src/shared/DamageModel.lua`):** Glass had `impulseThreshold = 12` and `baseHealth = 25` with no brittle-shatter rule. A partial-draw or rolling Pebble (`impulse ~ 14–20`) dealt only `2–8` damage, leaving `health / maxHealth > 0.66` (`crackState` stayed `0`), so `crackedChanges` was empty and **nothing visibly happened**.
4. **No `PhysicsService` collision groups, no glass shatter visual, and zero knockback velocity (`src/server/FieldBuilder.lua`):** `FieldBuilder` never registered or assigned `Projectile` / `Structure` / `Debris` collision groups; broken glass unanchored as an intact translucent rectangle; and `stepProgressiveUnanchor` unanchored broken parts with zero `AssemblyLinearVelocity` / `AssemblyAngularVelocity`.

### What Changed (Round 2)
- **`src/shared/BalanceConfig.lua`:** Added explicit `COLLISION_GROUPS` (`Projectile`, `Structure`, `Debris`, `Default`), `COLLISION_MATRIX`, and `groupsCollide()`. Updated `MATERIALS` with `brittleShatter`, `breakDamping`, and `bounceRestitution`; lowered `glass.impulseThreshold` to `4` (`brittleShatter = true`) and `wood.impulseThreshold` to `14` while keeping `stone` (`minMassClass = 3`, `impulseThreshold = 105`) and `steel` (`minMassClass = 5`, `impulseThreshold = 320`) resistant.
- **`src/shared/DamageModel.lua`:** Added pure `DamageModel.evaluateReaction()` returning `"shatter" | "break" | "crack" | "deflect"`, guaranteed immediate shatter on valid glass hits above threshold, and included `reaction`, `materialId`, and `remainingHealth` in `ImpactOutcome` (server-authoritative payouts & impulse clamping unchanged per BRIEF §7.2).
- **`src/shared/HitDetection.lua` (new):** Pure swept sphere-vs-AABB (`sweepSphereAABB`, `sweepField`) and `resolveVelocity` module shared by client, Lune specs, and SelfTest. Prevents tunneling through 2-stud panels and reflects velocity off surface normals on `"crack"` / `"deflect"` so projectiles never pass through unbroken parts.
- **`src/server/FieldBuilder.lua`:** Added `ensureCollisionGroups()` (`PhysicsService`), set `CanCollide = true`, `CanQuery = true`, `CanTouch = true`, `CollisionGroup = "Structure"`, and `Health`/`MaxHealth` attributes on every generated structure part. Added high-contrast `SelectionBox` stress outlines at 66% (`crackState=1`) and 33% (`crackState=2`), immediate glass shatter hide/cleanup on break, and real `AssemblyLinearVelocity` + `AssemblyAngularVelocity` knockback when progressively unanchoring broken wood/stone/steel parts.
- **`src/shared/GameCore.lua` & `src/server/GameServer.lua`:** Registered collision groups on server startup, validated optional `hitDir` on `ReportImpact`, and propagated `reaction`, `remainingHealth`, and `hitDir` into `FieldBuilder.applyCrackState` and `ImpactResolved`.
- **`src/client/AimController.lua` & `src/client/ClientBootstrap.client.lua`:** Replaced center-distance check with swept `HitDetection.sweepField` + `Workspace:Spherecast` along `[prevPos, pos]`, assigned `ball.CollisionGroup = "Projectile"`, snapped & deflected the projectile off surface normals on `"crack"` / `"deflect"` hits (never passing through!), and added distinct client-side VFX (cyan-white flying glass shards on shatter, wood/stone/steel chunks on break, chips on crack, bright sparks on deflect, and cascade pops on `ImpactResolved`).
- **`default.project.json`:** Added a 9-part pre-shot `ActiveField` in `Workspace/Lanes/Lane_1` (Glass, Wood, Stone panels authored with `CFrame`, `CanCollide = true`, `CanQuery = true`, `CollisionGroup = "Structure"`; cleared & replaced by procedural fields when a player claims Lane 1) for both `build_structure.lua` collision assertions and `ror` pre-shot renders.
- **Tests & SelfTest:** Extended `tests/damage_model.spec.lua` (full per-material threshold table + glass shatter + wood crack→break + stone/steel deflect + swept tunneling & edge-hit specs), `tests/build_structure.lua` (verifies `HitDetection` module + collision matrix + every structure part's `CanCollide`, `CanQuery`, and `CollisionGroup` interaction with `Projectile`), and `src/server/DemolitionSelfTest.lua` (5th logic-level check `checkHitRegistrationAndReactions` — no fake physics stepping).
- **Render workflow (`.github/workflows/ror-render.yml`):** Added `workflow_dispatch` GitHub Actions workflow using Mesa Lavapipe (`mesa-vulkan-drivers`), pinned & SHA256-verified `ror` v0.22.0 (`ae638ebf...`) + `rur` v0.23.0 (`bf436a19...`), rendering 3 named cameras (`hub-overview`, `lane-closeup`, `field-preshot`) and uploading stills + `summary.json` + logs as the `ror-renders` artifact.

### Render Review (`renders/` — `ror` v0.22.0 / Mesa Lavapipe)
- **`renders/hub-overview.png`:** Hub framing, scale, spawn pad, kiosks, Condemn plaza/arch, boards, and background lanes all read clearly with zero parts at origin. **Defect seen:** `ProjectileShopPad` (left orange Neon, `18×1×18` at `Z=0`) and `LauncherShopPad` (right cyan Neon, `18×1×18` at `Z=0`) overlapped and clipped directly into the 4 outermost `LauncherDisplays` pedestals (`Pedestal_1`, `Pedestal_2`, `Pedestal_9`, `Pedestal_10` at `Z=10`). **Fix:** Resized both shop pads in `default.project.json` to `16×1×12` at `Z=-3` (`Z=[-9, +3]`, flush with kiosks and leaving a 4-stud walkway before the pedestals).
- **`renders/lane-closeup.png`:** Lane width, curbs, yellow `LauncherPad`, and downrange yard markers read cleanly. **Defect seen:** The white `Neon` `Marker_50` strip (`Z=-215`) sliced directly through the base of the pre-shot `ActiveField` structure (`Z=-213`), causing bright neon bloom/z-fighting through the lower glass and wood walls. **Fix:** Switched all 60 lane distance markers (`Marker_50..Marker_450` across `Lane_1..Lane_10`) from `Neon` to `SmoothPlastic` (crisp painted yard lines with no neon bleed into procedural or pre-shot structures) and shifted `Lane_1/ActiveField` downrange to `Z=-225` so `Marker_50` sits cleanly in front of the target.
- **`renders/field-preshot.png`:** Wood arch, translucent front/upper glass panels, concrete stone block, and rear crate read distinctly by material. **Defects seen:** Same `Marker_50` neon bar cutting through the lower glass/base; `preshot_glass_front` floated 1 stud off the floor (`Y=5`, height `8`); `preshot_wall_left`/`right` overlapped `preshot_support_left`/`right` by `0.25` studs; `preshot_glass_upper` hovered `0.1` stud above `preshot_roof`. **Fix:** Grounded `preshot_glass_front` flush (`Y=4`, width `9`), made walls flush with supports (`X=-548.75 / -531.25`), seated `preshot_glass_upper` flush on the roof (`Y=16.4`), and updated the `field-preshot` camera target in `.github/workflows/ror-render.yml` (`eye: [-514, 16, -196]`, `target: [-536, 7, -226]`).
- **Verification note (post-render layout polish):** Zero `.lua` files were modified (only `default.project.json` and `.github/workflows/ror-render.yml`). Verified JSON/YAML validity and all AABB non-overlap + `CanCollide`/`CanQuery`/`CollisionGroup=Structure` invariants via Python. The offline shell sandbox does not have Rokit tool binaries installed in `~/.rokit/tool-storage` (outbound GitHub access disabled for `rokit install`), so `rojo build` + `lune`/`stylua`/`selene`/`luau-lsp` re-verification of this layout-only diff awaits CI on push.

---

## Verification Evidence Summary (Round 2 Published v4 + Render Review)

| Check | Evidence Level | Result |
|---|---|---|
| StyLua format check (`src`, `tests`, `ci`) | **statically checked** | PASS on v4 / PR #2 (0 diffs; zero `.lua` files modified in render-review polish) |
| Selene lint (`src`, `tests`, `ci`) | **statically checked** | PASS on v4 / PR #2 (0 errors, 0 warnings) |
| Persistence checklist (`BindToClose`, no unreasoned `SetAsync`) | **statically checked** | PASS on v4 / PR #2 |
| `luau-lsp analyze` (`--platform roblox`, strict) | **statically checked** | PASS on v4 / PR #2 (0 diagnostics) |
| Lune unit specs (`lune run tests/run_tests`) | **executed (Lune)** | PASS on v4 / PR #2 (**42 passed, 0 failed**) |
| Economy balance calculator (`lune run tests/balance`) | **executed (Lune)** | PASS on v4 / PR #2 (first upgrade **28s** < 60s; Main Street unlock **224s** <= 600s) |
| Rojo build + `deserializePlace` structure, CFrame & collision assertions (`lune run tests/build_structure`) | **statically checked** | PASS on v4 / PR #2 (**49/49 assertions**); post-render `default.project.json` AABB non-overlap & collision-group invariants verified via Python (CI rebuild pending for `build.rbxl`) |
| `.github/workflows/ror-render.yml` YAML syntax & pinned checksums | **statically checked** | PASS (valid YAML; `ror` v0.22.0 & `rur` v0.23.0 SHA256 pinned & executed on GitHub Actions) |
| Open Cloud publish (round 2) | **executed (Open Cloud)** | PASS — published as **place version 4** (PR #2, physics fix) and re-published as **place version 5** (PR #3, render-review layout polish; CI-built `build.rbxl` artifact) of Universe `10781248815` / Place `93527447120514` |
| Stage 2 In-Engine SelfTest (`ci/run-selftest.lua`, round 2 — 7 checks incl. logic-level hit registration) | **executed (Open Cloud Luau Execution, v5-pinned)** | PASS — `COMPLETE` (**7 passed, 0 failed**; also passed v4-pinned before the layout polish) |
| `ror` headless render look-check (`.github/workflows/ror-render.yml`) | **executed (GitHub Actions / Mesa Lavapipe)** | PASS — 3 stills generated in `renders/` (`hub-overview.png`, `lane-closeup.png`, `field-preshot.png`), reviewed, layout defects fixed in `default.project.json` (PR #3), re-rendered after the fix, and the corrected stills visually verified by the supervisor (marker strip clear of the structure base, shop pads clear of the pedestals, preshot glass grounded/seated) |
| Multi-server DataStore rate-limit contention | **prepared-not-run** | Single-server task session by definition (BRIEF §6.12) |
| Phone playtest (round 2 physics reaction, glass shatter, stone deflect, wood crack→break) | **unverified (owner gate)** | Awaits Michael's phone playtest on v5 |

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
