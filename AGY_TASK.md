# AGY TASK — Build Demolition Day v1 (Roblox, slingshot demolition)

You are the builder. Michael (the owner) directed this build to you — Neon Medium on Antigravity — to run **autonomously, end-to-end**, iterating against the verification stack below until v1 is a finished, published, self-tested product on a Private experience, ready for his phone playtest. Work slice by slice; do not stop between slices to ask permission — the brief is approved and its rulings are law. Report progress by keeping `GAME.md` current after every slice.

## The contract

- **Read `BRIEF.md` in this repo first, in full.** It is the approved build contract: goal, the shot cycle, both upgrade ladders, the procedural generator, physics hard floors, monetization table, retention targets, and §9 acceptance checks. Its [RULING] items are the owner's decisions — never reinterpret them. Its [LAW] items are platform hard floors.
- Key rulings, restated so they cannot be missed:
  - Shape B: slingshot launch on flat ground; the projectile flies, impacts, and **rolls through the wreckage until momentum dies**. Pure projectiles — nobody rides it.
  - **Every structure field is procedurally generated** for the player's power band (seed + mass budget), different every shot.
  - Two upgrade tracks (projectile, launcher) that bottleneck each other. Stats decide *what* you can break; aim decides *how much*.
  - CONDEMN prestige at district cap: tracks reset, permanent earnings multiplier (+25%/level), cosmetic aura.
  - No pets. Monetization sells speed/style/convenience — **never launcher or projectile tiers**, no builder-invented prices.
  - 10-player servers: shared social hub + per-player instanced demolition fields.
  - Physics floors: panel-based structures (few large parts, never brick piles), fields spawn asleep and wake on impact, progressive unanchoring, debris lifetimes, a hard per-field awake-part budget — and **all payouts validated server-side** (client-owned physics can never mint currency).
- **HARD LESSON from the CyberCache build (do not repeat it):** in Rojo `default.project.json`, a `"Position"` property in `$properties` is SILENTLY DROPPED at build time — every part ends up at the origin. **Author all transforms as `"CFrame"`** (position + orientation arrays), and add a Lune deserializePlace assertion that checks representative part POSITIONS (not just existence/classes) so this defect class can never pass CI again.

## Delivery target

- Experience: **Demolition Day**, Universe **10781248815**, Railside Studio, **Private** (stays Private — going Public is the owner's separate call, never yours).
- **Step 0 — resolve the root place ID.** The Open Cloud places-list read 404s under our key grants (a grant artifact). Try `GET https://apis.roblox.com/universes/v1/universes/10781248815` via the connector helper's credential path (below). If the place ID cannot be resolved programmatically, note it in `GAME.md` as the single blocked item and CONTINUE with all repo-side work — publishing is the only step that needs it.
- Publishing + Luau Execution go through the house connector helper (it holds the API key via the secure vault; never handle a raw key):
  `python3 ~/workspace/custom-connectors/custom.roblox-open-cloud/bin/roblox-api publish <universeId> <placeId> <file.rbxl> --version-type Published`
  and `... luau-probe <universeId> <placeId>` (see that connector's CONNECTOR.md for the full command set). Note: an empty `{}` body is a VALID Luau Execution task create — a probe creates a real (no-op) task; that's expected and harmless on this Private place.
- Per the owner's single-universe ruling, SelfTest runs against THIS universe (it is Private; test data is acceptable). Record in `GAME.md` that test-data segregation/wipe is a pre-Public gate.

## Your verification stack — use it, don't just write code

1. **Local gates (every slice):** `rojo build` → Lune spec suite → StyLua check → Selene → luau-lsp strict (0 diagnostics). All tools are Rokit-pinned in this repo. Run them yourself after each change; a red gate is yours to fix before moving on.
2. **Structural assertions:** Lune `deserializePlace` checks on the built place — instance inventory, all remotes present, AND part positions (the CFrame lesson above).
3. **ror — your eyes (look-check tier):** `ror` v0.22.0 (roblox-object-renderer) renders the built `.rbxl` to stills headlessly. The CyberCache trial's working setup, artifacts, and camera lessons live in `~/workspace/ror-trial-cybercache/` — read its notes. Rules: ALWAYS render with explicit named cameras per area (`--camera`/`--frame`; default framing on a spread world is useless; negative coordinates need the `--frame=-…` equals form); install companion `rur` alongside for SurfaceGuis. No Roblox content folder exists here, so expect the gradient-sky fallback and pre-2022 materials unless the place defines MaterialService — judge LAYOUT, SCALE, and READABILITY from renders, not final art. Render after every world/UI slice and LOOK at the stills: stacked-at-origin piles, floating parts, unreadable layouts are defects you fix, not report.
4. **Luau Execution SelfTest (Stage 2):** the pipeline's SelfTest contract (`RunSuite()` returning `{passed, failed, failures}`) run against the published place version via Open Cloud. The brief's §9 headline assertions are the suite: fresh profile → first field generates in-band → launch → impact → server-validated payout matches destruction → both upgrade tracks apply and bottleneck → field regenerates in the new band → profile round-trips through the real DataStore → physics budget never exceeded. A SelfTest failure is a build failure.
5. **Observability (post-publish):** the brief carries the §11 instrumentation floor (five standard AnalyticsService custom events, one shared module). After publishing, the Session Browser / server-management API (scope `universe:read`, via the same connector) is how crashes on the new place version get checked — Sessions first after any publish.
6. **Place thumbnails:** after a publish, Roblox's own thumbnail (camera baked into the place file) is a free engine-rendered cross-check via the public thumbnails API.

All render/SelfTest evidence is PREVIEW/EXECUTED grade per the loop taxonomy — the owner's phone playtest is the only fun verdict. Say so in `GAME.md`; never claim playtested.

## Working rules

- **Git:** your shell cannot run git. Leave the working tree correct and committed-ready; the supervising agent (Jeff) handles branches, pushes, PRs, and CI runs between slices. Write `GAME.md` status so he can see exactly what changed and what you verified locally.
- **Slices (suggested order; the brief governs content):** 0 setup (place ID, BRIEF/GAME.md, project rename, CI secrets note) → 1 pure core (economy, ladders, generator logic, profile/persistence on the pipeline's ProfileCore/ProfileStore) + Lune specs → 2 world & structures (hub + instanced fields, panel kits, materials/crack states, CFrame throughout) + ror look-check → 3 mechanics & client (launcher/projectile server logic, remotes hardened per the abuse matrix — valid / wrong-type / nan / burst / yield-race / respawn-stale / leave-cleanup — aim UI with preview arc, HUD with destruction % / Rubble / combo, upgrade shops) → 4 SelfTest suite + publish + Luau Execution run + ror pass + Observability check → delivery summary in `GAME.md`.
- **Effort over speed; parallelize independent work.** If an approach fails twice for environmental reasons, pivot and note it in `GAME.md` — do not grind.
- **Scope discipline:** v1 is the brief. The downhill roll, pets, riding the projectile, and "+1 shot per field" are explicitly OUT. The market/trading systems from other games are not in this brief at all.
- Prices, names, and numbers come from the brief only. Where the brief gives a [PROPOSAL] number, use it as the starting value and mark it in config as tunable.
