# AGY TASK — Implement Demolition Day Brief v2.1 (endless rocket run)

You are the builder. The owner (Michael) has APPROVED Brief v2.1 for implementation — it is in this repo as `BRIEF.md` (also `~/workspace/roblox-demolition-day-prep/brief-v2.1.md`). It supersedes Brief v1 and the v2 draft. Read it in full before writing anything. Its [RULING] and [LAW] items are not up for reinterpretation; [PROPOSAL] numbers are starting values inside the brief's stated bands.

## What exists (v5, on main)

A working slingshot-demolition v1 (place version 5, Private). Per the brief: **v5 is the fallback, not the foundation.** Reuse ONLY the verified plumbing: swept hit-registration (`HitDetection`), the server `DamageModel`, PhysicsService collision groups, `ProfileCore`/`ProfileStore` persistence, the CI gate, the Luau Execution SelfTest harness, and the ror render workflow (`.github/workflows/ror-render.yml`). The loop, generator, tracks, hub, and monetization layer are new work. Study `GAME.md` for the v5 verification log and the pre-Public gates list.

## Non-negotiable orchestration rules

1. **Saved versions for iteration; Published only at the gate.** §9E: v5 stays live on the place until v2.1 passes the delivery gate and the owner gives his verdict. Therefore: publish ALL v2.1 iteration builds with `--version-type Saved` (the connector helper: `python3 ~/workspace/custom-connectors/custom.roblox-open-cloud/bin/roblox-api publish 10781248815 93527447120514 <file.rbxl> --version-type Saved`) and run the SelfTest **version-pinned to those Saved versions**. NEVER publish a v2.1 build as Published — the supervisor does the final Published publish after the owner's verdict. Record every Saved version number in `GAME.md`.
2. **§9D.13 mockup gate.** The four UI surfaces (Run HUD, run-end screen, 4-track shop with morph preview, hub with pedestals + spectate UI) require owner-approved mockups BEFORE those surfaces are built. Build order below keeps UI last: when you reach the UI slice, FIRST produce the mockups (ror stills / rendered UI compositions in `renders/mockups/`) and mark `GAME.md` "MOCKUPS READY FOR OWNER" — then CONTINUE with any remaining non-UI work; the supervisor routes the mockups to the owner and relaunches you with his verdict. Do not build the four surfaces past wireframe placeholders before approval.
3. **The anti-infinite Monte Carlo (§9C.10) is a build gate, not a report.** Implement the Lune Monte Carlo (optimal-dodge collector bot incl. tanker routing and updraft use; starter/median/max Engine builds) as part of the economy slice, tune `balance.luau` until it passes, and keep it in CI. Same for the generator quality specs (§9A.3, ≥10,000 segments).
4. **Git:** your shell cannot run git. Leave the tree committed-ready at each slice boundary and keep `GAME.md` current (what changed, what you verified locally, Saved version numbers, evidence levels per §9's taxonomy). The supervisor (Jeff) branches, pushes, runs PRs/CI, and merges.
5. **Evidence discipline:** never claim playtested; the owner's phone playtest (§9D.16) is the only fun verdict. Label everything per the §9 taxonomy (executed / statically checked / prepared-not-run / unverified).

## Suggested slice order (brief governs content; this is sequencing)

- **Slice 0 — Foundations:** `balance.luau` config skeleton; profile schema v2.1 + v5→v2.1 migration fixture; four-track data model + loadouts (pure logic + Lune specs per §9A.2).
- **Slice 1 — Generator:** segment archetypes + stretch planner (fixed theme rotation, distance bands), pickup slots + resource props, cores/weak points, environmental toys (explosives, updrafts), teaching stretch; generator quality specs (§9A.3) green.
- **Slice 2 — Run core:** server-authoritative flight (steering/throttle/air-brake intent), meters, honest damage model extension, Destruction Chain, run lifecycle (3 end reasons, Fly Again), payout formula; Lune specs + Monte Carlo (§9C) green.
- **Slice 3 — Meta:** Demolition Contracts, CONDEMN (adapted trigger), Course of the Day (daily seed, loaner build, day-keyed board, Emergency Refuel lockout), distance gates data, persistence round-trip.
- **Slice 4 — Monetization plumbing:** receipt processing for all §8 items with the §9B.6 integrity suite (product IDs are placeholders until the owner's Creator Hub checklist at Stage 5 — wire the logic, flag IDs in GAME.md; do NOT invent live product IDs).
- **Slice 5 — World & hub:** canyon course assembly (CFrame ONLY — the v1 lesson: `Position` in Rojo `$properties` is silently dropped; positions are asserted), hub with pads/pedestals/boards, spectating, server callouts, rocket morph visuals.
- **Slice 6 — Client & juice (AFTER the §9D.13 mockup gate):** flight HUD (3 elements + chain badge), run-end screen, shop UI, kinesthetic juice package (§9D.14).
- **Slice 7 — Verification & delivery:** full CI gate, Saved-version publish, version-pinned SelfTest (§9B items 4–9) green, ror stills (§9D.15) reviewed, `balance.luau` §9C.11 output attached, GAME.md delivery summary marked "READY FOR §9E DELIVERY GATE".

Work autonomously slice to slice; do not stop to ask questions except at the two named gates (mockups, delivery). If an approach fails twice for environmental reasons, pivot and note it in GAME.md.
