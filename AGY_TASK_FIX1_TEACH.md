# AGY TASK — Fix Pass 1, SelfTest §9B.8 fix round (published v8, task f8c0695f)

You are the builder (Neon Medium, Antigravity) on branch demolition-day-fixpass1-teachfix.
Fix ONLY the failure below, at the source. Do not touch other behavior.

## Diagnosis (supervisor, from version-pinned SelfTest on published v8)

SelfTest: 6 passed / 1 failed — "§9B.8 teaching stretch: teaching stretch invariant failed".

`src/server/DemolitionSelfTest.lua` checkTeachingStretch requires segment 1 of the
teaching stretch (`CanyonGenerator.generateSegment(seed, 1, true)`) to be glass-ONLY:
any part with materialId ~= "glass" in segment 1 fails the check (Brief §3 / §9B.8
invariant: fresh profiles get a glass-only teaching stretch).

Fix Pass 1 row #64 added a glass archway in `CanyonGenerator.generateTeachingSegment`,
but its two support posts (`teach_1_arch_post_L`, `teach_1_arch_post_R`) are built with
materialId "wood". That is the failure.

## Fix

In `src/shared/CanyonGenerator.lua` (`generateTeachingSegment`), change both arch
posts' material from "wood" to "glass". Keep positions, sizes, load-bearing flags,
supportedBy wiring, and every other part exactly as they are. The segment-2 wood
frame (the integrity-cost teacher) stays wood — segment 2 is not glass-only.
Do NOT weaken or edit the SelfTest check.

## Done criteria
- `grep -n '"wood"' src/shared/CanyonGenerator.lua` shows no wood inside
  generateTeachingSegment's segment-1 arch (segment-2 wood_frame may remain).
- Add a short note to GAME.md under a "Builder Teaching-Fix Note" heading stating
  what you changed.
- Run pinned StyLua 2.6.0 and Selene 0.33.0 (~/.cache/roblox-tools/) over src/tests
  and keep them clean.
- Leave the tree uncommitted; the supervisor commits, pushes and watches CI.
